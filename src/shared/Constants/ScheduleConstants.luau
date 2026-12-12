--| ScheduleConstants
-- Idol schedules (Modules/Library/Schedules, Engine/ScheduleService; design board "122 · Idol
-- schedules"). Send a spare card out on a job: it's away for the job's time, then comes back
-- with the pay. Spares only (the copies past a card's stars, never pinned cards or last copies,
-- like trade-ins), and nothing is used up. A job pays its flat Pay plus PIN_SHARE of what your
-- pins earn over the job's time (Schedules.BasePay), so it grows with your binder: three slots
-- out at once come to about 15% of your pin rate, and pins stay the main income. (7 Dec 2026,
-- economy audit: Pay was 120 / 220 / 400 / 900 / 1,400 / 1,100 / 2,600 flat, ~4,600 coins for
-- one overnight check-in, 10–30× a new player's pins. Cut ~6× and tied to the pin rate.)
--   SLOTS / VIP_SLOTS   how many cards can be out at once (VIP Pass: +2)
--   PIN_SHARE           share of your pins' coins an hour (before the 2× pass) added to a job's
--                       Pay for each hour it takes
--   WINDOW              seconds a job board lasts; the same board for everyone in a window
--   BOARD               jobs on the board at once
--   JOBS                the job kinds. Key is saved, never rename one.
--     Minutes, Pay (coins before multipliers), Needs:
--       "Any"      any spare
--       "Rarity"   a spare of MinRarity or rarer (rarity key)
--       "Bias"     a spare from your bias's group (no bias: any group)
--       "Pair"     two spares from one group
--     Points / Tickets / XP  the extras it always pays
--     Weight  how often it's picked for a board; Always = on every board
--   RARITY_PAY          the pay multiplier by the card's rarity (a pair: the better card's)
--   BIAS_BONUS          extra pay for a card from your bias's group

-- job icons: the street's landmark badge art (assets/ui/Map/Badge_<name>.png)
local NOTE = "rbxassetid://105310844319339"
local STAR = "rbxassetid://109501086776943"
local CARDS = "rbxassetid://76968882408316"
local MIC = "rbxassetid://105432130621568"
local CAMERA = "rbxassetid://72343706497284"

return table.freeze({
	SLOTS = 3,
	VIP_SLOTS = 2,
	WINDOW = 4 * 3600,
	BOARD = 5,
	BIAS_BONUS = 0.25,
	PIN_SHARE = 0.05,
	RARITY_PAY = table.freeze({ standard = 1, selca = 1.1, store = 1.2, luckydraw = 1.5, fansign = 2, polaroid = 2.5, oneofone = 3 }),
	JOBS = table.freeze({
		table.freeze({ Key = "radio", Name = "Radio guest spot", Minutes = 15, Pay = 20, Points = 1, Needs = "Any", Colour = "9ED8F5", Icon = NOTE, Always = true }),
		table.freeze({ Key = "vlive", Name = "Live stream", Minutes = 30, Pay = 35, Points = 1, Needs = "Any", Colour = "9ED8F5", Icon = STAR, Weight = 2 }),
		table.freeze({ Key = "fansign", Name = "Fansign event", Minutes = 60, Pay = 60, Points = 3, Needs = "Rarity", MinRarity = "selca", Colour = "FF9EC4", Icon = CARDS, Weight = 3 }),
		table.freeze({ Key = "musicshow", Name = "Music show stage", Minutes = 120, Pay = 120, XP = 40, Needs = "Rarity", MinRarity = "luckydraw", Colour = "FFE07A", Icon = MIC, Weight = 2 }),
		table.freeze({ Key = "variety", Name = "Variety show taping", Minutes = 240, Pay = 180, Points = 5, Needs = "Bias", Colour = "B9A6FF", Icon = STAR, Weight = 2 }),
		table.freeze({ Key = "cf", Name = "Brand commercial", Minutes = 180, Pay = 150, Tickets = 1, Needs = "Rarity", MinRarity = "store", Colour = "A7E9B8", Icon = CAMERA, Weight = 2 }),
		table.freeze({ Key = "magazine", Name = "Magazine shoot", Minutes = 480, Pay = 300, Tickets = 1, Needs = "Pair", Colour = "A7E9B8", Icon = CAMERA, Overnight = true, Always = true }),
	}),
	-- what each Needs says on the board
	NEEDS_TEXT = table.freeze({ Any = "any spare card", Bias = "a card from your bias's group", Pair = "2 cards from one group" }),
})
