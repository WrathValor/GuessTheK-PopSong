--| BinderService
-- The K-POPPED! binder's money side (design boards "6 · Binder page + Collect", "32 · Binder · pin
-- 3 cards to earn"). Your PINNED cards (Inventory.Pins, Albums.PinSlots of them) earn coins an
-- hour (Modules/Library/Albums.EarnPerHour: rarity × level × bias × a finished album, ×2 with the 2× Coins pass,
-- Albums.Boost): the full rate while you're
-- online, AlbumConstants.OFFLINE_EARN of it while you're away, up to BINDER_CAP_SECONDS of
-- earnings. The rest of the binder earns nothing, so a
-- bigger binder isn't free money: owning every member of an album pays a one-time set bonus
-- instead (BinderService.ClaimSets, SET_BONUS_PER_MEMBER a member). The HUD's Binder card
-- shows what's waiting (Albums.Waiting on the client's mirror) and Collect pays it out.
--
-- The clock is two saved numbers (Rewards.BinderBank, Rewards.BinderAt): whenever the binder
-- changes, what the old rate earned is banked first (BinderService.Bank), so a new card never
-- pays for the hours before you had it and a sold one keeps what it already earned. Online
-- players are banked at full rate every ONLINE_BANK_SECONDS, so the time since the last bank
-- when someone joins is their time away: it's banked at OFFLINE_EARN as they join, and what it
-- earned goes on the player for the "While you were away" pop-up (attributes AwaySeconds,
-- AwayCoins, AwayCapped = they were away longer than the binder holds).
--
-- Event cards: while an event with Binder rates is live (Constants/LiveEvents), each pinned card
-- from its set also earns the event's currency (Albums.EventRate: low, plain rates) on the same
-- clock, banked in Events.BinderBank, and Collect pays it into Events.Currency too. It only
-- earns once the player's event save is on the live event (EventService settles it).
--
-- Selling: any card but a One of One, one copy at a time, for its rarity's Sell price. Selling
-- the last copy of a card of your bias needs Confirm = true (the client's second tap). Selling a
-- numbered card gives up its highest serial (Engine/SerialService).
--
-- Pinning: a card you own, into a free slot, or in place of a pinned one (Replace = its id);
-- selling your last copy of a pinned card unpins it.
--
-- Auto-pin (Settings.AutoPin, on by default): whenever your cards, bias or pin slots change,
-- and as you join, empty slots fill with your best earners and a better pull swaps out
-- a weaker pin (Albums.AutoPins). Players weren't pinning, so their binder earned nothing.
-- Unpinning by hand leaves the slot empty until your cards next change. Turned off, pins only
-- change when you pin by hand.
--
-- BinderRemote request: { Action = "Collect" }
--                       { Action = "Pin", Card = card id, Replace = pinned card id? }
--                       { Action = "Unpin", Card = card id }
--                       { Action = "Sell", Card = card id, Where = "Reveal" | "Binder", Confirm? }
--                       { Action = "Owners", Album = album id }  (the binder page's One of One slots)
-- Reply:                { Message = "Binder", Action, Ok, Text?, Coins?, Card?, Copies?, Confirm? }
--                       Collect: …, Coins, Event? = the event currency paid (0 when none)
--                       Owners: { …, Album, Owners = { [member key] = owner's name } }
--                       Pin / Unpin: { …, Card, Pins = Inventory.Pins value, Full? = no free slot }
-- Pushed:               { Message = "Binder", Action = "SetBonus", Ok = true, Albums = { ids }, Coins }
-- Pushed:               { Message = "Binder", Action = "AutoPin", Ok = true, Added = { card ids }, Pins }
--   Confirm = true on a Sell reply: it's the last copy of your bias's card, ask again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local LiveEvents = require(ReplicatedStorage.Constants.LiveEvents)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Analytics = require(script.Parent.Analytics)
local SerialService = require(script.Parent.SerialService)
local RewardsService = require(script.Parent.RewardsService)
local CardUps = require(ReplicatedStorage.Modules.Library.CardUps)

local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")

local BinderService = {}

local busy: { [Player]: boolean } = {}
local arrived: { [Player]: boolean } = {} -- the time away has been banked (at OFFLINE_EARN)

-- [[ The clock ]]

-- Coins waiting for this player now: (whole coins, exact). share: the part of the rate earned
-- since the last bank (1 online, the default; OFFLINE_EARN for time away).
function BinderService.Waiting(data, now: number?, share: number?): (number, number)
	local cards = data.Inventory.Cards.Get() or {}
	local lv = Upgrades.Levels(data)
	local rate = Albums.Rate(cards, data.Inventory.Bias.Get(), data.Inventory.Pins.Get(), Albums.Boost(data.GamePasses, lv), lv)
	return Albums.Waiting(data.Rewards.BinderBank.Get(), data.Rewards.BinderAt.Get(), rate, now or os.time(), share, lv)
end

-- The event currency waiting (whole, exact): pinned cards from the live event's set
-- (LiveEvents Binder rates), on the binder's clock. Nothing earns until the player's event
-- save is on the live event.
function BinderService.EventWaiting(data, now: number?, share: number?): (number, number)
	now = now or os.time()
	local live = LiveEvents.Current(now)
	local rate = 0
	if live and data.Events.Id.Get() == live.Id then
		local lv = Upgrades.Levels(data)
		rate = Albums.EventRate(data.Inventory.Cards.Get() or {}, data.Inventory.Pins.Get(), lv, live)
	end
	return Albums.EventWaiting(data.Events.BinderBank.Get(), data.Rewards.BinderAt.Get(), rate, now, share, Upgrades.Levels(data))
end

-- Banks what the binder has earned at its current rate and restarts the clock. Call it inside
-- the same PlayerData.Batch as any change to Inventory.Cards or Inventory.Bias, before the change.
-- (it doesn't yield)
function BinderService.Bank(data, now: number?, share: number?)
	now = now or os.time()
	local _, exact = BinderService.Waiting(data, now, share)
	local _, event = BinderService.EventWaiting(data, now, share)
	data.Rewards.BinderBank.Set(math.floor(exact * 100))
	data.Events.BinderBank.Set(math.floor(event * 100))
	data.Rewards.BinderAt.Set(now)
end

-- [[ Requests ]]

local function reply(player: Player, action: string, ok: boolean, text: string?, extra: { [string]: any }?)
	local packet = { Message = "Binder", Action = action, Ok = ok, Text = text }
	for k, v in extra or {} do
		packet[k] = v
	end
	BinderRemote:Fire(player, packet)
end

local function collect(player: Player, data)
	local now = os.time()
	local coins, exact = BinderService.Waiting(data, now)
	local flakes, flakesExact = BinderService.EventWaiting(data, now)
	-- (only paid while the save is on the live event: it's settled into coins otherwise)
	local live = LiveEvents.Current(now)
	if not (live and data.Events.Id.Get() == live.Id) then
		flakes, flakesExact = 0, 0
	end
	if coins < 1 and flakes < 1 then
		return reply(player, "Collect", false, "Nothing to collect yet")
	end
	PlayerData.Batch(player, function()
		if coins > 0 then
			Currencies.Data(data, "Coins").Increment(coins)
		end
		if flakes > 0 then
			data.Events.Currency.Increment(flakes)
		end
		data.Rewards.BinderBank.Set(math.floor((exact - coins) * 100))
		data.Events.BinderBank.Set(math.floor((flakesExact - flakes) * 100))
		data.Rewards.BinderAt.Set(now)
	end)
	if coins > 0 then
		local balance = Currencies.Data(data, "Coins").Get()
		Analytics.Event(player, "BinderCollected", coins)
		Analytics.Economy(player, "Source", "Coins", coins, balance, AnalyticsEvents.Transactions.Binder, "Collect")
	end
	if flakes > 0 then
		Analytics.Economy(player, "Source", "EventCurrency", flakes, data.Events.Currency.Get(), AnalyticsEvents.Transactions.Binder, "Collect")
	end
	-- Fan buzz (Modules/Library/CardUps): pinned cards with it pay XP, a share of the coins
	local lv = Upgrades.Levels(data)
	local buzz = math.floor(coins * CardUps.Buzz((lv :: any).CardUps, data.Inventory.Pins.Get(), Albums.PinSlots(lv)))
	if buzz > 0 then
		PlayerData.Batch(player, function()
			data.Player.XP.Increment(buzz)
		end)
		Analytics.Economy(player, "Source", "XP", buzz, data.Player.XP.Get(), AnalyticsEvents.Transactions.Binder, "FanBuzz")
	end
	reply(player, "Collect", true, nil, { Coins = coins, Event = flakes, XP = if buzz > 0 then buzz else nil })
	RewardsService.RecordStats(player, { Collects = 1, BinderCoins = coins })
	Analytics.Onboarding(player, "CollectedCoins")
	Analytics.OnboardStep(player, "Collected", data)
end

local function sell(player: Player, data, cardId: any, where: any, confirm: boolean)
	if type(cardId) ~= "string" then
		return
	end
	local card = Albums.Card(cardId)
	local copies = data.Inventory.Cards[cardId].Get() or 0
	if not card or copies < 1 then
		return reply(player, "Sell", false, "You don't have that card", { Card = cardId })
	end
	local price = Albums.SellPrice(cardId)
	if not price then
		local why = if card.Album.Exclusive then "Gift-only cards can't be sold" else `{card.Rarity.Name} cards can't be sold`
		return reply(player, "Sell", false, why, { Card = cardId })
	end
	if copies == 1 and not confirm and Albums.IsBias(card.Album, card.Member.Key, data.Inventory.Bias.Get()) then
		return reply(player, "Sell", false, nil, { Card = cardId, Confirm = true })
	end
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		if copies <= 1 then
			data.Inventory.Cards.Remove(cardId)
			local pins = Albums.Pins(data.Inventory.Pins.Get())
			local at = table.find(pins, cardId)
			if at then
				table.remove(pins, at)
				data.Inventory.Pins.Set(Albums.PinValue(pins))
			end
		else
			data.Inventory.Cards[cardId].Set(copies - 1)
		end
		-- a numbered card: a copy still waiting for its number goes first, else the highest
		-- serial (you keep your best number; Engine/SerialService)
		local waiting = data.Inventory.SerialsPending[cardId].Get() or 0
		if not Albums.Numbered(cardId) then
			-- (nothing to give up)
		elseif waiting > 0 then
			if waiting <= 1 then
				data.Inventory.SerialsPending.Remove(cardId)
			else
				data.Inventory.SerialsPending[cardId].Set(waiting - 1)
			end
		else
			local left = Albums.DropSerial(data.Inventory.Serials[cardId].Get())
			if left == "" or copies <= 1 then
				data.Inventory.Serials.Remove(cardId)
			else
				data.Inventory.Serials[cardId].Set(left)
			end
		end
		Currencies.Data(data, "Coins").Increment(price)
	end)
	local whereName = if where == "Reveal" then "Reveal" else "Binder"
	Analytics.Event(player, "CardSold", price, card.Rarity.Key, whereName)
	Analytics.Economy(player, "Source", "Coins", price, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.CardSell, card.Rarity.Key)
	reply(player, "Sell", true, nil, { Card = cardId, Coins = price, Copies = copies - 1 })
	RewardsService.RecordStats(player, { Sold = 1 })
end

-- the One of One owners of an album's members, for the binder page
local function owners(player: Player, albumId: any)
	local album = type(albumId) == "string" and Albums.Get(albumId)
	if not album then
		return
	end
	local ids, byId = {}, {}
	for _, member in album.Members do
		local id = Albums.CardId(album.Id, member.Key, "oneofone")
		table.insert(ids, id)
		byId[id] = member.Key
	end
	local list = {}
	for id, name in SerialService.Owners(ids) do
		list[byId[id]] = name
	end
	reply(player, "Owners", true, nil, { Album = album.Id, Owners = list })
end

-- [[ History ]]

-- a card's numbered copies you own (up to 3, lowest first): who rolled each and its owners
local function history(player: Player, data, cardId: any)
	if type(cardId) ~= "string" or not Albums.Numbered(cardId) then
		return
	end
	local records = {}
	for i, serial in Albums.Serials(data.Inventory.Serials[cardId].Get()) do
		if i > 3 then
			break
		end
		local r = SerialService.History(cardId, serial)
		if type(r) == "table" then
			records[tostring(serial)] = r
		end
	end
	reply(player, "History", true, nil, { Card = cardId, Records = records })
end

-- [[ Pins ]]

local function pin(player: Player, data, cardId: any, replace: any)
	if type(cardId) ~= "string" or not Albums.Card(cardId) or (data.Inventory.Cards[cardId].Get() or 0) < 1 then
		return reply(player, "Pin", false, "You don't have that card", { Card = cardId })
	end
	local pins = Albums.Pins(data.Inventory.Pins.Get())
	if table.find(pins, cardId) then
		return reply(player, "Pin", true, nil, { Card = cardId, Pins = Albums.PinValue(pins) })
	end
	local slots = Albums.PinSlots(Upgrades.Levels(data))
	-- (pins past the unlocked slots, or of cards no longer owned, make room first)
	for i = #pins, 1, -1 do
		if i > slots or (data.Inventory.Cards[pins[i]].Get() or 0) < 1 then
			table.remove(pins, i)
		end
	end
	if type(replace) == "string" and table.find(pins, replace) then
		pins[table.find(pins, replace) :: number] = cardId
	elseif #pins < slots then
		table.insert(pins, cardId)
	else
		return reply(player, "Pin", false, "Your pins are full: swap one out", { Card = cardId, Full = true, Pins = Albums.PinValue(pins) })
	end
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		data.Inventory.Pins.Set(Albums.PinValue(pins))
	end)
	reply(player, "Pin", true, nil, { Card = cardId, Pins = Albums.PinValue(pins) })
	RewardsService.RecordStats(player, { Pins = 1 })
	Analytics.Onboarding(player, "PinnedCard")
	Analytics.OnboardStep(player, "Pinned", data) -- (by hand: auto-pin is the onboarding funnel's PinnedCard only)
end

local function unpin(player: Player, data, cardId: any)
	local pins = Albums.Pins(data.Inventory.Pins.Get())
	local at = type(cardId) == "string" and table.find(pins, cardId)
	if at then
		table.remove(pins, at)
		PlayerData.Batch(player, function()
			BinderService.Bank(data)
			data.Inventory.Pins.Set(Albums.PinValue(pins))
		end)
	end
	reply(player, "Unpin", true, nil, { Card = cardId, Pins = Albums.PinValue(pins) })
end

-- [[ Auto-pin ]]

-- Fills and upgrades the pins when Settings.AutoPin is on (Albums.AutoPins), banking first.
-- Returns the card ids it pinned. (no yield)
function BinderService.AutoPin(player: Player, data): { string }
	if data.Settings.AutoPin.Get() == false then
		return {}
	end
	local cards = data.Inventory.Cards.Get() or {}
	local before = data.Inventory.Pins.Get()
	local lv = Upgrades.Levels(data)
	local pins, added = Albums.AutoPins(cards, data.Inventory.Bias.Get(), before, Albums.PinSlots(lv), (lv :: any).CardUps)
	local value = Albums.PinValue(pins)
	if #added == 0 or value == before then
		return {}
	end
	PlayerData.Batch(player, function()
		BinderService.Bank(data)
		data.Inventory.Pins.Set(value)
	end)
	reply(player, "AutoPin", true, nil, { Added = added, Pins = value })
	Analytics.Onboarding(player, "PinnedCard")
	return added
end

-- runs AutoPin once after a burst of changes (a pack's pulls land together)
local function watchAutoPin(player: Player, data)
	local pending = false
	local function check()
		if pending then
			return
		end
		pending = true
		task.delay(0.5, function()
			pending = false
			if player.Parent and arrived[player] then
				local ok, err = pcall(BinderService.AutoPin, player, data)
				if not ok then
					warn(`[BinderService] AutoPin failed for {player.Name}: {err}`)
				end
			end
		end)
	end
	data.Inventory.Cards.Observe(check)
	data.Inventory.Bias.Observe(check)
	data.Inventory.ShopUpgrades.Observe(check)
	data.Settings.AutoPin.Observe(check)
	check()
end

-- [[ Set bonuses ]]

-- Pays the set bonus for each complete album (every member owned, any rarity) not paid yet:
-- `albumIds` (just pulled) or every album. Returns the coins paid and the album ids. (no yield)
function BinderService.ClaimSets(player: Player, data, albumIds: { string }?): (number, { string })
	local cards = data.Inventory.Cards.Get() or {}
	local paid, coins = {}, 0
	local list = {}
	if albumIds then
		for _, id in albumIds do
			table.insert(list, Albums.Get(id))
		end
	else
		list = Albums.All()
	end
	for _, album in list do
		if album and not data.Rewards.Claimed.Has(Albums.SetKey(album)) and Albums.Complete(cards, album) then
			table.insert(paid, album.Id)
			coins += Albums.SetBonus(album)
		end
	end
	if #paid == 0 then
		return 0, paid
	end
	PlayerData.Batch(player, function()
		for _, id in paid do
			data.Rewards.Claimed.Add(Albums.SetKey(Albums.Get(id) :: any))
		end
		Currencies.Data(data, "Coins").Increment(coins)
	end)
	Analytics.Economy(player, "Source", "Coins", coins, Currencies.Data(data, "Coins").Get(), AnalyticsEvents.Transactions.Binder, "SetBonus")
	reply(player, "SetBonus", true, nil, { Albums = paid, Coins = coins })
	return coins, paid
end

-- [[ Lifecycle ]]

function BinderService.Start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		arrived[player] = nil
	end)
	-- joining: the time since the last bank was spent away, so it earns at OFFLINE_EARN
	local function joined(player: Player)
		local ok, data = pcall(PlayerData.WaitForData, player)
		if ok and data and player.Parent then
			local now, since = os.time(), data.Rewards.BinderAt.Get() or 0
			local before = BinderService.Waiting(data, since)
			BinderService.Bank(data, now, AlbumConstants.OFFLINE_EARN)
			arrived[player] = true
			-- for the "While you were away" pop-up (MarketAwayController)
			if since > 0 then
				local after = BinderService.Waiting(data, now)
				player:SetAttribute("AwaySeconds", now - since)
				player:SetAttribute("AwayCoins", math.max(0, after - before))
				player:SetAttribute("AwayCapped", now - since > Upgrades.CapSeconds(Upgrades.Levels(data)))
			end
			watchAutoPin(player, data)
		end
	end
	for _, player in Players:GetPlayers() do
		task.spawn(joined, player)
	end
	Players.PlayerAdded:Connect(joined)
	-- online: bank everyone at the full rate now and then
	task.spawn(function()
		while true do
			task.wait(AlbumConstants.ONLINE_BANK_SECONDS)
			for _, player in Players:GetPlayers() do
				local data = PlayerData.Get(player)
				if data and arrived[player] and not busy[player] then
					pcall(BinderService.Bank, data)
				end
			end
		end
	end)
	BinderRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" or busy[player] then
			return
		end
		local data = PlayerData.Get(player)
		if not data then
			return
		end
		busy[player] = true
		local ok, err = pcall(function()
			if packet.Action == "Collect" then
				collect(player, data)
			elseif packet.Action == "Sell" then
				sell(player, data, packet.Card, packet.Where, packet.Confirm == true)
			elseif packet.Action == "Owners" then
				owners(player, packet.Album)
			elseif packet.Action == "History" then
				history(player, data, packet.Card)
			elseif packet.Action == "Pin" then
				pin(player, data, packet.Card, packet.Replace)
			elseif packet.Action == "Unpin" then
				unpin(player, data, packet.Card)
			end
		end)
		busy[player] = nil
		if not ok then
			warn(`[BinderService] {packet.Action} failed for {player.Name}: {err}`)
			reply(player, tostring(packet.Action), false, "Something went wrong, try again")
		end
	end)
end

return BinderService
