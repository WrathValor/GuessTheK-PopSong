--| DialogueController
-- Talking to a street NPC (design board "109 · NPC dialogue"; Interface.Frames.Dialogue, built
-- by ./Build). Client/StreetScreens opens it when you press E on an NPC:
--   Interface:Open("Dialogue", { Npc = key, Model = the NPC's model })
-- It fills the box from Constants/NpcConstants[key]: the B name tag (name + job ribbon in the
-- NPC's colour), a copy of the NPC in the portrait, their line, and one option per entry
-- (number keys 1–9 pick them; a Soon option shakes and says so). The line types itself out
-- (TYPE_SPEED letters a second, a soft blip every few; tap the box to show it all). Bye,
-- walking away (WALK_AWAY studs) or Back closes it.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local NpcConstants = require(ReplicatedStorage.Constants.NpcConstants)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local C = Color3.fromHex
local WALK_AWAY = 16 -- studs from the NPC before the box closes by itself
local TYPE_SPEED = 55 -- letters a second for the typewriter
local BLIP_EVERY = 3 -- letters between blips
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine }

-- ---------------------------------- Class --------------------------------- --
local Dialogue = {}
Dialogue.__index = Dialogue

function Dialogue.new()
	local self = setmetatable({}, Dialogue)
	self.Name = "Dialogue"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._open = Janitor.new() -- (what lives while it's open: the walk-away check, keys)
	self._npc = nil :: any
	self._buttons = {} :: { GuiButton }
	return (self :: any) :: UITypes.Controller
end

function Dialogue:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Dialogue")
	self._frame.Visible = false
	ButtonScale.Apply(self._frame.Box.Bye)
	self._janitor:Add(self._frame.Box.Bye.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Close(self.Name)
	end))
	-- tapping the box while the line types out shows it all at once
	self._janitor:Add(self._frame.Box.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self:_finishTyping()
		end
	end))
end

-- the typewriter: reveals the line a letter at a time (MaxVisibleGraphemes)
function Dialogue:_type()
	local line = self._frame.Box.Line
	self._typing = (self._typing or 0) + 1
	local token = self._typing
	line.MaxVisibleGraphemes = 0
	local total = utf8.len(line.ContentText) or #line.ContentText
	task.spawn(function()
		local shown, t = 0, 0
		while shown < total and self._typing == token do
			t += task.wait()
			if self._typing ~= token then
				return -- (tapped: _finishTyping already showed it all)
			end
			local now = math.min(total, math.floor(t * TYPE_SPEED))
			if now ~= shown then
				if now // BLIP_EVERY > shown // BLIP_EVERY then
					Sounds.Play("Click", { Volume = 0.25, Pitch = 1.6 })
				end
				shown = now
				line.MaxVisibleGraphemes = shown
			end
		end
		if self._typing == token then
			line.MaxVisibleGraphemes = -1
		end
	end)
end

function Dialogue:_finishTyping()
	self._typing = (self._typing or 0) + 1
	self._frame.Box.Line.MaxVisibleGraphemes = -1
end

-- a copy of the NPC in the portrait (in the ViewportFrame's WorldModel), playing their idle,
-- head and shoulders in view
function Dialogue:_portrait(model: Model?)
	local view = self._frame.Box.PortraitFrame.Portrait
	if self._pose then
		self._pose:Disconnect()
		self._pose = nil
	end
	view.World:ClearAllChildren()
	if view.CurrentCamera then
		view.CurrentCamera:Destroy()
	end
	if not model then
		return
	end
	local was = model.Archivable
	model.Archivable = true
	local copy = model:Clone()
	model.Archivable = was
	local tag = copy:FindFirstChild("Tag")
	if tag then
		tag:Destroy()
	end
	for _, d in copy:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	copy.Parent = view.World -- (a WorldModel, so the copy can animate)
	-- the same idle as on the street
	local idle = self._npc and self._npc.Idle
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if idle and animator then
		local anim = Instance.new("Animation")
		anim.AnimationId = idle
		local ok, track = pcall(animator.LoadAnimation, animator, anim)
		if ok and track then
			track.Looped = true
			track:Play(0)
		end
	end
	-- the WorldModel runs the animation (each Motor6D's Transform) but doesn't move the limbs
	-- to match, so they're posed here every frame, root outwards
	local joints = {}
	local function walk(part: BasePart)
		for _, d in copy:GetDescendants() do
			if d:IsA("Motor6D") and d.Part0 == part and d.Part1 then
				table.insert(joints, d)
				walk(d.Part1)
			end
		end
	end
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		walk(root)
	end
	self._pose = RunService.RenderStepped:Connect(function()
		for _, m in joints do
			m.Part1.CFrame = m.Part0.CFrame * m.C0 * m.Transform * m.C1:Inverse()
		end
	end)
	local head = copy:FindFirstChild("Head") :: BasePart?
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	if head then
		local look = head.CFrame.LookVector
		local at = head.Position - Vector3.new(0, 0.9, 0)
		camera.CFrame = CFrame.lookAt(at + look * 7.5 + Vector3.new(0, 0.6, 0), at)
	end
	camera.Parent = view
	view.CurrentCamera = camera
end

function Dialogue:_pick(i: number)
	local option = self._npc and self._npc.Options[i]
	local button = self._buttons[i]
	if not option then
		return
	end
	if option.Soon then
		Sounds.Play("Wrong")
		if button then
			Juice.Shake(button)
		end
		Notify.Toast(`{option.Label} is coming soon`)
		return
	end
	Sounds.Play("Click")
	if option.Open then
		self._interface:Open(option.Open[1], option.Open[2])
	else
		self._interface:Close(self.Name)
	end
end

function Dialogue:_fill(key: string, model: Model?)
	local npc = NpcConstants[key]
	self._npc = npc
	local f = self._frame
	f.Tag.Plate.Text = npc.Name
	f.Tag.PlateShadow.Ghost.Text = npc.Name
	f.Tag.Job.Text = npc.Job
	f.Tag.Job.BackgroundColor3 = C(npc.Colour)
	f.Box.PortraitFrame.BackgroundColor3 = C(npc.Portrait or npc.Colour)
	f.Box.Line.Text = npc.Line
	local options = f.Box.Options
	for _, b in self._buttons do
		b.Parent:Destroy()
	end
	table.clear(self._buttons)
	for i, option in npc.Options do
		local row = options.Template:Clone()
		row.Name = `Option{i}`
		row.LayoutOrder = i
		row.Visible = true
		local b = row.Button
		b.BackgroundColor3 = C(option.Colour)
		b.Key.Text = tostring(i)
		b.Label.Text = option.Label
		b.Sub.Text = option.Sub or ""
		b.Soon.Visible = option.Soon == true
		row.Fit.Scale = if #npc.Options >= 3 then 0.82 else 1 -- (three rows fit the box a bit smaller)
		row.Parent = options
		ButtonScale.Apply(b)
		b.Activated:Connect(function()
			self:_pick(i)
		end)
		self._buttons[i] = b
	end
	self:_portrait(model)
	self:_type()
end

function Dialogue:Activate(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local key = opts.Npc
	if type(key) ~= "string" or not NpcConstants[key] then
		return Promise.resolve()
	end
	self:_fill(key, opts.Model)
	-- number keys pick; walking away closes it
	self._open:Cleanup()
	self._open:Add(UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local i = table.find(KEYS, input.KeyCode)
		if i then
			self:_pick(i)
		end
	end))
	local root = opts.Model and opts.Model:FindFirstChild("HumanoidRootPart")
	-- the "Talk" prompt hides while you're talking
	local prompt = root and root:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = false
		self._open:Add(function()
			prompt.Enabled = true
		end, true)
	end
	if root then
		self._open:Add(RunService.Heartbeat:Connect(function()
			local character = LOCAL_PLAYER.Character
			local me = character and character:FindFirstChild("HumanoidRootPart")
			if me and (me.Position - root.Position).Magnitude > WALK_AWAY and self.State == "Active" then
				self._interface:Close(self.Name)
			end
		end))
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	self._frame.Visible = true
	Sounds.Play("Click")
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Dialogue:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	self._open:Cleanup()
	self:_finishTyping()
	if self._pose then
		self._pose:Disconnect()
		self._pose = nil
	end
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Dialogue:Destroy()
	self._open:Destroy()
	self._janitor:Destroy()
end

return Dialogue
