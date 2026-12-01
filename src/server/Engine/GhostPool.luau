--| GhostPool
-- The ghost rival's recordings (GhostRecorder saves them): a few kept loaded per level band
-- so a ghost can step up the moment someone has waited long enough, with no DataStore wait.
--   • Take picks the recording whose score is closest to the player's target (Target: their
--     recent form, eased for new players and after a losing run), preferring their own level
--     band (each band away costs GHOST_BAND_COST points). Never their own recording, never one
--     they've already played this session, never one whose songs have left the library.
--     Nothing within GHOST_MATCH_SLACK of the target: a synthetic ghost tuned to it.
--   • The pool refills in the background, one band at a time, inside the DataStore read budget.
--   • Nothing recorded to hand out (a new game, a quiet band, Studio without API access):
--     Synthetic makes a believable one from random songs, so a ghost always steps up.
--   GhostPool.Take(player, level, target?) -> recording   -- removed from the pool
--   GhostPool.Usable(record) -> boolean                   -- pure (tests/GhostPool.spec)
--   GhostPool.Score(record) -> number                     -- pure: what it scores as a ghost
--   GhostPool.Target(form, games) -> number               -- pure: the score to aim a ghost at
--   GhostPool.PushForm(form, score, outcome) -> form      -- pure: Statistics.Form after a game
--   GhostPool.Synthetic(level, target?) -> recording      -- pure apart from math.random
-- Statistics.Form is "<score>,<score>,…|<run>": the last GHOST_FORM_GAMES scores, newest
-- first, and the run (+n won n in a row, -n lost n in a row, 0 after a draw).

--| Services
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--| Imports
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local SongLibrary = require(ReplicatedStorage.Modules.Library.Songs)
local GhostRecorder = require(script.Parent.GhostRecorder)
local Scoring = require(script.Parent.DuelService.Scoring)

--| Constants
local STORE = "Ghosts_v1" -- the same store GhostRecorder writes
local POOL_SIZE = 6 -- recordings kept ready per band
local REFILL_EVERY = 20 -- seconds between background refill passes
local TRIES = 4 -- random key prefixes tried per band per pass
local MIN_BUDGET = 20 -- reads left in the budget before the pool stops reading

-- synthetic ghosts, per level band (1–5): how often they're right, and the snippet tier they
-- usually answer on (weights for tiers 1..5)
local SYNTH_ACCURACY = { 0.5, 0.6, 0.68, 0.75, 0.82 }
local SYNTH_TIERS = {
	{ 0, 1, 3, 4, 2 },
	{ 0, 2, 4, 3, 1 },
	{ 1, 3, 4, 2, 1 },
	{ 1, 4, 3, 2, 0 },
	{ 2, 4, 3, 1, 0 },
}

--| Variables
local GhostPool = {}

local pools: { [number]: { any } } = {}
for band = 1, #GhostRecorder.BANDS + 1 do
	pools[band] = {}
end
-- recordings each player has had this session (by the recorded player's userId)
local seen: { [Player]: { [number]: boolean } } = {}
local refilling = false
local store = nil

--| Helpers
local function getStore()
	if not store then
		local ok, ds = pcall(DataStoreService.GetDataStore, DataStoreService, STORE)
		store = if ok then ds else nil
	end
	return store
end

local function budget(kind: Enum.DataStoreRequestType): number
	local ok, n = pcall(DataStoreService.GetRequestBudgetForRequestType, DataStoreService, kind)
	return if ok then n else 0
end

local function weighted(weights: { number }): number
	local total = 0
	for _, w in weights do
		total += w
	end
	local roll = math.random() * total
	for i, w in weights do
		roll -= w
		if roll <= 0 then
			return i
		end
	end
	return #weights
end

-- the band order to look through: the player's, then one either side, then two...
local function bandOrder(band: number): { number }
	local order, count = { band }, #GhostRecorder.BANDS + 1
	for d = 1, count do
		for _, b in { band - d, band + d } do
			if b >= 1 and b <= count then
				table.insert(order, b)
			end
		end
	end
	return order
end

--| Pure parts (tests/GhostPool.spec)

-- A recording the ghost can replay: the current format, a full game, and every song still in
-- the library (a ghost plays the exact songs it was recorded on).
function GhostPool.Usable(record: any): boolean
	if type(record) ~= "table" or record.V ~= 1 or type(record.R) ~= "table" then
		return false
	end
	if #record.R ~= DuelConstants.ROUNDS or type(record.U) ~= "number" or type(record.L) ~= "number" then
		return false
	end
	for _, round in record.R do
		if type(round) ~= "table" or type(round.Id) ~= "string" or not SongLibrary.GetById(round.Id) then
			return false
		end
	end
	return true
end

-- What a recording scores when it's replayed: its right answers on their tiers, the ENCORE
-- round counted double, and the first-correct bonus on each (a ghost is usually first against
-- the players it's matched with). Worked out from the rounds, so synthetic ones score too.
function GhostPool.Score(record: any): number
	local total, count = 0, #record.R
	for i, round in record.R do
		local mult = Scoring.RoundMultiplier(i, count)
		total += Scoring.PickPoints(round.Ok == true, round.Time ~= nil, round.Tier or 1, true, mult)
	end
	return total
end

-- Statistics.Form read back: recent scores (newest first) and the win (+) / loss (-) run
function GhostPool.ReadForm(form: string?): ({ number }, number)
	local scores = {}
	local list, run = string.match(form or "", "^([%d,]*)|(-?%d+)$")
	for n in string.gmatch(list or "", "%d+") do
		table.insert(scores, tonumber(n) :: number)
	end
	return scores, tonumber(run) or 0
end

-- Statistics.Form after a finished duel or ghost game
function GhostPool.PushForm(form: string?, score: number, outcome: string): string
	local scores, run = GhostPool.ReadForm(form)
	table.insert(scores, 1, math.max(0, math.floor(score)))
	while #scores > DuelConstants.GHOST_FORM_GAMES do
		table.remove(scores)
	end
	if outcome == "Win" then
		run = if run > 0 then run + 1 else 1
	elseif outcome == "Lose" or outcome == "Left" then
		run = if run < 0 then run - 1 else -1
	else
		run = 0
	end
	return table.concat(scores, ",") .. "|" .. tostring(run)
end

-- The score to aim this player's ghost at: their recent average (GHOST_TARGET_NEW before
-- any game), eased for their first GHOST_EASY_GAMES games, a step easier after GHOST_RUN
-- losses in a row and a step harder after as many wins.
function GhostPool.Target(form: string?, games: number): number
	local scores, run = GhostPool.ReadForm(form)
	local target = DuelConstants.GHOST_TARGET_NEW
	if #scores > 0 then
		local sum = 0
		for _, n in scores do
			sum += n
		end
		target = sum / #scores
	end
	if games < DuelConstants.GHOST_EASY_GAMES then
		target *= DuelConstants.GHOST_EASY_SCALE
	end
	if run <= -DuelConstants.GHOST_RUN then
		target *= 1 - DuelConstants.GHOST_STEP
	elseif run >= DuelConstants.GHOST_RUN then
		target *= 1 + DuelConstants.GHOST_STEP
	end
	return math.max(DuelConstants.GHOST_TARGET_MIN, math.floor(target + 0.5))
end

-- A made-up recording for when there's nothing real to hand out: random songs, answered
-- about as well as a player of that level, or (given a target) about as often as it takes to
-- score the target. U = 0, so it can't match anyone's own recording.
function GhostPool.Synthetic(level: number, target: number?): any
	local band = GhostRecorder.Band(level)
	local tiers = DuelConstants.TIERS[DuelConstants.DEFAULT_MODE]
	local accuracy = SYNTH_ACCURACY[band]
	if target then
		-- what a full game of right answers is worth on this band's usual tiers
		local weights, wsum, perRound = SYNTH_TIERS[band], 0, 0
		for i, w in weights do
			wsum += w
			perRound += w * (DuelConstants.TIER_POINTS[i] + DuelConstants.FIRST_CORRECT_BONUS)
		end
		perRound /= wsum
		local full = perRound * (DuelConstants.ROUNDS - 1 + DuelConstants.FINAL_ROUND_MULTIPLIER)
		accuracy = math.clamp(target / full, 0.05, 0.95)
	end
	local used, rounds = {}, {}
	for i = 1, DuelConstants.ROUNDS do
		local song = SongLibrary.GetRandomSong(used)
		used[song.Id] = true
		local tier = weighted(SYNTH_TIERS[band])
		local heard = tiers[tier] or 0
		local ok = math.random() < accuracy
		local wrong = (not ok) and SongLibrary.GetWrongOptions(song, 1)[1] or nil
		rounds[i] = {
			Id = song.Id,
			Tier = tier,
			Ok = ok,
			-- heard the snippet, then thought about it (a miss sometimes never answers)
			Time = if not ok and math.random() < 0.2 then nil else math.floor((heard + 1.5 + math.random() * 3) * 100) / 100,
			Pick = if wrong then wrong.Id else nil,
		}
	end
	return { V = 1, U = 0, T = os.time(), L = level, SP = 0, S = 0, W = "Lose", R = rounds, Synthetic = true }
end

--| Loading

-- One random recording from this band's store (nil when none was found or the budget is low).
local function fetch(band: number): any
	local ds = getStore()
	if not ds then
		return nil
	end
	if budget(Enum.DataStoreRequestType.ListAsync) < MIN_BUDGET or budget(Enum.DataStoreRequestType.GetAsync) < MIN_BUDGET then
		return nil
	end
	local prefix = string.format("B%d/%02d/", band, math.random(0, 99))
	local ok, pages = pcall(ds.ListKeysAsync, ds, prefix, 20)
	if not ok or not pages then
		return nil
	end
	local keys = pages:GetCurrentPage()
	if #keys == 0 then
		return nil
	end
	local key = keys[math.random(1, #keys)].KeyName
	local got, record = pcall(ds.GetAsync, ds, key)
	if got and GhostPool.Usable(record) then
		return record
	end
	return nil
end

local function has(pool: { any }, userId: number): boolean
	for _, r in pool do
		if r.U == userId then
			return true
		end
	end
	return false
end

local function refill()
	if refilling then
		return
	end
	refilling = true
	for band, pool in pools do
		for _ = 1, TRIES do
			if #pool >= POOL_SIZE then
				break
			end
			local record = fetch(band)
			if record and not has(pool, record.U) then
				table.insert(pool, record)
			end
		end
	end
	refilling = false
end

--| Public

-- A recording for this player's ghost rival, taken out of the pool (always returns one:
-- a synthetic ghost when nothing recorded fits). With a target (GhostPool.Target), the closest
-- score wins; without one, the first usable recording from the nearest band, as before.
function GhostPool.Take(player: Player, level: number, target: number?): any
	local mine = seen[player] or {}
	seen[player] = mine
	local best, bestPool, bestIndex, bestCost = nil, nil, nil, math.huge
	for step, band in bandOrder(GhostRecorder.Band(level)) do
		local pool = pools[band]
		local away = math.abs(band - GhostRecorder.Band(level))
		for i, record in pool do
			if record.U ~= player.UserId and not mine[record.U] and GhostPool.Usable(record) then
				local cost = if target
					then math.abs(GhostPool.Score(record) - target) + away * DuelConstants.GHOST_BAND_COST
					else step
				if cost < bestCost then
					best, bestPool, bestIndex, bestCost = record, pool, i, cost
				end
			end
		end
		if best and not target then
			break -- no target: the nearest band's first, as before
		end
	end
	task.spawn(refill)
	if best and (not target or bestCost <= DuelConstants.GHOST_MATCH_SLACK) then
		table.remove(bestPool :: any, bestIndex :: any)
		mine[best.U] = true
		return best
	end
	return GhostPool.Synthetic(level, target)
end

function GhostPool.Start()
	if not DuelConstants.GHOST_ENABLED then
		return
	end
	Players.PlayerRemoving:Connect(function(player)
		seen[player] = nil
	end)
	task.spawn(function()
		-- (Studio reads the live store only with API access on; it falls back to synthetic)
		if RunService:IsStudio() then
			local ok = pcall(DataStoreService.GetDataStore, DataStoreService, STORE)
			if not ok then
				return
			end
		end
		while true do
			refill()
			task.wait(REFILL_EVERY)
		end
	end)
end

return GhostPool
