--| HUD: While you wait
-- Adds the While you wait panel (design board "123 · While you wait") to the HUD's TopLeft group,
-- under Daily Rewards in the left stack: run once in Studio Edit mode (safe to run again: it replaces its own):
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("HUDController", true).BuildWait
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Apply(game.ReplicatedStorage.Assets.ClientGui.Interface.HUD); c:Destroy()
--   TopLeft.Wait (+ WaitShadow): Title, Hide, Pins (Icon, Rate, Bar.Fill, Collect), Item1–3
--     (IconBox.Icon, Title (rich text: the ends-soon chip), Sub, Go)
--   TopLeft.WaitChip (+ WaitChipShadow): Count, Label, Sub (folded: "3 THINGS TO DO · pins 58%"),
--     Daily Rewards' size (158×44) in the slot under it
-- HUDController fills and wires it (Modules/UI/WaitList).

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local RED = C("FF5A4E")
local MUTED = C("6B6480")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local PIN_ICON = "rbxassetid://103300285748511" -- a red pushpin (assets/UI/HUD/Pin.png)

local Build = {}

local W, X, Y = 300, 24, 470 -- the panel: left edge in line with the stack, 12 under Daily Rewards
local CHIP_W, CHIP_H, CHIP_CX = 158, 44, 103 -- the folded chip: Daily Rewards' size and centre line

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
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = HEAD, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

local function go(parent: Instance, name: string, x: number, y: number, w: number, h: number, colour: Color3, label: string): TextButton
	local s = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(x + 2, y + 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, 9)
	local b = new("TextButton", { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x + w / 2, y + h / 2), Size = UDim2.fromOffset(w, h), BackgroundColor3 = colour, AutoButtonColor = false, FontFace = HEAD, TextSize = 11, TextColor3 = INK, Text = label, ZIndex = 2 }, parent)
	corner(b, 9)
	stroke(b, 2.5)
	return b
end

function Build.Apply(hud: Instance)
	local buttons = hud:FindFirstChild("TopLeft")
	for _, group in { hud:FindFirstChild("Buttons"), buttons } do -- (it used to live in Buttons)
		for _, n in { "Wait", "WaitShadow", "WaitChip", "WaitChipShadow" } do
			local o = group and group:FindFirstChild(n)
			if o then
				o:Destroy()
			end
		end
	end
	local H = 238
	local shadow = new("Frame", { Name = "WaitShadow", Position = UDim2.fromOffset(X + 6, Y + 6), Size = UDim2.fromOffset(W, H), BackgroundColor3 = INK, BorderSizePixel = 0 }, buttons)
	corner(shadow, 18)
	local panel = new("Frame", { Name = "Wait", Position = UDim2.fromOffset(X, Y), Size = UDim2.fromOffset(W, H), BackgroundColor3 = CREAM, BorderSizePixel = 0, ZIndex = 2 }, buttons)
	corner(panel, 18)
	stroke(panel, 4)
	text(panel, "Title", { Position = UDim2.fromOffset(14, 10), Size = UDim2.fromOffset(200, 18), TextSize = 13, Text = "WHILE YOU WAIT" })
	local hide = new("TextButton", { Name = "Hide", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(W - 34, 19), Size = UDim2.fromOffset(48, 22), BackgroundTransparency = 1, FontFace = BODY, TextSize = 13, TextColor3 = MUTED, Text = "hide", AutoButtonColor = false }, panel)
	hide:SetAttribute("NoButtonScale", true)

	-- the pins
	local pins = new("Frame", { Name = "Pins", Position = UDim2.fromOffset(10, 34), Size = UDim2.fromOffset(W - 20, 50), BackgroundColor3 = YELLOW }, panel)
	corner(pins, 12)
	stroke(pins, 3)
	new("ImageLabel", { Name = "Icon", Position = UDim2.fromOffset(8, 9), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, Image = PIN_ICON, ScaleType = Enum.ScaleType.Fit }, pins)
	text(pins, "Rate", { Position = UDim2.fromOffset(44, 6), Size = UDim2.fromOffset(150, 18), TextSize = 13, Text = "Pins: 2,490 an hour" })
	local bar = new("Frame", { Name = "Bar", Position = UDim2.fromOffset(44, 28), Size = UDim2.fromOffset(140, 12), BackgroundColor3 = C("FFF6D6") }, pins)
	corner(bar, 6)
	stroke(bar, 2.5)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.58, 1), BackgroundColor3 = C("FF9EC4"), BorderSizePixel = 0 }, bar)
	corner(fill, 6)
	go(pins, "Collect", W - 20 - 88, 9, 80, 32, MINT, "+1,449")

	-- three things to do
	for i = 1, 3 do
		local y = 92 + (i - 1) * 48
		local row = new("Frame", { Name = `Item{i}`, Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(W - 20, 44), BackgroundTransparency = 1 }, panel)
		if i > 1 then
			new("Frame", { Name = "Rule", Position = UDim2.fromOffset(4, -3), Size = UDim2.new(1, -8, 0, 2), BackgroundColor3 = C("E4DAC6"), BorderSizePixel = 0 }, row)
		end
		local box = new("Frame", { Name = "IconBox", Position = UDim2.fromOffset(2, 5), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = MINT }, row)
		corner(box, 10)
		stroke(box, 2.5)
		new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "" }, box)
		text(row, "Title", { Position = UDim2.fromOffset(44, 5), Size = UDim2.fromOffset(160, 17), TextSize = 12, RichText = true, TextTruncate = Enum.TextTruncate.AtEnd, Text = `Daily Song <font color="#FF5A4E">· 2 H LEFT</font>` })
		text(row, "Sub", { Position = UDim2.fromOffset(44, 23), Size = UDim2.fromOffset(160, 16), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextTruncate = Enum.TextTruncate.AtEnd, Text = "not played today" })
		go(row, "Go", W - 20 - 80, 7, 74, 30, YELLOW, "PLAY")
	end

	-- folded
	local cs = new("Frame", { Name = "WaitChipShadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CHIP_CX + 4, Y + CHIP_H / 2 + 4), Size = UDim2.fromOffset(CHIP_W, CHIP_H), BackgroundColor3 = INK, BorderSizePixel = 0, Visible = false }, buttons)
	corner(cs, 12)
	local chip = new("TextButton", { Name = "WaitChip", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(CHIP_CX, Y + CHIP_H / 2), Size = UDim2.fromOffset(CHIP_W, CHIP_H), BackgroundColor3 = CREAM, AutoButtonColor = false, Text = "", Visible = false, ZIndex = 2 }, buttons)
	corner(chip, 12)
	stroke(chip, 3)
	local dot = text(chip, "Count", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 9, 0.5, 0), Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 0, BackgroundColor3 = RED, TextColor3 = WHITE, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Text = "3" })
	corner(dot, 12)
	stroke(dot, 2.5)
	-- scaled down to fit the narrow chip ("WHILE YOU WAIT" is the longest)
	local label = text(chip, "Label", { Position = UDim2.fromOffset(40, 6), Size = UDim2.fromOffset(110, 17), TextScaled = true, Text = "THINGS TO DO" })
	new("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 8 }, label)
	local sub = text(chip, "Sub", { Position = UDim2.fromOffset(40, 23), Size = UDim2.fromOffset(110, 15), FontFace = BODY_BOLD, TextScaled = true, TextColor3 = MUTED, Text = "pins 58% full" })
	new("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 8 }, sub)
	return panel
end

return Build
