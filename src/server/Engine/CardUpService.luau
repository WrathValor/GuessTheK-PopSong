--| CardUpService
-- Card upgrades (Modules/Library/CardUps, Constants/CardUpConstants; design boards "110 · Card
-- upgrades" to "110g"). On AlbumRemote:
--   { Action = "CardUp", Card, Slot = 1 | 2 }
--       a card's first upgrade rolls its two kinds (free) and stops there; after that it levels
--       slot `Slot` up one for CardUps.LevelCost (card points + coins)
--   { Action = "CardReroll", Card }
--       rolls both kinds again (each slot keeps its level) for CardUps.RerollCost card points.
--       A random reward: off when the player's "RollsAllowed" is false, like packs
--   { Action = "CardMelt", Counts = { [rarity key] = copies } }
--       melts that many free spare copies of each rarity into card points (CardUps.MeltPicks:
--       stars, last copies and pinned cards never melt)
-- Reply { Message = "CardUp", Action, Ok, Text?, Card?, Value? (the saved upgrades), Was? (before
-- a reroll), Points? (melt: points gained), Copies? (melt: copies melted) }.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local CardUps = require(ReplicatedStorage.Modules.Library.CardUps)
local Constants = require(ReplicatedStorage.Constants.CardUpConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Analytics = require(script.Parent.Analytics)
local BinderService = require(script.Parent.BinderService)

local AlbumRemote = Bridgenet.ReferenceBridge("AlbumRemote")

local CardUpService = {}

local busy: { [Player]: boolean } = {}
local rng = Random.new()

local function reply(player: Player, action: string, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = "CardUp", Action = action, Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	AlbumRemote:Fire(player, packet)
end

local function owned(data, cardId: any): boolean
	return type(cardId) == "string" and Albums.Card(cardId) ~= nil and ((data.Inventory.Cards.Get() or {})[cardId] or 0) > 0
end

local function upgrade(player: Player, data, cardId: any, slot: any)
	if not owned(data, cardId) then
		return reply(player, "CardUp", false, "You don't have that card")
	end
	local slots = CardUps.Parse(data.Inventory.CardUps[cardId].Get())
	if not slots then
		-- the first upgrade: its two kinds, rolled free
		local rolled = CardUps.Roll(rng)
		local value = CardUps.Value(rolled)
		PlayerData.Batch(player, function()
			data.Inventory.CardUps[cardId].Set(value)
		end)
		Analytics.Event(player, "CardUpRolled", 1, rolled[1].Kind, rolled[2].Kind, "First")
		return reply(player, "CardUp", true, nil, { Card = cardId, Value = value, First = true })
	end
	if slot ~= 1 and slot ~= 2 then
		return reply(player, "CardUp", false, "Pick an upgrade")
	end
	local s = slots[slot]
	if s.Level >= Constants.MAX_LEVEL then
		return reply(player, "CardUp", false, "That one's maxed")
	end
	local points, coins = CardUps.LevelCost(cardId, s.Level + 1)
	if data.Inventory.CardPoints.Get() < points then
		return reply(player, "CardUp", false, "Not enough card points", { Short = "Points" })
	elseif Currencies.Data(data, "Coins").Get() < coins then
		return reply(player, "CardUp", false, "Not enough coins", { Short = "Coins", Need = coins })
	end
	s.Level += 1
	local value = CardUps.Value(slots)
	PlayerData.Batch(player, function()
		BinderService.Bank(data) -- (an Earn level changes the rate)
		data.Inventory.CardPoints.Increment(-points)
		Currencies.Data(data, "Coins").Increment(-coins)
		data.Inventory.CardUps[cardId].Set(value)
	end)
	local card = Albums.Card(cardId)
	Analytics.Economy(player, "Sink", "Coins", coins, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.Upgrade, `CardUp{card and card.Rarity.Key or ""}`)
	Analytics.Event(player, "CardUpgraded", s.Level, s.Kind, card and card.Rarity.Key or "")
	reply(player, "CardUp", true, nil, { Card = cardId, Value = value, Slot = slot })
end

local function reroll(player: Player, data, cardId: any)
	if player:GetAttribute("RollsAllowed") ~= true then
		return reply(player, "CardReroll", false, "Rerolls aren't available for your account")
	end
	if not owned(data, cardId) then
		return reply(player, "CardReroll", false, "You don't have that card")
	end
	local slots = CardUps.Parse(data.Inventory.CardUps[cardId].Get())
	if not slots then
		return reply(player, "CardReroll", false, "Upgrade it once first")
	end
	local points = CardUps.RerollCost(cardId)
	if data.Inventory.CardPoints.Get() < points then
		return reply(player, "CardReroll", false, "Not enough card points", { Short = "Points" })
	end
	local was = CardUps.Value(slots)
	local rolled = CardUps.Roll(rng, slots)
	local value = CardUps.Value(rolled)
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		data.Inventory.CardPoints.Increment(-points)
		data.Inventory.CardUps[cardId].Set(value)
	end)
	Analytics.Event(player, "CardUpRolled", points, rolled[1].Kind, rolled[2].Kind, "Reroll")
	reply(player, "CardReroll", true, nil, { Card = cardId, Value = value, Was = was })
end

local function melt(player: Player, data, counts: any)
	local cards = data.Inventory.Cards.Get() or {}
	local picks, points, copies = CardUps.MeltPicks(cards, data.Inventory.Pins.Get(), counts)
	if copies < 1 then
		return reply(player, "CardMelt", false, "Pick some spares to melt")
	end
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		for id, n in picks do
			data.Inventory.Cards[id].Set((cards[id] or 0) - n)
		end
		data.Inventory.CardPoints.Increment(points)
	end)
	Analytics.Event(player, "CardsMelted", copies, tostring(points))
	reply(player, "CardMelt", true, nil, { Points = points, Copies = copies })
end

function CardUpService.Start()
	AlbumRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" or busy[player] then
			return
		end
		local action = packet.Action
		if action ~= "CardUp" and action ~= "CardReroll" and action ~= "CardMelt" then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return reply(player, action, false, "Your data hasn't loaded yet")
		end
		busy[player] = true
		local ok, err = pcall(function()
			if action == "CardUp" then
				upgrade(player, data, packet.Card, packet.Slot)
			elseif action == "CardReroll" then
				reroll(player, data, packet.Card)
			else
				melt(player, data, packet.Counts)
			end
		end)
		busy[player] = nil
		if not ok then
			warn(`[CardUpService] {action} failed for {player.Name}: {err}`)
			reply(player, action, false, "Something went wrong, try again")
		end
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return CardUpService
