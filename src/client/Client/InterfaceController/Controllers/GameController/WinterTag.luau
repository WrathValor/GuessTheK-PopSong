--| WinterTag
-- The WINTER ROUND chip under the scoreboard (where a themed practice's PackTag sits; the two never show together) (design board 87 "XmasRound"): one round of a live
-- Song duel plays a Christmas song for double points, and the first right answer also earns
-- Snowflakes. The server marks it on the Round packet (Winter = { Snowflakes }).
-- Build(gameFrame) runs once in Studio (Edit mode); Set() shows or hides it.

local C = Color3.fromHex
local INK = C("1E1B2E")
local BLUE = C("9ED8F5")
local CREAM = C("FAF6E9")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local WinterTag = {}

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function stroke(parent: Instance, t: number)
	local s = Instance.new("UIStroke")
	s.Color = INK
	s.Thickness = t
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

function WinterTag.Build(gameFrame: Instance)
	local old = gameFrame:FindFirstChild("WinterTag")
	if old then
		old:Destroy()
	end
	local panel = gameFrame.Scoreboard.Panel
	-- a hard ink shadow, the chip on top of it
	local root = Instance.new("Frame")
	root.Name = "WinterTag"
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.fromOffset(panel.Position.X.Offset + panel.Size.X.Offset / 2, panel.Position.Y.Offset + panel.Size.Y.Offset + 14)
	root.Size = UDim2.fromOffset(380, 34)
	root.BackgroundColor3 = INK
	root.Visible = false
	root.ZIndex = 3
	corner(root, 12)

	local chip = Instance.new("Frame")
	chip.Name = "Chip"
	chip.Position = UDim2.fromOffset(-3, -3)
	chip.Size = UDim2.fromScale(1, 1)
	chip.BackgroundColor3 = BLUE
	chip.ZIndex = 4
	corner(chip, 12)
	stroke(chip, 3)
	chip.Parent = root

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = chip

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 1
	title.AutomaticSize = Enum.AutomaticSize.X
	title.Size = UDim2.fromOffset(0, 26)
	title.BackgroundTransparency = 1
	title.FontFace = HEAD
	title.TextSize = 16
	title.TextColor3 = INK
	title.Text = "❄ WINTER ROUND"
	title.ZIndex = 5
	title.Parent = chip

	local times = Instance.new("TextLabel")
	times.Name = "Times"
	times.LayoutOrder = 2
	times.Size = UDim2.fromOffset(34, 22)
	times.BackgroundColor3 = CREAM
	times.FontFace = HEAD
	times.TextSize = 13
	times.TextColor3 = INK
	times.Text = "×2"
	times.ZIndex = 5
	corner(times, 7)
	stroke(times, 2)
	times.Parent = chip

	local flakes = Instance.new("TextLabel")
	flakes.Name = "Flakes"
	flakes.LayoutOrder = 3
	flakes.AutomaticSize = Enum.AutomaticSize.X
	flakes.Size = UDim2.fromOffset(0, 26)
	flakes.BackgroundTransparency = 1
	flakes.FontFace = BODY
	flakes.TextSize = 14
	flakes.TextColor3 = INK
	flakes.Text = "first right +30 Snowflakes"
	flakes.ZIndex = 5
	flakes.Parent = chip

	local scale = Instance.new("UIScale")
	scale.Name = "Pop"
	scale.Parent = root

	root.Parent = gameFrame
	return root
end

-- info = packet.Winter ({ Snowflakes = n }) or nil
function WinterTag.Set(gameFrame: Instance, info)
	local root = gameFrame:FindFirstChild("WinterTag")
	if not root then
		return
	end
	root.Visible = info ~= nil
	if not info then
		return
	end
	root.Chip.Flakes.Text = `first right +{info.Snowflakes or 0} Snowflakes`
	-- the chip is as wide as its words (+ padding): on phones text renders wider than on PC
	task.defer(function()
		local list = root.Chip:FindFirstChildOfClass("UIListLayout")
		if list and root.AbsoluteSize.X > 0 then
			local perPx = root.Size.X.Offset / root.AbsoluteSize.X
			local need = math.ceil(list.AbsoluteContentSize.X * perPx) + 32
			root.Size = UDim2.fromOffset(math.max(need, 300), root.Size.Y.Offset)
		end
	end)
	local pop = root:FindFirstChild("Pop")
	if pop then
		pop.Scale = 0.6
		game:GetService("TweenService")
			:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end
end

return WinterTag
