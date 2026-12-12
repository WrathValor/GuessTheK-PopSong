--| RoomsController ("Rooms")
-- The Fan Rooms screen (Interface.Frames.Rooms, built by RoomController/Build Rooms; design board
-- "116 · Fan room v2", A), opened from the Fan Rooms door on the street:
--   • your room: its likes, visits and weekly Top Rooms rank (RoomRemote "Mine"), who can
--     visit (Anyone / Friends / Only me → RoomRemote "Privacy"), a live preview (a copy of your
--     pod, ceiling and front wall off, in a ViewportFrame), WALK IN, and DECORATE / BUILD (DecorateController)
--   • the browser: search by username (RoomRemote "Find"), the tabs Hot / Top / Liked / Friends /
--     New (RoomRemote "List"), a row per room (headshot, name, likes, online / in this server /
--     away) with VISIT, and SURPRISE ME. Every room can be visited, its owner here or not
--     (Engine/RoomService builds it from their saved room).
-- -------------------------------- Services -------------------------------- --
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local RoomRemote = Bridgenet.ReferenceBridge("RoomRemote")

-- --------------------------------- Tables --------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local C = Color3.fromHex
local YELLOW = C("FFE07A")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local GREY = C("EDE6D8")
local TABS = { "Hot", "Top", "Liked", "Friends", "New" }
local PRIVACY = { "Anyone", "Friends", "Me" }
local EMPTY = {
	Hot = "No rooms liked today yet. Be the first to visit one!",
	Top = "No likes this week yet.",
	Liked = "Rooms you like show up here.",
	Friends = "None of your friends have a room yet. Invite them!",
	New = "No new rooms right now.",
}
-- (the preview leaves these out, so you can see in from above)
local PREVIEW_HIDE = { Ceiling = true, FrontWall = true, Front = true, Door = true, Lights = true }

local Rooms = {}
Rooms.__index = Rooms

function Rooms.new()
	local self = setmetatable({}, Rooms)
	self.Name = "Rooms"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._janitor = Janitor.new()
	self._tab = "Hot"
	self._rows = {} :: { Frame }
	return (self :: any) :: UITypes.Controller
end

function Rooms:_paintMine(rank: number?)
	local mine = self._frame.Mine
	local likes = LOCAL_PLAYER:GetAttribute("RoomLikes") or 0
	local visits = LOCAL_PLAYER:GetAttribute("RoomVisits") or 0
	mine.Title.Text = `{LOCAL_PLAYER.DisplayName}'s room`
	local parts = { if likes == 1 then "1 like" else `{likes} likes`, if visits == 1 then "1 visit" else `{visits} visits` }
	if rank then
		table.insert(parts, `#{rank} this week`)
	end
	mine.Stats.Text.Text = table.concat(parts, " · ")
	local privacy = LOCAL_PLAYER:GetAttribute("RoomPrivacy") or "Anyone"
	for _, key in PRIVACY do
		mine.Privacy[key].BackgroundColor3 = if key == privacy then MINT else WHITE
	end
end

function Rooms:_clearPreview()
	for _, c in self._frame.Mine.Preview:GetChildren() do
		if c:IsA("WorldModel") or c:IsA("Camera") then
			c:Destroy()
		end
	end
end

-- a copy of your room in the preview (the client-drawn cards and trophies come with it)
function Rooms:_preview()
	local view = self._frame.Mine.Preview :: ViewportFrame
	self:_clearPreview()
	local folder = workspace:FindFirstChild("FanRooms")
	local pod = folder and folder:FindFirstChild(tostring(LOCAL_PLAYER.UserId))
	if not pod then
		return
	end
	local world = Instance.new("WorldModel")
	world.Parent = view
	local copy = pod:Clone()
	for _, d in copy:GetDescendants() do
		if PREVIEW_HIDE[d.Name] then
			d:Destroy()
		elseif d:IsA("Highlight") or d:IsA("ProximityPrompt") then
			d:Destroy()
		end
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = world
	local camera = Instance.new("Camera")
	camera.FieldOfView = 46
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 30, 40), Vector3.new(0, 2, -3))
	camera.Parent = view
	view.CurrentCamera = camera
end

function Rooms:_clearRows()
	for _, r in self._rows do
		r:Destroy()
	end
	table.clear(self._rows)
end

function Rooms:_fill(rows: { any }, emptyText: string)
	self:_clearRows()
	local browse = self._frame.Browse
	local template = browse.List.Row
	browse.Empty.Visible = #rows == 0
	browse.Empty.Text = emptyText
	for i, r in rows do
		local row = template:Clone()
		row.Name = "R" .. i
		row.LayoutOrder = i
		row.Visible = true
		row.PlayerName.Text = r.Name or "Someone"
		row.Likes.Count.Text = tostring(r.Likes or 0)
		local status = row.Likes.Status
		if r.UserId == LOCAL_PLAYER.UserId then
			status.Text = "you"
			status.BackgroundColor3 = YELLOW
		elseif r.Here then
			status.Text = "in this server"
			status.BackgroundColor3 = YELLOW
		elseif r.Online then
			status.Text = "online"
			status.BackgroundColor3 = MINT
		else
			status.Text = "away"
			status.BackgroundColor3 = GREY
		end
		ButtonScale.Apply(row.Visit)
		row.Visit.Activated:Connect(function()
			Sounds.Play("Click")
			RoomRemote:Fire({ Action = "Enter", Owner = r.UserId })
		end)
		row.Parent = browse.List
		table.insert(self._rows, row)
		task.spawn(function()
			local ok, image = pcall(Players.GetUserThumbnailAsync, Players, r.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size60x60)
			if ok and row.Parent then
				row.Head.Image = image
			end
		end)
	end
end

function Rooms:_showTab(tab: string)
	self._tab = tab
	local tabs = self._frame.Browse.Tabs
	for _, key in TABS do
		tabs[key].BackgroundColor3 = if key == tab then YELLOW else WHITE
	end
	self:_clearRows()
	self._frame.Browse.Empty.Visible = true
	self._frame.Browse.Empty.Text = "Loading rooms…"
	RoomRemote:Fire({ Action = "List", Tab = tab })
end

function Rooms:Initialize(interface)
	self._interface = interface
	local frame = interface:ResolveFrame("Interface", "Rooms")
	self._frame = frame
	frame.Visible = false
	frame.Browse.List.Row.Visible = false
	ButtonScale.ApplyToDescendants(frame)
	local j = self._janitor
	local function close()
		self._interface:Close(self.Name)
	end
	j:Add(frame.Close.Activated:Connect(close))
	j:Add(frame.Dim.Activated:Connect(close))

	local mine = frame.Mine
	j:Add(mine.WalkIn.Activated:Connect(function()
		Sounds.Play("Click")
		RoomRemote:Fire({ Action = "Enter" })
	end))
	j:Add(mine.Decorate.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Open("Decorate") -- (it takes you into your room first)
	end))
	j:Add(mine.BuildRoom.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Open("Decorate", { Tab = "Build" })
	end))
	for _, key in PRIVACY do
		j:Add(mine.Privacy[key].Activated:Connect(function()
			Sounds.Play("Click")
			RoomRemote:Fire({ Action = "Privacy", Value = key })
		end))
	end

	local browse = frame.Browse
	for _, key in TABS do
		j:Add(browse.Tabs[key].Activated:Connect(function()
			Sounds.Play("Click")
			self:_showTab(key)
		end))
	end
	j:Add(browse.Search.FocusLost:Connect(function(enter)
		local name = browse.Search.Text:match("^%s*(.-)%s*$") or ""
		if enter and #name >= 3 then
			self._tab = "Find"
			for _, key in TABS do
				browse.Tabs[key].BackgroundColor3 = WHITE
			end
			self:_clearRows()
			browse.Empty.Visible = true
			browse.Empty.Text = "Looking…"
			RoomRemote:Fire({ Action = "Find", Name = name })
		end
	end))
	j:Add(browse.Surprise.Activated:Connect(function()
		Sounds.Play("Click")
		RoomRemote:Fire({ Action = "Surprise" })
	end))

	-- (BridgeNet connections live as long as the client, like the other controllers')
	RoomRemote:Connect(function(p)
		if type(p) ~= "table" or p.Message ~= "Room" or self.State == "Inactive" then
			return
		end
		if p.Action == "List" and p.Tab == self._tab then
			self:_fill(p.Rows or {}, EMPTY[p.Tab] or "")
		elseif p.Action == "Find" and self._tab == "Find" then
			self:_fill(p.Rows or {}, "No room found with that name")
		elseif p.Action == "Mine" then
			self._rank = p.Rank
			self:_paintMine(p.Rank)
		elseif p.Action == "Privacy" then
			self:_paintMine(self._rank)
		elseif p.Action == "Enter" and p.Ok then
			close()
		end
	end)
	j:Add(LOCAL_PLAYER:GetAttributeChangedSignal("RoomPrivacy"):Connect(function()
		if self.State ~= "Inactive" then
			self:_paintMine(self._rank)
		end
	end))
end

function Rooms:Activate()
	self._frame.Visible = true
	self:_paintMine(nil)
	self:_preview()
	RoomRemote:Fire({ Action = "Mine" })
	self:_showTab(if self._tab == "Find" then "Hot" else self._tab)
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Rooms:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self:_clearPreview()
		self:_clearRows()
		self.State = "Inactive"
	end)
end

function Rooms:Destroy()
	self._janitor:Destroy()
end

return Rooms
