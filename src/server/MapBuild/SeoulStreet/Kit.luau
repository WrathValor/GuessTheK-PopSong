--| SeoulStreet · Kit
-- Small drawing helpers shared by every SeoulStreet module. Edit-time only, never required by the game.
--
-- A "pen" draws parts in a local frame, so a building or prop is written once and can face any way:
--   +X right, +Y up, +Z out of the facade (toward whoever is looking at it).
-- Small parts are made non-colliding and shadowless automatically, to keep the map cheap.

local Kit = {}

--| Tunables

local SMALL_VOLUME = 3 -- below this a part is decoration: no collisions, no raycasts
local SHADOW_VOLUME = 40 -- only parts at least this big cast shadows

local MATERIAL = Enum.Material

--| Values

function Kit.color(value: Color3 | string): Color3
	return if typeof(value) == "string" then Color3.fromHex(value) else value
end

function Kit.cf(at: CFrame | Vector3): CFrame
	return if typeof(at) == "Vector3" then CFrame.new(at) else at
end

-- A stable number from a name, so each building's random details stay the same on every rebuild.
function Kit.seed(name: string): number
	local hash = 5381
	for index = 1, #name do
		hash = (hash * 33 + string.byte(name, index)) % 2147483647
	end
	return hash
end

function Kit.pick(rng: Random, list: { any }): any
	return list[rng:NextInteger(1, #list)]
end

-- "노래방" -> one character per line, for vertical signs.
function Kit.stack(text: string): string
	local characters = {}
	for _, code in utf8.codes(text) do
		table.insert(characters, utf8.char(code))
	end
	return table.concat(characters, "\n")
end

-- World-space bounds of every part under an instance.
function Kit.bounds(instance: Instance): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local parts = instance:GetDescendants()
	if instance:IsA("BasePart") then
		table.insert(parts, instance)
	end
	for _, part in parts do
		if part:IsA("BasePart") then
			local half = part.Size / 2
			for _, corner in { Vector3.new(1, 1, 1), Vector3.new(1, 1, -1), Vector3.new(1, -1, 1), Vector3.new(1, -1, -1) } do
				local offset = part.CFrame:VectorToWorldSpace(half * corner)
				low = low:Min(part.Position + offset):Min(part.Position - offset)
				high = high:Max(part.Position + offset):Max(part.Position - offset)
			end
		end
	end
	return low, high
end

--| Pen

local Pen = {}
Pen.__index = Pen

function Kit.pen(parent: Instance, origin: CFrame?)
	return setmetatable({ Parent = parent, Origin = origin or CFrame.identity }, Pen)
end

-- The same pen, moved (and maybe turned) to a new local origin.
function Pen:at(offset: CFrame | Vector3)
	return Kit.pen(self.Parent, self.Origin * Kit.cf(offset))
end

-- A pen that draws into a new child Model.
function Pen:group(name: string)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = self.Parent
	return Kit.pen(model, self.Origin)
end

function Pen:_finish(part: BasePart, name, size, at, color, material, props)
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = self.Origin * Kit.cf(at)
	part.Color = Kit.color(color)
	part.Material = material or MATERIAL.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanTouch = false
	local volume = size.X * size.Y * size.Z
	part.CastShadow = volume >= SHADOW_VOLUME
	if volume < SMALL_VOLUME then
		part.CanCollide = false
		part.CanQuery = false
	end
	if props then
		for key, value in props do
			(part :: any)[key] = value
		end
	end
	part.Parent = self.Parent
	return part
end

function Pen:box(name, size: Vector3, at, color, material, props)
	return self:_finish(Instance.new("Part"), name, size, at, color, material, props)
end

function Pen:wedge(name, size: Vector3, at, color, material, props)
	return self:_finish(Instance.new("WedgePart"), name, size, at, color, material, props)
end

-- An upright cylinder: `at` is its centre, its length runs along the local Y axis.
function Pen:cyl(name, length: number, diameter: number, at, color, material, props)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	local cframe = Kit.cf(at) * CFrame.Angles(0, 0, math.rad(90))
	return self:_finish(part, name, Vector3.new(length, diameter, diameter), cframe, color, material, props)
end

function Pen:ball(name, diameter: number, at, color, material, props)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	return self:_finish(part, name, Vector3.one * diameter, at, color, material, props)
end

-- A straight bar from one local point to another (wires, braces, rails). `round` makes it a tube.
function Pen:rod(name, from: Vector3, to: Vector3, thickness: number, color, material, round: boolean?, props)
	local length = (to - from).Magnitude
	local middle = (from + to) / 2
	local up = if math.abs((to - from).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local cframe = CFrame.lookAt(middle, to, up)
	if round then
		local part = Instance.new("Part")
		part.Shape = Enum.PartType.Cylinder
		cframe *= CFrame.Angles(0, math.rad(90), 0)
		return self:_finish(part, name, Vector3.new(length, thickness, thickness), cframe, color, material, props)
	end
	return self:_finish(Instance.new("Part"), name, Vector3.new(thickness, thickness, length), cframe, color, material, props)
end

--| Lights and text

function Kit.light(part: BasePart, className: string, props: { [string]: any })
	local light = Instance.new(className)
	for key, value in props do
		(light :: any)[key] = if key == "Color" then Kit.color(value) else value
	end
	light.Parent = part
	return light
end

local fontCache: { [string]: Font } = {}

-- Fonts come from Config.Fonts by name ("Heavy", "Round", ...). Korean falls back to the system font.
function Kit.font(name: string, fonts: { [string]: { any } }): Font
	local cached = fontCache[name]
	if not cached then
		local entry = fonts[name] or fonts.Heavy
		cached = Font.new(entry[1], entry[2] or Enum.FontWeight.Regular)
		fontCache[name] = cached
	end
	return cached
end

-- A SurfaceGui on one face of a part. LightInfluence 0 makes it read as a lit sign at night.
function Kit.surface(part: BasePart, face: Enum.NormalId, options: { [string]: any }?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = (options and options.PixelsPerStud) or 20
	gui.LightInfluence = (options and options.LightInfluence) or 0
	gui.Brightness = (options and options.Brightness) or 1
	gui.Parent = part
	return gui
end

function Kit.label(parent: Instance, text: string, options: { [string]: any })
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.FontFace = options.Font
	label.TextColor3 = Kit.color(options.Color)
	label.Size = options.Size or UDim2.fromScale(1, 1)
	label.AnchorPoint = options.Anchor or Vector2.new(0.5, 0.5)
	label.Position = options.Position or UDim2.fromScale(0.5, 0.5)
	label.TextXAlignment = options.XAlign or Enum.TextXAlignment.Center
	label.TextTransparency = options.Transparency or 0
	label.LineHeight = options.LineHeight or 1
	label.Parent = parent
	return label
end

return Kit
