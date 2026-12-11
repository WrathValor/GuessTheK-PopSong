--| WaypointConstants
-- Street waypoints (design board "124 · Street waypoints"): a floating icon over every place worth
-- visiting, its name and distance under it; tap one to go there (Client/Waypoints asks,
-- Engine/WaypointService checks and moves you).
--   PLACES   in the order they're listed:
--     Key    saved nowhere, but the remote names it
--     Name   on the pill ("TRADE-IN · MARTIN")
--     Icon   the shop's round sign art (assets/ui/Map/Badge_<name>.png), Colour its ring
--     Target a path under Workspace.Map (a Model or a BasePart): the waypoint floats over it
--     Height studs above the target's pivot the icon floats (high over the shopfronts, a little
--            different per place so neighbours don't sit on one line)
--     Stand  optional { x, z } (street space, Workspace) to land on; else STAND studs in front of
--            the target, toward the street's middle (z = STREET_Z), facing it
--   FADE_NEAR  studs: closer than this the waypoint is hidden (60 studs = the pill's "20m"; the
--              NPC's own tag takes over). It fades in over the next FADE_IN studs
--   COOLDOWN   seconds between hops

return table.freeze({
	STREET_Z = 0,
	STAND = 6,
	FADE_NEAR = 60,
	FADE_IN = 9,
	COOLDOWN = 3,
	PLACES = table.freeze({
		table.freeze({ Key = "Packs", Name = "PACKS", Icon = "rbxassetid://76968882408316", Colour = "FF9EC4", Target = "StreetMachines.SongRoll", Height = 17 }),
		table.freeze({ Key = "TradeIn", Name = "TRADE-IN · MARTIN", Icon = "rbxassetid://97525249665278", Colour = "FFE07A", Target = "StreetMachines.TradeIn", Height = 20 }),
		table.freeze({ Key = "Market", Name = "MARKET · LIA", Icon = "rbxassetid://72590394734561", Colour = "9ED8F5", Target = "StreetMachines.Market", Height = 18 }),
		table.freeze({ Key = "Agency", Name = "AGENCY · JAE", Icon = "rbxassetid://109501086776943", Colour = "9ED8F5", Target = "StreetMachines.Agency", Height = 21 }),
		table.freeze({ Key = "DailySong", Name = "DAILY SONG", Icon = "rbxassetid://105310844319339", Colour = "FF9EC4", Target = "DailySongBooth.Jukebox", Height = 19 }),
		table.freeze({ Key = "FanRooms", Name = "FAN ROOMS · LEO", Icon = "rbxassetid://78468210045054", Colour = "FF9EC4", Target = "StreetMachines.Apartments", Height = 23 }),
		table.freeze({ Key = "PhotoBooth", Name = "PHOTO BOOTH", Icon = "rbxassetid://72343706497284", Colour = "B9A6FF", Target = "StreetMachines.PhotoBooth", Height = 20 }),
		table.freeze({ Key = "Stages", Name = "DUEL STAGES", Icon = "rbxassetid://105432130621568", Colour = "B9A6FF", Target = "DuelStages", Height = 26, Stand = table.freeze({ 1322, 0 }), Face = table.freeze({ 1352, 0 }) }),
	}),
})
