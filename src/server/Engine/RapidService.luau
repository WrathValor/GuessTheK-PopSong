--| RapidService
-- Rapid Fire (design board "92b · Rapid Fire v3"): a solo run off the stages, opened from PLAY ›
-- Rapid Fire anywhere on the street. Songs back to back against a clock that starts at
-- DuelConstants.RAPID.CLOCK seconds and only runs down; each answer moves it
-- (Scoring.RapidTime: faster right answers win more back, a wrong one costs RAPID.WRONG).
-- Right answers pay coins by the streak (Scoring.RapidRate), paid out at the end under the
-- daily cap (Scoring.RapidPay), plus XP_CORRECT XP each under its own daily cap (Scoring.RapidXP).
-- The 2× Coins pass / potion apply.
--   • Songs go out RAPID.BATCH at a time (more once RAPID.REFILL_AT are left), each as its clip
--     and four public options; the answers stay here and every pick is checked here, with the
--     time it took measured on the server.
--   • The clock starts once the client says its first clip has loaded ("Ready", or after
--     READY_TIMEOUT), and stops for RAPID.GAP after each answer while the client shows it.
--   • A run ends when the clock hits 0, the player leaves the run ("Leave") or the game.
-- Saved: Statistics.RapidRuns / RapidBest / RapidLast (the RapidWeekly board) / RapidCoinsToday
-- (+ RapidDay). The player attribute "Rapid" is true during a run (DuelService won't put them
-- on a stage meanwhile).
--
-- An Encore race (Engine/RaceService, RapidService.StartRace) is an Encore run whose songs and
-- options come from the race's shared lists in order (the same gates for every runner) and which tells the
-- race about every answer and its end (race.OnResult(player, run, index, lane) — lane: which of the
-- gate's four options they took, 0 for none — / race.OnFinish(player, run, why); why:
-- "Out" | "Leave" | "Gone" | "Idle"). Start carries Race = true.
--
-- Encore Run (Mode "Encore", DuelConstants.ENCORE; client EncoreController) is the same run with
-- hearts instead of the clock: no time limit on an answer (the client's runner sets the pace),
-- a wrong one costs a heart and the last heart ends it; a run idle for ENCORE.IDLE seconds ends.
-- It pays the same way under the same daily caps, and saves Statistics.EncoreRuns / EncoreBest /
-- EncoreLast (the EncoreWeekly board: gates cleared). During one the player also has the
-- attribute "Encore" (StageLock turns their controls off: the keys steer the runner).
--
-- RapidRemote, client → server: { Action = "Start", Mode = "Encore"? } | { Action = "Ready" } |
--   { Action = "Guess", Index, Id } | { Action = "Leave" } |
--   { Action = "Swap", Index, Reason ("FetchFailed" | "NotLoaded") }   (that clip won't load)
-- server → client:
--   { Message = "Start", Mode, Clock, Hearts, Best (Encore: gates in your best run),
--     Songs = { { Index, Clip, Options } } }
--   { Message = "Go", TimeLeft }
--   { Message = "Result", Index, Correct, Answer (song id), Delta, TimeLeft, Streak, Best,
--     Right, Hearts, Coins, Earned, More = { songs }? }
--   { Message = "End", Mode, Run = { Best, PrevBest, Right, Songs, Raw, Coins, XP, Today, Capped,
--     Log = { { Name, Artist, Correct, Streak, Earned, Delta } } } }
--     (Encore: Best / PrevBest are gates cleared, Combo the run's best combo)
--   { Message = "Swapped", Song = { Index, Clip, Options } }   (a new song in that slot)
--   { Message = "Busy", Text }   (couldn't start: on a stage, in a party, …)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local SongLibrary = require(ReplicatedStorage.Modules.Library.Songs)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Scoring = require(script.Parent.DuelService.Scoring)
local BoostService = require(script.Parent.BoostService)
local Analytics = require(script.Parent.Analytics)
local GuessDrops = require(script.Parent.GuessDrops) -- a pack ticket every 10 right answers

local RAPID = DuelConstants.RAPID
local ENCORE = DuelConstants.ENCORE
local RapidRemote = Bridgenet.ReferenceBridge("RapidRemote")

type Run = {
	Mode: string, -- "Rapid" (the clock) or "Encore" (hearts)
	Hearts: number, -- Encore: hearts left
	Songs: { any }, -- every song sent, in order
	Index: number, -- the song being played now
	Used: { [string]: boolean },
	Started: boolean, -- the clock is running
	StartAt: number, -- when the Start went out (READY_TIMEOUT)
	Deadline: number, -- os.clock() when the clock hits 0
	ShownAt: number, -- os.clock() the current song started (answer time)
	Streak: number,
	Best: number,
	Right: number,
	Coins: number, -- streak coins, before the cap and boosts
	Log: { any },
	Done: boolean,
	Swaps: number, -- clips swapped this run (RAPID.SWAPS)
	Time: number, -- seconds spent answering, all gates (a race's tie-break)
	Race: any?, -- an Encore race's run (RaceService): its shared Songs and the OnResult / OnFinish hooks
}

local RapidService = {}
local runs: { [Player]: Run } = {}
-- clips players couldn't fetch: song id → userIds; a song joins `broken` (left out of every run)
-- once DuelConstants.BROKEN_AUDIO_REPORTS different players have said so
local reports: { [string]: { [number]: boolean } } = {}
local broken: { [string]: boolean } = {}

local function today(): number
	return math.floor(os.time() / 86400)
end

-- one song as the client gets it: its clip and four shuffled public options (slot `index`)
-- (fixed: the options already picked and shuffled, a race's: every runner gets the same gate)
local function pack(index: number, song, fixed: { any }?): any
	local options = fixed
	if not options then
		options = { song }
		for _, s in SongLibrary.GetWrongOptions(song, 3) do
			if #options >= 4 then
				break
			end
			table.insert(options, s)
		end
		for i = #options, 2, -1 do
			local j = math.random(1, i)
			options[i], options[j] = options[j], options[i]
		end
	end
	local public = {}
	for i, s in options do
		public[i] = SongLibrary.Public(s)
	end
	return { Index = index, Clip = SongLibrary.Clip(song), Options = public }
end

-- adds up to n new songs to the run; returns them packed for the client
local function more(run: Run, n: number): { any }
	local out = {}
	for _ = 1, n do
		if #run.Songs >= RAPID.MAX_SONGS then
			break
		end
		local song
		if run.Race then
			song = run.Race.Songs[#run.Songs + 1] -- the race's own list, in order
		else
			for id in broken do
				run.Used[id] = true
			end
			song = SongLibrary.GetRandomSong(run.Used)
		end
		if not song then
			break
		end
		run.Used[song.Id] = true
		table.insert(run.Songs, song)
		table.insert(out, pack(#run.Songs, song, if run.Race then run.Race.Options[#run.Songs] else nil))
	end
	return out
end

local function startClock(player: Player, run: Run)
	if run.Started or run.Done then
		return
	end
	run.Started = true
	local now = os.clock()
	run.Deadline = if run.Mode == "Encore" then math.huge else now + RAPID.CLOCK
	run.ShownAt = now
	RapidRemote:Fire(player, { Message = "Go", TimeLeft = if run.Mode == "Encore" then 0 else RAPID.CLOCK })
end

-- pays the run and tells the client (if it's still here). why: "Out" (hearts / clock / songs
-- ran out), "Leave", "Gone" (left the game) or "Idle"
local function finish(player: Player, run: Run, why: string?)
	if run.Done then
		return
	end
	run.Done = true
	if run.Race then
		task.spawn(run.Race.OnFinish, player, run, why or "Out")
	end
	runs[player] = nil
	if player.Parent then
		player:SetAttribute("Rapid", nil)
		player:SetAttribute("Encore", nil)
	end
	local encore = run.Mode == "Encore"
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local day = today()
	local before = if data.Statistics.RapidDay.Get() == day then data.Statistics.RapidCoinsToday.Get() else 0
	local paid, capped = Scoring.RapidPay(run.Coins, before)
	local pass, potion = data.GamePasses.Has("DoubleCoins") == true, BoostService.Active(data, "Coins")
	paid *= ShopCatalog.CoinMultiplier(pass, potion)
	local rawXP = run.Right * DuelConstants.XP_CORRECT
	local xpBefore = if data.Statistics.RapidDay.Get() == day then data.Statistics.RapidXPToday.Get() else 0
	local xp, xpCapped = Scoring.RapidXP(rawXP, xpBefore)
	if xp > 0 and BoostService.Active(data, "XP") then
		xp *= 2
	end
	local prevBest = if encore then data.Statistics.EncoreBest.Get() else data.Statistics.RapidBest.Get()
	PlayerData.Batch(player, function()
		if paid > 0 then
			data.Currencies.Won.Increment(paid)
			data.Statistics.CoinsEarned.Increment(paid)
		end
		if xp > 0 then
			data.Player.XP.Increment(xp)
		end
		if run.Right > 0 then
			data.Statistics.CorrectAnswers.Increment(run.Right)
		end
		if data.Statistics.RapidDay.Get() ~= day then
			data.Statistics.RapidDay.Set(day)
			data.Statistics.RapidCoinsToday.Set(0)
			data.Statistics.RapidXPToday.Set(0)
		end
		data.Statistics.RapidCoinsToday.Increment(run.Coins)
		data.Statistics.RapidXPToday.Increment(rawXP)
		if encore then
			data.Statistics.EncoreRuns.Increment(1)
			data.Statistics.EncoreLast.Set(run.Right) -- the EncoreWeekly board keeps the week's peak
			if run.Right > prevBest then
				data.Statistics.EncoreBest.Set(run.Right)
			end
		else
			data.Statistics.RapidRuns.Increment(1)
			data.Statistics.RapidLast.Set(run.Best) -- the RapidWeekly board keeps the week's peak
			if run.Best > prevBest then
				data.Statistics.RapidBest.Set(run.Best)
			end
		end
	end)
	if encore then
		Analytics.Event(player, "EncoreFinished", run.Right, if capped then "Yes" else "No")
	else
		Analytics.Event(player, "RapidFinished", run.Best, if capped then "Yes" else "No")
	end
	-- guess drops: right answers towards a pack ticket
	task.spawn(GuessDrops.Record, player, run.Right, if encore then "Encore" else "Rapid")
	-- daily quest counters (right answers)
	local ok, RewardsService = pcall(require, script.Parent.RewardsService)
	if ok and run.Right > 0 then
		task.spawn(RewardsService.Record, player, { Correct = run.Right, Solo = true })
		if encore then
			-- the "Clear N gates in Encore Run" quest
			task.spawn(RewardsService.RecordStats, player, { Encore = run.Right })
		end
	end
	if player.Parent then
		RapidRemote:Fire(player, {
			Message = "End",
			Mode = run.Mode,
			Run = {
				Best = if encore then run.Right else run.Best,
				Combo = run.Best,
				PrevBest = prevBest,
				Right = run.Right,
				Songs = #run.Log,
				Raw = run.Coins,
				Coins = paid,
				XP = xp,
				XPCapped = xpCapped,
				Today = before + run.Coins,
				Capped = capped,
				Log = run.Log,
			},
		})
	end
end

local function start(player: Player, mode: string, race: any?)
	if runs[player] then
		return
	end
	local busy = nil
	if player:GetAttribute("Stage") then
		busy = "Step off your stage first"
	elseif player:GetAttribute("PartyStage") then
		busy = "Leave the Party Stage first"
	end
	if busy then
		RapidRemote:Fire(player, { Message = "Busy", Text = busy })
		return
	end
	local run: Run = {
		Mode = mode,
		Hearts = ENCORE.HEARTS,
		Songs = {},
		Index = 1,
		Used = {},
		Started = false,
		StartAt = os.clock(),
		Deadline = math.huge,
		ShownAt = os.clock(),
		Streak = 0,
		Best = 0,
		Right = 0,
		Coins = 0,
		Log = {},
		Done = false,
		Swaps = 0,
		Time = 0,
		Race = race,
	}
	runs[player] = run
	player:SetAttribute("Rapid", true)
	if mode == "Encore" then
		player:SetAttribute("Encore", true)
	end
	local songs = more(run, RAPID.BATCH)
	if #songs == 0 then
		runs[player] = nil
		player:SetAttribute("Rapid", nil)
		player:SetAttribute("Encore", nil)
		RapidRemote:Fire(player, { Message = "Busy", Text = "No songs right now, try again soon" })
		if race then
			task.spawn(race.OnFinish, player, run, "Leave")
		end
		return
	end
	local best = 0
	local data = PlayerData.Get(player)
	if data then
		best = if mode == "Encore" then data.Statistics.EncoreBest.Get() else data.Statistics.RapidBest.Get()
	end
	Analytics.Event(player, if mode == "Encore" then "EncoreStarted" else "RapidStarted", 1)
	RapidRemote:Fire(player, { Message = "Start", Mode = mode, Clock = RAPID.CLOCK, Hearts = run.Hearts, Best = best, Songs = songs, Race = race ~= nil })
end

local function guess(player: Player, packet)
	local run = runs[player]
	if not run or not run.Started or run.Done then
		return
	end
	local now = os.clock()
	if now >= run.Deadline then
		finish(player, run)
		return
	end
	if tonumber(packet.Index) ~= run.Index or type(packet.Id) ~= "string" then
		return
	end
	local song = run.Songs[run.Index]
	if not song then
		return
	end
	local correct = packet.Id == song.Id
	local encore = run.Mode == "Encore"
	local seconds = math.max(0, now - run.ShownAt)
	run.Time += seconds
	local delta = if encore then 0 else Scoring.RapidTime(correct, seconds)
	local earned = 0
	if correct then
		run.Streak += 1
		run.Right += 1
		run.Best = math.max(run.Best, run.Streak)
		earned = Scoring.RapidRate(run.Streak)
		run.Coins += earned
	else
		run.Streak = 0
		if encore then
			run.Hearts -= 1
		end
	end
	if encore then
		-- no clock: the runner is already on its way to the next gate
		run.ShownAt = now
	else
		-- the answer moves the clock; it then stands still for GAP while the client shows it
		run.Deadline += delta + RAPID.GAP
		run.ShownAt = now + RAPID.GAP
	end
	table.insert(run.Log, {
		Name = song.Name,
		Artist = song.Artist,
		Correct = correct,
		Streak = run.Streak,
		Earned = earned,
		Delta = delta,
	})
	local index = run.Index
	run.Index += 1
	local extra = nil
	if #run.Songs - run.Index < RAPID.REFILL_AT then
		extra = more(run, RAPID.BATCH)
		if #extra == 0 then
			extra = nil
		end
	end
	local left = if encore then run.Hearts else run.Deadline - now - RAPID.GAP
	RapidRemote:Fire(player, {
		Message = "Result",
		Index = index,
		Correct = correct,
		Answer = song.Id,
		Delta = delta,
		TimeLeft = if encore then 0 else math.max(0, left),
		Streak = run.Streak,
		Best = run.Best,
		Right = run.Right,
		Hearts = run.Hearts,
		Coins = run.Coins,
		Earned = earned,
		More = extra,
	})
	if run.Race then
		local lane = 0
		for i, s in run.Race.Options[index] or {} do
			if s.Id == packet.Id then
				lane = i
			end
		end
		task.spawn(run.Race.OnResult, player, run, index, lane)
	end
	if left <= 0 or not run.Songs[run.Index] then
		if encore then
			finish(player, run) -- the client plays the stumble before its card
		else
			task.delay(RAPID.GAP, function()
				finish(player, run)
			end)
		end
	end
end

-- a clip the client couldn't load: a new song in its slot (one not answered yet). Songs still
-- ahead (loading early) are always swapped, so a run never reaches a song that won't play; the
-- song being played now is swapped while the run has RAPID.SWAPS left (it gets its answer time
-- restarted, so the cap stops a client skipping hard songs).
local function swap(player: Player, packet)
	local run = runs[player]
	local index = tonumber(packet.Index)
	if not run or run.Done or not index or index < run.Index or not run.Songs[index] then
		return
	end
	if index == run.Index and run.Swaps >= RAPID.SWAPS then
		return
	end
	local old = run.Songs[index]
	if packet.Reason == "FetchFailed" then
		local by = reports[old.Id] or {}
		reports[old.Id] = by
		by[player.UserId] = true
		local count = 0
		for _ in by do
			count += 1
		end
		if count >= DuelConstants.BROKEN_AUDIO_REPORTS then
			broken[old.Id] = true
		end
	end
	local race = run.Race
	if race then
		-- a race keeps one song list for everyone: the first runner to report a slot picks its
		-- replacement into the race's list (with its options), and every runner who hasn't passed
		-- that gate gets it, so the gates still match
		local song = race.Songs[index]
		if song == nil or song.Id == old.Id then
			local used = {}
			for id in broken do
				used[id] = true
			end
			for _, s in race.Songs do
				used[s.Id] = true
			end
			song = SongLibrary.GetRandomSong(used)
			if not song then
				return
			end
			race.Songs[index] = song
			local options = { song }
			for _, s in SongLibrary.GetWrongOptions(song, 3) do
				if #options >= 4 then
					break
				end
				table.insert(options, s)
			end
			for i = #options, 2, -1 do
				local j = math.random(1, i)
				options[i], options[j] = options[j], options[i]
			end
			race.Options[index] = options
		end
		if index == run.Index then
			run.Swaps += 1
		end
		warn(`[RapidService] {old.Id} didn't load for {player.Name} ({packet.Reason}): race slot {index} is now {song.Id} for every runner`)
		local packed = pack(index, song, race.Options[index])
		for other, otherRun in runs do
			if otherRun.Race == race and not otherRun.Done and otherRun.Songs[index] and otherRun.Index <= index and otherRun.Songs[index].Id ~= song.Id then
				otherRun.Used[song.Id] = true
				otherRun.Songs[index] = song
				if index == otherRun.Index then
					otherRun.ShownAt = math.max(otherRun.ShownAt, os.clock())
				end
				RapidRemote:Fire(other, { Message = "Swapped", Song = packed })
			end
		end
		return
	end
	for id in broken do
		run.Used[id] = true
	end
	local song = SongLibrary.GetRandomSong(run.Used)
	if not song then
		return
	end
	if index == run.Index then
		run.Swaps += 1
	end
	run.Used[song.Id] = true
	run.Songs[index] = song
	if index == run.Index then
		run.ShownAt = math.max(run.ShownAt, os.clock())
	end
	warn(`[RapidService] {old.Id} didn't load for {player.Name} ({packet.Reason}): swapped slot {index} (now playing {run.Index}, {run.Swaps} live swaps this run)`)
	RapidRemote:Fire(player, { Message = "Swapped", Song = pack(index, song) })
end

function RapidService.Running(player: Player): boolean
	return runs[player] ~= nil
end

-- an Encore race's run for this player (Engine/RaceService). race: { Songs, OnResult, OnFinish }.
-- Returns whether it started (OnFinish is called with "Leave" if it couldn't).
function RapidService.StartRace(player: Player, race): boolean
	if runs[player] then
		return false
	end
	start(player, "Encore", race)
	return runs[player] ~= nil
end

-- ends a race runner's run now (the race is over for everyone)
function RapidService.EndRun(player: Player)
	local run = runs[player]
	if run then
		finish(player, run, "Out")
	end
end

function RapidService.Start()
	RapidRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		local action = packet.Action
		if action == "Start" then
			start(player, if packet.Mode == "Encore" then "Encore" else "Rapid")
		elseif action == "Ready" then
			local run = runs[player]
			if run then
				startClock(player, run)
			end
		elseif action == "Guess" then
			guess(player, packet)
		elseif action == "Swap" then
			swap(player, packet)
		elseif action == "Leave" then
			local run = runs[player]
			if run then
				finish(player, run, "Leave")
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			finish(player, run, "Gone")
		end
	end)
	-- the clock: runs out → the run ends; a client that never says Ready gets its clock started
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			for player, run in runs do
				if not run.Started and now - run.StartAt >= RAPID.READY_TIMEOUT then
					startClock(player, run)
				elseif run.Started and now >= run.Deadline then
					finish(player, run)
				elseif run.Started and run.Mode == "Encore" and now - run.ShownAt >= ENCORE.IDLE then
					finish(player, run, "Idle") -- walked away mid-run
				end
			end
		end
	end)
end

return RapidService
