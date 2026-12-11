--| Fan room world builder
-- Builds the fan room's 3D pieces in Studio (design board "116 · Fan room v2"):
--   Build.Kit(serverStorage)     ServerStorage.RoomKit.Room_Cosy / _Big / _Huge (BuildConstants
--                                SIZES, board 117): the room shell with real materials: plank
--                                floor, plaster walls, skirting + coving, the door on the front
--                                wall, warm ceiling spots (shadows on
--                                two). Walls you can hang things on: BackWall, WallL, WallR.
--                                Build mode's variants, hidden but one (RoomController/Style
--                                shows the style's): Windows.<Wide|Tall|Picture|None> (the right
--                                wall in parts round its holes, frames, panes, curtains, a sky
--                                with the four views), Extras.Beams / NeonEdge / StageEdge /
--                                Pipes / Trusses / Grid (the industrial / office ceilings).
--                                Walls, floor and ceiling carry Inside (the face into the room).
--                                Spawn by the door.
--   Build.Furniture(assets)      ReplicatedStorage.Assets.FanRoom.Furniture.<Id>, from
--                                ServerStorage.FurnitureRaw (the Blender sets, assets
--                                74333786545076 + pack 2 129499759844798): each piece's
--                                MeshParts named by slot, given its material + colour
--                                (FurnitureConstants), a Hit box for tapping, lamps' lights,
--                                pivot at the footprint's middle.
-- Run once in Edit:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("RoomController", true).World
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Kit(game.ServerStorage); B.Furniture(game.ReplicatedStorage.Assets); c:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)

local C = Color3.fromHex

local Build = {}

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, colour: string, material: Enum.Material?, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = C(colour)
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props or {} do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- a variant that starts hidden (shown by RoomController/Style when the room's style picks it):
-- each part remembers how it looks shown (T0, C0, Q0)
local function variant(model: Instance, shown: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d:SetAttribute("T0", d.Transparency)
			d:SetAttribute("C0", d.CanCollide)
			d:SetAttribute("Q0", d.CanQuery)
			if not shown then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
			end
		elseif d:IsA("SurfaceGui") or d:IsA("Light") then
			d:SetAttribute("E0", d.Enabled)
			if not shown then
				d.Enabled = false
			end
		end
	end
end

local function frame(parent: Instance, name: string, colour: string, z: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = C(colour)
	f.BorderSizePixel = 0
	f.ZIndex = z or 1
	f.Parent = parent
	return f
end

local function box(parent: Instance, x: number, y: number, w: number, h: number, colour: string, props: { [string]: any }?): Frame
	local f = Instance.new("Frame")
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = C(colour)
	f.BorderSizePixel = 0
	for k, v in props or {} do
		(f :: any)[k] = v
	end
	f.Parent = parent
	return f
end

local function gradient(f: GuiObject, stops: { { number | string } })
	local keys = {}
	for _, s in stops do
		table.insert(keys, ColorSequenceKeypoint.new(s[1] :: number, C(s[2] :: string)))
	end
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(keys)
	g.Parent = f
end

-- the four views outside a window (BuildConstants View), as frames in the sky's SurfaceGui
local function views(gui: SurfaceGui)
	local rng = Random.new(7)
	local function skyline(parent: Instance, base: number, lit: { string }, body: string, litChance: number)
		local x = 0
		while x < 1 do
			local bw, bh = rng:NextNumber(0.05, 0.12), rng:NextNumber(0.18, 0.5)
			local b = box(parent, x, base - bh, bw, bh, body)
			for _ = 1, math.floor(bw * bh * 260) do
				box(b, rng:NextNumber(0.08, 0.8), rng:NextNumber(0.05, 0.9), 0.12, 0.04, if rng:NextNumber() < litChance then lit[rng:NextInteger(1, #lit)] else body)
			end
			x += bw + rng:NextNumber(0, 0.01)
		end
	end
	-- city night (the starter)
	local city = frame(gui, "City", "FFFFFF")
	gradient(city, { { 0, "1E1650" }, { 0.65, "5A3A8E" }, { 1, "E07AB8" } })
	skyline(city, 1, { "FFD98A", "9ED8F5" }, "130F2E", 0.7)
	-- sunset
	local sunset = frame(gui, "Sunset", "FFFFFF")
	gradient(sunset, { { 0, "6B4BB8" }, { 0.45, "FF8E8E" }, { 0.8, "FFC46B" }, { 1, "FFE0A0" } })
	local sun = box(sunset, 0.58, 0.55, 0.16, 0.26, "FFF1B8", { AnchorPoint = Vector2.new(0.5, 0.5) })
	Instance.new("UICorner", sun).CornerRadius = UDim.new(1, 0)
	skyline(sunset, 1, { "FFE07A" }, "4A2A5C", 0.25)
	-- Han river: night sky, a bridge of lights, the water
	local river = frame(gui, "River", "FFFFFF")
	gradient(river, { { 0, "0E1638" }, { 0.55, "2A3A7A" }, { 0.56, "1C2A5C" }, { 1, "0B1430" } })
	skyline(river, 0.55, { "FFD98A", "FF9EC4" }, "0C1230", 0.5)
	box(river, 0, 0.6, 1, 0.025, "3A3550")
	for i = 0, 18 do
		local x = i / 18
		box(river, x, 0.6 - 0.01, 0.008, 0.02, if i % 2 == 0 then "FF9EC4" else "9ED8F5")
		box(river, x, 0.66 + (i % 3) * 0.06, 0.006, 0.05, if i % 2 == 0 then "FF9EC4" else "9ED8F5", { BackgroundTransparency = 0.5 })
	end
	-- snowy street
	local snow = frame(gui, "Snow", "FFFFFF")
	gradient(snow, { { 0, "8FA6D8" }, { 0.7, "DCE6F5" }, { 1, "FFFFFF" } })
	local x = 0.02
	while x < 1 do
		local w, h = rng:NextNumber(0.12, 0.2), rng:NextNumber(0.2, 0.32)
		local house = box(snow, x, 0.86 - h, w, h, if rng:NextNumber() < 0.5 then "C98A6B" else "9E7BB8")
		box(house, 0, 0, 1, 0.12, "FFFFFF")
		box(house, 0.2, 0.35, 0.22, 0.25, "FFD98A")
		box(house, 0.58, 0.35, 0.22, 0.25, "FFD98A")
		x += w + rng:NextNumber(0.02, 0.06)
	end
	box(snow, 0, 0.86, 1, 0.14, "FFFFFF")
	for _ = 1, 36 do
		local f = box(snow, rng:NextNumber(), rng:NextNumber() * 0.86, 0.008, 0.012, "FFFFFF")
		Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
	end
	for _, f in { sunset, river, snow } do
		f.Visible = false
	end
end

-- one window style on the right wall: the wall in parts round its holes (all named WallR), and
-- for each hole a frame, a pane, curtains; one sky behind them all with the four views
local function windowModel(room: Instance, id: string, W: number, D: number, H: number, wallColour: string, T: number): Model
	local m = Instance.new("Model")
	m.Name = id
	local holes = BuildConstants.WINDOWS[id].Holes
	local wx = W / 2
	local rx = W / 2 + T / 2
	local function wall(size: Vector3, cf: CFrame)
		local p = part(m, "WallR", size, cf, wallColour, Enum.Material.Plaster)
		p:SetAttribute("Inside", "Left")
	end
	if #holes == 0 then
		wall(Vector3.new(T, H, D), CFrame.new(rx, H / 2, 0))
		m.Parent = room
		return m
	end
	-- along z: solid strips between holes (full height), and above / below each hole
	local zs = { -D / 2 }
	for _, h in holes do
		table.insert(zs, h[1])
		table.insert(zs, h[2])
	end
	table.insert(zs, D / 2)
	for i = 1, #zs, 2 do
		local z0, z1 = zs[i], zs[i + 1]
		if z1 - z0 > 0.01 then
			wall(Vector3.new(T, H, z1 - z0), CFrame.new(rx, H / 2, (z0 + z1) / 2))
		end
	end
	local zMin, zMax, yMin, yMax = math.huge, -math.huge, math.huge, -math.huge
	for _, h in holes do
		local z0, z1, y0, y1 = h[1], h[2], h[3], h[4]
		local zw, zc = z1 - z0, (z0 + z1) / 2
		wall(Vector3.new(T, y0, zw), CFrame.new(rx, y0 / 2, zc))
		wall(Vector3.new(T, H - y1, zw), CFrame.new(rx, (y1 + H) / 2, zc))
		zMin, zMax, yMin, yMax = math.min(zMin, z0), math.max(zMax, z1), math.min(yMin, y0), math.max(yMax, y1)
		local wh, wy = y1 - y0, (y0 + y1) / 2
		local fc = "FFFFFF"
		local glass = part(m, "Glass", Vector3.new(0.1, wh, zw), CFrame.new(wx - 0.1, wy, zc), "DDEEFF", Enum.Material.SmoothPlastic, { Transparency = 0.88, Reflectance = 0.1, CanCollide = false })
		part(m, "FrameTop", Vector3.new(0.5, 0.4, zw + 0.8), CFrame.new(wx - 0.2, y1 + 0.2, zc), fc, Enum.Material.Wood)
		part(m, "Sill", Vector3.new(1.0, 0.3, zw + 1.2), CFrame.new(wx - 0.45, y0 - 0.15, zc), fc, Enum.Material.Wood)
		part(m, "FrameL", Vector3.new(0.5, wh, 0.4), CFrame.new(wx - 0.2, wy, z0 - 0.2), fc, Enum.Material.Wood)
		part(m, "FrameR", Vector3.new(0.5, wh, 0.4), CFrame.new(wx - 0.2, wy, z1 + 0.2), fc, Enum.Material.Wood)
		if zw > 4 then
			part(m, "Mullion", Vector3.new(0.3, wh, 0.2), CFrame.new(wx - 0.15, wy, zc), fc, Enum.Material.Wood)
		end
		part(m, "Transom", Vector3.new(0.3, 0.2, zw), CFrame.new(wx - 0.15, y1 - wh * 0.28, zc), fc, Enum.Material.Wood)
		local glow = Instance.new("SurfaceLight")
		glow.Name = "Glow"
		glow.Face = Enum.NormalId.Left
		glow.Color = C("B8A6FF")
		glow.Brightness = 0.8
		glow.Range = 14
		glow.Angle = 90
		glow.Parent = glass
	end
	-- the sky behind every hole, the curtain rod and curtains either side of them all
	local sky = part(m, "Sky", Vector3.new(0.2, yMax - yMin, zMax - zMin), CFrame.new(wx + T + 0.2, (yMin + yMax) / 2, (zMin + zMax) / 2), "1B1540", Enum.Material.SmoothPlastic, { CanCollide = false })
	local gui = Instance.new("SurfaceGui")
	gui.Name = "View"
	gui.Face = Enum.NormalId.Left
	gui.CanvasSize = Vector2.new(math.floor((zMax - zMin) * 50), math.floor((yMax - yMin) * 50))
	gui.LightInfluence = 0
	gui.Parent = sky
	views(gui)
	local span = zMax - zMin
	part(m, "Rod", Vector3.new(0.12, 0.12, span + 4), CFrame.new(wx - 0.6, yMax + 0.7, (zMin + zMax) / 2), "D4AF37", Enum.Material.Metal)
	for s = -1, 1, 2 do
		for f = 0, 4 do
			local z = (if s < 0 then zMin else zMax) + s * (0.3 + f * 0.42)
			part(m, "Curtain", Vector3.new(0.18, (yMax - yMin) + 2.4, 0.5), CFrame.new(wx - 0.6 - (f % 2) * 0.12, (yMin + yMax) / 2 - 0.5, z), "FFFFFF", Enum.Material.Fabric, { CanCollide = false })
		end
	end
	m.Parent = room
	return m
end

-- one room size (BuildConstants.SIZES): ServerStorage.RoomKit.Room_<size>
function Build.Room(kit: Instance, sizeKey: string): Model
	local size = BuildConstants.SIZES[sizeKey]
	local W, D, H = size.W, size.D, size.H
	local T = 1 -- wall thickness
	local old = kit:FindFirstChild("Room_" .. sizeKey)
	if old then
		old:Destroy()
	end
	local room = Instance.new("Model")
	room.Name = "Room_" .. sizeKey
	room:SetAttribute("Size", sizeKey)
	local wallColour = "F8E8E2"

	local floor = part(room, "Floor", Vector3.new(W + 2 * T, 1, D + 2 * T), CFrame.new(0, -0.5, 0), "D9B48A", Enum.Material.WoodPlanks)
	floor:SetAttribute("Inside", "Top")
	floor.PivotOffset = CFrame.new(0, 0.5, 0) -- (the room's pivot is the middle of the floor's top)
	room.PrimaryPart = floor
	part(room, "BackWall", Vector3.new(W + 2 * T, H, T), CFrame.new(0, H / 2, -D / 2 - T / 2), wallColour, Enum.Material.Plaster):SetAttribute("Inside", "Back")
	part(room, "WallL", Vector3.new(T, H, D), CFrame.new(-W / 2 - T / 2, H / 2, 0), wallColour, Enum.Material.Plaster):SetAttribute("Inside", "Right")
	part(room, "FrontWall", Vector3.new(W + 2 * T, H, T), CFrame.new(0, H / 2, D / 2 + T / 2), wallColour, Enum.Material.Plaster):SetAttribute("Inside", "Front")
	part(room, "Ceiling", Vector3.new(W + 2 * T, 1, D + 2 * T), CFrame.new(0, H + 0.5, 0), "FFF8F2", Enum.Material.Plaster):SetAttribute("Inside", "Bottom")

	-- skirting along the bottom of every wall, coving along the top
	local trim = Instance.new("Model")
	trim.Name = "Trim"
	trim.Parent = room
	for _, y in { { 0.35, 0.7, 0.18, "FBF7F0" }, { H - 0.25, 0.5, 0.3, "FFFFFF" } } do
		local h, d, colour = y[2], y[3], y[4]
		local function run(name: string, len: number, cf: CFrame)
			part(trim, name, Vector3.new(len, h, d), cf, colour, Enum.Material.Wood, { CanCollide = false })
		end
		run("Back", W, CFrame.new(0, y[1], -D / 2 + d / 2))
		run("Front", W, CFrame.new(0, y[1], D / 2 - d / 2))
		run("Left", D, CFrame.new(-W / 2 + d / 2, y[1], 0) * CFrame.Angles(0, math.pi / 2, 0))
		run("Right", D, CFrame.new(W / 2 - d / 2, y[1], 0) * CFrame.Angles(0, math.pi / 2, 0))
	end

	-- the windows (one shows: the style's), the floor and ceiling extras
	local windows = Instance.new("Folder")
	windows.Name = "Windows"
	windows.Parent = room
	for id in BuildConstants.WINDOWS do
		variant(windowModel(windows, id, W, D, H, wallColour, T), id == "Wide")
	end
	local extras = Instance.new("Folder")
	extras.Name = "Extras"
	extras.Parent = room
	local beams = Instance.new("Model")
	beams.Name = "Beams"
	local n = math.floor(W / 6)
	for i = 0, n do
		local x = -W / 2 + 1 + i * (W - 2) / n
		part(beams, "Beam", Vector3.new(0.8, 0.8, D), CFrame.new(x, H - 0.4, 0), "B8885E", Enum.Material.Wood, { CanCollide = false })
	end
	part(beams, "Beam", Vector3.new(W, 0.6, 0.6), CFrame.new(0, H - 1, 0), "A87850", Enum.Material.Wood, { CanCollide = false })
	beams.Parent = extras
	local neon = Instance.new("Model")
	neon.Name = "NeonEdge"
	for _, spec in { { Vector3.new(W, 0.18, 0.18), CFrame.new(0, H - 0.6, -D / 2 + 0.4) }, { Vector3.new(W, 0.18, 0.18), CFrame.new(0, H - 0.6, D / 2 - 0.4) }, { Vector3.new(0.18, 0.18, D), CFrame.new(-W / 2 + 0.4, H - 0.6, 0) }, { Vector3.new(0.18, 0.18, D), CFrame.new(W / 2 - 0.4, H - 0.6, 0) } } do
		part(neon, "Strip", spec[1], spec[2], "FF5FA8", Enum.Material.Neon, { CanCollide = false, CanQuery = false })
	end
	local nl = Instance.new("PointLight")
	nl.Color = C("FF5FA8")
	nl.Range = 18
	nl.Brightness = 0.8
	nl.Parent = neon:FindFirstChild("Strip")
	neon.Parent = extras
	local edge = Instance.new("Model")
	edge.Name = "StageEdge"
	for _, spec in { { Vector3.new(W, 0.1, 0.25), CFrame.new(0, 0.05, -D / 2 + 0.3) }, { Vector3.new(0.25, 0.1, D), CFrame.new(-W / 2 + 0.3, 0.05, 0) }, { Vector3.new(0.25, 0.1, D), CFrame.new(W / 2 - 0.3, 0.05, 0) } } do
		part(edge, "Strip", spec[1], spec[2], "FF5FA8", Enum.Material.Neon, { CanCollide = false, CanQuery = false })
	end
	edge.Parent = extras
	-- the industrial / office ceilings (BuildConstants Pipes / Trusses / Grid)
	local ghost = { CanCollide = false, CanQuery = false }
	local pipes = Instance.new("Model")
	pipes.Name = "Pipes" -- (a basement's: a duct and a run of pipes along the left, a cross pipe)
	part(pipes, "Duct", Vector3.new(3, 1.6, D), CFrame.new(-W / 2 + 3.5, H - 0.8, 0), "A7ADB5", Enum.Material.SmoothPlastic, ghost)
	for i, spec in { { -W / 2 + 6.4, 0.5, "8E96A3" }, { -W / 2 + 7.6, 0.35, "B5643F" }, { -W / 2 + 8.6, 0.35, "8E96A3" } } do
		local r = spec[2]
		part(pipes, "Pipe", Vector3.new(D, r * 2, r * 2), CFrame.new(spec[1], H - 0.6 - i * 0.15, 0) * CFrame.Angles(0, math.pi / 2, 0), spec[3], Enum.Material.SmoothPlastic, ghost).Shape = Enum.PartType.Cylinder
		for z = -D / 2 + 3, D / 2 - 3, 6 do
			part(pipes, "Hanger", Vector3.new(0.12, 0.6 + i * 0.15, 0.12), CFrame.new(spec[1], H - 0.3 - i * 0.07, z), "4A4F5A", Enum.Material.SmoothPlastic, ghost)
		end
	end
	part(pipes, "Cross", Vector3.new(W - 10, 0.7, 0.7), CFrame.new(5, H - 0.9, -D / 4), "8E96A3", Enum.Material.SmoothPlastic, ghost).Shape = Enum.PartType.Cylinder
	pipes.Parent = extras
	local trusses = Instance.new("Model")
	trusses.Name = "Trusses" -- (a garage's / warehouse's: steel trusses across, purlins along)
	local tn = math.max(2, math.floor(D / 7))
	for i = 1, tn do
		local z = -D / 2 + i * D / (tn + 1)
		part(trusses, "Chord", Vector3.new(W, 0.4, 0.4), CFrame.new(0, H - 2.2, z), "4A4F5A", Enum.Material.SmoothPlastic, ghost)
		part(trusses, "Chord", Vector3.new(W, 0.4, 0.4), CFrame.new(0, H - 0.25, z), "4A4F5A", Enum.Material.SmoothPlastic, ghost)
		local bays = math.floor(W / 3)
		for b = 0, bays - 1 do
			local x0 = -W / 2 + b * W / bays
			local x1 = x0 + W / bays
			local len = math.sqrt((x1 - x0) ^ 2 + 1.95 ^ 2)
			local ang = math.atan2(1.95, x1 - x0) * (if b % 2 == 0 then 1 else -1)
			part(trusses, "Web", Vector3.new(len, 0.25, 0.25), CFrame.new((x0 + x1) / 2, H - 1.22, z) * CFrame.Angles(0, 0, ang), "5A5F6A", Enum.Material.SmoothPlastic, ghost)
		end
	end
	for _, x in { -W / 4, W / 4 } do
		part(trusses, "Purlin", Vector3.new(0.35, 0.35, D), CFrame.new(x, H - 0.2, 0), "4A4F5A", Enum.Material.SmoothPlastic, ghost)
	end
	trusses.Parent = extras
	local grid = Instance.new("Model")
	grid.Name = "Grid" -- (an office's: a suspended tile grid with light panels)
	for x = -W / 2 + 4, W / 2 - 1, 4 do
		part(grid, "Rail", Vector3.new(0.15, 0.12, D), CFrame.new(x, H - 0.08, 0), "C9CCD2", Enum.Material.SmoothPlastic, ghost)
	end
	for z = -D / 2 + 4, D / 2 - 1, 4 do
		part(grid, "Rail", Vector3.new(W, 0.12, 0.15), CFrame.new(0, H - 0.08, z), "C9CCD2", Enum.Material.SmoothPlastic, ghost)
	end
	for x = -W / 2 + 6, W / 2 - 4, 8 do
		for z = -D / 2 + 6, D / 2 - 4, 8 do
			part(grid, "Panel", Vector3.new(3.6, 0.06, 1.6), CFrame.new(x, H - 0.05, z), "FFFFFF", Enum.Material.Neon, { CanCollide = false, CanQuery = false, Transparency = 0.15 })
		end
	end
	grid.Parent = extras
	for _, m in extras:GetChildren() do
		variant(m, false)
	end

	-- the door (inside the front wall)
	local door = Instance.new("Model")
	door.Name = "Door"
	door.Parent = room
	local dx = -W / 2 + 5
	part(door, "Panel", Vector3.new(4.4, 8.2, 0.3), CFrame.new(dx, 4.1, D / 2 - 0.15), "E8D3B8", Enum.Material.Wood)
	part(door, "Casing", Vector3.new(5.2, 8.8, 0.2), CFrame.new(dx, 4.4, D / 2 - 0.05), "FFFFFF", Enum.Material.Wood)
	part(door, "Handle", Vector3.new(0.5, 0.18, 0.35), CFrame.new(dx + 1.6, 4, D / 2 - 0.4), "D4AF37", Enum.Material.Metal)
	for i, yy in { 2.3, 5.9 } do
		part(door, "Inset" .. i, Vector3.new(3.4, 2.8, 0.08), CFrame.new(dx, yy, D / 2 - 0.32), "DEC6A6", Enum.Material.Wood)
	end

	-- ceiling spots: warm pools of light (two cast shadows). The cans are invisible: only their light
	-- shows (the fittings read as stray marks on the ceiling; ceiling lights are furniture now)
	local lights = Instance.new("Folder")
	lights.Name = "Lights"
	lights.Parent = room
	for i, spot in { { -W / 4, -D / 4, true }, { W / 4, -D / 4, false }, { -W / 4, D / 4, false }, { W / 4, D / 4, true } } do
		local can = part(lights, "Spot" .. i, Vector3.new(1.1, 0.15, 1.1), CFrame.new(spot[1], H - 0.08, spot[2]) * CFrame.Angles(0, 0, math.pi / 2), "FFF6E0", Enum.Material.Neon, { CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 1, Shape = Enum.PartType.Cylinder })
		local l = Instance.new("SpotLight")
		l.Face = Enum.NormalId.Left -- (down, for this cylinder)
		l.Brightness = 1.6
		l.Range = 22
		l.Angle = 110
		l.Color = C("FFE9CF")
		l.Shadows = spot[3]
		l.Parent = can
	end
	local fillPart = part(lights, "FillPoint", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, H - 3, 2), "FFFFFF", nil, { Transparency = 1, CanCollide = false, CanQuery = false })
	local fill = Instance.new("PointLight")
	fill.Name = "Fill"
	fill.Brightness = 0.6
	fill.Range = math.max(W, D) + 6
	fill.Color = C("FFE3EE")
	fill.Shadows = false
	fill.Parent = fillPart

	part(room, "Spawn", Vector3.new(2, 1, 2), CFrame.new(-W / 2 + 9, 3, D / 2 - 5), "FFFFFF", nil, { Transparency = 1, CanCollide = false, CanQuery = false })
	local furniture = Instance.new("Folder")
	furniture.Name = "Furniture" -- (each client puts the room's pieces here: RoomController)
	furniture.Parent = room
	room.Parent = kit
	return room
end

-- every room size, and the old single room goes
function Build.Kit(serverStorage: Instance)
	local kit = serverStorage:FindFirstChild("RoomKit") or Instance.new("Folder")
	kit.Name = "RoomKit"
	local old = kit:FindFirstChild("Room")
	if old then
		old:Destroy()
	end
	for _, key in BuildConstants.SIZE_ORDER do
		Build.Room(kit, key)
		task.wait()
	end
	kit.Parent = serverStorage
	return kit
end

-- the Blender set's MeshParts → one model per piece, painted and ready to clone
function Build.Furniture(assets: Instance)
	local raw = game:GetService("ServerStorage"):FindFirstChild("FurnitureRaw")
	assert(raw, "ServerStorage.FurnitureRaw is missing (load assets 74333786545076 + 129499759844798 first)")
	local folder = assets:FindFirstChild("FanRoom") or Instance.new("Folder")
	folder.Name = "FanRoom"
	folder.Parent = assets
	local old = folder:FindFirstChild("Furniture")
	if old then
		old:Destroy()
	end
	local out = Instance.new("Folder")
	out.Name = "Furniture"
	local made = 0
	for id, item in FurnitureConstants.ITEMS do
		local m = Instance.new("Model")
		m.Name = id
		for _, mp in raw:GetChildren() do
			local pid, slot = mp.Name:match("^(.-)_(%w+)$")
			if pid ~= id then
				continue
			end
			local p = mp:Clone()
			p.Name = slot
			p.Anchored = true
			-- (an LED's light bits L1, L2, … are Light parts, numbered along it)
			local bit = tonumber(string.match(slot, "^L(%d+)$"))
			if bit then
				p.Name = "Light"
				p:SetAttribute("Bit", bit)
				slot = "Light"
			end
			p.CanCollide = not item.Rug and not item.Wall and not item.Ceiling
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = slot ~= "Glass" and slot ~= "Light"
			local spec = item.Parts[slot] or FurnitureConstants.FIXED[slot]
			if spec then
				p.Material = (Enum.Material :: any)[spec[1]]
				p.Color = C(spec[2])
				p.Transparency = spec[3] or 0
			end
			if slot == "Glass" and spec then
				-- (a mirror, or a pane: SmoothPlastic, as Glass hides the cards behind it)
				p.Reflectance = if (spec[3] or 0) < 0.3 then 0.35 else 0.12
			end
			p.Parent = m
		end
		-- the footprint box: tapping / dragging hits it (Decorate)
		local w, d, h = item.Size[1], item.Size[2], item.Size[3]
		local hit = Instance.new("Part")
		hit.Name = "Hit"
		hit.Anchored = true
		hit.CanCollide = false
		hit.CanTouch = false
		hit.CanQuery = true
		hit.CastShadow = false
		hit.Transparency = 1
		if item.Wall then
			local bottom = item.Bottom or 0
			hit.Size = Vector3.new(w, math.max(h, 0.6), math.max(d, 0.3))
			hit.CFrame = CFrame.new(0, bottom + h / 2, -math.max(d, 0.3) / 2)
		elseif item.Ceiling then
			-- (it hangs down from its pivot)
			hit.Size = Vector3.new(w, math.max(h, 0.3), d)
			hit.CFrame = CFrame.new(0, -math.max(h, 0.3) / 2, 0)
		else
			hit.Size = Vector3.new(w, math.max(h, 0.2), d)
			hit.CFrame = CFrame.new(0, math.max(h, 0.2) / 2, 0)
		end
		hit.Parent = m
		hit.PivotOffset = hit.CFrame:Inverse() -- (the piece's pivot is its origin, not the box's middle)
		m.PrimaryPart = hit
		-- lamps light the room
		if item.Lamp then
			local l = Instance.new("Attachment")
			l.Name = "Lamp"
			l.Position = hit.CFrame:PointToObjectSpace(Vector3.new(item.Lamp[1], item.Lamp[2], item.Lamp[3]))
			l.Parent = hit
			local pl = Instance.new("PointLight")
			pl.Range = item.Lamp[4]
			pl.Brightness = 1.2
			pl.Color = (item.Parts.Light and C(item.Parts.Light[2])) or C("FFE2B8")
			pl.Shadows = false
			pl.Parent = l
		end
		m:SetAttribute("Category", item.Category)
		m.Parent = out
		made += 1
	end
	out.Parent = folder
	return made
end

return Build
