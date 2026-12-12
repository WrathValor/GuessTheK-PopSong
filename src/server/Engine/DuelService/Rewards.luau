--| Rewards
-- Turns a finished duel into XP, coins, wins and streaks, and returns
-- what each player earned so the results screen can show it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Levels = require(ReplicatedStorage.Modules.Levels)
local DailyQuests = require(script.Parent.Parent.RewardsService) -- Engine/RewardsService
local SeasonService = require(script.Parent.Parent.SeasonService) -- Engine/SeasonService
local Analytics = require(script.Parent.Parent.Analytics) -- Engine/Analytics
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local Scoring = require(script.Parent.Scoring) -- the duel maths (tests/Scoring.spec)
local GhostPool = require(script.Parent.Parent.GhostPool) -- Engine/GhostPool (its pure form helpers)
local GuessDrops = require(script.Parent.Parent.GuessDrops) -- Engine/GuessDrops (a pack ticket every 10 right answers)

local Rewards = {}

local BoostService = require(script.Parent.Parent.BoostService) -- Engine/BoostService

local function boosted(data, kind: string): boolean
	return BoostService.Active(data, kind)
end

-- the coin multiplier and how the results screen names it ("2× pass", "2× potion", "3× pass + potion")
local function coinBoost(data): (string, number)
	local pass, potion = data.GamePasses.Has("DoubleCoins") == true, boosted(data, "Coins")
	local mult = ShopCatalog.CoinMultiplier(pass, potion)
	local tag = if pass and potion then "3× pass + potion" elseif pass then "2× pass" elseif potion then "2× potion" else ""
	return tag, mult
end

-- [[ Same-rival guard ]]
-- duels between the same two players today (UTC), for DuelConstants.SAME_RIVAL_GAMES
local rivalGames: { [string]: number } = {}
local rivalDay = 0

-- counts this duel and returns how many the pair has now played today
local function countRivalGame(a: Player, b: Player): number
	local day = math.floor(os.time() / 86400)
	if day ~= rivalDay then
		rivalDay = day
		table.clear(rivalGames)
	end
	local x, y = a.UserId, b.UserId
	local key = if x < y then `{x}:{y}` else `{y}:{x}`
	rivalGames[key] = (rivalGames[key] or 0) + 1
	return rivalGames[key]
end

export type Earned = {
	XP: number,
	Coins: number,
	CoinsDetail: string,
	Streak: number,
	StreakLost: number, -- streak the player just lost (0 if none), for the Save Streak offer
	Perfect: boolean,
	Outcome: "Win" | "Lose" | "Draw" | "Solo" | "Left",
	Tutorial: boolean?, -- the tutorial's welcome gift was paid this time
	LevelUp: number?, -- the new level, when this match levelled the player up
	NewTitle: string?, -- level title unlocked by that level up (Modules/Levels.TITLES)
	Place: number?, -- Party Stages: where they finished (1 = first)
	PrevBest: number?, -- solo: best score before this run (the results screen's "NEW BEST!" sticker)
	NewBest: boolean?, -- solo: this run beat PrevBest
	XPBefore: number?, -- total XP before this match (the results screen's level bar)
	XPBoosted: boolean?, -- a 2× XP potion doubled it
	-- the results screen's Season bar: SP moved by a rated duel (Engine/SeasonService.Rate) and
	-- the Stars it earned. Before / After / Delta are nil when the game wasn't rated.
	Season: { Before: number?, After: number?, Delta: number?, Gap: number?, TierUp: boolean?, TierDown: boolean?, Stars: number }?,
	-- guess drops (Engine/GuessDrops): this game's right answers towards a pack ticket, for the
	-- results screen's PACK DROP row (nil: the game didn't count, e.g. practice)
	Drop: GuessDrops.Drop?,
}

-- Analytics for one player's finished game (after the data is written)
local TX = AnalyticsEvents.Transactions
local OUTCOME_TX = { Win = TX.DuelWin, Lose = TX.DuelLoss, Left = TX.DuelLoss, Draw = TX.DuelDraw, Solo = TX.Solo }

function Rewards._log(player: Player, data, result, earned: Earned, correct: number)
	local mode = if result.Ghost then "Ghost" elseif result.Solo then "Solo" else result.Mode
	local tx = OUTCOME_TX[earned.Outcome] or TX.Solo
	Analytics.Event(player, "GameFinished", correct, earned.Outcome, mode, if result.Packs then "On" else "Off")
	Analytics.Onboarding(player, "FinishedGame")
	if not result.Solo and not result.Tutorial then
		Analytics.Onboarding(player, "FinishedRealDuel")
		if earned.Outcome == "Win" then
			Analytics.Onboarding(player, "WonRealDuel")
		end
	end
	if earned.Tutorial then
		Analytics.Funnel(player, "Tutorial", tostring(player.UserId), "Finished")
		Analytics.OnboardStep(player, "PracticeFinished", data)
	end
	local session = result.Sessions and result.Sessions[player]
	if session then
		-- (a ghost game is on the Duel funnel, like the match it stands in for)
		Analytics.Funnel(player, if result.Solo and not result.Ghost then "Solo" else "Duel", session, "Results")
	end
	if earned.Coins > 0 then
		local sku = if earned.Perfect then TX.Perfect else tx
		Analytics.Economy(player, "Source", "Coins", earned.Coins, data.Currencies.Won.Get(), tx, sku)
	end
	if earned.XP > 0 then
		Analytics.Economy(player, "Source", "XP", earned.XP, data.Player.XP.Get(), tx, mode)
	end
	if earned.Perfect then
		Analytics.Event(player, "PerfectGame", 1, mode)
	end
	if earned.Outcome == "Win" and earned.Streak >= 2 and not result.Ghost then -- (a ghost win doesn't move the streak)
		Analytics.Event(player, "StreakReached", earned.Streak, if earned.Streak >= 10 then "10+" else tostring(earned.Streak))
	end
	if earned.StreakLost >= 2 then
		Analytics.Event(player, "StreakLost", earned.StreakLost, if earned.StreakLost >= 10 then "10+" else tostring(earned.StreakLost))
	end
	if earned.LevelUp then
		Analytics.Event(player, "LevelUp", earned.LevelUp, earned.NewTitle or "None")
	end
end

function Rewards.Apply(result, players: { Player }): { [Player]: Earned }
	local out = {}
	-- Season Points: Ranked Duels only (result.Ranked: two ranked searchers DuelService paired;
	-- casual duels, solo, the tutorial and party matches aren't rated). Worked out first, from
	-- both players' SP before the duel.
	local rated = if result.Ranked and not result.Solo and not result.Tutorial then SeasonService.Rate(result, players) else {}
	-- same-rival guard: past SAME_RIVAL_GAMES duels today against this rival, coins halve and
	-- wins stop growing the streak
	local farmed, rivalCount = false, 0
	if not result.Solo and not result.Tutorial and #players == 2 then
		rivalCount = countRivalGame(players[1], players[2])
		farmed = Scoring.IsFarmed(rivalCount)
	end
	-- a full game against a ghost rival: plays like a duel (win / lose / draw, perfect, AFK),
	-- but a win pays GHOST_COIN_SCALE of the stake (GHOST_TAPER_SCALE past GHOST_DAILY_WINS
	-- wins today), and it's never rated, never moves the streak and isn't a duel on the stats.
	-- Cut short by a real rival, it pays like practice.
	local ghost = result.Ghost ~= nil and not result.Tutorial and not result.Interrupted
	local today = math.floor(os.time() / 86400)
	for _, player in players do
		local ok, data = pcall(PlayerData.Get, player)
		if not ok or not data then
			continue
		end

		-- per-player round stats
		local correct, fastCorrect, ownedHits, answered = 0, 0, 0, 0
		for _, round in result.Rounds do
			local pick = round.Picks[player]
			if pick and pick.Picked ~= nil then
				answered += 1
			end
			if pick and pick.Correct then
				correct += 1
				if round.Owners and round.Owners[player] then
					ownedHits += 1
				end
				if pick.Tier <= DuelConstants.PERFECT_MAX_TIER then
					fastCorrect += 1
				end
			end
		end
		local perfect = Scoring.IsPerfect(correct, fastCorrect)

		-- suspect game (Scoring.Suspect): duels only. Flagged, never punished: it counts on the
		-- player's save (Statistics.SuspectGames, shown by the stats command) and in analytics.
		local suspect, suspectRounds = nil, 0
		if not result.Solo and not result.Tutorial then
			local mine = {}
			for _, round in result.Rounds do
				if round.Picks[player] then
					table.insert(mine, round.Picks[player])
				end
			end
			suspect, suspectRounds = Scoring.Suspect(mine)
		end

		local earned: Earned = {
			XP = correct * DuelConstants.XP_CORRECT,
			Coins = 0,
			CoinsDetail = "",
			Streak = data.Player.Streak.Get(),
			StreakLost = 0,
			Perfect = false,
			Outcome = "Solo",
		}

		if ghost then
			if result.Leaver == player then
				earned.Outcome = "Left"
				earned.XP = 0
			elseif result.Draw then
				earned.Outcome = "Draw"
				earned.XP += DuelConstants.XP_LOSE
				earned.Coins = DuelConstants.LOSER_COINS
				earned.CoinsDetail = "Draw"
			elseif result.Winner == player then
				earned.Outcome = "Win"
				earned.XP += DuelConstants.XP_WIN
				-- today's ghost wins before this one (a new UTC day starts the count again)
				local before = if data.Statistics.GhostDay.Get() == today then data.Statistics.GhostWinsToday.Get() else 0
				local coins, scale, tapered = Scoring.GhostCoins(result.Stake, before)
				earned.Coins = coins
				earned.CoinsDetail = `{result.Stake} stake × {math.floor(scale * 100 + 0.5)}% · ghost`
					.. (if tapered then " (daily limit)" else "")
				if tapered then
					Analytics.Event(player, "GhostLimit", before + 1)
				end
			else
				earned.Outcome = "Lose"
				earned.XP += DuelConstants.XP_LOSE
				earned.Coins = DuelConstants.LOSER_COINS
				earned.CoinsDetail = "Loser's share"
			end
		elseif result.Solo then
			-- solo practice pays the rolled stake as XP, a seventh of it per right answer (so
			-- clicking through at random isn't worth more than a duel)
			earned.Outcome = "Solo"
			earned.XP = math.floor(result.Stake * correct / DuelConstants.ROUNDS + 0.5)
			-- personal best (full 7-round runs only, so the tutorial or an open practice cut
			-- short by a rival can't set one)
			if not result.Tutorial and not result.Interrupted then
				local score = result.Scores[player] or 0
				earned.PrevBest = data.Statistics.SoloBest2.Get()
				earned.NewBest = score > (earned.PrevBest :: number)
			end
			-- the first-join tutorial: a one-time welcome gift
			if result.Tutorial and not data.Rewards.Claimed.Has("Tutorial") then
				earned.Coins = DuelConstants.TUTORIAL_COINS
				earned.CoinsDetail = "Welcome gift"
				earned.Tutorial = true
			end
		elseif result.Leaver == player then
			earned.Outcome = "Left"
			earned.XP = 0
			earned.StreakLost = earned.Streak
			earned.Streak = 0
		elseif result.Draw then
			earned.Outcome = "Draw"
			earned.XP += DuelConstants.XP_LOSE
			earned.Coins = DuelConstants.LOSER_COINS
			earned.CoinsDetail = "Draw"
		elseif result.Winner == player then
			earned.Outcome = "Win"
			if not farmed then
				earned.Streak += 1
			end
			local coins, mult = Scoring.WinCoins(result.Stake, earned.Streak)
			earned.XP += DuelConstants.XP_WIN
			earned.Coins = coins
			earned.CoinsDetail = if mult > 1 then `{result.Stake} × {mult}` else `{result.Stake} stake`
		else
			earned.Outcome = "Lose"
			earned.XP += DuelConstants.XP_LOSE
			earned.Coins = DuelConstants.LOSER_COINS
			earned.CoinsDetail = "Loser's share"
			earned.StreakLost = earned.Streak
			earned.Streak = 0
		end

		-- owned-song bonus: guessed a song you own
		if ownedHits > 0 and not result.Solo and earned.Outcome ~= "Left" then
			earned.XP += ownedHits * DuelConstants.OWNED_XP
		end

		if perfect and (ghost or not result.Solo) and earned.Outcome ~= "Left" then
			earned.Perfect = true
			earned.XP += DuelConstants.PERFECT_XP
			earned.Coins += DuelConstants.PERFECT_COINS
			earned.CoinsDetail ..= " + perfect"
		end

		-- coins for each right answer, win or lose (DuelConstants.COINS_CORRECT)
		if correct > 0 and (ghost or not result.Solo) and earned.Outcome ~= "Left" then
			earned.Coins += correct * DuelConstants.COINS_CORRECT
			earned.CoinsDetail ..= ` + {correct} right`
		end

		-- same-rival guard (see `farmed` above)
		if farmed and earned.Coins > 0 then
			earned.Coins = Scoring.RivalCoins(earned.Coins)
			earned.CoinsDetail ..= " · same rival ×½"
			Analytics.Event(player, "RivalLimit", rivalCount, earned.Outcome)
		end

		-- AFK guard: no answer in any round = no coins (the base XP still counts). Not for a win
		-- by forfeit: a rival who quits before you've answered still pays you the stake.
		local wonByForfeit = result.Forfeit and result.Leaver ~= nil and result.Leaver ~= player and earned.Outcome == "Win"
		if (ghost or not result.Solo) and answered == 0 and earned.Coins > 0 and not wonByForfeit then
			earned.Coins = 0
			earned.CoinsDetail = "No answers, no coins"
		end

		-- 2× Coins pass and / or a coin potion: ×2 each, ×3 together (ShopCatalog.CoinMultiplier)
		if earned.Coins > 0 and not earned.Tutorial then
			local tag, mult = coinBoost(data)
			if mult > 1 then
				earned.Coins *= mult
				earned.CoinsDetail = if earned.CoinsDetail ~= "" then `{earned.CoinsDetail} · {tag}` else tag
			end
		end
		-- 2× XP potion
		if earned.XP > 0 and not earned.Tutorial and boosted(data, "XP") then
			earned.XP *= 2
			earned.XPBoosted = true
		end

		-- level up? (the results screen shows it next to the XP)
		earned.XPBefore = data.Player.XP.Get()
		local before = Levels.FromXP(data.Player.XP.Get())
		local after = Levels.FromXP(data.Player.XP.Get() + earned.XP)
		if after > before then
			earned.LevelUp = after
			for _, t in Levels.TITLES do
				if t.Level > before and t.Level <= after then
					earned.NewTitle = t.Title
				end
			end
		end

		-- write it all in one replication flush
		PlayerData.Batch(player, function()
			if earned.XP > 0 then
				data.Player.XP.Increment(earned.XP)
			end
			if earned.Tutorial then
				data.Rewards.Claimed.Add("Tutorial")
				data.Settings.TutorialDone.Set(true)
			end
			if earned.Coins > 0 then
				data.Currencies.Won.Increment(earned.Coins)
				data.Statistics.CoinsEarned.Increment(earned.Coins)
			end
			if correct > 0 then
				data.Statistics.CorrectAnswers.Increment(correct)
			end
			if earned.Perfect then
				data.Statistics.PerfectGames.Increment(1)
			end
			if suspect then
				data.Statistics.SuspectGames.Increment(1)
			end
			-- recent form for the next ghost (GhostPool.Target): 1v1 duels and ghost games,
			-- not practice, the tutorial or party stages
			if (ghost or not (result.Solo or result.Tutorial or result.Party)) and not result.Interrupted then
				data.Statistics.Form.Set(GhostPool.PushForm(data.Statistics.Form.Get(), result.Scores[player] or 0, earned.Outcome))
			end
			if ghost then
				-- a ghost game: its own counters (no streak, duel or practice stats)
				data.Statistics.GhostGames.Increment(1)
				if earned.Outcome == "Win" then
					data.Statistics.GhostWins.Increment(1)
					if data.Statistics.GhostDay.Get() ~= today then
						data.Statistics.GhostDay.Set(today)
						data.Statistics.GhostWinsToday.Set(0)
					end
					data.Statistics.GhostWinsToday.Increment(1)
				end
			elseif result.Solo then
				if not result.Interrupted then
					data.Statistics.SoloGames.Increment(1)
				end
				if earned.NewBest then
					data.Statistics.SoloBest2.Set(math.max(0, result.Scores[player] or 0))
				end
			else
				data.Statistics.Duels.Increment(1)
				data.Player.Streak.Set(earned.Streak)
				-- what a Save Streak purchase would give back (cleared by a win or a draw)
				data.Player.LostStreak.Set(earned.StreakLost)
				if earned.Outcome == "Win" then
					data.Statistics.Wins.Increment(1)
					if earned.Streak > data.Statistics.HighestStreak.Get() then
						data.Statistics.HighestStreak.Set(earned.Streak)
					end
				elseif earned.Outcome == "Draw" then
					data.Statistics.Draws.Increment(1)
				else -- "Lose" or "Left"
					data.Statistics.Losses.Increment(1)
				end
			end
		end)

		out[player] = earned
		Rewards._log(player, data, result, earned, correct)
		if suspect then
			Analytics.Event(player, "SuspectGame", suspectRounds, suspect)
			warn(`[Rewards] suspect game: {player.Name} ({player.UserId}) {suspect} ×{suspectRounds}`)
		end

		-- season Stars (Engine/SeasonService): a duel played (+ won), or a solo game; with the SP
		-- the duel moved, for the results screen's Season bar
		local stars = 0
		if result.Solo then
			-- (not for an open practice a rival cut short: starting solo then letting someone
			-- step on mustn't be a quick way to farm Stars)
			if not result.Interrupted then
				stars = SeasonService.Award(player, "Solo")
			end
		elseif earned.Outcome ~= "Left" then
			stars = SeasonService.Award(player, "Duel", earned.Outcome == "Win")
		end
		-- ranked missions (SeasonConstants.MISSIONS): a rated duel played to the end
		if rated[player] and earned.Outcome ~= "Left" then
			SeasonService.Record(player, { RankedDuels = 1, RankedWins = if earned.Outcome == "Win" then 1 else 0, RankedCorrect = correct })
		end
		local sp = rated[player]
		earned.Season = {
			Before = sp and sp.Before,
			After = sp and sp.After,
			Delta = sp and sp.Delta,
			Gap = sp and sp.Gap,
			TierUp = sp and sp.TierUp,
			TierDown = sp and sp.TierDown,
			Stars = stars,
		}

		-- guess drops: right answers towards a pack ticket (duels and ghost games; not practice
		-- or the tutorial, which pay XP only)
		if (ghost or not result.Solo) and not result.Tutorial and earned.Outcome ~= "Left" then
			earned.Drop = GuessDrops.Record(player, correct, if ghost then "Ghost" else "Duel")
		end

		-- daily quest counters (Rewards screen)
		task.spawn(DailyQuests.Record, player, {
			Correct = correct,
			Win = earned.Outcome == "Win",
			Lost = earned.Outcome == "Lose" or earned.Outcome == "Left",
			Solo = result.Solo and not ghost,
			Perfect = earned.Perfect == true,
		})
	end
	return out
end

-- [[ Party Stages ]]

-- A party match (Engine/PartyService): coins are the rolled pot (result.Stake, already times
-- info.Multiplier for FFA size / custom pool) paid by placement (PAYOUT). XP is the usual per-correct XP plus
-- a win / loss bonus. Nothing for anyone who left, and nothing at all when info.Eligible is
-- false (a custom pool under MIN_POOL_REWARDS songs). Party matches never touch win streaks.
-- info = { Multiplier, Eligible, Kind }
function Rewards.ApplyParty(result, info): { [Player]: Earned }
	local PartyConstants = require(ReplicatedStorage.Constants.PartyConstants)
	local out = {}
	local payout = if info.Kind == "Duel" then PartyConstants.DUEL_PAYOUT else PartyConstants.PAYOUT
	for place, player in result.Placement or {} do
		local ok, data = pcall(PlayerData.Get, player)
		if not ok or not data or not player.Parent then
			continue
		end
		local correct, answered = 0, 0
		for _, round in result.Rounds do
			local pick = round.Picks[player]
			if pick and pick.Picked ~= nil then
				answered += 1
			end
			if pick and pick.Correct then
				correct += 1
			end
		end
		local left = result.Left and result.Left[player] == true
		local earned: Earned = {
			XP = 0,
			Coins = 0,
			CoinsDetail = "",
			Streak = data.Player.Streak.Get(),
			StreakLost = 0,
			Perfect = false,
			Outcome = if left then "Left" elseif place == 1 then "Win" else "Lose",
		}
		earned.Place = place
		if not left and info.Eligible then
			local share = payout[place] or payout[#payout]
			local pot = result.Stake or 0
			earned.Coins = math.floor(pot * share + 0.5) + correct * DuelConstants.COINS_CORRECT
			earned.CoinsDetail = `{math.floor(share * 100 + 0.5)}% of {pot} pot`
				.. (if correct > 0 then ` + {correct} right` else "")
			earned.XP = correct * DuelConstants.XP_CORRECT + (if place == 1 then DuelConstants.XP_WIN else DuelConstants.XP_LOSE)
			-- AFK guard: no answer in any round = no share of the pot (the XP still counts)
			if answered == 0 then
				earned.Coins = 0
				earned.CoinsDetail = "No answers, no coins"
			end
			if earned.Coins > 0 then
				local tag, mult = coinBoost(data)
				if mult > 1 then
					earned.Coins *= mult
					earned.CoinsDetail ..= ` · {tag}`
				end
			end
			if earned.XP > 0 and boosted(data, "XP") then
				earned.XP *= 2
				earned.XPBoosted = true
			end
		elseif not left then
			earned.CoinsDetail = `Custom pools need {PartyConstants.MIN_POOL_REWARDS}+ songs to pay out`
		end

		local before = Levels.FromXP(data.Player.XP.Get())
		local after = Levels.FromXP(data.Player.XP.Get() + earned.XP)
		if after > before then
			earned.LevelUp = after
			for _, t in Levels.TITLES do
				if t.Level > before and t.Level <= after then
					earned.NewTitle = t.Title
				end
			end
		end

		PlayerData.Batch(player, function()
			if earned.XP > 0 then
				data.Player.XP.Increment(earned.XP)
			end
			if earned.Coins > 0 then
				data.Currencies.Won.Increment(earned.Coins)
				data.Statistics.CoinsEarned.Increment(earned.Coins)
			end
			if correct > 0 then
				data.Statistics.CorrectAnswers.Increment(correct)
			end
		end)
		out[player] = earned

		local placeName = if left then "Left" else ({ "1st", "2nd", "3rd", "4th", "5th", "6th" })[place] or "6th"
		Analytics.Event(player, "PartyFinished", correct, info.Kind, placeName)
		if earned.Coins > 0 then
			Analytics.Economy(player, "Source", "Coins", earned.Coins, data.Currencies.Won.Get(), TX.Party, info.Kind)
		end
		if earned.XP > 0 then
			Analytics.Economy(player, "Source", "XP", earned.XP, data.Player.XP.Get(), TX.Party, info.Kind)
		end
		if earned.LevelUp then
			Analytics.Event(player, "LevelUp", earned.LevelUp, earned.NewTitle or "None")
		end
		if not left then
			if info.Eligible then
				earned.Drop = GuessDrops.Record(player, correct, "Party") -- (not a custom pool too small to pay)
			end
			task.spawn(DailyQuests.Record, player, {
				Correct = correct,
				Win = place == 1,
				Lost = false,
				Solo = false,
				Perfect = false,
			})
		end
	end
	return out
end

return Rewards
