--| SeasonService
-- Server side of the season (Constants/SeasonConstants, design boards "Seasons 1–12"):
--   • Stars: duels played / won, daily quests claimed and solo games each give Stars
--     (SeasonConstants.STARS), up to DAILY_STARS of each a UTC day. Engine/DuelService/Rewards and
--     Engine/RewardsService call SeasonService.Award.
--   • the Season Pass (SeasonConstants.TRACK, the free row, and PREMIUM_TRACK, the row the
--     season's Premium Pass unlocks): every STARS_PER_MILESTONE Stars reaches the next tier of
--     both rows; claiming (each row in order) grants it (GRANT: coins, pack tickets, card points,
--     Luck, premium packs, banners / photocards / titles / mics / stage sets). A cosmetic whose
--     item isn't in the catalogs yet grants nothing, and is granted on a later join once it is
--     (backfill). Premium claims need Season.PremiumId = the live season (PlayerData Products
--     SeasonPremium; SeasonConstants.STUDIO_PREMIUM in Studio).
--   • ranked missions (SeasonConstants.MISSIONS): SeasonService.Record counts ranked duels and
--     Ranked Encore races (from DuelService/Rewards and RaceService) for today and the season;
--     claiming a finished one pays its Stars (no daily cap).
--   • (card upgrades went with the song Index, 25 Nov 2026: an "Upgrade" milestone left in a
--     track pays Currencies.UPGRADE_COINS each instead.) Roll tickets open packs
--     (Engine/AlbumService).
--   • Encore SP: a second rank, moved by Ranked Encore races (RateRace; SeasonConstants.ENCORE_SP,
--     SeasonConstants.RANKS), with its own peak, history, board ("EncoreSP") and end title.
--   • Season Points (SP): rated 1v1 duels move them (Rate, from DuelService/Rewards; tuning in
--     SeasonConstants.SP). Peak SP is kept for the season-end rewards. SP and Encore SP go on
--     the season's boards (./Board, an OrderedDataStore each per season).
--   • Top 100 rewards (SeasonConstants.PLACEMENT): once a season's Ends has passed, a player on
--     its final Duel or Encore board gets that band's title ("S1 Top 10") and coins, on join
--     or, for anyone online, when it ends (payPlacements; the title is the "paid" mark).
--   • season rollover (SeasonConstants.SCHEDULE / Current): the first time a player is seen in a
--     new season their old peak SP goes into Season.History, their season-end title is granted
--     ("S1 Rookie", END_TITLE_TIER), and Stars / milestones / counts / SP start over
--     (tickets / upgrades keep).
-- Mirrored for the client as attributes: SeasonSP, SeasonPeakSP, SeasonStars, SeasonClaimed,
-- SeasonPremiumClaimed, SeasonPremium (owns this season's pass), SeasonDuels, SeasonWins, Coins,
-- Tickets, Upgrades. Mission progress is read from the PlayerData mirror (Season.Mission*).
--
-- SeasonRemote requests: { Action = "Claim", N = tier, Row? = "Free" | "Premium" }
--                        { Action = "ClaimAll" }   (every reached tier of both rows, in order)
--                        { Action = "Mission", Id = mission id }
--                        { Action = "Board", Kind = "SP" | "EncoreSP" }   (Events › Ranked › Leaderboard, the plaza board)
-- Reply:                 { Message = "Result", Action, Ok, Text, N?, Row?, Kind?, Amount?, Id?, Stars?, Count?, Tiers?, Board? }
--                        (ClaimAll's Tiers: { { Row, N } } of every tier it claimed, for the reveal)
-- Sent unasked:          { Message = "Result", Action = "Placement", Ok = true, Text }   (a Top 100 reward paid)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Analytics = require(script.Parent.Analytics)
local Board = require(script.Board)

local SeasonRemote = Bridgenet.ReferenceBridge("SeasonRemote")

local SeasonService = {}

local DAY = 24 * 60 * 60
local DAILY_FIELD = { Duel = "DuelsToday", Quest = "QuestsToday", Solo = "SoloToday" }

local busy: { [Player]: boolean } = {}

-- [[ Helpers ]]

local function reply(player: Player, packet)
	packet.Message = "Result"
	SeasonRemote:Fire(player, packet)
end

-- the season-end title for a peak SP in `season` ("S1 Rookie", "S1 Encore Rookie" for the Encore
-- rank), and its title tier; nil for Trainee
local function endTitle(season, peak: number, rank): (string?, number?)
	if not season or peak <= 0 then
		return nil, nil
	end
	local tier = SeasonConstants.TierOf(peak).Tier.Name
	local titleTier = SeasonConstants.END_TITLE_TIER[tier]
	if not titleTier then
		return nil, nil
	end
	return `{season.Badge or season.Id} {rank.Title}{tier}`, titleTier
end

-- a new season id: keep last season's peak, give its end title, start the track and SP over
local function syncSeason(data)
	local id = SeasonConstants.Current().Id
	local old = data.Season.Id.Get()
	if old == id then
		return
	end
	if old ~= "" then
		-- each rank: keep its peak, give its end title
		for _, rank in SeasonConstants.RANKS do
			local peak = data.Season[rank.Peak].Get()
			if peak > 0 then
				data.Season[rank.History][old].Set(peak)
			end
			local title, titleTier = endTitle(SeasonConstants.Find(old), peak, rank)
			if title then
				if not data.Inventory.Titles.Has(title) then
					data.Inventory.Titles.Add(title)
				end
				data.Inventory.TitleTiers[title].Set(titleTier :: number)
			end
		end
	end
	data.Season.Id.Set(id)
	for _, name in { "Stars", "Claimed", "PremiumClaimed", "Duels", "Wins", "DuelsToday", "QuestsToday", "SoloToday", "SP", "PeakSP", "EncoreSP", "EncorePeakSP" } do
		data.Season[name].Set(0)
	end
	data.Season.MissionDaily.Clear()
	data.Season.MissionTotal.Clear()
	data.Season.MissionDailyClaimed.Clear()
	data.Season.MissionClaimed.Clear()
end

-- a new UTC day: today's mission counts and claims start over
local function syncMissionDay(data)
	local today = math.floor(os.time() / DAY)
	if data.Season.MissionDay.Get() ~= today then
		data.Season.MissionDay.Set(today)
		data.Season.MissionDaily.Clear()
		data.Season.MissionDailyClaimed.Clear()
	end
end

-- owns this season's Premium Pass
local function hasPremium(data): boolean
	if SeasonConstants.STUDIO_PREMIUM and RunService:IsStudio() then
		return true
	end
	return data.Season.PremiumId.Get() == SeasonConstants.Current().Id
end

-- a new UTC day: the daily counts start over
local function syncDay(data)
	local today = math.floor(os.time() / DAY)
	if data.Season.Day.Get() ~= today then
		data.Season.Day.Set(today)
		data.Season.DuelsToday.Set(0)
		data.Season.QuestsToday.Set(0)
		data.Season.SoloToday.Set(0)
	end
end

-- [[ Stars ]]

-- source = "Duel" | "Quest" | "Solo"; won: a duel win (+Win Stars on top). Returns the Stars given.
function SeasonService.Award(player: Player, source: string, won: boolean?): number
	local data = PlayerData.Get(player)
	local field = DAILY_FIELD[source]
	if not data or not field or not SeasonConstants.ENABLED then
		return 0
	end
	local stars = 0
	PlayerData.Batch(player, function()
		syncSeason(data)
		syncDay(data)
		if source == "Duel" then
			data.Season.Duels.Increment(1)
			if won then
				data.Season.Wins.Increment(1)
			end
		end
		if data.Season[field].Get() >= SeasonConstants.DAILY_STARS[source] then
			return -- today's limit for this one
		end
		data.Season[field].Increment(1)
		stars = SeasonConstants.STARS[source] + (if source == "Duel" and won then SeasonConstants.STARS.Win else 0)
		data.Season.Stars.Increment(stars)
	end)
	return stars
end

-- [[ Ranked missions ]]

-- counts ranked play for the missions: stats = { RankedWins = 1, RankedCorrect = 6, … }
-- (SeasonConstants.MISSION_STATS names). Outside any Batch.
function SeasonService.Record(player: Player, stats: { [string]: number })
	local data = PlayerData.Get(player)
	if not data or not SeasonConstants.ENABLED then
		return
	end
	PlayerData.Batch(player, function()
		syncSeason(data)
		syncMissionDay(data)
		for _, stat in SeasonConstants.MISSION_STATS do
			local n = stats[stat]
			if type(n) == "number" and n > 0 then
				n = math.floor(n)
				data.Season.MissionDaily[stat].Set((data.Season.MissionDaily[stat].Get() or 0) + n)
				data.Season.MissionTotal[stat].Set((data.Season.MissionTotal[stat].Get() or 0) + n)
			end
		end
	end)
end

local function peaks(data): { [string]: number }
	local out = {}
	for key, rank in SeasonConstants.RANKS do
		out[key] = data.Season[rank.Peak].Get()
	end
	return out
end

local function claimMission(player: Player, data, packet)
	local id = packet.Id
	local mission, daily = SeasonConstants.Mission(if type(id) == "string" then id else "")
	if not mission then
		return reply(player, { Action = "Mission", Ok = false, Text = "That mission isn't in this season", Id = id })
	end
	local result
	PlayerData.Batch(player, function()
		syncSeason(data)
		syncMissionDay(data)
		local claimed = if daily then data.Season.MissionDailyClaimed else data.Season.MissionClaimed
		if claimed.Has(id) then
			result = { false, "Already claimed" }
			return
		end
		local counts = if daily then data.Season.MissionDaily else data.Season.MissionTotal
		local have, goal = SeasonConstants.MissionProgress(mission, { [mission.Stat or ""] = mission.Stat and counts[mission.Stat].Get() or 0 }, peaks(data))
		if have < goal then
			result = { false, "Not done yet" }
			return
		end
		claimed.Add(id)
		data.Season.Stars.Increment(mission.Stars)
		result = { true, mission.Text }
	end)
	if result[1] then
		Analytics.Event(player, "SeasonMission", mission.Stars, id)
	end
	reply(player, { Action = "Mission", Ok = result[1], Text = result[2], Id = id, Stars = if result[1] then mission.Stars else nil })
end

-- [[ Season Points ]]

-- rated games between the same two players today (the SAME_RIVAL win-trading guard)
local pairGames: { [string]: number } = {}
local pairDay = 0

local function pairKey(a: Player, b: Player): string
	local x, y = a.UserId, b.UserId
	return if x < y then `{x}:{y}` else `{y}:{x}`
end

-- SP change for one side. outcome: "Win" | "Lose" | "Draw"
local function spDelta(mine: number, rival: number, outcome: string, scale: number): number
	local rules = SeasonConstants.SP
	if outcome == "Draw" then
		return 0
	end
	local gap = math.clamp(math.floor((rival - mine) / rules.GAP_STEP + 0.5), -rules.GAP_CAP, rules.GAP_CAP)
	if outcome == "Win" then
		return math.floor(math.max(rules.MIN_WIN, rules.WIN + gap) * scale + 0.5)
	end
	local tier = SeasonConstants.TierOf(mine).Tier
	local loss = math.max(rules.MIN_LOSS, rules.LOSS - gap) * (rules.LOSS_SCALE[tier.Name] or 1)
	local after = math.max(0, mine - math.floor(loss * scale + 0.5))
	if rules.TIER_FLOOR[tier.Name] then
		after = math.max(after, tier.Min)
	end
	return after - mine
end

-- rank: SeasonConstants.RANKS.Duel (default) or .Encore
local function setSP(player: Player, data, sp: number, rank)
	rank = rank or SeasonConstants.RANKS.Duel
	sp = math.max(0, math.floor(sp))
	data.Season[rank.Field].Set(sp)
	if sp > data.Season[rank.Peak].Get() then
		data.Season[rank.Peak].Set(sp)
	end
	Board.Mark(player, rank.Board, sp)
end

-- The SP a finished 1v1 duel moves, written to both players. Called by DuelService/Rewards before
-- it writes the rest (it needs both players' SP from before the duel). Nothing when SP isn't
-- moving (the season's Ends has passed), or the duel isn't 1v1.
-- result: { Winner?, Draw?, Leaver? }. Returns player → { Before, After, Delta, TierUp, TierDown, Gap }.
function SeasonService.Rate(result, players: { Player }): { [Player]: any }
	local out = {}
	if #players ~= 2 or not SeasonConstants.ENABLED or not SeasonConstants.IsRated() then
		return out
	end
	local a, b = players[1], players[2]
	local da, db = PlayerData.Get(a), PlayerData.Get(b)
	if not da or not db then
		return out
	end
	syncSeason(da)
	syncSeason(db)

	-- same rival again today: SP from it halves, then stops
	local today = math.floor(os.time() / DAY)
	if today ~= pairDay then
		pairDay, pairGames = today, {}
	end
	local key = pairKey(a, b)
	pairGames[key] = (pairGames[key] or 0) + 1
	local limits = SeasonConstants.SP.SAME_RIVAL
	local scale = if pairGames[key] > limits[2] then 0 elseif pairGames[key] > limits[1] then 0.5 else 1

	local before = { [a] = da.Season.SP.Get(), [b] = db.Season.SP.Get() }
	for _, p in players do
		local other = if p == a then b else a
		local outcome = if result.Leaver == p then "Lose"
			elseif result.Leaver == other then "Win"
			elseif result.Draw then "Draw"
			elseif result.Winner == p then "Win"
			else "Lose"
		local delta = spDelta(before[p], before[other], outcome, scale)
		local after = before[p] + delta
		local data = if p == a then da else db
		PlayerData.Batch(p, function()
			setSP(p, data, after)
		end)
		local from, to = SeasonConstants.TierOf(before[p]), SeasonConstants.TierOf(after)
		out[p] = {
			Before = before[p],
			After = after,
			Delta = delta,
			Gap = before[other] - before[p], -- "rival 168 SP above"
			TierUp = to.Index > from.Index,
			TierDown = to.Index < from.Index,
		}
	end
	return out
end

-- The Encore SP a finished Ranked Encore race moves. order: the runners, 1st first (leavers
-- already put last by the caller). Each place's SP (ENCORE_SP.PLACES, spread to the race's size)
-- moves by the gap between the race's average SP and yours, like duels; a loss can't take you
-- under a TIER_FLOOR tier and LOSS_SCALE softens it low down.
-- Returns player → { Before, After, Delta, Place, TierUp, TierDown }.
function SeasonService.RateRace(order: { Player }): { [Player]: any }
	local out = {}
	if #order < 2 or not SeasonConstants.ENABLED or not SeasonConstants.IsRated() then
		return out
	end
	local rank = SeasonConstants.RANKS.Encore
	local rules, duel = SeasonConstants.ENCORE_SP, SeasonConstants.SP
	local before, datas, total = {}, {}, 0
	for _, p in order do
		local data = PlayerData.Get(p)
		if data then
			syncSeason(data)
			datas[p] = data
			before[p] = data.Season[rank.Field].Get()
			total += before[p]
		end
	end
	local places = rules.PLACES
	for i, p in order do
		local data = datas[p]
		if not data then
			continue
		end
		-- this place on the full table: 1st is always places[1], last always places[#places]
		local at = if #order == 1 then 1 else 1 + math.floor((i - 1) * (#places - 1) / (#order - 1) + 0.5)
		local base = places[at]
		local others = (total - before[p]) / math.max(1, #order - 1)
		local gap = math.clamp(math.floor((others - before[p]) / rules.GAP_STEP + 0.5), -rules.GAP_CAP, rules.GAP_CAP)
		local delta
		if base >= 0 then
			delta = math.max(if i == 1 then rules.MIN_WIN else 0, base + gap)
		else
			local tier = SeasonConstants.TierOf(before[p]).Tier
			delta = -math.floor(math.max(0, -base - gap) * (duel.LOSS_SCALE[tier.Name] or 1) + 0.5)
		end
		local after = math.max(0, before[p] + delta)
		local tier = SeasonConstants.TierOf(before[p]).Tier
		if delta < 0 and duel.TIER_FLOOR[tier.Name] then
			after = math.max(after, tier.Min)
		end
		PlayerData.Batch(p, function()
			setSP(p, data, after, rank)
		end)
		local from, to = SeasonConstants.TierOf(before[p]), SeasonConstants.TierOf(after)
		out[p] = {
			Before = before[p],
			After = after,
			Delta = after - before[p],
			Place = i,
			TierUp = to.Index > from.Index,
			TierDown = to.Index < from.Index,
		}
	end
	return out
end

-- Cmdr / testing: set SP outright (mode "Encore" for the Encore rank)
function SeasonService.SetSP(player: Player, sp: number, mode: string?)
	local data = PlayerData.Get(player)
	if data then
		PlayerData.Batch(player, function()
			syncSeason(data)
			setSP(player, data, sp, SeasonConstants.RANKS[mode or "Duel"])
		end)
	end
end

-- Cmdr / testing: set season wins outright
function SeasonService.SetWins(player: Player, wins: number)
	local data = PlayerData.Get(player)
	if data then
		wins = math.max(0, math.floor(wins))
		PlayerData.Batch(player, function()
			syncSeason(data)
			data.Season.Wins.Set(wins)
		end)
	end
end

-- [[ Track ]]

local GRANT = {}

function GRANT.Coins(data, spec)
	Currencies.Data(data, "Coins").Increment(spec.Amount or 0)
	data.Statistics.CoinsEarned.Increment(spec.Amount or 0)
end
function GRANT.Ticket(data, spec)
	Currencies.Data(data, "Tickets").Increment(spec.Amount or 1)
end
function GRANT.Upgrade(data, spec) -- (card upgrades are gone: coins instead)
	GRANT.Coins(data, { Amount = (spec.Amount or 1) * Currencies.UPGRADE_COINS })
end
function GRANT.Banner(data, spec)
	if spec.Banner and not data.Inventory.Banners.Has(spec.Banner) then
		data.Inventory.Banners.Add(spec.Banner)
	end
end
function GRANT.Photocard(data, spec)
	if spec.Photocard and not data.Inventory.Photocards.Has(spec.Photocard) then
		data.Inventory.Photocards.Add(spec.Photocard)
	end
end
-- a title at its tier (S1 Debut: Normal at 15, Gold at 30, Rainbow at 50); never lowers one
function GRANT.Title(data, spec)
	if not spec.Title then
		return
	end
	if not data.Inventory.Titles.Has(spec.Title) then
		data.Inventory.Titles.Add(spec.Title)
	end
	local tier = spec.TitleTier or 1
	if tier > 1 and tier > (data.Inventory.TitleTiers[spec.Title].Get() or 0) then
		data.Inventory.TitleTiers[spec.Title].Set(tier)
	end
end
function GRANT.CardPoints(data, spec)
	data.Inventory.CardPoints.Increment(spec.Amount or 0)
end
function GRANT.Luck(data, spec)
	local clock = data.Boosts.Luck
	clock.Set(math.min(clock.Get() + (spec.Minutes or 0) * 60, ShopCatalog.BOOST_MAX_SECONDS))
end
function GRANT.Pack(data, spec)
	if spec.Pack then
		data.Inventory.PremiumOwned[spec.Pack].Increment(spec.Amount or 1)
	end
end
local function findMic(id: string?)
	for _, mic in ShopCatalog.Mics do
		if mic.Id == id then
			return mic
		end
	end
	return nil
end
function GRANT.Mic(data, spec)
	if findMic(spec.Mic) and not data.Inventory.Mics.Has(spec.Mic) then
		data.Inventory.Mics.Add(spec.Mic)
	end
end
function GRANT.Stage(data, spec)
	if spec.Stage and ShopCatalog.GetItem("Stage", spec.Stage) and not data.Inventory.Stages.Has(spec.Stage) then
		data.Inventory.Stages.Add(spec.Stage)
	end
end
function GRANT.Set(data, spec)
	local set = spec.Set and ShopCatalog.GetSet(spec.Set)
	if not set then
		return
	end
	if not data.Inventory.Sets.Has(set.Id) then
		data.Inventory.Sets.Add(set.Id)
	end
	local stage, mic = ShopCatalog.SetPieces(set)
	if not data.Inventory.Stages.Has(stage.Id) then
		data.Inventory.Stages.Add(stage.Id)
	end
	if not data.Inventory.Mics.Has(mic.Id) then
		data.Inventory.Mics.Add(mic.Id)
	end
end
function GRANT.Frame(_data, _spec) -- (photocard frames aren't an item yet)
end

-- a banner / photocard Id that's in the catalog (the S1 art may not be in yet)
local function styleExists(spec): boolean
	if spec.Kind == "Banner" then
		return SeasonConstants.Banner(spec.Banner).Id == spec.Banner
	elseif spec.Kind == "Photocard" then
		return SeasonConstants.Photocard(spec.Photocard) ~= nil
	end
	return true
end

local function grant(data, spec)
	if not styleExists(spec) then
		return
	end
	local fn = GRANT[spec.Kind]
	if fn then
		fn(data, spec)
	end
	if spec.Also then
		grant(data, spec.Also)
	end
end

-- the cosmetics (Banner / Photocard / Mic / Stage / Set / Title) of every tier already claimed: claims
-- made before an item's art was in get it now. Inside a Batch.
local COSMETIC = { Banner = true, Photocard = true, Mic = true, Stage = true, Set = true, Title = true }
local function backfill(data)
	for _, row in { { SeasonConstants.TRACK, data.Season.Claimed.Get() }, { SeasonConstants.PREMIUM_TRACK, data.Season.PremiumClaimed.Get() } } do
		for n = 1, math.min(row[2], #row[1]) do
			local spec = row[1][n]
			if COSMETIC[spec.Kind] then
				grant(data, spec)
			end
		end
	end
end

-- the next tier of a row: its claimed count field, and whether it can be claimed now (+ why not)
local function nextTier(data, row: string): (any, number, string?)
	local premium = row == "Premium"
	local field = if premium then data.Season.PremiumClaimed else data.Season.Claimed
	local n = field.Get() + 1
	local spec = SeasonConstants.Row(row)[n]
	if not spec then
		return field, n, "Every tier is claimed"
	elseif premium and not hasPremium(data) then
		return field, n, "Get the Premium Pass first"
	elseif data.Season.Stars.Get() < n * SeasonConstants.STARS_PER_MILESTONE then
		return field, n, "Not enough Stars yet"
	end
	return field, n, nil
end

local function logClaim(player: Player, data, spec, n: number, row: string)
	if spec.Kind == "Coins" then
		Analytics.Economy(player, "Source", "Coins", spec.Amount or 0, data.Currencies.Won.Get(), "SeasonTrack", row) -- (the tier is in SeasonClaim; SKUs are capped at 100)
	end
	Analytics.Event(player, "SeasonClaim", n, `{row}{spec.Kind}`)
end

local function claim(player: Player, data, packet)
	syncSeason(data)
	local row = if packet.Row == "Premium" then "Premium" else "Free"
	local field, n, why = nextTier(data, row)
	if packet.N ~= n then
		why = "Claim the earlier ones first"
	end
	if why then
		return reply(player, { Action = "Claim", Ok = false, Text = why, N = packet.N, Row = row })
	end
	local spec = SeasonConstants.Row(row)[n]
	PlayerData.Batch(player, function()
		field.Set(n)
		grant(data, spec)
	end)
	logClaim(player, data, spec, n, row)
	reply(player, { Action = "Claim", Ok = true, Text = "Claimed!", N = n, Row = row, Kind = spec.Kind, Amount = spec.Amount })
end

-- every tier reached on both rows (the free row only without the pass)
local function claimAll(player: Player, data, _packet)
	syncSeason(data)
	local count = 0
	local tiers = {}
	PlayerData.Batch(player, function()
		for _, row in { "Free", "Premium" } do
			while true do
				local field, n, why = nextTier(data, row)
				if why then
					break
				end
				local spec = SeasonConstants.Row(row)[n]
				field.Set(n)
				grant(data, spec)
				count += 1
				table.insert(tiers, { Row = row, N = n })
				task.defer(logClaim, player, data, spec, n, row)
			end
		end
	end)
	reply(player, { Action = "ClaimAll", Ok = count > 0, Text = if count > 0 then `Claimed {count} reward{if count == 1 then "" else "s"}!` else "Nothing to claim yet", Count = count, Tiers = tiers })
end

-- [[ Top 100 ]]

-- a placement title: "S1 #1", "S1 Encore Top 100"
local function placementTitle(season, rank, band): string
	return `{season.Badge or season.Id} {rank.Title}{band.Title}`
end

-- the seasons whose final boards can pay: the live one once its Ends has passed, and the one
-- before it (the live one rolled over before it was paid)
local function endedSeasons()
	local now = os.time()
	local out = {}
	for i, season in SeasonConstants.SCHEDULE do
		local nextStarts = SeasonConstants.SCHEDULE[i + 1] and SeasonConstants.SCHEDULE[i + 1].Starts
		local ended = season.Ends > 0 and now >= season.Ends
		local recent = nextStarts == nil or now < nextStarts + 30 * DAY
		if ended and recent then
			table.insert(out, season)
		end
	end
	return out
end

local paying: { [Player]: boolean } = {}
function SeasonService.PayPlacements(player: Player)
	if paying[player] then
		return
	end
	paying[player] = true
	for _, season in endedSeasons() do
		for _, rank in SeasonConstants.RANKS do
			local data = PlayerData.Get(player)
			if not data or player.Parent == nil then
				break
			end
			local paid = false
			for _, band in SeasonConstants.PLACEMENT do
				if data.Inventory.Titles.Has(placementTitle(season, rank, band)) then
					paid = true
				end
			end
			if paid then
				continue
			end
			local list = Board.Final(rank.Board, season.Id)
			local place = nil
			for i, row in list or {} do
				if row.UserId == player.UserId then
					place = i
					break
				end
			end
			if not place then
				continue
			end
			for _, band in SeasonConstants.PLACEMENT do
				if place <= band.Max then
					local title = placementTitle(season, rank, band)
					data = PlayerData.Get(player)
					if not data or data.Inventory.Titles.Has(title) then
						break
					end
					PlayerData.Batch(player, function()
						GRANT.Title(data, { Title = title, TitleTier = band.TitleTier })
						GRANT.Coins(data, { Amount = band.Coins })
					end)
					reply(player, { Action = "Placement", Ok = true, Text = `#{place} in {season.Name} {if rank.Title == "" then "Ranked Duel" else "Ranked Encore"}: "{title}" title + {band.Coins} coins` })
					break
				end
			end
		end
	end
	paying[player] = nil
end

local function board(player: Player, _data, packet)
	reply(player, { Action = "Board", Ok = true, Board = Board.Packet(player, packet.Kind) })
end

local ACTIONS = {
	Claim = claim,
	ClaimAll = claimAll,
	Mission = claimMission,
	Board = board,
}

-- [[ Lifecycle ]]

local function mirror(player: Player, data)
	local function set(attribute: string, path)
		path.Observe(function(value)
			player:SetAttribute(attribute, value)
		end)
	end
	set("SeasonStars", data.Season.Stars)
	set("SeasonClaimed", data.Season.Claimed)
	set("SeasonPremiumClaimed", data.Season.PremiumClaimed)
	data.Season.PremiumId.Observe(function()
		player:SetAttribute("SeasonPremium", hasPremium(data))
	end)
	set("SeasonDuels", data.Season.Duels)
	set("SeasonWins", data.Season.Wins)
	for _, rank in SeasonConstants.RANKS do
		set(rank.Attribute, data.Season[rank.Field])
		set(rank.PeakAttribute, data.Season[rank.Peak])
	end
	-- every currency's count, to the attribute named in Constants/Currencies (Coins, Tickets, Upgrades)
	for _, currency in Currencies.All do
		set(currency.Attribute, Currencies.Data(data, currency.Id))
	end
end

function SeasonService.Start()
	SeasonRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" or busy[player] then
			return
		end
		local action = ACTIONS[packet.Action]
		local data = PlayerData.Get(player)
		if not action or not data then
			return
		end
		-- seasons off: no track claims or ranks
		if not SeasonConstants.ENABLED then
			reply(player, { Action = packet.Action, Ok = false, Text = "Seasons are coming soon" })
			return
		end
		busy[player] = true
		local ok, err = pcall(action, player, data, packet)
		busy[player] = nil
		if not ok then
			warn("[SeasonService]", packet.Action, err)
			reply(player, { Action = packet.Action, Ok = false, Text = "Something went wrong" })
		end
	end)

	local function onJoin(player: Player)
		if not PlayerData.WaitForData(player) then
			return
		end
		local data = PlayerData.Get(player)
		if data then
			PlayerData.Batch(player, function()
				syncSeason(data)
				syncMissionDay(data)
				backfill(data)
			end)
			mirror(player, data)
			task.spawn(SeasonService.PayPlacements, player)
			-- keeps the boards right after a missed write (nobody's put on them at 0)
			for _, rank in SeasonConstants.RANKS do
				if data.Season[rank.Field].Get() > 0 then
					Board.Mark(player, rank.Board, data.Season[rank.Field].Get())
				end
			end
		end
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onJoin, player)
	end
	Players.PlayerAdded:Connect(onJoin)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		paying[player] = nil
		task.spawn(Board.Flush, player)
	end)
	Board.Start()
	-- the live season's Top 100 paid to everyone online once it ends (a little after, so the
	-- last writes are on the board)
	local ends = SeasonConstants.Current().Ends
	if ends > os.time() then
		task.delay(ends - os.time() + SeasonConstants.BOARD_FLUSH + 30, function()
			for _, player in Players:GetPlayers() do
				task.spawn(SeasonService.PayPlacements, player)
			end
		end)
	end
end

return SeasonService
