--| TXT
-- HYBE · 4th gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "TXT",
	GroupType = "Boy",
	Generation = "4th",
	Colour = "A7D8F0", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("9AD8FF"), Color3.fromHex("C3A6FF")), -- no official colour: sky blue to lilac
	Status = "Active",
	PackArt = "rbxassetid://136026348429301", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Sweet Dreams",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2026,
			MusicId = "rbxassetid://110096962627385",
			PlaybackSpeed = 0.74,
			TimePosition = 0.5,
			ChorusPosition = 63.4,
		},
		{
			Name = "0X1=LOVESONG",
			Year = 2021,
			MusicId = "rbxassetid://87769975532876",
			Volume = 1.1,
			AnimationId = "rbxassetid://11946315654",
			PlaybackSpeed = 0.55,
			TimePosition = 0.75,
			ChorusPosition = 24.3,
		},
		{
			Name = "Blue Hour",
			Year = 2020,
			MusicId = "rbxassetid://70557373147379",
			PlaybackSpeed = 0.46,
			TimePosition = 0.5,
			ChorusPosition = 25.9,
		},
		{
			Name = "LO$ER=LO♡ER",
			Year = 2021,
			MusicId = "rbxassetid://133078655902441",
			Volume = 1.15,
			PlaybackSpeed = 0.56,
			TimePosition = 1,
			ChorusPosition = 26,
		},
		{
			Name = "Chasing That Feeling",
			Year = 2023,
			MusicId = "rbxassetid://106008887407357",
			PlaybackSpeed = 0.85,
			TimePosition = 1,
			ChorusPosition = 27.8,
		},
		{
			Name = "Deja Vu",
			Year = 2024,
			MusicId = "rbxassetid://100696744895737",
			PlaybackSpeed = 0.56,
			TimePosition = 0.5,
			ChorusPosition = 32.3,
		},
		{
			Name = "Love Language",
			Draft = true, -- held back to keep TXT in line with other groups
			Year = 2025,
			MusicId = "rbxassetid://127125721725581",
			PlaybackSpeed = 0.51,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Beautiful Strangers",
			Draft = true, -- held back to keep TXT in line with other groups
			Year = 2025,
			MusicId = "rbxassetid://110337016342503",
			PlaybackSpeed = 0.62,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "Stick With You",
			Year = 2026,
			MusicId = "rbxassetid://120639191978112",
			Volume = 0.8,
			PlaybackSpeed = 0.8,
			TimePosition = 1,
			ChorusPosition = 38.8,
		},
		{
			Name = "Setsuna Hanabi",
			Draft = true, -- held back to keep TXT in line with other groups
			Year = 2026,
			MusicId = "rbxassetid://131907187949419",
			PlaybackSpeed = 0.51,
			TimePosition = 0,
			ChorusPosition = 0,
		},
		{
			Name = "CROWN",
			Year = 2019,
			MusicId = "rbxassetid://111481460515792",
			Volume = 1.15,
			PlaybackSpeed = 0.41,
			TimePosition = 0.5,
			ChorusPosition = 42,
		},
		{
			Name = "Run Away",
			Year = 2019,
			MusicId = "rbxassetid://131092686557270",
			PlaybackSpeed = 0.54,
			TimePosition = 0.5,
			ChorusPosition = 28.7,
		},
		{
			Name = "Good Boy Gone Bad",
			Year = 2022,
			MusicId = "rbxassetid://123807202178076",
			PlaybackSpeed = 0.55,
			TimePosition = 0.5,
			ChorusPosition = 29,
		},
		{
			Name = "Over The Moon",
			Year = 2024,
			MusicId = "rbxassetid://75647989404422",
			Volume = 0.65,
			PlaybackSpeed = 0.77,
			TimePosition = 40,
			ChorusPosition = 41,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Members are the era's line-up.
	-- Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "txt-the-chaos-chapter",
			Name = "The Chaos Chapter",
			Year = 2021,
			Colour = "BDD9EF",
			Cover = "rbxassetid://131987686503341",
			Songs = { "0X1=LOVESONG", "LO$ER=LO♡ER" },
			Members = { "SOOBIN", "YEONJUN", "BEOMGYU", "TAEHYUN", "HUENING KAI" },
			Art = {
				["SOOBIN"] = "rbxassetid://78041309264081",
				["YEONJUN"] = "rbxassetid://113363072535141",
				["BEOMGYU"] = "rbxassetid://77029065221946",
				["TAEHYUN"] = "rbxassetid://118587585717471",
				["HUENING KAI"] = "rbxassetid://101665226177264",
			},
		},
	},
}
