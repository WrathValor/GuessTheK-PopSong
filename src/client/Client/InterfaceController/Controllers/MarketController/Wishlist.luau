--| MarketController/Wishlist
-- The Market's side of the Wishlist (design board "113 · Wishlist"; server: Engine/WishlistService).
--   Wishlist tab   your wishlisted cards (Inventory.Wishlist, MarketConstants.WISH_MAX at most),
--                  listed ones first: how many are on sale and the lowest price (MarketRemote
--                  "WishInfo"), VIEW (the cheapest copy's detail) and Remove. The tab's red count
--                  is how many of them are on sale now.
--   Browse         the "On my wishlist" toggle (Filters.Wish: q.Wish)
--   Detail         ADD TO WISHLIST / ON YOUR WISHLIST under the card
--   Sell           "N WANT THIS" on your cards other players want (MarketRemote "Wanted"),
--                  and those cards first
--   WishListed     a card you want was just listed in some server: a notification with VIEW
-- Counts only, never names. Each function takes the Market controller (self).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)

local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")

local C = Color3.fromHex
local WHITE = C("FFFFFF")
local PINK = C("FF9EC4")
local GREEN = C("2E8B57")
local MUTED = C("6B6480")

local Wish = {}

local function commas(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

local function wishlist(): { [string]: number }
	local ok, v = pcall(PlayerData.Inventory.Wishlist.Get)
	return if ok and type(v) == "table" then v else {}
end
Wish.Get = wishlist

-- the wishlisted card ids, newest first
function Wish.List(): { string }
	local wl = wishlist()
	local out = {}
	for id in wl do
		if Albums.Card(id) then
			table.insert(out, id)
		end
	end
	table.sort(out, function(a, b)
		return (wl[a] or 0) > (wl[b] or 0)
	end)
	return out
end

-- live copies of every wishlisted card (fills the tab and its count when it comes back)
function Wish.Ask(self)
	local list = Wish.List()
	if #list > 0 then
		MarketRemote:Fire({ Action = "WishInfo", Cards = list })
	else
		self._wishInfo = {}
		Wish.Badge(self)
	end
end

function Wish.Toggle(self, cardId: string, on: boolean)
	if on and not MarketConstants.Tradeable(cardId) then
		Notify.Toast("That card can't be wishlisted", { Kind = "Error" })
		return
	end
	Sounds.Play("Click")
	MarketRemote:Fire({ Action = "Wish", Card = cardId, On = on })
end

-- the tab's red count: wishlisted cards on sale now
function Wish.Badge(self)
	local badge = self._frame.Header.Tabs:FindFirstChild("Wishlist")
	badge = badge and badge:FindFirstChild("Badge")
	if not badge then
		return
	end
	local wl = wishlist()
	local n = 0
	for id, e in self._wishInfo or {} do
		if wl[id] and (e.Count or 0) > 0 then
			n += 1
		end
	end
	badge.Visible = n > 0
	badge.Text = tostring(n)
end

function Wish.Fill(self)
	local page = self._frame.Pages:FindFirstChild("Wishlist")
	if not page then
		return
	end
	local panel = page.Panel
	local scroll = panel.List
	local info = self._wishInfo or {}
	local list = Wish.List()
	-- listed ones first (cheapest first), then the rest, newest first
	local order = {}
	for i, id in list do
		order[id] = i
	end
	table.sort(list, function(a, b)
		local ca, cb = (info[a] and info[a].Count or 0) > 0, (info[b] and info[b].Count or 0) > 0
		if ca ~= cb then
			return ca
		end
		return order[a] < order[b]
	end)
	panel.TitleRow.Info.Text = `{#list} of {MarketConstants.WISH_MAX} · listed ones first`
	panel.Empty.Visible = #list == 0
	self._wishRows = self._wishRows or {}
	for i = #self._wishRows + 1, #list do
		local r = scroll.Row:Clone()
		r.Name = `Wish{i}`
		r.Parent = scroll
		ButtonScale.ApplyToDescendants(r)
		self._wishRows[i] = r
		self._janitor:Add(r.Face.View.Activated:Connect(function()
			local id = r:GetAttribute("Card")
			local e = id and (self._wishInfo or {})[id]
			if e and e.Id then
				Sounds.Play("Click")
				self:_openDetail({ Id = e.Id, C = id, P = e.Lowest or 0 })
			end
		end))
		self._janitor:Add(r.Face.Unwish.Activated:Connect(function()
			local id = r:GetAttribute("Card")
			if type(id) == "string" then
				Wish.Toggle(self, id, false)
			end
		end))
	end
	for i, r in self._wishRows do
		local id = list[i]
		local card = id and Albums.Card(id)
		r.Visible = card ~= nil
		r.LayoutOrder = i
		if card then
			local f = r.Face
			r:SetAttribute("Card", id)
			Photocard.Paint(f.Card, id, 1, nil)
			f.Title.Text = card.Member.Name
			f.Line.Text = `{card.Album.Artist} · {card.Album.Name}`
			local tag = f.Chips.Rarity
			tag.Text = card.Rarity.Name
			tag.BackgroundColor3 = C(MarketConstants.RARITY_COLOURS[card.Rarity.Key] or "FFFFFF")
			local foil = tag:FindFirstChild("Foil")
			if foil then
				local g = CardDecor.FOILS[card.Rarity.Key]
				foil.Enabled = g ~= nil
				if g then
					foil.Color = g
				end
			end
			local e = info[id]
			local count = e and e.Count or 0
			local known = e ~= nil
			f.OnSale.Text = if not known then "checking…" elseif count > 0 then `{count} on sale` else "none on sale"
			f.OnSale.TextColor3 = if count > 0 then GREEN else MUTED
			-- (alone, "none on sale" sits level with "we'll tell you"; with a price, above it)
			f.OnSale.Position = UDim2.fromOffset(f.OnSale.Position.X.Offset, if count > 0 then 18 else 33)
			f.From.Visible = count > 0
			if count > 0 then
				f.From.Price.Amount.Text = commas(e.Lowest or 0)
			end
			f.View.Visible = count > 0
			local shadow = f:FindFirstChild("ViewShadow")
			if shadow then
				shadow.Visible = count > 0
			end
			f.Waiting.Visible = count == 0
			f.BackgroundColor3 = WHITE
		end
	end
	Wish.Badge(self)
end

-- the detail's wish button for the card it shows
function Wish.PaintDetail(self, cardId: string?)
	local p = self._frame.Detail.Panel
	local b = p:FindFirstChild("Wish")
	if not b then
		return
	end
	local ok, owned = pcall(PlayerData.Inventory.Cards.Get)
	local mine = cardId ~= nil and ok and type(owned) == "table" and (owned[cardId] or 0) > 0
	local show = cardId ~= nil and MarketConstants.Tradeable(cardId)
	b.Visible = show
	local shadow = p:FindFirstChild("WishShadow")
	if shadow then
		shadow.Visible = show
	end
	local on = cardId ~= nil and wishlist()[cardId] ~= nil
	b.Text = if on then "ON YOUR WISHLIST" elseif mine then "WISHLIST ANOTHER" else "ADD TO WISHLIST"
	b.BackgroundColor3 = if on then WHITE else PINK
end

-- Sell: ask how many players want your cards (then the tiles repaint, wanted ones first)
function Wish.AskWanted(self, ids: { string })
	local key = table.concat(ids, ",")
	if key == self._wantedKey and os.clock() - (self._wantedAt or 0) < 60 then
		return
	end
	self._wantedKey, self._wantedAt = key, os.clock()
	if #ids > 0 then
		MarketRemote:Fire({ Action = "Wanted", Cards = ids })
	end
end

function Wish.SellChip(self, item: Instance, id: string)
	local chip = item:FindFirstChild("Want")
	if not chip then
		return
	end
	local n = (self._wanted or {})[id] or 0
	chip.Visible = n > 0
	chip.Text = if n == 1 then "1 WANTS THIS" else `{n} WANT THIS`
end

function Wish.Wanted(self, id: string): number
	return (self._wanted or {})[id] or 0
end

-- MarketRemote replies (true when it was one of these)
function Wish.OnPacket(self, packet): boolean
	local m = packet.Message
	if m == "Wish" then
		if not packet.Ok then
			Notify.Toast(packet.Text or "Couldn't change your wishlist", { Kind = "Error" })
		elseif packet.On then
			Notify.Toast("Added to your wishlist: we'll tell you when one's listed", { Kind = "Success" })
		end
		return true
	elseif m == "WishInfo" then
		if type(packet.Info) == "table" then
			self._wishInfo = self._wishInfo or {}
			for id, e in packet.Info do
				self._wishInfo[id] = e
			end
		end
		if self.State ~= "Inactive" and self._tab == "Wishlist" then
			Wish.Fill(self)
		else
			Wish.Badge(self)
		end
		return true
	elseif m == "Wanted" then
		self._wanted = self._wanted or {}
		for id, n in if type(packet.Counts) == "table" then packet.Counts else {} do
			self._wanted[id] = n
		end
		if self.State ~= "Inactive" and self._tab == "Sell" then
			self:_fillSell()
		end
		return true
	elseif m == "WishListed" then
		local card = Albums.Card(packet.Card or "")
		if not card or not wishlist()[packet.Card] then
			return true
		end
		self._wishInfo = self._wishInfo or {}
		local e = self._wishInfo[packet.Card] or { Count = 0 }
		e.Count = (e.Count or 0) + 1
		if not e.Lowest or (packet.Price or 0) < e.Lowest then
			e.Lowest, e.Id = packet.Price, packet.Id
		end
		self._wishInfo[packet.Card] = e
		Wish.Badge(self)
		local serial = Albums.SerialText(packet.Card, packet.Serial)
		Notify.Show("Notify", `{card.Member.Name} is on the Market!`, `A {card.Rarity.Name}{if serial then " " .. serial else ""} from your wishlist, for {commas(packet.Price or 0)} coins`, {
			Action = "VIEW",
			OnAction = function()
				local l = { Id = packet.Id, C = packet.Card, P = packet.Price or 0, R = packet.Serial }
				if self.State == "Active" then
					self:_openDetail(l)
				elseif self._interface.Mode == "Gameplay" then
					self._interface:Open("Market", { Tab = "Browse", Detail = l })
				end
			end,
		})
		return true
	end
	return false
end

return Wish
