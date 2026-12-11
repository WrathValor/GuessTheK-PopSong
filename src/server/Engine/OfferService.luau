--| OfferService
-- Market v2's offers (design board "104b · Market v2 · offers"): cards, coins or both offered on
-- another player's listing, held until the seller answers. Every listing takes offers unless its
-- seller switched them off; an Offers only listing (K = "Offers") can't be bought at all.
--   • Sending an offer takes its cards (with their highest serials, like listing) and coins out
--     of your binder into Inventory.Offers, and puts it in OFFER_MAP ("<listing>|<offer>"), where
--     the seller's server reads it. OFFER_CARDS cards at most, OFFER_LIVE offers waiting each,
--     OFFER_IN on one listing, one per listing per player.
--   • Each offer's fate is a DataStore record (OFFER_CLAIMS, first write wins):
--       "Cancelled" (you took it back), "Declined" (the seller said no), "Returned" (the listing
--       went another way), "Accepting" → "Accepted" (the seller took it).
--     Accepting also writes the listing's claim (MarketConstants.CLAIM_STORE, shared with buying):
--     { O = offer id, U = buyer, N, T, G = cards, M = coins }, so a card can't be bought and
--     traded too. The seller gets the offer's cards, and its coins minus the FEE, at once.
--   • The buyer's side settles wherever they are: a durable message (PlayerData.SendMessage)
--     when the seller answers or the listing closes, and every waiting offer is checked on joining
--     and every OFFER_POLL seconds (resolve): accepted → the card comes in; otherwise everything
--     held comes back. An offer whose listing is gone, or OFFER_GRACE past its end, comes back.
-- MarketRemote, client → server:
--   { Action = "Offer", Id = listing id, Cards = { card id }, Coins }   (send one)
--   { Action = "OfferCancel", Offer }                                    (take yours back)
--   { Action = "Offers", Id? }   the offers on your listing Id (and every open listing's count)
--   { Action = "OfferAnswer", Id = listing id, Offer, Accept }
--   { Action = "Worth", Cards = { card id } }   each card's worth (MarketConstants.Worth)
-- MarketRemote, server → client: { Message = <the Action>, Ok, Text?, … }:
--   Offer { Id, Offer? }   OfferCancel { Offer }   OfferAnswer { Offer, Accept }
--   Offers { Id?, List = { { Id, U, N, G, M, A, Worth } }, Counts = { [listing id] = n } }
--   Worth { Values = { [card id] = n } }
-- and pushed: { Message = "OfferIn", Id, Card, Count } (a new offer on your listing),
--   { Message = "OfferDone", Offer, Card, Serial?, Accepted, Why? } (yours was settled).

local MemoryStoreService = game:GetService("MemoryStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Levels = require(ReplicatedStorage.Modules.Levels)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local Analytics = require(script.Parent.Analytics)
local SerialService = require(script.Parent.SerialService)
local MarketService = require(script.Parent.MarketService)

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")

local M = MarketService.Internal
local reply = M.Reply

local OfferService = {}

local OFFER_POLL = 120 -- seconds between checks of an online player's waiting offers
local JOIN_DELAY = 12 -- seconds after joining before waiting offers are checked
local ACCEPTING_STALE = 300 -- an "Accepting" with no listing claim this long after: the seller fell over
local WHY = {
	Declined = "The seller said no",
	Returned = "The card went another way",
	Cancelled = "You took it back",
}

local reading: { [Player]: boolean } = {}

-- [[ Helpers ]]

local function offerMap(): MemoryStoreSortedMap?
	local ok, m = pcall(MemoryStoreService.GetSortedMap, MemoryStoreService, MarketConstants.OFFER_MAP)
	return if ok then m else nil
end

local function key(listingId: string, offerId: string): string
	return `{listingId}|{offerId}`
end

local function decode(json: any): { [string]: any }?
	if type(json) ~= "string" or json == "" then
		return nil
	end
	local ok, t = pcall(HttpService.JSONDecode, HttpService, json)
	return if ok and type(t) == "table" and type(t.L) == "string" then t else nil
end

local function myOffers(data): { [string]: { [string]: any } }
	local out = {}
	for id, json in data.Inventory.Offers.Get() or {} do
		local o = decode(json)
		if o then
			out[id] = o
		end
	end
	return out
end

local function cardName(cardId: string): string
	local card = Albums.Card(cardId)
	return card and card.Member.Name or "a card"
end

-- every offer on a listing in the map: { offer } (yields)
local function offersOn(listingId: string): ({ { [string]: any } }, boolean)
	local m = offerMap()
	if not m then
		return {}, false
	end
	local ok, items = pcall(m.GetRangeAsync, m, Enum.SortDirection.Ascending, 50, { key = listingId .. "|" }, { key = listingId .. "|~" })
	if not ok then
		warn(`[OfferService] couldn't read offers on {listingId}: {items}`)
		return {}, false
	end
	local out = {}
	for _, item in items do
		if type(item.value) == "table" then
			local o = item.value
			o.Id = string.match(item.key, "|(.+)$")
			table.insert(out, o)
		end
	end
	return out, true
end

local function dropFromMap(listingId: string, offerId: string)
	local m = offerMap()
	if m then
		pcall(m.RemoveAsync, m, key(listingId, offerId))
	end
end

-- an offer's fate: UpdateAsync that writes `state` when `allowed(old)` says so. Returns
-- (reached the store, what's stored now)
local function setFate(offerId: string, state: string, allowed: (any) -> boolean): (boolean, any)
	local s = M.Store(MarketConstants.OFFER_CLAIMS)
	if not s then
		return false, nil
	end
	for try = 1, 3 do
		local now = nil
		local ok, err = pcall(s.UpdateAsync, s, offerId, function(old)
			if allowed(old) then
				now = { S = state, T = os.time() }
				return now
			end
			now = old
			return nil
		end)
		if ok then
			return true, now
		end
		warn(`[OfferService] couldn't set offer {offerId} to {state} (try {try}): {err}`)
		task.wait(try)
	end
	return false, nil
end

local function fateOf(offerId: string): (boolean, any)
	local s = M.Store(MarketConstants.OFFER_CLAIMS)
	if not s then
		return false, nil
	end
	local ok, v = pcall(s.GetAsync, s, offerId)
	return ok, if ok then v else nil
end

local function listingClaim(listingId: string): (boolean, any)
	local s = M.Store(MarketConstants.CLAIM_STORE)
	if not s then
		return false, nil
	end
	local ok, v = pcall(s.GetAsync, s, listingId)
	return ok, if ok then v else nil
end

local function tell(userId: number, message: { [string]: any })
	local ok, err = pcall(PlayerData.SendMessage, userId, message)
	if not ok then
		warn(`[OfferService] couldn't message {userId}: {err}`)
	end
end

local function worth(cardId: string): number
	return MarketConstants.Worth(cardId, M.SalesOf(cardId))
end

-- [[ The buyer's side ]]

-- everything an offer held goes back (call inside a PlayerData.Batch)
local function giveBack(data, o)
	for _, g in o.G or {} do
		if type(g) == "table" and type(g[1]) == "string" then
			M.AddCopy(data, g[1], tonumber(g[2]))
		end
	end
	if (o.M or 0) > 0 then
		Currencies.Data(data, "Coins").Increment(o.M)
	end
end

-- settles one of your waiting offers if its fate is known (yields)
local function resolve(player: Player, data, offerId: string)
	local o = myOffers(data)[offerId]
	if not o then
		return
	end
	local reached, fate = fateOf(offerId)
	if not reached then
		return
	end
	local state = type(fate) == "table" and fate.S or nil
	local accepted = state == "Accepted"
	if state == nil or state == "Accepting" then
		-- not answered (or the seller fell over mid-answer): the listing's claim says the rest
		local ok, record = listingClaim(o.L)
		if not ok then
			return
		end
		if type(record) == "table" and record.O == offerId then
			accepted = true
			setFate(offerId, "Accepted", function(old)
				return old == nil or (type(old) == "table" and old.S == "Accepting")
			end)
		else
			local over = record ~= nil
				or os.time() > (o.E or 0) + MarketConstants.OFFER_GRACE
				or (state == "Accepting" and os.time() - (fate.T or 0) > ACCEPTING_STALE)
			if not over then
				return
			end
			local done, now = setFate(offerId, "Returned", function(old)
				return old == nil or (type(old) == "table" and old.S == "Accepting")
			end)
			if not done then
				return
			end
			state = type(now) == "table" and now.S or "Returned"
			accepted = state == "Accepted"
			if state == "Accepting" then
				return
			end
		end
	end
	if not player.Parent then
		return
	end
	PlayerData.Batch(player, function()
		data.Inventory.Offers.Remove(offerId)
		if accepted then
			M.AddCopy(data, o.C, o.R)
			M.Log(data, "Traded", { C = o.C, B = o.S })
		else
			giveBack(data, o)
		end
	end)
	if accepted then
		local card = Albums.Card(o.C) :: any
		Analytics.Economy(player, "Sink", "Coins", o.M or 0, M.Coins(data), AnalyticsEvents.Transactions.MarketBuy, "Offer")
		if (o.R or 0) > 0 then
			task.spawn(SerialService.Transfer, o.C, o.R, player)
		end
		if card and card.Rarity.Key == "oneofone" then
			task.spawn(SerialService.SetOwner, o.C, player)
		end
	end
	dropFromMap(o.L, offerId)
	reply(player, "OfferDone", true, nil, { Offer = offerId, Card = o.C, Serial = if (o.R or 0) > 0 then o.R else nil, Accepted = accepted, Why = if accepted then nil else WHY[state or "Returned"] or WHY.Returned })
end

local function resolveAll(player: Player, data)
	for offerId in myOffers(data) do
		if not player.Parent then
			return
		end
		pcall(resolve, player, data, offerId)
	end
end

local function send(player: Player, data, packet)
	local listingId, cards, coinsIn = packet.Id, packet.Cards, tonumber(packet.Coins) or 0
	local l = type(listingId) == "string" and M.Listing(listingId)
	if not l or not M.Live(l) or (l.E or 0) < os.time() + 60 then
		return reply(player, "Offer", false, "That card isn't on the Market any more", { Id = listingId })
	end
	if l.U == player.UserId then
		return reply(player, "Offer", false, "That's your own listing", { Id = listingId })
	end
	if not MarketConstants.TakesOffers(l) then
		return reply(player, "Offer", false, "This one doesn't take offers", { Id = listingId })
	end
	if Levels.FromXP(data.Player.XP.Get() or 0) < MarketConstants.SELL_LEVEL then
		return reply(player, "Offer", false, `You can trade from level {MarketConstants.SELL_LEVEL}`, { Id = listingId })
	end
	if type(cards) ~= "table" then
		cards = {}
	end
	coinsIn = math.floor(coinsIn)
	if coinsIn < 0 or coinsIn > MarketConstants.OFFER_MAX_COINS then
		return reply(player, "Offer", false, "That's not a coin amount", { Id = listingId })
	end
	if #cards > MarketConstants.OFFER_CARDS then
		return reply(player, "Offer", false, `Up to {MarketConstants.OFFER_CARDS} cards an offer`, { Id = listingId })
	end
	if #cards == 0 and coinsIn <= 0 then
		return reply(player, "Offer", false, "Add a card or some coins", { Id = listingId })
	end
	-- (each card counted as many times as it's offered: you need that many copies)
	local need = {}
	for _, cardId in cards do
		if type(cardId) ~= "string" or not MarketConstants.Tradeable(cardId) then
			return reply(player, "Offer", false, "One of those cards can't be traded", { Id = listingId })
		end
		need[cardId] = (need[cardId] or 0) + 1
	end
	for cardId, n in need do
		if (data.Inventory.Cards[cardId].Get() or 0) < n then
			return reply(player, "Offer", false, `You don't have {cardName(cardId)} to offer`, { Id = listingId })
		end
	end
	if M.Coins(data) < coinsIn then
		return reply(player, "Offer", false, "Not enough coins", { Id = listingId })
	end
	local waiting = 0
	for _, o in myOffers(data) do
		waiting += 1
		if o.L == listingId then
			return reply(player, "Offer", false, "You've already got an offer on this one: cancel it to make a new one", { Id = listingId })
		end
	end
	if waiting >= MarketConstants.OFFER_LIVE then
		return reply(player, "Offer", false, `You can have {MarketConstants.OFFER_LIVE} offers waiting at once`, { Id = listingId })
	end
	local already, read = offersOn(listingId)
	if not read then
		return reply(player, "Offer", false, "The Market's busy, try again in a moment", { Id = listingId })
	end
	if #already >= MarketConstants.OFFER_IN then
		return reply(player, "Offer", false, "This card has all the offers it can take", { Id = listingId })
	end

	-- hold it all
	local offerId = HttpService:GenerateGUID(false)
	local held = {}
	local o
	PlayerData.Batch(player, function()
		for _, cardId in cards do
			table.insert(held, { cardId, M.TakeCopy(data, cardId) })
		end
		if coinsIn > 0 then
			Currencies.Data(data, "Coins").Increment(-coinsIn)
		end
		o = { L = listingId, C = l.C, R = l.R or 0, U = l.U, S = l.N, G = held, M = coinsIn, A = os.time(), E = l.E }
		data.Inventory.Offers[offerId].Set(HttpService:JSONEncode(o))
	end)
	local m = offerMap()
	local ttl = math.max(60, (l.E or 0) - os.time() + MarketConstants.OFFER_GRACE)
	local ok, err = false, "no map"
	if m then
		-- (no sort key: the map sorts by key, so one listing's offers are a range)
		ok, err = pcall(m.SetAsync, m, key(listingId, offerId), { U = player.UserId, N = player.Name, G = held, M = coinsIn, A = o.A }, ttl)
	end
	if not ok then
		warn(`[OfferService] couldn't send an offer on {listingId}: {err}`)
		PlayerData.Batch(player, function()
			data.Inventory.Offers.Remove(offerId)
			giveBack(data, o)
		end)
		return reply(player, "Offer", false, "The Market's busy, try again in a moment", { Id = listingId })
	end
	reply(player, "Offer", true, nil, { Id = listingId, Offer = offerId })
	-- the seller hears (here, or wherever they are)
	local seller = Players:GetPlayerByUserId(l.U)
	if seller then
		reply(seller, "OfferIn", true, nil, { Id = listingId, Card = l.C, Count = #already + 1 })
	else
		task.spawn(tell, l.U, { OfferIn = { Id = listingId, C = l.C, N = #already + 1 } })
	end
end

local function cancelOffer(player: Player, data, offerId: any)
	local o = type(offerId) == "string" and myOffers(data)[offerId]
	if not o then
		return reply(player, "OfferCancel", false, "That offer's gone", { Offer = offerId })
	end
	local reached, now = setFate(offerId, "Cancelled", function(old)
		return old == nil
	end)
	if not reached then
		return reply(player, "OfferCancel", false, "The Market's busy, try again in a moment", { Offer = offerId })
	end
	if type(now) == "table" and now.S ~= "Cancelled" then
		-- (the seller got there first)
		resolve(player, data, offerId)
		return reply(player, "OfferCancel", false, "The seller just answered it", { Offer = offerId })
	end
	PlayerData.Batch(player, function()
		data.Inventory.Offers.Remove(offerId)
		giveBack(data, o)
	end)
	task.spawn(dropFromMap, o.L, offerId)
	reply(player, "OfferCancel", true, nil, { Offer = offerId })
end

-- [[ The seller's side ]]

-- the claim says an offer won your listing: its cards and coins come in (MarketService.OnTraded)
local function traded(player: Player, data, listingId: string, record)
	local l = M.Mine(data)[listingId]
	if not l or l.S ~= "On" then
		return
	end
	local pay = MarketConstants.Payout(tonumber(record.M) or 0)
	local got = {}
	PlayerData.Batch(player, function()
		data.Inventory.Listings.Remove(listingId)
		for _, g in if type(record.G) == "table" then record.G else {} do
			if type(g) == "table" and type(g[1]) == "string" then
				M.AddCopy(data, g[1], tonumber(g[2]))
				table.insert(got, g)
			end
		end
		if pay > 0 then
			Currencies.Data(data, "Coins").Increment(pay)
			data.Inventory.MarketEarned.Increment(pay)
		end
		M.Log(data, "Traded", { C = l.C, B = if type(record.N) == "string" then string.sub(record.N, 1, 20) else nil, P = pay })
		data.Inventory.MarketSold.Increment(1)
	end)
	if pay > 0 then
		Analytics.Economy(player, "Source", "Coins", pay, M.Coins(data), AnalyticsEvents.Transactions.MarketSale, "Offer")
	end
	for _, g in got do
		local serial = tonumber(g[2]) or 0
		if serial > 0 then
			task.spawn(SerialService.Transfer, g[1], serial, player)
		end
		local card = Albums.Card(g[1])
		if card and card.Rarity.Key == "oneofone" then
			task.spawn(SerialService.SetOwner, g[1], player)
		end
	end
end

local function answer(player: Player, data, listingId: any, offerId: any, accept: boolean)
	local l = type(listingId) == "string" and M.Mine(data)[listingId]
	if not l or l.S ~= "On" or type(offerId) ~= "string" then
		return reply(player, "OfferAnswer", false, "That listing's gone", { Offer = offerId })
	end
	local list = offersOn(listingId)
	local o
	for _, x in list do
		if x.Id == offerId then
			o = x
		end
	end
	if not o then
		return reply(player, "OfferAnswer", false, "That offer's gone", { Offer = offerId })
	end
	if not accept then
		local reached, now = setFate(offerId, "Declined", function(old)
			return old == nil
		end)
		if not reached then
			return reply(player, "OfferAnswer", false, "The Market's busy, try again in a moment", { Offer = offerId })
		end
		task.spawn(dropFromMap, listingId, offerId)
		if type(now) == "table" and now.S == "Declined" then
			task.spawn(tell, o.U, { Offer = { Id = offerId } })
		end
		return reply(player, "OfferAnswer", true, nil, { Offer = offerId, Accept = false, Id = listingId })
	end
	if (l.E or 0) <= os.time() then
		return reply(player, "OfferAnswer", false, "That listing's ended", { Offer = offerId })
	end
	-- 1 · hold the offer (so its sender can't take it back meanwhile)
	local reached, now = setFate(offerId, "Accepting", function(old)
		return old == nil
	end)
	if not reached then
		return reply(player, "OfferAnswer", false, "The Market's busy, try again in a moment", { Offer = offerId })
	end
	if type(now) ~= "table" or now.S ~= "Accepting" then
		task.spawn(dropFromMap, listingId, offerId)
		return reply(player, "OfferAnswer", false, "They just took that offer back", { Offer = offerId })
	end
	-- 2 · the listing goes to it, unless someone bought it first
	local record = { O = offerId, U = o.U, N = o.N, T = os.time(), G = o.G, M = o.M }
	local claimed, won, existing = M.Claim(listingId, record)
	if not won then
		setFate(offerId, "Returned", function(old)
			return type(old) == "table" and old.S == "Accepting"
		end)
		task.spawn(tell, o.U, { Offer = { Id = offerId } })
		if claimed and type(existing) == "table" and existing.B then
			-- (it sold a moment ago: MarketService's message marks it)
			return reply(player, "OfferAnswer", false, "It just sold!", { Offer = offerId })
		end
		return reply(player, "OfferAnswer", false, if claimed then "That listing's gone" else "The Market's busy, try again in a moment", { Offer = offerId })
	end
	setFate(offerId, "Accepted", function(old)
		return type(old) == "table" and old.S == "Accepting"
	end)
	traded(player, data, listingId, record)
	M.Unlist(listingId) -- (tells the other offers: OnClosed)
	task.spawn(tell, o.U, { Offer = { Id = offerId } })
	reply(player, "OfferAnswer", true, nil, { Offer = offerId, Accept = true, Id = listingId, Card = l.C })
end

-- the offers on one of your listings (Id), and how many each open listing has
local function offers(player: Player, data, listingId: any)
	if reading[player] then
		return
	end
	reading[player] = true
	local counts, listOut = {}, nil
	pcall(function()
		for id, l in M.Mine(data) do
			if l.S ~= "On" or not MarketConstants.TakesOffers(l) then
				continue
			end
			local list = offersOn(id)
			counts[id] = #list
			if id == listingId then
				listOut = {}
				for _, o in list do
					local w = o.M or 0
					for _, g in o.G or {} do
						if type(g) == "table" and type(g[1]) == "string" then
							w += worth(g[1])
						end
					end
					table.insert(listOut, { Id = o.Id, N = o.N, G = o.G, M = o.M, A = o.A, Worth = w })
				end
				table.sort(listOut, function(a, b)
					return a.Worth > b.Worth
				end)
			end
		end
	end)
	reading[player] = nil
	reply(player, "Offers", true, nil, { Id = listingId, List = listOut, Counts = counts })
end

local function worthOf(player: Player, cards: any)
	if type(cards) ~= "table" then
		return
	end
	local out = {}
	for i, cardId in cards do
		if i > 40 then
			break
		end
		if type(cardId) == "string" and Albums.Card(cardId) then
			out[cardId] = worth(cardId)
		end
	end
	reply(player, "Worth", true, nil, { Values = out })
end

-- a listing came off: its offers' senders settle (here, or wherever they are)
local function closed(listingId: string)
	local list = offersOn(listingId)
	for _, o in list do
		local here = Players:GetPlayerByUserId(o.U)
		local data = here and PlayerData.Get(here)
		if here and data then
			task.spawn(resolve, here, data, o.Id)
		else
			task.spawn(tell, o.U, { Offer = { Id = o.Id } })
		end
		-- (its senders settle from the claims, not the map: the entry can go now)
		task.spawn(dropFromMap, listingId, o.Id)
	end
end

-- [[ Lifecycle ]]

function OfferService.Start()
	MarketService.OnTraded = traded
	MarketService.OnClosed = closed

	PlayerData.OnMessage:Connect(function(player: Player, message)
		if type(message) ~= "table" then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return
		end
		if type(message.Offer) == "table" and type(message.Offer.Id) == "string" then
			resolve(player, data, message.Offer.Id)
		elseif type(message.OfferIn) == "table" and type(message.OfferIn.Id) == "string" then
			local l = M.Mine(data)[message.OfferIn.Id]
			if l and l.S == "On" then
				reply(player, "OfferIn", true, nil, { Id = message.OfferIn.Id, Card = l.C, Count = message.OfferIn.N })
			end
		end
	end)

	local function joined(player: Player)
		local ok, data = pcall(PlayerData.WaitForData, player)
		task.wait(JOIN_DELAY) -- (so the client is listening for "OfferDone")
		if ok and data and player.Parent then
			resolveAll(player, data)
		end
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(joined, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		reading[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(OFFER_POLL)
			for _, player in Players:GetPlayers() do
				local data = PlayerData.Get(player)
				if data and next(data.Inventory.Offers.Get() or {}) ~= nil and not M.Busy[player] then
					M.Busy[player] = true
					pcall(resolveAll, player, data)
					M.Busy[player] = nil
				end
			end
		end
	end)

	MarketRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		local action = packet.Action
		if action ~= "Offer" and action ~= "OfferCancel" and action ~= "Offers" and action ~= "OfferAnswer" and action ~= "Worth" then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return
		end
		local guarded = action == "Offer" or action == "OfferCancel" or action == "OfferAnswer"
		if guarded then
			if M.Busy[player] then
				return
			end
			M.Busy[player] = true
		end
		local ok, err = pcall(function()
			if action == "Offer" then
				send(player, data, packet)
			elseif action == "OfferCancel" then
				cancelOffer(player, data, packet.Offer)
			elseif action == "Offers" then
				offers(player, data, packet.Id)
			elseif action == "OfferAnswer" then
				answer(player, data, packet.Id, packet.Offer, packet.Accept == true)
			else
				worthOf(player, packet.Cards)
			end
		end)
		if guarded then
			M.Busy[player] = nil
		end
		if not ok then
			warn(`[OfferService] {action} failed for {player.Name}: {err}`)
			reply(player, action, false, "Something went wrong, try again")
		end
	end)
end

return OfferService
