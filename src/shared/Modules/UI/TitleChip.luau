--| TitleChip
-- The player's title in one rounded, outlined chip, coloured by its tier (a set title levels
-- up with the set, Modules/Library/Cards.SetLevel): Normal on lilac, Gold on gold with a shine
-- sweeping across, Rainbow on the scrolling pastel rainbow (both Modules/UI/TierShine). Used by the HUD profile card,
-- lobby name tags and the Rival found cards.
--   local chip = TitleChip.new(parent, { Height = 18, TextSize = 11, Font = font, ZIndex = 3 })
--   TitleChip.Set(chip, "CARAT", "Gold")   -- tier nil = Normal
-- Season titles (SeasonConstants.SEASON_TITLES, e.g. Debut) are holo foil instead: a silver-lilac
-- sheen on the chip's own gradient and the season's badge ("S0") in a rounded ink box in front of
-- the title. The box is the chip's SeasonBadge, built with the chip (BuildBadge: in Studio for
-- the screens' chips via SeasonController/Build, and in new() for the name tags'); a chip
-- without one falls back to a highlighted "S0".
-- Paint() styles a chip that was built in Studio instead (a TextLabel with a UIStroke and a
-- "Rainbow" UIGradient): the Index's set reward and the roll reveal's title panel.
--   TitleChip.Paint(label, "CARAT", "Gold")   -- tier nil = locked (greyed, 🔒)
-- A few titles have a look all their own, whatever the tier (TITLE_LOOKS): Fanclub (Discord blurple, white letters, a slow shine) and First Snow, the
-- Christmas '26 set title (board 79h, A · Midnight Snowfall): night blue with an icy inner rim,
-- white letters, a cold glow, a slow shine, two glints and snow drifting down through it, a
-- snowflake in front. It is drawn with the group badges' pieces (BuildFx), so any chip that can
-- show a badge can show it.
-- Ranked Season 1's titles (board 140c) do too, one look per tier: "S1 Debut" is a stage chip
-- that levels through the Season Pass (Normal lilac with a pink spotlight sweeping across, Gold
-- with glints, Rainbow scrolling with sparkles) and "S1 Debut VIP" a night stage with gold
-- letters, a gold rim and glow. Each shows a tilted mic in front, then the "S1" box (the chip's
-- SeasonBadge), then DEBUT, both in Dela Gothic (Modules/UI/DelaText) like the board.
-- Group badges (Modules/Library/Ladders) come as tier "Rung:Bronze" … "Rung:Diamond" / "Rung:Legend"
-- with an icon ("Cards" = the photocard, "Songs" = the vinyl) and just the fandom's name: the
-- rung is the chip's look (board 64 · Badges · tier looks; see "Group badges" below). The icon
-- is a BadgeIcon ImageLabel and the look's pieces the chip's Fx (BuildIcon / BuildFx: made by
-- new(), built in Studio for the screens' chips); Legend's rainbow rim is a "LegendSheen"
-- UIGradient on the chip's UIStroke. A Studio chip without them just shows the foil.
--   TitleChip.Set(chip, "MY", "Rung:Gold", "Cards")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TierShine = require(ReplicatedStorage.Modules.UI.TierShine)
local Levels = require(ReplicatedStorage.Modules.Levels)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local Ladders = require(ReplicatedStorage.Modules.Library.Ladders)
local DelaText = require(ReplicatedStorage.Modules.UI.DelaText)

local C = Color3.fromHex
local INK = C("1E1B2E")
local TIER_COLOURS = { Normal = C("B9A6FF"), Gold = C("F2C94C"), Rainbow = C("FFFFFF") }
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C("FFB3C7")),
	ColorSequenceKeypoint.new(0.25, C("FFD8A8")),
	ColorSequenceKeypoint.new(0.5, C("FFF1A8")),
	ColorSequenceKeypoint.new(0.75, C("B8F0C8")),
	ColorSequenceKeypoint.new(1, C("B5DDFF")),
})
local HOLO = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C("E9E4FF")),
	ColorSequenceKeypoint.new(0.3, C("C9C2EE")),
	ColorSequenceKeypoint.new(0.45, C("FFFFFF")),
	ColorSequenceKeypoint.new(0.6, C("D9EEFF")),
	ColorSequenceKeypoint.new(1, C("E9D6FF")),
})
local DEFAULT_FONT = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local TitleChip = {}

function TitleChip.new(parent: Instance, cfg: { [string]: any }?): Frame
	cfg = cfg or {}
	-- (a plain Frame, not a CanvasGroup: a badge's glow and sparkles reach past its edge)
	local chip = Instance.new("Frame")
	chip.Name = cfg.Name or "TitleChip"
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Size = UDim2.fromOffset(0, cfg.Height or 18)
	chip.BackgroundColor3 = TIER_COLOURS.Normal
	chip.BorderSizePixel = 0
	chip.ZIndex = cfg.ZIndex or 1
	if cfg.LayoutOrder then
		chip.LayoutOrder = cfg.LayoutOrder
	end
	if cfg.AnchorPoint then
		chip.AnchorPoint = cfg.AnchorPoint
	end
	if cfg.Position then
		chip.Position = cfg.Position
	end
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, cfg.Radius or 6)
	corner.Parent = chip
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = cfg.Stroke or 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = chip
	local gradient = Instance.new("UIGradient")
	gradient.Name = "Rainbow"
	gradient.Color = RAINBOW
	gradient.Rotation = 20
	gradient.Enabled = false
	gradient.Parent = chip

	local l = Instance.new("TextLabel")
	l.Name = "Title"
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.new(0, 0, 1, 0)
	l.BackgroundTransparency = 1
	l.FontFace = cfg.Font or DEFAULT_FONT
	l.TextSize = cfg.TextSize or 11
	l.TextColor3 = INK
	l.Text = ""
	l.ZIndex = cfg.ZIndex or 1
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, cfg.Pad or 6)
	pad.PaddingRight = UDim.new(0, cfg.Pad or 6)
	pad.Parent = l
	l.Parent = chip
	TitleChip.BuildBadge(chip, cfg.TextSize or 11, cfg.Font) -- shown only for season titles
	TitleChip.BuildIcon(chip, cfg.TextSize or 11) -- shown only for group badges
	TitleChip.BuildFx(chip) -- a badge's look pieces (board 64)
	chip:SetAttribute("Street", true) -- (name tags: Bronze–Gold badges keep still)
	chip.Parent = parent
	return chip
end

-- the group badge's icon (photocard / vinyl), hidden until a badge shows
function TitleChip.BuildIcon(chip: GuiObject, textSize: number): ImageLabel
	local old = chip:FindFirstChild("BadgeIcon")
	if old then
		old:Destroy()
	end
	local size = math.max(12, math.floor(textSize * 1.3))
	local icon = Instance.new("ImageLabel")
	icon.Name = "BadgeIcon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 4, 0.5, 0)
	icon.Size = UDim2.fromOffset(size, size)
	icon.BackgroundTransparency = 1
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Visible = false
	icon.ZIndex = chip.ZIndex + 1
	icon.Parent = chip
	-- Legend's shining gold border (off until a Legend badge shows)
	local line = chip:FindFirstChildOfClass("UIStroke")
	if line and not line:FindFirstChild("LegendSheen") then
		local sheen = Instance.new("UIGradient")
		sheen.Name = "LegendSheen"
		sheen.Enabled = false
		sheen.Parent = line
	end
	return icon
end

-- [[ Group badges (board 64 · Badges · tier looks) ]]
-- A worn badge says just its fandom ("EXO-L"); the chip's look is its rung:
--   Bronze    flat copper
--   Silver    brushed metal, a white shine every 3.6 s
--   Gold      gold foil, a shine every 2.4 s, a sparkle twinkling on its corner
--   Platinum  icy cyan crystal drifting, a white inner rim, a shine every 4 s, a cyan glow
--   Diamond   royal-blue facets, a shine every 1.9 s, three sparkles, a blue glow
--   Legend    ink with gold letters, a turning rainbow rim, a soft shine, gold dust, a gold glow
-- The pieces are the chip's Fx… children (BuildFx: Shine, Facets, Rim, Glow1–3, Spark1–3, Dust1–3), moved
-- by TierShine (still with Low effects on). Name tags (new(): the "Street" attribute) keep
-- Bronze, Silver and Gold still: in a full server only the rare ones move.
local SPARKLE = "rbxassetid://112483120350596" -- 4-point ✦ (assets/UI/Cards/Sparkle.png)
local RUNG_RANK = { Bronze = 1, Silver = 2, Gold = 3, Platinum = 4, Diamond = 5, Legend = 6, FirstSnow = 7, Fanclub = 3, DebutNormal = 3, DebutGold = 3, DebutRainbow = 5, DebutVIP = 7 } -- (Fanclub: still on name tags, it's a common one)
local SNOWFLAKE = "rbxassetid://76169455721527" -- the event's snowflake (assets/ui/Events/Snowflake.png)
local function seq(stops: { { any } }): ColorSequence
	local keys = {}
	for _, s in stops do
		table.insert(keys, ColorSequenceKeypoint.new(s[1], C(s[2])))
	end
	return ColorSequence.new(keys)
end
-- the S1 DEBUT titles' mics, one per look (board 140c; tools/season_art/s1mics.py)
local S1_MIC = {
	Normal = "rbxassetid://120174324835505",
	Gold = "rbxassetid://122883873853795",
	Rainbow = "rbxassetid://118122785934697",
	VIP = "rbxassetid://80045646256151",
}
-- where a stage chip's glints sit (x, y of the chip, as on the board)
local STAGE_SPARKS = { { 0.3, 0.14 }, { 0.78, 0.58 }, { 0.56, 0.1 } }
local RUNG_LOOK = {
	Bronze = { Foil = seq({ { 0, "F1C7A2" }, { 1, "DD9F70" } }), Rotation = 90 },
	Silver = { Foil = seq({ { 0, "F7F8FB" }, { 0.42, "C9D0DB" }, { 0.56, "EEF1F6" }, { 1, "B5BECC" } }), Rotation = 35, Sweep = 3.6 },
	Gold = { Foil = seq({ { 0, "FFF1A8" }, { 0.42, "F2C230" }, { 0.56, "FFE58A" }, { 1, "D9A11E" } }), Rotation = 35, Sweep = 2.4, Sparks = 1 },
	Platinum = { Foil = seq({ { 0, "E9FBFF" }, { 0.25, "9BE6F2" }, { 0.5, "D8F7FF" }, { 0.75, "6FD0E2" }, { 1, "E9FBFF" } }), Rotation = 30, Shift = true, Sweep = 4, Rim = true, Glow = C("6EDCEB") },
	Diamond = { Foil = seq({ { 0, "5E86FF" }, { 0.45, "C9D8FF" }, { 0.6, "7FA0FF" }, { 1, "3F5FE6" } }), Rotation = 35, Sweep = 1.9, Sparks = 3, Facets = true, Glow = C("5A82FF"), Text = C("14123A") },
	Legend = { Ink = true, Sweep = 3, SweepAlpha = 0.55, Spin = true, Dust = true, Glow = C("FFE07A"), Text = Ladders.LEGEND_TEXT },
	-- titles with their own look (TITLE_LOOKS)
	FirstSnow = { Foil = seq({ { 0, "34489A" }, { 0.6, "1F2A66" }, { 1, "18204F" } }), Rotation = 90, Sweep = 4.2, SweepAlpha = 0.5, Rim = true, RimColour = C("BFE6FB"), Glow = C("9ED8F5"), Sparks = 2, Snow = true, Text = C("FFFFFF"), Icon = SNOWFLAKE, Upper = true, Solid = C("25337A") },
	-- the Discord-verified reward (RewardsCatalog.FANCLUB): Discord's blurple, never its name or logo
	Fanclub = { Foil = seq({ { 0, "7A86FF" }, { 0.55, "5865F2" }, { 1, "4752C4" } }), Rotation = 90, Sweep = 3.4, SweepAlpha = 0.5, Glow = C("5865F2"), Text = C("FFFFFF"), Upper = true, Solid = C("5865F2") },
	-- Ranked Season 1 (board 140c), "stage" chips (Stage: laid out like the board, see ownText):
	-- Badge = the season box before the words (BadgeFill / BadgeText its colours), Label = the
	-- words, both in Dela Gothic; Beam = a soft spotlight drifting across under the shine (BeamAlpha
	-- its strength); SweepColour = the shine's colour; Icon = its own mic, tilted (IconTilt);
	-- SparkColour = the glints' colour; TextFoil / TextGlow = gold letters with a glow round them
	DebutNormal = { Foil = seq({ { 0, "E7DFFF" }, { 1, "CDBFFF" } }), Rotation = 90, Sweep = 4.2, SweepAlpha = 0.2, Beam = C("FF9EC4"), BeamAlpha = 0.25, Icon = S1_MIC.Normal, IconTilt = -14, Stage = true, Badge = "S1", BadgeFill = C("1E1B2E"), BadgeText = C("FFE07A"), Label = "DEBUT" },
	DebutGold = { Foil = seq({ { 0, "FFE9A8" }, { 0.7, "F5C542" }, { 1, "E0A92A" } }), Rotation = 90, Sweep = 4.2, SweepAlpha = 0.05, Beam = C("FFFFFF"), BeamAlpha = 0.2, Sparks = 3, Icon = S1_MIC.Gold, IconTilt = -14, Stage = true, Badge = "S1", BadgeFill = C("1E1B2E"), BadgeText = C("FFE07A"), Label = "DEBUT" },
	DebutRainbow = { Foil = seq({ { 0, "FFB3C7" }, { 0.2, "FFD8A8" }, { 0.4, "FFF1A8" }, { 0.6, "B8F0C8" }, { 0.8, "B5DDFF" }, { 1, "FFB3C7" } }), Rotation = 0, Shift = true, Sweep = 4.2, SweepAlpha = 0.05, Beam = C("FFFFFF"), BeamAlpha = 0.3, Sparks = 3, Icon = S1_MIC.Rainbow, IconTilt = -14, Stage = true, Badge = "S1", BadgeFill = C("1E1B2E"), BadgeText = C("FFE07A"), Label = "DEBUT" },
	DebutVIP = { Foil = seq({ { 0, "4B3A78" }, { 0.7, "2A2540" }, { 1, "1E1B2E" } }), Rotation = 90, Sweep = 4.2, SweepAlpha = 0.6, SweepColour = C("FFE07A"), Beam = C("FFF0C8"), BeamAlpha = 0.55, Rim = true, RimColour = C("FFE07A"), RimAlpha = 0.5, Sparks = 3, SparkColour = C("FFE07A"), Text = C("FFFFFF"), TextFoil = seq({ { 0, "FFF6D6" }, { 0.2, "FFF6D6" }, { 0.6, "FFE07A" }, { 1, "F5C542" } }), TextGlow = C("FFE07A"), Icon = S1_MIC.VIP, IconTilt = -14, Stage = true, Badge = "S1", BadgeFill = C("FFE07A"), BadgeText = C("1E1B2E"), Label = "DEBUT", Solid = C("2A2540") },
}
-- title → its own look (a RUNG_LOOK key, or one per tier), worn instead of its tier's
local TITLE_LOOKS = {
	["First Snow"] = "FirstSnow",
	Fanclub = "Fanclub",
	["S1 Debut"] = { Normal = "DebutNormal", Gold = "DebutGold", Rainbow = "DebutRainbow" },
	["S1 Debut VIP"] = "DebutVIP",
}
-- the Top 100 titles (SeasonConstants.PLACEMENT, paid by Engine/SeasonService at season end):
-- the S1 stage chips with the place for words ("S1 #1" rainbow, "S1 Top 10" gold, "S1 Top 100"
-- lilac; Encore's say "ENC #1" etc.)
for _, spec in { { "#1", "Rainbow" }, { "Top 10", "Gold" }, { "Top 100", "Normal" } } do
	for _, mode in { { "", "" }, { "Encore ", "ENC " } } do
		local key = `Place{spec[2]}{mode[2]}{spec[1]}`
		local look = table.clone(RUNG_LOOK["Debut" .. spec[2]])
		look.Label = mode[2] .. string.upper(spec[1])
		RUNG_LOOK[key] = look
		TITLE_LOOKS[`S1 {mode[1]}{spec[1]}`] = key
	end
end
TitleChip.TITLE_LOOKS = TITLE_LOOKS
-- the look a title wears at a tier (nil: it has none of its own)
local function ownLook(title: string?, tier: string?): string?
	local own = title and TITLE_LOOKS[title]
	if type(own) == "table" then
		return own[if tier and own[tier] then tier else "Normal"]
	end
	return own
end
-- a title with its own look: its words. A stage chip (the S1 titles) is laid out like board
-- 140c, in the chip's height h: lead, the tilted mic (0.75 h tall), gap, the "S1" box (the chip's
-- SeasonBadge, if it has one), gap, the words in Dela Gothic, and a wider right end; its glints
-- sit inside it. clearOwnText puts it all back.
local fitFx: (gui: GuiObject) -> () -- (below)
local function ownText(gui: GuiObject, label: TextLabel, key: string, title: string)
	local look = RUNG_LOOK[key]
	label.RichText = false
	label.Text = look.Label or (if look.Upper then string.upper(title) else title)
	local pad = label:FindFirstChildOfClass("UIPadding")
	if not look.Stage or not pad then
		return
	end
	local h = math.max(gui.Size.Y.Offset, 18)
	local lead, gap = math.floor(h * 0.17 + 0.5), math.floor(h * 0.17 + 0.5)
	if pad:GetAttribute("BaseRight") == nil then
		pad:SetAttribute("BaseRight", pad.PaddingRight.Offset)
	end
	pad.PaddingRight = UDim.new(0, math.floor(h * 0.4 + 0.5))
	-- a pill, like the board (the chip's corner and its pieces' corners; clearOwnText puts them back)
	for _, part in { gui, gui:FindFirstChild("FxBeam"), gui:FindFirstChild("FxShine"), gui:FindFirstChild("FxRim"), gui:FindFirstChild("FxGlow1"), gui:FindFirstChild("FxGlow2"), gui:FindFirstChild("FxGlow3") } do
		local corner = part and part:FindFirstChildOfClass("UICorner")
		if corner then
			if corner:GetAttribute("BaseRadius") == nil then
				corner:SetAttribute("BaseRadius", corner.CornerRadius.Offset)
			end
			corner.CornerRadius = UDim.new(1, 0)
		end
	end
	label.TextColor3 = look.Text or INK
	label:SetAttribute("Tracking", 0.05)
	-- the mic: its art is 48×60 with the board's 40-wide mic in the middle
	local x = lead
	local icon = gui:FindFirstChild("BadgeIcon") :: ImageLabel?
	local spots = {}
	if icon and icon.Visible then
		local mh = math.floor(h * 0.75 + 0.5)
		icon.Size = UDim2.fromOffset(math.floor(mh * 0.8 + 0.5), mh)
		table.insert(spots, { icon, x - math.floor(mh * 0.067 + 0.5) })
		x += math.floor(mh * 2 / 3 + 0.5) + gap
	end
	-- the box
	local box = gui:FindFirstChild("SeasonBadge") :: TextLabel?
	if box then
		if box:GetAttribute("BaseTextSize") == nil then
			box:SetAttribute("BaseTextSize", box.TextSize)
			box:SetAttribute("BaseSize", box.Size)
		end
		local size = math.max(6, math.floor(label.TextSize * 0.6 + 0.5))
		local px, py = math.max(3, math.floor(size * 0.5 + 0.5)), math.max(2, math.floor(size * 0.29 + 0.5))
		box.Visible = true
		box.Text = look.Badge
		box.TextSize = size
		box.BackgroundColor3 = look.BadgeFill
		box.TextColor3 = look.BadgeText
		box:SetAttribute("Own", true)
		DelaText.Render(box)
		local letters = box:FindFirstChild("Dela") :: Frame?
		box.Size = UDim2.fromOffset((if letters then letters.Size.X.Offset else size) + px * 2, size + py * 2)
		local corner = box:FindFirstChildOfClass("UICorner")
		if corner then
			corner.CornerRadius = UDim.new(0, math.floor(size * 0.57 + 0.5))
		end
		table.insert(spots, { box, x })
		x += box.Size.X.Offset + gap
	else
		label.Text = `{look.Badge} {label.Text}` -- (a chip built without a box)
	end
	pad.PaddingLeft = UDim.new(0, x)
	for _, s in spots do
		-- (a UIPadding moves the label's children too: pull them back to the chip's edge)
		s[1].Position = UDim2.new(0, if s[1].Parent == label then s[2] - x else s[2], 0.5, 0)
	end
	-- the words
	DelaText.Render(label)
	local letters = label:FindFirstChild("Dela") :: Frame?
	if letters then
		-- (over the spotlight and shine, which share the chip's ZIndex)
		for _, g in letters:GetChildren() do
			if g:IsA("GuiObject") then
				g.ZIndex = gui.ZIndex + 1
			end
		end
	end
	if letters and look.TextFoil then
		for _, g in letters:GetChildren() do
			if g:IsA("ImageLabel") then
				g.ImageColor3 = C("FFFFFF")
				local foil = g:FindFirstChild("Foil") :: UIGradient? or Instance.new("UIGradient")
				foil.Name = "Foil"
				foil.Color = look.TextFoil
				foil.Rotation = 90
				foil.Parent = g
			end
		end
	end
	if letters and look.TextGlow then
		-- a soft copy of the letters, a little bigger, behind them
		local glow = letters:Clone()
		glow.Name = "DelaGlow"
		glow.Size = UDim2.fromOffset(math.floor(letters.Size.X.Offset * 1.06 + 0.5), math.floor(letters.Size.Y.Offset * 1.12 + 0.5))
		for _, g in glow:GetChildren() do
			if g:IsA("ImageLabel") then
				g.ImageColor3 = look.TextGlow
				g.ImageTransparency = 0.6
				local foil = g:FindFirstChild("Foil")
				if foil then
					foil:Destroy()
				end
			end
		end
		glow.Parent = label
		letters.Parent = nil
		letters.Parent = label -- (drawn after the glow: on top)
	end
	-- (DelaText sizes the label to its letters: put the padding back round them)
	if label:GetAttribute("DelaAutoX") == true then
		label.Size = UDim2.new(0, label.Size.X.Offset + pad.PaddingLeft.Offset + pad.PaddingRight.Offset, label.Size.Y.Scale, label.Size.Y.Offset)
	end
	if gui:FindFirstChild("FxShine") then
		fitFx(gui) -- (the padding moved)
		-- the glints inside the chip, small, as on the board
		local l, r, t, b = pad.PaddingLeft.Offset, pad.PaddingRight.Offset, pad.PaddingTop.Offset, pad.PaddingBottom.Offset
		if label ~= gui then
			l, r, t, b = 0, 0, 0, 0
		end
		for i, spot in STAGE_SPARKS do
			local sp = gui:FindFirstChild("FxSpark" .. i) :: ImageLabel?
			if sp then
				if sp:GetAttribute("BaseSize") == nil then
					sp:SetAttribute("BaseSize", sp:GetAttribute("Size"))
				end
				local size = math.max(6, math.floor(h * 0.17 + 0.5))
				sp:SetAttribute("Size", size)
				sp.Size = UDim2.fromOffset(size, size)
				sp.ImageColor3 = look.SparkColour or C("FFFFFF")
				sp.Position = UDim2.new(spot[1], -l + (l + r) * spot[1], spot[2], -t + (t + b) * spot[2])
				sp:SetAttribute("Stage", true)
			end
		end
	end
end
-- undoes ownText's stage layout before another title paints
local function clearOwnText(gui: GuiObject, label: TextLabel)
	local box = gui:FindFirstChild("SeasonBadge") :: TextLabel?
	if box and box:GetAttribute("Own") then
		box:SetAttribute("Own", nil)
		DelaText.Clear(box)
		box.Visible = false
		box.BackgroundColor3 = INK
		box.TextColor3 = C("FBF7F0")
		box.TextSize = box:GetAttribute("BaseTextSize") or box.TextSize
		box.Size = box:GetAttribute("BaseSize") or box.Size
		local corner = box:FindFirstChildOfClass("UICorner")
		if corner then
			corner.CornerRadius = UDim.new(0, math.floor(box.Size.Y.Offset * 0.35))
		end
	end
	local glow = label:FindFirstChild("DelaGlow")
	if glow then
		glow:Destroy()
	end
	if label:GetAttribute("DelaAlpha") ~= nil or label:FindFirstChild("Dela") then
		DelaText.Clear(label)
		label:SetAttribute("Tracking", nil)
	end
	for _, part in { gui, gui:FindFirstChild("FxBeam"), gui:FindFirstChild("FxShine"), gui:FindFirstChild("FxRim"), gui:FindFirstChild("FxGlow1"), gui:FindFirstChild("FxGlow2"), gui:FindFirstChild("FxGlow3") } do
		local corner = part and part:FindFirstChildOfClass("UICorner")
		if corner and corner:GetAttribute("BaseRadius") ~= nil then
			corner.CornerRadius = UDim.new(0, corner:GetAttribute("BaseRadius"))
		end
	end
	local pad = label:FindFirstChildOfClass("UIPadding")
	if pad and pad:GetAttribute("BaseRight") ~= nil then
		pad.PaddingRight = UDim.new(0, pad:GetAttribute("BaseRight"))
	end
	for i = 1, 3 do
		local sp = gui:FindFirstChild("FxSpark" .. i) :: ImageLabel?
		if sp and sp:GetAttribute("Stage") then
			sp:SetAttribute("Stage", nil)
			sp:SetAttribute("Size", sp:GetAttribute("BaseSize"))
			sp.Size = UDim2.fromOffset(sp:GetAttribute("BaseSize"), sp:GetAttribute("BaseSize"))
			sp.ImageColor3 = C("FFFFFF")
		end
	end
end
local LEGEND_RIM = seq({ { 0, "FF5A4E" }, { 0.2, "FFE07A" }, { 0.4, "A7E9B8" }, { 0.6, "9ED8F5" }, { 0.8, "B9A6FF" }, { 1, "FF9EC4" } })

-- the chip's look pieces, all hidden until a badge shows. Each is a direct child of the chip
-- named Fx… (a deeper one would make an AutomaticSize chip grow without end), laid over the
-- chip's whole box, past a label's UIPadding, by fitFx.
local FX = { "FxFacets", "FxBeam", "FxShine", "FxRim", "FxGlow1", "FxGlow2", "FxGlow3", "FxSpark1", "FxSpark2", "FxSpark3", "FxDust1", "FxDust2", "FxDust3" }

function TitleChip.BuildFx(chip: GuiObject)
	for _, name in FX do
		local old = chip:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local old = chip:FindFirstChild("Fx") -- (an older single holder)
	if old then
		old:Destroy()
	end
	local c = chip:FindFirstChildOfClass("UICorner")
	local r = if c then c.CornerRadius.Offset else 6
	local line = chip:FindFirstChildOfClass("UIStroke")
	local lt = if line then line.Thickness else 2
	local z = chip.ZIndex
	local h = math.max(chip.Size.Y.Offset, 18)
	-- inset: how far in from the chip's edge (negative: out past it)
	local function layer(name: string, inset: number, radius: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.BackgroundColor3 = C("FFFFFF")
		f.BorderSizePixel = 0
		f.Visible = false
		f.ZIndex = z
		f:SetAttribute("Inset", inset)
		local k = Instance.new("UICorner")
		k.CornerRadius = UDim.new(0, radius)
		k.Parent = f
		f.Parent = chip
		return f
	end
	-- Diamond: two light facet bars across
	local facets = layer("FxFacets", 0, r)
	local fg = Instance.new("UIGradient")
	fg.Rotation = 25
	fg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 1), NumberSequenceKeypoint.new(0.301, 0.5), NumberSequenceKeypoint.new(0.36, 0.5),
		NumberSequenceKeypoint.new(0.361, 1), NumberSequenceKeypoint.new(0.62, 1), NumberSequenceKeypoint.new(0.621, 0.62), NumberSequenceKeypoint.new(0.66, 0.62),
		NumberSequenceKeypoint.new(0.661, 1), NumberSequenceKeypoint.new(1, 1),
	})
	fg.Parent = facets
	-- a stage chip's spotlight: a soft round glow drifting side to side (TierShine "Drift" moves
	-- its Band), under the shine
	local beam = layer("FxBeam", 0, r)
	local bb = Instance.new("UIGradient")
	bb.Name = "Band"
	bb.Parent = beam
	-- the shine band (TierShine "Sweep" moves its Band)
	local shine = layer("FxShine", 0, r)
	local band = Instance.new("UIGradient")
	band.Name = "Band"
	band.Rotation = 20
	band.Offset = Vector2.new(1.1, 0)
	band.Parent = shine
	-- Platinum: a white inner rim
	local rim = layer("FxRim", 2, math.max(2, r - 2))
	rim.BackgroundTransparency = 1
	local rs = Instance.new("UIStroke")
	rs.Color = C("FFFFFF")
	rs.Thickness = 1.5
	rs.Transparency = 0.1
	rs.Parent = rim
	-- Platinum+: a soft glow round the outline (rings just outside it, fading out)
	for i, spec in { { 2, 0.35 }, { 4, 0.62 }, { 7, 0.82 } } do
		local g = layer("FxGlow" .. i, -lt, r + lt)
		g.BackgroundTransparency = 1
		local gs = Instance.new("UIStroke")
		gs.Name = "Halo"
		gs.Thickness = spec[1]
		gs.Transparency = spec[2]
		gs.Parent = g
	end
	-- sparkles: on the top-right corner, the bottom-left, the top edge
	local size = math.max(10, math.floor(h * 0.6))
	for i, k in { 1, 0.75, 0.7 } do
		local sp = Instance.new("ImageLabel")
		sp.Name = "FxSpark" .. i
		sp.AnchorPoint = Vector2.new(0.5, 0.5)
		local s = math.floor(size * k)
		sp.Size = UDim2.fromOffset(s, s)
		sp:SetAttribute("Size", s)
		sp:SetAttribute("Delay", (i - 1) * 0.6)
		sp.BackgroundTransparency = 1
		sp.Image = SPARKLE
		sp.ImageColor3 = C("FFFFFF")
		sp.Visible = false
		sp.ZIndex = z + 1
		sp.Parent = chip
	end
	-- Legend: gold dust drifting up from the bottom edge
	for i, x in { 0.18, 0.52, 0.8 } do
		local d = Instance.new("Frame")
		d.Name = "FxDust" .. i
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Size = UDim2.fromOffset(3, 3)
		d.BackgroundColor3 = C("FFE7A0")
		d.BackgroundTransparency = 1
		d.BorderSizePixel = 0
		d.Visible = false
		d.ZIndex = z + 1
		d:SetAttribute("Delay", (i - 1) * 0.9)
		d:SetAttribute("X", x)
		local k = Instance.new("UICorner")
		k.CornerRadius = UDim.new(1, 0)
		k.Parent = d
		d.Parent = chip
	end
end

-- lay the Fx over the chip's whole box: a label chip's UIPadding moves its children
function fitFx(gui: GuiObject)
	local pad = gui:FindFirstChildOfClass("UIPadding")
	local l, r, t, b = 0, 0, 0, 0
	if pad then
		l, r, t, b = pad.PaddingLeft.Offset, pad.PaddingRight.Offset, pad.PaddingTop.Offset, pad.PaddingBottom.Offset
	end
	for _, name in FX do
		local f = gui:FindFirstChild(name) :: GuiObject?
		if f then
			local inset = f:GetAttribute("Inset")
			if inset then
				f.Position = UDim2.new(0, -l + inset, 0, -t + inset)
				f.Size = UDim2.new(1, l + r - inset * 2, 1, t + b - inset * 2)
			elseif name == "FxSpark1" then
				f.Position = UDim2.new(1, r - 2, 0, -t + 2)
			elseif name == "FxSpark2" then
				f.Position = UDim2.new(0, -l + 3, 1, b - 2)
			elseif name == "FxSpark3" then
				f.Position = UDim2.new(0.5, (r - l) / 2, 0, -t - 1)
			else -- dust
				local x = f:GetAttribute("X") or 0.5
				f.Position = UDim2.new(x, -l + (l + r) * x, 1, b - 3)
			end
		end
	end
end

-- every moving piece off, and hidden
local function clearFx(gui: GuiObject, gradient: UIGradient?)
	for _, name in FX do
		local f = gui:FindFirstChild(name) :: GuiObject?
		if f then
			f.Visible = false
			TierShine.RemoveFx(f)
		end
	end
	local shine = gui:FindFirstChild("FxShine")
	TierShine.RemoveFx(shine and shine:FindFirstChild("Band"))
	local beam = gui:FindFirstChild("FxBeam")
	TierShine.RemoveFx(beam and beam:FindFirstChild("Band"))
	TierShine.RemoveFx(gradient)
	local line = gui:FindFirstChildOfClass("UIStroke")
	local sheen = line and line:FindFirstChild("LegendSheen")
	if sheen then
		TierShine.RemoveFx(sheen)
	end
end

-- a group badge's look (tier "Rung:<name>"): true if it is one. `gui` holds the colour +
-- gradient (+ BadgeIcon, Fx), `label` the text (+ its UIPadding).
local function paintRung(gui: GuiObject, label: TextLabel, gradient: UIGradient?, tier: string?, iconKind: string?): boolean
	local rung = type(tier) == "string" and string.match(tier, "^Rung:(%a+)$")
	local icon = gui:FindFirstChild("BadgeIcon") :: ImageLabel?
	local pad = label:FindFirstChildOfClass("UIPadding")
	if pad and pad:GetAttribute("BaseLeft") == nil then
		pad:SetAttribute("BaseLeft", pad.PaddingLeft.Offset)
	end
	local look = rung and RUNG_LOOK[rung]
	clearFx(gui, gradient)
	local line = gui:FindFirstChildOfClass("UIStroke")
	local sheen = line and line:FindFirstChild("LegendSheen") :: UIGradient?
	if not look then
		if icon then
			icon.Visible = false
		end
		if sheen and sheen.Enabled then
			sheen.Enabled = false
			sheen:SetAttribute("Shine", nil)
			line.Color = INK
		end
		if gradient and gradient:GetAttribute("Rung") then
			gradient:SetAttribute("Rung", nil)
			gradient:SetAttribute("Shine", nil)
			gradient.Offset = Vector2.zero
			gradient.Rotation = gradient:GetAttribute("BaseRotation") or gradient.Rotation
		end
		return false
	end
	-- still: a name tag's Bronze–Gold (only Platinum+ move on the street)
	local still = gui:GetAttribute("Street") == true and RUNG_RANK[rung] <= 3
	-- the foil (or Legend's ink)
	if gradient then
		if gradient:GetAttribute("BaseRotation") == nil then
			gradient:SetAttribute("BaseRotation", gradient.Rotation) -- (put back for a title)
		end
		gradient:SetAttribute("Rung", rung)
		gradient:SetAttribute("Shine", "Static") -- (TierShine's own loop leaves it alone)
		gradient.Offset = Vector2.zero
		-- (on a Studio chip the label is the chip: a gradient would tint its white letters too,
		-- so a light-lettered look goes solid there)
		local solid = look.Solid ~= nil and gui:IsA("TextLabel")
		gradient.Enabled = not look.Ink and not solid
		if not look.Ink and not solid then
			gradient.Color = look.Foil
			gradient.Rotation = look.Rotation
			if look.Shift and not still then
				TierShine.AddFx(gradient, "Shift")
			end
		end
	end
	gui.BackgroundColor3 = if look.Solid and (gui:IsA("TextLabel") or not gradient) then look.Solid
		elseif look.Ink or not gradient then (if look.Ink then INK else Ladders.COLOURS[rung])
		else C("FFFFFF")
	-- the outline: ink, or Legend's turning rainbow rim
	if line then
		line.Color = if look.Spin and sheen then C("FFFFFF") else INK
		if sheen then
			sheen.Enabled = look.Spin == true
			sheen:SetAttribute("Shine", if look.Spin then "Static" else nil)
			if look.Spin then
				sheen.Color = LEGEND_RIM
				sheen.Offset = Vector2.zero
				TierShine.AddFx(sheen, "Spin")
			end
		end
	end
	-- the pieces
	if gui:FindFirstChild("FxShine") then
		fitFx(gui)
		local shine = gui.FxShine :: Frame
		if look.Sweep then
			shine.Visible = true
			local band = shine.Band :: UIGradient
			local a = look.SweepAlpha or 0.15
			band.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1), NumberSequenceKeypoint.new(0.5, a),
				NumberSequenceKeypoint.new(0.58, 1), NumberSequenceKeypoint.new(1, 1),
			})
			band:SetAttribute("Every", look.Sweep)
			shine.BackgroundColor3 = look.SweepColour or C("FFFFFF")
			band.Offset = Vector2.new(1.1, 0)
			if not still then
				TierShine.AddFx(band, "Sweep")
			end
		end
		local beam = gui:FindFirstChild("FxBeam") :: Frame?
		if beam then
			beam.Visible = look.Beam ~= nil
			if look.Beam then
				beam.BackgroundColor3 = look.Beam
				local a = look.BeamAlpha or 0.3
				local band = beam.Band :: UIGradient
				band.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.27, 1), NumberSequenceKeypoint.new(0.36, 1 - (1 - a) * 0.45),
					NumberSequenceKeypoint.new(0.5, a), NumberSequenceKeypoint.new(0.64, 1 - (1 - a) * 0.45), NumberSequenceKeypoint.new(0.73, 1),
					NumberSequenceKeypoint.new(1, 1),
				})
				if not still then
					TierShine.AddFx(band, "Drift")
				end
			end
		end
		gui.FxFacets.Visible = look.Facets == true
		gui.FxRim.Visible = look.Rim == true
		local rimLine = gui.FxRim:FindFirstChildOfClass("UIStroke")
		if rimLine then
			rimLine.Color = look.RimColour or C("FFFFFF")
			rimLine.Transparency = look.RimAlpha or (if look.RimColour then 0.35 else 0.1)
		end
		for i = 1, 3 do
			local g = gui:FindFirstChild("FxGlow" .. i) :: Frame?
			if g then
				g.Visible = look.Glow ~= nil
				if look.Glow then
					g.Halo.Color = look.Glow
				end
			end
			local sp = gui:FindFirstChild("FxSpark" .. i) :: ImageLabel?
			if sp then
				sp.Visible = (look.Sparks or 0) >= i
				if sp.Visible then
					if still then
						sp.ImageTransparency = 0.1
					else
						TierShine.AddFx(sp, "Twinkle")
					end
				end
			end
			local d = gui:FindFirstChild("FxDust" .. i) :: Frame?
			if d then
				d.Visible = look.Dust == true or look.Snow == true
				d.BackgroundColor3 = if look.Snow then C("FFFFFF") else C("FFE7A0")
				if look.Dust then
					TierShine.AddFx(d, "Rise")
				elseif look.Snow then
					-- snow: each flake its own pace, from where fitFx put it
					d:SetAttribute("BaseX", d.Position.X.Offset)
					d:SetAttribute("Period", 2.6 + i * 0.5)
					TierShine.AddFx(d, "Fall")
				end
			end
		end
	end
	label.RichText = false
	label.TextColor3 = look.Text or INK
	local image = look.Icon or (iconKind and Ladders.ICONS[iconKind])
	if icon and pad then
		if icon:GetAttribute("BaseSize") == nil then
			icon:SetAttribute("BaseSize", icon.Size.X.Offset)
		end
		local base = icon:GetAttribute("BaseSize")
		icon.Size = UDim2.fromOffset(base, base) -- (a stage chip's mic is taller: ownText)
		icon.Visible = image ~= nil
		icon.Image = image or ""
		icon.ImageColor3 = if look.Ink and not look.Icon then Ladders.LEGEND_TEXT else C("FFFFFF")
		icon.Rotation = look.IconTilt or 0
		local left = pad:GetAttribute("BaseLeft") + (if image then icon.Size.X.Offset + 3 else 0)
		pad.PaddingLeft = UDim.new(0, left)
		local x = if icon.Parent == label then 4 - left else 4
		icon.Position = UDim2.new(0, x, 0.5, 0)
	end
	if gui:FindFirstChild("FxShine") then
		fitFx(gui) -- (the icon may have moved the padding)
	end
	return true
end

-- The rounded ink box a season title's badge sits in ("S0"), hidden until a season title shows.
-- `chip` is what the badge sits in (the TextLabel for Studio chips, the CanvasGroup for new()).
function TitleChip.BuildBadge(chip: GuiObject, textSize: number, font: Font?): TextLabel
	local old = chip:FindFirstChild("SeasonBadge")
	if old then
		old:Destroy()
	end
	local h = math.max(12, math.floor(textSize * 1.25))
	local badge = Instance.new("TextLabel")
	badge.Name = "SeasonBadge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, BADGE_GAP, 0.5, 0)
	badge.Size = UDim2.fromOffset(math.floor(textSize * 1.35) + 8, h)
	badge.BackgroundColor3 = INK
	badge.BorderSizePixel = 0
	badge.FontFace = font or DEFAULT_FONT
	badge.TextSize = math.max(8, textSize - 2)
	badge.TextColor3 = C("FBF7F0")
	badge.Text = "S0"
	badge.Visible = false
	badge.ZIndex = chip.ZIndex + 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(h * 0.35))
	corner.Parent = badge
	badge.Parent = chip
	return badge
end

-- a season title's look: holo foil on the gradient + its badge in front. True if `title` is one.
-- `gui` holds the gradient (+ SeasonBadge); `label` holds the text (+ its UIPadding).
local function paintSeason(gui: GuiObject, label: TextLabel, gradient: UIGradient?, title: string?): boolean
	local badge = title and SeasonConstants.SEASON_TITLES[title]
	local box = gui:FindFirstChild("SeasonBadge") :: TextLabel?
	local pad = label:FindFirstChildOfClass("UIPadding")
	if pad and pad:GetAttribute("BaseLeft") == nil then
		pad:SetAttribute("BaseLeft", pad.PaddingLeft.Offset)
	end
	if not badge or not gradient then
		label.RichText = false
		if gradient and gradient:GetAttribute("Shine") == "Static" then
			gradient:SetAttribute("Shine", nil)
		end
		if box then
			box.Visible = false
		end
		if pad then
			pad.PaddingLeft = UDim.new(0, pad:GetAttribute("BaseLeft"))
		end
		return false
	end
	gui.BackgroundColor3 = C("FFFFFF")
	gradient.Color = HOLO
	gradient.Rotation = 115
	gradient.Offset = Vector2.zero
	gradient.Enabled = true
	gradient:SetAttribute("Shine", "Static") -- TierShine leaves it alone
	label.TextColor3 = INK
	if box and pad then
		box.Visible = true
		box.Text = badge
		local left = BADGE_GAP + box.Size.X.Offset + BADGE_GAP + 2
		pad.PaddingLeft = UDim.new(0, left)
		-- a UIPadding moves the label's children too: pull the badge back to the chip's edge
		local x = if box.Parent == label then BADGE_GAP - left else BADGE_GAP
		box.Position = UDim2.new(0, x, 0.5, 0)
		label.RichText = false
		label.Text = title
	else
		label.RichText = true
		label.Text = `<mark color="#1E1B2E"><font color="#FBF7F0"> {badge} </font></mark>  {title}`
	end
	return true
end

-- tier = "Normal" | "Gold" | "Rainbow" (nil = Normal) | "Rung:<name>" (a group badge, + icon)
function TitleChip.Set(chip: Instance, title: string?, tier: string?, icon: string?)
	local label0 = chip:FindFirstChild("Title") :: TextLabel
	local gui = chip :: GuiObject
	local own = ownLook(title, tier)
	if own then
		tier = "Rung:" .. own -- (a title with its own look wears it whatever the tier)
	end
	clearOwnText(gui, label0)
	if paintRung(gui, label0, chip:FindFirstChild("Rainbow") :: UIGradient?, tier, icon) then
		if own then
			ownText(gui, label0, own, title :: string)
		else
			label0.Text = title or ""
		end
		gui.Visible = title ~= nil and title ~= ""
		return
	end
	if paintSeason(gui, label0, chip:FindFirstChild("Rainbow") :: UIGradient?, title) then
		gui.Visible = true
		return
	end
	local level = if tier and TIER_COLOURS[tier] then tier else "Normal"
	local label = chip:FindFirstChild("Title") :: TextLabel
	label.Text = title or ""
	-- a Normal level title wears its own colour (Levels.TITLE_COLOURS)
	local colour = if level == "Normal" and title then Levels.TITLE_COLOURS[title] or TIER_COLOURS.Normal else TIER_COLOURS[level]
	TierShine.Apply(chip :: GuiObject, chip:FindFirstChild("Rainbow") :: UIGradient?, level, colour)
	;(chip :: GuiObject).Visible = title ~= nil and title ~= ""
end

local LOCKED_BG, LOCKED_TEXT, LOCKED_LINE = C("ECE6DA"), C("8A8398"), C("A39A8C")

function TitleChip.Paint(label: TextLabel, title: string, tier: string?, icon: string?)
	local own = if tier ~= nil then ownLook(title, tier) else nil
	if own then
		tier = "Rung:" .. own -- (unlocked: its own look; locked stays greyed)
	end
	clearOwnText(label, label)
	if paintRung(label, label, label:FindFirstChild("Rainbow") :: UIGradient?, tier, icon) then
		if own then
			ownText(label, label, own, title)
		else
			label.Text = title -- (paintRung set the border: ink, or Legend's gold)
		end
		return
	end
	local locked = tier == nil or TIER_COLOURS[tier] == nil
	local line = label:FindFirstChildOfClass("UIStroke")
	local gradient = label:FindFirstChild("Rainbow") :: UIGradient?
	if not locked and paintSeason(label, label, gradient, title) then
		if line then
			line.Color = INK
		end
		return
	end
	label.Text = if locked then `🔒 {title}` else title
	label.TextColor3 = if locked then LOCKED_TEXT else INK
	if line then
		line.Color = if locked then LOCKED_LINE else INK
	end
	local colour = if locked then LOCKED_BG
		elseif tier == "Normal" then Levels.TITLE_COLOURS[title] or TIER_COLOURS.Normal
		else TIER_COLOURS[tier :: string]
	TierShine.Apply(label, gradient, if locked then nil else tier, colour)
end

return TitleChip
