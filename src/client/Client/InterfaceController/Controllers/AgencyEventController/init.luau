--| AgencyEventController ("AgencyEvent")
-- Agency mode's minigames, greybox (design boards "128c · Fan Meet" and "128h · Rehearsal"; the
-- rules are Modules/Library/AgencyEvents, the pay is Engine/AgencyService). Opened from Jae
-- outside the Starlight Ent. agency (Constants/NpcConstants "Agency") and the agency hub
-- (Controllers/AgencyController): Open("AgencyEvent", { Event = "Rehearsal" | "FanMeet", Back? }),
-- Back = the screen to go back to when you leave (the hub passes "Agency").
-- An event: the server picks your best cards for it and sends a seed; both sides build the same
-- timeline. After a 3-2-1 the client plays it and records what you did (times from the end of the
-- count-in); at the end it sends that back and the server re-scores it.
--   • Rehearsal: each formation is a Move 8-count (drag every trainee onto their glowing mark,
--     or tap a trainee then their mark) and a Hit 8-count (HIT / Space / A as each beat crosses
--     the ring)
--   • Fan Meet: fans step up one at a time with a request; tap the matching action (keys 1–5)
--     before their bar runs out. A golden fan doubles the next five. Played through
--     AgencyEvents.FanMeet.Sim, the same code the server replays
-- The result card shows the stars, Play, Fans, XP, coins and each card's training.
-- The UI lives in Studio (Interface.Frames.AgencyEvent, built by ./Build).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AgencyStats = require(ReplicatedStorage.Modules.Library.AgencyStats)
local AgencyEvents = require(ReplicatedStorage.Modules.Library.AgencyEvents)
local Constants = require(ReplicatedStorage.Constants.AgencyConstants)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local Build = require(script.Build)

local AgencyRemote = Bridgenet.ReferenceBridge("AgencyRemote")
local KEYS = "AgencyEventKeys"
local COUNT_IN = 3
local BEAT_SPEED = 300 -- px a second the beats slide (lane: ring at x 108)
local RING_X = 108
local SNAP = 0.09 -- how close (0–1 floor, on x) a dropped trainee must be to their mark

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local SAND = C("EFE7D4")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PINK = C("FF9EC4")
local RED = C("FF5A4E")
local BODY_COLOURS = { C("FF9EC4"), C("B9A6FF"), C("A7E9B8"), C("9ED8F5"), C("FFE07A"), C("FFB38A") }
local HAIR_COLOURS = { C("1E1B2E"), C("5B3A29"), C("8A5A3C"), C("2E2240"), C("C98B4F") }
local BACKDROPS = {
	Rehearsal = { C("DCEFF7"), C("C9E3EE"), C("D9B48C"), C("C99F74") },
	FanMeet = { C("FFE3F0"), C("F6D9E6"), C("C9A27E"), C("B88E6A") },
}
local JUDGE_COLOURS = { Perfect = YELLOW, Good = MINT, Ok = C("9ED8F5"), Miss = RED }
local POP = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function comma(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function pop(obj: Instance?, from: number?)
	local scale = obj and obj:FindFirstChild("Pop")
	if scale and scale:IsA("UIScale") then
		scale.Scale = from or 1.25
		TweenService:Create(scale, POP, { Scale = 1 }):Play()
	end
end

local function clock(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- ---------------------------------- Class --------------------------------- --
local AgencyEvent = {}
AgencyEvent.__index = AgencyEvent

function AgencyEvent.new()
	local self = setmetatable({}, AgencyEvent)
	self.Name = "AgencyEvent"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._run = Janitor.new() -- one event's loop and inputs
	self._event = "Rehearsal"
	return (self :: any) :: UITypes.Controller
end

function AgencyEvent:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "AgencyEvent")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	local f = self._frame
	self._janitor:Add(f.Close.Activated:Connect(function()
		self:_leave()
	end))
	self._janitor:Add(f.Result.Card.Again.Activated:Connect(function()
		self:_begin()
	end))
	self._janitor:Add(f.Result.Card.Back.Activated:Connect(function()
		self:_leave()
	end))
	self._janitor:Add(f.Rehearsal.Hit.Activated:Connect(function()
		self:_hit()
	end))
	for i = 1, #Constants.EVENTS.FanMeet.Actions do
		self._janitor:Add(f.FanMeet.Actions["Action" .. i].Activated:Connect(function()
			self:_act(i)
		end))
	end
	for i = 1, 7 do
		local token = f.Rehearsal.Floor.Tokens["Token" .. i]
		self._janitor:Add(token.InputBegan:Connect(function(input)
			self:_grab(i, input)
		end))
	end
	self._janitor:Add(f.Rehearsal.Floor.InputBegan:Connect(function(input)
		self:_floorTap(input)
	end))
	self._janitor:Add(UserInputService.InputChanged:Connect(function(input)
		self:_drag(input)
	end))
	self._janitor:Add(UserInputService.InputEnded:Connect(function(input)
		self:_drop(input)
	end))
	self._janitor:Add(AgencyRemote:Connect(function(packet)
		self:_onPacket(packet)
	end), "Disconnect")
	self._janitor:Add(function()
		self._run:Destroy()
	end, true)
end

-- [[ An event ]]

function AgencyEvent:_clear()
	self._run:Cleanup()
	self._token = (self._token or 0) + 1
	self._live = false
	self._tl = nil
	self._t0 = nil
	self._combo = 0
	self._input = nil
	self._sim = nil
	self._dragging = nil
	self._selected = nil
	self._judged = {}
	self._quality = 0
	self._judgedCount = 0
	self._count = nil
	self._hitting = nil
end

function AgencyEvent:_begin()
	self:_clear()
	local f = self._frame
	local event = self._event
	f.Result.Visible = false
	f.Rehearsal.Visible = event == "Rehearsal"
	f.FanMeet.Visible = event == "FanMeet"
	f.Loading.Visible = true
	f.Countdown.Visible = false
	f.Stripe.BackgroundColor3 = if event == "Rehearsal" then MINT else PINK
	local b = BACKDROPS[event]
	f.Backdrop.UIGradient.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, b[1]), ColorSequenceKeypoint.new(0.4975, b[2]), ColorSequenceKeypoint.new(0.5, b[3]), ColorSequenceKeypoint.new(1, b[4]) })
	f.Combo.Value.Text = "×0"
	f.Timer.Value.Text = clock(if event == "FanMeet" then Constants.EVENTS.FanMeet.Length else 60)
	f.Progress.Bar.Fill.Size = UDim2.fromScale(0, 1)
	for i = 1, 3 do
		f.Progress["Star" .. i].TextColor3 = CREAM
	end
	f.Progress.Gain.Label.Text = if event == "FanMeet" then "+0 FANS" else "+0 DANCE"
	self._live = true
	AgencyRemote:Fire({ Action = "Start", Event = event })
end

function AgencyEvent:_onPacket(packet)
	if type(packet) ~= "table" or packet.Message ~= "Agency" or self.State == "Inactive" then
		return
	end
	if not packet.Ok then
		Notify.Show("Error", packet.Text or "Something went wrong")
		if packet.Action == "Start" then
			self._live = false
			self._interface:Close()
		elseif packet.Action == "Finish" then
			self._frame.Loading.Visible = false
			self:_showResult(nil)
		end
		return
	end
	if packet.Action == "Start" and packet.Event == self._event then
		self:_setup(packet)
	elseif packet.Action == "Finish" then
		self._frame.Loading.Visible = false
		self:_showResult(packet)
	end
end

function AgencyEvent:_setup(packet)
	local f = self._frame
	local event = Constants.EVENTS[self._event]
	self._squad = packet.Squad
	self._factor = packet.Factor or 1
	self._paid = packet.Paid ~= false -- (past today's DAILY_PAID: Fans at FANS_LATE)
	self._tl = AgencyEvents.Build(self._event, packet.Seed, #packet.Squad)
	f.Loading.Visible = false
	if self._event == "Rehearsal" then
		self:_setupRehearsal(event)
	else
		self:_setupFanMeet()
	end
	-- 3-2-1, then the clock starts
	local token = self._token
	task.spawn(function()
		f.Countdown.Visible = true
		for n = COUNT_IN, 1, -1 do
			if self._token ~= token then
				return
			end
			f.Countdown.Label.Text = tostring(n)
			pop(f.Countdown, 1.4)
			Sounds.Play("Countdown")
			task.wait(1)
		end
		if self._token ~= token then
			return
		end
		f.Countdown.Visible = false
		Sounds.Play("GameStart")
		self._t0 = os.clock()
		self._run:Add(RunService.RenderStepped:Connect(function()
			self:_tick()
		end), "Disconnect")
	end)
end

function AgencyEvent:_now(): number
	return if self._t0 then os.clock() - self._t0 else -1
end

function AgencyEvent:_tick()
	local t = self:_now()
	if t < 0 or not self._tl then
		return
	end
	local f = self._frame
	f.Timer.Value.Text = clock(self._tl.Duration - t)
	if self._event == "Rehearsal" then
		self:_tickRehearsal(t)
	else
		self:_tickFanMeet(t)
	end
	if t >= self._tl.Duration then
		self:_finish()
	end
end

function AgencyEvent:_setCombo(n: number)
	self._combo = n
	self._frame.Combo.Value.Text = `×{n}`
	if n > 0 then
		pop(self._frame.Combo, 1.15)
	end
end

-- the progress bar and stars from the Play so far
function AgencyEvent:_progress(play: number, gain: string)
	local f = self._frame
	local score, stars = AgencyStats.Score(self._factor, play)
	f.Progress.Bar.Fill.Size = UDim2.fromScale(math.clamp(score / 1.1, 0, 1), 1)
	for i = 1, 3 do
		local star = f.Progress["Star" .. i]
		local lit = i <= stars and play > 0
		local colour = if lit then YELLOW else CREAM
		if star.TextColor3 ~= colour then
			star.TextColor3 = colour
			if lit then
				Sounds.Play("Perfect", { Volume = 0.3 })
			end
		end
	end
	f.Progress.Gain.Label.Text = gain
end

function AgencyEvent:_finish()
	if not self._live or not self._input then
		return
	end
	self._live = false
	self._run:Cleanup()
	self._frame.Loading.Label.Text = "Scoring…"
	self._frame.Loading.Visible = true
	AgencyRemote:Fire({ Action = "Finish", Input = self._input })
end

-- [[ Rehearsal ]]

function AgencyEvent:_card(i: number): (any, any)
	local entry = self._squad and self._squad[i]
	return entry, entry and Albums.Card(entry.Id)
end

function AgencyEvent:_setupRehearsal(event)
	local f = self._frame.Rehearsal
	self._input = { Marks = {}, Hits = {} }
	self._placed = {} -- [formation][member] = true
	self._form = 0
	local n = self._tl.Members
	local power = 0
	for i = 1, 7 do
		local token = f.Floor.Tokens["Token" .. i]
		local mark = f.Floor.Marks["Mark" .. i]
		token.Visible = i <= n
		mark.Visible = false
		if i <= n then
			local entry, card = self:_card(i)
			token.Image = card and card.Member.Art or ""
			token.Tag.Label.Text = string.upper(card and card.Member.Name or "?")
			token.Position = UDim2.fromScale(if n == 1 then 0.5 else 0.2 + 0.6 * (i - 1) / (n - 1), 0.8)
			power += AgencyStats.EventStat(event, entry.Stats)
		end
	end
	for i = 1, 3 do
		local row = f.Trainees["Row" .. i]
		local entry, card = self:_card(i)
		row.Visible = entry ~= nil
		if entry and card then
			local dance = entry.Stats.Dance
			row.Thumb.Image = card.Member.Art
			row.Who.Text = `{string.upper(card.Member.Name)} · {card.Rarity.Name}`
			row.Value.Text = tostring(dance)
			row.Bar.Fill.Size = UDim2.fromScale(math.clamp(dance / (event.Ref * 1.5), 0.04, 1), 1)
		end
	end
	f.Trainees.Foot.Text = `DANCE POWER {math.floor(power)} · 60% roster, 40% play`
	for _, b in f.Lane.Beats:GetChildren() do
		b.Visible = false
	end
	f.Lane.Judge.Text = ""
	self:_paintCount(1, 0, false)
end

-- the 8-count boxes: count `k` lit, the ones before it done
function AgencyEvent:_paintCount(form: number, k: number, hitting: boolean)
	local f = self._frame.Rehearsal.Count
	f.Label.Text = if hitting
		then `FORMATION {form} / {Constants.EVENTS.Rehearsal.Formations} · HIT THE BEATS`
		else `FORMATION {form} / {Constants.EVENTS.Rehearsal.Formations} · GET TO YOUR MARKS BY 8`
	for i = 1, 8 do
		local box = f["Count" .. i]
		box.BackgroundColor3 = if i == k then YELLOW elseif i < k then MINT elseif i == 8 and not hitting then C("FFE3F0") else CREAM
	end
end

-- which formation `t` is in, and whether it's the Hit half
function AgencyEvent:_phase(t: number): (number, any, boolean)
	for i, form in self._tl.Formations do
		if t < form.HitStart + 8 * form.Beat then
			return i, form, t >= form.HitStart
		end
	end
	local last = #self._tl.Formations
	return last, self._tl.Formations[last], true
end

function AgencyEvent:_tickRehearsal(t: number)
	local f = self._frame.Rehearsal
	local index, form, hitting = self:_phase(t)
	if index ~= self._form then
		self:_enterFormation(index, form)
	end
	local from = if hitting then form.HitStart else form.Start
	local k = math.clamp(math.floor((t - from) / form.Beat) + 1, 0, 8)
	if k ~= self._count or hitting ~= self._hitting then
		if k ~= self._count and k >= 1 and t >= from then
			Sounds.Play("SpinTick", { Volume = if k == 1 then 0.5 else 0.25, Pitch = if k == 8 then 1.3 else 1 })
		end
		self._count, self._hitting = k, hitting
		self:_paintCount(index, k, hitting)
	end
	-- the Move deadline: anyone not on their mark is walked over to it
	if not self._lateDone and t > form.Deadline then
		self._lateDone = true
		for m = 1, self._tl.Members do
			if not self._placed[index][m] then
				local mark = form.Marks[m]
				local token = f.Floor.Tokens["Token" .. m]
				TweenService:Create(token, TweenInfo.new(0.3), { Position = UDim2.fromScale(mark[1], mark[2]) }):Play()
				if self._dragging == m then
					self._dragging = nil
				end
			end
			f.Floor.Marks["Mark" .. m].Visible = false
		end
		self._selected = nil
	end
	-- beats coming into the ring
	local slot = 0
	local beats = f.Lane.Beats
	for i, form2 in self._tl.Formations do
		for j, at in form2.Beats do
			local key = i * 100 + j
			local dt = at - t
			if not self._judged[key] then
				if dt < -Constants.EVENTS.Rehearsal.Window.Ok then
					self._judged[key] = "Miss"
					self._judgedCount += 1
					self:_judge("Miss")
				elseif dt < (860 - RING_X) / BEAT_SPEED and slot < 12 then
					slot += 1
					local b = beats["Beat" .. slot]
					b.Visible = true
					b.Position = UDim2.fromOffset(RING_X + dt * BEAT_SPEED, 44)
				end
			end
		end
	end
	for s = slot + 1, 12 do
		beats["Beat" .. s].Visible = false
	end
	local play = self:_livePlay()
	local trainees = math.max(1, #(self._squad or {}))
	local _, stars = AgencyStats.Score(self._factor, play)
	self:_progress(play, `+{(Constants.EVENTS.Rehearsal.Train[stars] or 0) * trainees} DANCE`)
end

-- a rough Play so far (the server's is the one that counts)
function AgencyEvent:_livePlay(): number
	local R = Constants.EVENTS.Rehearsal
	local placed, marks = 0, 0
	for i = 1, self._form do
		marks += self._tl.Members
		for _ in self._placed[i] or {} do
			placed += 1
		end
	end
	local move = if marks > 0 then placed / marks else 0
	local beat = if self._judgedCount > 0 then self._quality / self._judgedCount else 0
	return math.clamp(R.MoveWeight * move + (1 - R.MoveWeight) * beat, 0, 1)
end

function AgencyEvent:_enterFormation(index: number, form)
	local f = self._frame.Rehearsal
	self._form = index
	self._placed[index] = {}
	self._lateDone = false
	self._selected = nil
	for m = 1, self._tl.Members do
		local mark = f.Floor.Marks["Mark" .. m]
		mark.Position = UDim2.fromScale(form.Marks[m][1], form.Marks[m][2])
		mark.Visible = true
		mark.Done.Visible = false
		mark.BackgroundTransparency = 0.45
		pop(f.Floor.Tokens["Token" .. m], 1.15)
	end
end

-- a trainee picked up (drag) or tapped (select, then tap the mark)
function AgencyEvent:_grab(m: number, input: InputObject)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	if not self:_canMove(m) then
		return
	end
	self._dragging = m
	self._dragFrom = input.Position
	self._dragInput = input
	self._selected = m
	pop(self._frame.Rehearsal.Floor.Tokens["Token" .. m], 1.2)
end

function AgencyEvent:_canMove(m: number): boolean
	local t = self:_now()
	if t < 0 or not self._tl or self._form == 0 then
		return false
	end
	local form = self._tl.Formations[self._form]
	return t <= form.Deadline and not self._placed[self._form][m]
end

-- the pointer on the floor, 0–1
function AgencyEvent:_floorPoint(pos: Vector3): Vector2
	local floor = self._frame.Rehearsal.Floor
	local rel = (Vector2.new(pos.X, pos.Y) - floor.AbsolutePosition) / floor.AbsoluteSize
	return Vector2.new(math.clamp(rel.X, 0.04, 0.96), math.clamp(rel.Y, 0.2, 0.84))
end

function AgencyEvent:_drag(input: InputObject)
	local m = self._dragging
	if not m then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement and input ~= self._dragInput then
		return
	end
	if not self:_canMove(m) then
		self._dragging = nil
		return
	end
	local p = self:_floorPoint(input.Position)
	self._frame.Rehearsal.Floor.Tokens["Token" .. m].Position = UDim2.fromScale(p.X, p.Y)
end

function AgencyEvent:_drop(input: InputObject)
	local m = self._dragging
	if not m or (input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch) then
		return
	end
	self._dragging = nil
	local moved = self._dragFrom and (Vector2.new(input.Position.X, input.Position.Y) - Vector2.new(self._dragFrom.X, self._dragFrom.Y)).Magnitude or 0
	if moved < 8 then
		return -- a tap: stays selected, the next floor tap moves it
	end
	self:_tryPlace(m, self:_floorPoint(input.Position))
end

-- a tap on the floor with a trainee selected walks them there
function AgencyEvent:_floorTap(input: InputObject)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local m = self._selected
	if not m or self._dragging or not self:_canMove(m) then
		return
	end
	local p = self:_floorPoint(input.Position)
	self._frame.Rehearsal.Floor.Tokens["Token" .. m].Position = UDim2.fromScale(p.X, p.Y)
	self:_tryPlace(m, p)
end

function AgencyEvent:_tryPlace(m: number, p: Vector2)
	if not self:_canMove(m) then
		return
	end
	local form = self._tl.Formations[self._form]
	local mark = form.Marks[m]
	local floor = self._frame.Rehearsal.Floor
	local aspect = floor.AbsoluteSize.Y / math.max(1, floor.AbsoluteSize.X)
	local dx, dy = p.X - mark[1], (p.Y - mark[2]) * aspect
	if math.sqrt(dx * dx + dy * dy) > SNAP then
		Sounds.Play("Wrong", { Volume = 0.25 })
		return
	end
	local t = self:_now()
	self._placed[self._form][m] = true
	self._selected = nil
	table.insert(self._input.Marks, { self._form, m, t })
	local token = floor.Tokens["Token" .. m]
	token.Position = UDim2.fromScale(mark[1], mark[2])
	local markFrame = floor.Marks["Mark" .. m]
	markFrame.Done.Visible = true
	markFrame.BackgroundTransparency = 0.1
	pop(token, 1.3)
	Sounds.Play("Correct", { Volume = 0.35 })
end

function AgencyEvent:_hit()
	local t = self:_now()
	if t < 0 or not self._tl or self._event ~= "Rehearsal" or not self._live then
		return
	end
	if #self._input.Hits < 400 then
		table.insert(self._input.Hits, t)
	end
	pop(self._frame.Rehearsal.Lane.Ring, 1.2)
	-- the closest beat still open
	local bestKey, bestDt = nil, math.huge
	for i, form in self._tl.Formations do
		for j, at in form.Beats do
			local key = i * 100 + j
			local dt = math.abs(at - t)
			if not self._judged[key] and dt < bestDt then
				bestKey, bestDt = key, dt
			end
		end
	end
	local judged = bestKey and AgencyEvents.Rehearsal.Judge(bestDt)
	if judged then
		self._judged[bestKey] = judged
		self._judgedCount += 1
		self._quality += Constants.EVENTS.Rehearsal.Quality[judged]
		self:_judge(judged)
	else
		self:_judge("Extra")
	end
end

function AgencyEvent:_judge(kind: string)
	local label = self._frame.Rehearsal.Lane.Judge
	if kind == "Miss" or kind == "Extra" then
		self:_setCombo(0)
		label.Text = if kind == "Miss" then "MISS" else "OFF BEAT"
		label.TextColor3 = RED
		if kind == "Extra" then
			Sounds.Play("Wrong", { Volume = 0.2 })
		end
	else
		self:_setCombo(self._combo + 1)
		label.Text = string.upper(kind) .. "!"
		label.TextColor3 = JUDGE_COLOURS[kind]
		Sounds.Play(if kind == "Perfect" then "Perfect" else "Correct", { Volume = 0.3 })
	end
end

-- [[ Fan Meet ]]

function AgencyEvent:_setupFanMeet()
	local f = self._frame.FanMeet
	self._input = { Acts = {} }
	self._sim = AgencyEvents.FanMeet.Sim.new(self._tl)
	self._shownIndex = nil
	for i = 1, 3 do
		local card = f.Squad["Card" .. i]
		local entry, info = self:_card(i)
		card.Visible = entry ~= nil
		if info then
			card.Art.Image = info.Member.Art
			card.Who.Text = string.upper(info.Member.Name)
		end
	end
	f.Banner.Label.Text = "FAN MEET"
	f.Pop.Text = ""
	f.Bubble.Visible = false
	self:_paintLine(0)
end

-- the line from the fan at the front (sim.Index) back
function AgencyEvent:_paintLine(t: number)
	local f = self._frame.FanMeet
	local sim = self._sim
	for slot = 1, 5 do
		local fan = f.Line["Fan" .. slot]
		local index = sim.Index + slot - 1
		local data = self._tl.Fans[index]
		fan.Visible = data ~= nil and not sim.Over
		if data then
			fan.Body.BackgroundColor3 = BODY_COLOURS[(index - 1) % #BODY_COLOURS + 1]
			fan.Hair.BackgroundColor3 = HAIR_COLOURS[(index * 7) % #HAIR_COLOURS + 1]
			fan.Golden.Visible = data.Golden == true
		end
	end
	-- the front fan's bubble once they've stepped up
	local front = sim:Fan()
	local ready = front and not sim.Over and t >= sim.Appear
	f.Bubble.Visible = ready == true
	if ready then
		local kind = front.Kind
		f.Bubble.BackgroundColor3 = Build.ACTION_COLOURS[kind]
		f.Bubble.Label.Text = Build.ACTION_LABELS[kind]
		local left = 1 - (t - sim.Appear) / front.Patience
		f.Bubble.Patience.Fill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
	end
	if self._shownIndex ~= sim.Index then
		self._shownIndex = sim.Index
		pop(f.Bubble, 1.2)
	end
end

function AgencyEvent:_tickFanMeet(t: number)
	local sim = self._sim
	local left = sim:Advance(t)
	if left > 0 then
		self:_fanPop("MISSED", RED)
		self:_setCombo(0)
	end
	self:_paintLine(t)
	local play = sim:Play()
	local event = Constants.EVENTS.FanMeet
	local fans = AgencyStats.Rewards(event, #self._squad, self._factor, play, self._paid).Fans
	self:_progress(play, `+{comma(fans)} FANS`)
	if sim.GoldenLeft > 0 then
		self._frame.FanMeet.Banner.Label.Text = `GOLDEN ×2 · {sim.GoldenLeft} LEFT`
	else
		self._frame.FanMeet.Banner.Label.Text = "FAN MEET"
	end
end

function AgencyEvent:_fanPop(text: string, colour: Color3)
	local p = self._frame.FanMeet.Pop
	p.Text = text
	p.TextColor3 = colour
	pop(p, 1.4)
end

function AgencyEvent:_act(kind: number)
	local t = self:_now()
	if t < 0 or self._event ~= "FanMeet" or not self._sim or not self._live then
		return
	end
	if #self._input.Acts < 400 then
		table.insert(self._input.Acts, { t, kind })
	end
	local outcome = self._sim:Act(t, kind)
	pop(self._frame.FanMeet.Actions["Action" .. kind], 1.1)
	if outcome == "Perfect" or outcome == "Served" then
		self:_setCombo(self._sim.Combo)
		self:_fanPop(if outcome == "Perfect" then "PERFECT!" else "NICE!", if outcome == "Perfect" then YELLOW else MINT)
		Sounds.Play(if outcome == "Perfect" then "Perfect" else "Correct", { Volume = 0.3 })
	elseif outcome == "Wrong" then
		self:_setCombo(0)
		self:_fanPop("WRONG ONE", RED)
		Sounds.Play("Wrong", { Volume = 0.3 })
	end
end

-- [[ The result ]]

function AgencyEvent:_showResult(packet)
	local f = self._frame
	local card = f.Result.Card
	f.Result.Visible = true
	pop(card, 0.8)
	local name = Constants.EVENTS[self._event].Name
	if not packet then
		card.Band.Kicker.Text = string.upper(name)
		card.Band.Title.Text = "That didn't count"
		for i = 1, 3 do
			card.Stars["Star" .. i].TextColor3 = SAND
		end
		for _, k in { "Play", "Fans", "XP", "Coins" } do
			card[k].Value.Text = "–"
		end
		card.Train.Text = ""
		return
	end
	local titles = { "Good effort!", "Nice work!", "Flawless!" }
	card.Band.Kicker.Text = `{string.upper(name)} · FINISHED`
	card.Band.Title.Text = titles[packet.Stars] or "Sat that one out"
	card.Play.Value.Text = `{math.floor((packet.Play or 0) * 100 + 0.5)}%`
	card.Fans.Value.Text = `+{comma(packet.Fans or 0)}`
	card.XP.Value.Text = `+{comma(packet.XP or 0)}`
	card.Coins.Value.Text = if packet.Paid then `+{comma(packet.Coins or 0)}` else "cap"
	local lines = {}
	for i, entry in self._squad or {} do
		local info = Albums.Card(entry.Id)
		local pts = packet.Train and packet.Train[entry.Id] or 0
		if info then
			table.insert(lines, `{info.Member.Name} +{pts}` .. (if pts == 0 then " (maxed)" else ""))
		end
		if i >= 3 then
			break
		end
	end
	local stat = if self._event == "Rehearsal" then "Dance" else "Charm & Visual"
	card.Train.Text = `{stat} training: {table.concat(lines, " · ")}\nAgency Fans: {comma(packet.TotalFans or 0)}`
	for i = 1, 3 do
		card.Stars["Star" .. i].TextColor3 = SAND
	end
	local token = self._token
	task.spawn(function()
		for i = 1, packet.Stars or 0 do
			task.wait(0.35)
			if self._token ~= token then
				return
			end
			local star = card.Stars["Star" .. i]
			star.TextColor3 = YELLOW
			pop(star, 1.6)
			Sounds.Play("Perfect", { Pitch = 1 + i * 0.1 })
		end
		Sounds.Play("Success")
	end)
end

function AgencyEvent:PadFocus(): GuiObject?
	local f = self._frame
	if f.Result.Visible then
		return f.Result.Card.Again
	end
	return if self._event == "Rehearsal" then f.Rehearsal.Hit else f.FanMeet.Actions.Action1
end

-- [[ Controller ]]

function AgencyEvent:_bindKeys()
	local actionKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }
	ContextActionService:BindActionAtPriority(KEYS, function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		local key = input.KeyCode
		if self._event == "Rehearsal" and (key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA) then
			self:_hit()
			return Enum.ContextActionResult.Sink
		end
		local i = table.find(actionKeys, key)
		if self._event == "FanMeet" and i then
			self:_act(i)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value + 50, Enum.KeyCode.Space, Enum.KeyCode.ButtonA, table.unpack(actionKeys))
end

-- out of the event: back to the screen that opened it (opts.Back), or closed
function AgencyEvent:_leave()
	if self._back then
		self._interface:Open(self._back)
	else
		self._interface:Close()
	end
end

function AgencyEvent:Activate(opts)
	self._event = if type(opts) == "table" and Constants.EVENTS[opts.Event] then opts.Event else "Rehearsal"
	self._back = if type(opts) == "table" and type(opts.Back) == "string" then opts.Back else nil
	UserInputService.ModalEnabled = true
	self:_bindKeys()
	self:_begin()
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	self._frame.Visible = true
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function AgencyEvent:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	if self._live then
		AgencyRemote:Fire({ Action = "Leave" })
	end
	self.State = "Deactivating"
	ContextActionService:UnbindAction(KEYS)
	UserInputService.ModalEnabled = false
	self:_clear()
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function AgencyEvent:Destroy()
	self._janitor:Destroy()
end

return AgencyEvent
