--| BoA
-- SM · 1st gen · soloist. In the game only through the Christmas '26
-- set (Event = "winter26": Winter packs only, then kept under Events in the binder). Her song in the
-- library is Merry-Chri, for the Christmas guessing (Winter = true).

return {
	Group = "BoA",
	GroupType = "Solo",
	Generation = "1st",
	Colour = "FFE4EF", -- card art + roll glow (pastel hex)
	Status = "Active",
	PackArt = "rbxassetid://130419704518085", -- group art for the binder page (assets/Photocards/Groups)
	Songs = {
		{
			Name = "Merry-Chri",
			Winter = true, -- Christmas event: winter rounds, Winter Songs theme, advent
			Year = 2005,
			MusicId = "rbxassetid://121299977122466",
			PlaybackSpeed = 0.86,
			TimePosition = 1,
			ChorusPosition = 62.2,
		},
	},
	Albums = {
		{
			Id = "xmas26-boa",
			Name = "Christmas '26",
			Year = 2026,
			Event = "winter26",
			Songs = {},
			Members = { "BoA" },
			Art = {
				["BoA"] = "rbxassetid://130419704518085",
			},
		},
	},
}
