--| finishschedules
-- Testing idol schedules: every card out on a job comes back now (Inventory.Schedules: each
-- slot's end time set to now; collect as usual, Engine/ScheduleService).
--   finishschedules me

return {
	Name = "finishschedules",
	Aliases = {},
	Description = "Finishes every idol schedule now (schedule testing).",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" },
	},
}
