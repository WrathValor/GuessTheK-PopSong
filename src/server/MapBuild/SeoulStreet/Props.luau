--| SeoulStreet · Props
-- Street furniture and small set dressing. Every function takes a pen whose origin is the prop's
-- footprint centre on the ground (+Z is the prop's front) and draws the prop there.
-- Props.place(pen, kind, options) looks a prop up by name, so Config can list them.

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)
local Signs = require(script.Parent.Signs)

local Props = {}

local P = Config.Palette
local M = Enum.Material
local V3 = Vector3.new
local rad = math.rad

--| Planting

-- Stands one of the tree templates at the pen, turned and sized a little differently each time.
-- Returns false when the templates haven't been imported (see SeoulStreet.ImportAssets), so callers
-- can fall back to the sphere tree.
local function meshTree(pen, rng: Random, kind: string, scale: number?): boolean
	local assets = Config.Assets
	local store = game:GetService("ServerStorage"):FindFirstChild(assets.Folder)
	local templates = store and store:FindFirstChild("Trees")
	local names = assets.Kinds[kind]
	local template = templates and names and templates:FindFirstChild(Kit.pick(rng, names))
	if not template then
		return false
	end
	local tree = template:Clone()
	tree.Name = "Tree"
	tree:ScaleTo(tree:GetScale() * (scale or 1) * rng:NextNumber(0.9, 1.1))
	tree:PivotTo(pen.Origin * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	tree.Parent = pen.Parent
	return true
end

-- A clump of overlapping leaf balls. `spread` is the rough radius, `colours` a palette list.
function Props.foliage(pen, rng: Random, spread: number, height: number, colours: { string }, count: number?)
	for _ = 1, count or 5 do
		local size = spread * rng:NextNumber(0.5, 0.85)
		local offset = V3(rng:NextNumber(-0.6, 0.6) * spread, height + rng:NextNumber(-0.3, 0.35) * spread, rng:NextNumber(-0.6, 0.6) * spread)
		pen:ball("Leaves", size, offset, Kit.pick(rng, colours), M.Grass, { CastShadow = true, CanCollide = false, CanQuery = false })
	end
end

-- A street tree in a cast-iron grate. options.Tree: "blossom" | "green" | nil (the yellow street tree).
function Props.tree(pen, options)
	local rng = options.Rng
	local colours = if options.Tree == "blossom" then P.Blossom elseif options.Tree == "green" then P.Leaf else P.Ginkgo
	local height = options.Height or rng:NextNumber(13, 16)
	pen:box("TreeGrate", V3(4, 0.12, 4), V3(0, 0.06, 0), P.Steel, M.DiamondPlate)
	pen:cyl("TreeSoil", 0.14, 2.4, V3(0, 0.08, 0), "3A2F2A", M.Ground)
	local kind = if options.Tree == "blossom" then "blossom" elseif options.Tree == "green" then "green" else "yellow"
	if not meshTree(pen, rng, kind) then
		pen:cyl("Trunk", height * 0.62, 0.9, V3(0, height * 0.31, 0), P.Trunk, M.Wood, { CastShadow = true })
		pen:rod("Branch", V3(0, height * 0.5, 0), V3(1.8, height * 0.72, 0.6), 0.45, P.Trunk, M.Wood, true)
		pen:rod("Branch", V3(0, height * 0.55, 0), V3(-1.6, height * 0.76, -0.8), 0.4, P.Trunk, M.Wood, true)
		Props.foliage(pen, rng, 5.6, height * 0.8, colours, 11)
	end
	if options.Uplight then
		local lamp = pen:box("TreeUplight", V3(0.7, 0.3, 0.7), V3(1.3, 0.2, 1.3), P.Steel, M.Metal)
		Kit.light(lamp, "SpotLight", { Face = Enum.NormalId.Top, Angle = 70, Range = 22, Brightness = 1.6, Color = options.Uplight, Shadows = false })
	end
	-- a low guard rail round the grate
	for _, side in { -1, 1 } do
		pen:box("TreeGuard", V3(3.8, 0.16, 0.16), V3(0, 1.3, side * 1.9), P.Steel, M.Metal)
		pen:box("TreeGuardPost", V3(0.18, 1.3, 0.18), V3(-1.8, 0.65, side * 1.9), P.Steel, M.Metal)
		pen:box("TreeGuardPost", V3(0.18, 1.3, 0.18), V3(1.8, 0.65, side * 1.9), P.Steel, M.Metal)
	end
end

-- A concrete planter box with shrubs and a few flowers.
function Props.planter(pen, options)
	local rng = options.Rng
	local width = options.Width or 3.4
	pen:box("Planter", V3(width, 1.5, 1.7), V3(0, 0.75, 0), options.Colour or P.Concrete, M.Concrete)
	pen:box("PlanterSoil", V3(width - 0.4, 0.1, 1.3), V3(0, 1.52, 0), "3A2F2A", M.Ground)
	local clumps = math.max(2, math.floor(width / 1.3))
	for index = 1, clumps do
		local x = -width / 2 + width * (index - 0.5) / clumps
		pen:ball("Shrub", rng:NextNumber(1.3, 1.8), V3(x, 2.1 + rng:NextNumber(-0.1, 0.25), rng:NextNumber(-0.2, 0.2)), Kit.pick(rng, P.Leaf), M.Grass)
		if rng:NextNumber() < 0.6 then
			pen:ball("Flower", 0.45, V3(x + rng:NextNumber(-0.4, 0.4), 2.75, 0.5), Kit.pick(rng, P.Blossom), M.SmoothPlastic)
		end
	end
end

-- A big square plaza planter with a seat edge and a small tree.
function Props.planterBig(pen, options)
	local rng = options.Rng
	pen:box("PlanterWall", V3(8, 1.6, 8), V3(0, 0.8, 0), P.Concrete, M.Concrete)
	pen:box("PlanterSeat", V3(8.6, 0.3, 8.6), V3(0, 1.75, 0), P.Wood, M.WoodPlanks)
	pen:box("PlanterSoil", V3(6.6, 0.1, 6.6), V3(0, 1.92, 0), "3A2F2A", M.Ground)
	if not meshTree(pen:at(V3(0, 1.9, 0)), rng, "blossom", 0.8) then
		pen:cyl("Trunk", 6, 0.7, V3(0, 4.9, 0), P.Trunk, M.Wood)
		Props.foliage(pen, rng, 4.6, 9, P.Blossom, 9)
	end
	local lamp = pen:box("TreeUplight", V3(0.7, 0.3, 0.7), V3(1.6, 2.05, 1.6), P.Steel, M.Metal)
	Kit.light(lamp, "SpotLight", { Face = Enum.NormalId.Top, Angle = 70, Range = 18, Brightness = 1.4, Color = "FFD9E8", Shadows = false })
	for _, corner in { V3(-2.2, 0, -2.2), V3(2.2, 0, 2.2), V3(-2.2, 0, 2.2), V3(2.2, 0, -2.2) } do
		pen:ball("Shrub", rng:NextNumber(1.6, 2.2), corner + V3(0, 2.5, 0), Kit.pick(rng, P.Leaf), M.Grass)
	end
end

-- Potted plants in a loose cluster (a florist's pavement display).
function Props.plants(pen, options)
	local rng = options.Rng
	for index = 1, 4 do
		local x = -1.5 + index
		local z = rng:NextNumber(-0.4, 0.4)
		local tall = rng:NextNumber(0.7, 1.3)
		pen:cyl("Pot", tall, 0.9, V3(x, tall / 2, z), Kit.pick(rng, { "C97B4A", "E8E2D4", "5E7A8C" }), M.SmoothPlastic)
		pen:ball("PotPlant", rng:NextNumber(1, 1.5), V3(x, tall + 0.5, z), Kit.pick(rng, P.Leaf), M.Grass)
		if rng:NextNumber() < 0.7 then
			pen:ball("Flower", 0.5, V3(x + 0.2, tall + 1.1, z + 0.2), Kit.pick(rng, P.Blossom), M.SmoothPlastic)
		end
	end
end

--| Lighting furniture

-- A street lamp: stepped pole, an arm reaching over the road (+Z) and a real lamp head.
-- options.Double adds a second arm behind; options.Light overrides Config.Streetscape.LampLight.
function Props.lamp(pen, options)
	local height = options.Height or 17
	local light = options.Light or Config.Streetscape.LampLight
	pen:cyl("LampBase", 1.6, 1.3, V3(0, 0.8, 0), P.Steel, M.Metal)
	pen:cyl("LampBaseRing", 0.25, 1.6, V3(0, 0.12, 0), P.Steel, M.Metal)
	pen:cyl("LampPole", height - 1.6, 0.55, V3(0, 1.6 + (height - 1.6) / 2, 0), P.Steel, M.Metal, { CastShadow = true })
	for _, side in if options.Double then { 1, -1 } else { 1 } do
		pen:rod("LampArm", V3(0, height - 0.6, 0), V3(0, height + 0.5, side * 2.2), 0.3, P.Steel, M.Metal, true)
		pen:rod("LampArm", V3(0, height + 0.5, side * 2.2), V3(0, height + 0.5, side * 3.6), 0.3, P.Steel, M.Metal, true)
		pen:box("LampHead", V3(1.5, 0.5, 2.6), V3(0, height + 0.45, side * 4.4), P.Steel, M.Metal)
		local lens = pen:box("LampLens", V3(1.1, 0.12, 2), V3(0, height + 0.16, side * 4.4), P.LampWarm, M.Neon, { Transparency = 0.15 })
		Kit.light(lens, "SpotLight", { Face = Enum.NormalId.Bottom, Angle = light.Angle, Range = light.Range, Brightness = light.Brightness, Color = P.LampWarm, Shadows = light.Shadows })
	end
	-- a banner bracket halfway up
	if options.Banner then
		pen:box("BannerArm", V3(0.14, 0.14, 2.2), V3(0, height * 0.72, -1.2), P.Steel, M.Metal)
		pen:box("BannerArm", V3(0.14, 0.14, 2.2), V3(0, height * 0.72 - 5, -1.2), P.Steel, M.Metal)
		pen:box("Banner", V3(0.08, 4.8, 1.9), V3(0, height * 0.72 - 2.5, -1.3), options.Banner, M.Fabric)
	end
end

-- A wall lamp on a short bracket. Origin = the spot on the wall, +Z out of it.
function Props.wallLamp(pen, options)
	pen:box("WallLampPlate", V3(0.5, 0.7, 0.15), V3(0, 0, 0.08), P.Steel, M.Metal)
	pen:rod("WallLampArm", V3(0, 0, 0.1), V3(0, 0.5, 1.1), 0.12, P.Steel, M.Metal, true)
	pen:cyl("WallLampShade", 0.35, 1, V3(0, 0.45, 1.2), P.Steel, M.Metal)
	local bulb = pen:cyl("WallLampBulb", 0.12, 0.6, V3(0, 0.24, 1.2), P.LampWarm, M.Neon)
	Kit.light(bulb, "PointLight", { Range = options.Range or 13, Brightness = options.Brightness or 0.6, Color = P.LampWarm, Shadows = false })
end

-- A string of festoon bulbs on a visible wire, sagging between two local points.
function Props.festoon(pen, from: Vector3, to: Vector3, bulbs: number, sag: number?)
	local previous = from
	local steps = bulbs + 1
	for index = 1, steps do
		local t = index / steps
		local point = from:Lerp(to, t) - V3(0, (sag or 1.2) * math.sin(t * math.pi), 0)
		pen:rod("FestoonWire", previous, point, 0.07, P.Ink, M.SmoothPlastic)
		if index < steps then
			pen:ball("FestoonBulb", 0.34, point - V3(0, 0.22, 0), P.LampWarm, M.Neon)
		end
		previous = point
	end
end

--| Seating

function Props.bench(pen, options)
	local width = options.Width or 6
	for index = 0, 2 do
		pen:box("BenchSlat", V3(width, 0.18, 0.5), V3(0, 1.6, -0.55 + index * 0.55), P.Wood, M.WoodPlanks)
	end
	for index = 0, 1 do
		pen:box("BenchBack", V3(width, 0.5, 0.16), CFrame.new(0, 2.3 + index * 0.65, -0.95) * CFrame.Angles(rad(-8), 0, 0), P.Wood, M.WoodPlanks)
	end
	for _, side in { -1, 1 } do
		local x = side * (width / 2 - 0.5)
		pen:box("BenchLeg", V3(0.22, 1.55, 1.5), V3(x, 0.78, -0.1), P.Steel, M.Metal)
		pen:box("BenchArm", V3(0.22, 0.18, 1.5), V3(x, 2.25, -0.1), P.Steel, M.Metal)
		pen:box("BenchSpine", V3(0.22, 1.6, 0.2), V3(x, 2.4, -0.95), P.Steel, M.Metal)
	end
end

-- A round cafe table with two chairs.
function Props.tables(pen, options)
	local colour = options.Colour or P.Cream
	pen:cyl("TableFoot", 0.12, 1.4, V3(0, 0.06, 0), P.Steel, M.Metal)
	pen:cyl("TableStem", 2.3, 0.22, V3(0, 1.2, 0), P.Steel, M.Metal)
	pen:cyl("TableTop", 0.16, 2.4, V3(0, 2.4, 0), colour, M.SmoothPlastic)
	pen:cyl("Cup", 0.4, 0.35, V3(0.4, 2.7, 0.2), P.White, M.SmoothPlastic)
	for _, side in { -1, 1 } do
		local x = side * 1.9
		pen:box("ChairSeat", V3(1.2, 0.14, 1.2), V3(x, 1.5, 0), P.Wood, M.WoodPlanks)
		pen:box("ChairBack", V3(0.14, 1.4, 1.2), V3(x + side * 0.55, 2.3, 0), P.Wood, M.WoodPlanks)
		pen:box("ChairLegs", V3(1, 1.45, 1), V3(x, 0.73, 0), P.Steel, M.Metal, { Transparency = 0.55 })
	end
end

-- The red plastic table and coloured stools outside every snack bar.
function Props.stools(pen, options)
	local rng = options.Rng
	pen:box("PlasticTable", V3(2.6, 0.16, 2.6), V3(0, 2.2, 0), "D7332A", M.SmoothPlastic)
	pen:box("PlasticTableLegs", V3(2.2, 2.1, 2.2), V3(0, 1.05, 0), "B9281F", M.SmoothPlastic, { Transparency = 0.5 })
	pen:cyl("Bottle", 0.9, 0.3, V3(0.4, 2.75, -0.3), "4FA36B", M.Glass)
	for _, spot in { V3(-2.1, 0, 0), V3(2.1, 0, 0.3), V3(0.2, 0, 2.1) } do
		pen:cyl("Stool", 1.3, 1.1, spot + V3(0, 0.65, 0), Kit.pick(rng, { "2F6FD0", "D7332A", "2F6FD0" }), M.SmoothPlastic)
	end
end

--| Small street furniture

function Props.bollard(pen, _options)
	pen:cyl("Bollard", 2.8, 0.7, V3(0, 1.4, 0), P.Steel, M.Metal, { CanCollide = true })
	pen:cyl("BollardBand", 0.3, 0.76, V3(0, 2.3, 0), P.Tactile, M.SmoothPlastic)
	pen:cyl("BollardCap", 0.15, 0.8, V3(0, 2.87, 0), P.SteelLight, M.Metal)
end

function Props.hydrant(pen, _options)
	pen:cyl("Hydrant", 1.9, 0.8, V3(0, 0.95, 0), "C4261B", M.Metal)
	pen:ball("HydrantCap", 0.85, V3(0, 1.95, 0), "C4261B", M.Metal)
	pen:rod("HydrantArm", V3(-0.75, 1.3, 0), V3(0.75, 1.3, 0), 0.42, "C4261B", M.Metal, true)
end

function Props.postbox(pen, _options)
	pen:box("Postbox", V3(1.8, 3.4, 1.5), V3(0, 2.3, 0), "C4261B", M.Metal, { CanCollide = true })
	pen:box("PostboxLeg", V3(0.5, 0.7, 0.5), V3(0, 0.35, 0), P.Steel, M.Metal)
	pen:box("PostboxSlot", V3(1.3, 0.18, 0.06), V3(0, 3.2, 0.77), P.Ink)
	pen:box("PostboxCap", V3(2, 0.2, 1.7), V3(0, 4.1, 0), "A81E15", M.Metal)
end

-- General waste + recycling.
function Props.bins(pen, _options)
	for index, colour in { "5B8F6E", "4A6FA8" } do
		local x = (index - 1.5) * 1.7
		pen:box("Bin", V3(1.5, 2.6, 1.4), V3(x, 1.3, 0), colour, M.Metal, { CanCollide = true })
		pen:box("BinLid", V3(1.6, 0.2, 1.5), V3(x, 2.7, 0), P.Steel, M.Metal)
		pen:box("BinSlot", V3(0.9, 0.3, 0.06), V3(x, 2.1, 0.72), P.Ink)
	end
end

-- Stacked delivery crates.
function Props.crates(pen, options)
	local rng = options.Rng
	local spots = { V3(-0.8, 0, 0), V3(0.8, 0, 0.1), V3(-0.7, 1.1, 0.05), V3(0.9, 1.1, 0), V3(0, 2.2, 0) }
	for index = 1, rng:NextInteger(3, 5) do
		pen:box("Crate", V3(1.5, 1.05, 1.1), spots[index] + V3(0, 0.55, 0), Kit.pick(rng, { "E2B93B", "2F6FD0", "D7332A", "4FA36B" }), M.SmoothPlastic, { CanCollide = true })
	end
end

-- Queue posts with a rope, outside a pop-up.
function Props.stanchions(pen, _options)
	local previous
	for index = 0, 2 do
		local x = -2.4 + index * 2.4
		pen:cyl("StanchionFoot", 0.12, 1, V3(x, 0.06, 0), P.SteelLight, M.Metal)
		pen:cyl("Stanchion", 3, 0.22, V3(x, 1.5, 0), P.SteelLight, M.Metal)
		pen:ball("StanchionTop", 0.4, V3(x, 3.1, 0), P.SteelLight, M.Metal)
		if previous then
			local middle = V3((previous + x) / 2, 2.35, 0)
			pen:rod("Rope", V3(previous, 2.8, 0), middle, 0.16, "B8322C", M.Fabric, true)
			pen:rod("Rope", middle, V3(x, 2.8, 0), 0.16, "B8322C", M.Fabric, true)
		end
		previous = x
	end
end

-- A merch rack: lightsticks, albums and totes on a wheeled stand.
function Props.rack(pen, options)
	local rng = options.Rng
	pen:box("RackBase", V3(3.2, 0.25, 1.4), V3(0, 0.5, 0), P.Ink, M.Metal)
	for _, side in { -1, 1 } do
		pen:box("RackPost", V3(0.16, 4.6, 0.16), V3(side * 1.5, 2.8, 0), P.SteelLight, M.Metal)
	end
	for tier = 0, 2 do
		local y = 1.5 + tier * 1.45
		pen:box("RackShelf", V3(3, 0.12, 1.1), V3(0, y, 0), P.Cream, M.SmoothPlastic)
		for slot = 0, 3 do
			pen:box("RackItem", V3(0.55, 0.85, 0.14), CFrame.new(-1.05 + slot * 0.7, y + 0.5, 0.2) * CFrame.Angles(rad(-12), 0, 0), Kit.pick(rng, { P.Pink, P.Lilac, P.Blue, P.Mint, P.Yellow }), M.SmoothPlastic)
		end
	end
	pen:box("RackTopper", V3(3.2, 0.5, 0.2), V3(0, 5.2, 0), options.Accent or P.Pink, M.SmoothPlastic)
end

-- A drinks vending machine with a softly lit front.
function Props.vending(pen, options)
	local rng = options.Rng
	local colour = Kit.pick(rng, { "D7332A", "2F6FD0", "F4F1F8" })
	pen:box("Vending", V3(3.2, 6.2, 2.4), V3(0, 3.1, 0), colour, M.Metal, { CanCollide = true, CastShadow = true })
	local window = pen:box("VendingWindow", V3(2.5, 3.2, 0.1), V3(-0.15, 4.1, 1.22), "EAF4FF", M.Neon, { Transparency = 0.45 })
	Kit.light(window, "SurfaceLight", { Face = Enum.NormalId.Back, Range = 8, Brightness = 0.5, Angle = 110, Color = "DCEBFF", Shadows = false })
	for row = 0, 2 do
		for column = 0, 4 do
			pen:cyl("Can", 0.55, 0.32, V3(-1.15 + column * 0.5, 3 + row * 1, 1.3), Kit.pick(rng, { "D7332A", "E2B93B", "4FA36B", "2F6FD0", "F4F1F8" }), M.SmoothPlastic)
		end
	end
	pen:box("VendingSlot", V3(2.2, 0.7, 0.1), V3(-0.15, 1.3, 1.22), P.Ink)
	pen:box("VendingPanel", V3(0.35, 1.6, 0.1), V3(1.35, 3.6, 1.22), P.Ink)
end

-- A delivery scooter with a box on the back.
function Props.scooter(pen, options)
	local colour = options.Colour or "D7332A"
	for _, z in { -1.5, 1.5 } do
		pen:cyl("ScooterWheel", 0.4, 1.3, CFrame.new(0, 0.65, z) * CFrame.Angles(0, 0, rad(90)), P.Ink, M.SmoothPlastic)
	end
	pen:box("ScooterDeck", V3(0.9, 0.3, 2.4), V3(0, 0.9, 0), colour, M.SmoothPlastic)
	pen:box("ScooterSeat", V3(0.95, 0.35, 1.5), V3(0, 2, -0.7), P.Ink, M.SmoothPlastic)
	pen:box("ScooterBody", V3(0.9, 1, 1.4), V3(0, 1.4, -0.9), colour, M.SmoothPlastic)
	pen:box("ScooterShield", V3(0.95, 1.9, 0.3), CFrame.new(0, 1.8, 1.25) * CFrame.Angles(rad(-15), 0, 0), colour, M.SmoothPlastic)
	pen:rod("ScooterBars", V3(-0.8, 2.9, 1.1), V3(0.8, 2.9, 1.1), 0.14, P.Steel, M.Metal, true)
	pen:box("DeliveryBox", V3(1.5, 1.4, 1.4), V3(0, 2.9, -1.9), "E2B93B", M.SmoothPlastic)
end

-- A wooden utility pole with crossarms and a transformer. Wires are strung by Props.wires.
function Props.utilityPole(pen, options)
	local height = options.Height or 26
	pen:cyl("UtilityPole", height, 0.85, V3(0, height / 2, 0), "6B6570", M.Concrete, { CastShadow = true, CanCollide = true })
	for index, y in { height - 1.5, height - 4 } do
		pen:box("Crossarm", V3(5 - index, 0.3, 0.3), V3(0, y, 0), P.Steel, M.Metal)
		for _, x in { -1.8, 0, 1.8 } do
			pen:cyl("Insulator", 0.5, 0.3, V3(x * (1 - index * 0.12), y + 0.4, 0), P.White, M.SmoothPlastic)
		end
	end
	pen:cyl("Transformer", 2.6, 1.6, V3(0.9, height - 7.5, 0.6), "8F8AA6", M.Metal)
	pen:box("PoleBox", V3(1, 1.6, 0.6), V3(0, 5.5, 0.55), "8F8AA6", M.Metal)
	pen:box("PoleBand", V3(0.95, 1.2, 0.95), V3(0, 3, 0), P.Tactile, M.SmoothPlastic, { Transparency = 0.1 })
end

-- Three sagging cables between two local points (pole tops).
function Props.wires(pen, from: Vector3, to: Vector3)
	for _, offset in { V3(0, 0, -1.6), V3(0, -0.2, 0), V3(0, 0, 1.6), V3(0, -2.6, 0.4) } do
		local previous = from + offset
		for step = 1, 4 do
			local t = step / 4
			local point = (from + offset):Lerp(to + offset, t) - V3(0, 1.4 * math.sin(t * math.pi), 0)
			pen:rod("Cable", previous, point, 0.09, P.Ink, M.SmoothPlastic)
			previous = point
		end
	end
end

-- An outdoor AC condenser on a wall bracket. Origin on the wall, +Z out.
function Props.condenser(pen, _options)
	pen:box("Condenser", V3(2.8, 2, 1.2), V3(0, 0, 0.8), "D8D5E0", M.Metal)
	pen:cyl("CondenserFan", 0.08, 1.5, CFrame.new(-0.4, 0, 1.42) * CFrame.Angles(rad(90), 0, 0), "55516A", M.Metal)
	pen:box("CondenserBracket", V3(3, 0.14, 1.4), V3(0, -1.07, 0.75), P.Steel, M.Metal)
end

--| Set pieces

-- A pojangmacha: the tarp-roofed street food cart. options: Canopy (hex), Ko (menu strip text).
function Props.pojangmacha(pen, options)
	local rng = options.Rng
	local canopy = options.Canopy or "E0672E"
	for _, x in { -4.6, 4.6 } do
		for _, z in { -2.6, 2.6 } do
			pen:box("StallPost", V3(0.22, 8, 0.22), V3(x, 4, z), P.SteelLight, M.Metal)
		end
	end
	pen:box("StallTarp", V3(10.6, 0.18, 3.6), CFrame.new(0, 8.6, 1.5) * CFrame.Angles(rad(16), 0, 0), canopy, M.Fabric, { CastShadow = true })
	pen:box("StallTarp", V3(10.6, 0.18, 3.6), CFrame.new(0, 8.6, -1.5) * CFrame.Angles(rad(-16), 0, 0), canopy, M.Fabric, { CastShadow = true })
	pen:box("StallValance", V3(10.6, 1.1, 0.1), V3(0, 7.6, 3.15), canopy, M.Fabric)
	pen:box("StallBackSheet", V3(10.2, 6.4, 0.1), V3(0, 4.3, -2.7), canopy, M.Fabric, { Transparency = 0.25 })
	-- the cart
	pen:box("StallCart", V3(8.6, 2.6, 2.6), V3(0, 1.8, 0.6), "8F8AA6", M.Metal, { CanCollide = true })
	pen:box("StallCounter", V3(9, 0.2, 3), V3(0, 3.2, 0.6), P.SteelLight, M.Metal)
	for _, x in { -3.6, 3.6 } do
		pen:cyl("StallWheel", 0.3, 1.2, CFrame.new(x, 0.6, 2) * CFrame.Angles(rad(90), 0, 0), P.Ink, M.SmoothPlastic)
	end
	for index = 0, 2 do
		local x = -2.8 + index * 2.8
		pen:cyl("Pot", 0.9, 1.9, V3(x, 3.75, 0.5), P.Steel, M.Metal)
		pen:cyl("PotFood", 0.1, 1.7, V3(x, 4.2, 0.5), Kit.pick(rng, { "C4361F", "D98B3A", "E8D8B0" }), M.SmoothPlastic)
	end
	-- menu strip and bulbs under the valance
	local strip = pen:box("StallMenu", V3(8.4, 0.9, 0.1), V3(0, 6.5, 3), P.Cream, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(strip, Enum.NormalId.Back, { Brightness = 0.9 })
	Kit.label(gui, options.Ko or "분식", { Font = Kit.font("Heavy", Config.Fonts), Color = "C4261B", Size = UDim2.fromScale(0.9, 0.72) })
	Props.festoon(pen, V3(-4.6, 7.4, 2.9), V3(4.6, 7.4, 2.9), 5, 0.5)
	local glow = pen:box("StallLight", V3(1, 0.2, 1), V3(0, 7.9, 0.6), P.LampWarm, M.Neon)
	Kit.light(glow, "PointLight", { Range = 16, Brightness = 0.9, Color = P.LampWarm, Shadows = false })
	-- stools for customers
	for _, x in { -3, 0, 3 } do
		pen:cyl("Stool", 1.3, 1.1, V3(x, 0.65, 3.4), Kit.pick(rng, { "2F6FD0", "D7332A" }), M.SmoothPlastic)
	end
end

-- A bus shelter: glass back, lit advert panel, bench and a route pole.
function Props.busShelter(pen, options)
	for _, x in { -6, 0, 6 } do
		pen:box("ShelterPost", V3(0.3, 8.6, 0.3), V3(x, 4.3, -1.6), P.Steel, M.Metal)
	end
	pen:box("ShelterRoof", V3(13.4, 0.25, 4.6), CFrame.new(0, 8.7, 0.3) * CFrame.Angles(rad(-4), 0, 0), P.Steel, M.Metal, { CastShadow = true })
	pen:box("ShelterGlass", V3(11.6, 5.6, 0.12), V3(0, 4.4, -1.6), P.GlassShop, M.Glass, { Transparency = 0.65, CastShadow = false })
	pen:box("ShelterBench", V3(8, 0.25, 1.2), V3(-1.4, 1.7, -0.8), P.Wood, M.WoodPlanks)
	pen:box("ShelterBenchLeg", V3(0.2, 1.6, 1), V3(-4.8, 0.8, -0.8), P.Steel, M.Metal)
	pen:box("ShelterBenchLeg", V3(0.2, 1.6, 1), V3(2, 0.8, -0.8), P.Steel, M.Metal)
	Signs.billboard(pen:at(CFrame.new(6.4, 4.6, 0) * CFrame.Angles(0, rad(-90), 0)), 3.2, 5.4, V3(0, 0, 0), {
		Ko = "새 앨범", En = "OUT NOW", From = P.Lilac, To = P.Pink, Fg = P.Ink,
	})
	local strip = pen:box("ShelterLight", V3(9, 0.12, 0.5), V3(0, 8.45, -0.4), P.White, M.Neon, { Transparency = 0.3 })
	Kit.light(strip, "SurfaceLight", { Face = Enum.NormalId.Bottom, Range = 12, Brightness = 0.7, Angle = 120, Color = "EAF0FF", Shadows = false })
	-- route pole
	pen:cyl("RoutePole", 9, 0.3, V3(-7.6, 4.5, 1.6), P.Steel, M.Metal)
	local plate = pen:box("RoutePlate", V3(1.8, 1.8, 0.12), V3(-7.6, 8.2, 1.6), "2B5FA8", M.SmoothPlastic)
	local gui = Kit.surface(plate, Enum.NormalId.Back, { LightInfluence = 0.5 })
	Kit.label(gui, "버스\nBUS", { Font = Kit.font("Heavy", Config.Fonts), Color = P.White, Size = UDim2.fromScale(0.8, 0.8) })
end

--| Subway

local LINE = "4FB3E8" -- the line colour used on the station signs

-- A Seoul Metro exit: a glass-sided enclosure on a granite plinth with a steel roof, the stairs
-- dropping away into a warm glow at the back. Players walk out of the open front (+Z).
-- options.Number = the exit number.
function Props.subwayExit(pen, options)
	local width, length, high = 8, 13, 8.5
	local flat = { CanCollide = false, CanQuery = false }
	-- floor and the stairwell
	pen:box("ExitFloor", V3(width, 0.1, length), V3(0, 0.05, 0), "2A2738", M.Slate)
	for step = 0, 7 do
		local z = length / 2 - 3 - step * 1.15
		pen:box("StepNosing", V3(width - 1.6, 0.08, 0.18), V3(0, 0.13, z), P.Tactile, M.Metal, flat)
	end
	local glow = pen:box("StairGlow", V3(width - 1.6, 2, 0.1), V3(0, 1, -length / 2 + 0.7), P.ShopWarm, M.Neon, { Transparency = 0.45 })
	Kit.light(glow, "SurfaceLight", { Face = Enum.NormalId.Back, Angle = 120, Range = 10, Brightness = 0.6, Color = P.ShopWarm, Shadows = false })
	for _, side in { -1, 1 } do
		local x = side * (width / 2 - 1.1)
		pen:rod("Handrail", V3(x, 3.4, length / 2 - 2), V3(x, 1.2, -length / 2 + 1), 0.18, P.SteelLight, M.Metal, true)
		pen:rod("HandrailPost", V3(x, 0.1, length / 2 - 2), V3(x, 3.4, length / 2 - 2), 0.14, P.SteelLight, M.Metal, true)
	end
	-- plinth, glass sides, steel frame, roof
	for _, side in { -1, 1 } do
		local x = side * (width / 2 - 0.3)
		pen:box("ExitPlinth", V3(0.6, 1.4, length), V3(x, 0.7, 0), P.Curb, M.Granite, { CanCollide = true })
		pen:box("ExitGlass", V3(0.12, high - 1.6, length - 0.6), V3(x, 1.4 + (high - 1.6) / 2, 0), P.GlassShop, M.Glass, { Transparency = 0.6, CastShadow = false, CanCollide = true })
		for _, z in { -length / 2 + 0.2, 0, length / 2 - 0.2 } do
			pen:box("ExitPost", V3(0.3, high, 0.3), V3(x, high / 2, z), P.Ink, M.Metal)
		end
	end
	pen:box("ExitBack", V3(width, high, 0.4), V3(0, high / 2, -length / 2), "3A3F66", M.Concrete, { CanCollide = true })
	local roof = CFrame.new(0, high + 0.3, 0) * CFrame.Angles(math.rad(3), 0, 0)
	pen:box("ExitRoof", V3(width + 0.8, 0.4, length + 1.2), roof, "2A2E4A", M.Metal, { CastShadow = true })
	pen:box("ExitRoofTrim", V3(width + 0.9, 0.3, length + 1.3), roof * CFrame.new(0, -0.3, 0), LINE, M.SmoothPlastic)
	local soffit = pen:box("ExitLight", V3(width - 1.6, 0.08, length - 2), V3(0, high - 0.1, 0), "EAF0FF", M.Neon, { Transparency = 0.3 })
	Kit.light(soffit, "SurfaceLight", { Face = Enum.NormalId.Bottom, Angle = 140, Range = 12, Brightness = 0.9, Color = "EAF0FF", Shadows = false })
	-- the exit sign over the opening
	local sign = pen:box("ExitSign", V3(5.6, 1.6, 0.3), V3(0, high - 1, length / 2 + 0.1), LINE, M.SmoothPlastic, { CastShadow = false })
	local gui = Kit.surface(sign, Enum.NormalId.Back, { Brightness = 1.15 })
	local number = Instance.new("Frame")
	number.AnchorPoint = Vector2.new(0, 0.5)
	number.Position = UDim2.fromScale(0.04, 0.5)
	number.Size = UDim2.fromScale(0.22, 0.78)
	number.BackgroundColor3 = Kit.color("FFE07A")
	number.BorderSizePixel = 0
	number.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = number
	Kit.label(number, options.Number or "1", { Font = Kit.font("Heavy", Config.Fonts), Color = P.Ink, Size = UDim2.fromScale(0.8, 0.8) })
	Kit.label(gui, "출구 · EXIT", { Font = Kit.font("Heavy", Config.Fonts), Color = P.White, Size = UDim2.fromScale(0.64, 0.6), Anchor = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.96, 0.5) })
end

-- The station name board: a tall lit totem with the line roundel and the station's name.
function Props.stationBoard(pen, _options)
	pen:box("TotemFoot", V3(2.4, 0.4, 1.4), V3(0, 0.2, 0), P.Curb, M.Granite)
	pen:box("Totem", V3(2, 9, 0.9), V3(0, 4.9, 0), "2A2E4A", M.Metal, { CanCollide = true, CastShadow = true })
	for _, face in { 1, -1 } do
		local panel = pen:box("TotemPanel", V3(1.7, 8.4, 0.08), V3(0, 4.9, face * 0.49), P.White, M.SmoothPlastic, { CastShadow = false })
		local gui = Kit.surface(panel, if face == 1 then Enum.NormalId.Back else Enum.NormalId.Front, { Brightness = 1.1 })
		local roundel = Instance.new("Frame")
		roundel.AnchorPoint = Vector2.new(0.5, 0)
		roundel.Position = UDim2.fromScale(0.5, 0.04)
		roundel.Size = UDim2.fromScale(0.78, 0.18)
		roundel.BackgroundColor3 = Kit.color(LINE)
		roundel.BorderSizePixel = 0
		roundel.Parent = gui
		local ratio = Instance.new("UIAspectRatioConstraint")
		ratio.Parent = roundel
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = roundel
		Kit.label(roundel, "K", { Font = Kit.font("Heavy", Config.Fonts), Color = P.White, Size = UDim2.fromScale(0.7, 0.7) })
		Kit.label(gui, Kit.stack("케이팝역"), { Font = Kit.font("Heavy", Config.Fonts), Color = P.Ink, Size = UDim2.fromScale(0.7, 0.56), Anchor = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.25), LineHeight = 0.95 })
		Kit.label(gui, "K-POP\nSTN", { Font = Kit.font("Heavy", Config.Fonts), Color = LINE, Size = UDim2.fromScale(0.8, 0.12), Anchor = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.97) })
	end
	local glow = pen:box("TotemCap", V3(2.2, 0.4, 1.1), V3(0, 9.6, 0), LINE, M.Neon, { Transparency = 0.2 })
	Kit.light(glow, "PointLight", { Range = 10, Brightness = 0.6, Color = LINE, Shadows = false })
end

-- The sign over the Fan Club vending machines: two posts and a boxed sign.
function Props.fanClubSign(pen, _options)
	for _, side in { -1, 1 } do
		pen:box("SignPost", V3(0.35, 9.6, 0.35), V3(side * 4.2, 4.8, 0), P.Ink, M.Metal)
	end
	local face = Signs.box(pen, "FanClubSign", 8.8, 2, 0.5, V3(0, 8.6, -0.25), { Ko = "팬클럽", En = "FAN CLUB", Bg = P.Ink, Fg = P.Yellow, Font = "Heavy" })
	Kit.light(face, "SurfaceLight", { Face = Enum.NormalId.Back, Angle = 120, Range = 10, Brightness = 0.5, Color = P.Yellow, Shadows = false })
end

--| Lookup

local BY_NAME = {
	tree = Props.tree, planter = Props.planter, planterBig = Props.planterBig, plants = Props.plants,
	lamp = Props.lamp, bench = Props.bench, tables = Props.tables, stools = Props.stools,
	bollard = Props.bollard, hydrant = Props.hydrant, postbox = Props.postbox, bins = Props.bins,
	crates = Props.crates, stanchions = Props.stanchions, rack = Props.rack, vending = Props.vending,
	scooter = Props.scooter, utilityPole = Props.utilityPole, pojangmacha = Props.pojangmacha,
	busShelter = Props.busShelter, subwayExit = Props.subwayExit, stationBoard = Props.stationBoard, fanClubSign = Props.fanClubSign,
}

-- Draws the prop called `kind` at the pen. options.Rng is filled in if missing.
function Props.place(pen, kind: string, options)
	local draw = BY_NAME[kind]
	assert(draw, "SeoulStreet: no prop called " .. tostring(kind))
	options = options or {}
	options.Rng = options.Rng or Random.new(Kit.seed(kind .. tostring(pen.Origin.Position)))
	draw(pen, options)
end

return Props
