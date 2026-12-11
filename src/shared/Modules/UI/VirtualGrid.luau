--| VirtualGrid
-- A pooled grid for a long list in a ScrollingFrame built in Studio with a UIGridLayout (the
-- Binder's All cards, the Market's Sell list): only the rows in view, and one row either side,
-- have tiles. Scrolling hands the tiles of rows that leave the view to the rows coming in, so
-- a 300-card collection is ~30 tiles, made as the view first needs them, never 300 at once.
-- The tiles are clones of the template (built in Studio). The grid's UIGridLayout (CellSize,
-- CellPadding) and the scroll's UIPadding still set the cells: they're read once, then the
-- layout is taken out, the tiles are placed here and the canvas is sized here.
--   local grid = VirtualGrid.new(scroll, template, {
--       Make = function(tile) end,               -- once per new tile: hook its buttons
--       Fill = function(tile, item, index) end,   -- show `item` on `tile`
--   })
--   grid:SetItems(list)   -- a new list: the tiles in view are filled again
--   grid:Refresh()        -- the same list, painted again (e.g. a selection ring moved)
--   grid:ForEach(fn)      -- fn(tile, item, index) for each tile in use
--   grid:Warm()           -- make a view's worth of tiles now (behind the loading screen)
--   grid.Count            -- #list
-- A tile's item is also on its "Index" attribute.

local RunService = game:GetService("RunService")

-- filling a tile (a card face, its rarity pieces, a new photo) costs a few ms, so a frame fills
-- tiles for at most this long and the rest follow on the next frames, top rows first: a first
-- open or a fast scroll fills in over a few frames instead of stalling one
local BUDGET = 0.008

local VirtualGrid = {}
VirtualGrid.__index = VirtualGrid

export type Options = {
	Make: ((tile: GuiObject) -> ())?,
	Fill: (tile: GuiObject, item: any, index: number) -> (),
}

function VirtualGrid.new(scroll: ScrollingFrame, template: GuiObject, opts: Options)
	local self = setmetatable({}, VirtualGrid)
	self.Scroll = scroll
	self.Template = template
	self.Options = opts
	self.Items = {}
	self.Count = 0
	self.Used = {} :: { [number]: GuiObject } -- list index → tile
	self.Free = {} :: { GuiObject }
	self.Pending = {} :: { [number]: boolean } -- tiles placed but not filled yet (over budget)
	self._pumping = false
	self.First, self.Last = 0, -1

	local layout = scroll:FindFirstChildOfClass("UIGridLayout")
	local cell = if layout then layout.CellSize else template.Size
	local gap = if layout then layout.CellPadding else UDim2.new()
	self.Cell = Vector2.new(cell.X.Offset, cell.Y.Offset)
	self.Gap = Vector2.new(gap.X.Offset, gap.Y.Offset)
	self.MaxColumns = if layout and layout.FillDirectionMaxCells > 0 then layout.FillDirectionMaxCells else nil
	if layout then
		layout:Destroy() -- (the tiles are placed here: _render)
	end
	local pad = scroll:FindFirstChildOfClass("UIPadding")
	self.Pad = {
		Top = if pad then pad.PaddingTop.Offset else 0,
		Bottom = if pad then pad.PaddingBottom.Offset else 0,
		Left = if pad then pad.PaddingLeft.Offset else 0,
		Right = if pad then pad.PaddingRight.Offset else 0,
	}
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	template.Visible = false

	self._conns = {
		scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			self:_render(false)
		end),
		scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(function()
			self:_render(true)
		end),
	}
	return self
end

-- screen px per design px (the canvas's UIScale and any other above it)
function VirtualGrid:_scale(): number
	local scroll = self.Scroll
	local w = scroll.Size.X.Offset
	return if w > 0 then scroll.AbsoluteSize.X / w else 0
end

-- how many cells fit across, as the UIGridLayout would fit them
function VirtualGrid:_columns(k: number): number
	local inner = self.Scroll.AbsoluteWindowSize.X / k - self.Pad.Left - self.Pad.Right
	local n = math.max(1, math.floor((inner + self.Gap.X) / (self.Cell.X + self.Gap.X)))
	return if self.MaxColumns then math.min(n, self.MaxColumns) else n
end

function VirtualGrid:_newTile(): GuiObject
	local tile = self.Template:Clone()
	tile.Name = "Tile"
	tile.Size = UDim2.fromOffset(self.Cell.X, self.Cell.Y) -- (the layout sized the cells)
	tile.Visible = false
	tile.Parent = self.Scroll
	if self.Options.Make then
		self.Options.Make(tile)
	end
	return tile
end

-- Makes the tiles a full view needs ahead of time (InterfaceController's warm-up, behind the
-- loading screen), so the first open only fills them instead of cloning ~30 at once. Sized from
-- the scroll's design size, since it may not be laid out yet.
function VirtualGrid:Warm()
	local scroll = self.Scroll
	local inner = scroll.Size.X.Offset - self.Pad.Left - self.Pad.Right - scroll.ScrollBarThickness
	local cols = math.max(1, math.floor((inner + self.Gap.X) / (self.Cell.X + self.Gap.X)))
	if self.MaxColumns then
		cols = math.min(cols, self.MaxColumns)
	end
	local rows = math.ceil(scroll.Size.Y.Offset / (self.Cell.Y + self.Gap.Y)) + 3 -- (a row either side, a part row)
	local have = #self.Free
	for _ in self.Used do
		have += 1
	end
	for _ = have + 1, cols * rows do
		table.insert(self.Free, self:_newTile())
	end
end

function VirtualGrid:_release(index: number)
	local tile = self.Used[index]
	self.Pending[index] = nil
	if tile then
		self.Used[index] = nil
		tile.Visible = false
		table.insert(self.Free, tile)
	end
end

-- gives the rows in view their tiles; force = fill every tile in view again
function VirtualGrid:_render(force: boolean)
	local scroll = self.Scroll
	local k = self:_scale()
	if k <= 0 then
		return -- (not laid out yet: the next resize does it)
	end
	local cols = self:_columns(k)
	local rowH = self.Cell.Y + self.Gap.Y
	local rows = math.ceil(self.Count / cols)
	local pad = self.Pad
	local height = pad.Top + pad.Bottom + (if rows > 0 then rows * self.Cell.Y + (rows - 1) * self.Gap.Y else 0)
	if scroll.CanvasSize.Y.Offset ~= height or scroll.CanvasSize.Y.Scale ~= 0 then
		scroll.CanvasSize = UDim2.fromOffset(0, height)
	end
	-- the view, in design px from the first row's top (CanvasPosition is in screen px)
	local top = scroll.CanvasPosition.Y / k - pad.Top
	local bottom = top + scroll.AbsoluteWindowSize.Y / k
	local firstRow = math.max(0, math.floor(top / rowH) - 1)
	local lastRow = math.min(rows - 1, math.floor(bottom / rowH) + 1)
	local first, last = firstRow * cols + 1, math.min(self.Count, (lastRow + 1) * cols)
	if not force and first == self.First and last == self.Last and cols == self.Cols then
		return
	end
	self.First, self.Last, self.Cols = first, last, cols
	for index in self.Used do
		if index < first or index > last then
			self:_release(index)
		end
	end
	local started = os.clock()
	for index = first, last do
		local tile = self.Used[index]
		local fresh = tile == nil
		if fresh then
			tile = table.remove(self.Free) or self:_newTile()
			self.Used[index] = tile
		end
		local i = index - 1
		-- (offset by the tile's AnchorPoint: centre-anchored buttons, so ButtonScale grows them from the middle)
		local at = tile.AnchorPoint
		tile.Position = UDim2.fromOffset(pad.Left + (i % cols) * (self.Cell.X + self.Gap.X) + at.X * self.Cell.X, pad.Top + (i // cols) * rowH + at.Y * self.Cell.Y)
		tile.LayoutOrder = index
		if fresh or force or self.Pending[index] then
			if os.clock() - started < BUDGET then
				self:_fill(index)
			else
				-- (over this frame's budget: hidden until _pump fills it, so no stale card shows)
				tile.Visible = false
				self.Pending[index] = true
			end
		else
			tile.Visible = true
		end
	end
	if next(self.Pending) then
		self:_pump()
	end
end

function VirtualGrid:_fill(index: number)
	local tile = self.Used[index]
	self.Pending[index] = nil
	if tile then
		tile:SetAttribute("Index", index)
		self.Options.Fill(tile, self.Items[index], index)
		tile.Visible = true
	end
end

-- fills the waiting tiles a frame's budget at a time, top rows first
function VirtualGrid:_pump()
	if self._pumping then
		return
	end
	self._pumping = true
	task.spawn(function()
		while next(self.Pending) do
			RunService.Heartbeat:Wait()
			local waiting = {}
			for index in self.Pending do
				table.insert(waiting, index)
			end
			table.sort(waiting)
			local started = os.clock()
			for _, index in waiting do
				self:_fill(index)
				if os.clock() - started >= BUDGET then
					break
				end
			end
		end
		self._pumping = false
	end)
end

function VirtualGrid:SetItems(list: { any })
	self.Items = list
	self.Count = #list
	self:_render(true)
end

function VirtualGrid:Refresh()
	self:_render(true)
end

function VirtualGrid:ForEach(fn: (tile: GuiObject, item: any, index: number) -> ())
	for index, tile in self.Used do
		fn(tile, self.Items[index], index)
	end
end

function VirtualGrid:Destroy()
	for _, c in self._conns do
		c:Disconnect()
	end
	table.clear(self._conns)
end

return VirtualGrid
