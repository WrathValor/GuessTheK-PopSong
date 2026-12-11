--| MarketController ("Market")
-- The Market screen (Interface.Frames.Market, built by ./Build from design boards "60 · Market ·
-- Browse", "60b · Sell a card" and "60c · Card detail + buy"). Three tabs top centre:
--   Browse   – every card other players have on sale, from every server, 8 a page, with the
--              filters on the left (search, rarity, group, sort, "only cards I don't have",
--              "my bias's group"). Nothing is bought from the grid: VIEW opens the card's detail
--              (the card big, its last 5 sales, this copy's story, other copies) and BUY FOR.
--   Sell     – your cards (any rarity); tap one, set the price (pricing help beside it)
--              and how long, LIST CARD.
--   Listings – ("My listings", board 67) a summary strip (on sale, sold this week, coins to
--              collect, all time) + COLLECT ALL; your cards: sold ones first (who bought it,
--              when, COLLECT), then live ones (time left bar, where your price ranks, Cancel);
--              and ACTIVITY, the last 30 days of Inventory.MarketLog (List again on ended ones).
--   Wishlist – (board 113, ./Wishlist) the cards you want: how many are on sale and from what
--              price, VIEW, Remove; its red count is how many are on sale now. Browse has an
--              "On my wishlist" toggle, the detail ADD TO WISHLIST, Sell "N WANT THIS" chips,
--              and a card you want being listed anywhere is a notification with VIEW.
-- Offers (Market v2, board 104b, ./Offers): a listing is Buy now (takes offers unless its
-- seller switched them off) or Offers only; MAKE AN OFFER puts up to 5 cards + coins on it,
-- held until the seller answers in My listings (a row's "N OFFERS"); YOUR OFFERS lists yours.
-- The tab's red count and the HUD Market button's (HUDController.SetMarketBadge) are uncollected
-- sales + listings that ended since you last looked. A sale while you're here is a
-- notification; a listing ending while you're here is one with "List again" (Market:ListAgain).
-- MarketAwayController shows what happened while you were offline.
-- The server (Engine/MarketService) does the filtering and paging and every trade; the rules
-- live in Constants/MarketConstants. MarketRemote packets are described there.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local VirtualGrid = require(ReplicatedStorage.Modules.UI.VirtualGrid)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local Build = require(script.Build)
local Wish = require(script.Wishlist)
local Offers = require(script.Offers)

-- -------------------------------- Variables ------------------------------- --
local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")
local LOCAL_PLAYER = Players.LocalPlayer

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local SAND = C("F3EEE0")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local TRACK = C("EDE4D4")

local function get(path, fallback)
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else fallback
end

local function commas(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function span(seconds: number): string
	seconds = math.max(0, seconds)
	if seconds < 3600 then
		return `{math.max(1, math.floor(seconds / 60))} min`
	elseif seconds < 72 * 3600 then
		return `{math.floor(seconds / 3600)} h`
	elseif seconds < 14 * 86400 then
		return `{math.floor(seconds / 86400)} d`
	end
	return `{math.floor(seconds / 604800)} w`
end

local function ago(t: number?): string
	if not t then
		return ""
	end
	local s = os.time() - t
	return if s < 60 then "just now" else `{span(s)} ago`
end

local function rarityColour(key: string): Color3
	return C(MarketConstants.RARITY_COLOURS[key] or "FFFFFF")
end

-- a rarity chip or tag: its colour, and its foil (holo, glitter, rainbow) like the Odds sheet
local function paintRarity(obj: GuiObject, key: string, on: boolean?)
	obj.BackgroundColor3 = if on == false then WHITE else rarityColour(key)
	local g = obj:FindFirstChild("Foil")
	if g then
		local foil = if on ~= false then CardDecor.FOILS[key] else nil
		g.Enabled = foil ~= nil
		if foil then
			g.Color = foil
		end
	end
end

local function copies(cardId: string): number
	return get(PlayerData.Inventory.Cards, {})[cardId] or 0
end

-- ---------------------------------- Class --------------------------------- --
local Market = {}
Market.__index = Market

function Market.new()
	local self = setmetatable({}, Market)
	self.Name = "Market"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._tab = "Browse"
	self._q = { Page = 1, Rarities = {}, Sort = "Price", NotOwned = false, Bias = false, Wish = false, Search = "", Group = nil, Card = nil }
	self._wishInfo = {} -- wishlisted card id → { Count, Lowest, Id } (MarketRemote "WishInfo")
	self._wanted = {} -- your card id → players wanting it (MarketRemote "Wanted")
	self._kind = "Buy" -- Sell: "Buy" (Buy now) | "Offers" (Offers only)
	self._takeOffers = true -- Sell: a Buy now listing takes offers too
	self._worth = {} -- card id → what it's worth in an offer (MarketRemote "Worth")
	self._offerCounts = {} -- your listing id → offers on it (MarketRemote "Offers")
	self._offer = nil -- MAKE AN OFFER: { Listing, Picked = { card id }, Coins }
	self._offersMode = nil -- the Offers sheet: { In = listing id, List } | { Out = true }
	self._pages = 1
	self._detail = nil -- the listing the detail shows
	self._sel = nil -- Sell: the card picked
	self._price = 0
	self._hours = MarketConstants.DEFAULT_HOURS
	self._confirm = false
	self._sellPool = nil -- the Sell list: a pool of tiles for the rows in view (_sellGrid)
	self._rows = {} -- My listings rows
	self._feedItems = {} -- ACTIVITY items, and the events they show
	self._feedEvents = {}
	self._feedFilter = "All"
	self._ranks = {} -- listing id → { Rank, Lowest, Count } (MarketRemote "Ranks")
	return (self :: any) :: UITypes.Controller
end

-- [[ Tabs ]]

function Market:_paintTabs()
	local tabs = self._frame.Header.Tabs
	for _, name in Build.TABS do
		local b = tabs[name]
		local on = name == self._tab
		b.BackgroundTransparency = if on then 0 else 1
		b:FindFirstChildOfClass("UIStroke").Enabled = on
		b.Label.TextColor3 = if on then INK else CREAM
	end
	local sold, ended = self:_badgeCount()
	tabs.Listings.Badge.Visible = sold + ended > 0
	tabs.Listings.Badge.Text = tostring(sold + ended)
	Wish.Badge(self)
end

function Market:SetTab(tab: string)
	if not table.find(Build.TABS, tab) then
		tab = "Browse"
	end
	self._tab = tab
	for _, name in Build.TABS do
		self._frame.Pages[name].Visible = name == tab
	end
	self:_paintTabs()
	if tab == "Browse" then
		self:_browse()
	elseif tab == "Sell" then
		self:_fillSell()
	elseif tab == "Wishlist" then
		Wish.Fill(self)
		Wish.Ask(self)
	else
		self:_fillListings()
		MarketRemote:Fire({ Action = "Ranks" })
		MarketRemote:Fire({ Action = "Offers" })
		self:Seen()
	end
end

-- [[ Browse ]]

function Market:_browse()
	local q = self._q
	local rarities = {}
	for key, on in q.Rarities do
		if on then
			table.insert(rarities, key)
		end
	end
	MarketRemote:Fire({
		Action = "Browse",
		Page = q.Page,
		Search = q.Search,
		Rarities = rarities,
		Group = q.Group,
		Sort = q.Sort,
		NotOwned = q.NotOwned,
		Bias = q.Bias,
		Wish = q.Wish or nil,
		Card = q.Card,
	})
end

function Market:_paintFilters()
	local f = self._frame.Pages.Browse.Filters
	local q = self._q
	for _, key in MarketConstants.RARITIES do
		local on = q.Rarities[key] == true
		local chip = f.Rarities[key]
		paintRarity(chip, key, on)
		-- picked = the dot fills in (some rarities, like Signed Polaroid, are near-white, so the
		-- chip's colour alone doesn't show it)
		local dot = chip:FindFirstChild("Dot") :: Frame?
		if dot then
			dot.BackgroundColor3 = if on then INK else rarityColour(key)
			local foil = dot:FindFirstChild("Foil") :: UIGradient?
			if foil then
				foil.Enabled = not on
			end
		end
	end
	for _, key in MarketConstants.SORTS do
		f.Sorts[key].BackgroundColor3 = if q.Sort == key then YELLOW else WHITE
	end
	for name, on in { NotOwned = q.NotOwned, Bias = q.Bias, Wish = q.Wish } do
		if not f:FindFirstChild(name) then
			continue
		end
		local track = f[name].Track
		track.BackgroundColor3 = if on then MINT else TRACK
		track.Knob.Position = if on then UDim2.new(1, -18, 0.5, 0) else UDim2.new(0, 3, 0.5, 0)
	end
	f.Group.Label.Text = q.Group or "All groups"
end

-- a filter changed: back to page 1 (and off a "See them" card)
function Market:_filtered()
	self._q.Page = 1
	self._q.Card = nil
	self:_paintFilters()
	self:_browse()
end

function Market:_onBrowse(packet)
	local g = self._frame.Pages.Browse.Grid
	local items = packet.Items or {}
	self._pages = packet.Pages or 1
	self._q.Page = packet.Page or 1
	g.PageText.Text = `{self._q.Page} / {self._pages}`
	g.Prev.BackgroundColor3 = if self._q.Page > 1 then WHITE else SAND
	g.Next.BackgroundColor3 = if self._q.Page < self._pages then WHITE else SAND
	local total = packet.Total or 0
	local info = `{commas(total)} {if total == 1 then "card" else "cards"}`
	if self._q.Card then
		local card = Albums.Card(self._q.Card)
		info ..= if card then ` · only {card.Member.Name} · {card.Rarity.Name}` else ""
	end
	g.TitleRow.Info.Text = info
	g.Empty.Visible = #items == 0
	g.Empty.Text = if self._q.Search ~= "" or self._q.Group or next(self._q.Rarities) or self._q.NotOwned or self._q.Bias then "Nothing on sale matches that" elseif self._q.Wish then "Nothing from your wishlist is on sale right now: we'll tell you when one's listed" elseif self:_selling() then "Nothing from other players on sale yet. Yours are under My listings." else "Nothing on sale yet: be the first to list a card!"
	local owned = get(PlayerData.Inventory.Cards, {})
	self._tiles = {}
	for i = 1, MarketConstants.PER_PAGE do
		local tile = g[`Tile{i}`]
		local l = items[i]
		local card = l and Albums.Card(l.C)
		tile.Visible = card ~= nil
		if card then
			self._tiles[i] = l
			local face = tile.Face
			Photocard.Paint(face.Card, l.C, 1, if (l.R or 0) > 0 then l.R else nil)
			face.NameRow.Title.Text = card.Member.Name
			face.NameRow.New.Visible = (owned[l.C] or 0) == 0
			face.Line.Text = if MarketConstants.Buyable(l) then `by {l.N or "?"} · {card.Album.Artist} · {card.Album.Name}` else `Offers only · by {l.N or "?"}`
			face.Price.Amount.Text = commas(l.P)
		end
	end
end

-- [[ Card detail ]]

function Market:_showDetail(on: boolean)
	local d = self._frame.Detail
	if on and not d.Visible then
		d.Visible = true
		FrameTransition.Open(d.Panel)
	elseif not on then
		d.Visible = false
		self._detail = nil
	end
end

function Market:_paintDetail(l, extra)
	local card = Albums.Card(l.C)
	if not card then
		return
	end
	self._detail = l
	local p = self._frame.Detail.Panel
	local serial = if (l.R or 0) > 0 then l.R else nil
	Photocard.Paint(p.Card, l.C, 1, serial)
	p.CardChips.Rarity.Text = card.Rarity.Name
	paintRarity(p.CardChips.Rarity, card.Rarity.Key)
	p.CardChips.Serial.Visible = serial ~= nil
	p.CardChips.Serial.Text = Albums.SerialText(l.C, serial) or ""
	p.Title.Text = card.Member.Name
	p.Line.Text = `{card.Album.Artist} · {card.Album.Name} · {card.Rarity.Name}`
	Wish.PaintDetail(self, l.C)
	local have = copies(l.C)
	p.Tags.New.Visible = have == 0
	local bias = get(PlayerData.Inventory.Bias, "")
	local after = table.clone(get(PlayerData.Inventory.Cards, {})) -- (as if you'd bought it: it may finish the album)
	after[l.C] = have + 1
	p.Tags.Earns.Text = `Earns {commas(Albums.EarnPerHour(l.C, have + 1, bias, after))} an hour pinned`
	-- (when it was listed is in THIS COPY: the tags' row has the offers tag to fit too)
	p.Tags.Seller.Text = `Seller: {l.N or "?"} · {span((l.E or 0) - os.time())} left`

	local coins = get(PlayerData.Currencies.Won, 0)
	p.Price.Amount.Text = commas(l.P)
	local short = coins < l.P
	p.After.Text = if short then `You need {commas(l.P - coins)} more` else `You'll have {commas(coins - l.P)} left`
	local inner = p.Buy.Inner
	inner.Label.Text = if short then "GET COINS" else "BUY FOR"
	inner.Amount.Visible = not short
	inner.Amount.Amount.Text = commas(l.P)
	p.Buy.BackgroundColor3 = if short then YELLOW else MINT

	-- what only the server knows: loading until it answers
	extra = extra or {}
	local sales = extra.Sales
	local bars = p.Sales.Bars
	p.Sales.Empty.Visible = sales ~= nil and #sales == 0
	p.Sales.Empty.Text = "No sales of this card yet"
	local top = 1
	for _, s in sales or {} do
		top = math.max(top, s.P or 0)
	end
	for i = 1, Build.BARS do
		local s = sales and sales[i]
		local bar = bars[`Bar{i}`]
		bar.Visible = s ~= nil
		if s then
			bar.Fill.Size = UDim2.fromOffset(52, math.floor(12 + 66 * (s.P / top)))
			bar.Price.Text = commas(s.P)
			bar.Ago.Text = ago(s.T)
		end
	end
	if not sales then
		p.Sales.Empty.Visible = true
		p.Sales.Empty.Text = "Loading…"
	end

	local rows = { { `{l.N or "?"} listed it`, ago(l.A) } }
	local history = extra.History
	if type(history) == "table" and type(history.Owners) == "table" then
		for i = #history.Owners, 1, -1 do
			local o = history.Owners[i]
			if type(o) == "table" then
				table.insert(rows, { `{o.Name or "?"} {if i == 1 then "pulled it" else "bought it"}`, ago(o.At) })
			end
		end
	elseif not serial then
		table.insert(rows, { `{card.Rarity.Name} cards aren't numbered, so there's no history`, "" })
	end
	for i = 1, 3 do
		local r = p.Copy[`Row{i}`]
		r.Visible = rows[i] ~= nil
		if rows[i] then
			r.Left.Text = rows[i][1]
			r.Right.Text = rows[i][2]
		end
	end

	-- other copies (or that this is the only one: the row always fills the gap above the price)
	local others = extra.Others
	p.Others.Visible = others ~= nil
	if others then
		local n = others.Count or 0
		p.Others.Text.Label.Text = if n > 0 then `{n} other {if n == 1 then "copy" else "copies"} on sale, from` else "The only copy on sale right now"
		p.Others.Text.Min.Visible = n > 0
		p.Others.Text.Min.Amount.Text = commas(others.Min or 0)
		p.Others.See.Visible = n > 0
	end
	Offers.PaintDetail(self, l)
end

function Market:_openDetail(l)
	self:_paintDetail(l)
	self:_showDetail(true)
	MarketRemote:Fire({ Action = "Detail", Id = l.Id })
end

function Market:_onDetail(packet)
	if not packet.Ok then
		if self._detail and self._detail.Id == packet.Id then
			self:_showDetail(false)
			Notify.Toast(packet.Text or "That card isn't on sale any more", { Kind = "Error" })
			self:_browse()
		end
		return
	end
	if not self._frame.Detail.Visible or not packet.Listing then
		return
	end
	local l = packet.Listing
	l.Id = packet.Id
	self:_paintDetail(l, packet)
end

function Market:_buy()
	local l = self._detail
	if not l then
		return
	end
	if get(PlayerData.Currencies.Won, 0) < l.P then
		self:_showDetail(false)
		self._interface:Open("Shop", "Coins")
		return
	end
	Sounds.Play("Click")
	MarketRemote:Fire({ Action = "Buy", Id = l.Id, Price = l.P })
end

function Market:_onBuy(packet)
	if packet.Ok then
		local card = Albums.Card(packet.Card or "")
		self:_showDetail(false)
		Sounds.Play("MarketBuy")
		if card then
			local serial = Albums.SerialText(packet.Card, if (packet.Serial or 0) > 0 then packet.Serial else nil)
			Notify.Show("Success", `You got {card.Member.Name}!`, `{card.Rarity.Name}{if serial then " " .. serial else ""} is in your binder`, { Silent = true })
		end
		self:_browse()
		return
	end
	if packet.Text == "Not enough coins" then
		Notify.Toast("Not enough coins")
		return
	end
	Notify.Toast(packet.Text or "Couldn't buy that", { Kind = "Error" })
	if packet.Text == "Just sold!" then
		if packet.Next then
			MarketRemote:Fire({ Action = "Detail", Id = packet.Next })
			self._detail = { Id = packet.Next }
		else
			self:_showDetail(false)
		end
		self:_browse()
	end
end

-- [[ Sell ]]

function Market:_mine(): { { [string]: any } }
	local out = {}
	for id, json in get(PlayerData.Inventory.Listings, {}) do
		local l = MarketConstants.Decode(json)
		if l then
			l.Id = id
			table.insert(out, l)
		end
	end
	return out
end

-- you have a card on sale now (Browse hides your own listings)
function Market:_selling(): boolean
	for _, l in self:_mine() do
		if l.S == "On" then
			return true
		end
	end
	return false
end

function Market:_limit(): number
	local ok, vip = pcall(PlayerData.GamePasses.Has, "VIP")
	return if ok and vip then MarketConstants.LIMIT_VIP else MarketConstants.LIMIT
end

-- the serial that would go with a listed copy (the highest, like selling)
local function topSerial(cardId: string): number?
	local list = Albums.Serials(get(PlayerData.Inventory.Serials, {})[cardId])
	return list[#list]
end

-- the Sell list: a pool of tiles for the rows in view only (Modules/UI/VirtualGrid). It used to
-- make a tile for every card you own (300+ photocards) in one frame on the first open
function Market:_sellGrid()
	if not self._sellPool then
		local scroll = self._frame.Pages.Sell.Cards.List
		self._sellPool = VirtualGrid.new(scroll, scroll.Item, {
			Make = function(item)
				ButtonScale.Apply(item)
				self._janitor:Add(item.Activated:Connect(function()
					local id = item:GetAttribute("Card")
					if type(id) == "string" then
						Sounds.Play("Click")
						self:_select(id)
					end
				end))
			end,
			Fill = function(item, id: string)
				item:SetAttribute("Card", id)
				local n = copies(id)
				local card = Albums.Card(id) :: any
				Photocard.Paint(item.Card, id, n, topSerial(id))
				item.Title.Text = card.Member.Name
				local serial = Albums.SerialText(id, topSerial(id))
				item.Line.Text = card.Rarity.Name .. (if n > 1 then ` · ×{n}` elseif serial then ` · {serial}` else "")
				item.Ring.Visible = id == self._sel
				Wish.SellChip(self, item, id)
			end,
		})
	end
	return self._sellPool
end

-- (InterfaceController's warm-up, behind the loading screen) the Sell list's tiles made now, so
-- its first open only fills them
function Market:Prewarm()
	self:_sellGrid():Warm()
end

function Market:_fillSell()
	local page = self._frame.Pages.Sell
	local list = {}
	for id, n in get(PlayerData.Inventory.Cards, {}) do
		if n > 0 and MarketConstants.Tradeable(id) then
			table.insert(list, id)
		end
	end
	Wish.AskWanted(self, list)
	table.sort(list, function(a, b)
		-- cards other players want first (most wanted first)
		local wa, wb = Wish.Wanted(self, a), Wish.Wanted(self, b)
		if wa ~= wb then
			return wa > wb
		end
		local ca, cb = Albums.Card(a) :: any, Albums.Card(b) :: any
		local ra, rb = Albums.RarityRank(ca.Rarity.Key), Albums.RarityRank(cb.Rarity.Key)
		if ra ~= rb then
			return ra > rb
		end
		return ca.Member.Name < cb.Member.Name
	end)
	local keep = {}
	for _, id in list do
		keep[id] = true
	end
	if self._sel and not keep[self._sel] then
		self._sel = nil
	end
	self:_sellGrid():SetItems(list)
	page.Cards.Empty.Visible = #list == 0
	self:_paintForm()
end

function Market:_select(id: string)
	self._sel = id
	self._confirm = false
	self._help = nil
	self._price = MarketConstants.Floor(id)
	self:_sellGrid():ForEach(function(item, cid)
		item.Ring.Visible = cid == id
	end)
	MarketRemote:Fire({ Action = "Help", Card = id })
	self:_paintForm()
end

function Market:_paintForm()
	local form = self._frame.Pages.Sell.Form
	local id = self._sel
	local card = id and Albums.Card(id)
	form.Pick.Visible = card == nil
	form.Body.Visible = card ~= nil
	if not card then
		return
	end
	local b = form.Body
	local n = copies(id)
	local serial = topSerial(id)
	Photocard.Paint(b.Card, id, 1, serial)
	b.Title.Text = card.Member.Name
	b.Line.Text = `{card.Album.Artist} · {card.Album.Name} · {card.Rarity.Name}`
	b.Chips.Rarity.Text = card.Rarity.Name
	paintRarity(b.Chips.Rarity, card.Rarity.Key)
	local serialText = Albums.SerialText(id, serial)
	b.Chips.Serial.Visible = serialText ~= nil
	b.Chips.Serial.Text = serialText or ""
	b.Chips.Copies.Text = if n <= 1 then "Your only copy" else `You have {n}`

	local help = self._help
	b.Help.Lowest.Value.Text = if help == nil then "…" elseif help.Lowest then commas(help.Lowest) else "None on sale"
	local sales = help and help.Sales or {}
	if help == nil then
		b.Help.Sales.Value.Text = "…"
	elseif #sales == 0 then
		b.Help.Sales.Value.Text = "No sales yet"
	else
		local lo, hi = math.huge, 0
		for _, s in sales do
			lo, hi = math.min(lo, s.P), math.max(hi, s.P)
		end
		b.Help.Sales.Value.Text = if lo == hi then commas(lo) else `{commas(lo)} – {commas(hi)}`
	end
	local gamePrice = Albums.SellPrice(id)
	b.Help.Game.Value.Text = if gamePrice then commas(gamePrice) else "Can't be sold"

	b.Price.Input.Text = commas(self._price)
	b.YouGet.Amount.Amount.Text = commas(MarketConstants.Payout(self._price))
	for _, h in MarketConstants.HOURS do
		b.Hours[tostring(h)].BackgroundColor3 = if h == self._hours then YELLOW else WHITE
	end
	local open = 0
	for _, l in self:_mine() do
		if l.S == "On" then
			open += 1
		end
	end
	local full = open >= self:_limit()
	local level = LOCAL_PLAYER:GetAttribute("Level") or 0
	local locked = level < MarketConstants.SELL_LEVEL
	b.List.Text = if locked then `SELLING UNLOCKS AT LEVEL {MarketConstants.SELL_LEVEL}` elseif full then "YOUR LISTINGS ARE FULL" elseif self._confirm then "TAP AGAIN TO LIST" else "LIST CARD"
	b.List.BackgroundColor3 = if full or locked then SAND else MINT
	b.Fee.Text = `Market fee {math.floor(MarketConstants.FEE * 100 + 0.5)}% · up to {commas(MarketConstants.Cap(id))}`
	Offers.PaintSell(self)
end

function Market:_onHelp(packet)
	if packet.Card ~= self._sel then
		return
	end
	self._help = packet
	-- a starting price: the cheapest on sale, else the last sales' middle, else 3× the floor
	local floor = MarketConstants.Floor(packet.Card)
	local start = packet.Lowest
	if not start and packet.Sales and #packet.Sales > 0 then
		local sum = 0
		for _, s in packet.Sales do
			sum += s.P
		end
		start = sum / #packet.Sales
	end
	start = start or floor * 3
	self._price = math.clamp(math.floor(start / MarketConstants.STEP + 0.5) * MarketConstants.STEP, floor, MarketConstants.Cap(packet.Card))
	self:_paintForm()
end

function Market:_setPrice(p: number)
	if not self._sel then
		return
	end
	self._price = math.clamp(math.floor(p), MarketConstants.Floor(self._sel), MarketConstants.Cap(self._sel))
	self._confirm = false
	self:_paintForm()
end

function Market:_list()
	local id = self._sel
	if not id then
		return
	end
	if (LOCAL_PLAYER:GetAttribute("Level") or 0) < MarketConstants.SELL_LEVEL then
		Sounds.Play("Wrong")
		Notify.Toast(`You can sell on the Market from level {MarketConstants.SELL_LEVEL}`, { Kind = "Error", Silent = true })
		return
	end
	Sounds.Play("Click")
	local packet = { Action = "List", Card = id, Price = self._price, Hours = self._hours, Confirm = self._confirm or nil }
	for k, v in Offers.ListFields(self) do
		packet[k] = v
	end
	MarketRemote:Fire(packet)
end

function Market:_onList(packet)
	if packet.Confirm then
		self._confirm = true
		self:_paintForm()
		Notify.Toast("That's your bias's last copy. Tap again to list it", { Kind = "Neutral" })
		return
	end
	self._confirm = false
	if not packet.Ok then
		Notify.Toast(packet.Text or "Couldn't list that", { Kind = "Error" })
		self:_paintForm()
		return
	end
	local card = Albums.Card(packet.Card or "")
	Sounds.Play("MarketList")
	if card then
		Notify.Show("Success", "Listed!", if self._kind == "Offers" then `{card.Member.Name} is on the Market for offers` else `{card.Member.Name} is on the Market for {commas(self._price)}`, { Silent = true })
	end
	self._sel = nil
	task.defer(function()
		if self._tab == "Sell" then
			self:_fillSell()
		end
	end)
end

-- [[ My listings ]] (design board "67 · Market · My listings details")

local PINK_SOFT = C("FFF3F8")
local PINK = C("FF9EC4")
local LILAC = C("B9A6FF")
local GREEN_TEXT = C("2E8B57")
local FEED_TAGS = {
	Sold = { "SOLD", PINK },
	Ended = { "ENDED", SAND },
	Listed = { "LISTED", LILAC },
	Cancelled = { "CANCELLED", SAND },
	Paid = { "PAID", MINT },
	Traded = { "TRADED", LILAC },
}

local function ordinal(n: number): string
	local last2, last = n % 100, n % 10
	local suffix = if last2 >= 11 and last2 <= 13 then "th" elseif last == 1 then "st" elseif last == 2 then "nd" elseif last == 3 then "rd" else "th"
	return `{n}{suffix}`
end

local function escape(s: string): string
	return (string.gsub(string.gsub(string.gsub(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

-- the Market log (Inventory.MarketLog), newest first
local function events(): { { [string]: any } }
	local out = {}
	for _, json in get(PlayerData.Inventory.MarketLog, {}) do
		local e = MarketConstants.Decode(json)
		if e and type(e.T) == "number" then
			table.insert(out, 1, e)
		end
	end
	return out
end

-- uncollected sales, and listings that ended since My listings was last looked at: the HUD
-- Market button's red count and the tab's
function Market:_badgeCount(): (number, number)
	local sold = 0
	for _, l in self:_mine() do
		if l.S == "Sold" then
			sold += 1
		end
	end
	local seen = get(PlayerData.Inventory.MarketSeen, 0)
	local ended = 0
	for _, e in events() do
		if e.K == "Ended" and e.T > seen then
			ended += 1
		end
	end
	return sold, ended
end

function Market:_paintBadge()
	local sold, ended = self:_badgeCount()
	local hud = self._interface and self._interface:GetController("HUD") :: any
	if hud and hud.SetMarketBadge then
		hud:SetMarketBadge(sold + ended)
	end
end

-- My listings (or the away pop-up) looked at: ended listings stop counting on the badges
function Market:Seen()
	local _, ended = self:_badgeCount()
	if ended > 0 or get(PlayerData.Inventory.MarketSeen, 0) == 0 then
		MarketRemote:Fire({ Action = "Seen" })
	end
end

-- a card that came back: the Sell tab with it picked and its last price in
function Market:ListAgain(cardId: string, price: number?)
	if copies(cardId) < 1 then
		Notify.Toast("That card isn't in your binder any more", { Kind = "Error" })
		return
	end
	if self.State ~= "Active" and self.State ~= "Activating" then
		if self._interface.Mode ~= "Gameplay" then
			return -- (in a duel or another screen: just the notification)
		end
		self._interface:Open("Market", "Sell")
	else
		self:SetTab("Sell")
	end
	self:_select(cardId)
	if price then
		self:_setPrice(price)
	end
end

function Market:_paintStats(list)
	local stats = self._frame.Pages.Listings.Panel.Stats
	local now = os.time()
	local open, toCollect, waiting, nextEnd = 0, 0, 0, nil
	for _, l in list do
		if l.S == "Sold" then
			waiting += 1
			toCollect += MarketConstants.Payout(l.P)
		else
			open += 1
			nextEnd = math.min(nextEnd or math.huge, l.E or 0)
		end
	end
	local week = 0
	for _, e in events() do
		if e.K == "Sold" and e.T > now - 7 * 86400 then
			week += 1
		end
	end
	stats.OnSale.Value.Text = `{open} <font size="14" transparency="0.4">/ {self:_limit()}</font>`
	stats.OnSale.Sub.Text = if nextEnd then `next one ends in {span(nextEnd - now)}` else "nothing on sale"
	stats.Week.Value.Text = tostring(week)
	stats.Week.Sub.Text = if waiting > 0 then `{waiting} waiting to collect` else "all collected"
	stats.ToCollect.Value.Amount.Text = commas(toCollect)
	stats.ToCollect.Sub.Text = `after the {math.floor(MarketConstants.FEE * 100 + 0.5)}% fee`
	stats.AllTime.Value.Amount.Text = commas(get(PlayerData.Inventory.MarketEarned, 0))
	local soldAll = get(PlayerData.Inventory.MarketSold, 0)
	stats.AllTime.Sub.Text = `{soldAll} card{if soldAll == 1 then "" else "s"} sold`
	stats.CollectAll.BackgroundColor3 = if waiting > 0 then MINT else SAND
	stats.CollectAll.TextTransparency = if waiting > 0 then 0 else 0.45
end

function Market:_fillFeed()
	local act = self._frame.Pages.Listings.Panel.Activity
	local feed = act.Feed
	for _, name in { "All", "Sold", "Ended" } do
		act.Filters[name].BackgroundColor3 = if name == self._feedFilter then YELLOW else WHITE
	end
	local now = os.time()
	local shown = {}
	for _, e in events() do
		if e.T < now - 30 * 86400 or not FEED_TAGS[e.K] then
			continue
		end
		if self._feedFilter == "Sold" and e.K ~= "Sold" and e.K ~= "Paid" and e.K ~= "Traded" then
			continue
		elseif self._feedFilter == "Ended" and e.K ~= "Ended" and e.K ~= "Cancelled" then
			continue
		end
		table.insert(shown, e)
	end
	act.None.Visible = #shown == 0
	for i = #self._feedItems + 1, #shown do
		local item = feed.Item:Clone()
		item.Name = `Event{i}`
		item.Parent = feed
		self._feedItems[i] = item
		self._janitor:Add(item.Again.Activated:Connect(function()
			local e = self._feedEvents[i]
			if e and e.C then
				Sounds.Play("Click")
				self:ListAgain(e.C, e.P)
			end
		end))
	end
	self._feedEvents = shown
	for i, item in self._feedItems do
		local e = shown[i]
		item.Visible = e ~= nil
		item.LayoutOrder = i
		if e then
			local card = e.C and Albums.Card(e.C)
			local name = if card then escape(card.Member.Name) else "A card"
			local spec = FEED_TAGS[e.K]
			item.Tag.Text = spec[1]
			item.Tag.BackgroundColor3 = spec[2]
			item.Rule.Visible = i > 1
			local amount, again = "", false
			if e.K == "Sold" then
				item.Text.Text = if e.B then `{name} to <b>{escape(e.B)}</b>` else `{name} sold`
				amount = `+{commas(MarketConstants.Payout(e.P or 0))}`
			elseif e.K == "Ended" then
				item.Text.Text = `{name} · back in your binder`
				again = card ~= nil and copies(e.C) > 0
			elseif e.K == "Listed" then
				item.Text.Text = `{name} for {commas(e.P or 0)}`
			elseif e.K == "Cancelled" then
				item.Text.Text = `{name} · back in your binder`
			elseif e.K == "Traded" then
				item.Text.Text = if e.B then `{name} · traded with <b>{escape(e.B)}</b>` else `{name} · traded`
				amount = if (e.P or 0) > 0 then `+{commas(e.P)}` else ""
			elseif e.K == "Paid" then
				local n = e.N or 1
				item.Text.Text = `Collected {n} sale{if n == 1 then "" else "s"}`
				amount = `+{commas(e.P or 0)}`
			end
			item.When.Text = ago(e.T)
			item.Amount.Text = amount
			item.Amount.Visible = not again
			item.Again.Visible = again
		end
	end
end

function Market:_fillListings()
	local page = self._frame.Pages.Listings
	local panel = page.Panel
	local scroll = panel.List
	local list = self:_mine()
	table.sort(list, function(a, b)
		if (a.S == "Sold") ~= (b.S == "Sold") then
			return a.S == "Sold"
		end
		if a.S == "Sold" then
			return (a.T or 0) > (b.T or 0)
		end
		return (a.E or 0) < (b.E or 0)
	end)
	local open = 0
	for _, l in list do
		if l.S == "On" then
			open += 1
		end
	end
	panel.TitleRow.Info.Text = `{open} of {self:_limit()} on sale · sold cards wait here until you collect`
	panel.Empty.Visible = #list == 0
	self:_paintStats(list)
	for i = #self._rows + 1, #list do
		local r = scroll.Row:Clone()
		r.Name = `Listing{i}`
		r.Parent = scroll
		ButtonScale.ApplyToDescendants(r)
		self._rows[i] = r
		local offersChip = r.Face.Chips:FindFirstChild("Offers")
		if offersChip then
			self._janitor:Add(offersChip.Activated:Connect(function()
				local id = r:GetAttribute("Id")
				if id then
					Sounds.Play("Click")
					Offers.ShowIn(self, id)
				end
			end))
		end
		self._janitor:Add(r.Face.Action.Activated:Connect(function()
			local l = r:GetAttribute("Id")
			if not l then
				return
			end
			Sounds.Play("Click")
			MarketRemote:Fire({ Action = if r:GetAttribute("Sold") then "Collect" else "Cancel", Id = l })
		end))
	end
	local now = os.time()
	for i, r in self._rows do
		local l = list[i]
		local card = l and Albums.Card(l.C)
		r.Visible = card ~= nil
		r.LayoutOrder = i
		if card then
			local f = r.Face
			local sold = l.S == "Sold"
			r:SetAttribute("Id", l.Id)
			r:SetAttribute("Sold", sold)
			f.BackgroundColor3 = if sold then PINK_SOFT else WHITE
			Photocard.Paint(f.Card, l.C, 1, if (l.R or 0) > 0 then l.R else nil)
			f.Title.Text = card.Member.Name
			local serial = Albums.SerialText(l.C, if (l.R or 0) > 0 then l.R else nil)
			f.Line.Text = `{card.Album.Artist} · {card.Album.Name} · {card.Rarity.Name}{if serial then " · " .. serial else ""}`
			local chips = f.Chips
			chips.Bar.Visible = not sold
			chips.Rank.Visible = false
			if sold then
				chips.Status.Text = "SOLD"
				chips.Status.BackgroundColor3 = PINK
				chips.Who.Visible = true
				local when = if l.W then "while you were away" else ago(l.T)
				chips.Who.Text = if l.B then `to {l.B} · {when}` else when
			else
				local left = (l.E or 0) - now
				chips.Status.Text = `{span(left)} left`
				chips.Status.BackgroundColor3 = WHITE
				chips.Who.Visible = false
				local total = math.max(1, (l.E or 0) - (l.A or 0))
				local gone = math.clamp(1 - left / total, 0, 1)
				chips.Bar.Fill.Size = UDim2.fromScale(math.max(0.04, gone), 1)
				chips.Bar.Fill.BackgroundColor3 = if left < 6 * 3600 then C("FF5A4E") elseif gone > 0.5 then YELLOW else MINT
				local rank = self._ranks[l.Id]
				if rank then
					chips.Rank.Visible = true
					local cheapest = rank.Rank == 1
					chips.Rank.Text = if rank.Count <= 1 then "only one on sale" elseif cheapest then "cheapest!" else `{ordinal(rank.Rank)} cheapest`
					chips.Rank.BackgroundColor3 = if cheapest then MINT else SAND
				end
			end
			f.Price.Amount.Text = commas(l.P)
			local rank = not sold and self._ranks[l.Id]
			f.Get.Text = if sold then `you get {commas(MarketConstants.Payout(l.P))}` elseif rank and rank.Count > 1 then `lowest on sale {commas(rank.Lowest)}` else `you'd get {commas(MarketConstants.Payout(l.P))}`
			f.Action.Text = if sold then "COLLECT" else "CANCEL"
			f.Action.BackgroundColor3 = if sold then YELLOW else WHITE
			Offers.PaintRow(self, r, l)
		end
	end
	Offers.PaintYours(self)
	self:_fillFeed()
end

function Market:_onCollectAll(packet)
	if packet.Ok and (packet.Coins or 0) > 0 then
		Sounds.Play("Coins")
		Notify.Show("Success", `+{commas(packet.Coins)} coins`, `From {packet.Count} Market sale{if packet.Count == 1 then "" else "s"}`, { Silent = true })
	end
end

function Market:_onRanks(packet)
	if type(packet.Ranks) == "table" then
		self._ranks = packet.Ranks
		if self.State == "Active" and self._tab == "Listings" then
			self:_fillListings()
		end
	end
end

function Market:_onEnded(packet)
	local card = Albums.Card(packet.Card or "")
	if not card then
		return
	end
	Notify.Show("Neutral", "Listing ended", `Nobody bought {card.Member.Name}. It's back in your binder`, {
		Action = "List again",
		OnAction = function()
			self:ListAgain(packet.Card, packet.Price)
		end,
	})
end

function Market:_onCancel(packet)
	if packet.Ok then
		Notify.Toast("It's back in your binder", { Kind = "Neutral" })
	else
		Notify.Toast(packet.Text or "Couldn't cancel that", { Kind = "Error" })
	end
end

function Market:_onCollect(packet)
	if packet.Ok and packet.Coins then
		Sounds.Play("Coins")
		Notify.Show("Success", `+{commas(packet.Coins)} coins`, "From your Market sale", { Silent = true })
	end
end

function Market:_onSold(packet)
	local card = Albums.Card(packet.Card or "")
	if not card then
		return
	end
	Notify.Show("Notify", `Your {card.Member.Name} sold!`, `Collect {commas(MarketConstants.Payout(packet.Price or 0))} coins in the Market`, {
		OnTap = function()
			if self.State == "Active" then
				self:SetTab("Listings")
			elseif self._interface.Mode == "Gameplay" then
				self._interface:Open("Market", "Listings")
			end
		end,
	})
end

-- [[ Refresh ]]

function Market:_refresh()
	if not self._frame.Visible then
		return
	end
	local coins = get(PlayerData.Currencies.Won, 0)
	local bal = self._frame.Header.Balance
	if self._shownCoins ~= coins then
		if self._shownCoins then
			Juice.CountUp(bal.Amount, self._shownCoins, coins, commas)
			Juice.Pop(bal, if coins > self._shownCoins then 0.18 else 0.1)
		else
			bal.Amount.Text = commas(coins)
		end
		self._shownCoins = coins
	end
	self:_paintTabs()
	if self._tab == "Sell" then
		self:_fillSell()
	elseif self._tab == "Listings" then
		self:_fillListings()
	end
	if self._detail and self._detail.C and self._frame.Detail.Visible then
		-- (coins changed: the buy button + "you'll have")
		local p = self._frame.Detail.Panel
		local l = self._detail
		local short = coins < l.P
		p.After.Text = if short then `You need {commas(l.P - coins)} more` else `You'll have {commas(coins - l.P)} left`
		p.Buy.Inner.Label.Text = if short then "GET COINS" else "BUY FOR"
		p.Buy.Inner.Amount.Visible = not short
		p.Buy.BackgroundColor3 = if short then YELLOW else MINT
	end
end

-- -------------------------------- Lifecycle ------------------------------- --

function Market:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Market")
	self._frame.Visible = false
	local frame = self._frame
	ButtonScale.ApplyToDescendants(frame)
	local j = self._janitor

	j:Add(frame.Header.Close.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	for _, name in Build.TABS do
		j:Add(frame.Header.Tabs[name].Activated:Connect(function()
			if self._tab ~= name then
				Sounds.Play("Click")
				self:SetTab(name)
			end
		end))
	end

	-- Browse: filters
	local f = frame.Pages.Browse.Filters
	local searchToken = 0
	j:Add(f.Search.Input:GetPropertyChangedSignal("Text"):Connect(function()
		searchToken += 1
		local mine = searchToken
		task.delay(0.35, function()
			if mine == searchToken and self._q.Search ~= f.Search.Input.Text then
				self._q.Search = f.Search.Input.Text
				self:_filtered()
			end
		end)
	end))
	for _, key in MarketConstants.RARITIES do
		j:Add(f.Rarities[key].Activated:Connect(function()
			Sounds.Play("Click")
			self._q.Rarities[key] = if self._q.Rarities[key] then nil else true
			self:_filtered()
		end))
	end
	for _, key in MarketConstants.SORTS do
		j:Add(f.Sorts[key].Activated:Connect(function()
			Sounds.Play("Click")
			self._q.Sort = key
			self:_filtered()
		end))
	end
	for _, name in { "NotOwned", "Bias", "Wish" } do
		if not f:FindFirstChild(name) then
			continue
		end
		j:Add(f[name].Activated:Connect(function()
			Sounds.Play("Click")
			self._q[name] = not self._q[name]
			self:_filtered()
		end))
	end
	-- the group dropdown
	local groupList = f.GroupList
	local scroll = groupList.List
	local groups = Albums.Artists()
	table.sort(groups, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	table.insert(groups, 1, "")
	for i, artist in groups do
		local item = scroll.Item:Clone()
		item.Name = `Group{i}`
		item.LayoutOrder = i
		item.Visible = true
		item.Label.Text = if artist == "" then "All groups" else artist
		item.Parent = scroll
		j:Add(item.Activated:Connect(function()
			Sounds.Play("Click")
			self._q.Group = if artist == "" then nil else artist
			groupList.Visible = false
			self:_filtered()
		end))
		j:Add(item.MouseEnter:Connect(function()
			item.BackgroundTransparency = 0
		end))
		j:Add(item.MouseLeave:Connect(function()
			item.BackgroundTransparency = 1
		end))
	end
	j:Add(f.Group.Activated:Connect(function()
		Sounds.Play("Click")
		groupList.Visible = not groupList.Visible
	end))

	-- Browse: grid
	local g = frame.Pages.Browse.Grid
	j:Add(g.Prev.Activated:Connect(function()
		if self._q.Page > 1 then
			Sounds.Play("Click")
			self._q.Page -= 1
			self:_browse()
		end
	end))
	j:Add(g.Next.Activated:Connect(function()
		if self._q.Page < self._pages then
			Sounds.Play("Click")
			self._q.Page += 1
			self:_browse()
		end
	end))
	self._tiles = {}
	for i = 1, MarketConstants.PER_PAGE do
		j:Add(g[`Tile{i}`].Face.View.Activated:Connect(function()
			local l = self._tiles[i]
			if l then
				Sounds.Play("Click")
				self:_openDetail(l)
			end
		end))
	end

	-- detail
	local d = frame.Detail
	j:Add(d.Panel.Close.Activated:Connect(function()
		self:_showDetail(false)
	end))
	j:Add(d.Dim.Activated:Connect(function()
		self:_showDetail(false)
	end))
	j:Add(d.Panel.Buy.Activated:Connect(function()
		self:_buy()
	end))
	if d.Panel:FindFirstChild("Wish") then
		j:Add(d.Panel.Wish.Activated:Connect(function()
			local l = self._detail
			if l and l.C then
				Wish.Toggle(self, l.C, Wish.Get()[l.C] == nil)
			end
		end))
	end
	j:Add(d.Panel.Others.See.Activated:Connect(function()
		local l = self._detail
		if not l or not l.C then
			return
		end
		Sounds.Play("Click")
		self:_showDetail(false)
		self._q.Card = l.C
		self._q.Page = 1
		self._q.Sort = "Price"
		self:_paintFilters()
		self:_browse()
	end))

	-- offers (Market v2): the detail's MAKE AN OFFER / Cancel offer, the offer sheet, the
	-- offers sheet, Sell's how-to-sell and My listings' YOUR OFFERS
	if d.Panel:FindFirstChild("Offer") then
		j:Add(d.Panel.Offer.Activated:Connect(function()
			if self._detail and not d.Panel.YourOffer.Visible then
				Offers.Open(self)
			end
		end))
		j:Add(d.Panel.YourOffer.Cancel.Activated:Connect(function()
			Offers.CancelOn(self, self._detail and self._detail.Id)
		end))
		local op = frame.Offer.Panel
		j:Add(op.Close.Activated:Connect(function()
			Offers.Close(self)
		end))
		j:Add(frame.Offer.Dim.Activated:Connect(function()
			Offers.Close(self)
		end))
		for _, name in { "All", "Rare", "Numbered", "Dupes" } do
			j:Add(op.Filters[name].Activated:Connect(function()
				Sounds.Play("Click")
				self._offerFilter = name
				Offers.FillGrid(self)
			end))
		end
		j:Add(op.Box.Minus.Activated:Connect(function()
			if self._offer then
				Sounds.Play("Click")
				Offers.SetCoins(self, self._offer.Coins - 100)
			end
		end))
		j:Add(op.Box.Plus.Activated:Connect(function()
			if self._offer then
				Sounds.Play("Click")
				Offers.SetCoins(self, self._offer.Coins + 100)
			end
		end))
		j:Add(op.Box.Coins.Input.FocusLost:Connect(function()
			if self._offer then
				local digits = string.gsub(op.Box.Coins.Input.Text, "%D", "")
				Offers.SetCoins(self, tonumber(digits) or self._offer.Coins)
			end
		end))
		j:Add(op.Send.Activated:Connect(function()
			Offers.Send(self)
		end))
		local sp = frame.Offers.Panel
		j:Add(sp.Close.Activated:Connect(function()
			Offers.CloseSheet(self)
		end))
		j:Add(frame.Offers.Dim.Activated:Connect(function()
			Offers.CloseSheet(self)
		end))
		j:Add(frame.Pages.Listings.Panel.YourOffers.Activated:Connect(function()
			Sounds.Play("Click")
			Offers.ShowOut(self)
		end))
		local body = frame.Pages.Sell.Form.Body
		for _, k in { "Buy", "Offers" } do
			j:Add(body.Kind[k].Activated:Connect(function()
				Sounds.Play("Click")
				self._kind = k
				self:_paintForm()
			end))
		end
		j:Add(body.TakeOffers.Activated:Connect(function()
			Sounds.Play("Click")
			self._takeOffers = not self._takeOffers
			self:_paintForm()
		end))
		j:Add(PlayerData.Inventory.Offers.Observe(function()
			if self.State == "Inactive" then
				return
			end
			Offers.PaintYours(self)
			if self._offersMode and self._offersMode.Out then
				Offers.FillRows(self)
			end
			if self._detail and self._detail.C and frame.Detail.Visible then
				Offers.PaintDetail(self, self._detail)
			end
		end))
	end

	-- Sell form
	local b = frame.Pages.Sell.Form.Body
	j:Add(b.Minus.Activated:Connect(function()
		Sounds.Play("Click")
		self:_setPrice(self._price - MarketConstants.STEP)
	end))
	j:Add(b.Plus.Activated:Connect(function()
		Sounds.Play("Click")
		self:_setPrice(self._price + MarketConstants.STEP)
	end))
	j:Add(b.Price.Input.FocusLost:Connect(function()
		local digits = string.gsub(b.Price.Input.Text, "%D", "")
		self:_setPrice(tonumber(digits) or self._price)
	end))
	for _, h in MarketConstants.HOURS do
		j:Add(b.Hours[tostring(h)].Activated:Connect(function()
			Sounds.Play("Click")
			self._hours = h
			self:_paintForm()
		end))
	end
	j:Add(b.List.Activated:Connect(function()
		self:_list()
	end))

	-- My listings: COLLECT ALL, the ACTIVITY filters
	local mineP = frame.Pages.Listings.Panel
	j:Add(mineP.Stats.CollectAll.Activated:Connect(function()
		local sold = self:_badgeCount()
		if sold > 0 then
			Sounds.Play("Click")
			MarketRemote:Fire({ Action = "CollectAll" })
		end
	end))
	for _, name in Build.FEED_FILTERS do
		j:Add(mineP.Activity.Filters[name].Activated:Connect(function()
			if self._feedFilter ~= name then
				Sounds.Play("Click")
				self._feedFilter = name
				self:_fillFeed()
			end
		end))
	end

	-- server replies (and sales pushed while you're here, even with the screen shut)
	j:Add(MarketRemote:Connect(function(packet)
		if type(packet) ~= "table" then
			return
		end
		local m = packet.Message
		if Wish.OnPacket(self, packet) or Offers.OnPacket(self, packet) then
			return
		elseif m == "Browse" then
			self:_onBrowse(packet)
		elseif m == "Detail" then
			self:_onDetail(packet)
		elseif m == "Buy" then
			self:_onBuy(packet)
		elseif m == "Help" then
			self:_onHelp(packet)
		elseif m == "List" then
			self:_onList(packet)
		elseif m == "Cancel" then
			self:_onCancel(packet)
		elseif m == "Collect" then
			self:_onCollect(packet)
		elseif m == "Sold" then
			self:_onSold(packet)
		elseif m == "CollectAll" then
			self:_onCollectAll(packet)
		elseif m == "Ranks" then
			self:_onRanks(packet)
		elseif m == "Ended" then
			self:_onEnded(packet)
		end
	end), "Disconnect") -- BridgeNet2 connections have no Destroy

	for _, path in {
		PlayerData.Currencies.Won,
		PlayerData.Inventory.Cards,
		PlayerData.Inventory.Serials,
		PlayerData.Inventory.Listings,
		PlayerData.Inventory.MarketLog,
		PlayerData.Inventory.MarketSeen,
		PlayerData.Inventory.MarketEarned,
		PlayerData.GamePasses,
	} do
		j:Add(path.Observe(function()
			self:_refresh()
			self:_paintBadge()
		end))
	end

	-- the wishlist changed: the tab, the detail's button, and Browse when it's filtered by it
	j:Add(PlayerData.Inventory.Wishlist.Observe(function()
		if self.State == "Inactive" then
			return
		end
		if self._tab == "Wishlist" then
			Wish.Fill(self)
		else
			Wish.Badge(self)
		end
		if self._detail and self._detail.C then
			Wish.PaintDetail(self, self._detail.C)
		end
		if self._tab == "Browse" and self._q.Wish then
			self:_browse()
		end
	end))

	-- time left ticks, and Browse picks up other servers' listings
	j:Add(task.spawn(function()
		local n = 0
		while true do
			task.wait(1)
			n += 1
			if self.State == "Active" then
				if self._tab == "Listings" and n % 15 == 0 then
					self:_fillListings()
					if n % 30 == 0 then
						MarketRemote:Fire({ Action = "Ranks" })
					end
				elseif self._tab == "Browse" and n % MarketConstants.REFRESH == 0 and not frame.Detail.Visible then
					self:_browse()
				end
			end
		end
	end), true)

	self:_paintFilters()
end

-- opts: "Browse" (default) | "Sell" | "Listings" | "Wishlist", or a table:
--   { Tab, Card = card id (Browse: only that card), Detail = listing { Id, C, P, R? } (opens it) }
function Market:Activate(opts: any?)
	local o = if type(opts) == "table" then opts else { Tab = opts }
	Notify.Dock("Below") -- (the tabs sit under the Roblox bar, where toasts go)
	self._frame.Visible = true
	self._frame.Detail.Visible = false
	if self._frame:FindFirstChild("Offer") then
		Offers.Close(self)
		Offers.CloseSheet(self)
	end
	self._frame.Pages.Browse.Filters.GroupList.Visible = false
	self._shownCoins = nil
	if type(o.Card) == "string" and Albums.Card(o.Card) then
		self._q.Card = o.Card
		self._q.Page = 1
		self._q.Sort = "Price"
		self:_paintFilters()
		o.Tab = "Browse"
	end
	self:SetTab(o.Tab or self._tab or "Browse")
	self:_refresh()
	if self._tab ~= "Wishlist" then
		Wish.Ask(self) -- (the tab's count)
	end
	if type(o.Detail) == "table" and o.Detail.Id and o.Detail.C then
		self:_openDetail(o.Detail)
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

-- B (gamepad) backs out of the sheet on top first: an offer, the offers, then the card detail
function Market:PadBack(): boolean
	local f = self._frame
	if f:FindFirstChild("Offer") and f.Offer.Visible then
		Offers.Close(self)
		return true
	elseif f:FindFirstChild("Offers") and f.Offers.Visible then
		Offers.CloseSheet(self)
		return true
	elseif f.Detail.Visible then
		self:_showDetail(false)
		return true
	end
	return false
end

function Market:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	Notify.Dock("Top")
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self._detail = nil
		self.State = "Inactive"
	end)
end

function Market:Destroy()
	self._janitor:Destroy()
end

return Market
