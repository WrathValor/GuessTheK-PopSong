--| StreetScreens
-- Draws the screens around the street from the server's feed (Engine/StreetScreens publishes
-- it as JSON on Map.Landmarks.BigScreen's "Feed" attribute).
--   • Jumbotron (Map.Landmarks.BigScreen.SurfaceGui.Jumbotron): one white panel in the frames'
--     style (ink title tag, heading, subtitle) on a neon gradient that changes with the slide
--     (design board "102b"), a ticker of highlights along its foot; its content takes turns every
--     SLIDE_SECONDS: LIVE NOW · IN THE SHOP NOW · SERVER HIGHLIGHTS · TOP ON THIS SERVER ·
--     DAILY SONG · SHOWCASE · TOP PULLS THIS HOUR (design board "112": the hour's best Fansigns
--     and up from every server, ReplicatedStorage "TopPulls" from Engine/TopPulls).
--     IN THE SHOP NOW flips through the shop's 6-hour rotation a page at a time
--     (SHOP_PAGE_SECONDS each): stage sets → photocards → mics → stages, each card showing the
--     real thing (CosmeticView 3D models, the photocard skin with your avatar). DAILY SONG
--     shows today's chart and doubles as the reminder: its subtitle is yours (not played /
--     solved in n / missed), and it jumps to the front once if you haven't played today.
--     Slides with nothing to show are skipped. SHOWCASE (design board "69b") shows the best
--     flex cards of the players here (each player's rarest pinned card). A Signed Polaroid or
--     One of One pulled here takes the screen over for TAKEOVER_SECONDS (design board "69c":
--     the Takeover frame, a cheer from the screen); built by ./StreetScreensBuild.
--   • Walk-up machines scattered round the map (Blender models), each with a screen and a
--     prompt that opens its frame:
--       Fan Club   (Street.StreetProps, the red + blue vending machines under the FAN CLUB
--                  sign) red: join the group → claim its 3 rewards (same flow as the Join the
--                  Group board); blue: Roblox's favourite prompt (no reward: Roblox doesn't
--                  allow rewarding favourites). Each player sees their own state.
--       SongRoll   (Map.StreetMachines.SongRoll, by the PC Room: the gacha machine) recent
--                  Lucky Draw-and-up photocard pulls on the lower screen's ticker; the window
--                  is a Display SurfaceGui                                    → Packs (Albums)
--       PhotoBooth (Map.StreetMachines.PhotoBooth) YOUR card: photo, title, level, stats
--                  (each player sees their own)                                → Profile
--       NPCs       (Map.StreetMachines.<key>, Constants/NpcConstants: Duncan outside the
--                  record store is the only way to the trade-in counter)      → Dialogue
--       Daily Song (Map.DailySongBooth, the listening booth on the south paving by the spawn)
--                  the jukebox Screen: today's number, % solved and YOUR squares
--                  (from DailySongRemote's State)                              → DailySong
-- The NPCs' name signs (their "Tag" BillboardGui, DialogueController/Build.NpcTag) are drawn in
-- screen pixels, so a short screen (a phone) shrinks them with the screen height like the
-- player name tags (Client/NameTags: SIZE_BASE, never under SIZE_MIN; TOUCH_SCALE at most).
-- All the UI is built in Studio; this only fills it in, switches slides and adds the prompts.

local Players = game:GetService("Players")
local C = Color3.fromHex
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local GroupService = game:GetService("GroupService")
local AvatarEditorService = game:GetService("AvatarEditorService")
local TweenService = game:GetService("TweenService")

local Constants = require(ReplicatedStorage.Constants.StreetScreens)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local NpcConstants = require(ReplicatedStorage.Constants.NpcConstants)
local HUDConstants = require(ReplicatedStorage.Constants.HUDConstants)
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local AnalyticsClient = require(ReplicatedStorage.Modules.AnalyticsClient)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local CosmeticView = require(ReplicatedStorage.Modules.UI.CosmeticView)
local SeasonArt = require(ReplicatedStorage.Modules.UI.SeasonArt)
local Levels = require(ReplicatedStorage.Modules.Levels)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local InterfaceController = require(script.Parent.InterfaceController)

local LOCAL_PLAYER = Players.LocalPlayer
local PROMPT_DISTANCE = 9
local RARITY = { Common = C("FFFFFF"), Uncommon = C("A7E9B8"), Rare = C("9ED8F5"), Epic = C("B9A6FF"), Legendary = C("FFE07A") }

-- each slide: its title tag, heading and subtitle, and the panel's gradient behind it
-- (design board "102b · Big screen v3": a full-bleed neon gradient per slide)
local function sheen(a: string, b: string, c: string): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, C(a)), ColorSequenceKeypoint.new(0.5, C(b)), ColorSequenceKeypoint.new(1, C(c)) })
end
local SLIDES = {
	{ Frame = "SlideLive", Tag = "LIVE NOW", Sheen = sheen("FF3D9A", "8B6CFF", "2F7DFF") },
	{ Frame = "SlideShop", Tag = "IN THE SHOP NOW", Sheen = sheen("FFB800", "FF8A3D", "FF3D9A") },
	{ Frame = "SlideHighlights", Tag = "SERVER HIGHLIGHTS", Heading = "Big moments on this server", Sub = "Comebacks, big pulls and win streaks, as they happen", Sheen = sheen("2FB8FF", "18B8C9", "2FCF8A") },
	{ Frame = "SlideTop", Tag = "TOP ON THIS SERVER", Heading = "Most wins on this server", Sub = "Win duels to get your card up here", Sheen = sheen("8B6CFF", "5B3CE0", "2F7DFF") },
	{ Frame = "SlideDaily", Tag = "DAILY SONG", Sheen = sheen("C24BFF", "E04BC8", "FF6FB5") }, -- heading + subtitle from the feed (_titles)
	{ Frame = "SlideShowcase", Tag = "SHOWCASE", Heading = "Rarest cards on this server", Sub = "Everyone here's best photocard · pin your best card to show it here", Sheen = sheen("5B3CE0", "C24BFF", "FF3D9A") },
	{ Frame = "SlideTopPulls", Tag = "EVERY SERVER", Heading = "Top pulls this hour", Sheen = sheen("FFC400", "FF8A3D", "FF4FA3") }, -- (design board "112": Engine/TopPulls)
}
local TOP_PULLS = 7 -- (its place in SLIDES)
local NO_TICKER = { [4] = true, [TOP_PULLS] = true } -- (slides whose cards run to the panel's foot)
local TICKER_SPEED = 46 -- the ticker's scroll, in panel pixels a second
local TAKEOVER_SECONDS = 12 -- a big pull holds the screen this long
local TAKEOVER_FRESH = 20 -- a big pull older than this (you joined after it) never plays
local RARITY_CHIP = { -- the showcase's rarity chips
	oneofone = { "1 OF 1", C("B9A6FF") },
	polaroid = { "POLAROID", C("FFFFFF") },
	fansign = { "FANSIGN", C("FF9EC4") },
	luckydraw = { "LUCKY DRAW", C("FFE07A") },
}
-- IN THE SHOP NOW pages: what's in this rotation, which art frame on the card shows it
-- (Art / ArtCard / ArtMic / ArtStage – each keeps its own 3D view, so flipping is free)
local SHOP_PAGES = {
	{ Kind = "Set", Art = "Art", Heading = "Stage sets in rotation", List = function(t)
		return ShopCatalog.Rotation(t)
	end },
	{ Kind = "Photocard", Art = "ArtCard", Heading = "Photocards in rotation", List = function(t)
		return ShopCatalog.StyleRotation(t)
	end },
	{ Kind = "Mic", Art = "ArtMic", Heading = "Mics in rotation", List = function(t)
		return ShopCatalog.ItemRotation("Mic", t)
	end },
	{ Kind = "Stage", Art = "ArtStage", Heading = "Stages in rotation", List = function(t)
		return ShopCatalog.ItemRotation("Stage", t)
	end },
}
-- highlight kinds (Engine/StreetScreens): photocard pulls come in as the rarity's name
local CHIP = {
	COMEBACK = { "ENCORE", C("FF9EC4") },
	["SIGNED POLAROID"] = { "POLAROID", C("FFE07A") },
	["ONE OF ONE"] = { "1 OF 1", C("B9A6FF") },
	STREAK = { "STREAK", C("A7E9B8") },
}
local LABEL = { COMEBACK = "COMEBACK", ["SIGNED POLAROID"] = "PULL", ["ONE OF ONE"] = "PULL", STREAK = "STREAK" }

local StreetScreens = {}

local function headshot(userId: number): string
	return `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
end

local function ago(at: number): string
	local s = math.max(0, os.time() - (at or os.time()))
	if s < 60 then
		return "just now"
	elseif s < 3600 then
		return `{math.floor(s / 60)} min ago`
	end
	return `{math.floor(s / 3600)} h ago`
end

-- [[ Jumbotron ]]

local Jumbo = {}
Jumbo.__index = Jumbo

function Jumbo.new(content: Frame)
	local self = setmetatable({}, Jumbo)
	self.Content = content
	self.Tag = content:WaitForChild("Tag"):WaitForChild("Label")
	self.Heading = content:WaitForChild("Heading")
	self.Subtitle = content:WaitForChild("Subtitle")
	self.Feed = {}
	self.Index = 0
	self.Page = 1
	return self
end

function Jumbo:_has(i: number): boolean
	local f = self.Feed
	if i == 1 then
		return f.Live ~= nil
	elseif i == 2 then
		return #ShopCatalog.Rotation(ShopCatalog.ShopTime()) > 0
	elseif i == 3 then
		return f.Highlights ~= nil and #f.Highlights > 0
	elseif i == 5 then
		return f.Daily ~= nil
	elseif i == 6 then
		return f.Showcase ~= nil and #f.Showcase > 0
	elseif i == TOP_PULLS then
		return self.Pulls ~= nil and #(self.Pulls.Hour or {}) > 0 and self.Content:FindFirstChild("SlideTopPulls") ~= nil
	end
	return f.Top ~= nil and #f.Top > 0
end

-- the heading + subtitle for slide i (some depend on the feed)
function Jumbo:_titles(i: number): (string, string)
	if i == 1 then
		local live = self.Feed.Live
		if not live then
			return "", ""
		end
		return `Live on {live.Stage}`, `Round {live.Round} of {live.Rounds} · the closest game on the server · walk over to watch`
	elseif i == 2 then
		local t = ShopCatalog.ShopTime()
		local _, windowEnd = ShopCatalog.RotationWindow(t)
		return SHOP_PAGES[self.Page].Heading,
			`Restocks in {ShopCatalog.Countdown(windowEnd - t)} · open the Shop to grab one`
	elseif i == 5 then
		local d = self.Feed.Daily
		if not d then
			return "", ""
		end
		local stats = d.Stats or {}
		local total = stats.Total or 0
		local solved = total - (stats.Missed or 0)
		local heading = if total > 0
			then `Daily Song #{d.Number}: {math.floor(solved / total * 100 + 0.5)}% solved today`
			else `Daily Song #{d.Number}: be the first to solve it`
		-- the subtitle is yours: the reminder to go and play (there's no HUD button)
		local me = self.Daily
		local sub
		if me and me.Solved then
			sub = `You got it in {#me.Guesses} · back tomorrow for #{d.Number + 1}`
		elseif me and me.Done then
			sub = "You missed today's · a new song tomorrow"
		elseif me and #(me.Guesses or {}) > 0 then
			sub = `You're on try {#me.Guesses + 1} of 5 · finish it at the listening booth by the spawn`
		else
			sub = "You haven't played yet · the listening booth is by the spawn"
		end
		if d.Yesterday then
			sub ..= ` · yesterday's was {d.Yesterday}`
		end
		return heading, sub
	elseif i == TOP_PULLS then
		local ends = self.Pulls and self.Pulls.HourEnds or 0
		local mins = math.max(1, math.ceil((ends - os.time()) / 60))
		return SLIDES[i].Heading, `Fansigns and up, from every server · a new hour in {mins} min`
	end
	return SLIDES[i].Heading, SLIDES[i].Sub
end

function Jumbo:_fillLive()
	local live = self.Feed.Live
	if not live then
		return
	end
	local s = self.Content.SlideLive
	s.LeftName.Text = live.A.Name
	s.RightName.Text = live.B.Name
	s.LeftCard.Face.Avatar.Image = headshot(live.A.UserId)
	s.RightCard.Face.Avatar.Image = headshot(live.B.UserId)
	s.LeftSub.Text = live.Stage
	s.RightSub.Text = live.Stage
	s.ScoreRow.LeftScore.Text = tostring(live.A.Score)
	s.ScoreRow.RightScore.Text = tostring(live.B.Score)
	local encore = (live.Mult or 1) > 1
	s.Round.Text = if encore then `ENCORE ×{live.Mult}` else `ROUND {live.Round}`
	s.Round.BackgroundColor3 = if encore then C("FF9EC4") else C("FFE07A")
end

-- the shop page on screen (self.Page): the four things in this 6-hour rotation
function Jumbo:_fillShop()
	local page = SHOP_PAGES[self.Page]
	local s = self.Content.SlideShop
	local list = page.List(ShopCatalog.ShopTime())
	for i = 1, 4 do
		local box = s:FindFirstChild("Card" .. i)
		local item = list[i]
		box.Visible = item ~= nil
		if not item then
			continue
		end
		local face = box.Card.Face
		for _, p in SHOP_PAGES do
			face[p.Art].Visible = p == page
		end
		local art = face[page.Art]
		local price, rarity, chip
		if page.Kind == "Photocard" then
			price = ShopCatalog.StylePrice(item.Id, "Photocard")
			rarity = if item.Animated then "ANIMATED" else "PHOTOCARD"
			chip = if item.Animated then C("FF9EC4") else C("FFFFFF")
			art.BackgroundColor3 = item.Fill
			local card = art.Photocard
			if card:GetAttribute("PhotocardId") ~= item.Id then
				SeasonArt.PaintPhotocard(card, item.Id)
			end
			card.Photo.Avatar.Image = `rbxthumb://type=AvatarBust&id={LOCAL_PLAYER.UserId}&w=150&h=150`
		else
			price = item.Price
			rarity = string.upper(item.Rarity or "")
			chip = RARITY[item.Rarity] or C("FFFFFF")
			-- the drawn stand-in in the item's colours (shows until / unless the model loads)
			art.BackgroundColor3 = C(item.Bg or "EFEAFF")
			local scene = art:FindFirstChild("Scene")
			if scene then
				scene.Stage.Visible = page.Kind ~= "Mic"
				scene.Platform.Visible = page.Kind ~= "Mic"
				scene.Stand.Visible = page.Kind ~= "Stage"
				scene.Mic.Visible = page.Kind ~= "Stage"
				scene.Stage.BackgroundColor3 = C(item.Stage or "FF5A4E")
				scene.Platform.BackgroundColor3 = C(item.Platform or "FFE07A")
				scene.Mic.BackgroundColor3 = C(item.Mic or "FFE07A")
			end
			CosmeticView.Show(art, page.Kind, item.Id) -- the real model (+ your avatar on pads)
		end
		face.Title.Text = (string.gsub(item.Name, " Set$", "")) -- "Cherry Blossom" fits, "… Set" doesn't
		face.Artist.Text = `{ShopCatalog.Format(price or 0)} coins`
		box.Rarity.Text = rarity
		box.Rarity.BackgroundColor3 = chip
	end
end

-- flip the shop slide to page n (1 = sets … 4 = stages)
function Jumbo:SetPage(n: number)
	if self.Page == n then
		return
	end
	self.Page = n
	self:_fillShop()
	if self.Index == 2 then
		self.Heading.Text, self.Subtitle.Text = self:_titles(2)
	end
end

function Jumbo:_fillHighlights()
	local s = self.Content.SlideHighlights
	local list = self.Feed.Highlights or {}
	for i = 1, 3 do
		local box = s:FindFirstChild("Row" .. i)
		local h = list[i]
		box.Visible = h ~= nil
		if h then
			local face = box.Row.Face
			face.Label.Text = `{LABEL[h.Kind] or h.Kind} · {string.upper(ago(h.At))}`
			face.Text.Text = h.Text
			local chip = CHIP[h.Kind]
			box.Chip.Text = if chip then chip[1] else h.Kind
			box.Chip.BackgroundColor3 = if chip then chip[2] else C("FFFFFF")
		end
	end
	self:_fillTicker(list)
end

-- the ticker along the bottom: every highlight, scrolling right to left (hidden with none)
function Jumbo:_fillTicker(list)
	local ticker = self.Content:FindFirstChild("Ticker")
	if not ticker then
		return
	end
	local parts = {}
	for _, h in list do
		table.insert(parts, `★ {h.Text}`)
	end
	local line = table.concat(parts, "      ")
	self.TickerOn = #parts > 0
	ticker.Visible = self.TickerOn and not NO_TICKER[self.Index] -- (the cards run to the panel's foot)
	if line == self.TickerLine then
		return
	end
	self.TickerLine = line
	local label = ticker.Text
	label.Text = line
	if self.TickerTween then
		self.TickerTween:Cancel()
	end
	task.defer(function()
		local width = math.max(label.AbsoluteSize.X / math.max(label.AbsoluteSize.Y / 16, 1e-3), 1)
		label.Position = UDim2.new(0, ticker.Size.X.Offset, 0.5, 0)
		local tween = TweenService:Create(label, TweenInfo.new((ticker.Size.X.Offset + width) / TICKER_SPEED, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Position = UDim2.new(0, -width, 0.5, 0) })
		self.TickerTween = tween
		tween:Play()
	end)
end

function Jumbo:_fillTop()
	local s = self.Content.SlideTop
	local list = self.Feed.Top or {}
	for i = 1, 3 do
		local col = s:FindFirstChild("P" .. i)
		local p = list[i]
		col.Visible = p ~= nil
		if p then
			col.PlayerName.Text = p.Name
			col.Wins.Text = `{p.Wins} win{if p.Wins == 1 then "" else "s"}`
			col.Card.Face.Avatar.Image = headshot(p.UserId)
		end
	end
end

-- DAILY SONG: today's number on the card and how everyone did (no song: it's still going)
function Jumbo:_fillDaily()
	local d = self.Feed.Daily
	local s = self.Content:FindFirstChild("SlideDaily")
	if not d or not s then
		return
	end
	s.Card.Number.Text = `#{d.Number}`
	local stats = d.Stats or {}
	local tries = stats.Tries or {}
	local counts = {}
	for i = 1, 5 do
		counts[i] = tries[i] or 0
	end
	counts[6] = stats.Missed or 0
	local most, total = 1, math.max(stats.Total or 0, 0)
	for _, c in counts do
		most = math.max(most, c)
	end
	for i = 1, 6 do
		local row = s.Chart:FindFirstChild("Row" .. i)
		if row then
			row.Track.Bar.Size = UDim2.fromScale(math.max(counts[i] / most, 0.03), 1)
			row.Pct.Text = if total > 0 then `{math.floor(counts[i] / total * 100 + 0.5)}%` else "–"
		end
	end
end

-- SHOWCASE (design board "69b"): the best flex cards here (Engine/StreetScreens Showcase)
function Jumbo:_fillShowcase()
	local slide = self.Content:FindFirstChild("SlideShowcase")
	if not slide then
		return
	end
	local list = self.Feed.Showcase or {}
	for i = 1, 4 do
		local slot = slide:FindFirstChild("Slot" .. i)
		local e = list[i]
		local id, copies, serial = Albums.ParseFlex(e and e.Flex)
		local card = id and Albums.Card(id)
		if slot then
			slot.Visible = card ~= nil
			if card then
				Photocard.Paint(slot.Card, id, copies, serial)
				slot.Head.Image = headshot(e.UserId)
				slot.PlayerName.Text = e.Name
				slot.Line.Text = `{card.Member.Name} · {card.Album.Name}`
				local look = RARITY_CHIP[card.Rarity.Key] or { string.upper(card.Rarity.Name), C("FFFFFF") }
				slot.Chip.Text = look[1]
				slot.Chip.BackgroundColor3 = look[2]
			end
		end
	end
	-- centre the ones there are
	local n = math.min(#list, 4)
	for i = 1, n do
		local slot = slide:FindFirstChild("Slot" .. i)
		if slot then
			slot.Position = UDim2.fromOffset(300 - n * 65 + (i - 1) * 130, 94)
		end
	end
end

-- a big pull (design board "69c"): plays the newest one not played yet, for TAKEOVER_SECONDS
function Jumbo:_takeover()
	local t = self.Content:FindFirstChild("Takeover")
	if not t or self.TakingOver then
		return
	end
	local nextOne = nil
	for _, e in self.Feed.Takeover or {} do
		if e.Id > (self.Played or 0) and os.time() - (e.At or 0) <= TAKEOVER_FRESH then
			nextOne = e
			break
		end
		self.Played = math.max(self.Played or 0, e.Id or 0)
	end
	local card = nextOne and Albums.Card(nextOne.Card)
	if not card then
		return
	end
	self.Played = nextOne.Id
	self.TakingOver = true
	local one = card.Rarity.Key == "oneofone"
	t.Head.Image = headshot(nextOne.UserId)
	t.PlayerName.Text = nextOne.Name
	t.Headline.Text = if one then "PULLED A ONE OF ONE!" else `PULLED A {string.upper(card.Rarity.Name)}!`
	t.Line.Text = `{card.Member.Name} · {card.Album.Artist} · {card.Album.Name}`
	t.Serial.Visible = nextOne.Serial ~= nil
	t.Serial.Text = if nextOne.Serial then `#{nextOne.Serial}` else ""
	Photocard.Paint(t.Card, nextOne.Card, 1, nextOne.Serial)
	self.Tag.Text = if one then "ONE OF ONE!" else "BIG PULL!"
	self.Heading.Visible = false
	self.Subtitle.Visible = false
	t.Visible = true
	-- the screen cheers (3D: you hear it on the street, not across the map)
	local part = self.Screen
	local sfx = Sounds.Library[if one then "OneChoir" else "Encore"]
	if part and sfx then
		local s = Instance.new("Sound")
		s.SoundId = `rbxassetid://{sfx.Id}`
		s.Volume = (sfx.Volume or 0.5) * 1.6
		s.RollOffMaxDistance = 180
		s.RollOffMinDistance = 30
		s.SoundGroup = Sounds.ClipGroup()
		s.Parent = part
		s:Play()
		game:GetService("Debris"):AddItem(s, 15)
	end
	task.delay(TAKEOVER_SECONDS, function()
		t.Visible = false
		self.Heading.Visible = true
		self.Subtitle.Visible = true
		self.TakingOver = false
		if self.Index > 0 then
			self:Show(self.Index)
		end
		self:_takeover() -- (another one waiting)
	end)
end

-- TOP PULLS THIS HOUR (design board "112"): the hour's best pulls from every server
-- (ReplicatedStorage "TopPulls", Engine/TopPulls), then a dare on the first empty place
local PULL_CHIP = {
	oneofone = { "1 OF 1", C("B9A6FF") },
	polaroid = { "POLAROID", C("FFE07A") },
	fansign = { "FANSIGN", C("FF9EC4") },
}
function Jumbo:_fillTopPulls()
	local slide = self.Content:FindFirstChild("SlideTopPulls")
	if not slide then
		return
	end
	local list = self.Pulls and self.Pulls.Hour or {}
	for i = 1, 5 do
		local slot = slide:FindFirstChild("Slot" .. i)
		if not slot then
			continue
		end
		local e = list[i]
		local card = e and Albums.Card(e.Card)
		for _, n in { "Card", "Rank", "PlayerName", "Line", "Chip", "Where" } do
			slot[n].Visible = card ~= nil
		end
		slot.Open.Visible = card == nil and i == #list + 1
		if card then
			Photocard.Paint(slot.Card, e.Card, 1, e.Serial)
			slot.PlayerName.Text = e.Name
			slot.Line.Text = `{card.Member.Name} · {card.Album.Artist}`
			local look = PULL_CHIP[card.Rarity.Key] or { string.upper(card.Rarity.Name), C("FFFFFF") }
			slot.Chip.Text = if e.Serial and card.Rarity.Key ~= "oneofone" then `{look[1]} #{e.Serial}` else look[1]
			slot.Chip.BackgroundColor3 = look[2]
			slot.Where.Text = if e.Job == game.JobId then "on this server" else "another server"
		end
	end
end

function Jumbo:SetPulls(pulls)
	self.Pulls = pulls
	self:_fillTopPulls()
	if self.Index == TOP_PULLS then
		if self:_has(TOP_PULLS) then
			self.Heading.Text, self.Subtitle.Text = self:_titles(TOP_PULLS)
		else
			self:Next()
		end
	end
end

function Jumbo:Refresh()
	self:_fillTopPulls()
	self:_fillShowcase()
	self:_fillDaily()
	self:_fillLive()
	self:_fillShop()
	self:_fillHighlights()
	self:_fillTop()
	if self.Index > 0 then
		self.Heading.Text, self.Subtitle.Text = self:_titles(self.Index)
	end
end

function Jumbo:Show(i: number)
	self.Index = i
	if self.TakingOver then
		return -- (the takeover puts the slide back when it ends)
	end
	if i == 2 then
		self.Page = 1 -- always opens on stage sets
		self:_fillShop() -- the rotation turns over on its own clock, not the feed's
	end
	for n, slide in SLIDES do
		self.Content[slide.Frame].Visible = n == i
	end
	self.Tag.Text = SLIDES[i].Tag
	self.Heading.Text, self.Subtitle.Text = self:_titles(i)
	local face = self.Content.Panel.Face
	local grad = face:FindFirstChild("Sheen")
	if grad then
		grad.Color = SLIDES[i].Sheen
	end
	local ticker = self.Content:FindFirstChild("Ticker")
	if ticker then
		ticker.Visible = self.TickerOn == true and not NO_TICKER[i]
	end
end

-- the next slide that has something to show (or stay put if none do)
function Jumbo:Next()
	for step = 1, #SLIDES do
		local i = (self.Index + step - 1) % #SLIDES + 1
		if self:_has(i) then
			self:Show(i)
			return
		end
	end
end

-- your Daily Song state (DailySongRemote "State"): the slide's subtitle, and the first time
-- each day it arrives unplayed, the slide jumps to the front as a reminder
function Jumbo:SetDaily(state)
	self.Daily = state
	local unplayed = not state.Done and #(state.Guesses or {}) == 0
	if unplayed and self.RemindedDay ~= state.Day and self:_has(5) then
		self.RemindedDay = state.Day
		self:Show(5)
	elseif self.Index == 5 then
		self.Heading.Text, self.Subtitle.Text = self:_titles(5)
	end
end

function Jumbo:SetFeed(feed)
	self.Feed = feed
	self:Refresh()
	self:_takeover()
	-- the slide on screen ran out of things to show (e.g. the live duel ended): move on
	if self.Index == 0 or not self:_has(self.Index) then
		self:Next()
	end
end

-- [[ Walk-up machines ]]

local function get(path, default: any): any
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else default
end

local function commas(n: number): string
	return ShopCatalog.Format(n)
end

-- a "press E" prompt on `part` that runs `onTrigger`
-- an NPC's name sign at this screen's size (see the header); UIScale doesn't thin outlines, so
-- its UIStrokes are scaled too
local SIZE_BASE, SIZE_MIN, TOUCH_SCALE = 720, 0.45, 0.7
local function fitNpcTag(npc: Model)
	local bb = npc:WaitForChild("Tag", 10)
	local tag = bb and bb:IsA("BillboardGui") and bb:FindFirstChild("Tag")
	if not tag or tag:FindFirstChild("Fit") then
		return
	end
	local camera = workspace.CurrentCamera
	local screen = math.clamp((if camera then camera.ViewportSize.Y else SIZE_BASE) / SIZE_BASE, SIZE_MIN, 1)
	local UserInputService = game:GetService("UserInputService")
	local touch = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local scale = math.min(screen, if touch then TOUCH_SCALE else 1)
	if scale >= 1 then
		return
	end
	-- smaller around the middle of the sign, so it stays where the full-size one was
	tag.AnchorPoint = Vector2.new(0.5, 0.5)
	tag.Position = UDim2.fromScale(0.5, 0.5)
	local fit = Instance.new("UIScale")
	fit.Name = "Fit"
	fit.Scale = scale
	fit.Parent = tag
	for _, stroke in tag:GetDescendants() do
		if stroke:IsA("UIStroke") then
			stroke.Thickness *= scale
		end
	end
end

local function promptDo(part: BasePart, action: string, object: string, onTrigger: () -> ()): ProximityPrompt
	local p = part:FindFirstChild("StreetPrompt") or Instance.new("ProximityPrompt")
	p.Name = "StreetPrompt"
	p.ActionText = action
	p.ObjectText = object
	p.MaxActivationDistance = PROMPT_DISTANCE
	p.RequiresLineOfSight = false
	p.HoldDuration = 0
	p.Parent = part
	p.Triggered:Connect(onTrigger)
	return p
end

-- a "press E" prompt on `part` that opens the interface frame `frame` (with `...`)
local function prompt(part: BasePart, action: string, object: string, frame: string, ...)
	local args = table.pack(...)
	promptDo(part, action, object, function()
		InterfaceController:Open(frame, table.unpack(args, 1, args.n))
	end)
end

-- [[ Fan Club: the red + blue vending machines ]]

local RewardsRemote = Bridgenet.ReferenceBridge("RewardsRemote")
local GROUP = RewardsCatalog.GROUP

-- red: the Cta + prompt for each step (the same three steps as the Join the Group board)
local JOIN = {
	Join = { Cta = "PRESS E · JOIN", Bg = "A7E9B8", Action = "Join the group" },
	Claim = { Cta = "PRESS E · CLAIM", Bg = "FFE07A", Action = "Claim rewards" },
	Claimed = { Cta = "CLAIMED · THANK YOU", Bg = "FFFFFF", Action = nil },
}

local function fanGroup(front: BasePart)
	local gui = front:WaitForChild("FanGroup") :: SurfaceGui
	local panel = gui:WaitForChild("Panel")
	-- the real Group Exclusive stage with your avatar on it (like the Join the Group board);
	-- a 3D view only draws from PlayerGui, so the panel moves there, still on the machine
	gui.Adornee = front
	gui.ResetOnSpawn = false
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	CosmeticView.Show(panel.Art, "Stage", GROUP.Stage) -- the drawn reward tiles until it loads
	local inGroup, busy = false, false
	local p: ProximityPrompt
	local function claimed(): boolean
		local ok, v = pcall(PlayerData.Rewards.Claimed.Has, GROUP.ClaimedKey)
		return ok and v == true
	end
	local function state(): string
		return if claimed() then "Claimed" elseif inGroup then "Claim" else "Join"
	end
	local function paint()
		local s = JOIN[state()]
		panel.Cta.Text = if busy then "…" else s.Cta
		panel.Cta.BackgroundColor3 = C(s.Bg)
		p.ActionText = s.Action or ""
		p.Enabled = s.Action ~= nil
	end
	p = promptDo(front, "Join the group", "Fan Club", function()
		if busy then
			return
		end
		local now = state()
		if now == "Claim" then
			RewardsRemote:Fire({ Action = "ClaimGroup" })
		elseif now == "Join" then
			busy = true
			paint()
			task.spawn(function()
				local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, GROUP.GroupId)
				AnalyticsClient.Event("GroupJoinPrompt", 1, if not ok then "Error"
					elseif status == Enum.GroupMembershipStatus.Joined then "Joined"
					elseif status == Enum.GroupMembershipStatus.AlreadyMember then "AlreadyMember"
					elseif status == Enum.GroupMembershipStatus.JoinRequestPending then "Pending"
					else "Cancelled")
				busy = false
				if ok and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember) then
					inGroup = true
					RewardsRemote:Fire({ Action = "ClaimGroup" }) -- straight to the reward
				end
				paint()
			end)
		end
	end)
	pcall(function()
		PlayerData.Rewards.Claimed.Observe(paint)
	end)
	task.spawn(function()
		local ok, member = pcall(LOCAL_PLAYER.IsInGroup, LOCAL_PLAYER, GROUP.GroupId)
		inGroup = ok and member == true
		paint()
	end)
	paint()
end

-- blue: Roblox's favourite prompt (no reward), the star breathing on the screen
local function fanFavourite(front: BasePart)
	local panel = front:WaitForChild("FanFavourite"):WaitForChild("Panel")
	local favourited = false
	local p: ProximityPrompt
	local function paint()
		panel.Cta.Text = if favourited then "FAVOURITED · THANK YOU" else "PRESS E · FAVOURITE"
		panel.Cta.BackgroundColor3 = if favourited then C("FFFFFF") else C("9ED8F5")
		p.Enabled = not favourited
	end
	local function check()
		local ok, fav = pcall(AvatarEditorService.GetFavoriteAsync, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset)
		favourited = ok and fav == true
		paint()
	end
	p = promptDo(front, "Favourite", "Fan Club", function()
		pcall(AvatarEditorService.PromptSetFavorite, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset, true)
	end)
	AvatarEditorService.PromptSetFavoriteCompleted:Connect(function()
		task.wait(0.5)
		check()
	end)
	task.spawn(check)
	paint()
	local pulse = panel.Art.Star:FindFirstChild("Pulse")
	if pulse then
		TweenService:Create(pulse, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.08 }):Play()
	end
end

local function fanClub(props: Instance)
	for _, front in props:GetChildren() do
		if front.Name ~= "VendingFront" then
			continue
		end
		if front:FindFirstChild("FanGroup") then
			task.spawn(fanGroup, front)
		elseif front:FindFirstChild("FanFavourite") then
			task.spawn(fanFavourite, front)
		end
	end
end

local function songRoll(machine: Model)
	local line = machine:WaitForChild("Screen"):WaitForChild("Screen"):WaitForChild("Panel"):WaitForChild("Ticker"):WaitForChild("Line")
	prompt(machine:WaitForChild("Base"), "Open a pack", "Photocard Packs", "Albums", { Page = "Shop" })
	local i = 0
	task.spawn(function()
		while true do
			local pulls = StreetScreens.Feed and StreetScreens.Feed.Pulls or {}
			if #pulls > 0 then
				i = i % #pulls + 1
				line.Text = `★ {pulls[i]}`
			else
				line.Text = "Pull a Gold or Rainbow card to get up here!"
			end
			task.wait(3)
		end
	end)
end

local function booth(machine: Model)
	local panel = machine:WaitForChild("Screen"):WaitForChild("Screen"):WaitForChild("Panel")
	prompt(machine:WaitForChild("Body"), "Check your card", "Photo Booth", "Profile")
	local card = panel.Card
	card.Photo.Image = `rbxthumb://type=AvatarHeadShot&id={LOCAL_PLAYER.UserId}&w=150&h=150`
	card.PlayerName.Text = LOCAL_PLAYER.DisplayName
	local function paint()
		local stats = PlayerData.Statistics
		local level = Levels.FromXP(get(PlayerData.Player.XP, 0))
		panel.Chips.Title.Text = LOCAL_PLAYER:GetAttribute("Title") or HUDConstants.DEFAULT_TITLE
		panel.Chips.Level.Text = `Lv {level}`
		local wins = get(stats.Wins, 0)
		panel.Chips.Wins.Text = `{commas(wins)} win{if wins == 1 then "" else "s"}`
		panel.Stats.Text = `Solo best {get(stats.SoloBest2, 0)} · best streak {get(stats.HighestStreak, 0)}`
	end
	paint()
	for _, path in { PlayerData.Player.XP, PlayerData.Statistics.Wins, PlayerData.Statistics.SoloBest2, PlayerData.Statistics.HighestStreak } do
		pcall(function()
			path.Observe(paint)
		end)
	end
	LOCAL_PLAYER:GetAttributeChangedSignal("Title"):Connect(paint)
end

-- [[ Daily Song booth ]]

local DailySongRemote = Bridgenet.ReferenceBridge("DailySongRemote")
local MARK_FILL = { Wrong = C("FF9EC4"), Skip = C("CFC5B3"), Right = C("A7E9B8") }

-- the listening booth: E on the jukebox opens the Daily Song screen, and its Screen shows
-- today's number, how many have solved it and YOUR squares. Your state also drives the
-- jumbotron's reminder (Jumbo:SetDaily).
local function dailyBooth(map: Instance, jumbo)
	local booth = map:WaitForChild("DailySongBooth", 10)
	if booth and booth:FindFirstChild("Jukebox") then
		prompt(booth.Jukebox, "Play today's song", "Daily Song", "DailySong")
	end
	local gui = booth and booth:FindFirstChild("Screen") and booth.Screen:FindFirstChildOfClass("SurfaceGui")
	local function paint(state)
		if not gui then
			return
		end
		local root = gui.Root
		root.Mystery.Number.Text = `#{state.Number}`
		local stats = state.Stats or {}
		local total = stats.Total or 0
		local solved = total - (stats.Missed or 0)
		local info = root.Info
		info.Solved.Text = if total > 0 then `{math.floor(solved / total * 100 + 0.5)}% solved` else "New today"
		local n = #(state.Guesses or {})
		info.Sub.Text = if state.Solved then `You got it in {n}!`
			elseif state.Done then "Back tomorrow for a new one"
			elseif n > 0 then `Try {n + 1} of 5 · press E`
			else "5 tries · press E to play"
		for i = 1, 5 do
			local q = info.Squares["Square" .. i]
			local g = state.Guesses and state.Guesses[i]
			q.BackgroundTransparency = if g then 0 else 1
			q.BackgroundColor3 = if g then MARK_FILL[g.Kind] or C("FFFFFF") else C("1E1B2E")
		end
	end
	DailySongRemote:Connect(function(packet)
		if type(packet) == "table" and packet.Message == "State" then
			paint(packet)
			if jumbo then
				jumbo:SetDaily(packet)
			end
		end
	end)
	-- ask for today's state now: the map can load after DailySongController's first ask
	DailySongRemote:Fire({ Action = "Open" })
end

-- [[ Start ]]

function StreetScreens.Start()
	task.spawn(function()
		local map = workspace:WaitForChild("Map")
		local screen = map:WaitForChild("Landmarks"):WaitForChild("BigScreen")
		local gui = screen:WaitForChild("SurfaceGui") :: SurfaceGui
		local content = gui:WaitForChild("Jumbotron"):WaitForChild("Content")
		-- Roblox doesn't draw ViewportFrames (the shop cards' 3D models) or CanvasGroups (the
		-- photocard effects) in a SurfaceGui that lives in Workspace: move it into PlayerGui,
		-- still drawn on the screen part through Adornee
		gui.Adornee = screen
		gui.ResetOnSpawn = false
		gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
		local jumbo = Jumbo.new(content)
		jumbo.Screen = screen
		StreetScreens.Jumbo = jumbo

		local function read()
			local raw = screen:GetAttribute("Feed")
			if type(raw) ~= "string" then
				return
			end
			local ok, feed = pcall(HttpService.JSONDecode, HttpService, raw)
			if ok and type(feed) == "table" then
				jumbo:SetFeed(feed)
				StreetScreens.Feed = feed
				if StreetScreens.OnFeed then
					StreetScreens.OnFeed(feed)
				end
			end
		end
		screen:GetAttributeChangedSignal("Feed"):Connect(read)
		read()
		-- the best pulls across every server (Engine/TopPulls)
		local function readPulls()
			local raw = ReplicatedStorage:GetAttribute("TopPulls")
			local ok, pulls = pcall(HttpService.JSONDecode, HttpService, if type(raw) == "string" then raw else "{}")
			if ok and type(pulls) == "table" then
				jumbo:SetPulls(pulls)
			end
		end
		ReplicatedStorage:GetAttributeChangedSignal("TopPulls"):Connect(readPulls)
		readPulls()

		task.spawn(dailyBooth, map, jumbo)

		-- the walk-up machines (each one optional: a missing machine just isn't wired)
		task.spawn(function()
			local props = map:FindFirstChild("Street") and map.Street:FindFirstChild("StreetProps")
			if props then
				fanClub(props)
			end
		end)
		task.spawn(function()
			local machines = map:WaitForChild("StreetMachines", 10)
			if not machines then
				return
			end
			local g = machines:FindFirstChild("SongRoll")
			if g then
				task.spawn(songRoll, g)
			end
			local b = machines:FindFirstChild("PhotoBooth")
			if b then
				task.spawn(booth, b)
			end
			-- the street NPCs (Constants/NpcConstants): E opens their dialogue. Duncan, outside
			-- the record store, is the only way in to the trade-in counter.
			for key in NpcConstants do
				local npc = machines:FindFirstChild(key)
				local root = npc and npc:WaitForChild("HumanoidRootPart", 10)
				if root then
					local n = NpcConstants[key]
					prompt(root, "Talk", `{n.Name} · {n.Job}`, "Dialogue", { Npc = key, Model = npc })
					task.spawn(fitNpcTag, npc)
					-- their idle, looped here on each client (the root stays anchored; the
					-- limbs move on their Motor6Ds)
					local humanoid = npc:FindFirstChildOfClass("Humanoid")
					local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
					if animator and n.Idle then
						local anim = Instance.new("Animation")
						anim.AnimationId = n.Idle
						local ok, track = pcall(animator.LoadAnimation, animator, anim)
						if ok and track then
							track.Looped = true
							track.Priority = Enum.AnimationPriority.Idle
							track:Play(0.4) -- (eases in; the idles loop seamlessly)
						end
					end
				end
			end
		end)

		local since = 0
		while true do
			task.wait(1)
			since += 1
			-- the countdown + "x min ago" tick along between feed updates
			if jumbo.Index == 2 or jumbo.Index == 3 then
				jumbo:Refresh()
			end
			-- the shop slide stays up for all its pages, flipping every SHOP_PAGE_SECONDS
			local length = Constants.SLIDE_SECONDS
			if jumbo.Index == 2 then
				length = Constants.SHOP_PAGE_SECONDS * #SHOP_PAGES
				jumbo:SetPage(math.min(since // Constants.SHOP_PAGE_SECONDS + 1, #SHOP_PAGES))
			end
			if jumbo.TakingOver then
				since = 0 -- (the slide waits under a big pull)
			elseif since >= length then
				since = 0
				jumbo:Next()
			end
		end
	end)
end

return StreetScreens
