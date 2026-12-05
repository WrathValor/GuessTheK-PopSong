--| CardUps
-- Card upgrades' rules (Constants/CardUpConstants; Engine/CardUpService does them, the Upgrades
-- page shows them). A card's upgrades are saved as one string, Inventory.CardUps[card id] =
-- "earn:3|stamina:1" (slot 1 | slot 2). Shared so the screen and the server agree.
--   CardUps.Parse(value) → { { Kind, Level }, { Kind, Level } } or nil (not rolled yet)
--   CardUps.Value(slots) → the saved string
--   CardUps.Kind(key) → the CardUpConstants.KINDS entry
--   CardUps.Roll(rng, slots?) → new slots: two different kinds, each keeping `slots`' levels
--   CardUps.Top(slots) → the highest level (the Upgrades page sorts by it), 0 for none
--   CardUps.LevelOf(slots, kind) → that kind's level on the card (0 if it hasn't got it)
--   CardUps.RarePair(slots) → both kinds in CardUpConstants.RARE_PAIR
--   CardUps.LevelCost(cardId, toLevel) → (points, coins)
--   CardUps.RerollCost(cardId) → points
--   CardUps.EarnMult(ups, cardId) → × on the card's coins an hour
--   CardUps.Stamina(ups, pins, slots) → extra binder hours (the best pinned Stamina card)
--   CardUps.GroupLuck(ups, pins, slots, artist) → + luck in that group's packs (pinned cards)
--   CardUps.Buzz(ups, pins, slots) → share of collected coins paid as XP (pinned cards)
--   CardUps.Meltable(cards, pins) → { [rarity] = { { Id, Free } } }: the free spares (stars and
--       last copies kept, pinned cards left out, Fansign and up don't melt)
--   CardUps.MeltPicks(cards, pins, counts) → (picks { [card id] = copies }, points, copies)
--       for `counts` { [rarity] = copies }, each capped at what's free

local Albums = require(script.Parent.Albums)
local TradeIns = require(script.Parent.TradeIns)
local Constants = require(script.Parent.Parent.Parent.Constants.CardUpConstants)

export type Slot = { Kind: string, Level: number }

local CardUps = {}

local byKey = {}
for _, k in Constants.KINDS do
	byKey[k.Key] = k
end

function CardUps.Kind(key: string): any
	return byKey[key]
end

function CardUps.Parse(value: any): { Slot }?
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local out = {}
	for kind, level in string.gmatch(value, "(%a+):(%d+)") do
		if byKey[kind] then
			table.insert(out, { Kind = kind, Level = math.clamp(tonumber(level) or 0, 0, Constants.MAX_LEVEL) })
		end
	end
	return if #out == 2 then out else nil
end

function CardUps.Value(slots: { Slot }): string
	return `{slots[1].Kind}:{slots[1].Level}|{slots[2].Kind}:{slots[2].Level}`
end

local function pick(rng: Random, without: string?): string
	local total = 0
	for _, k in Constants.KINDS do
		if k.Key ~= without then
			total += k.Odds
		end
	end
	local roll = rng:NextNumber() * total
	for _, k in Constants.KINDS do
		if k.Key ~= without then
			roll -= k.Odds
			if roll < 0 then
				return k.Key
			end
		end
	end
	return Constants.KINDS[1].Key
end

function CardUps.Roll(rng: Random, slots: { Slot }?): { Slot }
	local a = pick(rng)
	local b = pick(rng, a)
	return {
		{ Kind = a, Level = slots and slots[1].Level or 0 },
		{ Kind = b, Level = slots and slots[2].Level or 0 },
	}
end

function CardUps.Top(slots: { Slot }?): number
	if not slots then
		return 0
	end
	return math.max(slots[1].Level, slots[2].Level)
end

function CardUps.LevelOf(slots: { Slot }?, kind: string): number
	local n = 0
	for _, s in slots or {} do
		if s.Kind == kind then
			n = math.max(n, s.Level)
		end
	end
	return n
end

function CardUps.RarePair(slots: { Slot }?): boolean
	return slots ~= nil and slots[1].Kind ~= slots[2].Kind and Constants.RARE_PAIR[slots[1].Kind] == true and Constants.RARE_PAIR[slots[2].Kind] == true
end

local function factor(cardId: string): number
	local card = Albums.Card(cardId)
	return card and Constants.RARITY_FACTOR[card.Rarity.Key] or 1
end

function CardUps.LevelCost(cardId: string, toLevel: number): (number, number)
	local f = factor(cardId)
	local points = Constants.LEVEL_POINTS[toLevel] or 0
	local coins = Constants.LEVEL_COINS[toLevel] or 0
	return math.floor(points * f + 0.5), math.floor(coins * f / 10 + 0.5) * 10
end

function CardUps.RerollCost(cardId: string): number
	return math.floor(Constants.REROLL_POINTS * factor(cardId) + 0.5)
end

function CardUps.EarnMult(ups: { [string]: string }?, cardId: string): number
	if not ups then
		return 1
	end
	return 1 + Constants.EARN_STEP * CardUps.LevelOf(CardUps.Parse(ups[cardId]), "earn")
end

-- the pinned cards that count: the first `slots` pins
local function pinned(pins: string?, slots: number): { string }
	local out = {}
	for i, id in Albums.Pins(pins) do
		if i > slots then
			break
		end
		table.insert(out, id)
	end
	return out
end

function CardUps.Stamina(ups: { [string]: string }?, pins: string?, slots: number): number
	local best = 0
	for _, id in pinned(pins, slots) do
		best = math.max(best, CardUps.LevelOf(CardUps.Parse(ups and ups[id]), "stamina"))
	end
	return best * Constants.STAMINA_HOURS
end

function CardUps.GroupLuck(ups: { [string]: string }?, pins: string?, slots: number, artist: string?): number
	if not artist then
		return 0
	end
	local total = 0
	for _, id in pinned(pins, slots) do
		local card = Albums.Card(id)
		if card and card.Album.Artist == artist then
			total += CardUps.LevelOf(CardUps.Parse(ups and ups[id]), "luck") * Constants.LUCK_STEP
		end
	end
	return total
end

function CardUps.Buzz(ups: { [string]: string }?, pins: string?, slots: number): number
	local levels = 0
	for _, id in pinned(pins, slots) do
		levels += CardUps.LevelOf(CardUps.Parse(ups and ups[id]), "buzz")
	end
	return levels * Constants.BUZZ_XP
end

function CardUps.Meltable(cards: { [string]: number }, pins: string?): { [string]: { any } }
	local pinnedSet = {}
	for _, id in Albums.Pins(pins) do
		pinnedSet[id] = true
	end
	local out = {}
	for id, copies in cards do
		local free = copies - TradeIns.Floor(copies)
		if free > 0 and not pinnedSet[id] then
			local info = Albums.Card(id)
			if info and Constants.POINTS[info.Rarity.Key] and not info.Album.Exclusive and not info.Album.Event then
				local key = info.Rarity.Key
				out[key] = out[key] or {}
				table.insert(out[key], { Id = id, Free = free })
			end
		end
	end
	for _, list in out do
		table.sort(list, function(a, b)
			if a.Free ~= b.Free then
				return a.Free > b.Free
			end
			return a.Id < b.Id
		end)
	end
	return out
end

function CardUps.MeltPicks(cards: { [string]: number }, pins: string?, counts: any): ({ [string]: number }, number, number)
	local picks, points, copies = {}, 0, 0
	if type(counts) ~= "table" then
		return picks, 0, 0
	end
	local meltable = CardUps.Meltable(cards, pins)
	for rarity, want in counts do
		local each = Constants.POINTS[rarity]
		if type(want) == "number" and want >= 1 and each then
			local left = math.floor(want)
			for _, s in meltable[rarity] or {} do
				if left <= 0 then
					break
				end
				local take = math.min(s.Free, left)
				picks[s.Id] = take
				left -= take
				copies += take
				points += take * each
			end
		end
	end
	return picks, points, copies
end

return CardUps
