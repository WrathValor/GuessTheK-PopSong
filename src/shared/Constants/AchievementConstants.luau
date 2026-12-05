--| AchievementConstants
-- Achievements (design boards "105 · Binder · Achievements", "105b · Groups", "105c · unlocked";
-- Modules/Library/Achievements, Engine/AchievementService). Two kinds:
--   Milestones  named tracks with tiers ("Pack Opener III · tier 3 of 5"), each tier claimed
--               once, in order. Stat = what Achievements.Stats counts:
--                 Packs (packs opened, Statistics.PacksOpened), Unique (different cards owned),
--                 Gold (cards at Gold or better), Lucky (cards Lucky Draw or rarer), Fansign
--                 (cards Fansign or rarer), Albums (albums finished), Wins, Correct, Perfect,
--                 Streak (best win streak), Stars (song mastery stars), Daily (Daily Songs
--                 solved), Binder (binder coins collected, Statistics.BinderCollected),
--                 Level, Sold (cards sold on the Market)
--   Groups      made from the catalogue for every group with card art (Achievements.ForGroup):
--               an album finished (points only: finishing pays its set bonus already), every
--               rarity of a member up to Signed Polaroid, every member at Gold, a One of One
-- Each claim pays Coins and Points (Statistics.AchievePoints: the Top Achievers board, the
-- trophy shelf later). Every number here is a starting point to tune.

local ICONS = table.freeze({
	Pack = "rbxassetid://121710387865895",
	Cards = "rbxassetid://76689272877099",
	Trophy = "rbxassetid://124125685185131",
	Target = "rbxassetid://105587865307194",
	Flame = "rbxassetid://86876215950585",
	Sparkle = "rbxassetid://112527408806852",
	Note = "rbxassetid://109348301121747",
	Calendar = "rbxassetid://101185651593864",
	Coin = "rbxassetid://107372315488102",
	Swap = "rbxassetid://81280498196831",
	LevelUp = "rbxassetid://71763689883075",
	Medal = "rbxassetid://79807840453160",
	Clover = "rbxassetid://103478817662546",
	Pen = "rbxassetid://111705662917097",
	Album = "rbxassetid://130666973215964",
	Person = "rbxassetid://74141783541730",
	OneOfOne = "rbxassetid://93088431408742",
	Group = "rbxassetid://86566999649008",
}) -- (assets/UI/Achievements: white shapes, ink outline, on a pastel tile)

-- the tile colours (the Photocard pastels)
local BLUE, LILAC, PINK, MINT, YELLOW, RED = "9ED8F5", "B9A6FF", "FF9EC4", "A7E9B8", "FFE07A", "FF5A4E"

-- a track's tiers: { Need, Coins, Points }
local function tiers(list: { { number } }): { { Need: number, Coins: number, Points: number } }
	local out = {}
	for _, t in list do
		table.insert(out, table.freeze({ Need = t[1], Coins = t[2], Points = t[3] }))
	end
	return table.freeze(out)
end

return table.freeze({
	ICONS = ICONS,

	-- the left column's categories, in order (Milestones)
	CATEGORIES = table.freeze({ "Packs", "Cards", "Duels", "Songs", "Binder", "Market" }),

	-- Text: "{n}" becomes the tier's Need; One: the text when Need is 1
	TRACKS = table.freeze({
		table.freeze({ Id = "PackOpener", Name = "Pack Opener", Category = "Packs", Icon = "Pack", Colour = BLUE, Stat = "Packs", Text = "Open {n} packs",
			Tiers = tiers({ { 10, 200, 5 }, { 50, 400, 10 }, { 250, 800, 20 }, { 1000, 1500, 35 }, { 5000, 3000, 50 } }) }),
		table.freeze({ Id = "LuckyFinds", Name = "Lucky Finds", Category = "Packs", Icon = "Clover", Colour = MINT, Stat = "Lucky", One = "Own a Lucky Draw card or rarer", Text = "Own {n} Lucky Draw cards or rarer",
			Tiers = tiers({ { 1, 300, 5 }, { 10, 600, 10 }, { 50, 1200, 20 }, { 150, 2500, 35 } }) }),
		table.freeze({ Id = "CrateDigger", Name = "Crate Digger", Category = "Cards", Icon = "Cards", Colour = LILAC, Stat = "Unique", Text = "Own {n} different cards",
			Tiers = tiers({ { 25, 200, 5 }, { 100, 500, 10 }, { 250, 1000, 20 }, { 500, 2000, 35 }, { 1000, 4000, 50 } }) }),
		table.freeze({ Id = "GoldStandard", Name = "Gold Standard", Category = "Cards", Icon = "Medal", Colour = YELLOW, Stat = "Gold", One = "Get a card to Gold", Text = "Get {n} cards to Gold",
			Tiers = tiers({ { 1, 200, 5 }, { 10, 500, 10 }, { 50, 1200, 20 }, { 150, 3000, 35 } }) }),
		table.freeze({ Id = "Superfan", Name = "Superfan", Category = "Cards", Icon = "Pen", Colour = PINK, Stat = "Fansign", One = "Own a Fansign card or rarer", Text = "Own {n} Fansign cards or rarer",
			Tiers = tiers({ { 1, 500, 10 }, { 5, 1000, 20 }, { 20, 2500, 35 }, { 50, 5000, 50 } }) }),
		table.freeze({ Id = "AlbumHunter", Name = "Album Hunter", Category = "Cards", Icon = "Album", Colour = BLUE, Stat = "Albums", One = "Finish an album", Text = "Finish {n} albums",
			Tiers = tiers({ { 1, 300, 5 }, { 5, 800, 10 }, { 15, 2000, 20 }, { 40, 5000, 35 } }) }),
		table.freeze({ Id = "Headliner", Name = "Headliner", Category = "Duels", Icon = "Trophy", Colour = PINK, Stat = "Wins", One = "Win a duel", Text = "Win {n} duels",
			Tiers = tiers({ { 1, 100, 5 }, { 10, 300, 10 }, { 50, 800, 20 }, { 250, 2000, 35 }, { 1000, 5000, 50 } }) }),
		table.freeze({ Id = "KnowYourStuff", Name = "Know Your Stuff", Category = "Duels", Icon = "Target", Colour = MINT, Stat = "Correct", Text = "Get {n} answers right",
			Tiers = tiers({ { 50, 200, 5 }, { 500, 500, 10 }, { 2500, 1500, 20 }, { 10000, 4000, 35 } }) }),
		table.freeze({ Id = "Flawless", Name = "Flawless", Category = "Duels", Icon = "Sparkle", Colour = LILAC, Stat = "Perfect", One = "Play a perfect game", Text = "Play {n} perfect games",
			Tiers = tiers({ { 1, 300, 10 }, { 10, 1000, 20 }, { 50, 3000, 35 } }) }),
		table.freeze({ Id = "OnFire", Name = "On Fire", Category = "Duels", Icon = "Flame", Colour = RED, Stat = "Streak", Text = "Win {n} duels in a row",
			Tiers = tiers({ { 3, 200, 5 }, { 5, 500, 10 }, { 10, 1500, 20 }, { 20, 4000, 35 } }) }),
		table.freeze({ Id = "SongScholar", Name = "Song Scholar", Category = "Songs", Icon = "Note", Colour = MINT, Stat = "Stars", Text = "Earn {n} song stars",
			Tiers = tiers({ { 25, 200, 5 }, { 100, 600, 10 }, { 500, 2000, 20 }, { 1500, 5000, 35 } }) }),
		table.freeze({ Id = "DailyDevotion", Name = "Daily Devotion", Category = "Songs", Icon = "Calendar", Colour = BLUE, Stat = "Daily", Text = "Solve {n} Daily Songs",
			Tiers = tiers({ { 7, 300, 5 }, { 30, 800, 10 }, { 100, 2000, 20 }, { 365, 5000, 35 } }) }),
		table.freeze({ Id = "MoneyMaker", Name = "Money Maker", Category = "Binder", Icon = "Coin", Colour = YELLOW, Stat = "Binder", Text = "Collect {n} binder coins",
			Tiers = tiers({ { 1000, 200, 5 }, { 10000, 500, 10 }, { 50000, 1000, 20 }, { 250000, 2500, 35 }, { 1000000, 5000, 50 } }) }),
		table.freeze({ Id = "RisingStar", Name = "Rising Star", Category = "Binder", Icon = "LevelUp", Colour = LILAC, Stat = "Level", Text = "Reach level {n}",
			Tiers = tiers({ { 5, 200, 5 }, { 10, 500, 10 }, { 25, 1000, 20 }, { 50, 2500, 35 }, { 100, 5000, 50 } }) }),
		table.freeze({ Id = "Dealmaker", Name = "Dealmaker", Category = "Market", Icon = "Swap", Colour = BLUE, Stat = "Sold", One = "Sell a card on the Market", Text = "Sell {n} cards on the Market",
			Tiers = tiers({ { 1, 200, 5 }, { 10, 600, 10 }, { 50, 1500, 20 }, { 200, 4000, 35 } }) }),
	}),

	-- the generated group achievements: { Coins, Points }
	GROUP = table.freeze({
		Album = table.freeze({ Coins = 0, Points = 10 }), -- (finishing it already pays its set bonus)
		Member = table.freeze({ Coins = 300, Points = 15 }), -- every rarity up to MEMBER_TOP
		Gold = table.freeze({ Coins = 800, Points = 20 }), -- every member with a card at Gold
		One = table.freeze({ Coins = 2000, Points = 50 }), -- a One of One from the group
	}),
	MEMBER_TOP = "polaroid", -- a member's set runs Standard → Signed Polaroid (One of One aside: there's one of each)

	ROMAN = table.freeze({ "I", "II", "III", "IV", "V", "VI", "VII", "VIII" }),
})
