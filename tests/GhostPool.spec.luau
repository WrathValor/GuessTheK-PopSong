--| GhostPool.spec
-- Which recordings the ghost rival can replay (Engine/GhostPool.Usable) and the made-up ghost
-- used when nothing recorded fits (GhostPool.Synthetic). Nothing here touches a DataStore.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local JestGlobals = require(ServerStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local SongLibrary = require(ReplicatedStorage.Modules.Library.Songs)
local GhostPool = require(ServerScriptService.Engine.GhostPool)

local ROUNDS = DuelConstants.ROUNDS

-- a recording of a full game on real songs from the library
local function recording(): any
	local rounds = {}
	for i = 1, ROUNDS do
		rounds[i] = { Id = SongLibrary.All[i].Id, Tier = 2, Ok = true, Time = 3 }
	end
	return { V = 1, U = 42, T = 0, L = 8, SP = 0, S = 30, W = "Win", R = rounds }
end

describe("Usable", function()
	it("takes a full game on songs still in the library", function()
		expect(GhostPool.Usable(recording())).toBe(true)
	end)

	it("skips a game with a song that's gone", function()
		local r = recording()
		r.R[3].Id = "Not A Song - Nobody"
		expect(GhostPool.Usable(r)).toBe(false)
	end)

	it("skips a short game, another format or junk", function()
		local short = recording()
		table.remove(short.R)
		expect(GhostPool.Usable(short)).toBe(false)
		local v2 = recording()
		v2.V = 2
		expect(GhostPool.Usable(v2)).toBe(false)
		expect(GhostPool.Usable(nil)).toBe(false)
		expect(GhostPool.Usable("ghost")).toBe(false)
	end)
end)

describe("Synthetic", function()
	it("makes a usable full game at the asked level", function()
		for _, level in { 1, 7, 15, 30, 80 } do
			local r = GhostPool.Synthetic(level)
			expect(GhostPool.Usable(r)).toBe(true)
			expect(r.L).toBe(level)
			expect(r.Synthetic).toBe(true)
			expect(r.U).toBe(0) -- never anyone's own recording
		end
	end)

	it("answers on a real tier, after hearing it, with a different song when wrong", function()
		local tiers = DuelConstants.TIERS[DuelConstants.DEFAULT_MODE]
		for _ = 1, 20 do
			for _, round in GhostPool.Synthetic(10).R do
				expect(round.Tier >= 1 and round.Tier <= #tiers).toBe(true)
				if round.Time then
					expect(round.Time >= tiers[round.Tier]).toBe(true)
				end
				if not round.Ok and round.Pick then
					expect(round.Pick).never.toBe(round.Id)
				end
			end
		end
	end)
end)

describe("Score", function()
	it("counts right answers on their tiers, the first bonus, and the ENCORE twice", function()
		local r = recording() -- 7 right on tier 2
		local tier2 = DuelConstants.TIER_POINTS[2] + DuelConstants.FIRST_CORRECT_BONUS
		local expected = tier2 * (ROUNDS - 1) + tier2 * DuelConstants.FINAL_ROUND_MULTIPLIER
		expect(GhostPool.Score(r)).toBe(expected)
	end)

	it("gives nothing for a miss or no answer", function()
		local r = recording()
		for _, round in r.R do
			round.Ok = false
		end
		r.R[1].Time = nil
		expect(GhostPool.Score(r)).toBe(0)
	end)
end)

describe("Form", function()
	it("keeps the last few scores, newest first, and the run", function()
		local form = ""
		form = GhostPool.PushForm(form, 12, "Lose")
		form = GhostPool.PushForm(form, 0, "Lose")
		expect(form).toBe("0,12|-2")
		for _ = 1, DuelConstants.GHOST_FORM_GAMES do
			form = GhostPool.PushForm(form, 30, "Win")
		end
		local scores, run = GhostPool.ReadForm(form)
		expect(#scores).toBe(DuelConstants.GHOST_FORM_GAMES)
		expect(scores[1]).toBe(30)
		expect(run).toBe(DuelConstants.GHOST_FORM_GAMES)
		expect(select(2, GhostPool.ReadForm(GhostPool.PushForm(form, 9, "Draw")))).toBe(0)
	end)

	it("reads junk as no form", function()
		local scores, run = GhostPool.ReadForm("nonsense")
		expect(#scores).toBe(0)
		expect(run).toBe(0)
	end)
end)

describe("Target", function()
	local veteran = DuelConstants.GHOST_EASY_GAMES + 10

	it("aims at the recent average", function()
		expect(GhostPool.Target("10,20,30|1", veteran)).toBe(20)
	end)

	it("starts new players at GHOST_TARGET_NEW, eased", function()
		local expected = math.floor(DuelConstants.GHOST_TARGET_NEW * DuelConstants.GHOST_EASY_SCALE + 0.5)
		expect(GhostPool.Target("", 0)).toBe(math.max(DuelConstants.GHOST_TARGET_MIN, expected))
	end)

	it("steps down after a losing run and up after a winning one", function()
		local even = GhostPool.Target("20,20,20|0", veteran)
		expect(GhostPool.Target("20,20,20|-2", veteran)).toBeLessThan(even)
		expect(GhostPool.Target("20,20,20|2", veteran)).toBeGreaterThan(even)
	end)

	it("never goes under GHOST_TARGET_MIN", function()
		expect(GhostPool.Target("0,0,0|-5", 0)).toBe(DuelConstants.GHOST_TARGET_MIN)
	end)
end)

describe("Synthetic with a target", function()
	it("lands near the target on average", function()
		local sum, n = 0, 200
		for _ = 1, n do
			sum += GhostPool.Score(GhostPool.Synthetic(8, 12))
		end
		local avg = sum / n
		expect(avg).toBeGreaterThan(8)
		expect(avg).toBeLessThan(16)
	end)
end)
