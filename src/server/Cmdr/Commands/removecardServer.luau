local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local SerialService = require(ServerScriptService.Engine.SerialService)
return function(_, players, cardId)
	local card = Albums.Card(cardId)
	if not card then
		return `no card {cardId}`
	end
	return CmdrUtil.Each(players, function(player, data)
		local inv = data.Inventory
		local copies = inv.Cards[cardId].Get() or 0
		inv.Cards.Remove(cardId)
		inv.CardDates.Remove(cardId)
		inv.Serials.Remove(cardId)
		inv.SerialsPending.Remove(cardId)
		local pins = Albums.Pins(inv.Pins.Get())
		local at = table.find(pins, cardId)
		if at then
			table.remove(pins, at)
			inv.Pins.Set(Albums.PinValue(pins))
		end
		local note = `removed {copies} cop{if copies == 1 then "y" else "ies"}`
		if card.Rarity.Key == "oneofone" then
			note ..= if SerialService.Release(cardId, player) then ", One of One unclaimed again" else " (the One of One wasn't theirs)"
		end
		return note
	end)
end
