--| StreakReminders
-- The daily login's "don't lose your streak" experience notification (Roblox's notification
-- feed, opted-in players 13+, at most one a day from the game). One reminder per player, 4 hours
-- before the 00:00 UTC reset, on a day they haven't claimed yet with a streak of 2+:
--   • "Daily Streak"  "Your {days}-day streak resets in 4 hours. Claim today's reward to keep it!"
--   • "Big Day!"      on a day 7 / 14 (a premium pack since 5 Dec 2026): "Your day {days}
--                     reward is a premium pack! Claim it before your streak resets 🎁"
-- and one for a player who claimed day 1 of a streak today (new players: ~96% never came back
-- for a day 2, Nov 2026), about DAY_TWO_AFTER hours after that claim, inside tomorrow's UTC day:
--   • "Day 2"         "Your Day 2 reward is ready: 300 coins! Come back and claim it 🎁"
--                     (no parameters: day 2 of the ladder is always DAILY[2])
-- Until a message's string id is in MESSAGES, the "Daily Streak" message goes instead, at its
-- usual time. (10 Dec 2026: the old "Big Day!" string promised {coins} coins + a 2× Coins potion
-- and the old "Day 2" one a Song Roll ticket, neither true since the 5 Dec ladder, so both are
-- off until new strings are made: old ids c8e0cfbe-3477-cc42-809d-07d0b1f6073c,
-- 02ebce73-2f70-3f49-86ea-04a4ab48454c.)
-- (the strings live in the Creator Hub: the live game → Engagement → Notifications)
-- The Join button brings them in; the daily login pops up on join as usual.
-- Each player's next reminder sits in a MemoryStore sorted map (key: user id, sort key: when
-- it's due), rewritten whenever they join, claim or leave, so claiming moves it to tomorrow
-- and nobody is reminded about a day they've already claimed. Every server checks the map
-- once a minute and sends what's due; a "Sent" mark claimed through UpdateAsync makes sure
-- only one server sends each one.
-- Sending goes through Roblox's official "Open Cloud" package (Creator Store, by Roblox) at
-- ServerStorage.OpenCloud (not ServerScriptService: Rojo owns that and would remove it);
-- without it (or outside the live game) nothing is sent.
--   StreakReminders.Schedule(player, data)   -- RewardsService after a daily claim
--   StreakReminders.Send(player, kind)      -- the notifyme command: one now, for testing
--   StreakReminders.Start()

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Catalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)

-- the notification strings (Creator Hub asset ids, live game only)
local MESSAGES = {
	Streak = "e4a0631b-06fa-aa4e-a2be-8b4c9ded682c", -- "Daily Streak"
	BigDay = "", -- "Big Day!" (premium pack wording, param days: make it, then paste its id)
	DayTwo = "", -- "Day 2" (300 coins wording: make it, then paste its id)
}
local ENABLED = ShopCatalog.LIVE -- (the strings belong to the live game)

local REMIND_AT = 20 * 3600 -- seconds into the UTC day: 4 hours before the reset
local MIN_STREAK = 2 -- a streak this long or longer is worth a reminder
local DAY_TWO_AFTER = 20 * 3600 -- a day-1 claim's reminder comes this long after the claim…
local DAY_TWO_EARLIEST, DAY_TWO_LATEST = 1 * 3600, 22 * 3600 -- …but between these, into the next UTC day
local POLL = 60 -- seconds between checks of the map
local BATCH = 50 -- reminders read per check
local TTL = 3 * 86400 -- a reminder that's never sent drops out of the map after this
local LAUNCH_DATA = "DailyLogin"

local StreakReminders = {}

local map = nil
local function store()
	if not map then
		local ok, m = pcall(MemoryStoreService.GetSortedMap, MemoryStoreService, "StreakReminders")
		map = if ok then m else nil
	end
	return map
end

local userNotification = nil
local function sender()
	if userNotification == nil then
		-- (ServerStorage: Rojo leaves unknown things there alone; it owns ServerScriptService)
		local package = ServerStorage:FindFirstChild("OpenCloud") or ServerScriptService:FindFirstChild("OpenCloud")
		local module = package and package:FindFirstChild("V2") and package.V2:FindFirstChild("UserNotification")
		local ok, api = pcall(function()
			return require(module :: any)
		end)
		userNotification = if ok and api then api else false
		if not userNotification then
			warn("[StreakReminders] the Open Cloud package isn't in ServerStorage.OpenCloud; reminders are off")
		end
	end
	return userNotification or nil
end

-- [[ Pure parts (tests/StreakReminders.spec) ]]

-- the reminder a player should get next, or nil: { Due, Day, Kind, Days, Coins }
-- streak / last = Rewards.DailyStreak / LastDailyClaim, now = os.time(). dayTwo / bigDay: whether
-- the "Day 2" / "Big Day!" messages exist (default: their MESSAGES ids being set)
function StreakReminders.Next(streak: number, last: number, now: number, dayTwo: boolean?, bigDay: boolean?)
	if dayTwo == nil then
		dayTwo = MESSAGES.DayTwo ~= ""
	end
	if bigDay == nil then
		bigDay = MESSAGES.BigDay ~= ""
	end
	local today = Catalog.Day(now)
	local lastDay = if last > 0 then Catalog.Day(last) else -1000
	local day, days
	if lastDay == today then
		-- claimed today: remind tomorrow, about the streak as it stands now
		day, days = today + 1, streak
	elseif lastDay == today - 1 and now < today * 86400 + REMIND_AT then
		-- not claimed yet today, the streak's still alive, and it isn't reminder time yet
		day, days = today, streak
	else
		return nil -- the streak's gone (or today's reminder time has passed)
	end
	-- the step they'd claim that day: day 7 of a week gets the Big Day message
	local index = (days % #Catalog.DAILY) + 1
	local reward = Catalog.DAILY[index]
	if days < MIN_STREAK then
		-- day 1 of a streak, claimed today: the day-2 nudge. (A day 1 claimed yesterday already had
		-- its reminder set then; coming back today without claiming doesn't set another.)
		if days ~= 1 or lastDay ~= today then
			return nil
		end
		if not dayTwo then
			-- no "Day 2" string yet: the streak message at its usual time
			return { Due = day * 86400 + REMIND_AT, Day = day, Kind = "Streak", Days = days, Coins = reward and reward.Coins or 0 }
		end
		local start = day * 86400
		local due = math.clamp(last + DAY_TWO_AFTER, start + DAY_TWO_EARLIEST, start + DAY_TWO_LATEST)
		return { Due = due, Day = day, Kind = "DayTwo", Days = days, Coins = reward and reward.Coins or 0 }
	end
	local _, dayOfWeek = Catalog.DailyWeek(index)
	local big = bigDay and dayOfWeek == Catalog.DAILY_DAYS
	return {
		Due = day * 86400 + REMIND_AT,
		Day = day,
		Kind = if big then "BigDay" else "Streak",
		Days = days,
		Coins = reward and reward.Coins or 0,
	}
end

-- the request body for the Open Cloud package
function StreakReminders.Payload(reminder)
	local parameters = if reminder.Kind == "DayTwo" then nil
		elseif reminder.Kind == "BigDay" then { days = { int64Value = reminder.Days + 1 } } -- the day they'll claim (7 / 14)
		else { days = { int64Value = reminder.Days } }
	return {
		payload = {
			messageId = MESSAGES[reminder.Kind],
			type = "MOMENT",
			parameters = parameters,
			joinExperience = { launchData = LAUNCH_DATA },
			analyticsData = { category = reminder.Kind },
		},
	}
end

-- [[ Scheduling ]]

-- writes (or clears) a player's next reminder from their data
function StreakReminders.Schedule(player: Player, data)
	if not ENABLED or player.UserId <= 0 then
		return
	end
	local m = store()
	if not m then
		return
	end
	local key = tostring(player.UserId)
	local reminder = StreakReminders.Next(data.Rewards.DailyStreak.Get(), data.Rewards.LastDailyClaim.Get(), os.time())
	task.spawn(function()
		local ok, err = pcall(function()
			if reminder then
				m:SetAsync(key, reminder, TTL, reminder.Due)
			else
				m:RemoveAsync(key)
			end
		end)
		if not ok then
			warn("[StreakReminders] couldn't schedule", player.Name, err)
		end
	end)
end

-- [[ Sending ]]

local function send(userId: number, reminder): (boolean, string?)
	local api = sender()
	if not api then
		return false, "no Open Cloud package"
	end
	local ok, result = pcall(api.createUserNotification, userId, StreakReminders.Payload(reminder))
	if not ok then
		return false, tostring(result)
	end
	if result and result.statusCode == 200 then
		return true
	end
	local e = result and result.error
	return false, `{result and result.statusCode} {e and e.code} {e and e.message}`
end

-- the notifyme command: send this player one now (Roblox still applies its one-a-day limit)
function StreakReminders.Send(player: Player, kind: string?): (boolean, string?)
	local data = PlayerData.WaitForData(player)
	if not data then
		return false, "no data"
	end
	local streak = if kind == "DayTwo" then 1 else math.max(data.Rewards.DailyStreak.Get(), MIN_STREAK)
	local index = (streak % #Catalog.DAILY) + 1
	local reminder = { Kind = if kind == "BigDay" or kind == "DayTwo" then kind else "Streak", Days = streak, Coins = (Catalog.DAILY[index].Coins or 500) }
	if reminder.Kind ~= "Streak" and MESSAGES[reminder.Kind] == "" then
		return false, `the {reminder.Kind} message isn't set up yet (StreakReminders MESSAGES.{reminder.Kind})`
	end
	return send(player.UserId, reminder)
end

-- one pass over the due reminders: mark each Sent (only one server wins it), send, remove
local function poll()
	local m = store()
	if not m then
		return
	end
	local now = os.time()
	local ok, items = pcall(m.GetRangeAsync, m, Enum.SortDirection.Ascending, BATCH, nil, { sortKey = now })
	if not ok or not items then
		return
	end
	for _, item in items do
		local userId = tonumber(item.key)
		local reminder = item.value
		if not userId or type(reminder) ~= "table" then
			pcall(m.RemoveAsync, m, item.key)
			continue
		end
		-- too late for that day (the reset has passed): drop it
		if now >= (reminder.Day + 1) * 86400 then
			pcall(m.RemoveAsync, m, item.key)
			continue
		end
		-- someone playing right here gets the pop-up instead
		if Players:GetPlayerByUserId(userId) then
			continue
		end
		local won = false
		pcall(m.UpdateAsync, m, item.key, function(current, sortKey)
			if type(current) ~= "table" or current.Sent or current.Day ~= reminder.Day then
				return nil -- another server has it, or it was rescheduled
			end
			current.Sent = true
			won = true
			return current, sortKey
		end, TTL)
		if won then
			local sent, why = send(userId, reminder)
			if not sent then
				warn(`[StreakReminders] {userId} {reminder.Kind}: {why}`)
			end
			pcall(m.RemoveAsync, m, item.key)
		end
	end
end

function StreakReminders.Start()
	if not ENABLED or RunService:IsStudio() then
		return -- (the strings are the live game's; Studio would send real notifications)
	end
	local function track(player: Player)
		local data = PlayerData.WaitForData(player)
		if data then
			StreakReminders.Schedule(player, data)
		end
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		task.spawn(track, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local data = PlayerData.GetData and PlayerData.GetData(player)
		if data then
			StreakReminders.Schedule(player, data)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(POLL + math.random() * 10) -- (servers spread their checks out)
			poll()
		end
	end)
end

return StreakReminders
