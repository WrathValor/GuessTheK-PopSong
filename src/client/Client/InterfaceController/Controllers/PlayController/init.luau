--| PlayController ("Play")
-- PLAY (the HUD's old Quick Play button) opens this full-screen mode picker (design board
-- "92a · PLAY › pick a mode"): Guess the Song (a duel: QueueRemote "Search", a background search:
-- the screen closes and HUDController/Search's pill shows it while you do anything else), Rapid Fire
-- (RapidController, anywhere) and Practice (QueueRemote "PracticeStage": a free stage and the
-- solo theme picker). The last mode played this session gets the yellow ring and the LAST
-- PLAYED tag, and the bottom bar's PLAY AGAIN starts it straight away.
-- The UI lives in Studio (Interface.Frames.Play, built by RapidController/Build.Play).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local UITypes = require(ReplicatedStorage.Types.UITypes)

local LOCAL_PLAYER = Players.LocalPlayer
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")

local MODES = { "Duel", "Rapid", "Practice" }
local NAMES = { Duel = "DUEL", Rapid = "RAPID FIRE", Practice = "PRACTICE" }
local WORDS = { Duel = "a duel", Rapid = "Rapid Fire", Practice = "practice" }

local Play = {}
Play.__index = Play

function Play.new()
	local self = setmetatable({}, Play)
	self.Name = "Play"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self.Last = "Duel" -- the mode played last (this session)
	return (self :: any) :: UITypes.Controller
end

function Play:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Play")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	for _, mode in MODES do
		self._janitor:Add(self._frame[mode].Button.Activated:Connect(function()
			self:Start(mode)
		end))
	end
	self._janitor:Add(self._frame.Again.Button.Activated:Connect(function()
		self:Start(self.Last)
	end))
	self._janitor:Add(self._frame.Header.Close.Activated:Connect(function()
		self._interface:Close()
	end))
end

-- starts a mode (from here, or the HUD's PLAY AGAIN path)
function Play:Start(mode: string)
	self.Last = mode
	if mode == "Rapid" then
		self._interface:Open("Rapid")
		return
	end
	self._interface:Close()
	QueueRemote:Fire(if mode == "Duel" then "Search" else "PracticeStage")
end

function Play:_paint()
	local frame = self._frame
	local card = frame[self.Last]
	if card then
		frame.Ring.Position = card.Position - UDim2.fromOffset(6, 6)
		frame.LastTag.Position = card.Position + UDim2.fromOffset(250, -14)
	end
	frame.Again.Label.Text = `Jump back in<font transparency="0.35"> · your last mode was {WORDS[self.Last]}</font>`
	frame.Again.Button.Label.Text = `PLAY AGAIN · {NAMES[self.Last]}`
	local ok, best = pcall(function()
		return PlayerData.Statistics.RapidBest.Get()
	end)
	frame.Rapid.Row3.Value.Text = tostring(if ok and best then best else 0)
	local coins = tonumber(LOCAL_PLAYER:GetAttribute("Coins")) or 0
	local s = tostring(math.floor(coins))
	frame.Header.Coins.Amount.Text = (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

function Play:Activate()
	self:_paint()
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	self._frame.Visible = true
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Play:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Play:Destroy()
	self._janitor:Destroy()
end

return Play
