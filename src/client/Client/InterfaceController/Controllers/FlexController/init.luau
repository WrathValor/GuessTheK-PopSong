--| FlexController ("Flex")
-- Your best pinned cards follow you around on the street, for everyone to see (design board
-- "96 · Flex"). Each player's pins come from their PinnedCards attribute ("id*copies|…",
-- Engine/ProfileService) and how many show from FlexCount (AlbumConstants.FLEX_CARDS, or
-- FLEX_PASS_CARDS with the Flex +2 pass): the rarest first. Each card is a thin 3D part
-- (ReplicatedStorage.Assets.FlexCard, built by ./Build; the photocard on both sides), made on
-- this client only, in a fan a little way behind the player: the best one in the middle, the
-- rest out to the sides. The fan follows a little behind (it lags when you run and turn) and bobs gently.
-- Tap or click someone's card to open their profile (yours opens your binder).
-- Settings › Low effects hides every player's cards, yours too (others still see yours).
-- Your own fan hides while you're on a stage or in a run (attributes Stage / Rapid): the duel and
-- Encore cameras sit behind you, so the fan would cover the answer buttons.
-- Non-exclusive: no screen of its own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local LOCAL_PLAYER = Players.LocalPlayer

local FOLLOW = 9 -- how quickly the fan catches up (higher = tighter)
local BOB = 0.1 -- studs
-- the fan, by steps out from the middle, in the root's space: { studs out, studs up, studs
-- behind, lean (degrees, outwards), turn (degrees, outwards) }
local FAN = { [0] = { 0, 0.3, 3.0, 0, 0 }, { 1.65, 0, 2.75, 12, 14 }, { 3.0, -0.45, 2.35, 24, 28 } }
local MIDDLE_SCALE = 1.3 -- the best card, in the middle, is this much bigger than the rest
local CARD_SCALE = 1.25 -- every card, against the FlexCard template (2 Dec 2026: a bit bigger); the
-- fan spreads out sideways by the same, so the cards don't overlap more

local Flex = {}
Flex.__index = Flex

function Flex.new()
	local self = setmetatable({}, Flex)
	self.Name = "Flex"
	self.Exclusive = false
	self.State = "Inactive" :: UITypes.ControllerState
	self._janitor = Janitor.new()
	self._shown = {} :: { [Player]: any } -- player → { Key, Parts = { { Part, Offset } }, Anchor, Phase }
	self._folder = nil :: Folder?
	return (self :: any) :: UITypes.Controller
end

local function lowEffects(): boolean
	local ok, on = pcall(PlayerData.Settings.LowEffects.Get)
	return ok and on == true
end

-- the cards to show: the rarest of the pins first (then the most copies), at most `n`
local function pick(value: any, n: number): { { Id: string, Copies: number } }
	local list = {}
	for entry in string.gmatch(if type(value) == "string" then value else "", "[^|]+") do
		local id, copies = string.match(entry, "^(.-)%*(%d+)$")
		local info = id and Albums.Card(id)
		if info then
			table.insert(list, { Id = id, Copies = tonumber(copies) or 1, Rank = Albums.RarityRank(info.Rarity.Key) })
		end
	end
	table.sort(list, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank > b.Rank
		end
		return a.Copies > b.Copies
	end)
	for i = #list, n + 1, -1 do
		list[i] = nil
	end
	return list
end

-- the best in the middle, then out to the sides: the step for each card
local function order(n: number): { number }
	local out, left, right = { 0 }, -1, 1
	while #out < n do
		table.insert(out, right)
		if #out < n then
			table.insert(out, left)
		end
		left, right = left - 1, right + 1
	end
	return out
end

-- where a card sits in the root's space; its Front face (the photocard) looks back
local function offset(step: number): CFrame
	local f = FAN[math.abs(step)]
	local side = if step < 0 then -1 else 1
	return CFrame.new(side * f[1] * CARD_SCALE, f[2], f[3])
		* CFrame.Angles(0, math.pi + math.rad(side * f[5]), 0)
		* CFrame.Angles(0, 0, math.rad(side * f[4]))
end

function Flex:_remove(p: Player)
	local s = self._shown[p]
	if s then
		for _, e in s.Parts do
			e.Part:Destroy()
		end
		self._shown[p] = nil
	end
end

-- your own fan, between the camera and you while you play
local function playing(p: Player): boolean
	return p == LOCAL_PLAYER and (p:GetAttribute("Stage") ~= nil or p:GetAttribute("Rapid") ~= nil)
end

-- (re)makes a player's cards; nothing for no pins, no character, low effects, or you playing
function Flex:_draw(p: Player)
	local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local n = tonumber(p:GetAttribute("FlexCount")) or AlbumConstants.FLEX_CARDS
	local cards = pick(p:GetAttribute("PinnedCards"), n)
	local template = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("FlexCard")
	if not root or not template or #cards == 0 or lowEffects() or playing(p) then
		self:_remove(p)
		return
	end
	local key = `{p:GetAttribute("PinnedCards")}#{n}`
	local s = self._shown[p]
	if s and s.Key == key and s.Root == root then
		return
	end
	self:_remove(p)
	s = { Key = key, Root = root, Parts = {}, Anchor = nil, Phase = math.random() * math.pi * 2 }
	self._shown[p] = s
	for i, step in order(#cards) do
		local part = template:Clone()
		part.Name = `Flex_{p.UserId}_{i}`
		part:SetAttribute("Owner", p.UserId)
		local scale = CARD_SCALE * (if step == 0 then MIDDLE_SCALE else 1)
		part.Size = Vector3.new(part.Size.X * scale, part.Size.Y * scale, part.Size.Z)
		Photocard.Paint(part.Face.Card, cards[i].Id, cards[i].Copies)
		Photocard.Paint(part.BackFace.Card, cards[i].Id, cards[i].Copies)
		part.CFrame = root.CFrame * offset(step)
		part.Parent = self._folder
		table.insert(s.Parts, { Part = part, Offset = offset(step) })
	end
end

function Flex:_watch(p: Player)
	local j = self._janitor
	local function redraw()
		task.defer(function()
			if p.Parent then
				self:_draw(p)
			end
		end)
	end
	j:Add(p:GetAttributeChangedSignal("PinnedCards"):Connect(redraw))
	j:Add(p:GetAttributeChangedSignal("FlexCount"):Connect(redraw))
	if p == LOCAL_PLAYER then
		j:Add(p:GetAttributeChangedSignal("Stage"):Connect(redraw))
		j:Add(p:GetAttributeChangedSignal("Rapid"):Connect(redraw))
	end
	j:Add(p.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		redraw()
	end))
	j:Add(p.CharacterRemoving:Connect(function()
		self:_remove(p)
	end))
	redraw()
end

-- a tap / click on someone's card: their profile (yours: your binder)
function Flex:_tap(position: Vector2)
	local camera = workspace.CurrentCamera
	if not camera or not self._folder or self._interface.Mode ~= "Gameplay" then
		return
	end
	local ray = camera:ViewportPointToRay(position.X, position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { self._folder }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 120, params)
	local owner = hit and Players:GetPlayerByUserId(hit.Instance:GetAttribute("Owner") or 0)
	if not owner then
		return
	end
	Sounds.Play("Click")
	if owner == LOCAL_PLAYER then
		self._interface:Open("Binder")
	else
		self._interface:Open("Profile", { Player = owner })
	end
end

function Flex:Initialize(interface)
	self._interface = interface
	local j = self._janitor
	local folder = Instance.new("Folder")
	folder.Name = "FlexCards" -- (this client's only)
	folder.Parent = workspace
	self._folder = folder
	j:Add(folder)
	for _, p in Players:GetPlayers() do
		self:_watch(p)
	end
	j:Add(Players.PlayerAdded:Connect(function(p)
		self:_watch(p)
	end))
	j:Add(Players.PlayerRemoving:Connect(function(p)
		self:_remove(p)
	end))
	j:Add(PlayerData.Settings.LowEffects.Observe(function()
		for _, p in Players:GetPlayers() do
			self:_draw(p)
		end
	end))
	j:Add(UserInputService.InputEnded:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self:_tap(Vector2.new(input.Position.X, input.Position.Y))
		end
	end))
	-- follow: the fan's anchor eases after the root (so it lags when you run and turn), bobbing
	j:Add(RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		local alpha = math.clamp(dt * FOLLOW, 0, 1)
		for p, s in self._shown do
			local root = s.Root
			if not root.Parent then
				continue
			end
			local target = root.CFrame
			s.Anchor = if s.Anchor then s.Anchor:Lerp(target, alpha) else target
			local bob = CFrame.new(0, math.sin(t * 2 + s.Phase) * BOB, 0)
			for _, e in s.Parts do
				e.Part.CFrame = s.Anchor * bob * e.Offset
			end
		end
	end))
end

function Flex:Activate()
	self.State = "Active"
	return Promise.resolve()
end

function Flex:Deactivate()
	self.State = "Inactive"
	return Promise.resolve()
end

function Flex:Destroy()
	for p in self._shown do
		self:_remove(p)
	end
	self._janitor:Destroy()
end

return Flex
