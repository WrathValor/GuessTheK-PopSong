--| RoomController ("Room")
-- Fan rooms (design boards "115 · Fan room" and "116 · Fan room v2", Constants/RoomConstants,
-- Engine/RoomService).
--   • Every room pod in Workspace.FanRooms is furnished here, on this client, from the pod's
--     RoomLayout attribute (Engine/RoomService copies it from its owner, or from their saved
--     room when they're away): each piece with its cards, and the trophy shelf with the owner's
--     trophies (./Furnish; Level, AllKills, SetsDone, BestStreak, Wins, Perfect), dressed by its
--     RoomStyle (./Style: floor, walls, ceiling, window + view, lights; board 117) at its Size.
--     While you're in a room its light's colour grade is on (Style.Grade).
--   • HUD.Room (./Build Bar) while you're in a room (your InRoom attribute): whose room, its
--     likes (RoomLikes), LIKE (once a day a room: Inventory.RoomLiked) or EDIT ROOM in yours
--     (Decorate mode: DecorateController), and LEAVE.
--   • Ways in: the Rooms screen (RoomsController) from the fan room apartments' lobby door on the
--     street (the FanRoomDoor ProximityPrompt in Map…Buildings.N6_FanRooms, made by the street
--     builder: MapBuild/SeoulStreet, lot.Apartments; board 119) for yours, VISIT ROOM on someone's
--     profile (ProfileController) for theirs.
--   • The apartments' windows (its "Flat" models, in their Order) light up by how many players are
--     in fan rooms right now: a few always, two more for each one (FLATS_LIT).
--   • Someone liking your room: a Notify card.
-- Non-exclusive: the bar lives in the HUD (it hides with it while a menu is open).
-- -------------------------------- Services -------------------------------- --
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local RoomLayout = require(ReplicatedStorage.Modules.RoomLayout)
local Furnish = require(script.Furnish)
local Style = require(script.Style)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local RoomRemote = Bridgenet.ReferenceBridge("RoomRemote")

-- --------------------------------- Tables --------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local C = Color3.fromHex
local GREY = C("EDE6D8")
local PINK = C("FF9EC4")
local DARK_GLASS = C("1A2040")
-- how many of the apartments' flats are lit: always Base (it never looks empty), PerPlayer more for
-- every player in a fan room
local FLATS_LIT = { Base = 6, PerPlayer = 2 }
-- the owner attributes a room is drawn from
local WATCH = { "RoomLayout", "RoomStyle", "Level", "AllKills", "SetsDone", "BestStreak", "Wins", "Perfect", "OwnerName" }

local Room = {}
Room.__index = Room

function Room.new()
	local self = setmetatable({}, Room)
	self.Name = "Room"
	self.Exclusive = false
	self.State = "Inactive" :: UITypes.ControllerState
	self._janitor = Janitor.new()
	self._pods = {} :: { [Model]: any } -- pod → { Janitor, Bits = { Instance } }
	self._hidden = nil :: Model? -- (your pod while Decorate mode draws it instead)
	return (self :: any) :: UITypes.Controller
end

local function today(): number
	return os.time() // 86400
end

-- [[ Drawing a room ]]

function Room:_draw(pod: Model)
	local state = self._pods[pod]
	if not state or not pod:GetAttribute("Owner") then
		return
	end
	for _, bit in state.Bits do
		bit:Destroy()
	end
	state.Bits = {}
	local into = pod:FindFirstChild("Furniture")
	if not into or self._hidden == pod then
		return
	end
	local style = RoomLayout.DecodeStyle(pod:GetAttribute("RoomStyle"))
	Style.Apply(pod, style)
	if LOCAL_PLAYER:GetAttribute("InRoom") == pod:GetAttribute("Owner") then
		Style.Grade(style)
	end
	local ctx = RoomLayout.Context(pod:GetAttribute("Size"), style.N)
	local roomCFrame = pod:GetPivot()
	for _, e in RoomLayout.Decode(pod:GetAttribute("RoomLayout")) do
		local model = Furnish.Piece(e, roomCFrame, pod, ctx) -- (the pod carries its owner's attributes)
		if model then
			model.Parent = into
			table.insert(state.Bits, model)
		end
	end
end

-- Decorate mode draws your room itself while it's open
function Room:SetHidden(pod: Model?)
	local was = self._hidden
	self._hidden = pod
	for _, p in { was, pod } do
		if p and self._pods[p] then
			self:_draw(p)
		end
	end
end

function Room:_watchPod(pod: Instance)
	if not pod:IsA("Model") or self._pods[pod] then
		return
	end
	if not pod:GetAttribute("Owner") then
		return
	end
	local j = Janitor.new()
	self._pods[pod] = { Janitor = j, Bits = {} }
	-- a pod built after you joined arrives over a few frames: wait for its pieces
	local ready = false
	task.spawn(function()
		pod:WaitForChild("Furniture", 10)
		pod:WaitForChild("Floor", 10)
		local windows = pod:WaitForChild("Windows", 10)
		for _, name in { "Wide", "Tall", "Picture", "None" } do
			if windows then
				windows:WaitForChild(name, 10)
			end
		end
		pod:WaitForChild("Extras", 10)
		ready = true
		if self._pods[pod] then
			self:_draw(pod)
		end
	end)
	local pending = false
	local function redraw()
		if pending then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			if ready and self._pods[pod] then
				self:_draw(pod)
			end
		end)
	end
	for _, attribute in WATCH do
		j:Add(pod:GetAttributeChangedSignal(attribute):Connect(redraw))
	end
	j:Add(pod.AncestryChanged:Connect(function()
		if not pod:IsDescendantOf(workspace) then
			self:_unwatchPod(pod)
		end
	end))
	redraw()
end

function Room:_unwatchPod(pod: Model)
	local state = self._pods[pod]
	if state then
		self._pods[pod] = nil
		state.Janitor:Destroy()
		for _, bit in state.Bits do
			bit:Destroy()
		end
	end
end

-- [[ The bar ]]

-- the pod of the room you're in
function Room:_owner(): Model?
	local id = LOCAL_PLAYER:GetAttribute("InRoom")
	local folder = workspace:FindFirstChild("FanRooms")
	if id and folder then
		return folder:FindFirstChild(tostring(id)) :: Model?
	end
	return nil
end

function Room:_likedToday(ownerId: number): boolean
	local ok, map = pcall(PlayerData.Inventory.RoomLiked.Get)
	local day = 0
	if ok and type(map) == "table" then
		for k, d in pairs(map) do
			if k == tostring(ownerId) then
				day = d
			end
		end
	end
	return day >= today() or self._likedNow == ownerId
end

function Room:_paintBar()
	local root = self._root
	local owner = self:_owner()
	root.Visible = owner ~= nil
	if not owner then
		return
	end
	local bar = root.Bar
	local ownerId = owner:GetAttribute("Owner") or 0
	local mine = ownerId == LOCAL_PLAYER.UserId
	bar.Title.Text = if mine then "Your room" else `{owner:GetAttribute("OwnerName") or "Someone"}'s room`
	bar.Likes.Visible = true
	local likes = tonumber(owner:GetAttribute("RoomLikes")) or 0
	local away = owner:GetAttribute("Online") == false
	bar.Likes.Count.Text = (if likes == 1 then "1 like" else `{likes} likes`) .. (if away then " · away" else "")
	bar.Like.Visible = not mine
	bar.LikeShadow.Visible = not mine
	bar.Edit.Visible = mine
	bar.EditShadow.Visible = mine
	if not mine then
		local liked = self:_likedToday(ownerId)
		bar.Like.Text = if liked then "LIKED" else "LIKE"
		bar.Like.BackgroundColor3 = if liked then GREY else PINK
		bar.Like.Active = not liked
	end
	bar.Edit.Text = "EDIT ROOM"
	if self._headFor ~= ownerId then
		self._headFor = ownerId
		bar.Head.Image = ""
		task.spawn(function()
			local ok, image = pcall(Players.GetUserThumbnailAsync, Players, ownerId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			if ok and self._headFor == ownerId then
				bar.Head.Image = image
			end
		end)
	end
	-- the likes follow the owner
	if self._likesFor ~= owner then
		if self._likesConn then
			self._likesConn:Disconnect()
		end
		self._likesFor = owner
		self._likesConn = owner:GetAttributeChangedSignal("RoomLikes"):Connect(function()
			self:_paintBar()
		end)
	end
end

function Room:_myPod(): Model?
	local folder = workspace:FindFirstChild("FanRooms")
	return folder and folder:FindFirstChild(tostring(LOCAL_PLAYER.UserId)) :: Model?
end

-- [[ Controller ]]

function Room:Initialize(interface)
	self._interface = interface
	local gui = LOCAL_PLAYER:WaitForChild("PlayerGui"):WaitForChild("Interface")
	self._root = gui:WaitForChild("HUD"):WaitForChild("Room")
	self._root.Visible = false
	self._root.Hint.Visible = false
	ButtonScale.ApplyToDescendants(self._root)
	local j = self._janitor
	local bar = self._root.Bar

	j:Add(bar.Leave.Activated:Connect(function()
		Sounds.Play("Click")
		RoomRemote:Fire({ Action = "Leave" })
	end))
	j:Add(bar.Like.Activated:Connect(function()
		local owner = self:_owner()
		local ownerId = owner and owner:GetAttribute("Owner")
		if not ownerId or ownerId == LOCAL_PLAYER.UserId or not bar.Like.Active then
			return
		end
		Sounds.Play("Click")
		RoomRemote:Fire({ Action = "Like", Owner = ownerId })
	end))
	j:Add(bar.Edit.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Open("Decorate")
	end))
	local function moved()
		self._likedNow = nil
		self:_paintBar()
		-- the room's colour grade while you're in it
		local inside = LOCAL_PLAYER:GetAttribute("InRoom") and self:_owner()
		Style.Grade(if inside then RoomLayout.DecodeStyle(inside:GetAttribute("RoomStyle")) else nil)
		-- the camera turns to face into the room (it kept the street's angle)
		local character = LOCAL_PLAYER.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local camera = workspace.CurrentCamera
		if root and camera then
			-- (set twice: the camera module eases back to its old angle on the first frame)
			for _, wait in { 0, 0.15 } do
				task.delay(wait, function()
					local at = root.Position
					local back = -root.CFrame.LookVector
					camera.CFrame = CFrame.lookAt(at + back * 12 + Vector3.new(0, 5, 0), at + Vector3.new(0, 1.5, 0))
				end)
			end
		end
	end
	j:Add(LOCAL_PLAYER:GetAttributeChangedSignal("InRoom"):Connect(moved))
	j:Add(PlayerData.Inventory.RoomLiked.Observe(function()
		if self._root.Visible then
			self:_paintBar()
		end
	end))

	-- (BridgeNet connections live as long as the client, like the other controllers')
	RoomRemote:Connect(function(p)
		if type(p) ~= "table" or p.Message ~= "Room" then
			return
		end
		if p.Action == "Enter" and not p.Ok and p.Text then
			Notify.Toast(p.Text, { Kind = "Error" })
		elseif p.Action == "Like" then
			if p.Liked then
				self._likedNow = p.Owner
			end
			if p.Ok then
				Notify.Toast("Room liked!", { Kind = "Success" })
			elseif p.Text then
				Notify.Toast(p.Text, { Kind = "Neutral" })
			end
			self:_paintBar()
		elseif p.Action == "Liked" then
			Notify.Show("Success", `{p.From or "Someone"} liked your room!`, "Likes this week count for Top Rooms")
		elseif p.Action == "Away" then
			local likes, visits = p.Likes or 0, p.Visits or 0
			Notify.Show("Success", `{likes} {if likes == 1 then "person" else "people"} liked your room!`, `While you were away · {visits} {if visits == 1 then "visit" else "visits"}`)
		end
	end)

	-- the rooms
	local function watchFolder(folder: Instance)
		for _, pod in folder:GetChildren() do
			self:_watchPod(pod)
		end
		j:Add(folder.ChildAdded:Connect(function(pod)
			-- (the owner's attributes come with them; wait a moment for the Owner one)
			task.defer(function()
				self:_watchPod(pod)
				self:_paintBar()
			end)
		end))
	end
	local folder = workspace:FindFirstChild("FanRooms")
	if folder then
		watchFolder(folder)
	else
		task.spawn(function()
			watchFolder(workspace:WaitForChild("FanRooms"))
		end)
	end
	j:Add(Players.PlayerAdded:Connect(function()
		-- a pod can arrive before its owner's Player does
		local f = workspace:FindFirstChild("FanRooms")
		if f then
			task.delay(1, function()
				for _, pod in f:GetChildren() do
					self:_watchPod(pod)
				end
			end)
		end
	end))

	-- the street door
	task.spawn(function()
		local map = workspace:WaitForChild("Map", 30)
		local door = nil
		for _ = 1, 60 do -- (it's inside the street's models: Map.StreetMachines.FanRoomEntrance)
			door = map and map:FindFirstChild("FanRoomDoor", true)
			if door then
				break
			end
			task.wait(0.5)
		end
		-- the apartments the door is in: their flats light up with the players in rooms
		local building = door
		while building and building.Parent and building.Parent.Name ~= "Buildings" do
			building = building.Parent
		end
		if building and building ~= door then
			local flats = {}
			for _, model in building:GetDescendants() do
				local pane = model.Name == "Flat" and model:FindFirstChild("Pane")
				if pane then
					local leds = {}
					for _, part in model:GetChildren() do
						if part.Name == "LED" then
							table.insert(leds, part)
						end
					end
					table.insert(flats, { Order = model:GetAttribute("Order") or 0, Pane = pane, LEDs = leds })
				end
			end
			table.sort(flats, function(a, b)
				return a.Order < b.Order
			end)
			self._flats = flats
			local function watch(player: Player)
				j:Add(player:GetAttributeChangedSignal("InRoom"):Connect(function()
					self:_lightFlats()
				end))
			end
			for _, player in Players:GetPlayers() do
				watch(player)
			end
			j:Add(Players.PlayerAdded:Connect(watch))
			j:Add(Players.PlayerRemoving:Connect(function()
				task.defer(function()
					self:_lightFlats()
				end)
			end))
			self:_lightFlats()
		end
	end)

	self:_paintBar()
end

-- the apartments' windows: the first few flats (in their shuffled Order) lit, more for every
-- player in a fan room
function Room:_lightFlats()
	local flats = self._flats
	if not flats then
		return
	end
	local inRooms = 0
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InRoom") ~= nil then
			inRooms += 1
		end
	end
	local lit = math.min(#flats, FLATS_LIT.Base + FLATS_LIT.PerPlayer * inRooms)
	for index, flat in flats do
		local on = index <= lit
		if flat.On ~= on then
			flat.On = on
			local pane = flat.Pane
			pane.Material = if on then Enum.Material.Neon else Enum.Material.Glass
			pane.Color = if on then pane:GetAttribute("LitColour") or pane.Color else DARK_GLASS
			pane.Transparency = if on then pane:GetAttribute("LitTransparency") or 0.5 else 0
			pane.Reflectance = if on then 0 else 0.2
			for _, led in flat.LEDs do
				led.Transparency = if on then 0.05 else 1
			end
		end
	end
end

function Room:Activate()
	self.State = "Active"
	return Promise.resolve()
end

function Room:Deactivate()
	self.State = "Inactive"
	return Promise.resolve()
end

function Room:Destroy()
	for pod in self._pods do
		self:_unwatchPod(pod)
	end
	self._janitor:Destroy()
end

return Room
