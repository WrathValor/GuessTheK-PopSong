--| PickupService
-- Street pickups (Constants/PickupConstants; design board "125 · Street pickups"). Each player has
-- their own: up to LIVE out at once on the street's SPOTS, a new one RESPAWN seconds after one's
-- taken. They only spawn while you're in the lobby (not in a fan room, on a stage, in a duel or a
-- party) and have walked in the last AWAY seconds. The Shop's Street finds upgrades
-- (Modules/Library/Upgrades) set how many (Finds), how soon (Respawn), how close you grab them
-- (Magnet) and how often a rare kind turns up (Lucky Finds), from each player's saved levels.
-- PickupRemote, server → that player:
--   { Message = "Spawn", Id, Kind, Pos }   { Message = "Gone", Id }   { Message = "Clear" }
--   { Message = "Got", Id, Kind, Coins?, Points?, Card?, Tickets?, GenPacks? }
-- client → server:
--   { Action = "Sync" }        every live one again (the client just started)
--   { Action = "Grab", Id }    paid if it's yours, you're within your grab range + REACH and didn't
--                              just hop there

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Constants = require(ReplicatedStorage.Constants.PickupConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Analytics = require(script.Parent.Analytics)
local WaypointService = require(script.Parent.WaypointService)

local PickupRemote = Bridgenet.ReferenceBridge("PickupRemote")

local PickupService = {}

type Live = { Id: number, Spot: number, Kind: string, Pos: Vector3 }
type State = { Live: { [number]: Live }, Next: number, NextId: number, Moved: number, LastPos: Vector3?, Out: boolean }

local states: { [Player]: State } = {}
local rng = Random.new()
local byKey = {}
local totalWeight = 0
for _, k in Constants.KINDS do
	byKey[k.Key] = k
	totalWeight += k.Weight
end

-- a player's Street finds levels (none when their data isn't loaded yet)
local function levels(player: Player): Upgrades.Levels
	local data = PlayerData.Get(player)
	if not data then
		return {}
	end
	local ok, lv = pcall(Upgrades.Levels, data)
	return if ok then lv else {}
end

local function respawnWait(lv: Upgrades.Levels): number
	return rng:NextNumber(Constants.RESPAWN[1], Constants.RESPAWN[2]) * Upgrades.RespawnScale(lv)
end

local function away(player: Player): boolean
	for _, attribute in { "InRoom", "Stage", "InDuel", "PartyStage" } do
		if player:GetAttribute(attribute) ~= nil then
			return true
		end
	end
	return false
end

-- Lucky Finds scales the card / ticket / pack weights; coins take the difference (the total stays
-- the same, so nothing else turns up any less)
local function pickKind(rare: number): any
	local weights, others = {}, 0
	for _, k in Constants.KINDS do
		if k.Key ~= "Coins" and k.Key ~= "Points" then
			weights[k.Key] = k.Weight * rare
			others += k.Weight * rare
		elseif k.Key == "Points" then
			weights[k.Key] = k.Weight
			others += k.Weight
		end
	end
	weights.Coins = math.max(totalWeight - others, 1)
	local roll = rng:NextNumber() * (others + weights.Coins)
	for _, k in Constants.KINDS do
		roll -= weights[k.Key]
		if roll <= 0 then
			return k
		end
	end
	return Constants.KINDS[1]
end

local function spawnOne(player: Player, s: State, lv: Upgrades.Levels)
	local taken = {}
	for _, l in s.Live do
		taken[l.Spot] = true
	end
	local free = {}
	for i in Constants.SPOTS do
		if not taken[i] then
			table.insert(free, i)
		end
	end
	if #free == 0 then
		return
	end
	local spot = free[rng:NextInteger(1, #free)]
	local at = Constants.SPOTS[spot]
	s.NextId += 1
	local l = { Id = s.NextId, Spot = spot, Kind = pickKind(Upgrades.RareScale(lv)).Key, Pos = Vector3.new(at[1], at[2] + Constants.FLOAT, at[3]) }
	s.Live[l.Id] = l
	PickupRemote:Fire(player, { Message = "Spawn", Id = l.Id, Kind = l.Kind, Pos = l.Pos })
end

-- a random spare-able card: Standard / Selca from your bias's group (any pullable group without one)
local function randomCard(data): string?
	local artist = Albums.BiasParts(data.Inventory.Bias.Get())
	if not artist or not Albums.Pullable(artist) then
		artist = nil
	end
	local albums = if artist then Albums.PullAlbums(artist) else {}
	if #albums == 0 then
		return nil
	end
	local album = albums[rng:NextInteger(1, #albums)]
	if #album.Members == 0 then
		return nil
	end
	local member = album.Members[rng:NextInteger(1, #album.Members)]
	local rarity = Constants.CARD_RARITIES[rng:NextInteger(1, #Constants.CARD_RARITIES)]
	local id = Albums.CardId(album.Id, member.Key, rarity)
	return if Albums.Card(id) then id else nil
end

local function grab(player: Player, id: any)
	local s = states[player]
	local l = s and type(id) == "number" and s.Live[id]
	if not l then
		return
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local lv = levels(player)
	if not root or (root.Position - l.Pos).Magnitude > Upgrades.Grab(lv) + Constants.REACH or WaypointService.SinceHop(player) < Constants.HOP_GRACE then
		return -- (not close enough, or hopped right onto it: it stays for later)
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	s.Live[id] = nil
	s.Next = math.max(s.Next, os.clock() + respawnWait(lv))
	local kind = byKey[l.Kind]
	local got = { Message = "Got", Id = id, Kind = l.Kind }
	PlayerData.Batch(player, function()
		if kind.Coins then
			got.Coins = rng:NextInteger(kind.Coins[1], kind.Coins[2])
			Currencies.Data(data, "Coins").Increment(got.Coins)
		end
		if kind.Points then
			got.Points = rng:NextInteger(kind.Points[1], kind.Points[2])
			data.Inventory.CardPoints.Increment(got.Points)
		end
		if kind.Card then
			local card = randomCard(data)
			if card then
				got.Card = card
				local owned = data.Inventory.Cards.Get() or {}
				data.Inventory.Cards[card].Set((owned[card] or 0) + 1)
			else
				got.Coins = rng:NextInteger(15, 40) -- (no bias group yet: coins instead)
				Currencies.Data(data, "Coins").Increment(got.Coins)
			end
		end
		if kind.Tickets then
			got.Tickets = kind.Tickets
			Currencies.Data(data, "Tickets").Increment(kind.Tickets)
		end
		if kind.GenPacks then
			got.GenPacks = kind.GenPacks
			Currencies.Data(data, "GenPacks").Increment(kind.GenPacks)
		end
	end)
	if got.Coins then
		Analytics.Economy(player, "Source", "Coins", got.Coins, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.Binder, "Pickup")
	end
	PickupRemote:Fire(player, got)
end

local function tick(player: Player, s: State, now: number)
	-- walking keeps them coming
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		if s.LastPos and (root.Position - s.LastPos).Magnitude > 3 then
			s.Moved = now
		end
		s.LastPos = root.Position
	end
	-- in a room, on a stage, in a duel: the street's put away
	if away(player) then
		if not s.Out then
			s.Out = true
			table.clear(s.Live)
			PickupRemote:Fire(player, { Message = "Clear" })
		end
		return
	end
	s.Out = false
	local count = 0
	for _ in s.Live do
		count += 1
	end
	local lv = levels(player)
	local live = Upgrades.Finds(lv)
	if count < live and now >= s.Next and now - s.Moved < Constants.AWAY and root then
		spawnOne(player, s, lv)
		-- (the first few come quickly; after that one per RESPAWN)
		s.Next = now + (if count + 1 < live and s.NextId <= live then 0.4 else respawnWait(lv))
	end
end

function PickupService.Start()
	local function added(player: Player)
		states[player] = { Live = {}, Next = os.clock() + 8, NextId = 0, Moved = os.clock(), LastPos = nil, Out = false }
	end
	for _, p in Players:GetPlayers() do
		added(p)
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	PickupRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		if packet.Action == "Grab" then
			grab(player, packet.Id)
		elseif packet.Action == "Sync" then
			local s = states[player]
			if s then
				for _, l in s.Live do
					PickupRemote:Fire(player, { Message = "Spawn", Id = l.Id, Kind = l.Kind, Pos = l.Pos })
				end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			local now = os.clock()
			for player, s in states do
				if player.Parent then
					pcall(tick, player, s, now)
				end
			end
		end
	end)
end

return PickupService
