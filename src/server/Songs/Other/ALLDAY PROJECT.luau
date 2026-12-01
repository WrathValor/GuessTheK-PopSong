--| ALLDAY PROJECT
-- Other · 5th gen co-ed group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
	Group = "ALLDAY PROJECT",
	GroupType = "Co-ed",
	Generation = "5th",
	Colour = "B9A4D8", -- card art + roll glow
	Gradient = ColorSequence.new(Color3.fromHex("E1D4F2"), Color3.fromHex("8E75B5")),
	Status = "Active",
	PackArt = "rbxassetid://138644346164193", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Songs = {
		{
			Name = "CRASH",
			Year = 2026,
			MusicId = "rbxassetid://78952268704091",
			Volume = 1.1,
			PlaybackSpeed = 0.68,
			TimePosition = 0.5,
			ChorusPosition = 30.6,
		},
		{
			Name = "LOOK AT ME",
			Year = 2025,
			MusicId = "rbxassetid://102147316242720",
			PlaybackSpeed = 0.78,
			TimePosition = 1,
			ChorusPosition = 40.6,
		},
		{
			Name = "FAMOUS",
			Year = 2025,
			MusicId = "rbxassetid://134441957853962",
			Volume = 0.8,
			PlaybackSpeed = 0.7,
			TimePosition = 1,
			ChorusPosition = 23,
		},
		{
			Name = "TALK",
			Year = 2026,
			MusicId = "rbxassetid://98566520282248",
			Volume = 0.7,
			PlaybackSpeed = 0.62,
			TimePosition = 1,
			ChorusPosition = 32.8,
		},
		{
			Name = "ONE MORE TIME",
			Year = 2025,
			MusicId = "rbxassetid://135670396517952",
			Volume = 1.75,
			PlaybackSpeed = 0.69,
			TimePosition = 1,
			ChorusPosition = 42.1,
		},
		{
			Name = "WICKED",
			Year = 2025,
			MusicId = "rbxassetid://90295735199187",
			Volume = 0.85,
			PlaybackSpeed = 0.79,
			TimePosition = 0.5,
			ChorusPosition = 18.2,
		},
		{
			Name = "YOU AND I",
			Year = 2025,
			MusicId = "rbxassetid://134108844577786",
			Volume = 1.85,
			PlaybackSpeed = 0.8,
			TimePosition = 1,
			ChorusPosition = 53.8,
		},
		{
			Name = "I DON'T BARGAIN",
			Year = 2026,
			MusicId = "rbxassetid://99010976485325",
			Volume = 0.65,
			PlaybackSpeed = 0.82,
			TimePosition = 7,
			ChorusPosition = 48.5,
		},
	},
	-- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
	Albums = {
		{
			Id = "alldayproject-allday-project",
			Name = "ALLDAY PROJECT",
			Year = 2025,
			Colour = "EDD1C0",
			Cover = "rbxassetid://121884440856967",
			Songs = { "FAMOUS", "WICKED", "ONE MORE TIME", "YOU AND I" },
			Members = { "ANNIE", "TARZZAN", "BAILEY", "WOOCHAN", "YOUNGSEO" },
			Art = {
				["ANNIE"] = "rbxassetid://101643783342813",
				["BAILEY"] = "rbxassetid://96580474374811",
				["TARZZAN"] = "rbxassetid://119249632199898",
				["YOUNGSEO"] = "rbxassetid://113495371680003",
				["WOOCHAN"] = "rbxassetid://128770607271829",
			},
		},
	},
}
