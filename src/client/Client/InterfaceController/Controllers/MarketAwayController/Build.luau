--| Market away pop-up UI builder
-- Builds Interface.Frames.MarketAway from the design board "67b · Market · Away pop-up + ended
-- toast": a scrim and one card: WHILE YOU WERE AWAY and how long you were gone (Sub), what your
-- pinned cards earned while you were away (Binder: pin, label, detail line, +coins), your Market
-- listings (MarketHeading, up to 3 cards: Slot1–3 with the card, its Name and a SOLD · +coins /
-- ENDED · in binder Tag, and a "+N more" line), the yellow Collect bar (coin + "12,240 to
-- collect"), then SEE MY LISTINGS (OPEN BINDER with no listings) / COLLECT ALL.
-- The controller shows the sections there's news for and stacks them (the panel's height follows).
-- Run once in Edit (an existing one is replaced):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("MarketAwayController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Build(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
-- MarketAwayController finds everything by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local PIN_ICON = "rbxassetid://103300285748511" -- a red pushpin (assets/UI/HUD/Pin.png)
local WISH_ICON = "rbxassetid://128561196101904" -- a pink heart (assets/UI/HUD/Wishlist.png)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PINK = C("FF9EC4")
local MUTED = C("6B6480")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local Build = {}
Build.SLOTS = 3

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(p: Instance, r: number | UDim)
	new("UICorner", { CornerRadius = if typeof(r) == "UDim" then r else UDim.new(0, r :: number) }, p)
end

local function stroke(p: Instance, t: number)
	new("UIStroke", { Color = INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a chunky button with a hard shadow (<name>Shadow); centre-anchored for ButtonScale
local function button(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, label: string): TextButton
	local shadow = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + 3, y + 3), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(shadow, 12)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, AutoButtonColor = false, FontFace = HEAD, TextSize = 16, TextColor3 = INK, Text = label }, parent)
	corner(b, 12)
	stroke(b, 3)
	return b
end

function Build.Build(frames: Instance)
	local old = frames:FindFirstChild("MarketAway")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "MarketAway", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local scrim = new("Frame", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = INK, BackgroundTransparency = 0.4, BorderSizePixel = 0 }, root)
	scrim.Active = true

	local W, H = 620, 440
	local x, y = 640 - W / 2, 360 - H / 2
	local shadow = new("Frame", { Name = "PanelShadow", Position = UDim2.fromOffset(x + 8, y + 8), Size = UDim2.fromOffset(W, H), BackgroundColor3 = INK, BorderSizePixel = 0 }, root)
	corner(shadow, 24)
	local panel = new("Frame", { Name = "Panel", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(W, H), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, root)
	corner(panel, 22)
	stroke(panel, 4)

	text(panel, "Title", { Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(W, 32), TextSize = 26, Text = "WHILE YOU WERE AWAY" })
	text(panel, "Sub", { Position = UDim2.fromOffset(0, 56), Size = UDim2.fromOffset(W, 18), FontFace = BODY_BOLD, TextSize = 14, TextColor3 = MUTED, Text = "You were gone 5h 12m" })

	-- what your pins earned while you were away
	local bx, bw0, bh = 28, W - 56, 64
	local bs = new("Frame", { Name = "BinderShadow", Position = UDim2.fromOffset(bx + 4, 88 + 4), Size = UDim2.fromOffset(bw0, bh), BackgroundColor3 = INK, BorderSizePixel = 0 }, panel)
	corner(bs, 14)
	local binder = new("Frame", { Name = "Binder", Position = UDim2.fromOffset(bx, 88), Size = UDim2.fromOffset(bw0, bh), BackgroundColor3 = WHITE }, panel)
	corner(binder, 14)
	stroke(binder, 3)
	local box = new("Frame", { Name = "IconBox", Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = YELLOW }, binder)
	corner(box, 10)
	stroke(box, 2)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Image = PIN_ICON, ScaleType = Enum.ScaleType.Fit }, box)
	text(binder, "Label", { Position = UDim2.fromOffset(66, 12), Size = UDim2.fromOffset(300, 20), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Text = "YOUR PINS EARNED" })
	text(binder, "Detail", { Position = UDim2.fromOffset(66, 33), Size = UDim2.fromOffset(340, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "3 pinned · 412 an hour · half rate while away" })
	local earned = new("Frame", { Name = "Earned", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1 }, binder)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, earned)
	new("ImageLabel", { Name = "Coin", LayoutOrder = 1, Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Image = Currencies.Coins.Icon, ScaleType = Enum.ScaleType.Fit }, earned)
	text(earned, "Amount", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, TextSize = 24, Text = "+1,240" })

	text(panel, "MarketHeading", { Position = UDim2.fromOffset(28, 166), Size = UDim2.fromOffset(W - 56, 18), TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "YOUR MARKET LISTINGS" })

	-- up to 3 cards, centred by the controller (each slot 114 wide)
	local cards = new("Frame", { Name = "Cards", Position = UDim2.fromOffset(0, 88), Size = UDim2.fromOffset(W, 186), BackgroundTransparency = 1 }, panel)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, cards)
	for i = 1, Build.SLOTS do
		local slot = new("Frame", { Name = `Slot{i}`, LayoutOrder = i, Size = UDim2.fromOffset(124, 186), BackgroundTransparency = 1 }, cards)
		local pc = Photocard.Build(slot, "Card", 100, 134)
		pc.Position = UDim2.fromOffset(12, 0)
		pc:SetAttribute("CardFx", "Tile")
		CardDecor.Build(pc, pc.Face, pc.Face.Photo)
		text(slot, "Name", { Position = UDim2.fromOffset(0, 138), Size = UDim2.fromOffset(124, 18), TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Member" })
		local t = text(slot, "Tag", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(62, 160), Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, BackgroundColor3 = PINK, FontFace = BODY, TextSize = 12, Text = "SOLD · +5,850" })
		corner(t, 8)
		stroke(t, 2)
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, t)
	end
	text(panel, "More", { Position = UDim2.fromOffset(0, 276), Size = UDim2.fromOffset(W, 16), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = "+2 more in My listings", Visible = false })

	-- the coins waiting
	local bar = new("Frame", { Name = "Collect", Position = UDim2.fromOffset(28, 298), Size = UDim2.fromOffset(W - 56, 52), BackgroundColor3 = YELLOW }, panel)
	corner(bar, 14)
	stroke(bar, 3)
	local inner = new("Frame", { Name = "Inner", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1 }, bar)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, inner)
	new("ImageLabel", { Name = "Coin", LayoutOrder = 1, Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Image = Currencies.Coins.Icon, ScaleType = Enum.ScaleType.Fit }, inner)
	text(inner, "Amount", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, TextSize = 22, Text = "12,240 to collect" })

	local bw = (W - 56 - 14) / 2
	button(panel, "SeeListings", 28, H - 28 - 52, bw, 52, WHITE, "SEE MY LISTINGS")
	button(panel, "CollectAll", 28 + bw + 14, H - 28 - 52, bw, 52, MINT, "COLLECT ALL")

	root.Parent = frames
	Build.Wish(frames)
	return root
end

-- The Wishlist row (design board "113 · Wishlist", C): "YOUR WISHLIST · 3 cards you want were
-- listed" with VIEW (the Market's Wishlist tab), a copy of the Binder row with the heart icon.
-- Added to a built pop-up (safe to run again):
--   require(c).Wish(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames)
function Build.Wish(frames: Instance)
	local panel = frames.MarketAway.Panel
	for _, n in { "Wish", "WishShadow" } do
		local o = panel:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	local shadow = panel.BinderShadow:Clone()
	shadow.Name = "WishShadow"
	shadow.Visible = false
	shadow.Parent = panel
	local row = panel.Binder:Clone()
	row.Name = "Wish"
	row.Visible = false
	row.IconBox.BackgroundColor3 = C("B9A6FF")
	row.IconBox.Icon.Image = WISH_ICON
	row.Label.Text = "YOUR WISHLIST"
	row.Detail.Text = "3 cards you want were listed"
	row.Earned:Destroy()
	local view = button(row, "View", row.Size.X.Offset - 16 - 96, 13, 96, 38, MINT, "VIEW")
	view.ZIndex = 2 -- (above its shadow: same-ZIndex siblings can swap order when cloned)
	row.Label.Size = UDim2.fromOffset(row.Size.X.Offset - 66 - 124, 20)
	row.Detail.Size = UDim2.fromOffset(row.Size.X.Offset - 66 - 124, 18)
	row.Parent = panel
	return row
end

-- The Next row (design board "123 · While you wait"): the top thing to do now
-- (Modules/UI/WaitList), e.g. "NEXT · J-HOPE is back" with COLLECT. A copy of the Wish row.
-- Added to a built pop-up (safe to run again):
--   require(c).Next(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames)
function Build.Next(frames: Instance)
	local panel = frames.MarketAway.Panel
	for _, n in { "Next", "NextShadow" } do
		local o = panel:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	local shadow = panel.WishShadow:Clone()
	shadow.Name = "NextShadow"
	shadow.Parent = panel
	local row = panel.Wish:Clone()
	row.Name = "Next"
	row.IconBox.BackgroundColor3 = MINT
	row.IconBox.Icon.Image = ""
	row.Label.Text = "NEXT · J-HOPE IS BACK"
	row.Detail.Text = "from a schedule · +180"
	row.View.Text = "COLLECT"
	row.View.Name = "Go"
	row.ViewShadow.Name = "GoShadow"
	row.Parent = panel
	return row
end

return Build
