--| RewardsCatalog
-- Everything on the Rewards screen, shared by the server (RewardsService checks and pays)
-- and the client (draws it). Days are UTC days: Day(t) = floor(t / 86400), so the daily
-- login and the daily quests roll over at 00:00 UTC for everyone.
--
--   • Daily login – two 7-day weeks of rewards (DAILY) that take turns: Week 1, Week 2, Week 1…
--                   Claim once a day; claiming on the next day moves up a step, missing a day
--                   starts again at Week 1, day 1. The screen (DailyLoginController) never
--                   names the weeks; the rewards just change.
--   • Daily quests – 3 quests a day picked from QUEST_POOL (same 3 for everyone that day),
--                   each paying its Reward (coins capped at DAILY_COIN_CAP); finishing all 3
--                   unlocks BONUS. One quest a day can be swapped for another (SwapCandidates).
--   • Weekly quests – WEEKLY_PER_WEEK from WEEKLY_POOL, Monday 00:00 UTC to Monday; the hard
--                   ones (perfect game, long streaks) live here. Coins capped at
--                   WEEKLY_COIN_CAP; finishing them all unlocks WEEKLY_BONUS.
--   • Level rewards – LEVEL_REWARDS: some levels (2 … 100) pay out one reward once, claimed on
--                   the screen. Title levels (Modules/Levels.TITLES) pay their title and
--                   nothing else ({ Title = "Rookie" }); the title itself is granted on
--                   reaching the level, the claim just collects the card.
-- A reward is a table of currency amounts: { Coins = 75, Tickets = 1, Upgrades = 1 }
-- (Constants/Currencies ids); RewardList turns it into display order.
--   • Group reward – one time: join the Roblox group, get GROUP.GenPacks gen packs, the group stage and
--                   the GROUP.Title title.
--   • Codes – typed into the shop's code box; each pays its rewards once per account
--             (Rewards.Claimed "Code:<CODE>"). Codes past their Expires (os.time) stop working.

local RewardsCatalog = {}

-- The daily login, Week 1 then Week 2 (design boards "106 / 106b · Daily login v2"; was mostly
-- coins until 5 Dec 2026). Each day is a reward table: Coins / Tickets / GenPacks, potion time
-- (CoinsBoost / XPBoost = minutes of a 2× potion, LuckBoost = minutes of the Luck potion) and
-- Premium = a premium pack's key (AlbumConstants.PREMIUM_PACKS: one to open, Inventory.PremiumOwned).
-- Packs, not coins: every day opens something, and Day 7 / Day 14 are premium packs. Checked
-- against assets/KPOPPED_Economy.xlsx: ~164 coins a day (was ~196) and ~3–4 more cards a day.
RewardsCatalog.DAILY_DAYS = 7 -- days in a week of the ladder
RewardsCatalog.DAILY = table.freeze({
	-- Week 1
	{ Tickets = 2 },
	{ Coins = 300 },
	{ GenPacks = 1 },
	{ LuckBoost = 30 },
	{ GenPacks = 2 },
	{ Coins = 500, Tickets = 2 },
	{ Premium = "photobook" },
	-- Week 2
	{ Tickets = 3 },
	{ Coins = 500 },
	{ GenPacks = 2 },
	{ LuckBoost = 30 },
	{ GenPacks = 3 },
	{ Coins = 1000, CoinsBoost = 60 },
	{ Premium = "limited" },
})
-- The daily double (DailyLoginController's DOUBLE IT): once today's reward is claimed, Robux
-- pays it again, once a day (Rewards.DailyDoubleDay; Modules/PlayerData Products). Day 7 / 14's
-- premium packs cost more. ProductId: the live game's (0 = not made yet: the button hides) and
-- the development place's (made 5 Dec 2026).
local LIVE = game.GameId == 10774118391
RewardsCatalog.DAILY_DOUBLE = table.freeze({
	Normal = table.freeze({ Id = "DailyDouble", ProductId = if LIVE then 0 else 3739913603, Robux = 5 }),
	photobook = table.freeze({ Id = "DailyDoublePhotobook", ProductId = if LIVE then 0 else 3739913670, Robux = 15 }),
	limited = table.freeze({ Id = "DailyDoubleLimited", ProductId = if LIVE then 0 else 3739913695, Robux = 40 }),
})
-- the double for a day's reward (its premium pack's, else Normal)
function RewardsCatalog.DailyDoubleFor(reward): { Id: string, ProductId: number, Robux: number }
	return RewardsCatalog.DAILY_DOUBLE[reward and reward.Premium or ""] or RewardsCatalog.DAILY_DOUBLE.Normal
end
-- the ladder index of the day last claimed (1 … #DAILY), from Rewards.DailyStreak
function RewardsCatalog.LastClaimedIndex(streak: number): number
	return ((math.max(streak, 1) - 1) % #RewardsCatalog.DAILY) + 1
end

-- how a daily premium pack reads on its card: the big line and the small one under it
RewardsCatalog.DAILY_PREMIUM = table.freeze({
	photobook = { Big = "Photobook Pack", Sub = "5 cards, all Store Benefit+ · the last is Lucky Draw+" },
	limited = { Big = "Limited Edition", Sub = "A numbered pack · the last card is Fansign+" },
})
RewardsCatalog.DAY_COLOURS = table.freeze({ "EDE4D4", "EDE4D4", "FFD2CE", "9ED8F5", "B9A6FF", "A7E9B8", "FFE07A" })

-- Stat = the counter in Rewards.Quest (daily) / Rewards.WeekQuest (weekly) it reads
-- (RewardsService.Record fills them). Hint = the line under the title.
RewardsCatalog.DAILY_COIN_CAP = 250 -- (was 100 until 2 Dec 2026: a day's quests now pay about two packs)
RewardsCatalog.WEEKLY_COIN_CAP = 200
RewardsCatalog.LEVEL_COIN_CAP = 500 -- most coins any one level reward pays

-- The pools follow K-POPPED! (design boards 59 / 59b): packs, the binder, pins and albums sit
-- next to duels, so a quiet server with nobody to duel is never a dead end. Stats:
--   Correct / Wins / WinRun / BestRun / Duels / Solo / Perfect   from matches (Record)
--   NewSongs = new photocards, Packs = packs opened, Lucky = Lucky Draw or better pulled,
--   Gold = a card reaching Gold, Albums = albums completed          (AlbumService)
--   Collects = binder collects, BinderCoins = coins collected, Pins = cards pinned,
--   Sold = cards sold                                              (BinderService)
--   DailySong = Daily Songs solved                                 (DailySongService)
--   Encore = Encore Run gates cleared (right answers, races too)   (RapidService)
-- From = the first UTC day a quest joins the rotation (adding one reshuffles every day's
-- picks, so a new quest starts the next day and today's quests stay as they were).
-- Tickets are pack tickets (each opens a free pack).
RewardsCatalog.QUEST_POOL = table.freeze({
	{ Id = "Packs3", Stat = "Packs", Need = 3, Reward = { Coins = 200 }, Title = "Open 3 packs", Hint = "Free packs and tickets count" },
	{ Id = "Collect1", Stat = "Collects", Need = 1, Reward = { Coins = 200 }, Title = "Collect from your binder", Hint = "Your pinned cards keep earning" },
	{ Id = "Pin1", Stat = "Pins", Need = 1, Reward = { Coins = 200 }, Title = "Pin a card", Hint = "From its card in your binder" },
	{ Id = "Correct10", Stat = "Correct", Need = 10, Reward = { Coins = 200 }, Title = "Get 10 answers right", Hint = "Duels, parties and solo all count" },
	{ Id = "Duels3", Stat = "Duels", Need = 3, Reward = { Coins = 200 }, Title = "Play 3 duels", Hint = "Win or lose" },
	{ Id = "Wins2", Stat = "Wins", Need = 2, Reward = { Coins = 200 }, Title = "Win 2 duels", Hint = "1v1 or a Party Stage win" },
	{ Id = "DailySong1", Stat = "DailySong", Need = 1, Reward = { Coins = 200 }, Title = "Solve the Daily Song", Hint = "One song a day, any try" },
	{ Id = "NewCards3", Stat = "NewSongs", Need = 3, Reward = { Tickets = 1 }, Title = "Get 3 new photocards", Hint = "Duplicates don't count" },
	{ Id = "Sell5", Stat = "Sold", Need = 5, Reward = { Coins = 200 }, Title = "Sell 5 duplicates", Hint = "From a card in your binder or the pack summary" },
	{ Id = "Encore15", Stat = "Encore", Need = 15, Reward = { Coins = 200 }, Title = "Clear 15 gates in Encore Run", Hint = "Right answers across your runs, races too", From = 20799 }, -- 12 Dec 2026
})
RewardsCatalog.WEEKLY_POOL = table.freeze({
	{ Id = "W_Packs20", Stat = "Packs", Need = 20, Reward = { Coins = 200, Tickets = 1 }, Title = "Open 20 packs", Hint = "Any pack: free, gen, group or premium" },
	{ Id = "W_Binder3000", Stat = "BinderCoins", Need = 3000, Reward = { Coins = 150, Tickets = 1 }, Title = "Collect 3,000 binder coins", Hint = "From your pinned cards" },
	{ Id = "W_Album1", Stat = "Albums", Need = 1, Reward = { Coins = 150, Tickets = 1 }, Title = "Complete an album", Hint = "Own every member of one album, any rarity" },
	{ Id = "W_Lucky1", Stat = "Lucky", Need = 1, Reward = { Tickets = 2 }, Title = "Pull a Lucky Draw or better", Hint = "From any pack" },
	{ Id = "W_Gold1", Stat = "Gold", Need = 1, Reward = { Coins = 200 }, Title = "Level a card to Gold", Hint = "3 copies of the same card" },
	{ Id = "W_Wins15", Stat = "Wins", Need = 15, Reward = { Coins = 200 }, Title = "Win 15 duels", Hint = "1v1 or a Party Stage win" },
	{ Id = "W_Perfect1", Stat = "Perfect", Need = 1, Reward = { Coins = 200, Tickets = 1 }, Title = "Win a perfect game", Hint = "7–0, every answer within 2 s" },
	{ Id = "W_Daily5", Stat = "DailySong", Need = 5, Reward = { Coins = 150, Tickets = 1 }, Title = "Solve the Daily Song 5 times", Hint = "One song a day, any try" },
})
RewardsCatalog.QUEST_STATS = table.freeze({ "Correct", "Wins", "WinRun", "BestRun", "Duels", "Solo", "Perfect", "NewSongs", "DailySong", "Packs", "Lucky", "Gold", "Albums", "Collects", "BinderCoins", "Pins", "Sold", "Encore" })
RewardsCatalog.QUESTS_PER_DAY = 3
-- Quests that need the song game (duels, parties, solo, the Daily Song). From CARD_FIRST_DAY a
-- day has at most SONG_QUESTS_MAX of them, so a player who only collects can always finish their
-- dailies (players said "you have to play the song game to get packs"). Swaps keep to it too.
-- (CARD_FIRST_DAY = 3 Dec 2026 UTC, so the day it shipped kept the quests it started with.)
RewardsCatalog.SONG_STATS = table.freeze({ Correct = true, Wins = true, WinRun = true, BestRun = true, Duels = true, Solo = true, Perfect = true, DailySong = true, Encore = true })
RewardsCatalog.SONG_QUESTS_MAX = 1
RewardsCatalog.CARD_FIRST_DAY = 20790
RewardsCatalog.WEEKLY_PER_WEEK = 4
RewardsCatalog.QUEST_COLOURS = table.freeze({ "9ED8F5", "FFB38A", "B9A6FF" })
RewardsCatalog.BONUS = table.freeze({ Coins = 250, Tickets = 1 }) -- all daily quests claimed
-- XP paid on top of a quest's Reward / a bonus (kept out of the reward tables, which are
-- currencies only; RewardsService adds it to Player.XP)
RewardsCatalog.DAILY_QUEST_XP = 25
RewardsCatalog.DAILY_BONUS_XP = 75
RewardsCatalog.WEEKLY_QUEST_XP = 60
RewardsCatalog.WEEKLY_BONUS_XP = 150
RewardsCatalog.WEEKLY_BONUS = table.freeze({ Coins = 400, Tickets = 2 }) -- all weekly quests claimed

-- Level rewards: each level here pays its one Reward once (claimed on the Rewards screen).
-- T(level) = a title level: its reward is the title from Modules/Levels.TITLES.
local Levels = require(script.Parent.Parent.Modules.Levels)
local function L(level: number, reward)
	return table.freeze({ Level = level, Reward = table.freeze(reward) })
end
local function T(level: number)
	for _, t in Levels.TITLES do
		if t.Level == level then
			return L(level, { Title = t.Title })
		end
	end
	error(`RewardsCatalog: no title at level {level}`)
end
RewardsCatalog.LEVEL_REWARDS = table.freeze({
	L(2, { Coins = 50 }), L(3, { Coins = 100 }), T(5), L(7, { Tickets = 1 }), T(10), L(12, { Coins = 150 }),
	T(15), L(18, { Coins = 150 }), T(20), L(22, { Coins = 200 }), L(25, { Tickets = 2 }), L(28, { Coins = 250 }),
	T(30), L(33, { Coins = 300 }), L(36, { Coins = 300 }), T(40), L(44, { Coins = 350 }), L(47, { Coins = 300 }),
	T(50), L(54, { Tickets = 3 }), L(58, { Coins = 400 }), L(62, { Coins = 450 }), T(65), L(70, { Tickets = 4 }),
	L(75, { Coins = 450 }), T(80), L(85, { Coins = 500 }), L(90, { Tickets = 5 }), L(95, { Coins = 500 }), T(100),
})

RewardsCatalog.GROUP = table.freeze({
	GroupId = 430052409,
	GenPacks = 3, -- was 500 coins until 3 Dec 2026: packs are what new players want
	Stage = "GroupStage", -- ShopCatalog stage, only from this reward
	Title = "Supporter", -- name-tag title, only from this reward
	ClaimedKey = "Group", -- in Rewards.Claimed
})

-- The Fanclub reward (design board "90", the Discord window's claim strip): once per account,
-- for a player Bloxlink says is verified in our Discord server. RewardsService checks it
-- (Action "ClaimFanclub") only when they tap CLAIM, never on join:
--   GuildId    our Discord server's ID
--   SecretName the Bloxlink server API key, in Creator Hub › Secrets (domain api.blox.link);
--              in Studio: Game Settings › Security › Secrets
--   Cooldown   seconds between one player's checks (the server's debounce)
--   NotYetFor  seconds a "not verified" answer is remembered (tapping again costs nothing)
--   DailyCap   checks a UTC day across every server (Bloxlink's free key allows 2,000); past
--              it, players see "Too busy, try again tomorrow"
-- The title never says "Discord" (everyone sees name tags): Modules/UI/TitleChip gives it
-- Discord's blurple instead.
RewardsCatalog.FANCLUB = table.freeze({
	GuildId = "1566575035991195748",
	SecretName = "BloxlinkKey",
	GenPacks = 3,
	Title = "Fanclub",
	ClaimedKey = "Fanclub", -- in Rewards.Claimed
	Cooldown = 30,
	NotYetFor = 300,
	DailyCap = 1900,
})

-- Shop codes, by code (upper case, no spaces, at most 30 characters). A code gives every
-- reward it lists, once per account, then shows the purchase reveal:
--   Coins / Tickets / Upgrades / GenPacks = how many (Constants/Currencies; a gen pack opens a
--             whole 5-card pack)
--   EventCurrency = the live event's currency (the Christmas '26's Snowflakes; only useful
--             while that event is live: what's left is paid out as coins when it ends)
--   Stage / Mic = a ShopCatalog stage / mic id
--   Banner / Photocard = a SeasonConstants banner / photocard id
--   Title = a title (TitleTier 1 Normal / 2 Gold / 3 Rainbow, default 1)
--   CoinsBoost / XPBoost = minutes of 2× Coins / 2× XP potion time (added to the clock like a
--             bought potion, capped at ShopCatalog.BOOST_MAX_SECONDS)
--   Expires = when it stops working, in UTC (os.time with a date, or a unix time); no
--             Expires = it never does
-- e.g.
--   LAUNCH = { Coins = 500, Tickets = 2 },
--   HALLOWEEN = { Coins = 250, Upgrades = 1, Mic = "PumpkinMic", Expires = os.time({ year = 2026, month = 11, day = 1, hour = 0 }) },
RewardsCatalog.CODES = table.freeze({
	-- posted in the Discord server (the HUD's Discord button, HUD/DiscordController), once each
	JOINEDTHEFAM = { GenPacks = 3 },
	-- the v2.0 K-POPPED! update (shown on its What's New card, Constants/News): a week each
	KPOPPED = { GenPacks = 3, Coins = 500, Expires = os.time({ year = 2026, month = 12, day = 9, hour = 23, min = 59 }) },
	PHOTOCARDS = { GenPacks = 2, Expires = os.time({ year = 2026, month = 12, day = 9, hour = 23, min = 59 }) },
	FIRSTSNOW = { EventCurrency = 150, Expires = os.time({ year = 2026, month = 12, day = 9, hour = 23, min = 59 }) },
	BINDER = { Coins = 1000, Expires = os.time({ year = 2026, month = 12, day = 9, hour = 23, min = 59 }) },
})

-- The "new code in the Discord" strip in the Discord window (DiscordController; design board
-- "90"): for events and updates only. Text = what the code gives, in words; Expires = when it
-- ends (os.time, UTC; nil = no countdown). The code itself is never shown in the game. Text =
-- nil (the default) hides the strip and the window closes up the gap.
--   e.g. Text = "A free photocard pack", Expires = os.time({ year = 2026, month = 12, day = 9, hour = 23, min = 59 })
RewardsCatalog.DISCORD_TEASER = table.freeze({
	Text = nil :: string?,
	Expires = nil :: number?,
})

-- More codes, from a text file anyone with the repo can edit (Engine/RemoteCodes reads it every
-- minute; "" = off). Same rewards as above, one code a line, "#" starts a comment:
--   LAUNCH   coins=500 tickets=2
--   SPOOKY   coins=250 upgrades=1 mic=PumpkinMic   expires=2026-11-01
--   CHAMP    title="S0 Champion" tier=3 banner=S0Glow   expires=2026-12-24T18:00
--   POTION   coinsboost=30 xpboost=30   (minutes of 2× Coins / 2× XP potion time)
--   SNOW     snowflakes=150   (the live event's currency)
-- Keys: coins, tickets, upgrades, genpacks, snowflakes, stage, mic, banner, photocard, title, tier,
-- coinsboost, xpboost, expires (a UTC
-- date, date + time, or a unix time). Ids (stage, mic…) are written exactly as in the game;
-- a value with spaces goes in quotes. tier = the title's tier (1 Normal, 2 Gold, 3 Rainbow).
-- The file can be JSON instead (it starts with "{"): one object per code, same keys:
--   { "LAUNCH": { "coins": 500, "tickets": 2 },
--     "SPOOKY": { "coins": 250, "mic": "PumpkinMic", "expires": "2026-11-01" } }
RewardsCatalog.CODES_URL = "https://raw.githubusercontent.com/WrathValor/KPOPCodes/main/codes.txt"

local CODE_KEYS = {
	coins = "Coins", tickets = "Tickets", upgrades = "Upgrades", genpacks = "GenPacks",
	stage = "Stage", mic = "Mic", banner = "Banner", photocard = "Photocard",
	title = "Title", tier = "TitleTier", expires = "Expires",
	coinsboost = "CoinsBoost", xpboost = "XPBoost",
	snowflakes = "EventCurrency", eventcurrency = "EventCurrency",
}
local NUMBER_KEYS = { Coins = true, Tickets = true, Upgrades = true, GenPacks = true, EventCurrency = true, TitleTier = true, CoinsBoost = true, XPBoost = true }

-- "2026-11-01", "2026-11-01T18:00" (UTC) or "1793577600" → os.time, or nil
local function parseTime(s: string): number?
	if s:match("^%d+$") then
		return tonumber(s)
	end
	local y, mo, d, rest = s:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)(.*)$")
	if not y then
		return nil
	end
	local h, mi = rest:match("^[T ](%d%d?):(%d%d)")
	local ok, t = pcall(DateTime.fromUniversalTime, tonumber(y), tonumber(mo), tonumber(d), tonumber(h) or 0, tonumber(mi) or 0, 0)
	return if ok then t.UnixTimestamp else nil
end

-- one code's key/value pairs (as written in the file) → its entry, or nil if it's unusable
local function readCode(code: string, pairs_: { { any } }, where: string, problems: { string })
	if #code > 30 then
		table.insert(problems, `{where}: {code} is longer than 30 characters`)
		return nil
	end
	local entry = {}
	for _, kv in pairs_ do
		local key, value = tostring(kv[1]), kv[2]
		local k = CODE_KEYS[string.lower(key)]
		if not k then
			table.insert(problems, `{where}: unknown key "{key}"`)
		elseif k == "Expires" then
			entry.Expires = if type(value) == "number" then value else parseTime(tostring(value))
			if not entry.Expires then
				-- (skipped: a bad date mustn't make a code last forever)
				table.insert(problems, `{where}: can't read the date "{tostring(value)}", skipping {code}`)
				return nil
			end
		elseif NUMBER_KEYS[k] then
			entry[k] = tonumber(value)
		else
			entry[k] = tostring(value)
		end
	end
	if #RewardsCatalog.CodeRewards(entry) == 0 then
		table.insert(problems, `{where}: {code} gives nothing`)
		return nil
	end
	return entry
end

-- The codes file → { [CODE] = entry }, plus a list of what it couldn't use (for warnings).
-- A JSON file that won't parse returns nil (so the last good list stays).
function RewardsCatalog.ParseCodes(text: string): ({ [string]: any }?, { string })
	local out, problems = {}, {}
	if text:match("^%s*{") then
		local ok, data = pcall(game:GetService("HttpService").JSONDecode, game:GetService("HttpService"), text)
		if not ok or type(data) ~= "table" then
			table.insert(problems, `the JSON doesn't parse: {tostring(data)}`)
			return nil, problems
		end
		for code, fields in data do
			if type(code) == "string" and type(fields) == "table" then
				local list = {}
				for k, v in fields do
					table.insert(list, { k, v })
				end
				local entry = readCode(string.upper(code), list, code, problems)
				if entry then
					out[string.upper(code)] = entry
				end
			end
		end
		return out, problems
	end
	local n = 0
	for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
		n += 1
		line = line:gsub("#.*$", "")
		local code, rest = line:match("^%s*(%S+)(.*)$")
		if code then
			code = string.upper(code)
			-- key=value pairs; a value with spaces goes in quotes: title="S0 Champion"
			local list = {}
			rest = rest:gsub('(%a+)%s*=%s*"([^"]*)"', function(key, value)
				table.insert(list, { key, value })
				return ""
			end)
			for key, value in rest:gmatch("(%a+)%s*=%s*(%S+)") do
				table.insert(list, { key, value })
			end
			local entry = readCode(code, list, `line {n}`, problems)
			if entry then
				out[code] = entry
			end
		end
	end
	return out, problems
end

-- the order a code's rewards are given and shown in, and what kind each key is
RewardsCatalog.CODE_REWARDS = table.freeze({
	{ Key = "Coins", Kind = "Currency" },
	{ Key = "Tickets", Kind = "Currency" },
	{ Key = "Upgrades", Kind = "Currency" },
	{ Key = "GenPacks", Kind = "Currency" },
	{ Key = "EventCurrency", Kind = "Currency" },
	{ Key = "Stage", Kind = "Item" },
	{ Key = "Mic", Kind = "Item" },
	{ Key = "Banner", Kind = "Style" },
	{ Key = "Photocard", Kind = "Style" },
	{ Key = "Title", Kind = "Title" },
	{ Key = "CoinsBoost", Kind = "Boost", Boost = "Coins" },
	{ Key = "XPBoost", Kind = "Boost", Boost = "XP" },
})

-- a code's rewards as a list: { Key, Kind, Amount? (currencies; minutes for boosts), Boost?
-- (the boost kind), Id? (items, styles, titles) }
function RewardsCatalog.CodeRewards(entry): { any }
	local out = {}
	for _, spec in RewardsCatalog.CODE_REWARDS do
		local value = entry[spec.Key]
		if spec.Kind == "Currency" and type(value) == "number" and value > 0 then
			table.insert(out, { Key = spec.Key, Kind = spec.Kind, Amount = math.floor(value) })
		elseif spec.Kind == "Boost" then
			if type(value) == "number" and value >= 1 then
				table.insert(out, { Key = spec.Key, Kind = spec.Kind, Boost = spec.Boost, Amount = math.floor(value) })
			end
		elseif spec.Kind ~= "Currency" and type(value) == "string" and value ~= "" then
			table.insert(out, { Key = spec.Key, Kind = spec.Kind, Id = value, Tier = if spec.Key == "Title" then entry.TitleTier else nil })
		end
	end
	return out
end

-- true once a code's Expires has passed
function RewardsCatalog.CodeExpired(entry, now: number?): boolean
	return type(entry.Expires) == "number" and (now or os.time()) >= entry.Expires
end

function RewardsCatalog.Day(t: number): number
	return math.floor(t / 86400)
end

-- Seconds until the next UTC day.
function RewardsCatalog.SecondsLeft(t: number): number
	return (RewardsCatalog.Day(t) + 1) * 86400 - t
end

local byId = {}
for _, q in RewardsCatalog.QUEST_POOL do
	byId[q.Id] = q
end
function RewardsCatalog.GetQuest(id: string)
	return byId[id]
end

-- The day's quests: QUESTS_PER_DAY from the pool, never two on the same stat (the same for
-- everyone; DailyQuests applies a player's swap).
-- is quest `q` in the rotation on `day`? (its From day)
local function inRotation(q, day: number): boolean
	return q.From == nil or day >= q.From
end

function RewardsCatalog.QuestsFor(day: number): { any }
	local pool = {}
	for _, q in RewardsCatalog.QUEST_POOL do
		if inRotation(q, day) then
			table.insert(pool, q)
		end
	end
	local rng = Random.new(day * 31337 + 7)
	for i = #pool, 2, -1 do
		local j = rng:NextInteger(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local out, stats, songs = {}, {}, 0
	local songMax = if day >= RewardsCatalog.CARD_FIRST_DAY then RewardsCatalog.SONG_QUESTS_MAX else math.huge
	for _, q in pool do
		if #out >= RewardsCatalog.QUESTS_PER_DAY then
			break
		end
		-- "in a row" and "win" quests count the same wins, so keep them apart too
		local fam = if q.Stat == "BestRun" then "Wins" else q.Stat
		local song = RewardsCatalog.SONG_STATS[q.Stat] == true
		if not stats[fam] and not (song and songs >= songMax) then
			stats[fam] = true
			songs += if song then 1 else 0
			table.insert(out, q)
		end
	end
	return out
end

-- Where the daily login stands. `streak` = Rewards.DailyStreak, `last` = Rewards.LastDailyClaim.
-- Returns: canClaim, nextStreak (what the streak becomes on claiming), dayIndex (1 … #DAILY,
-- the step that is claimable or was claimed today; DailyWeek splits it into week + day).
function RewardsCatalog.DailyState(streak: number, last: number, now: number): (boolean, number, number)
	local today = RewardsCatalog.Day(now)
	local lastDay = if last > 0 then RewardsCatalog.Day(last) else -1000
	local steps = #RewardsCatalog.DAILY
	if lastDay == today then
		return false, streak, ((math.max(streak, 1) - 1) % steps) + 1
	end
	local nextStreak = if lastDay == today - 1 then streak + 1 else 1
	return true, nextStreak, ((nextStreak - 1) % steps) + 1
end

-- a ladder index (1 … #DAILY) → the index of its week's day 1, and the day in the week (1–7)
function RewardsCatalog.DailyWeek(index: number): (number, number)
	local day = ((index - 1) % RewardsCatalog.DAILY_DAYS) + 1
	return index - day + 1, day
end

-- "30 min" / "2 h" (potion time on the daily cards)
function RewardsCatalog.MinutesText(minutes: number): string
	return if minutes >= 60 and minutes % 60 == 0 then `{minutes // 60} h` else `{minutes} min`
end

-- a daily reward's two card lines: the big one ("500 + 30 min") and the small one under it
-- ("coins + 2× Coins potion"); one item spells its name out ("roll ticket", "2× XP potion")
function RewardsCatalog.DailyLabel(reward): (string, string)
	local parts = {} -- { big, name (alone), short (in a pair) }
	local premium = reward and RewardsCatalog.DAILY_PREMIUM[reward.Premium or ""]
	if premium then
		return premium.Big, premium.Sub
	end
	local names = { Coins = { "coins", "coins" }, Tickets = { "pack ticket", "pack tickets" }, GenPacks = { "gen pack", "gen packs" }, Upgrades = { "card upgrade", "card upgrades" } }
	local short = { Coins = "coins", Tickets = "ticket", GenPacks = "gen pack", Upgrades = "upgrade" }
	for _, r in RewardsCatalog.RewardList(reward) do
		local n = names[r.Kind]
		local amount = (string.gsub(string.reverse((string.gsub(string.reverse(tostring(r.Amount)), "(%d%d%d)", "%1,"))), "^,", "")) -- "1,000"
		table.insert(parts, { amount, n[if r.Amount == 1 then 1 else 2], short[r.Kind] .. (if r.Amount > 1 and r.Kind ~= "Coins" then "s" else "") })
	end
	for _, b in RewardsCatalog.DailyBoosts(reward) do
		local potion = if b.Kind == "Luck" then "Luck potion" else `2× {b.Kind} potion`
		table.insert(parts, { RewardsCatalog.MinutesText(b.Minutes), potion, potion })
	end
	if #parts == 1 then
		return parts[1][1], parts[1][2]
	end
	local big, small = {}, {}
	for _, p in parts do
		table.insert(big, p[1])
		table.insert(small, p[3])
	end
	return table.concat(big, " + "), table.concat(small, " + ")
end

-- the potion time in a daily reward, Coins first: { { Kind = "Coins" | "XP" | "Luck", Minutes } }
-- (Kind = the Boosts clock it adds to: Engine/BoostService)
function RewardsCatalog.DailyBoosts(reward): { { Kind: string, Minutes: number } }
	local out = {}
	for _, pair in { { "CoinsBoost", "Coins" }, { "XPBoost", "XP" }, { "LuckBoost", "Luck" } } do
		local n = reward and reward[pair[1]]
		if type(n) == "number" and n > 0 then
			table.insert(out, { Kind = pair[2], Minutes = n })
		end
	end
	return out
end

-- [[ Weeks ]]
-- Weeks run Monday 00:00 UTC to Monday. Day 0 (1 Jan 1970) was a Thursday, so day 4 is the
-- first Monday.
function RewardsCatalog.Week(t: number): number
	return math.floor((RewardsCatalog.Day(t) - 4) / 7)
end

function RewardsCatalog.WeekSecondsLeft(t: number): number
	return ((RewardsCatalog.Week(t) + 1) * 7 + 4) * 86400 - t
end

-- [[ Picking quests ]]

local function family(q): string
	-- "in a row" and "win" quests count the same wins, so keep them apart
	return if q.Stat == "BestRun" then "Wins" else q.Stat
end

-- `count` quests from `pool`, shuffled by `seed`, never two from the same family
local function pick(pool, count: number, seed: number): { any }
	local list = table.clone(pool)
	local rng = Random.new(seed)
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	local out, used = {}, {}
	for _, q in list do
		if #out >= count then
			break
		end
		if not used[family(q)] then
			used[family(q)] = true
			table.insert(out, q)
		end
	end
	return out
end

local weeklyById = {}
for _, q in RewardsCatalog.WEEKLY_POOL do
	weeklyById[q.Id] = q
end
function RewardsCatalog.GetWeeklyQuest(id: string)
	return weeklyById[id]
end

-- The week's quests (same for everyone that week).
function RewardsCatalog.WeeklyFor(week: number): { any }
	return pick(RewardsCatalog.WEEKLY_POOL, RewardsCatalog.WEEKLY_PER_WEEK, week * 7919 + 3)
end

-- Today's quests for one player: the day's 3, with their swap applied (Rewards.QuestSwapFrom
-- → QuestSwapTo, "" = none).
function RewardsCatalog.DailyQuests(day: number, swapFrom: string?, swapTo: string?): { any }
	local list = RewardsCatalog.QuestsFor(day)
	local to = swapTo and swapTo ~= "" and byId[swapTo]
	if swapFrom and swapFrom ~= "" and to then
		for i, q in list do
			if q.Id == swapFrom then
				list[i] = to
			end
		end
	end
	return list
end

-- What `fromId` could be swapped for: pool quests not on today's list, not in a family the
-- other quests already cover, and no song quest past SONG_QUESTS_MAX.
function RewardsCatalog.SwapCandidates(list: { any }, fromId: string): { any }
	local onList, families, songs = {}, {}, 0
	for _, q in list do
		onList[q.Id] = true
		if q.Id ~= fromId then
			families[family(q)] = true
			songs += if RewardsCatalog.SONG_STATS[q.Stat] then 1 else 0
		end
	end
	local out = {}
	for _, q in RewardsCatalog.QUEST_POOL do
		local songFull = RewardsCatalog.SONG_STATS[q.Stat] and songs >= RewardsCatalog.SONG_QUESTS_MAX
		if not onList[q.Id] and not families[family(q)] and not songFull and inRotation(q, RewardsCatalog.Day(os.time())) then
			table.insert(out, q)
		end
	end
	return out
end

-- [[ Rewards ]]

local REWARD_ORDER = { "Coins", "Tickets", "GenPacks", "Upgrades" }

-- { { Kind = "Coins", Amount = 75 }, … } in display order
-- xp = XP paid with it (DAILY_QUEST_XP / DAILY_BONUS_XP), listed last as { Kind = "XP" }
function RewardsCatalog.RewardList(reward, xp: number?): { { Kind: string, Amount: number } }
	local out = {}
	for _, kind in REWARD_ORDER do
		local n = reward and reward[kind]
		if type(n) == "number" and n > 0 then
			table.insert(out, { Kind = kind, Amount = n })
		end
	end
	if xp and xp > 0 then
		table.insert(out, { Kind = "XP", Amount = xp })
	end
	return out
end

-- "+75 coins · +1 ticket" (toasts)
function RewardsCatalog.RewardText(reward): string
	local names = { Coins = { "coin", "coins" }, Tickets = { "ticket", "tickets" }, GenPacks = { "gen pack", "gen packs" }, Upgrades = { "upgrade", "upgrades" } }
	local parts = {}
	for _, r in RewardsCatalog.RewardList(reward) do
		table.insert(parts, `+{r.Amount} {names[r.Kind][if r.Amount == 1 then 1 else 2]}`)
	end
	local premium = reward and RewardsCatalog.DAILY_PREMIUM[reward.Premium or ""]
	if premium then
		table.insert(parts, `+1 {premium.Big}`)
	end
	return table.concat(parts, " · ")
end

local byLevel = {}
for _, r in RewardsCatalog.LEVEL_REWARDS do
	byLevel[r.Level] = r
end
function RewardsCatalog.LevelReward(level: number)
	return byLevel[level]
end

-- keep the coin caps honest
for _, q in RewardsCatalog.QUEST_POOL do
	assert((q.Reward.Coins or 0) <= RewardsCatalog.DAILY_COIN_CAP, `RewardsCatalog: {q.Id} pays over the daily cap`)
end
for _, q in RewardsCatalog.WEEKLY_POOL do
	assert((q.Reward.Coins or 0) <= RewardsCatalog.WEEKLY_COIN_CAP, `RewardsCatalog: {q.Id} pays over the weekly cap`)
end
for _, r in RewardsCatalog.LEVEL_REWARDS do
	assert((r.Reward.Coins or 0) <= RewardsCatalog.LEVEL_COIN_CAP, `RewardsCatalog: level {r.Level} pays over the level cap`)
end

return RewardsCatalog
