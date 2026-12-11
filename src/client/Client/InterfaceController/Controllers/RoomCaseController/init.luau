--| RoomCaseController ("RoomCase")
-- Filling one of your fan room's display cases (Interface.Frames.RoomCase, built by
-- RoomController/Build Picker; design board "115 · Fan room", B). Opened by RoomController in
-- edit mode: Open("RoomCase", { Case = "Case2" }).
--   • the case's slots (RoomConstants.CASES Slots: 1–3) with the cards picked, × takes one out
--   • your cards, rarest first (a VirtualGrid of Item): tap to put one in or take it out
--   • NAME (optional, filtered by the server: others see it)
--   • SAVE → RoomRemote { Action = "SetCase", Case, Cards, Name } (Engine/RoomService), then
--     closes; EMPTY IT clears the picks (SAVE to keep that)
-- Displaying a card doesn't unpin it or stop it earning; a card you sell leaves the case.
-- Fan room v2: Decorate mode (DecorateController) opens it for a piece of furniture instead:
-- Open("RoomCase", { Piece = { Name, Slots, Spots }, Cards = { ids }, Taken = { [id] = n on other
-- pieces }, OnDone = fn(picked?) }). No name; SAVE hands the picks back (nil if closed without
-- saving; "" for an empty spot) and Decorate mode saves them with the room. The left side shows
-- the piece's spots laid out as they are on it (Spots: FurnitureConstants item.Cards), so you
-- can put each card where you want it: tap a spot, then a card; tap two spots to swap them; ×
-- empties one. With no spot chosen a card goes in the first empty one.
-- -------------------------------- Services -------------------------------- --
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local RoomConstants = require(ReplicatedStorage.Constants.RoomConstants)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local VirtualGrid = require(ReplicatedStorage.Modules.UI.VirtualGrid)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local RoomRemote = Bridgenet.ReferenceBridge("RoomRemote")

-- --------------------------------- Tables --------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local TITLES = { "SINGLE CASE", "PAIR CASE", "TRIO CASE" }

local RoomCase = {}
RoomCase.__index = RoomCase

function RoomCase.new()
	local self = setmetatable({}, RoomCase)
	self.Name = "RoomCase"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._janitor = Janitor.new()
	self._spec = nil :: any
	self._picked = {} :: { string }
	self._grid = nil :: any
	self._sel = nil :: number? -- (a piece: the chosen spot)
	self._spotButtons = {} :: { any }
	return (self :: any) :: UITypes.Controller
end

local function owned(): { [string]: number }
	local out = {}
	local ok, map = pcall(PlayerData.Inventory.Cards.Get)
	if ok and type(map) == "table" then
		for id, n in pairs(map) do -- (a proxy: pairs, not indexing)
			if type(n) == "number" and n > 0 then
				out[id] = n
			end
		end
	end
	return out
end

-- your cards, rarest first, then by member
local function list(cards: { [string]: number }): { string }
	local out = {}
	for id in cards do
		if Albums.Card(id) then
			table.insert(out, id)
		end
	end
	table.sort(out, function(a, b)
		local ra, rb = Albums.RarityRank((Albums.Card(a) :: any).Rarity.Key), Albums.RarityRank((Albums.Card(b) :: any).Rarity.Key)
		if ra ~= rb then
			return ra > rb
		end
		return a < b
	end)
	return out
end

function RoomCase:_paintSlots()
	local p = self._frame.Panel
	local slots = self._spec and self._spec.Slots or 1
	for i = 1, 3 do
		local s = p.Slots["S" .. i]
		s.Visible = i <= slots
		local id = self._picked[i]
		s.Card.Visible = id ~= nil
		s.Plus.Visible = id == nil
		s.Drop.Visible = id ~= nil
		if id then
			Photocard.Paint(s.Card, id, self._cards[id] or 1)
		end
	end
	-- (the row is centred under the name box for 1 or 2 slots; a piece with more shows the count)
	p.Slots.Visible = slots <= 3
	p.Slots.Position = UDim2.fromOffset(26 + (3 - math.min(slots, 3)) * 50, 160)
	p.Count.Text = `{#self._picked} / {slots} picked`
end

-- [[ A piece's spots, laid out as on it ]]

-- the spots placed to fit the panel's left side (their x / y on the piece, the card size × scale)
function RoomCase:_layoutSpots()
	local area = self._frame.Panel.Spots
	for _, b in self._spotButtons do
		b:Destroy()
	end
	self._spotButtons = {}
	local spots = self._piece.Piece.Spots
	if not spots then
		return
	end
	local CW, CH = 1.3, 1.77 -- (a FlexCard at scale 1)
	local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
	for _, sp in spots do
		local w, h = CW * sp[4], CH * sp[4]
		x0, x1 = math.min(x0, sp[1] - w / 2), math.max(x1, sp[1] + w / 2)
		y0, y1 = math.min(y0, sp[2] - h / 2), math.max(y1, sp[2] + h / 2)
	end
	local pad = 16
	local aw, ah = area.Size.X.Offset - pad * 2, area.Size.Y.Offset - pad * 2
	-- studs → pixels: as big as fits, but a card no bigger than its template
	local maxScale = 0
	for _, sp in spots do
		maxScale = math.max(maxScale, sp[4])
	end
	local k = math.min(aw / math.max(x1 - x0, 0.01), ah / math.max(y1 - y0, 0.01), 124 / (CH * maxScale) * 1.15)
	local cx, cy = area.Size.X.Offset / 2, area.Size.Y.Offset / 2
	for i, sp in spots do
		local b = self._spotTemplate:Clone()
		b.Name = "Spot" .. i
		b.Visible = true
		-- (a piece faces -Z: standing in front of it, its +x is on your left)
		b.Position = UDim2.fromOffset(cx - (sp[1] - (x0 + x1) / 2) * k, cy - (sp[2] - (y0 + y1) / 2) * k)
		b.Fit.Scale = (CH * sp[4] * k) / 128
		b.Number.Text = tostring(i)
		self._janitor:Add(b.Activated:Connect(function()
			self:_tapSpot(i)
		end))
		self._janitor:Add(b.Drop.Activated:Connect(function()
			if self._picked[i] ~= "" then
				Sounds.Play("Click")
				self._picked[i] = ""
				self:_paintSpots()
				self._grid:Refresh()
			end
		end))
		b.Parent = self._frame.Panel.Spots
		self._spotButtons[i] = b
	end
end

function RoomCase:_paintSpots()
	local n = 0
	for i, b in self._spotButtons do
		local id = self._picked[i]
		local has = id ~= nil and id ~= ""
		if has then
			n += 1
			Photocard.Paint(b.Card, id, self._cards[id] or 1)
		end
		b.Card.Visible = has
		b.Plus.Visible = not has
		b.Drop.Visible = has
		b.Pick.Visible = self._sel == i
	end
	local p = self._frame.Panel
	p.Tip.Text = if self._sel
		then `Spot {self._sel} chosen: tap a card to put it there, or another spot to swap. {n} / {#self._spotButtons} filled.`
		else `Tap a spot, then a card to put it there. Tap two spots to swap them. {n} / {#self._spotButtons} filled.`
end

function RoomCase:_tapSpot(i: number)
	Sounds.Play("Click")
	if self._sel == nil then
		self._sel = i
	elseif self._sel == i then
		self._sel = nil
	else
		local a = self._sel :: number
		self._picked[a], self._picked[i] = self._picked[i], self._picked[a]
		self._sel = nil
	end
	self:_paintSpots()
end

-- a card tapped: into the chosen spot (or the first empty one); tapped again, it comes out
function RoomCase:_pickSpot(id: string)
	local at = table.find(self._picked, id)
	local sel = self._sel
	if at and (sel == nil or sel == at) then
		self._picked[at] = ""
		self._sel = nil
	else
		local to = sel or table.find(self._picked, "")
		if not to then
			Notify.Toast(`This holds {#self._picked} {if #self._picked == 1 then "card" else "cards"}: tap a spot to swap one out`, { Kind = "Neutral" })
			return
		end
		if at then
			self._picked[at] = self._picked[to] -- (moved: whatever was there takes its old spot)
		end
		self._picked[to] = id
		self._sel = nil
	end
	Sounds.Play("Click")
	self:_paintSpots()
	self._grid:Refresh()
end

function RoomCase:_pick(id: string)
	if self._piece and self._piece.Piece.Spots then
		self:_pickSpot(id)
		return
	end
	local at = table.find(self._picked, id)
	if at then
		table.remove(self._picked, at)
	elseif #self._picked < self._spec.Slots then
		table.insert(self._picked, id)
	else
		Notify.Toast(`This holds {self._spec.Slots} {if self._spec.Slots == 1 then "card" else "cards"}`, { Kind = "Neutral" })
		return
	end
	Sounds.Play("Click")
	self:_paintSlots()
	self._grid:Refresh()
end

function RoomCase:Initialize(interface)
	self._interface = interface
	local frame = interface:ResolveFrame("Interface", "RoomCase")
	self._frame = frame
	frame.Visible = false
	ButtonScale.ApplyToDescendants(frame)
	local p = frame.Panel
	local j = self._janitor

	local scroll = p.Right.Cards
	self._grid = VirtualGrid.new(scroll, scroll.Item, {
		Make = function(item)
			ButtonScale.Apply(item)
			j:Add(item.Activated:Connect(function()
				local id = item:GetAttribute("Card")
				if type(id) == "string" then
					self:_pick(id)
				end
			end))
		end,
		Fill = function(item, id: string)
			item:SetAttribute("Card", id)
			local card = Albums.Card(id) :: any
			Photocard.Paint(item.Card, id, self._cards[id] or 1)
			item.Title.Text = card.Member.Name
			item.Line.Text = card.Rarity.Name
			local picked = table.find(self._picked, id) ~= nil
			item.Ring.Visible = picked
			item.Tick.Visible = picked
		end,
	})

	local function close()
		self._interface:Close(self.Name)
	end
	j:Add(p.Close.Activated:Connect(close))
	j:Add(frame.Dim.Activated:Connect(close))
	for i = 1, 3 do
		local s = p.Slots["S" .. i]
		j:Add(s.Drop.Activated:Connect(function()
			local id = self._picked[i]
			if id then
				self:_pick(id)
			end
		end))
	end
	j:Add(p.Clear.Activated:Connect(function()
		Sounds.Play("Click")
		if self._piece and self._piece.Piece.Spots then
			for i in self._picked do
				self._picked[i] = ""
			end
			self._sel = nil
			self:_paintSpots()
		else
			table.clear(self._picked)
			self:_paintSlots()
		end
		self._grid:Refresh()
	end))
	self._spotTemplate = p.Spots.Spot
	self._spotTemplate.Parent = nil
	j:Add(p.Save.Activated:Connect(function()
		if not self._spec or self._saving then
			return
		end
		if self._piece then
			Sounds.Play("Click")
			local done = table.clone(self._picked)
			while #done > 0 and done[#done] == "" do
				table.remove(done) -- (empty spots at the end aren't kept)
			end
			self._done = done
			close()
			return
		end
		self._saving = true
		p.Save.Text = "SAVING…"
		RoomRemote:Fire({ Action = "SetCase", Case = self._spec.Key, Cards = table.clone(self._picked), Name = p.CaseName.Text })
	end))
	-- (BridgeNet connections live as long as the client, like the other controllers')
	RoomRemote:Connect(function(packet)
		if type(packet) ~= "table" or packet.Message ~= "Room" or packet.Action ~= "SetCase" then
			return
		end
		self._saving = false
		p.Save.Text = "SAVE"
		if packet.Ok then
			Sounds.Play("Success")
			Notify.Toast("Case saved!", { Kind = "Success" })
			if self.State ~= "Inactive" then
				close()
			end
		elseif packet.Text then
			Notify.Toast(packet.Text, { Kind = "Error" })
		end
	end)
end

function RoomCase:_activatePiece(opts: any)
	self._piece = opts
	self._done = nil
	self._spec = { Key = "Piece", Slots = opts.Piece.Slots }
	-- your cards, less the copies on other pieces (the ones on this piece stay pickable)
	local cards = owned()
	for id, n in opts.Taken or {} do
		if cards[id] then
			cards[id] -= n
			if cards[id] <= 0 then
				cards[id] = nil
			end
		end
	end
	-- each spot keeps its card ("" = empty), so they stay where you put them
	self._picked = {}
	self._sel = nil
	local n = self._spec.Slots
	for i = 1, n do
		local id = (opts.Cards or {})[i]
		if type(id) == "string" and id ~= "" then
			self._picked[i] = id
			cards[id] = cards[id] or 1
		else
			self._picked[i] = ""
		end
	end
	self._cards = cards
	local p = self._frame.Panel
	p.Title.Text = string.upper(opts.Piece.Name)
	p.Sub.Text = `Pick up to {n} {if n == 1 then "card" else "cards"}. Displaying doesn't unpin them.`
	p.NameLabel.Visible = false
	p.CaseName.Visible = false
	local laid = opts.Piece.Spots ~= nil
	p.Spots.Visible = laid
	p.Tip.Visible = laid
	p.Count.Visible = not laid
	p.Slots.Visible = not laid
	if laid then
		self:_layoutSpots()
	end
	return list(cards)
end

function RoomCase:Activate(opts: any)
	if type(opts) == "table" and opts.Piece then
		local items = self:_activatePiece(opts)
		return self:_show(items)
	end
	self._piece = nil
	local p0 = self._frame.Panel
	p0.NameLabel.Visible = true
	p0.CaseName.Visible = true
	p0.Spots.Visible = false
	p0.Tip.Visible = false
	p0.Count.Visible = true
	local key = type(opts) == "table" and opts.Case or "Case1"
	local spec = nil
	for _, c in RoomConstants.CASES do
		if c.Key == key then
			spec = c
		end
	end
	self._spec = spec or RoomConstants.CASES[1]
	self._cards = owned()
	-- what's in it now (your own attributes, as everyone sees them)
	self._picked = {}
	for entry in string.gmatch(LOCAL_PLAYER:GetAttribute("RoomCases") or "", "[^;]+") do
		local k, rest = entry:match("^(%w+)=(.*)$")
		if k == self._spec.Key then
			for id in string.gmatch(rest, "[^,]+") do
				table.insert(self._picked, id)
			end
		end
	end
	local name = ""
	for entry in string.gmatch(LOCAL_PLAYER:GetAttribute("RoomNames") or "", "[^;]+") do
		local k, rest = entry:match("^(%w+)=(.*)$")
		if k == self._spec.Key then
			name = rest
		end
	end
	local p = self._frame.Panel
	p.Title.Text = TITLES[self._spec.Slots] or "CASE"
	p.Sub.Text = `Pick up to {self._spec.Slots} {if self._spec.Slots == 1 then "card" else "cards"}. Displaying doesn't unpin them.`
	p.CaseName.Text = name
	return self:_show(list(self._cards))
end

function RoomCase:_show(items: { string })
	local p = self._frame.Panel
	p.Right.Empty.Visible = #items == 0
	if self._piece and self._piece.Piece.Spots then
		self:_paintSpots()
	else
		self:_paintSlots()
	end
	self._saving = false
	p.Save.Text = "SAVE"

	self._frame.Visible = true
	-- (the grid lays its tiles out from the scroll's size: only once the frame is showing)
	self._grid:SetItems(items)
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
		self._grid:Refresh()
	end)
end

function RoomCase:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	local piece, done = self._piece, self._done
	self._piece, self._done = nil, nil
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
		if piece and piece.OnDone then
			piece.OnDone(done)
		end
	end)
end

function RoomCase:Destroy()
	self._janitor:Destroy()
end

return RoomCase
