--| NpcConstants
-- The street NPCs (design boards "108 · NPC name tag", "109 · NPC dialogue"). Each lives in
-- Workspace.Map.StreetMachines under its key (a rig built in Studio, with the B name tag over
-- its head: DialogueController/Build.NpcTag). Pressing E on one (Client/StreetScreens) opens
-- the Dialogue frame: its name + job, its line, and its options.
--   Option.Open  = { frame, opts } the interface frame the option opens
--   Option.Soon  = true: shown with a SOON chip and can't be picked yet
--   Colour       = the job ribbon's colour (it says what they do: mint = trade-ins, lilac = the market,
--                  pink = the fan room apartments)
--   Idle         = the animation each client loops on the NPC (Client/StreetScreens)

return table.freeze({
	TradeIn = table.freeze({
		Name = "Martin",
		Job = "Duplicate Exchanger",
		Colour = "A7E9B8",
		Portrait = "B9A6FF", -- the portrait's backdrop
		Idle = "rbxassetid://107905637452141", -- (Masc_HandsInPockets: seamless loop)
		Line = "Got duplicates gathering dust? Hand me your spares and I'll swap them for something rarer. Or I can make a card you love even better.",
		Options = table.freeze({
			table.freeze({ Label = "Trade-in", Sub = "Spares for a rarer card", Colour = "A7E9B8", Open = { "Albums", { Page = "Trade" } } }),
			table.freeze({ Label = "Upgrades", Sub = "Level up a card you own", Colour = "B9A6FF", Open = { "Albums", { Page = "Upgrades" } } }),
		}),
	}),
	Market = table.freeze({
		Name = "Lia",
		Job = "Trade & Auctions",
		Colour = "B9A6FF",
		Portrait = "FFE07A",
		Idle = "rbxassetid://91586078007512", -- (Fem_IdolPose: seamless loop)
		Line = "Looking for a card you're missing? Buy it now, or make the seller an offer with your own cards and coins. Got spares? List them here.",
		Options = table.freeze({
			table.freeze({ Label = "Trade", Sub = "Buy, sell and make offers", Colour = "B9A6FF", Open = { "Market", "Browse" } }),
			table.freeze({ Label = "Auctions", Sub = "Bid against other fans", Colour = "FFE07A", Soon = true }),
		}),
	}),
	-- outside the Starlight Ent. agency (Map…Buildings.S3_StageShop): idol schedules (Controllers/SchedulesController)
	-- (the Agency mode playtests are hidden for now, see below)
	Agency = table.freeze({
		Name = "Jae",
		Job = "Idol Manager",
		Colour = "9ED8F5",
		Portrait = "FF9EC4",
		Idle = "rbxassetid://107905637452141", -- (Masc_HandsInPockets: seamless loop)
		Line = "My idols are always on the move! Lend me a spare card and I'll book them a radio spot or a fansign. They come back with coins, card points and more.",
		Options = table.freeze({
			table.freeze({ Label = "Schedules", Sub = "Send spare cards on jobs", Colour = "9ED8F5", Open = { "Schedules" } }),
			-- Agency mode (Controllers/AgencyController) and its Rehearsal (Controllers/AgencyEventController)
			-- are hidden for now while the core game gets polished: uncomment these two to bring them back
			-- table.freeze({ Label = "My agency", Sub = "Sign trainees, debut a group", Colour = "B9A6FF", Open = { "Agency" } }),
			-- table.freeze({ Label = "Rehearsal", Sub = "Agency test: formation drill", Colour = "A7E9B8", Open = { "AgencyEvent", { Event = "Rehearsal" } } }),
		}),
	}),
	-- behind the lobby desk of the fan room apartments (팬룸 맨션, Map…Buildings.N6_FanRooms)
	Apartments = table.freeze({
		Name = "Leo",
		Job = "Apartment Manager",
		Colour = "FF9EC4",
		Portrait = "9ED8F5",
		Idle = "rbxassetid://128041767310312", -- (Masc_AthleticReady: seamless loop)
		Line = "Welcome to 팬룸 맨션! Every fan here gets a room of their own. Fill it with furniture, put your best cards on show, and drop in on your friends' rooms.",
		Options = table.freeze({
			table.freeze({ Label = "My room", Sub = "Walk in, or visit someone", Colour = "FFE07A", Open = { "Rooms" } }),
			table.freeze({ Label = "Decorate", Sub = "Furniture and paint", Colour = "B9A6FF", Open = { "Decorate" } }),
			table.freeze({ Label = "Build", Sub = "Walls, floor, a bigger room", Colour = "9ED8F5", Open = { "Decorate", { Tab = "Build" } } }),
		}),
	}),
})
