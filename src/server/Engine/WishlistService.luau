--| WishlistService
-- The Wishlist (design board "113 · Wishlist"): players mark the cards they want, hear the moment
-- one is listed on the Market in any server, and owners see how many players want a card.
--   • Inventory.Wishlist: card id → when it was added, MarketConstants.WISH_MAX at most.
--   • Every server already reads the whole Market every REFRESH seconds (Engine/MarketService);
--     listings new to this server (MarketService.OnNew) are checked against its players'
--     wishlists, so a listing made in any server reaches everyone who wants it within ~20 s.
--   • While you were away: on joining, the live listings of wishlisted cards put up since you
--     last looked at the Market (Inventory.MarketSeen) go on the player as "AwayWish" (a count;
--     MarketAwayController shows the row).
--   • How many players want a card: WISH_STORE, a DataStore key an album (album id → { [card id]
--     = count }), changed on Wish / Unwish and read through a cache (WISH_TTL). Counts only.
-- MarketRemote, client → server:
--   { Action = "Wish", Card, On }                 add / take off the wishlist
--   { Action = "WishInfo", Cards = { card id } }  each card's live copies: Count, Lowest, Id (cheapest)
--   { Action = "Wanted", Cards = { card id } }    how many players want each card
-- MarketRemote, server → client: { Message = "Wish", Ok, Text?, Card, On }
--   { Message = "WishInfo", Info = { [card id] = { Count, Lowest?, Id? } } }
--   { Message = "Wanted", Counts = { [card id] = n } }
--   { Message = "WishListed", Id, Card, Serial?, Price } (a card you want was just listed)

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local Analytics = require(script.Parent.Analytics)
local MarketService = require(script.Parent.MarketService)

local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")

local WishlistService = {}

local counts: { [string]: { Map: { [string]: number }, At: number } } = {} -- album id → its counts
local busy: { [Player]: { [string]: boolean } } = {} -- one of each action at a time

local function reply(player: Player, message: string, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = message, Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	MarketRemote:Fire(player, packet)
end

local function store(): DataStore?
	local ok, s = pcall(DataStoreService.GetDataStore, DataStoreService, MarketConstants.WISH_STORE)
	return if ok then s else nil
end

local function albumOf(cardId: string): string?
	local card = Albums.Card(cardId)
	return card and card.Album.Id
end

-- an album's counts, from the cache or the store
local function albumCounts(albumId: string): { [string]: number }
	local cached = counts[albumId]
	if cached and os.clock() - cached.At < MarketConstants.WISH_TTL then
		return cached.Map
	end
	local s = store()
	local map = {}
	if s then
		local ok, v = pcall(s.GetAsync, s, albumId)
		if ok and type(v) == "table" then
			map = v
		elseif not ok and cached then
			return cached.Map
		end
	end
	counts[albumId] = { Map = map, At = os.clock() }
	return map
end

local function bump(cardId: string, by: number)
	local albumId = albumOf(cardId)
	local s = store()
	if not albumId or not s then
		return
	end
	local ok, map = pcall(s.UpdateAsync, s, albumId, function(old)
		local m = if type(old) == "table" then old else {}
		local n = math.max(0, (tonumber(m[cardId]) or 0) + by)
		m[cardId] = if n > 0 then n else nil
		return m
	end)
	if ok and type(map) == "table" then
		counts[albumId] = { Map = map, At = os.clock() }
	end
end

function WishlistService.Wanted(cardId: string): number
	local albumId = albumOf(cardId)
	return albumId and (tonumber(albumCounts(albumId)[cardId]) or 0) or 0
end

local function wish(player: Player, data, cardId: any, on: any)
	if type(cardId) ~= "string" or not MarketConstants.Tradeable(cardId) then
		return reply(player, "Wish", false, "That card can't be wishlisted", { Card = cardId })
	end
	local list = data.Inventory.Wishlist.Get() or {}
	local has = list[cardId] ~= nil
	if on == true then
		if has then
			return reply(player, "Wish", true, nil, { Card = cardId, On = true })
		end
		local n = 0
		for _ in list do
			n += 1
		end
		if n >= MarketConstants.WISH_MAX then
			return reply(player, "Wish", false, `Your wishlist is full ({MarketConstants.WISH_MAX}): take one off first`, { Card = cardId })
		end
		PlayerData.Batch(player, function()
			data.Inventory.Wishlist[cardId].Set(os.time())
		end)
		task.spawn(bump, cardId, 1)
		Analytics.Event(player, "Wishlisted", 1, cardId)
		reply(player, "Wish", true, nil, { Card = cardId, On = true })
	else
		if has then
			PlayerData.Batch(player, function()
				data.Inventory.Wishlist.Remove(cardId)
			end)
			task.spawn(bump, cardId, -1)
		end
		reply(player, "Wish", true, nil, { Card = cardId, On = false })
	end
end

-- each card's live copies on the Market (not the player's own): Count, Lowest, Id of the cheapest
local function info(player: Player, cards: any)
	if type(cards) ~= "table" then
		return
	end
	local want = {}
	for i, id in cards do
		if i > 60 then
			break
		end
		if type(id) == "string" then
			want[id] = { Count = 0 }
		end
	end
	for _, l in MarketService.Live() do
		local e = want[l.C]
		if e and l.U ~= player.UserId then
			e.Count += 1
			if not e.Lowest or l.P < e.Lowest then
				e.Lowest, e.Id = l.P, l.Id
			end
		end
	end
	reply(player, "WishInfo", true, nil, { Info = want })
end

local function wanted(player: Player, cards: any)
	if type(cards) ~= "table" then
		return
	end
	-- read the albums not in the cache side by side (a seller's cards span dozens of albums)
	local albums = {}
	for i, id in cards do
		local albumId = i <= 400 and type(id) == "string" and albumOf(id)
		if albumId and not albums[albumId] then
			albums[albumId] = true
		end
	end
	local waiting = 0
	for albumId in albums do
		waiting += 1
		task.spawn(function()
			pcall(albumCounts, albumId)
			waiting -= 1
		end)
	end
	local started = os.clock()
	while waiting > 0 and os.clock() - started < 10 do
		task.wait()
	end
	local out = {}
	for i, id in cards do
		if i > 400 then
			break
		end
		if type(id) == "string" then
			local n = WishlistService.Wanted(id)
			if n > 0 then
				out[id] = n
			end
		end
	end
	reply(player, "Wanted", true, nil, { Counts = out })
end

-- new listings (this server's first sight of them): tell the players here who want them
local function onNew(list: { any })
	for _, player in Players:GetPlayers() do
		local data = PlayerData.Get(player)
		local wl = data and data.Inventory.Wishlist.Get()
		if not wl or next(wl) == nil then
			continue
		end
		for _, l in list do
			if wl[l.C] and l.U ~= player.UserId and (l.E or 0) > os.time() then
				reply(player, "WishListed", true, nil, { Id = l.Id, Card = l.C, Serial = if (l.R or 0) > 0 then l.R else nil, Price = l.P })
			end
		end
	end
end

-- on joining: wishlisted cards listed since you last looked at the Market
local function away(player: Player)
	local ok, data = pcall(PlayerData.WaitForData, player)
	if not ok or not data or not player.Parent then
		return
	end
	local wl = data.Inventory.Wishlist.Get() or {}
	if next(wl) == nil then
		return
	end
	local waited = 0
	while not MarketService.Loaded() and waited < MarketConstants.REFRESH + 5 do -- (the Market's first read)
		waited += task.wait(1)
	end
	local seen = data.Inventory.MarketSeen.Get() or 0
	local cards = {}
	for _, l in MarketService.Live() do
		if wl[l.C] and l.U ~= player.UserId and (l.A or 0) > seen then
			cards[l.C] = true
		end
	end
	local n = 0
	for _ in cards do
		n += 1
	end
	if n > 0 and player.Parent then
		player:SetAttribute("AwayWish", n)
	end
end

function WishlistService.Start()
	MarketService.OnNew = onNew
	Players.PlayerAdded:Connect(function(player)
		task.spawn(away, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(away, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	MarketRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		local action = packet.Action
		if action ~= "Wish" and action ~= "WishInfo" and action ~= "Wanted" then
			return
		end
		local data = PlayerData.Get(player)
		local mine = busy[player] or {}
		busy[player] = mine
		if not data or mine[action] then
			return
		end
		mine[action] = true
		local ok, err = pcall(function()
			if action == "Wish" then
				wish(player, data, packet.Card, packet.On)
			elseif action == "WishInfo" then
				info(player, packet.Cards)
			else
				wanted(player, packet.Cards)
			end
		end)
		mine[action] = nil
		if not ok then
			warn(`[WishlistService] {action} failed for {player.Name}: {err}`)
			reply(player, action, false, "Something went wrong, try again")
		end
	end)
end

return WishlistService
