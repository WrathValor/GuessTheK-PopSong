--| MONSTA X
-- Starship · 3rd gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "MONSTA X",
	GroupType = "Boy",
	Generation = "3rd",
	Colour = "A9B8E6", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromHex("4B1C6E")), ColorSequenceKeypoint.new(0.5, Color3.fromHex("1E2A78")), ColorSequenceKeypoint.new(1, Color3.fromHex("0E1640")) }), -- darker take on their purple/navy Pantones
	Status = "Active",
	PackArt = "rbxassetid://133767180899142", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Shoot Out",
			Draft = true, -- audio didn't load in game (2026-11-01): re-upload / check permissions
			Year = 2018,
			MusicId = "rbxassetid://89898717519136",
			PlaybackSpeed = 0.78,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "HERO",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2015,
			MusicId = "rbxassetid://78843678887681",
			PlaybackSpeed = 0.75,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Beautiful",
			Year = 2017,
			MusicId = "rbxassetid://116887767597033",
			PlaybackSpeed = 0.75,
			TimePosition = 1,
			ChorusPosition = 32.2,
		},
		{
			Name = "DRAMARAMA",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2017,
			MusicId = "rbxassetid://102463289157406",
			PlaybackSpeed = 0.77,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Jealousy",
			Year = 2018,
			MusicId = "rbxassetid://130381937711292",
			Volume = 1.35,
			PlaybackSpeed = 0.65,
			TimePosition = 1,
			ChorusPosition = 34.6,
		},
		{
			Name = "Alligator",
			Year = 2019,
			MusicId = "rbxassetid://75938919730666",
			Volume = 0.8,
			PlaybackSpeed = 0.93,
			TimePosition = 2,
			ChorusPosition = 29.8,
		},
		{
			Name = "FOLLOW",
			Year = 2019,
			MusicId = "rbxassetid://130392250251405",
			PlaybackSpeed = 0.95,
			TimePosition = 2,
			ChorusPosition = 58.5,
		},
		{
			Name = "Love Killa",
			Year = 2020,
			MusicId = "rbxassetid://71645790505062",
			Volume = 0.75,
			PlaybackSpeed = 0.62,
			TimePosition = 3,
			ChorusPosition = 28.5,
		},
		{
			Name = "GAMBLER",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2021,
			MusicId = "rbxassetid://74665693836425",
			PlaybackSpeed = 0.80,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Rush Hour",
			Year = 2021,
			MusicId = "rbxassetid://120575811081939",
			PlaybackSpeed = 0.79,
			TimePosition = 0.8,
			ChorusPosition = 0,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "monstax-the-connect",
			Name = "THE CONNECT : DEJAVU",
			Year = 2018,
			Colour = "C0EDD7",
			Cover = "rbxassetid://102935852353268",
			Songs = { "Jealousy", "Shoot Out", "Beautiful", "DRAMARAMA" },
			Members = { "SHOWNU", "WONHO", "MINHYUK", "KIHYUN", "HYUNGWON", "JOOHEON", "I.M" },
			Art = {
				["HYUNGWON"] = "rbxassetid://86390288405642",
				["I.M"] = "rbxassetid://139812151930262",
				["JOOHEON"] = "rbxassetid://112341348475944",
				["KIHYUN"] = "rbxassetid://112157276991940",
				["MINHYUK"] = "rbxassetid://88398523635990",
				["SHOWNU"] = "rbxassetid://90063494209421",
				["WONHO"] = "rbxassetid://127006868974209",
			},
		},
	},
}
