--| AlbumsController/Upgrade
-- Card upgrades (Interface.Frames.Albums.Upgrades, built by ./Build Build.Upgrades) from design
-- boards "110c · Upgrades · rolled upgrades + reroll", "110d" (the reroll) and "110b" (melting).
-- Rules are Modules/Library/CardUps, Constants/CardUpConstants; Engine/CardUpService does them.
--   Tabs    All cards (the picked group) / Pinned / Bias (your bias's cards, any group)
--   Groups  every group you own cards in
--   Grid    the cards (a VirtualGrid), with each card's Earn upgrade under it
--   Get     the picked card, its 2 rolled upgrades (tap one to pick it), the reroll odds,
--           REROLL and UPGRADE. A card that hasn't rolled yet: ROLL UPGRADES (free)
--   Points  card points at the top, + opens Melt (spare copies → card points)
--   Roll    the reroll: two reels land on the new kinds
-- Sends AlbumRemote { Action = "CardUp" | "CardReroll" | "CardMelt", ... }; replies come back as
-- { Message = "CardUp", ... } through ../init → Upgrade:OnReply.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local CardUps = require(ReplicatedStorage.Modules.Library.CardUps)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local CardUpConstants = require(ReplicatedStorage.Constants.CardUpConstants)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local VirtualGrid = require(ReplicatedStorage.Modules.UI.VirtualGrid)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)

local AlbumRemote = Bridgenet.ReferenceBridge("AlbumRemote")

local fmt = ShopCatalog.Format
local C = Color3.fromHex
local player = Players.LocalPlayer

-- --------------------------------- Tables --------------------------------- --
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local OFF = C("E3DCCD")
local MELT_ORDER = { "standard", "selca", "store", "luckydraw" }
local REEL_ITEMS = 9
local REEL_LAND = 8 -- the strip's item that lands in the window
local ITEM_H = 52

local Upgrade = {}
Upgrade.__index = Upgrade

-- --------------------------------- Helpers -------------------------------- --

local function cards(): { [string]: number }
	return PlayerData.Inventory.Cards.Get() or {}
end
local function pins(): string?
	return PlayerData.Inventory.Pins.Get()
end
local function ups(): { [string]: string }
	return PlayerData.Inventory.CardUps.Get() or {}
end
local function points(): number
	return PlayerData.Inventory.CardPoints.Get() or 0
end
local function bias(): string?
	return PlayerData.Inventory.Bias.Get()
end

-- Auto-fill in the melt sheet is the trade-in's pass (AlbumConstants.TRADE_PASS)
local function pass(): any
	return ShopCatalog.GetPass(AlbumConstants.TRADE_PASS)
end
local function canAutoFill(): boolean
	local p = pass()
	if not p or (p.GamePassId or 0) <= 0 then
		return true
	end
	local ok, has = pcall(PlayerData.GamePasses.Has, p.Id)
	return ok and has == true
end

local function groupArt(artist: string): string
	for _, album in Albums.PullAlbums(artist) do
		if album.PackArt and album.PackArt ~= "" then
			return album.PackArt
		end
	end
	return ""
end

local function pct(x: number): string
	return `{math.floor(x * 100 + 0.5)}%`
end

-- what a kind does at `level` ("+18%", "+2h", …)
local function effect(kind: string, level: number): string
	if kind == "earn" then
		return `+{pct(CardUpConstants.EARN_STEP * level)}`
	elseif kind == "stamina" then
		return `+{CardUpConstants.STAMINA_HOURS * level}h`
	elseif kind == "luck" then
		return `+{pct(CardUpConstants.LUCK_STEP * level)}`
	end
	return `{pct(CardUpConstants.BUZZ_XP * level)} XP`
end
local WHAT = {
	earn = "coins an hour, this card",
	stamina = "binder time while pinned",
	luck = "luck in its group's packs while pinned",
	buzz = "of collects as XP while pinned",
}

local function owned(): { string }
	local out = {}
	for id, n in cards() do
		if n > 0 and Albums.Card(id) then
			table.insert(out, id)
		end
	end
	return out
end

-- ---------------------------------- Class --------------------------------- --

function Upgrade.new(ctrl: any, page: Frame)
	local self = setmetatable({}, Upgrade)
	self._ctrl = ctrl
	self._page = page
	self._tab = "all"
	self._group = nil :: string?
	self._card = nil :: string?
	self._slot = 1
	self._list = {} :: { string }
	self._rows = {} :: { [string]: GuiButton }
	self._melt = {} :: { [string]: number }
	self._rolling = false
	self._pending = false
	return self
end

function Upgrade:Hook(janitor: any)
	local page = self._page
	local get = page.Get
	ButtonScale.ApplyToDescendants(page.Main.Tabs)
	for _, b in { get.Reroll, get.Upgrade, get.Slot1, get.Slot2, page.Balance.Points.Add, page.Close } do
		ButtonScale.Apply(b)
	end
	ButtonScale.ApplyToDescendants(page.Melt.Panel)
	for _, b in { page.Roll.Nice, page.Roll.Again } do
		ButtonScale.Apply(b)
	end
	for _, tab in page.Main.Tabs:GetChildren() do
		if tab:IsA("GuiButton") then
			janitor:Add(tab.Activated:Connect(function()
				if self._tab ~= tab.Name then
					Sounds.Play("Click")
					self._tab = tab.Name
					self._card = nil
					self:_fill()
				end
			end))
		end
	end
	self._grid = VirtualGrid.new(page.Main.Grid, page.Main.Grid.Template, {
		Make = function(tile)
			ButtonScale.Apply(tile)
			tile.Activated:Connect(function()
				local id = tile:GetAttribute("Card")
				if type(id) == "string" and id ~= self._card then
					Sounds.Play("Click")
					self._card = id
					self._slot = 1
					self._grid:Refresh()
					self:_fillGet()
				end
			end)
		end,
		Fill = function(tile, id, _index)
			self:_paintCell(tile, id)
		end,
	})
	janitor:Add(function()
		self._grid:Destroy()
	end)
	for i = 1, 2 do
		local slot = get[`Slot{i}`]
		janitor:Add(slot.Activated:Connect(function()
			if self._slot ~= i then
				Sounds.Play("Click")
				self._slot = i
				self:_fillGet()
			end
		end))
	end
	janitor:Add(get.Upgrade.Activated:Connect(function()
		self:_upgrade()
	end))
	janitor:Add(get.Reroll.Activated:Connect(function()
		self:_reroll()
	end))
	janitor:Add(page.Balance.Points.Add.Activated:Connect(function()
		Sounds.Play("Click")
		self:_openMelt()
	end))

	-- melt
	local melt = page.Melt
	janitor:Add(melt.Panel.Close.Activated:Connect(function()
		Sounds.Play("Close")
		melt.Visible = false
	end))
	janitor:Add(melt.Scrim.Activated:Connect(function()
		melt.Visible = false
	end))
	for _, key in MELT_ORDER do
		local row = melt.Panel:FindFirstChild(key)
		if row then
			janitor:Add(row.Plus.Activated:Connect(function()
				self:_meltStep(key, 1, row.Plus)
			end))
			janitor:Add(row.Minus.Activated:Connect(function()
				self:_meltStep(key, -1, row.Minus)
			end))
		end
	end
	janitor:Add(melt.Panel.AutoFill.Activated:Connect(function()
		self:_meltAutoFill()
	end))
	janitor:Add(melt.Panel.Go.Activated:Connect(function()
		self:_meltSend()
	end))
	janitor:Add(MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, id, bought)
		local p = pass()
		if bought and who == player and p and id == p.GamePassId and melt.Visible then
			task.delay(1, function()
				self:_fillMelt()
			end)
		end
	end))

	-- roll
	local roll = page.Roll
	janitor:Add(roll.Nice.Activated:Connect(function()
		Sounds.Play("Click")
		roll.Visible = false
	end))
	janitor:Add(roll.Again.Activated:Connect(function()
		roll.Visible = false
		self:_reroll()
	end))

	-- the odds never change: filled once
	for i, kind in CardUpConstants.KINDS do
		local r = get.Odds.Rows:FindFirstChild(`R{i}`)
		if r then
			r.Icon.Image = kind.Icon
			r.Label.Text = `{kind.Name} {pct(kind.Odds)}`
		end
	end

	-- your cards, points and upgrades change: painted again while open
	local function changed()
		if page.Visible and not self._rolling then
			self:_fill()
		end
	end
	janitor:Add(PlayerData.Inventory.CardUps.Observe(changed))
	janitor:Add(PlayerData.Inventory.CardPoints.Observe(function()
		if page.Visible then
			self:_balance()
			self:_fillGet()
			if melt.Visible then
				self:_fillMelt() -- (a melt changes points and spares together)
			end
		end
	end))
	janitor:Add(PlayerData.Inventory.Cards.Observe(function()
		if page.Visible then
			changed()
			if melt.Visible then
				self:_fillMelt()
			end
		end
	end))
end

function Upgrade:_balance()
	self._page.Balance.Points.Amount.Text = fmt(points())
end

-- open the page: on `cardId` if given (its group), else your bias's group, else the biggest
function Upgrade:Open(cardId: string?)
	self._page.Melt.Visible = false
	self._page.Roll.Visible = false
	self._rolling = false
	self._pending = false
	self._tab = "all"
	local card = type(cardId) == "string" and Albums.Card(cardId)
	if card and (cards()[cardId :: string] or 0) > 0 then
		self._group, self._card = card.Album.Artist, cardId
	else
		self._card = nil
	end
	self:_balance()
	self:_fill()
end

function Upgrade:_groups(): { [string]: number }
	local out = {}
	for _, id in owned() do
		local card = Albums.Card(id) :: any
		out[card.Album.Artist] = (out[card.Album.Artist] or 0) + 1
	end
	return out
end

function Upgrade:_fill()
	local page = self._page
	local groups = self:_groups()
	if not self._group or not groups[self._group] then
		local artist = Albums.BiasParts(bias())
		if artist and groups[artist] then
			self._group = artist
		else
			local best, n = nil, -1
			for g, k in groups do
				if k > n or (k == n and best and g < best) then
					best, n = g, k
				end
			end
			self._group = best
		end
	end
	self:_fillGroups(groups)
	self:_fillTabs()
	-- the cards of this tab
	local all, pinValue, upMap = cards(), pins(), ups()
	local list = {}
	if self._tab == "pinned" then
		for _, id in Albums.Pins(pinValue) do
			if (all[id] or 0) > 0 and Albums.Card(id) then
				table.insert(list, id)
			end
		end
	else
		local b = bias()
		for _, id in owned() do
			local card = Albums.Card(id) :: any
			if self._tab == "bias" then
				if Albums.IsBias(card.Album, card.Member.Key, b) then
					table.insert(list, id)
				end
			elseif card.Album.Artist == self._group then
				table.insert(list, id)
			end
		end
		-- upgraded first (highest level), then the rarest, then by name
		table.sort(list, function(a, b2)
			local la, lb = CardUps.Top(CardUps.Parse(upMap[a])), CardUps.Top(CardUps.Parse(upMap[b2]))
			if la ~= lb then
				return la > lb
			end
			local ca, cb = Albums.Card(a) :: any, Albums.Card(b2) :: any
			if ca.Rarity.Earn ~= cb.Rarity.Earn then
				return ca.Rarity.Earn > cb.Rarity.Earn
			end
			if ca.Album.Name ~= cb.Album.Name then
				return ca.Album.Name < cb.Album.Name
			end
			return ca.Member.Name < cb.Member.Name
		end)
	end
	self._list = list
	if not self._card or not table.find(list, self._card) then
		self._card = list[1]
		self._slot = 1
	end
	local main = page.Main
	main.Head.Text = if self._tab == "pinned"
		then "Stamina, Lucky charm and Fan buzz work while a card is pinned. Earn works anywhere."
		else "Each card rolls 2 upgrades. Level them up, or reroll the pair for different kinds."
	main.Empty.Visible = #list == 0
	main.Empty.Text = if self._tab == "pinned" then "No pinned cards. Pin cards in your binder." elseif self._tab == "bias" then "No cards of your bias yet." else "No cards here yet."
	self._grid:SetItems(list)
	page.Get.Visible = self._card ~= nil
	page.GetShadow.Visible = self._card ~= nil
	self:_fillGet()
end

function Upgrade:_fillGroups(groups: { [string]: number })
	local list = self._page.Groups.List
	local order = {}
	for artist in groups do
		table.insert(order, artist)
	end
	table.sort(order)
	for artist, row in self._rows do
		if not groups[artist] then
			row:Destroy()
			self._rows[artist] = nil
		end
	end
	local useGroup = self._tab == "all"
	for i, artist in order do
		local row = self._rows[artist]
		if not row then
			row = list.Template:Clone()
			row.Name = artist
			row.Visible = true
			row.Parent = list
			ButtonScale.Apply(row)
			row.Activated:Connect(function()
				if self._group ~= artist or self._tab ~= "all" then
					Sounds.Play("Click")
					self._group, self._tab, self._card = artist, "all", nil
					self:_fill()
				end
			end)
			self._rows[artist] = row
			local art = groupArt(artist)
			row.Icon.Art.Image = art
			row.Icon.Initial.Text = string.upper(string.sub(artist, 1, 1))
			row.Icon.Initial.Visible = art == ""
		end
		row.LayoutOrder = i
		row.Label.Text = artist
		row.Count.Text = tostring(groups[artist])
		local on = useGroup and artist == self._group
		row.BackgroundTransparency = if on then 0 else 1
		row.UIStroke.Transparency = if on then 0 else 1
		row.Label.TextColor3 = if on then INK else CREAM
		row.Count.TextColor3 = if on then INK else CREAM
	end
end

function Upgrade:_fillTabs()
	for _, tab in self._page.Main.Tabs:GetChildren() do
		if tab:IsA("GuiButton") then
			local on = tab.Name == self._tab
			tab.BackgroundTransparency = if on then 0 else 1
			tab.Label.TextColor3 = if on then INK else CREAM
			if tab.Name == "all" then
				tab.Label.Text = self._group or "All cards"
			end
		end
	end
end

function Upgrade:_paintCell(tile: GuiObject, id: string)
	tile:SetAttribute("Card", id)
	local value = ups()[id]
	Photocard.Paint(tile.Card, id, cards()[id] or 1, nil, nil, value)
	tile.Ring.Visible = id == self._card
	local card = Albums.Card(id) :: any
	tile.Info.Text = card and card.Member.Name or ""
	local earn = CardUps.LevelOf(CardUps.Parse(value), "earn")
	tile.Earn.Visible = earn > 0
	tile.Earn.Text = effect("earn", earn)
end

-- the picked card's panel
function Upgrade:_fillGet()
	local id = self._card
	local get = self._page.Get
	if not id then
		return
	end
	local card = Albums.Card(id) :: any
	if not card then
		return
	end
	local all, value = cards(), ups()[id]
	local copies = all[id] or 1
	local slots = CardUps.Parse(value)
	Photocard.Paint(get.Holder.Card, id, copies, nil, nil, value)
	get.CardName.Text = string.upper(card.Member.Name)
	get.Sub.Text = `{card.Album.Artist} · {card.Album.Name} · {card.Rarity.Name}`
	-- (with your boosts, like the binder's pins: the 2× Coins pass and Payout upgrades)
	local rate = Albums.EarnPerHour(id, copies, bias(), all, ups()) * Albums.Boost(PlayerData.GamePasses, Upgrades.Levels(PlayerData))
	get.EarnKey.Text = "Earns when pinned"
	get.EarnValue.Text = `{fmt(math.floor(rate + 0.5))} an hour`

	local rolled = slots ~= nil
	get.Rolled.Visible = rolled
	get.Unrolled.Visible = not rolled
	get.Slot1.Visible, get.Slot2.Visible = rolled, rolled
	local pts = points()
	if slots then
		for i = 1, 2 do
			local s = slots[i]
			local kind = CardUps.Kind(s.Kind)
			local ui = get[`Slot{i}`]
			local on = i == self._slot
			ui.BackgroundColor3 = if on then C(kind.Colour) else WHITE
			ui.UIStroke.Thickness = if on then 3 else 2
			ui.Icon.Image = kind.Icon
			ui.Kind.Text = `{kind.Name} · Lv {s.Level}`
			ui.Desc.Text = if s.Level >= CardUpConstants.MAX_LEVEL
				then `{effect(s.Kind, s.Level)} {WHAT[s.Kind]} · max`
				else `{effect(s.Kind, s.Level)} → {effect(s.Kind, s.Level + 1)} {WHAT[s.Kind]}`
			ui.Desc.TextTruncate = Enum.TextTruncate.AtEnd
			for p = 1, 5 do
				local pip = ui.Pips[`P{p}`]
				pip.BackgroundColor3 = if p > s.Level then WHITE elseif on then INK else C(kind.Colour)
			end
		end
	end

	-- REROLL
	local reroll = get.Reroll
	local rerollCost = CardUps.RerollCost(id)
	local rollsOk = player:GetAttribute("RollsAllowed") == true
	reroll.Visible = rolled and rollsOk
	get:FindFirstChild("RerollShadow").Visible = reroll.Visible
	get.Odds.Visible = rollsOk
	get.Note.Visible = rollsOk
	reroll.Sub.Text = `{fmt(rerollCost)} points`
	reroll.BackgroundColor3 = if pts >= rerollCost then WHITE else OFF
	self._page.Roll.Again.Sub.Text = `{fmt(rerollCost)} points`

	-- UPGRADE
	local up = get.Upgrade
	local upShadow = get:FindFirstChild("UpgradeShadow")
	if not rolled then
		up.Label.Text = "ROLL UPGRADES"
		up.Sub.Text = "Free"
		up.BackgroundColor3 = MINT
		get.Cost.Text = ""
		up.Position = UDim2.fromOffset(if reroll.Visible then 238 else 170, 500)
	else
		local s = slots[self._slot]
		up.Position = UDim2.fromOffset(if reroll.Visible then 238 else 170, 500)
		if s.Level >= CardUpConstants.MAX_LEVEL then
			up.Label.Text = "MAXED"
			up.Sub.Text = "Lv 5"
			up.BackgroundColor3 = OFF
			get.Cost.Text = ""
		else
			local p, c = CardUps.LevelCost(id, s.Level + 1)
			local coins = PlayerData.Currencies.Won.Get() or 0
			up.Label.Text = "UPGRADE"
			up.Sub.Text = `{fmt(p)} pts · {fmt(c)} coins`
			up.BackgroundColor3 = if pts >= p and coins >= c then MINT else OFF
			get.Cost.Text = `{CardUps.Kind(s.Kind).Name} Lv {s.Level} → Lv {s.Level + 1}`
		end
	end
	upShadow.Position = UDim2.fromOffset(up.Position.X.Offset + 5, 505)
end

-- ------------------------------- Requests ------------------------------- --

function Upgrade:_upgrade()
	local id = self._card
	if not id or self._pending or self._rolling then
		return
	end
	local slots = CardUps.Parse(ups()[id])
	if slots then
		local s = slots[self._slot]
		if s.Level >= CardUpConstants.MAX_LEVEL then
			Sounds.Play("Wrong")
			Juice.Shake(self._page.Get.Upgrade)
			Notify.Toast("That one's maxed: pick the other upgrade, or reroll for new kinds")
			return
		end
		local p, c = CardUps.LevelCost(id, s.Level + 1)
		if points() < p then
			Sounds.Play("Wrong")
			Juice.Shake(self._page.Get.Upgrade)
			Notify.Toast(`You need {fmt(p - points())} more card points: melt some spares`)
			self:_openMelt()
			return
		elseif (PlayerData.Currencies.Won.Get() or 0) < c then
			Sounds.Play("Wrong")
			Juice.Shake(self._page.Get.Upgrade)
			Notify.Toast("Not enough coins")
			return
		end
	end
	Sounds.Play("Click")
	self._pending = true
	AlbumRemote:Fire({ Action = "CardUp", Card = id, Slot = self._slot })
end

function Upgrade:_reroll()
	local id = self._card
	if not id or self._pending or self._rolling then
		return
	end
	local cost = CardUps.RerollCost(id)
	if points() < cost then
		Sounds.Play("Wrong")
		Juice.Shake(self._page.Get.Reroll)
		Notify.Toast(`You need {fmt(cost - points())} more card points: melt some spares`)
		self:_openMelt()
		return
	end
	Sounds.Play("Click")
	self._pending = true
	AlbumRemote:Fire({ Action = "CardReroll", Card = id })
end

-- a { Message = "CardUp" } reply (../init)
function Upgrade:OnReply(packet: any)
	self._pending = false
	if not packet.Ok then
		Sounds.Play("Wrong")
		Notify.Toast(packet.Text)
		if packet.Short == "Points" then
			self:_openMelt()
		end
		return
	end
	if packet.Action == "CardMelt" then
		Sounds.Play("Coins")
		self._page.Melt.Visible = false
		Notify.Toast(`+{fmt(packet.Points or 0)} card points from {packet.Copies or 0} spares`)
		self:_balance()
		return
	end
	local slots = CardUps.Parse(packet.Value)
	if not slots then
		return
	end
	if packet.Action == "CardReroll" or packet.First then
		self:_roll(packet.Card, slots, packet.First == true, packet.Was)
	else
		Sounds.Play("CardLevelUp")
		local s = slots[packet.Slot or self._slot]
		local kind = CardUps.Kind(s.Kind)
		Notify.Toast(`{kind.Name} is Lv {s.Level}!`)
		self:_fill()
		Juice.Pop(self._page.Get[`Slot{packet.Slot or self._slot}`])
		Juice.Pop(self._page.Get.Holder)
	end
end

-- the reels: each strip spins and lands its REEL_LAND item (the new kind) in the window
function Upgrade:_roll(cardId: string, slots: { any }, first: boolean, was: string?)
	local roll = self._page.Roll
	local card = Albums.Card(cardId) :: any
	self._rolling = true
	roll.Visible = true
	roll.Title.Text = string.upper(`{if first then "Rolling" else "Rerolling"} {card and card.Member.Name or ""}'s upgrades`)
	Photocard.Paint(roll.CardHolder.Card, cardId, cards()[cardId] or 1, nil, nil, was) -- (the new look once it lands)
	roll.Result.Visible = false
	roll.Line.Text = ""
	roll.Nice.Visible, roll.NiceShadow.Visible = false, false
	roll.Again.Visible, roll.AgainShadow.Visible = false, false
	local rng = Random.new()
	local kinds = CardUpConstants.KINDS
	local tweens = {}
	for i = 1, 2 do
		roll[`Slot{i}Label`].Text = `Slot {i}\nLv {slots[i].Level}`
		local strip = roll[`Reel{i}`].Strip
		for j = 1, REEL_ITEMS do
			local kind = if j == REEL_LAND then CardUps.Kind(slots[i].Kind) else kinds[rng:NextInteger(1, #kinds)]
			local item = strip[`I{j}`]
			item.Icon.Image = kind.Icon
			item.Kind.Text = kind.Name
		end
		local centre = 60 - ITEM_H / 2
		strip.Position = UDim2.fromOffset(0, centre)
		local t = TweenService:Create(strip, TweenInfo.new(1.1 + 0.6 * (i - 1), Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(0, centre - ITEM_H * (REEL_LAND - 1)) })
		tweens[i] = t
	end
	Sounds.Play("SpinTick")
	for i, t in tweens do
		t.Completed:Once(function()
			Sounds.Play("SpinLand", { Pitch = 1 + 0.1 * i })
			Juice.Pop(roll[`Reel{i}`])
		end)
		t:Play()
	end
	task.delay(1.85, function()
		if not roll.Visible then
			self._rolling = false
			return
		end
		local a, b = CardUps.Kind(slots[1].Kind), CardUps.Kind(slots[2].Kind)
		local rare = CardUps.RarePair(slots)
		roll.Result.Text = if rare then "RARE PAIR!" else string.upper(`{a.Name} + {b.Name}!`)
		roll.Result.BackgroundColor3 = if rare then C("FFE07A") else C(b.Colour)
		roll.Result.Visible = true
		Juice.Pop(roll.Result)
		Photocard.Paint(roll.CardHolder.Card, cardId, cards()[cardId] or 1, nil, nil, CardUps.Value(slots))
		Juice.Pop(roll.CardHolder)
		Sounds.Play(if rare then "Perfect" else "Success")
		roll.Line.Text = if first then "Level them up with card points + coins" else `Levels kept · {a.Name} Lv {slots[1].Level} · {b.Name} Lv {slots[2].Level}`
		local again = not first and player:GetAttribute("RollsAllowed") == true
		roll.Nice.Visible, roll.NiceShadow.Visible = true, true
		roll.Again.Visible, roll.AgainShadow.Visible = again, again
		local nx = if again then 560 else 640
		roll.Nice.Position = UDim2.fromOffset(nx, 566)
		roll.NiceShadow.Position = UDim2.fromOffset(nx + 4, 570)
		self._rolling = false
		self:_fill()
	end)
end

-- --------------------------------- Melt --------------------------------- --

function Upgrade:_openMelt()
	self._melt = {}
	self._page.Melt.Visible = true
	self:_fillMelt()
end

function Upgrade:_meltable(): { [string]: number }
	local out = {}
	for rarity, list in CardUps.Meltable(cards(), pins()) do
		local n = 0
		for _, s in list do
			n += s.Free
		end
		out[rarity] = n
	end
	return out
end

function Upgrade:_fillMelt()
	local panel = self._page.Melt.Panel
	local free = self:_meltable()
	local total = 0
	for _, key in MELT_ORDER do
		local row = panel:FindFirstChild(key)
		if row then
			local each = CardUpConstants.POINTS[key] or 0
			local have = free[key] or 0
			local k = math.clamp(self._melt[key] or 0, 0, have)
			self._melt[key] = k
			row.RSub.Text = `{have} spare · {each} point{if each == 1 then "" else "s"} each`
			row.Count.Text = tostring(k)
			row.Gain.Text = `+{fmt(k * each)}`
			row.Gain.TextTransparency = if k > 0 then 0 else 0.5
			row.Plus.BackgroundColor3 = if k < have then WHITE else OFF
			row.Minus.BackgroundColor3 = if k > 0 then WHITE else OFF
			total += k * each
		end
	end
	panel.Total.Text = `+{fmt(total)} points`
	panel.Go.BackgroundColor3 = if total > 0 then MINT else OFF
	panel.AutoFill.Pass.Visible = not canAutoFill()
end

function Upgrade:_meltStep(key: string, by: number, button: GuiObject)
	local have = self:_meltable()[key] or 0
	local k = (self._melt[key] or 0) + by
	if k < 0 or k > have then
		Sounds.Play("Wrong")
		Juice.Shake(button)
		if k > have then
			Notify.Toast(if have == 0 then "No spares of that rarity" else "That's all your spares of that rarity")
		end
		return
	end
	Sounds.Play("Click")
	self._melt[key] = k
	self:_fillMelt()
end

function Upgrade:_meltAutoFill()
	if not canAutoFill() then
		Sounds.Play("Click")
		MarketplaceService:PromptGamePassPurchase(player, pass().GamePassId)
		return
	end
	local free = self:_meltable()
	if next(free) == nil then
		Sounds.Play("Wrong")
		Juice.Shake(self._page.Melt.Panel.AutoFill)
		Notify.Toast("No spares to melt yet: duplicates from packs land here")
		return
	end
	Sounds.Play("Click")
	self._melt = table.clone(free)
	self:_fillMelt()
end

function Upgrade:_meltSend()
	if self._pending then
		return
	end
	local any = false
	for _, k in self._melt do
		any = any or k > 0
	end
	if not any then
		Sounds.Play("Wrong")
		Juice.Shake(self._page.Melt.Panel.Go)
		Notify.Toast("Pick some spares with +")
		return
	end
	Sounds.Play("Click")
	self._pending = true
	AlbumRemote:Fire({ Action = "CardMelt", Counts = self._melt })
end

return Upgrade
