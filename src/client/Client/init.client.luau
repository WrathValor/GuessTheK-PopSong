--| Require

-- Disable the Roblox menu's Reset Character action while keeping normal death respawns.
local StarterGui = game:GetService("StarterGui")
task.spawn(function()
	while true do
		local ok = pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", false)
		if ok then
			break
		end
		task.wait(1)
	end
end)

-- Start Scribe before controller initialization so slow startup cannot delay its handshake.
require(game:GetService("ReplicatedStorage").Modules.PlayerData)

-- The screens (the Interface and the Leaderboard signs, built in Studio) live in
-- ReplicatedStorage.Assets.ClientGui, not StarterGui: Roblox copies StarterGui into every
-- player's PlayerGui on the server and sends that copy over, so the ~30k-instance Interface
-- cost a full server-side copy per player and slowed every join. Each client copies them
-- itself here, once (they're ResetOnSpawn off), before the controllers look for them.
-- A gui that is (also) in StarterGui, e.g. moved back there to edit it in Studio, is left to
-- Roblox, so nothing is made twice.
do
	local Players = game:GetService("Players")
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local assets = game:GetService("ReplicatedStorage"):WaitForChild("Assets")
	local folder = assets:WaitForChild("ClientGui", 30)
	if folder then
		for _, gui in folder:GetChildren() do
			if gui:IsA("LayerCollector") and not StarterGui:FindFirstChild(gui.Name) and not playerGui:FindFirstChild(gui.Name) then
				gui:Clone().Parent = playerGui
			end
		end
	else
		warn("[Client] no ReplicatedStorage.Assets.ClientGui: the screens only come from StarterGui")
	end
end

for _, Controller in script:GetChildren() do
    if Controller:IsA("ModuleScript") then
        local Handler = require(Controller)
        if type(Handler.Start) == "function" then
            Handler.Start(Handler)
        end
    end
end
