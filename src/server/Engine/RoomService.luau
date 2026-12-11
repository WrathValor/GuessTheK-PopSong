--| RoomService
-- Fan rooms (design boards "115 · Fan room" and "116 · Fan room v2", Constants/RoomConstants).
-- Every room is saved as data (a snapshot in the ROOM_STORE DataStore, kept fresh while its owner
-- plays), so any server can build anyone's room, online or not:
--   • a pod per player in the server (ServerStorage.RoomKit.Room, built in Studio, cloned into
--     Workspace.FanRooms and named by the owner's UserId), and a guest pod for a room whose owner
--     isn't here, built from their snapshot when someone visits and taken down when it's empty
--   • each pod carries what the clients draw it from (RoomController): Owner, OwnerName, Online,
--     RoomCases ("Case1=id;Case2=id,id,id"), RoomNames ("Case1=name"), RoomLikes, RoomVisits,
--     and the trophy attributes (Level, AllKills, SetsDone, BestStreak, Wins, Perfect). A pod of
--     a player here follows their attributes live.
--   • player attributes: InRoom (the UserId of the room you're in), RoomCases / RoomNames /
--     RoomLikes (yours)
-- Likes and visits for a room whose owner is away wait in PENDING_STORE; they're added to the
-- owner's Statistics (RoomLikes, RoomVisits) when they next join, with a "while you were away"
-- card ({ Message = "Room", Action = "Away", Likes, Visits }).
-- The room lists (RoomRemote "List"): Top (this week's PlayerData board TopRooms), Hot (likes in
-- the last day, MemoryStore HOT_MAP), New (rooms saved lately, NEW_MAP), Liked (rooms you've
-- liked, Inventory.RoomLiked), Friends (your Roblox friends with a room). Online status comes
-- from ONLINE_MAP (a heartbeat while someone plays).
-- RoomRemote requests (replies { Message = "Room", Action, Ok, Text?, … }):
--   { Action = "Enter", Owner = userId? }   your room, or anyone's who lets you (RoomPrivacy:
--                                           Anyone / Friends / Me); not while on a stage
--   { Action = "Leave" }                    back where you came in
--   { Action = "SetCase", Case, Cards = { ids }, Name? }
--   { Action = "Privacy", Value }           "Anyone" | "Friends" | "Me"
--   { Action = "Like", Owner }              once a day a room (UTC), from inside it, not yours
--   { Action = "List", Tab }                → { Rows = { { UserId, Name, Likes, Online, Here } } }
--   { Action = "Find", Name }               a username or display name → { Rows } (0 or 1)
--   { Action = "Surprise" }                 into a random good room (Hot, then Top)
--   { Action = "Mine" }                     → { Likes, Visits, Rank? } for your Rooms card
--   { Action = "BuySize", Size }            a bigger room (BuildConstants.SIZES), paid now →
--                                           { Size }; the pod is rebuilt at that size
--   { Action = "SaveLayout", Layout = { pieces }, Style?, Expect? }
--                                           Decorate mode's SAVE (Modules/RoomLayout): checked
--                                           (fits, cards owned), and pieces you don't own yet are
--                                           bought now, all or nothing → { Spent, Owned }. Expect is
--                                           the cost the client showed: a different total refuses.
-- Room v2 (board 116): the room is furniture now: Inventory.RoomLayout (pieces, their cards) and
-- RoomOwned. The pod + player attribute RoomLayout carry it (only cards you still own); a room from
-- before v2 becomes the starter room with the old cases' cards moved onto it.
-- Build mode (board 117): RoomStyle (floor, walls, ceiling, window, view, light: saved with the
-- layout, options bought on SAVE) and RoomSize (the pod is ServerStorage.RoomKit.Room_<size>).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TextService = game:GetService("TextService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Levels = require(ReplicatedStorage.Modules.Levels)
local RoomConstants = require(ReplicatedStorage.Constants.RoomConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local RoomLayout = require(ReplicatedStorage.Modules.RoomLayout)
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)
local Analytics = require(script.Parent.Analytics)

local RoomRemote = Bridgenet.ReferenceBridge("RoomRemote")

local RoomService = {}

local pods: { [number]: Model } = {} -- owner UserId → pod
local slots: { [number]: number } = {} -- slot → owner UserId
local returns: { [Player]: CFrame } = {} -- where each visitor goes back to
local visited: { [Player]: { [number]: boolean } } = {} -- rooms counted as a visit this session
local last: { [Player]: number } = {}
local listAt: { [Player]: number } = {}
local snapshots: { [number]: { Data: any, At: number } } = {} -- cached reads of others' rooms
local listCache: { [string]: { Rows: any, At: number } } = {}
local dirty: { [Player]: boolean } = {}
local folder: Folder

local CASE_BY_KEY = {}
for _, c in RoomConstants.CASES do
	CASE_BY_KEY[c.Key] = c
end
-- the owner attributes a pod copies (a player here; an away owner's come from their snapshot)
local MIRROR = { "RoomLayout", "RoomStyle", "RoomSize", "RoomCases", "RoomNames", "RoomLikes", "RoomVisits", "Level", "AllKills", "SetsDone", "BestStreak", "Wins", "Perfect" }
local SNAP_KEYS = { RoomLayout = "Y", RoomStyle = "Z", RoomSize = "Q", RoomCases = "C", RoomNames = "M", RoomLikes = "H", RoomVisits = "V", Level = "L", AllKills = "K", SetsDone = "S", BestStreak = "B", Wins = "W", Perfect = "P" }

local function reply(player: Player, action: string, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = "Room", Action = action, Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	RoomRemote:Fire(player, packet)
end

local function today(): number
	return os.time() // 86400
end

local function store(name: string): DataStore?
	local ok, s = pcall(DataStoreService.GetDataStore, DataStoreService, name)
	return if ok then s else nil
end

local function sortedMap(name: string): MemoryStoreSortedMap?
	local ok, m = pcall(MemoryStoreService.GetSortedMap, MemoryStoreService, name)
	return if ok then m else nil
end

-- [[ Your room's attributes + snapshot ]]

-- the layout to show: cards you no longer own (or have fewer copies of) come off
local function shownLayout(data, owned: { [string]: number }): string
	local list = RoomLayout.Decode(data.Inventory.RoomLayout.Get())
	local used = {}
	for _, e in list do
		for i, id in e.C or {} do
			if id ~= "" then
				used[id] = (used[id] or 0) + 1
				if used[id] > (owned[id] or 0) then
					e.C[i] = ""
				end
			end
		end
	end
	return RoomLayout.Encode(list)
end

-- the room's size ("" before it's set up: Cosy)
local function sizeOf(data): string
	local size = data.Inventory.RoomSize.Get() or ""
	return if BuildConstants.SIZES[size] then size else BuildConstants.DEFAULT_SIZE
end

local function showRoom(player: Player, data)
	local owned = data.Inventory.Cards.Get() or {}
	player:SetAttribute("RoomLayout", shownLayout(data, owned))
	player:SetAttribute("RoomStyle", RoomLayout.EncodeStyle(RoomLayout.DecodeStyle(data.Inventory.RoomStyle.Get())))
	player:SetAttribute("RoomSize", sizeOf(data))
	local cases = data.Inventory.RoomCases.Get() or {}
	local names = data.Inventory.RoomNames.Get() or {}
	local parts, nameParts = {}, {}
	for _, c in RoomConstants.CASES do
		local list = {}
		for id in string.gmatch(cases[c.Key] or "", "[^,]+") do
			if (owned[id] or 0) > 0 and #list < c.Slots then
				table.insert(list, id)
			end
		end
		if #list > 0 then
			table.insert(parts, `{c.Key}={table.concat(list, ",")}`)
		end
		local name = names[c.Key]
		if name and name ~= "" then
			table.insert(nameParts, `{c.Key}={(name:gsub("[;=]", ""))}`)
		end
	end
	player:SetAttribute("RoomCases", table.concat(parts, ";"))
	player:SetAttribute("RoomNames", table.concat(nameParts, ";"))
	player:SetAttribute("RoomLikes", data.Statistics.RoomLikes.Get() or 0)
	player:SetAttribute("RoomVisits", data.Statistics.RoomVisits.Get() or 0)
	player:SetAttribute("RoomPrivacy", data.Inventory.RoomPrivacy.Get() or "Anyone")
end

-- the room as any server can rebuild it
local function snapshotOf(player: Player)
	local snap = { N = player.DisplayName, X = player:GetAttribute("RoomPrivacy") or "Anyone", T = os.time() }
	for attribute, key in SNAP_KEYS do
		snap[key] = player:GetAttribute(attribute)
	end
	return snap
end

-- A DataStore key takes one write every 6s. A save sooner than KEY_GAP after this server's last
-- one waits for the next heartbeat (dirty), and a throttled save (the last server wrote it a
-- moment ago: a rejoin, or a quick Studio restart) is tried again then too, without a warning.
local KEY_GAP = 7
local lastPublish: { [number]: number } = {}

local function publish(player: Player, final: boolean?)
	local s = store(RoomConstants.ROOM_STORE)
	if not s or not player:GetAttribute("RoomCases") then
		return
	end
	local id = player.UserId
	local wait = KEY_GAP - (os.clock() - (lastPublish[id] or -math.huge))
	if wait > 0 then
		if not final then
			dirty[player] = true
			return
		end
		task.wait(wait) -- (closing: this is the last chance, so wait it out)
	end
	lastPublish[id] = os.clock()
	local snap = snapshotOf(player)
	local ok, err = pcall(s.SetAsync, s, tostring(id), snap)
	if not ok then
		if not final then
			dirty[player] = true -- (the heartbeat tries again)
		end
		if not string.find(tostring(err), "request rate", 1, true) then
			warn("[RoomService] couldn't save the room snapshot:", err)
		end
		return
	end
	snapshots[id] = { Data = snap, At = os.clock() }
end

-- someone's saved room (cached for SNAP_TTL)
local function snapshot(userId: number): any?
	local cached = snapshots[userId]
	if cached and os.clock() - cached.At < RoomConstants.SNAP_TTL then
		return cached.Data
	end
	local s = store(RoomConstants.ROOM_STORE)
	if not s then
		return if cached then cached.Data else nil
	end
	local ok, data = pcall(s.GetAsync, s, tostring(userId))
	if not ok then
		return if cached then cached.Data else nil
	end
	snapshots[userId] = { Data = data, At = os.clock() }
	return data
end

-- [[ Pods ]]

local function freeSlot(): number
	local slot = 0
	while slots[slot] do
		slot += 1
	end
	return slot
end

-- the pod's attributes, from a player here or a saved room
local function dress(pod: Model, from: Player?, snap: any?)
	if from then
		for _, attribute in MIRROR do
			pod:SetAttribute(attribute, from:GetAttribute(attribute))
		end
		pod:SetAttribute("OwnerName", from.DisplayName)
		pod:SetAttribute("Online", true)
	elseif snap then
		for attribute, key in SNAP_KEYS do
			pod:SetAttribute(attribute, snap[key])
		end
		pod:SetAttribute("OwnerName", snap.N or "Someone")
		pod:SetAttribute("Online", false)
	end
end

local function buildPod(ownerId: number, size: string?, slot: number?): Model?
	local kit = ServerStorage:FindFirstChild("RoomKit")
	size = if BuildConstants.SIZES[size or ""] then size else BuildConstants.DEFAULT_SIZE
	local template = kit and kit:FindFirstChild("Room_" .. size)
	if not template then
		warn("[RoomService] ServerStorage.RoomKit.Room_" .. tostring(size) .. " is missing")
		return nil
	end
	slot = slot or freeSlot()
	slots[slot] = ownerId
	local pod = template:Clone()
	pod.Name = tostring(ownerId)
	pod:SetAttribute("Owner", ownerId)
	pod:SetAttribute("Size", size)
	pod:SetAttribute("Slot", slot)
	pod:PivotTo(CFrame.new(RoomConstants.POD_ORIGIN + Vector3.new(slot * RoomConstants.POD_SPACING, 0, 0)))
	pods[ownerId] = pod
	return pod
end

local function dropPod(ownerId: number)
	local pod = pods[ownerId]
	if pod then
		slots[pod:GetAttribute("Slot") :: number] = nil
		pod:Destroy()
		pods[ownerId] = nil
	end
end

-- a pod at another size: rebuilt in the same slot, and whoever's in it lands by the new door
local function resizePod(ownerId: number, size: string): Model?
	local pod = pods[ownerId]
	if not pod or pod:GetAttribute("Size") == size then
		return pod
	end
	local slot = pod:GetAttribute("Slot") :: number
	local parent = pod.Parent
	local attrs = pod:GetAttributes()
	pods[ownerId] = nil
	pod:Destroy()
	local new = buildPod(ownerId, size, slot)
	if not new then
		slots[slot] = nil
		return nil
	end
	for k, v in attrs do
		if k ~= "Size" and k ~= "Slot" and k ~= "Owner" then
			new:SetAttribute(k, v)
		end
	end
	new.Parent = parent
	if parent then
		local at = new:FindFirstChild("Spawn") :: BasePart?
		for _, p in Players:GetPlayers() do
			if p:GetAttribute("InRoom") == ownerId and p.Character and at then
				p.Character:PivotTo(CFrame.lookAt(at.Position, at.Position + Vector3.new(0, 0, -1)))
			end
		end
	end
	return new
end

local function visitorsIn(ownerId: number): number
	local n = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InRoom") == ownerId then
			n += 1
		end
	end
	return n
end

-- a guest pod with nobody in it goes after GUEST_GRACE
local function sweepGuest(ownerId: number)
	task.delay(RoomConstants.GUEST_GRACE, function()
		local pod = pods[ownerId]
		if pod and pod:GetAttribute("Online") == false and visitorsIn(ownerId) == 0 then
			dropPod(ownerId)
		end
	end)
end

local function spawnOf(pod: Model): CFrame
	local spawn = pod:FindFirstChild("Spawn") :: BasePart?
	local at = if spawn then spawn.Position else pod:GetPivot().Position + Vector3.new(0, 3, 11)
	return CFrame.lookAt(at, at + Vector3.new(0, 0, -1))
end

local function streetSpot(): CFrame
	local door = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("FanRoomDoor", true)
	if door and door:IsA("BasePart") then
		return door.CFrame * CFrame.new(0, 0, -5)
	end
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	return if spawn then spawn.CFrame + Vector3.new(0, 4, 0) else CFrame.new(0, 10, 0)
end

local function leave(player: Player)
	local was = player:GetAttribute("InRoom")
	if was == nil then
		return
	end
	local back = returns[player] or streetSpot()
	returns[player] = nil
	player:SetAttribute("InRoom", nil)
	if player.Character then
		player.Character:PivotTo(back)
	end
	sweepGuest(was)
end

-- [[ Away likes + visits ]]

local function addPending(ownerId: number, likes: number, visits: number)
	local s = store(RoomConstants.PENDING_STORE)
	if not s then
		return
	end
	pcall(s.UpdateAsync, s, tostring(ownerId), function(old)
		old = if type(old) == "table" then old else {}
		old.L = (old.L or 0) + likes
		old.V = (old.V or 0) + visits
		return old
	end)
end

local function collectPending(player: Player, data)
	local s = store(RoomConstants.PENDING_STORE)
	if not s then
		return
	end
	local taken = nil
	local ok = pcall(s.UpdateAsync, s, tostring(player.UserId), function(old)
		if type(old) ~= "table" or ((old.L or 0) == 0 and (old.V or 0) == 0) then
			return nil -- (nothing waiting: no write)
		end
		taken = old
		return { L = 0, V = 0 }
	end)
	if not ok or not taken then
		return
	end
	PlayerData.Batch(player, function()
		data.Statistics.RoomLikes.Set((data.Statistics.RoomLikes.Get() or 0) + (taken.L or 0))
		data.Statistics.RoomVisits.Set((data.Statistics.RoomVisits.Get() or 0) + (taken.V or 0))
	end)
	task.delay(RoomConstants.AWAY_DELAY, function()
		if player.Parent and (taken.L or 0) > 0 then
			reply(player, "Away", true, nil, { Likes = taken.L or 0, Visits = taken.V or 0 })
		end
	end)
end

local function bumpHot(ownerId: number)
	local map = sortedMap(RoomConstants.HOT_MAP)
	if map then
		pcall(map.UpdateAsync, map, tostring(ownerId), function(old)
			local n = (tonumber(old) or 0) + 1
			return n, n
		end, RoomConstants.HOT_TTL)
	end
end

-- [[ Entering ]]

local function canVisit(player: Player, ownerId: number, privacy: string?): (boolean, string?)
	if ownerId == player.UserId or privacy == nil or privacy == "Anyone" then
		return true
	end
	if privacy == "Me" then
		return false, "This room is private"
	end
	local ok, friends = pcall(player.IsFriendsWith, player, ownerId)
	if ok and friends then
		return true
	end
	return false, "Only their friends can visit"
end

local function countVisit(player: Player, ownerId: number)
	if ownerId == player.UserId then
		return
	end
	visited[player] = visited[player] or {}
	if visited[player][ownerId] then
		return
	end
	visited[player][ownerId] = true
	local owner = Players:GetPlayerByUserId(ownerId)
	local data = owner and PlayerData.Get(owner)
	if owner and data then
		PlayerData.Batch(owner, function()
			data.Statistics.RoomVisits.Set((data.Statistics.RoomVisits.Get() or 0) + 1)
		end)
		owner:SetAttribute("RoomVisits", data.Statistics.RoomVisits.Get() or 0)
	else
		local pod = pods[ownerId]
		if pod then
			pod:SetAttribute("RoomVisits", (pod:GetAttribute("RoomVisits") or 0) + 1)
		end
		task.spawn(addPending, ownerId, 0, 1)
	end
end

local function enter(player: Player, ownerId: any)
	ownerId = tonumber(ownerId) or player.UserId
	if player:GetAttribute("InDuel") or player:GetAttribute("Stage") or player:GetAttribute("PartyStage") then
		return reply(player, "Enter", false, "Leave the stage first")
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local owner = Players:GetPlayerByUserId(ownerId)
	local pod = pods[ownerId]
	if owner then
		local data = PlayerData.Get(owner)
		if data then
			showRoom(owner, data)
		end
		local ok, why = canVisit(player, ownerId, owner:GetAttribute("RoomPrivacy"))
		if not ok then
			return reply(player, "Enter", false, why)
		end
	else
		local snap = snapshot(ownerId)
		if not snap then
			return reply(player, "Enter", false, "They haven't made a room yet")
		end
		local ok, why = canVisit(player, ownerId, snap.X)
		if not ok then
			return reply(player, "Enter", false, why)
		end
		if not pod then
			pod = buildPod(ownerId, snap.Q)
			if not pod then
				return reply(player, "Enter", false, "That room isn't ready yet")
			end
			dress(pod, nil, snap)
			pod.Parent = folder
		end
	end
	if not pod then
		return reply(player, "Enter", false, "That room isn't ready yet")
	end
	local was = player:GetAttribute("InRoom")
	if was == nil then
		returns[player] = root.CFrame
	end
	player:SetAttribute("InRoom", ownerId)
	character:PivotTo(spawnOf(pod))
	if was and was ~= ownerId then
		sweepGuest(was)
	end
	countVisit(player, ownerId)
	reply(player, "Enter", true, nil, { Owner = ownerId })
end

-- [[ Editing ]]

local function filterName(player: Player, text: string): string?
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	return if ok then result else nil
end

local function setCase(player: Player, packet)
	local spec = CASE_BY_KEY[packet.Case]
	if not spec or type(packet.Cards) ~= "table" then
		return
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	if Levels.FromXP(data.Player.XP.Get() or 0) < spec.Level then
		return reply(player, "SetCase", false, `That case opens at level {spec.Level}`)
	end
	local owned = data.Inventory.Cards.Get() or {}
	local list, seen = {}, {}
	for _, id in packet.Cards do
		if type(id) ~= "string" or #id > 80 or seen[id] then
			continue
		end
		if (owned[id] or 0) <= 0 then
			return reply(player, "SetCase", false, "You don't own that card any more")
		end
		seen[id] = true
		table.insert(list, id)
		if #list >= spec.Slots then
			break
		end
	end
	local name = nil
	if type(packet.Name) == "string" then
		local raw = string.sub(packet.Name:gsub("[%c;=]", ""), 1, RoomConstants.NAME_MAX)
		raw = raw:match("^%s*(.-)%s*$") or ""
		if raw ~= "" then
			name = filterName(player, raw)
			if not name then
				return reply(player, "SetCase", false, "Couldn't check that name. Try again")
			end
		else
			name = ""
		end
	end
	PlayerData.Batch(player, function()
		if #list > 0 then
			data.Inventory.RoomCases[spec.Key].Set(table.concat(list, ","))
		else
			data.Inventory.RoomCases.Remove(spec.Key)
		end
		if name ~= nil then
			if name ~= "" then
				data.Inventory.RoomNames[spec.Key].Set(name)
			else
				data.Inventory.RoomNames.Remove(spec.Key)
			end
		end
	end)
	showRoom(player, data)
	dirty[player] = true
	-- a freshly done room goes on the New list
	local map = sortedMap(RoomConstants.NEW_MAP)
	if map then
		task.spawn(pcall, map.SetAsync, map, tostring(player.UserId), os.time(), RoomConstants.NEW_TTL, os.time())
	end
	reply(player, "SetCase", true, nil, { Case = spec.Key })
end

local saving: { [Player]: boolean } = {}

local function saveLayout(player: Player, packet)
	local data = PlayerData.Get(player)
	if not data or saving[player] or type(packet.Layout) ~= "table" then
		return
	end
	if #packet.Layout > RoomConstants.MAX_PIECES_SENT then
		return reply(player, "SaveLayout", false, "Too many pieces")
	end
	local style = if type(packet.Style) == "table" then RoomLayout.CleanStyle(packet.Style) else RoomLayout.DecodeStyle(data.Inventory.RoomStyle.Get())
	local ctx = RoomLayout.Context(sizeOf(data), style.N)
	local list = RoomLayout.CleanAll(packet.Layout, ctx.Max + 1)
	local ok, why = RoomLayout.Check(list, ctx)
	if not ok then
		return reply(player, "SaveLayout", false, why)
	end
	-- cards: ones you own, a copy a spot
	local cards = data.Inventory.Cards.Get() or {}
	local used = {}
	for _, e in list do
		for _, id in e.C or {} do
			if id ~= "" then
				used[id] = (used[id] or 0) + 1
				if used[id] > (cards[id] or 0) then
					return reply(player, "SaveLayout", false, "You don't have that many of a card")
				end
			end
		end
	end
	local encoded = RoomLayout.Encode(list)
	if #encoded > 6000 then
		return reply(player, "SaveLayout", false, "Too much in your room")
	end
	local owned = data.Inventory.RoomOwned.Get() or {}
	local cost, buy = RoomLayout.Cost(list, owned)
	local styleCost, styleBuy = RoomLayout.StyleCost(style, owned)
	cost += styleCost
	if packet.Expect ~= nil and tonumber(packet.Expect) ~= cost then
		return reply(player, "SaveLayout", false, "Prices changed. Check and save again", { Cost = cost })
	end
	local coins = Currencies.Data(data, "Coins")
	if cost > 0 and (coins.Get() or 0) < cost then
		return reply(player, "SaveLayout", false, "Not enough coins", { Short = cost - (coins.Get() or 0) })
	end
	saving[player] = true
	PlayerData.Batch(player, function()
		if cost > 0 then
			coins.Increment(-cost)
		end
		for id, n in buy do
			data.Inventory.RoomOwned[id].Set((owned[id] or 0) + n)
		end
		for _, key in styleBuy do
			data.Inventory.RoomOwned[key].Set(1)
		end
		data.Inventory.RoomLayout.Set(encoded)
		data.Inventory.RoomStyle.Set(RoomLayout.EncodeStyle(style))
	end)
	saving[player] = nil
	if cost > 0 then
		local sku = nil
		for id in buy do
			sku = if sku == nil then id else "mixed"
		end
		for _, key in styleBuy do
			sku = if sku == nil then key else "mixed"
		end
		Analytics.Economy(player, "Sink", "Coins", cost, coins.Get() or 0, AnalyticsEvents.Transactions.RoomFurniture, sku)
	end
	showRoom(player, data)
	dirty[player] = true
	local map = sortedMap(RoomConstants.NEW_MAP)
	if map then
		task.spawn(pcall, map.SetAsync, map, tostring(player.UserId), os.time(), RoomConstants.NEW_TTL, os.time())
	end
	reply(player, "SaveLayout", true, nil, { Spent = cost, Owned = data.Inventory.RoomOwned.Get() })
end

local function buySize(player: Player, size: any)
	local spec = BuildConstants.SIZES[if type(size) == "string" then size else ""]
	local data = PlayerData.Get(player)
	if not spec or not data or saving[player] then
		return
	end
	local now = sizeOf(data)
	if table.find(BuildConstants.SIZE_ORDER, size) <= (table.find(BuildConstants.SIZE_ORDER, now) or 1) then
		return reply(player, "BuySize", false, "Your room is already that big")
	end
	if Levels.FromXP(data.Player.XP.Get() or 0) < spec.Level then
		return reply(player, "BuySize", false, `Reach level {spec.Level} first`)
	end
	local coins = Currencies.Data(data, "Coins")
	if (coins.Get() or 0) < spec.Price then
		return reply(player, "BuySize", false, "Not enough coins", { Short = spec.Price - (coins.Get() or 0) })
	end
	saving[player] = true
	PlayerData.Batch(player, function()
		coins.Increment(-spec.Price)
		data.Inventory.RoomSize.Set(size)
	end)
	saving[player] = nil
	Analytics.Economy(player, "Sink", "Coins", spec.Price, coins.Get() or 0, AnalyticsEvents.Transactions.RoomSize, size)
	showRoom(player, data)
	local pod = resizePod(player.UserId, size)
	if pod then
		dress(pod, player)
	end
	dirty[player] = true
	reply(player, "BuySize", true, nil, { Size = size })
end

local function setPrivacy(player: Player, value: any)
	if value ~= "Anyone" and value ~= "Friends" and value ~= "Me" then
		return
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	PlayerData.Batch(player, function()
		data.Inventory.RoomPrivacy.Set(value)
	end)
	player:SetAttribute("RoomPrivacy", value)
	dirty[player] = true
	reply(player, "Privacy", true, nil, { Value = value })
end

-- [[ Likes ]]

local function like(player: Player, ownerId: any)
	ownerId = tonumber(ownerId) or 0
	if ownerId == player.UserId or ownerId == 0 then
		return
	end
	if player:GetAttribute("InRoom") ~= ownerId then
		return reply(player, "Like", false, "Visit their room to like it")
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local key = tostring(ownerId)
	local day = today()
	if (data.Inventory.RoomLiked[key].Get() or -1) >= day then
		return reply(player, "Like", false, "You've liked this room today", { Owner = ownerId, Liked = true })
	end
	PlayerData.Batch(player, function()
		-- the most recent rooms you've liked are kept (the Liked tab); the oldest go when it's full
		local map = data.Inventory.RoomLiked.Get() or {}
		local n, oldestKey, oldestDay = 0, nil, math.huge
		for k, d in map do
			n += 1
			if d < oldestDay then
				oldestKey, oldestDay = k, d
			end
		end
		if n >= RoomConstants.LIKED_KEEP and oldestKey then
			data.Inventory.RoomLiked.Remove(oldestKey)
		end
		data.Inventory.RoomLiked[key].Set(day)
	end)
	local owner = Players:GetPlayerByUserId(ownerId)
	local ownerData = owner and PlayerData.Get(owner)
	if owner and ownerData then
		PlayerData.Batch(owner, function()
			ownerData.Statistics.RoomLikes.Set((ownerData.Statistics.RoomLikes.Get() or 0) + 1)
		end)
		owner:SetAttribute("RoomLikes", ownerData.Statistics.RoomLikes.Get() or 0)
		reply(owner, "Liked", true, nil, { From = player.DisplayName })
	else
		local pod = pods[ownerId]
		if pod then
			pod:SetAttribute("RoomLikes", (pod:GetAttribute("RoomLikes") or 0) + 1)
		end
		task.spawn(addPending, ownerId, 1, 0)
	end
	task.spawn(bumpHot, ownerId)
	reply(player, "Like", true, nil, { Owner = ownerId, Liked = true })
end

-- [[ Lists ]]

local function online(): { [string]: boolean }
	local out = {}
	local map = sortedMap(RoomConstants.ONLINE_MAP)
	if not map then
		return out
	end
	local ok, items = pcall(map.GetRangeAsync, map, Enum.SortDirection.Descending, 200)
	if ok then
		for _, item in items do
			out[item.key] = true
		end
	end
	return out
end

-- rows for these owners (a snapshot each, for the name + likes)
local function rowsFor(ids: { number }, limit: number): { any }
	local here = {}
	for _, p in Players:GetPlayers() do
		here[p.UserId] = p
	end
	local on = online()
	local rows = {}
	for _, id in ids do
		if #rows >= limit then
			break
		end
		local p = here[id]
		local snap = if p then nil else snapshot(id)
		if p or snap then
			table.insert(rows, {
				UserId = id,
				Name = if p then p.DisplayName else snap.N,
				Likes = if p then (p:GetAttribute("RoomLikes") or 0) else (snap.H or 0),
				Here = p ~= nil,
				Online = p ~= nil or on[tostring(id)] == true,
			})
		end
	end
	return rows
end

local function topIds(): { number }
	local ok, entries = pcall(PlayerData.GetLeaderboard, "TopRooms", RoomConstants.LIST_MAX)
	local ids = {}
	if ok and type(entries) == "table" then
		for _, e in entries do
			table.insert(ids, e.UserId)
		end
	end
	return ids
end

local function mapIds(name: string): { number }
	local ids = {}
	local map = sortedMap(name)
	if not map then
		return ids
	end
	local ok, items = pcall(map.GetRangeAsync, map, Enum.SortDirection.Descending, RoomConstants.LIST_MAX)
	if ok then
		for _, item in items do
			table.insert(ids, tonumber(item.key))
		end
	end
	return ids
end

local function listRows(player: Player, tab: string): { any }
	if tab == "Liked" then
		local data = PlayerData.Get(player)
		local list = {}
		for k, d in (data and data.Inventory.RoomLiked.Get()) or {} do
			table.insert(list, { Id = tonumber(k), Day = d })
		end
		table.sort(list, function(a, b)
			return a.Day > b.Day
		end)
		local ids = {}
		for _, e in list do
			table.insert(ids, e.Id)
		end
		return rowsFor(ids, RoomConstants.LIST_MAX)
	elseif tab == "Friends" then
		local ids = {}
		local ok, pages = pcall(Players.GetFriendsAsync, Players, player.UserId)
		if ok then
			local page = pages:GetCurrentPage()
			for _, f in page do
				table.insert(ids, f.Id)
				if #ids >= RoomConstants.FRIENDS_MAX then
					break
				end
			end
		end
		return rowsFor(ids, RoomConstants.LIST_MAX)
	end
	-- the shared lists are cached for a minute (every player asks for the same thing)
	local cached = listCache[tab]
	if cached and os.clock() - cached.At < RoomConstants.LIST_TTL then
		return cached.Rows
	end
	local ids = if tab == "Top" then topIds() elseif tab == "New" then mapIds(RoomConstants.NEW_MAP) else mapIds(RoomConstants.HOT_MAP)
	if tab == "Hot" and #ids < 5 then
		-- (a quiet day: fill up from the week's top)
		local seen = {}
		for _, id in ids do
			seen[id] = true
		end
		for _, id in topIds() do
			if not seen[id] then
				table.insert(ids, id)
			end
		end
	end
	local rows = rowsFor(ids, RoomConstants.LIST_MAX)
	listCache[tab] = { Rows = rows, At = os.clock() }
	return rows
end

local function find(player: Player, name: any)
	if type(name) ~= "string" or #name < 3 or #name > 20 then
		return reply(player, "Find", true, nil, { Rows = {} })
	end
	for _, p in Players:GetPlayers() do
		if p.Name:lower() == name:lower() or p.DisplayName:lower() == name:lower() then
			return reply(player, "Find", true, nil, { Rows = rowsFor({ p.UserId }, 1) })
		end
	end
	local ok, id = pcall(Players.GetUserIdFromNameAsync, Players, name)
	if not ok or not id then
		return reply(player, "Find", true, nil, { Rows = {} })
	end
	reply(player, "Find", true, nil, { Rows = rowsFor({ id }, 1) })
end

local function surprise(player: Player)
	local rows = listRows(player, "Hot")
	local pick = {}
	for _, r in rows do
		if r.UserId ~= player.UserId then
			table.insert(pick, r.UserId)
		end
	end
	if #pick == 0 then
		return reply(player, "Enter", false, "No rooms to visit yet. Be the first!")
	end
	enter(player, pick[math.random(#pick)])
end

local function mine(player: Player)
	local rank = nil
	local ok, entries = pcall(PlayerData.GetLeaderboard, "TopRooms", 100)
	if ok and type(entries) == "table" then
		for _, e in entries do
			if e.UserId == player.UserId then
				rank = e.Rank
			end
		end
	end
	reply(player, "Mine", true, nil, { Likes = player:GetAttribute("RoomLikes") or 0, Visits = player:GetAttribute("RoomVisits") or 0, Rank = rank })
end

-- [[ Players ]]

local function onPlayerAdded(player: Player)
	local ownerId = player.UserId
	-- (a guest pod of theirs from before they joined becomes their live pod)
	if not pods[ownerId] then
		buildPod(ownerId)
	end
	player.CharacterAdded:Connect(function()
		local was = player:GetAttribute("InRoom")
		player:SetAttribute("InRoom", nil)
		returns[player] = nil
		if was then
			sweepGuest(was)
		end
	end)
	local data = PlayerData.WaitForData(player)
	if not data or not player.Parent then
		return
	end
	-- a room from before sizes was the Big one; a new player's is Cosy
	if (data.Inventory.RoomSize.Get() or "") == "" then
		local had = (data.Inventory.RoomLayout.Get() or "") ~= ""
		PlayerData.Batch(player, function()
			data.Inventory.RoomSize.Set(if had then "Big" else BuildConstants.DEFAULT_SIZE)
		end)
	end
	-- a room from before v2 (or a new player's) becomes the starter room
	if (data.Inventory.RoomLayout.Get() or "") == "" then
		local layout = RoomLayout.Encode(RoomLayout.Starter(data.Inventory.RoomCases.Get() or {}))
		PlayerData.Batch(player, function()
			data.Inventory.RoomLayout.Set(layout)
		end)
	end
	-- everyone owns the starter pieces (and ones added later, like the two LED strips)
	local short = {}
	for id, n in RoomLayout.StarterOwned() do
		if (data.Inventory.RoomOwned[id].Get() or 0) < n then
			short[id] = n
		end
	end
	if next(short) then
		PlayerData.Batch(player, function()
			for id, n in short do
				data.Inventory.RoomOwned[id].Set(n)
			end
		end)
	end
	local pending = false
	local function refresh()
		if pending then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			if player.Parent then
				showRoom(player, data)
				local pod = resizePod(ownerId, sizeOf(data))
				if pod and pod.Parent == nil then
					pod.Parent = folder
				end
				if pod then
					dress(pod, player)
				end
			end
		end)
	end
	data.Inventory.Cards.Observe(refresh)
	data.Inventory.RoomCases.Observe(refresh)
	data.Inventory.RoomLayout.Observe(refresh)
	data.Inventory.RoomStyle.Observe(refresh)
	data.Inventory.RoomSize.Observe(refresh)
	data.Inventory.RoomNames.Observe(refresh)
	data.Statistics.RoomLikes.Observe(refresh)
	data.Statistics.RoomVisits.Observe(refresh)
	refresh()
	-- the pod follows the trophy attributes too
	for _, attribute in MIRROR do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			local pod = pods[ownerId]
			if pod then
				pod:SetAttribute(attribute, player:GetAttribute(attribute))
			end
		end)
	end
	task.spawn(collectPending, player, data)
	task.delay(5, function()
		if player.Parent then
			publish(player)
		end
	end)
end

local function onPlayerRemoving(player: Player)
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("InRoom") == player.UserId then
			leave(other)
		end
	end
	local was = player:GetAttribute("InRoom")
	if was then
		task.defer(sweepGuest, was)
	end
	task.spawn(function()
		publish(player, true) -- (leaving: waits out the key's gap rather than skipping)
		lastPublish[player.UserId] = nil
	end)
	local map = sortedMap(RoomConstants.ONLINE_MAP)
	if map then
		task.spawn(pcall, map.RemoveAsync, map, tostring(player.UserId))
	end
	dropPod(player.UserId)
	returns[player] = nil
	visited[player] = nil
	last[player] = nil
	listAt[player] = nil
	dirty[player] = nil
	saving[player] = nil
end

function RoomService.Start()
	folder = Instance.new("Folder")
	folder.Name = "FanRooms"
	folder.Parent = workspace
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- every so often: save rooms that changed, and say who's online
	task.spawn(function()
		while true do
			task.wait(RoomConstants.HEARTBEAT)
			local map = sortedMap(RoomConstants.ONLINE_MAP)
			for _, player in Players:GetPlayers() do
				if dirty[player] then
					dirty[player] = nil
					publish(player)
				end
				if map then
					pcall(map.SetAsync, map, tostring(player.UserId), 1, RoomConstants.HEARTBEAT * 3)
				end
			end
		end
	end)

	RoomRemote:Connect(function(player: Player, packet: any)
		if type(packet) ~= "table" then
			return
		end
		local action = packet.Action
		if action == "Enter" or action == "Leave" or action == "Surprise" then
			local now = os.clock()
			if last[player] and now - last[player] < RoomConstants.ENTER_GAP then
				return
			end
			last[player] = now
			if action == "Enter" then
				enter(player, packet.Owner)
			elseif action == "Surprise" then
				surprise(player)
			else
				leave(player)
			end
		elseif action == "List" or action == "Find" then
			local now = os.clock()
			if listAt[player] and now - listAt[player] < RoomConstants.LIST_GAP then
				return
			end
			listAt[player] = now
			if action == "Find" then
				find(player, packet.Name)
			else
				local tab = if packet.Tab == "Top" or packet.Tab == "New" or packet.Tab == "Liked" or packet.Tab == "Friends" then packet.Tab else "Hot"
				reply(player, "List", true, nil, { Tab = tab, Rows = listRows(player, tab) })
			end
		elseif action == "SetCase" then
			setCase(player, packet)
		elseif action == "SaveLayout" then
			saveLayout(player, packet)
		elseif action == "BuySize" then
			buySize(player, packet.Size)
		elseif action == "Privacy" then
			setPrivacy(player, packet.Value)
		elseif action == "Like" then
			like(player, packet.Owner)
		elseif action == "Mine" then
			mine(player)
		end
	end)

	game:BindToClose(function()
		local left = 0
		for _, player in Players:GetPlayers() do
			left += 1
			task.spawn(function()
				publish(player, true)
				left -= 1
			end)
		end
		local deadline = os.clock() + 20
		while left > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return RoomService
