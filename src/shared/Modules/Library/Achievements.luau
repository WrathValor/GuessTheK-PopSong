--| Achievements
-- Achievements' catalogue and progress (Constants/AchievementConstants; Engine/AchievementService
-- pays claims, the Binder's Achievements tab and the HUD show them). Progress is never saved:
-- it's worked out from what you own and your lifetime counters, so it can't drift. Only what
-- you've claimed is: Inventory.AchieveTiers (track id → tiers claimed) and Inventory.Achieved
-- (group achievement ids).
--   Achievements.Context(data) → ctx: everything progress reads (PlayerData, client or server)
--   Achievements.TrackState(track, ctx) → { Tier, Need, Have, Ready, Done, Coins, Points }
--   Achievements.ForGroup(artist) → the group's generated achievements (cached)
--   Achievements.GroupHave(def, ctx) → how far along it is (Need = def.Need)
--   Achievements.Get(id) → a group def or a track ("T:<track id>")
--   Achievements.Claimable(ctx) → the ids ready to claim (a track once per tier ready)
--   Achievements.Counts(ctx) → (claimed, total) for the header
-- Ids: "T:PackOpener" (a track; its next tier), "A:<album id>", "M:<artist>|<member key>",
-- "G:<artist>" (every member at Gold), "O:<artist>" (a One of One).

local Albums = require(script.Parent.Albums)
local Mastery = require(script.Parent.Mastery)
local Levels = require(script.Parent.Parent.Levels)
local AlbumConstants = require(script.Parent.Parent.Parent.Constants.AlbumConstants)
local Constants = require(script.Parent.Parent.Parent.Constants.AchievementConstants)

local Achievements = {}

export type Track = typeof(Constants.TRACKS[1])
export type Def = {
	Id: string,
	Kind: string, -- "Album" | "Member" | "Gold" | "One"
	Artist: string,
	Name: string,
	Text: string,
	Icon: string,
	Colour: string,
	Need: number,
	Coins: number,
	Points: number,
	Album: string?,
	Member: string?,
}

local RANK_LUCKY = Albums.RarityRank("luckydraw")
local RANK_FANSIGN = Albums.RarityRank("fansign")
local RANK_TOP = Albums.RarityRank(Constants.MEMBER_TOP)
local MEMBER_RARITIES = 0
for _, rarity in AlbumConstants.RARITIES do
	if Albums.RarityRank(rarity.Key) <= RANK_TOP then
		MEMBER_RARITIES += 1
	end
end

local tracksById: { [string]: Track } = {}
for _, track in Constants.TRACKS do
	tracksById[track.Id] = track
end

-- [[ Context ]]

local function get(node: any, fallback: any): any
	if node == nil then
		return fallback
	end
	local ok, v = pcall(function()
		return node.Get()
	end)
	if ok and v ~= nil then
		return v
	end
	return fallback
end

-- what progress reads, from a PlayerData (the client's PlayerData.Client or a server player's data)
function Achievements.Context(data: any): any
	local cards = get(data.Inventory.Cards, {})
	local mastery = get(data.Inventory.Mastery, {})
	local stats = data.Statistics
	-- (a SetOf reads as a list of ids: made a set here)
	local done = {}
	for k, v in get(data.Inventory.Achieved, {}) do
		if type(k) == "number" then
			done[v] = true
		elseif v then
			done[k] = true
		end
	end
	local ctx = {
		Cards = cards,
		Claimed = {
			Tiers = get(data.Inventory.AchieveTiers, {}),
			Done = done,
		},
		Stats = {
			Packs = get(stats.PacksOpened, 0),
			Wins = get(stats.Wins, 0),
			Correct = get(stats.CorrectAnswers, 0),
			Perfect = get(stats.PerfectGames, 0),
			Streak = get(stats.HighestStreak, 0),
			Binder = get(stats.BinderCollected, 0),
			Daily = get(data.DailySong.Wins, 0),
			Sold = get(data.Inventory.MarketSold, 0),
			Level = (Levels.FromXP(get(data.Player.XP, 0))),
		},
		Groups = {}, -- artist → { Members = { [key] = { Ranks = { [rank] = true }, Gold = bool } }, One = bool }
	}
	-- one pass over the cards: the collection stats and each group's members
	local unique, gold, lucky, fansign = 0, 0, 0, 0
	for id, copies in cards do
		if (copies or 0) <= 0 then
			continue
		end
		local albumId, memberKey, rarityKey = Albums.Parse(id)
		local album = albumId and Albums.Get(albumId)
		if not album or not memberKey or not rarityKey then
			continue
		end
		unique += 1
		local rank = Albums.RarityRank(rarityKey)
		local isGold = copies >= AlbumConstants.GOLD_COPIES
		if isGold then
			gold += 1
		end
		if rank >= RANK_LUCKY then
			lucky += 1
		end
		if rank >= RANK_FANSIGN then
			fansign += 1
		end
		local g = ctx.Groups[album.Artist]
		if not g then
			g = { Members = {}, One = false }
			ctx.Groups[album.Artist] = g
		end
		local m = g.Members[memberKey]
		if not m then
			m = { Ranks = {}, Gold = false }
			g.Members[memberKey] = m
		end
		m.Ranks[rank] = true
		m.Gold = m.Gold or isGold
		if rarityKey == "oneofone" then
			g.One = true
		end
	end
	local albums = 0
	for _, artist in Albums.PullArtists() do
		for _, album in Albums.PullAlbums(artist) do
			if Albums.Complete(cards, album) then
				albums += 1
			end
		end
	end
	local stars = 0
	for _, value in mastery do
		stars += Mastery.Stars(value)
	end
	ctx.Stats.Unique, ctx.Stats.Gold, ctx.Stats.Lucky, ctx.Stats.Fansign = unique, gold, lucky, fansign
	ctx.Stats.Albums, ctx.Stats.Stars = albums, stars
	return ctx
end

-- [[ Milestones ]]

function Achievements.Track(id: string): Track?
	return tracksById[id]
end

function Achievements.Tracks(): { Track }
	return Constants.TRACKS
end

-- "Pack Opener III"
function Achievements.TierName(track: Track, tier: number): string
	return `{track.Name} {Constants.ROMAN[tier] or tostring(tier)}`
end

-- "Open 1,000 packs"
function Achievements.TierText(track: Track, tier: number): string
	local need = track.Tiers[math.clamp(tier, 1, #track.Tiers)].Need
	if need == 1 and (track :: any).One then
		return (track :: any).One
	end
	local s = tostring(need):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	s = s:gsub("^,", "")
	return (string.gsub(track.Text, "{n}", s))
end

-- a track's state: the next tier to claim (Tier; Done once every tier is claimed: Tier = the last),
-- its Need, your Have, Ready (Have ≥ Need and not claimed), and that tier's Coins / Points
function Achievements.TrackState(track: Track, ctx: any): any
	local claimed = ctx.Claimed.Tiers[track.Id] or 0
	local done = claimed >= #track.Tiers
	local tier = math.min(claimed + 1, #track.Tiers)
	local t = track.Tiers[tier]
	local have = ctx.Stats[track.Stat] or 0
	return {
		Tier = tier,
		Claimed = claimed,
		Need = t.Need,
		Have = have,
		Ready = not done and have >= t.Need,
		Done = done,
		Coins = t.Coins,
		Points = t.Points,
	}
end

-- [[ Groups ]]

local groupCache: { [string]: { Def } } = {}
local defs: { [string]: Def } = {}

-- every member key in a group (any album), with the name to show
local function groupMembers(artist: string): ({ string }, { [string]: string })
	local keys, names = {}, {}
	for _, album in Albums.PullAlbums(artist) do
		for _, member in album.Members do
			if not names[member.Key] then
				names[member.Key] = member.Name
				table.insert(keys, member.Key)
			end
		end
	end
	return keys, names
end

function Achievements.ForGroup(artist: string): { Def }
	local cached = groupCache[artist]
	if cached then
		return cached
	end
	local out: { Def } = {}
	local function add(def: Def)
		table.insert(out, def)
		defs[def.Id] = def
	end
	local G = Constants.GROUP
	for _, album in Albums.PullAlbums(artist) do
		add({ Id = "A:" .. album.Id, Kind = "Album", Artist = artist, Album = album.Id, Name = album.Name, Text = "Own every member of the album", Icon = "Album", Colour = "9ED8F5", Need = #album.Members, Coins = G.Album.Coins, Points = G.Album.Points })
	end
	local keys, names = groupMembers(artist)
	add({ Id = "G:" .. artist, Kind = "Gold", Artist = artist, Name = "Golden Generation", Text = "Every member with a card at Gold", Icon = "Medal", Colour = "FFE07A", Need = #keys, Coins = G.Gold.Coins, Points = G.Gold.Points })
	for _, key in keys do
		local name = string.upper(names[key])
		add({ Id = `M:{artist}|{key}`, Kind = "Member", Artist = artist, Member = key, Name = `{name} Collector`, Text = `Every rarity of {name}, up to Signed Polaroid`, Icon = "Person", Colour = "B9A6FF", Need = MEMBER_RARITIES, Coins = G.Member.Coins, Points = G.Member.Points })
	end
	add({ Id = "O:" .. artist, Kind = "One", Artist = artist, Name = "One and Only", Text = `Own a {artist} One of One`, Icon = "OneOfOne", Colour = "FF5A4E", Need = 1, Coins = G.One.Coins, Points = G.One.Points })
	groupCache[artist] = out
	return out
end

function Achievements.GroupHave(def: Def, ctx: any): number
	local g = ctx.Groups[def.Artist]
	if def.Kind == "Album" then
		local album = Albums.Get(def.Album :: string)
		if not album then
			return 0
		end
		local have = 0
		for _, member in album.Members do
			if Albums.Best(ctx.Cards, album, member.Key) then
				have += 1
			end
		end
		return have
	elseif not g then
		return 0
	elseif def.Kind == "Gold" then
		local have = 0
		for _, m in g.Members do
			if m.Gold then
				have += 1
			end
		end
		return have
	elseif def.Kind == "Member" then
		local m = g.Members[def.Member :: string]
		local have = 0
		if m then
			for rank in m.Ranks do
				if rank <= RANK_TOP then
					have += 1
				end
			end
		end
		return have
	elseif def.Kind == "One" then
		return if g.One then 1 else 0
	end
	return 0
end

-- a group's achievements claimed / total
function Achievements.GroupCounts(artist: string, ctx: any): (number, number)
	local list = Achievements.ForGroup(artist)
	local have = 0
	for _, def in list do
		if ctx.Claimed.Done[def.Id] then
			have += 1
		end
	end
	return have, #list
end

-- [[ Everything ]]

-- a group def or a track ("T:<track id>")
function Achievements.Get(id: string): any
	if string.sub(id, 1, 2) == "T:" then
		return tracksById[string.sub(id, 3)]
	end
	if not defs[id] then
		-- build the group it belongs to (its artist is in the id)
		local kind, rest = string.match(id, "^(%a):(.+)$")
		local artist = if kind == "M" then string.match(rest or "", "^(.-)|") elseif kind == "A" then (function()
			local album = Albums.Get(rest or "")
			return album and album.Artist
		end)() else rest
		if artist then
			Achievements.ForGroup(artist)
		end
	end
	return defs[id]
end

-- ids ready to claim: tracks (their next tier), then group achievements
function Achievements.Claimable(ctx: any): { string }
	local out = {}
	for _, track in Constants.TRACKS do
		if Achievements.TrackState(track, ctx).Ready then
			table.insert(out, "T:" .. track.Id)
		end
	end
	for artist in ctx.Groups do
		if not Albums.Pullable(artist) then
			continue
		end
		for _, def in Achievements.ForGroup(artist) do
			if not ctx.Claimed.Done[def.Id] and Achievements.GroupHave(def, ctx) >= def.Need then
				table.insert(out, def.Id)
			end
		end
	end
	return out
end

-- (achievements claimed, how many there are): every tier of every track, every group achievement
function Achievements.Counts(ctx: any): (number, number)
	local claimed, total = 0, 0
	for _, track in Constants.TRACKS do
		total += #track.Tiers
		claimed += math.min(ctx.Claimed.Tiers[track.Id] or 0, #track.Tiers)
	end
	for _, artist in Albums.PullArtists() do
		local have, n = Achievements.GroupCounts(artist, ctx)
		claimed += have
		total += n
	end
	return claimed, total
end

-- what one claim pays: (coins, points), or nil when it isn't ready (or is claimed)
function Achievements.Payout(id: string, ctx: any): (number?, number?)
	local def = Achievements.Get(id)
	if not def then
		return nil, nil
	end
	if string.sub(id, 1, 2) == "T:" then
		local state = Achievements.TrackState(def, ctx)
		if not state.Ready then
			return nil, nil
		end
		return state.Coins, state.Points
	end
	if ctx.Claimed.Done[id] or Achievements.GroupHave(def, ctx) < def.Need then
		return nil, nil
	end
	return def.Coins, def.Points
end

Achievements.ICONS = Constants.ICONS
Achievements.CATEGORIES = Constants.CATEGORIES

return Achievements
