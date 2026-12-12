local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
local Schedules = require(ReplicatedStorage.Modules.Library.Schedules)
return function(_, players)
	return CmdrUtil.Each(players, function(_, data)
		local n = 0
		for key, text in data.Inventory.Schedules.Get() or {} do
			local e = Schedules.Decode(text)
			if e then
				e.Ends = os.time() - 1
				data.Inventory.Schedules[key].Set(Schedules.Encode(e))
				n += 1
			end
		end
		return `{n} schedule{if n == 1 then "" else "s"} finished`
	end)
end
