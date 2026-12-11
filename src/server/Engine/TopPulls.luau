--| TopPulls
-- The best pulls across every server (design board "112 · Rare-pull feed"): the jumbotron's TOP
-- PULLS THIS HOUR slide (Client/StreetScreens) and the big board's Pulls tab (Client/Leaderboards).
-- Engine/AlbumService calls Record for each new card of AlbumConstants.TOP_PULLS.Rarities; it
-- goes on two MemoryStore sorted maps shared by every server, this UTC hour's and this UTC day's,
-- ranked by rarity, then the lowest serial, then the newest (the sort key). Every TOP_PULLS.Poll
-- seconds this server reads the top of both and puts them on ReplicatedStorage as JSON:
--   ReplicatedStorage "TopPulls" = { Hour = { entry… }, Day = { entry… }, HourEnds, DayEnds }
--   entry = { UserId, Name, Card, Rarity, Serial?, At, Job (the server it was pulled in) }
-- A server that starts mid-hour still sees the hour's pulls. Nothing about the player goes in
-- but their display name and id.
--   TopPulls.Record(player, pull)   -- pull = { Card, Rarity, Serial? }

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)

local SETTINGS = AlbumConstants.TOP_PULLS
local ATTRIBUTE = "TopPulls"
local HOUR, DAY = 3600, 86400

local TopPulls = {}

local function hourMap(now: number)
	return MemoryStoreService:GetSortedMap(`TopPulls_H{now // HOUR}`)
end
local function dayMap(now: number)
	return MemoryStoreService:GetSortedMap(`TopPulls_D{now // DAY}`)
end

-- ascending order is best first: higher rarity, then lower serial, then newer
local function sortKey(rarity: string, serial: number?, at: number): string
	return string.format("%02d%07d%010d", 99 - Albums.RarityRank(rarity), math.clamp(serial or 9999999, 0, 9999999), 9999999999 - at)
end

function TopPulls.Record(player: Player, pull: any)
	if type(pull) ~= "table" or not SETTINGS.Rarities[pull.Rarity] or not Albums.Card(pull.Card) then
		return
	end
	local now = os.time()
	local entry = {
		UserId = player.UserId,
		Name = player.DisplayName,
		Card = pull.Card,
		Rarity = pull.Rarity,
		Serial = pull.Serial,
		At = now,
		Job = game.JobId,
	}
	local key = string.sub(`{player.UserId}-{now}-{pull.Card}`, 1, 120)
	local sort = sortKey(pull.Rarity, pull.Serial, now)
	task.spawn(function()
		pcall(function()
			hourMap(now):SetAsync(key, entry, HOUR * 2, sort)
		end)
		pcall(function()
			dayMap(now):SetAsync(key, entry, DAY + HOUR * 2, sort)
		end)
		TopPulls.Refresh()
	end)
end

local function top(map, count: number): { any }
	local ok, items = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Ascending, count)
	end)
	local out = {}
	if ok and type(items) == "table" then
		for _, item in items do
			if type(item.value) == "table" then
				table.insert(out, item.value)
			end
		end
	end
	return out, ok
end

-- reads both lists and puts them on ReplicatedStorage (only when they change)
local last = nil
function TopPulls.Refresh()
	local now = os.time()
	local hour, okH = top(hourMap(now), SETTINGS.Hour)
	local day, okD = top(dayMap(now), SETTINGS.Day)
	if not okH and not okD then
		return
	end
	local json = HttpService:JSONEncode({
		Hour = hour,
		Day = day,
		HourEnds = (now // HOUR + 1) * HOUR,
		DayEnds = (now // DAY + 1) * DAY,
	})
	if json ~= last then
		last = json
		ReplicatedStorage:SetAttribute(ATTRIBUTE, json)
	end
end

function TopPulls.Start()
	task.spawn(function()
		while true do
			TopPulls.Refresh()
			task.wait(SETTINGS.Poll)
		end
	end)
end

return TopPulls
