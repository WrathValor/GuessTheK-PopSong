--| Runner
-- Encore Run's world, on this client only (nobody else sees it): three copies of the street
-- kit (ReplicatedStorage.Assets.EncoreRun.Chunk) laid end to end far off the map, a copy of
-- your avatar running down the four lanes, a lilac ghost of your best run, one gate at a time,
-- and the camera behind you. Chunks you've run past leapfrog to the front, so the street never
-- ends. EncoreController drives it: Begin, SetSpeed, PlaceGate, Move, the gate feedback, Stop.
-- The run goes +X from ORIGIN; lane 1 is on your left.
-- In a race, the rivals run beside you as see-through ghosts (Kit.RivalGhost, tagged with
-- Kit.RivalTag): SetRivals, then RivalPace as each passes a gate (the server's standings) and
-- RivalLane once your own gate has locked (the server only sends a rival's lane then, so nobody
-- can copy). A ghost's place on your street comes from the gates: it runs from the gate it last
-- passed towards the next one over its gate time, and passes through it as the server says it
-- did; it never collides and is only drawn on this client.
-- Far off, a gate's signs show only their lane's shape (Card.Far); within SIGN_NEAR seconds of
-- running they switch to the song (Card.Panel) with a pop. The road up to the gate has its lanes
-- painted (Kit.LanePaint: one copy, moved to each new gate).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local LOCAL_PLAYER = Players.LocalPlayer

local ORIGIN = Vector3.new(0, 0, 6000) -- far from the map: the run is out of everyone's sight
local CHUNKS = 3
local START_BACK = 40 -- studs of street behind the start line, so the camera (CAMERA_BACK) never sees the kit's end
local LANE_WIDTH = 5
local LANE_TIME = 0.16 -- seconds to switch lanes
local GHOST_LEAD = 8 -- studs the ghost runs ahead of you
local GHOST_LANE = 3
local GHOST_TAG_FADE = 8 -- studs: the ghost's tag fades out as it comes this close to you or the camera
local GHOST_TAG_HIDE = 2.5 -- and is gone when it's this close (overlapping)
local CAMERA_BACK, CAMERA_UP, CAMERA_AHEAD = 17, 10.5, 40
local FOV = 68
local RUN_ANIM = "rbxassetid://913376220" -- Roblox's R15 run, when the avatar's own isn't found
local C = Color3.fromHex
local RIGHT, WRONG = C("A7E9B8"), C("FF5A4E")
local LANE_SHAPES = { "●", "■", "▲", "◆" } -- (Build.LANE_SHAPES)
local LANE_COLOURS = { C("A7E9B8"), C("FF9EC4"), C("9ED8F5"), C("FFE07A") } -- (Build.LANE_COLOURS)
local RIVAL_LANES = { 1, 3, 4 } -- where the ghosts stand at the start, off your lane 2
local RIVAL_LANE_TIME = 0.35 -- seconds a ghost takes to move into the lane it picked
local RIVAL_SHOW = 160 -- studs: a ghost further from you than this isn't drawn
local RIVAL_TAG = 60 -- studs: its tag shows within this
local SIGN_NEAR = 1.5 -- seconds of running from a gate when its signs switch from the shape to the song
local SIGN_NEAR_MIN = 30 -- studs: and never later than this (a stumble slows you right down)
local SIGN_POP = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local Runner = {}
Runner.__index = Runner

local function laneZ(lane: number): number
	return (lane - 2.5) * LANE_WIDTH
end

-- a copy of your avatar for the run: anchored at the root, nothing else collides or scripts
local function copyAvatar(): (Model?, number)
	local char = LOCAL_PLAYER.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (char and humanoid and root) then
		return nil, 3
	end
	local was = char.Archivable
	char.Archivable = true
	local rig = char:Clone()
	char.Archivable = was
	if not rig then
		return nil, 3
	end
	for _, d in rig:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("BillboardGui") or d:IsA("ProximityPrompt") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	local h = rig:FindFirstChildOfClass("Humanoid")
	if h then
		h.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		h:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		h.PlatformStand = true -- no physics states: the root is placed every frame
		if not h:FindFirstChildOfClass("Animator") then
			Instance.new("Animator").Parent = h
		end
	end
	rig.HumanoidRootPart.Anchored = true
	-- the root's height over the floor
	local height = if humanoid.RigType == Enum.HumanoidRigType.R15 then humanoid.HipHeight + root.Size.Y / 2 else 3
	return rig, height
end

-- the avatar's own run animation (its Animate script), else Roblox's
local function runAnimation(): Animation
	local anim = Instance.new("Animation")
	anim.AnimationId = RUN_ANIM
	local char = LOCAL_PLAYER.Character
	local animate = char and char:FindFirstChild("Animate")
	local run = animate and animate:FindFirstChild("run")
	local own = run and run:FindFirstChildOfClass("Animation")
	if own and own.AnimationId ~= "" then
		anim.AnimationId = own.AnimationId
	end
	return anim
end

function Runner.new()
	local self = setmetatable({}, Runner)
	self.Kit = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("EncoreRun")
	self.Length = 200 -- the chunk's length (Build.CHUNK_LENGTH)
	self.World = nil :: Model?
	self.Running = false
	return self
end

-- builds the world (once) and puts you at the start, standing in lane 2
function Runner:Begin(best: number)
	self:_clearRun()
	if not self.World then
		local world = Instance.new("Model")
		world.Name = "EncoreRun"
		self.Chunks = {}
		for i = 1, CHUNKS do
			local c = self.Kit.Chunk:Clone()
			c.Parent = world
			self.Chunks[i] = c
		end
		local paint = self.Kit:FindFirstChild("LanePaint")
		if paint then
			self.Paint = paint:Clone()
			self.Paint:PivotTo(CFrame.new(ORIGIN + Vector3.new(0, -1000, 0))) -- out of sight until the first gate
			self.Paint.Parent = world
		end
		world.Parent = workspace
		self.World = world
	end
	for i, c in self.Chunks do
		c:PivotTo(CFrame.new(ORIGIN + Vector3.new((i - 1) * self.Length + self.Length / 2 - START_BACK, -0.5, 0)))
	end
	self.Front = 1 -- the chunk you're on (the others are ahead of it)
	self.ChunkStart = -START_BACK -- x where Front starts
	self.X = 0
	self.Speed = 0
	self.Target = 0
	self.Lane = 2
	self.LaneFrom, self.LaneTo, self.LaneAt = 2, 2, -1
	self.Stumble = 0
	self.Gates = {}
	self.GateX = { [0] = 0 } -- song index → where its gate stands (the rivals pace by them)
	self.GateAt = {} -- song index → its gate
	self.Spacing = 100
	self.Rivals = {}
	self.Best = best
	self.Cleared = 0

	local rig, height = copyAvatar()
	self.Height = height
	if rig then
		rig.Name = "Runner"
		rig.Parent = self.World
		self.Rig = rig
		local animator = rig:FindFirstChildOfClass("Humanoid"):FindFirstChildOfClass("Animator")
		self.Track = animator:LoadAnimation(runAnimation())
		self.Track.Looped = true
		self.Track.Priority = Enum.AnimationPriority.Movement
		-- the ghost: the same avatar in lilac, a few steps ahead, until you beat your best
		if best > 0 then
			local ghost = rig:Clone()
			ghost.Name = "Ghost"
			for _, d in ghost:GetDescendants() do
				if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
					d.Transparency = math.max(d.Transparency, 0.45)
				elseif d:IsA("Decal") then
					d.Transparency = 0.6
				end
			end
			local glow = Instance.new("Highlight")
			glow.FillColor = C("B9A6FF")
			glow.FillTransparency = 0.35
			glow.OutlineColor = C("1E1B2E")
			glow.OutlineTransparency = 0.2
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.Parent = ghost
			local tag = self.Kit.GhostTag:Clone()
			tag.Label.Text = `YOUR BEST · {best}`
			tag.Adornee = ghost:FindFirstChild("Head") or ghost.HumanoidRootPart
			tag.Parent = ghost
			ghost.Parent = self.World
			self.Ghost = ghost
			self.GhostTag = tag
			self.GhostLead = GHOST_LEAD -- studs ahead of you (eased: it falls back once you beat your best)
			self.GhostX = GHOST_LEAD
			self.GhostTrack = ghost:FindFirstChildOfClass("Humanoid"):FindFirstChildOfClass("Animator"):LoadAnimation(runAnimation())
			self.GhostTrack.Looped = true
		end
	end
	self:_place(0)

	local camera = workspace.CurrentCamera
	self.CameraWas = { Type = camera.CameraType, Fov = camera.FieldOfView }
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	self.Running = true
	self.Conn = RunService.RenderStepped:Connect(function(dt)
		self:_step(math.min(dt, 0.1))
	end)
end

-- how fast you run (studs a second): eased towards
function Runner:SetSpeed(speed: number, now: boolean?)
	self.Target = speed
	if now then
		self.Speed = speed
	end
	if self.Track then
		if speed > 0 and not self.Track.IsPlaying then
			self.Track:Play(0.2)
			if self.GhostTrack then
				self.GhostTrack:Play(0.2)
			end
		end
	end
end

-- one lane left (-1) or right (+1)
function Runner:Move(dir: number): boolean
	local lane = math.clamp(self.LaneTo + dir, 1, 4)
	if lane == self.LaneTo then
		return false
	end
	self.LaneFrom = self:_laneNow()
	self.LaneTo = lane
	self.LaneAt = os.clock()
	self.Lane = lane
	return true
end

function Runner:_laneNow(): number
	local k = math.clamp((os.clock() - self.LaneAt) / LANE_TIME, 0, 1)
	k = 1 - (1 - k) ^ 3
	return self.LaneFrom + (self.LaneTo - self.LaneFrom) * k
end

-- a gate `ahead` studs in front of you with four songs on it (song `index`); onCross(lane) fires
-- as you pass it
function Runner:PlaceGate(ahead: number, options: { any }, onCross: (number) -> (), index: number?): any
	local model = self.Kit.Gate:Clone()
	local x = self.X + ahead
	model:PivotTo(CFrame.new(ORIGIN + Vector3.new(x, 0.5, 0)))
	model.Parent = self.World
	if self.Paint then
		self.Paint:PivotTo(CFrame.new(ORIGIN + Vector3.new(x, 0.5, 0)))
	end
	local gate = { Model = model, X = x, OnCross = onCross, Crossed = false, Near = false }
	self:SetOptions(gate, options)
	table.insert(self.Gates, gate)
	if index then
		self.GateX[index] = x
		self.GateAt[index] = gate
		self.Spacing = math.max(ahead, 20)
		self.LastGate = index
	end
	return gate
end

-- the four songs on a gate's signs (also when a song is swapped for one whose clip loads)
function Runner:SetOptions(gate, options: { any })
	for i = 1, 4 do
		local opt = options[i]
		local sign = gate.Model["Sign" .. i]
		local face = sign.Card.Panel
		local far = sign.Card:FindFirstChild("Far")
		face.Title.Text = if opt then opt.Name else ""
		face.Artist.Text = if opt then string.upper(opt.Artist or "") else ""
		sign.Transparency = if opt then 0 else 1
		face.Visible = opt ~= nil and (gate.Near or not far)
		if far then
			far.Visible = opt ~= nil and not gate.Near
		end
		for _, dot in face.Band.Picks:GetChildren() do
			if dot:IsA("GuiObject") then
				dot.Visible = false
			end
		end
	end
end

-- the gate's close: its signs switch from the shapes to the songs, with a pop
function Runner:_nearSigns(gate)
	gate.Near = true
	for i = 1, 4 do
		local card = gate.Model["Sign" .. i].Card
		local far = card:FindFirstChild("Far")
		if far and far.Visible then
			far.Visible = false
			card.Panel.Visible = true
			local scale = card.Panel:FindFirstChildOfClass("UIScale")
			if scale then
				scale.Scale = 0.8
				TweenService:Create(scale, SIGN_POP, { Scale = 1 }):Play()
			end
		end
	end
end

-- [ Rivals (races) ]

-- rivals: { { UserId, Name, Colour (their race colour: the body), Tag (rank colour), Rank (text),
-- Legend } }; up to three, each a ghost at the start line
function Runner:SetRivals(rivals: { any })
	self:_clearRivals()
	if not self.World then
		return
	end
	for n, r in rivals do
		if n > #RIVAL_LANES then
			break
		end
		local ghost = self.Kit.RivalGhost:Clone()
		for _, d in ghost:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				d.Color = r.Colour
			end
		end
		local tag = self.Kit.RivalTag:Clone()
		tag.Card.Player.Text = r.Name
		tag.Card.Rank.Text = r.Rank or ""
		tag.Card.BackgroundColor3 = if r.Legend then Color3.new(1, 1, 1) else r.Tag
		tag.Card.Rainbow.Enabled = r.Legend == true
		tag.Chip.Hidden.Visible = true
		tag.Chip.Shape.Visible = false
		tag.Adornee = ghost:FindFirstChild("Head") or ghost.HumanoidRootPart
		tag.Parent = ghost
		ghost.Parent = self.World
		local lane = RIVAL_LANES[n]
		local rival = {
			UserId = r.UserId,
			Model = ghost,
			Tag = tag,
			TagColour = r.Tag,
			Passed = 0, -- gates passed
			At = os.clock(), -- when they passed the last one (or the run started)
			Gap = 5, -- their seconds from gate to gate
			X = 0,
			LaneFrom = lane,
			LaneTo = lane,
			LaneAt = -1,
			LaneGate = 0, -- the gate their shown lane is from
			Shown = true,
		}
		local animator = ghost:FindFirstChildOfClass("Humanoid"):FindFirstChildOfClass("Animator")
		rival.Track = animator:LoadAnimation(runAnimation())
		rival.Track.Looped = true
		rival.Track:Play(0.2)
		self.Rivals[r.UserId] = rival
	end
end

-- the run's started: every ghost sets off from the start line now
function Runner:StartRivals()
	local now = os.clock()
	for _, r in self.Rivals do
		r.At = now
	end
end

-- a rival has passed `passed` gates (gap: their seconds to the next one); out: their run is over
function Runner:RivalPace(userId: number, passed: number, gap: number, out: boolean)
	local r = self.Rivals[userId]
	if not r then
		return
	end
	if out then
		r.Track:Stop(0.3)
		r.Model:Destroy()
		self.Rivals[userId] = nil
		return
	end
	if passed > r.Passed then
		r.Passed = passed
		r.At = os.clock()
	end
	r.Gap = math.max(gap, 0.5)
end

-- what a rival picked at gate `index`, sent once your own gate there has locked: the ghost moves
-- into that lane, its chip shows the lane, and a dot in its rank colour goes on that gate's sign
function Runner:RivalLane(userId: number, lane: number, index: number)
	local r = self.Rivals[userId]
	if not r or lane < 1 or lane > 4 then
		return
	end
	if index >= r.LaneGate then
		r.LaneGate = index
		r.LaneFrom = self:_rivalLane(r)
		r.LaneTo = lane
		r.LaneAt = os.clock()
		local shape = r.Tag.Chip.Shape
		shape.Text = LANE_SHAPES[lane]
		shape.TextColor3 = LANE_COLOURS[lane]
		shape.Visible = true
		r.Tag.Chip.Hidden.Visible = false
	end
	local gate = self.GateAt[index]
	local sign = gate and gate.Model.Parent and gate.Model:FindFirstChild("Sign" .. lane)
	if sign then
		for d = 1, 3 do
			local dot = sign.Card.Panel.Band.Picks:FindFirstChild("Dot" .. d)
			if dot and not dot.Visible then
				dot.BackgroundColor3 = r.TagColour
				dot.Visible = true
				break
			end
		end
	end
end

-- a new gate is open: every rival's pick for it is hidden again (the eye-off on their chip)
function Runner:HideRivalLanes()
	for _, r in self.Rivals do
		r.Tag.Chip.Hidden.Visible = true
		r.Tag.Chip.Shape.Visible = false
	end
end

function Runner:_rivalLane(r): number
	local k = math.clamp((os.clock() - r.LaneAt) / RIVAL_LANE_TIME, 0, 1)
	k = 1 - (1 - k) ^ 3
	return r.LaneFrom + (r.LaneTo - r.LaneFrom) * k
end

-- where a rival is on your street: between the gate they last passed and the next, by time
function Runner:_rivalX(r): number
	local k = math.clamp((os.clock() - r.At) / r.Gap, 0, 0.97)
	local from = self.GateX[r.Passed]
	if from then
		local to = self.GateX[r.Passed + 1] or (from + self.Spacing)
		return from + (to - from) * k
	end
	-- ahead of every gate you've seen: counted on from your last one
	local last = self.LastGate or 0
	return (self.GateX[last] or 0) + (r.Passed + k - last) * self.Spacing
end

function Runner:_placeRivals(dt: number)
	for _, r in self.Rivals do
		r.X += (self:_rivalX(r) - r.X) * (1 - math.exp(-dt * 6))
		local away = math.abs(r.X - self.X)
		local show = away < RIVAL_SHOW
		if show ~= r.Shown then
			r.Shown = show
			r.Model.Parent = if show then self.World else nil
		end
		if show then
			r.Tag.Enabled = away < RIVAL_TAG
			r.Model.HumanoidRootPart.CFrame = CFrame.new(ORIGIN + Vector3.new(r.X, self.Height or 3, laneZ(self:_rivalLane(r)))) * CFrame.Angles(0, -math.pi / 2, 0)
			r.Track:AdjustSpeed(math.max(0.05, self.Target / 22))
		end
	end
end

function Runner:_clearRivals()
	for _, r in self.Rivals or {} do
		r.Model:Destroy()
	end
	self.Rivals = {}
end

-- seconds until you reach a gate at this speed (nil: no gate / passed)
function Runner:TimeTo(gate): number?
	if not gate or gate.Crossed then
		return nil
	end
	return (gate.X - self.X) / math.max(self.Speed, 1)
end

-- the answer for a gate you passed: right lane flashes mint; a wrong one goes red and the
-- right lane lights up, and you stumble
function Runner:Answer(gate, picked: number, right: number?)
	if not gate or not gate.Model.Parent then
		return
	end
	local function flash(lane: number, colour: Color3)
		local p = gate.Model:FindFirstChild("Lane" .. lane)
		if p then
			p.Color = colour
			p.Transparency = 0.25
			TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 0.75 }):Play()
		end
	end
	if right == picked then
		flash(picked, RIGHT)
	else
		flash(picked, WRONG)
		if right then
			flash(right, RIGHT)
		end
		self.Stumble = os.clock()
		self.Speed *= 0.35
	end
end

-- you've cleared n gates (the ghost drops behind once you pass your best)
function Runner:SetCleared(n: number)
	self.Cleared = n
end

-- the run is over: slow to a stop
function Runner:Stop()
	self.Target = 0
	self.Stopping = true
end

function Runner:_place(dt: number)
	local root = ORIGIN + Vector3.new(self.X, self.Height, laneZ(self:_laneNow()))
	-- a stumble tips you forward and back
	local since = os.clock() - self.Stumble
	local tip = if since < 0.5 then math.sin(since / 0.5 * math.pi) * 0.45 else 0
	local lean = (self.LaneTo - self:_laneNow()) * -0.25
	local cf = CFrame.new(root) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(-tip, 0, lean)
	if self.Rig then
		self.Rig.HumanoidRootPart.CFrame = cf
	end
	if self.Ghost then
		-- the ghost keeps its lead until you clear your best, then falls back and fades
		-- (the lead is eased, not the position: easing the position left it a speed's worth behind,
		-- sitting between you and the camera)
		local lead = if self.Cleared >= self.Best then GHOST_LEAD - (self.Cleared - self.Best + 1) * 6 else GHOST_LEAD
		self.GhostLead += (lead - self.GhostLead) * (1 - math.exp(-dt * 2))
		self.GhostX = self.X + self.GhostLead
		local at = ORIGIN + Vector3.new(self.GhostX, self.Height, laneZ(GHOST_LANE))
		self.Ghost.HumanoidRootPart.CFrame = CFrame.new(at) * CFrame.Angles(0, -math.pi / 2, 0)
		-- its tag fades as it comes close to you or the camera, and goes while it's overlapping
		local near = math.min((at - root).Magnitude, (at - workspace.CurrentCamera.CFrame.Position).Magnitude)
		local fade = math.clamp((GHOST_TAG_FADE - near) / (GHOST_TAG_FADE - GHOST_TAG_HIDE), 0, 1)
		local label = self.GhostTag.Label
		self.GhostTag.Enabled = fade < 1
		label.BackgroundTransparency = fade
		label.TextTransparency = fade
		label.UIStroke.Transparency = fade
		if self.GhostX < self.X - 6 then
			self.Ghost:Destroy()
			self.Ghost = nil
		end
	end
	self:_placeRivals(dt)
	local camera = workspace.CurrentCamera
	local camZ = laneZ(self:_laneNow()) * 0.55
	local shake = if since < 0.35 then (0.35 - since) * 1.6 else 0
	local from = ORIGIN + Vector3.new(self.X - CAMERA_BACK, CAMERA_UP, camZ) + Vector3.new(0, math.random() * shake, math.random() * shake)
	local at = ORIGIN + Vector3.new(self.X + CAMERA_AHEAD, 3.5, camZ * 0.4)
	camera.CFrame = CFrame.lookAt(from, at)
end

function Runner:_step(dt: number)
	if not self.Running then
		return
	end
	self.Speed += (self.Target - self.Speed) * (1 - math.exp(-dt * (if self.Stopping then 2.5 else 1.6)))
	if self.Stopping and self.Speed < 0.5 then
		self.Speed = 0
	end
	self.X += self.Speed * dt
	if self.Track then
		self.Track:AdjustSpeed(math.max(0.05, self.Speed / 22))
		if self.Speed <= 0 and self.Track.IsPlaying then
			self.Track:Stop(0.3)
		end
	end
	if self.GhostTrack then
		self.GhostTrack:AdjustSpeed(math.max(0.05, self.Target / 22))
	end
	-- the chunk behind you jumps to the front
	if self.X > self.ChunkStart + self.Length + 25 then
		local c = self.Chunks[self.Front]
		c:PivotTo(c:GetPivot() + Vector3.new(CHUNKS * self.Length, 0, 0))
		self.Front = self.Front % CHUNKS + 1
		self.ChunkStart += self.Length
	end
	-- gates: crossed as you reach them, gone once well behind
	for i = #self.Gates, 1, -1 do
		local gate = self.Gates[i]
		if not gate.Crossed and self.X >= gate.X then
			gate.Crossed = true
			task.spawn(gate.OnCross, self.Lane)
		elseif gate.Crossed and self.X > gate.X + 30 then
			gate.Model:Destroy()
			table.remove(self.Gates, i)
		elseif not gate.Near then
			local away = gate.X - self.X
			if away <= math.max(self.Target * SIGN_NEAR, SIGN_NEAR_MIN) then
				self:_nearSigns(gate)
			end
		end
	end
	self:_place(dt)
end

function Runner:_clearRun()
	if self.Conn then
		self.Conn:Disconnect()
		self.Conn = nil
	end
	for _, g in self.Gates or {} do
		g.Model:Destroy()
	end
	self.Gates = {}
	self:_clearRivals()
	self.GhostTag = nil
	for _, n in { "Rig", "Ghost" } do
		if self[n] then
			self[n]:Destroy()
			self[n] = nil
		end
	end
	self.Track, self.GhostTrack = nil, nil
	self.Stopping = false
	self.Running = false
end

-- back to the street: the world goes, the camera follows your character again
function Runner:End()
	self:_clearRun()
	if self.World then
		self.World:Destroy()
		self.World = nil
		self.Paint = nil
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = if self.CameraWas then self.CameraWas.Fov else 70
	local char = LOCAL_PLAYER.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

return Runner
