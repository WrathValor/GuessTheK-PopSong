--| removecard
-- Takes a binder card away (every copy, its serials and pin). A One of One the player owned goes
-- back to unclaimed, so it can be pulled or gifted again.
--   removecard me twice-mina-for-you:mina:oneofone

return {
	Name = "removecard",
	Aliases = {},
	Description = "Takes every copy of a binder card away; a One of One goes back to unclaimed.",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" },
		{ Type = "string", Name = "card", Description = "Card id (album:member:rarity)" },
	},
}
