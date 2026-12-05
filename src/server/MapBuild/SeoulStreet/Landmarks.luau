--| SeoulStreet · Landmarks
-- The one-off set pieces and the street furniture layout:
--   Gateway      the arch into the street, with the welcome plaza behind it
--   Streetscape  lamps, trees, utility poles and wires, benches, bins along both pavements
--   Plaza        the tree plaza: screen gantry, leaderboard lights, the lighting rig over the duel
--                stages, benches, food carts
--   SwapPark     the pergola pocket park in front of the Swap Spot
-- Each function returns a Model. Positions and text come from Config.

local Kit = require(script.Parent.Kit)
local Config = require(script.Parent.Config)
local Signs = require(script.Parent.Signs)
local Props = require(script.Parent.Props)

local Landmarks = {}

local P = Config.Palette
local S = Config.Street
local M = Enum.Material
local V3 = Vector3.new
local rad = math.rad
local TOP = S.SidewalkHeight

local function newModel(name: string)
	local model = Instance.new("Model")
	model.Name = name
	return model, Kit.pen(model, Config.Origin)
end

-- A pen at a Config { x, z, yaw } spot, standing on the pavement.
local function spot(pen, at, y: number?)
	return pen:at(CFrame.new(at[1], y or TOP, at[2]) * CFrame.Angles(0, rad(at[3] or 0), 0))
end

local function extras(pen, list, seed: number)
	local rng = Random.new(seed)
	for _, extra in list do
		local options = table.clone(extra)
		options.Rng = rng
		Props.place(spot(pen, extra.At), extra.Kind, options)
	end
end

--| Gateway and welcome plaza

function Landmarks.Gateway(): Model
	local model, pen = newModel("Gateway")
	local welcome = Config.Welcome
	local gate = welcome.Gateway
	local span, height = gate.HalfSpan, gate.Height
	-- drawn across the street: local X runs along world Z, local +Z looks west at the plaza
	local g = pen:at(CFrame.new(gate.X, TOP, 0) * CFrame.Angles(0, rad(-90), 0))

	for _, side in { -1, 1 } do
		local x = side * span
		g:box("ColumnPlinth", V3(3.4, 3, 3.4), V3(x, 1.5, 0), P.Curb, M.Granite, { CanCollide = true })
		g:box("Column", V3(2, height - 3, 2), V3(x, 3 + (height - 3) / 2, 0), gate.Column, M.SmoothPlastic, { CastShadow = true, CanCollide = true })
		for index, colour in gate.Bands do
			g:box("ColumnBand", V3(2.16, 0.5, 2.16), V3(x, height - 0.6 - index * 0.75, 0), colour, M.SmoothPlastic)
		end
		g:box("ColumnCap", V3(3.2, 0.6, 3.2), V3(x, height + 0.3, 0), P.Ink, M.SmoothPlastic)
		local uplight = g:box("Uplight", V3(1, 0.3, 1), V3(x - side * 2.6, 0.15, 1.8), P.Steel, M.Metal)
		Kit.light(uplight, "SpotLight", { Face = Enum.NormalId.Top, Angle = 50, Range = 28, Brightness = 2.6, Color = P.LampWarm, Shadows = false })
	end

	-- the truss: a straight bottom chord, an arched top chord, hangers between
	local chordY = height + 0.9
	g:box("BottomChord", V3(span * 2 + 3.2, 0.6, 1.2), V3(0, chordY, 0), P.Ink, M.Metal, { CastShadow = true })
	local segments = 10
	local function arch(t: number): Vector3
		return V3(-span + span * 2 * t, chordY + 0.6 + gate.Rise * math.sin(t * math.pi), 0)
	end
	for index = 1, segments do
		g:rod("ArchChord", arch((index - 1) / segments), arch(index / segments), 0.6, P.Ink, M.Metal)
		if index < segments then
			local top = arch(index / segments)
			g:rod("ArchHanger", top, V3(top.X, chordY, 0), 0.3, P.Ink, M.Metal)
		end
	end

	-- the name, boxed and mounted on both sides of the truss
	local signY = chordY + 0.5 + gate.Rise / 2
	local front = Signs.box(g, "GateName", span * 1.2, gate.Rise - 0.6, 0.5, V3(0, signY, 0.5), gate.Front)
	Kit.light(front, "SurfaceLight", { Face = Enum.NormalId.Back, Angle = 120, Range = 20, Brightness = 0.6, Color = gate.Front.Fg, Shadows = false })
	Signs.box(g:at(CFrame.Angles(0, math.pi, 0)), "GateNameBack", span * 1.2, gate.Rise - 0.6, 0.5, V3(0, signY, 0.5), gate.Back)

	-- cheongsachorong lanterns (red over blue) hung from the bottom chord
	for _, x in { -14, -8.5, -3, 3, 8.5, 14 } do
		local drop = chordY - 0.3
		g:rod("LanternCord", V3(x, drop, 0), V3(x, drop - 1.3, 0), 0.06, P.Ink, M.SmoothPlastic)
		g:cyl("LanternTop", 0.9, 1.15, V3(x, drop - 1.75, 0), "D9463C", M.Neon, { Transparency = 0.3 })
		g:cyl("LanternBottom", 0.9, 1.15, V3(x, drop - 2.65, 0), "3F6FD0", M.Neon, { Transparency = 0.3 })
		g:cyl("LanternRim", 0.14, 1.25, V3(x, drop - 1.25, 0), P.Ink, M.SmoothPlastic)
		g:rod("LanternTassel", V3(x, drop - 3.1, 0), V3(x, drop - 3.9, 0), 0.1, "D9463C", M.Fabric)
	end

	-- plaza furniture
	for index, at in welcome.Lamps do
		Props.lamp(spot(pen, { at[1], at[2], if at[2] < 0 then 0 else 180 }), { Height = 18, Banner = if index % 2 == 0 then P.Pink else P.Lilac })
	end
	local rng = Random.new(31)
	for _, at in welcome.Trees do
		Props.tree(spot(pen, at), { Rng = rng, Tree = "blossom", Uplight = "FFD9E8" })
	end
	extras(pen, welcome.Extras, 32)
	return model
end

--| Streetscape

function Landmarks.Streetscape(): Model
	local model, pen = newModel("Streetscape")
	local scape = Config.Streetscape
	local rng = Random.new(11)

	for _, x in scape.Lamps.North do
		Props.lamp(spot(pen, { x, -scape.LampZ, 0 }), {})
	end
	for _, x in scape.Lamps.South do
		Props.lamp(spot(pen, { x, scape.LampZ, 180 }), {})
	end
	-- keep trees out from in front of the landmark shops (plus a little margin for the canopy)
	local function clear(side: string, x: number): boolean
		for _, lot in Config.Lots do
			if lot.Landmark and lot.Side == side and math.abs(x - lot.X) < lot.Width / 2 + 4 then
				warn(string.format("SeoulStreet: skipped the tree at X %d, it would cover %s", x, lot.Name))
				return false
			end
		end
		return true
	end
	for _, x in scape.Trees.North do
		if clear("N", x) then
			Props.tree(spot(pen, { x, -scape.TreeZ, 0 }), { Rng = rng })
		end
	end
	for _, x in scape.Trees.South do
		if clear("S", x) then
			Props.tree(spot(pen, { x, scape.TreeZ, 0 }), { Rng = rng })
		end
	end

	-- utility poles on the north pavement, wired to each other and across to the south side
	local previous
	for index, x in scape.Poles do
		local height = 27
		Props.utilityPole(spot(pen, { x, -scape.PoleZ, 0 }), { Height = height })
		local top = V3(x, TOP + height - 1.5, -scape.PoleZ)
		if previous then
			Props.wires(pen, previous, top)
		end
		if index % 2 == 1 then
			pen:rod("Cable", top - V3(0, 2.5, 0), V3(x + 6, TOP + height - 6, S.FacadeZ + 0.3), 0.09, P.Ink, M.SmoothPlastic)
		end
		previous = top
	end

	extras(pen, scape.Extras, 12)
	return model
end

--| Plaza

function Landmarks.Plaza(): Model
	local model, pen = newModel("PlazaDressing")
	local plaza = Config.Plaza
	local cx, cz = plaza.Centre[1], plaza.Centre[2]

	for _, at in plaza.Lamps do
		Props.lamp(spot(pen, { at[1], at[2], if at[2] < 0 then 0 else 180 }), { Height = 21, Double = true, Banner = P.Blue })
	end
	for index = 0, plaza.Benches - 1 do
		local angle = rad(30 + index * 360 / plaza.Benches)
		local position = V3(cx + math.cos(angle) * plaza.BenchRadius, TOP, cz + math.sin(angle) * plaza.BenchRadius)
		local facing = CFrame.lookAt(position, V3(cx, TOP, cz)) * CFrame.Angles(0, math.pi, 0)
		Props.bench(pen:at(facing), { Width = 7 })
	end
	extras(pen, plaza.Extras, 21)

	-- the gantry the big screen hangs on: two lattice masts, beams, stand-offs back to the building
	local screen = plaza.Screen
	local faceX = screen.X - 0.4 -- just behind the screen
	local halfW, bottom, topY = screen.Width / 2 + 1.6, screen.Y - screen.Height / 2 - 1.4, screen.Y + screen.Height / 2 + 1.4
	local g = pen:group("ScreenGantry")
	for _, side in { -1, 1 } do
		local z = side * halfW
		for _, dx in { 0, 2.2 } do
			g:box("MastLeg", V3(0.5, topY - TOP, 0.5), V3(faceX + dx, TOP + (topY - TOP) / 2, z), P.Steel, M.Metal, { CastShadow = true })
		end
		local levels = 7
		for level = 0, levels - 1 do
			local y0 = TOP + (topY - TOP) * level / levels
			local y1 = TOP + (topY - TOP) * (level + 1) / levels
			local a, b = if level % 2 == 0 then 0 else 2.2, if level % 2 == 0 then 2.2 else 0
			g:rod("MastBrace", V3(faceX + a, y0, z), V3(faceX + b, y1, z), 0.25, P.Steel, M.Metal)
		end
		g:box("MastFoot", V3(4, 0.6, 2), V3(faceX + 1.1, TOP + 0.3, z), P.Curb, M.Granite)
	end
	for _, y in { bottom, topY } do
		g:box("GantryBeam", V3(0.6, 0.6, halfW * 2 + 1), V3(faceX + 0.3, y, 0), P.Steel, M.Metal, { CastShadow = true })
		for z = -halfW + 6, halfW - 6, 12 do
			g:box("StandOff", V3(3.4, 0.35, 0.35), V3(faceX + 1.7, y, z), P.Steel, M.Metal)
		end
	end
	g:box("Catwalk", V3(2, 0.2, halfW * 2 - 2), V3(faceX - 1.7, bottom + 0.1, 0), P.Steel, M.DiamondPlate)
	g:box("CatwalkRail", V3(0.14, 0.14, halfW * 2 - 2), V3(faceX - 2.6, bottom + 3, 0), P.SteelLight, M.Metal)
	for z = -halfW + 2, halfW - 2, 8 do
		g:box("CatwalkPost", V3(0.14, 3, 0.14), V3(faceX - 2.6, bottom + 1.5, z), P.SteelLight, M.Metal)
	end
	local glow = g:box("ScreenGlow", V3(0.2, 0.2, 0.2), V3(faceX - 12, screen.Y - 6, 0), P.Blue, M.SmoothPlastic, { Transparency = 1 })
	Kit.light(glow, "PointLight", { Range = 60, Brightness = 0.55, Color = "BFD9FF", Shadows = false })

	-- each duel stage gets just a thin ring of its colour on the ground round it
	local stages = plaza.Stages
	for index, angle in stages.Angles do
		local a = math.rad(angle)
		local centre = V3(cx + math.cos(a) * stages.Radius, TOP, cz + math.sin(a) * stages.Radius)
		local colour = Kit.color(stages.Colours[(index - 1) % #stages.Colours + 1])
		local flat = { CastShadow = false, CanCollide = false, CanQuery = false }
		local ring = table.clone(flat)
		ring.Transparency = 0.45
		pen:cyl("StageRing", 0.05, 26.6, centre + V3(0, 0.03, 0), colour, M.Neon, ring)
		pen:cyl("StageRingInner", 0.06, 25.8, centre + V3(0, 0.035, 0), P.PlazaPaver, M.Pavement, flat)
	end

	-- the leaderboards are lit from the ground, so their frames don't have to glow
	local u = pen:group("LeaderboardLights")
	for _, z in { -28, -9, 9, 28 } do
		local base = CFrame.new(plaza.BoardsX - 6.5, TOP + 0.5, z) * CFrame.Angles(0, rad(-90), 0) * CFrame.Angles(rad(55), 0, 0)
		u:box("UplightFoot", V3(1.6, 0.3, 1.6), V3(plaza.BoardsX - 6.5, TOP + 0.15, z), P.Steel, M.Metal)
		local head = u:box("Uplight", V3(1, 0.7, 1.1), base, P.Ink, M.Metal)
		Kit.light(head, "SpotLight", { Face = Enum.NormalId.Front, Angle = 70, Range = 30, Brightness = 0.9, Color = "EAF0FF", Shadows = false })
	end
	return model
end

--| Swap Spot pocket park

function Landmarks.SwapPark(): Model
	local model, pen = newModel("SwapPark")
	local park = Config.SwapPark
	local deckTop = TOP + 0.25
	local x0, x1, z0, z1 = park.X0 + 4, park.X1 - 4, park.Z0 + 5, park.Z1 - 7
	local d = pen:at(V3(0, deckTop, 0))

	-- pergola
	for _, x in { x0, (x0 + x1) / 2, x1 } do
		for _, z in { z0, z1 } do
			d:box("PergolaPost", V3(0.6, 10, 0.6), V3(x, 5, z), P.WoodDark, M.Wood, { CanCollide = true, CastShadow = true })
		end
	end
	for _, z in { z0, z1 } do
		d:box("PergolaBeam", V3(x1 - x0 + 3, 0.5, 0.5), V3((x0 + x1) / 2, 10.25, z), P.WoodDark, M.Wood)
	end
	for x = x0, x1, (x1 - x0) / 8 do
		d:box("PergolaSlat", V3(0.3, 0.4, z1 - z0 + 3), V3(x, 10.7, (z0 + z1) / 2), P.Wood, M.Wood, { CastShadow = true })
	end
	Props.festoon(d, V3(x0, 9.6, z0), V3(x1, 9.6, z0), 9, 1)
	Props.festoon(d, V3(x0, 9.6, z1), V3(x1, 9.6, z1), 9, 1)
	local glow = d:box("PergolaLight", V3(0.6, 0.3, 0.6), V3((x0 + x1) / 2, 9.9, (z0 + z1) / 2), P.LampWarm, M.Neon)
	Kit.light(glow, "PointLight", { Range = 26, Brightness = 0.9, Color = P.LampWarm, Shadows = false })

	-- two trading tables with benches either side
	for _, x in { (x0 * 3 + x1) / 4, (x0 + x1 * 3) / 4 } do
		local z = (z0 + z1) / 2
		d:box("TradeTable", V3(6, 0.3, 2.6), V3(x, 2.5, z), P.Wood, M.WoodPlanks, { CanCollide = true })
		d:box("TradeTableLegs", V3(5.2, 2.4, 0.4), V3(x, 1.2, z), P.WoodDark, M.Wood)
		for index, colour in { P.Pink, P.Blue, P.Yellow, P.Mint } do
			d:box("Card", V3(0.7, 0.04, 1), CFrame.new(x - 2 + index * 0.9, 2.68, z + (index % 2 - 0.5) * 0.7) * CFrame.Angles(0, rad(index * 23), 0), colour, M.SmoothPlastic)
		end
		Props.bench(d:at(V3(x, 0, z - 2.9)), { Width = 6 })
		Props.bench(d:at(CFrame.new(x, 0, z + 2.9) * CFrame.Angles(0, math.pi, 0)), { Width = 6 })
	end

	-- a cork board of cards people want to swap (no words, just the cards)
	local board = pen:at(CFrame.new(park.X0 + 1.6, deckTop, (park.Z0 + park.Z1) / 2) * CFrame.Angles(0, rad(90), 0))
	for _, x in { -4.4, 4.4 } do
		board:box("BoardPost", V3(0.4, 8.6, 0.4), V3(x, 4.3, 0), P.WoodDark, M.Wood)
	end
	board:box("CorkBoard", V3(8.4, 5, 0.3), V3(0, 5.4, 0), "B98A5A", M.Cardboard)
	board:box("BoardRoof", V3(9.6, 0.3, 1.6), V3(0, 8.4, 0.3), "2E2A3A", M.Slate)
	local rng = Random.new(5)
	for row = 0, 2 do
		for column = 0, 5 do
			if rng:NextNumber() < 0.85 then
				board:box("PinnedCard", V3(0.95, 1.35, 0.05), CFrame.new(-3.2 + column * 1.28, 3.9 + row * 1.5, 0.19) * CFrame.Angles(0, 0, rad(rng:NextNumber(-7, 7))), Kit.pick(rng, { P.Pink, P.Lilac, P.Blue, P.Mint, P.Yellow, P.Cream }), M.SmoothPlastic)
			end
		end
	end

	-- planters along the pavement edge, leaving two ways in
	for _, x in { park.X0 + 5, (park.X0 + park.X1) / 2, park.X1 - 5 } do
		Props.planter(pen:at(V3(x, TOP, park.Z0 + 1.2)), { Rng = rng, Width = 7, Colour = P.WoodDark })
	end
	return model
end

return Landmarks
