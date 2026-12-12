--| Play UI builder (PLAY v2)
-- Builds Interface.Frames.Play from design boards "131a–c · PLAY v2" (Solo / Casual / Ranked
-- tabs; the Market / Binder full-screen look). Run once in Studio Edit mode (an existing Play
-- frame is replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.PlayController.Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Play(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames); c:Destroy()
-- Interface.Frames.Play (PlayController):
--   Backdrop, Header (Title, Coins.Amount, Close)
--   Tabs.Solo / Casual / Ranked (+ shadows): TextButton with Title, Sub
--   Global (+ GlobalShadow; Casual / Ranked only): Globe, Title, Sub, Switch.Knob
--   Ring + LastTag (moved onto the last mode played, on its tab)
--   Pages.Solo:   Encore, Rapid, Practice, Daily cards
--   Pages.Casual: Duel, Party, Race cards
--   Pages.Ranked: Ranks (Head (Title, Ends, Info "i"), Duel / Encore boxes (Emblem, Kind, Tier, SP, Bar.Fill,
--                 Next), Note) and RankedDuel, RankedEncore cards
--   every card: <name> + <name>Shadow: Band (Tag, Where, Title, Sub), Row1–4 (Label, Value),
--     New (a "NEW" chip, hidden unless set), Button (+ ButtonShadow, Label)
--   Again (Label, Button.Label)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local SAND = C("EFE7D4")
local DASH = C("D8D0BE")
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

-- a box with a hard ink shadow (<name>Shadow) under it, given by its top-left corner. Buttons
-- are centre-anchored (ButtonScale grows them from the middle).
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
	stroke(b, line or 3)
	return b
end

local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, colour: Color3, label: string, size: number?): TextButton
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + 4, cy + 4), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, 14)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	corner(b, 14)
	stroke(b, 3)
	text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = size or 18, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if colour == RED then CREAM else INK, Text = label })
	return b
end

local function chip(parent: Instance, name: string, x: number, y: number, label: string, colour: Color3): TextLabel
	local t = text(parent, name, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = colour, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 12, Text = label })
	corner(t, 8)
	stroke(t, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, t)
	return t
end

-- a panel's coloured top band: round at the top, square at the bottom, ink line under it
local function band(parent: Instance, name: string, w: number, h: number, colour: Color3): Frame
	local b = new("Frame", { Name = name, Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(b, 22)
	new("Frame", { Name = "Square", Position = UDim2.fromOffset(0, h - 24), Size = UDim2.fromOffset(w, 24), BackgroundColor3 = colour, BorderSizePixel = 0 }, b)
	new("Frame", { Name = "Line", Position = UDim2.fromOffset(0, h - 4), Size = UDim2.fromOffset(w, 4), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, b)
	return b
end

-- [[ Cards ]]

local CARD_Y, CARD_H = 198, 368

-- the modes, by tab (PlayController reads the same names). Rows: { label, value } (values the
-- controller paints are placeholders here).
local COINS = `{DuelConstants.RAPID.COINS[#DuelConstants.RAPID.COINS][2]}–{DuelConstants.RAPID.COINS[1][2]} a right answer`
local PAGES = {
	Solo = {
		{ Name = "Encore", Band = PINK, Tag = "SOLO", Where = "anywhere", Title = "Encore Run", Sub = "Run till your hearts run out", Rows = { { "Coins", "per right answer" }, { "Your best", "0 gates" }, { "Hearts", `{DuelConstants.ENCORE.HEARTS}, a wrong gate costs one` } }, Button = "RUN", Colour = MINT },
		{ Name = "Rapid", Band = YELLOW, Tag = "SOLO", Where = "anywhere", Title = "Rapid Fire", Sub = `Beat the {DuelConstants.RAPID.CLOCK} s clock`, Rows = { { "Coins", COINS }, { "Fast answers", "win back time" }, { "Your best streak", "0" } }, Button = "START", Colour = MINT },
		{ Name = "Practice", Band = BLUE, Tag = "SOLO", Where = "on a stage", Title = "Practice", Sub = "Pick a theme, no pressure", Rows = { { "Rewards", "XP only" }, { "Themes", "era, gen or pack" }, { "Rivals", "can join if you want" } }, Button = "PICK A THEME", Colour = CREAM },
		{ Name = "Daily", Band = LILAC, Tag = "DAILY", Where = "anywhere", Title = "Daily Song", Sub = "One song a day for everyone", Rows = { { "Today", "one new song" }, { "Guesses", "fewer = better" }, { "Resets", "every day" } }, Button = "PLAY TODAY'S", Colour = YELLOW },
	},
	Casual = {
		{ Name = "Duel", Band = BLUE, Tag = "1V1", Where = "on a stage", Title = "Casual Duel", Sub = "7 rounds, your rank is safe", Rows = { { "Coins", "stake 60–260" }, { "Streaks", "multiply your win" }, { "Season Points", "not moved" }, { "No rival?", "a ghost steps in" } }, Button = "FIND A RIVAL", Colour = YELLOW },
		{ Name = "Party", Band = MINT, Tag = "2 TO 8", Where = "a party stage", Title = "Party", Sub = "Play with your friends", Rows = { { "Who", "friends or the server" }, { "Rounds", "host picks" }, { "Season Points", "not moved" } }, Button = "START A PARTY", Colour = CREAM },
		{ Name = "Race", Band = PINK, Tag = "2 TO 4", Where = "anywhere", Title = "Encore Race", Sub = "Race other runners down the street", Rows = { { "Songs", "the same for everyone" }, { "Coins", "per right answer" }, { "Season Points", "not moved" } }, Button = "FIND A RACE", Colour = MINT, New = true },
	},
	Ranked = {
		{ Name = "RankedDuel", Band = PINK, Tag = "1V1", Where = "on a stage", Title = "Ranked Duel", Sub = "7 rounds for Season Points", Rows = { { "Your rank", "Trainee III · 0 SP" }, { "Win / loss", `about +{SeasonConstants.SP.WIN} / −{SeasonConstants.SP.LOSS}` }, { "Coins", "stake 60–260" }, { "Matched by", "duel rank" } }, Button = "FIND A RIVAL", Colour = YELLOW },
		{ Name = "RankedEncore", Band = LILAC, Tag = "4 RUNNERS", Where = "anywhere", Title = "Ranked Encore", Sub = "Outlast 3 runners at your level", Rows = { { "Your rank", "Trainee III · 0 SP" }, { "1st / 2nd", `+{SeasonConstants.ENCORE_SP.PLACES[1]} / +{SeasonConstants.ENCORE_SP.PLACES[2]} SP` }, { "3rd / 4th", `{SeasonConstants.ENCORE_SP.PLACES[3]} / {SeasonConstants.ENCORE_SP.PLACES[4]} SP` }, { "Matched by", "Encore rank" } }, Button = "FIND A RACE", Colour = YELLOW, New = true },
	},
}
Build.PAGES = PAGES

local function card(parent: Instance, m, x: number, w: number)
	local inner = w - 44
	local c = boxed(parent, "Frame", m.Name, x, CARD_Y, w, CARD_H, 22, 8, { BackgroundColor3 = CREAM }, 4)
	local top = band(c, "Band", w, 120, m.Band)
	local tag = chip(top, "Tag", 22, 18, m.Tag, WHITE)
	text(top, "Where", { Position = UDim2.fromOffset(22, 18), Size = UDim2.fromOffset(inner, 24), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = m.Where })
	tag.ZIndex = 2
	text(top, "Title", { Position = UDim2.fromOffset(22, 52), Size = UDim2.fromOffset(inner, 32), FontFace = HEAD, TextSize = 24, Text = m.Title })
	text(top, "Sub", { Position = UDim2.fromOffset(22, 84), Size = UDim2.fromOffset(inner, 18), TextSize = 14, Text = m.Sub })
	for r, row in m.Rows do
		local y = 130 + (r - 1) * 32
		local f = new("Frame", { Name = "Row" .. r, Position = UDim2.fromOffset(22, y), Size = UDim2.fromOffset(inner, 32), BackgroundTransparency = 1 }, c)
		text(f, "Label", { Size = UDim2.fromOffset(130, 30), TextSize = 14, TextColor3 = MUTED, Text = row[1] })
		text(f, "Value", { Position = UDim2.fromOffset(100, 0), Size = UDim2.fromOffset(inner - 100, 30), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = row[2] })
		new("Frame", { Name = "Dash", Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(inner, 2), BackgroundColor3 = DASH, BorderSizePixel = 0 }, f)
	end
	local newChip = chip(c, "New", w - 92, -14, "NEW", YELLOW)
	newChip.Rotation = 6
	newChip.ZIndex = 3
	newChip.Visible = m.New == true
	button(c, "Button", w / 2, CARD_H - 52, w - 44, 52, m.Colour, m.Button)
	return c
end

-- the Ranked tab's left panel: both ranks, each with its own emblem, SP and bar
local function ranks(parent: Instance, x: number, w: number)
	local p = boxed(parent, "Frame", "Ranks", x, CARD_Y, w, CARD_H, 22, 8, { BackgroundColor3 = CREAM, ClipsDescendants = true }, 4)
	local head = band(p, "Head", w, 50, INK)
	head.Line.Visible = false
	text(head, "Title", { Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(w - 44, 48), FontFace = HEAD, TextSize = 14, TextColor3 = CREAM, Text = "SEASON · YOUR RANKS" })
	text(head, "Ends", { Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(w - 44 - 44, 48), TextSize = 13, TextColor3 = CREAM, TextTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	-- ⓘ: every rank and how SP works (the Ranks screen; it comes back here when closed)
	local info = new("TextButton", { Name = "Info", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(w - 34, 25), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = YELLOW, BorderSizePixel = 0, AutoButtonColor = false, FontFace = HEAD, TextSize = 17, TextColor3 = INK, Text = "i", ZIndex = 6 }, head)
	corner(info, 16)
	stroke(info, 3, CREAM)
	for i, spec in { { "Duel", "DUEL RANK", C("FFE3EE") }, { "Encore", "ENCORE RANK", C("ECE6FF") } } do
		local box = new("Frame", { Name = spec[1], Position = UDim2.fromOffset(20, 64 + (i - 1) * 132), Size = UDim2.fromOffset(w - 40, 120), BackgroundColor3 = spec[3], BorderSizePixel = 0 }, p)
		corner(box, 14)
		stroke(box, 3)
		new("ImageLabel", { Name = "Emblem", Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(64, 64), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "" }, box)
		text(box, "Kind", { Position = UDim2.fromOffset(82, 14), Size = UDim2.fromOffset(160, 14), TextSize = 11, TextColor3 = MUTED, Text = spec[2] })
		text(box, "Tier", { Position = UDim2.fromOffset(82, 28), Size = UDim2.fromOffset(180, 30), FontFace = HEAD, TextSize = 22, Text = "Trainee III" })
		text(box, "SP", { Position = UDim2.fromOffset(w - 40 - 130, 28), Size = UDim2.fromOffset(116, 30), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = "0 SP" })
		local bar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(14, 74), Size = UDim2.fromOffset(w - 68, 16), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, box)
		corner(bar, 8)
		stroke(bar, 3)
		local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = if i == 1 then PINK else BLUE, BorderSizePixel = 0 }, bar)
		corner(fill, 8)
		text(box, "Next", { Position = UDim2.fromOffset(14, 94), Size = UDim2.fromOffset(w - 68, 18), TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	end
	text(p, "Note", { Position = UDim2.fromOffset(22, 326), Size = UDim2.fromOffset(w - 44, 40), TextSize = 13, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "Each rank has its own Season Points and its own season-end title." })
	-- the whole panel opens the Ranks screen (PlayController)
	local open = new("TextButton", { Name = "Open", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 5 }, p)
	open.AutoButtonColor = false
	return p
end

-- a tab: a big pill with its title and a sub line (PlayController paints the active one)
local TABS = { { "Solo", "SOLO", "just you", MINT }, { "Casual", "CASUAL", "no rank on the line", BLUE }, { "Ranked", "RANKED", "Season Points", PINK } }
Build.TAB_COLOURS = { Solo = MINT, Casual = BLUE, Ranked = PINK }

function Build.Play(frames: Instance)
	local old = frames:FindFirstChild("Play")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Play", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local src = frames:FindFirstChild("Binder") and frames.Binder:FindFirstChild("Backdrop")
	if src then
		src:Clone().Parent = root
	else
		local bd = new("Frame", { Name = "Backdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, root)
		bd.Active = true
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C("3B2F66"), C("221C36")) }, bd)
	end

	-- header: title top left, coins + close top right
	local header = new("Frame", { Name = "Header", Size = UDim2.fromOffset(1280, 96), BackgroundTransparency = 1 }, root)
	text(header, "Title", { Position = UDim2.fromOffset(40, 40), Size = UDim2.fromOffset(400, 40), FontFace = HEAD, TextSize = 32, TextColor3 = CREAM, Text = "Play" })
	local coins = new("Frame", { Name = "Coins", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(1180, 62), Size = UDim2.fromOffset(0, 38), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, BorderSizePixel = 0 }, header)
	corner(coins, 12)
	stroke(coins, 2, CREAM, 0.8)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, coins)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, coins)
	new("ImageLabel", { Name = "Icon", LayoutOrder = 1, Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit }, coins)
	text(coins, "Amount", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 38), AutomaticSize = Enum.AutomaticSize.X, TextSize = 17, TextColor3 = CREAM, Text = "0" })
	local close = boxed(header, "TextButton", "Close", 1198, 41, 42, 42, 12, 3, { BackgroundColor3 = RED, Text = "", AutoButtonColor = false })
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = CLOSE_ICON }, close)

	-- tabs
	local tabs = new("Frame", { Name = "Tabs", Size = UDim2.fromOffset(1280, 180), BackgroundTransparency = 1 }, root)
	for i, t in TABS do
		local b = boxed(tabs, "TextButton", t[1], 40 + (i - 1) * 266, 100, 250, 62, 16, 5, { BackgroundColor3 = t[4], Text = "", AutoButtonColor = false })
		text(b, "Title", { Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(214, 30), FontFace = HEAD, TextSize = 22, Text = t[2] })
		text(b, "Sub", { Position = UDim2.fromOffset(18, 36), Size = UDim2.fromOffset(214, 16), TextSize = 12, TextTransparency = 0.25, Text = t[3] })
	end
	-- GLOBAL MATCHMAKING (boards "134a–b"; Casual and Ranked tabs): the whole card toggles
	-- Settings.GlobalMatch; Switch.Knob slides, Sub says what it does
	local global = boxed(root, "TextButton", "Global", 888, 100, 352, 62, 16, 5, { BackgroundColor3 = CREAM, Text = "", AutoButtonColor = false, Visible = false }, 4)
	root.GlobalShadow.Visible = false
	local globe = new("Frame", { Name = "Globe", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(14, 31), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = BLUE, BorderSizePixel = 0 }, global)
	corner(globe, 13)
	stroke(globe, 2.5)
	new("Frame", { Name = "Lat", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = INK, BorderSizePixel = 0 }, globe)
	local lon = new("Frame", { Name = "Lon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 11, 1, 0), BackgroundTransparency = 1 }, globe)
	corner(lon, 6)
	stroke(lon, 2)
	text(global, "Title", { Position = UDim2.fromOffset(52, 9), Size = UDim2.fromOffset(210, 22), FontFace = HEAD, TextSize = 15, Text = "GLOBAL MATCHMAKING" })
	text(global, "Sub", { Position = UDim2.fromOffset(52, 32), Size = UDim2.fromOffset(220, 16), TextSize = 12, TextColor3 = MUTED, Text = "this server first · all servers after 15 s" })
	local switch = new("Frame", { Name = "Switch", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(338, 31), Size = UDim2.fromOffset(60, 32), BackgroundColor3 = SAND, BorderSizePixel = 0 }, global)
	corner(switch, 16)
	stroke(switch, 3)
	local knob = new("Frame", { Name = "Knob", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, switch)
	corner(knob, 11)
	stroke(knob, 3)

	-- the "last played" ring sits behind the cards (PlayController moves it)
	local ring = new("Frame", { Name = "Ring", Position = UDim2.fromOffset(34, CARD_Y - 6), Size = UDim2.fromOffset(293, CARD_H + 12), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, root)
	corner(ring, 26)

	local pages = new("Frame", { Name = "Pages", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, root)
	-- Solo: four cards across
	local solo = new("Frame", { Name = "Solo", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, pages)
	for i, m in PAGES.Solo do
		card(solo, m, 40 + (i - 1) * 306, 281)
	end
	-- Casual: three
	local casual = new("Frame", { Name = "Casual", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, pages)
	for i, m in PAGES.Casual do
		card(casual, m, 40 + (i - 1) * 412, 370)
	end
	-- Ranked: your ranks + two cards
	local ranked = new("Frame", { Name = "Ranked", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, pages)
	ranks(ranked, 40, 370)
	for i, m in PAGES.Ranked do
		card(ranked, m, 40 + i * 412, 370)
	end

	local tag = chip(root, "LastTag", 200, CARD_Y - 14, "LAST PLAYED", YELLOW)
	tag.Rotation = 4
	tag.ZIndex = 3

	local again = new("Frame", { Name = "Again", Position = UDim2.fromOffset(40, 594), Size = UDim2.fromOffset(1200, 64), BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, BorderSizePixel = 0 }, root)
	corner(again, 16)
	stroke(again, 2, CREAM, 0.8)
	text(again, "Label", { Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(780, 64), TextSize = 16, TextColor3 = CREAM, RichText = true, Text = 'Jump back in<font transparency="0.35"> · your last mode was a duel</font>' })
	button(again, "Button", 1200 - 12 - 160, 32, 320, 48, RED, "PLAY AGAIN · CASUAL DUEL", 16)

	root.Parent = frames
	return root
end

return Build
