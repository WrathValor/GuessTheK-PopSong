--| Flex card builder
-- Builds ReplicatedStorage.Assets.FlexCard (design board "96 · Flex"): one photocard as a thin
-- 3D part, which FlexController clones on every player's back on the street. Run once in Studio
-- Edit mode (an existing one is replaced), then save the place:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("FlexController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Build(game.ReplicatedStorage.Assets); c:Destroy()
-- FlexCard (Part, Build.SIZE studs, ink edges) › Face (SurfaceGui on Front) and BackFace
-- (SurfaceGui on Back), each › Card (Modules/UI/Photocard at Build.PX): the same card on both
-- sides, so it reads from in front of the player and from behind.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)

local Build = {}
Build.SIZE = Vector3.new(1.3, 1.77, 0.06) -- studs (the photocard's 120 × 163 shape)
Build.PX = Vector2.new(240, 326) -- the face's canvas

function Build.Build(assets: Instance)
	for _, n in { "FlexCard", "FlexCards" } do -- (FlexCards: the old billboard version)
		local old = assets:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local part = Instance.new("Part")
	part.Name = "FlexCard"
	part.Size = Build.SIZE
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true -- (taps are a raycast against these)
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromHex("1E1B2E")
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for name, face in { Face = Enum.NormalId.Front, BackFace = Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Build.PX
		gui.LightInfluence = 0.3
		gui.MaxDistance = 90
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		gui.Parent = part
		local card = Photocard.Build(gui, "Card", Build.PX.X - 8, Build.PX.Y - 8)
		card.Position = UDim2.fromOffset(2, 2)
	end
	part.Parent = assets
	return part
end

return Build
