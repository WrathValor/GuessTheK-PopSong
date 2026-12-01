--| ILLIT
-- HYBE · 5th gen girl group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "ILLIT",
	GroupType = "Girl",
	Generation = "5th",
	Colour = "FFC3DA", -- card art + roll glow (pastel hex)
	Gradient = ColorSequence.new(Color3.fromHex("FFB8D6"), Color3.fromHex("BFA8FF")), -- no official colour: pastel pink to lilac branding
	Status = "Active",
	PackArt = "rbxassetid://77633561714538", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Cherish (My Love)",
			Year = 2024,
			MusicId = "rbxassetid://121809648593290",
			Volume = 1.65,
			AnimationId = "rbxassetid://85675749638822",
			PlaybackSpeed = 0.87,
			TimePosition = 12,
			ChorusPosition = 92.1,-- TODO
		},
		{
			Name = "Lucky Girl Syndrome",
			Year = 2024,
			MusicId = "rbxassetid://109282848379218",
			Volume = 1.3,
			AnimationId = "rbxassetid://18611947869",
			PlaybackSpeed = 0.55,
			TimePosition = 1,
			ChorusPosition = 20.2,-- TODO
		},
		{
			Name = "Magnetic",
			Year = 2024,
			MusicId = "rbxassetid://70835332883904",
			Volume = 0.8,
			AnimationId = "rbxassetid://17561394757",
			PlaybackSpeed = 0.88,
			TimePosition = 2,
			ChorusPosition = 31.2,-- TODO
		},
		{
			Name = "Tick-Tack",
			Year = 2024,
			MusicId = "rbxassetid://123083306259484",
			Volume = 0.85,
			AnimationId = "rbxassetid://98191446038543",
			PlaybackSpeed = 0.55,
			TimePosition = 11,
			ChorusPosition = 38.3,-- TODO
		},
		{
			Name = "Almond Chocolate",
			Year = 2025,
			MusicId = "rbxassetid://107331259885621", -- TODO
			Volume = 1.4,
			AnimationId = "", -- TODO
			PlaybackSpeed = 0.65,
			TimePosition = 2,
			ChorusPosition = 89.7,-- TODO
		},
		{
			Name = "Jellyous",
			Year = 2025,
			MusicId = "rbxassetid://110073490368352", -- TODO
			Volume = 0.85,
			AnimationId = "", -- TODO
			PlaybackSpeed = 0.83,
			TimePosition = 9,
			ChorusPosition = 58.1,-- TODO
		},
		{
			Name = "NOT CUTE ANYMORE",
			Year = 2025,
			MusicId = "rbxassetid://112606591771632", -- TODO
			Volume = 1.1,
			AnimationId = "", -- TODO
			PlaybackSpeed = 0.72,
			TimePosition = 2,
			ChorusPosition = 26.4,-- TODO
		},
		{
			Name = "It's Me",
			Year = 2026,
			MusicId = "rbxassetid://83407117010159", -- TODO
			Volume = 0.75,
			AnimationId = "", -- TODO
			PlaybackSpeed = 0.83,
			TimePosition = 2,
			ChorusPosition = 33.9,-- TODO
		},
		{
			Name = "My World",
			Year = 2024,
			MusicId = "rbxassetid://86415233751512",
			PlaybackSpeed = 0.79,
			TimePosition = 1,
			ChorusPosition = 29,
		},
		{
			Name = "Billyeoon Goyangi",
			Year = 2025,
			MusicId = "rbxassetid://73804988229153",
			PlaybackSpeed = 0.8,
			TimePosition = 23,
			ChorusPosition = 49,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Members are the era's line-up.
	-- Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "illit-super-real-me",
			Name = "SUPER REAL ME",
			Year = 2024,
			Colour = "D9DCE8",
			Cover = "rbxassetid://100537533900869",
			Songs = { "Magnetic", "Lucky Girl Syndrome", "My World" },
			Members = { "YUNAH", "MINJU", "MOKA", "WONHEE", "IROHA" },
			Art = { -- assets/Photocards/ILLIT/SUPER REAL ME/<member>
				YUNAH = "rbxassetid://101997939181519",
				MINJU = "rbxassetid://104213117796071",
				MOKA = "rbxassetid://98781134551442",
				WONHEE = "rbxassetid://86706022007825",
				IROHA = "rbxassetid://95253697675650",
			},
		},
	},
}
