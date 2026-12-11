--| Results: the PACK DROP row
-- Design board "101 · Guess drops · progress" (B): the winner column's bottom slot (y 478, shared
-- with Double, StreakRow and LikeLine) shows this game's right answers towards the next free pack
-- ticket (Engine/GuessDrops): the ones you had in lilac, this game's in pink, and the row turns
-- mint with "+1 PACK TICKET!" when it tipped over. ResultsController paints it from Earned.Drop.
-- Run once in Studio Edit mode from the command bar, then save:
--   local m = game.StarterPlayer.StarterPlayerScripts.Client.Client.InterfaceController.Controllers.ResultsController.BuildDropRow
--   local c = m:Clone(); c.Parent = m.Parent; require(c).Apply(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Results); c:Destroy()
-- Safe to run again (it rebuilds the row). Makes, in Results.Panel.Winner:
--   DropRow (hidden) › Icon (ticket, for a drop), Label ("PACK DROP" / "+1 PACK TICKET!"),
--   Pips › Pip1..Pip10, Count ("+5 · 7/10" / "next: 2/10")

local Build = {}

local C = Color3.fromHex
local INK = C("1E1B2E")
local WHITE = C("FFFFFF")
local EMPTY = C("E6E1F0")
local LILAC = C("B9A6FF")
local PINK = C("FF9EC4")
local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local TICKET = "rbxassetid://106180506046153" -- Currencies.Tickets.Icon
local PIPS = 10

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function stroke(parent: Instance, t: number)
	local s = Instance.new("UIStroke")
	s.Thickness = t
	s.Color = INK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function text(name: string, size: number, x: number, w: number, value: string, align: Enum.TextXAlignment): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.FontFace = HEAD
	t.TextSize = size
	t.TextColor3 = INK
	t.TextXAlignment = align
	t.Text = value
	t.AnchorPoint = Vector2.new(0, 0.5)
	t.Position = UDim2.new(0, x, 0.5, 0)
	t.Size = UDim2.fromOffset(w, 20)
	return t
end

function Build.Apply(results: Frame)
	local winner = results:FindFirstChild("Panel") and results.Panel:FindFirstChild("Winner")
	assert(winner, "BuildDropRow: Results.Panel.Winner missing")
	local like = winner:FindFirstChild("LikeLine") :: GuiObject?
	local old = winner:FindFirstChild("DropRow")
	if old then
		old:Destroy()
	end

	local row = Instance.new("Frame")
	row.Name = "DropRow"
	row.Visible = false
	row.BorderSizePixel = 0
	row.BackgroundColor3 = WHITE
	row.Position = if like then like.Position else UDim2.fromOffset(20, 478)
	row.Size = UDim2.fromOffset(451, 48)
	row.ZIndex = if like then like.ZIndex else 1
	corner(row, 12)
	stroke(row, 3)

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = TICKET
	icon.ScaleType = Enum.ScaleType.Fit
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 12, 0.5, 0)
	icon.Size = UDim2.fromOffset(28, 28)
	icon.Visible = false
	icon.Parent = row

	text("Label", 14, 12, 104, "PACK DROP", Enum.TextXAlignment.Left).Parent = row

	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BackgroundTransparency = 1
	pips.AnchorPoint = Vector2.new(0, 0.5)
	pips.Position = UDim2.new(0, 124, 0.5, 0)
	pips.Size = UDim2.fromOffset(167, 16)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 3)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = pips
	for i = 1, PIPS do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.LayoutOrder = i
		pip.BorderSizePixel = 0
		pip.BackgroundColor3 = if i <= 2 then LILAC elseif i <= 7 then PINK else EMPTY
		pip.Size = UDim2.fromOffset(14, 16)
		corner(pip, 3)
		stroke(pip, 2)
		pip.Parent = pips
	end
	pips.Parent = row

	text("Count", 13, 300, 139, "+5 · 7/10", Enum.TextXAlignment.Right).Parent = row

	row.Parent = winner
	return row
end

return Build
