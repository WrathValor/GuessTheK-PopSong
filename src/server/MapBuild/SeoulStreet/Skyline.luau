--| SeoulStreet · Skyline
-- The city beyond the street, kept very cheap: every building is one part with a lit-window texture,
-- some with a crown, a red aircraft beacon or a rooftop light bar. Three layers give depth:
--   Near   rows of mid-rises standing right behind the shops (these also wall the play area in)
--   Far    a ring of towers that the night haze fades toward purple
--   Tower  a broadcast tower on a hill, as the one landmark on the horizon
-- Skyline.build() -> { Model }

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)

local Skyline = {}

local P = Config.Palette
local Sky = Config.Skyline
local M = Enum.Material
local V3 = Vector3.new

local FACES = { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }
local GLOWS = { P.Pink, P.Blue, P.Lilac, P.Yellow, P.Mint }

local function tower(pen, rng: Random, size: Vector3, x: number, z: number, solid: boolean)
	local body = pen:box("Tower", size, V3(x, size.Y / 2, z), Kit.pick(rng, Sky.Colours), M.SmoothPlastic, {
		CanCollide = solid, CanQuery = solid, CastShadow = false,
	})
	local texture = Kit.pick(rng, Sky.WindowTextures)
	local fade = rng:NextNumber(0, 0.4)
	for _, face in FACES do
		local windows = Instance.new("Texture")
		windows.Texture = texture
		windows.Face = face
		windows.StudsPerTileU = 14
		windows.StudsPerTileV = 14
		windows.OffsetStudsU = rng:NextInteger(0, 13)
		windows.Transparency = fade
		windows.Parent = body
	end
	if solid then
		pen:box("TowerBase", V3(size.X + 0.3, Sky.BaseHeight, size.Z + 0.3), V3(x, Sky.BaseHeight / 2, z), Sky.Base, M.Concrete, { CanCollide = false, CanQuery = false, CastShadow = false })
	end
	local roll = rng:NextNumber()
	if roll < 0.4 then
		local crown = rng:NextNumber(4, 12)
		pen:box("Crown", V3(size.X * 0.6, crown, size.Z * 0.6), V3(x, size.Y + crown / 2, z), body.Color, M.SmoothPlastic, { CanCollide = false, CanQuery = false, CastShadow = false })
		if roll < 0.2 then
			pen:ball("Beacon", 1.6, V3(x, size.Y + crown + 1, z), "FF3B30", M.Neon)
		end
	elseif roll < 0.6 then
		pen:box("RoofGlow", V3(size.X * 0.8, 0.8, size.Z * 0.8), V3(x, size.Y + 0.4, z), Kit.pick(rng, GLOWS), M.Neon, { Transparency = 0.55, CanCollide = false, CanQuery = false, CastShadow = false })
	end
end

local function near(): Model
	local model = Instance.new("Model")
	model.Name = "SkylineNear"
	local pen = Kit.pen(model, Config.Origin)
	local rng = Random.new(404)
	for _, row in Sky.Rows do
		local x0, z0, x1, z1, depth, low, high = table.unpack(row)
		local alongX = math.abs(x1 - x0) > math.abs(z1 - z0)
		local length = if alongX then math.abs(x1 - x0) else math.abs(z1 - z0)
		local travelled = 0
		while travelled < length - 4 do
			local width = math.min(rng:NextNumber(16, 30), length - travelled)
			local middle = travelled + width / 2
			local tall = rng:NextNumber(low, high)
			if alongX then
				tower(pen, rng, V3(width, tall, depth), math.min(x0, x1) + middle, z0, true)
			else
				tower(pen, rng, V3(depth, tall, width), x0, math.min(z0, z1) + middle, true)
			end
			travelled += width + rng:NextNumber(0, 1.2)
		end
	end
	for _, block in Sky.Blocks do
		tower(pen, rng, V3(block[3], block[5], block[4]), block[1], block[2], true)
	end
	return model
end

local function far(): Model
	local model = Instance.new("Model")
	model.Name = "SkylineFar"
	local pen = Kit.pen(model, Config.Origin)
	local rng = Random.new(808)
	local ring = Sky.Far
	for index = 1, ring.Count do
		local angle = (index + rng:NextNumber(-0.4, 0.4)) / ring.Count * math.pi * 2
		local radius = rng:NextNumber(ring.RadiusMin, ring.RadiusMax)
		local tall = rng:NextNumber(ring.HeightMin, ring.HeightMax) * (0.7 + 0.5 * (radius - ring.RadiusMin) / (ring.RadiusMax - ring.RadiusMin))
		tower(pen, rng, V3(rng:NextNumber(38, 80), tall, rng:NextNumber(38, 80)), ring.Centre[1] + math.cos(angle) * radius, ring.Centre[2] + math.sin(angle) * radius, false)
	end

	-- the broadcast tower on its hill
	local x, z = Sky.Tower.X, Sky.Tower.Z
	local ghost = { CanCollide = false, CanQuery = false, CastShadow = false }
	pen:ball("Hill", 330, V3(x, -100, z), "202638", M.Grass, ghost)
	pen:cyl("TowerShaft", 100, 7, V3(x, 110, z), "D8D5E0", M.Concrete, ghost)
	pen:cyl("TowerPod", 9, 20, V3(x, 164, z), "C9C4D6", M.Metal, ghost)
	pen:cyl("TowerPodGlow", 1.4, 20.6, V3(x, 164, z), P.Blue, M.Neon, table.clone(ghost))
	pen:cyl("TowerNeck", 40, 4, V3(x, 188, z), "D8D5E0", M.Concrete, ghost)
	pen:cyl("TowerMast", 46, 1.4, V3(x, 231, z), "C4261B", M.Metal, ghost)
	pen:ball("Beacon", 3, V3(x, 255, z), "FF3B30", M.Neon)
	return model
end

function Skyline.build(): { Model }
	return { near(), far() }
end

return Skyline
