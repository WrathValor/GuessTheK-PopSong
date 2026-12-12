--| SettingsService
-- Saves the Settings screen's changes. The client copy of PlayerData is read-only, so the
-- screen asks here and everything is checked before it's written.
--
-- SettingsRemote requests: { Action = "SetVolume", Key = "MusicVolume" | "SfxVolume" | "ClipVolume", Value = 0–1 }
--                          { Action = "SetInvites", Value = bool }
--                          { Action = "SetSoloOpen", Value = bool } ("Rivals can join my practice")
--                          { Action = "SetLowEffects", Value = bool } (card tiles keep still)
--                          { Action = "SetPullAlerts", Value = bool } (other players' unseal moments)
--                          { Action = "SetAutoPin", Value = bool } (best cards fill your pins)
--                          { Action = "SetGlobalMatch", Value = bool } (PLAY's GLOBAL MATCHMAKING switch)
--                          { Action = "Reset" }                 (volumes back to 1, invites on, open practice on, low effects off)
--                          { Action = "SeenNews", Id = newsId } (clears the News button dot)
--                          { Action = "FavoritePrompted" }       (the one-time favourite prompt was shown)
--                          { Action = "HintSeen", Id = "Money" | "Rewards" | "Tickets" | "FreePacks" | "Upgrades" | "Guide…" } (a nudge or a screen guide: HINTS)
--                          { Action = "Onboard", Step = step }  (the onboarding reached a step: saved + funnel)
--                          { Action = "OnboardGift" }  (the first Payout level's price, once, only at level 0)
--                          { Action = "OnboardDone", Skipped? }  (finished: +ONBOARD_REWARD once; skipped: the
--                            pack ticket only, so knowing the game isn't punished)
--                          { Action = "OnboardGuess" | "OnboardAnswer" | "OnboardStamp" }  (the Seoul Passport
--                            tutorial's cold-open guess and stamps: Engine/Passport)
--                          { Action = "Blocked", Ids = { userId } } (the player's Roblox block list,
--                            sent by Client/SettingsController; kept in memory, never saved)
-- Invites (Engine/InviteService duels, Engine/PartyService parties) ask AcceptsInvitesFrom:
-- the target has invites on, and neither player has blocked the other on Roblox.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local News = require(ReplicatedStorage.Constants.News)

-- the one-time hints a player can mark seen: lobby nudges (HUDController/Nudges) and
-- first-open screen guides (InterfaceController/ScreenGuide/Guides)
local HINTS = {
	Money = true,
	Rewards = true,
	Tickets = true, -- first roll ticket held
	FreePacks = true, -- 2+ free packs waiting: they refill on a clock (HUDController/Nudges)
	Favourite2 = true, -- the second favourite ask (FavouriteAskController)
	LikeLine = true, -- the like line on your first duel win (ResultsController)
	Starter = true, -- the starter offer card opened by itself (StarterOfferController)
	DiscordAsk1 = true, -- the Discord window opened by itself, 1st / 2nd / 3rd time (DiscordController)
	DiscordAsk2 = true,
	DiscordAsk3 = true,
	GuideRoll = true,
	GuideDaily = true,
	GuidePartyHost = true,
	GuidePartyGuest = true,
	GuidePartySet = true,
	GuidePartySongs = true,
}
local Analytics = require(script.Parent.Analytics)

local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")

local VOLUMES = { MusicVolume = true, SfxVolume = true, ClipVolume = true }
-- the onboarding (TutorialController/Flow; since 11 Dec 2026 the Seoul Passport, boards 141a–i)
local ONBOARD_STEPS = {}
for _, step in require(ReplicatedStorage.Constants.AnalyticsEvents).Funnels.Onboard do
	ONBOARD_STEPS[step] = true
end
-- each onboarding screen's step in the detailed funnel (AnalyticsEvents.Funnels.OnboardSteps).
-- The client says FirstPack once the bias is picked; the rest of the "done" steps are logged
-- where they happen (BinderService, ShopService, AlbumService, DuelService/Rewards).
local ONBOARD_DETAIL = {
	Guess = "GuessShown",
	Packs = "PacksShown",
	FirstPack = "GroupPicked", -- (board 98b: a group, then its free pack; the bias comes after it)
	Binder = "BinderShown",
	Stages = "StagesShown",
	Play = "PlayShown",
	Rooms = "RoomsShown",
	Events = "EventsShown",
}
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
-- exactly the first Payout level, so the tutorial's free upgrade keeps working when prices change
local ONBOARD_GIFT = Upgrades.Cost("Payout", 0) or 1500
local Passport = require(script.Parent.Passport)
local ONBOARD_REWARD = require(ReplicatedStorage.Constants.PassportConstants).REWARD -- the finale
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsTransactions = require(ReplicatedStorage.Constants.AnalyticsEvents).Transactions
local MAX_BLOCKED = 1000 -- ids kept per player's block list
local MIN_GAP = 0.1 -- requests closer together than this are dropped (slider spam)

local SettingsService = {}

local last: { [Player]: number } = {}
local blocked: { [Player]: { [number]: boolean } } = {} -- Roblox block lists, by player

-- analytics: a slider sends many values while dragging, so only log where it settles
local SETTLE = 2
local pendingLog: { [Player]: { [string]: thread } } = {}
local function logSetting(player: Player, key: string, value: string)
	pendingLog[player] = pendingLog[player] or {}
	local old = pendingLog[player][key]
	if old then
		pcall(task.cancel, old)
	end
	pendingLog[player][key] = task.delay(SETTLE, function()
		if pendingLog[player] then
			pendingLog[player][key] = nil
		end
		Analytics.Event(player, "SettingChanged", 1, key, value)
	end)
end

local function handle(player: Player, packet)
	-- (the block list comes in at join, often before the player's data has loaded)
	if packet.Action == "Blocked" then
		if type(packet.Ids) == "table" then
			local set, n = {}, 0
			for _, id in packet.Ids do
				if type(id) == "number" and id == math.floor(id) and n < MAX_BLOCKED then
					set[id] = true
					n += 1
				end
			end
			blocked[player] = set
		end
		return
	end
	local data = PlayerData.Get(player)
	if not data then
		return
	end
	local settings = data.Settings
	local action = packet.Action
	if action == "SetVolume" then
		local value = tonumber(packet.Value)
		if VOLUMES[packet.Key] and value and value == value then
			local v = math.clamp(math.floor(value * 100 + 0.5) / 100, 0, 1)
			settings[packet.Key].Set(v)
			logSetting(player, packet.Key, `{math.floor(v * 10 + 0.5) * 10}%`) -- 10% buckets
		end
	elseif action == "SetInvites" then
		if type(packet.Value) == "boolean" then
			settings.DuelInvites.Set(packet.Value)
			logSetting(player, "DuelInvites", if packet.Value then "On" else "Off")
		end
	elseif action == "SetSoloOpen" then
		if type(packet.Value) == "boolean" then
			settings.SoloOpen.Set(packet.Value)
			logSetting(player, "SoloOpen", if packet.Value then "On" else "Off")
		end
	elseif action == "SetLowEffects" then
		if type(packet.Value) == "boolean" then
			settings.LowEffects.Set(packet.Value)
			logSetting(player, "LowEffects", if packet.Value then "On" else "Off")
		end
	elseif action == "SetPullAlerts" then
		if type(packet.Value) == "boolean" then
			settings.PullAlerts.Set(packet.Value)
			logSetting(player, "PullAlerts", if packet.Value then "On" else "Off")
		end
	elseif action == "SetGlobalMatch" then
		if type(packet.Value) == "boolean" then
			settings.GlobalMatch.Set(packet.Value)
			logSetting(player, "GlobalMatch", if packet.Value then "On" else "Off")
		end
	elseif action == "SetAutoPin" then
		if type(packet.Value) == "boolean" then
			settings.AutoPin.Set(packet.Value)
			logSetting(player, "AutoPin", if packet.Value then "On" else "Off")
		end
	elseif action == "Reset" then
		PlayerData.Batch(player, function()
			for key in VOLUMES do
				settings[key].Set(1)
			end
			settings.DuelInvites.Set(true)
			settings.SoloOpen.Set(true)
			settings.LowEffects.Set(false)
			settings.AutoPin.Set(true)
			settings.PullAlerts.Set(true)
		end)
		logSetting(player, "Reset", "Reset")
	elseif action == "TutorialDone" then
		-- skipped the tutorial (finishing it is marked by the duel's rewards)
		if settings.TutorialDone.Get() ~= true then
			settings.TutorialDone.Set(true)
			logSetting(player, "Tutorial", "Skipped")
		end
	elseif action == "Onboard" then
		if ONBOARD_STEPS[packet.Step] and settings.Onboard.Get() ~= "Done" then
			settings.Onboard.Set(packet.Step)
			if packet.Step == "Rooms" then
				Passport.RoomGift(player, data)
			end
			Analytics.Funnel(player, "Onboard", tostring(player.UserId), packet.Step)
			-- the detailed funnel (OnboardSteps): which screen came up, or (FirstPack) the bias picked
			if packet.Step ~= "Guess" then
				Analytics.OnboardStep(player, "Started") -- (past the cold-open guess, whichever stop is next)
			end
			local detail = ONBOARD_DETAIL[packet.Step]
			if detail then
				Analytics.OnboardStep(player, detail)
			end
		end
	elseif action == "OnboardGift" then
		local data = PlayerData.Get(player)
		local claimed = data and data.Rewards.Claimed.Has("OnboardGift")
		local level = data and (data.Inventory.ShopUpgrades.Payout.Get() or 0) or 1
		if data and not claimed and level == 0 and settings.Onboard.Get() ~= "Done" then
			PlayerData.Batch(player, function()
				data.Rewards.Claimed.Add("OnboardGift")
				Currencies.Data(data, "Coins").Increment(ONBOARD_GIFT)
			end)
			Analytics.Economy(player, "Source", "Coins", ONBOARD_GIFT, Currencies.Data(data, "Coins").Get(), AnalyticsTransactions.Onboard, "UpgradeGift")
		end
		SettingsRemote:Fire(player, { Message = "OnboardGift" })
	elseif action == "OnboardDone" then
		local data = PlayerData.Get(player)
		if data and settings.Onboard.Get() ~= "Done" then
			local skipped = packet.Skipped == true
			local pay = not skipped and not data.Rewards.Claimed.Has("Onboard")
			local ticket = skipped and not data.Rewards.Claimed.Has("Onboard") and not data.Rewards.Claimed.Has("OnboardSkipTicket")
			PlayerData.Batch(player, function()
				settings.Onboard.Set("Done")
				settings.TutorialDone.Set(true)
				if pay then
					data.Rewards.Claimed.Add("Onboard")
					Currencies.Data(data, "Coins").Increment(ONBOARD_REWARD.Coins)
					Currencies.Data(data, "Tickets").Increment(ONBOARD_REWARD.SkipTickets)
					data.Player.XP.Increment(ONBOARD_REWARD.XP)
					Currencies.Data(data, "GenPacks").Increment(ONBOARD_REWARD.GenPacks)
				elseif ticket then
					data.Rewards.Claimed.Add("OnboardSkipTicket")
					Currencies.Data(data, "Tickets").Increment(ONBOARD_REWARD.Tickets)
				end
			end)
			if skipped then
				logSetting(player, "Onboard", "Skipped")
				local screen = settings.Onboard.Get()
				Analytics.OnboardSkipped(player, if screen == "" then "Guess" else screen)
			else
				Analytics.OnboardStep(player, "Done")
				Analytics.Funnel(player, "Onboard", tostring(player.UserId), "Done")
			end
			if pay then
				Analytics.Economy(player, "Source", "Coins", ONBOARD_REWARD.Coins, Currencies.Data(data, "Coins").Get(), AnalyticsTransactions.Onboard, "AllSet")
				Analytics.Economy(player, "Source", "GenPacks", ONBOARD_REWARD.GenPacks, Currencies.Data(data, "GenPacks").Get(), AnalyticsTransactions.Onboard, "AllSet")
			end
		end
	elseif action == "OnboardGuess" then
		if settings.Onboard.Get() ~= "Done" then
			Passport.Guess(player, packet.Retry == true)
		end
	elseif action == "OnboardAnswer" then
		Passport.Answer(player, data, packet.Id)
	elseif action == "OnboardStamp" then
		Passport.Stamp(player, data, packet.Stamp)
	elseif action == "OnboardReplay" then
		-- Settings → Replay tutorial: the tour again (no rewards the second time)
		settings.Onboard.Set("")
	elseif action == "FavoritePrompted" then
		if settings.FavoritePrompted.Get() ~= true then
			settings.FavoritePrompted.Set(true)
		end
	elseif action == "HintSeen" then
		if HINTS[packet.Id] and not settings.Hints.Has(packet.Id) then
			settings.Hints.Add(packet.Id)
		end
	elseif action == "SeenNews" then
		local newest = News.Updates[1] -- (the What's New card: only the newest update counts as seen)
		if newest and packet.Id == newest.Id then
			settings.NewsSeen.Set(newest.Id)
		end
	end
end

-- Has `target` got invites on? (Settings → Duel invites; covers duel and party invites)
function SettingsService.AcceptsInvites(target: Player): boolean
	-- (Get throws while the data is still loading: no invites until it has)
	local ok, data = pcall(PlayerData.Get, target)
	return ok and data ~= nil and data.Settings.DuelInvites.Get() == true
end

-- Has `player` turned on "Rivals can join my practice"? (DuelService: solo from the queue
-- card keeps their stage open)
function SettingsService.SoloOpen(player: Player): boolean
	local ok, data = pcall(PlayerData.Get, player)
	return ok and data ~= nil and data.Settings.SoloOpen.Get() == true
end

-- Has either player blocked the other on Roblox?
function SettingsService.Blocks(a: Player, b: Player): boolean
	local ofA, ofB = blocked[a], blocked[b]
	return (ofA ~= nil and ofA[b.UserId] == true) or (ofB ~= nil and ofB[a.UserId] == true)
end

-- May `sender` send `target` an invite (or a join request)?
function SettingsService.AcceptsInvitesFrom(target: Player, sender: Player): boolean
	return SettingsService.AcceptsInvites(target) and not SettingsService.Blocks(target, sender)
end

function SettingsService.Start()
	SettingsRemote:Connect(function(player: Player, packet)
		if type(packet) ~= "table" then
			return
		end
		local now = os.clock()
		if packet.Action ~= "SetVolume" or now - (last[player] or 0) >= MIN_GAP then
			last[player] = now
			local ok, err = pcall(handle, player, packet)
			if not ok then
				warn("[SettingsService]", packet.Action, err)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
		pendingLog[player] = nil
		blocked[player] = nil
		Passport.Left(player)
	end)
end

return SettingsService
