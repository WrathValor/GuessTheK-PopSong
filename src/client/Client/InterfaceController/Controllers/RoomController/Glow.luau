--| Fan room lights, glowing
-- How a piece that lights up shines (design board "121 · Fan room · ceiling lights & LED
-- types"): lamps, ceiling lights and LED pieces (FurnitureConstants: Lamp, Ceiling, Led). Its
-- Light parts (an LED's are numbered along it: the Bit attribute) take a colour (its own, the
-- room's mood or one picked with LIGHT, or RAINBOW) and an effect (SOLID, BREATHE, WAVE,
-- TWINKLE, BEAT: FurnitureConstants.LIGHT), its lamp light follows, and Spin parts turn (the
-- disco ball, the fan). Effects run every frame for pieces near the camera. Used by
-- RoomController/Style (Style.Lamps), which works out each piece's look from its LIGHT and the
-- room's Lights.
--   Glow.Set(piece, { Colour = "RRGGBB" | "RAINBOW" | nil (its own), Effect = 1–5, On = bool,
--                     Bright = ×, Range = × })

local RunService = game:GetService("RunService")

local C = Color3.fromHex
local NEAR = 160 -- pieces further from the camera than this aren't animated
local DARK = 0.15 -- a bit at its dimmest (of its colour)
local OFF = C("5A5468") -- (a light switched off)
local SPIN = 0.9 -- how fast Spin parts turn (radians a second)

local Glow = {}

local live = setmetatable({}, { __mode = "k" }) :: { [Instance]: any }
local stepping: RBXScriptConnection? = nil

local function rainbow(t: number): Color3
	return Color3.fromHSV(t % 1, 0.75, 1)
end

-- what a piece has that shines (found once)
local function parts(piece: Instance)
	local bits, lights, spins = {}, {}, {}
	local maxBit = 0
	for _, d in piece:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Light" then
			if d:GetAttribute("Col0") == nil then
				d:SetAttribute("Col0", d.Color)
				d:SetAttribute("M0", d.Material.Name)
			end
			local n = d:GetAttribute("Bit")
			maxBit = math.max(maxBit, n or 0)
			table.insert(bits, { Part = d, N = n, Seed = math.random() * 10 })
		elseif d:IsA("PointLight") and d.Parent and d.Parent.Name == "Lamp" then
			if d:GetAttribute("B0") == nil then
				d:SetAttribute("B0", d.Brightness)
				d:SetAttribute("R0", d.Range)
				d:SetAttribute("C0", d.Color)
			end
			table.insert(lights, d)
		elseif d:IsA("BasePart") and d.Name == "Spin" then
			table.insert(spins, { Part = d })
		end
	end
	for _, b in bits do
		b.T = if b.N and maxBit > 0 then (b.N - 0.5) / maxBit else 0.5
	end
	return bits, lights, spins
end

-- how lit (0–1) and what colour a bit is at time t
local function look(state, bit, t: number): (Color3, number)
	local fx = state.Effect
	local rb = state.Colour == "RAINBOW"
	local base = if rb then rainbow(bit.T) elseif state.Colour then C(state.Colour) else bit.Part:GetAttribute("Col0")
	local v = 1
	if fx == 2 then -- breathe
		v = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(t * 1.7))
	elseif fx == 3 then -- wave: the rainbow, or a bright band, runs along it
		if rb then
			base = rainbow(bit.T - t * 0.22)
		else
			v = 0.25 + 0.75 * (0.5 + 0.5 * math.sin((bit.T * 2 - t * 0.9) * math.pi * 2)) ^ 2
		end
	elseif fx == 4 then -- twinkle
		v = 0.25 + 0.75 * math.max(0, math.sin(t * 2.6 + bit.Seed * 7)) ^ 6
	elseif fx == 5 then -- beat: a punch twice a second
		v = 0.25 + 0.75 * math.exp(-((t * 2) % 1) * 7)
	end
	return base, v
end

local function paint(piece: Instance, state, t: number)
	if not state.On then
		for _, b in state.Bits do
			b.Part.Material = Enum.Material.SmoothPlastic
			b.Part.Color = OFF
		end
		for _, l in state.Lights do
			l.Enabled = false
		end
		return
	end
	local sum, first = 0, nil
	for _, b in state.Bits do
		local colour, v = look(state, b, t)
		b.Part.Material = (Enum.Material :: any)[b.Part:GetAttribute("M0")]
		b.Part.Color = colour:Lerp(Color3.new(0, 0, 0), (1 - v) * (1 - DARK))
		sum += v
		first = first or colour
	end
	local avg = if #state.Bits > 0 then sum / #state.Bits else 1
	for _, l in state.Lights do
		l.Enabled = true
		l.Color = if state.Colour == "RAINBOW" then (first or l:GetAttribute("C0")) elseif state.Colour then C(state.Colour) else l:GetAttribute("C0")
		l.Brightness = l:GetAttribute("B0") * state.Bright * (0.3 + 0.7 * avg)
		l.Range = l:GetAttribute("R0") * state.Range
	end
end

local function step()
	local camera = workspace.CurrentCamera
	local t = os.clock()
	local any = false
	for piece, state in live do
		if not piece.Parent then
			live[piece] = nil
			continue
		end
		any = true
		local pivot = (piece :: Model):GetPivot()
		if camera and (pivot.Position - camera.CFrame.Position).Magnitude > NEAR then
			continue
		end
		if state.Moving then
			paint(piece, state, t)
		end
		if #state.Spins > 0 and state.On then
			for _, s in state.Spins do
				if not s.Rel or s.Pivot ~= pivot then
					-- (the piece moved: take each part's place from where it is now, unturned)
					s.Rel = pivot:ToObjectSpace(s.Part.CFrame)
					s.Pivot = pivot
					s.From = t
				end
				s.Part.CFrame = pivot * CFrame.Angles(0, (t - s.From) * SPIN, 0) * s.Rel
			end
		end
	end
	if not any and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

function Glow.Set(piece: Instance, opts)
	local bits, lights, spins = parts(piece)
	local state = {
		Bits = bits,
		Lights = lights,
		Spins = spins,
		Colour = opts.Colour,
		Effect = opts.Effect or 1,
		On = opts.On ~= false,
		Bright = opts.Bright or 1,
		Range = opts.Range or 1,
	}
	state.Moving = state.On and (state.Effect ~= 1 or (state.Colour == "RAINBOW" and state.Effect == 3))
	paint(piece, state, os.clock())
	if state.Moving or #spins > 0 then
		live[piece] = state
		if not stepping then
			stepping = RunService.RenderStepped:Connect(step)
		end
	else
		live[piece] = nil
	end
end

return Glow
