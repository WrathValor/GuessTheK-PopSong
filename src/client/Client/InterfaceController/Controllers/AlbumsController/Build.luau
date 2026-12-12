--| Albums UI builder
-- Builds Interface.Frames.Albums: the K-POPPED! photocard screens, all full-screen (design boards
-- "2 · Pick your bias", "16–20 · Pull v2" and "22–25 · Packs"). Run once in Studio Edit mode from the command bar,
-- then save the place:
--   require(game.StarterPlayer.StarterPlayerScripts.Client.InterfaceController.Controllers.AlbumsController.Build).Build(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames)
-- Safe to run again: it replaces the old frame.
-- AlbumsController finds everything by name and fills lists by cloning the hidden Template rows.
--
-- One full-screen frame, pages over a shared dark backdrop:
--   Bias   pick a group, then a member
--   Quick / Offer  a new player's quick pick (Build.QuickBias, board 98b)
--   Shop   the Packs page: free packs (pick a gen, Open / Open all, the refill clock), gen packs,
--          group packs (a row of group sleeves, photo when the group has PackArt), ×1/×5/×10,
--          the odds sheet
--   Pull   the stage: the sleeve, the fan of card backs, one card at a time with the tray and
--          the binder-page tag, the rare moment, the summary
--          (Build.RevealFx(Frames.Albums.Pull) adds just the rare reveals' pieces)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local YELLOW = C("FFE07A")
local RED = C("FF5A4E")
local PINK = C("FF9EC4")
local BLUE = C("9ED8F5")
local LILAC = C("DCD3FF")
local PURPLE = C("B9A6FF")
local MUTED = C("5C566B")
local NIGHT = C("2A2340")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local Currencies = require(game:GetService("ReplicatedStorage").Constants.Currencies)
local CardDecor = require(game:GetService("ReplicatedStorage").Modules.UI.CardDecor)
local Photocard = require(game:GetService("ReplicatedStorage").Modules.UI.Photocard)
local COIN = Currencies.Coins.Icon
local TICKET = Currencies.Tickets.Icon
local POINTS = require(game:GetService("ReplicatedStorage").Constants.CardUpConstants).POINTS_ICON

-- text on the dark backdrop
local DIM = 0.35 -- TextTransparency for quiet cream text
local SELL_ALL_W = 200 -- the summary's Sell all pill (AlbumsController centres the row by these widths)

local Build = {}

-- [[ Helpers ]]

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end
local function corner(p: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end
local function stroke(p: Instance, t: number, colour: Color3?, transparency: number?)
	new("UIStroke", { Color = colour or INK, Thickness = t, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end
local function pad(p: Instance, l: number, r: number?, t: number?, b: number?)
	new("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingRight = UDim.new(0, r or l), PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0) }, p)
end
local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end
-- quiet cream text on the backdrop
local function soft(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { TextColor3 = CREAM, TextTransparency = DIM, FontFace = BODY_BOLD, TextSize = 14 }
	for k, v in props do
		base[k] = v
	end
	return text(parent, name, base)
end
local function chip(parent: Instance, name: string, label: string, colour: Color3, size: number, props: { [string]: any }?): TextLabel
	local base = {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size + 8),
		BackgroundTransparency = 0,
		BackgroundColor3 = colour,
		FontFace = BODY,
		TextSize = size,
		Text = label,
		TextXAlignment = Enum.TextXAlignment.Center,
	}
	for k, v in props or {} do
		base[k] = v
	end
	local c = text(parent, name, base)
	corner(c, 7)
	stroke(c, 2)
	pad(c, 7)
	return c
end
-- a see-through pill on the backdrop ("Skip", "Sell 25", the coin balance)
local function ghost(parent: Instance, name: string, label: string, size: number, props: { [string]: any }?): TextButton
	local base = {
		Name = name,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, size + 18),
		BackgroundColor3 = CREAM,
		BackgroundTransparency = 0.9,
		FontFace = BODY,
		TextSize = size,
		TextColor3 = CREAM,
		Text = label,
		AutoButtonColor = false,
	}
	for k, v in props or {} do
		base[k] = v
	end
	local b = new("TextButton", base, parent)
	corner(b, 12)
	stroke(b, 2, CREAM, 0.75)
	pad(b, 16)
	return b
end
-- forward: the summary's Sell all pill + the "best 10 of 50" note (Build.SummaryRow)
local summaryRow: (summary: Instance) -> ()
-- a centre-anchored button with a hard shadow. With an icon: a row of Label + Icon + Amount.
local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, colour: Color3, label: string, size: number, icon: string?, drop: number?): TextButton
	local d = drop or 4
	if d > 0 then
		local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + d, cy + d), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK }, parent)
		corner(s, 14)
	end
	local b = new("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = colour,
		FontFace = HEAD,
		TextSize = size,
		TextColor3 = INK,
		Text = if icon then "" else label,
		AutoButtonColor = false,
		ZIndex = 2,
	}, parent)
	corner(b, 14)
	stroke(b, 4)
	if icon then
		local row = new("Frame", { Name = "Row", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, b)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
		text(row, "Label", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, h), FontFace = HEAD, TextSize = size, Text = label, LayoutOrder = 1, ZIndex = 2 })
		new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(size + 6, size + 6), BackgroundTransparency = 1, Image = icon, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 2, ZIndex = 2 }, row)
		text(row, "Amount", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, h), FontFace = HEAD, TextSize = size, Text = "0", LayoutOrder = 3, ZIndex = 2 })
	end
	return b
end
-- the pink Bias button (design board "55 · Bias button"): left of ×1 / ×5 / ×10, opens the
-- Bias page, where you see your bias and can change it
local function biasButton(cluster: Instance): TextButton
	local b = new("TextButton", {
		Name = "Bias",
		LayoutOrder = -3,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38),
		BackgroundColor3 = PINK,
		FontFace = BODY,
		TextSize = 15,
		TextColor3 = INK,
		Text = "Bias",
		AutoButtonColor = false,
	}, cluster)
	corner(b, 12)
	stroke(b, 3, INK)
	pad(b, 18)
	return b
end

local function closeButton(parent: Instance, cx: number, cy: number): TextButton
	return button(parent, "Close", cx, cy, 46, 46, RED, "X", 20, nil, 3)
end
-- coins (and tickets) at the top right
local function balance(parent: Instance, rightX: number, y: number, withTickets: boolean)
	local row = new("Frame", { Name = "Balance", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(rightX, y), Size = UDim2.fromOffset(320, 38), BackgroundTransparency = 1 }, parent)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	for i, spec in { { "Tickets", TICKET }, { "Coins", COIN } } do
		if spec[1] == "Tickets" and not withTickets then
			continue
		end
		local c = new("Frame", { Name = spec[1], AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, LayoutOrder = i }, row)
		corner(c, 12)
		stroke(c, 2, CREAM, 0.75)
		pad(c, 10, 14)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, c)
		new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = spec[2], ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, c)
		text(c, "Amount", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), TextSize = 16, TextColor3 = CREAM, Text = "0", LayoutOrder = 2 })
	end
end
-- the grey silhouette that stands in for idol art until the art batch lands
local function silhouette(parent: Instance, scale: number, z: number)
	local s = new("Frame", { Name = "Silhouette", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(200 * scale, 240 * scale), BackgroundTransparency = 1, ZIndex = z }, parent)
	local head = new("Frame", { Name = "Head", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44 * scale), Size = UDim2.fromOffset(96 * scale, 96 * scale), BackgroundColor3 = INK, BackgroundTransparency = 0.84, ZIndex = z }, s)
	corner(head, 999)
	local body = new("Frame", { Name = "Body", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 148 * scale), Size = UDim2.fromOffset(172 * scale, 92 * scale), BackgroundColor3 = INK, BackgroundTransparency = 0.84, ZIndex = z }, s)
	corner(body, math.floor(46 * scale))
end
local function setZ(root: Instance, z: number)
	if root:IsA("GuiObject") then
		root.ZIndex = z
	end
	for _, d in root:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex = z
		end
	end
end

-- The Unopened box's rows (Shop.Side.Unopened): pack tickets (a 1-card free pack each) and
-- gen packs bought with Robux (a whole gen pack each, Currencies.GenPacks; 26 Nov 2026). Safe to
-- run again on a built frame: it rebuilds just the two rows.
function Build.UnopenedRows(unopened: Instance)
	for _, name in { "Tickets", "GenPacks" } do
		local old = unopened:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	for i, spec in { { "Tickets", "Pack tickets ×25", LILAC }, { "GenPacks", "Gen packs ×5", YELLOW } } do
		local r = new("Frame", { Name = spec[1], Position = UDim2.fromOffset(12, 68 + (i - 1) * 64), Size = UDim2.fromOffset(292, 56), BackgroundColor3 = CREAM, BackgroundTransparency = 0.94 }, unopened)
		corner(r, 14)
		stroke(r, 2, CREAM, 0.86)
		text(r, "Label", { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(180, 56), TextSize = 14, TextColor3 = CREAM, Text = spec[2] })
		button(r, "Open", 236, 28, 88, 34, spec[3], "OPEN", 13, nil, 3)
	end
end

-- A red count after the Unopened box's title (Shop.Side.Unopened.Count): how many unopened
-- packs you have (AlbumsController; hidden at 0). Safe to run again:
--   Build.UnopenedCount(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Shop.Side.Unopened)
function Build.UnopenedCount(unopened: Instance)
	local old = unopened:FindFirstChild("Count")
	if old then
		old:Destroy()
	end
	local b = text(unopened, "Count", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(128, 27), Size = UDim2.fromOffset(24, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, BackgroundColor3 = RED, FontFace = HEAD, TextSize = 13, TextColor3 = WHITE, Text = "3", TextXAlignment = Enum.TextXAlignment.Center, Visible = false, ZIndex = (unopened :: GuiObject).ZIndex + 2 })
	b:SetAttribute("FitTextSkip", true)
	corner(b, 12)
	stroke(b, 2.5)
	pad(b, 5)
end

-- A yellow pill at the bottom of the sidebar (Shop.UnopenedNudge): "8 unopened packs · SHOW",
-- shown while you have unopened packs and the Unopened box is scrolled out of sight; tapping it
-- scrolls the sidebar down to the box (AlbumsController). Button: Count, Label, Go. Safe to run
-- again:
--   Build.UnopenedNudge(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Shop)
function Build.UnopenedNudge(shopPage: Instance)
	local old = shopPage:FindFirstChild("UnopenedNudge")
	if old then
		old:Destroy()
	end
	local side = shopPage.Side :: GuiObject
	local w, h = 296, 44
	local cx = side.Position.X.Offset + side.Size.X.Offset / 2
	local holder = new("Frame", { Name = "UnopenedNudge", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(cx, 706), Size = UDim2.fromOffset(w + 6, h + 6), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, shopPage)
	local sh = new("Frame", { Name = "ButtonShadow", Position = UDim2.fromOffset(5, 5), Size = UDim2.fromOffset(w + 1, h + 1), BackgroundColor3 = INK, ZIndex = 20 }, holder)
	corner(sh, 14)
	local b = new("TextButton", { Name = "Button", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(w / 2, h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = YELLOW, Text = "", AutoButtonColor = false, ZIndex = 21 }, holder)
	corner(b, 14)
	stroke(b, 3)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, b)
	local count = text(b, "Count", { LayoutOrder = 1, Size = UDim2.fromOffset(26, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, BackgroundColor3 = RED, FontFace = HEAD, TextSize = 13, TextColor3 = WHITE, Text = "8", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
	count:SetAttribute("FitTextSkip", true)
	corner(count, 13)
	stroke(count, 2.5)
	pad(count, 6)
	local label = text(b, "Label", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, FontFace = BODY, TextSize = 16, TextColor3 = INK, Text = "unopened packs", ZIndex = 22 })
	label:SetAttribute("FitTextSkip", true)
	local go = text(b, "Go", { LayoutOrder = 3, Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, BackgroundColor3 = INK, FontFace = HEAD, TextSize = 12, TextColor3 = YELLOW, Text = "SHOW", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 22 })
	go:SetAttribute("FitTextSkip", true)
	corner(go, 8)
	pad(go, 9)
end

-- The pull page's binder page tag (Pull.Page) shows the album's art in its Swatch: a Cover image
-- (the album's own cover, else its group's PackArt; AlbumsController), over the album's colour
-- when there's none. Safe to run again:
--   Build.PageCover(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Pull)
function Build.PageCover(pull: Instance)
	local swatch = pull.Page.Swatch
	local old = swatch:FindFirstChild("Cover")
	if old then
		old:Destroy()
	end
	swatch.ClipsDescendants = true
	local img = new("ImageLabel", { Name = "Cover", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "", Visible = false, ZIndex = (swatch :: GuiObject).ZIndex + 1 }, swatch)
	corner(img, 8)
end

-- A third Unopened row for the live event's packs (Constants/LiveEvents: the Winter pack), shown
-- only while you have one (AlbumsController). Grows the box (and the sidebar's canvas) to fit.
-- Safe to run again:
--   Build.EventPackRow(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Shop.Side.Unopened)
function Build.EventPackRow(unopened: Instance)
	local old = unopened:FindFirstChild("EventPacks")
	if old then
		old:Destroy()
	end
	local r = new("Frame", { Name = "EventPacks", Position = UDim2.fromOffset(12, 196), Size = UDim2.fromOffset(292, 56), BackgroundColor3 = CREAM, BackgroundTransparency = 0.94, Visible = false }, unopened)
	corner(r, 14)
	stroke(r, 2, CREAM, 0.86)
	text(r, "Label", { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(180, 56), TextSize = 14, TextColor3 = CREAM, Text = "Winter packs ×2" })
	button(r, "Open", 236, 28, 88, 34, C("9ED8F5"), "OPEN", 13, nil, 3)
	local u = unopened :: Frame
	u.Size = UDim2.fromOffset(316, 268)
	local side = u.Parent :: ScrollingFrame
	if side:IsA("ScrollingFrame") then
		side.CanvasSize = UDim2.fromOffset(0, math.max(side.CanvasSize.Y.Offset, u.Position.Y.Offset + 268 + 12))
	end
end

-- [[ Pack looks (board 63 · Packs · sleeve polish) ]]
-- Every sleeve is a foil card pack: straight edges, a ridged heat-seal strip top (Tear: what rips
-- off when it opens) and bottom (Crimp), and no ×N sticker (Sticker stays, hidden: the pull
-- stage shows it only for several packs at once). A gen or mix sleeve also has a Look
-- (AlbumsController:_dressSleeve shows it): the gen's two-tone foil (the Sleeve's Tone
-- gradient), a dot shimmer, foil shine bands, a sweeping Sheen, the gen's number (Mark: Num +
-- Suffix, then Gen) or a mix's Word, the years on a chip (Years) and an era mark (Motif: Disc,
-- Stick, Heart, Spark, Star, Mic, Dice). Sizes are the sleeve's own 250 px.
-- The premium packs' art is its own (premiumArt): a Photobook, a Limited Edition box and a
-- Fansign Event envelope, on cards in their own pastel. Run on its own to restyle a built screen:
--   Build.PackLooks(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames)
local DOT = "rbxassetid://133556938627126" -- one dot in a 64px tile (assets/UI/Cards/Dot.png)
local STAR = "rbxassetid://139700917749751" -- white star, ink outline (assets/UI/Cards/Star.png)
local SPARKLE = "rbxassetid://112483120350596" -- 4-point ✦ (assets/UI/Cards/Sparkle.png)
local RIDGE = "rbxassetid://118253614101322" -- one seal ridge in a 9 px tile (assets/UI/Cards/Ridge.png)

local function kp(t: number, v: number): NumberSequenceKeypoint
	return NumberSequenceKeypoint.new(t, v)
end

local function clear(parent: Instance, names: { string })
	for _, n in names do
		local old = parent:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
end

-- a ridged heat-seal strip across the pack (h px tall, the seam line on the inner edge)
local function sealStrip(sleeve: Frame, name: string, top: boolean)
	local h = 26
	local strip = new("Frame", { Name = name, Position = if top then UDim2.new() else UDim2.new(0, 0, 1, -h), Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = WHITE, BackgroundTransparency = 0.72, BorderSizePixel = 0, ZIndex = 6 }, sleeve)
	-- (corners matching the sleeve's at the outer edge, square at the seam)
	corner(strip, 6)
	new("Frame", { Name = "Square", Position = if top then UDim2.new(0, 0, 1, -8) else UDim2.new(), Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = WHITE, BackgroundTransparency = 0.72, BorderSizePixel = 0, ZIndex = 2 }, strip)
	-- the ridges: one tiled image (a 3 px bar every 9 px from x 7, 27 of them), not 27 frames
	new("ImageLabel", { Name = "Ridges", Position = UDim2.fromOffset(7, 3), Size = UDim2.new(0, 237, 1, -6), BackgroundTransparency = 1, Image = RIDGE, ImageColor3 = INK, ImageTransparency = 0.7, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.new(0, 9, 1, 0), ZIndex = 2 }, strip)
	new("Frame", { Name = "Seam", Position = if top then UDim2.new(0, 0, 1, -2) else UDim2.new(0, 0, 0, -2), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = INK, BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 2 }, strip)
	return strip
end

-- an outlined word with a hard ink shadow: a holder with Shadow under Face (Text on both)
local function boldWord(parent: Instance, name: string, x: number, y: number, w: number, h: number, size: number, scaled: boolean?)
	local holder = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, ZIndex = 3 }, parent)
	for i, spec in { { "Shadow", INK, 7 }, { "Face", CREAM, 0 } } do
		local l = text(holder, spec[1], { Position = UDim2.fromOffset(spec[3], spec[3]), Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = size, TextColor3 = spec[2], TextScaled = scaled == true, Text = "2", ZIndex = 3 + i })
		new("UIStroke", { Color = INK, Thickness = 6, LineJoinMode = Enum.LineJoinMode.Round }, l)
		if scaled then
			new("UITextSizeConstraint", { MaxTextSize = size }, l)
		end
	end
	return holder
end

local function circle(parent: Instance, name: string, cx: number, cy: number, d: number, colour: Color3, line: number?): Frame
	local f = new("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(d, d), BackgroundColor3 = colour, ZIndex = 3 }, parent)
	corner(f, math.ceil(d / 2))
	if line then
		stroke(f, line)
	end
	return f
end

-- the era marks, each in an 84 px box (Motif), one shown at a time
local function motifs(look: Frame)
	local m = new("Frame", { Name = "Motif", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(198, 78), Size = UDim2.fromOffset(84, 84), BackgroundTransparency = 1, ZIndex = 3 }, look)
	new("UIScale", { Scale = 0.82 }, m) -- (clear of the number and its suffix)
	-- 2nd gen: a CD
	local disc = new("Frame", { Name = "Disc", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 3 }, m)
	local cd = circle(disc, "CD", 42, 42, 78, WHITE, 6) -- (white under a gradient: a gradient tints what's under it)
	new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("F6F4FC")), ColorSequenceKeypoint.new(0.5, C("C9C2E6")), ColorSequenceKeypoint.new(1, C("F6F4FC")) }), Rotation = 45 }, cd)
	circle(disc, "Ring", 42, 42, 46, C("1E1B2E"))
	circle(disc, "Label", 42, 42, 38, YELLOW)
	circle(disc, "Hole", 42, 42, 12, INK)
	-- 3rd gen: a lightstick
	local stick = new("Frame", { Name = "Stick", Size = UDim2.fromScale(1, 1), Rotation = 14, BackgroundTransparency = 1, Visible = false, ZIndex = 3 }, m)
	local handle = new("Frame", { Name = "Handle", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(42, 52), Size = UDim2.fromOffset(18, 44), BackgroundColor3 = INK, ZIndex = 3 }, stick)
	corner(handle, 6)
	circle(stick, "Bulb", 42, 32, 62, C("FFF6D6"), 6)
	-- 4th gen: a heart; Girls: a heart too, pinker
	local heart = text(m, "Heart", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 82, TextColor3 = C("FF5A9E"), TextXAlignment = Enum.TextXAlignment.Center, Text = "♥", Rotation = 12, Visible = false, ZIndex = 3 })
	new("UIStroke", { Color = INK, Thickness = 6, LineJoinMode = Enum.LineJoinMode.Round }, heart)
	-- 5th gen: a star (the cards' star image, tinted)
	new("ImageLabel", { Name = "Star", Size = UDim2.fromScale(1, 1), Rotation = -10, BackgroundTransparency = 1, Image = STAR, ImageColor3 = YELLOW, Visible = false, ZIndex = 3 }, m)
	-- (spare) a sparkle
	new("ImageLabel", { Name = "Spark", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = SPARKLE, ImageColor3 = WHITE, Visible = false, ZIndex = 3 }, m)
	-- Boys: a mic
	local mic = new("Frame", { Name = "Mic", Size = UDim2.fromScale(1, 1), Rotation = -12, BackgroundTransparency = 1, Visible = false, ZIndex = 3 }, m)
	local mh = new("Frame", { Name = "Handle", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(42, 44), Size = UDim2.fromOffset(16, 52), BackgroundColor3 = INK, ZIndex = 3 }, mic)
	corner(mh, 6)
	local head = circle(mic, "Head", 42, 28, 50, C("C9D3E3"), 6)
	circle(head, "Grill", 25, 25, 12, WHITE)
	-- Shuffle: a die
	local die = new("Frame", { Name = "Dice", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(70, 70), Rotation = 12, BackgroundColor3 = WHITE, Visible = false, ZIndex = 3 }, m)
	corner(die, 16)
	stroke(die, 6)
	for i, at in { { 18, 18 }, { 35, 35 }, { 52, 52 } } do
		circle(die, "Pip" .. i, at[1], at[2], 13, INK)
	end
end

-- the gen / mix look over a sleeve (hidden until _dressSleeve shows it). A group tile
-- (withLook false) only gets the Tone and the bottom seal: it always shows a group, so the Look
-- (~66 instances, never shown there) was dead weight on every tile cloned from its Template
local function packLook(sleeve: Frame, withLook: boolean)
	clear(sleeve, { "Look", "Tone", "Crimp" })
	new("UIGradient", { Name = "Tone", Rotation = 110, Enabled = false }, sleeve)
	if not withLook then
		sealStrip(sleeve, "Crimp", false)
		return
	end
	local look = new("Frame", { Name = "Look", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2 }, sleeve)
	local dots = new("ImageLabel", { Name = "Dots", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = DOT, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(24, 24), ImageColor3 = WHITE, ImageTransparency = 0.45, ZIndex = 2 }, look)
	corner(dots, 6)
	-- foil: two soft light bands across, like the shine on a real pack
	local foil = new("Frame", { Name = "Foil", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2 }, look)
	corner(foil, 6)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ kp(0, 1), kp(0.2, 1), kp(0.26, 0.62), kp(0.32, 1), kp(0.6, 1), kp(0.66, 0.7), kp(0.72, 1), kp(1, 1) }) }, foil)
	-- the sheen: a light band the controller sweeps across (Band.Offset; still with Low effects on)
	local sheen = new("Frame", { Name = "Sheen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2 }, look)
	corner(sheen, 6)
	new("UIGradient", { Name = "Band", Rotation = 28, Offset = Vector2.new(-1, 0), Transparency = NumberSequence.new({ kp(0, 1), kp(0.42, 1), kp(0.5, 0.35), kp(0.58, 1), kp(1, 1) }) }, sheen)
	-- a gen: the number and its suffix, then GEN
	local mark = new("Frame", { Name = "Mark", Position = UDim2.fromOffset(18, 36), Size = UDim2.fromOffset(150, 100), BackgroundTransparency = 1, ZIndex = 3 }, look)
	boldWord(mark, "Num", 0, 0, 76, 100, 96)
	text(mark, "Suffix", { Position = UDim2.fromOffset(80, 4), Size = UDim2.fromOffset(70, 40), FontFace = HEAD, TextSize = 38, Text = "ND", ZIndex = 5 })
	text(look, "Gen", { Position = UDim2.fromOffset(22, 132), Size = UDim2.fromOffset(140, 42), FontFace = HEAD, TextSize = 42, Text = "GEN", ZIndex = 5 })
	-- a mix: its word
	boldWord(look, "Word", 14, 118, 214, 56, 54, true)
	-- the years (a gen) or what's in it (a mix)
	local years = text(look, "Years", { Position = UDim2.fromOffset(18, 178), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 42), BackgroundTransparency = 0, BackgroundColor3 = INK, TextColor3 = CREAM, TextSize = 32, Text = "'03–'11", ZIndex = 5 })
	corner(years, 12)
	pad(years, 12)
	motifs(look)
	-- the bottom heat seal (the top one is Tear)
	sealStrip(sleeve, "Crimp", false)
	for _, d in look:GetDescendants() do
		if d:IsA("TextLabel") then
			d:SetAttribute("FitTextSkip", true) -- (drawn to scale with the sleeve)
		end
	end
end

-- a sleeve made a foil pack: squarer corners, straight seal strips, no sticker, the Look
local function packSleeve(root: Frame)
	local sleeve = root:FindFirstChild("Sleeve") :: Frame
	for _, f in { sleeve, root:FindFirstChild("SleeveShadow") } do
		local c = f and f:FindFirstChildOfClass("UICorner")
		if c then
			c.CornerRadius = UDim.new(0, 6)
		end
	end
	for _, name in { "Stripes", "Photo" } do
		local f = sleeve:FindFirstChild(name)
		local c = f and f:FindFirstChildOfClass("UICorner")
		if c then
			c.CornerRadius = UDim.new(0, 4)
		end
	end
	clear(sleeve, { "Tear" })
	sealStrip(sleeve, "Tear", true)
	sleeve.Sticker.Visible = false
	-- the group rows' tiles (Shop.Main.Favs / Today / AllGroups .Template) never show a gen look
	local tile = root.Parent
	local groupTile = tile ~= nil and tile.Name == "Template" and tile.Parent ~= nil
		and (tile.Parent.Name == "Favs" or tile.Parent.Name == "Today" or tile.Parent.Name == "AllGroups")
	packLook(sleeve, not groupTile)
end

-- [ premium packs ]

local function shadowed(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, r: number, drop: number): Frame
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop - 3, y + drop - 3), Size = UDim2.fromOffset(w + 6, h + 6), BackgroundColor3 = INK }, parent)
	corner(s, r + 3)
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour }, parent)
	corner(f, r)
	stroke(f, 3)
	return f
end

-- a photocard poking out of the pack
local function peek(parent: Instance, x: number, y: number, rot: number, a: Color3, b: Color3): Frame
	local c = new("Frame", { Name = "Peek", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(30, 40), Rotation = rot, BackgroundColor3 = WHITE }, parent)
	corner(c, 5)
	stroke(c, 2.5)
	local ph = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 1, -12), BackgroundColor3 = WHITE }, c)
	corner(ph, 3)
	stroke(ph, 1.5)
	new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = 70 }, ph)
	return c
end

local function sparkleAt(parent: Instance, x: number, y: number, s: number)
	new("ImageLabel", { Name = "Sparkle", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(s, s), BackgroundTransparency = 1, Image = SPARKLE, ImageColor3 = WHITE, ZIndex = 3 }, parent)
end

local PREMIUM_LOOK = {
	photobook = { Tint = { "FFF6D6", "FFE59A" } },
	limited = { Tint = { "EFE9FF", "D3C6FF" }, Tag = "NUMBERED", TagColour = PURPLE },
	fansign = { Tint = { "FFEAF3", "FFC4DC" }, Tag = "BEST ODDS", TagColour = RED },
}

-- the art in a 76×96 box (Pack) at the card's top left
local function premiumArt(card: Frame, key: string)
	clear(card, { "Pack" })
	-- (low in the card, just above the buttons: the peeking photocards stay inside its top edge)
	local art = new("Frame", { Name = "Pack", Position = UDim2.fromOffset(12, 18), Size = UDim2.fromOffset(76, 96), BackgroundTransparency = 1 }, card)
	if key == "photobook" then
		-- a hardcover photobook: spine, a title plate, VOL.1, a ribbon, a card poking out
		peek(art, 38, -6, 12, C("FFD2E5"), PURPLE)
		local cover = shadowed(art, "Cover", 0, 12, 64, 78, WHITE, 8, 5)
		new("UIGradient", { Color = ColorSequence.new(C("FFEDB0"), C("FFCB3D")), Rotation = 70 }, cover)
		local gloss = new("Frame", { Name = "Gloss", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2 }, cover)
		corner(gloss, 8)
		new("UIGradient", { Rotation = 35, Transparency = NumberSequence.new({ kp(0, 1), kp(0.5, 1), kp(0.58, 0.3), kp(0.64, 1), kp(0.72, 0.55), kp(0.76, 1), kp(1, 1) }) }, gloss)
		local spine = new("Frame", { Name = "Spine", Size = UDim2.new(0, 12, 1, 0), BackgroundColor3 = C("F2B92B"), BorderSizePixel = 0 }, cover)
		corner(spine, 8)
		new("Frame", { Name = "Square", Position = UDim2.fromOffset(6, 0), Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = C("F2B92B"), BorderSizePixel = 0 }, spine)
		new("Frame", { Name = "Edge", Position = UDim2.fromOffset(11, 0), Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = INK, BorderSizePixel = 0 }, cover)
		local plate = new("Frame", { Name = "Plate", Position = UDim2.fromOffset(19, 8), Size = UDim2.fromOffset(39, 32), BackgroundColor3 = C("FFF5D1") }, cover)
		corner(plate, 5)
		stroke(plate, 2)
		text(plate, "Title", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 8, LineHeight = 0.95, TextXAlignment = Enum.TextXAlignment.Center, Text = "PHOTO\nBOOK" })
		local vol = text(cover, "Vol", { Position = UDim2.fromOffset(19, 52), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 14), BackgroundTransparency = 0, BackgroundColor3 = INK, TextColor3 = YELLOW, TextSize = 9, Text = "VOL.1" })
		corner(vol, 4)
		pad(vol, 5)
		sparkleAt(cover, 44, 48, 10)
		local ribbon = new("Frame", { Name = "Ribbon", Position = UDim2.fromOffset(44, 86), Size = UDim2.fromOffset(9, 14), BackgroundColor3 = RED }, art)
		stroke(ribbon, 2)
	elseif key == "limited" then
		-- a holo-foil box: LIMITED EDITION, a gold seal, its serial strip
		local box = shadowed(art, "Box", 2, 4, 66, 86, WHITE, 10, 5)
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("D8CBFF")), ColorSequenceKeypoint.new(0.3, C("9F86FF")), ColorSequenceKeypoint.new(0.52, C("B8E6FF")), ColorSequenceKeypoint.new(0.72, C("A48CFF")), ColorSequenceKeypoint.new(1, C("F1C6FF")) }), Rotation = 45 }, box)
		-- holo stripes and a bright shine band over the foil
		local stripes = new("Frame", { Name = "Stripes", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, box)
		corner(stripes, 10)
		local keys = { kp(0, 0.62) }
		for k = 1, 8 do -- (a NumberSequence holds 20 points at most)
			table.insert(keys, kp(k / 9 - 0.001, if k % 2 == 1 then 0.62 else 1))
			table.insert(keys, kp(k / 9, if k % 2 == 1 then 1 else 0.62))
		end
		table.insert(keys, kp(1, 0.62))
		new("UIGradient", { Rotation = 45, Transparency = NumberSequence.new(keys) }, stripes)
		local shine = new("Frame", { Name = "Shine", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, box)
		corner(shine, 10)
		new("UIGradient", { Rotation = 30, Transparency = NumberSequence.new({ kp(0, 1), kp(0.36, 1), kp(0.46, 0.1), kp(0.56, 1), kp(1, 1) }) }, shine)
		text(box, "Title", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 12), FontFace = HEAD, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Center, Text = "LIMITED" })
		text(box, "Edition", { Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, 0, 0, 10), TextSize = 7, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Text = "EDITION" })
		local strip = new("Frame", { Name = "Serial", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 17), BackgroundColor3 = INK, BorderSizePixel = 0 }, box)
		corner(strip, 8)
		new("Frame", { Name = "Square", Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = INK, BorderSizePixel = 0 }, strip)
		text(strip, "Number", { Size = UDim2.fromScale(1, 1), FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold), TextSize = 9, TextColor3 = YELLOW, TextXAlignment = Enum.TextXAlignment.Center, Text = "No. 0482", ZIndex = 2 })
		local seal = circle(art, "Seal", 35, 50, 32, WHITE, 3)
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("FFE27A")), ColorSequenceKeypoint.new(0.4, C("F2B92B")), ColorSequenceKeypoint.new(0.6, C("FFF1B0")), ColorSequenceKeypoint.new(1, C("D99A1E")) }), Rotation = 45 }, seal)
		new("ImageLabel", { Name = "Star", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = STAR, ImageColor3 = YELLOW, ZIndex = 3 }, seal)
		sparkleAt(art, 62, -4, 14)
		sparkleAt(art, -4, 72, 10)
	else
		-- a fansign envelope: ADMIT ONE, a heart seal on the flap, a signed card peeking out
		local card2 = peek(art, 22, -4, -10, C("FFD2E5"), PINK)
		text(card2, "Sign", { Position = UDim2.fromOffset(3, 12), Size = UDim2.fromOffset(26, 12), FontFace = Font.new("rbxasset://fonts/families/PermanentMarker.json"), TextSize = 9, TextColor3 = WHITE, Rotation = -14, Text = "xoxo", ZIndex = 2 })
		local env = shadowed(art, "Envelope", 2, 30, 68, 58, WHITE, 8, 5)
		env.ClipsDescendants = true
		new("UIGradient", { Color = ColorSequence.new(C("FFE4F0"), C("FF9EC4")), Rotation = 90 }, env)
		local flap = new("Frame", { Name = "Flap", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(34, -4), Size = UDim2.fromOffset(44, 44), Rotation = 45, BackgroundColor3 = C("FFB3D2") }, env)
		stroke(flap, 3)
		text(env, "Admit", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(1, 0, 0, 12), FontFace = HEAD, TextSize = 7, TextXAlignment = Enum.TextXAlignment.Center, Text = "ADMIT ONE" })
		local wax = circle(art, "Seal", 36, 56, 22, C("E5392E"), 3)
		text(wax, "Heart", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Center, Text = "♥", ZIndex = 3 })
		sparkleAt(art, 62, 14, 13)
	end
	for _, d in art:GetDescendants() do
		if d:IsA("TextLabel") then
			d:SetAttribute("FitTextSkip", true)
		end
	end
end

-- a premium card in its pack's pastel, with the outline, a hard shadow and (two of them) a tag
local PREMIUM_ORDER = { photobook = 1, limited = 2, fansign = 3 }
local PREM_H, PREM_GAP = 172, 14 -- each premium card: room for its art above the buttons

-- the premium column: taller cards (the buttons on each card's bottom edge), then the guarantee,
-- then Unopened under it, and the sidebar's scroll to fit
local function premiumLayout(prem: Frame)
	for key, i in PREMIUM_ORDER do
		local card = prem:FindFirstChild(key)
		if card then
			card.Size = UDim2.fromOffset(292, PREM_H)
			card.Position = UDim2.fromOffset(12, 68 + (i - 1) * (PREM_H + PREM_GAP))
			-- Odds: lined up under the title, just above the buttons
			local odds = card:FindFirstChild("Odds")
			if odds then
				odds.AnchorPoint = Vector2.new(0, 0)
				odds.Position = UDim2.fromOffset(card.Title.Position.X.Offset, PREM_H - 32 - 19 - 30)
			end
			for _, name in { "Buy", "Robux" } do
				local b, s = card:FindFirstChild(name), card:FindFirstChild(name .. "Shadow")
				if b then
					b.Position = UDim2.fromOffset(b.Position.X.Offset, PREM_H - 32)
				end
				if s then
					s.Position = UDim2.fromOffset(s.Position.X.Offset, PREM_H - 32 + 4)
				end
			end
		end
	end
	local y = 68 + 3 * (PREM_H + PREM_GAP) + 6
	prem.Guarantee.Position = UDim2.fromOffset(16, y)
	prem.GuaranteeCount.Position = UDim2.fromOffset(300, y)
	prem.GuaranteeTrack.Position = UDim2.fromOffset(16, y + 24)
	prem.GuaranteeNote.Position = UDim2.fromOffset(16, y + 38)
	prem.Size = UDim2.fromOffset(316, y + 38 + 56)
	local side = prem.Parent :: ScrollingFrame
	local unopened = side:FindFirstChild("Unopened")
	if unopened then
		unopened.Position = UDim2.fromOffset(4, prem.Position.Y.Offset + prem.Size.Y.Offset + 16)
		side.CanvasSize = UDim2.fromOffset(0, unopened.Position.Y.Offset + unopened.Size.Y.Offset + 14)
	end
end

local function premiumCard(card: Frame, key: string)
	local look = PREMIUM_LOOK[key]
	if not look then
		return
	end
	local prem = card.Parent :: Frame
	clear(prem, { key .. "Shadow" })
	clear(card, { "Tint", "Tag" })
	-- (each card a layer above the one before, so its corner tag sits over that card)
	local layer = (PREMIUM_ORDER[key] or 1) * 2
	local s = new("Frame", { Name = key .. "Shadow", Position = card.Position + UDim2.fromOffset(5 - 3, 5 - 3), Size = card.Size + UDim2.fromOffset(6, 6), BackgroundColor3 = INK, ZIndex = layer - 1 }, prem)
	corner(s, 19)
	card.ZIndex = layer
	card.BackgroundColor3 = WHITE
	card.BackgroundTransparency = 0
	new("UIGradient", { Name = "Tint", Color = ColorSequence.new(C(look.Tint[1]), C(look.Tint[2])), Rotation = 35 }, card)
	local st = card:FindFirstChildOfClass("UIStroke")
	if st then
		st.Color, st.Transparency, st.Thickness = INK, 0, 3
	end
	card.Title.TextColor3 = INK
	card.Line.TextColor3 = C("4A4458")
	if card:FindFirstChild("Odds") then
		card.Odds.TextColor3 = INK
		card.Odds.Underline.BackgroundColor3 = INK
	end
	if look.Tag then
		chip(card, "Tag", look.Tag, look.TagColour, 11, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 8, 0, -12), FontFace = HEAD, TextColor3 = CREAM, Rotation = 4, ZIndex = 4 })
	end
	premiumArt(card, key)
end

-- the pull stage's Strip: a copy of a pack's top seal strip that the controller lays exactly
-- over the real one (Sleeve.Tear) and flings off. A CanvasGroup, so it clips its pack colour /
-- group photo while it spins: Back (the pack's colour, Tone its gen foil), Photo (the group
-- photo, sized to the whole sleeve so its top slice lines up), the ridges and seam, an outline.
-- Run on its own to replace an older plain strip:
--   Build.TearStrip(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Pull)
function Build.TearStrip(page: Instance)
	clear(page, { "Strip" })
	local strip = new("CanvasGroup", { Name = "Strip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 178), Size = UDim2.fromOffset(300, 32), BackgroundTransparency = 1, Visible = false }, page)
	corner(strip, 6)
	stroke(strip, 4)
	local back = new("Frame", { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = PINK, BorderSizePixel = 0 }, strip)
	new("UIGradient", { Name = "Tone", Rotation = 110, Enabled = false }, back)
	new("ImageLabel", { Name = "Photo", Size = UDim2.fromOffset(300, 300), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "", Visible = false }, strip)
	new("Frame", { Name = "Glaze", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.72, BorderSizePixel = 0 }, strip)
	-- the ridges, as on the sleeve's own strip (one tiled image), in the strip's 250 px scale
	new("ImageLabel", { Name = "Ridges", Position = UDim2.new(7 / 250, 0, 0.12, 0), Size = UDim2.new(237 / 250, 0, 0.76, 0), BackgroundTransparency = 1, Image = RIDGE, ImageColor3 = INK, ImageTransparency = 0.7, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.new(9 / 237, 0, 1, 0) }, strip)
	new("Frame", { Name = "Seam", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0.15, 0), BackgroundColor3 = INK, BackgroundTransparency = 0.45, BorderSizePixel = 0 }, strip)
	return strip
end

function Build.PackLooks(frames: Instance)
	local albums = frames:FindFirstChild("Albums")
	if not albums then
		return
	end
	-- every sleeve: gen and group tiles, the free stack, the pull stage, the premium cards' old ones
	for _, d in albums:GetDescendants() do
		if d:IsA("Frame") and d.Name == "Sleeve" and d:FindFirstChild("Band") and d.Parent:FindFirstChild("SleeveShadow") then
			packSleeve(d.Parent)
		end
	end
	Build.TearStrip(albums.Pull)
	local prem = albums.Shop.Side.Premium
	premiumLayout(prem)
	for key in PREMIUM_LOOK do
		local card = prem:FindFirstChild(key)
		if card then
			premiumCard(card, key)
		end
	end
end

-- [[ Shared art: the sleeve, the card face, the card back ]]

-- A pack's record sleeve, 250×250 (scale it with the UIScale named Scale). The controller sets
-- Sleeve.BackgroundColor3, Sleeve.Band.Label.Text, Sleeve.Sticker.Count.Text and, for a group
-- with PackArt, Sleeve.Photo (Image + Visible).
local function sleeveArt(parent: Instance, name: string): Frame
	local root = new("Frame", { Name = name, Size = UDim2.fromOffset(250, 250), BackgroundTransparency = 1 }, parent)
	new("UIScale", { Name = "Scale" }, root)
	local glow = new("Frame", { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 44, 1, 44), BackgroundColor3 = WHITE, BackgroundTransparency = 1 }, root)
	corner(glow, 44)
	new("UIGradient", { Name = "Foil", Enabled = false, Rotation = 45 }, glow)
	local disc = new("Frame", { Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 30, 0.5, 0), Size = UDim2.fromOffset(210, 210), BackgroundColor3 = NIGHT }, root)
	corner(disc, 105)
	stroke(disc, 4)
	for k, r in { 84, 64 } do
		local groove = new("Frame", { Name = "Groove" .. k, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(r * 2, r * 2), BackgroundTransparency = 1 }, disc)
		corner(groove, r)
		stroke(groove, 2)
	end
	local discLabel = new("Frame", { Name = "Label", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(66, 66), BackgroundColor3 = YELLOW }, disc)
	corner(discLabel, 33)
	stroke(discLabel, 4)
	local shadow = new("Frame", { Name = "SleeveShadow", Position = UDim2.fromOffset(8, 8), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK }, root)
	corner(shadow, 16)
	local sleeve = new("Frame", { Name = "Sleeve", Size = UDim2.fromScale(1, 1), BackgroundColor3 = PINK }, root)
	corner(sleeve, 16)
	stroke(sleeve, 5)
	-- diagonal stripes from a gradient (a rotating sleeve can't clip its children)
	local stripes = new("Frame", { Name = "Stripes", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE }, sleeve)
	corner(stripes, 16)
	local keys = { NumberSequenceKeypoint.new(0, 0.7) }
	for k = 1, 9 do
		local x = k / 10
		table.insert(keys, NumberSequenceKeypoint.new(x - 0.001, if k % 2 == 1 then 0.7 else 1))
		table.insert(keys, NumberSequenceKeypoint.new(x, if k % 2 == 1 then 1 else 0.7))
	end
	table.insert(keys, NumberSequenceKeypoint.new(1, 0.7))
	new("UIGradient", { Name = "Pattern", Rotation = 45, Transparency = NumberSequence.new(keys) }, stripes)
	-- the group photo (group packs, when the group has PackArt): covers the stripes
	local photo = new("ImageLabel", { Name = "Photo", Size = UDim2.fromScale(1, 1), BackgroundColor3 = CREAM, ScaleType = Enum.ScaleType.Crop, Image = "", Visible = false }, sleeve)
	corner(photo, 12)
	local shade = new("Frame", { Name = "Shade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.6, BorderSizePixel = 0 }, photo)
	corner(shade, 12)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.55, 1), NumberSequenceKeypoint.new(1, 0.3) }) }, shade)
	-- the crimped tear strip along the top (flies off when it opens)
	-- (a row of thin ink teeth, like a heat-sealed edge)
	local tear = new("Frame", { Name = "Tear", Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1 }, sleeve)
	for x = 8, 238, 8 do
		new("Frame", { Name = "Tooth", Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(3, 22), BackgroundColor3 = INK, BackgroundTransparency = 0.65, BorderSizePixel = 0 }, tear)
	end
	local band = new("Frame", { Name = "Band", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Size = UDim2.new(1, -10, 0, 50), BackgroundColor3 = CREAM }, sleeve)
	stroke(band, 4)
	text(band, "Label", { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), FontFace = HEAD, TextSize = 24, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "BTS" })
	new("UITextSizeConstraint", { MaxTextSize = 24, MinTextSize = 12 }, band.Label)
	local sticker = new("Frame", { Name = "Sticker", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -44, 1, -42), Size = UDim2.fromOffset(72, 72), Rotation = 12, BackgroundColor3 = RED }, sleeve)
	corner(sticker, 36)
	stroke(sticker, 3)
	-- (just "×5": big enough to read when the sleeve is drawn small, scaled to stay inside the circle)
	local count = text(sticker, "Count", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.8, 0.56), FontFace = HEAD, TextSize = 30, TextScaled = true, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Text = "×1" })
	new("UITextSizeConstraint", { MaxTextSize = 30 }, count)
	packSleeve(root) -- the foil pack: seal strips, no sticker, the gen / mix Look
	return root
end

-- an event set's card: the set's name on a chip over the photo's bottom-left (clear of the stars
-- up top and the name below)
local function eventChip(root: Instance): TextLabel
	local new = root:FindFirstChild("New")
	return chip(root, "Event", "CHRISTMAS '26", BLUE, 14, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromOffset(24, 290), FontFace = HEAD, Rotation = 0, Visible = false, ZIndex = if new then new.ZIndex else 3 })
end

-- Adds the Event chip to the Pull page's card faces built before it existed (the big card, the
-- tray and summary templates). Safe to run again:
--   Build.EventChips(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Pull)
function Build.EventChips(pull: Instance)
	for _, face in pull:GetDescendants() do
		if face.Name == "Face" and face:FindFirstChild("New") and face:FindFirstChild("Card") then
			local old = face:FindFirstChild("Event")
			if old then
				old:Destroy()
			end
			eventChip(face)
		end
	end
end

-- A photocard face, 260×380. The controller fills Photo, Member, Album, Rarity, Bias, Level, New, Event,
-- the serial (Photo.Serial) and the rarity look (Foil, Stamp, Signature, Shine).
local function cardFace(parent: Instance, name: string): Frame
	local root = new("Frame", { Name = name, Size = UDim2.fromOffset(260, 380), BackgroundTransparency = 1 }, parent)
	local shadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(9, 9), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK }, root)
	corner(shadow, 18)
	local glow = new("Frame", { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 18, 1, 18), BackgroundColor3 = C("F2C94C"), Visible = false }, root)
	corner(glow, 24)
	new("UIGradient", { Name = "Rainbow", Enabled = false, Rotation = 45 }, glow)
	local c = new("Frame", { Name = "Card", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE }, root)
	corner(c, 18)
	stroke(c, 5)
	new("UIGradient", { Name = "Foil", Enabled = false, Rotation = 45 }, c)
	local photo = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(14, 14), Size = UDim2.new(1, -28, 1, -96), BackgroundColor3 = C("FFD2E5"), ClipsDescendants = true }, c)
	corner(photo, 12)
	stroke(photo, 4)
	silhouette(photo, 1, 1)
	new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "" }, photo)
	new("Frame", { Name = "Shine", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(116, 96), Size = UDim2.fromOffset(200, 22), Rotation = -24, BackgroundColor3 = WHITE, BackgroundTransparency = 0.55, BorderSizePixel = 0, Visible = false }, photo)
	chip(photo, "Stamp", "STORE", MINT, 10, { Position = UDim2.fromOffset(8, 8), Visible = false, Rotation = -8 })
	-- the serial number of a numbered card ("#12", "1 OF 1"; Albums.SerialText)
	chip(photo, "Serial", "#12", INK, 16, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8), FontFace = HEAD, TextColor3 = YELLOW, Visible = false })
	text(photo, "Signature", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -8), Size = UDim2.fromOffset(150, 36), FontFace = Font.new("rbxasset://fonts/families/IndieFlower.json"), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Right, Text = "Jimin", Rotation = -8, Visible = false })
	text(c, "Member", { Position = UDim2.new(0, 14, 1, -76), Size = UDim2.new(1, -110, 0, 32), FontFace = HEAD, TextSize = 26, Text = "Jimin", TextTruncate = Enum.TextTruncate.AtEnd })
	chip(c, "Bias", "BIAS", PINK, 10, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 1, -72), Visible = false })
	chip(c, "Level", "GOLD", INK, 10, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 1, -72), TextColor3 = C("F2C94C"), Visible = false })
	text(c, "Album", { Position = UDim2.new(0, 14, 1, -38), Size = UDim2.new(1, -120, 0, 22), TextSize = 12, Text = "BTS · Love Yourself", TextTruncate = Enum.TextTruncate.AtEnd })
	chip(c, "Rarity", "LUCKY DRAW", INK, 10, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 1, -36), TextColor3 = CREAM })
	chip(root, "New", "NEW", MINT, 15, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 10, 0, -12), FontFace = HEAD, Rotation = 10, Visible = false })
	eventChip(root)
	CardDecor.Build(root, c, photo) -- the v2 rarity looks + level stars
	return root
end

-- The back of every photocard (design board "15 · Card back options", A · Holo emblem), 260×380.
local function cardBack(parent: Instance, name: string): Frame
	local back = new("Frame", { Name = name, Size = UDim2.fromOffset(260, 380), BackgroundColor3 = PINK }, parent)
	corner(back, 18)
	stroke(back, 5)
	local dots = new("Frame", { Name = "Dots", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -20), BackgroundTransparency = 1 }, back)
	for row = 0, 13 do
		for col = 0, 9 do
			local lilac = (row + col) % 2 == 1
			local size = if lilac then 4 else 6
			local d = new("Frame", { Name = "Dot", Position = UDim2.fromOffset(col * 24 + (if row % 2 == 1 then 12 else 0), row * 26), Size = UDim2.fromOffset(size, size), BackgroundColor3 = if lilac then PURPLE else WHITE, BackgroundTransparency = if lilac then 0.3 else 0.45, BorderSizePixel = 0 }, dots)
			corner(d, 3)
		end
	end
	local sheen = new("Frame", { Name = "Sheen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE }, back)
	corner(sheen, 14)
	new("UIGradient", {
		Name = "Foil",
		Rotation = 35,
		Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.45, BLUE), ColorSequenceKeypoint.new(0.6, MINT), ColorSequenceKeypoint.new(1, YELLOW) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 1), NumberSequenceKeypoint.new(0.45, 0.45), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(0.75, 1), NumberSequenceKeypoint.new(1, 1) }),
	}, sheen)
	local inner = new("Frame", { Name = "Inner", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -20), BackgroundTransparency = 1 }, back)
	corner(inner, 12)
	stroke(inner, 3, C("8E5A73"))
	local sealShadow = new("Frame", { Name = "SealShadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 6, 0.44, 6), Size = UDim2.fromOffset(170, 170), BackgroundColor3 = INK }, back)
	corner(sealShadow, 85)
	local seal = new("Frame", { Name = "Seal", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromOffset(170, 170), Rotation = -6, BackgroundColor3 = CREAM }, back)
	corner(seal, 85)
	stroke(seal, 5)
	local star = new("Frame", { Name = "Star", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.fromOffset(18, 18), Rotation = 45, BackgroundColor3 = YELLOW }, seal)
	corner(star, 4)
	stroke(star, 2)
	text(seal, "Shadow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 3, 0.5, 5), Size = UDim2.fromOffset(160, 30), FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Text = "K-POPPED!" })
	local word = text(seal, "Brand", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 2), Size = UDim2.fromOffset(160, 30), FontFace = HEAD, TextSize = 22, TextColor3 = PINK, TextXAlignment = Enum.TextXAlignment.Center, Text = "K-POPPED!" })
	new("UIStroke", { Color = INK, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual }, word)
	chip(seal, "Photocard", "PHOTOCARD", INK, 9, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 24), TextColor3 = CREAM })
	for k, spec in { { 24, 26, YELLOW, -12 }, { 222, 32, CREAM, 14 }, { 28, 284, BLUE, -8 }, { 220, 278, MINT, 18 } } do
		local deco = new("Frame", { Name = "Deco" .. k, Position = UDim2.fromOffset(spec[1], spec[2]), Size = UDim2.fromOffset(16, 16), Rotation = 45 + spec[4], BackgroundColor3 = spec[3] }, back)
		corner(deco, 3)
		stroke(deco, 2)
	end
	local ribbon = new("Frame", { Name = "Ribbon", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = INK, BorderSizePixel = 0 }, back)
	text(ribbon, "Label", { Size = UDim2.fromScale(1, 1), FontFace = BODY, TextSize = 11, TextColor3 = YELLOW, TextXAlignment = Enum.TextXAlignment.Center, Text = "O F F I C I A L   P H O T O C A R D" })
	return back
end

-- a small card in a wrapper of size w (the face shrunk with a UIScale), for the tray and summary
local function miniFace(parent: Instance, name: string, w: number): Frame
	local scale = w / 260
	local wrap = new("Frame", { Name = name, Size = UDim2.fromOffset(w, math.floor(380 * scale)), BackgroundTransparency = 1 }, parent)
	local face = cardFace(wrap, "Face")
	new("UIScale", { Scale = scale }, face)
	return wrap
end

-- [[ Backdrop ]]

local function backdrop(root: Frame)
	local bg = new("Frame", { Name = "Backdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, root)
	bg.Active = true
	new("UIGradient", {
		Color = ColorSequence.new(C("3B2F66"), C("221C36")),
		Rotation = 90,
		Offset = Vector2.new(0, 0.05),
	}, bg)
	for k, spec in { { 980, 0.975 }, { 720, 0.97 }, { 470, 0.965 } } do
		local ring = new("Frame", { Name = "Ring" .. k, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 330), Size = UDim2.fromOffset(spec[1], spec[1]), BackgroundColor3 = CREAM, BackgroundTransparency = spec[2], BorderSizePixel = 0 }, root)
		corner(ring, spec[1] / 2)
	end
end

-- [[ 2 · Pick your bias ]]

local function bias(root: Frame)
	local page = new("Frame", { Name = "Bias", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	-- (headings sit below Roblox's top bar buttons, like the Packs page)
	text(page, "Title", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(500, 34), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, Text = "Pick your bias" })
	soft(page, "Sub", { Position = UDim2.fromOffset(40, 98), Size = UDim2.fromOffset(700, 20), Text = "Your bias is twice as likely in their group's pulls and earns more in your binder." })
	closeButton(page, 1214, 79)

	chip(page, "GroupStep", "1 · Group", CREAM, 13, { Position = UDim2.fromOffset(40, 136) })
	soft(page, "GroupsLabel", { Position = UDim2.fromOffset(132, 136), Size = UDim2.fromOffset(220, 22), Text = "Which group do you stan?" })

	-- the group list, like the binder's: search, All / Girls / Boys, then a row per group
	local side = new("Frame", { Name = "Groups", Position = UDim2.fromOffset(40, 170), Size = UDim2.fromOffset(306, 526), BackgroundTransparency = 1 }, page)
	local search = new("Frame", { Name = "Search", Size = UDim2.fromOffset(296, 38), BackgroundColor3 = CREAM, BackgroundTransparency = 0.92 }, side)
	corner(search, 11)
	stroke(search, 2, CREAM, 0.8)
	local glass = new("Frame", { Name = "Glass", Position = UDim2.fromOffset(12, 11), Size = UDim2.fromOffset(11, 11), BackgroundTransparency = 1 }, search)
	corner(glass, 6)
	stroke(glass, 2, CREAM, 0.25)
	new("Frame", { Name = "Handle", Position = UDim2.fromOffset(9, 11), Size = UDim2.fromOffset(6, 2), Rotation = 45, BackgroundColor3 = CREAM, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, glass)
	new("TextBox", {
		Name = "Box",
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = BODY_BOLD,
		TextSize = 15,
		TextColor3 = CREAM,
		PlaceholderText = "Find a group",
		PlaceholderColor3 = C("BDB6CF"),
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
	}, search)

	local filters = new("Frame", { Name = "Filters", Position = UDim2.fromOffset(0, 46), Size = UDim2.fromOffset(296, 28), BackgroundTransparency = 1 }, side)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, filters)
	for i, spec in { { "All", "All" }, { "Girl", "Girls" }, { "Boy", "Boys" } } do
		local b = new("TextButton", { Name = spec[1], LayoutOrder = i, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), BackgroundColor3 = CREAM, BackgroundTransparency = if i == 1 then 0 else 0.9, FontFace = BODY, TextSize = 14, TextColor3 = if i == 1 then INK else CREAM, Text = spec[2], AutoButtonColor = false }, filters)
		corner(b, 10)
		stroke(b, 2, if i == 1 then INK else CREAM, if i == 1 then 0 else 0.75)
		pad(b, 13)
	end

	local groups = new("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(0, 84),
		Size = UDim2.fromOffset(306, 442),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = CREAM,
		ScrollBarImageTransparency = 0.6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, side)
	pad(groups, 0, 10, 2, 8)
	new("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, groups)
	text(groups, "Empty", { Size = UDim2.fromOffset(286, 40), TextColor3 = CREAM, TextTransparency = DIM, FontFace = BODY_BOLD, TextSize = 14, Text = "No groups match that", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 9999, Visible = false })

	-- a group row (cloned per group; the picked one is yellow with a shadow)
	local row = new("Frame", { Name = "Template", Size = UDim2.fromOffset(288, 52), BackgroundTransparency = 1, Visible = false }, groups)
	local rowShadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(4, 4), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, Visible = false }, row)
	corner(rowShadow, 12)
	local g = new("TextButton", { Name = "Button", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = CREAM, BackgroundTransparency = 0.95, Text = "", AutoButtonColor = false }, row)
	corner(g, 12)
	stroke(g, 2, CREAM, 0.9)
	local icon = new("ImageLabel", { Name = "Icon", Position = UDim2.fromOffset(10, 9), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = PINK, ScaleType = Enum.ScaleType.Crop, Image = "" }, g)
	corner(icon, 8)
	stroke(icon, 2)
	text(icon, "Initial", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 16, Text = "B", TextXAlignment = Enum.TextXAlignment.Center })
	text(g, "Label", { Position = UDim2.fromOffset(54, 7), Size = UDim2.fromOffset(170, 20), TextSize = 15, TextColor3 = CREAM, Text = "BLACKPINK", RichText = true, TextTruncate = Enum.TextTruncate.AtEnd })
	text(g, "Members", { Position = UDim2.fromOffset(54, 27), Size = UDim2.fromOffset(170, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = CREAM, TextTransparency = DIM, Text = "4 members" })
	text(g, "Gen", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(60, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = CREAM, TextTransparency = DIM, Text = "3rd gen", TextXAlignment = Enum.TextXAlignment.Right })

	chip(page, "MemberStep", "2 · Member", PINK, 13, { Position = UDim2.fromOffset(420, 136) })
	soft(page, "MembersLabel", { Position = UDim2.fromOffset(530, 136), Size = UDim2.fromOffset(600, 22), Text = "BTS · tap your bias" })
	local members = new("ScrollingFrame", {
		Name = "Members",
		Position = UDim2.fromOffset(414, 160),
		Size = UDim2.fromOffset(830, 230),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = CREAM,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.X,
	}, page)
	pad(members, 6, 10, 26, 10)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, members)
	local m = new("TextButton", { Name = "Template", Visible = false, Size = UDim2.fromOffset(98, 160), BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false }, members)
	corner(m, 12)
	stroke(m, 3)
	local photo = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(7, 7), Size = UDim2.new(1, -14, 1, -40), BackgroundColor3 = BLUE, ClipsDescendants = true }, m)
	corner(photo, 8)
	stroke(photo, 3)
	silhouette(photo, 0.42, 1)
	local memberArt = new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "" }, photo)
	corner(memberArt, 8) -- (ClipsDescendants clips square: the photo needs its own corners)
	text(m, "Label", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -6), Size = UDim2.new(1, -12, 0, 22), FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
	chip(m, "MyBias", "MY BIAS", RED, 11, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -18), TextColor3 = CREAM, Visible = false, ZIndex = 3 })

	local perksShadow = new("Frame", { Name = "PerksShadow", Position = UDim2.fromOffset(426, 416), Size = UDim2.fromOffset(812, 172), BackgroundColor3 = INK }, page)
	corner(perksShadow, 16)
	local perks = new("Frame", { Name = "Perks", Position = UDim2.fromOffset(420, 410), Size = UDim2.fromOffset(812, 172), BackgroundColor3 = CREAM }, page)
	corner(perks, 16)
	stroke(perks, 4)
	text(perks, "YourBias", { Position = UDim2.fromOffset(24, 20), Size = UDim2.fromOffset(240, 18), TextSize = 13, TextColor3 = MUTED, Text = "Your bias" })
	text(perks, "BiasName", { Position = UDim2.fromOffset(24, 44), Size = UDim2.fromOffset(250, 40), FontFace = HEAD, TextSize = 32, Text = "Jimin", TextTruncate = Enum.TextTruncate.AtEnd })
	text(perks, "Group", { Position = UDim2.fromOffset(24, 90), Size = UDim2.fromOffset(250, 20), TextSize = 14, TextColor3 = C("4A4458"), Text = "BTS · ARMY" })
	for i, spec in { { "Weight", YELLOW, "2×" }, { "Earn", MINT, "+50%" }, { "Tag", BLUE, "TAG" } } do
		local row = new("Frame", { Name = "Perk" .. spec[1], Position = UDim2.fromOffset(300, 22 + (i - 1) * 44), Size = UDim2.fromOffset(490, 34), BackgroundTransparency = 1 }, perks)
		chip(row, "Tag", spec[3], spec[2], 13, { Position = UDim2.fromOffset(0, 5), Size = UDim2.fromOffset(62, 24), AutomaticSize = Enum.AutomaticSize.None })
		text(row, "Line", { Position = UDim2.fromOffset(76, 0), Size = UDim2.new(1, -76, 1, 0), TextSize = 15, Text = "" })
	end
	soft(page, "Note", { Position = UDim2.fromOffset(420, 626), Size = UDim2.fromOffset(500, 26), Text = "You can change your bias once a week." })
	button(page, "Confirm", 1104, 642, 256, 58, PINK, "THIS IS MY BIAS", 18)
	soft(page, "GroupsNote", { Position = UDim2.fromOffset(420, 664), Size = UDim2.fromOffset(500, 22), TextSize = 12, Text = "More groups and albums arrive with updates." })
end

-- [[ 22 · Packs: free, gen and group packs ]]

local ODDS_ROWS = 7 -- every rarity, One of One included

-- a pack price: a coin and the amount, for the gen and group tiles
local function priceRow(parent: Instance, name: string, x: number, y: number, w: number, colour: Color3?)
	local row = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 20), BackgroundTransparency = 1 }, parent)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, row)
	text(row, "Amount", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), TextSize = 15, TextColor3 = colour or CREAM, Text = "400", LayoutOrder = 2 })
	return row
end

-- a small underlined "Odds" link: hover (or tap) shows that pack's odds popover
local function oddsLink(parent: Instance, x: number, y: number, colour: Color3?): TextButton
	local link = new("TextButton", { Name = "Odds", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, FontFace = BODY, TextSize = 13, TextColor3 = colour or CREAM, TextTransparency = 0.2, Text = "Odds", AutoButtonColor = false }, parent)
	new("Frame", { Name = "Underline", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = colour or CREAM, BackgroundTransparency = 0.5, BorderSizePixel = 0 }, link)
	return link
end

local function shop(root: Frame)
	local page = new("Frame", { Name = "Shop", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	-- (everything sits below y 56 on the left: Roblox's own buttons are in the top-left corner)
	text(page, "Title", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(500, 34), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, Text = "Packs" })
	soft(page, "Sub", { Position = UDim2.fromOffset(40, 98), Size = UDim2.fromOffset(600, 20), Text = "5 cards a pack. The best one is always last." })
	closeButton(page, 1214, 79)
	balance(page, 1176, 60, true)
	soft(page, "Blocked", { Position = UDim2.fromOffset(420, 98), Size = UDim2.fromOffset(500, 20), Text = "Photocard packs aren't available for your account.", Visible = false })

	-- ×1 / ×5 / ×10 (paid packs) and Rarities, centred at the top
	local cluster = new("Frame", { Name = "Controls", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 60), Size = UDim2.fromOffset(480, 38), BackgroundTransparency = 1 }, page)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, cluster)
	local counts = new("Frame", { Name = "Counts", LayoutOrder = -2, Size = UDim2.fromOffset(186, 38), BackgroundColor3 = CREAM, BackgroundTransparency = 0.9 }, cluster)
	corner(counts, 12)
	stroke(counts, 2, CREAM, 0.75)
	pad(counts, 3, 3, 3, 3)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, counts)
	for i, n in { 1, 5, 10 } do
		local b = new("TextButton", { Name = "X" .. n, Size = UDim2.fromOffset(58, 32), BackgroundColor3 = CREAM, BackgroundTransparency = if i == 1 then 0 else 1, FontFace = BODY, TextSize = 15, TextColor3 = if i == 1 then INK else CREAM, Text = "×" .. n, AutoButtonColor = false, LayoutOrder = i }, counts)
		corner(b, 9)
	end
	ghost(cluster, "Odds", "Rarities", 14, { LayoutOrder = -1, Size = UDim2.fromOffset(0, 38) })
	biasButton(cluster)
	Build.LuckChip(page.Parent)

	-- the main column scrolls (design board "26 · Packs v3"); the premium sidebar beside it
	local main = new("ScrollingFrame", {
		Name = "Main",
		Position = UDim2.fromOffset(30, 126),
		Size = UDim2.fromOffset(874, 594),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		ScrollBarImageTransparency = 1,
		CanvasSize = UDim2.fromOffset(0, 1070),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, page)

	-- free packs: a banner across the top
	local freeShadow = new("Frame", { Name = "FreeShadow", Position = UDim2.fromOffset(17, 17), Size = UDim2.fromOffset(836, 150), BackgroundColor3 = INK }, main)
	corner(freeShadow, 20)
	local free = new("Frame", { Name = "Free", Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(836, 150), BackgroundColor3 = CREAM }, main)
	corner(free, 20)
	stroke(free, 4)
	local stack = new("Frame", { Name = "Stack", Position = UDim2.fromOffset(18, 10), Size = UDim2.fromOffset(130, 130), BackgroundTransparency = 1 }, free)
	for k = 1, 3 do
		local sl = sleeveArt(stack, "Sleeve" .. k)
		sl.Position = UDim2.fromOffset((k - 1) * 12, (3 - k) * 8)
		sl.Scale.Scale = 0.42
		sl.Disc.Visible = false
		sl.Sleeve.BackgroundColor3 = MINT
		sl.Sleeve.Band.Label.Text = "FREE"
		sl.Sleeve.Sticker.Count.Text = "×1"
	end
	chip(free, "Badge", "FREE", MINT, 13, { Position = UDim2.fromOffset(170, 16), FontFace = HEAD })
	text(free, "Count", { Position = UDim2.fromOffset(234, 14), Size = UDim2.fromOffset(260, 28), FontFace = HEAD, TextSize = 22, Text = "4 free packs" })
	text(free, "Line", { Position = UDim2.fromOffset(170, 48), Size = UDim2.fromOffset(330, 20), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = "1 card each. Any rarity can turn up. Pick a gen:" })
	local gens = new("Frame", { Name = "Gens", Position = UDim2.fromOffset(170, 78), Size = UDim2.fromOffset(330, 30), BackgroundTransparency = 1 }, free)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, gens)
	for i, g in { "Any", "2nd", "3rd", "4th", "5th" } do
		local b = new("TextButton", { Name = g, Size = UDim2.fromOffset(54, 30), BackgroundColor3 = if i == 1 then INK else CREAM, FontFace = BODY, TextSize = 13, TextColor3 = if i == 1 then CREAM else INK, Text = g, AutoButtonColor = false, LayoutOrder = i }, gens)
		corner(b, 9)
		stroke(b, 2)
	end
	button(free, "Open", 604, 40, 168, 46, MINT, "OPEN", 16)
	local all = new("TextButton", { Name = "OpenAll", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(756, 40), Size = UDim2.fromOffset(116, 46), BackgroundColor3 = CREAM, FontFace = BODY, TextSize = 14, TextColor3 = INK, Text = "Open all 4", AutoButtonColor = false }, free)
	corner(all, 12)
	stroke(all, 3)
	text(free, "Timer", { Position = UDim2.fromOffset(520, 82), Size = UDim2.fromOffset(200, 18), TextSize = 12, Text = "Next free pack in 1h 12m" })
	text(free, "Cap", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(764, 82), Size = UDim2.fromOffset(110, 18), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "holds up to 3" })
	oddsLink(free, 816, 81, INK)
	local ftrack = new("Frame", { Name = "Track", Position = UDim2.fromOffset(520, 108), Size = UDim2.fromOffset(296, 10), BackgroundColor3 = C("EDE5D6") }, free)
	corner(ftrack, 5)
	stroke(ftrack, 2)
	local ffill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, ftrack)
	corner(ffill, 5)

	local function sectionHead(name: string, y: number, title: string, line: string): Frame
		local h = new("Frame", { Name = name, Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(836, 30), BackgroundTransparency = 1 }, main)
		text(h, "Title", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), FontFace = HEAD, TextSize = 19, TextColor3 = CREAM, Text = title })
		soft(h, "Line", { Position = UDim2.fromOffset(200, 0), Size = UDim2.fromOffset(560, 30), TextSize = 13, Text = line })
		return h
	end
	-- a pack tile: sleeve, a row (label + Odds), the price, Buy
	local function packTile(parent: Instance, name: string, w: number, h: number): Frame
		local tile = new("TextButton", { Name = name, Size = UDim2.fromOffset(w, h), BackgroundColor3 = CREAM, BackgroundTransparency = 0.94, Text = "", AutoButtonColor = false }, parent)
		corner(tile, 16)
		stroke(tile, 2, CREAM, 0.86)
		local sl = sleeveArt(tile, "Pack")
		local scale = (w - 20) / 250
		sl.Position = UDim2.fromOffset(10, 10)
		sl.Scale.Scale = scale
		sl.Disc.Visible = false
		sl.Sleeve.Sticker.Count.Text = "×5"
		local y = 10 + math.floor(250 * scale) + 8
		text(tile, "Label", { Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(w - 64, 18), TextSize = 12, TextColor3 = CREAM, TextTruncate = Enum.TextTruncate.AtEnd, Text = "9 groups" })
		oddsLink(tile, w - 10, y)
		priceRow(tile, "Price", 10, y + 22, w - 20).UIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		button(tile, "Buy", w / 2 + 1, h - 26, w - 22, 34, YELLOW, "BUY", 13)
		return tile
	end

	-- mixes & gens (gen packs, and the girl / boy / every-group mixes)
	sectionHead("MixHead", 186, "Mixes & gens", "Cards from lots of groups in one pack")
	local genRow = new("Frame", { Name = "GenPacks", Position = UDim2.fromOffset(10, 222), Size = UDim2.fromOffset(836, 214), BackgroundTransparency = 1 }, main)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, genRow)
	for i, g in { "2nd", "3rd", "4th", "5th", "Girl", "Boy", "All" } do
		local tile = packTile(genRow, g, 112, 214)
		tile.LayoutOrder = i
		tile.Pack.Sleeve.Band.Label.Text = if i <= 4 then string.upper(g) .. " GEN" elseif g == "All" then "SHUFFLE" else string.upper(g) .. "S"
	end

	-- your favourites: your bias's group and the groups you star, always on sale
	sectionHead("FavHead", 458, "Your favourites", "Your bias and up to 2 starred groups, always on sale")
	local favs = new("Frame", { Name = "Favs", Position = UDim2.fromOffset(10, 496), Size = UDim2.fromOffset(836, 250), BackgroundTransparency = 1 }, main)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, favs)
	local function groupTemplate(parent: Instance, w: number, h: number)
		local tile = packTile(parent, "Template", w, h)
		tile.Visible = false
		-- the group's name (the sleeve shows its art, with no name band)
		tile.Label.Text = "BLACKPINK"
		tile.Label.FontFace = HEAD
		tile.Label.TextScaled = true
		new("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 8 }, tile.Label)
		local pin = new("TextButton", { Name = "Pin", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(w - 14 - 23, 16 + 11), Size = UDim2.fromOffset(46, 22), BackgroundColor3 = INK, FontFace = BODY, TextSize = 11, TextColor3 = CREAM, Text = "+ PIN", AutoButtonColor = false, ZIndex = 3 }, tile)
		corner(pin, 8)
		stroke(pin, 2, CREAM, 0.6)
		chip(tile, "Bias", "YOUR BIAS", PINK, 10, { Position = UDim2.fromOffset(-6, -12), Rotation = -4, Visible = false, ZIndex = 3 })
		return tile
	end
	groupTemplate(favs, 150, 250)
	local empty = new("Frame", { Name = "Empty", Size = UDim2.fromOffset(150, 250), BackgroundTransparency = 1, LayoutOrder = 99 }, favs)
	corner(empty, 16)
	stroke(empty, 2, CREAM, 0.7)
	soft(empty, "Hint", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), TextSize = 13, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "Pin a group from Today's groups to keep its pack here" })

	-- today's groups: the rotation
	local th = sectionHead("TodayHead", 770, "Today's groups", "6 groups a day. Pick exactly who you get.")
	local rot = new("Frame", { Name = "NewGroups", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BackgroundTransparency = 0.9 }, th)
	corner(rot, 10)
	stroke(rot, 2, CREAM, 0.75)
	pad(rot, 12)
	text(rot, "Label", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), TextSize = 13, TextColor3 = CREAM, Text = "New groups in 5h 12m" })
	local today = new("Frame", { Name = "Today", Position = UDim2.fromOffset(10, 808), Size = UDim2.fromOffset(836, 236), BackgroundTransparency = 1 }, main)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, today)
	groupTemplate(today, 134, 236)

	-- the sidebar: premium packs, the guarantee, unopened packs
	local side = new("ScrollingFrame", {
		Name = "Side",
		Position = UDim2.fromOffset(920, 126),
		Size = UDim2.fromOffset(334, 594),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		ScrollBarImageTransparency = 1,
		CanvasSize = UDim2.fromOffset(0, 934),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, page)
	local prem = new("Frame", { Name = "Premium", Position = UDim2.fromOffset(4, 10), Size = UDim2.fromOffset(316, 690), BackgroundColor3 = INK, BackgroundTransparency = 0.6 }, side)
	corner(prem, 20)
	stroke(prem, 2, PURPLE, 0.4)
	text(prem, "Title", { Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(280, 26), FontFace = HEAD, TextSize = 19, TextColor3 = CREAM, Text = "Premium packs" })
	soft(prem, "Line", { Position = UDim2.fromOffset(16, 40), Size = UDim2.fromOffset(280, 18), TextSize = 12, Text = "Much better odds. 5 cards each." })
	for i, spec in { { "photobook", "PHOTOBOOK", YELLOW }, { "limited", "LIMITED", LILAC }, { "fansign", "FANSIGN", CREAM } } do
		local card = new("Frame", { Name = spec[1], Position = UDim2.fromOffset(12, 68 + (i - 1) * 168), Size = UDim2.fromOffset(292, 156), BackgroundColor3 = CREAM, BackgroundTransparency = 0.94 }, prem)
		corner(card, 16)
		stroke(card, 2, CREAM, 0.86)
		local sl = sleeveArt(card, "Pack")
		sl.Position = UDim2.fromOffset(12, 12)
		sl.Scale.Scale = 0.28
		sl.Disc.Visible = false
		sl.Sleeve.BackgroundColor3 = spec[3]
		sl.Sleeve.Band.Label.Text = spec[2]
		sl.Sleeve.Sticker.Count.Text = "×5"
		text(card, "Title", { Position = UDim2.fromOffset(96, 12), Size = UDim2.fromOffset(186, 22), FontFace = HEAD, TextSize = 16, TextColor3 = CREAM, Text = "Photobook Pack" })
		text(card, "Line", { Position = UDim2.fromOffset(96, 36), Size = UDim2.fromOffset(186, 32), TextSize = 12, TextColor3 = YELLOW, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Last card is Store Benefit or better" })
		oddsLink(card, 140, 70)
		button(card, "Buy", 96, 124, 170, 38, MINT, "", 14, COIN)
		button(card, "Robux", 236, 124, 96, 38, CREAM, "R$ 24", 14)
	end
	text(prem, "Guarantee", { Position = UDim2.fromOffset(16, 580), Size = UDim2.fromOffset(200, 18), TextSize = 13, TextColor3 = CREAM, Text = "Polaroid guarantee" })
	text(prem, "GuaranteeCount", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(300, 580), Size = UDim2.fromOffset(80, 18), TextSize = 13, TextColor3 = BLUE, TextXAlignment = Enum.TextXAlignment.Right, Text = "0 / 100" })
	local gtrack = new("Frame", { Name = "GuaranteeTrack", Position = UDim2.fromOffset(16, 604), Size = UDim2.fromOffset(284, 8), BackgroundColor3 = CREAM, BackgroundTransparency = 0.85, BorderSizePixel = 0 }, prem)
	corner(gtrack, 4)
	local gfill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = BLUE, BorderSizePixel = 0 }, gtrack)
	corner(gfill, 4)
	soft(prem, "GuaranteeNote", { Position = UDim2.fromOffset(16, 618), Size = UDim2.fromOffset(284, 60), TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Go 99 premium packs without a Signed Polaroid and the next one ends with one." })

	local unopened = new("Frame", { Name = "Unopened", Position = UDim2.fromOffset(4, 716), Size = UDim2.fromOffset(316, 204), BackgroundColor3 = INK, BackgroundTransparency = 0.6 }, side)
	corner(unopened, 20)
	stroke(unopened, 2, PURPLE, 0.4)
	text(unopened, "Title", { Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(280, 26), FontFace = HEAD, TextSize = 19, TextColor3 = CREAM, Text = "Unopened" })
	soft(unopened, "Line", { Position = UDim2.fromOffset(16, 40), Size = UDim2.fromOffset(280, 18), TextSize = 12, Text = "Tickets open 1 card · gen packs open 5" })
	Build.UnopenedRows(unopened)
	-- the premium cards: room for their art, then each its own art in its own pastel
	premiumLayout(prem)
	for key in PREMIUM_LOOK do
		premiumCard(prem[key], key)
	end

	-- one pack's odds, shown by hovering (or tapping) its Odds link: each card, and the last one
	local pop = new("Frame", { Name = "Popover", Size = UDim2.fromOffset(330, 326), BackgroundColor3 = INK, Visible = false, ZIndex = 20 }, page)
	corner(pop, 16)
	stroke(pop, 3, CREAM, 0.7)
	pad(pop, 16, 16, 14, 12)
	text(pop, "Title", { Size = UDim2.fromOffset(298, 22), FontFace = HEAD, TextSize = 16, TextColor3 = CREAM, Text = "BTS pack", TextTruncate = Enum.TextTruncate.AtEnd })
	local ph = new("Frame", { Name = "Header", Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(298, 16), BackgroundTransparency = 1 }, pop)
	soft(ph, "Each", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -86, 0, 0), Size = UDim2.fromOffset(90, 16), TextSize = 11, TextXAlignment = Enum.TextXAlignment.Right, Text = "CARDS 1-4" })
	text(ph, "Last", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(80, 16), TextSize = 11, TextColor3 = YELLOW, TextXAlignment = Enum.TextXAlignment.Right, Text = "LAST" })
	for i = 1, ODDS_ROWS do
		local r = new("Frame", { Name = "Row" .. i, Position = UDim2.fromOffset(0, 50 + (i - 1) * 26), Size = UDim2.fromOffset(298, 24), BackgroundTransparency = 1 }, pop)
		local dot = new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = WHITE }, r)
		corner(dot, 6)
		stroke(dot, 2, CREAM, 0.6)
		new("UIGradient", { Name = "Foil", Enabled = false, Rotation = 45 }, dot)
		text(r, "Label", { Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(120, 24), TextSize = 14, TextColor3 = CREAM, Text = "Standard" })
		soft(r, "Each", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -86, 0, 0), Size = UDim2.fromOffset(90, 24), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = "55%" })
		text(r, "Last", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(80, 24), TextSize = 14, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Right, Text = "50%" })
	end
	new("Frame", { Name = "Rule", Position = UDim2.fromOffset(0, 236), Size = UDim2.fromOffset(298, 1), BackgroundColor3 = CREAM, BackgroundTransparency = 0.8, BorderSizePixel = 0 }, pop)
	soft(pop, "Note", { Position = UDim2.fromOffset(0, 244), Size = UDim2.fromOffset(298, 54), TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
	setZ(pop, 20)

	-- the odds sheet (a paid random item: the odds are one tap away before you pay)
	local sheet = new("Frame", { Name = "OddsSheet", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 10 }, page)
	local dim = new("TextButton", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = INK, BackgroundTransparency = 0.35, Text = "", AutoButtonColor = false, ZIndex = 10 }, sheet)
	dim.BorderSizePixel = 0
	-- the Rarities sheet: every rarity, rarest first, explained (design: SHUFFLED's Rarities)
	local panelShadow = new("Frame", { Name = "PanelShadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(648, 378), Size = UDim2.fromOffset(680, 620), BackgroundColor3 = INK, ZIndex = 10 }, sheet)
	corner(panelShadow, 20)
	local panel = new("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 370), Size = UDim2.fromOffset(680, 620), BackgroundColor3 = CREAM, ZIndex = 10 }, sheet)
	corner(panel, 20)
	stroke(panel, 4)
	text(panel, "Title", { Position = UDim2.fromOffset(24, 18), Size = UDim2.fromOffset(400, 30), FontFace = HEAD, TextSize = 24, Text = "Rarities" })
	text(panel, "Line", { Position = UDim2.fromOffset(24, 50), Size = UDim2.fromOffset(520, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = "From rarest to most common. The same odds in every pack." })
	local close = button(panel, "Close", 640, 40, 40, 40, RED, "X", 18, nil, 0)
	close.ZIndex = 11
	local list = new("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(16, 80),
		Size = UDim2.fromOffset(648, 446),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = INK,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, panel)
	pad(list, 4, 12, 4, 8)
	new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local row = new("Frame", { Name = "Template", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = WHITE, Visible = false }, list)
	corner(row, 14)
	stroke(row, 3)
	pad(row, 92, 14, 12, 12)
	Build.OddsCard(row)
	local body = new("Frame", { Name = "Body", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, row)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	text(body, "Heading", { Size = UDim2.new(1, 0, 0, 22), FontFace = HEAD, TextSize = 18, Text = "Signed Polaroid", LayoutOrder = 1 })
	text(body, "Blurb", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextWrapped = true, Text = "", LayoutOrder = 2 })
	local chips = new("Frame", { Name = "Chips", Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = 3 }, body)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	for k, colour in { LILAC, YELLOW, MINT, PINK } do
		local c = chip(chips, "Chip" .. k, "", colour, 11, { LayoutOrder = k })
		c.Size = UDim2.fromOffset(0, 24)
	end
	-- your bias: a boost on top, not odds of its own
	local boost = new("Frame", { Name = "Boost", Position = UDim2.fromOffset(20, 538), Size = UDim2.fromOffset(640, 64), BackgroundColor3 = PINK }, panel)
	corner(boost, 12)
	stroke(boost, 3)
	text(boost, "Tag", { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(50, 64), FontFace = HEAD, TextSize = 22, Text = "2×" })
	text(boost, "Line", { Position = UDim2.fromOffset(70, 0), Size = UDim2.fromOffset(560, 64), TextSize = 13, TextWrapped = true, Text = "Bias boost: Jimin is 2× as likely as the rest of BTS in BTS packs. Copies level a card up: 3 copies make it Gold (2× earnings), 5 make it Rainbow (4×)." })
	setZ(panel, 11)
	setZ(panelShadow, 10)
end

-- [[ The rare reveals (design board "42 · Rare reveals") ]]
-- Lucky Draw and up each get their own moment (AlbumsController plays them). Everything sits
-- in Pull.Fx (behind the card) and Pull.FxTop (over it), hidden; the card is at (640, 300),
-- 260×380.
--   Night      One of One: the stage goes dark, star dots fade in
--   Glow       a soft glow behind the card back (gold / pink-silver / rainbow by rarity)
--   Charge     Polaroid: a white ring round the back that blinks like a flash charging, + Ready
--   Coins      Lucky Draw: gold coins that burst out and fall
--   Spot       Fansign: a soft pink spotlight; Hearts float up past the card; Leaks puff
--              out of the back's edges; Scribble: a white marker signature across the stage
--   Shock      One of One: the shockwave ring; Big: ONE OF ONE in gold; Dust: rising gold
--   Holder.Back.Cracks  One of One: rainbow light cracking through the back
local SCRIBBLE = "rbxassetid://110658120687997" -- a white marker squiggle (assets/UI/Cards/Scribble.png)
local GLOW = "rbxassetid://80565779904016" -- soft rounded glow, 9-slice (assets/UI/Cards/Glow.png)
local RADIAL = "rbxassetid://97414923574122" -- soft round falloff (assets/UI/Cards/Radial.png)
local TextService = game:GetService("TextService")

-- a straight line from (x1, y1) to (x2, y2) in its parent's px
local function line(parent: Instance, x1: number, y1: number, x2: number, y2: number, colour: Color3, width: number)
	local dx, dy = x2 - x1, y2 - y1
	local bar = new("Frame", { Name = "Line", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2), Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + width, width), Rotation = math.deg(math.atan2(dy, dx)), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(bar, width // 2)
end

function Build.RevealFx(page: Frame)
	local old = page:FindFirstChild("Fx")
	if old then
		old:Destroy()
	end
	local oldTop = page:FindFirstChild("FxTop")
	if oldTop then
		oldTop:Destroy()
	end
	-- (behind the card: Night, Glow, Spot, Hearts; the rest goes over it, in FxTop)
	local fx = new("Frame", { Name = "Fx", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 0 }, page)
	local top = new("Frame", { Name = "FxTop", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 9 }, page)

	local night = new("Frame", { Name = "Night", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("07060C"), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0, Visible = false }, fx)
	-- a violet haze round the card (the mock-up's radial night), then 44 single stars that
	-- fade in and twinkle one by one (Reveal)
	new("ImageLabel", { Name = "Haze", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1500, 1100), BackgroundTransparency = 1, Image = RADIAL, ImageColor3 = C("1D1636"), ImageTransparency = 1, ZIndex = 0 }, night)
	local stars = new("Frame", { Name = "Stars", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1400, 800), BackgroundTransparency = 1, ZIndex = 0 }, night)
	local seed = Random.new(11)
	for i = 1, 44 do
		local size = if i % 5 == 0 then 4 elseif i % 2 == 0 then 3 else 2
		local star = new("Frame", { Name = "Star" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(seed:NextInteger(10, 1390), seed:NextInteger(10, 790)), Size = UDim2.fromOffset(size, size), BackgroundColor3 = if i % 6 == 0 then C("FFE7A0") else WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0 }, stars)
		corner(star, 2)
		star:SetAttribute("Phase", seed:NextNumber(0, math.pi * 2))
	end

	local glow = new("ImageLabel", { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(260 + 200, 380 + 200), BackgroundTransparency = 1, Image = GLOW, ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(48, 48, 80, 80), SliceScale = 1.6, ImageTransparency = 1, ZIndex = 0, Visible = false }, fx)
	new("UIGradient", { Name = "Colour", Rotation = 45 }, glow)

	local spot = new("ImageLabel", { Name = "Spot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 320), Size = UDim2.fromOffset(820, 980), BackgroundTransparency = 1, Image = RADIAL, ImageColor3 = PINK, ImageTransparency = 1, ZIndex = 0, Visible = false }, fx)
	spot:SetAttribute("Shown", 0.45)

	local hearts = new("Frame", { Name = "Hearts", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, ZIndex = 0, Visible = false }, fx)
	for i, spec in { { 420, 26 }, { 480, 18 }, { 545, 32 }, { 600, 20 }, { 690, 28 }, { 745, 18 }, { 810, 30 }, { 870, 22 }, { 515, 16 }, { 770, 24 } } do
		local h = text(hearts, "Heart" .. i, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(spec[1], 760), Size = UDim2.fromOffset(spec[2] * 2, spec[2] * 2), FontFace = HEAD, TextSize = spec[2] * 1.4, TextColor3 = PINK, TextXAlignment = Enum.TextXAlignment.Center, Text = "♥", ZIndex = 0 })
		new("UIStroke", { Color = INK, Thickness = 2 }, h)
		h:SetAttribute("Delay", (i - 1) * 0.09)
	end
	local leaks = new("Frame", { Name = "Leaks", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, ZIndex = 4, Visible = false }, top)
	for i, at in { { 512, 200 }, { 770, 270 }, { 600, 110 }, { 520, 400 }, { 760, 420 } } do
		local h = text(leaks, "Leak" .. i, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(at[1], at[2]), Size = UDim2.fromOffset(30, 30), FontFace = HEAD, TextSize = 22, TextColor3 = PINK, TextXAlignment = Enum.TextXAlignment.Center, Text = "♥", TextTransparency = 1, ZIndex = 4 })
		new("UIStroke", { Color = INK, Thickness = 1.5, Transparency = 1 }, h)
		h:SetAttribute("Home", h.Position)
	end
	local scribble = new("ImageLabel", { Name = "Scribble", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 330), Size = UDim2.fromOffset(560, 205), Rotation = -6, BackgroundTransparency = 1, Image = SCRIBBLE, ZIndex = 9, Visible = false }, top)
	-- (drawn on by sliding a hard edge across: Offset.X from -1 to 1)
	new("UIGradient", { Name = "Reveal", Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.499, 0), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 1) }), Offset = Vector2.new(-1, 0) }, scribble)

	local charge = new("Frame", { Name = "Charge", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(272, 392), BackgroundTransparency = 1, ZIndex = 5, Visible = false }, top)
	corner(charge, 22)
	stroke(charge, 7, WHITE, 1)
	text(top, "ChargeText", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 506), Size = UDim2.fromOffset(300, 22), FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold), TextSize = 16, TextColor3 = C("FF8A3D"), TextXAlignment = Enum.TextXAlignment.Center, Text = "●  ●  ●   READY", ZIndex = 5, Visible = false })

	local coins = new("Frame", { Name = "Coins", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, ZIndex = 8, Visible = false }, top)
	for k = 1, 16 do
		local coin = new("Frame", { Name = "Coin" .. k, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = WHITE, ZIndex = 8 }, coins)
		corner(coin, 13)
		stroke(coin, 3)
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("FFF1B8")), ColorSequenceKeypoint.new(0.5, C("E8C15A")), ColorSequenceKeypoint.new(1, C("A87A1E")) }), Rotation = 45 }, coin)
		local inner = new("Frame", { Name = "Inner", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, ZIndex = 8 }, coin)
		corner(inner, 6)
		stroke(inner, 2, C("A87A1E"), 0.2)
	end

	local shock = new("Frame", { Name = "Shock", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 1, ZIndex = 9, Visible = false }, top)
	corner(shock, 300)
	stroke(shock, 10, WHITE, 0)
	-- ONE OF ONE, a label per letter so they can fly in wide apart and close up (the mock-up's
	-- letter-spacing): Reveal tweens Big.Letters.Layout.Padding and pops Big.Scale
	local big = new("Frame", { Name = "Big", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 58), Size = UDim2.fromOffset(1200, 56), BackgroundTransparency = 1, ZIndex = 10, Visible = false }, top)
	new("UIScale", { Name = "Scale" }, big)
	local letters = new("Frame", { Name = "Letters", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 10 }, big)
	new("UIListLayout", { Name = "Layout", FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, letters)
	local gold = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("A87A1E")), ColorSequenceKeypoint.new(0.25, C("FFF1B8")), ColorSequenceKeypoint.new(0.5, C("E8C15A")), ColorSequenceKeypoint.new(0.75, C("FFF1B8")), ColorSequenceKeypoint.new(1, C("A87A1E")) })
	for i, ch in string.split("ONE OF ONE", "") do
		if ch == " " then
			new("Frame", { Name = "Gap" .. i, LayoutOrder = i, Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1 }, letters)
			continue
		end
		local width = TextService:GetTextSize(ch, 44, Enum.Font.GothamBlack, Vector2.new(200, 200)).X + 6
		local l = text(letters, "Letter" .. i, { LayoutOrder = i, Size = UDim2.fromOffset(width, 56), FontFace = HEAD, TextSize = 44, TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Center, Text = ch, ZIndex = 10 })
		l:SetAttribute("FitTextSkip", true)
		new("UIStroke", { Color = INK, Thickness = 4 }, l)
		new("UIGradient", { Name = "Gold", Color = gold }, l)
	end

	local dust = new("Frame", { Name = "Dust", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(260, 380), BackgroundTransparency = 1, ZIndex = 9, Visible = false }, top)
	for i = 1, 10 do
		local mote = new("ImageLabel", { Name = "Mote" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((i - 0.5) / 10, 1), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = RADIAL, ImageColor3 = C("FFD36B"), ZIndex = 9 }, dust)
		mote:SetAttribute("Delay", (i * 0.37) % 3.2)
		local dot = new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = C("FFE7A0"), BorderSizePixel = 0, ZIndex = 9 }, mote)
		corner(dot, 3)
	end

	-- the cracks of rainbow light through the card back (a 150×216 drawing, scaled up)
	local back = page:FindFirstChild("Holder") and page.Holder:FindFirstChild("Back")
	if back then
		local oldCracks = back:FindFirstChild("Cracks")
		if oldCracks then
			oldCracks:Destroy()
		end
		local cracks = new("Frame", { Name = "Cracks", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = back.ZIndex + 1, Visible = false }, back)
		local k = 260 / 150
		for _, path in {
			{ C("FFE07A"), { 75, 20, 68, 60, 82, 80, 70, 120 } },
			{ C("9ED8F5"), { 20, 120, 52, 108, 60, 132, 96, 126 } },
			{ PINK, { 120, 40, 104, 78, 126, 100, 112, 150, 130, 196 } },
			{ MINT, { 30, 190, 56, 170, 50, 150 } },
		} do
			local pts = path[2]
			for i = 1, #pts - 2, 2 do
				line(cracks, pts[i] * k, pts[i + 1] * k, pts[i + 2] * k, pts[i + 3] * k, path[1], 5)
			end
		end
		for _, bar in cracks:GetChildren() do
			bar.ZIndex = back.ZIndex + 1
		end
	end
	return fx, top
end

-- [[ 16–20 · The pull stage ]]

local function pull(root: Frame)
	local page = new("Frame", { Name = "Pull", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	-- tap anywhere on the stage (opens the sleeve, flips the card, moves on)
	local tap = new("TextButton", { Name = "Tap", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, page)
	tap.Selectable = false

	-- (below Roblox's top bar buttons)
	text(page, "Group", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(500, 30), FontFace = HEAD, TextSize = 24, TextColor3 = CREAM, Text = "BTS" })
	soft(page, "Sub", { Position = UDim2.fromOffset(40, 94), Size = UDim2.fromOffset(600, 20), TextSize = 13, Text = "Group pack ×5 · pack 2 of 5 · card 3 of 5" })
	balance(page, 1232, 60, false)
	ghost(page, "Skip", "Skip", 14, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromOffset(1232, 688) })
	soft(page, "Hint", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 676), Size = UDim2.fromOffset(700, 22), TextXAlignment = Enum.TextXAlignment.Center, Text = "Tap for the next card · hold to go fast" })

	-- rare moment: rays turning behind the card, a ring, sparkles, the rarity's name
	local rays = new("Frame", { Name = "Rays", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, Visible = false }, page)
	for i = 1, 8 do
		local ray = new("Frame", { Name = "Ray" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1300, 64), Rotation = (i - 1) * 22.5, BackgroundColor3 = YELLOW, BackgroundTransparency = 0.8, BorderSizePixel = 0 }, rays)
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }) }, ray)
	end
	local ring = new("Frame", { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(440, 440), BackgroundColor3 = PURPLE, BackgroundTransparency = 0.88, Visible = false }, page)
	corner(ring, 220)
	stroke(ring, 4, CREAM, 0.25)
	local sparkles = new("Frame", { Name = "Sparkles", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, page)
	for k, spec in { { 460, 150, YELLOW }, { 840, 130, CREAM }, { 880, 400, BLUE }, { 420, 440, PINK }, { 800, 500, YELLOW }, { 500, 80, MINT }, { 360, 280, CREAM }, { 930, 260, PINK } } do
		local s = new("Frame", { Name = "Sparkle" .. k, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(spec[1], spec[2]), Size = UDim2.fromOffset(14, 14), Rotation = 45, BackgroundColor3 = spec[3] }, sparkles)
		corner(s, 3)
		stroke(s, 2)
	end

	-- 16 · the sleeve
	local pack = sleeveArt(page, "Pack")
	pack.AnchorPoint = Vector2.new(0.5, 0.5)
	pack.Position = UDim2.fromOffset(640, 320)
	pack.Scale.Scale = 1.2
	pack.Visible = false
	-- the strip that tears off: the pack's own top seal (AlbumsController sizes it onto it)
	Build.TearStrip(page)

	-- 17 · the fan of backs (five: one pack)
	local fan = new("Frame", { Name = "Fan", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, page)
	for i = 1, 5 do
		local slot = new("Frame", { Name = "Back" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 320), Size = UDim2.fromOffset(260, 380), BackgroundTransparency = 1 }, fan)
		new("UIScale", { Name = "Scale", Scale = 0.72 }, slot)
		local shadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(9, 9), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK }, slot)
		corner(shadow, 18)
		cardBack(slot, "Art")
	end

	-- 18 · one card at a time: the card (back or face), the binder-page tag, the tray
	local holder = new("Frame", { Name = "Holder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(260, 380), BackgroundTransparency = 1, Visible = false }, page)
	new("UIScale", { Name = "Scale" }, holder)
	local face = cardFace(holder, "Face")
	face.Size = UDim2.fromScale(1, 1)
	local back = cardBack(holder, "Back")
	back.Size = UDim2.fromScale(1, 1)
	back.Visible = false
	setZ(back, 3)

	local rarity = text(page, "Rarity", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(640, 64),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 44),
		BackgroundTransparency = 0,
		BackgroundColor3 = WHITE,
		FontFace = HEAD,
		TextSize = 26,
		Text = "LUCKY DRAW!",
		Rotation = -2,
		Visible = false,
		ZIndex = 4,
	})
	corner(rarity, 12)
	stroke(rarity, 4)
	pad(rarity, 18)
	new("UIGradient", { Name = "Foil", Enabled = false }, rarity)

	local tag = new("Frame", { Name = "Page", Position = UDim2.fromOffset(1000, 150), Size = UDim2.fromOffset(250, 66), BackgroundColor3 = CREAM, BackgroundTransparency = 0.92, Visible = false }, page)
	corner(tag, 14)
	stroke(tag, 2, CREAM, 0.8)
	local tsw = new("Frame", { Name = "Swatch", Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = PINK }, tag)
	corner(tsw, 8)
	stroke(tsw, 3)
	text(tag, "Album", { Position = UDim2.fromOffset(54, 10), Size = UDim2.fromOffset(140, 18), TextSize = 14, TextColor3 = CREAM, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Love Yourself" })
	soft(tag, "Line", { Position = UDim2.fromOffset(54, 28), Size = UDim2.fromOffset(140, 16), TextSize = 12, Text = "binder page" })
	text(tag, "Count", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(60, 20), TextSize = 14, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Right, Text = "5 / 7" })
	local track = new("Frame", { Name = "Track", Position = UDim2.fromOffset(12, 50), Size = UDim2.new(1, -24, 0, 8), BackgroundColor3 = CREAM, BackgroundTransparency = 0.85, BorderSizePixel = 0 }, tag)
	corner(track, 4)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.7, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, track)
	corner(fill, 4)

	local tray = new("Frame", { Name = "Tray", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 540), Size = UDim2.fromOffset(1000, 112), BackgroundTransparency = 1, Visible = false }, page)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, tray)
	local mini = miniFace(tray, "Template", 70)
	mini.Visible = false
	local left = new("TextLabel", { Name = "Left", Size = UDim2.fromOffset(70, 102), BackgroundTransparency = 1, FontFace = BODY, TextSize = 14, TextColor3 = CREAM, TextTransparency = DIM, Text = "+6", LayoutOrder = 999 }, tray)
	corner(left, 10)
	stroke(left, 3, CREAM, 0.65)

	-- 20 · the summary
	local summary = new("Frame", { Name = "Summary", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 5 }, page)
	soft(summary, "Kicker", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 78), Size = UDim2.fromOffset(600, 16), TextSize = 12, FontFace = BODY, TextXAlignment = Enum.TextXAlignment.Center, Text = "P A C K   O P E N E D" })
	text(summary, "Best", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 96), Size = UDim2.fromOffset(900, 32), FontFace = HEAD, TextSize = 24, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "Best card: Jimin · Lucky Draw" })
	local chips = new("Frame", { Name = "Chips", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 138), Size = UDim2.fromOffset(1100, 32), BackgroundTransparency = 1 }, summary)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	for i = 1, 3 do
		local c = text(chips, "Chip" .. i, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), BackgroundTransparency = 0.9, BackgroundColor3 = CREAM, TextColor3 = CREAM, TextSize = 13, Text = "", LayoutOrder = i })
		corner(c, 10)
		stroke(c, 2, CREAM, 0.75)
		pad(c, 12)
	end
	local cards = new("Frame", { Name = "Cards", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 196), Size = UDim2.fromOffset(1200, 390), BackgroundTransparency = 1 }, summary)
	local slot = new("Frame", { Name = "Template", Size = UDim2.fromOffset(150, 270), BackgroundTransparency = 1, Visible = false }, cards)
	new("UIScale", { Name = "Scale" }, slot)
	local sface = miniFace(slot, "Card", 150)
	sface.Position = UDim2.fromOffset(0, 0)
	ghost(slot, "Sell", "Sell 25", 13, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 236) })
	soft(slot, "Kept", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 240), Size = UDim2.fromOffset(150, 20), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "your bias · kept", Visible = false })
	button(summary, "Done", 610, 628, 150, 56, MINT, "DONE", 18)
	button(summary, "Again", 830, 628, 260, 56, YELLOW, "OPEN AGAIN", 17, COIN)
	summaryRow(summary)
	setZ(summary, 5)

	-- confetti for rare pulls
	local confetti = new("Frame", { Name = "Confetti", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1, Visible = false, ZIndex = 8 }, page)
	local colours = { PINK, YELLOW, MINT, BLUE, PURPLE }
	for k = 1, 22 do
		local bit = new("Frame", { Name = "Bit" .. k, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 18), BackgroundColor3 = colours[(k - 1) % 5 + 1], ZIndex = 8 }, confetti)
		corner(bit, 3)
		stroke(bit, 2)
	end
	new("Frame", { Name = "Flash", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 20 }, page)
	Build.RevealFx(page)
end

-- a level bar: the LV badge, a track (Fill = where you were, Gain = what this pack added) and
-- its Label
local function levelBar(parent: Instance, name: string, x: number, y: number, w: number, big: boolean): Frame
	local h = if big then 28 else 22
	local bar = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Visible = false }, parent)
	local badge = text(bar, "Badge", { Size = UDim2.fromOffset(if big then 64 else 52, h), BackgroundTransparency = 0, BackgroundColor3 = PURPLE, FontFace = HEAD, TextSize = if big then 15 else 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "LV 17" })
	corner(badge, 8)
	stroke(badge, 2.5)
	local bx = (if big then 64 else 52) + 10
	local lw = if big then 190 else 130
	local track = new("Frame", { Name = "Track", Position = UDim2.fromOffset(bx, (h - (if big then 14 else 10)) / 2), Size = UDim2.fromOffset(w - bx - lw - 10, if big then 14 else 10), BackgroundColor3 = CREAM, BackgroundTransparency = 0.8, BorderSizePixel = 0, ClipsDescendants = true }, bar)
	corner(track, 6)
	stroke(track, 2.5)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.5, 1), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, track)
	corner(fill, 6)
	local gain = new("Frame", { Name = "Gain", Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.05, 1), BackgroundColor3 = PURPLE, BorderSizePixel = 0 }, track)
	corner(gain, 6)
	text(bar, "Label", { Position = UDim2.fromOffset(w - lw, 0), Size = UDim2.fromOffset(lw, h), TextSize = if big then 14 else 12, TextColor3 = CREAM, Text = "1,348 / 2,500 XP" })
	return bar
end

-- XP from packs (design boards "68 · Packs · XP on the card reveal", "68b · … pack summary"):
--   Pull.Level      the small LV bar under the pack's name, filling card by card
--   Pull.XP         the lilac "+2 XP · NEW CARD" sticker under a new card
--   Pull.AlbumDone  the yellow "ALBUM COMPLETE! +50 XP" sticker under the binder-page tag
--   Summary.Chips.ChipXP (lilac), Summary.Level (the big bar over DONE), Summary.Cards.Template.XP
-- Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("AlbumsController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).PackXP(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
function Build.PackXP(frames: Instance)
	local page = frames.Albums.Pull
	local summary = page.Summary
	for _, pair in { { page, "Level" }, { page, "XP" }, { page, "AlbumDone" }, { summary, "Level" }, { summary.Chips, "ChipXP" }, { summary.Cards.Template, "XP" } } do
		local old = pair[1]:FindFirstChild(pair[2])
		if old then
			old:Destroy()
		end
	end
	levelBar(page, "Level", 40, 122, 330, false)
	local xp = text(page, "XP", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(640, 506),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 36),
		BackgroundTransparency = 0,
		BackgroundColor3 = PURPLE,
		FontFace = HEAD,
		TextSize = 18,
		RichText = true,
		Text = "+2 XP  <font size=\"12\">NEW CARD</font>",
		TextXAlignment = Enum.TextXAlignment.Center,
		Rotation = -2,
		Visible = false,
		ZIndex = 4,
	})
	corner(xp, 12)
	stroke(xp, 3)
	pad(xp, 14)
	local done = new("Frame", { Name = "AlbumDone", Position = UDim2.fromOffset(1000, 226), Size = UDim2.fromOffset(250, 52), BackgroundColor3 = YELLOW, Visible = false, ZIndex = 4 }, page)
	corner(done, 12)
	stroke(done, 3)
	text(done, "Title", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 20), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "ALBUM COMPLETE!", ZIndex = 4 })
	text(done, "Line", { Position = UDim2.fromOffset(8, 27), Size = UDim2.new(1, -16, 0, 18), FontFace = BODY, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "+50 XP · its cards earn +10% for good", ZIndex = 4 })

	local chip = text(summary.Chips, "ChipXP", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), BackgroundTransparency = 0, BackgroundColor3 = PURPLE, FontFace = HEAD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "+114 XP", LayoutOrder = 3, Visible = false, ZIndex = 5 })
	corner(chip, 10)
	stroke(chip, 2.5)
	pad(chip, 12)
	summary.Chips.Chip3.LayoutOrder = 4
	local bar = levelBar(summary, "Level", 400, 548, 480, true)
	setZ(bar, 5)
	text(summary.Cards.Template, "XP", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 276), Size = UDim2.fromOffset(150, 16), FontFace = BODY, TextSize = 13, TextColor3 = PURPLE, TextXAlignment = Enum.TextXAlignment.Center, Text = "+2 XP", Visible = false })
end

-- Album rewards (roadmap "Album rewards"): one card off finishing an album, the reveal says so.
--   Pull.ToGo  the pink "1 TO GO!" sticker under the binder-page tag (where AlbumDone shows):
--              Title, and Line = what finishing pays ("Finish: +1,400 coins · its cards earn +10%")
-- Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("AlbumsController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).AlbumToGo(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
function Build.AlbumToGo(frames: Instance)
	local page = frames.Albums.Pull
	local old = page:FindFirstChild("ToGo")
	if old then
		old:Destroy()
	end
	local done = page:FindFirstChild("AlbumDone")
	local line = done and done:FindFirstChild("Line")
	if line then
		line.Text = "+50 XP · its cards earn +10% for good"
	end
	local togo = new("Frame", { Name = "ToGo", Position = UDim2.fromOffset(1000, 226), Size = UDim2.fromOffset(250, 52), BackgroundColor3 = PINK, Rotation = -2, Visible = false, ZIndex = 4 }, page)
	corner(togo, 12)
	stroke(togo, 3)
	text(togo, "Title", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 20), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "1 TO GO!", ZIndex = 4 })
	text(togo, "Line", { Position = UDim2.fromOffset(8, 27), Size = UDim2.new(1, -16, 0, 18), FontFace = BODY, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Finish: +1,400 coins · its cards earn +10%", ZIndex = 4 })
	return togo
end

-- The pack summary's button row (Summary): SellAllButton, a cream ghost pill ("SELL DUPES +450",
-- hidden when there's nothing to sell) in the row with DONE and OPEN AGAIN (the controller
-- centres whichever are showing as one group), and More, the note under the chips when a pack
-- shows only its best cards ("Showing your best 10 of 50 · the rest are in your binder").
-- Run on its own to swap an older summary's text-only Sell all line (Edit mode, then save):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("AlbumsController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).SummaryRow(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
summaryRow = function(summary: Instance)
	for _, name in { "SellAll", "SellAllButton", "More" } do
		local old = summary:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local sell = ghost(summary, "SellAllButton", "SELL DUPES +450", 15, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(380, 628), AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromOffset(SELL_ALL_W, 56), FontFace = HEAD, Visible = false })
	sell:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 14) -- (the same height and corners as DONE / OPEN AGAIN)
	setZ(sell, 6)
	soft(summary, "More", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 175), Size = UDim2.fromOffset(900, 16), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "Showing your best 10 of 50 · the rest are in your binder", Visible = false, ZIndex = 5 })
end
function Build.SummaryRow(frames: Instance)
	summaryRow(frames.Albums.Pull.Summary)
end

-- Adds just the Bias button to an Albums frame built before it existed (Edit mode, then save):
--   require(<this>).BiasButton(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames)
function Build.BiasButton(frames: Instance)
	local cluster = frames.Albums.Shop.Controls
	local old = cluster:FindFirstChild("Bias")
	if old then
		old:Destroy()
	end
	cluster.Size = UDim2.fromOffset(480, 38)
	return biasButton(cluster)
end

-- the Rarities sheet row's card: a real photocard in that rarity's look (CardDecor), painted
-- at runtime with your bias (AlbumsController:_fillOdds), and its rank on a chip. Run on its own
-- to swap an older row's plain swatch for it:
--   Build.OddsCard(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums.Shop.OddsSheet.Panel.List.Template)
function Build.OddsCard(row: Instance)
	for _, old in { "Swatch", "Card", "Rank" } do
		local inst = row:FindFirstChild(old)
		if inst then
			inst:Destroy()
		end
	end
	local card = Photocard.Build(row, "Card", 62, 86)
	card.Position = UDim2.new(0, -80, 0, 2)
	-- a tile (keeps still with Low effects on): the decor is built again now it knows
	card:SetAttribute("CardFx", "Tile")
	CardDecor.Build(card, card.Face, card.Face.Photo)
	chip(row, "Rank", "#1", INK, 11, { Position = UDim2.new(0, -86, 0, 74), TextColor3 = YELLOW, FontFace = HEAD, Rotation = -6, ZIndex = 4 })
	return card
end

-- the Luck potion chip in the Packs page's top controls: while a Luck potion runs, mint with the
-- time left (the odds are boosted: the Odds sheet shows the boosted numbers); otherwise a cream
-- "Get a potion" sticker that opens the Shop's potions (Hit, the whole chip, is the button).
-- Run in Edit on a built Packs page:  Build.LuckChip(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Albums)
function Build.LuckChip(frames: Instance)
	local albums = frames:FindFirstChild("Albums") or frames
	local shop = albums.Shop
	local cluster = shop.Controls
	for _, parent in { cluster, shop } do
		local old = parent:FindFirstChild("Luck")
		if old then
			old:Destroy()
		end
	end
	-- the chip ends the controls row, after Rarities; the row ends where the free pack's panel
	-- ends (Main x 30 + Free x 10 + 836 = 876), right-aligned
	cluster.Size = UDim2.fromOffset(680, 38)
	cluster.AnchorPoint = Vector2.new(1, 0)
	cluster.Position = UDim2.fromOffset(876, 60)
	cluster:FindFirstChildOfClass("UIListLayout").HorizontalAlignment = Enum.HorizontalAlignment.Right
	-- a photocard-style sticker: the clover potion, LUCK +50% over the time left, mint foil with a
	-- glint that sweeps across it (the controller moves Face.Glint), hard ink shadow
	local chip = new("Frame", { Name = "Luck", LayoutOrder = 5, Size = UDim2.fromOffset(140, 38), BackgroundTransparency = 1 }, cluster)
	local shadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(3, 3), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK }, chip)
	corner(shadow, 12)
	local face = new("Frame", { Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, ClipsDescendants = true }, chip)
	corner(face, 12)
	stroke(face, 3)
	new("UIGradient", { Name = "Foil", Rotation = 20, Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C("C9F5D4")),
		ColorSequenceKeypoint.new(0.5, C("A7E9B8")),
		ColorSequenceKeypoint.new(1, C("D9F7E2")),
	}) }, face)
	local glint = new("Frame", { Name = "Glint", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.3, 0.5), Size = UDim2.new(0, 22, 2, 0), Rotation = 20, BackgroundColor3 = WHITE, BackgroundTransparency = 0.45, BorderSizePixel = 0 }, face)
	glint.ZIndex = 2
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 1, 0.5, 0), Size = UDim2.fromOffset(38, 38), BackgroundTransparency = 1, Image = "rbxassetid://136253068957955", ScaleType = Enum.ScaleType.Fit, ZIndex = 3 }, face)
	text(face, "Title", { Position = UDim2.fromOffset(40, 3), Size = UDim2.fromOffset(94, 17), FontFace = HEAD, TextSize = 14, TextColor3 = INK, Text = "LUCK +50%", ZIndex = 3 })
	text(face, "Timer", { Position = UDim2.fromOffset(40, 19), Size = UDim2.fromOffset(94, 14), FontFace = BODY, TextSize = 12, TextColor3 = C("2F6B45"), Text = "26:39 left", ZIndex = 3 })
	new("TextButton", { Name = "Hit", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, ZIndex = 4 }, chip)
	return chip
end

function Build.Build(frames: Instance): Frame
	local old = frames:FindFirstChild("Albums")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Albums", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 1 })
	backdrop(root)
	bias(root)
	shop(root)
	pull(root)
	local toast = text(root, "Toast", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 20), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 36), BackgroundTransparency = 0, BackgroundColor3 = INK, TextColor3 = CREAM, TextSize = 16, Text = "", Visible = false, ZIndex = 30 })
	corner(toast, 10)
	pad(toast, 16)
	stroke(toast, 2, CREAM, 0.6)
	root.Parent = frames
	Build.PackXP(frames)
	return root
end

-- [[ 98b · The quick bias pick: a group now, the member from your first pack ]]
-- Two pages over the backdrop, for a new player's first open (AlbumsController, opts.First):
--   Quick  "Who do you stan?": 8 big tiles (AlbumConstants.QUICK_GROUPS), See all (the full Bias
--          page), SURPRISE ME, OPEN MY FREE PACK (the free pack of the picked group)
--   Offer  after that pack: "Which one's your bias?" with a card per member of the group (init's
--          _fillOffer lays them on one or two rows), MAKE … MY BIAS, LATER
-- Run once in Edit on a built frame, then save (safe to run again: it rebuilds both pages):
--   local m = <this module>; local c = m:Clone(); c.Parent = m.Parent
--   require(c).QuickBias(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
local QUICK_TILE = Vector2.new(150, 196)
function Build.QuickBias(frames: Instance)
	local root = frames.Albums
	for _, name in { "Quick", "Offer" } do
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	-- Quick
	local page = new("Frame", { Name = "Quick", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	text(page, "Title", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(700, 34), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, Text = "Who do you stan?" })
	soft(page, "Sub", { Position = UDim2.fromOffset(40, 98), Size = UDim2.fromOffset(900, 20), Text = "Pick a group. Your first pack is from them, free." })
	local gridW = QUICK_TILE.X * 4 + 18 * 3
	local grid = new("Frame", { Name = "Groups", Position = UDim2.fromOffset(640 - gridW / 2, 150), Size = UDim2.fromOffset(gridW, QUICK_TILE.Y * 2 + 18), BackgroundTransparency = 1 }, page)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(QUICK_TILE.X, QUICK_TILE.Y), CellPadding = UDim2.fromOffset(18, 18), FillDirectionMaxCells = 4, SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	local tile = new("Frame", { Name = "Template", Size = UDim2.fromOffset(QUICK_TILE.X, QUICK_TILE.Y), BackgroundTransparency = 1, Visible = false }, grid)
	local tileShadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(5, 5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, Visible = false }, tile)
	corner(tileShadow, 14)
	local tb = new("TextButton", { Name = "Button", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false, ZIndex = 2 }, tile)
	corner(tb, 14)
	stroke(tb, 3)
	local photo = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -50), BackgroundColor3 = PURPLE, ClipsDescendants = true, ZIndex = 2 }, tb)
	corner(photo, 9)
	stroke(photo, 3)
	text(photo, "Initial", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 44, TextTransparency = 0.6, Text = "B", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	local art = new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "", ZIndex = 2 }, photo)
	corner(art, 9)
	text(tb, "Label", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -10), Size = UDim2.new(1, -12, 0, 22), FontFace = HEAD, TextSize = 15, Text = "BTS", TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2 })
	chip(tile, "Picked", "PICKED", RED, 11, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -14), TextColor3 = CREAM, Visible = false, ZIndex = 4 })

	ghost(page, "SeeAll", "See all groups", 15, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(370, 632), Size = UDim2.fromOffset(0, 44) })
	button(page, "Surprise", 600, 632, 210, 52, PURPLE, "SURPRISE ME", 17)
	local open = button(page, "Open", 890, 632, 330, 60, YELLOW, "", 20)
	text(open, "Label", { Position = UDim2.fromOffset(0, 9), Size = UDim2.new(1, 0, 0, 24), FontFace = HEAD, TextSize = 20, Text = "OPEN MY FREE PACK", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	text(open, "Sub", { Position = UDim2.fromOffset(0, 33), Size = UDim2.new(1, 0, 0, 16), TextSize = 12, TextTransparency = 0.15, Text = "Pick a group first", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })

	-- Offer
	local offer = new("Frame", { Name = "Offer", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	text(offer, "Title", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(700, 34), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, Text = "Which one's your bias?" })
	soft(offer, "Sub", { Position = UDim2.fromOffset(40, 98), Size = UDim2.fromOffset(1000, 20), Text = "Tap a card you just pulled." })
	local cards = new("Frame", { Name = "Cards", Position = UDim2.fromOffset(40, 150), Size = UDim2.fromOffset(1200, 250), BackgroundTransparency = 1 }, offer)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 18), SortOrder = Enum.SortOrder.LayoutOrder }, cards)
	local m = new("TextButton", { Name = "Template", Visible = false, Size = UDim2.fromOffset(140, 214), BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false }, cards)
	corner(m, 14)
	stroke(m, 3)
	local mPhoto = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 1, -48), BackgroundColor3 = BLUE, ClipsDescendants = true }, m)
	corner(mPhoto, 9)
	stroke(mPhoto, 3)
	silhouette(mPhoto, 0.6, 1)
	local mArt = new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "" }, mPhoto)
	corner(mArt, 9)
	text(m, "Label", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -9), Size = UDim2.new(1, -12, 0, 22), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })
	chip(m, "MyBias", "MY BIAS", RED, 11, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -18), TextColor3 = CREAM, Visible = false, ZIndex = 3 })

	ghost(offer, "SeeAll", "See all members", 15, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 446), Size = UDim2.fromOffset(0, 40) })
	soft(offer, "Perks", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 486), Size = UDim2.fromOffset(1000, 22), TextSize = 15, TextTransparency = 0.15, Text = "", TextXAlignment = Enum.TextXAlignment.Center, RichText = true })
	button(offer, "Make", 545, 586, 380, 60, PINK, "TAP YOUR BIAS", 18)
	button(offer, "Later", 845, 586, 170, 60, CREAM, "LATER", 18)
	soft(offer, "Note", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 640), Size = UDim2.fromOffset(800, 20), TextSize = 13, Text = "No rush: you can pick your bias any time with the Bias button on Packs.", TextXAlignment = Enum.TextXAlignment.Center })
	return page, offer
end

-- [[ Every group on sale (design board "65 · Packs · every group on sale") ]]
-- The order down the page: Free, Today's picks (TODAY_DISCOUNT off, on a yellow band), Your
-- groups (bias + starred), Gens & mixes, All groups (search, gen / type chips, sort, a grid of
-- every group). Each group tile gets a Deal tag and a Was price. Run once in Edit on a built page:
--   local m = <this module>; local c = m:Clone(); c.Parent = m.Parent
--   require(c).AllGroups(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
local ALL_Y = 1072 -- the All groups head; the grid's height (and the canvas) is set when it's filled
function Build.AllGroups(frames: Instance)
	local main = frames.Albums.Shop.Main
	local function place(obj: GuiObject, y: number)
		obj.Position = UDim2.fromOffset(obj.Position.X.Offset, y)
	end
	-- Today's picks first, on a band
	local th = main.TodayHead
	th.Title.Text = "Today's picks"
	th.Line.Text = "6 groups a day, 20% off every pack"
	th.Line.Position = UDim2.fromOffset(168, 0)
	place(th, 186)
	local band = main:FindFirstChild("TodayBand") or new("Frame", { Name = "TodayBand" }, main)
	band.Position = UDim2.fromOffset(2, 178)
	band.Size = UDim2.fromOffset(852, 292)
	band.BackgroundColor3 = YELLOW
	band.BackgroundTransparency = 0.9
	band.ZIndex = 0
	if not band:FindFirstChildOfClass("UICorner") then
		corner(band, 20)
		stroke(band, 2, YELLOW, 0.45)
	end
	place(main.Today, 224)
	-- your groups
	local fh = main.FavHead
	fh.Title.Text = "Your groups"
	fh.Line.Text = "Your bias and up to 5 starred groups, always first"
	fh.Line.Position = UDim2.fromOffset(150, 0)
	place(fh, 492)
	place(main.Favs, 530)
	main.Favs.Empty.Hint.Text = "Pin any group below to keep its pack here"
	-- gens & mixes
	place(main.MixHead, 804)
	place(main.GenPacks, 840)

	-- all groups
	local ah = main:FindFirstChild("AllHead") or main.MixHead:Clone()
	ah.Name = "AllHead"
	ah.Parent = main
	place(ah, ALL_Y)
	ah.Title.Text = "All groups"
	ah.Line.Text = "Every group. Pin any to keep it under Your groups"
	ah.Line.Position = UDim2.fromOffset(140, 0)

	local old = main:FindFirstChild("AllFilters")
	if old then
		old:Destroy()
	end
	local bar = new("Frame", { Name = "AllFilters", Position = UDim2.fromOffset(10, ALL_Y + 38), Size = UDim2.fromOffset(836, 34), BackgroundTransparency = 1 }, main)
	local search = new("Frame", { Name = "Search", Size = UDim2.fromOffset(200, 34), BackgroundColor3 = CREAM }, bar)
	corner(search, 11)
	stroke(search, 3)
	new("TextBox", {
		Name = "Box", Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -20, 1, 0), BackgroundTransparency = 1,
		FontFace = BODY, TextSize = 14, TextColor3 = INK, PlaceholderText = "Find a group", PlaceholderColor3 = C("9E97AE"),
		Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
	}, search)
	local chips = new("Frame", { Name = "Chips", Position = UDim2.fromOffset(212, 0), Size = UDim2.fromOffset(520, 34), BackgroundTransparency = 1 }, bar)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	for i, key in { "All", "2nd", "3rd", "4th", "5th", "|", "Girl", "Boy", "Solo" } do
		if key == "|" then
			new("Frame", { Name = "Divider", Size = UDim2.fromOffset(2, 22), BackgroundColor3 = CREAM, BackgroundTransparency = 0.7, BorderSizePixel = 0, LayoutOrder = i }, chips)
		else
			local b = new("TextButton", { Name = key, Size = UDim2.fromOffset(if #key > 3 then 52 else 44, 30), BackgroundColor3 = if key == "All" then YELLOW else CREAM, FontFace = BODY, TextSize = 13, TextColor3 = INK, Text = key, AutoButtonColor = false, LayoutOrder = i }, chips)
			corner(b, 9)
			stroke(b, 2.5)
		end
	end
	local sort = new("TextButton", { Name = "Sort", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(836, 2), Size = UDim2.fromOffset(110, 30), BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, FontFace = BODY, TextSize = 13, TextColor3 = CREAM, Text = "Sort: A–Z", AutoButtonColor = false }, bar)
	corner(sort, 9)
	stroke(sort, 2, CREAM, 0.7)

	local grid = main:FindFirstChild("AllGroups")
	if grid then
		grid:Destroy()
	end
	grid = new("Frame", { Name = "AllGroups", Position = UDim2.fromOffset(10, ALL_Y + 88), Size = UDim2.fromOffset(836, 250), BackgroundTransparency = 1 }, main)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(134, 236), CellPadding = UDim2.fromOffset(6, 16), SortOrder = Enum.SortOrder.LayoutOrder, FillDirectionMaxCells = 6 }, grid)
	local template = main.Today.Template:Clone()
	template.Parent = grid
	soft(grid, "None", { Size = UDim2.fromOffset(836, 60), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "No groups match that", Visible = false, LayoutOrder = 999 })

	-- every group tile: a Deal tag (Today's picks) and the old price, struck through
	for _, row in { main.Favs, main.Today, grid } do
		local t = row.Template
		local w = t.Size.X.Offset
		local deal = t:FindFirstChild("Deal") or chip(t, "Deal", "-20%", RED, 10, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(w + 6, -12), Rotation = 4, Visible = false, ZIndex = 3, TextColor3 = CREAM })
		deal.Text = "-20%"
		if not t.Price:FindFirstChild("Was") then
			text(t.Price, "Was", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), TextSize = 12, TextColor3 = CREAM, TextTransparency = 0.45, RichText = true, Text = "<s>1,000</s>", LayoutOrder = 3, Visible = false })
		end
	end
	main.CanvasSize = UDim2.fromOffset(0, ALL_Y + 88 + 260)
	require(game:GetService("ReplicatedStorage").Modules.UI.CenterButtons).Apply(bar)
end

-- [[ The trade-in counter (design board "107c · Trade-in · minimal") ]]
-- Frames.Albums.Trade, after SHUFFLED's Fuse screen: the title with the trades as a filter bar
-- above, centred over the card grid (Main.Tabs), one line saying the trade (Main.Head), the groups down the left
-- (Groups.List), the spare cards (Main.Grid), and the Get panel on the right: your spares → the
-- mystery card, the trade, a small table (Uses, Trades ready, Picked with its Clear, New to you,
-- Sell value given up), Auto-fill and TRADE IN. The card that comes back plays on the Pull page like a
-- 1-card pack (AlbumsController/Trade). Lists are filled by cloning the hidden Templates. Run
-- once in Edit on a built frame, then save (safe to run again: it replaces the page):
--   local m = <this module>; local c = m:Clone(); c.Parent = m.Parent
--   require(c).TradeIn(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
local TRADE_TABS = { { "standard", "Standard → Selca" }, { "selca", "Selca → Store" }, { "store", "Store → Lucky Draw" }, { "luckydraw", "Lucky Draw → Fansign" } }
local TRADE_CARD = Vector2.new(118, 164) -- a spare card in the grid
local TRADE_ROWS = { { "Uses", "Uses" }, { "Ready", "Trades ready" }, { "Picked", "Picked" }, { "New", "New to you" }, { "Value", "Sell value given up" } }
function Build.TradeIn(frames: Instance): Frame
	local root = frames.Albums
	local old = root:FindFirstChild("Trade")
	if old then
		old:Destroy()
	end
	local page = new("Frame", { Name = "Trade", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	text(page, "Title", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(160, 34), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, Text = "Trade-in" })
	balance(page, 1176, 60, false)
	closeButton(page, 1214, 79)

	-- everything about the picked group and trade (hidden while you have no spares)
	local main = new("Frame", { Name = "Main", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, page)
	-- the trades: one quiet bar beside the title, the picked one filled in cream
	local tabs = new("Frame", { Name = "Tabs", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(556, 77), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), BackgroundColor3 = CREAM, BackgroundTransparency = 0.94 }, main)
	corner(tabs, 13)
	stroke(tabs, 2, CREAM, 0.86)
	pad(tabs, 3, 3, 3, 3)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, tabs)
	for i, spec in TRADE_TABS do
		local tab = new("TextButton", { Name = spec[1], LayoutOrder = i, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), BackgroundColor3 = CREAM, BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, tabs)
		corner(tab, 10)
		pad(tab, 12, 12)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, tab)
		text(tab, "Label", { LayoutOrder = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), TextSize = 13, TextColor3 = CREAM, RichText = true, Text = spec[2] })
		chip(tab, "Ready", "2", MINT, 11, { LayoutOrder = 2, Visible = false })
	end
	soft(main, "Head", { Position = UDim2.fromOffset(40, 107), Size = UDim2.fromOffset(820, 22), TextSize = 14, TextTransparency = 0.2, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = "12 spare Store Benefits → 1 random Lucky Draw from the same group." })

	-- the groups
	local left = new("Frame", { Name = "Groups", Position = UDim2.fromOffset(36, 140), Size = UDim2.fromOffset(206, 566), BackgroundTransparency = 1 }, page)
	local list = new("ScrollingFrame", { Name = "List", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = CREAM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }, left)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	pad(list, 4, 12, 4, 8)
	local row = new("TextButton", { Name = "Template", Visible = false, Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = YELLOW, BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, list)
	corner(row, 11)
	stroke(row, 3, INK, 1)
	local icon = new("Frame", { Name = "Icon", Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = PURPLE, ClipsDescendants = true }, row)
	corner(icon, 7)
	stroke(icon, 2)
	text(icon, "Initial", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, Text = "B", TextXAlignment = Enum.TextXAlignment.Center })
	local art = new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "" }, icon)
	corner(art, 7)
	text(row, "Label", { Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -110, 1, 0), TextSize = 14, TextColor3 = CREAM, Text = "BTS", TextTruncate = Enum.TextTruncate.AtEnd })
	chip(row, "Ready", "2 ready", MINT, 11, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0) })
	soft(left, "Empty", { Position = UDim2.fromOffset(4, 8), Size = UDim2.fromOffset(196, 80), TextSize = 14, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Visible = false, Text = "No spare cards yet. Open packs: duplicates you don't need end up here." })

	-- the spare cards
	local cellW, cellH = TRADE_CARD.X + 12, TRADE_CARD.Y + 36
	local grid = new("ScrollingFrame", { Name = "Grid", Position = UDim2.fromOffset(256, 136), Size = UDim2.fromOffset(616, 584), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = CREAM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }, main)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(cellW, cellH), CellPadding = UDim2.fromOffset(20, 18), FillDirectionMaxCells = 4, SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	pad(grid, 6, 6, 12, 24)
	local cell = new("TextButton", { Name = "Template", Visible = false, Size = UDim2.fromOffset(cellW, cellH), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, grid)
	local ring = new("Frame", { Name = "Ring", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(TRADE_CARD.X + 12, TRADE_CARD.Y + 12), BackgroundTransparency = 1, Visible = false }, cell)
	corner(ring, 15)
	stroke(ring, 4, RED)
	Photocard.Build(cell, "Card", TRADE_CARD.X, TRADE_CARD.Y).Position = UDim2.fromOffset(6, 6)
	local tick = new("TextLabel", { Name = "Picked", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(TRADE_CARD.X, 8), Size = UDim2.fromOffset(46, 26), BackgroundColor3 = RED, FontFace = HEAD, TextSize = 14, TextColor3 = WHITE, Text = "1/2", Visible = false, ZIndex = 6 }, cell)
	corner(tick, 15)
	stroke(tick, 3)
	soft(cell, "Info", { Position = UDim2.fromOffset(6, TRADE_CARD.Y + 16), Size = UDim2.fromOffset(TRADE_CARD.X - 46, 16), TextSize = 13, TextTransparency = 0.2, Text = "Own 4", TextTruncate = Enum.TextTruncate.AtEnd })
	text(cell, "Spare", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(TRADE_CARD.X + 6, TRADE_CARD.Y + 16), Size = UDim2.fromOffset(60, 16), TextSize = 13, TextColor3 = MINT, Text = "1 spare", TextXAlignment = Enum.TextXAlignment.Right })
	chip(cell, "Warn", "Gold → Normal", RED, 10, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cellW / 2, TRADE_CARD.Y + 6), TextColor3 = WHITE, Visible = false, ZIndex = 6 })
	soft(main, "Empty", { Position = UDim2.fromOffset(276, 260), Size = UDim2.fromOffset(560, 90), TextSize = 16, TextWrapped = true, Text = "", TextXAlignment = Enum.TextXAlignment.Center, Visible = false })

	-- what you get
	local get = shadowed(page, "Get", 896, 140, 344, 548, CREAM, 20, 8)
	-- your spares (the first picked one on top) → the mystery card
	local stack = new("Frame", { Name = "Stack", Position = UDim2.fromOffset(28, 24), Size = UDim2.fromOffset(112, 156), BackgroundTransparency = 1, Rotation = -3 }, get)
	Photocard.Build(stack, "Card", 112, 156)
	chip(stack, "Count", "×12", WHITE, 12, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 4), ZIndex = 6 })
	text(get, "Arrow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(170, 104), Size = UDim2.fromOffset(30, 30), FontFace = HEAD, TextSize = 22, Text = "→", TextXAlignment = Enum.TextXAlignment.Center })
	local mystery = new("Frame", { Name = "Mystery", Position = UDim2.fromOffset(200, 24), Size = UDim2.fromOffset(112, 156), BackgroundTransparency = 1, Rotation = 3 }, get)
	local mShadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(5, 5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK }, mystery)
	corner(mShadow, 12)
	local mFace = new("Frame", { Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE }, mystery)
	corner(mFace, 12)
	stroke(mFace, 4)
	new("UIGradient", { Name = "Tint", Rotation = 120, Color = ColorSequence.new(C("FFF1B8"), C("F2C94C")) }, mFace)
	local inner = new("Frame", { Name = "Inner", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -20), BackgroundTransparency = 1 }, mFace)
	corner(inner, 8)
	stroke(inner, 3, INK, 0.65)
	text(inner, "Q", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 44, TextTransparency = 0.7, Text = "?", TextXAlignment = Enum.TextXAlignment.Center })
	text(get, "Title", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(170, 202), Size = UDim2.fromOffset(300, 24), FontFace = HEAD, TextSize = 17, Text = "1 random BTS Lucky Draw", TextXAlignment = Enum.TextXAlignment.Center })
	text(get, "Line", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(170, 228), Size = UDim2.fromOffset(300, 18), FontFace = BODY_BOLD, TextSize = 13, TextTransparency = 0.4, Text = "Store Benefit → Lucky Draw", TextXAlignment = Enum.TextXAlignment.Center })
	local tbl = new("Frame", { Name = "Table", Position = UDim2.fromOffset(20, 254), Size = UDim2.fromOffset(296, 32 * #TRADE_ROWS + 12), BackgroundColor3 = WHITE }, get)
	corner(tbl, 14)
	stroke(tbl, 2)
	pad(tbl, 14, 14, 6, 6)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, tbl)
	for i, spec in TRADE_ROWS do
		local r = new("Frame", { Name = spec[1], LayoutOrder = i, Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1 }, tbl)
		text(r, "Key", { Size = UDim2.fromScale(0.6, 1), FontFace = BODY_BOLD, TextSize = 14, TextTransparency = 0.4, Text = spec[2] })
		text(r, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(0.5, 1), TextSize = 14, Text = "0", TextXAlignment = Enum.TextXAlignment.Right })
	end
	text(get, "Note", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(170, 472), Size = UDim2.fromOffset(296, 30), FontFace = BODY_BOLD, TextSize = 12, TextTransparency = 0.45, TextWrapped = true, Text = "Pick 3 more · pinned cards and last copies never count", TextXAlignment = Enum.TextXAlignment.Center })
	-- Auto-fill (the pass) beside TRADE IN; Clear on the Picked row while anything is picked
	local auto = button(get, "AutoFill", 72, 504, 104, 52, WHITE, "Auto-fill", 15, nil, 5)
	chip(auto, "Pass", "PASS", YELLOW, 10, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), ZIndex = 3, Visible = false })
	button(get, "TradeIn", 226, 504, 184, 52, MINT, "TRADE IN", 19, nil, 5)
	local clear = new("TextButton", { Name = "Clear", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -86, 0.5, 0), Size = UDim2.fromOffset(52, 22), BackgroundColor3 = C("EDE6D8"), FontFace = BODY, TextSize = 12, TextColor3 = INK, Text = "Clear", AutoButtonColor = false, Visible = false }, tbl.Picked)
	corner(clear, 7)
	return page
end

-- [[ Card upgrades (design boards "110c · Upgrades · rolled upgrades + reroll", "110d", "110b") ]]
-- Frames.Albums.Upgrades, the same layout as the trade-in counter: the filter bar (All cards /
-- Pinned / Bias) over the card grid (Main.Grid, a VirtualGrid of Template), the groups down the
-- left, card points + coins at the top right (Balance.Points, with + for melting spares), and the
-- Get panel: the picked card, its two rolled upgrades (Slot1 / Slot2: kind tag, icon, what the
-- next level does, 5 pips), the reroll odds, REROLL and UPGRADE. Two sheets over it: Melt (spares
-- → card points, one row per rarity with − / +, Auto-fill and MELT) and Roll (the reroll: the card
-- and two reels that land on the new kinds). AlbumsController/Upgrade fills it all. Run once in
-- Edit on a built frame, then save (safe to run again: it replaces the page):
--   local m = <this module>; local c = m:Clone(); c.Parent = m.Parent
--   require(c).Upgrades(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
local UP_TABS = { { "all", "All cards" }, { "pinned", "Pinned" }, { "bias", "Bias" } }
local UP_CARD = Vector2.new(118, 164)
local MELT_ROWS = { { "standard", "Standard", "FFFFFF" }, { "selca", "Selca", "FFD9E8" }, { "store", "Store Benefit", "CFF3DA" }, { "luckydraw", "Lucky Draw", "F2C94C" } }
function Build.Upgrades(frames: Instance): Frame
	local root = frames.Albums
	local old = root:FindFirstChild("Upgrades")
	if old then
		old:Destroy()
	end
	local page = new("Frame", { Name = "Upgrades", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	text(page, "Title", { Position = UDim2.fromOffset(40, 60), Size = UDim2.fromOffset(200, 34), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, Text = "Upgrades" })
	balance(page, 1176, 60, false)
	-- card points, left of the coins, with + (melt spares)
	-- (a size up from the coins beside it: it's what this page spends)
	local pts = new("Frame", { Name = "Points", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 48), BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, LayoutOrder = 0 }, page.Balance)
	corner(pts, 14)
	stroke(pts, 2, CREAM, 0.75)
	pad(pts, 8, 7)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, pts)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Image = POINTS, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, pts)
	text(pts, "Amount", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 48), TextSize = 19, TextColor3 = CREAM, Text = "0", LayoutOrder = 2 })
	local add = new("TextButton", { Name = "Add", LayoutOrder = 3, Size = UDim2.fromOffset(32, 32), BackgroundColor3 = MINT, FontFace = HEAD, TextSize = 18, TextColor3 = INK, Text = "+", AutoButtonColor = false }, pts)
	corner(add, 9)
	stroke(add, 2)
	closeButton(page, 1214, 79)

	local main = new("Frame", { Name = "Main", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, page)
	local tabs = new("Frame", { Name = "Tabs", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(556, 77), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), BackgroundColor3 = CREAM, BackgroundTransparency = 0.94 }, main)
	corner(tabs, 13)
	stroke(tabs, 2, CREAM, 0.86)
	pad(tabs, 3, 3, 3, 3)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, tabs)
	for i, spec in UP_TABS do
		local tab = new("TextButton", { Name = spec[1], LayoutOrder = i, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), BackgroundColor3 = CREAM, BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, tabs)
		corner(tab, 10)
		pad(tab, 14, 14)
		text(tab, "Label", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), TextSize = 13, TextColor3 = CREAM, RichText = true, Text = spec[2] })
	end
	soft(main, "Head", { Position = UDim2.fromOffset(40, 107), Size = UDim2.fromOffset(820, 22), TextSize = 14, TextTransparency = 0.2, Text = "Each card rolls 2 upgrades. Level them up, or reroll the pair for different kinds." })

	-- the groups
	local left = new("Frame", { Name = "Groups", Position = UDim2.fromOffset(36, 140), Size = UDim2.fromOffset(206, 566), BackgroundTransparency = 1 }, page)
	local list = new("ScrollingFrame", { Name = "List", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = CREAM, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }, left)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	pad(list, 4, 12, 4, 8)
	local row = new("TextButton", { Name = "Template", Visible = false, Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = YELLOW, BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, list)
	corner(row, 11)
	stroke(row, 3, INK, 1)
	local icon = new("Frame", { Name = "Icon", Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = PURPLE, ClipsDescendants = true }, row)
	corner(icon, 7)
	stroke(icon, 2)
	text(icon, "Initial", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, Text = "B", TextXAlignment = Enum.TextXAlignment.Center })
	local art = new("ImageLabel", { Name = "Art", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, Image = "" }, icon)
	corner(art, 7)
	text(row, "Label", { Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -96, 1, 0), TextSize = 14, TextColor3 = CREAM, Text = "BTS", TextTruncate = Enum.TextTruncate.AtEnd })
	soft(row, "Count", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0, 44, 1, 0), TextSize = 12, Text = "12", TextXAlignment = Enum.TextXAlignment.Right })

	-- the cards
	local cellW, cellH = UP_CARD.X + 12, UP_CARD.Y + 36
	local grid = new("ScrollingFrame", { Name = "Grid", Position = UDim2.fromOffset(256, 136), Size = UDim2.fromOffset(616, 584), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = CREAM, CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y }, main)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(cellW, cellH), CellPadding = UDim2.fromOffset(20, 18), FillDirectionMaxCells = 4, SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	pad(grid, 6, 6, 14, 24)
	local cell = new("TextButton", { Name = "Template", Visible = false, Size = UDim2.fromOffset(cellW, cellH), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, grid)
	local ring = new("Frame", { Name = "Ring", Size = UDim2.fromOffset(UP_CARD.X + 12, UP_CARD.Y + 12), BackgroundTransparency = 1, Visible = false, ZIndex = 0 }, cell)
	corner(ring, 15)
	stroke(ring, 4, RED)
	local card = Photocard.Build(cell, "Card", UP_CARD.X, UP_CARD.Y)
	card.Position = UDim2.fromOffset(6, 6)
	card:SetAttribute("CardFx", "Tile")
	soft(cell, "Info", { Position = UDim2.fromOffset(6, UP_CARD.Y + 16), Size = UDim2.fromOffset(UP_CARD.X - 44, 16), TextSize = 12, TextTransparency = 0.4, Text = "Butter", TextTruncate = Enum.TextTruncate.AtEnd })
	text(cell, "Earn", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(UP_CARD.X + 6, UP_CARD.Y + 16), Size = UDim2.fromOffset(44, 16), TextSize = 12, TextColor3 = YELLOW, Text = "+18%", TextXAlignment = Enum.TextXAlignment.Right })
	soft(main, "Empty", { Position = UDim2.fromOffset(276, 260), Size = UDim2.fromOffset(560, 90), TextSize = 16, TextWrapped = true, Text = "No cards here yet.", TextXAlignment = Enum.TextXAlignment.Center, Visible = false })

	-- the picked card
	local get = shadowed(page, "Get", 896, 140, 344, 548, CREAM, 20, 8)
	local holder = new("Frame", { Name = "Holder", Position = UDim2.fromOffset(22, 24), Size = UDim2.fromOffset(104, 146), BackgroundTransparency = 1 }, get)
	Photocard.Build(holder, "Card", 104, 146)
	text(get, "CardName", { Position = UDim2.fromOffset(140, 24), Size = UDim2.fromOffset(180, 22), FontFace = HEAD, TextSize = 18, Text = "JIMIN", TextTruncate = Enum.TextTruncate.AtEnd })
	text(get, "Sub", { Position = UDim2.fromOffset(140, 48), Size = UDim2.fromOffset(186, 30), FontFace = BODY_BOLD, TextSize = 12, TextTransparency = 0.45, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "BTS · Butter · Lucky Draw" })
	text(get, "EarnKey", { Position = UDim2.fromOffset(140, 84), Size = UDim2.fromOffset(180, 16), FontFace = BODY_BOLD, TextSize = 12, TextTransparency = 0.4, Text = "Earning pinned" })
	text(get, "EarnValue", { Position = UDim2.fromOffset(140, 100), Size = UDim2.fromOffset(180, 22), TextSize = 16, Text = "118 an hour" })
	soft(get, "Rolled", { Position = UDim2.fromOffset(20, 184), Size = UDim2.fromOffset(300, 16), TextSize = 11.5, TextColor3 = INK, TextTransparency = 0.45, FontFace = BODY, Text = "ITS 2 ROLLED UPGRADES · tap one to level it" })
	for i = 1, 2 do
		local slot = new("TextButton", { Name = `Slot{i}`, Position = UDim2.fromOffset(20, 204 + (i - 1) * 54), Size = UDim2.fromOffset(304, 48), BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false }, get)
		corner(slot, 13)
		stroke(slot, 2)
		new("ImageLabel", { Name = "Icon", Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(32, 32), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit }, slot)
		text(slot, "Kind", { Position = UDim2.fromOffset(48, 6), Size = UDim2.fromOffset(150, 18), FontFace = HEAD, TextSize = 14, Text = "Earn" })
		text(slot, "Desc", { Position = UDim2.fromOffset(48, 25), Size = UDim2.fromOffset(150, 16), FontFace = BODY_BOLD, TextSize = 11.5, TextTransparency = 0.4, Text = "+18% → +24%" })
		local pips = new("Frame", { Name = "Pips", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(94, 16), BackgroundTransparency = 1 }, slot)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, pips)
		for pIdx = 1, 5 do
			local pip = new("Frame", { Name = `P{pIdx}`, LayoutOrder = pIdx, Size = UDim2.fromOffset(15, 15), BackgroundColor3 = WHITE }, pips)
			corner(pip, 5)
			stroke(pip, 2)
		end
	end
	soft(get, "Unrolled", { Position = UDim2.fromOffset(20, 210), Size = UDim2.fromOffset(304, 90), TextSize = 14, TextColor3 = INK, TextTransparency = 0.35, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "This card hasn't rolled its upgrades yet. Roll them for free: two of the four kinds below.", Visible = false })
	local odds = new("Frame", { Name = "Odds", Position = UDim2.fromOffset(20, 318), Size = UDim2.fromOffset(304, 70), BackgroundColor3 = C("F3EEE3") }, get)
	corner(odds, 12)
	text(odds, "Title", { Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(280, 14), FontFace = BODY, TextSize = 11, TextTransparency = 0.45, Text = "REROLL ODDS" })
	local orow = new("Frame", { Name = "Rows", Position = UDim2.fromOffset(10, 24), Size = UDim2.fromOffset(286, 40), BackgroundTransparency = 1 }, odds)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(140, 18), CellPadding = UDim2.fromOffset(6, 4), SortOrder = Enum.SortOrder.LayoutOrder }, orow)
	for i = 1, 4 do
		local r = new("Frame", { Name = `R{i}`, LayoutOrder = i, BackgroundTransparency = 1 }, orow)
		new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit }, r)
		text(r, "Label", { Position = UDim2.fromOffset(24, 0), Size = UDim2.fromOffset(116, 18), TextSize = 12, Text = "Fan buzz 40%" })
	end
	text(get, "Note", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(170, 396), Size = UDim2.fromOffset(300, 34), FontFace = BODY_BOLD, TextSize = 12, TextTransparency = 0.45, TextWrapped = true, Text = "Reroll rolls both · each slot keeps its level · never the same kind twice", TextXAlignment = Enum.TextXAlignment.Center })
	text(get, "Cost", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(170, 440), Size = UDim2.fromOffset(300, 18), FontFace = BODY, TextSize = 13, Text = "", TextXAlignment = Enum.TextXAlignment.Center })
	local reroll = button(get, "Reroll", 84, 500, 128, 56, WHITE, "", 14, nil, 5)
	text(reroll, "Label", { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 20), FontFace = HEAD, TextSize = 14, Text = "REROLL", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	text(reroll, "Sub", { Position = UDim2.fromOffset(0, 29), Size = UDim2.new(1, 0, 0, 16), TextSize = 11.5, TextTransparency = 0.3, Text = "150 points", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	local up = button(get, "Upgrade", 238, 500, 168, 56, MINT, "", 18, nil, 5)
	text(up, "Label", { Position = UDim2.fromOffset(0, 7), Size = UDim2.new(1, 0, 0, 22), FontFace = HEAD, TextSize = 17, Text = "UPGRADE", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	text(up, "Sub", { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 16), TextSize = 11.5, TextTransparency = 0.3, Text = "80 pts · 1,500 coins", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })

	-- Melt: spares → card points
	local melt = new("Frame", { Name = "Melt", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, page)
	new("TextButton", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("14102A"), BackgroundTransparency = 0.28, Text = "", AutoButtonColor = false, ZIndex = 20 }, melt)
	local panel = new("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 370), Size = UDim2.fromOffset(520, 440), BackgroundColor3 = CREAM, ZIndex = 21 }, melt)
	corner(panel, 22)
	stroke(panel, 4)
	text(panel, "Title", { Position = UDim2.fromOffset(26, 22), Size = UDim2.fromOffset(400, 28), FontFace = HEAD, TextSize = 22, Text = "Get card points", ZIndex = 21 })
	text(panel, "Sub", { Position = UDim2.fromOffset(26, 52), Size = UDim2.fromOffset(460, 18), FontFace = BODY_BOLD, TextSize = 13, TextTransparency = 0.4, Text = "Melt spare copies from any group. Your stars stay safe.", ZIndex = 21 })
	local mclose = new("TextButton", { Name = "Close", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(486, 34), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = RED, FontFace = HEAD, TextSize = 16, TextColor3 = INK, Text = "X", AutoButtonColor = false, ZIndex = 22 }, panel)
	corner(mclose, 10)
	stroke(mclose, 3)
	for i, spec in MELT_ROWS do
		local r = new("Frame", { Name = spec[1], Position = UDim2.fromOffset(26, 80 + (i - 1) * 54), Size = UDim2.fromOffset(468, 50), BackgroundTransparency = 1, ZIndex = 21 }, panel)
		new("Frame", { Name = "Line", Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = C("EDE6D8"), BorderSizePixel = 0, ZIndex = 21 }, r)
		local d = new("Frame", { Name = "Dot", Position = UDim2.fromOffset(0, 18), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = C(spec[3]), ZIndex = 21 }, r)
		corner(d, 4)
		stroke(d, 2)
		text(r, "Rarity", { Position = UDim2.fromOffset(24, 7), Size = UDim2.fromOffset(200, 18), TextSize = 14, Text = spec[2], ZIndex = 21 })
		text(r, "RSub", { Position = UDim2.fromOffset(24, 26), Size = UDim2.fromOffset(220, 16), FontFace = BODY_BOLD, TextSize = 11.5, TextTransparency = 0.45, Text = "42 spare · 1 point each", ZIndex = 21 })
		for _, b in { { "Minus", "−", 290 }, { "Plus", "+", 370 } } do
			local btn = new("TextButton", { Name = b[1], AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(b[3], 25), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = WHITE, FontFace = HEAD, TextSize = 16, TextColor3 = INK, Text = b[2], AutoButtonColor = false, ZIndex = 22 }, r)
			corner(btn, 8)
			stroke(btn, 2)
		end
		text(r, "Count", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(330, 25), Size = UDim2.fromOffset(44, 24), FontFace = HEAD, TextSize = 15, Text = "0", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21 })
		text(r, "Gain", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(468, 25), Size = UDim2.fromOffset(70, 20), TextSize = 13, Text = "+0", TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 21 })
	end
	text(panel, "TotalKey", { Position = UDim2.fromOffset(26, 302), Size = UDim2.fromOffset(200, 20), TextSize = 15, Text = "You get", ZIndex = 21 })
	text(panel, "Total", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(494, 302), Size = UDim2.fromOffset(200, 20), TextSize = 15, TextColor3 = C("2F9E5B"), Text = "+0 points", TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 21 })
	local mauto = button(panel, "AutoFill", 88, 364, 124, 50, WHITE, "Auto-fill", 14, nil, 4)
	mauto.ZIndex = 22
	chip(mauto, "Pass", "PASS", YELLOW, 10, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), ZIndex = 23, Visible = false })
	local mgo = button(panel, "Go", 326, 364, 322, 50, MINT, "MELT", 17, nil, 4)
	mgo.ZIndex = 22
	text(panel, "Fine", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(260, 400), Size = UDim2.fromOffset(460, 18), FontFace = BODY_BOLD, TextSize = 11.5, TextTransparency = 0.5, Text = "Pinned cards and last copies never melt · can't be undone", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 21 })
	for _, d in panel:GetDescendants() do
		if d:IsA("GuiObject") and d.ZIndex < 21 then
			d.ZIndex = 21
		end
	end
	melt.Scrim.ZIndex = 20

	-- Roll: the reroll moment
	local roll = new("Frame", { Name = "Roll", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 30 }, page)
	new("TextButton", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("14102A"), BackgroundTransparency = 0.04, Text = "", AutoButtonColor = false, ZIndex = 30 }, roll) -- (near solid: the grid showed through)
	text(roll, "Title", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 112), Size = UDim2.fromOffset(700, 22), FontFace = HEAD, TextSize = 15, TextColor3 = CREAM, TextTransparency = 0.25, Text = "REROLLING JIMIN'S UPGRADES", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 31 })
	local rcard = new("Frame", { Name = "CardHolder", Position = UDim2.fromOffset(392, 170), Size = UDim2.fromOffset(150, 210), BackgroundTransparency = 1, ZIndex = 31 }, roll)
	Photocard.Build(rcard, "Card", 150, 210)
	for i = 1, 2 do
		local y = 160 + (i - 1) * 140
		soft(roll, `Slot{i}Label`, { Position = UDim2.fromOffset(560, y + 34), Size = UDim2.fromOffset(60, 40), TextSize = 12, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Right, Text = `Slot {i}\nLv 1`, ZIndex = 31 })
		local reel = new("Frame", { Name = `Reel{i}`, Position = UDim2.fromOffset(632, y), Size = UDim2.fromOffset(260, 120), BackgroundColor3 = CREAM, ClipsDescendants = true, ZIndex = 31 }, roll)
		corner(reel, 18)
		stroke(reel, 5)
		local win = new("Frame", { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -16, 0, 52), BackgroundColor3 = C("DDF5E3"), ZIndex = 31 }, reel)
		corner(win, 12)
		stroke(win, 4)
		local strip = new("Frame", { Name = "Strip", Size = UDim2.new(1, 0, 0, 52 * 9), BackgroundTransparency = 1, ZIndex = 32 }, reel)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, strip)
		for j = 1, 9 do
			local item = new("Frame", { Name = `I{j}`, LayoutOrder = j, Size = UDim2.new(1, 0, 0, 52), BackgroundTransparency = 1, ZIndex = 32 }, strip)
			new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 34, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit, ZIndex = 33 }, item)
			text(item, "Kind", { Position = UDim2.fromOffset(74, 0), Size = UDim2.new(1, -80, 1, 0), FontFace = HEAD, TextSize = 19, Text = "Earn", ZIndex = 33 })
		end
	end
	chip(roll, "Result", "EARN + LUCKY CHARM!", YELLOW, 18, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 476), FontFace = HEAD, Rotation = -2, ZIndex = 31, Visible = false })
	soft(roll, "Line", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 500), Size = UDim2.fromOffset(800, 20), TextSize = 14, TextTransparency = 0.15, Text = "", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 31 })
	local nice = button(roll, "Nice", 560, 566, 150, 52, MINT, "NICE", 17, nil, 4)
	local again = button(roll, "Again", 742, 566, 190, 52, WHITE, "", 14, nil, 4)
	text(again, "Label", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 20), FontFace = HEAD, TextSize = 14, Text = "REROLL AGAIN", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	text(again, "Sub", { Position = UDim2.fromOffset(0, 27), Size = UDim2.new(1, 0, 0, 16), TextSize = 11.5, TextTransparency = 0.3, Text = "150 points", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	for _, d in roll:GetDescendants() do
		if d:IsA("GuiObject") and d.ZIndex < 31 then
			d.ZIndex = d.ZIndex + 31
		end
	end
	roll.Scrim.ZIndex = 30 -- (under everything in the sheet)
	nice.Visible, again.Visible = false, false
	roll.NiceShadow.Visible, roll.AgainShadow.Visible = false, false
	return page
end

return Build
