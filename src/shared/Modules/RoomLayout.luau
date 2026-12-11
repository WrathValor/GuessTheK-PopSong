--| RoomLayout
-- A fan room's furniture layout (design board "116 · Fan room v2", Constants/FurnitureConstants):
-- what RoomService saves and checks, and what Decorate mode (RoomController) uses to place pieces
-- and colour the ghost green / red. A layout is a list of pieces:
--   { I = itemId, X, Z, R }            on the floor: X / Z the piece's middle (room space, GRID
--                                      steps), R quarter turns (0 = facing the door, +Z)
--   { I = itemId, W = "B"|"L"|"R", A, Y }   on a wall: A along it (x on the back wall, z on the
--                                      side walls), Y the piece's origin above the floor
--   … C = { cardId, … }                cards on its spots (item.Cards), in spot order
--   … P = { Main?, Trim?, Details? }   its paint (board 116, Paint): a colour ("RRGGBB") for any of
--                                      the parts it has (item.Parts); left out = as it comes
--   … L = { C?, X?, O? }               a light's LIGHT (board 121; items with a Lamp): colour
--                                      (FurnitureConstants.LIGHT.COLOURS; left out = as it comes),
--                                      effect (LIGHT.EFFECTS), O = 0 switched off
-- Ceiling pieces (item.Ceiling) are placed like floor pieces, hanging from the ceiling; wall
-- pieces that Turn have R = 1 when stood on end (turned about their middle).
-- Room space: the floor's top middle is (0, 0, 0); the back wall is at z = -D/2, the door's in
-- the front wall (+Z). Encoded as JSON with the same short keys.
-- The rules depend on the room (Constants/BuildConstants): its size, and its window (nothing
-- hangs over it). RoomLayout.Context(sizeKey, windowId) makes that; every check takes one
-- (left out: a Cosy room with the Wide window). backDoor: a doorway through the back wall is
-- kept clear too (ctx.Doors). ctx.Solid / Low / NoCeil (things built into a room, a sloped roof)
-- are empty for every room since the 3D agency was shelved.
-- The room's Build-mode picks (its style) live here too: { F, W = { B, L, R }, C, N, V, L, D, O,
-- G } (floor, walls, ceiling, window, view, light mood, dimmer step, ceiling lights on, lamp
-- glow: Constants/BuildConstants): DecodeStyle / EncodeStyle / StyleCost.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FurnitureConstants = require(ReplicatedStorage.Constants.FurnitureConstants)
local BuildConstants = require(ReplicatedStorage.Constants.BuildConstants)

local ITEMS = FurnitureConstants.ITEMS
local GRID = FurnitureConstants.GRID
local EPS = 0.01
local CURTAIN = 2.3 -- (the curtains hang this far either side of a window)

local RoomLayout = {}
RoomLayout.PAINT_SLOTS = { "Main", "Trim", "Details" } -- (the parts Paint recolours)

-- the room the rules are for: its size, the way in from the door (kept clear, shown on the
-- floor in Decorate mode) and the stretch of right wall the window takes
function RoomLayout.Context(sizeKey: string?, windowId: string?, backDoor: boolean?)
	local size = BuildConstants.SIZES[sizeKey or ""] or BuildConstants.SIZES[BuildConstants.DEFAULT_SIZE]
	local window = BuildConstants.WINDOWS[windowId or ""] or BuildConstants.WINDOWS.Wide
	local blocked = {}
	for _, h in window.Holes do
		table.insert(blocked, { A0 = h[1] - CURTAIN, A1 = h[2] + CURTAIN })
	end
	local door = { X0 = -size.W / 2 + 2, X1 = -size.W / 2 + 9.5, Z0 = size.D / 2 - 6, Z1 = size.D / 2 }
	local doors = { door }
	local back = {}
	if backDoor then
		table.insert(doors, { X0 = door.X0, X1 = door.X1, Z0 = -size.D / 2, Z1 = -size.D / 2 + 6, Back = true })
		table.insert(back, { A0 = -size.W / 2 + 2, A1 = -size.W / 2 + 8 })
	end
	local walls = { R = blocked, B = back, L = {} }
	return {
		Size = if BuildConstants.SIZES[sizeKey or ""] then sizeKey else BuildConstants.DEFAULT_SIZE,
		W = size.W,
		D = size.D,
		H = size.H,
		Max = size.Max,
		Door = door,
		Doors = doors,
		Blocked = walls,
		Solid = {},
	}
end
local DEFAULT = RoomLayout.Context()

local function snap(v: number): number
	return math.floor(v / GRID + 0.5) * GRID
end
RoomLayout.Snap = snap

-- the piece's pose in room space
function RoomLayout.CFrame(e, ctx): CFrame
	ctx = ctx or DEFAULT
	local turn = CFrame.Angles(0, 0, (e.R or 0) * math.pi / 2)
	if e.W == "B" then
		return CFrame.new(e.A, e.Y, -ctx.D / 2) * CFrame.Angles(0, math.pi, 0) * turn
	elseif e.W == "L" then
		return CFrame.new(-ctx.W / 2, e.Y, e.A) * CFrame.Angles(0, -math.pi / 2, 0) * turn
	elseif e.W == "R" then
		return CFrame.new(ctx.W / 2, e.Y, e.A) * CFrame.Angles(0, math.pi / 2, 0) * turn
	end
	local item = ITEMS[e.I]
	local y = if item and item.Ceiling then ctx.H else 0
	return CFrame.new(e.X, y, e.Z) * CFrame.Angles(0, math.pi + (e.R or 0) * math.pi / 2, 0)
end

-- the box a piece takes up: floor pieces { x0, x1, z0, z1 }, wall pieces { a0, a1, y0, y1 }
function RoomLayout.Box(e)
	local item = ITEMS[e.I]
	local w, d, h = item.Size[1], item.Size[2], item.Size[3]
	if e.W then
		local y0 = e.Y + (item.Bottom or 0)
		if (e.R or 0) == 1 then
			-- (stood on end about its pivot: Turn pieces are centred on it)
			return { A0 = e.A - h / 2, A1 = e.A + h / 2, Y0 = e.Y - w / 2, Y1 = e.Y + w / 2 }
		end
		return { A0 = e.A - w / 2, A1 = e.A + w / 2, Y0 = y0, Y1 = y0 + h }
	end
	if (e.R or 0) % 2 == 1 then
		w, d = d, w
	end
	return { X0 = e.X - w / 2, X1 = e.X + w / 2, Z0 = e.Z - d / 2, Z1 = e.Z + d / 2 }
end

local function overlap(a0, a1, b0, b1): boolean
	return a0 < b1 - EPS and b0 < a1 - EPS
end

-- does piece e fit where it is, given the others? → ok, why?
function RoomLayout.Fits(e, others: { any }?, ctx): (boolean, string?)
	ctx = ctx or DEFAULT
	local item = ITEMS[e.I]
	if not item then
		return false, "Unknown piece"
	end
	local b = RoomLayout.Box(e)
	if e.W then
		if not item.Wall then
			return false, "That goes on the floor"
		end
		local len = if e.W == "B" then ctx.W else ctx.D
		local low, high = if item.Led then 0.05 else 0.4, if item.Led then ctx.H - 0.02 else ctx.H - 0.5 -- (LEDs go right up to the ceiling)
		if ctx.Low and ctx.Low[e.W] then
			high = math.min(high, ctx.Low[e.W]) -- (under a sloped roof)
		end
		if b.A0 < -len / 2 - EPS or b.A1 > len / 2 + EPS or b.Y0 < low - EPS or b.Y1 > high + EPS then
			return false, "Doesn't fit there"
		end
		for _, z in ctx.Blocked[e.W] or {} do
			if overlap(b.A0, b.A1, z.A0, z.A1) then
				return false, "Nothing can hang there"
			end
		end
	else
		if item.Wall then
			return false, "That goes on a wall"
		end
		if b.X0 < -ctx.W / 2 - EPS or b.X1 > ctx.W / 2 + EPS or b.Z0 < -ctx.D / 2 - EPS or b.Z1 > ctx.D / 2 + EPS then
			return false, "Doesn't fit there"
		end
		for _, door in ctx.Doors do
			if not item.Rug and not item.Ceiling and overlap(b.X0, b.X1, door.X0, door.X1) and overlap(b.Z0, b.Z1, door.Z0, door.Z1) then
				return false, "Keep the door clear"
			end
		end
		for _, z in ctx.Solid or {} do
			if (z.Ceil or not item.Ceiling) and overlap(b.X0, b.X1, z.X0, z.X1) and overlap(b.Z0, b.Z1, z.Z0, z.Z1) then
				return false, "Something's built there"
			end
		end
		if item.Ceiling then
			for _, z in ctx.NoCeil or {} do
				if overlap(b.X0, b.X1, z.X0, z.X1) and overlap(b.Z0, b.Z1, z.Z0, z.Z1) then
					return false, "The roof's too low there"
				end
			end
		end
	end
	for _, o in others or {} do
		if o == e or (o.W or "") ~= (e.W or "") then
			continue
		end
		local oi = ITEMS[o.I]
		if not oi then
			continue
		end
		if not e.W and ((oi.Rug or false) ~= (item.Rug or false) or (oi.Ceiling or false) ~= (item.Ceiling or false)) then
			continue -- (rugs only bump into rugs, ceiling lights into ceiling lights)
		end
		local c = RoomLayout.Box(o)
		if e.W then
			if overlap(b.A0, b.A1, c.A0, c.A1) and overlap(b.Y0, b.Y1, c.Y0, c.Y1) then
				return false, "Something's in the way"
			end
		elseif overlap(b.X0, b.X1, c.X0, c.X1) and overlap(b.Z0, b.Z1, c.Z0, c.Z1) then
			return false, "Something's in the way"
		end
	end
	return true
end

-- a clean copy of one piece from untrusted data, or nil
local function clean(e: any)
	if type(e) ~= "table" or type(e.I) ~= "string" or not ITEMS[e.I] then
		return nil
	end
	local item = ITEMS[e.I]
	local out = { I = e.I }
	if item.Wall then
		if e.W ~= "B" and e.W ~= "L" and e.W ~= "R" then
			return nil
		end
		local a, y = tonumber(e.A), tonumber(e.Y)
		if not a or not y or a ~= a or y ~= y then
			return nil
		end
		out.W, out.A, out.Y = e.W, snap(a), snap(y)
		if item.Turn and tonumber(e.R) and math.floor(tonumber(e.R) :: number) % 2 == 1 then
			out.R = 1
		end
	else
		local x, z, r = tonumber(e.X), tonumber(e.Z), tonumber(e.R) or 0
		if not x or not z or x ~= x or z ~= z then
			return nil
		end
		out.X, out.Z, out.R = snap(x), snap(z), math.floor(r) % 4
	end
	if item.Cards and type(e.C) == "table" then
		local cards = {}
		for i = 1, #item.Cards do
			local id = e.C[i]
			cards[i] = if type(id) == "string" and #id > 0 and #id <= 80 then id else ""
		end
		while #cards > 0 and cards[#cards] == "" do
			table.remove(cards)
		end
		if #cards > 0 then
			out.C = cards
		end
	end
	if item.Lamp and type(e.L) == "table" then
		local light = FurnitureConstants.LIGHT
		local c, x = tonumber(e.L.C), tonumber(e.L.X)
		local l, any = {}, false
		if c and c >= 1 and c <= #light.COLOURS then
			l.C, any = math.floor(c), true
		end
		if x and x >= 2 and x <= #light.EFFECTS then
			l.X, any = math.floor(x), true
		end
		if e.L.O == 0 then
			l.O, any = 0, true
		end
		if any then
			out.L = l
		end
	end
	if type(e.P) == "table" then
		local paint, any = {}, false
		for _, slot in RoomLayout.PAINT_SLOTS do
			local hex = e.P[slot]
			if item.Parts[slot] and type(hex) == "string" and string.match(hex, "^%x%x%x%x%x%x$") then
				paint[slot] = string.upper(hex)
				any = true
			end
		end
		if any then
			out.P = paint
		end
	end
	return out
end
RoomLayout.Clean = clean

-- untrusted list → clean pieces (bad ones dropped), at most `max` (MAX_ITEMS)
function RoomLayout.CleanAll(list: any, max: number?): { any }
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, e in list do
		local c = clean(e)
		if c then
			table.insert(out, c)
			if #out >= (max or FurnitureConstants.MAX_ITEMS) then
				break
			end
		end
	end
	return out
end

-- every piece fits? → ok, why?, the piece that doesn't
function RoomLayout.Check(list: { any }, ctx): (boolean, string?, number?)
	ctx = ctx or DEFAULT
	if #list > ctx.Max then
		return false, `This room holds {ctx.Max} pieces`, #list
	end
	for i, e in list do
		local ok, why = RoomLayout.Fits(e, list, ctx)
		if not ok then
			return false, why, i
		end
	end
	return true
end

-- how many of each piece the layout uses
function RoomLayout.Counts(list: { any }): { [string]: number }
	local n = {}
	for _, e in list do
		n[e.I] = (n[e.I] or 0) + 1
	end
	return n
end

-- coins to buy what the layout uses beyond what's owned → total, { [id] = how many to buy }
function RoomLayout.Cost(list: { any }, owned: { [string]: number }): (number, { [string]: number })
	local total, buy = 0, {}
	for id, n in RoomLayout.Counts(list) do
		local extra = n - (owned[id] or 0)
		if extra > 0 then
			buy[id] = extra
			total += extra * ITEMS[id].Price
		end
	end
	return total, buy
end

function RoomLayout.Encode(list: { any }): string
	return HttpService:JSONEncode(list)
end

function RoomLayout.Decode(text: string?): { any }
	if type(text) ~= "string" or text == "" then
		return {}
	end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, text)
	return if ok then RoomLayout.CleanAll(list) else {}
end

-- the starter room (new players, and anyone from before v2: the old cases' cards move onto the
-- glass case, the pedestal and the triple frame)
function RoomLayout.Starter(oldCases: { [string]: string }?): { any }
	local list = {}
	local moved = { GlassCase = "Case2", CardPedestal = "Case1", TripleFrame = "Case3" }
	for _, s in FurnitureConstants.STARTER do
		local e = if s.W then { I = s.I, W = s.W, A = s.X, Y = s.Y } else { I = s.I, X = s.X, Z = s.Z, R = s.R }
		local key = moved[s.I]
		if key and oldCases and oldCases[key] then
			local cards = {}
			for id in string.gmatch(oldCases[key], "[^,]+") do
				table.insert(cards, id)
			end
			e.C = cards
		end
		table.insert(list, clean(e))
	end
	return list
end

-- what the starter room gives you to own
function RoomLayout.StarterOwned(): { [string]: number }
	local n = {}
	for id, item in ITEMS do
		if item.Starter then
			n[id] = item.Starter
		end
	end
	return n
end

-- [[ The room's style (Build mode) ]]

local function option(slot: string, id: any)
	return if type(id) == "string" then BuildConstants.BY_ID[slot][id] else nil
end

-- untrusted / saved style → a full, clean one (anything unknown falls back to the default)
function RoomLayout.CleanStyle(s: any)
	local d = BuildConstants.DEFAULT_STYLE
	s = if type(s) == "table" then s else {}
	local walls = if type(s.W) == "table" then s.W else {}
	local function step(v: any, n: number, default: number): number
		return if type(v) == "number" and v == v and v >= 1 and v <= n then math.floor(v) else default
	end
	-- the dimmer (an old save's three-step B: 1, 3, 5)
	local dim = if s.D ~= nil then step(s.D, #BuildConstants.BRIGHT, d.D) elseif type(s.B) == "number" then ({ 1, 3, 5 })[step(s.B, 3, 2)] else d.D
	return {
		F = if option("Floor", s.F) then s.F else d.F,
		W = {
			B = if option("Wall", walls.B) then walls.B else d.W.B,
			L = if option("Wall", walls.L) then walls.L else d.W.L,
			R = if option("Wall", walls.R) then walls.R else d.W.R,
		},
		C = if option("Ceiling", s.C) then s.C else d.C,
		N = if option("Window", s.N) then s.N else d.N,
		V = if option("View", s.V) then s.V else d.V,
		L = if option("Light", s.L) then s.L else d.L,
		D = dim,
		O = if s.O == 0 then 0 else 1,
		G = if table.find(BuildConstants.LAMP_GLOW, s.G) then s.G else d.G,
	}
end

function RoomLayout.DecodeStyle(text: string?)
	if type(text) ~= "string" or text == "" then
		return RoomLayout.CleanStyle(nil)
	end
	local ok, s = pcall(HttpService.JSONDecode, HttpService, text)
	return RoomLayout.CleanStyle(if ok then s else nil)
end

function RoomLayout.EncodeStyle(s): string
	return HttpService:JSONEncode(RoomLayout.CleanStyle(s))
end

-- every option a style uses, as { slot, id }
function RoomLayout.StyleUses(s): { { string } }
	local seen, out = {}, {}
	local function add(slot: string, id: string)
		local key = BuildConstants.Key(slot, id)
		if not seen[key] then
			seen[key] = true
			table.insert(out, { slot, id })
		end
	end
	add("Floor", s.F)
	add("Wall", s.W.B)
	add("Wall", s.W.L)
	add("Wall", s.W.R)
	add("Ceiling", s.C)
	add("Window", s.N)
	add("View", s.V)
	add("Light", s.L)
	return out
end

-- coins for the options a style uses that aren't owned (starters are free) → total, { keys }
-- (free: a style whose options come with the room: an agency building's own finishes)
function RoomLayout.StyleCost(s, owned: { [string]: number }, free: any?): (number, { string })
	local total, buy = 0, {}
	local given = {}
	if free then
		for _, use in RoomLayout.StyleUses(free) do
			given[BuildConstants.Key(use[1], use[2])] = true
		end
	end
	for _, use in RoomLayout.StyleUses(s) do
		local o = BuildConstants.BY_ID[use[1]][use[2]]
		local key = BuildConstants.Key(use[1], use[2])
		if not o.Starter and o.Price > 0 and (owned[key] or 0) <= 0 and not given[key] then
			total += o.Price
			table.insert(buy, key)
		end
	end
	return total, buy
end

return RoomLayout
