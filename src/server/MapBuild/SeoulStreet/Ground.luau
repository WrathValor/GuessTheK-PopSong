--| SeoulStreet · Ground
-- The surfaces: asphalt road, raised paved blocks with granite kerbs, tactile paving, zebra crossings,
-- the two plazas and all the small ground details (manholes, drains, patches) that stop a street
-- looking like one flat slab.   Ground.build() -> Model

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)
local Props = require(script.Parent.Props)

local Ground = {}

local P = Config.Palette
local S = Config.Street
local M = Enum.Material
local V3 = Vector3.new

local MARK = 0.02 -- how far painted markings sit above the surface

-- A raised paved block between x0..x1 and z0..z1.
local function block(pen, name: string, x0: number, x1: number, z0: number, z1: number, colour, material)
	return pen:box(name, V3(x1 - x0, S.SidewalkHeight, z1 - z0), V3((x0 + x1) / 2, S.SidewalkHeight / 2, (z0 + z1) / 2), colour, material or M.Pavement)
end

-- A granite kerb from one point to another, a touch higher than the pavement so it catches the light.
local function kerb(pen, x0: number, z0: number, x1: number, z1: number)
	local length = math.max(math.abs(x1 - x0), math.abs(z1 - z0))
	local size = if math.abs(x1 - x0) > math.abs(z1 - z0) then V3(length, S.SidewalkHeight + 0.08, 0.6) else V3(0.6, S.SidewalkHeight + 0.08, length)
	pen:box("Kerb", size, V3((x0 + x1) / 2, size.Y / 2, (z0 + z1) / 2), P.Curb, M.Granite)
end

local function road(pen)
	local half, roadHalf = S.Length / 2, S.RoadHalfWidth
	pen:box("Base", V3(500, 1, 290), V3(15, -0.5, 0), P.Asphalt, M.Asphalt, { CastShadow = false })

	-- edge lines, zebra crossings and stop lines
	for _, side in { -1, 1 } do
		pen:box("EdgeLine", V3(S.Length, MARK * 2, 0.3), V3(0, MARK, side * (roadHalf - 0.9)), P.Marking, M.SmoothPlastic, { Transparency = 0.35 })
	end
	for _, x in S.Crosswalks do
		local stripes = math.floor((roadHalf * 2 - 2) / 2.4)
		for index = 1, stripes do
			local z = -roadHalf + 1.5 + (roadHalf * 2 - 3) * (index - 0.5) / stripes
			pen:box("Zebra", V3(S.CrosswalkWidth, MARK * 2, 1.2), V3(x, MARK, z), P.Marking, M.SmoothPlastic, { Transparency = 0.1 })
		end
		for _, side in { -1, 1 } do
			pen:box("StopLine", V3(0.6, MARK * 2, roadHalf * 2 - 2), V3(x + side * (S.CrosswalkWidth / 2 + 2.4), MARK, 0), P.Marking, M.SmoothPlastic, { Transparency = 0.3 })
		end
	end

	-- wear and ironwork
	local rng = Random.new(77)
	for _ = 1, 7 do
		local x = rng:NextNumber(-half + 14, half - 14)
		pen:box("Patch", V3(rng:NextNumber(6, 13), MARK, rng:NextNumber(3, 6)), V3(x, MARK / 2, rng:NextNumber(-5, 5)), P.AsphaltPatch, M.Asphalt)
	end
	for _, spot in { V3(-52, 0, 3), V3(22, 0, -4), V3(68, 0, 2), V3(-18, 0, -3) } do
		pen:cyl("Manhole", 0.06, 3, spot + V3(0, 0.03, 0), "3B394A", M.DiamondPlate)
	end
	for x = -80, 80, 40 do
		for _, side in { -1, 1 } do
			pen:box("Drain", V3(2.2, 0.06, 0.8), V3(x + 9, 0.03, side * (roadHalf - 0.45)), "23212C", M.DiamondPlate)
		end
	end
end

local function pavements(pen)
	local half, roadHalf = S.Length / 2, S.RoadHalfWidth
	local back = roadHalf + S.BlockDepth
	local top = S.SidewalkHeight
	local tactileZ = (roadHalf + S.FacadeZ) / 2
	local width = S.FacadeZ - roadHalf - 0.6

	for _, side in { -1, 1 } do
		block(pen, "Pavement", -half, half, math.min(side * roadHalf, side * back), math.max(side * roadHalf, side * back), P.Paver)
		kerb(pen, -half, side * (roadHalf + 0.3), half, side * (roadHalf + 0.3))
		pen:box("Tactile", V3(S.Length, 0.06, 0.7), V3(0, top + 0.03, side * tactileZ), P.Tactile, M.SmoothPlastic)
		for x = -half + 10, half - 10, 20 do
			pen:box("PaverBand", V3(1.1, 0.04, width), V3(x, top + 0.02, side * (roadHalf + 0.6 + width / 2)), P.PaverBand, M.Pavement)
		end
	end

	-- bollards guard each crossing, and close the road off at both ends (it's a walking street)
	for _, x in S.Crosswalks do
		for _, dx in { -1, 1 } do
			for _, side in { -1, 1 } do
				Props.bollard(pen:at(V3(x + dx * (S.CrosswalkWidth / 2 + 1.2), top, side * (roadHalf + 1.1))))
			end
		end
	end
	for _, x in { -half - 1.2, half + 1.2 } do
		for z = -8, 8, 4 do
			Props.bollard(pen:at(V3(x, top, z)))
		end
	end
end

local function plaza(pen)
	local plaza = Config.Plaza
	local top = S.SidewalkHeight
	local cx, cz = plaza.Centre[1], plaza.Centre[2]
	block(pen, "Plaza", plaza.X0, plaza.X1 + 36, -plaza.HalfDepth - 30, plaza.HalfDepth + 30, P.PlazaPaver, M.Pavement)
	kerb(pen, plaza.X0 + 0.3, -S.RoadHalfWidth, plaza.X0 + 0.3, S.RoadHalfWidth)
	-- square bands stepping out from the tree
	for _, half in { 27, 35 } do
		for _, side in { -1, 1 } do
			pen:box("PlazaBand", V3(half * 2, 0.04, 1.2), V3(cx, top + 0.02, cz + side * half), P.PlazaBand, M.Pavement)
			pen:box("PlazaBand", V3(1.2, 0.04, half * 2), V3(cx + side * half, top + 0.02, cz), P.PlazaBand, M.Pavement)
		end
	end
	pen:cyl("PlazaInlay", 0.06, plaza.PlinthDiameter + 10, V3(cx, top + 0.03, cz), P.PlazaInlay, M.Marble)
	-- a stepped granite plinth for the tree
	pen:cyl("PlinthStep", 0.5, plaza.PlinthDiameter, V3(cx, top + 0.25, cz), P.Curb, M.Granite, { CanCollide = true })
	pen:cyl("Plinth", 0.5, plaza.PlinthDiameter - 4, V3(cx, top + 0.75, cz), P.Concrete, M.Granite, { CanCollide = true })
end

local function welcome(pen)
	local welcome = Config.Welcome
	local top = S.SidewalkHeight
	block(pen, "WelcomePlaza", welcome.X0 - 4, welcome.X1, -welcome.HalfDepth - 28, welcome.HalfDepth + 28, P.PlazaPaver, M.Pavement)
	kerb(pen, welcome.X1 - 0.3, -S.RoadHalfWidth, welcome.X1 - 0.3, S.RoadHalfWidth)
	for x = welcome.X0 + 12, welcome.X1 - 6, 12 do
		pen:box("PlazaBand", V3(1.1, 0.04, welcome.HalfDepth * 2), V3(x, top + 0.02, 0), P.PlazaBand, M.Pavement)
	end
	local centre = V3((welcome.X0 + welcome.X1) / 2, top, 0)
	pen:cyl("WelcomeRing", 0.06, 26, centre + V3(0, 0.03, 0), P.PlazaInlay, M.Marble)
	pen:cyl("WelcomeDisc", 0.06, 21, centre + V3(0, 0.04, 0), P.PlazaPaver, M.Pavement)
end

local function swapDeck(pen)
	local park = Config.SwapPark
	pen:box("SwapDeck", V3(park.X1 - park.X0 - 1, 0.25, park.Z1 - park.Z0 - 1), V3((park.X0 + park.X1) / 2, S.SidewalkHeight + 0.125, (park.Z0 + park.Z1) / 2), park.Deck, M.WoodPlanks)
end

function Ground.build(): Model
	local model = Instance.new("Model")
	model.Name = "Ground"
	local pen = Kit.pen(model, Config.Origin)
	road(pen)
	pavements(pen)
	plaza(pen)
	welcome(pen)
	swapDeck(pen)
	-- invisible walls round the playable area
	local b = Config.Bounds
	local wall = { Transparency = 1, CanCollide = true, CanQuery = false, CastShadow = false }
	local midX, lengthX = (b.X0 + b.X1) / 2, b.X1 - b.X0
	for _, side in { -1, 1 } do
		pen:box("Bound", V3(lengthX, b.Height, 2), V3(midX, b.Height / 2, side * b.HalfDepth), "000000", M.SmoothPlastic, wall)
	end
	pen:box("Bound", V3(2, b.Height, b.HalfDepth * 2), V3(b.X0, b.Height / 2, 0), "000000", M.SmoothPlastic, wall)
	pen:box("Bound", V3(2, b.Height, b.HalfDepth * 2), V3(b.X1, b.Height / 2, 0), "000000", M.SmoothPlastic, wall)
	return model
end

return Ground
