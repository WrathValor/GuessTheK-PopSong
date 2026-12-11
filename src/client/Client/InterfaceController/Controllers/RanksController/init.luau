--| RanksController ("Ranks")
-- The ranked info screen (design board "132j · Ranked · info screen"): every tier as a photocard
-- (its art, the SP each division starts at, its season-end title), your rank with its progress,
-- and how SP moves, for either rank (DUEL / ENCORE tabs: SeasonConstants.RANKS, each its own SP).
-- You.Board opens Events › Ranked Season 1's Leaderboard on this rank.
-- Opened from PLAY › Ranked's rank panel or its ⓘ: interface:Open("Ranks", "Encore"?, "Play"); closing
-- then goes back to PLAY on the Ranked tab.
-- Reads the player's attributes (SeasonSP / SeasonPeakSP / SeasonDuels / SeasonWins, EncoreSP /
-- EncorePeakSP) and the tuning in SeasonConstants; nothing is asked of the server.
-- The UI lives in Studio (Interface.Frames.Ranks, built by ./Build).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local LOCAL_PLAYER = Players.LocalPlayer

local C = Color3.fromHex
local CREAM = C("FBF7F0")
local INK = C("1E1B2E")
local SAND = C("EDE7DC")
local TAB_COLOURS = { Duel = C("FF9EC4"), Encore = C("B9A6FF") }
local TITLE_WORDS = { "TITLE", "GOLD TITLE", "RAINBOW TITLE" }
local TITLE_NAMES = { "Normal", "Gold", "Rainbow" }

local function commas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function nice(info): string
	return info.Tier.Name .. (if info.Division ~= "" then " " .. info.Division else "")
end

local function attr(name: string): number
	return tonumber(LOCAL_PLAYER:GetAttribute(name)) or 0
end

-- each rank's three info cards (rich text)
local function bodies(mode: string): { [string]: string }
	local sp = SeasonConstants.SP
	local guard = sp.SAME_RIVAL
	local protection = `• <b>Trainee</b> losses cost half, <b>Rookie</b> three quarters.\n• Once you reach <b>Rookie</b> you can't drop back to Trainee.`
	local season = `• Your <b>peak tier</b> earns a title: Normal, <b>Gold</b> at Star and Icon, <b>Rainbow</b> at Legend.\n• SP starts again each season.\n• The top {SeasonConstants.BOARD_SIZE} show on the Ranks board.`
	if mode == "Encore" then
		local p = SeasonConstants.ENCORE_SP.PLACES
		return {
			How = `• 4 runners at your level, the same songs at every gate.\n• <b>1st +{p[1]}</b>, 2nd +{p[2]}, 3rd {p[3]}, 4th {p[4]}.\n• Racing above your level pays more. Leaving counts as last.`,
			Protection = protection,
			End = season .. "\n• Encore titles are separate from duel ones.",
		}
	end
	return {
		How = `• <b>Win +{sp.WIN}</b>, <b>loss −{sp.LOSS}</b>.\n• Beat a higher rank: up to <b>+{sp.GAP_CAP}</b> more. Lose to one: up to {sp.GAP_CAP} less.\n• Draws move nothing. Leaving counts as a loss.`,
		Protection = protection .. `\n• The same rival {guard[1]}+ times a day: SP halves. After {guard[2]} it stops.`,
		End = season,
	}
end

local Ranks = {}
Ranks.__index = Ranks

function Ranks.new()
	local self = setmetatable({}, Ranks)
	self.Name = "Ranks"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._mode = "Duel"
	return (self :: any) :: UITypes.Controller
end

function Ranks:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Ranks")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	for _, mode in { "Duel", "Encore" } do
		self._janitor:Add(self._frame.Tabs[mode].Activated:Connect(function()
			Sounds.Play("Click")
			self._mode = mode
			self:_paint()
		end))
	end
	-- the season's top 100 for this rank (Events › Ranked Season 1 › Leaderboard)
	self._janitor:Add(self._frame.You.Board.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Open("Events", if self._mode == "Encore" then "BoardEncore" else "Board")
	end))
	self._janitor:Add(self._frame.Header.Close.Activated:Connect(function()
		if self._from == "Play" then
			self._interface:Open("Play", "Ranked") -- (back where it was opened from)
		elseif self._from == "Events" then
			self._interface:Open("Events", "Ranked")
		else
			self._interface:Close()
		end
	end))
	for _, rank in SeasonConstants.RANKS do
		self._janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(rank.Attribute):Connect(function()
			if self.State == "Active" then
				self:_paint()
			end
		end))
	end
	-- the ladder cards' resting spots (yours is lifted)
	self._rest = {}
	for _, tier in SeasonConstants.TIERS do
		local card = self._frame.Ladder:FindFirstChild(tier.Name)
		if card then
			self._rest[tier.Name] = card.Position
		end
	end
end

function Ranks:_paint()
	local frame = self._frame
	local mode = self._mode
	local rank = SeasonConstants.RANKS[mode]
	local season = SeasonConstants.Current()
	local on = SeasonConstants.ENABLED

	for _, m in { "Duel", "Encore" } do
		local b = frame.Tabs[m]
		local active = m == mode
		b.BackgroundColor3 = if active then TAB_COLOURS[m] else CREAM
		b.BackgroundTransparency = if active then 0 else 0.25
		local shadow = frame.Tabs:FindFirstChild(m .. "Shadow")
		if shadow then
			shadow.Visible = active
		end
	end
	frame.Header.Kicker.Text = if on then `RANKED · {season.Name}` else "RANKED · COMING SOON"

	-- your rank
	local sp, peak = attr(rank.Attribute), attr(rank.PeakAttribute)
	local info = SeasonConstants.TierOf(sp)
	local you = frame.You
	you.Kind.Text = if mode == "Duel" then "YOUR DUEL RANK" else "YOUR ENCORE RANK"
	you.Emblem.Image = (info.Tier.Emblems and info.Tier.Emblems[info.Division]) or info.Tier.Emblem or ""
	you.Tier.Text = info.Label
	you.SP.Text = `{commas(sp)} SP`
	you.Bar.Fill.BackgroundColor3 = info.Tier.Colour
	you.Bar.Fill.Size = UDim2.fromScale(math.clamp(info.Progress, 0, 1), 1)
	you.From.Text = `{info.Label} · {commas(info.Floor)}`
	if info.Next then
		you.To.Text = `{info.NextLabel} · {commas(info.Next)}`
		you.ToGo.Text = `{commas(info.Next - sp)} SP to {nice(SeasonConstants.TierOf(info.Next))}`
	else
		you.To.Text = ""
		you.ToGo.Text = "Top of the ladder"
	end
	local peakInfo = SeasonConstants.TierOf(peak)
	local titleTier = if peak > 0 then SeasonConstants.END_TITLE_TIER[peakInfo.Tier.Name] else nil
	local stats = {
		{ "Season peak", `{nice(peakInfo)} · {commas(peak)}` },
		if mode == "Duel"
			then { "Duels this season", `{commas(attr("SeasonWins"))}W · {commas(math.max(0, attr("SeasonDuels") - attr("SeasonWins")))}L` }
			else { "Matched by", "Encore rank" },
		{ "Season title so far", if titleTier then `{season.Badge} {rank.Title}{peakInfo.Tier.Name} · {TITLE_NAMES[titleTier]}` else "reach Rookie" },
	}
	for i, row in stats do
		you["Stat" .. i].Label.Text = row[1]
		you["Stat" .. i].Value.Text = row[2]
	end
	local ends = "SEASON COMING SOON"
	if on and season.Ends > 0 then
		local days = math.max(0, math.ceil((season.Ends - os.time()) / 86400))
		ends = `{string.upper(season.Name)} ENDS IN {days} DAY{if days == 1 then "" else "S"}`
	elseif on then
		ends = string.upper(season.Name)
	end
	you.Ends.Label.Text = ends

	-- the ladder
	for index, tier in SeasonConstants.TIERS do
		local card = frame.Ladder:FindFirstChild(tier.Name)
		if not card then
			continue
		end
		local mine = index == info.Index
		card.Band.Emblem.Image = (tier.Emblems and tier.Emblems.I) or tier.Emblem or ""
		card.Min.Text = `{commas(tier.Min)}+ SP`
		local floors = SeasonConstants.Floors(index)
		for d = 1, 3 do
			local row = card["Div" .. d]
			if #floors == 3 then
				row.Visible = true
				row.Label.Text = ({ "III", "II", "I" })[d]
				row.Value.Text = commas(floors[d])
			else
				-- Legend: no divisions
				row.Visible = d == 1
				row.Label.Text = ""
				row.Value.Text = ""
				if d == 1 then
					row.Label.Text = "Top of the ladder"
				end
			end
		end
		local t = SeasonConstants.END_TITLE_TIER[tier.Name]
		card.Reward.Label.Text = if t then `{season.Badge} {if mode == "Encore" then "ENCORE " else ""}{TITLE_WORDS[t]}` else "NO TITLE"
		card.Reward.BackgroundColor3 = if t then tier.Colour else SAND
		card.You.Visible = mine
		local rest = self._rest[tier.Name]
		if rest then
			card.Position = if mine then rest - UDim2.fromOffset(3, 6) else rest
			local shadow = frame.Ladder:FindFirstChild(tier.Name .. "Shadow")
			if shadow then
				shadow.Position = rest + (if mine then UDim2.fromOffset(5, 4) else UDim2.fromOffset(5, 5))
			end
		end
	end

	-- how it works
	for key, body in bodies(mode) do
		frame.Info[key].Body.Text = body
	end
end

-- from: "Play" when opened from PLAY › Ranked, "Events" from the Ranked Season page (closing goes back there)
function Ranks:Activate(mode: string?, from: string?)
	self._from = from
	if mode == "Duel" or mode == "Encore" then
		self._mode = mode
	end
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

function Ranks:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Ranks:Destroy()
	self._janitor:Destroy()
end

return Ranks
