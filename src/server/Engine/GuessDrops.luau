--| GuessDrops
-- Guessing drops packs (core audit, 10 Dec 2026): every DuelConstants.GUESS_DROP.EVERY right
-- answers drop a pack ticket, up to GUESS_DROP.DAILY a UTC day, so playing well brings a pack
-- reveal every few games. Counted from duels, ghost games and Party Stages (DuelService/Rewards)
-- and Rapid Fire + Encore Run (Engine/RapidService); solo practice pays XP only, so it doesn't
-- count. Saved in Statistics.DropRight (towards the next ticket), DropsToday and DropDay.
-- The client hears { Message = "GuessDrop", Tickets, Progress, Every, Capped } on QueueRemote
-- (DuelController shows the notification) whenever a ticket drops. The progress itself is
-- read on the client from the saved stats (HUD chip), and a duel's results get the summary.
--   GuessDrops.Record(player, right, mode) -> Drop? -- after the game's own rewards are written;
--     doesn't yield. Drop = { Before, Right, After, Every, Tickets, Capped } (nil: nothing counted),
--     the results screen's PACK DROP row (DuelService/Rewards puts it on Earned.Drop)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsEvents = require(ReplicatedStorage.Constants.AnalyticsEvents)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Server
local Analytics = require(script.Parent.Analytics)
local Scoring = require(script.Parent.DuelService.Scoring) -- the maths (tests/Scoring.spec)

local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local DROP = DuelConstants.GUESS_DROP

local GuessDrops = {}

export type Drop = { Before: number, Right: number, After: number, Every: number, Tickets: number, Capped: boolean? }

-- Counts `right` answers towards the next ticket and drops any it earned. `mode` is the
-- analytics SKU ("Duel", "Ghost", "Party", "Rapid", "Encore").
function GuessDrops.Record(player: Player, right: number, mode: string): Drop?
	if right <= 0 or not player.Parent then
		return nil
	end
	local data = PlayerData.Get(player)
	if not data then
		return nil
	end
	local stats = data.Statistics
	local day = os.time() // 86400
	local today = if stats.DropDay.Get() == day then stats.DropsToday.Get() else 0
	local before = stats.DropRight.Get()
	local tickets, progress = Scoring.GuessDrop(before, right, today)
	PlayerData.Batch(player, function()
		if stats.DropDay.Get() ~= day then
			stats.DropDay.Set(day)
			stats.DropsToday.Set(0)
		end
		stats.DropRight.Set(progress)
		if tickets > 0 then
			stats.DropsToday.Increment(tickets)
			Currencies.Data(data, "Tickets").Increment(tickets)
		end
	end)
	if tickets > 0 then
		local tx = AnalyticsEvents.Transactions.GuessDrop
		Analytics.Economy(player, "Source", "Tickets", tickets, Currencies.Data(data, "Tickets").Get(), tx, mode)
		QueueRemote:Fire(player, {
			Message = "GuessDrop",
			Tickets = tickets,
			Progress = progress,
			Every = DROP.EVERY,
			Capped = today + tickets >= DROP.DAILY or nil,
		})
	end
	return {
		Before = math.min(before, DROP.EVERY),
		Right = right,
		After = progress,
		Every = DROP.EVERY,
		Tickets = tickets,
		Capped = today + tickets >= DROP.DAILY or nil,
	}
end

return GuessDrops
