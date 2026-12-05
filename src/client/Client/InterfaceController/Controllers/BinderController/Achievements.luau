--| BinderController/Achievements
-- The Binder's Achievements tab (Interface.Frames.Binder.Achievements, built by ./Build
-- Build.Achievements), from design boards "105 · Binder · Achievements" and "105b · Groups".
-- Filled for ../init from Modules/Library/Achievements:
--   Milestones  the left column's categories (Ready to claim with its count, All, Packs …) and
--               the page: READY TO CLAIM, CLOSEST TO DONE (nearest first), COMPLETE. Each track
--               shows its next tier ("Pack Opener III"), the tier pips, its progress and reward.
--   Groups      every group with card art (claimed / total) and one group's generated
--               achievements: All / Albums / Members (members, every member at Gold, a One of One)
-- CLAIM sends BinderRemote { Action = "Claim", Id } (Engine/AchievementService); the data
-- change repaints. The header tab's red Dot shows whenever anything is ready (Achievements.Dot).

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- --------------------------------- Imports -------------------------------- --
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Achievements = require(ReplicatedStorage.Modules.Library.Achievements)
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)

local BinderRemote = Bridgenet.ReferenceBridge("BinderRemote")

local fmt = ShopCatalog.Format
local C = Color3.fromHex

-- --------------------------------- Tables --------------------------------- --
local INK = C("1E1B2E")
local CREAM = C("FBF7F0")
local YELLOW = C("FFE07A")
local DONE = C("E9E2D2")
local LILAC = C("B9A6FF")

local Tab = {}

-- --------------------------------- Helpers -------------------------------- --

-- one card's worth: { Id, Name, Text, Icon, Colour, Have, Need, Coins, Points, State, Tier?, Tiers? }
local function trackEntry(track, ctx)
	local s = Achievements.TrackState(track, ctx)
	return {
		Id = "T:" .. track.Id,
		Name = Achievements.TierName(track, s.Tier),
		Text = `{Achievements.TierText(track, s.Tier)} · tier {s.Tier} of {#track.Tiers}`,
		Icon = track.Icon,
		Colour = track.Colour,
		Have = s.Have,
		Need = s.Need,
		Coins = s.Coins,
		Points = s.Points,
		State = if s.Done then "done" elseif s.Ready then "ready" else "open",
		Tier = s.Tier,
		Claimed = s.Claimed,
		Tiers = #track.Tiers,
		Category = track.Category,
	}
end

local function groupEntry(def, ctx)
	local have = Achievements.GroupHave(def, ctx)
	return {
		Id = def.Id,
		Name = def.Name,
		Text = def.Text,
		Icon = def.Icon,
		Colour = def.Colour,
		Have = have,
		Need = def.Need,
		Coins = def.Coins,
		Points = def.Points,
		State = if ctx.Claimed.Done[def.Id] then "done" elseif have >= def.Need then "ready" else "open",
		Kind = def.Kind,
	}
end

-- ready first, then nearest to done, then done
local function sortEntries(list)
	local rank = { ready = 1, open = 2, done = 3 }
	table.sort(list, function(a, b)
		if rank[a.State] ~= rank[b.State] then
			return rank[a.State] < rank[b.State]
		end
		local fa, fb = a.Have / math.max(a.Need, 1), b.Have / math.max(b.Need, 1)
		if fa ~= fb then
			return fa > fb
		end
		return a.Name < b.Name
	end)
end

local function paintCard(card: Frame, e)
	local face = card.Face
	local ready, done = e.State == "ready", e.State == "done"
	card.Visible = true
	card:SetAttribute("Id", e.Id)
	face.BackgroundColor3 = if ready then YELLOW elseif done then DONE else CREAM
	card.Shadow.Position = UDim2.fromOffset(if ready then 6 else 4, if ready then 6 else 4)
	face.Tile.BackgroundColor3 = C(e.Colour)
	face.Tile.Icon.Image = Achievements.ICONS[e.Icon] or ""
	face.Title.Text = e.Name
	face.Text.Text = e.Text
	local frac = math.clamp(e.Have / math.max(e.Need, 1), 0, 1)
	face.Bar.Fill.Size = UDim2.fromScale(frac, 1)
	face.Bar.Fill.BackgroundColor3 = if ready then INK else LILAC
	face.Bar.Fill.Visible = frac > 0
	face.Count.Text = `{fmt(math.min(e.Have, e.Need))} / {fmt(e.Need)}`
	-- the tier pips (tracks only; not on a ready card, where CLAIM sits)
	local pips = face.Pips
	pips.Visible = e.Tiers ~= nil and not ready
	if e.Tiers then
		for i = 1, 5 do
			local pip = pips:FindFirstChild("Pip" .. i)
			if pip then
				pip.Visible = i <= e.Tiers
				local got = i <= (e.Claimed or 0)
				local current = not done and i == (e.Claimed or 0) + 1
				pip.BackgroundColor3 = if current then YELLOW else INK
				pip.BackgroundTransparency = if got or current then 0 else 0.85
				pip:FindFirstChildOfClass("UIStroke").Transparency = if current then 0 else 1
			end
		end
	end
	-- reward / CLAIM / CLAIMED
	local pays = if e.Coins > 0 then `{fmt(e.Coins)} · +{e.Points} pts` else `+{e.Points} pts`
	face.Reward.Visible = not ready and not done and e.Coins > 0
	face.Reward.Amount.Text = fmt(e.Coins)
	face.Points.Visible = not ready and not done
	face.Points.Text = `+{e.Points} pts`
	face.Points.Position = UDim2.fromOffset(427, if e.Coins > 0 then 48 else 38)
	face.Claim.Visible = ready
	face.Pays.Visible = ready
	face.Pays.Text = pays
	face.Stamp.Visible = done
	-- a done card fades back
	local fade = if done then 0.35 else 0
	face.Title.TextTransparency = fade
	face.Text.TextTransparency = fade
	face.Tile.Icon.ImageTransparency = fade
end

-- [[ Filling ]]

function Tab.Context(self): any
	self._achCtx = Achievements.Context(PlayerData)
	return self._achCtx
end

-- the header tab's red dot (and the Ready count)
function Tab.Dot(self, ctx: any?)
	ctx = ctx or Tab.Context(self)
	local n = #Achievements.Claimable(ctx)
	local tab = self._frame.Tabs:FindFirstChild("Achievements")
	if tab and tab:FindFirstChild("Dot") then
		tab.Dot.Visible = n > 0
	end
	return n
end

-- clears the list and gives back a function that adds a label, then pairs of cards
local function writer(self)
	local root = self._frame.Achievements
	local listF = root.Page.List
	for _, child in listF:GetChildren() do
		if child:GetAttribute("Made") then
			child:Destroy()
		end
	end
	local order = 0
	local pending = nil
	local function flush()
		pending = nil
	end
	local function addLabel(title: string, note: string?)
		flush()
		order += 1
		local l = listF.Label:Clone()
		l:SetAttribute("Made", true)
		l.LayoutOrder = order
		l.Title.Text = title
		l.Note.Text = note or ""
		l.Visible = true
		l.Parent = listF
	end
	local function addCard(e)
		if not pending then
			order += 1
			pending = listF.Pair:Clone()
			pending:SetAttribute("Made", true)
			pending.LayoutOrder = order
			pending.Visible = true
			pending.Card1.Visible = false
			pending.Card2.Visible = false
			pending.Parent = listF
			paintCard(pending.Card1, e)
			Tab.BindClaim(self, pending.Card1)
		else
			paintCard(pending.Card2, e)
			Tab.BindClaim(self, pending.Card2)
			flush()
		end
	end
	return addLabel, addCard, function()
		flush()
		return order
	end
end

function Tab.FillMilestones(self, ctx)
	local root = self._frame.Achievements
	local cat = self._achCat or "All"
	local tracks = {}
	for _, track in Achievements.Tracks() do
		table.insert(tracks, trackEntry(track, ctx))
	end
	-- the categories' counts (tiers claimed / tiers)
	local claimable = Achievements.Claimable(ctx)
	local cats = root.Side.Cats
	cats.Ready.Count.Text = tostring(#claimable)
	cats.Ready.Visible = #claimable > 0
	local per = {}
	local allHave, allTotal = 0, 0
	for _, track in Achievements.Tracks() do
		local p = per[track.Category] or { 0, 0 }
		local claimed = math.min(ctx.Claimed.Tiers[track.Id] or 0, #track.Tiers)
		p[1] += claimed
		p[2] += #track.Tiers
		per[track.Category] = p
		allHave += claimed
		allTotal += #track.Tiers
	end
	cats.All.Count.Text = `{allHave} / {allTotal}`
	for _, name in Achievements.CATEGORIES do
		local b = cats:FindFirstChild(name)
		if b then
			local p = per[name] or { 0, 0 }
			b.Count.Text = `{p[1]} / {p[2]}`
		end
	end
	for _, b in cats:GetChildren() do
		if b:IsA("TextButton") and b.Name ~= "Ready" then
			local on = b.Name == cat
			b.BackgroundTransparency = if on then 0.84 else 0.95
			b:FindFirstChildOfClass("UIStroke").Transparency = if on then 0 else 0.9
		end
	end
	cats.Points.Amount.Text = fmt(PlayerData.Statistics.AchievePoints.Get() or 0)

	local addLabel, addCard, finish = writer(self)
	if cat == "Ready" then
		-- everything ready: tracks, then group achievements
		addLabel("READY TO CLAIM", "tap to collect")
		for _, id in claimable do
			if string.sub(id, 1, 2) == "T:" then
				addCard(trackEntry(Achievements.Get(id), ctx))
			else
				local def = Achievements.Get(id)
				if def then
					local e = groupEntry(def, ctx)
					e.Text = `{def.Artist} · {def.Text}`
					addCard(e)
				end
			end
		end
	else
		local shown = {}
		for _, e in tracks do
			if cat == "All" or e.Category == cat then
				table.insert(shown, e)
			end
		end
		sortEntries(shown)
		local section = nil
		for _, e in shown do
			local want = if e.State == "ready" then "READY TO CLAIM" elseif e.State == "open" then "CLOSEST TO DONE" else "COMPLETE"
			if want ~= section then
				section = want
				addLabel(want, if want == "READY TO CLAIM" then "tap to collect" elseif want == "CLOSEST TO DONE" then "the nearest goals first" else "every tier claimed")
			end
			addCard(e)
		end
		-- group achievements ready to claim get a nudge on All
		if cat == "All" then
			local groupReady = 0
			for _, id in claimable do
				if string.sub(id, 1, 2) ~= "T:" then
					groupReady += 1
				end
			end
			if groupReady > 0 then
				addLabel(`{groupReady} GROUP ACHIEVEMENT{if groupReady == 1 then "" else "S"} READY`, "see Ready to claim, or Groups")
			end
		end
	end
	local n = finish()
	root.Page.List.Empty.Visible = n == 0
	root.Page.List.Foot.Visible = false
end

function Tab.FillGroups(self, ctx)
	local root = self._frame.Achievements
	local side = root.Side.Groups
	local query = string.lower(side.Search.Box.Text or "")
	-- the group list
	local list = side.List
	for _, child in list:GetChildren() do
		if child:GetAttribute("Made") then
			child:Destroy()
		end
	end
	local artists = {}
	for _, artist in Albums.PullArtists() do
		if query == "" or string.find(string.lower(artist), query, 1, true) then
			table.insert(artists, artist)
		end
	end
	-- groups with something to claim first, then the furthest along, then the ones you collect
	local counts, ready, owned = {}, {}, {}
	for _, id in Achievements.Claimable(ctx) do
		local def = string.sub(id, 1, 2) ~= "T:" and Achievements.Get(id)
		if def then
			ready[def.Artist] = (ready[def.Artist] or 0) + 1
		end
	end
	for _, artist in artists do
		counts[artist] = { Achievements.GroupCounts(artist, ctx) }
		local n = 0
		for _ in (ctx.Groups[artist] and ctx.Groups[artist].Members) or {} do
			n += 1
		end
		owned[artist] = n
	end
	table.sort(artists, function(a, b)
		if (ready[a] or 0) ~= (ready[b] or 0) then
			return (ready[a] or 0) > (ready[b] or 0)
		end
		local ra, rb = counts[a][1] / math.max(counts[a][2], 1), counts[b][1] / math.max(counts[b][2], 1)
		if ra ~= rb then
			return ra > rb
		end
		if owned[a] ~= owned[b] then
			return owned[a] > owned[b]
		end
		return string.lower(a) < string.lower(b)
	end)
	self._achGroup = self._achGroup or artists[1]
	for i, artist in artists do
		local row = list.Template:Clone()
		row:SetAttribute("Made", true)
		row.Name = artist
		row.LayoutOrder = i
		row.Visible = true
		local on = artist == self._achGroup
		local b = row.Button
		b.BackgroundColor3 = if on then YELLOW else CREAM
		b.BackgroundTransparency = if on then 0 else 0.95
		local st = b:FindFirstChildOfClass("UIStroke")
		st.Color = if on then INK else CREAM
		st.Thickness = if on then 3 else 2
		st.Transparency = if on then 0 else 0.9
		row.Shadow.Visible = on
		b.Label.Text = artist
		b.Label.TextColor3 = if on then INK else CREAM
		b.Count.Text = `{counts[artist][1]} / {counts[artist][2]}`
		b.Count.TextColor3 = if on then INK else CREAM
		b.Bar.Fill.Size = UDim2.fromScale(counts[artist][1] / math.max(counts[artist][2], 1), 1)
		b.Bar.Fill.BackgroundColor3 = if on then INK else C("A7E9B8")
		self.DressIcon(b.Icon, artist)
		row.Parent = list
		ButtonScale.Apply(b)
		b.Activated:Connect(function() -- (the row is remade on the next fill)
			if self._achGroup ~= artist then
				Sounds.Play("Click")
				self._achGroup = artist
				root.Page.List.CanvasPosition = Vector2.zero
				Tab.Fill(self)
			end
		end)
	end

	-- the page: the group's head and its achievements
	local artist = self._achGroup
	local head = root.Page.Head
	if not artist then
		head.Visible = false
		return
	end
	head.Visible = true
	self.DressIcon(head.Icon, artist)
	head.Title.Text = artist
	local have, total = Achievements.GroupCounts(artist, ctx)
	local albums = #Albums.PullAlbums(artist)
	local members = 0
	for _, def in Achievements.ForGroup(artist) do
		if def.Kind == "Member" then
			members += 1
		end
	end
	head.Sub.Text = `{have} of {total} achievements · {albums} album{if albums == 1 then "" else "s"} · {members} members`
	local filter = self._achFilter or "All"
	for _, b in head.Filters:GetChildren() do
		if b:IsA("TextButton") then
			local on = b.Name == filter
			b.BackgroundTransparency = if on then 0 else 1
			b.TextColor3 = if on then INK else CREAM
			local s = b:FindFirstChildOfClass("UIStroke")
			s.Color = if on then INK else CREAM
			s.Transparency = if on then 0 else 0.75
		end
	end
	local shown = {}
	for _, def in Achievements.ForGroup(artist) do
		local keep = filter == "All" or (filter == "Album" and def.Kind == "Album") or (filter == "Member" and def.Kind ~= "Album")
		if keep then
			table.insert(shown, groupEntry(def, ctx))
		end
	end
	sortEntries(shown)
	local _, addCard, finish = writer(self)
	for _, e in shown do
		addCard(e)
	end
	local n = finish()
	root.Page.List.Empty.Visible = n == 0
	root.Page.List.Foot.Visible = filter ~= "Member"
end

function Tab.Fill(self)
	local root = self._frame.Achievements
	local ctx = Tab.Context(self)
	local groups = self._achMode == "Groups"
	local mode = root.Side.Mode
	for _, name in { "Milestones", "Groups" } do
		local on = (name == "Groups") == groups
		local b = mode[name]
		b.BackgroundTransparency = if on then 0 else 1
		b.TextColor3 = if on then INK else CREAM
		b:FindFirstChildOfClass("UIStroke").Transparency = if on then 0 else 1
	end
	root.Side.Cats.Visible = not groups
	root.Side.Groups.Visible = groups
	root.Page.Head.Visible = groups
	root.Page.List.Position = UDim2.fromOffset(0, if groups then 74 else 0)
	root.Page.List.Size = UDim2.fromOffset(910, if groups then 502 else 576)
	local claimed, total = Achievements.Counts(ctx)
	self._frame.Sub.Text = `{fmt(claimed)} of {fmt(total)} achievements · {fmt(PlayerData.Statistics.AchievePoints.Get() or 0)} points`
	if groups then
		Tab.FillGroups(self, ctx)
	else
		Tab.FillMilestones(self, ctx)
	end
	Tab.Dot(self, ctx)
end

-- [[ Claiming ]]

function Tab.Claim(self, id: string, button: GuiObject?)
	if self._achClaiming then
		return
	end
	self._achClaiming = true
	Sounds.Play("Click")
	BinderRemote:Fire({ Action = "Claim", Id = id })
	task.delay(4, function()
		self._achClaiming = false -- (in case the reply never comes)
	end)
end

function Tab.OnClaim(self, packet)
	self._achClaiming = false
	if not packet.Ok then
		Sounds.Play("Wrong")
		self:_toast(packet.Text or "Couldn't claim that")
		return
	end
	Sounds.Play("Coins")
	local def = Achievements.Get(packet.Id or "")
	local name = if def and string.sub(packet.Id, 1, 2) == "T:" then Achievements.TierName(def, packet.Tier or 1) elseif def then def.Name else "Achievement"
	local coins = tonumber(packet.Coins) or 0
	self:_toast(`{name} claimed! {if coins > 0 then `+{fmt(coins)} coins · ` else ""}+{packet.Points or 0} pts`)
	if self.State == "Active" and self._tab == "Achievements" then
		Tab.Fill(self)
	end
end

-- wires a Pair's card's CLAIM (each fill makes new cards)
function Tab.BindClaim(self, card: Frame)
	local claim = card.Face.Claim
	ButtonScale.Apply(claim)
	-- (no janitor: the card is destroyed with its connection on the next fill)
	claim.Activated:Connect(function()
		local id = card:GetAttribute("Id")
		if type(id) == "string" then
			Tab.Claim(self, id, claim)
		end
	end)
end

-- the left column's buttons (once, from ../init Initialize)
function Tab.Connect(self)
	local root = self._frame.Achievements
	local j = self._janitor
	for _, name in { "Milestones", "Groups" } do
		j:Add(root.Side.Mode[name].Activated:Connect(function()
			if (self._achMode or "Milestones") ~= name then
				Sounds.Play("Click")
				self._achMode = name
				root.Page.List.CanvasPosition = Vector2.zero
				Tab.Fill(self)
			end
		end))
	end
	for _, b in root.Side.Cats:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				if self._achCat ~= b.Name then
					Sounds.Play("Click")
					self._achCat = b.Name
					root.Page.List.CanvasPosition = Vector2.zero
					Tab.Fill(self)
				end
			end))
		end
	end
	for _, b in root.Page.Head.Filters:GetChildren() do
		if b:IsA("TextButton") then
			j:Add(b.Activated:Connect(function()
				if (self._achFilter or "All") ~= b.Name then
					Sounds.Play("Click")
					self._achFilter = b.Name
					root.Page.List.CanvasPosition = Vector2.zero
					Tab.Fill(self)
				end
			end))
		end
	end
	j:Add(root.Side.Groups.Search.Box:GetPropertyChangedSignal("Text"):Connect(function()
		if self._tab == "Achievements" and self._achMode == "Groups" then
			Tab.Fill(self)
		end
	end))
end

return Tab
