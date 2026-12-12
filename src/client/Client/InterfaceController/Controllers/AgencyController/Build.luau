--| Agency builder (Studio, Edit mode)
-- Builds the agency's screens as real instances, from board 128r (the home) and the v5 boards 130c–130m (the
-- sheets, the pop-ups), plus 128i (start), 128j (sign a card), 129j/129k (the logo creator) and
-- 129n (goals). Run once in Studio Edit mode (an existing one is replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.AgencyController.Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Build(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
-- (Never name a child "Name": it collides with Instance.Name.)
-- Interface.Frames.Agency (AgencyController):
--   Backdrop, Title, Sub, Close (+ shadow), Steps (Step1–4: Dot.Label, Label): the start and Picker only
--   (Every logo is the prebuilt Logo template of Modules/UI/LogoRenderer.)
--   Main (the home, board 128r: top bar, Week Log / Agency columns, the dock + NEXT WEEK): see `main`
--   The sheets (centred pop-ups over the home, with a scrim): Idols, Idol, Activities, Rooms, Room, Debut,
--     Agency (OVERVIEW / MONEY / GROUPS tabs), Group, Discography, each Panel (Header (Back, Title, Sub, Extra, Close), Body): see each builder
--   The pop-ups: Card (something came up), Eval (the Monthly Evaluation): see `card`, `evaluation`
--   Goals (a modal): Header.Left.Tag, Chapter1–4 (Title, State, Steps.Step1–4 (Icon, Label, Reward),
--     Summary), Unlocks (Title, Rows.Row1–6 (Dot, When, What)), Note
--   Logo (v2, boards 129j, 129k): Header.Left.For, Stage.Logo, Tune (Spacings (Title, Spacing1–4
--     .Label), IconAts (Title, IconAt1–2.Label)), PreviewTitle, Spots (TopBar (Logo, Label), Album
--     .Logo, Street.Logo), StyleTitle, Styles.Style1–4 (Logo, Label; + Style<n>Shadow),
--     TabText / TabShape / TabIcon (+ shadows), TextPage (NameTitle, TextBox, Initials.Label,
--     SubTitle, Subs.Sub0–4.Label, FontTitle, Fonts.Font1–12 (Label, FontName), EffectTitle,
--     Effects.Effect1–5.Label, Note), ShapePage (ShapeTitle, Shapes.Shape1–16 (Fill, Line),
--     FillTitle, Fills.Fill1–4.Label, BackTitle, Backdrops.Backdrop1–5.Label, SizeTitle,
--     Sizes.Size1–5.Label, Note), IconPage (IconTitle, Icons.Icon1–12 (Art, Lock; + Icon<n>Shadow),
--     Note), ColoursTitle, Badge / Outline / IconColour / TextColour (Title, Swatch1–14.Ring.Gap),
--     Note, Random (Dice, Label), Save
--   Start: Jae (Portrait, Who, Job, Speech.Label, Note, Row1–4.Label), Form (NameTitle, NameBox
--     (TextBox), Ideas (Idea1–4 + Reroll), LogoTitle, LogoNote, Preview (Logo, Rank), Hint, Next
--     (+ shadow))
--   Picker: Grid (Filters (Suggested, Spares, Bias, All), Search (TextBox), Scroll (Item template:
--     Card, Ring, Badge.Label, Line, Power), Empty, Foot), Detail (see `detail`)
--   Detail (Picker): Card, Who, Sub, Power.Label, Cap.Label, Note, Stats (Vocal / Dance / Visual
--     / Charm: Label, Bar.Fill, Value), Trained (Label, Bar.Fill), DiaryTitle, Diary (Line1–6), Action

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local DelaText = require(ReplicatedStorage.Modules.UI.DelaText)
local ProgressBar = require(ReplicatedStorage.Modules.UI.ProgressBar)
local LogoRenderer = require(ReplicatedStorage.Modules.UI.LogoRenderer)
local AgencyIcons = require(ReplicatedStorage.Modules.UI.AgencyIcons)
local AgencyLogo = require(ReplicatedStorage.Modules.Library.AgencyLogo)
local AgencyGoals = require(ReplicatedStorage.Modules.Library.AgencyGoals)
local Constants = require(ReplicatedStorage.Constants.AgencyConstants)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local SAND = C("EFE7D4")
local YELLOW = C("FFE07A")
local PINK = C("FF9EC4")
local PINK_BG = C("FFE3F0")
local MINT = C("A7E9B8")
local BLUE = C("9ED8F5")
local LILAC = C("B9A6FF")
local RED = C("FF5A4E")
local MUTED = C("6B6480")
local NIGHT = C("2A2147")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local CLOSE_ICON = "rbxassetid://118345756178429"
local CHECKER = "rbxassetid://118760007738709" -- the logo stage's cream checks (assets/logos/Checker.png)
local BODY_SCALE = 1.15 -- body text size against the boards' px

local Build = {}
-- each stat's bar colour
Build.STAT_COLOURS = { Vocal = BLUE, Dance = MINT, Visual = YELLOW, Charm = PINK }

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
	-- (inside the box, as the boards draw borders)
	new("UIStroke", { Color = colour or INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, BorderStrokePosition = Enum.BorderStrokePosition.Inner }, p)
end

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	-- (Builder Sans runs about 15% narrower than the boards' Bricolage Grotesque at the same size)
	if base.FontFace == BODY then
		base.TextSize = math.floor(base.TextSize * BODY_SCALE + 0.5)
	end
	local label = new("TextLabel", base, parent)
	-- (headings are drawn in Dela Gothic One letters, laid out at the end of Build)
	if base.FontFace == HEAD then
		label:SetAttribute("Dela", true)
		label:SetAttribute("FitTextSkip", true) -- (FitText would make it TextScaled; the letters size themselves)
	end
	return label
end

local function head(parent: Instance, name: string, x: number, y: number, label: string, size: number?): TextLabel
	return text(parent, name, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(400, (size or 16) + 6), FontFace = HEAD, TextSize = size or 16, Text = label })
end

-- a panel with a hard ink shadow (<name>Shadow), given by its top-left corner
local function boxed(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number, drop: number, colour: Color3, line: number?): Frame
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop, y + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local b = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(b, r)
	stroke(b, line or 4)
	return b
end

-- a button: centre-anchored (ButtonScale grows it from the middle) with its shadow
local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, r: number, colour: Color3, label: string, size: number, by: number?): TextButton
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + (by or 4), cy + (by or 4)), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	corner(b, r)
	stroke(b, 3)
	text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = size, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if colour == RED then CREAM else INK, Text = label })
	return b
end

local function chip(parent: Instance, name: string, x: number, y: number, w: number, colour: Color3, label: string): TextButton
	local b = new("TextButton", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 30), BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	corner(b, 9)
	stroke(b, 2.5)
	text(b, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Text = label })
	return b
end

local function tag(parent: Instance, name: string, props: { [string]: any }, label: string): Frame
	local base = { Name = name, Size = UDim2.fromOffset(90, 22), BackgroundColor3 = WHITE, BorderSizePixel = 0 }
	for k, v in props do
		base[k] = v
	end
	local t = new("Frame", base, parent)
	corner(t, 7)
	stroke(t, 2)
	text(t, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, Text = label })
	return t
end

-- a progress bar (Bar.Fill), in the boards' look (ProgressBar.Style: the fill sits inside the
-- outline with a square, ink-edged right end)
local function fillIn(b: Frame, colour: Color3, r: number, line: number)
	corner(b, r)
	stroke(b, line)
	new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = colour, BorderSizePixel = 0 }, b)
	ProgressBar.Style(b)
end

local function bar(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3): Frame
	local b = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = SAND, BorderSizePixel = 0 }, parent)
	fillIn(b, colour, 8, 2.5)
	return b
end

local function circle(parent: Instance, name: string, cx: number, cy: number, d: number, colour: Color3, line: number): Frame
	local f = new("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(d, d), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(f, d)
	stroke(f, line)
	return f
end

local function textbox(parent: Instance, name: string, x: number, y: number, w: number, placeholder: string): TextBox
	local b = new("TextBox", {
		Name = name,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, 52),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		FontFace = HEAD,
		TextSize = 20,
		TextColor3 = INK,
		PlaceholderText = placeholder,
		PlaceholderColor3 = C("A9A2B8"),
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	corner(b, 12)
	stroke(b, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, b)
	return b
end

local function jae(parent: Instance, cx: number, cy: number, d: number): Frame
	local p = circle(parent, "Portrait", cx, cy, d, PINK, 4)
	text(p, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = math.floor(d * 0.36), TextXAlignment = Enum.TextXAlignment.Center, Text = "J" })
	return p
end

-- [[ The shared detail panel: a card's stats, training and diary ]]

local function detail(parent: Instance, x: number, y: number, w: number, h: number)
	local d = boxed(parent, "Detail", x, y, w, h, 22, 7, CREAM)
	Photocard.Build(d, "Card", 96, 128).Position = UDim2.fromOffset(20, 18)
	text(d, "Who", { Position = UDim2.fromOffset(130, 16), Size = UDim2.fromOffset(w - 150, 28), FontFace = HEAD, TextSize = 22, Text = "Yujin", TextTruncate = Enum.TextTruncate.AtEnd })
	text(d, "Sub", { Position = UDim2.fromOffset(130, 46), Size = UDim2.fromOffset(w - 150, 18), TextSize = 13, TextColor3 = MUTED, Text = "IVE · Lucky Draw · 3 copies", TextTruncate = Enum.TextTruncate.AtEnd })
	tag(d, "Power", { Position = UDim2.fromOffset(130, 70), Size = UDim2.fromOffset(66, 24), BackgroundColor3 = YELLOW }, "★ 100")
	tag(d, "Cap", { Position = UDim2.fromOffset(204, 70), Size = UDim2.fromOffset(80, 24) }, "CAP +90")
	text(d, "Note", { Position = UDim2.fromOffset(130, 100), Size = UDim2.fromOffset(w - 150, 40), TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Debuts at 45 trained points" })

	local stats = new("Frame", { Name = "Stats", Position = UDim2.fromOffset(20, 160), Size = UDim2.fromOffset(w - 40, 116), BackgroundTransparency = 1 }, d)
	for i, name in { "Vocal", "Dance", "Visual", "Charm" } do
		local row = new("Frame", { Name = name, Position = UDim2.fromOffset(0, (i - 1) * 28), Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1 }, stats)
		text(row, "Label", { Size = UDim2.fromOffset(70, 24), FontFace = HEAD, TextSize = 11, Text = string.upper(name) })
		bar(row, "Bar", 72, 5, w - 40 - 72 - 44, 14, Build.STAT_COLOURS[name])
		text(row, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(40, 24), FontFace = HEAD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Text = "0" })
	end
	local trained = new("Frame", { Name = "Trained", Position = UDim2.fromOffset(20, 280), Size = UDim2.fromOffset(w - 40, 40), BackgroundTransparency = 1 }, d)
	text(trained, "Label", { Size = UDim2.new(1, 0, 0, 18), TextSize = 12, TextColor3 = MUTED, Text = "Trained 0 / 40 · debut at 20" })
	bar(trained, "Bar", 0, 20, w - 40, 14, MINT)

	head(d, "DiaryTitle", 20, 326, "DIARY", 13)
	local diary = new("Frame", { Name = "Diary", Position = UDim2.fromOffset(20, 348), Size = UDim2.fromOffset(w - 40, h - 348 - 92), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, d)
	corner(diary, 12)
	stroke(diary, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingTop = UDim.new(0, 8), PaddingRight = UDim.new(0, 10) }, diary)
	new("UIListLayout", { SortOrder = Enum.SortOrder.Name, Padding = UDim.new(0, 1) }, diary)
	diary.ClipsDescendants = true
	for i = 1, 6 do
		text(diary, "Line" .. i, { Size = UDim2.new(1, 0, 0, 16), TextSize = 13, RichText = true, Text = "", TextTruncate = Enum.TextTruncate.AtEnd })
	end
	button(d, "Action", w / 2, h - 46, w - 40, 56, 14, MINT, "SIGN", 18)
end

-- [[ Pages ]]

local function start(root: Frame)
	local page = new("Frame", { Name = "Start", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)

	local j = boxed(page, "Jae", 40, 150, 330, 520, 22, 7, PINK_BG)
	jae(j, 54, 54, 64)
	text(j, "Who", { Position = UDim2.fromOffset(98, 28), Size = UDim2.fromOffset(200, 24), FontFace = HEAD, TextSize = 18, Text = "Jae" })
	text(j, "Job", { Position = UDim2.fromOffset(98, 52), Size = UDim2.fromOffset(200, 18), TextSize = 13, TextColor3 = MUTED, Text = "Head of A&R" })
	local speech = new("Frame", { Name = "Speech", Position = UDim2.fromOffset(20, 104), Size = UDim2.fromOffset(282, 124), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, j)
	corner(speech, 14)
	stroke(speech, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12) }, speech)
	text(speech, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "You've got a good eye for talent. Every great agency starts in a basement! First things first: what's it called?" })
	text(j, "Note", { Position = UDim2.fromOffset(20, 240), Size = UDim2.fromOffset(282, 90), TextSize = 14, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Next you'll pick a CEO from your binder, then sign three idols. Signed cards never leave your binder: they can still be pinned and still earn." })
	for i, label in { "1 · Name and logo", "2 · CEO sets your Vision", "3 · Three idols", "4 · Your first week" } do
		local row = new("Frame", { Name = "Row" .. i, Position = UDim2.fromOffset(20, 340 + (i - 1) * 40), Size = UDim2.fromOffset(282, 32), BackgroundColor3 = if i == 1 then MINT else CREAM, BorderSizePixel = 0 }, j)
		corner(row, 9)
		stroke(row, 2.5)
		text(row, "Label", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -12, 1, 0), TextSize = 14, Text = label })
	end

	local form = boxed(page, "Form", 400, 150, 840, 520, 22, 7, CREAM)
	head(form, "NameTitle", 30, 30, "AGENCY NAME")
	textbox(form, "NameBox", 30, 58, 520, "Your agency's name")
	local ideas = new("Frame", { Name = "Ideas", Position = UDim2.fromOffset(30, 122), Size = UDim2.fromOffset(560, 30), BackgroundTransparency = 1 }, form)
	text(ideas, "Label", { Size = UDim2.fromOffset(44, 30), TextSize = 13, TextColor3 = MUTED, Text = "Ideas:" })
	local x = 48
	for i, label in { "Starfall Ent.", "Neon Garden", "Blue Hour Ent.", "Cloud Nine" } do
		local w = 104
		chip(ideas, "Idea" .. i, x, 0, w, CREAM, label)
		x += w + 8
	end
	chip(ideas, "Reroll", x, 0, 38, CREAM, "↻")
	head(form, "LogoTitle", 30, 188, "LOGO")
	text(form, "LogoNote", { Position = UDim2.fromOffset(30, 216), Size = UDim2.fromOffset(520, 40), TextSize = 14, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Next you'll design it: a shape, an icon, its text and colours. Your first logo is free." })

	local preview = new("Frame", { Name = "Preview", Position = UDim2.fromOffset(600, 26), Size = UDim2.fromOffset(212, 290), BackgroundTransparency = 1 }, form)
	text(preview, "Label", { Size = UDim2.new(1, 0, 0, 18), TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Text = "Your sign on the tower" })
	LogoRenderer.Build(preview, "Logo", 180).Position = UDim2.fromOffset(16, 30)
	tag(preview, "Rank", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(106, 240), Size = UDim2.fromOffset(130, 24) }, "STARTUP · 0 Fans")

	text(form, "Hint", { Position = UDim2.fromOffset(30, 452), Size = UDim2.fromOffset(500, 36), TextSize = 13, TextColor3 = MUTED, TextWrapped = true, Text = "2–20 letters. Names are checked by Roblox's filter." })
	button(form, "Next", 710, 466, 200, 56, 14, MINT, "NEXT", 18)
end

local function picker(root: Frame)
	local page = new("Frame", { Name = "Picker", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	local grid = boxed(page, "Grid", 40, 130, 780, 550, 22, 7, CREAM)
	local filters = new("Frame", { Name = "Filters", Position = UDim2.fromOffset(18, 16), Size = UDim2.fromOffset(480, 30), BackgroundTransparency = 1 }, grid)
	local x = 0
	for _, f in { { "Suggested", 108 }, { "Spares", 100 }, { "Bias", 110 }, { "All", 60 } } do
		chip(filters, f[1], x, 0, f[2], if f[1] == "Suggested" then YELLOW else CREAM, if f[1] == "Bias" then "Bias group" elseif f[1] == "Spares" then "Spare copies" else f[1])
		x += f[2] + 8
	end
	local search = new("TextBox", { Name = "Search", Position = UDim2.fromOffset(560, 16), Size = UDim2.fromOffset(200, 30), BackgroundColor3 = WHITE, BorderSizePixel = 0, FontFace = BODY, TextSize = 14, TextColor3 = INK, PlaceholderText = "Search members…", PlaceholderColor3 = C("A9A2B8"), Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left }, grid)
	corner(search, 9)
	stroke(search, 2.5)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10) }, search)

	local scroll = new("ScrollingFrame", { Name = "Scroll", Position = UDim2.fromOffset(10, 60), Size = UDim2.fromOffset(756, 446), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = INK, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, grid)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingTop = UDim.new(0, 14), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 14) }, scroll)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(110, 178), CellPadding = UDim2.fromOffset(36, 14), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
	local item = new("TextButton", { Name = "Item", Size = UDim2.fromOffset(110, 178), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false }, scroll)
	local ring = new("Frame", { Name = "Ring", Position = UDim2.fromOffset(4, 6), Size = UDim2.fromOffset(102, 132), BackgroundTransparency = 1, Visible = false }, item)
	corner(ring, 14)
	stroke(ring, 4, YELLOW)
	Photocard.Build(item, "Card", 92, 122).Position = UDim2.fromOffset(9, 11)
	tag(item, "Badge", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(55, 0), Size = UDim2.fromOffset(70, 20), BackgroundColor3 = MINT, Visible = false, ZIndex = 5 }, "BEST")
	text(item, "Line", { Position = UDim2.fromOffset(0, 138), Size = UDim2.fromOffset(110, 18), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Lucky Draw · x3" })
	text(item, "Power", { Position = UDim2.fromOffset(0, 156), Size = UDim2.fromOffset(110, 18), FontFace = HEAD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "★ 100" })
	text(grid, "Empty", { Position = UDim2.fromOffset(40, 200), Size = UDim2.fromOffset(700, 60), FontFace = HEAD, TextSize = 18, TextColor3 = MUTED, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "No cards here yet: open a pack!", Visible = false })
	text(grid, "Foot", { Position = UDim2.fromOffset(18, 512), Size = UDim2.fromOffset(744, 28), TextSize = 12, TextColor3 = MUTED, TextWrapped = true, Text = "Suggested = your spare copies and bias group first, then the best for the job. One job per person." })

	detail(page, 846, 130, 394, 550)
end

-- a scrolling list (UIListLayout)
local function list(parent: Instance, name: string, x: number, y: number, w: number, h: number, gap: number, pad: { number }?, horizontal: boolean?): ScrollingFrame
	local s = new("ScrollingFrame", {
		Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 5, ScrollBarImageColor3 = INK, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = if horizontal then Enum.AutomaticSize.X else Enum.AutomaticSize.Y,
		ScrollingDirection = if horizontal then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
	}, parent)
	new("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder, FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical }, s)
	local p = pad or { 0, 0, 0, 0 }
	new("UIPadding", { PaddingTop = UDim.new(0, p[1]), PaddingRight = UDim.new(0, p[2]), PaddingBottom = UDim.new(0, p[3]), PaddingLeft = UDim.new(0, p[4]) }, s)
	return s
end

-- a plain outlined box (CSS-style: the outline sits inside the box)
local function rect(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, r: number, line: number?, class: string?): any
	local f = new(class or "Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	if f:IsA("GuiButton") then
		f.Text = ""
		f.AutoButtonColor = false
	end
	corner(f, r)
	if line and line > 0 then
		stroke(f, line)
	end
	return f
end

-- a hard ink shadow behind a box (a sibling named <name>Shadow)
local function drop(parent: Instance, name: string, x: number, y: number, w: number, h: number, r: number, by: number, colour: Color3?): Frame
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + by, y + by), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour or INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	return s
end

-- a tag that grows with its text (Label); anchor (1, 0) for a right-aligned one
local function pill(parent: Instance, name: string, x: number, y: number, h: number, colour: Color3, label: string, size: number?, anchor: Vector2?): Frame
	local t = new("Frame", { Name = name, AnchorPoint = anchor or Vector2.zero, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, h), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(t, 7)
	stroke(t, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, t)
	text(t, "Label", { Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = size or 10, TextXAlignment = Enum.TextXAlignment.Center, Text = label })
	return t
end

-- a row that lays its children out left to right (by LayoutOrder)
local function row(parent: Instance, name: string, x: number, y: number, w: number, h: number, gap: number): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, parent)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	return f
end

-- a dashed-look empty slot (faded outline, a "+" or a note)
local function empty(parent: Instance, name: string, x: number, y: number, w: number, h: number, label: string, size: number?): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, parent)
	corner(f, 9)
	new("UIStroke", { Color = INK, Thickness = 3, Transparency = 0.55, BorderStrokePosition = Enum.BorderStrokePosition.Inner }, f)
	text(f, "Label", { Size = UDim2.fromScale(1, 1), TextSize = size or 16, TextXAlignment = Enum.TextXAlignment.Center, TextTransparency = 0.5, TextWrapped = true, Text = label })
	return f
end

-- a coin before a button's Label, the two centred together (Coin, Label)
local function coined(b: TextButton)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, b)
	rect(b, "Coin", 0, 0, 18, 18, C("FFD23F"), 9, 2).LayoutOrder = 1
	local label = b:FindFirstChild("Label") :: TextLabel
	label.Size = UDim2.fromScale(0, 1)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.LayoutOrder = 2
end

-- a modal over the main screen (boards 128s–128y): Scrim, Panel (a coloured Header strip:
-- Left (Title + the tags after it), Close), its content goes in the Panel
local function modal(root: Frame, name: string, x: number, y: number, w: number, h: number, colour: Color3, title: string): (Frame, Frame)
	local p = new("Frame", { Name = name, Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 5 }, root)
	new("TextButton", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("120E22"), BackgroundTransparency = 0.4, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, p)
	drop(p, "Panel", x, y, w, h, 24, 7)
	local panel = rect(p, "Panel", x, y, w, h, CREAM, 24, 4)
	panel.Active = true -- (sinks clicks, so a click inside doesn't reach the Scrim and close it)
	local strip = new("Frame", { Name = "Header", Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(w - 8, 60), BackgroundColor3 = colour, BorderSizePixel = 0 }, panel)
	corner(strip, 20)
	new("Frame", { Name = "Square", Position = UDim2.new(0, 0, 1, -20), Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = colour, BorderSizePixel = 0 }, strip)
	new("Frame", { Name = "Line", Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = INK, BorderSizePixel = 0 }, strip)
	local left = row(strip, "Left", 18, 0, w - 120, 60, 10)
	text(left, "Title", { Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 24, Text = title, LayoutOrder = 1 })
	local close = button(strip, "Close", w - 8 - 18 - 21, 30, 42, 42, 12, RED, "", 18, 3)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = CLOSE_ICON, ImageColor3 = CREAM }, close)
	return p, panel
end

-- a photocard with a caption under it (Card, Caption)
local function captioned(parent: Instance, name: string, w: number, h: number, captionH: number, class: string?): any
	local holder = new(class or "Frame", { Name = name, Size = UDim2.fromOffset(w, h + captionH), BackgroundTransparency = 1 }, parent)
	if holder:IsA("GuiButton") then
		holder.Text = ""
		holder.AutoButtonColor = false
	end
	Photocard.Build(holder, "Card", w, h)
	text(holder, "Caption", { Position = UDim2.fromOffset(0, h + 3), Size = UDim2.fromOffset(w, captionH - 3), TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
	return holder
end

local function page(root: Frame, name: string): Frame
	return new("Frame", { Name = name, Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
end

-- [[ Shared pieces ]]

-- a tag that grows with its text, inside a row layout (Label)
local function rowPill(parent: Instance, name: string, order: number, h: number, colour: Color3, label: string, size: number?): Frame
	local t = pill(parent, name, 0, 0, h, colour, label, size)
	t.LayoutOrder = order
	return t
end

-- a column that lays its children out top to bottom (by LayoutOrder)
local function column(parent: Instance, name: string, x: number, y: number, w: number, gap: number): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, parent)
	new("UIListLayout", { Padding = UDim.new(0, gap), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	return f
end

-- Jae's portrait card (board 129l): a blue-lilac card with JAE along the bottom
local function jaeCard(parent: Instance, name: string, x: number, y: number, w: number, h: number): Frame
	local f = rect(parent, name, x, y, w, h, WHITE, if w > 50 then 12 else 10, 3)
	new("UIGradient", { Rotation = 70, Color = ColorSequence.new(BLUE, LILAC) }, f)
	-- (no portrait art for Jae yet: the big card says JAE, the small one a J)
	if w > 50 then
		text(f, "Label", { Position = UDim2.new(0, 0, 1, -17), Size = UDim2.new(1, 0, 0, 14), FontFace = HEAD, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, Text = "JAE" })
	else
		text(f, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Text = "J" })
	end
	return f
end

-- [[ v5 (boards 130a–130m): the shared pieces ]]

-- a bar (Bar.Fill) in the v5 look: a 3px outline
local function meterBar(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3): Frame
	local b = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = SAND, BorderSizePixel = 0 }, parent)
	fillIn(b, colour, math.floor(h / 2), 3)
	return b
end

-- an icon box (Icon: an emoji, standing in for the boards' line icons)
-- a drawn icon (AgencyIcons) centred at (cx, cy)
local function icon_(parent: Instance, name: string, cx: number, cy: number, s: number, icon: string): ImageLabel
	local img = new("ImageLabel", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(s, s), BackgroundTransparency = 1 }, parent)
	AgencyIcons.Set(img, icon)
	return img
end

-- a tag with a drawn icon before its words (Icon, Label); the icon can be hidden
local function iconPill(parent: Instance, name: string, x: number, y: number, h: number, colour: Color3, icon: string, label: string, size: number?, anchor: Vector2?): Frame
	local t = pill(parent, name, x, y, h, colour, label, size, anchor)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, t)
	local img = icon_(t, "Icon", 0, 0, h - 8, icon)
	img.AnchorPoint = Vector2.zero
	img.LayoutOrder = 1
	t.Label.LayoutOrder = 2
	return t
end

local function iconBox(parent: Instance, name: string, x: number, y: number, s: number, colour: Color3, icon: string): Frame
	local f = rect(parent, name, x, y, s, s, colour, math.floor(s * 0.28), 3)
	icon_(f, "Icon", s / 2, s / 2, math.floor(s * 0.68), icon)
	return f
end

-- the red ✕ (Close)
local function closeButton(parent: Instance, cx: number, cy: number, s: number): TextButton
	local close = button(parent, "Close", cx, cy, s, s, 14, RED, "", 22, 4)
	close.UIStroke.Thickness = 4
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(math.floor(s * 0.42), math.floor(s * 0.42)), BackgroundTransparency = 1, Image = CLOSE_ICON, ImageColor3 = CREAM }, close)
	return close
end

-- a list row (the boards' .row): a clear holder (the button, so a list can place it) with Shadow
-- and Box; the row's content goes in Box
local function listRow(parent: Instance, name: string, w: number, h: number, colour: Color3?): (TextButton, Frame)
	local r = new("TextButton", { Name = name, Size = UDim2.fromOffset(w + 3, h + 3), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, parent)
	rect(r, "Shadow", 3, 3, w, h, INK, 16)
	local box = rect(r, "Box", 0, 0, w, h, colour or WHITE, 16, 3)
	return r, box
end

-- a "›" at a row's right end
local function chevron(parent: Instance, right: number, h: number): TextLabel
	return text(parent, "Chevron", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(right, 0), Size = UDim2.fromOffset(24, h), TextSize = 30, TextTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Right, Text = "›" })
end

-- a faded cover over a locked row (Fade)
local function fade(parent: Instance, r: number): Frame
	local f = new("Frame", { Name = "Fade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = CREAM, BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, parent)
	corner(f, r)
	return f
end

-- a tag with a lock ("WK 4" after a drawn lock), right-anchored at x
local function lockTag(parent: Instance, x: number, y: number, label: string): Frame
	local t = iconPill(parent, "Lock", x, y, 30, SAND, "lock", label, 14, Vector2.new(1, 0))
	t.ZIndex = 4
	t.Label.ZIndex = 4
	t.Icon.ZIndex = 4
	t.Visible = false
	return t
end

-- a coloured header strip along a panel's top (Header: Square, Line)
local function strip(panel: Frame, w: number, h: number, colour: Color3): Frame
	local s = new("Frame", { Name = "Header", Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(w - 8, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, panel)
	corner(s, 18)
	new("Frame", { Name = "Square", Position = UDim2.new(0, 0, 1, -18), Size = UDim2.new(1, 0, 0, 18), BackgroundColor3 = colour, BorderSizePixel = 0 }, s)
	new("Frame", { Name = "Line", Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = INK, BorderSizePixel = 0 }, s)
	return s
end

-- a pop-up over everything: a dark Scrim (it never closes the pop-up) and a Panel
local function popup(root: Frame, name: string, x: number, y: number, w: number, h: number, z: number): (Frame, Frame)
	local p = new("Frame", { Name = name, Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = z }, root)
	new("TextButton", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("141024"), BackgroundTransparency = 0.28, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, p)
	drop(p, "Panel", x, y, w, h, 22, 7)
	local panel = rect(p, "Panel", x, y, w, h, CREAM, 22, 4)
	panel.Active = true
	return p, panel
end

-- [[ Home (board 128r, "Agency (simple) · main screen"): top bar, Week Log (wide) / Agency, the dock ]]
-- Main.Container (1200 × 672, centred in the dark margins):
--   TopBar (LogoButton.Logo, AgencyName, Week.Label, Rank.Label, Fans (Title, Value, Delta), Budget
--     (Title, Coin, Value), Close)
--   Log (Header (Title, Year.Label), List (WeekChip.Label / Entry (Icon, Text) templates, Jae
--     (Avatar, Speech, Action.Label, Link.Label)))
--   Agency (Header.Title, Hype / Rep / Morale (Label, Value, Bar), Locked, ActionsTitle, Slot1–3
--     (Label, Play.Label, Drop.Label), Project (Title, Tag.Label, Line, Bar, Note))
--   Dock (board 131h: Menu (Label), Quick1–3 (Icon, Label, Dot.Label): the player's pinned pages)
--   NextWeek (Label, Sub)

local CW, CH = 1200, 672 -- the container
-- each MENU page's colour (AgencyConstants.MENU)
Build.MENU_COLOURS = { Roster = YELLOW, Rooms = MINT, Debut = PINK, Activities = BLUE, Group = LILAC, Releases = C("DDF2FB"), Money = SAND, Goals = C("FFE3F0"), Agency = C("EDE7FF") }

-- a red count on a button's corner (Label)
local function dot(parent: Instance, x: number, y: number): Frame
	local d = circle(parent, "Dot", x, y, 26, RED, 3)
	d.ZIndex = 4
	text(d, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 12, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "1", ZIndex = 4 })
	d.Visible = false
	return d
end

-- a column panel with a coloured header strip (Header: Title)
local function columnPanel(parent: Instance, name: string, x: number, w: number, colour: Color3, title: string): Frame
	drop(parent, name, x, 80, w, 500, 18, 6)
	local p = rect(parent, name, x, 80, w, 500, CREAM, 18, 4)
	p.ClipsDescendants = true
	local h = strip(p, w, 46, colour)
	text(h, "Title", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(w - 120, 46), FontFace = HEAD, TextSize = 18, Text = title })
	return p
end

-- a meter row: Label, Value, Bar
local function meterRow(parent: Instance, name: string, y: number, w: number, label: string, colour: Color3): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(14, y), Size = UDim2.fromOffset(w, 44), BackgroundTransparency = 1 }, parent)
	text(f, "Label", { Size = UDim2.fromOffset(w - 70, 20), FontFace = HEAD, TextSize = 14, Text = label })
	text(f, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(w, 0), Size = UDim2.fromOffset(70, 20), FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = "0%" })
	meterBar(f, "Bar", 0, 24, w, 18, colour)
	return f
end

local function main(root: Frame)
	local p = page(root, "Main")
	local c = new("Frame", { Name = "Container", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(CW, CH), BackgroundTransparency = 1 }, p)
	new("UIAspectRatioConstraint", { AspectRatio = CW / CH }, c)

	-- the top bar
	drop(c, "TopBar", 0, 0, CW, 64, 16, 5)
	local top = rect(c, "TopBar", 0, 0, CW, 64, CREAM, 16, 4)
	local lb = new("TextButton", { Name = "LogoButton", Position = UDim2.fromOffset(12, 6), Size = UDim2.fromOffset(52, 52), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, top)
	LogoRenderer.Build(lb, "Logo", 52, { Mark = true })
	local left = row(top, "Left", 76, 0, 640, 64, 12)
	left.UIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	local name = text(left, "AgencyName", { Size = UDim2.fromOffset(0, 64), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 24, Text = "STARFALL ENT.", LayoutOrder = 1 })
	name.TextTruncate = Enum.TextTruncate.AtEnd
	rowPill(left, "Week", 2, 32, YELLOW, "WEEK 1 · YEAR 1", 15)
	rowPill(left, "Rank", 3, 32, MINT, "STARTUP", 15)
	local right = new("Frame", { Name = "Right", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(CW - 14, 0), Size = UDim2.fromOffset(0, 64), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1 }, top)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, right)
	local function statPill(key: string, order: number, label: string): Frame
		local f = new("Frame", { Name = key, Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = WHITE, BorderSizePixel = 0, LayoutOrder = order }, right)
		corner(f, 12)
		stroke(f, 3)
		new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, f)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, f)
		text(f, "Title", { Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X, TextSize = 14, TextTransparency = 0.25, Text = label, LayoutOrder = 1 })
		return f
	end
	local fans = statPill("Fans", 1, "FANS")
	text(fans, "Value", { Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 18, Text = "0", LayoutOrder = 2 })
	text(fans, "Delta", { Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X, TextSize = 14, TextColor3 = C("2E9A55"), Text = "▲ +0", LayoutOrder = 3 })
	local budget = statPill("Budget", 2, "BUDGET")
	local coin = new("Frame", { Name = "Coin", Size = UDim2.fromOffset(20, 20), BackgroundColor3 = C("FFD23F"), BorderSizePixel = 0, LayoutOrder = 2 }, budget)
	corner(coin, 10)
	stroke(coin, 2.5)
	text(budget, "Value", { Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 18, Text = "10,000", LayoutOrder = 3 })
	local holder = new("Frame", { Name = "CloseHolder", Size = UDim2.fromOffset(46, 46), BackgroundTransparency = 1, LayoutOrder = 3 }, right)
	closeButton(holder, 23, 23, 44)

	-- Week Log: the BitLife log, newest at the bottom; Jae's tip last
	-- (it takes the roster's place too: the idols live on the ROSTER tab)
	local log = columnPanel(c, "Log", 0, 876, CREAM, "WEEK LOG")
	pill(log.Header, "Year", 856, 9, 28, WHITE, "YEAR 1", 14, Vector2.new(1, 0))
	local ll = list(log, "List", 0, 54, 872, 442, 8, { 10, 14, 12, 14 })
	-- (top-aligned: a bottom-aligned list in a scrolling frame pushes its overflow above the canvas,
	-- where it can't be scrolled to; the controller scrolls to the newest line instead)
	ll.ScrollBarThickness = 8
	local chip = pill(ll, "WeekChip", 0, 0, 30, INK, "WEEK 1", 15)
	chip.Label.TextColor3 = CREAM
	chip.Visible = false
	local entry = new("Frame", { Name = "Entry", Size = UDim2.fromOffset(836, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C("E5F4E4"), BorderSizePixel = 0, Visible = false }, ll)
	corner(entry, 10)
	stroke(entry, 2.5)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12) }, entry)
	icon_(entry, "Icon", 12, 11, 22, "chart")
	text(entry, "Text", { Position = UDim2.fromOffset(32, 0), Size = UDim2.fromOffset(782, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 15, TextWrapped = true, RichText = true, LineHeight = 1.1, Text = "Wonyoung trained Dance: 61 → 64." })
	local j = new("Frame", { Name = "Jae", Size = UDim2.fromOffset(836, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = C("EDE7FF"), BorderSizePixel = 0, LayoutOrder = 100000 }, ll)
	corner(j, 12)
	stroke(j, 3)
	new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12) }, j)
	jaeCard(j, "Avatar", 0, 0, 44, 52)
	local col = column(j, "Column", 56, 0, 758, 6)
	text(col, "Speech", { Size = UDim2.fromOffset(758, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 15, TextWrapped = true, RichText = true, LineHeight = 1.1, Text = "They won't improve sitting around!", LayoutOrder = 1 })
	local act = new("Frame", { Name = "Act", Size = UDim2.fromOffset(758, 50), BackgroundTransparency = 1, LayoutOrder = 2 }, col)
	button(act, "Action", 210, 23, 416, 44, 12, MINT, "PUT ALL 3 IN PRACTICE", 15, 3)
	local link = new("TextButton", { Name = "Link", Size = UDim2.fromOffset(758, 20), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = 3 }, col)
	text(link, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 13, RichText = true, Text = "<u>or choose yourself</u>" })

	-- Agency: the meters, this week's actions, the project
	local ag = columnPanel(c, "Agency", 892, 308, LILAC, "AGENCY")
	local W = 308 - 28
	meterRow(ag, "Hype", 64, W, "HYPE", YELLOW)
	meterRow(ag, "Rep", 112, W, "REPUTATION", BLUE)
	meterRow(ag, "Morale", 160, W, "MORALE", PINK)
	local lock = new("Frame", { Name = "Locked", Position = UDim2.fromOffset(4, 58), Size = UDim2.fromOffset(308 - 8, 152), BackgroundColor3 = CREAM, BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 3, Visible = false }, ag)
	corner(lock, 12)
	icon_(lock, "Icon", 150, 58, 40, "lock").ZIndex = 3
	text(lock, "Label", { Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 0, 26), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "UNLOCK AT DEBUT", ZIndex = 3 })
	text(ag, "ActionsTitle", { Position = UDim2.fromOffset(14, 214), Size = UDim2.fromOffset(W, 22), FontFace = HEAD, TextSize = 14, TextTransparency = 0.25, Text = "THIS WEEK · 0 OF 3 ACTIONS" })
	for i = 1, 3 do
		local s = rect(ag, "Slot" .. i, 14, 240 + (i - 1) * 46, W, 40, C("E5F4E4"), 10, 2.5, "TextButton")
		text(s, "Label", { Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(W - 60, 40), TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, RichText = true, Text = "✓ Train · Wonyoung · Dance" })
		local play = rect(s, "Play", W - 104, 6, 62, 26, YELLOW, 7, 2, "TextButton")
		text(play, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "▶ PLAY" })
		local x = rect(s, "Drop", W - 36, 6, 26, 26, CREAM, 7, 2, "TextButton")
		text(x, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "✕" })
	end
	local pj = rect(ag, "Project", 14, 386, W, 100, C("FFE3F0"), 12, 3, "TextButton")
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, pj)
	text(pj, "Title", { Size = UDim2.fromOffset(150, 24), FontFace = HEAD, TextSize = 15, Text = "DEBUT PREP" })
	pill(pj, "Tag", W - 20, 0, 24, WHITE, "0/3 READY", 12, Vector2.new(1, 0))
	text(pj, "Line", { Position = UDim2.fromOffset(0, 28), Size = UDim2.fromOffset(W - 20, 20), TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Train 3 trainees to their debut mark" })
	meterBar(pj, "Bar", 0, 52, W - 20, 14, PINK)
	text(pj, "Note", { Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(W - 20, 18), TextSize = 12, TextTransparency = 0.2, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Rooms train them every week" })

	-- the dock and NEXT WEEK
	local dock = new("Frame", { Name = "Dock", Position = UDim2.fromOffset(0, 596), Size = UDim2.fromOffset(876, 72), BackgroundTransparency = 1 }, c)
	-- (MENU opens every page; the three quick buttons are the player's pins)
	local menuB = button(dock, "Menu", 100, 36, 200, 64, 14, INK, "MENU", 20, 4)
	menuB.Label.TextColor3 = CREAM
	menuB.Label.Position = UDim2.fromOffset(40, 0)
	menuB.Label.Size = UDim2.new(1, -50, 1, 0)
	-- (three bars)
	local bars = new("Frame", { Name = "Bars", Position = UDim2.fromOffset(40, 21), Size = UDim2.fromOffset(28, 22), BackgroundTransparency = 1 }, menuB)
	for i = 1, 3 do
		corner(new("Frame", { Name = "Bar" .. i, Position = UDim2.fromOffset(0, (i - 1) * 9), Size = UDim2.fromOffset(28, 4), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, bars), 2)
	end
	for i = 1, 3 do
		local x = 216 + (i - 1) * 222
		drop(dock, "Quick" .. i, x, 6, 206, 60, 12, 4)
		local b = rect(dock, "Quick" .. i, x, 6, 206, 60, CREAM, 12, 3, "TextButton")
		icon_(b, "Icon", 34, 30, 34, "group")
		text(b, "Label", { Position = UDim2.fromOffset(58, 0), Size = UDim2.fromOffset(140, 60), FontFace = HEAD, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Text = "ROSTER" })
		dot(b, 198, 0)
	end
	local nw = button(c, "NextWeek", 892 + 154, 596 + 36, 308, 72, 14, YELLOW, "NEXT WEEK", 26, 5)
	nw.UIStroke.Thickness = 4
	nw.Label.Position = UDim2.fromOffset(0, 8)
	nw.Label.Size = UDim2.new(1, 0, 0, 34)
	text(nw, "Sub", { Position = UDim2.fromOffset(10, 42), Size = UDim2.new(1, -20, 0, 20), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "3 actions left · they'll be skipped" })
end

-- [[ The sheets (boards 130e–130k, laid out by board 130r): pages inside the home ]]
-- <Sheet>: Panel (+ shadow) where the home's three columns sit (the top bar and dock stay), Header (Back,
-- Title, Sub, Extra (a row, right-aligned)), Body (BW × BH)
local BW, BH = 1160, 408 -- a sheet's body

local function sheet(root: Frame, name: string, colour: Color3, title: string, sub: string): (Frame, Frame, Frame)
	local p = page(root, name)
	p.ZIndex = 4
	-- (the home's container box, so the panel lands exactly over the columns)
	p.AnchorPoint = Vector2.new(0.5, 0.5)
	p.Position = UDim2.fromScale(0.5, 0.5)
	p.Size = UDim2.fromOffset(CW, CH)
	drop(p, "Panel", 0, 80, CW, 500, 18, 6)
	local panel = rect(p, "Panel", 0, 80, CW, 500, CREAM, 18, 4)
	panel.Active = true
	local s = strip(panel, CW, 60, colour)
	local back = button(s, "Back", 14 + 21, 30, 42, 42, 12, CREAM, "‹", 26, 3)
	back.Label.FontFace = BODY
	back.Label:SetAttribute("Dela", nil)
	back.Label:SetAttribute("FitTextSkip", nil)
	text(s, "Title", { Position = UDim2.fromOffset(70, 4), Size = UDim2.fromOffset(560, 32), FontFace = HEAD, TextSize = 24, TextTruncate = Enum.TextTruncate.AtEnd, Text = title })
	text(s, "Sub", { Position = UDim2.fromOffset(70, 34), Size = UDim2.fromOffset(600, 20), TextSize = 14, TextTransparency = 0.15, TextTruncate = Enum.TextTruncate.AtEnd, Text = sub })
	local extra = new("Frame", { Name = "Extra", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(CW - 8 - 14, 30), Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1 }, s)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, extra)
	local body = new("Frame", { Name = "Body", Position = UDim2.fromOffset(20, 76), Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1 }, panel)
	return p, panel, body
end

-- a tab in a sheet's header (Label)
local function headerTab(parent: Instance, name: string, order: number, colour: Color3, label: string): TextButton
	local b = new("TextButton", { Name = name, Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false, LayoutOrder = order }, parent)
	corner(b, 10)
	stroke(b, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, b)
	text(b, "Label", { Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 16, Text = label })
	return b
end

-- Idols (board 130e): Header.Extra (TabTrainees, TabIdols), Body.List (Row template: Box (Card, Who,
-- Where, MarkLabel, Value, Bar, Best, Chevron); Sign (Box (Box.Icon, Title, Sub, Chevron)))
local function idols(root: Frame)
	local _, panel, body = sheet(root, "Idols", PINK, "IDOLS", "Tap someone to see their stats and train them.")
	headerTab(panel.Header.Extra, "TabTrainees", 1, CREAM, "TRAINEES 3/4")
	headerTab(panel.Header.Extra, "TabIdols", 2, SAND, "IDOLS 0")
	local l = list(body, "List", 0, 0, BW, BH, 12, { 0, 6, 6, 0 })
	local r, box = listRow(l, "Row", BW - 12, 108)
	r.Visible = false
	Photocard.Build(box, "Card", 60, 80).Position = UDim2.fromOffset(18, 14)
	text(box, "Who", { Position = UDim2.fromOffset(96, 16), Size = UDim2.fromOffset(300, 30), FontFace = HEAD, TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd, Text = "KARINA" })
	pill(box, "Where", 96, 56, 30, MINT, "PRACTICE ROOM", 14)
	text(box, "MarkLabel", { Position = UDim2.fromOffset(440, 14), Size = UDim2.fromOffset(300, 22), FontFace = HEAD, TextSize = 15, Text = "DEBUT MARK" })
	text(box, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(1090, 14), Size = UDim2.fromOffset(200, 22), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = "34%" })
	meterBar(box, "Bar", 440, 42, 650, 18, YELLOW)
	text(box, "Best", { Position = UDim2.fromOffset(440, 68), Size = UDim2.fromOffset(650, 22), TextSize = 15, TextTransparency = 0.25, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Best: Visual 41" })
	chevron(box, BW - 26, 108)
	local s, sbox = listRow(l, "Sign", BW - 12, 80, CREAM)
	s.LayoutOrder = 999
	s.Shadow.Visible = false
	sbox.UIStroke.Transparency = 0.45
	iconBox(sbox, "Box", 16, 14, 50, BLUE, "pen")
	text(sbox, "Title", { Position = UDim2.fromOffset(82, 0), Size = UDim2.fromOffset(300, 80), FontFace = HEAD, TextSize = 20, Text = "SIGN A TRAINEE" })
	text(sbox, "Sub", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(BW - 60, 0), Size = UDim2.fromOffset(500, 80), TextSize = 16, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Right, Text = "from your binder · 1 slot free" })
	chevron(sbox, BW - 26, 80)
end

-- an idol's profile (board 130f): Body (Photo, Where, Sub, MarkTitle, MarkValue, Mark, MarkNote,
-- SkillsTitle, Stats.Vocal–Charm (Label, Bar, Value), WellTitle, Well.Health / Happy, Note, Train,
-- Rest, Move, ActHint, Release)
local function idol(root: Frame)
	local _, _, body = sheet(root, "Idol", PINK, "KARINA", "Trainee · best at Visual")
	Photocard.Build(body, "Photo", 165, 220).Position = UDim2.fromOffset(12, 0)
	pill(body, "Where", 95, 232, 30, MINT, "PRACTICE ROOM", 14, Vector2.new(0.5, 0))
	text(body, "Sub", { Position = UDim2.fromOffset(0, 272), Size = UDim2.fromOffset(190, 64), TextSize = 15, TextWrapped = true, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
	local R, W = 214, 500
	text(body, "MarkTitle", { Position = UDim2.fromOffset(R, 0), Size = UDim2.fromOffset(300, 26), FontFace = HEAD, TextSize = 18, Text = "DEBUT MARK" })
	text(body, "MarkValue", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(R + W, 0), Size = UDim2.fromOffset(200, 26), FontFace = HEAD, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, Text = "34 / 100" })
	meterBar(body, "Mark", R, 30, W, 24, YELLOW)
	text(body, "MarkNote", { Position = UDim2.fromOffset(R, 60), Size = UDim2.fromOffset(W, 22), TextSize = 15, TextTransparency = 0.15, TextTruncate = Enum.TextTruncate.AtEnd, RichText = true, Text = "" })
	local function meters(name: string, y: number, rows: { { any } })
		local f = new("Frame", { Name = name, Position = UDim2.fromOffset(R, y), Size = UDim2.fromOffset(W, #rows * 32), BackgroundTransparency = 1 }, body)
		for i, m in rows do
			local rw = new("Frame", { Name = m[1], Position = UDim2.fromOffset(0, (i - 1) * 32), Size = UDim2.fromOffset(W, 24), BackgroundTransparency = 1 }, f)
			text(rw, "Label", { Size = UDim2.fromOffset(96, 24), FontFace = HEAD, TextSize = 15, Text = string.upper(m[1]) })
			meterBar(rw, "Bar", 100, 2, W - 100 - 62, 20, m[2])
			text(rw, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(56, 24), FontFace = HEAD, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, Text = "0" })
		end
	end
	text(body, "SkillsTitle", { Position = UDim2.fromOffset(R, 94), Size = UDim2.fromOffset(300, 24), FontFace = HEAD, TextSize = 18, Text = "SKILLS" })
	meters("Stats", 124, { { "Vocal", BLUE }, { "Dance", MINT }, { "Visual", YELLOW }, { "Charm", PINK } })
	text(body, "WellTitle", { Position = UDim2.fromOffset(R, 262), Size = UDim2.fromOffset(300, 24), FontFace = HEAD, TextSize = 18, Text = "WELLBEING" })
	meters("Well", 292, { { "Health", MINT }, { "Happy", PINK } })
	text(body, "Note", { Position = UDim2.fromOffset(R, 362), Size = UDim2.fromOffset(W, 44), TextSize = 15, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, Text = "" })
	local A, AW = 744, 416
	for i, b in { { "Train", "TRAIN", MINT }, { "Rest", "REST", PINK }, { "Move", "MOVE ROOM", CREAM } } do
		button(body, b[1], A + AW / 2, 34 + (i - 1) * 78, AW, 62, 14, b[3], b[2], 20, 4)
	end
	text(body, "ActHint", { Position = UDim2.fromOffset(A, 246), Size = UDim2.fromOffset(AW, 60), TextSize = 14, TextWrapped = true, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Text = "TRAIN and REST each use 1 action this week. Moving rooms is free." })
	local rel = button(body, "Release", A + AW / 2, 378, 240, 44, 12, CREAM, "RELEASE CONTRACT", 14, 2)
	rel.Label.TextColor3 = C("C0392B")
end

-- Activities (boards 130g, 130h): Header.Extra (Left, Dots.Dot1–3); Body.List.Row1–8 (Box (Box.Icon,
-- Title, Line, Who, Chevron, Lock, Fade)); Body.Who (step 2: PickTitle, PickNote, Idols (Row
-- template: Box (Card, Who, Line, Mark.Label)), NoIdols, StatTitle, Stats.Vocal–Charm, Note, Book)
Build.ACT_ROWS = 8
Build.ACT_ICONS = { Train = "dumbbell", Rest = "moon", Promote = "megaphone", Radio = "radio", FanMeet = "heart", Interview = "mic", Variety = "tv", Rehearsal = "notes" }

local function activities(root: Frame)
	local _, panel, body = sheet(root, "Activities", BLUE, "ACTIVITIES", "Each one uses 1 action. It happens when you press NEXT WEEK.")
	local extra = panel.Header.Extra
	text(extra, "Left", { Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 15, Text = "3 LEFT", LayoutOrder = 1 })
	local dots = row(extra, "Dots", 0, 0, 90, 28, 6)
	dots.LayoutOrder = 2
	for i = 1, 3 do
		rect(dots, "Dot" .. i, 0, 0, 26, 26, YELLOW, 13, 3).LayoutOrder = i
	end
	-- (two columns of four)
	local l = new("Frame", { Name = "List", Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1 }, body)
	local RW = (BW - 3 - 16) // 2
	for i = 1, Build.ACT_ROWS do
		local r, box = listRow(l, "Row" .. i, RW, 90)
		r.Position = UDim2.fromOffset(((i - 1) // 4) * (RW + 19), ((i - 1) % 4) * 101)
		iconBox(box, "Box", 14, 16, 56, BLUE, "dumbbell")
		text(box, "Title", { Position = UDim2.fromOffset(84, 12), Size = UDim2.fromOffset(300, 30), FontFace = HEAD, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, Text = "TRAIN" })
		text(box, "Line", { Position = UDim2.fromOffset(84, 48), Size = UDim2.fromOffset(RW - 84 - 150, 26), TextSize = 16, TextTransparency = 0.15, TextTruncate = Enum.TextTruncate.AtEnd, Text = "+12 to one skill · −5 Health" })
		pill(box, "Who", RW - 40, 30, 30, WHITE, "1 IDOL", 14, Vector2.new(1, 0))
		chevron(box, RW - 12, 90)
		fade(box, 16)
		lockTag(box, RW - 12, 30, "AFTER DEBUT")
	end

	-- (step 2: who on the left, the skill and BOOK on the right)
	local who = new("Frame", { Name = "Who", Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1, Visible = false }, body)
	local LW = 700
	text(who, "PickTitle", { Size = UDim2.fromOffset(460, 26), FontFace = HEAD, TextSize = 18, Text = "1 · WHO TRAINS?" })
	text(who, "PickNote", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(LW, 2), Size = UDim2.fromOffset(240, 24), TextSize = 15, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Right, Text = "Pick 1" })
	local il = list(who, "Idols", 0, 32, LW, BH - 32, 10, { 0, 6, 6, 0 })
	local r, box = listRow(il, "Row", LW - 12, 92)
	r.Visible = false
	Photocard.Build(box, "Card", 54, 72).Position = UDim2.fromOffset(16, 10)
	text(box, "Who", { Position = UDim2.fromOffset(86, 14), Size = UDim2.fromOffset(520, 30), FontFace = HEAD, TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd, Text = "KARINA" })
	text(box, "Line", { Position = UDim2.fromOffset(86, 50), Size = UDim2.fromOffset(520, 24), TextSize = 16, TextTransparency = 0.15, TextTruncate = Enum.TextTruncate.AtEnd, RichText = true, Text = "Health 82" })
	local mark = circle(box, "Mark", LW - 12 - 18 - 17, 46, 34, WHITE, 3)
	text(mark, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = "✓" })
	text(who, "NoIdols", { Position = UDim2.fromOffset(0, 60), Size = UDim2.fromOffset(LW, 60), TextSize = 18, TextWrapped = true, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Text = "Everyone's busy or out this week.", Visible = false })
	local R, RW2 = LW + 24, BW - LW - 24
	text(who, "StatTitle", { Position = UDim2.fromOffset(R, 0), Size = UDim2.fromOffset(RW2, 26), FontFace = HEAD, TextSize = 18, Text = "2 · WHICH SKILL?" })
	local stats = new("Frame", { Name = "Stats", Position = UDim2.fromOffset(R, 32), Size = UDim2.fromOffset(RW2, 140), BackgroundTransparency = 1 }, who)
	local bw = (RW2 - 12) / 2
	for i, st in { "Vocal", "Dance", "Visual", "Charm" } do
		button(stats, st, ((i - 1) % 2) * (bw + 12) + bw / 2, ((i - 1) // 2) * 70 + 32, bw, 58, 14, CREAM, string.upper(st), 18, 4)
	end
	text(who, "Note", { Position = UDim2.fromOffset(R, 186), Size = UDim2.fromOffset(RW2, 60), TextSize = 15, TextTransparency = 0.2, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
	local book = button(who, "Book", R + RW2 / 2, BH - 38, RW2, 70, 16, YELLOW, "BOOK", 24, 5)
	book.UIStroke.Thickness = 4
end

-- Rooms (board 130i): Header.Extra (Owned, Idle); Body.List.Room1–9 (Box (Box.Icon, Title, Line,
-- Faces (Slot1–3, More), Action (Coin, Label), Lock, Fade))
local function rooms(root: Frame)
	local _, panel, body = sheet(root, "Rooms", MINT, "ROOMS", "Rooms train idols every week on their own. No actions used.")
	rowPill(panel.Header.Extra, "Owned", 1, 32, WHITE, "1 OF 9 OWNED", 14)
	iconPill(panel.Header.Extra, "Idle", 0, 0, 32, PINK, "warn", "1 IDLE", 14).LayoutOrder = 2
	local l = list(body, "List", 0, 0, BW, BH, 10, { 0, 6, 6, 0 })
	local W = BW - 12
	for i = 1, 9 do
		local r, box = listRow(l, "Room" .. i, W, 84)
		r.LayoutOrder = i
		iconBox(box, "Box", 14, 15, 52, MINT, "shoe")
		text(box, "Title", { Position = UDim2.fromOffset(82, 12), Size = UDim2.fromOffset(540, 28), FontFace = HEAD, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, Text = "PRACTICE ROOM · LV 1" })
		text(box, "Line", { Position = UDim2.fromOffset(82, 46), Size = UDim2.fromOffset(540, 24), TextSize = 16, TextTransparency = 0.15, TextTruncate = Enum.TextTruncate.AtEnd, Text = "+6 Dance a week each · 3 of 3 places" })
		local faces = row(box, "Faces", W - 230 - 172, 19, 160, 46, 6)
		faces.UIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		for f = 1, 3 do
			Photocard.Build(faces, "Slot" .. f, 34, 46).LayoutOrder = f
		end
		text(faces, "More", { Size = UDim2.fromOffset(0, 46), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 14, Text = "+2", LayoutOrder = 4 })
		local a = button(box, "Action", W - 16 - 100, 42, 200, 52, 14, YELLOW, "UNLOCK 8,000", 16, 4)
		coined(a)
		fade(box, 16)
		lockTag(box, W - 16, 27, "INDIE RANK")
	end
end

-- one room (board 130i, opened): Header.Extra.Level; Body (SlotsTitle, Slots.Slot1–8 (Card,
-- Caption, Empty, Drop), Effect.Label, Upgrade (Coin, Label), Clear, UpgradeNote, Assign (Title,
-- Sort, List (Row template: Body, Card, Top (Who, Where), Stats, Go, Note, Fade), Foot))
local function room(root: Frame)
	local _, panel, body = sheet(root, "Room", MINT, "PRACTICE ROOM", "+6 Dance a week each · automatic, no actions")
	rowPill(panel.Header.Extra, "Level", 1, 32, WHITE, "LV 1", 15)
	text(body, "SlotsTitle", { Size = UDim2.fromOffset(420, 24), FontFace = HEAD, TextSize = 17, Text = "IN THIS ROOM · 0 OF 3" })
	local slots = new("Frame", { Name = "Slots", Position = UDim2.fromOffset(0, 32), Size = UDim2.fromOffset(420, 290), BackgroundTransparency = 1 }, body)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(92, 138), CellPadding = UDim2.fromOffset(17, 12), SortOrder = Enum.SortOrder.LayoutOrder }, slots)
	for i = 1, 8 do
		local sl = captioned(slots, "Slot" .. i, 92, 120, 18)
		sl.LayoutOrder = i
		sl.Caption.TextSize = 14
		empty(sl, "Empty", 0, 0, 92, 120, "+", 22)
		local x = rect(sl, "Drop", 68, -6, 30, 30, RED, 9, 2.5, "TextButton")
		x.ZIndex = 5
		text(x, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 13, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "✕", ZIndex = 5 })
	end
	local effect = rect(body, "Effect", 0, 336, 420, 64, C("E5F4E4"), 12, 3)
	text(effect, "Label", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0), TextSize = 15, TextWrapped = true, Text = "" })
	-- (the middle: upgrade and empty the room)
	local M, MW = 444, 272
	local up = button(body, "Upgrade", M + MW / 2, 30, MW, 58, 14, YELLOW, "UPGRADE · 5,000", 16, 4)
	coined(up)
	button(body, "Clear", M + MW / 2, 100, MW, 46, 14, CREAM, "EVERYONE OUT", 15, 3)
	text(body, "UpgradeNote", { Position = UDim2.fromOffset(M, 136), Size = UDim2.fromOffset(MW, 100), TextSize = 14, TextWrapped = true, TextTransparency = 0.25, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })

	local a = rect(body, "Assign", 740, 0, 420, BH, C("FFF8E4"), 16, 3)
	text(a, "Title", { Position = UDim2.fromOffset(16, 14), Size = UDim2.fromOffset(250, 24), FontFace = HEAD, TextSize = 17, Text = "WHO GOES IN?" })
	pill(a, "Sort", 404, 12, 28, WHITE, "SORT: DANCE", 13, Vector2.new(1, 0))
	local rows = list(a, "List", 6, 48, 408, BH - 48 - 44, 8, { 3, 6, 6, 3 })
	local r = new("Frame", { Name = "Row", Size = UDim2.fromOffset(396, 80), BackgroundTransparency = 1, Visible = false }, rows)
	drop(r, "Body", 0, 0, 393, 77, 12, 3)
	rect(r, "Body", 0, 0, 393, 77, WHITE, 12, 3)
	Photocard.Build(r, "Card", 40, 54).Position = UDim2.fromOffset(12, 11)
	local top = row(r, "Top", 62, 10, 220, 26, 6)
	text(top, "Who", { Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 16, Text = "Name", LayoutOrder = 1 })
	pill(top, "Where", 0, 0, 24, PINK, "IDLE", 12).LayoutOrder = 2
	text(r, "Stats", { Position = UDim2.fromOffset(62, 42), Size = UDim2.fromOffset(222, 22), TextSize = 13, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
	button(r, "Go", 393 - 14 - 48, 38, 96, 42, 12, YELLOW, "PUT IN", 14, 3)
	text(r, "Note", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(380, 28), Size = UDim2.fromOffset(100, 20), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Text = "rest first", Visible = false })
	local f = new("Frame", { Name = "Fade", Size = UDim2.fromOffset(393, 77), BackgroundColor3 = CREAM, BackgroundTransparency = 0.5, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, r)
	corner(f, 12)
	text(a, "Foot", { Position = UDim2.fromOffset(16, BH - 42), Size = UDim2.fromOffset(388, 36), TextSize = 13, TextWrapped = true, TextTransparency = 0.25, Text = "" })
end

-- Debut a group (board 130j): Body (Steps.Step1–4, Pick (Intro, List (Row template: Box (Card, Who,
-- MarkLabel, Bar, Tag, Check.Label, Fade)), Empty, Cost, Next), Form (GroupTitle, GroupBox,
-- FandomTitle, FandomBox, LogoTitle, LogoBox (Logo, Label), LineupTitle, Lineup (Member template:
-- Card, Caption), Cost, Go))
local function debut(root: Frame)
	local _, _, body = sheet(root, "Debut", LILAC, "DEBUT A GROUP", "Groups 0 / 1 · your first debut")
	local steps = row(body, "Steps", 0, 0, BW, 34, 10)
	for i, t in { "1 · PICK 3+", "2 · NAME", "3 · LOGO", "4 · SHOWCASE" } do
		rowPill(steps, "Step" .. i, i, 34, if i == 1 then YELLOW else WHITE, t, 15)
	end
	local H = BH - 46

	local pick = new("Frame", { Name = "Pick", Position = UDim2.fromOffset(0, 46), Size = UDim2.fromOffset(BW, H), BackgroundTransparency = 1 }, body)
	text(pick, "Intro", { Size = UDim2.fromOffset(BW, 26), TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Pick who debuts together. Everyone you pick must be at their debut mark." })
	local l = list(pick, "List", 0, 34, BW, H - 34 - 86, 10, { 0, 6, 6, 0 })
	local W = BW - 12
	local r, box = listRow(l, "Row", W, 84)
	r.Visible = false
	Photocard.Build(box, "Card", 48, 64).Position = UDim2.fromOffset(16, 10)
	text(box, "Who", { Position = UDim2.fromOffset(80, 0), Size = UDim2.fromOffset(280, 84), FontFace = HEAD, TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd, Text = "KARINA" })
	text(box, "MarkLabel", { Position = UDim2.fromOffset(380, 14), Size = UDim2.fromOffset(500, 22), FontFace = HEAD, TextSize = 15, Text = "DEBUT MARK 100%" })
	meterBar(box, "Bar", 380, 42, 500, 18, MINT)
	pill(box, "Tag", W - 70, 27, 30, MINT, "READY", 14, Vector2.new(1, 0))
	local check = circle(box, "Check", W - 18 - 17, 42, 34, WHITE, 3)
	text(check, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = "✓" })
	fade(box, 16)
	text(pick, "Empty", { Position = UDim2.fromOffset(0, 60), Size = UDim2.fromOffset(BW, 60), TextSize = 18, TextWrapped = true, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Text = "Sign some trainees first.", Visible = false })
	text(pick, "Cost", { Position = UDim2.fromOffset(0, H - 76), Size = UDim2.fromOffset(700, 76), TextSize = 17, TextWrapped = true, RichText = true, TextYAlignment = Enum.TextYAlignment.Center, Text = "Showcase costs <b>5,000</b>. You get +15 Hype and +100 fans." })
	local nextB = button(pick, "Next", BW - 162, H - 38, 320, 70, 16, YELLOW, "NEXT: NAME IT", 22, 5)
	nextB.UIStroke.Thickness = 4

	-- (names on the left, the logo in the middle, the line-up on the right; cost and DEBUT! below)
	local form = new("Frame", { Name = "Form", Position = UDim2.fromOffset(0, 46), Size = UDim2.fromOffset(BW, H), BackgroundTransparency = 1, Visible = false }, body)
	local function field(name: string, y: number, label: string, placeholder: string)
		text(form, name .. "Title", { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(360, 24), FontFace = HEAD, TextSize = 17, Text = label })
		local b = textbox(form, name .. "Box", 0, y + 28, 360, placeholder)
		b.Size = UDim2.fromOffset(360, 54)
		b.TextSize = 22
		b.UIStroke.Thickness = 4
	end
	field("Group", 0, "GROUP NAME", "Your group's name")
	field("Fandom", 96, "FANDOM NAME", "What the fans are called")
	text(form, "LogoTitle", { Position = UDim2.fromOffset(384, 0), Size = UDim2.fromOffset(360, 24), FontFace = HEAD, TextSize = 17, Text = "LOGO" })
	local lbox = rect(form, "LogoBox", 384, 28, 360, 150, WHITE, 14, 4, "TextButton")
	LogoRenderer.Build(lbox, "Logo", 112, { Mark = true }).Position = UDim2.fromOffset(16, 19)
	text(lbox, "Label", { Position = UDim2.fromOffset(144, 0), Size = UDim2.fromOffset(200, 150), FontFace = HEAD, TextSize = 16, TextWrapped = true, Text = "TAP TO DESIGN THE LOGO" })
	text(form, "LineupTitle", { Position = UDim2.fromOffset(768, 0), Size = UDim2.fromOffset(392, 24), FontFace = HEAD, TextSize = 17, Text = "LINE-UP" })
	local lineup = list(form, "Lineup", 768, 28, 392, 150, 12, { 0, 0, 6, 0 }, true)
	local member = captioned(lineup, "Member", 84, 112, 22)
	member.Caption.TextSize = 13
	member.Visible = false
	text(form, "Cost", { Position = UDim2.fromOffset(0, H - 76), Size = UDim2.fromOffset(700, 76), TextSize = 17, TextWrapped = true, RichText = true, Text = "" })
	local go = button(form, "Go", BW - 162, H - 38, 320, 70, 16, YELLOW, "DEBUT!", 24, 5)
	go.UIStroke.Thickness = 4
end

-- the AGENCY sheet's MONEY tab (board 130n)
local function agencyMoney(parent: Instance)
	local m = new("Frame", { Name = "Money", Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1, Visible = false }, parent)
	-- (left: the budget, the amount and INVEST / WITHDRAW)
	local A = 370
	drop(m, "Budget", 0, 0, A, 140, 16, 5)
	local bud = rect(m, "Budget", 0, 0, A, 140, C("FFF1B8"), 16, 3)
	text(bud, "Label", { Position = UDim2.fromOffset(18, 12), Size = UDim2.fromOffset(330, 22), FontFace = HEAD, TextSize = 15, Text = "AGENCY BUDGET" })
	icon_(bud, "Coin", 36, 62, 34, "coin")
	text(bud, "Value", { Position = UDim2.fromOffset(60, 38), Size = UDim2.fromOffset(300, 48), FontFace = HEAD, TextSize = 40, Text = "10,000" })
	text(bud, "Delta", { Position = UDim2.fromOffset(18, 88), Size = UDim2.fromOffset(330, 22), TextSize = 16, Text = "+0 last week" })
	text(bud, "Coins", { Position = UDim2.fromOffset(18, 110), Size = UDim2.fromOffset(330, 20), TextSize = 14, TextTransparency = 0.25, Text = "Your coins · 0" })
	text(m, "AmountTitle", { Position = UDim2.fromOffset(0, 154), Size = UDim2.fromOffset(A, 22), FontFace = HEAD, TextSize = 14, Text = "AMOUNT" })
	for i = 1, 4 do
		local amount = Constants.MONEY.AMOUNTS[i]
		local c = chip(m, "Amount" .. i, (i - 1) * 94, 180, 86, if i == 1 then YELLOW else WHITE, if amount then `{amount // 1000}K` else "MAX")
		c.Size = UDim2.fromOffset(86, 36)
		c.Label.FontFace = HEAD
	end
	button(m, "Invest", 90, 256, 180, 56, 14, MINT, "INVEST", 18)
	button(m, "Withdraw", A - 90, 256, 180, 56, 14, PINK, "WITHDRAW", 18)
	text(m, "Status", { Position = UDim2.fromOffset(0, 296), Size = UDim2.fromOffset(A, 22), FontFace = HEAD, TextSize = 14, TextTruncate = Enum.TextTruncate.AtEnd, Text = "No profit to withdraw yet." })
	text(m, "Rule", { Position = UDim2.fromOffset(0, 324), Size = UDim2.fromOffset(A, 60), TextSize = 14, TextTransparency = 0.2, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Withdraw only profit above your start budget and what you invested, minus a 20% fee, up to 5,000 a week." })
	text(m, "Invested", { Position = UDim2.fromOffset(0, 384), Size = UDim2.fromOffset(A, 22), TextSize = 14, TextTransparency = 0.25, Text = "Invested so far · 0" })

	-- (middle: payday and the ledger)
	local B, BWd = 394, 360
	local _, pd = listRow(m, "Payday", BWd - 3, 78)
	pd.Parent.Position = UDim2.fromOffset(B, 0)
	iconBox(pd, "Box", 12, 13, 52, SAND, "money")
	text(pd, "Title", { Position = UDim2.fromOffset(78, 12), Size = UDim2.fromOffset(190, 26), FontFace = HEAD, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Text = "PAYDAY IN 3 WEEKS" })
	text(pd, "Sub", { Position = UDim2.fromOffset(78, 40), Size = UDim2.fromOffset(190, 22), TextSize = 14, TextTransparency = 0.25, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Week 8 · 3 idols × 90" })
	pill(pd, "Value", BWd - 15, 24, 30, C("FFC9C4"), "−270", 15, Vector2.new(1, 0))
	text(m, "LedgerTitle", { Position = UDim2.fromOffset(B, 96), Size = UDim2.fromOffset(200, 26), FontFace = HEAD, TextSize = 15, Text = "LAST WEEK" })
	pill(m, "Net", B + BWd, 94, 28, MINT, "NET +0", 13, Vector2.new(1, 0))
	local l = list(m, "Ledger", B, 130, BWd, BH - 130, 6, { 0, 4, 4, 0 })
	local e = rect(l, "Entry", 0, 0, BWd - 12, 40, WHITE, 10, 2)
	e.Visible = false
	text(e, "Label", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(BWd - 130, 40), TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Fan meet · Jimin" })
	text(e, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(BWd - 24, 0), Size = UDim2.fromOffset(100, 40), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = "+1,200" })
	text(m, "NoLedger", { Position = UDim2.fromOffset(B, 136), Size = UDim2.fromOffset(BWd, 60), TextSize = 15, TextTransparency = 0.3, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Visible = false, Text = "No money has moved yet. Activities, rooms and payday show up here." })

	-- (right: the last 5 weeks)
	local R, RW = 778, BW - 778
	text(m, "ChartTitle", { Position = UDim2.fromOffset(R, 0), Size = UDim2.fromOffset(RW, 22), FontFace = HEAD, TextSize = 15, Text = "BUDGET · LAST 5 WEEKS" })
	local chart = rect(m, "Chart", R, 28, RW, 250, WHITE, 14, 3)
	local step = (RW - 24) / 5
	for i = 1, 5 do
		local x = 12 + (i - 1) * step + (step - 52) / 2
		local b = rect(chart, "Bar" .. i, x, 206, 52, 100, LILAC, 8, 3)
		b.AnchorPoint = Vector2.new(0, 1)
		text(b, "Value", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -4), Size = UDim2.fromOffset(72, 20), FontFace = HEAD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "10K" })
		text(chart, "Week" .. i, { Position = UDim2.fromOffset(x - 10, 212), Size = UDim2.fromOffset(72, 22), FontFace = HEAD, TextSize = 13, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Text = `WK {i}` })
	end
end

-- the AGENCY sheet's GROUPS tab (board 130o): the group's card (or a debut card), then the next slot
local function agencyGroups(parent: Instance)
	local g = new("Frame", { Name = "Groups", Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1, Visible = false }, parent)
	drop(g, "Group", 0, 0, 424, 300, 18, 5)
	local card = rect(g, "Group", 0, 0, 424, 300, C("EDE7FF"), 18, 3)
	local holder = new("Frame", { Name = "LogoHolder", Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(84, 84), BackgroundTransparency = 1 }, card)
	LogoRenderer.Build(holder, "Logo", 84, { Mark = true })
	text(card, "Title", { Position = UDim2.fromOffset(114, 16), Size = UDim2.fromOffset(294, 32), FontFace = HEAD, TextSize = 26, TextTruncate = Enum.TextTruncate.AtEnd, Text = "NOVA" })
	text(card, "Sub", { Position = UDim2.fromOffset(114, 50), Size = UDim2.fromOffset(294, 22), TextSize = 15, TextTransparency = 0.2, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Fandom · STARLIGHTS" })
	pill(card, "Status", 114, 76, 26, MINT, "ACTIVE", 13)
	local mem = row(card, "Members", 16, 114, 392, 72, 4)
	for i = 1, Constants.GROUP.Max do
		local pc = Photocard.Build(mem, "Member" .. i, 52, 70)
		pc.LayoutOrder = i
	end
	text(card, "PopLabel", { Position = UDim2.fromOffset(16, 196), Size = UDim2.fromOffset(392, 20), FontFace = HEAD, TextSize = 14, Text = "POPULARITY" })
	meterBar(card, "Pop", 16, 220, 392, 18, PINK)
	text(card, "Debut", { Position = UDim2.fromOffset(16, 250), Size = UDim2.fromOffset(250, 36), TextSize = 14, TextTransparency = 0.2, TextWrapped = true, Text = "Debuted week 5 · 3 of 7" })
	button(card, "Open", 346, 266, 124, 44, 12, YELLOW, "OPEN ›", 16)

	local dc = rect(g, "DebutCard", 0, 0, 424, 300, CREAM, 18, 3)
	dc.UIStroke.Transparency = 0.45
	icon_(dc, "Icon", 212, 76, 70, "group")
	text(dc, "Title", { Position = UDim2.fromOffset(0, 124), Size = UDim2.fromOffset(424, 30), FontFace = HEAD, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Text = "DEBUT A GROUP" })
	text(dc, "Sub", { Position = UDim2.fromOffset(20, 158), Size = UDim2.fromOffset(384, 22), TextSize = 15, TextTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "2 trainees at their debut mark" })
	button(dc, "Go", 212, 238, 240, 54, 14, YELLOW, "PICK THE LINEUP", 16)

	local nx = rect(g, "Next", 448, 0, 424, 300, CREAM, 18, 3)
	nx.UIStroke.Transparency = 0.55
	icon_(nx, "Icon", 212, 96, 60, "lock")
	text(nx, "Title", { Position = UDim2.fromOffset(0, 140), Size = UDim2.fromOffset(424, 30), FontFace = HEAD, TextSize = 22, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Text = "2ND GROUP" })
	text(nx, "Sub", { Position = UDim2.fromOffset(30, 174), Size = UDim2.fromOffset(364, 44), TextSize = 15, TextTransparency = 0.35, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Text = "More groups are coming in a later update." })
end

-- the agency (boards 130k, 130n, 130o): Header.Extra (TabOverview, TabMoney, TabGroups); Body:
--   Overview (LogoButton.Logo, Edit, AgencyName, Where, GoalsRow / GroupRow / DiaryRow / MoneyRow
--     (Box (Box.Icon, Title, Sub, Chevron, Lock, Fade)), RankTitle, RankFans, RankBar, Rank1–7
--     (Name, Fans, Line))
--   Money (Budget (Label, Coin, Value, Delta, Coins), AmountTitle, Amount1–4 (Label), Invest,
--     Withdraw, Rule, Status, Payday (Box, Title, Sub, Value), Invested, ChartTitle, Chart (Bar1–5
--     (Value), Week1–5), LedgerTitle, Net, Ledger (Entry template: Label, Value), NoLedger)
--   Groups (Group (LogoHolder.Logo, Title, Sub, Status, Members.Member1–7, PopLabel, Pop, Debut,
--     Open), DebutCard (Icon, Title, Sub, Go), Next (Icon, Title, Sub))
local function agencyPage(root: Frame)
	local _, panel, sheetBody = sheet(root, "Agency", YELLOW, "AGENCY", "Your company: rank, goals and money.")
	headerTab(panel.Header.Extra, "TabOverview", 1, CREAM, "OVERVIEW")
	headerTab(panel.Header.Extra, "TabMoney", 2, SAND, "MONEY")
	headerTab(panel.Header.Extra, "TabGroups", 3, SAND, "GROUPS")
	local body = new("Frame", { Name = "Overview", Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1 }, sheetBody)
	-- (left: the agency's card; middle: goals, group, diary, money; right: the rank ladder)
	drop(body, "IdCard", 0, 0, 290, BH - 4, 16, 4)
	rect(body, "IdCard", 0, 0, 290, BH - 4, WHITE, 16, 3)
	local lb = new("TextButton", { Name = "LogoButton", Position = UDim2.fromOffset(80, 24), Size = UDim2.fromOffset(130, 130), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, body)
	LogoRenderer.Build(lb, "Logo", 130, { Mark = true })
	local edit = button(body, "Edit", 80 + 130, 142, 46, 46, 12, CREAM, "", 18, 3)
	icon_(edit, "Icon", 23, 23, 30, "pen")
	local name = text(body, "AgencyName", { Position = UDim2.fromOffset(12, 178), Size = UDim2.fromOffset(266, 30), FontFace = HEAD, TextSize = 22, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "WRATH ENTERTAINMENT" })
	new("UITextSizeConstraint", { MaxTextSize = 22 }, name)
	text(body, "Where", { Position = UDim2.fromOffset(12, 212), Size = UDim2.fromOffset(266, 22), TextSize = 16, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Center, Text = "Basement studio · Mapo" })
	for i, rw in { { "GoalsRow", "GOALS", C("FFF1B8"), "target" }, { "GroupRow", "YOUR GROUP", C("EDE7FF"), "group" }, { "DiaryRow", "DIARY", BLUE, "book" }, { "MoneyRow", "MONEY", SAND, "money" } } do
		local r, box = listRow(body, rw[1], 397, 90)
		r.Position = UDim2.fromOffset(312, (i - 1) * 102)
		iconBox(box, "Box", 16, 16, 58, rw[3], rw[4])
		text(box, "Title", { Position = UDim2.fromOffset(90, 16), Size = UDim2.fromOffset(260, 28), FontFace = HEAD, TextSize = 20, TextTruncate = Enum.TextTruncate.AtEnd, Text = rw[2] })
		text(box, "Sub", { Position = UDim2.fromOffset(90, 48), Size = UDim2.fromOffset(270, 22), TextSize = 14, TextTransparency = 0.25, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
		chevron(box, 385, 90)
		fade(box, 16)
		lockTag(box, 385, 30, "WK 4")
	end
	local R, W = 732, BW - 732
	text(body, "RankTitle", { Position = UDim2.fromOffset(R, 0), Size = UDim2.fromOffset(280, 26), FontFace = HEAD, TextSize = 18, Text = "AGENCY RANK" })
	text(body, "RankFans", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(R + W, 0), Size = UDim2.fromOffset(260, 26), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = "FANS 0 / 10K" })
	meterBar(body, "RankBar", R, 32, W, 22, LILAC)
	for i = 1, #Constants.RANKS do
		local rk = rect(body, "Rank" .. i, R, 64 + (i - 1) * 49, W, 42, WHITE, 12, 3)
		text(rk, "Name", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(112, 42), FontFace = HEAD, TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Text = string.upper(Constants.RANKS[i].Name) })
		text(rk, "Fans", { Position = UDim2.fromOffset(128, 0), Size = UDim2.fromOffset(54, 42), FontFace = HEAD, TextSize = 14, Text = "0" })
		text(rk, "Line", { Position = UDim2.fromOffset(186, 0), Size = UDim2.fromOffset(W - 196, 42), TextSize = 14, TextTransparency = 0.2, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
	end
	agencyMoney(sheetBody)
	agencyGroups(sheetBody)
end

-- a group's page (board 130p): Header (Title, Sub); Body (Hero (LogoHolder.Logo, GroupName, Fandom,
-- Tags (Status, Debut), Members.Member1–7 (Card, Caption), Meters (Pop, Hype, Rep, Morale)),
-- Comeback / Single / Concert / Releases / Identity / Lineup (Box (Box.Icon, Title, Sub, Tag,
-- Chevron, Fade)))
Build.GROUP_TILES = {
	{ "Comeback", "COMEBACK", "Mini album · concept + title track", PINK_BG, "megaphone" },
	{ "Single", "SINGLE", "A quick release between comebacks", C("DDF2FB"), "notes" },
	{ "Concert", "CONCERT", "Needs 2 releases", C("FFF1B8"), "stage" },
	{ "Releases", "RELEASES", "The discography: every release", C("E5F4E4"), "book" },
	{ "Identity", "NAME & LOGO", "Redraw the group's logo", C("EDE7FF"), "pen" },
	{ "Lineup", "LINEUP", "Add trainees at their debut mark", SAND, "group" },
}

local function groupPage(root: Frame)
	local _, _, body = sheet(root, "Group", LILAC, "NOVA", "GROUP · 3 MEMBERS")
	local hero = rect(body, "Hero", 0, 0, BW, 220, C("EDE7FF"), 18, 3)
	local holder = new("Frame", { Name = "LogoHolder", Position = UDim2.fromOffset(18, 18), Size = UDim2.fromOffset(110, 110), BackgroundTransparency = 1 }, hero)
	LogoRenderer.Build(holder, "Logo", 110, { Mark = true })
	text(hero, "GroupName", { Position = UDim2.fromOffset(146, 16), Size = UDim2.fromOffset(420, 36), FontFace = HEAD, TextSize = 30, TextTruncate = Enum.TextTruncate.AtEnd, Text = "NOVA" })
	text(hero, "Fandom", { Position = UDim2.fromOffset(146, 54), Size = UDim2.fromOffset(420, 22), TextSize = 16, TextTransparency = 0.2, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Fandom · STARLIGHTS" })
	local tags = row(hero, "Tags", 146, 82, 420, 28, 8)
	rowPill(tags, "Status", 1, 28, MINT, "ACTIVE", 13)
	rowPill(tags, "Debut", 2, 28, WHITE, "DEBUT WK 5", 13)
	local mem = row(hero, "Members", 146, 124, 430, 96, 6)
	for i = 1, Constants.GROUP.Max do
		captioned(mem, "Member" .. i, 54, 72, 20).LayoutOrder = i
	end
	local meters = new("Frame", { Name = "Meters", Position = UDim2.fromOffset(BW - 420, 2), Size = UDim2.fromOffset(410, 208), BackgroundTransparency = 1 }, hero)
	for i, m in { { "Pop", "POPULARITY", PINK }, { "Hype", "HYPE", YELLOW }, { "Rep", "REPUTATION", BLUE }, { "Morale", "MORALE", MINT } } do
		meterRow(meters, m[1], 6 + (i - 1) * 52, 380, m[2], m[3])
	end
	for i, t in Build.GROUP_TILES do
		local TW = (BW - 3 - 5 * 12) // 6
		local r, box = listRow(body, t[1], TW, 168)
		r.Position = UDim2.fromOffset((i - 1) * (TW + 12), 236)
		iconBox(box, "Box", 14, 14, 52, t[4], t[5])
		text(box, "Title", { Position = UDim2.fromOffset(14, 80), Size = UDim2.fromOffset(TW - 28, 26), FontFace = HEAD, TextSize = 17, TextTruncate = Enum.TextTruncate.AtEnd, Text = t[2] })
		text(box, "Sub", { Position = UDim2.fromOffset(14, 108), Size = UDim2.fromOffset(TW - 28, 44), TextSize = 14, TextTransparency = 0.25, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = t[3] })
		local tag_ = pill(box, "Tag", TW - 12, 14, 28, WHITE, "SOON", 13, Vector2.new(1, 0))
		tag_.ZIndex = 4
		tag_.Label.ZIndex = 4
		chevron(box, TW - 10, 168).Visible = false
		fade(box, 16)
	end
end

-- a group's releases (board 130q): Header (Title, Sub); Body (List (Release template: Box (Cover
-- (Label), Title, Kind, Peak)), Empty (Icon, Title, Sub))
local function discography(root: Frame)
	local _, _, body = sheet(root, "Discography", BLUE, "DISCOGRAPHY", "NOVA · 0 RELEASES")
	local l = list(body, "List", 0, 0, BW, BH, 12, { 0, 6, 6, 0 })
	local r, box = listRow(l, "Release", BW - 12, 120)
	r.Visible = false
	local cover = rect(box, "Cover", 12, 12, 96, 96, PINK, 12, 3)
	text(cover, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "NEON HEART" })
	text(box, "Title", { Position = UDim2.fromOffset(128, 22), Size = UDim2.fromOffset(520, 30), FontFace = HEAD, TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd, Text = "NEON HEART" })
	text(box, "Kind", { Position = UDim2.fromOffset(128, 58), Size = UDim2.fromOffset(520, 24), TextSize = 16, TextTransparency = 0.2, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Mini album · 5 tracks" })
	pill(box, "Peak", BW - 32, 44, 32, YELLOW, "PEAK #4", 15, Vector2.new(1, 0))
	local empty_ = new("Frame", { Name = "Empty", Size = UDim2.fromOffset(BW, BH), BackgroundTransparency = 1 }, body)
	icon_(empty_, "Icon", BW / 2, 120, 110, "notes")
	text(empty_, "Title", { Position = UDim2.fromOffset(0, 192), Size = UDim2.fromOffset(BW, 34), FontFace = HEAD, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Center, Text = "NO RELEASES YET" })
	text(empty_, "Sub", { Position = UDim2.fromOffset(BW / 2 - 280, 234), Size = UDim2.fromOffset(560, 48), TextSize = 17, TextTransparency = 0.2, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Text = "Comebacks and singles land here once they're out. They arrive in a later update." })
end

-- [[ The pop-ups: something came up (board 130c) and the Monthly Evaluation (board 130d) ]]
-- Card: Scrim, Panel (Header (Icon, Left (Title, Week), Tag), Card, Body (Title, Story, Chips
--   (Health, Happy, Extra)), Option1–3 (Label, Sub, Price), Foot), Result (Card, Stamp (Stroke,
--   Label), Text, Effects.Effect1–9, Ok). Nothing closes it but an answer.
local function card(root: Frame)
	local p, panel = popup(root, "Card", 300, 96, 680, 528, 8)
	local s = strip(panel, 680, 68, PINK)
	icon_(s, "Icon", 34, 34, 32, "star")
	local left = row(s, "Left", 56, 0, 470, 68, 12)
	text(left, "Title", { Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 22, Text = "SOMETHING CAME UP", LayoutOrder = 1 })
	rowPill(left, "Week", 2, 30, WHITE, "WEEK 6", 14)
	pill(s, "Tag", 672 - 18, 19, 30, RED, "INJURY", 14, Vector2.new(1, 0)).Label.TextColor3 = CREAM

	Photocard.Build(panel, "Card", 96, 128).Position = UDim2.fromOffset(26, 92)
	local body = new("Frame", { Name = "Body", Position = UDim2.fromOffset(142, 90), Size = UDim2.fromOffset(512, 170), BackgroundTransparency = 1 }, panel)
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	text(body, "Title", { Size = UDim2.fromOffset(512, 0), AutomaticSize = Enum.AutomaticSize.Y, FontFace = HEAD, TextSize = 24, TextWrapped = true, Text = "KARINA WAS SCOUTED FOR AN AD", LayoutOrder = 1 })
	text(body, "Story", { Size = UDim2.fromOffset(512, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 17, TextWrapped = true, Text = "Story", LayoutOrder = 2 })
	local chips = row(body, "Chips", 0, 0, 512, 28, 8)
	chips.LayoutOrder = 3
	rowPill(chips, "Health", 1, 28, WHITE, "HEALTH 0", 13)
	rowPill(chips, "Happy", 2, 28, WHITE, "HAPPY 0", 13)
	rowPill(chips, "Extra", 3, 28, SAND, "", 13)
	for i = 1, 3 do
		local y = 272 + (i - 1) * 78
		drop(panel, "Option" .. i, 26, y, 628, 66, 14, 4)
		local o = rect(panel, "Option" .. i, 26, y, 628, 66, CREAM, 14, 4, "TextButton")
		text(o, "Label", { Position = UDim2.fromOffset(18, 9), Size = UDim2.fromOffset(470, 26), FontFace = HEAD, TextSize = 19, TextTruncate = Enum.TextTruncate.AtEnd, Text = "OPTION" })
		text(o, "Sub", { Position = UDim2.fromOffset(18, 37), Size = UDim2.fromOffset(470, 20), TextSize = 14, TextTransparency = 0.15, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
		pill(o, "Price", 610, 18, 30, WHITE, "free", 14, Vector2.new(1, 0))
	end
	text(panel, "Foot", { Position = UDim2.fromOffset(26, 504), Size = UDim2.fromOffset(628, 18), TextSize = 13, TextTransparency = 0.35, Text = "Answer to carry on. Odds lean on Health and your rooms." })

	-- the result (in the same place, once you pick)
	drop(p, "Result", 400, 180, 480, 360, 22, 7).Visible = false
	local res = rect(p, "Result", 400, 180, 480, 360, CREAM, 22, 4)
	res.Visible = false
	res.Active = true
	Photocard.Build(res, "Card", 96, 128).Position = UDim2.fromOffset(24, 22)
	local stamp = new("Frame", { Name = "Stamp", Position = UDim2.fromOffset(138, 26), Size = UDim2.fromOffset(318, 72), BackgroundTransparency = 1 }, res)
	corner(stamp, 10)
	new("UIStroke", { Name = "Stroke", Color = RED, Thickness = 4, BorderStrokePosition = Enum.BorderStrokePosition.Inner }, stamp)
	text(stamp, "Label", { Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 1, -8), FontFace = HEAD, TextSize = 26, TextColor3 = RED, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "OUT 4 WEEKS" })
	new("UITextSizeConstraint", { MaxTextSize = 26 }, stamp.Label)
	text(res, "Text", { Position = UDim2.fromOffset(138, 106), Size = UDim2.fromOffset(318, 88), TextSize = 16, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
	local effects = new("Frame", { Name = "Effects", Position = UDim2.fromOffset(24, 204), Size = UDim2.fromOffset(432, 66), BackgroundTransparency = 1 }, res)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Wraps = true, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, effects)
	for i = 1, 9 do
		rowPill(effects, "Effect" .. i, i, 28, PINK_BG, "", 14)
	end
	button(res, "Ok", 24 + 216, 360 - 24 - 29, 432, 58, 14, YELLOW, "OK", 20, 4)
end

-- Eval: Scrim, Panel (Header (Title, Week), Intro, List (Row template: Box (Card, Who, Verdict,
-- MarkLabel, Bar, Grade.Label)), Payday (Icon, Label, Value), Continue)
local function evaluation(root: Frame)
	local _, panel = popup(root, "Eval", 220, 40, 840, 640, 7)
	local s = strip(panel, 840, 76, YELLOW)
	text(s, "Title", { Position = UDim2.fromOffset(24, 0), Size = UDim2.fromOffset(560, 76), FontFace = HEAD, TextSize = 26, Text = "MONTHLY EVALUATION" })
	pill(s, "Week", 832 - 24, 23, 30, WHITE, "WEEK 4", 14, Vector2.new(1, 0))
	text(panel, "Intro", { Position = UDim2.fromOffset(24, 96), Size = UDim2.fromOffset(792, 26), TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Jae watched every trainee perform. Here's how they did:" })
	local l = list(panel, "List", 24, 132, 792, 330, 12, { 0, 6, 6, 0 })
	local r, box = listRow(l, "Row", 780, 96)
	r.Visible = false
	Photocard.Build(box, "Card", 54, 72).Position = UDim2.fromOffset(16, 12)
	text(box, "Who", { Position = UDim2.fromOffset(86, 14), Size = UDim2.fromOffset(210, 30), FontFace = HEAD, TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd, Text = "KARINA" })
	pill(box, "Verdict", 86, 52, 30, MINT, "READY TO DEBUT", 14)
	text(box, "MarkLabel", { Position = UDim2.fromOffset(320, 18), Size = UDim2.fromOffset(330, 22), FontFace = HEAD, TextSize = 15, Text = "DEBUT MARK 100%" })
	meterBar(box, "Bar", 320, 46, 330, 18, YELLOW)
	local grade = circle(box, "Grade", 780 - 18 - 35, 48, 70, MINT, 4)
	text(grade, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 36, TextXAlignment = Enum.TextXAlignment.Center, Text = "A" })
	local pay = new("Frame", { Name = "Payday", Position = UDim2.fromOffset(24, 474), Size = UDim2.fromOffset(792, 58), BackgroundTransparency = 1 }, panel)
	corner(pay, 14)
	new("UIStroke", { Color = INK, Thickness = 3, Transparency = 0.45, BorderStrokePosition = Enum.BorderStrokePosition.Inner }, pay)
	icon_(pay, "Icon", 31, 29, 30, "money")
	text(pay, "Label", { Position = UDim2.fromOffset(56, 0), Size = UDim2.fromOffset(560, 58), TextSize = 18, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Payday: salaries for 3 trainees" })
	pill(pay, "Value", 776, 14, 30, C("FFC9C4"), "−270", 16, Vector2.new(1, 0))
	local cont = button(panel, "Continue", 420, 640 - 24 - 35, 792, 70, 16, YELLOW, "CONTINUE", 26, 5)
	cont.UIStroke.Thickness = 4
end

-- [[ The goals screen (board 129n) ]]
-- Header.Left (Title, Tag), Chapter1–4 (Title, State (Label), Steps.Step1–4 (Icon, Label, Reward),
-- Summary; the controller sets each box's place and height), Unlocks (Title, Row1–6 (Dot, When,
-- What)), Note
Build.CHAPTER_W = 374

local function goals(root: Frame)
	local _, panel = modal(root, "Goals", 60, 92, 1160, 600, YELLOW, "GOALS")
	panel.Header.Left.Title.TextSize = 22
	pill(panel.Header.Left, "Tag", 0, 0, 22, WHITE, "ALWAYS ONE ACTIVE", 11).LayoutOrder = 2
	for c = 1, 4 do
		local box = rect(panel, "Chapter" .. c, 22 + ((c - 1) % 2) * 386, 84 + ((c - 1) // 2) * 210, Build.CHAPTER_W, 198, C("A7E9B8"), 14, 3)
		text(box, "Title", { Position = UDim2.fromOffset(15, 12), Size = UDim2.fromOffset(280, 20), FontFace = HEAD, TextSize = 14, Text = "CHAPTER 1 · DEBUT" })
		pill(box, "State", Build.CHAPTER_W - 15, 12, 22, YELLOW, "NOW", 10, Vector2.new(1, 0))
		local steps = new("Frame", { Name = "Steps", Position = UDim2.fromOffset(15, 42), Size = UDim2.fromOffset(Build.CHAPTER_W - 30, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, box)
		new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, steps)
		for s = 1, 4 do
			local st = rect(steps, "Step" .. s, 0, 0, Build.CHAPTER_W - 30, 30, WHITE, 10, 2.5)
			st.LayoutOrder = s
			text(st, "Icon", { Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(16, 30), TextSize = 11, Text = "○" })
			text(st, "Label", { Position = UDim2.fromOffset(34, 0), Size = UDim2.fromOffset(176, 30), TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Step" })
			text(st, "Reward", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(120, 30), TextSize = 9, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
		end
		text(box, "Summary", { Position = UDim2.fromOffset(15, 42), Size = UDim2.fromOffset(Build.CHAPTER_W - 30, 32), TextSize = 11, TextWrapped = true, TextTransparency = 0.25, TextYAlignment = Enum.TextYAlignment.Top, Text = "", Visible = false })
	end

	local u = rect(panel, "Unlocks", 806, 80, 332, 496, C("FFF8E4"), 16, 3)
	text(u, "Title", { Position = UDim2.fromOffset(17, 17), Size = UDim2.fromOffset(280, 18), FontFace = HEAD, TextSize = 14, Text = "WHAT UNLOCKS WHEN" })
	local col = column(u, "Rows", 17, 47, 298, 12)
	for i, e in AgencyGoals.UNLOCKS do
		local rw = new("Frame", { Name = "Row" .. i, Size = UDim2.fromOffset(298, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = i }, col)
		rect(rw, "Dot", 0, 2, 14, 14, WHITE, 7, 3)
		text(rw, "When", { Position = UDim2.fromOffset(24, 0), Size = UDim2.fromOffset(274, 16), FontFace = HEAD, TextSize = 12, Text = e.When })
		local what = text(rw, "What", { Position = UDim2.fromOffset(24, 18), Size = UDim2.fromOffset(274, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 10, TextWrapped = true, Text = e.What })
		new("UIPadding", { PaddingBottom = UDim.new(0, 0) }, what)
	end
	text(panel, "Note", { Position = UDim2.fromOffset(18, 600 - 14 - 16), Size = UDim2.fromOffset(700, 14), TextSize = 10, TextTransparency = 0.25, Text = "Locked tabs show what opens them, so nothing is a mystery." })
end

-- [[ The logo creator (board 129e) ]]

-- a small tag with a lock: Icon (a drawn lock), Label
local function locked(parent: Instance, x: number, y: number, label: string): Frame
	local t = new("Frame", { Name = "Lock", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = SAND, BorderSizePixel = 0, ZIndex = 3 }, parent)
	corner(t, 5)
	stroke(t, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, t)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, t)
	local icon = icon_(t, "Icon", 0, 0, 12, "lock")
	icon.AnchorPoint = Vector2.zero
	icon.ZIndex = 3
	icon.LayoutOrder = 1
	text(t, "Label", { Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, FontFace = HEAD, TextSize = 8, Text = label, ZIndex = 3, LayoutOrder = 2 })
	return t
end

-- a row of picker chips (name1…, from `first`), `labels` laid left to right from x
local function chips(parent: Instance, name: string, x: number, y: number, labels: { string }, widths: { number }, first: number?): Frame
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(470, 32), BackgroundTransparency = 1 }, parent)
	local at = 0
	for i, label in labels do
		chip(f, string.sub(name, 1, -2) .. (i - 1 + (first or 1)), at, 0, widths[i], WHITE, label)
		at += widths[i] + 8
	end
	return f
end

local function logoPage(root: Frame)
	local page, panel = modal(root, "Logo", 40, 58, 1200, 604, LILAC, "LOGO CREATOR")
	page.ZIndex = 6 -- (over the Debut page it can open from)
	panel.Header.Left.Title.TextSize = 22
	pill(panel.Header.Left, "For", 0, 0, 22, WHITE, "VIVID ENT. · AGENCY LOGO", 11).LayoutOrder = 2

	-- the preview (a wordmark may run nearly the stage's width), and how it looks in three spots
	local stage = rect(panel, "Stage", 24, 78, 380, 300, CREAM, 18, 3, "ImageLabel")
	stage.Image = CHECKER
	stage.ScaleType = Enum.ScaleType.Tile
	stage.TileSize = UDim2.fromOffset(48, 48)
	LogoRenderer.Build(stage, "Logo", 180, { Wide = 1.9 }).Position = UDim2.fromOffset(100, 60)
	-- the text's spacing, and where Icon + word puts its icon
	local tune = new("Frame", { Name = "Tune", Position = UDim2.fromOffset(24, 390), Size = UDim2.fromOffset(380, 72), BackgroundTransparency = 1 }, panel)
	for r, spec in { { "Spacings", "Spacing", AgencyLogo.SPACINGS, { 72, 60, 64, 72 } }, { "IconAts", "Icon", AgencyLogo.ICON_AT, { 60, 66 } } } do
		local f = chips(tune, spec[1], 0, (r - 1) * 38, spec[3], spec[4])
		f.Size = UDim2.fromOffset(380, 32)
		for _, c in f:GetChildren() do
			c.Position += UDim2.fromOffset(72, 1)
		end
		text(f, "Title", { Size = UDim2.fromOffset(70, 32), TextSize = 12, Text = spec[2] })
	end
	head(panel, "PreviewTitle", 24, 470, "PREVIEW", 11).TextTransparency = 0.3
	local spots = row(panel, "Spots", 24, 494, 330, 64, 10)
	-- (the captions under the spots, as on the board)
	for i, c in { { "TopBarCaption", 0, "top bar" }, { "AlbumCaption", 148, "album" }, { "StreetCaption", 222, "street screen" } } do
		text(panel, c[1], { Position = UDim2.fromOffset(24 + c[2], 562), Size = UDim2.fromOffset(120, 12), TextSize = 9, TextTransparency = 0.3, Text = c[3], LayoutOrder = i })
	end
	local bar = new("Frame", { Name = "TopBar", Size = UDim2.fromOffset(0, 48), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BorderSizePixel = 0, LayoutOrder = 1 }, spots)
	corner(bar, 12)
	stroke(bar, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 11), PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7) }, bar)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, bar)
	local m = LogoRenderer.Build(bar, "Logo", 34, { Mark = true })
	m.LayoutOrder = 1
	local name = text(bar, "Label", { Size = UDim2.fromOffset(80, 34), FontFace = HEAD, TextSize = 12, TextScaled = true, Text = "VIVID ENT.", LayoutOrder = 2 })
	new("UITextSizeConstraint", { MaxTextSize = 12 }, name) -- (a long name shrinks, so the spots keep their place)
	local album = rect(spots, "Album", 0, 0, 64, 64, WHITE, 8, 3)
	album.LayoutOrder = 2
	new("UIGradient", { Rotation = 45, Color = ColorSequence.new(PINK, BLUE) }, album)
	local a = LogoRenderer.Build(album, "Logo", 24, { Mark = true })
	a.Position = UDim2.fromOffset(34, 34)
	local street = rect(spots, "Street", 0, 0, 96, 64, C("17122E"), 8, 3)
	street.LayoutOrder = 3
	local s = LogoRenderer.Build(street, "Logo", 46, { Mark = true, Outline = "FBF7F0" })
	s.Position = UDim2.fromOffset(25, 9)

	-- the four styles, each drawn with the logo being made
	head(panel, "StyleTitle", 432, 76, "LOGO STYLE", 11).TextTransparency = 0.3
	local styles = new("Frame", { Name = "Styles", Position = UDim2.fromOffset(432, 96), Size = UDim2.fromOffset(470, 88), BackgroundTransparency = 1 }, panel)
	for i, label in AgencyLogo.STYLE_NAMES do
		local x = (i - 1) * 120
		drop(styles, "Style" .. i, x, 0, 110, 84, 14, 3).Visible = false
		local b = rect(styles, "Style" .. i, x, 0, 110, 84, WHITE, 14, 3, "TextButton")
		b.ClipsDescendants = true
		LogoRenderer.Build(b, "Logo", 46, { Wide = 2 }).Position = UDim2.fromOffset(32, 6)
		text(b, "Label", { Position = UDim2.fromOffset(0, 62), Size = UDim2.fromOffset(110, 16), FontFace = HEAD, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Center, Text = label, ZIndex = 2 })
	end

	-- the tabs: TEXT, SHAPE and ICON
	for i, tab in { { "Text", 96 }, { "Shape", 110 }, { "Icon", 96 } } do
		local x = 432 + ({ 0, 106, 226 })[i]
		button(panel, "Tab" .. tab[1], x + tab[2] / 2, 212, tab[2], 40, 12, CREAM, string.upper(tab[1]), 13, 3)
	end

	-- TEXT: the name, the small line, the font, the effect
	local tp = new("Frame", { Name = "TextPage", Position = UDim2.fromOffset(432, 240), Size = UDim2.fromOffset(470, 360), BackgroundTransparency = 1 }, panel)
	head(tp, "NameTitle", 0, 4, `NAME · filtered · up to {AgencyLogo.TEXT_MAX} letters`, 11).TextTransparency = 0.3
	local box = new("TextBox", { Name = "TextBox", Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(366, 40), BackgroundColor3 = WHITE, BorderSizePixel = 0, FontFace = BODY, TextSize = 17, TextColor3 = INK, PlaceholderText = "Logo text", PlaceholderColor3 = C("A9A2B8"), Text = "Vivid", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left }, tp)
	corner(box, 10)
	stroke(box, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)
	local initials = rect(tp, "Initials", 374, 24, 96, 40, WHITE, 10, 3, "TextButton")
	text(initials, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "Use initials" })
	head(tp, "SubTitle", 0, 76, "SMALL LINE · optional", 11).TextTransparency = 0.3
	local subLabels = { "None" }
	for _, sub in AgencyLogo.SUBS do
		table.insert(subLabels, sub)
	end
	chips(tp, "Subs", 0, 96, subLabels, { 60, 128, 56, 66, 66 }, 0)
	head(tp, "FontTitle", 0, 140, "FONT", 11).TextTransparency = 0.3
	local fonts = new("Frame", { Name = "Fonts", Position = UDim2.fromOffset(0, 160), Size = UDim2.fromOffset(470, 84), BackgroundTransparency = 1 }, tp)
	for i, font in AgencyLogo.FONTS do
		local o = font.Order - 1
		local b = rect(fonts, "Font" .. i, (o % 6) * 79, (o // 6) * 46, 73, 40, WHITE, 10, 3, "TextButton")
		local face = if font.Dela then HEAD else Font.new(font.Family :: string, font.Weight)
		local label = new("TextLabel", { Name = "Label", Position = UDim2.fromOffset(4, 3), Size = UDim2.fromOffset(65, 22), BackgroundTransparency = 1, FontFace = face, TextScaled = true, TextColor3 = INK, Text = "Vivid" }, b)
		new("UITextSizeConstraint", { MaxTextSize = 15 }, label)
		if font.Dela then
			label:SetAttribute("Dela", true)
			label:SetAttribute("FitTextSkip", true)
		end
		text(b, "FontName", { Position = UDim2.fromOffset(0, 25), Size = UDim2.fromOffset(73, 11), TextSize = 8, TextTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Center, Text = font.Name })
	end
	head(tp, "EffectTitle", 0, 256, "EFFECT", 11).TextTransparency = 0.3
	chips(tp, "Effects", 0, 276, AgencyLogo.EFFECTS, { 60, 74, 72, 136, 56 })
	text(tp, "Note", { Position = UDim2.fromOffset(0, 318), Size = UDim2.fromOffset(470, 32), TextSize = 11, TextTransparency = 0.35, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "The small line, effect and spacing show on Wordmark and Icon + word." })

	-- SHAPE: the shape, how it's filled, what's behind it, the icon's size
	local sp = new("Frame", { Name = "ShapePage", Position = UDim2.fromOffset(432, 240), Size = UDim2.fromOffset(470, 360), BackgroundTransparency = 1, Visible = false }, panel)
	head(sp, "ShapeTitle", 0, 4, `SHAPE · {#AgencyLogo.SHAPES}`, 11).TextTransparency = 0.3
	local shapes = new("Frame", { Name = "Shapes", Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(470, 100), BackgroundTransparency = 1 }, sp)
	for i in AgencyLogo.SHAPES do
		local tile = rect(shapes, "Shape" .. i, ((i - 1) % 8) * 59, ((i - 1) // 8) * 54, 52, 46, WHITE, 10, 3, "TextButton")
		local sheet, f, l = LogoRenderer.ShapeArt(i)
		LogoRenderer.Art(tile, "Fill", sheet, f, 30).ImageColor3 = LILAC
		LogoRenderer.Art(tile, "Line", sheet, l, 30).ImageColor3 = INK
	end
	head(sp, "FillTitle", 0, 136, "FILL", 11).TextTransparency = 0.3
	chips(sp, "Fills", 0, 156, AgencyLogo.FILLS, { 66, 104, 84, 84 })
	head(sp, "BackTitle", 0, 198, "BEHIND THE SHAPE", 11).TextTransparency = 0.3
	chips(sp, "Backdrops", 0, 218, AgencyLogo.BACKDROPS, { 56, 52, 82, 74, 54 })
	head(sp, "SizeTitle", 0, 260, "ICON SIZE", 11).TextTransparency = 0.3
	chips(sp, "Sizes", 0, 280, { "XS", "S", "M", "L", "XL" }, { 48, 48, 48, 48, 48 })
	text(sp, "Note", { Position = UDim2.fromOffset(0, 322), Size = UDim2.fromOffset(470, 32), TextSize = 11, TextTransparency = 0.35, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "The shape and what's behind it show on Badge and Monogram." })

	-- ICON
	local ip = new("Frame", { Name = "IconPage", Position = UDim2.fromOffset(432, 240), Size = UDim2.fromOffset(470, 360), BackgroundTransparency = 1, Visible = false }, panel)
	head(ip, "IconTitle", 0, 4, "ICON · 12 to start, more from rank and awards", 11).TextTransparency = 0.3
	local icons = new("Frame", { Name = "Icons", Position = UDim2.fromOffset(0, 32), Size = UDim2.fromOffset(470, 136), BackgroundTransparency = 1 }, ip)
	for i, spec in AgencyLogo.ICONS do
		local x, y = ((i - 1) % 6) * 78, ((i - 1) // 6) * 72
		drop(icons, "Icon" .. i, x, y, 70, 64, 12, 3).Visible = false
		local tile = rect(icons, "Icon" .. i, x, y, 70, 64, WHITE, 12, 3, "TextButton")
		local art = LogoRenderer.Art(tile, "Art", LogoRenderer.ICON_FILL, i, 40 / 1.12)
		art.ImageColor3 = INK
		if spec.Rank then
			locked(tile, 76, -8, string.upper(Constants.RANKS[spec.Rank].Name))
		end
	end
	text(ip, "Note", { Position = UDim2.fromOffset(0, 184), Size = UDim2.fromOffset(470, 32), TextSize = 11, TextTransparency = 0.35, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "The icon shows on Badge and Icon + word. Its size is on the Shape tab." })

	-- the colours: main (badge), outline, icon, text
	head(panel, "ColoursTitle", 930, 76, "COLOURS", 13)
	for g, key in { "Badge", "Outline", "IconColour", "TextColour" } do
		local f = new("Frame", { Name = key, Position = UDim2.fromOffset(930, 102 + (g - 1) * 92), Size = UDim2.fromOffset(250, 86), BackgroundTransparency = 1 }, panel)
		head(f, "Title", 0, 0, ({ "MAIN", "OUTLINE", "ICON", "TEXT" })[g], 11).TextTransparency = 0.3
		for i, hex in AgencyLogo.PALETTE do
			local sw = rect(f, "Swatch" .. i, ((i - 1) % 7) * 34 + 2, 20 + ((i - 1) // 7) * 34, 26, 26, C(hex), 7, 3, "TextButton")
			local ring = new("Frame", { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(36, 36), BackgroundTransparency = 1, Visible = false }, sw)
			corner(ring, 11)
			stroke(ring, 3)
			local gap = new("Frame", { Name = "Gap", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(31, 31), BackgroundTransparency = 1 }, ring)
			corner(gap, 9)
			stroke(gap, 2.5, CREAM)
		end
	end

	text(panel, "Note", { Position = UDim2.fromOffset(930, 474), Size = UDim2.fromOffset(250, 32), TextSize = 10, TextTransparency = 0.25, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "First logo is free. Changing it later costs 1,000 from the budget." })
	local random = button(panel, "Random", 930 + 59, 554, 118, 52, 12, BLUE, "RANDOM", 13)
	random.Label.Position = UDim2.fromOffset(12, 0)
	icon_(random, "Dice", 22, 26, 22, "dice")
	button(panel, "Save", 1058 + 61, 554, 122, 52, 12, YELLOW, "SAVE", 16)
end

-- Every button (and its "<Name>Shadow" twin) gets a centre AnchorPoint so ButtonScale grows it
-- from the middle; the position shifts by half the size, so nothing moves on screen. Buttons
-- inside a list/grid layout only change anchor (the layout places them).
local CENTRE = Vector2.new(0.5, 0.5)
local function centre(o: GuiObject)
	local d = CENTRE - o.AnchorPoint
	o.Position += UDim2.new(d.X * o.Size.X.Scale, d.X * o.Size.X.Offset, d.Y * o.Size.Y.Scale, d.Y * o.Size.Y.Offset)
	o.AnchorPoint = CENTRE
end
local function centreButtons(root: Instance)
	for _, b in root:GetDescendants() do
		if b:IsA("GuiButton") and b.AnchorPoint ~= CENTRE and b.Name ~= "Scrim" then
			if b.Parent:FindFirstChildWhichIsA("UIGridStyleLayout") then
				b.AnchorPoint = CENTRE
			else
				local shadow = b.Parent:FindFirstChild(b.Name .. "Shadow")
				centre(b)
				if shadow and shadow:IsA("GuiObject") and shadow.AnchorPoint ~= CENTRE then
					centre(shadow)
				end
			end
		end
	end
end

-- [[ The menu (board 131h): every page over a dark scrim, in PEOPLE / WORK / COMPANY ]]
-- Menu: Scrim (tap: close), Container (the home's box: PEOPLE / WORK / COMPANY (Title, <Id> cards: Box
-- (Icon), Title, Sub, Pin (Icon), Dot.Label)), Hint, Close (where MENU sits))
local function menu(root: Frame)
	local p = page(root, "Menu")
	p.ZIndex = 6
	new("TextButton", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("120E22"), BackgroundTransparency = 0.18, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, p)
	local c = new("Frame", { Name = "Container", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(CW, CH), BackgroundTransparency = 1 }, p)
	new("UIAspectRatioConstraint", { AspectRatio = CW / CH }, c)
	local W, GAP = 384, 24
	local sections = {}
	for i, name in { "PEOPLE", "WORK", "COMPANY" } do
		local s = new("Frame", { Name = name, Position = UDim2.fromOffset((i - 1) * (W + GAP), 70), Size = UDim2.fromOffset(W, 480), BackgroundTransparency = 1 }, c)
		text(s, "Title", { Size = UDim2.fromOffset(W, 36), FontFace = HEAD, TextSize = 22, TextColor3 = CREAM, Text = name })
		sections[name] = s
	end
	local count = {}
	for _, m in Constants.MENU do
		local s = sections[m.Section]
		count[s] = (count[s] or 0) + 1
		local y = 46 + (count[s] - 1) * 136
		drop(s, m.Id, 0, y, W - 6, 120, 16, 5)
		local card = rect(s, m.Id, 0, y, W - 6, 120, WHITE, 16, 4, "TextButton")
		iconBox(card, "Box", 18, 22, 72, Build.MENU_COLOURS[m.Id], m.Icon)
		text(card, "Title", { Position = UDim2.fromOffset(108, 26), Size = UDim2.fromOffset(200, 32), FontFace = HEAD, TextSize = 22, TextTruncate = Enum.TextTruncate.AtEnd, Text = m.Title })
		text(card, "Sub", { Position = UDim2.fromOffset(108, 62), Size = UDim2.fromOffset(250, 24), TextSize = 15, TextTransparency = 0.2, TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
		local pin = rect(card, "Pin", W - 6 - 14 - 40, 12, 40, 40, CREAM, 10, 3, "TextButton")
		pin.ZIndex = 3
		icon_(pin, "Icon", 20, 20, 26, "pin").ZIndex = 3
		dot(card, 4, 4)
	end
	text(c, "Hint", { Position = UDim2.fromOffset(0, 530), Size = UDim2.fromOffset(CW, 40), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 16, TextColor3 = CREAM, TextTransparency = 0.15, TextWrapped = true, Text = "Tap the pin on up to 3 pages to keep them next to MENU." })
	local close = button(c, "Close", 100, 632, 200, 64, 14, CREAM, "CLOSE", 20, 4)
	close.Label.Position = UDim2.fromOffset(40, 0)
	close.Label.Size = UDim2.new(1, -50, 1, 0)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(54, 32), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = CLOSE_ICON, ImageColor3 = INK }, close)
end

function Build.Build(frames: Instance)
	local old = frames:FindFirstChild("Agency")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Agency", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })

	local back = new("Frame", { Name = "Backdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 0 }, root)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C("3A2C66"), C("231A44")) }, back)
	text(root, "Title", { Position = UDim2.fromOffset(40, 24), Size = UDim2.fromOffset(800, 38), FontFace = HEAD, TextSize = 30, TextColor3 = CREAM, Text = "Start your agency" })
	text(root, "Sub", { Position = UDim2.fromOffset(40, 62), Size = UDim2.fromOffset(900, 20), TextSize = 14, TextColor3 = CREAM, TextTransparency = 0.3, Text = "Starlight Ent. · the Basement" })
	local close = button(root, "Close", 1213, 51, 50, 50, 14, RED, "", 18)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Image = CLOSE_ICON, ImageColor3 = CREAM }, close)

	-- the start's four steps (also over the Picker while signing the first CEO and trainees)
	local steps = new("Frame", { Name = "Steps", Position = UDim2.fromOffset(40, 92), Size = UDim2.fromOffset(760, 30), BackgroundTransparency = 1, Visible = false, ZIndex = 3 }, root)
	local x = 0
	for i, label in { "NAME", "CEO", "IDOLS", "FIRST WEEK" } do
		local step = new("Frame", { Name = "Step" .. i, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(190, 30), BackgroundTransparency = 1 }, steps)
		local dot = circle(step, "Dot", 13, 15, 26, NIGHT, 2.5)
		text(dot, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = tostring(i) })
		text(step, "Label", { Position = UDim2.fromOffset(34, 0), Size = UDim2.fromOffset(150, 30), FontFace = HEAD, TextSize = 13, TextColor3 = CREAM, Text = label })
		x += 34 + #label * 11 + 30
	end

	main(root)
	start(root)
	picker(root)
	idols(root)
	idol(root)
	activities(root)
	rooms(root)
	room(root)
	debut(root)
	agencyPage(root)
	groupPage(root)
	discography(root)
	menu(root)
	logoPage(root)
	evaluation(root)
	card(root)
	goals(root)
	root.Goals.ZIndex = 5 -- (over the sheets; the logo creator sets its own)
	DelaText.RenderAll(root)
	centreButtons(root)
	root.Parent = frames
	return root
end

return Build
