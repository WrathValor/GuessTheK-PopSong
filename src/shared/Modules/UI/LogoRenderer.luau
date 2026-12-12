--| LogoRenderer
-- Draws a logo (Library/AgencyLogo) on the prebuilt Logo template (boards 129e, 129f, v2 129j,
-- 129k). Every logo in the game is this one template: a Build module makes it in Studio Edit mode,
-- and at runtime it is only recoloured, re-texted and shown or hidden.
--   LogoRenderer.Build(parent, name, size, attrs?) → Frame   (Build modules) a Logo `size` design
--                                                     px square, with these attributes (Mark…)
--   LogoRenderer.Paint(frame, logo)                   shows `logo` (an AgencyLogo.Logo)
--   LogoRenderer.Art(parent, name, sheet, i, size)    (Build modules) one cell of a sheet, white
--                                                     (SHAPES / SHAPES2 / ICON_FILL / ICON_LINE),
--                                                     for pickers
--   LogoRenderer.ShapeArt(i) → (sheet, fill cell, line cell)   where shape i's art is
-- Logo (Frame, transparent; attributes: Size = its design px, set by Build; Mark = no text beside
-- or under it, for small spots such as the top bar; Outline = a hex that overrides the outline
-- colour, as on the dark street screen; Wide = how many sizes wide a wordmark may run, 1.15 if
-- unset):
--   Back, BackLine     the Backdrop behind the shape (Backdrops sheet, 1.45× the badge)
--   Badge, Inner, Outline   the shape (Shapes / Shapes2 sheet; Inner = the two-tone middle)
--   Icon, IconLine     from the IconFill / IconLine sheets, at the logo's IconSize of the badge
--   Inside             the text inside the shape (Monogram; and a Mark wordmark's first letter)
--   Banner             the text in a pill under the shape (Badge)
--   Lockup             Wordmark / IconWord: Emblem (Icon, IconLine) beside or above Words
--                      (Word, the text with its effect, and Sub, the small line)
-- Each text holds Dela (Dela Gothic One letters, Modules/UI/DelaText) and Font (the other fonts)
-- labels; the one for the logo's font is shown. Word also holds Lines (Dela1–4, the Dela
-- outline / glow, as offset copies) and Shadow (Dela, Font); the Font labels carry a Stroke.
-- The sheets (assets/logos/render.py) are 4×4 cells of 256 px; each cell draws the board's
-- 100-unit art with a 6-unit margin, so an image is 1.12× the badge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AgencyLogo = require(ReplicatedStorage.Modules.Library.AgencyLogo)
local DelaText = require(ReplicatedStorage.Modules.UI.DelaText)

local SHAPES = "rbxassetid://130574144114991" -- cells 1–8 fills, 9–16 outlines (shapes 1–8)
local SHAPES2 = "rbxassetid://86592591536921" -- the same for shapes 9–16
local BACKDROPS = "rbxassetid://79616205087261" -- cells 1–4 fills, 5–8 outlines
local ICON_FILL = "rbxassetid://122002687004665"
local ICON_LINE = "rbxassetid://104042869640627"
local CELL = 256
local ART = 1.12 -- an image against the badge (the cells' margin)
local BACK = 1.45 -- a backdrop against the badge
local INNER = 0.78 -- the two-tone middle against the badge
-- letter spacing: Dela's Tracking in ems, and the space the Roblox fonts put between letters
-- (a hair space is about 0.08 em, a thin one 0.19)
local TRACKING = { 0, 0.08, 0.19, 0.27 }
local SPACERS = { "", "\u{200A}", "\u{2009}", "\u{2009}\u{200A}" }

local C = Color3.fromHex
local DELA_HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

local LogoRenderer = {}
LogoRenderer.SHAPES = SHAPES
LogoRenderer.SHAPES2 = SHAPES2
LogoRenderer.ICON_FILL = ICON_FILL
LogoRenderer.ICON_LINE = ICON_LINE

local function cell(i: number): Vector2
	return Vector2.new(((i - 1) % 4) * CELL, ((i - 1) // 4) * CELL)
end

function LogoRenderer.ShapeArt(i: number): (string, number, number)
	if i > 8 then
		return SHAPES2, i - 8, i
	end
	return SHAPES, i, 8 + i
end

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function image(parent: Instance, name: string, sheet: string, scale: number, z: number): ImageLabel
	return new("ImageLabel", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(scale, scale),
		BackgroundTransparency = 1,
		Image = sheet,
		ImageRectSize = Vector2.new(CELL, CELL),
		ZIndex = z,
	}, parent)
end

function LogoRenderer.Art(parent: Instance, name: string, sheet: string, i: number, size: number): ImageLabel
	local art = image(parent, name, sheet, 1, 1)
	art.Size = UDim2.fromOffset(math.floor(size * ART + 0.5), math.floor(size * ART + 0.5))
	art.ImageRectOffset = cell(i)
	return art
end

local function dela(label: Instance)
	label:SetAttribute("Dela", true)
	label:SetAttribute("FitTextSkip", true)
end

-- the two labels of a text layer (Dela, Font); stroke = the Font one gets a (disabled) Stroke
local function labels(parent: Instance, props: { [string]: any }, stroke: boolean?)
	for _, name in { "Dela", "Font" } do
		local base = { Name = name, BackgroundTransparency = 1, Text = "", TextColor3 = C("1E1B2E"), FontFace = DELA_HEAD, ZIndex = 6 }
		for k, v in props do
			base[k] = v
		end
		local label = new("TextLabel", base, parent)
		if name == "Dela" then
			dela(label)
		elseif stroke then
			new("UIStroke", { Name = "Stroke", Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, LineJoinMode = Enum.LineJoinMode.Round }, label)
		end
	end
end

-- a text with its effect copies: Lines (four Dela copies) and Shadow under the Dela and Font labels
local function word(parent: Instance, name: string, order: number): Frame
	local f = new("Frame", { Name = name, AutomaticSize = Enum.AutomaticSize.XY, BackgroundTransparency = 1, LayoutOrder = order }, parent)
	local lines = new("Frame", { Name = "Lines", BackgroundTransparency = 1, ZIndex = 1 }, f)
	for i = 1, 4 do
		local l = new("TextLabel", { Name = "Dela" .. i, AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, Text = "", FontFace = DELA_HEAD, Visible = false }, lines)
		dela(l)
	end
	local shadow = new("Frame", { Name = "Shadow", BackgroundTransparency = 1, ZIndex = 2, Visible = false }, f)
	labels(shadow, { AutomaticSize = Enum.AutomaticSize.X, ZIndex = 1 }, true)
	labels(f, { AutomaticSize = Enum.AutomaticSize.X, ZIndex = 3 }, true)
	return f
end

function LogoRenderer.Build(parent: Instance, name: string, size: number, attrs: { [string]: any }?): Frame
	local f = new("Frame", { Name = name, Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 }, parent)
	f:SetAttribute("Size", size)
	if attrs then
		for k, v in attrs do
			f:SetAttribute(k, v)
		end
	end
	image(f, "Back", BACKDROPS, ART * BACK, 1)
	image(f, "BackLine", BACKDROPS, ART * BACK, 2)
	image(f, "Badge", SHAPES, ART, 3)
	image(f, "Inner", SHAPES, ART * INNER, 4)
	image(f, "Outline", SHAPES, ART, 5)
	image(f, "Icon", ICON_FILL, ART * 0.62, 6)
	image(f, "IconLine", ICON_LINE, ART * 0.62, 7)
	local inside = new("Frame", { Name = "Inside", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.4), BackgroundTransparency = 1, ZIndex = 8 }, f)
	labels(inside, { Size = UDim2.fromScale(1, 1), TextScaled = true })
	for _, l in inside:GetChildren() do
		new("UITextSizeConstraint", { MaxTextSize = 40 }, l)
	end
	-- Wordmark / IconWord: the icon beside or above the text
	local lockup = new("Frame", { Name = "Lockup", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), AutomaticSize = Enum.AutomaticSize.XY, BackgroundTransparency = 1, ZIndex = 8 }, f)
	new("UIListLayout", { Name = "List", FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, lockup)
	local emblem = new("Frame", { Name = "Emblem", BackgroundTransparency = 1, LayoutOrder = 1 }, lockup)
	image(emblem, "Icon", ICON_FILL, ART, 1)
	image(emblem, "IconLine", ICON_LINE, ART, 2)
	local words = new("Frame", { Name = "Words", AutomaticSize = Enum.AutomaticSize.XY, BackgroundTransparency = 1, LayoutOrder = 2 }, lockup)
	new("UIListLayout", { Name = "List", HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, words)
	word(words, "Word", 1)
	local sub = new("Frame", { Name = "Sub", AutomaticSize = Enum.AutomaticSize.XY, BackgroundTransparency = 1, LayoutOrder = 2 }, words)
	labels(sub, { AutomaticSize = Enum.AutomaticSize.X, ZIndex = 1 })
	local banner = new("Frame", { Name = "Banner", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.78), AutomaticSize = Enum.AutomaticSize.X, BorderSizePixel = 0, ZIndex = 9 }, f)
	new("UICorner", { Name = "Corner" }, banner)
	new("UIStroke", { Name = "Stroke", ApplyStrokeMode = Enum.ApplyStrokeMode.Border, BorderStrokePosition = Enum.BorderStrokePosition.Inner }, banner)
	new("UIPadding", { Name = "Padding" }, banner)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center }, banner)
	labels(banner, { AutomaticSize = Enum.AutomaticSize.X })
	LogoRenderer.Paint(f, AgencyLogo.Default("Vivid Ent."))
	return f
end

-- `text` with letter spacing (1–4, AgencyLogo.SPACINGS) for a Roblox font
local function spaced(text: string, spacing: number): string
	local gap = SPACERS[spacing] or ""
	if gap == "" then
		return text
	end
	local out = {}
	for _, code in utf8.codes(text) do
		table.insert(out, utf8.char(code))
	end
	return table.concat(out, gap)
end

-- a Dela label's letters: `text` in `colour` at `alpha`, letter-spaced
local function delaWrite(label: any, text: string, colour: Color3, size: number?, alpha: number?, spacing: number?)
	label.TextColor3 = colour
	if size then
		label.TextSize = size
	end
	label:SetAttribute("Tracking", TRACKING[spacing or 1] or 0)
	label:SetAttribute("DelaAutoX", true) -- (set before DelaAlpha, which Render takes to mean it has seen the label)
	label:SetAttribute("DelaAlpha", alpha or 0)
	label.Text = text
	DelaText.Render(label)
end

-- shows `text` in a text layer's label for `font` (the other is emptied, so a banner sizes to
-- the shown one)
local function write(holder: any, font: any, text: string, colour: Color3, size: number?, spacing: number?)
	local dela, other = holder.Dela, holder.Font
	local shown = if font.Dela then dela else other
	local hidden = if font.Dela then other else dela
	hidden.Visible = false
	hidden.Text = ""
	if not font.Dela then
		other.FontFace = Font.new(font.Family, font.Weight)
	end
	shown.Visible = true
	shown.TextColor3 = colour
	if size then
		shown.TextSize = size
	end
	if font.Dela then
		dela:SetAttribute("Tracking", TRACKING[spacing or 1] or 0)
		shown.Text = text
	else
		shown.Text = spaced(text, spacing or 1)
	end
	for _, label in { dela, other } do
		if label:IsA("TextLabel") and label:GetAttribute("Dela") then
			DelaText.Render(label)
		end
	end
end

-- a text layer's drawn width (the Dela label is sized to its letters)
local function widthOf(holder: any, font: any): number
	return if font.Dela then holder.Dela.Size.X.Offset else holder.Font.TextBounds.X
end

-- the Word: text, its effect (AgencyLogo.EFFECTS) and spacing, at `size`
local function paintWord(w: any, logo: AgencyLogo.Logo, font: any, size: number, colour: Color3, outline: Color3)
	local effect = AgencyLogo.EFFECTS[logo.Effect]
	local h = math.floor(size * 1.2 + 0.5)
	local line = math.max(size * 0.06, 1)
	local lined = effect == "Outline" or effect == "Outline + shadow"
	local glow = effect == "Glow"
	local shadowed = effect == "Shadow" or effect == "Outline + shadow"
	for _, holder in { w, w.Shadow } do
		holder.Dela.Size = UDim2.fromOffset(0, h)
		holder.Font.Size = UDim2.fromOffset(0, h)
		local stroke = holder.Font.Stroke
		stroke.Enabled = not font.Dela and (lined or glow)
		stroke.Color = if glow then colour else outline
		stroke.Thickness = if glow then line * 1.8 else line
		stroke.Transparency = if glow then 0.6 else 0
	end
	write(w, font, logo.Text, colour, size, logo.Spacing)
	-- (Dela can't be stroked: its outline / glow is four copies, offset diagonally)
	local copies = font.Dela and (lined or glow)
	local reach = if glow then line * 1.8 else line
	for i, d in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		local l = w.Lines["Dela" .. i]
		l.Visible = copies
		if copies then
			l.Size = UDim2.fromOffset(0, h)
			l.Position = UDim2.fromOffset(math.floor(d.X * reach + 0.5), math.floor(d.Y * reach + 0.5))
			delaWrite(l, logo.Text, if glow then colour else outline, size, if glow then 0.6 else 0, logo.Spacing)
		elseif l.Text ~= "" then
			delaWrite(l, "", outline)
		end
	end
	w.Shadow.Visible = shadowed
	if shadowed then
		local off = math.floor(line * 1.8 + 1.5)
		w.Shadow.Dela.Position = UDim2.fromOffset(off, off)
		w.Shadow.Font.Position = UDim2.fromOffset(off, off)
		write(w.Shadow, font, logo.Text, outline, size, logo.Spacing)
	end
end

function LogoRenderer.Paint(frame: any, logo: AgencyLogo.Logo)
	local P = AgencyLogo.PALETTE
	local s = frame:GetAttribute("Size") or frame.AbsoluteSize.X
	local mark = frame:GetAttribute("Mark") == true
	local outline = C(frame:GetAttribute("Outline") or P[logo.Outline])
	local font = AgencyLogo.FONTS[logo.Font]
	local text = logo.Text -- (in the case the player typed it)
	local style = AgencyLogo.STYLES[logo.Style]
	local textColour = C(P[logo.TextColour])
	local badgeColour = C(P[logo.Badge])
	local iconScale = AgencyLogo.ICON_SIZES[logo.IconSize] or 0.62

	-- the shape, and what's behind it (Badge, Monogram)
	local shaped = AgencyLogo.Shaped(logo)
	local fill = AgencyLogo.FILLS[logo.Fill]
	local sheet, fillCell, lineCell = LogoRenderer.ShapeArt(logo.Shape)
	for _, name in { "Badge", "Inner", "Outline" } do
		frame[name].Image = sheet
	end
	frame.Badge.ImageRectOffset = cell(fillCell)
	frame.Badge.ImageColor3 = badgeColour
	frame.Badge.Visible = shaped and (fill == "Filled" or fill == "Two-tone")
	frame.Inner.ImageRectOffset = cell(fillCell)
	frame.Inner.ImageColor3 = badgeColour:Lerp(Color3.new(1, 1, 1), 0.45)
	frame.Inner.Visible = shaped and fill == "Two-tone"
	frame.Outline.ImageRectOffset = cell(lineCell)
	frame.Outline.ImageColor3 = outline
	frame.Outline.Visible = shaped and fill ~= "No shape"
	local back = shaped and not mark and logo.Backdrop > 1
	frame.Back.Visible = back
	frame.BackLine.Visible = back
	if back then
		frame.Back.ImageRectOffset = cell(logo.Backdrop - 1)
		frame.Back.ImageColor3 = C(P[logo.IconColour])
		frame.BackLine.ImageRectOffset = cell(4 + logo.Backdrop - 1)
		frame.BackLine.ImageColor3 = outline
	end

	-- the icon on the shape (Badge; a Mark IconWord shows its icon alone, bigger)
	local alone = mark and style == "IconWord"
	local onShape = style == "Badge" or alone
	frame.Icon.Visible = onShape
	frame.IconLine.Visible = onShape
	if onShape then
		local scale = ART * (if alone then 0.9 else iconScale)
		frame.Icon.Size = UDim2.fromScale(scale, scale)
		frame.IconLine.Size = UDim2.fromScale(scale, scale)
		frame.Icon.ImageRectOffset = cell(logo.Icon)
		frame.Icon.ImageColor3 = C(P[logo.IconColour])
		frame.IconLine.ImageRectOffset = cell(logo.Icon)
		frame.IconLine.ImageColor3 = outline
	end

	-- the text inside: Monogram's, or a Mark wordmark's first letter
	local first = string.match(text, "[%w]") or ""
	local inside = text ~= "" and (style == "Monogram" or (mark and style == "Wordmark"))
	frame.Inside.Visible = inside
	if inside then
		local big = style == "Wordmark"
		frame.Inside.Size = if big then UDim2.fromScale(0.9, 0.85) else UDim2.fromScale(0.7, 0.4)
		for _, l in { frame.Inside.Dela, frame.Inside.Font } do
			l.UITextSizeConstraint.MaxTextSize = math.max(math.floor(s * (if big then 0.8 else 0.34)), 1)
		end
		write(frame.Inside, font, if big then string.upper(first) else text, textColour)
	end

	-- Wordmark / IconWord: the text (and the icon beside or above it), sized to fit
	local lockup = frame.Lockup
	local lockedUp = not mark and text ~= "" and (style == "Wordmark" or style == "IconWord")
	lockup.Visible = lockedUp
	if lockedUp then
		local above = style == "IconWord" and AgencyLogo.ICON_AT[logo.IconAt] == "Above"
		local emblem = lockup.Emblem
		emblem.Visible = style == "IconWord"
		local e = math.floor(s * 0.55 * iconScale + 0.5)
		emblem.Size = UDim2.fromOffset(e, e)
		emblem.Icon.ImageRectOffset = cell(logo.Icon)
		emblem.Icon.ImageColor3 = C(P[logo.IconColour])
		emblem.IconLine.ImageRectOffset = cell(logo.Icon)
		emblem.IconLine.ImageColor3 = outline
		lockup.List.FillDirection = if above then Enum.FillDirection.Vertical else Enum.FillDirection.Horizontal
		lockup.List.Padding = UDim.new(0, math.floor(s * 0.05 + 0.5))
		local colour = textColour
		local room = s * (frame:GetAttribute("Wide") or 1.15) - (if emblem.Visible and not above then e + s * 0.05 else 0)
		local size = math.floor(s * (if style == "Wordmark" then 0.42 else 0.3) + 0.5)
		local w = lockup.Words.Word
		paintWord(w, logo, font, size, colour, outline)
		local width = widthOf(w, font)
		if width > room then
			paintWord(w, logo, font, math.max(math.floor(size * room / width), 1), colour, outline)
		end
		local sub = lockup.Words.Sub
		local subText = AgencyLogo.SUBS[logo.Sub]
		sub.Visible = subText ~= nil
		if subText then
			local sz = math.max(math.floor(s * 0.075 + 0.5), 1)
			for _, l in { sub.Dela, sub.Font } do
				l.Size = UDim2.fromOffset(0, math.floor(sz * 1.3 + 0.5))
			end
			write(sub, font, subText, outline, sz, 3)
			local sw = widthOf(sub, font)
			local ww = widthOf(w, font)
			if sw > math.max(ww, s * 0.6) then
				write(sub, font, subText, outline, math.max(math.floor(sz * math.max(ww, s * 0.6) / sw), 1), 3)
			end
		end
	end

	-- the banner (Badge): at 250 px the board draws it 44 px text, a 7 px outline, 15 px padding
	local banner = frame.Banner
	local shown = style == "Badge" and text ~= "" and not mark
	banner.Visible = shown
	if shown then
		local size = math.max(math.floor(s * 0.176 + 0.5), 1)
		local line = math.max(s * 0.028, 1)
		local h = math.floor(size * 1.15 + 0.5)
		banner.BackgroundColor3 = badgeColour
		banner.Size = UDim2.fromOffset(0, h + math.floor(line * 2 + 0.5))
		banner.Corner.CornerRadius = UDim.new(0, math.floor(s * 0.08 + 0.5))
		banner.Stroke.Thickness = line
		banner.Stroke.Color = outline
		local pad = UDim.new(0, math.floor(s * 0.06 + line + 0.5))
		banner.Padding.PaddingLeft = pad
		banner.Padding.PaddingRight = pad
		for _, l in { banner.Dela, banner.Font } do
			l.Size = UDim2.fromOffset(0, h)
		end
		write(banner, font, text, textColour, size, logo.Spacing)
		-- (a long name shrinks to fit about the badge's width)
		local width = widthOf(banner, font)
		local room = s * 1.04 - pad.Offset * 2
		if width > room then
			write(banner, font, text, textColour, math.max(math.floor(size * room / width), 1), logo.Spacing)
		end
	end
end

return LogoRenderer
