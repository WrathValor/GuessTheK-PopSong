--| BinderController
-- The K-POPPED! binder (Interface.Frames.Binder, built by ./Build), from design board "27 · Binder ·
-- full screen (one group a page)". Full screen over a dark backdrop:
--   Header   your totals (cards owned of every card in the game, groups, coins an hour), the
--            Binder / Songs tabs, coins, COLLECT (what the binder has earned, ticking up;
--            BinderRemote → Engine/BinderService) and close
--   Binder   the group list (search, All / Girls / Boys / Most done) and one group a page: the
--            album's header (owned of its cards, coins an hour, OPEN PACK, a tab per album), then
--            a row per member with a slot per rarity. An owned card shows its copies (×n), level,
--            stamp and serial; a missing one is "?"; the One of One slot says who owns it
--            (BinderRemote "Owners") or "Unclaimed".
--   Pins     only pinned cards earn binder coins (Inventory.Pins, Albums.PinSlots of them; design
--            boards "32 · Binder · pin 3 cards to earn", "33 · Card detail · PIN"). My pins sits
--            over the group list; pinned cards wear a yellow pin. Each album shows its one-time
--            set bonus (own every member). Under the pins, the Auto-pin switch (Settings.AutoPin,
--            the same one as in Settings: your best cards pin themselves; Engine/BinderService).
--   Detail   tap a card (design board "29 · Card detail"): your serials, copies to the next
--            level, what it earns when pinned, Sell, PIN / UNPIN (with every slot used, PIN
--            opens the swap sheet: pick a pin to swap out), and the member's other rarities to
--            flip between. Grade and Trade are shown but say "coming soon".
--   Wishlist (design board "113 · Wishlist"; Engine/WishlistService) tap a card you don't have:
--            a popover under it (the card, its odds, how many are on the Market and from what
--            price, ADD TO WISHLIST, SEE ON MARKET). A faint heart-with-a-plus in the corner marks
--            the ones you can wishlist; wishlisted cards show a heart for "?", and
--            the detail says "WANTED BY N" on a card other players want (counts only).
--   All      every card you own, best first / by group / duplicates only
--   Songs    how well you know each song (design board "46 · Binder · Songs tab"; ./Songs): the
--            same group list (each group's % mastered), one group's songs or All songs, and the
--            Music panel (lobby music) in My pins' place
-- Under the tabs, the group column's switch: By group / All cards (Binder), By group / All songs
-- (Songs). Tapping a group always opens it By group, on the tab you're on.
-- A card counts once per id: an album has members × rarities cards (AlbumConstants.RARITIES).
-- Only groups and albums with card art are shown (Albums.PullArtists / PullAlbums): the same
-- ones packs can pull, so the binder never lists a page nobody can fill.
--
-- Interface:Open("Binder", opts):
--   opts.Group = artist   the group page to show (default: your bias's group, else your fullest)
--   opts.Album = album id the album on that page
--   opts.Tab = "All"      start on All cards
--   opts.Tab = "Songs"    start on the Songs tab (opts.Group: that group's songs)
--   opts.Tab = "Achievements"  start on the Achievements tab (./Achievements, boards 105 / 105b)

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

-- A fact row's value (auto-sized, right-aligned) shrinks through a "FitValue" UIScale until it
-- clears the row's title: on phones its text draws bigger and ran over "Earns when pinned".
local function fitFactRow(row: Instance?)
	if not row then
		return
	end
	local value, title = row:FindFirstChild("Value"), row:FindFirstChild("Title")
	if not (value and title and value:IsA("GuiObject") and title:IsA("TextLabel")) then
		return
	end
	local function fit()
		local s = value:FindFirstChild("FitValue") :: UIScale?
		if not s then
			local made = Instance.new("UIScale")
			made.Name = "FitValue"
			made.Parent = value
			s = made
		end
		local rowW = (row :: GuiObject).AbsoluteSize.X
		local natural = value.AbsoluteSize.X / s.Scale
		if rowW <= 0 or natural <= 0 then
			return
		end
		local free = rowW - title.TextBounds.X - rowW * 10 / 370
		local k = math.clamp(free / natural, 0.55, 1)
		if math.abs(k - s.Scale) > 0.01 then
			s.Scale = k
		end
	end
	-- refit whenever the value or title changes size (it's filled while the panel is hidden,
	-- when auto-sizes aren't worked out yet)
	if not value:GetAttribute("FitValueHooked") then
		value:SetAttribute("FitValueHooked", true)
		value:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		title:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	end
	task.defer(fit)
end

-- Phones draw text that isn't TextScaled bigger than designed, so an auto-sized chip grows past
-- the card or row it sits in. These labels get a fixed box measured at design size instead, with
-- the text TextScaled inside: same look on PC, and on a phone the text can't outgrow the box.
-- Returns the box's design width. (`maxW` caps it; longer text then shrinks to fit.)
local function designBox(l: TextLabel, maxW: number?, font: Enum.Font?): number
	local ok, b = pcall(function()
		return TextService:GetTextSize(l.Text, l.TextSize, font or Enum.Font.BuilderSansExtraBold, Vector2.new(4000, 200))
	end)
	local pad = l:FindFirstChildOfClass("UIPadding")
	local px = if pad then pad.PaddingLeft.Offset + pad.PaddingRight.Offset else 0
	local w = math.ceil((if ok then b.X else #l.Text * l.TextSize * 0.6) + px + 2)
	if maxW then
		w = math.min(w, maxW)
	end
	l.AutomaticSize = Enum.AutomaticSize.None
	l.TextScaled = true
	l.Size = UDim2.new(0, w, l.Size.Y.Scale, l.Size.Y.Offset)
	-- TextScaled fills the box's height too, so a box taller than the text (a 44-tall button
	-- row) drew it huge and wrapped "SELL 1" onto two lines: pad the box down to the text's height
	local textH = if ok then b.Y else l.TextSize * 1.2
	local spare = l.Size.Y.Offset - textH
	if spare > 1 then
		local p = pad or Instance.new("UIPadding")
		p.PaddingTop = UDim.new(0, math.floor(spare / 2))
		p.PaddingBottom = UDim.new(0, math.ceil(spare / 2))
		p.Parent = l
	end
	return w
end

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)
local TierShine = require(ReplicatedStorage.Modules.UI.TierShine)
local VirtualGrid = require(ReplicatedStorage.Modules.UI.VirtualGrid)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local SongsTab = require(script.Songs)
local AchTab = require(script.Achievements)
local Ladders = require(ReplicatedStorage.Modules.Library.Ladders)
local LiveEvents = require(ReplicatedStorage.Constants.LiveEvents)

local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")
local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")
local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")

local fmt = ShopCatalog.Format
local C = Color3.fromHex
local player = Players.LocalPlayer

-- --------------------------------- Tables --------------------------------- --
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local GOLD = C("F2C94C")
local PINK = C("FF9EC4")
local HOLO = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C("C9D3E3")),
	ColorSequenceKeypoint.new(0.3, C("EEF3FA")),
	ColorSequenceKeypoint.new(0.5, C("9ED8F5")),
	ColorSequenceKeypoint.new(0.7, C("F6F8FC")),
	ColorSequenceKeypoint.new(1, C("AEB9CC")),
})
local GLITTER = ColorSequence.new(C("FF9EC4"), C("B9A6FF"))
local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C("FF5A4E")),
	ColorSequenceKeypoint.new(0.2, C("FFE07A")),
	ColorSequenceKeypoint.new(0.4, C("A7E9B8")),
	ColorSequenceKeypoint.new(0.6, C("9ED8F5")),
	ColorSequenceKeypoint.new(0.8, C("B9A6FF")),
	ColorSequenceKeypoint.new(1, C("FF9EC4")),
})

-- how each rarity looks (the same ladder as the packs screen, design board "5 · Rarity ladder")
local STYLE = {
	standard = { Colour = WHITE },
	selca = { Colour = C("FFD2E5") },
	store = { Colour = MINT, Stamp = "STORE" },
	luckydraw = { Colour = WHITE, Foil = HOLO, Shine = true, Stamp = "LUCKY DRAW" },
	fansign = { Colour = WHITE, Foil = GLITTER, Shine = true, Stamp = "♡ FANSIGN" },
	polaroid = { Colour = CREAM, Signature = true },
	oneofone = { Colour = WHITE, Foil = RAINBOW, Shine = true },
}

local RARITIES = AlbumConstants.RARITIES
local ALL_LIMIT = 240 -- cards on All cards (best first)
local OWNERS_RETRY = 30 -- seconds before asking for an album's One of One owners again

-- --------------------------------- Helpers -------------------------------- --
local function hex(colour: string?, fallback: string): Color3
	local ok, c = pcall(Color3.fromHex, colour or fallback)
	return if ok then c else C(fallback)
end

local function cards(): { [string]: number }
	return PlayerData.Inventory.Cards.Get() or {}
end

local function wishlist(): { [string]: number }
	local ok, v = pcall(PlayerData.Inventory.Wishlist.Get)
	return if ok and type(v) == "table" then v else {}
end

local function bias(): string
	return PlayerData.Inventory.Bias.Get() or ""
end

-- "38", "6.5"
local function rateText(n: number): string
	if n % 1 == 0 or n >= 100 then -- (a decimal only on small rates: "1,491", not "1491.2")
		return fmt(math.floor(n))
	end
	return string.format("%.1f", n)
end

local function escape(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function serialOf(cardId: string): number?
	local field = PlayerData.Inventory.Serials[cardId]
	return Albums.Serials(field and field.Get())[1]
end

-- a card's upgrades (Inventory.CardUps; CardDecor.PaintUps shows them), nil if none
local function upsOf(cardId: string): string?
	local ok, map = pcall(PlayerData.Inventory.CardUps.Get)
	local v = ok and type(map) == "table" and map[cardId] or nil
	return if type(v) == "string" and v ~= "" then v else nil
end

-- when the player first rolled a card (os.time), for the Polaroid date stamp
local function dateOf(cardId: string): number?
	local field = PlayerData.Inventory.CardDates[cardId]
	local at = field and field.Get()
	return if at and at > 0 then at else nil
end

-- (owned card ids, all card ids) of one album. (On a Photocards page that also holds gifted
-- Exclusive cards, see shownAlbums, each member reads its own album, and a gifted card counts
-- only once owned.)
local function albumCount(album, owned: { [string]: number }): (number, number)
	local have, total = 0, 0
	for _, member in album.Members do
		local a = member.FromAlbum or album.Real or album
		for _, rarity in RARITIES do
			local mine = (owned[Albums.CardId(a.Id, member.Key, rarity.Key)] or 0) > 0
			if mine then
				have += 1
			end
			if mine or not member.FromAlbum then
				total += 1
			end
		end
	end
	return have, total
end

-- a group's albums as the binder shows them: PullAlbums, but its Photocards (a Specials album:
-- Modules/Library/Albums) only once you own one of them. Exclusive cards you were given (a One
-- of One gift: Albums.Exclusives) go on the Photocards page too, under their member's bar, so
-- the tab shows for them even when the group has no pullable photocards: then the page is a
-- stand-in album (Synthetic) whose Members carry FromAlbum (their real album) and Real is the
-- group's Specials album, if any.
local function shownAlbums(artist: string, ownedArg: { [string]: number }?): { Albums.Album }
	local owned: { [string]: number } = ownedArg or cards()
	local gifted = {}
	for _, ex in Albums.Exclusives(artist) do
		for _, member in ex.Members do
			for _, rarity in RARITIES do
				if (owned[Albums.CardId(ex.Id, member.Key, rarity.Key)] or 0) > 0 then
					local copy = table.clone(member)
					copy.FromAlbum = ex
					copy.Base = member.Base or member.Key
					table.insert(gifted, copy)
					break
				end
			end
		end
	end
	local out, placed = {}, false
	local function page(specials: any?): any
		if #gifted == 0 then
			return specials
		end
		local members = {}
		for _, m in (if specials then specials.Members else {}) do
			table.insert(members, m)
		end
		for _, m in gifted do
			table.insert(members, m)
		end
		local first = gifted[1].FromAlbum
		return {
			Id = if specials then specials.Id else `photocards|{artist}`,
			Name = if specials then specials.Name else "Photocards",
			Year = if specials then specials.Year else first.Year,
			Colour = if specials then specials.Colour else first.Colour,
			Artist = artist,
			Specials = true,
			Synthetic = true,
			Real = specials,
			Members = members,
			Songs = {},
		}
	end
	for _, album in Albums.PullAlbums(artist) do
		if album.Specials then
			placed = true
			if albumCount(album, owned) == 0 and #gifted == 0 then
				continue
			end
			table.insert(out, page(album))
			continue
		end
		table.insert(out, album)
	end
	if not placed and #gifted > 0 then
		table.insert(out, page(nil))
	end
	return out
end

local function groupCount(artist: string, owned: { [string]: number }): (number, number)
	local have, total = 0, 0
	for _, album in shownAlbums(artist, owned) do
		local h, t = albumCount(album, owned)
		have += h
		total += t
	end
	return have, total
end

-- the pinned card ids, in slot order (Inventory.Pins)
local function pins(): { string }
	return Albums.Pins(PlayerData.Inventory.Pins.Get())
end

local function pinValue(): string
	return PlayerData.Inventory.Pins.Get() or ""
end

-- ×2 with the 2× Coins pass, × the Payout upgrade (Albums.Boost)
local function boost(): number
	return Albums.Boost(PlayerData.GamePasses, Upgrades.Levels(PlayerData))
end

-- the Shop's upgrade levels (Slots, Storage… Modules/Library/Upgrades)
local function lv(): Upgrades.Levels
	return Upgrades.Levels(PlayerData)
end

-- the live event whose set's pinned cards earn its currency (LiveEvents Binder), once your
-- event save is on it (EventService settles it), else nil
local function earningEvent()
	local live = LiveEvents.Current()
	if live and live.Binder and PlayerData.Events.Id.Get() == live.Id then
		return live
	end
	return nil
end

-- the event currency an hour from your pins, and what's waiting (whole), and the event
local function eventEarnings(): (number, number, any?)
	local live = earningEvent()
	if not live then
		return 0, 0, nil
	end
	local rate = Albums.EventRate(cards(), pinValue(), lv(), live)
	local waiting = Albums.EventWaiting(PlayerData.Events.BinderBank.Get() or 0, PlayerData.Rewards.BinderAt.Get() or os.time(), rate, os.time(), nil, lv())
	return rate, waiting, live
end

-- [[ Event sets ]] (Modules/Library/Albums "Event sets"): shown like a group, keyed "event:<id>"

-- the event a binder key is the set of (Constants/LiveEvents), or nil for a group
local function eventFor(artist: string?)
	local id = Albums.EventOf(artist)
	return if id then LiveEvents.Get(id) else nil
end

-- is that event on right now (Engine/EventService's "LiveEvent")?
local function eventLive(event): boolean
	return event ~= nil and ReplicatedStorage:GetAttribute("LiveEvent") == event.Id
end

-- not started yet (so it reads SOON, not ENDED)
local function eventSoon(event): boolean
	return event ~= nil and type(event.Starts) == "number" and workspace:GetServerTimeNow() < event.Starts
end

-- "9d left" / "5h left"
local function leftText(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s >= 86400 then
		return `{s // 86400}d left`
	end
	return `{math.max(1, s // 3600)}h left`
end

local MONTHS = { "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC" }
local function endDay(t: number): string
	local d = os.date("!*t", t - 1)
	return `{d.day} {MONTHS[d.month]}`
end

-- a group's photo for its icons (its PackArt), "" if none
local function groupArt(artist: string): string
	for _, album in Albums.PullAlbums(artist) do
		if album.PackArt and album.PackArt ~= "" then
			return album.PackArt
		end
	end
	return ""
end

local function groupColour(artist: string): Color3
	local albums = Albums.PullAlbums(artist)
	return hex(albums[#albums] and albums[#albums].Colour, "B9A6FF")
end

-- (with an album: that album's own Cover when it has one, else the group's art)
local function dressIcon(icon: ImageLabel, artist: string, album: Albums.Album?)
	local event = eventFor(artist)
	if event then
		icon.Image = event.Icon or event.Currency.Icon
		icon.BackgroundColor3 = WHITE
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Initial.Visible = false
		return
	end
	icon.ScaleType = Enum.ScaleType.Crop
	local art = if album and album.Cover and album.Cover ~= "" then album.Cover else groupArt(artist)
	icon.Image = art
	icon.BackgroundColor3 = groupColour(artist)
	icon.Initial.Visible = art == ""
	icon.Initial.Text = string.upper(string.sub(artist, 1, 1))
end

-- dresses a binder slot's small card (Build's slotCard)
local function fillSlot(card: Frame, cardId: string, copies: number, pinned: boolean?)
	local info = Albums.Card(cardId)
	if not info then
		card.Visible = false
		return
	end
	local style = STYLE[info.Rarity.Key] or STYLE.standard
	local face = card.Face
	face.BackgroundColor3 = style.Colour
	face.Foil.Enabled = style.Foil ~= nil
	if style.Foil then
		face.Foil.Color = style.Foil
	end
	local photo = face.Photo
	photo.BackgroundColor3 = hex(info.Album.Colour, "FFD2E5")
	photo.Art.Image = info.Member.Art or ""
	photo.Silhouette.Visible = (info.Member.Art or "") == ""
	photo.Shine.Visible = style.Shine == true
	photo.Stamp.Visible = style.Stamp ~= nil
	photo.Stamp.Text = style.Stamp or ""
	photo.Stamp.BackgroundColor3 = if info.Rarity.Key == "store" then MINT else CREAM
	local serial = Albums.SerialText(cardId, serialOf(cardId))
	photo.Serial.Visible = serial ~= nil
	photo.Serial.Text = serial or ""
	face.Member.Text = string.upper(info.Member.Name)
	local level = Albums.Level(copies) or "Normal"
	face.Level.Visible = level ~= "Normal"
	face.Level.Text = string.upper(level)
	face.Level.BackgroundColor3 = if level == "Gold" then GOLD else WHITE
	face.Level.Rainbow.Enabled = level == "Rainbow"
	card.Copies.Visible = copies > 1
	card.Copies.Text = `×{copies}`
	if card.Copies.Visible then
		designBox(card.Copies) -- (design size on phones too)
	end
	card.Pin.Visible = pinned == true
	CardDecor.Paint(card, face, cardId, copies, { Serial = serialOf(cardId), Date = dateOf(cardId), Ups = upsOf(cardId) })
	card.Visible = true
end

-- dresses a full card face (Build's cardFace) for a card id
local function fillFace(face: Instance, cardId: string, copies: number)
	local info = Albums.Card(cardId)
	if not info then
		return nil
	end
	local rarity, album, member = info.Rarity, info.Album, info.Member
	local style = STYLE[rarity.Key] or STYLE.standard
	local card = face.Card
	card.BackgroundColor3 = style.Colour
	card.Foil.Enabled = style.Foil ~= nil
	if style.Foil then
		card.Foil.Color = style.Foil
	end
	local photo = card.Photo
	photo.BackgroundColor3 = hex(album.Colour, "FFD2E5")
	photo.Art.Image = member.Art or ""
	photo.Silhouette.Visible = (member.Art or "") == ""
	photo.Shine.Visible = style.Shine == true
	photo.Stamp.Visible = style.Stamp ~= nil
	photo.Stamp.Text = style.Stamp or ""
	photo.Stamp.BackgroundColor3 = if rarity.Key == "store" then MINT else CREAM
	photo.Signature.Visible = style.Signature == true
	photo.Signature.Text = member.Person or member.Name
	local serial = Albums.SerialText(cardId, serialOf(cardId))
	photo.Serial.Visible = serial ~= nil
	photo.Serial.Text = serial or ""
	card.Member.Text = member.Name
	card.Album.Text = `{album.Artist} · {album.Name}`
	card.Rarity.Text = string.upper(rarity.Name)
	-- the rarity chip is a fixed box and the album line stops where it starts, so a long tag
	-- never covers it (both in design px, so it holds on a phone too)
	card.Album.TextSize = 10 -- the group · album line, a size under the build's 12
	card.Rarity.TextSize = 9 -- a touch smaller than the build's 10, so the album line gets more room
	local tagW = designBox(card.Rarity)
	card.Album.Size = UDim2.new(1, -(14 + 14 + 6 + tagW), 0, 22)
	local isBias = Albums.IsBias(album, member.Key, bias())
	card.Bias.Visible = isBias
	designBox(card.Bias)
	local level = Albums.Level(copies) or "Normal"
	card.Level.Visible = level ~= "Normal"
	card.Level.Text = string.upper(level)
	designBox(card.Level)
	card.Level.Position = if isBias then UDim2.new(1, -60, 1, -72) else UDim2.new(1, -14, 1, -72)
	face.Glow.Visible = level ~= "Normal"
	face.Glow.BackgroundColor3 = if level == "Gold" then GOLD else WHITE
	face.Glow.Rainbow.Enabled = level == "Rainbow"
	CardDecor.Paint(face, card, cardId, copies, { Serial = serialOf(cardId), Date = dateOf(cardId), Ups = upsOf(cardId) })
	return info
end

-- a pill / tab on or off
local function setPill(b: GuiButton, on: boolean, onColour: Color3?, onText: Color3?)
	b.BackgroundColor3 = if on then (onColour or CREAM) else CREAM
	b.BackgroundTransparency = if on then 0 else 0.9
	b.TextColor3 = if on then (onText or INK) else CREAM
	local s = b:FindFirstChildOfClass("UIStroke")
	if s then
		s.Color = if on then INK else CREAM
		s.Transparency = if on then 0 else 0.75
	end
end

-- ---------------------------------- Class --------------------------------- --
local BinderController = {}
BinderController.__index = BinderController

function BinderController.new()
	local self = setmetatable({}, BinderController)
	self.Name = "Binder"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._tab = "Binder" -- "Binder" | "Songs" | "Achievements"
	self._mode = "Group" -- the group column's switch: "Group" (one group) | "All" (All cards / All songs)
	self._songSort = "Stars" -- All songs: "Stars" | "Near" | "Name"
	self._songRows = { Group = {}, All = {} } -- pooled song rows (./Songs)
	self._songShown = {}
	self.DressIcon = dressIcon -- (for ./Songs)
	self._filter = "All" -- "All" | "Girl" | "Boy" | "Done"
	self._search = ""
	self._sort = "Best" -- All cards: "Best" | "Group" | "Dupes"
	self._group = nil -- the artist on the page
	self._album = 1 -- which of their albums
	self._eventFilter = {} -- an event set's page: the filter chips on (act album ids, Missing / Owned)
	self._shownAlbum = nil -- the album id the member rows were built for
	self._rows = {} -- member key → row (the page's member rows)
	-- built once and reused (making UI is the slow part: every new label also goes through FitText)
	self._groupRows = {} -- artist → group row
	self._rowPool = {} -- member rows, in order
	self._headPool = {} -- Photocards member bars, in order
	self._heads = {} -- member key → bar (the page's Photocards bars)
	self._openSpecial = {} -- Photocards album id → the open member's key (false: none open)
	self._tiles = {} -- All cards tiles, in order
	self._stats = nil -- artist → { owned, total }, until the cards change
	self._allDirty = true -- All cards needs refilling
	self._allSort = nil -- the sort it was last filled with
	self._allToken = 0
	self._owners = {} -- album id → { [member key] = name }
	self._asked = {} -- album id → os.clock() of the last Owners request
	self._wanted = {} -- card id → players wanting it (MarketRemote "Wanted"; 0 while asking)
	self._want = nil -- the card the Wishlist popover shows
	self._preview = nil -- the card id being previewed
	self._confirm = false -- the preview's next Sell confirms selling your bias's last copy
	self._selling = false
	self._collecting = false
	self._pinning = false -- a Pin / Unpin request is out
	self._token = 0
	return (self :: any) :: UITypes.Controller
end

function BinderController:_toast(message: string?)
	Notify.Toast(message)
end

-- [[ Header ]]

-- owned / total cards per group, cached until Inventory.Cards changes
function BinderController:_groupStats(): { [string]: { number } }
	if not self._stats then
		local owned = cards()
		local stats = {}
		for _, artist in Albums.PullArtists() do
			local have, total = groupCount(artist, owned)
			stats[artist] = { have, total }
		end
		-- (event sets too, for their rows: never in the header's totals)
		for _, id in Albums.EventSets() do
			local key = Albums.EventKey(id)
			local have, total = groupCount(key, owned)
			stats[key] = { have, total }
		end
		self._stats = stats
	end
	return self._stats
end

-- stars earned / most stars per group (the Songs tab's list), cached until Mastery changes
function BinderController:_songStats(): { [string]: { number } }
	if self._songStatsCache then
		return self._songStatsCache
	end
	local map = PlayerData.Inventory.Mastery.Get() or {}
	local out = {}
	for _, artist in SongsTab.Artists() do
		local share = SongsTab.Percent(artist, map)
		local most = #SongsTab.Of(artist) * 3
		out[artist] = { math.floor(share * most + 0.5), most }
	end
	self._songStatsCache = out
	return out
end

function BinderController:_waiting(): number
	local owned = cards()
	local rate = Albums.Rate(owned, bias(), pinValue(), boost(), lv())
	local coins = Albums.Waiting(PlayerData.Rewards.BinderBank.Get() or 0, PlayerData.Rewards.BinderAt.Get() or os.time(), rate, os.time(), nil, lv())
	return coins
end

function BinderController:_fillHeader()
	local f = self._frame
	local owned = cards()
	local have, total = 0, 0
	local artists = Albums.PullArtists()
	local stats = self:_groupStats()
	for _, artist in artists do
		have += stats[artist][1]
		total += stats[artist][2]
	end
	local rate = Albums.Rate(owned, bias(), pinValue(), boost(), lv())
	local pinned = math.min(#pins(), Albums.PinSlots(lv()))
	local flakesRate, _, live = eventEarnings()
	f.Sub.Text = `{fmt(have)} of {fmt(total)} cards · {#artists} groups · {pinned} pinned, earning {rateText(rate)} coins an hour`
		.. (if live and flakesRate > 0 then ` + {rateText(flakesRate)} {live.Currency.Plural} an hour` else "")
	self:_fillPins()
	f.Coins.Amount.Text = fmt(PlayerData.Currencies.Won.Get() or 0)
	self:_fillCollect()
	for _, name in { "Binder", "Songs", "Achievements" } do
		local b = f.Tabs:FindFirstChild(name)
		if b then
			setPill(b, self._tab == name)
			b.BackgroundTransparency = if self._tab == name then 0 else 1
		end
	end
	local mode = f.Binder.Groups.Mode
	mode.All.Text = if self._tab == "Songs" then "All songs" else "All cards"
	for _, name in { "Group", "All" } do
		local on = self._mode == name
		local b = mode[name]
		b.BackgroundTransparency = if on then 0 else 1
		b.TextColor3 = if on then INK else CREAM
		b:FindFirstChildOfClass("UIStroke").Transparency = if on then 0 else 1
	end
end

function BinderController:_fillCollect()
	local coins = self:_waiting()
	local _, flakes, live = eventEarnings()
	local b = self._frame.Collect
	b.Row.Amount.Text = fmt(coins)
	self:_fitCollect()
	b.BackgroundColor3 = if coins >= 1 or flakes >= 1 then YELLOW else C("E9E2CF")
	-- the Snowflakes your pinned event cards earned, paid with the coins
	local chip = self._frame:FindFirstChild("EventCollect")
	if chip then
		chip.Visible = live ~= nil and flakes >= 1
		if live then
			chip.Icon.Image = live.Currency.Icon
			chip.Amount.Text = `+{fmt(flakes)} {if flakes == 1 then live.Currency.Name else live.Currency.Plural}`
		end
	end
end

-- COLLECT + a big number can run wider than the button (on phones especially): shrink the
-- row (its "Fit" UIScale, scaling about its centre) until it fits with a little padding
function BinderController:_fitCollect()
	local b = self._frame.Collect
	local row = b:FindFirstChild("Row")
	local fit = row and row:FindFirstChild("Fit")
	local layout = row and row:FindFirstChildOfClass("UIListLayout")
	if not (fit and layout) then
		return
	end
	if not self._collectFitHooked then
		self._collectFitHooked = true
		self._janitor:Add(layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
			self:_fitCollect()
		end))
		self._janitor:Add(b:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			self:_fitCollect()
		end))
	end
	local room = b.AbsoluteSize.X - 20 * (b.AbsoluteSize.X / math.max(b.Size.X.Offset, 1))
	local need = layout.AbsoluteContentSize.X / math.max(fit.Scale, 0.01) -- (its unscaled width)
	fit.Scale = if need > 0 and room > 0 then math.min(1, room / need) else 1
end

function BinderController:_collect()
	if self._collecting then
		return
	end
	local _, flakes = eventEarnings()
	if self:_waiting() < 1 and flakes < 1 then
		Sounds.Play("Wrong")
		Juice.Shake(self._frame.Collect)
		self:_toast("Nothing to collect yet. Your pinned cards earn coins every minute")
		return
	end
	self._collecting = true
	Sounds.Play("Click")
	BinderRemote:Fire({ Action = "Collect" })
end

-- [[ My pins ]]

function BinderController:_fillPins()
	local panel = self._frame.Binder.Groups.Pins
	local owned = cards()
	local b = bias()
	local list = pins()
	local slots = Albums.PinSlots(lv())
	local used = 0
	for i = 1, AlbumConstants.PIN_SLOTS_MAX do
		local slot = panel.Slots:FindFirstChild("Slot" .. i)
		if not slot then
			continue
		end
		local id = list[i]
		local copies = id and owned[id] or 0
		local holder = slot.Holder
		local locked = i > slots
		if not locked and id and copies > 0 then
			used += 1
			fillSlot(holder.Card, id, copies, true)
			holder.Empty.Visible = false
			slot.Earn.Text = `+{rateText(Albums.EarnPerHour(id, copies, b, owned) * boost())}/hr`
			slot.Tap:SetAttribute("Card", id)
		else
			holder.Card.Visible = false
			holder.Empty.Visible = true
			holder.Empty.Mark.Visible = not locked
			holder.Empty.Lock.Visible = locked
			slot.Earn.Text = if locked then "Locked" else ""
			slot.Tap:SetAttribute("Card", nil)
		end
	end
	panel.Title.Text = `MY PINS · {used}/{slots}`
	-- coins an hour, and the event currency from pinned event cards beside it (LiveEvents Binder)
	local flakesRate, _, live = eventEarnings()
	local both = live ~= nil and flakesRate > 0
	local coinsRate = rateText(Albums.Rate(owned, b, pinValue(), boost(), lv()))
	panel.Rate.Amount.Text = if both then `{coinsRate}/hr` else `{coinsRate} an hour`
	for _, n in { "EventGap", "EventIcon", "EventAmount" } do
		local piece = panel.Rate:FindFirstChild(n)
		if piece then
			piece.Visible = both
		end
	end
	if both and panel.Rate:FindFirstChild("EventIcon") then
		panel.Rate.EventIcon.Image = live.Currency.Icon
		panel.Rate.EventAmount.Text = `{rateText(flakesRate)}/hr`
	end
end

-- [[ The group list ]]

function BinderController:_artists(): { string }
	local search = string.lower(self._search)
	local songsTab = self._tab == "Songs"
	local out, stats = {}, if songsTab then self:_songStats() else self:_groupStats()
	for _, artist in if songsTab then SongsTab.Artists() else Albums.PullArtists() do
		if self._filter == "Girl" or self._filter == "Boy" then
			if (if songsTab then SongsTab.GroupType(artist) else Albums.GroupType(artist)) ~= self._filter then
				continue
			end
		end
		if search ~= "" and not string.find(string.lower(artist), search, 1, true) then
			continue
		end
		table.insert(out, artist)
	end
	table.sort(out, function(a, b)
		local sa, sb = stats[a], stats[b]
		if self._filter == "Done" then
			local pa, pb = sa[1] / math.max(sa[2], 1), sb[1] / math.max(sb[2], 1)
			if pa ~= pb then
				return pa > pb
			end
		end
		if sa[1] ~= sb[1] then
			return sa[1] > sb[1]
		end
		return a:lower() < b:lower()
	end)
	return out, stats
end

function BinderController:_fillList()
	local side = self._frame.Binder.Groups
	local scroll = side.List
	for _, b in side.Filters:GetChildren() do
		if b:IsA("TextButton") then
			setPill(b, b.Name == self._filter)
		end
	end
	local artists, stats = self:_artists()
	local shown = {}
	local biasArtist = Albums.BiasParts(bias())
	for i, artist in artists do
		shown[artist] = true
		local row = self._groupRows[artist]
		if not row then
			-- first time this group is listed: make its row (kept for good)
			row = scroll.Template:Clone()
			row.Name = "Group"
			row:SetAttribute("Artist", artist)
			dressIcon(row.Button.Icon, artist)
			ButtonScale.Apply(row.Button)
			row.Button.Activated:Connect(function()
				if self:_shownGroup() ~= artist or self._mode ~= "Group" then
					Sounds.Play("Click")
					self:_pickGroup(artist)
				end
			end)
			row.Parent = scroll
			self._groupRows[artist] = row
		end
		row.LayoutOrder = i
		local on = artist == self:_shownGroup() and self._mode == "Group"
		local b = row.Button
		local albumCountN = #shownAlbums(artist)
		local label = escape(artist)
		if on and albumCountN > 1 and self._tab == "Binder" then
			label ..= ` · {albumCountN} albums`
		end
		if artist == biasArtist then
			label ..= ` <font color="#FF5A4E">♥</font>`
		end
		b.Label.Text = label
		b.Count.Text = if self._tab == "Songs"
			then `{math.floor(stats[artist][1] / math.max(stats[artist][2], 1) * 100 + 0.5)}%`
			else `{stats[artist][1]}/{stats[artist][2]}`
		b.Bar.Fill.Size = UDim2.fromScale(stats[artist][1] / math.max(stats[artist][2], 1), 1)
		row.Shadow.Visible = on
		b.BackgroundColor3 = if on then YELLOW else CREAM
		b.BackgroundTransparency = if on then 0 else 0.95
		local s = b:FindFirstChildOfClass("UIStroke")
		s.Color = if on then INK else CREAM
		s.Transparency = if on then 0 else 0.9
		s.Thickness = if on then 3 else 2
		b.Label.TextColor3 = if on then INK else CREAM
		b.Count.TextColor3 = if on then INK else CREAM
		b.Bar.BackgroundColor3 = if on then INK else CREAM
		b.Bar.BackgroundTransparency = if on then 0.85 else 0.88
		b.Bar.Fill.BackgroundColor3 = if on then INK else MINT
		row.Visible = true
	end
	-- the event sets, above the groups (Binder tab only)
	local events = 0
	local search = string.lower(self._search)
	if self._tab == "Binder" and self._filter ~= "Girl" and self._filter ~= "Boy" then
		for i, id in Albums.EventSets() do
			local key = Albums.EventKey(id)
			local event = LiveEvents.Get(id)
			local name = if event then event.Set or event.Name else id
			if search ~= "" and not string.find(string.lower(name), search, 1, true) then
				continue
			end
			events += 1
			shown[key] = true
			local row = self._groupRows[key]
			if not row then
				row = scroll.EventTemplate:Clone()
				row.Name = "Event"
				row:SetAttribute("Artist", key)
				ButtonScale.Apply(row.Button)
				row.Button.Activated:Connect(function()
					if self:_shownGroup() ~= key or self._mode ~= "Group" then
						Sounds.Play("Click")
						self:_pickGroup(key)
					end
				end)
				row.Parent = scroll
				self._groupRows[key] = row
			end
			row.LayoutOrder = -999 + i
			local b = row.Button
			if event then
				b.Icon.Image = event.Icon or event.Currency.Icon
			end
			b.Label.Text = escape(name)
			local st = stats[key] or { 0, 1 }
			b.Bar.Fill.Size = UDim2.fromScale(st[1] / math.max(st[2], 1), 1)
			local live = eventLive(event)
			b.Chip.Text = if live then "LIVE" elseif eventSoon(event) then "SOON" else "ENDED"
			b.Chip.BackgroundColor3 = if live then MINT else C("EFE7D4")
			local on = key == self:_shownGroup() and self._mode == "Group"
			b:FindFirstChildOfClass("UIStroke").Thickness = if on then 4 else 3
			row.Visible = true
		end
	end
	scroll.EventsHead.Visible = events > 0
	scroll.GroupsHead.Visible = events > 0 and #artists > 0
	for artist, row in self._groupRows do
		if not shown[artist] then
			row.Visible = false
		end
	end
	scroll.Empty.Visible = #artists == 0 and events == 0
end

function BinderController:_pickGroup(artist: string, albumId: string?)
	self._album = 1
	local albums = shownAlbums(artist)
	for i, album in albums do
		if album.Id == albumId then
			self._album = i
		end
	end
	if self._tab == "Songs" then
		self._songGroup = artist
	else
		self._group = artist
	end
	self._mode = "Group"
	self:_show()
end

-- the group shown on the tab you're on
function BinderController:_shownGroup(): string?
	return if self._tab == "Songs" then self._songGroup else self._group
end

-- the group to open on: your bias's group, else the one you have most of, else the first
function BinderController:_defaultGroup(): string?
	local biasArtist = Albums.BiasParts(bias())
	if biasArtist and #Albums.PullAlbums(biasArtist) > 0 then
		return biasArtist
	end
	local owned = cards()
	local best, bestHave = nil, -1
	for _, artist in Albums.PullArtists() do
		local have = groupCount(artist, owned)
		if have > bestHave then
			best, bestHave = artist, have
		end
	end
	return best
end

-- [[ The page ]]

function BinderController:_fillPage()
	local p = self._frame.Binder.Page
	local artist = self._group
	local owned = cards()
	local albums = artist and (if eventFor(artist) then Albums.PullAlbums(artist) else shownAlbums(artist, owned)) or {}
	local album = albums[self._album] or albums[1]
	if not album then
		return
	end
	local b = bias()

	-- the header band
	local head = p.Head
	local colour = hex(album.Colour, "FF9EC4")
	local tint = ColorSequence.new({
		ColorSequenceKeypoint.new(0, colour),
		ColorSequenceKeypoint.new(0.6, colour:Lerp(WHITE, 0.55)),
		ColorSequenceKeypoint.new(1, CREAM),
	})
	head.Tint.Color = tint
	head.Square.Tint.Color = tint
	dressIcon(head.Icon, artist, album) -- (each album page shows its own cover)
	local event = eventFor(artist)
	local live = eventLive(event)
	if event then
		-- an event set: the set's name, a tab per act, LIVE or ENDED (design boards 79e / 79f)
		head.Meta.Text = `EVENT SET · {#albums} ACT{if #albums == 1 then "" else "S"} · {if live then `ONLY IN {string.upper(event.Pack.Name)}S` elseif eventSoon(event) then "SOON" else "ENDED"}`
		head.AlbumName.Text = string.upper(event.Set or event.Name)
	else
		local bits = { string.upper(artist) }
		if album.Year then
			table.insert(bits, tostring(album.Year))
		end
		local gen = Albums.Generation(artist)
		if gen and gen ~= "" then
			table.insert(bits, `{string.upper(gen)} GEN`)
		end
		if #albums > 1 then
			table.insert(bits, `ALBUM {table.find(albums, album)} OF {#albums}`)
		end
		head.Meta.Text = table.concat(bits, " · ")
		head.AlbumName.Text = string.upper(album.Name)
	end
	local evChip = head:FindFirstChild("Event")
	if evChip then
		evChip.Visible = event ~= nil
		if event then
			evChip.Text = if live then `LIVE · {leftText(event.Ends - workspace:GetServerTimeNow())}` elseif eventSoon(event) then "SOON" else `ENDED {endDay(event.Ends)}`
			evChip.BackgroundColor3 = if live then MINT else C("EFE7D4")
		end
	end
	-- the pack button: a group's pack, the event's pack while it's on, nothing after
	head.OpenPack.Visible = event == nil or live
	head.OpenPackShadow.Visible = head.OpenPack.Visible
	-- after an event: the ribbon, and the columns + rows move down under it
	local ended = event ~= nil and not live
	local ribbon = p:FindFirstChild("Ended")
	if ribbon then
		ribbon.Visible = ended
	end
	local drop = if ended then 28 else 0
	p.Columns.Position = UDim2.fromOffset(p.Columns.Position.X.Offset, 126 + drop)
	-- (a Photocards page has no top columns: the open member's bar carries them, design "Specials C")
	p.Columns.Visible = not album.Specials
	local top = if album.Specials then 122 else 140 + drop
	p.Rows.Position = UDim2.fromOffset(0, top)
	p.Rows.Size = UDim2.fromOffset(p.Rows.Size.X.Offset, p.Size.Y.Offset - top - 4)
	-- the people on the page: a group's album's members, or (an event set) every act's people at
	-- once, narrowed by the filter chips in the tab row (self._eventFilter: act album ids, or
	-- "Missing" / "Owned"; empty = All)
	local entries = {}
	if event then
		local filter = self._eventFilter
		local any = next(filter) ~= nil
		local acts = false
		for _, a in albums do
			if filter[a.Id] then
				acts = true
			end
		end
		for _, a in albums do
			if acts and not filter[a.Id] then
				continue
			end
			for _, member in a.Members do
				local mine = 0
				for _, rarity in RARITIES do
					if (owned[Albums.CardId(a.Id, member.Key, rarity.Key)] or 0) > 0 then
						mine += 1
					end
				end
				if any and filter.Missing and mine > 0 then
					continue
				end
				if any and filter.Owned and mine == 0 then
					continue
				end
				table.insert(entries, { Album = a, Member = member })
			end
		end
	elseif album.Specials then
		-- a group's Photocards (design board "Specials C"): a folding bar per member, and the open
		-- one's cards as rows under it ("NO. 1", "NO. 2" …). One member open at a time.
		local people, byBase = {}, {}
		for _, member in album.Members do
			local base = member.Base or member.Key
			if not byBase[base] then
				byBase[base] = { Head = true, Album = album, Base = base, Name = member.Person, Cards = {} }
				table.insert(people, byBase[base])
			end
			table.insert(byBase[base].Cards, member)
		end
		local function realOf(member): any
			return member.FromAlbum or album.Real or album
		end
		local open = self._openSpecial[album.Id]
		if open == nil then
			-- (opens on your bias, else the first member you have one of)
			local _, biasKey = Albums.BiasParts(b)
			for _, person in people do
				if person.Base == biasKey then
					open = person.Base
				end
			end
			if open == nil then
				for _, person in people do
					for _, member in person.Cards do
						for _, rarity in RARITIES do
							if open == nil and (owned[Albums.CardId(realOf(member).Id, member.Key, rarity.Key)] or 0) > 0 then
								open = person.Base
							end
						end
					end
				end
			end
			self._openSpecial[album.Id] = open or false
		end
		for _, person in people do
			person.Open = person.Base == open
			table.insert(entries, person)
			if person.Open then
				for _, member in person.Cards do
					table.insert(entries, { Album = realOf(member), Member = member, Gifted = member.FromAlbum ~= nil })
				end
			end
		end
	else
		for _, member in album.Members do
			table.insert(entries, { Album = album, Member = member })
		end
	end

	-- the header's count: the album's, or the whole set's
	local have, total, complete, bonus, sets = 0, 0, true, 0, 0
	for _, a in (if event then albums else { album }) do
		local h, t = albumCount(a, owned)
		have += h
		total += t
		local set = if a.Synthetic then a.Real else a -- (gifted cards are in no set)
		if set then
			sets += 1
		end
		if set and not Albums.Complete(owned, set) then
			complete = false
			bonus += Albums.SetBonus(set)
		end
	end
	head.Progress.Count.Text = `{have} / {total} cards`
	-- the one-time set bonus (every member owned, any rarity: Engine/BinderService); an event set
	-- adds up its acts' bonuses still to earn
	head.Progress.Rate.Amount.Text = if sets == 0 then "Gifts" elseif complete then "Set complete" else `+{fmt(bonus)} set bonus`
	-- the bonus is a fixed box (≤ 118 wide) and the count gets the rest, both in design px
	local progress = head.Progress
	local amountW = designBox(progress.Rate.Amount, 118)
	progress.Count.Size = UDim2.fromOffset(math.max(60, progress.Size.X.Offset - (amountW + 18) - 6), progress.Count.Size.Y.Offset)
	head.Progress.Bar.Fill.Size = UDim2.fromScale(have / math.max(total, 1), 1)
	-- the group's cards ladder (Modules/Library/Ladders): its rung and what the next one needs
	local badge = head:FindFirstChild("Badge")
	if badge then
		badge.Visible = event == nil and Ladders.Eligible(artist) -- (no ladders without enough songs)
	end
	if badge and badge.Visible then
		local rung, nextRung = Ladders.CardsRung(owned, artist)
		local saved = (PlayerData.Inventory.Ladders.Get() or {})[Ladders.Key("Cards", artist)] or 0
		rung = math.max(rung, saved)
		badge.Rung.Text = SongsTab.RungText(rung)
		local nextName = Ladders.RUNGS[rung + 1]
		badge.Next.Visible = nextRung ~= nil and nextName ~= nil
		if nextRung and nextName then
			local unit = if rung == 0 then "" else " members"
			badge.Next.Text = `{nextRung.Text} · {nextRung.Have}/{nextRung.Need}{unit}`
			badge.Next.BackgroundColor3 = Ladders.COLOURS[nextName]
		end
	end

	-- the album tabs (an event set: the filter chips, All · Missing · Owned · each act)
	local tabs = head.Albums
	for _, child in tabs:GetChildren() do
		if child:GetAttribute("Album") then
			child:Destroy()
		end
	end
	local function makeTab(order: number, key: string, label: string, year: string?, h: number?, t: number?, on: boolean, onTap: () -> ())
		local tab = tabs.Template:Clone()
		tab.Name = "Album"
		tab:SetAttribute("Album", key)
		tab.LayoutOrder = order
		tab.BackgroundColor3 = if on then INK else CREAM
		tab.BackgroundTransparency = if on then 0 else 0.25
		tab.Label.Text = label
		tab.Label.TextColor3 = if on then CREAM else INK
		tab.Year.Text = year or ""
		tab.Year.Visible = year ~= nil
		tab.Year.TextColor3 = if on then CREAM else INK
		tab.Count.Visible = h ~= nil
		if h then
			tab.Count.Text = `{h}/{t}`
			tab.Count.BackgroundTransparency = if h > 0 then 0 else 1
			tab.Count.TextTransparency = if h > 0 then 0 else 0.4
			tab.Count.TextColor3 = if h > 0 or not on then INK else CREAM
		end
		tab.Activated:Connect(onTap)
		tab.Visible = true
		tab.Parent = tabs
	end
	if event then
		local filter = self._eventFilter
		local function toggle(key: string?)
			Sounds.Play("Click")
			if not key then
				table.clear(filter)
			elseif key == "Missing" or key == "Owned" then
				local was = filter[key]
				filter.Missing, filter.Owned = nil, nil
				filter[key] = if was then nil else true
			else
				filter[key] = if filter[key] then nil else true
			end
			self:_fillPage()
		end
		makeTab(0, "All", "ALL", nil, have, total, next(filter) == nil, function()
			toggle(nil)
		end)
		for i, a in albums do
			local h, t = albumCount(a, owned)
			makeTab(i + 2, a.Id, string.upper(a.Artist), nil, h, t, filter[a.Id] == true, function()
				toggle(a.Id)
			end)
		end
		-- (Missing and Owned straight after All, where they can be seen without scrolling the row)
		makeTab(1, "Missing", "MISSING", nil, nil, nil, filter.Missing == true, function()
			toggle("Missing")
		end)
		makeTab(2, "Owned", "OWNED", nil, nil, nil, filter.Owned == true, function()
			toggle("Owned")
		end)
	else
		for i, a in albums do
			local h, t = albumCount(a, owned)
			makeTab(i, a.Id, string.upper(a.Name), if a.Year then tostring(a.Year) else nil, h, t, a == album, function()
				if self._album ~= i then
					Sounds.Play("Click")
					self._album = i
					self:_fillPage()
				end
			end)
		end
	end

	-- the member rows: reused from a pool (a slot reads its card id from its "Card" attribute)
	local rows = p.Rows
	local shownKey = album.Id
	if album.Specials then
		shownKey = `{album.Id}|{#album.Members}|{self._openSpecial[album.Id]}`
	elseif event then
		local keys = {}
		for _, e in entries do
			table.insert(keys, e.Album.Id .. ":" .. e.Member.Key)
		end
		shownKey = "event|" .. table.concat(keys, ",")
	end
	if self._shownAlbum ~= shownKey then
		self._shownAlbum = shownKey
		self._rows = {}
		self._heads = {}
		local n, heads = 0, 0
		for i, e in entries do
			if e.Head then
				heads += 1
				local head = self._headPool[heads]
				if not head then
					head = rows.MemberHead:Clone()
					head.Name = "Head"
					head.Activated:Connect(function()
						local id, base = head:GetAttribute("Album"), head:GetAttribute("Base")
						Sounds.Play("Click")
						self._openSpecial[id] = if self._openSpecial[id] == base then false else base
						self:_fillPage()
					end)
					head.Parent = rows
					self._headPool[heads] = head
				end
				head.LayoutOrder = i * 2
				head:SetAttribute("Album", e.Album.Id)
				head:SetAttribute("Base", e.Base)
				head.Visible = true
				self._heads[e.Base] = head
				continue
			end
			n += 1
			local row = self._rowPool[n]
			if not row then
				row = rows.Template:Clone()
				row.Name = "Member"
				for k = 1, #RARITIES do
					local slot = row:FindFirstChild("Slot" .. k)
					if slot then
						ButtonScale.Apply(slot)
						-- (the "you can wishlist this" heart lights up under the mouse)
						local add = slot:FindFirstChild("Empty") and slot.Empty:FindFirstChild("Add")
						if add then
							slot.MouseEnter:Connect(function()
								add.ImageTransparency = 0
							end)
							slot.MouseLeave:Connect(function()
								add.ImageTransparency = 0.55
							end)
						end
						slot.Activated:Connect(function()
							local id = slot:GetAttribute("Card")
							if type(id) == "string" and (cards()[id] or 0) > 0 then
								Sounds.Play("Click")
								self:_showPreview(id)
							elseif type(id) == "string" and slot.Empty.Visible then
								self:_showWant(id, slot)
							end
						end)
					end
				end
				row.Parent = rows
				self._rowPool[n] = row
			end
			row.LayoutOrder = i * 2
			for k, rarity in RARITIES do
				local slot = row:FindFirstChild("Slot" .. k)
				if slot then
					slot:SetAttribute("Card", Albums.CardId(e.Album.Id, e.Member.Key, rarity.Key))
				end
			end
			row.Visible = true
			self._rows[e.Album.Id .. ":" .. e.Member.Key] = row
		end
		for i = n + 1, #self._rowPool do
			self._rowPool[i].Visible = false
		end
		for i = heads + 1, #self._headPool do
			self._headPool[i].Visible = false
		end
		-- the open member's rarity columns, just under their bar
		local cols = rows:FindFirstChild("MemberColumns")
		if cols then
			cols.Visible = false
			for i, e in entries do
				if e.Head and e.Open then
					cols.LayoutOrder = i * 2 + 1
					cols.Visible = true
				end
			end
		end
		rows.CanvasPosition = Vector2.zero
	end
	local biasArtist, biasMember = Albums.BiasParts(b)
	local pinnedSet = {}
	for _, id in pins() do
		pinnedSet[id] = true
	end
	local wl = wishlist()
	local asked = {}
	for _, e in entries do
		if e.Head then
			-- a Photocards member's bar: their cards owned of all, open or folded
			local head = self._heads[e.Base]
			local h = 0
			local t = 0
			for _, member in e.Cards do
				local a = member.FromAlbum or e.Album.Real or e.Album
				for _, rarity in RARITIES do
					local mine = (owned[Albums.CardId(a.Id, member.Key, rarity.Key)] or 0) > 0
					if mine then
						h += 1
					end
					if mine or not member.FromAlbum then
						t += 1 -- (a gifted card counts once it's yours)
					end
				end
			end
			local bar = head.Bar
			local isBias = biasArtist == artist and biasMember == e.Base
			bar.Member.Text = escape(string.upper(e.Name)) .. (if isBias then ` <font color="#FF5A4E" size="13">♥</font>` else "")
			bar.Count.Text = `{#e.Cards} photocard{if #e.Cards == 1 then "" else "s"}`
			bar.Have.Text = `{h} / {t}`
			bar.Track.Fill.Size = UDim2.fromScale(h / math.max(t, 1), 1)
			bar.BackgroundColor3 = if e.Open then YELLOW else WHITE
			bar.Chevron.Rotation = if e.Open then 90 else 0 -- (right when folded, down when open)
			head.Shadow.Visible = e.Open
			continue
		end
		local a, member = e.Album, e.Member
		local row = self._rows[a.Id .. ":" .. member.Key]
		if not row then
			continue
		end
		local owners = self._owners[a.Id]
		local isBias = biasArtist == artist and biasMember == (member.Base or member.Key)
		-- (a Photocards card is numbered under its member's bar, which carries the bias heart)
		row.Member.Text = if e.Gifted then escape(string.upper(a.Name)) elseif a.Specials then `No. {member.Version or 1}` else escape(string.upper(member.Name)) .. (if isBias then ` <font color="#FF5A4E" size="14">♥</font>` else "")
		row.Bias.Visible = isBias and not a.Specials and not e.Gifted
		row.Bias.Text = `BIAS · {AlbumConstants.BIAS_PULL_WEIGHT}× PULLS`
		local mine = 0
		for k, rarity in RARITIES do
			local slot = row:FindFirstChild("Slot" .. k)
			if not slot then
				continue
			end
			local id = Albums.CardId(a.Id, member.Key, rarity.Key)
			local copies = owned[id] or 0
			-- (a gifted card's row shows only the rarities you were given: there's nothing to find)
			slot.Visible = copies > 0 or not e.Gifted
			local unique = slot:FindFirstChild("Unique")
			if copies > 0 then
				mine += 1
				fillSlot(slot.Card, id, copies, pinnedSet[id])
				slot.Empty.Visible = false
				if unique then
					unique.Visible = false
				end
			else
				slot.Card.Visible = false
				slot.Empty.Visible = unique == nil
				-- an ended event's card nobody can get any more: locked, GONE
				local lock, gone = slot.Empty:FindFirstChild("Lock"), slot.Empty:FindFirstChild("Gone")
				local heart = slot.Empty:FindFirstChild("Heart")
				local wished = heart ~= nil and wl[id] ~= nil and not ended
				slot.Empty.Mark.Visible = not ended and not wished
				if heart then
					heart.Visible = wished
				end
				local add = slot.Empty:FindFirstChild("Add")
				if add then
					add.Visible = not wished and not ended and MarketConstants.Tradeable(id)
				end
				if lock then
					lock.Visible = ended
				end
				if gone then
					gone.Visible = ended
				end
				if unique then
					unique.Visible = true
					local name = owners and owners[member.Key]
					unique.Inner.Label.Text = if not owners then "…" elseif name then `Owned by\n<b>{escape(name)}</b>` else "Unclaimed"
				end
			end
		end
		-- (in an event set, a group's member says which act: "MIYEON & MINNIE · 1 / 7")
		local act = if event and #a.Members > 1 then `{string.upper(a.Artist)} · ` else ""
		row.Count.Text = if e.Gifted then "GIFT" elseif a.Specials then `{mine} / {#RARITIES}` else `{act}{mine} / {#RARITIES} cards`
		if not asked[a.Id] then
			asked[a.Id] = true
			self:_askOwners(a.Id)
		end
	end
	local empty = p:FindFirstChild("NoneShown")
	if empty then
		empty.Visible = #entries == 0
	end
end

function BinderController:_askOwners(albumId: string)
	local at = self._asked[albumId]
	if at and os.clock() - at < OWNERS_RETRY then
		return
	end
	self._asked[albumId] = os.clock()
	BinderRemote:Fire({ Action = "Owners", Album = albumId })
end

-- [[ All cards ]]

-- the All cards grid: a pool of tiles for the rows in view only (Modules/UI/VirtualGrid). It
-- used to make a tile for every card shown (up to ALL_LIMIT, ~185 instances each), 24 a frame,
-- which stalled the first open for ~10 frames
function BinderController:_allGrid()
	if not self._allPool then
		local grid = self._frame.All.Page.Grid
		self._allPool = VirtualGrid.new(grid, grid.Template, {
			Make = function(tile)
				tile.Activated:Connect(function()
					local id = tile:GetAttribute("Card")
					if type(id) == "string" then
						Sounds.Play("Click")
						self:_showPreview(id)
					end
				end)
			end,
			Fill = function(tile, e)
				tile:SetAttribute("Card", e.Id)
				fillFace(tile.Face, e.Id, e.Copies)
				tile.Copies.Visible = e.Copies > 1
				tile.Copies.Text = `×{e.Copies}`
				local pin = tile:FindFirstChild("Pin")
				if pin then
					pin.Visible = table.find(pins(), e.Id) ~= nil
					-- a One of One's 1/1 seal sits in that corner: the pin goes behind the card, so
					-- the seal shows over it (like My Pins)
					pin.ZIndex = if e.Info.Rarity.Key == "oneofone" then 0 else 4
				end
			end,
		})
	end
	return self._allPool
end

function BinderController:_fillAll()
	local all = self._frame.All
	local grid = all.Page.Grid
	for _, b in all.Page.Sorts:GetChildren() do
		if b:IsA("TextButton") then
			local on = b.Name == self._sort
			b.BackgroundColor3 = if on then INK else CREAM
			b.TextColor3 = if on then CREAM else INK
		end
	end
	-- nothing changed since the last fill: the grid is still right
	if not self._allDirty and self._allSort == self._sort then
		return
	end
	self._allDirty = false
	self._allSort = self._sort
	self._allToken += 1
	-- (a refill bumps _allToken: anything waiting on the old list stops)

	local owned = cards()
	local entries, total, dupes = {}, 0, 0
	for id, copies in owned do
		local info = copies > 0 and Albums.Card(id)
		if not info then
			continue
		end
		total += 1
		if copies > 1 then
			dupes += 1
		end
		if self._sort == "Dupes" and copies < 2 then
			continue
		end
		table.insert(entries, { Id = id, Copies = copies, Info = info, Rank = Albums.RarityRank(info.Rarity.Key) })
	end
	table.sort(entries, function(a, b)
		if self._sort == "Group" then
			if a.Info.Album.Artist ~= b.Info.Album.Artist then
				return a.Info.Album.Artist:lower() < b.Info.Album.Artist:lower()
			end
			if a.Info.Album.Id ~= b.Info.Album.Id then
				return a.Info.Album.Name < b.Info.Album.Name
			end
			if a.Info.Member.Name ~= b.Info.Member.Name then
				return a.Info.Member.Name < b.Info.Member.Name
			end
			return a.Rank > b.Rank
		elseif self._sort == "Dupes" and a.Copies ~= b.Copies then
			return a.Copies > b.Copies
		end
		if a.Rank ~= b.Rank then
			return a.Rank > b.Rank
		end
		if a.Copies ~= b.Copies then
			return a.Copies > b.Copies
		end
		return a.Id < b.Id
	end)
	local shown = math.min(#entries, ALL_LIMIT)
	local summary = `{fmt(total)} cards · {fmt(dupes)} with duplicates`
	if #entries > shown then
		summary ..= ` · showing the top {ALL_LIMIT}`
	end
	all.Page.Summary.Text = summary
	all.Page.Empty.Visible = shown == 0
	all.Page.Empty.Text = if total == 0 then "No cards yet. Open a pack to start your binder!" else "No duplicates right now"

	self:_allGrid():SetItems(table.move(entries, 1, shown, 1, {}))
end

-- [[ Tabs ]]

-- Binder | Songs, then the group column's By group | All switch. The group column (the
-- Binder holder's Groups) stays; the page beside it is the group's page, All cards, one
-- group's songs or All songs.
function BinderController:_showTab(tab: string, mode: string?)
	self._tab = tab
	self._mode = mode or self._mode
	self:_show()
	local f = self._frame
	if tab == "Binder" and self._mode == "All" then
		f.All.Page.Grid.CanvasPosition = Vector2.zero
	elseif tab == "Songs" and self._mode == "All" then
		f.Songs.AllSongs.List.CanvasPosition = Vector2.zero
	end
end

function BinderController:_show()
	local f = self._frame
	-- the Achievements tab has its own page and left column (./Achievements)
	local ach = self._tab == "Achievements"
	f.Binder.Visible = not ach
	if f:FindFirstChild("Achievements") then
		f.Achievements.Visible = ach
	end
	if ach then
		f.All.Visible = false
		f.Songs.Visible = false
		self:_fillHeader()
		AchTab.Fill(self)
		return
	end
	local songs, group = self._tab == "Songs", self._mode == "Group"
	f.Binder.Page.Visible = not songs and group
	f.Binder.PageShadow.Visible = not songs and group
	f.All.Visible = not songs and not group
	f.Songs.Visible = songs
	f.Songs.Group.Visible = songs and group
	f.Songs.GroupShadow.Visible = songs and group
	f.Songs.AllSongs.Visible = songs and not group
	f.Songs.AllShadow.Visible = songs and not group
	local side = f.Binder.Groups
	side.Pins.Visible, side.PinsShadow.Visible = not songs, not songs
	side.Music.Visible, side.MusicShadow.Visible = songs, songs
	self:_fillHeader()
	self:_fillList()
	if songs then
		SongsTab.FillPanel(self)
		if group then
			self._songGroup = self._songGroup or self:_defaultSongGroup()
			SongsTab.FillGroup(self, self._songGroup)
		else
			SongsTab.FillAll(self)
		end
	elseif group then
		self:_fillPage()
	else
		self:_fillAll()
	end
end

-- the Songs tab opens on: the Binder's group if it has songs, else your best-known group
function BinderController:_defaultSongGroup(): string?
	if self._group and #SongsTab.Of(self._group) > 0 then
		return self._group
	end
	local stats, best, bestHave = self:_songStats(), nil, -1
	for _, artist in SongsTab.Artists() do
		if stats[artist][1] > bestHave then
			best, bestHave = artist, stats[artist][1]
		end
	end
	return best
end

-- everything on screen, after the cards changed
function BinderController:_refresh()
	if self.State ~= "Active" and self.State ~= "Activating" then
		return
	end
	self:_show()
	if self._preview then
		self:_fillPreview()
	end
end

-- [[ Card detail ]]

local RARITY_CHIP = {
	standard = WHITE,
	selca = C("FFD2E5"),
	store = MINT,
	polaroid = CREAM,
}

function BinderController:_showPreview(cardId: string)
	self._preview = cardId
	self._confirm = false
	self._frame.Detail.Window.Panel.Swap.Visible = false
	self:_fillPreview()
	local d = self._frame.Detail
	-- on phones (canvas scaled well down) the panel is drawn a little smaller than the PC's
	-- 0.88: phones draw its text bigger, so at 0.88 it filled the screen
	local canvas = self._frame.Parent and self._frame.Parent:FindFirstChildOfClass("UIScale")
	local windowScale = d.Window:FindFirstChildOfClass("UIScale")
	if canvas and windowScale then
		windowScale.Scale = if canvas.Scale < 0.8 then 0.78 else 0.88
	end
	if not d.Visible then
		d.Visible = true
		Juice.Pop(d.Window.Panel, 0.04)
	end
end

-- [[ Wishlist ]]

-- the popover for a card you don't have (Build.Wish), under the slot (over it near the bottom)
function BinderController:_showWant(id: string, slot: GuiObject)
	local f = self._frame
	local want = f:FindFirstChild("Want")
	local info = Albums.Card(id)
	if not want or not info then
		return
	end
	Sounds.Play("Click")
	self._want = id
	local body = want.Body
	fillSlot(body.CardHolder.Card, id, 0)
	body.CardHolder.Card.Copies.Visible = false
	local rarity, album, member = info.Rarity, info.Album, info.Member
	body.Rarity.Text = string.upper(rarity.Name)
	body.Rarity.BackgroundColor3 = Color3.fromHex(MarketConstants.RARITY_COLOURS[rarity.Key] or "FFFFFF")
	body.Member.Text = string.upper(member.Name)
	body.Album.Text = `{album.Artist} · {album.Name}`
	local odds = Albums.Odds(album, bias())
	local p = odds[member.Key] and odds[member.Key][rarity.Key]
	local inPacks = table.find(Albums.PullAlbums(album.Artist), album) ~= nil
	body.Odds.Visible = p ~= nil and p > 0 and inPacks
	if body.Odds.Visible then
		body.Odds.Text = `1 in {fmt(math.max(1, math.round(1 / p)))} cards from {album.Name} packs`
	end
	local tradeable = MarketConstants.Tradeable(id)
	body.Market.Value.Count.Text = if tradeable then "checking…" else "can't be traded"
	body.Market.Value.Icon.Visible = false
	body.Market.Value.Amount.Visible = false
	body.SeeMarket.Visible, body.SeeMarketShadow.Visible = tradeable, tradeable
	self:_paintWant()
	if tradeable then
		MarketRemote:Fire({ Action = "WishInfo", Cards = { id } })
	end

	-- place it (in the binder's own px: the screen is scaled)
	local k = f.AbsoluteSize.X / math.max(f.Size.X.Offset, 1)
	if k <= 0 then
		return
	end
	local W, H = want.Size.X.Offset, want.Size.Y.Offset
	local sx = (slot.AbsolutePosition.X - f.AbsolutePosition.X) / k
	local sy = (slot.AbsolutePosition.Y - f.AbsolutePosition.Y) / k
	local sw, sh = slot.AbsoluteSize.X / k, slot.AbsoluteSize.Y / k
	local cx = sx + sw / 2
	local x = math.clamp(cx - W / 2, 12, f.Size.X.Offset - W - 18)
	local below = sy + sh + 14
	local y = if below + H + 12 <= f.Size.Y.Offset then below else sy - 14 - H
	want.Position = UDim2.fromOffset(x, y)
	want.Nub.Position = UDim2.fromOffset(math.clamp(cx - x, 24, W - 24), if y == below then 0 else H)
	if not want.Visible then
		want.Visible = true
		f.WantCatch.Visible = true
		Juice.Pop(body, 0.05)
	end
end

function BinderController:_hideWant()
	self._want = nil
	local want = self._frame and self._frame:FindFirstChild("Want")
	if want then
		want.Visible = false
		self._frame.WantCatch.Visible = false
	end
end

-- the wish button and the foot (from Inventory.Wishlist)
function BinderController:_paintWant()
	local want = self._frame:FindFirstChild("Want")
	local id = self._want
	if not want or not id then
		return
	end
	local body = want.Body
	local wl = wishlist()
	local n = 0
	for _ in wl do
		n += 1
	end
	local on = wl[id] ~= nil
	local tradeable = MarketConstants.Tradeable(id)
	body.Wish.Text = if on then "ON YOUR WISHLIST" else "ADD TO WISHLIST"
	body.Wish.BackgroundColor3 = if on then WHITE else PINK
	body.Wish.Visible, body.WishShadow.Visible = tradeable, tradeable
	body.Status.Text = if on then "On your wishlist" else "Not in your binder yet"
	body.Foot.Text = if not tradeable then "This one can only be found in packs"
		elseif on then `We'll tell you when one's listed · {n} of {MarketConstants.WISH_MAX} used`
		else `Add it and we'll tell you when one's listed · {n} of {MarketConstants.WISH_MAX} used`
end

-- the hearts on the page's empty slots and the detail's strip (the wishlist changed)
function BinderController:_paintHearts()
	local wl = wishlist()
	local function paint(holder: Instance?)
		local empty = holder and holder:FindFirstChild("Empty")
		local heart = empty and empty:FindFirstChild("Heart")
		local id = holder and holder:GetAttribute("Card")
		if not heart or type(id) ~= "string" then
			return
		end
		local lock = empty:FindFirstChild("Lock")
		local ended = lock ~= nil and lock.Visible
		heart.Visible = wl[id] ~= nil and not ended
		empty.Mark.Visible = not ended and not heart.Visible
		local add = empty:FindFirstChild("Add")
		if add then
			add.Visible = not heart.Visible and not ended and MarketConstants.Tradeable(id)
		end
	end
	for _, row in self._rows do
		for k = 1, #RARITIES do
			paint(row:FindFirstChild("Slot" .. k))
		end
	end
	for _, item in self._frame.Detail.Window.Panel.Strip.Items:GetChildren() do
		local holder = item:FindFirstChild("Holder")
		if holder then
			holder:SetAttribute("Card", item:GetAttribute("Card"))
			paint(holder)
		end
	end
end

function BinderController:_onMarket(packet)
	local m = packet.Message
	if m == "WishInfo" and self._want and type(packet.Info) == "table" then
		local e = packet.Info[self._want]
		local want = self._frame:FindFirstChild("Want")
		if e and want then
			local v = want.Body.Market.Value
			local count = e.Count or 0
			v.Count.Text = if count > 0 then `{count} listed · from` else "none listed right now"
			v.Icon.Visible = count > 0
			v.Amount.Visible = count > 0
			v.Amount.Text = fmt(e.Lowest or 0)
		end
	elseif m == "Wanted" and type(packet.Counts) == "table" then
		for id, n in packet.Counts do
			self._wanted[id] = n
		end
		if self._preview and (packet.Counts[self._preview] or 0) > 0 then
			local chip = self._frame.Detail.Window.Panel.Info.Chips:FindFirstChild("Wanted")
			if chip then
				chip.Visible = true
				chip.Text = `WANTED BY {packet.Counts[self._preview]}`
			end
		end
	end
end

function BinderController:_hidePreview()
	self._preview = nil
	self._confirm = false
	self._pinning = false
	self._frame.Detail.Window.Panel.Swap.Visible = false
	self._frame.Detail.Visible = false
	self:_earnWhy(false)
	self:_hideWant()
end

-- the card detail's earnings breakdown (Build.EarnWhy; design board "111"): the (i) by "Earns
-- when pinned" opens it under the row, tapping anywhere closes it
function BinderController:_earnWhy(open: boolean)
	local panel = self._frame.Detail.Window.Panel
	local card, catch = panel:FindFirstChild("EarnWhy"), panel:FindFirstChild("EarnCatch")
	if not card then
		return
	end
	card.Visible = open
	catch.Visible = open
	if open then
		self:_fillEarnWhy()
		Juice.Pop(card)
	end
end

-- (i) after the title's text, and the breakdown's place under the row (in the panel's own px:
-- the window is scaled)
function BinderController:_placeEarnWhy()
	local panel = self._frame.Detail.Window.Panel
	local earns = panel.Info.Earns
	local info = earns:FindFirstChild("Info")
	if not info then
		return
	end
	local k = earns.Title.AbsoluteSize.X / earns.Title.Size.X.Offset
	if k <= 0 then
		return
	end
	local x = earns.Title.TextBounds.X / k + 12
	info.Position = UDim2.fromOffset(x, 21)
	local card = panel:FindFirstChild("EarnWhy")
	if card then
		local pk = panel.AbsoluteSize.X / panel.Size.X.Offset
		local y = (earns.AbsolutePosition.Y - panel.AbsolutePosition.Y) / pk + earns.Size.Y.Offset + 8
		card.Position = UDim2.fromOffset(362, y)
		card.Nub.Position = UDim2.fromOffset(x, -9)
	end
end

function BinderController:_fillEarnWhy()
	local id = self._preview
	local card = self._frame.Detail.Window.Panel:FindFirstChild("EarnWhy")
	if not id or not card then
		return
	end
	self:_placeEarnWhy()
	local owned = cards()
	local why = Albums.EarnBreakdown(id, owned[id] or 0, bias(), owned, PlayerData.GamePasses, lv())
	if not why then
		return
	end
	local body = card.Body
	body.Base.Label.Text = why.Base.Name
	body.Base.Value.Amount.Text = rateText(why.Base.Value)
	local rows = body.Rows
	for _, r in rows:GetChildren() do
		if r:GetAttribute("Row") then
			r:Destroy()
		end
	end
	local anyOff = false
	for i, f in why.Rows do
		local r = rows.Template:Clone()
		r.Name = f.Key
		r:SetAttribute("Row", true)
		r.LayoutOrder = i
		r.Label.Text = f.Name
		r.Sub.Text = f.Sub
		r.Mult.Text = f.Mult
		r.Tick.BackgroundColor3 = if f.On then C("A7E9B8") else C("EDE6D8")
		r.Tick.Dot.Visible = f.On
		r.Mult.TextColor3 = if f.On then C("2F9E5B") else C("1E1B2E")
		for _, t in { r.Label, r.Sub, r.Mult } do
			t.TextTransparency = if f.On then 0 else 0.45
		end
		r.Tick.UIStroke.Transparency = if f.On then 0 else 0.6
		anyOff = anyOff or not f.On
		r.Visible = true
		r.Parent = rows
	end
	body.Total.Value.Amount.Text = `{rateText(why.Total)} an hour`
	body.Foot.Visible = anyOff
end

function BinderController:_fillPreview()
	local id = self._preview
	local d = self._frame.Detail
	local owned = cards()
	local copies = id and owned[id] or 0
	local info = id and Albums.Card(id)
	if not info or copies < 1 then
		self:_hidePreview()
		return
	end
	local rarity, album, member = info.Rarity, info.Album, info.Member
	local panel = d.Window.Panel
	local b = bias()
	local isBias = Albums.IsBias(album, member.Key, b)
	fillFace(panel.Face, id, copies)
	panel.Copies.Visible = copies > 1
	panel.Copies.Text = `×{copies}`

	local col = panel.Info
	local wanted = col.Chips:FindFirstChild("Wanted")
	if wanted then
		local n = self._wanted[id]
		wanted.Visible = (n or 0) > 0
		wanted.Text = `WANTED BY {n or 0}`
		if n == nil and MarketConstants.Tradeable(id) then
			self._wanted[id] = 0 -- (asked: one request a card a session, the count changes slowly)
			MarketRemote:Fire({ Action = "Wanted", Cards = { id } })
		end
	end
	col.Chips.Rarity.Text = string.upper(rarity.Name)
	col.Chips.Rarity.BackgroundColor3 = RARITY_CHIP[rarity.Key] or WHITE
	local foil = CardDecor.FOILS[rarity.Key] -- (the card's own look: Lucky Draw is gold)
	-- a One of One gets its own chip (Build.OneOfOneChip): night ink, gold letters, a spinning
	-- rainbow rim and a gold light sweeping across, like the card
	local chipOne = rarity.Key == "oneofone"
	local rarityChip = col.Chips.Rarity
	local outline = rarityChip:FindFirstChildOfClass("UIStroke")
	local rim = outline and outline:FindFirstChild("Rim")
	local shine = rarityChip:FindFirstChild("Shine")
	if chipOne then
		foil = nil
		rarityChip.BackgroundColor3 = C("1E1B2E")
		rarityChip.TextColor3 = C("FFE07A")
	else
		rarityChip.TextColor3 = INK
	end
	if outline then
		if outline:GetAttribute("BaseThickness") == nil then
			outline:SetAttribute("BaseThickness", outline.Thickness)
			outline:SetAttribute("BaseColour", outline.Color)
		end
		outline.Thickness = if chipOne then 3 else outline:GetAttribute("BaseThickness")
		outline.Color = if chipOne then Color3.new(1, 1, 1) else outline:GetAttribute("BaseColour")
	end
	if rim then
		rim.Enabled = chipOne
		if chipOne and not rim:GetAttribute("Spinning") then
			rim:SetAttribute("Spinning", true)
			TierShine.AddFx(rim, "Spin")
		end
	end
	if shine then
		shine.Visible = chipOne
		local band = shine:FindFirstChild("Band")
		if chipOne and band and not band:GetAttribute("Sweeping") then
			band:SetAttribute("Sweeping", true)
			band:SetAttribute("Every", 2.5)
			TierShine.AddFx(band, "Sweep")
		end
	end
	col.Chips.Rarity.Foil.Enabled = foil ~= nil
	if foil then
		col.Chips.Rarity.Foil.Color = foil
	end
	-- an event set's card: the event's chip next to its rarity (Build.EventBits)
	local eventChip = col.Chips:FindFirstChild("Event")
	if eventChip then
		local event = album.Event and LiveEvents.Get(album.Event)
		eventChip.Visible = event ~= nil
		if event then
			eventChip.Text = string.upper(event.Set or event.Name)
		end
	end
	local numbered = rarity.Serial == true
	col.Chips.Numbered.Visible = numbered
	col.Chips.Numbered.Text = if rarity.Key == "oneofone" then "1 OF 1" else "NUMBERED"
	col.Member.Text = escape(string.upper(member.Name)) .. (if isBias then ` <font color="#FF5A4E" size="22">♥</font>` else "")
	col.Album.Text = string.upper(`{album.Artist} · {album.Name}`) .. (if album.Year then ` · {album.Year}` else "")

	-- serials: your best number first and dark, the rest cream
	local serials = Albums.Serials(PlayerData.Inventory.Serials[id].Get())
	local pending = PlayerData.Inventory.SerialsPending[id].Get() or 0
	local value = col.Serials.Value
	for _, chip in value:GetChildren() do
		if chip:GetAttribute("Serial") then
			chip:Destroy()
		end
	end
	col.Serials.Visible = numbered
	local function addChip(order: number, label: string, best: boolean)
		local chip = value.Template:Clone()
		chip.Name = "Serial"
		chip:SetAttribute("Serial", true)
		chip.LayoutOrder = order
		chip.Text = label
		chip.BackgroundColor3 = if best then INK else CREAM
		chip.TextColor3 = if best then YELLOW else INK
		chip.Visible = true
		chip.Parent = value
	end
	if rarity.Key == "oneofone" then
		addChip(1, "1 OF 1", true)
	else
		for i, n in serials do
			if i > 5 then
				addChip(6, `+{#serials - 5}`, false)
				break
			end
			addChip(i, `#{n}`, i == 1)
		end
		if pending > 0 then
			addChip(7, if pending == 1 then "numbering…" else `{pending} numbering…`, false)
		end
	end

	-- copies and level
	local level = Albums.Level(copies) or "Normal"
	local goldAt, rainbowAt = AlbumConstants.GOLD_COPIES, AlbumConstants.RAINBOW_COPIES
	local target = if copies < goldAt then goldAt else rainbowAt
	col.Copies.Value.Amount.Text = if copies >= rainbowAt then `{copies} · max` else `{copies} of {target}`
	col.Copies.Value.Level.Text = string.upper(level)
	col.Copies.Value.Level.Visible = level ~= "Normal"
	col.Copies.Value.Level.BackgroundColor3 = if level == "Gold" then GOLD else WHITE
	col.Copies.Value.Level.Rainbow.Enabled = level == "Rainbow"
	local levels = col.Levels
	-- a One of One is the only copy there is: no copies or Gold / Rainbow levels to chase
	local unique = rarity.Key == "oneofone"
	col.Copies.Visible = not unique
	levels.Visible = not unique
	levels.Bar.Fill.Size = UDim2.fromScale(math.clamp(copies / rainbowAt, 0, 1), 1)
	levels.Gold.Text = `Gold · {goldAt}`
	levels.Rainbow.Text = if copies < rainbowAt then `Rainbow · {rainbowAt} ({rainbowAt - copies} more)` else `Rainbow · {rainbowAt}`

	-- earnings: the rarity's rate × level (× bias) × your boosts (the pin pass, Payout upgrades),
	-- the same as the pins row and the header count it
	local boosts = boost()
	local earn = Albums.EarnPerHour(id, copies, b, cards(), (lv() :: any).CardUps) * boosts
	col.Earns.Value.Amount.Text = `{rateText(earn)} an hour`
	col.Earns.Title.Text = if table.find(pins(), id) then "Earning (pinned)" else "Earns when pinned"
	-- (the (i) follows the title's text, measured once it's drawn; an open breakdown follows the card)
	task.defer(function()
		local why = d.Window.Panel:FindFirstChild("EarnWhy")
		if why and why.Visible then
			self:_fillEarnWhy()
		else
			self:_placeEarnWhy()
		end
	end)
	local why = {}
	if level ~= "Normal" then
		table.insert(why, `{level} {AlbumConstants.LEVEL_EARN[level]}`)
	end
	if isBias then
		table.insert(why, `bias {AlbumConstants.BIAS_EARN}`)
	end
	if boosts ~= 1 then
		-- (two decimals: a Payout level adds 2%, so "2.04", not a rounded "2.0")
		local text = if boosts % 1 == 0 then tostring(boosts) else (string.format("%.2f", boosts):gsub("0$", ""))
		table.insert(why, `boosts {text}`)
	end
	col.Earns.Value.Why.Visible = #why > 0 and col.Earns:FindFirstChild("Info") == nil
	col.Earns.Value.Why.Text = `({rateText(rarity.Earn)} × {table.concat(why, " × ")})`
	-- a card from the live event's set also earns its currency (LiveEvents Binder)
	local live = earningEvent()
	local card = Albums.Card(id)
	local flakes = live and card and card.Album.Event == live.Id and live.Binder[card.Rarity.Key]
	for _, n in { "EventGap", "EventIcon", "EventAmount" } do
		local piece = col.Earns.Value:FindFirstChild(n)
		if piece then
			piece.Visible = flakes ~= nil and flakes ~= false
		end
	end
	if flakes and col.Earns.Value:FindFirstChild("EventIcon") then
		col.Earns.Value.EventIcon.Image = live.Currency.Icon
		col.Earns.Value.EventAmount.Text = `{rateText(flakes)} an hour`
	end

	-- rolled: the day you first rolled it; a numbered copy asks the server for its history
	local at = PlayerData.Inventory.CardDates[id].Get() or 0
	col.Rolled.Value.Date.Text = if at > 0 then os.date("%d %b %Y", at) else "before dates were kept"
	col.Owners.Visible = numbered
	if numbered then
		col.Owners.Text = "Looking up its owners…"
		BinderRemote:Fire({ Action = "History", Card = id })
	end

	-- selling
	local price = Albums.SellPrice(id)
	local sell = col.Actions.Sell
	sell.Visible = price ~= nil
	col.Actions.SellShadow.Visible = price ~= nil
	if price then
		sell.Row.Label.Text = if self._confirm then "SURE? SELL" else "SELL 1"
		sell.Row.Amount.Text = fmt(price)
		-- fixed boxes, so the words can't outgrow the button on a phone (label · coin · amount)
		local room = sell.Size.X.Offset - 16 - (sell.Row.Icon.Size.X.Offset + 16)
		local lw = designBox(sell.Row.Label, room * 0.62, Enum.Font.GothamBlack)
		designBox(sell.Row.Amount, room - lw, Enum.Font.GothamBlack)
		sell.BackgroundColor3 = if self._confirm then C("FFD2D0") else WHITE
	end
	local sellNote
	if not price then
		local gift = info and info.Album.Exclusive
		sellNote = if gift then "A gift-only card: it can't be sold or traded." else `A {rarity.Name} can't be sold to the game. It's the only one in the game: list it on the Market instead.`
	elseif not numbered then
		sellNote = if copies > 1 then `Selling gives up 1 of your {copies} copies.` else "Selling gives up your only copy."
	elseif pending > 0 then
		sellNote = "Selling gives up a copy that's still waiting for its number first."
	elseif #serials > 1 then
		sellNote = `Selling gives up #{serials[#serials]}, your highest number. You keep #{serials[1]}.`
	elseif #serials == 1 then
		sellNote = `Selling gives up #{serials[1]}.`
	end
	if price and isBias and copies == 1 then
		sellNote = (sellNote or "") .. " It's your last copy of your bias's card."
	end
	col.SellNote.Visible = sellNote ~= nil
	col.SellNote.Text = sellNote or ""
	local pinX = if price then 260 else 102
	col.Actions.Pin.Position = UDim2.fromOffset(pinX, 26)
	col.Actions.PinShadow.Position = UDim2.fromOffset(pinX + 4, 30)
	self:_fillPinButton(id)
	for _, name in { "Serials", "Copies", "Earns", "Rolled", "Grade" } do
		fitFactRow(col:FindFirstChild(name))
	end

	-- the member's cards in this album, one per rarity
	local strip = panel.Strip
	strip.Title.Text = `{string.upper(member.Name)}'S {#RARITIES} CARDS · TAP ONE`
	local owners = self._owners[album.Id]
	for i, r in RARITIES do
		local item = strip.Items:FindFirstChild("Item" .. i)
		if not item then
			continue
		end
		local holder = item.Holder
		local cid = Albums.CardId(album.Id, member.Key, r.Key)
		local n = owned[cid] or 0
		holder.Ring.Visible = cid == id
		local unique = holder:FindFirstChild("Unique")
		if n > 0 then
			fillSlot(holder.Card, cid, n, table.find(pins(), cid) ~= nil)
			-- a smaller ×N here, tucked under the level stars instead of over them
			local copiesChip = holder.Card.Copies
			if copiesChip.Visible then
				copiesChip.TextSize = 8
				copiesChip.Size = UDim2.fromOffset(0, 14)
				copiesChip.Position = UDim2.fromOffset(-6, 12)
				designBox(copiesChip)
			end
			holder.Empty.Visible = false
			if unique then
				unique.Visible = false
			end
		else
			holder.Card.Visible = false
			holder.Empty.Visible = unique == nil
			local heart = holder.Empty:FindFirstChild("Heart")
			if heart then
				heart.Visible = wishlist()[cid] ~= nil
				holder.Empty.Mark.Visible = not heart.Visible
			end
			if unique then
				unique.Visible = true
				local name = owners and owners[member.Key]
				local label = unique.Inner.Label
				label.Text = if not owners then "…" elseif name then `Owned by\n<b>{escape(name)}</b>` else "Unclaimed"
				-- drawn TextScaled in a band two lines tall, so it can't spill past the slot on a phone
				-- (the slot's inner card is 84 tall: a 24-tall band in its middle)
				if not label.TextScaled then
					label.TextScaled = true
					local p = Instance.new("UIPadding")
					p.PaddingTop, p.PaddingBottom = UDim.new(0, 30), UDim.new(0, 30)
					p.Parent = label
				end
			end
		end
		item:SetAttribute("Card", cid)
	end
	self:_askOwners(album.Id)
end

function BinderController:_sell()
	local id = self._preview
	if not id or self._selling then
		return
	end
	self._selling = true
	Sounds.Play("Click")
	BinderRemote:Fire({ Action = "Sell", Card = id, Where = "Binder", Confirm = self._confirm or nil })
end

-- the detail's PIN button: UNPIN for a pinned card, PIN with a free slot, PIN · n/n FULL
-- (opens the swap sheet) when every unlocked slot is used
function BinderController:_fillPinButton(id: string)
	local b = self._frame.Detail.Window.Panel.Info.Actions.Pin
	local list = pins()
	local slots = Albums.PinSlots(lv())
	local used = 0
	for i, pinId in list do
		if i <= slots and (cards()[pinId] or 0) > 0 then
			used += 1
		end
	end
	if table.find(list, id) then
		b.Text = "UNPIN"
		b.BackgroundColor3 = CREAM
	elseif used < slots then
		b.Text = "PIN"
		b.BackgroundColor3 = YELLOW
	else
		b.Text = `PIN · {slots}/{slots} FULL`
		b.BackgroundColor3 = YELLOW
	end
end

function BinderController:_pinTapped()
	local id = self._preview
	if not id or self._pinning then
		return
	end
	Sounds.Play("Click")
	if table.find(pins(), id) then
		self._pinning = true
		BinderRemote:Fire({ Action = "Unpin", Card = id })
		return
	end
	local sheet = self._frame.Detail.Window.Panel.Swap
	if sheet.Visible then
		sheet.Visible = false
		return
	end
	self._pinning = true
	BinderRemote:Fire({ Action = "Pin", Card = id })
end

-- the swap sheet: your pins, each with what it earns; the weakest is marked with the gain
function BinderController:_showSwap()
	local id = self._preview
	local info = id and Albums.Card(id)
	if not info then
		return
	end
	local sheet = self._frame.Detail.Window.Panel.Swap
	local owned = cards()
	local b = bias()
	local boosts = boost() -- (the same boosted rates as the pins row)
	local mine = Albums.EarnPerHour(id, owned[id] or 1, b, owned) * boosts
	sheet.Gain.Text = `{info.Member.Name} earns +{rateText(mine)}/hr`
	local list = pins()
	local slots = Albums.PinSlots(lv())
	local weakest, weakestRate = nil, math.huge
	for i = 1, slots do
		local pinId = list[i]
		if pinId then
			local r = Albums.EarnPerHour(pinId, owned[pinId] or 0, b, owned) * boosts
			if r < weakestRate then
				weakest, weakestRate = i, r
			end
		end
	end
	for i = 1, AlbumConstants.PIN_SLOTS_MAX do
		local item = sheet.Items:FindFirstChild("Item" .. i)
		if not item then
			continue
		end
		local holder = item.Slot.Holder
		local pinId = list[i]
		local pinInfo = pinId and Albums.Card(pinId)
		if i <= slots and pinInfo then
			local copies = owned[pinId] or 0
			local r = Albums.EarnPerHour(pinId, copies, b, owned) * boosts
			fillSlot(holder.Card, pinId, math.max(copies, 1), false)
			holder.Empty.Visible = false
			item.Member.Text = string.upper(pinInfo.Member.Name)
			item.Rate.Text = `{rateText(r)}/hr`
			item.Swap.Visible = true
			local best = i == weakest and mine > r
			item.Swap.Text = if best then `Swap · +{rateText(mine - r)}` else "Swap"
			item.Swap.BackgroundColor3 = if best then YELLOW else CREAM
			item.Swap:SetAttribute("Card", pinId)
		else
			holder.Card.Visible = false
			holder.Empty.Visible = true
			holder.Empty.Mark.Visible = false
			holder.Empty.Lock.Visible = true
			item.Member.Text = "Locked"
			item.Rate.Text = ""
			item.Swap.Visible = false
		end
	end
	sheet.Visible = true
	Juice.Pop(sheet, 0.05)
end

function BinderController:_soon(what: string, gui: GuiObject?)
	Sounds.Play("Wrong")
	if gui then
		Juice.Shake(gui)
	end
	self:_toast(`{what} is coming soon`)
end

-- [[ Replies ]]

-- a numbered card's history: who rolled your best copy and who has owned it
function BinderController:_fillHistory(packet)
	local panel = self._frame.Detail.Window.Panel
	if packet.Card ~= self._preview or type(packet.Records) ~= "table" then
		return
	end
	local serial = Albums.Serials(PlayerData.Inventory.Serials[packet.Card].Get())[1]
	local record = serial and packet.Records[tostring(serial)]
	local label = panel.Info.Owners
	if type(record) ~= "table" then
		label.Text = "Rolled by you · no other owners yet"
		return
	end
	local me = Players.LocalPlayer.UserId
	local function who(o)
		return if type(o) ~= "table" then "someone" elseif o.UserId == me then "you" else tostring(o.Name or "someone")
	end
	local rolled = record.Rolled
	local text = `#{serial} rolled by {who(rolled)}`
	if type(rolled) == "table" and type(rolled.At) == "number" then
		text ..= ` on {os.date("%d %b %Y", rolled.At)}`
	end
	local owners = if type(record.Owners) == "table" then record.Owners else {}
	if #owners > 1 then
		local names = {}
		for _, o in owners do
			table.insert(names, who(o))
		end
		text ..= ` · owners: {table.concat(names, " → ")}`
	else
		text ..= " · no other owners yet"
	end
	label.Text = text
end

function BinderController:_onBinder(packet)
	if packet.Action == "Claim" then
		AchTab.OnClaim(self, packet)
		return
	end
	if packet.Action == "History" then
		self:_fillHistory(packet)
		return
	end
	if packet.Action == "Owners" then
		if type(packet.Album) == "string" and type(packet.Owners) == "table" then
			self._owners[packet.Album] = packet.Owners
			if self.State == "Active" and self._tab == "Binder" and (self._shownAlbum == packet.Album or string.find(self._shownAlbum or "", packet.Album .. ":", 1, true)) then
				self:_fillPage()
			end
			if self._preview then
				self:_fillPreview()
			end
		end
		return
	end
	if packet.Action == "Pin" or packet.Action == "Unpin" then
		self._pinning = false
		if packet.Card ~= self._preview then
			return
		end
		if packet.Full then
			self:_showSwap()
			return
		end
		if not packet.Ok then
			Sounds.Play("Wrong")
			self:_toast(packet.Text)
			return
		end
		self._frame.Detail.Window.Panel.Swap.Visible = false
		if packet.Action == "Pin" then
			Sounds.Play("Pin")
			local info = Albums.Card(packet.Card)
			local earn = Albums.EarnPerHour(packet.Card, cards()[packet.Card] or 0, bias(), cards()) * boost()
			self:_toast(`Pinned {info and info.Member.Name or "it"}: +{rateText(earn)} coins an hour`)
		else
			Sounds.Play("Unpin")
			self:_toast("Unpinned")
		end
		-- (the screen refreshes when Inventory.Pins changes)
		return
	end
	if packet.Action == "SetBonus" then
		if self.State == "Active" and type(packet.Albums) == "table" then
			local album = Albums.Get(packet.Albums[1])
			Sounds.Play("AlbumComplete")
			self:_toast(`{album and album.Name or "Album"} complete! +{fmt(packet.Coins or 0)} coins`)
		end
		return
	end
	if packet.Action == "Collect" then
		if not self._collecting then
			return
		end
		self._collecting = false
		if packet.Ok then
			Sounds.Play("Coins")
			local live = LiveEvents.Current()
			local flakes = packet.Event or 0
			local parts = {}
			if (packet.Coins or 0) > 0 then
				table.insert(parts, `+{fmt(packet.Coins)} coins`)
			end
			if flakes > 0 and live then
				table.insert(parts, `+{fmt(flakes)} {if flakes == 1 then live.Currency.Name else live.Currency.Plural}`)
			end
			local text = `{table.concat(parts, " and ")} collected`
			-- (Fan buzz upgrades on pinned cards pay XP too: CardUps.Buzz)
			if (packet.XP or 0) > 0 then
				text ..= ` · +{fmt(packet.XP)} XP from Fan buzz`
			end
			self:_toast(text)
			Juice.Pop(self._frame.Collect)
		else
			Sounds.Play("Wrong")
			self:_toast(packet.Text)
		end
		self:_fillHeader()
		return
	end
	if packet.Action == "Sell" then
		if not self._selling or packet.Card ~= self._preview then
			return
		end
		self._selling = false
		if packet.Confirm then
			-- the last copy of your bias's card: ask once more
			self._confirm = true
			self:_fillPreview()
			Juice.Shake(self._frame.Detail.Window.Panel.Info.Actions.Sell)
			self:_toast("That's your last copy of your bias's card. Tap again to sell it")
			return
		end
		if not packet.Ok then
			Sounds.Play("Wrong")
			self:_toast(packet.Text)
			return
		end
		Sounds.Play("Coins", { Volume = 0.4 })
		self:_toast(`Sold for {fmt(packet.Coins or 0)} coins`)
		self._confirm = false
		if (packet.Copies or 0) < 1 then
			self:_hidePreview()
		end
		-- (the rest refreshes when Inventory.Cards changes)
	end
end

-- [[ Lifecycle ]]

function BinderController:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Binder")
	self._frame.Visible = false
	local f = self._frame
	local j = self._janitor

	-- every built button but the templates (their clones are hooked as they're made)
	for _, b in f:GetDescendants() do
		if b:IsA("GuiButton") and not b:FindFirstAncestor("Template") and b.Name ~= "Template" and b.Name ~= "Scrim" and b.Name ~= "MemberHead" then
			ButtonScale.Apply(b)
		end
	end

	j:Add(f.Close.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	j:Add(f.Collect.Activated:Connect(function()
		self:_collect()
	end))
	-- Bias: the Bias page in Packs; it sits 12 px left of the coins, which grow with the amount
	local biasButton = f:FindFirstChild("Bias")
	if biasButton then
		-- and when a big balance (or phone text, which renders wider) would push it onto the
		-- Binder · Songs tabs, the tabs slide left to keep 12 px between them
		local tabsHome = f.Tabs.Position
		local function place()
			local scale = f.AbsoluteSize.X / 1280
			if scale <= 0 then
				return
			end
			-- (from positions + sizes in design px: AbsolutePosition lags a frame behind)
			local coinsW = f.Coins.AbsoluteSize.X / scale
			local coinsLeft = f.Coins.Position.X.Offset - f.Coins.AnchorPoint.X * coinsW
			local biasW = biasButton.AbsoluteSize.X / scale
			-- its right edge 12 px left of the coins, whatever its AnchorPoint (ButtonScale
			-- re-centres it: placed as if right-anchored, it sat half its width on the coins)
			local x = coinsLeft - 12 - (1 - biasButton.AnchorPoint.X) * biasW
			biasButton.Position = UDim2.fromOffset(x, f.Coins.Position.Y.Offset)
			local biasLeft = x - biasButton.AnchorPoint.X * biasW
			local tabsW = f.Tabs.AbsoluteSize.X / scale
			local tabsRight = tabsHome.X.Offset + (1 - f.Tabs.AnchorPoint.X) * tabsW
			local over = tabsRight - (biasLeft - 12)
			f.Tabs.Position = tabsHome - UDim2.fromOffset(math.max(0, over), 0)
		end
		place()
		j:Add(f.Coins:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
		j:Add(f.Tabs:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
		j:Add(biasButton:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
		j:Add(biasButton.Activated:Connect(function()
			self._interface:Open("Albums", { Page = "Bias" })
		end))
	end
	for _, name in { "Binder", "Songs", "Achievements" } do
		if not f.Tabs:FindFirstChild(name) then
			continue
		end
		j:Add(f.Tabs[name].Activated:Connect(function()
			if self._tab ~= name then
				Sounds.Play("Click")
				self:_hidePreview()
				self:_showTab(name)
			end
		end))
	end
	for _, name in { "Group", "All" } do
		j:Add(f.Binder.Groups.Mode[name].Activated:Connect(function()
			if self._mode ~= name then
				Sounds.Play("Click")
				self:_hidePreview()
				self:_showTab(self._tab, name)
			end
		end))
	end

	-- the group list
	local side = f.Binder.Groups
	for _, b in side.Filters:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				Sounds.Play("Click")
				self._filter = b.Name
				self:_fillList()
				side.List.CanvasPosition = Vector2.zero
			end))
		end
	end
	j:Add(side.Search.Box:GetPropertyChangedSignal("Text"):Connect(function()
		self._search = side.Search.Box.Text
		if self.State == "Active" then
			self:_fillList()
		end
	end))
	j:Add(f.Binder.Page.Head.OpenPack.Activated:Connect(function()
		Sounds.Play("Click")
		if eventFor(self._group) then
			self._interface:Open("Events", "Shop") -- (an event set: its pack is in the event's shop)
		else
			self._interface:Open("Albums", { Group = self._group })
		end
	end))

	-- All cards
	for _, b in f.All.Page.Sorts:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				if self._sort ~= b.Name then
					Sounds.Play("Click")
					self._sort = b.Name
					self:_fillAll()
					f.All.Page.Grid.CanvasPosition = Vector2.zero
				end
			end))
		end
	end

	-- the Songs tab
	for _, b in f.Songs.AllSongs.Sorts:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				if self._songSort ~= b.Name then
					Sounds.Play("Click")
					self._songSort = b.Name
					SongsTab.FillAll(self)
					f.Songs.AllSongs.List.CanvasPosition = Vector2.zero
				end
			end))
		end
	end
	j:Add(f.Songs.Group.Head.Practise.Activated:Connect(function()
		if self._songGroup then
			SongsTab.Practise(self, self._songGroup)
		end
	end))
	j:Add(f.Binder.Groups.Music.Lobby.Stop.Activated:Connect(function()
		Sounds.Play("Click")
		SongsTab.StopMusic()
	end))
	j:Add(player:GetAttributeChangedSignal("BgMusic"):Connect(function()
		if self.State == "Active" and self._tab == "Songs" then
			SongsTab.RefreshMusic(self)
		end
	end))
	for _, field in { PlayerData.Inventory.Mastery, PlayerData.Inventory.Ladders } do
		j:Add(field.Observe(function()
			self._songStatsCache = nil
			if self._tab == "Songs" then
				self:_refresh()
			end
		end))
	end

	-- the card detail
	local d = f.Detail
	local info = d.Window.Panel.Info
	j:Add(info.Actions.Sell.Activated:Connect(function()
		self:_sell()
	end))
	j:Add(info.Actions.Pin.Activated:Connect(function()
		self:_pinTapped()
	end))
	for _, item in d.Window.Panel.Swap.Items:GetChildren() do
		if item:IsA("Frame") then
			j:Add(item.Swap.Activated:Connect(function()
				local replace = item.Swap:GetAttribute("Card")
				if type(replace) == "string" and self._preview and not self._pinning then
					Sounds.Play("Click")
					self._pinning = true
					BinderRemote:Fire({ Action = "Pin", Card = self._preview, Replace = replace })
				end
			end))
		end
	end
	-- My pins: the Auto-pin switch (Settings.AutoPin, on by default)
	local autoPin = f.Binder.Groups.Pins:FindFirstChild("AutoPin")
	if autoPin then
		local function on(): boolean
			local ok, v = pcall(PlayerData.Settings.AutoPin.Get)
			return not ok or v ~= false
		end
		local function paint(value: boolean)
			autoPin.BackgroundColor3 = if value then Color3.fromHex("A7E9B8") else Color3.fromHex("EDE4D4")
			autoPin.Knob.Position = if value then UDim2.new(1, -11, 0.5, 0) else UDim2.new(0, 11, 0.5, 0)
		end
		ButtonScale.Apply(autoPin)
		j:Add(autoPin.Activated:Connect(function()
			local value = not on()
			paint(value) -- the server confirms through PlayerData
			SettingsRemote:Fire({ Action = "SetAutoPin", Value = value })
			Sounds.Play("Click")
			self:_toast(if value then "Auto-pin on: your best cards pin themselves" else "Auto-pin off: pin cards yourself")
		end))
		j:Add(PlayerData.Settings.AutoPin.Observe(function()
			paint(on())
		end))
		paint(on())
	end
	-- My pins: tap a pinned card to see it
	for _, slot in f.Binder.Groups.Pins.Slots:GetChildren() do
		if slot:IsA("Frame") then
			ButtonScale.Apply(slot.Tap)
			j:Add(slot.Tap.Activated:Connect(function()
				local id = slot.Tap:GetAttribute("Card")
				if type(id) == "string" and (cards()[id] or 0) > 0 then
					Sounds.Play("Click")
					self:_showPreview(id)
				end
			end))
		end
	end
	j:Add(info.Grade.Value.ButtonWrap.Button.Activated:Connect(function()
		self:_soon("Grading", info.Grade.Value.ButtonWrap.Button)
	end))
	for _, b in { d.Window.Panel.Close, d.Scrim } do
		j:Add(b.Activated:Connect(function()
			Sounds.Play("Click")
			self:_hidePreview()
		end))
	end
	-- the earnings breakdown (Build.EarnWhy)
	local earnInfo = info.Earns:FindFirstChild("Info")
	if earnInfo then
		ButtonScale.Apply(earnInfo)
		j:Add(earnInfo.Activated:Connect(function()
			Sounds.Play("Click")
			self:_earnWhy(not d.Window.Panel.EarnWhy.Visible)
		end))
		j:Add(d.Window.Panel.EarnCatch.Activated:Connect(function()
			self:_earnWhy(false)
		end))
	end
	for _, item in d.Window.Panel.Strip.Items:GetChildren() do
		if item:IsA("GuiButton") then
			j:Add(item.Activated:Connect(function()
				local cid = item:GetAttribute("Card")
				if type(cid) ~= "string" or cid == self._preview then
					return
				end
				if (cards()[cid] or 0) > 0 then
					Sounds.Play("Click")
					self:_showPreview(cid)
				else
					Sounds.Play("Wrong")
					Juice.Shake(item)
					self:_toast("You don't have this one yet")
				end
			end))
		end
	end

	-- the Wishlist popover (Build.Wish)
	local want = f:FindFirstChild("Want")
	if want then
		j:Add(f.WantCatch.Activated:Connect(function()
			self:_hideWant()
		end))
		j:Add(want.Body.Wish.Activated:Connect(function()
			local id = self._want
			if id then
				Sounds.Play("Click")
				MarketRemote:Fire({ Action = "Wish", Card = id, On = wishlist()[id] == nil })
			end
		end))
		j:Add(want.Body.SeeMarket.Activated:Connect(function()
			local id = self._want
			if id then
				Sounds.Play("Click")
				self:_hideWant()
				self._interface:Open("Market", { Card = id })
			end
		end))
		j:Add(MarketRemote:Connect(function(packet)
			if type(packet) == "table" then
				self:_onMarket(packet)
			end
		end), "Disconnect")
		j:Add(PlayerData.Inventory.Wishlist.Observe(function()
			if self.State == "Active" then
				self:_paintWant()
				self:_paintHearts()
			end
		end))
	end

	-- live data
	j:Add(BinderRemote:Connect(function(packet)
		if type(packet) == "table" and packet.Message == "Binder" then
			self:_onBinder(packet)
		end
	end), "Disconnect")
	for _, field in { PlayerData.Inventory.Cards, PlayerData.Inventory.Bias, PlayerData.Inventory.Pins, PlayerData.Inventory.CardUps } do
		j:Add(field.Observe(function()
			self._stats = nil
			self._allDirty = true
			self._cleanKey = nil -- (the next open repaints)
			self:_refresh()
		end))
	end
	-- achievements: the tab's red dot, and the tab itself when it's open (a burst of changes,
	-- a 10-pack or a claim, repaints once)
	if f:FindFirstChild("Achievements") then
		AchTab.Connect(self)
		local queued = false
		local function achChanged()
			if queued then
				return
			end
			queued = true
			task.delay(0.3, function()
				queued = false
				if self.State == "Active" and self._tab == "Achievements" then
					AchTab.Fill(self)
				else
					AchTab.Dot(self)
				end
			end)
		end
		for _, field in { PlayerData.Inventory.Cards, PlayerData.Inventory.Mastery, PlayerData.Inventory.AchieveTiers, PlayerData.Inventory.Achieved, PlayerData.Statistics.AchievePoints, PlayerData.Statistics.Wins, PlayerData.Statistics.PacksOpened, PlayerData.Player.XP } do
			j:Add(field.Observe(achChanged))
		end
	end
	j:Add(PlayerData.Currencies.Won.Observe(function()
		if self.State == "Active" then
			f.Coins.Amount.Text = fmt(PlayerData.Currencies.Won.Get() or 0)
		end
	end))

	-- Studio only: the LocalPlayer's "BinderTest" attribute (any text opens it; "All" opens All cards)
	if RunService:IsStudio() then
		j:Add(player:GetAttributeChangedSignal("BinderTest"):Connect(function()
			local v = player:GetAttribute("BinderTest")
			if type(v) == "string" and v ~= "" then
				self._interface:Open(self.Name, { Tab = if v == "All" or v == "Songs" or v == "Achievements" then v else nil })
			end
		end))
	end
end

function BinderController:Activate(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	self:_hidePreview()
	self._selling, self._collecting = false, false
	if opts.Tab == "Songs" and type(opts.Group) == "string" and #SongsTab.Of(opts.Group) > 0 then
		self._songGroup = opts.Group
	end
	local group = if type(opts.Group) == "string" and #Albums.PullAlbums(opts.Group) > 0 then opts.Group else (self._group or self:_defaultGroup())
	if group then
		self._group = group
		self._album = 1
		for i, album in shownAlbums(group) do
			if album.Id == opts.Album then
				self._album = i
			end
		end
	end
	-- reopening on the same page with nothing changed since it closed: keep what's painted
	-- (a full repaint is a whole page of cards + every group row, a hitch on open)
	local wantTab = if opts.Tab == "Songs" then "Songs" elseif opts.Tab == "Achievements" then "Achievements" else "Binder"
	local wantMode = if opts.Tab == "All" then "All" else "Group"
	local same = self._cleanKey ~= nil and self._cleanKey == self:_pageKey(wantTab, wantMode)
	if not same then
		self._shownAlbum = nil -- rebuild the rows (cards may have changed while closed)
	end
	self._frame.Visible = true
	self.State = if self.State == "Active" then "Active" else "Activating"
	if same then
		if wantTab == "Achievements" then
			self:_show() -- (progress may have moved while it was closed)
		else
			self:_fillHeader()
		end
	elseif opts.Tab == "Songs" then
		self:_showTab("Songs", "Group")
	elseif opts.Tab == "Achievements" then
		self:_showTab("Achievements", self._mode)
	elseif opts.Tab == "All" then
		self:_showTab("Binder", "All")
	else
		self:_showTab("Binder", "Group")
	end
	self._frame.Binder.Groups.List.CanvasPosition = Vector2.zero

	-- the COLLECT amount ticks up while it's open
	self._token += 1
	local token = self._token
	task.spawn(function()
		while self._token == token do
			task.wait(1)
			if self._token == token and (self.State == "Active" or self.State == "Activating") then
				self:_fillCollect()
			end
		end
	end)

	if self.State == "Active" then
		return Promise.resolve()
	end
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

-- Behind the loading screen (Interface.Start): build and lay out the default page once,
-- off-screen, so the first real open is instant. Leaves the screen closed.
function BinderController:Prewarm()
	local f = self._frame
	if f.Visible or self.State ~= "Inactive" then
		return
	end
	local home = f.Position
	f.Position = home + UDim2.fromOffset(20000, 0)
	f.Visible = true
	self._group = self._group or self:_defaultGroup()
	self._album = 1
	self:_showTab("Binder", "Group")
	self:_allGrid():Warm() -- (All cards' tiles made now: its first open only fills them)
	for _ = 1, 2 do
		RunService.RenderStepped:Wait()
	end
	if self.State == "Inactive" then
		f.Visible = false
	end
	f.Position = home
	self._cleanKey = self:_pageKey(self._tab, self._mode) -- (the first open keeps this page)
end

-- what's on screen (the tab, mode, group, album), to tell whether a reopen can skip the repaint
function BinderController:_pageKey(tab: string?, mode: string?): string
	return `{tab}|{mode}|{self._group}|{self._album}|{self._songGroup}|{self._filter}`
end

-- controller B: the preview first
function BinderController:PadBack(): boolean
	if self._preview then
		self:_hidePreview()
		return true
	end
	return false
end

function BinderController:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	self._token += 1
	self:_hidePreview()
	self._cleanKey = self:_pageKey(self._tab, self._mode)
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function BinderController:Destroy()
	self._token += 1
	self._janitor:Destroy()
end

return BinderController
