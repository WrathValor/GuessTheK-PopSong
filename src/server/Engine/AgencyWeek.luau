--| AgencyWeek
-- The simple agency's rules on the server (design doc "Agency Mode — Simple (BitLife-style)";
-- tunables AgencyConstants ACTIONS … SIM_ROOMS; saved shapes Library/AgencySim; cards
-- Library/AgencyCards). Engine/AgencyService calls these inside a PlayerData.Batch and replies.
-- Each returns ok, why? (and what the reply needs).
--   Setup(data)                 a new agency's first week: budget, meters, the free Practice Room
--   Migrate(data)               a Debut-build agency (trainees and coach in Roles) moves its people
--                               into the roster and starts its first week
--   Refund(data)                the shelved 3D agency's building, furniture and Debut's room buys,
--                               back as coins (once)
--   Settle(data)                cards no longer owned leave the roster, rooms, group and plan
--   Sign(data, id) / Release(data, id)   an idol joins (the card stays in the binder; straight
--                               into the Practice Room if it has space) or leaves
--   Plan(data, packet) / Unplan(data, index)   this week's actions (resolved on NEXT WEEK)
--   Next(data, rng)             NEXT WEEK: the plan, the rooms (the goal chain's coach cheers the
--                               Practice Room), the bars and meters, Fans, payday (every PAY_EVERY
--                               weeks), the cards dealt (none in the CALM_WEEKS, then the SCRIPTED
--                               ones). Log lines carry gain tags (AgencySim.Pill). Returns the
--                               lines and the week's results: { Story, Idols = { { Id, Where, Stat,
--                               From, To, Health, TrainedFrom, TrainedTo } }, BudgetFrom, BudgetTo,
--                               Payday, Eval? } (Eval on paydays, the Monthly Evaluation, board
--                               130d: { { Id, Grade "A"/"B"/"C", Mark (0–1+), Member } })
--   Choose(data, index, option, rng)   answers a waiting card. Returns the result
--   Unlock / Upgrade / Assign / Unassign   the rooms
--   Debut(data, ids, name, fandom, colour)  idols from the roster debut (names already filtered)
--   Squad(data)                 the ids booked for this week's Fan Meet (the minigame's squad)
--   Today(data)                 a new day starts the day's counts over (Events, WeeksToday)
--   Goals(data)                 ticks the goal chain (Library/AgencyGoals): each step met is done,
--                               its budget paid and its card dealt. Returns the steps done
--   Name(id)                    a card's member name

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AgencyStats = require(ReplicatedStorage.Modules.Library.AgencyStats)
local AgencySim = require(ReplicatedStorage.Modules.Library.AgencySim)
local AgencyCards = require(ReplicatedStorage.Modules.Library.AgencyCards)
local AgencyGoals = require(ReplicatedStorage.Modules.Library.AgencyGoals)
local Constants = require(ReplicatedStorage.Constants.AgencyConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)

local AgencyWeek = {}

local clamp = AgencySim.Clamp
local pill = AgencySim.Pill

function AgencyWeek.Name(id: string): string
	local card = Albums.Card(id)
	return if card then card.Member.Name else "Someone"
end
local nameOf = AgencyWeek.Name

local function owned(data, id: string): boolean
	return id ~= "" and (data.Inventory.Cards[id].Get() or 0) > 0
end

local function statsOf(data, id: string): AgencyStats.Stats?
	local copies = data.Inventory.Cards[id].Get() or 0
	if copies <= 0 then
		return nil
	end
	return AgencyStats.Stats(id, copies, data.Inventory.Bias.Get(), data.Agency.Train[id].Get())
end

-- the roster's ids, in a steady order
local function roster(data): { string }
	local out = {}
	for id in data.Agency.Idols.Get() or {} do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end
AgencyWeek.Roster = roster

local function idol(data, id: string): any
	return AgencySim.Idol(data.Agency.Idols[id].Get())
end

local function saveIdol(data, id: string, t: any)
	data.Agency.Idols[id].Set(AgencySim.EncodeIdol(t))
end

local function rooms(data): { [string]: string }
	return data.Agency.Rooms.Get() or {}
end

local function members(data): { string }
	return AgencyStats.DecodeList(data.Agency.Group.Members.Get())
end

local function diary(data, id: string, code: string, arg: string?)
	local agency = data.Agency
	agency.Diary[id].Set(AgencyStats.AddDiary(agency.Diary[id].Get(), agency.Week.Get(), code, arg))
end

local function log(data, tone: string, text: string, week: number?)
	data.Agency.Log.Set(AgencySim.AddLog(data.Agency.Log.Get(), { { Week = week or data.Agency.Week.Get(), Tone = tone, Text = text } }))
end

-- the budget moves by delta (never below 0), noted in the MONEY tab's ledger (AgencySim.Ledger)
local function money(data, delta: number, label: string, week: number?)
	local agency = data.Agency
	local was = agency.Budget.Get()
	local now = math.max(0, was + math.floor(delta))
	agency.Budget.Set(now)
	if now ~= was then
		agency.Ledger.Set(AgencySim.AddLedger(agency.Ledger.Get(), { { Week = week or agency.Week.Get(), Delta = now - was, Label = label } }))
	end
end
AgencyWeek.Money = money

local function meter(data, name: string, delta: number)
	local m = data.Agency[name]
	m.Set(clamp(m.Get() + delta))
end

local function rankCap(data): any
	return Constants.RANKS[AgencySim.RankOf(data.Agency.FansPeak.Get())]
end

-- [[ Setting up ]]

function AgencyWeek.Setup(data)
	local agency = data.Agency
	if agency.Week.Get() > 0 then
		return
	end
	agency.Week.Set(1)
	agency.Budget.Set(Constants.START_BUDGET)
	agency.Hype.Set(Constants.START_METERS.Hype)
	agency.Rep.Set(Constants.START_METERS.Rep)
	agency.Morale.Set(Constants.START_METERS.Morale)
	if not agency.Rooms.Practice.Get() or agency.Rooms.Practice.Get() == "" then
		agency.Rooms.Practice.Set("1|")
	end
	log(data, "Y", `{agency.Name.Get()} opens its doors.`, 1)
end

-- (a Debut-build agency) the trainees, the coach and the group become the roster
function AgencyWeek.Migrate(data)
	local agency = data.Agency
	if agency.Name.Get() == "" or agency.Week.Get() > 0 then
		return
	end
	local ids = {}
	for _, role in { "T1", "T2", "T3", "Dance" } do
		local id = agency.Roles[role].Get()
		if id and id ~= "" then
			table.insert(ids, id)
			agency.Roles[role].Set("")
		end
	end
	for _, id in members(data) do
		table.insert(ids, id)
	end
	for _, id in ids do
		if owned(data, id) and not agency.Idols[id].Get() then
			saveIdol(data, id, AgencySim.Idol(nil))
		end
	end
	AgencyWeek.Setup(data)
end

-- (once) the 3D agency's building and the furniture its rooms bought, back as coins. Returns the coins
function AgencyWeek.Refund(data): number
	local agency = data.Agency
	if agency.Refunded.Get() >= 2 then
		return 0
	end
	local coins = Constants.OLD_BUILDING_PRICE[agency.Building.Get()] or 0
	if agency.Refunded.Get() < 1 then
		for key, size in agency.RoomSize.Get() or {} do
			if size ~= "" then
				coins += (Constants.OLD_ROOM_PRICE[key] or 0) + (Constants.OLD_SIZE_PRICE[size] or 0)
				agency.RoomSize[key].Set("")
			end
		end
	end
	for key, n in agency.Owned.Get() or {} do
		local slot, id = string.match(key, "^b%.(%a)%.(.+)$")
		if slot then
			for name, letter in BuildConstants.LETTER do
				local o = letter == slot and BuildConstants.BY_ID[name][id]
				if o then
					coins += o.Price
				end
			end
		else
			local item = FurnitureConstants.ITEMS[key]
			if item and item.Price then
				coins += item.Price * n
			end
		end
	end
	agency.Refunded.Set(2)
	agency.Building.Set("")
	agency.Slots.Set("")
	if coins > 0 then
		Currencies.Data(data, "Coins").Increment(coins)
	end
	return coins
end

-- cards no longer owned leave everything
function AgencyWeek.Settle(data)
	local agency = data.Agency
	for _, id in roster(data) do
		if not owned(data, id) then
			AgencyWeek.Release(data, id, true)
		end
	end
	local ceo = agency.Roles.CEO.Get()
	if ceo and ceo ~= "" and not owned(data, ceo) then
		agency.Roles.CEO.Set("")
	end
end

-- [[ The roster ]]

function AgencyWeek.Sign(data, id: string): (boolean, string?)
	local agency = data.Agency
	local card = Albums.Card(id)
	if not card or not owned(data, id) then
		return false, "You don't have that card"
	end
	if agency.Idols[id].Get() then
		return false, `{card.Member.Name} is already signed`
	end
	local cap = rankCap(data).Roster
	if #roster(data) >= cap then
		return false, `Your roster is full ({cap}). Rank up for more`
	end
	local person = AgencyStats.PersonKey(card)
	for _, other in roster(data) do
		local c = Albums.Card(other)
		if c and AgencyStats.PersonKey(c) == person then
			return false, `{card.Member.Name} is already signed`
		end
	end
	local ceo = agency.Roles.CEO.Get()
	local ceoCard = ceo and ceo ~= "" and Albums.Card(ceo)
	if ceoCard and AgencyStats.PersonKey(ceoCard) == person then
		return false, `{card.Member.Name} is your CEO`
	end
	saveIdol(data, id, AgencySim.Idol(nil))
	diary(data, id, "Signed", "")
	-- (a new trainee goes straight into the Practice Room if it has space: never left idle)
	local placed = AgencyWeek.Assign(data, "Practice", id, nil)
	log(data, "G", `Signed {card.Member.Name} as a trainee.{if placed then " They moved into the Practice Room." else ""}`)
	return true
end

function AgencyWeek.Release(data, id: string, quiet: boolean?): (boolean, string?)
	local agency = data.Agency
	if not agency.Idols[id].Get() then
		return false, "They aren't signed"
	end
	agency.Idols[id].Set(nil)
	for key, text in rooms(data) do
		local r = AgencySim.Room(text)
		local at = r and table.find(r.Ids, id)
		if at then
			table.remove(r.Ids, at)
			agency.Rooms[key].Set(AgencySim.EncodeRoom(r))
		end
	end
	local list = members(data)
	local at = table.find(list, id)
	if at then
		table.remove(list, at)
		agency.Group.Members.Set(table.concat(list, ","))
	end
	local plan = AgencySim.Plan(agency.Plan.Get())
	for i = #plan, 1, -1 do
		if table.find(plan[i].Ids, id) then
			table.remove(plan, i)
		end
	end
	agency.Plan.Set(AgencySim.EncodePlan(plan))
	local pending = AgencySim.Pending(agency.Pending.Get())
	for i = #pending, 1, -1 do
		if pending[i].Id == id then
			table.remove(pending, i)
		end
	end
	agency.Pending.Set(AgencySim.EncodePending(pending))
	if not quiet then
		log(data, "B", `{nameOf(id)}'s contract ended.`)
	end
	return true
end

-- [[ The plan ]]

local function planned(data): ({ any }, number, { [string]: boolean })
	local plan = AgencySim.Plan(data.Agency.Plan.Get())
	local cost, busy = 0, {}
	for _, e in plan do
		local a = AgencySim.Activity(e.Kind)
		cost += a and a.Cost or 0
		for _, id in e.Ids do
			busy[id] = true
		end
	end
	return plan, cost, busy
end

function AgencyWeek.Plan(data, packet): (boolean, string?)
	local agency = data.Agency
	local a = AgencySim.Activity(packet.Kind)
	if not a or type(packet.Ids) ~= "table" then
		return false, "Pick an activity"
	end
	local plan, cost, busy = planned(data)
	if #plan >= Constants.ACTIONS then
		return false, "No actions left this week"
	end
	if a.Room and not AgencySim.Room(agency.Rooms[a.Room].Get()) then
		return false, `Needs the {AgencySim.RoomSpec(a.Room).Name}`
	end
	if a.Debut and agency.Group.Name.Get() == "" then
		return false, `{a.Name:sub(1, 1)}{string.lower(a.Name:sub(2))} opens after your first debut`
	end
	if a.Cost and cost + a.Cost > agency.Budget.Get() then
		return false, "Not enough budget"
	end
	local ids, seen = {}, {}
	for _, id in packet.Ids do
		if type(id) == "string" and not seen[id] then
			seen[id] = true
			table.insert(ids, id)
		end
	end
	local need = if a.Who == "Idol" then 1 elseif a.Who == "Idols" then a.Max else 0
	if a.Who == "Idol" and #ids ~= 1 or a.Who == "Idols" and (#ids < 1 or #ids > need) or not a.Who and #ids > 0 then
		return false, if a.Who == "Idols" then `Pick 1–{need} idols` else "Pick an idol"
	end
	for _, id in ids do
		if not agency.Idols[id].Get() then
			return false, "They aren't signed"
		end
		if idol(data, id).Out > 0 then
			return false, `{nameOf(id)} is out this week`
		end
		if busy[id] then
			return false, `{nameOf(id)} already has something this week`
		end
	end
	local arg = ""
	if a.Key == "Train" then
		if type(packet.Arg) ~= "string" or not table.find(Constants.STATS, packet.Arg) then
			return false, "Pick a stat"
		end
		arg = packet.Arg
	end
	if a.Key == "FanMeet" then
		for _, e in plan do
			if e.Kind == "FanMeet" then
				return false, "One Fan Meet a week"
			end
		end
	end
	table.insert(plan, { Kind = a.Key, Ids = ids, Arg = arg })
	agency.Plan.Set(AgencySim.EncodePlan(plan))
	return true
end

function AgencyWeek.Unplan(data, index: any): (boolean, string?)
	local plan = AgencySim.Plan(data.Agency.Plan.Get())
	if type(index) ~= "number" or not plan[index] then
		return false, "That's not planned"
	end
	if plan[index].Kind == "FanMeet" then
		data.Agency.Played.Set("")
	end
	table.remove(plan, index)
	data.Agency.Plan.Set(AgencySim.EncodePlan(plan))
	return true
end

function AgencyWeek.Squad(data): { string }?
	for _, e in AgencySim.Plan(data.Agency.Plan.Get()) do
		if e.Kind == "FanMeet" then
			return e.Ids
		end
	end
	return nil
end

-- [[ Effects ]]

local function weakest(s: AgencyStats.Stats): string
	local best, value = "Vocal", math.huge
	for _, name in Constants.STATS do
		if (s :: any)[name] < value then
			best, value = name, (s :: any)[name]
		end
	end
	return best
end

local function train(data, id: string, stat: string, points: number): (number, number)
	local card = Albums.Card(id)
	if not card or points <= 0 then
		return 0, 0
	end
	local before = statsOf(data, id)
	local text, added = AgencyStats.AddStat(card, data.Agency.Train[id].Get(), stat, points)
	data.Agency.Train[id].Set(text)
	local was = before and (before :: any)[stat] or 0
	return was, was + added
end

-- an idol's trained points (all stats), what debut counts
local function trained(data, id: string): number
	local total = 0
	for _, n in AgencyStats.DecodeTrain(data.Agency.Train[id].Get()) do
		total += n
	end
	return total
end

local function addFans(data, n: number)
	local agency = data.Agency
	agency.Fans.Set(math.max(0, agency.Fans.Get() + math.floor(n)))
	if agency.Fans.Get() > agency.FansPeak.Get() then
		agency.FansPeak.Set(agency.Fans.Get())
	end
end

-- applies a card result's Effects (idol `id`). Returns the effects as shown ({ { Label, Delta } })
local function apply(data, id: string, effects: any): { any }
	local shown = {}
	local t = id ~= "" and data.Agency.Idols[id].Get() and idol(data, id)
	for _, name in { "Health", "Happy", "Pop" } do
		local d = effects[name]
		if d and t then
			t[name] += d
			table.insert(shown, { Label = string.upper(if name == "Pop" then "Popularity" else name), Delta = d })
		end
	end
	if effects.Out and t then
		t.Out = math.max(t.Out, effects.Out)
		table.insert(shown, { Label = "OUT", Delta = effects.Out, Weeks = true })
	end
	if t then
		saveIdol(data, id, t)
	end
	if effects.Points and t then
		local stat = effects.Points[1]
		if stat == "Weakest" then
			local s = statsOf(data, id)
			stat = if s then weakest(s) else "Vocal"
		end
		train(data, id, stat, effects.Points[2])
		table.insert(shown, { Label = string.upper(stat), Delta = effects.Points[2] })
	end
	for _, name in { "Hype", "Rep", "Morale" } do
		local d = effects[name]
		if d then
			meter(data, name, d)
			table.insert(shown, { Label = string.upper(if name == "Rep" then "Reputation" else name), Delta = d })
		end
	end
	if effects.AllHappy then
		for _, other in roster(data) do
			local o = idol(data, other)
			o.Happy += effects.AllHappy
			saveIdol(data, other, o)
		end
		table.insert(shown, { Label = "EVERYONE'S HAPPINESS", Delta = effects.AllHappy })
	end
	if effects.Fans then
		addFans(data, effects.Fans)
		table.insert(shown, { Label = "FANS", Delta = effects.Fans })
	end
	if effects.Budget then
		money(data, effects.Budget, if effects.Budget > 0 then "A lucky break" else "Something came up")
		table.insert(shown, { Label = "BUDGET", Delta = effects.Budget })
	end
	return shown
end

-- [[ The cards ]]

local function seen(data): { [string]: number }
	local out = {}
	for key, week in string.gmatch(data.Agency.Seen.Get() or "", "(%w+):(%d+)") do
		out[key] = tonumber(week) :: number
	end
	return out
end

local function fits(data, c: any): boolean
	if c.Scripted or c.Type == "Drama" and data.Agency.Group.Name.Get() == "" then
		return false
	end
	local needs = c.Needs
	if not needs then
		return true
	end
	if needs.Room and not AgencySim.Room(data.Agency.Rooms[needs.Room].Get()) then
		return false
	end
	if needs.Group and data.Agency.Group.Name.Get() == "" then
		return false
	end
	return true
end

-- deals this week's cards (after the week ran). `forced`: idols whose activity slipped up
local function deal(data, rng: Random, forced: { string })
	local agency = data.Agency
	local week = agency.Week.Get()
	local ids = roster(data)
	if #ids == 0 then
		return
	end
	-- the scripted first weeks: calm, then a mild card for sure
	local scripted = Constants.SCRIPTED[week]
	if scripted or week <= Constants.CALM_WEEKS then
		local can = {}
		for _, id in ids do
			if idol(data, id).Out == 0 then
				table.insert(can, id)
			end
		end
		if scripted and #can > 0 then
			agency.Pending.Set(AgencySim.EncodePending({ { Key = scripted, Id = can[rng:NextInteger(1, #can)] } }))
		end
		return
	end
	-- how worn the roster is
	local worn = 0
	for _, id in ids do
		local t = idol(data, id)
		worn += 1 - (t.Health + t.Happy) / 200
	end
	worn /= #ids
	local badChance = math.min(Constants.CARD_BAD_MAX, Constants.CARD_BAD + Constants.CARD_WORN * worn)
	local roll, count = rng:NextNumber(), 0
	local acc = 0
	for i, w in Constants.CARD_COUNT do
		acc += w
		if roll < acc then
			count = i - 1
			break
		end
	end
	local was = seen(data)
	local dealt = {}
	local used = {}
	local function pick(bad: boolean, who: string?): boolean
		local pool = {}
		for _, c in AgencyCards.List do
			if (c.Bad == true) == bad and fits(data, c) and not used[c.Key] and week - (was[c.Key] or -99) >= Constants.CARD_GAP_SAME then
				table.insert(pool, c)
			end
		end
		if #pool == 0 then
			return false
		end
		local c = pool[rng:NextInteger(1, #pool)]
		-- the idol: given, or one who can take it (a bad card: not within CARD_GAP of their last)
		local id = who
		if not id then
			local can = {}
			for _, other in ids do
				local t = idol(data, other)
				if not bad or week - t.Bad >= Constants.CARD_GAP then
					table.insert(can, other)
				end
			end
			if #can == 0 then
				return false
			end
			id = can[rng:NextInteger(1, #can)]
		end
		used[c.Key] = true
		was[c.Key] = week
		if bad then
			local t = idol(data, id :: string)
			t.Bad = week
			saveIdol(data, id :: string, t)
		end
		table.insert(dealt, { Key = c.Key, Id = id })
		return true
	end
	for _, id in forced do
		if #dealt < 2 and week - idol(data, id).Bad >= Constants.CARD_GAP then
			pick(true, id)
		end
	end
	for _ = #dealt + 1, count do
		if not pick(rng:NextNumber() < badChance, nil) then
			pick(false, nil)
		end
	end
	local parts = {}
	for key, w in was do
		if week - w < Constants.CARD_GAP_SAME then
			table.insert(parts, `{key}:{w}`)
		end
	end
	agency.Seen.Set(table.concat(parts, ";"))
	agency.Pending.Set(AgencySim.EncodePending(dealt))
end

local function fill(data, text: string, id: string): string
	local group = data.Agency.Group.Name.Get()
	if group == "" then
		group = data.Agency.Name.Get()
	end
	return (string.gsub(string.gsub(text, "{n}", (string.gsub(nameOf(id), "%%", "%%%%"))), "{g}", (string.gsub(group, "%%", "%%%%"))))
end
AgencyWeek.Fill = fill

function AgencyWeek.Choose(data, index: any, option: any, rng: Random): (boolean, string?, any?)
	local agency = data.Agency
	local pending = AgencySim.Pending(agency.Pending.Get())
	local entry = type(index) == "number" and pending[index]
	local c = entry and AgencyCards.ByKey[entry.Key]
	local o = c and type(option) == "number" and c.Options[option]
	if not entry or not c or not o then
		return false, "That card's gone"
	end
	if o.Cost and o.Cost.Budget and agency.Budget.Get() < o.Cost.Budget then
		return false, "Not enough budget"
	end
	if o.Cost and o.Cost.Budget then
		money(data, -o.Cost.Budget, "A choice card")
	end
	local id = entry.Id
	local bad = false
	if o.Risk and o.Risk > 0 and o.Bad then
		local risk = o.Risk
		local t = agency.Idols[id].Get() and idol(data, id)
		if o.Lean and t then
			risk *= 1.5 - (t[o.Lean] or 50) / 100
		end
		if c.Type == "Drama" and AgencySim.Room(agency.Rooms.PR.Get()) then
			risk *= Constants.PR_SAFER
		end
		bad = rng:NextNumber() < math.clamp(risk, 0.02, 0.9)
	end
	local result = if bad then o.Bad else o.Good
	local shown = apply(data, id, result.Effects or {})
	if o.Cost and o.Cost.Budget then
		table.insert(shown, 1, { Label = "BUDGET", Delta = -o.Cost.Budget })
	end
	local text = fill(data, result.Text, id)
	table.remove(pending, index)
	agency.Pending.Set(AgencySim.EncodePending(pending))
	local tone = if bad then "B" elseif c.Bad then "N" else "G"
	local tags = {}
	for _, e in shown do
		if not e.Weeks then
			table.insert(tags, pill(e.Delta, if e.Label == "BUDGET" then "COINS" else e.Label))
		end
	end
	log(data, tone, if #tags > 0 then `{text} {table.concat(tags, " ")}` else text, agency.Week.Get() - 1)
	if agency.Idols[id].Get() then
		diary(data, id, "Card", result.Stamp)
	end
	return true, nil, { Key = c.Key, Id = id, Option = option, Bad = bad, Stamp = result.Stamp, Text = text, Effects = shown }
end

-- [[ NEXT WEEK ]]

-- a new day (UTC) starts today's counts over: the minigames' paid plays and the full weeks
function AgencyWeek.Today(data)
	local agency = data.Agency
	local day = os.time() // Constants.DAY
	if agency.Day.Get() ~= day then
		agency.Day.Set(day)
		agency.Events.Set(0)
		agency.WeeksToday.Set(0)
	end
end

function AgencyWeek.Next(data, rng: Random): (boolean, string?, any?)
	local agency = data.Agency
	if agency.Pending.Get() ~= "" then
		return false, "Answer this week's cards first"
	end
	local week = agency.Week.Get()
	local lines = {}
	local function line(tone: string, text: string)
		table.insert(lines, { Week = week, Tone = tone, Text = text })
	end
	-- today's full weeks
	AgencyWeek.Today(data)
	local full = agency.WeeksToday.Get() < Constants.FULL_WEEKS
	local mult = if full then 1 else Constants.FANS_LATE
	agency.WeeksToday.Increment(1)

	local ids = roster(data)
	local worked: { [string]: boolean } = {}
	local forced = {}
	local fansGain, budgetGain = 0, 0
	local earned = {} -- { { Label, Delta } } for the ledger, paid after the plan
	local hype = agency.Hype.Get()
	local budgetFrom = agency.Budget.Get()
	-- (for the results pop-up: everyone before the week, and where they spent it)
	local before, where = {}, {}
	for _, id in ids do
		before[id] = { Stats = statsOf(data, id), Health = idol(data, id).Health, Trained = trained(data, id) }
	end
	local function at(id: string, what: string)
		where[id] = if where[id] then `{what} + {where[id]}` else what
	end

	-- the plan
	for _, e in AgencySim.Plan(agency.Plan.Get()) do
		local a = AgencySim.Activity(e.Kind)
		local alive = {}
		for _, id in e.Ids do
			if agency.Idols[id].Get() and idol(data, id).Out == 0 then
				table.insert(alive, id)
			end
		end
		if not a or a.Who and #alive == 0 then
			continue
		end
		if a.Cost and agency.Budget.Get() < a.Cost then
			line("B", `Couldn't afford to {string.lower(a.Name)} this week.`)
			continue
		end
		if a.Cost then
			money(data, -a.Cost, `{a.Name:sub(1, 1)}{string.lower(a.Name:sub(2))}`, week)
		end
		local names = {}
		for _, id in alive do
			table.insert(names, nameOf(id))
			at(id, `{a.Name:sub(1, 1)}{string.lower(a.Name:sub(2))}`)
			worked[id] = true
			local t = idol(data, id)
			t.Health += a.Health or 0
			t.Happy += a.Happy or 0
			t.Pop += a.Pop or 0
			saveIdol(data, id, t)
		end
		local who = table.concat(names, ", ")
		if a.Key == "Train" then
			local was, now = train(data, alive[1], e.Arg, a.Points)
			local tired = if a.Health then " " .. pill(a.Health, "HEALTH") else ""
			line("G", if now > was then `{who} trained {e.Arg}: {was} → {now}. {pill(now - was, string.upper(e.Arg))}{tired}` else `{who} trained {e.Arg}, but they're at their cap.{tired}`)
		elseif a.Key == "Rest" then
			worked[alive[1]] = nil
			line("N", `{who} rested. {pill(a.Health, "HEALTH")}{if a.Happy then " " .. pill(a.Happy, "HAPPY") else ""}`)
		elseif a.Key == "Promote" then
			meter(data, "Hype", a.Hype)
			line("G", `A promotion push for the group. {pill(a.Hype, "HYPE")} {pill(-a.Cost, "COINS")}`)
		else
			local stat, pop = 0, 0
			for _, id in alive do
				local s = statsOf(data, id)
				stat += s and (s :: any)[a.Stat] or 0
				pop += idol(data, id).Pop
			end
			stat /= #alive
			pop /= #alive
			local play = 1
			if a.Play then
				local played = tonumber(agency.Played.Get())
				play = played or Constants.AUTO_PLAY
			end
			local fans = math.floor(AgencySim.Payout(a.Fans, stat, hype, pop, play) * mult)
			local cash = math.floor(AgencySim.Payout(a.Budget, stat, hype, pop, play) * mult)
			fansGain += fans
			budgetGain += cash
			if cash > 0 then
				table.insert(earned, { Label = `{a.Name:sub(1, 1)}{string.lower(a.Name:sub(2))} · {who}`, Delta = cash })
			end
			if a.Hype then
				meter(data, "Hype", a.Hype)
			end
			local how = if a.Play then (if tonumber(agency.Played.Get()) then ` (played, {math.floor(play * 100)}%)` else " (auto)") else ""
			line("G", `{a.Name:sub(1, 1)}{string.lower(a.Name:sub(2))} with {who}{how}. {pill(fans, "FANS")} {pill(cash, "COINS")}{if a.Hype then " " .. pill(a.Hype, "HYPE") else ""}`)
			if a.Card and rng:NextNumber() < a.Card then
				table.insert(forced, alive[rng:NextInteger(1, #alive)])
			end
		end
	end

	-- the rooms (the goal chain's coach: its "Room" step, the 2nd)
	local physio = AgencySim.Room(agency.Rooms.Physio.Get()) ~= nil
	local coached = agency.Goal.Get() >= 2
	for key, text in rooms(data) do
		local spec = AgencySim.RoomSpec(key)
		local r = AgencySim.Room(text)
		if not spec or not r then
			continue
		end
		local trainedHere, capped, gained = {}, {}, 0
		for _, id in r.Ids do
			if not agency.Idols[id].Get() then
				continue
			end
			local t = idol(data, id)
			if t.Out > 0 then
				continue
			end
			if spec.Health and spec.Health < 0 then
				worked[id] = true
			end
			at(id, spec.Name)
			t.Health += spec.Health or 0
			t.Happy += (spec.Happy or 0) + (if key == "Practice" and coached then Constants.COACH_HAPPY else 0)
			t.Pop += spec.Pop or 0
			saveIdol(data, id, t)
			if spec.Stat then
				local points = math.floor(spec.Points * (Constants.LEVEL_XP[r.Level] or 1) + 0.5)
				local was, now = train(data, id, spec.Stat, points)
				if now > was then
					table.insert(trainedHere, nameOf(id))
					gained = math.max(gained, now - was)
				else
					table.insert(capped, nameOf(id))
				end
			end
			if spec.Fans then
				fansGain += math.floor(spec.Fans * mult)
			end
		end
		if #trainedHere > 0 then
			line("N", `{spec.Name}: {table.concat(trainedHere, ", ")} practised {spec.Stat}. {pill(gained, string.upper(spec.Stat) .. (if #trainedHere > 1 then " EACH" else ""))}`)
		end
		-- (a fully trained idol still pays the room's Health: say so, or the room looks broken)
		if #capped > 0 then
			line("B", `{spec.Name}: {table.concat(capped, ", ")} {if #capped == 1 then "is" else "are"} fully trained, so the room only tires them.`)
		end
	end

	-- the bars
	local happySum = 0
	for _, id in ids do
		if not agency.Idols[id].Get() then
			continue
		end
		local t = idol(data, id)
		if t.Out > 0 then
			t.Out -= 1
			t.Health += Constants.OUT_HEALTH * (if physio then Constants.PHYSIO_HEAL else 1)
			if t.Out == 0 then
				line("N", `{nameOf(id)} is back.`)
			end
		elseif not worked[id] then
			t.Health += Constants.WEEK_HEALTH
		end
		if t.Health < 30 then
			t.Happy -= 3
		end
		saveIdol(data, id, t)
		happySum += clamp(t.Happy)
	end
	if #ids > 0 then
		local avg = happySum / #ids
		local morale = agency.Morale.Get()
		agency.Morale.Set(clamp(morale + (avg - morale) * Constants.MORALE_PULL))
	end
	meter(data, "Hype", -Constants.HYPE_DECAY)

	-- Fans and budget
	if fansGain > 0 then
		addFans(data, fansGain)
	end
	for _, e in earned do
		money(data, e.Delta, e.Label, week)
	end
	local rankBefore = AgencySim.RankOf(agency.FansPeak.Get() - math.max(0, fansGain))
	local rankNow = AgencySim.RankOf(agency.FansPeak.Get())
	if rankNow > rankBefore then
		line("Y", `{agency.Name.Get()} is now a {Constants.RANKS[rankNow].Name} agency!`)
	end
	-- payday, and the Monthly Evaluation (board 130d): a grade for everyone
	local payday, eval = 0, nil
	if (week + 1) % Constants.PAY_EVERY == 0 and #ids > 0 then
		payday = Constants.SALARY * #ids
		money(data, -payday, `Payday · {#ids} salaries`, week)
		line("B", `Payday: salaries for {#ids} {if #ids == 1 then "person" else "people"}. {pill(-payday, "COINS")}`)
		eval = AgencyWeek.Evaluate(data)
		local graded = {}
		for _, e in eval do
			table.insert(graded, `{nameOf(e.Id)} {e.Grade}`)
		end
		if #graded > 0 then
			line("Y", `Monthly evaluation: {table.concat(graded, ", ")}.`)
		end
	end
	if not full then
		line("N", `Past today's {Constants.FULL_WEEKS} full weeks: Fans and budget pay {math.floor(Constants.FANS_LATE * 100)}%.`)
	end
	if #lines == 0 then
		line("N", "A quiet week.")
	end

	agency.Plan.Set("")
	agency.Played.Set("")
	agency.Log.Set(AgencySim.AddLog(agency.Log.Get(), lines))
	agency.History.Set(AgencySim.AddHistory(agency.History.Get(), week, agency.Budget.Get()))
	agency.Week.Set(week + 1)
	deal(data, rng, forced)

	-- the results pop-up: each idol's biggest stat gain, Health and debut training
	local results, trainers, idle = {}, 0, {}
	for _, id in ids do
		local was = before[id]
		local now = agency.Idols[id].Get() and statsOf(data, id)
		if not was or not now then
			continue
		end
		local stat, from, to = nil, 0, 0
		for _, name in Constants.STATS do
			local a, b = was.Stats and (was.Stats :: any)[name] or 0, (now :: any)[name]
			if not stat or b - a > to - from then
				stat, from, to = name, a, b
			end
		end
		if to == from then
			local spec = AgencySim.RoomSpec(AgencySim.RoomOf(rooms(data), id))
			stat = if spec and spec.Stat then spec.Stat else weakest(now)
			from = (now :: any)[stat]
			to = from
		else
			trainers += 1
		end
		if not where[id] then
			table.insert(idle, nameOf(id))
		end
		table.insert(results, {
			Id = id,
			Where = where[id] or (if idol(data, id).Out > 0 then "Out" else "Idle"),
			Stat = stat,
			From = from,
			To = to,
			Health = idol(data, id).Health - was.Health,
			TrainedFrom = was.Trained,
			TrainedTo = trained(data, id),
		})
	end
	local who = if agency.Group.Name.Get() ~= "" then "idols" else "trainees"
	local story = if trainers == #results and trainers > 0 then `The {who} practised every day.`
		elseif trainers > 0 then `Some of the {who} practised this week.`
		else `Nobody trained this week.`
	if #idle > 0 then
		story ..= ` {table.concat(idle, ", ")} had nothing to do.`
	end
	if payday > 0 then
		story ..= " It was payday."
	end
	return true, nil, {
		Lines = lines, Fans = fansGain, Budget = budgetGain, Week = week + 1, Story = story, Idols = results,
		BudgetFrom = budgetFrom, BudgetTo = agency.Budget.Get(), Payday = payday, Eval = eval,
	}
end

-- the Monthly Evaluation: trainees by how close they are to their debut mark (A at it, B past
-- EVAL_B of it), idols in the group by Health and Happiness (A from EVAL_WELL[1], B from [2])
function AgencyWeek.Evaluate(data): { any }
	local out = {}
	local group = members(data)
	for _, id in roster(data) do
		local card = Albums.Card(id)
		if not card then
			continue
		end
		local member = table.find(group, id) ~= nil
		local mark, grade
		if member then
			local t = idol(data, id)
			mark = (clamp(t.Health) + clamp(t.Happy)) / 200
			grade = if mark * 100 >= Constants.EVAL_WELL[1] then "A" elseif mark * 100 >= Constants.EVAL_WELL[2] then "B" else "C"
		else
			mark = trained(data, id) / math.max(1, math.ceil(AgencyStats.Cap(card) * Constants.DEBUT_SHARE))
			grade = if mark >= 1 then "A" elseif mark >= Constants.EVAL_B then "B" else "C"
		end
		table.insert(out, { Id = id, Grade = grade, Mark = mark, Member = member })
	end
	table.sort(out, function(a, b)
		return a.Mark > b.Mark
	end)
	return out
end

-- [[ The goal chain (Library/AgencyGoals) ]]

local function goalState(data): AgencyGoals.State
	local agency = data.Agency
	local ids = roster(data)
	local placed, ready = 0, 0
	local list = rooms(data)
	for _, id in ids do
		if AgencySim.RoomOf(list, id) then
			placed += 1
		end
		local card = Albums.Card(id)
		if card and select(2, AgencyStats.Progress(card, agency.Train[id].Get())) then
			ready += 1
		end
	end
	local unlocked = 0
	for _, text in list do
		if AgencySim.Room(text) then
			unlocked += 1
		end
	end
	return { Roster = #ids, Placed = placed, Ready = ready, Group = agency.Group.Name.Get() ~= "", Peak = agency.FansPeak.Get(), Rooms = unlocked }
end

function AgencyWeek.Goals(data): { any }
	local agency = data.Agency
	local done = {}
	if agency.Week.Get() == 0 then
		return done
	end
	local state = goalState(data)
	while true do
		local _, _, _, st = AgencyGoals.Current(agency.Goal.Get())
		if not st or st.Soon or not AgencyGoals.Met(state, st.Key) then
			break
		end
		agency.Goal.Increment(1)
		if st.Budget then
			money(data, st.Budget, "Goal reward")
		end
		if st.Card then
			local ids = members(data)
			if #ids == 0 then
				ids = roster(data)
			end
			if #ids > 0 then
				local pending = AgencySim.Pending(agency.Pending.Get())
				table.insert(pending, { Key = st.Card, Id = ids[1] })
				agency.Pending.Set(AgencySim.EncodePending(pending))
			end
		end
		log(data, "Y", `Goal done: {st.Label}{if st.Reward ~= "" then ` (reward {st.Reward})` else ""}.`)
		table.insert(done, { Label = st.Label, Reward = st.Reward })
	end
	return done
end

-- [[ Rooms ]]

function AgencyWeek.Unlock(data, key: any): (boolean, string?)
	local agency = data.Agency
	local spec = AgencySim.RoomSpec(key)
	if not spec then
		return false, "That room doesn't exist"
	end
	if AgencySim.Room(agency.Rooms[key].Get()) then
		return false, "You have it already"
	end
	if AgencySim.RankOf(agency.FansPeak.Get()) < spec.Rank then
		return false, `Needs a {Constants.RANKS[spec.Rank].Name} agency`
	end
	if agency.Budget.Get() < spec.Price then
		return false, "Not enough budget"
	end
	money(data, -spec.Price, `Opened the {spec.Name}`)
	agency.Rooms[key].Set("1|")
	log(data, "Y", `Opened the {spec.Name}.`)
	return true
end

function AgencyWeek.Upgrade(data, key: any): (boolean, string?)
	local agency = data.Agency
	local spec = AgencySim.RoomSpec(key)
	local r = spec and AgencySim.Room(agency.Rooms[key].Get())
	if not spec or not r then
		return false, "Unlock it first"
	end
	local cost = AgencySim.UpgradeCost(spec, r.Level)
	if not cost then
		return false, "It's at the top level"
	end
	if agency.Budget.Get() < cost then
		return false, "Not enough budget"
	end
	money(data, -cost, `{spec.Name} to level {r.Level + 1}`)
	r.Level += 1
	agency.Rooms[key].Set(AgencySim.EncodeRoom(r))
	log(data, "G", `Upgraded the {spec.Name} to level {r.Level}.`)
	return true
end

-- puts `id` in room `key` (out of any other room). A full room needs `swap`: the idol it replaces
function AgencyWeek.Assign(data, key: any, id: any, swap: any): (boolean, string?)
	local agency = data.Agency
	local spec = AgencySim.RoomSpec(key)
	local r = spec and AgencySim.Room(agency.Rooms[key].Get())
	if not spec or not r then
		return false, "Unlock it first"
	end
	if spec.Soon then
		return false, "Coming later"
	end
	if type(id) ~= "string" or not agency.Idols[id].Get() then
		return false, "They aren't signed"
	end
	if table.find(r.Ids, id) then
		return false, `{nameOf(id)} is already here`
	end
	local slots = AgencySim.Slots(spec, r.Level)
	if #r.Ids >= slots then
		local at = type(swap) == "string" and table.find(r.Ids, swap)
		if not at then
			return false, if slots == 0 then "No idol slots here" else "The room's full"
		end
		table.remove(r.Ids, at)
	end
	-- (out of the room they were in)
	for other, text in rooms(data) do
		local o = AgencySim.Room(text)
		local at = o and other ~= key and table.find(o.Ids, id)
		if at then
			table.remove(o.Ids, at)
			agency.Rooms[other].Set(AgencySim.EncodeRoom(o))
		end
	end
	table.insert(r.Ids, id)
	agency.Rooms[key].Set(AgencySim.EncodeRoom(r))
	return true
end

function AgencyWeek.Unassign(data, key: any, id: any): (boolean, string?)
	local agency = data.Agency
	local r = AgencySim.RoomSpec(key) and AgencySim.Room(agency.Rooms[key].Get())
	if not r then
		return false, "Unlock it first"
	end
	if id == nil then
		r.Ids = {}
	else
		local at = table.find(r.Ids, id)
		if not at then
			return false, "They aren't here"
		end
		table.remove(r.Ids, at)
	end
	agency.Rooms[key].Set(AgencySim.EncodeRoom(r))
	return true
end

-- [[ Debut ]]

function AgencyWeek.Debut(data, ids: { string }, name: string?, fandom: string?, colour: string?): (boolean, string?)
	local agency = data.Agency
	local current = members(data)
	local first = agency.Group.Name.Get() == ""
	for _, id in ids do
		local card = Albums.Card(id)
		if not card or not agency.Idols[id].Get() then
			return false, "Only signed idols can debut"
		end
		if table.find(current, id) then
			return false, `{card.Member.Name} has debuted already`
		end
		local _, ready = AgencyStats.Progress(card, agency.Train[id].Get())
		if not ready then
			return false, `{card.Member.Name} needs more training first`
		end
	end
	if #ids == 0 then
		return false, "Pick who debuts"
	end
	if first then
		if #ids < Constants.GROUP.Min then
			return false, `A group needs {Constants.GROUP.Min} members`
		end
		if agency.Budget.Get() < Constants.DEBUT_COST then
			return false, `The showcase costs {Constants.DEBUT_COST} budget`
		end
	elseif #current + #ids > Constants.GROUP.Max then
		return false, `A group has {Constants.GROUP.Max} members at most`
	end
	if first then
		money(data, -Constants.DEBUT_COST, "Debut showcase")
		agency.Group.Name.Set(name or "")
		agency.Group.Fandom.Set(fandom or "")
		agency.Group.Colour.Set(colour or Constants.COLOURS[1])
		agency.Group.Day.Set(agency.Week.Get())
		meter(data, "Hype", Constants.DEBUT_HYPE)
		addFans(data, Constants.DEBUT_FANS)
	end
	local names = {}
	for _, id in ids do
		table.insert(current, id)
		table.insert(names, nameOf(id))
		diary(data, id, "Debut", agency.Group.Name.Get())
		local t = idol(data, id)
		t.Happy += 15
		t.Pop += 5
		saveIdol(data, id, t)
	end
	agency.Group.Members.Set(table.concat(current, ","))
	if first then
		log(data, "Y", `{agency.Group.Name.Get()} debuted with {table.concat(names, ", ")}! {pill(Constants.DEBUT_HYPE, "HYPE")} {pill(Constants.DEBUT_FANS, "FANS")} {pill(-Constants.DEBUT_COST, "COINS")}`)
	else
		log(data, "Y", `{table.concat(names, ", ")} joined {agency.Group.Name.Get()}.`)
	end
	return true
end

return AgencyWeek
