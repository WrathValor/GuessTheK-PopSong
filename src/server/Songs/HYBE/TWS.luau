--| TWS
-- HYBE (PLEDIS) · 5th gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.
-- No songs yet: the cards go live as soon as an album has art (the card bot fills it in from
-- /cards group:TWS album:<era>).

return {
	Group = "TWS",
	GroupType = "Boy",
	Generation = "5th",
	Colour = "BFE3FF", -- card art + roll glow (pastel hex)
	PackArt = "rbxassetid://136031162682478", -- group art: pack sleeve + binder (assets/Photocards/Groups)
	Status = "Active",
	Songs = {
		{
			Name = "plot twist",
			Year = 2024,
			MusicId = "rbxassetid://74765781306381",
			PlaybackSpeed = 0.53,
			TimePosition = 0.6,-- TODO: tune (Song Tuner)
			ChorusPosition = 34.8,
		},
	},
	Albums = {
		{
			Id = "tws-sparkling-blue",
			Name = "Sparkling Blue",
			Year = 2024,
			Colour = "B7D4F5",
			Cover = "rbxassetid://81334541574057",
			Songs = { "plot twist" },
			Members = { "SHINYU", "DOHOON", "YOUNGJAE", "HANJIN", "JIHOON", "KYUNGMIN" },
			Art = {
				["DOHOON"] = "rbxassetid://72122025835300",
				["HANJIN"] = "rbxassetid://137515797177362",
				["JIHOON"] = "rbxassetid://131732494721596",
				["KYUNGMIN"] = "rbxassetid://84784304072368",
				["SHINYU"] = "rbxassetid://102756409839766",
				["YOUNGJAE"] = "rbxassetid://118695081880665",
			},
		},
	},
}
