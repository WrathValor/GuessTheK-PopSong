--| WinterIntro
-- The WINTER ROUND moment before the event's double-points Christmas round (like the final
-- round's ENCORE, ./EncoreBanner, but shorter):
--   in:   the stage dims, an icy "WINTER ROUND" sign with snow on its lid pops in with a twist,
--         then the "×2 POINTS" and "+30 Snowflakes" stickers pop in one after another while
--         snowflakes drift down the screen
--   out:  the stickers snap away, the sign pops out, the dim lifts; the WINTER ROUND chip
--         (./WinterTag) is under the scoreboard for the round itself
-- The server sends "Winter" and waits DuelConstants.WINTER_INTRO seconds before the round.
-- Build(gameFrame) runs once in Studio (Edit mode) and makes Interface.Frames.Game.WinterIntro:
-- Dim, Snow (falling flakes), and Stage, a centred full-screen group with a UIScale "Pop"
-- holding Sign, Times and Flakes (each with its own "Pop").

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = Color3.fromHex
local INK = C("1E1B2E")
local ICE = C("CFEFFF")
local BLUE = C("9ED8F5")
local YELLOW = C("FFE07A")
local CREAM = C("FAF6E9")
local WHITE = C("FFFFFF")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local FLAKE_ICON = "rbxassetid://76169455721527" -- Snowflakes (LiveEvents Currency.Icon)

local FLAKES = 18 -- falling snowflakes

local SIGN_IN = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local PART_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local PART_OUT = TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local SIGN_OUT = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local DIM_IN = TweenInfo.new(0.2)
local DIM_OUT = TweenInfo.new(0.3)
local DIM_TO = 0.4

local WinterIntro = {}
WinterIntro.__index = WinterIntro

-- [[ Build (Studio, Edit mode) ]]

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(p: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end

local function stroke(p: Instance, t: number)
	new("UIStroke", { Color = INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

-- a face with a hard ink shadow behind it, both in a holder that pops as one
local function sticker(parent: Instance, name: string, pos: UDim2, size: Vector2, colour: Color3, rot: number, z: number)
	local holder = new("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(size.X, size.Y), BackgroundTransparency = 1, Rotation = rot, ZIndex = z }, parent)
	new("UIScale", { Name = "Pop" }, holder)
	local shadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(6, 6), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, ZIndex = z }, holder)
	corner(shadow, 18)
	local face = new("Frame", { Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = colour, ZIndex = z + 1 }, holder)
	corner(face, 18)
	stroke(face, 4)
	return holder, face
end

local function label(parent: Instance, name: string, props: { [string]: any })
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = HEAD, TextXAlignment = Enum.TextXAlignment.Center }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

function WinterIntro.Build(gameFrame: Instance)
	local old = gameFrame:FindFirstChild("WinterIntro")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "WinterIntro", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 40 }, gameFrame)
	new("Frame", { Name = "Dim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E2238"), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 40 }, root)

	-- snowflakes, spread across the top; the controller drops them
	local snow = new("Frame", { Name = "Snow", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 41 }, root)
	local rng = Random.new(26)
	for i = 1, FLAKES do
		local size = rng:NextInteger(18, 40)
		label(snow, "Flake" .. i, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(math.floor((i - 0.5) / FLAKES * 1280 + rng:NextInteger(-25, 25)), -40),
			Size = UDim2.fromOffset(size + 8, size + 8),
			FontFace = BODY,
			TextSize = size,
			TextColor3 = WHITE,
			TextTransparency = rng:NextNumber(0, 0.35),
			Text = "❄",
			ZIndex = 41,
		})
	end

	local stage = new("Frame", { Name = "Stage", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, ZIndex = 42 }, root)
	new("UIScale", { Name = "Pop" }, stage)

	-- the sign: icy card, snow on its lid, flakes either side of the words
	local sign, face = sticker(stage, "Sign", UDim2.fromOffset(640, 330), Vector2.new(560, 170), ICE, -3, 43)
	local rng2 = Random.new(9)
	local x = 0
	local n = 0
	while x < 548 do
		n += 1
		local d = math.min(rng2:NextInteger(26, 40), 560 - x)
		local blob = new("Frame", { Name = "Snow" .. n, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + d / 2, rng2:NextInteger(-3, 4)), Size = UDim2.fromOffset(d, d), BackgroundColor3 = WHITE, ZIndex = 46 }, face)
		corner(blob, 999)
		x += d * 0.7
	end
	label(face, "Kicker", { Position = UDim2.fromOffset(0, 26), Size = UDim2.new(1, 0, 0, 24), FontFace = BODY, TextSize = 20, TextColor3 = C("3D6E8F"), Text = "A CHRISTMAS SONG", ZIndex = 45 })
	label(face, "Title", { Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 80), TextSize = 72, Text = "WINTER ROUND", ZIndex = 45 })
	label(face, "FlakeLeft", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(-8, 120), Size = UDim2.fromOffset(60, 60), FontFace = BODY, TextSize = 52, TextColor3 = BLUE, TextStrokeTransparency = 0, TextStrokeColor3 = INK, Text = "❄", ZIndex = 47 })
	label(face, "FlakeRight", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, 8, 0, 40), Size = UDim2.fromOffset(60, 60), FontFace = BODY, TextSize = 46, TextColor3 = BLUE, TextStrokeTransparency = 0, TextStrokeColor3 = INK, Text = "❄", ZIndex = 47 })
	sign:FindFirstChild("Pop").Scale = 1

	-- ×2 POINTS (tilted, top right of the sign)
	local times, tface = sticker(stage, "Times", UDim2.fromOffset(905, 238), Vector2.new(170, 70), YELLOW, 7, 48)
	label(tface, "Label", { Size = UDim2.fromScale(1, 1), TextSize = 30, Text = "×2 POINTS", ZIndex = 50 })

	-- +30 Snowflakes to the first right answer (under the sign)
	local flakes, fface = sticker(stage, "Flakes", UDim2.fromOffset(640, 470), Vector2.new(440, 64), CREAM, 2, 48)
	local row = new("Frame", { Name = "Row", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 50 }, fface)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	new("ImageLabel", { Name = "Icon", LayoutOrder = 1, Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Image = FLAKE_ICON, ZIndex = 50 }, row)
	label(row, "Label", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 40), FontFace = BODY, TextSize = 26, Text = "First right answer: +30 Snowflakes", ZIndex = 50 })

	return root, times, flakes
end

-- [[ Runtime ]]

function WinterIntro.new(gameFrame: Frame)
	local self = setmetatable({}, WinterIntro)
	self.Root = gameFrame:FindFirstChild("WinterIntro")
	if not self.Root then
		return self -- (not built yet: the round just starts without the moment)
	end
	self.Dim = self.Root.Dim
	self.Stage = self.Root.Stage
	self.Pop = self.Stage.Pop
	self.Parts = {}
	for _, name in { "Sign", "Times", "Flakes" } do
		local f = self.Stage[name]
		table.insert(self.Parts, { Frame = f, Pop = f.Pop })
	end
	self.FlakesLabel = self.Stage.Flakes.Face.Row.Label
	self.Snow = {}
	for _, f in self.Root.Snow:GetChildren() do
		if f:IsA("GuiObject") then
			table.insert(self.Snow, { Frame = f, X = f.Position.X.Offset })
		end
	end
	self._token = 0
	return self
end

local function tween(obj: Instance, info: TweenInfo, goal)
	local t = TweenService:Create(obj, info, goal)
	t:Play()
	return t
end

function WinterIntro:_stop()
	self._token += 1
	if self._conn then
		self._conn:Disconnect()
		self._conn = nil
	end
end

-- packet = { Snowflakes } (the server's "Winter" message)
function WinterIntro:Play(packet)
	if not self.Root then
		return
	end
	self:_stop()
	local token = self._token
	local Sounds = require(ReplicatedStorage.Modules.Sounds)
	local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
	local length = DuelConstants.WINTER_INTRO or 2.4

	local n = packet and packet.Snowflakes or 0
	self.FlakesLabel.Text = `First right answer: +{n} Snowflakes`
	self.Stage.Flakes.Visible = n > 0
	for _, p in self.Parts do
		p.Pop.Scale = 0
	end
	for _, s in self.Snow do
		s.Frame.Position = UDim2.fromOffset(s.X, -40)
	end
	self.Dim.BackgroundTransparency = 1
	self.Pop.Scale = 1
	self.Stage.Rotation = -8
	self.Root.Visible = true

	-- in: dim, the sign springs up with a twist, then the stickers one after another
	tween(self.Dim, DIM_IN, { BackgroundTransparency = DIM_TO })
	tween(self.Parts[1].Pop, SIGN_IN, { Scale = 1 })
	tween(self.Stage, SIGN_IN, { Rotation = 0 })
	Sounds.Play("WinterRound")
	for i = 2, #self.Parts do
		task.delay(0.25 + (i - 2) * 0.12, function()
			if token == self._token then
				tween(self.Parts[i].Pop, PART_IN, { Scale = 1 })
				Sounds.Play("WinterPop", { Pitch = 1 + (i - 2) * 0.15 })
			end
		end)
	end

	-- snow drifts down the whole time
	local rng = Random.new()
	local fall = {}
	for i in self.Snow do
		fall[i] = { Speed = rng:NextNumber(220, 360), Sway = rng:NextNumber(10, 26), Phase = rng:NextNumber(0, 6), Delay = rng:NextNumber(0, 0.5) }
	end
	local start = os.clock()
	local leaving = false
	self._conn = RunService.RenderStepped:Connect(function()
		if token ~= self._token then
			return
		end
		local t = os.clock() - start
		for i, s in self.Snow do
			local f = fall[i]
			local ft = math.max(0, t - f.Delay)
			s.Frame.Position = UDim2.fromOffset(s.X + math.sin(ft * 2 + f.Phase) * f.Sway, -40 + ft * f.Speed)
			s.Frame.Rotation = ft * 40
		end
		-- out: stickers snap away, the sign pops out, the dim lifts (done just before the round)
		if not leaving and t >= length - 0.55 then
			leaving = true
			for i = #self.Parts, 2, -1 do
				tween(self.Parts[i].Pop, PART_OUT, { Scale = 0 })
			end
			task.delay(0.1, function()
				if token == self._token then
					tween(self.Parts[1].Pop, SIGN_OUT, { Scale = 0 })
					tween(self.Dim, DIM_OUT, { BackgroundTransparency = 1 })
				end
			end)
		end
		if t >= length then
			self:Hide()
		end
	end)
end

function WinterIntro:Hide()
	self:_stop()
	if self.Root then
		self.Root.Visible = false
	end
end

function WinterIntro:Destroy()
	self:_stop()
end

return WinterIntro
