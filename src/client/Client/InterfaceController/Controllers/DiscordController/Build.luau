--| Discord UI builder
-- Builds the Discord window, Interface.Frames.Discord, from design board "80 · HUD · Discord
-- button + join window", and the HUD's Discord button. Run once in Studio Edit mode (an existing
-- one is replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.DiscordController.Build
--   local c = m:Clone(); c.Parent = m.Parent; local B = require(c)
--   B.Build(game.StarterGui.Interface.Frames); B.HUDButton(game.StarterGui.Interface.HUD); c:Destroy()
-- The window: a scrim and a cream Panel with Close, Logo (Icon), Title, Body, Label ("INVITE
-- LINK"), Link (a read-only TextBox with the invite) + Select, Hint, Note. DiscordController
-- finds everything by name.
-- The button: HUD.Buttons.Discord (+ DiscordShadow), a copy of Invite one place to its left
-- with the Discord logo. Hidden until PolicyService says the player may see Discord links.

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local RED = C("FF5A4E")
local LILAC = C("C9CCFF")
local MUTED = C("6B6480")
local SOFT = C("8B8499")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local LOGO = "rbxassetid://95874560889007" -- the Discord logo (assets/ui/HUD/Discord.png)
local CLOSE_ICON = "rbxassetid://118345756178429"
local INVITE = "discord.gg/yRdenDgUXJ" -- (DiscordController sets it from its own INVITE too)

local Build = {}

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

	local W, H = 460, 404
	local x, y = 640 - W / 2, 360 - H / 2
	local ps = new("Frame", { Name = "PanelShadow", Position = UDim2.fromOffset(x + 6, y + 6), Size = UDim2.fromOffset(W, H), BackgroundColor3 = INK, BorderSizePixel = 0 }, root)
	corner(ps, 22)
	local panel = new("Frame", { Name = "Panel", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(W, H), BackgroundColor3 = CREAM, BorderSizePixel = 0 }, root)
	corner(panel, 22)
	stroke(panel, 4)

	-- close, over the top-right corner
	local close = shadowed(panel, "TextButton", "Close", W - 6, 6, 44, 44, 12, 3, { BackgroundColor3 = RED, Text = "", AutoButtonColor = false, ZIndex = 3 })
	close.Parent.CloseShadow.ZIndex = 2
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, Image = CLOSE_ICON, ZIndex = 4 }, close)

	-- the logo tile
	local logo = shadowed(panel, "Frame", "Logo", W / 2, 70, 84, 84, 22, 4, { BackgroundColor3 = WHITE })
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 1, Image = LOGO, ScaleType = Enum.ScaleType.Fit }, logo)

	text(panel, "Title", { Position = UDim2.fromOffset(20, 124), Size = UDim2.fromOffset(W - 40, 36), FontFace = HEAD, TextSize = 26, Text = "Join our Discord" })
	text(panel, "Body", { Position = UDim2.fromOffset(36, 162), Size = UDim2.fromOffset(W - 72, 42), FontFace = BODY_BOLD, TextSize = 15, TextColor3 = MUTED, Text = "Hang out with other fans, vote on what comes next and hear about updates first." })

	-- the invite: a read-only box (tap selects it all) + Select
	text(panel, "Label", { Position = UDim2.fromOffset(28, 216), Size = UDim2.fromOffset(200, 16), TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "INVITE LINK" })
	local selW = 112
	local boxW = W - 56 - 10 - selW
	local link = new("TextBox", {
		Name = "Link",
		Position = UDim2.fromOffset(28, 238),
		Size = UDim2.fromOffset(boxW, 48),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		FontFace = BODY,
		TextSize = 18,
		TextColor3 = INK,
		Text = INVITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		-- (editable so the selection shows and copies everywhere; DiscordController puts the
		-- link back if anything is typed)
		TextEditable = true,
		ClipsDescendants = true,
	}, panel)
	corner(link, 12)
	stroke(link, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 10) }, link)
	shadowed(panel, "TextButton", "Select", 28 + boxW + 10 + selW / 2, 262, selW, 48, 12, 3, { BackgroundColor3 = LILAC, FontFace = HEAD, TextSize = 14, TextColor3 = INK, Text = "SELECT", AutoButtonColor = false })
	text(panel, "Hint", { Position = UDim2.fromOffset(28, 296), Size = UDim2.fromOffset(W - 56, 38), FontFace = BODY_BOLD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Text = "Tap the link to select it, then copy it (Ctrl+C, or Copy on your phone)." })
	text(panel, "Note", { Position = UDim2.fromOffset(28, H - 52), Size = UDim2.fromOffset(W - 56, 34), FontFace = BODY_BOLD, TextSize = 12, TextColor3 = SOFT, Text = "For players 13 and over. Discord is a separate app with its own rules." })

	root.Parent = frames
	return root
end

-- the HUD button: a copy of Invite (+ its shadow) one place to its left, with the Discord logo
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

return Build
