--| Wonder Girls
-- JYP · 2nd gen girl group · disbanded.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "Wonder Girls",
	GroupType = "Girl",
	Generation = "2nd",
	Colour = "FFB3B3", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("B23A5E"), Color3.fromHex("7A1230")), -- official: Pearl Burgundy
	Status = "Disbanded",
	PackArt = "rbxassetid://134807899813083", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Tell Me",
			Year = 2007,
			MusicId = "rbxassetid://95959806288627",
			Volume = 3.2,
			PlaybackSpeed = 0.59,
			TimePosition = 20,
			ChorusPosition = 38.8,
		},
		{
			Name = "Nobody",
			Year = 2008,
			MusicId = "rbxassetid://74578282000298",
			Volume = 1.1,
			PlaybackSpeed = 0.57,
			TimePosition = 80,
			ChorusPosition = 171,
		},
		{
			Name = "Rewind",
			Year = 2015,
			MusicId = "rbxassetid://98608115695602",
			PlaybackSpeed = 0.75,
			TimePosition = 2,
			ChorusPosition = 41.6,
		},
		{
			Name = "So Hot",
			Year = 2008,
			MusicId = "rbxassetid://77742110536373",
			Volume = 5.9,
			PlaybackSpeed = 0.7,
			TimePosition = 10,
			ChorusPosition = 67.7,
		},
		{
			Name = "Why So Lonely",
			Year = 2016,
			MusicId = "rbxassetid://113632256905594",
			Volume = 1.25,
			PlaybackSpeed = 0.59,
			TimePosition = 5,
			ChorusPosition = 65.5,
		},
		{
			Name = "Be My Baby",
			Year = 2011,
			MusicId = "rbxassetid://89709104709028",
			Volume = 1.15,
			PlaybackSpeed = 0.53,
			TimePosition = 5,
			ChorusPosition = 40.7,
		},
		{
			Name = "Irony",
			Year = 2007,
			MusicId = "rbxassetid://90193970312514",
			Volume = 2.45,
			PlaybackSpeed = 0.58,
			TimePosition = 12,
			ChorusPosition = 49.4,
		},
		{
			Name = "Like Money",
			Year = 2012,
			MusicId = "rbxassetid://81428442346736",
			Volume = 4.75,
			PlaybackSpeed = 0.67,
			TimePosition = 40,
			ChorusPosition = 66.2,
		},
		{
			Name = "I Feel You",
			Year = 2015,
			MusicId = "rbxassetid://135113096551003",
			PlaybackSpeed = 0.72,
			TimePosition = 0,
			ChorusPosition = 42,
		},
		{
			Name = "Faded Love",
			Draft = true, -- audio didn't load in game (2026-11-01): re-upload / check permissions
			Year = 2015,
			MusicId = "rbxassetid://125417241028434",
			PlaybackSpeed = 0.81,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Back",
			Year = 2015,
			MusicId = "rbxassetid://128729869867389",
			Volume = 1.4,
			TimePosition = 10,
			ChorusPosition = 66.4,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "wondergirls-the-wonder-years",
			Name = "The Wonder Years",
			Year = 2007,
			Colour = "F2BFBA",
			Cover = "rbxassetid://73615177770480",
			Songs = { "Tell Me", "Irony", "So Hot", "Nobody" },
			Members = { "SUNYE", "YEEUN", "SUNMI", "SOHEE", "YUBIN" },
		},
	},
}
