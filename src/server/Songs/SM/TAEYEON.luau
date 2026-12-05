--| TAEYEON
-- SM · 2nd gen soloist (Girls' Generation's leader) · active.
-- One entry per song; see Songs/init.luau for what each field means.
-- Songs: This Christmas (Winter = true, the Christmas guessing).
-- Her photocards are live as soon as an album has art (the card bot fills the
-- versions from /cards group:TAEYEON album:<era>).

return {
	Group = "TAEYEON",
	GroupType = "Solo",
	Generation = "2nd",
	Colour = "C9E4F7", -- card art + roll glow (pastel hex)
	PackArt = "rbxassetid://94739401571853", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Status = "Active",
	Songs = {
		{
			Name = "This Christmas",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2017,
			MusicId = "rbxassetid://91613012261905",
			PlaybackSpeed = 0.86,
			TimePosition = 1,
			ChorusPosition = 138.9,
		},
		{
			Name = "INVU",
			Year = 2022,
			MusicId = "rbxassetid://74927261049583",
			PlaybackSpeed = 0.89,
			TimePosition = 1,-- TODO: tune (Song Tuner)
			ChorusPosition = 51.2,
		},
	},
	Albums = {
		{
			Id = "taeyeon-invu",
			Name = "INVU",
			Year = 2022,
			Colour = "EDC7C0",
			Cover = "rbxassetid://139646568236961",
			Songs = { "INVU" },
			Members = { "TAEYEON" },
			Art = {
				["TAEYEON"] = "rbxassetid://72013508133942",
				["TAEYEON 2"] = "rbxassetid://87404103877759",
				["TAEYEON 3"] = "rbxassetid://70377836955890",
				["TAEYEON 5"] = "rbxassetid://139620540023409",
			},
			Versions = 5,
		},
	},
}
