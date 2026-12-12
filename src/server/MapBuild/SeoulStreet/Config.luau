--| SeoulStreet · Config
-- Everything you'd want to change about the street lives in this file: colours, sizes, shop names,
-- sign text, where the lamps and trees go, the lighting. Nothing here builds anything.
-- After editing, rebuild from the command bar in Edit mode (see init.luau for the commands).
--
-- Coordinates are local to Config.Origin: X runs along the street toward the plaza, Z runs across it
-- (north is -Z), and Y = 0 is the road surface. Pavements and plazas sit Street.SidewalkHeight above it.

local Config = {}

Config.ModelName = "SeoulStreet"
Config.Parent = "Map" -- the street lives in Workspace.Map (the game's map) once SeoulStreet.Switchover() has run
Config.Origin = CFrame.new(1200, 2, 0)

--| Colours (hex)

Config.Palette = {
	-- brand
	Ink = "1E1B2E", Cream = "FBF7F0", Pink = "FF9EC4", Lilac = "B9A6FF", Blue = "9ED8F5", Mint = "A7E9B8", Yellow = "FFE07A", Red = "FF5A4E",
	-- ground
	Asphalt = "34323F", AsphaltPatch = "2C2A36", Paver = "77718C", PaverBand = "5F5A75", Curb = "ABA6BA", Tactile = "B08E3C", Marking = "DCD8E6",
	PlazaPaver = "837C9B", PlazaBand = "A29BBA", PlazaInlay = "C9BFD9",
	-- structure
	Steel = "4A4660", SteelLight = "9C97B0", SignCase = "1B1926", Wood = "8A5A3C", WoodDark = "5B3A28", Concrete = "B9B4C6", White = "F4F1F8",
	-- glass and windows
	GlassShop = "CFE9F5", GlassDark = "1A2040", WindowWarm = "E6D3AE", WindowCool = "9DB8DE", WindowTV = "9AA6E6", Blind = "CDBF9F",
	-- planting
	Leaf = { "3F7D4E", "4C9160", "356B45", "5BA06A" },
	Ginkgo = { "E0B84A", "D1A636", "EBC965" },
	Blossom = { "F5B8D2", "FFC4DC", "EFA3C4" },
	Trunk = "4A3A33",
	-- light colours
	LampWarm = "FFD2A0", ShopWarm = "FFE4C2",
	-- rooftops
	RoofGreen = "3E7F63", RoofGrey = "5B5870",
}

--| Fonts (name -> { family, weight }). Korean text falls back to the system Korean font.

Config.Fonts = {
	Heavy = { "rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy },
	Round = { "rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Regular },
	Poster = { "rbxasset://fonts/families/Bangers.json", Enum.FontWeight.Regular },
	Condensed = { "rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold },
	Tech = { "rbxasset://fonts/families/Michroma.json", Enum.FontWeight.Regular },
	Marker = { "rbxasset://fonts/families/PermanentMarker.json", Enum.FontWeight.Regular },
	Soft = { "rbxasset://fonts/families/Nunito.json", Enum.FontWeight.ExtraBold },
	Serif = { "rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold },
}

--| Street

Config.Street = {
	Length = 200, -- the road runs from X = -Length/2 to +Length/2
	RoadHalfWidth = 10,
	FacadeZ = 20, -- shop fronts stand this far from the centre line
	SidewalkHeight = 0.5,
	BlockDepth = 58, -- how far the raised pavement runs back under the buildings
	Crosswalks = { -88, 0, 88 }, -- X of each zebra crossing
	CrosswalkWidth = 9,
}

--| Buildings

Config.Building = {
	GroundHeight = 13, -- the shop floor
	FloorHeight = 10, -- every floor above it
	PierWidth = 1.2,
	HeaderHeight = 2.6, -- the band above the shop opening that carries the main sign
	InteriorDepth = 11,
	LitChance = 0.42, -- share of upper windows with the lights on
	BlindChance = 0.35,
	ACChance = 0.4,
	Glow = { 0.4, 0.7 }, -- lit windows get a transparency in this range (higher = dimmer)
	ShopLight = { Range = 20, Brightness = 0.45 }, -- inside each ordinary shop
	LandmarkLight = { Range = 26, Brightness = 1.3 }, -- inside each landmark shop (brighter, so they stand out)
	Canopy = { Depth = 4, Thickness = 1.3, Light = 1.4, Drop = 1.2 }, -- the landmark marquee (Drop: how far under the sign it hangs, so the sign shows over it from the pavement)
	Badge = { Diameter = 5.2, Height = 4.2 }, -- the landmark badge: size, and how far above the shop floor line
	SoffitLight = { Range = 17, Brightness = 1.1 }, -- warm wash from under the shop sign onto the pavement
	SignLight = { Range = 9, Brightness = 0.5 }, -- the sign's own colour, glowing outward
}

-- One entry per building. Side "N"/"S" puts it on the street at X (Setback pushes it back from the
-- pavement); At = { x, z, yaw } places it anywhere (yaw 0 faces south, 180 north, -90 west, 90 east).
--   Material: Tile | Brick | Concrete | Plaster | Smooth        Windows: punch | ribbon
--   Ground.Type: glass | open | cafe | food | popup | shutter   Ground.Interior: see Interiors.luau
--   Fascia = the main shop sign; Vertical = blade signs; Upper = one sign per upper floor
--   Front = props on the pavement outside (see Building.luau, FRONT_PROPS)
--   Roof.Items: bulkhead | tank | hvac | duct | antenna | dish | garden      Roof.Sign = rooftop billboard
--   Landmark = a shop players can go into. It gets the landmark look so it reads from down the street:
--     a deep outlined marquee canopy with bulbs, a round lit badge on a bracket (Icon: cards | swap |
--     star | mic | note | camera, on the Side "L"/"R" pier), a light runner from the door to the kerb,
--     wider doors and a brighter interior. Colour is the shop's pastel.
Config.Lots = {
	---- north side, west to east
	{
		Name = "N1_PocaMarket", Side = "N", X = -85, Width = 30, Depth = 28, Floors = 5,
		Landmark = { Icon = "cards", Colour = "FF9EC4", Side = "L" },
		Material = "Tile", Wall = "E6DFD3", Trim = "3A3550",
		Ground = { Type = "open", Interior = "arcade", Depth = 13, Accent = "FF9EC4", Floor = "E9E4F2" },
		Fascia = { Ko = "포카마켓", En = "POCA MARKET", Bg = "FF9EC4", Fg = "1E1B2E", Font = "Round" },
		Vertical = { { Ko = "포토카드", En = "PACKS", Bg = "FF9EC4", Fg = "1E1B2E", From = 2, To = 4, Bay = "R" } },
		Upper = {
			{ Floor = 2, Ko = "네일 · 속눈썹", En = "NAIL & LASH", Bg = "FBF7F0", Fg = "C93C74" },
			{ Floor = 3, Ko = "보컬 학원", En = "VOCAL ACADEMY", Bg = "2B3A8C", Fg = "FFFFFF" },
			{ Floor = 4, Ko = "댄스 스튜디오", En = "DANCE STUDIO", Bg = "1E1B2E", Fg = "FFE07A" },
		},
		Front = { "planter", "rack" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "tank", "hvac", "hvac", "antenna" } },
	},
	{
		Name = "N2_TradeIn", Side = "N", X = -53, Width = 32, Depth = 26, Floors = 3,
		Landmark = { Icon = "swap", Colour = "FFE07A", Side = "R" },
		Material = "Brick", Wall = "9A4C3F", Trim = "F1E7D6",
		Ground = { Type = "glass", Interior = "record", Accent = "FFE07A", Frame = "1F3D36", Awning = { "2E6B5E", "F4EBD8" } },
		Fascia = { Ko = "교환소", En = "TRADE-IN COUNTER", Bg = "1F3D36", Fg = "FFE07A", Font = "Serif" },
		Vertical = { { Ko = "교환", En = "TRADE", Bg = "FFE07A", Fg = "1E1B2E", From = 2, To = 3, Bay = "L" } },
		Upper = {
			{ Floor = 2, Ko = "만화카페", En = "COMIC CAFE", Bg = "F26B4E", Fg = "FFFFFF" },
			{ Floor = 3, Ko = "당구장", En = "BILLIARDS", Bg = "1D5C8F", Fg = "FFFFFF" },
		},
		Front = { "crates", "planter", "aboard", "bench" },
		Roof = {
			Deck = "RoofGrey", Items = { "bulkhead", "hvac", "garden" },
			Sign = { Ko = "새 앨범 발매", En = "NEW ALBUM · OUT NOW", From = "B9A6FF", To = "FF9EC4", Fg = "1E1B2E" },
		},
	},
	{
		Name = "N3_PopUpA", Side = "N", X = -25, Width = 22, Depth = 26, Floors = 4,
		Landmark = { Icon = "star", Colour = "FF9EC4", Side = "L" },
		Material = "Concrete", Wall = "CFCBD8", Trim = "2A2540", Windows = "ribbon",
		Ground = { Type = "popup", Interior = "gallery", Accent = "FF9EC4", Frame = "FBF7F0", Floor = "F4F1F8" },
		Fascia = { Ko = "팝업스토어", En = "POP-UP · NEON", Bg = "1E1B2E", Fg = "FF9EC4", Font = "Tech" },
		Vertical = { { Ko = "팝업", En = "OPEN", Bg = "FF9EC4", Fg = "1E1B2E", From = 2, To = 3, Bay = "R" } },
		Upper = { { Floor = 3, Ko = "스터디카페", En = "STUDY CAFE", Bg = "F4EBD8", Fg = "3A3550" } },
		Front = { "stanchions", "rack" },
		Roof = { Deck = "RoofGrey", Items = { "hvac", "hvac", "dish", "antenna" } },
	},
	{
		Name = "N4_Cafe", Side = "N", X = 0, Width = 26, Depth = 26, Floors = 4,
		Material = "Plaster", Wall = "EFE1CF", Trim = "6B4A36", Balcony = true,
		Ground = { Type = "cafe", Interior = "cafe", Accent = "C98B5E", Frame = "6B4A36", Floor = "B88A62", Awning = { "B9A6FF", "FBF7F0" } },
		Fascia = { Ko = "달빛 카페", En = "MOONLIGHT COFFEE", Bg = "FBF7F0", Fg = "4A3B6B", Font = "Serif" },
		Vertical = { { Ko = "카페", En = "CAFE", Bg = "B9A6FF", Fg = "1E1B2E", From = 2, To = 3, Bay = "L" } },
		Upper = {
			{ Floor = 2, Ko = "베이커리", En = "BAKERY", Bg = "FFE07A", Fg = "5A3A1E" },
			{ Floor = 4, Ko = "요가 · 필라테스", En = "YOGA", Bg = "A7E9B8", Fg = "1E1B2E" },
		},
		Front = { "tables", "planter", "aboard", "tables" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "garden", "tank" } },
	},
	{
		Name = "N5_Chicken", Side = "N", X = 25, Width = 22, Depth = 26, Floors = 5,
		Material = "Tile", Wall = "B98F6F", Trim = "3B2A22",
		Ground = {
			Type = "food", Interior = "kitchen", Accent = "D62B1F", Frame = "3B2A22", Floor = "D8D2C4",
			Menu = { { "후라이드", "18,000" }, { "양념치킨", "19,000" }, { "간장치킨", "19,000" }, { "치즈볼", "5,000" } },
		},
		Fascia = { Ko = "꼬꼬치킨", En = "KKOKKO FRIED CHICKEN", Bg = "FFD23F", Fg = "C4261B", Font = "Poster" },
		Vertical = { { Ko = "치킨맥주", En = "CHICKEN", Bg = "C4261B", Fg = "FFE07A", From = 2, To = 4, Bay = "R" } },
		Upper = {
			{ Floor = 2, Ko = "떡볶이 분식", En = "TTEOKBOKKI", Bg = "FF5A4E", Fg = "FFFFFF" },
			{ Floor = 3, Ko = "PC방", En = "PC ROOM 24H", Bg = "1E1B2E", Fg = "9ED8F5" },
			{ Floor = 5, Ko = "고시원", En = "", Bg = "FBF7F0", Fg = "3A3550" },
		},
		Front = { "stools", "scooter", "crates" },
		Roof = { Deck = "RoofGreen", Items = { "tank", "hvac", "duct", "antenna" } },
	},
	{
		-- the fan room apartments (design board 119): the flats the players' fan rooms are in. The
		-- lobby door is the way in (Apartments: its FanRoomDoor prompt opens the Rooms screen), every
		-- window is a flat (curtains, some LED strips) that the client lights by how many players
		-- are in their rooms (RoomController)
		Name = "N6_FanRooms", Side = "N", X = 50, Width = 26, Depth = 26, Floors = 6,
		Material = "Brick", Wall = "8E7CC3", Trim = "ECE8F4", Balcony = true, Apartments = true,
		Ground = { Type = "glass", Interior = "lobby", Accent = "FF9EC4", Frame = "1E1B2E", Floor = "D9CFE8", BackWall = "F3E3D3" },
		Fascia = { Ko = "팬룸 맨션", En = "FAN ROOM APARTMENTS", Bg = "1E1B2E", Fg = "FF9EC4", Font = "Heavy" },
		Landmark = { Icon = "home", Colour = "FF9EC4", Side = "R" },
		-- what it is, from the pavement: a display board behind each window and a chalk board
		Displays = {
			{ Title = "YOUR OWN FAN ROOM", Line = "decorate it your way", Colour = "FFB8D6" },
			{ Title = "SHOW OFF YOUR CARDS", Line = "visit your friends' rooms", Colour = "C9BCFF", Art = "cards" },
		},
		Front = { "aboard" },
		Board = { Title = "FAN ROOMS", Lines = { "your own room ♡", "show off cards", "visit friends" } },
		Roof = {
			Deck = "RoofGreen", Items = { "tank", "antenna", "garden" },
			Sign = { Ko = "팬룸", En = "FAN ROOMS · 팬룸 맨션", From = "FF9EC4", To = "B9A6FF", Fg = "1E1B2E" },
		},
	},
	{
		Name = "N7_Mart", Side = "N", X = 82, Width = 36, Depth = 28, Floors = 6,
		Material = "Tile", Wall = "D7DEE8", Trim = "24506E",
		Ground = { Type = "glass", Interior = "mart", Accent = "2FA36B", Frame = "F4F1F8", Floor = "ECEAF2", Door = "left" },
		Fascia = { Ko = "이십사 마트", En = "24 MART", Bg = "F4F1F8", Fg = "1D7A4A", Font = "Heavy" },
		Vertical = {
			{ Ko = "편의점", En = "24H", Bg = "1D7A4A", Fg = "FFFFFF", From = 2, To = 4, Bay = "R" },
			{ Ko = "노래방", En = "5F", Bg = "C93C74", Fg = "FFE07A", From = 4, To = 6, Bay = "L" },
		},
		Upper = {
			{ Floor = 2, Ko = "약국", En = "PHARMACY", Bg = "FFFFFF", Fg = "1D7A4A" },
			{ Floor = 3, Ko = "치과", En = "DENTAL CLINIC", Bg = "EAF4FF", Fg = "1D5C8F" },
			{ Floor = 5, Ko = "코인 노래방", En = "COIN NORAEBANG", Bg = "C93C74", Fg = "FFE07A" },
			{ Floor = 6, Ko = "루프탑 바", En = "ROOFTOP BAR", Bg = "1E1B2E", Fg = "FF9EC4" },
		},
		Front = { "stools", "vending", "bins", "planter" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "tank", "hvac", "hvac", "antenna", "dish" } },
	},

	---- south side, west to east
	{
		Name = "S1_SwapSpot", Side = "S", X = -80, Width = 40, Depth = 20, Floors = 4, Setback = 26,
		Landmark = { Icon = "market", Colour = "9ED8F5", Side = "L" },
		Material = "Brick", Wall = "74608C", Trim = "F1E7D6", Balcony = true,
		Ground = { Type = "glass", Interior = "shelves", Accent = "9ED8F5", Frame = "F1E7D6" },
		Fascia = { Ko = "카드 마켓", En = "MARKET", Bg = "9ED8F5", Fg = "1E1B2E", Font = "Round" },
		Vertical = { { Ko = "사고팔기", En = "BUY · SELL", Bg = "9ED8F5", Fg = "1E1B2E", From = 2, To = 3, Bay = "R" } },
		Upper = {
			{ Floor = 2, Ko = "보드게임 카페", En = "BOARD GAMES", Bg = "FFE07A", Fg = "1E1B2E" },
			{ Floor = 4, Ko = "화실", En = "ART STUDIO", Bg = "FBF7F0", Fg = "74608C" },
		},
		Front = { "planter", "planter" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "garden", "tank", "antenna" } },
	},
	{
		Name = "S2_PopUpB", Side = "S", X = -46, Width = 26, Depth = 26, Floors = 6,
		Material = "Tile", Wall = "5F5B7A", Trim = "DAD5EA",
		Ground = { Type = "shutter", Accent = "A7E9B8" },
		Fascia = { Ko = "팝업 준비중", En = "NEXT POP-UP SOON", Bg = "2E2A44", Fg = "A7E9B8", Font = "Tech", Dim = true },
		Vertical = { { Ko = "스크린골프", En = "4F", Bg = "1D7A4A", Fg = "FFFFFF", From = 3, To = 5, Bay = "L" } },
		Upper = {
			{ Floor = 2, Ko = "한의원", En = "KOREAN MEDICINE", Bg = "F1E7D6", Fg = "5A3A1E" },
			{ Floor = 3, Ko = "영어학원", En = "ENGLISH ACADEMY", Bg = "2B3A8C", Fg = "FFFFFF" },
			{ Floor = 5, Ko = "만화방", En = "COMICS", Bg = "FF5A4E", Fg = "FFFFFF" },
			{ Floor = 6, Ko = "찜질방", En = "SAUNA 24H", Bg = "FFE07A", Fg = "1E1B2E" },
		},
		Front = { "vending", "bins" },
		Roof = { Deck = "RoofGrey", Items = { "bulkhead", "tank", "hvac", "antenna", "dish" } },
	},
	{
		Name = "S3_StageShop", Side = "S", X = -9, Width = 46, Depth = 28, Floors = 3,
		-- the entertainment agency (was the Stage Shop): Jae the Idol Manager outside runs idol schedules
		Landmark = { Icon = "star", Colour = "9ED8F5", Side = "R" },
		Material = "Smooth", Wall = "2A2540", Trim = "9ED8F5", Windows = "ribbon",
		Ground = { Type = "glass", Interior = "agency", Accent = "9ED8F5", Frame = "1E1B2E", Floor = "E9E4F2" },
		Fascia = { Ko = "스타라이트 엔터", En = "STARLIGHT ENT.", Bg = "1E1B2E", Fg = "9ED8F5", Font = "Heavy" },
		Screen = { From = 2, To = 3, Width = 26, Ko = "오늘의 스케줄", En = "TODAY'S SCHEDULES · ASK JAE", ColorFrom = "9ED8F5", ColorTo = "FF9EC4", Fg = "1E1B2E" },
		Front = { "planter", "rack", "planter", "bench" },
		Roof = { Deck = "RoofGrey", Items = { "hvac", "hvac", "duct", "bulkhead", "dish" } },
	},
	{
		Name = "S4_DailySong", Side = "S", X = 25.5, Width = 21, Depth = 18, Floors = 4, Setback = 9,
		Landmark = { Icon = "note", Colour = "FF9EC4", Side = "R" },
		Material = "Plaster", Wall = "E8C9C4", Trim = "5B3A4A",
		Ground = { Type = "glass", Interior = "record", Accent = "FF9EC4", Frame = "5B3A4A" },
		Fascia = { Ko = "오늘의 노래", En = "DAILY SONG RADIO", Bg = "5B3A4A", Fg = "FFE07A", Font = "Soft" },
		Upper = {
			{ Floor = 2, Ko = "녹음실", En = "RECORDING STUDIO", Bg = "1E1B2E", Fg = "FF9EC4" },
			{ Floor = 3, Ko = "기타 교습소", En = "GUITAR LESSONS", Bg = "FBF7F0", Fg = "5B3A4A" },
		},
		Roof = { Deck = "RoofGreen", Items = { "antenna", "hvac", "tank" } },
	},
	{
		Name = "S5_PhotoBooth", Side = "S", X = 53, Width = 34, Depth = 28, Floors = 5,
		Landmark = { Icon = "camera", Colour = "B9A6FF", Side = "R" },
		Material = "Tile", Wall = "E3D9EC", Trim = "4A3B6B",
		Ground = { Type = "open", Interior = "arcade", Depth = 13, Accent = "B9A6FF", Floor = "E9E4F2" },
		Fascia = { Ko = "스티커 사진", En = "PHOTO BOOTH", Bg = "B9A6FF", Fg = "1E1B2E", Font = "Round" },
		Vertical = { { Ko = "사진", En = "PHOTO", Bg = "B9A6FF", Fg = "1E1B2E", From = 2, To = 3, Bay = "L" } },
		Upper = {
			{ Floor = 2, Ko = "인형뽑기", En = "CLAW ARCADE", Bg = "FF9EC4", Fg = "1E1B2E" },
			{ Floor = 3, Ko = "방탈출", En = "ESCAPE ROOM", Bg = "1E1B2E", Fg = "A7E9B8" },
			{ Floor = 5, Ko = "스터디룸", En = "STUDY ROOM", Bg = "FBF7F0", Fg = "4A3B6B" },
		},
		Front = { "planter", "bench" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "hvac", "tank", "garden", "antenna" } },
	},
	{
		Name = "S7_Noraebang", Side = "S", X = 78, Width = 16, Depth = 28, Floors = 6,
		Material = "Tile", Wall = "3A3550", Trim = "FF9EC4",
		Ground = { Type = "glass", Interior = "lobby", Accent = "FF9EC4", Frame = "1E1B2E", Floor = "2A2540", BackWall = "4A3F63" },
		Fascia = { Ko = "별빛 노래방", En = "COIN NORAEBANG", Bg = "1E1B2E", Fg = "FF9EC4", Font = "Round" },
		Vertical = { { Ko = "노래방", En = "24H", Bg = "C93C74", Fg = "FFE07A", From = 2, To = 5, Bay = "L" } },
		Upper = {
			{ Floor = 3, Ko = "녹음 부스", En = "RECORDING BOOTH", Bg = "FBF7F0", Fg = "3A3550" },
			{ Floor = 5, Ko = "댄스 연습실", En = "DANCE ROOM", Bg = "FFE07A", Fg = "1E1B2E" },
		},
		Roof = { Deck = "RoofGrey", Items = { "hvac", "antenna" } },
	},
	{
		Name = "S6_SnackBar", Side = "S", X = 93, Width = 14, Depth = 28, Floors = 4,
		Material = "Brick", Wall = "8B5A44", Trim = "F1E7D6",
		Ground = {
			Type = "food", Interior = "kitchen", Accent = "FF5A4E", Frame = "3B2A22", Floor = "D8D2C4",
			Menu = { { "떡볶이", "4,500" }, { "김밥", "3,500" } },
		},
		Fascia = { Ko = "엄마손 분식", En = "SNACK BAR", Bg = "FF5A4E", Fg = "FFFFFF", Font = "Soft" },
		Vertical = { { Ko = "분식", En = "SNACK", Bg = "FF5A4E", Fg = "FFFFFF", From = 2, To = 3, Bay = "R" } },
		Upper = { { Floor = 3, Ko = "코인 세탁", En = "LAUNDRY", Bg = "9ED8F5", Fg = "1E1B2E" } },
		Front = { "stools" },
		Roof = { Deck = "RoofGrey", Items = { "tank", "antenna" } },
	},

	---- around the plaza
	{
		Name = "P1_Square", At = { 215, 0, -90 }, Width = 132, Depth = 26, Floors = 6,
		Material = "Smooth", Wall = "2B2848", Trim = "8F87C9", Windows = "ribbon", BayWidth = 8.4,
		Ground = { Type = "glass", Interior = "lobby", Accent = "9ED8F5", Frame = "1E1B2E", Floor = "D9D4E6", Depth = 9 },
		Fascia = { Ko = "케이팝 스퀘어", En = "K-POP SQUARE", Bg = "1E1B2E", Fg = "9ED8F5", Font = "Tech", Width = 40 },
		Skip = { From = 2, To = 5, HalfWidth = 35 }, -- the big screen hangs in front of these floors
		Roof = { Deck = "RoofGrey", Items = { "hvac", "hvac", "duct", "bulkhead", "antenna", "dish" } },
	},
	{
		Name = "P2_Beauty", At = { 118, -66, 0 }, Width = 34, Depth = 26, Floors = 7,
		Material = "Tile", Wall = "E9E0EE", Trim = "7A5C8E",
		Ground = { Type = "glass", Interior = "shelves", Accent = "FF9EC4", Frame = "F4F1F8", Floor = "F4F1F8" },
		Fascia = { Ko = "글로우 뷰티", En = "GLOW BEAUTY", Bg = "F4F1F8", Fg = "C93C74", Font = "Soft" },
		Vertical = { { Ko = "화장품", En = "K-BEAUTY", Bg = "FF9EC4", Fg = "1E1B2E", From = 2, To = 4, Bay = "L" } },
		Upper = {
			{ Floor = 2, Ko = "피부과", En = "SKIN CLINIC", Bg = "FFFFFF", Fg = "7A5C8E" },
			{ Floor = 4, Ko = "여행사", En = "TRAVEL", Bg = "9ED8F5", Fg = "1E1B2E" },
			{ Floor = 6, Ko = "게스트하우스", En = "GUESTHOUSE", Bg = "FFE07A", Fg = "1E1B2E" },
		},
		Front = { "planter", "aboard" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "tank", "hvac", "antenna" } },
	},
	{
		Name = "P3_Ramyun", At = { 161, -66, 0 }, Width = 50, Depth = 26, Floors = 5,
		Material = "Brick", Wall = "A65A44", Trim = "F1E7D6", Balcony = true,
		Ground = {
			Type = "food", Interior = "kitchen", Accent = "FF5A4E", Frame = "3B2A22", Floor = "D8D2C4",
			Menu = { { "한강라면", "4,000" }, { "치즈라면", "5,000" }, { "만두", "4,500" }, { "어묵", "2,000" }, { "식혜", "2,500" } },
		},
		Fascia = { Ko = "한강 라면", En = "HANGANG RAMYUN", Bg = "1E1B2E", Fg = "FF5A4E", Font = "Poster" },
		Vertical = { { Ko = "라면", En = "24H", Bg = "FF5A4E", Fg = "FFFFFF", From = 2, To = 3, Bay = "R" } },
		Upper = {
			{ Floor = 2, Ko = "호프 · 포차", En = "BEER HOF", Bg = "FFD23F", Fg = "3B2A22" },
			{ Floor = 3, Ko = "당구 · 다트", En = "POOL & DARTS", Bg = "1D5C8F", Fg = "FFFFFF" },
		},
		Front = { "stools", "stools", "crates" },
		Roof = { Deck = "RoofGrey", Items = { "tank", "hvac", "duct", "garden", "antenna" } },
	},
	{
		Name = "P4_Boba", At = { 118, 66, 180 }, Width = 34, Depth = 26, Floors = 4,
		Material = "Plaster", Wall = "F2DCC2", Trim = "6B4A36",
		Ground = { Type = "cafe", Interior = "cafe", Accent = "A7E9B8", Frame = "6B4A36", Floor = "B88A62", Awning = { "A7E9B8", "FBF7F0" } },
		Fascia = { Ko = "버블티 하우스", En = "BOBA HOUSE", Bg = "A7E9B8", Fg = "1E1B2E", Font = "Round" },
		Upper = {
			{ Floor = 2, Ko = "꽃집", En = "FLOWER SHOP", Bg = "FBF7F0", Fg = "C93C74" },
			{ Floor = 3, Ko = "필름 현상소", En = "FILM LAB", Bg = "1E1B2E", Fg = "FFE07A" },
		},
		Front = { "tables", "planter", "tables", "aboard" },
		Roof = {
			Deck = "RoofGreen", Items = { "garden", "bulkhead", "hvac" },
			Sign = { Ko = "컴백 12.24", En = "COMEBACK STAGE", From = "FF9EC4", To = "FFE07A", Fg = "1E1B2E" },
		},
	},
	{
		Name = "P5_Merch", At = { 161, 66, 180 }, Width = 50, Depth = 26, Floors = 6,
		Material = "Tile", Wall = "CBD6E6", Trim = "2B3A8C",
		Ground = { Type = "glass", Interior = "shelves", Accent = "B9A6FF", Frame = "2B3A8C", Floor = "ECEAF2" },
		Fascia = { Ko = "굿즈샵", En = "K-MERCH STORE", Bg = "2B3A8C", Fg = "FFFFFF", Font = "Heavy" },
		Vertical = { { Ko = "굿즈", En = "MERCH", Bg = "B9A6FF", Fg = "1E1B2E", From = 2, To = 4, Bay = "L" } },
		Upper = {
			{ Floor = 2, Ko = "응원봉 수리", En = "LIGHTSTICK REPAIR", Bg = "FFE07A", Fg = "1E1B2E" },
			{ Floor = 4, Ko = "안무 연습실", En = "PRACTICE ROOM", Bg = "1E1B2E", Fg = "B9A6FF" },
			{ Floor = 5, Ko = "법무사", En = "", Bg = "FBF7F0", Fg = "3A3550" },
		},
		Front = { "rack", "planter", "bench" },
		Roof = { Deck = "RoofGrey", Items = { "bulkhead", "tank", "hvac", "hvac", "dish" } },
	},

	{
		Name = "P6_BoardGames", At = { 200.5, -66, 0 }, Width = 27, Depth = 26, Floors = 5,
		Material = "Plaster", Wall = "D8E4DA", Trim = "2F5A46",
		Ground = { Type = "cafe", Interior = "cafe", Accent = "A7E9B8", Frame = "2F5A46", Floor = "B88A62", Awning = { "2F5A46", "F1E7D6" } },
		Fascia = { Ko = "보드게임 카페", En = "BOARD GAME CAFE", Bg = "2F5A46", Fg = "F1E7D6", Font = "Round" },
		Upper = {
			{ Floor = 3, Ko = "만화방", En = "MANHWA ROOM", Bg = "FFE07A", Fg = "1E1B2E" },
			{ Floor = 4, Ko = "네일샵", En = "NAIL BAR", Bg = "FF9EC4", Fg = "1E1B2E" },
		},
		Front = { "tables", "planter" },
		Roof = { Deck = "RoofGreen", Items = { "tank", "hvac", "antenna" } },
	},
	{
		Name = "P7_CornerMart", At = { 200.5, 66, 180 }, Width = 27, Depth = 26, Floors = 5,
		Material = "Tile", Wall = "D7DEE8", Trim = "24506E",
		Ground = { Type = "glass", Interior = "mart", Accent = "2FA36B", Frame = "F4F1F8", Floor = "ECEAF2", Door = "left" },
		Fascia = { Ko = "골목 편의점", En = "CORNER MART", Bg = "F4F1F8", Fg = "1D7A4A", Font = "Heavy" },
		Vertical = { { Ko = "편의점", En = "24H", Bg = "1D7A4A", Fg = "FFFFFF", From = 2, To = 4, Bay = "R" } },
		Upper = { { Floor = 3, Ko = "세무사", En = "", Bg = "FBF7F0", Fg = "3A3550" } },
		Front = { "vending", "bins" },
		Roof = { Deck = "RoofGrey", Items = { "hvac", "tank", "dish" } },
	},

	---- around the welcome plaza
	{
		-- the station building closes off the west end: what you see behind you when you spawn
		Name = "W0_Station", At = { -176, 0, 90 }, Width = 116, Depth = 26, Floors = 6,
		Material = "Tile", Wall = "3A3F66", Trim = "B9C4E6", Windows = "ribbon", BayWidth = 8,
		Ground = { Type = "glass", Interior = "lobby", Accent = "4FB3E8", Frame = "1E1B2E", Floor = "D9D4E6", Depth = 10 },
		Fascia = { Ko = "케이팝역", En = "K-POP STATION", Bg = "1E1B2E", Fg = "FFFFFF", Font = "Heavy", Width = 44 },
		Screen = { From = 2, To = 5, Width = 46, Ko = "컴백 D-DAY", En = "NEW COMEBACK · TONIGHT", ColorFrom = "FF9EC4", ColorTo = "B9A6FF", Fg = "1E1B2E" },
		Vertical = {
			{ Ko = "호텔", En = "HOTEL", Bg = "1E1B2E", Fg = "FFE07A", From = 3, To = 6, Bay = "L" },
			{ Ko = "면세점", En = "DUTY FREE", Bg = "C93C74", Fg = "FFFFFF", From = 2, To = 4, Bay = "R" },
		},
		Roof = {
			Deck = "RoofGrey", Items = { "hvac", "hvac", "tank", "bulkhead", "antenna", "dish" },
			Sign = { Ko = "케이팝 거리", En = "WELCOME TO K-POPPED!", From = "FFE07A", To = "FF9EC4", Fg = "1E1B2E" },
		},
	},
	{
		Name = "W1_Flowers", At = { -118, -30, 0 }, Width = 34, Depth = 24, Floors = 4,
		Material = "Plaster", Wall = "DDE6D8", Trim = "3F6B4E", Balcony = true,
		Ground = { Type = "cafe", Interior = "shelves", Accent = "A7E9B8", Frame = "3F6B4E", Awning = { "3F6B4E", "F1E7D6" } },
		Fascia = { Ko = "봄날 꽃집", En = "SPRING DAY FLOWERS", Bg = "3F6B4E", Fg = "F1E7D6", Font = "Serif" },
		Upper = { { Floor = 2, Ko = "수선집", En = "ALTERATIONS", Bg = "FBF7F0", Fg = "3A3550" } },
		Front = { "planter", "planter", "plants", "plants" },
		Roof = { Deck = "RoofGreen", Items = { "garden", "tank", "bulkhead" } },
	},
	{
		Name = "W2_Snacks", At = { -153, -30, 0 }, Width = 34, Depth = 24, Floors = 5,
		Material = "Tile", Wall = "C9B79F", Trim = "3B2A22",
		Ground = {
			Type = "food", Interior = "kitchen", Accent = "E08A2E", Frame = "3B2A22", Floor = "D8D2C4",
			Menu = { { "호떡", "2,000" }, { "붕어빵", "1,000" }, { "군고구마", "3,000" }, { "어묵", "1,500" } },
		},
		Fascia = { Ko = "길거리 간식", En = "STREET SNACKS", Bg = "E08A2E", Fg = "FFFFFF", Font = "Poster" },
		Vertical = { { Ko = "호떡", En = "HOT", Bg = "E08A2E", Fg = "FFFFFF", From = 2, To = 3, Bay = "R" } },
		Upper = {
			{ Floor = 2, Ko = "부동산", En = "REAL ESTATE", Bg = "FFE07A", Fg = "1E1B2E" },
			{ Floor = 4, Ko = "독서실", En = "READING ROOM", Bg = "2B3A8C", Fg = "FFFFFF" },
		},
		Front = { "stools", "crates" },
		Roof = { Deck = "RoofGrey", Items = { "tank", "hvac", "antenna" } },
	},
	{
		Name = "W3_Info", At = { -118, 30, 180 }, Width = 34, Depth = 24, Floors = 5,
		Material = "Tile", Wall = "D5DCE8", Trim = "24506E",
		Ground = { Type = "glass", Interior = "lobby", Accent = "9ED8F5", Frame = "24506E", Floor = "ECEAF2" },
		Fascia = { Ko = "관광 안내소", En = "TOURIST INFO", Bg = "24506E", Fg = "FFFFFF", Font = "Heavy" },
		Vertical = { { Ko = "환전", En = "EXCHANGE", Bg = "FFE07A", Fg = "1E1B2E", From = 2, To = 3, Bay = "L" } },
		Upper = {
			{ Floor = 3, Ko = "한국어 교실", En = "KOREAN CLASS", Bg = "FBF7F0", Fg = "24506E" },
			{ Floor = 4, Ko = "사진 스튜디오", En = "PHOTO STUDIO", Bg = "1E1B2E", Fg = "FFFFFF" },
		},
		Front = { "planter", "bench" },
		Roof = { Deck = "RoofGreen", Items = { "bulkhead", "hvac", "dish" } },
	},
	{
		Name = "W4_Books", At = { -153, 30, 180 }, Width = 34, Depth = 24, Floors = 3,
		Material = "Brick", Wall = "8E6A52", Trim = "F1E7D6",
		Ground = { Type = "glass", Interior = "shelves", Accent = "FFE07A", Frame = "3B2A22", Awning = { "8A2E2E", "F1E7D6" } },
		Fascia = { Ko = "골목 책방", En = "ALLEY BOOKS", Bg = "F1E7D6", Fg = "3B2A22", Font = "Serif" },
		Upper = { { Floor = 2, Ko = "찻집", En = "TEA HOUSE", Bg = "3F6B4E", Fg = "F1E7D6" } },
		Front = { "crates", "planter", "bench" },
		Roof = { Deck = "RoofGrey", Items = { "garden", "hvac" } },
	},
}

--| Streetscape (pavement furniture). Z signs: negative = north pavement, positive = south.

Config.Streetscape = {
	LampZ = 11.5,
	Lamps = { North = { -75, -37, 13, 63 }, South = { -62, -24, 14, 62 } },
	LampLight = { Range = 42, Brightness = 2, Angle = 140, Shadows = false },
	TreeZ = 12.5,
	-- Trees stand only in front of ordinary shops: any X in front of a Landmark shop is skipped, so the
	-- canopies never hide a landmark's badge or marquee.
	Trees = { North = { 4, 46, 88 }, South = { -46, 80, 95 } },
	Poles = { -69.5, -13.5, 37 }, -- utility poles on the north pavement, strung with wires
	PoleZ = 18.9,
	Extras = {
		{ Kind = "hydrant", At = { -30, -11.2, 0 } },
		{ Kind = "hydrant", At = { 52, 11.2, 0 } },
		{ Kind = "postbox", At = { 8, 11.6, 180 } },
		{ Kind = "bins", At = { -97, -12, 0 } },
		{ Kind = "bins", At = { 30, 11.8, 180 } },
		{ Kind = "bench", At = { -68, -12.6, 180 } },
		{ Kind = "bench", At = { 26, -12.6, 180 } },
		{ Kind = "bench", At = { -14, 12.6, 0 } },
	},
}

--| Plaza (east end): the tree, the big screen and leaderboards, and the six duel stages

Config.Plaza = {
	X0 = 100, X1 = 215, HalfDepth = 66,
	Centre = { 152, 0 }, -- the tree stands here
	PlinthDiameter = 36,
	Lamps = { { 104, -46 }, { 104, 46 }, { 200, -46 }, { 200, 46 } },
	Benches = 6, BenchRadius = 23,
	Screen = { X = 211.8, Y = 37.9, Width = 62, Height = 28 }, -- where the BigScreen fixture hangs
	BoardsX = 206, -- the leaderboards stand in front of the screen
	-- The duel stages stand in a ring round the tree, Radius from its middle, at these Angles (degrees,
	-- 0 = east toward the screen, 90 = south). None sit at 0 or 180, so the way in from the street and
	-- the view of the screen stay open. Each stage faces the tree and has a thin ring of its colour on
	-- the ground. Colours go with the stages in order.
	Stages = {
		Radius = 45, Angles = { 220, 270, 320, 140, 90, 40 },
		Colours = { "FF9EC4", "9ED8F5", "B9A6FF", "FFE07A", "A7E9B8", "FF9EC4" },
	},
	Extras = {
		{ Kind = "pojangmacha", At = { 206, -54, -90 }, Canopy = "E0672E", Ko = "떡볶이 · 어묵" },
		{ Kind = "pojangmacha", At = { 206, 54, -90 }, Canopy = "C4261B", Ko = "호떡 · 붕어빵" },
		{ Kind = "planterBig", At = { 110, -56, 0 } }, { Kind = "planterBig", At = { 110, 56, 0 } },
		{ Kind = "planterBig", At = { 194, -56, 0 } }, { Kind = "planterBig", At = { 194, 56, 0 } },
		{ Kind = "bins", At = { 101.6, -52, 90 } }, { Kind = "bins", At = { 101.6, 52, 90 } },
	},
}

--| Welcome plaza (west end) and the gateway into the street

Config.Welcome = {
	X0 = -172, X1 = -100, HalfDepth = 30,
	Gateway = {
		X = -100, HalfSpan = 18.5, Height = 21, Rise = 4,
		Column = "B8322C", Bands = { "2E6B5E", "2B5FA8", "F1E7D6" },
		Front = { Ko = "케이팝 거리", En = "K-POPPED! STREET", Bg = "1E1B2E", Fg = "FFE07A", Font = "Heavy" },
		Back = { Ko = "또 만나요", En = "SEE YOU SOON", Bg = "1E1B2E", Fg = "FF9EC4", Font = "Heavy" },
	},
	Lamps = { { -112, -22 }, { -112, 22 }, { -150, -22 }, { -150, 22 } },
	Trees = { { -128, -20 }, { -128, 20 } },
	Extras = {
		-- the station's name boards either side of the gate (Props.subwayExit is also available)
		{ Kind = "stationBoard", At = { -158, -27.5, 90 } },
		{ Kind = "stationBoard", At = { -158, 27.5, 90 } },
		{ Kind = "fanClubSign", At = { -133, -29.2, 0 } }, -- over the Fan Club machines (a fixture)
		{ Kind = "busShelter", At = { -136, 24, 180 } },
		{ Kind = "bench", At = { -124, -24.5, 0 } },
		{ Kind = "bench", At = { -142, -24.5, 0 } },
		{ Kind = "bins", At = { -108, 26, 180 } },
		{ Kind = "postbox", At = { -110, -26, 0 } },
	},
}

--| Landmark badge art (assets/ui/Map/Badge_<icon>.png, uploaded to the group): the whole badge
-- face (ring, cream disc, icon). An icon without one here is drawn from shapes (Signs DRAW).

Config.BadgeImages = {
	cards = "rbxassetid://76968882408316",
	swap = "rbxassetid://97525249665278",
	star = "rbxassetid://109501086776943",
	home = "rbxassetid://78468210045054",
	market = "rbxassetid://72590394734561",
	mic = "rbxassetid://105432130621568",
	note = "rbxassetid://105310844319339",
	camera = "rbxassetid://72343706497284",
}

--| Market pocket park (in front of S1; was the Swap Spot)

Config.SwapPark = { X0 = -100, X1 = -60, Z0 = 20, Z1 = 46, Deck = "8A5A3C" }

--| Skyline: cheap background buildings (one part each, lit-window textures)

Config.Skyline = {
	WindowTextures = { "rbxassetid://117773013062282", "rbxassetid://109725946121141" },
	Colours = { "2B2748", "332C55", "262B4F", "3A2F5C", "2A3156" },
	Base = "1C1A2C", -- the plain ground-floor band on the near rows (so windows don't start at the pavement)
	BaseHeight = 13,
	-- near rows: { from x, from z, to x, to z, depth, min height, max height }
	Rows = {
		{ -178, -72, 98, -72, 28, 52, 88 }, { 104, -108, 254, -108, 30, 78, 112 },
		{ 256, -96, 256, 96, 30, 84, 124 }, { -178, 84, -62, 84, 30, 52, 86 },
		{ -58, 64, 98, 64, 30, 50, 80 }, { -58, 92, 98, 92, 24, 70, 100 },
		{ 104, 108, 254, 108, 30, 78, 112 }, { -218, -96, -218, 96, 30, 70, 110 },
	},
	Blocks = { { 228, -79, 26, 26, 96 }, { 228, 79, 26, 26, 84 } }, -- { x, z, width, depth, height }
	Far = { Count = 70, Centre = { 40, 50 }, RadiusMin = 310, RadiusMax = 560, HeightMin = 120, HeightMax = 330 },
	Tower = { X = 330, Z = -400 }, -- a broadcast tower on a hill
}

--| Assets: the street trees are free Creator Store models. SeoulStreet.ImportAssets() loads each one,
-- strips anything that isn't the tree, and stores a ready-to-clone template in ServerStorage.<Folder>.
-- Without the templates the builder falls back to simple sphere trees, so the street still builds.
--   Trunk / Leaves = the names of those two mesh parts in the original model
--   Base = where the trunk meets the ground, as x, z from the middle of the trunk part (model's own size)
--   Height = how tall the tree should stand, in studs      PetalRate = falling petals per second, per emitter
Config.Assets = {
	Folder = "SeoulStreetAssets",
	Trees = {
		Cherry = { AssetId = 10586979345, Credit = "Cherry Blossom Tree by TheLunar_Mothz", Trunk = "MeshPart", Leaves = "Leaf", Base = { 6.9, -2 }, Height = 13, PetalRate = 2 },
		YellowBirch = { AssetId = 119994048581892, Credit = "Birch Tree by Striatp", Trunk = "Trunk", Leaves = "Leaves", Base = { 0, 0 }, Height = 18 },
	},
	Kinds = { yellow = { "YellowBirch" }, blossom = { "Cherry" } }, -- which templates each kind of tree picks from
}

--| Fixtures: the working game pieces, the instances the game's code looks for by name in
-- Workspace.Map (Map.DuelStages, Map.Landmarks.BigScreen, ...). The builder never creates or deletes
-- them; AdoptFixtures stands each one at its spot here. A fixture missing from Map is taken from the
-- old map (ServerStorage.Map_Legacy) at the same Path. Fixtures with no Path are decor kept in
-- Map.SeoulStreet.Fixtures.
--   Path = where it lives under Map          Pick = take only these children of the old one
--   X, Z = where its middle goes (leave out to keep it where it is)
--   Floor = the height its lowest point should rest at, or Lift = raise it this much from the draft
--   Upright / Front = its body part and a part on its front face, for machines that need turning
--   Face = the way the front should look (a unit vector in street space)
--   LookAt = { x, z }: turn it so its pivot faces that point     Turn = spin it this many degrees
--   Tone = recolour parts whose name matches (the old neon frames were blinding)
--   Size = resize it (a single part)     Enable = switch a SpawnLocation on
--   Copy = the draft copy it replaces (Switchover only: the live one takes the copy's exact pose)
Config.Fixtures = {
	{ Name = "SongRoll", Path = "StreetMachines.SongRoll", Copy = "PacksMachine1", X = -85, Z = -23, Floor = 0.6, Upright = "Base", Front = "Neon_Pink", Face = { 0, 0, 1 } },
	{ Name = "PhotoBooth", Path = "StreetMachines.PhotoBooth", Copy = "PhotoBoothMachine", X = 53, Z = 25, Floor = 0.6, Upright = "Body", Front = "Neon_Pink", Face = { 0, 0, -1 } },
	{ Name = "DailySongBooth", Path = "DailySongBooth", Copy = "DailySongBooth", X = 25.5, Z = 24.5, Lift = 0.5 },
	{ Name = "Tree", Path = "Christmas.Tree", Copy = "Tree", X = Config.Plaza.Centre[1], Z = Config.Plaza.Centre[2], Lift = 1.5 },
	{ Name = "Presents", Path = "Christmas.Presents", Copy = "Presents", X = Config.Plaza.Centre[1], Z = Config.Plaza.Centre[2], Lift = 1.5 },
	{ Name = "SnowFall", Path = "Christmas.SnowFall", X = 20, Z = 0, Size = { 460, 1, 250 } },
	{ Name = "Leaderboards", Path = "Landmarks.Leaderboards", Copy = "Leaderboards", X = Config.Plaza.BoardsX, Z = 0, Lift = 0.5, Turn = 180, Tone = { Match = "^Frame", Material = "Metal", Color = "2A2540" } },
	{ Name = "BigScreen", Path = "Landmarks.BigScreen", Copy = "BigScreen", X = Config.Plaza.Screen.X, Z = 0, Turn = 180 },
	-- the Fan Club vending machines (join the group / favourite), by the spawn
	{ Name = "FanClub", Path = "Street.StreetProps", Pick = { "Vending", "VendingFront", "VendingSlot" }, X = -133, Z = -27.6, Floor = 0.5 },
	{ Name = "SpawnLocation", Path = "SpawnLocation", X = -150, Z = 0, Floor = 0.5, Enable = true },
	{ Name = "Gate", X = -166, Z = 0, Lift = 0.5 },
}

-- Duel stages (the game's DuelStage models, by name) stand on the ring round the tree, facing it.
Config.DuelStageNames = { "DuelStage2", "DuelStage3", "DuelStage4", "DuelStage5", "DuelStage8", "DuelStage9" }
do
	local plaza = Config.Plaza
	local cx, cz = plaza.Centre[1], plaza.Centre[2]
	for index, angle in plaza.Stages.Angles do
		local a = math.rad(angle)
		local name = Config.DuelStageNames[index]
		table.insert(Config.Fixtures, {
			Name = name, Path = "DuelStages." .. name, Floor = 0.5,
			X = cx + math.cos(a) * plaza.Stages.Radius, Z = cz + math.sin(a) * plaza.Stages.Radius, LookAt = { cx, cz },
		})
	end
end

-- Party stages: none of their own since 3 Dec 2026. Any duel stage can be hosted as one (HOST A
-- PARTY, Engine/PartyService), so the 4 busking spots down the street went to ServerStorage
-- (PartyStages_Retired). Put X positions back here (were -62, -30, 30, 62) to place them again.
Config.PartyStages = { X = {}, Z = 0 }
for index, x in Config.PartyStages.X do
	local name = "PartyStage" .. index
	table.insert(Config.Fixtures, {
		Name = name, Path = "PartyStages." .. name, Floor = 0,
		X = x, Z = Config.PartyStages.Z, LookAt = { x, Config.PartyStages.Z + 50 },
	})
end

-- Invisible walls round the playable area (Ground builds them)
Config.Bounds = { X0 = -206, X1 = 262, HalfDepth = 118, Height = 140 }

--| Lighting. Applied by SeoulStreet.Lighting(); copy Properties into default.project.json to keep them.

Config.Lighting = {
	Properties = {
		Ambient = "1E2036", OutdoorAmbient = "474C74",
		Brightness = 1.4, ClockTime = 22.5, ExposureCompensation = 0.15,
		EnvironmentDiffuseScale = 0.7, EnvironmentSpecularScale = 1, ShadowSoftness = 0.5,
		ColorShift_Top = "7F8FD9", ColorShift_Bottom = "402659",
	},
	Atmosphere = { Density = 0.28, Offset = 0.25, Haze = 1, Glare = 0.15, Color = "4A4A80", Decay = "23254A" },
	Bloom = { Intensity = 0.4, Size = 20, Threshold = 1.8 },
	Grade = { Brightness = 0.02, Contrast = 0.12, Saturation = 0.12, TintColor = "FFF4FA" },
}

return Config
