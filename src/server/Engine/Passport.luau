--| Passport
-- The server side of the first-join tutorial, "First day in Seoul" (boards 141a–i;
-- Constants/PassportConstants, client TutorialController/Flow). SettingsService routes these
-- SettingsRemote actions here:
--   { Action = "OnboardGuess", Retry? }    → { Message = "OnboardGuess", Clip, Options }: the cold
--                                            open's song (a mega hit) and four public options.
--                                            Retry: the last one's audio didn't load, so another
--                                            (no Clip once they've all failed)
--   { Action = "OnboardAnswer", Id }       → { Message = "OnboardAnswer", Correct, Answer }: +COINS
--                                            once (right or wrong: the guess can't be failed)
--   { Action = "OnboardStamp", Stamp }     → { Message = "OnboardStamp", Stamp, Coins }: one passport
--                                            stamp, +COINS once each (checked where it's cheap)
-- The Rooms stop also gives PassportConstants.ROOM_GIFT (RoomGift, from SettingsService's Onboard
-- step), once ever: a first run, or the first replay for someone who never had it.
-- Paid once ever (Rewards.Claimed "Stamp_<key>"), and only while the tutorial runs
-- (Settings.Onboard isn't "Done"). The finale is SettingsService's OnboardDone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local SongLibrary = require(ReplicatedStorage.Modules.Library.Songs)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local Constants = require(ReplicatedStorage.Constants.PassportConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsTransactions = require(ReplicatedStorage.Constants.AnalyticsEvents).Transactions
local Analytics = require(script.Parent.Analytics)

local SettingsRemote = Bridgenet.ReferenceBridge("SettingsRemote")

local Passport = {}

local guesses: { [Player]: string } = {} -- the cold open's answer (song id), per player
local unplayable: { [Player]: { [string]: boolean } } = {} -- the songs that didn't load for them this run

local STAMP = {}
for _, s in Constants.STAMPS do
	STAMP[s.Key] = true
end

-- the stops whose stamp is also their "finished" step in the detailed funnel
-- (AnalyticsEvents.Funnels.OnboardSteps). Packs and Binder log what the player did there instead
-- (FirstPackOpened, Pinned)
local STAMP_STEP = {
	Stages = "StagesDone",
	Play = "PlayDone",
	Rooms = "RoomsDone",
	Events = "EventsDone",
}

local function pay(player: Player, data, key: string): boolean
	local claim = "Stamp_" .. key
	if data.Rewards.Claimed.Has(claim) or data.Settings.Onboard.Get() == "Done" then
		return false
	end
	PlayerData.Batch(player, function()
		data.Rewards.Claimed.Add(claim)
		Currencies.Data(data, "Coins").Increment(Constants.COINS)
	end)
	Analytics.Economy(player, "Source", "Coins", Constants.COINS, Currencies.Data(data, "Coins").Get(), AnalyticsTransactions.Onboard, "Stamp" .. key)
	return true
end

-- the cheap checks: the thing the stamp is for really happened
local function earned(data, key: string): boolean
	if key == "Packs" then
		return data.Rewards.Claimed.Has(AlbumConstants.FIRST_ALBUM_KEY) or next(data.Inventory.Cards.Get() or {}) ~= nil
	elseif key == "Binder" then
		return #Albums.Pins(data.Inventory.Pins.Get() or "") > 0
	end
	return true
end

function Passport.Guess(player: Player, retry: boolean?)
	local failed = retry and unplayable[player] or {}
	if retry and guesses[player] then
		failed[guesses[player]] = true
	end
	unplayable[player] = failed
	guesses[player] = nil
	local pool, playable = {}, {}
	for _, id in Constants.GUESS_SONGS do
		local s = SongLibrary.GetById(id)
		if s then
			table.insert(pool, s)
			if not failed[id] then
				table.insert(playable, s)
			end
		end
	end
	local song = SongLibrary.Pick(playable)
	if not song then
		SettingsRemote:Fire(player, { Message = "OnboardGuess" }) -- (no song: the client skips the guess)
		return
	end
	-- the wrong answers from the same mega hits (each has its album art: PassportConstants.ART)
	local options = { song }
	local others = table.clone(pool)
	for i = #others, 2, -1 do
		local j = math.random(1, i)
		others[i], others[j] = others[j], others[i]
	end
	for _, s in others do
		if #options >= 4 then
			break
		end
		if s.Id ~= song.Id then
			table.insert(options, s)
		end
	end
	for i = #options, 2, -1 do
		local j = math.random(1, i)
		options[i], options[j] = options[j], options[i]
	end
	local public = {}
	for i, s in options do
		public[i] = SongLibrary.Public(s)
	end
	guesses[player] = song.Id
	SettingsRemote:Fire(player, { Message = "OnboardGuess", Clip = SongLibrary.Clip(song), Options = public })
end

function Passport.Answer(player: Player, data, id: any)
	local answer = guesses[player]
	if not answer then
		return
	end
	guesses[player] = nil
	local correct = id == answer
	local paid = pay(player, data, "Guess")
	SettingsRemote:Fire(player, { Message = "OnboardAnswer", Correct = correct, Answer = answer, Coins = if paid then Constants.COINS else 0 })
end

function Passport.Stamp(player: Player, data, key: any)
	if type(key) ~= "string" or not STAMP[key] or not earned(data, key) then
		return
	end
	local paid = pay(player, data, key)
	local done = STAMP_STEP[key]
	if done then
		Analytics.OnboardStep(player, done, data)
	end
	SettingsRemote:Fire(player, { Message = "OnboardStamp", Stamp = key, Coins = if paid then Constants.COINS else 0 })
end

-- the Rooms stop's free furniture: one of each into their owned pieces, once ever
function Passport.RoomGift(player: Player, data)
	if data.Rewards.Claimed.Has("RoomGift") then
		return
	end
	PlayerData.Batch(player, function()
		data.Rewards.Claimed.Add("RoomGift")
		for _, id in Constants.ROOM_GIFT do
			local owned = data.Inventory.RoomOwned[id]
			owned.Set((owned.Get() or 0) + 1)
		end
	end)
end

function Passport.Left(player: Player)
	guesses[player] = nil
	unplayable[player] = nil
end

return Passport
