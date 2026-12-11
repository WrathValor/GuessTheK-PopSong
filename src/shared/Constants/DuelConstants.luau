-- Duel tuning. Values follow the design doc (Rounds and Scoring / Stakes, Streaks and Progression)
-- and are starting points to tune from playtests.
return table.freeze({
	-- queue / pre-duel
	START_TIME = 5, -- queue intermission before the pre-duel screen (either player can Cancel during it)
	STAKE_SPIN = 2.5, -- stake reel spin on the pre-duel screen
	-- mode vote (Song / Choreography). Off until Choreography ships: every duel is Song and
	-- the pre-duel screen is just the stake roll (+ duel pack info), held for PRE_DUEL_HOLD.
	MODE_VOTE = false,
	DEFAULT_MODE = "Song",
	PRE_DUEL_HOLD = 3, -- with no vote: seconds the rolled stake stays up before round 1
	VOTE_TIME = 5, -- mode vote window
	MODE_REVEAL = 1.5, -- pause on the chosen mode before round 1

	-- rounds
	ROUNDS = 7,
	ROUND_CAP = 20, -- a round never lasts longer than this
	SOLO_CAP = 180, -- solo practice has no clock: this only ends a round someone walked away from
	-- Rapid Fire (design board "92b · Rapid Fire v3", Engine/RapidService): solo and off the
	-- stages, songs back to back against a clock that starts at CLOCK seconds and only runs
	-- down. Each song plays from its usual start until you answer. A right answer adds time by
	-- how fast it was (TIME_BONUS: answered within s seconds → +t; slower → +SLOW), a wrong one
	-- takes WRONG seconds and ends the streak. 0 ends the run. Right answers pay COINS by the
	-- streak they make (first row whose streak it reaches), at full rate up to DAILY_FULL coins
	-- a UTC day, OVER_SCALE of it after. The server sends BATCH songs at a time (more once
	-- REFILL_AT are left) and stops the clock for GAP seconds after each answer while the
	-- client shows it. MAX_SONGS only stops a run that never ends.
	RAPID = table.freeze({
		CLOCK = 30,
		WRONG = 3,
		TIME_BONUS = table.freeze({ { 1, 5 }, { 2, 4 }, { 3, 3 }, { 5, 2 } }),
		SLOW = 1,
		BATCH = 6,
		REFILL_AT = 3,
		GAP = 0.8,
		READY_TIMEOUT = 10,
		MAX_SONGS = 250,
		-- a clip the client can't load (402 / gone / never loads) is swapped for another song:
		-- always while it's still loading ahead, and at most SWAPS times a run for the song
		-- already playing (Rapid Fire and Encore Run). A song BROKEN_AUDIO_REPORTS
		-- different players couldn't fetch is left out of every run on the server after that.
		SWAPS = 8,
		COINS = table.freeze({ { 20, 5 }, { 10, 4 }, { 5, 3 }, { 1, 2 } }), -- (was 1 / 2 / 3 / 4 until 2 Dec 2026)
		DAILY_FULL = 3000, -- (was 1500 until 2 Dec 2026)
		OVER_SCALE = 0.25,
		-- XP: XP_CORRECT a right answer, at full rate up to XP_DAILY_FULL XP a UTC day, OVER_SCALE of
		-- it after (Scoring.RapidXP). (7 Dec 2026, economy audit: uncapped, Rapid paid ~6,000 XP an
		-- hour, 4× duels, and was the fastest way to level 100.) 1,500 ≈ an hour of duels' XP.
		XP_DAILY_FULL = 1500,
	}),
	-- Encore Run (design boards "127 · Encore Run", "127b · run over"; Engine/RapidService's
	-- "Encore" mode, client EncoreController): an endless run down a copy of the high street. A clip
	-- plays, four gates ahead carry song titles, you switch lanes into the right one. No clock:
	-- a wrong gate costs one of HEARTS hearts, the last one ends the run. Each right answer pays
	-- like Rapid Fire (RAPID.COINS by the combo, under the same daily coin and XP caps, shared with
	-- Rapid Fire). The run escalates with right answers (LEVELS, the last row reached:
	-- { from right answers, clip seconds, seconds from one gate to the next, run speed in studs a
	-- second }). The server sends songs RAPID.BATCH at a time like Rapid Fire; a run with no gate
	-- passed for IDLE seconds ends (walked away). The score is gates cleared (right answers).
	ENCORE = table.freeze({
		HEARTS = 3,
		LEVELS = table.freeze({
			table.freeze({ 0, 2, 4.2, 26 }),
			table.freeze({ 5, 1.5, 3.7, 30 }),
			table.freeze({ 12, 1, 3.2, 34 }),
			table.freeze({ 20, 0.75, 2.8, 38 }),
			table.freeze({ 30, 0.5, 2.5, 42 }),
		}),
		IDLE = 20,
	}),
	-- Encore races (Engine/RaceService; PLAY › Casual › Encore Race and PLAY › Ranked › Ranked
	-- Encore): up to SIZE runners on the same GATES songs, each on their own Encore run. A race
	-- starts as soon as SIZE are found, or with at least MIN once the longest waiter has waited
	-- FILL_AFTER seconds; nobody after MAX_WAIT seconds stops the search. A group of just MIN at
	-- FILL_AFTER waits up to HOLD_FOR_MORE seconds more while a runner who could join it is still
	-- searching on this server (never past MAX_WAIT). Ranked races only put
	-- together runners whose Encore SP is within WINDOW (+ WIDEN a second of waiting). The race
	-- shows who's in for COUNTDOWN seconds before the runs start. Places: gates cleared, then
	-- the least time answering; leaving counts as last. A race longer than MAX_TIME seconds is
	-- called where it stands.
	RACE = table.freeze({
		SIZE = 4,
		MIN = 2,
		FILL_AFTER = 35, -- was 20: races of 2 were the norm; wait longer to fill to 4 (Dec 2026)
		HOLD_FOR_MORE = 5,
		MAX_WAIT = 120,
		WINDOW = 150,
		WIDEN = 10,
		COUNTDOWN = 5,
		GATES = 40,
		MAX_TIME = 360,
	}),
	-- global matchmaking (Engine/GlobalQueue, design boards "134a–c"): duel and race searches
	-- that reach every server. With the player's GLOBAL MATCHMAKING switch (Settings.GlobalMatch)
	-- on, a search joins the global queue straight away; off, only after AFTER seconds without a
	-- match here. A match across servers sends everyone in it to a new private server: MOVE_IN
	-- seconds of "moving you there" first (STAY cancels), then the game starts once all of them
	-- are in, or after ARRIVE_WAIT with whoever made it (MIN 2). EVERY: how often a server checks
	-- the queue; TICKET_TTL: a ticket not renewed for this long (its server's gone) drops out.
	GLOBAL = table.freeze({
		AFTER = 15,
		EVERY = 3,
		TICKET_TTL = 30,
		MATCH_TTL = 300,
		CLAIM_STALE = 20,
		MOVE_IN = 3,
		ARRIVE_WAIT = 25,
	}),
	LOAD_TIMEOUT = 8, -- longest the round clock waits for players' clips to load
	AUDIO_SWAPS = 2, -- Song mode: a clip that won't load (402 / missing) is swapped for another song, at most this many times a round
	-- a clip only counts as broken when every player in the round says theirs failed, so one
	-- player can't reroll a song they don't know. Each player's "mine failed" is believed this
	-- many times a game; past that they're treated as loaded.
	AUDIO_FAIL_REPORTS = 3,
	-- a song is skipped by the whole server once this many different players couldn't fetch it
	-- (one player alone can't take songs out of everyone's pool)
	BROKEN_AUDIO_REPORTS = 2,
	ANSWER_WINDOW = 10, -- after the first guess, everyone else has this long
	REVEAL_TIME = 5, -- seconds the answer + song play between rounds
	FIRST_CORRECT_BONUS = 1,

	-- snippet ladders (seconds of clip unlocked per tier), one per mode
	TIERS = table.freeze({
		Song = table.freeze({ 0.1, 0.5, 2, 8, 15 }),
		Choreography = table.freeze({ 0.5, 1, 3, 8, 15 }),
	}),
	-- points for a right answer by tier. Flat at the top on purpose: the 0.1 s tier used to pay
	-- 10 (twice the 2 s tier), so a blind tap beat knowing the song and one lucky round decided
	-- the game. Blind guessing at 0.1 s now averages 1.5 (¼ × 6), under knowing it at 8 s.
	TIER_POINTS = table.freeze({ 6, 5, 4, 2, 1 }),
	-- a wrong answer on these tiers costs points (tier → points lost, e.g. { [1] = 2, [2] = 2 }).
	-- Off: wrong answers score 0, so scores never go below 0. The round UI only shows a cost
	-- ("−2 if wrong") for tiers listed here. Never in the tutorial.
	WRONG_PENALTY = table.freeze({}),
	-- the last round ("ENCORE") counts this many times over, penalties included, so a game isn't
	-- decided before it ends. Not in the tutorial.
	FINAL_ROUND_MULTIPLIER = 2,
	-- seconds the ENCORE sign (GameController/EncoreBanner) holds the stage before the final
	-- round's clip starts loading
	ENCORE_INTRO = 3.4,
	WINTER_INTRO = 2.4, -- the WINTER ROUND sign before the event's Christmas round (GameController/WinterIntro)
	MODES = table.freeze({ "Song", "Choreography" }),

	-- stake roll: 60-260 coins, weighted to the low end (averages ~104). Doubled from 30-130 on
	-- 1 Dec 2026 when pack odds got harder: ~1 gen pack an hour of play was too slow.
	STAKES = table.freeze({ 60, 80, 100, 140, 180, 260 }),
	STAKE_WEIGHTS = table.freeze({ 30, 25, 18, 12, 10, 5 }),
	-- solo practice's stake (paid as XP, a seventh per right answer): about two thirds of a
	-- duel's (averages ~34), so duels stay the better way to level. Same weights.
	SOLO_STAKES = table.freeze({ 20, 25, 35, 45, 60, 90 }),
	-- open practice (Settings.SoloOpen): a rival stepped onto your stage mid-practice. The round
	-- you're on gets at most SOLO_HANDOVER more seconds to answer, plays its reveal, then the
	-- "A rival stepped up!" card counts HANDOVER_COUNT seconds into the duel (no queue
	-- intermission: the card is it)
	SOLO_HANDOVER = 15,
	HANDOVER_COUNT = 3,

	-- rewards
	XP_CORRECT = 10,
	XP_WIN = 50,
	XP_LOSE = 20,
	LOSER_COINS = 25, -- (was 10 until 1 Dec 2026)
	-- coins for every right answer, win or lose (duels, ghost duels and parties; not solo
	-- practice, which pays XP): a steadier trickle than one payout at the end. Added 1 Dec 2026.
	COINS_CORRECT = 5,
	PERFECT_XP = 100,
	PERFECT_COINS = 50,
	PERFECT_MAX_TIER = 3, -- "none past 2 s": every correct answer on tier 3 or better
	-- win streak -> stake multiplier
	STREAK_MULTIPLIERS = table.freeze({ { 10, 2 }, { 5, 1.5 }, { 3, 1.2 } }),

	-- your groups: songs by your bias's group and by the groups of your pinned photocards
	-- (Albums.FavouredGroups) come up more often, nothing to equip. Each player adds (weight - 1)
	-- to the song's chance, so a song from nobody's groups is 1 and one from both players' pinned
	-- groups is 3. Once OWNED_ROUNDS_MAX rounds have played one, the rest of the game goes back
	-- to plain odds.
	OWNED_WEIGHT = table.freeze({ Pinned = 2, Bias = 3 }),
	OWNED_ROUNDS_MAX = 3,
	OWNED_XP = 5, -- bonus XP for guessing a song you own (duels only)

	-- guess drops (Engine/GuessDrops): every EVERY right answers in duels, ghost games, Party Stages,
	-- Rapid Fire and Encore Run (not solo practice, which pays XP only) drop a pack ticket, up to
	-- DAILY a UTC day. Past that the count stays full until the next day. (10 Dec 2026: about one
	-- ticket every two duels, so guessing feeds the pack loop.)
	GUESS_DROP = table.freeze({ EVERY = 10, DAILY = 8 }),


	-- same-rival guard (stops two friends / an alt farming coins off each other): after this
	-- many duels against the same rival in a UTC day, coins from them are halved
	-- (SAME_RIVAL_COIN_SCALE) and a win no longer grows the win streak
	SAME_RIVAL_GAMES = 3,
	SAME_RIVAL_COIN_SCALE = 0.5,

	-- suspect games (Scoring.Suspect; flagged in DuelService/Rewards, nothing is taken away).
	-- The client plays the clip itself, so the server can't stop a modified client hearing more
	-- than its tier or matching the clip to its answer. What it can see: SUSPECT_ROUNDS or more
	-- right answers on the 0.1 s tier in one duel that all came faster than a person can read
	-- four options ("Instant"), or all after sitting on that tier long enough to have heard a
	-- longer one ("Slow").
	SUSPECT_ROUNDS = 5,
	SUSPECT_INSTANT = 1, -- seconds: right on tier 1 sooner than this
	SUSPECT_SLOW = 5, -- seconds: right on tier 1 after at least this long

	-- ghost recordings (Engine/GhostRecorder): finished 1v1 duels saved for the ghost rival
	GHOST_RECORDING = true,
	GHOST_MIN_ANSWERS = 4, -- rounds a player must have answered for their side to be kept
	-- ghost rival (Engine/GhostPool + Duels.Ghost): alone on a stage this long, a recorded
	-- duel is replayed as your rival. Always shown as a ghost, never by its player's name.
	GHOST_ENABLED = true,
	-- how many duel stages can be party stages at once (QueueRemote "HostParty"); the rest stay
	-- free for matchmaking
	MAX_PARTY_STAGES = 3,
	GHOST_AFTER = 18, -- seconds alone on a stage before a ghost steps up (after the 15 s QUICK SOLO nudge)
	GHOST_AFTER_FIRST = 3, -- the same, for a player who hasn't finished a duel yet
	-- still new (fewer than GHOST_NEW_GAMES duels + ghost games finished): a short wait. The
	-- Duel funnel lost 27% of queuers before a match on the full GHOST_AFTER (Nov 2026)
	GHOST_NEW_GAMES = 5,
	GHOST_AFTER_NEW = 6,
	-- a quiet server (fewer than GHOST_QUIET_PLAYERS in it) is unlikely to bring a real rival
	-- in time, so regulars wait this long instead of GHOST_AFTER
	GHOST_QUIET_PLAYERS = 6,
	GHOST_AFTER_QUIET = 8,
	-- PLAY › FIND A RIVAL searches in the background (Engine/DuelService): nobody's stuck on a
	-- stage waiting, so a real rival gets far longer to turn up before a ghost steps in. Everyone
	-- waits this long, new or not. (The GHOST_AFTER* waits above are for standing on a stage.)
	SEARCH_GHOST_AFTER = 30,
	-- PLAY › Ranked › Ranked Duel: matched only with another ranked searcher whose SP is within
	-- WINDOW (+ WIDEN per second the longer of the two has waited); no ghosts. Nobody after MAX
	-- seconds: the search stops and says so.
	RANKED_SEARCH = table.freeze({ WINDOW = 150, WIDEN = 10, MAX = 120 }),
	-- while waiting, every this many seconds the server looks for a real rival on another stage
	-- (someone else waiting alone, open practice, or a ghost game's results) and moves you there instead
	GHOST_MATCH_EVERY = 3,
	GHOST_COIN_SCALE = 0.9, -- beating a ghost pays this share of the stake (losing: LOSER_COINS)
	-- past this many ghost wins in a day (UTC, saved on the profile) a win pays GHOST_TAPER_SCALE
	GHOST_DAILY_WINS = 25, -- (10 until 1 Dec 2026: quiet servers are mostly ghosts)
	GHOST_TAPER_SCALE = 0.5, -- (0.25 until 1 Dec 2026)
	-- which recording steps up (Engine/GhostPool.Target): the one whose score is closest to your
	-- recent form (your last GHOST_FORM_GAMES duel + ghost scores, Statistics.Form), not just
	-- your level. Level is time played, not how well you know K-pop: on level alone a casual
	-- player kept meeting ghosts that answered at 2 s every round (playtest, Nov 2026).
	GHOST_FORM_GAMES = 3,
	GHOST_TARGET_NEW = 10, -- target before any finished game (about 2 right answers)
	GHOST_TARGET_MIN = 4,
	GHOST_EASY_GAMES = 3, -- your first this many games: the ghost aims a bit under you…
	GHOST_EASY_SCALE = 0.8, -- …at this share of your target
	GHOST_RUN = 2, -- lost (or won) this many in a row: the next ghost is a step easier (harder)
	GHOST_STEP = 0.25, -- one step: this share of the target
	GHOST_MATCH_SLACK = 8, -- no recording within this many points of the target: a synthetic one
	GHOST_BAND_COST = 3, -- each level band away from yours counts as this many points further
	-- the ghost's id in packets (scores, picks, profiles). Never a real player: real ids are
	-- positive, and Studio's local test players are -1, -2, … (so not -1, which is Player1's)
	GHOST_USER_ID = -9999,
	GHOST_NAME = "Ghost Rival",

	-- Save Streak developer product. 0 = not set up yet (button is disabled).
	SAVE_STREAK_PRODUCT_ID = 3726066704,

	-- first-join tutorial (client/Client/Tutorial): a short solo practice game on songs most
	-- people know, no time pressure, then a one-time welcome gift
	TUTORIAL_ROUNDS = 3,
	TUTORIAL_CAP = 90, -- seconds a tutorial round may last (the tips need reading time)
	TUTORIAL_REVEAL_EXTRA = 4, -- round 1's reveal stays up longer for its tip
	TUTORIAL_COINS = 100,
	TUTORIAL_SONGS = table.freeze({
		"Dynamite - BTS",
		"DDU-DU DDU-DU - BLACKPINK",
		"Gee - Girls' Generation",
		"Super Shy - NewJeans",
		"Fancy - TWICE",
		"Next Level - aespa",
		"How You Like That - BLACKPINK",
		"Hype Boy - NewJeans",
		"FANTASTIC BABY - BIGBANG",
	}),
})
