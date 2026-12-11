--| Pickups
-- Street pickups (design board "125 · Street pickups"; Constants/PickupConstants,
-- Engine/PickupService). The server says where yours are (PickupRemote "Spawn"); each is a clone
-- of ReplicatedStorage.Assets.Pickups.<Kind> (./PickupsBuild), made on this client only, spinning
-- and bobbing over the street. Walk within your grab range (GRAB + your Magnet upgrade,
-- Modules/Library/Upgrades) and it's asked for ("Grab"); the server
-- pays and answers "Got": a pop ("+25"), a sound, and for a rare one a toast. Rare ones chime
-- when they appear. "Gone" / "Clear" take them away (a fan room, a stage, a duel).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Constants = require(ReplicatedStorage.Constants.PickupConstants)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client

local PickupRemote = Bridgenet.ReferenceBridge("PickupRemote")
local LOCAL_PLAYER = Players.LocalPlayer

local Pickups = {}

type Item = { Id: number, Kind: string, Pos: Vector3, Model: Model, Phase: number, Asked: number? }
local items: { [number]: Item } = {}
local folder: Folder? = nil

local function remove(id: number)
	local it = items[id]
	if it then
		items[id] = nil
		it.Model:Destroy()
	end
end

local function spawnItem(p: any)
	if items[p.Id] then
		return
	end
	local templates = ReplicatedStorage:WaitForChild("Assets"):WaitForChild("Pickups", 10)
	local template = templates and templates:FindFirstChild(p.Kind)
	if not template then
		return
	end
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "StreetPickups"
		folder.Parent = workspace
	end
	local model = template:Clone()
	model:PivotTo(CFrame.new(p.Pos))
	model.Parent = folder
	items[p.Id] = { Id = p.Id, Kind = p.Kind, Pos = p.Pos, Model = model, Phase = math.random() * math.pi * 2 }
	if model:GetAttribute("Rare") then
		Sounds.Play("LuckyShimmer", { Volume = 0.5 })
	end
end

local function commas(n: number): string
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (s:gsub("^,", ""))
end

local function popAt(pos: Vector3, text: string, colour: Color3?)
	local templates = ReplicatedStorage.Assets:FindFirstChild("Pickups")
	local template = templates and templates:FindFirstChild("Pop")
	if not template then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = pos
	anchor.Parent = folder or workspace
	local pop = template:Clone()
	pop.Adornee = anchor
	pop.Label.Text = text
	if colour then
		pop.Label.TextColor3 = colour
	end
	pop.Parent = LOCAL_PLAYER:WaitForChild("PlayerGui")
	local info = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { Position = pos + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(pop.Label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(pop.Label.UIStroke, info, { Transparency = 1 }):Play()
	task.delay(1.2, function()
		pop:Destroy()
		anchor:Destroy()
	end)
end

-- the pickup tick's pitch per step: C D E G A C' D' E' (a major pentatonic run)
local SCALE = { 1, 1.122, 1.26, 1.498, 1.682, 2, 2.245, 2.52 }
local STEP_RESET = 8 -- seconds without a pickup before the run starts from the bottom again
local step, lastGot = 0, -math.huge

local function got(p: any)
	local it = items[p.Id]
	local pos = if it then it.Pos else nil
	remove(p.Id)
	local text, toast
	if p.Coins and not p.Card then
		text = `+{commas(p.Coins)}`
	elseif p.Points then
		text = `+{p.Points} card point{if p.Points == 1 then "" else "s"}`
	elseif p.Card then
		local info = Albums.Card(p.Card)
		text = if info then `{info.Member.Name} · {info.Rarity.Name}` else "+1 card"
	elseif p.Tickets then
		text = "+1 pack ticket"
		toast = "Found a pack ticket!"
	elseif p.GenPacks then
		text = "+1 free pack"
		toast = "Found a free pack!"
	end
	-- each pickup in a run plays the next note up a pentatonic scale; a pause starts it over
	local now = os.clock()
	step = if now - lastGot > STEP_RESET then 1 else step % #SCALE + 1
	lastGot = now
	Sounds.Play("Pickup", { Pitch = SCALE[step] })
	if toast then
		Sounds.Play("LuckyCoins", { Volume = 0.45 })
	end
	if pos and text then
		popAt(pos, text)
	end
	if toast then
		Notify.Show("Success", toast, "on the street · it's in your Packs")
	end
end

function Pickups.Start()
	PickupRemote:Connect(function(p)
		if type(p) ~= "table" then
			return
		end
		if p.Message == "Spawn" then
			spawnItem(p)
		elseif p.Message == "Gone" then
			remove(p.Id)
		elseif p.Message == "Clear" then
			for id in items do
				remove(id)
			end
		elseif p.Message == "Got" then
			got(p)
		end
	end)
	PickupRemote:Fire({ Action = "Sync" })

	-- the grab range, read again every second (a Magnet level bought in the shop takes at once)
	local grabRange, grabAt = Constants.GRAB, -math.huge
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		if t - grabAt > 1 then
			grabAt = t
			local ok, lv = pcall(Upgrades.Levels, PlayerData)
			grabRange = Upgrades.Grab(if ok then lv else nil)
		end
		local character = LOCAL_PLAYER.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for id, it in items do
			-- spin and bob (the shadow stays on the ground)
			local bob = math.sin(t * 2.2 + it.Phase) * 0.35
			local body = it.Model.PrimaryPart
			if body then
				local cf = CFrame.new(it.Pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, t * 1.6 + it.Phase, 0)
				for _, part in it.Model:GetChildren() do
					if part:IsA("BasePart") then
						if part.Name == "Shadow" then
							part.CFrame = CFrame.new(it.Pos - Vector3.new(0, Constants.FLOAT - 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
						else
							part.CFrame = cf
						end
					end
				end
			end
			-- walk into it (asked once; asked again after a moment if the server said nothing)
			if root and (root.Position - it.Pos).Magnitude <= grabRange and (not it.Asked or t - it.Asked > 2) then
				it.Asked = t
				PickupRemote:Fire({ Action = "Grab", Id = id })
			end
		end
	end)
end

return Pickups
