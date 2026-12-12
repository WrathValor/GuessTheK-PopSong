--| DecorateController ("Decorate")
-- Decorate mode for your fan room (Interface.Frames.Decorate, built by ./Build; design board
-- "116 · Fan room v2", B; layout: board 118 "Fan room editor layout v2"). Opened by EDIT ROOM on the room bar (RoomController) or DECORATE on
-- the Rooms screen (RoomsController): it takes you into your room first if you're not there.
--   • the camera lifts to an angled top-down view of the room (hold the right mouse button and
--     drag to turn it smoothly, or TURN / Q / E for quarter turns, scroll / pinch to zoom); the
--     ceiling and the wall nearest you hide
--   • the catalog, the drawer on the left (FurnitureConstants: categories, search, Shop / Owned): tap a piece to put it
--     in the room (the first free spot near the middle, or on a wall), then drag it about. It
--     snaps to the GRID; green fits, red doesn't (Modules/RoomLayout)
--   • the mini toolbar floats over the picked piece (it follows it): ROTATE (R), CARDS (the card
--     picker: RoomCaseController), PAINT, COPY (the same piece and paint, no cards, beside it),
--     STORE (Delete). Tap the floor to put it down. UNDO / REDO (Ctrl+Z / Ctrl+Y)
--   • ceiling lights and LED pieces are furniture (board 121: the Ceiling and LEDs categories):
--     ceiling lights drag about up at the ceiling, LEDs along the walls (ROTATE stands one on
--     end). Lamps, ceiling lights and LEDs get LIGHT in place of CARDS: the light panel (on /
--     off, a colour or RAINBOW, an effect: FurnitureConstants.LIGHT), free, saved with the piece
--   • PAINT (board 116): the paint panel takes the catalog's place: MAIN / TRIM / DETAILS (the
--     parts the piece has), 24 swatches (FurnitureConstants.PAINT), or any colour on the two bars;
--     RESET PART, DONE. Free; saved with the piece (Modules/RoomLayout P)
--   • ShowPieces(ids): the catalog shows just these until a category, SHOP / OWNED or the search is
--     used (the tutorial's free pieces: TutorialController/Flow)
--   • SAVE · cost: pieces you don't own yet are bought on save, all at once (RoomRemote
--     "SaveLayout", Engine/RoomService). When it costs coins SAVE first shows what you buy
--     (SaveAsk: each piece and Build option, the total; PAY & SAVE / BACK). CANCEL puts the
--     room back as it was
--   • the BUILD tab (board 117, Constants/BuildConstants): floor, walls (all, or one: tap it or
--     BACK / LEFT / RIGHT), ceiling, window, the view, lights (board "120 · Fan room · lights &
--     LEDs": the mood tiles, CEILING LIGHTS on / off, the DIMMER, LAMP GLOW); tapping a tile tries
--     it on the room at once (RoomController/Style) and anything not owned adds to SAVE. Size:
--     a bigger room, bought at once (RoomRemote "BuySize"); the room is rebuilt and this
--     carries on in it
-- While it's open your room is drawn here (RoomController:SetHidden), your character is hidden
-- and can't walk, and the HUD is away (Exclusive).
-- -------------------------------- Services -------------------------------- --
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)
local RoomLayout = require(ReplicatedStorage.Modules.RoomLayout)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local Furnish = require(script.Parent.RoomController.Furnish)
local Style = require(script.Parent.RoomController.Style)

local RoomRemote = Bridgenet.ReferenceBridge("RoomRemote")

-- --------------------------------- Tables --------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local ITEMS = FurnitureConstants.ITEMS
local C = Color3.fromHex
local WHITE = C("FFFFFF")
local INK = C("1E1B2E")
local YELLOW = C("FFE07A")
local LILAC = C("B9A6FF")
local CREAM = C("FBF7F0")
local MINT = C("A7E9B8")
local GREY = C("EDE6D8")
local GOOD = C("5BE08A")
local BAD = C("FF5A4E")
local TILE_TINT = { Cards = "FFE3F0", ["K-pop"] = "EDE4FF", Seating = "E4F7EA", Beds = "DCEBFF", Tables = "FFF1B8", Storage = "F3EEE0", Lighting = "FFF1B8", Ceiling = "FFF1B8", LEDs = "EDE4FF", Plants = "E4F7EA", Rugs = "FFE3F0", Decor = "EDE4FF" }
local PITCH = math.rad(52) -- the camera's angle down
local ZOOM_MIN, ZOOM_MAX = 22, 58
local TURN_RATE = 0.006 -- radians a pixel, turning with the right mouse button
local UNDO_MAX = 60
-- where the room sits on the 1280 × 720 canvas: across, the middle of the space between the
-- drawer (ends at 436) and the coins / UNDO / SAVE column (starts at 1040); down, between
-- UNDO · REDO · TURN and SAVE. The room's drawn outline is centred there, and the tabs sit
-- over it. The room's space (for the piece toolbar) is x 452–1264 on the canvas; on a wider
-- screen it all moves with the edges (_pin)
local ROOM_AT = Vector2.new(738, 402)
local ROOM_L, ROOM_R = 452, 1264
-- what a Build option is called on the receipt
local KIND = { Floor = "Floor", Wall = "Wallpaper", Ceiling = "Ceiling", Window = "Window", View = "View", Light = "Lights" }
local LIGHT = FurnitureConstants.LIGHT
-- the parts of each side of the room that hide while the camera is on that side
local SIDES = {
	F = { "FrontWall", "Front", "Door" },
	B = { "BackWall", "Back" },
	L = { "WallL", "Left" },
	R = { "Right", "Windows" }, -- (the right wall is in each window's parts: Windows.<style>)
}

local Decorate = {}
Decorate.__index = Decorate

function Decorate.new()
	local self = setmetatable({}, Decorate)
	self.Name = "Decorate"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._janitor = Janitor.new()
	self._session = nil :: any -- (open: the room being edited)
	self._category = FurnitureConstants.CATEGORIES[1]
	self._ownedOnly = false
	self._only = nil :: { string }? -- (ShowPieces: the catalog shows just these)
	self._slot = "Floor" -- (Build tab: which category)
	self._wallSel = "All" -- (which walls a wall tile paints)
	self._paintSlot = "Main" -- (Paint: which part)
	self._btiles = {}
	return (self :: any) :: UITypes.Controller
end

local function fmt(n: number): string
	local s = tostring(math.floor(n))
	while true do
		local k
		s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			return s
		end
	end
end

local function copyList(list: { any }): { any }
	local out = {}
	for i, e in list do
		local c = table.clone(e)
		if e.C then
			c.C = table.clone(e.C)
		end
		if e.P then
			c.P = table.clone(e.P)
		end
		if e.L then
			c.L = table.clone(e.L)
		end
		out[i] = c
	end
	return out
end

local function copyStyle(st)
	local c = table.clone(st)
	c.W = table.clone(st.W)
	return c
end

-- the parts of a piece Paint can recolour
local function paintSlots(e): { string }
	local item = ITEMS[e.I]
	local out = {}
	for _, slot in RoomLayout.PAINT_SLOTS do
		if item and item.Parts[slot] then
			table.insert(out, slot)
		end
	end
	return out
end

-- a part's colour now (its paint, or as it comes)
local function partColour(e, slot: string): string
	if e.P and e.P[slot] then
		return e.P[slot]
	end
	local spec = ITEMS[e.I].Parts[slot]
	return if spec then string.upper(spec[2]) else "FFFFFF"
end

local function hexOf(c: Color3): string
	return string.upper(c:ToHex())
end

-- what undo / redo keep: the pieces and the room's style
local function snapshot(s)
	return { List = copyList(s.List), Style = copyStyle(s.Style) }
end

-- the furniture + Build options you own
local function ownedPieces(): { [string]: number }
	local out = {}
	local ok, map = pcall(PlayerData.Inventory.RoomOwned.Get)
	if ok and type(map) == "table" then
		for id, n in pairs(map) do -- (a proxy: pairs, not indexing)
			if type(n) == "number" then
				out[id] = n
			end
		end
	end
	return out
end

local setLocalFn: (Instance, boolean) -> ()

-- your fan room's pod
local function myPod(): Model?
	local folder = workspace:FindFirstChild("FanRooms")
	return folder and folder:FindFirstChild(tostring(LOCAL_PLAYER.UserId)) :: Model?
end

-- [[ Drawing ]]

function Decorate:_drawPiece(e)
	local s = self._session
	local old = s.Models[e]
	if old then
		old:Destroy()
	end
	local model = Furnish.Piece(e, s.Origin, s.Pod, s.Ctx)
	if not model then
		return
	end
	-- (pieces don't block the camera's rays or your drags)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Hit" then
			p.CanQuery = false
		end
	end
	model.Parent = s.Pod:FindFirstChild("Furniture") or s.Pod
	s.Models[e] = model
	if s.Picked == e then
		self:_mark()
	end
end

function Decorate:_drawAll()
	local s = self._session
	for _, m in s.Models do
		m:Destroy()
	end
	s.Models = {}
	for _, e in s.List do
		self:_drawPiece(e)
	end
	self:_mark()
end

-- the picked piece glows green (fits) or red (doesn't)
function Decorate:_mark()
	local s = self._session
	if s.Glow then
		s.Glow:Destroy()
		s.Glow = nil
	end
	local e = s.Picked
	local model = e and s.Models[e]
	if model then
		local ok = RoomLayout.Fits(e, s.List, s.Ctx)
		local h = Instance.new("Highlight")
		h.FillColor = if ok then GOOD else BAD
		h.OutlineColor = if ok then GOOD else BAD
		h.FillTransparency = if s.Painting or s.Lighting then 1 else 0.72 -- (painting / LIGHT: just the outline, so the colour shows)
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.Adornee = model
		h.Parent = model
		s.Glow = h
	end
	self:_paintTool()
	self:_paintSave()
	if s.Painting or s.Lighting then
		self:_showPaint()
	end
end

-- [[ Undo ]]

function Decorate:_remember()
	local s = self._session
	table.insert(s.Undo, snapshot(s))
	if #s.Undo > UNDO_MAX then
		table.remove(s.Undo, 1)
	end
	table.clear(s.Redo)
	self:_paintUndo()
end

function Decorate:_restore(snap)
	local s = self._session
	-- (the picked piece stays picked, and painted, if it's still there)
	local at = s.Picked and table.find(s.List, s.Picked)
	local painting = s.Painting ~= nil and s.Painting == s.Picked
	local lighting = s.Lighting ~= nil and s.Lighting == s.Picked
	s.List = snap.List
	s.Style = snap.Style
	s.Ctx = RoomLayout.Context(s.Size, s.Style.N)
	local again = at and s.List[at]
	s.Picked = if again and again.I == s.Picked.I then again else nil
	s.Painting = if painting then s.Picked else nil
	s.Lighting = if lighting then s.Picked else nil
	self:_dress()
	self:_drawAll()
	self:_paintCatalog()
	self:_paintBuild()
	self:_paintUndo()
end

function Decorate:_undo()
	local s = self._session
	if #s.Undo == 0 then
		return
	end
	Sounds.Play("Click")
	table.insert(s.Redo, snapshot(s))
	self:_restore(table.remove(s.Undo) :: any)
end

function Decorate:_redo()
	local s = self._session
	if #s.Redo == 0 then
		return
	end
	Sounds.Play("Click")
	table.insert(s.Undo, snapshot(s))
	self:_restore(table.remove(s.Redo) :: any)
end

-- [[ Painting the UI ]]

function Decorate:_paintUndo()
	local s = self._session
	local f = self._frame
	f.Undo.BackgroundColor3 = if #s.Undo > 0 then WHITE else GREY
	f.Redo.BackgroundColor3 = if #s.Redo > 0 then WHITE else GREY
end

function Decorate:_paintTool()
	local s = self._session
	local tool = self._frame.Tool
	local e = s.Picked
	tool.Visible = e ~= nil
	self._frame.ToolShadow.Visible = e ~= nil
	self._frame.ToolTail.Visible = e ~= nil
	if not e then
		return
	end
	tool.Copy.BackgroundColor3 = if #s.List < s.Ctx.Max then WHITE else GREY
	local item = ITEMS[e.I]
	tool.PieceName.Text = item.Name
	local n = if item.Cards then #item.Cards else 0
	local filled = 0
	for _, id in e.C or {} do
		if id ~= "" then
			filled += 1
		end
	end
	local ok, why = RoomLayout.Fits(e, s.List, s.Ctx)
	if not ok then
		tool.Sub.Text = why or "Doesn't fit"
	elseif n > 0 then
		tool.Sub.Text = `{filled} / {n} {if n == 1 then "card" else "cards"} · CARDS to pick`
	elseif item.Trophies then
		tool.Sub.Text = "Fills itself with your trophies"
	else
		tool.Sub.Text = if item.Led then "LED · ROTATE stands it on end" elseif item.Ceiling then "On the ceiling · drag to move it" elseif item.Lamp then "LIGHT: on / off, colour, effect" elseif e.W then "On the wall · drag along it" else "Drag to move it"
	end
	tool.Sub.TextColor3 = if ok then C("6B6480") else BAD
	local turns = e.W == nil or item.Turn == true
	tool.Rotate.BackgroundColor3 = if turns then WHITE else GREY
	tool.Rotate.Active = turns
	-- (pieces that light up have LIGHT where CARDS goes)
	if item.Lamp then
		tool.Cards.Text = "LIGHT"
		tool.Cards.BackgroundColor3 = if s.Lighting == e then YELLOW else C("FFE07A")
		tool.Cards.Active = true
	else
		tool.Cards.Text = "CARDS"
		tool.Cards.BackgroundColor3 = if n > 0 then C("FF9EC4") else GREY
		tool.Cards.Active = n > 0
	end
	local paintable = #paintSlots(e) > 0
	tool.Paint.BackgroundColor3 = if s.Painting == e then YELLOW elseif paintable then LILAC else GREY
	tool.Paint.Active = paintable
end

-- the mini toolbar sits just over the picked piece (kept inside the room's side of the screen)
function Decorate:_placeTool()
	local s = self._session
	local f = self._frame
	local e = s.Picked
	local model = e and s.Models[e]
	if not (model and f.Tool.Visible) then
		return
	end
	local scale = f.AbsoluteSize.X / 1280
	if scale <= 0 then
		return
	end
	local cf, size = model:GetBoundingBox()
	local camera = workspace.CurrentCamera
	local inset = GuiService:GetGuiInset() + f.AbsolutePosition
	local function onCanvas(p: Vector3): Vector2
		local vp = camera:WorldToViewportPoint(p)
		return (Vector2.new(vp.X, vp.Y) - inset) / scale
	end
	local top = onCanvas(cf.Position + Vector3.new(0, size.Y / 2, 0))
	local half = f.Tool.Size.X.Offset / 2
	local th = f.Tool.Size.Y.Offset
	local pinL, pinR = self._pinL or 0, self._pinR or 0
	local x = math.clamp(top.X, ROOM_L + pinL + half, ROOM_R + pinR - half)
	-- over the piece; under it when there's no room above (a piece at the back of the room).
	-- It stays under the tabs, and under UNDO · REDO · TURN when it reaches over to them.
	local minTop = if x + half > 1032 + pinR then 158 else 108
	local below = top.Y - 18 - th < minTop
	local y, tailY
	if below then
		local bottom = onCanvas(cf.Position - Vector3.new(0, size.Y / 2, 0))
		y = math.clamp(bottom.Y + 18, minTop, 630 - th)
		tailY = y - 1
	else
		y = math.min(top.Y - 18, 630)
		tailY = y + 1
	end
	local anchor = Vector2.new(0.5, if below then 0 else 1)
	f.Tool.AnchorPoint = anchor
	f.ToolShadow.AnchorPoint = anchor
	f.Tool.Position = UDim2.fromOffset(x, y)
	f.ToolShadow.Position = UDim2.fromOffset(x + 4, y + 4)
	f.ToolTail.Position = UDim2.fromOffset(math.clamp(top.X, x - half + 24, x + half - 24), tailY)
end

function Decorate:_cost(): number
	local s = self._session
	return (RoomLayout.Cost(s.List, s.Owned)) + (RoomLayout.StyleCost(s.Style, s.Owned))
end

function Decorate:_paintSave()
	local s = self._session
	local f = self._frame
	local cost = self:_cost()
	f.Save.Text = if cost > 0 then `SAVE · {fmt(cost)}` else "SAVE"
	local ok = RoomLayout.Check(s.List, s.Ctx)
	f.Save.BackgroundColor3 = if ok then MINT else GREY
	f.Coins.Amount.Text = fmt(LOCAL_PLAYER:GetAttribute("Coins") or 0)
end

-- how many of each piece are in the room now
function Decorate:_used(): { [string]: number }
	return RoomLayout.Counts(self._session.List)
end

function Decorate:_tileArt(tile, id: string)
	local view = tile.Art :: ViewportFrame
	local template = ReplicatedStorage.Assets.FanRoom.Furniture:FindFirstChild(id)
	if not template then
		return
	end
	local model = template:Clone()
	model:PivotTo(CFrame.Angles(0, math.rad(-20), 0))
	model.Parent = view
	local size = model:GetExtentsSize()
	local centre = model:GetBoundingBox().Position
	local radius = math.max(size.X, size.Y, size.Z) * 0.62
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local dir = Vector3.new(0.35, 0.45, -1).Unit -- (from the front: a piece faces −Z)
	camera.CFrame = CFrame.lookAt(centre + dir * radius / math.tan(math.rad(15)), centre)
	camera.Parent = view
	view.CurrentCamera = camera
end

function Decorate:_paintCatalog()
	local s = self._session
	if not s then
		return
	end
	local cat = self._frame.Catalog
	local used = self:_used()
	local query = string.lower(cat.Search.Text or "")
	-- (ShowPieces: a placed piece leaves the list, and once they're all in, the shop's back)
	if self._only then
		local left = {}
		for _, id in self._only do
			if (s.Owned[id] or 0) > (used[id] or 0) then
				table.insert(left, id)
			end
		end
		self._only = if #left > 0 then left else nil
	end
	local ownedTotal = 0
	for _, n in s.Owned do
		ownedTotal += n
	end
	cat.Owned.Text = `OWNED · {ownedTotal}`
	cat.Shop.BackgroundColor3 = if self._ownedOnly then WHITE else YELLOW
	cat.Owned.BackgroundColor3 = if self._ownedOnly then YELLOW else WHITE
	for _, b in cat.Cats:GetChildren() do
		if b:IsA("TextButton") then
			b.BackgroundColor3 = if b.Name == self._category and query == "" and not self._only then YELLOW else WHITE
		end
	end
	-- which pieces show: the category's (or every one matching the search), cheapest first
	local ids = {}
	for id, item in ITEMS do
		local match = if self._only then table.find(self._only, id) ~= nil elseif query ~= "" then string.find(string.lower(item.Name), query, 1, true) ~= nil else item.Category == self._category
		if match and (not self._ownedOnly or (s.Owned[id] or 0) > 0) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(a, b)
		if ITEMS[a].Price ~= ITEMS[b].Price then
			return ITEMS[a].Price < ITEMS[b].Price
		end
		return a < b
	end)
	cat.Heading.Text = `{if self._only then "Free pieces" elseif query ~= "" then "Search" else self._category} · {#ids}`
	cat.Empty.Visible = #ids == 0
	cat.Empty.Text = if self._ownedOnly then "You don't own anything here yet" else "Nothing matches that"
	local keep = {}
	for i, id in ids do
		local item = ITEMS[id]
		local tile = self._tiles[id]
		if not tile then
			tile = self._tileTemplate:Clone()
			tile.Name = id
			tile.Visible = true
			ButtonScale.Apply(tile)
			self._janitor:Add(tile.Activated:Connect(function()
				self:_add(id)
			end))
			tile.Parent = cat.Grid
			self:_tileArt(tile, id)
			self._tiles[id] = tile
		end
		keep[id] = true
		tile.LayoutOrder = i
		tile.Visible = true
		tile.ItemName.Text = item.Name
		tile.Art.BackgroundColor3 = C(TILE_TINT[item.Category] or "F3EEE0")
		local n = if item.Cards then #item.Cards else 0
		tile.Sub.Text = if n > 0 then `{n} {if n == 1 then "card" else "cards"}` elseif item.Trophies then "your trophies" elseif item.Wall then "on a wall" elseif item.Lamp then "lights up" else item.Category
		local free = (s.Owned[id] or 0) - (used[id] or 0)
		tile.Have.Visible = free > 0
		tile.Have.Text = if free == 1 then "OWNED · 1 FREE" else `OWNED · {free} FREE`
		tile.Price.Visible = free <= 0
		tile.Price.Amount.Text = fmt(item.Price)
	end
	for id, tile in self._tiles do
		if not keep[id] then
			tile.Visible = false
		end
	end
end

-- the catalog shows just these pieces, until a category, SHOP / OWNED or the search is used
function Decorate:ShowPieces(ids: { string })
	self._only = table.clone(ids)
	self._ownedOnly = false
	self:_paintCatalog()
	self._frame.Catalog.Grid.CanvasPosition = Vector2.zero
end

-- [[ Placing ]]

-- the first place near the middle (or the camera's side) where a new piece fits
function Decorate:_freeSpot(id: string)
	local s = self._session
	local item = ITEMS[id]
	if item.Wall then
		for _, wall in { "B", "L", "R" } do
			local len = if wall == "B" then s.Ctx.W else s.Ctx.D
			for _, y in if item.Led then { s.Ctx.H - 0.5, 9, 5.5, 3.5 } else { 5.5, 7.5, 3.5, 9 } do
				for step = 0, math.floor(len) do
					local a = (if step % 2 == 0 then 1 else -1) * math.floor((step + 1) / 2)
					local e = { I = id, W = wall, A = a, Y = y }
					if RoomLayout.Fits(e, s.List, s.Ctx) then
						return e
					end
				end
			end
		end
		return { I = id, W = "B", A = 0, Y = 5.5 }
	end
	-- (a coarse grid first; if nothing fits, every grid step and turned sideways too)
	for _, try in { { 2, 0 }, { 1, 0 }, { 1, 1 } } do
		local best, bestD = nil, math.huge
		local g = FurnitureConstants.GRID * try[1]
		for x = -s.Ctx.W / 2, s.Ctx.W / 2, g do
			for z = -s.Ctx.D / 2, s.Ctx.D / 2, g do
				local d = x * x + (z - 1) * (z - 1)
				if d < bestD then
					local e = { I = id, X = x, Z = z, R = try[2] }
					if RoomLayout.Fits(e, s.List, s.Ctx) then
						best, bestD = e, d
					end
				end
			end
		end
		if best then
			return best
		end
	end
	return { I = id, X = 0, Z = 0, R = 0 }
end

function Decorate:_add(id: string)
	local s = self._session
	if not s then
		return
	end
	if #s.List >= s.Ctx.Max then
		Notify.Toast(`This room holds {s.Ctx.Max} pieces. A bigger room holds more: BUILD, then Size`, { Kind = "Neutral" })
		return
	end
	local e = self:_freeSpot(id)
	if not RoomLayout.Fits(e, s.List, s.Ctx) then
		Sounds.Play("Error")
		Notify.Toast("No space for that: move or store something first", { Kind = "Neutral" })
		return
	end
	Sounds.Play("Click")
	self:_remember()
	table.insert(s.List, e)
	s.Picked = e
	self:_drawPiece(e)
	self:_mark()
	self:_paintCatalog()
end

-- COPY: the same piece and paint (no cards: they're on the first one) at the nearest free spot
function Decorate:_copy()
	local s = self._session
	local src = s and s.Picked
	if not src then
		return
	end
	if #s.List >= s.Ctx.Max then
		Notify.Toast(`This room holds {s.Ctx.Max} pieces. A bigger room holds more: BUILD, then Size`, { Kind = "Neutral" })
		return
	end
	local e = table.clone(src)
	e.C = nil
	e.P = if src.P then table.clone(src.P) else nil
	local best, bestD = nil, math.huge
	if e.W then
		local len = if e.W == "B" then s.Ctx.W else s.Ctx.D
		for a = -math.floor(len / 2), math.floor(len / 2) do
			local d = math.abs(a - src.A)
			if d > 0 and d < bestD then
				e.A = a
				if RoomLayout.Fits(e, s.List, s.Ctx) then
					best, bestD = a, d
				end
			end
		end
		if best then
			e.A = best
		end
	else
		local g = FurnitureConstants.GRID
		for x = -s.Ctx.W / 2, s.Ctx.W / 2, g do
			for z = -s.Ctx.D / 2, s.Ctx.D / 2, g do
				local d = (x - src.X) ^ 2 + (z - src.Z) ^ 2
				if d > 0 and d < bestD then
					e.X, e.Z = x, z
					if RoomLayout.Fits(e, s.List, s.Ctx) then
						best, bestD = Vector2.new(x, z), d
					end
				end
			end
		end
		if best then
			e.X, e.Z = best.X, best.Y
		end
	end
	if not best then
		Sounds.Play("Error")
		Notify.Toast("No room for another one", { Kind = "Neutral" })
		return
	end
	Sounds.Play("Click")
	self:_remember()
	table.insert(s.List, e)
	s.Picked = e
	self:_drawPiece(e)
	self:_mark()
	self:_paintCatalog()
end

function Decorate:_pick(e)
	local s = self._session
	if s.Picked == e then
		return
	end
	s.Picked = e
	self:_mark()
end

function Decorate:_rotate()
	local s = self._session
	local e = s.Picked
	if not e or (e.W and not ITEMS[e.I].Turn) then
		return
	end
	Sounds.Play("Click")
	self:_remember()
	-- (a wall piece that turns stands on end, and back)
	e.R = if e.W then 1 - (e.R or 0) else ((e.R or 0) + 1) % 4
	self:_drawPiece(e)
	self:_mark()
end

function Decorate:_store()
	local s = self._session
	local e = s.Picked
	if not e then
		return
	end
	Sounds.Play("Click")
	self:_remember()
	local at = table.find(s.List, e)
	if at then
		table.remove(s.List, at)
	end
	if s.Models[e] then
		s.Models[e]:Destroy()
		s.Models[e] = nil
	end
	s.Picked = nil
	self:_mark()
	self:_paintCatalog()
end

-- the card picker for the picked piece (RoomCaseController); this screen waits behind it
function Decorate:_cards()
	local s = self._session
	local e = s.Picked
	local item = e and ITEMS[e.I]
	if item and item.Lamp then
		if s.Lighting == e then
			Sounds.Play("Click")
			self:_endLight()
		else
			self:_startLight()
		end
		self:_mark()
		return
	end
	if not (item and item.Cards) then
		return
	end
	Sounds.Play("Click")
	-- cards on other pieces aren't free to use here
	local taken = {}
	for _, o in s.List do
		if o ~= e then
			for _, id in o.C or {} do
				if id ~= "" then
					taken[id] = (taken[id] or 0) + 1
				end
			end
		end
	end
	s.Away = true
	self._interface:Open("RoomCase", {
		Piece = { Name = item.Name, Slots = #item.Cards, Spots = item.Cards },
		Cards = table.clone(e.C or {}),
		Taken = taken,
		OnDone = function(picked: { string }?)
			if picked and self._session == s then
				self:_remember()
				e.C = if #picked > 0 then picked else nil
				self:_drawPiece(e)
				self:_mark()
			end
			task.defer(function()
				if self._session == s then
					self._interface:Open("Decorate", { Resume = true })
				end
			end)
		end,
	})
end

-- [[ Paint (board 116) ]]

function Decorate:_startPaint()
	local s = self._session
	local e = s and s.Picked
	if not e then
		return
	end
	local slots = paintSlots(e)
	if #slots == 0 then
		Notify.Toast("This one can't be painted", { Kind = "Neutral" })
		return
	end
	Sounds.Play("Click")
	s.Lighting = nil
	s.Painting = e
	if not table.find(slots, self._paintSlot) then
		self._paintSlot = slots[1]
	end
	self:_showPaint()
end

function Decorate:_endPaint()
	local s = self._session
	if not s or not s.Painting then
		return
	end
	s.Painting = nil
	s.PaintDrag = nil
	self:_showPaint()
end

-- the catalog, or the paint / LIGHT panel while a piece is painted / lit (it follows the picked piece)
function Decorate:_showPaint()
	local s = self._session
	local f = self._frame
	if s.Painting and s.Painting ~= s.Picked then
		s.Painting = if s.Picked and #paintSlots(s.Picked) > 0 then s.Picked else nil
	end
	if s.Lighting and s.Lighting ~= s.Picked then
		s.Lighting = if s.Picked and ITEMS[s.Picked.I].Lamp then s.Picked else nil
	end
	local on = s.Painting ~= nil and s.Tab ~= "Build"
	local lit = s.Lighting ~= nil and not on and s.Tab ~= "Build"
	f.PaintPanel.Visible = on
	f.PaintPanelShadow.Visible = on
	f.LightPanel.Visible = lit
	f.LightPanelShadow.Visible = lit
	if s.Tab ~= "Build" then
		f.Catalog.Visible = not (on or lit)
		f.CatalogShadow.Visible = not (on or lit)
	end
	if on then
		self:_paintPaint()
	end
	if lit then
		self:_paintLight()
	end
end

-- [[ LIGHT (board 121): a lamp's, ceiling light's or LED's own colour, effect, on / off ]]

function Decorate:_startLight()
	local s = self._session
	local e = s and s.Picked
	if not (e and ITEMS[e.I].Lamp) then
		return
	end
	Sounds.Play("Click")
	s.Painting = nil
	s.Lighting = e
	self:_showPaint()
end

function Decorate:_endLight()
	local s = self._session
	if not s or not s.Lighting then
		return
	end
	s.Lighting = nil
	self:_showPaint()
end

function Decorate:_paintLight()
	local s = self._session
	local e = s.Lighting
	if not e then
		return
	end
	local panel = self._frame.LightPanel
	local l = e.L or {}
	panel.LightTitle.Text = `LIGHT · {string.upper(ITEMS[e.I].Name)}`
	panel.Power.On.BackgroundColor3 = if l.O ~= 0 then YELLOW else WHITE
	panel.Power.Off.BackgroundColor3 = if l.O == 0 then YELLOW else WHITE
	local function ring(b: GuiObject, on: boolean)
		local r = b:FindFirstChild("Ring") :: UIStroke
		r.Color = if on then C("2F9E5B") else INK
		r.Thickness = if on then 4.5 else 2.5
	end
	ring(panel.Colours.Own, l.C == nil)
	for i = 1, #LIGHT.COLOURS do
		ring(panel.Colours["C" .. i], l.C == i)
	end
	for i = 1, #LIGHT.EFFECTS do
		panel.Effects["FX" .. i].BackgroundColor3 = if (l.X or 1) == i then YELLOW else WHITE
	end
end

-- one of the LIGHT settings (C colour, nil = as it comes; X effect; O 0 = off), remembered for UNDO
function Decorate:_setLight(key: string, value: number?)
	local s = self._session
	local e = s and s.Lighting
	if not e then
		return
	end
	local l = e.L or {}
	if key == "X" and value == 1 then
		value = nil -- (SOLID is how it comes)
	end
	if key == "O" and value == 1 then
		value = nil
	end
	if l[key] == value then
		return
	end
	Sounds.Play("Click")
	self:_remember()
	l[key] = value
	e.L = if next(l) then l else nil
	self:_drawPiece(e)
	self:_paintLight()
	self:_paintUndo()
end

function Decorate:_paintPaint()
	local s = self._session
	local e = s.Painting
	if not e then
		return
	end
	local panel = self._frame.PaintPanel
	panel.PaintTitle.Text = `PAINT · {string.upper(ITEMS[e.I].Name)}`
	local slots = paintSlots(e)
	if not table.find(slots, self._paintSlot) then
		self._paintSlot = slots[1]
	end
	for _, b in panel.Slots:GetChildren() do
		if b:IsA("TextButton") then
			b.Visible = table.find(slots, b.Name) ~= nil
			b.BackgroundColor3 = if b.Name == self._paintSlot then YELLOW else WHITE
		end
	end
	local current = partColour(e, self._paintSlot)
	for _, b in panel.Swatches:GetChildren() do
		if b:IsA("TextButton") then
			local on = b:GetAttribute("Colour") == current
			b.Ring.Color = if on then C("2F9E5B") else INK
			b.Ring.Thickness = if on then 4.5 else 2.5
		end
	end
	panel.Mine.BackgroundColor3 = C(current)
	-- the bars follow the colour
	local h, sat, v = C(current):ToHSV()
	if not s.PaintDrag then
		panel.Hue.Knob.Position = UDim2.fromScale(h, 0.5)
		local shade = if sat < 0.999 and v > 0.999 then sat * 0.5 else 0.5 + (1 - v) * 0.5
		panel.Shade.Knob.Position = UDim2.fromScale(math.clamp(shade, 0, 1), 0.5)
	end
	local pure = Color3.fromHSV(panel.Hue.Knob.Position.X.Scale, 1, 1)
	panel.Shade.UIGradient.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.5, pure), ColorSequenceKeypoint.new(1, INK) })
end

-- a colour onto the part being painted (undo: once a tap, or once a drag)
function Decorate:_setPaint(hex: string?, remember: boolean)
	local s = self._session
	local e = s.Painting
	if not e then
		return
	end
	if remember then
		self:_remember()
	end
	local slot = self._paintSlot
	local base = ITEMS[e.I].Parts[slot]
	if hex and base and string.upper(base[2]) == hex then
		hex = nil -- (its own colour: no paint)
	end
	e.P = e.P or {}
	e.P[slot] = hex
	if next(e.P) == nil then
		e.P = nil
	end
	local model = s.Models[e]
	if model then
		local colour = C(partColour(e, slot))
		for _, p in model:GetChildren() do
			if p.Name == slot and p:IsA("BasePart") then
				p.Color = colour
			end
		end
	end
	self:_paintPaint()
	self:_paintUndo()
end

-- the bars: where the pointer is → a colour
function Decorate:_dragPaint(x: number)
	local s = self._session
	local drag = s and s.PaintDrag
	if not drag then
		return
	end
	local panel = self._frame.PaintPanel
	local bar = panel[drag.Bar]
	local t = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
	bar.Knob.Position = UDim2.fromScale(t, 0.5)
	local hue = panel.Hue.Knob.Position.X.Scale
	local shade = panel.Shade.Knob.Position.X.Scale
	local pure = Color3.fromHSV(math.min(hue, 0.999), 1, 1)
	local colour = if shade < 0.5 then WHITE:Lerp(pure, shade * 2) else pure:Lerp(INK, (shade - 0.5) * 2)
	self:_setPaint(hexOf(colour), not drag.Remembered)
	drag.Remembered = true
end

-- [[ Build tab (board 117) ]]

-- the room's style on the pod, and its colour grade, as it stands in this session
function Decorate:_dress()
	local s = self._session
	Style.Apply(s.Pod, s.Style)
	Style.Grade(s.Style)
	s.Side = nil -- (the window's walls changed: hide the near side again)
end

function Decorate:_setTab(tab: string)
	local s = self._session
	if not s or s.Tab == tab then
		return
	end
	Sounds.Play("Click")
	s.Tab = tab
	if tab == "Build" and s.Picked then
		s.Picked = nil
		self:_mark()
	end
	local f = self._frame
	local build = tab == "Build"
	f.Catalog.Visible = not build
	f.CatalogShadow.Visible = not build
	f.BuildPanel.Visible = build
	f.BuildPanelShadow.Visible = build
	f.Tabs.Decorate.BackgroundColor3 = if build then CREAM else LILAC
	f.Tabs.Build.BackgroundColor3 = if build then LILAC else CREAM
	f.Hint.Text = if build then "Tap a tile to try it · nothing is paid until SAVE" else "Tap a piece to move it · drag to slide it"
	self:_paintTool()
	self:_paintBuild()
end

-- what a slot is set to now (walls: the picked wall, or the back one for ALL)
function Decorate:_current(slot: string): any
	local st = self._session.Style
	if slot == "Wall" then
		return st.W[if self._wallSel == "All" then "B" else self._wallSel]
	end
	return st[BuildConstants.LETTER[slot]]
end

function Decorate:_paintBuild()
	local s = self._session
	if not s then
		return
	end
	local panel = self._frame.BuildPanel
	local slot = self._slot
	for _, b in panel.Cats:GetChildren() do
		if b:IsA("TextButton") then
			b.BackgroundColor3 = if b.Name == slot then YELLOW else WHITE
		end
	end
	panel.Walls.Visible = slot == "Wall"
	panel.LightOpts.Visible = slot == "Light"
	local top = if slot == "Wall" then 156 elseif slot == "Light" then 250 else 96
	panel.Grid.Position = UDim2.fromOffset(8, top)
	panel.Grid.Size = UDim2.fromOffset(406, 622 - top)
	for _, key in { "All", "B", "L", "R" } do
		panel.Walls[key].BackgroundColor3 = if self._wallSel == key then YELLOW else WHITE
	end
	-- lights: the ceiling spots, the dimmer, lamp glow
	local lo = panel.LightOpts
	lo.Ceiling.On.BackgroundColor3 = if s.Style.O ~= 0 then YELLOW else WHITE
	lo.Ceiling.Off.BackgroundColor3 = if s.Style.O == 0 then YELLOW else WHITE
	for i = 1, #BuildConstants.BRIGHT do
		lo.Dimmer["D" .. i].BackgroundColor3 = if i <= s.Style.D then YELLOW else WHITE
	end
	for _, key in BuildConstants.LAMP_GLOW do
		lo.Glow[key].BackgroundColor3 = if s.Style.G == key then YELLOW else WHITE
	end

	-- sizes
	local sizes = slot == "Size"
	panel.Plans.Visible = sizes
	panel.Grid.Visible = not sizes
	if sizes then
		local mine = table.find(BuildConstants.SIZE_ORDER, s.Size) or 1
		for i, key in BuildConstants.SIZE_ORDER do
			local card = panel.Plans[key]
			card.Yours.Visible = i == mine
			card.Buy.Visible = i > mine
			card.BuyShadow.Visible = i > mine
			-- (not there yet: the button says what level it takes)
			local locked = (LOCAL_PLAYER:GetAttribute("Level") or 1) < BuildConstants.SIZES[key].Level
			card.Buy.BackgroundColor3 = if locked then GREY else YELLOW
			card.Buy.Text = if locked then `REACH LEVEL {BuildConstants.SIZES[key].Level}` else ""
			card.Buy.Price.Visible = not locked
			card.BackgroundTransparency = if i < mine then 0.45 else 0
		end
		return
	end
	-- the slot's tiles
	local current = self:_current(slot)
	local keep = {}
	for i, o in BuildConstants.OPTIONS[slot] do
		local key = slot .. "." .. o.Id
		local tile = self._btiles[key]
		if not tile then
			tile = self._bTileTemplate:Clone()
			tile.Name = o.Id
			ButtonScale.Apply(tile)
			self._janitor:Add(tile.Activated:Connect(function()
				self:_choose(slot, o.Id)
			end))
			tile.Swatch.BackgroundColor3 = C(o.Swatch or "FFFFFF")
			tile.Swatch.Pic.Visible = o.Image ~= nil
			tile.Swatch.Pic.Image = o.Image or ""
			tile.ItemName.Text = o.Name
			tile.Price.Amount.Text = fmt(o.Price)
			tile.Parent = panel.Grid
			self._btiles[key] = tile
		end
		keep[key] = true
		tile.LayoutOrder = i
		tile.Visible = true
		local owned = o.Starter or o.Price == 0 or (s.Owned[BuildConstants.Key(slot, o.Id)] or 0) > 0
		tile.Have.Visible = owned
		tile.Have.Text = if o.Price == 0 then "FREE" else "OWNED"
		tile.Price.Visible = not owned
		local on = o.Id == current
		tile.Ring.Color = if on then C("2F9E5B") else INK
		tile.Ring.Thickness = if on then 5 else 3
	end
	for key, tile in self._btiles do
		if not keep[key] then
			tile.Visible = false
		end
	end
end

-- a tile: try it on the room (it's paid for on SAVE if it isn't yours)
function Decorate:_choose(slot: string, id: string)
	local s = self._session
	if not s then
		return
	end
	local st = s.Style
	if self:_current(slot) == id and (slot ~= "Wall" or self._wallSel ~= "All" or (st.W.B == id and st.W.L == id and st.W.R == id)) then
		return
	end
	Sounds.Play("Click")
	self:_remember()
	if slot == "Wall" then
		for _, w in if self._wallSel == "All" then { "B", "L", "R" } else { self._wallSel } do
			st.W[w] = id
		end
	else
		st[BuildConstants.LETTER[slot]] = id
	end
	if slot == "Window" then
		s.Ctx = RoomLayout.Context(s.Size, st.N)
		self:_drawAll() -- (what hangs where the window now is turns red)
	end
	self:_dress()
	self:_paintBuild()
	self:_paintSave()
	self:_paintUndo()
end

-- a free light setting: O (ceiling lights), D (dimmer), G (lamp glow)
function Decorate:_light(key: string, value: any)
	local s = self._session
	if not s or s.Style[key] == value then
		return
	end
	Sounds.Play("Click")
	self:_remember()
	s.Style[key] = value
	self:_dress()
	self:_paintBuild()
	self:_paintUndo()
end

-- a bigger room: asked first, paid at once
function Decorate:_askSize(key: string)
	local s = self._session
	local spec = BuildConstants.SIZES[key]
	if not s or not spec then
		return
	end
	Sounds.Play("Click")
	if (LOCAL_PLAYER:GetAttribute("Level") or 1) < spec.Level then
		Notify.Toast(`Reach level {spec.Level} for a {spec.Name} room`, { Kind = "Neutral" })
		return
	end
	local ask = self._frame.SizeAsk
	ask.Body.Text = `Your room grows to {spec.W} × {spec.D} and holds up to {spec.Max} pieces. The walls move out; everything stays where it is.`
	ask.Buy.Text = `BUY · {fmt(spec.Price)}`
	ask:SetAttribute("Size", key)
	ask.Visible = true
	self._frame.SizeAskShadow.Visible = true
end

function Decorate:_closeAsk()
	self._frame.SizeAsk.Visible = false
	self._frame.SizeAskShadow.Visible = false
end

-- the room was rebuilt at its new size: carry on in it
function Decorate:_rebind(pod: Model)
	local s = self._session
	if not s or s.Pod == pod then
		return
	end
	for _, m in s.Models do
		m:Destroy()
	end
	s.Models = {}
	s.Pod = pod
	s.Origin = pod:GetPivot()
	s.Size = pod:GetAttribute("Size") or s.Size
	s.Ctx = RoomLayout.Context(s.Size, s.Style.N)
	self._interface.Controllers.Room:SetHidden(pod)
	self:_dress()
	self:_drawAll()
	self:_markDoor()
	self:_paintBuild()
	self:_paintSave()
end

-- [[ Pointer ]]

function Decorate:_ray(at: Vector2): Ray
	return workspace.CurrentCamera:ScreenPointToRay(at.X, at.Y) -- (input positions leave out the top bar)
end

function Decorate:_hitPiece(at: Vector2)
	local s = self._session
	local hits, owner = {}, {}
	for e, m in s.Models do
		local hit = m:FindFirstChild("Hit")
		if hit then
			table.insert(hits, hit)
			owner[hit] = e
		end
	end
	local ray = self:_ray(at)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = hits
	local r = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	return r and owner[r.Instance]
end

-- where the pointer is in room space: on the floor, or on one of the walls
function Decorate:_floorPoint(at: Vector2): Vector3?
	local s = self._session
	local ray = self:_ray(at)
	local o = s.Origin:PointToObjectSpace(ray.Origin)
	local d = s.Origin:VectorToObjectSpace(ray.Direction)
	if math.abs(d.Y) < 1e-4 then
		return nil
	end
	local t = -o.Y / d.Y
	return if t > 0 then o + d * t else nil
end

function Decorate:_wallPoint(at: Vector2): (string?, number?, number?)
	local s = self._session
	local walls = {}
	for _, w in s.Pod:GetChildren() do
		if w.Name == "BackWall" or w.Name == "WallL" then
			table.insert(walls, w)
		end
	end
	-- (the right wall is the shown window's parts round its holes)
	local windows = s.Pod:FindFirstChild("Windows")
	local shown = windows and windows:FindFirstChild(s.Style.N)
	for _, w in if shown then shown:GetChildren() else {} do
		if w.Name == "WallR" then
			table.insert(walls, w)
		end
	end
	local ray = self:_ray(at)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = walls
	local r = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if not r then
		return nil
	end
	local p = s.Origin:PointToObjectSpace(r.Position)
	local name = r.Instance.Name
	if name == "BackWall" then
		return "B", p.X, p.Y
	end
	return if name == "WallL" then "L" else "R", p.Z, p.Y
end

function Decorate:_dragTo(at: Vector2)
	local s = self._session
	local drag = s.Drag
	local e = drag.Piece
	local item = ITEMS[e.I]
	local changed = false
	if item.Wall then
		local wall, a, y = self:_wallPoint(at)
		if wall then
			local item2 = ITEMS[e.I]
			local na = RoomLayout.Snap(a :: number - drag.Off.X)
			local ny = RoomLayout.Snap((y :: number) - drag.Off.Y - (item2.Bottom or 0))
			if wall ~= e.W or na ~= e.A or ny ~= e.Y then
				e.W, e.A, e.Y = wall, na, ny
				changed = true
			end
		end
	else
		local p = self:_floorPoint(at)
		if p then
			local nx = RoomLayout.Snap(p.X - drag.Off.X)
			local nz = RoomLayout.Snap(p.Z - drag.Off.Z)
			-- (kept inside the room)
			local b = RoomLayout.Box({ I = e.I, X = 0, Z = 0, R = e.R })
			nx = math.clamp(nx, -s.Ctx.W / 2 - b.X0, s.Ctx.W / 2 - b.X1)
			nz = math.clamp(nz, -s.Ctx.D / 2 - b.Z0, s.Ctx.D / 2 - b.Z1)
			if nx ~= e.X or nz ~= e.Z then
				e.X, e.Z = nx, nz
				changed = true
			end
		end
	end
	if changed then
		if not drag.Moved then
			drag.Moved = true
			table.insert(s.Undo, drag.Before)
			if #s.Undo > UNDO_MAX then
				table.remove(s.Undo, 1)
			end
			table.clear(s.Redo)
			self:_paintUndo()
		end
		local model = s.Models[e]
		if model then
			model:PivotTo(s.Origin * RoomLayout.CFrame(e, s.Ctx))
		end
		self:_mark()
	end
end

function Decorate:_pointerDown(at: Vector2)
	local s = self._session
	if s.Tab == "Build" then
		-- a tap on a wall picks it (Walls)
		if self._slot == "Wall" then
			local wall = self:_wallPoint(at)
			if wall then
				Sounds.Play("Click")
				self._wallSel = wall
				self:_paintBuild()
			end
		end
		return
	end
	local e = self:_hitPiece(at)
	if not e then
		-- a press on anything that isn't a piece puts the picked one down (its toolbar, paint and
		-- LIGHT panels go with it), straight away: a click that drifts a little counts too
		s.Drag = { Empty = true, At = at }
		if s.Picked then
			s.Picked = nil
			self:_mark()
		end
		return
	end
	self:_pick(e)
	local off = Vector3.zero
	local item = ITEMS[e.I]
	if item.Wall then
		local wall, a, y = self:_wallPoint(at)
		if wall == e.W then
			off = Vector3.new((a :: number) - e.A, (y :: number) - e.Y - (item.Bottom or 0), 0)
		end
	else
		local p = self:_floorPoint(at)
		if p then
			off = Vector3.new(p.X - e.X, 0, p.Z - e.Z)
		end
	end
	s.Drag = { Piece = e, Off = off, Before = snapshot(s), Moved = false }
end

-- (a tap on nothing already put the picked piece down: _pointerDown)
function Decorate:_pointerUp(_at: Vector2)
	self._session.Drag = nil
end

-- [[ Camera ]]

-- the drawer to the screen's left edge, coins / UNDO / SAVE to its right edge, and the tabs
-- centred over the room between them (the parts' Pin attribute; their canvas X is kept in BaseX)
function Decorate:_pin()
	local f = self._frame
	local scale = f.AbsoluteSize.X / 1280
	local width = workspace.CurrentCamera.ViewportSize.X
	if scale <= 0 or width <= 0 then
		return
	end
	local left = -f.AbsolutePosition.X / scale -- (the screen's edges on the canvas)
	local right = (width - f.AbsolutePosition.X) / scale
	local l, r = math.floor(left + 0.5), math.floor(right - 1280 + 0.5)
	if l == self._pinL and r == self._pinR then
		return
	end
	self._pinL, self._pinR = l, r
	local shift = { Left = l, Right = r, Room = (l + r) / 2 }
	for _, g in f:GetChildren() do
		local pin = g:GetAttribute("Pin")
		if pin and g:IsA("GuiObject") then
			local base = g:GetAttribute("BaseX")
			if base == nil then
				base = g.Position.X.Offset
				g:SetAttribute("BaseX", base)
			end
			g.Position = UDim2.new(g.Position.X.Scale, base + shift[pin], g.Position.Y.Scale, g.Position.Y.Offset)
		end
	end
end

function Decorate:_aimCamera(dt: number)
	self:_pin()
	local s = self._session
	local camera = workspace.CurrentCamera
	local k = 1 - math.exp(-dt * 12)
	if s.Turning then
		-- right button held: the view turns with the mouse, exactly (no easing)
		-- (locked, the cursor stays put and the delta has the movement; if something unlocks it,
		-- the cursor moves instead)
		local at = UserInputService:GetMouseLocation()
		local dx = UserInputService:GetMouseDelta().X + (at.X - (s.TurnAt or at).X)
		s.TurnAt = at
		s.Yaw -= dx * TURN_RATE
		s.YawNow = s.Yaw
	else
		s.YawNow += (s.Yaw - s.YawNow) * k
	end
	s.ZoomNow += (s.Zoom - s.ZoomNow) * k
	local flat = Vector3.new(math.sin(s.YawNow), 0, math.cos(s.YawNow))
	local focus = s.Origin:PointToWorldSpace(flat * 1.5 + Vector3.new(0, 1, 0))
	local look = s.Origin:VectorToWorldSpace(flat * math.cos(PITCH) + Vector3.new(0, math.sin(PITCH), 0))
	camera.CameraType = Enum.CameraType.Scriptable
	local cf = CFrame.lookAt(focus + look * s.ZoomNow, focus)
	-- slide the view so the room's outline (its 8 corners as drawn) is centred on ROOM_AT: measure
	-- where it lands and nudge the camera sideways / up by the difference (eases in as you turn
	-- or zoom; the first frame snaps)
	local f = self._frame
	local view = camera.ViewportSize
	local scale = f.AbsoluteSize.X / 1280
	s.Nudge = s.Nudge or Vector2.zero
	camera.CFrame = cf * CFrame.new(s.Nudge.X, s.Nudge.Y, 0)
	if scale > 0 and view.Y > 0 then
		local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
		local w, d, h = s.Ctx.W / 2, s.Ctx.D / 2, s.Ctx.H
		for _, c in { Vector3.new(-w, 0, -d), Vector3.new(w, 0, -d), Vector3.new(-w, 0, d), Vector3.new(w, 0, d), Vector3.new(-w, h, -d), Vector3.new(w, h, -d), Vector3.new(-w, h, d), Vector3.new(w, h, d) } do
			local p = camera:WorldToViewportPoint(s.Origin:PointToWorldSpace(c))
			lo = Vector2.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y))
			hi = Vector2.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y))
		end
		-- (AbsolutePosition leaves out the topbar inset, IgnoreGuiInset or not; the viewport has it)
		local roomAt = ROOM_AT + Vector2.new(((self._pinL or 0) + (self._pinR or 0)) / 2, 0)
		local origin = f.AbsolutePosition + GuiService:GetGuiInset()
		local target = origin + roomAt * scale
		-- the room as you see it (its outline, walls included) sits with the same gap on each side,
		-- and the same above and below
		local missX = target.X - (lo.X + hi.X) / 2
		local miss = Vector2.new(missX, target.Y - (lo.Y + hi.Y) / 2)
		local perPixel = 2 * s.ZoomNow * math.tan(math.rad(camera.FieldOfView) / 2) / view.Y
		local ease = if s.Nudged then math.min(1, dt * 10) else 1
		s.Nudged = true
		s.Nudge += Vector2.new(-miss.X, miss.Y) * perPixel * ease
		camera.CFrame = cf * CFrame.new(s.Nudge.X, s.Nudge.Y, 0)
	end
	self:_placeTool()
	-- hide the side the camera's on (and the ceiling)
	local yaw = s.YawNow % (2 * math.pi)
	local side = if yaw < math.pi / 4 or yaw >= 7 * math.pi / 4 then "F" elseif yaw < 3 * math.pi / 4 then "R" elseif yaw < 5 * math.pi / 4 then "B" else "L"
	if side ~= s.Side then
		s.Side = side
		self:_showSides()
	end
end

-- a gui comes back only if it belongs (a window's view shows only on the window that's shown)
local function guiOn(g: SurfaceGui): boolean
	if g:GetAttribute("E0") == nil then
		return true
	end
	local p = g.Parent
	return p ~= nil and p:IsA("BasePart") and p.Transparency < 1
end

function setLocalFn(inst: Instance, hidden: boolean)
	local list = if inst:IsA("BasePart") then { inst } else {}
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		elseif d:IsA("SurfaceGui") then
			d.Enabled = not hidden and guiOn(d)
		end
	end
	for _, p in list do
		p.LocalTransparencyModifier = if hidden then 1 else 0
	end
end

function Decorate:_showSides()
	local s = self._session
	local pod = s.Pod
	local trim = pod:FindFirstChild("Trim")
	for side, names in SIDES do
		local hide = side == s.Side
		for _, name in names do
			for _, where in { pod, trim } do
				if where then
					for _, c in where:GetChildren() do
						if c.Name == name then
							setLocalFn(c, hide)
						end
					end
				end
			end
		end
	end
	local ceiling = pod:FindFirstChild("Ceiling")
	if ceiling then
		setLocalFn(ceiling, true)
	end
	-- (the beams and neon edge up there would hide the room)
	local extras = pod:FindFirstChild("Extras")
	for _, name in { "Beams", "NeonEdge" } do
		local m = extras and extras:FindFirstChild(name)
		if m then
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 1
				end
			end
		end
	end
	-- (the ceiling spots' cans would float; their light stays)
	local lights = pod:FindFirstChild("Lights")
	if lights then
		for _, p in lights:GetChildren() do
			if p:IsA("BasePart") then
				p.LocalTransparencyModifier = 1
			end
		end
	end
end

function Decorate:_unhideAll(pod: Model)
	for _, d in pod:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
		elseif d:IsA("SurfaceGui") then
			d.Enabled = guiOn(d)
		end
	end
end

-- your character (and the cards floating by it: FlexController) step aside while you decorate
function Decorate:_park(on: boolean)
	local flex = workspace:FindFirstChild("FlexCards")
	if flex then
		local prefix = `Flex_{LOCAL_PLAYER.UserId}_`
		for _, card in flex:GetChildren() do
			if card:IsA("BasePart") and string.sub(card.Name, 1, #prefix) == prefix then
				card.LocalTransparencyModifier = if on then 1 else 0
				for _, g in card:GetDescendants() do
					if g:IsA("SurfaceGui") then
						if on then
							g:SetAttribute("WasOn", g.Enabled)
							g.Enabled = false
						elseif g:GetAttribute("WasOn") ~= nil then
							g.Enabled = g:GetAttribute("WasOn")
							g:SetAttribute("WasOn", nil)
						end
					end
				end
			end
		end
	end
	local character = LOCAL_PLAYER.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = if on then 1 else 0
		elseif d:IsA("BillboardGui") then -- (the name tag)
			if on then
				d:SetAttribute("WasOn", d.Enabled)
				d.Enabled = false
			elseif d:GetAttribute("WasOn") ~= nil then
				d.Enabled = d:GetAttribute("WasOn")
				d:SetAttribute("WasOn", nil)
			end
		end
	end
	if humanoid then
		if on then
			self._walk = { humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight }
			humanoid.WalkSpeed = 0
			humanoid.JumpPower = 0
			humanoid.JumpHeight = 0
		elseif self._walk then
			humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight = table.unpack(self._walk)
			self._walk = nil
		end
	end
end

-- [[ Open / close ]]

-- the way in from the door, marked on the floor (nothing can stand there)
function Decorate:_markDoor()
	local s = self._session
	if s.Mark then
		s.Mark:Destroy()
	end
	local origin = s.Origin
	local pod = s.Pod
	local mark = Instance.new("Model")
	mark.Name = "KeepClear"
	for _, zone in s.Ctx.Doors do
		self:_markZone(mark, origin, zone)
	end
	mark.Parent = pod
	s.Mark = mark
end

-- one way in (or through) on the floor: kept clear
function Decorate:_markZone(into: Instance, origin: CFrame, zone)
	local mark = Instance.new("Part")
	mark.Name = "KeepClear"
	mark.Anchored = true
	mark.CanCollide = false
	mark.CanQuery = false
	mark.CanTouch = false
	mark.CastShadow = false
	mark.Material = Enum.Material.SmoothPlastic
	mark.Color = YELLOW
	mark.Transparency = 0.55
	mark.Size = Vector3.new(zone.X1 - zone.X0, 0.05, zone.Z1 - zone.Z0)
	mark.CFrame = origin * CFrame.new((zone.X0 + zone.X1) / 2, 0.03, (zone.Z0 + zone.Z1) / 2)
	local label = Instance.new("SurfaceGui")
	label.Face = Enum.NormalId.Top
	label.CanvasSize = Vector2.new(300, 240)
	label.LightInfluence = 0
	label.Parent = mark
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "WAY IN\nkeep clear"
	text.TextScaled = true
	text.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	text.TextColor3 = C("1E1B2E")
	text.TextTransparency = 0.3
	text.Rotation = 90 -- (reads the right way up from the default view)
	text.Parent = label
	if zone.Back then
		text.Text = "WAY THROUGH\nkeep clear"
	end
	mark.Parent = into
end

function Decorate:_begin(tab: string?): boolean
	local pod = myPod()
	if not pod or not pod:FindFirstChild("Floor") then
		Notify.Toast("Your room isn't ready yet. Try again in a moment", { Kind = "Error" })
		return false
	end
	local origin = pod:GetPivot()
	local from: Instance = LOCAL_PLAYER
	local s = {
		Pod = pod,
		Origin = origin,
		List = RoomLayout.Decode(from:GetAttribute("RoomLayout")),
		Style = RoomLayout.DecodeStyle(from:GetAttribute("RoomStyle")),
		Size = pod:GetAttribute("Size") or BuildConstants.DEFAULT_SIZE,
		Tab = "Decorate",
		Owned = ownedPieces(),
		Models = {},
		Undo = {},
		Redo = {},
		Picked = nil,
		Yaw = 0,
		YawNow = 0,
		Zoom = 47,
		ZoomNow = 47,
		Side = nil,
		Janitor = Janitor.new(),
	}
	s.Ctx = RoomLayout.Context(s.Size, s.Style.N)
	self._session = s
	self._interface.Controllers.Room:SetHidden(pod)
	self:_dress()
	self:_drawAll()
	self:_markDoor()
	self:_park(true)
	self._frame.Catalog.Visible = true
	self._frame.CatalogShadow.Visible = true
	self._frame.BuildPanel.Visible = false
	self._frame.BuildPanelShadow.Visible = false
	self._frame.PaintPanel.Visible = false
	self._frame.PaintPanelShadow.Visible = false
	self._frame.Tabs.Decorate.BackgroundColor3 = LILAC
	self._frame.Tabs.Build.BackgroundColor3 = CREAM
	self._frame.Hint.Text = "Tap a piece to move it · drag to slide it"
	self._wallSel = "All"
	self:_paintCatalog()
	self:_paintBuild()
	self:_paintUndo()
	if tab == "Build" then
		self:_setTab("Build")
	end
	self:_paintTool()
	self:_paintSave()

	local j = s.Janitor
	j:Add(RunService.RenderStepped:Connect(function(dt)
		if not s.Away then
			self:_aimCamera(dt)
		end
	end))
	-- leaving the room (or being sent out) ends it
	j:Add(LOCAL_PLAYER:GetAttributeChangedSignal("InRoom"):Connect(function()
		if LOCAL_PLAYER:GetAttribute("InRoom") ~= LOCAL_PLAYER.UserId and self._session == s then
			self._interface:Close(self.Name)
		end
	end))
	j:Add(LOCAL_PLAYER:GetAttributeChangedSignal("Coins"):Connect(function()
		self:_paintSave()
	end))
	j:Add(PlayerData.Inventory.RoomOwned.Observe(function()
		s.Owned = ownedPieces()
		self:_paintCatalog()
		self:_paintSave()
	end))
	return true
end

function Decorate:_end()
	local s = self._session
	if not s then
		return
	end
	self._session = nil
	self._only = nil
	s.Janitor:Destroy()
	if s.Turning then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	if s.Mark then
		s.Mark:Destroy()
	end
	self:_closeAsk()
	self:_closeReceipt()
	for _, m in s.Models do
		m:Destroy()
	end
	if s.Pod.Parent then
		self:_unhideAll(s.Pod)
	end
	self._interface.Controllers.Room:SetHidden(nil)
	self:_park(false)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	local character = LOCAL_PLAYER.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

-- SAVE shows what you buy: every piece and Build option this save pays for, and the total
function Decorate:_openReceipt()
	local s = self._session
	local f = self._frame
	local ask = f.SaveAsk
	Sounds.Play("Click")
	for _, r in ask.List:GetChildren() do
		if r.Name == "Item" then
			r:Destroy()
		end
	end
	local rows = {}
	local _, buy = RoomLayout.Cost(s.List, s.Owned)
	for id, n in buy do
		local item = ITEMS[id]
		table.insert(rows, { Name = if n > 1 then `{item.Name} × {n}` else item.Name, Kind = item.Category, Price = n * item.Price })
	end
	table.sort(rows, function(a, b)
		return a.Price > b.Price
	end)
	for _, use in RoomLayout.StyleUses(s.Style) do
		local o = BuildConstants.BY_ID[use[1]][use[2]]
		if not o.Starter and o.Price > 0 and (s.Owned[BuildConstants.Key(use[1], use[2])] or 0) <= 0 then
			table.insert(rows, { Name = o.Name, Kind = KIND[use[1]] or use[1], Price = o.Price })
		end
	end
	for i, r in rows do
		local line = self._rowTemplate:Clone()
		line.Name = "Item"
		line.LayoutOrder = i
		line.Visible = true
		line.RowName.Text = r.Name
		line.Kind.Text = r.Kind
		line.Price.Amount.Text = fmt(r.Price)
		line.Line.Visible = i < #rows
		line.Parent = ask.List
	end
	ask.List.CanvasPosition = Vector2.zero
	-- as tall as the list (up to six rows, then it scrolls)
	local h = 64 + math.min(#rows, 6) * 42 + 116
	ask.Size = UDim2.fromOffset(364, h)
	f.SaveAskShadow.Size = ask.Size
	ask.List.ScrollBarThickness = if #rows > 6 then 5 else 0
	ask.Total.Price.Amount.Text = fmt(self:_cost())
	for _, name in { "SaveScrim", "SaveAsk", "SaveAskShadow" } do
		f[name].Visible = true
	end
end

-- a card is up that this screen waits on (keys, taps, turning and zoom wait too)
function Decorate:_asking(): boolean
	return self._frame.SaveAsk.Visible or self._frame.SizeAsk.Visible
end

function Decorate:_closeReceipt()
	for _, name in { "SaveScrim", "SaveAsk", "SaveAskShadow" } do
		self._frame[name].Visible = false
	end
end

function Decorate:_save(confirmed: boolean?)
	local s = self._session
	if not s or s.Saving then
		return
	end
	local ok, why, i = RoomLayout.Check(s.List, s.Ctx)
	if not ok then
		Sounds.Play("Error")
		s.Picked = s.List[i :: number]
		self:_mark()
		Notify.Toast(`{ITEMS[s.Picked.I].Name}: {why}`, { Kind = "Error" })
		return
	end
	local cost = self:_cost()
	if cost > (LOCAL_PLAYER:GetAttribute("Coins") or 0) then
		Notify.Toast("Not enough coins", { Kind = "Error" })
		return
	end
	if cost > 0 and not confirmed then
		self:_openReceipt()
		return
	end
	self:_closeReceipt()
	s.Saving = true
	self._frame.Save.Text = "SAVING…"
	RoomRemote:Fire({ Action = "SaveLayout", Layout = copyList(s.List), Style = copyStyle(s.Style), Expect = cost })
end

function Decorate:Initialize(interface)
	self._interface = interface
	local frame = interface:ResolveFrame("Interface", "Decorate")
	self._frame = frame
	frame.Visible = false
	local grid = frame.Catalog.Grid
	self._tileTemplate = grid.Tile
	self._tileTemplate.Visible = false
	self._tileTemplate.Parent = nil
	self._tiles = {}
	local bgrid = frame.BuildPanel.Grid
	self._bTileTemplate = bgrid.Tile
	self._bTileTemplate.Visible = false
	self._bTileTemplate.Parent = nil
	ButtonScale.ApplyToDescendants(frame)
	self._rowTemplate = frame.SaveAsk.List.Row
	self._rowTemplate.Visible = false
	self._rowTemplate.Parent = nil

	local j = self._janitor
	local tool = frame.Tool

	j:Add(frame.Undo.Activated:Connect(function()
		self:_undo()
	end))
	j:Add(frame.Redo.Activated:Connect(function()
		self:_redo()
	end))
	j:Add(frame.Turn.Activated:Connect(function()
		if self._session then
			Sounds.Play("Click")
			self._session.Yaw += math.pi / 2
		end
	end))
	j:Add(tool.Rotate.Activated:Connect(function()
		self:_rotate()
	end))
	j:Add(tool.Store.Activated:Connect(function()
		self:_store()
	end))
	j:Add(tool.Cards.Activated:Connect(function()
		self:_cards()
	end))
	j:Add(tool.Paint.Activated:Connect(function()
		local s = self._session
		if s and s.Painting and s.Painting == s.Picked then
			Sounds.Play("Click")
			self:_endPaint()
		else
			self:_startPaint()
		end
		if self._session then
			self:_mark() -- (the outline only while painting)
		end
	end))
	-- the paint panel
	local pp = frame.PaintPanel
	for _, b in pp.Slots:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				Sounds.Play("Click")
				self._paintSlot = b.Name
				self:_paintPaint()
			end))
		end
	end
	for _, b in pp.Swatches:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				Sounds.Play("Click")
				self:_setPaint(b:GetAttribute("Colour"), true)
			end))
		end
	end
	for _, name in { "Hue", "Shade" } do
		j:Add(pp[name].InputBegan:Connect(function(input)
			local s = self._session
			local kind = input.UserInputType
			if s and s.Painting and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
				s.PaintDrag = { Bar = name, Remembered = false }
				self:_dragPaint(input.Position.X)
			end
		end))
	end
	-- LIGHT
	local lpanel = frame.LightPanel
	j:Add(lpanel.Power.On.Activated:Connect(function()
		self:_setLight("O", 1)
	end))
	j:Add(lpanel.Power.Off.Activated:Connect(function()
		self:_setLight("O", 0)
	end))
	j:Add(lpanel.Colours.Own.Activated:Connect(function()
		self:_setLight("C", nil)
	end))
	for i = 1, #LIGHT.COLOURS do
		j:Add(lpanel.Colours["C" .. i].Activated:Connect(function()
			self:_setLight("C", i)
		end))
	end
	for i = 1, #LIGHT.EFFECTS do
		j:Add(lpanel.Effects["FX" .. i].Activated:Connect(function()
			self:_setLight("X", i)
		end))
	end
	j:Add(lpanel.Done.Activated:Connect(function()
		Sounds.Play("Click")
		self:_endLight()
		if self._session then
			self:_mark()
		end
	end))
	j:Add(pp.Reset.Activated:Connect(function()
		Sounds.Play("Click")
		self:_setPaint(nil, true)
	end))
	j:Add(pp.Done.Activated:Connect(function()
		Sounds.Play("Click")
		self:_endPaint()
		if self._session then
			self:_mark()
		end
	end))
	j:Add(tool.Copy.Activated:Connect(function()
		self:_copy()
	end))
	j:Add(frame.SaveAsk.Pay.Activated:Connect(function()
		self:_save(true)
	end))
	j:Add(frame.SaveAsk.Back.Activated:Connect(function()
		Sounds.Play("Click")
		self:_closeReceipt()
	end))
	j:Add(frame.SaveScrim.Activated:Connect(function()
		self:_closeReceipt()
	end))
	j:Add(frame.Cancel.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Close(self.Name)
	end))
	j:Add(frame.Save.Activated:Connect(function()
		self:_save()
	end))

	-- the catalog
	local cat = frame.Catalog
	for _, b in cat.Cats:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				Sounds.Play("Click")
				self._category = b.Name
				self._only = nil
				cat.Search.Text = ""
				self:_paintCatalog()
				cat.Grid.CanvasPosition = Vector2.zero
			end))
		end
	end
	j:Add(cat.Shop.Activated:Connect(function()
		Sounds.Play("Click")
		self._only = nil
		self._ownedOnly = false
		self:_paintCatalog()
	end))
	j:Add(cat.Owned.Activated:Connect(function()
		Sounds.Play("Click")
		self._only = nil
		self._ownedOnly = true
		self:_paintCatalog()
	end))
	j:Add(cat.Search:GetPropertyChangedSignal("Text"):Connect(function()
		self._only = nil
		self:_paintCatalog()
	end))

	-- pointer + keys (only while the room is being edited, and not over the UI)
	j:Add(UserInputService.InputBegan:Connect(function(input, processed)
		local s = self._session
		if not s or s.Away or self.State ~= "Active" or self:_asking() then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton2 then
			-- hold the right button and drag to turn the view (the cursor stays put meanwhile)
			s.Turning = true
			s.TurnAt = nil
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		end
		if processed then
			return
		end
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			if kind == Enum.UserInputType.Touch then
				s.Touches = (s.Touches or 0) + 1
				if s.Touches > 1 then
					s.Drag = nil -- (two fingers: zooming, not dragging)
					return
				end
			end
			self:_pointerDown(Vector2.new(input.Position.X, input.Position.Y))
		elseif kind == Enum.UserInputType.Keyboard then
			local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			local key = input.KeyCode
			if key == Enum.KeyCode.R then
				self:_rotate()
			elseif key == Enum.KeyCode.Delete or key == Enum.KeyCode.Backspace then
				self:_store()
			elseif ctrl and key == Enum.KeyCode.Z then
				self:_undo()
			elseif ctrl and key == Enum.KeyCode.Y then
				self:_redo()
			elseif key == Enum.KeyCode.Q then
				s.Yaw -= math.pi / 2
			elseif key == Enum.KeyCode.E then
				s.Yaw += math.pi / 2
			end
		end
	end))
	j:Add(UserInputService.InputChanged:Connect(function(input, processed)
		local s = self._session
		if not s or s.Away then
			return
		end
		local kind = input.UserInputType
		if s.PaintDrag and (kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.Touch) then
			self:_dragPaint(input.Position.X)
			return
		end
		if self:_asking() then
			return -- (the receipt or "make it bigger?" is up)
		end
		if kind == Enum.UserInputType.MouseWheel and not processed then
			s.Zoom = math.clamp(s.Zoom - input.Position.Z * 3, ZOOM_MIN, ZOOM_MAX)
		elseif kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.Touch then
			if s.Turning and kind == Enum.UserInputType.MouseMovement then
				return -- (turning: _aimCamera reads the mouse's movement each frame)
			elseif s.Drag and s.Drag.Piece then
				self:_dragTo(Vector2.new(input.Position.X, input.Position.Y))
			end
		end
	end))
	j:Add(UserInputService.InputEnded:Connect(function(input)
		local s = self._session
		if not s then
			return
		end
		local kind = input.UserInputType
		if s.PaintDrag and (kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch) then
			s.PaintDrag = nil
			self:_paintPaint()
			return
		end
		if kind == Enum.UserInputType.MouseButton2 then
			s.Turning = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		elseif kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			if kind == Enum.UserInputType.Touch then
				s.Touches = math.max(0, (s.Touches or 1) - 1)
			end
			self:_pointerUp(Vector2.new(input.Position.X, input.Position.Y))
		end
	end))
	j:Add(UserInputService.TouchPinch:Connect(function(_, scale, _, state)
		local s = self._session
		if not s or s.Away then
			return
		end
		if state == Enum.UserInputState.Begin then
			s.PinchFrom = s.Zoom
		elseif s.PinchFrom and scale > 0 then
			s.Zoom = math.clamp(s.PinchFrom / scale, ZOOM_MIN, ZOOM_MAX)
		end
	end))

	-- the Build tab
	j:Add(frame.Tabs.Decorate.Activated:Connect(function()
		self:_setTab("Decorate")
	end))
	j:Add(frame.Tabs.Build.Activated:Connect(function()
		self:_setTab("Build")
	end))
	local bp = frame.BuildPanel
	for _, b in bp.Cats:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				Sounds.Play("Click")
				self._slot = b.Name
				self:_paintBuild()
				bp.Grid.CanvasPosition = Vector2.zero
			end))
		end
	end
	for _, key in { "All", "B", "L", "R" } do
		j:Add(bp.Walls[key].Activated:Connect(function()
			Sounds.Play("Click")
			self._wallSel = key
			self:_paintBuild()
		end))
	end
	-- lights
	local lo = bp.LightOpts
	j:Add(lo.Ceiling.On.Activated:Connect(function()
		self:_light("O", 1)
	end))
	j:Add(lo.Ceiling.Off.Activated:Connect(function()
		self:_light("O", 0)
	end))
	for i = 1, #BuildConstants.BRIGHT do
		j:Add(lo.Dimmer["D" .. i].Activated:Connect(function()
			self:_light("D", i)
		end))
	end
	for _, key in BuildConstants.LAMP_GLOW do
		j:Add(lo.Glow[key].Activated:Connect(function()
			self:_light("G", key)
		end))
	end
	for _, key in BuildConstants.SIZE_ORDER do
		j:Add(bp.Plans[key].Buy.Activated:Connect(function()
			self:_askSize(key)
		end))
	end
	local ask = frame.SizeAsk
	j:Add(ask.NotNow.Activated:Connect(function()
		Sounds.Play("Click")
		self:_closeAsk()
	end))
	j:Add(ask.Buy.Activated:Connect(function()
		local key = ask:GetAttribute("Size")
		if self._session and key then
			Sounds.Play("Click")
			ask.Buy.Text = "BUYING…"
			RoomRemote:Fire({ Action = "BuySize", Size = key })
		end
	end))
	-- a rebuilt room (a bigger size): carry on in the new one
	task.spawn(function()
		local rooms = workspace:WaitForChild("FanRooms")
		j:Add(rooms.ChildAdded:Connect(function(pod)
			if pod.Name == tostring(LOCAL_PLAYER.UserId) and self._session and pod:IsA("Model") then
				pod:WaitForChild("Floor", 10)
				pod:WaitForChild("Furniture", 10)
				local windows = pod:WaitForChild("Windows", 10)
				for _, name in { "Wide", "Tall", "Picture", "None" } do
					if windows then
						windows:WaitForChild(name, 10)
					end
				end
				pod:WaitForChild("Extras", 10)
				self:_rebind(pod)
			end
		end))
	end)

	-- (BridgeNet connections live as long as the client, like the other controllers')
	local function onReply(p)
		if p.Action == "BuySize" then
			self:_closeAsk()
			if p.Ok then
				Sounds.Play("Success")
				local spec = BuildConstants.SIZES[p.Size]
				Notify.Toast(if spec then `Your room is {spec.Name} now: {spec.W} × {spec.D}!` else "Your room is bigger!", { Kind = "Success" })
			elseif p.Short then
				Notify.Toast("Not enough coins", { Kind = "Error" })
			elseif p.Text then
				Notify.Toast(p.Text, { Kind = "Error" })
			end
			return
		end
		if p.Action ~= "SaveLayout" then
			return
		end
		local s = self._session
		if s then
			s.Saving = false
			self:_paintSave()
		end
		if p.Ok then
			Sounds.Play("Success")
			local spent = tonumber(p.Spent) or 0
			Notify.Toast(if spent > 0 then `Room saved! · {fmt(spent)} coins spent` else "Room saved!", { Kind = "Success" })
			if s then
				self._interface:Close(self.Name)
			end
		elseif p.Short then
			Notify.Toast("Not enough coins", { Kind = "Error" })
		elseif p.Text then
			Notify.Toast(p.Text, { Kind = "Error" })
		end
	end
	RoomRemote:Connect(function(p)
		if type(p) == "table" and p.Message == "Room" then
			onReply(p)
		end
	end)
end

function Decorate:Activate(opts: any)
	local resume = type(opts) == "table" and opts.Resume and self._session ~= nil
	self.State = "Activating"
	return Promise.new(function(resolve)
		if resume then
			self._session.Away = false
		else
			-- into your room first
			local attr = "InRoom"
			if LOCAL_PLAYER:GetAttribute(attr) ~= LOCAL_PLAYER.UserId then
				RoomRemote:Fire({ Action = "Enter" })
				local t = os.clock()
				while LOCAL_PLAYER:GetAttribute(attr) ~= LOCAL_PLAYER.UserId and os.clock() - t < 6 do
					task.wait(0.1)
				end
				task.wait(0.3) -- (the room bar's camera turn runs first)
			end
			if LOCAL_PLAYER:GetAttribute(attr) ~= LOCAL_PLAYER.UserId or not self:_begin(type(opts) == "table" and opts.Tab or nil) then
				self.State = "Active"
				task.defer(function()
					self._interface:Close(self.Name)
				end)
				resolve()
				return
			end
		end
		self._frame.Visible = true
		self.State = "Active"
		resolve()
	end)
end

function Decorate:Deactivate()
	self.State = "Inactive"
	self._frame.Visible = false
	local s = self._session
	-- (the card picker opening over this keeps the room as it is)
	if s and s.Away then
		return Promise.resolve()
	end
	self:_end()
	return Promise.resolve()
end

function Decorate:Destroy()
	self:_end()
	self._janitor:Destroy()
end

return Decorate
