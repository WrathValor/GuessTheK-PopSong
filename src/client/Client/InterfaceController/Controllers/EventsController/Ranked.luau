--| EventsController/Ranked
-- The Events screen's Ranked Season 1 page (design boards "140a · Events · Ranked Season 1 ·
-- missions", "140b · … Season Pass"; instances from Build.Ranked): Panel.Ranked over the
-- event's pages while List.Ranked is picked.
--   • Missions: SeasonConstants.MISSIONS, today's and the season's, from your save
--     (PlayerData.Season.Mission*); Claim pays Stars (SeasonRemote "Mission"), Go opens Play's
--     Ranked tab
--   • Season Pass: SeasonConstants.TRACK (free) and PREMIUM_TRACK, 7 tiers a page; a ready cell
--     claims its tier, Claim all claims every reached tier (SeasonRemote "Claim" / "ClaimAll");
--     the Premium Pass box buys SeasonConstants.PREMIUM (a developer product)
--   • Leaderboard (boards 140e/f): the season's top 100 by Duel SP or Encore SP (DUEL / ENCORE
--     switch), asked of Engine/SeasonService/Board (SeasonRemote "Board") at most every
--     BOARD_REFRESH seconds per mode; a podium for 1–3, rows from List.RowTemplate for 4–100,
--     and your place, the SP to pass the one above and the Top 100 cut-off
-- EventsController owns the screen and calls Ranked:Paint(); the SeasonRemote replies come
-- here.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local CardUpConstants = require(ReplicatedStorage.Constants.CardUpConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local Prices = require(ReplicatedStorage.Modules.Prices)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Cards = require(ReplicatedStorage.Modules.Library.Cards)
local CosmeticView = require(ReplicatedStorage.Modules.UI.CosmeticView)
local TitleChip = require(ReplicatedStorage.Modules.UI.TitleChip)
local TierShine = require(ReplicatedStorage.Modules.UI.TierShine)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local SeasonRemote = Bridgenet.ReferenceBridge("SeasonRemote")

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local PAPER = C("EFE7D4")
local YELLOW = C("FFE07A")
local GREY_TEXT = C("8B8499")
local CLAIM_BG = C("F2FFF5")
local PREMIUM_BG = C("F3EEFF")
local GREEN = C("2E9E55")
local PER_PAGE = 7
local TABS = { "Missions", "Pass", "Board" }
local MODE_COLOUR = { Duel = C("FF9EC4"), Encore = C("B9A6FF") }
local MINE = C("FFE07A") -- your own row
local ICONS = SeasonConstants.ICONS

-- a reward kind's picture
local KIND_ICON = {
	Coins = Currencies.Coins.Icon,
	Ticket = Currencies.Tickets.Icon,
	CardPoints = CardUpConstants.POINTS_ICON,
	Luck = "rbxassetid://136253068957955", -- the Luck potion (the event shop's)
	Pack = "rbxassetid://76102402433080", -- the Photobook pack (the event shop's)
	Banner = ICONS.Banner,
	Photocard = ICONS.Photocard,
	Title = ICONS.Title,
	Mic = ICONS.Mic,
	Set = ICONS.Stage,
	Stage = ICONS.Stage,
	Frame = ICONS.Frame,
}

-- --------------------------------- Helpers -------------------------------- --

local function fmt(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function left(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local d, h, m = s // 86400, (s % 86400) // 3600, (s % 3600) // 60
	if d > 0 then
		return `{d}d {h}h`
	elseif h > 0 then
		return `{h}h {m}m`
	end
	return `{math.max(1, m)}m`
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local function day(t: number): string
	local d = os.date("!*t", t - 1)
	return `{d.day} {MONTHS[d.month]}`
end

local function read(fn: () -> any, default: any): any
	local ok, value = pcall(fn)
	if ok and value ~= nil then
		return value
	end
	return default
end

-- what a reward cell says
local function rewardText(spec): string
	if spec.Kind == "Coins" then
		return fmt(spec.Amount or 0)
	elseif spec.Kind == "Ticket" then
		return `{spec.Amount or 1} ticket{if (spec.Amount or 1) == 1 then "" else "s"}`
	elseif spec.Kind == "CardPoints" then
		return `{spec.Amount or 0} card pts`
	elseif spec.Kind == "Luck" then
		return `{spec.Minutes or 0} min Luck`
	end
	-- "S1 Debut" → "S1 Debut photocard" / "… title" (the track names the item, not the kind)
	local name = spec.Name or spec.Kind
	local kind = if spec.Kind == "Photocard" then "photocard" elseif spec.Kind == "Title" then "title" else nil
	if kind and not string.find(string.lower(name), kind, 1, true) then
		name ..= " " .. kind
	end
	return name
end

-- a rank's emblem image for an SP total
local function emblem(info): string
	local tier = info.Tier
	return (tier.Emblems and tier.Emblems[info.Division]) or tier.Emblem or ""
end

-- your season, from the attributes SeasonService mirrors (+ the mission save)
local function state()
	local season = PlayerData.Season
	local today = math.floor(workspace:GetServerTimeNow() / 86400)
	local fresh = read(function()
		return season.MissionDay.Get()
	end, 0) == today
	local function map(node, ok: boolean)
		return if ok then read(function()
			return node.Get()
		end, {}) else {}
	end
	local function set(node, ok: boolean)
		local out = {}
		for _, id in map(node, ok) do
			out[id] = true
		end
		return out
	end
	local sameSeason = read(function()
		return season.Id.Get()
	end, "") == SeasonConstants.Current().Id
	return {
		Stars = LOCAL_PLAYER:GetAttribute("SeasonStars") or 0,
		Claimed = LOCAL_PLAYER:GetAttribute("SeasonClaimed") or 0,
		PremiumClaimed = LOCAL_PLAYER:GetAttribute("SeasonPremiumClaimed") or 0,
		Premium = LOCAL_PLAYER:GetAttribute("SeasonPremium") == true,
		Duel = LOCAL_PLAYER:GetAttribute("SeasonSP") or 0,
		Encore = LOCAL_PLAYER:GetAttribute("EncoreSP") or 0,
		Peaks = {
			Duel = math.max(LOCAL_PLAYER:GetAttribute("SeasonPeakSP") or 0, LOCAL_PLAYER:GetAttribute("SeasonSP") or 0),
			Encore = math.max(LOCAL_PLAYER:GetAttribute("EncorePeakSP") or 0, LOCAL_PLAYER:GetAttribute("EncoreSP") or 0),
		},
		Daily = map(season.MissionDaily, fresh and sameSeason),
		Total = map(season.MissionTotal, sameSeason),
		DailyClaimed = set(season.MissionDailyClaimed, fresh and sameSeason),
		MissionClaimed = set(season.MissionClaimed, sameSeason),
	}
end

-- --------------------------------- Class ---------------------------------- --
local Ranked = {}
Ranked.__index = Ranked

function Ranked.new(events, root: Frame, janitor)
	local self = setmetatable({}, Ranked)
	self._events = events
	self._root = root
	self._tab = "Missions"
	self._mode = "Duel" -- the Leaderboard's switch
	self._boards = {} :: { [string]: any } -- Board kind → the last packet
	self._boardAsked = {} :: { [string]: number }
	self._boardRows = {} :: { Instance }
	self._page = nil :: number?
	self._rows = {} :: { Instance }
	self._pending = {} :: { [string]: boolean }

	local tabs = root.Tabs
	for _, name in TABS do
		ButtonScale.Apply(tabs[name])
		janitor:Add(tabs[name].Activated:Connect(function()
			if self._tab ~= name then
				Sounds.Play("Click")
				self:Show(name)
			end
		end))
	end
	for _, mode in { "Duel", "Encore" } do
		local b = root.Board.Left.Switch[mode]
		ButtonScale.Apply(b)
		janitor:Add(b.Activated:Connect(function()
			if self._mode ~= mode then
				Sounds.Play("Click")
				self:SetMode(mode)
			end
		end))
	end

	local ranks = root.Banner.Chips.Ranks
	ButtonScale.Apply(ranks)
	janitor:Add(ranks.Activated:Connect(function()
		Sounds.Play("Click")
		events._interface:Open("Ranks", nil, "Events") -- (the ranked info screen: tiers + season-end titles; closing comes back here)
	end))

	local pass = root.Pass
	local maxPage = math.ceil(#SeasonConstants.TRACK / PER_PAGE)
	for name, step in { Prev = -1, Next = 1 } do
		local b = pass.Pager[name]
		ButtonScale.Apply(b)
		janitor:Add(b.Activated:Connect(function()
			Sounds.Play("Click")
			self._page = math.clamp((self._page or 1) + step, 1, maxPage)
			self:Paint()
		end))
	end
	ButtonScale.Apply(pass.ClaimAll)
	janitor:Add(pass.ClaimAll.Activated:Connect(function()
		if self._pending.ClaimAll then
			return
		end
		self._pending.ClaimAll = true
		Sounds.Play("Click")
		SeasonRemote:Fire({ Action = "ClaimAll" })
	end))
	for i = 1, PER_PAGE do
		local col = pass.Track["Col" .. i]
		for _, row in { "Free", "Premium" } do
			local cell = col[row]
			janitor:Add(cell.Activated:Connect(function()
				self:_claim(row, cell:GetAttribute("Tier"))
			end))
		end
	end
	local buy = pass.PremiumBox.Buy
	ButtonScale.Apply(buy)
	janitor:Add(buy.Activated:Connect(function()
		self:_buyPremium()
	end))

	janitor:Add(SeasonRemote:Connect(function(packet)
		self:_onResult(packet)
	end), "Disconnect") -- BridgeNet2 connections have no Destroy
	janitor:Add(Prices.Changed:Connect(function()
		if self._root.Visible then
			self:_paintPremiumBox(state())
		end
	end), "Disconnect")
	-- repaint as the season save moves
	for _, key in { "MissionDay", "MissionDaily", "MissionTotal", "MissionDailyClaimed", "MissionClaimed" } do
		local ok, conn = pcall(function()
			return PlayerData.Season[key].Observe(function()
				events:_changed()
			end)
		end)
		if ok and conn then
			janitor:Add(conn)
		end
	end
	for _, attribute in { "SeasonStars", "SeasonClaimed", "SeasonPremiumClaimed", "SeasonPremium", "SeasonSP", "SeasonPeakSP", "EncoreSP", "EncorePeakSP" } do
		janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(attribute):Connect(function()
			events:_changed()
		end))
	end
	return self
end

function Ranked:Show(tab: string)
	self._tab = tab
	local root = self._root
	root.Missions.Visible = tab == "Missions"
	root.Pass.Visible = tab == "Pass"
	root.Board.Visible = tab == "Board"
	if tab == "Board" then
		self:_requestBoard()
		self:_paintBoard()
	end
	for _, name in TABS do
		local b = root.Tabs[name]
		local on = name == tab
		b.BackgroundColor3 = if on then INK else PAPER
		b.Label.TextColor3 = if on then CREAM else INK
	end
end

-- the list card's chip + the header's balance (painted whether or not the page is open)
function Ranked:PaintList(card: GuiObject)
	local season = SeasonConstants.Current()
	local now = workspace:GetServerTimeNow()
	card.Title.Text = `Ranked Season {string.gsub(season.Badge or season.Id, "%D", "")}`
	card.Chip.Label.Text = if season.Ends > 0 then `LIVE · {left(season.Ends - now)} left` else "PRE-SEASON"
	card.Thumb.Icon.Image = emblem(SeasonConstants.TierOf(LOCAL_PLAYER:GetAttribute("SeasonSP") or 0))
end

function Ranked:Paint()
	local st = state()
	local root = self._root
	local season = SeasonConstants.Current()
	local now = workspace:GetServerTimeNow()

	-- banner
	local banner = root.Banner
	banner.Top.Title.Text = `Ranked Season {string.gsub(season.Badge or season.Id, "%D", "")}`
	banner.Top.Tag.Text = season.Name
	banner.Chips.Ends.Label.Text = if season.Ends > 0 then `Ends {day(season.Ends)} · {left(season.Ends - now)}` else "Pre-season"
	banner.Chips.Stars.Label.Text = `{fmt(st.Stars)} Stars`
	for _, mode in { "Duel", "Encore" } do
		local info = SeasonConstants.TierOf(st[mode])
		local card = banner[mode]
		card.Emblem.Image = emblem(info)
		card.Label.Text = info.Label
	end

	local missionsReady = self:_paintMissions(st)
	local passReady = self:_paintPass(st)
	for name, n in { Missions = missionsReady, Pass = passReady } do
		local count = root.Tabs[name].Count
		count.Text = tostring(n)
		count.Visible = n > 0
	end
	if self._tab == "Board" then
		self:_paintBoard()
	end
	return missionsReady + passReady
end

-- [[ Leaderboard ]]

local function avatarOf(userId: number): string
	return `rbxthumb://type=AvatarHeadShot&id={userId}&w=60&h=60`
end

local function paintTier(chip: Instance, sp: number)
	local info = SeasonConstants.TierOf(sp)
	chip.BackgroundColor3 = if info.Tier.Holo then C("FFF1A8") else info.Tier.Colour
	chip.Emblem.Image = emblem(info)
	chip.Label.Text = info.Label
end

function Ranked:SetMode(mode: string)
	self._mode = mode
	if self._tab == "Board" then
		self:_requestBoard()
		self:_paintBoard()
	end
end

-- the board comes from the server (Engine/SeasonService/Board), which only re-reads it every
-- BOARD_REFRESH seconds, so it's asked for at most that often per mode
function Ranked:_requestBoard()
	local kind = SeasonConstants.RANKS[self._mode].Board
	local now = os.clock()
	if self._boardAsked[kind] and now - self._boardAsked[kind] < SeasonConstants.BOARD_REFRESH then
		return
	end
	self._boardAsked[kind] = now
	SeasonRemote:Fire({ Action = "Board", Kind = kind })
end

function Ranked:_paintBoard()
	local mode = self._mode
	local rank = SeasonConstants.RANKS[mode]
	local packet = self._boards[rank.Board]
	local board = self._root.Board
	local left, right = board.Left, board.Right
	local unit = if mode == "Duel" then "SP" else "Encore SP"
	local accent = MODE_COLOUR[mode]

	-- the switch
	for name, colour in MODE_COLOUR do
		local b = left.Switch[name]
		local on = name == mode
		b.BackgroundColor3 = if on then colour else PAPER
		b.Row.Label.TextColor3 = if on then INK else GREY_TEXT
		local edge = b:FindFirstChildOfClass("UIStroke")
		if edge then
			edge.Enabled = on -- (the open mode is outlined inside the segmented track)
		end
		b.Row.Emblem.Image = emblem(SeasonConstants.TierOf(LOCAL_PLAYER:GetAttribute(SeasonConstants.RANKS[name].Attribute) or 0))
		b.Row.Emblem.Visible = b.Row.Emblem.Image ~= "" -- (an empty slot would push the word off centre)
	end

	-- your place
	local sp = LOCAL_PLAYER:GetAttribute(rank.Attribute) or 0
	local peak = math.max(sp, LOCAL_PLAYER:GetAttribute(rank.PeakAttribute) or 0)
	local info = SeasonConstants.TierOf(sp)
	local you = left.You
	local place = packet and packet.Rank
	you.Head.Text = `YOUR PLACE · {string.upper(mode)}`
	you.Chip.BackgroundColor3 = accent
	you.Emblem.Image = emblem(info)
	you.Place.Text = if place then `#{place}` else "Not ranked"
	you.Place.TextSize = if place then 38 else 24
	you.Tier.Text = `{info.Label} · {fmt(sp)} {unit}`
	local cutoff = packet and packet.Cutoff
	local entries = if packet then packet.Entries else {}
	local above = place and place > 1 and entries[place - 1]
	if place == 1 then
		you.ToGo.Text = "▲ You're #1. Hold on to it!"
		you.Bar.Fill.Size = UDim2.fromScale(1, 1)
	elseif above then
		local gap = math.max(1, above.Value - sp + 1)
		you.ToGo.Text = `▲ {fmt(gap)} {unit} to pass #{place - 1}`
		you.Bar.Fill.Size = UDim2.fromScale(math.clamp(sp / math.max(1, above.Value + 1), 0, 1), 1)
	elseif cutoff then
		local gap = math.max(1, cutoff - sp + 1)
		you.ToGo.Text = `{fmt(gap)} {unit} to reach the board`
		you.Bar.Fill.Size = UDim2.fromScale(math.clamp(sp / math.max(1, cutoff + 1), 0, 1), 1)
	else
		you.ToGo.Text = if sp > 0 then "Play ranked to get on the board" else "Win a ranked game to get on the board"
		you.Bar.Fill.Size = UDim2.fromScale(if sp > 0 then 1 else 0, 1)
	end
	you.Bar.Fill.BackgroundColor3 = accent
	you.Cut.Text = if cutoff then `{fmt(cutoff)} {unit}` else "Anyone with SP"
	you.Peak.Text = SeasonConstants.TierOf(peak).Label
	left.Note.Text = `Top {SeasonConstants.BOARD_SIZE} by {unit} this season. The board refreshes every minute and starts again when the season ends.`

	-- the top
	right.Head.Title.Text = `TOP {SeasonConstants.BOARD_SIZE} · RANKED {string.upper(mode)}`
	right.Head.Updated.Text = if packet then (if os.clock() - packet.At < 5 then "updated just now" else `updated {math.floor(os.clock() - packet.At)}s ago`) else "loading…"
	for i = 1, 3 do
		local card = right.Podium["Place" .. i]
		local entry = entries[i]
		local body = card.Body
		body.TierRow.Visible = entry ~= nil
		body.Avatar.Image = if entry then avatarOf(entry.UserId) else ""
		body.PlayerName.Text = if entry then entry.Name else "Open spot"
		body.Value.Text = if entry then `{fmt(entry.Value)} {if mode == "Duel" then "SP" else "ESP"}` else "—"
		if entry then
			paintTier(body.TierRow.Tier, entry.Value)
		end
	end
	local list = right.List
	for _, row in self._boardRows do
		row:Destroy()
	end
	table.clear(self._boardRows)
	for i = 4, #entries do
		local entry = entries[i]
		local row = list.RowTemplate:Clone()
		row.Name = "Row" .. i
		row.LayoutOrder = i
		row.Visible = true
		row.BackgroundColor3 = if entry.UserId == LOCAL_PLAYER.UserId then MINE else WHITE
		row.Rank.Text = tostring(i)
		row.Avatar.Image = avatarOf(entry.UserId)
		row.PlayerName.Text = entry.Name
		paintTier(row.TierRow.Tier, entry.Value)
		row.Value.Text = fmt(entry.Value)
		row.Parent = list
		table.insert(self._boardRows, row)
	end
	list.Empty.Visible = packet ~= nil and #entries == 0
	list.Empty.Text = if #entries == 0 then "Nobody's on the board yet. Win a ranked game to be first." else ""
end

-- [[ Missions ]]

function Ranked:_paintMissions(st): number
	local scroll = self._root.Missions
	for _, row in self._rows do
		row:Destroy()
	end
	table.clear(self._rows)
	local now = workspace:GetServerTimeNow()
	local nextDay = (math.floor(now / 86400) + 1) * 86400
	local ready, order = 0, 0
	local function head(label: string)
		order += 1
		local h = scroll.HeadTemplate:Clone()
		h.Name = "Head"
		h.LayoutOrder = order
		h.Label.Text = label
		h.Visible = true
		h.Parent = scroll
		table.insert(self._rows, h)
	end
	local function row(m, daily: boolean)
		order += 1
		local claimed = if daily then st.DailyClaimed[m.Id] else st.MissionClaimed[m.Id]
		local raw, goal = SeasonConstants.MissionProgress(m, if daily then st.Daily else st.Total, st.Peaks)
		local have = math.min(raw, goal)
		local done = have >= goal
		local r = scroll.RowTemplate:Clone()
		r.Name = "Row_" .. m.Id
		r.LayoutOrder = order
		r.Visible = true
		r.Text.Text = m.Text
		r.Hint.Text = m.Hint or ""
		r.Hint.Visible = m.Hint ~= nil
		r.Text.Position = UDim2.fromOffset(16, if m.Hint then 10 else 20)
		r.Bar.Fill.Size = UDim2.fromScale(have / goal, 1)
		r.Bar.Fill.Visible = have > 0
		r.Count.Text = `{fmt(have)} / {fmt(goal)}`
		r.Reward.Amount.Text = fmt(m.Stars)
		local action = r.Action
		local key = "Mission:" .. m.Id
		if claimed then
			action.BackgroundColor3 = PAPER
			action.Label.Text = "Done"
			action.Label.TextColor3 = GREY_TEXT
			r.ActionShadow.Visible = false
			for _, d in r:GetDescendants() do
				if d:IsA("TextLabel") and d.Parent ~= action then
					d.TextTransparency = 0.45
				elseif d:IsA("ImageLabel") then
					d.ImageTransparency = 0.45
				end
			end
		elseif done then
			ready += 1
			action.BackgroundColor3 = MINT
			action.Label.Text = if self._pending[key] then "..." else "Claim"
			r.BackgroundColor3 = CLAIM_BG
		else
			action.BackgroundColor3 = WHITE
			action.Label.Text = "Go"
		end
		ButtonScale.Apply(action)
		action.Activated:Connect(function()
			if claimed then
				return
			elseif done then
				if self._pending[key] then
					return
				end
				self._pending[key] = true
				Sounds.Play("Click")
				SeasonRemote:Fire({ Action = "Mission", Id = m.Id })
				action.Label.Text = "..."
			else
				Sounds.Play("Click")
				self._events._interface:Open("Play", "Ranked")
			end
		end)
		r.Parent = scroll
		table.insert(self._rows, r)
	end
	-- ready ones first, then in order, claimed last
	local function sorted(list, daily: boolean)
		local out = table.clone(list)
		local index = {}
		for i, m in list do
			index[m] = i
		end
		local function rank(m): number
			if (if daily then st.DailyClaimed[m.Id] else st.MissionClaimed[m.Id]) then
				return 2
			end
			local have, goal = SeasonConstants.MissionProgress(m, if daily then st.Daily else st.Total, st.Peaks)
			return if have >= goal then 0 else 1
		end
		table.sort(out, function(a, b)
			local ra, rb = rank(a), rank(b)
			if ra ~= rb then
				return ra < rb
			end
			return index[a] < index[b]
		end)
		return out
	end
	head(`DAILY · RESETS IN {left(nextDay - now)}`)
	for _, m in sorted(SeasonConstants.MISSIONS.Daily, true) do
		row(m, true)
	end
	local season = SeasonConstants.Current()
	head(if season.Ends > 0 then `SEASON · UNTIL {string.upper(day(season.Ends))}` else "SEASON")
	for _, m in sorted(SeasonConstants.MISSIONS.Season, false) do
		row(m, false)
	end
	return ready
end

-- [[ Season Pass ]]

local function paintCell(cell, spec, n: number, claimed: boolean, ready: boolean, locked: boolean, premium: boolean)
	cell.Visible = spec ~= nil
	if not spec then
		return
	end
	cell:SetAttribute("Tier", n)
	cell.Icon.Image = KIND_ICON[spec.Kind] or ""
	-- a pack: the Packs page's own pack art (Build.RankedPackArt) in place of the icon
	local packArt = cell:FindFirstChild("PackArt")
	local isPack = spec.Kind == "Pack" and packArt ~= nil
	if packArt then
		packArt.Visible = isPack
	end
	-- a title: your name over the chip, like Level Rewards (the S1 titles in their own look)
	local titleArt = cell:FindFirstChild("TitleArt")
	local isTitle = spec.Kind == "Title" and spec.Title ~= nil and titleArt ~= nil
	if titleArt then
		titleArt.Visible = isTitle
		if isTitle then
			titleArt.Player.Text = LOCAL_PLAYER.DisplayName
			local chip = titleArt.Chip
			chip.Text = spec.Title
			if TitleChip.TITLE_LOOKS[spec.Title] then
				TitleChip.Paint(chip, spec.Title, Cards.LEVELS[spec.TitleTier or 1])
			else
				TierShine.Apply(chip, chip.Rainbow, Cards.LEVELS[spec.TitleTier or 1], Color3.fromHex("FFE07A"))
			end
		end
	end
	-- a stage / mic: the real 3D model (CosmeticView)
	local modelArt = cell:FindFirstChild("ModelArt")
	local item = if spec.Kind == "Stage" or spec.Kind == "Mic" then spec[spec.Kind] else nil
	local isModel = item ~= nil and modelArt ~= nil
	if modelArt then
		modelArt.Visible = isModel
		if isModel then
			CosmeticView.Show(modelArt, spec.Kind, item)
		else
			CosmeticView.Clear(modelArt)
		end
	end
	cell.Icon.Visible = not (isPack or isTitle or isModel)
	cell.Amount.Text = rewardText(spec)
	cell.Big.Enabled = spec.Big == true and not ready
	cell.BackgroundColor3 = if ready then CLAIM_BG elseif spec.Big then WHITE elseif premium then PREMIUM_BG else WHITE
	cell.UIStroke.Color = if ready then GREEN else INK
	cell.UIStroke.Thickness = if ready then 4 else 3
	cell.Done.Visible = claimed
	cell.Lock.Visible = locked and not claimed
	cell.Ready.Visible = ready
	cell.Amount.Visible = not ready and not (isTitle or isModel) -- (the art says what it is)
end

function Ranked:_paintPass(st): number
	local pass = self._root.Pass
	local cost = SeasonConstants.STARS_PER_MILESTONE
	local total = #SeasonConstants.TRACK
	local reached = math.min(total, math.floor(st.Stars / cost))

	-- progress
	pass.Progress.Tier.Text = `Tier {reached} of {total}`
	if reached >= total then
		pass.Progress.Stars.Text = "Every tier reached"
		pass.Progress.Bar.Fill.Size = UDim2.fromScale(1, 1)
	else
		local into = st.Stars - reached * cost
		pass.Progress.Stars.Text = `{fmt(into)} / {fmt(cost)} Stars to tier {reached + 1}`
		pass.Progress.Bar.Fill.Size = UDim2.fromScale(into / cost, 1)
	end
	pass.Progress.Bar.Fill.Visible = st.Stars > reached * cost or reached >= total

	-- what's claimable now
	local readyFree = math.max(0, reached - st.Claimed)
	local readyPremium = if st.Premium then math.max(0, math.min(reached, #SeasonConstants.PREMIUM_TRACK) - st.PremiumClaimed) else 0
	local ready = readyFree + readyPremium
	pass.ClaimAll.Label.Text = if self._pending.ClaimAll then "..." else "Claim all"
	pass.ClaimAll.BackgroundColor3 = if ready > 0 then MINT else PAPER

	-- the page: where you are, until you page yourself
	local maxPage = math.ceil(total / PER_PAGE)
	self._page = self._page or math.clamp(math.floor(math.min(st.Claimed, reached) / PER_PAGE) + 1, 1, maxPage)
	local first = (self._page - 1) * PER_PAGE
	pass.Pager.Page.Text = `Tiers {first + 1}–{math.min(total, first + PER_PAGE)}`
	pass.Pager.Prev.Visible = self._page > 1
	pass.Pager.Next.Visible = self._page < maxPage
	for _, name in { "PrevShadow", "NextShadow" } do
		local shadow = pass.Pager:FindFirstChild(name)
		if shadow then
			shadow.Visible = pass.Pager[string.gsub(name, "Shadow", "")].Visible
		end
	end
	for i = 1, PER_PAGE do
		local n = first + i
		local col = pass.Track["Col" .. i]
		col.Visible = SeasonConstants.TRACK[n] ~= nil
		col.Tier.Text = tostring(n)
		col.Tier.BackgroundColor3 = if n <= reached then YELLOW else PAPER
		paintCell(col.Free, SeasonConstants.TRACK[n], n, n <= st.Claimed, n <= reached and n == st.Claimed + 1, false, false)
		paintCell(col.Premium, SeasonConstants.PREMIUM_TRACK[n], n, n <= st.PremiumClaimed, st.Premium and n <= reached and n == st.PremiumClaimed + 1, not st.Premium, true)
	end

	-- the next big reward (either row) not yet reached
	local nextBig, nextN = nil, nil
	for n = reached + 1, total do
		local spec = SeasonConstants.TRACK[n]
		if spec and spec.Big then
			nextBig, nextN = spec, n
			break
		end
	end
	local ahead = pass.Ahead
	ahead.Tier.Visible = nextBig ~= nil
	ahead.Tier.Text = tostring(nextN or "")
	ahead.Label.Text = if nextBig then rewardText(nextBig) else "You've reached every big reward"

	self:_paintPremiumBox(st)
	return ready
end

function Ranked:_paintPremiumBox(st)
	local box = self._root.Pass.PremiumBox
	local spec = SeasonConstants.PREMIUM
	if st.Premium then
		box.Title.Text = `{spec.Name} · yours`
		box.Sub.Text = "The premium row is unlocked for this season. Claim each tier as you reach it."
		box.Buy.Label.Text = "Owned"
		box.Buy.BackgroundColor3 = PAPER
		return
	end
	box.Title.Text = spec.Name
	box.Sub.Text = "Unlocks the premium row. Tiers you've passed are claimable at once. Never touches SP."
	box.Buy.BackgroundColor3 = MINT
	if (spec.ProductId or 0) <= 0 then
		box.Buy.Label.Text = "Soon"
		return
	end
	local price = Prices.Get("Product", spec.ProductId)
	box.Buy.Label.Text = if price then `R$ {fmt(price)}` elseif (spec.Robux or 0) > 0 then `R$ {fmt(spec.Robux)}` else "..."
end

function Ranked:_claim(row: string, n: number?)
	if not n then
		return
	end
	local st = state()
	local reached = math.floor(st.Stars / SeasonConstants.STARS_PER_MILESTONE)
	local claimed = if row == "Premium" then st.PremiumClaimed else st.Claimed
	if row == "Premium" and not st.Premium then
		Sounds.Play("Wrong")
		Notify.Toast("Get the Premium Pass to claim this row", { Kind = "Neutral" })
		return
	end
	if n ~= claimed + 1 or n > reached then
		if n <= claimed then
			return
		end
		Sounds.Play("Wrong")
		Notify.Toast(if n > reached then `{fmt(n * SeasonConstants.STARS_PER_MILESTONE - st.Stars)} more Stars to reach tier {n}` else "Claim the earlier tiers first", { Kind = "Neutral" })
		return
	end
	local key = `Claim:{row}`
	if self._pending[key] then
		return
	end
	self._pending[key] = true
	Sounds.Play("Click")
	SeasonRemote:Fire({ Action = "Claim", N = n, Row = row })
end

function Ranked:_buyPremium()
	local st = state()
	local spec = SeasonConstants.PREMIUM
	if st.Premium then
		return
	end
	if (spec.ProductId or 0) <= 0 then
		Sounds.Play("Wrong")
		Notify.Toast("The Premium Pass is coming soon", { Kind = "Neutral" })
		return
	end
	Sounds.Play("Click")
	MarketplaceService:PromptProductPurchase(LOCAL_PLAYER, spec.ProductId)
end

function Ranked:_onResult(packet)
	if type(packet) ~= "table" or packet.Message ~= "Result" then
		return
	end
	local action = packet.Action
	if action == "Placement" then
		-- a Top 100 reward paid at season end (Engine/SeasonService.PayPlacements)
		Sounds.Play("Success")
		Notify.Show("Success", "Top 100 reward", packet.Text)
		return
	elseif action == "Board" then
		if packet.Ok and type(packet.Board) == "table" then
			self._boards[packet.Board.Kind or "SP"] = packet.Board
			self._boards[packet.Board.Kind or "SP"].At = os.clock()
			if self._root.Visible and self._tab == "Board" then
				self:_paintBoard()
			end
		end
		return
	elseif action == "Mission" then
		self._pending["Mission:" .. tostring(packet.Id)] = nil
	elseif action == "Claim" then
		self._pending[`Claim:{packet.Row or "Free"}`] = nil
	elseif action == "ClaimAll" then
		self._pending.ClaimAll = nil
	else
		return
	end
	-- (the Season screen claims too, and toasts there)
	if not self._root.Visible or self._events.State == "Inactive" then
		return
	end
	if packet.Ok then
		Sounds.Play("Success")
		if action == "Mission" then
			Notify.Toast(`+{fmt(packet.Stars or 0)} Stars · {packet.Text}`, { Kind = "Success", Silent = true })
		elseif action == "Claim" then
			local spec = SeasonConstants.Row(packet.Row)[packet.N]
			Notify.Toast(if spec then `Tier {packet.N}: {rewardText(spec)}` else "Claimed!", { Kind = "Success", Silent = true })
		else
			Notify.Toast(packet.Text or "Claimed!", { Kind = "Success", Silent = true })
		end
	else
		Sounds.Play("Wrong")
		Notify.Toast(packet.Text or "That didn't work", { Kind = "Error" })
	end
	self._events:_changed()
end

return Ranked
