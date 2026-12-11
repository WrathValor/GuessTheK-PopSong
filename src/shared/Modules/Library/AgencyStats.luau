--| AgencyStats
-- Agency mode's card stats and event score (Constants/AgencyConstants; design doc "Staff, roles and
-- card stats" and "Events"). Pure maths, the same on the server and the client, so the screens
-- show the numbers the server pays.
--   Stats(cardId, copies, bias, train)  a card's Vocal / Dance / Visual / Charm: its star power
--       (rarity × Gold/Rainbow × bias) split by the member's profile, plus the points it has
--       trained (Agency.Train, "v,d,vi,c"), which stop at its rarity's TRAIN_CAP
--   Profile(card)          how a member's total splits across the four stats: hand-written for the
--       8 first-pick groups (MemberProfiles), seeded from the member for everyone else (the same
--       member always gets the same one)
--   EventStat(event, s)    the stat an event cares about (Fan Meet: Charm and Visual averaged)
--   RosterFactor(event, list)  the squad's average event stat over the event's Ref, clamped
--   Score(factor, play)    factor × (ROSTER + PLAY × play), and the stars it earns (0 under
--                          MIN_PLAY, then 1–3; each star past the first needs its STAR_PLAY too)
--   Rewards(...)           Fans, XP, coins and training points for a finished event (past today's
--                          DAILY_PAID: no coins, Fans × FANS_LATE)
--   Squad(...)             the best cards for an event, one per person (greybox auto-pick)
--   Vision / VisionMult / FansMult   the CEO's bonuses; CoachBonus  the Dance Coach's
--   RoomTraining(at, now, coach)     Practice Room points banked since `at` (TRAIN_HOLD at most)
--   Progress(card, train)  share of the trained cap, and whether it's enough to debut
--   DecodeList / DecodeDiary / AddDiary   the saved roster strings

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants.AgencyConstants)
local Albums = require(script.Parent.Albums)
local MemberProfiles = require(script.Parent.MemberProfiles)

local AgencyStats = {}

export type Stats = { Vocal: number, Dance: number, Visual: number, Charm: number, Power: number, Cap: number, Trained: number }

-- a steady hash of a string (the same everywhere, unlike tostring of a table)
local function hash(s: string): number
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 2147483647
	end
	return h
end

-- the person a card shows (a Specials card is its member's: "mina2" is MINA)
local function personKey(card: Albums.Card): string
	return `{card.Album.Artist}|{card.Member.Base or card.Member.Key}`
end
AgencyStats.PersonKey = personKey

local profiles: { [string]: { [string]: number } } = {}

function AgencyStats.Profile(card: Albums.Card): { [string]: number }
	local key = personKey(card)
	local cached = profiles[key]
	if cached then
		return cached
	end
	local order = MemberProfiles.Order(key)
	if order then
		local weights = {}
		for i, name in order do
			weights[name] = Constants.PROFILE.Ranked[i]
		end
		profiles[key] = table.freeze(weights)
		return weights
	end
	local rng = Random.new(hash(key))
	local stats = Constants.STATS
	local top = rng:NextInteger(1, #stats)
	local weights, sum = {}, 0
	for i, name in stats do
		local w = if i == top then Constants.PROFILE.Top else (1 - Constants.PROFILE.Top) / (#stats - 1)
		w = math.max(0.05, w + rng:NextNumber(-1, 1) * Constants.PROFILE.Jitter)
		weights[name] = w
		sum += w
	end
	for name, w in weights do
		weights[name] = w / sum
	end
	profiles[key] = table.freeze(weights)
	return weights
end

-- "v,d,vi,c" → { Vocal, Dance, Visual, Charm } (trained points)
function AgencyStats.DecodeTrain(text: string?): { [string]: number }
	local out = {}
	local i = 0
	for part in string.gmatch(text or "", "[^,]+") do
		i += 1
		local name = Constants.STATS[i]
		if name then
			out[name] = math.max(0, math.floor(tonumber(part) or 0))
		end
	end
	for _, name in Constants.STATS do
		out[name] = out[name] or 0
	end
	return out
end

function AgencyStats.EncodeTrain(points: { [string]: number }): string
	local parts = {}
	for _, name in Constants.STATS do
		table.insert(parts, tostring(math.max(0, math.floor(points[name] or 0))))
	end
	return table.concat(parts, ",")
end

-- a card's star power: rarity × Gold/Rainbow × bias
function AgencyStats.Power(card: Albums.Card, copies: number, bias: string?): number
	local power = Constants.STAR_POWER[card.Rarity.Key] or 40
	power *= Constants.LEVEL_MULT[Albums.Level(math.max(1, copies)) or "Normal"] or 1
	if Albums.IsBias(card.Album, card.Member.Base or card.Member.Key, bias) then
		power *= Constants.BIAS_MULT
	end
	return power
end

function AgencyStats.Cap(card: Albums.Card): number
	return Constants.TRAIN_CAP[card.Rarity.Key] or 40
end

function AgencyStats.Stats(cardId: string, copies: number, bias: string?, train: string?): Stats?
	local card = Albums.Card(cardId)
	if not card then
		return nil
	end
	local power = AgencyStats.Power(card, copies, bias)
	local profile = AgencyStats.Profile(card)
	local trained = AgencyStats.DecodeTrain(train)
	local out: any = { Power = math.floor(power + 0.5), Cap = AgencyStats.Cap(card), Trained = 0 }
	for _, name in Constants.STATS do
		out[name] = math.floor(power * profile[name] + 0.5) + trained[name]
		out.Trained += trained[name]
	end
	return out
end

function AgencyStats.EventStat(event: any, stats: Stats): number
	if event.Stat then
		return (stats :: any)[event.Stat]
	end
	local sum = 0
	for _, name in event.Stats do
		sum += (stats :: any)[name]
	end
	return sum / #event.Stats
end

function AgencyStats.RosterFactor(event: any, squad: { Stats }): number
	if #squad == 0 then
		return Constants.ROSTER_MIN
	end
	local sum = 0
	for _, s in squad do
		sum += AgencyStats.EventStat(event, s)
	end
	return math.clamp(sum / #squad / event.Ref, Constants.ROSTER_MIN, Constants.ROSTER_MAX)
end

-- the event score (about 1.0 for a full roster played well) and its stars
function AgencyStats.Score(factor: number, play: number): (number, number)
	play = math.clamp(play, 0, 1)
	local score = factor * (Constants.ROSTER + Constants.PLAY * play)
	local stars = if play < Constants.MIN_PLAY then 0 else 1
	for i, at in Constants.STARS do
		if stars == i and score >= at and play >= Constants.STAR_PLAY[i] then
			stars = i + 1
		end
	end
	return score, stars
end

-- what a finished event pays. `paid`: still inside today's DAILY_PAID (coins only then; past it,
-- Fans drop to FANS_LATE)
function AgencyStats.Rewards(event: any, members: number, factor: number, play: number, paid: boolean): any
	local score, stars = AgencyStats.Score(factor, play)
	if stars == 0 then
		return { Score = score, Stars = 0, Fans = 0, XP = 0, Coins = 0, Train = 0 }
	end
	local size = members / Constants.SQUAD
	local coins = 0
	if paid then
		coins = math.floor(event.Coins[1] + (event.Coins[2] - event.Coins[1]) * math.clamp(play, 0, 1) + 0.5)
	end
	return {
		Score = score,
		Stars = stars,
		Fans = math.floor(event.Fans * size * score * (if paid then 1 else Constants.FANS_LATE) + 0.5),
		XP = math.floor(event.XP * (0.5 + 0.5 * math.clamp(play, 0, 1)) + 0.5),
		Coins = coins,
		Train = event.Train[stars],
	}
end

-- adds `points` of training to a card's "v,d,vi,c", split across the event's stats, stopping at
-- its cap. Returns the new text and the points that went in
function AgencyStats.AddTrain(card: Albums.Card, text: string?, event: any, points: number): (string, number)
	local trained = AgencyStats.DecodeTrain(text)
	local total = 0
	for _, name in Constants.STATS do
		total += trained[name]
	end
	local room = math.max(0, AgencyStats.Cap(card) - total)
	local add = math.min(points, room)
	local stats = if event.Stat then { event.Stat } else event.Stats
	for i = 1, add do
		local name = stats[(i - 1) % #stats + 1]
		trained[name] += 1
	end
	return AgencyStats.EncodeTrain(trained), add
end

-- [[ The agency: staff, room training, debut, diary ]]

-- 0 for a Standard's star power, 1 for a One of One's (staff bonuses scale between their ends)
function AgencyStats.StaffScale(power: number): number
	local low, high = Constants.POWER_RANGE[1], Constants.POWER_RANGE[2]
	return math.clamp((power - low) / (high - low), 0, 1)
end

-- the CEO's Vision: their best stat and the bonus events using it get (nil without a CEO)
function AgencyStats.Vision(ceo: Stats?): (string?, number)
	if not ceo then
		return nil, 0
	end
	local best, value = nil, -1
	for _, name in Constants.STATS do
		if (ceo :: any)[name] > value then
			best, value = name, (ceo :: any)[name]
		end
	end
	local bonus = Constants.VISION[1] + (Constants.VISION[2] - Constants.VISION[1]) * AgencyStats.StaffScale(ceo.Power)
	return best, bonus
end

-- × an event's roster factor from the CEO's Vision (only when the event uses that stat)
function AgencyStats.VisionMult(event: any, ceo: Stats?): number
	local stat, bonus = AgencyStats.Vision(ceo)
	if not stat then
		return 1
	end
	local uses = if event.Stat then event.Stat == stat else table.find(event.Stats, stat) ~= nil
	return if uses then 1 + bonus else 1
end

-- × an event's Fans from the CEO (1% per 10 star power)
function AgencyStats.FansMult(ceo: Stats?): number
	return 1 + (if ceo then ceo.Power * Constants.CEO_FANS else 0)
end

-- the Dance Coach's training speed bonus (0 without one)
function AgencyStats.CoachBonus(coach: Stats?): number
	if not coach then
		return 0
	end
	return Constants.COACH[1] + (Constants.COACH[2] - Constants.COACH[1]) * AgencyStats.StaffScale(coach.Power)
end

-- room training since `at`: the points each trainee and idol gets and the new `at`. At most
-- TRAIN_HOLD seconds bank up; a first tick (at = 0) only starts the clock
function AgencyStats.RoomTraining(at: number, now: number, coach: Stats?): (number, number)
	if at <= 0 or now <= at then
		return 0, now
	end
	local every = Constants.TRAIN_EVERY / (1 + AgencyStats.CoachBonus(coach))
	local elapsed = math.min(now - at, Constants.TRAIN_HOLD)
	local points = math.floor(elapsed / every)
	if now - at > Constants.TRAIN_HOLD then
		return points, now
	end
	return points, at + math.floor(points * every)
end

-- adds `points` to one stat of a card's "v,d,vi,c", stopping at its cap
function AgencyStats.AddStat(card: Albums.Card, text: string?, stat: string, points: number): (string, number)
	return AgencyStats.AddTrain(card, text, { Stat = stat }, points)
end

-- how far a card has trained, 0–1 of its cap, and whether that's enough to debut
function AgencyStats.Progress(card: Albums.Card, text: string?): (number, boolean)
	local trained = AgencyStats.DecodeTrain(text)
	local total = 0
	for _, name in Constants.STATS do
		total += trained[name]
	end
	local share = total / AgencyStats.Cap(card)
	return math.clamp(share, 0, 1), share >= Constants.DEBUT_SHARE
end

-- "id,id,…" ↔ a list
function AgencyStats.DecodeList(text: string?): { string }
	local out = {}
	for id in string.gmatch(text or "", "[^,]+") do
		table.insert(out, id)
	end
	return out
end

-- a diary: "day:Code:arg;…" ↔ { { Day, Code, Arg } }, oldest first
function AgencyStats.DecodeDiary(text: string?): { { Day: number, Code: string, Arg: string } }
	local out = {}
	for entry in string.gmatch(text or "", "[^;]+") do
		local day, code, arg = string.match(entry, "^(%d+):(%w+):?(.*)$")
		if day then
			table.insert(out, { Day = tonumber(day) :: number, Code = code :: string, Arg = arg or "" })
		end
	end
	return out
end

-- adds an entry to a diary (args lose ":" and ";"), keeping the last DIARY_MAX
function AgencyStats.AddDiary(text: string?, day: number, code: string, arg: string?): string
	local list = AgencyStats.DecodeDiary(text)
	table.insert(list, { Day = day, Code = code, Arg = string.gsub(arg or "", "[:;]", "") })
	while #list > Constants.DIARY_MAX do
		table.remove(list, 1)
	end
	local parts = {}
	for _, e in list do
		table.insert(parts, `{e.Day}:{e.Code}:{e.Arg}`)
	end
	local out = table.concat(parts, ";")
	while #out > 400 do
		table.remove(parts, 1)
		out = table.concat(parts, ";")
	end
	return out
end

-- the best `size` cards for an event, one per person: { { Id, Stats } } best first
function AgencyStats.Squad(event: any, cards: { [string]: number }, bias: string?, train: { [string]: string }?, size: number?): { any }
	local list = {}
	for id, copies in cards do
		if copies > 0 then
			local stats = AgencyStats.Stats(id, copies, bias, train and train[id])
			if stats then
				table.insert(list, { Id = id, Stats = stats, Value = AgencyStats.EventStat(event, stats) })
			end
		end
	end
	table.sort(list, function(a, b)
		if a.Value ~= b.Value then
			return a.Value > b.Value
		end
		return a.Id < b.Id
	end)
	local out, seen = {}, {}
	for _, entry in list do
		local card = Albums.Card(entry.Id) :: Albums.Card
		local person = personKey(card)
		if not seen[person] then
			seen[person] = true
			table.insert(out, entry)
			if #out >= (size or Constants.SQUAD) then
				break
			end
		end
	end
	return out
end

return AgencyStats
