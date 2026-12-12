--| AgencySim
-- The saved shapes of the simple agency (design doc "Agency Mode — Simple (BitLife-style)") and
-- the small rules both sides need: Engine/AgencyWeek runs the week, AgencyController draws it.
--   Idol(text) / EncodeIdol(t)    Agency.Idols[id] "health,happy,pop,out,bad" ↔ { Health, Happy,
--                                  Pop, Out = weeks still out, Bad = week of their last bad card }
--   Room(text) / EncodeRoom(t)    Agency.Rooms[key] "level|id,id" ↔ { Level, Ids }
--   RoomOf(rooms, id)             the room key an idol is in, or nil
--   Plan(text) / EncodePlan(list) Agency.Plan "Kind|id,id|arg;…" ↔ { { Kind, Ids, Arg } }
--   Pending(text) / EncodePending Agency.Pending "Key|id;…" ↔ { { Key, Id } }
--   Log(text) / AddLog(text, lines)  Agency.Log "week|tone|text\n…" (tone G good, B bad, Y big,
--                                  N news), newest last, LOG_MAX kept
--   Ledger(text) / AddLedger(text, entries)  Agency.Ledger "week|delta|label\n…": the budget's
--                                  ins and outs (the AGENCY sheet's MONEY tab), newest last
--   History(text) / AddHistory(text, week, budget)  Agency.History "week:budget;…": the budget at
--                                  the end of each of the last MONEY.HISTORY weeks
--   MoneyWeek() / Withdrawable(budget, invested, withdrawn)  the real week WITHDRAW's CAP counts
--                                  in, and how much of the budget WITHDRAW can take now: profit
--                                  above START_BUDGET + invested, within the week's CAP
--   Pill(delta, label) / Pills(text)  a log line's gain tags, "{+12 VOCAL}" after its text ↔ the
--                                  text alone and { { Delta, Label } } (the feed draws them as pills)
--   RankOf(peak)                  the Agency Rank index for a peak Fans count
--   Activity(key) / RoomSpec(key) a spec from AgencyConstants (ACTIVITIES / SIM_ROOMS)
--   Slots(spec, level)            a room's idol slots at a level
--   UpgradeCost(spec, level)      budget to take a room from `level` to the next (nil at the top)
--   Payout(base, stat, hype, pop, play)   an activity's Fans or budget after the multipliers

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants.AgencyConstants)

local AgencySim = {}

local ACTIVITY = {}
for _, a in Constants.ACTIVITIES do
	ACTIVITY[a.Key] = a
end
local ROOM = {}
for _, r in Constants.SIM_ROOMS do
	ROOM[r.Key] = r
end

function AgencySim.Activity(key: string?): any
	return ACTIVITY[key or ""]
end

function AgencySim.RoomSpec(key: string?): any
	return ROOM[key or ""]
end

local function clamp(n: number): number
	return math.clamp(math.floor(n + 0.5), 0, 100)
end
AgencySim.Clamp = clamp

-- [[ Idols ]]

function AgencySim.Idol(text: string?): any
	local start = Constants.START_IDOL
	local parts = string.split(text or "", ",")
	return {
		Health = tonumber(parts[1]) or start.Health,
		Happy = tonumber(parts[2]) or start.Happy,
		Pop = tonumber(parts[3]) or start.Pop,
		Out = tonumber(parts[4]) or 0,
		Bad = tonumber(parts[5]) or -99,
	}
end

function AgencySim.EncodeIdol(t: any): string
	return `{clamp(t.Health)},{clamp(t.Happy)},{clamp(t.Pop)},{math.max(0, math.floor(t.Out))},{math.floor(t.Bad)}`
end

-- [[ Rooms ]]

function AgencySim.Room(text: string?): any?
	if not text or text == "" then
		return nil
	end
	local level, ids = string.match(text, "^(%d+)|?(.*)$")
	local out = { Level = math.clamp(tonumber(level) or 1, 1, Constants.ROOM_LEVELS), Ids = {} }
	for id in string.gmatch(ids or "", "[^,]+") do
		table.insert(out.Ids, id)
	end
	return out
end

function AgencySim.EncodeRoom(t: any): string
	return `{t.Level}|{table.concat(t.Ids, ",")}`
end

function AgencySim.RoomOf(rooms: { [string]: string }, id: string): string?
	for key, text in rooms do
		local r = AgencySim.Room(text)
		if r and table.find(r.Ids, id) then
			return key
		end
	end
	return nil
end

function AgencySim.Slots(spec: any, level: number): number
	return spec.Slots[math.clamp(level, 1, #spec.Slots)] or 0
end

function AgencySim.UpgradeCost(spec: any, level: number): number?
	if level >= Constants.ROOM_LEVELS then
		return nil
	end
	local base = if spec.Price > 0 then spec.Price else Constants.UPGRADE_BASE
	return base * (Constants.UPGRADE_MULT[level] or 1)
end

-- [[ The week's plan, the cards waiting, the log ]]

function AgencySim.Plan(text: string?): { any }
	local out = {}
	for entry in string.gmatch(text or "", "[^;]+") do
		local parts = string.split(entry, "|")
		local ids = {}
		for id in string.gmatch(parts[2] or "", "[^,]+") do
			table.insert(ids, id)
		end
		table.insert(out, { Kind = parts[1], Ids = ids, Arg = parts[3] or "" })
	end
	return out
end

function AgencySim.EncodePlan(list: { any }): string
	local parts = {}
	for _, e in list do
		table.insert(parts, `{e.Kind}|{table.concat(e.Ids, ",")}|{e.Arg or ""}`)
	end
	return table.concat(parts, ";")
end

function AgencySim.Pending(text: string?): { any }
	local out = {}
	for entry in string.gmatch(text or "", "[^;]+") do
		local key, id = string.match(entry, "^([^|]+)|?(.*)$")
		if key then
			table.insert(out, { Key = key, Id = id or "" })
		end
	end
	return out
end

function AgencySim.EncodePending(list: { any }): string
	local parts = {}
	for _, e in list do
		table.insert(parts, `{e.Key}|{e.Id}`)
	end
	return table.concat(parts, ";")
end

function AgencySim.Log(text: string?): { any }
	local out = {}
	for line in string.gmatch(text or "", "[^\n]+") do
		local week, tone, body = string.match(line, "^(%d+)|(%a)|(.*)$")
		if week then
			table.insert(out, { Week = tonumber(week) :: number, Tone = tone :: string, Text = body :: string })
		end
	end
	return out
end

-- adds { Week, Tone, Text } lines to the log (newest last), keeping LOG_MAX
function AgencySim.AddLog(text: string?, lines: { any }): string
	local list = AgencySim.Log(text)
	for _, l in lines do
		table.insert(list, { Week = l.Week, Tone = l.Tone, Text = string.gsub(l.Text, "[\n|]", " ") })
	end
	while #list > Constants.LOG_MAX do
		table.remove(list, 1)
	end
	local parts = {}
	for _, l in list do
		table.insert(parts, `{l.Week}|{l.Tone}|{l.Text}`)
	end
	local out = table.concat(parts, "\n")
	while #out > 3900 do
		table.remove(parts, 1)
		out = table.concat(parts, "\n")
	end
	return out
end

function AgencySim.Ledger(text: string?): { any }
	local out = {}
	for line in string.gmatch(text or "", "[^\n]+") do
		local week, delta, label = string.match(line, "^(%d+)|(%-?%d+)|(.*)$")
		if week then
			table.insert(out, { Week = tonumber(week) :: number, Delta = tonumber(delta) :: number, Label = label :: string })
		end
	end
	return out
end

-- adds { Week, Delta, Label } entries (newest last), keeping MONEY.LEDGER
function AgencySim.AddLedger(text: string?, entries: { any }): string
	local list = AgencySim.Ledger(text)
	for _, e in entries do
		table.insert(list, { Week = e.Week, Delta = math.floor(e.Delta), Label = string.sub(string.gsub(e.Label, "[\n|]", " "), 1, 40) })
	end
	while #list > Constants.MONEY.LEDGER do
		table.remove(list, 1)
	end
	local parts = {}
	for _, e in list do
		table.insert(parts, `{e.Week}|{e.Delta}|{e.Label}`)
	end
	return table.concat(parts, "\n")
end

function AgencySim.History(text: string?): { any }
	local out = {}
	for week, budget in string.gmatch(text or "", "(%d+):(%d+)") do
		table.insert(out, { Week = tonumber(week) :: number, Budget = tonumber(budget) :: number })
	end
	return out
end

function AgencySim.AddHistory(text: string?, week: number, budget: number): string
	local list = AgencySim.History(text)
	table.insert(list, { Week = week, Budget = math.floor(budget) })
	while #list > Constants.MONEY.HISTORY do
		table.remove(list, 1)
	end
	local parts = {}
	for _, h in list do
		table.insert(parts, `{h.Week}:{h.Budget}`)
	end
	return table.concat(parts, ";")
end

function AgencySim.MoneyWeek(): number
	return os.time() // Constants.MONEY.WEEK
end

-- (withdrawn: this real week's, 0 if Agency.WithdrawWeek isn't MoneyWeek())
function AgencySim.Withdrawable(budget: number, invested: number, withdrawn: number): number
	return math.max(0, math.min(budget - Constants.START_BUDGET - invested, Constants.MONEY.CAP - withdrawn))
end

-- a gain tag for a log line ("{+12 VOCAL}", "{-270 COINS}")
function AgencySim.Pill(delta: number, label: string): string
	return "{" .. (if delta < 0 then "-" else "+") .. tostring(math.abs(math.floor(delta))) .. " " .. label .. "}"
end

-- a log line's text without its gain tags, and the tags
function AgencySim.Pills(text: string): (string, { any })
	local out = {}
	local clean = string.gsub(text, "%s*{([+-])(%d+) ([^}]*)}", function(sign: string, n: string, label: string)
		table.insert(out, { Delta = (if sign == "-" then -1 else 1) * (tonumber(n) :: number), Label = label })
		return ""
	end)
	return clean, out
end

-- [[ Rank, payouts ]]

function AgencySim.RankOf(peak: number): number
	local rank = 1
	for i, r in Constants.RANKS do
		if peak >= r.Fans then
			rank = i
		end
	end
	return rank
end

function AgencySim.Payout(base: number, stat: number, hype: number, pop: number, play: number): number
	local mult = (Constants.STAT_BASE + stat / Constants.STAT_REF) * (Constants.HYPE_BASE + hype / 100) * (1 + pop / Constants.POP_REF)
	return math.floor(base * mult * play + 0.5)
end

return AgencySim
