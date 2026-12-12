--| MarketConstants
-- The Market (design boards "60 · Market · Browse", "60b · Sell a card", "60c · Card detail +
-- buy"): players buy and sell their photocards, any rarity (26 Nov 2026: Standard, Selca and
-- Store Benefit too), with each other, for coins only (never Robux). Engine/MarketService runs it; MarketController is the screen.
--   MarketConstants.Tradeable(cardId) → boolean
--   MarketConstants.Floor(cardId) → number       (the lowest price a card can be listed for)
--   MarketConstants.Payout(price) → number       (what the seller gets, after the fee)
--   MarketConstants.Cap(cardId) → number         (the highest price a card can be listed for)
--   MarketConstants.Decode(json) → listing?      (an Inventory.Listings entry)
--   MarketConstants.TakesOffers(listing) / Buyable(listing) → boolean
--   MarketConstants.Worth(cardId, sales?) → number (an offer's "Worth about")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Albums = require(ReplicatedStorage.Modules.Library.Albums)

local MarketConstants = {}

MarketConstants.MAP = "Market_v1" -- MemoryStore SortedMap: every listing, by price
MarketConstants.CLAIM_STORE = "MarketClaims_v1" -- DataStore: who got each listing (a buyer, or the seller back)
MarketConstants.SALES_STORE = "MarketSales_v1" -- DataStore: each card id's last SALES_KEPT sale prices

-- the rarities that can be listed, worst to best: every one
MarketConstants.RARITIES = { "standard", "selca", "store", "luckydraw", "fansign", "polaroid", "oneofone" }
MarketConstants.RARITY_COLOURS = { standard = "F3EEE0", selca = "FFD2E5", store = "A7E9B8", luckydraw = "FFFFFF", fansign = "FFFFFF", polaroid = "FBF7F0", oneofone = "FFFFFF" }
-- (Lucky Draw, Fansign and One of One are white under their Photocard foil: holo, glitter, rainbow)
MarketConstants.ONE_OF_ONE_FLOOR = 50000 -- (a One of One can't be sold to the game, so it has no Sell price; well over a Polaroid's 5,000)

MarketConstants.FEE = 0.10 -- taken from the price when a card sells (a coin sink)
MarketConstants.LIMIT = 10 -- listings at once
MarketConstants.LIMIT_VIP = 20
MarketConstants.HOURS = { 24, 48, 168 } -- how long a listing can stay up (the Sell form's chips)
MarketConstants.DEFAULT_HOURS = 48
MarketConstants.STEP = 50 -- the − / + on the price
MarketConstants.MAX_PRICE = 10000000
-- Guardrails (26 Nov 2026): so a junk card listed for millions can't move coins from one account
-- to another (an alt), each rarity has a price cap, and selling needs SELL_LEVEL (buying doesn't).
MarketConstants.CAPS = { standard = 1000, selca = 2500, store = 5000, luckydraw = 20000, fansign = 100000, polaroid = 500000, oneofone = 10000000 }
MarketConstants.SELL_LEVEL = 5
MarketConstants.PER_PAGE = 8 -- Browse tiles a page
MarketConstants.SALES_KEPT = 5
MarketConstants.REFRESH = 20 -- seconds between each server's reads of the whole map
MarketConstants.SORTS = { "Price", "Newest", "Rarest", "Serial" }
-- the Wishlist (Engine/WishlistService; design board "113"): cards a player wants, told the
-- moment one is listed in any server. Owners see how many players want a card (counts only).
MarketConstants.WISH_MAX = 20
MarketConstants.WISH_STORE = "WishCounts_v1" -- DataStore: album id → { [card id] = players wanting it }
MarketConstants.WISH_TTL = 300 -- seconds a server keeps an album's counts before reading them again

-- Offers (Market v2, design board "104b · Market v2 · offers"; Engine/OfferService): cards,
-- coins or both offered on a listing, held until the seller answers. A listing is Buy now
-- (K = nil; takes offers unless O = false) or Offers only (K = "Offers": P is an asking guide).
MarketConstants.OFFER_MAP = "MarketOffers_v1" -- MemoryStore SortedMap: "<listing id>|<offer id>" → the offer
MarketConstants.OFFER_CLAIMS = "MarketOfferClaims_v1" -- DataStore: each offer's fate, first write wins
MarketConstants.OFFER_CARDS = 5 -- cards in one offer, at most
MarketConstants.OFFER_LIVE = 3 -- offers one player can have waiting
MarketConstants.OFFER_IN = 10 -- offers one listing can hold
MarketConstants.OFFER_MAX_COINS = 10000000
MarketConstants.OFFER_GRACE = 600 -- seconds after a listing ends before its offers give up on the seller
MarketConstants.KINDS = { "Buy", "Offers" } -- the Sell form's "how to sell"

-- whether a listing (map entry or Inventory.Listings entry) takes offers / can be bought
function MarketConstants.TakesOffers(l: { [string]: any }): boolean
	return l.K == "Offers" or l.O ~= false
end
function MarketConstants.Buyable(l: { [string]: any }): boolean
	return l.K ~= "Offers"
end

-- what a card's worth for an offer's "Worth about": the middle of its last sales, else its floor
function MarketConstants.Worth(cardId: string, sales: { any }?): number
	local prices = {}
	for _, s in sales or {} do
		if type(s) == "table" and type(s.P) == "number" then
			table.insert(prices, s.P)
		end
	end
	if #prices == 0 then
		local floor = MarketConstants.Floor(cardId)
		return if floor >= MarketConstants.MAX_PRICE then 0 else floor
	end
	table.sort(prices)
	return prices[math.ceil(#prices / 2)]
end

local tradeable = {}
for _, key in MarketConstants.RARITIES do
	tradeable[key] = true
end

-- (never on the Market, 1 Dec 2026: any card of an Exclusive album, the gift-only cards: each
-- stays with whoever was given it. A pulled One of One can still be traded.)
function MarketConstants.Tradeable(cardId: string): boolean
	local card = Albums.Card(cardId)
	if not card or card.Album.Exclusive then
		return false
	end
	return tradeable[card.Rarity.Key] == true
end

function MarketConstants.Floor(cardId: string): number
	local card = Albums.Card(cardId)
	if not card then
		return MarketConstants.MAX_PRICE
	end
	return card.Rarity.Sell or MarketConstants.ONE_OF_ONE_FLOOR
end

function MarketConstants.Cap(cardId: string): number
	local card = Albums.Card(cardId)
	return card and MarketConstants.CAPS[card.Rarity.Key] or MarketConstants.MAX_PRICE
end

function MarketConstants.Payout(price: number): number
	return price - math.floor(price * MarketConstants.FEE)
end

function MarketConstants.Decode(json: any): { [string]: any }?
	if type(json) ~= "string" or json == "" then
		return nil
	end
	local ok, t = pcall(HttpService.JSONDecode, HttpService, json)
	return if ok and type(t) == "table" and type(t.C) == "string" then t else nil
end

return MarketConstants
