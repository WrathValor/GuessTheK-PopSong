--| WaitList
-- What to do while your pins earn (design board "123 · While you wait"): the lobby's While you
-- wait panel (HUDController) and the "Next:" row of the While you were away pop-up
-- (MarketAwayController) both show the top of this list. Client only (reads PlayerData.Client).
--   WaitList.Items(opts?) → { Item } best first, never empty (the fallback is always last)
--     opts.Rewards = quests + level rewards ready to claim (HUDController's Quests count)
--   Item = { Key, Title, Sub, Button, Colour (hex), Icon, Chip?, Open = { frame, args }?,
--            Collect = "Schedules"? (collected in place: ScheduleRemote CollectAll),
--            Always = true? (always on the list: play a duel / Encore, the room; not news, so
--            not counted on the HUD chip and never unfolds the panel) }
-- Order: 1 ends soon · 2 ready to collect · 3 ready to do · 4 something to play · 5 fallback.
--   WaitList.Pins() → rate (coins an hour), waiting (coins), fill (0–1 of the binder's cap)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local TradeIns = require(ReplicatedStorage.Modules.Library.TradeIns)
local Schedules = require(ReplicatedStorage.Modules.Library.Schedules)
local MarketConstants = require(ReplicatedStorage.Constants.MarketConstants)
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)

local LOCAL_PLAYER = Players.LocalPlayer

-- icons: the HUD's drawn ones and the street's badge art
local ICON = {
	Schedule = "rbxassetid://107374560329984", -- the HUD's Daily Rewards calendar
	Song = "rbxassetid://105310844319339", -- the Daily Song badge (a note)
	Trade = "rbxassetid://97525249665278", -- the trade-in badge (swap arrows)
	Quests = "rbxassetid://76532358558493",
	Market = "rbxassetid://108322757402267",
	Packs = "rbxassetid://91499562174663",
	Binder = "rbxassetid://117698097103164",
	Room = "rbxassetid://78468210045054", -- the fan room badge (a house)
	Duel = "rbxassetid://70917590170018", -- SeasonConstants.ICONS.Duel
	Encore = "rbxassetid://74346417839400", -- SeasonConstants.ICONS.Streak (a flame)
}
local SONG_SOON = 3 * 3600 -- the Daily Song "ends soon" from this long before the UTC day ends

local WaitList = {}
WaitList.ICON = ICON

local function get(path, fallback)
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else fallback
end

local function hoursLeft(seconds: number): string
	local h = math.ceil(seconds / 3600)
	return if h <= 1 then `{math.max(1, math.ceil(seconds / 60))} MIN LEFT` else `{h} H LEFT`
end

function WaitList.Pins(): (number, number, number)
	local lv = Upgrades.Levels(PlayerData)
	local rate = Albums.Rate(get(PlayerData.Inventory.Cards, {}), get(PlayerData.Inventory.Bias, nil), get(PlayerData.Inventory.Pins, ""), Albums.Boost(PlayerData.GamePasses, lv), lv)
	local waiting = Albums.Waiting(get(PlayerData.Rewards.BinderBank, 0), get(PlayerData.Rewards.BinderAt, os.time()), rate, os.time(), nil, lv)
	local cap = rate * Upgrades.CapSeconds(lv) / 3600
	return rate, waiting, if cap > 0 then math.clamp(waiting / cap, 0, 1) else 0
end

function WaitList.Items(opts: any?): { any }
	opts = opts or {}
	local now = os.time()
	local out = {}
	local function add(rank: number, item: any)
		item.Rank = rank
		item.Order = #out
		table.insert(out, item)
	end
	local cards = get(PlayerData.Inventory.Cards, {})
	local pins = get(PlayerData.Inventory.Pins, "")

	-- the Daily Song: ends soon (its last hours), else something to play
	local songDone = get(PlayerData.DailySong.Day, 0) == RewardsCatalog.Day(now) and get(PlayerData.DailySong.Done, false) == true
	if not songDone then
		local left = RewardsCatalog.SecondsLeft(now)
		if left <= SONG_SOON then
			add(1, { Key = "Song", Title = "Daily Song", Chip = hoursLeft(left), Sub = "not played today", Button = "PLAY", Colour = "FF9EC4", Icon = ICON.Song, Open = { "DailySong" } })
		else
			add(4, { Key = "Song", Title = "Daily Song", Sub = "today's song is waiting", Button = "PLAY", Colour = "FF9EC4", Icon = ICON.Song, Open = { "DailySong" } })
		end
	end

	-- schedules: back, or a slot free
	local back, coins, names, out_ = 0, 0, {}, 0
	for _, text in get(PlayerData.Inventory.Schedules, {}) do
		local e = Schedules.Decode(text)
		if e then
			out_ += 1
			if e.Ends <= now then
				back += 1
				coins += e.Coins
				local info = Albums.Card(e.Cards[1])
				if info then
					table.insert(names, info.Member.Name)
				end
			end
		end
	end
	if back > 0 then
		add(2, {
			Key = "ScheduleBack",
			Title = if back == 1 and names[1] then `{names[1]} is back` else `{back} cards are back`,
			Sub = `from a schedule · +{ShopCatalog.Format(coins)}`,
			Button = "COLLECT",
			Colour = "A7E9B8",
			Icon = ICON.Schedule,
			Collect = "Schedules",
		})
	end

	-- quests and level rewards
	local rewards = tonumber(opts.Rewards) or 0
	if rewards > 0 then
		add(2, { Key = "Quests", Title = "Rewards to claim", Sub = if rewards == 1 then "1 reward ready" else `{rewards} rewards ready`, Button = "CLAIM", Colour = "A7E9B8", Icon = ICON.Quests, Open = { "Rewards" } })
	end

	-- Market sales waiting
	local sold, soldCoins = 0, 0
	for _, json in get(PlayerData.Inventory.Listings, {}) do
		local l = MarketConstants.Decode(json)
		if l and l.S == "Sold" then
			sold += 1
			soldCoins += MarketConstants.Payout(l.P or 0)
		end
	end
	if sold > 0 then
		add(2, { Key = "Market", Title = if sold == 1 then "A card sold" else `{sold} cards sold`, Sub = `on the Market · +{ShopCatalog.Format(soldCoins)}`, Button = "COLLECT", Colour = "B9A6FF", Icon = ICON.Market, Open = { "Market", "Listings" } })
	end

	-- a trade-in that's full
	local ready, total = TradeIns.Ready(cards, pins)
	if total > 0 then
		local best, bestN = nil, 0
		for artist, byRarity in ready do
			local n = 0
			for _, t in byRarity do
				n += t
			end
			if n > bestN then
				best, bestN = artist, n
			end
		end
		add(3, { Key = "Trade", Title = "Trade-in ready", Sub = `{best} · {bestN} trade{if bestN == 1 then "" else "s"} ready`, Button = "GO", Colour = "FFE07A", Icon = ICON.Trade, Open = { "Albums", { Page = "Trade", Group = best } } })
	end

	-- a schedule slot free (and a spare to send)
	local vip = false
	pcall(function()
		vip = PlayerData.GamePasses.Has("VIP") == true
	end)
	if out_ < Schedules.SlotCount(vip) and next(Schedules.Spares(cards, pins)) ~= nil then
		add(3, { Key = "ScheduleFree", Title = "Schedule slot free", Sub = "send a spare card on a job", Button = "SEND", Colour = "9ED8F5", Icon = ICON.Schedule, Open = { "Schedules" } })
	end

	-- free packs
	local free = Albums.FreePacks(get(PlayerData.Inventory.FreePacks, 0), get(PlayerData.Inventory.FreePackAt, 0), now, Upgrades.Levels(PlayerData))
	if free > 0 then
		add(3, { Key = "Packs", Title = if free == 1 then "A free pack" else `{free} free packs`, Sub = "waiting to open", Button = "OPEN", Colour = "FFE07A", Icon = ICON.Packs, Open = { "Albums" } })
	end

	-- something to play: a duel, an Encore Run (always there, after the Daily Song)
	add(4, { Key = "Duel", Title = "Play a duel", Sub = "find a rival · earn coins and Stars", Button = "PLAY", Colour = "9ED8F5", Icon = ICON.Duel, Open = { "Play", "Casual" }, Always = true })
	add(4, { Key = "Encore", Title = "Play Encore", Sub = "run the gates · beat your best", Button = "PLAY", Colour = "B9A6FF", Icon = ICON.Encore, Open = { "Encore" }, Always = true })

	-- the fallback: always there
	add(5, { Key = "Room", Title = "Decorate your room", Sub = "new lights and furniture", Button = "GO", Colour = "FF9EC4", Icon = ICON.Room, Open = { "Decorate" }, Always = true })

	table.sort(out, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return a.Order < b.Order
	end)
	return out
end

return WaitList
