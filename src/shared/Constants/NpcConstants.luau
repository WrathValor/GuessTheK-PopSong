--| NpcConstants
-- The street NPCs (design boards "108 · NPC name tag", "109 · NPC dialogue"). Each lives in
-- Workspace.Map.StreetMachines under its key (a rig built in Studio, with the B name tag over
-- its head: DialogueController/Build.NpcTag). Pressing E on one (Client/StreetScreens) opens
-- the Dialogue frame: its name + job, its line, and its options.
--   Option.Open  = { frame, opts } the interface frame the option opens
--   Option.Soon  = true: shown with a SOON chip and can't be picked yet
--   Colour       = the job ribbon's colour (it says what they do: mint = trade-ins)
--   Idle         = the animation each client loops on the NPC (Client/StreetScreens)

return table.freeze({
	TradeIn = table.freeze({
		Name = "Martin",
		Job = "Duplicate Exchanger",
		Colour = "A7E9B8",
		Portrait = "B9A6FF", -- the portrait's backdrop
		Idle = "rbxassetid://507766388", -- Roblox's R15 idle
		Line = "Got duplicates gathering dust? Hand me your spares and I'll swap them for something rarer. Or I can make a card you love even better.",
		Options = table.freeze({
			table.freeze({ Label = "Trade-in", Sub = "Spares for a rarer card", Colour = "A7E9B8", Open = { "Albums", { Page = "Trade" } } }),
			table.freeze({ Label = "Upgrades", Sub = "Level up a card you own", Colour = "B9A6FF", Open = { "Albums", { Page = "Upgrades" } } }),
		}),
	}),
})
