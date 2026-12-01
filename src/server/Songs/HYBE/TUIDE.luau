--| TUIDE
-- ABD · 5th gen girl group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "TUIDE",
	GroupType = "Girl",
	Generation = "5th",
	Colour = "B8D7E8", -- card art + roll glow
	Gradient = ColorSequence.new(Color3.fromHex("D9F0F2"), Color3.fromHex("81BFD0")),
	Status = "Active",
	PackArt = "rbxassetid://120503509194096", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "SUN KISS",
			Year = 2026,
			MusicId = "rbxassetid://87519969976037",
			Volume = 1.75,
			PlaybackSpeed = 0.83,
			TimePosition = 0.2,
			ChorusPosition = 29.5,
		},
		{
			Name = "GRLS",
			Year = 2026,
			MusicId = "rbxassetid://99647812766703",
			PlaybackSpeed = 0.53,
			TimePosition = 0.2,
			ChorusPosition = 16,
		},
		{
			Name = "Flip-Flop Girl",
			Year = 2026,
			MusicId = "rbxassetid://132238939439443",
			Volume = 1.2,
			PlaybackSpeed = 0.76,
			TimePosition = 0.2,
			ChorusPosition = 36,
		},
		{
			Name = "Echo",
			Year = 2026,
			MusicId = "rbxassetid://113239966177881",
			Volume = 0.75,
			PlaybackSpeed = 0.73,
			TimePosition = 0.2,
			ChorusPosition = 33.5,
		},
		{
			Name = "ABD",
			Year = 2026,
			MusicId = "rbxassetid://137513115964817",
			PlaybackSpeed = 0.83,
			TimePosition = 0.5,
			ChorusPosition = 29,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "tuide-tune-and-play",
			Name = "TUNE & PLAY",
			Year = 2026,
			Colour = "EDD2C0",
			Cover = "rbxassetid://131495632994803",
			Songs = { "SUN KISS", "GRLS", "Flip-Flop Girl", "Echo", "ABD" },
			Members = { "SEOHEE", "SEOYEON", "ELENA", "JIA", "SAKI", "SEAH", "YIHANI" },
			Art = {
				["ELENA"] = "rbxassetid://111981244182900",
				["SAKI"] = "rbxassetid://134895767138779",
				["JIA"] = "rbxassetid://75489580554154",
				["SEOYEON"] = "rbxassetid://123111504584194",
				["SEAH"] = "rbxassetid://101474277030269",
				["YIHANI"] = "rbxassetid://85926873106221",
				["SEOHEE"] = "rbxassetid://91486723077018",
			},
		},
	},
}
