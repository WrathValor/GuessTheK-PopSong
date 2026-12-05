--| HUD: the card button
-- Design board "97a · Lobby · cards first, Play beside": the lobby's big bottom-centre button is
-- about cards now (open a pack, collect the binder, open the binder; HUDController fills it), and
-- PLAY sits beside it, smaller. Run once in Studio Edit mode from the command bar, then save:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.HUDController.BuildCardCta
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Apply(game.ReplicatedStorage.Assets.ClientGui.Interface.HUD); c:Destroy()
-- Safe to run again (it rebuilds CardCta). Makes, in HUD.Menu:
--   CardCta (TextButton, cloned from QuickPlay's look: stripes, outline, corners) › Label (the
--   action, "OPEN PACK") + Sub (the detail, "3 packs waiting") + PadIcon; CardCtaShadow
-- and moves QuickPlay (PLAY) and its shadow to the right of it. The two together are as wide as
-- the level bar (CARD + GAP + PLAY = 360).

local Build = {}

local C = Color3.fromHex
local INK = C("1E1B2E")
local YELLOW = C("FFE07A")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local LEFT = 460 -- the level bar's left edge (design px)
local CARD = 244
local GAP = 12
local PLAY = 104
local HEIGHT = 56

function Build.Apply(hud: Frame)
	local menu = hud:FindFirstChild("Menu") :: Frame
	local quick = menu:FindFirstChild("QuickPlay") :: TextButton
	local quickShadow = menu:FindFirstChild("QuickPlayShadow") :: Frame
	assert(quick and quickShadow, "BuildCardCta: HUD.Menu.QuickPlay missing")
	for _, name in { "CardCta", "CardCtaShadow" } do
		local old = menu:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local y = quick.Position.Y.Offset

	-- PLAY: smaller, on the right
	local playX = LEFT + CARD + GAP + PLAY / 2
	quick.Size = UDim2.fromOffset(PLAY, HEIGHT)
	quick.Position = UDim2.fromOffset(playX, y)
	quick.Label.TextSize = 24
	local pad = quick:FindFirstChild("PadIcon")
	if pad then
		pad.Position = UDim2.fromOffset(4, 4) -- (a corner badge: the button's too narrow for it beside the word)
		pad.Size = UDim2.fromOffset(26, 26)
	end
	quickShadow.Size = UDim2.fromOffset(PLAY, HEIGHT)
	quickShadow.Position = UDim2.fromOffset(playX - PLAY / 2 + 6, y - HEIGHT / 2 + 6)

	-- the card button: QuickPlay's look in yellow, two lines of words
	local cardX = LEFT + CARD / 2
	local cta = quick:Clone()
	cta.Name = "CardCta"
	cta.Size = UDim2.fromOffset(CARD, HEIGHT)
	cta.Position = UDim2.fromOffset(cardX, y)
	cta.BackgroundColor3 = YELLOW
	local stripes = cta:FindFirstChild("Stripes")
	if stripes then
		stripes.ImageTransparency = math.max(stripes.ImageTransparency, 0.6)
	end
	local label = cta.Label
	for _, child in label:GetChildren() do
		child:Destroy() -- (QuickPlay's white text gradient and outline: this one is ink on yellow)
	end
	label.FontFace = HEAD
	label.TextSize = 22
	label.TextColor3 = INK
	label.Text = "OPEN PACK"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 7)
	label.Size = UDim2.new(1, -24, 0, 26)
	label.TextScaled = false
	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.AnchorPoint = Vector2.new(0.5, 0)
	sub.Position = UDim2.new(0.5, 0, 0, 32)
	sub.Size = UDim2.new(1, -24, 0, 16)
	sub.BackgroundTransparency = 1
	sub.FontFace = BODY
	sub.TextSize = 14
	sub.TextColor3 = INK
	sub.TextTransparency = 0.15
	sub.Text = "3 packs waiting"
	sub.ZIndex = label.ZIndex
	sub.Parent = cta
	local ctaPad = cta:FindFirstChild("PadIcon")
	if ctaPad then
		ctaPad.Position = UDim2.fromOffset(4, 4)
		ctaPad.Size = UDim2.fromOffset(26, 26)
	end
	-- (the shadow goes in first: at the same ZIndex, whichever is parented later draws on top)
	local shadow = quickShadow:Clone()
	shadow.Name = "CardCtaShadow"
	shadow.Size = UDim2.fromOffset(CARD, HEIGHT)
	shadow.Position = UDim2.fromOffset(cardX - CARD / 2 + 6, y - HEIGHT / 2 + 6)
	shadow.Parent = menu
	cta.Parent = menu
	return cta
end

return Build
