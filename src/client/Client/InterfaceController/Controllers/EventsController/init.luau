--| EventsController ("Events")
-- The Events screen (design boards "79a · Events · Christmas '26 missions", "79b · … shop",
-- built by ./Build): the live in-game event (Constants/LiveEvents, Engine/EventService).
--   • the list on the left: the live event, the next one ("soon"), and Fan Club (opens Quests)
--   • Missions: today's (reset at midnight UTC) and the whole event's, each with its progress,
--     reward and Claim / Go / Done. Go opens where you do it (a duel, Packs, the Binder, the shop tab)
--   • Shop: what the event currency buys; Winter packs are opened from the Packs screen
--     (straight into the Packs page's reveal)
-- Everything repaints from your data (PlayerData.Events) as it changes.
-- The HUD's event button opens it while an event is live (HUDController._bindEvent).
-- The list's Ranked Season entry (List.Ranked) swaps the panel for the season's ranked missions
-- and Season Pass (Panel.Ranked, ./Ranked); it's the page shown while no event is live.
--   Interface:Open("Events", "Shop" | "Ranked" | "Pass" | "Board" | "BoardEncore"?)

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local LiveEvents = require(ReplicatedStorage.Constants.LiveEvents)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Prices = require(ReplicatedStorage.Modules.Prices)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)
local CosmeticView = require(ReplicatedStorage.Modules.UI.CosmeticView)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local Ranked = require(script.Ranked)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local EventRemote = Bridgenet.ReferenceBridge("EventRemote")
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local PAPER = C("EFE7D4")
local GREY_TEXT = C("8B8499")
local CLAIM_BG = C("F2FFF5")

-- --------------------------------- Helpers -------------------------------- --

local function fmt(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- "23d 4h", "6h 12m", "12m"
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
	local d = os.date("!*t", t - 1) -- (the last day it's on: Ends is midnight)
	return `{d.day} {MONTHS[d.month]}`
end

-- reads a saved value, nil-safe (the mirror can be missing a key until it's first written)
-- a rarity's card colour, for the odds rows' dots (AlbumsController's STYLE; foils from CardDecor)
local RARITY_COLOUR = { selca = C("FFD2E5"), store = C("A7E9B8"), polaroid = C("FBF7F0") }

local function pct(p: number): string
	if p <= 0 then
		return "-"
	end
	-- two decimals, or up to four for the tiniest (a One of One's share of one album is ~0.001%),
	-- so a real chance never reads as 0%
	local s = string.format(if p * 100 < 0.01 then "%.4f" else "%.2f", p * 100)
	s = s:gsub("0+$", ""):gsub("%.$", "")
	return s .. "%"
end

-- the Luck you pull with: the upgrade, plus a running potion
local function currentLuck(): any
	local ends = LOCAL_PLAYER:GetAttribute("BoostLuck")
	local potion = type(ends) == "number" and ends > workspace:GetServerTimeNow()
	return Albums.Luck(Upgrades.Luck(Upgrades.Levels(PlayerData)), potion)
end

local function read(fn: () -> any, default: any): any
	local ok, value = pcall(fn)
	if ok and value ~= nil then
		return value
	end
	return default
end

local function live()
	local id = ReplicatedStorage:GetAttribute("LiveEvent")
	return if type(id) == "string" and id ~= "" then LiveEvents.Get(id) else nil
end

-- saved progress, for the live event only (an old event's is settled on the server)
local function state(event)
	local ev = PlayerData.Events
	local mine = read(function()
		return ev.Id.Get()
	end, "") == event.Id
	local today = read(function()
		return ev.Day.Get()
	end, 0) == LiveEvents.Day(workspace:GetServerTimeNow())
	local function map(node, fresh: boolean)
		return if mine and fresh then read(function()
			return node.Get()
		end, {}) else {}
	end
	local function set(node, fresh: boolean)
		local out = {}
		for _, id in map(node, fresh) do
			out[id] = true
		end
		return out
	end
	return {
		Cards = read(function()
			return PlayerData.Inventory.Cards.Get()
		end, {}), -- (an All mission counts the set's people you own: LiveEvents.Progress)
		Daily = map(ev.Daily, today),
		Total = map(ev.Total, true),
		DailyClaimed = set(ev.DailyClaimed, today),
		Claimed = set(ev.Claimed, true),
		Bought = map(ev.Bought, true),
		BoughtToday = map(ev.BoughtToday, today),
	}
end

-- ---------------------------------- Class --------------------------------- --

local Events = {}
Events.__index = Events

function Events.new()
	local self = setmetatable({}, Events)
	self.Name = "Events"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._tab = "Missions"
	self._view = "Event" -- or "Ranked": which list entry the panel shows
	self._ranked = nil :: any
	self._pending = {} :: { [string]: boolean } -- claims / buys sent, waiting on the server
	self._rows = {} :: { Instance }
	self._items = {} :: { [string]: Instance }
	return (self :: any) :: UITypes.Controller
end

-- through the game's one notification stack (Modules/UI/Notify)
-- (Silent after a claim/buy: GiftClaim / MarketBuy already played)
function Events:_toast(message: string, kind: Notify.Kind?, silent: boolean?)
	Notify.Toast(message, { Kind = kind, Silent = silent })
end

function Events:_show(tab: string)
	self._tab = tab
	self:_hideOdds()
	local panel = self._frame.Panel
	panel.Missions.Visible = tab == "Missions"
	panel.Shop.Visible = tab == "Shop"
	for _, name in { "Missions", "Shop" } do
		local b = panel.Tabs[name]
		local on = name == tab
		b.BackgroundColor3 = if on then INK else PAPER
		b.Label.TextColor3 = if on then CREAM else INK
	end
end

-- [[ The pack's odds ]]

-- ", Selca or better" when the set's card has a rarity floor (Pack.CardMin above Standard);
-- "" when any rarity can turn up
local function floorText(event): string
	local min = Albums.Rarity(event.Pack.CardMin)
	if not min or Albums.RarityRank(min.Key) <= 1 then
		return ""
	end
	return `, {min.Name} or better`
end

-- cards 1-4 roll like any gen pack; the last is the set's card, at Pack.CardMin or better
function Events:_showOdds(link: GuiObject)
	local event = live()
	local pop = self._frame.OddsPop
	if not event then
		return
	end
	local size = AlbumConstants.PACK_SIZE
	local luck = currentLuck() -- (the odds you pull with, potion included)
	local each = Albums.LastOdds(1, nil, nil, nil, luck)
	local last = Albums.LastOdds(1, nil, event.Pack.CardMin, nil, luck)
	pop.Title.Text = event.Pack.Name
	pop.Header.Each.Text = `CARDS 1-{size - 1}`
	pop.Header.Last.Text = string.upper(event.Set or event.Name)
	for i, entry in Albums.RarityOdds(nil, nil, luck) do
		local r = pop:FindFirstChild("Row" .. i)
		if r then
			local key = entry.Rarity.Key
			r.Label.Text = entry.Rarity.Name
			r.Each.Text = pct(each[key] or 0)
			r.Last.Text = pct(last[key] or 0)
			local foil = CardDecor.FOILS[key]
			r.Dot.BackgroundColor3 = if foil then WHITE else (RARITY_COLOUR[key] or WHITE)
			r.Dot.Foil.Enabled = foil ~= nil
			if foil then
				r.Dot.Foil.Color = foil
			end
		end
	end
	pop.Note.Text = `{size} cards: {size - 1} from every group, then 1 {event.Set or event.Name} card{floorText(event)}. These cards only come from this pack.`
	self:_place(pop, link)
end

-- what the pack gives: the chance of a set card, who can be on it (people with card art), then
-- the chance of any other card
function Events:_showContents(link: GuiObject)
	local event = live()
	if not event then
		return
	end
	local pop = self._frame.ContentsPop
	local list = pop.List
	local size = AlbumConstants.PACK_SIZE
	local setName = event.Set or event.Name
	list.Title.Text = event.Pack.Name
	list.Event.Label.Text = `{setName} card`
	list.Event.Chance.Text = pct(1 / size)
	local names = {}
	for _, album in Albums.EventAlbums(event.Id) do
		for _, member in album.Members do
			if (member.Art or "") ~= "" then
				table.insert(names, member.Name)
			end
		end
	end
	table.sort(names, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	list.Names.Text = table.concat(names, " · ")
	list.Other.Label.Text = "Any other card"
	list.Other.Chance.Text = pct((size - 1) / size)
	local floor = floorText(event)
	list.Note.Text = `Every pack has {size} cards: 1 {setName} card{if floor ~= "" then ` ({string.sub(floor, 3)})` else ""}, then {size - 1} from every group.`
	self:_place(pop, link)
end

-- shows a pop-up beside its link, kept on the canvas (one at a time)
function Events:_place(pop: GuiObject, link: GuiObject)
	self:_hideOdds()
	local root = self._frame
	local scale = root.AbsoluteSize.X / 1280
	if scale <= 0 then
		return
	end
	pop.Visible = true
	local at = (link.AbsolutePosition - root.AbsolutePosition) / scale
	local w, h = pop.AbsoluteSize.X / scale, pop.AbsoluteSize.Y / scale
	local x = math.clamp(at.X + link.AbsoluteSize.X / scale + 12, 16, 1280 - w - 16)
	pop.Position = UDim2.fromOffset(x, math.clamp(at.Y - 40, 16, 720 - h - 16))
	self._oddsLink = link
end

-- hides the pop-ups (only if `link` is the one showing, when given)
function Events:_hideOdds(link: GuiObject?)
	if link == nil or self._oddsLink == link then
		self._frame.OddsPop.Visible = false
		self._frame.ContentsPop.Visible = false
		self._oddsLink = nil
	end
end

-- [[ Header, list + banner ]]

-- live vs upcoming: which parts show (the tabs, pages and balances only while it's live)
function Events:_mode(isLive: boolean)
	local f = self._frame
	local panel = f.Panel
	panel.Tabs.Visible = isLive
	panel.Upcoming.Visible = not isLive
	if not isLive then
		panel.Missions.Visible = false
		panel.Shop.Visible = false
		self:_hideOdds()
	else
		self:_show(self._tab or "Missions")
	end
	f.Header.Balance.Visible = isLive
	panel.Banner.Chips.Balance.Visible = isLive
	f.List.Live.Chip.BackgroundColor3 = if isLive then MINT else C("FFE07A")
end

-- no event live: the next one, as a preview (the Events button always shows: HUDController)
function Events:_paintUpcoming(nextEv)
	local f = self._frame
	local now = workspace:GetServerTimeNow()
	self:_mode(false)
	local banner = f.Panel.Banner
	local up = f.Panel.Upcoming.Body
	local list = f.List
	if nextEv then
		banner.Title.Text = nextEv.Name
		banner.Blurb.Text = nextEv.Blurb
		banner.Chips.Ends.Label.Text = `Starts {day(nextEv.Starts + 1)} · {left(nextEv.Starts - now)}`
		up.IconHolder.Box.Icon.Image = nextEv.Icon or nextEv.Currency.Icon
		up.When.Text = `Starts in {left(nextEv.Starts - now)}`
		up.Sub.Text = `Missions, the {nextEv.Currency.Name} shop and {nextEv.Pack.Name}s open on {day(nextEv.Starts + 1)}.`
		list.Live.Title.Text = nextEv.Name
		list.Live.Chip.Label.Text = `SOON · {left(nextEv.Starts - now)}`
		list.Live.Thumb.Icon.Image = nextEv.Icon or nextEv.Currency.Icon
	else
		banner.Title.Text = "Events"
		banner.Blurb.Text = "Limited-time missions and a shop to spend what you earn."
		banner.Chips.Ends.Label.Text = "Nothing on right now"
		up.When.Text = "No event right now"
		up.Sub.Text = "New events show up here. Fan Club quests are always on."
		list.Live.Title.Text = "Next event"
		list.Live.Chip.Label.Text = "SOON"
	end
end

function Events:_paintTop(event)
	local f = self._frame
	local now = workspace:GetServerTimeNow()
	self:_mode(true)
	local balance = Currencies.Count(LOCAL_PLAYER, "EventCurrency")
	f.Header.Balance.Amount.Text = fmt(balance)
	f.Header.Balance.Icon.Image = event.Currency.Icon
	local banner = f.Panel.Banner
	banner.Title.Text = event.Name
	banner.Blurb.Text = event.Blurb
	banner.Chips.Ends.Label.Text = `Ends {day(event.Ends)} · {left(event.Ends - now)}`
	banner.Chips.Balance.Label.Text = `{fmt(balance)} {if balance == 1 then event.Currency.Name else event.Currency.Plural}`
	banner.Chips.Balance.Icon.Image = event.Currency.Icon
	local list = f.List
	list.Live.Title.Text = event.Name
	list.Live.Chip.Label.Text = `LIVE · {left(event.Ends - now)} left`
	list.Live.Thumb.Icon.Image = event.Icon or event.Currency.Icon
	local nextOne = LiveEvents.Next(os.time())
	if nextOne and nextOne.Id ~= event.Id then
		list.Soon.Title.Text = nextOne.Name
		list.Soon.Line.Text = `Starts {day(nextOne.Starts + 1)}`
	end
end

-- [[ Missions ]]

-- what a mission's Go opens
function Events:_go(where: string?)
	Sounds.Play("Click")
	if where == "Shop" then
		self:_show("Shop")
		self:_paint()
	elseif where == "Packs" then
		self._interface:Open("Albums", { Page = "Shop" })
	elseif where == "Binder" then
		self._interface:Open("Binder")
	elseif where == "DailySong" then
		self._interface:Open("DailySong", { Advent = true })
	elseif where == "Play" then
		self._interface:Close(self.Name)
		QueueRemote:Fire("QuickPlay")
	end
end

function Events:_paintMissions(event, st)
	local scroll = self._frame.Panel.Missions
	for _, row in self._rows do
		row:Destroy()
	end
	table.clear(self._rows)
	local now = workspace:GetServerTimeNow()
	local nextDay = (LiveEvents.Day(now) + 1) * 86400
	local ready = 0
	local order = 0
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
		local counts = if daily then st.Daily else st.Total
		local claimed = if daily then st.DailyClaimed[m.Id] else st.Claimed[m.Id]
		local raw, goal = LiveEvents.Progress(event, m, counts, st.Cards)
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
		-- the reward: a title (its Hint lists the rest), currency, or packs
		if m.Reward.Title then
			r.Reward.Icon.Image = event.Icon or event.Currency.Icon
			r.Reward.Amount.Text = "Title"
		elseif (m.Reward.Packs or 0) > 0 then
			r.Reward.Icon.Image = event.Pack.Icon
			r.Reward.Amount.Text = `×{m.Reward.Packs}`
		else
			r.Reward.Icon.Image = event.Currency.Icon
			r.Reward.Amount.Text = fmt(m.Reward.Currency or 0)
		end
		local action = r.Action
		local pending = self._pending["Claim:" .. m.Id]
		if claimed then
			action.BackgroundColor3 = PAPER
			action.Label.Text = "Done"
			action.Label.TextColor3 = GREY_TEXT
			r.ActionShadow.Visible = false
			r.BackgroundColor3 = WHITE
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
			action.Label.Text = if pending then "..." else "Claim"
			r.BackgroundColor3 = CLAIM_BG
		else
			action.BackgroundColor3 = WHITE
			action.Label.Text = "Go"
			action.Visible = m.Go ~= nil
			r.ActionShadow.Visible = m.Go ~= nil
		end
		ButtonScale.Apply(action)
		action.Activated:Connect(function()
			if claimed then
				return
			elseif done then
				if self._pending["Claim:" .. m.Id] then
					return
				end
				self._pending["Claim:" .. m.Id] = true
				Sounds.Play("Click")
				EventRemote:Fire({ Action = "Claim", Id = m.Id })
				action.Label.Text = "..."
			else
				self:_go(m.Go)
			end
		end)
		r.Parent = scroll
		table.insert(self._rows, r)
	end
	head(`DAILY · RESETS IN {left(nextDay - now)}`)
	for _, m in event.Daily do
		row(m, true)
	end
	head(`{string.upper(event.Name)} · ALL EVENT`)
	-- (the whole-set mission always on top, then ready ones, then the rest in order, claimed last)
	local list = table.clone(event.Missions)
	local function rank(m): number
		if m.All then
			return -1
		elseif st.Claimed[m.Id] then
			return 2
		end
		local have, goal = LiveEvents.Progress(event, m, st.Total, st.Cards)
		return if have >= goal then 0 else 1
	end
	local index = {}
	for i, m in event.Missions do
		index[m] = i
	end
	table.sort(list, function(a, b)
		local ra, rb = rank(a), rank(b)
		if ra ~= rb then
			return ra < rb
		end
		return index[a] < index[b]
	end)
	for _, m in list do
		row(m, false)
	end
	local count = self._frame.Panel.Tabs.Missions.Count
	count.Text = tostring(ready)
	count.Visible = ready > 0
	return ready
end

-- [[ Shop ]]

local function owns(item): boolean
	if item.Kind == "Set" then
		return read(function()
			return PlayerData.Inventory.Sets.Has(item.Set)
		end, false)
	elseif item.Kind == "Title" then
		return read(function()
			return PlayerData.Inventory.Titles.Has(item.Title)
		end, false)
	end
	return false
end

function Events:_buy(event, item)
	if self._pending["Buy:" .. item.Id] then
		return
	end
	self._pending["Buy:" .. item.Id] = true
	Sounds.Play("Click")
	EventRemote:Fire({ Action = "Buy", Id = item.Id })
end

-- the "Get Snowflakes" section: ShopCatalog.EventCurrencyBundles for Robux, small to big in the
-- 2 × 2 grid and the Big one beside it (live prices, Modules/Prices). Each says how much more it
-- gives per Robux than the smallest.
function Events:_paintRobux(event)
	local shop = self._frame.Panel.Shop
	shop.RobuxHead.Text.Title.Text = `Get {event.Currency.Plural}`
	shop.RobuxHead.Text.Sub.Text = `Short on {event.Currency.Plural}? Top up with Robux.`
	self._bundles = self._bundles or {}
	local list = ShopCatalog.EventCurrencyBundles
	local base = list[1]
	local basePrice = base and Prices.Get("Product", base.ProductId)
	for i, bundle in list do
		local cell = self._bundles[bundle.Id]
		if not cell then
			cell = if bundle.Big then shop.Robux.BigTemplate:Clone() else shop.Robux.Grid.BundleTemplate:Clone()
			cell.Name = "Bundle_" .. bundle.Id
			cell.LayoutOrder = i
			cell.Visible = true
			cell.Parent = if bundle.Big then shop.Robux else shop.Robux.Grid
			self._bundles[bundle.Id] = cell
			ButtonScale.Apply(cell.Card.Buy)
			cell.Card.Buy.Activated:Connect(function()
				if (bundle.ProductId or 0) <= 0 or not live() then
					Sounds.Play("Wrong")
					Juice.Shake(cell.Card.Buy, 0.12)
					return
				end
				Sounds.Play("Click")
				MarketplaceService:PromptProductPurchase(LOCAL_PLAYER, bundle.ProductId)
			end)
		end
		local card = cell.Card
		cell.Tag.Visible = bundle.Tag ~= nil
		cell.Tag.Text = bundle.Tag or ""
		card.Amount.Text = fmt(bundle.Amount)
		card.Unit.Text = event.Currency.Plural
		card.PileBox.Pile.Image = bundle.Pile or event.Currency.Icon
		local line = card:FindFirstChild("Line")
		if line then
			local packPrice = 0
			for _, item in event.Shop do
				if item.Kind == "Pack" then
					packPrice = item.Price
				end
			end
			line.Text = if packPrice > 0 then `Enough for {bundle.Amount // packPrice} {event.Pack.Name}s` else ""
		end
		local price, forSale = Prices.Get("Product", bundle.ProductId)
		local ok = (bundle.ProductId or 0) > 0 and price ~= nil
		card.Buy.Icon.Visible = ok
		card.Buy.Price.Text = if ok then fmt(price :: number) elseif (bundle.ProductId or 0) > 0 and forSale == nil then "…" else "Soon"
		card.Buy.BackgroundColor3 = if ok then MINT else PAPER
		card.BuyShadow.Visible = ok
		-- "+16% MORE" per Robux than the smallest (once both prices are in)
		local more = 0
		if ok and basePrice and basePrice > 0 and bundle ~= base and (price :: number) > 0 then
			more = math.floor(((bundle.Amount / (price :: number)) / (base.Amount / basePrice) - 1) * 100 + 0.5)
		end
		cell.Bonus.Visible = more >= 1
		cell.Bonus.Text = `+{more}% MORE`
	end
end

function Events:_paintShop(event, st)
	local scroll = self._frame.Panel.Shop.Grid
	local balance = Currencies.Count(LOCAL_PLAYER, "EventCurrency")
	for i, item in event.Shop do
		local cell = self._items[item.Id]
		if not cell then
			cell = scroll.ItemTemplate:Clone()
			cell.Name = "Item_" .. item.Id
			cell.LayoutOrder = i
			cell.Visible = true
			cell.Parent = scroll
			self._items[item.Id] = cell
			local card = cell.Card
			ButtonScale.Apply(card.Buy)
			card.Buy.Activated:Connect(function()
				local ev = live()
				local it = ev and LiveEvents.Item(ev, item.Id)
				if not it then
					return
				end
				local s = state(ev)
				if owns(it) or (it.Limit and (s.Bought[it.Id] or 0) >= it.Limit) or (it.DailyLimit and (s.BoughtToday[it.Id] or 0) >= it.DailyLimit) then
					Sounds.Play("Wrong")
					Juice.Shake(card.Buy, 0.12)
					return
				end
				if Currencies.Count(LOCAL_PLAYER, "EventCurrency") < it.Price then
					Sounds.Play("Wrong")
					Juice.Shake(card.Buy, 0.12)
					Notify.Show("Error", `Not enough {ev.Currency.Plural}`, "Do missions to earn more", {
						Silent = true,
						Action = "Missions",
						OnAction = function()
							self:_show("Missions")
						end,
					})
					return
				end
				self:_buy(ev, it)
			end)
			if item.Kind == "Pack" then
				-- Contents + Odds: hover shows its pop-up, leaving hides it; a tap toggles it
				for _, spec in { { card.Links.Contents, self._showContents }, { card.Links.Odds, self._showOdds } } do
					local link, show = spec[1], spec[2]
					link.MouseEnter:Connect(function()
						show(self, link)
					end)
					link.MouseLeave:Connect(function()
						self:_hideOdds(link)
					end)
					link.Activated:Connect(function()
						if self._oddsLink == link then
							self:_hideOdds(link)
						else
							Sounds.Play("Click")
							show(self, link)
						end
					end)
				end
			end
		end
		local card = cell.Card
		card.Tag.Visible = item.Exclusive == true
		card.Art.BackgroundColor3 = C(item.Colour or "DFF3FF")
		-- a pack shows its sleeve (the event's Pack.Art) and its Contents + Odds
		local isPack = item.Kind == "Pack" and (event.Pack.Art or "") ~= ""
		card.Art.Pic.Image = item.Art or ""
		-- a premium pack shows its own art (Build: Art.Premium_<key>)
		local premiumArt = if item.Kind == "Premium" then card.Art:FindFirstChild("Premium_" .. (item.Pack or "")) else nil
		for _, child in card.Art:GetChildren() do
			if string.sub(child.Name, 1, 8) == "Premium_" then
				child.Visible = child == premiumArt
			end
		end
		card.Art.Pic.Visible = item.Art ~= nil and not isPack and premiumArt == nil
		card.Art.Pack.Image = if isPack then event.Pack.Art else ""
		card.Art.Pack.Visible = isPack
		card.Art.PackShadow.Visible = isPack
		card.Links.Visible = isPack
		card.Art.TitleChip.Visible = item.Kind == "Title"
		-- a set shows its real stage + mic (and your avatar on it), like the main shop's cards
		if item.Kind == "Set" and item.Set then
			CosmeticView.Show(card.Art, "Set", item.Set)
		end
		card.Art.TitleChip.Text = item.Title or ""
		card.Title.Text = item.Name
		card.Hint.Text = item.Hint or ""
		local bought, today = st.Bought[item.Id] or 0, st.BoughtToday[item.Id] or 0
		local have = owns(item)
		local soldOut = (item.Limit and bought >= item.Limit) or (item.DailyLimit and today >= item.DailyLimit)
		if have then
			card.Stock.Text = "You have it"
		elseif item.Limit == 1 then
			card.Stock.Text = "1 per player"
		elseif item.Limit then
			card.Stock.Text = `{math.max(0, item.Limit - bought)} left`
		elseif item.DailyLimit then
			card.Stock.Text = `{math.max(0, item.DailyLimit - today)} left today`
		else
			card.Stock.Text = "No limit"
		end
		local buy = card.Buy
		local off = have or soldOut
		buy.BackgroundColor3 = if off then PAPER else C("DFF3FF")
		buy.Icon.Visible = not off
		buy.Icon.Image = event.Currency.Icon
		buy.Price.Text = if have then "Owned" elseif soldOut then (if item.DailyLimit then "Back tomorrow" else "Sold out") elseif self._pending["Buy:" .. item.Id] then "..." else fmt(item.Price)
		buy.Price.TextColor3 = if off then GREY_TEXT elseif balance < item.Price then C("B5485A") else INK
		card.BuyShadow.Visible = not off
	end
	-- items no longer in the shop (another event)
	for id, cell in self._items do
		if not LiveEvents.Item(event, id) then
			cell:Destroy()
			self._items[id] = nil
		end
	end
	self:_paintRobux(event)
	local note = scroll.Note.Box.Label
	note.Text = `Left-over {event.Currency.Plural} turn into coins when the event ends (1 = {event.Leftover} coins), so nothing is wasted. Unopened {event.Pack.Name}s become gen packs.`
end

function Events:_paint()
	if not self._frame then
		return
	end
	local event = live()
	if not event then
		self:_paintUpcoming(LiveEvents.Next(os.time()))
	else
		local st = state(event)
		self:_paintTop(event)
		self:_paintMissions(event, st)
		self:_paintShop(event, st)
	end
	self:_paintView()
end

-- [[ Event / Ranked Season ]]

-- a list card picked or not (Live and Ranked are built picked: Build listCard)
local function pickCard(card: GuiObject?, on: boolean)
	if not card then
		return
	end
	card.BackgroundTransparency = if on then 0 else 1
	card.UIStroke.Color = if on then INK else CREAM
	card.UIStroke.Transparency = if on then 0 else 0.82
	card.Title.TextColor3 = if on then INK else CREAM
	local shadow = card.Parent:FindFirstChild(card.Name .. "Shadow")
	if shadow then
		shadow.Visible = on
	end
end

function Events:_select(view: string)
	if view == "Ranked" and not self._ranked then
		view = "Event"
	end
	if self._view ~= view then
		Sounds.Play("Click")
	end
	self._view = view
	self:_hideOdds()
	self:_paintView()
end

-- which page the panel shows, the list's picked card, and the header's balance
function Events:_paintView()
	local f = self._frame
	local ranked = self._view == "Ranked" and self._ranked ~= nil
	pickCard(f.List.Live, not ranked)
	pickCard(f.List:FindFirstChild("Ranked"), ranked)
	local root = f.Panel:FindFirstChild("Ranked")
	if root then
		root.Visible = ranked
	end
	if not self._ranked then
		return
	end
	self._ranked:PaintList(f.List.Ranked)
	local ready = self._ranked:Paint()
	-- the season's red count on its list card's chip colour: ready rewards turn it yellow
	f.List.Ranked.Chip.BackgroundColor3 = if ready > 0 then C("FFE07A") else MINT
	if ranked then
		f.Header.Balance.Visible = true
		f.Header.Balance.Icon.Image = SeasonConstants.ICONS.Stars
		f.Header.Balance.Amount.Text = fmt(LOCAL_PLAYER:GetAttribute("SeasonStars") or 0)
	else
		local event = live()
		f.Header.Balance.Visible = event ~= nil
		if event then
			f.Header.Balance.Icon.Image = event.Currency.Icon
		end
	end
end

-- repaint soon (one repaint a frame at most), while it's open
function Events:_changed()
	if self._queued or self.State == "Inactive" then
		return
	end
	self._queued = true
	task.defer(function()
		self._queued = false
		if self.State ~= "Inactive" then
			self:_paint()
		end
	end)
end

-- [[ Snow ]]

function Events:_startSnow()
	local snow = self._frame.Snow
	local flakes = {}
	for _, f in snow:GetChildren() do
		if f:IsA("Frame") then
			table.insert(flakes, { f, f.Position.X.Offset, f.Position.Y.Offset, f:GetAttribute("Speed") or 20, math.random() * 6 })
		end
	end
	local t = 0
	self._snow = RunService.RenderStepped:Connect(function(dt)
		t += dt
		for _, s in flakes do
			s[3] += s[4] * dt
			if s[3] > 740 then
				s[3] = -20
			end
			s[1].Position = UDim2.fromOffset(s[2] + math.sin(t * 0.6 + s[5]) * 10, s[3])
		end
	end)
end

function Events:_stopSnow()
	if self._snow then
		self._snow:Disconnect()
		self._snow = nil
	end
end

-- ------------------------------- Lifecycle -------------------------------- --

function Events:Initialize(interface)
	self._interface = interface
	local j = self._janitor
	self._frame = interface:ResolveFrame("Interface", "Events")
	if not self._frame then
		warn("EventsController: build Interface.Frames.Events first (EventsController/Build)")
		return
	end
	self._frame.Visible = false
	local f = self._frame
	ButtonScale.Apply(f.Header.Close)
	j:Add(f.Header.Close.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	for _, name in { "Missions", "Shop" } do
		local tab = f.Panel.Tabs[name]
		ButtonScale.Apply(tab)
		j:Add(tab.Activated:Connect(function()
			if self._tab ~= name then
				Sounds.Play("Click")
				self:_show(name)
			end
		end))
	end
	ButtonScale.Apply(f.List.FanClub)
	j:Add(f.List.FanClub.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Open("Rewards")
	end))
	j:Add(f.List.Soon.Activated:Connect(function()
		Sounds.Play("Wrong")
		self:_toast("Coming soon: keep an eye on this page", "Neutral")
	end))
	-- the live event and the Ranked Season: which one the panel shows
	ButtonScale.Apply(f.List.Live)
	j:Add(f.List.Live.Activated:Connect(function()
		self:_select("Event")
	end))
	local rankedCard, rankedRoot = f.List:FindFirstChild("Ranked"), f.Panel:FindFirstChild("Ranked")
	if rankedCard and rankedRoot and SeasonConstants.ENABLED then
		self._ranked = Ranked.new(self, rankedRoot, j)
		ButtonScale.Apply(rankedCard)
		j:Add(rankedCard.Activated:Connect(function()
			self:_select("Ranked")
		end))
	elseif rankedCard then
		-- seasons off (or not built): no entry
		rankedCard.Visible = false
		local shadow = f.List:FindFirstChild("RankedShadow")
		if shadow then
			shadow.Visible = false
		end
	end

	-- repaint whenever the event's save or the balances move (one repaint a frame at most)
	local function changed()
		self:_changed()
	end
	local ev = PlayerData.Events
	for _, key in { "Id", "Day", "Daily", "Total", "DailyClaimed", "Claimed", "Bought", "BoughtToday" } do
		local ok, conn = pcall(function()
			return ev[key].Observe(changed)
		end)
		if ok and conn then
			j:Add(conn)
		end
	end
	for _, key in { "EventCurrency", "EventPacks" } do
		j:Add(LOCAL_PLAYER:GetAttributeChangedSignal(Currencies[key].Attribute):Connect(changed))
	end
	-- your cards: the set mission's count, and "Set complete!" the moment the last person lands
	local wasComplete: boolean? = nil
	local function cardsChanged()
		changed()
		local event = live()
		if not event then
			return
		end
		local st = state(event)
		for _, m in event.Missions do
			if m.All then
				local have, goal = LiveEvents.Progress(event, m, st.Total, st.Cards)
				local complete = have >= goal and not st.Claimed[m.Id]
				-- (only when it turns complete now, not on joining with it already done)
				if complete and wasComplete == false then
					Notify.Show("Success", "Set complete!", `You collected every {event.Set or event.Name} photocard. Claim {m.Reward.Title or "your reward"} in Events.`, {
						Duration = 8,
						Action = "Claim",
						OnAction = function()
							self._interface:Open(self.Name, "Missions")
						end,
					})
				end
				wasComplete = have >= goal
			end
		end
	end
	local okCards, cardsConn = pcall(function()
		return PlayerData.Inventory.Cards.Observe(cardsChanged)
	end)
	if okCards and cardsConn then
		j:Add(cardsConn)
	end
	j:Add(ReplicatedStorage:GetAttributeChangedSignal("LiveEvent"):Connect(function()
		changed() -- (live → the missions and shop; over → the next one's preview)
	end))

	-- Robux: prices arriving repaint the row; a bought bundle says so (Scribe grants it)
	j:Add(Prices.Changed:Connect(function()
		local event = live()
		if self.State ~= "Inactive" and event then -- (a price can land while it's still opening)
			self:_paintRobux(event)
		end
	end), "Disconnect")
	j:Add(MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
		if userId ~= LOCAL_PLAYER.UserId or not purchased then
			return
		end
		local event = live()
		for _, bundle in ShopCatalog.EventCurrencyBundles do
			if bundle.ProductId == productId then
				local plural = if event then event.Currency.Plural else "Snowflakes"
				Notify.Show("Success", `+{fmt(bundle.Amount)} {plural}`, "Spend them in the event shop")
			end
		end
	end), "Disconnect")

	j:Add(EventRemote:Connect(function(packet)
		if type(packet) ~= "table" or packet.Message ~= "Result" then
			return
		end
		self._pending[`{packet.Action}:{packet.Id}`] = nil
		if self.State == "Inactive" then
			return
		end
		if packet.Ok then
			Sounds.Play(if packet.Action == "Claim" then "Success" else "MarketBuy") -- (a claim: the daily / weekly quest sound)
			local event = live()
			if packet.Action == "Claim" and event then
				local r = packet.Reward or {}
				local m = event and LiveEvents.Mission(event, packet.Id)
				if r.Title then
					-- the set's title: a card saying so, and what came with it
					local bits = {}
					if (r.Currency or 0) > 0 then
						table.insert(bits, `{fmt(r.Currency)} {event.Currency.Plural}`)
					end
					if (r.Packs or 0) > 0 then
						table.insert(bits, `{r.Packs} {event.Pack.Name}{if r.Packs == 1 then "" else "s"}`)
					end
					Notify.Show("Success", `{r.Title} title unlocked`, `+{table.concat(bits, " and ")}. Wear it from your Inventory.`, { Silent = true, Duration = 6 })
				else
					self:_toast(
						(if (r.Packs or 0) > 0 then `+{r.Packs} {event.Pack.Name}{if r.Packs == 1 then "" else "s"}` else `+{fmt(r.Currency or 0)} {event.Currency.Plural}`)
							.. (if m then ` · {m.Text}` else ""),
						"Success",
						true
					)
				end
			elseif packet.Action == "Buy" then
				local item = packet.Item
				if item and item.Kind == "Pack" then
					-- the pack: a card with a button straight into its reveal
					Notify.Show("Success", `Got a {item.Name}`, "Open it now, or any time from the Packs page", {
						Silent = true,
						Action = "Open",
						OnAction = function()
							self._interface:Open("Albums", { Page = "Shop", OpenEvent = true })
						end,
					})
				elseif item and item.Kind == "Premium" then
					Notify.Show("Success", `Got a {item.Name}`, "It's waiting under \"Open yours\" on the Packs page", { Silent = true })
				else
					self:_toast(packet.Text, "Success", true)
				end
			end
		else
			Sounds.Play("Wrong")
			self:_toast(packet.Text or "That didn't work", "Error")
		end
		self:_paint()
	end), "Disconnect")

	-- Studio only: the LocalPlayer's "EventsTest" attribute ("Missions" / "Shop") opens it
	if RunService:IsStudio() then
		j:Add(LOCAL_PLAYER:GetAttributeChangedSignal("EventsTest"):Connect(function()
			local tab = LOCAL_PLAYER:GetAttribute("EventsTest")
			if type(tab) == "string" and tab ~= "" then
				self._interface:Open(self.Name, tab)
			end
		end))
	end

	-- the countdowns
	local ticker = task.spawn(function()
		while true do
			task.wait(30)
			if self.State == "Active" then
				self:_paint()
			end
		end
	end)
	j:Add(function()
		task.cancel(ticker)
	end, true)
end

function Events:Activate(tab: string?)
	self._frame.Visible = true
	-- the Ranked Season when asked for, or when no event is live
	local wantsRanked = tab == "Ranked" or tab == "Pass" or tab == "Board" or tab == "BoardEncore" or (live() == nil and tab == nil)
	self._view = if wantsRanked and self._ranked then "Ranked" else "Event"
	if self._ranked then
		if tab == "Board" or tab == "BoardEncore" then
			self._ranked:SetMode(if tab == "BoardEncore" then "Encore" else "Duel")
		end
		self._ranked:Show(if tab == "Pass" then "Pass" elseif tab == "Board" or tab == "BoardEncore" then "Board" else "Missions")
	end
	self._tab = if tab == "Shop" then "Shop" else "Missions"
	self:_show(self._tab)
	self:_paint()
	self._frame.Panel.Missions.CanvasPosition = Vector2.zero
	self._frame.Panel.Shop.CanvasPosition = Vector2.zero
	local rankedRoot = self._frame.Panel:FindFirstChild("Ranked")
	if rankedRoot then
		rankedRoot.Missions.CanvasPosition = Vector2.zero
	end
	self:_stopSnow()
	self:_startSnow()
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Events:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	self:_hideOdds()
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
		self:_stopSnow()
	end)
end

function Events:Destroy()
	self:_stopSnow()
	self._janitor:Destroy()
	self._interface = nil
end

return Events
