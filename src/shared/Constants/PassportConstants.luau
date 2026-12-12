--| PassportConstants
-- The first-join tutorial, "First day in Seoul" (design boards 141a–i): a cold-open guess, then
-- six stamps on the Seoul Passport, one per place on the street, then the finale.
-- TutorialController/Flow walks it; Engine/Passport pays it (via SettingsService).
--   STAMPS      in route order (map order from spawn: the Packs machine is right by it):
--     Key       the stamp's id (saved as Rewards.Claimed "Stamp_<Key>", the Onboard step name)
--     Word      on the stamp and the passport slot
--     Icon      the stamp's icon (Packs, Binder, Events: their HUD buttons' art; Stages, Play,
--               Rooms: assets/ui/Passport, made Dec 2026 in the same style)
--     Colour    the stamp's ink
--     Waypoint  the street waypoint the trail leads to (WaypointConstants key), if it's a place
--   GUESS_SONGS the cold open's song: one of these mega hits, so nobody's stumped (the three
--               wrong answers come from the same list, so every card has its album art)
--   ART         each GUESS_SONGS song's album cover (assets/song_art, uploaded 11 Dec 2026)
--   CLIP        seconds the cold open's clip plays (they can answer any time; the reveal plays
--               the chorus)
--   COINS       per stamp (and for the guess), once each, ever
--   ROOM_GIFT   the furniture (FurnitureConstants ids) a new player gets at the Rooms stop, one of
--               each, once ever (Rewards.Claimed "RoomGift")
--   REWARD      the finale (once, ever): coins, pack tickets, a gen pack (Currencies.GenPacks)
--               and XP; SkipTickets: what "I've played before" / Skip still gets, once

local DuelConstants = require(script.Parent.DuelConstants)

return table.freeze({
	STAMPS = table.freeze({
		table.freeze({ Key = "Packs", Word = "PACKS", Colour = "FF9EC4", Icon = "rbxassetid://91499562174663", Waypoint = "Packs" }),
		table.freeze({ Key = "Binder", Word = "BINDER", Colour = "FFE07A", Icon = "rbxassetid://117698097103164" }),
		table.freeze({ Key = "Stages", Word = "STAGES", Colour = "B9A6FF", Icon = "rbxassetid://84493641789521", Waypoint = "Stages" }),
		table.freeze({ Key = "Play", Word = "PLAY", Colour = "FF5A4E", Icon = "rbxassetid://125692258884563" }),
		table.freeze({ Key = "Rooms", Word = "ROOMS", Colour = "9ED8F5", Icon = "rbxassetid://116385992342323", Waypoint = "FanRooms" }),
		table.freeze({ Key = "Events", Word = "EVENTS", Colour = "A7E9B8", Icon = "rbxassetid://100605564771296" }),
	}),
	GUESS_SONGS = DuelConstants.TUTORIAL_SONGS,
	ART = table.freeze({
		["Dynamite - BTS"] = "rbxassetid://77437383676197",
		["DDU-DU DDU-DU - BLACKPINK"] = "rbxassetid://116578686727954",
		["Gee - Girls' Generation"] = "rbxassetid://88185160990440",
		["Super Shy - NewJeans"] = "rbxassetid://128822373090887",
		["Fancy - TWICE"] = "rbxassetid://122025930272680",
		["Next Level - aespa"] = "rbxassetid://127786307297946",
		["How You Like That - BLACKPINK"] = "rbxassetid://97749612742949",
		["Hype Boy - NewJeans"] = "rbxassetid://78813174789292",
		["FANTASTIC BABY - BIGBANG"] = "rbxassetid://99110706626332",
	}),
	CLIP = 8,
	COINS = 25,
	ROOM_GIFT = table.freeze({ "BeanBag", "NeonHeart", "Lightstick", "SideTable", "Cactus" }),
	REWARD = table.freeze({ Coins = 500, Tickets = 3, GenPacks = 1, XP = 50, SkipTickets = 1 }),
	STAGE_RADIUS = 16, -- studs from a duel stage's middle that count as standing on it
	NEAR = 14, -- studs from a place that count as arrived
})
