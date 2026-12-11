--| NewJeans
-- HYBE · 4th gen girl group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "NewJeans",
	GroupType = "Girl",
	Generation = "4th",
	Colour = "9ED8F5", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("9FD3FF"), Color3.fromHex("2D5BFF")), -- no official colour: blue from the bunny branding
	Status = "Active",
	PackArt = "rbxassetid://83918202439471", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Hype Boy",
			Year = 2022,
			MusicId = "rbxassetid://71030396348156",
			Volume = 1.45,
			AnimationId = "rbxassetid://11352873674",
			PlaybackSpeed = 0.55,
			TimePosition = 5,
			ChorusPosition = 37,
		},
		{
			Name = "Super Shy",
			Year = 2023,
			MusicId = "rbxassetid://115018926590817",
			AnimationId = "rbxassetid://14891162386",
			PlaybackSpeed = 0.55,
			TimePosition = 1,
			ChorusPosition = 42,
		},
		{
			Name = "Ditto",
			Winter = true, -- Christmas event (its winter MV)
			Year = 2022,
			MusicId = "rbxassetid://113419020431586",
			Volume = 1.8,
			PlaybackSpeed = 0.47,
			TimePosition = 2,
			ChorusPosition = 64.7,
		},
		{
			Name = "Supernatural",
			Year = 2024,
			MusicId = "rbxassetid://132825291286602",
			Volume = 1.1,
			PlaybackSpeed = 0.75,
			TimePosition = 0.5,
			ChorusPosition = 45.8,
		},
		{
			Name = "Attention",
			Year = 2022,
			MusicId = "rbxassetid://127342942786692",
			PlaybackSpeed = 0.54,
			TimePosition = 1,
			ChorusPosition = 38.7,
		},
		{
			Name = "How Sweet",
			Year = 2024,
			MusicId = "rbxassetid://79877984024692",
			PlaybackSpeed = 0.63,
			TimePosition = 10,
			ChorusPosition = 37.8,
		},
		{
			Name = "OMG",
			Year = 2023,
			MusicId = "rbxassetid://105591185899487",
			Volume = 1.5,
			PlaybackSpeed = 0.58,
			TimePosition = 1.2,
			ChorusPosition = 26.5,
		},
		{
			Name = "ETA",
			Year = 2023,
			MusicId = "rbxassetid://114492279695153",
			Volume = 1.15,
			PlaybackSpeed = 0.57,
			TimePosition = 1,
			ChorusPosition = 33.1,
		},
		{
			Name = "Bubble Gum",
			Year = 2024,
			MusicId = "rbxassetid://126750052326410",
			Volume = 1.25,
			PlaybackSpeed = 0.78,
			TimePosition = 1,
			ChorusPosition = 43.3,
		},
		{
			Name = "Cookie",
			Year = 2022,
			MusicId = "rbxassetid://103067786212012",
			PlaybackSpeed = 0.52,
			TimePosition = 1.2,
			ChorusPosition = 38.4,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Members are the era's line-up.
	-- Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "newjeans-new-jeans",
			Name = "New Jeans",
			Year = 2022,
			Colour = "C0C6ED",
			Cover = "rbxassetid://97214760703443",
			Songs = { "Attention", "Hype Boy", "Cookie" },
			Members = { "MINJI", "HANNI", "DANIELLE", "HAERIN", "HYEIN" },
			Art = { -- assets/Photocards/NewJeans/New Jeans/<member>
				["MINJI"] = "rbxassetid://124466612786221",
				["HANNI"] = "rbxassetid://116019772926447",
				["DANIELLE"] = "rbxassetid://81069640330697",
				["HAERIN"] = "rbxassetid://134318706710337",
				["HYEIN"] = "rbxassetid://109309216305679",
			},
		},
	},
}
