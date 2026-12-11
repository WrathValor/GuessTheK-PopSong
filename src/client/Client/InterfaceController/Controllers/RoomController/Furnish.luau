--| Fan room furniture, drawn
-- Puts a room's pieces into a pod on this client (design board "116 · Fan room v2"): a clone of
-- ReplicatedStorage.Assets.FanRoom.Furniture.<Id> (RoomController/World) at its place in the
-- room (Modules/RoomLayout), the cards on its spots (FlexCards, item.Cards: x, y, z, scale, face
-- −Z), its LIGHT as attributes (LightC / LightX / LightO: RoomController/Style shines it) and,
-- on the trophy shelf, the trophies the owner has (RoomConstants.TROPHIES). Used by
-- RoomController (every room) and DecorateController (yours, while you move things about).
--   Furnish.Piece(e, roomCFrame, owner, ctx?) → Model (not parented); ctx: RoomLayout.Context.
--                                      Its paint (e.P: Main / Trim / Details colours) is applied
--   Furnish.Trophies(owner) → earned, next (see RoomController)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local RoomConstants = require(ReplicatedStorage.Constants.RoomConstants)
local RoomLayout = require(ReplicatedStorage.Modules.RoomLayout)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)

local C = Color3.fromHex
local TROPHY_TURN = CFrame.Angles(0, math.pi, 0) -- (a trophy's label is on its +Z side)

local Furnish = {}

-- the shelf: each kind's best tier reached, then the nearest one to go for
function Furnish.Trophies(owner: Instance): ({ { Label: string, Colour: string } }, { Label: string, Colour: string }?)
	local earned, best, bestRatio = {}, nil, -1
	for _, t in RoomConstants.TROPHIES do
		local value = tonumber(owner:GetAttribute(t.Attribute)) or 0
		local reached, nextTier = nil, nil
		for _, tier in t.Tiers do
			if value >= tier then
				reached = tier
			elseif not nextTier then
				nextTier = tier
			end
		end
		local function label(n: number): string
			return if n == 1 and t.One then t.One else string.format(t.Label, n)
		end
		if reached then
			table.insert(earned, { Label = label(reached), Colour = t.Colour })
		end
		if nextTier then
			local ratio = value / nextTier
			if ratio > bestRatio then
				best, bestRatio = { Label = label(nextTier), Colour = t.Colour }, ratio
			end
		end
	end
	return earned, best
end

local function addCards(model: Model, item, at: CFrame, cards: { string })
	local flex = ReplicatedStorage.Assets:FindFirstChild("FlexCard")
	if not flex then
		return
	end
	for i, spot in item.Cards do
		local id = cards[i]
		if not id or id == "" then
			continue
		end
		local card = flex:Clone()
		card.Name = "Card" .. i
		card.Anchored = true
		card.CanCollide = false
		card.CanQuery = false
		card.CastShadow = false
		card.Size *= spot[4]
		card.CFrame = at * CFrame.new(spot[1], spot[2], spot[3])
		Photocard.Paint(card.Face.Card, id, 1)
		Photocard.Paint(card.BackFace.Card, id, 1)
		card:SetAttribute("Card", id)
		card.Parent = model
	end
end

local function addTrophies(model: Model, item, at: CFrame, owner: Instance)
	local template = ReplicatedStorage.Assets.FanRoom:FindFirstChild("Trophy")
	if not template then
		return
	end
	local earned, nextOne = Furnish.Trophies(owner)
	local spots = item.Trophies
	local shown = math.min(#earned, #spots - (if nextOne then 1 else 0))
	local function place(i: number, t, ghost: boolean)
		local spot = spots[i]
		local m = template:Clone()
		m.Cup.Color = C(t.Colour)
		local text = m.Label.Gui.Text
		text.Text = if ghost then "NEXT: " .. t.Label else t.Label
		if ghost then
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p.Name ~= "Label" then
					p.Transparency = 0.7
				end
			end
			text.TextTransparency = 0.35
		end
		-- (the model's pivot is its Base's middle: lift it by half the Base)
		m:PivotTo(at * CFrame.new(spot[1], spot[2] + m.Base.Size.Y / 2, spot[3]) * TROPHY_TURN)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
				p.CanQuery = false
			end
		end
		m.Parent = model
	end
	for i = 1, shown do
		place(i, earned[i], false)
	end
	if nextOne then
		place(shown + 1, nextOne, true)
	end
end

function Furnish.Piece(e, roomCFrame: CFrame, owner: Instance?, ctx: any?): Model?
	local item = FurnitureConstants.ITEMS[e.I]
	local folder = ReplicatedStorage.Assets.FanRoom:FindFirstChild("Furniture")
	local template = item and folder and folder:FindFirstChild(e.I)
	if not template then
		return nil
	end
	local model = template:Clone()
	for slot, hex in e.P or {} do
		for _, p in model:GetChildren() do
			if p.Name == slot and p:IsA("BasePart") then
				p.Color = C(hex)
			end
		end
	end
	-- its LIGHT (board 121): how it shines is worked out with the room's lights (Style.Lamps)
	if e.L then
		model:SetAttribute("LightC", e.L.C)
		model:SetAttribute("LightX", e.L.X)
		model:SetAttribute("LightO", e.L.O)
	end
	local at = roomCFrame * RoomLayout.CFrame(e, ctx)
	model:PivotTo(at)
	if item.Cards and e.C then
		addCards(model, item, at, e.C)
	end
	if item.Trophies and owner then
		addTrophies(model, item, at, owner)
	end
	return model
end

return Furnish
