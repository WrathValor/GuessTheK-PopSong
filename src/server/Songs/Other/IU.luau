--| IU
-- Other (EDAM) · 2nd gen soloist · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "IU",
	GroupType = "Solo",
	Generation = "2nd",
	Colour = "D7C4FF", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("D7FF5A"), Color3.fromHex("A6E22E")), -- official: Neon/Lime Green
	Status = "Active",
	PackArt = "rbxassetid://100198439133850", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Winter Sleep",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2021,
			MusicId = "rbxassetid://117531319213594",
			PlaybackSpeed = 0.73,
			TimePosition = 1,
			ChorusPosition = 156,
		},
		{
			Name = "Good Day",
			Year = 2010,
			MusicId = "rbxassetid://134973663987593",
			Volume = 1.2,
			PlaybackSpeed = 0.56,
			TimePosition = 1,
			ChorusPosition = 36.8,
		},
		{
			Name = "Palette",
			Year = 2017,
			MusicId = "rbxassetid://137993352040605",
			Volume = 1.45,
			PlaybackSpeed = 0.86,
			TimePosition = 1,
			ChorusPosition = 56.8,
		},
		{
			Name = "Through the Night",
			Year = 2017,
			MusicId = "rbxassetid://75086972040445",
			Volume = 1.6,
			PlaybackSpeed = 0.78,
			TimePosition = 1,
			ChorusPosition = 96.6,
		},
		{
			Name = "Can't Love You Anymore",
			Year = 2017,
			MusicId = "rbxassetid://139010309326798",
			Volume = 1.25,
			PlaybackSpeed = 0.58,
			TimePosition = 2,
			ChorusPosition = 34.7,
		},
		{
			Name = "BBIBBI",
			Year = 2018,
			MusicId = "rbxassetid://92647561930882",
			Volume = 0.8,
			PlaybackSpeed = 0.9,
			TimePosition = 2,
			ChorusPosition = 38.2,
		},
		{
			Name = "Blueming",
			Year = 2019,
			MusicId = "rbxassetid://124796582065591",
			Volume = 1.1,
			PlaybackSpeed = 0.72,
			TimePosition = 1,
			ChorusPosition = 32.6,
		},
		{
			Name = "eight",
			Year = 2020,
			MusicId = "rbxassetid://125090242223804",
			Volume = 1.85,
			PlaybackSpeed = 0.93,
			TimePosition = 2,
			ChorusPosition = 46.8,
		},
		{
			Name = "Celebrity",
			Year = 2021,
			MusicId = "rbxassetid://107775490684399",
			Volume = 0.85,
			PlaybackSpeed = 0.81,
			TimePosition = 1,
			ChorusPosition = 31,
		},
		{
			Name = "LILAC",
			Year = 2021,
			MusicId = "rbxassetid://121864471279680",
			PlaybackSpeed = 0.67,
			TimePosition = 2,
			ChorusPosition = 38.3,
		},
		{
			Name = "Love wins all",
			Year = 2024,
			MusicId = "rbxassetid://89024051383411",
			Volume = 4.4,
			PlaybackSpeed = 0.92,
			TimePosition = 2,
			ChorusPosition = 93.7,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "iu-palette",
			Name = "Palette",
			Year = 2017,
			Colour = "EDCBC0",
			Cover = "rbxassetid://89592195365051",
			Songs = { "Palette", "Through the Night", "Can't Love You Anymore" },
			Members = { "IU" },
			Versions = 5, -- photocards this era: add art as ["IU 2"] … ["IU 5"] (Songs/init.luau)
			Art = {
				["IU"] = "rbxassetid://129966933081833",
			},
		},
		{
			Id = "iu-lilac",
			Name = "LILAC",
			Year = 2021,
			Colour = "D7C4FF",
			Cover = "rbxassetid://89854645638893",
			Songs = { "LILAC", "Celebrity" },
			Members = { "IU" },
			Art = {
				["IU"] = "rbxassetid://99660033684340",
				["IU 2"] = "rbxassetid://107998022678781",
				["IU 3"] = "rbxassetid://71487355164560",
			},
			Versions = 5,
		},
	},
}
