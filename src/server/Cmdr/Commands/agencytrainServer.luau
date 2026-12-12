local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AgencyStats = require(ReplicatedStorage.Modules.Library.AgencyStats)
local Constants = require(ReplicatedStorage.Constants.AgencyConstants)
return function(_, players)
	return CmdrUtil.Each(players, function(_, data)
		local agency = data.Agency
		if agency.Name.Get() == "" then
			return "no agency yet"
		end
		local n = 0
		for id in agency.Idols.Get() or {} do
			local card = Albums.Card(id)
			if card then
				local progress = AgencyStats.Progress(card, agency.Train[id].Get())
				local need = math.ceil(AgencyStats.Cap(card) * (Constants.DEBUT_SHARE - progress))
				if need > 0 then
					agency.Train[id].Set((AgencyStats.AddStat(card, agency.Train[id].Get(), Constants.TRAIN_STAT, need)))
				end
				n += 1
			end
		end
		return `{n} idol{if n == 1 then "" else "s"} ready to debut`
	end)
end
