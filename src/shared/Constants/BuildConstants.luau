--| BuildConstants
-- Build mode for fan rooms (design board "117 · Fan room · Build mode"): the room itself, not
-- what's in it. Engine/RoomService saves your picks (Inventory.RoomStyle) and size
-- (Inventory.RoomSize); every client dresses each room from them (RoomController/Style).
--   SIZES     the three rooms (studs inside): Cosy is everyone's first; Big and Huge cost coins
--             and a level, bought at once (RoomRemote "BuySize"), and hold more pieces
--   OPTIONS   per slot (Floor, Wall, Ceiling, Window, View, Light), each option:
--               Name, Price (0 = free), Starter (owned by everyone), Swatch (its tile: a colour
--               or Image) and what it does (Material + Colour, a Texture, extra parts, …)
--             Walls: one buy covers every wall; each wall (B / L / R) can wear a different one,
--             and the front wall follows the left one.
--   BRIGHT    the dimmer's five steps (free; style D). Lights also has CEILING LIGHTS (the room's
--             spots and every ceiling light piece on / off: style O) and LAMP_GLOW (lamps and
--             neon pieces: their own colour, the mood's, or off: style G), both free (design
--             boards "120 · Fan room · lights & LEDs" and 121). LED pieces and ceiling lights
--             are furniture (FurnitureConstants: Ceiling, LEDs)
-- (Floor Concrete / Polished / OfficeCarpet, Wall Block / OldBrick / Office, Ceiling Pipes /
-- Trusses / Grid: industrial and office finishes, free for everyone)
-- An option you don't own yet is bought when you SAVE (like furniture), its owned key
-- "b.<Slot letter>.<Id>" in Inventory.RoomOwned.

local TEX = {
	WallStripes = "rbxassetid://85906635829244",
	WallHearts = "rbxassetid://85140036599075",
	WallFade = "rbxassetid://71747567348858",
	FloorChecker = "rbxassetid://97850331538376",
	FloorHerringbone = "rbxassetid://131792986150992",
	CeilStars = "rbxassetid://124154113484163",
}

local SIZES = {
	Cosy = { Name = "Cosy", W = 24, D = 20, H = 12, Max = 45, Price = 0, Level = 1 },
	Big = { Name = "Big", W = 30, D = 24, H = 13, Max = 60, Price = 25000, Level = 10 },
	Huge = { Name = "Huge", W = 36, D = 28, H = 14, Max = 80, Price = 75000, Level = 25 },
}
local SIZE_ORDER = { "Cosy", "Big", "Huge" }

-- windows on the right wall: holes { z0, z1, y0, y1 } (z along the wall, 0 = its middle)
local WINDOWS = {
	Wide = { Holes = { { -4.5, 4.5, 3.8, 9.8 } } },
	Tall = { Holes = { { -4.5, -1.5, 2.5, 10.5 }, { 1.5, 4.5, 2.5, 10.5 } } },
	Picture = { Holes = { { -6.5, 6.5, 3, 10 } } },
	None = { Holes = {} },
}

local OPTIONS = {
	Floor = {
		{ Id = "Oak", Name = "Light oak", Price = 0, Starter = true, Swatch = "D9B48A", Material = "WoodPlanks", Colour = "D9B48A" },
		{ Id = "Walnut", Name = "Walnut", Price = 1500, Swatch = "7A5032", Material = "WoodPlanks", Colour = "8A5A38" },
		{ Id = "Carpet", Name = "Lilac carpet", Price = 1500, Swatch = "C9B8FF", Material = "Carpet", Colour = "C9B8FF" },
		{ Id = "Tiles", Name = "Pink tiles", Price = 2000, Swatch = "FFD3E4", Material = "CeramicTiles", Colour = "FFD3E4" },
		{ Id = "Herringbone", Name = "Herringbone", Price = 2500, Image = TEX.FloorHerringbone, Material = "Wood", Colour = "FFFFFF", Texture = TEX.FloorHerringbone, Tile = 8 },
		{ Id = "Checker", Name = "Checker", Price = 2500, Image = TEX.FloorChecker, Material = "SmoothPlastic", Colour = "FFFFFF", Texture = TEX.FloorChecker, Tile = 6 },
		{ Id = "Marble", Name = "Marble", Price = 3000, Swatch = "F4F1EE", Material = "Marble", Colour = "F4F1EE" },
		{ Id = "Stage", Name = "Stage floor", Price = 3500, Swatch = "2A2440", Material = "SmoothPlastic", Colour = "221D33", Edge = "FF5FA8" },
		-- (the agency buildings' own finishes: free, AgencyConstants THEMES)
		{ Id = "Concrete", Name = "Bare concrete", Price = 0, Starter = true, Swatch = "9C9890", Material = "Concrete", Colour = "9C9890" },
		{ Id = "Polished", Name = "Polished concrete", Price = 0, Starter = true, Swatch = "B9B6B0", Material = "Slate", Colour = "B9B6B0" },
		{ Id = "OfficeCarpet", Name = "Office carpet", Price = 0, Starter = true, Swatch = "5D6678", Material = "Carpet", Colour = "5D6678" },
	},
	Wall = {
		{ Id = "Plaster", Name = "Cream plaster", Price = 0, Starter = true, Swatch = "F8E8E2", Material = "Plaster", Colour = "F8E8E2" },
		{ Id = "Blush", Name = "Blush", Price = 1000, Swatch = "FFE3F0", Material = "Plaster", Colour = "FFDDEB" },
		{ Id = "Mint", Name = "Mint", Price = 1000, Swatch = "DFF5E6", Material = "Plaster", Colour = "DDF3E4" },
		{ Id = "Sky", Name = "Sky", Price = 1000, Swatch = "DCEBFF", Material = "Plaster", Colour = "D8E8FF" },
		{ Id = "Midnight", Name = "Midnight", Price = 1500, Swatch = "2A2440", Material = "Plaster", Colour = "2E2748" },
		{ Id = "Stripes", Name = "Candy stripe", Price = 2000, Image = TEX.WallStripes, Material = "SmoothPlastic", Colour = "FFFFFF", Texture = TEX.WallStripes, Tile = 4 },
		{ Id = "Hearts", Name = "Hearts", Price = 2500, Image = TEX.WallHearts, Material = "SmoothPlastic", Colour = "FFFFFF", Texture = TEX.WallHearts, Tile = 6 },
		{ Id = "Fade", Name = "Lilac fade", Price = 3000, Image = TEX.WallFade, Material = "SmoothPlastic", Colour = "FFFFFF", Texture = TEX.WallFade, Tile = 4, Full = true },
		{ Id = "Panel", Name = "Wood panel", Price = 3000, Swatch = "D9B588", Material = "WoodPlanks", Colour = "E0BE92" },
		{ Id = "Brick", Name = "Brick", Price = 3500, Swatch = "C8735A", Material = "Brick", Colour = "C8735A" },
		{ Id = "Block", Name = "Cinder block", Price = 0, Starter = true, Swatch = "BDB8AE", Material = "Concrete", Colour = "BDB8AE" },
		{ Id = "OldBrick", Name = "Old brick", Price = 0, Starter = true, Swatch = "9A4E3A", Material = "Brick", Colour = "9A4E3A" },
		{ Id = "Office", Name = "Office grey", Price = 0, Starter = true, Swatch = "E4E6EA", Material = "SmoothPlastic", Colour = "E4E6EA" },
	},
	Ceiling = {
		{ Id = "Plaster", Name = "Plaster", Price = 0, Starter = true, Swatch = "FFF8F2", Material = "Plaster", Colour = "FFF8F2" },
		{ Id = "Beams", Name = "Wood beams", Price = 2500, Swatch = "C79A6E", Material = "Plaster", Colour = "FFF8F2", Extra = "Beams" },
		{ Id = "Neon", Name = "Neon edge", Price = 3000, Swatch = "FF5FA8", Material = "Plaster", Colour = "FFF0F6", Extra = "NeonEdge" },
		{ Id = "Stars", Name = "Starry night", Price = 3500, Image = TEX.CeilStars, Material = "SmoothPlastic", Colour = "FFFFFF", Texture = TEX.CeilStars, Tile = 10 },
		{ Id = "Pipes", Name = "Exposed pipes", Price = 0, Starter = true, Swatch = "8E96A3", Material = "Concrete", Colour = "A9A59D", Extra = "Pipes" },
		{ Id = "Trusses", Name = "Steel trusses", Price = 0, Starter = true, Swatch = "4A4F5A", Material = "Metal", Colour = "5A5F6A", Extra = "Trusses" },
		{ Id = "Grid", Name = "Office tiles", Price = 0, Starter = true, Swatch = "F2F2EE", Material = "SmoothPlastic", Colour = "F2F2EE", Extra = "Grid" },
	},
	Window = {
		{ Id = "Wide", Name = "Wide", Price = 0, Starter = true, Swatch = "2A1E5C" },
		{ Id = "Tall", Name = "Tall pair", Price = 3000, Swatch = "2A1E5C" },
		{ Id = "Picture", Name = "Picture window", Price = 4000, Swatch = "2A1E5C" },
		{ Id = "None", Name = "No window", Price = 0, Starter = true, Swatch = "F8E8E2" },
	},
	View = {
		{ Id = "City", Name = "City night", Price = 0, Starter = true, Swatch = "2A1E5C" },
		{ Id = "Sunset", Name = "Sunset", Price = 2000, Swatch = "FF9E6B" },
		{ Id = "River", Name = "Han river", Price = 2000, Swatch = "1C3A6B" },
		{ Id = "Snow", Name = "Snowy street", Price = 2500, Swatch = "DCEBFF" },
	},
	Light = {
		-- Spot: the ceiling spots, Fill: the room's soft light, Glow: the window, Tint / Sat /
		-- Bright / Contrast: a colour grade while you're in the room
		{ Id = "Warm", Name = "Warm", Price = 0, Starter = true, Swatch = "FFE9CF", Spot = "FFE9CF", SpotB = 1.6, Fill = "FFE3EE", FillB = 0.6, Glow = "B8A6FF", Tint = "FFFFFF", Sat = 0, Bright = 0, Contrast = 0 },
		{ Id = "Golden", Name = "Golden hour", Price = 2000, Swatch = "FFB36B", Spot = "FFC98A", SpotB = 1.7, Fill = "FFB36B", FillB = 0.9, Glow = "FF9E6B", Tint = "FFE6C7", Sat = 0.1, Bright = 0.02, Contrast = 0.05 },
		{ Id = "Night", Name = "Night", Price = 2000, Swatch = "2E2A7A", Spot = "9FA8FF", SpotB = 0.7, Fill = "5A5AC8", FillB = 0.5, Glow = "6A7CFF", Tint = "C9CCFF", Sat = -0.1, Bright = -0.06, Contrast = 0.1 },
		{ Id = "Concert", Name = "Concert", Price = 4000, Swatch = "FF3DAE", Spot = "FF8AD8", SpotB = 1.9, Fill = "8A5CFF", FillB = 0.9, Glow = "FF3DAE", Tint = "FFE4F6", Sat = 0.15, Bright = 0, Contrast = 0.1 },
		{ Id = "NeonBlue", Name = "Neon blue", Price = 4000, Swatch = "2F7DFF", Spot = "5FB8FF", SpotB = 2, Fill = "3BE3E0", FillB = 1, Glow = "3BE3E0", Tint = "D6ECFF", Sat = 0.2, Bright = -0.03, Contrast = 0.12 },
		-- (board 120: the cosy ones)
		{ Id = "Candle", Name = "Candlelight", Price = 1500, Swatch = "C98A4B", Spot = "FFB866", SpotB = 1.3, Fill = "FF9E55", FillB = 0.75, Glow = "FFB36B", Tint = "FFE2C2", Sat = 0.08, Bright = -0.04, Contrast = 0.08 },
		{ Id = "Sunset", Name = "Sunset", Price = 2000, Swatch = "FF9EB0", Spot = "FFB0A0", SpotB = 1.6, Fill = "FF8FB8", FillB = 0.85, Glow = "FF9E6B", Tint = "FFE0E4", Sat = 0.12, Bright = 0, Contrast = 0.05 },
		{ Id = "Pastel", Name = "Pastel dream", Price = 2500, Swatch = "C9C8FF", Spot = "E6DEFF", SpotB = 1.6, Fill = "BFD8FF", FillB = 0.8, Glow = "D8C4FF", Tint = "F2ECFF", Sat = -0.05, Bright = 0.02, Contrast = -0.02 },
		{ Id = "Movie", Name = "Movie night", Price = 2500, Swatch = "3A3163", Spot = "8FA4FF", SpotB = 0.6, Fill = "6A7CC8", FillB = 0.45, Glow = "9ED8F5", Tint = "D2D8F5", Sat = -0.05, Bright = -0.08, Contrast = 0.12 },
	},
}
local SLOTS = { "Floor", "Wall", "Ceiling", "Window", "View", "Light" }
local LETTER = { Floor = "F", Wall = "W", Ceiling = "C", Window = "N", View = "V", Light = "L" }

local BY_ID = {}
for slot, list in OPTIONS do
	BY_ID[slot] = {}
	for i, o in list do
		o.Slot = slot
		o.Order = i
		BY_ID[slot][o.Id] = o
	end
end

local BuildConstants = {
	TEX = TEX,
	SIZES = SIZES,
	SIZE_ORDER = SIZE_ORDER,
	DEFAULT_SIZE = "Cosy",
	WINDOWS = WINDOWS,
	OPTIONS = OPTIONS,
	SLOTS = SLOTS,
	LETTER = LETTER,
	BY_ID = BY_ID,
	BRIGHT = { 0.5, 0.75, 1, 1.2, 1.4 }, -- the dimmer (style D; the old Dim / Normal / Bright were 1, 3, 5)
	CEILING_OFF = 0.3, -- the soft fill light left when the ceiling spots are off
	LAMP_GLOW = { "W", "M", "O" }, -- lamps: their own colour, the mood's, off
	STYLE_MAX = 300, -- characters of a saved style
	-- everyone's first room
	DEFAULT_STYLE = { F = "Oak", W = { B = "Plaster", L = "Plaster", R = "Plaster" }, C = "Plaster", N = "Wide", V = "City", L = "Warm", D = 3, O = 1, G = "W" },
}

-- the owned key for an option
function BuildConstants.Key(slot: string, id: string): string
	return `b.{LETTER[slot]}.{id}`
end

return table.freeze(BuildConstants)
