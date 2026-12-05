--| Leaderboards
-- The two signs at Map.Landmarks.Leaderboards (design board "Leaderboards v2 · one big board
-- with tabs + Join the Group"): Board1 the big leaderboard (32×20 studs, 1280 × 800) and Board2
-- Join the Group (16×20, 640 × 800). The signs are SurfaceGui instances in StarterGui
-- ("Leaderboard_Main" / "Leaderboard_JoinTheGroup", built once by ./Build); this script points
-- each at its part (its "Board" attribute) and fills it in. They live in PlayerGui so the
-- buttons work and each player sees their own tab, row and Join state.
-- The big board has a tab per PlayerData board (Most Wins, Most Answers, Top Streaks,
-- Perfect Games, Top Fans, Top Collectors). Top Collectors (design board "69") ranks collection
-- points, and its podium shows each player's flex card (their rarest pinned photocard, from
-- Engine/CollectorService's "CollectorCards" on ReplicatedStorage) with their headshot on it;
-- its rows get the card's rarity chip. It flips to the next one every FLIP seconds until you tap a tab,
-- and starts again once you've left it alone for IDLE seconds; the sign and its frame part
-- (tinted on this client only) take the open board's colours. The pinned YOU row is your
-- place in the board's kept top 100 (Scribe keeps 100 per board), "100+" below that, "—"
-- with nothing on it yet. Data comes from Scribe (PlayerData Leaderboards).
-- Join button: Join the group (Roblox prompt) → Claim rewards → Claimed ✓ (RewardsService
-- checks everything again).
-- VIP Pass owners wear ★ VIP on their row (the "VIP" chip on each row and podium card, built in
-- Studio): Engine/VIPService puts the top rows' VIPs on ReplicatedStorage ("VIPOnBoards").
-- The like goal ("Leaderboard_LikeGoal", Board3, left of the big board): the game's likes toward
-- the next goal (Constants/LikeGoalConstants, counted by Engine/LikeGoalService) and what
-- everyone got for the last goal hit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GroupService = game:GetService("GroupService")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local AnalyticsClient = require(ReplicatedStorage.Modules.AnalyticsClient)
local Levels = require(ReplicatedStorage.Modules.Levels)
local CosmeticView = require(ReplicatedStorage.Modules.UI.CosmeticView)
local Photocard = require(ReplicatedStorage.Modules.UI.Photocard)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local HttpService = game:GetService("HttpService")
local LikeGoalConstants = require(ReplicatedStorage.Constants.LikeGoalConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)

local RewardsRemote = Bridgenet.ReferenceBridge("RewardsRemote")
local VIP_ATTRIBUTE = "VIPOnBoards"
local LOCAL_PLAYER = Players.LocalPlayer

local C = Color3.fromHex
local INK = C("1E1B2E")
local WHITE = C("FFFFFF")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local GREY = C("EDE4D4")
local MINE = C("FFF1B8") -- your own row

local KEPT = 100 -- entries Scribe keeps per board (PlayerData Leaderboards Limit)
local FLIP = 10 -- seconds between boards while nobody's tapped a tab
local IDLE = 30 -- seconds after your last tap before it flips again
local TAB_OFF = C("FFFFFF")
local LIST_TINT = 0.22 -- the list panel: the board's colour, a shade darker (not cream)
local STICKER = C("FFE600") -- the vibrant boards' yellow (taglines, active tab)

local Leaderboards = {}

-- How each board looks and shows its numbers, in tab order (Build.TABS). Face / Frame are
-- the sign's and the frame part's colours, Sub the header line (every board is all time),
-- Unit follows the podium values, Format turns a score into text, Local is your
-- own value for when you're past the top 100 on a lifetime board.
local function own(path): () -> number?
	return function()
		return path.Get()
	end
end
local BOARDS = {
	MostWins = { Face = C("7A5CFF"), Frame = C("2FD3FF"), SubColour = STICKER, Sub = "MOST WINS · ALL TIME", Unit = "wins", Local = own(PlayerData.Statistics.Wins) },
	MostAnswers = { Face = C("2F7DFF"), Frame = C("3BE3A0"), SubColour = STICKER, Sub = "MOST CORRECT ANSWERS · ALL TIME", Unit = "right", Local = own(PlayerData.Statistics.CorrectAnswers) },
	TopStreaks = { Face = C("FF3D9A"), Frame = C("FF8A3D"), SubColour = STICKER, Sub = "BEST WIN STREAK · ALL TIME", Unit = "streak", Local = own(PlayerData.Statistics.HighestStreak) },
	PerfectGames = { Face = C("FF8A3D"), Frame = STICKER, SubColour = STICKER, Sub = "7–0 WINS · ALL TIME", Unit = "perfect", Local = own(PlayerData.Statistics.PerfectGames) },
	TopFans = {
		Face = C("C24BFF"), -- full-strength neons (PlazaBoardsV3); pale ones wash out under the bloom
		Frame = C("FF6FB5"),
		SubColour = STICKER,
		Sub = "HIGHEST LEVEL · ALL TIME",
		Format = function(xp: number): string
			return `Lv {Levels.FromXP(xp)}`
		end,
		Local = own(PlayerData.Player.XP),
	},
}
BOARDS.TopCollectors = {
	Face = C("18B8C9"),
	Frame = C("3BE3A0"),
	SubColour = STICKER,
	Sub = "COLLECTION POINTS · ALL TIME",
	Unit = "pts",
	Format = function(points: number): string
		return (tostring(math.floor(points)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
	end,
	Local = own(PlayerData.Statistics.CollectionPoints),
	Flex = true, -- the podium shows each player's flex card (Engine/CollectorService)
}
local ORDER = { "MostWins", "MostAnswers", "TopStreaks", "PerfectGames", "TopFans", "TopCollectors" }
local FLEX_ATTRIBUTE = "CollectorCards"
local RARITY_CHIP = { -- a row's best card (the board's flex chip)
	oneofone = { "1 OF 1", C("B9A6FF") },
	polaroid = { "POLAROID", WHITE },
	fansign = { "FANSIGN", C("FF9EC4") },
	luckydraw = { "LUCKY DRAW", YELLOW },
	store = { "STORE", C("A7E9B8") },
	selca = { "SELCA", C("FFD2E5") },
	standard = { "STANDARD", C("F3EEE0") },
}

local function headshot(userId: number): string
	return `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
end

-- ------------------------------ The big board ------------------------------ --

local function bindMain(gui: SurfaceGui, framePart: BasePart?)
	local sign = gui.Sign
	local podium, list, you = sign.Podium, sign.List, sign.You
	you.PlayerName.Text = LOCAL_PLAYER.DisplayName
	local current = ORDER[1]
	local lastTap = -math.huge

	local function format(spec, score: number): string
		return if spec.Format then spec.Format(score) else tostring(score)
	end

	local function fillYou(spec, all: { any })
		local mine = nil
		for _, e in all do
			if e.UserId == LOCAL_PLAYER.UserId and type(e.Score) == "number" and e.Score > 0 then
				mine = e
				break
			end
		end
		if mine then
			you.Rank.Text = `#{mine.Rank}`
			you.Value.Text = format(spec, mine.Score)
			return
		end
		local ok, value = pcall(function()
			return if spec.Local then spec.Local() else nil
		end)
		value = if ok and type(value) == "number" then value else nil
		-- not on the kept list: past the top 100 (when it's full), else not on the board yet
		you.Rank.Text = if #all >= KEPT and (value == nil or value > 0) then `{KEPT}+` else "—"
		you.Value.Text = if value then format(spec, value) else ""
	end

	local function fill()
		local spec = BOARDS[current]
		local vip = {}
		for id in string.gmatch(tostring(ReplicatedStorage:GetAttribute(VIP_ATTRIBUTE) or ""), "%d+") do
			vip[tonumber(id)] = true
		end
		local ok, entries = pcall(PlayerData.GetLeaderboard, current)
		entries = if ok and type(entries) == "table" then entries else {}
		-- Top Collectors: each top player's flex card (ReplicatedStorage, Engine/CollectorService)
		local flex = {}
		if spec.Flex then
			local okJson, map = pcall(HttpService.JSONDecode, HttpService, tostring(ReplicatedStorage:GetAttribute(FLEX_ATTRIBUTE) or "{}"))
			flex = if okJson and type(map) == "table" then map else {}
		end
		fillYou(spec, entries)
		-- nobody shows with a score of 0 (a fresh week, or a streak that never started)
		local shown = {}
		for _, e in entries do
			if type(e.Score) ~= "number" or e.Score > 0 then
				table.insert(shown, e)
			end
		end
		for place = 1, 10 do
			local e = shown[place]
			local mine = e ~= nil and e.UserId == LOCAL_PLAYER.UserId
			local value = if e then (if type(e.Score) == "number" then format(spec, e.Score) else tostring(e.Score)) else ""
			if place <= 3 then
				local face = podium["Place" .. place].Card.Face
				face.PlayerName.Text = if e then e.Name else "—"
				face.Value.Text = if e then (if spec.Unit then `{value} {spec.Unit}` else value) else ""
				face.Photo.Avatar.Image = if e then headshot(e.UserId) else ""
				face.BackgroundColor3 = if mine then MINE else WHITE
				face.VIP.Visible = e ~= nil and vip[e.UserId] == true
				-- the flex card over the avatar, their headshot on its corner
				local flexCard = face:FindFirstChild("Flex")
				if flexCard then
					local id, copies, serial = Albums.ParseFlex(e and flex[tostring(e.UserId)])
					local showFlex = spec.Flex == true and id ~= nil
					flexCard.Visible = showFlex
					face.FlexHead.Visible = showFlex
					face.Photo.Avatar.Visible = not showFlex
					if showFlex then
						Photocard.Paint(flexCard, id, copies, serial)
						face.FlexHead.Image = headshot(e.UserId)
					end
				end
			else
				local r = list["Row" .. place]
				r.PlayerName.Text = if e then e.Name else "—"
				r.Value.Text = value
				r.BackgroundColor3 = if mine then MINE else WHITE
				r.VIP.Visible = e ~= nil and vip[e.UserId] == true
				-- Top Collectors: the best card's rarity, left of the VIP chip
				local chip = r:FindFirstChild("Rarity")
				local room = 0
				if chip then
					local id = spec.Flex and e and Albums.ParseFlex(flex[tostring(e.UserId)])
					local card = id and Albums.Card(id)
					local look = card and RARITY_CHIP[card.Rarity.Key]
					chip.Visible = look ~= nil
					if look then
						chip.Text = look[1]
						chip.BackgroundColor3 = look[2]
						chip.Position = UDim2.new(1, if r.VIP.Visible then -224 else -144, 0.5, 0)
						room = 130
					end
				end
				-- leave the chips their room (they sit just left of the value)
				r.PlayerName.Size = UDim2.new(1, (if r.VIP.Visible then -272 else -192) - room, 1, 0)
				r.PlayerName.TextTruncate = Enum.TextTruncate.AtEnd
			end
		end
	end

	-- the open board's colours, its header line and which tab is up
	local function paint()
		local spec = BOARDS[current]
		sign.BackgroundColor3 = spec.Face
		sign.List.BackgroundColor3 = spec.Face:Lerp(INK, LIST_TINT)
		if framePart then
			framePart.Color = spec.Frame -- this client only
		end
		sign.Header.Sub.TextColor3 = spec.SubColour
		sign.Header.Sub.Text = spec.Sub
		for _, name in ORDER do
			local tab = sign.Tabs[name]
			local on = name == current
			tab.BackgroundColor3 = if on then BOARDS[name].Frame else TAB_OFF
			tab.Position = UDim2.new(tab.Position.X, UDim.new(0, if on then 13 else 16)) -- (keeps X whatever its form)
			sign.Tabs[name .. "Shadow"].Visible = on
		end
	end

	local function show(name: string)
		current = name
		paint()
		fill()
	end

	for _, name in ORDER do
		sign.Tabs[name].Activated:Connect(function()
			lastTap = os.clock()
			if name ~= current then
				show(name)
			end
		end)
	end
	show(current)
	pcall(function()
		PlayerData.OnLeaderboard:Connect(function(boardName)
			if boardName == current then
				fill()
			end
		end)
	end)
	-- the VIP list came in or changed (Engine/VIPService)
	ReplicatedStorage:GetAttributeChangedSignal(VIP_ATTRIBUTE):Connect(fill)
	ReplicatedStorage:GetAttributeChangedSignal(FLEX_ATTRIBUTE):Connect(function()
		if BOARDS[current].Flex then
			fill()
		end
	end)
	-- flip through the boards (unless you're reading one), keep the countdown and the
	-- replicated cache fresh (it can land before OnLeaderboard is hooked)
	task.spawn(function()
		local sinceFlip = 0
		while gui.Parent do
			task.wait(1)
			sinceFlip += 1
			if sinceFlip >= FLIP then
				sinceFlip = 0
				if os.clock() - lastTap >= IDLE then
					show(ORDER[(table.find(ORDER, current) or 0) % #ORDER + 1])
				else
					paint()
					fill()
				end
			end
		end
	end)
end

-- ------------------------------ Join the Group ----------------------------- --

local JOIN_STATES = {
	Join = { Note = "Join Wrath's UGC to unlock all three", Label = "JOIN THE GROUP", Bg = MINT, Text = INK, Shadow = true },
	Claim = { Note = "You're in! Your rewards are waiting", Label = "CLAIM REWARDS", Bg = YELLOW, Text = INK, Shadow = true },
	Claimed = { Note = "Thanks for joining Wrath's UGC", Label = "CLAIMED ✓", Bg = GREY, Text = C("6B647A"), Shadow = false },
}

local function bindJoin(gui: SurfaceGui)
	local face = gui.Sign
	-- the real group stage with your avatar on it, like the shop cards; the drawn shapes in
	-- the art only show until the model has loaded
	CosmeticView.Show(face.Stage.Art, "Stage", RewardsCatalog.GROUP.Stage)

	local note, button, shadow = face.Note, face.Button, face.ButtonShadow
	local inGroup = false
	local busy = false
	local function claimed(): boolean
		local ok, v = pcall(PlayerData.Rewards.Claimed.Has, RewardsCatalog.GROUP.ClaimedKey)
		return ok and v == true
	end
	local function state(): string
		return if claimed() then "Claimed" elseif inGroup then "Claim" else "Join"
	end
	local function paint()
		local s = JOIN_STATES[state()]
		note.Text = s.Note
		button.Text = if busy then "…" else s.Label
		button.BackgroundColor3 = s.Bg
		button.TextColor3 = s.Text
		shadow.Visible = s.Shadow
		button.Active = state() ~= "Claimed"
	end

	button.Activated:Connect(function()
		if busy then
			return
		end
		local now = state()
		if now == "Claim" then
			RewardsRemote:Fire({ Action = "ClaimGroup" })
		elseif now == "Join" then
			busy = true
			paint()
			task.spawn(function()
				local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, RewardsCatalog.GROUP.GroupId)
				AnalyticsClient.Event("GroupJoinPrompt", 1, if not ok then "Error"
					elseif status == Enum.GroupMembershipStatus.Joined then "Joined"
					elseif status == Enum.GroupMembershipStatus.AlreadyMember then "AlreadyMember"
					elseif status == Enum.GroupMembershipStatus.JoinRequestPending then "Pending"
					else "Cancelled")
				busy = false
				if ok and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember) then
					inGroup = true
					RewardsRemote:Fire({ Action = "ClaimGroup" }) -- straight to the reward
				end
				paint()
			end)
		end
	end)
	pcall(function()
		PlayerData.Rewards.Claimed.Observe(paint)
	end)
	task.spawn(function()
		local ok, member = pcall(LOCAL_PLAYER.IsInGroup, LOCAL_PLAYER, RewardsCatalog.GROUP.GroupId)
		inGroup = ok and member == true
		paint()
	end)
	paint()
end

-- ---------------------------------- Start ---------------------------------- --

-- Points a sign at its part (its "Board" attribute). Returns the part, or nil when the map
-- has no such part yet, and the sign stays off.
local function attach(gui: SurfaceGui, folder: Instance): BasePart?
	local part = folder:WaitForChild(gui:GetAttribute("Board") or "", 10)
	if not part or not part:IsA("BasePart") then
		gui.Enabled = false
		return nil
	end
	-- the placeholder text on the part itself goes (the sign is drawn here)
	for _, g in part:GetChildren() do
		if g:IsA("SurfaceGui") then
			g.Enabled = false
		end
	end
	gui.Adornee = part
	gui.Enabled = true
	return part
end

-- the like goal (Constants/LikeGoalConstants): the count from ReplicatedStorage's "Likes"
-- attribute (-1 until the server's first read), toward the first goal not hit yet
-- ("LikeGoalsReached" says how many are; they stay hit if likes drop)
local function commas(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

local function bindLike(gui: SurfaceGui)
	local face = gui.Sign
	local function paint()
		local likes = tonumber(ReplicatedStorage:GetAttribute(LikeGoalConstants.ATTRIBUTE)) or -1
		local reached = tonumber(ReplicatedStorage:GetAttribute(LikeGoalConstants.REACHED)) or 0
		local nextGoal, lastHit = LikeGoalConstants.State(reached)
		local shown = nextGoal or lastHit or LikeGoalConstants.GOALS[1]
		face.Count.Text = if likes < 0 then "…" else commas(likes)
		face.Of.Text = if nextGoal then `of {commas(nextGoal.Likes)} likes` else "every goal hit!"
		local share = if likes < 0 then 0 elseif nextGoal then math.clamp(likes / nextGoal.Likes, 0, 1) else 1
		face.Bar.Fill.Size = UDim2.fromScale(share, 1)
		face.Bar.Fill.Visible = share > 0
		face.Bar.Left.Text = if likes < 0 then "" elseif nextGoal then `{commas(nextGoal.Likes - likes)} to go` else "GOAL HIT!"
		face.Reward.Big.Text = shown.Text
		-- the icon: the reward's first currency in Currencies order (tickets before coins…)
		local first = nil
		for _, id in { "Tickets", "Upgrades", "Coins" } do
			if shown.Reward[id] then
				first = id
				break
			end
		end
		local currency = first and (Currencies :: any)[first]
		face.Reward.Art.Icon.Image = if shown.Icon then shown.Icon elseif currency and currency.Icon then currency.Icon else ""
		face.Hit.Visible = lastHit ~= nil
		if lastHit then
			face.Hit.Text = `{commas(lastHit.Likes)} HIT! · everyone got {lastHit.Text}`
		end
	end
	ReplicatedStorage:GetAttributeChangedSignal(LikeGoalConstants.ATTRIBUTE):Connect(paint)
	ReplicatedStorage:GetAttributeChangedSignal(LikeGoalConstants.REACHED):Connect(paint)
	paint()
end

function Leaderboards.Start()
	task.spawn(function()
		local map = workspace:WaitForChild("Map", 30)
		local folder = map and map:WaitForChild("Landmarks", 30)
		folder = folder and folder:WaitForChild("Leaderboards", 30)
		if not folder then
			warn("[Leaderboards] Map.Landmarks.Leaderboards not found")
			return
		end
		local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
		local main = playerGui:WaitForChild("Leaderboard_Main", 10)
		if main and attach(main, folder) then
			local frame = folder:FindFirstChild(main:GetAttribute("Frame") or "")
			bindMain(main, if frame and frame:IsA("BasePart") then frame else nil)
		end
		local join = playerGui:WaitForChild("Leaderboard_JoinTheGroup", 10)
		if join and attach(join, folder) then
			bindJoin(join)
		end
		local like = playerGui:WaitForChild("Leaderboard_LikeGoal", 10)
		if like and attach(like, folder) then
			bindLike(like)
		end
	end)
end

return Leaderboards
