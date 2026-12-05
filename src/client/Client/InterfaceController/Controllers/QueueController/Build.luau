--| Queue UI builder · HOST A PARTY
-- Adds the HOST A PARTY button (design board "103 · Any stage can be a party stage") to the
-- queue card: "HostParty" (TextButton, pink, full width, centre-anchored like Leave; Title +
-- Sub) + "HostPartyShadow", in Leave's place. QueueController/_paintHost shows it while you're
-- alone on the stage and moves Leave down a row under it. Run once in Edit (again = replaced), then save:
--   local m = game.StarterPlayer.StarterPlayerScripts:FindFirstChild("QueueController", true).Build
--   local c = m:Clone(); c.Parent = m.Parent
--   require(c).HostParty(game.ReplicatedStorage.Assets.ClientGui.Interface.Frames.Queue); c:Destroy()

local C = Color3.fromHex
local INK = C("1E1B2E")
local PINK = C("FF9EC4")

local Build = {}

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(className)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

function Build.HostParty(queue: Instance)
	local panel = queue:FindFirstChild("Panel")
	local leave = panel and panel:FindFirstChild("Leave")
	local invite = panel and panel:FindFirstChild("InvitePlayers")
	assert(leave and invite, "Queue.Panel.Leave / InvitePlayers not found")
	for _, n in { "HostParty", "HostPartyShadow" } do
		local old = panel:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	-- a full-width row in the Invite / Play Solo buttons' style (58 tall, 4 px ink edge + shadow)
	local w, h = leave.Size.X.Offset, invite.Size.Y.Offset
	local x, y = leave.Position.X.Offset, leave.Position.Y.Offset + 7
	local shadow = new("Frame", {
		Name = "HostPartyShadow",
		AnchorPoint = leave.AnchorPoint,
		Position = UDim2.fromOffset(x + 4, y + 4),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = INK,
		Visible = false,
		ZIndex = invite.ZIndex,
	}, panel)
	local inviteCorner = invite:FindFirstChildOfClass("UICorner")
	new("UICorner", { CornerRadius = if inviteCorner then inviteCorner.CornerRadius else UDim.new(0, 14) }, shadow)
	local button = new("TextButton", {
		Name = "HostParty",
		AnchorPoint = leave.AnchorPoint,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = PINK,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = invite.ZIndex + 1,
	}, panel)
	new("UICorner", { CornerRadius = if inviteCorner then inviteCorner.CornerRadius else UDim.new(0, 14) }, button)
	local inviteStroke = invite:FindFirstChildOfClass("UIStroke")
	new("UIStroke", { Color = INK, Thickness = if inviteStroke then inviteStroke.Thickness else 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, button)
	local sub = invite:FindFirstChild("Sub") :: TextLabel?
	new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy),
		TextSize = 21,
		TextColor3 = INK,
		Text = "HOST A PARTY",
		ZIndex = button.ZIndex,
	}, button)
	new("TextLabel", {
		Name = "Sub",
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		FontFace = if sub then sub.FontFace else Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
		TextSize = if sub then sub.TextSize else 13,
		TextColor3 = if sub then sub.TextColor3 else INK,
		Text = "3–6 players, your rules · turns this stage into a party stage",
		ZIndex = button.ZIndex,
	}, button)
	return button
end

return Build
