--| BIGBANG
-- YG · 2nd gen boy group · active.
-- One entry per song; see Songs/init.luau for what each field means.

return {
    Group = "BIGBANG",
    GroupType = "Boy",
    Generation = "2nd",
    Colour = "FFE07A", -- card art + roll glow (pastel hex)
    Gradient = ColorSequence.new(Color3.fromHex("FFE14D"), Color3.fromHex("FFB300")), -- yellow crown (fan colour, not official)
    Status = "Active",
    PackArt = "rbxassetid://117329562830587", -- group art: pack sleeve + binder (assets/Photocards/Groups)
    Songs = {
        {
            Name = "LIES",
            Year = 2007,
            MusicId = "rbxassetid://118908882575972",
            Volume = 3.55,
            AnimationId = "",
            PlaybackSpeed = 0.7,
            TimePosition = 5,
            ChorusPosition = 87,
        },
        {
            Name = "HARU HARU",
            Year = 2008,
            MusicId = "rbxassetid://86398785394306",
            AnimationId = "rbxassetid://9905748137",
            PlaybackSpeed = 0.53,
            TimePosition = 0.5,
            ChorusPosition = 41.1,
            Draft = true, -- Music moderated
        },
        {
            Name = "TONIGHT",
            Year = 2011,
            MusicId = "rbxassetid://79231780837261",
            AnimationId = "",
            PlaybackSpeed = 0.55,
            TimePosition = 5,
            ChorusPosition = 0,
        },
        {
            Name = "BAD BOY",
            Year = 2012,
            MusicId = "rbxassetid://103714812249862",
            Volume = 1.25,
            AnimationId = "",
            PlaybackSpeed = 0.73,
            TimePosition = 0,
            ChorusPosition = 0,
        },
        {
            Name = "FANTASTIC BABY",
            Year = 2012,
            MusicId = "rbxassetid://117651308216377",
            Volume = 1.15,
            AnimationId = "rbxassetid://10227865321",
            PlaybackSpeed = 0.61,
            TimePosition = 3,
            ChorusPosition = 58.9,
        },
        {
            Name = "BANG BANG BANG",
            Year = 2015,
            MusicId = "rbxassetid://130334707870910",
            AnimationId = "",
            PlaybackSpeed = 0.8,
            TimePosition = 1,
            ChorusPosition = 138.7,
        },
        {
            Name = "LOSER",
            Year = 2015,
            MusicId = "rbxassetid://115227517348007",
            Volume = 0.75,
            AnimationId = "",
            PlaybackSpeed = 0.63,
            TimePosition = 5,
            ChorusPosition = 75.7,
        },
        {
            Name = "Still Life",
            Year = 2022,
            MusicId = "rbxassetid://95867336459468",
            Volume = 1.15,
            AnimationId = "",
            PlaybackSpeed = 0.62,
            TimePosition = 5,
            ChorusPosition = 58.8,
        },
        {
            Name = "LAST FAREWELL",
            Year = 2007,
            MusicId = "rbxassetid://88279349506138",
            Volume = 0.8,
            PlaybackSpeed = 0.81,
            TimePosition = 1,
            ChorusPosition = 70,
        },
        {
            Name = "BLUE",
            Year = 2012,
            MusicId = "rbxassetid://118201191739413",
            Volume = 1.1,
            PlaybackSpeed = 0.53,
            TimePosition = 1,
            ChorusPosition = 52.5,
        },
    },
    -- K-POPPED! photocard albums (see Songs/init.luau). Art ids are placeholders until the art batch.
    Albums = {
        {
            Id = "bigbang-alive",
            Name = "ALIVE",
            Year = 2012,
            Colour = "C0C9ED",
            Cover = "rbxassetid://126816631313638",
            Songs = { "BLUE", "BAD BOY", "FANTASTIC BABY" },
            Members = { "G-DRAGON", "TAEYANG", "DAESUNG" },
        },
    },
}
