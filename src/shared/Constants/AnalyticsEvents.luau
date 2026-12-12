--| AnalyticsEvents
-- Every analytics event the game sends, in one place (Roblox AnalyticsService). Roblox's
-- limits shape this list:
--   • 100 custom event names per experience        → keep NAMES short and reuse them
--   • 3 custom fields per event (breakdowns)        → Fields = the three, in order
--   • ~8,000 field values in all, then "Other"      → no free text, no user ids in fields
--   • economy: 10 currencies, 20 transaction types, 100 item SKUs
--   • 10 funnels, 100 steps each
--   • 120 + 20 × players requests a minute per server (Engine/Analytics rate-limits)
-- Server code logs through Engine/Analytics; the client may only send the events marked
-- Client = true (through AnalyticsRemote), and only with values from Allowed when given.

local AnalyticsEvents = {}

AnalyticsEvents.Custom = {
	-- [[ Gifting ]] (Engine/GiftService)
	GiftSent = { Fields = { "Paid", "What" } }, -- value: coins spent (Coins) or 1 (Robux)
	GiftClaimed = { Fields = { "Kind", "From" } }, -- a gift claimed from the inbox (Engine/GiftInbox); From = "Dev" | "Player"
	-- [[ Rounds + games ]]
	RoundResult = { Fields = { "Song", "Result", "Tier" } }, -- value: seconds to answer (0 = no answer)
	SongStar = { Fields = { "Song" } }, -- value: the song's new star count (Modules/Library/Mastery)
	AchievementClaimed = { Fields = { "Id", "Kind" } }, -- value: points (Engine/AchievementService; Kind = Track | Album | Member | Gold | One)
	TradeIn = { Fields = { "Group", "From" } }, -- value: copies traded in (Engine/AlbumService, Kind = "Trade"; From = the rarity key)
	CardUpgraded = { Fields = { "Kind", "Rarity" } }, -- value: the level it reached (Engine/CardUpService)
	CardUpRolled = { Fields = { "Kind1", "Kind2", "How" } }, -- value: card points spent (How = First | Reroll)
	CardsMelted = { Fields = { "Points" } }, -- value: copies melted into card points
	ScheduleSent = { Fields = { "Job", "Coins" } }, -- value: the job's minutes (Engine/ScheduleService)
	Wishlisted = { Fields = { "Card" } }, -- value: 1 (Engine/WishlistService, a card added to the wishlist)
	BadgeRung = { Fields = { "Ladder", "Group" } }, -- value: the rung reached (1 Bronze … 5 Diamond, 6 Legend; Engine/LadderService)
	GameFinished = { Fields = { "Outcome", "Mode", "Packs" } }, -- value: correct answers (0-7)
	PerfectGame = { Fields = { "Mode" } },
	SoloStarted = { Fields = { "Theme", "OwnedMix" } },
	-- Rapid Fire (DuelService): a run started; a run ended (value: best streak; Capped = the
	-- daily cap cut its coins)
	RapidStarted = { Fields = {} },
	RapidFinished = { Fields = { "Capped" } },
	-- Encore Run (RapidService "Encore" mode): a run started; a run ended (value: gates cleared)
	EncoreStarted = { Fields = {} },
	EncoreFinished = { Fields = { "Capped" } },
	StreakReached = { Fields = { "Streak" } }, -- value: new win streak
	StreakLost = { Fields = { "Streak" } }, -- value: the streak that was lost
	LevelUp = { Fields = { "Title" } }, -- value: new level
	OwnedRound = { Fields = { "Whose" } }, -- a round played a song someone in the game owns
	DailySong = { Fields = { "Result", "Try" } }, -- a finished Daily Song. value: tries used; Result Solved / Missed

	-- [[ Queue ]]
	QueueJoined = { Fields = { "Stage", "How" } },
	MatchFound = { Fields = { "Stage" } }, -- value: seconds waited
	QueueLeft = { Fields = { "Stage", "When" } }, -- value: seconds waited
	SoloFromQueue = { Fields = { "How", "Stage" } }, -- value: seconds waited; How Quick (the nudge) / Picker
	-- ghost rival (DuelService.startGhost / Duels): value = seconds waited / the ghost's level;
	-- How Queue (nobody came) / Rematch (Play Again); Source Recorded / Synthetic
	GhostMatched = { Fields = { "How", "Source" } },
	GhostStarted = { Fields = { "Source" } },
	RestartHop = { Fields = {} }, -- HOP OVER NOW on the server restart banner (Engine/ShutdownService)
	GhostLimit = { Fields = {} }, -- a ghost win past GHOST_DAILY_WINS today. value: that win's number today
	-- waiting alone, moved to a real rival on another stage instead of getting a ghost
	-- (DuelService.scheduleGhost). value: seconds waited; To Waiting (someone alone) / Practice (open practice or a ghost game's results)
	RivalMoved = { Fields = { "To" } },
	SearchStarted = { Fields = {} }, -- PLAY › FIND A RIVAL: a background search began (Engine/DuelService)
	GlobalSearch = { Fields = { "Kind" } }, -- a search went global (Engine/GlobalQueue; Kind = Duel | RankedDuel | Race | RankedRace)
	GlobalMoved = { Fields = { "Kind" } }, -- matched across servers: teleported to the private match server
	SearchStagesBusy = { Fields = {} }, -- a search's ghost was due but every duel stage was taken (Engine/DuelService)
	RankedSearchStarted = { Fields = {} }, -- PLAY › Ranked › Ranked Duel: a ranked background search began
	-- Encore races (Engine/RaceService), casual and Ranked Encore. Found: value = runners;
	-- Finished: value = place, Runners = how many raced
	RaceSearch = { Fields = {} },
	RankedRaceSearch = { Fields = {} },
	RaceFound = { Fields = {} },
	RankedRaceFound = { Fields = {} },
	RaceFinished = { Fields = { "Runners" } },
	RankedRaceFinished = { Fields = { "Runners" } },
	-- the onboarding in detail (Analytics.OnboardStep / OnboardSkipped). value: seconds
	OnboardStepTime = { Fields = { "Step" } }, -- seconds from the step before to this one
	OnboardSkipped = { Fields = { "Step" } }, -- Skip pressed: the screen they were on, seconds into the onboarding
	-- stepped onto someone's open practice (Settings.SoloOpen, DuelService). When MidGame (their
	-- solo game was on: it ends after the round) / AfterGame (they were on its results)
	JoinedOpenPractice = { Fields = { "Stage", "When" } },
	RematchRequested = { Fields = { "Mode" } },
	RematchStarted = { Fields = { "Mode" } },
	InviteSent = { Fields = { "Stage" } },
	InviteResult = { Fields = { "Result", "Stage" } }, -- Accepted / Declined / Expired / Cancelled / Failed

	-- [[ Party Stages (Engine/PartyService) ]]
	PartyJoined = { Fields = { "Stage", "How" } }, -- How: Host / Walked / Invite / Request
	PartyFromDuelStage = { Fields = { "Stage" } }, -- HOST A PARTY turned a duel stage into a party stage
	PartyStarted = { Fields = { "Kind", "Pool" } }, -- value: players; Kind FFA / Duel; Pool All / Custom
	PartyFinished = { Fields = { "Kind", "Place" } }, -- value: correct answers; Place 1st … / Left

	-- [[ Shop / inventory / rewards ]]
	SongRolled = { Fields = { "Result", "Level", "Count" } }, -- Result New / Duplicate; Count "x1" / "x10"
	Equip = { Fields = { "Kind", "Item" } },
	DailyClaimed = { Fields = { "Day" } }, -- value: coins
	DailyPremium = { Fields = { "Pack" } }, -- a premium pack from the daily login (Day 7 / 14; RewardsCatalog.DAILY)
	QuestClaimed = { Fields = { "Quest" } }, -- value: coins
	SeasonClaim = { Fields = { "Kind" } }, -- value: milestone number
	SeasonMission = { Fields = { "Mission" } }, -- value: Stars paid
	CardUpgrade = { Fields = { "Song" } }, -- value: copies after
	TicketRoll = { Fields = { "Group", "Result" } }, -- Result New / Duplicate
	FirstRoll = {}, -- the tutorial's free first card was rolled (Engine/RollService)
	-- [[ K-POPPED! photocards ]] (Engine/AlbumService, BinderService, BiasService)
	AlbumOpened = { Fields = { "Album", "Rarity", "How" } }, -- one per card pulled (Album = the card's album); How Coins1 / Coins10 / Ticket / First
	CardSold = { Fields = { "Rarity", "Where" } }, -- value: coins; Where Reveal / Binder
	BinderCollected = {}, -- value: coins
	BiasPicked = { Fields = { "Group", "How" } }, -- How First / Change
	QuestBonusClaimed = {},
	GroupRewardClaimed = {},
	FanclubClaimed = {}, -- the Discord window's Fanclub reward paid (RewardsService); value: gen packs
	FanclubNotVerified = {}, -- a CLAIM that Bloxlink said wasn't verified yet; value 1
	-- Invite friends (Engine/ReferralService). How = LaunchData / Referred (Roblox's share link)
	ReferralJoined = { Fields = { "How" } }, -- a new player came from an invite (logged for them)
	ReferralPaid = {}, -- value: friends paid for at once (logged for the inviter)
	ReferralClaimed = { Fields = { "Milestone" } }, -- value: friends played
	CodeRedeemed = { Fields = { "Code" } }, -- value: coins
	SettingChanged = { Fields = { "Setting", "Value" } },
	BadgeEarned = { Fields = { "Badge" } }, -- Constants/BadgeCatalog Key
	QuestSwapped = { Fields = { "From", "To" } }, -- the daily quest swap
	LevelRewardClaimed = { Fields = { "Level" } }, -- value: coins
	-- a coin purchase in the shop (Engine/ShopService). value: the buyer's level. Kind Set /
	-- Stage / Mic / Banner / Photocard / StyleSet; Rarity Common … Legendary, or Regular /
	-- Animated for banners + photocards
	ItemBought = { Fields = { "Kind", "Rarity", "Item" } },
	-- the first stage / mic / set of a rarity a player has ever bought (value: their level), so
	-- "how long until a first Legendary" is a chart
	FirstOfRarity = { Fields = { "Rarity", "Kind" } },
	-- a Robux purchase prompt closed (Engine/ShopService). Product = the catalog id
	-- (Coins1000, Debut, Tickets5…); Kind Coins / Tickets / Upgrades / Bundle / Pass / Streak
	RobuxPrompt = { Fields = { "Product", "Kind", "Result" } }, -- Result Bought / Cancelled

	-- [[ Economy guards (DuelService/Rewards) ]]
	SuspectGame = { Fields = { "Pattern" } }, -- Scoring.Suspect flagged a duel (Instant / Slow); value: rounds that fit
	RivalLimit = { Fields = { "Outcome" } }, -- coins halved by the same-rival guard; value: duels vs them today

	-- [[ From the client ]]
	ScreenOpened = { Fields = { "Screen" }, Client = true, Allowed = {
		Screen = { "Shop", "Roll", "Inventory", "Index", "Rewards", "News", "Settings", "Queue", "Results", "SaveStreak", "Tutorial", "Party", "Profile", "PlayerCard", "Invite", "Market",
			-- K-POPPED! screens (controller names: Albums is the Packs screen)
			"Albums", "Binder", "Events", "Gifts", "DailyLogin", "DailySong", "Season", "Discord", "Play", "Rapid", "Encore" },
	} },
	ShopTabOpened = { Fields = { "Tab" }, Client = true, Allowed = {
		-- the sidebar's tabs (ShopController TABS); the old ones stay so past data still reads
		Tab = { "Featured", "Upgrades", "Stage", "Profile", "Boosts", "Coins", "Perks", "Bundles", "Looks", "Codes" },
	} },
	SoloPickerOpened = { Client = true },
	-- the Save Streak popup answered (value: the streak on offer); shown = ScreenOpened SaveStreak
	SaveStreakOffer = { Fields = { "Result" }, Client = true, Allowed = {
		Result = { "Bought", "Cancelled", "NoThanks", "VIPFree" },
	} },
	-- the Invite Friends button opened Roblox's invite pop-up (or couldn't)
	InvitePrompt = { Fields = { "Result" }, Client = true, Allowed = {
		Result = { "Opened", "Unavailable" },
	} },
	-- a Robux offer tapped outside the shop (Money boards); value 1. Where = the moment
	MoneyOffer = { Fields = { "Offer", "Where" }, Client = true, Allowed = {
		Offer = { "DoubleCoins", "Starter", "Coins", "Tickets", "VIP" },
		Where = { "Results", "Popup", "HUD", "Short" },
	} },
	-- the second favourite ask answered (FavouriteAskController); value 1
	FavouriteAsk = { Fields = { "Result" }, Client = true, Allowed = {
		Result = { "Favourite", "NotNow" },
	} },
	-- the daily login pop-up opened on join (DailyLoginController); value 1
	DailyLoginPopup = { Fields = { "From" }, Client = true, Allowed = {
		From = { "Join" },
	} },
	-- DOUBLE IT tapped on the daily login (DailyLoginController; the purchase itself is a Robux
	-- product, RewardsCatalog.DAILY_DOUBLE); value 1
	DailyDoubleOpened = { Client = true },
	-- the Discord window opened by itself for a player who could claim the Fanclub reward
	-- (DiscordController); value: which time (1–3)
	DiscordAsk = { Client = true },
	GroupJoinPrompt = { Fields = { "Result" }, Client = true, Allowed = {
		Result = { "Joined", "AlreadyMember", "Pending", "Cancelled", "Error" },
	} },
	ClipFailed = { Fields = { "Song", "Reason" }, Client = true, Allowed = {
		Reason = { "NotLoaded", "PastEnd", "FetchFailed" },
	} }, -- Song is checked against the library on the server
	ClipLoadTime = { Fields = { "Song" }, Client = true }, -- value: seconds until the clip was ready
}

-- Coins + XP are the "currencies" in the Economy dashboard (TransactionType + Sku below), with
-- Tickets + Upgrades from rewards and Robux bundles. Roblox keeps only 100 SKUs per experience,
-- so SKUs are kinds, not items: shop sinks use the rarity ("Legendary", "Animated"), Robux
-- sources the product kind ("CoinBundle"), the season track "Track". Per-item detail is in the
-- ItemBought / RobuxPrompt events instead.
AnalyticsEvents.Currencies = { Coins = "Coins", XP = "XP", Tickets = "Tickets", GenPacks = "GenPacks", Upgrades = "Upgrades",
	-- the live event's (Constants/LiveEvents): its currency (Snowflakes) and its unopened packs
	EventCurrency = "EventCurrency", EventPacks = "EventPacks" }
AnalyticsEvents.Transactions = {
	-- sources
	DuelWin = "DuelWin",
	DuelLoss = "DuelLoss",
	DuelDraw = "DuelDraw",
	Perfect = "PerfectBonus",
	Solo = "Solo",
	Party = "PartyMatch",
	Daily = "DailyReward",
	Quest = "Quest",
	QuestBonus = "QuestBonus",
	Group = "GroupReward",
	Referral = "Referral", -- the welcome gift + the inviter's per-friend coins
	LikeGoal = "LikeGoal", -- a like goal hit: everyone's reward
	VIPDaily = "VIPDaily", -- the VIP Pass's free roll ticket each day
	Robux = "RobuxBundle",
	Onboard = "Onboarding", -- the onboarding's gifts: 500 for the first upgrade, the All set rewards
	MarketSale = "MarketSale", -- a card sold on the Market, collected (sku: its rarity)
	MarketBuy = "MarketBuy", -- (a sink) a card bought on the Market (sku: its rarity)
	Agency = "Agency", -- an Agency event's coins (sku: the event key)
	-- sinks
	ShopSet = "ShopSet",
	Gift = "Gift", -- a coin item gifted to someone (sku: Set / Stage / Mic / StyleSet / Banner / Photocard)
	ShopStage = "ShopStage",
	RoomFurniture = "RoomFurniture", -- furniture bought for a fan room, paid on SAVE (sku: the piece's id, or "mixed")
	RoomSize = "RoomSize", -- a bigger fan room (sku: the size)
	AgencyRoom = "AgencyRoom", -- an agency room bought or made bigger (sku: "<room>:<size>")
	AgencyFurniture = "AgencyFurniture", -- furniture + Build options for an agency room, paid on SAVE
	ShopMic = "ShopMic",
	SeasonTrack = "SeasonTrack", -- (a source: milestone coins)
	Achievement = "Achievement", -- source: an achievement claimed (sku: its id, "T:PackOpener:3" for a track tier)
	ShopStyleSet = "ShopStyleSet", -- banner + photocard together
	ShopStyleBanner = "ShopStyleBanner",
	ShopStylePhotocard = "ShopStylePhotocard",
	ShopSong = "ShopSong",
	ShopPack = "ShopPack",
	Roll = "SongRoll", -- also the Tickets sink (sku TicketRoll) and the Upgrades sink (sku CardUpgrade):
	-- Roblox allows 20 transaction types per experience and this list is past that already
	RollRefund = "RollRefund", -- source: coins back for duplicates
	-- K-POPPED! (SongRoll + RollRefund retire with the song roll, which keeps the count in check)
	Album = "Album", -- sink: photocard pulls (sku Coins1 / Coins10; Tickets sku Ticket)
	CardSell = "CardSell", -- source: selling a card, or copies past Rainbow (sku: the rarity key)
	Binder = "Binder", -- source: collecting binder earnings (and group badge rungs, sku Badge)
	-- the live event (Engine/EventService, AlbumService): EventCurrency / EventPacks flows
	EventMission = "EventMission", -- source: a mission's reward (sku Daily / Event)
	EventShop = "EventShop", -- sink: Snowflakes spent in the event's shop (sku: the item's Kind)
	EventPack = "EventPack", -- sink: an event pack opened (EventPacks)
	Upgrade = "Upgrade", -- sink: a coin upgrade level (sku Upgrade<Key>)
	GuessDrop = "GuessDrop", -- source: a pack ticket for every DuelConstants.GUESS_DROP.EVERY right answers (sku: the mode)
}

-- What Roblox is actually sent. It keeps only 20 transaction types, and the names above (plus
-- the literal ones some services pass: "Advent", "Code", …) are well past that, so each maps to
-- one of these 14 and the SKU keeps the detail. Shop = true: the SKU becomes the old name minus
-- "Shop" (ShopStage → Stage), since the rarity is in ItemBought already. A name not listed here
-- is sent as it is (Engine/Analytics warns in Studio, so add it).
AnalyticsEvents.TransactionTypes = {
	-- playing: every game's coins + XP (sku: the outcome, PerfectBonus, or the mode for XP)
	DuelWin = "Game", DuelLoss = "Game", DuelDraw = "Game", PerfectBonus = "Game", Solo = "Game", PartyMatch = "Game", GuessDrop = "Game",
	-- daily things
	DailyReward = "DailyReward", VIPDaily = "DailyReward",
	-- quests + progression
	Quest = "Quest", QuestBonus = "Quest",
	LevelReward = "Progression", SeasonTrack = "Progression", Achievement = "Progression",
	-- one-off and social rewards
	GroupReward = "Bonus", Fanclub = "Bonus", Code = "Bonus", Referral = "Bonus", LikeGoal = "Bonus", Onboarding = "Bonus",
	-- Robux
	RobuxBundle = "RobuxBundle",
	-- the Market (source: a sale collected; sink: a card bought)
	MarketSale = "Market", MarketBuy = "Market",
	-- coin shop cosmetics (sku: Set / Stage / Mic / StyleSet / StyleBanner / StylePhotocard)
	ShopSet = { Type = "ShopCosmetic", Shop = true }, ShopStage = { Type = "ShopCosmetic", Shop = true },
	ShopMic = { Type = "ShopCosmetic", Shop = true }, ShopStyleSet = { Type = "ShopCosmetic", Shop = true },
	ShopStyleBanner = { Type = "ShopCosmetic", Shop = true }, ShopStylePhotocard = { Type = "ShopCosmetic", Shop = true },
	Gift = "Gift",
	Upgrade = "Upgrade", SongRoll = "Upgrade", -- (SongRoll: what upgrades were logged as before)
	-- photocards (ShopPack / RollRefund / ShopSong: the old song roll's, kept in case one turns up)
	Album = "Album", ShopPack = "Album",
	CardSell = "CardSell", RollRefund = "CardSell",
	ShopSong = { Type = "ShopCosmetic", Shop = true },
	Binder = "Binder",
	-- fan rooms: furniture + Build-mode options (paid on SAVE), bigger rooms
	RoomFurniture = "FanRoom", RoomSize = "FanRoom",
	AgencyRoom = "Agency", AgencyFurniture = "Agency",
	-- the live event
	EventMission = "Event", EventShop = "Event", EventPack = "Event", Advent = "Event", WinterRound = "Event",
}

-- Funnels (10 max; all 10 used). Onboarding uses Roblox's own onboarding funnel: once per player, and
-- logging a step marks every step before it as done, so it only holds the first-game path,
-- in the order everyone walks it. Things that can happen at any time (opening the shop,
-- buying, the daily claim, rolling) stay out of it: they'd tick the earlier steps for players
-- who never played. They have their own events (ScreenOpened, Economy, DailyClaimed, SongRolled).
-- (2 Dec 2026: the first session is cards first now. Was Joined, SteppedOnStage, AnsweredRound,
-- FinishedGame, FinishedRealDuel, WonRealDuel: Creator Hub reads steps by number, so compare
-- from this update on.)
AnalyticsEvents.Onboarding = {
	"Joined",
	"PickedBias", -- a first bias (Engine/BiasService)
	"OpenedFirstPack", -- any pack: the free first one, a free pack, a ticket, bought (Engine/AlbumService)
	"PinnedCard", -- a card pinned, by hand or by auto-pin (Engine/BinderService)
	"CollectedCoins", -- the binder's coins collected (Engine/BinderService)
	"BoughtPackWithCoins", -- a pack bought with coins (Engine/AlbumService)
	"FinishedGame", -- any game: the tutorial, solo practice or a duel
	"FinishedRealDuel", -- a game against real players (a 1v1 or a party), not solo / tutorial
	"WonRealDuel",
}
AnalyticsEvents.Funnels = {
	Duel = { "Queued", "Matched", "Round1", "Round4", "Round7", "Results", "Rematch" },
	Solo = { "PickerOpened", "Started", "Round1", "Round7", "Results", "PlayedAgain" },
	-- one per storefront visit: opened a screen that sells Robux items (Shop, Packs, Events, Save
	-- Streak) or tapped a Robux offer (MoneyOffer) → a Robux prompt came up → bought
	-- (Engine/Analytics starts it, Engine/ShopService logs the prompt)
	Robux = { "ShopOpened", "Prompted", "Bought" },
	-- the first-join tutorial, one session per player (their UserId). Skipping it is the
	-- "Tutorial" "Skipped" setting event (SettingsService).
	Tutorial = { "Started", "Finished" },
	-- the onboarding (TutorialController/Flow), one session per player (their UserId). Since 11 Dec
	-- 2026 the Seoul Passport (boards 141a–i): the cold-open guess, then a step per stamp. Stops a
	-- player already has (a resumed run) are missing. Skipping it is the "Onboard" "Skipped" setting
	-- event. (Was Welcome, Bias, FirstPack, Pin, Upgrade, Practice, FreePacks, Collect, Done.)
	Onboard = { "Guess", "Packs", "FirstPack", "Binder", "Stages", "Play", "Rooms", "Events", "Done" },
	-- the same onboarding in detail (Analytics.OnboardStep, one session per player): each screen
	-- shown, then the thing it asks for done, so the gap shows which instruction loses people.
	-- Logged only while the onboarding runs; steps a player skips past (a bias already picked,
	-- returning players' Practice / Collect) are just missing. Started = past the Welcome card.
	-- Each step also sends OnboardStepTime (seconds since the step before); Skip sends
	-- OnboardSkipped (the screen they were on, seconds into the onboarding). Added 2 Dec 2026.
	OnboardSteps = {
		"GuessShown", "Started", "PacksShown", "GroupPicked", "FirstPackOpened", "BinderShown", "Pinned",
		"StagesShown", "StagesDone", "PlayShown", "PlayDone", "RoomsShown", "RoomsDone",
		"EventsShown", "EventsDone", "Done",
		-- (the four <stop>Done steps, 12 Dec 2026: that stop's stamp landed (Engine/Passport). They
		-- renumber the steps after StagesShown, so compare from this update on)
		-- (RoomsShown took EncoreShown's place 12 Dec 2026)
		-- (Seoul Passport, 11 Dec 2026; was Welcome … UpgradeShown, UpgradeBought, FreePacksShown,
		-- FreePackOpened, CollectShown, Collected, Done)
		-- (no Practice steps: the practice game left the onboarding the day this was added; since
		-- board 98b the player picks a group for the free pack, then maybe their bias, which the
		-- BiasPicked event counts with "First")
	},
	-- one per Packs screen visit (Engine/AlbumService): opened the screen → opened any pack (free,
	-- ticket, gen pack, event) → bought one with coins → a premium pack
	Packs = { "Opened", "OpenedPack", "BoughtWithCoins", "BoughtPremium" },
	-- one per Market visit (Engine/MarketService): opened → looked at a listing → bought it
	MarketBuy = { "Opened", "ViewedCard", "Bought" },
	-- one per listing (its id; Engine/MarketService): listed → sold → the coins collected
	MarketSell = { "Listed", "Sold", "Collected" },
	-- one per player per event ("<UserId>-<event id>"; Engine/EventService): opened the Events
	-- screen → claimed a mission → bought in its shop → opened one of its packs
	Event = { "Opened", "ClaimedMission", "BoughtItem", "OpenedEventPack" },
}

return AnalyticsEvents
