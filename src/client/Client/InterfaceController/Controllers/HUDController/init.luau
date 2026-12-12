-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local EventRsvp = require(ReplicatedStorage.Modules.EventRsvp)
local LiveEvents = require(ReplicatedStorage.Constants.LiveEvents)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local CardDecor = require(ReplicatedStorage.Modules.UI.CardDecor)
local Levels = require(ReplicatedStorage.Modules.Levels)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local HUDConstants = require(ReplicatedStorage.Constants.HUDConstants)
local PadBinds = require(ReplicatedStorage.Modules.UI.PadBinds)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Ladders = require(ReplicatedStorage.Modules.Library.Ladders)
local Achievements = require(ReplicatedStorage.Modules.Library.Achievements)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local WaitList = require(ReplicatedStorage.Modules.UI.WaitList)
local Effects = require(script.Effects)
local Nudges = require(script.Nudges)
local Search = require(script.Search)
local Boosts = require(script.Boosts)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")
local GlobalRemote = Bridgenet.ReferenceBridge("GlobalRemote")

local FILL_TWEEN = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Slide-out when a menu opens: each corner group leaves through its nearest edge.
local SLIDE = {
	TopLeft = Vector2.new(-480, 0),
	BottomLeft = Vector2.new(-480, 0),
	Buttons = Vector2.new(480, 0),
	Menu = Vector2.new(0, 340),
	TopCenter = Vector2.new(0, -260), -- the server restart banner (RestartController)
}
local SLIDE_OUT = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
local SLIDE_IN = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Frames opened by the HUD buttons. Missing controllers are skipped with a warning, so
-- buttons start working as soon as the matching controller is added.
-- (v3 layout, HUDController/BuildV3: the left column in TopLeft, Profile + Gifts in Buttons)
local TILE_TARGETS = {
	Shop = "Shop",
	Binder = "Binder",
	Packs = "Albums",
	Quests = "Rewards",
	Daily = "DailyLogin",
	Market = "Market",
}

-- --------------------------------- Helpers -------------------------------- --
local function commas(n: number): string
	local s = tostring(math.floor(n))
	local formatted, k = s, 0
	repeat
		formatted, k = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
	until k == 0
	return formatted
end

-- Coins / wins on the HUD cards: commas up to 99,999, then short ("123K", "1.01M", "12.5B"),
-- so it never runs under the coins card's + button. Rounds down, so 999,999 is "999K",
-- never "1000K".
local SHORT_UNITS = { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
local function short(n: number): string
	n = math.floor(n)
	if n < 100000 then
		return commas(n)
	end
	for _, unit in SHORT_UNITS do
		if n >= unit[1] then
			local hundredths = n // (unit[1] / 100) -- whole-number maths: no 1.01 → "1.00"
			if hundredths >= 10000 then
				return `{hundredths // 100}{unit[2]}`
			elseif hundredths >= 1000 then
				return `{hundredths // 100}.{(hundredths // 10) % 10}{unit[2]}`
			end
			return string.format("%d.%02d%s", hundredths // 100, hundredths % 100, unit[2])
		end
	end
	return commas(n)
end

-- --------------------------------- Tables --------------------------------- --
-- Lobby HUD. Non-exclusive: it lives at PlayerGui.Interface.HUD (not under Frames), shows
-- while the UI is in "Gameplay" mode and hides whenever an exclusive frame (Queue, Game,
-- Shop...) puts the UI into "Menu" mode.
local HUDController = {}
HUDController.__index = HUDController

type Self = typeof(setmetatable({} :: {
	Name: string,
	Exclusive: boolean,
	State: UITypes.ControllerState,
	_interface: any,
	_hud: any,
	_janitor: any,
	_closeWallet: (() -> ())?,
}, HUDController))

-- --------------------------------- Methods -------------------------------- --

function HUDController.new()
	local self = setmetatable({}, HUDController)

	self.Name = "HUD"
	self.Exclusive = false
	self.State = "Inactive" :: UITypes.ControllerState

	self._interface = nil :: any
	self._hud = nil :: typeof(game.ReplicatedStorage.Assets.ClientGui.Interface.HUD)?
	self._janitor = Janitor.new()

	return (self :: any) :: UITypes.Controller
end

function HUDController.Initialize(self: Self, interface: any)
	self._interface = interface
	local screenGui = interface.PlayerGui:WaitForChild("Interface")
	local hud = screenGui:WaitForChild("HUD") :: typeof(game.ReplicatedStorage.Assets.ClientGui.Interface.HUD)
	self._hud = hud

	ButtonScale.ApplyToDescendants(hud)
	-- a "Not enough coins" notification's button opens the Shop's coins
	Notify.OnGetCoins(function()
		self:_open("Shop", "Coins")
	end)

	self:_bindXP()
	self:_bindCurrency()
	self:_bindButtons()
	self:_bindSeason()
	self:_bindEvent()
	self:_bindEvents()
	-- the running potions, bottom left (HUD.BottomLeft.Boosts: Coins / XP / Luck); a click opens the
	-- shop's Boosts tab
	Boosts.Start(hud, self._janitor, function()
		self:_open("Shop", "Boosts")
	end)
	self:_bindExtras()
	self:_bindKPopped()
	self:_applyStatic()
	-- one-time lobby hints: Packs once you can afford one, Rewards once one's earned
	self._nudges = Nudges.new(hud, self._janitor, self._interface)
	self._nudges:RewardsEarned(self._rewardsEarned or 0)
	-- While you wait (HUDController/BuildWait, Modules/UI/WaitList), under Daily Rewards on the left
	self:_bindWait()
	-- the background duel search's pill (Interface.Notify.Search: over every screen)
	self._search = Search.new(hud.Parent:WaitForChild("Notify"), self._janitor)
	self:_bindGlobal()
	-- looping eye-catchers: rainbow Shop outline, Quick Play sheen, Rewards badge hop
	Effects.Start(hud, self._janitor, function(gui)
		Juice.Pop(gui, 0.18)
	end)

	-- Show/hide with the global UI mode.
	self._janitor:Add(interface.ModeChanged:Connect(function(mode: UITypes.UIMode)
		if mode == "Menu" then
			interface:BlockMode(self:Deactivate())
		else
			self:Activate()
		end
	end))

	if interface.Mode == "Gameplay" then
		self:Activate()
	else
		hud.Visible = false
	end
end

-- [[ XP bar ]]
-- Menu.XPBar, under Quick Play: "LEVEL 7 [620/1,000]", the fill tweening to the level's progress.
-- (The old profile card with the avatar, name and title chip is gone: titles still show on
-- name tags and in duels.)

function HUDController._bindXP(self: Self)
	self._janitor:Add(PlayerData.Player.XP.Observe(function(xp: number)
		self:SetXP(xp)
	end))
end

function HUDController.SetXP(self: Self, totalXP: number)
	local bar = self._hud.Menu.XPBar
	local level, into, need = Levels.FromXP(totalXP)
	local maxed = level >= Levels.MAX_LEVEL

	bar.Label.Text = if maxed then `LEVEL {level} [MAX]` else `LEVEL {level} [{commas(into)}/{commas(need)}]`
	-- Fill sits in a rounded CanvasGroup ("Clip") so it can't poke past the bar's outline
	TweenService:Create(bar.Clip.Fill, FILL_TWEEN, {
		Size = UDim2.new(if maxed then 1 else math.clamp(into / need, 0, 1), 0, 1, 0),
	}):Play()
end

-- [[ Coins ]]
-- Menu.Coins: the dark band over Quick Play (tap: Shop › Coins): your coins, always, in the
-- middle (Main), and either side every other currency you have at least 1 of (Left / Right:
-- Cur_<Id>, BuildV3.MenuCurrencies: pack tickets, the event's Snowflakes).

function HUDController._bindCurrency(self: Self)
	local band = self._hud.Menu.Coins

	-- numbers roll to their new value and the card gets a punch (not on the first load)
	local shown: { [string]: number } = {}
	local function animateNumber(key: string, card: GuiObject, label: TextLabel, value: number)
		local old = shown[key]
		shown[key] = value
		if old == nil or old == value then
			label.Text = short(value)
			return
		end
		Juice.CountUp(label, old, value, short)
		Juice.Pop(card, if value > old then 0.1 else 0.05)
	end

	-- coins always show, in the middle; Left and Right sit against them and the band widens to
	-- cover everything (the canvas is scaled: sizes are read back in canvas pixels)
	local main = band.Main
	local function fitBand()
		local scale = band.AbsoluteSize.Y / math.max(1, band.Size.Y.Offset)
		if scale <= 0 then
			return
		end
		local half = main.AbsoluteSize.X / scale / 2
		local gap = 14
		-- how far the row reaches either side of the coins; the whole row is centred, so with
		-- only one side showing (just tickets, say) the pair sits evenly in the band
		local leftReach = half + (if band.Left.Visible then gap + band.Left.AbsoluteSize.X / scale else 0)
		local rightReach = half + (if band.Right.Visible then gap + band.Right.AbsoluteSize.X / scale else 0)
		local shift = (leftReach - rightReach) / 2
		main.Position = UDim2.new(0.5, shift, 0.5, 0)
		band.Left.Position = UDim2.new(0.5, shift - (half + gap), 0.5, 0)
		band.Right.Position = UDim2.new(0.5, shift + half + gap, 0.5, 0)
		band.Size = UDim2.fromOffset(math.max(300, math.floor(leftReach + rightReach + 140)), band.Size.Y.Offset)
	end
	for _, f in { main, band.Left, band.Right } do
		self._janitor:Add(f:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBand))
	end
	self._janitor:Add(PlayerData.Currencies.Won.Observe(function(coins: number)
		animateNumber("Coins", band, main.Amount, coins)
		fitBand()
	end))
	-- the rest, from the attributes the server mirrors (Constants/Currencies): each only at 1+
	for _, side in { band.Left, band.Right } do
		local function sideVisible()
			local any = false
			for _, g in side:GetChildren() do
				if g:IsA("GuiObject") and g.Visible then
					any = true
				end
			end
			side.Visible = any
		end
		for _, group in side:GetChildren() do
			local c = string.sub(group.Name, 1, 4) == "Cur_" and Currencies.Get(string.sub(group.Name, 5)) or nil
			if c then
				local function update()
					local n = Currencies.Count(Players.LocalPlayer, c.Id)
					group.Visible = n > 0
					if n > 0 then
						animateNumber(c.Id, band, group.Amount, n)
					else
						shown[c.Id] = nil
					end
					sideVisible()
					fitBand()
				end
				self._janitor:Add(Players.LocalPlayer:GetAttributeChangedSignal(c.Attribute):Connect(update))
				update()
			end
		end
	end

	-- the Shop's red count: coin upgrades you can afford right now (not maxed)
	local function shopBadge()
		local ok, levels = pcall(Upgrades.Levels, PlayerData)
		local coins = PlayerData.Currencies.Won.Get() or 0
		local n = 0
		if ok then
			for _, up in Upgrades.LIST do
				local cost = Upgrades.Cost(up.Key, levels[up.Key] or 0)
				if cost and cost <= coins then
					n += 1
				end
			end
		end
		self:SetShopBadge(n)
	end
	self._janitor:Add(PlayerData.Currencies.Won.Observe(shopBadge))
	self._janitor:Add(PlayerData.Inventory.ShopUpgrades.Observe(shopBadge))
end

-- [[ Roll tickets: the coins wallet ]]

-- The coins card always shows its wallet tab (Coins.WalletTab, SeasonController/Build.WalletTab):
-- each wallet currency's icon + count (Constants/Currencies.Wallet: roll tickets; 0 too, "99+"
-- past 99). Tapping it opens the Wallet card under it (a row each, hidden at 0);
-- with nothing to use the tab just shakes. Tap a row to use it (WALLET_USE). Claiming one never
-- opens anything.
-- The card (and its shadow) is as tall as the rows showing; its top edge stays put.
local WALLET_USE = {
	Tickets = { "Albums", { Page = "Shop" } }, -- a ticket opens a pack
}

-- a wallet count as shown: "99+" past 99 (the tab has room for two digits each)
local function capped(n: number): string
	return if n > 99 then "99+" else tostring(n)
end

function HUDController._bindExtras(self: Self)
	local topLeft = self._hud.TopLeft
	-- (the v3 HUD has no coins card, so no wallet: tickets show in Packs and the Shop)
	if not topLeft:FindFirstChild("Coins") then
		return
	end
	local tab = topLeft.Coins:FindFirstChild("WalletTab")
	local wallet = topLeft:FindFirstChild("Wallet")
	if not tab or not wallet then
		return
	end
	local shadow = topLeft:FindFirstChild("WalletShadow")
	local sink = topLeft:FindFirstChild("WalletSink")
	local open = false
	local shown: { [string]: number } = {}
	-- height = padding + header + one row per currency showing (from the Studio layout)
	local list = wallet:FindFirstChildOfClass("UIListLayout")
	local padding = wallet:FindFirstChildOfClass("UIPadding")
	local header = wallet:FindFirstChild("Header")
	local gap = if list then list.Padding.Offset else 4
	local function fit(rows: { GuiObject })
		local h = (if padding then padding.PaddingTop.Offset + padding.PaddingBottom.Offset else 0)
			+ (if header then header.Size.Y.Offset else 0)
		for _, row in rows do
			h += gap + row.Size.Y.Offset
		end
		-- keep the top edge where it is (Juice.Pop may have centred the anchor)
		local top = wallet.Position.Y.Offset - wallet.AnchorPoint.Y * wallet.Size.Y.Offset
		wallet.Size = UDim2.new(wallet.Size.X.Scale, wallet.Size.X.Offset, 0, h)
		wallet.Position = UDim2.new(wallet.Position.X.Scale, wallet.Position.X.Offset, wallet.Position.Y.Scale, top + wallet.AnchorPoint.Y * h)
		if shadow then
			shadow.Size = UDim2.new(shadow.Size.X.Scale, shadow.Size.X.Offset, 0, h)
		end
	end
	local function paint()
		local total = 0
		local rows = {}
		for _, currency in Currencies.Wallet do
			local key = currency.Id
			local n = Currencies.Count(LOCAL_PLAYER, key)
			local row = wallet:FindFirstChild(key)
			if not row then
				continue -- not built yet (SeasonController/Build.HUDExtras)
			end
			row.Visible = n > 0
			row.Count.Text = tostring(n) -- (exact here: the open wallet has the room)
			local chip = tab:FindFirstChild(key)
			if chip then
				chip.Count.Text = capped(n)
			end
			if n > 0 then
				table.insert(rows, row)
			end
			total += n
			if shown[key] and n > shown[key] then
				Juice.Pop(tab, 0.25) -- a new one landed
			end
			shown[key] = n
		end
		if total == 0 then
			open = false
		end
		fit(rows)
		tab.Visible = true
		local count = tab:FindFirstChild("Count") -- (the old "+n" tab, before Build.WalletTab)
		if count then
			count.Text = `+{total}`
		end
		tab.Chevron.Rotation = if open then 180 else 0
		wallet.Visible = open
		if shadow then
			shadow.Visible = open
		end
		if sink then
			sink.Visible = open -- swallows taps so the buttons under the wallet can't be pressed
		end
	end
	local function setOpen(on: boolean)
		open = on
		paint()
		if on then
			Juice.Pop(wallet, 0.08)
		end
	end
	paint()
	for _, currency in Currencies.Wallet do
		self._janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(currency.Attribute):Connect(paint))
		local row = wallet:FindFirstChild(currency.Id)
		local use = WALLET_USE[currency.Id]
		if row and use then
			self._janitor:Add(row.Activated:Connect(function()
				setOpen(false)
				self:_open(use[1], use[2])
			end))
		end
	end
	self._janitor:Add(tab.Activated:Connect(function()
		local total = 0
		for _, currency in Currencies.Wallet do
			total += Currencies.Count(LOCAL_PLAYER, currency.Id)
		end
		if total == 0 then
			Juice.Shake(tab, 0.6) -- nothing to use yet
			return
		end
		setOpen(not open)
	end))
	self._closeWallet = function()
		if open then
			setOpen(false)
		end
	end
end

-- [[ Buttons ]]

function HUDController._open(self: Self, name: string, ...: any)
	-- the HUD is already on its way out (a screen like Queue is opening, e.g. you just stepped
	-- on a stage): a click now would queue up behind it and replace it, leaving you on the
	-- stage with only the HUD once that screen is closed
	if self._interface.Mode ~= "Gameplay" then
		return
	end
	if self._interface:GetController(name) then
		if self._nudges then
			self._nudges:Opened(name)
		end
		self._interface:Open(name, ...)
	else
		warn(`HUD: "{name}" screen has no controller yet`)
	end
end

-- While you wait (design board "123"): what your pins are making (COLLECT), then the top three
-- things worth doing (Modules/UI/WaitList), each button going straight there. "hide" folds it
-- into a chip ("3 THINGS TO DO · pins 58% full"); it opens again by itself when something new
-- is ready (once per thing). Not in fan rooms or on a stage. Repainted every 2 seconds.
-- It sits in the left stack (TopLeft), under Daily Rewards; folded, the chip is Daily Rewards'
-- size in the next slot. The panel is as tall as the rows it shows, and drops rows so it ends
-- above the bottom of the screen (a phone) and any running boost potion (BottomLeft.Boosts);
-- with no room even for the pins part, the chip shows instead.
local WAIT_ROW = 48 -- design px a row adds to the panel (BuildWait)
local WAIT_BASE = 94 -- the panel's height with no rows past the first's start (title + pins + padding)
function HUDController._bindWait(self: Self)
	local buttons = self._hud:FindFirstChild("TopLeft")
	local panel = buttons and buttons:FindFirstChild("Wait")
	if not panel then
		return
	end
	local chip = buttons.WaitChip
	local boosts = self._hud:FindFirstChild("BottomLeft") and self._hud.BottomLeft:FindFirstChild("Boosts")

	-- how many rows fit above the screen's bottom and any running potions (0-3; -1 when not
	-- even the pins part fits, and the chip shows in its place)
	local gui = self._hud:FindFirstAncestorWhichIsA("LayerCollector")
	local function maxRows(): number
		-- (a ScreenGui's AbsolutePosition isn't 0 under the topbar inset, so its bottom is both)
		local bottom = if gui then (gui :: any).AbsolutePosition.Y + (gui :: any).AbsoluteSize.Y else math.huge
		for _, potion in if boosts then boosts:GetChildren() else {} do
			if potion:IsA("GuiButton") and potion.Visible then
				bottom = math.min(bottom, boosts.AbsolutePosition.Y)
				break
			end
		end
		-- the panel's real scale (the HUD's UIScale and AutoScale together)
		local s = panel.AbsoluteSize.X / math.max(panel.Size.X.Offset, 1)
		if s <= 0 then
			return 3
		end
		local room = (bottom - panel.AbsolutePosition.Y) / s - 12
		if room < WAIT_BASE - 4 then
			return -1
		end
		return math.clamp(math.floor((room - WAIT_BASE) / WAIT_ROW), 0, 3)
	end
	local folded = false
	local seen: { [string]: boolean } = {}
	local items = {}
	local ScheduleRemote = Bridgenet.ReferenceBridge("ScheduleRemote")
	ButtonScale.Apply(panel.Pins.Collect)
	ButtonScale.Apply(chip)
	for i = 1, 3 do
		ButtonScale.Apply(panel[`Item{i}`].Go)
	end

	local function paint()
		local away = LOCAL_PLAYER:GetAttribute("InRoom") ~= nil or LOCAL_PLAYER:GetAttribute("Stage") ~= nil or LOCAL_PLAYER:GetAttribute("InDuel") ~= nil
		local rate, waiting, fill = WaitList.Pins()
		items = WaitList.Items({ Rewards = self._rewardsEarned or 0 })
		-- something new while folded: open again (once per thing)
		local fresh = false
		for _, it in items do
			if not it.Always and not seen[it.Key] then
				seen[it.Key] = true
				fresh = true
			end
		end
		if fresh and folded then
			folded = false
		end
		local fit = maxRows()
		local squeezed = fit < 0 -- no room for the panel: the chip stands in
		panel.Visible = not away and not folded and not squeezed
		buttons.WaitShadow.Visible = panel.Visible
		chip.Visible = not away and (folded or squeezed)
		buttons.WaitChipShadow.Visible = chip.Visible
		local pins = panel.Pins
		pins.Rate.Text = if rate > 0 then `Pins: {ShopCatalog.Format(math.floor(rate))} an hour` else "Pin cards to earn coins"
		pins.Bar.Fill.Size = UDim2.fromScale(math.max(fill, 0.02), 1)
		pins.Collect.Text = if waiting >= 1 then `+{ShopCatalog.Format(waiting)}` else "PINS"
		pins.Collect.BackgroundColor3 = if waiting >= 1 then Color3.fromHex("A7E9B8") else Color3.fromHex("FFFFFF")
		local shown = 0
		for i = 1, 3 do
			local row = panel[`Item{i}`]
			local it = if i <= fit then items[i] else nil
			row.Visible = it ~= nil
			shown += if it then 1 else 0
			if it then
				row.IconBox.BackgroundColor3 = Color3.fromHex(it.Colour)
				row.IconBox.Icon.Image = it.Icon or ""
				row.Title.Text = if it.Chip then `{it.Title} <font color="#FF5A4E">· {it.Chip}</font>` else it.Title
				row.Sub.Text = it.Sub or ""
				row.Go.Text = it.Button
			end
		end
		local height = if shown > 0 then WAIT_BASE + WAIT_ROW * shown else WAIT_BASE - 4
		panel.Size = UDim2.fromOffset(panel.Size.X.Offset, height)
		buttons.WaitShadow.Size = panel.Size
		local count = 0
		for _, it in items do
			count += if it.Always then 0 else 1
		end
		chip.Count.Text = tostring(count)
		chip.Count.Visible = count > 0
		chip.Label.Text = if count == 1 then "THING TO DO" elseif count == 0 then "WHILE YOU WAIT" else "THINGS TO DO"
		chip.Sub.Text = `pins {math.floor(fill * 100)}% full`
	end

	self._janitor:Add(panel.Hide.Activated:Connect(function()
		Sounds.Play("Click")
		folded = true
		paint()
	end))
	self._janitor:Add(chip.Activated:Connect(function()
		Sounds.Play("Click")
		folded = false
		paint()
	end))
	self._janitor:Add(panel.Pins.Collect.Activated:Connect(function()
		local _, waiting = WaitList.Pins()
		if waiting >= 1 then
			Sounds.Play("Coins")
			BinderRemote:Fire({ Action = "Collect" })
		else
			self:_open("Binder")
		end
	end))
	for i = 1, 3 do
		self._janitor:Add(panel[`Item{i}`].Go.Activated:Connect(function()
			local it = items[i]
			if not it then
				return
			end
			if it.Collect == "Schedules" then
				ScheduleRemote:Fire({ Action = "CollectAll" })
			elseif it.Open then
				Sounds.Play("Click")
				self:_open(table.unpack(it.Open))
			end
		end))
	end
	for _, attribute in { "InRoom", "Stage", "InDuel" } do
		self._janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(attribute):Connect(paint))
	end
	local ticker = task.spawn(function()
		while true do
			pcall(paint)
			task.wait(2)
		end
	end)
	self._janitor:Add(function()
		task.cancel(ticker)
	end)
end

-- the season card under the coins card: season name, how much of it has gone, days left; opens
-- Events › Ranked Season (never the old Season screen). It shows no rank on purpose.
function HUDController._bindSeason(self: Self)
	local card = self._hud.TopLeft:FindFirstChild("Season")
	if not card then
		return
	end
	-- seasons off: no card, so the Season screen can't be opened
	local shadow = self._hud.TopLeft:FindFirstChild("SeasonShadow")
	card.Visible = SeasonConstants.ENABLED
	if shadow then
		shadow.Visible = SeasonConstants.ENABLED
	end
	if not SeasonConstants.ENABLED then
		return
	end
	local function paint()
		local season = SeasonConstants.Current()
		local now = os.time()
		if season.Ends <= 0 then
			card.SeasonName.Text = "PRE-SEASON"
			card.Bar.Fill.Size = UDim2.fromScale(0, 1)
			card.Days.Text = "Season 1 soon"
			return
		end
		local span = math.max(1, season.Ends - season.Starts)
		local days = math.max(0, math.ceil((season.Ends - now) / 86400))
		card.SeasonName.Text = `SEASON {string.gsub(season.Badge, "%D", "")}`
		card.Bar.Fill.Size = UDim2.fromScale(math.clamp((now - season.Starts) / span, 0, 1), 1)
		card.Days.Text = if days == 1 then "1 day left" else `{days} days left`
	end
	paint()
	local ticker = task.spawn(function()
		while true do
			task.wait(60)
			paint()
		end
	end)
	self._janitor:Add(function()
		task.cancel(ticker)
	end, true)
	self._janitor:Add(card.Activated:Connect(function()
		self:_open("Events", "Ranked") -- (the old Season screen is retired: Events › Ranked Season)
	end))
end

-- the event button under the season card (in its slot while seasons are off), for whichever
-- Roblox event Configs points at (Constants/EventConstants, Modules/EventRsvp). Before the
-- event: white, the event's icon and title, "in 14d" + NEW, and a tap opens Roblox's sign-up. Once the
-- player is going it hides. While live it shows only if EventConstants.EVENTS[id].Live says
-- what to open (pale blue, yellow tile). Hidden when there's no event or it's over.
-- The Events tile (right column, between Profile and Gifts): shown while an in-game event is
-- live (Constants/LiveEvents, the "LiveEvent" attribute), opens the Events screen
-- (EventsController); its red count is the missions ready to claim. Its icon is the general
-- event calendar (EventConstants.ICON), whatever the event. With no event it hides and
-- Gifts moves up into its place.
function HUDController._bindEvents(self: Self)
	local buttons = self._hud.Buttons
	local tile = buttons:FindFirstChild("Events")
	if not tile then
		return
	end
	local shadow = buttons:FindFirstChild("EventsShadow")
	local gifts, giftsShadow = buttons:FindFirstChild("Gifts"), buttons:FindFirstChild("GiftsShadow")
	local giftsAt = gifts and gifts.Position
	local giftsShadowAt = giftsShadow and giftsShadow.Position
	local count = tile:FindFirstChild("Count")
	local function ready(event): number
		local ok, n = pcall(function()
			local ev = PlayerData.Events
			if ev.Id.Get() ~= event.Id then
				return 0
			end
			local today = ev.Day.Get() == LiveEvents.Day(workspace:GetServerTimeNow())
			local daily, total = ev.Daily.Get() or {}, ev.Total.Get() or {}
			local cards = PlayerData.Inventory.Cards.Get() or {}
			local dailyClaimed, claimed = {}, {}
			for _, id in ev.DailyClaimed.Get() or {} do
				dailyClaimed[id] = true
			end
			for _, id in ev.Claimed.Get() or {} do
				claimed[id] = true
			end
			local n = 0
			if today then
				for _, m in event.Daily do
					if not dailyClaimed[m.Id] and (daily[m.Stat] or 0) >= m.Goal then
						n += 1
					end
				end
			end
			for _, m in event.Missions do
				local have, goal = LiveEvents.Progress(event, m, total, cards)
				if not claimed[m.Id] and have >= goal then
					n += 1
				end
			end
			return n
		end)
		return if ok then n else 0
	end
	local function paint()
		local id = ReplicatedStorage:GetAttribute("LiveEvent")
		local event = if type(id) == "string" and id ~= "" then LiveEvents.Get(id) else nil
		-- always shown: with no event live the screen shows what's coming (EventsController)
		tile.Visible = true
		if shadow then
			shadow.Visible = true
		end
		if gifts and giftsAt then
			gifts.Position = giftsAt
		end
		if giftsShadow and giftsShadowAt then
			giftsShadow.Position = giftsShadowAt
		end
		if count then
			local n = if event then ready(event) else 0
			count.Text = tostring(n)
			count.Visible = n > 0
		end
	end
	paint()
	self._janitor:Add(ReplicatedStorage:GetAttributeChangedSignal("LiveEvent"):Connect(paint))
	for _, key in { "Id", "Day", "Daily", "Total", "DailyClaimed", "Claimed" } do
		local ok, conn = pcall(function()
			return PlayerData.Events[key].Observe(function()
				task.defer(paint)
			end)
		end)
		if ok and conn then
			self._janitor:Add(conn)
		end
	end
	-- (the set mission counts your cards)
	local okCards, cardsConn = pcall(function()
		return PlayerData.Inventory.Cards.Observe(function()
			task.defer(paint)
		end)
	end)
	if okCards and cardsConn then
		self._janitor:Add(cardsConn)
	end
	self._janitor:Add(tile.Activated:Connect(function()
		self:_open("Events")
	end))
end

function HUDController._bindEvent(self: Self)
	local topLeft = self._hud.TopLeft
	-- (top right in the K-POPPED! layout, under your bias)
	local group = if self._hud.Buttons:FindFirstChild("Event") then self._hud.Buttons else topLeft
	local card = group:FindFirstChild("Event")
	if not card then
		return
	end
	local shadow = group:FindFirstChild("EventShadow")
	if not SeasonConstants.ENABLED and group == topLeft then
		local season, seasonShadow = topLeft:FindFirstChild("Season"), topLeft:FindFirstChild("SeasonShadow")
		if season then
			card.Position = season.Position
		end
		if shadow and seasonShadow then
			shadow.Position = seasonShadow.Position
		end
	end
	local WHITE = card.BackgroundColor3
	local TILE = card.Tile.BackgroundColor3
	local SUB = card.Sub.TextColor3
	local LIVE_BG, LIVE_TILE, INK = Color3.fromHex("DCEFF9"), Color3.fromHex("FFE07A"), Color3.fromHex("1E1B2E")
	local info: EventRsvp.Info? = nil

	local function show(on: boolean)
		card.Visible = on
		if shadow then
			shadow.Visible = on
		end
	end
	-- the in-game event that's live (Constants/LiveEvents, Engine/EventService): the button opens
	-- the Events screen, whatever Roblox's event says
	local function liveEvent()
		local id = ReplicatedStorage:GetAttribute("LiveEvent")
		return if type(id) == "string" and id ~= "" then LiveEvents.Get(id) else nil
	end
	local function paint()
		local phase = info and EventRsvp.Phase(info)
		local live = liveEvent()
		if info then
			card.Tile.Icon.Image = info.Icon
		elseif live then
			card.Tile.Icon.Image = live.Currency.Icon
		end
		if live then
			show(true)
			card.BackgroundColor3 = LIVE_BG
			card.Tile.BackgroundColor3 = LIVE_TILE
			card.Title.Text = live.Name
			card.Sub.Text = "Open"
			card.Sub.TextColor3 = INK
			card.New.Visible = false
		elseif info and phase == "Before" and not info.Going then
			show(true)
			card.BackgroundColor3 = WHITE
			card.Tile.BackgroundColor3 = TILE
			card.Title.Text = info.Title
			card.Sub.Text = `in {EventRsvp.Countdown(info)}`
			card.Sub.TextColor3 = SUB
			card.New.Visible = true
		elseif info and phase == "Live" and info.Live then
			show(true)
			card.BackgroundColor3 = LIVE_BG
			card.Tile.BackgroundColor3 = LIVE_TILE
			card.Title.Text = info.Live.Name
			card.Sub.Text = "Open"
			card.Sub.TextColor3 = INK
			card.New.Visible = false
		else
			show(false)
		end
	end
	-- Roblox's answer can take a moment: hidden until it's in
	local function refresh()
		info = EventRsvp.Info()
		paint()
	end
	show(false)
	task.spawn(refresh)
	self._janitor:Add(EventRsvp.Changed:Connect(function()
		task.spawn(refresh)
	end))
	local ticker = task.spawn(function()
		while true do
			task.wait(60)
			paint()
		end
	end)
	self._janitor:Add(function()
		task.cancel(ticker)
	end, true)
	self._janitor:Add(ReplicatedStorage:GetAttributeChangedSignal("LiveEvent"):Connect(paint))
	self._janitor:Add(card.Activated:Connect(function()
		if liveEvent() then
			self:_open("Events")
			return
		end
		if not info then
			return
		end
		local phase = EventRsvp.Phase(info)
		if phase == "Live" and info.Live then
			self:_open(info.Live.Opens)
		elseif phase == "Before" then
			task.spawn(EventRsvp.Prompt)
		end
	end))
end

function HUDController._bindButtons(self: Self)
	local hud = self._hud
	local menu = hud.Menu

	-- PLAY (was Quick Play): the mode picker (PlayController)
	self._janitor:Add(menu.QuickPlay.Activated:Connect(function()
		self:_open("Play")
	end))

	for tile, target in TILE_TARGETS do
		self._janitor:Add(hud.TopLeft[tile].Activated:Connect(function()
			self:_open(target)
		end))
	end
	-- Gifts: the inbox (GiftsController); the red count is how many are waiting to be claimed
	local gifts = hud.Buttons:FindFirstChild("Gifts")
	if gifts then
		self._janitor:Add(gifts.Activated:Connect(function()
			self:_open("Gifts")
		end))
		local count = gifts:FindFirstChild("Count")
		if count then
			self._janitor:Add(PlayerData.Inventory.Gifts.Observe(function(map)
				local n = 0
				for _ in (if type(map) == "table" then map else {}) do
					n += 1
				end
				local was = count.Visible
				count.Visible = n > 0
				count.Text = if n > 9 then "9+" else tostring(n)
				if n > 0 and not was then
					Juice.Pop(count, 0.3)
				end
			end))
		end
	end
	self._janitor:Add(menu.Coins.Activated:Connect(function()
		self:_open("Shop", "Coins")
	end))
	local profile = hud.Buttons:FindFirstChild("Profile")
	if profile then
		self._janitor:Add(profile.Activated:Connect(function()
			self:_open("Profile")
		end))
	end
	self._janitor:Add(hud.Buttons.News.Activated:Connect(function()
		self:_open("News")
	end))
	self._janitor:Add(hud.Buttons.Settings.Activated:Connect(function()
		self:_open("Settings")
	end))
end

-- [[ K-POPPED!: the Binder card, your bias, the Packs / Binder badges, the card button ]]
-- (HUDController/BuildKPopped made them; a HUD without them is skipped)

local function rate(n: number): string
	return if n % 1 == 0 or n >= 100 then ShopCatalog.Format(math.floor(n)) else string.format("%.1f", n) -- (a decimal only on small rates)
end

function HUDController._bindKPopped(self: Self)
	local hud = self._hud
	-- (v3: the Binder card and bias are off the HUD; the Binder tile shows the coins waiting)
	local card = nil :: any
	local biasButton = hud.Buttons:FindFirstChild("Bias")
	local tiles = hud.TopLeft
	local packs, binderTile = tiles:FindFirstChild("Packs"), tiles:FindFirstChild("Binder")
	local collecting = false

	local function cards(): { [string]: number }
		return PlayerData.Inventory.Cards.Get() or {}
	end
	local function waiting(): (number, number)
		local lv = Upgrades.Levels(PlayerData)
		local r = Albums.Rate(cards(), PlayerData.Inventory.Bias.Get(), PlayerData.Inventory.Pins.Get(), Albums.Boost(PlayerData.GamePasses, lv), lv)
		local coins = Albums.Waiting(PlayerData.Rewards.BinderBank.Get() or 0, PlayerData.Rewards.BinderAt.Get() or os.time(), r, os.time(), nil, lv)
		return coins, r
	end

	-- the Binder card: coins waiting, the rate from your pins, the pins as tiny cards
	local function fillBinder()
		if not card then
			return
		end
		local coins, r = waiting()
		card.Label.Text = `BINDER · {rate(r)}/HR`
		card.Amount.Text = `+{ShopCatalog.Format(coins)}`
		card.Collect.BackgroundColor3 = if coins >= 1 then Color3.fromHex("FFE07A") else Color3.fromHex("E9E2CF")
	end
	local function fillPins()
		if not card then
			return
		end
		local owned = cards()
		local list = Albums.Pins(PlayerData.Inventory.Pins.Get())
		local slots = Albums.PinSlots(Upgrades.Levels(PlayerData))
		for i = 1, AlbumConstants.PIN_SLOTS_MAX do
			local slot = card.Pins:FindFirstChild("Pin" .. i)
			if not slot then
				continue
			end
			local id = list[i]
			local info = if i <= slots and id and (owned[id] or 0) > 0 then Albums.Card(id) else nil
			slot.Art.Visible = info ~= nil
			slot.Empty.Visible = info == nil
			CardDecor.PaintMini(slot, if info then id else nil) -- the rarity's frame
			if info then
				slot.Art.Image = info.Member.Art or ""
				slot.Art.BackgroundColor3 = Color3.fromHex(info.Album.Colour or "FFD2E5")
				slot.UIStroke.Transparency = 0
			else
				slot.Empty.Mark.Text = if i > slots then "" else "+"
				slot.UIStroke.Transparency = if i > slots then 0.7 else 0.35
			end
		end
	end
	-- your bias: their card art from your best owned card of them (else the newest album's)
	local function fillBias()
		if not biasButton then
			return
		end
		local artist, memberKey = Albums.BiasParts(PlayerData.Inventory.Bias.Get())
		local albums = artist and Albums.PullAlbums(artist) or {}
		local member, art = nil, ""
		for i = #albums, 1, -1 do
			local m = Albums.Member(albums[i], memberKey :: string)
			if m then
				member = member or m
				if art == "" and (m.Art or "") ~= "" then
					art = m.Art
				end
			end
		end
		if member then
			biasButton.Label.Text = "MY BIAS"
			biasButton.Member.Text = `{string.upper(member.Person or member.Name)} <font color="#FF5A4E">♥</font>`
			biasButton.Group.Text = artist
			biasButton.Bonus.Visible = true
			biasButton.Bonus.Text = `{AlbumConstants.BIAS_PULL_WEIGHT}× PULLS · {AlbumConstants.BIAS_EARN}× COINS`
		else
			biasButton.Label.Text = "NO BIAS YET"
			biasButton.Member.Text = "PICK ONE"
			biasButton.Group.Text = "Their cards come 2× as often"
			biasButton.Bonus.Visible = false
		end
		biasButton.Card.Art.Image = art
	end
	-- every pack you can open right now: free packs ready, pack tickets, gen packs and the live
	-- event's packs (and the free packs alone, for the nudge)
	local function openable(): (number, number)
		local free = Albums.FreePacks(PlayerData.Inventory.FreePacks.Get() or 0, PlayerData.Inventory.FreePackAt.Get() or 0, os.time(), Upgrades.Levels(PlayerData))
		local n = free + Currencies.Count(LOCAL_PLAYER, "Tickets") + Currencies.Count(LOCAL_PLAYER, "GenPacks")
		if ReplicatedStorage:GetAttribute("LiveEvent") then
			n += Currencies.Count(LOCAL_PLAYER, "EventPacks")
		end
		return n, free
	end
	-- the badges: every pack you can open right now on Packs (the red count), coins waiting on
	-- the Binder ("+412"). (The OPEN PACK card button beside PLAY is gone: PLAY is the whole bar.)
	local function fillBadges()
		if packs and packs:FindFirstChild("Count") then
			local n, free = openable()
			if self._nudges then
				local lv = Upgrades.Levels(PlayerData)
				self._nudges:FreePacks(free, Upgrades.StashCap(lv))
			end
			packs.Count.Visible = n > 0
			packs.Count.Text = if n > 9 then "9+" else tostring(n)
		end
		if binderTile and binderTile:FindFirstChild("Waiting") then
			local coins = waiting()
			binderTile.Waiting.Visible = coins >= 1
			binderTile.Waiting.Text = `+{ShopCatalog.Format(coins)}`
		end
	end

	local function all()
		fillBinder()
		fillPins()
		fillBias()
		fillBadges()
	end
	for _, field in { PlayerData.Inventory.Cards, PlayerData.Inventory.Pins, PlayerData.Inventory.Bias, PlayerData.Inventory.FreePacks, PlayerData.Rewards.BinderAt } do
		self._janitor:Add(field.Observe(all))
	end
	-- (unopened packs are attributes the server mirrors: Constants/Currencies)
	for _, id in { "Tickets", "GenPacks", "EventPacks" } do
		self._janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(Currencies.Get(id).Attribute):Connect(fillBadges))
	end
	self._janitor:Add(ReplicatedStorage:GetAttributeChangedSignal("LiveEvent"):Connect(fillBadges))
	-- the coins waiting tick up; the free-pack clock refills
	local ticker = task.spawn(function()
		while true do
			task.wait(1)
			fillBinder()
			fillBadges()
		end
	end)
	self._janitor:Add(function()
		task.cancel(ticker)
	end, true)

	if card then
		self._janitor:Add(card.Activated:Connect(function()
			self:_open("Binder")
		end))
		self._janitor:Add(card.Collect.Activated:Connect(function()
			if collecting then
				return
			end
			if (waiting()) < 1 then
				Sounds.Play("Wrong")
				Juice.Shake(card.Collect)
				self:Toast(if #Albums.Pins(PlayerData.Inventory.Pins.Get()) == 0 then "Pin cards in your binder to earn coins" else "Nothing to collect yet")
				return
			end
			collecting = true
			Sounds.Play("Click")
			BinderRemote:Fire({ Action = "Collect" })
		end))
	end
	if biasButton then
		self._janitor:Add(biasButton.Activated:Connect(function()
			self:_open("Albums", { Page = "Bias" })
		end))
	end
	self._janitor:Add(BinderRemote:Connect(function(packet)
		if type(packet) ~= "table" or packet.Message ~= "Binder" then
			return
		end
		if packet.Action == "Collect" and collecting then
			collecting = false
			if packet.Ok then
				Sounds.Play("Coins")
				if card then
					Juice.Pop(card, 0.1)
				end
			end
			fillBinder()
			fillBadges()
		elseif packet.Action == "SetBonus" and self.State == "Active" and type(packet.Albums) == "table" then
			local album = Albums.Get(packet.Albums[1])
			self:Toast(`{album and album.Name or "Album"} complete! +{ShopCatalog.Format(packet.Coins or 0)} coins`)
		elseif packet.Action == "AutoPin" and type(packet.Added) == "table" and packet.Added[1] then
			-- the server filled or upgraded your pins (Settings.AutoPin, Engine/BinderService)
			local text
			if #packet.Added == 1 then
				local info = Albums.Card(packet.Added[1])
				local lv = Upgrades.Levels(PlayerData)
				local earn = Albums.EarnPerHour(packet.Added[1], cards()[packet.Added[1]] or 0, PlayerData.Inventory.Bias.Get(), cards()) * Albums.Boost(PlayerData.GamePasses, lv)
				text = `Auto-pinned {info and info.Member.Name or "a card"}: +{rate(earn)} coins an hour`
			else
				local _, r = waiting()
				text = `Auto-pinned your {#packet.Added} best cards: {rate(r)} coins an hour`
			end
			self._pinToast = text -- (shown once the lobby is back, if a screen's open now)
			if self.State == "Active" then
				Notify.Toast(text, { Kind = "Notify" })
				self._pinToast = nil
			end
		elseif packet.Action == "Badge" and type(packet.Badges) == "table" and packet.Badges[1] then
			-- group badge rungs reached (Engine/LadderService), best first
			local best = packet.Badges[1]
			local label = Ladders.LongLabel(best.Ladder, best.Artist, best.Rung)
			local more = #packet.Badges - 1
			local text = `New badge: {label}!`
			if more > 0 then
				text ..= ` (+{more} more)`
			end
			if (packet.Coins or 0) > 0 then
				text ..= ` +{ShopCatalog.Format(packet.Coins)} coins`
			end
			self._badgeToast = text -- (shown once the lobby is back, if a screen's open now)
			if self.State == "Active" then
				Notify.Toast(text, { Kind = "Notify" })
				self._badgeToast = nil
			end
		end
	end), "Disconnect")
	all()

	-- achievements (design board "105c"): the Binder tile's count of ones ready to claim, and a
	-- toast when one becomes ready (not for the ones already waiting when you join)
	local seen: { [string]: boolean }? = nil
	local queued = false
	local started = os.clock() -- (data still landing for the first seconds: nothing toasts)
	local function fillClaim()
		local ok, ctx = pcall(Achievements.Context, PlayerData)
		if not ok then
			return
		end
		local ready = Achievements.Claimable(ctx)
		if binderTile and binderTile:FindFirstChild("Claim") then
			binderTile.Claim.Visible = #ready > 0
			binderTile.Claim.Text = if #ready > 9 then "9+" else tostring(#ready)
		end
		local fresh = {}
		for _, id in ready do
			if seen and not seen[id] and os.clock() - started > 10 then
				table.insert(fresh, id)
			end
		end
		seen = {}
		for _, id in ready do
			(seen :: any)[id] = true
		end
		if #fresh > 0 then
			local id = fresh[1]
			local def = Achievements.Get(id)
			local name = if def and string.sub(id, 1, 2) == "T:" then Achievements.TierName(def, Achievements.TrackState(def, ctx).Tier) elseif def then def.Name else "Achievement"
			local text = `Achievement unlocked: {name}!` .. (if #fresh > 1 then ` (+{#fresh - 1} more)` else "") .. " Claim it in your Binder"
			self._badgeToast = text -- (shown once the lobby is back, if a screen's open now)
			if self.State == "Active" then
				Notify.Toast(text, { Kind = "Notify" })
				self._badgeToast = nil
			end
		end
	end
	local function claimChanged()
		if queued then
			return
		end
		queued = true
		task.delay(1, function()
			queued = false
			fillClaim()
		end)
	end
	for _, field in { PlayerData.Inventory.Cards, PlayerData.Inventory.Mastery, PlayerData.Inventory.AchieveTiers, PlayerData.Inventory.Achieved, PlayerData.Statistics.Wins, PlayerData.Statistics.CorrectAnswers, PlayerData.Statistics.PacksOpened, PlayerData.Statistics.BinderCollected, PlayerData.Player.XP, PlayerData.DailySong.Wins, PlayerData.Inventory.MarketSold } do
		self._janitor:Add(field.Observe(claimChanged))
	end
end

-- [[ Static content ]]

function HUDController._applyStatic(self: Self)
	local hud = self._hud

	hud.TopLeft.Shop.Sale.Visible = HUDConstants.SHOP_SALE
	self:SetRewardsBadge(self._rewardsBadge or 0)
	self:SetDailyBadge(self._dailyReady or false)
	self:SetMarketBadge(self._marketBadge or 0)
	self:SetShopBadge(self._shopBadge or 0)
end

-- Number of unclaimed rewards on the Quests tile (the daily login has its own, SetDailyBadge);
-- 0 hides the badge. `earned`: how many of them are level rewards / quests (the Rewards nudge
-- waits for one of those).
function HUDController.SetRewardsBadge(self: Self, count: number, earned: number?)
	-- RewardsController can call this before the HUD has initialised: keep it for then
	self._rewardsBadge = count
	if earned ~= nil then
		self._rewardsEarned = earned
	end
	if self._nudges and self._rewardsEarned then
		self._nudges:RewardsEarned(self._rewardsEarned)
	end
	if not self._hud then
		return
	end
	local badge = self._hud.TopLeft.Quests.Count
	local n = math.max(0, count - (if self._dailyReady then 1 else 0))
	badge.Visible = n > 0
	badge.Text = if n > 9 then "9+" else tostring(n)
end

-- Coin upgrades the player can afford: the red count on the Shop button (it covers the SALE
-- tag while it shows)
function HUDController.SetShopBadge(self: Self, count: number)
	self._shopBadge = count
	if not self._hud then
		return
	end
	local shop = self._hud.TopLeft:FindFirstChild("Shop")
	local badge = shop and shop:FindFirstChild("Count")
	if not badge then
		return
	end
	badge.Visible = count > 0
	badge.Text = tostring(count)
	local sale = shop:FindFirstChild("Sale")
	if sale then
		sale.Visible = count == 0 and HUDConstants.SHOP_SALE
	end
end

-- Market sales to collect + listings that ended unseen: the red count on the Market button
-- (MarketController keeps it right). It covers the NEW sticker while it shows.
function HUDController.SetMarketBadge(self: Self, count: number)
	self._marketBadge = count
	if not self._hud then
		return
	end
	local market = self._hud.TopLeft:FindFirstChild("Market")
	local badge = market and market:FindFirstChild("Count")
	if not badge then
		return
	end
	badge.Visible = count > 0
	badge.Text = if count > 9 then "9+" else tostring(count)
	local new = market:FindFirstChild("New")
	if new then
		if count > 0 then
			new:SetAttribute("Hidden", true)
			new.Visible = false
		elseif new:GetAttribute("Hidden") then
			new:SetAttribute("Hidden", nil)
			new.Visible = true
		end
	end
end

-- Today's login reward waiting: the red 1 on Daily Rewards (RewardsController keeps it right).
function HUDController.SetDailyBadge(self: Self, ready: boolean)
	self._dailyReady = ready
	if not self._hud then
		return
	end
	local badge = self._hud.TopLeft.Daily.Count
	badge.Visible = ready
	badge.Text = "1"
	self:SetRewardsBadge(self._rewardsBadge or 0)
end

-- A one-line notification (Modules/UI/Notify), e.g. every stage is busy. opts as Notify.Toast.
-- The background duel search (DuelController passes QueueRemote's packets on):
-- "Searching" (ghost = seconds until a ghost steps in; ranked = a Ranked Duel search), "Busy" (every stage taken, still
-- looking), "Found", "Stopped"
function HUDController.SetSearch(self: Self, state: string, ghost: number?, ranked: boolean?)
	local search = self._search
	if not search then
		return
	end
	if state == "Searching" then
		search:Searching(ghost, ranked)
	elseif state == "Busy" then
		search:Busy()
	elseif state == "Found" then
		search:Found()
	elseif not search._race then -- (a duel's stop leaves a hidden Encore race search alone)
		search:Stopped()
	end
end

-- Global matchmaking (Engine/GlobalQueue, boards "134c"): its packets go to the search pill; a race
-- matched in another server also closes the Encore race search. In a private match server, the
-- pill offers BACK TO THE STREET whenever nothing's on (no stage, race or run).
function HUDController._bindGlobal(self: Self)
	local search = self._search
	self._janitor:Add(GlobalRemote:Connect(function(packet)
		if type(packet) ~= "table" then
			return
		end
		if packet.Kind == "Race" or packet.Kind == "RankedRace" then
			local encore = self._interface:GetController("Encore") :: any
			if encore and encore.GlobalRace then
				encore:GlobalRace(packet.Message)
			end
		end
		search:Global(packet)
	end), "Disconnect")
	local function paint()
		local busy = LOCAL_PLAYER:GetAttribute("Stage") ~= nil
			or LOCAL_PLAYER:GetAttribute("Racing") ~= nil
			or LOCAL_PLAYER:GetAttribute("Rapid") ~= nil
			or LOCAL_PLAYER:GetAttribute("PartyStage") ~= nil
		search:MatchServer(LOCAL_PLAYER:GetAttribute("MatchServer") == true and not busy)
	end
	for _, name in { "MatchServer", "Stage", "Racing", "Rapid", "PartyStage" } do
		self._janitor:Add(LOCAL_PLAYER:GetAttributeChangedSignal(name):Connect(paint))
	end
	-- (and again once the arrival pill's gone)
	self._janitor:Add(task.spawn(function()
		while true do
			task.wait(5)
			paint()
		end
	end))
	paint()
end

-- An Encore race search hidden from its screen (EncoreController): the same pill, with the runners
-- so far and OPEN. state: "Searching" | "Found" | "None" | "Stopped"; opts as Search:Race
function HUDController.SetRaceSearch(self: Self, state: string, opts: any?)
	if self._search then
		self._search:Race(state, opts)
	end
end

function HUDController.Toast(self: Self, message: string, opts: any?)
	Notify.Toast(message, opts)
end

-- [[ Lifecycle ]]

-- Slides the HUD groups in or out. Resting spots come from AutoScale (HomeX/HomeY).
function HUDController._slide(self: Self, show: boolean): any
	local hud = self._hud
	self._slideToken = (self._slideToken or 0) + 1
	local token = self._slideToken
	local last: Tween? = nil

	for name, offset in SLIDE do
		local group = hud:FindFirstChild(name) :: GuiObject?
		if group then
			-- a group AutoScale doesn't pin rests where it was placed in Studio
			if group:GetAttribute("HomeX") == nil then
				group:SetAttribute("HomeX", group.Position.X.Offset)
				group:SetAttribute("HomeY", group.Position.Y.Offset)
			end
			group:SetAttribute("Hidden", not show)
			local home = UDim2.fromOffset(group:GetAttribute("HomeX") or 0, group:GetAttribute("HomeY") or 0)
			local away = home + UDim2.fromOffset(offset.X, offset.Y)
			if show and not hud.Visible then
				group.Position = away
			end
			last = TweenService:Create(group, if show then SLIDE_IN else SLIDE_OUT, { Position = if show then home else away })
			last:Play()
		end
	end

	if show then
		hud.Visible = true
		return Promise.resolve()
	elseif last then
		local tween = last
		return Promise.new(function(resolve)
			tween.Completed:Once(function()
				if self._slideToken == token then
					hud.Visible = false
				end
				resolve()
			end)
		end)
	else
		hud.Visible = false
		return Promise.resolve()
	end
end

-- Controller shortcuts in the lobby (Modules/UI/PadBinds): Y Quick Play, RB Shop, D-pad
-- ← Binder, ↑ Packs, → Daily Rewards, ↓ Quests. A, B and X stay free: A jumps and X is the stage
-- prompt. Bound while the HUD is up.
function HUDController._bindPad(self: Self)
	if self._unpad then
		return
	end
	local menu = self._hud.Menu
	local tiles = self._hud.TopLeft
	local function open(name: string)
		return function()
			self:_open(name)
		end
	end
	self._unpad = PadBinds.Bind("HUD", {
		{ Key = Enum.KeyCode.ButtonY, Chip = menu.QuickPlay, Run = open("Play") },
		{ Key = Enum.KeyCode.ButtonR1, Chip = tiles.Shop, Run = open("Shop") },
		{ Key = Enum.KeyCode.DPadLeft, Chip = tiles.Binder, Run = open("Binder") },
		{ Key = Enum.KeyCode.DPadUp, Chip = tiles.Packs, Run = open("Albums") },
		{ Key = Enum.KeyCode.DPadRight, Chip = tiles.Daily, Run = open("DailyLogin") },
		{ Key = Enum.KeyCode.DPadDown, Chip = tiles.Quests, Run = open("Rewards") },
	})
end

function HUDController.Activate(self: Self)
	self.State = "Active"
	self:_bindPad()
	-- pins the server filled while a screen was up (a pack's pulls): say so now
	local pinned = self._pinToast
	if pinned then
		self._pinToast = nil
		task.delay(1.4, function()
			Notify.Toast(pinned, { Kind = "Notify" })
		end)
	end
	-- a badge reached while a screen was up (a duel's stars): say so now
	local badge = self._badgeToast
	if badge then
		self._badgeToast = nil
		task.delay(0.6, function()
			Notify.Toast(badge, { Kind = "Notify" })
		end)
	end
	return self:_slide(true)
end

-- Resolves once the HUD has finished sliding out.
function HUDController.Deactivate(self: Self)
	self.State = "Inactive"
	if self._unpad then
		self._unpad()
		self._unpad = nil
	end
	if self._closeWallet then
		self._closeWallet() -- a menu opened: the wallet folds away
	end
	return self:_slide(false)
end

function HUDController.Destroy(self: Self)
	self._janitor:Destroy()
	self._interface = nil
	self._hud = nil
end

return HUDController
