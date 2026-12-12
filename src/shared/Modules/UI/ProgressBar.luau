--| ProgressBar
-- Gives progress bars the Photocard boards' look: a track in an ink outline, and inside the
-- outline a fill with rounded left corners and a square right end with an ink edge
-- (CSS: .bar { border; overflow:hidden } .bar i { border-right }).
-- A bar is a Frame track (UICorner + UIStroke) holding a Frame "Fill" sized by code
-- (UDim2.fromScale(p, 1)); code keeps writing Fill.Size and Fill.BackgroundColor3 as before.
--   ProgressBar.Style(track)     in a Build module (Studio): restyles one bar, saved as instances:
--                                the track gets an inner outline and a UIPadding that keeps the
--                                fill inside it, the fill gets the inner radius and two children,
--                                Square (squares its right end, in its colour) and Edge (ink)
--   ProgressBar.StyleAll(root)   Style for every bar under root (Fill at 0,0 and full height, in a
--                                Frame or CanvasGroup track with a corner; a track with no outline
--                                gets a 2px ink one if it's at least MIN_HEIGHT tall; fills with a
--                                UIGradient keep their look); safe to run again
--   ProgressBar.Watch(root)      at runtime: keeps each Square in its Fill's colour and
--                                transparency, for bars under root and ones added later; and
--                                while a fill is too short for its square end (narrower than its
--                                rounded corners, or empty), hides Square and Edge, so it shows as
--                                a small rounded fill (a narrower-than-zero Square drew a square
--                                sliver on an empty bar)

local ProgressBar = {}

local INK = Color3.fromRGB(30, 27, 46) -- #1E1B2E, for tracks that had no outline
local MIN_HEIGHT = 12 -- px: thinner outline-less tracks (small indicator bars) are left as they are

local watched = setmetatable({}, { __mode = "k" }) :: any

local function isBar(fill: Instance): boolean
	if not fill:IsA("Frame") or fill.Name ~= "Fill" or fill:FindFirstChildOfClass("UIGradient") then
		return false
	end
	local track = fill.Parent
	if not track or not (track:IsA("Frame") or track:IsA("CanvasGroup")) or not track:FindFirstChildOfClass("UICorner") then
		return false
	end
	-- (a track with no outline gets one, unless it's too thin to hold it)
	if not track:FindFirstChildOfClass("UIStroke") and (track :: GuiObject).Size.Y.Offset < MIN_HEIGHT then
		return false
	end
	local f = fill :: Frame
	return f.Position == UDim2.new() and f.Size.Y == UDim.new(1, 0) and f.AnchorPoint == Vector2.zero
end

function ProgressBar.Style(track: GuiObject)
	local fill = track:FindFirstChild("Fill") :: Frame?
	if not fill or fill:FindFirstChild("Square") then
		return
	end
	local stroke = track:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Color = INK
		stroke.Thickness = 2
		stroke.Parent = track
	end
	assert(stroke)
	local round = track:FindFirstChildOfClass("UICorner") :: UICorner
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	local inset = math.max(math.floor(stroke.Thickness), 1)
	track.ClipsDescendants = false
	if not track:FindFirstChildOfClass("UIPadding") then
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, inset), UDim.new(0, inset), UDim.new(0, inset), UDim.new(0, inset)
		pad.Parent = track
	end

	-- the fill's corner radius inside the outline (a pill track keeps a pill fill)
	local h = track.Size.Y.Offset - inset * 2
	local inner = if round.CornerRadius.Scale >= 0.5 and h > 0 then h / 2 else math.max(round.CornerRadius.Offset - inset, 2)
	local corner = fill:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(inner + 0.5))
	corner.Parent = fill

	local square = Instance.new("Frame")
	square.Name = "Square"
	square.AnchorPoint = Vector2.new(1, 0)
	square.Position = UDim2.fromScale(1, 0)
	square.Size = UDim2.new(1, -math.floor(inner + 0.5), 1, 0)
	square.BackgroundColor3 = fill.BackgroundColor3
	square.BackgroundTransparency = fill.BackgroundTransparency
	square.BorderSizePixel = 0
	square.ZIndex = fill.ZIndex
	square.Parent = fill

	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.AnchorPoint = Vector2.new(1, 0)
	edge.Position = UDim2.fromScale(1, 0)
	edge.Size = UDim2.new(0, inset, 1, 0)
	edge.BackgroundColor3 = stroke.Color
	edge.BorderSizePixel = 0
	edge.ZIndex = fill.ZIndex
	edge.Parent = fill
end

function ProgressBar.StyleAll(root: Instance)
	for _, d in root:GetDescendants() do
		if isBar(d) then
			ProgressBar.Style(d.Parent :: GuiObject)
		end
	end
end

local function watch(fill: Instance)
	if fill.Name ~= "Fill" or watched[fill] or not fill:IsA("Frame") then
		return
	end
	local square = fill:FindFirstChild("Square")
	if not square or not square:IsA("Frame") then
		return
	end
	watched[fill] = true
	local edge = fill:FindFirstChild("Edge")
	local function sync()
		square.BackgroundColor3 = fill.BackgroundColor3
		square.BackgroundTransparency = fill.BackgroundTransparency
	end
	-- (the fill's corner radius is at most half its height, so a fill wider than it is tall
	-- has room for its square end)
	local function ends()
		local size = (fill :: Frame).AbsoluteSize
		local long = size.X > size.Y
		square.Visible = long
		if edge and edge:IsA("GuiObject") then
			edge.Visible = long
		end
	end
	sync()
	ends()
	fill:GetPropertyChangedSignal("BackgroundColor3"):Connect(sync)
	fill:GetPropertyChangedSignal("BackgroundTransparency"):Connect(sync)
	fill:GetPropertyChangedSignal("AbsoluteSize"):Connect(ends)
end

function ProgressBar.Watch(root: Instance)
	for _, d in root:GetDescendants() do
		watch(d)
	end
	root.DescendantAdded:Connect(function(d)
		-- (a cloned row adds the Fill before its Square)
		if d.Name == "Square" and d.Parent then
			watch(d.Parent)
		else
			watch(d)
		end
	end)
end

return ProgressBar
