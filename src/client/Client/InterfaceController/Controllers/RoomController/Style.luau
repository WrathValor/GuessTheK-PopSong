--| Fan room style, drawn
-- Dresses a room pod on this client from its Build-mode picks (Constants/BuildConstants, board
-- "117 · Fan room · Build mode"; the style decoded by Modules/RoomLayout): floor, each wall,
-- ceiling, which window shows and its view, and the lights (boards "120 · Fan room · lights &
-- LEDs" and 121: the mood, the ceiling lights on / off (the room's spots and every ceiling light
-- piece), the dimmer, how the room's lamps glow; each lamp, ceiling light and LED piece shines
-- through ./Glow with its own LIGHT). The pod's parts come from
-- RoomController/World (each wall, the floor and the ceiling say which face is Inside; the
-- variants remember how they look shown). Used by RoomController (every room) and
-- DecorateController (yours, as you try things in Build mode).
--   Style.Apply(pod, style)   the room's parts
--   Style.Grade(style?)       the colour grade over everything while you're in a room (nil: off)
--   Style.Lamps(piece, style) how a piece shines: its LIGHT (the piece's LightC / LightX / LightO
--                             attributes, Furnish) and the room's lights

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local Glow = require(script.Parent.Glow)

local C = Color3.fromHex
local BY_ID = BuildConstants.BY_ID
local GRADE = "FanRoomGrade"
local CEILING_LAMPS = { B = 1.15, R = 1.1 } -- lamps light up more when the ceiling spots are off

local lampStyle = setmetatable({}, { __mode = "k" }) :: { [Instance]: any } -- pod → its style (for pieces added later)

local Style = {}

-- shows or hides a variant (World built it with T0 / C0 / Q0 / E0 on each part, light and gui)
local function show(model: Instance, on: boolean)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local t0 = d:GetAttribute("T0")
			if t0 ~= nil then
				d.Transparency = if on then t0 else 1
				d.CanCollide = on and d:GetAttribute("C0") == true
				d.CanQuery = on and d:GetAttribute("Q0") == true
			end
		elseif d:IsA("SurfaceGui") or d:IsA("Light") then
			local e0 = d:GetAttribute("E0")
			if e0 ~= nil then
				d.Enabled = on and e0 == true
			end
		end
	end
end

-- a surface: material, colour, and a texture on the face into the room (or none)
local function dress(p: BasePart, o)
	p.Material = (Enum.Material :: any)[o.Material]
	p.Color = C(o.Colour)
	local tex = p:FindFirstChild("StyleTexture") :: Texture?
	if o.Texture then
		if not tex then
			tex = Instance.new("Texture")
			tex.Name = "StyleTexture"
		end
		local t = tex :: Texture
		t.Texture = o.Texture
		t.Face = (Enum.NormalId :: any)[p:GetAttribute("Inside") or "Front"]
		t.StudsPerTileU = o.Tile or 4
		t.StudsPerTileV = if o.Full then p.Size.Y else (o.Tile or 4)
		t.OffsetStudsV = 0
		t.Parent = p
	elseif tex then
		tex:Destroy()
	end
end

function Style.Apply(pod: Instance, style)
	-- floor (+ the stage floor's neon edge)
	local floorOpt = BY_ID.Floor[style.F]
	local floor = pod:FindFirstChild("Floor") :: BasePart?
	if floor and floorOpt then
		dress(floor, floorOpt)
	end
	local extras = pod:FindFirstChild("Extras")
	local edge = extras and extras:FindFirstChild("StageEdge")
	if edge then
		show(edge, floorOpt ~= nil and floorOpt.Edge ~= nil)
		if floorOpt and floorOpt.Edge then
			for _, s in edge:GetChildren() do
				if s:IsA("BasePart") then
					s.Color = C(floorOpt.Edge)
				end
			end
		end
	end

	-- the window: one shows, with its view
	local windows = pod:FindFirstChild("Windows")
	local shown = nil
	if windows then
		for _, w in windows:GetChildren() do
			local on = w.Name == style.N
			show(w, on)
			if on then
				shown = w
			end
		end
	end
	if shown then
		local sky = shown:FindFirstChild("Sky")
		local view = sky and sky:FindFirstChild("View")
		if view then
			for _, f in view:GetChildren() do
				if f:IsA("GuiObject") then
					f.Visible = f.Name == style.V
				end
			end
		end
	end

	-- walls: back, left (+ the front with the door), right (the shown window's parts)
	local function wall(p: Instance?, id: string)
		local o = BY_ID.Wall[id]
		if p and p:IsA("BasePart") and o then
			dress(p, o)
		end
	end
	local WALL_OF = { BackWall = style.W.B, WallL = style.W.L, FrontWall = style.W.L }
	for _, p in pod:GetChildren() do
		local id = WALL_OF[p.Name]
		if id then
			wall(p, id)
		end
	end
	if shown then
		for _, p in shown:GetChildren() do
			if p.Name == "WallR" then
				wall(p, style.W.R)
			end
		end
	end

	-- ceiling (+ its beams or neon edge)
	local ceilOpt = BY_ID.Ceiling[style.C]
	local ceiling = pod:FindFirstChild("Ceiling") :: BasePart?
	if ceiling and ceilOpt then
		dress(ceiling, ceilOpt)
	end
	if extras then
		for _, name in { "Beams", "NeonEdge", "Pipes", "Trusses", "Grid" } do
			local m = extras:FindFirstChild(name)
			if m then
				show(m, ceilOpt ~= nil and ceilOpt.Extra == name)
			end
		end
	end

	-- lights: the mood, the dimmer, the ceiling spots on / off
	local light = BY_ID.Light[style.L]
	local mult = BuildConstants.BRIGHT[style.D] or 1
	local spotsOn = style.O ~= 0
	local lights = pod:FindFirstChild("Lights")
	if light and lights then
		for _, p in lights:GetChildren() do
			local spot = p:FindFirstChildWhichIsA("SpotLight")
			if spot then
				spot.Color = C(light.Spot)
				spot.Brightness = light.SpotB * mult
				spot.Enabled = spotsOn
				if p:IsA("BasePart") then
					p.Color = if spotsOn then C(light.Spot) else C("D8D2C6")
					p.Material = if spotsOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
				end
			end
			local fill = p:FindFirstChildWhichIsA("PointLight")
			if fill then
				fill.Color = C(light.Fill)
				fill.Brightness = light.FillB * mult * (if spotsOn then 1 else BuildConstants.CEILING_OFF)
			end
		end
	end
	if light and shown then
		for _, d in shown:GetDescendants() do
			if d:IsA("SurfaceLight") then
				d.Color = C(light.Glow)
			end
		end
	end

	-- the room's lamps (and the ones put in later), and its LED strips
	local furniture = pod:FindFirstChild("Furniture")
	if furniture then
		if lampStyle[pod] == nil then
			furniture.ChildAdded:Connect(function(piece)
				local st = lampStyle[pod]
				if st then
					Style.Lamps(piece, st)
				end
			end)
		end
		lampStyle[pod] = style
		for _, piece in furniture:GetChildren() do
			Style.Lamps(piece, style)
		end
	end
end

-- how a piece shines: its own LIGHT first (colour, effect, on / off), then the room's (lamp glow:
-- its own colour, the mood's, off; the ceiling lights switch for ceiling pieces; the dimmer)
function Style.Lamps(piece: Instance, style)
	local item = FurnitureConstants.ITEMS[piece.Name]
	if not item or not piece:IsA("Model") then
		return
	end
	local light = BY_ID.Light[style.L]
	local glow = style.G or "W"
	local spotsOn = style.O ~= 0
	local mult = BuildConstants.BRIGHT[style.D] or 1
	local c = piece:GetAttribute("LightC")
	local colour = if c then FurnitureConstants.LIGHT.COLOURS[c] elseif glow == "M" and light then light.Fill else nil
	local on = piece:GetAttribute("LightO") ~= 0 and glow ~= "O" and (spotsOn or not item.Ceiling)
	-- (with the ceiling lights off, the lamps around the room do the work)
	local boost = if spotsOn or item.Ceiling then nil else CEILING_LAMPS
	Glow.Set(piece, {
		Colour = colour,
		Effect = piece:GetAttribute("LightX") or 1,
		On = on,
		Bright = (0.8 + 0.2 * mult) * (if boost then boost.B else 1),
		Range = if boost then boost.R else 1,
	})
end

-- the colour grade while you're in a room (made here, on this client; nil takes it away)
function Style.Grade(style)
	local grade = Lighting:FindFirstChild(GRADE) :: ColorCorrectionEffect?
	local light = style and BY_ID.Light[style.L]
	if not light then
		if grade then
			grade:Destroy()
		end
		return
	end
	if not grade then
		grade = Instance.new("ColorCorrectionEffect")
		grade.Name = GRADE
		grade.Parent = Lighting
	end
	local g = grade :: ColorCorrectionEffect
	g.TintColor = C(light.Tint)
	g.Saturation = light.Sat
	local off = style.O == 0
	g.Brightness = light.Bright + ((BuildConstants.BRIGHT[style.D] or 1) - 1) * 0.08 - (if off then 0.07 else 0)
	g.Contrast = light.Contrast + (if off then 0.08 else 0)
end

return Style
