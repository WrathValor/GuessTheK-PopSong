--| SeoulStreet · Signs
-- Street signage the way a Seoul high street wears it: boxed fascia signs over the shop, a sign strip
-- for every upper-floor business, blade signs sticking out with stacked Korean, menu boards, posters
-- and framed LED billboards. Every sign is a cased box mounted on something, never a floating panel.
--
-- A sign "spec" is a table: { Ko, En, Bg, Fg, Font, Dim, Tag }.

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)

local Signs = {}

local P = Config.Palette
local M = Enum.Material
local V3 = Vector3.new
local OUT = Enum.NormalId.Back -- a pen's +Z (out of the facade) is a part's Back face

local function font(name: string?): Font
	return Kit.font(name or "Heavy", Config.Fonts)
end

--| Text layouts

-- Fills a sign face. Long thin faces get one line (tag · Korean · English); squarer ones stack them.
local function fill(gui: SurfaceGui, spec, aspect: number)
	local ko, en = spec.Ko or "", spec.En or ""
	local face = font(spec.Font)
	if aspect >= 4.2 then
		local left = 0.03
		if spec.Tag then
			local pill = Instance.new("Frame")
			pill.BackgroundColor3 = Kit.color(spec.Fg)
			pill.BorderSizePixel = 0
			pill.AnchorPoint = Vector2.new(0, 0.5)
			pill.Position = UDim2.fromScale(left, 0.5)
			pill.Size = UDim2.fromScale(0.09, 0.62)
			pill.Parent = gui
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.3, 0)
			corner.Parent = pill
			Kit.label(pill, spec.Tag, { Font = font("Heavy"), Color = spec.Bg, Size = UDim2.fromScale(0.8, 0.7) })
			left += 0.12
		end
		local room = 0.97 - left
		if en == "" then
			Kit.label(gui, ko, { Font = face, Color = spec.Fg, Size = UDim2.fromScale(room, 0.72), Anchor = Vector2.new(0, 0.5), Position = UDim2.fromScale(left, 0.5) })
		else
			Kit.label(gui, ko, { Font = face, Color = spec.Fg, Size = UDim2.fromScale(room * 0.46, 0.72), Anchor = Vector2.new(0, 0.5), Position = UDim2.fromScale(left, 0.5) })
			Kit.label(gui, en, { Font = face, Color = spec.Fg, Size = UDim2.fromScale(room * 0.5, 0.44), Anchor = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.97, 0.5), Transparency = 0.1 })
		end
	elseif en == "" then
		Kit.label(gui, ko, { Font = face, Color = spec.Fg, Size = UDim2.fromScale(0.9, 0.74) })
	else
		Kit.label(gui, ko, { Font = face, Color = spec.Fg, Size = UDim2.fromScale(0.9, 0.54), Position = UDim2.fromScale(0.5, 0.37) })
		Kit.label(gui, en, { Font = face, Color = spec.Fg, Size = UDim2.fromScale(0.86, 0.24), Position = UDim2.fromScale(0.5, 0.79), Transparency = 0.1 })
	end
end

local function gradient(parent: GuiObject, from, to, rotation: number?)
	local fade = Instance.new("UIGradient")
	fade.Color = ColorSequence.new(Kit.color(from), Kit.color(to))
	fade.Rotation = rotation or 20
	fade.Parent = parent
	return fade
end

--| Boxed signs

-- A lit sign box. `at` is the centre of its back, flat against whatever it's mounted on.
-- Returns the face part (for adding a light).
function Signs.box(pen, name: string, width: number, height: number, depth: number, at, spec)
	local base = Kit.cf(at)
	pen:box(name .. "Case", V3(width, height, depth), base * CFrame.new(0, 0, depth / 2), spec.Case or P.SignCase, M.Metal)
	local face = pen:box(name, V3(width - 0.3, height - 0.3, 0.08), base * CFrame.new(0, 0, depth + 0.04), spec.Bg, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(face, OUT, { Brightness = if spec.Dim then 0.45 else 1.15 })
	fill(gui, spec, (width - 0.3) / (height - 0.3))
	return face
end

-- The main shop sign on the header band, with a soft wash of its own colour onto the pavement.
function Signs.fascia(pen, width: number, height: number, at, spec)
	local face = Signs.box(pen, "Fascia", width, height, 0.7, at, spec)
	if not spec.Dim then
		local lit = Config.Building.SignLight
		Kit.light(face, "SurfaceLight", { Face = OUT, Angle = 120, Range = lit.Range, Brightness = lit.Brightness, Color = spec.Bg, Shadows = false })
	end
	if not spec.Dim then
		-- a warm strip under the sign box, washing the pavement in front of the shop
		local soffit = Config.Building.SoffitLight
		local strip = pen:box("SoffitStrip", V3(width * 0.8, 0.08, 0.3), Kit.cf(at) * CFrame.new(0, -height / 2 - 0.05, 0.4), P.ShopWarm, M.Neon, { Transparency = 0.3 })
		Kit.light(strip, "SurfaceLight", { Face = Enum.NormalId.Bottom, Angle = 160, Range = soffit.Range, Brightness = soffit.Brightness, Color = P.ShopWarm, Shadows = false })
	end
	-- two little bracket lamps over the sign
	local base = Kit.cf(at)
	for _, side in { -1, 1 } do
		local x = side * width * 0.3
		pen:rod("SignLampArm", (base * CFrame.new(x, height / 2, 0.2)).Position, (base * CFrame.new(x, height / 2 + 0.5, 1.5)).Position, 0.12, P.Steel, M.Metal)
		pen:box("SignLamp", V3(0.9, 0.25, 0.45), base * CFrame.new(x, height / 2 + 0.45, 1.6), P.Steel, M.Metal)
	end
	return face
end

-- The strip sign of an upper-floor business ("3F 보컬 학원 VOCAL ACADEMY").
function Signs.floorSign(pen, width: number, at, spec)
	return Signs.box(pen, "FloorSign", width, 1.9, 0.45, at, spec)
end

-- A blade sign sticking out of the facade: stacked Korean on both sides, a short English tab below.
-- `at` is the centre of the sign's edge on the wall.
function Signs.blade(pen, height: number, at, spec)
	local base = Kit.cf(at)
	local reach, thick = 3, 0.8
	for _, y in { height / 2 - 0.8, -height / 2 + 0.8 } do
		pen:box("BladeBracket", V3(0.3, 0.3, 0.9), base * CFrame.new(0, y, 0.45), P.Steel, M.Metal)
	end
	local body = pen:box("Blade", V3(thick, height, reach), base * CFrame.new(0, 0, 0.8 + reach / 2), spec.Bg, M.SmoothPlastic, { CastShadow = false })
	pen:box("BladeCap", V3(thick + 0.2, 0.3, reach + 0.2), base * CFrame.new(0, height / 2 + 0.15, 0.8 + reach / 2), P.SignCase, M.Metal)
	pen:box("BladeCap", V3(thick + 0.2, 0.3, reach + 0.2), base * CFrame.new(0, -height / 2 - 0.15, 0.8 + reach / 2), P.SignCase, M.Metal)
	local tab = if spec.En and spec.En ~= "" then math.min(0.2, 1.7 / height) else 0
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Kit.surface(body, face, { Brightness = 1.15 })
		Kit.label(gui, Kit.stack(spec.Ko), {
			Font = font(spec.Font), Color = spec.Fg, LineHeight = 0.95,
			Size = UDim2.fromScale(0.74, 0.94 - tab), Anchor = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.03),
		})
		if tab > 0 then
			local strip = Instance.new("Frame")
			strip.BackgroundColor3 = Kit.color(spec.Fg)
			strip.BorderSizePixel = 0
			strip.AnchorPoint = Vector2.new(0.5, 1)
			strip.Position = UDim2.fromScale(0.5, 1)
			strip.Size = UDim2.fromScale(1, tab)
			strip.Parent = gui
			Kit.label(strip, spec.En, { Font = font("Heavy"), Color = spec.Bg, Size = UDim2.fromScale(0.86, 0.62) })
		end
	end
	return body
end

--| Boards and posters

-- A chalk A-board on the pavement. `lines` is a list of strings.
function Signs.aBoard(pen, at, title: string, lines: { string }, colour)
	local base = Kit.cf(at)
	for _, side in { -1, 1 } do
		local panel = pen:box("ABoard", V3(2.4, 3.8, 0.16), base * CFrame.new(0, 1.85, side * 0.5) * CFrame.Angles(math.rad(-side * 13), 0, 0), colour or "2E3B36", M.Wood)
		local gui = Kit.surface(panel, if side == 1 then OUT else Enum.NormalId.Front, { LightInfluence = 0.6 })
		Kit.label(gui, title, { Font = font("Marker"), Color = P.Yellow, Size = UDim2.fromScale(0.86, 0.26), Position = UDim2.fromScale(0.5, 0.18) })
		Kit.label(gui, table.concat(lines, "\n"), { Font = font("Marker"), Color = P.Cream, Size = UDim2.fromScale(0.82, 0.56), Position = UDim2.fromScale(0.5, 0.64) })
	end
	pen:box("ABoardHinge", V3(2.5, 0.2, 0.3), base * CFrame.new(0, 3.75, 0), P.WoodDark, M.Wood)
end

-- A row of backlit menu panels (item + price), hung over a food counter.
function Signs.menuStrip(pen, width: number, at, items: { { string } }, accent)
	local base = Kit.cf(at)
	local each = width / #items
	pen:box("MenuRail", V3(width, 0.2, 0.5), base * CFrame.new(0, 0.95, 0), P.Steel, M.Metal)
	for index, item in items do
		local x = -width / 2 + each * (index - 0.5)
		local panel = pen:box("MenuPanel", V3(each - 0.25, 1.7, 0.2), base * CFrame.new(x, 0, 0), P.Cream, M.SmoothPlastic, { CastShadow = false })
		local gui = Kit.surface(panel, OUT, { Brightness = 1 })
		Kit.label(gui, item[1], { Font = font("Heavy"), Color = P.Ink, Size = UDim2.fromScale(0.86, 0.46), Position = UDim2.fromScale(0.5, 0.33) })
		Kit.label(gui, "₩" .. item[2], { Font = font("Heavy"), Color = accent or P.Red, Size = UDim2.fromScale(0.8, 0.3), Position = UDim2.fromScale(0.5, 0.76) })
	end
end

-- A pasted-up gig poster (flat against a wall, lit only by the street).
function Signs.poster(pen, width: number, height: number, at, title: string, from, to)
	local sheet = pen:box("Poster", V3(width, height, 0.06), Kit.cf(at) * CFrame.new(0, 0, 0.03), from, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(sheet, OUT, { LightInfluence = 0.75 })
	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui
	gradient(backdrop, from, to, 90)
	Kit.label(backdrop, title, { Font = font("Poster"), Color = P.Ink, Size = UDim2.fromScale(0.86, 0.3), Position = UDim2.fromScale(0.5, 0.3) })
	Kit.label(backdrop, "12.24 · SEOUL", { Font = font("Condensed"), Color = P.Ink, Size = UDim2.fromScale(0.7, 0.12), Position = UDim2.fromScale(0.5, 0.82), Transparency = 0.2 })
	return sheet
end

-- Lettering stuck on a window.
function Signs.vinyl(pane: BasePart, text: string, colour)
	local gui = Kit.surface(pane, OUT, { LightInfluence = 0.2 })
	Kit.label(gui, text, { Font = font("Heavy"), Color = colour or P.White, Size = UDim2.fromScale(0.8, 0.3), Position = UDim2.fromScale(0.5, 0.5), Transparency = 0.1 })
end

--| Billboards

-- A framed LED billboard: steel surround, gradient screen, top lamps. `at` = centre of its back.
-- spec: { Ko, En, From, To, Fg }. Returns the screen part.
function Signs.billboard(pen, width: number, height: number, at, spec)
	local base = Kit.cf(at)
	pen:box("BillboardBack", V3(width + 0.8, height + 0.8, 0.5), base * CFrame.new(0, 0, 0.25), P.SignCase, M.Metal)
	local screen = pen:box("BillboardScreen", V3(width, height, 0.1), base * CFrame.new(0, 0, 0.55), spec.ColorFrom or spec.From, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(screen, OUT, { Brightness = 1.1, PixelsPerStud = 16 })
	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui
	gradient(backdrop, spec.ColorFrom or spec.From, spec.ColorTo or spec.To, 25)
	Kit.label(backdrop, spec.Ko, { Font = font("Heavy"), Color = spec.Fg or P.Ink, Size = UDim2.fromScale(0.84, 0.44), Position = UDim2.fromScale(0.5, 0.38) })
	Kit.label(backdrop, spec.En, { Font = font("Condensed"), Color = spec.Fg or P.Ink, Size = UDim2.fromScale(0.74, 0.2), Position = UDim2.fromScale(0.5, 0.76), Transparency = 0.1 })
	-- bezel
	pen:box("BillboardBezel", V3(width + 0.8, 0.4, 0.7), base * CFrame.new(0, height / 2 + 0.2, 0.45), P.Steel, M.Metal)
	pen:box("BillboardBezel", V3(width + 0.8, 0.4, 0.7), base * CFrame.new(0, -height / 2 - 0.2, 0.45), P.Steel, M.Metal)
	pen:box("BillboardBezel", V3(0.4, height, 0.7), base * CFrame.new(width / 2 + 0.2, 0, 0.45), P.Steel, M.Metal)
	pen:box("BillboardBezel", V3(0.4, height, 0.7), base * CFrame.new(-width / 2 - 0.2, 0, 0.45), P.Steel, M.Metal)
	-- lamps reaching over the top edge
	local lamps = math.max(2, math.floor(width / 7))
	for index = 1, lamps do
		local x = -width / 2 + width * (index - 0.5) / lamps
		pen:rod("BillboardArm", (base * CFrame.new(x, height / 2 + 0.4, 0.4)).Position, (base * CFrame.new(x, height / 2 + 0.9, 1.9)).Position, 0.14, P.Steel, M.Metal)
		pen:box("BillboardLamp", V3(1.1, 0.3, 0.5), base * CFrame.new(x, height / 2 + 0.85, 2), P.Steel, M.Metal)
	end
	return screen
end

-- A rooftop billboard: the same screen, stood on a braced steel frame. `at` = centre of the frame's
-- footing on the roof, facing +Z.
function Signs.roofBillboard(pen, width: number, height: number, at, spec)
	local base = Kit.cf(at)
	local lift = 2.6
	local posts = math.max(2, math.floor(width / 8) + 1)
	for index = 1, posts do
		local x = -width / 2 + width * (index - 1) / (posts - 1)
		pen:box("FramePost", V3(0.4, lift + height, 0.4), base * CFrame.new(x, (lift + height) / 2, -0.3), P.Steel, M.Metal)
		pen:rod("FrameBrace", (base * CFrame.new(x, 0.2, -3.4)).Position, (base * CFrame.new(x, lift + height * 0.7, -0.4)).Position, 0.25, P.Steel, M.Metal)
	end
	pen:box("FrameRail", V3(width, 0.3, 0.3), base * CFrame.new(0, lift - 0.3, -0.3), P.Steel, M.Metal)
	return Signs.billboard(pen, width, height, base * CFrame.new(0, lift + height / 2, -0.1), spec)
end

--| Icons

local function shape(parent: Instance, size: UDim2, position: UDim2, colour, round: number?, rotation: number?)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = size
	frame.Position = position
	frame.Rotation = rotation or 0
	frame.BackgroundColor3 = Kit.color(colour)
	frame.BorderSizePixel = 0
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(round or 0.15, 0)
	corner.Parent = frame
	return frame
end

local function outline(frame: GuiObject, thickness: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thickness or 5
	stroke.Color = Kit.color(P.Ink)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
	return stroke
end

local DRAW = {}

function DRAW.cards(root, accent)
	outline(shape(root, UDim2.fromScale(0.34, 0.48), UDim2.fromScale(0.42, 0.52), P.Cream, 0.14, -14))
	local front = shape(root, UDim2.fromScale(0.34, 0.48), UDim2.fromScale(0.58, 0.48), accent, 0.14, 10)
	outline(front)
	outline(shape(front, UDim2.fromScale(0.62, 0.42), UDim2.fromScale(0.5, 0.4), P.Cream, 0.2))
end

function DRAW.swap(root, accent)
	for _, row in { { 0.4, 1 }, { 0.6, -1 } } do
		local y, way = row[1], row[2]
		outline(shape(root, UDim2.fromScale(0.44, 0.1), UDim2.fromScale(0.5, y), P.Ink, 0.5), 2)
		outline(shape(root, UDim2.fromScale(0.17, 0.17), UDim2.fromScale(0.5 + way * 0.22, y), P.Ink, 0.15, 45), 2)
	end
end

function DRAW.star(root, accent)
	Kit.label(root, "★", { Font = Kit.font("Heavy", Config.Fonts), Color = P.Ink, Size = UDim2.fromScale(0.7, 0.7) })
end

function DRAW.note(root, accent)
	Kit.label(root, "♪", { Font = Kit.font("Heavy", Config.Fonts), Color = P.Ink, Size = UDim2.fromScale(0.72, 0.72) })
end

function DRAW.mic(root, accent)
	outline(shape(root, UDim2.fromScale(0.1, 0.36), UDim2.fromScale(0.5, 0.62), P.Ink, 0.5), 2)
	local head = shape(root, UDim2.fromScale(0.3, 0.3), UDim2.fromScale(0.5, 0.36), P.Cream, 0.5)
	outline(head)
	shape(head, UDim2.fromScale(0.9, 0.12), UDim2.fromScale(0.5, 0.5), P.Ink, 0.5)
end

function DRAW.home(root, accent)
	-- a roof (a turned square, its lower half hidden by the house), the house, a door
	outline(shape(root, UDim2.fromScale(0.38, 0.38), UDim2.fromScale(0.5, 0.45), accent, 0.1, 45))
	local house = shape(root, UDim2.fromScale(0.46, 0.32), UDim2.fromScale(0.5, 0.64), P.Cream, 0.1)
	outline(house)
	shape(house, UDim2.fromScale(0.26, 0.6), UDim2.fromScale(0.5, 0.7), P.Ink, 0.2)
end

function DRAW.camera(root, accent)
	local body = shape(root, UDim2.fromScale(0.58, 0.4), UDim2.fromScale(0.5, 0.54), P.Cream, 0.18)
	outline(body)
	outline(shape(root, UDim2.fromScale(0.2, 0.08), UDim2.fromScale(0.36, 0.31), P.Ink, 0.3), 2)
	local lens = shape(body, UDim2.fromScale(0.42, 0.6), UDim2.fromScale(0.5, 0.5), accent, 0.5)
	outline(lens)
end

-- Draws a landmark badge face: a cream disc with the shop's icon. kind: cards | swap | star | mic |
-- note | camera | home | market. Uses the drawn art (Config.BadgeImages) when there is one.
-- (the disc's surface can face upside down, on the north side: the art turns to stay upright)
function Signs.icon(gui: SurfaceGui, kind: string, accent)
	local art = Config.BadgeImages and Config.BadgeImages[kind]
	if art then
		local image = Instance.new("ImageLabel")
		image.Name = "BadgeArt"
		image.Size = UDim2.fromScale(1, 1)
		local disc = gui.Parent :: BasePart?
		image.Rotation = if disc and disc:IsA("BasePart") and disc.CFrame.UpVector.Y < 0 then 180 else 0
		image.BackgroundTransparency = 1
		image.Image = art
		image.Parent = gui
		return
	end
	local disc = shape(gui, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.5, 0.5), P.Cream, 0.5)
	outline(disc, 4)
	local draw = DRAW[kind]
	assert(draw, "SeoulStreet: no badge icon called " .. tostring(kind))
	draw(disc, accent)
end

--| Fan room apartments

-- A lit display board standing behind a shop window (the fan room apartments), drawn in the game's
-- Photocard look over a title and a line under it. art: "room" (default: a little fan room, pink
-- wall, framed cards, a bed, a plant, a wooden floor) or "cards" (three photocards fanned out with a
-- like badge). `at` = the centre of its bottom edge; it faces the street.
function Signs.roomDisplay(pen, width: number, height: number, at, title: string, line: string, accent, art: string?)
	local base = Kit.cf(at)
	pen:box("DisplayStand", V3(0.3, 1.2, 0.3), base * CFrame.new(0, 0.6, -0.15), P.Steel, M.Metal)
	pen:box("DisplayFoot", V3(1.6, 0.12, 0.8), base * CFrame.new(0, 0.06, -0.15), P.Steel, M.Metal)
	pen:box("DisplayCase", V3(width + 0.3, height + 0.3, 0.25), base * CFrame.new(0, 1.2 + height / 2, -0.15), P.Ink, M.SmoothPlastic)
	local face = pen:box("Display", V3(width, height, 0.06), base * CFrame.new(0, 1.2 + height / 2, 0.01), P.Cream, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(face, OUT, { Brightness = 1.1, PixelsPerStud = 40 })
	local card = shape(gui, UDim2.fromScale(0.94, 0.94), UDim2.fromScale(0.5, 0.5), P.Cream, 0.06)
	outline(card, 6)
	if art == "cards" then
		-- three photocards fanned out on a pastel panel, with a like badge
		local panel = shape(card, UDim2.fromScale(0.86, 0.56), UDim2.fromScale(0.5, 0.36), accent, 0.06)
		outline(panel, 5)
		for index, spec in { { 0.3, -14, P.Mint }, { 0.7, 14, P.Blue }, { 0.5, 0, P.Pink } } do
			local photo = shape(panel, UDim2.fromScale(0.24, 0.8), UDim2.fromScale(spec[1], 0.52), P.Cream, 0.1, spec[2])
			outline(photo, 4)
			local picture = shape(photo, UDim2.fromScale(0.8, 0.62), UDim2.fromScale(0.5, 0.4), spec[3], 0.12)
			outline(picture, 2)
			picture.ClipsDescendants = true
			-- a little head and shoulders on each card
			shape(picture, UDim2.fromScale(0.34, 0.3), UDim2.fromScale(0.5, 0.42), P.Cream, 0.5)
			shape(picture, UDim2.fromScale(0.7, 0.3), UDim2.fromScale(0.5, 0.92), P.Ink, 0.4)
			shape(photo, UDim2.fromScale(0.6, 0.07), UDim2.fromScale(0.5, 0.86), P.Ink, 0.5)
		end
		local like = shape(panel, UDim2.fromScale(0.2, 0.22), UDim2.fromScale(0.86, 0.17), P.Cream, 0.5)
		outline(like, 3)
		Kit.label(like, "♥ 24", { Font = font("Heavy"), Color = P.Red, Size = UDim2.fromScale(0.8, 0.62) })
	else
		-- the room
		local room = shape(card, UDim2.fromScale(0.86, 0.56), UDim2.fromScale(0.5, 0.36), accent, 0.06)
		outline(room, 5)
		local floor = shape(room, UDim2.fromScale(1, 0.26), UDim2.fromScale(0.5, 0.87), "E9C79A", 0.04)
		outline(floor, 4)
		for index, x in { 0.2, 0.36, 0.52 } do
			local photo = shape(room, UDim2.fromScale(0.12, 0.26), UDim2.fromScale(x, 0.3), P.Cream, 0.12, (index - 2) * 6)
			outline(photo, 3)
			shape(photo, UDim2.fromScale(0.7, 0.55), UDim2.fromScale(0.5, 0.42), Kit.pick(Random.new(index), { P.Lilac, P.Blue, P.Mint, P.Yellow }), 0.2)
		end
		local bed = shape(room, UDim2.fromScale(0.3, 0.2), UDim2.fromScale(0.76, 0.68), P.Lilac, 0.15)
		outline(bed, 4)
		outline(shape(bed, UDim2.fromScale(0.3, 0.5), UDim2.fromScale(0.2, 0.35), P.Cream, 0.3), 3)
		local plant = shape(room, UDim2.fromScale(0.1, 0.18), UDim2.fromScale(0.08, 0.62), "5FC27E", 0.5)
		outline(plant, 3)
	end
	-- the words
	Kit.label(card, title, { Font = font("Heavy"), Color = P.Ink, Size = UDim2.fromScale(0.88, 0.16), Position = UDim2.fromScale(0.5, 0.76) })
	Kit.label(card, line, { Font = font("Heavy"), Color = "6B6480", Size = UDim2.fromScale(0.8, 0.09), Position = UDim2.fromScale(0.5, 0.89) })
	Kit.light(face, "SurfaceLight", { Face = OUT, Angle = 110, Range = 7, Brightness = 0.4, Color = accent, Shadows = false })
	return face
end

-- A small lit box sign over a door (the fan room apartments' "입장 · ENTER").
function Signs.doorSign(pen, width: number, at, spec)
	return Signs.box(pen, "DoorSign", width, 1.4, 0.35, at, spec)
end

return Signs
