--| Play + Rapid Fire UI builder
-- Builds two full-screen frames from design boards "92a · PLAY › pick a mode" and "92b · Rapid
-- Fire v3" (the Market / Binder full-screen look: dark backdrop, title top left, coins + close
-- top right, cream panels). Run once in Studio Edit mode (existing ones are replaced), then
-- save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.RapidController.Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   local I = game.ReplicatedStorage.Assets.ClientGui.Interface
--   B.Play(I.Frames); B.Rapid(I.Frames); B.HUD(I.HUD.Menu); c:Destroy()
-- Interface.Frames.Play (PlayController): Backdrop, Header (Title, Sub, Coins.Amount, Close),
--   Duel / Rapid / Practice cards (each <name> + <name>Shadow: Band (Tag, Where, Title, Sub),
--   Row1–3 (Label, Value), Button (+ ButtonShadow, Label)), Ring + LastTag (moved onto the
--   last mode played), Again (Label, Button.Label).
-- Interface.Frames.Rapid (RapidController): Backdrop, Header, and two states:
--   Run: Side (Streak, BestToday, Step1–4 (Label, Value), RunCoins.Amount, TodayBar.Fill,
--     TodayText, Rank (Badge, Label)) and Main (Head: Time, Bar.Fill, Delta; Now (Title, Sub,
--     Eq.Bar1–12); Answer1–4 (+ shadows: Badge.Number, Title, Artist); Loading).
--   Results: List (Heading, Columns, Scroll with RowTemplate (Num, Song, Streak, Time, Coins),
--     Total.Text) and Summary (Title, Sub, Coins / XP / Best tiles (Label, Value, Sub), Today
--     (Count, Bar.Fill, Note), Rank (Badge, Label, Sub), Back + Again (+ shadows, Label)).
-- HUD: HUD.Menu.QuickPlay's label reads PLAY (it opens the Play frame now).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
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
local RED = C("FF5A4E")
local MUTED = C("6B6480")
local SOFT_YELLOW = C("FFF1B8")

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
-- are centre-anchored (ButtonScale grows them from the middle), like every button in the game.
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

-- a button: centre-anchored (ButtonScale grows it from the middle) with its shadow
local function button(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, colour: Color3, label: string, size: number?): TextButton
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + 4, cy + 4), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, 14)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, parent)
	corner(b, 14)
	stroke(b, 3)
	text(b, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = size or 18, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if colour == RED then CREAM else INK, Text = label })
	return b
end

-- the full-screen backdrop and header every frame here shares (Market / Binder look)
local function screen(frames: Instance, name: string, title: string, sub: string): Frame
	local old = frames:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = name, Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, frames)
	-- the backdrop every full-screen frame shares: a copy of the Binder's, else the same look
	local src = frames:FindFirstChild("Binder") and frames.Binder:FindFirstChild("Backdrop")
	if src then
		src:Clone().Parent = root
	else
		local bd = new("Frame", { Name = "Backdrop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, root)
		bd.Active = true
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(C("3B2F66"), C("221C36")) }, bd)
	end
	local header = new("Frame", { Name = "Header", Size = UDim2.fromOffset(1280, 120), BackgroundTransparency = 1 }, root)
	-- (same spots as the Binder's: title + sub top left, coins + close on y 81)
	text(header, "Title", { Position = UDim2.fromOffset(40, 54), Size = UDim2.fromOffset(700, 36), FontFace = HEAD, TextSize = 30, TextColor3 = CREAM, Text = title })
	text(header, "Sub", { Position = UDim2.fromOffset(40, 90), Size = UDim2.fromOffset(700, 18), FontFace = BODY_BOLD, TextSize = 15, TextColor3 = CREAM, TextTransparency = 0.4, Text = sub })
	local coins = new("Frame", { Name = "Coins", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromOffset(1180, 81), Size = UDim2.fromOffset(0, 38), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, BorderSizePixel = 0 }, header)
	corner(coins, 12)
	stroke(coins, 2, CREAM, 0.8)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, coins)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, coins)
	new("ImageLabel", { Name = "Icon", LayoutOrder = 1, Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit }, coins)
	text(coins, "Amount", { LayoutOrder = 2, Size = UDim2.fromOffset(0, 38), AutomaticSize = Enum.AutomaticSize.X, TextSize = 17, TextColor3 = CREAM, Text = "0" })
	local close = boxed(header, "TextButton", "Close", 1198, 60, 42, 42, 12, 3, { BackgroundColor3 = RED, Text = "", AutoButtonColor = false })
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = CLOSE_ICON }, close)
	return root
end

local function panel(parent: Instance, name: string, x: number, y: number, w: number, h: number): Frame
	local p = boxed(parent, "Frame", name, x, y, w, h, 22, 8, { BackgroundColor3 = CREAM, ClipsDescendants = true }, 4)
	return p
end

-- a panel's coloured top band: rounded like the panel at the top (ClipsDescendants doesn't
-- clip to round corners), square at the bottom, with the ink line under it
local function band(parent: Instance, name: string, w: number, h: number, colour: Color3): Frame
	local b = new("Frame", { Name = name, Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(b, 22)
	new("Frame", { Name = "Square", Position = UDim2.fromOffset(0, h - 24), Size = UDim2.fromOffset(w, 24), BackgroundColor3 = colour, BorderSizePixel = 0 }, b)
	new("Frame", { Name = "Line", Position = UDim2.fromOffset(0, h - 4), Size = UDim2.fromOffset(w, 4), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, b)
	return b
end

local function small(parent: Instance, name: string, x: number, y: number, w: number, label: string): TextLabel
	return text(parent, name, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 16), TextSize = 13, TextColor3 = MUTED, Text = label })
end

local function chip(parent: Instance, name: string, x: number, y: number, label: string, colour: Color3): TextLabel
	local t = text(parent, name, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = colour, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 12, Text = label })
	corner(t, 8)
	stroke(t, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, t)
	return t
end

-- [[ Play: pick a mode ]]

local MODES = {
	{ Name = "Duel", Band = PINK, Tag = "1V1", Where = "on a stage", Title = "Guess the Song", Sub = "Duel a rival, 7 rounds", Rows = { { "Coins", "stake 60–260" }, { "Streaks", "multiply your win" }, { "No rival?", "a ghost steps in" } }, Button = "FIND A RIVAL", Colour = YELLOW },
	{ Name = "Rapid", Band = YELLOW, Tag = "SOLO", Where = "anywhere", Title = "Rapid Fire", Sub = `Beat the {DuelConstants.RAPID.CLOCK} s clock`, Rows = { { "Coins", `{DuelConstants.RAPID.COINS[#DuelConstants.RAPID.COINS][2]}–{DuelConstants.RAPID.COINS[1][2]} a right answer` }, { "Fast answers", "win back time" }, { "Your best streak", "0" } }, Button = "START", Colour = MINT },
	{ Name = "Practice", Band = BLUE, Tag = "PRACTICE", Where = "on a stage", Title = "Practice", Sub = "Pick a theme, no pressure", Rows = { { "Rewards", "XP only" }, { "Themes", "era, gen or your pack" }, { "Rivals", "can join if you want" } }, Button = "PICK A THEME", Colour = CREAM },
}
Build.MODES = MODES

function Build.Play(frames: Instance)
	local root = screen(frames, "Play", "Play", "Pick how you want to play")
	-- the "last played" ring: a yellow frame behind the card (PlayController moves it)
	local ring = new("Frame", { Name = "Ring", Position = UDim2.fromOffset(34, 144), Size = UDim2.fromOffset(388, 452), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, root)
	corner(ring, 26)
	for i, m in MODES do
		local x = 40 + (i - 1) * 412
		local card = panel(root, m.Name, x, 150, 376, 440)
		local top = band(card, "Band", 376, 132, m.Band)
		chip(top, "Tag", 22, 18, m.Tag, CREAM)
		text(top, "Where", { Position = UDim2.fromOffset(22, 18), Size = UDim2.fromOffset(330, 24), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = m.Where })
		text(top, "Title", { Position = UDim2.fromOffset(22, 52), Size = UDim2.fromOffset(330, 36), FontFace = HEAD, TextSize = 28, Text = m.Title })
		text(top, "Sub", { Position = UDim2.fromOffset(22, 90), Size = UDim2.fromOffset(330, 20), TextSize = 15, Text = m.Sub })
		for r, row in m.Rows do
			local y = 140 + (r - 1) * 38
			local f = new("Frame", { Name = "Row" .. r, Position = UDim2.fromOffset(22, y), Size = UDim2.fromOffset(332, 36), BackgroundTransparency = 1 }, card)
			text(f, "Label", { Size = UDim2.fromOffset(150, 34), TextSize = 15, TextColor3 = MUTED, Text = row[1] })
			text(f, "Value", { Position = UDim2.fromOffset(120, 0), Size = UDim2.fromOffset(212, 34), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = row[2] })
			new("Frame", { Name = "Dash", Position = UDim2.fromOffset(0, 34), Size = UDim2.fromOffset(332, 2), BackgroundColor3 = DASH, BorderSizePixel = 0 }, f)
		end
		button(card, "Button", 188, 380, 324, 56, m.Colour, m.Button)
	end
	local tag = chip(root, "LastTag", 290, 136, "LAST PLAYED", YELLOW)
	tag.Rotation = 4
	tag.ZIndex = 3
	local again = new("Frame", { Name = "Again", Position = UDim2.fromOffset(40, 618), Size = UDim2.fromOffset(1200, 68), BackgroundColor3 = CREAM, BackgroundTransparency = 0.9, BorderSizePixel = 0 }, root)
	corner(again, 16)
	stroke(again, 2, CREAM, 0.8)
	text(again, "Label", { Position = UDim2.fromOffset(22, 0), Size = UDim2.fromOffset(800, 68), TextSize = 16, TextColor3 = CREAM, RichText = true, Text = 'Jump back in<font transparency="0.35"> · your last mode was a duel</font>' })
	button(again, "Button", 1200 - 12 - 130, 34, 260, 50, RED, "PLAY AGAIN · DUEL", 16)
	return root
end

-- [[ Rapid Fire ]]

-- "1–4" for the streak rows of RAPID.COINS (listed best first: { streak, coins })
local function stepRows(): { { string } }
	local rows = DuelConstants.RAPID.COINS
	local out = {}
	for i = #rows, 1, -1 do
		local from, coins = rows[i][1], rows[i][2]
		local nextRow = rows[i - 1]
		table.insert(out, { if nextRow then `Streak {from}–{nextRow[1] - 1}` else `Streak {from}+`, tostring(coins) })
	end
	return out
end

function Build.Rapid(frames: Instance)
	local root = screen(frames, "Rapid", "Rapid Fire", "Keep the clock alive")
	local run = new("Frame", { Name = "Run", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1 }, root)

	-- left: streak, pay steps, this run's coins, today's cap, weekly rank
	local side = panel(run, "Side", 40, 130, 270, 556)
	small(side, "StreakLabel", 20, 18, 230, "STREAK")
	text(side, "Streak", { Position = UDim2.fromOffset(20, 36), Size = UDim2.fromOffset(110, 56), FontFace = HEAD, TextSize = 50, Text = "0" })
	text(side, "BestToday", { Position = UDim2.fromOffset(120, 64), Size = UDim2.fromOffset(130, 20), TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "best today 0" })
	for i, row in stepRows() do
		local step = new("Frame", { Name = "Step" .. i, Position = UDim2.fromOffset(20, 100 + (i - 1) * 40), Size = UDim2.fromOffset(230, 34), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, side)
		corner(step, 9)
		stroke(step, 2.5)
		text(step, "Label", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(150, 34), TextSize = 14, Text = row[1] })
		text(step, "Value", { Position = UDim2.fromOffset(150, 0), Size = UDim2.fromOffset(46, 34), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Text = row[2] })
		new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit }, step)
	end
	small(side, "RunLabel", 20, 270, 230, "THIS RUN")
	local rc = new("Frame", { Name = "RunCoins", Position = UDim2.fromOffset(20, 288), Size = UDim2.fromOffset(230, 40), BackgroundTransparency = 1 }, side)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Image = COIN, ScaleType = Enum.ScaleType.Fit }, rc)
	text(rc, "Amount", { Position = UDim2.fromOffset(36, 0), Size = UDim2.fromOffset(190, 40), FontFace = HEAD, TextSize = 28, Text = "+0" })
	small(side, "TodayLabel", 20, 344, 230, "TODAY AT FULL PAY")
	local tb = new("Frame", { Name = "TodayBar", Position = UDim2.fromOffset(20, 366), Size = UDim2.fromOffset(230, 14), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, side)
	corner(tb, 7)
	stroke(tb, 2.5)
	local tf = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, tb)
	corner(tf, 7)
	new("UISizeConstraint", { MinSize = Vector2.new(14, 0) }, tf) -- never narrower than round
	text(side, "TodayText", { Position = UDim2.fromOffset(20, 386), Size = UDim2.fromOffset(230, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = `0 / {DuelConstants.RAPID.DAILY_FULL} · then ¼ pay` })
	local rank = new("Frame", { Name = "Rank", Position = UDim2.fromOffset(20, 424), Size = UDim2.fromOffset(230, 58), BackgroundColor3 = SOFT_YELLOW, BorderSizePixel = 0 }, side)
	corner(rank, 12)
	stroke(rank, 2.5)
	local badge = text(rank, "Badge", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(56, 32), BackgroundColor3 = YELLOW, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "–" })
	corner(badge, 8)
	stroke(badge, 2.5)
	text(rank, "Label", { Position = UDim2.fromOffset(78, 0), Size = UDim2.fromOffset(144, 58), TextSize = 14, TextWrapped = true, Text = "this week's best streaks" })

	-- right: the clock, now playing, the answers
	local main = panel(run, "Main", 334, 130, 906, 556)
	local head = band(main, "Head", 906, 104, PINK)
	text(head, "TimeLabel", { Position = UDim2.fromOffset(24, 16), Size = UDim2.fromOffset(140, 16), TextSize = 13, Text = "TIME LEFT" })
	text(head, "Time", { Position = UDim2.fromOffset(24, 32), Size = UDim2.fromOffset(150, 56), FontFace = HEAD, TextSize = 50, Text = "0:30" })
	local bar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(180, 39), Size = UDim2.fromOffset(590, 24), BackgroundColor3 = CREAM, BorderSizePixel = 0, ClipsDescendants = true }, head)
	corner(bar, 12)
	stroke(bar, 3)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, bar)
	corner(fill, 12)
	new("UISizeConstraint", { MinSize = Vector2.new(24, 0) }, fill)
	local delta = text(head, "Delta", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(836, 50), Size = UDim2.fromOffset(84, 40), BackgroundColor3 = MINT, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Rotation = 6, Text = "+4s", Visible = false })
	corner(delta, 10)
	stroke(delta, 3)

	local now = boxed(main, "Frame", "Now", 24, 126, 850, 120, 16, 4, { BackgroundColor3 = WHITE })
	local disc = new("Frame", { Name = "Disc", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 20, 0.5, 0), Size = UDim2.fromOffset(84, 84), BackgroundColor3 = C("3A3452"), BorderSizePixel = 0 }, now)
	corner(disc, 42)
	stroke(disc, 3)
	local groove = new("Frame", { Name = "Groove", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(58, 58), BackgroundTransparency = 1 }, disc)
	corner(groove, 29)
	stroke(groove, 2, C("57506F"))
	local dot = new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = PINK, BorderSizePixel = 0 }, disc)
	corner(dot, 14)
	stroke(dot, 3)
	small(now, "Label", 128, 26, 500, "NOW PLAYING")
	text(now, "Title", { Position = UDim2.fromOffset(128, 42), Size = UDim2.fromOffset(520, 32), FontFace = HEAD, TextSize = 24, Text = "What's this song?" })
	text(now, "Sub", { Position = UDim2.fromOffset(128, 76), Size = UDim2.fromOffset(520, 18), TextSize = 14, TextColor3 = MUTED, Text = `Plays till you answer · fast = more time · wrong = −{DuelConstants.RAPID.WRONG} s` })
	local eq = new("Frame", { Name = "Eq", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -22, 0.5, 0), Size = UDim2.fromOffset(186, 48), BackgroundTransparency = 1 }, now)
	for i = 1, 12 do
		local b = new("Frame", { Name = "Bar" .. i, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, (i - 1) * 15.5, 1, 0), Size = UDim2.fromOffset(11, 12 + (i * 7) % 34), BackgroundColor3 = PINK, BorderSizePixel = 0 }, eq)
		corner(b, 3)
		stroke(b, 2)
	end

	for i = 1, 4 do
		local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
		local x, y = 24 + col * 434, 270 + rowN * 116
		local a = boxed(main, "TextButton", "Answer" .. i, x, y, 416, 98, 14, 4, { BackgroundColor3 = WHITE, Text = "", AutoButtonColor = false })
		local b = text(a, "Badge", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = C("F3EEE0"), BackgroundTransparency = 0, FontFace = HEAD, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Text = tostring(i) })
		b.Name = "Badge"
		corner(b, 10)
		stroke(b, 2.5)
		text(a, "Title", { Position = UDim2.fromOffset(74, 26), Size = UDim2.fromOffset(326, 26), TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Song" })
		text(a, "Artist", { Position = UDim2.fromOffset(74, 52), Size = UDim2.fromOffset(326, 18), TextSize = 14, TextColor3 = MUTED, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Artist" })
	end
	-- the end of a run: the screen dims and TIME'S UP! slams in (RapidController:_timesUp)
	local up = new("Frame", { Name = "TimesUp", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false, ZIndex = 20 }, run)
	new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E0B1A"), BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 20 }, up)
	local stage = new("Frame", { Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 380), Size = UDim2.fromOffset(560, 140), BackgroundTransparency = 1, Rotation = -4, ZIndex = 21 }, up)
	new("UIScale", { Name = "Pop" }, stage)
	local sh = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(8, 8), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 21 }, stage)
	corner(sh, 22)
	local sticker = text(stage, "Sticker", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = YELLOW, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 64, TextXAlignment = Enum.TextXAlignment.Center, Text = "TIME'S UP!", ZIndex = 22 })
	corner(sticker, 22)
	stroke(sticker, 5)

	text(main, "Loading", { Position = UDim2.fromOffset(24, 270), Size = UDim2.fromOffset(850, 214), BackgroundColor3 = CREAM, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Text = "Loading songs…", Visible = false, ZIndex = 5 })

	-- the results: your run (left), what you earned (right)
	local res = new("Frame", { Name = "Results", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, root)
	local list = panel(res, "List", 40, 130, 540, 556)
	text(list, "Heading", { Position = UDim2.fromOffset(24, 18), Size = UDim2.fromOffset(300, 30), FontFace = HEAD, TextSize = 22, Text = "YOUR RUN" })
	local cols = new("Frame", { Name = "Columns", Position = UDim2.fromOffset(24, 56), Size = UDim2.fromOffset(492, 16), BackgroundTransparency = 1 }, list)
	local function colLabel(name: string, x: number, w: number, label: string, align)
		text(cols, name, { Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(w, 16), TextSize = 12, TextColor3 = MUTED, TextXAlignment = align or Enum.TextXAlignment.Left, Text = label })
	end
	colLabel("Num", 12, 30, "#")
	colLabel("Song", 46, 240, "SONG")
	colLabel("Streak", 300, 60, "STREAK", Enum.TextXAlignment.Center)
	colLabel("Time", 362, 60, "TIME", Enum.TextXAlignment.Center)
	colLabel("Coins", 424, 60, "COINS", Enum.TextXAlignment.Center)
	local scroll = new("ScrollingFrame", { Name = "Scroll", Position = UDim2.fromOffset(24, 78), Size = UDim2.fromOffset(500, 384), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = INK, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y }, list)
	new("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, scroll)
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 8) }, scroll)
	local row = new("Frame", { Name = "RowTemplate", Size = UDim2.fromOffset(488, 36), BackgroundColor3 = CREAM, BorderSizePixel = 0, Visible = false }, scroll)
	corner(row, 10)
	stroke(row, 2)
	text(row, "Num", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(30, 36), TextSize = 15, Text = "1" })
	text(row, "Song", { Position = UDim2.fromOffset(46, 0), Size = UDim2.fromOffset(250, 36), TextSize = 15, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = "Song" })
	text(row, "Streak", { Position = UDim2.fromOffset(300, 0), Size = UDim2.fromOffset(60, 36), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "1" })
	text(row, "Time", { Position = UDim2.fromOffset(362, 0), Size = UDim2.fromOffset(60, 36), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "+5s" })
	text(row, "Coins", { Position = UDim2.fromOffset(424, 0), Size = UDim2.fromOffset(60, 36), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Text = "+1" })
	local total = new("Frame", { Name = "Total", Position = UDim2.fromOffset(24, 476), Size = UDim2.fromOffset(492, 56), BackgroundColor3 = SOFT_YELLOW, BorderSizePixel = 0 }, list)
	corner(total, 12)
	stroke(total, 3)
	text(total, "Label", { Position = UDim2.fromOffset(16, 0), Size = UDim2.fromOffset(120, 56), FontFace = HEAD, TextSize = 19, Text = "TOTAL" })
	text(total, "Text", { Position = UDim2.fromOffset(120, 0), Size = UDim2.fromOffset(356, 56), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Right, RichText = true, Text = "0 right · best streak 0" })

	local sum = panel(res, "Summary", 604, 130, 636, 556)
	text(sum, "Title", { Position = UDim2.fromOffset(28, 22), Size = UDim2.fromOffset(580, 40), FontFace = HEAD, TextSize = 32, Text = "TIME'S UP!" })
	text(sum, "Sub", { Position = UDim2.fromOffset(28, 64), Size = UDim2.fromOffset(580, 20), TextSize = 15, TextColor3 = MUTED, Text = "" })
	local tiles = { { "Coins", "COINS", YELLOW }, { "XP", "XP", C("B9A6FF") }, { "Best", "BEST", PINK } }
	for i, t in tiles do
		local tile = boxed(sum, "Frame", t[1], 28 + (i - 1) * 196, 102, 180, 100, 14, 5, { BackgroundColor3 = t[3] })
		text(tile, "Label", { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(150, 14), TextSize = 12, Text = t[2] })
		text(tile, "Value", { Position = UDim2.fromOffset(14, 26), Size = UDim2.fromOffset(150, 40), FontFace = HEAD, TextSize = 32, Text = "0" })
		text(tile, "Sub", { Position = UDim2.fromOffset(14, 70), Size = UDim2.fromOffset(150, 16), TextSize = 12, Text = "" })
	end
	local today = new("Frame", { Name = "Today", Position = UDim2.fromOffset(28, 226), Size = UDim2.fromOffset(568, 108), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, sum)
	corner(today, 14)
	stroke(today, 3)
	text(today, "Label", { Position = UDim2.fromOffset(18, 14), Size = UDim2.fromOffset(360, 24), FontFace = HEAD, TextSize = 17, Text = "Today's Rapid Fire coins" })
	text(today, "Count", { Position = UDim2.fromOffset(330, 14), Size = UDim2.fromOffset(220, 24), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Text = "0 / 1,500" })
	local tbar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(18, 46), Size = UDim2.fromOffset(532, 16), BackgroundColor3 = SAND, BorderSizePixel = 0, ClipsDescendants = true }, today)
	corner(tbar, 8)
	stroke(tbar, 3)
	local tfill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, tbar)
	corner(tfill, 8)
	new("UISizeConstraint", { MinSize = Vector2.new(16, 0) }, tfill)
	text(today, "Note", { Position = UDim2.fromOffset(18, 72), Size = UDim2.fromOffset(532, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = `Full pay up to {DuelConstants.RAPID.DAILY_FULL} a day, then a quarter. Duels pay the most.` })
	local rk = new("Frame", { Name = "Rank", Position = UDim2.fromOffset(28, 352), Size = UDim2.fromOffset(568, 70), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, sum)
	corner(rk, 14)
	stroke(rk, 3)
	local rb = text(rk, "Badge", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(56, 44), BackgroundColor3 = YELLOW, BackgroundTransparency = 0, FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Text = "–" })
	corner(rb, 10)
	stroke(rb, 3)
	text(rk, "Label", { Position = UDim2.fromOffset(86, 14), Size = UDim2.fromOffset(460, 22), TextSize = 16, Text = "This week's best streaks" })
	text(rk, "Sub", { Position = UDim2.fromOffset(86, 36), Size = UDim2.fromOffset(460, 18), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = MUTED, Text = "" })
	button(sum, "Back", 28 + 136, 478, 272, 58, WHITE, "BACK TO STREET")
	button(sum, "Again", 28 + 288 + 140, 478, 280, 58, MINT, "GO AGAIN")
	-- a new best streak: the stamp on the Best tile (UIScale "Pop")
	local best = sum:FindFirstChild("Best")
	local stamp = text(best, "Stamp", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -18, 0, 4), Size = UDim2.fromOffset(120, 34), BackgroundColor3 = C("FFE07A"), BackgroundTransparency = 0, FontFace = HEAD, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Rotation = 10, Text = "NEW BEST!", Visible = false, ZIndex = 5 })
	corner(stamp, 9)
	stroke(stamp, 3)
	new("UIScale", { Name = "Pop" }, stamp)
	-- confetti for a new best (RapidController throws these, then hides them)
	local confetti = new("Frame", { Name = "Confetti", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, ZIndex = 30 }, res)
	local colours = { YELLOW, PINK, MINT, BLUE, C("B9A6FF"), RED }
	for i = 1, 36 do
		local bit = new("Frame", { Name = "Bit" .. i, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(if i % 3 == 0 then 10 else 14, if i % 3 == 0 then 18 else 8), BackgroundColor3 = colours[(i - 1) % #colours + 1], BorderSizePixel = 0, Visible = false, ZIndex = 30 }, confetti)
		stroke(bit, 1.5)
	end
	return root
end

-- QUICK PLAY → PLAY (it opens the Play frame now)
function Build.HUD(menu: Instance)
	local quick = menu:FindFirstChild("QuickPlay")
	local label = quick and quick:FindFirstChild("Label")
	if label then
		label.Text = "PLAY"
	end
	for _, n in { "RapidFire", "RapidFireShadow" } do
		local old = menu:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
end

return Build
