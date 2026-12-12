--| GlobalQueue
-- Global matchmaking (design boards "134a–c"): duel and race searches that reach every server.
-- DuelService (Duel / RankedDuel) and RaceService (Race / RankedRace) keep their own local
-- searches; a searcher with the GLOBAL MATCHMAKING switch on (Settings.GlobalMatch), or one
-- still unmatched after DuelConstants.GLOBAL.AFTER seconds, also gets a ticket here.
--   • Tickets live in a MemoryStore sorted map per kind ("GQ_<Kind>", key = UserId, sorted by
--     SP for ranked kinds, else by when the search started). Each server renews its own players'
--     tickets every GLOBAL.EVERY seconds; a ticket nobody renews drops out after TICKET_TTL.
--   • Matching: each server looks at the queue for its own ticket-holders and builds a group
--     around each (the kind's Rules: Size, Min, FillAfter, Window, Widen). Only the server
--     holding the group's oldest ticket goes ahead, so two servers rarely race for the same
--     players. It claims every ticket (UpdateAsync: only an unclaimed ticket can be claimed;
--     a failed claim rolls the others back), reserves a private server and writes the match
--     ("GQMatch", key = match id: access code, kind, players).
--   • Every server sees its players' tickets claimed on the next renewal: the search here stops
--     (Bind's OnClaimed), the pill says "moving you there" for MOVE_IN seconds (STAY cancels),
--     then the player is teleported with { GQ = match id } as teleport data.
--   • The private server (a reserved one: PrivateServerOwnerId 0) checks each arrival against
--     the match, and once everyone's in (or ARRIVE_WAIT passed with at least 2) starts the
--     game (Bind's OnStart). Anyone left alone is sent back. Players in a match server get the
--     "MatchServer" attribute: the HUD pill offers BACK TO THE STREET (a public server).
-- Before a local match, DuelService / RaceService call Withdraw: it takes the ticket back only
-- if no other server has claimed it, so nobody ends up in two games.
--
-- GlobalRemote, server → client:
--   { Message = "Widened", Kind }                 (the search now covers every server)
--   { Message = "Found", Kind, Names, In }        (matched elsewhere: moving in In seconds)
--   { Message = "Stayed" } | { Message = "Failed" } (STAY pressed / the teleport didn't go)
--   { Message = "Arrived", Kind, Names, Waiting }  (in the private server; Waiting = still to come)
--   { Message = "Lonely" }                          (nobody else made it: back to the street)
--   { Message = "Street" }                          (being sent back to the street)
-- client → server: { Action = "Stay" } (during "Found") | { Action = "Street" } (in a match server)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MemoryStoreService = game:GetService("MemoryStoreService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Analytics = require(script.Parent.Analytics)

local GLOBAL = DuelConstants.GLOBAL
local GlobalRemote = Bridgenet.ReferenceBridge("GlobalRemote")

export type Rules = {
	Size: number, -- players in a full game
	Min: number, -- fewest that may start once the oldest has waited FillAfter
	FillAfter: number,
	Ranked: boolean,
	Window: number?, -- ranked: SP apart at most (+ Widen a second of waiting)
	Widen: number?,
}
export type Binding = {
	Rules: Rules,
	OnClaimed: (player: Player) -> (), -- matched elsewhere: stop the search here (silently)
	OnStart: (players: { Player }, ranked: boolean) -> (), -- in the match server: start the game
}

type Ticket = { Kind: string, SP: number, At: number, Widened: boolean }

local GlobalQueue = {}

local bindings: { [string]: Binding } = {}
local tickets: { [Player]: Ticket } = {}
local moving: { [Player]: { Stay: boolean } } = {}
local maps: { [string]: MemoryStoreSortedMap } = {}
local matches = MemoryStoreService:GetHashMap("GQMatch")

-- a reserved server made for a match (not a VIP server, not a public one)
local IS_MATCH_SERVER = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0

local function mapOf(kind: string): MemoryStoreSortedMap
	local m = maps[kind]
	if not m then
		m = MemoryStoreService:GetSortedMap("GQ_" .. kind)
		maps[kind] = m
	end
	return m
end

local function sortKey(kind: string, t: { SP: number, At: number }): number
	return if bindings[kind] and bindings[kind].Rules.Ranked then t.SP else t.At
end

-- Is the GLOBAL MATCHMAKING switch on?
function GlobalQueue.SwitchOn(player: Player): boolean
	local ok, data = pcall(PlayerData.Get, player)
	return ok and data ~= nil and data.Settings.GlobalMatch.Get() == true
end

-- the search waits this long before going global (0 with the switch on)
function GlobalQueue.After(player: Player): number
	return if GlobalQueue.SwitchOn(player) then 0 else GLOBAL.AFTER
end

function GlobalQueue.Bind(kind: string, binding: Binding)
	bindings[kind] = binding
end

function GlobalQueue.Has(player: Player): boolean
	return tickets[player] ~= nil
end

-- [[ Tickets ]]

local function value(player: Player, t: Ticket)
	return { U = player.UserId, N = player.DisplayName, SP = t.SP, At = t.At, J = game.JobId }
end

-- the search covers every server from now on. sp: the rank's SP (ranked kinds); startedAt: when the
-- search began (os.time(), the queue's "waited")
function GlobalQueue.Join(player: Player, kind: string, sp: number, startedAt: number?)
	if tickets[player] or moving[player] or not bindings[kind] or RunService:IsStudio() and not workspace:GetAttribute("GlobalInStudio") then
		-- (Studio: off unless the workspace says so; teleports can't run there anyway)
		return
	end
	local t = { Kind = kind, SP = sp, At = startedAt or os.time(), Widened = true }
	tickets[player] = t
	GlobalRemote:Fire(player, { Message = "Widened", Kind = kind })
	Analytics.Event(player, "GlobalSearch", 1, kind)
	task.spawn(function()
		pcall(function()
			mapOf(kind):SetAsync(tostring(player.UserId), value(player, t), GLOBAL.TICKET_TTL, sortKey(kind, t))
		end)
	end)
end

-- the search ended here (cancelled, gave up, matched with a ghost…): the ticket goes
function GlobalQueue.Leave(player: Player)
	local t = tickets[player]
	if not t then
		return
	end
	tickets[player] = nil
	-- (claimed meanwhile by a match elsewhere: that match goes on without them, ARRIVE_WAIT)
	task.spawn(pcall, function()
		mapOf(t.Kind):RemoveAsync(tostring(player.UserId))
	end)
end

-- about to be matched here: true if the player may go (no ticket, or it was taken back before
-- any other server claimed it). Yields.
function GlobalQueue.Withdraw(player: Player): boolean
	local t = tickets[player]
	if not t then
		return not moving[player]
	end
	local key = tostring(player.UserId)
	local free = false
	local ok = pcall(function()
		mapOf(t.Kind):UpdateAsync(key, function(v, sk)
			if v == nil then
				free = true -- (dropped out of the store: nobody can claim it)
				return nil
			end
			if v.Claim ~= nil then
				free = false
				return nil
			end
			free = true
			v.Claim = "local"
			return v, sk
		end, GLOBAL.TICKET_TTL)
	end)
	if not ok or not free then
		return false -- claimed by a match elsewhere (or the store's down: don't risk it)
	end
	tickets[player] = nil
	task.spawn(pcall, function()
		mapOf(t.Kind):RemoveAsync(key)
	end)
	return true
end

-- [[ Matching (on the server of the group's oldest ticket) ]]

local function inWindow(rules: Rules, a, b, now: number): boolean
	if not rules.Ranked then
		return true
	end
	local waited = now - math.min(a.At, b.At)
	return math.abs((a.SP or 0) - (b.SP or 0)) <= (rules.Window or 150) + (rules.Widen or 10) * waited
end

local function claimAll(kind: string, group: { any }, id: string): boolean
	local map = mapOf(kind)
	local claimed = {}
	for _, v in group do
		local ok, got = pcall(function()
			return map:UpdateAsync(tostring(v.U), function(cur, sk)
				if cur == nil or cur.Claim ~= nil then
					return nil
				end
				cur.Claim = id
				cur.ClaimAt = os.time()
				return cur, sk
			end, GLOBAL.TICKET_TTL)
		end)
		if not ok or got == nil or got.Claim ~= id then
			-- roll back the ones taken
			for _, u in claimed do
				pcall(function()
					map:UpdateAsync(tostring(u), function(cur, sk)
						if cur and cur.Claim == id then
							cur.Claim = nil
							cur.ClaimAt = nil
							return cur, sk
						end
						return nil
					end, GLOBAL.TICKET_TTL)
				end)
			end
			return false
		end
		table.insert(claimed, v.U)
	end
	return true
end

local function tryMatch(kind: string, mine: { [number]: Player })
	local binding = bindings[kind]
	local rules = binding.Rules
	local ok, items = pcall(function()
		return mapOf(kind):GetRangeAsync(Enum.SortDirection.Ascending, 200)
	end)
	if not ok or not items then
		return
	end
	local now = os.time()
	local open = {}
	for _, item in items do
		local v = item.value
		if type(v) == "table" and v.Claim == nil and v.U then
			table.insert(open, v)
		end
	end
	local used = {}
	for _, v in open do
		local player = mine[v.U]
		if not player or used[v.U] or not tickets[player] then
			continue
		end
		local group = { v }
		local oldest = v
		for _, w in open do
			if #group >= rules.Size then
				break
			end
			if w.U ~= v.U and not used[w.U] and inWindow(rules, v, w, now) then
				table.insert(group, w)
				if w.At < oldest.At or (w.At == oldest.At and w.U < oldest.U) then
					oldest = w
				end
			end
		end
		local ready = #group >= rules.Size or (#group >= rules.Min and now - oldest.At >= rules.FillAfter)
		-- (only the oldest ticket's server goes ahead)
		if not ready or oldest.U ~= v.U then
			continue
		end
		-- every player in one server already? their own local search will pair them
		local servers = {}
		for _, w in group do
			servers[w.J or ""] = true
		end
		if next(servers, next(servers)) == nil and servers[game.JobId] then
			continue
		end
		for _, w in group do
			used[w.U] = true
		end
		local id = HttpService:GenerateGUID(false)
		if not claimAll(kind, group, id) then
			continue
		end
		local okR, code = pcall(TeleportService.ReserveServer, TeleportService, game.PlaceId)
		local list = {}
		for _, w in group do
			table.insert(list, { U = w.U, N = w.N })
		end
		if okR and code then
			pcall(function()
				matches:SetAsync(id, { Code = code, Kind = kind, Ranked = rules.Ranked, Players = list }, GLOBAL.MATCH_TTL)
			end)
		end
		-- (no server / no record: the claims go stale and are released after CLAIM_STALE)
	end
end

-- [[ Renewing our tickets: the claims show up here ]]

local function moveTo(player: Player, id: string, match)
	tickets[player] = nil
	moving[player] = { Stay = false }
	local binding = bindings[match.Kind]
	if binding then
		binding.OnClaimed(player)
	end
	local names = {}
	for _, p in match.Players do
		if p.U ~= player.UserId then
			table.insert(names, tostring(p.N))
		end
	end
	GlobalRemote:Fire(player, { Message = "Found", Kind = match.Kind, Names = names, In = GLOBAL.MOVE_IN })
	task.wait(GLOBAL.MOVE_IN)
	local m = moving[player]
	moving[player] = nil
	if not player.Parent then
		return
	end
	if m and m.Stay then
		GlobalRemote:Fire(player, { Message = "Stayed" })
		return
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = match.Code
	options:SetTeleportData({ GQ = id })
	local ok = pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player }, options)
	if not ok then
		GlobalRemote:Fire(player, { Message = "Failed" })
	else
		Analytics.Event(player, "GlobalMoved", 1, match.Kind)
	end
end

local function renew(player: Player, t: Ticket)
	local key = tostring(player.UserId)
	local ok, v = pcall(function()
		return mapOf(t.Kind):UpdateAsync(key, function(cur, sk)
			if cur == nil then
				return value(player, t), sortKey(t.Kind, t) -- (dropped out: back in)
			end
			-- a claim nobody followed up (its server went away): free again
			if cur.Claim ~= nil and cur.Claim ~= "local" and os.time() - (cur.ClaimAt or 0) > GLOBAL.CLAIM_STALE then
				cur.Claim = nil
				cur.ClaimAt = nil
			end
			return cur, sk
		end, GLOBAL.TICKET_TTL)
	end)
	if not ok or not v or v.Claim == nil or v.Claim == "local" then
		return
	end
	local okM, match = pcall(function()
		return matches:GetAsync(v.Claim)
	end)
	if okM and type(match) == "table" and match.Code and tickets[player] == t then
		moveTo(player, v.Claim, match)
	end
end

-- [[ The match server ]]

local expected: { [string]: { Match: any, Arrived: { [number]: Player }, First: number, Started: boolean } } = {}

local function sendToStreet(player: Player)
	GlobalRemote:Fire(player, { Message = "Street" })
	task.wait(1)
	if player.Parent then
		pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player })
	end
end

local function startIfReady(id: string)
	local e = expected[id]
	if not e or e.Started then
		return
	end
	local here = {}
	for u, p in e.Arrived do
		if p.Parent then
			table.insert(here, p)
		else
			e.Arrived[u] = nil
		end
	end
	local all = #here >= #e.Match.Players
	if not all and os.clock() - e.First < GLOBAL.ARRIVE_WAIT then
		return
	end
	e.Started = true
	local binding = bindings[e.Match.Kind]
	if #here < 2 or not binding then
		for _, p in here do
			GlobalRemote:Fire(p, { Message = "Lonely" })
			task.delay(3, sendToStreet, p)
		end
		return
	end
	-- characters in first (a duel places them on the stage)
	for _, p in here do
		if not p.Character then
			p.CharacterAdded:Wait()
		end
	end
	task.wait(1)
	binding.OnStart(here, e.Match.Ranked == true)
end

local function arrived(player: Player)
	local join = player:GetJoinData()
	local data = join and join.TeleportData
	local id = type(data) == "table" and data.GQ
	if join.SourcePlaceId ~= game.PlaceId or type(id) ~= "string" then
		return
	end
	local e = expected[id]
	if not e then
		local ok, match = pcall(function()
			return matches:GetAsync(id)
		end)
		if not ok or type(match) ~= "table" then
			return
		end
		e = expected[id] or { Match = match, Arrived = {}, First = os.clock(), Started = false }
		expected[id] = e
	end
	local listed = false
	for _, p in e.Match.Players do
		if p.U == player.UserId then
			listed = true
		end
	end
	if not listed or e.Started then
		return
	end
	e.Arrived[player.UserId] = player
	local names, waiting = {}, 0
	for _, p in e.Match.Players do
		if p.U ~= player.UserId then
			table.insert(names, tostring(p.N))
		end
		if not e.Arrived[p.U] then
			waiting += 1
		end
	end
	GlobalRemote:Fire(player, { Message = "Arrived", Kind = e.Match.Kind, Names = names, Waiting = waiting })
	startIfReady(id)
end

function GlobalQueue.IsMatchServer(): boolean
	return IS_MATCH_SERVER
end

function GlobalQueue.Start()
	GlobalRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		if packet.Action == "Stay" then
			local m = moving[player]
			if m then
				m.Stay = true
			end
		elseif packet.Action == "Street" and IS_MATCH_SERVER then
			task.spawn(sendToStreet, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		GlobalQueue.Leave(player)
		moving[player] = nil
	end)
	if IS_MATCH_SERVER then
		local function onJoin(player: Player)
			player:SetAttribute("MatchServer", true)
			task.spawn(arrived, player)
		end
		Players.PlayerAdded:Connect(onJoin)
		for _, p in Players:GetPlayers() do
			onJoin(p)
		end
		task.spawn(function()
			while true do
				task.wait(1)
				for id in expected do
					task.spawn(startIfReady, id)
				end
			end
		end)
	end
	-- renew our tickets, then match around them
	task.spawn(function()
		while true do
			task.wait(GLOBAL.EVERY)
			local byKind: { [string]: { [number]: Player } } = {}
			for player, t in tickets do
				byKind[t.Kind] = byKind[t.Kind] or {}
				byKind[t.Kind][player.UserId] = player
				task.spawn(renew, player, t)
			end
			for kind, mine in byKind do
				task.spawn(tryMatch, kind, mine)
			end
		end
	end)
end

return GlobalQueue
