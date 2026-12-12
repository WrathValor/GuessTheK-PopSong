--| Agency event builder (Studio, Edit mode)
-- Builds the Agency minigames' screen as real instances, from design boards "128c · Fan Meet" and
-- "128h · Rehearsal" (greybox: the layout and parts are final, the art is still flat shapes). Run
-- once in Studio Edit mode (an existing one is replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.AgencyEventController.Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Build(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
-- (Never name a child "Name": it collides with Instance.Name.)
-- Interface.Frames.AgencyEvent (AgencyEventController):
--   Backdrop (a 4000×4000 scrim, recoloured per event), Stripe, Timer (Value, Sub), Combo (Label,
--   Value), Progress (Bar.Fill, Star1–3, Gain.Label), Close, Countdown (Label), Loading,
--   Rehearsal: Count (Label, Count1–8), Floor (Mirror, Marks.Mark1–7 (Glow, Done), Tokens.Token1–7
--     (Tag.Label, Check)), Trainees (Title, Row1–3 (Thumb, Who, Bar.Fill, Value), Foot), Lane
--     (Ring, Beats.Beat1–12, Judge), Hit (+ shadow, Label, Sub), Hint
--   FanMeet: Banner.Label, Squad.Card1–3 (Art, Who), Desk, Line.Fan1–5 (Hair, Head, Body, Golden),
--     Bubble (Label, Patience.Fill), Pop, Actions.Action1–5 (+ shadows, Label, Key), Hint
--   Result: Dim, Card (+ CardShadow): Band (Kicker, Title), Stars (Star1–3), Play / Fans / XP /
--     Coins tiles (Label, Value), Train, Again + Back (+ shadows, Label)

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
local NIGHT = C("2E2240")
local SKIN = C("F3D2B8")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local CLOSE_ICON = "rbxassetid://118345756178429"
local STAR = "★"

local Build = {}
-- the five Fan Meet actions' colours, in AgencyConstants EVENTS.FanMeet.Actions order
Build.ACTION_COLOURS = { PINK, YELLOW, LILAC, MINT, BLUE }
Build.ACTION_LABELS = { "HEART", "AEGYO", "SIGN", "HIGH FIVE", "SELCA" }
-- the members' mark / token colours (Rehearsal)
Build.MEMBER_COLOURS = { PINK, LILAC, YELLOW, MINT, BLUE, C("FFB38A"), C("C7F0A0") }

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
local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, r: number, colour: Color3, label: string, size: number): TextButton
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + 5, cy + 5), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	corner(b, r)
	stroke(b, 4)
	text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = size, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if colour == RED then CREAM else INK, Text = label })
	return b
end

local function circle(parent: Instance, name: string, cx: number, cy: number, d: number, colour: Color3, line: number): Frame
	local f = new("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(d, d), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(f, d)
	stroke(f, line)
	return f
end

local function bar(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3): Frame
	local b = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, parent)
	corner(b, 8)
	stroke(b, 2.5)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = colour, BorderSizePixel = 0 }, b)
	corner(fill, 8)
	return b
end

-- [[ The shared frame: top bar, progress, count-in, close ]]

local function top(root: Frame)
	-- the backdrop: a scrim far past the canvas, so wide screens never show the street
	local back = new("Frame", { Name = "Backdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 0 }, root)
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("DCEFF7")), ColorSequenceKeypoint.new(0.4975, C("C9E3EE")), ColorSequenceKeypoint.new(0.5, C("D9B48C")), ColorSequenceKeypoint.new(1, C("C99F74")) }),
	}, back)
	local stripe = new("Frame", { Name = "Stripe", Position = UDim2.fromOffset(-1360, 0), Size = UDim2.fromOffset(4000, 24), BackgroundColor3 = MINT, BorderSizePixel = 0 }, root)
	stroke(stripe, 4)

	local timer = boxed(root, "Timer", 24, 40, 112, 112, 56, 7, CREAM)
	text(timer, "Value", { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 36), FontFace = HEAD, TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Text = "1:00" })
	text(timer, "Sub", { Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 0, 18), TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Text = "left" })

	local combo = boxed(root, "Combo", 1144, 40, 112, 112, 22, 7, YELLOW)
	text(combo, "Label", { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 18), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "COMBO" })
	text(combo, "Value", { Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 44), FontFace = HEAD, TextSize = 36, TextXAlignment = Enum.TextXAlignment.Center, Text = "×0" })
	new("UIScale", { Name = "Pop" }, combo)

	local progress = new("Frame", { Name = "Progress", Position = UDim2.fromOffset(150, 166), Size = UDim2.fromOffset(980, 36), BackgroundTransparency = 1 }, root)
	bar(progress, "Bar", 0, 8, 700, 20, MINT)
	for i = 1, 3 do
		text(progress, "Star" .. i, { Position = UDim2.fromOffset(706 + (i - 1) * 30, 2), Size = UDim2.fromOffset(30, 32), FontFace = HEAD, TextSize = 28, TextColor3 = CREAM, TextStrokeColor3 = INK, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Text = STAR })
	end
	local gain = new("Frame", { Name = "Gain", Position = UDim2.fromOffset(804, 0), Size = UDim2.fromOffset(176, 36), BackgroundColor3 = MINT, BorderSizePixel = 0 }, progress)
	corner(gain, 12)
	stroke(gain, 3)
	text(gain, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Text = "+0 FANS" })

	local close = button(root, "Close", 60, 666, 56, 56, 16, RED, "", 20)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 1, Image = CLOSE_ICON, ImageColor3 = CREAM }, close)

	local countdown = new("Frame", { Name = "Countdown", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 380), Size = UDim2.fromOffset(240, 240), BackgroundTransparency = 1, Visible = false, ZIndex = 30 }, root)
	text(countdown, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 150, TextColor3 = YELLOW, TextStrokeColor3 = INK, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Text = "3", ZIndex = 30 })
	new("UIScale", { Name = "Pop" }, countdown)

	local loading = boxed(root, "Loading", 480, 330, 320, 70, 18, 6, CREAM)
	root.LoadingShadow.Visible = false
	loading.Visible = false
	text(loading, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Text = "Warming up…" })
end

-- [[ Rehearsal (board 128h) ]]

local function rehearsal(root: Frame)
	local page = new("Frame", { Name = "Rehearsal", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)

	local count = boxed(page, "Count", 150, 40, 980, 112, 22, 7, CREAM)
	text(count, "Label", { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 22), FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = "FORMATION 1 / 6 · GET TO YOUR MARKS BY 8" })
	for i = 1, 8 do
		local x = 64 + (i - 1) * 104
		local box = new("Frame", { Name = "Count" .. i, Position = UDim2.fromOffset(x, 46), Size = UDim2.fromOffset(92, 46), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, count)
		corner(box, 12)
		stroke(box, 3)
		text(box, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Text = tostring(i) })
	end

	-- the floor: marks and the trainees' tokens sit on it in 0–1 (Scale) positions
	local floorShadow = new("Frame", { Name = "FloorShadow", Position = UDim2.fromOffset(157, 221), Size = UDim2.fromOffset(760, 330), BackgroundColor3 = INK, BorderSizePixel = 0 }, page)
	corner(floorShadow, 22)
	local floor = new("Frame", { Name = "Floor", Position = UDim2.fromOffset(150, 214), Size = UDim2.fromOffset(760, 330), BackgroundColor3 = C("E2BF95"), BorderSizePixel = 0, ClipsDescendants = true }, page)
	corner(floor, 22)
	stroke(floor, 4)
	local mirror = new("Frame", { Name = "Mirror", Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C("D6EDF5"), BorderSizePixel = 0 }, floor)
	stroke(mirror, 4)
	text(mirror, "Label", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -28, 1, 0), FontFace = HEAD, TextSize = 12, Text = "PRACTICE ROOM · MIRROR" })
	-- planks
	for i = 1, 7 do
		new("Frame", { Name = "Plank" .. i, Position = UDim2.new(i / 8, 0, 0, 34), Size = UDim2.new(0, 2, 1, -34), BackgroundColor3 = C("D2A97A"), BorderSizePixel = 0 }, floor)
	end
	local marks = new("Frame", { Name = "Marks", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, floor)
	local tokens = new("Frame", { Name = "Tokens", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 }, floor)
	for i = 1, 7 do
		local colour = Build.MEMBER_COLOURS[i]
		local mark = new("Frame", { Name = "Mark" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(84, 84), BackgroundColor3 = colour, BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false }, marks)
		corner(mark, 42)
		stroke(mark, 4)
		local glow = new("Frame", { Name = "Glow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(104, 104), BackgroundColor3 = colour, BackgroundTransparency = 0.7, BorderSizePixel = 0, ZIndex = 0 }, mark)
		corner(glow, 52)
		local done = new("Frame", { Name = "Done", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = MINT, BorderSizePixel = 0, Visible = false, ZIndex = 5 }, mark)
		corner(done, 15)
		stroke(done, 3)
		text(done, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = "✓", ZIndex = 5 })

		local token = new("ImageButton", { Name = "Token" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.1 * i, 0.9), Size = UDim2.fromOffset(70, 70), BackgroundColor3 = colour, BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop, AutoButtonColor = false, Visible = false, ZIndex = 4 }, tokens)
		corner(token, 35)
		stroke(token, 4)
		local tag = new("Frame", { Name = "Tag", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(84, 20), BackgroundColor3 = colour, BorderSizePixel = 0, ZIndex = 5 }, token)
		corner(tag, 7)
		stroke(tag, 2.5)
		text(tag, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, Text = "MEMBER", ZIndex = 5 })
		new("UIScale", { Name = "Pop" }, token)
	end

	-- the trainees on the floor (their Dance)
	local panel = boxed(page, "Trainees", 930, 214, 326, 330, 22, 7, CREAM)
	text(panel, "Title", { Position = UDim2.fromOffset(16, 12), Size = UDim2.fromOffset(294, 22), FontFace = HEAD, TextSize = 15, Text = "TRAINEES ON THE FLOOR" })
	for i = 1, 3 do
		local row = new("Frame", { Name = "Row" .. i, Position = UDim2.fromOffset(16, 44 + (i - 1) * 76), Size = UDim2.fromOffset(294, 68), BackgroundTransparency = 1 }, panel)
		local thumb = new("ImageLabel", { Name = "Thumb", Position = UDim2.fromOffset(0, 4), Size = UDim2.fromOffset(46, 58), BackgroundColor3 = Build.MEMBER_COLOURS[i], BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop }, row)
		corner(thumb, 8)
		stroke(thumb, 3)
		text(row, "Who", { Position = UDim2.fromOffset(58, 8), Size = UDim2.fromOffset(236, 20), FontFace = HEAD, TextSize = 13, Text = "MEMBER · Rarity" })
		bar(row, "Bar", 58, 36, 190, 14, MINT)
		text(row, "Value", { Position = UDim2.fromOffset(254, 32), Size = UDim2.fromOffset(40, 20), FontFace = HEAD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Text = "0" })
	end
	new("Frame", { Name = "Rule", Position = UDim2.fromOffset(16, 274), Size = UDim2.fromOffset(294, 3), BackgroundColor3 = INK, BorderSizePixel = 0 }, panel)
	text(panel, "Foot", { Position = UDim2.fromOffset(16, 282), Size = UDim2.fromOffset(294, 34), TextSize = 13, TextWrapped = true, Text = "DANCE POWER 0 · 60% roster, 40% play" })

	-- the beat lane: beats slide left into the ring
	local lane = boxed(page, "Lane", 150, 566, 860, 96, 22, 7, NIGHT)
	lane.ClipsDescendants = true
	new("Frame", { Name = "Track", Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = CREAM, BackgroundTransparency = 0.65, BorderSizePixel = 0 }, lane)
	local ring = new("Frame", { Name = "Ring", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(108, 44), Size = UDim2.fromOffset(76, 76), BackgroundTransparency = 1, ZIndex = 3 }, lane)
	corner(ring, 38)
	stroke(ring, 5, YELLOW)
	new("UIScale", { Name = "Pop" }, ring)
	local beats = new("Frame", { Name = "Beats", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, lane)
	for i = 1, 12 do
		local b = new("Frame", { Name = "Beat" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(300 + i * 40, 44), Size = UDim2.fromOffset(34, 34), Rotation = 45, BackgroundColor3 = Build.MEMBER_COLOURS[(i - 1) % 5 + 1], BorderSizePixel = 0, Visible = false, ZIndex = 2 }, beats)
		corner(b, 7)
		stroke(b, 3)
	end
	text(lane, "Judge", { Position = UDim2.fromOffset(160, 4), Size = UDim2.fromOffset(200, 22), FontFace = HEAD, TextSize = 16, TextColor3 = MINT, Text = "", ZIndex = 4 })

	local hit = button(page, "Hit", 1146, 614, 220, 104, 16, PINK, "HIT", 34)
	hit.Label.Size = UDim2.new(1, 0, 0, 70)
	text(hit, "Sub", { Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 20), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = "tap · Space" })

	local hint = new("Frame", { Name = "Hint", Position = UDim2.fromOffset(150, 676), Size = UDim2.fromOffset(660, 30), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, page)
	corner(hint, 10)
	stroke(hint, 3)
	text(hint, "Label", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), TextSize = 13, Text = "Drag each trainee to their glowing mark before 8, then HIT as each beat crosses the ring" })
end

-- [[ Fan Meet (board 128c) ]]

-- a fan in the line: hair, head and body (the body is recoloured per fan)
local function fan(parent: Instance, name: string, x: number, y: number, s: number): Frame
	local w, h = math.floor(110 * s), math.floor(210 * s)
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, parent)
	local head = new("Frame", { Name = "Head", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(math.floor(64 * s), math.floor(64 * s)), BackgroundColor3 = SKIN, BorderSizePixel = 0, ZIndex = 2 }, f)
	corner(head, math.floor(20 * s))
	stroke(head, 3)
	local hair = new("Frame", { Name = "Hair", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -math.floor(5 * s)), Size = UDim2.fromOffset(math.floor(72 * s), math.floor(26 * s)), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 3 }, f)
	corner(hair, math.floor(14 * s))
	stroke(hair, 3)
	local body = new("Frame", { Name = "Body", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, math.floor(70 * s)), Size = UDim2.fromOffset(math.floor(106 * s), math.floor(140 * s)), BackgroundColor3 = PINK, BorderSizePixel = 0 }, f)
	corner(body, math.floor(26 * s))
	stroke(body, 3)
	local golden = new("Frame", { Name = "Golden", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, math.floor(120 * s)), Size = UDim2.fromOffset(110, 22), BackgroundColor3 = YELLOW, BorderSizePixel = 0, Visible = false, ZIndex = 4 }, f)
	corner(golden, 8)
	stroke(golden, 3)
	text(golden, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, Text = "GOLDEN FAN ×2", ZIndex = 4 })
	return f
end

local function fanMeet(root: Frame)
	local page = new("Frame", { Name = "FanMeet", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)

	local banner = boxed(page, "Banner", 150, 40, 980, 112, 18, 6, LILAC)
	text(banner, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 40, TextColor3 = CREAM, TextStrokeColor3 = INK, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Text = "FAN MEET" })

	-- your squad behind the desk
	local squad = new("Frame", { Name = "Squad", Position = UDim2.fromOffset(60, 226), Size = UDim2.fromOffset(330, 130), BackgroundTransparency = 1, Rotation = -2 }, page)
	for i = 1, 3 do
		local card = new("Frame", { Name = "Card" .. i, Position = UDim2.fromOffset((i - 1) * 104, 0), Size = UDim2.fromOffset(88, 118), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, squad)
		corner(card, 10)
		stroke(card, 3)
		local art = new("ImageLabel", { Name = "Art", Position = UDim2.fromOffset(5, 5), Size = UDim2.new(1, -10, 1, -26), BackgroundColor3 = Build.MEMBER_COLOURS[i], BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop }, card)
		corner(art, 6)
		stroke(art, 2)
		text(card, "Who", { Position = UDim2.new(0, 6, 1, -20), Size = UDim2.new(1, -12, 0, 18), FontFace = HEAD, TextSize = 9, Text = "MEMBER" })
	end
	local desk = new("Frame", { Name = "Desk", Position = UDim2.fromOffset(30, 350), Size = UDim2.fromOffset(400, 40), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, page)
	corner(desk, 10)
	stroke(desk, 4)

	-- the line: Fan1 is at the front, the rest queue to the right, smaller further back
	local line = new("Frame", { Name = "Line", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, page)
	local spots = { { 560, 214, 1 }, { 790, 222, 0.8 }, { 930, 232, 0.72 }, { 1050, 240, 0.65 }, { 1150, 246, 0.6 } }
	for i = #spots, 1, -1 do
		local s = spots[i]
		fan(line, "Fan" .. i, s[1], s[2], s[3])
	end

	-- the front fan's request and their patience
	local bubble = new("Frame", { Name = "Bubble", Position = UDim2.fromOffset(410, 206), Size = UDim2.fromOffset(160, 96), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 6, Visible = false }, page)
	corner(bubble, 18)
	stroke(bubble, 4)
	text(bubble, "Label", { Position = UDim2.fromOffset(6, 10), Size = UDim2.new(1, -12, 0, 56), FontFace = HEAD, TextSize = 20, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "HEART POSE", ZIndex = 6 })
	local patience = bar(bubble, "Patience", 12, 74, 136, 12, RED)
	patience.ZIndex = 6
	patience.Fill.ZIndex = 6
	new("UIScale", { Name = "Pop" }, bubble)

	local pop = text(page, "Pop", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 470), Size = UDim2.fromOffset(400, 50), FontFace = HEAD, TextSize = 34, TextColor3 = YELLOW, TextStrokeColor3 = INK, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 8 })
	new("UIScale", { Name = "Pop" }, pop)

	local actions = new("Frame", { Name = "Actions", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, page)
	for i, label in Build.ACTION_LABELS do
		local b = button(actions, "Action" .. i, 200 + (i - 1) * 240, 600, 200, 84, 14, Build.ACTION_COLOURS[i], label, 18)
		b.Label.Position = UDim2.fromOffset(0, 8)
		b.Label.Size = UDim2.new(1, 0, 0, 44)
		text(b, "Key", { Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 20), TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Text = `key {i}` })
	end

	local hint = new("Frame", { Name = "Hint", Position = UDim2.fromOffset(150, 676), Size = UDim2.fromOffset(560, 30), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, page)
	corner(hint, 10)
	stroke(hint, 3)
	text(hint, "Label", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), TextSize = 13, Text = "Tap the action the fan asks for before their bar runs out · keys 1–5" })
end

-- [[ The result card ]]

local function result(root: Frame)
	local page = new("Frame", { Name = "Result", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 40 }, root)
	new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = INK, BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 40 }, page)
	local card = boxed(page, "Card", 340, 110, 600, 500, 24, 8, CREAM)
	page.CardShadow.ZIndex = 40
	card.ZIndex = 41
	new("UIScale", { Name = "Pop" }, card)
	local band = new("Frame", { Name = "Band", Size = UDim2.new(1, 0, 0, 96), BackgroundColor3 = MINT, BorderSizePixel = 0, ZIndex = 41 }, card)
	corner(band, 20)
	stroke(band, 4)
	text(band, "Kicker", { Position = UDim2.fromOffset(24, 14), Size = UDim2.fromOffset(552, 20), TextSize = 14, Text = "REHEARSAL · FINISHED", ZIndex = 41 })
	text(band, "Title", { Position = UDim2.fromOffset(24, 36), Size = UDim2.fromOffset(552, 46), FontFace = HEAD, TextSize = 34, Text = "Nice work!", ZIndex = 41 })
	local stars = new("Frame", { Name = "Stars", Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 0, 70), BackgroundTransparency = 1, ZIndex = 41 }, card)
	for i = 1, 3 do
		local s = text(stars, "Star" .. i, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(220 + (i - 1) * 80, 35), Size = UDim2.fromOffset(72, 72), FontFace = HEAD, TextSize = 64, TextColor3 = SAND, TextStrokeColor3 = INK, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Text = STAR, ZIndex = 41 })
		new("UIScale", { Name = "Pop" }, s)
	end
	local tiles = { { "Play", "PLAY", LILAC }, { "Fans", "FANS", PINK }, { "XP", "XP", BLUE }, { "Coins", "COINS", YELLOW } }
	for i, t in tiles do
		local tile = new("Frame", { Name = t[1], Position = UDim2.fromOffset(24 + (i - 1) * 140, 188), Size = UDim2.fromOffset(128, 84), BackgroundColor3 = t[3], BorderSizePixel = 0, ZIndex = 41 }, card)
		corner(tile, 14)
		stroke(tile, 3)
		text(tile, "Label", { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 18), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Text = t[2], ZIndex = 41 })
		text(tile, "Value", { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 40), FontFace = HEAD, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, Text = "0", ZIndex = 41 })
	end
	text(card, "Train", { Position = UDim2.fromOffset(24, 284), Size = UDim2.fromOffset(552, 88), TextSize = 15, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Training: …", ZIndex = 41 })
	local again = button(card, "Again", 172, 430, 240, 64, 16, YELLOW, "AGAIN", 22)
	local back = button(card, "Back", 428, 430, 240, 64, 16, CREAM, "BACK TO STREET", 18)
	for _, b in { again, back, card.AgainShadow, card.BackShadow } do
		b.ZIndex = 41
		for _, d in b:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex = 41
			end
		end
	end
end

function Build.Build(frames: Instance)
	local old = frames:FindFirstChild("AgencyEvent")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "AgencyEvent", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, frames)
	top(root)
	rehearsal(root)
	fanMeet(root)
	result(root)
	return root
end

return Build
