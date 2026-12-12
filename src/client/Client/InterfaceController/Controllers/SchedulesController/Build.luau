--| Schedules UI builder
-- Builds Interface.Frames.Schedules from design board "122 · Idol schedules":
--   Title / Sub (top left), Coins (pill), Close
--   Slots    the left panel: Heading, Count, List (a ScrollingFrame) with Slot1–5. Each Slot:
--            Card (+ Card2 for a 2-card job; each has a Fit UIScale), JobName, Who, Bar.Fill, Time, Pay, Collect,
--            Ready (BACK!), Empty (a dashed row: Plus, Label), Locked (VIP: Label, Get)
--   Board    the right panel: Heading, Refresh (new jobs in …), Job1–5. Each Job: IconBox.Icon,
--            JobName, Needs, Coin + Pay, Extra, Send (its label says OUT / FULL when it can't)
--   Picker   the send sheet over everything: Dim, Sheet (Title, Sub, Close, Grid with an Item
--            template: Card, Line, Ring; Empty), Summary (rows Base / Rarity / Bias / Total /
--            Extra / Back as Label + Value, Note), Send
-- Run once in Edit (an existing one is replaced):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("SchedulesController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Build(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
-- SchedulesController finds everything by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local BLUE = C("9ED8F5")
local RED = C("FF5A4E")
local SAND = C("F3EEE0")
local MUTED = C("6B6480")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local Build = {}
Build.SLOTS = 5
Build.JOBS = 5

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

local function stroke(p: Instance, t: number)
	new("UIStroke", { Color = INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a chunky button with a hard shadow (<name>Shadow); centre-anchored for ButtonScale
local function button(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, label: string, size: number?): TextButton
	local shadow = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + 3, y + 3), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(shadow, 12)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, AutoButtonColor = false, FontFace = HEAD, TextSize = size or 15, TextColor3 = INK, Text = label, ZIndex = 2 }, parent)
	corner(b, 12)
	stroke(b, 3)
	return b
end

local function panel(parent: Instance, name: string, x: number, y: number, w: number, h: number): Frame
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + 7, y + 7), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, 22)
	local p = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, parent)
	corner(p, 22)
	stroke(p, 4)
	return p
end

local function coinRow(parent: Instance, name: string, props: { [string]: any }, size: number): Frame
	local row = new("Frame", { Name = name, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size + 4) }, parent)
	for k, v in props do
		(row :: any)[k] = v
	end
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	new("ImageLabel", { Name = "Coin", LayoutOrder = 1, Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Image = Currencies.Coins.Icon, ScaleType = Enum.ScaleType.Fit }, row)
	text(row, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size + 4), TextSize = size, Text = "1,400" })
	return row
end

local function slotRow(parent: Instance, i: number)
	local W, H = 476, 132
	local row = new("Frame", { Name = `Slot{i}`, LayoutOrder = i, Size = UDim2.fromOffset(W, H), BackgroundColor3 = WHITE }, parent)
	corner(row, 16)
	stroke(row, 3)
	local c1 = Photocard.Build(row, "Card", 78, 104)
	c1.Position = UDim2.fromOffset(12, 14)
	c1:SetAttribute("CardFx", "Tile")
	local c2 = Photocard.Build(row, "Card2", 60, 80)
	c2.Position = UDim2.fromOffset(62, 40)
	c2:SetAttribute("CardFx", "Tile")
	c2.Visible = false
	-- (a 2-card job shrinks both into the card column, fanned: SchedulesController sets these)
	new("UIScale", { Name = "Fit" }, c1)
	new("UIScale", { Name = "Fit" }, c2)
	text(row, "JobName", { Position = UDim2.fromOffset(110, 14), Size = UDim2.fromOffset(250, 22), TextSize = 17, Text = "Radio guest spot" })
	text(row, "Who", { Position = UDim2.fromOffset(110, 38), Size = UDim2.fromOffset(340, 18), FontFace = BODY_BOLD, TextSize = 14, TextColor3 = MUTED, TextTruncate = Enum.TextTruncate.AtEnd, Text = "J-HOPE · Lucky Draw · BTS" })
	local bar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(110, 66), Size = UDim2.fromOffset(340, 16), BackgroundColor3 = C("EFE7D4") }, row)
	corner(bar, 8)
	stroke(bar, 2.5)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.6, 1), BackgroundColor3 = BLUE, BorderSizePixel = 0 }, bar)
	corner(fill, 8)
	text(row, "Time", { Position = UDim2.fromOffset(110, 90), Size = UDim2.fromOffset(170, 18), FontFace = BODY, TextSize = 14, Text = "Back in 23 min" })
	text(row, "Pay", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(450, 90), Size = UDim2.fromOffset(200, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "400 coins · 3 card points" })
	local collect = button(row, "Collect", 110, 72, 150, 42, MINT, "COLLECT", 15)
	collect.Visible = false
	row.CollectShadow.Visible = false
	local ready = text(row, "Ready", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(462, 12), Size = UDim2.fromOffset(80, 18), TextSize = 13, TextColor3 = C("2E8A4E"), TextXAlignment = Enum.TextXAlignment.Right, Text = "BACK!", Visible = false })
	ready.ZIndex = 2
	-- an empty slot
	local empty = new("Frame", { Name = "Empty", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C("F6F0E2"), Visible = false, ZIndex = 3 }, row)
	corner(empty, 16)
	text(empty, "Plus", { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 36), TextSize = 32, TextTransparency = 0.6, TextXAlignment = Enum.TextXAlignment.Center, Text = "+", ZIndex = 3 })
	text(empty, "Label", { Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 20), FontFace = BODY, TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Text = "Pick a job on the right to send a card", ZIndex = 3 })
	-- a VIP slot you don't have
	local locked = new("Frame", { Name = "Locked", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C("FFF6D6"), Visible = false, ZIndex = 3 }, row)
	corner(locked, 16)
	text(locked, "Label", { Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -200, 1, 0), FontFace = BODY, TextSize = 15, TextWrapped = true, Text = "VIP slot: send 2 more cards out at once", ZIndex = 3 })
	local get = button(locked, "Get", W - 20 - 150, (H - 44) / 2, 150, 44, YELLOW, "GET VIP", 14)
	get.ZIndex = 4
	locked.GetShadow.ZIndex = 3
end

local function jobRow(parent: Instance, i: number)
	local W, H = 588, 80
	local row = new("Frame", { Name = `Job{i}`, LayoutOrder = i, Size = UDim2.fromOffset(W, H), BackgroundColor3 = WHITE }, parent)
	corner(row, 14)
	stroke(row, 3)
	local box = new("Frame", { Name = "IconBox", Position = UDim2.fromOffset(12, 14), Size = UDim2.fromOffset(52, 52), BackgroundColor3 = BLUE }, row)
	corner(box, 12)
	stroke(box, 2.5)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(42, 42), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "" }, box)
	text(row, "JobName", { Position = UDim2.fromOffset(78, 16), Size = UDim2.fromOffset(270, 22), TextSize = 16, RichText = true, Text = "Radio guest spot" })
	text(row, "Needs", { Position = UDim2.fromOffset(78, 42), Size = UDim2.fromOffset(270, 18), FontFace = BODY_BOLD, TextSize = 14, TextColor3 = MUTED, RichText = true, Text = "15 min · any spare card" })
	coinRow(row, "Pay", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(470, 14) }, 18)
	text(row, "Extra", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(470, 42), Size = UDim2.fromOffset(140, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "+1 card point" })
	button(row, "Send", W - 12 - 96, (H - 44) / 2, 96, 44, YELLOW, "SEND", 14)
end

function Build.Build(frames: Instance)
	local old = frames:FindFirstChild("Schedules")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Schedules", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local bg = new("Frame", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, root)
	bg.Active = true
	-- (the same backdrop as the Binder and Market: a white frame under the gradient, which multiplies)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C("3B2F66"), C("221C36")) }, bg)

	text(root, "Title", { Position = UDim2.fromOffset(64, 40), Size = UDim2.fromOffset(500, 36), TextSize = 30, TextColor3 = CREAM, Text = "Schedules" })
	text(root, "Sub", { Position = UDim2.fromOffset(64, 78), Size = UDim2.fromOffset(600, 18), FontFace = BODY_BOLD, TextSize = 15, TextColor3 = CREAM, TextTransparency = 0.3, Text = "Send a spare card out on a job · it comes back with rewards" })
	-- the coins: the Binder's chip (faint cream on the backdrop, cream text), beside Close
	local coins = new("Frame", { Name = "Coins", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(1148, 68), Size = UDim2.fromOffset(0, 38), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BackgroundTransparency = 0.9 }, root)
	corner(coins, 12)
	new("UIStroke", { Color = CREAM, Thickness = 2, Transparency = 0.8, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, coins)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 14) }, coins)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, coins)
	new("ImageLabel", { Name = "Icon", LayoutOrder = 1, Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = Currencies.Coins.Icon, ScaleType = Enum.ScaleType.Fit }, coins)
	text(coins, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), FontFace = BODY, TextSize = 17, TextColor3 = CREAM, Text = "999,563,517" })
	button(root, "Close", 1164, 42, 52, 52, RED, "X", 20)

	-- left: the slots
	local slots = panel(root, "Slots", 56, 124, 520, 566)
	text(slots, "Heading", { Position = UDim2.fromOffset(20, 18), Size = UDim2.fromOffset(250, 24), TextSize = 19, Text = "ON A SCHEDULE" })
	text(slots, "Count", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(500, 22), Size = UDim2.fromOffset(200, 18), FontFace = BODY, TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "2 of 3 out" })
	local list = new("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(16, 54), Size = UDim2.fromOffset(492, 500), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = INK, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y }, slots)
	new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	new("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 6) }, list)
	for i = 1, Build.SLOTS do
		slotRow(list, i)
	end

	-- right: today's jobs
	local board = panel(root, "Board", 600, 124, 624, 566)
	text(board, "Heading", { Position = UDim2.fromOffset(20, 18), Size = UDim2.fromOffset(250, 24), TextSize = 19, Text = "TODAY'S JOBS" })
	text(board, "Refresh", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(604, 22), Size = UDim2.fromOffset(260, 18), FontFace = BODY, TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "new jobs in 2 h 14 min" })
	local jobs = new("Frame", { Name = "Jobs", Position = UDim2.fromOffset(18, 56), Size = UDim2.fromOffset(588, 496), BackgroundTransparency = 1 }, board)
	new("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, jobs)
	for i = 1, Build.JOBS do
		jobRow(jobs, i)
	end

	-- the send sheet
	local picker = new("Frame", { Name = "Picker", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 10 }, root)
	local dim = new("TextButton", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("14102A"), BackgroundTransparency = 0.35, Text = "", AutoButtonColor = false, ZIndex = 10 }, picker)
	dim:SetAttribute("NoButtonScale", true)
	local sheet = panel(picker, "Sheet", 190, 66, 900, 590)
	sheet.ZIndex = 11
	picker.SheetShadow.ZIndex = 10
	text(sheet, "Title", { Position = UDim2.fromOffset(26, 22), Size = UDim2.fromOffset(700, 30), TextSize = 24, Text = "Variety show taping", ZIndex = 12 })
	text(sheet, "Sub", { Position = UDim2.fromOffset(26, 56), Size = UDim2.fromOffset(780, 18), FontFace = BODY_BOLD, TextSize = 14, TextColor3 = MUTED, Text = "4 hours · a card from your bias's group · spares only: pinned cards and last copies stay home", ZIndex = 12 })
	local close = button(sheet, "Close", 900 - 26 - 46, 20, 46, 46, RED, "X", 18)
	close.ZIndex = 13
	sheet.CloseShadow.ZIndex = 12
	local grid = new("ScrollingFrame", { Name = "Grid", Position = UDim2.fromOffset(22, 92), Size = UDim2.fromOffset(540, 476), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = INK, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 12 }, sheet)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(118, 172), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingTop = UDim.new(0, 8) }, grid)
	local item = new("TextButton", { Name = "Item", Size = UDim2.fromOffset(118, 172), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 12 }, grid)
	local ring = new("Frame", { Name = "Ring", Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(110, 142), BackgroundTransparency = 1, Visible = false, ZIndex = 12 }, item)
	corner(ring, 14)
	new("UIStroke", { Color = RED, Thickness = 4 }, ring)
	local ic = Photocard.Build(item, "Card", 98, 132)
	ic.Position = UDim2.fromOffset(10, 8)
	ic:SetAttribute("CardFx", "Tile")
	text(item, "Line", { Position = UDim2.fromOffset(0, 148), Size = UDim2.fromOffset(118, 18), FontFace = BODY, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "1 spare · ×1.5", ZIndex = 12 })
	-- (on the sheet, not in the grid: the grid's layout squeezed it into one card's cell)
	text(sheet, "Empty", { Position = UDim2.fromOffset(42, 250), Size = UDim2.fromOffset(500, 60), FontFace = BODY, TextSize = 16, TextColor3 = MUTED, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "No spares fit this job yet. Duplicates from packs land here.", Visible = false, ZIndex = 12 })

	local sum = new("Frame", { Name = "Summary", Position = UDim2.fromOffset(584, 92), Size = UDim2.fromOffset(290, 386), BackgroundColor3 = WHITE, ZIndex = 12 }, sheet)
	corner(sum, 16)
	stroke(sum, 3)
	text(sum, "Heading", { Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(258, 20), TextSize = 16, Text = "J-HOPE goes on", TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 12 })
	local rows = new("Frame", { Name = "Rows", Position = UDim2.fromOffset(16, 46), Size = UDim2.fromOffset(258, 230), BackgroundTransparency = 1, ZIndex = 12 }, sum)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, rows)
	for i, spec in { { "Base", "Base pay", "1,400" }, { "Rarity", "Lucky Draw ×1.5", "+700" }, { "Bias", "Your bias's group +25%", "+525" }, { "Total", "You get", "2,625" }, { "Extra", "and", "1 roll ticket" }, { "Back", "Back at", "03:42" } } do
		local r = new("Frame", { Name = spec[1], LayoutOrder = i, Size = UDim2.fromOffset(258, 22), BackgroundTransparency = 1, ZIndex = 12 }, rows)
		local strong = spec[1] == "Total"
		text(r, "Label", { Size = UDim2.fromOffset(170, 22), FontFace = BODY, TextSize = 14, TextColor3 = if strong then INK else MUTED, Text = spec[2], ZIndex = 12 })
		text(r, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(258, 0), Size = UDim2.fromOffset(120, 22), FontFace = if strong then HEAD else BODY, TextSize = if strong then 17 else 14, TextXAlignment = Enum.TextXAlignment.Right, Text = spec[3], ZIndex = 12 })
	end
	text(sum, "Note", { Position = UDim2.fromOffset(16, 290), Size = UDim2.fromOffset(258, 80), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "The copy is away until then: it can't be sold, traded in or listed. It always comes back.", ZIndex = 12 })
	local send = button(sheet, "Send", 584, 498, 290, 62, MINT, "SEND J-HOPE", 19)
	send.ZIndex = 13
	sheet.SendShadow.ZIndex = 12

	root.Parent = frames
	return root
end

return Build
