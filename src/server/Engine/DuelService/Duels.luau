--| Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--| Imports
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Signal = require(ReplicatedStorage.Packages.signal)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local SongLibrary = require(ReplicatedStorage.Modules.Library.Songs)
local Packs = require(ReplicatedStorage.Modules.Library.Packs)
local Themes = require(ReplicatedStorage.Modules.Library.Themes)
local Cards = require(ReplicatedStorage.Modules.Library.Cards)
local Mastery = require(ReplicatedStorage.Modules.Library.Mastery)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local Levels = require(ReplicatedStorage.Modules.Levels)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Analytics = require(script.Parent.Parent.Analytics)
local EventService = require(script.Parent.Parent.EventService)
local LiveEvents = require(ReplicatedStorage.Constants.LiveEvents)
local Scoring = require(script.Parent.Scoring)

--| Variables
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local DuelRemote = Bridgenet.ReferenceBridge("DuelRemote")
-- song ids whose audio failed to fetch on a client (402: this experience can't use it, or the
-- asset is gone). Audio permissions are per experience, so they're skipped by every duel on
-- this server from then on.
local BrokenAudio = {} :: { [string]: boolean }
-- who couldn't fetch each song (song id → userIds): it joins BrokenAudio once
-- DuelConstants.BROKEN_AUDIO_REPORTS different players have said so
local BrokenReports = {} :: { [string]: { [number]: boolean } }

--| Types
export type Pick = {
	Picked: string?,
	Correct: boolean,
	Points: number,
	Tier: number,
	First: boolean,
	Time: number?,
}
export type RoundLog = { Song: any, Picks: { [Player]: Pick }, Owners: any?, Multiplier: number? }
export type Result = {
	Winner: Player?,
	Draw: boolean,
	Forfeit: boolean,
	Leaver: Player?,
	Scores: { [Player]: number },
	Rounds: { RoundLog },
	Stake: number,
	StakeRoll: number?,
	Mode: string,
	Solo: boolean,
	Ghost: any?, -- a ghost rival game: { Score, Won, Level, Synthetic, Rounds } (nil otherwise)
}

--| Helpers
local function key(player: Player): string
	return tostring(player.UserId)
end

-- the ghost rival in packets (scores, picks, profiles) and as a round's FirstCorrect
local GHOST_KEY = tostring(DuelConstants.GHOST_USER_ID)
local GHOST = "Ghost"

-- the duel maths lives in Scoring (tested in tests/Scoring.spec)
local rollStake = Scoring.RollStake
local streakMultiplier = Scoring.StreakMultiplier

local function profileOf(player: Player)
	local ok, data = pcall(PlayerData.Get, player)
	local xp, streak, title, tier = 0, 0, nil, nil
	if ok and data then
		xp = data.Player.XP.Get()
		streak = data.Player.Streak.Get()
		title = data.Inventory.Title.Get()
		tier = Cards.LEVELS[(data.Inventory.TitleTiers.Get() or {})[title] or 1]
	end
	return {
		Title = if title and title ~= "" then title else nil,
		TitleTier = tier, -- "Normal" / "Gold" / "Rainbow"
		UserId = player.UserId,
		Name = player.DisplayName,
		Level = (Levels.FromXP(xp)),
		Streak = streak,
		-- what this player's stake would be multiplied by if they win
		Multiplier = streakMultiplier(streak + 1),
	}
end

-- The songs of this player's groups (Albums.FavouredGroups: their bias's group and their pinned
-- cards' groups), as a list, and a lookup of song id → "Bias" / "Pinned".
local function ownedOf(player: Player): ({ any }, { [string]: string })
	local ok, data = pcall(PlayerData.Get, player)
	if not ok or not data then
		return {}, {}
	end
	local groups = Albums.FavouredGroups(data.Inventory.Cards.Get() or {}, data.Inventory.Bias.Get(), data.Inventory.Pins.Get(), Upgrades.Levels(data))
	local list, kinds = {}, {}
	for _, song in SongLibrary.GetAllSongs() do
		local kind = not song.Winter and song.Artist and groups[song.Artist] -- (seasonal songs: winter round only)
		if kind then
			table.insert(list, song)
			kinds[song.Id] = kind
		end
	end
	return list, kinds
end

local function shuffle(list: { any }): { any }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = math.random(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

--| Duels
local Duels = {}
Duels.__index = Duels
-- set by Engine/ShutdownService when the server is closing: leaving then cancels a match (no
-- result, no streak or stake change) instead of forfeiting it
Duels.Halted = false
-- Engine/ShutdownService: a server restart is close, so no new duels or ghost games start (one
-- started now could be cut off). Solo practice still starts; games already running play out.
Duels.NoNewDuels = false
Duels.StreakMultiplier = streakMultiplier
Duels.ProfileOf = profileOf -- the invite cards show the same Level / Streak

-- The ghost rival as the screens show it: always anonymous, always marked as a ghost.
function Duels.GhostProfile(record): any
	return {
		UserId = DuelConstants.GHOST_USER_ID,
		Name = DuelConstants.GHOST_NAME,
		DisplayName = DuelConstants.GHOST_NAME,
		Level = record.L or 1,
		Streak = 0,
		Multiplier = 1,
		Ghost = true,
	}
end

-- party = a Party Stage match (Engine/PartyService), nil for duels + solo:
--   { Kind = "FFA" | "Duel", Players = { Player } (setlist order), Pool = { song }? (the
--     host's custom pool, nil = every song), Boost = bool (owned songs count),
--     Multiplier = number, MultiplierText = string, Eligible = bool (pays out at all) }
-- A party match rolls its pot (PartyConstants.STAKES × Multiplier) but has no vote, any
-- number of players (each their own score),
-- and someone leaving only drops them: the rest play on while two or more are left.
function Duels.new(stage, playerA: Player?, playerB: Player?, solo: boolean?, party: any?)
	local self = setmetatable({}, Duels)

	self.Stage = stage
	self.Slots = { A = playerA, B = playerB }
	self.Players = {} :: { Player }
	self.Scores = {} :: { [Player]: number }
	self.CorrectTime = {} :: { [Player]: number } -- tie-break: total seconds to correct answers
	self.Solo = solo == true
	self.Party = party
	self.Everyone = {} :: { Player } -- everyone who started (party: leavers stay in here)
	self.Left = {} :: { [Player]: boolean }
	self.Firsts = {} :: { [Player]: number } -- rounds each player answered correctly first
	self.FailReports = {} :: { [Player]: number } -- "my clip failed" reports this game (AUDIO_FAIL_REPORTS)

	local starters = { playerA, playerB }
	if party then
		self.Slots = {}
		starters = party.Players
		for i, p in party.Players do
			self.Slots[tostring(i)] = p
		end
	end
	for _, p in starters do
		if p and not self.Scores[p] then
			table.insert(self.Players, p)
			table.insert(self.Everyone, p)
			self.Scores[p] = 0
			self.CorrectTime[p] = 0
			self.Firsts[p] = 0
			stage.Model:SetAttribute(p.Name, 0)
		end
	end

	self.Stake = 0
	self.Mode = "Song"
	self.Votes = {} :: { [Player]: string }
	self.Phase = "Intro" :: "Intro" | "Vote" | "Round" | "Reveal" | "Done"
	self.Round = 0
	self.Used = {} :: { [string]: boolean }
	-- owned songs (see DuelConstants.OWNED_WEIGHT): each player's list + lookup, whether this
	-- game boosts them, and how many rounds have played one so far
	self.OwnedSongs = {} :: { [Player]: { any } }
	self.Owned = {} :: { [Player]: { [string]: string } } -- song id → card level
	self.Boost = false
	self.OwnedRounds = 0
	self.Theme = Themes.DEFAULT -- solo: the theme picked on the queue card
	self.Rounds = {} :: { RoundLog }
	self.Current = nil :: any
	self.Sessions = {} :: { [Player]: string } -- analytics funnel id per player (set by DuelService)
	-- the first-join tutorial: fewer rounds, easy songs, no clock pressure (set by DuelService)
	self.Tutorial = false
	self.RoundCount = DuelConstants.ROUNDS -- how many rounds this game plays
	self.Cap = DuelConstants.ROUND_CAP
	self.Record = nil :: any -- { [userId] = record vs the other } (DuelService, RivalRecord)

	self.Ended = Signal.new()
	self._janitor = Janitor.new()
	self._janitor:Add(self.Ended)
	self._running = false
	self.Started = false
	-- true during the queue intermission countdown: leaving then cancels the match, no forfeit
	self.Intermission = false
	-- a duel straight after open practice's "A rival stepped up!" card: that card was the
	-- countdown, so no queue intermission (set by DuelService before Start)
	self.SkipIntermission = false
	-- open practice (Interrupt): a rival is waiting, so this solo game ends after the round
	-- it's on; HandoverBy is when that round's answer clock gets cut off
	self.Handover = false
	self.HandoverBy = nil :: number?
	-- ghost rival (SetGhost): a solo game underneath (one player on an open stage) that plays
	-- as a duel against a recorded game. Practice() is solo without one.
	self.Ghost = nil :: any
	-- the Christmas event's winter round (LiveEvents Winter.Round): which round it is (nil = none)
	-- and what the first right answer gets. Picked in Start once the game's shape is known.
	self.WinterRound = nil :: number?
	self.WinterFlakes = 0

	stage.Model:SetAttribute("Round", 0)
	return self
end

-- Turns this solo game into a ghost rival game (DuelService, before Start). The ghost plays
-- the recording's songs in order, answering on its recorded tier, time and pick.
function Duels:SetGhost(record)
	self.Ghost = {
		Record = record,
		Profile = Duels.GhostProfile(record),
		Score = 0,
		CorrectTime = 0, -- tie-break, like CorrectTime for players
		Rounds = {} :: { any }, -- per round: { Correct, Points, Picked, Tier }
	}
end

-- solo practice proper (no ghost): its own stakes, theme, no clock and no rival to beat
function Duels:Practice(): boolean
	return self.Solo and not self.Ghost
end

function Duels:_fire(packet)
	if #self.Players > 0 then
		DuelRemote:Fire(Bridgenet.Players(self.Players), packet)
	end
	-- Party Stages forward round + score packets to spectators
	if self.OnPacket then
		task.spawn(self.OnPacket, packet)
	end
end

function Duels:Start()
	if self._running or self.Started then
		return
	end
	self.Started = true
	self._running = true
	self:_setInDuel(true)

	local thread = task.spawn(function()
		if self.Party then
			self:_partyIntro() -- the lobby's countdown already happened: no intermission or vote
		elseif not self:Practice() and not self.SkipIntermission then
			self.Intermission = true
			QueueRemote:Fire(Bridgenet.Players(self.Players), { Message = "Intermission" })
			task.wait(DuelConstants.START_TIME)
			self.Intermission = false
			if not self._running then
				return
			end
		end

		if self.Party then
			-- set up in _partyIntro
		elseif self.Tutorial then
			-- no stake roll or vote: straight into 3 relaxed Song rounds
			self.RoundCount = DuelConstants.TUTORIAL_ROUNDS
			self.Cap = DuelConstants.TUTORIAL_CAP
			self.Stake = 0
			self.Mode = DuelConstants.DEFAULT_MODE
			local profiles = {}
			for slot, p in self.Slots do
				if p then
					profiles[slot] = profileOf(p)
				end
			end
			-- the round + results screens read the players from this; the client skips the
			-- stake-roll screen for a tutorial
			self:_fire({ Message = "PreDuel", Tutorial = true, Solo = true, Stake = 0, Players = profiles, Packs = { On = false, Names = {} } })
			for _, p in self.Players do
				Analytics.Funnel(p, "Tutorial", tostring(p.UserId), "Started")
			end
		else
			self:_preDuel()
		end
		if not self._running then
			return
		end
		if self.Ghost then
			-- a ghost game keeps the duel's round clock
			local me = self.Players[1]
			Analytics.Event(me, "GhostStarted", self.Ghost.Record.L or 0, if self.Ghost.Record.Synthetic then "Synthetic" else "Recorded")
		elseif self.Solo and not self.Tutorial then
			-- practice is at your own pace: no 20 s round clock, so no countdown either
			self.Cap = DuelConstants.SOLO_CAP
			local me = self.Players[1]
			Analytics.Event(me, "SoloStarted", 1, self.Theme, if self.Boost then "On" else "Off")
			Analytics.Funnel(me, "Solo", self.Sessions[me] or Analytics.SoloSession(me), "Started")
		end

		self:_pickWinterRound()

		-- Open: solo practice on a stage a rival can still step onto (the STAGE OPEN chip)
		self:_fire({ Message = "Start", Mode = self.Mode, Open = if self.Solo and self.Stage.OpenSolo then true else nil })
		task.wait(0.6)

		for round = 1, self.RoundCount do
			if self.Handover then
				break -- open practice: a rival is waiting, so no next round
			end
			self.Round = round
			self.Stage.Model:SetAttribute("Round", round)
			self:_playRound(round)
			if not self._running then
				return
			end
		end
		self:_finish(nil, false)
	end)

	self._janitor:Add(function()
		if coroutine.status(thread) ~= "dead" then
			task.cancel(thread)
		end
	end, true)
end

-- [[ Party Stage intro ]]

-- Who's playing (the round + results screens read the players from PreDuel), owned songs
-- when the host left them on, the pot roll, then straight into Song rounds. The reel shows
-- PartyConstants.STAKES already times the match multiplier (FFA size, custom pool), so the
-- number it lands on is the pot. A pool too small to pay out skips the roll.
function Duels:_partyIntro()
	local PartyConstants = require(ReplicatedStorage.Constants.PartyConstants)
	local party = self.Party
	local mult = party.Multiplier or 1
	local function pot(n: number): number
		return math.floor(n * mult + 0.5)
	end
	local reel, chips = nil, nil
	self.Stake = 0
	self.StakeRoll = 0
	if party.Eligible ~= false then
		self.StakeRoll = rollStake(PartyConstants.STAKES, PartyConstants.STAKE_WEIGHTS)
		self.Stake = pot(self.StakeRoll)
		chips = {}
		for i, n in PartyConstants.STAKES do
			chips[i] = pot(n)
		end
		reel = {}
		for i = 1, 7 do
			reel[i] = chips[math.random(1, #chips)]
		end
		reel[4] = self.Stake -- the chip the pointer lands on
	end
	self.Mode = DuelConstants.DEFAULT_MODE
	local profiles = {}
	for slot, p in self.Slots do
		profiles[slot] = profileOf(p)
	end
	self.Boost = party.Boost == true
	if self.Boost then
		for _, p in self.Players do
			local list, set = ownedOf(p)
			self.OwnedSongs[p] = list
			self.Owned[p] = set
		end
	end
	self:_fire({
		Message = "PreDuel",
		Party = true,
		Kind = party.Kind,
		Solo = false,
		Stake = self.Stake,
		Reel = reel, -- nil: no roll (nothing pays out), the client skips the screen
		Chips = chips, -- every chip the reel can show, for the spinning strip
		Multiplier = mult,
		MultiplierText = party.MultiplierText or "",
		Players = profiles,
		Packs = { On = self.Boost, Owned = {} },
		SpinTime = DuelConstants.STAKE_SPIN,
		ModeVote = false,
		VoteTime = DuelConstants.PRE_DUEL_HOLD,
	})
	if reel then
		task.wait(DuelConstants.STAKE_SPIN + DuelConstants.PRE_DUEL_HOLD + 0.25)
	end
end

-- [[ Pre-duel: stake roll + mode vote ]]

function Duels:_preDuel()
	-- solo rolls a stake too, from its own lower table; it pays out as XP instead of coins
	local stakes = if self:Practice() then DuelConstants.SOLO_STAKES else DuelConstants.STAKES
	self.Stake = rollStake(stakes, DuelConstants.STAKE_WEIGHTS)

	local reel = {}
	for i = 1, 7 do
		reel[i] = stakes[math.random(1, #stakes)]
	end
	reel[4] = self.Stake -- the chip the pointer lands on

	local profiles = {}
	for slot, p in self.Slots do
		if p then
			profiles[slot] = profileOf(p)
		end
	end
	if self.Ghost then
		-- the ghost takes the empty spot
		profiles[if profiles.A then "B" else "A"] = self.Ghost.Profile
	end

	-- owned songs: whatever a player owns comes up more often, nothing to equip. Solo can turn
	-- that off (Settings.SoloPool) or play only their groups' songs (the "My groups" theme).
	local packsInfo = { On = false, Owned = {} }
	for slot, p in self.Slots do
		if p then
			local list, set = ownedOf(p)
			self.OwnedSongs[p] = list
			self.Owned[p] = set
			if #list > 0 then
				packsInfo.Owned[slot] = #list
				packsInfo.On = true
			end
		end
	end
	-- solo: the theme from the queue card (Settings.SoloTheme)
	if self:Practice() then
		local me = self.Players[1]
		local ok, data = pcall(PlayerData.Get, me)
		local theme = if ok and data then data.Settings.SoloTheme.Get() else Themes.DEFAULT
		theme = self.Stage.Practise or theme -- PRACTISE on Binder › Songs: one group
		local mix = not (ok and data) or data.Settings.SoloPool.Get() ~= "Off"
		if theme == Themes.PACK then
			if #(self.OwnedSongs[me] or {}) < DuelConstants.ROUNDS then
				theme = Themes.DEFAULT
			end
		elseif not Themes.IsOpen(theme) then
			theme = Themes.DEFAULT
		end
		self.Theme = theme
		if not mix or theme == Themes.PACK then
			packsInfo.On = false -- "My groups" is every round already
		end
		packsInfo.Theme = Themes.Get(theme).Name
	end
	self.Boost = packsInfo.On

	self.Phase = "Vote"
	self:_fire({
		Message = "PreDuel",
		Packs = packsInfo,
		Stake = self.Stake,
		Reel = reel,
		Chips = if self:Practice() then stakes else nil, -- solo's lower table (nil: the duel strip)
		Players = profiles,
		Solo = self:Practice(),
		Ghost = if self.Ghost then true else nil, -- a ghost rival game (screens show it as a duel)
		Record = self.Record,
		SpinTime = DuelConstants.STAKE_SPIN,
		ModeVote = DuelConstants.MODE_VOTE,
		VoteTime = if DuelConstants.MODE_VOTE then DuelConstants.VOTE_TIME else DuelConstants.PRE_DUEL_HOLD,
	})

	if not DuelConstants.MODE_VOTE then
		-- no vote (Choreography isn't out yet): show the stake, then straight into Song rounds.
		task.wait(DuelConstants.STAKE_SPIN + DuelConstants.PRE_DUEL_HOLD + 0.25)
		self.Mode = DuelConstants.DEFAULT_MODE
		self.Phase = "Intro"
		return
	end

	task.wait(DuelConstants.STAKE_SPIN + DuelConstants.VOTE_TIME + 0.25)

	-- count votes: most votes wins, a draw or no votes is settled at random
	local count = { Song = 0, Choreography = 0 }
	for _, mode in self.Votes do
		count[mode] += 1
	end
	if count.Song > count.Choreography then
		self.Mode = "Song"
	elseif count.Choreography > count.Song then
		self.Mode = "Choreography"
	else
		self.Mode = DuelConstants.MODES[math.random(1, 2)]
	end

	self.Phase = "Intro"
	self:_fire({ Message = "Mode", Mode = self.Mode })
	task.wait(DuelConstants.MODE_REVEAL)
end

function Duels:_broadcastVotes()
	local votes = { Song = {}, Choreography = {} }
	for p, mode in self.Votes do
		table.insert(votes[mode], p.UserId)
	end
	self:_fire({ Message = "Votes", Votes = votes })
end

-- [[ Owned songs ]]

-- How likely `song` is this round: 1, plus (OWNED_WEIGHT[kind] - 1) for each player whose
-- groups it's from ("Bias" / "Pinned").
function Duels:_weightOf(song): number
	local w = 1
	for _, p in self.Players do
		local level = self.Owned[p] and self.Owned[p][song.Id]
		if level then
			w += (DuelConstants.OWNED_WEIGHT[level] or 1) - 1
		end
	end
	return w
end

-- [[ Rounds ]]

-- The winter round (LiveEvents Winter.Round): a real duel (1v1 or a ghost: not practice, a Party
-- Stage or the tutorial) during an event with it, once the library has its MinSongs winter
-- songs. Never the first round or the final ENCORE.
function Duels:_pickWinterRound()
	self.WinterRound = nil
	local event = LiveEvents.Current()
	local spec = event and event.Winter and event.Winter.Round
	if not spec or self.Party or self.Tutorial or self:Practice() or self.Mode ~= "Song" or self.RoundCount < 3 then
		return
	end
	if #SongLibrary.Winter() < (spec.MinSongs or 4) then
		return
	end
	self.WinterRound = math.random(2, self.RoundCount - 1)
	self.WinterFlakes = spec.Snowflakes or 0
end

-- the final round counts FINAL_ROUND_MULTIPLIER times over (not in the tutorial); the winter
-- round counts double
function Duels:_multiplier(round: number): number
	return Scoring.RoundMultiplier(round, self.RoundCount, self.Tutorial) * (if round == self.WinterRound then 2 else 1)
end

-- what each tier pays this round (+) and what a wrong answer on it costs (as a positive number)
function Duels:_roundPoints(round: number): ({ number }, { number })
	return Scoring.RoundPoints(self:_multiplier(round), self.Tutorial)
end

function Duels:_playRound(round: number)
	self.RoundNumber = round
	-- the final ENCORE round gets its own moment first: every client shows the neon sign with
	-- what's at stake for them (scores + the most this round can pay), then the round starts
	local mult = self:_multiplier(round)
	if Scoring.RoundMultiplier(round, self.RoundCount, self.Tutorial) > 1 then
		local scores = {}
		for p, s in self.Scores do
			scores[key(p)] = s
		end
		if self.Ghost then
			scores[GHOST_KEY] = self.Ghost.Score
		end
		self:_fire({
			Message = "Encore",
			Multiplier = mult,
			Scores = scores,
			-- the top tier, plus the first-correct bonus where there's a rival to beat
			Max = DuelConstants.TIER_POINTS[1] * mult + (if self:Practice() then 0 else DuelConstants.FIRST_CORRECT_BONUS * mult),
			Solo = self:Practice() or nil,
			Party = if self.Party then true else nil,
		})
		-- the scores going into the ENCORE, so a comeback can be spotted (StreetScreens)
		self.EncoreScores = table.clone(self.Scores)
		task.wait(DuelConstants.ENCORE_INTRO)
		if not self._running then
			return
		end
	elseif round == self.WinterRound then
		-- the event's winter round gets a shorter moment of its own (the WINTER ROUND sign)
		self:_fire({ Message = "Winter", Snowflakes = self.WinterFlakes })
		task.wait(DuelConstants.WINTER_INTRO)
		if not self._running then
			return
		end
	end
	-- a clip that won't load gets swapped for another song (Song mode, up to AUDIO_SWAPS times);
	-- past that the round plays on as before
	local swaps = 0
	local state, owners
	repeat
		local canSwap = self.Mode == "Song" and swaps < DuelConstants.AUDIO_SWAPS
		state, owners = self:_startRound(round, swaps > 0, canSwap)
		if not state then
			return
		end
		swaps += 1
	until not (state.Failed and canSwap)
	local song, per = state.Song, state.Per

	-- wait until everyone has guessed, the answer window closes, or the cap is hit
	while self._running do
		task.wait(0.1)
		local now = os.clock() - state.Start
		-- the ghost answers when its recording did (inside the answer window, like anyone)
		local ghost = state.Ghost
		if ghost and not ghost.Done and ghost.At and now >= ghost.At then
			if not (state.FirstGuessAt and now >= state.FirstGuessAt + DuelConstants.ANSWER_WINDOW) then
				self:_ghostGuess(state, now)
			end
		end
		-- everyone's in but the ghost: settle its recorded answer now instead of waiting it out
		-- (same result as waiting: it counts only if it lands inside the answer window and the cap)
		if ghost and not ghost.Done and state.FirstGuessAt then
			local waiting = false
			for _, info in per do
				if not info.Picked then
					waiting = true
					break
				end
			end
			if not waiting then
				local at = ghost.At
				if at and at < state.FirstGuessAt + DuelConstants.ANSWER_WINDOW and at < self.Cap then
					self:_ghostGuess(state, at)
				else
					ghost.Done = true
					ghost.Picked = nil
					ghost.Correct = false
				end
			end
		end
		local allIn = ghost == nil or ghost.Done
		for _, info in per do
			if not info.Picked then
				allIn = false
				break
			end
		end
		if allIn or now >= self.Cap then
			break
		end
		if state.FirstGuessAt and now >= state.FirstGuessAt + DuelConstants.ANSWER_WINDOW then
			break
		end
		if self.HandoverBy and os.clock() >= self.HandoverBy then
			break -- open practice: the rival waiting has waited long enough
		end
	end
	if not self._running then
		return
	end

	-- score
	self.Phase = "Reveal"
	local picks: { [Player]: Pick } = {}
	local publicPicks = {}
	local mult = self:_multiplier(round)
	for _, p in self.Players do
		local info = per[p]
		-- a wrong guess on a penalised tier costs points (Scoring.PickPoints)
		local points = Scoring.PickPoints(info.Correct, info.Picked ~= nil, info.Tier, state.FirstCorrect == p, mult, self.Tutorial)
		if info.Correct then
			if state.FirstCorrect == p then
				self.Firsts[p] = (self.Firsts[p] or 0) + 1
			end
			self.CorrectTime[p] += info.Time or 0
		end
		self.Scores[p] += points
		self.Stage.Model:SetAttribute(p.Name, self.Scores[p])
		picks[p] = {
			Picked = info.Picked,
			Correct = info.Correct,
			Points = points,
			Tier = info.Tier,
			First = state.FirstCorrect == p,
			Time = info.Time,
		}
		local picked = info.Picked and SongLibrary.GetById(info.Picked)
		publicPicks[key(p)] = {
			Picked = picked and SongLibrary.Public(picked) or nil,
			Correct = info.Correct,
			Points = points,
			Tier = info.Tier,
			First = state.FirstCorrect == p,
		}
	end
	local ghost = state.Ghost
	if ghost then
		local answered = ghost.Done and ghost.Picked ~= nil
		local correct = answered and ghost.Correct
		local points = Scoring.PickPoints(correct, answered, ghost.Tier, state.FirstCorrect == GHOST, mult, false)
		local g = self.Ghost
		g.Score += points
		if correct then
			g.CorrectTime += ghost.Time or 0
		end
		g.Rounds[round] = { Correct = correct, Points = points, Picked = answered, Tier = ghost.Tier }
		local picked = answered and SongLibrary.GetById(ghost.Picked)
		publicPicks[GHOST_KEY] = {
			Picked = picked and SongLibrary.Public(picked) or nil,
			Correct = correct,
			Points = points,
			Tier = ghost.Tier,
			First = state.FirstCorrect == GHOST,
		}
	end
	local flakes = self:_winterRewards(round, song, picks, state.FirstCorrect)
	table.insert(self.Rounds, { Song = song, Picks = picks, Owners = owners, Multiplier = self:_multiplier(round) })
	self:_logRound(round, song, picks, owners)
	self:_recordMastery(song, picks)

	local scores = {}
	for p, s in self.Scores do
		scores[key(p)] = s
	end
	if self.Ghost then
		scores[GHOST_KEY] = self.Ghost.Score
	end
	local left = nil
	if self.Party then
		left = {}
		for p in self.Left do
			table.insert(left, p.UserId)
		end
	end
	-- the next round's song, picked now so every client can load its clip during this reveal
	-- (the round waits up to LOAD_TIMEOUT for clips otherwise). Song mode only, and not when
	-- open practice is handing the stage over after this round.
	local nextClip = nil
	if round < self.RoundCount and self.Mode == "Song" and not self.Handover then
		local nextSong = self:_pickSong(round + 1, false)
		self.NextPick = { Round = round + 1, Song = nextSong }
		nextClip = SongLibrary.Clip(nextSong)
	end
	self:_fire({
		Message = "RoundEnd",
		Left = left,
		Round = round,
		Answer = SongLibrary.Public(song),
		Picks = publicPicks,
		Scores = scores,
		Next = if round < self.RoundCount then self:_revealTime(round) else 0,
		Tutorial = self.Tutorial or nil,
		Multiplier = self:_multiplier(round),
		Winter = if round == self.WinterRound then true else nil,
		WinterFlakes = flakes, -- userId → Snowflakes the winter round paid them
		NextClip = nextClip, -- the next round's clip, to preload during the reveal (nil: none)
	})
	task.wait(self:_revealTime(round))
	self.Current = nil
end

-- Picks round `round`'s song and marks it used. `swapped`: the last song's clip wouldn't load
-- (a ghost then takes any song, not its recording's). Called for the next round during a
-- reveal too (_playRound), so its clip can preload while the answer plays.
function Duels:_pickSong(round: number, swapped: boolean)
	for id in BrokenAudio do
		self.Used[id] = true -- every picker skips used songs
	end
	local song
	local winter = round == self.WinterRound
	local winterPool = nil
	if winter then
		-- the winter round: a winter song (the ghost answers it like a swapped-in song)
		winterPool = {}
		for _, s in SongLibrary.Winter() do
			if not self.Used[s.Id] then
				table.insert(winterPool, s)
			end
		end
		song = SongLibrary.Pick(winterPool)
	end
	-- a ghost replays its recording's songs in order (a swapped-out clip takes any song)
	local ghostRound = self.Ghost and self.Ghost.Record.R[round]
	if ghostRound and not swapped and not song then
		local s = SongLibrary.GetById(ghostRound.Id)
		if s and not s.Winter and not self.Used[s.Id] then -- (seasonal songs: winter round only)
			song = s
		end
	end
	if not song and self.Tutorial then
		-- well-known songs, in a random order
		local pool = {}
		for _, id in DuelConstants.TUTORIAL_SONGS do
			local s = SongLibrary.GetById(id)
			if s and not self.Used[s.Id] then
				table.insert(pool, s)
			end
		end
		song = SongLibrary.Pick(pool)
	end
	-- owned songs are likelier until OWNED_ROUNDS_MAX rounds have played one
	local weight = if self.Boost and not self.Tutorial and self.OwnedRounds < DuelConstants.OWNED_ROUNDS_MAX
		then function(s)
			return self:_weightOf(s)
		end
		else nil
	local onlyMine = self.Solo and self.Theme == Themes.PACK
	local partyPool = self.Party and self.Party.Pool
	if not song and partyPool then
		-- the host's custom pool: every round from it (the same pool for everyone)
		local pool = {}
		for _, s in partyPool do
			if not self.Used[s.Id] then
				table.insert(pool, s)
			end
		end
		song = SongLibrary.Pick(pool, weight)
	end
	if not song and onlyMine then
		-- "My groups": every round from the player's groups
		local pool = {}
		for _, s in self.OwnedSongs[self.Players[1]] or {} do
			if not self.Used[s.Id] then
				table.insert(pool, s)
			end
		end
		song = SongLibrary.Pick(pool)
	end
	if not song and not self.Solo then
		-- duels spread across the generations: each round takes the next generation from
		-- a shuffled bag (refilled when empty), so 7 rounds cover every gen at least once
		if not self.GenBag or #self.GenBag == 0 then
			self.GenBag = shuffle(SongLibrary.Generations())
		end
		song = SongLibrary.GetRandomSongOfGeneration(table.remove(self.GenBag), self.Used, weight)
	end
	song = song or (self.Solo and Themes.RandomSong(self.Theme, self.Used, weight)) or SongLibrary.GetRandomSong(self.Used, weight)
	self.Used[song.Id] = true
	return song
end

-- Picks the round's song (or takes the one picked during the last reveal, whose clip players
-- have been preloading), sends it and waits for everyone's clip to load. Returns the round
-- state (nil if the duel stopped). If a clip failed and `canSwap`, returns before RoundGo so
-- _playRound can try another song; otherwise the round clock starts here.
function Duels:_startRound(round: number, swapped: boolean, canSwap: boolean)
	local pre = self.NextPick
	self.NextPick = nil
	local song = if pre and pre.Round == round and not swapped then pre.Song else self:_pickSong(round, swapped)
	local winter = round == self.WinterRound
	local ghostRound = self.Ghost and self.Ghost.Record.R[round]
	local onlyMine = self.Solo and self.Theme == Themes.PACK
	local partyPool = self.Party and self.Party.Pool

	-- whose group it is: they get the "♪ YOUR GROUP" tag, and +OWNED_XP for guessing it in a duel
	local owners = {} :: { [Player]: boolean }
	local ownedTag = nil
	if not self.Tutorial and not onlyMine then
		local list = {}
		for _, p in self.Players do
			if self.Owned[p] and self.Owned[p][song.Id] then
				owners[p] = true
				table.insert(list, { UserId = p.UserId, Name = p.DisplayName, Tier = self.Owned[p][song.Id] })
			end
		end
		if #list > 0 then
			self.OwnedRounds += 1
			ownedTag = { Owners = list, XP = if self:Practice() then nil else DuelConstants.OWNED_XP }
		end
	end

	local options = { song }
	-- a themed solo game keeps its options in the theme ("Pack" answers use the whole library)
	local within = if winter then SongLibrary.Winter()
		elseif self:Practice() and self.Theme ~= Themes.DEFAULT and self.Theme ~= Themes.PACK
		then Themes.SongsFor(self.Theme)
		else partyPool
	-- the ghost's recorded wrong pick has to be one of the options it can pick
	local exact = ghostRound ~= nil and ghostRound.Id == song.Id
	local forced = exact and not ghostRound.Ok and ghostRound.Pick and SongLibrary.GetById(ghostRound.Pick) or nil
	if forced and forced.Id ~= song.Id then
		table.insert(options, forced)
	else
		forced = nil
	end
	for _, s in SongLibrary.GetWrongOptions(song, 3, within) do
		if #options >= 4 then
			break
		end
		if not forced or s.Id ~= forced.Id then
			table.insert(options, s)
		end
	end
	for i = #options, 2, -1 do
		local j = math.random(1, i)
		options[i], options[j] = options[j], options[i]
	end
	local publicOptions = {}
	for i, s in options do
		publicOptions[i] = SongLibrary.Public(s)
	end

	local per = {}
	for _, p in self.Players do
		per[p] = { Tier = 1, Picked = nil, Correct = false, Time = nil }
	end
	self.Attempt = (self.Attempt or 0) + 1
	local state = {
		Song = song,
		Per = per,
		Attempt = self.Attempt, -- a late "Loaded" from a swapped-out song doesn't count
		Failed = false, -- every player's clip failed to load (set once they've all reported)
		FailedBy = {} :: { [Player]: string }, -- whose clip failed, and why
		Loaded = {} :: { [Player]: boolean },
		Start = os.clock(),
		FirstGuessAt = nil :: number?,
		FirstCorrect = nil :: any, -- a Player, or GHOST
		Ghost = nil :: any, -- the ghost's answer this round (ghostAnswer)
	}
	if self.Ghost then
		state.Ghost = self:_ghostAnswer(ghostRound, song, forced, options)
	end
	self.Current = state
	self.Phase = "Loading" -- no guessing until everyone's clip has loaded

	local pays, costs = self:_roundPoints(round)
	self:_fire({
		Message = "Round",
		Round = round,
		Attempt = state.Attempt,
		Swapped = swapped or nil, -- the last song's clip wouldn't load
		Rounds = self.RoundCount,
		Tutorial = self.Tutorial or nil,
		Mode = self.Mode,
		Tiers = DuelConstants.TIERS[self.Mode],
		Points = pays,
		Penalty = costs, -- tier → points a wrong answer loses
		Multiplier = self:_multiplier(round), -- 2 on the final ENCORE round
		Options = publicOptions,
		Cap = self.Cap,
		OwnedTag = ownedTag,
		-- the winter round: the client shows its banner (double points, Snowflakes for first)
		Winter = if winter then { Snowflakes = self.WinterFlakes } else nil,
		Theme = if self:Practice() and self.Theme ~= Themes.DEFAULT and self.Theme ~= Themes.PACK
			then Themes.Get(self.Theme).Name
			else nil,
		-- the client has to play the clip locally, so it gets this round's clip assets (only
		-- this one: the library's audio ids stay on the server, see ServerScriptService.Songs)
		Clip = SongLibrary.Clip(song),
	})

	-- the clock only starts once every player's clip has loaded (or LOAD_TIMEOUT passes),
	-- so a slow download doesn't eat into anyone's time
	local loadDeadline = os.clock() + DuelConstants.LOAD_TIMEOUT
	while self._running and os.clock() < loadDeadline do
		local all = true
		for _, p in self.Players do
			if p.Parent and not state.Loaded[p] then
				all = false
				break
			end
		end
		if all then
			state.Failed = self:_allFailed(state)
			break
		end
		task.wait(0.1)
	end
	if not self._running then
		return nil
	end
	if state.Failed and canSwap then
		return state, owners
	end
	state.Start = os.clock()
	self.Phase = "Round"
	self:_fire({ Message = "RoundGo", Round = round, Cap = self.Cap, Tutorial = self.Tutorial or nil })

	return state, owners
end

-- A clip is broken (worth swapping the song for) only if it failed for every player still here.
-- One player's report is their connection, or them trying to reroll a song they don't know.
function Duels:_allFailed(state): boolean
	local any = false
	for _, p in self.Players do
		if p.Parent then
			if not state.FailedBy[p] then
				return false
			end
			any = true
		end
	end
	return any
end

function Duels:_revealTime(round: number): number
	return DuelConstants.REVEAL_TIME + (if self.Tutorial and round == 1 then DuelConstants.TUTORIAL_REVEAL_EXTRA else 0)
end

-- [[ Analytics: one RoundResult per player, plus funnel steps ]]

local FUNNEL_ROUNDS = { Duel = { [1] = "Round1", [4] = "Round4", [7] = "Round7" }, Solo = { [1] = "Round1", [7] = "Round7" } }

-- [[ Winter songs: the Christmas event's guessing missions + the winter round's Snowflakes ]]

-- Counts every right answer on a winter song (any game: duels, practice, Party Stages) for the
-- event's missions (WinterCorrect, WinterTop on the first clip), and pays the winter round's
-- Snowflakes to whoever got it right first (WinterRounds). Returns userId → Snowflakes paid.
function Duels:_winterRewards(round: number, song, picks: { [Player]: Pick }, first: any): { [string]: number }?
	local event = LiveEvents.Current()
	if not event or type(song) ~= "table" or not song.Winter then
		return nil
	end
	local paid = nil
	for p, pick in picks do
		if typeof(p) ~= "Instance" or not p:IsA("Player") or not p.Parent or not pick.Correct then
			continue
		end
		local stats = { WinterCorrect = 1, WinterTop = if pick.Tier == 1 then 1 else nil }
		if round == self.WinterRound and first == p then
			stats.WinterRounds = 1
			local data = PlayerData.Get(p)
			if data and self.WinterFlakes > 0 then
				EventService.Settle(p)
				if data.Events.Id.Get() == event.Id then
					PlayerData.Batch(p, function()
						data.Events.Currency.Increment(self.WinterFlakes)
					end)
					paid = paid or {}
					paid[key(p)] = self.WinterFlakes
					Analytics.Economy(p, "Source", "EventCurrency", self.WinterFlakes, data.Events.Currency.Get(), "WinterRound", "WinterRound")
				end
			end
		end
		task.spawn(EventService.Record, p, stats)
	end
	return paid
end

-- [[ Mastery: every Song-mode round counts towards knowing that song (Modules/Library/Mastery) ]]

function Duels:_recordMastery(song, picks: { [Player]: Pick })
	if self.Mode ~= "Song" or type(song) ~= "table" or type(song.Id) ~= "string" then
		return
	end
	for p, pick in picks do
		if typeof(p) ~= "Instance" or not p:IsA("Player") or not p.Parent then
			continue
		end
		local data = PlayerData.Get(p)
		if data then
			local slot = data.Inventory.Mastery[song.Id]
			local before = slot.Get()
			local after = Mastery.Record(before, pick.Correct == true, pick.Tier or 5)
			slot.Set(after)
			local from, to = Mastery.Stars(before), Mastery.Stars(after)
			if to > from then
				Analytics.Event(p, "SongStar", to, song.Id) -- (badge rungs: Engine/LadderService watches Mastery)
			end
		end
	end
end

function Duels:_logRound(round: number, song, picks: { [Player]: Pick }, owners: { [Player]: boolean })
	local funnel = if self:Practice() or self.Tutorial then "Solo" else "Duel" -- (a ghost game is a duel here)
	for p, pick in picks do
		local result = if pick.Correct then "Correct" elseif pick.Picked then "Wrong" else "NoAnswer"
		Analytics.Event(p, "RoundResult", pick.Time or 0, song.Id, result, `Tier{pick.Tier}`)
		if pick.Picked then
			Analytics.Onboarding(p, "AnsweredRound")
		end
		if next(owners) then
			Analytics.Event(p, "OwnedRound", 1, if owners[p] then "Mine" else "Rival")
		end
		local step = FUNNEL_ROUNDS[funnel][round]
		if step and self.Sessions[p] then
			Analytics.Funnel(p, funnel, self.Sessions[p], step)
		end
	end
end

-- [[ Player actions, routed from DuelService ]]

function Duels:Action(player: Player, packet)
	if not self._running or type(packet) ~= "table" then
		return
	end
	local action = packet.Action

	if action == "Vote" and self.Phase == "Vote" and DuelConstants.MODE_VOTE then
		if packet.Mode == "Song" or packet.Mode == "Choreography" then
			self.Votes[player] = packet.Mode
			self:_broadcastVotes()
		end
	elseif action == "Loaded" and self.Phase == "Loading" then
		local state = self.Current
		if state and state.Per[player] and not state.Loaded[player] and packet.Round == self.RoundNumber and packet.Attempt == state.Attempt then
			state.Loaded[player] = true
			local failed = packet.Failed
			if failed == "FetchFailed" or failed == "NotLoaded" then
				-- believed AUDIO_FAIL_REPORTS times a game; the song is only swapped if it failed
				-- for everyone (_allFailed)
				local reports = (self.FailReports[player] or 0) + 1
				self.FailReports[player] = reports
				if reports <= DuelConstants.AUDIO_FAIL_REPORTS then
					state.FailedBy[player] = failed
					-- a fetch failure (402 / gone) is the asset, not the player's connection: once
					-- enough different players have hit it, every duel on this server skips it
					if failed == "FetchFailed" then
						local id = state.Song.Id
						local by = BrokenReports[id] or {}
						BrokenReports[id] = by
						by[player.UserId] = true
						local count = 0
						for _ in by do
							count += 1
						end
						if count >= DuelConstants.BROKEN_AUDIO_REPORTS then
							BrokenAudio[id] = true
						end
					end
				end
				warn(`[Duels] {state.Song.Id} didn't load for {player.Name} ({failed}, report {reports} this game)`)
			end
		end
	elseif action == "Unlock" and self.Phase == "Round" then
		local info = self.Current and self.Current.Per[player]
		local tier = tonumber(packet.Tier)
		-- tiers only go up, and not after guessing
		if info and not info.Picked and tier and tier > info.Tier and tier <= #DuelConstants.TIER_POINTS then
			info.Tier = math.floor(tier)
		end
	elseif action == "Guess" and self.Phase == "Round" then
		local state = self.Current
		local info = state and state.Per[player]
		if not info or info.Picked or type(packet.Id) ~= "string" then
			return
		end
		local now = os.clock() - state.Start
		info.Picked = packet.Id
		info.Correct = packet.Id == state.Song.Id
		info.Time = now
		if info.Correct and not state.FirstCorrect and not self:Practice() then
			state.FirstCorrect = player
		end
		if self.Party then
			-- the FFA scoreboard marks each player as they answer
			self:_fire({ Message = "PlayerAnswered", UserId = player.UserId })
		end
		if not state.FirstGuessAt then
			state.FirstGuessAt = now
			local left = math.min(DuelConstants.ANSWER_WINDOW, self.Cap - now)
			for _, other in self.Players do
				if other ~= player then
					DuelRemote:Fire(other, { Message = "RivalAnswered", Seconds = left })
				end
			end
		end
	end
end

-- [[ Ghost rival ]]

-- What the ghost does this round: answer at its recorded time, on its recorded tier, with its
-- recorded pick. On a swapped-in song (its clip wouldn't load) it keeps the tier and time, and
-- is right if it was right on the original (a miss picks one of this round's wrong options).
function Duels:_ghostAnswer(ghostRound, song, forced, options): any
	local answer = { Tier = 1, At = nil, Picked = nil, Correct = false, Done = true, Time = nil }
	if not ghostRound then
		return answer
	end
	answer.Tier = math.clamp(math.floor(tonumber(ghostRound.Tier) or 1), 1, #DuelConstants.TIER_POINTS)
	if type(ghostRound.Time) ~= "number" then
		return answer -- it never answered this round
	end
	answer.At = ghostRound.Time
	answer.Done = false
	if ghostRound.Ok then
		answer.Picked = song.Id
		answer.Correct = true
	elseif forced then
		answer.Picked = forced.Id
	else
		local wrong = {}
		for _, s in options do
			if s.Id ~= song.Id then
				table.insert(wrong, s)
			end
		end
		answer.Picked = if #wrong > 0 then wrong[math.random(1, #wrong)].Id else nil
		answer.Done = answer.Picked == nil
	end
	return answer
end

-- The ghost's guess lands: first correct, and the "rival answered" clock, as for a player.
function Duels:_ghostGuess(state, now: number)
	local ghost = state.Ghost
	ghost.Done = true
	ghost.Time = now
	if ghost.Correct and not state.FirstCorrect then
		state.FirstCorrect = GHOST
	end
	if not state.FirstGuessAt then
		state.FirstGuessAt = now
		local left = math.min(DuelConstants.ANSWER_WINDOW, self.Cap - now)
		for _, p in self.Players do
			DuelRemote:Fire(p, { Message = "RivalAnswered", Seconds = left })
		end
	end
end

-- [[ End ]]

function Duels:Forfeit(player: Player)
	if not self._running then
		return
	end
	if Duels.Halted then
		self:Destroy() -- the server is closing: nobody wins or loses this one
		return
	end
	if self.Party then
		-- a party match plays on without them while 2+ are left; they score 0 from here and
		-- are paid nothing (PartyService)
		local i = table.find(self.Players, player)
		if not i then
			return
		end
		table.remove(self.Players, i)
		self.Left[player] = true
		if player.Parent then
			player:SetAttribute("InDuel", nil)
		end
		if self.Current then
			self.Current.Per[player] = nil
			self.Current.Loaded[player] = nil
		end
		if #self.Players < 2 then
			self:_finish(self.Players[1], true, player)
		end
		return
	end
	local winner = if self.Slots.A == player then self.Slots.B else self.Slots.A
	self:_finish(winner, true, player)
end

-- [[ Open practice ]]

-- Solo practice on an open stage (Settings.SoloOpen): a rival stepped on. The round being
-- played gets at most SOLO_HANDOVER more seconds to answer and plays its reveal, then the
-- game ends there instead of starting the next round (DuelService hands the stage over).
-- Returns about how many seconds that leaves, for the rival's progress bar.
function Duels:Interrupt(): number
	if not self.Solo or self.Tutorial or not self._running then
		return 0
	end
	if not self.Handover then
		self.Handover = true
		self.HandoverBy = os.clock() + DuelConstants.SOLO_HANDOVER
	end
	local left = DuelConstants.REVEAL_TIME
	if self.Phase == "Round" or self.Phase == "Loading" then
		left += math.max(0, self.HandoverBy - os.clock())
	elseif self.Phase ~= "Reveal" then
		left = DuelConstants.PRE_DUEL_HOLD -- still on the stake chips: ends before round 1
	end
	return math.ceil(left)
end

-- The rival who was waiting stepped off before the round ended: practice carries on.
function Duels:CancelInterrupt()
	self.Handover = false
	self.HandoverBy = nil
end

-- Party: everyone who started, best first: players still in by points, then total seconds
-- to their correct answers (faster wins a tie), then whoever left (last).
function Duels:Placement(): { Player }
	local list = table.clone(self.Everyone)
	local function placing(p: Player): Scoring.Placing
		return { Left = self.Left[p] == true, Score = self.Scores[p] or 0, Time = self.CorrectTime[p] or 0, UserId = p.UserId }
	end
	table.sort(list, function(a, b)
		return Scoring.PlacedBefore(placing(a), placing(b))
	end)
	return list
end

-- "InDuel" player attribute: lobby name tags hide while it's set.
function Duels:_setInDuel(on: boolean)
	for _, p in self.Players do
		if p.Parent then
			p:SetAttribute("InDuel", if on then true else nil)
		end
	end
end

function Duels:_finish(winner: Player?, forfeit: boolean, leaver: Player?)
	if not self._running then
		return
	end
	self._running = false
	self.Phase = "Done"
	self:_setInDuel(false)

	local draw = false
	local placement = nil
	local ghostWon = false
	if self.Party then
		placement = self:Placement()
		winner = winner or placement[1]
	elseif self.Ghost and not forfeit then
		-- against the ghost: same rules as a 1v1 (Scoring.Decide), the player as "A"
		local me = self.Players[1]
		local outcome = Scoring.Decide(self.Scores[me] or 0, self.Ghost.Score, self.CorrectTime[me] or 0, self.Ghost.CorrectTime)
		if outcome == "Draw" then
			draw = true
		elseif outcome == "A" then
			winner = me
		else
			ghostWon = true
		end
	elseif not winner and not self.Solo and self.Slots.A and self.Slots.B then
		local a, b = self.Slots.A, self.Slots.B
		-- more points wins; a tie on points goes to the faster correct answers (Scoring.Decide)
		local outcome = Scoring.Decide(self.Scores[a], self.Scores[b], self.CorrectTime[a], self.CorrectTime[b])
		if outcome == "Draw" then
			draw = true
		else
			winner = if outcome == "A" then a else b
		end
	end

	local result: Result = {
		Winner = winner,
		Draw = draw,
		Forfeit = forfeit,
		Leaver = leaver,
		Scores = self.Scores,
		EncoreScores = self.EncoreScores, -- scores before the final ENCORE round (nil if it never came)
		Rounds = self.Rounds,
		Stake = self.Stake,
		StakeRoll = self.StakeRoll, -- party: the rolled amount before the multiplier
		Mode = self.Mode,
		Solo = self.Solo,
		-- open practice ended early for a rival: Interrupted = fewer rounds than a full game
		-- (no Solo Best, not counted as a game), HandOver = a rival is waiting for the stage
		HandOver = if self.Handover then true else nil,
		Interrupted = if self.Handover and #self.Rounds < self.RoundCount then true else nil,
		Packs = self.Boost == true,
		Tutorial = self.Tutorial,
		Sessions = self.Sessions,
		-- party matches: placement (best first), who left, rounds answered first
		Party = self.Party,
		Placement = placement,
		Left = self.Left,
		Firsts = self.Firsts,
		Everyone = self.Everyone,
		Ghost = if self.Ghost
			then {
				Score = self.Ghost.Score,
				Won = ghostWon,
				Level = self.Ghost.Record.L,
				Synthetic = self.Ghost.Record.Synthetic == true,
				Rounds = self.Ghost.Rounds,
			}
			else nil,
	}

	-- deferred: the listener destroys this duel, which cancels the round thread
	task.defer(function()
		self.Ended:Fire(result)
	end)
end

function Duels:Destroy()
	self._running = false
	self:_setInDuel(false)
	self._janitor:Destroy()
end

return Duels
