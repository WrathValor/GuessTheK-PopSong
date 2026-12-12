--| EncoreController ("Encore")
-- Encore Run (design boards "127 · Encore Run" and "127b · run over"; the server side is
-- Engine/RapidService's "Encore" mode, tuned by DuelConstants.ENCORE). Opened from PLAY › Encore
-- Run (PlayController), anywhere on the street.
-- A run: you run down a copy of the high street (./Runner, on this client only). A clip plays and
-- a gate comes up with four song titles, one a lane; A / D, the arrows, a swipe or the ‹ › buttons
-- switch lanes, and the lane you're in as you pass the gate is your answer. The server says if it
-- was right: right adds to the combo (coins like Rapid Fire), wrong costs a heart and you
-- stumble. Every few right answers the run speeds up and the clips get shorter (ENCORE.LEVELS).
-- A lilac ghost of your best run is a few steps ahead until you beat it. The last heart ends
-- the run: the run-over card shows the gates against your best, the coins and XP, today's cap,
-- this week's board, and RUN AGAIN (one tap) or Back to street.
-- Clips load a batch ahead (RapidController/SongBatch); one that won't load is swapped by the
-- server for another song ("Swapped"): a gate already up gets the new titles and clip.
-- Races (Open("Encore", { Race = true, Ranked? }) from PLAY › Encore Race / Ranked Encore; the
-- server side is Engine/RaceService on RaceRemote): the "Race found" card finds the race and shows
-- who's in and what each place is worth; the run is the same run (the songs are the race's), with
-- your place (and the SP it's worth now) where the gates go and the standings in the strip under
-- the top bar; out of hearts, you
-- wait for the others; then the result card: places, Encore SP (ranked), coins / XP / combo, RACE
-- AGAIN or Back to Play.
-- The answer bar (bottom middle, board "139a") shows the gate's four songs (title, artist) as lane
-- tiles with their shapes, as soon as its clip starts: the gate shows only the shapes until it's
-- close (./Runner), so you find your shape early. Yours lifts with YOU (LOCKED IN as you pass,
-- until the next gate's songs). In a race the rivals run
-- beside you as see-through ghosts with their name and rank (./Runner); the server only says
-- which lane a rival took at a gate once you've passed it too ("Picks"), then their ghost moves
-- over, their tag shows the lane and rank-colour dots go on that sign and tile.
-- The top bar (boards "138a/b", ./Build.Top) joins the gates / place, the clip ring and the combo
-- and coins in one capsule, with your best (solo) or the standings (race) in the ink strip under it.
-- The UI lives in Studio (Interface.Frames.Encore, built by ./Build.Encore and ./Build.Race; the
-- track kit is ReplicatedStorage.Assets.EncoreRun, built by ./Build.Track).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local RankResult = require(ReplicatedStorage.Modules.UI.RankResult)
local DelaText = require(ReplicatedStorage.Modules.UI.DelaText)
local SongBatch = require(script.Parent.RapidController.SongBatch)
local BackgroundMusic = require(script.Parent.Parent.Parent.BackgroundMusic) -- Client/BackgroundMusic
local Runner = require(script.Runner)

local LOCAL_PLAYER = Players.LocalPlayer
local RapidRemote = Bridgenet.ReferenceBridge("RapidRemote")
local RaceRemote = Bridgenet.ReferenceBridge("RaceRemote")
local RAPID = DuelConstants.RAPID
local ENCORE = DuelConstants.ENCORE
local PRELOAD = 5 -- songs loaded ahead of the one playing
local NEXT_GAP = 0.35 -- seconds after an answer before the next clip starts
local OVER_DELAY = 1.3 -- seconds the stumble plays before the run-over card
local BAR_LIFT = 8 -- px your lane's tile rises
local STEER = "EncoreSteer"

local C = Color3.fromHex
local HEART = { On = C("FF5A4E"), Off = C("EFE7D4") }
local PIP = { On = C("A7E9B8"), Off = C("EFE7D4") }
local TICK_OFF = C("D6CCB8") -- the clip ring's spent ticks
local BAR = { Clip = C("FFE07A"), Gate = C("FF9EC4"), Full = C("A7E9B8"), Over = C("FFB4A8") }
local POP = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local RUNNER_COLOURS = { C("FF9EC4"), C("9ED8F5"), C("A7E9B8"), C("FFE07A") } -- (Build.RUNNER_COLOURS)
local PLACES = { "1st", "2nd", "3rd", "4th" }
local GOOD, BAD = C("2E8A4A"), C("C2362C")
local SP_UP = C("1F6B38") -- the top bar's SP right now (on cream)
local INK, CREAM = C("1E1B2E"), C("FBF7F0")

local function comma(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- the ENCORE.LEVELS row for this many right answers (its index, clip, gate time, speed)
local GATE_SPARE = 3 -- s the song may run past the gate's due time before it stops by itself

local function level(right: number): (number, number, number, number)
	local at = 1
	for i, row in ENCORE.LEVELS do
		if right >= row[1] then
			at = i
		end
	end
	local row = ENCORE.LEVELS[at]
	return at, row[2], row[3], row[4]
end

local function tween(obj: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local t = TweenService:Create(obj, info, goal)
	t:Play()
	return t
end

local function pop(scale: UIScale, from: number?)
	scale.Scale = from or 1.5
	tween(scale, POP, { Scale = 1 })
end

local Encore = {}
Encore.__index = Encore

function Encore.new()
	local self = setmetatable({}, Encore)
	self.Name = "Encore"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._run = Janitor.new() -- one run's connections and delays
	self._batch = SongBatch.new(PRELOAD)
	self._songs = self._batch.Songs -- (the batch's tables: slot → song / clip)
	self._snips = self._batch.Snips
	self._live = false -- a run is going (Start sent, no End yet)
	return (self :: any) :: UITypes.Controller
end

function Encore:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Encore")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	self._runner = Runner.new()
	local run, card = self._frame.Run, self._frame.Over.Card
	self._top = run.Top
	DelaText.Bind(run.Top) -- the bar's numbers and hint keep their Dela letters
	self._janitor:Add(run.Left.Activated:Connect(function()
		self:_steer(-1)
	end))
	self._janitor:Add(run.Right.Activated:Connect(function()
		self:_steer(1)
	end))
	self._janitor:Add(run.Top.Close.Activated:Connect(function()
		if self._race and self._race.Searching then
			self:_cancelSearch()
			self._interface:Close()
		elseif self._live and self._race then
			-- out of a race in one press: straight back to the street (Deactivate sends the
			-- Leave), not waiting for the others to finish. The race still places them last.
			local ranked = self._race.Ranked
			self._interface:Close()
			local hud = self._interface:GetController("HUD") :: any
			if hud and hud.Toast then
				hud:Toast(if ranked then "You left the race · it counts as last place for Encore SP" else "You left the race")
			end
		elseif self._live then
			self._leaving = true
			RapidRemote:Fire({ Action = "Leave" }) -- the card comes back with End
		else
			self._interface:Close()
		end
	end))
	self._janitor:Add(card.Again.Activated:Connect(function()
		self:_begin()
	end))
	self._janitor:Add(card.Back.Activated:Connect(function()
		self._interface:Close()
	end))
	self._janitor:Add(RapidRemote:Connect(function(packet)
		self:_onPacket(packet)
	end), "Disconnect")
	-- races
	local race = self._frame:FindFirstChild("Race")
	if race then
		DelaText.Bind(race.Found) -- the "Race found" card's headings keep their Dela letters
		self._janitor:Add(race.Search.Card.Cancel.Activated:Connect(function()
			self:_cancelSearch()
			self._interface:Close()
		end))
		self._janitor:Add(race.Search.Card.Hide.Activated:Connect(function()
			self:_hideSearch()
		end))
		self._janitor:Add(race.Result.Card.Again.Activated:Connect(function()
			self:_begin()
		end))
		self._janitor:Add(race.Result.Card.Back.Activated:Connect(function()
			self._interface:Open("Play")
		end))
		self._janitor:Add(RaceRemote:Connect(function(packet)
			self:_onRace(packet)
		end), "Disconnect")
	end
	-- a swipe on a phone switches lanes too
	self._janitor:Add(UserInputService.TouchSwipe:Connect(function(direction, _, processed)
		if processed then
			return
		end
		if direction == Enum.SwipeDirection.Left then
			self:_steer(-1)
		elseif direction == Enum.SwipeDirection.Right then
			self:_steer(1)
		end
	end))
	self._janitor:Add(function()
		self._run:Destroy()
	end, true)
end

-- [[ A run ]]

function Encore:_clear()
	self._run:Cleanup()
	self._batch:Clear()
	self._waiting = nil
	self._index = 0
	self._gate = nil
	self._picked = nil
	self._lockedLane = nil
	self._barIndex = nil
	self._right = 0
	self._combo = 0
	self._hearts = ENCORE.HEARTS
	self._coins = 0
	self._best = 0
	self._cheered = false
	self._leaving = false
	self._token = (self._token or 0) + 1 -- stops an end card still animating
end

function Encore:_begin()
	self:_clear()
	local frame = self._frame
	frame.Run.Visible = true
	frame.Over.Visible = false
	frame.Run.Loading.Visible = true
	frame.Run.Loading.Text = "Loading songs…"
	frame.Run.Countdown.Visible = false
	frame.Run.Sticker.Visible = false
	frame.Run.Flash.BackgroundTransparency = 1
	self:_showRace()
	self:_paint()
	self:_paintAnswers(0, {})
	if self._race then
		-- the server starts the run once the race is found and counted down
		self._race.Searching = true
		self._race.Id = nil
		self._race.Rows = nil
		self._race.Run = nil
		self._race.Over = nil
		self._race.Gone = nil
		self._race.Hidden = nil
		self._race.Started = os.clock()
		self._race.Found = 1
		self._race.Progress = nil
		self:_searching()
		RaceRemote:Fire({ Action = "Find", Ranked = self._race.Ranked })
		return
	end
	self._live = true
	RapidRemote:Fire({ Action = "Start", Mode = "Encore" })
end

function Encore:_onPacket(packet)
	-- (closing: a run's End still on its way, after a race was left, is for nobody)
	if type(packet) ~= "table" or self.State == "Inactive" or self.State == "Deactivating" then
		return
	end
	local m = packet.Message
	if m == "Start" then
		if packet.Mode ~= "Encore" or (packet.Race == true) ~= (self._race ~= nil) then
			return
		end
		if self._race then
			self._live = true
			self._race.Searching = false
			self._frame.Race.Found.Visible = false
			self._frame.Race.Search.Visible = false
			self._frame.Run.Visible = true
			self:_pill("Stopped")
		end
		self._best = tonumber(packet.Best) or 0
		self._hearts = tonumber(packet.Hearts) or ENCORE.HEARTS
		self._runner:Begin(if self._race then 0 else self._best) -- (no ghost of your best in a race: the rivals run beside you)
		if self._race then
			self._runner:SetRivals(self:_rivals())
		end
		self:_add(packet.Songs)
		self:_paint()
		-- tell the server once the first clip can play (or its swap's has)
		self._run:Add(task.spawn(function()
			self._batch:WaitReady(1, RAPID.READY_TIMEOUT)
			RapidRemote:Fire({ Action = "Ready" })
		end), true)
	elseif m == "Go" then
		self._frame.Run.Loading.Visible = false
		self._runner:StartRivals()
		self._run:Add(task.spawn(function()
			self:_countdown()
		end), true)
		self:_tick()
	elseif m == "Result" then
		self:_result(packet)
	elseif m == "Swapped" and type(packet.Song) == "table" then
		-- a clip that wouldn't load: a new song in its slot; the gate up for it gets the new
		-- titles and the new clip plays
		self._batch:Replace(packet.Song)
		if packet.Song.Index == self._index and self._live and self._gate and not self._gate.Crossed then
			self._runner:SetOptions(self._gate, packet.Song.Options)
			self:_paintAnswers(self._index, packet.Song.Options)
			self._clipAt = os.clock()
			local snip = self._snips[self._index]
			if snip then
				snip:Play(self._gateTime + GATE_SPARE, true) -- (from its chorus, until the gate)
			end
		end
	elseif m == "End" then
		if packet.Mode == "Encore" and self._race then
			self:_raceOut(packet.Run or {})
		elseif packet.Mode == "Encore" then
			self:_end(packet.Run or {})
		end
	elseif m == "Busy" then
		self._live = false
		Sounds.Play("Wrong")
		self._interface:Close()
		local hud = self._interface:GetController("HUD") :: any
		if hud and hud.Toast then
			hud:Toast(packet.Text or "Can't start Encore Run right now")
		end
	end
end

function Encore:_countdown()
	local count = self._frame.Run.Countdown
	count.Visible = true
	for _, n in { "3", "2", "1", "GO!" } do
		count.Label.Text = n
		pop(count.Pop, 1.8)
		Sounds.Play(if n == "GO!" then "GameStart" else "Countdown")
		if n == "GO!" then
			local _, _, _, speed = level(0)
			self._runner:SetSpeed(speed)
			self._crowd = Sounds.Loop("FansCrowd", { Volume = 0.25, FadeIn = 1 })
			self._run:Add(function()
				if self._crowd then
					self._crowd(0.5)
					self._crowd = nil
				end
			end, true)
			self:_next(1)
		end
		task.wait(0.6)
	end
	count.Visible = false
end

-- new songs from the server: kept, and the next few loaded
function Encore:_add(songs)
	self._batch:Add(songs)
	self:_preload()
	-- a gate waiting on a song that's only just come
	if self._waiting and self._songs[self._waiting] then
		local i = self._waiting
		self._waiting = nil
		self:_next(i)
	end
end

function Encore:_preload()
	self._batch:Preload(math.max(1, self._index))
end

-- song i: its gate goes up ahead (one gate time away at this speed) and its clip plays
function Encore:_next(index: number)
	if not self._live then
		return
	end
	local song = self._songs[index]
	if not song then
		self._waiting = index
		return
	end
	if self._index ~= index then
		self._batch:Drop(self._index, 0.2)
	end
	self._index = index
	self._picked = nil
	local _, clip, gap, speed = level(self._right)
	self._runner:SetSpeed(speed)
	self._clip = clip
	self._clipAt = os.clock()
	self._gate = self._runner:PlaceGate(speed * gap, song.Options, function(lane)
		self:_cross(index, lane)
	end, index)
	self._gateTime = gap
	self._runner:HideRivalLanes()
	-- the answer bar: this gate's songs, as its clip starts (the far gate shows only the shapes)
	self:_paintAnswers(index, song.Options)
	self:_preload()
	local snip = self._snips[index]
	if snip then
		-- from the chorus, and it keeps going until you pass the gate (_cross cuts it); the
		-- spare covers a gate that's late on screen
		snip:Play(self._gateTime + GATE_SPARE, true)
	end
end

-- you passed song i's gate in this lane: that's the answer
function Encore:_cross(index: number, lane: number)
	if not self._live or index ~= self._index then
		return
	end
	local song = self._songs[index]
	local opt = song and song.Options[lane]
	self._picked = lane
	self._lockedLane = lane
	-- the song stops as you pass the gate
	local snip = self._snips[index]
	if snip then
		snip:FadeOut(0.12)
	end
	RapidRemote:Fire({ Action = "Guess", Index = index, Id = if opt then opt.Id else "" })
end

function Encore:_result(packet)
	if not self._live then
		return
	end
	local song = self._songs[packet.Index]
	local rightLane = nil
	for i, opt in (song and song.Options or {}) do
		if opt.Id == packet.Answer then
			rightLane = i
		end
	end
	local snip = self._snips[packet.Index]
	if snip and snip.Sound then
		TweenService:Create(snip.Sound, TweenInfo.new(0.15), { Volume = snip.Sound.Volume * 0.15 }):Play()
	end
	local before = select(1, level(self._right))
	self._right = tonumber(packet.Right) or self._right
	self._combo = tonumber(packet.Streak) or 0
	self._hearts = tonumber(packet.Hearts) or self._hearts
	self._coins = tonumber(packet.Coins) or self._coins
	self._runner:Answer(self._gate, self._picked or 0, rightLane)
	self._runner:SetCleared(self._right)
	local run = self._frame.Run
	if packet.Correct then
		Sounds.Play("Correct", { Volume = 1.6, Pitch = 1 + math.min(self._combo, 20) * 0.015 })
		pop(self._top.Bar.Capsule.Combo.Stack.Pop, 1.35)
		local after = select(1, level(self._right))
		if self._best > 0 and self._right == self._best + 1 and not self._cheered then
			self._cheered = true
			self:_sticker("NEW BEST!", C("B9A6FF"))
			Sounds.Play("FansCheer", { Volume = 0.5 })
		elseif after > before then
			self:_sticker("SPEED UP!", C("A7E9B8"))
			Sounds.Play("LevelUp", { Volume = 0.6 })
		end
	else
		Sounds.Play("NotifyError", { Volume = 2 })
		Sounds.Play("Heartbeat", { Volume = 0.8 })
		local flash = run.Flash
		flash.BackgroundTransparency = 0.55
		tween(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 })
	end
	self:_paint()
	self:_add(packet.More)
	if self._hearts > 0 then
		local nextIndex = packet.Index + 1
		self._run:Add(task.delay(NEXT_GAP, function()
			self:_next(nextIndex)
		end), true)
	end
end

-- the answer bar's tiles: the gate's four titles, no rivals' dots yet
function Encore:_paintAnswers(index: number, options: { any })
	self._barIndex = index
	self._lockedLane = nil
	local bar = self._frame.Run.Answers
	for i = 1, 4 do
		local tile = bar["Slot" .. i].Tile
		local opt = options[i]
		tile.Title.Text = if opt then opt.Name else ""
		tile.Artist.Text = if opt then string.upper(opt.Artist or "") else ""
		for _, dot in tile.Picks:GetChildren() do
			if dot:IsA("GuiObject") then
				dot.Visible = false
			end
		end
		if index == 0 then
			-- a new run, before its first gate: nobody's lane lifted yet (the last run's may still be)
			local slot = bar["Slot" .. i]
			slot.Position = slot:GetAttribute("Home") or slot.Position
			tile.UIStroke.Thickness = 3
			slot.Tag.Visible = false
		end
	end
end

-- a rank-colour dot on a tile of the answer bar (a rival took that lane at the gate it shows)
function Encore:_answerDot(index: number, lane: number, colour: Color3)
	if self._barIndex ~= index or lane < 1 or lane > 4 then
		return
	end
	local picks = self._frame.Run.Answers["Slot" .. lane].Tile.Picks
	for d = 1, 3 do
		local dot = picks:FindFirstChild("Dot" .. d)
		if dot and not dot.Visible then
			dot.BackgroundColor3 = colour
			dot.Visible = true
			return
		end
	end
end

function Encore:_sticker(label: string, colour: Color3)
	local s = self._frame.Run.Sticker
	s.Label.Text = label
	s.BackgroundColor3 = colour
	s.Visible = true
	pop(s.Pop, 2)
	local token = self._token
	task.delay(1.1, function()
		if self._token == token and s.Label.Text == label then
			s.Visible = false
		end
	end)
end

function Encore:_steer(dir: number)
	if self._live and self._runner.Running and self._runner:Move(dir) then
		Sounds.Play("Hover", { Pitch = if dir < 0 then 0.9 else 1.1 })
	end
end

-- the top bar: the gates and hearts (solo), the combo and the coins, the strip's bar to your best
function Encore:_paint()
	local bar = self._top.Bar.Capsule
	bar.Gates.Stack.Count.Value.Text = tostring(self._right)
	for i = 1, ENCORE.HEARTS do
		local h = bar.Gates.Stack.Hearts.Draw:FindFirstChild("Heart" .. i)
		if h then
			for _, piece in h:GetChildren() do
				if piece:IsA("Frame") then
					piece.BackgroundColor3 = if i <= self._hearts then HEART.On else HEART.Off
				end
			end
		end
	end
	bar.Combo.Stack.Value.Text = `×{self._combo}`
	bar.Combo.Coins.Amount.Text = `+{comma(self._coins)}`
	local solo = self._top.Strip.Row.Solo
	solo.Best.Text = if self._best > 0 then `BEST {self._best}` else "NO BEST YET"
	solo.Bar.Fill.Size = UDim2.fromScale(if self._best > 0 then math.clamp(self._right / self._best, 0, 1) else 0, 1)
	solo.Bar.Fill.BackgroundColor3 = if self._best > 0 and self._right > self._best then PIP.On else C("B9A6FF")
	if self._best <= 0 then
		solo.ToGo.Text = "set your best"
	elseif self._right > self._best then
		solo.ToGo.Text = `new best · +{self._right - self._best}`
	else
		solo.ToGo.Text = `{self._best - self._right + 1} to go`
	end
end

-- every frame while the run screen is up: the clip pill (its ring of ticks runs down the clip,
-- then the time to the gate) and the lane pips
function Encore:_tick()
	local run = self._frame.Run
	local now = self._top.Bar.Capsule.Now
	local ticks = {}
	for i = 1, 12 do
		ticks[i] = now.Ring:FindFirstChild("Tick" .. i)
	end
	local slots, homes = {}, {}
	for i = 1, 4 do
		slots[i] = run.Answers:FindFirstChild("Slot" .. i)
		homes[i] = slots[i]:GetAttribute("Home") or slots[i].Position
		slots[i]:SetAttribute("Home", homes[i])
	end
	local shown, shownLocked = nil, nil
	local function ring(k: number, colour: Color3)
		local lit = math.clamp(math.ceil(k * 12), 0, 12)
		for i, t in ticks do
			t.BackgroundColor3 = if i <= lit then colour else TICK_OFF
		end
	end
	self._run:Add(RunService.Heartbeat:Connect(function()
		if self._clipAt and self._live then
			local since = os.clock() - self._clipAt
			local left = self._runner:TimeTo(self._gate)
			local at = select(1, level(self._right))
			now.Info.Label.Text = `{self._clip} s CLIP · SPEED {at}`
			if since < self._clip then
				ring(1 - since / self._clip, BAR.Clip)
				now.Ring.Hub.Time.Text = string.format("%.1f", self._clip - since)
				now.Info.Hint.Text = "Listen…"
			elseif left then
				ring(left / math.max(self._gateTime - self._clip, 0.5), BAR.Gate)
				now.Ring.Hub.Time.Text = string.format("%.1f", math.max(0, left))
				now.Info.Hint.Text = "Pick a lane"
			end
		end
		-- the answer bar: your lane lifted with YOU over it; once you've passed the gate, the lane
		-- you took, LOCKED IN, until the next gate's songs go up
		local locked = self._lockedLane ~= nil
		local lane = if locked then self._lockedLane else self._runner.Lane
		if lane ~= shown or locked ~= shownLocked then
			shown, shownLocked = lane, locked
			for i, slot in slots do
				local on = i == lane
				slot.Position = homes[i] - UDim2.fromOffset(0, if on then BAR_LIFT else 0)
				slot.Tile.UIStroke.Thickness = if on then 5 else 3
				slot.Tag.Visible = on
				slot.Tag.Text = if locked then "LOCKED IN" else "YOU"
			end
		end
	end))
end

-- [[ Run over ]]

local function countUp(label: TextLabel, n: number, seconds: number, prefix: string, alive: () -> boolean)
	local start = os.clock()
	while alive() do
		local k = math.clamp((os.clock() - start) / seconds, 0, 1)
		label.Text = prefix .. comma(math.floor(n * (1 - (1 - k) ^ 3) + 0.5))
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	label.Text = prefix .. comma(n)
end

function Encore:_end(result)
	self._live = false
	self._clipAt = nil
	self._runner:Stop()
	self._batch:Clear(0.4)
	self._token += 1
	local token = self._token
	local alive = function()
		return self._token == token and self.State ~= "Inactive"
	end
	self:_fillOver(result)
	task.spawn(function()
		if not self._leaving then
			Sounds.Play("Lose", { Pitch = 1.1 })
			task.wait(OVER_DELAY)
		end
		if alive() then
			self:_reveal(result, alive)
		end
	end)
end

function Encore:_fillOver(result)
	local card = self._frame.Over.Card
	local gates = tonumber(result.Best) or 0
	local prev = tonumber(result.PrevBest) or 0
	local newBest = gates > prev and gates > 0
	self._newBest = newBest
	card.Band.Kicker.Text = `RUN OVER · GATE {(tonumber(result.Songs) or 0)}`
	card.Band.Title.Text = if newBest then "New best!" elseif prev - gates <= 3 and prev > 0 then "So close!" else "Run over"
	card.Band.Badge.Text = `best ×{tonumber(result.Combo) or 0} combo`
	local p = card.Progress
	p.Gates.Text = if gates == 1 then "1 gate" else `{gates} gates`
	p.Best.Text = `your best {math.max(prev, gates)}`
	p.Bar.Fill.Size = UDim2.fromScale(0, 1)
	self._fillTo = if prev > 0 then math.clamp(gates / prev, 0, 1) else 1
	p.Note.Text = if newBest then (if prev > 0 then `{gates - prev} past your old best of {prev}` else "Your first best · beat it next run")
		elseif gates == prev then "Level with your best!"
		else (if prev - gates == 1 then "1 gate from your best" else `{prev - gates} gates from your best`)
	p.Note.TextColor3 = if newBest then C("2E8A4A") else C("C2362C")
	card.Coins.Value.Text = "+0"
	card.Coins.Sub.Text = if result.Capped then "daily limit: ¼ pay" else "combo pay"
	card.XP.Value.Text = "+0"
	card.XP.Sub.Text = if result.XPCapped then "daily limit: ¼ XP" else `{DuelConstants.XP_CORRECT} a right answer`
	local today = tonumber(result.Today) or 0
	card.Today.Value.Text = `{comma(math.min(today, RAPID.DAILY_FULL))} / {comma(RAPID.DAILY_FULL)}`
	card.Today.Bar.Fill.Size = UDim2.fromScale(0, 1)
	card.Today.Bar.Fill.BackgroundColor3 = if today >= RAPID.DAILY_FULL then BAR.Over else C("FF9EC4")
	self._todayScale = math.clamp(today / RAPID.DAILY_FULL, 0, 1)
	self:_paintBoard(gates)
end

-- this week's board: the top run, and yours (your place if you're on it)
function Encore:_paintBoard(gates: number)
	local board = self._frame.Over.Card.Board
	local top, mine = nil, nil
	local ok, entries = pcall(PlayerData.GetLeaderboard, "EncoreWeekly")
	if ok and type(entries) == "table" then
		for _, e in entries do
			if e.Rank == 1 then
				top = e
			end
			if e.UserId == LOCAL_PLAYER.UserId then
				mine = e
			end
		end
	end
	local r1, r2 = board.Row1, board.Row2
	if top and top.UserId ~= LOCAL_PLAYER.UserId then
		r1.Visible = true
		r1.Place.Text = "1"
		r1.Player.Text = tostring(top.Name or "—")
		r1.Score.Text = `{top.Score or 0} gates`
	else
		r1.Visible = false
	end
	local myBest = math.max(gates, mine and tonumber(mine.Score) or 0)
	r2.Position = if r1.Visible then UDim2.fromOffset(10, 70) else UDim2.fromOffset(10, 32)
	r2.Place.Text = if mine then tostring(mine.Rank) else "–"
	r2.Player.Text = `You{if mine then "" else " · the board updates every minute or so"}`
	r2.Score.Text = `{myBest} gates`
end

function Encore:_reveal(result, alive: () -> boolean)
	local frame = self._frame
	local over = frame.Over
	local card = over.Card
	over.Visible = true
	frame.Run.Visible = false
	for _, o in { card, over.CardShadow } do
		local home = o:GetAttribute("Home") or o.Position
		o:SetAttribute("Home", home)
		o.Position = home + UDim2.fromOffset(0, 760)
		tween(o, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = home })
	end
	for _, b in { card.Again, card.AgainShadow, card.Back, card.BackShadow } do
		b.Visible = false
	end
	Sounds.Play("PullResults")
	task.wait(0.45)
	if not alive() then
		return
	end
	tween(card.Progress.Bar.Fill, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(self._fillTo or 0, 1) })
	if self._newBest then
		Sounds.Play("Perfect")
		Sounds.Play("FansCheer", { Volume = 0.4 })
	end
	task.wait(0.4)
	countUp(card.Coins.Value, tonumber(result.Coins) or 0, 0.7, "+", alive)
	countUp(card.XP.Value, tonumber(result.XP) or 0, 0.5, "+", alive)
	if not alive() then
		return
	end
	tween(card.Today.Bar.Fill, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(self._todayScale or 0, 1) })
	task.wait(0.2)
	for _, b in { card.Back, card.BackShadow, card.Again, card.AgainShadow } do
		b.Visible = true
	end
	Sounds.Play("NotifySuccess")
end

-- a controller's A lands on RUN AGAIN once the card is up (InterfaceController asks)
function Encore:PadFocus(): GuiObject?
	local race = self._frame:FindFirstChild("Race")
	if race and race.Result.Visible then
		return race.Result.Card.Again
	end
	local card = self._frame.Over.Card
	return if self._frame.Over.Visible then card.Again else nil
end

-- [[ Races ]]

local function ordinal(n: number): string
	return PLACES[n] or `{n}th`
end

local function signed(n: number): string
	return if n > 0 then `+{n}` elseif n < 0 then `−{-n}` else "±0"
end

-- the top bar for this kind of run (gates + your best ↔ place + standings) and the race frames
function Encore:_showRace()
	local race = self._frame:FindFirstChild("Race")
	local on = self._race ~= nil
	local top = self._top
	top.Bar.Capsule.Gates.Visible = not on
	top.Bar.Capsule.Place.Visible = on
	top.Strip.Row.Solo.Visible = not on
	top.Strip.Row.Race.Visible = on
	top.Out.Visible = false
	if on then
		-- (until the first standings: just you)
		top.Bar.Capsule.Place.Stack.Row.Value.Text = "–"
		top.Bar.Capsule.Place.Stack.Row.SP.Text = ""
		for i = 1, 4 do
			top.Strip.Row.Race["Runner" .. i].Visible = false
		end
	end
	if not race then
		return
	end
	-- (the search screen too: a cancelled search left it up, over the next solo run; a race's
	-- _begin puts it back with _searching)
	race.Search.Visible = false
	race.Found.Visible = false
	race.Result.Visible = false
end

-- [ Finding a race: its own screen (board "133b"), or hidden to the pill up top ("133c") ]

local function clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- the runners grouped so far (the server's "Progress"), you first
function Encore:_progressOrder(): { any }
	local order = { { UserId = LOCAL_PLAYER.UserId, Name = "You", Tier = SeasonConstants.TierOf(tonumber(LOCAL_PLAYER:GetAttribute("EncoreSP")) or 0).Label } }
	for _, r in (self._race.Progress or {}) do
		if r.UserId ~= LOCAL_PLAYER.UserId then
			table.insert(order, r)
		end
	end
	return order
end

-- the search screen (the run HUD stays hidden behind it)
function Encore:_searching()
	local race = self._race
	local frame = self._frame.Race
	local card = frame.Search.Card
	self._frame.Run.Visible = false
	frame.Found.Visible = false
	frame.Search.Visible = true
	local ranked = race.Ranked
	local sp = tonumber(LOCAL_PLAYER:GetAttribute("EncoreSP")) or 0
	card.Band.Kicker.Text = if ranked then `RANKED ENCORE · MATCHING NEAR {comma(sp)} ENCORE SP` else "ENCORE RACE · CASUAL · NO SP"
	card.Band.Title.Text = if race.Global then "Searching all servers…" else "Finding a race…"
	local size = DuelConstants.RACE.SIZE
	local order = self:_progressOrder()
	for i = 1, 4 do
		local slot = card["Slot" .. i]
		local r = order[i]
		local shadow = card["Slot" .. i .. "Shadow"]
		slot.Visible = i <= size
		shadow.Visible = r ~= nil and i <= size
		slot.BackgroundColor3 = if i == 1 then C("FFF1B8") elseif r then C("FFFFFF") else C("F3EEE4")
		slot.Dot.BackgroundColor3 = if r then RUNNER_COLOURS[i] else C("EFE7D4")
		slot.Dot.Letter.Text = if i == 1 then "Y" elseif r then string.upper(string.sub(tostring(r.Name), 1, 1)) else "?"
		slot.Player.Text = if i == 1 then "You" elseif r then tostring(r.Name) else "searching…"
		slot.Tier.Text = if r and ranked then string.upper(tostring(r.Tier)) else ""
	end
	local found = math.max(1, #order)
	race.Found = found
	card.Bar.Fill.Size = UDim2.fromScale(found / size, 1)
	card.Count.Text = `{found} of {size} found`
	card.Note.Text = `Starts with {size} runners, or with {DuelConstants.RACE.MIN} or more after {DuelConstants.RACE.FILL_AFTER} s.{if ranked then " The SP range widens the longer you wait." else ""}`
	card.Worth.Visible = true
	local places = SeasonConstants.ENCORE_SP.PLACES
	for i = 1, 4 do
		local chip = card.Worth["Place" .. i]
		chip.Visible = ranked
		chip.Text = `{PLACES[i]} {signed(places[i] or 0)}`
	end
	card.Worth.Rules.Text = if ranked then "· same songs for everyone · leaving counts as last" else "Same songs for everyone · no SP on the line · coins as usual"
	self:_clockLoop()
end

-- the search clock on the screen (and the pill reads race.Started itself)
function Encore:_clockLoop()
	local race = self._race
	if race.Ticking then
		return
	end
	race.Ticking = true
	task.spawn(function()
		while self._race == race and race.Searching do
			self._frame.Race.Search.Card.Band.Time.Text = clock(os.clock() - (race.Started or os.clock()))
			task.wait(0.5)
		end
		race.Ticking = false
	end)
end

function Encore:_pill(state: string)
	local hud = self._interface:GetController("HUD") :: any
	if not (hud and hud.SetRaceSearch) then
		return
	end
	local race = self._race
	if state == "Stopped" or not race then
		hud:SetRaceSearch("Stopped")
		return
	end
	local colours = {}
	for i = 1, math.max(1, race.Found or 1) do
		colours[i] = RUNNER_COLOURS[i]
	end
	hud:SetRaceSearch(state, {
		Ranked = race.Ranked,
		Started = race.Started,
		Found = race.Found or 1,
		Size = DuelConstants.RACE.SIZE,
		Colours = colours,
		StartsIn = race.StartsIn,
		Global = race.Global,
		OnOpen = function()
			if state == "None" then
				self._interface:Open("Encore", { Race = true, Ranked = race.Ranked })
			else
				self._interface:Open("Encore", { Resume = true })
			end
		end,
		OnCancel = function()
			if self._race == race then
				self:_cancelSearch()
			end
		end,
	})
end

-- HIDE · KEEP PLAYING: the screen closes, the search goes on in the pill
function Encore:_hideSearch()
	if not (self._race and self._race.Searching) then
		return
	end
	self._race.Hidden = true
	self:_pill("Searching")
	self._interface:Close()
end

function Encore:_cancelSearch()
	if self._race and self._race.Searching then
		RaceRemote:Fire({ Action = "Cancel" })
		self._race.Searching = false
	end
	self._race = nil
	self:_pill("Stopped")
end

-- global matchmaking (HUDController passes GlobalRemote on): "Widened" = the search covers every
-- server now; "Found" = matched in another server, so the search here is over (the pill moves you)
function Encore:GlobalRace(message: string)
	local race = self._race
	if not race or not race.Searching then
		return
	end
	if message == "Widened" then
		race.Global = true
		if not race.Hidden and self.State ~= "Inactive" then
			self:_searching()
		end
	elseif message == "Found" then
		race.Searching = false
		self._race = nil
		if self.State ~= "Inactive" then
			self._interface:Close()
		end
	end
end

-- the "Race found" card's countdown: "n s" and the pink arc at n / total (Build.RaceFound's ring:
-- each half's gradient turns to show its share of the arc, clockwise from the top)
local FOUND_WIDTH = { 720, 720, 780, 880 } -- the card's width for 1–4 runners
function Encore:_foundTimer(n: number, total: number)
	local timer = self._frame.Race.Found.Holder.Card.Band.Timer
	local f = math.clamp(n / math.max(total, 1), 0, 1)
	timer.Ring.Number.Text = tostring(n)
	timer.Secs.Text = `{n} s`
	local function grad(half)
		return half.Arc:FindFirstChildOfClass("UIStroke"):FindFirstChildOfClass("UIGradient")
	end
	grad(timer.Ring.Right).Rotation = math.min(f, 0.5) * 360 - 180
	grad(timer.Ring.Left).Rotation = math.max(f - 0.5, 0) * 360
end

-- fills the "Race found" card (Build.RaceFound) for these runners: you first, then the rivals,
-- each keeping a colour for the race; a tile per runner and a place card per place (clones of
-- the card's templates), VS between exactly two
function Encore:_paintFound(runners: { any }, worth: { number }?, ranked: boolean, startsIn: number)
	local holder = self._frame.Race.Found.Holder
	local card = holder.Card
	local order = {}
	for _, r in runners do
		if r.UserId == LOCAL_PLAYER.UserId then
			table.insert(order, 1, r)
		else
			table.insert(order, r)
		end
	end
	local n = math.clamp(#order, 1, 4)
	holder.Size = UDim2.fromOffset(FOUND_WIDTH[n], 0)
	card.Band.Kicker.Text = `{if ranked then "RANKED ENCORE" else "ENCORE RACE · CASUAL"} · {#order} RUNNERS`
	card.Band.Title.Text = "Race found"
	self:_foundTimer(startsIn, startsIn)

	local runnersFrame = card.Body.Runners
	local row = runnersFrame.Row
	for _, c in row:GetChildren() do
		if c:IsA("GuiObject") and c.Name ~= "Template" then
			c:Destroy()
		end
	end
	local vs = n == 2
	local gap = if vs then 56 else 14 -- room for the VS badge between two
	row.UIListLayout.Padding = UDim.new(0, gap)
	runnersFrame.VS.Visible = vs
	runnersFrame.VSShadow.Visible = vs
	self._race.Colours = self._race.Colours or {}
	for i = 1, n do
		local r = order[i]
		local me = r.UserId == LOCAL_PLAYER.UserId
		local tile = row.Template:Clone()
		tile.Name = "Runner" .. i
		tile.LayoutOrder = i
		tile.Size = UDim2.new(1 / n, -gap * (n - 1) / n, 1, 0)
		local box = tile.Box
		self._race.Colours[r.UserId] = RUNNER_COLOURS[i]
		box.BackgroundColor3 = if me then C("FFF1B8") else C("FFFFFF")
		box.YouTab.Visible = me
		box.Dot.BackgroundColor3 = RUNNER_COLOURS[i]
		box.Dot.Letter.Text = string.upper(string.sub(tostring(r.Name), 1, 1))
		box.Player.Text = tostring(r.Name)
		box.Rank.Visible = ranked
		box.SP.Visible = ranked
		if ranked then
			local tier = SeasonConstants.TierOf(tonumber(r.SP) or 0)
			box.Rank.Icon.Image = (tier.Tier.Emblems and tier.Tier.Emblems[tier.Division]) or tier.Tier.Emblem or ""
			box.Rank.Label.Text = string.upper(tostring(r.Tier or tier.Label))
			box.SP.Text = `{comma(tonumber(r.SP) or 0)} SP`
		end
		tile.Visible = true
		tile.Parent = row
	end

	-- your SP for each place: one card per runner
	local places = card.Body.Worth.Places
	for _, c in places:GetChildren() do
		if c:IsA("GuiObject") and c.Name ~= "Template" then
			c:Destroy()
		end
	end
	card.Body.Worth.Visible = ranked and worth ~= nil
	if ranked and worth then
		local pad = places.UIListLayout.Padding.Offset
		for i = 1, n do
			local v = tonumber(worth[i]) or 0
			local t = places.Template:Clone()
			t.Name = "Place" .. i
			t.LayoutOrder = i
			t.Size = UDim2.new(1 / n, -pad * (n - 1) / n, 0, t.Size.Y.Offset)
			t.Label.Text = string.upper(PLACES[i])
			t.Value.Text = signed(v)
			t.BackgroundColor3 = if v > 0 then C("E6F8EA") elseif v < 0 then C("FFE3E0") else C("FFFFFF")
			t.Value.TextColor3 = if v > 0 then GOOD elseif v < 0 then BAD else C("1E1B2E")
			t.Visible = true
			t.Parent = places
		end
	end
end

function Encore:_onRace(packet)
	if type(packet) == "table" and packet.Message == "Found" and not self._race then
		-- a race made for you elsewhere (a private match server, Engine/GlobalQueue): the race card
		-- opens by itself, as for a hidden search
		self._race = { Ranked = packet.Ranked == true, Hidden = true, Searching = true, Started = os.clock() }
	end
	if type(packet) ~= "table" or not self._race then
		return
	end
	if self.State == "Inactive" and not self._race.Hidden then
		return
	end
	local m = packet.Message
	local frame = self._frame.Race
	if m == "Progress" and self._race.Searching then
		self._race.Progress = packet.Runners
		self._race.Found = tonumber(packet.Found) or 1
		if self._race.Hidden then
			self:_pill("Searching")
		else
			self:_searching()
		end
	elseif m == "Found" then
		self._race.Id = packet.Id
		self._race.Searching = false
		self._race.StartsIn = tonumber(packet.StartsIn) or 5
		self._race.Found = #(packet.Runners or {})
		frame.Search.Visible = false
		frame.Found.Visible = true
		self._frame.Run.Visible = false
		self._race.Colours = {}
		local ranked = packet.Ranked == true
		self:_paintFound(packet.Runners, packet.Worth, ranked, tonumber(packet.StartsIn) or 5)
		self._race.Worth = packet.Worth
		self._race.Runners = packet.Runners
		Sounds.Play("NotifySuccess")
		if self._race.Hidden then
			-- hidden: the pill says so and the race card opens (any screen closes first)
			self:_pill("Found")
			self._interface:Open("Encore", { Resume = true })
		end
		-- the countdown pill
		local token = self._token
		local total = tonumber(packet.StartsIn) or 5
		task.spawn(function()
			for n = total - 1, 1, -1 do
				task.wait(1)
				if self._token ~= token or not frame.Found.Visible then
					return
				end
				self:_foundTimer(n, total)
			end
		end)
	elseif m == "Standings" and packet.Id == self._race.Id then
		self._race.Rows = packet.Runners
		self:_paintStandings()
		if self._live then
			self:_paceRivals(packet.Runners)
		end
	elseif m == "Picks" and packet.Id == self._race.Id and self._live then
		-- rivals' lanes at a gate you've passed (never sooner: the server holds them till then)
		local gate = tonumber(packet.Gate) or 0
		for _, pick in packet.Picks or {} do
			local lane = tonumber(pick.Lane) or 0
			local rival = self._runner.Rivals[pick.UserId]
			self._runner:RivalLane(pick.UserId, lane, gate)
			if rival then
				self:_answerDot(gate, lane, rival.TagColour)
			end
		end
	elseif m == "Result" and packet.Id == self._race.Id then
		self:_raceResult(packet)
	elseif m == "Stopped" then
		local why = packet.Why
		if why == "Cancelled" then
			return
		end
		self._race.Searching = false
		if why == "NoRace" then
			-- the pill: NO RACE FOUND, with AGAIN
			self:_pill("None")
			self._race = nil
			if self.State ~= "Inactive" then
				self._interface:Close()
			end
			return
		end
		self:_pill("Stopped")
		self._race = nil
		if self.State ~= "Inactive" then
			self._interface:Close()
		end
		local hud = self._interface:GetController("HUD") :: any
		if hud and hud.Toast then
			hud:Toast(if why == "NoSeason" then "Ranked opens when the season starts" elseif why == "Switched" then "Race search stopped · looking for a duel instead" else "Step off your stage first")
		end
	end
end

-- the race's rivals for the runner's ghosts: name, race colour, Encore rank (its colour; Legend's rainbow)
function Encore:_rivals(): { any }
	local list = {}
	for _, r in (self._race and self._race.Runners or {}) do
		if r.UserId ~= LOCAL_PLAYER.UserId then
			local tier = SeasonConstants.TierOf(tonumber(r.SP) or 0)
			table.insert(list, {
				UserId = r.UserId,
				Name = tostring(r.Name),
				Colour = self._race.Colours and self._race.Colours[r.UserId] or RUNNER_COLOURS[#list + 2],
				Tag = tier.Tier.Colour,
				Rank = tier.Label,
				Legend = tier.Tier.Holo == true,
			})
		end
	end
	return list
end

-- the rivals' ghosts keep pace with the standings (gates passed, and their gate time by their speed)
function Encore:_paceRivals(rows)
	for _, r in rows do
		if r.UserId ~= LOCAL_PLAYER.UserId then
			local _, _, gap = level(tonumber(r.Gates) or 0)
			self._runner:RivalPace(r.UserId, tonumber(r.Passed) or 0, gap + NEXT_GAP, r.Out == true)
		end
	end
end

-- the standings (the strip's chips), your place and what it's worth now, and who's just gone out
function Encore:_paintStandings()
	local rows = self._race.Rows
	if not rows then
		return
	end
	local top = self._top
	local chips = top.Strip.Row.Race
	local mine, out = nil, nil
	for i = 1, 4 do
		local chip = chips["Runner" .. i]
		local r = rows[i]
		chip.Visible = r ~= nil
		if r then
			local me = r.UserId == LOCAL_PLAYER.UserId
			if me then
				mine = i
			end
			local c = chip.Content
			local ink = if me then INK else CREAM
			chip.BackgroundTransparency = if me then 0 else 1
			c.Place.Text = tostring(i)
			c.Dot.BackgroundColor3 = self._race.Colours and self._race.Colours[r.UserId] or RUNNER_COLOURS[i]
			c.Dot.UIStroke.Color = ink
			c.Player.Text = if me then "You" else tostring(r.Name)
			c.Score.Text = tostring(r.Gates or 0)
			local hearts = math.clamp(tonumber(r.Hearts) or 0, 0, ENCORE.HEARTS)
			c.Hearts.Text = string.rep("♥", hearts)
			c.Hearts.Visible = hearts > 0
			local struck = r.Out == true and not me
			chip.Strike.Visible = struck
			for _, label in { c.Place, c.Player, c.Score } do
				label.TextColor3 = ink
				label.TextTransparency = if struck then 0.55 elseif label == c.Score then 0.2 else 0
			end
			c.Dot.BackgroundTransparency = if struck then 0.55 else 0
			if r.Out and not me and (not self._race.Gone or not self._race.Gone[r.UserId]) then
				self._race.Gone = self._race.Gone or {}
				self._race.Gone[r.UserId] = true
				out = r
			end
		end
	end
	if mine then
		local place = top.Bar.Capsule.Place.Stack.Row
		place.Value.Text = ordinal(mine)
		local worth = self._race.Worth and self._race.Worth[mine]
		place.SP.Text = if self._race.Ranked and worth then `{signed(worth)} SP` else ""
		place.SP.TextColor3 = if worth and worth < 0 then BAD else SP_UP
	end
	if out then
		top.Out.Text = `{out.Name} is {if out.Left then "out (left)" else "out"} at gate {(out.Gates or 0) + 1}`
		top.Out.Visible = true
		local token = self._token
		task.delay(3, function()
			if self._token == token then
				top.Out.Visible = false
			end
		end)
	end
end

-- your run is over but the race isn't: keep the run's pay for the result card and wait
function Encore:_raceOut(run)
	self._live = false
	self._clipAt = nil
	self._runner:Stop()
	self._batch:Clear(0.4)
	self._race.Run = run
	if self._race.Over then
		-- (the result beat the run's own end here: fill its tiles in)
		local card = self._frame.Race.Result.Card
		card.Coins.Value.Text = `+{comma(tonumber(run.Coins) or 0)}`
		card.XP.Value.Text = `+{comma(tonumber(run.XP) or 0)}`
		card.Combo.Value.Text = `×{tonumber(run.Combo) or 0}`
		return
	end
	local loading = self._frame.Run.Loading
	loading.Text = if self._leaving then "Leaving the race…" else "Out! Waiting for the others…"
	loading.Visible = true
	if not self._leaving then
		Sounds.Play("Lose", { Pitch = 1.1 })
	end
end

function Encore:_raceResult(packet)
	self._race.Over = true
	self._live = false
	self._clipAt = nil
	self._runner:Stop()
	self._token += 1
	local token = self._token
	local frame = self._frame.Race
	local card = frame.Result.Card
	local run = self._race.Run or {}
	self._frame.Run.Loading.Visible = false
	self._top.Out.Visible = false
	local ranked = packet.Ranked == true
	local me = nil
	for i = 1, 4 do
		local row = card["Row" .. i]
		local r = packet.Runners[i]
		row.Visible = r ~= nil
		if r then
			local mine = r.UserId == LOCAL_PLAYER.UserId
			if mine then
				me = r
			end
			row.BackgroundColor3 = if mine then C("FFF1B8") else C("FFFFFF")
			row.Place.Text = ordinal(i)
			row.Dot.BackgroundColor3 = self._race.Colours and self._race.Colours[r.UserId] or RUNNER_COLOURS[i]
			row.Player.Text = if mine then "You" else tostring(r.Name) .. (if r.Left then " (left)" else "")
			local tierInfo = if ranked and r.After then SeasonConstants.TierOf(r.After) else nil
			row.Tier.Text = if tierInfo then tierInfo.Label else ""
			local emblem = row:FindFirstChild("Emblem")
			if emblem then
				emblem.Visible = tierInfo ~= nil
				emblem.Image = if tierInfo then (tierInfo.Tier.Emblems and tierInfo.Tier.Emblems[tierInfo.Division]) or tierInfo.Tier.Emblem or "" else ""
			end
			row.Gates.Text = if r.Gates == 1 then "1 gate" else `{r.Gates or 0} gates`
			local d = tonumber(r.Delta)
			row.Delta.Text = if ranked and d then signed(d) else ""
			row.Delta.TextColor3 = if d and d < 0 then BAD else GOOD
		end
	end
	local place = me and me.Place or #packet.Runners
	card.Band.Kicker.Text = if ranked then "RANKED ENCORE · RACE OVER" else "ENCORE RACE · RACE OVER"
	card.Band.Title.Text = `{ordinal(place)} place`
	card.Band.BackgroundColor3 = if place == 1 then C("FFE07A") elseif place == 2 then C("A7E9B8") elseif place == 3 then C("DCD3FF") else C("FFC2CF")
	card.Band.Square.BackgroundColor3 = card.Band.BackgroundColor3
	local delta = me and tonumber(me.Delta)
	card.Band.Badge.Visible = ranked and delta ~= nil
	card.Band.Badge.Text = if delta then `{signed(delta)} ENCORE SP` else ""
	-- your Encore rank (boards 135c / 135d): the rank card, played once the placings are in
	local rankCard = card:FindFirstChild("RankCard")
	local rankShown = rankCard ~= nil and ranked and me ~= nil and me.After ~= nil
	local rankArgs
	if rankCard then
		rankCard.Visible = rankShown
		card.RankCardShadow.Visible = rankShown
	end
	if rankShown then
		local before, after = tonumber(me.Before) or 0, tonumber(me.After) or 0
		-- what the place is worth on its own, and the gap to the others' average Encore SP
		local base = self._race.Worth and self._race.Worth[place] or SeasonConstants.ENCORE_SP.PLACES[math.min(place, #SeasonConstants.ENCORE_SP.PLACES)]
		local others, n = 0, 0
		for _, r in packet.Runners do
			if r.UserId ~= LOCAL_PLAYER.UserId and tonumber(r.Before) then
				others += tonumber(r.Before)
				n += 1
			end
		end
		local gap = if n > 0 then others / n - before else 0
		rankArgs = { before, after, { Mode = "ENCORE RANK", Breakdown = RankResult.Breakdown(`{ordinal(place)} place`, base, after - before, gap) } }
		RankResult.Paint(rankCard, before, after, rankArgs[3])
	end
	card.Coins.Value.Text = `+{comma(tonumber(run.Coins) or 0)}`
	card.XP.Value.Text = `+{comma(tonumber(run.XP) or 0)}`
	card.Combo.Value.Text = `×{tonumber(run.Combo) or 0}`
	frame.Result.Visible = true
	for _, o in { card, frame.Result.CardShadow } do
		local home = o:GetAttribute("Home") or o.Position
		o:SetAttribute("Home", home)
		o.Position = home + UDim2.fromOffset(0, 760)
		tween(o, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = home })
	end
	Sounds.Play("PullResults")

	-- the intro (board 135e): placings land 4th → 1st (yours last, with a thud), the place stamp,
	-- then the rank card's beats
	local alive = function()
		return self._token == token and frame.Result.Visible
	end
	local rows = {}
	for i = 4, 1, -1 do
		local row = card["Row" .. i]
		if row.Visible then
			local home = row:GetAttribute("Home") or row.Position
			row:SetAttribute("Home", home)
			row.Position = home + UDim2.fromOffset(60, 0)
			row.Visible = false
			table.insert(rows, row)
		end
	end
	card.Band.Title.Visible = false
	card.Band.Badge.Visible = false
	task.spawn(function()
		task.wait(0.4)
		for n, row in rows do
			if not alive() then
				return
			end
			row.Visible = true
			local mine = row.Player.Text == "You"
			tween(row, TweenInfo.new(if mine then 0.32 else 0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = row:GetAttribute("Home") })
			Sounds.Play(if mine then "SpinLand" else "SpinTick", { Pitch = 0.9 + n * 0.08 })
			task.wait(0.2)
		end
		if not alive() then
			return
		end
		-- the place stamp + the SP badge
		local title = card.Band.Title
		title.Visible = true
		title.TextSize = 60
		tween(title, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextSize = 40 })
		card.Band.Badge.Visible = ranked and delta ~= nil
		if place == 1 then
			Sounds.Play("Perfect")
			Sounds.Play("FansCheer", { Volume = 0.4 })
		end
		task.wait(0.3)
		if rankArgs and alive() then
			RankResult.Play(rankCard, rankArgs[1], rankArgs[2], { Mode = rankArgs[3].Mode, Breakdown = rankArgs[3].Breakdown, Alive = alive })
		end
	end)
end

-- [[ Controller ]]

function Encore:_bindKeys()
	ContextActionService:BindActionAtPriority(STEER, function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.A or key == Enum.KeyCode.Left or key == Enum.KeyCode.DPadLeft then
			self:_steer(-1)
		elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right or key == Enum.KeyCode.DPadRight then
			self:_steer(1)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 50, Enum.KeyCode.A, Enum.KeyCode.D, Enum.KeyCode.Left, Enum.KeyCode.Right, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight)
end

-- opts: { Race = true, Ranked? } for a race (PLAY › Encore Race / Ranked Encore)
-- { Resume = true }: back to a race search or a found race (the pill's OPEN / a race found while hidden)
function Encore:Activate(opts: any?)
	local resume = self._race ~= nil and self._race.Hidden == true and type(opts) == "table" and (opts.Resume or opts.Race)
	if not resume then
		if self._race and self._race.Hidden then
			self:_cancelSearch() -- (a solo run instead: the hidden search goes)
		end
		self._race = if type(opts) == "table" and opts.Race and self._frame:FindFirstChild("Race") then { Ranked = opts.Ranked == true } else nil
	elseif type(opts) == "table" and opts.Resume == nil and not self._race.Searching then
		resume = false
	end
	-- the songs need silence: the playlist fades out and pauses until the screen closes
	BackgroundMusic.Duck()
	-- phones: the thumbstick and jump button go (the ‹ › buttons and swipes steer)
	UserInputService.ModalEnabled = true
	self:_bindKeys()
	if resume then
		self._race.Hidden = nil
		if self._race.Searching then
			self:_pill("Stopped")
			self:_searching()
		end
		-- (found: the race card is already filled)
	else
		self:_begin()
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	self._frame.Visible = true
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Encore:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	if self._live then
		RapidRemote:Fire({ Action = "Leave" })
		self._live = false
	end
	if self._race and self._race.Hidden then
		-- (HIDE: the search goes on in the pill)
	elseif self._race and self._race.Searching then
		RaceRemote:Fire({ Action = "Cancel" })
		self._race = nil
	elseif self._race and self._race.Id and not self._race.Over then
		RaceRemote:Fire({ Action = "Leave" }) -- found but not started yet: out of the race
		self._race = nil
	else
		self._race = nil
	end
	self.State = "Deactivating"
	ContextActionService:UnbindAction(STEER)
	UserInputService.ModalEnabled = false
	self:_clear()
	self._runner:End()
	BackgroundMusic.Resume()
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Encore:Destroy()
	self._janitor:Destroy()
end

return Encore
