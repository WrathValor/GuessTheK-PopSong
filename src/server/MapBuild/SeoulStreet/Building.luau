--| SeoulStreet · Building
-- Builds one mixed-use Seoul building from a lot in Config.Lots: a shop on the ground floor with a
-- real interior, businesses stacked above it (each with its own sign), and a cluttered rooftop.
--   Building.build(lot) -> Model      (lot.CFrame = front-centre of the building at pavement level)
--
-- The building is drawn in its own frame: X across the front, +Z out toward the street, Y up.
-- Layers, in order: mass, storefront (+ interior), upper facade, signage, roof, pavement props, and
-- for shops players can go into (lot.Landmark) the landmark dressing: canopy, badge, light runner.
-- lot.Apartments (the fan room flats): every upper window is a flat, a Model "Flat" (Pane, curtains,
-- maybe an LED strip) with an Order the client lights them in (RoomController), a floor tag on each
-- floor, and the lobby door carries the FanRoomDoor prompt into the fan rooms.

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)
local Signs = require(script.Parent.Signs)
local Props = require(script.Parent.Props)
local Interiors = require(script.Parent.Interiors)

local Building = {}

local P = Config.Palette
local B = Config.Building
local M = Enum.Material
local V3 = Vector3.new
local rad = math.rad

local WALL_MATERIAL = {
	Tile = M.CeramicTiles, Brick = M.Brick, Concrete = M.Concrete, Plaster = M.Plaster, Smooth = M.SmoothPlastic,
}

--| Mass

local function mass(ctx)
	local pen, lot = ctx.pen, ctx.lot
	local W, D, H, GH = ctx.W, ctx.D, ctx.H, ctx.GH
	pen:box("Upper", V3(W, H - GH, D), V3(0, GH + (H - GH) / 2, -D / 2), ctx.wall, ctx.material, { CastShadow = true })
	if lot.Ground.Type == "shutter" then
		pen:box("GroundMass", V3(W, GH, D), V3(0, GH / 2, -D / 2), ctx.wall, ctx.material)
	else
		local ID = ctx.ID
		pen:box("GroundRear", V3(W, GH, D - ID), V3(0, GH / 2, -(ID + (D - ID) / 2)), ctx.wall, ctx.material)
		for _, side in { -1, 1 } do
			pen:box("Pier", V3(B.PierWidth, GH, ID), V3(side * (W / 2 - B.PierWidth / 2), GH / 2, -ID / 2), ctx.wall, ctx.material)
		end
		pen:box("Header", V3(ctx.inner, B.HeaderHeight, 1), V3(0, GH - B.HeaderHeight / 2, -0.5), ctx.trim)
	end
	pen:box("Belt", V3(W + 0.3, 0.5, 0.7), V3(0, GH + 0.25, 0.15), ctx.trim)
	pen:box("Footing", V3(W, 0.5, 0.3), V3(0, 0.25, -D - 0.1), P.Concrete, M.Concrete)
end

--| Storefront

local function glassBay(s, x0: number, x1: number, open: number, frame, single: boolean?)
	local width, middle = x1 - x0, (x0 + x1) / 2
	if width < 1 then
		return
	end
	s:box("Kick", V3(width, 0.9, 0.5), V3(middle, 0.45, -0.3), frame)
	s:box("ShopGlass", V3(width, open - 1.2, 0.14), V3(middle, 0.9 + (open - 1.2) / 2, -0.3), P.GlassShop, M.Glass, { Transparency = 0.72, CastShadow = false, CanCollide = true })
	s:box("Transom", V3(width, 0.3, 0.5), V3(middle, open - 0.15, -0.3), frame)
	local panes = if single then 1 else math.max(1, math.floor(width / 4.6 + 0.5)) -- (single: one big pane, nothing across what's shown behind it)
	for index = 0, panes do
		s:box("Mullion", V3(0.24, open, 0.5), V3(x0 + width * index / panes, open / 2, -0.3), frame)
	end
end

local function awning(s, width: number, y: number, colours)
	local depth, slope = 3.4, rad(17)
	local strips = math.clamp(math.floor(width / 2.2), 4, 12)
	for index = 1, strips do
		local x = -width / 2 + width * (index - 0.5) / strips
		s:box("Awning", V3(width / strips, 0.16, depth), CFrame.new(x, y - math.sin(slope) * depth / 2, math.cos(slope) * depth / 2) * CFrame.Angles(slope, 0, 0), colours[(index % 2) + 1], M.Fabric, { CastShadow = true })
	end
	local dropY, dropZ = y - math.sin(slope) * depth, math.cos(slope) * depth
	s:box("AwningValance", V3(width, 0.7, 0.08), V3(0, dropY - 0.3, dropZ), colours[1], M.Fabric)
	for _, side in { -1, 1 } do
		s:rod("AwningArm", V3(side * (width / 2 - 0.3), y - 2.4, 0), V3(side * (width / 2 - 0.3), dropY, dropZ - 0.1), 0.12, P.Steel, M.Metal)
	end
end

local function storefront(ctx)
	local lot, rng = ctx.lot, ctx.rng
	local ground = lot.Ground
	local kind = ground.Type
	local inner, open, GH = ctx.inner, ctx.open, ctx.GH
	local frame = Kit.color(ground.Frame or P.Ink)
	local accent = Kit.color(ground.Accent or P.Pink)
	local s = ctx.pen:group("Storefront")

	if kind == "shutter" then
		s:box("ShutterPier", V3(ctx.W, GH, 0.4), V3(0, GH / 2, 0.2), ctx.wall, ctx.material)
		s:box("Shutter", V3(inner, open, 0.2), V3(0, open / 2, 0.45), "8E8B9C", M.Metal)
		for y = 0.9, open - 0.6, 0.9 do
			s:box("ShutterSlat", V3(inner, 0.08, 0.06), V3(0, y, 0.57), "6C697A", M.Metal)
		end
		s:box("ShutterHousing", V3(inner + 0.4, 1, 0.9), V3(0, open - 0.5, 0.6), P.Steel, M.Metal)
		s:box("ShutterFoot", V3(inner, 0.35, 0.35), V3(0, 0.18, 0.5), P.Steel, M.Metal)
		s:box("ShutterLock", V3(0.7, 0.5, 0.2), V3(0, 0.75, 0.6), P.Tactile, M.Metal)
		Signs.poster(s, 2.6, 3.6, V3(-inner / 2 + 2.4, 5, 0.56), "COMING SOON", accent, P.Cream)
		ctx.signZ = 0.4
		return
	end

	-- the room: floor, back wall, side linings, dropped ceiling, lights
	local ID = ctx.ID
	s:box("ShopFloor", V3(inner, 0.1, ID), V3(0, 0.05, -ID / 2), ground.Floor or "C9C2D6", M.SmoothPlastic)
	s:box("BackWall", V3(inner, open, 0.2), V3(0, open / 2, -ID + 0.1), ground.BackWall or "DDD3C4")
	for _, side in { -1, 1 } do
		s:box("SideLining", V3(0.1, open, ID), V3(side * (inner / 2 - 0.05), open / 2, -ID / 2), ground.BackWall or "DDD3C4")
	end
	s:box("ShopCeiling", V3(inner, 0.2, ID - 1), V3(0, open + 0.1, -ID / 2 - 0.5), "CFC8D6")
	local landmark = lot.Landmark
	local inside = if landmark then B.LandmarkLight else B.ShopLight
	for index, z in { -ID * 0.3, -ID * 0.72 } do
		local strip = s:box("LightStrip", V3(inner * 0.6, 0.1, 0.5), V3(0, open - 0.06, z), P.ShopWarm, M.Neon, { Transparency = 0.2 })
		if index == 1 or landmark then
			Kit.light(strip, "PointLight", { Range = inside.Range, Brightness = inside.Brightness, Color = P.ShopWarm, Shadows = false })
		end
	end

	-- the front (landmark shops get wider doors)
	local doorWidth = if landmark then 7 else 5
	local doorX = if ground.Door == "left" then -inner / 2 + doorWidth / 2 + 0.5 elseif ground.Door == "right" then inner / 2 - doorWidth / 2 - 0.5 else 0
	ctx.doorX, ctx.doorHalf = doorX, doorWidth / 2 + 1
	if kind == "open" then
		s:box("ShutterHousing", V3(inner, 1, 1), V3(0, open - 0.5, -0.5), P.Steel, M.Metal)
		for _, side in { -1, 1 } do
			s:box("ShutterTrack", V3(0.3, open, 0.4), V3(side * (inner / 2 - 0.15), open / 2, -0.5), P.Steel, M.Metal)
		end
		s:box("Threshold", V3(inner, 0.12, 0.7), V3(0, 0.06, -0.3), P.SteelLight, M.DiamondPlate)
		ctx.doorX, ctx.doorHalf = 0, ctx.W / 2 - 5.5
	elseif kind == "food" then
		doorX = -inner / 2 + doorWidth / 2 + 0.3
		ctx.doorX = doorX
		local run = inner - doorWidth - 0.9
		local x = inner / 2 - run / 2
		s:box("ServeCounter", V3(run, 3.3, 1.5), V3(x, 1.65, -0.85), accent, M.CeramicTiles, { CanCollide = true })
		s:box("ServeTop", V3(run + 0.3, 0.2, 2), V3(x, 3.4, -0.85), P.SteelLight, M.Metal)
		s:box("SneezeGuard", V3(run - 1, 1.7, 0.12), V3(x, 4.4, -0.2), P.GlassShop, M.Glass, { Transparency = 0.7, CastShadow = false })
		for index = 0, 2 do
			s:box("Tray", V3(1.8, 0.25, 1), V3(x - run / 2 + 1.6 + index * 2.2, 3.65, -0.9), Kit.pick(rng, { "D98B3A", "C4361F", "E8D8B0" }), M.SmoothPlastic)
		end
		Signs.menuStrip(s, run, V3(x, open - 1.2, -0.8), ground.Menu or { { "메뉴", "5,000" } }, accent)
		for _, edge in { doorX - doorWidth / 2, doorX + doorWidth / 2 } do
			s:box("DoorPost", V3(0.3, open, 0.5), V3(edge, open / 2, -0.3), frame)
		end
	else -- glass, cafe, popup
		glassBay(s, -inner / 2, doorX - doorWidth / 2, open, frame, lot.Displays ~= nil)
		glassBay(s, doorX + doorWidth / 2, inner / 2, open, frame, lot.Displays ~= nil)
		s:box("DoorHead", V3(doorWidth, 0.3, 0.5), V3(doorX, 8.15, -0.3), frame)
		s:box("DoorTransom", V3(doorWidth, open - 8.3, 0.14), V3(doorX, 8.3 + (open - 8.3) / 2, -0.3), P.GlassShop, M.Glass, { Transparency = 0.72, CastShadow = false })
		for _, side in { -1, 1 } do
			s:box("DoorLeaf", V3(0.14, 8, doorWidth / 2 - 0.2), V3(doorX + side * (doorWidth / 2 - 0.1), 4, -0.3 - doorWidth / 4), P.GlassShop, M.Glass, { Transparency = 0.6, CastShadow = false })
			s:box("DoorPull", V3(0.2, 1.6, 0.14), V3(doorX + side * (doorWidth / 2 - 0.1), 4, -0.5), frame, M.Metal)
		end
		s:box("Doormat", V3(doorWidth - 0.8, 0.06, 1.6), V3(doorX, 0.03, 1), P.Ink, M.Fabric)
		if lot.Apartments then
			-- the way into the fan rooms (RoomController opens the Rooms screen; RoomService sends
			-- you back out 5 studs along its LookVector, so it faces the street)
			local door = s:box("FanRoomDoor", V3(doorWidth, 8, 0.2), CFrame.new(doorX, 4, 0.2) * CFrame.Angles(0, math.pi, 0), P.Ink, M.SmoothPlastic, {
				Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false,
			})
			-- say what it is: a lit "입장 · ENTER" over the door, and a display board behind each
			-- window showing a fan room
			-- (hung under the canopy, so it shows from the pavement)
			local under = open - (B.Canopy.Drop or 0) - B.Canopy.Thickness -- (the canopy's underside)
			local hangY = under - 0.6
			Signs.doorSign(s, doorWidth - 1, V3(doorX, hangY, 1.6), { Ko = "FAN ROOMS", En = "입장 · ENTER", Bg = P.Pink, Fg = P.Ink })
			for _, side in { -1, 1 } do
				s:rod("DoorSignHanger", V3(doorX + side * (doorWidth / 2 - 1), hangY + 0.7, 1.75), V3(doorX + side * (doorWidth / 2 - 1), under, 1.75), 0.08, P.Steel, M.Metal)
			end
			-- (plastic, not Glass: Glass hides the lit boards behind it)
			for _, pane in s.Parent:GetChildren() do
				if pane:IsA("BasePart") and pane.Material == M.Glass then
					pane.Material = M.SmoothPlastic
					pane.Transparency = 0.86
					pane.Reflectance = 0.12
				end
			end
			local boards = lot.Displays or {}
			for index, side in { -1, 1 } do
				local board = boards[index]
				if board then
					local left, right = if side < 0 then -inner / 2 else doorX + doorWidth / 2, if side < 0 then doorX - doorWidth / 2 else inner / 2
					local width = math.min(right - left - 1.6, 6)
					Signs.roomDisplay(s, width, width * 0.8, V3((left + right) / 2, 0.1, -1.3), board.Title, board.Line, board.Colour or accent, board.Art)
				end
			end
		end
		if kind == "popup" then
			for _, y in { 0.5, open - 0.5 } do
				s:box("NeonTube", V3(inner - 0.6, 0.14, 0.14), V3(0, y, 0.1), accent, M.Neon, { Transparency = 0.15 })
			end
		end
	end
	if landmark then
		ctx.matWidth = if kind == "open" then math.min(inner - 4, ctx.doorHalf * 2) else doorWidth + 1
	elseif ground.Awning then
		awning(s, inner + 1, open - 0.05, ground.Awning)
	end

	if ground.Interior then
		local room = s:group("Interior")
		Interiors.build(ground.Interior, room:at(V3(0, 0.1, 0)), inner - 0.2, ID - 0.3, open - 0.1, rng, accent)
	end
end

--| Upper facade

local function skipped(ctx, x: number, floor: number): boolean
	local skip = ctx.lot.Skip
	if skip and floor >= skip.From and floor <= skip.To and math.abs(x) < skip.HalfWidth then
		return true
	end
	local screen = ctx.lot.Screen
	return screen ~= nil and floor >= screen.From and floor <= screen.To and math.abs(x) < screen.Width / 2 + 1.2
end

local function balcony(f, rng, x: number, y: number, width: number)
	f:box("BalconySlab", V3(width + 1, 0.3, 2.6), V3(x, y, 1.3), P.Concrete, M.Concrete, { CastShadow = true })
	f:box("BalconyRail", V3(width + 1, 0.16, 0.16), V3(x, y + 3, 2.5), P.Steel, M.Metal)
	f:box("BalconyPanel", V3(width + 0.8, 2.6, 0.08), V3(x, y + 1.5, 2.5), P.GlassDark, M.Glass, { Transparency = 0.45, CastShadow = false })
	for _, side in { -1, 1 } do
		f:box("BalconySide", V3(0.1, 2.9, 2.5), V3(x + side * (width / 2 + 0.45), y + 1.55, 1.3), P.Steel, M.Metal)
	end
	if rng:NextNumber() < 0.6 then
		f:cyl("BalconyPot", 0.8, 0.8, V3(x - width / 2 + 0.6, y + 0.55, 1.9), "C97B4A", M.SmoothPlastic)
		f:ball("BalconyPlant", 1.2, V3(x - width / 2 + 0.6, y + 1.4, 1.9), Kit.pick(rng, P.Leaf), M.Grass)
	else
		f:box("DryingRack", V3(1.8, 0.1, 1.2), V3(x + width / 2 - 1, y + 2.2, 1.4), P.SteelLight, M.Metal)
		f:box("Laundry", V3(1.4, 1.3, 0.06), V3(x + width / 2 - 1, y + 1.5, 1.4), Kit.pick(rng, { P.Cream, P.Blue, P.Pink }), M.Fabric)
	end
end

local function airCon(f, x: number, y: number)
	f:box("ACUnit", V3(2.4, 1.6, 1.2), V3(x, y, 0.8), "D8D5E0", M.Metal)
	f:cyl("ACFan", 0.08, 1.2, CFrame.new(x - 0.3, y, 1.42) * CFrame.Angles(rad(90), 0, 0), "55516A", M.Metal)
	f:box("ACBracket", V3(2.6, 0.14, 1.3), V3(x, y - 0.87, 0.75), P.Steel, M.Metal)
	f:rod("ACPipe", V3(x + 1.1, y + 0.3, 0.25), V3(x + 1.1, y + 2.2, 0.25), 0.12, "D8D5E0", M.SmoothPlastic)
end

-- A flat's window (lot.Apartments): drawn lit, with curtains drawn to the sides and, in some, an LED
-- strip along the top. It's a Model "Flat" with an Order; the Pane keeps how it looks lit (LitColour,
-- LitTransparency) so the client can switch it off and on.
local function flat(ctx, f, x: number, centreY: number, width: number, tall: number, order: number)
	local rng = ctx.rng
	local g = f:group("Flat")
	g.Parent:SetAttribute("Order", order)
	g:box("Reveal", V3(width + 0.5, tall + 0.5, 0.16), V3(x, centreY, 0.08), P.SignCase)
	g:box("Sill", V3(width + 0.9, 0.28, 0.8), V3(x, centreY - tall / 2 - 0.3, 0.4), ctx.trim)
	local glow = Kit.pick(rng, { P.WindowWarm, P.WindowWarm, "F2C9A0", "E9D9F2" })
	local dim = rng:NextNumber(B.Glow[1] - 0.1, B.Glow[1] + 0.1) -- (a bit brighter than the street's: someone's home)
	local pane = g:box("Pane", V3(width, tall, 0.1), V3(x, centreY, 0.19), glow, M.Neon, { CastShadow = false, Transparency = dim })
	pane:SetAttribute("LitColour", pane.Color)
	pane:SetAttribute("LitTransparency", dim)
	g:box("Mullion", V3(0.16, tall, 0.12), V3(x, centreY, 0.27), ctx.trim)
	local curtain = Kit.pick(rng, { P.Pink, P.Lilac, P.Mint, P.Blue, P.Yellow, P.Cream })
	local side = width * rng:NextNumber(0.18, 0.26)
	for _, edge in { -1, 1 } do
		g:box("Curtain", V3(side, tall - 0.1, 0.06), V3(x + edge * (width - side) / 2, centreY, 0.25), curtain, M.Fabric, { CastShadow = false })
	end
	g:box("CurtainRail", V3(width, 0.12, 0.1), V3(x, centreY + tall / 2 - 0.1, 0.3), P.Steel, M.Metal)
	if rng:NextNumber() < 0.4 then
		g:box("LED", V3(width - 2 * side - 0.2, 0.18, 0.06), V3(x, centreY + tall / 2 - 0.35, 0.27), Kit.pick(rng, { "FF5FA8", "5FB8FF", "B98CFF" }), M.Neon, { CastShadow = false, Transparency = 0.05 })
	end
end

local function window(ctx, f, ribbon: boolean, x: number, centreY: number, bay: number, tall: number, floor: number, index: number)
	local rng = ctx.rng
	if ctx.lot.Apartments and not ribbon then
		local width = bay - (ctx.lot.WindowGap or 2.6)
		ctx.flats += 1
		flat(ctx, f, x, centreY, width, tall, ctx.order[ctx.flats] or ctx.flats)
		local floorY = centreY - tall / 2 - 2.2
		if ctx.lot.Balcony and (index + floor) % 2 == 0 then
			balcony(f, rng, x, floorY + 1.3, width)
		elseif rng:NextNumber() < B.ACChance then
			airCon(f, x + width / 2 - 1.2, floorY + 1)
		end
		return
	end
	local width = if ribbon then bay - 0.3 else bay - (ctx.lot.WindowGap or 2.6)
	local lit = rng:NextNumber() < B.LitChance
	local glow = Kit.pick(rng, { P.WindowWarm, P.WindowWarm, P.WindowWarm, P.WindowCool, P.WindowTV })
	if not ribbon then
		f:box("Reveal", V3(width + 0.5, tall + 0.5, 0.16), V3(x, centreY, 0.08), P.SignCase)
		f:box("Sill", V3(width + 0.9, 0.28, 0.8), V3(x, centreY - tall / 2 - 0.3, 0.4), ctx.trim)
	end
	local dim = rng:NextNumber(B.Glow[1], B.Glow[2])
	f:box("Pane", V3(width, tall, 0.1), V3(x, centreY, 0.19), if lit then glow else P.GlassDark, if lit then M.Neon else M.Glass, {
		CastShadow = false, Reflectance = if lit then 0 else 0.2, Transparency = if lit then dim else 0,
	})
	f:box("Mullion", V3(0.16, tall, 0.12), V3(x, centreY, 0.27), ctx.trim)
	if rng:NextNumber() < B.BlindChance then
		local drop = tall * rng:NextNumber(0.25, 0.7)
		f:box("Blind", V3(width - 0.1, drop, 0.05), V3(x, centreY + tall / 2 - drop / 2, 0.26), if lit then glow else P.Blind, if lit then M.Neon else M.Fabric, { Transparency = if lit then dim - 0.2 else 0, CastShadow = false })
	end
	if ribbon then
		return
	end
	local floorY = centreY - tall / 2 - 2.2
	if ctx.lot.Balcony and (index + floor) % 2 == 0 then
		balcony(f, rng, x, floorY + 1.3, width)
	elseif rng:NextNumber() < B.ACChance then
		airCon(f, x + width / 2 - 1.2, floorY + 1)
	end
end

local function facade(ctx)
	local lot, rng = ctx.lot, ctx.rng
	local W, D, H, GH, FH = ctx.W, ctx.D, ctx.H, ctx.GH, ctx.FH
	local f = ctx.pen:group("Facade")
	local ribbon = lot.Windows == "ribbon"
	local bays = math.max(2, math.floor(W / (lot.BayWidth or 7.5) + 0.5))
	local bay = (W - 1.8) / bays
	local tall = FH - 4.6

	for _, side in { -1, 1 } do
		f:box("Pilaster", V3(0.9, H - GH, 0.35), V3(side * (W / 2 - 0.45), GH + (H - GH) / 2, 0.17), ctx.trim)
	end
	if lot.Apartments then
		-- the order the flats light up in: shuffled, so the lit ones are spread over the building
		ctx.flats, ctx.order = 0, {}
		local count = bays * (lot.Floors - 1)
		for index = 1, count do
			ctx.order[index] = index
		end
		for index = count, 2, -1 do
			local swap = rng:NextInteger(1, index)
			ctx.order[index], ctx.order[swap] = ctx.order[swap], ctx.order[index]
		end
	end
	f:box("Cornice", V3(W + 0.8, 0.9, 1.1), V3(0, H - 0.45, 0.25), ctx.trim)

	for floor = 2, lot.Floors do
		local floorY = GH + (floor - 2) * FH
		local centreY = floorY + 2.2 + tall / 2
		if floor > 2 then
			f:box("FloorBand", V3(W - 1.8, 0.3, 0.25), V3(0, floorY, 0.12), ctx.trim)
		end
		if lot.Apartments then
			-- the floor's number, a small cream tag beside the first window
			local tag = f:box("FloorTag", V3(1.2, 0.9, 0.12), V3(-W / 2 + 1.45, centreY + tall / 2 - 0.5, 0.3), P.Cream, M.SmoothPlastic, { CastShadow = false })
			Kit.label(Kit.surface(tag, Enum.NormalId.Back, { PixelsPerStud = 40, Brightness = 0.8 }), floor .. "F", { Font = Kit.font("Heavy", Config.Fonts), Color = P.Ink, Size = UDim2.fromScale(0.8, 0.7) })
		end
		if ribbon then
			local spans = { { -W / 2 + 1.2, W / 2 - 1.2 } }
			local skip = lot.Skip
			local half = if skip and floor >= skip.From and floor <= skip.To then skip.HalfWidth elseif lot.Screen and floor >= lot.Screen.From and floor <= lot.Screen.To then lot.Screen.Width / 2 + 1.2 else nil
			if half then
				spans = { { -W / 2 + 1.2, -half }, { half, W / 2 - 1.2 } }
			end
			for _, span in spans do
				local width = span[2] - span[1]
				if width > 1 then
					f:box("Reveal", V3(width, tall + 0.4, 0.14), V3((span[1] + span[2]) / 2, centreY, 0.07), P.SignCase)
					f:box("Sill", V3(width + 0.4, 0.3, 0.7), V3((span[1] + span[2]) / 2, centreY - tall / 2 - 0.3, 0.35), ctx.trim)
				end
			end
		end
		for index = 1, bays do
			local x = -W / 2 + 0.9 + bay * (index - 0.5)
			if not skipped(ctx, x, floor) then
				window(ctx, f, ribbon, x, centreY, bay, tall, floor, index)
			end
		end
	end

	-- services: a drainpipe down one corner, and the yellow gas line every Seoul shopfront has
	f:cyl("Drainpipe", H - 0.6, 0.45, V3(-W / 2 + 0.45, (H - 0.6) / 2 + 0.3, 0.6), "77728A", M.Metal)
	f:box("DrainShoe", V3(0.6, 0.5, 0.9), V3(-W / 2 + 0.45, 0.35, 0.8), "77728A", M.Metal)
	for clamp = 1, lot.Floors - 1 do
		f:box("DrainClamp", V3(0.7, 0.2, 0.4), V3(-W / 2 + 0.45, GH + clamp * FH - 4, 0.5), P.Steel, M.Metal)
	end
	if lot.Ground.Type ~= "shutter" and rng:NextNumber() < 0.7 then
		f:rod("GasPipe", V3(-W / 2 + 2, GH + 1.15, 0.55), V3(W / 2 - 1.7, GH + 1.15, 0.55), 0.2, P.Tactile, M.Metal, true)
		f:rod("GasPipe", V3(W / 2 - 1.7, GH + 1.15, 0.55), V3(W / 2 - 1.7, GH - B.HeaderHeight - 2, 0.55), 0.2, P.Tactile, M.Metal, true)
	end

	-- a few windows down each side, for the walls that show above shorter neighbours
	for floor = 3, lot.Floors do
		local centreY = GH + (floor - 2) * FH + 2.2 + tall / 2
		for _, side in { -1, 1 } do
			for _, z in { -D * 0.3, -D * 0.7 } do
				local lit = rng:NextNumber() < B.LitChance * 0.7
				f:box("SidePane", V3(0.1, tall - 1, 3.4), V3(side * (W / 2 + 0.04), centreY, z), if lit then P.WindowWarm else P.GlassDark, if lit then M.Neon else M.Glass, {
					CastShadow = false, Transparency = if lit then B.Glow[2] else 0, Reflectance = if lit then 0 else 0.2,
				})
			end
		end
	end
end

--| Signage

local function signage(ctx)
	local lot = ctx.lot
	local W, GH, FH = ctx.W, ctx.GH, ctx.FH
	local s = ctx.pen:group("Signage")
	local z = ctx.signZ or 0

	if lot.Fascia then
		local width = math.min(lot.Fascia.Width or 999, ctx.inner - 0.6)
		Signs.fascia(s, width, B.HeaderHeight - 0.5, V3(0, GH - B.HeaderHeight / 2, z), lot.Fascia)
	end

	for _, spec in lot.Upper or {} do
		local floorY = GH + (spec.Floor - 2) * FH
		local width = math.clamp(spec.Width or W * 0.6, 8, 24)
		local shift = (if spec.Floor % 2 == 0 then -1 else 1) * (W - 1.8 - width) / 2 * 0.8
		if lot.Skip or lot.Screen then
			shift = 0
		end
		local tagged = table.clone(spec)
		tagged.Tag = spec.Floor .. "F"
		if not skipped(ctx, shift, spec.Floor) then
			Signs.floorSign(s, width, V3(shift, floorY + FH - 1.25, 0.2), tagged)
		end
	end

	for _, spec in lot.Vertical or {} do
		local bottom = GH + (spec.From - 2) * FH + 1.3
		local top = GH + (spec.To - 1) * FH - 1.3
		local side = if spec.Bay == "L" then -1 else 1
		-- no taller than its lettering needs, hung from the top of its span
		local wanted = utf8.len(spec.Ko) * 2.9 + (if spec.En and spec.En ~= "" then 2 else 0) + 1.4
		local height = math.min(top - bottom, wanted)
		Signs.blade(s, height, V3(side * (W / 2 - 0.45), top - height / 2, 0.35), spec)
	end

	local screen = lot.Screen
	if screen then
		local bottom = GH + (screen.From - 2) * FH + 1.6
		local top = GH + (screen.To - 1) * FH - 1.8
		local panel = Signs.billboard(s, screen.Width, top - bottom, V3(0, (bottom + top) / 2, 0.1), screen)
		Kit.light(panel, "SurfaceLight", { Face = Enum.NormalId.Back, Angle = 130, Range = 22, Brightness = 0.6, Color = screen.ColorFrom, Shadows = false })
	end
end

--| Roof

local ROOF = {}

function ROOF.bulkhead(r, rng, ctx)
	r:box("Bulkhead", V3(6.4, 6.2, 6.4), V3(0, 3.1, 0), ctx.wall, ctx.material, { CastShadow = true })
	r:box("BulkheadCap", V3(7, 0.4, 7), V3(0, 6.4, 0), ctx.trim)
	r:box("BulkheadDoor", V3(2.6, 4.8, 0.12), V3(0, 2.4, 3.22), P.Steel, M.Metal)
	r:box("BulkheadLamp", V3(0.7, 0.3, 0.3), V3(0, 5.3, 3.3), P.LampWarm, M.Neon, { Transparency = 0.2 })
end

function ROOF.tank(r, rng, ctx)
	for _, x in { -1.5, 1.5 } do
		for _, z in { -1.5, 1.5 } do
			r:box("TankLeg", V3(0.25, 2.6, 0.25), V3(x, 1.3, z), P.Steel, M.Metal)
		end
	end
	r:box("TankDeck", V3(4, 0.2, 4), V3(0, 2.7, 0), P.Steel, M.Metal)
	r:cyl("WaterTank", 4.4, 4.2, V3(0, 5, 0), Kit.pick(rng, { "E2B93B", "3F8FC9", "E2B93B" }), M.SmoothPlastic, { CastShadow = true })
	r:cyl("TankLid", 0.4, 2.6, V3(0, 7.4, 0), "CFA52E", M.SmoothPlastic)
	r:rod("TankPipe", V3(2.1, 4, 0), V3(2.1, 0.2, 0), 0.25, "77728A", M.Metal, true)
end

function ROOF.hvac(r, rng, ctx)
	r:box("HVACRails", V3(3.6, 0.3, 2.4), V3(0, 0.15, 0), P.Steel, M.Metal)
	r:box("HVAC", V3(3.4, 2.4, 2.8), V3(0, 1.5, 0), "D8D5E0", M.Metal, { CastShadow = true })
	r:cyl("HVACFan", 0.14, 2, V3(0, 2.78, 0), "55516A", M.Metal)
	r:box("HVACGrille", V3(2.6, 1.4, 0.06), V3(0, 1.5, 1.42), "8F8AA6", M.DiamondPlate)
end

function ROOF.duct(r, rng, ctx)
	r:box("Duct", V3(6.5, 1, 1), V3(0, 1.4, 0), P.SteelLight, M.Metal)
	r:box("DuctRiser", V3(1, 2.4, 1), V3(-3.2, 1.2, 0), P.SteelLight, M.Metal)
	r:box("DuctCowl", V3(1.4, 0.8, 1.4), V3(3.2, 2.2, 0), P.SteelLight, M.Metal)
	for _, x in { -1.4, 1.6 } do
		r:box("DuctStand", V3(0.2, 0.9, 1.2), V3(x, 0.45, 0), P.Steel, M.Metal)
	end
end

function ROOF.antenna(r, rng, ctx)
	local tall = rng:NextNumber(8, 12)
	r:cyl("Mast", tall, 0.25, V3(0, tall / 2, 0), P.SteelLight, M.Metal)
	for index = 1, 3 do
		r:box("MastBar", V3(3.2 - index * 0.6, 0.1, 0.1), V3(0, tall - index * 1.1, 0), P.SteelLight, M.Metal)
	end
	r:ball("Beacon", 0.4, V3(0, tall + 0.2, 0), "FF3B30", M.Neon)
	r:rod("MastStay", V3(0, tall * 0.6, 0), V3(1.8, 0.1, 1.8), 0.05, P.Steel, M.Metal)
	r:rod("MastStay", V3(0, tall * 0.6, 0), V3(-1.8, 0.1, 1.2), 0.05, P.Steel, M.Metal)
end

function ROOF.dish(r, rng, ctx)
	r:cyl("DishPost", 2.2, 0.25, V3(0, 1.1, 0), P.SteelLight, M.Metal)
	r:cyl("Dish", 0.2, 2.8, CFrame.new(0, 2.6, 0.3) * CFrame.Angles(rad(55), rad(rng:NextInteger(-40, 40)), 0), P.White, M.SmoothPlastic)
end

function ROOF.garden(r, rng, ctx)
	Props.planter(r:at(V3(-1.6, 0, -1.5)), { Rng = rng, Width = 4, Colour = P.Wood })
	Props.planter(r:at(V3(-1.6, 0, 1.5)), { Rng = rng, Width = 4, Colour = P.Wood })
	r:cyl("RoofTable", 0.14, 1.8, V3(2.2, 1.9, 0), P.Cream, M.SmoothPlastic)
	r:cyl("RoofTableStem", 1.8, 0.2, V3(2.2, 0.9, 0), P.Steel, M.Metal)
	r:cyl("RoofStool", 1.2, 0.9, V3(2.2, 0.6, 1.6), P.Wood, M.Wood)
	r:cyl("RoofStool", 1.2, 0.9, V3(3.6, 0.6, -0.6), P.Wood, M.Wood)
end

local function roof(ctx)
	local lot, rng = ctx.lot, ctx.rng
	local W, D, H = ctx.W, ctx.D, ctx.H
	local spec = lot.Roof or {}
	local r = ctx.pen:group("Roof"):at(V3(0, H, 0))
	r:box("RoofDeck", V3(W - 1.2, 0.16, D - 1.2), V3(0, 0.08, -D / 2), P[spec.Deck or "RoofGrey"], M.Concrete)
	r:box("Parapet", V3(W, 1.7, 0.6), V3(0, 0.85, -0.3), ctx.wall, ctx.material)
	r:box("Parapet", V3(W, 1.7, 0.6), V3(0, 0.85, -D + 0.3), ctx.wall, ctx.material)
	for _, side in { -1, 1 } do
		r:box("Parapet", V3(0.6, 1.7, D - 1.2), V3(side * (W / 2 - 0.3), 0.85, -D / 2), ctx.wall, ctx.material)
	end

	-- a handrail along the street edge
	local posts = math.max(2, math.floor(W / 5))
	for index = 0, posts do
		r:box("RailPost", V3(0.14, 1.5, 0.14), V3(-W / 2 + 0.4 + (W - 0.8) * index / posts, 2.45, -0.3), P.SteelLight, M.Metal)
	end
	r:box("Rail", V3(W - 0.8, 0.14, 0.14), V3(0, 3.2, -0.3), P.SteelLight, M.Metal)

	-- lay the items out on a grid of slots, back row first so the billboard keeps the front
	local columns = math.max(2, math.floor(W / 9))
	local rows = if spec.Sign then { -D * 0.72, -D * 0.45 } else { -D * 0.72, -D * 0.3 }
	local slots = {}
	for _, z in rows do
		for column = 1, columns do
			table.insert(slots, V3(-W / 2 + W * (column - 0.5) / columns, 0.16, z))
		end
	end
	for index = #slots, 2, -1 do
		local swap = rng:NextInteger(1, index)
		slots[index], slots[swap] = slots[swap], slots[index]
	end
	for index, item in spec.Items or {} do
		local slot = slots[index]
		if slot and ROOF[item] then
			ROOF[item](r:at(CFrame.new(slot) * CFrame.Angles(0, rad(rng:NextInteger(0, 3) * 90), 0)), rng, ctx)
		end
	end

	if spec.Sign then
		local width = math.min(W - 6, 24)
		local screen = Signs.roofBillboard(r, width, 7.5, V3(0, 0.16, -2.2), spec.Sign)
		Kit.light(screen, "SurfaceLight", { Face = Enum.NormalId.Back, Angle = 120, Range = 24, Brightness = 0.5, Color = spec.Sign.From, Shadows = false })
	end
end

--| Pavement props in front of the shop

local BOARD_LINES = {
	cafe = { "아메리카노 4.0", "달고나 라떼 5.5", "케이크 6.5" },
	record = { "중고 앨범 매입", "포토카드 교환", "TRADE-IN" },
	shelves = { "신상 입고", "NEW IN", "1+1" },
}

local function frontage(ctx)
	local lot, rng = ctx.lot, ctx.rng
	if not lot.Front then
		return
	end
	local g = ctx.pen:group("Frontage")
	-- slots run inward from both ends of the frontage, skipping the doorway
	local slots = {}
	for step = 0, 5 do
		for _, side in { -1, 1 } do
			local x = side * (ctx.W / 2 - 2.8 - step * 4.6)
			if x * side > 0.5 and math.abs(x - (ctx.doorX or 0)) > (ctx.doorHalf or 3.5) + 1.6 then
				table.insert(slots, x)
			end
		end
	end
	for index, kind in lot.Front do
		local x = slots[index]
		if not x then
			break
		end
		local spot = g:at(V3(x, 0, 1.9))
		if kind == "aboard" then
			Signs.aBoard(spot, V3(0, 0, 0.6), lot.Board and lot.Board.Title or "OPEN", lot.Board and lot.Board.Lines or BOARD_LINES[lot.Ground.Interior] or { "영업중", "어서오세요" })
		elseif kind == "bench" then
			Props.bench(g:at(V3(x, 0, 1.6)), { Width = 5 })
		elseif kind == "scooter" then
			Props.scooter(g:at(CFrame.new(x, 0, 2.6) * CFrame.Angles(0, rad(75), 0)), {})
		else
			Props.place(spot, kind, { Rng = rng, Accent = lot.Ground.Accent })
		end
	end
end

--| Landmark shops

-- A deep marquee canopy over the whole shop front: the shop's pastel, a thick ink outline like the
-- game's cards, a cream band with warm bulbs along the front edge, and a lit underside.
local function canopy(ctx, colour: Color3)
	local c = B.Canopy
	local s = ctx.pen:group("Canopy")
	local width, depth, thick = ctx.inner + 1.2, c.Depth, c.Thickness
	local top = ctx.open + 0.05 - (c.Drop or 0)
	local y = top - thick / 2
	s:box("Canopy", V3(width, thick, depth), V3(0, y, depth / 2), colour, M.SmoothPlastic, { CastShadow = true })
	s:box("CanopyRim", V3(width + 0.5, thick + 0.4, 0.35), V3(0, y, depth + 0.12), P.Ink)
	for _, side in { -1, 1 } do
		s:box("CanopyRim", V3(0.35, thick + 0.4, depth + 0.3), V3(side * (width / 2 + 0.12), y, depth / 2), P.Ink)
		s:rod("CanopyTie", V3(side * (width / 2 - 1), top + 3, 0.15), V3(side * (width / 2 - 1), top, depth - 0.4), 0.14, P.Steel, M.Metal)
	end
	s:box("CanopyBand", V3(width - 0.6, 0.5, 0.08), V3(0, y, depth + 0.33), P.Cream)
	local bulbs = math.floor(width / 1.5)
	for index = 1, bulbs do
		s:ball("MarqueeBulb", 0.4, V3(-width / 2 + 0.3 + (width - 0.6) * (index - 0.5) / bulbs, y, depth + 0.45), P.LampWarm, M.Neon)
	end
	local glow = s:box("CanopyGlow", V3(width - 1, 0.08, depth - 1), V3(0, top - thick - 0.05, depth / 2), P.ShopWarm, M.Neon, { Transparency = 0.2 })
	Kit.light(glow, "SurfaceLight", { Face = Enum.NormalId.Bottom, Angle = 150, Range = 16, Brightness = c.Light, Color = colour:Lerp(Color3.new(1, 1, 1), 0.5), Shadows = false })
end

-- A round lit badge on a bracket off one pier, facing along the street, with the shop's icon. It's
-- the only round sign on the street, so it reads as "you can go in here".
local function badge(ctx, spec, colour: Color3)
	local b = B.Badge
	local s = ctx.pen:group("Badge")
	local side = if spec.Side == "L" then -1 else 1
	local x = side * (ctx.W / 2 - 0.45)
	local y = ctx.GH + b.Height
	local radius = b.Diameter / 2
	local out = radius + 1.4
	s:box("BadgePlate", V3(0.9, 1.4, 0.25), V3(x, y + radius + 0.6, 0.12), P.Steel, M.Metal)
	s:rod("BadgeArm", V3(x, y + radius + 0.6, 0.2), V3(x, y + radius + 0.6, out + radius * 0.6), 0.22, P.Ink, M.Metal)
	for _, dz in { -radius * 0.55, radius * 0.55 } do
		s:rod("BadgeHanger", V3(x, y + radius + 0.6, out + dz), V3(x, y + radius * 0.82, out + dz), 0.1, P.Ink, M.Metal)
	end
	s:cyl("BadgeRim", 0.4, b.Diameter + 0.7, CFrame.new(x, y, out) * CFrame.Angles(0, 0, math.rad(90)), P.Ink, M.SmoothPlastic)
	local disc = s:cyl("Badge", 0.55, b.Diameter, CFrame.new(x, y, out) * CFrame.Angles(0, 0, math.rad(90)), colour, M.SmoothPlastic, { CastShadow = false })
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		Signs.icon(Kit.surface(disc, face, { Brightness = 1.2, PixelsPerStud = 64 }), spec.Icon, colour)
	end
	Kit.light(disc, "PointLight", { Range = 9, Brightness = 0.7, Color = colour, Shadows = false })
end

-- A soft strip of light running from the door to the kerb, edged with two brighter lines.
local function lightRunner(ctx, colour: Color3)
	local s = ctx.pen:group("LightRunner")
	local length = ctx.lot.Kerb or 9
	local width = ctx.matWidth or 8
	local x = ctx.doorX or 0
	local flat = { CastShadow = false, CanCollide = false, CanQuery = false }
	local mat = table.clone(flat)
	mat.Transparency = 0.7
	s:box("Runner", V3(width, 0.04, length), V3(x, 0.03, length / 2 + 0.2), colour, M.Neon, mat)
	local edge = table.clone(flat)
	edge.Transparency = 0.25
	for _, side in { -1, 1 } do
		s:box("RunnerEdge", V3(0.22, 0.05, length), V3(x + side * width / 2, 0.035, length / 2 + 0.2), colour, M.Neon, edge)
	end
end

local function landmarkDressing(ctx)
	local spec = ctx.lot.Landmark
	if not spec then
		return
	end
	local colour = Kit.color(spec.Colour)
	canopy(ctx, colour)
	-- (the round badge sign is gone: the street waypoints, Client/Waypoints, show the same icon
	-- over each place now; badge() stays for a lot that wants it back)
	lightRunner(ctx, colour)
end

--| Entry

function Building.build(lot)
	local model = Instance.new("Model")
	model.Name = lot.Name
	local ground = lot.Ground
	local ctx = {
		lot = lot,
		rng = Random.new(Kit.seed(lot.Name)),
		pen = Kit.pen(model, lot.CFrame),
		W = lot.Width, D = lot.Depth,
		GH = B.GroundHeight, FH = B.FloorHeight,
		H = B.GroundHeight + (lot.Floors - 1) * B.FloorHeight,
		ID = ground.Depth or B.InteriorDepth,
		inner = lot.Width - 2 * B.PierWidth,
		open = B.GroundHeight - B.HeaderHeight,
		wall = Kit.color(lot.Wall), trim = Kit.color(lot.Trim or P.Ink),
		material = WALL_MATERIAL[lot.Material or "Tile"],
	}
	mass(ctx)
	storefront(ctx)
	facade(ctx)
	signage(ctx)
	roof(ctx)
	frontage(ctx)
	landmarkDressing(ctx)
	return model
end

return Building
