--| LE SSERAFIM
-- HYBE · 4th gen girl group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
    Group = "LE SSERAFIM",
    GroupType = "Girl",
    Generation = "4th",
    Colour = "A9C8F0", -- card art + roll glow (pastel hex)
    Gradient = ColorSequence.new(Color3.fromHex("7FB2FF"), Color3.fromHex("0047BB")), -- official: Fearless Blue
    Status = "Active",
    PackArt = "rbxassetid://82434200655930", -- group art: pack sleeve + binder (assets/Photocards/Groups)
    Songs = {
        {
            Name = "ANTIFRAGILE",
            Year = 2022,
            MusicId = "rbxassetid://90839018294616",
            Volume = 0.8,
            AnimationId = "rbxassetid://11343614728",
            PlaybackSpeed = 0.6,
            TimePosition = 0.5,
            ChorusPosition = 25.2,
        },
        {
            Name = "Blue Flame",
            Year = 2022,
            MusicId = "rbxassetid://130480437603126",
            Volume = 0.85,
            AnimationId = "rbxassetid://10920167631",
            PlaybackSpeed = 0.55,
            TimePosition = 1,
            ChorusPosition = 41.9,
        },
        {
            Name = "FEARLESS",
            Year = 2022,
			MusicId = "rbxassetid://75717167057258",
			Volume = 0.8,
            AnimationId = "rbxassetid://9590069139",
            PlaybackSpeed = 0.55,
            TimePosition = 1,
            ChorusPosition = 61.4,
        },
        {
            Name = "Impurities",
            Year = 2022,
            MusicId = "rbxassetid://13004125114",
            AnimationId = "rbxassetid://12992226815",
            PlaybackSpeed = 0.55,
            TimePosition = 5,
            ChorusPosition = 0,
            Draft = true, -- audio works
        },
        {
            Name = "No Celestial",
            Year = 2023,
            MusicId = "rbxassetid://11894415234",
            AnimationId = "rbxassetid://11886168181",
            PlaybackSpeed = 0.55,
            TimePosition = 5,
            ChorusPosition = 0,
            Draft = true -- audio works
        },
        {
            Name = "Perfect Night",
            Year = 2023,
            MusicId = "rbxassetid://135356085254185",
            Volume = 1.4,
            AnimationId = "rbxassetid://15432376577",
            PlaybackSpeed = 0.66,
            TimePosition = 1,
            ChorusPosition = 58.6,
        },
        {
            Name = "EASY",
            Year = 2024,
            MusicId = "rbxassetid://136107805503879",
            AnimationId = "rbxassetid://16758608081",
            PlaybackSpeed = 0.55,
            TimePosition = 1,
            ChorusPosition = 38.2,
        },
        {
            Name = "Smart",
            Year = 2024,
            MusicId = "rbxassetid://136188226109965",
            Volume = 1.15,
            AnimationId = "rbxassetid://17507472313",
            PlaybackSpeed = 0.86,
            TimePosition = 1,
            ChorusPosition = 51.7,
        },
        {
            Name = "Come Over",
            Year = 2025,
            MusicId = "rbxassetid://77049250932801",
            Volume = 0.75,
            AnimationId = "rbxassetid://133474391607130",
            PlaybackSpeed = 0.53,
            TimePosition = 5.5,
            ChorusPosition = 0,
        },
        {
            Name = "HOT",
            Year = 2025,
            MusicId = "rbxassetid://139286326174863",
            AnimationId = "rbxassetid://96827037779628",
            PlaybackSpeed = 0.81,
            TimePosition = 1,
            ChorusPosition = 29.5,
        },
        {
            Name = "Boompala",
            Year = 2026,
            MusicId = "rbxassetid://91319389063353",
            PlaybackSpeed = 0.55,
            TimePosition = 1,-- TODO: tune (Song Tuner)
            ChorusPosition = 26.5,
        },
        {
            Name = "Celebration",
            Year = 2026,
            MusicId = "rbxassetid://129615157854425",
            PlaybackSpeed = 0.54,
            TimePosition = 0.3,-- TODO: tune (Song Tuner)
            ChorusPosition = 43,
        },
        {
            Name = "SPAGHETTI",
            Year = 2025,
            MusicId = "rbxassetid://130381580771271",
            PlaybackSpeed = 0.55,
            TimePosition = 0.5,-- TODO: tune (Song Tuner)
            ChorusPosition = 22.1,
        },
    },
    -- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
    Albums = {
        {
            Id = "lesserafim-pureflow",
            Name = "PUREFLOW",
            Year = 2026,
            Colour = "B4D7F8",
            Cover = "rbxassetid://90891673775062",
            Songs = { "Boompala", "Celebration" }, -- (assumed from their 2026 release: check)
            Members = { "CHAEWON", "SAKURA", "YUNJIN", "KAZUHA", "EUNCHAE" },
            Art = { -- assets/Photocards/LE SSERAFIM/PUREFLOW/<member>
                CHAEWON = "rbxassetid://78859491254765",
                SAKURA = "rbxassetid://76606525069814",
                YUNJIN = "rbxassetid://80628139927660",
                KAZUHA = "rbxassetid://138818039350328",
                EUNCHAE = "rbxassetid://79986043261454",
            },
        },
        {
            Id = "lesserafim-spaghetti",
            Name = "Spaghetti",
            Year = 2025,
            Colour = "C5C0ED",
            Cover = "rbxassetid://115618579057770",
            Songs = { "SPAGHETTI" },
            Members = { "CHAEWON", "EUNCHAE", "KAZUHA", "SAKURA", "YUNJIN" },
            Art = {
                ["CHAEWON"] = "rbxassetid://100210858174145",
                ["EUNCHAE"] = "rbxassetid://90187090922388",
                ["KAZUHA"] = "rbxassetid://73551731168519",
                ["SAKURA"] = "rbxassetid://139030942568640",
                ["YUNJIN"] = "rbxassetid://127228773615599",
            },
        },
    },
}
