--| DiscordController
-- The HUD's Discord button, its window (design board "90 · Community · Discord window v2") and
-- the strip under Shop › Codes (board "90b"); DiscordController/Build makes all three. Only players PolicyService allows Discord links
-- for (AllowedExternalLinkReferences has "Discord") ever see the button; for everyone else it
-- stays hidden and the window won't open. (Studio playtests always show it: Studio's policy
-- lists no links, so it couldn't be tested otherwise.) The window shows the server's invite in a read-only
-- box: Roblox games can't write to the clipboard, so tapping the box or SELECT selects the whole
-- link for the player to copy. There's no reward here: codes are posted in the server itself
-- (RewardsCatalog.CODES, redeemed in Shop › Codes). The window's Teaser strip says a new code
-- is waiting there and when it ends (RewardsCatalog.DISCORD_TEASER), never the code itself.
-- The Shop › Codes strip: players allowed Discord links get "New codes drop in our Discord
-- first" + GET THE LINK (opens this window); everyone else a plain line about updates.
-- The window's Claim strip: the Fanclub reward (RewardsCatalog.FANCLUB). CLAIM asks the server
-- (RewardsRemote "ClaimFanclub"), which checks Bloxlink; the button shows CHECKING… meanwhile,
-- then a short lock (the cooldown's countdown if the server sent one). A "not verified" or other
-- answer shows in the strip's Sub line; once claimed it reads CLAIMED for good (the reveal is
-- PurchasedController's).
-- It also opens by itself now and then for players who could claim the Fanclub reward: allowed
-- Discord links, not claimed, onboarding done. At most once a session, only after ASK_AFTER
-- seconds in the server, when they're back in the lobby with nothing open (not on a stage),
-- and never if they already opened it this session. ASK_TIMES times ever (Settings.Hints
-- "DiscordAsk1"… saved through SettingsService "HintSeen"), so it never nags.
--   Interface:Open("Discord")

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local RunService = game:GetService("RunService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local AnalyticsClient = require(ReplicatedStorage.Modules.AnalyticsClient)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Build = require(script.Build)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local INVITE = "discord.gg/yRdenDgUXJ"
local RewardsRemote = Bridgenet.ReferenceBridge("RewardsRemote")
local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")
local ASK_AFTER = 240 -- seconds in the server before it may open by itself
local ASK_TIMES = 3 -- times it ever opens by itself (Settings.Hints DiscordAsk1…DiscordAsk3)
local ASK_DELAY = 2 -- seconds back in the lobby before it opens
local CLAIM_SUB = "Run /verify in our server, then claim. One time only."
local CLAIM_GREEN = Color3.fromHex("A7E9B8")
local CLAIM_GREY = Color3.fromHex("E2DDD2")
local SUB_INK = Color3.fromHex("4A4560")
local SUB_RED = Color3.fromHex("C2362C")
local MIN_LOCK = 3 -- seconds the button stays locked after any answer (the client's debounce)
local TIP_ALLOWED = "New codes drop in our Discord first."
local TIP_OTHER = "New codes come with updates and events. Check back often!"

-- "2d 14h", "5h 03m", "12m" until t
local function timeLeft(t: number): string
	local left = math.max(0, t - os.time())
	local d, h, m = left // 86400, (left % 86400) // 3600, (left % 3600) // 60
	if d > 0 then
		return `{d}d {h}h`
	elseif h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return `{math.max(m, 1)}m`
end

-- ---------------------------------- Class --------------------------------- --
local Discord = {}
Discord.__index = Discord

function Discord.new()
	local self = setmetatable({}, Discord)
	self.Name = "Discord"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._allowed = false -- PolicyService says Discord links are fine for this player
	self._ticking = false -- the teaser countdown loop is running
	self._gapClosed = nil :: boolean? -- the panel is closed up over a hidden teaser strip
	self._claiming = false -- a ClaimFanclub is waiting on the server
	self._lockedUntil = 0 -- os.clock() the CLAIM button unlocks
	self._claimed = false -- the server just paid the Fanclub reward
	self._openedThisSession = false -- opened (by the player or by itself) since joining
	self._asking = false -- an ask is waiting out ASK_DELAY
	self._janitor = Janitor.new()
	return (self :: any) :: UITypes.Controller
end

-- selects the whole link in the box, ready to copy
function Discord:_selectLink()
	local box = self._frame.Panel.Link :: TextBox
	box.Text = INVITE
	box:CaptureFocus()
	task.defer(function()
		box.CursorPosition = #INVITE + 1
		box.SelectionStart = 1
	end)
end

-- with no teaser strip, everything under it moves up by its height and the panel gets that
-- much shorter (staying centred). Built positions are kept in attributes ("BuiltY") so it can
-- be undone when a teaser comes back.
local TEASER_GAP = 80 -- the strip's height + the gap under it (DiscordController/Build)
function Discord:_closeGap(close: boolean)
	if self._gapClosed == close then
		return
	end
	self._gapClosed = close
	local root = self._frame
	local panel = root.Panel
	local teaser = panel:FindFirstChild("Teaser") :: GuiObject?
	if not teaser then
		return
	end
	local below = teaser.Position.Y.Offset + teaser.Size.Y.Offset / 2 -- (Teaser is centre-anchored)
	local shift = if close then -TEASER_GAP else 0
	for _, child in panel:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= "Close" and child.Name ~= "CloseShadow" then
			local built = child:GetAttribute("BuiltY")
			if built == nil and child.Position.Y.Offset > below then
				built = child.Position.Y.Offset
				child:SetAttribute("BuiltY", built)
			end
			if built ~= nil then
				child.Position = UDim2.new(child.Position.X.Scale, child.Position.X.Offset, child.Position.Y.Scale, built + shift)
			end
		end
	end
	for _, box in { panel, root:FindFirstChild("PanelShadow") } do
		if box then
			local bh = box:GetAttribute("BuiltH") or box.Size.Y.Offset
			local by = box:GetAttribute("BuiltY") or box.Position.Y.Offset
			box:SetAttribute("BuiltH", bh)
			box:SetAttribute("BuiltY", by)
			box.Size = UDim2.new(box.Size.X.Scale, box.Size.X.Offset, 0, bh + shift)
			box.Position = UDim2.new(box.Position.X.Scale, box.Position.X.Offset, 0, by - shift / 2)
		end
	end
end

-- the "new code" strip: hidden with no teaser or once it has ended
function Discord:_drawTeaser(): boolean
	local panel = self._frame.Panel
	local teaser, shadow = panel:FindFirstChild("Teaser"), panel:FindFirstChild("TeaserShadow")
	if not teaser then
		return false
	end
	local spec = RewardsCatalog.DISCORD_TEASER
	local live = spec ~= nil and spec.Text ~= nil and (spec.Expires == nil or os.time() < spec.Expires)
	teaser.Visible = live
	if shadow then
		shadow.Visible = live
	end
	self:_closeGap(not live)
	if live then
		teaser.Reward.Text = if spec.Expires then `{spec.Text} · ends in {timeLeft(spec.Expires)}` else spec.Text
	end
	return live and spec.Expires ~= nil
end

-- true once this account has the Fanclub reward
local function fanclubClaimed(): boolean
	local ok, v = pcall(PlayerData.Rewards.Claimed.Has, RewardsCatalog.FANCLUB.ClaimedKey)
	return ok and v == true
end

-- the Claim strip's button and line, for the current state
function Discord:_drawClaim(note: string?, bad: boolean?)
	local claim = self._frame.Panel:FindFirstChild("Claim")
	if not claim then
		return
	end
	local button = claim.Button :: TextButton
	if self._claimed or fanclubClaimed() then
		button.Text = "CLAIMED"
		button.BackgroundColor3 = CLAIM_GREY
		button.Active = false
		claim.Sub.Text = "You're in the Fanclub. Thanks for joining!"
		claim.Sub.TextColor3 = SUB_INK
		return
	end
	local wait = math.ceil(self._lockedUntil - os.clock())
	button.Active = not self._claiming and wait <= 0
	button.BackgroundColor3 = if button.Active then CLAIM_GREEN else CLAIM_GREY
	button.Text = if self._claiming then "CHECKING\u{2026}" elseif wait > 0 then `WAIT {wait}s` else "CLAIM"
	if note then
		claim.Sub.Text = note
		claim.Sub.TextColor3 = if bad then SUB_RED else SUB_INK
	end
end

function Discord:_claim()
	local claim = self._frame.Panel:FindFirstChild("Claim")
	if not claim or self._claiming or os.clock() < self._lockedUntil or self._claimed or fanclubClaimed() then
		return
	end
	Sounds.Play("Click")
	self._claiming = true
	self:_drawClaim(CLAIM_SUB, false)
	RewardsRemote:Fire({ Action = "ClaimFanclub" })
end

-- the server's answer: claimed (the reveal shows), or why not + a lock with a countdown
function Discord:_claimResult(packet)
	self._claiming = false
	if packet.Ok then
		self._claimed = true -- (before the saved data catches up)
		self:_drawClaim()
		return
	end
	local lock = MIN_LOCK
	if packet.Reason == "Cooldown" and type(packet.Wait) == "number" then
		lock = math.max(lock, packet.Wait)
	end
	self._lockedUntil = os.clock() + lock
	local claim = self._frame.Panel:FindFirstChild("Claim")
	if claim and packet.Reason ~= "Claimed" then
		Juice.Shake(claim.Button, 0.25)
	end
	self:_drawClaim(if type(packet.Text) == "string" then packet.Text else nil, packet.Reason ~= "Claimed")
	-- count the lock down on the button
	task.spawn(function()
		while os.clock() < self._lockedUntil do
			task.wait(1)
			if not self._claiming then
				self:_drawClaim()
			end
		end
	end)
end

-- the next "DiscordAsk<n>" hint still unseen, or nil once it has opened by itself ASK_TIMES times
local function nextAsk(): string?
	for n = 1, ASK_TIMES do
		local ok, seen = pcall(PlayerData.Settings.Hints.Has, `DiscordAsk{n}`)
		if not ok then
			return nil -- (data not ready)
		end
		if not seen then
			return `DiscordAsk{n}`
		end
	end
	return nil
end

-- opens the window by itself if it's a good moment (see the header)
function Discord:_maybeAsk()
	if self._asking or self._openedThisSession or not self._allowed or self._claimed or fanclubClaimed() then
		return
	end
	if time() < ASK_AFTER then
		return
	end
	local ok, onboard = pcall(PlayerData.Settings.Onboard.Get)
	if not ok or onboard ~= "Done" or not nextAsk() then
		return
	end
	self._asking = true
	task.delay(ASK_DELAY, function()
		self._asking = false
		local hint = nextAsk()
		if not hint or self._openedThisSession or fanclubClaimed() then
			return
		end
		local iface = self._interface
		if iface.Mode ~= "Gameplay" or iface.ActiveController ~= nil or LOCAL_PLAYER:GetAttribute("Stage") then
			return -- not now: the next time the lobby comes back
		end
		SettingsRemote:Fire({ Action = "HintSeen", Id = hint })
		AnalyticsClient.Event("DiscordAsk", tonumber(string.match(hint, "%d+")) or 0)
		iface:Open(self.Name)
	end)
end

-- Shop › Codes' strip: the Discord line for players allowed Discord links, a plain one otherwise
function Discord:_drawTip()
	local shop = self._interface:ResolveFrame("Interface", "Shop")
	local codes = shop and shop:FindFirstChild("Panel") and shop.Panel:FindFirstChild("Scroll") and shop.Panel.Scroll:FindFirstChild("Codes")
	local tip = codes and codes:FindFirstChild("Tip")
	if not tip then
		return
	end
	tip.Label.Text = if self._allowed then TIP_ALLOWED else TIP_OTHER
	tip.Tile.Icon.Image = if self._allowed then Build.ICONS.Logo else Build.ICONS.Code
	tip.Open.Visible = self._allowed
	tip.OpenShadow.Visible = self._allowed
	tip.Label.Size = UDim2.fromOffset(tip.Size.X.Offset - 62 - (if self._allowed then 190 else 20), 24)
end

function Discord:Initialize(interface)
	self._interface = interface
	local j = self._janitor
	self._frame = interface:ResolveFrame("Interface", "Discord")
	self._frame.Visible = false
	local panel = self._frame.Panel
	panel.Link.Text = INVITE
	ButtonScale.Apply(panel.Close)
	ButtonScale.Apply(panel.Select)

	j:Add(panel.Close.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Close(self.Name)
	end))
	j:Add(self._frame.Scrim.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	j:Add(panel.Select.Activated:Connect(function()
		Sounds.Play("Click")
		self:_selectLink()
		Juice.Pop(panel.Link, 0.08)
	end))
	-- tapping the box selects it all too; nothing typed into it sticks
	j:Add(panel.Link.Focused:Connect(function()
		self:_selectLink()
	end))
	j:Add(panel.Link:GetPropertyChangedSignal("Text"):Connect(function()
		if panel.Link.Text ~= INVITE then
			panel.Link.Text = INVITE
		end
	end))

	-- the Fanclub claim
	local claim = panel:FindFirstChild("Claim")
	if claim then
		ButtonScale.Apply(claim.Button)
		j:Add(claim.Button.Activated:Connect(function()
			self:_claim()
		end))
	end
	j:Add(RewardsRemote:Connect(function(packet)
		if type(packet) == "table" and packet.Message == "Result" and packet.Action == "ClaimFanclub" then
			self:_claimResult(packet)
		end
	end), "Disconnect") -- BridgeNet2 connections have no Destroy

	-- opens by itself now and then (see the header): each time they're back in the lobby, and
	-- once a minute in case they just stand around in it
	j:Add(interface.ModeChanged:Connect(function(mode)
		if mode == "Gameplay" then
			self:_maybeAsk()
		end
	end))
	task.spawn(function()
		while self._frame do
			task.wait(60)
			self:_maybeAsk()
		end
	end)

	-- the HUD button: only once PolicyService allows Discord links
	local hud = LOCAL_PLAYER:WaitForChild("PlayerGui"):WaitForChild("Interface"):WaitForChild("HUD")
	local buttons = hud:WaitForChild("Buttons")
	local button = buttons:FindFirstChild("Discord") :: GuiButton?
	local shadow = buttons:FindFirstChild("DiscordShadow") :: GuiObject?
	if button then
		ButtonScale.Apply(button)
		j:Add(button.Activated:Connect(function()
			if self._allowed then
				Sounds.Play("Click")
				self._interface:Open(self.Name)
			end
		end))
	end
	-- Shop › Codes' GET THE LINK
	local shop = interface:ResolveFrame("Interface", "Shop")
	local codes = shop and shop:FindFirstChild("Panel") and shop.Panel:FindFirstChild("Scroll") and shop.Panel.Scroll:FindFirstChild("Codes")
	local tip = codes and codes:FindFirstChild("Tip")
	if tip then
		ButtonScale.Apply(tip.Open)
		j:Add(tip.Open.Activated:Connect(function()
			if self._allowed then
				Sounds.Play("Click")
				self._interface:Open(self.Name)
			end
		end))
	end
	self:_drawTip()

	task.spawn(function()
		local ok, info = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, LOCAL_PLAYER)
		local allowed = false
		if ok and type(info) == "table" and type(info.AllowedExternalLinkReferences) == "table" then
			allowed = table.find(info.AllowedExternalLinkReferences, "Discord") ~= nil
		end
		-- (Studio's policy lists no links at all: show it there so it can be tested)
		if RunService:IsStudio() then
			allowed = true
		end
		self._allowed = allowed
		if button then
			button.Visible = allowed
		end
		if shadow then
			shadow.Visible = allowed
		end
		self:_drawTip()
	end)
end

function Discord:Activate()
	if not self._allowed then
		task.defer(function()
			self._interface:Close(self.Name)
		end)
		return Promise.resolve()
	end
	self._frame.Panel.Link.Text = INVITE
	self._frame.Visible = true
	self._openedThisSession = true
	self:_drawClaim(if self._claimed or fanclubClaimed() then nil else CLAIM_SUB, false)
	-- the teaser's countdown ticks while the window is open
	if self:_drawTeaser() and not self._ticking then
		self._ticking = true
		task.spawn(function()
			while self._frame.Visible and self:_drawTeaser() do
				task.wait(20)
			end
			self._ticking = false
		end)
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	Juice.Pop(self._frame.Panel.Logo, 0.2)
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Discord:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	self._frame.Panel.Link:ReleaseFocus()
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function Discord:Destroy()
	self._janitor:Destroy()
end

return Discord
