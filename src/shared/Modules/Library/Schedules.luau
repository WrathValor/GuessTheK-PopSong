--| Schedules
-- Idol schedules' rules (Constants/ScheduleConstants; design board "122 · Idol schedules").
-- Shared so the screen and the server agree on the board, what can go and what it pays.
--   Schedules.Window(now?) → the current board's window number (os.time() // WINDOW)
--   Schedules.EndsAt(window) → when that board is replaced (os.time)
--   Schedules.Board(window) → the jobs on that board (the same for everyone): Always jobs first,
--       then picks by Weight, never twice
--   Schedules.Job(key) → a job, or nil
--   Schedules.SlotCount(vip) → how many cards can be out at once
--   Schedules.Spares(cards, pins) → { [card id] = free copies } (a card's stars and last copy,
--       and pinned cards, never go)
--   Schedules.Fits(job, picks, biasArtist) → ok, why?   picks = { card id } (1, or 2 for Pair)
--   Schedules.BasePay(job, pinRate?) → the job's Pay + PIN_SHARE of pinRate (pins' coins an
--       hour, Schedules.PinRate) for each hour it takes
--   Schedules.PinRate(cards, bias, pins, lv) → pins' coins an hour for that: Albums.Rate with no
--       pass boost (bias = Inventory.Bias, lv = Upgrades.Levels)
--   Schedules.Pay(job, picks, biasArtist, pinRate?) → { Coins, Base, Rarity, Bias, Points, Tickets, XP }
--   Schedules.Encode(entry) / Schedules.Decode(text) → a slot as saved:
--       "<job>|<ends>|<coins>|<points>|<tickets>|<xp>|<card>,<card>" (Inventory.Schedules[slot])

local Albums = require(script.Parent.Albums)
local TradeIns = require(script.Parent.TradeIns)
local Constants = require(script.Parent.Parent.Parent.Constants.ScheduleConstants)

local Schedules = {}

local byKey = {}
for _, job in Constants.JOBS do
	byKey[job.Key] = job
end

function Schedules.Window(now: number?): number
	return (now or os.time()) // Constants.WINDOW
end

function Schedules.EndsAt(window: number): number
	return (window + 1) * Constants.WINDOW
end

function Schedules.Job(key: any): any
	return if type(key) == "string" then byKey[key] else nil
end

function Schedules.Board(window: number): { any }
	local out, taken = {}, {}
	for _, job in Constants.JOBS do
		if job.Always then
			table.insert(out, job)
			taken[job.Key] = true
		end
	end
	local rng = Random.new(window * 7919 + 17)
	while #out < Constants.BOARD do
		local total = 0
		for _, job in Constants.JOBS do
			if not taken[job.Key] then
				total += job.Weight or 1
			end
		end
		if total <= 0 then
			break
		end
		local roll = rng:NextNumber() * total
		for _, job in Constants.JOBS do
			if not taken[job.Key] then
				roll -= job.Weight or 1
				if roll <= 0 then
					table.insert(out, job)
					taken[job.Key] = true
					break
				end
			end
		end
	end
	-- shortest first; the overnight job last
	table.sort(out, function(a, b)
		return a.Minutes < b.Minutes
	end)
	return out
end

function Schedules.SlotCount(vip: boolean?): number
	return Constants.SLOTS + (if vip then Constants.VIP_SLOTS else 0)
end

function Schedules.Spares(cards: { [string]: number }, pins: string?): { [string]: number }
	local pinned = {}
	for _, id in Albums.Pins(pins) do
		pinned[id] = true
	end
	local out = {}
	for id, copies in cards do
		if copies > 1 and not pinned[id] and Albums.Card(id) then
			local free = copies - TradeIns.Floor(copies)
			if free > 0 then
				out[id] = free
			end
		end
	end
	return out
end

local function rank(id: string): number
	local info = Albums.Card(id)
	return if info then Albums.RarityRank(info.Rarity.Key) else 0
end

function Schedules.Fits(job: any, picks: { string }, biasArtist: string?): (boolean, string?)
	local need = if job.Needs == "Pair" then 2 else 1
	if #picks ~= need then
		return false, if need == 2 then "Pick 2 cards from one group" else "Pick a card"
	end
	local first = Albums.Card(picks[1])
	if not first then
		return false, "Pick a card"
	end
	for _, id in picks do
		local info = Albums.Card(id)
		if not info then
			return false, "Pick a card"
		end
		if job.Needs == "Rarity" and rank(id) < Albums.RarityRank(job.MinRarity) then
			local r = Albums.Rarity(job.MinRarity)
			return false, `Needs {r and r.Name or job.MinRarity} or rarer`
		elseif job.Needs == "Bias" and biasArtist and info.Album.Artist ~= biasArtist then
			return false, `Needs a {biasArtist} card`
		elseif job.Needs == "Pair" and info.Album.Artist ~= first.Album.Artist then
			return false, "Both cards need to be from one group"
		end
	end
	return true
end

function Schedules.PinRate(cards: { [string]: number }?, bias: string?, pins: string?, lv: any?): number
	return Albums.Rate(cards or {}, bias, pins, 1, lv)
end

function Schedules.BasePay(job: any, pinRate: number?): number
	local fromPins = (pinRate or 0) * (Constants.PIN_SHARE or 0) * job.Minutes / 60
	return job.Pay + math.floor(fromPins + 0.5)
end

function Schedules.Pay(job: any, picks: { string }, biasArtist: string?, pinRate: number?): any
	local best, bias = 1, false
	for _, id in picks do
		local info = Albums.Card(id)
		if info then
			best = math.max(best, Constants.RARITY_PAY[info.Rarity.Key] or 1)
			bias = bias or (biasArtist ~= nil and info.Album.Artist == biasArtist)
		end
	end
	local base = Schedules.BasePay(job, pinRate)
	local rarity = math.floor(base * (best - 1) + 0.5)
	local bonus = if bias then math.floor((base + rarity) * Constants.BIAS_BONUS + 0.5) else 0
	return {
		Coins = base + rarity + bonus,
		Base = base,
		Rarity = rarity,
		Multiplier = best,
		Bias = bonus,
		Points = job.Points or 0,
		Tickets = job.Tickets or 0,
		XP = job.XP or 0,
	}
end

function Schedules.Encode(e: any): string
	return table.concat({ e.Job, tostring(e.Ends), tostring(e.Coins), tostring(e.Points or 0), tostring(e.Tickets or 0), tostring(e.XP or 0), table.concat(e.Cards, ",") }, "|")
end

function Schedules.Decode(text: any): any
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local p = string.split(text, "|")
	if #p < 7 or not byKey[p[1]] then
		return nil
	end
	local cards = {}
	for _, id in string.split(p[7], ",") do
		if id ~= "" then
			table.insert(cards, id)
		end
	end
	return {
		Job = p[1],
		Ends = tonumber(p[2]) or 0,
		Coins = tonumber(p[3]) or 0,
		Points = tonumber(p[4]) or 0,
		Tickets = tonumber(p[5]) or 0,
		XP = tonumber(p[6]) or 0,
		Cards = cards,
	}
end

return Schedules
