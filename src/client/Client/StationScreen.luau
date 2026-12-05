--| StationScreen
-- The big screen behind the spawn (design board "102c · Station screen · your next step"):
-- "Station_Screen" (built by ./StationScreenBuild) pointed at the station's BillboardScreen,
-- turning every SLIDE_SECONDS through the slides that apply to THIS player, in order:
--   Packs      you have packs to open (free packs ready, pack tickets, gen packs, event packs)
--   Join       you haven't claimed the group reward (Claim wording once you're in); its
--              middle card shows the real Group Exclusive stage with your avatar on it
--   Like       the like goal (always on, so the screen is never empty)
--   Favourite  you haven't favourited the game
--   Friday     new songs every Friday
-- Each slide sets the Kicker and the gradient. The generated "컴백 D-DAY" placeholder on the
-- part is switched off on this client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AvatarEditorService = game:GetService("AvatarEditorService")

local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local RewardsCatalog = require(ReplicatedStorage.Constants.RewardsCatalog)
local LikeGoalConstants = require(ReplicatedStorage.Constants.LikeGoalConstants)
local Currencies = require(ReplicatedStorage.Constants.Currencies)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local CosmeticView = require(ReplicatedStorage.Modules.UI.CosmeticView)

local LOCAL_PLAYER = Players.LocalPlayer
local GROUP = RewardsCatalog.GROUP
local SLIDE_SECONDS = 8
local SCREEN_PATH = { "Map", "SeoulStreet", "Generated", "Buildings", "W0_Station", "Signage", "BillboardScreen" }

local C = Color3.fromHex
local function sheen(a: string, b: string, c: string): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, C(a)), ColorSequenceKeypoint.new(0.5, C(b)), ColorSequenceKeypoint.new(1, C(c)) })
end

local StationScreen = {}

local function get(path, default: any): any
	local ok, v = pcall(path.Get)
	return if ok and v ~= nil then v else default
end

local function commas(n: number): string
	return ShopCatalog.Format(n)
end

-- every pack you could open right now (the same count as the HUD's OPEN PACK)
local function openable(): number
	local ok, free = pcall(Albums.FreePacks, get(PlayerData.Inventory.FreePacks, 0), get(PlayerData.Inventory.FreePackAt, 0), os.time(), Upgrades.Levels(PlayerData))
	local n = (if ok then free else 0) + Currencies.Count(LOCAL_PLAYER, "Tickets") + Currencies.Count(LOCAL_PLAYER, "GenPacks")
	if ReplicatedStorage:GetAttribute("LiveEvent") then
		n += Currencies.Count(LOCAL_PLAYER, "EventPacks")
	end
	return n
end

local function claimed(): boolean
	local ok, v = pcall(PlayerData.Rewards.Claimed.Has, GROUP.ClaimedKey)
	return ok and v == true
end

function StationScreen.Start()
	task.spawn(function()
		local part: Instance? = workspace
		for _, name in SCREEN_PATH do
			part = part and part:WaitForChild(name, 30)
		end
		local gui = LOCAL_PLAYER:WaitForChild("PlayerGui"):WaitForChild("Station_Screen", 30) :: SurfaceGui?
		if not part or not gui then
			warn("[StationScreen] station screen or Station_Screen gui not found")
			return
		end
		local placeholder = part:FindFirstChildOfClass("SurfaceGui")
		if placeholder then
			placeholder.Enabled = false
		end
		gui.Adornee = part :: BasePart
		local sign = gui.Sign
		-- the real group stage on the Join slide (a 3D view only draws from PlayerGui, where this is)
		pcall(CosmeticView.Show, sign.SlideJoin.Stage.Face.Art, "Stage", GROUP.Stage)
		local inGroup, favourited = false, false

		local SLIDES = {
			{
				Frame = "SlidePacks",
				Kicker = "FOR YOU",
				Sheen = sheen("FFB800", "FF8A3D", "FF3D9A"),
				Has = function()
					return openable() > 0
				end,
				Fill = function(s)
					local n = openable()
					s.Big.Text = if n == 1 then "YOU'VE GOT\nA PACK" else `YOU'VE GOT\n{n} PACKS`
					s.Sticker.Face.Count.Text = `×{n}`
				end,
			},
			{
				Frame = "SlideJoin",
				Kicker = "FREE REWARDS",
				Sheen = sheen("2FD3FF", "18B8C9", "3BE3A0"),
				Has = function()
					return not claimed()
				end,
				Fill = function(s)
					s.Big.Text = if inGroup then "CLAIM YOUR REWARDS" else "JOIN THE GROUP"
					s.Cta.Text = if inGroup then "CLAIM AT THE FAN CLUB" else "JOIN · CLAIM"
				end,
			},
			{
				Frame = "SlideLike",
				Kicker = "LIKE THE GAME",
				Sheen = sheen("FF6FB5", "FF3D9A", "FF8A3D"),
				Has = function()
					return true
				end,
				Fill = function(s)
					local likes = tonumber(ReplicatedStorage:GetAttribute(LikeGoalConstants.ATTRIBUTE)) or -1
					local reached = tonumber(ReplicatedStorage:GetAttribute(LikeGoalConstants.REACHED)) or 0
					local nextGoal, lastHit = LikeGoalConstants.State(reached)
					local shown = nextGoal or lastHit or LikeGoalConstants.GOALS[1]
					s.Count.Text = if likes < 0 then "…" else commas(likes)
					s.Of.Text = if nextGoal then `of {commas(nextGoal.Likes)} likes` else "every goal hit!"
					local share = if likes < 0 then 0 elseif nextGoal then math.clamp(likes / nextGoal.Likes, 0, 1) else 1
					s.Bar.Fill.Size = UDim2.fromScale(share, 1)
					s.Bar.Fill.Visible = share > 0
					s.Bar.Left.Text = if likes < 0 then "" elseif nextGoal then `{commas(nextGoal.Likes - likes)} to go` else "GOAL HIT!"
					local face = s.Reward.Face
					face.Big.Text = shown.Text
					local first = nil
					for _, id in { "GenPacks", "Tickets", "Upgrades", "Coins" } do
						if shown.Reward and shown.Reward[id] then
							first = id
							break
						end
					end
					local currency = first and (Currencies :: any)[first]
					face.Icon.Image = if shown.Icon then shown.Icon elseif currency and currency.Icon then currency.Icon else ""
				end,
			},
			{
				Frame = "SlideFavourite",
				Kicker = "DON'T LOSE US",
				Sheen = sheen("8B6CFF", "5B3CE0", "2F7DFF"),
				Has = function()
					return not favourited
				end,
			},
			{
				Frame = "SlideFriday",
				Kicker = "EVERY FRIDAY",
				Sheen = sheen("B9A6FF", "C24BFF", "FF6FB5"),
				Has = function()
					return true
				end,
			},
		}

		local index = 0
		local function show(i: number)
			index = i
			local spec = SLIDES[i]
			for n, other in SLIDES do
				sign[other.Frame].Visible = n == i
			end
			sign.Kicker.Text = spec.Kicker
			sign.Sheen.Color = spec.Sheen
			if spec.Fill then
				spec.Fill(sign[spec.Frame])
			end
		end
		local function nextSlide()
			for step = 1, #SLIDES do
				local i = (index + step - 1) % #SLIDES + 1
				if SLIDES[i].Has() then
					show(i)
					return
				end
			end
		end

		-- the facts that drop slides out
		task.spawn(function()
			local ok, member = pcall(LOCAL_PLAYER.IsInGroup, LOCAL_PLAYER, GROUP.GroupId)
			inGroup = ok and member == true
		end)
		local function checkFavourite()
			local ok, fav = pcall(AvatarEditorService.GetFavoriteAsync, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset)
			favourited = ok and fav == true
		end
		task.spawn(checkFavourite)
		AvatarEditorService.PromptSetFavoriteCompleted:Connect(function()
			task.wait(0.5)
			checkFavourite()
		end)

		-- the slide on screen keeps its numbers fresh
		local function refresh()
			local spec = SLIDES[index]
			if spec and spec.Fill then
				spec.Fill(sign[spec.Frame])
			end
		end
		ReplicatedStorage:GetAttributeChangedSignal(LikeGoalConstants.ATTRIBUTE):Connect(refresh)
		LOCAL_PLAYER:GetAttributeChangedSignal(Currencies.GenPacks.Attribute):Connect(refresh)

		nextSlide()
		while gui.Parent do
			task.wait(SLIDE_SECONDS)
			nextSlide()
		end
	end)
end

return StationScreen
