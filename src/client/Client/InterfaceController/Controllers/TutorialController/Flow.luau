--| TutorialController/Flow
-- The first-join tutorial, "First day in Seoul" with Jae, the agency manager (v3, design boards
-- 142a–l; Constants/PassportConstants, server Engine/Passport via SettingsService). Every stop runs
-- the same four beats: Jae says why it matters, the screen is toured, the player does the one
-- thing, a stamp lands. Only Jae talks, always in the same bubble (Interface.Coach, ./Build: his
-- photocard, a short headline, one line, step dots, one button, Skip), pinned to what it talks
-- about with a spotlight and a pointer. It draws over the HUD. NEXT moves on; nothing advances by
-- itself.
--   Arrival  – 142b: letterbox, the camera on Jae, three lines (Tutorial.Arrival); "I've played
--              before" skips the tutorial
--   Guess    – 142c: the disc, then the four album-art cards (Tutorial.Guess). Can't be failed:
--              right or wrong, +25 and the right card shows. Then "That's the whole game!". Its
--              song loads during the arrival (_findSong), and one that won't is swapped for another
--   Passport – 142d: the booklet (Tutorial.Passport), two lines, LET'S GO. Then the passport bar
--              (HUD.TopCenter.Passport: stamps, next stop, distance, GO hops there)
--   then one stop per stamp. Places get a glowing trail of dots (Assets.TrailDot) and their street
--   waypoint alone, with a NEXT chip (Client/Waypoints); Jae's reason sits at the top:
--     Packs   142f: walk to the machine; a new player opens the free first pack with Jae beside
--             each step (Albums { First = true }: pick a group, open its pack, pick a bias), then
--             moves on; a replay tours the Packs screen (free / today / premium) instead
--     Binder  142g: the Binder button pops in; tour (pins / sets / groups), pin the new card
--     Stages  142h: walk to a duel stage; four "how a duel works" cards; keep going or wait there
--     Play    142i: the PLAY button pops in; tour (tabs / a mode card / matchmaking)
--     Rooms   walk to the fan room apartments, WALK IN, EDIT ROOM with a short tour (a new player's five
--             free pieces first: PassportConstants.ROOM_GIFT), then free play
--             in it until they say they're done (or walk out)
--     Events  142k: the Events button pops in; tour (what's on / missions / the shop)
--   Each stamp lands the same way (Frames.TutorialStamp: thump, +25, a dot fills).
--   Done     – 142l: the booklet in gold, the rewards (SettingsService "OnboardDone": 500 coins, a
--              pack ticket, a gen pack, XP), FIND A RIVAL (a background duel search)
--              or EXPLORE SEOUL. The whole HUD comes back.
-- A calm HUD (142a rule 5): while it runs, only the HUD buttons Jae has shown are on screen; the
-- rest is held hidden (whatever HUDController sets is remembered and put back at the end).
-- Mobile: the bubble grows on small touch screens (Bubble.Fit), and every button is 52 px or more.
-- Each step is saved as it starts (Settings.Onboard, SettingsService "Onboard"); stamps already in
-- Rewards.Claimed ("Stamp_<key>") are passed by, so a rejoin carries on where it left off. Skip
-- tutorial ends it for good (the pack ticket is still given); Skip tour only ends that screen's
-- tour. While it runs the player has the "Onboarding" attribute (ScreenGuide stays quiet).
--   Flow.new(tutorial, interface, frames)
--   flow:Start(replay?)
--   flow:Skip()
--   flow:Running() -> bool

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local RoomLayout = require(ReplicatedStorage.Modules.RoomLayout)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local Constants = require(ReplicatedStorage.Constants.PassportConstants)
local WaypointConstants = require(ReplicatedStorage.Constants.WaypointConstants)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Snippet = require(script.Parent.Parent.GameController.Snippet)
local Build = require(script.Parent.Build)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")
local RoomRemote = Bridgenet.ReferenceBridge("RoomRemote")

local PAD = 10 -- design px of lit space around the part
local GAP = 26 -- design px between the bubble and the lit part
local EDGE = 200 -- design px the dim reaches past the canvas (phone notch strips)
local MARGIN = 16 -- the bubble keeps this far from the canvas edge
local TOP = 82 -- design px from the top for a bubble with no part (under the passport bar)
local W, H = 1280, 720
local BW = Build.BUBBLE_W
local PHOTO_BOTTOM = 92 -- the photocard's bottom inside the bubble
local FOOT = 52 -- room for the step dots and the button
local C = Color3.fromHex
local CREAM = C("FBF7F0")
local MINT = C("A7E9B8")
local RED = C("FF5A4E")
local SLOT = C("F1ECF6")
local DOT = C("E9E3F2")
local INK = C("1E1B2E")
local YELLOW = C("FFE07A")
local LILAC = C("B9A6FF")
local POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CAMERA_IN = TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
local TYPE_SPEED = 50 -- letters a second for the arrival's lines
local DOT_GAP = 3.2 -- studs between trail dots
local DOT_MAX = 90 -- the trail's length in dots (≈ 290 studs: spawn to the plaza)
local GROUND = RaycastParams.new()
GROUND.FilterType = Enum.RaycastFilterType.Exclude
GROUND.RespectCanCollide = true

local ARRIVAL = {
	"Welcome to Seoul! I'm Jae, and I'll be your manager.",
	"Here, you win coins by naming K-pop songs faster than your rival.",
	"Let's hear your ear first. One song, just for fun!",
}

-- the calm HUD (142a rule 5): what each stamp's chapter brings back, and what waits for the finale
local CALM = {
	Packs = { "TopLeft.Packs", "TopLeft.PacksShadow" },
	Binder = { "TopLeft.Binder", "TopLeft.BinderShadow" },
	Play = { "Menu.QuickPlay", "Menu.QuickPlayShadow" },
	Events = { "Buttons.Events", "Buttons.EventsShadow" },
	Rest = {
		"TopLeft.Shop", "TopLeft.ShopShadow", "TopLeft.Market", "TopLeft.MarketShadow", "TopLeft.Quests", "TopLeft.QuestsShadow",
		"TopLeft.Daily", "TopLeft.DailyShadow", "TopLeft.Wait", "TopLeft.WaitShadow", "TopLeft.WaitChip", "TopLeft.WaitChipShadow",
		"Buttons.News", "Buttons.NewsShadow", "Buttons.Starter", "Buttons.StarterShadow", "Buttons.Invite", "Buttons.InviteShadow",
		"Buttons.Profile", "Buttons.ProfileShadow", "Buttons.Gifts", "Buttons.GiftsShadow", "Buttons.Discord", "Buttons.DiscordShadow",
		"Menu.XPBar", "Menu.XPBarShadow", "BottomLeft", "Nudge", "NudgeSpot",
	},
}

local STAMP = {} -- key -> its PassportConstants entry, and its slot number
for i, s in Constants.STAMPS do
	STAMP[s.Key] = { Spec = s, Index = i }
end
local PLACE = {}
for _, p in WaypointConstants.PLACES do
	PLACE[p.Key] = p
end

-- ---------------------------------- Helpers ------------------------------- --
local function get(value: any, fallback: any): any
	local ok, v = pcall(value.Get)
	return if ok and v ~= nil then v else fallback
end

local function claimed(key: string): boolean
	local ok, v = pcall(PlayerData.Rewards.Claimed.Has, key)
	return ok and v == true
end

local function stamped(key: string): boolean
	return claimed("Stamp_" .. key)
end

local function pinCount(): number
	return #Albums.Pins(get(PlayerData.Inventory.Pins, ""))
end

local function send(step: string)
	SettingsRemote:Fire({ Action = "Onboard", Step = step })
end

local function root(): BasePart?
	local character = LOCAL_PLAYER.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function find(base: Instance, path: string): Instance?
	local node: Instance? = base
	for _, name in string.split(path, ".") do
		node = node and node:FindFirstChild(name)
	end
	return node
end

-- where a street place is (WaypointConstants Target: a model or a part)
local function placeAt(key: string): Vector3?
	local place = PLACE[key]
	local map = workspace:FindFirstChild("Map")
	local node = map and place and find(map, place.Target)
	if node and (node:IsA("Model") or node:IsA("BasePart")) then
		return (node :: any):GetPivot().Position
	end
	return nil
end

-- the duel stage nearest to `from` (Map.DuelStages.DuelStage*)
local function nearestStage(from: Vector3): Vector3?
	local stages = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("DuelStages")
	local best, bestD = nil, math.huge
	for _, s in if stages then stages:GetChildren() else {} do
		if s:IsA("Model") then
			local p = s:GetPivot().Position
			local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(from.X, 0, from.Z)).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

local function flat(a: Vector3, b: Vector3): number
	return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

local function jae(): Model?
	local map = workspace:FindFirstChild("Map")
	local m = map and find(map, "StreetMachines.Agency")
	return if m and m:IsA("Model") then m else nil
end

-- the street waypoints (required late: Client/Waypoints requires the InterfaceController)
local function waypoints(): any
	local ok, mod = pcall(require, script.Parent.Parent.Parent.Parent.Waypoints)
	return if ok then mod else nil
end

-- ---------------------------------- Class --------------------------------- --
local Flow = {}
Flow.__index = Flow

function Flow.new(tutorial: any, interface: any, frames: Frame)
	local self = setmetatable({}, Flow)
	self._tutorial = tutorial
	self._interface = interface
	self._frames = frames
	local gui = interface.PlayerGui:WaitForChild("Interface")
	self._hud = gui:WaitForChild("HUD")
	self._coach = gui:WaitForChild("Coach")
	self._coach.Visible = false
	self._token = 0
	self._running = false
	self._target = nil :: any -- a GuiObject, a list of them, or a function returning either
	self._spec = nil :: any
	self._pressed = nil :: string? -- "Next" | "Alt" | "Tour" (the bubble's buttons)
	self._pick = nil :: number? -- the Guess card's answer
	self._choice = nil :: string? -- the arrival / finale buttons
	self._visited = {} :: { [string]: boolean } -- stops done this run
	self._replay = false
	self._collected = false -- the finale's prize was claimed before this run
	self._target3d = nil :: (() -> Vector3?)? -- where the trail leads
	self._hop = nil :: string? -- the waypoint the bar's GO hops to
	self._nextWord = nil :: string?
	self._dots = {} :: { BasePart }
	self._held = {} :: { [GuiObject]: { Want: boolean, Ignore: number, Conn: RBXScriptConnection } }
	self._folder = Instance.new("Folder")
	self._folder.Name = "TutorialTrail"
	self._folder.Parent = workspace
	self._connections = {}
	local function on(signal: RBXScriptSignal, fn: (...any) -> ())
		table.insert(self._connections, signal:Connect(fn))
	end

	-- Jae's bubble
	local bubble = self._coach.Bubble
	ButtonScale.ApplyToDescendants(bubble)
	on(bubble.Foot.Next.Activated, function()
		Sounds.Play("Click")
		self._pressed = "Next"
	end)
	on(bubble.Skip.Activated, function()
		Sounds.Play("Click")
		local kind = self._spec and self._spec.Skip
		if self._spec and self._spec.Alt then
			self._pressed = "Alt"
		elseif kind == "Tour" then
			self._pressed = "Tour"
		elseif kind == "Tutorial" then
			self:Skip()
		end
	end)
	-- (a copy of the Interface can drop the viewport's camera: point it back at its Camera)
	local face = bubble.Photo.Face
	if not face.CurrentCamera then
		face.CurrentCamera = face:FindFirstChildOfClass("Camera")
	end

	-- the tutorial's own buttons (./Build: Arrival, Guess, the finale's two)
	local card = tutorial._frame
	ButtonScale.ApplyToDescendants(card.Arrival)
	on(card.Arrival.Panel.Next.Activated, function()
		Sounds.Play("Click")
		self._choice = "Next"
	end)
	on(card.Arrival.Panel.Played.Activated, function()
		Sounds.Play("Click")
		self._choice = "Played"
	end)
	for i = 1, 4 do
		on(card.Guess["Option" .. i].Activated, function()
			if self._pick == nil and self._picking then
				self._pick = i
				Sounds.Play("Click")
			end
		end)
	end
	for _, name in { "FindRival", "Explore" } do
		on(card[name].Activated, function()
			Sounds.Play("Click")
			self._choice = name
		end)
	end

	-- the passport bar's GO hops to the next place
	local top = self._hud:FindFirstChild("TopCenter")
	self._bar = top and top:FindFirstChild("Passport")
	if self._bar then
		ButtonScale.ApplyToDescendants(self._bar)
		on(self._bar.Go.Activated, function()
			local wp = waypoints()
			if self._hop and wp and wp.Hop then
				wp.Hop(self._hop)
			end
		end)
	end

	-- the coach sits on the Frames canvas (same place and scale) and follows its part every frame
	on(RunService.RenderStepped, function()
		if self._coach.Visible then
			self:_place()
		end
	end)
	-- the trail re-aims as you walk (a few times a second is plenty)
	local last = 0
	on(RunService.Heartbeat, function()
		if (self._target3d or #self._dots > 0) and os.clock() - last > 0.08 then
			last = os.clock()
			self:_layTrail()
		end
	end)
	return self
end

function Flow:Running(): boolean
	return self._running
end

-- --------------------------------- The coach ------------------------------- --

-- a part's box in the canvas's design px, cut to what its scrolling frames show
function Flow:_box(g: GuiObject): (Vector2, Vector2)
	local frames = self._frames
	local s = frames.AbsoluteSize.X / W
	if s <= 0 then
		s = 1
	end
	local a, b = g.AbsolutePosition, g.AbsolutePosition + g.AbsoluteSize
	local node = g.Parent
	while node and node ~= frames and node:IsA("GuiObject") do
		if node:IsA("ScrollingFrame") or node.ClipsDescendants then
			local p, q = node.AbsolutePosition, node.AbsolutePosition + node.AbsoluteSize
			a = Vector2.new(math.max(a.X, p.X), math.max(a.Y, p.Y))
			b = Vector2.new(math.min(b.X, q.X), math.min(b.Y, q.Y))
		end
		node = node.Parent
	end
	local origin = frames.AbsolutePosition
	return (a - origin) / s, Vector2.new(math.max(0, b.X - a.X), math.max(0, b.Y - a.Y)) / s
end

-- the lit box round the spec's part(s), or nil
function Flow:_lit(): { number }?
	local t = self._target
	if type(t) == "function" then
		local ok, v = pcall(t)
		t = if ok then v else nil
	end
	if t == nil then
		return nil
	end
	local list = if typeof(t) == "Instance" then { t } else t
	local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
	for _, g in list do
		if typeof(g) == "Instance" and g.Parent and g:IsA("GuiObject") and g.Visible and g.AbsoluteSize.X > 0 then
			local p, z = self:_box(g)
			if z.X > 0 and z.Y > 0 then
				x1, y1 = math.min(x1, p.X), math.min(y1, p.Y)
				x2, y2 = math.max(x2, p.X + z.X), math.max(y2, p.Y + z.Y)
			end
		end
	end
	if x1 == math.huge then
		return nil
	end
	return { x1 - PAD, y1 - PAD, x2 - x1 + PAD * 2, y2 - y1 + PAD * 2 }
end

-- how much bigger the bubble draws on a small touch screen (its words stay readable)
function Flow:_fit(): number
	local scale = self._frames.AbsoluteSize.X / W
	if UserInputService.TouchEnabled and scale > 0 and scale < 0.8 then
		return math.clamp(0.8 / scale, 1, 1.4)
	end
	return 1
end

function Flow:_place()
	local coach, spec = self._coach, self._spec
	local frames = self._frames
	coach.AnchorPoint, coach.Position, coach.Size = frames.AnchorPoint, frames.Position, frames.Size
	local scale = frames:FindFirstChild("Scale")
	if scale then
		coach.Scale.Scale = scale.Scale
	end
	local dim, ring, bubble = coach.Dim, coach.Ring, coach.Bubble
	local box = self:_lit()
	local lit = box ~= nil
	local hx, hy, hw, hh = W / 2, H + EDGE, 0, 0
	if box then
		hx, hy, hw, hh = box[1], box[2], box[3], box[4]
	end

	-- the dim: four strips round the lit part (all of it with no part)
	dim.Visible = spec ~= nil and spec.Dim == true
	dim.Top.Position = UDim2.fromOffset(-EDGE, -EDGE)
	-- (the top and bottom strips overlap the side ones by a pixel, so no seam shows when scaled)
	dim.Top.Size = UDim2.fromOffset(W + EDGE * 2, math.max(0, hy + EDGE + 1))
	dim.Bottom.Position = UDim2.fromOffset(-EDGE, hy + hh - 1)
	dim.Bottom.Size = UDim2.fromOffset(W + EDGE * 2, math.max(0, H + EDGE - hy - hh + 1))
	dim.Left.Position = UDim2.fromOffset(-EDGE, hy)
	dim.Left.Size = UDim2.fromOffset(math.max(0, hx + EDGE), hh)
	dim.Right.Position = UDim2.fromOffset(hx + hw, hy)
	dim.Right.Size = UDim2.fromOffset(math.max(0, W + EDGE - hx - hw), hh)
	coach.Block.Visible = spec ~= nil and spec.Block == true

	ring.Visible = lit and spec ~= nil and spec.Ring ~= false
	ring.Position = UDim2.fromOffset(hx, hy)
	ring.Size = UDim2.fromOffset(hw, hh)
	ring.UIStroke.Transparency = 0.25 * (0.5 + 0.5 * math.sin(os.clock() * 5))

	local show = spec ~= nil and spec.Title ~= nil and not spec.Hidden
	bubble.Visible = show
	if not show then
		return
	end
	-- its height follows the words (the Copy list grows with them)
	local fit = self:_fit()
	local since = os.clock() - (self._popAt or 0)
	bubble.Fit.Scale = fit * (if since < 0.3 then 1 + 0.07 * math.sin(since / 0.3 * math.pi) else 1)
	local ratio = bubble.Card.AbsoluteSize.X / BW
	local copyH = if ratio > 0 then bubble.Copy.AbsoluteSize.Y / ratio else 80
	local foot = bubble.Foot.Visible
	local bh = math.max(PHOTO_BOTTOM, 26 + copyH + 4) + (if foot then FOOT else 8)
	bubble.Size = UDim2.fromOffset(BW, bh)
	local bw, bv = BW * fit, bh * fit

	local top = TOP
	if self._bar and self._bar.Visible then
		-- (under the passport bar, wherever AutoScale put it)
		local p, z = self:_box(self._bar)
		top = math.max(top, p.Y + z.Y + 18)
	end
	local x, y = (W - bw) / 2, if spec.At == "Top" then top else (H - bv) / 2
	local side = nil
	if lit then
		if spec.Near then
			-- (lit one part, sit next to another: the guess keeps its disc and timer in view)
			local p, z = self:_box(spec.Near)
			hx, hy, hw, hh = p.X, p.Y, z.X, z.Y
		end
		local cx, cy = hx + hw / 2, hy + hh / 2
		local function clampX(v: number): number
			return math.clamp(v, MARGIN, W - MARGIN - bw)
		end
		local function clampY(v: number): number
			return math.clamp(v, MARGIN, H - MARGIN - bv)
		end
		local options = {
			Below = { clampX(cx - bw / 2), hy + hh + GAP, hy + hh + GAP + bv <= H - MARGIN },
			Above = { clampX(cx - bw / 2), hy - GAP - bv, hy - GAP - bv >= MARGIN },
			Right = { hx + hw + GAP, clampY(cy - bv / 2), hx + hw + GAP + bw <= W - MARGIN },
			Left = { hx - GAP - bw, clampY(cy - bv / 2), hx - GAP - bw >= MARGIN },
		}
		local want = spec.Side or "Below"
		for _, name in { want, "Below", "Above", "Right", "Left" } do
			local o = options[name]
			if o and o[3] then
				x, y, side = o[1], o[2], name
				break
			end
		end
		if not side then
			-- nowhere clear (a big panel, or a phone): its wanted side, kept on screen
			local o = options[want] or options.Below
			x, y, side = clampX(o[1]), clampY(o[2]), nil
		end
		-- the pointer, half under the card's edge, as near the part's middle as the corners allow
		local ptr = bubble.Pointer
		ptr.Visible = side ~= nil and spec.At ~= "Top"
		if side == "Below" or side == "Above" then
			ptr.Position = UDim2.fromOffset(math.clamp((cx - x) / fit, 30, BW - 30), if side == "Below" then 0 else bh)
		elseif side then
			ptr.Position = UDim2.fromOffset(if side == "Right" then 0 else BW, math.clamp((cy - y) / fit, 30, bh - 30))
		end
	else
		bubble.Pointer.Visible = false
	end
	bubble.Position = UDim2.fromOffset(x, y)
end

-- Jae says something, pinned to `target` (nil = no part: the bubble in the middle, or at the top)
--   spec = { Title, Body?, Button? (nil = no button), Step? { n, of }, Dim?, Block?, Ring?, Side?,
--            At? ("Top"), Near? (a part to sit beside instead of the lit one), Skip? ("Tour" | "Tutorial"),
--            Alt? (a second choice in Skip's place), Hidden? }
function Flow:_say(target: any, spec: any)
	local bubble = self._coach.Bubble
	local changed = self._spec == nil or self._spec.Title ~= spec.Title or self._spec.Body ~= spec.Body
	self._target, self._spec = target, spec
	self._pressed = nil
	bubble.Copy.Title.Text = spec.Title or ""
	bubble.Copy.Body.Text = spec.Body or ""
	bubble.Copy.Body.Visible = spec.Body ~= nil
	local dots = bubble.Foot.Dots
	dots.Visible = spec.Step ~= nil
	if spec.Step then
		local n, of = spec.Step[1], spec.Step[2]
		for i = 1, 4 do
			local d = dots["Dot" .. i]
			d.Visible = i <= of
			d.BackgroundColor3 = if i <= n then INK else DOT
		end
		dots.Count.Text = ` {n} of {of}`
	end
	local next = bubble.Foot.Next
	next.Visible, bubble.Foot.NextShadow.Visible = spec.Button ~= nil, spec.Button ~= nil
	next.Text = spec.Button or "NEXT"
	bubble.Foot.Visible = spec.Button ~= nil or spec.Step ~= nil
	local skip = if spec.Alt then spec.Alt elseif spec.Skip == "Tour" then "Skip tour" elseif spec.Skip == "Tutorial" then "Skip tutorial" else nil
	bubble.Skip.Visible = skip ~= nil
	bubble.Skip.Text = `<u>{skip or ""}</u>`
	self._coach.Visible = true
	self:_place()
	if changed and spec.Title then
		Sounds.Play("Notify", { Volume = 0.6 })
		self._popAt = os.clock() -- (a little bounce: ./_place; Juice.Pop would re-anchor the bubble)
	end
end

function Flow:_hide()
	self._target, self._spec = nil, nil
	self._coach.Visible = false
end

-- ---------------------------------- Waiting -------------------------------- --

-- yields until check() is true (true), or the time runs out or the flow ended (false)
function Flow:_wait(check: () -> boolean, timeout: number?): boolean
	local token = self._token
	local deadline = os.clock() + (timeout or math.huge)
	while self._token == token and os.clock() < deadline do
		local ok, v = pcall(check)
		if ok and v then
			return true
		end
		task.wait(0.05)
	end
	return false
end

-- waits for the bubble's button (or a pressed Alt / Skip tour, or `also()`): what was pressed
function Flow:_press(also: (() -> boolean)?): string?
	self:_wait(function()
		return self._pressed ~= nil or (also ~= nil and also())
	end)
	return self._pressed
end

function Flow:_alive(token: number): boolean
	return self._token == token
end

-- a screen open and done opening
function Flow:_opened(name: string, timeout: number?): boolean
	local controller = self._interface:GetController(name)
	return self:_wait(function()
		return self._interface.ActiveController == controller and controller.State == "Active"
	end, timeout or 6)
end

-- the Tutorial card (Arrival / Guess / Passport / Duel); Interface:Open does nothing while it's open
function Flow:_card(view: string)
	local tutorial = self._tutorial
	if self._interface.ActiveController == tutorial then
		tutorial:_show(view)
	else
		self._interface:Open("Tutorial", view)
	end
	self:_opened("Tutorial", 3)
end

-- a guided tour of the open screen (142a rule 2): one step per part, NEXT on each. `open` is the
-- screen's controller: closing it ends the tour. Skip tour ends it early.
function Flow:_tour(open: any, steps: { any })
	for i, step in steps do
		if not self._running or open.State ~= "Active" then
			return
		end
		self:_say(step.Target, {
			Title = step.Title,
			Body = step.Body,
			Side = step.Side,
			Step = { i, #steps },
			Button = if i == #steps then (step.Button or "GOT IT") else "NEXT",
			Dim = true,
			Block = true,
			Skip = "Tour",
		})
		local pressed = self:_press(function()
			return open.State ~= "Active"
		end)
		if pressed == "Tour" then
			break
		end
	end
	self:_hide()
end

-- ---------------------------------- Calm HUD ------------------------------- --

-- holds a HUD part hidden: what HUDController sets meanwhile is kept for later
function Flow:_hold(path: string)
	local g = find(self._hud, path)
	if not g or not g:IsA("GuiObject") or self._held[g] then
		return
	end
	local held = { Want = g.Visible, Ignore = 0, Conn = nil :: any }
	self._held[g] = held
	if g.Visible then
		held.Ignore += 1
		g.Visible = false
	end
	held.Conn = g:GetPropertyChangedSignal("Visible"):Connect(function()
		if not g.Visible and held.Ignore > 0 then
			held.Ignore -= 1
			return
		end
		held.Want = g.Visible
		if g.Visible then
			held.Ignore += 1
			g.Visible = false
		end
	end)
end

function Flow:_release(path: string, pop: boolean?)
	local g = find(self._hud, path)
	local held = g and self._held[g :: GuiObject]
	if not held then
		return
	end
	held.Conn:Disconnect()
	self._held[g :: GuiObject] = nil
	;(g :: GuiObject).Visible = held.Want
	if pop and held.Want and not string.find(path, "Shadow") then
		Juice.Pop(g :: GuiObject, 0.2)
		Sounds.Play("Success", { Volume = 0.5 })
	end
end

-- a chapter's HUD buttons pop back in
function Flow:_bring(key: string)
	for _, path in CALM[key] do
		self:_release(path, true)
	end
end

-- the calm HUD on (all not taught yet hidden) or off (everything back)
function Flow:_calm(on: boolean)
	if on then
		local taught = { Packs = self:_has("Packs"), Binder = self:_has("Packs"), Play = self:_has("Stages"), Events = self:_has("Rooms") }
		for key, paths in CALM do
			if not taught[key] then
				for _, path in paths do
					self:_hold(path)
				end
			end
		end
	else
		for g, held in self._held do
			held.Conn:Disconnect()
			g.Visible = held.Want
		end
		table.clear(self._held)
	end
end

-- ------------------------------ Passport bar ------------------------------ --

-- a stop done: its stamp claimed, or on a replay (stamps already claimed) visited this run
function Flow:_has(key: string): boolean
	if self._replay then
		return self._visited[key] == true
	end
	return stamped(key) or self._visited[key] == true
end

function Flow:_paintBar(nextKey: string?)
	local bar = self._bar
	if not bar then
		return
	end
	local now = nextKey and STAMP[nextKey] and STAMP[nextKey].Index
	for i, s in Constants.STAMPS do
		local dot = bar:FindFirstChild("Dot" .. i)
		if dot then
			local done = self:_has(s.Key)
			dot.BackgroundColor3 = if done then C(s.Colour) elseif i == now then YELLOW else DOT
			dot.Mark.Visible = done
		end
	end
	self._nextWord = if nextKey then STAMP[nextKey].Spec.Word else nil
	self:_paintNext(nil)
end

function Flow:_paintNext(dist: number?)
	local bar = self._bar
	if not bar then
		return
	end
	local word = self._nextWord
	bar.Next.Text = if not word then "Next: <b>a duel!</b>"
		elseif dist then `Next: <b>{word}</b> {math.floor(dist / 3 + 0.5)}m` -- (about 3 studs a metre)
		else `Next: <b>{word}</b>`
	bar.Go.Visible = self._hop ~= nil
end

function Flow:_showBar(on: boolean)
	if self._bar then
		self._bar.Visible = on
		local shadow = self._bar.Parent:FindFirstChild("PassportShadow")
		if shadow then
			shadow.Visible = on
		end
	end
end

-- --------------------------------- The trail ------------------------------- --

-- a dotted glowing line on the ground from the player to `target` (nil = none); the street
-- waypoint `key` alone shows, with its NEXT chip, and the bar's GO hops there
function Flow:_trail(target: (() -> Vector3?)?, key: string?)
	self._target3d, self._hop = target, key
	local wp = waypoints()
	if wp and wp.Focus then
		wp.Focus(key)
	end
	if not target then
		for _, d in self._dots do
			d.Parent = nil
		end
		self:_paintNext(nil)
	end
end

function Flow:_layTrail()
	local target = self._target3d and self._target3d()
	local r = root()
	local hide = target == nil or r == nil or self._interface.ActiveController ~= nil or LOCAL_PLAYER:GetAttribute("Stage") ~= nil
	if hide then
		for _, d in self._dots do
			d.Parent = nil
		end
		return
	end
	local from = (r :: BasePart).Position
	local to = target :: Vector3
	local span = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local dist = span.Magnitude
	self:_paintNext(dist)
	local dir = if dist > 0 then span.Unit else Vector3.zero
	local count = math.clamp(math.floor((dist - Constants.NEAR * 0.5) / DOT_GAP), 0, DOT_MAX)
	local template = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("TrailDot")
	if not template then
		return
	end
	GROUND.FilterDescendantsInstances = { self._folder, LOCAL_PLAYER.Character }
	local t = os.clock()
	for i = 1, math.max(count, #self._dots) do
		local dot = self._dots[i]
		if i > count then
			if dot then
				dot.Parent = nil
			end
			continue
		end
		if not dot then
			dot = template:Clone()
			self._dots[i] = dot
		end
		local p = from + dir * (2.5 + i * DOT_GAP)
		local hit = workspace:Raycast(Vector3.new(p.X, from.Y + 6, p.Z), Vector3.new(0, -20, 0), GROUND)
		local y = if hit then hit.Position.Y + 0.12 else from.Y - 2.9
		dot.CFrame = CFrame.new(p.X, y, p.Z) * CFrame.Angles(0, 0, math.pi / 2)
		-- a wave of light running toward the place
		dot.Transparency = 0.15 + 0.55 * (0.5 + 0.5 * math.sin(i * 0.55 - t * 6))
		dot.Parent = self._folder
	end
end

-- --------------------------------- The stamp ------------------------------- --

-- asks for the stamp (the server checks and pays), and shows it landing
function Flow:_stamp(key: string)
	local reply = nil
	local conn = SettingsRemote:Connect(function(p)
		if type(p) == "table" and p.Message == "OnboardStamp" and p.Stamp == key then
			reply = p
		end
	end)
	SettingsRemote:Fire({ Action = "OnboardStamp", Stamp = key })
	self:_wait(function()
		return reply ~= nil
	end, 4)
	conn:Disconnect()
	self:_wait(function()
		return stamped(key)
	end, 2)
	local pop = self._frames:FindFirstChild("TutorialStamp")
	local spec = STAMP[key].Spec
	if pop then
		local disc = pop.Disc
		disc.BackgroundColor3 = C(spec.Colour)
		disc.Word.Text = spec.Word
		disc.Icon.Image = spec.Icon
		local coins = reply and reply.Coins or 0
		pop.Coins.Visible = coins > 0
		pop.Coins.Amount.Text = `+{coins}`
		disc.Size = UDim2.fromOffset(360, 360)
		disc.Rotation = -30
		pop.DiscShadow.Visible = false
		pop.Visible = true
		TweenService:Create(disc, POP, { Size = UDim2.fromOffset(180, 180), Rotation = -12 }):Play()
		task.delay(0.3, function()
			pop.DiscShadow.Visible = true
			Juice.Shake(disc, 4)
		end)
		Sounds.Play("Success")
		if coins > 0 then
			Sounds.Play("Coins")
			Juice.Pop(pop.Coins, 0.15)
		end
	end
	self._visited[key] = true
	self:_paintBar(self:_nextStop())
	task.wait(1.6)
	if pop then
		pop.Visible = false
	end
end

-- the first stamp not on the passport yet
function Flow:_nextStop(): string?
	for _, s in Constants.STAMPS do
		if not self:_has(s.Key) then
			return s.Key
		end
	end
	return nil
end

-- ---------------------------------- Arrival -------------------------------- --

-- 142b: letterbox, the camera eases onto Jae, three lines. false = "I've played before"
function Flow:_arrival(): boolean
	local camera = workspace.CurrentCamera
	local model = jae()
	local hrp = model and model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = model and model:FindFirstChild("Head") :: BasePart?
	local was = camera.CameraType
	local hold = nil
	if hrp and head then
		local cf = hrp.CFrame
		-- in front of him and a little to his left, so he stands above the dialogue panel
		local eye = head.Position + cf.LookVector * 9 + cf.RightVector * -2.2 + Vector3.new(0, 0.6, 0)
		local aim = head.Position + cf.RightVector * -1.2 - Vector3.new(0, 1.4, 0)
		camera.CameraType = Enum.CameraType.Scriptable
		-- (the player's own camera takes it back as they spawn in, which lost Jae on a first join)
		hold = camera:GetPropertyChangedSignal("CameraType"):Connect(function()
			if self._running and camera.CameraType ~= Enum.CameraType.Scriptable then
				camera.CameraType = Enum.CameraType.Scriptable
			end
		end)
		TweenService:Create(camera, CAMERA_IN, { CFrame = CFrame.lookAt(eye, aim) }):Play()
	end
	local panel = self._tutorial._frame.Arrival.Panel
	self:_card("Arrival")
	local result = true
	for i, line in ARRIVAL do
		for d = 1, 3 do
			panel.Dots["Dot" .. d].BackgroundColor3 = if d <= i then INK else DOT
		end
		panel.Line.Text = line
		panel.Next.Text = if i == #ARRIVAL then "LET'S GO" else "NEXT"
		panel.Played.Visible = i == 1
		-- the line types itself out (a tap on NEXT while it types shows it all)
		local total = utf8.len(line) or #line
		panel.Line.MaxVisibleGraphemes = 0
		self._choice = nil
		local start = os.clock()
		local shown = 0
		self:_wait(function()
			local now = math.min(total, math.floor((os.clock() - start) * TYPE_SPEED))
			if now ~= shown then
				if now // 3 > shown // 3 then
					Sounds.Play("Click", { Volume = 0.22, Pitch = 1.6 })
				end
				shown = now
				panel.Line.MaxVisibleGraphemes = shown
			end
			return shown >= total or self._choice ~= nil
		end)
		panel.Line.MaxVisibleGraphemes = -1
		if self._choice ~= "Played" then
			if self._choice == "Next" then
				self._choice = nil -- (that tap only finished the typing)
			end
			self:_wait(function()
				return self._choice ~= nil
			end)
		end
		if self._choice == "Played" then
			result = false
			break
		end
	end
	if hold then
		hold:Disconnect()
	end
	camera.CameraType = if was == Enum.CameraType.Scriptable then Enum.CameraType.Custom else was
	return result
end

-- ----------------------------------- Guess --------------------------------- --

-- the guess's song, loading while Jae says hello (Start runs it beside the arrival). What loads
-- differs per place and over time, so each song is really loaded here: one that fails is swapped
-- for another until one plays or the server has none left. Leaves self._song = { Packet, Snippet }
-- or false (none)
function Flow:_findSong()
	self._song = nil
	local token = self._token
	local packet = nil
	local conn = SettingsRemote:Connect(function(p)
		if type(p) == "table" and p.Message == "OnboardGuess" then
			packet = p
		end
	end)
	local found = false
	local retry = false
	while self:_alive(token) do
		packet = nil
		SettingsRemote:Fire({ Action = "OnboardGuess", Retry = retry })
		self:_wait(function()
			return packet ~= nil
		end, 8)
		if not packet or not packet.Clip or not packet.Options then
			break
		end
		local snippet = Snippet.new(packet.Clip, "Song")
		snippet:WaitReady(5)
		if snippet.Sound.IsLoaded and self:_alive(token) then
			found = { Packet = packet, Snippet = snippet }
			break
		end
		snippet:Destroy()
		retry = true
	end
	conn:Disconnect()
	if self:_alive(token) then
		self._song = found
	end
end

-- 142c: the disc, then the four cards; right or wrong, +25
function Flow:_guess()
	if self:_has("Guess") then
		return
	end
	send("Guess")
	self:_wait(function()
		return self._song ~= nil
	end, 30)
	local song = self._song
	if not song then
		return -- (nothing loads: on to the passport)
	end
	self._song = nil
	local packet, snippet = song.Packet, song.Snippet
	local card = self._tutorial._frame.Guess
	card.Sticker.Visible, card.Result.Visible = true, false
	card.Coins.Visible, card.Timer.Visible = false, true
	card.Timer.Fill.Size = UDim2.fromScale(1, 1)
	local options = {}
	for i = 1, 4 do
		local o, song = card["Option" .. i], packet.Options[i]
		o.Visible = song ~= nil
		card["Option" .. i .. "Shadow"].Visible = song ~= nil
		if song then
			table.insert(options, o)
			o.BackgroundColor3 = CREAM
			o.Title.Text = song.Name or "?"
			o.Artist.Text = song.Artist or ""
			o.Art.Image = Constants.ART[song.Id] or ""
			o.Art.BackgroundColor3 = if type(song.Colour) == "string" then C(song.Colour) elseif typeof(song.Colour) == "Color3" then song.Colour else MINT
		end
	end
	self._pick, self._picking = nil, false
	self:_card("Guess")
	-- step 1: the disc
	self:_say(card.Disc, { Title = "This is a song's chorus", Body = "Listen closely. You'll pick it from four songs.", Button = "PLAY IT", Step = { 1, 2 }, Dim = true, Block = true, Side = "Right" })
	self:_press()
	snippet:Play(Constants.CLIP, true)
	TweenService:Create(card.Timer.Fill, TweenInfo.new(Constants.CLIP, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
	-- the equaliser bounces while it plays
	local bars = {}
	for i = 1, 4 do
		bars[i] = { card.Disc["Bar" .. i], card.Disc["Bar" .. i].Size.Y.Offset }
	end
	local beat = RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for i, b in bars do
			b[1].Size = UDim2.fromOffset(12, b[2] * (0.55 + 0.45 * math.abs(math.sin(t * (5 + i) + i))))
		end
	end)
	-- step 2: the cards
	self._picking = true
	self:_say(options, { Title = "Tap the song you hear", Body = "Not sure? Guess anyway. There's no wrong answer here.", Step = { 2, 2 }, Dim = true, Near = card.Disc, Side = "Right" })
	self:_wait(function()
		return self._pick ~= nil
	end, 60)
	self._picking = false
	self:_hide()
	local pick = self._pick or 0
	local chosen = packet.Options[pick]
	local answer = nil
	local conn2 = SettingsRemote:Connect(function(p)
		if type(p) == "table" and p.Message == "OnboardAnswer" then
			answer = p
		end
	end)
	SettingsRemote:Fire({ Action = "OnboardAnswer", Id = chosen and chosen.Id or "" })
	self:_wait(function()
		return answer ~= nil
	end, 5)
	conn2:Disconnect()
	beat:Disconnect()
	-- the reveal: the right card mint, a wrong pick red, the chorus plays on
	local right = answer and answer.Correct == true
	for i = 1, 4 do
		local song = packet.Options[i]
		local o = card["Option" .. i]
		if song and answer and song.Id == answer.Answer then
			o.BackgroundColor3 = MINT
			Juice.Pop(o, 0.12)
		elseif i == pick then
			o.BackgroundColor3 = RED
			Juice.Shake(o, 5)
		end
	end
	card.Sticker.Visible = false
	card.Result.Visible = true
	card.Result.Text = if right then "CORRECT!" else "SO CLOSE!"
	card.Result.BackgroundColor3 = if right then MINT else YELLOW
	Juice.Pop(card.Result, 0.2)
	card.Timer.Visible = false
	local coins = answer and answer.Coins or 0
	card.Coins.Visible = coins > 0
	card.Coins.Amount.Text = `+{coins}`
	Sounds.Play(if right then "Win" else "Notify")
	if coins > 0 then
		Sounds.Play("Coins")
		Juice.Pop(card.Coins, 0.15)
	end
	self._visited.Guess = true
	snippet:PlayFull()
	task.wait(1.6)
	-- then Jae says what that was
	self:_say({ card.Result, card.Coins }, { Title = "That's the whole game!", Body = "In a duel, the first right answer wins the round.", Button = "NEXT", Side = "Below", Ring = false })
	self:_press()
	self:_hide()
	snippet:FadeAndDestroy(1.2)
end

-- --------------------------------- Passport -------------------------------- --

-- the booklet: the start (two lines, LET'S GO) or the finale (complete, the two next steps)
function Flow:_passport(complete: boolean): string?
	local frame = self._tutorial._frame
	local book = frame.Passport
	local cover = book.Cover
	local left, right = cover.Left, cover.Right
	cover.BackgroundColor3 = if complete then YELLOW else LILAC
	local all = true
	for _, s in Constants.STAMPS do
		all = all and self:_has(s.Key)
	end
	-- (a stop left undone keeps its slot open: the finale is a welcome, not "complete")
	left.Title.Text = if complete and all then "PASSPORT COMPLETE!" elseif complete then "WELCOME TO SEOUL!" else "SEOUL PASSPORT"
	left.Sub.Text = if complete then "SEOUL ROOKIE · DAY 1" else "서울 여권 · ROOKIE"
	left.PlayerName.Text = LOCAL_PLAYER.DisplayName
	task.spawn(function()
		local ok, image = pcall(Players.GetUserThumbnailAsync, Players, LOCAL_PLAYER.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size180x180)
		if ok then
			left.Photo.Avatar.Image = image
		end
	end)
	for i, s in Constants.STAMPS do
		local slot = right["Slot" .. i]
		local done = self:_has(s.Key)
		slot.BackgroundColor3 = if done then C(s.Colour) else SLOT
		slot.Rotation = if done then Build.STAMP_TILT[i] else 0
		slot.UIStroke.Transparency = if done then 0 else 0.55
		slot.Word.Visible = not done
		slot.Icon.Visible = done
		slot.Icon.Image = s.Icon
		right["Name" .. i].Text = s.Word
	end
	-- the prize as its icons from the start (the finale pops them in)
	left.Rewards.Visible = true
	left.Rewards.Ticket.Amount.Text = `×{Constants.REWARD.Tickets}`
	left.Rewards.GenPack.Amount.Text = `×{Constants.REWARD.GenPacks}`
	left.Rewards.Coins.Amount.Text = tostring(Constants.REWARD.Coins)
	-- (a replay by someone who already had the prize pays nothing)
	local collected = if complete then self._collected else claimed("Onboard")
	left.Rewards.Head.Text = if collected then "ALREADY COLLECTED" elseif complete then "YOU EARNED" else `ALL {#Constants.STAMPS} STAMPS`
	for _, n in { "FindRival", "Explore" } do
		frame[n].Visible, frame[n .. "Shadow"].Visible = complete, complete
	end
	self._choice = nil
	self:_card("Passport")
	if complete then
		Sounds.Play("Win")
		Juice.Stagger({ left.Rewards.Coins, left.Rewards.Ticket, left.Rewards.GenPack }, 0.2)
		self:_say(book, { Title = "You're a natural!", Body = "Everything's unlocked now. Ready for a real duel?", Side = "Left", Ring = false })
		self:_wait(function()
			return self._choice ~= nil
		end)
		self:_hide()
		return self._choice
	end
	self:_say(book, { Title = "Your Seoul Passport", Body = "Six places to see. Each one gets a stamp, and a full passport gets a prize.", Button = "NEXT", Step = { 1, 2 }, Side = "Left", Skip = "Tutorial", Ring = false })
	self:_press()
	self:_say(book, { Title = "I'll walk you to each one", Body = "Follow the glowing trail on the ground. Ready?", Button = "LET'S GO", Step = { 2, 2 }, Side = "Left", Skip = "Tutorial", Ring = false })
	self:_press()
	self:_hide()
	return "Go"
end

-- ---------------------------------- The stops ------------------------------ --

-- walk to a place: Jae's reason at the top, the trail, its waypoint, the bar's GO; ends once
-- there (or `done()`)
function Flow:_walk(key: string, target: () -> Vector3?, done: (() -> boolean)?, title: string, body: string)
	self:_say(nil, { Title = title, Body = body, At = "Top", Skip = "Tutorial" })
	self:_trail(target, STAMP[key].Spec.Waypoint)
	self:_wait(function()
		if done and done() then
			return true
		end
		local r, at = root(), target()
		return r ~= nil and at ~= nil and flat(r.Position, at) <= Constants.NEAR and LOCAL_PLAYER:GetAttribute("Stage") == nil
	end)
	self:_trail(nil, nil)
	self:_hide()
end

-- a HUD button Jae points at, until its screen is open
function Flow:_tap(button: GuiObject, screen: any, title: string, body: string, side: string)
	self:_say(button, { Title = title, Body = body, Dim = true, Side = side, Skip = "Tutorial" })
	self:_wait(function()
		return screen.State == "Active"
	end)
	self:_hide()
end

-- 142f: the pack machine: the free first pack (group, pack, bias), or on a replay a shop tour
function Flow:_packs()
	send("Packs")
	local albums = self._interface:GetController("Albums")
	self:_walk("Packs", function()
		return placeAt("Packs")
	end, function()
		return albums.State == "Active"
	end, "Cards come from packs", "Your first pack is free. The machine's just ahead: follow the trail!")
	if not self._running then
		return
	end
	if not claimed(AlbumConstants.FIRST_ALBUM_KEY) then
		-- a new player: their free first pack, Jae beside each step (Albums' Quick page: pick a
		-- group, OPEN MY FREE PACK, the pull, then the Offer page: pick a bias), then on to Binder
		if albums.State == "Active" then
			self._interface:Close("Albums")
			task.wait(0.45)
		end
		local closed = false
		self._interface:Open("Albums", { First = true, OnDone = function()
			closed = true
		end })
		self:_opened("Albums")
		local sent = false
		local shown = nil
		self:_wait(function()
			if not sent and claimed(AlbumConstants.FIRST_ALBUM_KEY) then
				sent = true
				send("FirstPack")
			end
			if closed or albums.State ~= "Active" then
				return true
			end
			local f, page = albums._frame, albums._page
			local step = if page == "Quick" and not albums._quick then "Group"
				elseif page == "Quick" then "Open"
				elseif page == "Offer" and not albums._offerPick then "Bias"
				elseif page == "Offer" then "Make"
				else nil
			if step ~= shown then
				shown = step
				if step == "Group" then
					self:_say(f.Quick.Groups, { Title = "Pick a group you love", Body = "Your free pack comes from them.", Dim = true, Side = "Above", Skip = "Tutorial" })
				elseif step == "Open" then
					self:_say(f.Quick.Open, { Title = "Great pick!", Body = "Now open your free pack.", Dim = true, Side = "Above", Skip = "Tutorial" })
				elseif step == "Bias" then
					self:_say(f.Offer.Cards, { Title = "Who's your bias?", Body = "Tap the member you love most. They'll turn up more in that group's packs.", Dim = true, Side = "Above", Skip = "Tutorial" })
				elseif step == "Make" then
					self:_say(f.Offer.Make, { Title = "Lock it in", Body = "You can change your bias later.", Dim = true, Side = "Above", Skip = "Tutorial" })
				else
					self:_hide() -- (the pull plays out on its own)
				end
			end
			return false
		end)
		self:_hide()
		if not claimed(AlbumConstants.FIRST_ALBUM_KEY) then
			return -- closed early: the passport keeps Packs as the next stop
		end
	else
		-- been here before (a replay): a tour of the shop instead
		if albums.State ~= "Active" then
			self._interface:Open("Albums", { Page = "Shop" })
		end
		self:_opened("Albums")
		local shop = albums._frame.Shop
		self:_tour(albums, {
			{ Target = shop.Main.Free, Title = "Free packs, every day", Body = "They refill over time. Each one gives you a card.", Side = "Below" },
			{ Target = shop.Main.TodayBand, Title = "Today's picks", Body = "Six groups a day at 20% off. A new set every day.", Side = "Above" },
			{ Target = shop.Side.Premium, Title = "Premium packs", Body = "Better odds and five cards each, for a big pull.", Side = "Left", Button = "NEXT" },
		})
		if not self._running then
			return
		end
	end
	if albums.State == "Active" then
		self._interface:Close("Albums")
	end
	task.wait(0.45)
	self:_stamp("Packs")
	self:_bring("Packs")
end

-- 142g: the Binder button pops in; a tour; pin the new card
function Flow:_binder()
	send("Binder")
	local binder = self._interface:GetController("Binder")
	self:_bring("Binder")
	if binder.State ~= "Active" then
		self:_tap(self._hud.TopLeft.Binder, binder, "Every card lives here", "Tap Binder to see the card you just pulled.", "Right")
	end
	if not self._running or binder.State ~= "Active" then
		return
	end
	local page = binder._frame.Binder
	self:_tour(binder, {
		{ Target = page.Groups.Pins, Title = "Pin your best cards", Body = "Pinned cards earn coins every hour, even while you're offline.", Side = "Right" },
		{ Target = page.Page, Title = "Each album is a set", Body = "Fill a set's row to earn its bonus.", Side = "Left" },
		{ Target = page.Groups.List, Title = "Every group you collect", Body = "Your bias's group comes first.", Side = "Right", Button = "NEXT" },
	})
	if not self._running or binder.State ~= "Active" then
		return
	end
	if pinCount() == 0 then
		local spec = { Title = "Pin your new card", Body = "Tap your card, then tap PIN.", Dim = true, Side = "Left", Skip = "Tutorial" }
		self:_say(page.Page, spec)
		-- (the bubble steps aside while a card's detail is open)
		self:_wait(function()
			spec.Hidden = binder._frame.Detail.Visible
			self._coach.Dim.Visible = not spec.Hidden
			return pinCount() > 0 or binder.State ~= "Active"
		end)
		if pinCount() == 0 then
			self:_hide()
			return -- closed without pinning: the passport keeps Binder as the next stop
		end
		task.wait(0.5)
	end
	self:_say(page.Groups.Pins, { Title = "It's earning already!", Body = "Come back later and collect what your pins made.", Button = "NICE!", Dim = true, Block = true, Side = "Right" })
	self:_press(function()
		return binder.State ~= "Active"
	end)
	self:_hide()
	if binder.State == "Active" then
		self._interface:Close("Binder")
	end
	task.wait(0.45)
	self:_stamp("Binder")
end

-- 142h: walk to a stage; how a duel works; keep going or wait there for a rival
function Flow:_stages()
	send("Stages")
	local function there(): Vector3?
		local r = root()
		return if r then nearestStage(r.Position) else placeAt("Stages")
	end
	self:_walk("Stages", there, function()
		return LOCAL_PLAYER:GetAttribute("Stage") ~= nil
	end, "This is where duels happen", "1v1, right here on the street. Follow the trail!")
	if not self._running then
		return
	end
	local duel = self._tutorial._frame.Duel
	for i = 1, 4 do
		duel["Card" .. i].Visible, duel["Card" .. i .. "Shadow"].Visible = false, false
	end
	self:_card("Duel")
	local lines = {
		{ "How a duel works", "Four quick things before your first duel." },
		{ "Guess from a tiny clip", "Stuck? Unlock a longer clip, but it scores less." },
		{ "Seven rounds of songs", "Be the first right answer for a bonus point." },
		{ "The winner takes it all", "Win in a row and your prizes grow." },
	}
	duel.Card4.Line.Text = `The winner takes the stake. The loser still gets {DuelConstants.LOSER_COINS}.`
	for i = 1, 4 do
		local c = duel["Card" .. i]
		c.Visible, duel["Card" .. i .. "Shadow"].Visible = true, true
		Juice.Pop(c, 0.15)
		self:_say(c, { Title = lines[i][1], Body = lines[i][2], Button = "NEXT", Step = { i, 4 }, Side = "Above", Ring = true })
		self:_press()
		if not self._running then
			return
		end
	end
	self:_say(nil, { Title = "Ready for a rival?", Body = "Wait on a stage and anyone who joins plays you. Or keep exploring.", Button = "KEEP GOING", Alt = "Wait for a rival", At = "Top" })
	local choice = self:_press()
	self:_hide()
	self._interface:Close(self._tutorial.Name)
	task.wait(0.45)
	self:_stamp("Stages")
	if choice ~= "Alt" then
		return
	end
	-- waits here: step on, and the route carries on after the duel (or stepping off)
	self:_say(nil, { Title = "Step onto the stage", Body = "Stand on it and wait. I'll be right here after your duel.", Button = "NEVER MIND", At = "Top" })
	self:_press(function()
		return LOCAL_PLAYER:GetAttribute("Stage") ~= nil
	end)
	self:_hide()
	self:_wait(function()
		return LOCAL_PLAYER:GetAttribute("Stage") == nil and LOCAL_PLAYER:GetAttribute("InDuel") == nil and self._interface.ActiveController == nil
	end)
end

-- 142i: the PLAY button pops in; a tour of the modes
function Flow:_play()
	send("Play")
	local play = self._interface:GetController("Play")
	self:_bring("Play")
	if play.State ~= "Active" then
		self:_tap(self._hud.Menu.QuickPlay, play, "Every mode starts here", "Tap PLAY to see them all.", "Above")
	end
	if not self._running or play.State ~= "Active" then
		return
	end
	local f = play._frame
	self:_tour(play, {
		{ Target = { f.Tabs.Solo, f.Tabs.Casual, f.Tabs.Ranked }, Title = "Three ways to play", Body = "Solo is just you. Casual and Ranked match you with a rival.", Side = "Below" },
		{
			Target = function()
				-- the first mode card on the open tab
				local page = f.Pages:FindFirstChild(play._tab or "Casual")
				local best = nil
				for _, c in if page then page:GetChildren() else {} do
					if c:IsA("GuiObject") and c.Visible and not string.find(c.Name, "Shadow") and (not best or c.AbsolutePosition.X < best.AbsolutePosition.X) then
						best = c
					end
				end
				return best
			end,
			Title = "Each card is one mode",
			Body = "It says who you play, what you win, and if your rank is on the line.",
			Side = "Right",
		},
		{ Target = f.Global, Title = "Matchmaking", Body = "On: if nobody here is free, it finds rivals on other servers.", Side = "Below", Button = "NEXT" },
	})
	if not self._running or play.State ~= "Active" then
		return
	end
	self._interface:Close("Play") -- (the next stop is out on the street)
	task.wait(0.45)
	self:_stamp("Play")
end

-- their fan room: the walk to the apartments, WALK IN, Jae shows the editor once, then it's theirs
-- to play with for as long as they like (the stamp when they say they're done, or walk out)
function Flow:_rooms()
	send("Rooms")
	local rooms = self._interface:GetController("Rooms")
	local decorate = self._interface:GetController("Decorate")
	local function inRoom(): number?
		return LOCAL_PLAYER:GetAttribute("InRoom")
	end
	local function home(): boolean
		return inRoom() == LOCAL_PLAYER.UserId
	end
	if not inRoom() then
		self:_walk("Rooms", function()
			return placeAt("FanRooms")
		end, function()
			return rooms.State == "Active" or decorate.State == "Active" or inRoom() ~= nil
		end, "You've got your own room", "Every fan gets one, up in the apartments. Follow the trail!")
		if not self._running then
			return
		end
	end
	if not inRoom() and decorate.State == "Inactive" then
		if rooms.State ~= "Active" then
			self._interface:Open("Rooms")
			self:_opened("Rooms")
		end
		self:_say(rooms._frame.Mine.WalkIn, { Title = "This one's yours", Body = "Tap WALK IN to see it.", Dim = true, Side = "Right", Skip = "Tutorial" })
		-- (closed for a whole second: one screen closes before the next opens, or the room is loading)
		local closedAt = nil
		self:_wait(function()
			if rooms.State ~= "Inactive" or decorate.State ~= "Inactive" then
				closedAt = nil
			else
				closedAt = closedAt or os.clock()
			end
			return inRoom() ~= nil or (closedAt ~= nil and os.clock() - closedAt > 1)
		end)
		self:_hide()
	end
	if not self._running or not inRoom() then
		return -- closed early: the passport keeps Rooms as the next stop
	end
	local bar = self._hud.Room.Bar
	if not home() then
		-- visiting someone else's: theirs comes after
		self:_say(bar.Leave, { Title = "Nice place!", Body = "Now let's see yours. Tap LEAVE.", Side = "Above", Skip = "Tutorial" })
		self:_wait(function()
			return inRoom() == nil or home()
		end)
		self:_hide()
		return
	end
	-- the free pieces (Engine/Passport RoomGift) they haven't put in the room yet
	local function gifts(): { string }
		local ids = {}
		if claimed("RoomGift") then
			local placed = RoomLayout.Counts(RoomLayout.Decode(LOCAL_PLAYER:GetAttribute("RoomLayout")))
			for _, id in Constants.ROOM_GIFT do
				if not placed[id] then
					table.insert(ids, id)
				end
			end
		end
		return ids
	end
	local toured, tried = false, false
	while self._running and home() do
		if decorate._session then
			tried = true
			self:_opened("Decorate")
			if not toured then
				toured = true
				local f = decorate._frame
				local free = gifts()
				if #free > 0 then
					decorate:ShowPieces(free)
				end
				self:_tour(decorate, {
					if #free > 0
						then { Target = f.Catalog, Title = `{#free} free {if #free == 1 then "piece" else "pieces"}, from me!`, Body = "Tap one to put it in your room. The shop's in the tabs above.", Side = "Right" }
						else { Target = f.Catalog, Title = "Furniture for your room", Body = "Tap a piece to add it. New ones cost coins when you save.", Side = "Right" },
					{ Target = f.Hint, Title = "Moving and painting is free", Body = "Drag a piece to move it. Tap it to paint it, or to put your cards on show.", Side = "Above" },
					{ Target = f.Save, Title = "SAVE keeps it", Body = "Have a play! Take as long as you like.", Side = "Above", Button = "LET ME TRY" },
				})
			end
			-- all theirs, until the editor closes (the card picker over it keeps the session)
			self:_wait(function()
				return decorate._session == nil
			end)
			task.wait(0.4)
		elseif not tried then
			self:_say(bar.Edit, { Title = "Welcome home!", Body = if #gifts() > 0 then "I got you some free furniture. Tap EDIT ROOM to place it." else "Friends can visit you here. Tap EDIT ROOM to make it yours.", Dim = true, Side = "Above", Skip = "Tutorial" })
			self:_wait(function()
				return decorate._session ~= nil or not home()
			end)
			self:_hide()
		else
			self:_say(nil, { Title = "Now it feels like home", Body = "Come back any time: the apartments are on the street.", Button = "I'M DONE", Alt = "Keep editing", At = "Top" })
			local pressed = self:_press(function()
				return decorate._session ~= nil or not home()
			end)
			self:_hide()
			if pressed == "Next" then
				break
			elseif pressed == "Alt" then
				self._interface:Open("Decorate")
				self:_wait(function()
					return decorate._session ~= nil or not home()
				end, 8)
			end
		end
	end
	if not self._running then
		return
	end
	self:_stamp("Rooms")
	-- back on the street for the next stop (asked again if the server's ENTER_GAP dropped it)
	for _ = 1, 3 do
		if not self._running or not inRoom() then
			break
		end
		RoomRemote:Fire({ Action = "Leave" })
		self:_wait(function()
			return inRoom() == nil
		end, 2.5)
	end
end

-- 142k: the Events button pops in; a tour
function Flow:_events()
	send("Events")
	local events = self._interface:GetController("Events")
	self:_bring("Events")
	if events.State ~= "Active" then
		self:_tap(self._hud.Buttons.Events, events, "One more place!", "Tap Events: there's something new every week.", "Left")
	end
	if not self._running or events.State ~= "Active" then
		return
	end
	local f = events._frame
	self:_tour(events, {
		{ Target = f.List, Title = "Something new every week", Body = "Events come and go. This is where you'll find what's on.", Side = "Right" },
		{
			Target = function()
				return if f.Panel.Missions.Visible then f.Panel.Missions else f.Panel
			end,
			Title = "Missions",
			Body = "Do these as you play to earn the event's currency.",
			Side = "Left",
		},
		{ Target = f.Panel.Tabs, Title = "The event shop", Body = "Spend it here on things you can only get during the event.", Side = "Below", Button = "NEXT" },
	})
	if not self._running then
		return
	end
	if events.State == "Active" then
		self._interface:Close("Events")
		task.wait(0.45)
	end
	self:_stamp("Events")
end

-- 142l: the booklet in gold, the rewards, the whole HUD back
function Flow:_done()
	self:_showBar(false)
	self._collected = claimed("Onboard") -- (before this run's OnboardDone claims it)
	SettingsRemote:Fire({ Action = "OnboardDone" })
	local choice = self:_passport(true)
	self._interface:Close(self._tutorial.Name)
	task.wait(0.4)
	self:_calm(false)
	if choice == "FindRival" then
		task.delay(0.2, function()
			QueueRemote:Fire("Search") -- a background duel search (HUDController/Search's pill)
		end)
	end
end

-- ----------------------------------- Run ----------------------------------- --

local STEPS = {
	Packs = Flow._packs,
	Binder = Flow._binder,
	Stages = Flow._stages,
	Play = Flow._play,
	Rooms = Flow._rooms,
	Events = Flow._events,
}

-- replay: Settings → Replay tutorial, the whole route again (stamps already claimed pay nothing)
function Flow:Start(replay: boolean?)
	if self._running then
		return
	end
	self._running = true
	self._token += 1
	local token = self._token
	self._visited = {}
	self._replay = replay == true
	LOCAL_PLAYER:SetAttribute("Onboarding", true)
	self:_calm(true)
	task.spawn(function()
		local fresh = not self:_has("Guess")
		if fresh then
			task.spawn(self._findSong, self)
			if not self:_arrival() then
				self:Skip()
				return
			end
			if not self:_alive(token) then
				return
			end
			self:_guess()
		end
		if not self:_alive(token) then
			return
		end
		if self:_nextStop() then
			if self:_passport(false) ~= "Go" or not self:_alive(token) then
				return
			end
			self._interface:Close(self._tutorial.Name)
			task.wait(0.45)
		end
		self:_showBar(true)
		-- each stop in order; one left undone (a screen closed early) comes round again
		local tries = 0
		while self:_alive(token) and tries < 14 do
			local key = self:_nextStop()
			if not key then
				break
			end
			tries += 1
			self:_paintBar(key)
			STEPS[key](self)
		end
		if self:_alive(token) then
			self:_done()
			self:_finish()
		end
	end)
end

function Flow:_finish()
	self._token += 1
	self._running = false
	if self._song then
		self._song.Snippet:Destroy() -- (loaded, but the guess never came)
		self._song = nil
	end
	self:_hide()
	self:_trail(nil, nil)
	self:_showBar(false)
	self:_calm(false)
	local camera = workspace.CurrentCamera
	if camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
	LOCAL_PLAYER:SetAttribute("Onboarding", nil)
end

function Flow:Skip()
	if not self._running then
		return
	end
	self:_finish()
	SettingsRemote:Fire({ Action = "OnboardDone", Skipped = true })
	if self._interface.ActiveController == self._tutorial then
		self._interface:Close(self._tutorial.Name)
	end
end

function Flow:Destroy()
	self:_finish()
	for _, c in self._connections do
		c:Disconnect()
	end
	for _, d in self._dots do
		d:Destroy()
	end
	self._folder:Destroy()
end

return Flow
