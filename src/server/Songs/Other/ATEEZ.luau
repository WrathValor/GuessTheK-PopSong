--| ATEEZ
-- KQ · 4th gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "ATEEZ",
	GroupType = "Boy",
	Generation = "4th",
	Colour = "FFC58A", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("F4C152"), Color3.fromHex("D9541E")), -- no official colour: gold to sunset orange
	Status = "Active",
	PackArt = "rbxassetid://128198401136192", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Guerrilla",
			Year = 2022,
			MusicId = "rbxassetid://127942082857385",
			PlaybackSpeed = 0.57,
			TimePosition = 18,
			ChorusPosition = 44.9,
		},
		{
			Name = "BOUNCY",
			Year = 2023,
			MusicId = "rbxassetid://123556233354026",
			Volume = 1.1,
			PlaybackSpeed = 0.59,
			TimePosition = 3,
			ChorusPosition = 45.1,
		},
		{
			Name = "BAD",
			Year = 2026,
			MusicId = "rbxassetid://105857837418182",
			Volume = 0.8,
			PlaybackSpeed = 0.56,
			TimePosition = 0,
			ChorusPosition = 68.4,
		},
		{
			Name = "HALAZIA",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2022,
			MusicId = "rbxassetid://112208378848858",
			PlaybackSpeed = 0.61,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Crazy Form",
			Year = 2023,
			MusicId = "rbxassetid://114014936063500",
			Volume = 0.75,
			PlaybackSpeed = 0.6,
			TimePosition = 1,
			ChorusPosition = 35.6,
		},
		{
			Name = "WORK",
			Year = 2024,
			MusicId = "rbxassetid://137338683178063",
			Volume = 0.75,
			PlaybackSpeed = 0.75,
			TimePosition = 1,
			ChorusPosition = 41,
		},
		{
			Name = "Ice on my Teeth",
			Year = 2024,
			MusicId = "rbxassetid://95414215333438",
			Volume = 0.7,
			PlaybackSpeed = 0.56,
			TimePosition = 1,
			ChorusPosition = 43,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "ateez-movement",
			Name = "THE WORLD EP.1 : MOVEMENT",
			Year = 2022,
			Colour = "F9D2B4",
			Cover = "rbxassetid://135367727875535",
			Songs = { "Guerrilla", "HALAZIA" },
			Members = { "HONGJOONG", "SEONGHWA", "YUNHO", "YEOSANG", "SAN", "MINGI", "WOOYOUNG", "JONGHO" },
		},
		{
			Id = "ateez-golden-hour-part-5",
			Name = "Golden Hour: Part 5",
			Year = 2026,
			Colour = "F9B4E5",
			Cover = "rbxassetid://135723693185908",
			Songs = { "BAD" },
			Members = { "HONGJOONG", "JONGHO", "MINGI", "SAN", "SEONGHWA", "WOOYOUNG", "YEOSANG", "YUNHO" },
			-- (these two went live misspelt: their card ids keep the old keys)
			Keys = { ["HONGJOONG"] = "hoongjoong", ["YEOSANG"] = "yeonsang" },
			Art = {
				["HONGJOONG"] = "rbxassetid://104035700663022",
				["JONGHO"] = "rbxassetid://128357365587572",
				["MINGI"] = "rbxassetid://104194707214927",
				["SAN"] = "rbxassetid://71686273810476",
				["SEONGHWA"] = "rbxassetid://128978006963495",
				["WOOYOUNG"] = "rbxassetid://132862544259301",
				["YEOSANG"] = "rbxassetid://99522912154695",
				["YUNHO"] = "rbxassetid://118444218754411",
			},
		},
	},
}
