--| MemberProfiles
-- Hand-written stat profiles for Agency mode's 8 first-pick groups (design doc "Four stats per
-- card"). Read by AgencyStats.Profile; every other member keeps a seeded profile.
--   PROFILES   "<Artist>|<member>" (Albums artist name, member Base or Key) → the four stats,
--              best first. AgencyConstants.PROFILE.Ranked gives each place its share of the total.
--   SOLO       a soloist's own artist that is a member below ("KARINA|karina" → aespa's Karina),
--              so the same person has the same profile on every card
-- How they were written (9 Dec 2026): from each member's group positions as fans list them
-- (kprofiles, the fandom wikis). Main / lead vocal → Vocal, main / lead dancer → Dance, visual /
-- face of the group → Visual, rapper / leader / centre / variety → Charm (stage presence).
-- NewJeans and LE SSERAFIM have no official positions besides a leader, so theirs follow the fan
-- consensus. Fans will argue: change the order here, nothing is saved per player.

local MemberProfiles = {}

local V, D, Vi, C = "Vocal", "Dance", "Visual", "Charm"

MemberProfiles.PROFILES = table.freeze({
	-- aespa
	["aespa|karina"] = { D, Vi, C, V }, -- leader, main dancer, lead rapper, centre
	["aespa|winter"] = { V, Vi, D, C }, -- main vocal, lead dancer, visual
	["aespa|giselle"] = { C, V, Vi, D }, -- main rapper, sub vocal
	["aespa|ningning"] = { V, C, Vi, D }, -- main vocal, maknae
	-- BLACKPINK
	["BLACKPINK|jisoo"] = { Vi, V, C, D }, -- visual, lead vocal
	["BLACKPINK|jennie"] = { C, V, Vi, D }, -- main rapper, lead vocal
	["BLACKPINK|rose"] = { V, D, Vi, C }, -- main vocal, lead dancer
	["BLACKPINK|lisa"] = { D, C, Vi, V }, -- main dancer, lead rapper
	-- TWICE
	["TWICE|nayeon"] = { V, C, Vi, D }, -- lead vocal, centre
	["TWICE|jeongyeon"] = { V, C, D, Vi }, -- lead vocal
	["TWICE|momo"] = { D, C, Vi, V }, -- main dancer
	["TWICE|sana"] = { C, Vi, V, D }, -- sub vocal, the charm
	["TWICE|jihyo"] = { V, C, D, Vi }, -- leader, main vocal
	["TWICE|mina"] = { D, Vi, V, C }, -- main dancer
	["TWICE|dahyun"] = { C, Vi, D, V }, -- lead rapper, variety
	["TWICE|chaeyoung"] = { C, V, D, Vi }, -- main rapper
	["TWICE|tzuyu"] = { Vi, D, C, V }, -- visual, lead dancer
	-- NewJeans (no official positions)
	["NewJeans|minji"] = { Vi, C, V, D },
	["NewJeans|hanni"] = { V, C, D, Vi },
	["NewJeans|danielle"] = { C, V, Vi, D },
	["NewJeans|haerin"] = { D, Vi, C, V },
	["NewJeans|hyein"] = { D, C, V, Vi },
	-- IVE
	["IVE|yujin"] = { D, C, V, Vi }, -- leader, main dancer
	["IVE|gaeul"] = { D, C, Vi, V }, -- main dancer, lead rapper
	["IVE|rei"] = { C, Vi, V, D }, -- rapper
	["IVE|wonyoung"] = { Vi, C, V, D }, -- centre, visual
	["IVE|liz"] = { V, Vi, C, D }, -- main vocal
	["IVE|leeseo"] = { V, D, C, Vi }, -- vocal, maknae
	-- LE SSERAFIM (leader only official)
	["LE SSERAFIM|chaewon"] = { V, C, D, Vi }, -- leader
	["LE SSERAFIM|sakura"] = { C, Vi, V, D },
	["LE SSERAFIM|yunjin"] = { V, C, D, Vi }, -- main vocal
	["LE SSERAFIM|kazuha"] = { D, Vi, C, V }, -- main dancer, rapper
	["LE SSERAFIM|eunchae"] = { D, C, V, Vi }, -- maknae
	-- BTS
	["BTS|rm"] = { C, V, Vi, D }, -- leader, main rapper
	["BTS|jin"] = { Vi, V, C, D }, -- visual, vocal
	["BTS|suga"] = { C, V, D, Vi }, -- lead rapper
	["BTS|jhope"] = { D, C, V, Vi }, -- main dancer, rapper
	["BTS|jimin"] = { D, V, Vi, C }, -- main dancer, lead vocal
	["BTS|v"] = { Vi, V, C, D }, -- vocal, visual
	["BTS|jungkook"] = { V, D, C, Vi }, -- main vocal, lead dancer, centre
	-- Stray Kids
	["Stray Kids|bangchan"] = { C, V, D, Vi }, -- leader, producer
	["Stray Kids|leeknow"] = { D, Vi, V, C }, -- main dancer
	["Stray Kids|changbin"] = { C, D, V, Vi }, -- main rapper
	["Stray Kids|hyunjin"] = { D, Vi, C, V }, -- main dancer, rapper, visual
	["Stray Kids|han"] = { C, V, D, Vi }, -- main rapper, lead vocal
	["Stray Kids|felix"] = { D, C, Vi, V }, -- lead dancer, rapper
	["Stray Kids|seungmin"] = { V, Vi, C, D }, -- main vocal
	["Stray Kids|in"] = { V, C, Vi, D }, -- main vocal, maknae
})

MemberProfiles.SOLO = table.freeze({
	["KARINA|karina"] = "aespa|karina",
	["JISOO|jisoo"] = "BLACKPINK|jisoo",
	["LISA|lisa"] = "BLACKPINK|lisa",
	["NAYEON|nayeon"] = "TWICE|nayeon",
	["JIHYO|jihyo"] = "TWICE|jihyo",
	["SAKURA|sakura"] = "LE SSERAFIM|sakura",
	["JUNGKOOK|jungkook"] = "BTS|jungkook",
	["V|v"] = "BTS|v",
	["FELIX|felix"] = "Stray Kids|felix",
	["HYUNJIN|hyunjin"] = "Stray Kids|hyunjin",
})

-- a member's stats, best first, or nil (seeded)
function MemberProfiles.Order(personKey: string): { string }?
	return MemberProfiles.PROFILES[MemberProfiles.SOLO[personKey] or personKey]
end

return MemberProfiles
