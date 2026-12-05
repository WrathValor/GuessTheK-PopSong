--| Search
-- The search pill (Interface.Notify.Search, built by ../BuildSearch): PLAY › FIND A RIVAL looks
-- for a duel in the background (Engine/DuelService), so the player can open packs, sort the binder
-- or browse the Market meanwhile. DuelController passes the server's packets on:
--   search:Searching(ghostSeconds)   -- white: "FINDING A RIVAL…", a clock, and CANCEL (QueueRemote "CancelSearch")
--   search:Found()                   -- "RIVAL FOUND!" in mint; the queue screen opens next
--   search:Stopped()                 -- gone (cancelled, a restart, or on a stage now)
--   search:IsSearching() -> boolean

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Sounds = require(ReplicatedStorage.Modules.Sounds)

local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")

-- --------------------------------- Tables --------------------------------- --
local WHITE = Color3.fromHex("FFFFFF")
local MINT = Color3.fromHex("A7E9B8")
local FOUND_HOLD = 4 -- seconds "RIVAL FOUND!" stays if no queue screen takes over

-- ---------------------------------- Class --------------------------------- --
local Search = {}
Search.__index = Search

local function clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function Search.new(notify: Instance, janitor)
	local self = setmetatable({}, Search)
	self._root = notify:FindFirstChild("Search")
	self._token = nil
	if not self._root then
		return self -- (not built yet: BuildSearch)
	end
	self._root.Visible = false
	local cancel = self._root.Face.Cancel
	ButtonScale.Apply(cancel)
	janitor:Add(cancel.Activated:Connect(function()
		Sounds.Play("Click")
		QueueRemote:Fire("CancelSearch")
		self:Stopped()
	end))
	return self
end

function Search:IsSearching(): boolean
	return self._token ~= nil and self._found ~= true
end

function Search:Searching(ghost: number?)
	local root = self._root
	if not root then
		return
	end
	local face = root.Face
	face.BackgroundColor3 = WHITE
	face.Title.Text = "FINDING A RIVAL…"
	face.Cancel.Visible, face.CancelShadow.Visible = true, true
	self._found = false
	local token = {}
	self._token = token
	local started = os.clock()
	local function tick()
		face.Detail.Text = `{clock(os.clock() - started)} · keep collecting, we'll call you`
	end
	tick()
	root.Visible = true
	Juice.Pop(root, 0.12)
	Sounds.Play("Notify", { Volume = 0.6 })
	task.spawn(function()
		while self._token == token and not self._found do
			task.wait(1)
			if self._token == token and not self._found then
				tick()
			end
		end
	end)
end

function Search:Found()
	local root = self._root
	if not root then
		return
	end
	local face = root.Face
	self._found = true
	face.BackgroundColor3 = MINT
	face.Title.Text = "RIVAL FOUND!"
	face.Detail.Text = "Heading to the stage…"
	face.Cancel.Visible, face.CancelShadow.Visible = false, false
	root.Visible = true
	Juice.Pop(root, 0.15)
	Sounds.Play("Coins", { Volume = 0.5 })
	local token = self._token
	task.delay(FOUND_HOLD, function()
		if self._token == token then
			self:Stopped()
		end
	end)
end

function Search:Stopped()
	self._token = nil
	self._found = false
	if self._root then
		self._root.Visible = false
	end
end

return Search
