--| resetonboard
-- Makes a player new to the onboarding (TutorialController/Flow, the Seoul Passport) again: no
-- saved step, no stamps, the finale's rewards claimable again, no bias and the free first pack
-- unused (so the Packs stop runs group → pack → bias). Tells you what was there first.
-- Rejoin after (the onboarding starts on join).

return {
	Name = "resetonboard",
	Aliases = {},
	Description = "Starts the onboarding over as a new player (rejoin after).",
	Group = "Testing",
	Args = {
		{ Type = "players", Name = "players", Description = "Who" }
	},
}
