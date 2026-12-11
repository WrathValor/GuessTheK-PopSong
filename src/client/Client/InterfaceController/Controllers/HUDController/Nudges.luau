--| Nudges
-- One-time lobby hints, after the tutorial, as a spotlight (design board "Lobby nudge C"):
-- the lobby dims except the button (HUD.NudgeSpot: Top / Bottom / Left / Right panels that
-- swallow clicks, and a yellow Ring), and the HUD's speech bubble (HUD.Nudge: Shadow, Bubble
-- with Title / Body / GotIt (+ its PadIcon), and a tail: Arrow, a cream square turned 45° under
-- the bubble's edge, and Join over the outline there) points at it. The lit button still works.
--   Money    – the first time the coins reach a gen pack's price (AlbumConstants.GEN_PACK_COST): points at Packs
--   Rewards  – the first time a level reward or a quest is ready to claim (not the daily login
--              or the group reward, so it can't fire the moment you join): points at Rewards
--   Tickets  – the first time you hold a roll ticket: points at Packs (a ticket opens one)
--   FreePacks – the first time 2+ free packs are waiting: says they refill on a clock (players
--              thought packs only came from duels): points at Packs
--   PacksFull – the free packs are full, so the refill clock has stopped: points at Packs. Not
--              saved: at most once a session (Session = true), and never in the same session
--              as FreePacks.
-- Each shows once per player (Settings.Hints, saved through SettingsService "HintSeen"): it
-- goes on Got it (A on a controller) or when the button it points at is opened. One at a
-- time; the other waits. The bubble sits in the HUD, so it slides away with it.
-- A nudge never comes over a pop-up: it waits until no screen is open and the lobby has been
-- quiet for QUIET seconds (the join pop-ups, daily login then What's New, go first).
--   local nudges = Nudges.new(hud, janitor, interface)
--   nudges:RewardsEarned(n)   -- RewardsController (via HUD:SetRewardsBadge): quests + levels ready
--   nudges:Opened(name)       -- HUD: the player opened "Albums" / "Rewards"
--   nudges:FreePacks(n, cap)  -- HUD (its badge ticker): free packs ready now, and how many fit

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local PadBinds = require(ReplicatedStorage.Modules.UI.PadBinds)

local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")

-- --------------------------------- Tables --------------------------------- --
local GAP = 18 -- design px between the bubble's pointer and the button it points at
local SPOT_PAD = 8 -- design px of lit space around the button
local FAR = 4000 -- the dim panels reach this far past the canvas (wide screens)
local QUIET = 3 -- seconds with no screen open before a nudge shows

-- "every 2 hours" / "every 1 h 45 min" (the Refill upgrade takes minutes off)
local function every(seconds: number): string
	local h, m = seconds // 3600, (seconds % 3600) // 60
	if m == 0 then
		return if h == 1 then "every hour" else `every {h} hours`
	end
	return if h == 0 then `every {m} min` else `every {h} h {m} min`
end

local function refillText(): string
	local lv = Upgrades.Levels(PlayerData)
	return every(Upgrades.RefillSeconds(lv))
end

-- what each nudge says and where it points: Side "Below" (bubble under the button, tail up),
-- "Above" (bubble over it, tail down) or "Right" (bubble beside it, tail left). Title / Body
-- can be functions of the nudge's state (self._packs: { Ready, Cap }), read as it shows.
local NUDGES = {
	Money = {
		Title = "You can open a pack!",
		Body = "Packs are full of photocards for your binder. Tap <b>Packs</b> to open one.",
		Target = function(hud)
			return hud.TopLeft.Packs
		end,
		Side = "Right", -- (v3: the tile is on the left edge)
		Opens = "Albums",
	},
	Rewards = {
		Title = "Rewards to claim!",
		Body = "You levelled up or finished a quest. Collect coins, tickets and more in <b>Quests</b>.",
		Target = function(hud)
			return hud.TopLeft.Quests
		end,
		Side = "Right",
		Opens = "Rewards",
	},
	Tickets = {
		Title = "You've got a free pack!",
		Body = "A ticket opens a pack for free. Tap <b>Packs</b> to use it.",
		Target = function(hud)
			return hud.TopLeft.Packs
		end,
		Side = "Right", -- (v3: the tile is on the left edge)
		Opens = "Albums",
	},
	FreePacks = {
		Title = function(packs)
			return `{packs.Ready} free packs ready!`
		end,
		Body = function(packs)
			return `You get a free pack {refillText()}, saved up to {packs.Cap}. No duels needed: tap <b>Packs</b> to open them.`
		end,
		Target = function(hud)
			return hud.TopLeft.Packs
		end,
		Side = "Right",
		Opens = "Albums",
	},
	PacksFull = {
		Title = "Your free packs are full!",
		Body = function(packs)
			return `{packs.Ready} free packs are waiting. The refill only runs below {packs.Cap}, so open some to start it again. Tap <b>Packs</b>.`
		end,
		Target = function(hud)
			return hud.TopLeft.Packs
		end,
		Side = "Right",
		Opens = "Albums",
		Session = true,
	},
}

-- ---------------------------------- Class --------------------------------- --
local Nudges = {}
Nudges.__index = Nudges

local function get(path, fallback)
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else fallback
end

local function seen(id: string): boolean
	local ok, v = pcall(PlayerData.Settings.Hints.Has, id)
	return ok and v == true
end

function Nudges.new(hud, janitor, interface)
	local self = setmetatable({}, Nudges)
	self._hud = hud
	self._interface = interface
	self._frame = hud:WaitForChild("Nudge")
	self._frame.Visible = false
	self._spot = hud:WaitForChild("NudgeSpot")
	self._spot.Visible = false
	self._queue = {} :: { string }
	self._showing = nil :: string?
	self._done = {} :: { [string]: boolean } -- marked this session (the save catches up a moment later)
	self._packs = { Ready = 0, Cap = AlbumConstants.FREE_PACK_CAP }

	local bubble = self._frame.Bubble
	janitor:Add(bubble.GotIt.Activated:Connect(function()
		self:_dismiss()
	end))

	-- Money: the coins reaching a pack's price
	janitor:Add(PlayerData.Currencies.Won.Observe(function(coins: number)
		if coins >= AlbumConstants.GEN_PACK_COST then
			self:_want("Money")
		end
	end))
	-- Tickets: holding one for the first time
	for id, path in { Tickets = PlayerData.Inventory.Tickets } do
		janitor:Add(path.Observe(function(n: number)
			if (n or 0) > 0 then
				self:_want(id)
			end
		end))
	end
	-- the onboarding finishing (or skipped) lets a waiting nudge through
	janitor:Add(PlayerData.Settings.Onboard.Observe(function()
		self:_next()
	end))
	return self
end

function Nudges:RewardsEarned(n: number)
	if n > 0 then
		self:_want("Rewards")
	end
end

-- free packs ready now (Albums.FreePacks) and the stash's size (Upgrades.StashCap)
function Nudges:FreePacks(ready: number, cap: number)
	self._packs.Ready, self._packs.Cap = ready, cap
	if ready >= 2 then
		self:_want("FreePacks")
	end
	-- (the first explainer covers a full stash too, so not both in one session)
	if ready >= cap and not (self._showing == "FreePacks" or table.find(self._queue, "FreePacks") or self._done.FreePacks) then
		self:_want("PacksFull")
	end
end

-- the player opened a screen: a nudge pointing at it has done its job
function Nudges:Opened(name: string)
	if self._showing and NUDGES[self._showing].Opens == name then
		self:_dismiss(true)
	end
end

function Nudges:_want(id: string)
	if self._done[id] or (not NUDGES[id].Session and seen(id)) or self._showing == id or table.find(self._queue, id) then
		return
	end
	table.insert(self._queue, id)
	self:_next()
end

-- no screen open (pop-ups, menus), in the lobby's gameplay mode, and not in a fan room (a nudge
-- there landed on top of the room the moment you saved it)
function Nudges:_free(): boolean
	if game:GetService("Players").LocalPlayer:GetAttribute("InRoom") ~= nil then
		return false
	end
	local i = self._interface
	return i == nil or (i.Mode == "Gameplay" and i.ActiveController == nil)
end

function Nudges:_next()
	if self._showing or #self._queue == 0 or get(PlayerData.Settings.Onboard, "") ~= "Done" then
		return
	end
	if self._waiting then
		return -- already waiting for the lobby to be free
	end
	-- wait until nothing has been open for QUIET seconds, so pop-ups always go first
	self._waiting = true
	task.spawn(function()
		local quietSince = os.clock()
		while true do
			task.wait(0.5)
			if not self:_free() then
				quietSince = os.clock()
			elseif os.clock() - quietSince >= QUIET then
				break
			end
		end
		self._waiting = false
		if self._showing or #self._queue == 0 then
			return
		end
		self:_take()
	end)
end

function Nudges:_take()
	local id = table.remove(self._queue, 1)
	if self._done[id] or (not NUDGES[id].Session and seen(id)) then
		if #self._queue > 0 then
			return self:_take()
		end
		return
	end
	self:_show(id)
end

-- ---------------------------------- Showing ------------------------------- --

function Nudges:_show(id: string)
	local nudge = NUDGES[id]
	local frame, bubble = self._frame, self._frame.Bubble
	self._showing = id
	bubble.Title.Text = if type(nudge.Title) == "function" then nudge.Title(self._packs) else nudge.Title
	bubble.Body.Text = if type(nudge.Body) == "function" then nudge.Body(self._packs) else nudge.Body
	self:_place()
	frame.Visible = true
	self._spot.Visible = true
	Juice.Pop(bubble, 0.12) -- (the bubble, not the frame: Pop re-anchors what it pops, and the frame is placed by its corner)
	Sounds.Play("Notify", { Volume = 0.75 })

	-- the button it points at moves with the HUD (slides, screen size): follow it
	self._follow = RunService.RenderStepped:Connect(function()
		self:_place()
	end)
	self._unpad = PadBinds.Bind("Nudge", {
		{ Key = Enum.KeyCode.ButtonA, Chip = bubble.GotIt, Run = function()
			self:_dismiss()
		end },
	})
end

-- puts the bubble beside / above its button, in the HUD canvas's design px
function Nudges:_place()
	local id = self._showing
	if not id then
		return
	end
	local nudge = NUDGES[id]
	local hud, frame = self._hud, self._frame
	local target = nudge.Target(hud)
	local scale = hud:FindFirstChildOfClass("UIScale")
	local s = if scale and scale.Scale > 0 then scale.Scale else 1
	local origin = hud.AbsolutePosition
	local pos = (target.AbsolutePosition - origin) / s
	local size = target.AbsoluteSize / s
	-- (measured, not read off Size: the size may be set in scale or in offset)
	local w, h = frame.AbsoluteSize.X / s, frame.AbsoluteSize.Y / s
	-- the bubble sits over / under the button, as centred on it as the screen allows; the tail
	-- points at the button's middle (kept clear of the bubble's rounded corners)
	-- kept on the real screen (the canvas is centred and the corner groups are pinned to the
	-- screen's edges, so the canvas's own 0–1280 isn't what's visible)
	local screen = (hud:FindFirstAncestorWhichIsA("ScreenGui") :: ScreenGui).AbsoluteSize
	local left, right = -origin.X / s + 10, (screen.X - origin.X) / s - 10
	local top, bottom = -origin.Y / s + 10, (screen.Y - origin.Y) / s - 10
	local join = frame.Join
	if nudge.Side == "Below" then
		local centre = pos.X + size.X / 2
		local x = math.clamp(centre - w / 2, left, math.max(left, right - w))
		local tailX = math.clamp(centre - x, 28, w - 28)
		frame.Position = UDim2.fromOffset(x, pos.Y + size.Y + GAP)
		frame.Arrow.Position = UDim2.fromOffset(tailX, 0)
		join.Size = UDim2.fromOffset(24, 8)
		join.Position = UDim2.fromOffset(tailX, 2)
	elseif nudge.Side == "Above" then
		local centre = pos.X + size.X / 2
		local x = math.clamp(centre - w / 2, left, math.max(left, right - w))
		local tailX = math.clamp(centre - x, 28, w - 28)
		frame.Position = UDim2.fromOffset(x, pos.Y - GAP - h)
		frame.Arrow.Position = UDim2.fromOffset(tailX, h)
		join.Size = UDim2.fromOffset(24, 8)
		join.Position = UDim2.fromOffset(tailX, h - 2)
	else -- Right
		local middle = pos.Y + size.Y / 2
		local y = math.clamp(middle - h / 2, top, math.max(top, bottom - h))
		local tailY = math.clamp(middle - y, 24, h - 24)
		frame.Position = UDim2.fromOffset(pos.X + size.X + GAP, y)
		frame.Arrow.Position = UDim2.fromOffset(0, tailY)
		join.Size = UDim2.fromOffset(8, 24)
		join.Position = UDim2.fromOffset(2, tailY)
	end

	-- the spotlight: four dim panels around the button (padded), and the ring on its edge
	local spot = self._spot
	local x0, y0 = pos.X - SPOT_PAD, pos.Y - SPOT_PAD
	local x1, y1 = pos.X + size.X + SPOT_PAD, pos.Y + size.Y + SPOT_PAD
	spot.Top.Position, spot.Top.Size = UDim2.fromOffset(-FAR, -FAR), UDim2.fromOffset(1280 + FAR * 2, FAR + y0)
	spot.Bottom.Position, spot.Bottom.Size = UDim2.fromOffset(-FAR, y1), UDim2.fromOffset(1280 + FAR * 2, 720 + FAR - y1)
	spot.Left.Position, spot.Left.Size = UDim2.fromOffset(-FAR, y0), UDim2.fromOffset(FAR + x0, y1 - y0)
	spot.Right.Position, spot.Right.Size = UDim2.fromOffset(x1, y0), UDim2.fromOffset(1280 + FAR - x1, y1 - y0)
	spot.Ring.Position, spot.Ring.Size = UDim2.fromOffset(x0, y0), UDim2.fromOffset(x1 - x0, y1 - y0)
end

function Nudges:_dismiss(quiet: boolean?)
	local id = self._showing
	if not id then
		return
	end
	self._showing = nil
	self._done[id] = true
	if not NUDGES[id].Session then
		SettingsRemote:Fire({ Action = "HintSeen", Id = id })
	end
	if self._follow then
		self._follow:Disconnect()
		self._follow = nil
	end
	if self._unpad then
		self._unpad()
		self._unpad = nil
	end
	self._frame.Visible = false
	self._spot.Visible = false
	if not quiet then
		Sounds.Play("Click")
	end
	-- the next one waits a beat, so two don't land on top of each other
	task.delay(1.5, function()
		self:_next()
	end)
end

return Nudges
