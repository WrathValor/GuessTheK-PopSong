--| RapidService
-- Rapid Fire (design board "92b · Rapid Fire v3"): a solo run off the stages, opened from PLAY ›
-- Rapid Fire anywhere on the street. Songs back to back against a clock that starts at
-- DuelConstants.RAPID.CLOCK seconds and only runs down; each answer moves it
-- (Scoring.RapidTime: faster right answers win more back, a wrong one costs RAPID.WRONG).
-- Right answers pay coins by the streak (Scoring.RapidRate), paid out at the end under the
-- daily cap (Scoring.RapidPay), plus XP_CORRECT XP each. The 2× Coins pass / potion apply.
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
-- RapidRemote, client → server: { Action = "Start" } | { Action = "Ready" } |
--   { Action = "Guess", Index, Id } | { Action = "Leave" }
-- server → client:
--   { Message = "Start", Clock, Songs = { { Index, Clip, Options } } }
--   { Message = "Go", TimeLeft }
--   { Message = "Result", Index, Correct, Answer (song id), Delta, TimeLeft, Streak, Best,
--     Coins, Earned, More = { songs }? }
--   { Message = "End", Run = { Best, PrevBest, Right, Songs, Raw, Coins, XP, Today, Capped,
--     Log = { { Name, Artist, Correct, Streak, Earned, Delta } } } }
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

local RAPID = DuelConstants.RAPID
local RapidRemote = Bridgenet.ReferenceBridge("RapidRemote")

type Run = {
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
}

local RapidService = {}
local runs: { [Player]: Run } = {}

local function today(): number
	return math.floor(os.time() / 86400)
end

-- one song as the client gets it: its clip and four shuffled public options
local function pack(run: Run, song): any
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
	local public = {}
	for i, s in options do
		public[i] = SongLibrary.Public(s)
	end
	return { Index = #run.Songs, Clip = SongLibrary.Clip(song), Options = public }
end

-- adds up to n new songs to the run; returns them packed for the client
local function more(run: Run, n: number): { any }
	local out = {}
	for _ = 1, n do
		if #run.Songs >= RAPID.MAX_SONGS then
			break
		end
		local song = SongLibrary.GetRandomSong(run.Used)
		if not song then
			break
		end
		run.Used[song.Id] = true
		table.insert(run.Songs, song)
		table.insert(out, pack(run, song))
	end
	return out
end

local function startClock(player: Player, run: Run)
	if run.Started or run.Done then
		return
	end
	run.Started = true
	local now = os.clock()
	run.Deadline = now + RAPID.CLOCK
	run.ShownAt = now
	RapidRemote:Fire(player, { Message = "Go", TimeLeft = RAPID.CLOCK })
end

-- pays the run and tells the client (if it's still here)
local function finish(player: Player, run: Run)
	if run.Done then
		return
	end
	run.Done = true
	runs[player] = nil
	if player.Parent then
		player:SetAttribute("Rapid", nil)
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local day = today()
	local before = if data.Statistics.RapidDay.Get() == day then data.Statistics.RapidCoinsToday.Get() else 0
	local paid, capped = Scoring.RapidPay(run.Coins, before)
	local pass, potion = data.GamePasses.Has("DoubleCoins") == true, BoostService.Active(data, "Coins")
	paid *= ShopCatalog.CoinMultiplier(pass, potion)
	local xp = run.Right * DuelConstants.XP_CORRECT
	if xp > 0 and BoostService.Active(data, "XP") then
		xp *= 2
	end
	local prevBest = data.Statistics.RapidBest.Get()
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
		data.Statistics.RapidRuns.Increment(1)
		if data.Statistics.RapidDay.Get() ~= day then
			data.Statistics.RapidDay.Set(day)
			data.Statistics.RapidCoinsToday.Set(0)
		end
		data.Statistics.RapidCoinsToday.Increment(run.Coins)
		data.Statistics.RapidLast.Set(run.Best) -- the RapidWeekly board keeps the week's peak
		if run.Best > prevBest then
			data.Statistics.RapidBest.Set(run.Best)
		end
	end)
	Analytics.Event(player, "RapidFinished", run.Best, if capped then "Yes" else "No")
	-- daily quest counters (right answers)
	local ok, RewardsService = pcall(require, script.Parent.RewardsService)
	if ok and run.Right > 0 then
		task.spawn(RewardsService.Record, player, { Correct = run.Right, Solo = true })
	end
	if player.Parent then
		RapidRemote:Fire(player, {
			Message = "End",
			Run = {
				Best = run.Best,
				PrevBest = prevBest,
				Right = run.Right,
				Songs = #run.Log,
				Raw = run.Coins,
				Coins = paid,
				XP = xp,
				Today = before + run.Coins,
				Capped = capped,
				Log = run.Log,
			},
		})
	end
end

local function start(player: Player)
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
	}
	runs[player] = run
	player:SetAttribute("Rapid", true)
	local songs = more(run, RAPID.BATCH)
	if #songs == 0 then
		runs[player] = nil
		player:SetAttribute("Rapid", nil)
		RapidRemote:Fire(player, { Message = "Busy", Text = "No songs right now, try again soon" })
		return
	end
	Analytics.Event(player, "RapidStarted", 1)
	RapidRemote:Fire(player, { Message = "Start", Clock = RAPID.CLOCK, Songs = songs })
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
	local seconds = math.max(0, now - run.ShownAt)
	local delta = Scoring.RapidTime(correct, seconds)
	local earned = 0
	if correct then
		run.Streak += 1
		run.Right += 1
		run.Best = math.max(run.Best, run.Streak)
		earned = Scoring.RapidRate(run.Streak)
		run.Coins += earned
	else
		run.Streak = 0
	end
	-- the answer moves the clock; it then stands still for GAP while the client shows it
	run.Deadline += delta + RAPID.GAP
	run.ShownAt = now + RAPID.GAP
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
	local left = run.Deadline - now - RAPID.GAP
	RapidRemote:Fire(player, {
		Message = "Result",
		Index = index,
		Correct = correct,
		Answer = song.Id,
		Delta = delta,
		TimeLeft = math.max(0, left),
		Streak = run.Streak,
		Best = run.Best,
		Coins = run.Coins,
		Earned = earned,
		More = extra,
	})
	if left <= 0 or not run.Songs[run.Index] then
		task.delay(RAPID.GAP, function()
			finish(player, run)
		end)
	end
end

function RapidService.Running(player: Player): boolean
	return runs[player] ~= nil
end

function RapidService.Start()
	RapidRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		local action = packet.Action
		if action == "Start" then
			start(player)
		elseif action == "Ready" then
			local run = runs[player]
			if run then
				startClock(player, run)
			end
		elseif action == "Guess" then
			guess(player, packet)
		elseif action == "Leave" then
			local run = runs[player]
			if run then
				finish(player, run)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local run = runs[player]
		if run then
			finish(player, run)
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
				end
			end
		end
	end)
end

return RapidService
