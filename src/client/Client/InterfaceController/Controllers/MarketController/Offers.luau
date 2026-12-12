--| MarketController/Offers
-- Market v2's offers on the client (design board "104b · Market v2 · offers"; server:
-- Engine/OfferService). Each function takes the Market controller (self).
--   Sell       Kind: Buy now / Offers only (the price is then an asking guide), and "Take offers
--              too" for Buy now (on unless switched off)
--   Detail     MAKE AN OFFER beside BUY (alone, wide, on Offers only), the TAKES OFFERS /
--              OFFERS ONLY tag, and YOUR OFFER (with Cancel offer) when you've got one on it
--   Offer      MAKE AN OFFER: your tradeable cards (filters: All, Lucky Draw+, Numbered, Dupes
--              only), up to OFFER_CARDS of them + coins, what it's worth (MarketRemote "Worth"),
--              SEND OFFER
--   Offers     a listing's offers, best value first (Accept / Decline), or YOUR OFFERS out
--              (Cancel). My listings' rows say "N OFFERS" (MarketRemote "Offers" counts)
--   pushed     OfferIn (a new offer on your listing: a notification with VIEW) and OfferDone
--              (yours was taken, or came back)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local VirtualGrid = require(ReplicatedStorage.Modules.UI.VirtualGrid)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)

local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")

local C = Color3.fromHex
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local SAND = C("F3EEE0")
local LILAC = C("B9A6FF")
local TRACK = C("EDE4D4")

local RARE = { luckydraw = true, fansign = true, polaroid = true, oneofone = true }
local STEP = 100

local Offers = {}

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
	end
	return `{math.floor(seconds / 86400)} d`
end

local function escape(s: string): string
	return (string.gsub(string.gsub(string.gsub(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function cardsLine(g: { any }?, coins: number?): string
	local n = #(g or {})
	local parts = {}
	if n > 0 then
		table.insert(parts, `{n} card{if n == 1 then "" else "s"}`)
	end
	if (coins or 0) > 0 then
		table.insert(parts, "coins")
	end
	return table.concat(parts, " + ")
end

-- your waiting offers: { [offer id] = { L, C, R, U, S, G, M, A, E } }
function Offers.Mine(): { [string]: { [string]: any } }
	local out = {}
	for id, json in get(PlayerData.Inventory.Offers, {}) do
		local ok, o = pcall(HttpService.JSONDecode, HttpService, json)
		if ok and type(o) == "table" and type(o.L) == "string" then
			out[id] = o
		end
	end
	return out
end

local function mineOn(listingId: string?): (string?, { [string]: any }?)
	if not listingId then
		return nil, nil
	end
	for id, o in Offers.Mine() do
		if o.L == listingId then
			return id, o
		end
	end
	return nil, nil
end

-- [[ Sell ]]

function Offers.PaintSell(self)
	local b = self._frame.Pages.Sell.Form.Body
	local kind = b:FindFirstChild("Kind")
	if not kind then
		return
	end
	local offersOnly = self._kind == "Offers"
	kind.Buy.BackgroundColor3 = if offersOnly then WHITE else YELLOW
	kind.Offers.BackgroundColor3 = if offersOnly then YELLOW else WHITE
	local t = b.TakeOffers
	t.Visible = not offersOnly
	local on = self._takeOffers ~= false
	t.Track.BackgroundColor3 = if on then MINT else TRACK
	t.Track.Knob.Position = if on then UDim2.new(1, -18, 0.5, 0) else UDim2.new(0, 3, 0.5, 0)
	b.PriceLab.Text = if offersOnly then "ASKING (A GUIDE FOR OFFERS)" else "YOUR PRICE"
	if b.List.Text == "LIST CARD" and offersOnly then
		b.List.Text = "LIST FOR OFFERS"
	end
end

function Offers.ListFields(self): { [string]: any }
	return { Kind = if self._kind == "Offers" then "Offers" else nil, Offers = if self._kind ~= "Offers" and self._takeOffers == false then false else nil }
end

-- [[ Detail ]]

-- Buy and MAKE AN OFFER share the row (their centres: they're centre-anchored, Build.Offers)
local BUY_X, ROW_W, ROW_CY, GAP = 500, 412, 399, 18
local function place(btn: GuiObject, shadow: GuiObject?, x: number, w: number)
	btn.Size = UDim2.fromOffset(w, btn.Size.Y.Offset)
	btn.Position = UDim2.fromOffset(x + w / 2, ROW_CY)
	if shadow then
		shadow.Size = UDim2.fromOffset(w + 6, shadow.Size.Y.Offset)
		shadow.Position = UDim2.fromOffset(x + 1, shadow.Position.Y.Offset)
	end
end

function Offers.PaintDetail(self, l)
	local p = self._frame.Detail.Panel
	local offerBtn = p:FindFirstChild("Offer")
	if not offerBtn then
		return
	end
	local takes = MarketConstants.TakesOffers(l)
	local buyable = MarketConstants.Buyable(l)
	p.Buy.Visible, p.BuyShadow.Visible = buyable, buyable
	offerBtn.Visible, p.OfferShadow.Visible = takes, takes
	if buyable and takes then
		place(p.Buy, p.BuyShadow, BUY_X, 250)
		place(offerBtn, p.OfferShadow, BUY_X + 250 + GAP, ROW_W - 250 - GAP)
	elseif buyable then
		place(p.Buy, p.BuyShadow, BUY_X, ROW_W)
	else
		place(offerBtn, p.OfferShadow, BUY_X, ROW_W)
	end
	local tag = p.Tags:FindFirstChild("Offers")
	if tag then
		tag.Visible = takes
		tag.Text = if buyable then "TAKES OFFERS" else "OFFERS ONLY"
	end
	p.PriceLab.Text = if buyable then "PRICE" else "ASKING"
	if not buyable then
		p.After.Text = "Offers only: offer cards, coins or both"
	end
	local id, o = mineOn(l.Id)
	local yo = p:FindFirstChild("YourOffer")
	if yo then
		yo.Visible = id ~= nil
		if o then
			local n = #(o.G or {})
			local parts = {}
			if n > 0 then
				table.insert(parts, `{n} card{if n == 1 then "" else "s"}`)
			end
			if (o.M or 0) > 0 then
				table.insert(parts, `{commas(o.M)} coins`)
			end
			yo.Label.Text = `<b>YOUR OFFER</b> · {table.concat(parts, " + ")} · waiting for {escape(o.S or "the seller")}`
			p.Others.Visible = false
		end
	end
	offerBtn.Text = if id then "OFFER SENT" else "MAKE AN OFFER"
	offerBtn.BackgroundColor3 = if id then SAND else LILAC
end

-- [[ MAKE AN OFFER ]]

local function offerable(): { string }
	local list = {}
	for id, n in get(PlayerData.Inventory.Cards, {}) do
		if n > 0 and MarketConstants.Tradeable(id) then
			table.insert(list, id)
		end
	end
	table.sort(list, function(a, b)
		local ca, cb = Albums.Card(a) :: any, Albums.Card(b) :: any
		local ra, rb = Albums.RarityRank(ca.Rarity.Key), Albums.RarityRank(cb.Rarity.Key)
		if ra ~= rb then
			return ra > rb
		end
		return ca.Member.Name < cb.Member.Name
	end)
	return list
end

local function topSerial(cardId: string): number?
	local list = Albums.Serials(get(PlayerData.Inventory.Serials, {})[cardId])
	return list[#list]
end

function Offers.Grid(self)
	if self._offerGrid then
		return self._offerGrid
	end
	local scroll = self._frame.Offer.Panel.Cards
	self._offerGrid = VirtualGrid.new(scroll, scroll.Item, {
		Make = function(item)
			ButtonScale.Apply(item)
			self._janitor:Add(item.Activated:Connect(function()
				local id = item:GetAttribute("Card")
				if type(id) == "string" then
					Offers.Pick(self, id)
				end
			end))
		end,
		Fill = function(item, id: string)
			item:SetAttribute("Card", id)
			local n = get(PlayerData.Inventory.Cards, {})[id] or 0
			local card = Albums.Card(id) :: any
			Photocard.Paint(item.Card, id, n, topSerial(id))
			item.Title.Text = card.Member.Name
			item.Line.Text = card.Rarity.Name .. (if n > 1 then ` · ×{n}` else "")
			local picked = table.find(self._offer and self._offer.Picked or {}, id) ~= nil
			item.Ring.Visible = picked
			item.Tick.Visible = picked
		end,
	})
	return self._offerGrid
end

function Offers.Open(self)
	local l = self._detail
	if not l or not l.C then
		return
	end
	if mineOn(l.Id) then
		Notify.Toast("You've already got an offer on this one", { Kind = "Neutral" })
		return
	end
	local waiting = 0
	for _ in Offers.Mine() do
		waiting += 1
	end
	if waiting >= MarketConstants.OFFER_LIVE then
		Sounds.Play("Wrong")
		Notify.Toast(`You can have {MarketConstants.OFFER_LIVE} offers waiting at once: cancel one in My listings first`, { Kind = "Error" })
		return
	end
	Sounds.Play("Click")
	self._offer = { Listing = l, Picked = {}, Coins = 0 }
	self._offerFilter = "All"
	local o = self._frame.Offer
	local card = Albums.Card(l.C) :: any
	local serial = Albums.SerialText(l.C, if (l.R or 0) > 0 then l.R else nil)
	o.Panel.Sub.Text = `for {l.N or "?"}'s {card.Member.Name} · {card.Rarity.Name}{if serial then " " .. serial else ""}`
	o.Visible = true
	FrameTransition.Open(o.Panel)
	Offers.FillGrid(self)
	Offers.PaintBox(self)
end

function Offers.Close(self)
	self._offer = nil
	self._frame.Offer.Visible = false
end

function Offers.FillGrid(self)
	local p = self._frame.Offer.Panel
	local filter = self._offerFilter or "All"
	for _, name in { "All", "Rare", "Numbered", "Dupes" } do
		p.Filters[name].BackgroundColor3 = if name == filter then YELLOW else WHITE
	end
	local owned = get(PlayerData.Inventory.Cards, {})
	local list = {}
	for _, id in offerable() do
		local card = Albums.Card(id) :: any
		if filter == "Rare" and not RARE[card.Rarity.Key] then
			continue
		elseif filter == "Numbered" and not Albums.Numbered(id) then
			continue
		elseif filter == "Dupes" and (owned[id] or 0) < 2 then
			continue
		end
		table.insert(list, id)
	end
	p.Empty.Visible = #list == 0
	Offers.Grid(self):SetItems(list)
end

function Offers.Pick(self, id: string)
	local o = self._offer
	if not o then
		return
	end
	local at = table.find(o.Picked, id)
	if at then
		table.remove(o.Picked, at)
		Sounds.Play("Click")
	elseif #o.Picked >= MarketConstants.OFFER_CARDS then
		Sounds.Play("Wrong")
		Notify.Toast(`Up to {MarketConstants.OFFER_CARDS} cards an offer`, { Kind = "Neutral" })
		return
	else
		table.insert(o.Picked, id)
		Sounds.Play("Click")
		if self._worth[id] == nil then
			MarketRemote:Fire({ Action = "Worth", Cards = { id } })
		end
	end
	Offers.Grid(self):Refresh()
	Offers.PaintBox(self)
end

function Offers.SetCoins(self, n: number)
	local o = self._offer
	if not o then
		return
	end
	local have = get(PlayerData.Currencies.Won, 0)
	o.Coins = math.clamp(math.floor(n), 0, math.min(have, MarketConstants.OFFER_MAX_COINS))
	Offers.PaintBox(self)
end

function Offers.PaintBox(self)
	local o = self._offer
	local p = self._frame.Offer.Panel
	local box = p.Box
	if not o then
		return
	end
	box.Count.Text = `{#o.Picked} of {MarketConstants.OFFER_CARDS} cards`
	local names = {}
	local total, known = o.Coins, true
	for i = 1, MarketConstants.OFFER_CARDS do
		local slot = box.Slots[`Slot{i}`]
		local id = o.Picked[i]
		if id then
			Photocard.Paint(slot.Card, id, 1, topSerial(id))
			slot.Card.Visible = true
			local card = Albums.Card(id) :: any
			table.insert(names, card.Member.Name)
			local w = self._worth[id]
			if w == nil then
				known = false
			else
				total += w
			end
		else
			slot.Card.Visible = false
		end
	end
	box.Names.Text = if #names > 0 then table.concat(names, ", ") else "Tap your cards on the left to add them"
	box.Coins.Input.Text = commas(o.Coins)
	box.Have.Text = `of {commas(get(PlayerData.Currencies.Won, 0))}`
	box.Worth.Value.Amount.Text = if known then commas(total) else "…"
	local any = #o.Picked > 0 or o.Coins > 0
	p.Send.BackgroundColor3 = if any then MINT else SAND
	p.Send.Text = if any then "SEND OFFER" else "ADD A CARD OR COINS"
end

function Offers.Send(self)
	local o = self._offer
	if not o or (#o.Picked == 0 and o.Coins <= 0) then
		Sounds.Play("Wrong")
		return
	end
	Sounds.Play("Click")
	MarketRemote:Fire({ Action = "Offer", Id = o.Listing.Id, Cards = o.Picked, Coins = o.Coins })
end

function Offers.CancelOn(self, listingId: string?)
	local id = mineOn(listingId)
	if id then
		Sounds.Play("Click")
		MarketRemote:Fire({ Action = "OfferCancel", Offer = id })
	end
end

-- [[ Offers in (one of your listings) / YOUR OFFERS out ]]

function Offers.ShowIn(self, listingId: string)
	local l
	for _, x in self:_mine() do
		if x.Id == listingId then
			l = x
		end
	end
	if not l then
		return
	end
	self._offersMode = { In = listingId, Listing = l, List = nil }
	local sheet = self._frame.Offers
	local card = Albums.Card(l.C) :: any
	local p = sheet.Panel
	Photocard.Paint(p.Card, l.C, 1, if (l.R or 0) > 0 then l.R else nil)
	p.Card.Visible = true
	p.Title.Position = UDim2.fromOffset(102, p.Title.Position.Y.Offset)
	p.Sub.Position = UDim2.fromOffset(102, p.Sub.Position.Y.Offset)
	local serial = Albums.SerialText(l.C, if (l.R or 0) > 0 then l.R else nil)
	p.Title.Text = `Offers for {card.Member.Name} · {card.Rarity.Name}{if serial then " " .. serial else ""}`
	local how = if MarketConstants.Buyable(l) then `Buy now {commas(l.P)}` else `Offers only · asking {commas(l.P)}`
	p.Sub.Text = `{how} · {span((l.E or 0) - os.time())} left. Take an offer and the others go back to their senders.`
	sheet.Visible = true
	FrameTransition.Open(p)
	Offers.FillRows(self)
	MarketRemote:Fire({ Action = "Offers", Id = listingId })
end

function Offers.ShowOut(self)
	self._offersMode = { Out = true }
	local sheet = self._frame.Offers
	local p = sheet.Panel
	p.Card.Visible = false
	p.Title.Position = UDim2.fromOffset(24, p.Title.Position.Y.Offset)
	p.Sub.Position = UDim2.fromOffset(24, p.Sub.Position.Y.Offset)
	p.Title.Text = "YOUR OFFERS"
	p.Sub.Text = `What you've offered on other players' cards ({MarketConstants.OFFER_LIVE} at a time). It's held until they answer; anything not taken comes back.`
	sheet.Visible = true
	FrameTransition.Open(p)
	Offers.FillRows(self)
end

function Offers.CloseSheet(self)
	self._offersMode = nil
	self._frame.Offers.Visible = false
end

-- the row's cards, "No cards: coins only" when there are none, and the worth line under the
-- coins (or in their place when there are no coins)
local function paintAmounts(f: Instance, g: { any }?, coins: number?)
	local n = #(g or {})
	local nc = f:FindFirstChild("NoCards")
	if nc then
		nc.Visible = n == 0
	end
	local has = (coins or 0) > 0
	f.Plus.Visible = has
	f.Plus.Coins.Amount.Text = commas(coins or 0)
	f.Worth.Position = UDim2.fromOffset(f.Worth.Position.X.Offset, if has then 48 else 36)
end

local function paintMinis(cards: Instance, g: { any }?)
	for i = 1, MarketConstants.OFFER_CARDS do
		local mini = cards[`C{i}`]
		local x = g and g[i]
		if type(x) == "table" and type(x[1]) == "string" then
			Photocard.Paint(mini, x[1], 1, if (tonumber(x[2]) or 0) > 0 then x[2] else nil)
			mini.Visible = true
		else
			mini.Visible = false
		end
	end
end

function Offers.FillRows(self)
	local mode = self._offersMode
	local sheet = self._frame.Offers
	if not mode then
		return
	end
	local p = sheet.Panel
	local scroll = p.List
	local rows = {}
	if mode.Out then
		for id, o in Offers.Mine() do
			table.insert(rows, { Id = id, Out = o })
		end
		table.sort(rows, function(a, b)
			return (a.Out.A or 0) > (b.Out.A or 0)
		end)
		p.Empty.Text = "No offers out. Find a card on Browse and tap MAKE AN OFFER."
	else
		for _, o in mode.List or {} do
			table.insert(rows, { Id = o.Id, In = o })
		end
		p.Empty.Text = if mode.List == nil then "Loading offers…" else "No offers yet. They show up here (and you hear about them) as they come in."
	end
	p.Empty.Visible = #rows == 0
	self._offerRows = self._offerRows or {}
	for i = #self._offerRows + 1, #rows do
		local r = scroll.Row:Clone()
		r.Name = `Offer{i}`
		r.Parent = scroll
		ButtonScale.ApplyToDescendants(r)
		self._offerRows[i] = r
		self._janitor:Add(r.Face.Accept.Activated:Connect(function()
			local m = self._offersMode
			local offerId = r:GetAttribute("Offer")
			if m and m.In and offerId then
				Sounds.Play("Click")
				MarketRemote:Fire({ Action = "OfferAnswer", Id = m.In, Offer = offerId, Accept = true })
			end
		end))
		self._janitor:Add(r.Face.Decline.Activated:Connect(function()
			local m = self._offersMode
			local offerId = r:GetAttribute("Offer")
			if not m or not offerId then
				return
			end
			Sounds.Play("Click")
			if m.In then
				MarketRemote:Fire({ Action = "OfferAnswer", Id = m.In, Offer = offerId, Accept = false })
			else
				MarketRemote:Fire({ Action = "OfferCancel", Offer = offerId })
			end
		end))
	end
	for i, r in self._offerRows do
		local x = rows[i]
		r.Visible = x ~= nil
		r.LayoutOrder = i
		if not x then
			continue
		end
		r:SetAttribute("Offer", x.Id)
		local f = r.Face
		if x.In then
			local o = x.In
			f.Who.Text = o.N or "?"
			f.Sub.Text = cardsLine(o.G, o.M)
			f.Best.Visible = i == 1 and #rows > 1
			paintMinis(f.Cards, o.G)
			paintAmounts(f, o.G, o.M)
			f.Worth.Text = `worth about {commas(o.Worth or 0)}`
			f.Accept.Visible, f.AcceptShadow.Visible = true, true
			f.Decline.Text = "DECLINE"
			f.BackgroundColor3 = if i == 1 and #rows > 1 then C("FFF6D6") else WHITE
		else
			local o = x.Out
			local card = Albums.Card(o.C)
			f.Who.Text = if card then card.Member.Name else "A card"
			f.Sub.Text = `{if card then card.Rarity.Name else "?"} · to {o.S or "?"}`
			f.Best.Visible = false
			paintMinis(f.Cards, o.G)
			paintAmounts(f, o.G, o.M)
			f.Worth.Text = `waiting · ends in {span((o.E or 0) - os.time())}`
			f.Accept.Visible, f.AcceptShadow.Visible = false, false
			f.Decline.Text = "CANCEL"
			f.BackgroundColor3 = WHITE
		end
	end
end

-- [[ My listings ]]

-- the "N OFFERS" chip on a listing's row (counts from MarketRemote "Offers")
function Offers.PaintRow(self, r: Instance, l)
	local chip = r.Face.Chips:FindFirstChild("Offers")
	if not chip then
		return
	end
	local n = l and l.S == "On" and (self._offerCounts or {})[l.Id] or 0
	chip.Visible = n > 0
	chip.Text = `{n} OFFER{if n == 1 then "" else "S"}`
	-- (an Offers only listing's price is an asking guide)
	if l and l.S == "On" and not MarketConstants.Buyable(l) then
		r.Face.Get.Text = if n > 0 then "offers only · tap the offers" else "offers only · asking"
	end
end

function Offers.PaintYours(self)
	local b = self._frame.Pages.Listings.Panel:FindFirstChild("YourOffers")
	if not b then
		return
	end
	local n = 0
	for _ in Offers.Mine() do
		n += 1
	end
	b.Text = if n > 0 then `YOUR OFFERS · {n}` else "YOUR OFFERS"
end

-- [[ Replies ]]

function Offers.OnPacket(self, packet): boolean
	local m = packet.Message
	if m == "Worth" then
		for id, v in if type(packet.Values) == "table" then packet.Values else {} do
			self._worth[id] = v
		end
		Offers.PaintBox(self)
		return true
	elseif m == "Offer" then
		if not packet.Ok then
			Sounds.Play("Wrong")
			Notify.Toast(packet.Text or "Couldn't send that offer", { Kind = "Error" })
			return true
		end
		Sounds.Play("MarketList")
		Notify.Show("Success", "Offer sent!", "We'll tell you when they answer. It's held until then.", { Silent = true })
		Offers.Close(self)
		if self._detail then
			Offers.PaintDetail(self, self._detail)
		end
		return true
	elseif m == "OfferCancel" then
		if packet.Ok then
			Notify.Toast("Offer cancelled: it's all back", { Kind = "Neutral" })
		else
			Notify.Toast(packet.Text or "Couldn't cancel that", { Kind = "Error" })
		end
		return true
	elseif m == "Offers" then
		if type(packet.Counts) == "table" then
			self._offerCounts = packet.Counts
			if self.State ~= "Inactive" and self._tab == "Listings" then
				self:_fillListings()
			end
		end
		local mode = self._offersMode
		if mode and mode.In and packet.Id == mode.In and type(packet.List) == "table" then
			mode.List = packet.List
			Offers.FillRows(self)
		end
		return true
	elseif m == "OfferAnswer" then
		if packet.Ok and packet.Accept then
			local card = Albums.Card(packet.Card or "")
			Sounds.Play("MarketBuy")
			Notify.Show("Success", "Traded!", `{if card then card.Member.Name else "Your card"} is gone, and what they offered is in your binder`, { Silent = true })
			Offers.CloseSheet(self)
		elseif packet.Ok then
			Notify.Toast("Declined: it goes back to them", { Kind = "Neutral" })
		else
			Notify.Toast(packet.Text or "Couldn't do that", { Kind = "Error" })
		end
		local mode = self._offersMode
		if mode and mode.In then
			MarketRemote:Fire({ Action = "Offers", Id = mode.In })
		else
			MarketRemote:Fire({ Action = "Offers" })
		end
		return true
	elseif m == "OfferIn" then
		local card = Albums.Card(packet.Card or "")
		if not card then
			return true
		end
		self._offerCounts = self._offerCounts or {}
		self._offerCounts[packet.Id] = math.max(self._offerCounts[packet.Id] or 0, packet.Count or 1)
		Notify.Show("Notify", `New offer for your {card.Member.Name}!`, "Take a look: accept it, or wait for a better one", {
			Action = "VIEW",
			OnAction = function()
				local function show()
					self:SetTab("Listings")
					Offers.ShowIn(self, packet.Id)
				end
				if self.State == "Active" then
					show()
				elseif self._interface.Mode == "Gameplay" then
					self._interface:Open("Market", "Listings")
					task.delay(0.3, show)
				end
			end,
		})
		local mode = self._offersMode
		if mode and mode.In == packet.Id then
			MarketRemote:Fire({ Action = "Offers", Id = packet.Id })
		elseif self.State ~= "Inactive" and self._tab == "Listings" then
			self:_fillListings()
		end
		return true
	elseif m == "OfferDone" then
		local card = Albums.Card(packet.Card or "")
		local name = if card then card.Member.Name else "the card"
		if packet.Accepted then
			Sounds.Play("MarketBuy")
			local serial = Albums.SerialText(packet.Card or "", packet.Serial)
			Notify.Show("Success", "Offer accepted!", `{name}{if serial then " " .. serial else ""} is in your binder`, { Silent = true })
		else
			Notify.Show("Neutral", `Your offer for {name} came back`, `{packet.Why or "It went another way"}: your cards and coins are back`)
		end
		if self._offersMode and self._offersMode.Out then
			Offers.FillRows(self)
		end
		return true
	end
	return false
end

return Offers
