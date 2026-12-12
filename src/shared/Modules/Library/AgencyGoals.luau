--| AgencyGoals
-- The agency's goal chain (design doc "Agency Mode — Simple (BitLife-style)", "Direction and the
-- first hour"; boards 129l (the banner), 129m (goal progress) and 129n (the goals screen)). One
-- goal is always active: the CHAPTERS run in order, and so do their steps. Agency.Goal counts the
-- steps done across all chapters. Engine/AgencyWeek.Goals ticks it on the server and pays each
-- step's Budget; AgencyController reads the same checks for the banner, the goals screen and Jae.
--   CHAPTERS      { Key, Title (the banner), Name (the goals screen), Reward (the banner's right),
--                 Summary (a locked chapter's line), Steps = { { Key, Label (goals screen), Chip
--                 (banner; "{have}/{need}" filled in), Reward (its chip), Budget?, Card? (a
--                 choice card dealt as the reward), Soon? (no way to do it yet) } } }
--   UNLOCKS       what opens when (129n's timeline): { When, What }
--   Current(done) the chapter index, step index, chapter and step after `done` steps; nil when
--                 every step is done
--   Counts(state, key)   (have, need) for a step
--   Met(state, key)      whether a step's condition holds now
-- `state` is built by each side from the agency: { Roster (idols signed), Placed (idols in a
-- room), Ready (idols at debut level), Group (a group has debuted), Peak (peak Fans), Rooms
-- (rooms unlocked) }

local AgencyGoals = {}

export type State = { Roster: number, Placed: number, Ready: number, Group: boolean, Peak: number, Rooms: number }

local function step(t)
	return table.freeze(t)
end

AgencyGoals.CHAPTERS = table.freeze({
	table.freeze({
		Key = "Debut", Title = "DEBUT YOUR FIRST GROUP", Name = "DEBUT", Reward = "+2,000 budget · Debut card",
		Summary = "Sign 3 trainees · Put them in a room · Train them to debut · Debut",
		Steps = table.freeze({
			step({ Key = "Sign", Label = "Sign 3 trainees", Chip = "Sign 3 trainees", Reward = "+500", Budget = 500 }),
			step({ Key = "Room", Label = "Put them in a room", Chip = "Put them in a room", Reward = "free coach" }),
			step({ Key = "Ready", Label = "Train 3 trainees to debut level", Chip = "Train to debut · {have}/{need}", Reward = "+1,000", Budget = 1000 }),
			step({ Key = "Debut", Label = "Debut your first group", Chip = "Debut", Reward = "+2,000 · Debut card", Budget = 2000, Card = "DebutStage" }),
		}),
	}),
	table.freeze({
		Key = "Comeback", Title = "YOUR FIRST COMEBACK", Name = "FIRST COMEBACK", Reward = "Release planner",
		Summary = "Plan a comeback · Release a song · Win a music show",
		Steps = table.freeze({
			step({ Key = "Plan", Label = "Plan a comeback", Chip = "Plan a comeback", Reward = "", Soon = true }),
			step({ Key = "Release", Label = "Release a song", Chip = "Release a song", Reward = "", Soon = true }),
			step({ Key = "Win", Label = "Win a music show", Chip = "Win a music show", Reward = "", Soon = true }),
		}),
	}),
	table.freeze({
		Key = "Indie", Title = "GO INDIE", Name = "GO INDIE", Reward = "Indie rank",
		Summary = "Reach 10,000 Fans · Unlock a 2nd room · Survive your first scandal",
		Steps = table.freeze({
			step({ Key = "Fans10K", Label = "Reach 10,000 Fans", Chip = "10K Fans · {have}/{need}", Reward = "Indie" }),
			step({ Key = "Room2", Label = "Unlock a 2nd room", Chip = "Unlock a 2nd room", Reward = "" }),
			step({ Key = "Scandal", Label = "Survive your first scandal", Chip = "Survive a scandal", Reward = "", Soon = true }),
		}),
	}),
	table.freeze({
		Key = "Rising", Title = "RISING", Name = "RISING", Reward = "Rising rank",
		Summary = "Reach 50,000 Fans · Debut a 2nd group · Get a Platinum release",
		Steps = table.freeze({
			step({ Key = "Fans50K", Label = "Reach 50,000 Fans", Chip = "50K Fans · {have}/{need}", Reward = "Rising" }),
			step({ Key = "Group2", Label = "Debut a 2nd group", Chip = "Debut a 2nd group", Reward = "", Soon = true }),
			step({ Key = "Platinum", Label = "Get a Platinum release", Chip = "Platinum release", Reward = "", Soon = true }),
		}),
	}),
})

AgencyGoals.UNLOCKS = table.freeze({
	table.freeze({ When = "Week 1", What = "Roster, Rooms, Activities" }),
	table.freeze({ When = "First payday (week 4)", What = "Money tab" }),
	table.freeze({ When = "Debut", What = "Comeback tab, Hype, Reputation, Morale, Drama cards" }),
	table.freeze({ When = "First comeback", What = "Release planner, music shows" }),
	table.freeze({ When = "Indie (10K Fans)", What = "Vocal Studio, Dorm, Photo Studio" }),
	table.freeze({ When = "Rising (50K)", What = "2nd group, Variety, Physio, PR" }),
})

function AgencyGoals.Current(done: number): (number?, number?, any, any)
	local n = 0
	for c, chapter in AgencyGoals.CHAPTERS do
		for s, st in chapter.Steps do
			n += 1
			if n > done then
				return c, s, chapter, st
			end
		end
	end
	return nil, nil, nil, nil
end

function AgencyGoals.Counts(state: State, key: string): (number, number)
	if key == "Sign" then
		return math.min(state.Roster, 3), 3
	elseif key == "Room" then
		return math.min(state.Placed, 3), 3
	elseif key == "Ready" then
		return math.min(state.Ready, 3), 3
	elseif key == "Debut" then
		return if state.Group then 1 else 0, 1
	elseif key == "Fans10K" then
		return math.min(state.Peak, 10000), 10000
	elseif key == "Room2" then
		return math.min(state.Rooms, 2), 2
	elseif key == "Fans50K" then
		return math.min(state.Peak, 50000), 50000
	end
	return 0, 1
end

function AgencyGoals.Met(state: State, key: string): boolean
	local have, need = AgencyGoals.Counts(state, key)
	return have >= need
end

return table.freeze(AgencyGoals)
