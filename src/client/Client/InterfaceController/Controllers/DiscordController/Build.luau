--| Fan Club UI builder (was the Discord window)
-- Builds the Fan Club window, Interface.Frames.Discord, from design board "90e · Fan Club window ·
-- no links" (Roblox ended in-game social links in Feb 2026: nothing here names the site, shows
-- its logo or links to it; the way in is the game page's Social links), the HUD's Fan Club
-- button, and the strip under Shop › Codes (board "90b"). The instances keep their old
-- "Discord" names (players never see them). Run once in Studio Edit mode (existing ones are
-- replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.DiscordController.Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   local I = game.ReplicatedStorage.Assets.ClientGui.Interface
--   B.Build(I.Frames); B.HUDButton(I.HUD); B.CodesTip(I.Frames.Shop.Panel.Scroll.Codes); c:Destroy()
-- The window: a scrim and a cream Panel with Close, Logo (Icon), Title, Body, Teaser (Icon,
-- Label, Reward, Hidden: the "new code" strip), Perks (Perk1–4, each Tile.Icon, Title, Body),
-- HowTo (Page: a little game page with its Social links row, Title, Body), Claim (the Fanclub
-- reward: Pack, Count, Chip (+ Label), Reward, Sub, Button + ButtonShadow).
-- DiscordController finds everything by name.
-- The button: HUD.Buttons.Discord (+ DiscordShadow), a copy of Invite one place to its left
-- with the Fan Club member card, for everyone.
-- The codes strip: Codes.Tip (+ TipShadow) under the code box, with Tile.Icon, Label and Open.

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local RED = C("FF5A4E")
local LILAC = C("C9CCFF")
local PINK = C("FFE4EF")
local SAND = C("FFF6D6")
local MUTED = C("6B6480")
local SOFT = C("8B8499")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local LOGO = "rbxassetid://114249087151007" -- the Fan Club member card (assets/ui/HUD/FanClub.png)
local CLOSE_ICON = "rbxassetid://118345756178429"
local YELLOW = C("FFE07A")
local PACK_ICON = require(game:GetService("ReplicatedStorage").Constants.Currencies).GenPacks.Icon -- the gen pack sleeve

-- the window's icons (assets/ui/Discord/*.png; DiscordController uses them for the codes strip)
local ICONS = {
	Gift = "rbxassetid://132104373104891",
	Code = "rbxassetid://129223527192705",
	RarePull = "rbxassetid://98532181981564",
	Trade = "rbxassetid://78113462719553",
	Vote = "rbxassetid://113859518183283",
	Logo = LOGO,
}

-- the four reasons to join, in order (Perk1–4)
local PERKS = {
	{ Icon = ICONS.Code, Title = "Codes first", Body = "Free packs and coins, posted there before anywhere else." },
	{ Icon = ICONS.RarePull, Title = "Live rare pulls", Body = "Every Lucky Draw and One of One, the second it's pulled." },
	{ Icon = ICONS.Trade, Title = "Trading + Market", Body = "Find the one card your binder is missing." },
	{ Icon = ICONS.Vote, Title = "Vote the next idol", Body = "Pick who gets the next One of One set." },
}

local Build = {}
Build.ICONS = ICONS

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
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- a hard ink shadow (<name>Shadow) under a centre-anchored box (ButtonScale grows it from the middle)
local function shadowed(parent: Instance, className: string, name: string, cx: number, cy: number, w: number, h: number, r: number, drop: number, props: { [string]: any }): any
	local s = new("Frame", { Name = name .. "Shadow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx + drop, cy + drop), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, parent)
	corner(s, r)
	local base = { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(cx, cy), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0 }
	for k, v in props do
		base[k] = v
	end
	local b = new(className, base, parent)
	corner(b, r)
	stroke(b, 3)
	return b
end

function Build.Build(frames: Instance)
	local old = frames:FindFirstChild("Discord")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Discord", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false })
	local scrim = new("TextButton", { Name = "Scrim", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(640, 360), Size = UDim2.fromOffset(4000, 4000), BackgroundColor3 = C("0E0B1A"), BackgroundTransparency = 0.45, BorderSizePixel = 0, Text = "", AutoButtonColor = false }, root)
	scrim.Active = true

	local W, H = 560, 534
	local x, y = 640 - W / 2, 360 - H / 2
	local ps = new("Frame", { Name = "PanelShadow", Position = UDim2.fromOffset(x + 6, y + 6), Size = UDim2.fromOffset(W, H), BackgroundColor3 = INK, BorderSizePixel = 0 }, root)
	corner(ps, 22)
	local panel = new("Frame", { Name = "Panel", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(W, H), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, root)
	corner(panel, 22)
	stroke(panel, 4)
	local L = 26 -- the side margin
	local IW = W - L * 2 -- the inner width

	-- close, over the top-right corner
	local close = shadowed(panel, "TextButton", "Close", W - 6, 6, 44, 44, 12, 3, { BackgroundColor3 = RED, Text = "", AutoButtonColor = false, ZIndex = 3 })
	close.Parent.CloseShadow.ZIndex = 2
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = CLOSE_ICON, ZIndex = 4 }, close)

	-- header: the logo tile, then the title and a line under it
	local logo = shadowed(panel, "Frame", "Logo", L + 30, 54, 60, 60, 16, 3, { BackgroundColor3 = PINK })
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = LOGO, ScaleType = Enum.ScaleType.Fit }, logo)
	text(panel, "Title", { Position = UDim2.fromOffset(L + 76, 26), Size = UDim2.fromOffset(IW - 96, 30), FontFace = HEAD, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, Text = "Join the K-POPPED! fan club" })
	text(panel, "Body", { Position = UDim2.fromOffset(L + 76, 58), Size = UDim2.fromOffset(IW - 96, 20), FontFace = BODY_BOLD, TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "Where every code drops first" })

	-- the code teaser: says a code is waiting and when it ends, never the code itself
	local teaser = shadowed(panel, "Frame", "Teaser", W / 2, 96 + 32, IW, 64, 14, 3, { BackgroundColor3 = YELLOW })
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, Image = ICONS.Gift, ScaleType = Enum.ScaleType.Fit }, teaser)
	text(teaser, "Label", { Position = UDim2.fromOffset(64, 10), Size = UDim2.fromOffset(IW - 64 - 136, 16), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Text = "NEW CODE IN THE FAN CLUB" })
	text(teaser, "Reward", { Position = UDim2.fromOffset(64, 27), Size = UDim2.fromOffset(IW - 64 - 136, 24), TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = "A free photocard pack" })
	local hidden = new("TextLabel", { Name = "Hidden", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(116, 38), BackgroundColor3 = CREAM, BorderSizePixel = 0, FontFace = HEAD, TextSize = 24, TextColor3 = INK, Text = "\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}" }, teaser)
	corner(hidden, 10)
	stroke(hidden, 3)

	-- the four reasons to join, two by two
	local perks = new("Frame", { Name = "Perks", Position = UDim2.fromOffset(L, 176), Size = UDim2.fromOffset(IW, 150), BackgroundTransparency = 1 }, panel)
	local pw, ph = (IW - 10) / 2, 70
	for i, spec in PERKS do
		local col, row = (i - 1) % 2, (i - 1) // 2
		local perk = new("Frame", { Name = `Perk{i}`, Position = UDim2.fromOffset(col * (pw + 10), row * (ph + 10)), Size = UDim2.fromOffset(pw, ph), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, perks)
		corner(perk, 14)
		stroke(perk, 3)
		local tile = new("Frame", { Name = "Tile", Position = UDim2.fromOffset(10, 11), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, perk)
		corner(tile, 12)
		new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tile)
		new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = spec.Icon, ScaleType = Enum.ScaleType.Fit }, tile)
		text(perk, "Title", { Position = UDim2.fromOffset(68, 9), Size = UDim2.fromOffset(pw - 76, 20), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, Text = spec.Title })
		text(perk, "Body", { Position = UDim2.fromOffset(68, 29), Size = UDim2.fromOffset(pw - 78, 32), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = spec.Body })
	end

	-- how to join: a little game page with its Social links row highlighted, then where to look
	local how = new("Frame", { Name = "HowTo", Position = UDim2.fromOffset(L, 338), Size = UDim2.fromOffset(IW, 84), BackgroundColor3 = SAND, BorderSizePixel = 0 }, panel)
	corner(how, 14)
	stroke(how, 3)
	local page = new("Frame", { Name = "Page", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(96, 64), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, how)
	corner(page, 10)
	new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, page)
	local art = new("Frame", { Name = "Art", Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(84, 20), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, page)
	corner(art, 5)
	new("UIGradient", { Rotation = 20, Color = ColorSequence.new(C("B9A6FF"), C("FF9EC4")) }, art)
	for i, w in { 58, 42 } do
		local line = new("Frame", { Name = `Line{i}`, Position = UDim2.fromOffset(6, 22 + i * 7), Size = UDim2.fromOffset(w, 4), BackgroundColor3 = C("D8D2C2"), BorderSizePixel = 0 }, page)
		corner(line, 2)
	end
	local links = new("Frame", { Name = "Links", Position = UDim2.fromOffset(6, 44), Size = UDim2.fromOffset(84, 14), BackgroundColor3 = YELLOW, BorderSizePixel = 0 }, page)
	corner(links, 4)
	new("UIStroke", { Color = INK, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, links)
	local dot = new("Frame", { Name = "Dot", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = INK, BorderSizePixel = 0 }, links)
	corner(dot, 2)
	text(links, "Label", { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -16, 1, 0), TextSize = 8, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, Text = "Social links" })
	text(how, "Title", { Position = UDim2.fromOffset(122, 12), Size = UDim2.fromOffset(IW - 136, 20), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, Text = "How to join" })
	text(how, "Body", { Position = UDim2.fromOffset(122, 34), Size = UDim2.fromOffset(IW - 136, 40), FontFace = BODY_BOLD, TextSize = 13, TextColor3 = C("4A4560"), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, RichText = true, Text = "Open K-POPPED!'s game page and scroll down to <b>Social links</b>. Everything's in there." })

	-- the Fanclub claim: the gen pack (+ its ×3), the FANCLUB chip, what you get, CLAIM
	local claim = new("Frame", { Name = "Claim", Position = UDim2.fromOffset(L, 434), Size = UDim2.fromOffset(IW, 78), BackgroundColor3 = C("EFEAFF"), BorderSizePixel = 0 }, panel)
	corner(claim, 14)
	stroke(claim, 3)
	local pack = new("ImageLabel", { Name = "Pack", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(44, 39), Size = UDim2.fromOffset(58, 58), BackgroundTransparency = 1, Image = PACK_ICON, ScaleType = Enum.ScaleType.Fit, Rotation = -6 }, claim)
	local count = new("TextLabel", { Name = "Count", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(70, 62), Size = UDim2.fromOffset(36, 22), BackgroundColor3 = YELLOW, BorderSizePixel = 0, FontFace = HEAD, TextSize = 13, TextColor3 = INK, Text = "\u{00D7}3", ZIndex = 2 }, claim)
	corner(count, 11)
	new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, count)
	local chip = new("Frame", { Name = "Chip", Position = UDim2.fromOffset(88, 13), Size = UDim2.fromOffset(80, 22), BackgroundColor3 = C("B9A6FF"), BorderSizePixel = 0 }, claim)
	corner(chip, 8)
	new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, chip)
	text(chip, "Label", { Size = UDim2.fromScale(1, 1), FontFace = HEAD, TextSize = 11, TextColor3 = INK, TextWrapped = false, Text = "FANCLUB" })
	text(claim, "Reward", { Position = UDim2.fromOffset(176, 12), Size = UDim2.fromOffset(IW - 176 - 140, 24), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, Text = "title + 3 gen packs" })
	text(claim, "Sub", { Position = UDim2.fromOffset(88, 42), Size = UDim2.fromOffset(IW - 88 - 140, 28), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = C("4A4560"), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "Run /verify in the fan club, then claim. One time only." })
	shadowed(claim, "TextButton", "Button", IW - 12 - 60, 39, 120, 46, 12, 3, { BackgroundColor3 = C("A7E9B8"), FontFace = HEAD, TextSize = 15, TextColor3 = INK, Text = "CLAIM", AutoButtonColor = false })
	pack.ZIndex = 1

	root.Parent = frames
	return root
end

-- the HUD button: a copy of Invite (+ its shadow) one place to its left, with the Fan Club member card
function Build.HUDButton(hud: Instance)
	local buttons = hud.Buttons
	for _, n in { "Discord", "DiscordShadow" } do
		local old = buttons:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local invite, inviteShadow = buttons.Invite, buttons.InviteShadow
	local step = buttons.News.Position.X.Offset - invite.Position.X.Offset -- (the row's spacing)
	local b = invite:Clone()
	b.Name = "Discord"
	b.Position = invite.Position - UDim2.fromOffset(step, 0)
	b.Visible = false
	for _, child in b:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= "Icon" then
			child:Destroy() -- (Invite's claim badge)
		end
	end
	b.Icon.Image = LOGO
	b.Icon.ScaleType = Enum.ScaleType.Fit
	b.Parent = buttons
	local s = inviteShadow:Clone()
	s.Name = "DiscordShadow"
	s.Position = inviteShadow.Position - UDim2.fromOffset(step, 0)
	s.Visible = false
	s.Parent = buttons
	return b
end


-- the strip under Shop › Codes: Codes.Tip (+ TipShadow) with Tile.Icon, Label and Open (+ its
-- shadow). Codes grows to fit it; DiscordController fills it in for each player.
function Build.CodesTip(codes: Instance)
	for _, n in { "Tip", "TipShadow" } do
		local old = codes:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local face = codes:FindFirstChild("Face") :: Frame
	local w = face.Size.X.Offset
	local top = face.Position.Y.Offset + face.Size.Y.Offset + 12
	local h = 58
	local ts = new("Frame", { Name = "TipShadow", Position = UDim2.fromOffset(4, top + 4), Size = UDim2.fromOffset(w, h), BackgroundColor3 = INK, BorderSizePixel = 0 }, codes)
	corner(ts, 14)
	local tip = new("Frame", { Name = "Tip", Position = UDim2.fromOffset(0, top), Size = UDim2.fromOffset(w, h), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, codes)
	corner(tip, 14)
	stroke(tip, 3)
	local tile = new("Frame", { Name = "Tile", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, tip)
	corner(tile, 11)
	new("UIStroke", { Color = INK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, tile)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Image = LOGO, ScaleType = Enum.ScaleType.Fit }, tile)
	text(tip, "Label", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 62, 0.5, 0), Size = UDim2.fromOffset(w - 62 - 190, 24), TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Text = "New codes drop in our fan club first." })
	shadowed(tip, "TextButton", "Open", w - 12 - 80, h / 2, 160, 40, 11, 3, { BackgroundColor3 = LILAC, FontFace = HEAD, TextSize = 13, TextColor3 = INK, Text = "FAN CLUB", AutoButtonColor = false })
	local sz = codes.Size
	codes.Size = UDim2.new(sz.X.Scale, sz.X.Offset, 0, top + h + 6)
	return tip
end

return Build
