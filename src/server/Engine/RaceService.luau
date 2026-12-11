--| RaceService
-- Encore races (design boards "131d–f · Ranked Encore"): up to DuelConstants.RACE.SIZE runners on
-- the same songs, gate for gate, each on their own Encore run (Engine/RapidService.StartRace).
-- PLAY › Casual › Encore Race finds a casual race (no SP); PLAY › Ranked › Ranked Encore a ranked
-- one: runners within RACE.WINDOW Encore SP of each other (it widens with waiting), and the
-- result moves Encore SP (Engine/SeasonService.RateRace, SeasonConstants.ENCORE_SP).
--   • Finding: every second each queue is grouped; a race starts with SIZE runners, or with MIN
--     once the longest waiter has waited FILL_AFTER. Nobody in MAX_WAIT: the search stops.
--   • A race: COUNTDOWN seconds showing who's in (the client's "Race found" card), then everyone's
--     run starts. Each answer updates the standings for all; a runner is out when their hearts
--     (or the race's GATES songs) run out, or they leave. Once everyone's out, or MAX_TIME has
--     passed (the rest are stopped where they stand), places go by gates cleared, then the least
--     time answering; leavers are last.
--   • Coins and XP are the Encore run's own (RapidService pays them at each run's end).
-- The player attribute "Racing" is the race id while they're in one; "RaceSearch" while looking.
--
-- RaceRemote, client → server: { Action = "Find", Ranked } | { Action = "Cancel" } | { Action = "Leave" }
--   (Leave: closed during the countdown)
-- server → client:
--   { Message = "Searching", Ranked }
--   { Message = "Progress", Found, Size, Runners = { { UserId, Name, Tier } } } (who's been grouped so far)
--   { Message = "Found", Id, Ranked, StartsIn, Runners = { { UserId, Name, SP, Tier } }, Worth = { SP by place } }
--   { Message = "Standings", Id, Runners = { { UserId, Name, Gates, Passed, Hearts, Out, Place } } }
--     (Gates: right answers; Passed: gates passed, right or wrong — the client paces the rivals'
--     ghosts by it)
--   { Message = "Picks", Id, Gate, Picks = { { UserId, Lane } } }   (the lanes rivals took at a gate:
--     only sent once this runner has passed that gate too, so a lane can't be copied)
--   { Message = "Result", Id, Ranked, Runners = { { UserId, Name, Place, Gates, Left, Before?, After?, Delta? } } }
--   { Message = "Stopped", Why = "Cancelled" | "NoRace" | "NoSeason" | "Busy" | "Switched" (a duel search took over) }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local SongLibrary = require(ReplicatedStorage.Modules.Library.Songs)
local RapidService = require(script.Parent.RapidService)
local SeasonService = require(script.Parent.SeasonService)
local Analytics = require(script.Parent.Analytics)
local GlobalQueue = require(script.Parent.GlobalQueue)

local RACE = DuelConstants.RACE
local RaceRemote = Bridgenet.ReferenceBridge("RaceRemote")

type Runner = {
	Player: Player,
	UserId: number,
	Name: string,
	SP: number, -- Encore SP when the race was made
	Gates: number,
	Passed: number, -- gates passed, right or wrong
	Picks: { [number]: number }, -- gate → the lane they took there
	Hearts: number,
	Time: number,
	Out: boolean,
	Left: boolean, -- left / quit: placed last
	OutAt: number, -- order they went out (later = better among equals)
}

type Race = {
	Id: string,
	Ranked: boolean,
	Runners: { Runner },
	Songs: { any },
	Options: { { any } },
	Started: number,
	Done: boolean,
}

local RaceService = {}

-- GlobalAfter: seconds before the search also covers every server (Engine/GlobalQueue)
local waiting: { [Player]: { At: number, Ranked: boolean, GlobalAfter: number, Seen: string? } } = {}
local racing: { [Player]: Race } = {}
local outCount = 0

local function encoreSP(player: Player): number
	return tonumber(player:GetAttribute(SeasonConstants.RANKS.Encore.Attribute)) or 0
end

local function busy(player: Player): boolean
	return player:GetAttribute("Stage") ~= nil or player:GetAttribute("PartyStage") ~= nil or player:GetAttribute("Rapid") ~= nil
end

local function stop(player: Player, why: string)
	GlobalQueue.Leave(player)
	if waiting[player] then
		waiting[player] = nil
		if player.Parent then
			player:SetAttribute("RaceSearch", nil)
			RaceRemote:Fire(player, { Message = "Stopped", Why = why })
		end
	end
end

-- [[ Places ]]

-- the runners best first: those who stayed by gates, then the least time answering, then who
-- went out last; leavers after them the same way
local function ordered(race: Race): { Runner }
	local list = table.clone(race.Runners)
	table.sort(list, function(a, b)
		if a.Left ~= b.Left then
			return not a.Left
		end
		if a.Gates ~= b.Gates then
			return a.Gates > b.Gates
		end
		if a.Time ~= b.Time then
			return a.Time < b.Time
		end
		return a.OutAt > b.OutAt
	end)
	return list
end

local function standings(race: Race)
	local rows = {}
	for place, r in ordered(race) do
		table.insert(rows, { UserId = r.UserId, Name = r.Name, Gates = r.Gates, Passed = r.Passed, Hearts = r.Hearts, Out = r.Out, Left = r.Left, Place = place })
	end
	for _, r in race.Runners do
		if r.Player.Parent then
			RaceRemote:Fire(r.Player, { Message = "Standings", Id = race.Id, Runners = rows })
		end
	end
end

-- r has just passed gate `index` in `lane`: that gate has locked for them, so they're sent the
-- lanes everyone else who's already passed it took, and those runners get r's. Nobody hears a
-- lane at a gate they haven't passed yet.
local function reveal(race: Race, r: Runner, index: number, lane: number)
	r.Picks[index] = lane
	local seen = {}
	for _, o in race.Runners do
		local theirs = o.Picks[index]
		if o ~= r and theirs then
			table.insert(seen, { UserId = o.UserId, Lane = theirs })
			if o.Player.Parent and not o.Out then
				RaceRemote:Fire(o.Player, { Message = "Picks", Id = race.Id, Gate = index, Picks = { { UserId = r.UserId, Lane = lane } } })
			end
		end
	end
	if #seen > 0 and r.Player.Parent then
		RaceRemote:Fire(r.Player, { Message = "Picks", Id = race.Id, Gate = index, Picks = seen })
	end
end

local function finishRace(race: Race)
	if race.Done then
		return
	end
	race.Done = true
	-- anyone still running is stopped where they stand
	for _, r in race.Runners do
		if not r.Out then
			r.Out = true
			outCount += 1
			r.OutAt = outCount
			RapidService.EndRun(r.Player)
		end
	end
	local order = ordered(race)
	local players = {}
	for _, r in order do
		table.insert(players, r.Player)
	end
	local rated = if race.Ranked then SeasonService.RateRace(players) else {}
	local rows = {}
	for place, r in order do
		local sp = rated[r.Player]
		table.insert(rows, {
			UserId = r.UserId,
			Name = r.Name,
			Place = place,
			Gates = r.Gates,
			Left = r.Left,
			Before = sp and sp.Before,
			After = sp and sp.After,
			Delta = sp and sp.Delta,
		})
		Analytics.Event(r.Player, if race.Ranked then "RankedRaceFinished" else "RaceFinished", place, tostring(#order))
		-- ranked missions (SeasonConstants.MISSIONS): a rated race run to the end
		if sp and not r.Left then
			SeasonService.Record(r.Player, { EncoreRaces = 1, EncoreTop2 = if place <= 2 then 1 else 0, EncoreWins = if place == 1 then 1 else 0, RankedCorrect = r.Gates })
		end
	end
	for _, r in race.Runners do
		racing[r.Player] = nil
		if r.Player.Parent then
			r.Player:SetAttribute("Racing", nil)
			RaceRemote:Fire(r.Player, { Message = "Result", Id = race.Id, Ranked = race.Ranked, Runners = rows })
		end
	end
end

-- ends the race once nobody's left running (called after anyone goes out, however they went)
local function finishIfAllOut(race: Race)
	if race.Done then
		return
	end
	for _, r in race.Runners do
		if not r.Out then
			return
		end
	end
	finishRace(race)
end

-- [[ A race ]]

local function runnerOf(race: Race, player: Player): Runner?
	for _, r in race.Runners do
		if r.Player == player then
			return r
		end
	end
	return nil
end

local function startRace(group: { Player }, ranked: boolean)
	-- the shared songs and their options, picked once
	local songs, options, used = {}, {}, {}
	for _ = 1, RACE.GATES do
		local song = SongLibrary.GetRandomSong(used)
		if not song then
			break
		end
		used[song.Id] = true
		local opts = { song }
		for _, s in SongLibrary.GetWrongOptions(song, 3) do
			if #opts >= 4 then
				break
			end
			table.insert(opts, s)
		end
		for i = #opts, 2, -1 do
			local j = math.random(1, i)
			opts[i], opts[j] = opts[j], opts[i]
		end
		table.insert(songs, song)
		table.insert(options, opts)
	end
	if #songs == 0 then
		for _, p in group do
			stop(p, "NoRace")
		end
		return
	end
	local race: Race = {
		Id = HttpService:GenerateGUID(false),
		Ranked = ranked,
		Runners = {},
		Songs = songs,
		Options = options,
		Started = os.clock(),
		Done = false,
	}
	local found = {}
	for _, p in group do
		waiting[p] = nil
		p:SetAttribute("RaceSearch", nil)
		p:SetAttribute("Racing", race.Id)
		racing[p] = race
		local sp = encoreSP(p)
		table.insert(race.Runners, { Player = p, UserId = p.UserId, Name = p.DisplayName, SP = sp, Gates = 0, Passed = 0, Picks = {}, Hearts = DuelConstants.ENCORE.HEARTS, Time = 0, Out = false, Left = false, OutAt = 0 })
		table.insert(found, { UserId = p.UserId, Name = p.DisplayName, SP = sp, Tier = SeasonConstants.TierOf(sp).Label })
	end
	-- what each place is worth (the base table, spread to this race's size)
	local worth = {}
	local places = SeasonConstants.ENCORE_SP.PLACES
	for i = 1, #group do
		worth[i] = if ranked then places[1 + math.floor((i - 1) * (#places - 1) / math.max(1, #group - 1) + 0.5)] else 0
	end
	for _, p in group do
		RaceRemote:Fire(p, { Message = "Found", Id = race.Id, Ranked = ranked, StartsIn = RACE.COUNTDOWN, Runners = found, Worth = worth })
		Analytics.Event(p, if ranked then "RankedRaceFound" else "RaceFound", #group)
	end

	local hooks = {
		Songs = songs,
		Options = options,
		OnResult = function(player: Player, run, index: number, lane: number)
			local r = runnerOf(race, player)
			if r and not r.Out then
				r.Gates, r.Hearts, r.Time = run.Right, run.Hearts, run.Time
				r.Passed = math.max(r.Passed, index)
				standings(race)
				reveal(race, r, index, lane)
			end
		end,
		OnFinish = function(player: Player, run, why: string)
			local r = runnerOf(race, player)
			if not r or r.Out then
				return
			end
			r.Gates, r.Hearts, r.Time = run.Right, run.Hearts, run.Time
			r.Out = true
			r.Left = why == "Leave" or why == "Gone" or why == "Idle"
			outCount += 1
			r.OutAt = outCount
			if race.Done then
				return
			end
			standings(race)
			finishIfAllOut(race)
		end,
	}

	task.delay(RACE.COUNTDOWN, function()
		for _, r in race.Runners do
			if r.Player.Parent and not r.Out then
				if not RapidService.StartRace(r.Player, hooks) and not r.Out then
					-- (couldn't start: counts as leaving)
					r.Out, r.Left = true, true
					outCount += 1
					r.OutAt = outCount
				end
			elseif not r.Out then
				r.Out, r.Left = true, true
				outCount += 1
				r.OutAt = outCount
			end
		end
		local anyone = false
		for _, r in race.Runners do
			anyone = anyone or not r.Out
		end
		if not anyone then
			finishRace(race)
			return
		end
		standings(race)
		-- a race that runs too long is called where it stands
		task.delay(RACE.MAX_TIME, function()
			finishRace(race)
		end)
	end)
end

-- [[ Finding a race ]]

local function find(player: Player, ranked: boolean)
	if waiting[player] or racing[player] then
		return
	end
	if busy(player) then
		RaceRemote:Fire(player, { Message = "Stopped", Why = "Busy" })
		return
	end
	if ranked and not (SeasonConstants.ENABLED and SeasonConstants.IsRated()) then
		RaceRemote:Fire(player, { Message = "Stopped", Why = "NoSeason" })
		return
	end
	-- one search at a time: a duel search running in the background stops (required here, not at
	-- the top, as DuelService requires this module)
	require(script.Parent.DuelService).StopSearch(player, "Switched")
	waiting[player] = { At = os.clock(), Ranked = ranked, GlobalAfter = GlobalQueue.After(player) }
	player:SetAttribute("RaceSearch", true)
	RaceRemote:Fire(player, { Message = "Searching", Ranked = ranked })
	Analytics.Event(player, if ranked then "RankedRaceSearch" else "RaceSearch", 1)
end

-- groups one queue into races
local function match(ranked: boolean)
	local now = os.clock()
	local list = {}
	for p, w in waiting do
		if w.Ranked == ranked then
			if not p.Parent then
				waiting[p] = nil
			elseif busy(p) then
				stop(p, "Busy")
			else
				table.insert(list, p)
				-- long enough here: every server too
				if not GlobalQueue.Has(p) and now - w.At >= w.GlobalAfter then
					GlobalQueue.Join(p, if ranked then "RankedRace" else "Race", encoreSP(p), os.time() - math.floor(now - w.At))
				end
			end
		end
	end
	-- by SP (ranked) or by who's waited longest (casual)
	table.sort(list, function(a, b)
		if ranked then
			return encoreSP(a) < encoreSP(b)
		end
		return waiting[a].At < waiting[b].At
	end)
	local used = {}
	for i, p in list do
		if used[p] then
			continue
		end
		local group = { p }
		local oldest = waiting[p].At
		for j = i + 1, #list do
			local q = list[j]
			if #group >= RACE.SIZE then
				break
			end
			if not used[q] then
				local ok = true
				if ranked then
					local window = RACE.WINDOW + RACE.WIDEN * (now - math.min(oldest, waiting[q].At))
					ok = math.abs(encoreSP(q) - encoreSP(p)) <= window
				end
				if ok then
					table.insert(group, q)
					oldest = math.min(oldest, waiting[q].At)
				end
			end
		end
		local ready = #group >= RACE.SIZE or (#group >= RACE.MIN and now - oldest >= RACE.FILL_AFTER)
		-- only MIN found: hold a few seconds more while another runner here could still join
		-- (searching, not in a group yet, and for Ranked in the SP window of one of them)
		if ready and #group == RACE.MIN and #group < RACE.SIZE then
			local waited = now - oldest
			if waited < math.min(RACE.FILL_AFTER + RACE.HOLD_FOR_MORE, RACE.MAX_WAIT) then
				local inGroup = {}
				for _, q in group do
					inGroup[q] = true
				end
				for _, r in list do
					if used[r] or inGroup[r] or not waiting[r] then
						continue
					end
					local fits = not ranked
					for _, q in group do
						if fits then
							break
						end
						local window = RACE.WINDOW + RACE.WIDEN * (now - math.min(waiting[q].At, waiting[r].At))
						fits = math.abs(encoreSP(r) - encoreSP(q)) <= window
					end
					if fits then
						ready = false
						break
					end
				end
			end
		end
		if ready then
			for _, q in group do
				used[q] = true
			end
			-- (out of the global queue first; anyone a match elsewhere has already claimed goes there)
			local going = {}
			for _, q in group do
				if waiting[q] and GlobalQueue.Withdraw(q) then
					table.insert(going, q)
				end
			end
			if #going >= RACE.MIN then
				startRace(going, ranked)
			end
		elseif #group == 1 and now - waiting[p].At >= RACE.MAX_WAIT then
			used[p] = true
			stop(p, "NoRace")
		else
			-- not enough yet: tell each who's been found so far (when that changes); they stay one
			-- group this pass
			local key = ""
			for _, q in group do
				used[q] = true
			end
			for _, q in group do
				key ..= q.UserId .. ","
			end
			local runners = nil
			for _, q in group do
				local w = waiting[q]
				if w and w.Seen ~= key then
					w.Seen = key
					if not runners then
						runners = {}
						for _, r in group do
							table.insert(runners, { UserId = r.UserId, Name = r.DisplayName, Tier = SeasonConstants.TierOf(encoreSP(r)).Label })
						end
					end
					RaceRemote:Fire(q, { Message = "Progress", Found = #group, Size = RACE.SIZE, Runners = runners })
				end
			end
		end
	end
end

-- stops a race search (a duel search is starting: one search at a time)
function RaceService.StopSearch(player: Player)
	stop(player, "Switched")
end

function RaceService.Racing(player: Player): boolean
	return racing[player] ~= nil
end

function RaceService.Start()
	-- global matchmaking: matched in another server → the search here stops; in the private match
	-- server, everyone who made it races
	for kind, ranked in { Race = false, RankedRace = true } do
		GlobalQueue.Bind(kind, {
			Rules = { Size = RACE.SIZE, Min = RACE.MIN, FillAfter = RACE.FILL_AFTER, Ranked = ranked, Window = RACE.WINDOW, Widen = RACE.WIDEN },
			OnClaimed = function(player)
				waiting[player] = nil
				player:SetAttribute("RaceSearch", nil)
			end,
			OnStart = function(players, isRanked)
				startRace(players, isRanked)
			end,
		})
	end
	RaceRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		if packet.Action == "Find" then
			find(player, packet.Ranked == true)
		elseif packet.Action == "Cancel" then
			stop(player, "Cancelled")
		elseif packet.Action == "Leave" then
			-- left during the countdown (no run yet; a run's leave comes through RapidService)
			local race = racing[player]
			local r = race and runnerOf(race, player)
			if r and not r.Out and not RapidService.Running(player) then
				r.Out, r.Left = true, true
				outCount += 1
				r.OutAt = outCount
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		waiting[player] = nil
		-- (a runner leaving mid-race: RapidService ends their run, which tells the race)
		local race = racing[player]
		if race then
			local r = runnerOf(race, player)
			if r and not r.Out then
				-- still in the countdown, or this ran before RapidService's own PlayerRemoving (whose
				-- OnFinish then skips them as already out): they're out here
				r.Out, r.Left = true, true
				outCount += 1
				r.OutAt = outCount
			end
			racing[player] = nil
			-- they may have been the last one running: don't leave the rest waiting for MAX_TIME
			if not race.Done then
				standings(race)
				finishIfAllOut(race)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			match(true)
			match(false)
		end
	end)
end

return RaceService
