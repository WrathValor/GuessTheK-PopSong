-- Match results ("Match results · before seasons" board; Build.luau makes the frame): the
-- per-round table, the total bar and your all-time record against this rival on the left;
-- the winner's banner + photocard, what you earned (coins, XP, streak), your level and
-- CONTINUE / REMATCH on the right (a Ranked Duel adds SEARCH AGAIN between them: another
-- ranked search, like Encore's Again).
-- After a 1v1 or ghost loss the right side is about you instead (design canvas, board 84):
-- your card under a GOOD TRY! ribbon, who beat you and your best round (LossNote), right
-- answers in the third tile, how many wins the next level reward is, a streak row with SAVE
-- STREAK when a 2+ streak just ended (the offer still pops up by itself too), BACK TO STREET.
-- Solo practice swaps the copied "rival" for its own layout: a GUESSED AT column (how much of
-- the clip you needed), a rank stamp and personal best, Play again and Find a rival.
-- Auto next: once the reveal is done, REMATCH / PLAY AGAIN counts down AUTO_NEXT seconds (its
-- AutoFill bar fills, the note reads "Next game in 5…") and then presses itself. Any tap or key
-- stops it. Not when a Save Streak offer is up. (Only ~16% of solo players and ~48% of duellists
-- played on when they had to choose, Nov 2026.)

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local FitPanel = require(ReplicatedStorage.Modules.UI.FitPanel)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local PadBinds = require(ReplicatedStorage.Modules.UI.PadBinds)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local GhostArt = require(ReplicatedStorage.Modules.UI.GhostArt) -- the ghost rival's face
local UITypes = require(ReplicatedStorage.Types.UITypes)
local SeasonArt = require(ReplicatedStorage.Modules.UI.SeasonArt)
local RankResult = require(ReplicatedStorage.Modules.UI.RankResult)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local Levels = require(ReplicatedStorage.Modules.Levels)
local FavoritePrompt = require(script.Parent.Parent.Parent.FavoritePrompt) -- Client/FavoritePrompt
local TitleChip = require(ReplicatedStorage.Modules.UI.TitleChip)
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local LikeGoalConstants = require(ReplicatedStorage.Constants.LikeGoalConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local AnalyticsClient = require(ReplicatedStorage.Modules.AnalyticsClient)
local Prices = require(ReplicatedStorage.Modules.Prices)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local ME = tostring(LOCAL_PLAYER.UserId)
local DuelRemote = Bridgenet.ReferenceBridge("DuelRemote")
local QueueRemote = Bridgenet.ReferenceBridge("QueueRemote")
local DOUBLE = (function()
	for _, pass in ShopCatalog.Passes do
		if pass.Id == "DoubleCoins" then
			return pass
		end
	end
	return { Id = "DoubleCoins", GamePassId = 0 }
end)()
local C = Color3.fromHex
local CELL = { Correct = C("A7E9B8"), Wrong = C("FFD2CE"), None = C("EDE4D4") }
local WHITE = C("FFFFFF")

-- solo: one scale for the points chip and the clip ladder (fast = green … slow = orange)
local SOLO_FAST, SOLO_MID, SOLO_SLOW, SOLO_MISS = C("A7E9B8"), C("FFE07A"), C("FFB38A"), C("FFD2DE")
local PIP_COLOURS = { SOLO_FAST, SOLO_FAST, SOLO_MID, SOLO_SLOW, SOLO_SLOW } -- by tier used
local PIP_MISS = C("E3DEEA")
-- solo rank: share of the max score needed, best first
local GRADES = {
	{ Letter = "S", Share = 0.9, Colour = C("FF9EC4") },
	{ Letter = "A", Share = 0.7, Colour = C("FFE07A") },
	{ Letter = "B", Share = 0.5, Colour = C("9ED8F5") },
	{ Letter = "C", Share = 0.3, Colour = C("A7E9B8") },
	{ Letter = "D", Share = 0, Colour = C("B9A6FF") },
}
-- total bar stickers: duel columns sit under YOU / RIVAL; solo's "30 / 48" is wider, at the end
local STICKER = {
	You = { X = 513, Colour = C("FF8A80") },
	Rival = { X = 585, Colour = C("B9A6FF") },
	Solo = { X = 568, Width = 96, Colour = C("FFE07A") },
}
local TITLE_TAG = { Duel = C("FFE07A"), Solo = C("9ED8F5") }
-- seconds REMATCH / PLAY AGAIN counts down before the next game starts by itself
local AUTO_NEXT = 6
-- the inputs that stop the countdown (a tap, a click, a key or a pad button; not mouse moves)
local STOP_INPUTS = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.Touch] = true,
	[Enum.UserInputType.Keyboard] = true,
	[Enum.UserInputType.Gamepad1] = true,
}

-- points → snippet tier (1 = the shortest clip); nil for a miss
local function tierOf(points: number): number?
	for i, p in DuelConstants.TIER_POINTS do
		if p == points then
			return i
		end
	end
	return nil
end

-- the tier a right answer came on (rounds carry it now; points alone can't say once the
-- ENCORE round doubles them)
local function pickTier(pick): number?
	if not pick or not pick.Correct then
		return nil
	end
	return pick.Tier or tierOf(pick.Points)
end

-- the like line's reward chip: the goal's main reward (an item, else tickets, upgrades, coins)
-- with its icon, and "+ more" when it pays more than one thing
local ITEM_KINDS = { "Set", "Stage", "Mic", "Banner", "Photocard", "Title" }
local function headline(reward): (string, string)
	for _, kind in ITEM_KINDS do
		local id = reward[kind]
		if type(id) == "string" then
			local name = id
			if kind == "Set" then
				local set = ShopCatalog.GetSet(id)
				name = if set then set.Name else id
			elseif kind == "Stage" or kind == "Mic" then
				local item = ShopCatalog.GetItem(kind, id)
				name = if item then item.Name else id
			elseif kind == "Title" then
				name = `"{id}" title`
			else
				name = `{id} {string.lower(kind)}`
			end
			return name, SeasonConstants.ICONS.Stars
		end
	end
	for _, id in { "Tickets", "Upgrades", "Coins" } do
		local n = reward[id]
		if type(n) == "number" and n > 0 then
			local c = Currencies.Get(id)
			local label = if id == "Coins" then tostring(n) elseif id == "Tickets" then (if n == 1 then "×1 ticket" else `×{n} tickets`) else (if n == 1 then "×1 upgrade" else `×{n} upgrades`)
			return label, if c then c.Icon else ""
		end
	end
	return "", ""
end

-- The PACK DROP row: lilac pips for the answers you had, pink for this game's; mint with
-- "+1 PACK TICKET!" when it tipped over (the pips then show the new count). Capped: today's
-- tickets have all dropped.
local function fillDropRow(row, drop)
	local C = Color3.fromHex
	local every = drop.Every or 10
	local got = (drop.Tickets or 0) > 0
	row.BackgroundColor3 = if got then C("A7E9B8") else C("FFFFFF")
	row.Icon.Visible = got
	row.Label.Position = UDim2.new(0, if got then 48 else 12, 0.5, 0)
	row.Label.Text = if got then (if drop.Tickets == 1 then "+1 PACK TICKET!" else `+{drop.Tickets} PACK TICKETS!`) else "PACK DROP"
	row.Label.Size = UDim2.fromOffset(if got then 200 else 104, 20)
	row.Pips.Visible = not got
	for i = 1, every do
		local pip = row.Pips:FindFirstChild(`Pip{i}`)
		if pip then
			pip.BackgroundColor3 = if i <= drop.Before then C("B9A6FF") elseif i <= drop.After then C("FF9EC4") else C("E6E1F0")
		end
	end
	row.Count.Text = if got then `next: {drop.After}/{every}`
		elseif drop.Capped then "today's drops done"
		else `+{drop.Right} · {drop.After}/{every}`
end

local function fillLikeLine(line, likes: number, goal)
	local left = math.max(0, goal.Likes - likes)
	line.Label.Text = `Like the game · {left} to go!`
	line.Bar.Fill.Size = UDim2.fromScale(math.clamp(likes / goal.Likes, 0, 1), 1)
	line.Bar.Fill.Visible = likes > 0
	line.Count.Text = `{likes} / {goal.Likes} likes`
	local label, icon = headline(goal.Reward)
	line.Chip.Row.Reward.Text = label
	line.Chip.Row.Icon.Image = goal.Icon or icon
	local kinds = 0
	for _ in goal.Reward do
		kinds += 1
	end
	if goal.Reward.TitleTier then
		kinds -= 1
	end
	line.Chip.More.Text = if kinds > 1 then "+ more for everyone" else "for everyone"
end

local function soloColour(pick): Color3
	local tier = pickTier(pick)
	return if not tier then SOLO_MISS elseif tier <= 2 then SOLO_FAST elseif tier == 3 then SOLO_MID else SOLO_SLOW
end

-- best possible score: the top tier every round, ENCORE rounds counted over
local function maxScore(rounds): number
	local max = 0
	for _, round in rounds do
		max += DuelConstants.TIER_POINTS[1] * (round.Multiplier or 1)
	end
	return max
end

local function signed(points: number): string
	return if points > 0 then `+{points}` elseif points < 0 then `−{-points}` else "0"
end

local function seconds(s: number): string
	return (if s < 1 then string.format("%.1f", s) else tostring(s)) .. " s"
end

-- the next level that pays a level reward, after `level` ("LV 10 · Rookie title")
local function nextReward(level: number): string?
	for _, r in RewardsCatalog.LEVEL_REWARDS do
		if r.Level > level then
			local what = if r.Reward.Title then `{r.Reward.Title} title` else RewardsCatalog.RewardText(r.Reward)
			return `NEXT REWARD · LV {r.Level} · {what}`
		end
	end
	return nil
end

-- after a loss: how close the next level is in wins (a win's XP plus a few right answers
-- each), then the next level reward: "LV 9 in about 3 wins · LV 10 Rookie title" (the next
-- level is always close; the reward can be a long way off, so it isn't counted in wins)
local WIN_XP_GUESS = DuelConstants.XP_WIN + 3 * DuelConstants.XP_CORRECT
local function nextRewardWins(totalXP: number): string?
	local level, into, need = Levels.FromXP(totalXP)
	if level >= Levels.MAX_LEVEL then
		return nil
	end
	local wins = math.max(1, math.ceil((need - into) / WIN_XP_GUESS))
	local soon = `LV {level + 1} in about {wins} win{if wins == 1 then "" else "s"}`
	for _, r in RewardsCatalog.LEVEL_REWARDS do
		if r.Level > level then
			local what = if r.Reward.Title then `{r.Reward.Title} title` else RewardsCatalog.RewardText(r.Reward)
			return if r.Level == level + 1 then `{soon} · {what}` else `{soon} · LV {r.Level} {what}`
		end
	end
	return soon
end

-- the Level card: "Lv n", XP into the level, the bar (lilac = what you had, yellow = this
-- match) and the next level reward
local function fillLevel(card, before: number?, gained: number)
	card.Source.Text = `+{gained} XP this match`
	local bar = card.Bar
	if not before then
		local lv, into, need = Levels.FromXP(0)
		card.Value.Text = `Lv {lv}`
		card.Progress.Text = `{into} / {need} XP`
		bar.Visible = false
		return
	end
	local lvBefore, intoBefore, need = Levels.FromXP(before)
	local lvAfter, intoAfter, needAfter = Levels.FromXP(before + gained)
	card.Value.Text = `Lv {lvAfter}`
	card.Now.Text = `LEVEL {lvAfter}`
	local maxed = lvAfter >= Levels.MAX_LEVEL
	card.Progress.Text = if maxed then "MAX LEVEL" else `{intoAfter} / {needAfter} XP`
	card.Next.Text = nextReward(lvAfter) or ""
	local old, gain
	if lvAfter > lvBefore then
		old, gain = 0, intoAfter / needAfter
	else
		old, gain = intoBefore / need, (intoAfter - intoBefore) / need
	end
	if maxed then
		old, gain = 1, 0
	end
	bar.Visible = true
	-- both fills are rounded pills from the left: Gain runs to the new total behind Old, so only
	-- its rounded right end shows past Old (no square ends, no notch where they meet)
	bar.Old.Size = UDim2.fromScale(old, 1)
	bar.Gain.Size = UDim2.fromScale(math.clamp(old + gain, 0, 1), 1)
end

-- the record strip under the total bar: your all-time record against this rival
-- (record = { W, L, Last, Delta } from DuelService / RivalRecord; nil = hidden)
local PIP = { W = C("A7E9B8"), L = C("FFD2CE") }
local function fillRecord(strip, record, rivalName: string)
	strip.Visible = record ~= nil
	if not record then
		return
	end
	strip.Label.Text = `VS {string.upper(rivalName)} · ALL TIME`
	strip.Score.Text = `{record.W} <font color="#8A8497">–</font> {record.L}`
	local won = record.Delta == "Win"
	strip.Delta.Text = if won then "+1 WIN" else "+1 LOSS"
	strip.Delta.BackgroundColor3 = if won then PIP.W else PIP.L
	-- just after the score, however wide it is
	strip.Delta.Position = UDim2.fromOffset(14 + strip.Score.TextBounds.X + 14, 33)
	local last = record.Last or ""
	for k = 1, 5 do
		local pip = strip.Pips:FindFirstChild("P" .. k)
		local r = last:sub(k, k)
		if pip then
			pip.Visible = r ~= ""
			pip.Text = r
			pip.BackgroundColor3 = PIP[r] or PIP.W
			-- the newest (this match) a touch bigger
			pip.Size = if k == #last then UDim2.fromOffset(23, 23) else UDim2.fromOffset(20, 20)
		end
	end
end

-- reveal timing: rows drop in one by one, then the totals, then the winner card
local REVEAL_DELAY = 0.45 -- lets the frame finish opening
local ROW_GAP = 0.28
local ROW_SLIDE = 36
local POP = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function scaleOf(gui: GuiObject): UIScale
	local scale = gui:FindFirstChild("RevealScale") :: UIScale?
	if not scale then
		local s = Instance.new("UIScale")
		s.Name = "RevealScale"
		s.Parent = gui
		scale = s
	end
	return scale :: UIScale
end

local Results = {}
Results.__index = Results

function Results.new()
	local self = setmetatable({}, Results)
	self.Name = "Results"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._interface = nil
	self._frame = nil :: any
	self._janitor = Janitor.new()
	self._rivalId = nil :: number?
	return (self :: any) :: UITypes.Controller
end

function Results:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Results")
	self._frame.Visible = false
	ButtonScale.ApplyToDescendants(self._frame)
	FitPanel.Watch(self._frame, self._janitor) -- bigger panel on phones, like the Shop
	local w = self._frame.Panel.Winner
	-- Rematch / Leave run from the controller too (Y / B, see Activate)
	local function rematch()
		DuelRemote:Fire({ Action = "Rematch" })
		if self._solo then
			self._rematchRequested = true
			w.Rematch.Active = false
			w.RematchNote.Visible = true
			w.RematchNote.Text = "Starting…"
			return
		end
		-- duels: wait for the rival on the queue screen. The request stays open there (leaving
		-- the stage drops it), so closing this screen mustn't cancel it.
		self._rematchRequested = false
		self._staying = true -- another duel is coming: no favourite prompt yet
		self._interface:Open("Queue")
		local queue = self._interface:GetController("Queue")
		if queue then
			queue:ShowRematch()
		end
	end
	local function leave()
		QueueRemote:Fire("Leave")
		self._interface:Close(self.Name)
	end
	self._rematch, self._leave = rematch, leave
	self._janitor:Add(w.Rematch.Activated:Connect(rematch))
	self._janitor:Add(w.Leave.Activated:Connect(leave))

	-- the loss layout's streak row: SAVE STREAK opens the Save Streak offer again (it pops up by
	-- itself after the reveal; this is for someone who closed it), and a save marks the row
	local function streakSaved()
		local row = w:FindFirstChild("StreakRow")
		if row then
			row.Label.Text = "Streak saved!"
			row.Note.Text = "It carries on from your next win"
			row.Save.Visible = false
		end
	end
	self._streakSaved = streakSaved -- handed to the Save Streak controller in Show
	local row = w:FindFirstChild("StreakRow")
	if row then
		self._janitor:Add(row.Save.Activated:Connect(function()
			local s = self._interface:GetController("SaveStreak")
			if s and (self._lostStreak or 0) >= 2 then
				s:Show(self._lostStreak)
			end
		end))
	end

	-- the 2× Coins row: its price (once), and BUY opens Roblox's pass prompt
	task.spawn(function()
		local ok, info = Prices.Fetch(DOUBLE.GamePassId, Enum.InfoType.GamePass) -- (regional price)
		if ok and info and info.PriceInRobux then
			self._doublePrice = tostring(info.PriceInRobux)
			w.Double.Buy.Inner.Label.Text = self._doublePrice
		end
	end)
	self._janitor:Add(w.Double.Buy.Activated:Connect(function()
		AnalyticsClient.Event("MoneyOffer", 1, "DoubleCoins", "Results")
		MarketplaceService:PromptGamePassPurchase(LOCAL_PLAYER, DOUBLE.GamePassId)
	end))
	-- bought it: the row goes
	self._janitor:Add(MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
		if player == LOCAL_PLAYER and passId == DOUBLE.GamePassId and bought then
			w.Double.Visible = false
		end
	end))
	-- Ranked Duel: step off and start another ranked search (PLAY › Ranked › Ranked Duel's search)
	local again = w:FindFirstChild("SearchAgain")
	if again then
		self._janitor:Add(again.Activated:Connect(function()
			self:_stopAuto()
			QueueRemote:Fire("Leave")
			QueueRemote:Fire({ Request = "Search", Ranked = true })
			self._interface:Close(self.Name)
		end))
	end
	-- solo: step off and go find a real duel (the nearest stage with someone waiting)
	self._janitor:Add(w.FindRival.Activated:Connect(function()
		QueueRemote:Fire("Leave")
		QueueRemote:Fire("QuickPlay")
		self._interface:Close(self.Name)
	end))
end

function Results:Show(packet, info)
	local panel = self._frame.Panel
	local w = panel.Winner
	self:_stopAuto()
	self._solo = packet.Solo
	self._ghost = packet.Ghost == true
	-- answered at least one round: an AFK player isn't counted into game after game (each one
	-- still pays the base XP), so the auto next only runs for someone who played
	self._answered = false
	for _, round in packet.Rounds or {} do
		local pick = round.Picks and round.Picks[ME]
		if pick and pick.Picked == true then -- (the packet's Picked is a boolean: false on a round with no answer)
			self._answered = true
			break
		end
	end
	self._wasDuel = not packet.Solo and not packet.Tutorial
	self._staying = false
	self._max = maxScore(packet.Rounds)
	self._rematchRequested = false

	local rivalKey
	for k in packet.Scores do
		if k ~= ME then
			rivalKey = k
		end
	end
	if packet.Solo then
		rivalKey = ME -- you vs you
	end
	self._rivalId = rivalKey and tonumber(rivalKey)
	local rivalName = if packet.Solo then LOCAL_PLAYER.DisplayName else "Rival"
	if info then
		for _, p in info.Players do
			if tostring(p.UserId) == rivalKey then
				rivalName = p.Name
			end
		end
	end

	local solo = packet.Solo == true
	self:_layout(solo, packet.Tutorial == true, packet.Ranked == true)
	if packet.Ghost then
		-- against a ghost, "rematch" is a new ghost: the button reads PLAY AGAIN
		w.Rematch.Label.Visible = false
		w.Rematch.SoloLabel.Visible = true
	end

	-- round table
	local rows = panel.Table.Rows
	local header = panel.Table.Header
	header.ColRival.Visible = rivalKey ~= nil
	header.Song.Text = if packet.Mode == "Choreography" then "SONG · CHOREOGRAPHY" else "SONG · AUDIO"
	local ladder = DuelConstants.TIERS[packet.Mode] or DuelConstants.TIERS.Song
	local correct, fastest, fastCount, roundsWon = 0, nil :: number?, 0, 0
	for i = 1, 7 do
		local row = rows:FindFirstChild("Round" .. i)
		local round = packet.Rounds[i]
		if row then
			row.Visible = round ~= nil
			if round then
				row.Title.Text = round.Name
				row.Artist.Text = round.Artist
				local mine = round.Picks[ME]
				local function cell(frame, pick)
					frame.Visible = pick ~= nil
					if pick then
						frame.BackgroundColor3 = if solo then soloColour(pick)
							elseif pick.Correct then CELL.Correct
							elseif pick.Picked then CELL.Wrong
							else CELL.None
						frame.Value.Text = signed(pick.Points)
					end
				end
				cell(row.You, mine)
				cell(row.Rival, if solo then nil elseif rivalKey then round.Picks[rivalKey] else nil)

				if solo then
					-- how much of the clip you needed: lit pips up to that tier, then its length
					local tier = pickTier(mine)
					for k = 1, 5 do
						local pip = row.Clip.Pips:FindFirstChild(tostring(k))
						if pip then
							pip.BackgroundColor3 = if not tier then PIP_MISS elseif k <= tier then PIP_COLOURS[tier] else WHITE
						end
					end
					-- "Wrong" when you guessed and it wasn't it, "Missed" only when you never answered
					row.Clip.Time.Text = (if tier then seconds(ladder[tier])
						elseif mine and mine.Picked then "Wrong"
						else "Missed") .. (if (round.Multiplier or 1) > 1 then ` · ×{round.Multiplier}` else "")
					if tier then
						correct += 1
						if not fastest or tier < fastest then
							fastest, fastCount = tier, 1
						elseif tier == fastest then
							fastCount += 1
						end
					end
				elseif rivalKey then
					local theirs = round.Picks[rivalKey]
					if (mine and mine.Points or 0) > (theirs and theirs.Points or 0) then
						roundsWon += 1
					end
				end
			end
		end
	end

	-- total bar: chips + score stickers
	local total = panel.Table.Total
	local chip1, chip2 = total.Chips.Chip1, total.Chips.Chip2
	local myScore = packet.Scores[ME] or 0
	if solo then
		chip1.Text = `{correct} / {#packet.Rounds} correct`
		chip2.Visible = fastest ~= nil
		if fastest then
			chip2.Text = `{fastCount} from {seconds(ladder[fastest])}`
		end
	else
		chip1.Text = if rivalKey then `You won {roundsWon} of {#packet.Rounds}` else `{myScore} points`
		chip2.Visible = false
	end
	total.Rival.Visible = rivalKey ~= nil and not solo
	total.RivalShadow.Visible = false
	self:_setTotal(0)
	if total.Rival.Visible then
		total.Rival.Text = tostring(packet.Scores[rivalKey] or 0)
		-- the higher score gets the tilt + hard shadow
		local theirScore = packet.Scores[rivalKey] or 0
		total.You.Rotation = if myScore > theirScore then -3 else 0
		total.Rival.Rotation = if theirScore > myScore then -3 else 0
		total.YouShadow.Visible = myScore > theirScore
		total.RivalShadow.Visible = theirScore > myScore
	else
		total.You.Rotation = -2
		total.YouShadow.Visible = true
	end
	total.YouShadow.Rotation = total.You.Rotation
	total.RivalShadow.Rotation = total.Rival.Rotation

	self:_season(packet)

	-- a 1v1 or ghost game you lost: the panel is about you (see the header)
	local lost = not solo and not packet.Draw and not packet.Party and not packet.Tutorial
		and packet.Winner ~= nil and packet.Winner ~= LOCAL_PLAYER.UserId
	local mineEarly = packet.Rewards[ME] or {}
	self._lostStreak = if lost then (mineEarly.StreakLost or 0) else 0

	-- right answers this game, and your best round (the most points you took from one)
	local rightCount, bestRound, bestPoints = 0, nil, 0
	for _, round in packet.Rounds do
		local pick = round.Picks and round.Picks[ME]
		if pick and pick.Correct then
			rightCount += 1
			if (pick.Points or 0) > bestPoints then
				bestRound, bestPoints = round, pick.Points
			end
		end
	end

	-- winner card: their banner + photocard (yours on a draw, in solo or after a loss), name, title
	local winnerId = packet.Winner
	local showId = if lost then LOCAL_PLAYER.UserId else winnerId or LOCAL_PLAYER.UserId
	local name
	if packet.Solo or lost then
		name = LOCAL_PLAYER.DisplayName
	elseif packet.Draw then
		name = "It's a draw!"
	elseif winnerId == LOCAL_PLAYER.UserId then
		name = LOCAL_PLAYER.DisplayName
	else
		name = rivalName
	end
	w:FindFirstChild("Name").Text = name
	w.Ribbon.Visible = not packet.Draw
	w.Ribbon.Label.Text = if packet.Solo then "SOLO" elseif lost then "GOOD TRY!" else "WINNER"
	local shown = Players:GetPlayerByUserId(showId) -- nil if they've already left
	local _, _, bannerId, photocardId = SeasonArt.Of(shown)
	-- (BannerClip.BannerShape.Banner: only its top-right corner is round, see ./Build)
	local banner = w:FindFirstChild("Banner") or w.BannerClip.BannerShape.Banner
	SeasonArt.PaintBanner(banner, bannerId)
	SeasonArt.PaintPhotocard(w.Card, photocardId)
	local title = shown and shown:GetAttribute("Title")
	w.Title.Visible = type(title) == "string" and title ~= "" and not packet.Draw and not lost
	local lossNote = w:FindFirstChild("LossNote")
	if lossNote then
		lossNote.Visible = lost
		if lost then
			local theirs = if rivalKey then packet.Scores[rivalKey] or 0 else 0
			local best = if bestRound then `Your best: {bestRound.Name}, +{bestPoints}` else "No right answers this time"
			lossNote.Text = `Lost to {rivalName} · {packet.Scores[ME] or 0}–{theirs}\n{best}`
		end
	end
	if w.Title.Visible then
		TitleChip.Paint(w.Title, title, shown:GetAttribute("TitleTier") or "Normal", shown:GetAttribute("TitleIcon"))
	end
	w.Card.Photo.Thumbnail.Image = ""
	task.spawn(function()
		local img = GhostArt.Thumbnail(showId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size150x150)
		if img ~= "" then
			w.Card.Photo.Thumbnail.Image = img
		end
	end)

	-- what I earned: coins, XP, streak (solo: your score)
	local mine = packet.Rewards[ME] or {}
	w.Coins.Value.Text = `+{mine.Coins or 0}`
	w.Coins.Detail.Text = mine.CoinsDetail or ""
	w.XP.Value.Text = `+{mine.XP or 0}`
	local xpDetail = w.XP:FindFirstChild("Detail")
	if xpDetail then
		-- duels: what the right answers paid (DuelConstants.XP_CORRECT each)
		xpDetail.Text = if not solo and rightCount > 0 then `{rightCount} right · +{rightCount * DuelConstants.XP_CORRECT}` else ""
	end
	if solo then
		w.Streak.Label.Text = "SCORE"
		w.Streak.Value.Text = `{myScore} / {self._max}`
	elseif lost then
		-- the streak has its own row now (StreakRow); this tile says what went right
		w.Streak.Label.Text = "RIGHT"
		w.Streak.Value.Text = `{rightCount} / {#packet.Rounds}`
	else
		w.Streak.Label.Text = "STREAK"
		w.Streak.Value.Text = if (mine.Streak or 0) > 0 then `{mine.Streak} win{if mine.Streak == 1 then "" else "s"}` else "Reset"
	end
	fillLevel(w.Level, mine.XPBefore, mine.XP or 0)
	if lost and mine.XPBefore then
		local wins = nextRewardWins(mine.XPBefore + (mine.XP or 0))
		if wins then
			w.Level.Next.Text = wins
		end
	end
	local leaveLabel = w.Leave:FindFirstChild("Label")
	if leaveLabel then
		leaveLabel.Text = if lost then "BACK TO STREET" else "CONTINUE"
	end

	-- solo: rank stamp, personal best and how far the next rank is
	if solo and not packet.Tutorial then
		local max = maxScore(packet.Rounds)
		local index = #GRADES
		for i, grade in GRADES do
			if myScore >= math.ceil(grade.Share * max) then
				index = i
				break
			end
		end
		local grade = GRADES[index]
		w.Rank.Grade.Text = grade.Letter
		w.Rank.BackgroundColor3 = grade.Colour
		if index > 1 then
			local up = GRADES[index - 1]
			w.RankHint.Text = `{math.ceil(up.Share * max) - myScore} more points for {up.Letter} rank`
		else
			w.RankHint.Text = "Top rank!"
		end
		local best = w.Best
		best.Visible = mine.PrevBest ~= nil
		if mine.PrevBest ~= nil then
			best.New.Visible = mine.NewBest == true
			best.Old.Text = if not mine.NewBest then `best {mine.PrevBest}`
				elseif mine.PrevBest > 0 then `old best {mine.PrevBest}`
				else "first full run!"
		end
	end
	-- LEVEL UP: the level, and what it unlocked (a title, or a level reward to claim)
	local up = w.LevelUp
	up.Visible = mine.LevelUp ~= nil
	if mine.LevelUp then
		up.Label.Text = `LEVEL UP · LV {mine.LevelUp}`
		up.Note.Text = if mine.NewTitle then `New title: {mine.NewTitle}`
			elseif RewardsCatalog.LevelReward(mine.LevelUp) then "Reward ready in Rewards"
			else ""
	end

	-- one line in the same spot (y 478): after a duel win, the 2× Coins row if you don't own the
	-- pass (it always comes first); otherwise the like line (wins with the pass, losses, draws
	-- and solo practice; never party or tutorial)
	local wonDuel = not solo and not packet.Party and not packet.Tutorial and packet.Winner == LOCAL_PLAYER.UserId
	local hasDouble = true
	pcall(function()
		hasDouble = PlayerData.GamePasses.Has(DOUBLE.Id) == true
	end)
	local doubled = wonDuel and not hasDouble and (mine.Coins or 0) > 0 and DOUBLE.GamePassId > 0
	w.Double.Visible = doubled
	if doubled then
		w.Double.Label.Text = `+{mine.Coins} more with 2× Coins`
		w.Double.Buy.Inner.Label.Text = self._doublePrice or "…"
	end
	-- the like line: the live like goal, while a goal is left. Solo's personal best + rank hint
	-- use this spot too, so with the line up they move into the LEVEL UP slot above it (and on
	-- a solo level-up there's no room, so the line sits that one out)
	local likes = tonumber(ReplicatedStorage:GetAttribute(LikeGoalConstants.ATTRIBUTE)) or -1
	local reached = tonumber(ReplicatedStorage:GetAttribute(LikeGoalConstants.REACHED)) or 0
	local goal = LikeGoalConstants.State(reached)
	-- a 2+ streak that just ended: its row (with SAVE STREAK) takes the line's spot
	local streakRow = w:FindFirstChild("StreakRow")
	local streakLost = self._lostStreak >= 2
	if streakRow then
		streakRow.Visible = streakLost
		if streakLost then
			local saver = self._interface:GetController("SaveStreak")
			if saver then
				saver.OnSaved = self._streakSaved
			end
			local n = self._lostStreak
			local bonus
			for _, pair in DuelConstants.STREAK_MULTIPLIERS do
				if n >= pair[1] then
					bonus = pair[2]
					break
				end
			end
			streakRow.Label.Text = `Your {n}-win streak ends here`
			streakRow.Note.Text = if bonus then `Save it to keep the {bonus}× coin bonus` else "Save it and keep building"
			streakRow.Save.Visible = true
		end
	end
	-- the PACK DROP row (design board 101 B, ./BuildDropRow): this game's right answers towards
	-- a free pack ticket (Engine/GuessDrops, Earned.Drop). After Double and the streak row,
	-- before the like line
	local dropRow = w:FindFirstChild("DropRow")
	local drop = mine.Drop
	local dropped = dropRow ~= nil and drop ~= nil and not doubled and not streakLost
	if dropRow then
		dropRow.Visible = dropped
		if dropped then
			fillDropRow(dropRow, drop)
		end
	end
	local played = not packet.Party and not packet.Tutorial and not (solo and mine.LevelUp ~= nil)
	local liked = played and not doubled and not streakLost and not dropped and goal ~= nil and likes >= 0
	w.LikeLine.Visible = liked
	if liked and goal then
		fillLikeLine(w.LikeLine, likes, goal)
	end
	local raised = solo and liked
	w.Best.Position = UDim2.fromOffset(w.LikeLine.Position.X.Offset, if raised then 416 else 478)
	w.RankHint.Position = UDim2.fromOffset(w.LikeLine.Position.X.Offset, if raised then 446 else 508)

	-- your all-time record against this rival
	local record = packet.Record and packet.Record[ME]
	fillRecord(panel.Record, if solo or packet.Party or packet.Tutorial then nil else record, rivalName)

	w.Rematch.Active = true
	w.RematchNote.Visible = false
	-- who's in for a rematch: starts at 0/2 (UpdateRematch counts it up); solo has no rival
	w.Rematch.Count.Visible = not solo
	w.Rematch.Count.Value.Text = "0/2"

	self:_reveal(packet, if solo then nil else rivalKey, mine)
end

-- The Season bar under the table: your tier, the SP this duel moved (solo / party / the
-- tutorial aren't rated) and the Stars it earned: your Rewards entry's Season
-- ({ Before, After, Delta, TierUp, TierDown, Stars }, Engine/SeasonService). A duel the server
-- didn't rate (the season's Ends has passed) shows "not rated".
function Results:_season(packet)
	local bar = self._frame.Panel:FindFirstChild("Season")
	if not bar then
		return
	end
	-- seasons off: no Season bar (or its shadow); the Level card has its spot
	local w = self._frame.Panel.Winner
	w.Level.Visible = not SeasonConstants.ENABLED
	w.LevelShadow.Visible = not SeasonConstants.ENABLED
	bar.Visible = SeasonConstants.ENABLED
	local barShadow = self._frame.Panel:FindFirstChild("SeasonShadow")
	if barShadow then
		barShadow.Visible = SeasonConstants.ENABLED
	end
	if not SeasonConstants.ENABLED then
		return
	end
	local mine = packet.Rewards and packet.Rewards[tostring(LOCAL_PLAYER.UserId)]
	local season = packet.Season or (mine and mine.Season)
	local rated = season ~= nil and season.After ~= nil
	local unrated = packet.Solo == true or packet.Party ~= nil or packet.Tutorial == true or packet.Ghost == true or not rated
	local current = LOCAL_PLAYER:GetAttribute("SeasonSP") or 0
	local after = if rated then season.After else current
	local before = if rated then season.Before else after
	local info = SeasonConstants.TierOf(after)
	SeasonArt.PaintChip(bar.Tier, info)
	bar.Delta.Visible = not unrated
	bar.Bar.Visible = not unrated
	bar.Range.Visible = not unrated
	bar.Note.Visible = unrated
	bar.Note.Text = if packet.Tutorial then "Practice round · not rated"
		elseif packet.Solo then "Solo practice doesn't change SP"
		elseif packet.Ghost then "Ghost games don't change SP"
		elseif packet.Party ~= nil then "Party matches don't change SP"
		else "Season over · SP isn't moving"
	local delta = after - before
	bar.Delta.Text = if delta < 0 then `−{-delta} SP` else `+{delta} SP`
	bar.Bar.Fill.Size = UDim2.fromScale(info.Progress, 1)
	bar.Range.Text = if info.Next then `{after} / {info.Next}` else `{after} SP`
	local won = packet.Winner == LOCAL_PLAYER.UserId
	local stars = if season and season.Stars ~= nil then season.Stars
		elseif packet.Tutorial then 0
		elseif packet.Solo then SeasonConstants.SOLO_STARS
		else 10 + (if won then 10 else 0)
	bar.Stars.Text = `+{stars}`
	bar.Stars.Visible = stars > 0
	local promoted = season ~= nil and season.TierUp == true
	bar.Promoted.Visible = promoted
	bar.Promoted.Text = `★ PROMOTED · {info.Label}`
	if promoted then
		Juice.Pop(bar.Promoted, 0.25)
	end

	-- a rated Ranked Duel (boards 135f / 135g): the rank card takes the Level card's spot instead
	-- of the Season bar; _reveal plays it once the right column is in
	local card = w:FindFirstChild("RankCard")
	local ranked = card ~= nil and rated and not unrated
	if card then
		card.Visible = ranked
		w.RankCardShadow.Visible = ranked
		-- the Season bar sits on the panel, outside the right column, so it showed before the
		-- column animated in, and on casual / ghost / solo games too. With the rank card built it
		-- never shows: ranked games get the rank card, everything else the Level card (both in
		-- the column, so they come in with it).
		bar.Visible = false
		if barShadow then
			barShadow.Visible = false
		end
		w.Level.Visible = not ranked
		w.LevelShadow.Visible = not ranked
	end
	self._rank = nil
	if ranked then
		local outcome = if packet.Draw then "Draw" elseif packet.Winner == LOCAL_PLAYER.UserId then "Win" else "Loss"
		local base = if outcome == "Win" then SeasonConstants.SP.WIN elseif outcome == "Loss" then -SeasonConstants.SP.LOSS else 0
		self._rank = {
			Before = before,
			After = after,
			Opts = { Mode = "DUEL RANK", Breakdown = RankResult.Breakdown(outcome, base, delta, season.Gap) },
		}
		RankResult.Paint(card, before, after, self._rank.Opts)
	end
end

-- Solo and duels share the frame; this moves the columns / buttons between the two layouts.
function Results:_layout(solo: boolean, tutorial: boolean, ranked: boolean)
	local panel = self._frame.Panel
	local header = panel.Table.Header
	panel.TitleTag.BackgroundColor3 = if solo then TITLE_TAG.Solo else TITLE_TAG.Duel
	header.ColYou.Text = if solo then "GUESSED AT" else "YOU"
	header.ColYou.Position = UDim2.fromOffset(if solo then 330 else 478, 0)
	header.ColYou.Size = UDim2.fromOffset(if solo then 150 else 70, 20)
	header.ColYou.TextXAlignment = if solo then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	header.ColRival.Text = if solo then "POINTS" else "RIVAL"
	header.ColRival.Position = UDim2.fromOffset(if solo then 476 else 550, 0)
	for i = 1, 7 do
		local row = panel.Table.Rows:FindFirstChild("Round" .. i)
		if row then
			row.Clip.Visible = solo
			row.You.Position = UDim2.fromOffset(if solo then 487 else 489, 13) -- solo: points under POINTS
			row.Rival.Position = UDim2.fromOffset(561, 13)
			row.Title.Size = UDim2.fromOffset(if solo then 280 else 424, 20)
			row.Artist.Size = UDim2.fromOffset(if solo then 280 else 424, 18)
		end
	end

	local total = panel.Table.Total
	local spot = if solo then STICKER.Solo else STICKER.You
	local width = spot.Width or 60
	total.You.Size = UDim2.fromOffset(width, 38)
	total.You.Position = UDim2.fromOffset(spot.X, 33)
	total.You.BackgroundColor3 = spot.Colour
	total.YouShadow.Size = total.You.Size
	total.YouShadow.Position = UDim2.fromOffset(spot.X + 3, 36)
	total.Rival.Position = UDim2.fromOffset(STICKER.Rival.X, 33)
	total.RivalShadow.Position = UDim2.fromOffset(STICKER.Rival.X + 3, 36)

	local w = panel.Winner
	local extras = solo and not tutorial
	w.Rank.Visible = extras
	w.RankShadow.Visible = extras
	w.RankHint.Visible = extras
	w.Best.Visible = false -- Show() turns it on once it knows the best
	w.Rematch.Label.Visible = not solo
	w.Rematch.SoloLabel.Visible = solo
	-- the button row (centre-anchored, Build.button): duel CONTINUE · REMATCH; Ranked Duel
	-- CONTINUE · SEARCH AGAIN · REMATCH; solo CONTINUE · FIND RIVAL · PLAY AGAIN
	ranked = ranked and not solo
	local row = if solo
		then { Leave = { 20, 140 }, FindRival = { 170, 141 }, Rematch = { 321, 150 } }
		elseif ranked then { Leave = { 20, 140 }, SearchAgain = { 170, 141 }, Rematch = { 321, 150 } }
		else { Leave = { 20, 220 }, Rematch = { 251, 220 } }
	w.FindRival.Visible = solo
	w.FindRivalShadow.Visible = solo
	local again = w:FindFirstChild("SearchAgain")
	if again then
		again.Visible = ranked
		w.SearchAgainShadow.Visible = ranked
	elseif ranked then
		row.SearchAgain = nil
	end
	for name, spot in row do
		local b, sh = w[name], w[name .. "Shadow"]
		local x, width = spot[1], spot[2]
		b.Size = UDim2.fromOffset(width, 52)
		b.Position = UDim2.fromOffset(x + width / 2, 590)
		sh.Size = b.Size
		sh.Position = b.Position + UDim2.fromOffset(4, 4)
	end
end

-- The You sticker in the total bar ("30 / 48" in solo, so the max reads at a glance)
function Results:_setTotal(score: number)
	local label = self._frame.Panel.Table.Total.You
	if self._solo and self._max then
		label.Text = `{score}<font size="13" color="#5C566B"> / {self._max}</font>`
	else
		label.Text = tostring(score)
	end
end

-- Rows come in one at a time with the totals counting up, then the winner card pops in.
function Results:_reveal(packet, rivalKey: string?, mine)
	if self._revealThread then
		pcall(task.cancel, self._revealThread)
	end
	local panel = self._frame.Panel
	local rows = panel.Table.Rows
	local total = panel.Table.Total
	local w = panel.Winner
	local record = panel.Record

	-- start state: rows and the winner card hidden, totals at 0
	local shown = {}
	for i = 1, 7 do
		local row = rows:FindFirstChild("Round" .. i)
		if row and row.Visible then
			if row:GetAttribute("BaseX") == nil then
				row:SetAttribute("BaseX", row.Position.X.Offset)
			end
			scaleOf(row).Scale = 0
			row.Position = UDim2.new(row.Position.X.Scale, row:GetAttribute("BaseX") + ROW_SLIDE, row.Position.Y.Scale, row.Position.Y.Offset)
			table.insert(shown, { Row = row, Round = packet.Rounds[i] })
		end
	end
	self:_setTotal(0)
	if rivalKey then
		total.Rival.Text = "0"
	end
	scaleOf(w).Scale = 0
	scaleOf(record).Scale = if record.Visible then 0 else 1

	self._revealThread = task.spawn(function()
		task.wait(REVEAL_DELAY)
		local you, rival = 0, 0
		for n, entry in shown do
			local row = entry.Row
			TweenService:Create(scaleOf(row), POP, { Scale = 1 }):Play()
			TweenService:Create(row, POP, {
				Position = UDim2.new(row.Position.X.Scale, row:GetAttribute("BaseX"), row.Position.Y.Scale, row.Position.Y.Offset),
			}):Play()
			Sounds.Play("SpinTick", { Pitch = 0.9 + n * 0.07 })

			local picks = entry.Round and entry.Round.Picks or {}
			you += picks[ME] and picks[ME].Points or 0
			rival += rivalKey and picks[rivalKey] and picks[rivalKey].Points or 0
			self:_setTotal(you)
			if rivalKey then
				total.Rival.Text = tostring(rival)
			end
			task.wait(ROW_GAP)
		end

		-- final totals (includes the first-correct bonus), with a punch
		self:_setTotal(packet.Scores[ME] or 0)
		if rivalKey then
			total.Rival.Text = tostring(packet.Scores[rivalKey] or 0)
		end
		local totalScale = scaleOf(total)
		totalScale.Scale = 1.08
		TweenService:Create(totalScale, POP, { Scale = 1 }):Play()
		Sounds.Play("SpinLand")
		task.wait(0.3)
		-- then your record against them
		if record.Visible then
			TweenService:Create(scaleOf(record), POP, { Scale = 1 }):Play()
		end
		task.wait(0.2)

		-- winner card
		TweenService:Create(scaleOf(w), TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		-- Ranked Duel: the rank card's beats (SP count, bar, division change; board 135e)
		local rank = self._rank
		if rank and w:FindFirstChild("RankCard") then
			local token = {}
			self._rankToken = token
			task.delay(0.5, function()
				if self._rankToken == token and self.State ~= "Inactive" then
					RankResult.Play(w.RankCard, rank.Before, rank.After, {
						Mode = rank.Opts.Mode,
						Breakdown = rank.Opts.Breakdown,
						Alive = function()
							return self._rankToken == token and self.State ~= "Inactive"
						end,
					})
				end
			end)
		end
		if packet.Solo or packet.Winner == LOCAL_PLAYER.UserId then
			Sounds.Play("Win")
		elseif packet.Draw then
			Sounds.Play("SpinLand")
		else
			Sounds.Play("Lose")
		end
		if (mine.Coins or 0) > 0 then
			task.delay(0.9, Sounds.Play, "Coins")
		end
		if mine.Perfect then
			task.delay(1.5, Sounds.Play, "Perfect")
		end
		if mine.LevelUp then
			task.delay(if mine.Perfect then 2.6 else 2.0, Sounds.Play, "LevelUp")
		end
		-- the Rematch button pops in with its own sound, after the coins / perfect beats
		task.delay(if mine.Perfect then 2.1 else 1.5, function()
			if self.State ~= "Inactive" and w.Rematch.Visible then
				Juice.Pop(w.Rematch, 0.2)
				-- duel: the Rematch pop; solo: Play again's own bounce
				-- then the next game counts down, unless a Save Streak offer is up
				if (mine.StreakLost or 0) < 2 and self._answered then
					self:_startAuto()
				end
			end
		end)

		-- lost a streak: offer to save it
		if (mine.StreakLost or 0) >= 2 then
			local saver = self._interface:GetController("SaveStreak")
			if saver then
				task.wait(1.2)
				saver:Show(mine.StreakLost)
			end
		end
		self._revealThread = nil
	end)
end

-- [[ Auto next ]]

function Results:_startAuto()
	self:_stopAuto()
	local w = self._frame.Panel.Winner
	if self.State == "Inactive" or not (w.Rematch.Visible and w.Rematch.Active) then
		return
	end
	local token = {}
	self._auto = token
	self._autoNote = true
	local label = if self._solo or self._ghost then "Next game" else "Rematch"
	local fill = w.Rematch:FindFirstChild("AutoFill") :: Frame?
	if fill then
		fill.Size = UDim2.fromScale(0, 1)
		fill.Visible = true
		self._autoTween = TweenService:Create(fill, TweenInfo.new(AUTO_NEXT, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
		self._autoTween:Play()
	end
	self._autoInput = UserInputService.InputBegan:Connect(function(input)
		if STOP_INPUTS[input.UserInputType] then
			self:_stopAuto() -- (tapping REMATCH itself stops it too, then Activated runs the rematch)
		end
	end)
	task.spawn(function()
		for left = AUTO_NEXT, 1, -1 do
			if self._auto ~= token then
				return
			end
			if self._autoNote then
				w.RematchNote.Visible = true
				w.RematchNote.Text = `{label} in {left}… · tap to stay`
			end
			task.wait(1)
		end
		if self._auto == token and self.State ~= "Inactive" and w.Rematch.Active then
			self:_stopAuto()
			self._rematch()
		end
	end)
end

function Results:_stopAuto()
	self._auto = nil
	if self._autoInput then
		self._autoInput:Disconnect()
		self._autoInput = nil
	end
	if self._autoTween then
		self._autoTween:Cancel()
		self._autoTween = nil
	end
	local w = self._frame and self._frame.Panel.Winner
	local fill = w and w.Rematch:FindFirstChild("AutoFill")
	if fill then
		fill.Visible = false
	end
	if self._autoNote and w then
		w.RematchNote.Visible = false
	end
	self._autoNote = false
end

function Results:UpdateRematch(wants)
	self._autoNote = false -- the rival's state takes the note (the bar keeps counting)
	local note = self._frame.Panel.Winner.RematchNote
	local mine, theirs = false, false
	for _, id in wants do
		if id == LOCAL_PLAYER.UserId then
			mine = true
		elseif id == self._rivalId then
			theirs = true
		end
	end
	-- the button's chip counts who's in: 0/2, 1/2, 2/2
	local asked = (if mine then 1 else 0) + (if theirs then 1 else 0)
	local count = self._frame.Panel.Winner.Rematch.Count
	count.Visible = not self._solo
	count.Value.Text = `{asked}/2`
	if theirs and not mine then
		note.Visible = true
		note.Text = "Your rival wants a rematch!"
	elseif mine and not theirs then
		note.Visible = true
		note.Text = "Waiting for your rival…"
	end
end

function Results:Activate(packet, info)
	if packet then
		self:Show(packet, info)
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	self._frame.Visible = true
	-- controller: Y Rematch / Play again, B Leave (Modules/UI/PadBinds)
	local w = self._frame.Panel.Winner
	self._unpad = PadBinds.Bind("Results", {
		{ Key = Enum.KeyCode.ButtonY, Chip = w.Rematch, When = function()
			return w.Rematch.Visible and w.Rematch.Active
		end, Run = self._rematch },
		{ Key = Enum.KeyCode.ButtonB, Chip = w.Leave, When = function()
			return w.Leave.Visible
		end, Run = self._leave },
	})
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
	end)
end

function Results:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	self:_stopAuto()
	if self._unpad then
		self._unpad()
		self._unpad = nil
	end
	if self._rematchRequested then
		DuelRemote:Fire({ Action = "CancelRematch" })
		self._rematchRequested = false
	end
	if self._revealThread then
		pcall(task.cancel, self._revealThread)
		self._revealThread = nil
	end
	-- after a real duel (not solo or the tutorial), once ever: ask them to favourite the game
	local askFavourite = self._wasDuel and not self._staying
	self._wasDuel = false
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self.State = "Inactive"
		if askFavourite then
			FavoritePrompt.Try()
		end
	end)
end

function Results:Destroy()
	self._janitor:Destroy()
end

return Results
