--| Encore Run builder (Studio, Edit mode)
-- Builds what Encore Run needs as real instances, from design boards "127 · Encore Run" and
-- "127b · run over". Run once in Studio Edit mode (existing ones are replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.EncoreController.Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Encore(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); B.Race(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); B.Track(); c:Destroy()
-- Just the answer bar on the live HUD: B.AnswerBar(<Frames>.Encore.Run). Just the gate (from the
-- Blender import in ServerStorage.EncoreGateImport): B.Gate(game.ReplicatedStorage.Assets.EncoreRun).
-- Just the rival ghost + tag: B.Rivals(game.ReplicatedStorage.Assets.EncoreRun).
-- Just the gate signs' far faces (on the gate already built): B.GateFar(game.ReplicatedStorage.Assets.EncoreRun).
-- Just the painted lanes: B.LanePaint(game.ReplicatedStorage.Assets.EncoreRun).
-- Just the top bar on the live HUD (takes the old score card, clip pill, coins, combo, standings
-- and "if it ended now" away): B.Top(<Frames>.Encore.Run).
-- Interface.Frames.Encore (EncoreController):
--   Run: Top (see Build.Top), Answers (Hint, Slot1–4: Tile (+ TileShadow; Chip.Shape,
--     Title, Artist, Picks.Dot1–3, UIStroke), Tag), Left / Right (+ shadows, Label),
--     Flash, Countdown (Label, Pop), Sticker (Label, Pop), Loading.
--   Over: Dim, Card (+ CardShadow): Band (Kicker, Title, Badge), Progress (Gates, Best, Bar.Fill,
--     Note), Coins / XP / Today tiles (Label, Value, Sub; Today: Bar.Fill), Board (Label, Row1 /
--     Row2 (Place, Player, Score)), Again + Back (+ shadows, Label).
-- ReplicatedStorage.Assets.EncoreRun (Runner): Chunk (a 200-stud stretch of the high street: the
--   N1–N7 / S1–S7 buildings and street furniture copied from Workspace.Map.SeoulStreet, a fresh
--   4-lane road; starts at x = 0, road top at y = 0, the run goes +X), Gate (Root at its centre:
--   the Blender gantry (assets/models/EncoreGate.blend → .fbx, asset 94221437075740): Gantry,
--   GantryTrim, SignFrame1–4 meshes; Lane1–4, Pad1–4; Sign1–4, the flat sign faces hung from the
--   crossbar and tipped 15° down at the runner, with SurfaceGui.Card: Panel (the near face: Band (Shape,
--   Number, Picks.Dot1–3), Title, Artist, UIScale) and Far (the far face: the lane's shape, big)),
--   LanePaint (the lanes' tint and painted shapes on the road up to a gate; Runner moves the one
--   copy to each new gate), GhostTag (BillboardGui: Label), RivalGhost (a plain R15 rig,
--   see-through, no accessories) and RivalTag (BillboardGui: Card (Player, Rank, Rainbow), Chip
--   (Shape, Hidden)) for race rivals.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local RankResult = require(ReplicatedStorage.Modules.UI.RankResult)
local DelaText = require(ReplicatedStorage.Modules.UI.DelaText)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local SAND = C("EFE7D4")
local YELLOW = C("FFE07A")
local PINK = C("FF9EC4")
local MINT = C("A7E9B8")
local BLUE = C("9ED8F5")
local LILAC = C("B9A6FF")
local RED = C("FF5A4E")
local MUTED = C("6B6480")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local COIN = Currencies.Coins.Icon
local CLOSE_ICON = "rbxassetid://118345756178429"
-- the four lanes, left to right as you run (Gate signs, the HUD's lane hints)
local LANE_COLOURS = { MINT, PINK, BLUE, YELLOW }
-- and their shapes (the gate signs' bands, the answer bar's chips, a rival's tag once they've locked in)
local LANE_SHAPES = { "●", "■", "▲", "◆" }

local Build = {}
Build.LANE_COLOURS = LANE_COLOURS
Build.LANE_SHAPES = LANE_SHAPES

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
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a box with a hard ink shadow (<name>Shadow), given by its top-left corner
local function boxed(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number, drop: number, colour: Color3, line: number?): Frame
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop, y + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local b = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(b, r)
	stroke(b, line or 4)
	return b
end

-- a button: centre-anchored (ButtonScale grows it from the middle) with its shadow
local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, r: number, colour: Color3, label: string, size: number, font: Font?): TextButton
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + 5, cy + 5), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	corner(b, r)
	stroke(b, 4)
	text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = font or HEAD, TextSize = size, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if colour == RED then CREAM else INK, Text = label })
	return b
end

-- a heart drawn from a turned square and two circles (Left, Right, Point: recoloured together)
local function heart(parent: Instance, name: string, x: number): Frame
	local h = new("Frame", { Name = name, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(30, 28), BackgroundTransparency = 1 }, parent)
	local point = new("Frame", { Name = "Point", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(15, 15), Size = UDim2.fromOffset(17, 17), Rotation = 45, BackgroundColor3 = RED, BorderSizePixel = 0 }, h)
	corner(point, 3)
	stroke(point, 2.5)
	for i, cx in { 9, 21 } do
		local lobe = new("Frame", { Name = if i == 1 then "Left" else "Right", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, 10), Size = UDim2.fromOffset(15, 15), BackgroundColor3 = RED, BorderSizePixel = 0, ZIndex = 2 }, h)
		corner(lobe, 8)
		stroke(lobe, 2.5)
	end
	-- covers the lobes' inner outline where they meet the point
	new("Frame", { Name = "Join", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(15, 14), Size = UDim2.fromOffset(12, 8), BackgroundColor3 = RED, BorderSizePixel = 0, ZIndex = 3 }, h)
	return h
end

-- [[ The run's HUD and the run-over card ]]

-- the answer bar (bottom middle, between the ‹ › buttons, a gap above the bottom edge; board "139a"): a tile per lane in
-- the lane's colour with its shape on a cream chip, the song's title and its artist, under the Hint
-- "NEXT GATE · FIND YOUR SHAPE" (the far gate shows only the shapes); the lane you're in lifts (Slot moves up,
-- thicker outline) with YOU over it (LOCKED IN as you pass the gate). Picks: rivals' rank-colour
-- dots once the gate has locked. Replaces the old Lanes pips.
local TILE_W, TILE_H, TILE_GAP = 188, 72, 14
local HINT_H = 22 -- the Hint pill over the row
-- the bottom row (the bar and the ‹ › buttons) keeps a clear gap above the screen's bottom edge
-- (a phone's home bar): the bar's bottom sits at BOTTOM_Y, the buttons' centres at BUTTON_Y
local BOTTOM_Y, BUTTON_Y = 672, 616
Build.BUTTON_Y = BUTTON_Y

function Build.AnswerBar(run: Instance)
	for _, n in { "Lanes", "Answers" } do
		local old = run:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local width = 4 * TILE_W + 3 * TILE_GAP
	local bar = new("Frame", { Name = "Answers", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(640, BOTTOM_Y), Size = UDim2.fromOffset(width + 6, HINT_H + TILE_H + 48), BackgroundTransparency = 1 }, run)
	local hint = text(bar, "Hint", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, -3, 0, 0), Size = UDim2.fromOffset(0, HINT_H), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = INK, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 12, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "NEXT GATE · FIND YOUR SHAPE" })
	corner(hint, HINT_H / 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, hint)
	for i = 1, 4 do
		local slot = new("Frame", { Name = "Slot" .. i, Position = UDim2.fromOffset((i - 1) * (TILE_W + TILE_GAP), HINT_H + 40), Size = UDim2.fromOffset(TILE_W + 6, TILE_H + 6), BackgroundTransparency = 1 }, bar)
		local shadow = new("Frame", { Name = "TileShadow", Position = UDim2.fromOffset(5, 5), Size = UDim2.fromOffset(TILE_W, TILE_H), BackgroundColor3 = INK, BorderSizePixel = 0 }, slot)
		corner(shadow, 14)
		local tile = new("Frame", { Name = "Tile", Size = UDim2.fromOffset(TILE_W, TILE_H), BackgroundColor3 = LANE_COLOURS[i], BorderSizePixel = 0 }, slot)
		corner(tile, 14)
		stroke(tile, 3)
		local chip = new("Frame", { Name = "Chip", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(10, TILE_H / 2), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, tile)
		corner(chip, 10)
		stroke(chip, 2.5)
		-- the lane's shape in the lane's colour, outlined, as the far gate shows it
		local shape = text(chip, "Shape", { Size = UDim2.fromScale(1, 1), TextSize = 28, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = LANE_COLOURS[i], Text = LANE_SHAPES[i] })
		new("UIStroke", { Color = INK, Thickness = 2 }, shape)
		-- the title on one line (scaled down to fit, then cut), the artist under it
		local title = text(tile, "Title", { Position = UDim2.fromOffset(58, 12), Size = UDim2.fromOffset(TILE_W - 66, 26), TextScaled = true, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Song title" })
		new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 12 }, title)
		local artist = text(tile, "Artist", { Position = UDim2.fromOffset(58, 40), Size = UDim2.fromOffset(TILE_W - 66, 18), FontFace = BODY_BOLD, TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = C("4A4560"), Text = "ARTIST" })
		artist:SetAttribute("FitTextSkip", true)
		-- rivals who picked this lane (once the gate locks): up to three rank-colour dots
		local picks = new("Frame", { Name = "Picks", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(TILE_W - 8, 0), Size = UDim2.fromOffset(52, 16), BackgroundTransparency = 1, ZIndex = 3 }, tile)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.Name }, picks)
		for d = 1, 3 do
			local dot = new("Frame", { Name = "Dot" .. d, Size = UDim2.fromOffset(14, 14), BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, picks)
			corner(dot, 7)
			stroke(dot, 2)
		end
		-- YOU / LOCKED IN over the lane you're in
		local tag = text(slot, "Tag", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(TILE_W / 2, -6), Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = INK, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 12, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "YOU", Visible = false })
		corner(tag, 12)
		new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, tag)
	end
	return bar
end

function Build.Encore(frames: Instance)
	local old = frames:FindFirstChild("Encore")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Encore", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, frames)
	local run = new("Frame", { Name = "Run", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, root)

	-- top middle: the joined top bar (boards "138a/b"), with the leave ✕ top right
	Build.Top(run)

	-- bottom middle: the answer bar (the gate's four songs, your lane lifted)
	Build.AnswerBar(run)

	-- bottom corners: lane buttons (phones; A / D and the arrows on a keyboard)
	button(run, "Left", 82, BUTTON_Y, 84, 84, 42, CREAM, "‹", 52)
	button(run, "Right", 1198, BUTTON_Y, 84, 84, 42, CREAM, "›", 52)
	for _, n in { "Left", "Right" } do
		run[n]:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
		run[n .. "Shadow"]:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
		run[n].Label.Position = UDim2.fromOffset(0, -4)
	end

	-- a red flash over everything when you lose a heart
	new("Frame", { Name = "Flash", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = RED, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 10 }, run)
	-- 3 · 2 · 1 · GO! before the first gate
	local count = new("Frame", { Name = "Countdown", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 330), Size = UDim2.fromOffset(220, 140), BackgroundTransparency = 1, Visible = false, ZIndex = 12 }, run)
	new("UIScale", { Name = "Pop" }, count)
	local cl = text(count, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 96, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = YELLOW, Text = "3", ZIndex = 12 })
	new("UIStroke", { Color = INK, Thickness = 6 }, cl)
	-- stickers mid-run (NEW BEST!, SPEED UP!)
	local sticker = new("Frame", { Name = "Sticker", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 250), Size = UDim2.fromOffset(340, 76), BackgroundColor3 = LILAC, BorderSizePixel = 0, Rotation = -4, Visible = false, ZIndex = 12 }, run)
	corner(sticker, 18)
	stroke(sticker, 5)
	new("UIScale", { Name = "Pop" }, sticker)
	text(sticker, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 36, TextXAlignment = Enum.TextXAlignment.Center, Text = "NEW BEST!", ZIndex = 12 })
	local loading = text(run, "Loading", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(320, 64), BackgroundColor3 = CREAM, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Text = "Loading songs…", Visible = false, ZIndex = 11 })
	corner(loading, 16)
	stroke(loading, 4)

	-- [[ Run over ]]
	local over = new("Frame", { Name = "Over", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	local dim = new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E0B1A"), BackgroundTransparency = 0.35, BorderSizePixel = 0 }, over)
	dim.Active = true
	local card = boxed(over, "Card", 290, 70, 700, 580, 24, 8, CREAM)
	card.ClipsDescendants = true
	local band = new("Frame", { Name = "Band", Size = UDim2.fromOffset(700, 100), BackgroundColor3 = PINK, BorderSizePixel = 0 }, card)
	corner(band, 24)
	new("Frame", { Name = "Square", Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(700, 30), BackgroundColor3 = PINK, BorderSizePixel = 0 }, band)
	new("Frame", { Name = "Line", Position = UDim2.fromOffset(0, 96), Size = UDim2.fromOffset(700, 4), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, band)
	text(band, "Kicker", { Position = UDim2.fromOffset(28, 18), Size = UDim2.fromOffset(400, 16), TextSize = 13, Text = "RUN OVER · GATE 0" })
	text(band, "Title", { Position = UDim2.fromOffset(28, 36), Size = UDim2.fromOffset(440, 46), FontFace = HEAD, TextSize = 38, Text = "So close!" })
	local badge = text(band, "Badge", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(578, 50), Size = UDim2.fromOffset(196, 42), BackgroundColor3 = YELLOW, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Rotation = 5, Text = "best ×0 combo", ZIndex = 3 })
	corner(badge, 12)
	stroke(badge, 3)

	local progress = new("Frame", { Name = "Progress", Position = UDim2.fromOffset(28, 120), Size = UDim2.fromOffset(644, 76), BackgroundTransparency = 1 }, card)
	text(progress, "Gates", { Size = UDim2.fromOffset(300, 20), TextSize = 16, Text = "0 gates" })
	text(progress, "Best", { Position = UDim2.fromOffset(344, 0), Size = UDim2.fromOffset(300, 20), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right, Text = "your best 0" })
	local pbar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(0, 26), Size = UDim2.fromOffset(644, 22), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, progress)
	corner(pbar, 11)
	stroke(pbar, 3)
	local pfill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, pbar)
	corner(pfill, 11)
	new("UISizeConstraint", { MinSize = Vector2.new(22, 0) }, pfill)
	text(progress, "Note", { Position = UDim2.fromOffset(0, 54), Size = UDim2.fromOffset(644, 20), TextSize = 16, TextColor3 = C("C2362C"), Text = "0 gates from your best" })

	local tiles = { { "Coins", "COINS", C("FFF1B8") }, { "XP", "XP", C("DCD3FF") }, { "Today", "TODAY AT FULL PAY", C("D7F0FB") } }
	for i, t in tiles do
		local tile = new("Frame", { Name = t[1], Position = UDim2.fromOffset(28 + (i - 1) * 220, 214), Size = UDim2.fromOffset(204, 96), BackgroundColor3 = t[3], BorderSizePixel = 0 }, card)
		corner(tile, 14)
		stroke(tile, 3)
		text(tile, "Label", { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(180, 16), TextSize = 12, TextColor3 = MUTED, Text = t[2] })
		text(tile, "Value", { Position = UDim2.fromOffset(14, 28), Size = UDim2.fromOffset(180, 36), FontFace = HEAD, TextSize = 28, Text = "+0" })
		text(tile, "Sub", { Position = UDim2.fromOffset(14, 68), Size = UDim2.fromOffset(180, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, Text = "" })
	end
	local today = card.Today
	today.Value.TextSize = 20
	today.Value.Text = "0 / 3,000"
	local tbar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(14, 66), Size = UDim2.fromOffset(176, 14), BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true }, today)
	corner(tbar, 7)
	stroke(tbar, 2.5)
	local tfill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = PINK, BorderSizePixel = 0 }, tbar)
	corner(tfill, 7)
	new("UISizeConstraint", { MinSize = Vector2.new(14, 0) }, tfill)
	today.Sub.Visible = false

	-- this week's board: the top run and yours
	local board = new("Frame", { Name = "Board", Position = UDim2.fromOffset(28, 328), Size = UDim2.fromOffset(644, 116), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, card)
	corner(board, 14)
	stroke(board, 3)
	text(board, "Label", { Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(400, 16), TextSize = 12, TextColor3 = MUTED, Text = "THIS WEEK · MOST GATES" })
	for r = 1, 2 do
		local row = new("Frame", { Name = "Row" .. r, Position = UDim2.fromOffset(10, 32 + (r - 1) * 38), Size = UDim2.fromOffset(624, 34), BackgroundColor3 = C("FFF1B8"), BackgroundTransparency = if r == 2 then 0 else 1, BorderSizePixel = 0 }, board)
		corner(row, 8)
		text(row, "Place", { Position = UDim2.fromOffset(8, 0), Size = UDim2.fromOffset(44, 34), FontFace = HEAD, TextSize = 16, Text = tostring(r) })
		text(row, "Player", { Position = UDim2.fromOffset(52, 0), Size = UDim2.fromOffset(420, 34), TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Text = if r == 2 then "You" else "–" })
		text(row, "Score", { Position = UDim2.fromOffset(470, 0), Size = UDim2.fromOffset(144, 34), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right, Text = "0 gates" })
	end

	button(card, "Again", 28 + 210, 500, 420, 66, 16, MINT, "RUN AGAIN", 26)
	button(card, "Back", 28 + 420 + 16 + 102, 500, 204, 66, 16, WHITE, "Back to street", 17, BODY)
	-- (the card's shadow sits behind it; ClipsDescendants on the card trims the band's corners)
	return root
end

-- [[ Races: finding one, the standings mid-race, the result ]]
-- From boards "131d–f · Ranked Encore" and "133b". Adds Encore.Race (run Build.Encore first):
--   Race.Search: Dim, Card (+ shadow): Band (Kicker, Title, Clock, Time), Slot1–4 (+ shadows;
--     Dot.Letter, Player, Tier), Bar.Fill, Count, Note, Worth (Place1–4, Rules), Hide + Cancel
--   Race.Found: see Build.RaceFound (boards "137a–c"; just that card: B.RaceFound(<Frames>.Encore.Race))
--   (mid-race, the standings, your place and who's out live in Run.Top: Build.Top)
--   Race.Result: Dim, Card (+ shadow): Band (Kicker, Title, Badge), Row1–4 (Place, Dot, Player,
--     Emblem, Tier, Gates, Delta), RankCard (+ shadow; Modules/UI/RankResult), Coins / XP / Combo
--     (Label, Value), Again + Back (+ shadows, Label)
Build.RUNNER_COLOURS = { PINK, BLUE, MINT, YELLOW }

local function cardBand(card: Frame, w: number, h: number, colour: Color3)
	local band = new("Frame", { Name = "Band", Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, card)
	corner(band, 24)
	new("Frame", { Name = "Square", Position = UDim2.fromOffset(0, h - 30), Size = UDim2.fromOffset(w, 30), BackgroundColor3 = colour, BorderSizePixel = 0 }, band)
	new("Frame", { Name = "Line", Position = UDim2.fromOffset(0, h - 4), Size = UDim2.fromOffset(w, 4), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, band)
	text(band, "Kicker", { Position = UDim2.fromOffset(28, 20), Size = UDim2.fromOffset(500, 16), TextSize = 13, Text = "" })
	text(band, "Title", { Position = UDim2.fromOffset(28, 38), Size = UDim2.fromOffset(500, 48), FontFace = HEAD, TextSize = 40, Text = "" })
	local badge = text(band, "Badge", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(w - 130, h / 2 - 2), Size = UDim2.fromOffset(210, 46), BackgroundColor3 = YELLOW, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, Rotation = 5, Text = "", ZIndex = 3 })
	corner(badge, 12)
	stroke(badge, 4)
	return band
end

local function dot(parent: Instance, x: number, y: number, size: number, colour: Color3): Frame
	local d = new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(d, size)
	stroke(d, if size > 40 then 3 else 2.5)
	return d
end

-- a Dela Gothic One heading label (Modules/UI/DelaText draws its letters)
local function dela(parent: Instance, name: string, props: { [string]: any }): TextLabel
	props.FontFace = HEAD
	local label = text(parent, name, props)
	label:SetAttribute("Dela", true)
	return label
end

-- [[ The run's top bar (boards "138a · solo" and "138b · race") ]]
-- Run.Top: a 1280 × 720 group that Interface's AutoScale pins to the top of the real screen (and
-- drops under Roblox's topbar when the bar would run into its buttons, as on narrow phones):
--   Close (the red leave ✕, top right)
--   Bar (centred, 18 from the top, sized to what's in it): Shadow + Capsule (cream, ink outline):
--     Gates (solo: Stack: Count (Value, Label), Hearts.Draw.Heart1–3 (Left, Right, Point))
--     Place (race: Stack: Label, Row (Value, SP))
--     Div1, Now (light yellow: Ring (Tick1–12, Hub.Time), Info (Label, Hint)), Div2,
--     Combo (Stack (Pop; Label, Value), Coins (Icon, Amount))
--   Strip (ink, hangs under the Bar, tucked 4 px behind it): Fill + Square, Row:
--     Solo (Best, Bar.Fill, ToGo)   Race (Runner1–4: Strike, Content (Place, Dot, Player, Score, Hearts))
--   Out ("X is out at gate 19", under the strip, races)
-- Builds over the old v2 top pieces (Run.Score / Now / Coins / Combo / Close, Race.Standings /
-- IfNow / Out and their shadows), which it removes.
local TOP_Y = 18 -- the bar's outline starts this far from the top of the screen
local BAR_H = 74 -- the capsule inside its outline
local STRIP_H = 38
local SOFT = C("5A5470")
local NOW_BG = C("FFF6DA")
local STRIP_TRACK = C("3A3550")

local function list(parent: Instance, dir: Enum.FillDirection, gap: number, align: Enum.VerticalAlignment?): UIListLayout
	return new("UIListLayout", {
		FillDirection = dir,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = align or Enum.VerticalAlignment.Center,
	}, parent)
end

local function pad(parent: Instance, l: number, r: number, t: number?, b: number?)
	new("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingRight = UDim.new(0, r), PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0) }, parent)
end

-- a frame sized to what's in it (X, or both)
local function auto(parent: Instance, name: string, props: { [string]: any }?): Frame
	local base = { Name = name, Size = UDim2.fromOffset(0, 0), AutomaticSize = Enum.AutomaticSize.XY, BackgroundTransparency = 1, BorderSizePixel = 0 }
	for k, v in props or {} do
		base[k] = v
	end
	return new("Frame", base, parent)
end

-- a label sized to its text
local function word(parent: Instance, name: string, size: number, colour: Color3, txt: string, order: number, h: boolean?): TextLabel
	local props = { Size = UDim2.fromOffset(0, size + 4), AutomaticSize = Enum.AutomaticSize.X, TextSize = size, TextColor3 = colour, Text = txt, LayoutOrder = order }
	return if h then dela(parent, name, props) else text(parent, name, props)
end

-- a section of the capsule (full height, side padding 18)
local function section(capsule: Instance, name: string, order: number, colour: Color3?): Frame
	local s = auto(capsule, name, { Size = UDim2.fromOffset(0, BAR_H), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order, BackgroundColor3 = colour or CREAM, BackgroundTransparency = if colour then 0 else 1 })
	pad(s, 18, 18)
	list(s, Enum.FillDirection.Horizontal, 10)
	return s
end

function Build.Top(run: Instance)
	local race = run.Parent and run.Parent:FindFirstChild("Race")
	for _, n in { "Top", "Score", "ScoreShadow", "Now", "NowShadow", "Coins", "Combo", "Close" } do
		local o = run:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	for _, n in { "Standings", "StandingsShadow", "IfNow", "IfNowShadow", "Out" } do
		local o = race and race:FindFirstChild(n)
		if o then
			o:Destroy()
		end
	end
	local top = new("Frame", { Name = "Top", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, run)

	-- the leave ✕ (top right; the top left stays clear for Roblox's buttons)
	local close = new("TextButton", { Name = "Close", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(1224, 56), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = RED, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, top)
	corner(close, 14)
	stroke(close, 4)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = CLOSE_ICON }, close)

	-- the bar: shadow + capsule. (The shadow is sized by scale, so it doesn't size the Bar, but its
	-- 6 px drop does: the Bar sits 3 px right of centre so the capsule is centred.)
	local bar = auto(top, "Bar", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(643, TOP_Y + 4), Size = UDim2.fromOffset(0, BAR_H), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 3 })
	local shadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(6, 6), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 1 }, bar)
	corner(shadow, 20)
	stroke(shadow, 4)
	local capsule = auto(bar, "Capsule", { Size = UDim2.fromOffset(0, BAR_H), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BackgroundTransparency = 0, ZIndex = 2 })
	corner(capsule, 20)
	stroke(capsule, 4)
	list(capsule, Enum.FillDirection.Horizontal, 0)

	-- left, solo: the gates (Dela) + GATES, the hearts under them
	local gates = section(capsule, "Gates", 1)
	local gstack = auto(gates, "Stack")
	list(gstack, Enum.FillDirection.Vertical, 2)
	local count = auto(gstack, "Count", { LayoutOrder = 1 })
	list(count, Enum.FillDirection.Horizontal, 6, Enum.VerticalAlignment.Bottom)
	word(count, "Value", 32, INK, "0", 1, true)
	local glabel = word(count, "Label", 13, SOFT, "GATES", 2)
	glabel.TextYAlignment = Enum.TextYAlignment.Bottom
	glabel.Size = UDim2.fromOffset(0, 30)
	-- (the hearts are built at 30 × 28 and drawn at 0.62 in Draw; Hearts is the drawn size, for the list)
	local hearts = new("Frame", { Name = "Hearts", Size = UDim2.fromOffset(66, 18), BackgroundTransparency = 1, LayoutOrder = 2 }, gstack)
	local draw = new("Frame", { Name = "Draw", Size = UDim2.fromOffset(104, 28), BackgroundTransparency = 1 }, hearts)
	new("UIScale", { Scale = 0.62 }, draw)
	for i = 1, DuelConstants.ENCORE.HEARTS do
		heart(draw, "Heart" .. i, (i - 1) * 36)
	end

	-- left, race: PLACE, the place (Dela) and the SP it's worth right now
	local place = section(capsule, "Place", 1)
	place.Visible = false
	local pstack = auto(place, "Stack")
	list(pstack, Enum.FillDirection.Vertical, 0)
	word(pstack, "Label", 11, SOFT, "PLACE", 1)
	local prow = auto(pstack, "Row", { LayoutOrder = 2 })
	list(prow, Enum.FillDirection.Horizontal, 6, Enum.VerticalAlignment.Bottom)
	word(prow, "Value", 30, INK, "–", 1, true)
	local sp = word(prow, "SP", 13, C("1F6B38"), "", 2)
	sp.TextYAlignment = Enum.TextYAlignment.Bottom
	sp.Size = UDim2.fromOffset(0, 28)

	for i, order in { 2, 4 } do
		new("Frame", { Name = "Div" .. i, Size = UDim2.fromOffset(4, BAR_H), BackgroundColor3 = INK, BorderSizePixel = 0, LayoutOrder = order }, capsule)
	end

	-- middle: the clip ring (12 ticks: the clip, then the time to the gate), what's playing, what to do
	local now = section(capsule, "Now", 3, NOW_BG)
	local ring = new("Frame", { Name = "Ring", Size = UDim2.fromOffset(54, 54), BackgroundColor3 = SAND, BorderSizePixel = 0, LayoutOrder = 1 }, now)
	corner(ring, 27)
	stroke(ring, 3)
	for i = 1, 12 do
		local a = math.rad((i - 1) * 30)
		local tick = new("Frame", { Name = "Tick" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(27 + math.sin(a) * 19.5, 27 - math.cos(a) * 19.5), Size = UDim2.fromOffset(5, 10), Rotation = (i - 1) * 30, BackgroundColor3 = PINK, BorderSizePixel = 0 }, ring)
		corner(tick, 3)
	end
	local hub = new("Frame", { Name = "Hub", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(27, 27), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, ring)
	corner(hub, 13)
	stroke(hub, 2.5)
	text(hub, "Time", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, Text = "" })
	local info = auto(now, "Info", { LayoutOrder = 2 })
	-- (as wide as "Pick a lane", so the bar doesn't change width between Listen… and Pick a lane)
	new("UISizeConstraint", { MinSize = Vector2.new(118, 0) }, info)
	list(info, Enum.FillDirection.Vertical, 0)
	word(info, "Label", 12, SOFT, "2 s CLIP · SPEED 1", 1)
	word(info, "Hint", 22, INK, "Listen…", 2, true)

	-- right: the combo (Dela) and this run's coins
	local combo = section(capsule, "Combo", 5)
	local cstack = auto(combo, "Stack", { LayoutOrder = 1 })
	new("UIScale", { Name = "Pop" }, cstack)
	local clist = list(cstack, Enum.FillDirection.Vertical, 0)
	clist.HorizontalAlignment = Enum.HorizontalAlignment.Center
	word(cstack, "Label", 11, SOFT, "COMBO", 1)
	word(cstack, "Value", 26, INK, "×0", 2, true)
	local coins = auto(combo, "Coins", { Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = YELLOW, BackgroundTransparency = 0, LayoutOrder = 2 })
	corner(coins, 13)
	stroke(coins, 3)
	pad(coins, 4, 10)
	list(coins, Enum.FillDirection.Horizontal, 6)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, coins)
	word(coins, "Amount", 14, INK, "+0", 2)

	-- the ink strip under the bar (rounded bottom corners only: its top is behind the capsule)
	local strip = auto(top, "Strip", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, TOP_Y + 4 + BAR_H), Size = UDim2.fromOffset(0, STRIP_H), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 1 })
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BorderSizePixel = 0 }, strip)
	corner(fill, 14)
	new("Frame", { Name = "Square", Size = UDim2.new(1, 0, 0, 16), BackgroundColor3 = INK, BorderSizePixel = 0 }, strip)
	local row = auto(strip, "Row", { Size = UDim2.fromOffset(0, STRIP_H), AutomaticSize = Enum.AutomaticSize.X })
	pad(row, 16, 16, 6, 2)
	list(row, Enum.FillDirection.Horizontal, 0)

	-- solo: BEST 12 · the bar to your best · 4 to go
	local solo = auto(row, "Solo", { Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1 })
	list(solo, Enum.FillDirection.Horizontal, 10)
	word(solo, "Best", 12, CREAM, "BEST 0", 1)
	local track = new("Frame", { Name = "Bar", Size = UDim2.fromOffset(160, 10), BackgroundColor3 = STRIP_TRACK, BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = 2 }, solo)
	corner(track, 5)
	local tfill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = LILAC, BorderSizePixel = 0 }, track)
	corner(tfill, 5)
	word(solo, "ToGo", 12, LILAC, "set your best", 3)

	-- race: a chip per runner (place, race colour, name, gates, hearts left); yours yellow,
	-- one who's out greyed with a line through
	local runners = auto(row, "Race", { Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2, Visible = false })
	list(runners, Enum.FillDirection.Horizontal, 4)
	for i = 1, 4 do
		local chip = auto(runners, "Runner" .. i, { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = YELLOW, LayoutOrder = i })
		corner(chip, 9)
		new("Frame", { Name = "Strike", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = CREAM, BackgroundTransparency = 0.3, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, chip)
		local content = auto(chip, "Content", { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X })
		pad(content, 8, 8)
		list(content, Enum.FillDirection.Horizontal, 6)
		word(content, "Place", 12, CREAM, tostring(i), 1, true)
		local d = new("Frame", { Name = "Dot", Size = UDim2.fromOffset(12, 12), BackgroundColor3 = Build.RUNNER_COLOURS[i], BorderSizePixel = 0, LayoutOrder = 2 }, content)
		corner(d, 6)
		stroke(d, 2, CREAM)
		word(content, "Player", 13, CREAM, "…", 3)
		local score = word(content, "Score", 13, CREAM, "0", 4)
		score.TextTransparency = 0.2
		word(content, "Hearts", 13, RED, "♥♥♥", 5)
	end

	-- who's just gone out (races)
	local out = text(top, "Out", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 152), Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = INK, BackgroundTransparency = 0, TextColor3 = CREAM, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Text = "", Visible = false })
	corner(out, 10)
	pad(out, 16, 16)

	DelaText.RenderAll(top)
	return top
end

-- a ring of `size` whose pink arc runs clockwise from the top: Left / Right halves (each clips a
-- whole ring's UIStroke, its UIGradient turned to show the part of the arc in that half; the
-- controller turns them), a sand Track under them and the Number (Dela) in the middle
local function arcRing(parent: Instance, name: string, x: number, y: number, size: number, thick: number): Frame
	local ring = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 }, parent)
	local inset = thick / 2 + 1
	local track = new("Frame", { Name = "Track", Position = UDim2.fromOffset(inset, inset), Size = UDim2.fromOffset(size - inset * 2, size - inset * 2), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, ring)
	corner(track, size)
	new("UIStroke", { Color = SAND, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, track)
	for i, side in { "Left", "Right" } do
		local half = new("Frame", { Name = side, Position = UDim2.fromOffset(if i == 1 then 0 else size / 2, 0), Size = UDim2.fromOffset(size / 2, size), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 2 }, ring)
		local arc = new("Frame", { Name = "Arc", Position = UDim2.fromOffset((if i == 1 then 0 else -size / 2) + inset, inset), Size = UDim2.fromOffset(size - inset * 2, size - inset * 2), BackgroundTransparency = 1, ZIndex = 2 }, half)
		corner(arc, size)
		local s = new("UIStroke", { Color = PINK, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, arc)
		-- the gradient's far side shows: both halves start full (see Encore:_ring)
		new("UIGradient", { Rotation = if i == 1 then 180 else 0, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.499, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0) }) }, s)
	end
	dela(ring, "Number", { Size = UDim2.fromScale(1, 1), TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Text = "5", ZIndex = 3 })
	return ring
end

-- Race.Found, the "Race found" card (boards "137a–c"; replaces any old one). The card fits what's
-- on it (AutomaticSize Y, centred; the controller sets its width for 2 / 3 / 4 runners):
--   Found: Dim, Holder (CardShadow, Card): Card has
--     Band: Kicker ("RANKED ENCORE · N RUNNERS"), Title (Dela), TimerShadow + Timer (Ring (Track,
--       Left / Right (Arc: UIStroke.UIGradient), Number), Label, Secs)
--     Body: Runners (Row: Template = a runner tile (Shadow, Box: YouTab.Label, Dot.Letter, Player,
--       Rank (Icon, Label), SP); VS (+ VSShadow) between two tiles), Worth (Label, Places:
--       Template = a place card (Label, Value))
--     Footer (Square, Label)
-- The controller clones the two templates per runner (Runner1–4, Place1–4).
local FOUND_TILE_H = 194
function Build.RaceFound(race: Instance)
	local old = race:FindFirstChild("Found")
	if old then
		old:Destroy()
	end
	local found = new("Frame", { Name = "Found", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, race)
	local fdim = new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E0B1A"), BackgroundTransparency = 0.35, BorderSizePixel = 0 }, found)
	fdim.Active = true

	-- the card and its hard shadow, sized by the card's contents
	local holder = new("Frame", { Name = "Holder", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(880, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, found)
	local cs = new("Frame", { Name = "CardShadow", Position = UDim2.fromOffset(8, 8), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BorderSizePixel = 0 }, holder)
	corner(cs, 24)
	local card = new("Frame", { Name = "Card", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = CREAM, BorderSizePixel = 0 }, holder)
	corner(card, 24)
	stroke(card, 4)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }, card)

	-- the band: kicker + title left, the countdown pill right
	local band = new("Frame", { Name = "Band", Size = UDim2.new(1, 0, 0, 104), BackgroundColor3 = LILAC, BorderSizePixel = 0, LayoutOrder = 1 }, card)
	corner(band, 24)
	new("Frame", { Name = "Square", Position = UDim2.new(0, 0, 1, -30), Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = LILAC, BorderSizePixel = 0 }, band)
	new("Frame", { Name = "Line", Position = UDim2.new(0, 0, 1, -4), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, band)
	text(band, "Kicker", { Position = UDim2.fromOffset(28, 20), Size = UDim2.fromOffset(460, 16), TextSize = 13, Text = "RANKED ENCORE · 4 RUNNERS" })
	dela(band, "Title", { Position = UDim2.fromOffset(28, 38), Size = UDim2.fromOffset(460, 46), TextSize = 38, Text = "Race found" })
	local ts = new("Frame", { Name = "TimerShadow", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0, 54), Size = UDim2.fromOffset(176, 64), BackgroundColor3 = INK, BorderSizePixel = 0 }, band)
	corner(ts, 32)
	local timer = new("Frame", { Name = "Timer", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -25, 0, 49), Size = UDim2.fromOffset(176, 64), BackgroundColor3 = CREAM, BorderSizePixel = 0, ZIndex = 2 }, band)
	corner(timer, 32)
	stroke(timer, 4)
	arcRing(timer, "Ring", 8, 6, 52, 6)
	text(timer, "Label", { Position = UDim2.fromOffset(72, 12), Size = UDim2.fromOffset(96, 14), TextSize = 12, TextColor3 = MUTED, Text = "STARTS IN", ZIndex = 2 })
	dela(timer, "Secs", { Position = UDim2.fromOffset(72, 26), Size = UDim2.fromOffset(96, 28), TextSize = 22, Text = "5 s", ZIndex = 2 })

	-- the body: runners, then what each place is worth to you
	local body = new("Frame", { Name = "Body", Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2 }, card)
	new("UIPadding", { PaddingLeft = UDim.new(0, 26), PaddingRight = UDim.new(0, 30), PaddingTop = UDim.new(0, 30), PaddingBottom = UDim.new(0, 24) }, body)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 20) }, body)

	local runners = new("Frame", { Name = "Runners", Size = UDim2.new(1, 0, 0, FOUND_TILE_H + 5), BackgroundTransparency = 1, LayoutOrder = 1 }, body)
	local row = new("Frame", { Name = "Row", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, runners)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 14) }, row)
	-- the runner tile (the controller sizes clones to share the row)
	local tile = new("Frame", { Name = "Template", Size = UDim2.new(0.25, -11, 1, 0), BackgroundTransparency = 1, Visible = false }, row)
	local tshadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -5, 1, -5), BackgroundColor3 = INK, BorderSizePixel = 0 }, tile)
	corner(tshadow, 16)
	local tbox = new("Frame", { Name = "Box", Size = UDim2.new(1, -5, 1, -5), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, tile)
	corner(tbox, 16)
	stroke(tbox, 4)
	local you = new("Frame", { Name = "YouTab", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(58, 24), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 3, Visible = false }, tbox)
	corner(you, 12)
	text(you, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 12, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "YOU", ZIndex = 3 })
	local d = new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 20), Size = UDim2.fromOffset(68, 68), BackgroundColor3 = PINK, BorderSizePixel = 0 }, tbox)
	corner(d, 34)
	stroke(d, 3)
	dela(d, "Letter", { Size = UDim2.fromScale(1, 1), TextSize = 28, TextXAlignment = Enum.TextXAlignment.Center, Text = "Y" })
	text(tbox, "Player", { Position = UDim2.fromOffset(10, 98), Size = UDim2.new(1, -20, 0, 24), TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "You" })
	local rank = new("Frame", { Name = "Rank", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 128), Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BorderSizePixel = 0 }, tbox)
	corner(rank, 14)
	stroke(rank, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 12) }, rank)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, rank)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "", LayoutOrder = 1 }, rank)
	text(rank, "Label", { Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 13, TextWrapped = false, Text = "TRAINEE III", LayoutOrder = 2 })
	text(tbox, "SP", { Position = UDim2.fromOffset(10, 162), Size = UDim2.new(1, -20, 0, 18), FontFace = BODY_BOLD, TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Text = "0 SP" })
	-- VS between two tiles (tilted red badge)
	local vss = new("Frame", { Name = "VSShadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 1, 0.5, 2), Size = UDim2.fromOffset(60, 60), Rotation = -8, BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 4, Visible = false }, runners)
	corner(vss, 30)
	local vs = new("Frame", { Name = "VS", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -3, 0.5, -3), Size = UDim2.fromOffset(60, 60), Rotation = -8, BackgroundColor3 = RED, BorderSizePixel = 0, ZIndex = 5, Visible = false }, runners)
	corner(vs, 30)
	stroke(vs, 4)
	dela(vs, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 20, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "VS", ZIndex = 5 })

	local worth = new("Frame", { Name = "Worth", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2 }, body)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, worth)
	text(worth, "Label", { Size = UDim2.new(1, 0, 0, 16), TextSize = 12, TextColor3 = MUTED, Text = "YOUR SP FOR EACH PLACE", LayoutOrder = 1 })
	local places = new("Frame", { Name = "Places", Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, LayoutOrder = 2 }, worth)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12) }, places)
	-- the place card (the controller sizes clones to share the row)
	local place = new("Frame", { Name = "Template", Size = UDim2.new(0.25, -9, 0, 54), BackgroundColor3 = C("E6F8EA"), BorderSizePixel = 0, Visible = false }, places)
	corner(place, 14)
	stroke(place, 3)
	dela(place, "Label", { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0.5, -16, 1, 0), TextSize = 17, TextColor3 = INK, Text = "1ST" })
	dela(place, "Value", { Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.new(0.5, -16, 1, 0), TextSize = 24, TextColor3 = C("2E8A4A"), TextXAlignment = Enum.TextXAlignment.Right, Text = "+24" })

	-- the rules on an ink strip across the bottom
	local footer = new("Frame", { Name = "Footer", Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = INK, BorderSizePixel = 0, LayoutOrder = 3 }, card)
	corner(footer, 24)
	new("Frame", { Name = "Square", Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = INK, BorderSizePixel = 0 }, footer)
	local bullet = `<font color="#{LILAC:ToHex()}">  •  </font>`
	text(footer, "Label", { Position = UDim2.fromOffset(0, -2), Size = UDim2.fromScale(1, 1), FontFace = BODY_BOLD, TextSize = 15, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, RichText = true, Text = `Same 4 songs at every gate{bullet}Rivals' lanes hidden till the gate{bullet}Leaving counts as last`, ZIndex = 2 })

	DelaText.RenderAll(found)
	return found
end

function Build.Race(frames: Instance)
	local root = frames:FindFirstChild("Encore")
	assert(root, "run Build.Encore first")
	local old = root:FindFirstChild("Race")
	if old then
		old:Destroy()
	end
	local race = new("Frame", { Name = "Race", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, root)

	-- race found (boards "137a–c"): Build.RaceFound
	Build.RaceFound(race)

	-- finding a race (board "133b"): its own screen over the dimmed street; HIDE keeps looking with
	-- the pill up top (HUDController/Search)
	local search = new("Frame", { Name = "Search", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, race)
	local sdim = new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E0B1A"), BackgroundTransparency = 0.38, BorderSizePixel = 0 }, search)
	sdim.Active = true
	local sc = boxed(search, "Card", 290, 92, 700, 560, 24, 8, CREAM)
	sc.ClipsDescendants = true
	local sb2 = cardBand(sc, 700, 96, LILAC)
	sb2.Badge:Destroy()
	sb2.Kicker.Size = UDim2.fromOffset(520, 16)
	text(sb2, "Clock", { Position = UDim2.fromOffset(500, 22), Size = UDim2.fromOffset(172, 14), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Text = "SEARCHING" })
	text(sb2, "Time", { Position = UDim2.fromOffset(500, 36), Size = UDim2.fromOffset(172, 40), FontFace = HEAD, TextSize = 32, TextXAlignment = Enum.TextXAlignment.Right, Text = "0:00" })
	for i = 1, 4 do
		local x = 28 + (i - 1) * 166
		local slot = boxed(sc, "Slot" .. i, x, 120, 150, 150, 16, 5, WHITE)
		local d = dot(slot, 75, 50, 64, Build.RUNNER_COLOURS[i])
		text(d, "Letter", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, Text = "?" })
		text(slot, "Player", { Position = UDim2.fromOffset(6, 88), Size = UDim2.fromOffset(138, 22), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "searching…" })
		text(slot, "Tier", { Position = UDim2.fromOffset(6, 112), Size = UDim2.fromOffset(138, 16), TextSize = 11, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Text = "" })
	end
	local fbar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(28, 296), Size = UDim2.fromOffset(530, 14), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, sc)
	corner(fbar, 7)
	stroke(fbar, 3)
	local ffill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.25, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, fbar)
	corner(ffill, 7)
	text(sc, "Count", { Position = UDim2.fromOffset(568, 288), Size = UDim2.fromOffset(104, 30), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = "1 of 4 found" })
	text(sc, "Note", { Position = UDim2.fromOffset(28, 316), Size = UDim2.fromOffset(644, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = "" })
	local chips = new("Frame", { Name = "Worth", Position = UDim2.fromOffset(28, 352), Size = UDim2.fromOffset(644, 34), BackgroundTransparency = 1 }, sc)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	for i = 1, 4 do
		local chip = text(chips, "Place" .. i, { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = if i <= 2 then C("E3F7E8") else C("FFE3E0"), BackgroundTransparency = 0, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = i, Text = "" })
		corner(chip, 15)
		stroke(chip, 3)
		new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, chip)
	end
	text(chips, "Rules", { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, LayoutOrder = 5, Text = "· same songs for everyone · leaving counts as last" })
	button(sc, "Hide", 28 + 230, 498, 460, 62, 16, YELLOW, "HIDE · KEEP PLAYING", 20)
	button(sc, "Cancel", 28 + 460 + 16 + 92, 498, 184, 62, 16, RED, "CANCEL", 18)

	-- the result
	local result = new("Frame", { Name = "Result", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, race)
	local rdim = new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E0B1A"), BackgroundTransparency = 0.35, BorderSizePixel = 0 }, result)
	rdim.Active = true
	local rc = boxed(result, "Card", 244, 44, 792, 632, 24, 8, CREAM)
	rc.ClipsDescendants = true
	cardBand(rc, 792, 100, MINT)
	for i = 1, 4 do
		local row = new("Frame", { Name = "Row" .. i, Position = UDim2.fromOffset(28, 120 + (i - 1) * 54), Size = UDim2.fromOffset(736, 46), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, rc)
		corner(row, 12)
		stroke(row, 3)
		text(row, "Place", { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(56, 46), FontFace = HEAD, TextSize = 20, Text = "" })
		dot(row, 86, 23, 26, Build.RUNNER_COLOURS[i])
		text(row, "Player", { Position = UDim2.fromOffset(112, 0), Size = UDim2.fromOffset(300, 46), TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
		text(row, "Tier", { Position = UDim2.fromOffset(420, 0), Size = UDim2.fromOffset(120, 46), FontFace = HEAD, TextSize = 11, Text = "" })
		text(row, "Gates", { Position = UDim2.fromOffset(548, 0), Size = UDim2.fromOffset(100, 46), TextSize = 15, Text = "" })
		text(row, "Delta", { Position = UDim2.fromOffset(650, 0), Size = UDim2.fromOffset(70, 46), FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	end
	Build.RaceRank(rc)
	button(rc, "Again", 28 + 235, 566, 470, 62, 16, YELLOW, "RACE AGAIN", 26)
	button(rc, "Back", 28 + 470 + 16 + 125, 566, 250, 62, 16, WHITE, "Back to Play", 17, BODY)
	return race
end

-- The ranked part of the race result (boards 135c / 135d): an Emblem on each row before its Tier,
-- the RankCard (Modules/UI/RankResult: old → new emblem, PROMOTED / DOWN A DIVISION / HOLDING, the
-- SP chip, the Encore rank bar, the breakdown) and the Coins / XP / Combo strip under it. On a
-- card built before it (replaces the old Rank box and tiles):
--   B.RaceRank(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Encore.Race.Result.Card)
function Build.RaceRank(rc: Instance)
	for _, n in { "Rank", "Coins", "XP", "Combo" } do
		local old = rc:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	for i = 1, 4 do
		local row = rc:FindFirstChild("Row" .. i)
		if row then
			local old = row:FindFirstChild("Emblem")
			if old then
				old:Destroy()
			end
			new("ImageLabel", { Name = "Emblem", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(420, 23), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "" }, row)
			row.Tier.Position = UDim2.fromOffset(452, 0)
			row.Tier.Size = UDim2.fromOffset(94, 46)
		end
	end
	RankResult.Build(rc, "RankCard", Vector2.new(28, 344), Vector2.new(736, 124))
	for i, t in { { "Coins", "COINS", C("FFF1B8") }, { "XP", "XP", C("DCD3FF") }, { "Combo", "BEST COMBO", C("FFE0EC") } } do
		local tile = new("Frame", { Name = t[1], Position = UDim2.fromOffset(28 + (i - 1) * 248, 482), Size = UDim2.fromOffset(236, 44), BackgroundColor3 = t[3], BorderSizePixel = 0 }, rc)
		corner(tile, 12)
		stroke(tile, 3)
		text(tile, "Label", { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(110, 44), TextSize = 12, TextColor3 = MUTED, Text = t[2] })
		text(tile, "Value", { Position = UDim2.fromOffset(110, 0), Size = UDim2.fromOffset(112, 44), FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Right, Text = "+0" })
	end
end

-- [[ The track: a copy of the high street, the gate, the ghost's tag ]]

local STREET_FROM, STREET_TO = 1100, 1300 -- the run copies this stretch of the street (X)
local ROAD_Y = 2 -- the street's road top
Build.CHUNK_LENGTH = STREET_TO - STREET_FROM
Build.LANE_WIDTH = 5

local function anchorAll(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
			d:Destroy()
		end
	end
end

local function chunk(kit: Instance)
	local generated = workspace.Map.SeoulStreet.Generated
	local model = new("Model", { Name = "Chunk" }, nil)
	local shift = CFrame.new(-STREET_FROM, -ROAD_Y, 0)
	-- the shops either side
	for _, b in generated.Buildings:GetChildren() do
		if b:IsA("Model") and b.Name:match("^[NS]%d_") then
			local copy = b:Clone()
			copy:PivotTo(shift * b:GetPivot())
			copy.Parent = model
		end
	end
	-- lamps, benches, poles and cables along this stretch
	local furniture = new("Model", { Name = "Streetscape" }, model)
	for _, p in generated.Streetscape.Streetscape:GetDescendants() do
		if p:IsA("BasePart") and p.Position.X >= STREET_FROM and p.Position.X < STREET_TO then
			local copy = p:Clone()
			copy.CFrame = shift * p.CFrame
			copy.Parent = furniture
		end
	end
	-- pavements, kerbs and the paving bands (the long ones run the whole stretch)
	local ground = new("Model", { Name = "Ground" }, model)
	local road = nil
	for _, p in generated.Ground.Ground:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "Base" then
				road = p
			elseif (p.Name == "Pavement" or p.Name == "Tactile" or p.Name == "PaverBand" or p.Name == "Drain" or (p.Name == "Kerb" and p.Size.X > 100)) and p.Position.X > STREET_FROM and p.Position.X < STREET_TO then
				local copy = p:Clone()
				copy.CFrame = shift * p.CFrame
				copy.Parent = ground
			end
		end
	end
	-- a fresh road under it all, with the four lanes marked
	local base = if road then road:Clone() else new("Part", { Color = C("3A3742"), Material = Enum.Material.Asphalt }, nil)
	base.Name = "Road"
	base.Size = Vector3.new(Build.CHUNK_LENGTH, 1, 160)
	base.CFrame = CFrame.new(Build.CHUNK_LENGTH / 2, -0.5, 0)
	base.Parent = ground
	for _, z in { -Build.LANE_WIDTH, 0, Build.LANE_WIDTH } do
		for x = 3, Build.CHUNK_LENGTH - 3, 10 do
			new("Part", { Name = "LaneDash", Size = Vector3.new(4, 0.04, 0.35), CFrame = CFrame.new(x, 0.02, z), Color = CREAM, Material = Enum.Material.SmoothPlastic, Transparency = 0.35 }, ground)
		end
	end
	for _, z in { -9.4, 9.4 } do
		new("Part", { Name = "EdgeLine", Size = Vector3.new(Build.CHUNK_LENGTH, 0.04, 0.3), CFrame = CFrame.new(Build.CHUNK_LENGTH / 2, 0.02, z), Color = YELLOW, Material = Enum.Material.SmoothPlastic }, ground)
	end
	anchorAll(model)
	model.PrimaryPart = base
	model.Parent = kit
end

-- the gate (the new-gate mockup on the design canvas): the gantry modelled in Blender (assets/models/EncoreGate.blend,
-- exported to EncoreGate.fbx, uploaded as asset 94221437075740 and inserted, unlinked, as
-- ServerStorage.EncoreGateImport, stood upright at 1 unit = 1 stud: posts at x = +0.5, road at y = 0).
-- Its flat colours don't survive the import, so they're set here. The signs hang from the crossbar
-- above the lane openings, tipped SIGN_TILT down at the runner, so runners never cover them; each
-- face is a plain flat Part (the imported face meshes have the tilt baked in, which a SurfaceGui
-- can't sit on). Lane1–4 (the flashes) and Pad1–4 (on the road) as before. Root at the gate's
-- centre on the road; the run comes from -X.
local SIGN_TILT = math.rad(15)
local FACE = Vector3.new(4.3, 2.55, 0.06) -- the sign's face (inside its ink frame)
local FACE_PPS = 100 -- SurfaceGui pixels a stud: the face is 430 × 255

-- a sign's far face (board "139a"): only the lane's shape, big and cream with an ink outline, on
-- the lane's colour. Runner shows it while the gate is far and the near face (Panel) once it's close.
local function farFace(gui: Instance, i: number)
	local old = gui:FindFirstChild("Far")
	if old then
		old:Destroy()
	end
	local far = new("Frame", { Name = "Far", Size = UDim2.fromScale(1, 1), BackgroundColor3 = LANE_COLOURS[i], BorderSizePixel = 0, Visible = false }, gui)
	-- text stops at 100 px (and the shape glyphs are small in their box), so the Icon is scaled up
	local icon = new("Frame", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(100, 60), BackgroundTransparency = 1 }, far)
	new("UIScale", { Scale = 4.2 }, icon)
	local shape = text(icon, "Shape", { Size = UDim2.fromScale(1, 1), TextSize = 100, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = LANE_SHAPES[i] })
	new("UIStroke", { Color = INK, Thickness = 2.5, LineJoinMode = Enum.LineJoinMode.Miter }, shape)
	if not gui.Panel:FindFirstChildOfClass("UIScale") then
		new("UIScale", {}, gui.Panel) -- the near face pops in from a little smaller
	end
	return far
end

-- the far faces on a gate already built (Build.Gate adds them too)
function Build.GateFar(kit: Instance)
	for i = 1, 4 do
		farFace(kit.Gate["Sign" .. i].Card, i)
	end
end

local function signFace(parent: Instance, i: number, cf: CFrame)
	local colour = LANE_COLOURS[i]
	local sign = new("Part", { Name = "Sign" .. i, Size = FACE, CFrame = cf, Color = CREAM, Material = Enum.Material.SmoothPlastic }, parent)
	local gui = new("SurfaceGui", { Name = "Card", Face = Enum.NormalId.Front, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = FACE_PPS, LightInfluence = 0, Brightness = 1.3, MaxDistance = 400 }, sign)
	local face = new("Frame", { Name = "Panel", Size = UDim2.fromScale(1, 1), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, gui)
	-- the lane's band: its shape and number
	local band = new("Frame", { Name = "Band", Size = UDim2.new(1, 0, 0, 60), BackgroundColor3 = colour, BorderSizePixel = 0 }, face)
	new("Frame", { Name = "Line", Position = UDim2.new(0, 0, 1, -5), Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = INK, BorderSizePixel = 0 }, band)
	text(band, "Shape", { Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(52, 55), TextSize = 42, TextXAlignment = Enum.TextXAlignment.Center, Text = LANE_SHAPES[i] })
	text(band, "Number", { Position = UDim2.fromOffset(70, 0), Size = UDim2.fromOffset(60, 55), FontFace = HEAD, TextSize = 50, Text = tostring(i) })
	-- rivals who took this lane, once the gate has locked (rank colours)
	local picks = new("Frame", { Name = "Picks", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0, 28), Size = UDim2.fromOffset(120, 34), BackgroundTransparency = 1 }, band)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.Name }, picks)
	for d = 1, 3 do
		local dot = new("Frame", { Name = "Dot" .. d, Size = UDim2.fromOffset(30, 30), BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false }, picks)
		corner(dot, 15)
		stroke(dot, 4)
	end
	-- the song, big (up to two lines), the artist under it
	local title = text(face, "Title", { Position = UDim2.fromOffset(14, 64), Size = UDim2.new(1, -28, 0, 140), TextScaled = true, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "Song title" })
	new("UITextSizeConstraint", { MaxTextSize = 84, MinTextSize = 28 }, title)
	local artist = text(face, "Artist", { Position = UDim2.fromOffset(14, 206), Size = UDim2.new(1, -28, 0, 40), FontFace = BODY_BOLD, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C("4A4560"), Text = "ARTIST" })
	new("UITextSizeConstraint", { MaxTextSize = 32, MinTextSize = 16 }, artist)
	farFace(gui, i)
	return sign
end

function Build.Gate(kit: Instance)
	local import = game:GetService("ServerStorage"):FindFirstChild("EncoreGateImport")
	assert(import, "ServerStorage.EncoreGateImport (the Blender gantry) is missing")
	local w = Build.LANE_WIDTH
	local old = kit:FindFirstChild("Gate")
	if old then
		old:Destroy()
	end
	local model = new("Model", { Name = "Gate" }, nil)
	local root = new("Part", { Name = "Root", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(0, 0.5, 0), Transparency = 1 }, model)
	local shift = CFrame.new(-0.5, 0, 0) -- the import's posts stand at x = +0.5
	for _, name in { "Gantry", "GantryTrim", "SignFrame1", "SignFrame2", "SignFrame3", "SignFrame4" } do
		local part = import:FindFirstChild(name, true):Clone()
		part.CFrame = shift * part.CFrame
		part.Color = if name == "Gantry" then CREAM else INK
		part.Material = Enum.Material.SmoothPlastic
		part.TextureID = ""
		part.CastShadow = name == "Gantry"
		part.Parent = model
	end
	local normal = Vector3.new(-math.cos(SIGN_TILT), -math.sin(SIGN_TILT), 0) -- the faces look at the runner, tipped down
	for i = 1, 4 do
		local z = (i - 2.5) * w
		local colour = LANE_COLOURS[i]
		new("Part", { Name = "Lane" .. i, Size = Vector3.new(4.1, 6.2, 0.2), CFrame = CFrame.lookAt(Vector3.new(0, 3.1, z), Vector3.new(-1, 3.1, z)), Color = colour, Material = Enum.Material.Neon, Transparency = 0.78 }, model)
		new("Part", { Name = "Pad" .. i, Size = Vector3.new(4.4, 0.06, 8), CFrame = CFrame.lookAt(Vector3.new(-3, 0.03, z), Vector3.new(-4, 0.03, z)), Color = colour, Material = Enum.Material.SmoothPlastic, Transparency = 0.25 }, model)
		local frame = model["SignFrame" .. i]
		local at = frame.Position + normal * 0.18 -- just in front of its frame
		signFace(model, i, CFrame.lookAt(at, at + normal))
	end
	anchorAll(model)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow = p.Name == "Gantry"
		end
	end
	model.PrimaryPart = root
	model.Parent = kit
	return model
end

-- the painted lanes (board "139a"): on the road up to a gate, each lane tinted faintly in its
-- colour with its shape painted every PAINT_EVERY studs, so you can line up early. One model
-- (strips with a SurfaceGui each, no part per shape) that Runner keeps and moves to each new gate,
-- so nothing is spawned per gate. Its pivot is the gate's centre on the road; the strips end at
-- the gate's pads.
local PAINT_LENGTH, PAINT_EVERY, PAINT_PPS = 64, 12, 20

function Build.LanePaint(kit: Instance)
	local old = kit:FindFirstChild("LanePaint")
	if old then
		old:Destroy()
	end
	local model = new("Model", { Name = "LanePaint" }, nil)
	local root = new("Part", { Name = "Root", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(0, 0.5, 0), Transparency = 1 }, model)
	local from = -7 -- where the pads (x -7 to +1) start
	for i = 1, 4 do
		local z = (i - 2.5) * Build.LANE_WIDTH
		local strip = new("Part", { Name = "Lane" .. i, Size = Vector3.new(PAINT_LENGTH, 0.04, 4.4), CFrame = CFrame.new(from - PAINT_LENGTH / 2, 0.025, z), Color = LANE_COLOURS[i], Material = Enum.Material.SmoothPlastic, Transparency = 0.88 }, model)
		-- the shapes (the Top face's GUI is across the lane × along it; turned to point at the gate)
		local gui = new("SurfaceGui", { Name = "Paint", Face = Enum.NormalId.Top, SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, PixelsPerStud = PAINT_PPS, LightInfluence = 0.6, MaxDistance = 220 }, strip)
		for n = 1, math.floor((PAINT_LENGTH - 4) / PAINT_EVERY) do
			local mark = text(gui, "Mark" .. n, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(2.2 * PAINT_PPS, (n - 0.5) * PAINT_EVERY * PAINT_PPS), Size = UDim2.fromOffset(3.5 * PAINT_PPS, 3.5 * PAINT_PPS), Rotation = 180, TextScaled = true, TextColor3 = LANE_COLOURS[i], TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Center, Text = LANE_SHAPES[i] })
			new("UIStroke", { Color = CREAM, Thickness = 3, Transparency = 0.4 }, mark)
		end
	end
	anchorAll(model)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CastShadow = false
		end
	end
	model.PrimaryPart = root
	model.Parent = kit
	return model
end

-- the ghost's name tag: YOUR BEST · n, over its head; pixel-sized like RivalTag's card (it never
-- grows as you near it), and Runner fades it out as the ghost comes close
local function ghostTag(kit: Instance)
	local tag = new("BillboardGui", { Name = "GhostTag", Size = UDim2.fromOffset(150, 40), StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 140 }, kit)
	local l = text(tag, "Label", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = LILAC, BackgroundTransparency = 0, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "YOUR BEST · 0" })
	corner(l, 8)
	stroke(l, 2.5)
end

-- a rival in a race (the ghost-rivals mockup on the design canvas): a plain R15 body, see-through, no accessories,
-- clothes or face (Runner clones it a rival, tints it and runs it in their lane; it never
-- collides), and its tag: name + Encore rank on a card in the rank's colour (Rainbow for Legend),
-- and a chip with the lane they took at the last locked gate (Shape) or an eye-off (Hidden)
-- while the gate ahead is still open.
local function rivalGhost(kit: Instance)
	local rig = game:GetService("Players"):CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	rig.Name = "RivalGhost"
	for _, d in rig:GetDescendants() do
		if d:IsA("Accessory") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("Decal") or d:IsA("BaseScript") or d:IsA("BodyColors") then
			d:Destroy()
		end
	end
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") then
			d.Transparency = if d.Name == "HumanoidRootPart" then 1 else 0.5
			d.Color = CREAM
			d.Material = Enum.Material.SmoothPlastic
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = false
			d.Anchored = false
		end
	end
	rig.HumanoidRootPart.Anchored = true
	-- an ink outline so the see-through body still reads against the street
	new("Highlight", { Name = "Outline", FillTransparency = 1, OutlineColor = INK, OutlineTransparency = 0.35, DepthMode = Enum.HighlightDepthMode.Occluded }, rig)
	local h = rig:FindFirstChildOfClass("Humanoid")
	h.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	h.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	h.PlatformStand = true
	if not h:FindFirstChildOfClass("Animator") then
		new("Animator", {}, h)
	end
	rig.Parent = kit
end

local function rivalTag(kit: Instance)
	local tag = new("BillboardGui", { Name = "RivalTag", Size = UDim2.fromOffset(200, 50), StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 140, ResetOnSpawn = false }, kit)
	local card = new("Frame", { Name = "Card", Position = UDim2.fromOffset(2, 5), Size = UDim2.fromOffset(150, 40), BackgroundColor3 = PINK, BorderSizePixel = 0 }, tag)
	corner(card, 12)
	stroke(card, 3)
	new("UIGradient", { Name = "Rainbow", Enabled = false, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, PINK), ColorSequenceKeypoint.new(0.25, YELLOW), ColorSequenceKeypoint.new(0.5, MINT), ColorSequenceKeypoint.new(0.75, BLUE), ColorSequenceKeypoint.new(1, LILAC) }) }, card)
	local player = text(card, "Player", { Position = UDim2.fromOffset(10, 3), Size = UDim2.fromOffset(132, 20), TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Rival" })
	player:SetAttribute("FitTextSkip", true)
	text(card, "Rank", { Position = UDim2.fromOffset(10, 22), Size = UDim2.fromOffset(132, 14), FontFace = HEAD, TextSize = 11, TextColor3 = C("3A3550"), Text = "IDOL II" })
	local chip = new("Frame", { Name = "Chip", Position = UDim2.fromOffset(158, 5), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, tag)
	corner(chip, 20)
	stroke(chip, 3)
	local shape = text(chip, "Shape", { Size = UDim2.fromScale(1, 1), TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = MINT, Text = LANE_SHAPES[1], Visible = false })
	new("UIStroke", { Color = INK, Thickness = 2 }, shape)
	-- eye-off: lane hidden until the gate locks
	local hidden = new("Frame", { Name = "Hidden", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, chip)
	local eye = new("Frame", { Name = "Eye", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(24, 14), BackgroundTransparency = 1 }, hidden)
	corner(eye, 7)
	stroke(eye, 2.5)
	local pupil = new("Frame", { Name = "Pupil", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = INK, BorderSizePixel = 0 }, eye)
	corner(pupil, 4)
	new("Frame", { Name = "Slash", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(3, 30), Rotation = 45, BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, hidden)
end

function Build.Rivals(kit: Instance)
	for _, n in { "RivalGhost", "RivalTag" } do
		local old = kit:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	rivalGhost(kit)
	rivalTag(kit)
end

function Build.Track()
	local assets = ReplicatedStorage.Assets
	local old = assets:FindFirstChild("EncoreRun")
	local kit = new("Folder", { Name = "EncoreRun" }, nil)
	chunk(kit)
	-- (the gate needs the Blender import: without it, the gate already built is kept)
	if game:GetService("ServerStorage"):FindFirstChild("EncoreGateImport") then
		Build.Gate(kit)
	elseif old and old:FindFirstChild("Gate") then
		old.Gate.Parent = kit
	end
	Build.LanePaint(kit)
	ghostTag(kit)
	Build.Rivals(kit)
	if old then
		old:Destroy()
	end
	kit.Parent = assets
	return kit
end

return Build
