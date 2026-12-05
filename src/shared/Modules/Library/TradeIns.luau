--| TradeIns
-- The trade-in counter's rules (AlbumConstants.TRADE_INS; design boards "107 · Trade-in counter
-- v2", "107b"). Spare copies of one rarity from one group go in, one random card of the next
-- rarity from that group comes out (Engine/AlbumService, Kind = "Trade", which plays it like a
-- one-card pack). Shared so the screen and the server agree on what can be traded.
--   TradeIns.Rule(fromKey) → the TRADE_INS entry, or nil (Fansign and up don't trade)
--   TradeIns.Tradeable(cardId) → the card's info, or nil (Exclusive and event cards can't be)
--   TradeIns.Floor(copies) → the copies that keep a card's stars: 5 Rainbow, 3 Gold, else 1
--   TradeIns.Spares(cards, pins, artist, fromKey) → { { Id, Copies, Free, Max } }: Free keeps
--       the card's stars, Max only keeps its last copy (pinned cards aren't listed)
--   TradeIns.AutoFill(spares, need) → { [card id] = copies }, count: the free copies, cards with
--       the most first (AUTO-FILL, the TRADE_PASS game pass)
--   TradeIns.Ready(cards, pins) → { [artist] = { [fromKey] = trades AUTO-FILL could make } }, total
--   TradeIns.NewChance(cards, artist, toKey, bias) → (chance the card is one you don't have,
--       cards at that rarity you're missing, cards at that rarity)
--   TradeIns.Check(cards, pins, artist, fromKey, picks) → (ok, why?)

local Albums = require(script.Parent.Albums)
local AlbumConstants = require(script.Parent.Parent.Parent.Constants.AlbumConstants)

local TradeIns = {}

function TradeIns.Rule(fromKey: any)
	for _, rule in AlbumConstants.TRADE_INS do
		if rule.From == fromKey then
			return rule
		end
	end
	return nil
end

function TradeIns.Tradeable(cardId: string): any
	local info = Albums.Card(cardId)
	if not info or info.Album.Exclusive or info.Album.Event or not TradeIns.Rule(info.Rarity.Key) then
		return nil
	end
	return info
end

function TradeIns.Floor(copies: number): number
	if copies >= AlbumConstants.RAINBOW_COPIES then
		return AlbumConstants.RAINBOW_COPIES
	elseif copies >= AlbumConstants.GOLD_COPIES then
		return AlbumConstants.GOLD_COPIES
	end
	return 1
end

local function pinSet(pins: string?): { [string]: boolean }
	local out = {}
	for _, id in Albums.Pins(pins) do
		out[id] = true
	end
	return out
end

function TradeIns.Spares(cards: { [string]: number }, pins: string?, artist: string, fromKey: string): { any }
	local pinned = pinSet(pins)
	local out = {}
	for id, copies in cards do
		if copies > 1 and not pinned[id] then
			local info = TradeIns.Tradeable(id)
			if info and info.Album.Artist == artist and info.Rarity.Key == fromKey then
				table.insert(out, { Id = id, Copies = copies, Free = copies - TradeIns.Floor(copies), Max = copies - 1, Member = info.Member.Name, Album = info.Album.Name })
			end
		end
	end
	-- free copies first, then the most copies, then by name (a steady order on screen)
	table.sort(out, function(a, b)
		if (a.Free > 0) ~= (b.Free > 0) then
			return a.Free > 0
		elseif a.Copies ~= b.Copies then
			return a.Copies > b.Copies
		elseif a.Member ~= b.Member then
			return a.Member < b.Member
		end
		return a.Id < b.Id
	end)
	return out
end

function TradeIns.AutoFill(spares: { any }, need: number): ({ [string]: number }, number)
	local list = table.clone(spares)
	table.sort(list, function(a, b)
		if a.Free ~= b.Free then
			return a.Free > b.Free
		end
		return a.Id < b.Id
	end)
	local picks, count = {}, 0
	for _, s in list do
		if count >= need then
			break
		end
		local take = math.min(s.Free, need - count)
		if take > 0 then
			picks[s.Id] = take
			count += take
		end
	end
	return picks, count
end

function TradeIns.Ready(cards: { [string]: number }, pins: string?): ({ [string]: { [string]: number } }, number)
	local pinned = pinSet(pins)
	local free: { [string]: { [string]: number } } = {}
	for id, copies in cards do
		local spare = copies - TradeIns.Floor(copies)
		if spare > 0 and not pinned[id] then
			local info = TradeIns.Tradeable(id)
			if info then
				local artist = info.Album.Artist
				free[artist] = free[artist] or {}
				free[artist][info.Rarity.Key] = (free[artist][info.Rarity.Key] or 0) + spare
			end
		end
	end
	local out, total = {}, 0
	for artist, byRarity in free do
		if Albums.Pullable(artist) then
			for key, n in byRarity do
				local rule = TradeIns.Rule(key)
				local trades = if rule then n // rule.Need else 0
				if trades > 0 then
					out[artist] = out[artist] or {}
					out[artist][key] = trades
					total += trades
				end
			end
		end
	end
	return out, total
end

function TradeIns.NewChance(cards: { [string]: number }, artist: string, toKey: string, bias: string?): (number, number, number)
	local chance, missing, total = 0, 0, 0
	for id, p in Albums.GroupAtOdds(artist, bias, toKey) do
		total += 1
		if (cards[id] or 0) == 0 then
			missing += 1
			chance += p
		end
	end
	return chance, missing, total
end

function TradeIns.Check(cards: { [string]: number }, pins: string?, artist: any, fromKey: any, picks: any): (boolean, string?)
	local rule = TradeIns.Rule(fromKey)
	if not rule then
		return false, "Those cards can't be traded in"
	elseif type(artist) ~= "string" or not Albums.Pullable(artist) then
		return false, "That group can't be traded in yet"
	elseif type(picks) ~= "table" then
		return false, "Pick the cards to trade"
	end
	local pinned = pinSet(pins)
	local count = 0
	for id, n in picks do
		if type(id) ~= "string" or type(n) ~= "number" or n ~= math.floor(n) or n < 1 then
			return false, "Pick the cards to trade"
		end
		local info = TradeIns.Tradeable(id)
		if not info or info.Album.Artist ~= artist or info.Rarity.Key ~= fromKey then
			return false, "Those cards can't be traded in"
		elseif pinned[id] then
			return false, "Unpin a card to trade it"
		elseif (cards[id] or 0) - n < 1 then
			return false, "Your last copy of a card stays"
		end
		count += n
	end
	if count ~= rule.Need then
		return false, `Pick {rule.Need} cards`
	end
	return true, nil
end

return TradeIns
