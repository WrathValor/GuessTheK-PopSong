--| givespares
-- Testing trade-ins: sets how many copies you have of every card of one group at one rarity
-- (each album with art, each member), up to Rainbow. Numbered rarities (Fansign and up) aren't
-- allowed: they need serials.
--   givespares me BTS store 4
--   givespares me BTS store 0      (takes them all away again)

return {
	Name = "givespares",
	Aliases = {},
	Description = "Sets your copies of every card of a group at one rarity (trade-in testing).",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" },
		{ Type = "string", Name = "group", Description = "Group (artist name)" },
		{ Type = "string", Name = "rarity", Description = "standard | selca | store | luckydraw" },
		{ Type = "integer", Name = "copies", Description = "Copies of each card (0 to 5)" },
	},
}
