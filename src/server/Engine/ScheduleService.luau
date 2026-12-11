--| ScheduleService
-- Idol schedules (Modules/Library/Schedules, Constants/ScheduleConstants; design board "122 · Idol
-- schedules"). On ScheduleRemote:
--   { Action = "Send", Slot, Job, Cards = { card id } }
--       sends spare cards on a job from the current board into an empty slot. The copies come out
--       of Inventory.Cards while they're away (so they can't be sold, melted, traded in or
--       listed); a card's stars and last copy never go, so the binder and albums don't change
--   { Action = "Collect", Slot }   a finished job: the copies come back and the pay is added
--   { Action = "CollectAll" }      every finished job
-- Reply { Message = "Schedule", Action, Ok, Text?, Slot?, Coins?, Points?, Tickets?, XP?, Cards? }.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Schedules = require(ReplicatedStorage.Modules.Library.Schedules)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Analytics = require(script.Parent.Analytics)
local BinderService = require(script.Parent.BinderService)

local ScheduleRemote = Bridgenet.ReferenceBridge("ScheduleRemote")

local ScheduleService = {}

local busy: { [Player]: boolean } = {}

local function reply(player: Player, action: string, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = "Schedule", Action = action, Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	ScheduleRemote:Fire(player, packet)
end

local function slotCount(data): number
	return Schedules.SlotCount(data.GamePasses.Has("VIP") == true)
end

local function send(player: Player, data, slot: any, jobKey: any, cards: any)
	slot = tonumber(slot)
	if not slot or slot < 1 or slot > slotCount(data) or slot ~= math.floor(slot) then
		return reply(player, "Send", false, "That slot isn't open")
	end
	local key = tostring(slot)
	if Schedules.Decode(data.Inventory.Schedules[key].Get()) then
		return reply(player, "Send", false, "That slot's already out")
	end
	-- only a job on the board right now
	local job = nil
	for _, j in Schedules.Board(Schedules.Window()) do
		if j.Key == jobKey then
			job = j
		end
	end
	if not job then
		return reply(player, "Send", false, "That job's gone: new jobs are on the board")
	end
	for _, s in data.Inventory.Schedules.Get() or {} do
		local e = Schedules.Decode(s)
		if e and e.Job == job.Key then
			return reply(player, "Send", false, "You've already got someone on that job")
		end
	end
	if type(cards) ~= "table" or #cards > 2 then
		return reply(player, "Send", false, "Pick a card")
	end
	local picks = {}
	for _, id in cards do
		if type(id) ~= "string" or #id > 80 then
			return reply(player, "Send", false, "Pick a card")
		end
		table.insert(picks, id)
	end
	local bias = Albums.BiasParts(data.Inventory.Bias.Get())
	local ok, why = Schedules.Fits(job, picks, bias)
	if not ok then
		return reply(player, "Send", false, why)
	end
	-- spares only (counting a card picked twice)
	local owned = data.Inventory.Cards.Get() or {}
	local spares = Schedules.Spares(owned, data.Inventory.Pins.Get())
	local want = {}
	for _, id in picks do
		want[id] = (want[id] or 0) + 1
	end
	for id, n in want do
		if (spares[id] or 0) < n then
			local info = Albums.Card(id)
			return reply(player, "Send", false, `{info and info.Member.Name or "That card"} has no spare to send`)
		end
	end
	-- (the pin part: what the pins earn an hour right now, before the 2× pass)
	local okLv, lv = pcall(Upgrades.Levels, data)
	local pinRate = Schedules.PinRate(owned, data.Inventory.Bias.Get(), data.Inventory.Pins.Get(), if okLv then lv else nil)
	local pay = Schedules.Pay(job, picks, bias, pinRate)
	local entry = { Job = job.Key, Ends = os.time() + job.Minutes * 60, Coins = pay.Coins, Points = pay.Points, Tickets = pay.Tickets, XP = pay.XP, Cards = picks }
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		for id, n in want do
			data.Inventory.Cards[id].Set((owned[id] or 0) - n)
		end
		data.Inventory.Schedules[key].Set(Schedules.Encode(entry))
	end)
	Analytics.Event(player, "ScheduleSent", job.Minutes, job.Key, tostring(pay.Coins))
	reply(player, "Send", true, nil, { Slot = slot, Job = job.Key, Cards = picks })
end

-- one finished slot: the copies back, the pay in. Returns the entry, or nil
local function collectOne(data, key: string, now: number): any
	local e = Schedules.Decode(data.Inventory.Schedules[key].Get())
	if not e or e.Ends > now then
		return nil
	end
	local owned = data.Inventory.Cards.Get() or {}
	local back = {}
	for _, id in e.Cards do
		back[id] = (back[id] or 0) + 1
	end
	for id, n in back do
		data.Inventory.Cards[id].Set((owned[id] or 0) + n)
	end
	Currencies.Data(data, "Coins").Increment(e.Coins)
	if e.Points > 0 then
		data.Inventory.CardPoints.Increment(e.Points)
	end
	if e.Tickets > 0 then
		Currencies.Data(data, "Tickets").Increment(e.Tickets)
	end
	if e.XP > 0 then
		data.Player.XP.Increment(e.XP)
	end
	data.Inventory.Schedules[key].Set("")
	return e
end

local function collect(player: Player, data, slot: any, all: boolean)
	local now = os.time()
	local total = { Coins = 0, Points = 0, Tickets = 0, XP = 0, Cards = {}, Jobs = 0 }
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		for i = 1, 5 do
			if all or tonumber(slot) == i then
				local e = collectOne(data, tostring(i), now)
				if e then
					total.Jobs += 1
					total.Coins += e.Coins
					total.Points += e.Points
					total.Tickets += e.Tickets
					total.XP += e.XP
					for _, id in e.Cards do
						table.insert(total.Cards, id)
					end
				end
			end
		end
	end)
	local action = if all then "CollectAll" else "Collect"
	if total.Jobs == 0 then
		return reply(player, action, false, "Nothing's back yet")
	end
	Analytics.Economy(player, "Source", "Coins", total.Coins, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.Binder, "Schedule")
	reply(player, action, true, nil, { Slot = tonumber(slot), Coins = total.Coins, Points = total.Points, Tickets = total.Tickets, XP = total.XP, Cards = total.Cards, Jobs = total.Jobs })
end

function ScheduleService.Start()
	ScheduleRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" or busy[player] then
			return
		end
		local action = packet.Action
		if action ~= "Send" and action ~= "Collect" and action ~= "CollectAll" then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return reply(player, action, false, "Your data hasn't loaded yet")
		end
		busy[player] = true
		local ok, err = pcall(function()
			if action == "Send" then
				send(player, data, packet.Slot, packet.Job, packet.Cards)
			else
				collect(player, data, packet.Slot, action == "CollectAll")
			end
		end)
		busy[player] = nil
		if not ok then
			warn(`[ScheduleService] {action} failed for {player.Name}: {err}`)
			reply(player, action, false, "Something went wrong, try again")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return ScheduleService
