--| ShopController
-- The shop (Interface.Frames.Shop, built in Studio from the "Shop v3" board, made full screen
-- by Build.FullScreen from boards 50 + 51): six tabs down the left (TABS: Featured, Upgrades,
-- Stage style, Profile style, Boosts + passes, Coins), each its own page. The sections below
-- all live in one scroll and each tab shows its own; Upgrades is a page of its own
-- (Shop:_fillUpgrades, Modules/Library/Upgrades). The order (design board "Money 4 · shop order for new players",
-- Shop:_order): a player without the Debut Pack sees it first, then the passes, then the
-- featured set; once it's bought the passes lead and the pack drops into "Bundles". Then the
-- Headliner (the featured bundle), "Bundles" (ShopCatalog.Bundles: tickets + upgrades +
-- coins), the four stage sets in the rotation, the stages + mic stands in the rotation, the
-- banners + photocards in the rotation (a set, or either half), roll tickets + card upgrades
-- (Robux bundles, the "Rolls" section), the coin bundles and the code box.
-- While the starter bonus runs (ShopCatalog.DebutPack.Bonus, Rewards.StarterAt) the Debut Pack
-- shows a 4th BONUS card (the extra roll tickets), "Bonus ends in …", and Buy sells the bonus
-- product at the same price. Coin bundles past the first wear "+n% MORE" (Money 5): how many
-- more coins per Robux than the smallest bundle, from the live prices.
-- Boost potions (ShopCatalog.Boosts) sit under the passes: 2× Coins / +50% Luck (2× XP retired), 30 min or 2 h; with
-- the 2× Coins pass the coin ones read "3× Coins" (they stack to 3×).
-- Gift mode ("Gifting 1–2"): "Send a gift" at the foot of the sidebar opens Shop.GiftPick
-- (players in this server), then the whole page buys for them: the header and buttons go pink,
-- what they already own reads "<name> has it", and buys go to GiftRemote (Engine/GiftService)
-- instead. The header's GiftTag (centre top) says who it's for; its ✕ leaves gift mode. Shop:StartGift(userId) jumps straight in
-- (the player card's GIFT).
-- Down the left, Panel.Sidebar's tabs each open their page (TABS, Shop:SetTab); ScrollTo opens
-- the tab a section is on first.
-- The VIP card's ⓘ opens Shop.Perks: the pass's perks from ShopCatalog
-- ("Money 12b") with a Get VIP button that prompts the pass.
-- Fills everything from ShopCatalog + the player's data;
-- purchases are only requests, the server (ShopService, RewardsService for codes) checks and
-- applies them. Open with Interface:Open("Shop", "Coins") to land on the coin bundles.

-- -------------------------------- Services -------------------------------- --
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")

-- --------------------------------- Imports -------------------------------- --
local Janitor = require(ReplicatedStorage.Packages.janitor)
local Promise = require(ReplicatedStorage.Packages.promise)
local Bridgenet = require(ReplicatedStorage.Packages.bridgenet2)
local PlayerData = require(ReplicatedStorage.Modules.PlayerData).Client
local ShopCatalog = require(ReplicatedStorage.Constants.ShopCatalog)
local CosmeticView = require(ReplicatedStorage.Modules.UI.CosmeticView)
local Sounds = require(ReplicatedStorage.Modules.Sounds)
local AnalyticsClient = require(ReplicatedStorage.Modules.AnalyticsClient)
local FrameTransition = require(ReplicatedStorage.Modules.UI.Animations.FrameTransition)
local ButtonScale = require(ReplicatedStorage.Modules.UI.Animations.ButtonScale)
local Juice = require(ReplicatedStorage.Modules.UI.Animations.Juice)
local Notify = require(ReplicatedStorage.Modules.UI.Notify)
local ShortOffer = require(script.Parent.ShortOfferController)
local UITypes = require(ReplicatedStorage.Types.UITypes)
local Prices = require(ReplicatedStorage.Modules.Prices)
local Albums = require(ReplicatedStorage.Modules.Library.Albums)
local Upgrades = require(ReplicatedStorage.Modules.Library.Upgrades)
local SeasonArt = require(ReplicatedStorage.Modules.UI.SeasonArt)
local SeasonConstants = require(ReplicatedStorage.Constants.SeasonConstants)

-- -------------------------------- Variables ------------------------------- --
local LOCAL_PLAYER = Players.LocalPlayer
local ShopRemote = Bridgenet.ReferenceBridge("ShopRemote")
local RewardsRemote = Bridgenet.ReferenceBridge("RewardsRemote")
local GiftRemote = Bridgenet.ReferenceBridge("GiftRemote")

local C = Color3.fromHex
local WHITE = C("FFFFFF")
local MINT = C("A7E9B8")
local GREY = C("EDE4D4")
local PINK = C("FF9EC4")
local RED = C("FF5A4E")

local Currencies = require(ReplicatedStorage.Constants.Currencies)
local COIN = Currencies.Coins.Icon
local ROBUX = "rbxassetid://83637405007021"

local SCROLL_TWEEN = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local ITEM_OWNED = { Stage = "Stages", Mic = "Mics" }
local ITEM_EQUIPPED = { Stage = "EquippedStage", Mic = "EquippedMic" }
local PASS_CARDS = { VIP = "VIP", DoubleCoins = "DoubleCoins", FlexCards = "FlexCards", SkipReveal = "SkipReveal" } -- card name → ShopCatalog pass id (SkipReveal: Build.SkipPassCard)
-- The Rolls section's card (instance name) → the currency its bundles sell. Card upgrades went
-- with the song Index. The "Tickets" card sells gen packs since 26 Nov 2026 (a whole gen pack
-- each, ShopCatalog.RollBundles); the section is still hidden in Studio (Visible = false).
local ROLL_CARDS = { Tickets = "GenPacks" } -- (one card the whole row: ×1 ×5 ×12 ×25 ×50)

local fmt = ShopCatalog.Format

-- ---------------------------------- Class --------------------------------- --
local Shop = {}
Shop.__index = Shop

function Shop.new()
	local self = setmetatable({}, Shop)
	self.Name = "Shop"
	self.Exclusive = true
	self.State = "Inactive" :: UITypes.ControllerState
	self._frame = nil :: any
	self._janitor = Janitor.new()
	return (self :: any) :: UITypes.Controller
end

-- --------------------------------- Helpers -------------------------------- --

local function owns(path, id: string): boolean
	local ok, has = pcall(path.Has, id)
	return ok and has == true
end

-- Gift mode: who the shop is buying for and what they own (GiftRemote "Owned"), or nil
type GiftState = {
	UserId: number,
	Name: string,
	Owned: { [string]: { [string]: boolean } }?, -- Passes / Sets / Stages / Mics / Banners / Photocards
	Debut: boolean,
	Bundles: { [string]: number },
	Note: string?, -- the Gifts screen's note, sent with coin gifts
	Away: boolean?, -- not in this server (what they own isn't known)
}
local gift: GiftState? = nil

local function giftOwns(key: string, id: string): boolean
	local owned = gift and gift.Owned
	return owned ~= nil and owned[key] ~= nil and owned[key][id] == true
end

-- what the page is checking ownership for: the gift's recipient in gift mode, else you
local function ownsSet(id: string): boolean
	if gift then
		return giftOwns("Sets", id)
	end
	return owns(PlayerData.Inventory.Sets, id)
end
local function ownsItem(kind: string, id: string): boolean
	local key = if kind == "Stage" then "Stages" else "Mics"
	if gift then
		return giftOwns(key, id)
	end
	return owns(PlayerData.Inventory[key], id)
end
local function ownsPass(id: string): boolean
	if gift then
		return giftOwns("Passes", id)
	end
	return owns(PlayerData.GamePasses, id)
end
local function hasDebut(): boolean
	local pack = ShopCatalog.DebutPack
	if not pack then
		return false
	end
	if gift then
		return gift.Debut
	end
	return owns(PlayerData.Rewards.Claimed, pack.Id)
end
local function hasIt(): string
	return if gift then `{gift.Name} has it` else "Owned"
end

-- Sets an action button (built with Icon + Label children): label, icon (Coin / Robux / none),
-- colour, and whether it can be pressed. Its <name>Shadow hides while it can't be pressed.
local function setButton(button: GuiButton, label: string, opts: { Icon: string?, Colour: Color3?, Enabled: boolean? })
	local lbl = button:FindFirstChild("Label") :: TextLabel
	local icon = button:FindFirstChild("Icon") :: ImageLabel
	lbl.Text = label
	icon.Visible = opts.Icon ~= nil
	if opts.Icon then
		icon.Image = opts.Icon
	end
	local enabled = opts.Enabled ~= false
	-- gift mode: every live price button is pink
	button.BackgroundColor3 = opts.Colour or (if gift and enabled then PINK else MINT)
	button.Active = enabled
	button.AutoButtonColor = false
	local shadow = button.Parent and button.Parent:FindFirstChild(button.Name .. "Shadow")
	if shadow then
		shadow.Visible = enabled
	end
end

-- a Robux button: the live price (Modules/Prices), "…" while it loads, "Soon" when off sale
-- or before the product exists (id 0)
local function setRobuxButton(button: GuiButton, kind: string, id: number?)
	if (id or 0) <= 0 then
		setButton(button, "Soon", { Colour = GREY, Enabled = false })
		return
	end
	local price, forSale = Prices.Get(kind, id)
	if price then
		setButton(button, fmt(price), { Icon = ROBUX })
	elseif forSale == nil then
		setButton(button, "…", { Enabled = false })
	else
		setButton(button, "Soon", { Colour = GREY, Enabled = false })
	end
end

-- A set counts as equipped while you wear both of its pieces.
local function setEquipped(set): boolean
	if gift then
		return false -- (what you wear doesn't matter when it's for someone else)
	end
	local stage, mic = ShopCatalog.SetPieces(set)
	return PlayerData.Inventory.EquippedStage.Get() == stage.Id and PlayerData.Inventory.EquippedMic.Get() == mic.Id
end

-- Buy / Equip / Equipped on a set's button
local function setSetButton(button: GuiButton, set)
	local owned = ownsSet(set.Id)
	if owned and gift then
		setButton(button, hasIt(), { Colour = GREY, Enabled = false })
	elseif owned and setEquipped(set) then
		setButton(button, "Equipped", { Colour = GREY, Enabled = false })
	elseif owned then
		setButton(button, "Equip", { Colour = WHITE })
	else
		setButton(button, fmt(set.Price), { Icon = COIN })
	end
end

local function paintRarity(art: Instance, rarity: string)
	local chip = art:FindFirstChild("Rarity") :: TextLabel?
	if chip then
		chip.Text = rarity
		chip.BackgroundColor3 = C(ShopCatalog.RARITY_COLOURS[rarity] or "FFFFFF")
	end
end

-- the PlayerData Products name of a Robux product (what Scribe gifts by)
local function productName(id: number): string?
	local pack = ShopCatalog.DebutPack
	if pack and (pack.ProductId == id or (pack.Bonus and pack.Bonus.ProductId == id)) then
		return pack.Id -- (a gift is always the plain pack: the starter bonus is the buyer's own)
	end
	for _, list in { ShopCatalog.CoinBundles, ShopCatalog.RollBundles, ShopCatalog.Bundles, ShopCatalog.Boosts } do
		for _, b in list do
			if b.ProductId == id then
				return b.Id
			end
		end
	end
	return nil
end

-- a Robux gift: Scribe opens the prompt; this purchase's own reveal stays off (GiftPrompt)
local function promptGift(name: string?)
	if not gift or not name then
		return
	end
	LOCAL_PLAYER:SetAttribute("GiftPrompt", os.clock())
	GiftRemote:Fire({ Action = "Robux", Product = name, To = gift.UserId })
end

local function promptPass(pass)
	if not pass then
		return
	end
	if gift then
		for _, g in ShopCatalog.PassGifts do
			if g.Pass == pass.Id then
				promptGift(g.Id)
			end
		end
		return
	end
	if (pass.GamePassId or 0) > 0 then
		MarketplaceService:PromptGamePassPurchase(LOCAL_PLAYER, pass.GamePassId)
	end
end

local function promptProduct(id: number?)
	if (id or 0) <= 0 then
		return
	end
	if gift then
		promptGift(productName(id :: number))
		return
	end
	MarketplaceService:PromptProductPurchase(LOCAL_PLAYER, id :: number)
end

-- seconds left on the Debut Pack's starter bonus (0 = none: not started, over, or off)
local function bonusLeft(): number
	local pack = ShopCatalog.DebutPack
	local bonus = pack and pack.Bonus
	if not bonus or (bonus.ProductId or 0) <= 0 then
		return 0
	end
	local ok, at = pcall(PlayerData.Rewards.StarterAt.Get)
	if not ok or type(at) ~= "number" or at <= 0 then
		return 0
	end
	return math.max(0, at + bonus.Hours * 3600 - workspace:GetServerTimeNow())
end

-- the section order, top to bottom (LayoutOrder = place in the list). The Debut Pack leads
-- until it's bought, then sits first in "Bundles".
local ORDER_NEW = { "Debut", "Featured", "Headliner", "PassesTitle", "Passes", "BoostsTitle", "Boosts", "BundlesTitle", "Bundles", "RollsTitle", "Rolls", "SetsTitle", "Sets", "PiecesTitle", "Pieces", "StyleTitle", "Style", "Coins", "CodesTitle", "Codes", "Thanks" }
local ORDER_OWNED = { "Featured", "Headliner", "PassesTitle", "Passes", "BoostsTitle", "Boosts", "BundlesTitle", "Debut", "Bundles", "RollsTitle", "Rolls", "SetsTitle", "Sets", "PiecesTitle", "Pieces", "StyleTitle", "Style", "Coins", "CodesTitle", "Codes", "Thanks" }

-- the sidebar's tabs (Panel.Sidebar, design boards 50 + 51), top to bottom. Each opens its own
-- page: the Scroll sections it lists (in the page's usual order, Shop:_order), or a page of
-- its own (Panel.Upgrades).
local TABS = {
	{ Tab = "Featured", Sections = { "Debut", "Headliner", "BundlesTitle", "Bundles", "RollsTitle", "Rolls" } },
	{ Tab = "Upgrades", Page = "Upgrades" },
	{ Tab = "Stage", Sections = { "Featured", "SetsTitle", "Sets", "PiecesTitle", "Pieces" } },
	{ Tab = "Profile", Sections = { "StyleTitle", "Style" } },
	{ Tab = "Boosts", Sections = { "PassesTitle", "Passes", "BoostsTitle", "Boosts" } },
	{ Tab = "Coins", Sections = { "Coins", "CodesTitle", "Codes", "Thanks" } },
}
-- the line under "Shop" for each tab
local TAB_LINES = {
	Featured = "Packs, bundles and pack tickets",
	Upgrades = "Upgrades last for good · Slots can be bought with Robux too",
	Stage = "Stage sets, stages and mics in the rotation",
	Profile = "Banners and photocards",
	Boosts = "VIP, 2× Coins and potions",
	Coins = "Coin bundles and codes",
}
local TAB_SPEC = {} -- tab name → its TABS entry
local TAB_OF = {} -- section (or page) name → the tab it's on
for _, t in TABS do
	TAB_SPEC[t.Tab] = t
	for _, name in t.Sections or {} do
		TAB_OF[name] = t.Tab
	end
	if t.Page then
		TAB_OF[t.Page] = t.Tab
	end
end
local TAB_ON = C("FBF7F0") -- the open tab (cream); the others are cream text on the dark backdrop
local TAB_YELLOW = C("FFE07A")
local INK = C("1E1B2E")

-- the coin bundles on sale (a Hidden bundle still grants if bought before, but isn't shown)
local function shownBundles(): { any }
	local out = {}
	for _, bundle in ShopCatalog.CoinBundles do
		if not bundle.Hidden then
			table.insert(out, bundle)
		end
	end
	return out
end

-- ----------------------------------- Toast ---------------------------------- --

function Shop:_toast(message: string)
	Notify.Toast(message)
end

-- short for something: the "not enough" card offers the pack that covers it (Money 3);
-- without a price, the old way (toast + the coin bundles)
function Shop:_notEnoughCoins(need: number?, name: string?)
	Sounds.Play("Wrong")
	Juice.Shake(self._frame.Panel.Header.Balance)
	if need then
		ShortOffer.Open({ Kind = "Coins", Need = need, Name = name })
		return
	end
	self:_toast("Not enough coins")
	self:ScrollTo("Coins")
end

-- --------------------------------- Scrolling -------------------------------- --

-- the tabs light up: the open one is a cream card with an outline and a hard shadow
function Shop:_paintTabs()
	local sidebar = self._frame.Panel:FindFirstChild("Sidebar")
	if not sidebar then
		return
	end
	for _, t in TABS do
		local tab = sidebar:FindFirstChild(t.Tab)
		if tab then
			local on = t.Tab == self._tab
			tab.BackgroundTransparency = if on then 0 else 1
			tab.BackgroundColor3 = TAB_ON
			local stroke = tab:FindFirstChildWhichIsA("UIStroke")
			if stroke then
				stroke.Enabled = on
			end
			local label = tab:FindFirstChild("Label")
			if label then
				label.TextColor3 = if on then INK else TAB_ON
			end
			local shadow = sidebar:FindFirstChild(t.Tab .. "Shadow")
			if shadow then
				shadow.Visible = on
			end
		end
	end
end

-- shows the open tab's own sections (the ones whose content is there: _showSection) and hides
-- the rest; the Upgrades tab swaps the scroll for its own page
function Shop:_applyTab()
	local spec = TAB_SPEC[self._tab] or TABS[1]
	for _, t in TABS do
		for _, name in t.Sections or {} do
			local section = self._scroll:FindFirstChild(name)
			if section then
				section.Visible = t == spec and not self._off[name]
			end
		end
	end
	self._scroll.Visible = spec.Page == nil
	local upgrades = self._frame.Panel:FindFirstChild("Upgrades")
	if upgrades then
		upgrades.Visible = spec.Page == "Upgrades"
	end
	local sub = self._frame.Panel.Header:FindFirstChild("Sub")
	if sub then
		sub.Text = TAB_LINES[spec.Tab] or ""
	end
	self:_paintTabs()
end

-- a section's content says whether it shows (no featured set, no Debut Pack…); it only ever
-- does on its own tab
function Shop:_showSection(section: GuiObject, show: boolean)
	self._off[section.Name] = not show or nil
	section.Visible = show and TAB_OF[section.Name] == self._tab
end

-- opens a tab (TABS) at the top of its page
function Shop:SetTab(name: string?)
	if not (name and TAB_SPEC[name]) then
		name = TABS[1].Tab
	end
	local changed = self._tab ~= name
	self._tab = name
	self:_applyTab()
	if changed then
		self._scroll.CanvasPosition = Vector2.zero
	end
	if name == "Upgrades" then
		self:_fillUpgrades()
	end
end

-- Opens the tab a section is on and scrolls it to the top of the page. Sections: any in TABS
-- (Featured, Sets, Pieces, Coins, PassesTitle, Codes…) or "Upgrades".
function Shop:ScrollTo(section: string?, instant: boolean?)
	local tab = section and TAB_OF[section]
	if tab and tab ~= self._tab then
		self:SetTab(tab)
		-- (the page lays itself out a frame later)
		task.defer(function()
			self:ScrollTo(section, true)
		end)
		return
	end
	local scroll = self._scroll
	local target = section and scroll:FindFirstChild(section)
	local y = 0
	if target then
		-- CanvasPosition is in screen pixels, like AbsolutePosition; leave a small gap above
		y = target.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 12
	end
	local maxY = math.max(scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y, 0)
	local to = Vector2.new(0, math.clamp(y, 0, maxY))
	if instant then
		scroll.CanvasPosition = to
	else
		TweenService:Create(scroll, SCROLL_TWEEN, { CanvasPosition = to }):Play()
	end
end

-- ---------------------------------- Upgrades -------------------------------- --
-- Panel.Upgrades (board 50): six cards (Modules/Library/Upgrades), each with its level, what
-- it gives now → after the next level, a bar, and the next level's price; MAXED once done.
-- The strip under them adds up what they do for you now. The tab's red count = upgrades you
-- can afford right now.
-- (board 126: four more under them, the Street finds, with their own StreetSummary strip; the page
-- scrolls, so cards are found by name anywhere under it)

local function hm(seconds: number): string
	return Upgrades.HoursText(seconds)
end

function Shop:_fillUpgrades()
	local panel = self._frame.Panel
	local page = panel:FindFirstChild("Upgrades")
	local lv = Upgrades.Levels(PlayerData)
	local coins = PlayerData.Currencies.Won.Get() or 0
	local affordable = 0
	self._upLevels = self._upLevels or {}
	for _, up in Upgrades.LIST do
		local level = lv[up.Key]
		local price = Upgrades.Cost(up.Key, level)
		if price and coins >= price then
			affordable += 1
		end
		local card = page and page:FindFirstChild(up.Key, true)
		if card then
			card.Title.Text = up.Name
			card.Line.Text = up.Line
			card.Level.Text = Upgrades.LevelText(up.Key, level)
			card.Now.Text = if price
				then `<b>{Upgrades.Effect(up.Key, level)}</b>  →  <b>{Upgrades.Effect(up.Key, level + 1, true)}</b>`
				else `<b>{Upgrades.Effect(up.Key, level)}</b>`
			card.Bar.Fill.Size = UDim2.fromScale(level / up.Max, 1)
			local glow = card:FindFirstChild("Glow")
			if glow then
				glow.Enabled = up.Key == "Luck"
			end
			local buy = card.Buy
			buy.Coin.Visible = price ~= nil
			buy.Amount.Text = if price then fmt(price) else "MAXED"
			buy.BackgroundColor3 = if price then TAB_YELLOW else MINT
			buy.Active = price ~= nil
			buy.AutoButtonColor = false
			local shadow = card:FindFirstChild("BuyShadow")
			if shadow then
				shadow.Visible = price ~= nil
			end
			-- Slots also sells for Robux (ShopCatalog.PinSlot): Buy halves, the Robux button beside it
			local robux = card:FindFirstChild("Robux") :: GuiButton?
			if robux then
				local onSale = price ~= nil and gift == nil and (ShopCatalog.PinSlot and ShopCatalog.PinSlot.ProductId or 0) > 0
				robux.Visible = onSale
				if onSale then
					setRobuxButton(robux, "Product", ShopCatalog.PinSlot.ProductId)
				end
				local robuxShadow = card:FindFirstChild("RobuxShadow")
				if robuxShadow then
					robuxShadow.Visible = onSale and robux.Active
				end
				local w = card.Size.X.Offset
				buy.Size = UDim2.fromOffset(if onSale then 150 else w - 28, 40)
				buy.Position = UDim2.fromOffset(if onSale then 14 + 75 else w / 2, 154)
				if shadow then
					shadow.Size = buy.Size + UDim2.fromOffset(6, 6)
					shadow.Position = buy.Position + UDim2.fromOffset(3, 3)
				end
			end
			-- a level just bought: the card hops
			local before = self._upLevels[up.Key]
			if before and level > before then
				Juice.Pop(card, 0.12)
			end
			self._upLevels[up.Key] = level
		end
	end
	local tab = panel:FindFirstChild("Sidebar") and panel.Sidebar:FindFirstChild("Upgrades")
	if tab and tab:FindFirstChild("Count") then
		tab.Count.Visible = affordable > 0 and gift == nil
		tab.Count.Text = tostring(affordable)
	end
	local street = page and page:FindFirstChild("StreetSummary", true)
	if street then
		local sep = '<font transparency="0.65">  |  </font>'
		street.Text.Text = `<b>{Upgrades.Finds(lv)}</b> finds out`
			.. sep .. `a new one every <b>{Upgrades.Effect("Respawn", lv.Respawn)}</b>`
			.. sep .. `grab from <b>{Upgrades.Grab(lv)}</b> studs`
			.. sep .. `rare finds <b>{Upgrades.Effect("LuckyFinds", lv.LuckyFinds)}</b>`
	end
	local strip = page and page:FindFirstChild("Summary", true)
	if strip then
		local slots = Albums.PinSlots(lv)
		local rate = Albums.Rate(PlayerData.Inventory.Cards.Get() or {}, PlayerData.Inventory.Bias.Get(), PlayerData.Inventory.Pins.Get(), Albums.Boost(PlayerData.GamePasses, lv), lv)
		local rateText = if rate % 1 == 0 then fmt(rate) else string.format("%.1f", rate)
		local sep = '<font transparency="0.65">  |  </font>'
		strip.Text.Text = `{slots} pin slots · <b>+{lv.Payout * 2}%</b> · <b>{rateText}</b>/hr`
			.. sep .. `keeps earning <b>{hm(Upgrades.CapSeconds(lv))}</b> away`
			.. sep .. `free packs: <b>{Upgrades.StashCap(lv)}</b> banked, 1 every <b>{hm(Upgrades.RefillSeconds(lv))}</b>`
			.. sep .. `luck <b>+{lv.Luck}%</b>`
	end
end

function Shop:_buyUpgrade(key: string)
	local up = Upgrades.Get(key)
	if not up then
		return
	end
	if gift then
		self:_toast("Upgrades are just for you: they can't be gifted")
		return
	end
	local price = Upgrades.Cost(key, Upgrades.Levels(PlayerData)[key])
	if not price then
		return
	end
	if (PlayerData.Currencies.Won.Get() or 0) < price then
		self:_notEnoughCoins(price, up.Name)
		return
	end
	ShopRemote:Fire({ Action = "Upgrade", Id = key })
end

-- ---------------------------------- Sections -------------------------------- --

function Shop:_fillFeatured()
	local face = self._scroll.Featured.Face
	local set, ends = ShopCatalog.Featured()
	self:_showSection(self._scroll.Featured, set ~= nil)
	face:SetAttribute("SetId", set and set.Id or nil)
	if not set then
		return
	end
	face.Timer.Text = `Leaves in {ShopCatalog.Countdown(ends - os.time())}`
	if self._featuredId ~= set.Id then
		self._featuredId = set.Id
		face.SetName.Text = set.Name
		face.Desc.Text = set.Blurb or `{set.Rarity} stage skin, spot platform and mic`
		face.Art.BackgroundColor3 = C(set.Bg)
		paintRarity(face.Art, set.Rarity)
		CosmeticView.Show(face.Art, "Set", set.Id)
	end
	setSetButton(face.Buy, set)
end

function Shop:_fillDebut()
	local section = self._scroll.Debut
	local pack = ShopCatalog.DebutPack
	-- shown once the product exists. Once bought it stays, with a "Bought" button: a pack
	-- that vanishes from the shop reads as "my data got wiped"
	local show = pack ~= nil and (pack.ProductId or 0) > 0
	self:_showSection(section, show)
	if not show then
		return
	end
	local bought = hasDebut()
	local face = section.Face
	local items = face.Items
	-- the starter bonus: a 4th card with its tickets, and the clock in the note
	local left = if bought or gift then 0 else bonusLeft() -- (the starter bonus is yours only)
	local list = pack.Items
	if left > 0 then
		list = table.clone(pack.Items)
		table.insert(list, { Label = `×{pack.Bonus.GenPacks}`, Sub = "Gen packs", Colour = "FFE07A", Image = Currencies.GenPacks.Icon, Bonus = true })
	end
	self._debutBonus = left > 0
	if face:FindFirstChild("Count") then
		face.Count.Text = `{#list} ITEMS`
	end
	if face:FindFirstChild("Note") then
		local h, m = left // 3600, (left % 3600) // 60
		face.Note.Text = if bought then "0/1 left" elseif left > 0 then `Bonus ends in {h}h {m}m` else "1/1 left"
		face.Note.TextColor3 = if left > 0 then RED else self._noteColour or face.Note.TextColor3
	end
	-- four cards don't fit the row at full size: shrink it, kept centred on the banner
	local scale = items:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Scale = if #list > 3 then 0.78 else 1
	scale.Parent = items
	if not self._itemsY then
		self._itemsY = items.Position.Y.Offset
		self._noteColour = face.Note and face.Note.TextColor3
	end
	items.Position = UDim2.new(items.Position.X, UDim.new(0, self._itemsY + (if #list > 3 then items.Size.Y.Offset * 0.11 else 0)))
	for i = 1, 4 do
		-- (Item n is a tilted photocard slot: Shadow + Card; Plus n-1 sits before it)
		local slot = items:FindFirstChild("Item" .. i)
		local entry = list[i]
		slot.Visible = entry ~= nil
		local plus = items:FindFirstChild("Plus" .. (i - 1))
		if plus then
			plus.Visible = entry ~= nil
		end
		local tile = slot:FindFirstChild("Card") or slot
		if slot:FindFirstChild("Only") then
			slot.Only.Visible = entry ~= nil and (entry.Only == true or entry.Bonus == true)
			if not slot:GetAttribute("OnlyColour") then
				slot:SetAttribute("OnlyColour", slot.Only.BackgroundColor3:ToHex())
			end
			slot.Only.Text = if entry and entry.Bonus then "BONUS" else "ONLY HERE"
			slot.Only.BackgroundColor3 = if entry and entry.Bonus then RED else C(slot:GetAttribute("OnlyColour"))
			slot.Only.TextColor3 = if entry and entry.Bonus then WHITE else Color3.fromHex("1E1B2E")
		end
		if entry then
			tile.Label.Text = entry.Label
			if tile:FindFirstChild("Sub") then
				tile.Sub.Text = entry.Sub or ""
			end
			-- what's inside: a coin pile image, or the actual stage / mic model,
			-- each on its own pastel tile (not the night card the other model cards use)
			local art = tile.Art
			if entry.Kind then
				CosmeticView.Show(art, entry.Kind, entry.Id)
				local night = art:FindFirstChild("CardGradient")
				if night then
					night.Enabled = false
				end
				art.BackgroundColor3 = C(entry.Colour)
			else
				art.BackgroundColor3 = C(entry.Colour)
				art.Pic.Image = entry.Image or ""
				art.Pic.Visible = entry.Image ~= nil
				-- (the coin pile: a touch bigger than its box, nudged up onto the coins)
				art.Pic.AnchorPoint = Vector2.new(0.5, 0.56)
				art.Pic.Size = UDim2.fromScale(1.1, 1.1)
			end
		end
	end
	if bought then
		setButton(section.Face.Buy, if gift then hasIt() else "Bought", { Colour = GREY, Enabled = false })
	else
		-- the bonus pack costs the same; its own product
		setRobuxButton(section.Face.Buy, "Product", if left > 0 then pack.Bonus.ProductId else pack.ProductId)
	end
end

-- the sections' order (see the header): new players see the Debut Pack first
function Shop:_order()
	local pack = ShopCatalog.DebutPack
	local fresh = pack ~= nil and (pack.ProductId or 0) > 0 and not owns(PlayerData.Rewards.Claimed, pack.Id)
	for place, name in (if fresh then ORDER_NEW else ORDER_OWNED) do
		local section = self._scroll:FindFirstChild(name)
		if section then
			section.LayoutOrder = place
		end
	end
end

-- [[ Bundles ]] one banner from a ShopCatalog.Bundles entry (Build.AddBundles made them)
local BUNDLE_KIND = { GenPacks = "Gen packs", Tickets = "Pack tickets", Coins = "Coins" }
local BUNDLE_ART = { GenPacks = "FFF3B8", Tickets = "DCD3FF", Coins = "FFE07A", Stage = "D8F6F2", Mic = "D8F6F2" } -- (the Spotlight set's teal)

-- the shop's coin pile that fits an amount
local function pileFor(amount: number): string
	local best = ShopCatalog.CoinBundles[1].Pile
	for _, b in ShopCatalog.CoinBundles do
		if b.Amount <= amount and not b.Hidden then
			best = b.Pile
		end
	end
	return best
end

-- times this player bought a bundle (Rewards.Bundles)
local function bundleBought(id: string): number
	if gift then
		return gift.Bundles[id] or 0
	end
	local ok, all = pcall(PlayerData.Rewards.Bundles.Get)
	return if ok and type(all) == "table" then all[id] or 0 else 0
end

local PACK_ART = { photobook = "PackPhotobook", limited = "PackLimited" } -- (Build.BundlePackArt)

local function fillBundle(holder: Instance?, bundle)
	if not holder then
		return
	end
	holder.Visible = bundle ~= nil
	if not bundle then
		return
	end
	local face = holder.Face
	face:SetAttribute("BundleId", bundle.Id)
	face.Title.Text = bundle.Name
	face.Sub.Text = bundle.Sub or ""
	face.Tag.Visible = bundle.Tag ~= nil
	face.Tag.Text = bundle.Tag or ""
	face.Tag.BackgroundColor3 = C(bundle.TagColour or "FF9EC4")
	local g = bundle.Gradient or { "FFFFFF", "FFFFFF" }
	face.Tint.Color = ColorSequence.new(C(g[1]), C(g[2]))
	local contents = ShopCatalog.BundleContents(bundle)
	if face:FindFirstChild("Count") then
		face.Count.Text = `{#contents} ITEMS`
		-- big banner: the line + chip follow the title however many lines it takes (like the
		-- Debut Pack's), and the block stays centred in the banner
		local titleH = math.max(face.Title.TextBounds.Y, 30)
		local subH = math.max(face.Sub.TextBounds.Y, 16)
		local blockH = titleH + 6 + subH + 10 + face.Count.Size.Y.Offset
		local top = math.floor((face.Size.Y.Offset - blockH) / 2)
		face.Title.Position = UDim2.fromOffset(face.Title.Position.X.Offset, top)
		face.Sub.Position = UDim2.fromOffset(face.Sub.Position.X.Offset, top + titleH + 6)
		face.Count.Position = UDim2.fromOffset(face.Count.Position.X.Offset, top + titleH + 6 + subH + 10)
	end
	local ownsSet = true
	for i = 1, 5 do
		local slot = face.Items:FindFirstChild("Item" .. i)
		if not slot then
			break
		end
		local entry = contents[i]
		slot.Visible = entry ~= nil
		local plus = face.Items:FindFirstChild("Plus" .. (i - 1))
		if plus then
			plus.Visible = entry ~= nil
		end
		if entry then
			local tile = slot.Card
			local art = tile.Art
			for _, name in PACK_ART do
				local packArt = art:FindFirstChild(name)
				if packArt then
					packArt.Visible = false
				end
			end
			art.BackgroundColor3 = C(BUNDLE_ART[entry.Kind] or "FFFFFF")
			local isItem = entry.Kind == "Stage" or entry.Kind == "Mic"
			slot.Only.Visible = isItem
			if isItem then
				local item = ShopCatalog.GetItem(entry.Kind, entry.Id)
				local mine = owns(PlayerData.Inventory[ITEM_OWNED[entry.Kind]], entry.Id)
				ownsSet = ownsSet and mine
				slot.Only.Text = if mine then "✓ OWNED" else "ONLY HERE"
				slot.Only.BackgroundColor3 = if mine then MINT else C("FFE07A")
				tile.Label.Text = entry.Kind -- "Stage" / "Mic"
				tile.Sub.Text = if item then item.Name else ""
				art.Pic.Visible = false
				if art:GetAttribute("Shown") ~= entry.Id then
					art:SetAttribute("Shown", entry.Id)
					CosmeticView.Show(art, entry.Kind, entry.Id) -- the real model
					local night = art:FindFirstChild("CardGradient")
					if night then
						night.Enabled = false
					end
				end
			elseif ShopCatalog.ContentLook(entry) then
				-- premium packs, Luck time, pin slots (photocard bundles)
				local look = ShopCatalog.ContentLook(entry) :: any
				art.BackgroundColor3 = C(look.Colour)
				tile.Label.Text = look.Label
				tile.Sub.Text = look.Sub
				-- a premium pack: the Packs page's own pack art (Build.BundlePackArt), else the icon
				local packArt = if entry.Kind == "Premium" then art:FindFirstChild(PACK_ART[entry.Id] or "") else nil
				if packArt then
					packArt.Visible = true
				end
				art.Pic.Visible = packArt == nil
				art.Pic.Image = look.Image
				art.Pic.AnchorPoint = Vector2.new(0.5, 0.5)
				art.Pic.Size = UDim2.fromScale(0.85, 0.85)
			else
				local coins = entry.Kind == "Coins"
				tile.Label.Text = if coins then fmt(entry.Amount) else `×{entry.Amount}`
				tile.Sub.Text = BUNDLE_KIND[entry.Kind]
				art.Pic.Visible = true
				art.Pic.Image = if coins then pileFor(entry.Amount) else Currencies.Get(entry.Kind).Icon
				-- the coin pile sits low in its square image: a touch bigger, nudged up onto the coins
				art.Pic.AnchorPoint = Vector2.new(0.5, if coins then 0.56 else 0.5)
				art.Pic.Size = UDim2.fromScale(if coins then 1.1 else 0.8, if coins then 1.1 else 0.8)
			end
		end
	end
	-- purchase limit: "2/2 left", then Bought / Sold out
	local limit = bundle.Limit or 1
	local left = math.max(0, limit - bundleBought(bundle.Id))
	face.Note.Text = `{left}/{limit} left`
	if left <= 0 then
		setButton(face.Buy, if gift then (if limit == 1 then hasIt() else "Maxed out") elseif limit == 1 then "Bought" else "Sold out", { Colour = GREY, Enabled = false })
	else
		setRobuxButton(face.Buy, "Product", bundle.ProductId)
	end
end

function Shop:_fillBundles()
	local scroll = self._scroll
	local big, small = nil, {}
	for _, b in ShopCatalog.Bundles do
		if b.Hidden then
			continue
		elseif b.Big and not big then
			big = b
		elseif not b.Big then
			table.insert(small, b)
		end
	end
	fillBundle(scroll:FindFirstChild("Headliner"), big)
	local list = scroll:FindFirstChild("Bundles")
	if list then
		for i = 1, 3 do -- (Build.AddBundles: three short banners, five items each)
			fillBundle(list:FindFirstChild("Bundle" .. i), small[i])
		end
	end
end

-- the time the rotations are shown for, and the restock chip: a VIP's restocks come early
-- (ShopCatalog.ShopTime / VIP_EARLY_SECONDS)
local function shopTime(): (number, string)
	local vip = LOCAL_PLAYER:GetAttribute("VIP") == true
	local t = ShopCatalog.ShopTime(vip)
	local left = ShopCatalog.Countdown(select(2, ShopCatalog.RotationWindow(t)) - t)
	return t, if vip then `VIP · restocks in {left}` else `Restocks in {left}`
end

function Shop:_fillSets()
	local t, chip = shopTime()
	self._scroll.SetsTitle.Chip.Text = chip
	local rotation = ShopCatalog.Rotation(t)
	local sets = self._scroll.Sets
	for i = 1, 4 do
		local card = sets["Set" .. i]
		local set = rotation[i]
		card.Visible = set ~= nil
		sets["Set" .. i .. "Shadow"].Visible = set ~= nil
		card:SetAttribute("SetId", set and set.Id or nil)
		if set then
			if card:GetAttribute("Shown") ~= set.Id then
				card:SetAttribute("Shown", set.Id)
				card.SetName.Text = set.Name
				card.Art.BackgroundColor3 = C(set.Bg)
				paintRarity(card.Art, set.Rarity)
				CosmeticView.Show(card.Art, "Set", set.Id)
			end
			local new = card:FindFirstChild("New")
			if new then
				new.Visible = set.New == true
			end
			setSetButton(card.Action, set)
		end
	end
end

function Shop:_fillPieces()
	local pieces = self._scroll.Pieces
	for _, kind in { "Stage", "Mic" } do
		local rotation = ShopCatalog.ItemRotation(kind, (shopTime()))
		for i = 1, 4 do
			local card = pieces[kind .. i]
			local item = rotation[i]
			card.Visible = item ~= nil
			pieces[kind .. i .. "Shadow"].Visible = item ~= nil
			card:SetAttribute("ItemId", item and item.Id or nil)
			if item then
				if card:GetAttribute("Shown") ~= item.Id then
					card:SetAttribute("Shown", item.Id)
					card.ItemName.Text = item.Name
					card.Art.BackgroundColor3 = C(item.Bg)
					card.Rarity.Text = item.Rarity
					card.Rarity.BackgroundColor3 = C(ShopCatalog.RARITY_COLOURS[item.Rarity] or "FFFFFF")
					CosmeticView.Show(card.Art, kind, item.Id)
				end
				local equipped = not gift and PlayerData.Inventory[ITEM_EQUIPPED[kind]].Get() == item.Id
				if gift and ownsItem(kind, item.Id) then
					setButton(card.Action, hasIt(), { Colour = GREY, Enabled = false })
				elseif equipped then
					setButton(card.Action, "Equipped", { Colour = GREY, Enabled = false })
				elseif ownsItem(kind, item.Id) then
					setButton(card.Action, "Equip", { Colour = WHITE })
				else
					setButton(card.Action, fmt(item.Price), { Icon = COIN })
				end
			end
		end
	end
end

-- [[ Banners + photocards ]]

local STYLE_OWNED = { Banner = "Banners", Photocard = "Photocards" }
local STYLE_WORN = { Banner = "Banner", Photocard = "Photocard" }
local STYLE_FREE = { Banner = SeasonConstants.FREE_BANNERS, Photocard = SeasonConstants.FREE_PHOTOCARDS }

local function ownsStyle(kind: string, id: string): boolean
	if STYLE_FREE[kind][id] == true then
		return true
	end
	if gift then
		return giftOwns(STYLE_OWNED[kind], id)
	end
	return owns(PlayerData.Inventory[STYLE_OWNED[kind]], id)
end

local function wearing(kind: string, id: string): boolean
	if gift then
		return true -- owned for them = nothing to do (no Equip in gift mode)
	end
	local worn = PlayerData.Inventory[STYLE_WORN[kind]].Get()
	return worn == id or (worn == "" and id == SeasonConstants["DEFAULT_" .. string.upper(kind)])
end

-- what a style button would do: "Buy" (+ price), "Equip" or nil (nothing: already on)
local function styleAction(kind: string, id: string): (string?, number?)
	if kind == "Set" then
		local hasB, hasC = ownsStyle("Banner", id), ownsStyle("Photocard", id)
		if hasB and hasC then
			return if wearing("Banner", id) and wearing("Photocard", id) then nil else "Equip", nil
		elseif hasB then
			return "Buy", ShopCatalog.StylePrice(id, "Photocard")
		elseif hasC then
			return "Buy", ShopCatalog.StylePrice(id, "Banner")
		end
		return "Buy", ShopCatalog.StylePrice(id, "Set")
	end
	if ownsStyle(kind, id) then
		return if wearing(kind, id) then nil else "Equip", nil
	end
	return "Buy", ShopCatalog.StylePrice(id, kind)
end

-- the small half buttons: kind label over coin + price / Owned
local function setHalfButton(button: GuiButton, kind: string, id: string)
	local owned = ownsStyle(kind, id)
	button.BackgroundColor3 = if owned then GREY else WHITE
	button.Active = not owned
	button.Row.Icon.Visible = not owned
	button.Row.Label.Text = if owned then (if gift then "Has it" else "Owned") else fmt(ShopCatalog.StylePrice(id, kind) or 0)
	if not owned and gift then
		button.BackgroundColor3 = PINK
	end
	local shadow = button.Parent:FindFirstChild(button.Name .. "Shadow")
	if shadow then
		shadow.Visible = not owned
	end
end

function Shop:_fillStyle()
	local title = self._scroll:FindFirstChild("StyleTitle")
	local section = self._scroll:FindFirstChild("Style")
	if not title or not section then
		return -- not built yet (SeasonController/Build.ShopStyle)
	end
	local t, chip = shopTime()
	title.Chip.Text = chip
	local rotation = ShopCatalog.StyleRotation(t)
	for i = 1, 4 do
		local card = section["Style" .. i]
		local spec = rotation[i]
		card.Visible = spec ~= nil
		section["Style" .. i .. "Shadow"].Visible = spec ~= nil
		card:SetAttribute("StyleId", spec and spec.Id or nil)
		if spec then
			local id = spec.Id
			if card:GetAttribute("Shown") ~= id then
				card:SetAttribute("Shown", id)
				card.SetName.Text = spec.Name
				local art = card.Art
				SeasonArt.PaintBanner(art.Banner, id)
				local avatar = art.Card.Photo:FindFirstChild("Avatar")
				if avatar then
					avatar.Image = `rbxthumb://type=AvatarBust&id={LOCAL_PLAYER.UserId}&w=150&h=150`
				end
				SeasonArt.PaintPhotocard(art.Card, id)
				art.BackgroundColor3 = spec.Fill
				art.Animated.Visible = spec.Animated == true
			end
			-- Set: buy both / finish the set / equip it
			local action, price = styleAction("Set", id)
			local full = ShopCatalog.StylePrice(id, "Set") or 0
			local halves = (ShopCatalog.StylePrice(id, "Banner") or 0) + (ShopCatalog.StylePrice(id, "Photocard") or 0)
			local finishing = action == "Buy" and price ~= full
			local pre = card.SetBuy:FindFirstChild("Pre")
			if pre then
				pre.Visible = action == "Buy"
				pre.Text = if finishing then "Finish set" else "Set"
			end
			if action == "Buy" then
				setButton(card.SetBuy, fmt(price :: number), { Icon = COIN })
			elseif action == "Equip" then
				setButton(card.SetBuy, "Equip set", { Colour = WHITE })
			else
				setButton(card.SetBuy, if gift then hasIt() else "Equipped", { Colour = GREY, Enabled = false })
			end
			card.Save.Visible = action == "Buy" and not finishing
			card.Save.Text = `SAVE {fmt(halves - full)}`
			setHalfButton(card.BannerBuy, "Banner", id)
			setHalfButton(card.PhotocardBuy, "Photocard", id)
		end
	end
end

function Shop:_fillCoins()
	local face = self._scroll.Coins.Face
	local bundles = shownBundles()
	for i = 1, 5 do
		local holder = face:FindFirstChild("Bundle" .. i)
		local bundle = bundles[i]
		holder.Visible = bundle ~= nil
		if bundle then
			holder.Amount.Text = `{fmt(bundle.Amount)} coins`
			local tag = holder:FindFirstChild("Tag") :: TextLabel?
			if bundle.Tag and not tag then
				-- a sticker on a bundle that wasn't given one in Studio: borrow the BEST VALUE one
				local source = face:FindFirstChild("Tag", true)
				if source then
					tag = source:Clone()
					tag.Parent = holder
				end
			end
			if tag then
				tag.Visible = bundle.Tag ~= nil
				tag.Text = bundle.Tag or ""
				tag.BackgroundColor3 = if bundle.Tag == "BEST VALUE" then RED else PINK
			end
			setRobuxButton(holder.Buy, "Product", bundle.ProductId)
			-- "+n% MORE": coins per Robux against the smallest bundle (live prices)
			local sticker = holder:FindFirstChild("Bonus") :: TextLabel?
			if sticker then
				local base = bundles[1]
				local price = Prices.Get("Product", bundle.ProductId)
				local basePrice = Prices.Get("Product", base.ProductId)
				local more = if i > 1 and price and basePrice and price > 0 and basePrice > 0
					then math.floor(((bundle.Amount / price) / (base.Amount / basePrice) - 1) * 100 + 0.5)
					else 0
				sticker.Visible = more >= 5
				sticker.Text = `+{more}% MORE`
			end
		end
	end
end

-- Rolls + upgrades: how many you have, and each card's three Robux bundles
function Shop:_fillRolls()
	local section = self._scroll:FindFirstChild("Rolls")
	if not section then
		return
	end
	for cardName, id in ROLL_CARDS do
		local face = section:FindFirstChild(cardName)
		if face then
			face.Have.Text = `You have {fmt(Currencies.Count(LOCAL_PLAYER, id))}`
			local bundles = ShopCatalog.RollBundlesFor(id)
			for i = 1, 5 do -- (×1 ×5 ×12 ×25 ×50: Build.AddRolls)
				local tile = face:FindFirstChild("Bundle" .. i)
				local bundle = bundles[i]
				if tile then
					tile.Visible = bundle ~= nil
					if bundle then
						tile.Count.Text = `×{bundle.Amount}`
						tile.Tag.Visible = bundle.Tag ~= nil
						tile.Tag.Text = bundle.Tag or ""
						tile.Tag.BackgroundColor3 = if bundle.Tag == "BEST VALUE" then RED else PINK
						setRobuxButton(tile.Buy, "Product", bundle.ProductId)
					end
				end
			end
		end
	end
end

function Shop:_fillPasses()
	local passes = self._scroll.Passes
	for card, id in PASS_CARDS do
		local face = passes:FindFirstChild(card)
		local pass = ShopCatalog.GetPass(id)
		if face and pass then
			face.PassName.Text = pass.Title or pass.Name
			face.Desc.Text = pass.Line or pass.Sub -- the card's short line; Sub stays the long one
			local owned = ownsPass(pass.Id)
			local best = face:FindFirstChild("Best") -- VIP's BEST PASS sticker
			if best then
				best.Visible = not owned
			end
			if owned then
				setButton(face.Action, hasIt(), { Colour = GREY, Enabled = false })
			elseif gift then
				-- (bought as its gift product, at the pass's price)
				local giftProduct
				for _, g in ShopCatalog.PassGifts do
					if g.Pass == pass.Id then
						giftProduct = g.ProductId
					end
				end
				setRobuxButton(face.Action, "Product", giftProduct)
			else
				setRobuxButton(face.Action, "GamePass", pass.GamePassId)
			end
		end
	end
end

-- The Boost Potions shelf: art, how long, which boost, price. With the 2× Coins pass a coin
-- potion makes it 3×, so its owners see "3× Coins" on those.
function Shop:_fillBoosts()
	local boosts = self._scroll:FindFirstChild("Boosts")
	if not boosts then
		return
	end
	local hasPass = ownsPass("DoubleCoins")
	for i, boost in ShopCatalog.Boosts do
		local slot = boosts.Face:FindFirstChild("Potion" .. i)
		if slot then
			local kind = ShopCatalog.BOOST_KINDS[boost.Kind]
			slot.Art.Image = boost.Image or ""
			slot.Time.Label.Text = if boost.Seconds >= 3600 then `{boost.Seconds // 3600} hours` else `{boost.Seconds // 60} min`
			slot.PotionName.Text = if boost.Kind == "Coins" and hasPass then "3× Coins" else kind and kind.Name or boost.Kind
			if kind then
				slot.Time.BackgroundColor3 = C(kind.Colour)
				local backdrop = slot:FindFirstChild("Backdrop")
				local tint = backdrop and backdrop:FindFirstChildWhichIsA("UIGradient")
				if tint then
					tint.Color = ColorSequence.new(WHITE, C(kind.Colour):Lerp(WHITE, 0.55))
				end
			end
			setRobuxButton(slot.Buy, "Product", boost.ProductId)
		end
	end
end

-- Fills the VIP perks popup from ShopCatalog and shows or hides it.
function Shop:_showPerks(show: boolean)
	local perks = self._frame and self._frame:FindFirstChild("Perks")
	if not perks then
		return
	end
	if show then
		local pass = ShopCatalog.GetPass("VIP")
		local list = pass and pass.Perks or {}
		for _, row in perks.Card.List:GetChildren() do
			if row:IsA("Frame") then
				local perk = list[row.LayoutOrder]
				row.Visible = perk ~= nil
				if perk then
					row.PerkName.Text = perk.Name
					row.Desc.Text = perk.Desc
					row.Bubble.Icon.Image = perk.Icon or ""
				end
			end
		end
		if pass and ownsPass(pass.Id) then
			setButton(perks.Card.Buy, hasIt(), { Colour = GREY, Enabled = false })
		elseif pass and gift then
			setRobuxButton(perks.Card.Buy, "Product", ShopCatalog.PassGifts[1].ProductId)
		elseif pass then
			setRobuxButton(perks.Card.Buy, "GamePass", pass.GamePassId)
		end
		perks.Card.Header.Sub.Text = if gift then `A gift for {gift.Name}` elseif pass and ownsPass(pass.Id) then "All yours · thanks for the support!" else "One-time · yours forever"
		Sounds.Play("Click")
	end
	perks.Visible = show
end

function Shop:_refresh()
	if not self._frame or not self._frame.Visible then
		return
	end
	local coins = PlayerData.Currencies.Won.Get()
	if self._shownCoins ~= coins then
		local balance = self._frame.Panel.Header.Balance
		if self._shownCoins then
			-- roll the number and punch the chip when it changes while you're looking
			Juice.CountUp(balance.Amount, self._shownCoins, coins, fmt)
			Juice.Pop(balance, if coins > self._shownCoins then 0.18 else 0.1)
		else
			balance.Amount.Text = fmt(coins)
		end
		self._shownCoins = coins
	end
	self:_order()
	self:_fillFeatured()
	self:_fillDebut()
	self:_fillBundles()
	self:_fillSets()
	self:_fillPieces()
	self:_fillStyle()
	self:_fillRolls()
	self:_fillCoins()
	self:_fillPasses()
	self:_fillBoosts()
	self:_fillUpgrades()
	self:_applyTab()
end

-- ---------------------------------- Gifting ---------------------------------- --

local PICK_TINT = C("FFE07A") -- the picked row
local HEADER_GIFT = C("FF9EC4") -- the header in gift mode

-- the header: mint normally, pink in gift mode; the sidebar's foot: "Send a gift" or who it's for
function Shop:_paintGiftHeader()
	local header = self._frame.Panel.Header
	if not self._headerColour then
		self._headerColour = header.BackgroundColor3
	end
	local colour = if gift then HEADER_GIFT else self._headerColour
	header.BackgroundColor3 = colour
	local square = header:FindFirstChild("SquareBottom")
	if square then
		square.BackgroundColor3 = colour
	end
	local sidebar = self._frame.Panel:FindFirstChild("Sidebar")
	if not sidebar then
		return
	end
	-- (the button lives at the foot of the sidebar, the tag in the middle of the header)
	for name, show in { GiftButton = gift == nil, GiftTag = gift ~= nil } do
		local home = if name == "GiftTag" then header else sidebar
		local thing = home:FindFirstChild(name)
		local shadow = home:FindFirstChild(name .. "Shadow")
		if thing then
			thing.Visible = show
		end
		if shadow then
			shadow.Visible = show
		end
	end
	local divider = sidebar:FindFirstChild("GiftDivider")
	if divider then
		divider.Visible = gift == nil
	end
	if gift and header:FindFirstChild("GiftTag") then
		header.GiftTag.Label.Text = gift.Name
	end
	-- codes are redeemed for yourself, so the code box (and its tab) go while gifting
	for _, name in { "CodesTitle", "Codes" } do
		local section = self._scroll and self._scroll:FindFirstChild(name)
		if section then
			self:_showSection(section, gift == nil)
		end
	end
	for _, name in { "Codes", "CodesShadow" } do
		local tab = sidebar:FindFirstChild(name)
		if tab then
			tab.Visible = gift == nil
		end
	end
	self:_applyTab()
end

-- into gift mode for a player in this server (the page repaints once their inventory is in)
-- (the Gifts screen passes a name and note: they can be anyone, in any server or offline)
function Shop:StartGift(userId: number, name: string?, note: string?)
	local target = Players:GetPlayerByUserId(userId)
	if userId == LOCAL_PLAYER.UserId or (not target and not name) then
		return
	end
	gift = { UserId = userId, Name = if target then target.DisplayName else name :: string, Owned = nil, Debut = false, Bundles = {}, Note = note }
	GiftRemote:Fire({ Action = "Owned", To = userId })
	self:_showPicker(false)
	self:_paintGiftHeader()
	self:_refresh()
end

function Shop:StopGift()
	if not gift then
		return
	end
	gift = nil
	self:_paintGiftHeader()
	self:_refresh()
end

-- a coin gift: the server checks the price and their inventory
function Shop:_giftCoins(kind: string, id: string)
	if not gift then
		return
	end
	if not gift.Owned then
		return -- (still loading what they own)
	end
	GiftRemote:Fire({ Action = "Coins", Kind = kind, Id = id, To = gift.UserId, Note = gift.Note })
end

-- Shop.GiftPick: everyone else in the server (rows cloned from List.Template), pick one,
-- then SHOP FOR <NAME>
function Shop:_showPicker(show: boolean)
	local picker = self._frame:FindFirstChild("GiftPick")
	if not picker then
		return
	end
	picker.Visible = show
	if not show then
		return
	end
	local card = picker.Card
	local list = card.List
	local template = list:FindFirstChild("Template")
	for _, row in list:GetChildren() do
		if row:IsA("GuiButton") and row ~= template then
			row:Destroy()
		end
	end
	self._picked = nil
	local others = {}
	for _, p in Players:GetPlayers() do
		if p ~= LOCAL_PLAYER then
			table.insert(others, p)
		end
	end
	table.sort(others, function(a, b)
		return a.DisplayName:lower() < b.DisplayName:lower()
	end)
	local rows = {}
	local function paintGo()
		local target = self._picked and Players:GetPlayerByUserId(self._picked)
		card.Go.Label.Text = if target then `SHOP FOR {string.upper(target.DisplayName)}` else "PICK SOMEONE"
		card.Go.BackgroundColor3 = if target then HEADER_GIFT else GREY
		card.Go.Active = target ~= nil
		for id, row in rows do
			row.BackgroundColor3 = if id == self._picked then PICK_TINT else WHITE
		end
	end
	for i, p in others do
		local row = template:Clone()
		row.Name = "Player" .. i
		row.LayoutOrder = i
		row.Visible = true
		row.PlayerName.Text = p.DisplayName
		local level = p:GetAttribute("Level")
		local title = p:GetAttribute("Title")
		row.Sub.Text = (if level then `Lv {level}` else "")
			.. (if type(title) == "string" and title ~= "" then ` · {title}` else "")
		row.Avatar.Image = `rbxthumb://type=AvatarHeadShot&id={p.UserId}&w=150&h=150`
		row.Parent = list
		rows[p.UserId] = row
		row.Activated:Connect(function()
			self._picked = p.UserId
			Sounds.Play("Click")
			paintGo()
		end)
	end
	card.Empty.Visible = #others == 0
	paintGo()
end

-- --------------------------------- Actions ---------------------------------- --

-- Clicked a set's button: buy it, or equip it if it's already yours.
function Shop:_setAction(setId: string?)
	if not setId then
		return
	end
	if gift then
		return self:_giftCoins("Set", setId)
	end
	local set = ShopCatalog.GetSet(setId)
	if owns(PlayerData.Inventory.Sets, setId) then
		if set and setEquipped(set) then
			return
		end
		ShopRemote:Fire({ Action = "EquipSet", Id = setId })
	else
		if set and PlayerData.Currencies.Won.Get() < set.Price then
			self:_notEnoughCoins(set.Price, set.Name)
			return
		end
		ShopRemote:Fire({ Action = "BuySet", Id = setId })
	end
end

function Shop:_itemAction(kind: string, id: string?)
	if id and gift then
		return self:_giftCoins(kind, id)
	end
	if not id or PlayerData.Inventory[ITEM_EQUIPPED[kind]].Get() == id then
		return
	end
	if owns(PlayerData.Inventory[ITEM_OWNED[kind]], id) then
		ShopRemote:Fire({ Action = "EquipItem", Kind = kind, Id = id })
		return
	end
	local item = ShopCatalog.GetItem(kind, id)
	if item and PlayerData.Currencies.Won.Get() < (item.Price or 0) then
		self:_notEnoughCoins(item.Price, item.Name)
		return
	end
	ShopRemote:Fire({ Action = "BuyItem", Kind = kind, Id = id })
end

-- kind = "Set" | "Banner" | "Photocard"
function Shop:_styleAction(kind: string, id: string?)
	if not id then
		return
	end
	if gift then
		return self:_giftCoins(if kind == "Set" then "StyleSet" else kind, id)
	end
	local action, price = styleAction(kind, id)
	if action == "Equip" then
		ShopRemote:Fire({
			Action = "EquipStyle",
			Banner = if kind ~= "Photocard" then id else nil,
			Photocard = if kind ~= "Banner" then id else nil,
		})
	elseif action == "Buy" then
		if PlayerData.Currencies.Won.Get() < (price or 0) then
			local spec = ShopCatalog.GetStyle(id)
			local what = if kind == "Set" then "set" else string.lower(kind)
			self:_notEnoughCoins(price, if spec then `{spec.Name} {what}` else nil)
			return
		end
		ShopRemote:Fire({ Action = "BuyStyle", Kind = kind, Id = id })
	end
end

function Shop:_redeem()
	local box = self._scroll.Codes.Face.CodeBox
	local code = string.upper((box.Text:gsub("%s", "")))
	if code == "" then
		Juice.Shake(box, 0.25)
		return
	end
	RewardsRemote:Fire({ Action = "RedeemCode", Code = code })
end

-- -------------------------------- Lifecycle ------------------------------- --

function Shop:Initialize(interface)
	self._interface = interface
	self._frame = interface:ResolveFrame("Interface", "Shop")
	self._frame.Visible = false
	local panel = self._frame.Panel
	local scroll = panel.Scroll
	self._scroll = scroll
	-- (full screen now: no FitPanel)
	self._off = {} -- sections whose content is hidden (_showSection)
	self._tab = TABS[1].Tab
	ButtonScale.ApplyToDescendants(panel)

	local j = self._janitor
	j:Add(panel.Header.Close.Activated:Connect(function()
		self._interface:Close(self.Name)
	end))
	j:Add(panel.Header.Balance.Plus.Activated:Connect(function()
		self:ScrollTo("Coins")
	end))

	-- featured + rotating sets
	j:Add(scroll.Featured.Face.Buy.Activated:Connect(function()
		self:_setAction(scroll.Featured.Face:GetAttribute("SetId"))
	end))
	for i = 1, 4 do
		local card = scroll.Sets["Set" .. i]
		j:Add(card.Action.Activated:Connect(function()
			self:_setAction(card:GetAttribute("SetId"))
		end))
	end

	-- stages + mic stands
	for _, kind in { "Stage", "Mic" } do
		for i = 1, 4 do
			local card = scroll.Pieces[kind .. i]
			j:Add(card.Action.Activated:Connect(function()
				self:_itemAction(kind, card:GetAttribute("ItemId"))
			end))
		end
	end

	-- banners + photocards (built by SeasonController/Build.ShopStyle)
	local style = scroll:FindFirstChild("Style")
	for i = 1, 4 do
		local card = style and style:FindFirstChild("Style" .. i)
		if card then
			for button, kind in { SetBuy = "Set", BannerBuy = "Banner", PhotocardBuy = "Photocard" } do
				j:Add(card[button].Activated:Connect(function()
					self:_styleAction(kind, card:GetAttribute("StyleId"))
				end))
			end
		end
	end

	-- Robux: debut pack, coin bundles, passes
	j:Add(scroll.Debut.Face.Buy.Activated:Connect(function()
		local pack = ShopCatalog.DebutPack
		if pack and hasDebut() then
			return -- already theirs (the button reads "Bought")
		end
		-- the starter bonus (same price, + tickets) while it runs
		promptProduct(if pack and not gift and bonusLeft() > 0 then pack.Bonus.ProductId else pack and pack.ProductId)
	end))
	-- bundles: whichever bundle the banner shows (fillBundle sets BundleId)
	local bundleFaces = {}
	if scroll:FindFirstChild("Headliner") then
		table.insert(bundleFaces, scroll.Headliner.Face)
	end
	if scroll:FindFirstChild("Bundles") then
		for i = 1, 3 do
			local b = scroll.Bundles:FindFirstChild("Bundle" .. i)
			if b then
				table.insert(bundleFaces, b.Face)
			end
		end
	end
	for _, face in bundleFaces do
		j:Add(face.Buy.Activated:Connect(function()
			local bundle = ShopCatalog.GetBundle(face:GetAttribute("BundleId") or "")
			if bundle and bundleBought(bundle.Id) >= (bundle.Limit or 1) then
				return -- at its limit (the button reads Bought / Sold out)
			end
			promptProduct(bundle and bundle.ProductId)
		end))
	end
	for i = 1, 5 do
		j:Add(scroll.Coins.Face["Bundle" .. i].Buy.Activated:Connect(function()
			local bundle = shownBundles()[i]
			promptProduct(bundle and bundle.ProductId)
		end))
	end
	local rolls = scroll:FindFirstChild("Rolls")
	for cardName, id in ROLL_CARDS do
		local face = rolls and rolls:FindFirstChild(cardName)
		for i = 1, 5 do -- (×1 ×5 ×12 ×25 ×50, like _fillRolls)
			local tile = face and face:FindFirstChild("Bundle" .. i)
			if tile then
				j:Add(tile.Buy.Activated:Connect(function()
					local bundle = ShopCatalog.RollBundlesFor(id)[i]
					promptProduct(bundle and bundle.ProductId)
				end))
			end
		end
		-- "You have n" stays right
		j:Add(LOCAL_PLAYER:GetAttributeChangedSignal(Currencies.Get(id).Attribute):Connect(function()
			self:_refresh()
		end))
	end
	for card, id in PASS_CARDS do
		j:Add(scroll.Passes[card].Action.Activated:Connect(function()
			promptPass(ShopCatalog.GetPass(id))
		end))
	end
	-- boost potions
	local boosts = scroll:FindFirstChild("Boosts")
	for i, boost in ShopCatalog.Boosts do
		local slot = boosts and boosts.Face:FindFirstChild("Potion" .. i)
		if slot then
			j:Add(slot.Buy.Activated:Connect(function()
				promptProduct(boost.ProductId)
			end))
		end
	end

	-- VIP perks popup
	local perks = self._frame:FindFirstChild("Perks")
	if perks then
		ButtonScale.ApplyToDescendants(perks.Card)
		local vipCard = scroll.Passes.VIP
		j:Add(vipCard.Info.Activated:Connect(function()
			self:_showPerks(true)
		end))
		j:Add(perks.Card.Close.Activated:Connect(function()
			self:_showPerks(false)
		end))
		j:Add(perks.Scrim.Activated:Connect(function()
			self:_showPerks(false)
		end))
		j:Add(perks.Card.Buy.Activated:Connect(function()
			local pass = ShopCatalog.GetPass("VIP")
			if pass and not ownsPass(pass.Id) then
				promptPass(pass)
			end
		end))
	end

	-- gifting: the sidebar's "Send a gift" → picker → gift mode; the tag's ✕ leaves it
	local giftHome = panel:FindFirstChild("Sidebar")
	if giftHome and giftHome:FindFirstChild("GiftButton") then
		j:Add(giftHome.GiftButton.Activated:Connect(function()
			Sounds.Play("Click")
			self:_showPicker(true)
		end))
	end
	if panel.Header:FindFirstChild("GiftTag") then
		j:Add(panel.Header.GiftTag.Exit.Activated:Connect(function()
			Sounds.Play("Click")
			self:StopGift()
		end))
	end
	local picker = self._frame:FindFirstChild("GiftPick")
	if picker then
		ButtonScale.ApplyToDescendants(picker.Card)
		for _, close in { picker.Scrim, picker.Card.Close } do
			j:Add(close.Activated:Connect(function()
				self:_showPicker(false)
			end))
		end
		j:Add(picker.Card.Go.Activated:Connect(function()
			if self._picked then
				Sounds.Play("Click")
				self:StartGift(self._picked)
			end
		end))
	end
	j:Add(GiftRemote:Connect(function(packet)
		if type(packet) ~= "table" then
			return
		end
		if packet.Message == "Owned" and gift and packet.To == gift.UserId then
			local owned = {}
			for _, key in { "Passes", "Sets", "Stages", "Mics", "Banners", "Photocards" } do
				owned[key] = {}
				for _, id in packet[key] or {} do
					owned[key][id] = true
				end
			end
			gift.Owned = owned
			gift.Away = packet.Away == true
			gift.Debut = packet.Debut == true
			gift.Bundles = packet.Bundles or {}
			self:_refresh()
		elseif packet.Message == "Result" then
			if not packet.Ok then
				-- no prompt opened, so the next purchase is your own again (PurchasedController)
				LOCAL_PLAYER:SetAttribute("GiftPrompt", nil)
			end
			Sounds.Play(if not packet.Ok then "Wrong" elseif packet.Action == "Upgrade" then "Upgrade" else "Success")
			self:_toast(packet.Text or "")
		elseif packet.Message == "Sent" then
			self:_toast(`Gift sent to {packet.To}!`)
			Sounds.Play("Success")
			-- what they own changed: ask again so the button reads "has it"
			if gift then
				GiftRemote:Fire({ Action = "Owned", To = gift.UserId })
			end
		end
	end), "Disconnect")
	-- the recipient left: back to shopping for yourself
	j:Add(Players.PlayerRemoving:Connect(function(p)
		if gift and p.UserId == gift.UserId then
			self:StopGift()
			self:_toast(`{p.DisplayName} left the server`)
		end
	end))

	-- sidebar tabs
	local sidebar = panel:FindFirstChild("Sidebar")
	if sidebar then
		for _, t in TABS do
			local tab = sidebar:FindFirstChild(t.Tab)
			if tab then
				j:Add(tab.Activated:Connect(function()
					if self._tab == t.Tab then
						return
					end
					Sounds.Play("Click")
					AnalyticsClient.Event("ShopTabOpened", 1, t.Tab)
					self:SetTab(t.Tab)
				end))
			end
		end
	end

	-- upgrades
	local upgrades = panel:FindFirstChild("Upgrades")
	if upgrades then
		for _, up in Upgrades.LIST do
			local card = upgrades:FindFirstChild(up.Key, true)
			if card then
				j:Add(card.Buy.Activated:Connect(function()
					self:_buyUpgrade(up.Key)
				end))
				local robux = card:FindFirstChild("Robux") :: GuiButton?
				if robux and ShopCatalog.PinSlot then
					j:Add(robux.Activated:Connect(function()
						if robux.Active and not gift then
							promptProduct(ShopCatalog.PinSlot.ProductId)
						end
					end))
				end
			end
		end
	end

	-- codes
	local codes = scroll.Codes.Face
	j:Add(codes.Redeem.Activated:Connect(function()
		self:_redeem()
	end))
	j:Add(codes.CodeBox.FocusLost:Connect(function(enter: boolean)
		if enter then
			self:_redeem()
		end
	end))

	-- server replies
	j:Add(ShopRemote:Connect(function(packet)
		if type(packet) == "table" and packet.Message == "Result" then
			-- a successful buy gets the full purchase reveal (PurchasedController) instead of a toast
			local bought = packet.Ok and (packet.Action == "BuySet" or packet.Action == "BuyItem" or packet.Action == "BuyStyle")
			if not bought then
				self:_toast(packet.Text or "")
			end
			-- equips chime too (stages, mics, sets, titles); styles already chime on the Banners click
			if packet.Ok and packet.Action ~= "EquipStyle" then
				Sounds.Play("Success")
			elseif not packet.Ok then
				Sounds.Play("Wrong")
			end
		end
	end), "Disconnect") -- BridgeNet2 connections have no Destroy
	j:Add(RewardsRemote:Connect(function(packet)
		if type(packet) == "table" and packet.Message == "Result" and packet.Action == "RedeemCode" then
			-- (RewardsController plays the success / wrong sound for every RewardsRemote reply)
			-- a code that worked gets the purchase reveal (PurchasedController) instead of a toast
			if packet.Ok then
				codes.CodeBox.Text = ""
			else
				self:_toast(packet.Text or "")
				Juice.Shake(codes.CodeBox, 0.25)
			end
		end
	end), "Disconnect")

	-- live data → redraw
	for _, path in {
		PlayerData.Currencies.Won,
		PlayerData.Inventory.Sets,
		PlayerData.Inventory.Stages,
		PlayerData.Inventory.Mics,
		PlayerData.Inventory.EquippedStage,
		PlayerData.Inventory.EquippedMic,
		PlayerData.Inventory.Banners,
		PlayerData.Inventory.Photocards,
		PlayerData.Inventory.Banner,
		PlayerData.Inventory.Photocard,
		PlayerData.Rewards.Claimed,
		PlayerData.Rewards.Bundles,
		PlayerData.GamePasses,
		PlayerData.Inventory.ShopUpgrades,
	} do
		j:Add(path.Observe(function()
			self:_refresh()
		end))
	end

	-- live Robux prices arrive in the background
	j:Add(Prices.Changed:Connect(function()
		self:_refresh()
	end))

	-- countdowns + rotation changes while open
	j:Add(task.spawn(function()
		while true do
			task.wait(1)
			if self.State == "Active" then
				self:_refresh()
			end
		end
	end), true)
end

-- section: "Coins" (or any section name) to land on it; nil starts at the top
function Shop:Activate(section: string?)
	self._frame.Visible = true
	self:_refresh()
	-- old tab names other screens may still open with
	-- "Gift": the HUD's Gifts button: the shop, then "who's it for?" (Shop.GiftPick)
	local giftPick = section == "Gift"
	if section == "Featured" or giftPick then
		section = nil -- (the Featured tab, not the set of the week)
	elseif section == "Sets" or section == "Stage" then
		section = "Featured" -- the Stage style page, from the top
	elseif section == "Items" then
		section = "PiecesTitle"
	elseif section == "Boosts" or section == "Passes" then
		section ..= "Title" -- (the section's heading, so it shows above the cards)
	elseif section == "Profile" then
		section = "StyleTitle"
	end
	self:SetTab(if section then TAB_OF[section] else nil)
	self:ScrollTo(section, true)
	if section then
		-- the canvas size settles a frame after the first fill
		task.defer(function()
			self:ScrollTo(section, true)
		end)
	end
	if self.State == "Active" or self.State == "Activating" then
		return Promise.resolve()
	end
	self.State = "Activating"
	return FrameTransition.Open(self._frame):andThen(function()
		self.State = "Active"
		if giftPick and not gift then
			self:_showPicker(true)
		end
	end)
end

function Shop:Deactivate()
	if self.State == "Inactive" or self.State == "Deactivating" then
		return Promise.resolve()
	end
	self.State = "Deactivating"
	return FrameTransition.Close(self._frame):andThen(function()
		self._frame.Visible = false
		self:_showPerks(false) -- the perks popup never reopens with the shop
		self:_showPicker(false)
		self:StopGift() -- (and gift mode ends with the shop)
		self.State = "Inactive"
	end)
end

function Shop:Destroy()
	self._janitor:Destroy()
end

return Shop
