--| DiscordController
-- The HUD's Discord button and its window (design board "80 · HUD · Discord button + join
-- window"; DiscordController/Build makes both). Only players PolicyService allows Discord links
-- for (AllowedExternalLinkReferences has "Discord") ever see the button; for everyone else it
-- stays hidden and the window won't open. (Studio playtests always show it: Studio's policy
-- lists no links, so it couldn't be tested otherwise.) The window shows the server's invite in a read-only
-- box: Roblox games can't write to the clipboard, so tapping the box or SELECT selects the whole
-- link for the player to copy. There's no reward here: a code for gen packs is posted in the
-- server itself (RewardsCatalog.CODES, redeemed in Shop › Codes).
--   Interface:Open("Discord")

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local RunService = game:GetService("RunService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local INVITE = "discord.gg/yRdenDgUXJ"

-- ---------------------------------- Class --------------------------------- --
local Discord = {}
Discord.__index = Discord

function Discord.new()
	local self = setmetatable({}, Discord)
	self.Name = "Discord"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._allowed = false -- PolicyService says Discord links are fine for this player
	self._janitor = Janitor.new()
	return (self :: any) :: UITypes.Controller
end

-- selects the whole link in the box, ready to copy
function Discord:_selectLink()
	local box = self._frame.Panel.Link :: TextBox
	box.Text = INVITE
	box:CaptureFocus()
	task.defer(function()
		box.CursorPosition = #INVITE + 1
		box.SelectionStart = 1
	end)
end

function Discord:Initialize(interface)
	self._interface = interface
	local j = self._janitor
	self._frame = interface:ResolveFrame("Interface", "Discord")
	self._frame.Visible = false
	local panel = self._frame.Panel
	panel.Link.Text = INVITE
	ButtonScale.Apply(panel.Close)
	ButtonScale.Apply(panel.Select)

	j:Add(panel.Close.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Close(self.Name)
	end))
	j:Add(self._frame.Scrim.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	j:Add(panel.Select.Activated:Connect(function()
		Sounds.Play("Click")
		self:_selectLink()
		Juice.Pop(panel.Link, 0.08)
	end))
	-- tapping the box selects it all too; nothing typed into it sticks
	j:Add(panel.Link.Focused:Connect(function()
		self:_selectLink()
	end))
	j:Add(panel.Link:GetPropertyChangedSignal("Text"):Connect(function()
		if panel.Link.Text ~= INVITE then
			panel.Link.Text = INVITE
		end
	end))

	-- the HUD button: only once PolicyService allows Discord links
	local hud = LOCAL_PLAYER:WaitForChild("PlayerGui"):WaitForChild("Interface"):WaitForChild("HUD")
	local buttons = hud:WaitForChild("Buttons")
	local button = buttons:FindFirstChild("Discord") :: GuiButton?
	local shadow = buttons:FindFirstChild("DiscordShadow") :: GuiObject?
	if button then
		ButtonScale.Apply(button)
		j:Add(button.Activated:Connect(function()
			if self._allowed then
				Sounds.Play("Click")
				self._interface:Open(self.Name)
			end
		end))
	end
	task.spawn(function()
		local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, LOCAL_PLAYER)
		local allowed = false
		if ok and type(info) == "table" and type(info.AllowedExternalLinkReferences) == "table" then
			allowed = table.find(info.AllowedExternalLinkReferences, "Discord") ~= nil
		end
		-- (Studio's policy lists no links at all: show it there so it can be tested)
		if RunService:IsStudio() then
			allowed = true
		end
		self._allowed = allowed
		if button then
			button.Visible = allowed
		end
		if shadow then
			shadow.Visible = allowed
		end
	end)
end

function Discord:Activate()
	if not self._allowed then
		task.defer(function()
			self._interface:Close(self.Name)
		end)
		return Promise.resolve()
	end
	self._frame.Panel.Link.Text = INVITE
	self._frame.Visible = true
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	Juice.Pop(self._frame.Panel.Logo, 0.2)
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Discord:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	self._frame.Panel.Link:ReleaseFocus()
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Discord:Destroy()
	self._janitor:Destroy()
end

return Discord
