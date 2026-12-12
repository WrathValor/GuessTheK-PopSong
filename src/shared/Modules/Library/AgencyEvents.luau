--| AgencyEvents
-- Agency mode's minigames as data (Constants/AgencyConstants EVENTS; design boards "128c · Fan
-- Meet" and "128h · Rehearsal"). The server sends a seed; both sides build the same timeline from
-- it, the client plays it and sends back what the player did (with times from the end of the
-- count-in), and the server re-scores that with the same code here. A Play from 0 to 1 comes out.
--
-- Rehearsal.Build(seed, members) → { Formations = { { Start, Beat, Deadline, Marks = { {X, Y} },
--     HitStart, Beats = { t } } }, Duration }
--   Each formation: a Move 8-count (get every member to their mark by count 8: Deadline), then a
--   Hit 8-count (tap as each beat crosses the ring). Marks are on a 0–1 floor (y 0 = the mirror).
-- Rehearsal.Judge(dt) → "Perfect" | "Good" | "Ok" | nil, for a tap dt seconds off a beat
-- Rehearsal.Score(tl, input) → play, detail. input = { Marks = { {f, m, t} }, Hits = { t } }
--
-- FanMeet.Build(seed) → { Fans = { { Kind, Patience, Golden } }, Duration }
-- FanMeet.Sim.new(tl): the line, stepped by time. :Advance(t) lets fans run out of patience up to
--   t; :Act(t, kind) is a tap (→ "Perfect" | "Served" | "Wrong" | nil when it doesn't count). The
--   client drives it live; the server replays the taps through it, so both agree.
-- FanMeet.Score(tl, input) → play, detail. input = { Acts = { {t, kind} } }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Constants.AgencyConstants)

local AgencyEvents = {}

local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n > -1e6 and n < 1e6
end
AgencyEvents.Finite = finite

-- [[ Rehearsal ]]

local Rehearsal = {}
AgencyEvents.Rehearsal = Rehearsal
local R = Constants.EVENTS.Rehearsal

-- `n` spots in a shape across the floor (x 0.12–0.88, y 0.28–0.86)
local function shape(rng: Random, n: number, last: string?): ({ { number } }, string)
	local kinds = { "Line", "V", "Arrow", "Diagonal", "Stagger", "Arc" }
	local kind = kinds[rng:NextInteger(1, #kinds)]
	while kind == last do
		kind = kinds[rng:NextInteger(1, #kinds)]
	end
	local out = {}
	for i = 1, n do
		local k = if n == 1 then 0.5 else (i - 1) / (n - 1) -- 0..1 across
		local x = lerp(0.16, 0.84, k)
		local y
		if kind == "Line" then
			y = 0.56
		elseif kind == "V" then
			y = lerp(0.36, 0.78, 1 - math.abs(k - 0.5) * 2)
		elseif kind == "Arrow" then
			y = lerp(0.36, 0.78, math.abs(k - 0.5) * 2)
		elseif kind == "Diagonal" then
			y = lerp(0.32, 0.82, k)
		elseif kind == "Stagger" then
			y = if i % 2 == 0 then 0.4 else 0.74
		else
			y = 0.78 - math.sin(k * math.pi) * 0.4
		end
		if n == 1 then
			x, y = lerp(0.25, 0.75, rng:NextNumber()), lerp(0.4, 0.76, rng:NextNumber())
		end
		table.insert(out, { x, y })
	end
	-- who goes where is shuffled, so members cross the floor
	for i = #out, 2, -1 do
		local j = rng:NextInteger(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out, kind
end

function Rehearsal.Build(seed: number, members: number): any
	local rng = Random.new(seed)
	members = math.clamp(math.floor(members), 1, 7)
	local formations = {}
	local t = R.Lead
	local last
	for f = 1, R.Formations do
		local k = (f - 1) / math.max(1, R.Formations - 1)
		local beat = 60 / lerp(R.BPM[1], R.BPM[2], k)
		local marks
		marks, last = shape(rng, members, last)
		local hitStart = t + 8 * beat
		-- beats on the counts, and the "&"s from the third formation
		local slots = {}
		for c = 0, 7 do
			table.insert(slots, c)
			if f >= 3 and c < 7 and rng:NextNumber() < R.OffBeat then
				table.insert(slots, c + 0.5)
			end
		end
		local want = math.min(#slots, math.floor(lerp(R.BeatsPerHit[1], R.BeatsPerHit[2], k) + 0.5))
		for i = #slots, 2, -1 do
			local j = rng:NextInteger(1, i)
			slots[i], slots[j] = slots[j], slots[i]
		end
		local beats = {}
		for i = 1, want do
			table.insert(beats, hitStart + slots[i] * beat)
		end
		table.sort(beats)
		table.insert(formations, {
			Start = t,
			Beat = beat,
			Deadline = t + 7.5 * beat, -- (count 8, with half a count of grace)
			Marks = marks,
			Shape = last,
			HitStart = hitStart,
			Beats = beats,
		})
		t = hitStart + 8 * beat
	end
	return { Formations = formations, Members = members, Duration = t + 0.5 }
end

function Rehearsal.Judge(dt: number): string?
	dt = math.abs(dt)
	if dt <= R.Window.Perfect then
		return "Perfect"
	elseif dt <= R.Window.Good then
		return "Good"
	elseif dt <= R.Window.Ok then
		return "Ok"
	end
	return nil
end

function Rehearsal.Score(tl: any, input: any): (number, any)
	local detail = { Placed = 0, Marks = #tl.Formations * tl.Members, Beats = 0, Perfect = 0, Good = 0, Ok = 0, Miss = 0, Extra = 0 }
	input = if type(input) == "table" then input else {}
	-- marks: each member once a formation, inside its Move 8-count, no two at once
	local byFormation: { [number]: { number } } = {}
	local seen, count = {}, 0
	for _, m in (if type(input.Marks) == "table" then input.Marks else {}) do
		if type(m) == "table" and finite(m[1]) and finite(m[2]) and finite(m[3]) then
			local f, who, at = math.floor(m[1]), math.floor(m[2]), m[3]
			local form = tl.Formations[f]
			local key = f * 10 + who
			if form and who >= 1 and who <= tl.Members and not seen[key] and at >= form.Start + R.MinMove and at <= form.Deadline then
				seen[key] = true
				byFormation[f] = byFormation[f] or {}
				table.insert(byFormation[f], at)
			end
		end
		count += 1
		if count > 100 then
			break
		end
	end
	for _, times in byFormation do
		table.sort(times)
		local prev = -math.huge
		for _, at in times do
			if at - prev >= 0.12 then
				detail.Placed += 1
				prev = at
			end
		end
	end
	-- beats: each tap can hit one beat, the closest one in its window
	local beats = {}
	for _, form in tl.Formations do
		for _, at in form.Beats do
			table.insert(beats, at)
		end
	end
	detail.Beats = #beats
	local hits = {}
	for _, h in (if type(input.Hits) == "table" then input.Hits else {}) do
		if finite(h) and #hits < #beats * 2 + 8 then
			table.insert(hits, h)
		end
	end
	table.sort(hits)
	local used = {}
	local quality = 0
	for _, at in beats do
		local best, bestDt = nil, math.huge
		for i, h in hits do
			if not used[i] then
				local dt = math.abs(h - at)
				if dt <= R.Window.Ok and dt < bestDt then
					best, bestDt = i, dt
				end
			end
		end
		local judged = best and Rehearsal.Judge(bestDt)
		if judged then
			used[best :: number] = true
			detail[judged] += 1
			quality += R.Quality[judged]
		else
			detail.Miss += 1
		end
	end
	for i in hits do
		if not used[i] then
			detail.Extra += 1
		end
	end
	local moveScore = if detail.Marks > 0 then detail.Placed / detail.Marks else 0
	local beatScore = if #beats > 0 then math.max(0, (quality - 0.25 * detail.Extra) / #beats) else 0
	local play = math.clamp(R.MoveWeight * moveScore + (1 - R.MoveWeight) * beatScore, 0, 1)
	return play, detail
end

-- [[ Fan Meet ]]

local FanMeet = {}
AgencyEvents.FanMeet = FanMeet
local F = Constants.EVENTS.FanMeet
local MAX_FANS = 200

function FanMeet.Build(seed: number): any
	local rng = Random.new(seed)
	local fans = {}
	local kinds = #F.Actions
	for i = 1, MAX_FANS do
		local kind = rng:NextInteger(1, kinds)
		-- never three of the same request in a row
		if i > 2 and fans[i - 1].Kind == kind and fans[i - 2].Kind == kind then
			kind = kind % kinds + 1
		end
		table.insert(fans, {
			Kind = kind,
			Patience = math.max(F.Patience[2], F.Patience[1] - F.Patience[3] * (i - 1)),
			Golden = i > 3 and rng:NextInteger(1, F.Golden) == 1,
		})
	end
	return { Fans = fans, Duration = F.Length }
end

local Sim = {}
Sim.__index = Sim
FanMeet.Sim = Sim

function Sim.new(tl: any)
	local self = setmetatable({}, Sim)
	self.Timeline = tl
	self.Index = 1 -- the fan at the front (or walking up)
	self.Appear = F.Walk -- when they're ready
	self.Points = 0
	self.Combo = 0
	self.BestCombo = 0
	self.GoldenLeft = 0
	self.Served = 0
	self.Perfect = 0
	self.Wrong = 0
	self.Missed = 0
	self.LastAct = -math.huge
	self.Over = false
	return self
end

function Sim:Fan(): any
	return self.Timeline.Fans[self.Index]
end

function Sim:Deadline(): number
	local fan = self:Fan()
	return self.Appear + (if fan then fan.Patience else 0)
end

-- the walk-up gets quicker on a combo
function Sim:_walk(): number
	return F.Walk * (if self.Combo >= 10 then 0.6 elseif self.Combo >= 5 then 0.8 else 1)
end

function Sim:_next(at: number)
	self.Index += 1
	self.Appear = at + self:_walk()
	if self.Index > #self.Timeline.Fans or self.Appear >= F.Length then
		self.Over = true
	end
end

-- fans whose patience ran out before `t` leave (a miss each). Returns how many left
function Sim:Advance(t: number): number
	local left = 0
	while not self.Over and self:Deadline() < math.min(t, F.Length) do
		self.Missed += 1
		self.Combo = 0
		left += 1
		self:_next(self:Deadline())
	end
	if t >= F.Length then
		self.Over = true
	end
	return left
end

function Sim:Act(t: number, kind: number): string?
	if not finite(t) or type(kind) ~= "number" then
		return nil
	end
	self:Advance(t)
	if self.Over or t - self.LastAct < F.MinGap or t < self.Appear then
		return nil
	end
	self.LastAct = t
	local fan = self:Fan()
	if kind ~= fan.Kind then
		self.Wrong += 1
		self.Combo = 0
		self.Points = math.max(0, self.Points - F.Wrong)
		return "Wrong"
	end
	local perfect = t - self.Appear <= fan.Patience * F.Fast
	local points = if perfect then F.Points.Perfect else F.Points.Served
	if self.GoldenLeft > 0 then
		points *= 2
		self.GoldenLeft -= 1
	end
	if fan.Golden then
		self.GoldenLeft = F.GoldenRun
	end
	self.Points += points
	self.Served += 1
	self.Combo += 1
	self.BestCombo = math.max(self.BestCombo, self.Combo)
	if perfect then
		self.Perfect += 1
	end
	self:_next(t)
	return if perfect then "Perfect" else "Served"
end

function Sim:Play(): number
	return math.clamp(self.Points / F.Target, 0, 1)
end

function FanMeet.Score(tl: any, input: any): (number, any)
	local sim = Sim.new(tl)
	local acts = {}
	for _, a in (if type(input) == "table" and type(input.Acts) == "table" then input.Acts else {}) do
		if type(a) == "table" and finite(a[1]) and finite(a[2]) and #acts < 400 then
			table.insert(acts, { a[1], math.floor(a[2]) })
		end
	end
	table.sort(acts, function(x, y)
		return x[1] < y[1]
	end)
	for _, a in acts do
		sim:Act(a[1], a[2])
	end
	sim:Advance(F.Length)
	return sim:Play(), { Served = sim.Served, Perfect = sim.Perfect, Wrong = sim.Wrong, Missed = sim.Missed, Combo = sim.BestCombo, Points = sim.Points }
end

-- [[ Both ]]

function AgencyEvents.Build(event: string, seed: number, members: number): any
	if event == "Rehearsal" then
		return Rehearsal.Build(seed, members)
	elseif event == "FanMeet" then
		return FanMeet.Build(seed)
	end
	return nil
end

function AgencyEvents.Score(event: string, tl: any, input: any): (number, any)
	if event == "Rehearsal" then
		return Rehearsal.Score(tl, input)
	elseif event == "FanMeet" then
		return FanMeet.Score(tl, input)
	end
	return 0, {}
end

return AgencyEvents
