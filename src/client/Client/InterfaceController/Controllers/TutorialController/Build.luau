--| Tutorial UI builder
-- Builds Interface.Frames.Tutorial from the "Tutorial" design boards: the first-join Welcome
-- card and the "You're ready!" card after the practice round (Done: find a rival / keep
-- practising). Also adds the "Replay tutorial" button to Settings. Run once in Studio
-- (Build.Build(frames)); safe to run twice. (DoneRoll, "Tutorial 5", went with the song roll.)
-- TutorialController finds everything by name. The in-round tips are drawn by ./Tips.
-- Build.Onboarding (below) adds the K-POPPED! onboarding's cards and coach marks (boards 62–62e).
-- Build.Passport (below) adds the "First day in Seoul" tutorial with Jae (v3, boards 142a–l).

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local YELLOW = C("FFE07A")
local RED = C("FF5A4E")
local MUTED = C("5C566B")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local Currencies = require(game:GetService("ReplicatedStorage").Constants.Currencies)
local COIN = Currencies.Coins.Icon
local LILAC = C("B9A6FF")
local PINK = C("FF9EC4")
local BLUE = C("9ED8F5")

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
local function stroke(p: Instance, t: number)
	new("UIStroke", { Color = INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end
local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end
local function card(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, r: number, drop: number, line: number): Frame
	if drop > 0 then
		local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop, y + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK }, parent)
		corner(s, r)
	end
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour }, parent)
	corner(f, r)
	stroke(f, line)
	return f
end
-- a centre-anchored button with a hard shadow (ButtonScale grows it from the middle)
local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, colour: Color3, label: string, size: number, font: Font?, drop: number?): TextButton
	local d = drop or 5
	if d > 0 then
		local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(cx - w / 2 + d, cy - h / 2 + d), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK }, parent)
		corner(s, 14)
	end
	local b = new("TextButton", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = colour,
		FontFace = font or HEAD,
		TextSize = size,
		TextColor3 = INK,
		Text = label,
		AutoButtonColor = false,
	}, parent)
	corner(b, 14)
	stroke(b, 3)
	return b
end
local function badge(parent: Instance, label: string, colour: Color3)
	local b = text(parent, "Badge", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		BackgroundTransparency = 0,
		BackgroundColor3 = colour,
		FontFace = HEAD,
		TextSize = 18,
		Text = label,
		Rotation = -2,
		ZIndex = 3,
	})
	corner(b, 12)
	stroke(b, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }, b)
end

-- one "how it works" photocard: art on top, a step title, one line
local function stepCard(parent: Instance, name: string, x: number, colour: Color3, title: string, line: string): Frame
	local c = card(parent, name, x, 150, 220, 250, WHITE, 16, 5, 3)
	local art = new("Frame", { Name = "Art", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, 156), BackgroundColor3 = colour }, c)
	corner(art, 10)
	stroke(art, 2)
	text(c, "Title", { Position = UDim2.fromOffset(12, 172), Size = UDim2.new(1, -24, 0, 26), FontFace = HEAD, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left, Text = title })
	text(c, "Line", { Position = UDim2.fromOffset(12, 200), Size = UDim2.new(1, -24, 0, 36), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = line })
	return art
end

local function welcome(root: Frame)
	local w = card(root, "Welcome", 230, 70, 820, 580, CREAM, 20, 8, 3)
	w.Visible = false
	root.WelcomeShadow.Visible = false
	badge(w, "WELCOME!", YELLOW)
	text(w, "Title", { Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 46), FontFace = HEAD, TextSize = 40, Text = "K-POPPED!" })
	text(w, "Sub", { Position = UDim2.fromOffset(0, 88), Size = UDim2.new(1, 0, 0, 24), FontFace = BODY_BOLD, TextSize = 18, TextColor3 = MUTED, Text = "Hear a snippet. Guess the song. Beat your rival." })

	local listen = stepCard(w, "Listen", 59, C("FFD2CE"), "1 · Listen", "A tiny clip plays. 0.5 seconds!")
	local play = new("Frame", { Name = "Play", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(74, 74), BackgroundColor3 = RED }, listen)
	corner(play, 37)
	stroke(play, 3)
	text(play, "Icon", { Position = UDim2.fromOffset(3, 0), Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 44, Text = "▶" })

	local pick = stepCard(w, "Pick", 300, C("DCD3FF"), "2 · Pick", "Choose 1 of 4 songs. Faster = more points.")
	for i = 1, 3 do
		local bar = new("Frame", { Name = "Option" .. i, Position = UDim2.new(0, 16, 0, 22 + (i - 1) * 40), Size = UDim2.new(1, -32, 0, 30), BackgroundColor3 = if i == 2 then YELLOW else WHITE }, pick)
		corner(bar, 8)
		stroke(bar, 2)
	end

	local win = stepCard(w, "Win", 541, MINT, "3 · Win", "Most points after 7 rounds takes the coins.")
	local chip = text(win, "Chip", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(140, 40), BackgroundTransparency = 0, BackgroundColor3 = RED, FontFace = HEAD, TextSize = 20, Text = "YOU WIN!", Rotation = -4 })
	corner(chip, 10)
	stroke(chip, 3)

	button(w, "Play", 410, 470, 420, 70, MINT, "PLAY A PRACTICE ROUND", 24, HEAD, 6)
	button(w, "Skip", 410, 540, 100, 40, RED, "SKIP", 14, HEAD, 3)
end

local function done(root: Frame)
	local d = card(root, "Done", 340, 140, 600, 440, CREAM, 20, 8, 3)
	d.Visible = false
	root.DoneShadow.Visible = false
	badge(d, "PRACTICE DONE", MINT)
	text(d, "Title", { Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 46), FontFace = HEAD, TextSize = 40, Text = "You're ready!" })
	text(d, "Score", { Position = UDim2.fromOffset(0, 90), Size = UDim2.new(1, 0, 0, 22), FontFace = BODY_BOLD, TextSize = 17, TextColor3 = MUTED, Text = "3 of 3 right · you know how it works" })
	local gift = card(d, "Gift", 150, 140, 300, 84, YELLOW, 16, 5, 3)
	new("ImageLabel", { Name = "Coin", Position = UDim2.fromOffset(18, 17), Size = UDim2.fromOffset(50, 50), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit }, gift)
	text(gift, "Amount", { Position = UDim2.fromOffset(82, 14), Size = UDim2.new(1, -96, 0, 32), FontFace = HEAD, TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left, Text = "+100 coins" })
	text(gift, "Line", { Position = UDim2.fromOffset(82, 48), Size = UDim2.new(1, -96, 0, 20), FontFace = BODY_BOLD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Text = "a welcome gift" })
	button(d, "FindRival", 300, 296, 520, 66, MINT, "FIND A RIVAL", 22, HEAD, 6)
	button(d, "KeepPractising", 300, 374, 520, 52, WHITE, "Keep practising (solo)", 16, BODY, 0)
end

-- "Replay tutorial" at the bottom-left of Settings, next to "Reset to default"
function Build.AddSettingsButton(frames: Instance)
	local settings = frames:FindFirstChild("Settings")
	local content = settings and settings:FindFirstChild("Panel") and settings.Panel:FindFirstChild("Content")
	local reset = content and content:FindFirstChild("Reset")
	if not reset or content:FindFirstChild("ReplayTutorial") then
		return
	end
	local shadow = content:FindFirstChild("ResetShadow")
	if shadow then
		local s = shadow:Clone()
		s.Name = "ReplayTutorialShadow"
		s.Position = UDim2.new(0, 3, 1, -38)
		s.Size = UDim2.fromOffset(170, 38)
		s.Parent = content
	end
	local b = reset:Clone()
	b.Name = "ReplayTutorial"
	b.Text = "Replay tutorial"
	b.Position = UDim2.new(0, 85, 1, -22)
	b.Size = UDim2.fromOffset(170, 38)
	b.Parent = content
end

-- ------------------------------- Onboarding ------------------------------- --
-- The K-POPPED! onboarding (design boards 62–62e, ./Flow): two new cards on the Tutorial frame
-- and the coach marks, all instances. Run once in Edit (again = rebuilt):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("TutorialController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Onboarding(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
--   • Tutorial.Hello  – board 62b: WELCOME TO / K-POPPED!, the line, four step tiles (Step1–4:
--                       Num, Title, Line; Step4 hides for returning players), Go, Skip
--   • Tutorial.AllSet – board 62e: YOU'RE ALL SET!, the rewards (Coins / Ticket / XP: Amount),
--                       three live lines (Line1–3), QuickPlay + Lobby
--   • Frames.Coach    – boards 62c / 62d: Dim (Top / Bottom / Left / Right), Ring, BubbleShadow,
--                       Bubble (Tag, Title, Body, Skip, Next + NextShadow), Arrow,
--                       Skip (top right: only while no bubble is up)

-- a card whose hard shadow is grown by its outline (UIStroke draws outside the frame)
local function slab(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, r: number, drop: number, line: number): Frame
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop - line, y + drop - line), Size = UDim2.fromOffset(w + line * 2, h + line * 2), BackgroundColor3 = INK }, parent)
	corner(s, r + line)
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour }, parent)
	corner(f, r)
	stroke(f, line)
	return f
end

local function tag(parent: Instance, name: string, label: string, colour: Color3, size: number)
	local b = text(parent, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundTransparency = 0,
		BackgroundColor3 = colour,
		FontFace = HEAD,
		TextSize = size,
		Text = label,
		Rotation = -2,
		ZIndex = 3,
	})
	corner(b, 12)
	stroke(b, 4)
	new("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22) }, b)
	return b
end

local function hello(root: Frame)
	local w = slab(root, "Hello", 220, 110, 840, 500, CREAM, 24, 8, 4)
	w.Visible = false
	root.HelloShadow.Visible = false
	tag(w, "Badge", "WELCOME TO", YELLOW, 20)
	local title = text(w, "Title", { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 76), FontFace = HEAD, TextSize = 64, TextColor3 = PINK, Rotation = -2, Text = "K-POPPED!" })
	new("UIStroke", { Color = INK, Thickness = 3 }, title)
	text(w, "Sub", { Position = UDim2.fromOffset(0, 124), Size = UDim2.new(1, 0, 0, 24), FontFace = BODY, TextSize = 18, TextColor3 = MUTED, Text = "Collect K-pop photocards. Guess the songs. Build your binder." })
	local row = new("Frame", { Name = "Steps", Position = UDim2.fromOffset(40, 172), Size = UDim2.fromOffset(760, 150), BackgroundTransparency = 1 }, w)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	for i, spec in { { "Pick your bias", "Your favourite member", PINK }, { "Open a pack", "Free, from their group", LILAC }, { "Pin & earn", "Coins every hour", MINT }, { "Guess songs", "Beat your rivals", BLUE } } do
		local holder = new("Frame", { Name = "Step" .. i, LayoutOrder = i, Size = UDim2.fromOffset(176, 146), BackgroundTransparency = 1 }, row)
		local t = slab(holder, "Card", 0, 0, 172, 142, spec[3], 16, 4, 3)
		text(t, "Num", { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(40, 34), FontFace = HEAD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Text = tostring(i) })
		text(t, "Title", { Position = UDim2.fromOffset(14, 58), Size = UDim2.new(1, -24, 0, 22), FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Text = spec[1] })
		text(t, "Line", { Position = UDim2.fromOffset(14, 82), Size = UDim2.new(1, -24, 0, 36), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = spec[2] })
	end
	button(w, "Go", 420, 382, 360, 62, MINT, "LET'S GO", 24, HEAD, 6)
	local skip = new("TextButton", { Name = "Skip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(420, 446), Size = UDim2.fromOffset(160, 28), BackgroundTransparency = 1, FontFace = BODY, TextSize = 14, TextColor3 = C("6B6480"), RichText = true, Text = "<u>Skip tutorial</u>", AutoButtonColor = false }, w)
	skip:SetAttribute("NoButtonScale", true)
end

local function allSet(root: Frame)
	local d = slab(root, "AllSet", 300, 120, 680, 476, CREAM, 24, 8, 4)
	d.Visible = false
	root.AllSetShadow.Visible = false
	tag(d, "Badge", "YOU'RE ALL SET!", MINT, 20)
	text(d, "Sub", { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 24), FontFace = BODY, TextSize = 17, TextColor3 = MUTED, Text = "Your binder is earning. Here's something for the road:" })
	for i, spec in { { "Coins", "+250", "coins", YELLOW }, { "Ticket", "×1", "pack ticket", C("DCD3FF") }, { "XP", "+50", "XP", MINT } } do
		local t = slab(d, spec[1], 40 + (i - 1) * 206, 86, 186, 116, spec[4], 16, 4, 3)
		text(t, "Amount", { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 40), FontFace = HEAD, TextSize = 32, Text = spec[2] })
		text(t, "Label", { Position = UDim2.fromOffset(0, 68), Size = UDim2.new(1, 0, 0, 18), FontFace = BODY, TextSize = 14, Text = spec[3] })
	end
	for i = 1, 3 do
		local l = new("Frame", { Name = "Line" .. i, Position = UDim2.fromOffset(40, 222 + (i - 1) * 44), Size = UDim2.fromOffset(600, 36), BackgroundColor3 = WHITE }, d)
		corner(l, 12)
		new("UIStroke", { Color = INK, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, l)
		text(l, "Text", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0), FontFace = BODY, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, RichText = true, Text = "Next free pack in <b>1 h 58 min</b>" })
	end
	local qp = button(d, "QuickPlay", 188, 416, 296, 56, RED, "QUICK PLAY", 20, HEAD, 5)
	qp.TextColor3 = WHITE
	button(d, "Lobby", 492, 416, 296, 56, CREAM, "TO THE LOBBY", 20, HEAD, 5)
end

local COACH_Z = 300
Build.COACH_BUBBLE = Vector2.new(440, 186) -- the bubble's size (./Flow places it beside the spot)

local function coach(frames: Instance)
	local old = frames:FindFirstChild("Coach")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Coach", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = COACH_Z })
	local dim = new("Frame", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = COACH_Z }, root)
	for _, n in { "Top", "Bottom", "Left", "Right" } do
		new("Frame", { Name = n, BackgroundColor3 = C("141028"), BackgroundTransparency = 0.3, BorderSizePixel = 0, ZIndex = COACH_Z }, dim)
	end
	local ring = new("Frame", { Name = "Ring", BackgroundTransparency = 1, ZIndex = COACH_Z + 1 }, root)
	corner(ring, 18)
	new("UIStroke", { Color = YELLOW, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ring)
	local bw, bh = Build.COACH_BUBBLE.X, Build.COACH_BUBBLE.Y
	local shadow = new("Frame", { Name = "BubbleShadow", Size = UDim2.fromOffset(bw + 8, bh + 8), BackgroundColor3 = INK, ZIndex = COACH_Z + 2 }, root)
	corner(shadow, 22)
	local bubble = new("Frame", { Name = "Bubble", Size = UDim2.fromOffset(bw, bh), BackgroundColor3 = CREAM, ZIndex = COACH_Z + 3, Active = true }, root)
	corner(bubble, 18)
	stroke(bubble, 4)
	local stepTag = text(bubble, "Tag", { Position = UDim2.fromOffset(18, 16), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), BackgroundTransparency = 0, BackgroundColor3 = INK, TextColor3 = YELLOW, FontFace = BODY, TextSize = 12, Text = "STEP 4 OF 9", ZIndex = COACH_Z + 4 })
	corner(stepTag, 7)
	new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, stepTag)
	text(bubble, "Title", { Position = UDim2.fromOffset(18, 44), Size = UDim2.new(1, -36, 0, 26), FontFace = HEAD, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Text = "Pin your best card", ZIndex = COACH_Z + 4 })
	text(bubble, "Body", { Position = UDim2.fromOffset(18, 74), Size = UDim2.new(1, -36, 0, 58), FontFace = BODY_BOLD, TextSize = 15, TextColor3 = C("4A4458"), TextWrapped = true, RichText = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "Pinned cards earn coins every hour, even while you're away.", ZIndex = COACH_Z + 4 })
	-- Skip tutorial inside the bubble, on the tag's line (the corner Skip is only for steps with no bubble)
	local bubbleSkip = new("TextButton", { Name = "Skip", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(bw - 18, 16), Size = UDim2.fromOffset(110, 22), BackgroundTransparency = 1, FontFace = BODY, TextSize = 13, TextColor3 = C("6B6480"), TextXAlignment = Enum.TextXAlignment.Right, RichText = true, Text = "<u>Skip tutorial</u>", AutoButtonColor = false, ZIndex = COACH_Z + 5 }, bubble)
	bubbleSkip:SetAttribute("NoButtonScale", true)
	local nb = button(bubble, "Next", bw / 2, bh - 30, bw - 36, 40, MINT, "NEXT", 16, HEAD, 4)
	nb.ZIndex = COACH_Z + 5
	bubble.NextShadow.ZIndex = COACH_Z + 4
	-- the pointer: a cream square turned 45°, half under the bubble's edge (./Flow moves it)
	local arrow = new("Frame", { Name = "Arrow", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(22, 22), Rotation = 45, BackgroundColor3 = CREAM, ZIndex = COACH_Z + 2 }, root)
	stroke(arrow, 4)
	local skipShadow = new("Frame", { Name = "SkipShadow", Position = UDim2.fromOffset(1092 + 3 - 2, 18 + 3 - 2), Size = UDim2.fromOffset(160 + 4, 36 + 4), BackgroundColor3 = INK, ZIndex = COACH_Z + 4 }, root)
	corner(skipShadow, 12)
	local skip = new("TextButton", { Name = "Skip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(1092 + 80, 18 + 18), Size = UDim2.fromOffset(160, 36), BackgroundColor3 = CREAM, FontFace = BODY, TextSize = 14, TextColor3 = INK, Text = "Skip tutorial", AutoButtonColor = false, ZIndex = COACH_Z + 5 }, root)
	corner(skip, 10)
	new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, skip)
	root.Parent = frames
end

function Build.Onboarding(frames: Instance)
	local root = frames:FindFirstChild("Tutorial") or Build.Build(frames)
	for _, n in { "Hello", "HelloShadow", "AllSet", "AllSetShadow" } do
		local old = root:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	hello(root)
	allSet(root)
	coach(frames)
	local center = require(game:GetService("ReplicatedStorage").Modules.UI.CenterButtons)
	center.Apply(root)
	center.Apply(frames.Coach)
end

-- ------------------------------ Seoul Passport ------------------------------ --
-- The first-join tutorial "First day in Seoul" with Jae (v3, boards 142a–l, ./Flow). Run once in
-- Edit (again = rebuilt), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("TutorialController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Passport(); c:Destroy()
--   • Interface.Coach    – Jae's bubble and the spotlight, ABOVE the HUD (a sibling of Frames and
--                          HUD with a higher ZIndex; ./Flow keeps it on the Frames canvas): Dim (Top /
--                          Bottom / Left / Right), Ring, Block, Bubble (Fit, Shadow, Card, Pointer, Tag, Skip,
--                          Photo.Face, Copy (Title, Body), Foot (Dots: Dot1–4, Count; Next + NextShadow))
--   • Tutorial.Arrival   – 142b: Top / Bottom letterbox bars, Panel (Tag, Line, Dots: Dot1–3, Played, Next)
--   • Tutorial.Guess     – 142c: Sticker, Result, Disc (Bar1–4), Timer.Fill, Coins (Amount),
--                          Option1–4 (+Shadow: Art, Title, Artist)
--   • Tutorial.Passport  – 142d / 142l: the booklet (Cover, Left: Title, Sub, Photo.Avatar, PlayerName,
--                          Rewards (Head; Coins / Ticket / GenPack: Icon + Amount); Right: Slot1–6 (Icon, Word "?"), Name1–6);
--                          FindRival + Explore under it (the finale)
--   • Tutorial.Duel      – 142h: Card1–4 (+Shadow: Art.Num, Title, Line)
--   • Frames.TutorialStamp – a stamp landing: Disc (Ring, Icon, Word), Coins (Amount)
--   • HUD.TopCenter.Passport – the passport bar: Label, Dot1–6, Next, Go
--   • Assets.TrailDot    – one dot of the trail on the ground (./Flow lays them)
--   • Assets.Waypoint.Pin.NextTag – the NEXT chip on the waypoint the trail leads to
local PASSPORT_Z = 320
local JAE_Z = 50 -- Interface.Coach over Frames and HUD (both 1), under Notify (60)
Build.BUBBLE_W = 360 -- Jae's bubble width, design px (./Flow sizes its height to the words)
local BUBBLE_W = Build.BUBBLE_W
local SLOT = C("F1ECF6")
local DOT = C("E9E3F2")

local function chip(parent: Instance, name: string, cx: number, cy: number, size: number): Frame
	local c = new("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size + 16), BackgroundColor3 = CREAM, Visible = false }, parent)
	corner(c, 12)
	stroke(c, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12) }, c)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, c)
	new("ImageLabel", { Name = "Icon", LayoutOrder = 1, Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1, Image = COIN }, c)
	text(c, "Amount", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, size), FontFace = HEAD, TextSize = size, Text = "+25" })
	return c
end

local function clearOld(parent: Instance, names: { string })
	for _, n in names do
		local old = parent:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
end

-- a copy of Jae's street rig, still, for a ViewportFrame (head and shoulders)
local function jae(view: ViewportFrame, distance: number)
	local world = new("WorldModel", { Name = "World" }, view)
	local rig = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("StreetMachines") and workspace.Map.StreetMachines:FindFirstChild("Agency")
	if not rig then
		return
	end
	local was = rig.Archivable
	rig.Archivable = true
	local copy = rig:Clone()
	rig.Archivable = was
	for _, d in copy:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("ProximityPrompt") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	copy.Name = "Jae"
	copy:PivotTo(CFrame.new())
	copy.Parent = world
	local head = copy:FindFirstChild("Head") :: BasePart
	if head then
		local cam = new("Camera", { Name = "Camera", FieldOfView = 30 }, view)
		local look = head.CFrame.LookVector
		cam.CFrame = CFrame.lookAt(head.Position + look * distance + Vector3.new(0, 0.1, 0), head.Position - Vector3.new(0, 0.45, 0))
		view.CurrentCamera = cam
	end
end

-- 142a rule 3: Jae's bubble, always the same parts. Lives on Interface (not Frames) so it draws over
-- the HUD buttons it points at.
local function jaeCoach(interface: Instance)
	clearOld(interface, { "Coach" })
	clearOld(interface.Frames, { "Coach" }) -- (the v2 coach)
	local z = JAE_Z
	local root = new("Frame", { Name = "Coach", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = z })
	new("UIScale", { Name = "Scale" }, root)
	local dim = new("Frame", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = z }, root)
	for _, n in { "Top", "Bottom", "Left", "Right" } do
		-- (Active: taps outside the lit part do nothing while Jae is showing something)
		new("Frame", { Name = n, BackgroundColor3 = C("120E22"), BackgroundTransparency = 0.34, BorderSizePixel = 0, Active = true, ZIndex = z }, dim)
	end
	local ring = new("Frame", { Name = "Ring", BackgroundTransparency = 1, ZIndex = z + 1 }, root)
	corner(ring, 20)
	new("UIStroke", { Color = YELLOW, Thickness = 6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ring)
	-- Block: swallows taps on the lit part too, on steps that are only for looking (a tour)
	new("Frame", { Name = "Block", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundTransparency = 1, Active = true, Visible = false, ZIndex = z + 1 }, root)

	local b = new("Frame", { Name = "Bubble", Size = UDim2.fromOffset(BUBBLE_W, 200), BackgroundTransparency = 1, Active = true, ZIndex = z + 2 }, root)
	new("UIScale", { Name = "Fit" }, b)
	local sh = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(5, 5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, ZIndex = z + 2 }, b)
	corner(sh, 16)
	-- the pointer: a cream square turned 45°, half under the card's edge (./Flow moves it)
	local ptr = new("Frame", { Name = "Pointer", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 20), Rotation = 45, BackgroundColor3 = CREAM, ZIndex = z + 3 }, b)
	stroke(ptr, 4)
	local card = new("Frame", { Name = "Card", Size = UDim2.fromScale(1, 1), BackgroundColor3 = CREAM, ZIndex = z + 4 }, b)
	corner(card, 16)
	stroke(card, 4)
	local tagl = text(b, "Tag", { Position = UDim2.fromOffset(12, -12), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), BackgroundTransparency = 0, BackgroundColor3 = PINK, FontFace = HEAD, TextSize = 11, Text = "JAE · YOUR MANAGER", Rotation = -2, ZIndex = z + 6 })
	corner(tagl, 8)
	stroke(tagl, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, tagl)
	local skip = new("TextButton", { Name = "Skip", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromOffset(BUBBLE_W - 12, 2), Size = UDim2.fromOffset(120, 24), BackgroundTransparency = 1, FontFace = BODY, TextSize = 13, TextColor3 = C("6B6480"), TextXAlignment = Enum.TextXAlignment.Right, RichText = true, Text = "<u>Skip tour</u>", AutoButtonColor = false, ZIndex = z + 6 }, b)
	skip:SetAttribute("NoButtonScale", true)
	-- Jae's photocard (142a: "portrait")
	local photo = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(14, 20), Size = UDim2.fromOffset(54, 66), Rotation = -5, BackgroundColor3 = CREAM, ZIndex = z + 5 }, b)
	corner(photo, 6)
	stroke(photo, 3)
	local face = new("ViewportFrame", { Name = "Face", Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -16), BackgroundColor3 = PINK, Ambient = C("C8C0D8"), LightColor = WHITE, LightDirection = Vector3.new(-1, -1, -1), ZIndex = z + 6 }, photo)
	corner(face, 4)
	new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, face)
	jae(face, 5.6)
	-- the words: a 6-word headline and one line, the bubble grows to fit them
	local copy = new("Frame", { Name = "Copy", Position = UDim2.fromOffset(80, 26), Size = UDim2.fromOffset(BUBBLE_W - 94, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = z + 5 }, b)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, copy)
	text(copy, "Title", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, FontFace = HEAD, TextSize = 18, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "Free packs, every day", ZIndex = z + 5 })
	text(copy, "Body", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, FontFace = BODY_BOLD, TextSize = 15, TextColor3 = C("4A4458"), TextWrapped = true, RichText = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "You get free packs that refill over time. Each one gives you a card.", ZIndex = z + 5 })
	-- the step dots and the one button, along the bottom
	local foot = new("Frame", { Name = "Foot", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -10), Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, ZIndex = z + 5 }, b)
	local dots = new("Frame", { Name = "Dots", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 80, 0.5, 0), Size = UDim2.fromOffset(130, 16), BackgroundTransparency = 1, ZIndex = z + 5 }, foot)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, dots)
	for i = 1, 4 do
		local d = new("Frame", { Name = "Dot" .. i, LayoutOrder = i, Size = UDim2.fromOffset(10, 10), BackgroundColor3 = DOT, ZIndex = z + 5 }, dots)
		corner(d, 5)
		new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, d)
	end
	text(dots, "Count", { LayoutOrder = 9, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 16), FontFace = BODY, TextSize = 13, TextColor3 = MUTED, Text = " 1 of 3", ZIndex = z + 5 })
	local nx = button(foot, "Next", BUBBLE_W - 14 - 61, 19, 122, 36, YELLOW, "NEXT", 15, HEAD, 4)
	nx.ZIndex = z + 6
	foot.NextShadow.ZIndex = z + 5
	root.Parent = interface
end

-- 142b: the arrival, Jae talking at the bottom between letterbox bars
local function arrival(root: Frame)
	clearOld(root, { "Arrival" })
	local a = new("Frame", { Name = "Arrival", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	new("Frame", { Name = "Top", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(640, 62), Size = UDim2.fromOffset(4000, 1200), BackgroundColor3 = C("000000"), BorderSizePixel = 0 }, a)
	new("Frame", { Name = "Bottom", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 664), Size = UDim2.fromOffset(4000, 1200), BackgroundColor3 = C("000000"), BorderSizePixel = 0 }, a)
	local p = slab(a, "Panel", 150, 452, 980, 186, CREAM, 26, 9, 6)
	local t = text(p, "Tag", { Position = UDim2.fromOffset(28, -20), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), BackgroundTransparency = 0, BackgroundColor3 = PINK, FontFace = HEAD, TextSize = 20, RichText = true, Text = "JAE <font size=\"14\" transparency=\"0.3\">· IDOL MANAGER, STARLIGHT ENT.</font>", Rotation = -2, ZIndex = 3 })
	corner(t, 12)
	stroke(t, 4)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, t)
	text(p, "Line", { Position = UDim2.fromOffset(30, 34), Size = UDim2.fromOffset(920, 76), FontFace = HEAD, TextSize = 28, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "Welcome to Seoul! I'm Jae, and I'll be your manager." })
	local dots = new("Frame", { Name = "Dots", Position = UDim2.fromOffset(30, 132), Size = UDim2.fromOffset(200, 24), BackgroundTransparency = 1 }, p)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, dots)
	for i = 1, 3 do
		local d = new("Frame", { Name = "Dot" .. i, LayoutOrder = i, Size = UDim2.fromOffset(18, 18), BackgroundColor3 = DOT }, dots)
		corner(d, 9)
		new("UIStroke", { Color = INK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, d)
	end
	local played = new("TextButton", { Name = "Played", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(730, 144), Size = UDim2.fromOffset(220, 40), BackgroundTransparency = 1, FontFace = BODY, TextSize = 18, TextColor3 = C("6B6480"), TextXAlignment = Enum.TextXAlignment.Right, RichText = true, Text = "<u>I've played before</u>", AutoButtonColor = false }, p)
	played:SetAttribute("NoButtonScale", true)
	button(p, "Next", 852, 144, 200, 58, YELLOW, "NEXT", 24, HEAD, 6)
end

-- 142c: the first song, real album art on the four answers
local function guess(root: Frame)
	clearOld(root, { "Guess" })
	local g = new("Frame", { Name = "Guess", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	for _, spec in { { "Sticker", "NAME THAT SONG!", YELLOW, -3, true }, { "Result", "CORRECT!", MINT, -4, false } } do
		local s = text(g, spec[1], { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 84), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 74), BackgroundTransparency = 0, BackgroundColor3 = spec[3], FontFace = HEAD, TextSize = 40, Text = spec[2], Rotation = spec[4], Visible = spec[5], ZIndex = 3 })
		corner(s, 18)
		stroke(s, 5)
		new("UIPadding", { PaddingLeft = UDim.new(0, 28), PaddingRight = UDim.new(0, 28) }, s)
	end
	local dsh = new("Frame", { Name = "DiscShadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(647, 237), Size = UDim2.fromOffset(150, 150), BackgroundColor3 = INK }, g)
	corner(dsh, 75)
	local disc = new("Frame", { Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 230), Size = UDim2.fromOffset(150, 150), BackgroundColor3 = CREAM }, g)
	corner(disc, 75)
	stroke(disc, 6)
	for i, h in { 34, 58, 46, 26 } do
		local bar = new("Frame", { Name = "Bar" .. i, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(39 + i * 15, 104), Size = UDim2.fromOffset(12, h), BackgroundColor3 = LILAC }, disc)
		corner(bar, 4)
		stroke(bar, 3)
	end
	local track = new("Frame", { Name = "Timer", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 338), Size = UDim2.fromOffset(280, 18), BackgroundColor3 = CREAM }, g)
	corner(track, 9)
	stroke(track, 4)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = PINK }, track)
	corner(fill, 9)
	chip(g, "Coins", 640, 148, 22)
	for i = 1, 4 do
		local cx = 640 + (i - 2.5) * 276
		local sh = new("Frame", { Name = "Option" .. i .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + 7, 540 + 7), Size = UDim2.fromOffset(252, 272), BackgroundColor3 = INK }, g)
		corner(sh, 20)
		local o = new("TextButton", { Name = "Option" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, 540), Size = UDim2.fromOffset(252, 272), BackgroundColor3 = CREAM, Text = "", AutoButtonColor = false }, g)
		corner(o, 20)
		stroke(o, 5)
		local art = new("ImageLabel", { Name = "Art", Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(228, 166), BackgroundColor3 = ({ PINK, BLUE, MINT, YELLOW })[i], ScaleType = Enum.ScaleType.Crop, Image = "" }, o)
		corner(art, 10)
		stroke(art, 4)
		text(o, "Title", { Position = UDim2.fromOffset(16, 188), Size = UDim2.fromOffset(220, 30), FontFace = HEAD, TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, Text = "Song title" })
		text(o, "Artist", { Position = UDim2.fromOffset(16, 220), Size = UDim2.fromOffset(220, 24), FontFace = BODY, TextSize = 17, TextColor3 = MUTED, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, Text = "Artist" })
	end
end

-- 142d / 142l: an actual passport, an ID page and a stamp page
Build.STAMP_TILT = { -10, 6, -4, 8, -8, 4 }
local function passport(root: Frame)
	clearOld(root, { "Passport", "PassportShadow", "FindRival", "FindRivalShadow", "Explore", "ExploreShadow" })
	local book = new("Frame", { Name = "Passport", Position = UDim2.fromOffset(526, 96), Size = UDim2.fromOffset(740, 470), BackgroundTransparency = 1, Visible = false }, root)
	local cover = slab(book, "Cover", 0, 0, 740, 470, LILAC, 26, 10, 6)
	local left = new("Frame", { Name = "Left", Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(350, 438), BackgroundColor3 = CREAM }, cover)
	corner(left, 16)
	stroke(left, 4)
	local right = new("Frame", { Name = "Right", Position = UDim2.fromOffset(374, 16), Size = UDim2.fromOffset(350, 438), BackgroundColor3 = CREAM }, cover)
	corner(right, 16)
	stroke(right, 4)
	text(left, "Title", { Position = UDim2.fromOffset(22, 20), Size = UDim2.fromOffset(310, 32), FontFace = HEAD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Text = "SEOUL PASSPORT" })
	text(left, "Sub", { Position = UDim2.fromOffset(22, 52), Size = UDim2.fromOffset(310, 20), FontFace = BODY, TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "서울 여권 · ROOKIE" })
	local photo = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(24, 92), Size = UDim2.fromOffset(116, 146), Rotation = -3, BackgroundColor3 = CREAM }, left)
	corner(photo, 10)
	stroke(photo, 4)
	local av = new("ImageLabel", { Name = "Avatar", Position = UDim2.fromOffset(7, 7), Size = UDim2.new(1, -14, 1, -32), BackgroundColor3 = BLUE, ScaleType = Enum.ScaleType.Crop, Image = "" }, photo)
	corner(av, 5)
	new("UIStroke", { Color = INK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, av)
	for _, spec in { { "NameKey", "NAME", 100, BODY, 14, MUTED }, { "PlayerName", "Player", 120, HEAD, 19, INK }, { "AgencyKey", "AGENCY", 160, BODY, 14, MUTED }, { "Agency", "Starlight Ent.", 180, HEAD, 17, INK } } do
		text(left, spec[1], { Position = UDim2.fromOffset(158, spec[3]), Size = UDim2.fromOffset(176, 24), FontFace = spec[4], TextSize = spec[5], TextColor3 = spec[6], TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Left, Text = spec[2] })
	end
	new("Frame", { Name = "Rule", Position = UDim2.fromOffset(22, 262), Size = UDim2.fromOffset(306, 4), BackgroundColor3 = INK, BackgroundTransparency = 0.78, BorderSizePixel = 0 }, left)
	-- the prize, as its icons (Flow fills the amounts from PassportConstants.REWARD; Head says
	-- "ALL 6 STAMPS" at the start, "YOU EARNED" at the finale)
	local rewards = new("Frame", { Name = "Rewards", Position = UDim2.fromOffset(16, 276), Size = UDim2.fromOffset(318, 148), BackgroundTransparency = 1 }, left)
	text(rewards, "Head", { Position = UDim2.fromOffset(6, 0), Size = UDim2.fromOffset(306, 18), FontFace = HEAD, TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "ALL 6 STAMPS" })
	for i, spec in { { "Coins", "500", "COINS", YELLOW, COIN }, { "Ticket", "×3", "PACK TICKETS", PINK, Currencies.Tickets.Icon }, { "GenPack", "×1", "GEN PACK", LILAC, Currencies.GenPacks.Icon } } do
		local x = 6 + (i - 1) * 106
		local t = slab(rewards, spec[1], x, 26, 88, 88, spec[4], 16, 4, 4)
		new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(44, 40), Size = UDim2.fromOffset(58, 58), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = spec[5] }, t)
		-- the amount on an ink pill over the tile's bottom edge
		local pill = new("TextLabel", { Name = "Amount", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(44, 84), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), BackgroundColor3 = INK, FontFace = HEAD, TextSize = 17, TextColor3 = CREAM, Text = spec[2], ZIndex = 3 }, t)
		corner(pill, 13)
		new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, pill)
		text(rewards, spec[1] .. "Label", { Position = UDim2.fromOffset(x - 10, 126), Size = UDim2.fromOffset(108, 20), FontFace = HEAD, TextSize = 13, Text = spec[3] })
	end
	for i = 1, 6 do
		local col, row = (i - 1) % 3, (i - 1) // 3
		local x, y = 24 + col * 110, 44 + row * 184
		local s = new("Frame", { Name = "Slot" .. i, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(92, 92), BackgroundColor3 = SLOT }, right)
		corner(s, 46)
		new("UIStroke", { Color = INK, Thickness = 4, Transparency = 0.55, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, s)
		text(s, "Word", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 30, TextColor3 = MUTED, Text = "?" })
		new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(62, 62), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Visible = false }, s)
		text(right, "Name" .. i, { Position = UDim2.fromOffset(x - 8, y + 100), Size = UDim2.fromOffset(108, 22), FontFace = BODY, TextSize = 15, TextColor3 = MUTED, Text = "PACKS" })
	end
	local fr = button(root, "FindRival", 748, 636, 300, 66, RED, "FIND A RIVAL", 24, HEAD, 6)
	fr.TextColor3 = WHITE
	button(root, "Explore", 1074, 636, 280, 66, CREAM, "EXPLORE SEOUL", 20, HEAD, 6)
	for _, n in { "FindRival", "FindRivalShadow", "Explore", "ExploreShadow" } do
		root[n].Visible = false
	end
end

-- 142h: how a duel works, four photocards revealed one per NEXT
local function duel(root: Frame)
	clearOld(root, { "Duel" })
	local d = new("Frame", { Name = "Duel", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	for i, spec in { { "The stake", "A reel rolls the coins you both put in.", YELLOW }, { "A tiny clip", "Guess from a split second. Unlock more, score less.", LILAC }, { "7 rounds", "Pick from four. The first right answer gets +1.", BLUE }, { "Win it all", "The winner takes the stake. The loser still gets coins.", MINT } } do
		local x = math.floor(640 + (i - 2.5) * 290 - 127)
		local c = slab(d, "Card" .. i, x, 360, 254, 236, CREAM, 22, 8, 5)
		local art = new("Frame", { Name = "Art", Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(226, 112), BackgroundColor3 = spec[3] }, c)
		corner(art, 14)
		stroke(art, 4)
		text(art, "Num", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 56, Text = tostring(i) })
		text(c, "Title", { Position = UDim2.fromOffset(18, 138), Size = UDim2.fromOffset(218, 30), FontFace = HEAD, TextSize = 23, TextXAlignment = Enum.TextXAlignment.Left, Text = spec[1] })
		text(c, "Line", { Position = UDim2.fromOffset(18, 174), Size = UDim2.fromOffset(218, 52), FontFace = BODY, TextSize = 18, TextColor3 = C("4A4458"), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = spec[2] })
	end
end

local function stampPop(frames: Instance)
	clearOld(frames, { "TutorialStamp" })
	local root = new("Frame", { Name = "TutorialStamp", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = PASSPORT_Z })
	local sh = new("Frame", { Name = "DiscShadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(648, 328), Size = UDim2.fromOffset(180, 180), BackgroundColor3 = INK, ZIndex = PASSPORT_Z }, root)
	corner(sh, 90)
	local disc = new("Frame", { Name = "Disc", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 320), Size = UDim2.fromOffset(180, 180), Rotation = -12, BackgroundColor3 = PINK, ZIndex = PASSPORT_Z + 1 }, root)
	corner(disc, 90)
	stroke(disc, 6)
	local ring = new("Frame", { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -22, 1, -22), BackgroundTransparency = 1, ZIndex = PASSPORT_Z + 2 }, disc)
	corner(ring, 80)
	new("UIStroke", { Color = INK, Thickness = 3, Transparency = 0.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, ring)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.44, 0.44), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = PASSPORT_Z + 2 }, disc)
	text(disc, "Word", { Position = UDim2.fromScale(0.1, 0.66), Size = UDim2.fromScale(0.8, 0.15), FontFace = HEAD, TextScaled = true, Text = "PACKS", ZIndex = PASSPORT_Z + 2 })
	local coins = chip(root, "Coins", 640, 450, 24)
	coins.ZIndex = PASSPORT_Z + 1
	for _, d in coins:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex = PASSPORT_Z + 2
		end
	end
	root.Parent = frames
end

local function bar(hud: Instance)
	local tc = hud:FindFirstChild("TopCenter")
	clearOld(tc, { "Passport", "PassportShadow" })
	local w, h = 560, 54
	local sh = new("Frame", { Name = "PassportShadow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(645, 15), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, Visible = false }, tc)
	corner(sh, 18)
	local b = new("Frame", { Name = "Passport", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(640, 10), Size = UDim2.fromOffset(w, h), BackgroundColor3 = CREAM, Visible = false }, tc)
	corner(b, 18)
	stroke(b, 5)
	text(b, "Label", { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(150, h), FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Text = "SEOUL PASSPORT" })
	for i = 1, 6 do
		local d = new("Frame", { Name = "Dot" .. i, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 166 + (i - 1) * 27, 0.5, 0), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = DOT }, b)
		corner(d, 11)
		stroke(d, 3)
		text(d, "Mark", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 12, Text = "✓", Visible = false })
	end
	text(b, "Next", { Position = UDim2.fromOffset(336, 0), Size = UDim2.fromOffset(146, h), FontFace = BODY, TextSize = 16, RichText = true, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Next: <b>PACKS</b> 12m" })
	local go = new("TextButton", { Name = "Go", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -38, 0.5, 0), Size = UDim2.fromOffset(60, 40), BackgroundColor3 = MINT, FontFace = HEAD, TextSize = 16, TextColor3 = INK, Text = "GO", AutoButtonColor = false }, b)
	corner(go, 12)
	stroke(go, 4)
end

local function kit()
	local assets = game:GetService("ReplicatedStorage"):WaitForChild("Assets")
	clearOld(assets, { "TrailDot" })
	new("Part", { Name = "TrailDot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 1.5, 1.5), Material = Enum.Material.Neon, Color = YELLOW, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Transparency = 0.1 }, assets)
	local pin = assets.Waypoint.Pin
	clearOld(pin, { "NextTag" })
	local t = text(pin, "NextTag", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 22, 0, 8), Size = UDim2.fromOffset(58, 24), BackgroundTransparency = 0, BackgroundColor3 = YELLOW, FontFace = HEAD, TextSize = 13, Text = "NEXT", Rotation = 8, Visible = false, ZIndex = 3 })
	corner(t, 8)
	stroke(t, 3)
end

-- Jae's bubble and spotlight on their own (the same Edit snippet with .Coach() in place of .Passport())
function Build.Coach()
	local interface = game:GetService("ReplicatedStorage").Assets.ClientGui.Interface
	jaeCoach(interface)
	require(game:GetService("ReplicatedStorage").Modules.UI.CenterButtons).Apply(interface.Coach)
end

function Build.Passport()
	local interface = game:GetService("ReplicatedStorage").Assets.ClientGui.Interface
	local frames = interface.Frames
	local root = frames:FindFirstChild("Tutorial") or Build.Build(frames)
	arrival(root)
	guess(root)
	passport(root)
	duel(root)
	stampPop(frames)
	bar(interface.HUD)
	Build.Coach()
	kit()
	require(game:GetService("ReplicatedStorage").Modules.UI.CenterButtons).Apply(root)
end

function Build.Build(frames: Instance): Frame
	local old = frames:FindFirstChild("Tutorial")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Tutorial", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 1 })
	local scrim = new("Frame", {
		Name = "Scrim",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(640, 360),
		Size = UDim2.fromOffset(4000, 4000),
		BackgroundColor3 = INK,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
	}, root)
	scrim.Active = true
	welcome(root)
	done(root)
	root.Parent = frames
	Build.AddSettingsButton(frames)
	return root
end

return Build
