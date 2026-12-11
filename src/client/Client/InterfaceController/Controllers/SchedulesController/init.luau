--| SchedulesController ("Schedules")
-- Idol schedules (Interface.Frames.Schedules, built by ./Build from design board "122 · Idol
-- schedules"; rules: Modules/Library/Schedules, Engine/ScheduleService). Opened from the manager
-- NPC outside the Starlight Ent. agency (Constants/NpcConstants "Agency") and from the HUD's While you wait
-- panel.
--   • left: your slots (3, 5 with VIP): a card out (its job, a bar and the time left), back
--     (COLLECT), empty, or a VIP slot you don't have (GET VIP)
--   • right: today's jobs (Schedules.Board, the same for everyone; new ones every 4 hours).
--     SEND opens the Picker: your spares that fit, best pay first; a 2-card job takes two from
--     one group. The summary shows the pay as it'll be saved, then SEND <member>
-- ScheduleRemote replies come back as { Message = "Schedule", … }: collecting says what came
-- back (Notify).

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Schedules = require(ReplicatedStorage.Modules.Library.Schedules)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local Constants = require(ReplicatedStorage.Constants.ScheduleConstants)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

-- -------------------------------- Variables ------------------------------- --
local ScheduleRemote = Bridgenet.ReferenceBridge("ScheduleRemote")
local LOCAL_PLAYER = Players.LocalPlayer

local C = Color3.fromHex
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local MINT_BG = C("E8FBEE")
local YELLOW = C("FFE07A")
local SAND = C("EFE7D4")
local PICK_LIMIT = 60

-- --------------------------------- Helpers -------------------------------- --
local function get(path, fallback)
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else fallback
end

-- pins' coins an hour (before the 2× pass): a job adds a share of it (Schedules.BasePay)
local function pinRate(): number
	local ok, lv = pcall(Upgrades.Levels, PlayerData)
	return Schedules.PinRate(get(PlayerData.Inventory.Cards, {}), get(PlayerData.Inventory.Bias, nil), get(PlayerData.Inventory.Pins, ""), if ok then lv else nil)
end

local function commas(n: number): string
	return ShopCatalog.Format(math.floor(n))
end

-- "23 min", "2 h 14 min", "45 s"
local function span(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	if seconds < 60 then
		return `{seconds} s`
	end
	local m = math.ceil(seconds / 60)
	if m < 60 then
		return `{m} min`
	end
	local h = m // 60
	return if m % 60 == 0 then `{h} h` else `{h} h {m % 60} min`
end

local function vip(): boolean
	local ok, has = pcall(PlayerData.GamePasses.Has, "VIP")
	return ok and has == true
end

local function biasArtist(): string?
	return (Albums.BiasParts(get(PlayerData.Inventory.Bias, "")))
end

local function extraText(e: any): string
	local out = {}
	if (e.Points or 0) > 0 then
		table.insert(out, if e.Points == 1 then "+1 card point" else `+{e.Points} card points`)
	end
	if (e.Tickets or 0) > 0 then
		table.insert(out, if e.Tickets == 1 then "+1 roll ticket" else `+{e.Tickets} roll tickets`)
	end
	if (e.XP or 0) > 0 then
		table.insert(out, `+{e.XP} XP`)
	end
	return table.concat(out, " · ")
end

local function needsText(job: any): string
	if job.Needs == "Rarity" then
		local r = Albums.Rarity(job.MinRarity)
		return `{r and r.Name or job.MinRarity} or rarer`
	end
	return Constants.NEEDS_TEXT[job.Needs] or ""
end

local function minutesText(m: number): string
	return if m < 60 then `{m} min` elseif m % 60 == 0 then `{m // 60} h` else `{m // 60} h {m % 60} min`
end

-- ---------------------------------- Class --------------------------------- --
local SchedulesController = {}
SchedulesController.__index = SchedulesController

function SchedulesController.new()
	local self = setmetatable({}, SchedulesController)
	self.Name = "Schedules"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._board = {} :: { any }
	self._job = nil :: any -- the job the Picker is for
	self._picks = {} :: { string }
	self._list = {} :: { any }
	self._items = {} :: { GuiButton }
	return (self :: any) :: UITypes.Controller
end

-- the saved slots: { [1..5] = entry? }
function SchedulesController:_entries(): { [number]: any }
	local out = {}
	for key, text in get(PlayerData.Inventory.Schedules, {}) do
		local i = tonumber(key)
		local e = Schedules.Decode(text)
		if i and e then
			out[i] = e
		end
	end
	return out
end

function SchedulesController:_freeSlot(): number?
	local entries = self:_entries()
	for i = 1, Schedules.SlotCount(vip()) do
		if not entries[i] then
			return i
		end
	end
	return nil
end

-- [[ Painting ]]

function SchedulesController:_paintSlots()
	local f = self._frame
	local entries = self:_entries()
	local open = Schedules.SlotCount(vip())
	local now = os.time()
	local out = 0
	for i = 1, Constants.SLOTS + Constants.VIP_SLOTS do
		local row = f.Slots.List:FindFirstChild(`Slot{i}`)
		if not row then
			continue
		end
		local e = entries[i]
		local locked = i > open
		row.Locked.Visible = locked
		row.Empty.Visible = not locked and e == nil
		row.BackgroundColor3 = WHITE
		row.Ready.Visible = false
		row.Collect.Visible, row.CollectShadow.Visible = false, false
		if e and not locked then
			out += 1
			local job = Schedules.Job(e.Job)
			local first = Albums.Card(e.Cards[1])
			Photocard.Paint(row.Card, e.Cards[1], 1)
			local pair = e.Cards[2] ~= nil
			row.Card2.Visible = pair
			if pair then
				Photocard.Paint(row.Card2, e.Cards[2], 1)
			end
			-- one card fills the column; two shrink and fan inside it (never over the text)
			local fit, fit2 = row.Card:FindFirstChild("Fit"), row.Card2:FindFirstChild("Fit")
			if fit then
				fit.Scale = if pair then 0.68 else 1
			end
			if fit2 then
				fit2.Scale = 0.89
			end
			row.Card.Position = if pair then UDim2.fromOffset(8, 8) else UDim2.fromOffset(12, 14)
			row.Card.Rotation = if pair then -5 else 0
			row.Card2.Position = UDim2.fromOffset(42, 44)
			row.Card2.Rotation = 4
			row.JobName.Text = job and job.Name or e.Job
			local who = {}
			for _, id in e.Cards do
				local info = Albums.Card(id)
				if info then
					table.insert(who, info.Member.Name)
				end
			end
			row.Who.Text = if first then `{table.concat(who, " & ")} · {first.Rarity.Name} · {first.Album.Artist}` else ""
			local back = e.Ends <= now
			row.Bar.Visible = not back
			row.Time.Visible = not back
			row.Pay.Visible = not back
			if back then
				row.BackgroundColor3 = MINT_BG
				row.Ready.Visible = true
				row.Collect.Visible, row.CollectShadow.Visible = true, true
			else
				local total = math.max(1, (job and job.Minutes or 1) * 60)
				row.Bar.Fill.Size = UDim2.fromScale(math.clamp(1 - (e.Ends - now) / total, 0.04, 1), 1)
				row.Time.Text = `Back in {span(e.Ends - now)}`
				local extra = extraText(e)
				row.Pay.Text = `{commas(e.Coins)} coins` .. (if extra ~= "" then ` · {extra:gsub("^%+", "")}` else "")
			end
		else
			row.Card.Visible = false
			row.Card2.Visible = false
		end
	end
	f.Slots.Count.Text = `{out} of {open} out`
end

-- every second: the bars and times (a job that just finished repaints its row as COLLECT)
function SchedulesController:_tickSlots()
	local now = os.time()
	for i, e in self:_entries() do
		local row = self._frame.Slots.List:FindFirstChild(`Slot{i}`)
		if row and not row.Locked.Visible then
			if e.Ends <= now and not row.Collect.Visible then
				return self:_paintSlots()
			elseif e.Ends > now then
				local job = Schedules.Job(e.Job)
				local total = math.max(1, (job and job.Minutes or 1) * 60)
				row.Bar.Fill.Size = UDim2.fromScale(math.clamp(1 - (e.Ends - now) / total, 0.04, 1), 1)
				row.Time.Text = `Back in {span(e.Ends - now)}`
			end
		end
	end
end

function SchedulesController:_paintBoard()
	local f = self._frame
	local window = Schedules.Window()
	self._window = window
	self._board = Schedules.Board(window)
	local entries = self:_entries()
	local running = {}
	for _, e in entries do
		running[e.Job] = true
	end
	local free = self:_freeSlot()
	for i = 1, 5 do
		local row = f.Board.Jobs:FindFirstChild(`Job{i}`)
		local job = self._board[i]
		if not row then
			continue
		end
		row.Visible = job ~= nil
		if job then
			row.IconBox.BackgroundColor3 = C(job.Colour)
			row.IconBox.Icon.Image = job.Icon or ""
			row.JobName.Text = if job.Overnight then `{job.Name} <font color="#C93C74">· OVERNIGHT</font>` else job.Name
			local needs = needsText(job)
			if job.Needs == "Bias" and biasArtist() then
				needs = `a {biasArtist()} card <font color="#2E8A4E">· +25%</font>`
			end
			row.Needs.Text = `{minutesText(job.Minutes)} · {needs}`
			row.Pay.Amount.Text = commas(Schedules.BasePay(job, pinRate()))
			row.Extra.Text = extraText(job)
			local label, colour = "SEND", YELLOW
			if running[job.Key] then
				label, colour = "OUT", SAND
			elseif not free then
				label, colour = "FULL", SAND
			end
			row.Send.Text = label
			row.Send.BackgroundColor3 = colour
			row.SendShadow.Visible = label == "SEND"
		end
	end
	f.Board.Refresh.Text = `new jobs in {span(Schedules.EndsAt(window) - os.time())}`
end

function SchedulesController:_paintCoins()
	local amount = self._frame.Coins.Amount
	amount.Text = commas(Currencies.Count(LOCAL_PLAYER, "Coins"))
end

function SchedulesController:_paint()
	self:_paintSlots()
	self:_paintBoard()
	self:_paintCoins()
end

-- [[ The picker ]]

-- the spares that fit the job, best pay first: { { Id, Free, Pay } }
function SchedulesController:_candidates(job: any): { any }
	local spares = Schedules.Spares(get(PlayerData.Inventory.Cards, {}), get(PlayerData.Inventory.Pins, ""))
	local bias = biasArtist()
	local rate = pinRate()
	local out = {}
	for id, free in spares do
		local ok = if job.Needs == "Pair" then true else Schedules.Fits(job, { id }, bias)
		if ok then
			local pay = Schedules.Pay(job, { id }, bias, rate)
			table.insert(out, { Id = id, Free = free, Pay = pay.Coins, Mult = pay.Multiplier })
		end
	end
	table.sort(out, function(a, b)
		if a.Pay ~= b.Pay then
			return a.Pay > b.Pay
		end
		return a.Id < b.Id
	end)
	return out
end

function SchedulesController:_openPicker(job: any)
	self._job = job
	self._picks = {}
	local sheet = self._frame.Picker.Sheet
	sheet.Title.Text = job.Name
	sheet.Sub.Text = `{minutesText(job.Minutes)} · {needsText(job)} · spares only: pinned cards and last copies stay home`
	self._list = self:_candidates(job)
	local grid = sheet.Grid
	for i = 1, math.max(#self._list, #self._items) do
		local entry = self._list[i]
		local item = self._items[i]
		if entry and i <= PICK_LIMIT then
			if not item then
				item = grid.Item:Clone()
				item.Name = `Pick{i}`
				item.Parent = grid
				ButtonScale.Apply(item)
				local index = i
				self._janitor:Add(item.Activated:Connect(function()
					local e = self._list[index]
					if e then
						self:_toggle(e.Id)
					end
				end))
				self._items[i] = item
			end
			item.LayoutOrder = i
			item.Visible = true
			Photocard.Paint(item.Card, entry.Id, entry.Free + 1)
			item.Line.Text = `{entry.Free} spare · ×{entry.Mult}`
		elseif item then
			item.Visible = false
		end
	end
	sheet.Empty.Visible = #self._list == 0
	grid.CanvasPosition = Vector2.zero
	-- a one-card job starts on the best card
	if job.Needs ~= "Pair" and self._list[1] then
		self._picks = { self._list[1].Id }
	end
	self:_paintPicks()
	self._frame.Picker.Visible = true
end

function SchedulesController:_closePicker()
	self._job = nil
	self._frame.Picker.Visible = false
end

function SchedulesController:_toggle(id: string)
	local job = self._job
	if not job then
		return
	end
	Sounds.Play("Click")
	if job.Needs ~= "Pair" then
		self._picks = { id }
	else
		local at = table.find(self._picks, id)
		local free = 0
		for _, e in self._list do
			if e.Id == id then
				free = e.Free
			end
		end
		local count = 0
		for _, p in self._picks do
			count += if p == id then 1 else 0
		end
		if at and (count >= free or #self._picks >= 2) then
			table.remove(self._picks, at) -- (tap again: take it back out)
		elseif #self._picks >= 2 then
			self._picks = { id }
		else
			table.insert(self._picks, id)
		end
	end
	self:_paintPicks()
end

function SchedulesController:_paintPicks()
	local job = self._job
	local sheet = self._frame.Picker.Sheet
	for i, item in self._items do
		local e = self._list[i]
		item.Ring.Visible = e ~= nil and table.find(self._picks, e.Id) ~= nil
	end
	local rows = sheet.Summary.Rows
	local bias = biasArtist()
	local ok, why = Schedules.Fits(job, self._picks, bias)
	local names = {}
	for _, id in self._picks do
		local info = Albums.Card(id)
		table.insert(names, info and info.Member.Name or "?")
	end
	if ok then
		local pay = Schedules.Pay(job, self._picks, bias, pinRate())
		local best = Albums.Card(self._picks[1])
		for _, id in self._picks do
			local info = Albums.Card(id)
			if info and best and Albums.RarityRank(info.Rarity.Key) > Albums.RarityRank(best.Rarity.Key) then
				best = info
			end
		end
		sheet.Summary.Heading.Text = `{table.concat(names, " & ")} {if #names > 1 then "go" else "goes"} on`
		rows.Base.Value.Text = commas(pay.Base)
		rows.Rarity.Visible = pay.Rarity > 0
		rows.Rarity.Label.Text = `{best and best.Rarity.Name or ""} ×{pay.Multiplier}`
		rows.Rarity.Value.Text = `+{commas(pay.Rarity)}`
		rows.Bias.Visible = pay.Bias > 0
		rows.Bias.Value.Text = `+{commas(pay.Bias)}`
		rows.Total.Value.Text = commas(pay.Coins)
		local extra = extraText(pay)
		rows.Extra.Visible = extra ~= ""
		rows.Extra.Value.Text = extra:gsub("^%+", "")
		rows.Back.Value.Text = os.date("%H:%M", os.time() + job.Minutes * 60)
		sheet.Send.Text = `SEND {string.upper(table.concat(names, " & "))}`
		sheet.Send.BackgroundColor3 = MINT
	else
		sheet.Summary.Heading.Text = why or "Pick a card"
		for _, n in { "Base", "Rarity", "Bias", "Total", "Extra", "Back" } do
			rows[n].Visible = n == "Base" or n == "Total"
		end
		rows.Base.Value.Text = commas(Schedules.BasePay(job, pinRate()))
		rows.Total.Value.Text = "–"
		sheet.Send.Text = if job.Needs == "Pair" then `PICK {2 - #self._picks} MORE` else "PICK A CARD"
		sheet.Send.BackgroundColor3 = SAND
	end
	for _, n in { "Base", "Total", "Back" } do
		if ok then
			rows[n].Visible = true
		end
	end
end

function SchedulesController:_send()
	local job = self._job
	if not job then
		return
	end
	local ok, why = Schedules.Fits(job, self._picks, biasArtist())
	local slot = self:_freeSlot()
	if not ok or not slot then
		Sounds.Play("Wrong")
		Juice.Shake(self._frame.Picker.Sheet.Send)
		Notify.Toast(if not slot then "All your slots are out" else why or "Pick a card")
		return
	end
	Sounds.Play("Click")
	ScheduleRemote:Fire({ Action = "Send", Slot = slot, Job = job.Key, Cards = table.clone(self._picks) })
	self:_closePicker()
end

-- [[ Replies ]]

function SchedulesController:_onReply(p: any)
	if not p.Ok then
		Sounds.Play("Wrong")
		Notify.Toast(p.Text or "Couldn't do that")
		return
	end
	if p.Action == "Send" then
		local info = p.Cards and Albums.Card(p.Cards[1])
		local job = Schedules.Job(p.Job)
		Notify.Show("Success", `{info and info.Member.Name or "Your card"} is off!`, `{job and job.Name or "On a job"} · back in {minutesText(job and job.Minutes or 0)}`)
	else
		Sounds.Play("Coins")
		local names = {}
		for _, id in p.Cards or {} do
			local info = Albums.Card(id)
			if info and not table.find(names, info.Member.Name) then
				table.insert(names, info.Member.Name)
			end
		end
		local who = if #names == 1 then names[1] elseif #names == 2 then `{names[1]} & {names[2]}` else `{#names} cards`
		local extra = extraText(p)
		Notify.Show("Success", `{who} {if #names == 1 then "is" else "are"} back!`, `+{commas(p.Coins or 0)} coins` .. (if extra ~= "" then ` · {extra}` else ""))
	end
	if self.State ~= "Inactive" then
		self:_paint()
	end
end

-- [[ Lifecycle ]]

function SchedulesController:Initialize(interface)
	self._interface = interface
	local f = interface:ResolveFrame("Interface", "Schedules")
	self._frame = f
	f.Visible = false
	ButtonScale.ApplyToDescendants(f)
	local j = self._janitor

	j:Add(f.Close.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	for i = 1, Constants.SLOTS + Constants.VIP_SLOTS do
		local row = f.Slots.List:FindFirstChild(`Slot{i}`)
		if row then
			j:Add(row.Collect.Activated:Connect(function()
				ScheduleRemote:Fire({ Action = "Collect", Slot = i })
			end))
			j:Add(row.Locked.Get.Activated:Connect(function()
				Sounds.Play("Click")
				local pass = ShopCatalog.GetPass("VIP")
				if pass and pass.GamePassId then
					MarketplaceService:PromptGamePassPurchase(LOCAL_PLAYER, pass.GamePassId)
				end
			end))
		end
	end
	for i = 1, 5 do
		local row = f.Board.Jobs:FindFirstChild(`Job{i}`)
		if row then
			j:Add(row.Send.Activated:Connect(function()
				local job = self._board[i]
				if not job then
					return
				end
				if row.Send.Text ~= "SEND" then
					Sounds.Play("Wrong")
					Juice.Shake(row.Send)
					Notify.Toast(if row.Send.Text == "OUT" then "Someone's already on this job" else "All your slots are out: collect one first")
					return
				end
				Sounds.Play("Click")
				self:_openPicker(job)
			end))
		end
	end
	local sheet = f.Picker.Sheet
	j:Add(sheet.Close.Activated:Connect(function()
		self:_closePicker()
	end))
	j:Add(f.Picker.Dim.Activated:Connect(function()
		self:_closePicker()
	end))
	j:Add(sheet.Send.Activated:Connect(function()
		self:_send()
	end))

	j:Add(ScheduleRemote:Connect(function(p)
		if type(p) == "table" and p.Message == "Schedule" then
			self:_onReply(p)
		end
	end), "Disconnect")
	j:Add(PlayerData.Inventory.Schedules.Observe(function()
		if self.State ~= "Inactive" then
			self:_paint()
		end
	end))
	j:Add(LOCAL_PLAYER:GetAttributeChangedSignal(Currencies.Get("Coins").Attribute):Connect(function()
		if self.State ~= "Inactive" then
			self:_paintCoins()
		end
	end))
	-- timers tick; a finished job turns into COLLECT; the board turns over every 4 hours
	local ticker = task.spawn(function()
		while true do
			task.wait(1)
			if self.State == "Active" then
				self:_tickSlots()
				if self._window ~= Schedules.Window() then
					self._window = Schedules.Window()
					self:_paintBoard()
				else
					self._frame.Board.Refresh.Text = `new jobs in {span(Schedules.EndsAt(self._window) - os.time())}`
				end
			end
		end
	end)
	j:Add(function()
		task.cancel(ticker)
	end)
end

function SchedulesController:Activate()
	self:_closePicker()
	self:_paint()
	self._frame.Visible = true
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function SchedulesController:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function SchedulesController:Destroy()
	self._janitor:Destroy()
end

return SchedulesController
