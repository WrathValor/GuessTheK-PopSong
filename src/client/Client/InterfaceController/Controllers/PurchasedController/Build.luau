--| PurchasedController / Build
-- Studio-only additions to the purchase reveal (Interface.Frames.Purchased, built by hand). Run
-- once in Edit mode from the command bar, then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.PurchasedController.Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).GiftPhotocard(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Purchased); c:Destroy()
-- Safe to run again (it replaces what it made).
--   GiftPhotocard(purchased)  a hidden binder photocard (Modules/UI/Photocard + CardDecor's rarity
--                             looks) in the reveal card's art (Items.CardTemplate.Inner.Face.Art),
--                             for a photocard gift (GiftInbox "Card"): the controller paints and
--                             shows it in place of the art's picture

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)

local Build = {}

local CARD_W, CARD_H = 104, 139 -- (the art box is 144 × 150: the card sits centred in it)

function Build.GiftPhotocard(purchased: Instance)
	local art = purchased:FindFirstChild("Items")
		and purchased.Items:FindFirstChild("CardTemplate")
		and purchased.Items.CardTemplate.Inner.Face.Art
	assert(art, "GiftPhotocard: Purchased.Items.CardTemplate.Inner.Face.Art not found")
	local old = art:FindFirstChild("Photocard")
	if old then
		old:Destroy()
	end
	local w, h = art.Size.X.Offset, art.Size.Y.Offset
	local card = Photocard.Build(art, "Photocard", CARD_W, CARD_H)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromOffset(w / 2, h / 2)
	card.Visible = false
	CardDecor.Build(card, card.Face, card.Face.Photo) -- the rarity looks (a One of One's rim, seal, …)
	return card
end

return Build
