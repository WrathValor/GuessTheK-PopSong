--| Waypoints
-- Street waypoints (design board "124 · Street waypoints"; Constants/WaypointConstants): a
-- floating round icon over every place worth visiting, its name and distance on a pill under
-- it. Tap / click one to hop there: WaypointRemote "Go" (Engine/WaypointService moves you),
-- with a short fade (PlayerGui.Warp) showing where you're going.
--   • one ReplicatedStorage.Assets.Waypoint clone per place (built by ./WaypointsBuild), in
--     PlayerGui so it takes clicks, adorned to the place
--   • a little bigger close up, smaller far away (UIScale), and smaller again on a short screen (a
--     phone: SIZE_BASE / SIZE_MIN, like CustomPrompts); fades out within FADE_NEAR studs, where
--     the NPC's own tag and E prompt take over
--   • hidden while a screen is open, on a stage, in a duel, a party or a fan room
--   • hover: grows, the pill turns mint and says TAP TO GO
--   • Waypoints.Focus(key?): only that one shows, with its NEXT chip (the tutorial's trail,
--     TutorialController/Flow); nil = all again. Waypoints.Hop(key): hop there (its GO button)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Constants = require(ReplicatedStorage.Constants.WaypointConstants)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local InterfaceController = require(script.Parent.InterfaceController)

local WaypointRemote = Bridgenet.ReferenceBridge("WaypointRemote")
local LOCAL_PLAYER = Players.LocalPlayer

local C = Color3.fromHex
local CREAM = C("FBF7F0")
local MINT = C("A7E9B8")
local FADE = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FAR = 160 -- studs where the waypoint reaches its smallest size
local SIZE_BASE = 720 -- screen height (px) the waypoint is drawn full size at: the UI canvas height
local SIZE_MIN = 0.55 -- smallest the screen makes it (phones)

local Waypoints = {}

local pins = {} :: { { Place: any, Gui: BillboardGui, Anchor: BasePart, Hover: boolean } }
local hopping = false
local hovered: any = nil -- the one waypoint the mouse is over (MouseLeave can be missed when two overlap)
local lastHop = 0
local focus: string? = nil -- the one waypoint the tutorial is leading to

-- where a place is (a Model / part, or the middle of a folder's children), as a part to adorn
local function anchorFor(place: any): BasePart?
	local map = workspace:WaitForChild("Map", 30)
	local node: Instance? = map
	for _, name in string.split(place.Target, ".") do
		node = node and node:WaitForChild(name, 20)
	end
	if not node then
		return nil
	end
	local at: Vector3
	if node:IsA("Model") or node:IsA("BasePart") then
		at = (node :: any):GetPivot().Position
	else
		local sum, n = Vector3.zero, 0
		for _, c in node:GetChildren() do
			if c:IsA("Model") or c:IsA("BasePart") then
				sum += (c :: any):GetPivot().Position
				n += 1
			end
		end
		if n == 0 then
			return nil
		end
		at = sum / n
	end
	-- an invisible point to hang the billboard on (local to this client)
	local folder = workspace:FindFirstChild("Waypoints") or Instance.new("Folder")
	folder.Name = "Waypoints"
	folder.Parent = workspace
	local p = Instance.new("Part")
	p.Name = place.Key
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = at + Vector3.new(0, place.Height or 7, 0)
	p.Parent = folder
	return p
end

local function hidden(): boolean
	if InterfaceController.Mode ~= "Gameplay" or InterfaceController.ActiveController ~= nil then
		return true
	end
	for _, attribute in { "Stage", "InDuel", "PartyStage", "InRoom" } do
		if LOCAL_PLAYER:GetAttribute(attribute) ~= nil then
			return true
		end
	end
	return false
end

local function paintPill(pin: any, hover: boolean)
	local pill = pin.Gui.Pin.Tag
	pill.BackgroundColor3 = if hover then MINT else CREAM
	pill.Label.Text = if hover then "TAP TO GO" else pin.Place.Name
	pill.Dist.Visible = not hover
end

-- the hop: fade to ink with the place, ask the server, fade back
local function hop(place: any)
	if hopping or os.clock() - lastHop < Constants.COOLDOWN then
		return
	end
	hopping = true
	lastHop = os.clock()
	Sounds.Play("Click")
	local warp = LOCAL_PLAYER.PlayerGui:FindFirstChild("Warp")
	local fade = warp and warp:FindFirstChild("Fade")
	if fade then
		fade.Icon.Image = place.Icon
		fade.Label.Text = place.Name
		fade.BackgroundTransparency = 1
		fade.Visible = true
		TweenService:Create(fade, FADE, { BackgroundTransparency = 0.05 }):Play()
		TweenService:Create(fade.Icon, FADE, { ImageTransparency = 0 }):Play()
		TweenService:Create(fade.Label, FADE, { TextTransparency = 0 }):Play()
		task.wait(FADE.Time + 0.05)
	end
	WaypointRemote:Fire({ Action = "Go", Key = place.Key })
	-- the reply (or a timeout) fades back
	local done = false
	local conn
	conn = WaypointRemote:Connect(function(p)
		if type(p) == "table" and p.Message == "Waypoint" and p.Key == place.Key then
			done = true
			if not p.Ok then
				Notify.Toast(p.Text or "Couldn't hop there")
			end
		end
	end)
	local started = os.clock()
	while not done and os.clock() - started < 2 do
		task.wait()
	end
	conn:Disconnect()
	-- the camera swings round behind you, looking at where you landed
	local character = LOCAL_PLAYER.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if root and camera and camera.CameraType == Enum.CameraType.Custom then
		local look = root.CFrame.LookVector
		camera.CFrame = CFrame.lookAt(root.Position - look * 12 + Vector3.new(0, 5, 0), root.Position + look * 6)
	end
	task.wait(0.15) -- (the camera catches up)
	if fade then
		TweenService:Create(fade, FADE, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fade.Icon, FADE, { ImageTransparency = 1 }):Play()
		TweenService:Create(fade.Label, FADE, { TextTransparency = 1 }):Play()
		task.wait(FADE.Time)
		fade.Visible = false
	end
	hopping = false
end

local function make(place: any)
	local template = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Waypoint", 30)
	local anchor = template and anchorFor(place)
	if not anchor then
		return
	end
	local gui = template:Clone()
	gui.Name = `Waypoint_{place.Key}`
	gui.Adornee = anchor
	gui.Pin.Icon.Image = place.Icon
	gui.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	local pin = { Place = place, Gui = gui, Anchor = anchor, Hover = false }
	paintPill(pin, false)
	gui.Pin.MouseEnter:Connect(function()
		if hovered and hovered ~= pin then
			hovered.Hover = false
			paintPill(hovered, false)
		end
		hovered = pin
		pin.Hover = true
		paintPill(pin, true)
	end)
	gui.Pin.MouseLeave:Connect(function()
		pin.Hover = false
		paintPill(pin, false)
		if hovered == pin then
			hovered = nil
		end
	end)
	gui.Pin.Activated:Connect(function()
		if not hidden() then
			task.spawn(hop, place)
		end
	end)
	table.insert(pins, pin)
end

function Waypoints.Start()
	for _, place in Constants.PLACES do
		task.spawn(make, place)
	end
	RunService.RenderStepped:Connect(function()
		local character = LOCAL_PLAYER.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hide = hidden()
		local camera = workspace.CurrentCamera
		local screen = math.clamp((if camera then camera.ViewportSize.Y else SIZE_BASE) / SIZE_BASE, SIZE_MIN, 1)
		for _, pin in pins do
			local gui = pin.Gui
			local tag = gui.Pin:FindFirstChild("NextTag")
			if tag then
				tag.Visible = focus == pin.Place.Key
			end
			if hide or not root or (focus ~= nil and focus ~= pin.Place.Key) then
				gui.Enabled = false
				continue
			end
			local d = (pin.Anchor.Position - root.Position).Magnitude
			local near = Constants.FADE_NEAR
			gui.Enabled = d > near
			if gui.Enabled then
				-- fade in past FADE_NEAR; 0.95× close up, 0.6× far away (or bigger while hovered), × the screen's size
				local a = math.clamp((d - near) / Constants.FADE_IN, 0, 1)
				local t = math.clamp((d - near) / (FAR - near), 0, 1)
				gui.Pin.Fit.Scale = (0.95 - 0.35 * t) * (if pin.Hover then 1.15 else 1) * screen
				gui.Pin.Icon.ImageTransparency = 1 - a
				gui.Pin.Shadow.BackgroundTransparency = 1 - a * 0.85
				gui.Pin.Tag.Visible = a > 0.5
				if not pin.Hover then
					gui.Pin.Tag.Dist.Text = `{math.floor(d / 3 + 0.5)}m` -- (about 3 studs a metre)
				end
			end
		end
	end)
end

function Waypoints.Focus(key: string?)
	focus = key
end

function Waypoints.Hop(key: string)
	for _, place in Constants.PLACES do
		if place.Key == key and not hidden() then
			task.spawn(hop, place)
		end
	end
end

return Waypoints
