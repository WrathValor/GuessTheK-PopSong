--| FurnitureConstants
-- Fan room furniture (design board "116 · Fan room v2", B): every piece you can buy and place.
-- The models are ReplicatedStorage.Assets.FanRoom.Furniture.<Id> (Blender: tools/blender/
-- furn_items.py → assets/Models/FanRoom/Furniture.fbx, pack 2: furn_items2.py → Furniture2.fbx;
-- built into Models by RoomController/Build Furniture), one MeshPart per slot, front facing -Z,
-- pivot at the middle of its floor footprint (a wall piece: the middle of its back, at floor height).
--   Category  the catalog tab
--   Price     coins (bought when you SAVE a room with it in)
--   Size      { width (X), depth (Z), height (Y) } in studs: floor pieces collide on X/Z
--   Wall      hangs on a wall: Size is { width, depth, height } too; Bottom = the lowest point
--             above its pivot (0 for most)
--   Rug       lies under everything else: rugs only collide with rugs
--   Ceiling   hangs from the ceiling (board "121 · Fan room · ceiling lights & LED types"): placed
--             by X / Z like a floor piece, its pivot where it meets the ceiling; Size's height
--             is how far down it hangs. Ceiling pieces only collide with each other
--   Led       an LED piece (board 121): a wall piece centred on its pivot (Bottom = -height / 2)
--             that can go right up to the ceiling; its light bits are L1, L2, … (Neon, LIGHT's
--             colour and effect run along them)
--   Turn      a wall piece ROTATE stands on end (R = 1)
--   Spin      its Spin parts turn (the disco ball, the fan's blades: RoomController/Glow)
--   Lamp      { x, y, z, range }: a light at that spot (lamps, ceiling lights, LEDs); these get
--             LIGHT in Decorate (on / off, colour, effect: RoomLayout L, FurnitureConstants.LIGHT)
--   Cards     card spots: { x, y, z, scale } from the pivot (a FlexCard faces -Z on each)
--   Trophies  trophy spots (the trophy shelf fills itself, RoomController)
--   Parts     each slot's Roblox material + colour (Paint recolours Main / Trim / Details:
--             FurnitureConstants.PAINT, Decorate mode)
--   Starter   given free to every room (the first layout: FurnitureConstants.STARTER)

local FIXED = {
	Glass = { "SmoothPlastic", "DDF1FF", 0.78 }, -- (not Glass: Glass hides the cards behind it)
	Light = { "Neon", "FFF1C2" },
	Metal = { "Metal", "C9C4D6" },
	Leaf = { "SmoothPlastic", "4FA35E" },
	Soil = { "Slate", "3B2A1E" },
	Dark = { "SmoothPlastic", "2A2440" },
	Spin = { "SmoothPlastic", "C9C4D6" },
}

local ITEMS = {
	-- cards
	CardPedestal = { Name = "Card pedestal", Category = "Cards", Price = 1200, Starter = 1, Size = { 1.9, 1.9, 3.1 }, Cards = { { 0, 3.9, 0, 1 } }, Parts = { Main = { "Marble", "FBF7F0" }, Trim = { "Metal", "D4AF37" } } },
	GlassCase = { Name = "Glass case", Category = "Cards", Price = 4000, Starter = 1, Size = { 4.8, 2.2, 4.9 }, Cards = { { -1.45, 3.65, 0, 1.05 }, { 0, 3.65, 0, 1.05 }, { 1.45, 3.65, 0, 1.05 } }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Wood", "C79A6E" }, Details = { "Wood", "EADCC8" } } },
	CardCabinet = { Name = "Card cabinet", Category = "Cards", Price = 8000, Size = { 3.6, 1.4, 6.6 }, Cards = { { -0.75, 1.01, -0.1, 0.75 }, { 0.75, 1.01, -0.1, 0.75 }, { -0.75, 2.56, -0.1, 0.75 }, { 0.75, 2.56, -0.1, 0.75 }, { -0.75, 4.11, -0.1, 0.75 }, { 0.75, 4.11, -0.1, 0.75 }, { -0.75, 5.66, -0.1, 0.75 }, { 0.75, 5.66, -0.1, 0.75 } }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "SmoothPlastic", "FFFFFF" }, Details = { "Wood", "FFE3F0" } } },
	CardFrame = { Name = "Card frame", Category = "Cards", Price = 900, Wall = true, Size = { 2.0, 0.25, 2.6 }, Cards = { { 0, 1.3, -0.27, 1.15 } }, Parts = { Main = { "Wood", "C79A6E" }, Details = { "Fabric", "FBF7F0" } } },
	TripleFrame = { Name = "Triple frame", Category = "Cards", Price = 2500, Starter = 1, Wall = true, Size = { 5.4, 0.25, 2.6 }, Cards = { { -1.65, 1.3, -0.27, 1.15 }, { 0, 1.3, -0.27, 1.15 }, { 1.65, 1.3, -0.27, 1.15 } }, Parts = { Main = { "Wood", "C79A6E" }, Details = { "Fabric", "FBF7F0" } } },
	CardWall = { Name = "Card wall", Category = "Cards", Price = 12000, Wall = true, Size = { 7.0, 0.65, 6.2 }, Cards = {
		{ -2.4, 1.14, -0.45, 0.95 }, { -0.8, 1.14, -0.45, 0.95 }, { 0.8, 1.14, -0.45, 0.95 }, { 2.4, 1.14, -0.45, 0.95 },
		{ -2.4, 3.04, -0.45, 0.95 }, { -0.8, 3.04, -0.45, 0.95 }, { 0.8, 3.04, -0.45, 0.95 }, { 2.4, 3.04, -0.45, 0.95 },
		{ -2.4, 4.94, -0.45, 0.95 }, { -0.8, 4.94, -0.45, 0.95 }, { 0.8, 4.94, -0.45, 0.95 }, { 2.4, 4.94, -0.45, 0.95 },
	}, Parts = { Main = { "Wood", "2A2440" }, Trim = { "Metal", "D4AF37" }, Details = { "Fabric", "3A3550" }, Light = { "Neon", "FF9EC4" } } },
	PolaroidString = { Name = "Polaroid string", Category = "Cards", Price = 3000, Wall = true, Size = { 7.4, 0.3, 2.7 }, Bottom = 0.7, Cards = { { -2.88, 1.69, -0.2, 0.75 }, { -1.44, 1.47, -0.2, 0.75 }, { 0, 1.38, -0.2, 0.75 }, { 1.44, 1.47, -0.2, 0.75 }, { 2.88, 1.69, -0.2, 0.75 } }, Parts = { Trim = { "Metal", "D4AF37" }, Details = { "Wood", "E8D3B8" }, Light = { "Neon", "FFE7A0" } } },
	Standee = { Name = "Idol standee", Category = "Cards", Price = 6000, Size = { 2.4, 1.8, 6.5 }, Cards = { { 0, 3.3, -0.09, 3.4 } }, Parts = { Main = { "Cardboard", "FFFFFF" }, Trim = { "Cardboard", "C9A57B" } } },
	Poster = { Name = "Card poster", Category = "Cards", Price = 1500, Wall = true, Size = { 3.0, 0.2, 4.2 }, Cards = { { 0, 2.1, -0.08, 2.25 } }, Parts = { Main = { "SmoothPlastic", "FBF7F0" }, Details = { "Metal", "D4AF37" } } },
	-- K-pop
	Lightstick = { Name = "Lightstick stand", Category = "Decor", Price = 3000, Size = { 1.2, 1.2, 3.1 }, Parts = { Main = { "SmoothPlastic", "FFFFFF" }, Trim = { "SmoothPlastic", "3A3550" }, Details = { "Metal", "D4AF37" }, Light = { "Neon", "FF6FB5" } } },
	Vanity = { Name = "Idol vanity", Category = "Decor", Price = 7500, Size = { 4.2, 1.7, 5.6 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Metal", "D4AF37" }, Details = { "Metal", "D4AF37" }, Glass = { "Glass", "E6EEF6", 0.15 }, Light = { "Neon", "FFF6DD" } } },
	TrophyShelf = { Name = "Trophy shelf", Category = "Decor", Price = 4000, Size = { 5.0, 1.4, 5.2 }, Starter = 1, Trophies = { { -1.55, 0.2, 0 }, { 0, 0.2, 0 }, { 1.55, 0.2, 0 }, { -1.55, 2.7, 0 }, { 0, 2.7, 0 }, { 1.55, 2.7, 0 } }, Parts = { Main = { "Wood", "FBF7F0" }, Details = { "Wood", "B9A6FF" }, Light = { "Neon", "FFF1C2" } } },
	RecordPlayer = { Name = "Record player", Category = "Decor", Price = 3500, Size = { 2.6, 2.0, 0.8 }, Parts = { Main = { "Wood", "8B5E3C" }, Details = { "SmoothPlastic", "FF9EC4" } } },
	Speaker = { Name = "Speaker", Category = "Decor", Price = 2500, Size = { 1.4, 1.4, 2.6 }, Parts = { Main = { "Wood", "3A3550" }, Trim = { "Metal", "C9C4D6" } } },
	Guitar = { Name = "Guitar", Category = "Decor", Price = 3000, Size = { 1.1, 0.6, 4.5 }, Parts = { Main = { "Wood", "E0A56B" }, Trim = { "Wood", "5A3A22" } } },
	-- seating
	Sofa = { Name = "Sofa", Category = "Seating", Price = 5000, Size = { 6.6, 2.7, 2.6 }, Parts = { Main = { "Fabric", "FBE3EC" }, Trim = { "Wood", "C79A6E" }, Details = { "Fabric", "B9A6FF" } } },
	Armchair = { Name = "Armchair", Category = "Seating", Price = 3000, Starter = 1, Size = { 3.2, 2.8, 2.7 }, Parts = { Main = { "Fabric", "BFE8CB" }, Trim = { "Wood", "C79A6E" }, Details = { "Metal", "D4AF37" } } },
	BeanBag = { Name = "Bean bag", Category = "Seating", Price = 1500, Size = { 3.2, 3.2, 2.5 }, Parts = { Main = { "Fabric", "FF9EC4" } } },
	DeskChair = { Name = "Desk chair", Category = "Seating", Price = 2000, Size = { 2.0, 2.1, 3.7 }, Parts = { Main = { "Leather", "FBF7F0" }, Details = { "SmoothPlastic", "3A3550" } } },
	FloorCushion = { Name = "Floor cushion", Category = "Seating", Price = 800, Size = { 2.2, 2.2, 0.7 }, Parts = { Main = { "Fabric", "FFE07A" }, Details = { "Fabric", "FF9EC4" } } },
	-- beds
	BedSingle = { Name = "Single bed", Category = "Beds", Price = 4000, Starter = 1, Size = { 3.8, 6.8, 2.6 }, Parts = { Main = { "Fabric", "FFFFFF" }, Trim = { "Wood", "E8D3B8" }, Details = { "Fabric", "C9B8FF" } } },
	BedDouble = { Name = "Double bed", Category = "Beds", Price = 7000, Size = { 6.1, 7.2, 3.4 }, Parts = { Main = { "Fabric", "FFFFFF" }, Trim = { "Wood", "E8D3B8" }, Details = { "Fabric", "FFC2D6" } } },
	-- tables
	CoffeeTable = { Name = "Coffee table", Category = "Tables", Price = 2500, Size = { 3.4, 3.4, 1.4 }, Parts = { Main = { "Marble", "F7F3EE" }, Trim = { "Wood", "C79A6E" } } },
	SideTable = { Name = "Side table", Category = "Tables", Price = 1200, Size = { 1.7, 1.7, 2.1 }, Parts = { Main = { "Marble", "F7F3EE" }, Trim = { "Metal", "D4AF37" } } },
	Desk = { Name = "Desk", Category = "Tables", Price = 4000, Size = { 4.8, 2.1, 3.3 }, Parts = { Main = { "Wood", "F3E7D6" }, Trim = { "Metal", "3A3550" }, Details = { "Metal", "D4AF37" }, Light = { "Neon", "BFE6FF" } } },
	-- storage
	Bookshelf = { Name = "Bookshelf", Category = "Storage", Price = 3500, Size = { 3.2, 1.2, 6.0 }, Parts = { Main = { "Wood", "C79A6E" }, Trim = { "Wood", "8B5E3C" }, Details = { "SmoothPlastic", "B9A6FF" } } },
	Dresser = { Name = "Dresser", Category = "Storage", Price = 3500, Size = { 4.0, 1.9, 3.0 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Metal", "D4AF37" } } },
	-- lighting
	FloorLamp = { Name = "Arc lamp", Category = "Lighting", Price = 2000, Starter = 1, Size = { 3.2, 1.5, 6.2 }, Lamp = { -1.8, 5.0, 0, 14 }, Parts = { Main = { "Fabric", "FFF6E6" }, Trim = { "Metal", "D4AF37" } } },
	NeonHeart = { Name = "Neon heart", Category = "Lighting", Price = 2500, Wall = true, Size = { 3.4, 0.25, 3.2 }, Lamp = { 0, 1.6, -1, 10 }, Parts = { Light = { "Neon", "FF5FA8" }, Glass = { "Glass", "FFFFFF", 0.85 } } },
	NeonNote = { Name = "Neon note", Category = "Lighting", Price = 2500, Wall = true, Size = { 2.6, 0.25, 3.4 }, Lamp = { 0, 1.7, -1, 10 }, Parts = { Light = { "Neon", "3BE3E0" }, Glass = { "Glass", "FFFFFF", 0.85 } } },
	FairyLights = { Name = "Fairy lights", Category = "Lighting", Price = 1500, Wall = true, Size = { 7.2, 0.25, 1.0 }, Parts = { Light = { "Neon", "FFE7A0" } } },
	-- plants
	Monstera = { Name = "Monstera", Category = "Plants", Price = 1500, Starter = 1, Size = { 2.0, 2.0, 4.3 }, Parts = { Main = { "Concrete", "EDE6DC" } } },
	Cactus = { Name = "Cactus", Category = "Plants", Price = 800, Size = { 1.3, 1.2, 3.0 }, Parts = { Main = { "Concrete", "C98A65" }, Details = { "SmoothPlastic", "FF9EC4" } } },
	-- rugs
	RugRound = { Name = "Round rug", Category = "Rugs", Price = 1500, Rug = true, Starter = 1, Size = { 6.8, 6.8, 0.1 }, Parts = { Main = { "Carpet", "F6E3F0" }, Details = { "Carpet", "C9B8FF" } } },
	RugRect = { Name = "Long rug", Category = "Rugs", Price = 2000, Rug = true, Size = { 8.0, 5.5, 0.1 }, Parts = { Main = { "Carpet", "F3EEE0" }, Details = { "Carpet", "C79A6E" } } },
	RugHeart = { Name = "Heart rug", Category = "Rugs", Price = 1800, Rug = true, Size = { 6.4, 5.8, 0.1 }, Parts = { Main = { "Carpet", "FF9EC4" }, Details = { "Carpet", "FFE3F0" } } },
	-- decor
	FloorMirror = { Name = "Floor mirror", Category = "Decor", Price = 2500, Size = { 2.2, 1.0, 6.0 }, Parts = { Main = { "Wood", "E8D3B8" }, Glass = { "Glass", "DCE6F0", 0.1 } } },
	WallClock = { Name = "Wall clock", Category = "Decor", Price = 1000, Wall = true, Size = { 1.8, 0.3, 1.8 }, Bottom = 1.1, Parts = { Main = { "Wood", "FFE07A" }, Details = { "SmoothPlastic", "FBF7F0" } } },
	-- ceiling lights (board 121: hang from the ceiling)
	RoundSpot = { Name = "Round spot", Category = "Ceiling", Price = 500, Ceiling = true, Size = { 1.5, 1.5, 0.3 }, Lamp = { 0, -0.6, 0, 16 }, Parts = { Main = { "SmoothPlastic", "FBF7F0" } } },
	PendantBulb = { Name = "Pendant bulb", Category = "Ceiling", Price = 1200, Ceiling = true, Size = { 0.8, 0.8, 3.4 }, Lamp = { 0, -2.95, 0, 14 }, Parts = { Trim = { "Metal", "D4AF37" }, Light = { "Neon", "FFE2B8" } } },
	RattanPendant = { Name = "Rattan pendant", Category = "Ceiling", Price = 2000, Ceiling = true, Size = { 2.4, 2.4, 2.85 }, Lamp = { 0, -2.9, 0, 16 }, Parts = { Main = { "Fabric", "E0B98A" }, Trim = { "Wood", "8B5E3C" } } },
	CeilLantern = { Name = "Paper lantern", Category = "Ceiling", Price = 1500, Ceiling = true, Size = { 2.1, 2.1, 3.15 }, Lamp = { 0, -2.1, 0, 16 }, Parts = { Main = { "Wood", "C9A57B" }, Light = { "Neon", "FFF1DC" } } },
	CloudLight = { Name = "Cloud light", Category = "Ceiling", Price = 2500, Ceiling = true, Size = { 2.9, 1.15, 2.0 }, Lamp = { 0, -1.4, 0, 14 }, Parts = { Light = { "Neon", "F2F4FF" } } },
	StarCluster = { Name = "Star cluster", Category = "Ceiling", Price = 3000, Ceiling = true, Size = { 2.0, 1.2, 3.25 }, Lamp = { 0, -2.2, 0, 12 }, Parts = { Light = { "Neon", "FFE07A" } } },
	Chandelier = { Name = "Chandelier", Category = "Ceiling", Price = 6000, Ceiling = true, Size = { 2.6, 2.6, 2.9 }, Lamp = { 0, -1.8, 0, 18 }, Parts = { Main = { "SmoothPlastic", "FBF7F0" }, Trim = { "Metal", "D4AF37" }, Glass = { "Glass", "E6F2FF", 0.2 } } },
	DiscoBall = { Name = "Disco ball", Category = "Ceiling", Price = 5000, Ceiling = true, Spin = true, Size = { 1.8, 1.8, 3.2 }, Lamp = { 0, -2.3, 0, 16 }, Parts = { Spin = { "Foil", "D8D8E8" } } },
	FanLight = { Name = "Fan light", Category = "Ceiling", Price = 3500, Ceiling = true, Spin = true, Size = { 5.1, 5.0, 1.5 }, Lamp = { 0, -1.3, 0, 16 }, Parts = { Main = { "SmoothPlastic", "FBF7F0" }, Trim = { "Metal", "D4AF37" }, Spin = { "Wood", "C79A6E" } } },
	-- LED pieces (board 121: on a wall, turn them on end, light bits L1–L8)
	LedStrip = { Name = "LED strip", Category = "LEDs", Price = 300, Starter = 2, Wall = true, Led = true, Turn = true, Size = { 6.1, 0.2, 0.3 }, Bottom = -0.15, Lamp = { 0, 0, -0.8, 10 }, Parts = { Main = { "SmoothPlastic", "FBF7F0" }, Light = { "Neon", "FF5FA8" } } },
	NeonTube = { Name = "Neon tube", Category = "LEDs", Price = 800, Wall = true, Led = true, Turn = true, Size = { 6.05, 0.6, 0.5 }, Bottom = -0.25, Lamp = { 0, 0, -1, 12 }, Parts = { Main = { "SmoothPlastic", "3A3550" }, Light = { "Neon", "FF9EC4" } } },
	BulbString = { Name = "Bulb string", Category = "LEDs", Price = 600, Wall = true, Led = true, Turn = true, Size = { 6.85, 0.4, 1.3 }, Bottom = -0.65, Lamp = { 0, -0.3, -0.8, 11 }, Parts = { Main = { "SmoothPlastic", "3A3550" }, Light = { "Neon", "FFE7A0" } } },
	FairyString = { Name = "Fairy lights", Category = "LEDs", Price = 500, Wall = true, Led = true, Turn = true, Size = { 6.65, 0.2, 0.7 }, Bottom = -0.35, Lamp = { 0, 0, -0.8, 10 }, Parts = { Light = { "Neon", "FFF1C2" } } },
	StarString = { Name = "Star string", Category = "LEDs", Price = 900, Wall = true, Led = true, Turn = true, Size = { 6.6, 0.2, 1.05 }, Bottom = -0.52, Lamp = { 0, -0.2, -0.8, 10 }, Parts = { Light = { "Neon", "FFE07A" } } },
	HeartString = { Name = "Heart string", Category = "LEDs", Price = 900, Wall = true, Led = true, Turn = true, Size = { 6.6, 0.2, 1.05 }, Bottom = -0.52, Lamp = { 0, -0.2, -0.8, 10 }, Parts = { Light = { "Neon", "FF5FA8" } } },
	-- pack 2 (step 5: tools/blender/furn_items2.py → assets/Models/FanRoom/Furniture2.fbx)
	-- cards (pack 2)
	CardLectern = { Name = "Binder stand", Category = "Cards", Price = 3500, Size = { 2.4, 1.2, 3.29 }, Cards = { { -0.6, 3.7, 0, 0.7 }, { 0.6, 3.7, 0, 0.7 } }, Parts = { Main = { "Leather", "B9A6FF" }, Trim = { "Wood", "C79A6E" }, Details = { "SmoothPlastic", "FFFFFF" } } },
	AcrylicTrio = { Name = "Acrylic stands", Category = "Cards", Price = 3000, Size = { 3, 1.16, 1.02 }, Cards = { { -1, 1.63, 0, 0.7 }, { 0, 1.63, 0, 0.7 }, { 1, 1.63, 0, 0.7 } }, Parts = { Main = { "Wood", "FBF7F0" } } },
	CardLedge = { Name = "Card ledge", Category = "Cards", Price = 3500, Wall = true, Size = { 6, 0.6, 2 }, Cards = { { -2.1, 1.03, -0.3, 1 }, { -0.7, 1.03, -0.3, 1 }, { 0.7, 1.03, -0.3, 1 }, { 2.1, 1.03, -0.3, 1 } }, Parts = { Main = { "Wood", "FBF7F0" } } },
	HexFrames = { Name = "Hex frames", Category = "Cards", Price = 3000, Wall = true, Size = { 4.48, 0.25, 2.28 }, Bottom = 0.36, Cards = { { -1.4, 1.1, -0.27, 0.6 }, { 0, 1.9, -0.27, 0.6 }, { 1.4, 1.1, -0.27, 0.6 } }, Parts = { Main = { "Wood", "FFE07A" }, Details = { "Fabric", "FBF7F0" } } },
	CardTower = { Name = "Card tower", Category = "Cards", Price = 5500, Size = { 1.7, 1.6, 5.6 }, Cards = { { 0, 0.95, 0.15, 0.85 }, { 0, 2.55, 0.15, 0.85 }, { 0, 4.15, 0.15, 0.85 } }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Wood", "C79A6E" } } },
	-- seating (pack 2)
	Loveseat = { Name = "Loveseat", Category = "Seating", Price = 3500, Size = { 4.6, 2.6, 2.45 }, Parts = { Main = { "Fabric", "D8C4FF" }, Trim = { "Wood", "C79A6E" }, Details = { "Fabric", "FFE07A" } } },
	GamingChair = { Name = "Gaming chair", Category = "Seating", Price = 4500, Size = { 2.3, 2.46, 4.7 }, Parts = { Main = { "Leather", "FF9EC4" }, Details = { "Leather", "FFFFFF" } } },
	EggChair = { Name = "Hanging egg chair", Category = "Seating", Price = 6500, Size = { 3.04, 3.84, 6.26 }, Parts = { Main = { "Fabric", "FBF7F0" }, Trim = { "Wood", "C9A57B" }, Details = { "Fabric", "FFB3C7" } } },
	Pouf = { Name = "Pouf", Category = "Seating", Price = 900, Size = { 1.9, 1.9, 1.1 }, Parts = { Main = { "Fabric", "9ED8F5" }, Details = { "Fabric", "FFFFFF" } } },
	FloorSofa = { Name = "Floor sofa", Category = "Seating", Price = 3000, Size = { 6.1, 2.7, 1.75 }, Parts = { Main = { "Fabric", "F3EEE0" }, Trim = { "Wood", "C9B8A6" }, Details = { "Fabric", "A7E9B8" } } },
	BarStool = { Name = "Bar stool", Category = "Seating", Price = 1000, Size = { 1.3, 1.3, 3.1 }, Parts = { Main = { "Leather", "FFE07A" }, Trim = { "Metal", "C9C4D6" } } },
	RockingChair = { Name = "Rocking chair", Category = "Seating", Price = 2500, Size = { 2.06, 3.08, 3.57 }, Parts = { Main = { "Wood", "E8D3B8" }, Trim = { "Wood", "C79A6E" }, Details = { "Fabric", "FFB3C7" } } },
	-- beds (pack 2)
	BunkBed = { Name = "Bunk bed", Category = "Beds", Price = 6000, Size = { 4.06, 6.8, 6 }, Parts = { Main = { "Fabric", "FFFFFF" }, Trim = { "Wood", "9ED8F5" }, Details = { "Fabric", "B9A6FF" } } },
	CanopyBed = { Name = "Canopy bed", Category = "Beds", Price = 12000, Size = { 6.5, 7.9, 7.02 }, Parts = { Main = { "Fabric", "FFFFFF" }, Trim = { "Wood", "FBF7F0" }, Details = { "Fabric", "FFC2D6" }, Glass = { "SmoothPlastic", "FFFFFF", 0.7 } } },
	FloorBed = { Name = "Floor bed", Category = "Beds", Price = 2500, Size = { 4.4, 7, 0.97 }, Parts = { Main = { "Fabric", "FBF7F0" }, Trim = { "Fabric", "C9B8A6" }, Details = { "Fabric", "A7E9B8" } } },
	Daybed = { Name = "Daybed", Category = "Beds", Price = 5000, Size = { 6.62, 3, 2.4 }, Parts = { Main = { "Fabric", "FFFFFF" }, Trim = { "Wood", "F3E7D6" }, Details = { "Fabric", "FF9EC4" } } },
	-- tables (pack 2)
	DiningTable = { Name = "Dining table", Category = "Tables", Price = 3500, Size = { 5, 3, 3.98 }, Parts = { Main = { "Wood", "F3E7D6" }, Trim = { "Wood", "C79A6E" }, Details = { "SmoothPlastic", "FF9EC4" } } },
	LowTable = { Name = "Low table", Category = "Tables", Price = 1500, Size = { 3.6, 2.4, 1.69 }, Parts = { Main = { "Wood", "C79A6E" }, Trim = { "Wood", "8B5E3C" }, Details = { "SmoothPlastic", "FFFFFF" } } },
	Nightstand = { Name = "Nightstand", Category = "Tables", Price = 1500, Size = { 1.8, 1.9, 2.55 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Metal", "D4AF37" }, Details = { "SmoothPlastic", "FF9EC4" } } },
	ConsoleTable = { Name = "Console table", Category = "Tables", Price = 2500, Size = { 4.4, 1.2, 3.62 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Metal", "D4AF37" }, Details = { "SmoothPlastic", "B9A6FF" } } },
	CafeTable = { Name = "Cafe table", Category = "Tables", Price = 1500, Size = { 2.4, 2.4, 3.4 }, Parts = { Main = { "Marble", "F7F3EE" }, Trim = { "Metal", "D4AF37" }, Details = { "Glass", "FFFFFF", 0.3 } } },
	GamingDesk = { Name = "Gaming desk", Category = "Tables", Price = 7500, Size = { 5.2, 2.4, 4.43 }, Parts = { Main = { "SmoothPlastic", "FFFFFF" }, Details = { "Carpet", "B9A6FF" }, Light = { "Neon", "FF6FB5" } } },
	-- storage (pack 2)
	Wardrobe = { Name = "Wardrobe", Category = "Storage", Price = 5000, Size = { 4.16, 2.3, 6.7 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Metal", "D4AF37" }, Details = { "Wood", "FFE3F0" } } },
	CubeShelf = { Name = "Cube shelf", Category = "Storage", Price = 3000, Size = { 4.2, 1.3, 4.2 }, Parts = { Main = { "Wood", "FFFFFF" }, Trim = { "Wood", "F3EEE0" }, Details = { "Fabric", "9ED8F5" } } },
	AlbumShelf = { Name = "Album shelf", Category = "Storage", Price = 4500, Size = { 3.6, 1, 5 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "SmoothPlastic", "B9A6FF" }, Details = { "SmoothPlastic", "FF9EC4" } } },
	TVStand = { Name = "TV stand", Category = "Storage", Price = 2500, Size = { 5, 1.68, 1.8 }, Parts = { Main = { "Wood", "F3E7D6" }, Trim = { "Metal", "D4AF37" }, Details = { "Wood", "C79A6E" } } },
	LadderShelf = { Name = "Ladder shelf", Category = "Storage", Price = 2000, Size = { 2.38, 2.86, 5.6 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "Wood", "C79A6E" }, Details = { "SmoothPlastic", "FFE07A" } } },
	ClothesRack = { Name = "Clothes rack", Category = "Storage", Price = 2500, Size = { 4.4, 1.6, 5 }, Parts = { Main = { "Fabric", "FF9EC4" }, Trim = { "Fabric", "9ED8F5" }, Details = { "Fabric", "FFE07A" } } },
	-- lighting (pack 2)
	TableLamp = { Name = "Table lamp", Category = "Lighting", Price = 1200, Size = { 1.18, 1.18, 2.15 }, Lamp = { 0, 1.55, 0, 10 }, Parts = { Main = { "Concrete", "FFE3F0" }, Details = { "Fabric", "FFF6E6" } } },
	MoonLamp = { Name = "Moon lamp", Category = "Lighting", Price = 1500, Size = { 1.6, 1.6, 2.15 }, Lamp = { 0, 1.35, 0, 10 }, Parts = { Trim = { "Wood", "C79A6E" }, Light = { "Neon", "FFF1C2" } } },
	LavaLamp = { Name = "Lava lamp", Category = "Lighting", Price = 1200, Size = { 0.74, 0.74, 2 }, Lamp = { 0, 1.1, 0, 8 }, Parts = { Main = { "Metal", "B9A6FF" }, Glass = { "SmoothPlastic", "FF9EC4", 0.45 }, Light = { "Neon", "FF5FA8" } } },
	MushroomLamp = { Name = "Mushroom lamp", Category = "Lighting", Price = 1200, Size = { 1.4, 1.4, 1.68 }, Lamp = { 0, 1.1, 0, 8 }, Parts = { Main = { "SmoothPlastic", "FBF7F0" }, Details = { "SmoothPlastic", "FF5A4E" } } },
	PaperLantern = { Name = "Paper lantern", Category = "Lighting", Price = 2000, Size = { 1.76, 1.76, 5.18 }, Lamp = { 0, 4.2, 0, 14 }, Parts = { Main = { "SmoothPlastic", "C9A57B" }, Trim = { "Wood", "8B5E3C" } } },
	NeonStar = { Name = "Neon star", Category = "Lighting", Price = 2500, Wall = true, Size = { 3, 0.32, 3 }, Lamp = { 0, 1.5, -1, 10 }, Parts = { Light = { "Neon", "FFE07A" }, Glass = { "Glass", "FFFFFF", 0.85 } } },
	NeonCloud = { Name = "Neon cloud", Category = "Lighting", Price = 2500, Wall = true, Size = { 3.8, 0.32, 2.4 }, Bottom = 0.1, Lamp = { 0, 1.2, -1, 10 }, Parts = { Light = { "Neon", "9ED8F5" }, Glass = { "Glass", "FFFFFF", 0.85 } } },
	WallSconce = { Name = "Wall sconce", Category = "Lighting", Price = 1500, Wall = true, Size = { 0.64, 0.87, 1.05 }, Bottom = 0.35, Lamp = { 0, 0.7, -0.6, 10 }, Parts = { Trim = { "Metal", "D4AF37" }, Details = { "Fabric", "FFF6E6" } } },
	-- plants (pack 2)
	SnakePlant = { Name = "Snake plant", Category = "Plants", Price = 1000, Size = { 1.3, 1.3, 3.5 }, Parts = { Main = { "Concrete", "FBF7F0" } } },
	FiddleFig = { Name = "Fiddle-leaf fig", Category = "Plants", Price = 2500, Size = { 2.36, 2.3, 5.84 }, Parts = { Main = { "Concrete", "EDE6DC" }, Trim = { "Wood", "8B5E3C" } } },
	HangingPlant = { Name = "Hanging plant", Category = "Plants", Price = 1500, Wall = true, Size = { 1.18, 1.13, 3.12 }, Bottom = 0.22, Parts = { Main = { "Concrete", "FFB3C7" } } },
	Succulents = { Name = "Succulent box", Category = "Plants", Price = 900, Size = { 2.4, 0.9, 1 }, Parts = { Main = { "Wood", "C79A6E" }, Details = { "SmoothPlastic", "FF9EC4" } } },
	TulipVase = { Name = "Tulip vase", Category = "Plants", Price = 1000, Size = { 1.06, 1.04, 2.51 }, Parts = { Main = { "Glass", "DCEBFF", 0.3 }, Details = { "SmoothPlastic", "FF9EC4" } } },
	Palm = { Name = "Palm", Category = "Plants", Price = 3000, Size = { 3.66, 3.66, 5.46 }, Parts = { Main = { "Concrete", "F3EEE0" }, Trim = { "Wood", "8B5E3C" } } },
	-- rugs (pack 2)
	RugChecker = { Name = "Checker rug", Category = "Rugs", Price = 2000, Rug = true, Size = { 7, 5, 0.09 }, Parts = { Main = { "Carpet", "FBF7F0" }, Details = { "Carpet", "A7E9B8" } } },
	RugStar = { Name = "Star rug", Category = "Rugs", Price = 2000, Rug = true, Size = { 6.08, 6.4, 0.09 }, Parts = { Main = { "Carpet", "FFE07A" }, Details = { "Carpet", "FFF1B8" } } },
	RugCloud = { Name = "Cloud rug", Category = "Rugs", Price = 2000, Rug = true, Size = { 7.2, 4.6, 0.08 }, Parts = { Main = { "Carpet", "DCEBFF" }, Details = { "Carpet", "FFFFFF" } } },
	RugRunner = { Name = "Runner rug", Category = "Rugs", Price = 1500, Rug = true, Size = { 3, 9, 0.09 }, Parts = { Main = { "Carpet", "D8C4FF" }, Details = { "Carpet", "FBF7F0" } } },
	-- decor (pack 2)
	WallTV = { Name = "Wall TV", Category = "Decor", Price = 6000, Wall = true, Size = { 4.8, 0.22, 2.8 }, Parts = { Light = { "Neon", "7A5CFF" } } },
	GamingPC = { Name = "Gaming PC", Category = "Decor", Price = 5000, Size = { 1.04, 2.2, 2.45 }, Parts = { Light = { "Neon", "3BE3E0" } } },
	KeyboardPiano = { Name = "Keyboard", Category = "Decor", Price = 4000, Size = { 4.4, 1.5, 2.78 }, Parts = { Main = { "SmoothPlastic", "FBF7F0" }, Trim = { "Metal", "3A3550" }, Details = { "SmoothPlastic", "FFFFFF" } } },
	MicStand = { Name = "Mic stand", Category = "Decor", Price = 2500, Size = { 1.2, 2.04, 5.32 }, Parts = { Details = { "Metal", "C9C4D6" } } },
	PlushBear = { Name = "Big plush bear", Category = "Decor", Price = 3500, Size = { 2.26, 2.22, 3 }, Parts = { Main = { "Fabric", "E8C9A8" }, Details = { "Fabric", "FF9EC4" } } },
	PlushBunny = { Name = "Plush bunny", Category = "Decor", Price = 2000, Size = { 1.3, 1.2, 2.85 }, Parts = { Main = { "Fabric", "FFFFFF" }, Details = { "Fabric", "FFB3C7" } } },
	Aquarium = { Name = "Aquarium", Category = "Decor", Price = 8000, Size = { 3.6, 1.4, 3.83 }, Parts = { Trim = { "Wood", "FBF7F0" }, Details = { "SmoothPlastic", "F2E3C4" }, Glass = { "SmoothPlastic", "BFE6FF", 0.7 }, Light = { "Neon", "FF9EC4" } } },
	WallShelf = { Name = "Wall shelf", Category = "Decor", Price = 1500, Wall = true, Size = { 3.6, 1, 1.06 }, Parts = { Main = { "Wood", "FBF7F0" }, Trim = { "SmoothPlastic", "FFE07A" }, Details = { "SmoothPlastic", "B9A6FF" } } },
	FanBanner = { Name = "Slogan banner", Category = "Decor", Price = 2000, Wall = true, Size = { 5.3, 0.15, 2 }, Parts = { Main = { "Fabric", "FF9EC4" }, Trim = { "SmoothPlastic", "FFFFFF" }, Details = { "Fabric", "FFFFFF" } } },
	Easel = { Name = "Easel", Category = "Decor", Price = 2000, Size = { 2.12, 2.84, 4.89 }, Parts = { Main = { "Fabric", "FBF7F0" }, Trim = { "Wood", "C79A6E" }, Details = { "SmoothPlastic", "FF5A4E" } } },
	Pegboard = { Name = "Pegboard", Category = "Decor", Price = 2500, Wall = true, Size = { 4, 0.67, 3 }, Parts = { Main = { "Wood", "FFE3F0" }, Trim = { "SmoothPlastic", "9ED8F5" }, Details = { "Fabric", "FFE07A" } } },
	XmasTree = { Name = "Holiday tree", Category = "Decor", Price = 5000, Size = { 2.86, 2.86, 6 }, Parts = { Details = { "SmoothPlastic", "FF5A4E" }, Trim = { "Wood", "8B5E3C" } } },
}

local CATEGORIES = { "Cards", "Seating", "Beds", "Tables", "Storage", "Lighting", "Ceiling", "LEDs", "Plants", "Rugs", "Decor" } -- (K-pop pieces are Decor)

-- everyone's first room: { Id, x, z, turn (0–3, 0 = facing the door), wall?, height? }
-- the three old display cases become the glass case, the pedestal and the triple frame
local STARTER = { -- (a Cosy room, 24 × 20: BuildConstants.SIZES)
	{ I = "RugRound", X = 0, Z = 1, R = 0 },
	{ I = "TrophyShelf", X = 7, Z = -9, R = 0 },
	{ I = "GlassCase", X = -1.5, Z = -8.5, R = 0 },
	{ I = "TripleFrame", W = "B", X = -1.5, Y = 6 },
	{ I = "BedSingle", X = -10, Z = -6.5, R = 0 },
	{ I = "Armchair", X = 8, Z = 3, R = 3 },
	{ I = "FloorLamp", X = 10.5, Z = -3, R = 3 },
	{ I = "Monstera", X = -1.5, Z = 8.5, R = 0 },
	{ I = "CardPedestal", X = -4, Z = 2.5, R = 0 },
}

-- Paint's swatches (board 116): the game's palette, light to dark by hue
local PAINT = {
	"FFFFFF", "FBF7F0", "F3EEE0", "FFE3F0", "FFB3C7", "FF9EC4", "FF5A4E", "C9302C", "FFF1B8", "FFE07A", "F2C94C", "E4F7EA",
	"A7E9B8", "5FBF7A", "DCEBFF", "9ED8F5", "4A90D9", "D8C4FF", "B9A6FF", "7A5CFF", "C9B8A6", "8B5E3C", "3A3550", "1E1B2E",
}

-- LIGHT in Decorate (board 121): a lamp's / ceiling light's / LED's own colour and effect
local LIGHT = {
	COLOURS = { "FFE2B8", "FF5FA8", "FF9EC4", "FF5A4E", "FFB36B", "FFE07A", "A7E9B8", "3BE3E0", "9ED8F5", "2F7DFF", "B9A6FF", "7A5CFF", "FFFFFF", "RAINBOW" },
	EFFECTS = { "SOLID", "BREATHE", "WAVE", "TWINKLE", "BEAT" },
}

local FurnitureConstants = {
	LIGHT = LIGHT,
	PAINT = PAINT,
	ITEMS = ITEMS,
	FIXED = FIXED,
	CATEGORIES = CATEGORIES,
	STARTER = STARTER,
	ROOM = { W = 30, D = 24, H = 13 }, -- (a Big room; each size: BuildConstants.SIZES)
	GRID = 0.5, -- placement snaps to this
	MAX_ITEMS = 80, -- pieces in the biggest room (each size has its own Max: BuildConstants.SIZES)
	LAYOUT_MAX = 6000, -- characters of a saved layout
	WALLS = { B = true, L = true, R = true }, -- back, left, right (the front has the door)
}
for id, item in ITEMS do
	item.Id = id
end
return table.freeze(FurnitureConstants)
