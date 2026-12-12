--| Upgrades
-- The Shop's coin upgrades (design board "50 · Shop rework · tabs + Upgrades"; the curves are
-- the Upgrades tab of assets/KPOPPED_Economy.xlsx). Small steps, lots of levels: level n costs
-- Base × Growth^(n-1) coins, rounded to 10. Levels are saved in Inventory.ShopUpgrades (key →
-- level) and bought through ShopRemote "Upgrade" (Engine/ShopService). Same API on both sides.
-- (Not Inventory.Upgrades: that's the old card-upgrade count.)
--   Upgrades.LIST                every one, in shop order: { Key, Name, Line, Max, Base, Growth, Colour,
--                                Group? }: no Group = Binder + packs, Group "Street" = Street finds
--   Upgrades.Get(key)            one of them
--   Upgrades.Levels(data)        key → level (0 when not bought) from a player's data:
--                                PlayerData.Server data or PlayerData.Client
--   Upgrades.Cost(key, level)    coins for the level after `level`, nil once maxed
-- What each one does (lv = a Levels table, nil = none bought):
--   PinSlots(lv)       Slots    pinned cards that earn: PIN_SLOTS + 1 a level (3 → 5)
--   Payout(lv)         Payout   × on every pinned card: +2% a level (+50% at 25)
--   CapSeconds(lv)     Storage  how long the binder keeps earning: BINDER_CAP_SECONDS + 30 min a level (8 h → 14 h)
--   StashCap(lv)       Stash    free packs saved up: FREE_PACK_CAP + 1 a level (6 → 12)
--   RefillSeconds(lv)  Refill   a free pack refills every FREE_PACK_SECONDS − 2 min a level (25 → 13 min)
--   Luck(lv)           Luck     Lucky Draw and up × (1 + 1% a level, +25% at 25); Standard takes the difference
-- Street finds (board 126 · Street finds upgrades; Engine/PickupService, Client/Pickups):
--   Finds(lv)          Finds    street pickups out at once: PickupConstants.LIVE + 1 a level (5 → 15)
--   RespawnScale(lv)   Respawn  × on the wait before a new one: −10% a level (20–40 s → 10–20 s)
--   Grab(lv)           Magnet   studs you collect from: PickupConstants.GRAB + 1 a level (5 → 10)
--   RareScale(lv)      Lucky Finds  × on the card / ticket / pack weights: +10% a level (×2 at 10);
--                                coins take the difference
-- Levels also carries the card upgrades (Modules/Library/CardUps): lv.CardUps (card id → its
-- saved upgrades, so Albums.Rate adds each pinned card's Earn) and lv.StaminaHours (the best
-- pinned card's Stamina, added to CapSeconds).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AlbumConstants = require(ReplicatedStorage.Constants.AlbumConstants)
local CardUpConstants = require(ReplicatedStorage.Constants.CardUpConstants)
local PickupConstants = require(ReplicatedStorage.Constants.PickupConstants)

export type Upgrade = { Key: string, Name: string, Line: string, Max: number, Base: number, Growth: number, Colour: string, Group: string? }
export type Levels = { [string]: number }

local Upgrades = {}

-- 1 Dec 2026: every Base ×3. Duels pay ~3× more coins now (~82 a game), so upgrades cost ×3
-- to take about as long as before.
Upgrades.LIST = table.freeze({
	table.freeze({ Key = "Slots", Name = "Slots", Line = "More pinned cards earn more an hour", Max = 2, Base = 15000, Growth = 5, Colour = "FFE07A" }),
	table.freeze({ Key = "Payout", Name = "Payout", Line = "+2% on every pinned card, each level", Max = 25, Base = 800, Growth = 1.12, Colour = "A7E9B8" }),
	table.freeze({ Key = "Storage", Name = "Storage", Line = "+30 min of earning while you're away", Max = 12, Base = 900, Growth = 1.25, Colour = "9ED8F5" }),
	table.freeze({ Key = "Stash", Name = "Stash", Line = "+1 free pack saved up", Max = 6, Base = 4000, Growth = 1.3, Colour = "FF9EC4" }),
	table.freeze({ Key = "Refill", Name = "Refill", Line = "A free pack refills 2 min sooner", Max = 6, Base = 1500, Growth = 1.3, Colour = "B9A6FF" }),
	table.freeze({ Key = "Luck", Name = "Luck", Line = "Lucky Draw and up 1% more likely, each level", Max = 25, Base = 1000, Growth = 1.1, Colour = "FFE07A" }),
	-- Street finds (7 Dec 2026, board 126): cheap first levels, ~76k for all four. No upgrade makes
	-- the amounts bigger: street coins stay small.
	table.freeze({ Key = "Finds", Name = "Finds", Line = "+1 street find out at once", Max = 10, Base = 600, Growth = 1.3, Colour = "FFE07A", Group = "Street" }),
	table.freeze({ Key = "Respawn", Name = "Respawn", Line = "New finds turn up 10% sooner", Max = 5, Base = 800, Growth = 1.5, Colour = "9ED8F5", Group = "Street" }),
	table.freeze({ Key = "Magnet", Name = "Magnet", Line = "Grab finds from 1 stud further", Max = 5, Base = 500, Growth = 1.5, Colour = "A7E9B8", Group = "Street" }),
	table.freeze({ Key = "LuckyFinds", Name = "Lucky Finds", Line = "Cards, tickets and packs 10% more", Max = 10, Base = 1000, Growth = 1.25, Colour = "FF9EC4", Group = "Street" }),
})
-- (2 Dec 2026, rare-card simulation: Luck was +1% a level for 446,880 coins in all, about 4
-- months of a regular player's coins for a fifth off the wait. Still +1% a level (+25% at max: with
-- the +50% potion that's ×1.75 on Lucky Draw and up), but about 98,000 in all, ~40 days of a Mid
-- player's coins. (+2% a level was tried the same day and dropped: it doubled rares with a potion.)
-- Refill −5 → −2 min a level, now that a free pack comes every 25 min, not 2 h.)
-- (2 Dec 2026, upgrade review, assets/KPOPPED_Economy.xlsx: with pins about a third of a Mid
-- player's coins, Payout's 319k for +50% took ~770 days to pay back: Base 1,500 → 800, Growth
-- 1.15 → 1.12, ~107k in all. Refill only helps while online now that the bank fills in 2.5 h:
-- Base 6,000 → 1,500, ~19k in all. Stash Base 7,500 → 4,000, ~51k in all. Every upgrade maxed:
-- ~728k → ~430k, about six months of a Mid player's coins.)

local byKey: { [string]: Upgrade } = {}
for _, up in Upgrades.LIST do
	byKey[up.Key] = up
end

local PAYOUT_STEP = 0.02
local STORAGE_STEP = 30 * 60
local REFILL_STEP = 2 * 60
local LUCK_STEP = 0.01
local RESPAWN_STEP = 0.1
local RARE_STEP = 0.1

function Upgrades.Get(key: string): Upgrade?
	return byKey[key]
end

function Upgrades.Levels(data): Levels
	local out = {}
	local map = data and data.Inventory and data.Inventory.ShopUpgrades
	local saved = map and map.Get() or {}
	for _, up in Upgrades.LIST do
		out[up.Key] = math.clamp(math.floor(tonumber(saved[up.Key]) or 0), 0, up.Max)
	end
	-- the card upgrades (a table and a number riding along with the levels)
	local inv = data and data.Inventory
	local ok, ups = pcall(function()
		return inv.CardUps.Get()
	end)
	ups = if ok and type(ups) == "table" then ups else {}
	local okPins, pins = pcall(function()
		return inv.Pins.Get()
	end)
	local best, i = 0, 0
	local slots = math.min(AlbumConstants.PIN_SLOTS + out.Slots, AlbumConstants.PIN_SLOTS_MAX)
	for id in string.gmatch(if okPins and type(pins) == "string" then pins else "", "[^|]+") do
		i += 1
		if i > slots then
			break
		end
		local level = tonumber(string.match(ups[id] or "", "stamina:(%d+)")) or 0
		best = math.max(best, level)
	end
	;(out :: any).CardUps = ups
	out.StaminaHours = best * CardUpConstants.STAMINA_HOURS
	return out
end

function Upgrades.Cost(key: string, level: number): number?
	local up = byKey[key]
	if not up or level >= up.Max then
		return nil
	end
	local raw = up.Base * up.Growth ^ level
	return math.floor(raw / 10 + 0.5) * 10
end

local function lvl(lv: Levels?, key: string): number
	return lv and lv[key] or 0
end

function Upgrades.PinSlots(lv: Levels?): number
	return math.min(AlbumConstants.PIN_SLOTS + lvl(lv, "Slots"), AlbumConstants.PIN_SLOTS_MAX)
end

function Upgrades.Payout(lv: Levels?): number
	return 1 + PAYOUT_STEP * lvl(lv, "Payout")
end

function Upgrades.CapSeconds(lv: Levels?): number
	return AlbumConstants.BINDER_CAP_SECONDS + STORAGE_STEP * lvl(lv, "Storage") + 3600 * lvl(lv, "StaminaHours")
end

function Upgrades.StashCap(lv: Levels?): number
	return AlbumConstants.FREE_PACK_CAP + lvl(lv, "Stash")
end

function Upgrades.RefillSeconds(lv: Levels?): number
	return AlbumConstants.FREE_PACK_SECONDS - REFILL_STEP * lvl(lv, "Refill")
end

function Upgrades.Luck(lv: Levels?): number
	return 1 + LUCK_STEP * lvl(lv, "Luck")
end

function Upgrades.Finds(lv: Levels?): number
	return PickupConstants.LIVE + lvl(lv, "Finds")
end

function Upgrades.RespawnScale(lv: Levels?): number
	return 1 - RESPAWN_STEP * lvl(lv, "Respawn")
end

function Upgrades.Grab(lv: Levels?): number
	return PickupConstants.GRAB + lvl(lv, "Magnet")
end

function Upgrades.RareScale(lv: Levels?): number
	return 1 + RARE_STEP * lvl(lv, "LuckyFinds")
end

-- "Lv 7 / 25" style text for a level ("MAX" once maxed)
function Upgrades.LevelText(key: string, level: number): string
	local up = byKey[key]
	if not up then
		return ""
	end
	return if level >= up.Max then "MAX" else `Lv {level} / {up.Max}`
end

-- what this level gives ("4 slots", "+14%", "8 h 30", "9 packs", "Every 1 h 30 min", "+9%");
-- short = the bare number for the "→ next" side ("5", "9", "1 h 55")
local function hm(seconds: number): string
	local h, m = seconds // 3600, (seconds % 3600) // 60
	if m == 0 then
		return `{h} h`
	end
	return if h > 0 then `{h} h {m}` else `{m} min`
end
function Upgrades.Effect(key: string, level: number, short: boolean?): string
	local lv = { [key] = level }
	if key == "Slots" then
		return if short then tostring(Upgrades.PinSlots(lv)) else `{Upgrades.PinSlots(lv)} slots`
	elseif key == "Payout" then
		return `+{level * 2}%`
	elseif key == "Storage" then
		return hm(Upgrades.CapSeconds(lv))
	elseif key == "Stash" then
		return if short then tostring(Upgrades.StashCap(lv)) else `{Upgrades.StashCap(lv)} packs`
	elseif key == "Refill" then
		local t = hm(Upgrades.RefillSeconds(lv))
		if short then
			return t
		end
		return if string.find(t, " h %d") then `Every {t} min` else `Every {t}`
	elseif key == "Luck" then
		return `+{math.floor(LUCK_STEP * 100 * level + 0.5)}%`
	elseif key == "Finds" then
		return if short then tostring(Upgrades.Finds(lv)) else `{Upgrades.Finds(lv)} out`
	elseif key == "Respawn" then
		local k = Upgrades.RespawnScale(lv)
		return `{math.floor(PickupConstants.RESPAWN[1] * k + 0.5)}–{math.floor(PickupConstants.RESPAWN[2] * k + 0.5)} s`
	elseif key == "Magnet" then
		return if short then tostring(Upgrades.Grab(lv)) else `{Upgrades.Grab(lv)} studs`
	elseif key == "LuckyFinds" then
		local k = Upgrades.RareScale(lv)
		return if k % 1 == 0 then `×{k}` else string.format("×%.1f", k)
	end
	return ""
end
Upgrades.HoursText = hm

return Upgrades
