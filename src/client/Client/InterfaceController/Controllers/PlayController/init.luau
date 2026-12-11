--| PlayController ("Play")
-- PLAY (the HUD's old Quick Play button) opens this full-screen mode picker, PLAY v2 (design
-- boards "131a–c"): three tabs.
--   Solo:   Encore Run (EncoreController), Rapid Fire (RapidController), Practice (QueueRemote
--           "PracticeStage": a free stage and the solo theme picker), Daily Song (DailySongController)
--   Casual: Casual Duel (QueueRemote "Search": a background search, no SP; HUDController/Search's
--           pill shows it), Party (QueueRemote "StartParty": a party stage), Encore Race
--           (EncoreController's race search, no SP)
--   Ranked: your two ranks (Duel / Encore: SeasonConstants.RANKS, each its own SP; the panel
--           opens the Ranks screen), Ranked Duel (QueueRemote { Request = "Search", Ranked = true })
--           and Ranked Encore (EncoreController's race search, Ranked)
-- It opens on the tab of the last mode played; that mode's card gets the yellow ring and the
-- LAST PLAYED tag, and the bottom bar's PLAY AGAIN starts it straight away. With seasons off
-- (SeasonConstants.ENABLED) the Ranked tab says "coming soon" and its buttons do nothing.
-- The UI lives in Studio (Interface.Frames.Play, built by ./Build).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local LOCAL_PLAYER = Players.LocalPlayer
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")

local C = Color3.fromHex
local CREAM = C("FBF7F0")
local INK = C("1E1B2E")
local TAB_COLOURS = { Solo = C("A7E9B8"), Casual = C("9ED8F5"), Ranked = C("FF9EC4") }
local MUTED_BUTTON = C("D8D0BE")

local TABS = { "Solo", "Casual", "Ranked" }
-- mode → its tab, and what PLAY AGAIN / "your last mode was" call it
local MODES = {
	Encore = { Tab = "Solo", Name = "ENCORE RUN", Words = "Encore Run" },
	Rapid = { Tab = "Solo", Name = "RAPID FIRE", Words = "Rapid Fire" },
	Practice = { Tab = "Solo", Name = "PRACTICE", Words = "practice" },
	Daily = { Tab = "Solo", Name = "DAILY SONG", Words = "the Daily Song" },
	Duel = { Tab = "Casual", Name = "CASUAL DUEL", Words = "a casual duel" },
	Party = { Tab = "Casual", Name = "PARTY", Words = "a party" },
	Race = { Tab = "Casual", Name = "ENCORE RACE", Words = "an Encore Race" },
	RankedDuel = { Tab = "Ranked", Name = "RANKED DUEL", Words = "a ranked duel", Ranked = true },
	RankedEncore = { Tab = "Ranked", Name = "RANKED ENCORE", Words = "Ranked Encore", Ranked = true },
}

local function commas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- "Idol II" from a TierOf label ("IDOL II")
local function nice(info): string
	return info.Tier.Name .. (if info.Division ~= "" then " " .. info.Division else "")
end

local function seasonsOn(): boolean
	return SeasonConstants.ENABLED and SeasonConstants.IsRated()
end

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
	self._tab = "Casual"
	return (self :: any) :: UITypes.Controller
end

function Play:_card(mode: string): Frame?
	local page = self._frame.Pages:FindFirstChild(MODES[mode].Tab)
	return page and page:FindFirstChild(mode)
end

function Play:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Play")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	for mode in MODES do
		local card = self:_card(mode)
		if card then
			self._janitor:Add(card.Button.Activated:Connect(function()
				self:Start(mode)
			end))
		end
	end
	for _, tab in TABS do
		self._janitor:Add(self._frame.Tabs[tab].Activated:Connect(function()
			Sounds.Play("Click")
			self:_showTab(tab)
		end))
	end
	local ranks = self._frame.Pages.Ranked:FindFirstChild("Ranks")
	-- the rank panel (and its ⓘ) opens the Ranks screen, which comes back here when closed
	local function openRanks()
		if self._interface:GetController("Ranks") then
			Sounds.Play("Click")
			self._interface:Open("Ranks", nil, "Play")
		end
	end
	if ranks and ranks:FindFirstChild("Open") then
		self._janitor:Add(ranks.Open.Activated:Connect(openRanks))
	end
	local info = ranks and ranks.Head:FindFirstChild("Info")
	if info then
		self._janitor:Add(info.Activated:Connect(openRanks))
	end
	-- GLOBAL MATCHMAKING (boards "134a–b", Settings.GlobalMatch; Engine/GlobalQueue)
	local global = self._frame:FindFirstChild("Global")
	if global then
		local function on(): boolean
			local ok, v = pcall(PlayerData.Settings.GlobalMatch.Get)
			return ok and v == true
		end
		local function paint(value: boolean)
			global.Switch.BackgroundColor3 = if value then Color3.fromHex("A7E9B8") else Color3.fromHex("EFE7D4")
			global.Switch.Knob.Position = if value then UDim2.new(1, -16, 0.5, 0) else UDim2.new(0, 16, 0.5, 0)
			global.Sub.Text = if value then "all servers · from the start" else `this server first · all servers after {DuelConstants.GLOBAL.AFTER} s`
		end
		self._janitor:Add(global.Activated:Connect(function()
			local value = not on()
			paint(value) -- (the server confirms through PlayerData)
			SettingsRemote:Fire({ Action = "SetGlobalMatch", Value = value })
			Sounds.Play("Click")
		end))
		task.spawn(function()
			local ok = pcall(function()
				self._janitor:Add(PlayerData.Settings.GlobalMatch.Observe(function()
					paint(on())
				end))
			end)
			if not ok then
				paint(false)
			end
		end)
		paint(on())
	end
	self._janitor:Add(self._frame.Again.Button.Activated:Connect(function()
		self:Start(self.Last)
	end))
	self._janitor:Add(self._frame.Header.Close.Activated:Connect(function()
		self._interface:Close()
	end))
	-- the rank panel follows SP while the screen is up
	for _, rank in SeasonConstants.RANKS do
		self._janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(rank.Attribute):Connect(function()
			if self.State == "Active" then
				self:_paintRanked()
			end
		end))
	end
end

-- starts a mode (from here, or PLAY AGAIN)
function Play:Start(mode: string)
	local spec = MODES[mode]
	if not spec then
		return
	end
	if spec.Ranked and not seasonsOn() then
		Notify.Toast("Ranked opens when the season starts")
		return
	end
	self.Last = mode
	if mode == "Encore" then
		self._interface:Open("Encore")
	elseif mode == "Rapid" then
		self._interface:Open("Rapid")
	elseif mode == "Daily" then
		self._interface:Open("DailySong")
	elseif mode == "Race" or mode == "RankedEncore" then
		-- the race search (EncoreController: the race lobby screen)
		self._interface:Open("Encore", { Race = true, Ranked = mode == "RankedEncore" })
	else
		self._interface:Close()
		if mode == "Duel" or mode == "RankedDuel" then
			QueueRemote:Fire({ Request = "Search", Ranked = mode == "RankedDuel" })
		elseif mode == "Party" then
			QueueRemote:Fire("StartParty")
		else
			QueueRemote:Fire("PracticeStage")
		end
	end
end

function Play:_showTab(tab: string)
	self._tab = tab
	local frame = self._frame
	for _, name in TABS do
		local on = name == tab
		local b = frame.Tabs[name]
		frame.Pages[name].Visible = on
		b.BackgroundColor3 = if on then TAB_COLOURS[name] else CREAM
		b.BackgroundTransparency = if on then 0 else 0.88
		b.Title.TextColor3 = if on then INK else CREAM
		b.Sub.TextColor3 = if on then INK else CREAM
		local s = b:FindFirstChildOfClass("UIStroke")
		if s then
			s.Color = if on then INK else CREAM
			s.Transparency = if on then 0 else 0.7
		end
		local shadow = frame.Tabs:FindFirstChild(name .. "Shadow")
		if shadow then
			shadow.Visible = on
		end
	end
	-- GLOBAL MATCHMAKING: Casual and Ranked only (Solo needs nobody)
	local global = frame:FindFirstChild("Global")
	if global then
		global.Visible = tab ~= "Solo"
		frame.GlobalShadow.Visible = global.Visible
	end
	-- the ring + tag only on the last mode's own tab
	local card = self:_card(self.Last)
	local here = card ~= nil and MODES[self.Last].Tab == tab
	frame.Ring.Visible = here
	frame.LastTag.Visible = here
	if here and card then
		frame.Ring.Position = card.Position - UDim2.fromOffset(6, 6)
		frame.Ring.Size = card.Size + UDim2.fromOffset(12, 12)
		frame.LastTag.Position = card.Position + UDim2.fromOffset(card.Size.X.Offset - 126, -14)
	end
end

function Play:_paintRanked()
	local page = self._frame.Pages.Ranked
	local on = seasonsOn()
	local season = SeasonConstants.Current()
	local duelInfo
	for mode, rank in SeasonConstants.RANKS do
		local sp = tonumber(LOCAL_PLAYER:GetAttribute(rank.Attribute)) or 0
		local info = SeasonConstants.TierOf(sp)
		if mode == "Duel" then
			duelInfo = info
		end
		local box = page.Ranks:FindFirstChild(mode)
		if box then
			local tier = info.Tier
			box.Emblem.Image = (tier.Emblems and tier.Emblems[info.Division]) or tier.Emblem or ""
			box.Tier.Text = nice(info)
			box.SP.Text = `{commas(sp)} SP`
			box.Bar.Fill.Size = UDim2.fromScale(math.clamp(info.Progress, 0, 1), 1)
			if info.Next then
				local nextInfo = SeasonConstants.TierOf(info.Next)
				box.Next.Text = `{commas(info.Next - sp)} SP to {nice(nextInfo)}`
			else
				box.Next.Text = "Top of the ladder"
			end
		end
		local cardName = if mode == "Duel" then "RankedDuel" else "RankedEncore"
		local card = page:FindFirstChild(cardName)
		if card then
			card.Row1.Value.Text = `{nice(info)} · {commas(sp)} SP`
			card.Button.BackgroundColor3 = if on then C("FFE07A") else MUTED_BUTTON
			card.Button.Label.Text = if on then (if mode == "Duel" then "FIND A RIVAL" else "FIND A RACE") else "COMING SOON"
		end
	end
	page.Ranks.Head.Title.Text = if on then `{season.Name} · YOUR RANKS` else "YOUR RANKS"
	local ends = ""
	if not on then
		ends = "season coming soon"
	elseif season.Ends > 0 then
		local days = math.max(0, math.ceil((season.Ends - os.time()) / 86400))
		ends = `ends in {days} day{if days == 1 then "" else "s"}`
	end
	page.Ranks.Head.Ends.Text = ends
	self._frame.Tabs.Ranked.Sub.Text = if on and duelInfo then `{season.Badge} · {nice(duelInfo)}` else "coming soon"
end

function Play:_paint()
	local frame = self._frame
	local spec = MODES[self.Last]
	frame.Again.Label.Text = `Jump back in<font transparency="0.35"> · your last mode was {spec.Words}</font>`
	frame.Again.Button.Label.Text = `PLAY AGAIN · {spec.Name}`
	local solo = frame.Pages.Solo
	local ok, best = pcall(function()
		return PlayerData.Statistics.RapidBest.Get()
	end)
	solo.Rapid.Row3.Value.Text = tostring(if ok and best then best else 0)
	local okE, gates = pcall(function()
		return PlayerData.Statistics.EncoreBest.Get()
	end)
	solo.Encore.Row2.Value.Text = `{if okE and gates then gates else 0} gates`
	self:_paintRanked()
	frame.Header.Coins.Amount.Text = commas(tonumber(LOCAL_PLAYER:GetAttribute("Coins")) or 0)
	self:_showTab(self._openTab or spec.Tab)
	self._openTab = nil
end

-- tab: open on this tab ("Ranked" when coming back from the Ranks screen), else the last mode's
function Play:Activate(tab: string?)
	self._openTab = if type(tab) == "string" then tab else nil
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
