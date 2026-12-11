--| AgencyService
-- Agency mode on AgencyRemote (design doc "Agency Mode — Simple (BitLife-style)"; tunables
-- Constants/AgencyConstants; the week's rules Engine/AgencyWeek; minigame maths Library/AgencyStats
-- and AgencyEvents). Replies { Message = "Agency", Action, Ok, Text?, … }.
-- The agency: started once with a name and logo colour, a CEO, then idols signed from the binder
-- (the card stays in the binder; a card no longer owned leaves by itself).
--   { Action = "Found", Name, Logo? }        start your agency (its first week) with its logo
--                                            (Library/AgencyLogo string; its badge is the colour)
--   { Action = "Sign", Role, Card }          Role "CEO" ("" Card = empty it) or "Idol" (the roster)
--   { Action = "Release", Card }             an idol leaves the roster
--   { Action = "Plan", Kind, Ids, Arg? }     an activity for this week (Arg: Train's stat)
--   { Action = "Unplan", Index }             takes one back
--   { Action = "Next" }                      NEXT WEEK → { Lines, Fans, Budget, Cards = count, and the
--                                            results pop-up's Week, Story, Idols, BudgetFrom/To, Payday }
--   { Action = "Choose", Index, Option }     answers a waiting card → { Result }
--   { Action = "Unlock" / "Upgrade", Room }  a room, from the budget
--   { Action = "Assign", Room, Card, Swap? } / { Action = "Unassign", Room, Card? (nil = all) }
--   { Action = "Assign", Room, Cards }       several at once (Jae's one tap: everyone idle into a room)
--   { Action = "Logo", Target, Logo }        "Agency" / "Group": a new logo (the first is free, then
--                                            AgencyLogo.EDIT_COST budget)
--   { Action = "Invest", Amount }            coins into the budget (AgencyConstants.MONEY)
--   { Action = "Withdraw", Amount }          budget profit back as coins, less MONEY.FEE →
--                                            { Amount, Coins } (AgencySim.Withdrawable)
--   { Action = "Pin", Pins = { ids } }      the dock's quick buttons: up to PINS different MENU ids
--   { Action = "Debut", Members = { ids }, Name?, Fandom?, Logo? }
--       idols at DEBUT_SHARE of their cap debut: the first time as a new group (GROUP.Min+
--       members, named, DEBUT_COST budget), after that they join it (up to GROUP.Max)
-- The minigames (optional): Rehearsal and Fan Meet.
--   { Action = "Start", Event }   picks the squad (Fan Meet: the idols booked for this week's Fan
--       Meet; Rehearsal: the group, else the roster; before an agency, the best cards), rolls a
--       seed. Reply { …, Event, Seed, Squad = { {Id, Stats} }, Factor, Paid }
--   { Action = "Finish", Input }  re-scores the input against the seed's timeline, then pays XP,
--       coins (the first DAILY_PAID a day) and training. A booked Fan Meet's play is kept for NEXT
--       WEEK (Agency.Played) instead of paying Fans now. Reply { …, Event, Play, Stars, Fans, XP,
--       Coins, Train, Detail }
--   { Action = "Leave" }          drops the minigame (nothing paid)
-- After every request the goal chain ticks (AgencyWeek.Goals); steps it finishes reply
-- { Action = "Goal", Steps = { { Label, Reward } } }.
-- On join: a Debut-build agency moves into the roster (AgencyWeek.Migrate) and the shelved 3D
-- agency is refunded (AgencyWeek.Refund). Diary entries: Signed, Debut, Card, Stars3.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AgencyStats = require(ReplicatedStorage.Modules.Library.AgencyStats)
local AgencyEvents = require(ReplicatedStorage.Modules.Library.AgencyEvents)
local AgencySim = require(ReplicatedStorage.Modules.Library.AgencySim)
local AgencyLogo = require(ReplicatedStorage.Modules.Library.AgencyLogo)
local Constants = require(ReplicatedStorage.Constants.AgencyConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Analytics = require(script.Parent.Analytics)
local AgencyWeek = require(script.Parent.AgencyWeek)

local AgencyRemote = Bridgenet.ReferenceBridge("AgencyRemote")

local AgencyService = {}

type Session = { Event: string, Seed: number, Squad: { any }, Factor: number, Fans: number, Started: number, Timeline: any }

local sessions: { [Player]: Session } = {}
local busy: { [Player]: boolean } = {}
local rng = Random.new()

local function reply(player: Player, action: string, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = "Agency", Action = action, Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	AgencyRemote:Fire(player, packet)
end

-- today's paid events so far (a new day starts the count over)
local function eventsToday(data): number
	local day = os.time() // Constants.DAY
	if data.Agency.Day.Get() ~= day then
		return 0
	end
	return data.Agency.Events.Get()
end

local function filterName(player: Player, text: string): string?
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	return if ok then result else nil
end

-- a name the player typed, trimmed and filtered (nil + why when it can't be used)
local function cleanName(player: Player, raw: any): (string?, string?)
	if type(raw) ~= "string" then
		return nil, "Pick a name"
	end
	local text = string.gsub(string.gsub(raw, "%s+", " "), "^ ", "")
	text = string.gsub(text, " $", "")
	local length = utf8.len(text) or #text
	if length < Constants.NAME_LENGTH[1] or length > Constants.NAME_LENGTH[2] then
		return nil, `Names are {Constants.NAME_LENGTH[1]}–{Constants.NAME_LENGTH[2]} letters`
	end
	local filtered = filterName(player, text)
	if not filtered then
		return nil, "Couldn't check that name, try again"
	end
	if filtered ~= text then
		return nil, "That name isn't allowed"
	end
	return text
end

-- a logo the player made (Library/AgencyLogo), checked: its icon unlocked at this rank, its text
-- filtered (nil + why when it can't be used)
local function cleanLogo(player: Player, data, raw: any): (AgencyLogo.Logo?, string?)
	local logo = AgencyLogo.Decode(raw)
	if not logo then
		return nil, "That logo can't be used"
	end
	local needs = AgencyLogo.Locked(logo.Icon, AgencySim.RankOf(data.Agency.FansPeak.Get()))
	if needs then
		return nil, `That icon unlocks at {needs}`
	end
	if logo.Text ~= "" then
		local filtered = filterName(player, logo.Text)
		if not filtered then
			return nil, "Couldn't check the logo's text, try again"
		end
		if filtered ~= logo.Text then
			return nil, "The logo's text isn't allowed"
		end
	end
	return logo
end

local function statsOf(data, id: string?): AgencyStats.Stats?
	if not id or id == "" then
		return nil
	end
	local copies = data.Inventory.Cards[id].Get() or 0
	if copies <= 0 then
		return nil
	end
	return AgencyStats.Stats(id, copies, data.Inventory.Bias.Get(), data.Agency.Train[id].Get())
end

local function owned(data, id: string?): boolean
	return id ~= nil and id ~= "" and (data.Inventory.Cards[id].Get() or 0) > 0
end

-- the group's members, as saved
local function members(data): { string }
	return AgencyStats.DecodeList(data.Agency.Group.Members.Get())
end

local function diary(data, id: string, code: string, arg: string?)
	local agency = data.Agency
	agency.Diary[id].Set(AgencyStats.AddDiary(agency.Diary[id].Get(), agency.Week.Get(), code, arg))
end

local function found(player: Player, data, packet)
	if data.Agency.Name.Get() ~= "" then
		return reply(player, "Found", false, "Your agency is already open")
	end
	local name, why = cleanName(player, packet.Name)
	if not name then
		return reply(player, "Found", false, why)
	end
	local logo = AgencyLogo.Default(name)
	if packet.Logo ~= nil then
		local made
		made, why = cleanLogo(player, data, packet.Logo)
		if not made then
			return reply(player, "Found", false, why)
		end
		logo = made
	end
	PlayerData.Batch(player, function()
		data.Agency.Name.Set(name)
		data.Agency.Logo.Set(AgencyLogo.Encode(logo))
		data.Agency.Colour.Set(AgencyLogo.PALETTE[logo.Badge])
		AgencyWeek.Setup(data)
	end)
	reply(player, "Found", true, nil, { Name = name })
end

-- a new logo for the agency or its group: the first is free, then EDIT_COST from the budget
local function setLogo(player: Player, data, packet)
	local agency = data.Agency
	local target = packet.Target
	if agency.Name.Get() == "" then
		return reply(player, "Logo", false, "Start your agency first")
	elseif target ~= "Agency" and target ~= "Group" then
		return
	elseif target == "Group" and agency.Group.Name.Get() == "" then
		return reply(player, "Logo", false, "Debut a group first")
	end
	local logo, why = cleanLogo(player, data, packet.Logo)
	if not logo then
		return reply(player, "Logo", false, why)
	end
	local slot = if target == "Agency" then agency.Logo else agency.Group.Logo
	local cost = if slot.Get() == "" then 0 else AgencyLogo.EDIT_COST
	if agency.Budget.Get() < cost then
		return reply(player, "Logo", false, `A new logo costs {AgencyLogo.EDIT_COST} budget`)
	end
	PlayerData.Batch(player, function()
		agency.Budget.Set(agency.Budget.Get() - cost)
		slot.Set(AgencyLogo.Encode(logo))
		local colour = AgencyLogo.PALETTE[logo.Badge]
		if target == "Agency" then
			agency.Colour.Set(colour)
		else
			agency.Group.Colour.Set(colour)
		end
	end)
	reply(player, "Logo", true, nil, { Target = target, Cost = cost })
end

local function sign(player: Player, data, packet)
	local role, id = packet.Role, packet.Card
	if data.Agency.Name.Get() == "" then
		return reply(player, "Sign", false, "Start your agency first")
	end
	if type(id) ~= "string" then
		return
	end
	if role == "Idol" then
		local ok, why
		PlayerData.Batch(player, function()
			ok, why = AgencyWeek.Sign(data, id)
		end)
		return reply(player, "Sign", ok, why, { Role = role, Card = id })
	end
	if role ~= "CEO" then
		return
	end
	if id ~= "" then
		local card = Albums.Card(id)
		if not card or not owned(data, id) then
			return reply(player, "Sign", false, "You don't have that card")
		end
		for other in data.Agency.Idols.Get() or {} do
			local c = Albums.Card(other)
			if c and AgencyStats.PersonKey(c) == AgencyStats.PersonKey(card) then
				return reply(player, "Sign", false, `{card.Member.Name} is on your roster`)
			end
		end
	end
	PlayerData.Batch(player, function()
		data.Agency.Roles.CEO.Set(id)
		if id ~= "" then
			diary(data, id, "Signed", "CEO")
		end
	end)
	reply(player, "Sign", true, nil, { Role = role, Card = id })
end

local function debut(player: Player, data, packet)
	local agency = data.Agency
	if agency.Name.Get() == "" then
		return reply(player, "Debut", false, "Start your agency first")
	end
	if type(packet.Members) ~= "table" then
		return
	end
	local chosen, seen = {}, {}
	for _, id in packet.Members do
		if type(id) == "string" and not seen[id] then
			seen[id] = true
			table.insert(chosen, id)
		end
	end
	local name, fandom, colour, logo
	if agency.Group.Name.Get() == "" then
		local why
		name, why = cleanName(player, packet.Name)
		if not name then
			return reply(player, "Debut", false, why)
		end
		fandom, why = cleanName(player, packet.Fandom)
		if not fandom then
			return reply(player, "Debut", false, why)
		end
		logo = AgencyLogo.Default(name)
		if packet.Logo ~= nil then
			logo, why = cleanLogo(player, data, packet.Logo)
			if not logo then
				return reply(player, "Debut", false, why)
			end
		end
		colour = AgencyLogo.PALETTE[logo.Badge] -- (the logo's badge is the group's colour)
	end
	local ok, why
	PlayerData.Batch(player, function()
		ok, why = AgencyWeek.Debut(data, chosen, name, fandom, colour)
		if ok and logo then
			agency.Group.Logo.Set(AgencyLogo.Encode(logo))
		end
	end)
	reply(player, "Debut", ok, why, { Members = chosen, Group = agency.Group.Name.Get() })
end

-- the simple requests: each runs one AgencyWeek rule in a Batch and replies with what it returns
local function simple(rule: (any, any) -> (boolean, string?, any?))
	return function(player: Player, data, packet)
		if data.Agency.Week.Get() == 0 then
			return reply(player, packet.Action, false, "Start your agency first")
		end
		local ok, why, extra
		PlayerData.Batch(player, function()
			ok, why, extra = rule(data, packet)
		end)
		reply(player, packet.Action, ok, why, extra)
	end
end

-- who plays a minigame: Fan Meet the idols booked for this week's Fan Meet, Rehearsal the group
-- (else the roster), and before an agency is started, the best cards for it. { { Id, Stats, Value } }
local function squadFor(data, event, eventKey: string): { any }
	if data.Agency.Name.Get() == "" then
		return AgencyStats.Squad(event, data.Inventory.Cards.Get() or {}, data.Inventory.Bias.Get(), data.Agency.Train.Get())
	end
	local ids = if eventKey == "FanMeet" then AgencyWeek.Squad(data) or {} else members(data)
	if eventKey ~= "FanMeet" and #ids == 0 then
		ids = AgencyWeek.Roster(data)
	end
	local out = {}
	for _, id in ids do
		local s = statsOf(data, id)
		if s then
			table.insert(out, { Id = id, Stats = s, Value = AgencyStats.EventStat(event, s) })
		end
	end
	return out
end

local function start(player: Player, data, eventKey: any)
	local event = Constants.EVENTS[eventKey]
	if type(eventKey) ~= "string" or not event then
		return reply(player, "Start", false, "That event isn't open")
	end
	local squad = squadFor(data, event, eventKey)
	if #squad == 0 then
		return reply(player, "Start", false, if data.Agency.Name.Get() == "" then "You need a photocard first: open a pack!" elseif eventKey == "FanMeet" then "Book a Fan Meet in Activities first" else "Sign some idols first")
	end
	local stats = {}
	for _, entry in squad do
		table.insert(stats, entry.Stats)
	end
	local ceo = if data.Agency.Name.Get() ~= "" then statsOf(data, data.Agency.Roles.CEO.Get()) else nil
	local seed = rng:NextInteger(1, 2 ^ 30)
	local session = {
		Event = eventKey,
		Seed = seed,
		Squad = squad,
		Factor = AgencyStats.RosterFactor(event, stats) * AgencyStats.VisionMult(event, ceo),
		Fans = AgencyStats.FansMult(ceo),
		Started = os.clock(),
		Timeline = AgencyEvents.Build(eventKey, seed, #squad),
	}
	sessions[player] = session
	local out = {}
	for _, entry in squad do
		table.insert(out, { Id = entry.Id, Stats = entry.Stats })
	end
	reply(player, "Start", true, nil, { Event = eventKey, Seed = seed, Squad = out, Factor = session.Factor, Paid = eventsToday(data) < Constants.DAILY_PAID })
end

local function finish(player: Player, data, input: any)
	local session = sessions[player]
	sessions[player] = nil
	if not session then
		return reply(player, "Finish", false, "That event already ended")
	end
	local event = Constants.EVENTS[session.Event]
	local elapsed = os.clock() - session.Started
	-- (the client plays the timeline after a 3-2-1, so a real finish is never quicker than it)
	if elapsed < session.Timeline.Duration - Constants.SLACK then
		warn(`[AgencyService] {player.Name} finished {session.Event} in {math.floor(elapsed)} s (needs {math.floor(session.Timeline.Duration)} s)`)
		return reply(player, "Finish", false, "That was quicker than the event, try again")
	end
	local play, detail = AgencyEvents.Score(session.Event, session.Timeline, input)
	local today = eventsToday(data)
	local paid = today < Constants.DAILY_PAID
	local pay = AgencyStats.Rewards(event, #session.Squad, session.Factor, play, paid)
	pay.Fans = math.floor(pay.Fans * (session.Fans or 1) + 0.5)
	local trained = {}
	-- (an agency's Fans come from its weeks: a booked Fan Meet keeps its play for NEXT WEEK)
	local sim = data.Agency.Week.Get() > 0
	if sim then
		pay.Fans = 0
	end
	PlayerData.Batch(player, function()
		local agency = data.Agency
		if sim and session.Event == "FanMeet" and AgencyWeek.Squad(data) then
			agency.Played.Set(string.format("%.2f", math.clamp(play, 0, 1)))
		end
		if pay.Fans > 0 then
			agency.Fans.Increment(pay.Fans)
			if agency.Fans.Get() > agency.FansPeak.Get() then
				agency.FansPeak.Set(agency.Fans.Get())
			end
		end
		AgencyWeek.Today(data)
		if paid then
			agency.Events.Increment(1)
		end
		local best = agency.Stars[session.Event].Get() or 0
		if pay.Stars > best then
			agency.Stars[session.Event].Set(pay.Stars)
		end
		if pay.Stars == 3 and best < 3 and agency.Name.Get() ~= "" then
			for _, entry in session.Squad do
				diary(data, entry.Id, "Stars3", session.Event)
			end
		end
		for _, entry in session.Squad do
			local card = Albums.Card(entry.Id)
			if card then
				local text, added = AgencyStats.AddTrain(card, agency.Train[entry.Id].Get(), event, pay.Train)
				agency.Train[entry.Id].Set(text)
				trained[entry.Id] = added
			end
		end
		if pay.XP > 0 then
			data.Player.XP.Increment(pay.XP)
		end
		if pay.Coins > 0 then
			Currencies.Data(data, "Coins").Increment(pay.Coins)
		end
	end)
	if pay.Coins > 0 then
		Analytics.Economy(player, "Source", "Coins", pay.Coins, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.Agency, session.Event)
	end
	reply(player, "Finish", true, nil, {
		Event = session.Event,
		Play = play,
		Score = pay.Score,
		Stars = pay.Stars,
		Fans = pay.Fans,
		XP = pay.XP,
		Coins = pay.Coins,
		Paid = paid,
		Train = trained,
		Detail = detail,
		TotalFans = data.Agency.Fans.Get(),
	})
end

-- a whole number of coins from a packet (nil if it isn't one)
local function amountOf(n: any): number?
	if type(n) ~= "number" or n ~= n or n < 1 or n > 1e9 or n % 1 ~= 0 then
		return nil
	end
	return n
end

local handlers = {
	Invest = function(player, data, packet)
		local n = amountOf(packet.Amount)
		local coins = Currencies.Data(data, "Coins")
		if data.Agency.Week.Get() == 0 then
			return reply(player, "Invest", false, "Start your agency first")
		elseif not n then
			return reply(player, "Invest", false, "Pick an amount")
		end
		n = math.min(n :: number, Constants.MONEY.MAX_INVEST)
		if (coins.Get() or 0) < n then
			return reply(player, "Invest", false, "Not enough coins")
		end
		PlayerData.Batch(player, function()
			coins.Increment(-n)
			data.Agency.Invested.Increment(n)
			AgencyWeek.Money(data, n, "Invested coins")
		end)
		Analytics.Economy(player, "Sink", "Coins", n, coins.Get() or 0, AnalyticsEvents.Transactions.Agency, "Invest")
		reply(player, "Invest", true, nil, { Amount = n })
	end,
	Withdraw = function(player, data, packet)
		local agency = data.Agency
		local n = amountOf(packet.Amount)
		if agency.Week.Get() == 0 then
			return reply(player, "Withdraw", false, "Start your agency first")
		elseif not n then
			return reply(player, "Withdraw", false, "Pick an amount")
		end
		local week = AgencySim.MoneyWeek()
		local withdrawn = if agency.WithdrawWeek.Get() == week then agency.Withdrawn.Get() else 0
		local can = AgencySim.Withdrawable(agency.Budget.Get(), agency.Invested.Get(), withdrawn)
		if can <= 0 then
			return reply(player, "Withdraw", false, if withdrawn >= Constants.MONEY.CAP then "You've withdrawn this week's most" else "Only profit can be withdrawn")
		end
		n = math.min(n :: number, can)
		local paid = math.floor(n * (1 - Constants.MONEY.FEE))
		local coins = Currencies.Data(data, "Coins")
		PlayerData.Batch(player, function()
			agency.WithdrawWeek.Set(week)
			agency.Withdrawn.Set(withdrawn + n)
			AgencyWeek.Money(data, -n, "Withdrew profit")
			coins.Increment(paid)
		end)
		Analytics.Economy(player, "Source", "Coins", paid, coins.Get() or 0, AnalyticsEvents.Transactions.Agency, "Withdraw")
		reply(player, "Withdraw", true, nil, { Amount = n, Coins = paid })
	end,
	Start = function(player, data, packet)
		start(player, data, packet.Event)
	end,
	Finish = function(player, data, packet)
		finish(player, data, packet.Input)
	end,
	Found = found,
	Logo = setLogo,
	Sign = sign,
	Debut = debut,
	Release = simple(function(data, packet)
		return AgencyWeek.Release(data, if type(packet.Card) == "string" then packet.Card else "")
	end),
	Plan = simple(AgencyWeek.Plan),
	Unplan = simple(function(data, packet)
		return AgencyWeek.Unplan(data, packet.Index)
	end),
	Next = simple(function(data)
		AgencyWeek.Settle(data)
		local ok, why, out = AgencyWeek.Next(data, rng)
		if out then
			out.Cards = #AgencySim.Pending(data.Agency.Pending.Get())
		end
		return ok, why, out
	end),
	Choose = simple(function(data, packet)
		local ok, why, result = AgencyWeek.Choose(data, packet.Index, packet.Option, rng)
		return ok, why, { Result = result }
	end),
	Unlock = simple(function(data, packet)
		return AgencyWeek.Unlock(data, packet.Room)
	end),
	Upgrade = simple(function(data, packet)
		return AgencyWeek.Upgrade(data, packet.Room)
	end),
	Assign = simple(function(data, packet)
		if type(packet.Cards) == "table" then
			for _, id in packet.Cards do
				local ok, why = AgencyWeek.Assign(data, packet.Room, id, nil)
				if not ok then
					return false, why
				end
			end
			return true
		end
		return AgencyWeek.Assign(data, packet.Room, packet.Card, packet.Swap)
	end),
	Unassign = simple(function(data, packet)
		return AgencyWeek.Unassign(data, packet.Room, packet.Card)
	end),
	Pin = simple(function(data, packet)
		local pins = packet.Pins
		if type(pins) ~= "table" or #pins > Constants.PINS then
			return false, `Pin up to {Constants.PINS}`
		end
		local valid, out = {}, {}
		for _, m in Constants.MENU do
			valid[m.Id] = true
		end
		for _, id in pins do
			if type(id) ~= "string" or not valid[id] or table.find(out, id) then
				return false, "That can't be pinned"
			end
			table.insert(out, id)
		end
		data.Agency.Pins.Set(table.concat(out, ","))
		return true
	end),
}

function AgencyService.Start()
	if not Constants.ENABLED then
		return -- hidden for now (AgencyConstants.ENABLED)
	end
	AgencyRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" or busy[player] then
			return
		end
		local action = packet.Action
		if action == "Leave" then
			sessions[player] = nil
			return
		end
		local handler = handlers[action]
		if not handler then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return reply(player, action, false, "Your data hasn't loaded yet")
		end
		busy[player] = true
		local ok, err = pcall(function()
			handler(player, data, packet)
		end)
		busy[player] = nil
		if not ok then
			warn(`[AgencyService] {action} failed for {player.Name}: {err}`)
			reply(player, action, false, "Something went wrong, try again")
		end
		-- the goal chain
		local steps = {}
		PlayerData.Batch(player, function()
			steps = AgencyWeek.Goals(data)
		end)
		if #steps > 0 then
			reply(player, "Goal", true, nil, { Steps = steps })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		busy[player] = nil
	end)
	-- on join: cards no longer owned leave, a Debut-build agency moves into the roster, the
	-- shelved 3D agency is refunded
	local function joined(player: Player)
		local ok = pcall(PlayerData.WaitForData, player)
		local data = ok and player.Parent and PlayerData.Get(player)
		if not data then
			return
		end
		local coins = 0
		PlayerData.Batch(player, function()
			AgencyWeek.Migrate(data)
			if data.Agency.Week.Get() > 0 then
				AgencyWeek.Settle(data)
			end
			coins = AgencyWeek.Refund(data)
		end)
		if coins > 0 then
			Analytics.Economy(player, "Source", "Coins", coins, Currencies.Data(data, "Coins").Get() or 0, AnalyticsEvents.Transactions.AgencyRoom, "Refund")
			reply(player, "Refund", true, `The agency is simpler now: {coins} coins back for its building and furniture`, { Coins = coins })
		end
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
end

return AgencyService
