--| Waypoints UI builder
-- Builds the street waypoint pieces (design board "124 · Street waypoints") that Client/Waypoints
-- clones and fills:
--   ReplicatedStorage.Assets.Waypoint   a BillboardGui (always on top): Pin (a TextButton, the
--     tap target) holding Fit (UIScale), Shadow + Icon (the shop's round sign art), and Tag (the
--     pill: Label, Dist)
--   ReplicatedStorage.Assets.ClientGui.Warp   a ScreenGui over everything for the hop: Fade (ink,
--     full screen) with Icon and Label (the place's name)
-- Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("WaypointsBuild", true)
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Build(); c:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local Build = {}

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(p: Instance, r: UDim)
	new("UICorner", { CornerRadius = r }, p)
end

function Build.Build()
	local assets = ReplicatedStorage.Assets
	for _, old in { assets:FindFirstChild("Waypoint"), assets.ClientGui:FindFirstChild("Warp") } do
		if old then
			old:Destroy()
		end
	end

	-- the waypoint
	local gui = new("BillboardGui", {
		Name = "Waypoint",
		Size = UDim2.fromOffset(190, 108),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 1000,
		ResetOnSpawn = false,
		Active = true,
		ClipsDescendants = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, assets)
	local pin = new("TextButton", { Name = "Pin", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(190, 108), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, gui)
	pin:SetAttribute("NoButtonScale", true)
	new("UIScale", { Name = "Fit" }, pin)
	local shadow = new("Frame", { Name = "Shadow", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 3, 0, 3), Size = UDim2.fromOffset(64, 64), BackgroundColor3 = INK, BackgroundTransparency = 0.15, BorderSizePixel = 0 }, pin)
	corner(shadow, UDim.new(0.5, 0))
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromOffset(64, 64), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "rbxassetid://97525249665278", ZIndex = 2 }, pin)
	local pill = new("Frame", { Name = "Tag", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 72), Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = CREAM, ZIndex = 2 }, pin)
	corner(pill, UDim.new(0, 10))
	new("UIStroke", { Color = INK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pill)
	new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, pill)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, pill)
	new("TextLabel", { Name = "Label", LayoutOrder = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 28), BackgroundTransparency = 1, FontFace = HEAD, TextSize = 13, TextColor3 = INK, Text = "TRADE-IN · MARTIN", ZIndex = 2 }, pill)
	new("TextLabel", { Name = "Dist", LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 28), BackgroundTransparency = 1, FontFace = BODY, TextSize = 13, TextColor3 = INK, TextTransparency = 0.45, Text = "31m", ZIndex = 2 }, pill)

	-- the hop's fade
	local warp = new("ScreenGui", { Name = "Warp", DisplayOrder = 60, IgnoreGuiInset = true, ResetOnSpawn = false, Enabled = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, assets.ClientGui)
	local fade = new("Frame", { Name = "Fade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false }, warp)
	new("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.5, -6), Size = UDim2.fromOffset(84, 84), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ImageTransparency = 1, Image = "" }, fade)
	new("TextLabel", { Name = "Label", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(600, 30), BackgroundTransparency = 1, FontFace = HEAD, TextSize = 24, TextColor3 = CREAM, TextTransparency = 1, Text = "Trade-in" }, fade)
	return gui
end

return Build
