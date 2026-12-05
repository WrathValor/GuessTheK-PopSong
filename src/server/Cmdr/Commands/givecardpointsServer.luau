local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
return function(_, players, points)
	points = math.max(0, points)
	return CmdrUtil.Each(players, function(_, data)
		data.Inventory.CardPoints.Set(points)
		return `card points set to {points}`
	end)
end
