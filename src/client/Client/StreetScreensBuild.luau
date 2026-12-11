--| StreetScreens UI builder (the big screen's photocard flex)
-- Adds to the Jumbotron (Map.Landmarks.BigScreen.SurfaceGui.Jumbotron.Content, 600 × 272 under
-- its UIScale) the pieces Client/StreetScreens fills in:
--   SlideShowcase  (design board "69b") Slot1–4: Card (a Modules/UI/Photocard), Head (headshot
--                  bubble), PlayerName, Line (member · album), Chip (the rarity)
--   Takeover       (design board "69c") over the panel for a big pull: Bg, Bits (confetti),
--                  Kicker, Head, PlayerName, Headline, Line, Serial, Card (a big Photocard)
--   SlideTopPulls  (design board "112") Build.TopPulls, below
-- Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("StreetScreensBuild", true)
--   local c = m:Clone(); c.Parent = m.Parent
--   require(c).Flex(workspace.Map.Landmarks.BigScreen.SurfaceGui.Jumbotron.Content); c:Destroy()
-- Vibrant (design board "102b · Big screen v3") lays the neon look over the built screen, keeping
-- every name the client uses: a dark bezel, the panel as a full-bleed gradient (Face.Sheen, whose
-- colours Client/StreetScreens sets per slide), an ink kicker tag, white headings with an ink
-- edge, white text wherever it sits straight on the gradient, and a Ticker of recent highlights
-- along the bottom. Safe to run again:
--   require(c).Vibrant(workspace.Map.Landmarks.BigScreen.SurfaceGui.Jumbotron)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("F1ECF4")
local YELLOW = C("FFE07A")
local MUTED = C("6B6480")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local TAKEOVER_Z = 20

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
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

local function chip(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, BackgroundColor3 = YELLOW, FontFace = BODY, TextSize = 9, Text = "LUCKY DRAW" }
	for k, v in props do
		base[k] = v
	end
	local c = text(parent, name, base)
	corner(c, 4)
	stroke(c, 1.5)
	new("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }, c)
	return c
end

local function head(parent: Instance, name: string, x: number, y: number, d: number, z: number): ImageLabel
	local h = new("ImageLabel", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(d, d), BackgroundColor3 = C("DCD3FF"), Image = "", ZIndex = z }, parent)
	corner(h, d // 2)
	stroke(h, 2)
	return h
end

local function raise(root: Instance, by: number)
	for _, d in root:GetDescendants() do
		if d:IsA("GuiObject") then
			d.ZIndex += by
		end
	end
	if root:IsA("GuiObject") then
		root.ZIndex += by
	end
end

function Build.Flex(content: Instance)
	for _, n in { "SlideShowcase", "Takeover" } do
		local old = content:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end

	-- SHOWCASE: four flex cards
	local slide = new("Frame", { Name = "SlideShowcase", Size = UDim2.fromOffset(600, 272), BackgroundTransparency = 1, Visible = false }, content)
	local SLOT_W = 130
	for i = 1, 4 do
		local slot = new("Frame", { Name = "Slot" .. i, Position = UDim2.fromOffset(40 + (i - 1) * SLOT_W, 94), Size = UDim2.fromOffset(SLOT_W, 168), BackgroundTransparency = 1 }, slide)
		local pc = Photocard.Build(slot, "Card", 74, 98, ({ -3, 1, -1, 3 })[i])
		pc.Position = UDim2.fromOffset((SLOT_W - 74) / 2, 4)
		head(slot, "Head", (SLOT_W - 74) / 2 - 10, -4, 24, 8)
		text(slot, "PlayerName", { Position = UDim2.fromOffset(0, 106), Size = UDim2.fromOffset(SLOT_W, 15), FontFace = HEAD, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Player" })
		text(slot, "Line", { Position = UDim2.fromOffset(0, 121), Size = UDim2.fromOffset(SLOT_W, 12), TextSize = 9, TextColor3 = MUTED, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Member · Album" })
		chip(slot, "Chip", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(SLOT_W / 2, 136), Size = UDim2.fromOffset(0, 14) })
	end

	-- the big-pull takeover, over the panel (the Tag stays on top)
	local t = new("Frame", { Name = "Takeover", Size = UDim2.fromOffset(600, 272), BackgroundTransparency = 1, Visible = false }, content)
	local bg = new("Frame", { Name = "Bg", Position = UDim2.fromOffset(14, 24), Size = UDim2.fromOffset(576, 240), BackgroundColor3 = C("FFFFFF") }, t)
	corner(bg, 18)
	stroke(bg, 3)
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, CREAM),
			ColorSequenceKeypoint.new(0.45, C("FFF3B8")),
			ColorSequenceKeypoint.new(0.7, YELLOW),
			ColorSequenceKeypoint.new(1, CREAM),
		}),
	}, bg)
	local bits = new("Frame", { Name = "Bits", Size = UDim2.fromOffset(600, 272), BackgroundTransparency = 1 }, t)
	-- (round the edges, clear of the text and the card)
	for k, spec in { { 28, 40, "FF9EC4", 20 }, { 24, 130, "A7E9B8", -30 }, { 30, 228, "9ED8F5", 40 }, { 360, 38, "B9A6FF", -15 }, { 372, 214, "FF9EC4", 35 }, { 540, 48, "FFE07A", -40 }, { 556, 150, "B9A6FF", 10 }, { 540, 234, "A7E9B8", 25 } } do
		local b = new("Frame", { Name = "Bit" .. k, Position = UDim2.fromOffset(spec[1], spec[2]), Size = UDim2.fromOffset(7, 10), Rotation = spec[4], BackgroundColor3 = C(spec[3]) }, bits)
		corner(b, 2)
		stroke(b, 1.5)
	end
	text(t, "Kicker", { Position = UDim2.fromOffset(44, 60), Size = UDim2.fromOffset(280, 14), FontFace = HEAD, TextSize = 10, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "JUST NOW ON THIS SERVER" })
	head(t, "Head", 44, 78, 34, 1)
	text(t, "PlayerName", { Position = UDim2.fromOffset(86, 78), Size = UDim2.fromOffset(250, 34), FontFace = HEAD, TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Player" })
	text(t, "Headline", { Position = UDim2.fromOffset(44, 120), Size = UDim2.fromOffset(300, 64), FontFace = HEAD, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Text = "PULLED A SIGNED POLAROID!" })
	text(t, "Line", { Position = UDim2.fromOffset(44, 192), Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Text = "V · BTS · Proof" })
	chip(t, "Serial", { Position = UDim2.fromOffset(44, 214), Size = UDim2.fromOffset(0, 18), BackgroundColor3 = INK, TextColor3 = YELLOW, TextSize = 11, Text = "#7" })
	local card = Photocard.Build(t, "Card", 126, 168, 4)
	card.Position = UDim2.fromOffset(392, 58)
	raise(t, TAKEOVER_Z)
	local tag = content:FindFirstChild("Tag")
	if tag then
		raise(tag, TAKEOVER_Z + 20 - tag.ZIndex)
	end
	return slide, t
end

-- TOP PULLS THIS HOUR (design board "112 · Rare-pull feed", A): the hour's best pulls across
-- every server, Engine/TopPulls. SlideTopPulls Slot1–5: Card (a Modules/UI/Photocard), Rank (its
-- place), PlayerName, Line (member · group), Chip (rarity + serial), Where (here / another
-- server), and Open (shown on the first empty slot: "#n is open"). White text with an ink edge,
-- straight on the slide's gradient. Run once in Edit (again = replaced), then save:
--   require(c).TopPulls(workspace.Map.Landmarks.BigScreen.SurfaceGui.Jumbotron.Content)
function Build.TopPulls(content: Instance)
	local old = content:FindFirstChild("SlideTopPulls")
	if old then
		old:Destroy()
	end
	local slide = new("Frame", { Name = "SlideTopPulls", Size = UDim2.fromOffset(600, 272), BackgroundTransparency = 1, Visible = false }, content)
	local SLOT_W, CARD_W, CARD_H = 108, 70, 94
	local white = Color3.new(1, 1, 1)
	local function popped(l: TextLabel)
		l.TextColor3 = white
		l.TextStrokeColor3 = INK
		l.TextStrokeTransparency = 0
	end
	for i = 1, 5 do
		local slot = new("Frame", { Name = "Slot" .. i, Position = UDim2.fromOffset(30 + (i - 1) * SLOT_W, 92), Size = UDim2.fromOffset(SLOT_W, 166), BackgroundTransparency = 1 }, slide)
		local pc = Photocard.Build(slot, "Card", CARD_W, CARD_H, ({ -3, 1, -1, 2, -2 })[i])
		pc.Position = UDim2.fromOffset((SLOT_W - CARD_W) / 2, 4)
		local rank = text(slot, "Rank", { Position = UDim2.fromOffset((SLOT_W - CARD_W) / 2 - 9, -4), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 0, BackgroundColor3 = INK, FontFace = HEAD, TextSize = 12, TextColor3 = white, Text = tostring(i), ZIndex = 8 })
		corner(rank, 11)
		new("UIStroke", { Color = white, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, rank)
		popped(text(slot, "PlayerName", { Position = UDim2.fromOffset(0, 102), Size = UDim2.fromOffset(SLOT_W, 15), FontFace = HEAD, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Player" }))
		popped(text(slot, "Line", { Position = UDim2.fromOffset(0, 117), Size = UDim2.fromOffset(SLOT_W, 12), TextSize = 9.5, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Member · Group" }))
		chip(slot, "Chip", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(SLOT_W / 2, 132), Size = UDim2.fromOffset(0, 14), Text = "FANSIGN #12" })
		popped(text(slot, "Where", { Position = UDim2.fromOffset(0, 148), Size = UDim2.fromOffset(SLOT_W, 11), TextSize = 8.5, Text = "another server" }))
		-- the first empty place, as a dare
		local open = new("Frame", { Name = "Open", Position = UDim2.fromOffset((SLOT_W - CARD_W) / 2 - 4, 4), Size = UDim2.fromOffset(CARD_W + 8, CARD_H + 30), BackgroundColor3 = white, BackgroundTransparency = 0.8, Visible = false }, slot)
		corner(open, 10)
		new("UIStroke", { Color = white, Thickness = 2, Transparency = 0.1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, open)
		popped(text(open, "Place", { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 22), FontFace = HEAD, TextSize = 18, Text = "#" .. i }))
		popped(text(open, "Dare", { Position = UDim2.fromOffset(6, 50), Size = UDim2.new(1, -12, 0, 60), TextSize = 10, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "is open: pull a Fansign or better this hour" }))
	end
	return slide
end

-- ------------------------------ Vibrant pass ------------------------------- --

local BEZEL = C("0B0816")
local STICKER = C("FFE600")
local DOT_TILE = "rbxassetid://81780873730574" -- assets/ui/DotTile.png (white dot, 64 px tile)

local function pop(l: TextLabel)
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeColor3 = INK
	l.TextStrokeTransparency = 0
end

-- text with nothing opaque behind it between itself and Content sits on the gradient
local function onGradient(l: TextLabel, content: Instance): boolean
	local p: Instance? = l
	while p and p ~= content do
		if p:IsA("GuiObject") and p.BackgroundTransparency < 0.5 then
			return false
		end
		if p.Name == "Takeover" or p.Name == "Tag" then
			return false
		end
		p = p.Parent
	end
	return true
end

function Build.Vibrant(jumbotron: Frame)
	local content = jumbotron.Content
	jumbotron.BackgroundColor3 = BEZEL

	local panel = content.Panel
	panel.Shadow.BackgroundColor3 = C("3A3550")
	local face = panel.Face
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	local sheen = face:FindFirstChild("Sheen") or new("UIGradient", { Name = "Sheen" }, face)
	sheen.Rotation = 20
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, C("FF3D9A")),
		ColorSequenceKeypoint.new(0.55, C("8B6CFF")),
		ColorSequenceKeypoint.new(1, C("2F7DFF")),
	})

	-- the tag: an ink kicker with yellow letters
	local tag = content.Tag
	tag.Label.BackgroundColor3 = INK
	tag.Label.TextColor3 = STICKER
	tag.Shadow.BackgroundColor3 = BEZEL
	tag.Label.Rotation = 0 -- straight (the v2 tag leant -2°)
	tag.Shadow.Rotation = 0

	-- the dot grid: one tiled image over the gradient, under every slide (assets/ui/DotTile.png)
	local dots = face:FindFirstChild("Dots") or new("ImageLabel", { Name = "Dots" }, face)
	dots.Size = UDim2.fromScale(1, 1)
	dots.BackgroundTransparency = 1
	dots.Image = DOT_TILE
	dots.ImageTransparency = 0.6
	dots.ScaleType = Enum.ScaleType.Tile
	dots.TileSize = UDim2.fromOffset(14, 14)
	dots.ZIndex = 1 -- (0 doesn't draw; the slides are siblings of the Panel, above it anyway)
	local round = face:FindFirstChildOfClass("UICorner")
	if round and not dots:FindFirstChildOfClass("UICorner") then
		round:Clone().Parent = dots
	end

	for _, d in content:GetDescendants() do
		if d:IsA("TextLabel") and onGradient(d, content) then
			pop(d)
		end
	end

	-- the ticker: recent highlights scrolling along the bottom of the panel
	local old = content:FindFirstChild("Ticker")
	if old then
		old:Destroy()
	end
	local ticker = new("Frame", { Name = "Ticker", Position = UDim2.fromOffset(16, 24 + 236 - 20), Size = UDim2.fromOffset(568, 20), BackgroundColor3 = INK, BackgroundTransparency = 0.08, ClipsDescendants = true, ZIndex = 15, Visible = false }, content)
	new("UICorner", { CornerRadius = UDim.new(0, 6) }, ticker)
	text(ticker, "Text", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 568, 0.5, 0),
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 12,
		TextColor3 = STICKER,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "★ mochi_jjang pulled V · Proof POLAROID #7      ★ hanniholic came back from 0–3",
		ZIndex = 16,
	})
	return ticker
end

return Build
