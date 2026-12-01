--| gift
-- Sends a gift to anyone's Gifts inbox (Engine/GiftInbox), from you, tagged DEVELOPER. They
-- can be offline or in another server: it waits for them to claim.
--   gift Roblox Coins 5000 "Thanks for testing!"
--   gift #1234567 Set Candy   (a UserId: # first)
--   gift Friend Card twice-mina-for-you:mina:oneofone "Only one in the game"
--   kind: Coins | Tickets (item = amount), Set | Stage | Mic | StyleSet | Banner | Photocard | Pass (item = id),
--         Card (item = a binder card id, album:member:rarity: e.g. an Exclusive album's One of One)
-- Every argument autocompletes: the kind, then the item list for that kind (Cmdr/Types/GameTypes).

-- the item argument's type, from the kind typed before it
local ITEM_TYPES = {
	Coins = "integer",
	Tickets = "integer",
	Set = "giftSet",
	Stage = "giftStage",
	Mic = "giftMic",
	StyleSet = "giftStyle",
	Banner = "giftStyle",
	Photocard = "giftStyle",
	Pass = "shopPass",
	Card = "giftCard",
}

return {
	Name = "gift",
	Aliases = {},
	Description = "Sends a gift to anyone's Gifts inbox (online, offline, any server), from you.",
	Group = "Testing",
	Args = {
		{ Type = "playerId", Name = "to", Description = "Username, or #UserId (online or not)" },
		{ Type = "giftKind", Name = "kind", Description = "What to send" },
		function(command)
			local kind = command:GetArgument(2)
			local raw = kind and kind.RawValue or ""
			local itemType = ITEM_TYPES[raw]
			for name, t in ITEM_TYPES do
				if not itemType and string.lower(name) == string.lower(raw) then
					itemType = t
				end
			end
			return {
				Type = itemType or "string",
				Name = if itemType == "integer" then "amount" else "item",
				Description = if itemType == "integer" then "How many" elseif raw == "Card" then "Card id (album:member:rarity)" else "Which one",
			}
		end,
		{ Type = "string", Name = "note", Description = "A note on the gift", Optional = true },
	},
}
