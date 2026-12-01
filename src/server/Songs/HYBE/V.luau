--| V
-- HYBE · 3rd gen · BTS's V as a soloist. In the game only through the Christmas '26's Christmas
-- Stage '26 set (Event = "winter26": Winter packs only, then kept under Events in the binder). His winter songs are in the
-- library for the Christmas guessing (Winter = true).

return {
	Group = "V",
	GroupType = "Solo",
	Generation = "3rd",
	Colour = "E6DCFF", -- card art + roll glow (pastel hex)
	Status = "Active",
	PackArt = "rbxassetid://97677958575690", -- the act's binder icon (its card photo)
	Songs = {
		{
			Name = "Snow Flower", -- feat. Peakboy
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2023,
			MusicId = "rbxassetid://76045490874575",
			PlaybackSpeed = 0.47,
			TimePosition = 0.5,
			ChorusPosition = 43.2,
		},
		{
			Name = "Winter Ahead", -- with PARK HYO SHIN
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2024,
			MusicId = "rbxassetid://112687817964242",
			PlaybackSpeed = 0.58,
			TimePosition = 0.5,
			ChorusPosition = 94.7,
		},
		{
			Name = "Winter Bear",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2023,
			MusicId = "rbxassetid://112590427709424",
			PlaybackSpeed = 0.54,
			TimePosition = 0.7,
			ChorusPosition = 46.7,
		},
		{
			Name = "Christmas Tree",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2021,
			MusicId = "rbxassetid://81346325721066",
			PlaybackSpeed = 0.42,
			TimePosition = 0.5,
			ChorusPosition = 76,
		},
	},
	Albums = {
		{
			Id = "xmas26-v",
			Name = "Christmas '26",
			Year = 2026,
			Event = "winter26",
			Songs = { "Snow Flower", "Winter Ahead", "Winter Bear", "Christmas Tree" }, -- owning the card makes these "yours"
			Members = { "V" },
			Art = {
				["V"] = "rbxassetid://97677958575690",
			},
		},
	},
}
