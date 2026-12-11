--| MarketAwayController ("MarketAway")
-- The "While you were away" pop-up (Interface.Frames.MarketAway, built by ./Build from design
-- board "67b · Market · Away pop-up + ended toast"). Once a session, a few seconds after joining
-- and only back in the lobby (no screen open, past the first-time tutorial), when there's news:
--   • Binder: what your pinned cards earned while you were away (Engine/BinderService puts it
--     on the player as you join: AwayCoins, AwaySeconds, AwayCapped = the binder filled up),
--     shown from MIN_AWAY_COINS after at least MIN_AWAY_SECONDS away
--   • Market: listings that sold before you joined (Inventory.Listings, W) and aren't collected
--     yet, or ran out unsold since you last looked (Inventory.MarketLog "Ended" after
--     MarketSeen): up to 3 cards (+N more)
--   • Wishlist: cards you want that were listed since you last looked at the Market
--     (Engine/WishlistService puts the count on the player as "AwayWish"): VIEW opens the
--     Market's Wishlist tab
--   • Next: the top thing to do now (Modules/UI/WaitList, design board "123 · While you wait"),
--     e.g. "NEXT · J-HOPE IS BACK" with COLLECT, so coming back starts with an action
-- The sections there's news for stack up and the panel's height follows. Then the coins
-- waiting (the binder's whole bank + the Market's), SEE MY LISTINGS (OPEN BINDER with no
-- listings), and COLLECT ALL (BinderRemote "Collect" + MarketRemote "CollectAll";
-- MarketController shows the Market's coins). Showing the listings counts as looking
-- (MarketRemote "Seen"), so the ended ones leave the HUD badge.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local WaitList = require(ReplicatedStorage.Modules.UI.WaitList)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local UITypes = require(ReplicatedStorage.Types.UITypes)

local Build = require(script.Build)

-- -------------------------------- Variables ------------------------------- --
local MarketRemote = Bridgenet.ReferenceBridge("MarketRemote")
local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")
local ScheduleRemote = Bridgenet.ReferenceBridge("ScheduleRemote")
local LOCAL_PLAYER = Players.LocalPlayer

local C = Color3.fromHex
local PINK = C("FF9EC4")
local SAND = C("F3EEE0")
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")

local DELAY = 8 -- seconds after joining before it can show (the server's join check settles first)
local POLL = 2
local GIVE_UP = 600 -- stop waiting for the lobby after this long
local MIN_AWAY_SECONDS = 300 -- the binder line needs at least this long away
local MIN_AWAY_COINS = 1
local PAD, GAP = 28, 16
local ROW_GAP = 10 -- between the pins / wishlist / next rows (was GAP + 4: too airy, and with every
-- section showing the panel ran past the screen)

-- --------------------------------- Helpers -------------------------------- --
local function get(path, fallback)
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else fallback
end

local function commas(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- "5h 12m", "12m", "2d 3h"
local function duration(seconds: number): string
	local m = math.floor(seconds / 60)
	local h, d = m // 60, m // 1440
	if d > 0 then
		return `{d}d {h % 24}h`
	elseif h > 0 then
		return `{h}h {m % 60}m`
	end
	return `{math.max(m, 1)}m`
end

-- the binder: (coins earned while away, or 0 when there's nothing to say), and its whole bank now
local function binder(): (number, number, number)
	local lv = Upgrades.Levels(PlayerData)
	local cards = get(PlayerData.Inventory.Cards, {})
	local rate = Albums.Rate(cards, get(PlayerData.Inventory.Bias, nil), get(PlayerData.Inventory.Pins, ""), Albums.Boost(PlayerData.GamePasses, lv), lv)
	local waiting = Albums.Waiting(get(PlayerData.Rewards.BinderBank, 0), get(PlayerData.Rewards.BinderAt, os.time()), rate, os.time(), nil, lv)
	local away = LOCAL_PLAYER:GetAttribute("AwayCoins")
	local seconds = LOCAL_PLAYER:GetAttribute("AwaySeconds")
	local earned = if type(away) == "number" and type(seconds) == "number" and seconds >= MIN_AWAY_SECONDS and away >= MIN_AWAY_COINS then away else 0
	return earned, waiting, rate
end

-- wishlisted cards listed while you were away (0 when none)
local function wished(): number
	local n = LOCAL_PLAYER:GetAttribute("AwayWish")
	return if type(n) == "number" then n else 0
end

-- what to show: { { C, R?, Sold, Coins? } } (sold first), and the coins waiting
local function gather(): ({ { [string]: any } }, number)
	local items, coins = {}, 0
	for _, json in get(PlayerData.Inventory.Listings, {}) do
		local l = MarketConstants.Decode(json)
		if l and l.S == "Sold" then
			local pay = MarketConstants.Payout(l.P or 0)
			coins += pay
			if l.W and Albums.Card(l.C) then
				table.insert(items, { C = l.C, R = l.R, Sold = true, Coins = pay, T = l.T or 0 })
			end
		end
	end
	table.sort(items, function(a, b)
		return a.T > b.T
	end)
	local seen = get(PlayerData.Inventory.MarketSeen, 0)
	local log = get(PlayerData.Inventory.MarketLog, {})
	for i = #log, 1, -1 do
		local e = MarketConstants.Decode(log[i])
		if e and e.K == "Ended" and (e.T or 0) > seen and Albums.Card(e.C) then
			table.insert(items, { C = e.C, Sold = false })
		end
	end
	return items, coins
end

-- ---------------------------------- Class --------------------------------- --
local MarketAway = {}
MarketAway.__index = MarketAway

function MarketAway.new()
	local self = setmetatable({}, MarketAway)
	self.Name = "MarketAway"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._coins = 0 -- the Market's
	self._binderCoins = 0 -- the binder's whole bank
	self._listings = false
	return (self :: any) :: UITypes.Controller
end

function MarketAway:Initialize(interface)
	self._interface = interface
	local j = self._janitor
	self._frame = interface:ResolveFrame("Interface", "MarketAway")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	local panel = self._frame.Panel

	j:Add(panel.SeeListings.Activated:Connect(function()
		Sounds.Play("Click")
		self._interface:Close(self.Name)
		local listings = self._listings
		task.delay(0.25, function()
			if self._interface.Mode == "Gameplay" then
				if listings then
					self._interface:Open("Market", "Listings")
				else
					self._interface:Open("Binder")
				end
			end
		end)
	end))
	local wishRow = panel:FindFirstChild("Wish")
	if wishRow then
		j:Add(wishRow.View.Activated:Connect(function()
			Sounds.Play("Click")
			LOCAL_PLAYER:SetAttribute("AwayWish", nil)
			self._interface:Close(self.Name)
			task.delay(0.25, function()
				if self._interface.Mode == "Gameplay" then
					self._interface:Open("Market", "Wishlist")
				end
			end)
		end))
	end
	local nextRow = panel:FindFirstChild("Next")
	if nextRow then
		j:Add(nextRow.Go.Activated:Connect(function()
			local it = self._next
			if not it then
				return
			end
			if it.Collect == "Schedules" then
				ScheduleRemote:Fire({ Action = "CollectAll" })
				nextRow.Visible = false
				return
			end
			Sounds.Play("Click")
			self._interface:Close(self.Name)
			task.delay(0.25, function()
				if self._interface.Mode == "Gameplay" and it.Open then
					self._interface:Open(table.unpack(it.Open))
				end
			end)
		end))
	end
	j:Add(panel.CollectAll.Activated:Connect(function()
		if self._coins > 0 then
			MarketRemote:Fire({ Action = "CollectAll" })
		end
		if self._binderCoins >= 1 then
			BinderRemote:Fire({ Action = "Collect" })
			Sounds.Play("Coins")
		elseif self._coins > 0 then
			Sounds.Play("Click")
		end
		self._interface:Close(self.Name)
	end))

	-- once, when the lobby's free
	j:Add(task.spawn(function()
		local started = os.clock()
		task.wait(DELAY)
		while os.clock() - started < GIVE_UP do
			local ready = get(PlayerData.Settings.Onboard, "") == "Done"
				and self._interface.Mode == "Gameplay"
				and self._interface.ActiveController == nil
				and not LOCAL_PLAYER:GetAttribute("Stage")
			if ready then
				local items = gather()
				local back = false
				for _, it in WaitList.Items() do
					back = back or it.Key == "ScheduleBack"
				end
				if #items > 0 or binder() > 0 or wished() > 0 or back then
					self._interface:Open(self.Name)
					return
				elseif os.clock() - started > DELAY + 20 then
					return -- (nothing: the wishlist's count can take a moment to arrive, so it waits that long)
				end
			end
			task.wait(POLL)
		end
	end), true)
end

function MarketAway:_paint()
	local panel = self._frame.Panel
	local items, coins = gather()
	local earned, waiting, rate = binder()
	self._coins = coins
	self._binderCoins = waiting
	self._listings = #items > 0
	local y = 88

	-- how long you were gone
	local seconds = LOCAL_PLAYER:GetAttribute("AwaySeconds")
	panel.Sub.Text = if type(seconds) == "number" and seconds > 0 then `You were gone {duration(seconds)}` else "Since you last played"

	-- the binder
	local showBinder = earned > 0
	panel.Binder.Visible, panel.BinderShadow.Visible = showBinder, showBinder
	if showBinder then
		panel.Binder.Position = UDim2.fromOffset(PAD, y)
		panel.BinderShadow.Position = UDim2.fromOffset(PAD + 4, y + 4)
		panel.Binder.Earned.Amount.Text = `+{commas(earned)}`
		local pinned = math.min(#Albums.Pins(get(PlayerData.Inventory.Pins, "")), Albums.PinSlots(Upgrades.Levels(PlayerData)))
		local rateText = if rate % 1 == 0 then commas(rate) else string.format("%.1f", rate)
		panel.Binder.Detail.Text = if LOCAL_PLAYER:GetAttribute("AwayCapped") == true
			then "Your binder filled up. Upgrade Storage to hold more"
			else `{pinned} pinned · {rateText} an hour · half rate while away`
		y += panel.Binder.Size.Y.Offset + ROW_GAP
	end

	-- the wishlist
	local wish = wished()
	local wishRow = panel:FindFirstChild("Wish")
	if wishRow then
		local show = wish > 0
		wishRow.Visible, panel.WishShadow.Visible = show, show
		if show then
			wishRow.Position = UDim2.fromOffset(PAD, y)
			panel.WishShadow.Position = UDim2.fromOffset(PAD + 4, y + 4)
			wishRow.Detail.Text = if wish == 1 then "A card you want was listed" else `{wish} cards you want were listed`
			y += wishRow.Size.Y.Offset + ROW_GAP
		end
	end

	-- the top thing to do next (never the fallback: there's always something better to say), in
	-- the stack with the pins and wishlist rows, above the Market
	local nextRow = panel:FindFirstChild("Next")
	if nextRow then
		local top = WaitList.Items()[1]
		if top and top.Key == "Room" then
			top = nil
		end
		self._next = top
		nextRow.Visible, panel.NextShadow.Visible = top ~= nil, top ~= nil
		if top then
			nextRow.Position = UDim2.fromOffset(PAD, y)
			panel.NextShadow.Position = UDim2.fromOffset(PAD + 4, y + 4)
			nextRow.IconBox.BackgroundColor3 = C(top.Colour)
			nextRow.IconBox.Icon.Image = top.Icon or ""
			nextRow.Label.Text = string.upper(`Next · {top.Title}`)
			nextRow.Detail.Text = if top.Chip then `{top.Sub} · {string.lower(top.Chip)}` else top.Sub
			nextRow.Go.Text = top.Button
			y += nextRow.Size.Y.Offset + ROW_GAP
		end
	end

	-- the Market
	local showMarket = #items > 0
	panel.MarketHeading.Visible, panel.Cards.Visible = showMarket, showMarket
	panel.MarketHeading.Position = UDim2.fromOffset(PAD, y)
	if showMarket then
		y += 24
		panel.Cards.Position = UDim2.fromOffset(0, y)
		y += panel.Cards.Size.Y.Offset
	end
	for i = 1, Build.SLOTS do
		local slot = panel.Cards[`Slot{i}`]
		local it = items[i]
		slot.Visible = it ~= nil
		if it then
			local card = Albums.Card(it.C) :: any
			Photocard.Paint(slot.Card, it.C, 1, if (it.R or 0) > 0 then it.R else nil)
			-- (the label is called "Name", which slot.Name reads as the slot's own name, a string)
			local nameLabel = slot:FindFirstChild("Name") :: TextLabel?
			if nameLabel then
				nameLabel.Text = card.Member.Name
			end
			slot.Tag.Text = if it.Sold then `SOLD · +{commas(it.Coins)}` else "ENDED · in binder"
			slot.Tag.BackgroundColor3 = if it.Sold then PINK else SAND
		end
	end
	local more = #items - Build.SLOTS
	panel.More.Visible = showMarket and more > 0
	panel.More.Text = `+{more} more in My listings`
	panel.More.Position = UDim2.fromOffset(0, y + 2)
	if showMarket then -- (only under the cards: with no Market section it left an empty gap)
		y += if panel.More.Visible then 22 + GAP else GAP
	end

	-- the coins waiting, then the buttons; the panel's height follows
	local total = coins + waiting
	panel.Collect.Position = UDim2.fromOffset(PAD, y)
	panel.Collect.Inner.Amount.Text = if total > 0 then `{commas(total)} to collect` else "Nothing to collect"
	panel.Collect.BackgroundColor3 = if total > 0 then C("FFE07A") else SAND
	y += panel.Collect.Size.Y.Offset + GAP + 4
	for _, name in { "SeeListings", "CollectAll" } do
		local b, shadow = panel[name], panel[name .. "Shadow"]
		local h = b.Size.Y.Offset
		b.Position = UDim2.fromOffset(b.Position.X.Offset, y + h / 2)
		shadow.Position = UDim2.fromOffset(shadow.Position.X.Offset, y + 3)
	end
	panel.SeeListings.Text = if showMarket then "SEE MY LISTINGS" else "OPEN BINDER"
	panel.CollectAll.Text = if total > 0 then "COLLECT ALL" else "OK"
	panel.CollectAll.BackgroundColor3 = if total > 0 then MINT else WHITE
	local H = y + panel.CollectAll.Size.Y.Offset + PAD
	local W = panel.Size.X.Offset
	panel.Size = UDim2.fromOffset(W, H)
	panel.Position = UDim2.fromOffset(640 - W / 2, 360 - H / 2)
	self._frame.PanelShadow.Size = panel.Size
	self._frame.PanelShadow.Position = UDim2.fromOffset(640 - W / 2 + 8, 360 - H / 2 + 8)
end

function MarketAway:Activate()
	self:_paint()
	self._frame.Visible = true
	if self._listings then
		MarketRemote:Fire({ Action = "Seen" })
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	Juice.Pop(self._frame.Panel.Collect, 0.15)
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function MarketAway:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
	end)
end

function MarketAway:Destroy()
	self._janitor:Destroy()
end

return MarketAway
