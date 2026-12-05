--| PullFeed
-- Posts this server's rare pulls to the Discord #rare-pulls channel through a webhook (design
-- board "90c · Discord #rare-pulls feed"). Engine/AlbumService calls Post with the same packet
-- it announces in chat (Client/PullChat); only new cards of AlbumConstants.PULL_FEED.Rarities
-- are posted, and only by the server they were pulled in (the cross-server copies aren't).
-- Each embed (like SHUFFLED's feed): the player's headshot + name on top, the card in big bold,
-- Rarity / Serial / Chance, the album, and the card drawn like in game as the picture (design
-- board "90d"). Pictures come from our Worker (PULL_FEED.ImageHost, tools/cloudflare/webhook-
-- proxy), which looks Roblox images up and draws the card for Discord.
--   Lucky Draw / Fansign / Polaroid → the embed in the rarity's colour
--   One of One                      → "A One of One just left the vault!" + the embed (no pings, ever)
-- Before posting, the server fetches the card picture once (warm), so the Worker has drawn and
-- kept it before Discord asks.
-- Posts wait in a queue and go out one every PULL_FEED.Gap seconds, so a burst of pulls never
-- floods the webhook; past PULL_FEED.Queue waiting, new ones are dropped.
-- The webhook URL is a Secret (PULL_FEED.SecretName), never written in the code. Only the
-- player's display name goes out, nothing else about them.
--   PullFeed.Post(packet)   -- { UserId, Name, Card, Member, Artist, Album?, Rarity, Serial?, Level?, More? }

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)

local FEED = AlbumConstants.PULL_FEED

-- each rarity's headline and embed colour (the Rarities sheet's colours, as Discord wants them)
local LOOK = {
	luckydraw = { Name = "LUCKY DRAW", Colour = 0xE8C15A },
	fansign = { Name = "FANSIGN BENEFIT", Colour = 0xFF9EC4 },
	polaroid = { Name = "SIGNED POLAROID", Colour = 0xF2C94C },
	oneofone = { Name = "ONE OF ONE", Colour = 0xB9A6FF },
}

local PullFeed = {}

local queue: { any } = {}
local running = false
local warned = false

-- the webhook's Secret, or nil (with one warning) when it isn't set up
local function webhook(): any
	local ok, secret = pcall(HttpService.GetSecret, HttpService, FEED.SecretName)
	if not ok then
		if not warned then
			warned = true
			warn("[PullFeed] no webhook in Secrets:", FEED.SecretName, secret)
		end
		return nil
	end
	return secret
end

-- "rbxassetid://123" (or a bare number) → "123", or nil
local function assetId(art: any): string?
	return if type(art) == "string" then string.match(art, "(%d+)%s*$") else nil
end

-- 0.0001 → "0.01% a card (1 in 10,000)"
local function chance(odds: number): string
	local pct = odds * 100
	local text = if pct >= 1 then string.format("%.1f%%", pct) else string.format("%.2f%%", pct)
	local one = math.floor(1 / odds + 0.5)
	local digits = tostring(one):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return `{text} a card (1 in {digits})`
end

-- a pull packet → the webhook body
local function body(packet): { [string]: any }
	local look = LOOK[packet.Rarity]
	local host = FEED.ImageHost
	local who = tostring(packet.Name or "Someone")
	local card = Albums.Card(tostring(packet.Card or ""))
	local rarity = Albums.Rarity(packet.Rarity)
	local serial = tonumber(packet.Serial)
	local fields = {
		{ name = "Rarity", value = rarity and rarity.Name or look.Name, inline = true },
	}
	if packet.Rarity == "oneofone" then
		table.insert(fields, { name = "Serial", value = "#1/1", inline = true })
	elseif serial then
		table.insert(fields, { name = "Serial", value = `#{serial}`, inline = true })
	end
	if rarity and rarity.Odds and rarity.Odds > 0 then
		table.insert(fields, { name = "Chance", value = chance(rarity.Odds), inline = true })
	end
	if packet.Level then
		table.insert(fields, { name = "Level", value = tostring(packet.Level), inline = true })
	end
	if tonumber(packet.More) then
		table.insert(fields, { name = "Same pack", value = `+{packet.More} more good pulls`, inline = true })
	end
	local embed = {
		author = {
			name = `{who} pulled`,
			icon_url = if tonumber(packet.UserId) then `{host}/avatar/{packet.UserId}.png` else nil,
		},
		title = `{packet.Member or "?"} · {packet.Artist or "?"}`,
		description = if packet.Album then `{look.Name} · *{packet.Album}*` else look.Name,
		color = look.Colour,
		fields = fields,
		footer = { text = "K-POPPED! on Roblox" },
		timestamp = DateTime.now():ToIsoDate(),
	}
	-- the card itself, drawn by the Worker like in game (frame, name, stamp, serial, photo)
	local photo = card and assetId(card.Member.Art)
	if photo then
		local q = {
			`i={photo}`,
			`m={HttpService:UrlEncode(tostring(packet.Member or ""))}`,
			`a={HttpService:UrlEncode(tostring(packet.Artist or ""))}`,
			`p={HttpService:UrlEncode(card.Member.Person or card.Member.Name)}`,
			`d={os.time()}`,
		}
		if packet.Rarity == "oneofone" then
			table.insert(q, "s=1")
		elseif serial then
			table.insert(q, `s={serial}`)
		end
		embed.image = { url = `{host}/render/{packet.Rarity}.png?{table.concat(q, "&")}` }
	end
	local out = {
		username = "K-POPPED! Pulls",
		embeds = { embed },
		allowed_mentions = { parse = {} },
	}
	if packet.Rarity == "oneofone" then
		out.content = "A One of One just left the vault!" -- (never a ping: allowed_mentions stays empty)
	end
	return out
end

-- asks the Worker for a picture until it answers (it draws the card on the first ask and keeps
-- it), so when Discord fetches it a moment later it's already made: Discord only tries once
local function warm(imageUrl: string?)
	if not imageUrl then
		return
	end
	for _ = 1, 3 do
		local ok, res = pcall(HttpService.RequestAsync, HttpService, { Url = imageUrl, Method = "GET" })
		if ok and res.Success then
			return
		end
		task.wait(1)
	end
	warn("[PullFeed] the Worker couldn't draw", imageUrl)
end

local function send(packet)
	local url = webhook()
	if not url then
		return
	end
	local payload = body(packet)
	local embed = payload.embeds[1]
	warm(embed.image and embed.image.url)
	warm(embed.author and embed.author.icon_url)
	local ok, res = pcall(HttpService.RequestAsync, HttpService, {
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(payload),
	})
	if not ok then
		warn("[PullFeed] post failed:", res)
	elseif not res.Success then
		warn("[PullFeed] webhook answered", res.StatusCode, res.Body)
	end
end

local function run()
	running = true
	while #queue > 0 do
		send(table.remove(queue, 1))
		task.wait(FEED.Gap)
	end
	running = false
end

function PullFeed.Post(packet)
	if type(packet) ~= "table" or not LOOK[packet.Rarity] or not FEED.Rarities[packet.Rarity] then
		return
	end
	if RunService:IsStudio() and not FEED.Studio then
		return
	end
	if #queue >= FEED.Queue then
		return -- (a burst: drop it rather than fall minutes behind)
	end
	table.insert(queue, packet)
	if not running then
		task.spawn(run)
	end
end

return PullFeed
