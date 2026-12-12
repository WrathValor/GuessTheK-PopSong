--| agencytrain
-- Testing Agency mode: every idol on the roster (Agency.Idols) is trained up to their debut share
-- (Constants/AgencyConstants DEBUT_SHARE; Dance points), so the group can debut.
--   agencytrain me

return {
	Name = "agencytrain",
	Aliases = {},
	Description = "Trains every Agency idol up to debut (agency testing).",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" },
	},
}
