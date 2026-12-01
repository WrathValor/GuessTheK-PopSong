--| GameTypes
-- Cmdr argument types for the testing commands (autocomplete on the client):
--   shopStage / shopMic / shopSet / shopPass – ShopCatalog ids ("all" for every one)
--   song / pack                              – CmdrKeys ("all" for every song / pack)
--   soloTheme                                – Themes ids (All, 2010s, Gen4, Pack…)
--   giftKind                                 – what the gift command sends (Coins … Card)
--   giftSet / giftStage / giftMic / giftStyle / giftCard – one item of that kind (no "all")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

return function(registry)
	local CmdrKeys = require(ReplicatedStorage.Modules.CmdrKeys)
	local Util = registry.Cmdr.Util

	local function with(list: { string }, ...: string): { string }
		local out = table.clone(list)
		for _, extra in { ... } do
			table.insert(out, 1, extra)
		end
		return out
	end

	registry:RegisterType("shopStage", Util.MakeEnumType("Stage", with(CmdrKeys.StageIds(), "all")))
	registry:RegisterType("shopMic", Util.MakeEnumType("Mic", with(CmdrKeys.MicIds(), "all")))
	registry:RegisterType("shopSet", Util.MakeEnumType("Set", with(CmdrKeys.SetIds(), "all")))
	registry:RegisterType("shopPass", Util.MakeEnumType("Pass", CmdrKeys.PassIds()))
	registry:RegisterType("song", Util.MakeEnumType("Song", with(CmdrKeys.SongKeys(), "all")))
	registry:RegisterType("pack", Util.MakeEnumType("Pack", with(CmdrKeys.PackKeys(), "all")))
	registry:RegisterType("soloTheme", Util.MakeEnumType("SoloTheme", CmdrKeys.ThemeIds()))
	registry:RegisterType("giftKind", Util.MakeEnumType("GiftKind", { "Coins", "Tickets", "Set", "Stage", "Mic", "StyleSet", "Banner", "Photocard", "Pass", "Card" }))
	registry:RegisterType("giftSet", Util.MakeEnumType("Set", CmdrKeys.SetIds()))
	registry:RegisterType("giftStage", Util.MakeEnumType("Stage", CmdrKeys.StageIds()))
	registry:RegisterType("giftMic", Util.MakeEnumType("Mic", CmdrKeys.MicIds()))
	registry:RegisterType("giftStyle", Util.MakeEnumType("Style", CmdrKeys.StyleIds()))
	registry:RegisterType("giftCard", Util.MakeEnumType("Card", CmdrKeys.CardIds()))
end
