--| Search
-- The search pill (Interface.Notify.Search, built by ../BuildSearch): PLAY › FIND A RIVAL looks
-- for a duel in the background (Engine/DuelService), so the player can open packs, sort the binder
-- or browse the Market meanwhile. DuelController passes the server's packets on:
--   search:Searching(ghostSeconds, ranked?) -- white: "FINDING A RIVAL…" ("FINDING A RANKED RIVAL…"),
--                                    a clock, and CANCEL (QueueRemote "CancelSearch")
--   search:Busy()                    -- every stage is taken (still searching): the detail line says so
--   search:Found()                   -- "RIVAL FOUND!" in mint; the queue screen opens next
--   search:Stopped()                 -- gone (cancelled, a restart, or on a stage now)
--   search:IsSearching() -> boolean
-- An Encore race search hidden from its screen (board "133c", EncoreController) uses the same pill:
--   search:Race(state, opts) -- state "Searching" (white: the clock, the runners so far as dots,
--                               OPEN + CANCEL), "Found" (mint: "RACE FOUND!", GO), "None" (pink: no
--                               race, AGAIN; fades), "Stopped". opts: { Ranked, Started (os.clock()),
--                               Found, Size, Colours, StartsIn, OnOpen, OnCancel }
-- Global matchmaking (boards "134c", Engine/GlobalQueue's GlobalRemote, passed on by HUDController):
--   search:Global(packet) -- "Widened" (the globe; "SEARCHING ALL SERVERS…"), "Found" (mint: "RIVAL
--                            FOUND · name" / "RACE FOUND", moving in N, STAY), "Arrived" (yellow:
--                            the private match server, waiting / starting), "Lonely", "Street"
--   search:MatchServer(show) -- in a private match server with nothing on: BACK TO THE STREET

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Sounds = require(ReplicatedStorage.Modules.Sounds)

local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local GlobalRemote = Bridgenet.ReferenceBridge("GlobalRemote")

-- --------------------------------- Tables --------------------------------- --
local WHITE = Color3.fromHex("FFFFFF")
local MINT = Color3.fromHex("A7E9B8")
local PINK_SOFT = Color3.fromHex("FFE3E0")
local YELLOW = Color3.fromHex("FFE07A")
local RED = Color3.fromHex("FF5A4E")
local CREAM = Color3.fromHex("FBF7F0")
local INK = Color3.fromHex("1E1B2E")
local ARRIVED_HOLD = 10 -- seconds the "PRIVATE MATCH" pill stays at most (the game takes over)
local NONE_HOLD = 5 -- seconds "NO RACE FOUND" stays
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
	local face = self._root.Face
	local cancel = face.Cancel
	ButtonScale.Apply(cancel)
	janitor:Add(cancel.Activated:Connect(function()
		Sounds.Play("Click")
		local own = self._cancel
		if own then
			own()
			return
		end
		local race = self._race
		if race then
			self:Stopped()
			if race.OnCancel then
				race.OnCancel()
			end
		else
			QueueRemote:Fire("CancelSearch")
			self:Stopped()
		end
	end))
	local open = face:FindFirstChild("Open")
	if open then
		ButtonScale.Apply(open)
		janitor:Add(open.Activated:Connect(function()
			Sounds.Play("Click")
			local own = self._open
			if own then
				own()
				return
			end
			local race = self._race
			if race and race.OnOpen then
				race.OnOpen()
			end
		end))
	end
	return self
end

function Search:IsSearching(): boolean
	return self._token ~= nil and self._found ~= true
end

function Search:Searching(ghost: number?, ranked: boolean?)
	local root = self._root
	if not root then
		return
	end
	local face = root.Face
	self:_reset()
	self:_raceParts(false)
	self._race = nil
	self._ranked = ranked
	face.BackgroundColor3 = WHITE
	face.Title.Text = if self._global then "SEARCHING ALL SERVERS…" elseif ranked then "FINDING A RANKED RIVAL…" else "FINDING A RIVAL…"
	self:_globe(self._global)
	face.Cancel.Visible, face.CancelShadow.Visible = true, true
	self._found = false
	self._busy = false
	local token = {}
	self._token = token
	local started = os.clock()
	local function tick()
		local note = if self._busy then "all stages busy, still looking"
			elseif self._global then "nobody free here, looking further"
			elseif ranked then "matching near your SP"
			else "keep collecting, we'll call you"
		face.Detail.Text = `{clock(os.clock() - started)} · {note}`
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

-- every stage is taken (ghost games and practice use them too): still searching, the pill says so
function Search:Busy()
	if self:IsSearching() then
		self._busy = true
	end
end

function Search:Found()
	local root = self._root
	if not root then
		return
	end
	local face = root.Face
	self._found = true
	self:_globe(false)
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

-- the race-only parts of the pill (runner dots, OPEN) shown or hidden; Detail moves past the dots
function Search:_raceParts(on: boolean, button: string?)
	local face = self._root.Face
	local dots, open = face:FindFirstChild("Dots"), face:FindFirstChild("Open")
	if dots then
		dots.Visible = on
	end
	if open then
		open.Visible = on and button ~= nil
		open.Text = button or "OPEN"
		face.OpenShadow.Visible = open.Visible
	end
	self._dotsOn = on and dots ~= nil
	self:_layout()
end

-- the text's left edge: past the globe (global) and the runner dots (a race)
function Search:_layout()
	local face = self._root.Face
	local globe = face:FindFirstChild("Globe")
	local left = if globe and globe.Visible then 50 else 16
	face.Title.Position = UDim2.fromOffset(left, 8)
	local dots = face:FindFirstChild("Dots")
	if dots then
		dots.Position = UDim2.fromOffset(left, 31)
	end
	face.Detail.Position = UDim2.fromOffset(if self._dotsOn then left + 90 else left, 30)
end

-- back to the plain pill: CANCEL red, no globe, no own button callbacks
function Search:_reset()
	local face = self._root.Face
	face.Cancel.Text = "CANCEL"
	face.Cancel.BackgroundColor3 = RED
	face.Cancel.TextColor3 = CREAM
	self._cancel, self._open = nil, nil
	-- (a "Widened" just before this pill came up still counts)
	self._global = self._widenedAt ~= nil and os.clock() - self._widenedAt < 2
	self._widenedAt = nil
	self._matchPill = false
	local globe = face:FindFirstChild("Globe")
	if globe then
		globe.Visible = false
	end
	self:_layout()
end

function Search:_globe(on: boolean)
	local globe = self._root.Face:FindFirstChild("Globe")
	if globe then
		globe.Visible = on
	end
	self:_layout()
end

function Search:Race(state: string, opts: any?)
	local root = self._root
	if not root then
		return
	end
	if state == "Stopped" then
		if self._race then
			self:Stopped()
		end
		return
	end
	opts = opts or {}
	local face = root.Face
	local wasShown = root.Visible and self._race ~= nil
	local global = opts.Global == true or (self._global and wasShown)
	self:_reset()
	self._global = global
	self._race = opts
	self._found = false
	local token = {}
	self._token = token
	-- the runners so far, coloured; the empty slots white
	local dots = face:FindFirstChild("Dots")
	if dots then
		for i = 1, 4 do
			local d = dots:FindFirstChild("Dot" .. i)
			if d then
				local colour = opts.Colours and opts.Colours[i]
				d.Visible = i <= (opts.Size or 4)
				d.BackgroundColor3 = colour or WHITE
				d.BackgroundTransparency = if colour then 0 else 0.4
			end
		end
	end
	face.Cancel.Visible, face.CancelShadow.Visible = state == "Searching", state == "Searching"
	if state == "Searching" then
		self:_raceParts(true, "OPEN")
		face.BackgroundColor3 = WHITE
		face.Title.Text = if self._global then "SEARCHING ALL SERVERS…" elseif opts.Ranked then "FINDING A RANKED RACE…" else "FINDING A RACE…"
		self:_globe(self._global)
		local started = opts.Started or os.clock()
		local function tick()
			face.Detail.Text = `{clock(os.clock() - started)} · {opts.Found or 1} of {opts.Size or 4} found`
		end
		tick()
		task.spawn(function()
			while self._token == token do
				task.wait(1)
				if self._token == token then
					tick()
				end
			end
		end)
	elseif state == "Found" then
		self._found = true
		self:_raceParts(true, "GO")
		face.BackgroundColor3 = MINT
		face.Title.Text = "RACE FOUND!"
		face.Detail.Text = `{opts.Found or 2} runners · starting in {opts.StartsIn or 5}`
		Sounds.Play("Coins", { Volume = 0.5 })
	elseif state == "None" then
		self._found = true
		self:_raceParts(true, "AGAIN")
		face.BackgroundColor3 = PINK_SOFT
		face.Title.Text = "NO RACE FOUND"
		face.Detail.Text = if opts.Ranked then "no one near your SP right now" else "no one racing right now"
		task.delay(NONE_HOLD, function()
			if self._token == token then
				self:Stopped()
			end
		end)
	end
	root.Visible = true
	if not wasShown or state ~= "Searching" then
		Juice.Pop(root, 0.12)
		if state == "Searching" then
			Sounds.Play("Notify", { Volume = 0.6 })
		end
	end
end

-- [[ Global matchmaking ]]

function Search:Global(packet: any)
	local root = self._root
	if not root or type(packet) ~= "table" then
		return
	end
	local face = root.Face
	local m = packet.Message
	if m == "Widened" then
		-- (only while a search is showing: a race search on its own screen has no pill)
		if not root.Visible or self._found then
			-- (it can beat the "Searching" packet here: Searching picks it up)
			self._widenedAt = os.clock()
			return
		end
		self._global = true
		face.Title.Text = "SEARCHING ALL SERVERS…"
		self:_globe(true)
		Juice.Pop(root, 0.1)
		return
	end
	local token = {}
	self._token = token
	self._race = nil
	self:_reset()
	self:_raceParts(false)
	self:_globe(true)
	self._found = true
	local function buttons(cancelText: string?, openText: string?)
		face.Cancel.Visible, face.CancelShadow.Visible = cancelText ~= nil, cancelText ~= nil
		if cancelText then
			face.Cancel.Text = cancelText
		end
		local open = face:FindFirstChild("Open")
		if open then
			open.Visible = openText ~= nil
			face.OpenShadow.Visible = openText ~= nil
			open.Text = openText or "OPEN"
		end
	end
	if m == "Found" then
		local race = packet.Kind == "Race" or packet.Kind == "RankedRace"
		local names = packet.Names or {}
		face.BackgroundColor3 = MINT
		face.Title.Text = if race then `RACE FOUND · {#names + 1} RUNNERS` else `RIVAL FOUND · {string.upper(tostring(names[1] or "?"))}`
		buttons("STAY", nil)
		face.Cancel.BackgroundColor3 = WHITE
		face.Cancel.TextColor3 = INK
		self._cancel = function()
			GlobalRemote:Fire({ Action = "Stay" })
			self:Stopped()
		end
		Sounds.Play("Coins", { Volume = 0.5 })
		task.spawn(function()
			for n = tonumber(packet.In) or 3, 0, -1 do
				if self._token ~= token then
					return
				end
				face.Detail.Text = if n > 0 then `in another server · moving you there in {n}` else "moving you there…"
				task.wait(1)
			end
		end)
	elseif m == "Arrived" then
		local race = packet.Kind == "Race" or packet.Kind == "RankedRace"
		face.BackgroundColor3 = YELLOW
		face.Title.Text = "PRIVATE MATCH"
		local waiting = tonumber(packet.Waiting) or 0
		face.Detail.Text = if waiting > 0 then `waiting for {waiting} more…` elseif race then "your race starts in a moment" else "your duel starts in a moment"
		buttons(nil, nil)
		task.delay(ARRIVED_HOLD, function()
			if self._token == token then
				self:Stopped()
			end
		end)
	elseif m == "Lonely" then
		face.BackgroundColor3 = PINK_SOFT
		face.Title.Text = "NOBODY ELSE MADE IT"
		face.Detail.Text = "back to the street…"
		buttons(nil, nil)
	elseif m == "Street" then
		face.BackgroundColor3 = WHITE
		face.Title.Text = "BACK TO THE STREET…"
		face.Detail.Text = "moving you to a public server"
		buttons(nil, nil)
	elseif m == "Stayed" or m == "Failed" then
		self:Stopped()
		return
	end
	root.Visible = true
	Juice.Pop(root, 0.12)
end

-- a private match server with nothing going on (the game's over): BACK TO THE STREET. Leaves any
-- other pill alone.
function Search:MatchServer(show: boolean)
	local root = self._root
	if not root then
		return
	end
	if not show then
		if self._matchPill then
			self:Stopped()
		end
		return
	end
	if self._token ~= nil or self._matchPill then
		return
	end
	local face = root.Face
	self:_reset()
	self:_raceParts(false)
	self:_globe(true)
	self._matchPill = true
	face.BackgroundColor3 = YELLOW
	face.Title.Text = "PRIVATE MATCH SERVER"
	face.Detail.Text = "your game's done here"
	face.Cancel.Visible, face.CancelShadow.Visible = false, false
	local open = face:FindFirstChild("Open")
	if open then
		open.Visible, face.OpenShadow.Visible = true, true
		open.Text = "STREET"
	end
	self._open = function()
		GlobalRemote:Fire({ Action = "Street" })
		self:Global({ Message = "Street" })
	end
	root.Visible = true
	Juice.Pop(root, 0.12)
end

function Search:Stopped()
	if self._root then
		self:_reset()
	end
	self._token = nil
	self._race = nil
	self._found = false
	if self._root then
		self._root.Visible = false
	end
end

return Search
