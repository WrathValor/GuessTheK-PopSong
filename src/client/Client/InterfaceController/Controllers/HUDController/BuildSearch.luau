--| HUD: the search pill
-- PLAY › FIND A RIVAL looks for a duel in the background (Engine/DuelService "Background search"),
-- and this pill says so at the top of the screen while you keep doing anything else. It sits in
-- Interface.Notify (always on top, over every screen), above the toast stack. Run once in Studio
-- Edit mode from the command bar, then save:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.HUDController.BuildSearch
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Apply(game.ReplicatedStorage.Assets.ClientGui.Interface.Notify); c:Destroy()
-- Safe to run again (it rebuilds Search). Makes Notify.Search (hidden):
--   Shadow · Face (white; mint once a rival's found) › Title ("FINDING A RIVAL…"), Detail ("0:12 ·
--   keep collecting, we'll call you"), Dots (Dot1–4: an Encore race's runners so far, hidden for
--   duels) · OpenShadow · Open (lilac, an Encore race's OPEN / GO / AGAIN; hidden for duels) ·
--   CancelShadow · Cancel (red, centre-anchored; white "STAY" while moving to a match) · Globe
--   (a blue globe left of the text once the search covers every server, Engine/GlobalQueue;
--   hidden until then)
-- HUDController/Search fills and wires it.

local Build = {}

local C = Color3.fromHex
local INK = C("1E1B2E")
local WHITE = C("FFFFFF")
local RED = C("FF5A4E")
local CREAM = C("FBF7F0")
local LILAC = C("B9A6FF")
local BLUE = C("9ED8F5")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local W, H = 480, 56
local CANCEL_W, CANCEL_H = 96, 36

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(parent: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

function Build.Apply(notify: Frame)
	local old = notify:FindFirstChild("Search")
	if old then
		old:Destroy()
	end
	local root = new("Frame", {
		Name = "Search",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(W + 6, H + 6),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
	}, notify)
	new("UIScale", { Name = "Pop" }, root)

	local shadow = new("Frame", {
		Name = "Shadow",
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
		ZIndex = 5,
	}, root)
	corner(shadow, 16)

	local face = new("Frame", {
		Name = "Face",
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 6,
	}, root)
	corner(face, 16)
	new("UIStroke", { Color = INK, Thickness = 3 }, face)

	new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.fromOffset(W - CANCEL_W - 40, 22),
		BackgroundTransparency = 1,
		FontFace = HEAD,
		TextSize = 17,
		TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "FINDING A RIVAL…",
		ZIndex = 7,
	}, face)
	new("TextLabel", {
		Name = "Detail",
		Position = UDim2.fromOffset(16, 30),
		Size = UDim2.fromOffset(W - CANCEL_W - 40, 18),
		BackgroundTransparency = 1,
		FontFace = BODY,
		TextSize = 14,
		TextColor3 = INK,
		TextTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0:12 · keep collecting, we'll call you",
		ZIndex = 7,
	}, face)

	-- an Encore race's runners so far (Search moves Detail right of them)
	local dots = new("Frame", {
		Name = "Dots",
		Position = UDim2.fromOffset(16, 31),
		Size = UDim2.fromOffset(84, 18),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 7,
	}, face)
	for i = 1, 4 do
		local d = new("Frame", {
			Name = "Dot" .. i,
			Position = UDim2.fromOffset((i - 1) * 21, 0),
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			ZIndex = 7,
		}, dots)
		corner(d, 9)
		new("UIStroke", { Color = INK, Thickness = 2.5 }, d)
	end

	-- global matchmaking (boards "134c"): Search moves the text right of it while it shows
	local globe = new("Frame", {
		Name = "Globe",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(14, H / 2),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = BLUE,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 7,
	}, face)
	corner(globe, 14)
	new("UIStroke", { Color = INK, Thickness = 2.5 }, globe)
	new("Frame", { Name = "Lat", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = INK, BorderSizePixel = 0, ZIndex = 8 }, globe)
	local lon = new("Frame", { Name = "Lon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 12, 1, 0), BackgroundTransparency = 1, ZIndex = 8 }, globe)
	corner(lon, 6)
	new("UIStroke", { Color = INK, Thickness = 2 }, lon)

	local cx, cy = W - 12 - CANCEL_W / 2, H / 2
	local ox = cx - CANCEL_W / 2 - 12 - CANCEL_W / 2
	local openShadow = new("Frame", {
		Name = "OpenShadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(ox + 3, cy + 3),
		Size = UDim2.fromOffset(CANCEL_W, CANCEL_H),
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 7,
	}, face)
	corner(openShadow, 10)
	local open = new("TextButton", {
		Name = "Open",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(ox, cy),
		Size = UDim2.fromOffset(CANCEL_W, CANCEL_H),
		BackgroundColor3 = LILAC,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = HEAD,
		TextSize = 15,
		TextColor3 = INK,
		Text = "OPEN",
		Visible = false,
		ZIndex = 8,
	}, face)
	corner(open, 10)
	new("UIStroke", { Color = INK, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, open)

	local cancelShadow = new("Frame", {
		Name = "CancelShadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx + 3, cy + 3),
		Size = UDim2.fromOffset(CANCEL_W, CANCEL_H),
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
		ZIndex = 7,
	}, face)
	corner(cancelShadow, 10)
	local cancel = new("TextButton", {
		Name = "Cancel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(CANCEL_W, CANCEL_H),
		BackgroundColor3 = RED,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		FontFace = HEAD,
		TextSize = 15,
		TextColor3 = CREAM,
		Text = "CANCEL",
		ZIndex = 8,
	}, face)
	corner(cancel, 10)
	new("UIStroke", { Color = INK, Thickness = 2.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, cancel)
	return root
end

return Build
