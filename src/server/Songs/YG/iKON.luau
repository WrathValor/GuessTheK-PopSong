--| iKON
-- YG · 3rd gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "iKON",
	GroupType = "Boy",
	Generation = "3rd",
	Colour = "D0C4E8", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("FF7A2F"), Color3.fromHex("E3222E")), -- official: Orange-Red
	Status = "Active",
	PackArt = "rbxassetid://81301338689504", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Love Scenario",
			Year = 2018,
			MusicId = "rbxassetid://102415102387575",
			Volume = 1.4,
			AnimationId = "rbxassetid://8389894238",
			PlaybackSpeed = 0.75,
			TimePosition = 5,
			ChorusPosition = 119.3,
		},
		{
			Name = "MY TYPE",
			Year = 2015,
			MusicId = "rbxassetid://110640476825089",
			Volume = 0.75,
			PlaybackSpeed = 0.59,
			TimePosition = 1,
			ChorusPosition = 64.3,
		},
		{
			Name = "DUMB & DUMBER",
			Year = 2015,
			MusicId = "rbxassetid://80114829399317",
			Volume = 1.15,
			PlaybackSpeed = 0.94,
			TimePosition = 1,
			ChorusPosition = 77.9,
		},
		{
			Name = "KILLING ME",
			Year = 2018,
			MusicId = "rbxassetid://101192088790900",
			PlaybackSpeed = 0.71,
			TimePosition = 0.5,
			ChorusPosition = 43.5,
		},
		{
			Name = "I'M OK",
			Year = 2019,
			MusicId = "rbxassetid://125944384900804",
			PlaybackSpeed = 0.68,
			TimePosition = 0.5,
			ChorusPosition = 43.5,
		},
		{
			Name = "Why Why Why",
			Year = 2021,
			MusicId = "rbxassetid://71336631974587",
			Volume = 1.55,
			PlaybackSpeed = 0.85,
			TimePosition = 2,
			ChorusPosition = 56.2,
		},
		{
			Name = "BUT YOU",
			Year = 2022,
			MusicId = "rbxassetid://109789155015194",
			PlaybackSpeed = 0.52,
			TimePosition = 1,
			ChorusPosition = 29.1,
		},
		{
			Name = "RHYTHM TA",
			Year = 2015,
			MusicId = "rbxassetid://82433487489775",
			PlaybackSpeed = 0.79,
			TimePosition = 1,
			ChorusPosition = 62.1,
		},
		{
			Name = "GOODBYE ROAD",
			Year = 2018,
			MusicId = "rbxassetid://98491287357884",
			PlaybackSpeed = 0.71,
			TimePosition = 2,
			ChorusPosition = 44.8,
		},
		{
			Name = "TAKE OFF",
			Year = 2023,
			MusicId = "rbxassetid://133667290931278",
			PlaybackSpeed = 0.58,
			TimePosition = 0.6,-- TODO: tune (Song Tuner)
			ChorusPosition = 75.2,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "ikon-take-off",
			Name = "TAKE OFF",
			Year = 2023,
			Colour = "BAF2D1",
			Cover = "rbxassetid://133467028671553",
			Songs = { "TAKE OFF" },
			Members = { "JAY", "YUNHYEONG", "BOBBY", "DONGHYUK", "JU-NE", "CHANWOO" },
			Art = {
				["JAY"] = "rbxassetid://104588750411231",
				["YUNHYEONG"] = "rbxassetid://97996973565076",
				["BOBBY"] = "rbxassetid://93229289916630",
				["DONGHYUK"] = "rbxassetid://84017211783209",
				["JU-NE"] = "rbxassetid://126052805603096",
				["CHANWOO"] = "rbxassetid://70535523510210",
			},
		},
	},
}
