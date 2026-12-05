--| Station screen UI builder
-- Builds the big screen behind the spawn (design board "102c · Station screen · your next
-- step") as one SurfaceGui of instances, "Station_Screen" in ReplicatedStorage.Assets.ClientGui
-- (Client/init copies it into each PlayerGui; Client/StationScreen points it at the station's
-- BillboardScreen, picks the slide and fills the numbers). 736 × 586 = the 46 × 36.6 stud
-- screen at 16 px a stud. The face: Bg (the gradient, Sheen, set per slide by the client) with
-- the Dots tile, the Kicker tag, then one frame per slide:
--   SlidePacks     Big, Sticker (Icon, Count), Sub, Cta
--   SlideJoin      Big, Packs / Stage / Title stickers (Icon / Count / Small), Sub, Cta
--   SlideLike      Count, Of, Bar (Fill, Left), Reward (Icon, Big, Small), Sub
--   SlideFavourite Big, Sticker (Star), Sub
--   SlideFriday    Big, Sub
-- Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("StationScreenBuild", true)
--   local c = m:Clone(); c.Parent = m.Parent
--   require(c).Build(game.ReplicatedStorage.Assets.ClientGui); c:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)

local C = Color3.fromHex
local INK = C("1E1B2E")
local WHITE = C("FFFFFF")
local STICKER = C("FFE600")
local MINT = C("A7E9B8")
local BLUE = C("9ED8F5")
local MUTED = C("5C566B")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local DOT_TILE = "rbxassetid://81780873730574" -- assets/ui/DotTile.png
local GEN_PACK = Currencies.GenPacks.Icon

local W, H = 736, 586

local Build = {}
Build.NAME = "Station_Screen"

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
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 20, ZIndex = 3 }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- white letters with an ink edge, straight on the gradient
local function pop(parent: Instance, name: string, y: number, h: number, size: number, value: string, font: Font?): TextLabel
	return text(parent, name, {
		Position = UDim2.fromOffset(24, y),
		Size = UDim2.fromOffset(W - 48, h),
		FontFace = font or HEAD,
		TextSize = size,
		TextColor3 = WHITE,
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 0,
		TextWrapped = true,
		Text = value,
	})
end

-- a white sticker card with a hard ink shadow, centred on (cx, cy)
local function sticker(parent: Instance, name: string, cx: number, cy: number, w: number, h: number, rotation: number): Frame
	local holder = new("Frame", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Rotation = rotation, ZIndex = 2 }, parent)
	local shade = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(7, 7), Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, ZIndex = 2 }, holder)
	corner(shade, 18)
	local face = new("Frame", { Name = "Face", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, ZIndex = 3 }, holder)
	corner(face, 18)
	stroke(face, 4)
	return face
end

local function cta(parent: Instance, y: number, colour: Color3, value: string)
	local label = text(parent, "Cta", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(W / 2, y),
		Size = UDim2.fromOffset(0, 54),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		BackgroundColor3 = colour,
		FontFace = HEAD,
		TextSize = 26,
		Text = value,
		ZIndex = 4,
	})
	corner(label, 16)
	stroke(label, 4)
	new("UIPadding", { PaddingLeft = UDim.new(0, 30), PaddingRight = UDim.new(0, 30) }, label)
	return label
end

local function slide(face: Instance, name: string): Frame
	return new("Frame", { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 2 }, face)
end

function Build.Build(clientGui: Instance)
	local old = clientGui:FindFirstChild(Build.NAME)
	if old then
		old:Destroy()
	end
	local gui = new("SurfaceGui", {
		Name = Build.NAME,
		Face = Enum.NormalId.Back,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 16,
		LightInfluence = 0,
		Brightness = 1.4,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local face = new("Frame", { Name = "Sign", Size = UDim2.fromOffset(W, H), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, gui)
	new("UIGradient", {
		Name = "Sheen",
		Rotation = 35,
		Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C("FFB800")), ColorSequenceKeypoint.new(0.5, C("FF8A3D")), ColorSequenceKeypoint.new(1, C("FF3D9A")) }),
	}, face)
	new("ImageLabel", { Name = "Dots", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = DOT_TILE, ImageTransparency = 0.6, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(24, 24), ZIndex = 1 }, face)

	local kicker = text(face, "Kicker", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(W / 2, 30),
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		BackgroundColor3 = INK,
		FontFace = HEAD,
		TextSize = 24,
		TextColor3 = STICKER,
		Text = "FOR YOU",
		ZIndex = 5,
	})
	corner(kicker, 14)
	new("UIPadding", { PaddingLeft = UDim.new(0, 26), PaddingRight = UDim.new(0, 26) }, kicker)

	-- 1 · packs to open
	local packs = slide(face, "SlidePacks")
	packs.Visible = true
	pop(packs, "Big", 92, 144, 62, "YOU'VE GOT\n5 PACKS")
	local s = sticker(packs, "Sticker", W / 2, 334, 220, 170, -3)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(104, 104), BackgroundTransparency = 1, Image = GEN_PACK, ScaleType = Enum.ScaleType.Fit, ZIndex = 4 }, s)
	text(s, "Count", { Position = UDim2.new(0, 0, 1, -50), Size = UDim2.new(1, 0, 0, 40), FontFace = HEAD, TextSize = 34, Text = "×5", ZIndex = 4 })
	pop(packs, "Sub", 434, 32, 24, "Open them at the Song Roll machine", BODY)
	cta(packs, 486, STICKER, "OPEN PACKS")

	-- 2 · join the group
	local join = slide(face, "SlideJoin")
	pop(join, "Big", 94, 80, 58, "JOIN THE GROUP")
	local cards = {
		{ Name = "Packs", X = 48 + 100, W = 200, H = 200, Rot = -3, Big = `×{RewardsCatalog.GROUP.GenPacks}`, Small = "gen packs" },
		{ Name = "Stage", X = W / 2, W = 200, H = 222, Rot = 0, Big = "Group stage", Small = "only from joining" },
		{ Name = "Title", X = W - 48 - 100, W = 200, H = 200, Rot = 3, Big = "Title", Small = "on your name tag" },
	}
	for _, spec in cards do
		local f = sticker(join, spec.Name, spec.X, 300, spec.W, spec.H, spec.Rot)
		if spec.Name == "Packs" then
			new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(96, 96), BackgroundTransparency = 1, Image = GEN_PACK, ScaleType = Enum.ScaleType.Fit, ZIndex = 4 }, f)
		elseif spec.Name == "Stage" then
			-- the real Group Exclusive stage with your avatar on it (CosmeticView, filled in by the
			-- client); the drawn stage shows until it has loaded
			local art = new("Frame", { Name = "Art", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 1, -94), BackgroundColor3 = C("4A3F78"), ClipsDescendants = true, ZIndex = 4 }, f)
			corner(art, 12)
			stroke(art, 3)
			local back = new("Frame", { Name = "Back", Position = UDim2.fromScale(0.18, 0.14), Size = UDim2.fromScale(0.64, 0.46), BackgroundColor3 = BLUE, ZIndex = 4 }, art)
			corner(back, 30)
			new("UIStroke", { Color = WHITE, Thickness = 3 }, back)
			local pad = new("Frame", { Name = "Pad", Position = UDim2.fromScale(0.22, 0.58), Size = UDim2.fromScale(0.56, 0.22), BackgroundColor3 = MINT, ZIndex = 5 }, art)
			new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, pad)
			new("UIStroke", { Color = WHITE, Thickness = 3 }, pad)
		else
			local chip = text(f, "Chip", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 64), Size = UDim2.fromOffset(150, 48), BackgroundTransparency = 0, BackgroundColor3 = STICKER, TextSize = 26, Text = RewardsCatalog.GROUP.Title, Rotation = -4, ZIndex = 4 })
			corner(chip, 12)
			stroke(chip, 3)
		end
		text(f, "Big", { Position = UDim2.new(0, 6, 1, -76), Size = UDim2.new(1, -12, 0, 36), FontFace = HEAD, TextSize = if spec.Name == "Packs" then 34 else 24, Text = spec.Big, ZIndex = 4 })
		text(f, "Small", { Position = UDim2.new(0, 6, 1, -40), Size = UDim2.new(1, -12, 0, 24), TextSize = 18, TextColor3 = MUTED, Text = spec.Small, ZIndex = 4 })
	end
	pop(join, "Sub", 434, 32, 24, "Claim at the Fan Club machine · one time", BODY)
	cta(join, 486, MINT, "JOIN · CLAIM")

	-- 3 · like goal
	local like = slide(face, "SlideLike")
	pop(like, "Count", 88, 104, 96, "1,240")
	pop(like, "Of", 192, 34, 28, "of 1,500 likes", BODY)
	local barShadow = new("Frame", { Name = "BarShadow", Position = UDim2.fromOffset(56 + 7, 244 + 7), Size = UDim2.fromOffset(W - 112, 58), BackgroundColor3 = INK, ZIndex = 2 }, like)
	corner(barShadow, 29)
	local bar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(56, 244), Size = UDim2.fromOffset(W - 112, 58), BackgroundColor3 = WHITE, ClipsDescendants = true, ZIndex = 3 }, like)
	corner(bar, 29)
	stroke(bar, 4)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.83, 1), BackgroundColor3 = STICKER, BorderSizePixel = 0, ZIndex = 3 }, bar)
	corner(fill, 29)
	text(bar, "Left", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 24, Text = "260 to go", ZIndex = 4 })
	local reward = sticker(like, "Reward", W / 2, 384, 360, 104, 0)
	new("ImageLabel", { Name = "Icon", Position = UDim2.fromOffset(18, 12), Size = UDim2.fromOffset(80, 80), BackgroundTransparency = 1, Image = GEN_PACK, ScaleType = Enum.ScaleType.Fit, ZIndex = 4 }, reward)
	local big = text(reward, "Big", { Position = UDim2.fromOffset(112, 18), Size = UDim2.new(1, -124, 0, 38), FontFace = HEAD, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "2 gen packs", ZIndex = 4 })
	new("UITextSizeConstraint", { MaxTextSize = 28 }, big)
	text(reward, "Small", { Position = UDim2.fromOffset(112, 58), Size = UDim2.new(1, -124, 0, 24), TextSize = 18, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "for everyone in the game", ZIndex = 4 })
	pop(like, "Sub", 470, 64, 24, "Like the game on its Roblox page to get us there", BODY)

	-- 4 · favourite
	local fav = slide(face, "SlideFavourite")
	pop(fav, "Big", 92, 144, 60, "FAVOURITE\nTHE GAME")
	local star = sticker(fav, "Sticker", W / 2, 336, 190, 170, 3)
	text(star, "Star", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 120, TextColor3 = STICKER, TextStrokeColor3 = INK, TextStrokeTransparency = 0, Text = "★", ZIndex = 4 })
	pop(fav, "Sub", 446, 64, 24, "Tap the star on the game page, or the blue Fan Club machine", BODY)

	-- 5 · new songs (after the last one)
	local friday = slide(face, "SlideFriday")
	pop(friday, "Big", 150, 190, 72, "NEW SONGS\nEVERY FRIDAY")
	pop(friday, "Sub", 370, 64, 26, "Come back each week and guess them first", BODY)

	gui.Parent = clientGui
	return gui
end

return Build
