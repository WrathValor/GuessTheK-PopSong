--| AgencyConstants
-- Agency mode (design doc "Agency Mode — Simple (BitLife-style)"; design boards 128i/128j and
-- 128r–128y). One screen: sign idols, plan the week, press NEXT WEEK, answer the choice cards.
-- Rehearsal and Fan Meet are the optional minigames. Maths: Modules/Library/AgencyStats (card stats,
-- event score) and Modules/Library/AgencyEvents (each minigame's timeline and its scoring, the same
-- on both sides so the server re-scores what the client played). Server: Engine/AgencyService.
--   STAR_POWER      a card's stat total by rarity key (rarer = stronger)
--   TRAIN_CAP       how many stat points training can add on top, by rarity key
--   LEVEL_MULT      Gold / Rainbow copies (Albums.Level) multiply star power
--   BIAS_MULT       your bias's cards
--   STATS           the four stats, in the order they're saved ("Train" strings)
--   PROFILE         a seeded profile: the member's best stat gets Top of the total, the rest
--                   split what's left with a little Jitter. Ranked: a hand-written profile's
--                   shares, best stat first (Modules/Library/MemberProfiles: the 8 first-pick groups)
--   SQUAD           how many cards an event takes (greybox: auto-picked, best for the event first)
--   DAILY_PAID      events a day (UTC) that pay coins and full Fans; after that no coins and
--                   Fans × FANS_LATE (9 Dec economy check: uncapped Fans hit Major in a weekend)
--   DAY             seconds in an agency day (the daily count resets on os.time() // DAY)
--   SLACK           seconds of grace on an event's length when the server checks the finish
--   ROLES … DIARY_MAX  the agency: the roles cards are signed into, the CEO's Vision and Fans
--                   bonus, the Dance Coach, room training, debut and the diary (see that block)
--   RANKS           the Agency Rank ladder (by peak Fans), its roster and group caps
--   ACTIONS …       the week (NEXT WEEK, Engine/AgencyWeek), its activities and choice cards
--   SIM_ROOMS …     the rooms you unlock and assign idols to
--   EVENTS          each minigame. Key is saved, never rename one.
--     Name, Stat(s) it uses (Stats: averaged), Ref: the per-member stat that counts as a full
--     roster (roster factor 1.0), Fans / XP / Coins (min, max: Coins scale with Play), Train:
--     stat points per member by stars (index 1–3), plus each minigame's own tuning

return table.freeze({
	-- off: the Agency is hidden (Jae's options are commented out in NpcConstants) and its server
	-- (Engine/AgencyService) doesn't start: no join work, and AgencyRemote answers nobody. Turn on
	-- together with Jae's options. (Hidden 10 Dec 2026 to polish the core game first.)
	ENABLED = false,
	STAR_POWER = table.freeze({ standard = 40, selca = 55, store = 75, luckydraw = 100, fansign = 135, polaroid = 175, oneofone = 230 }),
	TRAIN_CAP = table.freeze({ standard = 40, selca = 55, store = 70, luckydraw = 90, fansign = 110, polaroid = 130, oneofone = 160 }),
	LEVEL_MULT = table.freeze({ Normal = 1, Gold = 1.1, Rainbow = 1.25 }),
	BIAS_MULT = 1.1,
	STATS = table.freeze({ "Vocal", "Dance", "Visual", "Charm" }),
	PROFILE = table.freeze({ Top = 0.36, Jitter = 0.06, Ranked = table.freeze({ 0.36, 0.26, 0.21, 0.17 }) }),
	SQUAD = 3,
	DAILY_PAID = 5,
	FANS_LATE = 0.25,
	DAY = 86400,
	SLACK = 4,
	-- the score: roster factor × (ROSTER + PLAY × play), so 60% roster and 40% how well you play
	ROSTER = 0.6,
	PLAY = 0.4,
	ROSTER_MIN = 0.4, -- (a weak roster still scores)
	ROSTER_MAX = 1.3,
	-- stars from the score (roster factor × (0.6 + 0.4 × play)), and the Play each one also needs, so
	-- a strong roster can't star an event it didn't play (8 Dec playtest: an idle Fan Meet with
	-- Lucky Draws scored 2 stars). Under MIN_PLAY the event pays nothing.
	STARS = table.freeze({ 0.7, 0.95 }), -- 2 stars at 0.7, 3 at 0.95
	STAR_PLAY = table.freeze({ 0.4, 0.75 }),
	MIN_PLAY = 0.1,

	-- [[ The agency: roles, training, debut (design doc "The roles", "Training", Update 1) ]]
	-- the roles a card can be signed into (Agency.Roles keys). One role per person: Karina can't be
	-- CEO and a trainee at once. Staff bonuses scale with the card's star power from POWER_RANGE's
	-- low end (a Standard) to its high end (a One of One).
	ROLES = table.freeze({ "CEO", "Dance", "T1", "T2", "T3" }),
	TRAINEES = table.freeze({ "T1", "T2", "T3" }),
	ROLE_NAMES = table.freeze({ CEO = "CEO", Dance = "Dance Coach", T1 = "Trainee", T2 = "Trainee", T3 = "Trainee" }),
	POWER_RANGE = table.freeze({ 40, 230 }),
	VISION = table.freeze({ 0.1, 0.25 }), -- the CEO's best stat: × this on events that use it
	CEO_FANS = 0.001, -- + Fans per star power of the CEO (1% per 10)
	COACH = table.freeze({ 0.2, 0.6 }), -- the Dance Coach: + Dance training speed
	-- the Practice Room trains every trainee and idol 1 Dance point every TRAIN_EVERY seconds
	-- (quicker with the coach), online or off, up to TRAIN_HOLD seconds banked
	TRAIN_EVERY = 5400,
	TRAIN_HOLD = 8 * 3600,
	TRAIN_STAT = "Dance",
	DEBUT_SHARE = 0.5, -- a trainee can debut at this share of their trained cap
	GROUP = table.freeze({ Min = 3, Max = 7 }),
	NAME_LENGTH = table.freeze({ 2, 20 }),
	COLOURS = table.freeze({ "FFE07A", "B9A6FF", "9ED8F5", "A7E9B8", "FF9EC4", "FFB37A" }),
	DIARY_MAX = 12, -- entries kept per card (oldest go first)

	-- [[ Agency Rank (design doc "Agency Mode — Simple (BitLife-style)": Rooms, money and rank) ]]
	-- your rank comes from your peak Fans (Agency.FansPeak), so a bad week never takes one away.
	-- Roster: idols you can sign; Groups: how many can debut
	RANKS = table.freeze({
		table.freeze({ Name = "Startup", Fans = 0, Roster = 4, Groups = 1 }),
		table.freeze({ Name = "Indie", Fans = 10000, Roster = 6, Groups = 1 }),
		table.freeze({ Name = "Rising", Fans = 50000, Roster = 8, Groups = 2 }),
		table.freeze({ Name = "Mid-size", Fans = 250000, Roster = 10, Groups = 2 }),
		table.freeze({ Name = "Major", Fans = 1000000, Roster = 12, Groups = 3 }),
		table.freeze({ Name = "Big Three", Fans = 5000000, Roster = 12, Groups = 3 }),
		table.freeze({ Name = "Legend", Fans = 20000000, Roster = 12, Groups = 3 }),
	}),
	-- the one-off refund of Debut's BUY room / EXPAND (Agency.RoomSize; Agency.Refunded = 1) and of
	-- the 3D agency's buildings (Agency.Building; Refunded = 2): what they cost
	OLD_ROOM_PRICE = table.freeze({ Recording = 25000, Photo = 50000, FanHall = 75000 }),
	OLD_SIZE_PRICE = table.freeze({ Cosy = 0, Big = 25000, Huge = 100000 }), -- (from Cosy, all steps)
	OLD_BUILDING_PRICE = table.freeze({ Garage = 25000, Walkup = 90000, Office = 300000, Warehouse = 900000, Skyscraper = 2500000 }),

	-- [[ The week (design doc "The main screen and the week loop"; boards 128r, 128s, 128x) ]]
	-- Each NEXT WEEK spends the week's plan (up to ACTIONS actions), runs the rooms, moves the bars
	-- and meters, then deals 0–2 choice cards (Library/AgencyCards) that must be answered before the
	-- next week. The first FULL_WEEKS weeks of each day (UTC, Agency.Day / WeeksToday) pay in full,
	-- later ones FANS_LATE of the Fans and budget. Bars and meters run 0–100.
	ACTIONS = 3,
	FULL_WEEKS = 10,
	START_BUDGET = 10000,
	START_METERS = table.freeze({ Hype = 30, Rep = 50, Morale = 70 }),
	START_IDOL = table.freeze({ Health = 100, Happy = 80, Pop = 10 }),
	LOG_MAX = 40, -- log lines kept (Agency.Log)
	-- the week's drift: Hype cools, Morale follows the roster's Happiness, every idol tires a little
	HYPE_DECAY = 3,
	MORALE_PULL = 0.25, -- Morale moves this share of the way to the average Happiness
	WEEK_HEALTH = 2, -- Health back each week for an idol no room tires
	OUT_HEALTH = 10, -- Health back each week while injured (×2 with a Physio Room)
	LOW_HAPPY = 30, -- under this an idol's Happiness drags Morale and invites Drama
	-- cards: how many a week (weights for 0, 1, 2) and the chance one is bad: BAD + WORN × how worn
	-- the roster is (1 − its average Health and Happiness), at most BAD_MAX
	CARD_COUNT = table.freeze({ 0.3, 0.5, 0.2 }),
	CARD_BAD = 0.12,
	CARD_WORN = 0.6,
	CARD_BAD_MAX = 0.6,
	CARD_GAP = 3, -- weeks between bad cards for the same idol
	CARD_GAP_SAME = 6, -- weeks before the same card can come again
	-- the activities (board 128x). Each takes 1 action and resolves on NEXT WEEK.
	--   Who: what it needs ("Idol" one idol, "Idols" 1–Max idols, "Group", nil = nothing)
	--   Cost (budget), Stat (the stat that helps), Fans / Budget (base, before the multipliers),
	--   Health / Happy / Pop per idol, Hype, Card (chance of a slip-up card), Room (needs that room),
	--   Debut (only after the first debut), Line (what it does, in the Activities list)
	ACTIVITIES = table.freeze({
		table.freeze({ Key = "Train", Name = "TRAIN", Sub = "Pick an idol + stat", Colour = "A7E9B8", Who = "Idol", Points = 12, Health = -5, Line = "+12 to one skill · −5 Health" }),
		table.freeze({ Key = "Rest", Name = "REST", Sub = "One idol takes it easy", Colour = "FFE3F0", Who = "Idol", Health = 20, Happy = 10, Line = "+20 Health · +10 Happy" }),
		table.freeze({ Key = "Promote", Name = "PROMOTE", Sub = "Ads and SNS push", Colour = "FFE07A", Cost = 500, Hype = 8, Debut = true, Line = "−500 coins · +8 Hype" }),
		table.freeze({ Key = "Radio", Name = "RADIO SHOW", Sub = "Pick 1 idol", Colour = "9ED8F5", Who = "Idol", Stat = "Charm", Fans = 400, Budget = 150, Pop = 4, Health = -4, Card = 0.1, Line = "+Fans · +150 coins" }),
		table.freeze({ Key = "FanMeet", Name = "FAN MEET", Sub = "The group (or up to 3)", Colour = "FF9EC4", Who = "Idols", Max = 7, Stat = "Charm", Fans = 600, Budget = 200, Pop = 3, Health = -5, Happy = 4, Play = true, Line = "+600 Fans · playable minigame" }),
		table.freeze({ Key = "Interview", Name = "INTERVIEW", Sub = "Pick 1–2 idols", Colour = "EDE7FF", Who = "Idols", Max = 2, Stat = "Visual", Fans = 250, Budget = 100, Pop = 6, Health = -2, Card = 0.15, Line = "+Popularity · can go wrong" }),
		table.freeze({ Key = "Variety", Name = "VARIETY SHOW", Sub = "Pick 1 idol", Colour = "FFF1B8", Who = "Idol", Stat = "Charm", Fans = 900, Budget = 300, Pop = 8, Health = -6, Hype = 6, Card = 0.12, Room = "Variety", Line = "Big Hype · big Fans" }),
	}),
	AUTO_PLAY = 0.7, -- a Fan Meet you don't play scores like this
	-- the Fans and budget an activity pays: base × (STAT_BASE + its stat / STAT_REF) × (HYPE_BASE +
	-- Hype / 100) × (1 + Popularity / POP_REF) × play
	STAT_BASE = 0.5,
	STAT_REF = 60,
	HYPE_BASE = 0.6,
	POP_REF = 150,
	-- debut (board 128y): from the roster, DEBUT_SHARE trained, GROUP members; the showcase costs
	-- DEBUT_COST of the budget and gives DEBUT_HYPE and a few DEBUT_FANS (a group with no song yet
	-- has only a handful; the real numbers come from activities and, later, releases)
	DEBUT_COST = 5000,
	DEBUT_HYPE = 15,
	DEBUT_FANS = 100,
	-- payday (design doc "Direction and the first hour": the first is week 4, when the MONEY tab
	-- opens): every PAY_EVERY weeks each idol on the roster costs SALARY of the budget
	PAY_EVERY = 4,
	SALARY = 90,
	-- the AGENCY sheet's MONEY tab (board 130n): INVEST moves coins into the budget at any time;
	-- WITHDRAW takes only profit (the budget above START_BUDGET + what was invested) back as coins,
	-- less FEE, at most CAP coins out of the budget each real week. LEDGER entries and HISTORY weeks
	-- kept; AMOUNTS: the tab's amount chips (then MAX)
	-- the home's MENU (board 131h): every page, in three sections; PINS of them sit in the dock as
	-- quick buttons, the player's choice (Agency.Pins, "Roster,Rooms,Activities" at first)
	MENU = table.freeze({
		table.freeze({ Id = "Roster", Title = "ROSTER", Icon = "group", Section = "PEOPLE" }),
		table.freeze({ Id = "Rooms", Title = "ROOMS", Icon = "shoe", Section = "PEOPLE" }),
		table.freeze({ Id = "Debut", Title = "DEBUT", Icon = "star", Section = "PEOPLE" }),
		table.freeze({ Id = "Activities", Title = "ACTIVITIES", Icon = "dumbbell", Section = "WORK" }),
		table.freeze({ Id = "Group", Title = "GROUP", Icon = "mic", Section = "WORK" }),
		table.freeze({ Id = "Releases", Title = "RELEASES", Icon = "notes", Section = "WORK" }),
		table.freeze({ Id = "Money", Title = "MONEY", Icon = "money", Section = "COMPANY" }),
		table.freeze({ Id = "Goals", Title = "GOALS", Icon = "target", Section = "COMPANY" }),
		table.freeze({ Id = "Agency", Title = "AGENCY", Icon = "pen", Section = "COMPANY" }),
	}),
	PINS = 3,
	PINS_DEFAULT = "Roster,Rooms,Activities",
	MONEY = table.freeze({ FEE = 0.2, CAP = 5000, WEEK = 7 * 86400, MAX_INVEST = 100000, LEDGER = 30, HISTORY = 5, AMOUNTS = table.freeze({ 1000, 5000, 10000 }) }),
	-- the Monthly Evaluation on each payday (board 130d): a trainee gets an A at their debut mark, a
	-- B past EVAL_B of it, else a C; an idol in the group by (Health + Happiness) / 2: A from
	-- EVAL_WELL[1], B from EVAL_WELL[2]
	EVAL_B = 0.6,
	EVAL_WELL = table.freeze({ 75, 50 }),
	-- the scripted first weeks: no random cards before CALM_WEEKS + 1, then SCRIPTED[week] is dealt
	-- that week for sure (a mild card, so players learn cards with no real risk)
	CALM_WEEKS = 2,
	SCRIPTED = table.freeze({ [3] = "DayOff" }),
	-- the goal chain's free coach (Library/AgencyGoals "Room" step): idols in the Practice Room get
	-- this much Happiness a week
	COACH_HAPPY = 2,

	-- [[ Rooms (design doc "Rooms"; boards 128v, 128w) ]]
	-- menu cards, not 3D. Unlock with the budget (Rank: the rank it needs), then assign idols to its
	-- slots (Slots by level 1–5). Every NEXT WEEK an idol in a room gets its Stat XP (Points × the
	-- level's Mult) and its Health / Happy change. An idol is in one room at most. Upgrading costs
	-- the unlock price × UPGRADE_MULT[level] (Practice: UPGRADE_BASE). Effect: what else it does.
	-- Key is saved (Agency.Rooms), never rename one.
	ROOM_LEVELS = 5,
	UPGRADE_MULT = table.freeze({ 1, 2, 4, 8 }), -- level 1→2, 2→3, 3→4, 4→5
	UPGRADE_BASE = 5000,
	LEVEL_XP = table.freeze({ 1, 1.1, 1.2, 1.35, 1.5 }),
	SIM_ROOMS = table.freeze({
		table.freeze({ Key = "Practice", Name = "Practice Room", Price = 0, Rank = 1, Colour = "A7E9B8", Tint = "E5F4E4", Stat = "Dance", Points = 6, Health = -3, Slots = table.freeze({ 3, 4, 5, 6, 7 }), Line = "+Dance XP · −3 Health" }),
		table.freeze({ Key = "Vocal", Name = "Vocal Studio", Price = 8000, Rank = 1, Colour = "9ED8F5", Tint = "DDF2FB", Stat = "Vocal", Points = 5, Health = -2, Slots = table.freeze({ 2, 3, 4, 4, 5 }), Line = "+Vocal XP · −2 Health" }),
		table.freeze({ Key = "Dorm", Name = "Dorm", Price = 10000, Rank = 2, Colour = "FF9EC4", Tint = "FFE3F0", Health = 8, Happy = 5, Slots = table.freeze({ 3, 4, 5, 6, 8 }), Line = "+8 Health · +5 Happiness" }),
		table.freeze({ Key = "Photo", Name = "Photo Studio", Price = 12000, Rank = 2, Colour = "FFE07A", Tint = "FFF1B8", Stat = "Visual", Points = 5, Health = -2, Slots = table.freeze({ 2, 2, 3, 3, 4 }), Effect = "Ads", Line = "+Visual XP · ad cards" }),
		table.freeze({ Key = "Variety", Name = "Variety Lounge", Price = 15000, Rank = 3, Colour = "B9A6FF", Tint = "EDE7FF", Stat = "Charm", Points = 5, Health = -2, Slots = table.freeze({ 2, 2, 3, 3, 4 }), Effect = "Variety", Line = "+Charm XP · variety shows" }),
		table.freeze({ Key = "Physio", Name = "Physio Room", Price = 20000, Rank = 3, Colour = "A7E9B8", Tint = "E5F4E4", Health = 6, Slots = table.freeze({ 1, 1, 2, 2, 3 }), Effect = "Heal", Line = "Injuries heal 2× faster" }),
		table.freeze({ Key = "PR", Name = "PR Office", Price = 30000, Rank = 3, Colour = "9ED8F5", Tint = "DDF2FB", Slots = table.freeze({ 0, 0, 0, 0, 0 }), Effect = "PR", Line = "Better Drama outcomes" }),
		table.freeze({ Key = "FanHall", Name = "Fan Hall", Price = 75000, Rank = 4, Colour = "FF9EC4", Tint = "FFE3F0", Pop = 2, Fans = 150, Health = -2, Slots = table.freeze({ 4, 5, 6, 7, 8 }), Line = "Weekly mini fan meet" }),
		table.freeze({ Key = "Concert", Name = "Concert Hall", Price = 250000, Rank = 5, Colour = "FFE07A", Tint = "FFF1B8", Slots = table.freeze({ 7, 7, 7, 7, 7 }), Soon = true, Line = "Concerts (coming later)" }),
	}),
	PR_SAFER = 0.6, -- a PR Office: Drama cards' risks × this
	PHYSIO_HEAL = 2, -- a Physio Room: injured idols heal this much faster

	EVENTS = table.freeze({
		Rehearsal = table.freeze({
			Name = "Rehearsal",
			Stat = "Dance",
			Ref = 22,
			Fans = 120,
			XP = 30,
			Coins = table.freeze({ 0, 0 }), -- (Rehearsal pays training, not coins)
			Train = table.freeze({ 2, 3, 4 }),
			-- the drill: each formation is an 8-count to get to your marks (Move), then an 8-count of
			-- beats to hit (Hit). The tempo rises a little each formation.
			Formations = 6,
			BPM = table.freeze({ 96, 124 }), -- first formation, last formation
			Lead = 0.6, -- seconds before the first count (the count-in is the client's 3-2-1)
			BeatsPerHit = table.freeze({ 4, 7 }), -- beats in a Hit 8-count (first, last formation)
			OffBeat = 0.25, -- chance a beat lands on the "&" between counts (later formations)
			Window = table.freeze({ Perfect = 0.06, Good = 0.11, Ok = 0.16 }), -- seconds either side
			Quality = table.freeze({ Perfect = 1, Good = 0.7, Ok = 0.4 }),
			MoveWeight = 0.45, -- Play = this × formations hit + the rest × beats
			MinMove = 0.25, -- seconds after a Move 8-count starts before the first mark can count
		}),
		FanMeet = table.freeze({
			Name = "Fan Meet",
			Stats = table.freeze({ "Charm", "Visual" }),
			Ref = 22,
			Fans = 600,
			XP = 35,
			Coins = table.freeze({ 30, 80 }),
			Train = table.freeze({ 1, 2, 3 }), -- split between Charm and Visual
			-- the line: fans walk up one at a time with a request. Tap the matching action before
			-- their patience runs out; the next one walks up as soon as they're done.
			Length = 60,
			Walk = 0.35, -- seconds for the next fan to step up
			Patience = table.freeze({ 3.6, 1.7, 0.045 }), -- first fan, floor, less per fan
			Fast = 0.4, -- served within this share of their patience: a Perfect
			Golden = 12, -- about 1 in this many fans is golden: the next GoldenRun count double
			GoldenRun = 5,
			Points = table.freeze({ Perfect = 1.25, Served = 1 }),
			Target = 100, -- points that count as Play = 1 (~0.7 s a fan with no slips: 64 fans, goldens doubling)
			Wrong = 0.5, -- a wrong action costs this many points (and breaks the combo)
			MinGap = 0.1, -- actions closer than this are ignored (no mashing)
			Actions = table.freeze({ "Heart", "Aegyo", "Sign", "HighFive", "Selca" }),
		}),
	}),
})
