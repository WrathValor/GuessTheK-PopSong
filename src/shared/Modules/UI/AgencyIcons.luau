--| AgencyIcons
-- The Agency screens' drawn icons (thick ink outlines, pastel fills), in place of emojis. They all
-- sit on one image (ATLAS, 8 across, 128px cells); an icon is an ImageLabel showing one cell.
--   AgencyIcons.Set(image, "lock")      points an ImageLabel at that icon (Build and controllers)
--   AgencyIcons.NAMES                   every icon, in sheet order
-- The sheet's rows: lock warn sad crown ghost snow star bandage / chart pin dumbbell moon megaphone
-- radio heart mic / tv shoe notes bed camera medkit news stage / door pen target group book money dice coin

local AgencyIcons = {}

local ATLAS = "rbxassetid://96608567256040"
local CELL = 128
local COLS = 8

AgencyIcons.NAMES = {
	"lock", "warn", "sad", "crown", "ghost", "snow", "star", "bandage",
	"chart", "pin", "dumbbell", "moon", "megaphone", "radio", "heart", "mic",
	"tv", "shoe", "notes", "bed", "camera", "medkit", "news", "stage",
	"door", "pen", "target", "group", "book", "money", "dice", "coin",
}

local INDEX: { [string]: number } = {}
for i, n in AgencyIcons.NAMES do
	INDEX[n] = i - 1
end

function AgencyIcons.Set(image: ImageLabel | ImageButton, name: string)
	local i = INDEX[name] or INDEX.star
	image.Image = ATLAS
	image.ImageRectOffset = Vector2.new((i % COLS) * CELL, (i // COLS) * CELL)
	image.ImageRectSize = Vector2.new(CELL, CELL)
	image.ScaleType = Enum.ScaleType.Fit
end

return AgencyIcons
