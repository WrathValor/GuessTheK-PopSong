--| MomentsController ("Moments")
-- Unseal moments (design board "114 · Unseal moments", Constants/MomentConstants): when someone in
-- the server pulls a Signed Polaroid or One of One, or finishes an album for the first time, the
-- whole server sees it:
--   • the banner (Interface.Moments.Banner, built by ./Build), top centre under the Roblox bar,
--     one at a time (a One of One jumps the queue); Notify's stack moves down under it. Someone
--     else's pull has CHEER (once: MomentRemote "Cheer"); a finished album has none. Yours waits
--     until you've closed the pack screen (no spoilers), then shows the cheers coming in, PIN IT
--     (BinderRemote "Pin"; a full binder opens it) and the spotlight's time left.
--   • the spotlight on them in the street (ReplicatedStorage.Assets.Moment, Build.World): a cone
--     and a beam into the sky, a ring of light, their card floating and turning over their head
--     (a FlexCard: tap it for their profile, like the Flex fan), fireworks for a One of One,
--     confetti for a One of One or an album. Each cheer pops a heart over them.
--   • a Fansign pulled here, or a Polaroid / One of One from another server: a Notify card only.
-- Settings: Pull alerts off hides other players' banners and cards (yours still show; the
-- street effects stay). Low effects: no fireworks or confetti.
-- Packets: AlbumRemote { Message = "Pull", …, Moment? } (Engine/AlbumService; Global = from
-- another server), MomentRemote { Message = "Album" | "Cheer", … } (Engine/MomentService).
-- Non-exclusive: no screen of its own.
-- -------------------------------- Services -------------------------------- --
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local MomentConstants = require(ReplicatedStorage.Constants.MomentConstants)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local Build = require(script.Build)

local AlbumRemote = Bridgenet.ReferenceBridge("AlbumRemote")
local MomentRemote = Bridgenet.ReferenceBridge("MomentRemote")
local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")

-- --------------------------------- Tables --------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local C = Color3.fromHex
local TIERS = MomentConstants.TIERS
local GAP = 8 -- px under the Roblox bar (like Notify)
-- each kind's banner look: face, stripe, chip
local LOOK = {
	polaroid = { Face = C("FFF6D6"), Stripe = C("F2C94C"), Chip = C("F2C94C") },
	oneofone = { Face = C("FFFFFF"), Rainbow = true, Chip = C("B9A6FF") },
	album = { Face = C("E4F7EA"), Stripe = C("A7E9B8"), Chip = C("A7E9B8") },
}
-- screens a banner would get in the way of (someone else's moment is dropped there)
local BUSY = { Game = true, PreDuel = true, Rapid = true, Encore = true, Victory = true, Tutorial = true }
local FIREWORK_COLOURS = { C("FF9EC4"), C("9ED8F5"), C("FFE07A"), C("A7E9B8"), C("B9A6FF") }
local CARD_HEIGHT = 11.5 -- studs over their feet (above the name tag)
local SPIN = 1.1 -- the floating card's turn (radians a second)

local Moments = {}
Moments.__index = Moments

function Moments.new()
	local self = setmetatable({}, Moments)
	self.Name = "Moments"
	self.Exclusive = false
	self.State = "Inactive" :: UITypes.ControllerState
	self._janitor = Janitor.new()
	self._queue = {} :: { any } -- banners waiting
	self._showing = nil :: any -- the banner up now
	self._spots = {} :: { [number]: any } -- UserId → its spotlight { Model, Card, Root, Ends, Hearts }
	self._mine = {} :: { [string]: any } -- your moments by id → { Count, Toasted, Kind }
	self._cheered = {} :: { [string]: boolean }
	self._folder = nil :: Folder?
	return (self :: any) :: UITypes.Controller
end

local function setting(key: string, default: boolean): boolean
	local ok, on = pcall(function()
		return PlayerData.Settings[key].Get()
	end)
	if not ok or on == nil then
		return default
	end
	return on == true
end

local function rarityName(key: string): string
	local r = Albums.Rarity(key)
	return string.upper(r and r.Name or key)
end

-- [[ The banner ]]

-- under the Roblox bar, scaled with the screen like Notify's stack
function Moments:_place()
	local root = self._root
	local banner = root.Banner
	local view = root.AbsoluteSize
	local scale = math.clamp(math.min(view.X / 1280, view.Y / 720), 0.45, 1)
	local bar = GuiService.TopbarInset.Max.Y
	if bar <= 0 then
		bar = 58
	end
	local gui = root:FindFirstAncestorOfClass("ScreenGui")
	local top = root.AbsolutePosition.Y - (if gui then gui.AbsolutePosition.Y else 0)
	banner.Position = UDim2.new(0.5, 0, 0, bar + GAP - top)
	banner.Scale.Scale = scale
end

-- fills the banner for an entry
function Moments:_paint(e)
	local face = self._root.Banner.Face
	local look = LOOK[e.Kind]
	local p = e.Packet
	face.BackgroundColor3 = look.Face
	face.Rainbow.Enabled = look.Rainbow == true
	face.Stripe.Visible = look.Stripe ~= nil
	if look.Stripe then
		face.Stripe.BackgroundColor3 = look.Stripe
		face.Stripe.Fill.BackgroundColor3 = look.Stripe
	end
	local row = face.TitleRow
	row.Chip.BackgroundColor3 = look.Chip
	local who = if e.Mine then "YOU" else string.upper(p.Name or "Someone")
	if e.Kind == "album" then
		face.Card.Visible = false
		face.Stack.Visible = true
		for i = 1, 4 do
			local id = p.Cards and p.Cards[i]
			local card = face.Stack["Card" .. i]
			card.Visible = id ~= nil
			if id then
				Photocard.Paint(card, id, 1)
			end
		end
		face.Kicker.Text = `{who} FINISHED AN ALBUM`
		row.Title.Text = string.upper(p.Album or "")
		row.Chip.Text = `{p.Of or 0} / {p.Of or 0}`
		row.Chip.Visible = true
		face.Line.Text = `<b>{p.Artist or ""}</b> · the whole set, every member`
	else
		face.Stack.Visible = false
		face.Card.Visible = true
		Photocard.Paint(face.Card, p.Card, 1, p.Serial)
		if e.Kind == "oneofone" then
			face.Kicker.Text = if e.Mine then "YOU JUST PULLED" else `{who} JUST PULLED`
			row.Title.Text = "A ONE OF ONE"
			row.Chip.Visible = false
			face.Line.Text = `<b>{string.upper(p.Member or "")}</b> · {p.Artist or ""} · nobody else will ever own it`
		else
			face.Kicker.Text = `{who} PULLED A`
			row.Title.Text = rarityName(p.Rarity)
			row.Chip.Text = if p.Serial then `#{p.Serial}` else ""
			row.Chip.Visible = p.Serial ~= nil
			face.Line.Text = `<b>{string.upper(p.Member or "")}</b> · {p.Artist or ""}{if p.Album then " · " .. p.Album else ""}`
		end
	end
	-- right side: CHEER (someone else's pull), the cheers + PIN IT (yours), nothing (an album)
	local cheer = e.Cheer and not e.Mine
	face.Cheer.Visible = cheer
	face.CheerShadow.Visible = cheer
	if cheer then
		local done = self._cheered[e.Id] == true
		face.Cheer.Text = if done then "CHEERED" else "CHEER"
		face.Cheer.BackgroundColor3 = if done then C("EDE6D8") else C("FF9EC4")
	end
	local mine = e.Mine and e.Cheer
	face.Mine.Visible = mine
	if mine then
		self:_paintMine(e)
	end
	face.Timer.Visible = e.Mine and e.Ends ~= nil
end

function Moments:_paintMine(e)
	local face = self._root.Banner.Face
	local m = self._mine[e.Id]
	local n = m and m.Count or 0
	face.Mine.Hearts.Count.Text = if n == 1 then "1 cheer" else `{n} cheers`
	local pinned = e.Pinned == true
	local ok, pins = pcall(PlayerData.Inventory.Pins.Get)
	if ok and not pinned then
		pinned = table.find(Albums.Pins(pins), e.Packet.Card) ~= nil
	end
	local pin = face.Mine.PinIt
	pin.Text = if pinned then "PINNED" else "PIN IT"
	pin.BackgroundColor3 = if pinned then C("EDE6D8") else C("FFE07A")
	pin.Active = not pinned
end

function Moments:_next()
	if self._showing or #self._queue == 0 then
		return
	end
	local e = table.remove(self._queue, 1)
	-- someone else's banner waits out a duel round; it's dropped if it's gone stale by then
	local active = self._interface.ActiveController
	if not e.Mine and active and BUSY[active.Name] then
		task.delay(1, function()
			if os.clock() - e.At < 20 then
				table.insert(self._queue, 1, e)
			end
			self:_next()
		end)
		return
	end
	self._showing = e
	local banner = self._root.Banner
	self:_paint(e)
	self:_place()
	Notify.Push(Build.H + 14)
	banner.Visible = true
	local face = banner.Face
	face.Position = UDim2.fromOffset(0, -16)
	banner.Shadow.Position = UDim2.fromOffset(6, -10)
	local info = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(face, info, { Position = UDim2.fromOffset(0, 0) }):Play()
	TweenService:Create(banner.Shadow, info, { Position = UDim2.fromOffset(6, 6) }):Play()
	if not e.Mine then
		Sounds.Play("PullAnnounce")
	end
	local stay = e.Banner
	if e.Mine and e.Ends then
		stay = math.max(stay, e.Ends - os.clock())
	end
	e.Hide = os.clock() + stay
	-- the spotlight's time left (yours)
	if e.Mine and e.Ends then
		local total = math.max(e.Ends - e.Start, 1)
		local conn
		conn = RunService.Heartbeat:Connect(function()
			if self._showing ~= e then
				conn:Disconnect()
				return
			end
			face.Timer.Fill.Size = UDim2.fromScale(math.clamp((e.Ends - os.clock()) / total, 0, 1), 1)
		end)
	end
	task.spawn(function()
		while self._showing == e and os.clock() < e.Hide do
			task.wait(0.1)
		end
		self:_hide(e)
	end)
end

function Moments:_hide(e)
	if self._showing ~= e then
		return
	end
	local banner = self._root.Banner
	local info = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(banner.Face, info, { Position = UDim2.fromOffset(0, -16) }):Play()
	TweenService:Create(banner.Shadow, info, { Position = UDim2.fromOffset(6, -10) }):Play()
	task.wait(0.2)
	banner.Visible = false
	self._showing = nil
	Notify.Push(0)
	self:_next()
end

function Moments:_enqueue(e)
	e.At = os.clock()
	if e.First or e.Mine then
		-- a One of One (or your own) goes ahead of the ordinary ones
		local at = 1
		while self._queue[at] and (self._queue[at].First or self._queue[at].Mine) do
			at += 1
		end
		table.insert(self._queue, at, e)
	else
		table.insert(self._queue, e)
	end
	self:_next()
end

-- [[ The spotlight ]]

local function feet(root: BasePart, humanoid: Humanoid?): Vector3
	local hip = if humanoid then humanoid.HipHeight else 2
	return root.Position - Vector3.new(0, root.Size.Y / 2 + hip, 0)
end

function Moments:_drop(userId: number)
	local s = self._spots[userId]
	if s then
		self._spots[userId] = nil
		s.Model:Destroy()
		if s.Card then
			s.Card:Destroy()
		end
	end
end

function Moments:_spotlight(player: Player, kind: string, cardId: string?, seconds: number)
	local template = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("Moment")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (template and root) then
		return
	end
	self:_drop(player.UserId)
	local model = template:Clone()
	local card = nil
	local flex = ReplicatedStorage.Assets:FindFirstChild("FlexCard")
	if cardId and flex then
		card = flex:Clone()
		card.Anchored = true
		card.CanCollide = false
		card.CanTouch = false
		card:SetAttribute("Owner", player.UserId)
		Photocard.Paint(card.Face.Card, cardId, 1)
		Photocard.Paint(card.BackFace.Card, cardId, 1)
		card.Parent = self._folder
	end
	model.Parent = self._folder
	local s = {
		Model = model,
		Card = card,
		Root = root,
		Humanoid = character:FindFirstChildOfClass("Humanoid"),
		Ends = os.clock() + seconds,
		Hearts = 0,
		Phase = math.random() * math.pi * 2,
	}
	self._spots[player.UserId] = s
	self:_follow(s)

	if setting("LowEffects", false) then
		return
	end
	local spot = model.Spot
	local tier = TIERS[kind] or {}
	if tier.Fireworks then
		local firework = spot.Burst.Firework
		task.spawn(function()
			for _, at in { 0, 0.5, 1.1, 2.2, 3.4, 5 } do
				task.wait(at - (s.Fired or 0))
				s.Fired = at
				if self._spots[player.UserId] ~= s then
					return
				end
				firework.Color = ColorSequence.new(FIREWORK_COLOURS[math.random(#FIREWORK_COLOURS)])
				spot.Burst.Position = Vector3.new(math.random(-5, 5), 16 + math.random(0, 5), math.random(-5, 5))
				firework:Emit(55)
			end
		end)
	end
	if tier.Fireworks or tier.Confetti then
		task.spawn(function()
			for _ = 1, 2 do
				if self._spots[player.UserId] ~= s then
					return
				end
				for i = 1, 5 do
					spot.Rain["Confetti" .. i]:Emit(16)
				end
				task.wait(1.6)
			end
		end)
	end
end

-- puts a spotlight at its player's feet (and the card over their head)
function Moments:_follow(s)
	local base = feet(s.Root, s.Humanoid)
	local model = s.Model
	model.Spot.CFrame = CFrame.new(base)
	model.Ring.CFrame = CFrame.new(base + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	if s.Card then
		local t = os.clock()
		s.Card.CFrame = CFrame.new(base + Vector3.new(0, CARD_HEIGHT + math.sin(t * 2 + s.Phase) * 0.2, 0)) * CFrame.Angles(0, t * SPIN + s.Phase, 0)
	end
end

function Moments:_heart(userId: number)
	local s = self._spots[userId]
	if not s or s.Hearts >= MomentConstants.HEARTS_MAX then
		return
	end
	local board = s.Model.Spot:FindFirstChild("Hearts")
	local template = board and board:FindFirstChild("Heart")
	if not template then
		return
	end
	s.Hearts += 1
	local heart = template:Clone()
	heart.Name = "Pop"
	heart.Visible = true
	local x = 0.5 + (math.random() - 0.5) * 0.5
	heart.Position = UDim2.fromScale(x, 1)
	heart.Size = UDim2.fromScale(0.2, 0.11)
	heart.Parent = board
	TweenService:Create(heart, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Size = UDim2.fromScale(0.32, 0.18) }):Play()
	local rise = TweenService:Create(heart, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.3, 0.25),
		ImageTransparency = 1,
	})
	rise:Play()
	rise.Completed:Once(function()
		heart:Destroy()
		s.Hearts -= 1
	end)
end

-- [[ Packets ]]

-- a moment's card for someone who isn't seeing the banner (another server, a Fansign)
local function toast(p, global: boolean)
	local card = Albums.Card(p.Card or "")
	local rarity = rarityName(p.Rarity)
	local serial = if p.Serial then ` #{p.Serial}` else ""
	local where = if global then " · in another server" else ""
	Notify.Show("Notify", `{p.Name or "Someone"} pulled a {rarity}{serial}`, `{if card then card.Member.Name else p.Member or ""} · {p.Artist or ""}{where}`, { Silent = global })
end

function Moments:_onPull(p)
	if type(p) ~= "table" or p.Message ~= "Pull" or type(p.Rarity) ~= "string" then
		return
	end
	local tier = TIERS[p.Rarity]
	if not tier then
		return
	end
	local mine = p.UserId == LOCAL_PLAYER.UserId
	local alerts = setting("PullAlerts", true)
	if p.Global then
		if not mine and alerts then
			toast(p, true)
		end
		return
	end
	if tier.Toast then
		if not mine and alerts then
			toast(p, false)
		end
		return
	end
	if not (tier.Banner and p.Moment) then
		return
	end
	local player = Players:GetPlayerByUserId(p.UserId)
	if player then
		self:_spotlight(player, p.Rarity, p.Card, tier.Spotlight or 20)
	end
	local e = {
		Kind = p.Rarity,
		Id = p.Moment,
		Packet = p,
		Mine = mine,
		Banner = tier.Banner,
		Cheer = tier.Cheer == true,
		First = tier.First == true,
		Start = os.clock(),
		Ends = os.clock() + (tier.Spotlight or 0),
	}
	if mine then
		self._mine[p.Moment] = { Count = 0, Kind = p.Rarity }
		-- no spoilers: yours shows once you've closed the pack screen
		task.spawn(function()
			local deadline = os.clock() + 120
			while os.clock() < deadline do
				local active = self._interface.ActiveController
				if not (active and active.Name == "Albums") then
					break
				end
				task.wait(0.25)
			end
			self:_enqueue(e)
		end)
	elseif alerts then
		self:_enqueue(e)
	end
end

function Moments:_onMoment(p)
	if type(p) ~= "table" then
		return
	end
	if p.Message == "Album" then
		local tier = TIERS.album
		local mine = p.UserId == LOCAL_PLAYER.UserId
		local player = Players:GetPlayerByUserId(p.UserId or 0)
		if player then
			self:_spotlight(player, "album", nil, tier.Spotlight or 20)
		end
		local e = { Kind = "album", Packet = p, Mine = mine, Banner = tier.Banner, Cheer = false }
		if mine then
			task.spawn(function()
				local deadline = os.clock() + 120
				while os.clock() < deadline do
					local active = self._interface.ActiveController
					if not (active and active.Name == "Albums") then
						break
					end
					task.wait(0.25)
				end
				self:_enqueue(e)
			end)
		elseif setting("PullAlerts", true) then
			self:_enqueue(e)
		end
	elseif p.Message == "Cheer" then
		self:_heart(p.UserId or 0)
		local m = self._mine[p.Id or ""]
		if m and p.UserId == LOCAL_PLAYER.UserId then
			m.Count = math.max(m.Count, p.Count or 0)
			local e = self._showing
			if e and e.Id == p.Id then
				self:_paintMine(e)
			else
				-- your banner's gone: one card once the cheers settle
				m.Last = os.clock()
				local stamp = m.Last
				task.delay(MomentConstants.LATE_TOAST_WAIT, function()
					if m.Last == stamp and m.Count > (m.Toasted or 0) then
						m.Toasted = m.Count
						local what = if m.Kind == "oneofone" then "One of One" else "Signed Polaroid"
						local who = if m.Count == 1 then "1 person" else `{m.Count} people`
						Notify.Show("Success", `{who} cheered your {what}!`)
					end
				end)
			end
		end
	end
end

-- [[ Controller ]]

function Moments:Initialize(interface)
	self._interface = interface
	local gui = LOCAL_PLAYER:WaitForChild("PlayerGui"):WaitForChild("Interface")
	self._root = gui:WaitForChild("Moments")
	self._root.Banner.Visible = false
	ButtonScale.ApplyToDescendants(self._root)
	local j = self._janitor
	local folder = Instance.new("Folder")
	folder.Name = "Moments" -- (this client's only)
	folder.Parent = workspace
	self._folder = folder
	j:Add(folder)

	local face = self._root.Banner.Face
	j:Add(face.Cheer.Activated:Connect(function()
		local e = self._showing
		if not (e and e.Id and e.Cheer and not e.Mine) or self._cheered[e.Id] then
			return
		end
		self._cheered[e.Id] = true
		MomentRemote:Fire({ Action = "Cheer", Id = e.Id })
		Sounds.Play("Click")
		self:_paint(e)
	end))
	j:Add(face.Mine.PinIt.Activated:Connect(function()
		local e = self._showing
		if not (e and e.Mine and e.Packet.Card) or not face.Mine.PinIt.Active then
			return
		end
		Sounds.Play("Click")
		BinderRemote:Fire({ Action = "Pin", Card = e.Packet.Card })
	end))
	-- (BridgeNet connections live as long as the client, like the other controllers')
	BinderRemote:Connect(function(p)
		if type(p) ~= "table" or p.Action ~= "Pin" then
			return
		end
		local e = self._showing
		if not (e and e.Mine) then
			return
		end
		if p.Full then
			-- no free pin slot: the binder, to pick one to swap
			e.Hide = 0
			self._interface:Open("Binder")
		elseif p.Ok and p.Card == e.Packet.Card then
			e.Pinned = true
			self:_paintMine(e)
		end
	end)

	AlbumRemote:Connect(function(p)
		self:_onPull(p)
	end)
	MomentRemote:Connect(function(p)
		self:_onMoment(p)
	end)
	j:Add(Players.PlayerRemoving:Connect(function(p)
		self:_drop(p.UserId)
	end))
	j:Add(self._root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if self._showing then
			self:_place()
		end
	end))

	-- the spotlights follow their players; they end on time, or when the player leaves / respawns
	j:Add(RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for userId, s in self._spots do
			if now > s.Ends or not s.Root.Parent then
				self:_drop(userId)
			else
				self:_follow(s)
			end
		end
	end))

	-- tap a floating card: their profile (yours: your binder), like the Flex fan
	j:Add(UserInputService.InputEnded:Connect(function(input, processed)
		if processed or self._interface.Mode ~= "Gameplay" then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local ray = camera:ViewportPointToRay(input.Position.X, input.Position.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { folder }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 150, params)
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
	end))
end

function Moments:Activate()
	self.State = "Active"
	return Promise.resolve()
end

function Moments:Deactivate()
	self.State = "Inactive"
	return Promise.resolve()
end

function Moments:Destroy()
	for userId in self._spots do
		self:_drop(userId)
	end
	self._janitor:Destroy()
end

return Moments
