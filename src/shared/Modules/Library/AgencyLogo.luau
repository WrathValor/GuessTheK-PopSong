--| AgencyLogo
-- The agency's logo and each group's (design doc "Agency Mode — Simple": Logo creator; boards
-- 129e, 129f, v2 129j, 129k). A logo is one of four STYLES:
--   Badge      a Shape with an Icon on it, the Text in a banner under it (no text: no banner)
--   Wordmark   the Text alone (like most real labels), with an optional small line (SUBS) under it
--   IconWord   the Icon beside (or above, IconAt) the Text, and the small line
--   Monogram   a Shape with the Text inside it (usually the initials), in place of the icon
-- and the touches: Fill (how the shape is drawn), Backdrop (behind the shape), IconSize, the
-- text's Font, Effect and Spacing (letter spacing), and four colours from PALETTE (badge, outline,
-- icon, text). Shapes and backdrops are only drawn by Badge and Monogram.
-- Saved as one string (Agency.Logo / Agency.Group.Logo, PlayerData), indexes from 1 (Sub from 0):
--   "shape,icon,font,style,badge,outline,icon colour,text colour,sub,effect,fill,backdrop,
--    icon size,spacing,icon at|text"
-- A v1 string (the first eight numbers; its 4th was layout Banner / Initials / None) still reads:
-- Banner → Badge, Initials → Monogram, None → Badge with no text.
--   AgencyLogo.Decode(s) → Logo?          a saved string (nil when it isn't a valid one)
--   AgencyLogo.Encode(logo) → string
--   AgencyLogo.Default(name) → Logo        the logo before the player makes one
--   AgencyLogo.Random(rng, name, rank) → Logo   the RANDOM button (only icons that rank has)
--   AgencyLogo.Locked(icon, rank) → string?    the rank an icon needs (its name), when `rank`
--                                          (AgencyConstants.RANKS index) is below it
--   AgencyLogo.Initials(name) → string     "Vivid Ent." → "VE"
--   AgencyLogo.Short(name) → string        the name as logo text: its first word ("Vivid")
--   AgencyLogo.Shaped(logo) → boolean      whether its style draws the shape (Badge, Monogram)
-- Drawn by Modules/UI/LogoRenderer onto the prebuilt Logo template.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants.AgencyConstants)

local AgencyLogo = {}

export type Logo = {
	Shape: number,
	Icon: number,
	Font: number,
	Style: number,
	Badge: number,
	Outline: number,
	IconColour: number,
	TextColour: number,
	Sub: number, -- SUBS index, 0 = none
	Effect: number,
	Fill: number,
	Backdrop: number,
	IconSize: number,
	Spacing: number,
	IconAt: number,
	Text: string,
}

-- the badge behind everything (Shapes sheet 1–8, Shapes2 9–16)
AgencyLogo.SHAPES = table.freeze({
	"Circle", "Rounded", "Shield", "Star", "Heart", "Hexagon", "Diamond", "Ribbon",
	"Square", "Pill", "Octagon", "Burst", "Cloud", "Crest", "Wings", "Ring",
})

-- the icons, in the board's order. Rank = the agency rank (AgencyConstants.RANKS index) it needs
AgencyLogo.ICONS = table.freeze({
	table.freeze({ Name = "Sparkle" }),
	table.freeze({ Name = "Star" }),
	table.freeze({ Name = "Heart" }),
	table.freeze({ Name = "Crown", Rank = 5 }),
	table.freeze({ Name = "Bolt" }),
	table.freeze({ Name = "Moon" }),
	table.freeze({ Name = "Note" }),
	table.freeze({ Name = "Flower" }),
	table.freeze({ Name = "Wing", Rank = 5 }),
	table.freeze({ Name = "Flame" }),
	table.freeze({ Name = "Mic" }),
	table.freeze({ Name = "Butterfly" }),
})

-- the twelve text fonts (saved by index, so new ones go on the end; Order = their place in the
-- picker). Dela = the Dela Gothic One letters (Modules/UI/DelaText); the rest are Roblox fonts
local function font(name: string, family: string, weight: Enum.FontWeight, order: number)
	return table.freeze({ Name = name, Family = `rbxasset://fonts/families/{family}.json`, Weight = weight, Order = order })
end
AgencyLogo.FONTS = table.freeze({
	table.freeze({ Name = "Dela", Dela = true, Order = 1 }),
	font("Rounded", "FredokaOne", Enum.FontWeight.Regular, 2),
	font("Block", "Arimo", Enum.FontWeight.Bold, 3),
	font("Mono", "RobotoMono", Enum.FontWeight.Bold, 11),
	font("Serif", "Merriweather", Enum.FontWeight.Bold, 9),
	font("Script", "Kalam", Enum.FontWeight.Bold, 8),
	font("Tall", "Oswald", Enum.FontWeight.Bold, 4),
	font("Wide", "Michroma", Enum.FontWeight.Regular, 5),
	font("Comic", "Bangers", Enum.FontWeight.Regular, 6),
	font("Marker", "PermanentMarker", Enum.FontWeight.Regular, 7),
	font("Clean", "JosefinSans", Enum.FontWeight.Bold, 10),
	font("Arcade", "PressStart2P", Enum.FontWeight.Regular, 12),
})

AgencyLogo.STYLES = table.freeze({ "Badge", "Wordmark", "IconWord", "Monogram" })
AgencyLogo.STYLE_NAMES = table.freeze({ "BADGE", "WORDMARK", "ICON + WORD", "MONOGRAM" })
AgencyLogo.SUBS = table.freeze({ "ENTERTAINMENT", "ENT.", "MUSIC", "LABEL" }) -- the small line
AgencyLogo.EFFECTS = table.freeze({ "Plain", "Outline", "Shadow", "Outline + shadow", "Glow" })
AgencyLogo.FILLS = table.freeze({ "Filled", "Outline only", "Two-tone", "No shape" })
AgencyLogo.BACKDROPS = table.freeze({ "None", "Ring", "Sparkles", "Laurels", "Rays" })
AgencyLogo.ICON_SIZES = table.freeze({ 0.46, 0.54, 0.62, 0.7, 0.78 }) -- against the badge
AgencyLogo.SPACINGS = table.freeze({ "Normal", "Wide", "Wider", "Widest" })
AgencyLogo.ICON_AT = table.freeze({ "Left", "Above" })

-- the Photocard palette (board 129e's ten, then orange, blue, green and white from 129j)
AgencyLogo.PALETTE = table.freeze({
	"FFE07A", "B9A6FF", "9ED8F5", "A7E9B8", "FF9EC4", "FF5A4E", "FBF7F0", "1E1B2E", "E8C15A", "5A4A86",
	"FF8A3D", "3B82F6", "10B981", "FFFFFF",
})
local INK, CREAM = 8, 7

AgencyLogo.TEXT_MAX = 10 -- letters in the logo's text
AgencyLogo.EDIT_COST = 1000 -- budget, for every change after the first logo

local function clampIndex(v: any, n: number, low: number?): number?
	local i = tonumber(v)
	if not i or i % 1 ~= 0 or i < (low or 1) or i > n then
		return nil
	end
	return i
end

function AgencyLogo.Initials(name: string): string
	local out = ""
	for word in string.gmatch(name or "", "[%w]+") do
		out ..= string.upper(string.sub(word, 1, 1))
		if #out >= 3 then
			break
		end
	end
	return if out == "" then "?" else out
end

-- the name as the logo's text: its first word, up to TEXT_MAX letters, as written ("Vivid Ent." → "Vivid")
function AgencyLogo.Short(name: string): string
	local first = string.match(name or "", "[%w]+") or ""
	return string.sub(first, 1, AgencyLogo.TEXT_MAX)
end

-- the touches a v1 logo had (and a new one starts with)
local function touches(l: any): Logo
	l.Sub, l.Effect, l.Fill, l.Backdrop, l.IconSize, l.Spacing, l.IconAt = 0, 1, 1, 1, 3, 1, 1
	return l
end

function AgencyLogo.Default(name: string): Logo
	return touches({ Shape = 3, Icon = 1, Font = 1, Style = 1, Badge = 2, Outline = INK, IconColour = 1, TextColour = CREAM, Text = AgencyLogo.Short(name) })
end

function AgencyLogo.Shaped(l: Logo): boolean
	local style = AgencyLogo.STYLES[l.Style]
	return style == "Badge" or style == "Monogram"
end

function AgencyLogo.Locked(icon: number, rank: number): string?
	local spec = AgencyLogo.ICONS[icon]
	if spec and spec.Rank and rank < spec.Rank then
		return Constants.RANKS[spec.Rank].Name
	end
	return nil
end

function AgencyLogo.Random(rng: Random, name: string, rank: number): Logo
	local icons = {}
	for i in AgencyLogo.ICONS do
		if not AgencyLogo.Locked(i, rank) then
			table.insert(icons, i)
		end
	end
	-- (a pastel badge with the dark outline, so it reads on cream panels; icon and text a
	-- different colour from the badge)
	local pastels = { 1, 2, 3, 4, 5 }
	local badge = pastels[rng:NextInteger(1, #pastels)]
	local others = {}
	for _, c in { 1, 2, 3, 4, 5, CREAM, 9 } do
		if c ~= badge then
			table.insert(others, c)
		end
	end
	-- (mostly badges; text styles are drawn on cream, so their text takes the badge colour)
	local roll = rng:NextNumber()
	local style = if roll < 0.5 then 1 elseif roll < 0.68 then 2 elseif roll < 0.86 then 3 else 4
	local shaped = style == 1 or style == 4
	local rare = function(p: number, n: number, otherwise: number): number
		return if rng:NextNumber() < p then rng:NextInteger(1, n) else otherwise
	end
	return {
		Shape = rng:NextInteger(1, #AgencyLogo.SHAPES),
		Icon = icons[rng:NextInteger(1, #icons)],
		Font = rng:NextInteger(1, #AgencyLogo.FONTS),
		Style = style,
		Badge = badge,
		Outline = INK,
		IconColour = others[rng:NextInteger(1, #others)],
		TextColour = if shaped then (if rng:NextNumber() < 0.5 then INK else CREAM) else badge,
		Sub = if shaped then 0 else rng:NextInteger(0, #AgencyLogo.SUBS),
		Effect = if shaped then 1 else rare(0.8, #AgencyLogo.EFFECTS, 1),
		Fill = rare(0.25, #AgencyLogo.FILLS - 1, 1), -- (never "No shape" by chance)
		Backdrop = rare(0.35, #AgencyLogo.BACKDROPS, 1),
		IconSize = rng:NextInteger(2, 4),
		Spacing = if shaped then 1 else rng:NextInteger(1, #AgencyLogo.SPACINGS),
		IconAt = rng:NextInteger(1, #AgencyLogo.ICON_AT),
		Text = if style == 4 then AgencyLogo.Initials(name) else AgencyLogo.Short(name), -- (inside the shape: initials)
	}
end

function AgencyLogo.Encode(l: Logo): string
	return `{l.Shape},{l.Icon},{l.Font},{l.Style},{l.Badge},{l.Outline},{l.IconColour},{l.TextColour},{l.Sub},{l.Effect},{l.Fill},{l.Backdrop},{l.IconSize},{l.Spacing},{l.IconAt}|{l.Text}`
end

function AgencyLogo.Decode(s: any): Logo?
	if type(s) ~= "string" then
		return nil
	end
	local head, text = string.match(s, "^([%d,]+)|(.*)$")
	if not head then
		return nil
	end
	local n = {}
	for v in string.gmatch(head, "%d+") do
		table.insert(n, v)
	end
	local P = #AgencyLogo.PALETTE
	local v1 = #n == 8
	if not v1 and #n ~= 15 then
		return nil
	end
	local l: any = {
		Shape = clampIndex(n[1], #AgencyLogo.SHAPES),
		Icon = clampIndex(n[2], #AgencyLogo.ICONS),
		Font = clampIndex(n[3], #AgencyLogo.FONTS),
		Style = clampIndex(n[4], if v1 then 3 else #AgencyLogo.STYLES),
		Badge = clampIndex(n[5], P),
		Outline = clampIndex(n[6], P),
		IconColour = clampIndex(n[7], P),
		TextColour = clampIndex(n[8], P),
		Text = text,
	}
	if v1 then
		touches(l)
		-- (v1 layouts: Banner, Initials, None)
		if l.Style == 2 then
			l.Style = 4
		elseif l.Style == 3 then
			l.Style, l.Text = 1, ""
		end
	else
		l.Sub = clampIndex(n[9], #AgencyLogo.SUBS, 0)
		l.Effect = clampIndex(n[10], #AgencyLogo.EFFECTS)
		l.Fill = clampIndex(n[11], #AgencyLogo.FILLS)
		l.Backdrop = clampIndex(n[12], #AgencyLogo.BACKDROPS)
		l.IconSize = clampIndex(n[13], #AgencyLogo.ICON_SIZES)
		l.Spacing = clampIndex(n[14], #AgencyLogo.SPACINGS)
		l.IconAt = clampIndex(n[15], #AgencyLogo.ICON_AT)
	end
	for _, k in { "Shape", "Icon", "Font", "Style", "Badge", "Outline", "IconColour", "TextColour", "Sub", "Effect", "Fill", "Backdrop", "IconSize", "Spacing", "IconAt" } do
		if not l[k] then
			return nil
		end
	end
	if (utf8.len(text) or #text) > AgencyLogo.TEXT_MAX or not string.match(text, "^[%w %.!&'%-]*$") then
		return nil
	end
	return l :: Logo
end

return AgencyLogo
