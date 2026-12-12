--| SeasonConstants
-- Seasons, tiers, profile banners and the Season Track, from the "Seasons & Ranked" design doc.
-- The UI reads everything from here; SeasonService (not built yet) will own the real numbers.
-- Until then the client shows each player's season through attributes with these defaults:
--   SeasonSP (number), SeasonPeakSP (number), SeasonStars (number), Banner (banner Id)
-- Tier.Emblem / Banner.Art are image slots for the final art (empty = drawn from colours).

local Currencies = require(script.Parent.Currencies)

local C = Color3.fromHex

local function seq(...)
	local list = { ... }
	local keys = {}
	for i, hex in list do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#list - 1), C(hex)))
	end
	return ColorSequence.new(keys)
end

local HOLO = seq("FFB3C7", "FFD8A8", "FFF1A8", "B8F0C8", "B5DDFF", "D8C4FF", "FFB3C7")

local SeasonConstants = {}

-- The master switch. false = seasons are off (they'll ship as an update once launch numbers
-- are in): no Stars or SP are given, the Season screen can't be opened, tier chips / the HUD
-- season card / the Results Season bar are hidden and the profile's sixth tile shows Solo
-- Best. Banners, photocards and card upgrades keep working. Flip to true (and put the season
-- in SCHEDULE) to launch them.
SeasonConstants.ENABLED = true

-- The season calendar, oldest first. A season is live from its Starts (os.time, UTC) until the
-- next one starts; its Ends is when SP stops moving and the countdown hits 0 (0 = open-ended,
-- shown as "Pre-season"). When a new Id goes live each player's season data rolls over the next
-- time they play (Engine/SeasonService): their peak SP is kept in Season.History, their
-- season-end title is granted, and Stars / milestones / SP start again from 0.
--   Badge: the short tag titles use ("S1 Rookie"). To schedule S1, add e.g.
--   { Id = "S1", Name = "DEBUT", Badge = "S1", Starts = 1767225600, Ends = 1772064000 }
--   (os.time{year=2026, month=1, day=1, hour=0} style UTC times).
SeasonConstants.SCHEDULE = table.freeze({
	table.freeze({ Id = "S0", Name = "PRE-DEBUT", Badge = "S0", Starts = 0, Ends = 0 }),
	-- Season 1: 10 Dec 2026 00:00 UTC to 7 Jan 2027 00:00 UTC (four weeks)
	table.freeze({ Id = "S1", Name = "DEBUT", Badge = "S1", Starts = 1796860800, Ends = 1799280000 }),
})

-- the season live at `now` (default os.time()): the last one in SCHEDULE that has started
function SeasonConstants.Current(now: number?)
	now = now or os.time()
	local live = SeasonConstants.SCHEDULE[1]
	for _, season in SeasonConstants.SCHEDULE do
		if season.Starts <= now then
			live = season
		end
	end
	return live
end

-- true while SP can move: the season has started and hasn't hit its Ends
function SeasonConstants.IsRated(now: number?): boolean
	now = now or os.time()
	local season = SeasonConstants.Current(now)
	return season.Ends <= 0 or now < season.Ends
end

function SeasonConstants.Find(id: string)
	for _, season in SeasonConstants.SCHEDULE do
		if season.Id == id then
			return season
		end
	end
	return nil
end

-- the season that's live (the UI's header and countdown). Servers read Current() so a season
-- that starts while a server is running still rolls over.
SeasonConstants.SEASON = SeasonConstants.Current()

-- Season Points for a rated duel (1v1 duels; solo, party and the tutorial aren't rated).
-- gap = (rival SP - your SP) / GAP_STEP, capped at ±GAP_CAP: beating someone above you pays
-- more, losing to them costs less. Draws move nothing. Leaving counts as a loss.
SeasonConstants.SP = table.freeze({
	WIN = 24,
	LOSS = 18,
	GAP_STEP = 25, -- SP of difference per point of gap
	GAP_CAP = 8,
	MIN_WIN = 12,
	MIN_LOSS = 6,
	-- softer losses low down, so new players don't stall
	LOSS_SCALE = table.freeze({ Trainee = 0.5, Rookie = 0.75 }),
	-- in these tiers a loss never drops you below the tier's floor (Rookie stays Rookie)
	TIER_FLOOR = table.freeze({ Rookie = true }),
	-- after this many rated games against the same rival in a UTC day, SP from them halves;
	-- after the second number it stops (stops win-trading with an alt)
	SAME_RIVAL = table.freeze({ 3, 5 }),
})

-- Encore SP for a Ranked Encore race (Engine/SeasonService.RateRace): SP by place (1st first, for
-- a race of #PLACES runners; a smaller race uses the first and last entries' spread), moved by
-- the SP gap to the race's average like duels (GAP_STEP / GAP_CAP), and LOSS_SCALE / TIER_FLOOR
-- from SP apply to the losing places. Leaving counts as last.
SeasonConstants.ENCORE_SP = table.freeze({
	PLACES = table.freeze({ 30, 12, -8, -18 }),
	GAP_STEP = 25,
	GAP_CAP = 8,
	MIN_WIN = 10, -- 1st place gets at least this
})

-- the two ranks: which SP a mode moves. Duel = rated 1v1 duels, Encore = Ranked Encore races.
-- Field / Peak / History: PlayerData Season fields; Attribute / PeakAttribute: mirrored on the
-- player; Board: the Ranks board kind; Title: the season-end title's middle word ("S1 Encore Idol").
SeasonConstants.RANKS = table.freeze({
	Duel = table.freeze({ Field = "SP", Peak = "PeakSP", History = "History", Attribute = "SeasonSP", PeakAttribute = "SeasonPeakSP", Board = "SP", Title = "" }),
	Encore = table.freeze({ Field = "EncoreSP", Peak = "EncorePeakSP", History = "EncoreHistory", Attribute = "EncoreSP", PeakAttribute = "EncorePeakSP", Board = "EncoreSP", Title = "Encore " }),
})

-- Season-end titles, by peak tier: "<Badge> <Tier>" ("S1 Rookie"), at this title tier
-- (1 Normal / 2 Gold / 3 Rainbow). Trainee gets none.
SeasonConstants.END_TITLE_TIER = table.freeze({ Rookie = 1, Idol = 1, Star = 2, Icon = 2, Legend = 3 })

-- the Ranks board: top BOARD_SIZE by SP (an OrderedDataStore per season), refreshed every
-- BOARD_REFRESH seconds; SP writes are batched every BOARD_FLUSH seconds
SeasonConstants.BOARD_SIZE = 100
-- what the final board pays once a season's Ends has passed, for each rank (Duel SP and Encore
-- SP apart; Engine/SeasonService pays it on join): best band first. The title is
-- "<Badge> <rank.Title><Title>" ("S1 #1", "S1 Encore Top 10"); TitleTier 1 Normal / 2 Gold / 3 Rainbow.
SeasonConstants.PLACEMENT = table.freeze({
	table.freeze({ Max = 1, Title = "#1", TitleTier = 3, Coins = 5000 }),
	table.freeze({ Max = 10, Title = "Top 10", TitleTier = 2, Coins = 2500 }),
	table.freeze({ Max = 100, Title = "Top 100", TitleTier = 1, Coins = 1000 }),
})
SeasonConstants.BOARD_REFRESH = 60
SeasonConstants.BOARD_FLUSH = 30

-- tiers, lowest first. Divisions split each range into thirds (III → I); Legend has none.
-- Rank art is set F ("132i · Rank icons · F hollow frames" on the design canvas), exported at
-- 256 × 256 to assets/ui/season/ranks_v2: a hollow frame per tier whose stripes, size and extras
-- grow III → I. Emblems[division] is that division's art; Emblem is the fallback. Image ids.
-- (The old lightstick set is still in assets/ui/season/ranks.)
SeasonConstants.TIERS = table.freeze({
	table.freeze({ Name = "Trainee", Min = 0, Colour = C("A7E9B8"), Shape = "Circle", Emblem = "rbxassetid://115406549843387",
		Emblems = table.freeze({ III = "rbxassetid://81453666222830", II = "rbxassetid://110822439127567", I = "rbxassetid://115406549843387" }) }),
	table.freeze({ Name = "Rookie", Min = 300, Colour = C("9ED8F5"), Shape = "Square", Emblem = "rbxassetid://102729584203162",
		Emblems = table.freeze({ III = "rbxassetid://84537341489826", II = "rbxassetid://136107705456562", I = "rbxassetid://102729584203162" }) }),
	table.freeze({ Name = "Idol", Min = 700, Colour = C("FF9EC4"), Shape = "Shield", Emblem = "rbxassetid://127891799632265",
		Emblems = table.freeze({ III = "rbxassetid://91355502214216", II = "rbxassetid://84116401524419", I = "rbxassetid://127891799632265" }) }),
	table.freeze({ Name = "Star", Min = 1200, Colour = C("FFE07A"), Shape = "Hexagon", Emblem = "rbxassetid://136438166168273",
		Emblems = table.freeze({ III = "rbxassetid://75472681830907", II = "rbxassetid://88419075283392", I = "rbxassetid://136438166168273" }) }),
	table.freeze({ Name = "Icon", Min = 1800, Colour = C("B9A6FF"), Shape = "Burst", Emblem = "rbxassetid://99269764325569",
		Emblems = table.freeze({ III = "rbxassetid://75294304453219", II = "rbxassetid://129821258448841", I = "rbxassetid://99269764325569" }) }),
	-- Legend: the winged holo gem (one image; no Layers, so SeasonArt draws it flat)
	table.freeze({ Name = "Legend", Min = 2500, Colour = C("FFF1A8"), Shape = "Crest", Emblem = "rbxassetid://103263609961959", Holo = true }),
})
SeasonConstants.HOLO = HOLO

local DIVISIONS = { "III", "II", "I" }

-- tier info for an SP total: { Tier, Index, Division ("II" / "" for Legend), Label ("IDOL II"),
-- Pips (1–3), Next (SP of the next division or tier, nil at Legend), Floor, Progress (0–1) }
-- the SP each division of TIERS[index] starts at: { III, II, I } (Legend: { Min })
function SeasonConstants.Floors(index: number): { number }
	local tier, nextTier = SeasonConstants.TIERS[index], SeasonConstants.TIERS[index + 1]
	if not nextTier then
		return { tier.Min }
	end
	local span = (nextTier.Min - tier.Min) / 3
	return { tier.Min, math.floor(tier.Min + span + 0.5), math.floor(tier.Min + span * 2 + 0.5) }
end

function SeasonConstants.TierOf(sp: number)
	sp = math.max(0, math.floor(sp or 0))
	local tiers = SeasonConstants.TIERS
	local index = 1
	for i, tier in tiers do
		if sp >= tier.Min then
			index = i
		end
	end
	local tier = tiers[index]
	local nextTier = tiers[index + 1]
	if not nextTier then
		return { Tier = tier, Index = index, Division = "", Label = string.upper(tier.Name), Pips = 3, Next = nil, Floor = tier.Min, Progress = 1 }
	end
	-- division floors, rounded once so the division, Floor and Next always agree (a span that
	-- isn't a whole number, like Rookie's 133.3, used to leave you a division behind at Next)
	local span = (nextTier.Min - tier.Min) / 3
	local floors = { tier.Min, math.floor(tier.Min + span + 0.5), math.floor(tier.Min + span * 2 + 0.5) }
	local step = if sp >= floors[3] then 2 elseif sp >= floors[2] then 1 else 0
	local floor = floors[step + 1]
	local nextAt = if step == 2 then nextTier.Min else floors[step + 2]
	local division = DIVISIONS[step + 1]
	return {
		Tier = tier,
		Index = index,
		Division = division,
		Label = `{string.upper(tier.Name)} {division}`,
		Pips = step + 1,
		Next = nextAt,
		-- the top tier (Legend) has no divisions, so it's just its name
		NextLabel = if step < 2
			then `{string.upper(tier.Name)} {DIVISIONS[step + 2]}`
			elseif tiers[index + 2] then `{string.upper(nextTier.Name)} III`
			else string.upper(nextTier.Name),
		Floor = floor,
		Progress = math.clamp((sp - floor) / math.max(1, nextAt - floor), 0, 1),
	}
end

-- what each tier unlocks at season end (peak tier; rewards stack)
-- the season icon sheet ("Seasons 10 · icon sheet" on the design canvas), exported at 256 × 256
-- from assets/ui/season and uploaded to the group. Image ids (not the decal ids).
SeasonConstants.ICONS = table.freeze({
	Badge = "rbxassetid://128487293224919",
	Banner = "rbxassetid://132091212735945",
	Billboard = "rbxassetid://100914820560400",
	Chest = "rbxassetid://110262105237149",
	Claimed = "rbxassetid://86588932612484",
	Correct = "rbxassetid://133539132949623", -- 2×2 answer tiles, one ticked ("get answers right" quests)
	Daily = "rbxassetid://91324418708748",
	Days = "rbxassetid://135275368592087",
	Duel = "rbxassetid://70917590170018",
	Emote = "rbxassetid://94610372590510",
	Featured = "rbxassetid://113628318815145",
	Frame = "rbxassetid://117464164402806",
	Home = "rbxassetid://136270577691198",
	Locked = "rbxassetid://122553280798696",
	Mic = "rbxassetid://122340358340051",
	Party = "rbxassetid://117064451995096",
	Perfect = "rbxassetid://76004651066351",
	Photocard = "rbxassetid://117171878289579",
	Ranks = "rbxassetid://139389755108721",
	Ready = "rbxassetid://89875658592709",
	SP = "rbxassetid://87582809015562",
	Solo = "rbxassetid://135857118627165",
	Stage = "rbxassetid://108552357965335",
	Stars = "rbxassetid://92448810394913",
	Streak = "rbxassetid://74346417839400",
	Ticket = Currencies.Tickets.Icon,
	Title = "rbxassetid://96968976075090",
	Upgrade = Currencies.Upgrades.Icon,
	Weekly = "rbxassetid://130415816343201",
	-- the Season Pass's other rewards (pictures from elsewhere in the game)
	CardPoints = "rbxassetid://92786805692405", -- CardUpConstants.POINTS_ICON
	Luck = "rbxassetid://136253068957955", -- the Luck potion
	Pack = "rbxassetid://76102402433080", -- the Photobook pack
	Win = "rbxassetid://130009600461003",
	XP = "rbxassetid://140366784838207",
})

SeasonConstants.TIER_REWARDS = table.freeze({
	Trainee = "Season badge",
	Rookie = "Season title",
	Idol = "Tier frame",
	Star = "Tier mic skin",
	Icon = "Animated frame + podium effect",
	Legend = "Legend title + Encore effect",
})
-- the icon each tier reward shows on the Track's "at season end" row
SeasonConstants.TIER_REWARD_ICONS = table.freeze({
	Trainee = "Badge",
	Rookie = "Title",
	Idol = "Frame",
	Star = "Mic",
	Icon = "Frame",
	Legend = "Title",
})

-- profile banners. Fill = flat colour, Gradient = a ColorSequence over it, Holo = animated,
-- TextTone = the colour the name sits in. Art = the 1200 × 300 image (assets/ui/banners), drawn
-- over Fill; the left ~40% of every image is kept calm for the photocard + name.
SeasonConstants.BANNERS = table.freeze({
	table.freeze({ Id = "Sky", Name = "Sky", Fill = C("9ED8F5"), Tag = "FREE", Source = "Default · pick any", Art = "rbxassetid://122382880874699" }),
	table.freeze({ Id = "Lilac", Name = "Lilac", Fill = C("B9A6FF"), Tag = "FREE", Source = "Default · pick any", Art = "rbxassetid://94961475052491" }),
	table.freeze({ Id = "Mint", Name = "Mint", Fill = C("A7E9B8"), Tag = "FREE", Source = "Default · pick any", Art = "rbxassetid://116976406630180" }),
	table.freeze({ Id = "S0Comeback", Name = "S0 Comeback", Fill = C("FF9EC4"), Gradient = seq("B9A6FF", "B9A6FF", "FF9EC4", "FFB3C7", "FFE07A"), Tag = "SEASON", Source = "Season Track · banner at 20, photocard at 24", Art = "rbxassetid://99839980716620" }),
	table.freeze({ Id = "S0Glow", Name = "S0 Glow", Fill = C("A7E9B8"), Gradient = seq("A7E9B8", "A7E9B8", "9ED8F5", "B9A6FF"), Tag = "SEASON", Source = "Season Track · banner at 5, photocard at 10", Art = "rbxassetid://113884756239749" }),
	table.freeze({ Id = "Lightsticks", Name = "Lightsticks", Fill = C("2A2540"), Gradient = seq("2A2540", "2A2540", "3B3360", "FF9EC4"), Tag = "INDEX", Source = "Own 100 songs", Dark = true, Art = "rbxassetid://115176556670381" }),
	table.freeze({ Id = "CityNight", Name = "City Night", Fill = C("3B3360"), Gradient = seq("1E1B2E", "3B3360", "B9A6FF", "FF9EC4"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Dark = true, Art = "rbxassetid://112137843878365" }),
	table.freeze({ Id = "PopArt", Name = "Pop Art", Fill = C("2B2440"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Dark = true, Art = "rbxassetid://118747984932160" }),
	table.freeze({ Id = "Y2KDesktop", Name = "Y2K Desktop", Fill = C("1E1B2E"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Dark = true, Art = "rbxassetid://122816496156746" }),
	table.freeze({ Id = "RetroBloom", Name = "Retro Bloom", Fill = C("4B35A8"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Dark = true, Art = "rbxassetid://73054728430835" }),
	table.freeze({ Id = "ChromeDream", Name = "Chrome Dream", Fill = C("D9B6F5"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Animated = true, Art = "rbxassetid://93344764502642" }),
	table.freeze({ Id = "MascotParade", Name = "Mascot Parade", Fill = C("FFF7EC"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://70853903057368" }),
	table.freeze({ Id = "PastelGem", Name = "Pastel Gem", Fill = C("F2E6F7"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://111940127557534" }),
	table.freeze({ Id = "NeonSeoul", Name = "Neon Seoul", Fill = C("1A1440"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Animated = true, Dark = true, Art = "rbxassetid://87819930455604" }),
	table.freeze({ Id = "LightstickCrowd", Name = "Lightstick Crowd", Fill = C("2E1A52"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Dark = true, Art = "rbxassetid://114523337826923" }),
	table.freeze({ Id = "Mixtape", Name = "Mixtape", Fill = C("FFF1DC"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://122822921710453" }),
	table.freeze({ Id = "PhotocardSwap", Name = "Photocard Swap", Fill = C("FF9EC4"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://120767389505534" }),
	table.freeze({ Id = "CornerStore", Name = "Corner Store", Fill = C("E8FBEE"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://116515872897612" }),
	table.freeze({ Id = "FanLetter", Name = "Fan Letter", Fill = C("FFE4EF"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://72873022048809" }),
	table.freeze({ Id = "MusicShow", Name = "Music Show", Fill = C("FFF6D6"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://115167565916307" }),
	table.freeze({ Id = "PolaroidWall", Name = "Polaroid Wall", Fill = C("F3EBDD"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://103437456449948" }),
	table.freeze({ Id = "AlbumUnboxing", Name = "Album Unboxing", Fill = C("EFEAFF"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Art = "rbxassetid://100194046281956" }),
	table.freeze({ Id = "LoveSlogan", Name = "Love Slogan", Fill = C("FFC8E0"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Animated = true, Art = "rbxassetid://138383735117727" }),
	table.freeze({ Id = "CheerSlogan", Name = "Cheer Slogan", Fill = C("E4F4FF"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Animated = true, Art = "rbxassetid://127773709407230" }),
	table.freeze({ Id = "BiasDoodle", Name = "Bias Doodle", Fill = C("FFF6D6"), Tag = "SHOP", Source = "Shop · Banners + photocards", Shop = true, Animated = true, Art = "rbxassetid://135748026570803" }),
	-- Invite friends: 10 friends played (Constants/ReferralConstants), never sold (the group
	-- chat, a photo booth strip and a SQUAD friendship bracelet)
	table.freeze({ Id = "Squad", Name = "Squad", Fill = C("FFE9F3"), Tag = "FRIENDS", Source = "Invite friends · 10 friends played", Art = "rbxassetid://137503742226955" }),
	-- the VIP Pass: yours while you own it (Engine/DataService), never sold. A gold banner with a
	-- crown pattern; its photocard has a crown bobbing on top and a breathing gold halo (BANNER_FX /
	-- PHOTOCARDS Fx)
	table.freeze({ Id = "VIPGold", Name = "VIP Gold", Fill = C("FFE9A8"), Gradient = seq("FFE9A8", "FFE29A", "F5C542", "C9971C"), Tag = "VIP", Source = "VIP Pass · yours while you have it", Animated = true, Art = "rbxassetid://122317298536303" }),
	table.freeze({ Id = "S0Star", Name = "S0 Star", Fill = C("FFE07A"), Gradient = seq("FFE07A", "FFD24A", "FFE07A", "FFF1A8"), Tag = "TIER", Source = "Reach Star in S0", Art = "rbxassetid://125201482845414" }),
	table.freeze({ Id = "S0Icon", Name = "S0 Icon", Fill = C("FF9EC4"), Gradient = seq("FF9EC4", "FFD2CE", "FF9EC4", "FFB3C7"), Tag = "ANIMATED", Source = "Reach Icon in S0", Animated = true, Art = "rbxassetid://121431333266715" }),
	table.freeze({ Id = "S0Legend", Name = "S0 Legend", Fill = C("FFFFFF"), Gradient = HOLO, Tag = "HOLO", Source = "Reach Legend in S0 · never returns", Animated = true, Art = "rbxassetid://106791514235927" }),
	-- Ranked Season 1 "DEBUT": the Season Pass (TRACK / PREMIUM_TRACK), never sold
	table.freeze({ Id = "S1Debut", Name = "S1 Debut", Fill = C("D9CCFF"), Tag = "SEASON", Source = "S1 Season Pass · banner at 5, photocard at 10", Art = "rbxassetid://104906014406407" }),
	table.freeze({ Id = "S1DebutLive", Name = "S1 Debut Live", Fill = C("2A2540"), Tag = "ANIMATED", Source = "S1 Season Pass · banner at 25, photocard at 35", Animated = true, Dark = true, Art = "rbxassetid://127766836811852" }),
	table.freeze({ Id = "S1Premium", Name = "S1 Premium", Fill = C("E7DFFF"), Tag = "PREMIUM", Source = "S1 Premium Pass · banner at 1, photocard at 20", Art = "rbxassetid://136049993497076" }),
	table.freeze({ Id = "S1PremiumLive", Name = "S1 Premium Live", Fill = C("3B2E6E"), Tag = "PREMIUM", Source = "S1 Premium Pass · banner at 30, photocard at 45", Animated = true, Dark = true, Art = "rbxassetid://128219741001858" }),
	table.freeze({ Id = "S1Holo", Name = "S1 Holo", Fill = C("FBF2FF"), Gradient = HOLO, Tag = "HOLO", Source = "S1 Premium Pass · tier 50 · never returns", Animated = true, Art = "rbxassetid://126397219663968" }),
})
-- the picker shows this many a page (a 4 × 3 grid), with ‹ › in its header past that
-- photocards: one per banner (same Id, name, tag + source), three image layers on the Profile
-- photocard's shape (280 × 334, photo window 12,12 256 × 228): Face (card + name plate), Photo
-- (behind the avatar) and Deco (stickers over the window). assets/ui/photocards. A banner + its
-- photocard is a set. Fx = SeasonFx effects (see Modules/UI/SeasonFx).
SeasonConstants.PHOTOCARDS = table.freeze({
	table.freeze({ Id = "Sky", Face = "rbxassetid://119061865579712", Photo = "rbxassetid://72140529020333", Deco = "rbxassetid://88005047175412" }),
	table.freeze({ Id = "Lilac", Face = "rbxassetid://95545539731191", Photo = "rbxassetid://107977577126282", Deco = "rbxassetid://139004081582154" }),
	table.freeze({ Id = "Mint", Face = "rbxassetid://91076255485657", Photo = "rbxassetid://133730307605414", Deco = "rbxassetid://136447155936527" }),
	table.freeze({ Id = "S0Comeback", Face = "rbxassetid://108128726396382", Photo = "rbxassetid://95642261521279", Deco = "rbxassetid://138257925305753", Fx = { { Kind = "Confetti", Layer = "Photo", Area = { 0, 0, 1, 1 }, Count = 14 }, { Kind = "Sparkle", At = { { 0.093, 0.749, 0.109 } } } } }),
	table.freeze({ Id = "S0Glow", Face = "rbxassetid://101062805392559", Photo = "rbxassetid://103301335242084", Deco = "rbxassetid://114166866719722", Fx = { { Kind = "Glow", At = { { 0.893, 0.078, 0.2, "FFE07A" } } }, { Kind = "Glow", Layer = "Photo", At = { { 0.141, 0.211, 0.219, "FF9EC4" }, { 0.852, 0.342, 0.281, "FFE07A" }, { 0.188, 0.825, 0.188, "FFFFFF" }, { 0.82, 0.868, 0.219, "FF9EC4" } } }, { Kind = "Sparkle", At = { { 0.107, 0.749, 0.109 }, { 0.893, 0.766, 0.089 } } } } }),
	table.freeze({ Id = "Lightsticks", Face = "rbxassetid://106886286585631", Photo = "rbxassetid://97619553209723", Deco = "rbxassetid://135565533029606" }),
	table.freeze({ Id = "CityNight", Face = "rbxassetid://95397970892569", Photo = "rbxassetid://137477381840051", Deco = "rbxassetid://101404560387608" }),
	table.freeze({ Id = "PopArt", Face = "rbxassetid://115537992489445", Photo = "rbxassetid://87696933767713", Deco = "rbxassetid://123496984465777" }),
	table.freeze({ Id = "Y2KDesktop", Face = "rbxassetid://75026928743192", Photo = "rbxassetid://116660554636841", Deco = "rbxassetid://71874407787619" }),
	table.freeze({ Id = "RetroBloom", Face = "rbxassetid://134428048652424", Photo = "rbxassetid://71257568198134", Deco = "rbxassetid://127011137020037" }),
	table.freeze({ Id = "ChromeDream", Face = "rbxassetid://130524959042811", Photo = "rbxassetid://127506030703458", Deco = "rbxassetid://109472325261723", Fx = { { Kind = "Holo", Alpha = 0.82 }, { Kind = "Sparkle", Soft = true, At = { { 0.107, 0.09, 0.079 }, { 0.936, 0.898, 0.063 }, { 0.064, 0.898, 0.056 } } }, { Kind = "Sparkle", Soft = true, Layer = "Photo", At = { { 0.789, 0.167, 0.069 }, { 0.133, 0.693, 0.061 } } } } }),
	table.freeze({ Id = "MascotParade", Face = "rbxassetid://124942287849483", Photo = "rbxassetid://138169082010036", Deco = "rbxassetid://113371062836680" }),
	table.freeze({ Id = "PastelGem", Face = "rbxassetid://109912899213827", Photo = "rbxassetid://85477617547396", Deco = "rbxassetid://98745820887983" }),
	table.freeze({ Id = "NeonSeoul", Face = "rbxassetid://102648297286667", Photo = "rbxassetid://92203061872836", Deco = "rbxassetid://136325065136709", Fx = { { Kind = "Glow", Flicker = true, At = { { 0.88, 0.287, 0.22, "FF5FA8" }, { 0.15, 0.665, 0.17, "FF5FA8" }, { 0.236, 0.11, 0.15, "FFF6C8" } } } } }),
	table.freeze({ Id = "LightstickCrowd", Face = "rbxassetid://136116035577224", Photo = "rbxassetid://104734834990873", Deco = "rbxassetid://89495527811596" }),
	table.freeze({ Id = "Mixtape", Face = "rbxassetid://82779448828591", Photo = "rbxassetid://102374397453746", Deco = "rbxassetid://88515233303856" }),
	table.freeze({ Id = "PhotocardSwap", Face = "rbxassetid://77571232670242", Photo = "rbxassetid://84374909808052", Deco = "rbxassetid://124772323829969" }),
	table.freeze({ Id = "CornerStore", Face = "rbxassetid://92132879759933", Photo = "rbxassetid://138230961760920", Deco = "rbxassetid://92010979438240" }),
	table.freeze({ Id = "FanLetter", Face = "rbxassetid://103222037526668", Photo = "rbxassetid://96560544124840", Deco = "rbxassetid://85323740225454" }),
	table.freeze({ Id = "MusicShow", Face = "rbxassetid://122399138434551", Photo = "rbxassetid://139845995567728", Deco = "rbxassetid://88215341739393" }),
	table.freeze({ Id = "PolaroidWall", Face = "rbxassetid://139140021029218", Photo = "rbxassetid://92686898441583", Deco = "rbxassetid://112143533213378" }),
	table.freeze({ Id = "AlbumUnboxing", Face = "rbxassetid://115975829620834", Photo = "rbxassetid://86935404629192", Deco = "rbxassetid://104565841282029" }),
	table.freeze({ Id = "LoveSlogan", Face = "rbxassetid://96448553634463", Photo = "rbxassetid://132975007654476", Deco = "rbxassetid://125222029234802", Fx = { { Kind = "Masked", Mode = "Rainbow", Fill = "LoveTagFill", Line = "LoveTagLine", At = { 0.5, 0.075, 0.67 } }, { Kind = "Sway", Layer = "Photo", At = { { "SlogCloud", 0.205, 0.181, 0.263 }, { "SlogCloud", 0.839, 0.33, 0.205 } } }, { Kind = "Sway", At = { { "HeartRed", 0.911, 0.697, 0.161 } } }, { Kind = "Sparkle", At = { { 0.089, 0.712, 0.092 } } } } }),
	table.freeze({ Id = "CheerSlogan", Face = "rbxassetid://95188645492301", Photo = "rbxassetid://129770402001717", Deco = "rbxassetid://109761433262707", Fx = { { Kind = "Glow", Layer = "Photo", At = { { 0.498, 0.385, 1.073, "FF9EC4" } } }, { Kind = "Sway", Bounce = true, At = { { "HeartPink", 0.893, 0.097, 0.259 }, { "HeartRed", 0.08, 0.719, 0.161 } } }, { Kind = "Sparkle", At = { { 0.92, 0.712, 0.082 } } } } }),
	table.freeze({ Id = "BiasDoodle", Face = "rbxassetid://93542400721314", Photo = "rbxassetid://98639927579793", Deco = "rbxassetid://109271029648876", Fx = { { Kind = "Masked", Mode = "Pulse", Fill = "BiasTagFill", Line = "BiasTagLine", At = { 0.83, 0.112, 0.375 } }, { Kind = "Sway", Layer = "Photo", At = { { "DoodleStar", 0.146, 0.187, 0.205 }, { "DoodleSpiral", 0.859, 0.198, 0.283 } } }, { Kind = "Sway", At = { { "HeartRed", 0.08, 0.719, 0.161 } } }, { Kind = "Sparkle", At = { { 0.92, 0.712, 0.082 } } } } }),
	table.freeze({ Id = "Squad", Face = "rbxassetid://119278956942061", Photo = "rbxassetid://109408215595176", Deco = "rbxassetid://107091325135758" }),
	table.freeze({ Id = "VIPGold", Face = "rbxassetid://116605820147521", Photo = "rbxassetid://129475362176220", Deco = "rbxassetid://96894658237921", Fx = { { Kind = "Aura", Colour = "FFE07A" }, { Kind = "Bob", At = { { "VIPCrown", 0.5, -0.02, 0.32 } } }, { Kind = "Glow", Layer = "Photo", At = { { 0.5, 0.36, 0.9, "FFF6D6" } } }, { Kind = "Sparkle", At = { { -0.02, 0.33, 0.07 }, { 1.02, 0.6, 0.06 }, { 0.93, 0.08, 0.05 } } } } }),
	table.freeze({ Id = "S0Star", Face = "rbxassetid://104586905526639", Photo = "rbxassetid://116362065962637", Deco = "rbxassetid://133164242791332", Fx = { { Kind = "Masked", Mode = "Pulse", Fill = "StarCardFill", Line = "StarCardLine", At = { 0.886, 0.09, 0.229 } }, { Kind = "Sparkle", At = { { 0.907, 0.754, 0.089 } } } } }),
	table.freeze({ Id = "S0Icon", Face = "rbxassetid://125414317299661", Photo = "rbxassetid://87307637208247", Deco = "rbxassetid://114201224274124", Fx = { { Kind = "Spin", Image = "Vinyl", At = { { 0.879, 0.09, 0.189, 50 } } }, { Kind = "Spin", Image = "Vinyl", Layer = "Photo", At = { { 0.109, 0.825, 0.292, -35 } } }, { Kind = "Sparkle", At = { { 0.1, 0.754, 0.099 }, { 0.907, 0.766, 0.079 } } } } }),
	table.freeze({ Id = "S1Debut", Face = "rbxassetid://72646500063315", Photo = "rbxassetid://91776540203035", Deco = "rbxassetid://113220414871790", Fx = { { Kind = "Sparkle", At = { { 0.882, 0.716, 0.079 } } } } }),
	table.freeze({ Id = "S1DebutLive", Face = "rbxassetid://134272930874502", Photo = "rbxassetid://113584354351517", Deco = "rbxassetid://99253304138373", Fx = { { Kind = "Glow", Layer = "Photo", Flicker = true, At = { { 0.38, 0.85, 0.5, "FFF6C8" }, { 0.62, 0.85, 0.5, "FFF6C8" } } }, { Kind = "Confetti", Layer = "Photo", Area = { 0, 0, 1, 0.75 }, Count = 12 }, { Kind = "Sparkle", At = { { 0.882, 0.716, 0.079 }, { 0.079, 0.078, 0.064 } } } } }),
	table.freeze({ Id = "S1Premium", Face = "rbxassetid://135206658424595", Photo = "rbxassetid://80310289487980", Deco = "rbxassetid://98085093809912", Fx = { { Kind = "Sparkle", At = { { 0.882, 0.716, 0.079 } } } } }),
	table.freeze({ Id = "S1PremiumLive", Face = "rbxassetid://135380344328314", Photo = "rbxassetid://138928452914121", Deco = "rbxassetid://90777233710418", Fx = { { Kind = "Rays", Layer = "Photo", At = { 0.5, 0.45, 1.4 }, Speed = 8 }, { Kind = "Sparkle", At = { { 0.882, 0.716, 0.079 }, { 0.082, 0.081, 0.064 }, { 0.118, 0.704, 0.1 } } } } }),
	table.freeze({ Id = "S0Legend", Face = "rbxassetid://114220390054677", Photo = "rbxassetid://93930596805719", Deco = "rbxassetid://84244901864688", Fx = { { Kind = "Holo", Alpha = 0.8 }, { Kind = "Rays", Layer = "Photo", At = { 0.5, 0.43, 1.4 }, Speed = 10 }, { Kind = "Sparkle", At = { { 0.893, 0.084, 0.179 }, { 0.107, 0.09, 0.119 }, { 0.1, 0.754, 0.129 }, { 0.907, 0.76, 0.099 } } } } }),
})
-- banner animations (SeasonFx), by banner Id; positions are fractions of the banner art
SeasonConstants.BANNER_FX = table.freeze({
	S0Comeback = { { Kind = "Confetti", Area = { 0.45, 0, 1, 1 }, Count = 26 } },
	VIPGold = { { Kind = "Sparkle", At = { { 0.6, 0.18, 0.03 }, { 0.79, 0.63, 0.024 }, { 0.93, 0.22, 0.034 }, { 0.69, 0.84, 0.02 }, { 0.87, 0.46, 0.018 } } } },
	S0Glow = { { Kind = "Glow", At = { { 0.517, 0.667, 0.087, "FFFFFF" }, { 0.6, 0.3, 0.113, "FF9EC4" }, { 0.708, 0.633, 0.14, "FFE07A" }, { 0.817, 0.267, 0.1, "FFFFFF" }, { 0.9, 0.667, 0.127, "FF9EC4" }, { 0.967, 0.233, 0.08, "FFE07A" } } }, { Kind = "Sparkle", At = { { 0.658, 0.133, 0.032 }, { 0.775, 0.867, 0.028 }, { 0.942, 0.9, 0.028 } } } },
	ChromeDream = { { Kind = "Holo", Alpha = 0.82 }, { Kind = "Sparkle", Soft = true, At = { { 0.547, 0.156, 0.026 }, { 0.85, 0.898, 0.022 }, { 0.977, 0.156, 0.03 }, { 0.508, 0.898, 0.017 }, { 0.674, 0.117, 0.015 }, { 0.918, 0.547, 0.013 } } } },
	NeonSeoul = { { Kind = "Glow", Flicker = true, At = { { 0.62, 0.578, 0.186, "FF5FA8" }, { 0.776, 0.535, 0.225, "5FF2FF" }, { 0.938, 0.156, 0.146, "FFF6C8" }, { 0.903, 0.723, 0.107, "FF5FA8" } } } },
	S0Star = { { Kind = "Masked", Mode = "Pulse", Fill = "StarBigFill", Line = "StarBigLine", At = { 0.75, 0.5, 0.167 } }, { Kind = "Sparkle", At = { { 0.633, 0.8, 0.037 }, { 0.842, 0.133, 0.032 } } } },
	S0Icon = { { Kind = "Spin", Image = "Vinyl", At = { { 0.75, 0.5, 0.176, 40 }, { 0.9, 0.733, 0.103, -60 } } }, { Kind = "Sparkle", At = { { 0.65, 0.233, 0.037 }, { 0.842, 0.133, 0.03 }, { 0.983, 0.767, 0.028 } } } },
	S0Legend = { { Kind = "Rays", At = { 0.767, 0.5, 0.6 }, Speed = 10 }, { Kind = "Masked", Mode = "Rainbow", Fill = "LegendIconFill", Line = "LegendIconLine", At = { 0.767, 0.5, 0.167 } }, { Kind = "Sparkle", At = { { 0.583, 0.267, 0.051 }, { 0.917, 0.2, 0.06 }, { 0.95, 0.8, 0.042 }, { 0.633, 0.8, 0.032 }, { 0.867, 0.9, 0.028 } } } },
	LoveSlogan = { { Kind = "Shine" }, { Kind = "Masked", Mode = "Rainbow", Fill = "LoveWordFill", Line = "LoveWordLine", At = { 0.716, 0.479, 0.625 } }, { Kind = "Sway", At = { { "SlogCloud", 0.399, 0.25, 0.104 }, { "SlogCloud", 0.94, 0.108, 0.08 }, { "NoteWhite", 0.498, 0.192, 0.062 }, { "NoteYellow", 0.976, 0.45, 0.051 }, { "HeartRed", 0.417, 0.708, 0.05 }, { "HeartWhite", 0.637, 0.167, 0.036 } } }, { Kind = "Sparkle", At = { { 0.583, 0.854, 0.029 }, { 0.792, 0.125, 0.031 }, { 0.983, 0.833, 0.024 }, { 0.333, 0.125, 0.022 } } } },
	CheerSlogan = { { Kind = "Shine" }, { Kind = "Glow", At = { { 0.583, 0.5, 0.354, "FF9EC4" }, { 0.854, 0.542, 0.354, "FFFFFF" } } }, { Kind = "Hop", At = { { "HopH", 0.474, 0.492, 0.177 }, { "HopW", 0.55, 0.492, 0.177 }, { "HopA", 0.625, 0.492, 0.177 }, { "HopI", 0.677, 0.492, 0.177 }, { "HopT", 0.726, 0.492, 0.177 }, { "HopI", 0.775, 0.492, 0.177 }, { "HopN", 0.827, 0.492, 0.177 }, { "HopG", 0.895, 0.492, 0.177 }, { "HopBang", 0.947, 0.492, 0.177 } } }, { Kind = "Sway", Bounce = true, At = { { "HeartPink", 0.471, 0.192, 0.073 }, { "HeartRed", 0.969, 0.292, 0.06 }, { "HeartWhite", 0.729, 0.892, 0.04 } } }, { Kind = "Sparkle", At = { { 0.667, 0.125, 0.031 }, { 0.417, 0.792, 0.026 }, { 0.983, 0.808, 0.024 }, { 0.312, 0.25, 0.024 } } } },
	BiasDoodle = { { Kind = "Shine" }, { Kind = "Masked", Mode = "Pulse", Fill = "BiasWordFill", Line = "BiasWordLine", At = { 0.743, 0.508, 0.396 } }, { Kind = "Sway", At = { { "DoodleStar", 0.49, 0.292, 0.058 }, { "DoodleSpiral", 0.948, 0.267, 0.083 }, { "DoodleArrow", 0.479, 0.667, 0.083 }, { "HeartRed", 0.531, 0.817, 0.04 } } }, { Kind = "Sparkle", At = { { 0.917, 0.583, 0.029 }, { 0.562, 0.192, 0.026 }, { 0.417, 0.458, 0.022 } } } },
	S1DebutLive = { { Kind = "Glow", Flicker = true, At = { { 0.61, 0.85, 0.16, "FFF6C8" }, { 0.73, 0.85, 0.16, "FFF6C8" }, { 0.67, 0.7, 0.13, "FF9EC4" } } }, { Kind = "Sparkle", At = { { 0.49, 0.22, 0.037 }, { 0.88, 0.2, 0.03 }, { 0.83, 0.86, 0.027 } } } },
	S1PremiumLive = { { Kind = "Rays", At = { 0.78, 0.5, 0.6 }, Speed = 8 }, { Kind = "Sparkle", At = { { 0.5, 0.85, 0.03 }, { 0.66, 0.86, 0.024 }, { 0.89, 0.62, 0.027 }, { 0.6, 0.18, 0.04 } } } },
	S1Holo = { { Kind = "Holo", Alpha = 0.8 }, { Kind = "Sparkle", At = { { 0.58, 0.2, 0.043 }, { 0.9, 0.18, 0.037 }, { 0.92, 0.8, 0.05 }, { 0.57, 0.82, 0.03 } } } },
})
-- the images the effects use
SeasonConstants.FX_IMAGES = table.freeze({
	FlowerOrange = "rbxassetid://116919994382602",
	FlowerYellow = "rbxassetid://80583273140442",
	FlowerPink = "rbxassetid://138885098588904",
	Vinyl = "rbxassetid://76971127570840",
	Rays = "rbxassetid://140372449518848",
	Glow = "rbxassetid://118244830983530",
	Sparkle = "rbxassetid://91554616661236",
	VIPCrown = "rbxassetid://127211190617908", -- the VIP Gold photocard's crown (the VIP pass icon, assets/ui/VIPPass.png)
	SparkleSoft = "rbxassetid://132383516641236",
	LegendIconFill = "rbxassetid://91164921444574",
	LegendIconLine = "rbxassetid://120888042439632",
	StarBigFill = "rbxassetid://80728911154906",
	StarBigLine = "rbxassetid://115903617689972",
	StarCardFill = "rbxassetid://127370401040216",
	StarCardLine = "rbxassetid://100429386577374",
	BiasTagFill = "rbxassetid://89505069343530",
	BiasTagLine = "rbxassetid://130503479148399",
	BiasWordFill = "rbxassetid://103881004246674",
	BiasWordLine = "rbxassetid://91451722060801",
	DoodleArrow = "rbxassetid://117673121595221",
	DoodleSpiral = "rbxassetid://129256583377383",
	DoodleStar = "rbxassetid://122054567844574",
	HeartPink = "rbxassetid://113427922160561",
	HeartRed = "rbxassetid://106717555630410",
	HeartWhite = "rbxassetid://122810835481825",
	HopA = "rbxassetid://126050081831789",
	HopBang = "rbxassetid://115599718194348",
	HopG = "rbxassetid://99425356124219",
	HopH = "rbxassetid://96821545641790",
	HopI = "rbxassetid://72200880386825",
	HopN = "rbxassetid://135735417636814",
	HopT = "rbxassetid://88472141707703",
	HopW = "rbxassetid://86965582074478",
	LoveTagFill = "rbxassetid://103123535306727",
	LoveTagLine = "rbxassetid://71251395019221",
	LoveWordFill = "rbxassetid://115191505873074",
	LoveWordLine = "rbxassetid://112824961552017",
	NoteWhite = "rbxassetid://117272396847013",
	NoteYellow = "rbxassetid://126449178775219",
	SlogCloud = "rbxassetid://118892108890719",
})
SeasonConstants.BANNERS_PER_PAGE = 12
SeasonConstants.DEFAULT_PHOTOCARD = "Sky"
SeasonConstants.FREE_PHOTOCARDS = table.freeze({ Sky = true, Lilac = true, Mint = true })

-- a photocard by Id, with its banner's Name / Tag / Source (nil if there's no such card)
local photocardCache = {}
function SeasonConstants.Photocard(id: string?)
	if not id then
		return nil
	end
	if photocardCache[id] then
		return photocardCache[id]
	end
	for _, card in SeasonConstants.PHOTOCARDS do
		if card.Id == id then
			local banner = SeasonConstants.Banner(id)
			local merged = table.clone(card)
			merged.Name, merged.Tag, merged.Source = banner.Name, banner.Tag, banner.Source
			photocardCache[id] = table.freeze(merged)
			return photocardCache[id]
		end
	end
	return nil
end

SeasonConstants.DEFAULT_BANNER = "Sky"
SeasonConstants.FREE_BANNERS = table.freeze({ Sky = true, Lilac = true, Mint = true })
-- Studio only: own every banner + photocard so the STYLE picker shows them all while testing
-- (live servers always use the player's real list). Off: Studio shows only what you own too.
SeasonConstants.STUDIO_OWN_ALL = false

function SeasonConstants.Banner(id: string?)
	for _, banner in SeasonConstants.BANNERS do
		if banner.Id == id then
			return banner
		end
	end
	return SeasonConstants.BANNERS[1]
end

-- The Season Pass (Ranked Season 1 "DEBUT": the Events screen's Season Pass tab, design board
-- "140b", and the Season screen's Track): 50 tiers, STARS_PER_MILESTONE Stars each. TRACK is the
-- free row, PREMIUM_TRACK the row the season's Premium Pass (PREMIUM) unlocks; tier n of either
-- row needs n × STARS_PER_MILESTONE Stars, and each row is claimed in order (Engine/SeasonService).
-- Kind picks the card art and what's granted:
--   Coins (Amount) · Ticket (Amount pack tickets) · CardPoints (Amount, card upgrades) ·
--   Luck (Minutes of the Luck potion) · Pack (Amount of the AlbumConstants.PREMIUM_PACKS Pack) ·
--   Banner / Photocard (an Id in BANNERS / PHOTOCARDS) · Title (Title at TitleTier: 1 Normal,
--   2 Gold, 3 Rainbow; a lower tier never replaces a higher one) · Mic (a ShopCatalog.Mics Id) ·
--   Set (a ShopCatalog.Sets Id: its stage + mic) · Frame (a photocard frame: no item yet)
-- Big = a headline reward (its tile stands out, "big rewards ahead"). The S1 cosmetics (S1Debut…,
-- S1Premium…) are being made: until their art is in BANNERS / PHOTOCARDS / ShopCatalog, claiming
-- one gives nothing, and SeasonService grants it to everyone who claimed it once it exists.
SeasonConstants.STARS_PER_MILESTONE = 100
SeasonConstants.TRACK = table.freeze({
	{ Kind = "Coins", Amount = 100 }, -- 1
	{ Kind = "Ticket", Amount = 1 },
	{ Kind = "CardPoints", Amount = 25 },
	{ Kind = "Luck", Minutes = 15 },
	{ Kind = "Banner", Name = "S1 Debut banner", Banner = "S1Debut", Big = true }, -- 5
	{ Kind = "Coins", Amount = 200 },
	{ Kind = "Ticket", Amount = 1 },
	{ Kind = "CardPoints", Amount = 30 },
	{ Kind = "Coins", Amount = 200 },
	{ Kind = "Photocard", Name = "S1 Debut", Photocard = "S1Debut", Big = true }, -- 10
	{ Kind = "Coins", Amount = 250 },
	{ Kind = "Ticket", Amount = 1 },
	{ Kind = "CardPoints", Amount = 40 },
	{ Kind = "Luck", Minutes = 30 },
	{ Kind = "Title", Name = "S1 Debut", Title = "S1 Debut", TitleTier = 1, Big = true }, -- 15
	{ Kind = "Coins", Amount = 250 },
	{ Kind = "Ticket", Amount = 1 },
	{ Kind = "CardPoints", Amount = 50 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Mic", Name = "S1 Debut mic", Mic = "S1DebutMic", Big = true }, -- 20
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Luck", Minutes = 30 },
	{ Kind = "Ticket", Amount = 1 },
	{ Kind = "CardPoints", Amount = 60 },
	{ Kind = "Banner", Name = "S1 Debut animated banner", Banner = "S1DebutLive", Big = true }, -- 25
	{ Kind = "Coins", Amount = 350 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "CardPoints", Amount = 75 },
	{ Kind = "Pack", Pack = "photobook", Amount = 1, Name = "Photobook pack" },
	{ Kind = "Title", Name = "S1 Debut (gold)", Title = "S1 Debut", TitleTier = 2, Big = true }, -- 30
	{ Kind = "Coins", Amount = 400 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Luck", Minutes = 30 },
	{ Kind = "CardPoints", Amount = 90 },
	{ Kind = "Photocard", Name = "S1 Debut animated", Photocard = "S1DebutLive", Big = true }, -- 35
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "CardPoints", Amount = 100 },
	{ Kind = "Pack", Pack = "photobook", Amount = 1, Name = "Photobook pack" },
	{ Kind = "Stage", Name = "S1 Debut stage", Stage = "S1DebutStage", Big = true }, -- 40 (the mic came at 20)
	{ Kind = "Coins", Amount = 450 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Luck", Minutes = 60 },
	{ Kind = "CardPoints", Amount = 120 },
	{ Kind = "Pack", Pack = "photobook", Amount = 3, Name = "3 Photobook packs" }, -- 45
	{ Kind = "Coins", Amount = 500 },
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "CardPoints", Amount = 150 },
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "Title", Name = "S1 Debut (rainbow)", Title = "S1 Debut", TitleTier = 3, Big = true }, -- 50
})
SeasonConstants.PREMIUM_TRACK = table.freeze({
	{ Kind = "Banner", Name = "S1 Premium banner", Banner = "S1Premium", Big = true }, -- 1
	{ Kind = "Coins", Amount = 300 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "CardPoints", Amount = 50 },
	{ Kind = "Ticket", Amount = 2 }, -- 5
	{ Kind = "Luck", Minutes = 30 },
	{ Kind = "Coins", Amount = 500 },
	{ Kind = "Pack", Pack = "photobook", Amount = 1, Name = "Photobook pack" },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Title", Name = "S1 Debut VIP", Title = "S1 Debut VIP", TitleTier = 1, Big = true }, -- 10 (goes rainbow at 50)
	{ Kind = "Luck", Minutes = 30 },
	{ Kind = "CardPoints", Amount = 80 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Coins", Amount = 500 },
	{ Kind = "Pack", Pack = "photobook", Amount = 1, Name = "Photobook pack" }, -- 15
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "Ticket", Amount = 2 },
	{ Kind = "Luck", Minutes = 60 },
	{ Kind = "CardPoints", Amount = 100 },
	{ Kind = "Photocard", Name = "S1 Premium", Photocard = "S1Premium", Big = true }, -- 20
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "Coins", Amount = 700 },
	{ Kind = "Pack", Pack = "photobook", Amount = 1, Name = "Photobook pack" },
	{ Kind = "CardPoints", Amount = 120 },
	{ Kind = "Mic", Name = "S1 Premium mic", Mic = "S1PremiumMic", Big = true }, -- 25
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "Ticket", Amount = 4 },
	{ Kind = "Luck", Minutes = 60 },
	{ Kind = "CardPoints", Amount = 150 },
	{ Kind = "Banner", Name = "S1 Premium animated banner", Banner = "S1PremiumLive", Big = true }, -- 30
	{ Kind = "Ticket", Amount = 3 },
	{ Kind = "Coins", Amount = 900 },
	{ Kind = "Pack", Pack = "photobook", Amount = 1, Name = "Photobook pack" },
	{ Kind = "CardPoints", Amount = 180 },
	{ Kind = "Ticket", Amount = 4 }, -- 35
	{ Kind = "Coins", Amount = 1000 },
	{ Kind = "Luck", Minutes = 60 },
	{ Kind = "CardPoints", Amount = 200 },
	{ Kind = "Pack", Pack = "photobook", Amount = 2, Name = "2 Photobook packs" },
	{ Kind = "Stage", Name = "S1 Premium Stage", Stage = "S1PremiumStage", Big = true }, -- 40 (the mic came at 25)
	{ Kind = "Ticket", Amount = 4 },
	{ Kind = "Ticket", Amount = 5 },
	{ Kind = "Luck", Minutes = 120 },
	{ Kind = "CardPoints", Amount = 250 },
	{ Kind = "Photocard", Name = "S1 Premium animated", Photocard = "S1PremiumLive", Big = true }, -- 45
	{ Kind = "Coins", Amount = 1500 },
	{ Kind = "Ticket", Amount = 5 },
	{ Kind = "CardPoints", Amount = 300 },
	{ Kind = "Pack", Pack = "photobook", Amount = 3, Name = "3 Photobook packs" },
	-- the holo banner rides with the title (Also: granted with it)
	{ Kind = "Title", Name = "S1 Debut VIP + holo banner", Title = "S1 Debut VIP", TitleTier = 3, Also = { Kind = "Banner", Banner = "S1Holo" }, Big = true }, -- 50
})
-- the row a claim names: "Free" (default) or "Premium"
function SeasonConstants.Row(row: string?)
	return if row == "Premium" then SeasonConstants.PREMIUM_TRACK else SeasonConstants.TRACK
end

-- the season's Premium Pass: a developer product bought once a season (saved as Season.PremiumId
-- = the season it was bought in, so it ends with the season). ProductId 0 = not on sale yet (the
-- button reads "Soon"). Robux is the price shown until the live price loads (Modules/Prices).
-- STUDIO_PREMIUM: Studio playtests act as if it's owned, to test the premium row.
SeasonConstants.PREMIUM = table.freeze({ Name = "Season 1 Premium Pass", ProductId = 0, Robux = 0 })
SeasonConstants.STUDIO_PREMIUM = true

-- Ranked missions (the Events screen's Ranked Season 1 Missions tab, board "140a"): they pay
-- Stars straight into the pass (no daily Star cap). Daily ones start again every UTC day, the
-- season's last the season. Stat is what SeasonService.Record counts (MISSION_STATS); a mission
-- with Rank instead counts how many of Ranks (default both) have peaked at that tier or higher.
-- Id is saved: never rename one. Go: what its button opens ("Ranked" = Play's Ranked tab).
SeasonConstants.MISSION_STATS = table.freeze({ "RankedDuels", "RankedWins", "RankedCorrect", "EncoreRaces", "EncoreTop2", "EncoreWins" })
SeasonConstants.MISSIONS = table.freeze({
	Daily = table.freeze({
		table.freeze({ Id = "rwins2", Text = "Win 2 ranked duels", Stat = "RankedWins", Goal = 2, Stars = 40, Go = "Ranked" }),
		table.freeze({ Id = "races3", Text = "Play 3 Ranked Encore races", Stat = "EncoreRaces", Goal = 3, Stars = 30, Go = "Ranked", Hint = "Any place counts" }),
		table.freeze({ Id = "top2", Text = "Finish top 2 in a Ranked Encore race", Stat = "EncoreTop2", Goal = 1, Stars = 30, Go = "Ranked" }),
		table.freeze({ Id = "correct15", Text = "Guess 15 songs right in ranked", Stat = "RankedCorrect", Goal = 15, Stars = 20, Go = "Ranked", Hint = "Ranked Duel or Ranked Encore" }),
	}),
	Season = table.freeze({
		table.freeze({ Id = "rwins25", Text = "Win 25 ranked duels", Stat = "RankedWins", Goal = 25, Stars = 150, Go = "Ranked" }),
		table.freeze({ Id = "ewins10", Text = "Win 10 Ranked Encore races", Stat = "EncoreWins", Goal = 10, Stars = 150, Go = "Ranked", Hint = "1st place" }),
		table.freeze({ Id = "rduels50", Text = "Play 50 ranked duels", Stat = "RankedDuels", Goal = 50, Stars = 150, Go = "Ranked", Hint = "Win or lose" }),
		table.freeze({ Id = "idolboth", Text = "Reach Idol in both ranks", Rank = "Idol", Goal = 2, Stars = 250, Go = "Ranked", Hint = "Your peak counts: Ranked Duel and Ranked Encore" }),
		table.freeze({ Id = "starduel", Text = "Reach Star in Ranked Duel", Rank = "Star", Ranks = table.freeze({ "Duel" }), Goal = 1, Stars = 300, Go = "Ranked" }),
	}),
})

-- a mission by Id: the mission and whether it's a daily one
function SeasonConstants.Mission(id: string)
	for _, kind in { "Daily", "Season" } do
		for _, m in SeasonConstants.MISSIONS[kind] do
			if m.Id == id then
				return m, kind == "Daily"
			end
		end
	end
	return nil, false
end

-- a mission's progress and goal. counts: stat → count (today's for a daily one); peaks: the
-- RANKS key → that rank's peak SP this season
function SeasonConstants.MissionProgress(mission, counts: { [string]: number }, peaks: { [string]: number }): (number, number)
	if mission.Rank then
		local need
		for _, tier in SeasonConstants.TIERS do
			if tier.Name == mission.Rank then
				need = tier.Min
			end
		end
		local have = 0
		for _, key in mission.Ranks or { "Duel", "Encore" } do
			if (peaks[key] or 0) >= (need or math.huge) then
				have += 1
			end
		end
		return have, mission.Goal
	end
	return counts[mission.Stat] or 0, mission.Goal
end

-- how Stars are earned (the Track page's "Earn Stars" tiles)
SeasonConstants.EARN = table.freeze({
	{ Value = "+10", Label = "Duel played", Icon = "Duel", Sub = "15 a day count", Colour = C("FFFFFF") },
	{ Value = "+10", Label = "Duel won", Icon = "Win", Sub = "on top of played", Colour = C("A7E9B8") },
	{ Value = "+20", Label = "Daily quest", Icon = "Daily", Sub = "3 a day", Colour = C("FFE07A") },
	{ Value = "+5", Label = "Solo game", Icon = "Solo", Sub = "10 a day count", Colour = C("CDEBFA") },
})
SeasonConstants.SOLO_STARS = 5
-- season titles: their chip is holo foil with the season's badge in front (Modules/UI/TitleChip),
-- not a set title's Normal / Gold / Rainbow. Title → badge. (None yet: S0 Comeback is Rainbow.)
SeasonConstants.SEASON_TITLES = table.freeze({}) -- (S1 titles have their own looks: TitleChip TITLE_LOOKS)
-- what Engine/SeasonService gives (keep in step with EARN above) and how many count a day (UTC)
SeasonConstants.STARS = table.freeze({ Duel = 10, Win = 10, Quest = 20, Solo = 5 })
SeasonConstants.DAILY_STARS = table.freeze({ Duel = 15, Quest = 3, Solo = 10 }) -- Win rides on Duel

return table.freeze(SeasonConstants)
