--| Leaderboards UI builder
-- Builds the map signs' SurfaceGuis from the "Leaderboards v2 · one big board with tabs + Join
-- the Group" design board, as instances in ReplicatedStorage.Assets.ClientGui (Client/init copies them into each PlayerGui): "Leaderboard_Main" (the big board, 32×20
-- studs = 1280 × 800, five tabs), "Leaderboard_JoinTheGroup" (16×20 = 640 × 800) and
-- "Leaderboard_LikeGoal" (the like goal, left of the big board: Build.LIKE_SIGN). Each one's
-- "Board" attribute names the part at Map.Landmarks.Leaderboards it goes on ("Frame" the part
-- behind it, which the client tints to the open tab). Run once in Studio (signs already there
-- are kept as ServerStorage.Leaderboards_Legacy); Client/Leaderboards finds everything by name
-- and only fills in names, values, ranks, the tabs and the Join button.
--   require(StarterPlayer.StarterPlayerScripts.Client.Client.Leaderboards.Build).Build(game.ReplicatedStorage.Assets.ClientGui)
--   (…Build).BuildLike(game.ReplicatedStorage.Assets.ClientGui)   -- the like goal sign alone
--   (…Build).Collectors(game.ReplicatedStorage.Assets.ClientGui)  -- adds the Top Collectors tab to a built big board
--   (…Build).Pulls(game.ReplicatedStorage.Assets.ClientGui)       -- adds the Top Pulls tab (after Collectors)
--   (…Build).Tabs(game.ReplicatedStorage.Assets.ClientGui)        -- the tab row again from Build.TABS (= Groups)
--   (…Build).BuildJoin(game.ReplicatedStorage.Assets.ClientGui)   -- the Join sign alone
--   (…Build).Vibrant(game.ReplicatedStorage.Assets.ClientGui)     -- the PlazaBoardsV3 look on signs already built
--   (…Build).Groups(game.ReplicatedStorage.Assets.ClientGui)      -- four tabs + the Switch (design board 140g, 11 Dec 2026)
-- The big board's Sign frame ("Sign", not "Face": a SurfaceGui has a Face property): Header
-- (Title, Sub), Tabs (one TextButton per board, by its Name, + <Name>Shadow), Podium (Place1–3:
-- Card (Photo.Avatar, PlayerName, Value) on a Step), List (Row4–Row10: Rank, PlayerName, Value)
-- and the pinned You row (Chip, Rank, PlayerName, Value).

local C = Color3.fromHex
local INK = C("1E1B2E")
local WHITE = C("FFFFFF")
local CREAM = C("FBF7F0")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PINK = C("FF9EC4")
local BLUE = C("9ED8F5")
local PEACH = C("FFD2CE")
local MUTED = C("5C566B")
local MINE = C("FFE600") -- your own row (sticker yellow, PlazaBoardsV3)
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local GEN_PACK = require(game:GetService("ReplicatedStorage").Constants.Currencies).GenPacks.Icon

local W, H = 640, 800 -- the Join sign
local BW = 1280 -- the big board (same height)
local SIGN_BRIGHTNESS = 1.7
local SIGN_LIGHT_INFLUENCE = 0.35
local HEADER = 118
local TABS_H = 86 -- the tab row under the header
local YOU_H = 56 -- the pinned You row
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C("FFB3C7")),
	ColorSequenceKeypoint.new(0.25, C("FFD8A8")),
	ColorSequenceKeypoint.new(0.5, C("FFF1A8")),
	ColorSequenceKeypoint.new(0.75, C("B8F0C8")),
	ColorSequenceKeypoint.new(1, C("B5DDFF")),
})

local Build = {}

-- the big board's tabs, left to right (design board 140g: six tabs became four, 11 Dec 2026).
-- Each tab is a group of boards the Switch (Opt1 / Opt2, right of the tabs) picks between;
-- Client/Leaderboards knows each board's colours and text. (Perfect Games came off; it's still
-- on the profile card.)
Build.TABS = {
	{ Name = "Ranked", Label = "Ranked S1" },
	{ Name = "Wins", Label = "Wins" },
	{ Name = "Collectors", Label = "Collectors" },
	{ Name = "Rooms", Label = "Rooms" },
}
Build.MAIN_SIGN = { Board = "Board1", Frame = "Frame1", Name = "Main" }
Build.JOIN_SIGN = { Board = "Board2", Frame = "Frame2", Name = "JoinTheGroup" }

-- --------------------------------- Helpers -------------------------------- --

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

local function label(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = {
		Name = name,
		BackgroundTransparency = 1,
		TextColor3 = INK,
		FontFace = BODY,
		TextSize = 20,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a face with a hard ink shadow behind it (<name>Shadow)
local function card(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, radius: number, drop: number, line: number): Frame
	if drop > 0 then
		local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + drop, y + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
		corner(s, radius)
	end
	local f = new("Frame", { Name = name, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, BorderSizePixel = 0 }, parent)
	corner(f, radius)
	stroke(f, line)
	return f
end

local function surface(parent: Instance, name: string, board: string, frame: string, w: number): (SurfaceGui, Frame)
	local gui = new("SurfaceGui", {
		Name = "Leaderboard_" .. name,
		Face = Enum.NormalId.Back,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		-- a touch of the street's light and below full brightness, so the pastels don't
		-- blow out under the map's bloom
		LightInfluence = SIGN_LIGHT_INFLUENCE,
		Brightness = SIGN_BRIGHTNESS,
		MaxDistance = 160,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, parent)
	gui:SetAttribute("Board", board) -- Client/Leaderboards points Adornee at this part
	gui:SetAttribute("Frame", frame) -- the frame part behind it
	-- "Sign", not "Face": a SurfaceGui has a Face property, which gui.Face would read instead
	local face = new("Frame", { Name = "Sign", Size = UDim2.fromOffset(w, H), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, gui)
	corner(face, 18)
	stroke(face, 4)
	return gui, face
end

local function header(face: Frame, title: string, sub: string, subColour: Color3)
	local h = new("Frame", { Name = "Header", Size = UDim2.new(1, 0, 0, HEADER), BackgroundColor3 = INK, BorderSizePixel = 0 }, face)
	corner(h, 16)
	-- square off the header's bottom corners
	new("Frame", { Name = "Square", Position = UDim2.new(0, 0, 1, -16), Size = UDim2.new(1, 0, 0, 16), BackgroundColor3 = INK, BorderSizePixel = 0 }, h)
	label(h, "Title", { Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 48), FontFace = HEAD, TextSize = 44, TextColor3 = WHITE, Text = title })
	label(h, "Sub", { Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 0, 22), TextSize = 18, TextColor3 = subColour, Text = sub })
end

-- -------------------------------- Big board -------------------------------- --

-- podium order on screen: 2nd, 1st, 3rd. Square photocards standing on steps
local SLOTS = {
	{ Place = 2, CardW = 172, StepH = 104, Step = WHITE, Bg = C("DCD3FF"), Tilt = -2, Number = 48 },
	{ Place = 1, CardW = 186, StepH = 150, Step = YELLOW, Bg = WHITE, Rainbow = true, Tilt = 0, Number = 64 },
	{ Place = 3, CardW = 172, StepH = 72, Step = PEACH, Bg = C("CDEBFA"), Tilt = 2, Number = 40 },
}
local COLUMN = 200 -- each podium column (its step's width)

local function mainSign(parent: Instance)
	local spec = Build.MAIN_SIGN
	local gui, face = surface(parent, spec.Name, spec.Board, spec.Frame, BW)
	face.BackgroundColor3 = MINT
	header(face, "LEADERBOARDS", "", YELLOW)

	-- tabs: the open one is coloured, lifted and has its shadow (painted by the client)
	local tabs = new("Frame", { Name = "Tabs", Position = UDim2.fromOffset(0, HEADER), Size = UDim2.fromOffset(BW, TABS_H), BackgroundTransparency = 1 }, face)
	local pad, gap = 22, if #Build.TABS > 5 then 10 else 14
	local tw = math.floor((BW - pad * 2 - gap * (#Build.TABS - 1) - 4) / #Build.TABS)
	for i, t in Build.TABS do
		local x = pad + (i - 1) * (tw + gap)
		local shadow = new("Frame", { Name = t.Name .. "Shadow", Position = UDim2.fromOffset(x + 4, 16 + 4), Size = UDim2.fromOffset(tw, 58), BackgroundColor3 = INK, BorderSizePixel = 0, Visible = i == 1 }, tabs)
		corner(shadow, 14)
		local b = new("TextButton", {
			Name = t.Name,
			Position = UDim2.fromOffset(x, 16),
			Size = UDim2.fromOffset(tw, 58),
			BackgroundColor3 = if i == 1 then BLUE else WHITE,
			AutoButtonColor = false,
			FontFace = HEAD,
			TextSize = if #Build.TABS > 5 then 17 else 19,
			TextColor3 = INK,
			Text = t.Label,
		}, tabs)
		corner(b, 14)
		stroke(b, 3)
	end

	local top = HEADER + TABS_H + 14
	local bottom = H - 20 - YOU_H - 14 -- where the podium + list end
	local podium = new("Frame", { Name = "Podium", Position = UDim2.fromOffset(pad, top), Size = UDim2.fromOffset(600, bottom - top), BackgroundTransparency = 1 }, face)
	local ph = bottom - top
	for k, s in SLOTS do
		local col = new("Frame", { Name = "Place" .. s.Place, Position = UDim2.fromOffset((k - 1) * COLUMN, 0), Size = UDim2.fromOffset(COLUMN, ph), BackgroundTransparency = 1 }, podium)
		local step = new("TextLabel", {
			Name = "Step",
			Position = UDim2.fromOffset(0, ph - s.StepH),
			Size = UDim2.fromOffset(COLUMN, s.StepH),
			BackgroundColor3 = s.Step,
			FontFace = HEAD,
			TextSize = s.Number,
			TextColor3 = INK,
			TextYAlignment = Enum.TextYAlignment.Bottom,
			Text = tostring(s.Place),
		}, col)
		corner(step, 14)
		stroke(step, 3)
		new("UIPadding", { PaddingBottom = UDim.new(0, 8) }, step)
		-- the photocard, overlapping its step a little
		local photoSize = s.CardW - 20
		local cardH = 10 + photoSize + 4 + 22 + 4 + 28 + 8
		local holder = new("Frame", { Name = "Card", Position = UDim2.fromOffset((COLUMN - s.CardW) / 2, ph - s.StepH - cardH + 14), Size = UDim2.fromOffset(s.CardW, cardH), BackgroundTransparency = 1, Rotation = s.Tilt, ZIndex = 2 }, col)
		local shade = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(6, 6), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, holder)
		corner(shade, 16)
		local c = new("Frame", { Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2 }, holder)
		corner(c, 16)
		stroke(c, 3)
		local photo = new("Frame", { Name = "Photo", Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(photoSize, photoSize), BackgroundColor3 = s.Bg, ClipsDescendants = true, ZIndex = 2 }, c)
		corner(photo, 10)
		stroke(photo, 2)
		if s.Rainbow then
			new("UIGradient", { Color = RAINBOW, Rotation = 25 }, photo)
		end
		new("ImageLabel", { Name = "Avatar", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = "", ZIndex = 2 }, photo)
		label(c, "PlayerName", { Position = UDim2.fromOffset(8, 10 + photoSize + 4), Size = UDim2.new(1, -16, 0, 22), TextSize = 18, Text = "—", ZIndex = 2 })
		label(c, "Value", { Position = UDim2.fromOffset(8, 10 + photoSize + 4 + 22 + 4), Size = UDim2.new(1, -16, 0, 28), FontFace = HEAD, TextSize = 24, Text = "", ZIndex = 2 })
	end

	local lx = pad + 600 + 22
	local list = card(face, "List", lx, top, BW - lx - pad, bottom - top, CREAM, 14, 0, 3)
	local rowH = math.floor((bottom - top - 20 - 7 * 6) / 7)
	for i = 1, 7 do
		local r = new("Frame", { Name = "Row" .. (i + 3), Position = UDim2.fromOffset(12, 10 + (i - 1) * (rowH + 7)), Size = UDim2.new(1, -24, 0, rowH), BackgroundColor3 = WHITE }, list)
		corner(r, 10)
		stroke(r, 2)
		label(r, "Rank", { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0, 40, 1, 0), FontFace = HEAD, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Left, Text = tostring(i + 3) })
		label(r, "PlayerName", { Position = UDim2.fromOffset(62, 0), Size = UDim2.new(1, -62 - 130, 1, 0), TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Text = "—" })
		label(r, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 0), Size = UDim2.new(0, 120, 1, 0), FontFace = HEAD, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	end

	-- You: always the player looking at the sign, wherever they are on the board
	local you = card(face, "You", pad, H - 20 - YOU_H, BW - pad * 2 - 4, YOU_H, MINE, 12, 4, 3)
	local chip = new("TextLabel", { Name = "Chip", Position = UDim2.fromOffset(18, 14), Size = UDim2.fromOffset(56, 28), BackgroundColor3 = INK, FontFace = BODY, TextSize = 15, TextColor3 = YELLOW, Text = "YOU" }, you)
	corner(chip, 7)
	label(you, "Rank", { Position = UDim2.fromOffset(88, 0), Size = UDim2.new(0, 90, 1, 0), FontFace = HEAD, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Text = "—" })
	label(you, "PlayerName", { Position = UDim2.fromOffset(184, 0), Size = UDim2.new(1, -184 - 180, 1, 0), TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Text = "You" })
	label(you, "Value", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 0), Size = UDim2.new(0, 160, 1, 0), FontFace = HEAD, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, Text = "" })
	return gui
end

-- The Top Collectors tab (design board "69 · Leaderboard · Top Collectors") on a big board that's
-- already built: the sixth tab (the row is laid out again for six), and on each podium card a
-- Flex photocard over the avatar with the player's headshot (FlexHead) on its corner, and on each
-- row a Rarity chip (the best card's rarity). Client/Leaderboards shows them on that tab only.
function Build.Collectors(starterGui: Instance)
	local Photocard = require(game:GetService("ReplicatedStorage").Modules.UI.Photocard)
	local gui = starterGui:FindFirstChild("Leaderboard_" .. Build.MAIN_SIGN.Name)
	local sign = gui.Sign
	local tabs = sign.Tabs
	if tabs:FindFirstChild("TopFans") and not tabs:FindFirstChild("TopCollectors") then
		-- (the shadow first: the button draws over it)
		local sh = tabs.TopFansShadow:Clone()
		sh.Name = "TopCollectorsShadow"
		sh.Visible = false
		sh.Parent = tabs
		local b = tabs.TopFans:Clone()
		b.Name = "TopCollectors"
		b.Text = "Top Collectors"
		b.Parent = tabs
	end
	local pad, gap = 22, 10
	local tw = math.floor((BW - pad * 2 - gap * (#Build.TABS - 1) - 4) / #Build.TABS)
	for i, t in Build.TABS do
		local x = pad + (i - 1) * (tw + gap)
		local b, sh = tabs:FindFirstChild(t.Name), tabs:FindFirstChild(t.Name .. "Shadow")
		if b and sh then
			b.Position = UDim2.fromOffset(x, 16)
			b.Size = UDim2.fromOffset(tw, 58)
			b.TextSize = 17
			sh.Position = UDim2.fromOffset(x + 4, 20)
			sh.Size = UDim2.fromOffset(tw, 58)
		end
	end

	for place = 1, 3 do
		local face = sign.Podium["Place" .. place].Card.Face
		for _, n in { "Flex", "FlexHead" } do
			local old = face:FindFirstChild(n)
			if old then
				old:Destroy()
			end
		end
		local photo = face.Photo
		local ph = photo.Size.Y.Offset
		local w = math.floor(ph * 0.75)
		local pc = Photocard.Build(face, "Flex", w - 6, ph - 6)
		pc.Position = UDim2.fromOffset(photo.Position.X.Offset + (photo.Size.X.Offset - w) / 2 + 3, photo.Position.Y.Offset + 3)
		pc.Visible = false
		for _, d in pc:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex += 2
			end
		end
		pc.ZIndex += 2
		local head = new("ImageLabel", { Name = "FlexHead", Position = UDim2.fromOffset(-10, -10), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = C("DCD3FF"), Image = "", Visible = false, ZIndex = 6 }, face)
		corner(head, 24)
		stroke(head, 3)
	end

	for i = 4, 10 do
		local r = sign.List["Row" .. i]
		local old = r:FindFirstChild("Rarity")
		if old then
			old:Destroy()
		end
		local chip = label(r, "Rarity", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -144, 0.5, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 26),
			BackgroundTransparency = 0,
			BackgroundColor3 = YELLOW,
			FontFace = BODY,
			TextSize = 14,
			Text = "FANSIGN",
			Visible = false,
		})
		corner(chip, 7)
		stroke(chip, 2)
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, chip)
	end
end

-- The Top Pulls tab (design board "112 · Rare-pull feed", B) on a big board that already has
-- Top Collectors: the seventh tab (the row is laid out again for seven). It shows today's best
-- pulls from every server with Top Collectors' pieces (the podium's Flex card + FlexHead, the
-- rows' Rarity chip), so it adds only the tab. Client/Leaderboards fills it (Engine/TopPulls).
function Build.Pulls(starterGui: Instance)
	local gui = starterGui:FindFirstChild("Leaderboard_" .. Build.MAIN_SIGN.Name)
	local tabs = gui.Sign.Tabs
	assert(tabs:FindFirstChild("TopCollectors"), "build Top Collectors first (Build.Collectors)")
	for _, n in { "TopPulls", "TopPullsShadow" } do
		local old = tabs:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	-- (the shadow first: the button draws over it)
	local sh = tabs.TopCollectorsShadow:Clone()
	sh.Name = "TopPullsShadow"
	sh.Visible = false
	sh.Parent = tabs
	local b = tabs.TopCollectors:Clone()
	b.Name = "TopPulls"
	b.Text = "Top Pulls"
	b.Parent = tabs
	local pad, gap = 22, 8
	local tw = math.floor((BW - pad * 2 - gap * (#Build.TABS - 1) - 4) / #Build.TABS)
	for i, t in Build.TABS do
		local x = pad + (i - 1) * (tw + gap)
		local tab, shadow = tabs[t.Name], tabs[t.Name .. "Shadow"]
		tab.Position = UDim2.fromOffset(x, 16)
		tab.Size = UDim2.fromOffset(tw, 58)
		tab.TextSize = 16
		shadow.Position = UDim2.fromOffset(x + 4, 20)
		shadow.Size = UDim2.fromOffset(tw, 58)
	end
end

-- The tab row made again from Build.TABS (boards that came off keep their data in PlayerData).
function Build.Tabs(starterGui: Instance)
	Build.Groups(starterGui) -- (the row is Build.TABS + the Switch now)
end

-- The four tabs and the Switch (design board 140g) on a big board that's already built: the
-- tab row is made again from Build.TABS (copies of its first tab, so the look it has is kept),
-- centred, and Sign.Switch is the small two-way switch over the podium's left (Opt1 / Opt2 +
-- shadows: the two boards of the open tab, "DUEL" / "ENCORE" on Ranked S1). Each podium card's
-- Face gets a Tier chip (top left, over the photo: the player's ranked tier). Client/Leaderboards
-- hides the Switch on a one-board tab and the chips off Ranked S1.
local TAB_W = 200
function Build.Groups(starterGui: Instance)
	local gui = starterGui:FindFirstChild("Leaderboard_" .. Build.MAIN_SIGN.Name)
	local sign = gui.Sign
	local tabs = sign.Tabs
	local first = nil
	for _, c in tabs:GetChildren() do
		if c:IsA("TextButton") and (first == nil or c.Position.X.Offset < first.Position.X.Offset) then
			first = c
		end
	end
	assert(first, "the big board has no tabs to copy")
	local tabT = first:Clone()
	local shadowT = (tabs:FindFirstChild(first.Name .. "Shadow") or tabs:FindFirstChildWhichIsA("Frame")):Clone()
	for _, c in tabs:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local gap = 12
	local function button(parent: Instance, name: string, text: string, x: number, y: number, w: number, h: number, size: number, on: boolean, drop: number)
		local sh = shadowT:Clone()
		sh.Name = name .. "Shadow"
		sh.Position = UDim2.fromOffset(x + drop, y + drop)
		sh.Size = UDim2.fromOffset(w, h)
		sh.Visible = on
		sh.Parent = parent
		local b = tabT:Clone()
		b.Name = name
		b.Text = text
		b.TextSize = size
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, h)
		b.Parent = parent
		return b, sh
	end
	local row = #Build.TABS * TAB_W + (#Build.TABS - 1) * gap
	local x0 = math.floor((BW - row) / 2)
	for i, t in Build.TABS do
		button(tabs, t.Name, t.Label, x0 + (i - 1) * (TAB_W + gap), 16, TAB_W, 58, 19, i == 1, 4)
	end

	local old = sign:FindFirstChild("Switch")
	if old then
		old:Destroy()
	end
	local podium = sign.Podium
	local sw = new("Frame", { Name = "Switch", Position = UDim2.fromOffset(podium.Position.X.Offset + 18, podium.Position.Y.Offset + 10), Size = UDim2.fromOffset(300, 48), BackgroundTransparency = 1, ZIndex = 5 }, sign)
	for i, label in { "DUEL", "ENCORE" } do
		local b, sh = button(sw, "Opt" .. i, label, (i - 1) * 154, 0, 142, 42, 17, i == 1, 3)
		b.ZIndex, sh.ZIndex = 6, 5
		local c = b:FindFirstChildOfClass("UICorner")
		if c then
			c.CornerRadius = UDim.new(0, 12)
		end
		local shc = sh:FindFirstChildOfClass("UICorner")
		if shc then
			shc.CornerRadius = UDim.new(0, 12)
		end
	end

	-- the Tier chips on the podium cards
	for place = 1, 3 do
		local face = podium["Place" .. place].Card.Face
		local oldChip = face:FindFirstChild("Tier")
		if oldChip then
			oldChip:Destroy()
		end
		local chip = label(face, "Tier", { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 0, BackgroundColor3 = PINK, FontFace = BODY, TextSize = 15, TextColor3 = INK, Text = "LEGEND", Visible = false, ZIndex = 6 })
		chip.TextXAlignment = Enum.TextXAlignment.Center
		corner(chip, 8)
		stroke(chip, 2.5)
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, chip)
	end
end

-- ------------------------------ Join the Group ----------------------------- --

local function joinSign(parent: Instance, groupPacks: number, groupTitle: string)
	local gui, face = surface(parent, Build.JOIN_SIGN.Name, Build.JOIN_SIGN.Board, Build.JOIN_SIGN.Frame, W)
	face.BackgroundColor3 = PINK
	header(face, "JOIN THE GROUP", "FREE REWARDS · ONE TIME", MINT)
	label(face, "Heading", { Position = UDim2.fromOffset(0, HEADER + 24), Size = UDim2.new(1, 0, 0, 36), FontFace = HEAD, TextSize = 30, Text = "3 free rewards for joining" })

	-- three reward photocards, the middle (group stage) biggest
	local top = HEADER + 24 + 36
	local area = 392
	local specs = {
		{ Name = "Packs", W = 186, H = 278, Big = `×{groupPacks}`, Small = "gen packs", Bg = C("FFF6D6") },
		{ Name = "Stage", W = 220, H = 330, Big = "Group stage", Small = "only from joining", Bg = C("4A3F78") },
		{ Name = "Title", W = 186, H = 278, Big = "Title", Small = "on your name tag", Bg = C("DCD3FF") },
	}
	local x = math.floor((W - (186 + 220 + 186) - 2 * 16) / 2)
	for _, s in specs do
		local y = top + math.floor((area - s.H) / 2)
		local c = card(face, s.Name, x, y, s.W, s.H, WHITE, 16, 6, 3)
		local art = new("Frame", { Name = "Art", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -10 - 8 - 22 - 34 - 4), BackgroundColor3 = s.Bg, ClipsDescendants = true }, c)
		corner(art, 10)
		stroke(art, 2)
		label(c, "Big", { Position = UDim2.new(0, 6, 1, -8 - 22 - 34), Size = UDim2.new(1, -12, 0, 34), FontFace = HEAD, TextSize = if s.Name == "Packs" then 32 else 25, Text = s.Big })
		label(c, "Small", { Position = UDim2.new(0, 6, 1, -8 - 22), Size = UDim2.new(1, -12, 0, 22), TextSize = 17, TextColor3 = MUTED, Text = s.Small })
		if s.Name == "Packs" then
			new("ImageLabel", { Name = "Pack", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(110, 110), BackgroundTransparency = 1, Image = GEN_PACK, ScaleType = Enum.ScaleType.Fit }, art)
		elseif s.Name == "Stage" then
			-- the drawn stage shows until the real one (CosmeticView, filled in by the client) has loaded
			local back = new("Frame", { Name = "Back", Position = UDim2.fromScale(0.18, 0.16), Size = UDim2.fromScale(0.64, 0.44), BackgroundColor3 = BLUE }, art)
			corner(back, 30)
			new("UIStroke", { Color = WHITE, Thickness = 3 }, back)
			local pad = new("Frame", { Name = "Pad", Position = UDim2.fromScale(0.22, 0.56), Size = UDim2.fromScale(0.56, 0.2), BackgroundColor3 = MINT }, art)
			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, pad)
			new("UIStroke", { Color = WHITE, Thickness = 3 }, pad)
			local tag = new("TextLabel", {
				Name = "Exclusive",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0, 0),
				Size = UDim2.fromOffset(120, 26),
				BackgroundColor3 = YELLOW,
				FontFace = HEAD,
				TextSize = 13,
				TextColor3 = INK,
				Text = "EXCLUSIVE",
				ZIndex = 3,
			}, c)
			corner(tag, 9)
			stroke(tag, 3)
		else
			local chip = new("TextLabel", {
				Name = "Chip",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(140, 42),
				BackgroundColor3 = YELLOW,
				FontFace = BODY,
				TextSize = 24,
				TextColor3 = INK,
				Text = groupTitle,
				Rotation = -4,
			}, art)
			corner(chip, 12)
			stroke(chip, 3)
		end
		x += s.W + 16
	end

	-- the button that follows this player (Join → Claim → Claimed ✓, painted by the client)
	local bottomTop = top + area
	label(face, "Note", { Position = UDim2.fromOffset(0, bottomTop + 20), Size = UDim2.new(1, 0, 0, 24), TextSize = 19, TextColor3 = C("4A2440"), Text = "" })
	local bw, bh = 460, 80
	local by = bottomTop + 20 + 24 + 14
	local shadow = new("Frame", { Name = "ButtonShadow", Position = UDim2.fromOffset((W - bw) / 2 + 6, by + 6), Size = UDim2.fromOffset(bw, bh), BackgroundColor3 = INK }, face)
	corner(shadow, 16)
	local button = new("TextButton", {
		Name = "Button",
		Position = UDim2.fromOffset((W - bw) / 2, by),
		Size = UDim2.fromOffset(bw, bh),
		BackgroundColor3 = MINT,
		FontFace = HEAD,
		TextSize = 30,
		TextColor3 = INK,
		Text = "JOIN THE GROUP",
		AutoButtonColor = false,
	}, face)
	corner(button, 16)
	stroke(button, 4)
	return gui
end

-- ------------------------------ Like goal sign ----------------------------- --

-- The third sign, left of the big board (design board "Fans 4"): Board3 / Frame3 / two Leg3s,
-- the Join sign's parts mirrored to the other end (they live in the place, not Rojo).
-- Client/Leaderboards fills in Count, Of, Bar.Fill + Bar.Left, the Reward card and the Hit
-- chip (Constants/LikeGoalConstants).
Build.LIKE_SIGN = { Board = "Board3", Frame = "Frame3", Name = "LikeGoal" }

local function likeSign(parent: Instance)
	local gui, face = surface(parent, Build.LIKE_SIGN.Name, Build.LIKE_SIGN.Board, Build.LIKE_SIGN.Frame, W)
	face.BackgroundColor3 = BLUE
	header(face, "LIKE GOAL", "HIT IT AND THE WHOLE SERVER WINS", MINT)

	label(face, "Count", { Position = UDim2.fromOffset(0, HEADER + 26), Size = UDim2.new(1, 0, 0, 84), FontFace = HEAD, TextSize = 80, Text = "1,240" })
	label(face, "Of", { Position = UDim2.fromOffset(0, HEADER + 112), Size = UDim2.new(1, 0, 0, 34), FontFace = HEAD, TextSize = 28, TextColor3 = C("2E4A66"), Text = "of 1,500 likes" })

	-- the bar: red fill on white, how many to go across it
	local barY, barW, barH = HEADER + 168, W - 68, 54
	local barShadow = new("Frame", { Name = "BarShadow", Position = UDim2.fromOffset(34 + 6, barY + 6), Size = UDim2.fromOffset(barW, barH), BackgroundColor3 = INK }, face)
	corner(barShadow, 27)
	local bar = card(face, "Bar", 34, barY, barW, barH, WHITE, 27, 0, 5)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.83, 1), BackgroundColor3 = C("FF5A4E"), BorderSizePixel = 0 }, bar)
	corner(fill, 27)
	label(bar, "Left", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 22, Text = "260 to go", ZIndex = 2 })

	-- the reward: a photocard like the Join sign's
	local cw, ch = 260, 250
	local cy = barY + barH + 46
	local reward = card(face, "Reward", (W - cw) / 2, cy, cw, ch, WHITE, 16, 6, 3)
	local art = new("Frame", { Name = "Art", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -84), BackgroundColor3 = C("FFF6D6") }, reward)
	corner(art, 10)
	stroke(art, 2)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(104, 104), BackgroundTransparency = 1, Image = "", ScaleType = Enum.ScaleType.Fit }, art)
	local big = label(reward, "Big", { Position = UDim2.new(0, 6, 1, -68), Size = UDim2.new(1, -12, 0, 34), FontFace = HEAD, TextScaled = true, Text = "2 roll tickets" })
	new("UITextSizeConstraint", { MaxTextSize = 24 }, big) -- longer rewards shrink to fit
	label(reward, "Small", { Position = UDim2.new(0, 6, 1, -34), Size = UDim2.new(1, -12, 0, 22), TextSize = 17, TextColor3 = MUTED, Text = "for everyone" })
	local tag = new("TextLabel", { Name = "Tag", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(150, 26), BackgroundColor3 = YELLOW, FontFace = HEAD, TextSize = 14, TextColor3 = INK, Text = "GOAL REWARD", ZIndex = 3 }, reward)
	corner(tag, 9)
	stroke(tag, 3)

	-- the last goal hit and what everyone got (hidden until one is)
	local code = new("TextLabel", {
		Name = "Hit",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(W / 2, cy + ch + 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = MINT,
		FontFace = HEAD,
		TextSize = 18,
		TextColor3 = INK,
		Text = "25 HIT! · everyone got 250 coins",
		Visible = false,
	}, face)
	corner(code, 12)
	stroke(code, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, code)

	label(face, "Footer", { Position = UDim2.new(0, 20, 1, -84), Size = UDim2.new(1, -40, 0, 56), TextSize = 20, TextColor3 = C("1E3A52"), TextWrapped = true, Text = "Like the game on its Roblox page\nto help us get there" })
	return gui
end

-- ---------------------------------- Build ---------------------------------- --

function Build.Build(starterGui: Instance)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
	local storage = game:GetService("ServerStorage")
	local legacy = storage:FindFirstChild("Leaderboards_Legacy")
	if legacy then
		legacy:Destroy()
	end
	legacy = Instance.new("Folder")
	legacy.Name = "Leaderboards_Legacy"
	for _, child in starterGui:GetChildren() do
		if child:IsA("SurfaceGui") and string.sub(child.Name, 1, 12) == "Leaderboard_" then
			child.Parent = legacy
		end
	end
	legacy.Parent = storage

	mainSign(starterGui)
	Build.Collectors(starterGui)
	Build.Groups(starterGui)
	joinSign(starterGui, RewardsCatalog.GROUP.GenPacks, RewardsCatalog.GROUP.Title)
	likeSign(starterGui)
	Build.Vibrant(starterGui)
end

-- just the like goal sign (the others stay as they are)
function Build.BuildLike(starterGui: Instance)
	local old = starterGui:FindFirstChild("Leaderboard_" .. Build.LIKE_SIGN.Name)
	if old then
		old:Destroy()
	end
	return likeSign(starterGui)
end

-- just the Join sign (the others stay as they are)
function Build.BuildJoin(starterGui: Instance)
	local RewardsCatalog = require(game:GetService("ReplicatedStorage").Constants.RewardsCatalog)
	local old = starterGui:FindFirstChild("Leaderboard_" .. Build.JOIN_SIGN.Name)
	if old then
		old:Destroy()
	end
	return joinSign(starterGui, RewardsCatalog.GROUP.GenPacks, RewardsCatalog.GROUP.Title)
end

-- ------------------------------ Vibrant pass ------------------------------- --

-- The "PlazaBoardsV3" look (design canvas 102a) laid over signs already built, so the Studio-only
-- extras (the VIP chips) are kept: gradient faces, a dot grid (one tiled image), yellow taglines
-- and white text with an ink edge on the coloured faces. Safe to run again.
-- The big board's face colour is still set per tab by the client; its Sheen only shades it.
local STICKER = C("FFE600")
local function seq(...: string): ColorSequence
	local hexes = { ... }
	local keys = {}
	for i, h in hexes do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#hexes - 1), C(h)))
	end
	return ColorSequence.new(keys)
end
local function sheen(p: GuiObject, colour: ColorSequence, rotation: number)
	local g = p:FindFirstChild("Sheen") or new("UIGradient", { Name = "Sheen" }, p)
	g.Color = colour
	g.Rotation = rotation
end
local function pop(l: Instance?)
	if l and l:IsA("TextLabel") then
		l.TextColor3 = WHITE
		l.TextStrokeColor3 = INK
		l.TextStrokeTransparency = 0
	end
end
-- the dot grid: one tiled image on the face, under everything (assets/ui/DotTile.png)
local DOT_TILE = "rbxassetid://81780873730574"
local function dots(face: Frame)
	local d = face:FindFirstChild("Dots") or new("ImageLabel", { Name = "Dots" }, face)
	d.Size = UDim2.fromScale(1, 1)
	d.BackgroundTransparency = 1
	d.Image = DOT_TILE
	d.ImageTransparency = 0.6
	d.ScaleType = Enum.ScaleType.Tile
	d.TileSize = UDim2.fromOffset(28, 28)
	d.ZIndex = 1 -- (0 doesn't draw) so everything else on the face goes up one, once
	if not face:GetAttribute("DotsRaised") then
		for _, x in face:GetDescendants() do
			if x:IsA("GuiObject") and x ~= d then
				x.ZIndex += 1
			end
		end
		face:SetAttribute("DotsRaised", true)
	end
	local round = face:FindFirstChildOfClass("UICorner")
	if round and not d:FindFirstChildOfClass("UICorner") then
		round:Clone().Parent = d
	end
end

local function stripe(face: Frame)
	local h = face:FindFirstChild("Header")
	if not h then
		return
	end
	local old = h:FindFirstChild("Stripe") -- the hazard stripe was tried and dropped (3 Dec 2026)
	if old then
		old:Destroy()
	end
	h.Sub.TextColor3 = STICKER
end

function Build.Vibrant(starterGui: Instance)
	local main = starterGui:FindFirstChild("Leaderboard_" .. Build.MAIN_SIGN.Name)
	if main then
		local face = main.Sign
		sheen(face, seq("FFFFFF", "D4CCFF", "A9B4E8"), 35) -- shades whatever colour the open tab paints
		stripe(face)
		dots(face)
		local you = face:FindFirstChild("You")
		if you then
			you.BackgroundColor3 = MINE
		end
	end

	local join = starterGui:FindFirstChild("Leaderboard_" .. Build.JOIN_SIGN.Name)
	if join then
		local face = join.Sign
		face.BackgroundColor3 = WHITE
		sheen(face, seq("2FD3FF", "18B8C9", "3BE3A0"), 35)
		stripe(face)
		dots(face)
		pop(face:FindFirstChild("Heading"))
		pop(face:FindFirstChild("Note"))
	end

	local like = starterGui:FindFirstChild("Leaderboard_" .. Build.LIKE_SIGN.Name)
	if like then
		local face = like.Sign
		face.BackgroundColor3 = WHITE
		sheen(face, seq("FF6FB5", "FF3D9A", "FF8A3D"), 35)
		stripe(face)
		dots(face)
		pop(face:FindFirstChild("Count"))
		pop(face:FindFirstChild("Of"))
		pop(face:FindFirstChild("Footer"))
	end
end

return Build
