--| RapidController ("Rapid")
-- Rapid Fire, full screen (design board "92b · Rapid Fire v3"; the server side is
-- Engine/RapidService). Opened from PLAY › Rapid Fire (PlayController), anywhere on the street.
-- A run: the server sends a batch of songs (clip + four options); each one plays from its usual
-- start until you pick an answer, the server says if it was right and how the clock moved
-- (+5…+1 s for right answers by speed, −3 s for wrong ones), and the next song (already
-- loaded) starts. The clock is the server's: this screen counts down from what it last said.
-- When it hits 0 (or Close is pressed), the results show (your run, coins, XP, today's cap,
-- this week's rank) with BACK TO STREET and GO AGAIN.
-- Clips load a batch ahead (./SongBatch); one that won't load is swapped by the server for
-- another song ("Swapped"), re-shown if it's the one playing.
-- The UI lives in Studio (Interface.Frames.Rapid, built by ./Build.Rapid).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local SongBatch = require(script.SongBatch)
local BackgroundMusic = require(script.Parent.Parent.Parent.BackgroundMusic) -- Client/BackgroundMusic

local LOCAL_PLAYER = Players.LocalPlayer
local RapidRemote = Bridgenet.ReferenceBridge("RapidRemote")
local RAPID = DuelConstants.RAPID
local PRELOAD = 5 -- songs loaded ahead of the one playing

local C = Color3.fromHex
local ANSWER = { Idle = C("FFFFFF"), Picked = C("FFE07A"), Right = C("A7E9B8"), Wrong = C("FFD2CE") }
local STEP = { Done = C("A7E9B8"), Now = C("FFE07A"), Ahead = C("FFFFFF") }
local DELTA = { Plus = C("A7E9B8"), Minus = C("FFB4A8") }
local ROW = { Right = C("FBF7F0"), Wrong = C("FFE4E1") }
local BAR = { Full = C("A7E9B8"), Over = C("FFB4A8") }
local POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- the streak rows best last: { from, coins }
local ROWS = {}
for i = #RAPID.COINS, 1, -1 do
	table.insert(ROWS, RAPID.COINS[i])
end

local function comma(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function clockText(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local Rapid = {}
Rapid.__index = Rapid

function Rapid.new()
	local self = setmetatable({}, Rapid)
	self.Name = "Rapid"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._run = Janitor.new()
	self._batch = SongBatch.new(PRELOAD)
	self._songs = self._batch.Songs -- (the batch's tables: slot → song / clip)
	self._snips = self._batch.Snips
	self._index = 0
	self._answered = false
	self._live = false -- a run is going (Start sent, no End yet)
	self._deadline = 0 -- os.clock() the clock hits 0 (this side's copy of the server's)
	self._frozen = nil :: number? -- time shown while the clock stands still after an answer
	self._streak = 0
	return (self :: any) :: UITypes.Controller
end

function Rapid:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Rapid")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	local run, res = self._frame.Run, self._frame.Results
	for i = 1, 4 do
		local a = run.Main["Answer" .. i]
		self._janitor:Add(a.Activated:Connect(function()
			self:_guess(i)
		end))
	end
	self._janitor:Add(self._frame.Header.Close.Activated:Connect(function()
		if self._live then
			self._leaving = true
			RapidRemote:Fire({ Action = "Leave" }) -- the results come back with End
		else
			self._interface:Close()
		end
	end))
	self._janitor:Add(res.Summary.Back.Activated:Connect(function()
		self._interface:Close()
	end))
	self._janitor:Add(res.Summary.Again.Activated:Connect(function()
		self:_begin()
	end))
	self._janitor:Add(RapidRemote:Connect(function(packet)
		self:_onPacket(packet)
	end), "Disconnect")
	self._janitor:Add(function()
		self._run:Destroy()
	end, true)
end

-- [[ A run ]]

function Rapid:_clear()
	self._run:Cleanup()
	self._batch:Clear()
	self._index = 0
	self._answered = false
	self._frozen = nil
	self._streak = 0
	self._leaving = false
	self._show_token = (self._show_token or 0) + 1 -- stops a results show still running
end

function Rapid:_begin()
	self:_clear()
	local frame = self._frame
	frame.Run.Visible = true
	frame.Run.TimesUp.Visible = false
	frame.Results.Visible = false
	frame.Header.Sub.Text = "Keep the clock alive"
	local main = frame.Run.Main
	main.Loading.Visible = true
	main.Head.Time.Text = clockText(RAPID.CLOCK)
	main.Head.Bar.Fill.Size = UDim2.fromScale(1, 1)
	main.Head.Delta.Visible = false
	self:_paintSide(0, 0)
	self._live = true
	RapidRemote:Fire({ Action = "Start" })
end

function Rapid:_onPacket(packet)
	if type(packet) ~= "table" or self.State == "Inactive" then
		return
	end
	local m = packet.Message
	if m == "Start" then
		self:_add(packet.Songs)
		-- tell the server once the first clip can play (or its swap's has), so the clock doesn't
		-- burn on loading
		self._run:Add(task.spawn(function()
			self._batch:WaitReady(1, RAPID.READY_TIMEOUT)
			RapidRemote:Fire({ Action = "Ready" })
		end), true)
	elseif m == "Go" then
		self._deadline = os.clock() + (tonumber(packet.TimeLeft) or RAPID.CLOCK)
		self._frame.Run.Main.Loading.Visible = false
		self:_tick()
		self:_show(1)
	elseif m == "Result" then
		self:_result(packet)
	elseif m == "Swapped" and type(packet.Song) == "table" then
		-- a clip that wouldn't load: a new song in its slot (shown again if it's on screen)
		self._batch:Replace(packet.Song)
		if packet.Song.Index == self._index and not self._answered and self._live then
			self:_show(self._index)
		end
	elseif m == "End" then
		self:_end(packet.Run or {})
	elseif m == "Busy" then
		self._live = false
		Sounds.Play("Wrong")
		self._interface:Close()
		local hud = self._interface:GetController("HUD") :: any
		if hud and hud.Toast then
			hud:Toast(packet.Text or "Can't start Rapid Fire right now")
		end
	end
end

-- new songs from the server: kept, and the next few loaded
function Rapid:_add(songs)
	self._batch:Add(songs)
	self:_preload()
end

function Rapid:_preload()
	self._batch:Preload(math.max(1, self._index))
end

function Rapid:_show(index: number)
	local song = self._songs[index]
	if not song then
		return
	end
	-- the last song fades out as the next one starts
	local last = self._snips[self._index]
	if last and self._index ~= index then
		last:FadeAndDestroy(0.25)
		self._snips[self._index] = nil
	end
	self._index = index
	self._answered = false
	local main = self._frame.Run.Main
	for i = 1, 4 do
		local a = main["Answer" .. i]
		local opt = song.Options[i]
		a.Visible = opt ~= nil
		a.BackgroundColor3 = ANSWER.Idle
		if opt then
			a.Title.Text = opt.Name
			a.Artist.Text = opt.Artist
		end
	end
	main.Now.Label.Text = `SONG {index} · NOW PLAYING`
	self:_preload()
	local snip = self._snips[index]
	if snip then
		snip:Play(600) -- from its usual start, until the answer
	end
end

function Rapid:_guess(i: number)
	if not self._live or self._answered or self._index == 0 then
		return
	end
	local song = self._songs[self._index]
	local opt = song and song.Options[i]
	if not opt then
		return
	end
	self._answered = true
	self._picked = i
	self._frame.Run.Main["Answer" .. i].BackgroundColor3 = ANSWER.Picked
	RapidRemote:Fire({ Action = "Guess", Index = self._index, Id = opt.Id })
end

function Rapid:_result(packet)
	local main = self._frame.Run.Main
	local song = self._songs[packet.Index]
	for i = 1, 4 do
		local opt = song and song.Options[i]
		local a = main["Answer" .. i]
		if opt and opt.Id == packet.Answer then
			a.BackgroundColor3 = ANSWER.Right
		elseif i == self._picked then
			a.BackgroundColor3 = ANSWER.Wrong
		end
	end
	-- the song fades right down so the cue can be heard: a soft ding that climbs a little with
	-- the streak, or a gentle "nope"
	local snip = self._snips[packet.Index]
	if snip and snip.Sound then
		TweenService:Create(snip.Sound, TweenInfo.new(0.15), { Volume = snip.Sound.Volume * 0.15 }):Play()
	end
	if packet.Correct then
		Sounds.Play("Correct", { Volume = 1.6, Pitch = 1 + math.min(tonumber(packet.Streak) or 0, 20) * 0.015 })
	else
		Sounds.Play("NotifyError", { Volume = 2 })
	end
	-- the clock: stands still for GAP showing the new time, then runs on from there
	local left = tonumber(packet.TimeLeft) or 0
	self._frozen = left
	self._deadline = os.clock() + RAPID.GAP + left
	local delta = main.Head.Delta
	local d = tonumber(packet.Delta) or 0
	delta.Text = if d >= 0 then `+{d}s` else `−{-d}s`
	delta.BackgroundColor3 = if d >= 0 then DELTA.Plus else DELTA.Minus
	delta.Visible = true
	delta.Size = UDim2.fromOffset(60, 30)
	TweenService:Create(delta, POP, { Size = UDim2.fromOffset(84, 40) }):Play()
	self._streak = tonumber(packet.Streak) or 0
	self:_paintSide(self._streak, tonumber(packet.Coins) or 0)
	self:_add(packet.More)
	local nextIndex = packet.Index + 1
	self._run:Add(task.delay(RAPID.GAP, function()
		self._frozen = nil
		delta.Visible = false
		if self._live and left > 0 and self._songs[nextIndex] then
			self:_show(nextIndex)
		end
	end), true)
end

-- the left panel: streak, pay rows, this run's coins, today's cap, best, weekly rank
function Rapid:_paintSide(streak: number, coins: number)
	local side = self._frame.Run.Side
	side.Streak.Text = tostring(streak)
	local okBest, best = pcall(function()
		return PlayerData.Statistics.RapidBest.Get()
	end)
	side.BestToday.Text = `best ever {if okBest and best then best else 0}`
	for i, row in ROWS do
		local step = side:FindFirstChild("Step" .. i)
		if step then
			local upTo = ROWS[i + 1] and ROWS[i + 1][1] or math.huge
			step.BackgroundColor3 = if streak >= upTo then STEP.Done
				elseif streak >= row[1] or (i == 1 and streak == 0) then STEP.Now
				else STEP.Ahead
		end
	end
	side.RunCoins.Amount.Text = `+{coins}`
	local today = self:_today() + coins
	side.TodayBar.Fill.Size = UDim2.fromScale(math.clamp(today / RAPID.DAILY_FULL, 0, 1), 1)
	side.TodayBar.Fill.Visible = today > 0
	side.TodayBar.Fill.BackgroundColor3 = if today >= RAPID.DAILY_FULL then BAR.Over else BAR.Full
	side.TodayText.Text = if today >= RAPID.DAILY_FULL then "Daily limit hit · ¼ pay now" else `{comma(today)} / {comma(RAPID.DAILY_FULL)} · then ¼ pay`
	local rank = self:_rank()
	side.Rank.Badge.Text = if rank then `#{rank}` else "–"
	self._frame.Header.Coins.Amount.Text = comma(tonumber(LOCAL_PLAYER:GetAttribute("Coins")) or 0)
end

-- today's Rapid Fire coins before this run (the saved count, if it's today's)
function Rapid:_today(): number
	local ok, n = pcall(function()
		local day = math.floor(os.time() / 86400)
		return if PlayerData.Statistics.RapidDay.Get() == day then PlayerData.Statistics.RapidCoinsToday.Get() else 0
	end)
	return if ok and type(n) == "number" then n else 0
end

-- your place on this week's best-streak board (nil: not on it)
function Rapid:_rank(): number?
	local ok, entries = pcall(PlayerData.GetLeaderboard, "RapidWeekly")
	if ok and type(entries) == "table" then
		for _, e in entries do
			if e.UserId == LOCAL_PLAYER.UserId and type(e.Score) == "number" and e.Score > 0 then
				return e.Rank
			end
		end
	end
	return nil
end

-- the clock and the now-playing bars, every frame while the run screen is up
function Rapid:_tick()
	local main = self._frame.Run.Main
	local eq = main.Now.Eq
	local t = 0
	local bars, heights, targets = {}, {}, {}
	for i = 1, 12 do
		bars[i] = eq:FindFirstChild("Bar" .. i)
		heights[i] = 8
		targets[i] = 8
	end
	self._run:Add(RunService.Heartbeat:Connect(function(dt)
		local left = self._frozen or math.max(0, self._deadline - os.clock())
		main.Head.Time.Text = clockText(left)
		main.Head.Bar.Fill.Size = UDim2.fromScale(math.clamp(left / RAPID.CLOCK, 0, 1), 1)
		main.Head.Bar.Fill.Visible = left > 0
		-- the bars glide to new heights (a new target every so often, eased towards each frame)
		t += dt
		if t > 0.18 then
			t = 0
			for i = 1, 12 do
				targets[i] = if self._answered then 8 else math.random(10, 46)
			end
		end
		local k = 1 - math.exp(-dt * 10)
		for i = 1, 12 do
			local b = bars[i]
			if b then
				heights[i] += (targets[i] - heights[i]) * k
				b.Size = UDim2.fromOffset(11, math.floor(heights[i] + 0.5))
			end
		end
	end))
end

-- [[ Results ]]

local function tween(obj: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local t = TweenService:Create(obj, info, goal)
	t:Play()
	return t
end

-- counts a label up from 0 to n ("+n"), ticking as it goes
local function countUp(label: TextLabel, n: number, seconds: number, prefix: string, token: () -> boolean)
	local start = os.clock()
	local last = -1
	while token() do
		local k = math.clamp((os.clock() - start) / seconds, 0, 1)
		local v = math.floor(n * (1 - (1 - k) ^ 3) + 0.5)
		label.Text = prefix .. comma(v)
		if v ~= last and k < 1 and v % math.max(1, n // 12) == 0 then
			Sounds.Play("SpinTick", { Pitch = 0.9 + k * 0.5 })
		end
		last = v
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	label.Text = prefix .. comma(n)
end

-- The run's over: TIME'S UP! slams in over the run screen (shake + hit), then the results
-- build up piece by piece (the run's rows tick in, coins and XP count up, the best streak pops,
-- a new best gets its stamp and confetti, the buttons land last).
function Rapid:_end(run)
	self._live = false
	self._run:Cleanup()
	self._batch:Clear(0.4)
	self._show_token = (self._show_token or 0) + 1
	local token = self._show_token
	local alive = function()
		return self._show_token == token and self.State ~= "Inactive"
	end
	self._frame.Header.Coins.Amount.Text = comma(tonumber(LOCAL_PLAYER:GetAttribute("Coins")) or 0)
	self:_fillResults(run)
	task.spawn(function()
		if not self._leaving then
			self:_timesUp(alive)
		end
		if alive() then
			self:_reveal(run, alive)
		end
	end)
end

function Rapid:_timesUp(alive: () -> boolean)
	local run = self._frame.Run
	local up = run.TimesUp
	local stage = up.Stage
	local pop = stage.Pop
	for i = 1, 4 do
		run.Main["Answer" .. i].Active = false
	end
	up.Visible = true
	up.Dim.BackgroundTransparency = 1
	tween(up.Dim, TweenInfo.new(0.2), { BackgroundTransparency = 0.45 })
	pop.Scale = 2.4
	stage.Rotation = -14
	Sounds.Play("SpinLand")
	tween(pop, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
	tween(stage, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Rotation = -4 })
	task.wait(0.22)
	Sounds.Play("Lose", { Pitch = 1.1 })
	-- a quick shake of the whole run screen
	local home = run.Position
	for i = 1, 8 do
		if not alive() then
			break
		end
		run.Position = home + UDim2.fromOffset(math.random(-9, 9) * (1 - i / 9), math.random(-7, 7) * (1 - i / 9))
		task.wait(0.03)
	end
	run.Position = home
	task.wait(0.9)
	for i = 1, 4 do
		run.Main["Answer" .. i].Active = true
	end
end

-- everything the results show, filled in at once (the reveal animates it)
function Rapid:_fillResults(run)
	local frame = self._frame
	local scroll = frame.Results.List.Scroll
	local template = scroll.RowTemplate
	for _, c in scroll:GetChildren() do
		if c:IsA("Frame") and c ~= template then
			c:Destroy()
		end
	end
	for i, e in run.Log or {} do
		local row = template:Clone()
		row.Name = "Row" .. i
		row.LayoutOrder = i
		row.Visible = false
		row.BackgroundColor3 = if e.Correct then ROW.Right else ROW.Wrong
		row.Num.Text = tostring(i)
		row.Song.Text = `{e.Name} <font size="12" color="#6B6480">{e.Artist}</font>`
		row.Streak.Text = if e.Correct then tostring(e.Streak) else "✕"
		local d = tonumber(e.Delta) or 0
		row.Time.Text = if d >= 0 then `+{d}s` else `−{-d}s`
		row.Time.TextColor3 = if d >= 0 then C("2E8A4A") else C("C42A1F")
		row.Coins.Text = if (e.Earned or 0) > 0 then `+{e.Earned}` else "–"
		row.Parent = scroll
	end
	local best, prev = tonumber(run.Best) or 0, tonumber(run.PrevBest) or 0
	frame.Results.List.Total.Text.Text = `{run.Right or 0} right · best streak <font color="#E0382C">{best}</font>`
	local sum = frame.Results.Summary
	local newBest = best > prev and best > 0
	self._newBest = newBest
	sum.Title.Text = if newBest then "NEW BEST STREAK!" elseif self._leaving then "RUN OVER" else "TIME'S UP!"
	sum.Sub.Text = `{run.Songs or 0} songs · {run.Right or 0} right` .. (if newBest then ` · was {prev}` else ` · best ever {math.max(prev, best)}`)
	sum.Coins.Value.Text = "+0"
	sum.Coins.Sub.Text = if run.Capped then "daily limit: ¼ pay" else "streak pay"
	sum.XP.Value.Text = "+0"
	sum.XP.Sub.Text = if run.XPCapped then "daily limit: ¼ XP" else `{DuelConstants.XP_CORRECT} a right answer`
	sum.Best.Value.Text = tostring(best)
	sum.Best.Sub.Text = if newBest then `was {prev}` else `best ever {math.max(prev, best)}`
	sum.Best.Stamp.Visible = false
	local today = tonumber(run.Today) or 0
	sum.Today.Count.Text = `{comma(math.min(today, RAPID.DAILY_FULL))} / {comma(RAPID.DAILY_FULL)}`
	sum.Today.Bar.Fill.BackgroundColor3 = if today >= RAPID.DAILY_FULL then BAR.Over else BAR.Full
	sum.Today.Bar.Fill.Size = UDim2.fromScale(0, 1)
	sum.Today.Bar.Fill.Visible = today > 0
	self._todayScale = math.clamp(today / RAPID.DAILY_FULL, 0, 1)
	local rank = self:_rank()
	sum.Rank.Badge.Text = if rank then `#{rank}` else "–"
	sum.Rank.Sub.Text = if rank then "Updates every minute or so" else "Not on the board yet · it updates every minute or so"
end

function Rapid:_reveal(run, alive: () -> boolean)
	local frame = self._frame
	local res = frame.Results
	local list, sum = res.List, res.Summary
	frame.Run.Visible = false
	frame.Run.TimesUp.Visible = false
	res.Visible = true
	frame.Header.Sub.Text = if self._leaving then "Run over" else "Time's up!"
	local slide = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	-- the panels slide in from the sides
	for _, pair in { { list, res.ListShadow, -700 }, { sum, res.SummaryShadow, 760 } } do
		for i = 1, 2 do
			local p = pair[i]
			local home = p:GetAttribute("Home") or p.Position
			p:SetAttribute("Home", home)
			p.Position = home + UDim2.fromOffset(pair[3], 0)
			tween(p, slide, { Position = home })
		end
	end
	local hide = { sum.Coins, sum.XP, sum.Best, sum.Today, sum.Rank, sum.Back, sum.Again, sum.BackShadow, sum.AgainShadow, sum.CoinsShadow, sum.XPShadow, sum.BestShadow }
	for _, o in hide do
		o.Visible = false
	end
	Sounds.Play("PullResults")
	task.wait(0.45)

	-- the run's rows tick in (the last ones only, if it was a long run)
	local rows = {}
	for _, c in list.Scroll:GetChildren() do
		if c:IsA("Frame") and c.Name ~= "RowTemplate" then
			table.insert(rows, c)
		end
	end
	table.sort(rows, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	local animateFrom = math.max(1, #rows - 11)
	for i, row in rows do
		row.Visible = true
		if i >= animateFrom and alive() then
			Sounds.Play("CardPop", { Pitch = 0.85 + (i - animateFrom) * 0.04, Volume = 0.35 })
			task.wait(0.07)
		end
	end
	list.Scroll.CanvasPosition = Vector2.new(0, 1e6)
	if not alive() then
		return
	end

	-- the tiles: coins and XP count up, then the best streak
	-- each piece lands with its own pop, a step higher than the last
	local pops = 0
	local function pop(o: GuiObject, shadow: GuiObject?, sound: string?)
		pops += 1
		if sound then
			Sounds.Play(sound)
		else
			Sounds.Play("CardPop", { Pitch = 0.9 + pops * 0.06 })
		end
		o.Visible = true
		if shadow then
			shadow.Visible = true
		end
		local size = o:GetAttribute("Size") or o.Size
		o:SetAttribute("Size", size)
		o.Size = UDim2.new(size.X.Scale, size.X.Offset * 0.6, size.Y.Scale, size.Y.Offset * 0.6)
		tween(o, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size })
	end
	pop(sum.Coins, sum.CoinsShadow)
	countUp(sum.Coins.Value, tonumber(run.Coins) or 0, 0.9, "+", alive)
	pop(sum.XP, sum.XPShadow)
	countUp(sum.XP.Value, tonumber(run.XP) or 0, 0.6, "+", alive)
	if not alive() then
		return
	end
	pop(sum.Best, sum.BestShadow)
	task.wait(0.35)
	if self._newBest and alive() then
		local stamp = sum.Best.Stamp
		stamp.Visible = true
		stamp.Pop.Scale = 2.2
		tween(stamp.Pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		Sounds.Play("Perfect")
		Sounds.Play("FansCheer", { Volume = 0.35 })
		self:_confetti()
		task.wait(0.5)
	end

	-- today's cap fills, the rank and the buttons land last
	pop(sum.Today)
	tween(sum.Today.Bar.Fill, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(self._todayScale or 0, 1) })
	task.wait(0.25)
	pop(sum.Rank)
	task.wait(0.25)
	pop(sum.Back, sum.BackShadow)
	task.wait(0.15)
	pop(sum.Again, sum.AgainShadow, "NotifySuccess") -- a bright rising chime: go again!
end

-- confetti bursting up from the Best tile and falling across the screen
function Rapid:_confetti()
	local box = self._frame.Results:FindFirstChild("Confetti")
	if not box then
		return
	end
	for _, bit in box:GetChildren() do
		if bit:IsA("Frame") then
			bit.Visible = true
			bit.Position = UDim2.fromOffset(1100 + math.random(-40, 40), 300)
			bit.Rotation = math.random(0, 360)
			bit.BackgroundTransparency = 0
			local x = math.random(620, 1260)
			local peak = math.random(40, 220)
			local up = TweenService:Create(bit, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(x, peak), Rotation = bit.Rotation + 180 })
			up:Play()
			up.Completed:Once(function()
				TweenService:Create(bit, TweenInfo.new(1.6 + math.random() * 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Position = UDim2.fromOffset(x + math.random(-80, 80), 780),
					Rotation = bit.Rotation + math.random(180, 540),
					BackgroundTransparency = 0.3,
				}):Play()
			end)
		end
	end
end

-- [[ Controller ]]

function Rapid:Activate()
	-- the songs need silence: the playlist fades out and pauses until the screen closes
	BackgroundMusic.Duck()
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

function Rapid:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	if self._live then
		RapidRemote:Fire({ Action = "Leave" })
		self._live = false
	end
	self.State = "Deactivating"
	self:_clear()
	BackgroundMusic.Resume()
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Rapid:Destroy()
	self._janitor:Destroy()
end

return Rapid
