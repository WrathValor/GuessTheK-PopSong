--| AchievementService
-- Pays achievement claims (Modules/Library/Achievements, Constants/AchievementConstants; design
-- boards "105 · Binder · Achievements", "105b", "105c"). Progress is never stored: a claim is
-- checked against what the player owns and their lifetime counters right now, then saved as
-- claimed (Inventory.AchieveTiers: a track's next tier; Inventory.Achieved: a group
-- achievement) so it can't pay twice. Each claim pays its Coins and adds its Points to
-- Statistics.AchievePoints. The client works out what's ready itself (the Binder's red dot and
-- the HUD toast), so nothing is pushed.
--
-- BinderRemote request: { Action = "Claim", Id = "T:PackOpener" | "A:<album id>" | … }
-- Reply:                { Message = "Binder", Action = "Claim", Ok, Text?, Id, Tier?, Coins, Points }
--                       (Tier: the track tier just claimed)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Achievements = require(ReplicatedStorage.Modules.Library.Achievements)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Analytics = require(script.Parent.Analytics)

local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")

local AchievementService = {}

local busy: { [Player]: boolean } = {}

local function reply(player: Player, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = "Binder", Action = "Claim", Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	BinderRemote:Fire(player, packet)
end

local function claim(player: Player, data, id: string)
	local ctx = Achievements.Context(data)
	local coins, points = Achievements.Payout(id, ctx)
	if not coins then
		return reply(player, false, "Not ready to claim yet", { Id = id })
	end
	local isTrack = string.sub(id, 1, 2) == "T:"
	local trackId = string.sub(id, 3)
	local tier = if isTrack then (ctx.Claimed.Tiers[trackId] or 0) + 1 else nil
	PlayerData.Batch(player, function()
		if isTrack then
			data.Inventory.AchieveTiers[trackId].Set(tier)
		else
			data.Inventory.Achieved.Add(id)
		end
		if coins > 0 then
			Currencies.Data(data, "Coins").Increment(coins)
		end
		data.Statistics.AchievePoints.Increment(points or 0)
	end)
	local def = Achievements.Get(id)
	if coins > 0 then
		Analytics.Economy(player, "Source", "Coins", coins, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.Achievement, if isTrack then `{id}:{tier}` else id)
	end
	Analytics.Event(player, "AchievementClaimed", points or 0, if isTrack then `{id}:{tier}` else id, if isTrack then "Track" else (def and def.Kind))
	reply(player, true, nil, { Id = id, Tier = tier, Coins = coins, Points = points })
end

function AchievementService.Start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	BinderRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" or packet.Action ~= "Claim" or type(packet.Id) ~= "string" or #packet.Id > 80 or busy[player] then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return
		end
		busy[player] = true
		local ok, err = pcall(claim, player, data, packet.Id)
		busy[player] = nil
		if not ok then
			warn(`[AchievementService] claim {packet.Id} failed for {player.Name}: {err}`)
			reply(player, false, "Something went wrong, try again", { Id = packet.Id })
		end
	end)
end

return AchievementService
