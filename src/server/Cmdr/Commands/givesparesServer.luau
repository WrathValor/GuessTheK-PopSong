local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
return function(_, players, group, rarity, copies)
	local r = Albums.Rarity(rarity)
	if not r or r.Serial then
		return `rarity must be standard, selca, store or luckydraw`
	end
	local albums = Albums.PullAlbums(group)
	if #albums == 0 then
		return `no group {group}`
	end
	copies = math.clamp(copies, 0, AlbumConstants.RAINBOW_COPIES)
	return CmdrUtil.Each(players, function(_, data)
		local n = 0
		for _, album in albums do
			for _, member in album.Members do
				local id = Albums.CardId(album.Id, member.Key, rarity)
				if copies == 0 then
					data.Inventory.Cards.Remove(id)
				else
					data.Inventory.Cards[id].Set(copies)
					if (data.Inventory.CardDates[id].Get() or 0) == 0 then
						data.Inventory.CardDates[id].Set(os.time())
					end
				end
				n += 1
			end
		end
		return `{n} {group} {r.Name} cards set to {copies}`
	end)
end
