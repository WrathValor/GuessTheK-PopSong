--| Analytics
-- Every analytics event goes through here (Roblox AnalyticsService → Creator Hub ▸ Analytics).
-- The list of events, their breakdown fields and Roblox's limits live in
-- Constants/AnalyticsEvents. This module:
--   • checks names + fields against that list (typos would waste one of the 100 names)
--   • rate-limits to Roblox's 120 + 20 × players requests a minute (drops past that)
--   • never yields or errors into gameplay code (everything is pcall'd)
--   • takes a few client events through AnalyticsRemote, checked and throttled per player
--   • prints each event in Studio when DEBUG is on
--   Analytics.Event(player, name, value?, field1?, field2?, field3?)
--   Analytics.Economy(player, "Source" | "Sink", "Coins" | "XP", amount, balance, transaction, sku)
--   Analytics.Onboarding(player, stepName)
--   Analytics.Funnel(player, "Duel" | "Solo", sessionId, stepName)
--   Analytics.Step(player, funnel, stepName, new?)   a step of a per-visit funnel (Packs,
--                MarketBuy, Robux): `new` starts a fresh session (the screen just opened)
--   Analytics.EventStep(player, eventId, stepName)   the Event funnel (one session per event)
--   Analytics.OnboardStep(player, stepName, data?)  the detailed onboarding funnel (OnboardSteps)
--                + how long it took to get there; nothing once data says the onboarding's done
--   Analytics.OnboardSkipped(player, screen)       Skip pressed during the onboarding

local AnalyticsService = game:GetService("AnalyticsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Events = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Songs = require(ReplicatedStorage.Modules.Library.Songs)
local LiveEvents = require(ReplicatedStorage.Constants.LiveEvents)

local AnalyticsRemote = Bridgenet.ReferenceBridge("AnalyticsRemote")

local Analytics = {}

Analytics.DEBUG = RunService:IsStudio() -- print every event in the Output while testing

local FIELD_KEYS = {
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
}
local MAX_FIELD = 50 -- characters per field value
local CLIENT_PER_MINUTE = 40 -- per player

-- [[ Rate limit: a token bucket refilled to Roblox's per-minute budget ]]
local tokens, lastRefill = 120, os.clock()
local function take(): boolean
	local now = os.clock()
	local perMinute = 120 + 20 * #Players:GetPlayers()
	tokens = math.min(perMinute, tokens + (now - lastRefill) * perMinute / 60)
	lastRefill = now
	if tokens < 1 then
		return false
	end
	tokens -= 1
	return true
end

-- Roblox rejects a whole event if a field holds , " or ' ("Girls' Generation" lost every
-- RoundResult), so those are stripped and line breaks / tabs become spaces.
local function clean(v: any): string
	local text = string.gsub(tostring(v), "[,\"']", "")
	text = string.gsub(text, "%s", " ")
	return text
end

local function fields(...: any): { [string]: string }?
	local out, any = {}, false
	for i, v in { ... } do
		if v ~= nil and i <= 3 then
			out[FIELD_KEYS[i]] = string.sub(clean(v), 1, MAX_FIELD)
			any = true
		end
	end
	return if any then out else nil
end

local function debugPrint(...)
	if Analytics.DEBUG then
		print("[Analytics]", ...)
	end
end

local function valid(player: Player?): boolean
	return player ~= nil and player.Parent == Players
end

function Analytics.Event(player: Player, name: string, value: number?, f1: any?, f2: any?, f3: any?)
	local def = Events.Custom[name]
	if not def then
		warn("[Analytics] unknown event", name, "(add it to Constants/AnalyticsEvents)")
		return
	end
	if not valid(player) or not take() then
		return
	end
	local custom = fields(f1, f2, f3)
	debugPrint(player.Name, name, value or 1, f1, f2, f3)
	pcall(AnalyticsService.LogCustomEvent, AnalyticsService, player, name, value or 1, custom)
end

-- flow "Source" (earned) or "Sink" (spent). amount > 0; balance = what they have after.
function Analytics.Economy(player: Player, flow: string, currency: string, amount: number, balance: number, transaction: string, sku: string?)
	if amount <= 0 or not valid(player) or not take() then
		return
	end
	local flowType = if flow == "Sink" then Enum.AnalyticsEconomyFlowType.Sink else Enum.AnalyticsEconomyFlowType.Source
	-- Roblox keeps 20 transaction types: send the merged one (Constants/AnalyticsEvents
	-- TransactionTypes), the SKU keeps the detail
	sku = sku or transaction
	local group = Events.TransactionTypes[transaction]
	if type(group) == "table" then
		if group.Shop then
			sku = string.gsub(transaction, "^Shop", "")
		end
		group = group.Type
	end
	if not group then
		if Analytics.DEBUG then
			warn("[Analytics] transaction", transaction, "isn't in AnalyticsEvents.TransactionTypes")
		end
		group = transaction
	end
	debugPrint(player.Name, flow, currency, amount, "→", balance, group, sku)
	pcall(AnalyticsService.LogEconomyEvent, AnalyticsService, player, flowType, currency, amount, math.max(0, balance), clean(group), clean(sku))
end

-- Onboarding: each step once per player per server (Roblox ignores repeats anyway)
local onboarded: { [Player]: { [number]: boolean } } = {}
function Analytics.Onboarding(player: Player, stepName: string)
	local step = table.find(Events.Onboarding, stepName)
	if not step or not valid(player) then
		return
	end
	onboarded[player] = onboarded[player] or {}
	if onboarded[player][step] or not take() then
		return
	end
	onboarded[player][step] = true
	debugPrint(player.Name, "onboarding", step, stepName)
	pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, stepName)
end

-- A step of a recurring funnel. sessionId ties one run together (a duel id, a solo game id).
function Analytics.Funnel(player: Player, funnel: string, sessionId: string, stepName: string)
	local steps = Events.Funnels[funnel]
	local step = steps and table.find(steps, stepName)
	if not step or not valid(player) or not take() then
		return
	end
	debugPrint(player.Name, "funnel", funnel, sessionId, step, stepName)
	pcall(AnalyticsService.LogFunnelStepEvent, AnalyticsService, player, funnel, sessionId, step, stepName)
end

-- [[ Client events ]]

local songByMusicId = {}
for _, song in Songs.GetAllSongs() do
	if song.MusicId then
		songByMusicId[song.MusicId] = song.Id
	end
end

local clientCount: { [Player]: { number } } = {}
local function clientAllowed(player: Player): boolean
	local now = os.clock()
	local list = clientCount[player] or {}
	clientCount[player] = list
	while list[1] and now - list[1] > 60 do
		table.remove(list, 1)
	end
	if #list >= CLIENT_PER_MINUTE then
		return false
	end
	table.insert(list, now)
	return true
end

-- screens with Robux items on them: opening one starts a Robux funnel run ("ShopOpened")
local STOREFRONTS = { Shop = true, Albums = true, Events = true, SaveStreak = true }
-- ScreenOpened name → the per-visit funnel it starts
local VISIT_FUNNELS = { Albums = "Packs", Market = "MarketBuy" }

local function onClient(player: Player, packet)
	if type(packet) ~= "table" or type(packet.Name) ~= "string" then
		return
	end
	local def = Events.Custom[packet.Name]
	if not def or not def.Client or not clientAllowed(player) then
		return
	end
	local values = {}
	for i, fieldName in def.Fields or {} do
		local v = packet.Fields and packet.Fields[i]
		if type(v) ~= "string" then
			v = nil
		end
		-- songs come as a MusicId; turn it into the song's name (and drop unknown ones)
		if v and fieldName == "Song" then
			v = songByMusicId[v]
		end
		local allowed = def.Allowed and def.Allowed[fieldName]
		if v and allowed and not table.find(allowed, v) then
			v = nil
		end
		values[i] = v
	end
	local value = tonumber(packet.Value)
	if value and (value ~= value or value < 0 or value > 100000) then
		value = nil
	end
	-- a screen (or offer) that sells something for Robux: a new Robux funnel run
	if (packet.Name == "ScreenOpened" and STOREFRONTS[values[1] or ""]) or packet.Name == "MoneyOffer" then
		Analytics.Funnel(player, "Robux", Analytics.ShopSession(player, true), "ShopOpened")
	end
	-- the per-visit funnels start when their screen opens
	if packet.Name == "ScreenOpened" then
		local funnel = VISIT_FUNNELS[values[1] or ""]
		if funnel then
			Analytics.Step(player, funnel, "Opened", true)
		end
		if values[1] == "Events" then
			local live = LiveEvents.Current()
			if live then
				Analytics.EventStep(player, live.Id, "Opened")
			end
		end
	end
	if packet.Name == "SoloPickerOpened" then
		Analytics.Funnel(player, "Solo", Analytics.SoloSession(player, true), "PickerOpened")
	end
	Analytics.Event(player, packet.Name, value, values[1], values[2], values[3])
end

-- [[ Funnel sessions ]]

local function newId(player: Player): string
	return `{player.UserId}-{os.time()}-{math.random(1000, 9999)}`
end

-- per-visit funnels (Packs, MarketBuy): funnel → player → session id
local visitSessions: { [string]: { [Player]: string } } = {}
function Analytics.Step(player: Player, funnel: string, stepName: string, new: boolean?)
	local byPlayer = visitSessions[funnel] or {}
	visitSessions[funnel] = byPlayer
	if new or not byPlayer[player] then
		byPlayer[player] = newId(player)
	end
	Analytics.Funnel(player, funnel, byPlayer[player], stepName)
end

-- the Event funnel: one run per player per event
function Analytics.EventStep(player: Player, eventId: string, stepName: string)
	Analytics.Funnel(player, "Event", `{player.UserId}-{eventId}`, stepName)
end

-- a solo run's funnel id: a new one each time the picker opens
local soloSessions: { [Player]: string } = {}
function Analytics.SoloSession(player: Player, new: boolean?): string
	if new or not soloSessions[player] then
		soloSessions[player] = `{player.UserId}-{os.time()}-{math.random(1000, 9999)}`
	end
	return soloSessions[player]
end

-- a shop visit's Robux funnel id: a new one each time the shop opens
local shopSessions: { [Player]: string } = {}
function Analytics.ShopSession(player: Player, new: boolean?): string
	if new or not shopSessions[player] then
		shopSessions[player] = `{player.UserId}-{os.time()}-{math.random(1000, 9999)}`
	end
	return shopSessions[player]
end

-- [[ The onboarding, step by step ]]
-- Events.Funnels.OnboardSteps, once per player per step, plus OnboardStepTime (seconds since
-- the step before, or since joining for the first). `data` (PlayerData.Server) is passed by
-- the services that log what a player did, so nothing is logged after the onboarding.
local onboardClock: { [Player]: { Start: number, Last: number, Seen: { [string]: boolean } } } = {}

local function clockFor(player: Player)
	local c = onboardClock[player]
	if not c then
		c = { Start = os.clock(), Last = os.clock(), Seen = {} }
		onboardClock[player] = c
	end
	return c
end

function Analytics.OnboardStep(player: Player, stepName: string, data: any?)
	if data then
		local ok, onboard = pcall(function()
			return data.Settings.Onboard.Get()
		end)
		if not ok or onboard == "Done" then
			return
		end
	end
	if not table.find(Events.Funnels.OnboardSteps, stepName) or not valid(player) then
		return
	end
	local c = clockFor(player)
	if c.Seen[stepName] then
		return
	end
	c.Seen[stepName] = true
	local now = os.clock()
	Analytics.Funnel(player, "OnboardSteps", tostring(player.UserId), stepName)
	Analytics.Event(player, "OnboardStepTime", math.floor(now - c.Last + 0.5), stepName)
	c.Last = now
end

function Analytics.OnboardSkipped(player: Player, screen: string?)
	local c = clockFor(player)
	Analytics.Event(player, "OnboardSkipped", math.floor(os.clock() - c.Start + 0.5), screen or "Welcome")
end

function Analytics.Start()
	AnalyticsRemote:Connect(onClient)
	Players.PlayerAdded:Connect(function(player)
		Analytics.Onboarding(player, "Joined")
		clockFor(player) -- (the onboarding's clock starts on joining: Welcome's time is the load)
	end)
	for _, player in Players:GetPlayers() do
		Analytics.Onboarding(player, "Joined")
		clockFor(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		onboarded[player] = nil
		onboardClock[player] = nil
		clientCount[player] = nil
		soloSessions[player] = nil
		shopSessions[player] = nil
		for _, byPlayer in visitSessions do
			byPlayer[player] = nil
		end
	end)
end

return Analytics
