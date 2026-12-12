--| CardUpConstants
-- Card upgrades (Modules/Library/CardUps, Engine/CardUpService; design boards "110 · Card
-- upgrades" to "110g · Upgrades · icons"). A card's first upgrade rolls it two different KINDS
-- (weighted by Odds); each levels 1 → MAX_LEVEL for card points + coins. A reroll rolls the
-- pair again (each slot keeps its level, never the same kind twice) for card points. Card points
-- come from melting spare copies (POINTS; a card's stars and last copy, and pinned cards, never
-- melt). Costs scale with the card's rarity (RARITY_FACTOR).
-- Rerolls are a random reward from something paid items lead to, so they follow the packs' rule:
-- the odds are on screen, and they're off for players whose "RollsAllowed" is false.

return table.freeze({
	-- the kinds, rarest last. Odds add up to 1. Key is saved, never rename one.
	--   Earn   +EARN_STEP coins an hour a level, on this card
	--   Stamina  your best pinned Stamina card lets the binder earn STAMINA_HOURS longer a level
	--   Luck   +LUCK_STEP luck a level in this card's group's packs, while it's pinned
	--   Buzz   XP when you collect: BUZZ_XP of the coins collected a level, while it's pinned
	KINDS = table.freeze({
		table.freeze({ Key = "buzz", Name = "Fan buzz", Odds = 0.40, Colour = "FF9EC4", Icon = "rbxassetid://130484360686802" }), -- assets/UI/Upgrades/UpBuzz.png
		table.freeze({ Key = "stamina", Name = "Stamina", Odds = 0.35, Colour = "9ED8F5", Icon = "rbxassetid://100024830971697" }), -- assets/UI/Upgrades/UpStamina.png
		table.freeze({ Key = "earn", Name = "Earn", Odds = 0.15, Colour = "FFE07A", Icon = "rbxassetid://110562706487145" }), -- assets/UI/Upgrades/UpEarn.png
		table.freeze({ Key = "luck", Name = "Lucky charm", Odds = 0.10, Colour = "A7E9B8", Icon = "rbxassetid://137883406622284" }), -- assets/UI/Upgrades/UpLuck.png
	}),
	RARE_PAIR = table.freeze({ earn = true, luck = true }), -- both of these: the RARE PAIR sticker
	POINTS_ICON = "rbxassetid://92786805692405", -- card points: two photocards and a sparkle (assets/ui/HUD/CardPoints.png)
	MAX_LEVEL = 5,
	EARN_STEP = 0.06,
	STAMINA_HOURS = 1,
	LUCK_STEP = 0.02,
	BUZZ_XP = 0.01,
	-- one level (the level it goes to: 1–5), × RARITY_FACTOR
	LEVEL_POINTS = table.freeze({ 20, 40, 80, 160, 300 }),
	LEVEL_COINS = table.freeze({ 250, 500, 1000, 2000, 4000 }),
	REROLL_POINTS = 100, -- × RARITY_FACTOR (a Lucky Draw: 150)
	RARITY_FACTOR = table.freeze({ standard = 0.5, selca = 0.75, store = 1, luckydraw = 1.5, fansign = 2, polaroid = 3, oneofone = 4 }),
	-- card points for melting one spare copy, by rarity (Fansign and up don't melt)
	POINTS = table.freeze({ standard = 1, selca = 2, store = 4, luckydraw = 10 }),
})
