--| Fan room UI builder
-- Builds the fan room's instances from design board "115 · Fan room":
--   Build.Bar(hud)       HUD.Room: the bar while you're in a room (centre, above the menu): the
--                        owner's Head, Title ("mina's room"), Likes (heart + count), then LIKE or
--                        EDIT ROOM (yours) and LEAVE (+ <name>Shadow), and Hint for edit mode
--   Build.Picker(frames) Frames.RoomCase: filling a case. Dim + Panel: Title, Close, NAME + CaseName
--                        (TextBox), Slots (S1–S3: Card, Drop (×), Plus), Cards (a VirtualGrid of
--                        Item: Card, Ring, Tick, Title, Line), Empty, SAVE / CLEAR. For a piece of
--                        furniture, Spots instead: the piece's card spots laid out as they are on
--                        it (the Spot template, cloned and placed by the controller: Plus, Card,
--                        Number, Drop, Fit (UIScale), Pick (the ring on the chosen spot)) + Tip
--   Build.Rooms(frames)  Frames.Rooms (board "116 · Fan room v2", A): your room (stats, who can
--                        visit, a live Preview, WALK IN, DECORATE / BUILD) and the room browser
--                        (search, Hot / Top / Liked / Friends / New, VISIT rows, SURPRISE ME)
--   Build.World(assets)  ReplicatedStorage.Assets.FanRoom.Trophy: a trophy for the shelf (Cup,
--                        Base, and a Label part with the trophy's name on a SurfaceGui), from
--                        ServerStorage.FanRoomProps (the Blender models, assets/Models/FanRoom)
-- Run once in Edit (an existing one is replaced):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("RoomController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   local i = game.ReplicatedStorage.Assets.ClientGui.Interface
--   B.Bar(i.HUD); B.Picker(i.Frames); B.Rooms(i.Frames); B.World(game.ReplicatedStorage.Assets); c:Destroy()
-- RoomController finds everything by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PINK = C("FF9EC4")
local RED = C("FF5A4E")
local LILAC = C("B9A6FF")
local BLUE = C("9ED8F5")
local MUTED = C("6B6480")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local WISH_ICON = "rbxassetid://128561196101904" -- a pink heart (assets/UI/HUD/Wishlist.png)
local CLOSE_ICON = "rbxassetid://118345756178429"

local Build = {}
Build.SLOTS = 3 -- the most cards a case holds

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
	local face = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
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

local function asTile(pc: Frame): Frame
	pc:SetAttribute("CardFx", "Tile")
	CardDecor.Build(pc, pc.Face, pc.Face.Photo)
	return pc
end

-- [[ The room bar ]]

function Build.Bar(hud: Instance)
	local old = hud:FindFirstChild("Room")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Room", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local W, H = 600, 74
	local x, y = 640 - W / 2, 498
	local bar = card(root, "Bar", x, y, W, H, CREAM, 18, 6)
	local head = new("ImageLabel", { Name = "Head", Position = UDim2.fromOffset(12, 11), Size = UDim2.fromOffset(52, 52), BackgroundColor3 = C("FFB3C7"), Image = "" }, bar)
	corner(head, 26)
	stroke(head, 3)
	text(bar, "Title", { Position = UDim2.fromOffset(76, 12), Size = UDim2.fromOffset(250, 24), TextSize = 19, TextTruncate = Enum.TextTruncate.AtEnd, Text = "mina's room" })
	local likes = new("Frame", { Name = "Likes", Position = UDim2.fromOffset(76, 40), Size = UDim2.fromOffset(250, 20), BackgroundTransparency = 1 }, bar)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(0, 1), BackgroundTransparency = 1, Image = WISH_ICON, ScaleType = Enum.ScaleType.Fit }, likes)
	text(likes, "Count", { Position = UDim2.fromOffset(24, 0), Size = UDim2.fromOffset(226, 20), FontFace = BODY, TextSize = 15, TextColor3 = MUTED, Text = "128 likes" })
	button(bar, "Like", 336, 14, 128, 46, PINK, "LIKE", 17)
	button(bar, "Edit", 336, 14, 128, 46, YELLOW, "EDIT ROOM", 15)
	button(bar, "Leave", 476, 14, 108, 46, CREAM, "LEAVE", 16)
	-- edit mode: what to do (over the bar)
	local hint = text(root, "Hint", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromOffset(640, y - 10), Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0.15, BackgroundColor3 = INK, TextColor3 = WHITE, FontFace = BODY, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = "Tap a case to fill it", Visible = false })
	corner(hint, 10)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, hint)
	root.Parent = hud
	return root
end

-- [[ The case picker ]]

function Build.Picker(frames: Instance)
	local old = frames:FindFirstChild("RoomCase")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "RoomCase", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local dim = new("TextButton", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("141028"), BackgroundTransparency = 0.35, BorderSizePixel = 0, AutoButtonColor = false, Text = "" }, root)
	dim:SetAttribute("NoButtonScale", true)
	local PW, PH = 760, 600
	local p = card(root, "Panel", 640 - PW / 2, 360 - PH / 2, PW, PH, CREAM, 22, 8)
	p.Active = true
	-- (over the Dim whatever order the clone to the client puts siblings in)
	root.PanelShadow.ZIndex = 2
	p.ZIndex = 3
	text(p, "Title", { Position = UDim2.fromOffset(26, 20), Size = UDim2.fromOffset(500, 30), TextSize = 24, Text = "TRIO CASE" })
	text(p, "Sub", { Position = UDim2.fromOffset(26, 50), Size = UDim2.fromOffset(500, 18), FontFace = BODY_BOLD, TextSize = 14, TextColor3 = MUTED, Text = "Pick up to 3 cards. Displaying doesn't unpin them." })
	local cs = new("Frame", { Name = "CloseShadow", Position = UDim2.fromOffset(PW - 64 + 3, 18 + 3), Size = UDim2.fromOffset(42, 42), BackgroundColor3 = INK }, p)
	corner(cs, 12)
	local close = new("ImageButton", { Name = "Close", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(PW - 64 + 21, 18 + 21), Size = UDim2.fromOffset(42, 42), BackgroundColor3 = RED, Image = "", AutoButtonColor = false, ZIndex = 2 }, p)
	corner(close, 12)
	stroke(close, 3)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Image = CLOSE_ICON, ZIndex = 3 }, close)

	-- the name
	text(p, "NameLabel", { Position = UDim2.fromOffset(26, 84), Size = UDim2.fromOffset(200, 14), FontFace = BODY, TextSize = 12, TextColor3 = MUTED, Text = "NAME (OPTIONAL)" })
	local box = new("TextBox", { Name = "CaseName", Position = UDim2.fromOffset(26, 102), Size = UDim2.fromOffset(300, 40), BackgroundColor3 = WHITE, FontFace = BODY, TextSize = 17, TextColor3 = INK, PlaceholderText = "My bias case", PlaceholderColor3 = C("A8A1B8"), Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left }, p)
	corner(box, 10)
	stroke(box, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, box)

	-- the case's slots (left column)
	local slots = new("Frame", { Name = "Slots", Position = UDim2.fromOffset(26, 160), Size = UDim2.fromOffset(300, 150), BackgroundTransparency = 1 }, p)
	for i = 1, Build.SLOTS do
		local s = new("Frame", { Name = "S" .. i, Position = UDim2.fromOffset((i - 1) * 100, 0), Size = UDim2.fromOffset(92, 132), BackgroundTransparency = 1 }, slots)
		local plus = text(s, "Plus", { Size = UDim2.fromOffset(88, 124), Position = UDim2.fromOffset(2, 4), BackgroundTransparency = 0, BackgroundColor3 = C("F3EEE0"), TextColor3 = C("A8A1B8"), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Text = "+" })
		corner(plus, 10)
		stroke(plus, 3, C("CFC3A6"))
		local pc = asTile(Photocard.Build(s, "Card", 88, 124))
		pc.Position = UDim2.fromOffset(2, 4)
		pc.Visible = false
		local rm = new("TextButton", { Name = "Drop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(84, 8), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = RED, FontFace = HEAD, TextSize = 14, TextColor3 = WHITE, Text = "×", AutoButtonColor = false, Visible = false, ZIndex = 8 }, s)
		corner(rm, 13)
		stroke(rm, 2.5)
	end
	-- a piece's spots, laid out as on the piece (the controller places a Spot for each one)
	local spots = new("Frame", { Name = "Spots", Position = UDim2.fromOffset(26, 84), Size = UDim2.fromOffset(300, 380), BackgroundColor3 = C("F3EEE0"), BorderSizePixel = 0, Visible = false }, p)
	corner(spots, 14)
	stroke(spots, 3, C("CFC3A6"))
	local spot = new("TextButton", { Name = "Spot", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(92, 128), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false }, spots)
	new("UIScale", { Name = "Fit", Scale = 1 }, spot)
	spot:SetAttribute("NoButtonScale", true) -- (its UIScale is its size: ButtonScale would take it over)
	local sp = text(spot, "Plus", { Size = UDim2.fromOffset(88, 124), Position = UDim2.fromOffset(2, 2), BackgroundTransparency = 0, BackgroundColor3 = WHITE, TextColor3 = C("A8A1B8"), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Text = "+" })
	corner(sp, 10)
	stroke(sp, 3, C("CFC3A6"))
	local spc = asTile(Photocard.Build(spot, "Card", 88, 124))
	spc.Position = UDim2.fromOffset(2, 2)
	spc.Visible = false
	local pick = new("Frame", { Name = "Pick", Position = UDim2.fromOffset(-3, -3), Size = UDim2.fromOffset(98, 134), BackgroundTransparency = 1, Visible = false, ZIndex = 7 }, spot)
	corner(pick, 13)
	stroke(pick, 5, C("2F9E5B"))
	local num = text(spot, "Number", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 0, BackgroundColor3 = YELLOW, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "1", ZIndex = 8 })
	corner(num, 12)
	stroke(num, 2.5)
	local drop = new("TextButton", { Name = "Drop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(84, 10), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = RED, FontFace = HEAD, TextSize = 15, TextColor3 = WHITE, Text = "×", AutoButtonColor = false, Visible = false, ZIndex = 8 }, spot)
	corner(drop, 14)
	stroke(drop, 2.5)
	text(p, "Tip", { Position = UDim2.fromOffset(26, 472), Size = UDim2.fromOffset(300, 34), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Tap a spot, then a card to put it there. Tap two spots to swap them.", Visible = false })
	text(p, "Count", { Position = UDim2.fromOffset(26, 300), Size = UDim2.fromOffset(300, 18), FontFace = BODY, TextSize = 14, TextColor3 = MUTED, Text = "2 / 3 picked" })
	button(p, "Save", 26, PH - 84, 140, 50, MINT, "SAVE", 18)
	button(p, "Clear", 180, PH - 84, 140, 50, CREAM, "EMPTY IT", 15)

	-- your cards (right): rarest first
	local panel = new("Frame", { Name = "Right", Position = UDim2.fromOffset(350, 84), Size = UDim2.fromOffset(PW - 376, PH - 104), BackgroundColor3 = C("F3EEE0"), BorderSizePixel = 0 }, p)
	corner(panel, 14)
	stroke(panel, 3, C("CFC3A6"))
	text(panel, "Heading", { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(300, 16), FontFace = BODY, TextSize = 13, TextColor3 = MUTED, Text = "YOUR CARDS · RAREST FIRST" })
	local scroll = new("ScrollingFrame", {
		Name = "Cards",
		Position = UDim2.fromOffset(4, 32),
		Size = UDim2.fromOffset(PW - 376 - 8, PH - 104 - 38), -- (offsets: VirtualGrid scales from Size.X.Offset)
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = INK,
	}, panel)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(86, 144), CellPadding = UDim2.fromOffset(4, 8), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
	new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8) }, scroll)
	local item = new("TextButton", { Name = "Item", Size = UDim2.fromOffset(88, 144), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false }, scroll)
	local ring = new("Frame", { Name = "Ring", Position = UDim2.fromOffset(2, 0), Size = UDim2.fromOffset(84, 114), BackgroundTransparency = 1, Visible = false }, item)
	corner(ring, 12)
	stroke(ring, 4, C("2F9E5B"))
	local pc = asTile(Photocard.Build(item, "Card", 78, 108))
	pc.Position = UDim2.fromOffset(5, 3)
	local tick = text(item, "Tick", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(74, 8), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 0, BackgroundColor3 = MINT, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "✓", Visible = false, ZIndex = 6 })
	corner(tick, 11)
	stroke(tick, 2.5)
	text(item, "Title", { Position = UDim2.fromOffset(0, 114), Size = UDim2.fromOffset(88, 15), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Member" })
	text(item, "Line", { Position = UDim2.fromOffset(0, 129), Size = UDim2.fromOffset(88, 13), FontFace = BODY_BOLD, TextSize = 11, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Lucky Draw" })
	text(panel, "Empty", { Position = UDim2.fromOffset(20, 180), Size = UDim2.new(1, -40, 0, 60), TextSize = 16, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Text = "Open a pack to get cards to show off", Visible = false })

	root.Parent = frames
	return root
end

-- [[ The trophy ]]

function Build.World(assets: Instance)
	local ServerStorage = game:GetService("ServerStorage")
	local src = ServerStorage.FanRoomProps.Trophy
	local old = assets:FindFirstChild("FanRoom")
	if old then
		old:Destroy()
	end
	local folder = new("Folder", { Name = "FanRoom" }, assets)
	local m = new("Model", { Name = "Trophy" }, folder)
	local cfb, size = src:GetBoundingBox()
	for _, mp in src:GetChildren() do
		local c = mp:Clone()
		local key = mp.Name:match("_(%w+)$")
		c.Name = key
		c.Anchored = true
		c.CanCollide = false
		c.Material = Enum.Material.SmoothPlastic -- (Metal went dark in the room's soft light)
		c.Color = if key == "Cup" then YELLOW else C("3A3550")
		local rel = cfb:ToObjectSpace(mp.CFrame)
		c.CFrame = CFrame.new(rel.Position + Vector3.new(0, size.Y / 2, 0))
		c.Parent = m
	end
	-- the name, on a plate in front of the base
	local plate = new("Part", {
		Name = "Label",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		Transparency = 1,
		Size = Vector3.new(2.2, 0.42, 0.05),
		CFrame = CFrame.new(0, 0.21, 0.75) * CFrame.Angles(0, math.pi, 0),
	}, m)
	-- a cream chip on the shelf's lip (readable from across the room)
	local g = new("SurfaceGui", { Name = "Gui", Face = Enum.NormalId.Front, CanvasSize = Vector2.new(220, 42), LightInfluence = 0 }, plate)
	local chip = text(g, "Text", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = CREAM, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Text = "12 ALBUMS" })
	corner(chip, 10)
	stroke(chip, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5) }, chip)
	m.PrimaryPart = m:FindFirstChild("Base")
	return folder
end

-- [[ The Rooms screen ]]

-- a small pill chip (privacy, the list tabs); a TextButton, so it can be tapped
local function chipButton(parent: Instance, name: string, x: number, y: number, w: number, label: string): TextButton
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + 14), Size = UDim2.fromOffset(w, 28), BackgroundColor3 = WHITE, AutoButtonColor = false, FontFace = BODY, TextSize = 14, TextColor3 = INK, Text = label, ZIndex = 2 }, parent)
	corner(b, 9)
	stroke(b, 2.5)
	return b
end

-- Frames.Rooms (design board "116 · Fan room v2", A): Mine (your room: Title, Stats, the
-- privacy chips Anyone / Friends / Me, Preview (a ViewportFrame of your room), WALK IN,
-- DECORATE + BUILD with SOON chips) and Browse (Search, the tabs Hot / Top / Liked / Friends /
-- New, List (Row template: Head, Name, Likes, Status, Visit), Empty, SURPRISE ME), Close
function Build.Rooms(frames: Instance)
	local old = frames:FindFirstChild("Rooms")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Rooms", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local dim = new("TextButton", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("141028"), BackgroundTransparency = 0.2, BorderSizePixel = 0, AutoButtonColor = false, Text = "" }, root)
	dim:SetAttribute("NoButtonScale", true)
	text(root, "Heading", { Position = UDim2.fromOffset(100, 58), Size = UDim2.fromOffset(500, 40), TextSize = 32, TextColor3 = WHITE, Text = "FAN ROOMS", ZIndex = 2 })
	local cs = new("Frame", { Name = "CloseShadow", Position = UDim2.fromOffset(1134 + 3, 56 + 3), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = INK, ZIndex = 2 }, root)
	corner(cs, 13)
	local close = new("ImageButton", { Name = "Close", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(1134 + 23, 56 + 23), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = RED, Image = "", AutoButtonColor = false, ZIndex = 3 }, root)
	corner(close, 13)
	stroke(close, 3)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = CLOSE_ICON, ZIndex = 4 }, close)

	-- your room
	local mine = card(root, "Mine", 100, 116, 560, 520, CREAM, 22, 8)
	root.MineShadow.ZIndex = 2
	mine.ZIndex = 3
	text(mine, "Kicker", { Position = UDim2.fromOffset(22, 18), Size = UDim2.fromOffset(200, 14), FontFace = BODY, TextSize = 13, TextColor3 = MUTED, Text = "YOUR ROOM" })
	text(mine, "Title", { Position = UDim2.fromOffset(22, 34), Size = UDim2.fromOffset(300, 30), TextSize = 23, TextTruncate = Enum.TextTruncate.AtEnd, Text = "WrathValor's room" })
	local stats = new("Frame", { Name = "Stats", Position = UDim2.fromOffset(22, 70), Size = UDim2.fromOffset(300, 20), BackgroundTransparency = 1 }, mine)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(0, 1), BackgroundTransparency = 1, Image = WISH_ICON, ScaleType = Enum.ScaleType.Fit }, stats)
	text(stats, "Text", { Position = UDim2.fromOffset(24, 0), Size = UDim2.fromOffset(276, 20), FontFace = BODY, TextSize = 15, Text = "128 likes · 342 visits · #4 this week" })
	text(mine, "PrivacyLabel", { Position = UDim2.fromOffset(338, 18), Size = UDim2.fromOffset(200, 14), FontFace = BODY, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "WHO CAN VISIT" })
	local privacy = new("Frame", { Name = "Privacy", Position = UDim2.fromOffset(318, 40), Size = UDim2.fromOffset(220, 30), BackgroundTransparency = 1 }, mine)
	chipButton(privacy, "Anyone", 0, 0, 72, "Anyone")
	chipButton(privacy, "Friends", 78, 0, 72, "Friends")
	chipButton(privacy, "Me", 156, 0, 64, "Only me")
	local preview = new("ViewportFrame", { Name = "Preview", Position = UDim2.fromOffset(22, 104), Size = UDim2.fromOffset(508, 300), BackgroundColor3 = C("F6EEFF"), Ambient = C("C8C0D8"), LightColor = C("FFF6EE"), LightDirection = Vector3.new(-0.4, -1, -0.6) }, mine)
	corner(preview, 14)
	stroke(preview, 3)
	button(mine, "WalkIn", 22, 424, 160, 58, YELLOW, "WALK IN", 18)
	button(mine, "Decorate", 196, 424, 160, 58, LILAC, "DECORATE", 16)
	button(mine, "BuildRoom", 370, 424, 160, 58, BLUE, "BUILD", 16) -- (not "Build": the module)

	-- the browser
	local browse = card(root, "Browse", 690, 116, 490, 520, CREAM, 22, 8)
	root.BrowseShadow.ZIndex = 2
	browse.ZIndex = 3
	text(browse, "Title", { Position = UDim2.fromOffset(20, 18), Size = UDim2.fromOffset(300, 28), TextSize = 22, Text = "VISIT A ROOM" })
	local search = new("TextBox", { Name = "Search", Position = UDim2.fromOffset(20, 54), Size = UDim2.fromOffset(450, 38), BackgroundColor3 = WHITE, FontFace = BODY, TextSize = 16, TextColor3 = INK, PlaceholderText = "Find someone's room (their username)", PlaceholderColor3 = C("A8A1B8"), Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 2 }, browse)
	corner(search, 10)
	stroke(search, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, search)
	local tabs = new("Frame", { Name = "Tabs", Position = UDim2.fromOffset(20, 102), Size = UDim2.fromOffset(450, 30), BackgroundTransparency = 1 }, browse)
	local x = 0
	for _, t in { { "Hot", 58 }, { "Top", 56 }, { "Liked", 66 }, { "Friends", 80 }, { "New", 56 } } do
		chipButton(tabs, t[1], x, 0, t[2], t[1])
		x += t[2] + 8
	end
	local list = new("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(8, 142), Size = UDim2.fromOffset(474, 300), BackgroundTransparency = 1, BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6, ScrollBarImageColor3 = INK }, browse)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)
	local row = new("Frame", { Name = "Row", Size = UDim2.fromOffset(460, 52), BackgroundTransparency = 1, Visible = false }, list)
	new("Frame", { Name = "Line", Position = UDim2.new(0, 10, 1, -2), Size = UDim2.new(1, -20, 0, 2), BackgroundColor3 = C("EDE6D8"), BorderSizePixel = 0 }, row)
	local head = new("ImageLabel", { Name = "Head", Position = UDim2.fromOffset(12, 8), Size = UDim2.fromOffset(36, 36), BackgroundColor3 = C("FFB3C7"), Image = "" }, row)
	corner(head, 18)
	stroke(head, 2.5)
	text(row, "PlayerName", { Position = UDim2.fromOffset(58, 6), Size = UDim2.fromOffset(250, 20), FontFace = BODY, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, Text = "hanniholic" })
	local likes = new("Frame", { Name = "Likes", Position = UDim2.fromOffset(58, 27), Size = UDim2.fromOffset(250, 18), BackgroundTransparency = 1 }, row)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, likes)
	new("ImageLabel", { Name = "Icon", Size = UDim2.fromOffset(15, 15), BackgroundTransparency = 1, Image = WISH_ICON, ScaleType = Enum.ScaleType.Fit, LayoutOrder = 1 }, likes)
	text(likes, "Count", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), FontFace = BODY, TextSize = 13, Text = "412", LayoutOrder = 2 })
	local status = text(likes, "Status", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), BackgroundTransparency = 0, BackgroundColor3 = MINT, FontFace = BODY, TextSize = 11, Text = "online", LayoutOrder = 3 })
	corner(status, 6)
	stroke(status, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, status)
	local vs = new("Frame", { Name = "VisitShadow", Position = UDim2.fromOffset(366 + 3, 10 + 3), Size = UDim2.fromOffset(80, 32), BackgroundColor3 = INK, BorderSizePixel = 0 }, row)
	corner(vs, 10)
	local visit = new("TextButton", { Name = "Visit", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(366 + 40, 10 + 16), Size = UDim2.fromOffset(80, 32), BackgroundColor3 = YELLOW, AutoButtonColor = false, FontFace = HEAD, TextSize = 13, TextColor3 = INK, Text = "VISIT", ZIndex = 2 }, row)
	corner(visit, 10)
	stroke(visit, 2.5)
	text(browse, "Empty", { Position = UDim2.fromOffset(30, 250), Size = UDim2.fromOffset(430, 60), FontFace = BODY, TextSize = 16, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Text = "Loading rooms…", Visible = false })
	button(browse, "Surprise", 155, 452, 180, 48, PINK, "SURPRISE ME", 15)

	root.Parent = frames
	return root
end

return Build
