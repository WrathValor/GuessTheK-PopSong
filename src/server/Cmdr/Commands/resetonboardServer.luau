local ServerScriptService = game:GetService("ServerScriptService")
local CmdrUtil = require(ServerScriptService.Cmdr.CmdrUtil)
return function(_, players)
	return CmdrUtil.Each(players, function(_, data)
		local before = `step: "{data.Settings.Onboard.Get()}", tutorial: {data.Settings.TutorialDone.Get()}, rewards: {data.Rewards.Claimed.Has("Onboard")}, gift: {data.Rewards.Claimed.Has("OnboardGift")}`
		data.Settings.Onboard.Set("")
		data.Settings.TutorialDone.Set(false)
		for _, key in { "Onboard", "OnboardGift", "OnboardSkipTicket", "FirstAlbum", "Stamp_Guess", "Stamp_Packs", "Stamp_Binder", "Stamp_Stages", "Stamp_Play", "Stamp_Encore", "Stamp_Rooms", "RoomGift", "Stamp_Events" } do
			if data.Rewards.Claimed.Has(key) then
				data.Rewards.Claimed.Remove(key)
			end
		end
		-- (no bias + the free first pack unused, so the Packs stop runs the full first pack again:
		-- pick a group, open its pack, pick a bias)
		data.Inventory.Bias.Set("")
		return `{before} → reset (bias and first pack cleared too)`
	end)
end
