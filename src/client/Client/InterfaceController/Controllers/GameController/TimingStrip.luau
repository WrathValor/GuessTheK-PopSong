--| TimingStrip
-- The round reveal's "WHO GUESSED WHEN" strip (design canvas, board 83): the snippet ladder
-- with a small avatar mark on the tier each player guessed on, ringed green when right and red
-- when wrong, plus one line saying what that means ("Right! Ghost Rival was faster · +10 XP",
-- "Waiting for a longer clip beats a wrong guess" …). 1v1 duels and ghost games only: solo
-- practice (you vs you) and Party Stages hide it. The instances are built in Studio
-- (Game.Reveal.Timing + TimingShadow, hidden until Show); this only fills them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DuelConstants = require(ReplicatedStorage.Constants.DuelConstants)
local GhostArt = require(ReplicatedStorage.Modules.UI.GhostArt) -- the ghost rival's face

local C = Color3.fromHex
local CHIP = {
	Idle = { Bg = C("EDE4D4"), Stroke = C("CFC5B3"), Text = C("6B6577") },
	Right = { Bg = C("A7E9B8"), Stroke = C("1E1B2E"), Text = C("1E1B2E") },
	Wrong = { Bg = C("FFD2CE"), Stroke = C("1E1B2E"), Text = C("1E1B2E") },
}
local RING = { Right = C("2E8A4A"), Wrong = C("C42A1F") }

local TimingStrip = {}

local thumbs: { [number]: string } = {}
local function thumbnail(userId: number, into: ImageLabel)
	if thumbs[userId] then
		into.Image = thumbs[userId]
		return
	end
	task.spawn(function()
		local img = GhostArt.Thumbnail(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
		if img ~= "" then
			thumbs[userId] = img
			into.Image = img
		end
	end)
end

local function fmt(seconds: number): string
	return if seconds < 1 then `{seconds}s` else `{math.floor(seconds)}s`
end

-- the one line on the right of the strip
local function hint(mine, rival, rivalName: string): string
	local xp = DuelConstants.XP_CORRECT
	if mine and mine.Correct then
		if mine.First then
			return "Fastest right answer!"
		end
		return `Right! {rivalName} was faster · +{xp} XP`
	end
	if mine and mine.Picked then
		if rival and rival.Correct and (rival.Tier or 0) > (mine.Tier or 0) then
			return "Too early? Waiting for a longer clip beats a wrong guess."
		end
		return "Not this time. Not sure? Wait for a longer clip."
	end
	if rival and rival.Correct then
		return `{rivalName} got it. A guess on a longer clip still scores.`
	end
	return "Nobody got this one."
end

function TimingStrip.Hide(reveal: Instance)
	local strip = reveal:FindFirstChild("Timing")
	if strip then
		strip.Visible = false
	end
	local shadow = reveal:FindFirstChild("TimingShadow")
	if shadow then
		shadow.Visible = false
	end
end

-- tiers: this round's clip lengths (Round.Tiers); mine / rival: RoundEnd picks
-- ({ Picked?, Correct, Tier, First }); me / rival profiles give the avatars.
function TimingStrip.Show(reveal: Instance, tiers: { number }?, mine, rival, me: { UserId: number }?, rivalProfile: { UserId: number, Name: string }?)
	local strip = reveal:FindFirstChild("Timing") :: Frame?
	if not strip or not tiers then
		TimingStrip.Hide(reveal)
		return
	end
	local rivalName = if rivalProfile then rivalProfile.Name else "Rival"
	for i = 1, 5 do
		local chip = strip.Tiers:FindFirstChild("Tier" .. i) :: Frame?
		if not chip then
			continue
		end
		local length = tiers[i]
		chip.Visible = length ~= nil
		if not length then
			continue
		end
		chip.Time.Text = fmt(length)
		local here = {}
		for who, pick in { You = mine, Rival = rival } do
			local mark = chip.Marks[who]
			local on = pick ~= nil and pick.Picked ~= nil and pick.Tier == i
			mark.Visible = on
			if on then
				mark.UIStroke.Color = if pick.Correct then RING.Right else RING.Wrong
				local profile = if who == "You" then me else rivalProfile
				if profile then
					thumbnail(profile.UserId, mark.Thumbnail)
				end
				table.insert(here, pick)
			end
		end
		local look = CHIP.Idle
		for _, pick in here do
			look = if pick.Correct then CHIP.Right elseif look == CHIP.Idle then CHIP.Wrong else look
		end
		chip.BackgroundColor3 = look.Bg
		chip.UIStroke.Color = look.Stroke
		chip.Time.TextColor3 = look.Text
	end
	strip.Hint.Text = hint(mine, rival, rivalName)
	strip.Visible = true
	local shadow = reveal:FindFirstChild("TimingShadow")
	if shadow then
		shadow.Visible = true
	end
end

return TimingStrip
