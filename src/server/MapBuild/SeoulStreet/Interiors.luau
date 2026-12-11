--| SeoulStreet · Interiors
-- What you see through a shop window. Each interior fills a box: X from -width/2 to width/2,
-- Z from -depth (the back wall) to 0 (the shop front), Y from 0 (the floor) to `height`.
-- The front 3 studs are left clear so players (and game fixtures) can stand inside the doorway.
--
-- Interiors.build(kind, pen, width, depth, height, rng, accent). Add a new kind by adding a function
-- to KINDS at the bottom.

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)
local Signs = require(script.Parent.Signs)
local Props = require(script.Parent.Props)

local Interiors = {}

local P = Config.Palette
local M = Enum.Material
local V3 = Vector3.new
local rad = math.rad

local STOCK = { P.Pink, P.Lilac, P.Blue, P.Mint, P.Yellow, P.Cream, P.Red }

--| Shared pieces

-- Shelving against the back wall between x0 and x1, stocked with boxes.
local function shelfWall(pen, rng, x0: number, x1: number, depth: number, height: number, colours)
	local width, middle = x1 - x0, (x0 + x1) / 2
	local z = -depth + 0.9
	pen:box("ShelfUnit", V3(width, height - 1.4, 0.3), V3(middle, (height - 1.4) / 2, -depth + 0.45), P.Wood, M.Wood)
	local tiers = math.min(4, math.floor((height - 2.5) / 1.9))
	for tier = 0, tiers - 1 do
		local y = 1.1 + tier * 1.9
		pen:box("Shelf", V3(width, 0.14, 1.1), V3(middle, y, z), P.Cream, M.SmoothPlastic)
		local count = math.max(2, math.floor(width / 1.5))
		for slot = 1, count do
			if rng:NextNumber() < 0.85 then
				local tall = rng:NextNumber(0.8, 1.4)
				local x = x0 + width * (slot - 0.5) / count
				pen:box("Stock", V3(rng:NextNumber(0.6, 1), tall, 0.6), V3(x, y + 0.07 + tall / 2, z), Kit.pick(rng, colours or STOCK), M.SmoothPlastic)
			end
		end
	end
end

local function counter(pen, x: number, z: number, width: number, colour, top)
	pen:box("Counter", V3(width, 3, 1.7), V3(x, 1.5, z), colour, M.SmoothPlastic, { CanCollide = true })
	pen:box("CounterTop", V3(width + 0.3, 0.18, 2), V3(x, 3.09, z), top or P.Cream, M.SmoothPlastic)
	pen:box("Till", V3(1.1, 0.9, 0.9), V3(x + width / 2 - 1, 3.63, z), P.Ink, M.SmoothPlastic)
	pen:box("TillScreen", V3(0.9, 0.7, 0.08), CFrame.new(x + width / 2 - 1, 4.2, z + 0.2) * CFrame.Angles(rad(-20), 0, 0), "9ED8F5", M.Neon, { Transparency = 0.4 })
end

-- A low table laid out with flat goods (albums, cards, books).
local function displayTable(pen, rng, x: number, z: number, colours)
	pen:box("DisplayTable", V3(4.2, 0.22, 2.6), V3(x, 2.3, z), P.Cream, M.SmoothPlastic, { CanCollide = true })
	pen:box("DisplayLegs", V3(3.8, 2.2, 2.2), V3(x, 1.1, z), P.Wood, M.Wood, { Transparency = 0.15 })
	for row = 0, 1 do
		for column = 0, 3 do
			pen:box("Goods", V3(0.8, 0.14 + rng:NextNumber(0, 0.25), 0.9), V3(x - 1.5 + column, 2.5, z - 0.6 + row * 1.2), Kit.pick(rng, colours or STOCK), M.SmoothPlastic)
		end
	end
end

local function pendant(pen, x: number, z: number, height: number, colour)
	pen:rod("PendantCord", V3(x, height, z), V3(x, height - 2.2, z), 0.06, P.Ink, M.SmoothPlastic)
	pen:cyl("PendantShade", 0.7, 1.3, V3(x, height - 2.5, z), colour or P.Ink, M.Metal)
	pen:cyl("PendantBulb", 0.1, 0.9, V3(x, height - 2.86, z), P.ShopWarm, M.Neon)
end

-- A glass-door fridge wall along the back, lit, full of cans.
local function fridges(pen, rng, x0: number, x1: number, depth: number)
	local width, middle = x1 - x0, (x0 + x1) / 2
	pen:box("Fridge", V3(width, 7.4, 1.8), V3(middle, 3.7, -depth + 1.2), P.White, M.Metal, { CanCollide = true })
	local glow = pen:box("FridgeGlow", V3(width - 0.4, 6.4, 0.1), V3(middle, 3.8, -depth + 1.7), "DCEBFF", M.Neon, { Transparency = 0.5 })
	Kit.light(glow, "SurfaceLight", { Face = Enum.NormalId.Back, Range = 10, Brightness = 0.5, Angle = 120, Color = "DCEBFF", Shadows = false })
	for tier = 0, 3 do
		local count = math.floor(width / 0.9)
		for slot = 1, count do
			pen:cyl("Can", 0.9, 0.5, V3(x0 + width * (slot - 0.5) / count, 1.3 + tier * 1.6, -depth + 2), Kit.pick(rng, { "D7332A", "E2B93B", "4FA36B", "2F6FD0", "F4F1F8", "8A5A3C" }), M.SmoothPlastic)
		end
	end
	local doors = math.max(1, math.floor(width / 3))
	for door = 0, doors do
		pen:box("FridgeMullion", V3(0.18, 7, 0.2), V3(x0 + width * door / doors, 3.7, -depth + 2.25), P.SteelLight, M.Metal)
	end
end

--| Kinds

local KINDS = {}

-- Albums, cards, merch, books: stocked back wall, two display tables, a till.
function KINDS.shelves(pen, width, depth, height, rng, accent)
	shelfWall(pen, rng, -width / 2 + 0.6, width / 2 - 0.6, depth, height)
	local tables = if width > 26 then { -width * 0.28, 0, width * 0.28 } else { -width * 0.22, width * 0.22 }
	for _, x in tables do
		displayTable(pen, rng, x, -depth * 0.5)
	end
	counter(pen, width / 2 - 3.6, -depth + 3.4, 4.6, accent)
end

-- The trade-in counter / record shop: crates of sleeves, a wall of covers, a turntable on the counter.
function KINDS.record(pen, width, depth, height, rng, accent)
	local columns = math.floor((width - 2) / 2.2)
	for row = 0, 1 do
		for column = 1, columns do
			pen:box("Sleeve", V3(1.7, 1.7, 0.08), V3(-width / 2 + 1 + (width - 2) * (column - 0.5) / columns, height - 2.2 - row * 2.1, -depth + 0.4), Kit.pick(rng, STOCK), M.SmoothPlastic)
		end
	end
	for index = -1, 1 do
		local x = index * math.min(6, width * 0.26)
		pen:box("RecordCrate", V3(3.4, 2, 2), V3(x, 1.2, -depth * 0.52), P.Wood, M.WoodPlanks, { CanCollide = true })
		pen:box("CrateLegs", V3(3, 0.4, 1.6), V3(x, 0.2, -depth * 0.52), P.WoodDark, M.Wood)
		for slot = 0, 5 do
			pen:box("Record", V3(0.12, 1.5, 1.5), V3(x - 1.3 + slot * 0.52, 2.5, -depth * 0.52), Kit.pick(rng, STOCK), M.SmoothPlastic)
		end
	end
	counter(pen, 0, -depth + 2.4, math.min(width - 6, 12), P.WoodDark, accent)
	pen:cyl("Turntable", 0.12, 1.4, V3(-2, 3.26, -depth + 2.4), P.Ink, M.SmoothPlastic)
	pen:cyl("TurntableLabel", 0.13, 0.5, V3(-2, 3.27, -depth + 2.4), accent, M.SmoothPlastic)
	pendant(pen, -width * 0.25, -depth * 0.5, height, accent)
	pendant(pen, width * 0.25, -depth * 0.5, height, accent)
end

-- A coffee shop: bar at the back with a machine and pastry case, menu overhead, tables, pendants.
function KINDS.cafe(pen, width, depth, height, rng, accent)
	local bar = math.min(width - 4, 14)
	counter(pen, -width / 2 + 1.4 + bar / 2, -depth + 2.6, bar, P.WoodDark, P.Cream)
	pen:box("Espresso", V3(2.4, 1.6, 1.4), V3(-width / 2 + 3, 4, -depth + 2.5), P.SteelLight, M.Metal)
	pen:box("PastryCase", V3(3.4, 1.4, 1.5), V3(-width / 2 + 7, 3.9, -depth + 2.6), P.GlassShop, M.Glass, { Transparency = 0.6 })
	for slot = 0, 2 do
		pen:cyl("Pastry", 0.3, 0.7, V3(-width / 2 + 6 + slot, 3.5, -depth + 2.6), Kit.pick(rng, { "D9A45E", "8A5A3C", "F3B3CF" }), M.SmoothPlastic)
	end
	Signs.menuStrip(pen, bar, V3(-width / 2 + 1.4 + bar / 2, height - 2, -depth + 0.4), {
		{ "아메리카노", "4,000" }, { "카페라떼", "4,800" }, { "달고나 라떼", "5,500" }, { "유자차", "5,000" },
	}, P.WoodDark)
	for index, x in { width * 0.18, width * 0.36 } do
		Props.tables(pen:at(V3(x, 0, -depth * (0.42 + index * 0.12))), { Colour = P.Cream })
		pendant(pen, x, -depth * (0.42 + index * 0.12), height, accent)
	end
	pendant(pen, -width * 0.2, -depth * 0.5, height, accent)
	Props.planter(pen:at(V3(width / 2 - 2.4, 0, -depth + 1.4)), { Rng = rng, Width = 3 })
end

-- A fried chicken / snack kitchen: steel back counter, fryers, hood and duct, a drinks fridge.
function KINDS.kitchen(pen, width, depth, height, rng, accent)
	local run = math.max(6, width - 8)
	pen:box("KitchenCounter", V3(run, 3, 2), V3(width / 2 - 1 - run / 2, 1.5, -depth + 1.4), P.SteelLight, M.Metal, { CanCollide = true })
	pen:box("Backsplash", V3(run, 3.2, 0.1), V3(width / 2 - 1 - run / 2, 4.7, -depth + 0.4), P.White, M.Marble)
	for index = 0, 1 do
		local x = width / 2 - 3 - index * 2.6
		pen:box("Fryer", V3(2, 0.9, 1.6), V3(x, 3.45, -depth + 1.4), P.Steel, M.Metal)
		pen:box("FryerOil", V3(1.6, 0.06, 1.2), V3(x, 3.92, -depth + 1.4), "D9A45E", M.SmoothPlastic)
	end
	pen:box("Hood", V3(run * 0.7, 1.3, 2.6), V3(width / 2 - 1 - run * 0.35, height - 2.2, -depth + 1.6), P.SteelLight, M.Metal)
	pen:box("HoodDuct", V3(1.4, 1.6, 1.4), V3(width / 2 - 3, height - 0.8, -depth + 1.6), P.SteelLight, M.Metal)
	fridges(pen, rng, -width / 2 + 0.6, -width / 2 + 3.8, depth)
	if width > 20 then
		Props.stools(pen:at(V3(-width * 0.12, 0, -depth * 0.5)), { Rng = rng })
	end
	pen:box("WarmStrip", V3(run * 0.7, 0.1, 0.4), V3(width / 2 - 1 - run * 0.35, height - 2.9, -depth + 1.6), accent, M.Neon, { Transparency = 0.5 })
end

-- A pop-up store: white box, lit plinths, a wall of cards, one neon line.
function KINDS.gallery(pen, width, depth, height, rng, accent)
	for index = -1, 1 do
		local x = index * width * 0.27
		pen:box("Plinth", V3(1.9, 2.8, 1.9), V3(x, 1.4, -depth * 0.5), P.White, M.SmoothPlastic, { CanCollide = true })
		pen:box("PlinthItem", V3(0.9, 1.1, 0.9), CFrame.new(x, 3.45, -depth * 0.5) * CFrame.Angles(0, rad(30), 0), Kit.pick(rng, STOCK), M.Neon, { Transparency = 0.35 })
		pen:box("PlinthCase", V3(1.5, 1.7, 1.5), V3(x, 3.65, -depth * 0.5), P.GlassShop, M.Glass, { Transparency = 0.75 })
	end
	local columns = math.floor((width - 3) / 1.7)
	for row = 0, 1 do
		for column = 1, columns do
			pen:box("WallCard", V3(1.15, 1.7, 0.08), V3(-width / 2 + 1.5 + (width - 3) * (column - 0.5) / columns, 3.2 + row * 2.2, -depth + 0.4), Kit.pick(rng, STOCK), M.SmoothPlastic)
		end
	end
	pen:box("NeonLine", V3(width - 3, 0.14, 0.14), V3(0, 7.2, -depth + 0.45), accent, M.Neon, { Transparency = 0.2 })
	pen:box("NeonLine", V3(width - 3, 0.14, 0.14), V3(0, 2.1, -depth + 0.45), accent, M.Neon, { Transparency = 0.2 })
	counter(pen, width / 2 - 3.4, -depth + 3.6, 4.2, P.White, accent)
end

-- An arcade: a row of claw machines along the back. The front is left empty for the game's machines.
function KINDS.arcade(pen, width, depth, height, rng, accent)
	local count = math.min(6, math.floor((width - 2) / 4.4))
	for index = 1, count do
		local x = -width / 2 + width * (index - 0.5) / count
		local colour = Kit.pick(rng, { P.Pink, P.Lilac, P.Blue, P.Mint, P.Yellow })
		pen:box("ClawBase", V3(3.4, 2.8, 2.4), V3(x, 1.4, -depth + 1.7), colour, M.SmoothPlastic, { CanCollide = true })
		pen:box("ClawGlass", V3(3.2, 3.2, 2.2), V3(x, 4.4, -depth + 1.7), P.GlassShop, M.Glass, { Transparency = 0.7 })
		pen:box("ClawTop", V3(3.4, 0.9, 2.4), V3(x, 6.45, -depth + 1.7), colour, M.Neon, { Transparency = 0.45 })
		for _ = 1, 3 do
			pen:ball("Prize", rng:NextNumber(0.7, 1), V3(x + rng:NextNumber(-0.9, 0.9), 3.3, -depth + 1.7 + rng:NextNumber(-0.5, 0.5)), Kit.pick(rng, STOCK), M.SmoothPlastic)
		end
	end
	pen:box("WallStripe", V3(width - 1, 0.5, 0.1), V3(0, height - 1.6, -depth + 0.4), accent, M.Neon, { Transparency = 0.4 })
end

-- A convenience store: aisles of shelving, a fridge wall, the till by the door.
function KINDS.mart(pen, width, depth, height, rng, accent)
	fridges(pen, rng, -width / 2 + 5, width / 2 - 0.6, depth)
	for _, x in { 0, width * 0.24 } do
		pen:box("Gondola", V3(1.6, 5, depth - 6.5), V3(x, 2.5, -depth * 0.5 + 0.4), P.White, M.Metal, { CanCollide = true })
		for tier = 0, 2 do
			for slot = 0, 3 do
				for _, side in { -1, 1 } do
					pen:box("Stock", V3(0.5, rng:NextNumber(0.8, 1.2), 0.9), V3(x + side * 1.05, 1.2 + tier * 1.6, -depth * 0.5 + 0.4 - 1.8 + slot * 1.2), Kit.pick(rng, STOCK), M.SmoothPlastic)
				end
			end
		end
	end
	counter(pen, -width / 2 + 3.2, -depth * 0.5, 4.4, accent, P.White)
	pen:box("Warmer", V3(1.6, 1.6, 1.2), V3(-width / 2 + 2.4, 3.98, -depth * 0.5), P.SteelLight, M.Metal)
end

-- The stage shop: little stages with mic stands under a light rig, and a wall of mics.
function KINDS.stage(pen, width, depth, height, rng, accent)
	for index, x in { -width * 0.25, width * 0.1 } do
		local glow = Kit.pick(rng, { P.Pink, P.Blue, P.Yellow, P.Mint })
		pen:cyl("MiniStage", 0.7, 7, V3(x, 0.35, -depth * 0.55), P.Ink, M.SmoothPlastic, { CanCollide = true })
		pen:cyl("MiniStageRim", 0.2, 7.3, V3(x, 0.72, -depth * 0.55), glow, M.Neon, { Transparency = 0.4 })
		pen:cyl("MicStand", 4.2, 0.14, V3(x, 2.8, -depth * 0.55), P.SteelLight, M.Metal)
		pen:ball("Mic", 0.6, V3(x, 5, -depth * 0.55), glow, M.SmoothPlastic)
		pen:cyl("StandFoot", 0.1, 1.4, V3(x, 0.78, -depth * 0.55), P.SteelLight, M.Metal)
		pen:box("StagePlat", V3(2.4, 0.4, 2.4), V3(x + 2 * (index - 1.5), 0.92, -depth * 0.55 - 1.2), glow, M.SmoothPlastic)
	end
	pen:box("Truss", V3(width * 0.62, 0.5, 0.5), V3(-width * 0.08, height - 1.4, -depth * 0.55), P.Steel, M.Metal)
	for index = 0, 3 do
		pen:cyl("SpotCan", 0.9, 0.7, CFrame.new(-width * 0.34 + index * width * 0.17, height - 2, -depth * 0.55) * CFrame.Angles(rad(25), 0, 0), P.Ink, M.Metal)
	end
	local pegs = math.floor(width * 0.3 / 1.1)
	pen:box("Pegboard", V3(width * 0.3, 5, 0.2), V3(width * 0.32, 4.2, -depth + 0.4), P.Cream, M.SmoothPlastic)
	for row = 0, 1 do
		for slot = 1, pegs do
			pen:cyl("WallMic", 1.4, 0.4, V3(width * 0.17 + width * 0.3 * (slot - 0.5) / pegs, 3.4 + row * 2, -depth + 0.75), Kit.pick(rng, STOCK), M.SmoothPlastic)
		end
	end
	counter(pen, width / 2 - 3.6, -depth * 0.45, 4.6, P.Ink, accent)
end

-- An office or hotel lobby: reception desk, sofas, lift doors, tall plants.
function KINDS.lobby(pen, width, depth, height, rng, accent)
	pen:box("Reception", V3(9, 3.4, 1.8), V3(0, 1.7, -depth + 2.6), P.Ink, M.SmoothPlastic, { CanCollide = true })
	pen:box("ReceptionGlow", V3(8.6, 0.25, 0.1), V3(0, 2.4, -depth + 3.55), accent, M.Neon, { Transparency = 0.3 })
	pen:box("ReceptionTop", V3(9.4, 0.2, 2.2), V3(0, 3.5, -depth + 2.6), P.White, M.Marble)
	for _, side in { -1, 1 } do
		local x = side * math.min(width * 0.36, 14)
		pen:box("LiftDoor", V3(3.6, 7.4, 0.15), V3(x, 3.7, -depth + 0.4), P.SteelLight, M.Metal)
		pen:box("LiftGap", V3(0.08, 7.2, 0.17), V3(x, 3.7, -depth + 0.4), P.Ink)
		pen:box("LiftLamp", V3(0.9, 0.3, 0.1), V3(x, 7.9, -depth + 0.4), accent, M.Neon, { Transparency = 0.2 })
		pen:box("Sofa", V3(5, 1.3, 2.2), V3(side * math.min(width * 0.22, 9), 0.65, -depth * 0.42), Kit.pick(rng, { P.Lilac, P.Blue, P.Pink }), M.Fabric, { CanCollide = true })
		pen:box("SofaBack", V3(5, 1.5, 0.6), V3(side * math.min(width * 0.22, 9), 1.9, -depth * 0.42 - 0.8), P.Ink, M.Fabric)
		pen:cyl("TallPot", 1.6, 1.4, V3(side * (width / 2 - 1.6), 0.8, -depth + 1.6), P.Cream, M.SmoothPlastic)
		Props.foliage(pen:at(V3(side * (width / 2 - 1.6), 0, -depth + 1.6)), rng, 1.7, 3.2, P.Leaf, 3)
	end
	Signs.poster(pen, 4, 5.4, V3(0, 6.8, -depth + 0.35), "WELCOME", P.Lilac, P.Blue)
end

-- The entertainment agency (the idol schedules building): a lobby with a lit reception desk and
-- the logo behind it, a wall of debut posters, a schedule board with coloured job cards, a trainee
-- practice corner (mirror and barre) and a velvet-rope waiting line.
function KINDS.agency(pen, width, depth, height, rng, accent)
	-- reception and the logo wall behind it
	pen:box("Reception", V3(10, 3.4, 1.8), V3(-2, 1.7, -depth * 0.5), P.Ink, M.SmoothPlastic, { CanCollide = true })
	pen:box("ReceptionGlow", V3(9.6, 0.25, 0.1), V3(-2, 2.4, -depth * 0.5 + 0.95), accent, M.Neon, { Transparency = 0.25 })
	pen:box("ReceptionTop", V3(10.4, 0.2, 2.2), V3(-2, 3.5, -depth * 0.5), P.White, M.Marble)
	pen:box("LogoWall", V3(14, height - 1, 0.3), V3(-2, (height - 1) / 2, -depth + 0.35), P.Ink, M.SmoothPlastic)
	local logo = pen:box("Logo", V3(10, 2.6, 0.08), V3(-2, height - 3.2, -depth + 0.54), P.Ink, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(logo, Enum.NormalId.Back, { Brightness = 1.4 })
	Kit.label(gui, "STARLIGHT ENT.", { Font = Kit.font("Heavy", Config.Fonts), Color = P.Yellow, Size = UDim2.fromScale(0.94, 0.8), Position = UDim2.fromScale(0.5, 0.5) })
	-- debut posters down the left wall's back
	local posters = { { "DEBUT", P.Pink, P.Lilac }, { "COMEBACK", P.Blue, P.Lilac }, { "FANSIGN", P.Yellow, P.Pink }, { "WORLD TOUR", P.Mint, P.Blue } }
	for i, p in posters do
		Signs.poster(pen, 3.2, 4.4, V3(-width / 2 + 2.4 + (i - 1) * 3.8, 5.6, -depth + 0.35), p[1], p[2], p[3])
	end
	-- the schedule board: a cork board of coloured job cards (right of the logo)
	local bx = width * 0.3
	pen:box("Board", V3(8, 5, 0.25), V3(bx, 5, -depth + 0.4), P.WoodDark, M.Wood)
	pen:box("BoardCork", V3(7.4, 4.4, 0.1), V3(bx, 5, -depth + 0.56), "C8A27A", M.Fabric)
	for row = 0, 2 do
		for col = 0, 3 do
			pen:box("JobCard", V3(1.4, 1, 0.06), V3(bx - 2.6 + col * 1.75 + rng:NextNumber(-0.15, 0.15), 6.4 - row * 1.35, -depth + 0.64), Kit.pick(rng, { P.Pink, P.Blue, P.Yellow, P.Mint, P.Lilac, P.Cream }), M.SmoothPlastic, { CastShadow = false })
		end
	end
	-- the practice corner: a mirror wall with a barre
	local mx = width / 2 - 1
	pen:box("Mirror", V3(0.15, 6, depth * 0.5), V3(mx, 4, -depth * 0.55), P.GlassShop, M.Glass, { Transparency = 0.2, Reflectance = 0.4 })
	pen:box("Barre", V3(0.2, 0.2, depth * 0.48), V3(mx - 0.6, 3.4, -depth * 0.55), P.Wood, M.Wood)
	-- sofas for the trainees, and a velvet rope by the door
	pen:box("Sofa", V3(5, 1.3, 2.2), V3(-width * 0.3, 0.65, -depth * 0.3), P.Lilac, M.Fabric, { CanCollide = true })
	pen:box("SofaBack", V3(5, 1.5, 0.6), V3(-width * 0.3, 1.9, -depth * 0.3 - 0.8), P.Ink, M.Fabric)
	for i = 0, 3 do
		local x = width * 0.05 + i * 2.6
		pen:cyl("Stanchion", 2.6, 0.22, V3(x, 1.3, -4.2), P.Yellow, M.Metal)
		if i < 3 then
			pen:box("Rope", V3(2.4, 0.16, 0.16), V3(x + 1.3, 2.1, -4.2), P.Red, M.Fabric)
		end
	end
	pen:cyl("TallPot", 1.6, 1.4, V3(-width / 2 + 1.6, 0.8, -4.6), P.Cream, M.SmoothPlastic)
	Props.foliage(pen:at(V3(-width / 2 + 1.6, 0, -4.6)), rng, 1.7, 3.2, P.Leaf, 3)
end

--| Entry

function Interiors.build(kind: string, pen, width: number, depth: number, height: number, rng: Random, accent)
	local draw = KINDS[kind]
	assert(draw, "SeoulStreet: no interior called " .. tostring(kind))
	draw(pen, width, depth, height, rng, Kit.color(accent or P.Pink))
end

return Interiors
