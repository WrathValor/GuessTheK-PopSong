--| Unseal moments UI builder
-- Builds the moments' instances from design board "114 · Unseal moments":
--   Build.Build(interface)  Interface.Moments (over the frames, under Notify): Banner, top centre
--     under the Roblox bar (MomentsController places and scales it like Notify's stack):
--       Shadow, Face (cream; Rainbow gradient for a One of One, Stripe in the tier's colour
--       otherwise), Card (a Photocard), Stack (Card1–4: a finished album's cards), Kicker,
--       TitleRow (Title + Chip), Line, Cheer + CheerShadow (others' moments), Mine (yours: the
--       Hearts count, PinIt + PinItShadow) and Timer (the spotlight's time left, along the foot)
--   Build.World(assets)     ReplicatedStorage.Assets.Moment, the spotlight each client puts on
--     the player: a Part (moved to their feet every frame) with the Cone and Sky beams, the
--     Glow light, the Ring under them, Firework + Confetti1–5 emitters, and the Hearts billboard
--     (Heart: the one MomentsController clones for each cheer). The floating card is a FlexCard.
-- Run once in Edit (an existing one is replaced):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("MomentsController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Build(game.ReplicatedStorage.Assets.ClientGui.Interface); B.World(game.ReplicatedStorage.Assets); c:Destroy()
-- MomentsController finds everything by name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local PINK = C("FF9EC4")
local MUTED = C("6B6480")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local WISH_ICON = "rbxassetid://128561196101904" -- a pink heart (assets/UI/HUD/Wishlist.png)
local CONFETTI = "rbxassetid://104480146201411" -- a white strip, tinted per emitter (assets/UI/Moments/Confetti.png)
local SPARK = "rbxassetid://71024684149431" -- a soft glowing dot (assets/UI/Moments/Spark.png)

local Build = {}
Build.W = 616 -- the banner's face
Build.H = 96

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

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = HEAD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a chunky button with a hard shadow (<name>Shadow); centre-anchored for ButtonScale
local function button(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, label: string): TextButton
	local shadow = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + 3, y + 3), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 2 }, parent)
	corner(shadow, 12)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, AutoButtonColor = false, FontFace = HEAD, TextSize = 16, TextColor3 = INK, Text = label, ZIndex = 3 }, parent)
	corner(b, 12)
	stroke(b, 3)
	return b
end

function Build.Build(interface: Instance)
	local old = interface:FindFirstChild("Moments")
	if old then
		old:Destroy()
	end
	local W, H = Build.W, Build.H
	local root = new("Frame", { Name = "Moments", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 59, Active = false })
	local banner = new("Frame", { Name = "Banner", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 66), Size = UDim2.fromOffset(W + 6, H + 6), BackgroundTransparency = 1, Visible = false }, root)
	new("UIScale", { Name = "Scale", Scale = 1 }, banner)
	local shadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(W, H), BackgroundColor3 = INK, BorderSizePixel = 0 }, banner)
	corner(shadow, 18)
	local face = new("Frame", { Name = "Face", Size = UDim2.fromOffset(W, H), BackgroundColor3 = CREAM, BorderSizePixel = 0, ClipsDescendants = false }, banner)
	corner(face, 18)
	stroke(face, 4)
	new("UIGradient", {
		Name = "Rainbow",
		Enabled = false,
		Rotation = 20,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C("FFB3C7")),
			ColorSequenceKeypoint.new(0.25, C("FFF1A8")),
			ColorSequenceKeypoint.new(0.5, C("B8F0C8")),
			ColorSequenceKeypoint.new(0.75, C("B5DDFF")),
			ColorSequenceKeypoint.new(1, C("D8C4FF")),
		}),
	}, face)

	-- the tier's colour down the left edge (not on a One of One: the whole face is rainbow)
	local stripe = new("Frame", { Name = "Stripe", Size = UDim2.fromOffset(14, H), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, face)
	corner(stripe, 16)
	new("Frame", { Name = "Edge", Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(3, H), BackgroundColor3 = INK, BorderSizePixel = 0 }, stripe)
	-- (squares off the stripe's right side)
	new("Frame", { Name = "Fill", Position = UDim2.fromOffset(6, 0), Size = UDim2.fromOffset(6, H), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, stripe)

	-- the card (a pull) or a fan of cards (a finished album)
	Photocard.Build(face, "Card", 52, 74).Position = UDim2.fromOffset(26, 11)
	local stack = new("Frame", { Name = "Stack", Position = UDim2.fromOffset(22, 14), Size = UDim2.fromOffset(78, 70), BackgroundTransparency = 1, Visible = false }, face)
	local fan = { { 0, 10, -10 }, { 10, 6, -4 }, { 20, 4, 3 }, { 30, 8, 9 } }
	for i, f in fan do
		local card = Photocard.Build(stack, "Card" .. i, 38, 54, f[3])
		card.Position = UDim2.fromOffset(f[1], f[2])
		card.ZIndex = i
	end

	local tx = 104
	text(face, "Kicker", { Position = UDim2.fromOffset(tx, 12), Size = UDim2.fromOffset(360, 14), TextSize = 11, Text = "HANNIHOLIC JUST PULLED" })
	local row = new("Frame", { Name = "TitleRow", Position = UDim2.fromOffset(tx, 27), Size = UDim2.fromOffset(360, 30), BackgroundTransparency = 1 }, face)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, row)
	text(row, "Title", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), TextSize = 25, Text = "A ONE OF ONE", LayoutOrder = 1 })
	local chip = text(row, "Chip", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), BackgroundTransparency = 0, BackgroundColor3 = YELLOW, TextSize = 11, Text = "#3", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2, Visible = false })
	corner(chip, 7)
	stroke(chip, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }, chip)
	text(face, "Line", { Position = UDim2.fromOffset(tx, 60), Size = UDim2.fromOffset(360, 18), FontFace = BODY_BOLD, TextSize = 15, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = "<b>JISOO</b> · BLACKPINK · nobody else will ever own it" })

	-- someone else's moment: CHEER (once)
	button(face, "Cheer", W - 124, (H - 46) / 2 - 2, 104, 46, PINK, "CHEER")

	-- yours: the cheers so far and PIN IT
	local mine = new("Frame", { Name = "Mine", Position = UDim2.fromOffset(W - 136, 8), Size = UDim2.fromOffset(124, 80), BackgroundTransparency = 1, Visible = false }, face)
	local hearts = new("Frame", { Name = "Hearts", Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(124, 22), BackgroundTransparency = 1 }, mine)
	new("ImageLabel", { Name = "Icon", Position = UDim2.fromOffset(18, 1), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = WISH_ICON, ScaleType = Enum.ScaleType.Fit }, hearts)
	text(hearts, "Count", { Position = UDim2.fromOffset(42, 0), Size = UDim2.fromOffset(82, 22), FontFace = BODY, TextSize = 16, Text = "0 cheers" })
	button(mine, "PinIt", 6, 32, 112, 40, YELLOW, "PIN IT")

	-- the spotlight's time left (yours), along the foot
	local timer = new("Frame", { Name = "Timer", Position = UDim2.fromOffset(tx, H - 14), Size = UDim2.fromOffset(360, 6), BackgroundColor3 = INK, BackgroundTransparency = 0.85, BorderSizePixel = 0, Visible = false }, face)
	corner(timer, 3)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, timer)
	corner(fill, 3)

	root.Parent = interface
	return root
end

-- one burst emitter (Rate 0: MomentsController emits)
local function emitter(parent: Instance, name: string, props: { [string]: any })
	local base = {
		Name = name,
		Rate = 0,
		Enabled = true,
		LightEmission = 0,
		LockedToPart = false,
		Shape = Enum.ParticleEmitterShape.Box,
	}
	for k, v in props do
		base[k] = v
	end
	return new("ParticleEmitter", base, parent)
end

function Build.World(assets: Instance)
	local old = assets:FindFirstChild("Moment")
	if old then
		old:Destroy()
	end
	local model = new("Model", { Name = "Moment" })
	local part = new("Part", {
		Name = "Spot",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Transparency = 1,
		Size = Vector3.new(1, 1, 1),
	}, model)
	model.PrimaryPart = part
	local warm = C("FFF1C2")

	-- the cone of light down onto them, and the beam up into the sky (seen across the street)
	local top = new("Attachment", { Name = "Top", Position = Vector3.new(0, 16, 0) }, part)
	local feet = new("Attachment", { Name = "Feet", Position = Vector3.new(0, 0.2, 0) }, part)
	new("Beam", {
		Name = "Cone",
		Attachment0 = top,
		Attachment1 = feet,
		Width0 = 1.2,
		Width1 = 9,
		FaceCamera = true,
		LightEmission = 0.8,
		LightInfluence = 0,
		Segments = 4,
		Color = ColorSequence.new(warm),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.94), NumberSequenceKeypoint.new(1, 0.72) }),
	}, part)
	local skyTop = new("Attachment", { Name = "SkyTop", Position = Vector3.new(0, 180, 0) }, part)
	local skyFoot = new("Attachment", { Name = "SkyFoot", Position = Vector3.new(0, 16, 0) }, part)
	new("Beam", {
		Name = "Sky",
		Attachment0 = skyTop,
		Attachment1 = skyFoot,
		Width0 = 2.4,
		Width1 = 1.4,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Color = ColorSequence.new(warm),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.55), NumberSequenceKeypoint.new(1, 0.35) }),
	}, part)
	new("PointLight", { Name = "Glow", Brightness = 3, Range = 14, Color = warm, Shadows = false }, feet)

	-- the ring of light they stand in
	new("Part", {
		Name = "Ring",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Shape = Enum.PartType.Cylinder,
		Material = Enum.Material.Neon,
		Color = warm,
		Transparency = 0.72,
		Size = Vector3.new(0.12, 6.5, 6.5),
	}, model)

	-- fireworks over them (One of One) and confetti (One of One, albums)
	local burst = new("Attachment", { Name = "Burst", Position = Vector3.new(0, 18, 0) }, part)
	emitter(burst, "Firework", {
		Texture = SPARK,
		LightEmission = 1,
		Lifetime = NumberRange.new(1.1, 1.7),
		Speed = NumberRange.new(16, 24),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 2.6,
		Acceleration = Vector3.new(0, -7, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.1), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.1), NumberSequenceKeypoint.new(1, 1) }),
	})
	local rain = new("Attachment", { Name = "Rain", Position = Vector3.new(0, 14, 0) }, part)
	for i, hex in { "FF9EC4", "FFE07A", "9ED8F5", "A7E9B8", "B9A6FF" } do
		emitter(rain, "Confetti" .. i, {
			Texture = CONFETTI,
			Color = ColorSequence.new(C(hex)),
			Lifetime = NumberRange.new(2.8, 3.8),
			Speed = NumberRange.new(6, 13),
			SpreadAngle = Vector2.new(70, 70),
			Drag = 1.2,
			Acceleration = Vector3.new(0, -9, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-260, 260),
			Size = NumberSequence.new(0.17),
			Orientation = Enum.ParticleOrientation.FacingCamera,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) }),
		})
	end

	-- the hearts each cheer pops over their head
	local hearts = new("BillboardGui", {
		Name = "Hearts",
		Size = UDim2.fromScale(4, 7),
		StudsOffset = Vector3.new(0, 9, 0),
		LightInfluence = 0,
		MaxDistance = 120,
		ResetOnSpawn = false,
	}, part)
	new("ImageLabel", {
		Name = "Heart",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromScale(0.32, 0.18),
		BackgroundTransparency = 1,
		Image = WISH_ICON,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	}, hearts)

	model.Parent = assets
	return model
end

return Build
