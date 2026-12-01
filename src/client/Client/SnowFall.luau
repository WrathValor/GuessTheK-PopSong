--| SnowFall
-- Falling snow for the Christmas map. Map.Christmas.SnowFall (built in Studio: a flat,
-- invisible Part with a ParticleEmitter, lives only in the place, not in Rojo) is kept above the
-- camera on this client, so snow only falls where you're looking from instead of across the
-- whole map. Particles stay where they were emitted (LockedToPart off), so moving the part
-- doesn't drag them. No Christmas folder (the decorations taken down) = no snow.

-- -------------------------------- Services -------------------------------- --
local RunService = game:GetService("RunService")

-- ------------------------------- Constants -------------------------------- --
local HEIGHT = 30 -- studs above the camera

local SnowFall = {}

function SnowFall.Start()
	task.spawn(function()
		local map = workspace:WaitForChild("Map", 30)
		local christmas = map and map:WaitForChild("Christmas", 15)
		local emitter = christmas and christmas:WaitForChild("SnowFall", 15)
		if not (emitter and emitter:IsA("BasePart")) then
			return
		end
		RunService:BindToRenderStep("SnowFall", Enum.RenderPriority.Camera.Value + 1, function()
			if not emitter.Parent then
				RunService:UnbindFromRenderStep("SnowFall")
				return
			end
			local cam = workspace.CurrentCamera
			if cam then
				-- a little ahead of where you look, so it's falling in front of you
				local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
				emitter.CFrame = CFrame.new(cam.CFrame.Position + look * 14 + Vector3.new(0, HEIGHT, 0))
			end
		end)
	end)
end

return SnowFall
