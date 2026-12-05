--| givecardpoints
-- Testing card upgrades: sets your card points (Inventory.CardPoints), the currency for levelling
-- and rerolling upgrades (Engine/CardUpService).
--   givecardpoints me 2000

return {
	Name = "givecardpoints",
	Aliases = {},
	Description = "Sets your card points (card upgrade testing).",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" },
		{ Type = "integer", Name = "points", Description = "Card points" },
	},
}
