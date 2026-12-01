--| Super Junior
-- SM · 2nd gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "Super Junior",
	GroupType = "Boy",
	Generation = "2nd",
	Colour = "8FB8F0", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("3E7FE0"), Color3.fromHex("0F52BA")), -- official: Pearl Sapphire Blue
	Status = "Active",
	PackArt = "rbxassetid://133930214665710", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Lonely Christmas",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2007,
			MusicId = "rbxassetid://138607729025328",
			PlaybackSpeed = 0.70,
			TimePosition = 0.5,
			ChorusPosition = 112.6,
		},
		{
			Name = "Sorry Sorry",
			Year = 2009,
			MusicId = "rbxassetid://84548411483061",
			Volume = 0.75,
			AnimationId = "rbxassetid://8388954854",
			PlaybackSpeed = 0.9,
			TimePosition = 7,
			ChorusPosition = 108.3,
		},
		{
			Name = "U",
			Year = 2006,
			MusicId = "rbxassetid://107291480040753",
			TimePosition = 30,
			ChorusPosition = 138.2,
		},
		{
			Name = "Mamacita",
			Year = 2014,
			MusicId = "rbxassetid://87730731864558",
			Volume = 0.8,
			PlaybackSpeed = 0.78,
			TimePosition = 1,
			ChorusPosition = 38.4,
		},
		{
			Name = "Mr. Simple",
			Year = 2011,
			MusicId = "rbxassetid://71808974855483",
			Volume = 0.8,
			PlaybackSpeed = 0.63,
			TimePosition = 2,
			ChorusPosition = 43.1,
		},
		{
			Name = "Bonamana",
			Draft = true, -- audio didn't load in game (2026-11-04): re-upload / check permissions
			Year = 2010,
			MusicId = "rbxassetid://97031550641529",
			PlaybackSpeed = 0.55,
			TimePosition = 0,
			ChorusPosition = 0,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "superjunior-sorry-sorry",
			Name = "Sorry, Sorry",
			Year = 2009,
			Colour = "F2F9B4",
			Cover = "rbxassetid://89383583063150",
			Songs = { "Sorry Sorry", "U", "Bonamana" },
			Members = { "LEETEUK", "HEECHUL", "HANGENG", "YESUNG", "SHINDONG", "SUNGMIN", "EUNHYUK", "DONGHAE", "SIWON", "RYEOWOOK", "KIBUM", "KYUHYUN" },
		},
	},
}
