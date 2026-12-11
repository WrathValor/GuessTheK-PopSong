--| Decorate mode UI builder
-- Builds Interface.Frames.Decorate from design board "118 · Fan room editor layout v2": one
-- drawer on the left, the room on the right, nothing under the Roblox top bar (y < 58). No Dim:
-- the room shows through. Everything is found by name:
--   Tabs         DECORATE | BUILD over the room: Tabs.Decorate, Tabs.Build
--   Coins        the pill top right (Coin, Amount); Undo, Redo, Turn in a row under it
--                (+ <name>Shadow)
--   Hint         the small pill bottom left of the room
--   Tool         the mini toolbar that floats over the picked piece (the controller moves it,
--                with ToolShadow and ToolTail): PieceName, Sub, Rotate / Cards / Paint / Copy /
--                Store (+ <name>Shadow)
--   Cancel, Save bottom right (+ <name>Shadow)
--   Catalog      the drawer: Search (TextBox), Cats (a chip per FurnitureConstants.CATEGORIES,
--                named by it, wrapping onto two rows), Heading, Shop / Owned chips, Grid
--                (ScrollingFrame, three across) with the Tile template (Art ViewportFrame,
--                ItemName, Sub, Price: Coin + Amount, Have chip), Empty
--   BuildPanel   Build mode's drawer: Cats (Floor, Wall, Ceiling, Window, View, Light, Size),
--                Walls (PAINTING: ALL / BACK / LEFT / RIGHT chips: All, B, L, R; Tip),
--                LightOpts (board 120, A: Ceiling On / Off, Dimmer D1–D5, Glow W / M / O, Tip),
--                Grid with the Tile template (Swatch,
--                Pic, ItemName, Price: Coin + Amount, Have), Plans (Cosy / Big / Huge cards
--                stacked: PlanName, Dims, Pieces, Level, Buy (+ Shadow), Yours; Note)
--   PaintPanel   Paint, the drawer while a piece is painted: PaintTitle, Free, Slots (Main /
--                Trim / Details chips), Swatches (S1–S24: FurnitureConstants.PAINT, six across),
--                YOUR COLOUR: Hue (a rainbow bar + Knob), Shade (white → colour → black + Knob,
--                its UIGradient set as you go), Mine (the colour), Reset and Done (+ Shadow)
--   LightPanel   LIGHT (board 121), the drawer while a lamp / ceiling light / LED is lit up:
--                LightTitle, Free, Power (On / Off chips), Colours (Own: AS IT COMES, then C1–C14:
--                FurnitureConstants.LIGHT.COLOURS, the last RAINBOW), Effects (FX1–FX5), Done
--   SizeAsk      the "make it bigger?" card: Title, Body, NotNow, Buy (+ Shadow)
--   SaveScrim, SaveAsk  SAVE shows what you buy: Title, Sub, List (ScrollingFrame) with the Row
--                template (RowName, Kind, Price: Coin + Amount), Total (Label, Price: Coin +
--                Amount), Back, Pay (+ Shadow)
-- Parts carry a Pin attribute (Left / Right / Room): the controller slides them to the screen's
-- edges (see the end of Build.Decorate).
-- Run once in Edit (an existing one is replaced):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("DecorateController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Decorate(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PINK = C("FF9EC4")
local LILAC = C("B9A6FF")
local MUTED = C("6B6480")
local COIN = Currencies.Coins.Icon

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local Build = {}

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

local function stroke(p: Instance, t: number, colour: Color3?)
	new("UIStroke", { Color = colour or INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a panel with a hard shadow (<name>Shadow)
local function card(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, radius: number, drop: number): Frame
	local shadow = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop, y + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(shadow, radius)
	local face = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0, Active = true }, parent)
	corner(face, radius)
	stroke(face, 4)
	return face
end

-- a chunky button with a hard shadow (<name>Shadow); centre-anchored for ButtonScale
local function button(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, label: string, size: number?): TextButton
	local shadow = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + 3, y + 3), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(shadow, 12)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, AutoButtonColor = false, FontFace = HEAD, TextSize = size or 16, TextColor3 = INK, Text = label, ZIndex = 2 }, parent)
	corner(b, 12)
	stroke(b, 3)
	return b
end

local function row(parent: Instance, gap: number, align: Enum.VerticalAlignment?)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = align or Enum.VerticalAlignment.Center }, parent)
end

-- a row of chips that wraps onto more rows
local function wrap(parent: Instance, gap: number)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Top }, parent)
end

-- a chip sized to its label (in a wrapping row)
local function wrapChip(parent: Instance, name: string, order: number, label: string, on: boolean): TextButton
	local b = new("TextButton", { Name = name, LayoutOrder = order, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), BackgroundColor3 = if on then YELLOW else WHITE, AutoButtonColor = false, FontFace = HEAD, TextSize = 13, TextColor3 = INK, Text = label }, parent)
	corner(b, 9)
	stroke(b, 2.5)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, b)
	b:SetAttribute("NoButtonScale", true) -- (a wrapping row: scaling would jostle it)
	return b
end

-- the left drawer (Catalog, BuildPanel and PaintPanel all sit here)
-- (648 tall would end at the canvas edge, which sits just under the screen: 632 keeps a margin)
local DRAWER = { 16, 56, 420, 632 }

function Build.Decorate(frames: Instance)
	local old = frames:FindFirstChild("Decorate")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Decorate", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })

	-- bottom left of the room: what to do
	local hint = text(root, "Hint", { Position = UDim2.fromOffset(452, 648), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 32), BackgroundTransparency = 0.2, BackgroundColor3 = C("120E22"), FontFace = BODY, TextSize = 14, TextColor3 = WHITE, Text = "Tap a piece to move it · drag to slide it" })
	corner(hint, 10)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, hint)

	-- top right: your coins, then undo / redo / turn the view in a row
	local coins = card(root, "Coins", 1100, 56, 164, 42, CREAM, 12, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12) }, coins)
	row(coins, 8)
	new("ImageLabel", { Name = "Coin", Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, coins)
	text(coins, "Amount", { LayoutOrder = 2, Size = UDim2.fromOffset(112, 24), TextSize = 17, Text = "0" })
	button(root, "Undo", 1040, 110, 68, 40, CREAM, "UNDO", 12)
	button(root, "Redo", 1118, 110, 68, 40, CREAM, "REDO", 12)
	button(root, "Turn", 1196, 110, 68, 40, CREAM, "TURN", 12)

	-- the mini toolbar over the picked piece (moved by the controller; anchored at its bottom
	-- middle, the tail pointing down at the piece)
	local tw, th = 428, 80
	local tool = card(root, "Tool", 640 - tw / 2, 300 - th, tw, th, CREAM, 16, 4)
	local toolShadow = root.ToolShadow
	tool.AnchorPoint = Vector2.new(0.5, 1)
	tool.Position = UDim2.fromOffset(640, 300)
	toolShadow.AnchorPoint = Vector2.new(0.5, 1)
	toolShadow.Position = UDim2.fromOffset(644, 304)
	tool.ZIndex = 3
	toolShadow.ZIndex = 1
	local tail = new("Frame", { Name = "ToolTail", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 300), Size = UDim2.fromOffset(18, 18), Rotation = 45, BackgroundColor3 = CREAM, BorderSizePixel = 0, ZIndex = 2 }, root)
	stroke(tail, 4)
	text(tool, "PieceName", { Position = UDim2.fromOffset(14, 7), Size = UDim2.fromOffset(170, 20), TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Glass case" })
	text(tool, "Sub", { Position = UDim2.fromOffset(188, 8), Size = UDim2.fromOffset(226, 18), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Text = "2 / 3 cards · CARDS to pick" })
	local x = 12
	for _, spec in { { "Rotate", "ROTATE", WHITE, 84 }, { "Cards", "CARDS", PINK, 76 }, { "Paint", "PAINT", LILAC, 74 }, { "Copy", "COPY", WHITE, 70 }, { "Store", "STORE", WHITE, 76 } } do
		button(tool, spec[1], x, 32, spec[4], 38, spec[3], spec[2], 12)
		x += spec[4] + 6
	end

	button(root, "Cancel", 860, 636, 152, 52, CREAM, "CANCEL", 13)
	button(root, "Save", 1028, 636, 236, 52, MINT, "SAVE", 16)

	-- the drawer: the catalog
	local cat = card(root, "Catalog", DRAWER[1], DRAWER[2], DRAWER[3], DRAWER[4], CREAM, 20, 6)
	local search = new("TextBox", { Name = "Search", Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(392, 38), BackgroundColor3 = WHITE, FontFace = BODY, TextSize = 15, TextColor3 = INK, PlaceholderText = "Search furniture", PlaceholderColor3 = C("A8A1B8"), Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left }, cat)
	corner(search, 10)
	stroke(search, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, search)
	local cats = new("Frame", { Name = "Cats", Position = UDim2.fromOffset(14, 62), Size = UDim2.fromOffset(394, 110), BackgroundTransparency = 1 }, cat)
	wrap(cats, 6)
	for i, name in FurnitureConstants.CATEGORIES do
		wrapChip(cats, name, i, name, i == 1)
	end
	text(cat, "Heading", { Position = UDim2.fromOffset(14, 180), Size = UDim2.fromOffset(220, 30), TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Cards · 10" })
	for _, spec in { { "Shop", "SHOP", 236, 66, YELLOW }, { "Owned", "OWNED · 0", 308, 98, WHITE } } do
		local b = new("TextButton", { Name = spec[1], AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(spec[3] + spec[4] / 2, 195), Size = UDim2.fromOffset(spec[4], 30), BackgroundColor3 = spec[5], AutoButtonColor = false, FontFace = HEAD, TextSize = 12, TextColor3 = INK, Text = spec[2] }, cat)
		corner(b, 9)
		stroke(b, 2.5)
	end

	local grid = new("ScrollingFrame", { Name = "Grid", Position = UDim2.fromOffset(8, 218), Size = UDim2.fromOffset(406, 404), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = INK }, cat)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(122, 150), CellPadding = UDim2.fromOffset(8, 10), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, grid)

	-- a tile (cloned per piece)
	local tile = new("TextButton", { Name = "Tile", Size = UDim2.fromOffset(122, 150), BackgroundColor3 = WHITE, AutoButtonColor = false, Text = "", Visible = false }, grid)
	corner(tile, 12)
	stroke(tile, 3)
	local art = new("ViewportFrame", { Name = "Art", Position = UDim2.fromOffset(7, 7), Size = UDim2.fromOffset(108, 84), BackgroundColor3 = C("FFE3F0"), Ambient = C("C8C0D8"), LightColor = C("FFF6EE"), LightDirection = Vector3.new(-0.5, -1, -0.7) }, tile)
	corner(art, 9)
	stroke(art, 2.5)
	text(tile, "ItemName", { Position = UDim2.fromOffset(8, 94), Size = UDim2.fromOffset(106, 17), TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Glass case" })
	text(tile, "Sub", { Position = UDim2.fromOffset(8, 110), Size = UDim2.fromOffset(106, 14), FontFace = BODY_BOLD, TextSize = 11, TextColor3 = MUTED, TextTruncate = Enum.TextTruncate.AtEnd, Text = "3 cards" })
	local price = new("Frame", { Name = "Price", Position = UDim2.fromOffset(8, 126), Size = UDim2.fromOffset(106, 18), BackgroundTransparency = 1 }, tile)
	row(price, 5)
	new("ImageLabel", { Name = "Coin", Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, price)
	text(price, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), TextSize = 13, Text = "4,000" })
	local have = text(tile, "Have", { Position = UDim2.fromOffset(8, 125), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 19), BackgroundTransparency = 0, BackgroundColor3 = MINT, TextSize = 10, Text = "OWNED · 1 FREE", Visible = false })
	corner(have, 6)
	stroke(have, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, have)
	text(cat, "Empty", { Position = UDim2.fromOffset(14, 260), Size = UDim2.fromOffset(392, 40), FontFace = BODY, TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Text = "Nothing here yet", Visible = false })

	Build.BuildPanel(root)
	Build.PaintPanel(root)
	Build.LightPanel(root)
	Build.SaveAsk(root)
	-- which screen edge each part sticks to on screens wider (or narrower) than the canvas: the
	-- controller slides Left ones to the left edge, Right ones to the right edge, and Room ones
	-- to stay centred over the room between them (each with its <name>Shadow)
	local pins = {
		Left = { "Catalog", "BuildPanel", "PaintPanel", "LightPanel", "Hint" },
		Right = { "Coins", "Undo", "Redo", "Turn", "Cancel", "Save", "SaveAsk" },
		Room = { "Tabs", "SizeAsk" },
	}
	for pin, names in pins do
		for _, name in names do
			for _, inst in { root:FindFirstChild(name), root:FindFirstChild(name .. "Shadow") } do
				inst:SetAttribute("Pin", pin)
			end
		end
	end
	root.Parent = frames
	return root
end

-- [[ Paint ]]

function Build.PaintPanel(root: Instance)
	local panel = card(root, "PaintPanel", DRAWER[1], DRAWER[2], DRAWER[3], DRAWER[4], CREAM, 20, 6)
	panel.Visible = false
	root.PaintPanelShadow.Visible = false
	text(panel, "PaintTitle", { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(392, 26), TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, Text = "PAINT · GLASS CASE" })
	text(panel, "Free", { Position = UDim2.fromOffset(14, 40), Size = UDim2.fromOffset(392, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = "Painting is free · undo works here too" })
	local slots = new("Frame", { Name = "Slots", Position = UDim2.fromOffset(14, 66), Size = UDim2.fromOffset(392, 32), BackgroundTransparency = 1 }, panel)
	row(slots, 8)
	for i, spec in { { "Main", "MAIN" }, { "Trim", "TRIM" }, { "Details", "DETAILS" } } do
		local b = new("TextButton", { Name = spec[1], LayoutOrder = i, Size = UDim2.fromOffset(110, 32), BackgroundColor3 = if i == 1 then YELLOW else WHITE, AutoButtonColor = false, FontFace = HEAD, TextSize = 12, TextColor3 = INK, Text = spec[2] }, slots)
		corner(b, 9)
		stroke(b, 2.5)
		b:SetAttribute("NoButtonScale", true)
	end
	local sw = new("Frame", { Name = "Swatches", Position = UDim2.fromOffset(16, 110), Size = UDim2.fromOffset(390, 250), BackgroundTransparency = 1 }, panel)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(56, 56), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, sw)
	for i, hex in FurnitureConstants.PAINT do
		local b = new("TextButton", { Name = "S" .. i, LayoutOrder = i, BackgroundColor3 = C(hex), AutoButtonColor = false, Text = "" }, sw)
		corner(b, 12)
		new("UIStroke", { Name = "Ring", Color = INK, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		b:SetAttribute("Colour", hex)
		b:SetAttribute("NoButtonScale", true)
	end

	-- your own colour
	new("Frame", { Name = "Rule", Position = UDim2.fromOffset(14, 366), Size = UDim2.fromOffset(392, 3), BackgroundColor3 = C("E4DAC6"), BorderSizePixel = 0 }, panel)
	text(panel, "MineLabel", { Position = UDim2.fromOffset(14, 378), Size = UDim2.fromOffset(300, 18), FontFace = BODY, TextSize = 13, TextColor3 = MUTED, Text = "YOUR COLOUR" })
	local function bar(name: string, y: number): Frame
		local b = new("TextButton", { Name = name, Position = UDim2.fromOffset(14, y), Size = UDim2.fromOffset(296, 30), BackgroundColor3 = WHITE, AutoButtonColor = false, Text = "" }, panel)
		corner(b, 9)
		stroke(b, 2.5)
		b:SetAttribute("NoButtonScale", true)
		local knob = new("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 38), BackgroundColor3 = WHITE, ZIndex = 3 }, b)
		corner(knob, 5)
		stroke(knob, 3)
		return b
	end
	local hue = bar("Hue", 404)
	local keys = {}
	for i = 0, 6 do
		table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i % 6) / 6, 1, 1)))
	end
	new("UIGradient", { Color = ColorSequence.new(keys) }, hue)
	local shade = bar("Shade", 450)
	new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.5, C("FF9EC4")), ColorSequenceKeypoint.new(1, INK) }) }, shade)
	local mine = new("Frame", { Name = "Mine", Position = UDim2.fromOffset(324, 404), Size = UDim2.fromOffset(82, 76), BackgroundColor3 = C("FF9EC4") }, panel)
	corner(mine, 12)
	stroke(mine, 3)
	text(panel, "MineTip", { Position = UDim2.fromOffset(14, 492), Size = UDim2.fromOffset(392, 34), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Slide to pick any colour: the part changes as you go" })
	button(panel, "Reset", 14, 562, 186, 52, WHITE, "RESET PART", 13)
	button(panel, "Done", 214, 562, 190, 52, MINT, "DONE", 15)
end

-- [[ SAVE shows what you buy ]]

function Build.SaveAsk(root: Instance)
	local scrim = new("TextButton", { Name = "SaveScrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("120E22"), BackgroundTransparency = 0.55, AutoButtonColor = false, Text = "", Visible = false, ZIndex = 4 }, root)
	scrim:SetAttribute("NoButtonScale", true)
	-- (anchored at its bottom, just over SAVE: the controller sets its height to fit the list)
	local ask = card(root, "SaveAsk", 900, 236, 364, 404, CREAM, 18, 6)
	ask.Visible = false
	ask.AnchorPoint = Vector2.new(0, 1)
	ask.Position = UDim2.fromOffset(900, 624)
	root.SaveAskShadow.Visible = false
	root.SaveAskShadow.AnchorPoint = Vector2.new(0, 1)
	root.SaveAskShadow.Position = UDim2.fromOffset(906, 630)
	ask.ZIndex = 6
	root.SaveAskShadow.ZIndex = 5
	text(ask, "Title", { Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(332, 24), TextSize = 18, Text = "Buying with this save" })
	text(ask, "Sub", { Position = UDim2.fromOffset(16, 40), Size = UDim2.fromOffset(332, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = "Painting and moving things is free" })
	local list = new("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(16, 64), Size = UDim2.new(0, 338, 1, -180), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = INK }, ask)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)
	-- a row (cloned per thing bought)
	local r = new("Frame", { Name = "Row", Size = UDim2.fromOffset(326, 42), BackgroundTransparency = 1, Visible = false }, list)
	text(r, "RowName", { Position = UDim2.fromOffset(0, 5), Size = UDim2.fromOffset(220, 18), TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Card cabinet" })
	text(r, "Kind", { Position = UDim2.fromOffset(0, 22), Size = UDim2.fromOffset(220, 14), FontFace = BODY_BOLD, TextSize = 11, TextColor3 = MUTED, Text = "Furniture" })
	local rp = new("Frame", { Name = "Price", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(326, 20), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), BackgroundTransparency = 1 }, r)
	row(rp, 5)
	new("ImageLabel", { Name = "Coin", Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, rp)
	text(rp, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), TextSize = 13, Text = "8,000" })
	new("Frame", { Name = "Line", Position = UDim2.fromOffset(0, 40), Size = UDim2.fromOffset(326, 2), BackgroundColor3 = C("E4DAC6"), BorderSizePixel = 0 }, r)

	local total = new("Frame", { Name = "Total", Position = UDim2.new(0, 16, 1, -108), Size = UDim2.fromOffset(332, 30), BackgroundTransparency = 1 }, ask)
	text(total, "Label", { Size = UDim2.fromOffset(160, 30), TextSize = 15, Text = "Total" })
	local tp = new("Frame", { Name = "Price", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(332, 15), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), BackgroundTransparency = 1 }, total)
	row(tp, 6)
	new("ImageLabel", { Name = "Coin", Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, tp)
	text(tp, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), TextSize = 17, Text = "16,500" })
	button(ask, "Back", 16, 338, 120, 50, WHITE, "BACK", 13)
	button(ask, "Pay", 148, 338, 200, 50, MINT, "PAY & SAVE", 15)
	for _, spec in { { "Back", 16, 120 }, { "Pay", 148, 200 } } do
		ask[spec[1]].Position = UDim2.new(0, spec[2] + spec[3] / 2, 1, -41)
		ask[spec[1] .. "Shadow"].Position = UDim2.new(0, spec[2] + 3, 1, -63)
	end
end

-- [[ Build mode (board 117) ]]

local function chip(parent: Instance, name: string, x: number, y: number, w: number, label: string, on: boolean?): TextButton
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + 16), Size = UDim2.fromOffset(w, 32), BackgroundColor3 = if on then YELLOW else WHITE, AutoButtonColor = false, FontFace = HEAD, TextSize = 12, TextColor3 = INK, Text = label }, parent)
	corner(b, 9)
	stroke(b, 2.5)
	return b
end

function Build.BuildPanel(root: Instance)
	-- DECORATE | BUILD, centred over the room
	local tabs = new("Frame", { Name = "Tabs", Position = UDim2.fromOffset(738 - 130, 56), Size = UDim2.fromOffset(260, 44), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, root)
	corner(tabs, 12)
	stroke(tabs, 3)
	for i, spec in { { "Decorate", "DECORATE" }, { "Build", "BUILD" } } do
		local b = new("TextButton", { Name = spec[1], AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(4 + (i - 1) * 126 + 63, 22), Size = UDim2.fromOffset(122, 36), BackgroundColor3 = if i == 1 then LILAC else CREAM, AutoButtonColor = false, FontFace = HEAD, TextSize = 14, TextColor3 = INK, Text = spec[2] }, tabs)
		corner(b, 9)
	end

	local panel = card(root, "BuildPanel", DRAWER[1], DRAWER[2], DRAWER[3], DRAWER[4], CREAM, 20, 6)
	panel.Visible = false
	root.BuildPanelShadow.Visible = false
	local cats = new("Frame", { Name = "Cats", Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(394, 72), BackgroundTransparency = 1 }, panel)
	wrap(cats, 6)
	for i, spec in { { "Floor", "Floor" }, { "Wall", "Walls" }, { "Ceiling", "Ceiling" }, { "Window", "Window" }, { "View", "View" }, { "Light", "Lights" }, { "Size", "Size" } } do
		wrapChip(cats, spec[1], i, spec[2], i == 1)
	end

	-- walls: which ones a tap paints
	local walls = new("Frame", { Name = "Walls", Position = UDim2.fromOffset(14, 96), Size = UDim2.fromOffset(392, 52), BackgroundTransparency = 1, Visible = false }, panel)
	text(walls, "Label", { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(76, 32), FontFace = BODY, TextSize = 12, TextColor3 = MUTED, Text = "PAINTING" })
	chip(walls, "All", 76, 0, 96, "ALL WALLS", true)
	chip(walls, "B", 178, 0, 68, "BACK")
	chip(walls, "L", 252, 0, 66, "LEFT")
	chip(walls, "R", 324, 0, 68, "RIGHT")
	text(walls, "Tip", { Position = UDim2.fromOffset(76, 34), Size = UDim2.fromOffset(316, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = "or tap a wall in your room" })
	-- lights (board 120, A): the ceiling spots, the dimmer, how lamps glow (the moods are the grid)
	local lo = new("Frame", { Name = "LightOpts", Position = UDim2.fromOffset(14, 96), Size = UDim2.fromOffset(392, 146), BackgroundTransparency = 1, Visible = false }, panel)
	local function label(parent: Instance, name: string, y: number, txt: string)
		text(parent, name, { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(120, 32), FontFace = BODY, TextSize = 12, TextColor3 = MUTED, Text = txt })
	end
	label(lo, "CeilingLabel", 0, "CEILING LIGHTS")
	local ceil = new("Frame", { Name = "Ceiling", Position = UDim2.fromOffset(124, 0), Size = UDim2.fromOffset(268, 32), BackgroundTransparency = 1 }, lo)
	chip(ceil, "On", 0, 0, 130, "ON", true)
	chip(ceil, "Off", 138, 0, 130, "OFF")
	label(lo, "DimmerLabel", 40, "DIMMER")
	local dim = new("Frame", { Name = "Dimmer", Position = UDim2.fromOffset(124, 40), Size = UDim2.fromOffset(268, 32), BackgroundTransparency = 1 }, lo)
	for i = 1, #BuildConstants.BRIGHT do
		chip(dim, "D" .. i, (i - 1) * 54, 0, 50, "", i <= 3)
	end
	label(lo, "GlowLabel", 80, "LAMP GLOW")
	local glow = new("Frame", { Name = "Glow", Position = UDim2.fromOffset(124, 80), Size = UDim2.fromOffset(268, 32), BackgroundTransparency = 1 }, lo)
	chip(glow, "W", 0, 0, 86, "WARM", true)
	chip(glow, "M", 91, 0, 86, "MOOD")
	chip(glow, "O", 182, 0, 86, "OFF")
	text(lo, "Tip", { Position = UDim2.fromOffset(0, 120), Size = UDim2.fromOffset(392, 18), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = "These are free · OFF lets your lamps and LEDs light the room" })

	-- (the controller moves the grid down under Walls / LightOpts when they show)
	local grid = new("ScrollingFrame", { Name = "Grid", Position = UDim2.fromOffset(8, 96), Size = UDim2.fromOffset(406, 526), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = INK }, panel)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(122, 146), CellPadding = UDim2.fromOffset(8, 10), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, grid)
	local tile = new("TextButton", { Name = "Tile", Size = UDim2.fromOffset(122, 146), BackgroundColor3 = WHITE, AutoButtonColor = false, Text = "", Visible = false }, grid)
	corner(tile, 12)
	new("UIStroke", { Name = "Ring", Color = INK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tile)
	local sw = new("Frame", { Name = "Swatch", Position = UDim2.fromOffset(7, 7), Size = UDim2.fromOffset(108, 82), BackgroundColor3 = C("D9B48A") }, tile)
	corner(sw, 9)
	stroke(sw, 2.5)
	local pic = new("ImageLabel", { Name = "Pic", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(54, 54), Visible = false }, sw)
	corner(pic, 9)
	text(tile, "ItemName", { Position = UDim2.fromOffset(8, 94), Size = UDim2.fromOffset(106, 17), TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Light oak" })
	local price = new("Frame", { Name = "Price", Position = UDim2.fromOffset(8, 120), Size = UDim2.fromOffset(106, 18), BackgroundTransparency = 1 }, tile)
	row(price, 5)
	new("ImageLabel", { Name = "Coin", Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, price)
	text(price, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), TextSize = 13, Text = "2,000" })
	local have = text(tile, "Have", { Position = UDim2.fromOffset(8, 119), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 19), BackgroundTransparency = 0, BackgroundColor3 = MINT, TextSize = 10, Text = "OWNED", Visible = false })
	corner(have, 6)
	stroke(have, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, have)

	-- sizes: the three rooms stacked
	local plans = new("Frame", { Name = "Plans", Position = UDim2.fromOffset(14, 96), Size = UDim2.fromOffset(392, 526), BackgroundTransparency = 1, Visible = false }, panel)
	local tints = { Cosy = C("F3EEE0"), Big = C("DCEBFF"), Huge = C("EDE4FF") }
	for i, key in BuildConstants.SIZE_ORDER do
		local spec = BuildConstants.SIZES[key]
		local pc = new("Frame", { Name = key, Position = UDim2.fromOffset(0, (i - 1) * 160), Size = UDim2.fromOffset(392, 148), BackgroundColor3 = tints[key], BorderSizePixel = 0 }, plans)
		corner(pc, 16)
		stroke(pc, 3)
		local sc = 0.55 + (i - 1) * 0.2
		local fl = new("Frame", { Name = "Floor", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(64, 74), Size = UDim2.fromOffset(math.floor(100 * sc), math.floor(70 * sc)), BackgroundColor3 = C("E9C79A"), BorderSizePixel = 0 }, pc)
		corner(fl, 6)
		stroke(fl, 3)
		text(pc, "PlanName", { Position = UDim2.fromOffset(136, 12), Size = UDim2.fromOffset(150, 26), TextSize = 20, Text = spec.Name })
		local lvl = text(pc, "Level", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(376, 14), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), BackgroundTransparency = 0, BackgroundColor3 = WHITE, TextSize = 11, Text = `LEVEL {spec.Level}`, Visible = spec.Level > 1 })
		corner(lvl, 7)
		stroke(lvl, 2)
		new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }, lvl)
		text(pc, "Dims", { Position = UDim2.fromOffset(136, 40), Size = UDim2.fromOffset(240, 22), TextSize = 16, Text = `{spec.W} × {spec.D} studs` })
		text(pc, "Pieces", { Position = UDim2.fromOffset(136, 62), Size = UDim2.fromOffset(240, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = `up to {spec.Max} pieces` })
		local buy = button(pc, "Buy", 136, 92, 240, 40, YELLOW, "", 14)
		local r = new("Frame", { Name = "Price", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), BackgroundTransparency = 1, ZIndex = 3 }, buy)
		row(r, 6)
		new("ImageLabel", { Name = "Coin", Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1, ZIndex = 3 }, r)
		text(r, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), TextSize = 15, Text = string.format("%d", spec.Price):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""), ZIndex = 3 })
		local yours = text(pc, "Yours", { Position = UDim2.fromOffset(136, 92), Size = UDim2.fromOffset(240, 40), BackgroundTransparency = 0, BackgroundColor3 = MINT, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Text = "YOURS", Visible = false })
		corner(yours, 12)
		stroke(yours, 3)
	end
	text(plans, "Note", { Position = UDim2.fromOffset(0, 490), Size = UDim2.fromOffset(392, 40), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "A bigger room is yours straight away. The walls move out; your furniture stays where it is." })

	-- "make it bigger?" (over the room)
	local ask = card(root, "SizeAsk", 738 - 180, 220, 360, 200, CREAM, 20, 6)
	ask.Visible = false
	root.SizeAskShadow.Visible = false
	ask.ZIndex = 5
	root.SizeAskShadow.ZIndex = 4
	text(ask, "Title", { Position = UDim2.fromOffset(20, 16), Size = UDim2.fromOffset(320, 26), TextSize = 20, Text = "Make it bigger?", ZIndex = 6 })
	text(ask, "Body", { Position = UDim2.fromOffset(20, 48), Size = UDim2.fromOffset(320, 72), FontFace = BODY_BOLD, TextSize = 14, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Your room grows to 30 × 24. The walls move out; everything stays where it is.", ZIndex = 6 })
	local nn = button(ask, "NotNow", 20, 132, 130, 46, WHITE, "NOT NOW", 13)
	local by = button(ask, "Buy", 162, 132, 178, 46, YELLOW, "BUY · 25,000", 14)
	for _, b in { nn, by, ask.NotNowShadow, ask.BuyShadow } do
		b.ZIndex = if b:IsA("TextButton") then 7 else 6
	end
end

-- [[ LIGHT (board 121) ]]

function Build.LightPanel(root: Instance)
	local panel = card(root, "LightPanel", DRAWER[1], DRAWER[2], DRAWER[3], DRAWER[4], CREAM, 20, 6)
	panel.Visible = false
	root.LightPanelShadow.Visible = false
	text(panel, "LightTitle", { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(392, 26), TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, Text = "LIGHT · LED STRIP" })
	text(panel, "Free", { Position = UDim2.fromOffset(14, 40), Size = UDim2.fromOffset(392, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = "Free · undo works here too" })
	local power = new("Frame", { Name = "Power", Position = UDim2.fromOffset(14, 68), Size = UDim2.fromOffset(392, 32), BackgroundTransparency = 1 }, panel)
	chip(power, "On", 0, 0, 190, "ON", true)
	chip(power, "Off", 202, 0, 190, "OFF")
	text(panel, "ColourLabel", { Position = UDim2.fromOffset(14, 116), Size = UDim2.fromOffset(200, 20), TextSize = 13, Text = "COLOUR" })
	local cols = new("Frame", { Name = "Colours", Position = UDim2.fromOffset(16, 142), Size = UDim2.fromOffset(390, 170), BackgroundTransparency = 1 }, panel)
	wrap(cols, 8)
	local own = new("TextButton", { Name = "Own", LayoutOrder = 0, Size = UDim2.fromOffset(120, 44), BackgroundColor3 = WHITE, AutoButtonColor = false, FontFace = HEAD, TextSize = 11, TextColor3 = INK, Text = "AS IT COMES" }, cols)
	corner(own, 10)
	new("UIStroke", { Name = "Ring", Color = INK, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, own)
	own:SetAttribute("NoButtonScale", true)
	for i, hex in FurnitureConstants.LIGHT.COLOURS do
		local rb = hex == "RAINBOW"
		local b = new("TextButton", { Name = "C" .. i, LayoutOrder = i, Size = UDim2.fromOffset(if rb then 96 else 44, 44), BackgroundColor3 = if rb then WHITE else C(hex), AutoButtonColor = false, FontFace = HEAD, TextSize = 10, TextColor3 = INK, Text = if rb then "RAINBOW" else "" }, cols)
		corner(b, 10)
		new("UIStroke", { Name = "Ring", Color = INK, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		if rb then
			local keys = {}
			for k = 0, 6 do
				table.insert(keys, ColorSequenceKeypoint.new(k / 6, Color3.fromHSV((k % 6) / 6, 0.6, 1)))
			end
			new("UIGradient", { Color = ColorSequence.new(keys) }, b)
		end
		b:SetAttribute("NoButtonScale", true)
	end
	text(panel, "EffectLabel", { Position = UDim2.fromOffset(14, 330), Size = UDim2.fromOffset(200, 20), TextSize = 13, Text = "EFFECT" })
	local fx = new("Frame", { Name = "Effects", Position = UDim2.fromOffset(14, 356), Size = UDim2.fromOffset(392, 76), BackgroundTransparency = 1 }, panel)
	wrap(fx, 6)
	for i, name in FurnitureConstants.LIGHT.EFFECTS do
		wrapChip(fx, "FX" .. i, i, name, i == 1)
	end
	text(panel, "Tip", { Position = UDim2.fromOffset(14, 446), Size = UDim2.fromOffset(392, 50), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "AS IT COMES follows the room's lamp glow (Build · Lights). The ceiling lights switch there turns every ceiling light off." })
	button(panel, "Done", 14, 562, 390, 52, MINT, "DONE", 15)
end

return Build
