--| KISS OF LIFE
-- S2 · 5th gen girl group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "KISS OF LIFE",
	GroupType = "Girl",
	Generation = "5th",
	Colour = "FFA7C4", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("FF7AA8"), Color3.fromHex("D9124F")), -- no official colour: lip pink to red
	Status = "Active",
	PackArt = "rbxassetid://132641805676583", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Midas Touch",
			Year = 2024,
			MusicId = "rbxassetid://131017488124447",
			Volume = 0.85,
			PlaybackSpeed = 0.73,
			TimePosition = 5,
			ChorusPosition = 41.1,
		},
		{
			Name = "Sticky",
			Year = 2024,
			MusicId = "rbxassetid://104005566175394",
			Volume = 0.85,
			PlaybackSpeed = 0.95,
			TimePosition = 20,
			ChorusPosition = 50.3,
		},
		{
			Name = "Shhh",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2023,
			MusicId = "rbxassetid://129062581457032",
			PlaybackSpeed = 0.70,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Bye My Neverland",
			Year = 2023,
			MusicId = "rbxassetid://97913366435380",
			Volume = 1.3,
			PlaybackSpeed = 0.69,
			TimePosition = 2,
			ChorusPosition = 23.6,
		},
		{
			Name = "Bad News",
			Year = 2023,
			MusicId = "rbxassetid://118693390127363",
			Volume = 0.7,
			PlaybackSpeed = 0.71,
			TimePosition = 0.5,
			ChorusPosition = 20.6,
		},
		{
			Name = "Nobody Knows",
			Year = 2023,
			MusicId = "rbxassetid://78812865021281",
			PlaybackSpeed = 0.6,
			TimePosition = 1,
			ChorusPosition = 32.5,
		},
		{
			Name = "Nothing",
			Year = 2024,
			MusicId = "rbxassetid://76084791744953",
			PlaybackSpeed = 0.59,
			TimePosition = 1,
			ChorusPosition = 45,
		},
		{
			Name = "Igloo",
			Year = 2024,
			MusicId = "rbxassetid://117286666714509",
			PlaybackSpeed = 0.92,
			TimePosition = 2,
			ChorusPosition = 22.4,
		},
		{
			Name = "Lips Hips Kiss",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2025,
			MusicId = "rbxassetid://90986436397611",
			PlaybackSpeed = 0.76,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Get Loud",
			Year = 2024,
			MusicId = "rbxassetid://120768653008885",
			Volume = 0.75,
			PlaybackSpeed = 0.47,
			TimePosition = 1,
			ChorusPosition = 32.7,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "kissoflife-lose-yourself",
			Name = "Lose Yourself",
			Year = 2024,
			Colour = "C0D4ED",
			Cover = "rbxassetid://77086437956172",
			Songs = { "Get Loud", "Igloo" },
			Members = { "JULIE", "NATTY", "BELLE", "HANEUL" },
			Art = {
				["BELLE"] = "rbxassetid://92096437601102",
				["HANEUL"] = "rbxassetid://73580497602775",
				["JULIE"] = "rbxassetid://131818884565549",
				["NATTY"] = "rbxassetid://103601341142949",
			},
		},
	},
}
