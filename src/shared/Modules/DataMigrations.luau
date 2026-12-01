--| DataMigrations
-- One-off fixes to saved player data (Modules/PlayerData passes this as Scribe's Migrations).
-- Scribe runs each step once per profile, in order, when the profile loads, then stamps the
-- profile's version, so a step never runs twice for the same player. Fail closed: a step that
-- errors keeps the old data untouched and the player can't join (nothing half-fixed is saved).
--
-- A step gets the RAW saved table, after Scribe has filled in any missing fields:
--   • a Scribe.SetOf is a plain array of ids (kept sorted)
--   • a Scribe.MapOf is a plain { [key] = value } table
--   • nothing here goes through Scribe's checks, so keep every value the declared type
--
-- Adding one: write the next number ([3] …). Never edit, reorder or remove a step that has
-- shipped; profiles already past it won't run it again. Tested in tests/DataMigrations.spec.
--
-- Rolling out: a server running OLD code kicks a player whose profile is a newer version
-- (Scribe's default), so publish with "Migrate to latest update" / restart servers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)

-- [[ Raw SetOf helpers ]]

local function has(list: { string }, id: string): boolean
	return table.find(list, id) ~= nil
end

local function add(list: { string }, id: string)
	if not table.find(list, id) then
		table.insert(list, id)
		table.sort(list)
	end
end

local function remove(list: { string }, id: string)
	local i = table.find(list, id)
	if i then
		table.remove(list, i)
	end
end

-- [[ Steps ]]

local Migrations = {}

-- [2] (was run on every join in Engine/DataService)
--   • sets bought before stages + mics were split: own each owned set's stage + mic piece
--   • the pre-season's banners, photocards and title were called S1 before they became S0:
--     move anything saved under the old names (owned, worn, and the title's tier)
Migrations[2] = function(data)
	local inv = data.Inventory

	for _, set in ShopCatalog.Sets do
		if has(inv.Sets, set.Id) then
			local stage, mic = ShopCatalog.SetPieces(set)
			add(inv.Stages, stage.Id)
			add(inv.Mics, mic.Id)
		end
	end

	for _, kind in { "Comeback", "Glow", "Star", "Icon", "Legend" } do
		local old, new = "S1" .. kind, "S0" .. kind
		for _, list in { inv.Banners, inv.Photocards } do
			if has(list, old) then
				remove(list, old)
				add(list, new)
			end
		end
		if inv.Banner == old then
			inv.Banner = new
		end
		if inv.Photocard == old then
			inv.Photocard = new
		end
	end

	local oldTitle, newTitle = "S1 Comeback", "S0 Comeback"
	if has(inv.Titles, oldTitle) then
		remove(inv.Titles, oldTitle)
		add(inv.Titles, newTitle)
		local tier = inv.TitleTiers[oldTitle] or 0
		if tier > (inv.TitleTiers[newTitle] or 0) then
			inv.TitleTiers[newTitle] = tier
		end
		inv.TitleTiers[oldTitle] = nil
		if inv.Title == oldTitle then
			inv.Title = newTitle
		end
	end
end

-- [3] LNGSHOT - Masterpiece came out of the library (it had the wrong audio). Anyone who owned
-- it (pulled from a roll or bought) gets REMOVED_REFUND coins back, once, however many copies;
-- the song goes from their cards, copies, the legacy Index, their showcase and their
-- background music. (Its pack, Shotties, is complete or not by the songs left: nothing to do.)
-- (only number keys in Migrations: Scribe reads every key as a step)
local REMOVED_SONGS = { "Masterpiece - LNGSHOT" }
local REMOVED_REFUND = 150
Migrations[3] = function(data)
	local inv = data.Inventory
	for _, id in REMOVED_SONGS do
		local owned = has(inv.Songs, id) or (inv.Copies[id] or 0) > 0
		remove(inv.Songs, id)
		remove(inv.Index, id)
		inv.Copies[id] = nil
		if owned then
			data.Currencies.Won += REMOVED_REFUND
		end
		local profile = data.Profile
		for slot, song in profile.Showcase do
			if song == id then
				profile.Showcase[slot] = ""
			end
		end
		if profile.BgMusic == id then
			profile.BgMusic = ""
		end
		local guesses = data.DailySong.Guesses
		for i, guess in guesses do
			if guess == id then
				guesses[i] = "" -- (today's guesses only: shown as a skip)
			end
		end
	end
end

-- [4] K-POPPED!: the song collection becomes coins + roll tickets, held card upgrades become
-- coins, and the song showcase / background song / song packs are cleared (Modules/KPoppedMigration
-- has the numbers and keeps the record for the "WELCOME BACK" card). Brand-new profiles skip it
-- (Scribe stamps them at the latest version).
Migrations[4] = require(script.Parent.KPoppedMigration).Step

return Migrations
