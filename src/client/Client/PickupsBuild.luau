--| Pickups builder
-- Builds the street pickup pieces (design board "125 · Street pickups") that Client/Pickups clones:
--   ReplicatedStorage.Assets.Pickups.<Kind> (Coins, Points, Card, Ticket, Pack): a Model whose
--     PrimaryPart Body is an invisible card-thin part with the kind's icon on both faces (just
--     the icon, no disc); rare ones get a brighter, wider Glow
--     PointLight. It spins and bobs; Shadow sits on the ground under it.
--   ReplicatedStorage.Assets.Pickups.Pop: a BillboardGui with Label ("+25"), floated up on a grab
-- Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("PickupsBuild", true)
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Build(); c:Destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local CardUpConstants = require(ReplicatedStorage.Constants.CardUpConstants)

local C = Color3.fromHex
local INK = C("1E1B2E")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

local KINDS = {
	{ "Coins", "FFD23F", Currencies.Coins.Icon, false, 2.6 },
	{ "Points", "B9A6FF", CardUpConstants.POINTS_ICON, false, 2.8 },
	{ "Card", "A7E9B8", "rbxassetid://117698097103164", false, 2.8 }, -- (the HUD's binder icon)
	{ "Ticket", "FFE07A", Currencies.Tickets.Icon, true, 3.2 },
	{ "Pack", "FF9EC4", Currencies.GenPacks.Icon, true, 3.6 },
}

local Build = {}

local function part(parent: Instance, name: string, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

function Build.Build()
	local assets = ReplicatedStorage.Assets
	local old = assets:FindFirstChild("Pickups")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Pickups"

	for _, k in KINDS do
		local name, colour, icon, rare, size = k[1], C(k[2]), k[3], k[4], k[5]
		local model = Instance.new("Model")
		model.Name = name
		-- just the icon: an invisible card-thin part with the icon on both faces (it spins, so
		-- you see it from every side; no disc around it)
		local body = part(model, "Body", { Size = Vector3.new(size, size, 0.05), Transparency = 1 })
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 60
			gui.LightInfluence = 0
			gui.Brightness = 1.2
			gui.Parent = body
			local img = Instance.new("ImageLabel")
			img.Name = "Icon"
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.Image = icon
			img.Parent = gui
		end
		local light = Instance.new("PointLight")
		light.Name = "Glow"
		light.Color = colour
		light.Range = if rare then 14 else 6
		light.Brightness = if rare then 2.2 else 0.8
		light.Shadows = false
		light.Parent = body
		part(model, "Shadow", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, size * 0.8, size * 0.8), CFrame = CFrame.new(0, -2.15, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.new(0, 0, 0), Material = Enum.Material.SmoothPlastic, Transparency = 0.6 })
		model.PrimaryPart = body
		model:SetAttribute("Rare", rare)
		model.Parent = folder
	end

	-- the "+25" that floats up on a grab
	local pop = Instance.new("BillboardGui")
	pop.Name = "Pop"
	pop.Size = UDim2.fromOffset(260, 44)
	pop.AlwaysOnTop = true
	pop.LightInfluence = 0
	pop.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = HEAD
	label.TextSize = 26
	label.TextColor3 = C("FFE07A")
	label.Text = "+25"
	label.Parent = pop
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 3
	stroke.Parent = label
	pop.Parent = folder

	folder.Parent = assets
	return folder
end

return Build
