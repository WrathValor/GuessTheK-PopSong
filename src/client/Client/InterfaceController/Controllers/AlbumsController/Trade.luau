--| AlbumsController/Trade
-- The trade-in counter (Interface.Frames.Albums.Trade, built by ./Build Build.TradeIn) from
-- design boards "107 · Trade-in counter v2" and "107b". Rules are Modules/Library/TradeIns:
-- (the minimal layout, board 107c)
--   Tabs    the trades as a filter bar beside the title (Standard → Selca … Lucky Draw →
--           Fansign), each with how many are ready
--   Groups  every group you have spare copies in, the ones with a trade ready first
--   Grid    the spare copies of that rarity, each saying how many you own and how many are
--           spare (left, as you pick). Tapping a card adds a copy (again for more, past its
--           spares back to none); right-click takes one back. Its chip counts picked / spare.
--           A copy that drops a card's Gold / Rainbow stars says so
--           (Warn). Auto-fill (the TradeAutoFill pass, AlbumConstants.TRADE_PASS) picks the
--           free copies only; without the pass it prompts the pass
--   Get     your spares → the mystery card, the trade, its table, TRADE IN
-- TRADE IN sends AlbumRemote { Action = "Trade", Group, From, Cards } (Engine/AlbumService); the
-- card comes back as a 1-card pull on the Pull page (../init _startPull), and its summary's
-- TRADE AGAIN / DONE come back here.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local TradeIns = require(ReplicatedStorage.Modules.Library.TradeIns)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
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
local MINT = C("A7E9B8")
local OFF = C("E3DCCD")
local GOOD = C("2F9E5B") -- green text on white
-- the mystery card's look, by the rarity you get
local GET_LOOK = {
	selca = { C("E7F6FF"), C("9ED8F5") },
	store = { C("E3F8E9"), C("A7E9B8") },
	luckydraw = { C("FFF1B8"), C("F2C94C") },
	fansign = { C("FFE3F0"), C("FF9EC4") },
}

local Trade = {}
Trade.__index = Trade

-- --------------------------------- Helpers -------------------------------- --

local function cards(): { [string]: number }
	return PlayerData.Inventory.Cards.Get() or {}
end
local function pins(): string?
	return PlayerData.Inventory.Pins.Get()
end

-- AUTO-FILL is the pass's (free while the pass has no id, like the live game before it's made)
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

local function rarityName(key: string): string
	local r = Albums.Rarity(key)
	return r and r.Name or key
end

-- the tab's short names ("Store" for Store Benefit)
local SHORT = { store = "Store", fansign = "Fansign" }
local function shortName(key: string): string
	return SHORT[key] or rarityName(key)
end

-- every group you have spare copies in: artist → copies you could give up (last copies kept)
local function spareGroups(all: { [string]: number }, pinValue: string?): { [string]: number }
	local pinned = {}
	for _, id in Albums.Pins(pinValue) do
		pinned[id] = true
	end
	local out = {}
	for id, n in all do
		if n > 1 and not pinned[id] then
			local info = TradeIns.Tradeable(id)
			if info and Albums.Pullable(info.Album.Artist) then
				out[info.Album.Artist] = (out[info.Album.Artist] or 0) + n - 1
			end
		end
	end
	return out
end

-- ---------------------------------- Class --------------------------------- --

function Trade.new(ctrl: any, page: Frame)
	local self = setmetatable({}, Trade)
	self._ctrl = ctrl
	self._page = page
	self._group = nil :: string?
	self._from = nil :: string?
	self._picks = {} :: { [string]: number }
	self._spares = {} :: { any }
	self._rows = {} :: { [string]: GuiButton }
	self._cells = {} :: { GuiButton }
	return self
end

function Trade:Hook(janitor: any)
	local page = self._page
	ButtonScale.ApplyToDescendants(page.Main.Tabs)
	ButtonScale.Apply(page.Get.AutoFill)
	ButtonScale.Apply(page.Get.Table.Picked.Clear)
	ButtonScale.Apply(page.Get.TradeIn)
	for _, tab in page.Main.Tabs:GetChildren() do
		if tab:IsA("GuiButton") then
			janitor:Add(tab.Activated:Connect(function()
				if self._from ~= tab.Name then
					Sounds.Play("Click")
					self._from = tab.Name
					self._picks = {}
					self:_fill()
				end
			end))
		end
	end
	janitor:Add(page.Get.AutoFill.Activated:Connect(function()
		self:_autoFill()
	end))
	janitor:Add(page.Get.Table.Picked.Clear.Activated:Connect(function()
		Sounds.Play("Click")
		self._picks = {}
		self:_fill()
	end))
	janitor:Add(page.Get.TradeIn.Activated:Connect(function()
		self:_send()
	end))
	-- the pass bought: AUTO-FILL straight away
	janitor:Add(MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, id, bought)
		local p = pass()
		if bought and who == player and p and id == p.GamePassId and page.Visible then
			task.delay(1, function()
				self:_fill()
			end)
		end
	end))
end

-- trades AUTO-FILL could make now for a group's trade (the summary's TRADE AGAIN)
function Trade:ReadyFor(artist: string?, fromKey: string?): number
	local ready = TradeIns.Ready(cards(), pins())
	return artist and fromKey and ready[artist] and ready[artist][fromKey] or 0
end

-- open the page: on `group` if given, else the last one, else the one with the most trades ready
function Trade:Open(group: string?)
	self._picks = {}
	if type(group) == "string" then
		self._group = group
		self._from = nil
	end
	self:_fill()
end

-- after a trade: same group and trade, nothing picked
function Trade:Refresh()
	self._picks = {}
	self:_fill()
end

function Trade:_pickDefaults(ready: { [string]: { [string]: number } }, groups: { [string]: number })
	if not self._group or not groups[self._group] then
		local best, bestScore = nil, -1
		for artist, spares in groups do
			local trades = 0
			for _, n in ready[artist] or {} do
				trades += n
			end
			local score = trades * 100000 + spares
			if score > bestScore or (score == bestScore and best and artist < best) then
				best, bestScore = artist, score
			end
		end
		self._group = best
		self._from = nil
	end
	if self._group and not self._from then
		-- the first trade that's ready, else the one with the most spares
		local all = cards()
		local mostKey, most = AlbumConstants.TRADE_INS[1].From, -1
		for _, rule in AlbumConstants.TRADE_INS do
			if ready[self._group] and (ready[self._group][rule.From] or 0) > 0 then
				self._from = rule.From
				return
			end
			local n = 0
			for _, s in TradeIns.Spares(all, pins(), self._group, rule.From) do
				n += s.Max
			end
			if n > most then
				mostKey, most = rule.From, n
			end
		end
		self._from = mostKey
	end
end

function Trade:_fill()
	local page = self._page
	local all, pinValue = cards(), pins()
	local ready = TradeIns.Ready(all, pinValue)
	local groups = spareGroups(all, pinValue)
	self:_pickDefaults(ready, groups)
	self:_fillGroups(ready, groups)
	page.Groups.Empty.Visible = next(groups) == nil
	page.Main.Visible = self._group ~= nil
	page.Get.Visible = self._group ~= nil
	page.GetShadow.Visible = self._group ~= nil
	if not self._group then
		return
	end
	self:_fillTabs(ready)
	self._spares = TradeIns.Spares(all, pinValue, self._group, self._from :: string)
	-- picks of copies you no longer have are dropped
	local byId = {}
	for _, s in self._spares do
		byId[s.Id] = s
	end
	for id, n in self._picks do
		local s = byId[id]
		if not s then
			self._picks[id] = nil
		elseif n > s.Max then
			self._picks[id] = s.Max
		end
	end
	self:_fillGrid()
	self:_fillCount()
end

function Trade:_fillGroups(ready, groups: { [string]: number })
	local list = self._page.Groups.List
	local order = {}
	for artist in groups do
		table.insert(order, artist)
	end
	local function trades(artist: string): number
		local n = 0
		for _, t in ready[artist] or {} do
			n += t
		end
		return n
	end
	table.sort(order, function(a, b)
		local ta, tb = trades(a), trades(b)
		if ta ~= tb then
			return ta > tb
		elseif groups[a] ~= groups[b] then
			return groups[a] > groups[b]
		end
		return a < b
	end)
	for artist, row in self._rows do
		if not groups[artist] then
			row:Destroy()
			self._rows[artist] = nil
		end
	end
	for i, artist in order do
		local row = self._rows[artist]
		if not row then
			row = list.Template:Clone()
			row.Name = artist
			row.Visible = true
			row.Parent = list
			ButtonScale.Apply(row)
			row.Activated:Connect(function()
				if self._group ~= artist then
					Sounds.Play("Click")
					self._group, self._from = artist, nil
					self._picks = {}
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
		local t = trades(artist)
		row.Ready.Visible = t > 0
		row.Ready.Text = `{t} ready`
		local on = artist == self._group
		row.BackgroundTransparency = if on then 0 else 1
		row.UIStroke.Transparency = if on then 0 else 1
		row.Label.TextColor3 = if on then INK else CREAM
	end
end

function Trade:_fillTabs(ready)
	for _, rule in AlbumConstants.TRADE_INS do
		local tab = self._page.Main.Tabs:FindFirstChild(rule.From)
		if tab then
			local n = ready[self._group] and ready[self._group][rule.From] or 0
			local on = rule.From == self._from
			tab.BackgroundTransparency = if on then 0 else 1
			tab.Label.TextColor3 = if on then INK else CREAM
			tab.Label.Text = `{shortName(rule.From)} → {shortName(rule.To)} <font transparency="0.45">· {rule.Need}</font>`
			tab.Ready.Visible = n > 0
			tab.Ready.Text = tostring(n)
		end
	end
end

function Trade:_count(): number
	local n = 0
	for _, k in self._picks do
		n += k
	end
	return n
end

function Trade:_fillGrid()
	local main = self._page.Main
	local grid = main.Grid
	local rule = TradeIns.Rule(self._from) :: any
	main.Head.Text = `{rule.Need} spare {rarityName(rule.From)}s → 1 random {rarityName(rule.To)} from the same group. <font color="#FFE07A">AUTO-FILL keeps your stars safe.</font>`
	for i, s in self._spares do
		local cell = self._cells[i]
		if not cell then
			cell = grid.Template:Clone()
			cell.Name = `Card{i}`
			cell.Parent = grid
			ButtonScale.Apply(cell)
			cell.Activated:Connect(function()
				local id = cell:GetAttribute("Card")
				if type(id) == "string" then
					self:_tap(id, cell)
				end
			end)
			cell.MouseButton2Click:Connect(function()
				local id = cell:GetAttribute("Card")
				if type(id) == "string" then
					self:_untap(id, cell)
				end
			end)
			self._cells[i] = cell
		end
		cell:SetAttribute("Card", s.Id)
		cell.LayoutOrder = i
		cell.Visible = true
		Photocard.Paint(cell.Card, s.Id, s.Copies)
		self:_paintCell(cell, s)
	end
	for i = #self._spares + 1, #self._cells do
		self._cells[i].Visible = false
		self._cells[i]:SetAttribute("Card", nil)
	end
	main.Empty.Visible = #self._spares == 0
	main.Empty.Text = `No spare {self._group} {rarityName(rule.From)}s yet. Duplicates from packs land here.`
	self._page.Get.AutoFill.Pass.Visible = not canAutoFill()
end

function Trade:_paintCell(cell: GuiButton, s: any)
	local k = self._picks[s.Id] or 0
	local left = math.max(0, s.Free - k)
	cell.Ring.Visible = k > 0
	cell.Picked.Visible = k > 0
	-- picked / spare while it's spares; past them, just the count (Warn says what it costs)
	cell.Picked.Text = if s.Free > 0 and k <= s.Free then `{k}/{s.Free}` else tostring(k)
	cell.Info.Text = `Own {s.Copies}` -- (the album made it too long to read; the photo tells them apart)
	cell.Spare.Text = if s.Free == 0 then "no spare" elseif k == 0 then `{s.Free} spare` elseif left > 0 then `{left} left` else "all in"
	cell.Spare.TextColor3 = if left > 0 then MINT else CREAM
	cell.Spare.TextTransparency = if left > 0 then 0 else 0.4
	local before, after = Albums.Level(s.Copies), Albums.Level(s.Copies - k)
	cell.Warn.Visible = k > 0 and before ~= after
	cell.Warn.Text = `{before} → {after}`
end

-- tap a card: one more copy, or back to none once it's all in (never its last copy)
function Trade:_tap(id: string, cell: GuiButton)
	local s
	for _, spare in self._spares do
		if spare.Id == id then
			s = spare
		end
	end
	local rule = TradeIns.Rule(self._from)
	if not s or not rule then
		return
	end
	local k = self._picks[id] or 0
	if k >= s.Max then
		self._picks[id] = nil
		Sounds.Play("Click")
	elseif self:_count() >= rule.Need then
		Sounds.Play("Wrong")
		Juice.Shake(cell)
		Notify.Toast(`That's {rule.Need}: tap a picked card to take its copies back`)
		return
	else
		self._picks[id] = k + 1
		Sounds.Play("Click")
		if k + 1 == s.Free and s.Max > s.Free then
			local spares = if s.Free == 1 then `{s.Member}'s spare is` else `All {s.Free} spare {s.Member}s are`
			Notify.Toast(`{spares} in · tapping again uses a copy you keep`)
		end
		-- the copy that loses a star gets a word, once
		if Albums.Level(s.Copies - k - 1) ~= Albums.Level(s.Copies - k) then
			Notify.Toast(`That copy drops {s.Member} to {Albums.Level(s.Copies - k - 1)}`)
		end
	end
	self:_paintCell(cell, s)
	self:_fillCount()
end

-- right-click a card: one copy back
function Trade:_untap(id: string, cell: GuiButton)
	local k = self._picks[id] or 0
	if k == 0 then
		return
	end
	Sounds.Play("Click")
	self._picks[id] = if k > 1 then k - 1 else nil
	for _, s in self._spares do
		if s.Id == id then
			self:_paintCell(cell, s)
		end
	end
	self:_fillCount()
end

function Trade:_autoFill()
	local rule = TradeIns.Rule(self._from)
	if not rule then
		return
	end
	if not canAutoFill() then
		Sounds.Play("Click")
		MarketplaceService:PromptGamePassPurchase(player, pass().GamePassId)
		return
	end
	local picks, count = TradeIns.AutoFill(self._spares, rule.Need)
	if count == 0 then
		Sounds.Play("Wrong")
		Juice.Shake(self._page.Get.AutoFill)
		Notify.Toast("No spares that keep your stars: tap cards to pick copies yourself")
		return
	end
	Sounds.Play("Click")
	self._picks = picks
	self:_fillGrid()
	self:_fillCount()
	if count < rule.Need then
		Notify.Toast(`{count} spares keep your stars: tap cards for the other {rule.Need - count}`)
	end
end

function Trade:_fillCount()
	local page = self._page
	local rule = TradeIns.Rule(self._from) :: any
	local count, value = self:_count(), 0
	local first = nil
	for id, k in self._picks do
		value += (Albums.SellPrice(id) or 0) * k
		first = first or id
	end
	page.Get.Table.Picked.Clear.Visible = count > 0

	local get = page.Get
	local from, to = Albums.Rarity(rule.From) :: any, Albums.Rarity(rule.To) :: any
	-- your spares (a picked one, else the first) → the mystery card
	local shown = first or (self._spares[1] and self._spares[1].Id)
	get.Stack.Visible = shown ~= nil
	if shown then
		Photocard.Paint(get.Stack.Card, shown, 1)
	end
	get.Stack.Count.Text = `×{rule.Need}`
	local look = GET_LOOK[rule.To] or GET_LOOK.luckydraw
	get.Mystery.Face.Tint.Color = ColorSequence.new(look[1], look[2])
	get.Title.Text = `1 random {self._group} {to.Name}`
	get.Line.Text = `{from.Name} → {to.Name}`
	local chance = TradeIns.NewChance(cards(), self._group :: string, rule.To, PlayerData.Inventory.Bias.Get())
	local t = get.Table
	t.Uses.Value.Text = `{rule.Need} cards`
	local ready = self:ReadyFor(self._group, self._from)
	t.Ready.Value.Text = tostring(ready)
	t.Ready.Value.TextColor3 = if ready > 0 then GOOD else INK
	t.Picked.Value.Text = `{count} / {rule.Need}`
	t.New.Value.Text = `{math.floor(chance * 100 + 0.5)}%`
	t.New.Value.TextColor3 = if chance > 0 then GOOD else INK
	t.Value.Value.Text = `{fmt(value)} coins`
	local full = count == rule.Need
	get.Note.Text = if full then "Ready · this can't be undone" else `Pick {rule.Need - count} more · right-click a card to take one back`
	local go = get.TradeIn
	go.BackgroundColor3 = if full then MINT else OFF
	go.TextTransparency = if full then 0 else 0.5
end

function Trade:_send()
	local rule = TradeIns.Rule(self._from)
	if not rule or self._ctrl._waiting then
		return
	end
	local ok, why = TradeIns.Check(cards(), pins(), self._group, self._from, self._picks)
	if not ok then
		Sounds.Play("Wrong")
		Juice.Shake(self._page.Get.TradeIn)
		Notify.Toast(why)
		return
	end
	Sounds.Play("Click")
	self._ctrl._waiting = true
	self._ctrl._last = { Kind = "Trade", Count = 1, Target = self._group }
	AlbumRemote:Fire({ Action = "Trade", Group = self._group, From = self._from, Cards = self._picks })
end

return Trade
