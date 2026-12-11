--| Ranks UI builder
-- Builds Interface.Frames.Ranks from design board "132j · Ranked · info screen": every tier,
-- its divisions and season-end title, your rank, and how SP moves. Run once in Studio Edit mode
-- (an existing Ranks frame is replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.RanksController.Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Ranks(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
-- Interface.Frames.Ranks (RanksController):
--   Backdrop, Header (Kicker, Title, Hint, Close), Tabs.Duel / Tabs.Encore (+ shadows, Label)
--   You: Kind, Emblem, Tier, SP, From, To, Bar.Fill, ToGo, Stat1–3 (Label, Value), Board (Label:
--     to Events › Ranked Season 1's Leaderboard, Build.BoardButton), Ends.Label
--   Ladder.<Tier> (Trainee … Legend, + shadows): Band.Emblem, TierName, Min, Div1–3 (Label, Value),
--     Reward.Label, You (the "YOU" sticker, on your tier)
--   Info.How / Info.Protection / Info.End (+ shadows): Band.Title, Body (rich text)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local SAND = C("EDE7DC")
local DASH = C("D8D0BE")
local YELLOW = C("FFE07A")
local PINK = C("FF9EC4")
local MINT = C("A7E9B8")
local BLUE = C("9ED8F5")
local RED = C("FF5A4E")
local MUTED = C("6B6480")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local CLOSE_ICON = "rbxassetid://118345756178429"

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

local function stroke(p: Instance, t: number, colour: Color3?, transparency: number?)
	new("UIStroke", { Color = colour or INK, Thickness = t, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a box with a hard ink shadow (<name>Shadow), by its top-left corner; buttons centre-anchored
local function boxed(parent: Instance, className: string, name: string, x: number, y: number, w: number, h: number, r: number, drop: number, props: { [string]: any }, line: number?): any
	local centre = className == "TextButton"
	local anchor = if centre then Vector2.new(0.5, 0.5) else Vector2.zero
	local ox, oy = if centre then w / 2 else 0, if centre then h / 2 else 0
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = anchor, Position = UDim2.fromOffset(x + ox + drop, y + oy + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local base = { Name = name, AnchorPoint = anchor, Position = UDim2.fromOffset(x + ox, y + oy), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0 }
	for k, v in props do
		base[k] = v
	end
	local b = new(className, base, parent)
	corner(b, r)
	stroke(b, line or 4)
	return b
end

-- a coloured top band, round at the top and square under, with the ink line
local function band(parent: Instance, name: string, w: number, h: number, colour: Color3, r: number): Frame
	local b = new("Frame", { Name = name, Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(b, r)
	new("Frame", { Name = "Square", Position = UDim2.fromOffset(0, h - r), Size = UDim2.fromOffset(w, r), BackgroundColor3 = colour, BorderSizePixel = 0 }, b)
	new("Frame", { Name = "Line", Position = UDim2.fromOffset(0, h - 4), Size = UDim2.fromOffset(w, 4), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, b)
	return b
end

local function pill(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, label: string, size: number?): Frame
	local p = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(p, h // 2)
	stroke(p, 3)
	text(p, "Label", { Size = UDim2.fromScale(1, 1), FontFace = BODY, TextSize = size or 11, TextXAlignment = Enum.TextXAlignment.Center, Text = label })
	return p
end

function Build.Ranks(frames: Instance)
	local old = frames:FindFirstChild("Ranks")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Ranks", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local src = frames:FindFirstChild("Binder") and frames.Binder:FindFirstChild("Backdrop")
	if src then
		src:Clone().Parent = root
	else
		local bd = new("Frame", { Name = "Backdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, root)
		bd.Active = true
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C("3B2F66"), C("221C36")) }, bd)
	end

	-- header
	local header = new("Frame", { Name = "Header", Size = UDim2.fromOffset(1280, 100), BackgroundTransparency = 1 }, root)
	text(header, "Kicker", { Position = UDim2.fromOffset(40, 26), Size = UDim2.fromOffset(320, 16), TextSize = 13, TextColor3 = CREAM, TextTransparency = 0.3, Text = "RANKED · SEASON" })
	text(header, "Title", { Position = UDim2.fromOffset(40, 44), Size = UDim2.fromOffset(320, 44), FontFace = HEAD, TextSize = 36, TextColor3 = CREAM, Text = "Ranks" })
	text(header, "Hint", { Position = UDim2.fromOffset(640, 44), Size = UDim2.fromOffset(460, 40), TextSize = 13, TextColor3 = CREAM, TextTransparency = 0.3, Text = "Duel and Encore each have their own rank and SP." })
	local close = boxed(header, "TextButton", "Close", 1188, 36, 52, 52, 14, 4, { BackgroundColor3 = RED, Text = "", AutoButtonColor = false })
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = CLOSE_ICON }, close)

	local tabs = new("Frame", { Name = "Tabs", Size = UDim2.fromOffset(1280, 100), BackgroundTransparency = 1 }, root)
	for i, t in { { "Duel", "DUEL", 104 }, { "Encore", "ENCORE", 124 } } do
		local x = if i == 1 then 372 else 372 + 104 + 12
		local b = boxed(tabs, "TextButton", t[1], x, 44, t[3], 40, 12, 3, { BackgroundColor3 = PINK, Text = "", AutoButtonColor = false }, 3)
		text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = t[2] })
	end

	-- your rank
	local you = boxed(root, "Frame", "You", 40, 116, 300, 564, 16, 5, { BackgroundColor3 = CREAM })
	local function centred(name: string, y: number, h: number, props)
		local base = { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(300, h), TextXAlignment = Enum.TextXAlignment.Center }
		for k, v in props do
			base[k] = v
		end
		return text(you, name, base)
	end
	centred("Kind", 18, 16, { TextSize = 12, TextTransparency = 0.4, Text = "YOUR DUEL RANK" })
	new("ImageLabel", { Name = "Emblem", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(150, 38), Size = UDim2.fromOffset(150, 150), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "" }, you)
	centred("Tier", 190, 36, { FontFace = HEAD, TextSize = 30, Text = "TRAINEE III" })
	centred("SP", 226, 20, { TextSize = 15, TextTransparency = 0.3, Text = "0 SP" })
	text(you, "From", { Position = UDim2.fromOffset(20, 260), Size = UDim2.fromOffset(130, 16), TextSize = 12, Text = "" })
	text(you, "To", { Position = UDim2.fromOffset(150, 260), Size = UDim2.fromOffset(130, 16), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	local bar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(20, 280), Size = UDim2.fromOffset(260, 18), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, you)
	corner(bar, 9)
	stroke(bar, 3)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = PINK, BorderSizePixel = 0 }, bar)
	corner(fill, 9)
	centred("ToGo", 304, 18, { TextSize = 13, Text = "" })
	for i = 1, 3 do
		local row = new("Frame", { Name = "Stat" .. i, Position = UDim2.fromOffset(20, 336 + (i - 1) * 36), Size = UDim2.fromOffset(260, 34), BackgroundTransparency = 1 }, you)
		new("Frame", { Name = "Dash", Size = UDim2.fromOffset(260, 2), BackgroundColor3 = DASH, BorderSizePixel = 0 }, row)
		text(row, "Label", { Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(150, 32), FontFace = BODY_BOLD, TextSize = 14, TextTransparency = 0.35, Text = "" })
		text(row, "Value", { Position = UDim2.fromOffset(100, 2), Size = UDim2.fromOffset(160, 32), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	end
	local ends = new("Frame", { Name = "Ends", Position = UDim2.fromOffset(20, 510), Size = UDim2.fromOffset(260, 36), BackgroundColor3 = INK, BorderSizePixel = 0 }, you)
	corner(ends, 10)
	text(ends, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 13, TextColor3 = CREAM, TextXAlignment = Enum.TextXAlignment.Center, Text = "" })

	-- the ladder: a photocard per tier
	local ladder = new("Frame", { Name = "Ladder", Position = UDim2.fromOffset(372, 122), Size = UDim2.fromOffset(868, 310), BackgroundTransparency = 1 }, root)
	local CW, STEP = 134, 146.8
	for i, tier in SeasonConstants.TIERS do
		local x = math.floor((i - 1) * STEP + 0.5)
		local c = boxed(ladder, "Frame", tier.Name, x, 0, CW, 300, 14, 5, { BackgroundColor3 = CREAM })
		local top = band(c, "Band", CW, 122, tier.Colour, 12)
		new("ImageLabel", { Name = "Emblem", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CW / 2, 59), Size = UDim2.fromOffset(100, 100), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = tier.Emblem or "" }, top)
		text(c, "TierName", { Position = UDim2.fromOffset(0, 130), Size = UDim2.fromOffset(CW, 22), FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = string.upper(tier.Name) })
		text(c, "Min", { Position = UDim2.fromOffset(0, 152), Size = UDim2.fromOffset(CW, 16), TextSize = 12, TextTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Center, Text = `{tier.Min}+ SP` })
		for d = 1, 3 do
			local row = new("Frame", { Name = "Div" .. d, Position = UDim2.fromOffset(12, 174 + (d - 1) * 20), Size = UDim2.fromOffset(CW - 24, 20), BackgroundTransparency = 1 }, c)
			text(row, "Label", { Size = UDim2.fromOffset(40, 20), FontFace = BODY_BOLD, TextSize = 13, TextTransparency = 0.4, Text = ({ "III", "II", "I" })[d] })
			text(row, "Value", { Size = UDim2.fromOffset(CW - 24, 20), TextSize = 13, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
		end
		pill(c, "Reward", 10, 256, CW - 20, 28, tier.Colour, "")
		local sticker = new("Frame", { Name = "You", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CW - 14, -2), Size = UDim2.fromOffset(52, 24), Rotation = 6, BackgroundColor3 = PINK, BorderSizePixel = 0, Visible = false, ZIndex = 4 }, c)
		corner(sticker, 8)
		stroke(sticker, 3)
		text(sticker, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "YOU", ZIndex = 4 })
	end

	-- how it works
	local info = new("Frame", { Name = "Info", Position = UDim2.fromOffset(372, 452), Size = UDim2.fromOffset(868, 228), BackgroundTransparency = 1 }, root)
	for i, spec in { { "How", "How SP works", MINT }, { "Protection", "Rank protection", BLUE }, { "End", "Season end", YELLOW } } do
		local c = boxed(info, "Frame", spec[1], (i - 1) * 294, 0, 280, 222, 16, 5, { BackgroundColor3 = CREAM })
		local top = band(c, "Band", 280, 44, spec[3], 14)
		text(top, "Title", { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(250, 40), FontFace = HEAD, TextSize = 16, Text = spec[2] })
		text(c, "Body", { Position = UDim2.fromOffset(16, 54), Size = UDim2.fromOffset(248, 160), TextSize = 14, RichText = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.15, Text = "" })
	end

	Build.BoardButton(root)
	root.Parent = frames
	return root
end

-- You.Board, the button to the season's leaderboard (design boards 140e/f), between the stats and
-- the season's end. Build.Ranks adds it; on an existing frame (Edit mode, then save):
--   local c = m:Clone(); c.Parent = m.Parent; require(c).BoardButton(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Ranks); c:Destroy()
function Build.BoardButton(root: Instance)
	local you = root:FindFirstChild("You")
	for _, name in { "Board", "BoardShadow" } do
		local old = you:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local b = boxed(you, "TextButton", "Board", 20, 456, 260, 42, 12, 3, { BackgroundColor3 = YELLOW, Text = "", AutoButtonColor = false, ZIndex = 2 }, 3)
	you.BoardShadow.ZIndex = 1
	text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "Leaderboard  ›", ZIndex = 3 })
end

return Build
