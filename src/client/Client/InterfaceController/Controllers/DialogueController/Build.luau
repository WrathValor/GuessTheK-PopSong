--| Dialogue UI builder
-- Builds Interface.Frames.Dialogue (design board "109 · NPC dialogue"): one cream box along the
-- bottom of the screen with the B name tag on its top edge (Tag: Plate + Job ribbon), the NPC's
-- portrait (a ViewportFrame: DialogueController puts a copy of the NPC in it), their line, and
-- the options on the right (Options.Template, cloned per option: a number key, label and sub
-- line, a SOON chip; a Fit UIScale the controller shrinks when there are three or more) with a
-- quiet Bye beside them.
-- Build.NpcTag(model) puts the same B tag over a street NPC's head (a BillboardGui named Tag),
-- from Constants/NpcConstants. Run once in Studio Edit (both are safe to run again), then save:
--   local m = <this module>; local c = m:Clone(); c.Parent = m.Parent
--   local b = require(c)
--   b.Build(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames)
--   b.NpcTag(workspace.Map.StreetMachines.TradeIn)
--   c:Destroy()

local C = Color3.fromHex
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local MINT = C("A7E9B8")
local LILAC = C("B9A6FF")
local YELLOW = C("FFE07A")

local HEAD = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
local BODY_BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local Build = {}

-- [[ Helpers ]]

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end
local function corner(p: Instance, r: number)
	new("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end
local function stroke(p: Instance, t: number, transparency: number?)
	new("UIStroke", { Color = INK, Thickness = t, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end
local function pad(p: Instance, l: number, r: number?, t: number?, b: number?)
	new("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingRight = UDim.new(0, r or l), PaddingTop = UDim.new(0, t or 0), PaddingBottom = UDim.new(0, b or 0) }, p)
end
local function text(parent: Instance, name: string, props: { [string]: any }): TextLabel
	local base = { Name = name, BackgroundTransparency = 1, TextColor3 = INK, FontFace = BODY, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in props do
		base[k] = v
	end
	return new("TextLabel", base, parent)
end

-- the B tag: a cream name plate (Plate, with its PlateShadow) and the job on a coloured ribbon
-- (Job) tucked under it
local function tag(parent: Instance, x: number, y: number): Frame
	local root = new("Frame", { Name = "Tag", Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(260, 64), BackgroundTransparency = 1, ZIndex = 5 }, parent)
	local nameShadow = new("Frame", { Name = "PlateShadow", Position = UDim2.fromOffset(4, 4), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), BackgroundColor3 = INK, ZIndex = 5 }, root)
	corner(nameShadow, 13)
	pad(nameShadow, 18, 18)
	text(nameShadow, "Ghost", { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), FontFace = HEAD, TextSize = 20, TextTransparency = 1, Text = "Duncan", ZIndex = 5 })
	local name = new("TextLabel", { Name = "Plate", AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 38), BackgroundColor3 = CREAM, FontFace = HEAD, TextSize = 20, TextColor3 = INK, Text = "Duncan", ZIndex = 7 }, root)
	corner(name, 13)
	stroke(name, 4)
	pad(name, 18, 18)
	local job = new("TextLabel", { Name = "Job", Position = UDim2.fromOffset(12, 33), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), BackgroundColor3 = MINT, FontFace = BODY, TextSize = 13, TextColor3 = INK, Text = "Duplicate Exchanger", Rotation = -2, ZIndex = 6 }, root)
	corner(job, 8)
	stroke(job, 3)
	pad(job, 10, 10, 2, 0)
	return root
end

-- [[ The dialogue box ]]

local BOX = { X = 140, Y = 496, W = 1000, H = 190 }

function Build.Build(frames: Instance): Frame
	local old = frames:FindFirstChild("Dialogue")
	if old then
		old:Destroy()
	end
	local root = new("Frame", { Name = "Dialogue", Size = UDim2.fromOffset(1280, 720), BackgroundTransparency = 1, Visible = false }, frames)
	local shadow = new("Frame", { Name = "BoxShadow", Position = UDim2.fromOffset(BOX.X + 8, BOX.Y + 8), Size = UDim2.fromOffset(BOX.W, BOX.H), BackgroundColor3 = INK }, root)
	corner(shadow, 22)
	local box = new("Frame", { Name = "Box", Position = UDim2.fromOffset(BOX.X, BOX.Y), Size = UDim2.fromOffset(BOX.W, BOX.H), BackgroundColor3 = CREAM }, root)
	corner(box, 22)
	stroke(box, 4)

	-- the portrait: a copy of the NPC, filled in by DialogueController
	local frame = new("Frame", { Name = "PortraitFrame", Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(130, 158), BackgroundColor3 = LILAC, ClipsDescendants = true }, box)
	corner(frame, 14)
	stroke(frame, 3)
	new("UIGradient", { Rotation = 160, Color = ColorSequence.new(C("DCD3FF"), C("FFFFFF")) }, frame)
	local view = new("ViewportFrame", { Name = "Portrait", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = C("C8C8C8"), LightColor = C("FFFFFF"), LightDirection = Vector3.new(-1, -1, -1) }, frame)
	corner(view, 14)
	new("WorldModel", { Name = "World" }, view)

	tag(root, BOX.X + 150, BOX.Y - 26)

	text(box, "Line", { Position = UDim2.fromOffset(170, 56), Size = UDim2.fromOffset(530, 88), FontFace = BODY_BOLD, TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.15, Text = "Got duplicates gathering dust? Hand me your spares and I'll swap them for something rarer." })
	text(box, "Hint", { Position = UDim2.fromOffset(170, 150), Size = UDim2.fromOffset(400, 18), FontFace = BODY_BOLD, TextSize = 12, TextTransparency = 0.55, Text = "Tap an option · or walk away" })

	-- the options (cloned from the Template per option, top down)
	local options = new("Frame", { Name = "Options", Position = UDim2.fromOffset(726, 8), Size = UDim2.fromOffset(258, 174), BackgroundTransparency = 1 }, box)
	new("UIListLayout", { Padding = UDim.new(0, 10), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, options)
	local option = new("Frame", { Name = "Template", Size = UDim2.fromOffset(254, 58), BackgroundTransparency = 1, Visible = false }, options)
	new("UIScale", { Name = "Fit" }, option)
	local oShadow = new("Frame", { Name = "Shadow", Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(250, 54), BackgroundColor3 = INK }, option)
	corner(oShadow, 14)
	local b = new("TextButton", { Name = "Button", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(125, 27), Size = UDim2.fromOffset(250, 54), BackgroundColor3 = MINT, Text = "", AutoButtonColor = false, ZIndex = 2 }, option)
	corner(b, 14)
	stroke(b, 4)
	local key = text(b, "Key", { Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 0, BackgroundColor3 = CREAM, FontFace = HEAD, TextSize = 12, Text = "1", TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2 })
	corner(key, 8)
	stroke(key, 3)
	text(b, "Label", { Position = UDim2.fromOffset(50, 8), Size = UDim2.fromOffset(180, 20), FontFace = HEAD, TextSize = 15, Text = "Trade-in", ZIndex = 2 })
	text(b, "Sub", { Position = UDim2.fromOffset(50, 28), Size = UDim2.fromOffset(180, 16), FontFace = BODY_BOLD, TextSize = 12, TextTransparency = 0.35, Text = "Spares for a rarer card", ZIndex = 2 })
	local soon = text(b, "Soon", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), BackgroundTransparency = 0, BackgroundColor3 = YELLOW, FontFace = HEAD, TextSize = 10, Text = "SOON", Visible = false, ZIndex = 3 })
	corner(soon, 6)
	stroke(soon, 2)
	pad(soon, 6, 6)

	local bye = new("TextButton", { Name = "Bye", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(676, 160), Size = UDim2.fromOffset(64, 28), BackgroundTransparency = 1, FontFace = BODY, TextSize = 13, TextColor3 = INK, Text = "Bye", AutoButtonColor = false }, box)
	corner(bye, 10)
	stroke(bye, 2, 0.7)
	return root
end

-- [[ The name tag over a street NPC ]]

-- the B tag on a BillboardGui over `model`'s head, from Constants/NpcConstants (its key is the
-- model's name). Safe to run again: it replaces the old Tag.
function Build.NpcTag(model: Model): BillboardGui
	local NpcConstants = require(game:GetService("ReplicatedStorage").Constants.NpcConstants)
	local npc = NpcConstants[model.Name]
	assert(npc, `no NpcConstants entry for {model.Name}`)
	local old = model:FindFirstChild("Tag")
	if old then
		old:Destroy()
	end
	local head = model:FindFirstChild("Head")
	local bb = new("BillboardGui", { Name = "Tag", Adornee = head, Size = UDim2.fromOffset(260, 70), StudsOffset = Vector3.new(0, 2.6, 0), MaxDistance = 70, LightInfluence = 0, ResetOnSpawn = false }, model)
	local t = tag(bb, 0, 0)
	t.Size = UDim2.fromScale(1, 1)
	-- centred: the plate and ribbon sit in the middle of the billboard
	t.Plate.AnchorPoint = Vector2.new(0.5, 0)
	t.Plate.Position = UDim2.new(0.5, 0, 0, 0)
	t.PlateShadow.AnchorPoint = Vector2.new(0.5, 0)
	t.PlateShadow.Position = UDim2.new(0.5, 4, 0, 4)
	t.Job.AnchorPoint = Vector2.new(0.5, 0)
	t.Job.Position = UDim2.new(0.5, 0, 0, 33)
	t.Plate.Text = npc.Name
	t.PlateShadow.Ghost.Text = npc.Name
	t.Job.Text = npc.Job
	t.Job.BackgroundColor3 = C(npc.Colour)
	return bb
end

return Build
