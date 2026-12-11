--| LiveEvents
-- In-game events (design boards "79a–d · Events"): limited-time missions that pay an event
-- currency, and a shop to spend it in. Engine/EventService runs them, EventsController is the
-- screen. Not the HUD's Roblox-event button (Constants/EventConstants), though the Winter
-- Special runs alongside the "First Snow in Seoul" Roblox event and that button opens it.
--
-- An event (EVENTS, oldest first) is live from Starts until Ends (os.time, UTC). One at a time.
--   Currency       its currency's name and look (saved as Events.Currency: Currencies.EventCurrency)
--   Leftover       coins paid for each unspent unit once the event is over (Engine/EventService)
--   Icon           its picture: the Events list and its set's binder page
--   Set            its card set's name: the albums with Event = this Id (Modules/Library/Albums
--                  "Event sets": the acts, Songs/init.luau), only in its pack, kept forever after
--   Pack           its pack: PACK_SIZE cards, the last one always from the Set at CardMin or rarer
--                  (Engine/AlbumService Kind = "Event"); bought in its shop, saved as Events.Packs
--                  (Currencies.EventPacks). Unopened ones turn into gen packs when the event is over.
--   Binder         { [rarity key] = currency an hour }: a pinned card from the Set also earns the
--                  event's currency at this rate, on top of its coins (Engine/BinderService),
--                  only while the event is live. Plain rates: no level / bias / pass boosts, but
--                  the same offline share and storage cap as the coins.
--   Winter         the guessing side (songs with Winter = true in their group module; Songs.Winter):
--                    Round    { Snowflakes, MinSongs }: in each 1v1 / ghost duel, one round (not
--                             the first or the final ENCORE) plays a winter song for double
--                             points; the first right answer also gets Snowflakes. Needs MinSongs
--                             winter songs, else no winter round (Engine/DuelService/Duels)
--                    Theme    the Winter Songs practice / Party theme opens while it's live
--                             (Modules/Library/Themes "Winter", needs Themes.MIN_SONGS of them)
--   Advent         { Year, Month, Days, Reward, Bonus = { [day] = n }, Final = { Currency?, Packs? },
--                  Songs = { [day] = song id } }: from day 1 to Days of that month (UTC) the Daily
--                  Song is that day's advent song (a day with no song listed, or not in the
--                  library, picks from the winter songs). Solving it opens the day's door
--                  (Events.Advent) for Reward Snowflakes, Bonus on its days and Final on the last
--                  (Engine/DailySongService)
--   Daily          missions that start again every UTC day
--   Missions       missions that last the whole event
--     Id (saved: never rename one), Text, Stat (EventService.Record's names: Wins, Duels,
--     Correct, Perfect, Packs, Lucky, NewCards, Collects, Pins, SetCards), Goal, Reward
--     ({ Currency = n, Packs = n, Title? = a profile title }), Go (the screen its button
--     opens), Hint (a line under it). All = true: the goal is every person in the Set (with
--     card art), the progress how many of them you own a card of, read from your cards
--     (LiveEvents.Progress; its Stat is only a label)
--   Shop           { Id (saved), Kind, Name, Hint, Price (in the currency), Limit? (for the whole
--                  event), DailyLimit?, Exclusive? (gone when the event ends), Art (its picture),
--                  Colour (the picture's box) } with, by Kind:
--                    Pack     → +1 of the event's Pack
--                    Set      → Set (a ShopCatalog.Sets id with Event = this event: its stage + mic)
--                    Title    → Title (a profile title)
--                    Premium  → Pack (an AlbumConstants.PREMIUM_PACKS key, to open from the Packs page)
--                    Luck     → Minutes of the Luck potion
--                    Coins    → Amount
-- Studio: STUDIO_LIVE makes STUDIO_EVENT live in playtests whatever the date, to test it.

local RunService = game:GetService("RunService")

local LiveEvents = {}

LiveEvents.STUDIO_LIVE = true
LiveEvents.STUDIO_EVENT = "winter26"

LiveEvents.EVENTS = table.freeze({
	table.freeze({
		Id = "winter26",
		Name = "Christmas '26",
		Blurb = "Do missions for Snowflakes, spend them on Winter packs: Christmas '26 cards are only in those.",
		Starts = 1796083200, -- 2026-12-01 00:00 UTC (with the "First Snow in Seoul" Roblox event)
		Ends = 1799280000, -- 2027-01-07 00:00 UTC
		Currency = table.freeze({ Name = "Snowflake", Plural = "Snowflakes", Short = "snow", Colour = "9ED8F5", Icon = "rbxassetid://76169455721527" }),
		-- the screen's look: the banner's gradient, the list thumbnail
		Theme = table.freeze({ Banner = { "CFEFFF", "EAF7FF", "FFE4EF" }, Thumb = "CFEFFF" }),
		Leftover = 5,
		Set = "Christmas '26",
		Icon = "rbxassetid://80478991714480", -- a pastel tree with a '26 tag (assets/ui/Events/Christmas26Tree.png, board 79g D; the Santa-hat card, C, is rbxassetid://122499860150238)
		Pack = table.freeze({ Name = "Winter pack", Short = "WINTER", Icon = "rbxassetid://108740710970654", Art = "rbxassetid://90905361054650", CardMin = "standard" }), -- (any rarity: the set has Standard cards too)
		-- Snowflakes an hour per pinned Christmas '26 card (kept low: a Winter pack is 150)
		Binder = table.freeze({ standard = 3, selca = 4, store = 5, luckydraw = 7, fansign = 10, polaroid = 14, oneofone = 20 }),
		Winter = table.freeze({ Round = table.freeze({ Snowflakes = 30, MinSongs = 4 }), Theme = true }),
		Advent = table.freeze({
			Year = 2026, Month = 12, Days = 25,
			Reward = 30,
			Bonus = table.freeze({ [7] = 60, [14] = 60, [21] = 60 }),
			Final = table.freeze({ Currency = 150, Packs = 3 }),
			-- day → "Song Name - Artist" (a Songs id); filled in once the winter songs are in
			-- one song a day: all 25 winter songs, none twice
			Songs = table.freeze({
				"Snowy - ITZY", -- 1
				"Jingle Bell Rock - aespa", -- 2
				"Winter Bear - V", -- 3
				"Snowy Wish - Girls' Generation", -- 4
				"Funky Glitter Christmas - NMIXX", -- 5
				"Miracle - GOT7", -- 6
				"The First Snow - EXO", -- 7
				"Wish Tree - Red Velvet", -- 8
				"Merry-Chri - BoA", -- 9
				"Snow Flower - V", -- 10
				"Winter Sleep - IU", -- 11
				"Sweet Dreams - TXT", -- 12
				"Unfair - EXO", -- 13
				"Christmas EveL - Stray Kids", -- 14
				"Dear Santa - Girls' Generation", -- 15
				"Winter Ahead - V", -- 16
				"Ditto - NewJeans", -- 17
				"Universe - EXO", -- 18
				"Christmas Tree - V", -- 19
				"This Christmas - TAEYEON", -- 20
				"Beautiful Christmas - Red Velvet", -- 21
				"Merry & Happy - TWICE", -- 22
				"Lonely Christmas - Super Junior", -- 23
				"Christmas Day - EXO", -- 24
				"Miracles in December - EXO", -- 25
			}),
		}),
		Daily = table.freeze({
			table.freeze({ Id = "wins", Text = "Win 3 duels", Stat = "Wins", Goal = 3, Reward = { Currency = 40 }, Go = "Play" }),
			table.freeze({ Id = "packs", Text = "Open 5 packs", Stat = "Packs", Goal = 5, Reward = { Currency = 30 }, Go = "Packs" }),
			table.freeze({ Id = "correct", Text = "Guess 15 songs right", Stat = "Correct", Goal = 15, Reward = { Currency = 30 }, Go = "Play", Hint = "In any mode, solo too" }),
			table.freeze({ Id = "duels", Text = "Play 5 duels", Stat = "Duels", Goal = 5, Reward = { Currency = 30 }, Go = "Play", Hint = "Win or lose" }),
			table.freeze({ Id = "xmascards", Text = "Pull 2 Christmas '26 cards", Stat = "SetCards", Goal = 2, Reward = { Currency = 30 }, Go = "Shop", Hint = "From Winter packs" }),
			table.freeze({ Id = "collect", Text = "Collect your binder 2 times", Stat = "Collects", Goal = 2, Reward = { Currency = 20 }, Go = "Binder" }),
			table.freeze({ Id = "advent", Text = "Guess today's advent song", Stat = "AdventDoors", Goal = 1, Reward = { Currency = 30 }, Go = "DailySong", Hint = "The Daily Song booth's door for today" }),
			table.freeze({ Id = "winter5", Text = "Guess 5 winter songs right", Stat = "WinterCorrect", Goal = 5, Reward = { Currency = 30 }, Go = "Play", Hint = "Winter rounds, the Winter Songs theme or the advent song" }),
		}),
		Missions = table.freeze({
			table.freeze({ Id = "first", Text = "Open your first Winter pack", Stat = "SetCards", Goal = 1, Reward = { Currency = 100 }, Go = "Shop" }),
			table.freeze({ Id = "winter10", Text = "Pull 10 Christmas '26 cards", Stat = "SetCards", Goal = 10, Reward = { Packs = 2 }, Go = "Shop" }),
			table.freeze({ Id = "wins25", Text = "Win 25 duels", Stat = "Wins", Goal = 25, Reward = { Currency = 200 }, Go = "Play" }),
			table.freeze({ Id = "duels60", Text = "Play 60 duels", Stat = "Duels", Goal = 60, Reward = { Currency = 250 }, Go = "Play" }),
			table.freeze({ Id = "lucky5", Text = "Pull 5 Lucky Draw or rarer cards", Stat = "Lucky", Goal = 5, Reward = { Currency = 200 }, Go = "Packs", Hint = "Luck potions help" }),
			table.freeze({ Id = "collect20", Text = "Collect your binder coins 20 times", Stat = "Collects", Goal = 20, Reward = { Currency = 150 }, Go = "Binder" }),
			table.freeze({ Id = "winter30", Text = "Pull 30 Christmas '26 cards", Stat = "SetCards", Goal = 30, Reward = { Currency = 400 }, Go = "Shop" }),
			table.freeze({ Id = "wrounds10", Text = "Win 10 winter rounds", Stat = "WinterRounds", Goal = 10, Reward = { Currency = 200 }, Go = "Play", Hint = "Be first to the right answer in a duel's winter round" }),
			table.freeze({ Id = "advent20", Text = "Open 20 advent doors", Stat = "AdventDoors", Goal = 20, Reward = { Packs = 2 }, Go = "DailySong", Hint = "Any 20 of the 25 days" }),
			table.freeze({ Id = "wintertop", Text = "Name a winter song on the first clip", Stat = "WinterTop", Goal = 1, Reward = { Currency = 100 }, Go = "Play", Hint = "The 10-point tier, in a winter round or the Winter Songs theme" }),
			-- the whole set: the First Snow title (its own look: Modules/UI/TitleChip), board 79h
			table.freeze({ Id = "allset", Text = "Collect every Christmas '26 photocard", Stat = "SetPeople", Goal = 0, All = true, Reward = { Currency = 1000, Packs = 3, Title = "First Snow" }, Go = "Shop", Hint = "One of each person · First Snow title, 1,000 Snowflakes, 3 Winter packs" }),
		}),
		Shop = table.freeze({
			table.freeze({ Id = "WinterPack", Kind = "Pack", Name = "Winter pack", Hint = "5 cards · 1 Christmas '26 card", Price = 150, Art = "rbxassetid://108740710970654", Colour = "E6F6FF" }),
			table.freeze({ Id = "FirstSnowSet", Kind = "Set", Set = "FirstSnow", Name = "First Snow set", Hint = "Stage + mic", Price = 1200, Limit = 1, Exclusive = true, Art = "rbxassetid://98755974723933", Colour = "DFF3FF" }),
			table.freeze({ Id = "SnowBias", Kind = "Title", Title = "Snow Bias", Name = "Snow Bias", Hint = "Profile title", Price = 400, Limit = 1, Exclusive = true, Colour = "FFF6D6" }),
			table.freeze({ Id = "Photobook", Kind = "Premium", Pack = "photobook", Name = "Photobook pack", Hint = "Premium pack", Price = 500, Limit = 3, Art = "rbxassetid://76102402433080", Colour = "FFF6D6" }),
			table.freeze({ Id = "Luck30", Kind = "Luck", Minutes = 30, Name = "30 min Luck", Hint = "+50% Luck potion", Price = 250, Limit = 5, Art = "rbxassetid://136253068957955", Colour = "E8FBEE" }),
			-- (no Coins item: 2,500 coins for 100 Snowflakes made Robux Snowflakes a much cheaper way to
			-- buy coins than the coin packs; removed 1 Dec 2026)
		}),
	}),
})

function LiveEvents.Get(id: string?)
	for _, event in LiveEvents.EVENTS do
		if event.Id == id then
			return event
		end
	end
	return nil
end

-- the event live at `now` (default os.time()), or nil. In Studio playtests STUDIO_LIVE makes
-- STUDIO_EVENT live whatever the date.
function LiveEvents.Current(now: number?)
	if LiveEvents.STUDIO_LIVE and RunService:IsStudio() then
		return LiveEvents.Get(LiveEvents.STUDIO_EVENT)
	end
	local t = now or os.time()
	for _, event in LiveEvents.EVENTS do
		if t >= event.Starts and t < event.Ends then
			return event
		end
	end
	return nil
end

-- the next event that hasn't started yet, or nil
function LiveEvents.Next(now: number?)
	local t = now or os.time()
	for _, event in LiveEvents.EVENTS do
		if event.Starts > t then
			return event
		end
	end
	return nil
end

function LiveEvents.Mission(event, id: string)
	for _, list in { event.Daily, event.Missions } do
		for _, m in list do
			if m.Id == id then
				return m, list == event.Daily
			end
		end
	end
	return nil, false
end

function LiveEvents.Item(event, id: string)
	for _, item in event.Shop do
		if item.Id == id then
			return item
		end
	end
	return nil
end

-- every stat any event counts (the saved counters' keys)
LiveEvents.STATS = table.freeze({ "Wins", "Duels", "Correct", "Perfect", "Packs", "Lucky", "NewCards", "Collects", "Pins", "SetCards", "WinterCorrect", "WinterRounds", "WinterTop", "AdventDoors" })

-- the advent day (1..Days) at `now` while `event` (default: the live one) runs its advent, or nil
function LiveEvents.AdventDay(event: any?, now: number?): number?
	event = event or LiveEvents.Current(now)
	local advent = event and event.Advent
	if not advent then
		return nil
	end
	local t = now or os.time()
	if LiveEvents.Current(t) ~= event then
		return nil
	end
	local d = os.date("!*t", t)
	if d.year == advent.Year and d.month == advent.Month and d.day >= 1 and d.day <= advent.Days then
		return d.day
	end
	-- (Studio playtests with STUDIO_LIVE outside December: day 1..Days from the day of the month)
	if LiveEvents.STUDIO_LIVE and RunService:IsStudio() then
		return math.clamp(d.day, 1, advent.Days)
	end
	return nil
end

-- what opening advent door `day` pays: { Currency, Packs? }
function LiveEvents.AdventReward(event, day: number)
	local advent = event.Advent
	local reward = { Currency = (advent.Bonus and advent.Bonus[day]) or advent.Reward or 0, Packs = 0 }
	if day == advent.Days and advent.Final then
		reward.Currency += advent.Final.Currency or 0
		reward.Packs = advent.Final.Packs or 0
	end
	return reward
end

-- a mission's progress and goal. An All mission counts the set's people you own a card of
-- (cards: your Inventory.Cards); the rest read their counter (counts: Events.Daily / Total).
function LiveEvents.Progress(event, mission, counts: { [string]: number }, cards: { [string]: number }?): (number, number)
	if mission.All then
		local Albums = require(game:GetService("ReplicatedStorage").Modules.Library.Albums)
		local have, total = Albums.EventPeople(event.Id, cards)
		return have, math.max(total, 1)
	end
	return counts[mission.Stat] or 0, mission.Goal
end

-- the UTC day number (missions' daily reset)
function LiveEvents.Day(now: number?): number
	return math.floor((now or os.time()) / 86400)
end

return table.freeze(LiveEvents)
