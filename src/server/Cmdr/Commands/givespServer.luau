local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local SeasonService = require(ServerScriptService.Engine.SeasonService)
return function(_, players, amount, mode)
	mode = if mode and mode:lower() == "encore" then "Encore" else "Duel"
	local rank = SeasonConstants.RANKS[mode]
	return CmdrUtil.Each(players, function(player, data)
		local sp = math.max(0, data.Season[rank.Field].Get() + amount)
		SeasonService.SetSP(player, sp, mode)
		return `{sp} {mode} SP ({SeasonConstants.TierOf(sp).Label})`
	end)
end
