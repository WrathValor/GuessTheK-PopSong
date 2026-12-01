local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
return function(_, players, hours)
	return CmdrUtil.Each(players, function(_, data)
		local at = data.Rewards.BinderAt.Get()
		data.Rewards.BinderAt.Set(math.max(0, at - math.floor(hours * 3600)))
		return `binder clock back {hours} h`
	end)
end
