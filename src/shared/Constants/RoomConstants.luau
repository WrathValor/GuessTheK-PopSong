--| RoomConstants
-- Fan rooms (design board "115 · Fan room"; Engine/RoomService, InterfaceController/
-- Controllers/RoomController). Every player in the server has a room pod (ServerStorage.RoomKit,
-- built in Studio) up in the sky off the map; the Fan Rooms door on the street takes you to
-- yours, VISIT ROOM on a profile to theirs.
--   CASES      the display cases, by their name in the kit (Room.Cases.<Key>): how many cards
--              each holds and the level it opens at (a locked one isn't shown)
--   TROPHIES   the trophy shelf, filled from the owner's player attributes (Engine/ProfileService,
--              DataService): each kind's best tier reached goes on the shelf, and its last spot
--              shows the nearest tier not reached yet ("next")

return table.freeze({
	CASES = table.freeze({
		table.freeze({ Key = "Case1", Slots = 1, Level = 1 }),
		table.freeze({ Key = "Case2", Slots = 3, Level = 1 }),
		table.freeze({ Key = "Case3", Slots = 2, Level = 1 }),
		table.freeze({ Key = "Case4", Slots = 2, Level = 15 }),
		table.freeze({ Key = "Case5", Slots = 3, Level = 30 }),
	}),
	NAME_MAX = 24, -- a case's name, in characters
	POD_ORIGIN = Vector3.new(-2000, 800, 0), -- the first pod's floor centre
	POD_SPACING = 80, -- studs between pods (side by side along X)
	SHELF_SPOTS = 6,
	-- { attribute, label (n = the tier), colour, tiers }
	TROPHIES = table.freeze({
		table.freeze({ Attribute = "AllKills", Label = "ALL-KILL ×%d", One = "ALL-KILL", Colour = "FFE07A", Tiers = { 1, 3, 10, 25 } }),
		table.freeze({ Attribute = "SetsDone", Label = "%d ALBUMS", One = "1ST ALBUM", Colour = "A7E9B8", Tiers = { 1, 5, 10, 25, 50, 100 } }),
		table.freeze({ Attribute = "Level", Label = "LEVEL %d", Colour = "9ED8F5", Tiers = { 10, 20, 30, 40, 50, 75, 100 } }),
		table.freeze({ Attribute = "BestStreak", Label = "STREAK %d", Colour = "FF9EC4", Tiers = { 5, 10, 20, 30, 50 } }),
		table.freeze({ Attribute = "Wins", Label = "%d WINS", Colour = "B9A6FF", Tiers = { 10, 50, 100, 500, 1000 } }),
		table.freeze({ Attribute = "Perfect", Label = "PERFECT ×%d", One = "PERFECT 7–0", Colour = "FF5A4E", Tiers = { 1, 10, 50 } }),
	}),
	ENTER_GAP = 2, -- seconds between Enter / Leave requests

	-- saved rooms (design board "116 · Fan room v2"): any server can build anyone's room
	ROOM_STORE = "FanRooms_v1", -- DataStore: UserId → the room's snapshot (Engine/RoomService)
	PENDING_STORE = "FanRoomsPending_v1", -- DataStore: UserId → likes + visits while they were away
	HOT_MAP = "FanRoomsHot_v1", -- MemoryStore sorted map: likes in the last HOT_TTL
	NEW_MAP = "FanRoomsNew_v1", -- MemoryStore sorted map: rooms saved lately
	ONLINE_MAP = "FanRoomsOnline_v1", -- MemoryStore sorted map: who's playing (a heartbeat)
	HOT_TTL = 24 * 3600,
	NEW_TTL = 3 * 24 * 3600,
	HEARTBEAT = 60, -- seconds: save changed rooms, say who's online
	SNAP_TTL = 60, -- seconds a read of someone's room is kept
	GUEST_GRACE = 60, -- seconds an empty guest pod (an away owner's room) stays up
	AWAY_DELAY = 14, -- seconds after joining before "while you were away" shows
	LIKED_KEEP = 50, -- rooms kept on your Liked tab
	LIST_MAX = 25, -- rows a list shows
	FRIENDS_MAX = 60, -- friends looked up for the Friends tab
	LIST_TTL = 60, -- seconds a shared list (Hot / Top / New) is kept
	LIST_GAP = 1, -- seconds between list requests
	MAX_PIECES_SENT = 120, -- a SaveLayout with more pieces than this is refused outright
})
