--| WaypointService
-- Street waypoints (Constants/WaypointConstants; design board "124 · Street waypoints"). On
-- WaypointRemote { Action = "Go", Key }: checks the player can hop (alive, not on a stage, in a
-- duel, a party or a fan room, past COOLDOWN), then stands them in front of the place facing it.
-- Only the listed places: the client can't name anywhere else. Reply { Message = "Waypoint",
-- Ok, Key, Text? }.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Constants = require(ReplicatedStorage.Constants.WaypointConstants)

local WaypointRemote = Bridgenet.ReferenceBridge("WaypointRemote")

local WaypointService = {}

local last: { [Player]: number } = {}
local byKey = {}
for _, place in Constants.PLACES do
	byKey[place.Key] = place
end

local function reply(player: Player, ok: boolean, key: any, text: string?)
	WaypointRemote:Fire(player, { Message = "Waypoint", Ok = ok, Key = key, Text = text })
end

-- where a place is: a Model / part's pivot, or the middle of a folder's children
local function find(place: any): Vector3?
	local node: Instance? = workspace:FindFirstChild("Map")
	for _, name in string.split(place.Target, ".") do
		node = node and node:FindFirstChild(name)
	end
	if not node then
		return nil
	elseif node:IsA("Model") or node:IsA("BasePart") then
		return (node :: any):GetPivot().Position
	end
	local sum, n = Vector3.zero, 0
	for _, c in node:GetChildren() do
		if c:IsA("Model") or c:IsA("BasePart") then
			sum += (c :: any):GetPivot().Position
			n += 1
		end
	end
	return if n > 0 then sum / n else nil
end

-- the ground under a point (the street, the pavement), else the point itself
local function ground(x: number, z: number, y: number, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	-- (from head height: any higher and the shops' canopies over the machines catch it)
	local hit = workspace:Raycast(Vector3.new(x, y + 4, z), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position.Y else y
end

local function go(player: Player, key: any)
	local place = type(key) == "string" and byKey[key]
	if not place then
		return reply(player, false, key, "That place isn't on the map")
	end
	local now = os.clock()
	if last[player] and now - last[player] < Constants.COOLDOWN then
		return reply(player, false, key, "One hop at a time")
	end
	for _, attribute in { "Stage", "InDuel", "PartyStage", "InRoom" } do
		if player:GetAttribute(attribute) ~= nil then
			return reply(player, false, key, "You can't hop from here")
		end
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or humanoid.Health <= 0 then
		return reply(player, false, key, "You can't hop right now")
	end
	local at = find(place)
	if not at then
		return reply(player, false, key, "That place isn't on the map")
	end
	local stand, face
	if place.Stand then
		stand = Vector3.new(place.Stand[1], at.Y, place.Stand[2])
		face = if place.Face then Vector3.new(place.Face[1], at.Y, place.Face[2]) else at
	else
		local toward = Constants.STREET_Z - at.Z
		local dir = if math.abs(toward) < 0.5 then 1 else math.sign(toward)
		stand = Vector3.new(at.X, at.Y, at.Z + dir * Constants.STAND)
		face = at
	end
	local y = ground(stand.X, stand.Z, at.Y, { character })
	local hip = humanoid.HipHeight + (root :: BasePart).Size.Y / 2
	local pos = Vector3.new(stand.X, y + hip + 0.1, stand.Z)
	last[player] = now
	character:PivotTo(CFrame.lookAt(pos, Vector3.new(face.X, pos.Y, face.Z)))
	reply(player, true, key)
end

-- seconds since this player's last hop (math.huge if never): street pickups don't count a grab
-- right after one (Engine/PickupService)
function WaypointService.SinceHop(player: Player): number
	local t = last[player]
	return if t then os.clock() - t else math.huge
end

function WaypointService.Start()
	WaypointRemote:Connect(function(player: Player, packet)
		if type(packet) == "table" and packet.Action == "Go" then
			go(player, packet.Key)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return WaypointService
