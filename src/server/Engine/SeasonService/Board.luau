--| Board
-- The season's ranked boards, one OrderedDataStore each per season ("Season<Kind>_<season id>"),
-- the top SeasonConstants.BOARD_SIZE read back every BOARD_REFRESH seconds. Kinds (KINDS):
--   "SP"       – Ranked Duel: Season Points
--   "EncoreSP" – Ranked Encore: Encore SP (Ranked Encore races)
-- Shown on Events › Ranked Season 1's Leaderboard tab and the plaza board's Ranked S1 tab
-- (design boards 140e–g); the whole top BOARD_SIZE goes out, so both scroll to #100.
--   Board.Mark(player, kind, value) -- SeasonService after it changes; written in batches (BOARD_FLUSH)
--   Board.Flush(player)             -- write this player's pending values now (they're leaving)
--   Board.Packet(player, kind)      -- { Kind, Season, Entries (the top BOARD_SIZE), Rank?, Cutoff?, Size }
--   Board.Top(kind)                 -- this season's last read, best first: { { UserId, Value } }
--   Board.Final(kind, seasonId)     -- an ended season's board, best first (read once a server; yields)
--   Board.Start()                   -- the flush + refresh loops
-- Every DataStore call is pcall'd: in Studio without API access the board just stays empty.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local UserService = game:GetService("UserService")
local Players = game:GetService("Players")

local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)

local Board = {}

local KINDS = { "SP", "EncoreSP" }
Board.KINDS = KINDS

-- per kind: userId → { value, its season } waiting to be written / the last read (best first) and its season
local pending: { [string]: { [number]: { Value: number, Season: string } } } = {}
local top: { [string]: { { UserId: number, Value: number } } } = {}
local topSeason: { [string]: string } = {}
for _, kind in KINDS do
	pending[kind], top[kind], topSeason[kind] = {}, {}, ""
end
local names: { [number]: string } = {} -- userId → display name (cached for the server's life)

local function store(kind: string, seasonId: string?)
	local id = seasonId or SeasonConstants.Current().Id
	local ok, ds = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, `Season{kind}_{id}`)
	return if ok then ds else nil, id
end

-- (a value marked in one season is written to that season's board, even after the flip)
local function write(kind: string, userId: number, value: number, seasonId: string)
	local ds = store(kind, seasonId)
	if ds then
		local ok, err = pcall(ds.SetAsync, ds, tostring(userId), math.floor(value))
		if not ok then
			warn("[SeasonBoard] write failed:", kind, err)
		end
	end
end

function Board.Mark(player: Player, kind: string, value: number)
	if pending[kind] then
		pending[kind][player.UserId] = { Value = value, Season = SeasonConstants.Current().Id }
	end
end

function Board.Flush(player: Player)
	for _, kind in KINDS do
		local mark = pending[kind][player.UserId]
		if mark then
			pending[kind][player.UserId] = nil
			write(kind, player.UserId, mark.Value, mark.Season)
		end
	end
end

local function flushAll()
	for _, kind in KINDS do
		local batch = pending[kind]
		pending[kind] = {}
		for userId, mark in batch do
			write(kind, userId, mark.Value, mark.Season)
		end
	end
end

-- display names for the ids we don't know yet (one web call for the lot)
local function resolveNames(ids: { number })
	local missing = {}
	for _, id in ids do
		if not names[id] then
			local online = Players:GetPlayerByUserId(id)
			if online then
				names[id] = online.DisplayName
			else
				table.insert(missing, id)
			end
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, missing)
	if ok and infos then
		for _, info in infos do
			names[info.Id] = info.DisplayName
		end
	end
end

local function refresh(kind: string)
	local ds, id = store(kind)
	if not ds then
		return
	end
	local ok, pages = pcall(ds.GetSortedAsync, ds, false, SeasonConstants.BOARD_SIZE, 1)
	if not ok or not pages then
		return
	end
	local list = {}
	for _, entry in pages:GetCurrentPage() do
		local userId = tonumber(entry.key)
		if userId then
			table.insert(list, { UserId = userId, Value = entry.value })
		end
	end
	top[kind], topSeason[kind] = list, id
	local ids = {}
	for _, row in list do
		table.insert(ids, row.UserId)
	end
	resolveNames(ids)
end

function Board.Packet(player: Player, kind: string)
	if not top[kind] then
		kind = "SP"
	end
	local id = SeasonConstants.Current().Id
	local list = top[kind]
	local entries = {}
	local rank: number? = nil
	if topSeason[kind] == id then
		for i, row in list do
			if row.UserId == player.UserId then
				rank = i
			end
			table.insert(entries, { Rank = i, UserId = row.UserId, Name = names[row.UserId] or "Player", Value = row.Value })
		end
	end
	local full = #list >= SeasonConstants.BOARD_SIZE
	return {
		Kind = kind,
		Season = id,
		Entries = entries,
		Rank = rank, -- nil = not in the top BOARD_SIZE (yet)
		Cutoff = if full then list[#list].Value else nil, -- what it takes to get onto the board
		Size = SeasonConstants.BOARD_SIZE,
	}
end

function Board.Top(kind: string)
	return if topSeason[kind] == SeasonConstants.Current().Id then top[kind] else {}
end

local finals: { [string]: { { UserId: number, Value: number } } } = {}
local reading: { [string]: boolean } = {}
function Board.Final(kind: string, seasonId: string): { { UserId: number, Value: number } }?
	local key = `{kind}_{seasonId}`
	while reading[key] do
		task.wait(0.5)
	end
	if finals[key] then
		return finals[key]
	end
	reading[key] = true
	local ds = store(kind, seasonId)
	local ok, pages = false, nil
	if ds then
		ok, pages = pcall(ds.GetSortedAsync, ds, false, SeasonConstants.BOARD_SIZE, 1)
	end
	local list = nil
	if ok and pages then
		list = {}
		for _, entry in pages:GetCurrentPage() do
			local userId = tonumber(entry.key)
			if userId then
				table.insert(list, { UserId = userId, Value = entry.value })
			end
		end
		finals[key] = list
	end
	reading[key] = nil
	return list -- nil: couldn't read it (tried again next time)
end

function Board.Start()
	task.spawn(function()
		while true do
			task.wait(SeasonConstants.BOARD_FLUSH)
			flushAll()
		end
	end)
	task.spawn(function()
		while true do
			for _, kind in KINDS do
				refresh(kind)
			end
			task.wait(SeasonConstants.BOARD_REFRESH)
		end
	end)
	game:BindToClose(flushAll)
end

return Board
