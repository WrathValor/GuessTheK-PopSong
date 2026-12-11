--| MomentService
-- Unseal moments (design board "114 · Unseal moments", Constants/MomentConstants): a big pull or
-- a finished album is a moment for the whole server. The clients draw it all
-- (InterfaceController/Controllers/MomentsController): the banner, the spotlight, the hearts.
--   MomentService.Pull(player, rarity) -> id?   Engine/AlbumService, before it announces a new
--                                               card pulled here: a moment id for the "Pull"
--                                               packet (Moment = id) when the rarity takes cheers
--   MomentService.Album(player, albumId, cards) an album filled for the first time (its set bonus
--                                               just paid): MomentRemote to everyone
--                                               { Message = "Album", UserId, Name, Album, Artist,
--                                               Of, Cards = up to ALBUM_CARDS card ids }
-- Cheers: MomentRemote { Action = "Cheer", Id } from anyone in the server but the player, once
-- each, while the moment is live (its Spotlight + CHEER_GRACE). Each one goes to everyone:
-- { Message = "Cheer", Id, UserId = the player's, Count }. Finished albums take no cheers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local MomentConstants = require(ReplicatedStorage.Constants.MomentConstants)

local MomentRemote = Bridgenet.ReferenceBridge("MomentRemote")

local MomentService = {}

type Moment = { UserId: number, Ends: number, Count: number, Cheered: { [number]: boolean } }

local moments: { [string]: Moment } = {}
local made = 0

-- drops moments past their cheering time
local function sweep()
	local now = os.clock()
	for id, m in moments do
		if now > m.Ends then
			moments[id] = nil
		end
	end
end

function MomentService.Pull(player: Player, rarity: string): string?
	local tier = MomentConstants.TIERS[rarity]
	if not (tier and tier.Cheer) then
		return nil
	end
	sweep()
	made += 1
	local id = `{player.UserId}-{made}`
	moments[id] = {
		UserId = player.UserId,
		Ends = os.clock() + (tier.Spotlight or 0) + MomentConstants.CHEER_GRACE,
		Count = 0,
		Cheered = {},
	}
	return id
end

function MomentService.Album(player: Player, albumId: string, cards: { [string]: number })
	local album = Albums.Get(albumId)
	if not album then
		return
	end
	local list = {}
	for _, member in album.Members do
		local id = Albums.Best(cards, album, member.Key)
		if id then
			table.insert(list, id)
		end
		if #list >= MomentConstants.ALBUM_CARDS then
			break
		end
	end
	MomentRemote:Fire(Bridgenet.AllPlayers(), {
		Message = "Album",
		UserId = player.UserId,
		Name = player.DisplayName,
		Album = album.Name,
		Artist = album.Artist,
		Of = #album.Members,
		Cards = list,
	})
end

local function cheer(player: Player, packet: any)
	if type(packet) ~= "table" or type(packet.Id) ~= "string" then
		return
	end
	local m = moments[packet.Id]
	if not m or os.clock() > m.Ends or m.UserId == player.UserId or m.Cheered[player.UserId] then
		return
	end
	if not Players:GetPlayerByUserId(m.UserId) then
		return
	end
	m.Cheered[player.UserId] = true
	m.Count += 1
	MomentRemote:Fire(Bridgenet.AllPlayers(), { Message = "Cheer", Id = packet.Id, UserId = m.UserId, Count = m.Count, From = player.UserId })
end

function MomentService.Start()
	MomentRemote:Connect(function(player: Player, packet: any)
		if type(packet) == "table" and packet.Action == "Cheer" then
			cheer(player, packet)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for id, m in moments do
			if m.UserId == player.UserId then
				moments[id] = nil
			end
		end
	end)
end

return MomentService
