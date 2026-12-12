--| RankResult
-- The ranked rank card on a results screen (design boards "135c–g · Ranked results"): your
-- rank's emblem (old → new when the division changed), a status tag (PROMOTED / DOWN A DIVISION /
-- HOLDING), the tier ("Idol I"), the SP chip, "1,017 → 1,045 SP", how far the next division is,
-- the rank bar with the gained / lost piece, and the breakdown line ("Win +24 · rival ranked
-- higher +4 = +28"). Ranked Duel (ResultsController, Duel SP) and Ranked Encore
-- (EncoreController, Encore SP) share it.
--   RankResult.Build(parent, name, pos, size)   -- Studio, Edit mode: makes the instances
--   RankResult.Play(card, before, after, opts)  -- runtime: the intro beats (board 135e), returns
--                                                  its length in seconds
--   RankResult.Paint(card, before, after, opts) -- runtime: the end state at once (skip)
-- opts: { Mode = "DUEL RANK", Breakdown = rich text?, Alive = () -> boolean? }
-- Card: Old (emblem image), Arrow, New (emblem image + UIScale "Pop"), Mode, Status, Delta,
--   Tier, SP, ToGo, Bar (Fill, Gain, Loss, Flash), Breakdown.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)
local Sounds = require(ReplicatedStorage.Modules.Sounds)

local C = Color3.fromHex
local INK = C("1E1B2E")
local WHITE = C("FFFFFF")
local CREAM = C("FBF7F0")
local SAND = C("EFE7D4")
local YELLOW = C("FFE07A")
local MINT = C("A7E9B8")
local PALE_LILAC = C("DCD3FF")
local LOSS = C("FFC2CF")
local MUTED = C("5E5772")
local GOOD = C("2E8A4A")
local BAD = C("C2362C")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)

local STATUS = {
	Up = { Text = "PROMOTED", Colour = YELLOW },
	Down = { Text = "DOWN A DIVISION", Colour = PALE_LILAC },
	Hold = { Text = "HOLDING", Colour = WHITE },
}

local RankResult = {}

-- [[ Build (Studio) ]]

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function corner(p: Instance, r: number | UDim)
	new("UICorner", { CornerRadius = if typeof(r) == "UDim" then r else UDim.new(0, r :: number) }, p)
end

local function stroke(p: Instance, t: number)
	new("UIStroke", { Color = INK, Thickness = t, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local l = new("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		TextColor3 = INK,
		FontFace = BODY,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	for k, v in props do
		(l :: any)[k] = v
	end
	return l
end

-- size: at least 400 × 124. The emblems take the left 152 px, the words the rest.
function RankResult.Build(parent: Instance, name: string, pos: Vector2, size: Vector2): Frame
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local oldShadow = parent:FindFirstChild(name .. "Shadow")
	if oldShadow then
		oldShadow:Destroy()
	end
	local sh = new("Frame", { Name = name .. "Shadow", Position = UDim2.fromOffset(pos.X + 5, pos.Y + 5), Size = UDim2.fromOffset(size.X, size.Y), BackgroundColor3 = INK, BorderSizePixel = 0, Visible = false }, parent)
	corner(sh, 16)
	local card = new("Frame", { Name = name, Position = UDim2.fromOffset(pos.X, pos.Y), Size = UDim2.fromOffset(size.X, size.Y), BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false }, parent)
	corner(card, 16)
	stroke(card, 4)

	local H = size.Y
	local oldE = new("ImageLabel", { Name = "Old", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(32, H / 2), Size = UDim2.fromOffset(44, 44), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "", ImageTransparency = 0.35 }, card)
	new("UIScale", { Name = "Pop" }, oldE)
	text(card, "Arrow", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(64, H / 2), Size = UDim2.fromOffset(16, 24), FontFace = HEAD, TextSize = 20, Text = "›", TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.None })
	local newE = new("ImageLabel", { Name = "New", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(112, H / 2), Size = UDim2.fromOffset(84, 84), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Image = "", ZIndex = 2 }, card)
	new("UIScale", { Name = "Pop" }, newE)

	local X = 164
	local W = size.X - X - 14
	text(card, "Mode", { Position = UDim2.fromOffset(X, 10), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), TextSize = 11, TextColor3 = MUTED, Text = "DUEL RANK", TextTruncate = Enum.TextTruncate.None })
	local status = text(card, "Status", {
		Position = UDim2.fromOffset(X + 84, 9),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		BackgroundTransparency = 0,
		BackgroundColor3 = YELLOW,
		FontFace = HEAD,
		TextSize = 11,
		Text = "PROMOTED",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		Visible = false,
	})
	corner(status, 7)
	stroke(status, 2)
	new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }, status)
	new("UIScale", { Name = "Pop" }, status)
	local delta = text(card, "Delta", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromOffset(size.X - 12, 8),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
		Rotation = 4,
		BackgroundTransparency = 0,
		BackgroundColor3 = MINT,
		FontFace = HEAD,
		TextSize = 15,
		Text = "+0 SP",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.None,
		ZIndex = 3,
	})
	corner(delta, 9)
	stroke(delta, 3)
	new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }, delta)
	new("UIScale", { Name = "Pop" }, delta)

	text(card, "Tier", { Position = UDim2.fromOffset(X, 28), Size = UDim2.fromOffset(W - 90, 30), FontFace = HEAD, TextSize = 24, Text = "Idol I" })
	text(card, "SP", { Position = UDim2.fromOffset(X, 60), Size = UDim2.fromOffset(W * 0.5, 16), TextSize = 13, Text = "1,017 → 1,045 SP" })
	text(card, "ToGo", { Position = UDim2.fromOffset(X + W * 0.5, 60), Size = UDim2.fromOffset(W * 0.5, 16), TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "155 SP to STAR III" })
	-- a CanvasGroup, so the fill and the gained / lost pieces are cut to the bar's round ends
	-- (ClipsDescendants only clips to the square box)
	local bar = new("CanvasGroup", { Name = "Bar", Position = UDim2.fromOffset(X, 80), Size = UDim2.fromOffset(W, 16), BackgroundColor3 = SAND, BorderSizePixel = 0 }, card)
	corner(bar, 8)
	stroke(bar, 3)
	local fill = new("Frame", { Name = "Fill", Size = UDim2.fromScale(0.4, 1), BackgroundColor3 = C("FF9EC4"), BorderSizePixel = 0, ZIndex = 1 }, bar)
	corner(fill, 8)
	new("Frame", { Name = "Gain", Position = UDim2.fromScale(0.4, 0), Size = UDim2.fromScale(0.1, 1), BackgroundColor3 = MINT, BorderSizePixel = 0, ZIndex = 2 }, bar)
	new("Frame", { Name = "Loss", Position = UDim2.fromScale(0.4, 0), Size = UDim2.fromScale(0, 1), BackgroundColor3 = LOSS, BorderSizePixel = 0, ZIndex = 2 }, bar)
	new("Frame", { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3 }, bar)
	text(card, "Breakdown", { Position = UDim2.fromOffset(X, 100), Size = UDim2.fromOffset(W, 16), TextSize = 12, TextColor3 = C("3D3752"), RichText = true, Text = "Win <b>+24</b> · rival ranked higher <b>+4</b> = <b>+28 SP</b>" })
	return card
end

-- [[ Runtime ]]

local function comma(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return if n < 0 then "-" .. out else out
end

local function signed(n: number): string
	return if n < 0 then `−{-n}` else `+{n}`
end

local function emblemOf(info): string
	return (info.Tier.Emblems and info.Tier.Emblems[info.Division]) or info.Tier.Emblem or ""
end

local function nameOf(info): string
	return if info.Division ~= "" then `{info.Tier.Name} {info.Division}` else info.Tier.Name
end

-- "Win <b>+24</b> · rival ranked higher <b>+4</b> = <b>+28 SP</b>": base is what the result is
-- worth on its own (SeasonConstants.SP / ENCORE_SP), gap > 0 when the rival(s) had more SP.
function RankResult.Breakdown(label: string, base: number, delta: number, gap: number?): string
	local adjust = delta - base
	if adjust == 0 then
		return `{label} <b>{signed(base)} SP</b>`
	end
	local why = if gap and gap > 0 and adjust > 0 then "rival ranked higher"
		elseif gap and gap > 0 and adjust < 0 then "rival ranked higher"
		elseif gap and gap < 0 and adjust < 0 then "rival ranked lower"
		elseif gap and gap < 0 and adjust > 0 then "rival ranked lower"
		else "adjusted"
	return `{label} <b>{signed(base)}</b> · {why} <b>{signed(adjust)}</b> = <b>{signed(delta)} SP</b>`
end

local function state(before: number, after: number)
	local from, to = SeasonConstants.TierOf(before), SeasonConstants.TierOf(after)
	local kind = if from.Label == to.Label then (if after < before then "Hold" else nil)
		elseif after > before then "Up"
		else "Down"
	return from, to, kind
end

local function setStatus(card, kind: string?)
	card.Status.Visible = kind ~= nil
	if kind then
		card.Status.Text = STATUS[kind].Text
		card.Status.BackgroundColor3 = STATUS[kind].Colour
	end
end

local function setEmblems(card, from, to, changed: boolean)
	card.Old.Visible = changed
	card.Arrow.Visible = changed
	card.Old.Image = emblemOf(from)
	card.New.Image = emblemOf(to)
	card.New.ImageTransparency = 0
	card.Old.Pop.Scale = 1
	card.New.Pop.Scale = 1
	-- one emblem: it sits in the middle of the emblem column
	card.New.Position = UDim2.new(0, if changed then 112 else 80, 0.5, 0)
end

local function setBar(card, fillTo: number, colour: Color3)
	local bar = card.Bar
	bar.Fill.BackgroundColor3 = colour
	-- the gained piece is mint; on a mint tier (Trainee) it would vanish into the fill, so yellow
	bar.Gain.BackgroundColor3 = if colour == MINT then YELLOW else MINT
	bar.Fill.Size = UDim2.fromScale(fillTo, 1)
	bar.Gain.Size = UDim2.fromScale(0, 1)
	bar.Loss.Size = UDim2.fromScale(0, 1)
	bar.Flash.BackgroundTransparency = 1
end

-- the end state, all at once
function RankResult.Paint(card, before: number, after: number, opts: any?)
	opts = opts or {}
	local from, to, kind = state(before, after)
	local d = after - before
	card.Mode.Text = opts.Mode or "DUEL RANK"
	setStatus(card, kind)
	setEmblems(card, from, to, kind == "Up" or kind == "Down")
	card.Tier.Text = nameOf(to)
	card.Delta.Text = `{signed(d)} SP`
	card.Delta.BackgroundColor3 = if d < 0 then LOSS else MINT
	card.Delta.Visible = true
	card.SP.Text = `{comma(before)} → {comma(after)} SP`
	card.ToGo.Text = if kind == "Down" and to.Next then `{comma(to.Next - after)} SP back to {nameOf(from)}`
		elseif to.Next then `{comma(to.Next - after)} SP to {to.NextLabel}`
		else "Top of the ladder"
	setBar(card, to.Progress, to.Tier.Colour)
	-- what moved, on the bar: the gain in mint ending at you, or the loss in pink after you
	if kind == nil and d > 0 then
		local start = math.clamp((before - to.Floor) / math.max(1, (to.Next or after) - to.Floor), 0, 1)
		card.Bar.Fill.Size = UDim2.fromScale(start, 1)
		card.Bar.Gain.Position = UDim2.fromScale(start, 0)
		card.Bar.Gain.Size = UDim2.fromScale(to.Progress - start, 1)
	elseif d < 0 then
		local was = if kind == "Down" then 1 else math.clamp((before - to.Floor) / math.max(1, (to.Next or before) - to.Floor), 0, 1)
		card.Bar.Loss.Position = UDim2.fromScale(to.Progress, 0)
		card.Bar.Loss.Size = UDim2.fromScale(was - to.Progress, 1)
	elseif kind == "Up" then
		card.Bar.Gain.Position = UDim2.fromScale(0, 0)
		card.Bar.Gain.Size = UDim2.fromScale(to.Progress, 1)
		card.Bar.Fill.Size = UDim2.fromScale(0, 1)
	end
	card.Breakdown.Text = opts.Breakdown or ""
	card.Breakdown.TextTransparency = 0
end

local function tween(obj: Instance, t: number, goal: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), goal)
	tw:Play()
	return tw
end

local function pop(scale: UIScale, from: number)
	scale.Scale = from
	tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
end

-- The intro beats (board 135e, steps 3–5): the SP chip pops and counts, the SP line counts,
-- the bar moves; crossing a division the bar fills (or drains), flashes, and the emblems swap
-- with the PROMOTED / DOWN A DIVISION stamp. Returns how long it runs.
function RankResult.Play(card, before: number, after: number, opts: any?): number
	opts = opts or {}
	local alive = opts.Alive or function()
		return true
	end
	local from, to, kind = state(before, after)
	local d = after - before
	local crossing = kind == "Up" or kind == "Down"

	-- start: the old division, nothing moved yet
	RankResult.Paint(card, before, after, opts)
	setStatus(card, nil)
	setEmblems(card, from, from, false)
	card.Tier.Text = nameOf(from)
	card.SP.Text = `{comma(before)} SP`
	card.Delta.Visible = false
	card.Breakdown.TextTransparency = 1
	local startFill = math.clamp((before - from.Floor) / math.max(1, (from.Next or before) - from.Floor), 0, 1)
	setBar(card, startFill, from.Tier.Colour)

	task.spawn(function()
		-- the SP chip and the count (0.0–0.8 s)
		card.Delta.Visible = true
		pop(card.Delta.Pop, 1.4)
		Sounds.Play("SpinLand", { Pitch = if d < 0 then 0.85 else 1.1 })
		local steps = math.clamp(math.abs(d), 1, 16)
		for i = 1, steps do
			if not alive() then
				return
			end
			local now = before + math.floor(d * i / steps + 0.5)
			card.SP.Text = `{comma(before)} → {comma(now)} SP`
			if i % 2 == 0 then
				Sounds.Play("SpinTick", { Pitch = (if d < 0 then 1.0 else 1.1) + i * 0.02, Volume = 0.25 })
			end
			task.wait(0.8 / steps)
		end
		if not alive() then
			return
		end

		-- the bar (0.8–1.6 s)
		local bar = card.Bar
		if not crossing then
			if d >= 0 then
				bar.Gain.Position = UDim2.fromScale(startFill, 0)
				bar.Gain.Size = UDim2.fromScale(0, 1)
				tween(bar.Gain, 0.6, { Size = UDim2.fromScale(to.Progress - startFill, 1) })
			else
				bar.Loss.Position = UDim2.fromScale(to.Progress, 0)
				bar.Loss.Size = UDim2.fromScale(startFill - to.Progress, 1)
				tween(bar.Fill, 0.6, { Size = UDim2.fromScale(to.Progress, 1) })
				setStatus(card, kind)
				pop(card.Status.Pop, 1.3)
			end
			task.wait(0.7)
		elseif kind == "Up" then
			-- fill this division to the end, flash, empty into the next
			bar.Gain.Position = UDim2.fromScale(startFill, 0)
			bar.Gain.Size = UDim2.fromScale(0, 1)
			tween(bar.Gain, 0.5, { Size = UDim2.fromScale(1 - startFill, 1) })
			task.wait(0.55)
			bar.Flash.BackgroundTransparency = 0
			tween(bar.Flash, 0.35, { BackgroundTransparency = 1 })
			task.wait(0.15)
			if not alive() then
				return
			end
			setBar(card, 0, to.Tier.Colour)
			bar.Gain.Position = UDim2.fromScale(0, 0)
			tween(bar.Gain, 0.4, { Size = UDim2.fromScale(to.Progress, 1) })
			-- the emblems swap (1.6–2.4 s)
			setEmblems(card, from, to, true)
			pop(card.Old.Pop, 1.25)
			card.New.Pop.Scale = 0
			tween(card.New.Pop, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
			card.Tier.Text = nameOf(to)
			task.wait(0.25)
			setStatus(card, kind)
			pop(card.Status.Pop, 1.6)
			Sounds.Play("LevelUp")
			task.wait(0.4)
		else
			-- drain this division, then the lower one comes in full and drains to you; soft
			bar.Loss.Position = UDim2.fromScale(0, 0)
			bar.Loss.Size = UDim2.fromScale(startFill, 1)
			tween(bar.Fill, 0.45, { Size = UDim2.fromScale(0, 1) })
			task.wait(0.5)
			if not alive() then
				return
			end
			setBar(card, 1, to.Tier.Colour)
			bar.Loss.Position = UDim2.fromScale(to.Progress, 0)
			bar.Loss.Size = UDim2.fromScale(1 - to.Progress, 1)
			tween(bar.Fill, 0.45, { Size = UDim2.fromScale(to.Progress, 1) })
			-- the old emblem greys and sinks to the side, the new one slides in
			setEmblems(card, from, to, true)
			card.Old.ImageTransparency = 0
			tween(card.Old, 0.4, { ImageTransparency = 0.35 })
			card.New.ImageTransparency = 1
			card.New.Pop.Scale = 0.7
			tween(card.New, 0.35, { ImageTransparency = 0 })
			tween(card.New.Pop, 0.35, { Scale = 1 })
			card.Tier.Text = nameOf(to)
			task.wait(0.3)
			setStatus(card, kind)
			pop(card.Status.Pop, 1.2)
			Sounds.Play("Unpin")
			task.wait(0.4)
		end
		if not alive() then
			return
		end
		-- the breakdown line last
		tween(card.Breakdown, 0.3, { TextTransparency = 0 })
	end)
	return if crossing then 2.6 else 1.8
end

return RankResult
