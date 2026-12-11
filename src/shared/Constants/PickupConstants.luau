--| PickupConstants
-- Street pickups (design board "125 · Street pickups"; Engine/PickupService, Client/Pickups):
-- coins, card points, spare cards and the odd ticket or pack pop up along the street. Each
-- player has their own (nobody races you for them). Small amounts and no daily cap: walking about
-- is a nice bonus, never the best way to earn.
--   SPOTS       { x, ground y, z } on the street (Workspace): where pickups can appear
-- The Shop's Street finds upgrades (Modules/Library/Upgrades, board 126) build on four of these:
-- Finds adds to LIVE, Respawn shortens RESPAWN, Magnet adds to GRAB, Lucky Finds raises the rare
-- kinds' weights.
--   LIVE        pickups out at once per player before Finds (+1 a level, 10 levels: 5 → 15)
--   RESPAWN     { min, max } seconds after one's taken before the next appears (before Respawn)
--   REACH       studs over your grab range the server still pays (lag slack)
--   GRAB        studs: the client collects when you're this close (before Magnet)
--   AWAY        seconds without walking before new ones stop spawning
--   HOP_GRACE   seconds after a waypoint hop when a grab doesn't count (walk to them)
--   KINDS       Key (saved nowhere; the model's name in ReplicatedStorage.Assets.Pickups), Weight,
--               and what it pays: Coins = { min, max }, Points = { min, max }, Card (a spare
--               Standard / Selca), Tickets, GenPacks. Rare ones glow and chime

return table.freeze({
	LIVE = 5,
	RESPAWN = table.freeze({ 20, 40 }),
	REACH = 5,
	GRAB = 5,
	AWAY = 300,
	HOP_GRACE = 3,
	FLOAT = 2.2, -- studs above the ground a pickup bobs
	SPOTS = table.freeze({ -- every 15 studs along the street: pavement (z ±12) and road (z ±5)
		table.freeze({ 1090, 2.5, -12 }), table.freeze({ 1090, 2.5, -5 }), table.freeze({ 1090, 2.5, 5 }), table.freeze({ 1090, 2.5, 12 }),
		table.freeze({ 1105, 2.5, -12 }), table.freeze({ 1105, 2.0, -5 }), table.freeze({ 1105, 2.0, 5 }), table.freeze({ 1105, 2.5, 12 }),
		table.freeze({ 1120, 2.5, -12 }), table.freeze({ 1120, 2.0, -5 }), table.freeze({ 1120, 2.0, 5 }), table.freeze({ 1120, 2.5, 12 }),
		table.freeze({ 1135, 2.5, -12 }), table.freeze({ 1135, 2.0, -5 }), table.freeze({ 1135, 2.0, 5 }), table.freeze({ 1135, 2.5, 12 }),
		table.freeze({ 1150, 2.5, -12 }), table.freeze({ 1150, 2.0, -5 }), table.freeze({ 1150, 2.0, 5 }), table.freeze({ 1150, 2.5, 12 }),
		table.freeze({ 1165, 2.5, -12 }), table.freeze({ 1165, 2.0, -5 }), table.freeze({ 1165, 2.0, 5 }), table.freeze({ 1165, 2.5, 12 }),
		table.freeze({ 1180, 2.5, -12 }), table.freeze({ 1180, 2.0, -5 }), table.freeze({ 1180, 2.0, 5 }), table.freeze({ 1180, 2.5, 12 }),
		table.freeze({ 1195, 2.5, -12 }), table.freeze({ 1195, 2.0, -5 }), table.freeze({ 1195, 2.0, 5 }), table.freeze({ 1195, 2.5, 12 }),
		table.freeze({ 1210, 2.5, -12 }), table.freeze({ 1210, 2.0, -5 }), table.freeze({ 1210, 2.0, 5 }), table.freeze({ 1210, 2.5, 12 }),
		table.freeze({ 1225, 2.5, -12 }), table.freeze({ 1225, 2.0, -5 }), table.freeze({ 1225, 2.0, 5 }), table.freeze({ 1225, 2.5, 12 }),
		table.freeze({ 1240, 2.5, -12 }), table.freeze({ 1240, 2.0, -5 }), table.freeze({ 1240, 2.0, 5 }), table.freeze({ 1240, 2.5, 12 }),
		table.freeze({ 1255, 2.5, -12 }), table.freeze({ 1255, 2.0, -5 }), table.freeze({ 1255, 2.0, 5 }), table.freeze({ 1255, 2.5, 12 }),
		table.freeze({ 1270, 2.5, -12 }), table.freeze({ 1270, 2.0, -5 }), table.freeze({ 1270, 2.0, 5 }), table.freeze({ 1270, 2.5, 12 }),
		table.freeze({ 1285, 2.5, -12 }), table.freeze({ 1285, 2.0, -5 }), table.freeze({ 1285, 2.0, 5 }), table.freeze({ 1285, 2.5, 12 }),
		table.freeze({ 1300, 2.5, -12 }), table.freeze({ 1300, 2.5, -5 }), table.freeze({ 1300, 2.5, 5 }), table.freeze({ 1300, 2.5, 12 }),
	}),
	KINDS = table.freeze({
		-- (7 Dec 2026, economy audit: Coins were 15–40, Ticket 2.5, Pack 0.5: ~2,300 coins an hour of
		-- walking, more than duels. Now ~600 an hour and ~1 ticket an hour.)
		table.freeze({ Key = "Coins", Weight = 70, Coins = table.freeze({ 4, 10 }) }),
		table.freeze({ Key = "Points", Weight = 18, Points = table.freeze({ 1, 3 }) }),
		table.freeze({ Key = "Card", Weight = 9, Card = true }),
		table.freeze({ Key = "Ticket", Weight = 1, Tickets = 1, Rare = true }),
		table.freeze({ Key = "Pack", Weight = 0.15, GenPacks = 1, Rare = true }),
	}),
	CARD_RARITIES = table.freeze({ "standard", "selca" }),
})
