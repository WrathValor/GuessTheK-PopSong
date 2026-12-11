--| AgencyController ("Agency")
-- Your agency (Interface.Frames.Agency, built by ./Build: the home from board 128r "Agency (simple)
-- · main screen", the sheets and pop-ups from the v5 boards 130c–130m; design doc "Agency Mode —
-- Simple (BitLife-style)"; rules: Constants/AgencyConstants, Library/AgencySim,
-- Library/AgencyCards, Engine/AgencyWeek via Engine/AgencyService).
--   Interface:Open("Agency")                      the home (or the start, before an agency)
--   Interface:Open("Agency", { Page = "Rooms" | "Activities" | "Idols" | "Agency" | "Debut" })
-- The home (Main.Container):
--   • the top bar   the logo (tap: the Agency sheet), name, week, rank; Fans (▲ the newest week's
--                   gain, from its log pills) and budget; ✕
--   • Week Log      the BitLife log: a chip per week, a tinted strip per line (yellow highlights,
--                   pink drama, green gains, blue milestones) with its +N pills inline; Jae's tip
--                   with a one-tap button last (see _advice)
--   • Agency        Hype / Reputation / Morale (locked until the debut), THIS WEEK's 3 action slots
--                   (✕ takes one back, PLAY plays a booked Fan Meet, a free one opens Activities),
--                   and the project (DEBUT PREP: trainees at their mark of GROUP.Min; then COMEBACK)
--   • the dock      ROSTER, ROOMS, ACTIVITIES, DEBUT / COMEBACK, AGENCY (the agency overview
--                   sheet) and NEXT WEEK (one press; its line says what happens to unused actions)
-- The sheets open as centred pop-ups over the home (‹ one step back, ✕ or the scrim home): Idols (trainees' DEBUT
-- MARK, the group's Health), Idol (stats; TRAIN and REST use an action, MOVE ROOM is free),
-- Activities (each uses 1 action; then Who picks idols and Train's skill and BOOKs), Rooms (they
-- train everyone in them every week, automatically: no actions), Room, Debut (pick 3+ at their
-- mark, then name, logo and showcase; or join the group you have), Agency (tabs: OVERVIEW (logo,
-- goals, group, diary, money, ranks), MONEY (budget, INVEST / WITHDRAW, payday, the last 5 weeks,
-- the ledger) and GROUPS (the group's card, or DEBUT A GROUP)), Group (its page: members, meters,
-- COMEBACK / SINGLE / CONCERT (later), DISCOGRAPHY, NAME & LOGO, LINEUP), Discography. Goals and Logo open with a scrim, as before; Start and Picker run the start.
-- The pop-ups: Card (something came up: only an answer closes it, and NEXT WEEK waits for it) and
-- Eval (the Monthly Evaluation, from a payday's NEXT WEEK reply: a grade per idol, payday, CONTINUE).
-- AgencyRemote replies { Message = "Agency", Action, Ok, Text?, … } ("Refund": the shelved 3D
-- agency paid back, a toast). The screen repaints from PlayerData (Agency) as it changes.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AgencyStats = require(ReplicatedStorage.Modules.Library.AgencyStats)
local AgencySim = require(ReplicatedStorage.Modules.Library.AgencySim)
local AgencyCards = require(ReplicatedStorage.Modules.Library.AgencyCards)
local Constants = require(ReplicatedStorage.Constants.AgencyConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AgencyLogo = require(ReplicatedStorage.Modules.Library.AgencyLogo)
local AgencyGoals = require(ReplicatedStorage.Modules.Library.AgencyGoals)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local LogoRenderer = require(ReplicatedStorage.Modules.UI.LogoRenderer)
local DelaText = require(ReplicatedStorage.Modules.UI.DelaText)
local AgencyIcons = require(ReplicatedStorage.Modules.UI.AgencyIcons)
local VirtualGrid = require(ReplicatedStorage.Modules.UI.VirtualGrid)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local ButtonAnimation = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale.Animation)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

-- -------------------------------- Variables ------------------------------- --
local AgencyRemote = Bridgenet.ReferenceBridge("AgencyRemote")

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PINK = C("FF9EC4")
local SAND = C("EFE7D4")
local NIGHT = C("2A2147")
local BLUE = C("9ED8F5")
local RED = C("FF5A4E")
local LILAC = C("B9A6FF")
local TWEEN = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) -- bars sliding to a new value

-- hover/press bounce for every button under `root` (and `root` itself). Wide buttons (list rows,
-- cards) grow by a few pixels at most, so they never spill past the panel they sit in.
local bounceConfigs: { [number]: ButtonScale.ButtonScaleConfig } = {}
local function bounce(root: Instance)
	local all = root:GetDescendants()
	table.insert(all, root)
	for _, b in all do
		if not b:IsA("GuiButton") or b:GetAttribute("NoButtonScale") == true then
			continue
		end
		-- (a row sized by its list counts as wide even before it has a size on screen)
		local w = math.max(b.Size.X.Offset + b.Size.X.Scale * 800, b.AbsoluteSize.X)
		if w <= 160 then
			ButtonScale.Apply(b)
			continue
		end
		local grow = math.floor(math.max(1.01, 1 + 12 / w) * 1000 + 0.5) / 1000
		local cfg = bounceConfigs[grow]
		if not cfg then
			cfg = table.clone(ButtonAnimation.Default)
			cfg.HoverScale = grow
			cfg.PressScale = 2 - grow
			bounceConfigs[grow] = cfg
		end
		ButtonScale.Apply(b, cfg)
	end
end

local PAGES = { "Main", "Start", "Picker", "Idols", "Idol", "Activities", "Rooms", "Room", "Debut", "Agency", "Group", "Discography", "Logo", "Goals", "Menu" }
-- the sheets: over Your Story and the menu, the stats rail beside them
local SHEETS = { "Idols", "Idol", "Activities", "Rooms", "Room", "Debut", "Agency", "Group", "Discography" }
-- each sheet's MENU page (board 131h; its quick button, if pinned, stands raised while it's open and
-- tapping it again goes home). The Agency sheet is Money on its MONEY tab.
local MENU_OF = { Idols = "Roster", Idol = "Roster", Rooms = "Rooms", Room = "Rooms", Activities = "Activities", Debut = "Debut", Agency = "Agency", Group = "Group", Discography = "Releases", Goals = "Goals" }
-- the Agency sheet's tabs, and the line under its title for each
local AGENCY_TABS = { "Overview", "Money", "Groups" }
local AGENCY_SUBS = { Overview = "Your company: rank, goals and money.", Money = "Budget, profit and payday.", Groups = "Your groups and their pages." }
local LOGO_TABS = { "Text", "Shape", "Icon" }
local LOGO_COLOURS = { "Badge", "Outline", "IconColour", "TextColour" }
local PICKED = C("FFF1B8") -- a chosen tile in the logo creator
local IDEAS = {
	"Starfall Ent.", "Neon Garden", "Blue Hour Ent.", "Cloud Nine", "Moonlight Ent.", "Polaris Ent.",
	"Sugar Rush", "Velvet Hour", "Comet Ent.", "Daydream Ent.", "Prism Ent.", "Lucky Seven",
	"Glow Ent.", "Aurora Ent.", "Pop Garage", "Ribbon Ent.",
}
local FILTERS = { "Suggested", "Spares", "Bias", "All" }
local EVENT_NAMES = { Rehearsal = "Rehearsal", FanMeet = "Fan Meet" }
local CARD_HEADERS = { Life = "A7E9B8", Drama = "FF9EC4", Opportunity = "FFE07A", Industry = "B9A6FF" }
-- the pages that open over Main (the sheets; the goals and the logo creator with a scrim)
local MODALS = { Menu = true, Idols = true, Idol = true, Activities = true, Rooms = true, Room = true, Debut = true, Agency = true, Group = true, Discography = true, Logo = true, Goals = true }
local START_IDOLS = 3 -- the start signs this many idols
-- the replies this screen waits on
local ACTIONS = {
	Found = true, Sign = true, Debut = true, Release = true, Plan = true, Unplan = true, Next = true,
	Choose = true, Unlock = true, Upgrade = true, Assign = true, Unassign = true, Logo = true,
	Invest = true, Withdraw = true, Pin = true,
}

-- --------------------------------- Helpers -------------------------------- --
local function get(path, fallback)
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else fallback
end

local function agency()
	return PlayerData.Agency
end

local function commas(n: number): string
	local s = tostring(math.floor(n))
	while true do
		local k
		s, k = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			return s
		end
	end
end

local function short(n: number): string
	if n >= 1000000 then
		return `{math.floor(n / 100000) / 10}M`
	elseif n >= 1000 then
		return `{math.floor(n / 100) / 10}K`
	end
	return tostring(n)
end

local function cards(): { [string]: number }
	return get(PlayerData.Inventory.Cards, {})
end

local function bias(): string?
	return get(PlayerData.Inventory.Bias, nil)
end

local function trainOf(id: string): string?
	return get(agency().Train, {})[id]
end

local function statsOf(id: string?): AgencyStats.Stats?
	if not id then
		return nil
	end
	return AgencyStats.Stats(id, cards()[id] or 0, bias(), trainOf(id))
end

local function nameOf(id: string?): string
	local card = id and Albums.Card(id)
	return if card then card.Member.Name else "Someone"
end

-- a saved logo (AgencyLogo string), or the default one for `name` in its old colour
local function savedLogo(raw: string, name: string, colour: string?): AgencyLogo.Logo
	local logo = AgencyLogo.Decode(raw)
	if logo then
		return logo
	end
	logo = AgencyLogo.Default(name)
	local i = colour and table.find(AgencyLogo.PALETTE, string.upper(colour))
	if i then
		logo.Badge = i
	end
	return logo
end

local function percent(x: number): string
	return `{math.floor(x * 100 + 0.5)}%`
end

local function trim(s: string): string
	return (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", ""))
end

-- the roster's ids (owned cards only), in a steady order
local function roster(): { string }
	local out = {}
	for id in get(agency().Idols, {}) do
		if (cards()[id] or 0) > 0 then
			table.insert(out, id)
		end
	end
	table.sort(out, function(a, b)
		return nameOf(a) < nameOf(b)
	end)
	return out
end

local function idolOf(id: string): any
	return AgencySim.Idol(get(agency().Idols, {})[id])
end

local function members(): { string }
	return AgencyStats.DecodeList(get(agency().Group.Members, ""))
end

local function rooms(): { [string]: string }
	return get(agency().Rooms, {})
end

local function rankIndex(): number
	return AgencySim.RankOf(math.max(get(agency().Fans, 0), get(agency().FansPeak, 0)))
end

local function plan(): { any }
	return AgencySim.Plan(get(agency().Plan, ""))
end

local function pending(): { any }
	return AgencySim.Pending(get(agency().Pending, ""))
end

local function ceo(): string?
	local id = get(agency().Roles.CEO, "")
	return if id ~= "" and (cards()[id] or 0) > 0 then id else nil
end

local function readyOf(id: string): (number, boolean)
	local card = Albums.Card(id)
	if not card then
		return 0, false
	end
	return AgencyStats.Progress(card, trainOf(id))
end

-- a diary entry as one line: { Week = "W4", Text }
local function diaryEntry(e: any): (string, string)
	local what
	if e.Code == "Signed" then
		what = if e.Arg == "CEO" then "Signed as CEO" else "Signed to the agency"
	elseif e.Code == "Debut" then
		what = `Debuted with {e.Arg}`
	elseif e.Code == "Stars3" then
		what = `First 3-star {EVENT_NAMES[e.Arg] or e.Arg}`
	elseif e.Code == "Card" then
		what = e.Arg
	else
		what = e.Code
	end
	-- (entries from before the weeks were saved by the day)
	local when = if e.Day < 10000 then `W{e.Day}` else os.date("!%d/%m", e.Day * Constants.DAY) :: string
	return when, what
end

-- ---------------------------------- Class --------------------------------- --
local AgencyController = {}
AgencyController.__index = AgencyController

function AgencyController.new()
	local self = setmetatable({}, AgencyController)
	self.Name = "Agency"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._page = "Main"
	self._onboarding = false -- the start's steps run (CEO, then idols, then the first week)
	self._logo = nil :: AgencyLogo.Logo? -- the Logo page's logo, as edited
	self._logoFor = "Agency" -- whose: "Found" (the start), "Debut" (a new group), "Agency", "Group"
	self._logoTab = "Icon"
	self._startLogo = nil :: AgencyLogo.Logo? -- the start's logo, until FOUND
	self._groupLogo = nil :: AgencyLogo.Logo? -- a debuting group's logo, until DEBUT
	self._ideas = 0
	self._role = nil :: string? -- what the Picker signs ("CEO" / "Idol")
	self._filter = "Suggested"
	self._list = {} :: { any }
	self._pick = nil :: string? -- the Picker's chosen card
	self._debut = {} :: { [string]: boolean }
	self._busy = false
	self._act = "Train" -- the Activities' chosen activity
	self._actIds = {} :: { string }
	self._actStat = "Dance"
	self._room = "Practice" -- the Room page's room
	self._agencyTab = "Overview" -- the Agency sheet's tab (AGENCY_TABS)
	self._amount = 1 -- the MONEY tab's amount chip (Build.AMOUNTS, then MAX)
	self._idol = nil :: string? -- the Idol page's idol
	self._release = nil :: string? -- RELEASE tapped once for this idol
	self._result = nil :: any -- a card's result on show
	self._eval = nil :: any -- the NEXT WEEK reply whose Monthly Evaluation is on show
	self._who = false -- Activities shows step 2 (who goes)
	self._whoBack = nil :: string? -- the sheet Who was opened from (an idol's TRAIN)
	self._idolsTab = "Trainees" -- the Idols sheet's tab
	self._debutStep = "Pick" -- the Debut sheet's step: "Pick", then "Form" (a first group)
	self._pools = {} :: { [string]: { Instance } } -- cloned rows by list
	return (self :: any) :: UITypes.Controller
end

-- clones a list's template to `n` copies (kept between paints), each wired once by `make`
function AgencyController:_pool(key: string, template: any, n: number, make: ((any, number) -> ())?): { any }
	local pool = self._pools[key]
	if not pool then
		pool = {}
		self._pools[key] = pool
	end
	for i = #pool + 1, n do
		local c = template:Clone()
		c.Name = template.Name .. i
		bounce(c)
		self._janitor:Add(c)
		c.Parent = template.Parent
		pool[i] = c
		if make then
			make(c, i)
		end
	end
	for i, c in pool do
		c.Visible = i <= n
	end
	return pool
end

-- [[ Pages ]]

function AgencyController:_show(page: string)
	self._page = page
	local f = self._frame
	local modal = MODALS[page] == true
	-- (the logo creator opens over the start or a debut; else, like the other pages, over Main)
	local behind = if page == "Logo" then self:_logoBehind() else "Main"
	for _, name in PAGES do
		f[name].Visible = name == page or (page == "Logo" and name == behind) or (modal and name == "Main" and behind ~= "Start")
	end
	-- (a sheet takes the three columns' place in the home, board 130r; its dock tab stands raised)
	local home = f.Main.Container
	local sheetOpen = table.find(SHEETS, page) ~= nil
	for _, name in { "Log", "Agency" } do
		home[name].Visible = not sheetOpen
		home[name .. "Shadow"].Visible = not sheetOpen
	end
	local open = self:_menuOf(page)
	for i, id in self:_pins() do
		local b = home.Dock["Quick" .. i]
		b.Position = UDim2.fromOffset(b.Position.X.Offset, if id == open then 31 else 36) -- (centre-anchored; its shadow stays put)
	end
	-- (the start and the Picker use the screen's own title and close; the rest have their own)
	local setup = page == "Start" or page == "Picker" or behind == "Start"
	f.Steps.Visible = self._onboarding and setup
	for _, name in { "Title", "Sub", "Close", "CloseShadow" } do
		f[name].Visible = setup
	end
	if (page == "Main" or modal) and behind ~= "Start" then
		self:_paintMain()
	end
	if page == "Start" then
		f.Title.Text = "Start your agency"
		f.Sub.Text = "Starlight Ent. · takes about 5 minutes"
		self:_paintStart()
	elseif page == "Idols" then
		self:_paintIdols()
	elseif page == "Activities" then
		self:_paintActivities()
	elseif page == "Rooms" then
		self:_paintRooms()
	elseif page == "Room" then
		self:_paintRoom()
	elseif page == "Idol" then
		self:_paintIdol()
	elseif page == "Debut" then
		self:_paintDebut()
	elseif page == "Agency" then
		self:_paintAgency()
	elseif page == "Group" then
		self:_paintGroup()
	elseif page == "Discography" then
		self:_paintDiscography()
	elseif page == "Goals" then
		self:_paintGoals()
	elseif page == "Menu" then
		self:_paintMenu()
	elseif page == "Logo" then
		if behind == "Debut" then
			self:_paintDebut()
		end
		self:_paintLogo()
	end
	-- (a card waiting shows over whatever's open, except the start)
	self:_paintCard()
end

function AgencyController:_steps(current: number)
	for i = 1, 4 do
		local step = self._frame.Steps["Step" .. i]
		local done, on = i < current, i == current
		step.Dot.BackgroundColor3 = if done then MINT elseif on then YELLOW else NIGHT
		step.Dot.Label.Text = if done then "✓" else tostring(i)
		step.Dot.Label.TextColor3 = if done or on then INK else CREAM
		step.Label.TextTransparency = if done or on then 0 else 0.45
	end
	local rows = self._frame.Start.Jae
	for i = 1, 4 do
		rows["Row" .. i].BackgroundColor3 = if i == current then MINT else CREAM
	end
end

function AgencyController:_fire(packet: any)
	if self._busy then
		return false
	end
	self._busy = true
	AgencyRemote:Fire(packet)
	return true
end

function AgencyController:_refuse(target: Instance?, why: string)
	Sounds.Play("Wrong")
	if target then
		Juice.Shake(target)
	end
	Notify.Toast(why)
end

-- [[ Start ]]

function AgencyController:_paintStart()
	local form = self._frame.Start.Form
	self:_steps(1)
	local name = trim(form.NameBox.Text)
	LogoRenderer.Paint(form.Preview.Logo, self._startLogo or AgencyLogo.Default(name))
	for i = 1, 4 do
		form.Ideas["Idea" .. i].Label.Text = IDEAS[(self._ideas * 4 + i - 1) % #IDEAS + 1]
	end
end

-- the start's NEXT: a name that fits, then its logo (the Logo page's SAVE founds the agency)
function AgencyController:_found()
	local name = trim(self._frame.Start.Form.NameBox.Text)
	local length = utf8.len(name) or #name
	if length < Constants.NAME_LENGTH[1] or length > Constants.NAME_LENGTH[2] then
		return self:_refuse(self._frame.Start.Form.NameBox, `Names are {Constants.NAME_LENGTH[1]}–{Constants.NAME_LENGTH[2]} letters`)
	end
	self:_openLogo("Found")
end

-- [[ Picker ]]

-- whose people are signed already: person key → label
function AgencyController:_taken(): { [string]: string }
	local out = {}
	local function add(id: string?, label: string)
		local card = id and Albums.Card(id)
		if card then
			out[AgencyStats.PersonKey(card)] = label
		end
	end
	add(ceo(), "CEO")
	for _, id in roster() do
		add(id, "SIGNED")
	end
	return out
end

function AgencyController:_candidates(): { any }
	local role = self._role or "Idol"
	local taken = self:_taken()
	local search = string.lower(trim(self._frame.Picker.Grid.Search.Text))
	local biasArtist = Albums.BiasParts(bias())
	local filter = self._filter
	local out = {}
	for id, copies in cards() do
		if copies <= 0 then
			continue
		end
		local card = Albums.Card(id)
		if not card then
			continue
		end
		if search ~= "" and not string.find(string.lower(card.Member.Name), search, 1, true) and not string.find(string.lower(card.Album.Artist), search, 1, true) then
			continue
		end
		local isBias = card.Album.Artist == biasArtist
		if filter == "Spares" and copies < 2 then
			continue
		elseif filter == "Bias" and not isBias then
			continue
		end
		local s = AgencyStats.Stats(id, copies, bias(), trainOf(id)) :: AgencyStats.Stats
		local score = s.Power
		if filter == "Suggested" and role ~= "CEO" then
			-- idols: spares and your bias group first
			score += (if copies >= 2 then 1000 else 0) + (if isBias then 500 else 0)
		end
		table.insert(out, { Id = id, Copies = copies, Stats = s, Score = score, Taken = taken[AgencyStats.PersonKey(card)] })
	end
	table.sort(out, function(a, b)
		if (a.Taken ~= nil) ~= (b.Taken ~= nil) then
			return a.Taken == nil
		end
		if filter == "All" then
			if a.Stats.Power ~= b.Stats.Power then
				return a.Stats.Power > b.Stats.Power
			end
		elseif a.Score ~= b.Score then
			return a.Score > b.Score
		end
		return a.Id < b.Id
	end)
	-- one card per person (the best one) unless you're looking at All
	if filter ~= "All" then
		local seen, kept = {}, {}
		for _, e in out do
			local key = AgencyStats.PersonKey(Albums.Card(e.Id) :: any)
			if not seen[key] then
				seen[key] = true
				table.insert(kept, e)
			end
		end
		out = kept
	end
	return out
end

function AgencyController:_openPicker(role: string)
	self._role = role
	self._filter = "Suggested"
	self._frame.Picker.Grid.Search.Text = ""
	local f = self._frame
	self:_show("Picker")
	if role == "CEO" then
		f.Title.Text = "Pick your CEO"
		f.Sub.Text = "Their best stat becomes your Vision · the card stays in your binder"
	else
		local cap = Constants.RANKS[rankIndex()].Roster
		f.Title.Text = "Sign an idol"
		f.Sub.Text = `Roster {#roster()} of {cap} · the card stays in your binder, pinned or not`
	end
	if self._onboarding then
		self:_steps(if role == "CEO" then 2 else 3)
	end
	f.Picker.Detail.Action.Label.Text = if role == "CEO" then "SIGN AS CEO" else "SIGN"
	self:_refreshPicker(true)
end

function AgencyController:_refreshPicker(reset: boolean?)
	local grid = self._frame.Picker.Grid
	for _, name in FILTERS do
		grid.Filters[name].BackgroundColor3 = if name == self._filter then YELLOW else CREAM
	end
	self._list = self:_candidates()
	local ids = {}
	for _, e in self._list do
		table.insert(ids, e.Id)
	end
	if reset or not self._pick or not table.find(ids, self._pick) then
		self._pick = nil
		for _, e in self._list do
			if not e.Taken then
				self._pick = e.Id
				break
			end
		end
	end
	grid.Empty.Visible = #self._list == 0
	self._grid:SetItems(self._list)
	if reset then
		grid.Scroll.CanvasPosition = Vector2.zero
	end
	self:_paintDetail(self._frame.Picker.Detail, self._pick)
end

function AgencyController:_fillItem(item: any, e: any, index: number)
	item:SetAttribute("Card", e.Id)
	Photocard.Paint(item.Card, e.Id, e.Copies)
	local card = Albums.Card(e.Id) :: any
	item.Line.Text = `{card.Rarity.Name} · x{e.Copies}`
	item.Power.Text = `★ {e.Stats.Power}`
	item.Ring.Visible = e.Id == self._pick
	local best = index <= 2 and not e.Taken and self._filter == "Suggested"
	item.Badge.Visible = e.Taken ~= nil or best
	item.Badge.BackgroundColor3 = if e.Taken then YELLOW else MINT
	item.Badge.Label.Text = e.Taken or "BEST"
	item.Line.TextTransparency = if e.Taken then 0.5 else 0
	item.Power.TextTransparency = if e.Taken then 0.5 else 0
end

function AgencyController:_sign()
	local id, role = self._pick, self._role
	if not id or not role then
		return self:_refuse(nil, "Pick a card")
	end
	local card = Albums.Card(id)
	if card and self:_taken()[AgencyStats.PersonKey(card)] then
		return self:_refuse(self._frame.Picker.Detail.Action, `{card.Member.Name} is signed already`)
	end
	self:_fire({ Action = "Sign", Role = role, Card = id })
end

function AgencyController:_paintDetail(d: any, id: string?)
	local card = id and Albums.Card(id)
	local s = statsOf(id)
	d.Card.Visible = card ~= nil
	if not card or not s then
		d.Who.Text = "Nobody yet"
		d.Sub.Text = ""
		d.Power.Visible = false
		d.Cap.Visible = false
		d.Note.Text = ""
		for _, stat in Constants.STATS do
			d.Stats[stat].Bar.Fill.Size = UDim2.fromScale(0, 1)
			d.Stats[stat].Value.Text = "–"
		end
		d.Trained.Bar.Fill.Size = UDim2.fromScale(0, 1)
		d.Trained.Label.Text = ""
		for i = 1, 6 do
			d.Diary["Line" .. i].Text = ""
		end
		return
	end
	local copies = cards()[id :: string] or 0
	Photocard.Paint(d.Card, id, copies)
	d.Who.Text = card.Member.Name
	d.Sub.Text = `{card.Album.Artist} · {card.Rarity.Name} · {copies} cop{if copies == 1 then "y" else "ies"}`
	d.Power.Visible = true
	d.Cap.Visible = true
	d.Power.Label.Text = `★ {s.Power}`
	d.Cap.Label.Text = `CAP +{s.Cap}`
	local top = 1
	for _, stat in Constants.STATS do
		top = math.max(top, (s :: any)[stat])
	end
	for _, stat in Constants.STATS do
		local v = (s :: any)[stat]
		d.Stats[stat].Bar.Fill.Size = UDim2.fromScale(math.clamp(v / math.max(top, 60), 0, 1), 1)
		d.Stats[stat].Value.Text = tostring(v)
	end
	local need = math.ceil(s.Cap * Constants.DEBUT_SHARE)
	d.Trained.Bar.Fill.Size = UDim2.fromScale(math.clamp(s.Trained / s.Cap, 0, 1), 1)
	d.Trained.Label.Text = `Trained {s.Trained} / {s.Cap} cap · debut at {need}`
	if self._role == "CEO" then
		local stat, bonus = AgencyStats.Vision(s)
		d.Note.Text = `Vision: {stat} · +{percent(bonus)} on {stat} events · +{percent(AgencyStats.FansMult(s) - 1)} Fans`
	else
		d.Note.Text = `Debuts at {need} trained points. Spare copies make great idols.`
	end
	local diary = AgencyStats.DecodeDiary(get(agency().Diary, {})[id :: string])
	for i = 1, 6 do
		local e = diary[#diary - i + 1]
		if e then
			local when, what = diaryEntry(e)
			d.Diary["Line" .. i].Text = `<b>{when}</b> · {what}`
		else
			d.Diary["Line" .. i].Text = if i == 1 then "<i>The diary fills in as they work</i>" else ""
		end
	end
end

-- [[ Main ]]

-- the idols not in any room (and not out): they won't improve
local function idle(): { string }
	local out = {}
	for _, id in roster() do
		if not AgencySim.RoomOf(rooms(), id) and idolOf(id).Out == 0 then
			table.insert(out, id)
		end
	end
	return out
end

-- the idols free for an activity this week (not out, not booked)
local function freeIdols(): { string }
	local busy = {}
	for _, e in plan() do
		for _, id in e.Ids do
			busy[id] = true
		end
	end
	local out = {}
	for _, id in roster() do
		if not busy[id] and idolOf(id).Out == 0 then
			table.insert(out, id)
		end
	end
	return out
end

-- an idol's best stat
local function bestStat(id: string): string
	local s = statsOf(id)
	local best, top = "Dance", -1
	for _, stat in Constants.STATS do
		local v = s and (s :: any)[stat] or 0
		if v > top then
			best, top = stat, v
		end
	end
	return best
end

-- an idol's trained points, and the points they debut at
local function trainedOf(id: string): number
	local total = 0
	for _, n in AgencyStats.DecodeTrain(trainOf(id)) do
		total += n
	end
	return total
end

local function debutNeed(id: string): number
	local card = Albums.Card(id)
	return if card then math.ceil(AgencyStats.Cap(card) * Constants.DEBUT_SHARE) else 1
end

-- the goal chain's view of the agency (Library/AgencyGoals State)
local function goalState(): AgencyGoals.State
	local ids = roster()
	local placed, ready = 0, 0
	for _, id in ids do
		if AgencySim.RoomOf(rooms(), id) then
			placed += 1
		end
		local _, ok = readyOf(id)
		if ok then
			ready += 1
		end
	end
	local unlocked = 0
	for _, text in rooms() do
		if AgencySim.Room(text) then
			unlocked += 1
		end
	end
	return { Roster = #ids, Placed = placed, Ready = ready, Group = get(agency().Group.Name, "") ~= "", Peak = get(agency().FansPeak, 0), Rooms = unlocked }
end

-- text from the log or a name, safe inside RichText
local function escape(s: string): string
	return (string.gsub(string.gsub(string.gsub(s, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function names(ids: { string }): string
	local list = {}
	for _, id in ids do
		table.insert(list, escape(nameOf(id)))
	end
	if #list <= 1 then
		return list[1] or ""
	end
	return `{table.concat(list, ", ", 1, #list - 1)} and {list[#list]}`
end

local function plural(n: number, one: string, many: string?): string
	return `{n} {if n == 1 then one else many or (one .. "s")}`
end

-- the weeks until the next payday (every PAY_EVERY weeks, on the NEXT WEEK into week 4, 8, …)
local function paydayIn(week: number): number
	return Constants.PAY_EVERY - week % Constants.PAY_EVERY
end

-- a feed pill's words ("+12 VOCAL", "−270 COINS")
local function pillText(e: any): string
	local n = math.abs(e.Delta)
	return `{if e.Delta < 0 then "−" else "+"}{if n >= 10000 then short(n) else commas(n)} {e.Label}`
end

-- a bar's fill to a share (0–1), sliding there
local function setFill(b: any, share: number, colour: Color3?)
	local fill = b.Fill
	if colour then
		fill.BackgroundColor3 = colour
	end
	local goal = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	if fill.Size ~= goal then
		TweenService:Create(fill, TWEEN, { Size = goal }):Play()
	end
end

-- a trainee's share of their debut mark (1 = ready)
local function markOf(id: string): number
	return trainedOf(id) / debutNeed(id)
end

-- the roster split: trainees (not in the group yet) and the group's idols
local function split(): ({ string }, { string })
	local group = members()
	local trainees, idols = {}, {}
	for _, id in roster() do
		table.insert(if table.find(group, id) then idols else trainees, id)
	end
	return trainees, idols
end

-- the room an idol trains in, said plainly ("Practice Room", "IDLE", "OUT 2 WK") and its colour
local function whereOf(id: string): (string, Color3)
	local t = idolOf(id)
	if t.Out > 0 then
		return `OUT {t.Out} WK`, RED
	end
	local at = AgencySim.RoomOf(rooms(), id)
	if at then
		return string.upper(AgencySim.RoomSpec(at).Name), C("E5F4E4")
	end
	return "IDLE", PINK
end

-- Jae's tip at the end of Your Story: the single most useful thing now, from a priority list:
-- no idols → idle idols → low Health → a card waiting → debut ready → unspent actions → NEXT WEEK.
-- { Text, Button?, Do?, Link?, LinkDo? }
function AgencyController:_advice(): any
	local ids = roster()
	if #ids == 0 then
		return {
			Text = "An agency needs trainees! Sign your first ones from your <b>binder</b>: the card stays yours.",
			Button = "SIGN FROM BINDER",
			Do = function()
				self:_openPicker("Idol")
			end,
		}
	end
	local free = idle()
	if #free > 0 then
		local spec = AgencySim.RoomSpec("Practice")
		local r = AgencySim.Room(rooms().Practice)
		local space = if r then AgencySim.Slots(spec, r.Level) - #r.Ids else 0
		if space > 0 then
			local put = table.move(free, 1, math.min(space, #free), 1, {})
			return {
				Text = `<b>{names(free)}</b> {if #free == 1 then "is" else "are"} sitting around. The <b>Practice Room</b> has space: they'd train every week on their own.`,
				Button = if #put == 1 then `PUT {string.upper(nameOf(put[1]))} IN PRACTICE` else `PUT {#put} IN PRACTICE`,
				Do = function()
					Sounds.Play("Click")
					self:_fire({ Action = "Assign", Room = "Practice", Cards = put })
				end,
				Link = "or open Rooms and choose yourself",
				LinkDo = function()
					self:_show("Rooms")
				end,
			}
		end
		return {
			Text = `<b>{names(free)}</b> {if #free == 1 then "has" else "have"} nothing to do and your rooms are full. Upgrade a room for more places, or unlock another.`,
			Button = "OPEN ROOMS",
			Do = function()
				self:_show("Rooms")
			end,
		}
	end
	local left = Constants.ACTIONS - #plan()
	local spare = freeIdols()
	for _, id in spare do
		local t = idolOf(id)
		if t.Health < 35 and left > 0 then
			local rest = AgencySim.Activity("Rest")
			return {
				Text = `<b>{escape(nameOf(id))}</b> is worn out ({math.floor(t.Health)} Health). Resting this week (+{rest.Health} Health) stops an injury later.`,
				Button = `REST {string.upper(nameOf(id))} · 1 ACTION`,
				Do = function()
					Sounds.Play("Click")
					self:_fire({ Action = "Plan", Kind = "Rest", Ids = { id } })
				end,
			}
		end
	end
	if #pending() > 0 then
		return {
			Text = "Something came up! Answer the card before the week can move on.",
			Button = "OPEN THE CARD",
			Do = function()
				self:_paintCard()
			end,
		}
	end
	local ready = #self:_ready()
	local grouped = get(agency().Group.Name, "") ~= ""
	if not grouped and ready >= Constants.GROUP.Min then
		return {
			Text = `<b>{ready} trainees are at their debut mark!</b> Pick the lineup, name the group and design its logo.`,
			Button = "DEBUT A GROUP",
			Do = function()
				self:_openDebut()
			end,
		}
	end
	if left > 0 and #spare > 0 then
		-- (the trainee furthest from their mark, else the idol with the lowest best stat)
		local pick, score = spare[1], math.huge
		for _, id in spare do
			local share = if table.find(members(), id) then 1 + (statsOf(id) and (statsOf(id) :: any)[bestStat(id)] or 0) / 1000 else markOf(id)
			if share < score then
				pick, score = id, share
			end
		end
		local stat = bestStat(pick)
		local train = AgencySim.Activity("Train")
		local need = if grouped then "" else ` Rooms already train everyone; <b>Train</b> is extra.`
		return {
			Text = `You have <b>{plural(left, "action")}</b> this week.{need} Train <b>{escape(nameOf(pick))}</b> for +{train.Points} {stat}?`,
			Button = `TRAIN {string.upper(nameOf(pick))} · 1 ACTION`,
			Do = function()
				Sounds.Play("Click")
				self:_fire({ Action = "Plan", Kind = "Train", Ids = { pick }, Arg = stat })
			end,
			Link = "or open Activities and choose yourself",
			LinkDo = function()
				self:_show("Activities")
			end,
		}
	end
	return { Text = "All set for this week. Press <b>NEXT WEEK</b> to see what happens." }
end

-- [[ Home (board 128r): top bar, Week Log / Agency, the dock and NEXT WEEK ]]

-- a log line's look, by tone: highlight, drama / injury, a gain, a milestone
local TONES = {
	Y = { Tint = C("FFF1B8"), Icon = "star" },
	B = { Tint = C("FFE3F0"), Icon = "bandage" },
	G = { Tint = C("E5F4E4"), Icon = "chart" },
	N = { Tint = C("DDF2FB"), Icon = "pin" },
}

-- the home's parts, by name (Main.Container)
function AgencyController:_home(): any
	return self._frame.Main.Container
end

function AgencyController:_paintMain()
	self:_paintTop()
	self:_paintLog()
	self:_paintAgencyPanel()
	self:_paintDock()
	self:_paintCard()
end

-- the top bar: logo, name, week, rank; Fans (and this week's gain), budget
function AgencyController:_paintTop()
	local top = self:_home().TopBar
	local a = agency()
	local week = get(a.Week, 1)
	local name = get(a.Name, "Your agency")
	LogoRenderer.Paint(top.LogoButton.Logo, savedLogo(get(a.Logo, ""), name, get(a.Colour, "")))
	top.Left.AgencyName.Text = string.upper(name)
	top.Left.Week.Label.Text = `WEEK {(week - 1) % 52 + 1} · YEAR {(week - 1) // 52 + 1}`
	top.Left.Rank.Label.Text = string.upper(Constants.RANKS[rankIndex()].Name)
	local fans = get(a.Fans, 0)
	top.Right.Fans.Value.Text = if fans >= 100000 then short(fans) else commas(fans)
	-- (the Fans the newest logged week brought, from its +N FANS pills)
	local gain, newest = 0, 0
	for _, l in AgencySim.Log(get(a.Log, "")) do
		if l.Week > newest then
			newest, gain = l.Week, 0
		end
		local _, tags = AgencySim.Pills(l.Text)
		for _, e in tags do
			if e.Label == "FANS" then
				gain += e.Delta
			end
		end
	end
	local delta = top.Right.Fans.Delta
	delta.Visible = gain ~= 0
	delta.Text = `{if gain > 0 then "▲ +" else "▼ −"}{commas(math.abs(gain))}`
	delta.TextColor3 = if gain > 0 then C("2E9A55") else C("C0392B")
	top.Right.Budget.Value.Text = commas(get(a.Budget, 0))
	self:_fitTop()
end

-- the name shrinks (24 down to 14) until the left group clears Fans/Budget; past that the rank
-- pill steps aside. Re-run after each paint, once the rows have laid out.
function AgencyController:_fitTop()
	local top = self:_home().TopBar
	local left, name, rank = top.Left, top.Left.AgencyName, top.Left.Rank
	name.TextSize = 24
	rank.Visible = true
	self._fitTopRun = (self._fitTopRun or 0) + 1
	local run = self._fitTopRun
	task.spawn(function()
		local function clash(): boolean
			local edge = 0
			for _, k in left:GetChildren() do
				if k:IsA("GuiObject") and k.Visible then
					edge = math.max(edge, k.AbsolutePosition.X + k.AbsoluteSize.X)
				end
			end
			return edge + 8 > top.Right.AbsolutePosition.X
		end
		task.wait()
		while run == self._fitTopRun and clash() do
			if name.TextSize > 14 then
				name.TextSize -= 2
			elseif rank.Visible then
				rank.Visible = false
			else
				break
			end
			task.wait()
		end
	end)
end

-- Week Log: the BitLife log, a chip per week, a tinted strip per line; Jae's tip last
function AgencyController:_paintLog()
	local log = self:_home().Log
	local list = log.List
	local a = agency()
	local week = get(a.Week, 1)
	log.Header.Year.Label.Text = `YEAR {(week - 1) // 52 + 1}`
	local byWeek, order = {}, {}
	for _, l in AgencySim.Log(get(a.Log, "")) do
		if not byWeek[l.Week] then
			byWeek[l.Week] = {}
			table.insert(order, l.Week)
		end
		table.insert(byWeek[l.Week], l)
	end
	table.sort(order)
	if not byWeek[1] then
		byWeek[1] = {}
		table.insert(order, 1, 1)
	end
	local items = {}
	for _, w in order do
		local lines = byWeek[w]
		local payday = false
		for _, l in lines do
			if string.find(l.Text, "^Payday") then
				payday = true
			end
		end
		table.insert(items, { Week = `WEEK {(w - 1) % 52 + 1}{if w > 52 then ` · YEAR {(w - 1) // 52 + 1}` else ""}{if w == 1 then " · DAY ONE" elseif payday then " · PAYDAY" else ""}` })
		if w == 1 then
			-- (the opening: where you are, and what everyone wants)
			table.insert(items, { Tone = "N", Text = `You rented a basement studio in Mapo with <b>{commas(Constants.START_BUDGET)} coins</b>.` })
			table.insert(items, { Tone = "Y", Text = `Your {plural(#roster(), "trainee")} all want the same thing: <b>to debut</b>. Rooms train them every week; your 3 actions do the rest.` })
		end
		for _, l in lines do
			local body, tags = AgencySim.Pills(l.Text)
			local extra = {}
			for _, e in tags do
				table.insert(extra, pillText(e))
			end
			local text = escape(body)
			if #extra > 0 then
				text ..= ` <b>{table.concat(extra, ", ")}</b>`
			end
			table.insert(items, { Tone = l.Tone, Text = text })
		end
	end

	local nWeeks = 0
	for _, it in items do
		if it.Week then
			nWeeks += 1
		end
	end
	local chips = self:_pool("LogWeek", list.WeekChip, nWeeks)
	local rows = self:_pool("LogEntry", list.Entry, #items - nWeeks)
	local wi, li = 0, 0
	for i, it in items do
		if it.Week then
			wi += 1
			chips[wi].LayoutOrder = i
			chips[wi].Label.Text = it.Week
		else
			li += 1
			local row = rows[li]
			local tone = TONES[it.Tone] or TONES.N
			row.LayoutOrder = i
			row.BackgroundColor3 = tone.Tint
			AgencyIcons.Set(row.Icon, tone.Icon)
			row.Text.Text = it.Text
		end
	end

	-- Jae
	local advice = self:_advice()
	self._doAdvice = advice
	local col = list.Jae.Column
	col.Speech.Text = advice.Text
	col.Act.Visible = advice.Button ~= nil
	col.Act.Action.Label.Text = advice.Button or ""
	col.Link.Visible = advice.LinkDo ~= nil
	col.Link.Label.Text = `<u>{advice.Link or ""}</u>`

	-- (to the bottom when something new arrives, as a chat does; it keeps to the bottom while the
	-- new rows settle their heights, see _logToBottom)
	local key = `{#items}:{week}`
	if key ~= self._feedKey then
		self._feedKey = key
		self._logStick = os.clock() + 1
		task.defer(function()
			self:_logToBottom()
		end)
	end
end

-- scrolls the Week Log to its newest line, never past the end
function AgencyController:_logToBottom()
	local list = self:_home().Log.List
	list.CanvasPosition = Vector2.new(0, math.max(0, list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y))
end

-- Agency: the meters (locked until the debut), this week's actions, the project
function AgencyController:_paintAgencyPanel()
	local ag = self:_home().Agency
	local a = agency()
	local gname = get(a.Group.Name, "")
	local grouped = gname ~= ""
	for _, key in { "Hype", "Rep", "Morale" } do
		local v = if grouped then get((a :: any)[key], 0) else 0
		ag[key].Value.Text = `{math.floor(v)}%`
		setFill(ag[key].Bar, v / 100)
	end
	ag.Locked.Visible = not grouped
	-- (the meters hide under the lock, so their labels never show through it)
	ag.Hype.Visible = grouped
	ag.Rep.Visible = grouped
	ag.Morale.Visible = grouped

	-- this week: a slot per action (✓ booked, ✕ takes it back; dashed: free, tap to book)
	local booked = plan()
	ag.ActionsTitle.Text = `THIS WEEK · {#booked} OF {Constants.ACTIONS} ACTIONS`
	local played = tonumber(get(a.Played, ""))
	local left = Constants.ACTIONS - #booked
	for i = 1, 3 do
		local slot = ag["Slot" .. i]
		local e = booked[i]
		slot.Visible = i <= Constants.ACTIONS
		slot.Drop.Visible = e ~= nil
		slot.BackgroundColor3 = if e then C("E5F4E4") else WHITE
		slot.UIStroke.Transparency = if e then 0 else 0.5
		local spec = e and AgencySim.Activity(e.Kind)
		slot.Play.Visible = spec ~= nil and spec.Play == true
		slot.Play.Label.Text = if played then percent(played) else "▶ PLAY"
		-- (the label stops short of PLAY and ✕)
		local w = slot.Size.X.Offset
		slot.Label.Size = UDim2.fromOffset(w - (if slot.Play.Visible then 120 else 52), 40)
		if e then
			local who = {}
			for _, id in e.Ids do
				table.insert(who, escape(nameOf(id)))
			end
			local kind = spec and spec.Name or e.Kind
			local parts = { string.upper(string.sub(kind, 1, 1)) .. string.lower(string.sub(kind, 2)) }
			if #who > 0 then
				table.insert(parts, table.concat(who, ", "))
			end
			if e.Kind == "Train" and e.Arg then
				table.insert(parts, e.Arg)
			end
			slot.Label.Text = `✓ {table.concat(parts, " · ")}`
			slot.Label.TextTransparency = 0
		else
			slot.Label.Text = if i == #booked + 1 then `+ {plural(left, "action")} left · tap to book` else "○ free"
			slot.Label.TextTransparency = 0.3
		end
	end

	-- the project: DEBUT PREP until the first group, then the comeback (a later update)
	local pj = ag.Project
	if not grouped then
		local need = Constants.GROUP.Min
		local ready = #self:_ready()
		pj.Title.Text = "DEBUT PREP"
		pj.BackgroundColor3 = C("FFE3F0")
		pj.Tag.Label.Text = `{math.min(ready, need)}/{need} READY`
		pj.Tag.BackgroundColor3 = if ready >= need then MINT else WHITE
		pj.Line.Text = if ready >= need then "Ready! Tap to debut your group" else `Get {need} trainees to their debut mark`
		pj.Bar.Visible = true
		setFill(pj.Bar, ready / need, if ready >= need then MINT else PINK)
		pj.Note.Text = "Rooms train them every week · Train adds more"
	else
		pj.Title.Text = "COMEBACK"
		pj.BackgroundColor3 = C("EDE7FF")
		pj.Tag.Label.Text = "SOON"
		pj.Tag.BackgroundColor3 = WHITE
		pj.Line.Text = `{gname} · comebacks come in a later update`
		pj.Bar.Visible = false
		pj.Note.Text = "Keep Hype up with Promote and shows"
	end
end

-- [[ The menu (board 131h): every page in PEOPLE / WORK / COMPANY; the player pins 3 to the dock ]]

-- the pinned MENU ids, in order (the pins being saved win over the saved ones)
function AgencyController:_pins(): { string }
	local out = {}
	for id in string.gmatch(self._pinsSaving or get(agency().Pins, Constants.PINS_DEFAULT), "[^,]+") do
		table.insert(out, id)
	end
	return out
end

-- the MENU page a page belongs to
function AgencyController:_menuOf(page: string): string?
	if page == "Agency" and self._agencyTab == "Money" then
		return "Money"
	end
	return MENU_OF[page]
end

-- a MENU page's card (Box, Title, Sub, Pin, Dot) and its entry in Constants.MENU
function AgencyController:_menuCard(id: string): (any, any)
	for _, m in Constants.MENU do
		if m.Id == id then
			return self._frame.Menu.Container[m.Section][id], m
		end
	end
	return nil, nil
end

-- each MENU page's line and its red count (the things that want you)
function AgencyController:_menuState(): { [string]: { Sub: string, Dot: number, Title: string? } }
	local a = agency()
	local gname = get(a.Group.Name, "")
	local cap = Constants.RANKS[rankIndex()].Roster
	local free = Constants.ACTIONS - #plan()
	local ready = #self:_ready()
	local idlers = #idle()
	local c, st, chapter = AgencyGoals.Current(get(a.Goal, 0))
	return {
		Roster = { Sub = `{#roster()} / {cap} idols`, Dot = 0 },
		Rooms = { Sub = if idlers > 0 then `{idlers} idle` else "Everyone's training", Dot = idlers },
		Debut = {
			Title = if gname == "" then "DEBUT" else "COMEBACK",
			Sub = if gname == "" then `{ready} at their debut mark` elseif ready > 0 then `{ready} can join {gname}` else "Comebacks come later",
			Dot = if gname == "" and ready >= Constants.GROUP.Min then 1 else 0,
		},
		Activities = { Sub = if free > 0 then `{plural(free, "action")} free` else "This week's booked", Dot = math.max(free, 0) },
		Group = { Title = if gname ~= "" then string.upper(gname) else "GROUP", Sub = if gname ~= "" then plural(#members(), "member") else "Debut a group first", Dot = 0 },
		Releases = { Sub = if gname ~= "" then "Every release so far" else "Debut a group first", Dot = 0 },
		Money = { Sub = `Budget {commas(get(a.Budget, 0))} · payday in {paydayIn(get(a.Week, 1))} wk`, Dot = 0 },
		Goals = { Sub = if chapter then `Goal {c} · step {st} of {#chapter.Steps}` else "Every goal done!", Dot = 0 },
		Agency = { Sub = `{Constants.RANKS[rankIndex()].Name} · rank and logo`, Dot = 0 },
	}
end

local function setDot(d: any, n: number)
	d.Visible = n > 0
	d.Label.Text = tostring(n)
end

function AgencyController:_paintMenu()
	local state = self:_menuState()
	local pins = self:_pins()
	for _, m in Constants.MENU do
		local card = self:_menuCard(m.Id)
		local st = state[m.Id]
		card.Title.Text = st.Title or m.Title
		card.Sub.Text = st.Sub
		setDot(card.Dot, st.Dot)
		local pinned = table.find(pins, m.Id) ~= nil
		card.Pin.BackgroundColor3 = if pinned then YELLOW else CREAM
		card.Pin.Icon.ImageTransparency = if pinned then 0 else 0.55
	end
end

-- opens a MENU page (from the menu or a quick button; target is what a refusal shakes)
function AgencyController:_openMenuPage(id: string, target: Instance)
	local grouped = get(agency().Group.Name, "") ~= ""
	if id == "Roster" then
		Sounds.Play("Click")
		if #roster() == 0 then
			return self:_openPicker("Idol")
		end
		self:_show("Idols")
	elseif id == "Rooms" or id == "Activities" or id == "Goals" then
		Sounds.Play("Click")
		self:_show(id)
	elseif id == "Debut" then
		-- (after the debut: trainees at their mark can still join; comebacks come later)
		if grouped and #self:_ready() == 0 then
			return self:_refuse(target, "Comebacks are coming in a later update")
		end
		self:_openDebut()
	elseif id == "Group" or id == "Releases" then
		if not grouped then
			return self:_refuse(target, "Debut a group first")
		end
		Sounds.Play("Click")
		self:_show(if id == "Group" then "Group" else "Discography")
	elseif id == "Money" or id == "Agency" then
		Sounds.Play("Click")
		self._agencyTab = if id == "Money" then "Money" else "Overview"
		self:_show("Agency")
	end
end

-- the dock: MENU, then the pinned pages (icon, name, red count)
function AgencyController:_paintDock()
	local d = self:_home().Dock
	local state = self:_menuState()
	local pins = self:_pins()
	for i = 1, Constants.PINS do
		local b = d["Quick" .. i]
		local id = pins[i]
		b.Visible = id ~= nil
		d["Quick" .. i .. "Shadow"].Visible = id ~= nil
		if id then
			local card, m = self:_menuCard(id)
			b.BackgroundColor3 = card.Box.BackgroundColor3
			AgencyIcons.Set(b.Icon, m.Icon)
			b.Label.Text = state[id].Title or m.Title
			setDot(b.Dot, state[id].Dot)
		end
	end

	-- NEXT WEEK: says what pressing it does
	local nw = self:_home().NextWeek
	local left = Constants.ACTIONS - #plan()
	local blocked = #pending() > 0
	nw.BackgroundColor3 = if blocked then SAND else YELLOW
	nw.Label.TextTransparency = if blocked then 0.45 else 0
	if blocked then
		nw.Sub.Text = "Answer the card first"
	elseif #roster() == 0 then
		nw.Sub.Text = "Sign trainees first, or skip ahead"
	elseif left > 0 then
		nw.Sub.Text = `{plural(left, "action")} left · {if left == 1 then "it'll" else "they'll"} be skipped`
	else
		nw.Sub.Text = "Ready to advance"
	end
end

-- [[ The sheets (boards 130e–130k) ]]

-- a sheet's header: its colour, title and line
local function header(sheet: any, colour: Color3, title: string, sub: string)
	local h = sheet.Panel.Header
	h.BackgroundColor3 = colour
	h.Square.BackgroundColor3 = colour
	h.Title.Text = title
	h.Sub.Text = sub
	-- (the title and line stop short of the header's tabs and tags, however wide they grow)
	task.defer(function()
		local scale = h.AbsoluteSize.X / h.Size.X.Offset
		local extra = if h.Extra.AbsoluteSize.X > 0 then h.Extra.AbsoluteSize.X / scale + 12 else 0
		local room = h.Extra.Position.X.Offset - extra - h.Title.Position.X.Offset
		h.Title.Size = UDim2.fromOffset(math.min(560, room), h.Title.Size.Y.Offset)
		h.Sub.Size = UDim2.fromOffset(math.min(600, room), h.Sub.Size.Y.Offset)
	end)
end

-- Idols: trainees (their DEBUT MARK) or the group's idols (their Health)
function AgencyController:_paintIdols()
	local sheet = self._frame.Idols
	local trainees, idols = split()
	local tab = self._idolsTab
	if tab == "Idols" and #idols == 0 then
		tab = "Trainees"
		self._idolsTab = tab
	end
	local cap = Constants.RANKS[rankIndex()].Roster
	local extra = sheet.Panel.Header.Extra
	extra.TabTrainees.Label.Text = `TRAINEES {#trainees}`
	extra.TabIdols.Label.Text = `IDOLS {#idols}`
	extra.TabTrainees.BackgroundColor3 = if tab == "Trainees" then CREAM else SAND
	extra.TabIdols.BackgroundColor3 = if tab == "Idols" then CREAM else SAND
	header(sheet, PINK, "IDOLS", if tab == "Trainees" then "DEBUT MARK fills as they train. 100% = ready." else `{get(agency().Group.Name, "Your group")}: keep their Health and Happiness up.`)
	local ids = if tab == "Trainees" then trainees else idols
	local body = sheet.Panel.Body
	local rows = self:_pool("IdolRow", body.List.Row, #ids, function(row)
		self._janitor:Add(row.Activated:Connect(function()
			local id = row:GetAttribute("Card")
			if type(id) == "string" then
				Sounds.Play("Click")
				self._idol = id
				self._release = nil
				self:_show("Idol")
			end
		end))
	end)
	for i, id in ids do
		local row, box = rows[i], rows[i].Box
		local t = idolOf(id)
		row.LayoutOrder = i
		row:SetAttribute("Card", id)
		Photocard.Paint(box.Card, id, cards()[id] or 0)
		box.Who.Text = string.upper(nameOf(id))
		local where, colour = whereOf(id)
		box.Where.Label.Text = where
		box.Where.BackgroundColor3 = colour
		box.Where.Label.TextColor3 = if colour == RED then CREAM else INK
		local stat = bestStat(id)
		local s = statsOf(id)
		local best = `Best: {stat} {s and (s :: any)[stat] or 0}`
		if tab == "Trainees" then
			local have, need = trainedOf(id), debutNeed(id)
			local share = have / need
			box.MarkLabel.Text = "DEBUT MARK"
			box.Value.Text = if share >= 1 then "READY ✓" else `{math.floor(share * 100)}%`
			setFill(box.Bar, share, if share >= 1 then MINT else YELLOW)
			box.Best.Text = `{best} · {math.min(have, need)} of {need} training points`
		else
			box.MarkLabel.Text = "HEALTH"
			box.Value.Text = `{math.floor(t.Health)}%`
			setFill(box.Bar, t.Health / 100, MINT)
			box.Best.Text = `{best} · Happy {math.floor(t.Happy)}`
		end
	end
	local sign = body.List.Sign
	sign.Visible = tab == "Trainees"
	local open = cap - #roster()
	sign.Box.Sub.Text = if open > 0 then `from your binder · {plural(open, "place")} free` else "your roster's full: rank up for more"
end

-- an idol's profile
function AgencyController:_paintIdol()
	local sheet = self._frame.Idol
	local ids = roster()
	if not self._idol or not table.find(ids, self._idol) then
		self._idol = ids[1]
	end
	local id = self._idol
	if not id then
		return self:_show("Idols")
	end
	local body = sheet.Panel.Body
	local card = Albums.Card(id) :: any
	local s = statsOf(id) :: AgencyStats.Stats
	local t = idolOf(id)
	local grouped = table.find(members(), id) ~= nil
	local stat = bestStat(id)
	header(sheet, PINK, string.upper(card.Member.Name), `{if grouped then `Idol in {get(agency().Group.Name, "")}` else "Trainee"} · best at {stat}`)
	Photocard.Paint(body.Photo, id, cards()[id] or 0)
	local where, colour = whereOf(id)
	body.Where.Label.Text = where
	body.Where.BackgroundColor3 = colour
	body.Where.Label.TextColor3 = if colour == RED then CREAM else INK
	body.Sub.Text = `{card.Album.Artist} · {card.Rarity.Name}`

	-- the debut mark: this trainee's own (the rail's READY TO DEBUT counts the agency's)
	if grouped then
		body.MarkTitle.Text = "POPULARITY"
		body.MarkValue.Text = `{math.floor(t.Pop)} / 100`
		setFill(body.Mark, t.Pop / 100, LILAC)
		body.MarkNote.Text = "Fan Meets, radio and variety shows make them better known."
	else
		local have, need = trainedOf(id), debutNeed(id)
		body.MarkTitle.Text = "DEBUT MARK"
		body.MarkValue.Text = `{math.min(have, need)} / {need}`
		setFill(body.Mark, have / need, if have >= need then MINT else YELLOW)
		local at = AgencySim.RoomOf(rooms(), id)
		local spec = at and AgencySim.RoomSpec(at)
		local r = at and AgencySim.Room(rooms()[at])
		local weekly = if spec and spec.Stat and r then ` The {spec.Name} adds +{math.floor(spec.Points * (Constants.LEVEL_XP[r.Level] or 1) + 0.5)} a week.` else " Put them in a room to train every week."
		body.MarkNote.Text = if have >= need then "<b>Ready to debut!</b> Open GROUPS to debut them." else `{need - have} more points to debut.{weekly}`
	end
	for _, name in Constants.STATS do
		local v = (s :: any)[name]
		local rw = body.Stats[name]
		setFill(rw.Bar, v / 100)
		rw.Value.Text = tostring(v)
	end
	setFill(body.Well.Health.Bar, t.Health / 100)
	body.Well.Health.Value.Text = tostring(math.floor(t.Health))
	setFill(body.Well.Happy.Bar, t.Happy / 100)
	body.Well.Happy.Value.Text = tostring(math.floor(t.Happy))
	local notes = {}
	if t.Out > 0 then
		table.insert(notes, `Out for {plural(t.Out, "more week")}: they can't work until then.`)
	elseif t.Health < 30 then
		table.insert(notes, "<b>Worn out:</b> REST them, or a week in the Dorm.")
	elseif t.Happy < Constants.LOW_HAPPY then
		table.insert(notes, "<b>Unhappy:</b> drama cards are more likely.")
	end
	body.Note.Text = table.concat(notes, " ")
	local left = Constants.ACTIONS - #plan()
	body.ActHint.Text = `TRAIN and REST each use 1 action ({left} left this week). Moving rooms is free.`
	body.Release.Label.Text = if self._release == id then "TAP AGAIN TO RELEASE" else "RELEASE CONTRACT"
end

-- the idol's REST: books it straight away
function AgencyController:_restIdol()
	local id = self._idol
	local b = self._frame.Idol.Panel.Body.Rest
	if not id then
		return
	end
	if #plan() >= Constants.ACTIONS then
		return self:_refuse(b, "No actions left this week: press NEXT WEEK")
	end
	if not table.find(freeIdols(), id) then
		return self:_refuse(b, `{nameOf(id)} already has something this week`)
	end
	Sounds.Play("Click")
	self:_fire({ Action = "Plan", Kind = "Rest", Ids = { id } })
end

-- [[ Activities (boards 130g, 130h): the list, then who goes (Who) ]]

-- (as Build.ACT_ROWS, Build.ACT_ICONS and Build.STAT_COLOURS)
local ACT_ROWS = 8
local STAT_COLOURS = { Vocal = BLUE, Dance = MINT, Visual = YELLOW, Charm = PINK }
local ACT_ICONS = { Train = "dumbbell", Rest = "moon", Promote = "megaphone", Radio = "radio", FanMeet = "heart", Interview = "mic", Variety = "tv", Rehearsal = "notes" }

function AgencyController:_tiles(): { any }
	local out = {}
	for _, a in Constants.ACTIVITIES do
		table.insert(out, a)
	end
	table.insert(out, { Key = "Rehearsal", Name = "REHEARSE", Colour = "FFF1B8", Line = "Play the dance minigame · uses no action", Minigame = true })
	return out
end

-- who an activity needs, for its tag ("1 IDOL", "UP TO 7")
local function whoTag(a: any): string
	if a.Minigame then
		return "PLAY ▶"
	elseif a.Who == "Idols" then
		return if a.Max == 2 then "1–2 IDOLS" else `UP TO {a.Max}`
	elseif a.Who == "Idol" then
		return "1 IDOL"
	end
	return "NO IDOL"
end

-- why an activity can't be booked yet, or nil
local function lockOf(a: any): string?
	if a.Debut and get(agency().Group.Name, "") == "" then
		return "AFTER DEBUT"
	elseif a.Room and not AgencySim.Room(rooms()[a.Room]) then
		return string.upper(AgencySim.RoomSpec(a.Room).Name)
	end
	return nil
end

function AgencyController:_paintActivities()
	local sheet = self._frame.Activities
	local body = sheet.Panel.Body
	local left = Constants.ACTIONS - #plan()
	local extra = sheet.Panel.Header.Extra
	extra.Left.Text = `{left} LEFT`
	for i = 1, 3 do
		extra.Dots["Dot" .. i].Visible = i <= Constants.ACTIONS
		extra.Dots["Dot" .. i].BackgroundColor3 = if i <= left then YELLOW else SAND
	end
	body.List.Visible = not self._who
	body.Who.Visible = self._who
	if self._who then
		return self:_paintWho()
	end
	header(sheet, BLUE, "ACTIVITIES", "Each one uses 1 action. It happens when you press NEXT WEEK.")
	local tiles = self:_tiles()
	for i = 1, ACT_ROWS do
		local row = body.List["Row" .. i]
		local a = tiles[i]
		row.Visible = a ~= nil
		if not a then
			continue
		end
		local box = row.Box
		row:SetAttribute("Key", a.Key)
		box.Box.BackgroundColor3 = C(a.Colour)
		AgencyIcons.Set(box.Box.Icon, ACT_ICONS[a.Key] or "star")
		box.Title.Text = a.Name
		box.Line.Text = a.Line or ""
		local lock = lockOf(a)
		box.Who.Visible = lock == nil
		box.Who.Label.Text = whoTag(a)
		box.Who.BackgroundColor3 = if a.Minigame then YELLOW else WHITE
		box.Chevron.Visible = lock == nil
		box.Lock.Visible = lock ~= nil
		box.Lock.Label.Text = lock or ""
		box.Fade.Visible = lock ~= nil
	end
end

-- step 2: who goes, Train's skill, BOOK
function AgencyController:_paintWho()
	local sheet = self._frame.Activities
	local w = sheet.Panel.Body.Who
	local a = AgencySim.Activity(self._act)
	if not a then
		self._who = false
		return self:_paintActivities()
	end
	local train = a.Key == "Train"
	header(sheet, C(a.Colour), a.Name, `{a.Line} · uses 1 action`)
	local free = freeIdols()
	-- (picks no longer free drop out)
	for i = #self._actIds, 1, -1 do
		if not table.find(free, self._actIds[i]) then
			table.remove(self._actIds, i)
		end
	end
	local max = if a.Who == "Idol" then 1 elseif a.Who == "Idols" then a.Max else 0
	w.PickTitle.Text = if max == 0 then "NO IDOL NEEDED" elseif train then "1 · WHO TRAINS?" elseif max == 1 then "WHO GOES?" else `WHO GOES? UP TO {max}`
	w.PickNote.Text = if max == 0 then "" elseif max == 1 then "Pick 1" else `{#self._actIds} of {max} picked`
	w.Idols.Visible = max > 0 and #free > 0
	w.NoIdols.Visible = max > 0 and #free == 0
	local stat = if train then self._actStat else a.Stat
	local rows = self:_pool("WhoRow", w.Idols.Row, if max > 0 then #free else 0, function(row)
		self._janitor:Add(row.Activated:Connect(function()
			local id = row:GetAttribute("Card")
			if type(id) ~= "string" then
				return
			end
			Sounds.Play("Click")
			local spec = AgencySim.Activity(self._act)
			local cap = if spec.Who == "Idol" then 1 else spec.Max
			local at = table.find(self._actIds, id)
			if at then
				table.remove(self._actIds, at)
			elseif cap == 1 then
				self._actIds = { id }
			elseif #self._actIds < cap then
				table.insert(self._actIds, id)
			else
				return self:_refuse(row, `Up to {cap}`)
			end
			self:_paintWho()
		end))
	end)
	for i, id in free do
		local row = rows[i]
		if not row or max == 0 then
			break
		end
		local box = row.Box
		local t = idolOf(id)
		local s = statsOf(id)
		row.LayoutOrder = i
		row:SetAttribute("Card", id)
		Photocard.Paint(box.Card, id, cards()[id] or 0)
		box.Who.Text = string.upper(nameOf(id))
		local parts = { `Health {math.floor(t.Health)}` }
		if stat and s then
			table.insert(parts, `{stat} {(s :: any)[stat]}`)
		end
		if t.Health < 35 then
			table.insert(parts, "<b>tired, Rest instead?</b>")
		elseif train and not table.find(members(), id) then
			table.insert(parts, `debut mark {math.floor(math.min(1, markOf(id)) * 100)}%`)
		end
		box.Line.Text = table.concat(parts, " · ")
		local on = table.find(self._actIds, id) ~= nil
		box.BackgroundColor3 = if on then C("E5F4E4") else WHITE
		box.Mark.BackgroundColor3 = if on then MINT else WHITE
		box.Mark.Label.Text = if on then "✓" else ""
	end
	w.StatTitle.Visible = train
	w.Stats.Visible = train
	for _, name in Constants.STATS do
		w.Stats[name].BackgroundColor3 = if name == self._actStat then STAT_COLOURS[name] else CREAM
	end
	local notes = {}
	if a.Card then
		table.insert(notes, `{percent(a.Card)} chance something goes wrong.`)
	end
	if a.Play then
		table.insert(notes, `Play the Fan Meet from Your Story for a better score (else {percent(Constants.AUTO_PLAY)}).`)
	end
	if a.Cost then
		table.insert(notes, `Costs {commas(a.Cost)} coins.`)
	end
	w.Note.Text = table.concat(notes, " ")
	local left = Constants.ACTIONS - #plan()
	local picked = {}
	for _, id in self._actIds do
		table.insert(picked, string.upper(nameOf(id)))
	end
	local label = if train and #picked > 0 then `BOOK · {picked[1]} TRAINS {string.upper(self._actStat)} +{a.Points}`
		elseif #picked > 0 then `BOOK · {table.concat(picked, ", ")}`
		else `BOOK {a.Name}`
	w.Book.Label.Text = if left <= 0 then "NO ACTIONS LEFT" else label
	w.Book.BackgroundColor3 = if left > 0 and (max == 0 or #picked > 0) then YELLOW else SAND
end

function AgencyController:_tapTile(key: string)
	local tile
	for _, t in self:_tiles() do
		if t.Key == key then
			tile = t
		end
	end
	if not tile then
		return
	end
	if tile.Minigame then
		Sounds.Play("Click")
		self._interface:Open("AgencyEvent", { Event = "Rehearsal", Back = "Agency" })
		return
	end
	local lock = lockOf(tile)
	if lock then
		return self:_refuse(nil, if lock == "AFTER DEBUT" then `{tile.Name} opens after your first debut` else `Unlock the {AgencySim.RoomSpec(tile.Room).Name} first`)
	end
	Sounds.Play("Click")
	self:_openWho(key, nil)
end

-- opens step 2 for an activity (from the list, or an idol's TRAIN with them picked)
function AgencyController:_openWho(key: string, ids: { string }?)
	if self._act ~= key or ids then
		self._actIds = ids or {}
	end
	self._act = key
	self._who = true
	if self._page == "Activities" then
		self:_paintActivities()
	else
		self._whoBack = self._page
		self:_show("Activities")
	end
end

function AgencyController:_closeWho()
	self._who = false
	self._actIds = {}
	local back = self._whoBack
	self._whoBack = nil
	if back then
		self:_show(back)
	else
		self:_paintActivities()
	end
end

function AgencyController:_book()
	local a = AgencySim.Activity(self._act)
	local w = self._frame.Activities.Panel.Body.Who
	if not a then
		return
	end
	if #plan() >= Constants.ACTIONS then
		return self:_refuse(w.Book, "No actions left this week: press NEXT WEEK")
	end
	local lock = lockOf(a)
	if lock then
		return self:_refuse(w.Book, if lock == "AFTER DEBUT" then "That opens after your first debut" else "Unlock its room first")
	end
	if a.Who and #self._actIds == 0 then
		return self:_refuse(w.Idols, "Pick who goes")
	end
	if a.Cost and get(agency().Budget, 0) < a.Cost then
		return self:_refuse(w.Book, "Not enough budget")
	end
	self:_fire({ Action = "Plan", Kind = a.Key, Ids = if a.Who then self._actIds else {}, Arg = if a.Key == "Train" then self._actStat else nil })
end

-- [[ Rooms (board 130i) ]]

local ROOM_ICONS = { Practice = "shoe", Vocal = "mic", Dorm = "bed", Photo = "camera", Variety = "tv", Physio = "medkit", PR = "news", FanHall = "heart", Concert = "stage" }

-- a room's weekly effect in plain words
local function weekly(spec: any, level: number): string
	if spec.Stat then
		return `+{math.floor(spec.Points * (Constants.LEVEL_XP[level] or 1) + 0.5)} {spec.Stat} a week each`
	end
	return spec.Line
end

function AgencyController:_paintRooms()
	local sheet = self._frame.Rooms
	local list = sheet.Panel.Body.List
	local rank = rankIndex()
	local owned = 0
	for i, spec in Constants.SIM_ROOMS do
		local row = list:FindFirstChild("Room" .. i)
		if not row then
			break
		end
		local box = row.Box
		local r = AgencySim.Room(rooms()[spec.Key])
		if r then
			owned += 1
		end
		row:SetAttribute("Key", spec.Key)
		box.Box.BackgroundColor3 = C(spec.Colour)
		AgencyIcons.Set(box.Box.Icon, ROOM_ICONS[spec.Key] or "door")
		box.Title.Text = if r then `{string.upper(spec.Name)} · LV {r.Level}` else string.upper(spec.Name)
		local slots = AgencySim.Slots(spec, if r then r.Level else 1)
		local places = if slots == 0 then "works on its own" elseif r then `{#r.Ids} of {slots} places` else `{plural(slots, "place")}`
		box.Line.Text = if r and #r.Ids == 0 and slots > 0 then `Empty: put someone in · {weekly(spec, r.Level)}` else `{weekly(spec, if r then r.Level else 1)} · {places}`
		box.Faces.Visible = r ~= nil and #r.Ids > 0
		for f = 1, 3 do
			local id = r and r.Ids[f]
			local slot = box.Faces["Slot" .. f]
			slot.Visible = id ~= nil
			if id then
				Photocard.Paint(slot, id, cards()[id] or 0)
			end
		end
		box.Faces.More.Visible = r ~= nil and #r.Ids > 3
		box.Faces.More.Text = if r then `+{#r.Ids - 3}` else ""
		local open = not r and rank >= spec.Rank and not spec.Soon
		local cost = r and AgencySim.UpgradeCost(spec, r.Level)
		box.Action.Visible = open or cost ~= nil
		box.Action.BackgroundColor3 = if open then YELLOW else CREAM
		box.Action.Label.Text = if open then (if spec.Price > 0 then `UNLOCK {short(spec.Price)}` else "UNLOCK") elseif cost then `UPGRADE {short(cost)}` else ""
		box.Action.Coin.Visible = (open and spec.Price > 0) or cost ~= nil
		local locked = not r and not open
		box.Lock.Visible = locked
		box.Fade.Visible = locked
		box.Lock.Label.Text = if spec.Soon then "LATER" else `{string.upper(Constants.RANKS[spec.Rank].Name)} RANK`
	end
	local extra = sheet.Panel.Header.Extra
	extra.Owned.Label.Text = `{owned} OF {#Constants.SIM_ROOMS} OWNED`
	local free = idle()
	extra.Idle.Visible = #free > 0
	extra.Idle.Label.Text = `{#free} IDLE`
	header(sheet, MINT, "ROOMS", "Rooms train idols every week on their own. No actions used.")
end

function AgencyController:_tapRoom(key: string, action: boolean)
	local spec = AgencySim.RoomSpec(key)
	local r = AgencySim.Room(rooms()[key])
	if r and action then
		local cost = AgencySim.UpgradeCost(spec, r.Level)
		if not cost then
			return self:_refuse(nil, "It's at the top level")
		elseif get(agency().Budget, 0) < cost then
			return self:_refuse(nil, `Not enough budget: the upgrade costs {commas(cost)}`)
		end
		return self:_fire({ Action = "Upgrade", Room = key })
	elseif r then
		Sounds.Play("Click")
		self._room = key
		self:_show("Room")
	elseif action then
		if get(agency().Budget, 0) < spec.Price then
			return self:_refuse(nil, `Not enough budget: the {spec.Name} costs {commas(spec.Price)}`)
		end
		self:_fire({ Action = "Unlock", Room = key })
	else
		self:_refuse(nil, if spec.Soon then `The {spec.Name} is coming later` elseif rankIndex() < spec.Rank then `The {spec.Name} opens at {Constants.RANKS[spec.Rank].Name} rank` else `Unlock the {spec.Name} first`)
	end
end

function AgencyController:_paintRoom()
	local sheet = self._frame.Room
	local p = sheet.Panel.Body
	local spec = AgencySim.RoomSpec(self._room)
	local r = AgencySim.Room(rooms()[self._room])
	if not spec or not r then
		return self:_show("Rooms")
	end
	header(sheet, C(spec.Colour), string.upper(spec.Name), `{weekly(spec, r.Level)} · automatic, no actions`)
	sheet.Panel.Header.Extra.Level.Label.Text = `LV {r.Level}`
	p.Effect.BackgroundColor3 = C(spec.Tint)
	p.Effect.Label.Text = `Every NEXT WEEK, everyone in here gets: {spec.Line}.`
	local slots = AgencySim.Slots(spec, r.Level)
	p.SlotsTitle.Text = if slots > 0 then `IN THIS ROOM · {#r.Ids} OF {slots}` else "NO PLACES · IT WORKS ON ITS OWN"
	local nextSlots = if r.Level < Constants.ROOM_LEVELS then AgencySim.Slots(spec, r.Level + 1) else slots
	for i = 1, 8 do
		local s = p.Slots["Slot" .. i]
		local id = r.Ids[i]
		local soon = i == slots + 1 and i <= nextSlots
		s.Visible = i <= slots or soon
		s.Card.Visible = id ~= nil
		s.Empty.Visible = id == nil
		s.Empty.Label.Text = if soon then `LV {r.Level + 1}` else "+"
		s.Drop.Visible = id ~= nil
		local st = id and statsOf(id)
		s.Caption.Text = if id and st and spec.Stat then `{nameOf(id)} · {(st :: any)[spec.Stat]}` elseif id then nameOf(id) else ""
		if id then
			Photocard.Paint(s.Card, id, cards()[id] or 0)
		end
	end
	local cost = AgencySim.UpgradeCost(spec, r.Level)
	p.Upgrade.Label.Text = if cost then `UPGRADE TO LV {r.Level + 1} · {commas(cost)}` else "TOP LEVEL"
	p.Upgrade.BackgroundColor3 = if cost then YELLOW else SAND
	p.Upgrade.Coin.Visible = cost ~= nil
	p.UpgradeNote.Text = if cost then `Level {r.Level + 1}: {plural(nextSlots, "place")}{if spec.Stat then `, {weekly(spec, r.Level + 1)}` else ""}.` else "This room is at its top level."

	-- who goes in: the roster, best at the room's stat first
	local key = spec.Stat
	local ids = {}
	for _, id in roster() do
		if not table.find(r.Ids, id) then
			table.insert(ids, id)
		end
	end
	table.sort(ids, function(x, y)
		local sx, sy = statsOf(x), statsOf(y)
		local vx = if key and sx then (sx :: any)[key] else idolOf(x).Health
		local vy = if key and sy then (sy :: any)[key] else idolOf(y).Health
		return vx > vy
	end)
	local a = p.Assign
	a.Sort.Label.Text = `SORT: {string.upper(key or "HEALTH")}`
	local rows = self:_pool("Assign", a.List.Row, if slots > 0 then #ids else 0, function(row)
		self._janitor:Add(row.Go.Activated:Connect(function()
			local id = row:GetAttribute("Card")
			if type(id) == "string" then
				self:_assign(id, row.Go)
			end
		end))
	end)
	local full = #r.Ids >= slots
	local work = spec.Health ~= nil and spec.Health < 0
	for i, id in ids do
		local row = rows[i]
		if not row or slots == 0 then
			break
		end
		local t = idolOf(id)
		local s = statsOf(id)
		local hurt = work and t.Out > 0
		row.LayoutOrder = i
		row:SetAttribute("Card", id)
		Photocard.Paint(row.Card, id, cards()[id] or 0)
		row.Body.BackgroundColor3 = if i == 1 and not hurt then C("FFF1B8") else WHITE
		row.Top.Who.Text = nameOf(id)
		local where, colour = whereOf(id)
		row.Top.Where.Label.Text = where
		row.Top.Where.BackgroundColor3 = colour
		row.Top.Where.Label.TextColor3 = if colour == RED then CREAM else INK
		local first = if key and s then `{string.upper(key)} {(s :: any)[key]} · ` else ""
		row.Stats.Text = `{first}HEALTH {math.floor(t.Health)}`
		row.Go.Visible = not hurt
		row.GoShadow.Visible = not hurt
		row.Note.Visible = hurt
		row.Fade.Visible = hurt
		row.Go.Label.Text = if full then "FULL" elseif AgencySim.RoomOf(rooms(), id) then "MOVE IN" else "PUT IN"
		row.Go.BackgroundColor3 = if full then SAND else YELLOW
	end
	a.Foot.Text = if work then "Training rooms cost a little Health each week: rest anyone below 30." elseif slots > 0 then "Rest rooms bring Health and Happiness back." else ""
end

function AgencyController:_assign(id: string, target: Instance)
	local spec = AgencySim.RoomSpec(self._room)
	local r = AgencySim.Room(rooms()[self._room])
	if not r or #r.Ids >= AgencySim.Slots(spec, r.Level) then
		return self:_refuse(target, "The room's full: upgrade it or take someone out")
	end
	Sounds.Play("Click")
	self:_fire({ Action = "Assign", Room = self._room, Card = id })
end

-- [[ Debut a group (board 130j): pick, then name, logo and showcase ]]

function AgencyController:_ready(): { string }
	local out = {}
	local list = members()
	for _, id in roster() do
		local _, ok = readyOf(id)
		if ok and not table.find(list, id) then
			table.insert(out, id)
		end
	end
	return out
end

-- an idol's line-up role: their best stat
local function roleOf(id: string): string
	return bestStat(id)
end

function AgencyController:_paintDebut()
	local sheet = self._frame.Debut
	local body = sheet.Panel.Body
	local gname = get(agency().Group.Name, "")
	local first = gname == ""
	local form = self._debutStep == "Form" and first
	header(sheet, LILAC, if first then "DEBUT A GROUP" else `JOIN {string.upper(gname)}`, if first then "Your first group: pick, name it, design its logo, then the showcase." else `Trainees at their debut mark can join {gname}.`)
	local picked = 0
	for _, on in self._debut do
		if on then
			picked += 1
		end
	end
	for i = 1, 4 do
		local step = body.Steps["Step" .. i]
		step.Visible = first or i == 1
		local at = if form then (if self._groupLogo then 4 elseif trim(body.Form.GroupBox.Text) ~= "" then 3 else 2) else 1
		step.BackgroundColor3 = if i < at then MINT elseif i == at then YELLOW else WHITE
	end
	body.Steps.Step1.Label.Text = if first then `1 · PICK {Constants.GROUP.Min}+ ({picked})` else `PICK · {picked} CHOSEN`
	body.Pick.Visible = not form
	body.Form.Visible = form

	if not form then
		local trainees = split()
		table.sort(trainees, function(x, y)
			return markOf(x) > markOf(y)
		end)
		local p = body.Pick
		p.Intro.Text = if first then `Pick who debuts together ({Constants.GROUP.Min}–{Constants.GROUP.Max}). Everyone must be at their debut mark.` else "Pick who joins. Everyone must be at their debut mark."
		local rows = self:_pool("DebutRow", p.List.Row, #trainees, function(row)
			self._janitor:Add(row.Activated:Connect(function()
				local id = row:GetAttribute("Card")
				if type(id) ~= "string" then
					return
				end
				local _, ok = readyOf(id)
				if not ok then
					return self:_refuse(row, `{nameOf(id)} isn't at their debut mark yet`)
				end
				Sounds.Play("Click")
				self._debut[id] = not self._debut[id] or nil
				self:_paintDebut()
			end))
		end)
		for i, id in trainees do
			local row, box = rows[i], rows[i].Box
			local share = markOf(id)
			local ready = share >= 1
			local on = self._debut[id] == true
			row.LayoutOrder = i
			row:SetAttribute("Card", id)
			Photocard.Paint(box.Card, id, cards()[id] or 0)
			box.Who.Text = string.upper(nameOf(id))
			box.MarkLabel.Text = `DEBUT MARK {math.floor(math.min(share, 1) * 100)}%`
			setFill(box.Bar, share, if ready then MINT else YELLOW)
			box.Tag.Label.Text = if ready then "READY" else `{debutNeed(id) - trainedOf(id)} TO GO`
			box.Tag.BackgroundColor3 = if ready then MINT else SAND
			box.Check.Visible = ready
			box.Check.BackgroundColor3 = if on then MINT else WHITE
			box.Check.Label.Text = if on then "✓" else ""
			box.BackgroundColor3 = if on then C("E5F4E4") else WHITE
			box.Fade.Visible = not ready
		end
		p.Empty.Visible = #trainees == 0
		p.Cost.Text = if first then `The showcase costs <b>{commas(Constants.DEBUT_COST)}</b> (you have {commas(get(agency().Budget, 0))}). You get +{Constants.DEBUT_HYPE} Hype and your first +{Constants.DEBUT_FANS} fans.` else "Joining is free."
		p.Next.Label.Text = if first then "NEXT: NAME IT" else `JOIN {string.upper(gname)}`
		p.Next.BackgroundColor3 = if (first and picked >= Constants.GROUP.Min) or (not first and picked > 0) then YELLOW else SAND
		return
	end

	local f = body.Form
	local lineup = {}
	for _, id in self:_ready() do
		if self._debut[id] then
			table.insert(lineup, id)
		end
	end
	local members = self:_pool("Lineup", f.Lineup.Member, #lineup)
	for i, id in lineup do
		local c = members[i]
		c.LayoutOrder = i
		Photocard.Paint(c.Card, id, cards()[id] or 0)
		c.Caption.Text = if i == 1 then "LEADER" else roleOf(id)
	end
	f.LineupTitle.Text = `LINE-UP · {#lineup} MEMBERS`
	local name = trim(f.GroupBox.Text)
	LogoRenderer.Paint(f.LogoBox.Logo, self._groupLogo or AgencyLogo.Default(if name ~= "" then name else "Group"))
	f.LogoBox.Label.Text = if self._groupLogo then "TAP TO EDIT THE LOGO" else "TAP TO DESIGN THE LOGO"
	f.Cost.Text = `The showcase costs <b>{commas(Constants.DEBUT_COST)}</b> (you have {commas(get(agency().Budget, 0))}). You get +{Constants.DEBUT_HYPE} Hype and your first +{Constants.DEBUT_FANS} fans.`
	f.Go.Label.Text = if name ~= "" then `DEBUT {string.upper(name)}!` else "DEBUT!"
end

function AgencyController:_openDebut()
	Sounds.Play("Click")
	self._debut = {}
	self._debutStep = "Pick"
	for _, id in self:_ready() do
		self._debut[id] = true
	end
	self:_show("Debut")
end

-- the pick's NEXT (a first group) or JOIN (the group you have)
function AgencyController:_debutNext()
	local list = {}
	for id, on in self._debut do
		if on then
			table.insert(list, id)
		end
	end
	local b = self._frame.Debut.Panel.Body.Pick.Next
	local first = get(agency().Group.Name, "") == ""
	if first then
		if #list < Constants.GROUP.Min then
			return self:_refuse(b, `A group needs {Constants.GROUP.Min} members at their debut mark: keep training!`)
		end
		Sounds.Play("Click")
		self._debutStep = "Form"
		return self:_paintDebut()
	end
	if #list == 0 then
		return self:_refuse(b, "Pick who joins")
	end
	self:_fire({ Action = "Debut", Members = list, Name = "", Fandom = "", Logo = "" })
end

function AgencyController:_goDebut()
	local list = {}
	for id, on in self._debut do
		if on then
			table.insert(list, id)
		end
	end
	local form = self._frame.Debut.Panel.Body.Form
	local name = trim(form.GroupBox.Text)
	if #list < Constants.GROUP.Min then
		return self:_refuse(form.Go, `A group needs {Constants.GROUP.Min} members`)
	elseif name == "" then
		return self:_refuse(form.GroupBox, "Name your group")
	elseif get(agency().Budget, 0) < Constants.DEBUT_COST then
		return self:_refuse(form.Go, `The showcase costs {commas(Constants.DEBUT_COST)} budget`)
	end
	self:_fire({ Action = "Debut", Members = list, Name = name, Fandom = trim(form.FandomBox.Text), Logo = AgencyLogo.Encode(self._groupLogo or AgencyLogo.Default(name)) })
end

-- [[ The agency (board 130k) ]]

function AgencyController:_paintAgency()
	local panel = self._frame.Agency.Panel
	for _, name in AGENCY_TABS do
		panel.Header.Extra["Tab" .. name].BackgroundColor3 = if name == self._agencyTab then CREAM else SAND
		panel.Body[name].Visible = name == self._agencyTab
	end
	panel.Header.Sub.Text = AGENCY_SUBS[self._agencyTab]
	if self._agencyTab == "Money" then
		return self:_paintMoney()
	elseif self._agencyTab == "Groups" then
		return self:_paintGroups()
	end
	local body = panel.Body.Overview
	local a = agency()
	local name = get(a.Name, "Your agency")
	LogoRenderer.Paint(body.LogoButton.Logo, savedLogo(get(a.Logo, ""), name, get(a.Colour, "")))
	body.AgencyName.Text = string.upper(name)
	local rank = rankIndex()
	body.Where.Text = `{Constants.RANKS[rank].Name} agency · Mapo`
	local c, s, chapter = AgencyGoals.Current(get(a.Goal, 0))
	body.GoalsRow.Box.Sub.Text = if chapter then `Goal {c} · step {s} of {#chapter.Steps}` else "Every goal done!"
	local gname = get(a.Group.Name, "")
	local group = body.GroupRow.Box
	group.Title.Text = if gname ~= "" then string.upper(gname) else "YOUR GROUP"
	group.Sub.Text = if gname ~= "" then `{plural(#members(), "member")} · its page` else "Debut a group first"
	body.DiaryRow.Box.Sub.Text = "Read back through Your Story"
	local money = body.MoneyRow.Box
	money.Sub.Text = `Budget {commas(get(a.Budget, 0))} · payday in {plural(paydayIn(get(a.Week, 1)), "week")}`
	local here, nextRank = Constants.RANKS[rank], Constants.RANKS[rank + 1]
	local peak = get(a.FansPeak, 0)
	body.RankFans.Text = if nextRank then `FANS {short(peak)} / {short(nextRank.Fans)}` else `FANS {short(peak)}`
	setFill(body.RankBar, if nextRank then (peak - here.Fans) / (nextRank.Fans - here.Fans) else 1)
	for i, rk in Constants.RANKS do
		local row = body:FindFirstChild("Rank" .. i)
		if not row then
			break
		end
		local opens = {}
		for _, spec in Constants.SIM_ROOMS do
			if spec.Rank == i and spec.Price > 0 and not spec.Soon then
				table.insert(opens, spec.Name)
			end
		end
		row.Fans.Text = short(rk.Fans)
		row.Line.Text = `{rk.Roster or "?"} idols{if #opens > 0 then ` · {table.concat(opens, ", ")}` else ""}`
		row.BackgroundColor3 = if i == rank then MINT elseif i < rank then C("E5F4E4") else WHITE
		row.BackgroundTransparency = if i > rank then 0.3 else 0
	end
end

-- [[ The Agency sheet's MONEY and GROUPS tabs (boards 130n, 130o), a group's page (130p) and its
-- releases (130q) ]]

-- the MONEY tab's chosen amount for INVEST or WITHDRAW (MAX: every coin, or all that can come out)
function AgencyController:_moneyAmount(action: string): number
	local a = agency()
	local budget = get(a.Budget, 0)
	local withdrawn = if get(a.WithdrawWeek, 0) == AgencySim.MoneyWeek() then get(a.Withdrawn, 0) else 0
	local can = AgencySim.Withdrawable(budget, get(a.Invested, 0), withdrawn)
	local coins = Currencies.Count(Players.LocalPlayer, "Coins")
	local pick = Constants.MONEY.AMOUNTS[self._amount]
	if action == "Invest" then
		return math.min(pick or coins, coins, Constants.MONEY.MAX_INVEST)
	end
	return math.min(pick or can, can)
end

function AgencyController:_paintMoney()
	local m = self._frame.Agency.Panel.Body.Money
	local a = agency()
	local money = Constants.MONEY
	local budget = get(a.Budget, 0)
	local week = get(a.Week, 1)
	local invested = get(a.Invested, 0)
	local withdrawn = if get(a.WithdrawWeek, 0) == AgencySim.MoneyWeek() then get(a.Withdrawn, 0) else 0
	local can = AgencySim.Withdrawable(budget, invested, withdrawn)
	local ledger = AgencySim.Ledger(get(a.Ledger, ""))
	local last = week - 1
	local net = 0
	for _, e in ledger do
		if e.Week == last then
			net += e.Delta
		end
	end
	local function signed(n: number): string
		return `{if n < 0 then "−" else "+"}{commas(math.abs(n))}`
	end
	m.Budget.Value.Text = commas(budget)
	m.Budget.Delta.Text = if last >= 1 then `{signed(net)} last week` else "Your first week"
	m.Budget.Coins.Text = `Your coins · {commas(Currencies.Count(Players.LocalPlayer, "Coins"))}`
	for i = 1, 4 do
		m["Amount" .. i].BackgroundColor3 = if i == self._amount then YELLOW else WHITE
	end
	m.Withdraw.BackgroundColor3 = if can > 0 then PINK else SAND
	m.Rule.Text = `Withdraw only profit above your {commas(Constants.START_BUDGET)} start and what you invested, minus a {math.floor(money.FEE * 100)}% fee, up to {commas(money.CAP)} a week.`
	local out = self:_moneyAmount("Withdraw")
	m.Status.Text = if can > 0 then `Withdraw {commas(out)} now → {commas(math.floor(out * (1 - money.FEE)))} coins`
		elseif withdrawn >= money.CAP then `This week's {commas(money.CAP)} is used up. More next week.`
		else `{commas(Constants.START_BUDGET + invested - budget)} short of profit to withdraw.`
	local inWeeks = paydayIn(week)
	local n = #roster()
	local pd = m.Payday.Box
	pd.Title.Text = `PAYDAY IN {inWeeks} WK`
	pd.Sub.Text = `Week {week + inWeeks} · {plural(n, "idol")} × {commas(Constants.SALARY)}`
	pd.Value.Label.Text = `−{commas(n * Constants.SALARY)}`
	m.Invested.Text = `Invested so far · {commas(invested)}`
	-- the last 5 weeks
	local history = AgencySim.History(get(a.History, ""))
	local top = 1
	for _, h in history do
		top = math.max(top, h.Budget)
	end
	for i = 1, money.HISTORY do
		local h = history[i]
		local bar = m.Chart["Bar" .. i]
		bar.Visible = h ~= nil
		m.Chart["Week" .. i].Text = if h then `WK {h.Week}` else ""
		if h then
			bar.Size = UDim2.fromOffset(60, 14 + math.floor(108 * h.Budget / top))
			bar.BackgroundColor3 = if i == #history then YELLOW else LILAC
			bar.Value.Text = short(h.Budget)
		end
	end
	-- the ledger: last week and this one so far, newest first
	m.LedgerTitle.Text = if last >= 1 then `WEEK {last} AND NOW` else "THIS WEEK"
	m.Net.Visible = last >= 1
	m.Net.Label.Text = `WK {last} NET {signed(net)}`
	m.Net.BackgroundColor3 = if net < 0 then C("FFC9C4") else MINT
	local recent = {}
	for i = #ledger, 1, -1 do
		if ledger[i].Week >= last then
			table.insert(recent, ledger[i])
		end
	end
	m.NoLedger.Visible = #recent == 0
	local rows = self:_pool("Ledger", m.Ledger.Entry, #recent)
	for i, e in recent do
		local r = rows[i]
		r.LayoutOrder = i
		r.Label.Text = `{if e.Week > last then "Now" else `Wk {e.Week}`} · {e.Label}`
		r.Value.Text = signed(e.Delta)
		r.Value.TextColor3 = if e.Delta < 0 then C("C23B2F") else C("2E8B57")
	end
end

-- a group's average Popularity (0–100)
local function groupPop(ids: { string }): number
	if #ids == 0 then
		return 0
	end
	local sum = 0
	for _, id in ids do
		sum += idolOf(id).Pop
	end
	return math.clamp(sum / #ids, 0, 100)
end

local function groupLogo(): AgencyLogo.Logo
	local g = agency().Group
	return savedLogo(get(g.Logo, ""), get(g.Name, "Group"), get(g.Colour, ""))
end

function AgencyController:_paintGroups()
	local g = self._frame.Agency.Panel.Body.Groups
	local a = agency()
	local gname = get(a.Group.Name, "")
	local has = gname ~= ""
	g.Group.Visible = has
	g.GroupShadow.Visible = has
	g.DebutCard.Visible = not has
	if not has then
		local ready = #self:_ready()
		g.DebutCard.Sub.Text = if ready > 0 then `{plural(ready, "trainee")} at their debut mark` else "Train trainees to their debut mark first"
		return
	end
	local card = g.Group
	local ids = members()
	LogoRenderer.Paint(card.LogoHolder.Logo, groupLogo())
	card.Title.Text = string.upper(gname)
	local fandom = get(a.Group.Fandom, "")
	card.Sub.Text = if fandom ~= "" then `Fandom · {string.upper(fandom)}` else "No fandom name yet"
	for i = 1, Constants.GROUP.Max do
		local pc = card.Members["Member" .. i]
		pc.Visible = ids[i] ~= nil
		if ids[i] then
			Photocard.Paint(pc, ids[i], cards()[ids[i]] or 0)
		end
	end
	setFill(card.Pop, groupPop(ids) / 100)
	card.Debut.Text = `Debuted week {get(a.Group.Day, 1)} · {#ids} of {Constants.GROUP.Max} members`
end

function AgencyController:_paintGroup()
	local p = self._frame.Group.Panel
	local a = agency()
	local gname = get(a.Group.Name, "")
	local ids = members()
	p.Header.Title.Text = string.upper(gname)
	p.Header.Sub.Text = `GROUP · {#ids} MEMBER{if #ids == 1 then "" else "S"}`
	local hero = p.Body.Hero
	LogoRenderer.Paint(hero.LogoHolder.Logo, groupLogo())
	hero.GroupName.Text = string.upper(gname)
	local fandom = get(a.Group.Fandom, "")
	hero.Fandom.Text = if fandom ~= "" then `Fandom · {string.upper(fandom)}` else "No fandom name yet"
	hero.Tags.Debut.Label.Text = `DEBUT WK {get(a.Group.Day, 1)}`
	for i = 1, Constants.GROUP.Max do
		local m = hero.Members["Member" .. i]
		m.Visible = ids[i] ~= nil
		if ids[i] then
			Photocard.Paint(m.Card, ids[i], cards()[ids[i]] or 0)
			m.Caption.Text = string.upper(nameOf(ids[i]))
		end
	end
	local meters = hero.Meters
	for key, v in { Pop = groupPop(ids), Hype = get(a.Hype, 0), Rep = get(a.Rep, 0), Morale = get(a.Morale, 0) } do
		meters[key].Value.Text = `{math.floor(v)}%`
		setFill(meters[key].Bar, v / 100)
	end
	local body = p.Body
	for _, key in { "Comeback", "Single", "Concert" } do
		local box = body[key].Box
		box.Tag.Visible = true
		box.Tag.Label.Text = "SOON"
		box.Fade.Visible = true
		box.Chevron.Visible = false
	end
	body.Releases.Box.Tag.Label.Text = "0"
	body.Identity.Box.Tag.Visible = false
	body.Lineup.Box.Tag.Label.Text = `{#ids} / {Constants.GROUP.Max}`
	body.Lineup.Box.Sub.Text = if #ids < Constants.GROUP.Max then "Add trainees at their debut mark" else "The lineup is full"
end

function AgencyController:_paintDiscography()
	local p = self._frame.Discography.Panel
	p.Header.Sub.Text = `{string.upper(get(agency().Group.Name, ""))} · 0 RELEASES`
	p.Body.Empty.Visible = true
end

-- [[ The Monthly Evaluation (board 130d), with payday ]]

function AgencyController:_paintEval()
	local r = self._eval
	local p = self._frame.Eval.Panel
	if not r then
		return
	end
	local list = r.Eval or {}
	p.Header.Week.Label.Text = `WEEK {(r.Week - 2) % 52 + 1}`
	local trainees = 0
	for _, e in list do
		if not e.Member then
			trainees += 1
		end
	end
	p.Intro.Text = if trainees > 0 then "Jae watched everyone perform. Here's how they did:" else "Jae checked in on the group. Here's how they're doing:"
	local rows = self:_pool("EvalRow", p.List.Row, #list)
	for i, e in list do
		local row, box = rows[i], rows[i].Box
		row.LayoutOrder = i
		Photocard.Paint(box.Card, e.Id, cards()[e.Id] or 0)
		box.Who.Text = string.upper(nameOf(e.Id))
		local verdict, vc
		if e.Member then
			verdict, vc = "IN THE GROUP", LILAC
		elseif e.Grade == "A" then
			verdict, vc = "READY TO DEBUT", MINT
		elseif e.Grade == "B" then
			verdict, vc = "ALMOST", WHITE
		else
			verdict, vc = "KEEP TRAINING", WHITE
		end
		box.Verdict.Label.Text = verdict
		box.Verdict.BackgroundColor3 = vc
		box.MarkLabel.Text = `{if e.Member then "WELLBEING" else "DEBUT MARK"} {math.floor(math.min(e.Mark, 1) * 100)}%`
		setFill(box.Bar, e.Mark, if e.Grade == "A" then MINT else YELLOW)
		box.Grade.Label.Text = e.Grade
		box.Grade.BackgroundColor3 = if e.Grade == "A" then MINT elseif e.Grade == "B" then BLUE else SAND
	end
	local n = #list
	p.Payday.Label.Text = `Payday: salaries for {n} {if n == 1 then "person" else "people"}`
	p.Payday.Value.Label.Text = `−{commas(r.Payday or 0)}`
end

-- [[ Goals (board 129n) ]]

-- (as Build.CHAPTER_W: a chapter box's width)
local CHAPTER_W = 374

function AgencyController:_paintGoals()
	local p = self._frame.Goals.Panel
	local a = agency()
	local state = goalState()
	local cur, s = AgencyGoals.Current(get(a.Goal, 0))
	cur = cur or #AgencyGoals.CHAPTERS + 1
	-- each chapter: done, now (its steps) or locked (its summary); a row is as tall as its tallest
	local heights = {}
	for c, chapter in AgencyGoals.CHAPTERS do
		local box = p["Chapter" .. c]
		local done, now = c < cur, c == cur
		box.Title.Text = `CHAPTER {c} · {chapter.Name}`
		box.BackgroundColor3 = if now then MINT elseif done then C("E5F4E4") else CREAM
		box.State.BackgroundColor3 = if now then YELLOW elseif done then MINT else WHITE
		box.State.Label.Text = if now then "NOW" elseif done then "✓ DONE" else "LOCKED"
		box.Title.TextTransparency = if now or done then 0 else 0.3
		box.Steps.Visible = now
		box.Summary.Visible = not now
		box.Summary.Text = chapter.Summary
		if now then
			for i = 1, 4 do
				local row = box.Steps["Step" .. i]
				local st = chapter.Steps[i]
				row.Visible = st ~= nil
				if st then
					local isDone, isNow = i < (s :: number), i == s
					row.BackgroundColor3 = if isDone then C("E5F4E4") elseif isNow then C("FFF1B8") else WHITE
					row.Icon.Text = if isDone then "✓" elseif isNow then "▶" else "○"
					local have, need = AgencyGoals.Counts(state, st.Key)
					row.Label.Text = if st.Key == "Ready" or string.find(st.Key, "^Fans") then `{st.Label} · {if need >= 1000 then short(have) else tostring(have)}/{if need >= 1000 then short(need) else tostring(need)}` else st.Label
					row.Reward.Text = if st.Soon then "soon" else st.Reward
				end
			end
		end
		heights[c] = if now then 42 + #chapter.Steps * 36 + 8 else 84
	end
	local y = 80
	for rowStart = 1, #AgencyGoals.CHAPTERS, 2 do
		local h = math.max(heights[rowStart], heights[rowStart + 1] or 0)
		for c = rowStart, math.min(rowStart + 1, #AgencyGoals.CHAPTERS) do
			local box = p["Chapter" .. c]
			box.Position = UDim2.fromOffset(22 + (c - rowStart) * (CHAPTER_W + 12), y)
			box.Size = UDim2.fromOffset(CHAPTER_W, h)
		end
		y += h + 12
	end
	-- what unlocks when: a mint dot once it's open
	local week = get(a.Week, 1)
	local reached = { true, week >= Constants.PAY_EVERY, state.Group, false, state.Peak >= 10000, state.Peak >= 50000 }
	for i = 1, #AgencyGoals.UNLOCKS do
		p.Unlocks.Rows["Row" .. i].Dot.BackgroundColor3 = if reached[i] then MINT else WHITE
	end
end

-- NEXT WEEK: one press. Unused actions are skipped (its Sub says so first); a card waiting
-- must be answered first
function AgencyController:_next()
	if #pending() > 0 then
		self:_paintCard()
		return self:_refuse(self:_home().NextWeek, "Answer the card first")
	end
	self:_fire({ Action = "Next" })
end

-- a sheet's ‹: one step back (Who → the list, a room → Rooms, an idol → Idols, naming → picking)
function AgencyController:_back()
	local page = self._page
	if page == "Activities" and self._who then
		return self:_closeWho()
	elseif page == "Room" then
		return self:_show("Rooms")
	elseif page == "Idol" then
		return self:_show("Idols")
	elseif page == "Debut" and self._debutStep == "Form" then
		self._debutStep = "Pick"
		return self:_paintDebut()
	elseif page == "Group" then
		self._agencyTab = "Groups"
		return self:_show("Agency")
	elseif page == "Discography" then
		return self:_show("Group")
	end
	self:_show("Main")
end

-- [[ The choice card ]]

function AgencyController:_paintCard()
	local p = self._frame.Card
	local list = pending()
	-- (over the home and every sheet, never the start; after the Monthly Evaluation)
	local setup = self._page == "Start" or self._page == "Picker" or self._page == "Logo"
	local show = not setup and self._eval == nil and (#list > 0 or self._result ~= nil)
	p.Visible = show
	if not show then
		return
	end
	p.Panel.Visible = self._result == nil
	p.PanelShadow.Visible = p.Panel.Visible
	p.Result.Visible = self._result ~= nil
	p.ResultShadow.Visible = p.Result.Visible
	if self._result then
		local r = self._result
		local res = p.Result
		Photocard.Paint(res.Card, r.Id, cards()[r.Id] or 0)
		res.Card.Visible = Albums.Card(r.Id) ~= nil
		local tone = if r.Bad then RED else C("2E9A55")
		res.Stamp.Label.Text = string.upper(r.Stamp)
		res.Stamp.Label.TextColor3 = tone
		res.Stamp.Stroke.Color = tone
		res.Text.Text = r.Text
		for i = 1, 9 do
			local e = r.Effects[i]
			local t = res.Effects["Effect" .. i]
			t.Visible = e ~= nil
			if e then
				local sign = if e.Delta >= 0 then "+" else "−"
				t.Label.Text = if e.Weeks then `OUT {e.Delta} WK` else `{sign}{commas(math.abs(e.Delta))} {string.upper(e.Label)}`
				local good = (e.Delta >= 0) ~= (e.Weeks == true)
				t.BackgroundColor3 = if good then C("E5F4E4") else C("FFE3F0")
			end
		end
		return
	end
	local entry = list[1]
	local c = AgencyCards.ByKey[entry.Key]
	local panel = p.Panel
	if not c then
		return
	end
	local group = get(agency().Group.Name, "")
	if group == "" then
		group = get(agency().Name, "your agency")
	end
	local function fill(s: string): string
		return (string.gsub(string.gsub(s, "{n}", (string.gsub(nameOf(entry.Id), "%%", "%%%%"))), "{g}", (string.gsub(group, "%%", "%%%%"))))
	end
	local head = panel.Header
	head.BackgroundColor3 = C(CARD_HEADERS[c.Type] or "B9A6FF")
	head.Square.BackgroundColor3 = head.BackgroundColor3
	head.Left.Title.Text = if c.Type == "Opportunity" then "A CHANCE CAME UP" else "SOMETHING CAME UP"
	head.Left.Week.Label.Text = `WEEK {math.max(1, get(agency().Week, 1) - 1)}{if #list > 1 then ` · {#list} LEFT` else ""}`
	head.Tag.Visible = (c.Tag or "") ~= ""
	head.Tag.Label.Text = string.upper(c.Tag or "")
	Photocard.Paint(panel.Card, entry.Id, cards()[entry.Id] or 0)
	panel.Card.Visible = Albums.Card(entry.Id) ~= nil
	panel.Body.Title.Text = fill(c.Title)
	panel.Body.Story.Text = fill(c.Text)
	local chips = panel.Body.Chips
	local isIdol = entry.Id ~= nil and table.find(roster(), entry.Id) ~= nil
	chips.Visible = isIdol
	if isIdol then
		local t = idolOf(entry.Id)
		chips.Health.Label.Text = `HEALTH {math.floor(t.Health)}`
		chips.Happy.Label.Text = `HAPPY {math.floor(t.Happy)}`
		local at = AgencySim.RoomOf(rooms(), entry.Id)
		chips.Extra.Visible = at ~= nil
		chips.Extra.Label.Text = if at then string.upper(AgencySim.RoomSpec(at).Name) else ""
	end
	for i = 1, 3 do
		local o = c.Options[i]
		local b = panel["Option" .. i]
		b.Visible = o ~= nil
		panel["Option" .. i .. "Shadow"].Visible = o ~= nil
		if o then
			b.Label.Text = string.upper(o.Label)
			b.Sub.Text = o.Sub or ""
			local price = if o.Cost and o.Cost.Budget then commas(o.Cost.Budget) else o.Price or "free"
			b.Price.Label.Text = price
		end
	end
end

function AgencyController:_choose(option: number)
	local list = pending()
	local entry = list[1]
	local c = entry and AgencyCards.ByKey[entry.Key]
	local o = c and c.Options[option]
	if not o then
		return
	end
	if o.Cost and o.Cost.Budget and get(agency().Budget, 0) < o.Cost.Budget then
		return self:_refuse(self._frame.Card.Panel["Option" .. option], "Not enough budget")
	end
	Sounds.Play("Click")
	self:_fire({ Action = "Choose", Index = 1, Option = option })
end

-- [[ Logo (board 129e) ]]

-- the page the logo creator opens over (and goes back to)
function AgencyController:_logoBehind(): string
	return if self._logoFor == "Found" then "Start" elseif self._logoFor == "Debut" then "Debut" else "Main"
end

-- whose logo it is: the name it's for
function AgencyController:_logoName(): string
	local who = self._logoFor
	if who == "Found" then
		return trim(self._frame.Start.Form.NameBox.Text)
	elseif who == "Debut" then
		local name = trim(self._frame.Debut.Panel.Body.Form.GroupBox.Text)
		return if name ~= "" then name else "Group"
	elseif who == "Group" then
		return get(agency().Group.Name, "")
	end
	return get(agency().Name, "")
end

-- the saved logo being changed ("" = none yet, so the change is free)
function AgencyController:_logoSaved(): string
	local who = self._logoFor
	if who == "Agency" then
		return get(agency().Logo, "")
	elseif who == "Group" then
		return get(agency().Group.Logo, "")
	end
	return ""
end

function AgencyController:_openLogo(who: string)
	self._logoFor = who
	local name = self:_logoName()
	local a = agency()
	local logo = if who == "Found" then self._startLogo
		elseif who == "Debut" then self._groupLogo
		elseif who == "Group" then savedLogo(get(a.Group.Logo, ""), name, get(a.Group.Colour, ""))
		else savedLogo(get(a.Logo, ""), name, get(a.Colour, ""))
	self._logo = table.clone(logo or AgencyLogo.Default(name))
	self._logoTab = "Text"
	Sounds.Play("Click")
	self:_show("Logo")
end

function AgencyController:_paintLogo()
	local logo = self._logo
	if not logo then
		return
	end
	local p = self._frame.Logo.Panel
	local name = self:_logoName()
	local group = self._logoFor == "Group" or self._logoFor == "Debut"
	p.Header.Left.For.Label.Text = `{string.upper(name)} · {if group then "GROUP" else "AGENCY"} LOGO`

	-- the preview and the three spots
	LogoRenderer.Paint(p.Stage.Logo, logo)
	LogoRenderer.Paint(p.Spots.TopBar.Logo, logo)
	p.Spots.TopBar.Label.Text = string.upper(name)
	LogoRenderer.Paint(p.Spots.Album.Logo, logo)
	LogoRenderer.Paint(p.Spots.Street.Logo, logo)

	-- the styles, each drawn with this logo (without its backdrop, so the cards stay tidy)
	for i in AgencyLogo.STYLES do
		local b = p.Styles["Style" .. i]
		local on = i == logo.Style
		local shown = table.clone(logo)
		shown.Style = i
		shown.Backdrop = 1
		if i == 4 and shown.Text == AgencyLogo.Short(name) then
			shown.Text = AgencyLogo.Initials(name) -- (a monogram card shows initials, as picking it does)
		end
		LogoRenderer.Paint(b.Logo, shown)
		b.BackgroundColor3 = if on then PICKED else WHITE
		p.Styles["Style" .. i .. "Shadow"].Visible = on
	end

	-- the tabs
	for _, tab in LOGO_TABS do
		local on = tab == self._logoTab
		p["Tab" .. tab].BackgroundColor3 = if on then YELLOW else CREAM
		p["Tab" .. tab .. "Shadow"].Visible = on
	end
	p.TextPage.Visible = self._logoTab == "Text"
	p.ShapePage.Visible = self._logoTab == "Shape"
	p.IconPage.Visible = self._logoTab == "Icon"
	local function pick(row: Instance, prefix: string, first: number, last: number, chosen: number)
		for i = first, last do
			row[prefix .. i].BackgroundColor3 = if i == chosen then YELLOW else WHITE
		end
	end

	-- TEXT: name, small line, fonts, effect; and (under the preview) spacing and the icon's place
	local style = AgencyLogo.STYLES[logo.Style]
	local tp = p.TextPage
	if not tp.TextBox:IsFocused() and tp.TextBox.Text ~= logo.Text then
		tp.TextBox.Text = logo.Text
	end
	tp.Initials.BackgroundColor3 = if logo.Text ~= "" and logo.Text == AgencyLogo.Initials(name) then YELLOW else WHITE
	pick(tp.Subs, "Sub", 0, #AgencyLogo.SUBS, logo.Sub)
	for i in AgencyLogo.FONTS do
		local chip = tp.Fonts["Font" .. i]
		chip.BackgroundColor3 = if i == logo.Font then YELLOW else WHITE
		chip.Label.Text = if logo.Text ~= "" then logo.Text else "Abc"
	end
	pick(tp.Effects, "Effect", 1, #AgencyLogo.EFFECTS, logo.Effect)
	local tune = p.Tune
	tune.Spacings.Visible = style ~= "Monogram"
	pick(tune.Spacings, "Spacing", 1, #AgencyLogo.SPACINGS, logo.Spacing)
	tune.IconAts.Visible = style == "IconWord"
	pick(tune.IconAts, "IconAt", 1, #AgencyLogo.ICON_AT, logo.IconAt)

	-- SHAPE: shapes (in the main colour), fill, backdrop, icon size
	local sp = p.ShapePage
	for i in AgencyLogo.SHAPES do
		local tile = sp.Shapes["Shape" .. i]
		tile.BackgroundColor3 = if i == logo.Shape then PICKED else WHITE
		tile.Fill.ImageColor3 = C(AgencyLogo.PALETTE[logo.Badge])
	end
	pick(sp.Fills, "Fill", 1, #AgencyLogo.FILLS, logo.Fill)
	pick(sp.Backdrops, "Backdrop", 1, #AgencyLogo.BACKDROPS, logo.Backdrop)
	pick(sp.Sizes, "Size", 1, #AgencyLogo.ICON_SIZES, logo.IconSize)

	-- ICON (rank-locked ones faded)
	local rank = if self._logoFor == "Found" then 1 else rankIndex()
	for i in AgencyLogo.ICONS do
		local tile = p.IconPage.Icons["Icon" .. i]
		local on = i == logo.Icon
		local locked = AgencyLogo.Locked(i, rank) ~= nil
		tile.BackgroundColor3 = if on then PICKED else WHITE
		p.IconPage.Icons["Icon" .. i .. "Shadow"].Visible = on
		tile.Art.ImageTransparency = if locked then 0.55 else 0
		local lock = tile:FindFirstChild("Lock")
		if lock then
			lock.Visible = locked
		end
	end

	-- colours, and what saving costs
	for _, key in LOGO_COLOURS do
		for i in AgencyLogo.PALETTE do
			p[key]["Swatch" .. i].Ring.Visible = (logo :: any)[key] == i
		end
	end
	local free = self:_logoSaved() == ""
	p.Note.Text = if free then `First logo is free. Changing it later costs {commas(AgencyLogo.EDIT_COST)} from the budget.` else `Changing the logo costs {commas(AgencyLogo.EDIT_COST)} from the budget.`
end

-- a change to the logo being edited, then the page again
function AgencyController:_editLogo(change: (AgencyLogo.Logo) -> ())
	if self._logo then
		Sounds.Play("Click")
		change(self._logo)
		self:_paintLogo()
	end
end

function AgencyController:_saveLogo()
	local logo = self._logo
	if not logo then
		return
	end
	local who = self._logoFor
	if who == "Found" then
		self._startLogo = logo
		self:_fire({ Action = "Found", Name = self:_logoName(), Logo = AgencyLogo.Encode(logo) })
	elseif who == "Debut" then
		Sounds.Play("Success")
		self._groupLogo = logo
		self:_show("Debut")
	else
		if self:_logoSaved() ~= "" and get(agency().Budget, 0) < AgencyLogo.EDIT_COST then
			return self:_refuse(self._frame.Logo.Panel.Save, `A new logo costs {commas(AgencyLogo.EDIT_COST)} budget`)
		end
		self:_fire({ Action = "Logo", Target = who, Logo = AgencyLogo.Encode(logo) })
	end
end

-- [[ Replies ]]

function AgencyController:_onPacket(packet)
	if type(packet) ~= "table" or packet.Message ~= "Agency" then
		return
	end
	local action = packet.Action
	if action == "Refund" then
		Notify.Toast(packet.Text or "Coins back for your old agency")
		return
	elseif action == "Goal" then
		-- (the goal chain ticked: a step done, its reward paid)
		for _, st in packet.Steps or {} do
			Sounds.Play("Success")
			Notify.Toast(`Goal done: {st.Label}!{if (st.Reward or "") ~= "" then ` {st.Reward}` else ""}`)
		end
		self:_repaint()
		return
	end
	if not ACTIONS[action] then
		return
	end
	self._busy = false
	if self.State == "Inactive" then
		return
	end
	if action == "Pin" then
		-- (saved, or not: either way the saved pins are the truth again)
		self._pinsSaving = nil
	end
	if not packet.Ok then
		Sounds.Play("Wrong")
		Notify.Toast(packet.Text or "Something went wrong")
		if action == "Pin" then
			self:_repaint()
		end
		return
	end
	if action == "Found" then
		Sounds.Play("Success")
		Notify.Toast(`{packet.Name} is open for business!`)
		self:_openPicker("CEO")
	elseif action == "Sign" then
		Sounds.Play("Success")
		Notify.Toast(`{nameOf(packet.Card)} signed!`)
		if self._onboarding and #roster() < START_IDOLS then
			self:_openPicker("Idol")
		elseif self._onboarding then
			self._onboarding = false
			Notify.Toast("Plan your first week in ACTIVITIES, then press NEXT WEEK!")
			self:_show("Main")
		else
			self:_show("Main")
		end
	elseif action == "Debut" then
		Sounds.Play("Success")
		Notify.Toast(`{packet.Group} debuted!`)
		self._debut = {}
		self._groupLogo = nil
		self:_show("Main")
	elseif action == "Release" then
		Sounds.Play("Click")
		self._release = nil
		self._idol = nil
		self:_show(if #roster() > 0 then "Idols" else "Main")
	elseif action == "Plan" then
		-- (booked: back home to see it in Your Story)
		Sounds.Play("Success")
		self._who = false
		self._actIds = {}
		self._whoBack = nil
		self:_show("Main")
	elseif action == "Next" then
		-- (the week lands in Your Story; on paydays the Monthly Evaluation first, then any card)
		Sounds.Play("Success")
		self._who = false
		self._whoBack = nil
		if packet.Eval and #packet.Eval > 0 then
			self._eval = packet
			self._frame.Eval.Visible = true
			self:_paintEval()
		end
		self:_show("Main")
	elseif action == "Choose" then
		Sounds.Play(if packet.Result and packet.Result.Bad then "Wrong" else "Success")
		self._result = packet.Result
		self:_paintCard()
	elseif action == "Unlock" then
		Sounds.Play("Success")
		self:_paintRooms()
	elseif action == "Pin" then
		self:_paintDock()
	elseif action == "Invest" then
		Sounds.Play("Success")
		Notify.Toast(`Invested {commas(packet.Amount or 0)} coins in the agency`)
		self:_repaint()
	elseif action == "Withdraw" then
		Sounds.Play("Success")
		Notify.Toast(`Withdrew {commas(packet.Amount or 0)} · {commas(packet.Coins or 0)} coins after the fee`)
		self:_repaint()
	elseif action == "Logo" then
		Sounds.Play("Success")
		Notify.Toast(if (packet.Cost or 0) > 0 then `New logo saved! (−{commas(packet.Cost)} budget)` else "New logo saved!")
		self:_show("Main")
	else
		self:_repaint()
	end
end

-- [[ Lifecycle ]]

function AgencyController:_repaint()
	if self.State == "Inactive" then
		return
	end
	local page = self._page
	if page == "Main" or MODALS[page] and page ~= "Logo" then
		self:_paintMain()
	end
	if page == "Idols" then
		self:_paintIdols()
	elseif page == "Activities" then
		self:_paintActivities()
	elseif page == "Rooms" then
		self:_paintRooms()
	elseif page == "Room" then
		self:_paintRoom()
	elseif page == "Idol" then
		self:_paintIdol()
	elseif page == "Debut" then
		self:_paintDebut()
	elseif page == "Agency" then
		self:_paintAgency()
	elseif page == "Group" then
		self:_paintGroup()
	elseif page == "Discography" then
		self:_paintDiscography()
	elseif page == "Goals" then
		self:_paintGoals()
	elseif page == "Menu" then
		self:_paintMenu()
	end
end

function AgencyController:Initialize(interface)
	self._interface = interface
	local f = interface:ResolveFrame("Interface", "Agency")
	self._frame = f
	f.Visible = false
	bounce(f)
	DelaText.Bind(f) -- headings keep their Dela Gothic letters as the text changes
	local j = self._janitor
	local function on(button: GuiButton, fn: () -> ())
		j:Add(button.Activated:Connect(fn))
	end

	on(f.Close, function()
		if self._page == "Main" or self._page == "Start" or (self._page == "Picker" and self._onboarding) then
			self._interface:Close(self.Name)
		else
			Sounds.Play("Click")
			self:_show("Main")
		end
	end)

	-- Main: the top bar, the columns, the dock
	local home = f.Main.Container
	on(home.NextWeek, function()
		self:_next()
	end)
	on(home.TopBar.Right.CloseHolder.Close, function()
		self._interface:Close(self.Name)
	end)
	on(home.TopBar.LogoButton, function()
		Sounds.Play("Click")
		self:_show("Agency")
	end)
	-- (the log's rows settle their heights a frame or two after a repaint: keep to the bottom meanwhile)
	j:Add(home.Log.List:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function()
		if os.clock() < (self._logStick or 0) then
			self:_logToBottom()
		end
	end))
	local jae = home.Log.List.Jae.Column
	on(jae.Act.Action, function()
		local advice = self._doAdvice
		if advice and advice.Do then
			advice.Do()
		end
	end)
	on(jae.Link, function()
		local advice = self._doAdvice
		if advice and advice.LinkDo then
			Sounds.Play("Click")
			advice.LinkDo()
		end
	end)
	local ag = home.Agency
	for i = 1, 3 do
		local slot = ag["Slot" .. i]
		on(slot, function()
			if plan()[i] then
				return
			end
			Sounds.Play("Click")
			self:_show("Activities")
		end)
		on(slot.Drop, function()
			if plan()[i] then
				Sounds.Play("Click")
				self:_fire({ Action = "Unplan", Index = i })
			end
		end)
		on(slot.Play, function()
			Sounds.Play("Click")
			self._interface:Open("AgencyEvent", { Event = "FanMeet", Back = "Agency" })
		end)
	end
	on(ag.Project, function()
		if get(agency().Group.Name, "") ~= "" then
			return self:_refuse(ag.Project, "Comebacks are coming in a later update")
		end
		self:_openDebut()
	end)
	-- the dock (board 131h): MENU opens every page; a quick button opens its pinned page (or, when that
	-- page is open, goes home)
	local dock = home.Dock
	on(dock.Menu, function()
		Sounds.Play("Click")
		self._menuBack = self._page
		self:_show("Menu")
	end)
	for i = 1, Constants.PINS do
		local b = dock["Quick" .. i]
		on(b, function()
			local id = self:_pins()[i]
			if not id then
				return
			end
			if self:_menuOf(self._page) == id then
				Sounds.Play("Click")
				self._who = false
				self._whoBack = nil
				return self:_show("Main")
			end
			self:_openMenuPage(id, b)
		end)
	end
	-- the menu: a card opens its page, its pin keeps it in the dock; ✕ or the scrim goes back
	local menuF = f.Menu
	local function closeMenu()
		Sounds.Play("Click")
		local back = self._menuBack
		self:_show(if back and back ~= "Menu" and table.find(PAGES, back) then back else "Main")
	end
	on(menuF.Scrim, closeMenu)
	on(menuF.Container.Close, closeMenu)
	for _, m in Constants.MENU do
		local card = self:_menuCard(m.Id)
		on(card, function()
			self:_openMenuPage(m.Id, card)
		end)
		on(card.Pin, function()
			local pins = self:_pins()
			local at = table.find(pins, m.Id)
			if at then
				table.remove(pins, at)
			elseif #pins >= Constants.PINS then
				return self:_refuse(card.Pin, `Only {Constants.PINS} fit next to MENU: unpin one first`)
			else
				table.insert(pins, m.Id)
			end
			if not self:_fire({ Action = "Pin", Pins = pins }) then
				return self:_refuse(card.Pin, "One moment…")
			end
			Sounds.Play("Click")
			self._pinsSaving = table.concat(pins, ",")
			self:_paintMenu()
			self:_paintDock()
		end)
	end

	-- the sheets: ‹ goes one step back (the dock and the top bar's ✕ stay as they are)
	for _, name in SHEETS do
		local h = f[name].Panel.Header
		on(h.Back, function()
			Sounds.Play("Click")
			self:_back()
		end)
	end
	-- the goals and the logo creator (modals with a scrim): close goes back
	for _, name in { "Goals", "Logo" } do
		local function back()
			Sounds.Play("Click")
			self:_show(if name == "Logo" then self:_logoBehind() else "Main")
		end
		on(f[name].Panel.Header.Close, back)
		on(f[name].Scrim, back)
	end

	-- the card (nothing closes it but an answer)
	local panel = f.Card.Panel
	for i = 1, 3 do
		on(panel["Option" .. i], function()
			self:_choose(i)
		end)
	end
	on(f.Card.Result.Ok, function()
		Sounds.Play("Click")
		self._result = nil
		self:_paintMain()
	end)

	-- the Monthly Evaluation
	on(f.Eval.Panel.Continue, function()
		Sounds.Play("Click")
		self._eval = nil
		f.Eval.Visible = false
		self:_paintMain()
	end)

	-- Idols
	local ih = f.Idols.Panel.Header.Extra
	for _, tab in { "Trainees", "Idols" } do
		on(ih["Tab" .. tab], function()
			Sounds.Play("Click")
			self._idolsTab = tab
			self:_paintIdols()
		end)
	end
	on(f.Idols.Panel.Body.List.Sign, function()
		if #roster() >= Constants.RANKS[rankIndex()].Roster then
			return self:_refuse(f.Idols.Panel.Body.List.Sign, "Your roster is full: rank up for more places")
		end
		Sounds.Play("Click")
		self:_openPicker("Idol")
	end)

	-- the idol: TRAIN (Activities, them picked), REST (books it), MOVE ROOM (Rooms), RELEASE
	local ib = f.Idol.Panel.Body
	on(ib.Train, function()
		local id = self._idol
		if not id then
			return
		elseif #plan() >= Constants.ACTIONS then
			return self:_refuse(ib.Train, "No actions left this week: press NEXT WEEK")
		elseif not table.find(freeIdols(), id) then
			return self:_refuse(ib.Train, `{nameOf(id)} already has something this week`)
		end
		Sounds.Play("Click")
		self._actStat = bestStat(id)
		self:_openWho("Train", { id })
	end)
	on(ib.Rest, function()
		self:_restIdol()
	end)
	on(ib.Move, function()
		Sounds.Play("Click")
		local at = self._idol and AgencySim.RoomOf(rooms(), self._idol)
		if at then
			self._room = at
			return self:_show("Room")
		end
		self:_show("Rooms")
	end)
	on(ib.Release, function()
		local id = self._idol
		if not id then
			return
		end
		if self._release ~= id then
			Sounds.Play("Click")
			self._release = id
			self:_paintIdol()
			return
		end
		self:_fire({ Action = "Release", Card = id })
	end)

	-- Activities (the list; then Who: who goes, Train's skill, BOOK)
	local ab = f.Activities.Panel.Body
	for i = 1, ACT_ROWS do
		local row = ab.List["Row" .. i]
		on(row, function()
			local key = row:GetAttribute("Key")
			if type(key) == "string" then
				self:_tapTile(key)
			end
		end)
	end
	for _, stat in Constants.STATS do
		on(ab.Who.Stats[stat], function()
			Sounds.Play("Click")
			self._actStat = stat
			self:_paintWho()
		end)
	end
	on(ab.Who.Book, function()
		self:_book()
	end)

	-- Rooms (a row opens its room; its button unlocks or upgrades)
	for i = 1, 9 do
		local row = f.Rooms.Panel.Body.List:FindFirstChild("Room" .. i)
		if row then
			on(row, function()
				local key = row:GetAttribute("Key")
				if type(key) == "string" then
					self:_tapRoom(key, false)
				end
			end)
			on(row.Box.Action, function()
				local key = row:GetAttribute("Key")
				if type(key) == "string" then
					self:_tapRoom(key, true)
				end
			end)
		end
	end
	local info = f.Room.Panel.Body
	for i = 1, 8 do
		on(info.Slots["Slot" .. i].Drop, function()
			local r = AgencySim.Room(rooms()[self._room])
			local id = r and r.Ids[i]
			if id then
				Sounds.Play("Click")
				self:_fire({ Action = "Unassign", Room = self._room, Card = id })
			end
		end)
	end
	on(info.Upgrade, function()
		local spec = AgencySim.RoomSpec(self._room)
		local r = AgencySim.Room(rooms()[self._room])
		local cost = r and AgencySim.UpgradeCost(spec, r.Level)
		if not cost then
			return self:_refuse(info.Upgrade, "It's at the top level")
		elseif get(agency().Budget, 0) < cost then
			return self:_refuse(info.Upgrade, "Not enough budget")
		end
		self:_fire({ Action = "Upgrade", Room = self._room })
	end)
	on(info.Clear, function()
		Sounds.Play("Click")
		self:_fire({ Action = "Unassign", Room = self._room })
	end)

	-- the agency
	local ag = f.Agency.Panel.Body.Overview
	for _, name in AGENCY_TABS do
		on(f.Agency.Panel.Header.Extra["Tab" .. name], function()
			Sounds.Play("Click")
			self._agencyTab = name
			self:_paintAgency()
		end)
	end
	on(ag.LogoButton, function()
		self:_openLogo("Agency")
	end)
	on(ag.Edit, function()
		self:_openLogo("Agency")
	end)
	on(ag.GoalsRow, function()
		Sounds.Play("Click")
		self:_show("Goals")
	end)
	on(ag.GroupRow, function()
		Sounds.Play("Click")
		self._agencyTab = "Groups"
		self:_paintAgency()
	end)
	on(ag.DiaryRow, function()
		Sounds.Play("Click")
		self:_show("Main")
		home.Log.List.CanvasPosition = Vector2.zero
	end)
	on(ag.MoneyRow, function()
		Sounds.Play("Click")
		self._agencyTab = "Money"
		self:_paintAgency()
	end)

	-- the MONEY tab
	local mon = f.Agency.Panel.Body.Money
	for i = 1, 4 do
		on(mon["Amount" .. i], function()
			Sounds.Play("Click")
			self._amount = i
			self:_paintMoney()
		end)
	end
	on(mon.Invest, function()
		local n = self:_moneyAmount("Invest")
		if n <= 0 then
			return self:_refuse(mon.Invest, "You don't have coins to invest")
		end
		self:_fire({ Action = "Invest", Amount = n })
	end)
	on(mon.Withdraw, function()
		local n = self:_moneyAmount("Withdraw")
		if n <= 0 then
			return self:_refuse(mon.Withdraw, mon.Status.Text)
		end
		self:_fire({ Action = "Withdraw", Amount = n })
	end)

	-- the GROUPS tab, a group's page, its releases
	local grp = f.Agency.Panel.Body.Groups
	on(grp.Group.Open, function()
		Sounds.Play("Click")
		self:_show("Group")
	end)
	on(grp.DebutCard.Go, function()
		self:_openDebut()
	end)
	local gb = f.Group.Panel.Body
	for _, key in { "Comeback", "Single", "Concert" } do
		on(gb[key], function()
			self:_refuse(gb[key], `{string.upper(key)} arrives in a later update`)
		end)
	end
	on(gb.Releases, function()
		Sounds.Play("Click")
		self:_show("Discography")
	end)
	on(gb.Identity, function()
		self:_openLogo("Group")
	end)
	on(gb.Lineup, function()
		if #members() >= Constants.GROUP.Max then
			return self:_refuse(gb.Lineup, `A group has {Constants.GROUP.Max} members at most`)
		end
		self:_openDebut()
	end)

	-- Start
	local form = f.Start.Form
	on(form.Next, function()
		self:_found()
	end)
	j:Add(form.NameBox:GetPropertyChangedSignal("Text"):Connect(function()
		if #form.NameBox.Text > Constants.NAME_LENGTH[2] then
			form.NameBox.Text = string.sub(form.NameBox.Text, 1, Constants.NAME_LENGTH[2])
		end
		self:_paintStart()
	end))
	for i = 1, 4 do
		on(form.Ideas["Idea" .. i], function()
			Sounds.Play("Click")
			form.NameBox.Text = form.Ideas["Idea" .. i].Label.Text
		end)
	end
	on(form.Ideas.Reroll, function()
		Sounds.Play("Click")
		self._ideas += 1
		self:_paintStart()
	end)

	-- Picker
	local grid = f.Picker.Grid
	self._grid = VirtualGrid.new(grid.Scroll, grid.Scroll.Item, {
		Make = function(item)
			bounce(item)
			j:Add(item.Activated:Connect(function()
				local id = item:GetAttribute("Card")
				if type(id) == "string" then
					Sounds.Play("Click")
					self._pick = id
					self._grid:Refresh()
					self:_paintDetail(f.Picker.Detail, id)
				end
			end))
		end,
		Fill = function(item, e, index)
			self:_fillItem(item, e, index)
		end,
	})
	for _, name in FILTERS do
		on(grid.Filters[name], function()
			Sounds.Play("Click")
			self._filter = name
			self:_refreshPicker(true)
		end)
	end
	j:Add(grid.Search:GetPropertyChangedSignal("Text"):Connect(function()
		if self._page == "Picker" then
			self:_refreshPicker(false)
		end
	end))
	on(f.Picker.Detail.Action, function()
		self:_sign()
	end)

	-- Debut
	local db = f.Debut.Panel.Body
	local dform = db.Form
	on(db.Pick.Next, function()
		self:_debutNext()
	end)
	for _, box in { dform.GroupBox, dform.FandomBox } do
		j:Add(box:GetPropertyChangedSignal("Text"):Connect(function()
			if #box.Text > Constants.NAME_LENGTH[2] then
				box.Text = string.sub(box.Text, 1, Constants.NAME_LENGTH[2])
			end
			if self._page == "Debut" then
				self:_paintDebut()
			end
		end))
	end
	on(dform.LogoBox, function()
		self:_openLogo("Debut")
	end)

	-- Logo
	local lp = f.Logo.Panel
	for _, tab in LOGO_TABS do
		on(lp["Tab" .. tab], function()
			Sounds.Play("Click")
			self._logoTab = tab
			self:_paintLogo()
		end)
	end
	for i in AgencyLogo.ICONS do
		local tile = lp.IconPage.Icons["Icon" .. i]
		on(tile, function()
			local needs = AgencyLogo.Locked(i, if self._logoFor == "Found" then 1 else rankIndex())
			if needs then
				return self:_refuse(tile, `This icon unlocks at {needs} rank`)
			end
			self:_editLogo(function(l)
				l.Icon = i
			end)
		end)
	end
	-- (picking Monogram swaps the name for its initials, and leaving it swaps them back)
	for i in AgencyLogo.STYLES do
		on(lp.Styles["Style" .. i], function()
			self:_editLogo(function(l)
				local name = self:_logoName()
				if i == 4 and l.Text == AgencyLogo.Short(name) then
					l.Text = AgencyLogo.Initials(name)
				elseif i ~= 4 and l.Style == 4 and l.Text == AgencyLogo.Initials(name) then
					l.Text = AgencyLogo.Short(name)
				end
				l.Style = i
			end)
		end)
	end
	-- the one-of-a-row choices: (row, button prefix, the logo's key, first, last)
	for _, spec in {
		{ lp.ShapePage.Shapes, "Shape", "Shape", 1, #AgencyLogo.SHAPES },
		{ lp.ShapePage.Fills, "Fill", "Fill", 1, #AgencyLogo.FILLS },
		{ lp.ShapePage.Backdrops, "Backdrop", "Backdrop", 1, #AgencyLogo.BACKDROPS },
		{ lp.ShapePage.Sizes, "Size", "IconSize", 1, #AgencyLogo.ICON_SIZES },
		{ lp.TextPage.Subs, "Sub", "Sub", 0, #AgencyLogo.SUBS },
		{ lp.TextPage.Fonts, "Font", "Font", 1, #AgencyLogo.FONTS },
		{ lp.TextPage.Effects, "Effect", "Effect", 1, #AgencyLogo.EFFECTS },
		{ lp.Tune.Spacings, "Spacing", "Spacing", 1, #AgencyLogo.SPACINGS },
		{ lp.Tune.IconAts, "IconAt", "IconAt", 1, #AgencyLogo.ICON_AT },
	} do
		for i = spec[4], spec[5] do
			on(spec[1][spec[2] .. i], function()
				self:_editLogo(function(l)
					(l :: any)[spec[3]] = i
				end)
			end)
		end
	end
	for _, key in LOGO_COLOURS do
		for i in AgencyLogo.PALETTE do
			on(lp[key]["Swatch" .. i], function()
				self:_editLogo(function(l)
					(l :: any)[key] = i
				end)
			end)
		end
	end
	local textBox = lp.TextPage.TextBox
	j:Add(textBox:GetPropertyChangedSignal("Text"):Connect(function()
		-- (letters, digits, spaces and . ! & ' -, in the case typed, TEXT_MAX of them)
		local clean = (string.gsub(textBox.Text, "[^%w %.!&'%-]", ""))
		clean = string.sub(clean, 1, AgencyLogo.TEXT_MAX)
		if clean ~= textBox.Text then
			textBox.Text = clean
			return
		end
		if self._logo and self._page == "Logo" and self._logo.Text ~= clean then
			self._logo.Text = clean
			self:_paintLogo()
		end
	end))
	on(lp.TextPage.Initials, function()
		self:_editLogo(function(l)
			local name = self:_logoName()
			local initials = AgencyLogo.Initials(name)
			l.Text = if l.Text == initials then AgencyLogo.Short(name) else initials
		end)
	end)
	on(lp.Random, function()
		self:_editLogo(function(l)
			local name = self:_logoName()
			local rolled = AgencyLogo.Random(Random.new(), name, if self._logoFor == "Found" then 1 else rankIndex())
			for k, v in rolled :: any do
				(l :: any)[k] = v
			end
		end)
	end)
	on(lp.Save, function()
		self:_saveLogo()
	end)
	on(dform.Go, function()
		self:_goDebut()
	end)

	j:Add(AgencyRemote:Connect(function(packet)
		self:_onPacket(packet)
	end), "Disconnect")
	-- repaint as the saved agency changes
	local a = agency()
	for _, path in {
		a.Week, a.Budget, a.Hype, a.Rep, a.Morale, a.Idols, a.Rooms, a.Plan, a.Pending, a.Log, a.Played,
		a.Fans, a.Train, a.Diary, a.Group.Members, a.Group.Name, a.Roles, PlayerData.Inventory.Cards,
		a.Logo, a.Group.Logo, a.Goal, a.FansPeak,
	} do
		local ok, conn = pcall(path.Observe, function()
			self:_repaint()
		end)
		if ok and conn then
			j:Add(conn)
		end
	end
end

function AgencyController:Activate(opts: any?)
	self._busy = false
	self._result = nil
	self._eval = nil
	self._who = false
	self._whoBack = nil
	self._frame.Eval.Visible = false
	local started = get(agency().Name, "") ~= ""
	if not started then
		self._onboarding = true
		self:_show("Start")
	elseif not ceo() then
		-- (an unfinished start: carry on where it stopped)
		self._onboarding = true
		self:_openPicker("CEO")
	elseif self._onboarding and #roster() < START_IDOLS then
		self:_openPicker("Idol")
	else
		self._onboarding = false
		local asked = type(opts) == "table" and opts.Page
		if asked == "Debut" and #self:_ready() > 0 then
			self:_openDebut()
		elseif asked == "Rooms" or asked == "Activities" or asked == "Idols" or asked == "Agency" then
			self:_show(asked)
		else
			self:_show("Main")
		end
	end
	self._frame.Visible = true
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function AgencyController:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function AgencyController:Destroy()
	self._janitor:Destroy()
end

return AgencyController
