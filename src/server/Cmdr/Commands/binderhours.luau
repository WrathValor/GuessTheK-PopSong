--| binderhours
-- Winds the binder's clock back, as if your pins had been earning for that many more hours
-- (coins and, during an event, the event currency). For testing Collect.

return {
	Name = "binderhours",
	Aliases = {},
	Description = "Winds the binder clock back by some hours, as if the pins had been earning (testing Collect).",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" },
		{ Type = "number", Name = "hours", Description = "Hours to add" }
	},
}
