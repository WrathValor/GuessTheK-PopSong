--| SeoulStreet (Studio map builder, Edit mode)
-- Generates the K-POPPED! high street as real instances in Workspace.SeoulStreet. Nothing here runs
-- in the game: run it from the command bar in Edit mode, look at the result, then save the place.
--
--   local Street = require(game.ServerScriptService.MapBuild.SeoulStreet)
--   Street.Build()                      -- everything (replaces what it built last time)
--   Street.Build({ "Buildings" })       -- only some sections: Ground, Buildings, Gateway, Streetscape,
--                                       -- Plaza, SwapPark, Skyline
--   Street.Rebuild("N4_Cafe")           -- one building, after editing its lot in Config
--   Street.ImportAssets()               -- load the Creator Store trees into ServerStorage as templates
--   Street.AdoptFixtures()              -- stand the game's pieces (stages, screens, machines) at their spots
--   Street.Switchover()                 -- once: make the street the game's map (see below)
--   Street.Lighting()                   -- apply Config.Lighting to the place
--   Street.Count()                      -- parts / lights / signs, to keep an eye on the budget
--
-- Layout of what it makes (after the switchover the street lives inside the game's map):
--   Workspace.Map.SeoulStreet.Generated   rebuilt freely, never edit by hand (your edits would be lost)
--   Workspace.Map.SeoulStreet.Fixtures    decor copies the builder only moves (the hanok gate)
--   Workspace.Map.DuelStages, .PartyStages, .Landmarks, .StreetMachines, .DailySongBooth,
--     .Christmas, .Street.StreetProps, .SpawnLocation    the game's own pieces (its code finds
--     them by these names); AdoptFixtures stands them, nothing here creates or deletes them
--
-- Modules: Config (all the settings) · Kit (drawing helpers) · Building · Interiors · Signs · Props ·
-- Ground · Landmarks · Skyline. Start with Config; most changes never need the others.

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local LightingService = game:GetService("Lighting")

local Config = require(script.Config)
local Kit = require(script.Kit)
local Building = require(script.Building)
local Ground = require(script.Ground)
local Landmarks = require(script.Landmarks)
local Skyline = require(script.Skyline)

local SeoulStreet = {}
SeoulStreet.Config = Config

local SECTIONS = { "Ground", "Buildings", "Gateway", "Streetscape", "Plaza", "SwapPark", "Skyline" }

--| Folders

local function folder(parent: Instance, name: string, className: string?): Instance
	local found = parent:FindFirstChild(name)
	if not found then
		found = Instance.new(className or "Folder")
		found.Name = name
		found.Parent = parent
	end
	return found
end

local function mapRoot(): Instance
	return workspace:FindFirstChild(Config.Parent) or workspace
end

local function roots(): (Instance, Instance)
	local root = folder(mapRoot(), Config.ModelName)
	return folder(root, "Generated"), folder(root, "Fixtures")
end

local function lotCFrame(lot): CFrame
	local street = Config.Street
	local top = street.SidewalkHeight
	if lot.At then
		return Config.Origin * CFrame.new(lot.At[1], top, lot.At[2]) * CFrame.Angles(0, math.rad(lot.At[3] or 0), 0)
	end
	local z = street.FacadeZ + (lot.Setback or 0)
	lot.Kerb = z - street.RoadHalfWidth - 0.7 -- how far the pavement runs from the shop front to the kerb
	if lot.Side == "N" then
		return Config.Origin * CFrame.new(lot.X, top, -z)
	end
	return Config.Origin * CFrame.new(lot.X, top, z) * CFrame.Angles(0, math.pi, 0)
end

--| Sections. Each returns the models it made; Build parents them one at a time so Studio stays alive.

local BUILDERS = {}

function BUILDERS.Ground()
	return { Ground.build() }
end

function BUILDERS.Buildings()
	local made = {}
	for _, lot in Config.Lots do
		lot.CFrame = lotCFrame(lot)
		table.insert(made, Building.build(lot))
		task.wait()
	end
	return made
end

function BUILDERS.Gateway()
	return { Landmarks.Gateway() }
end

function BUILDERS.Streetscape()
	return { Landmarks.Streetscape() }
end

function BUILDERS.Plaza()
	return { Landmarks.Plaza() }
end

function BUILDERS.SwapPark()
	return { Landmarks.SwapPark() }
end

function BUILDERS.Skyline()
	return Skyline.build()
end

--| Build

function SeoulStreet.Build(only: { string }?): string
	local generated = roots()
	if not only then
		-- a full build also clears out sections that no longer exist
		for _, section in generated:GetChildren() do
			if not BUILDERS[section.Name] then
				section:Destroy()
			end
		end
	end
	for _, name in only or SECTIONS do
		local builder = BUILDERS[name]
		assert(builder, "SeoulStreet: no section called " .. tostring(name))
		local old = generated:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		local section = Instance.new("Folder")
		section.Name = name
		section.Parent = generated
		for _, model in builder() do
			model.Parent = section
			task.wait()
		end
	end
	ChangeHistoryService:SetWaypoint("SeoulStreet build")
	return SeoulStreet.Count()
end

function SeoulStreet.Rebuild(lotName: string)
	local generated = roots()
	local buildings = folder(generated, "Buildings")
	for _, lot in Config.Lots do
		if lot.Name == lotName then
			local old = buildings:FindFirstChild(lotName)
			if old then
				old:Destroy()
			end
			lot.CFrame = lotCFrame(lot)
			Building.build(lot).Parent = buildings
			ChangeHistoryService:SetWaypoint("SeoulStreet rebuild " .. lotName)
			return
		end
	end
	error("SeoulStreet: no lot called " .. lotName)
end

--| Assets

-- Loads each tree in Config.Assets.Trees from the Creator Store and turns it into a template the
-- builder clones: ServerStorage.<Config.Assets.Folder>.Trees.<name>, a Model standing on its base at
-- the origin, sized in studs, anchored, with only the trunk solid. Scripts, welds, cameras and
-- anything else that isn't the tree are thrown away.
function SeoulStreet.ImportAssets(): string
	local store = folder(game:GetService("ServerStorage"), Config.Assets.Folder)
	local trees = Instance.new("Folder")
	trees.Name = "Trees"
	local made = {}
	for name, spec in Config.Assets.Trees do
		local model = Instance.new("Model")
		model.Name = name
		model:SetAttribute("Credit", spec.Credit)
		local trunk: BasePart? = nil
		local leaves: BasePart? = nil
		for _, root in game:GetObjects("rbxassetid://" .. spec.AssetId) do
			for _, item in root:GetDescendants() do
				if item:IsA("LuaSourceContainer") or item:IsA("JointInstance") or item:IsA("Camera") or item:IsA("ValueBase") then
					item:Destroy()
				elseif item:IsA("ParticleEmitter") and spec.PetalRate then
					item.Rate = spec.PetalRate
				end
			end
			for _, part in root:GetDescendants() do
				if part:IsA("BasePart") then
					if part.Name == spec.Trunk and not trunk then
						trunk = part
						part.Name = "Trunk"
					elseif part.Name == spec.Leaves and not leaves then
						leaves = part
						part.Name = "Leaves"
					end
					part.Anchored = true
					part.CanTouch = false
					part.CanCollide = part == trunk
					part.CanQuery = part == trunk
					part.CastShadow = part == trunk or part == leaves
					if part.Transparency > 1 then
						part.Transparency = 1
					end
					part.Parent = model
				end
			end
		end
		if trunk and leaves then
			local base = trunk.CFrame * Vector3.new(spec.Base[1], -trunk.Size.Y / 2, spec.Base[2])
			local top = leaves.Position.Y + leaves.Size.Y / 2
			model.WorldPivot = CFrame.new(base)
			model:ScaleTo(spec.Height / (top - base.Y))
			model:PivotTo(CFrame.identity)
			model.Parent = trees
			table.insert(made, name)
		end
	end
	local old = store:FindFirstChild("Trees")
	if old then
		old:Destroy()
	end
	trees.Parent = store
	table.sort(made)
	return "tree templates: " .. table.concat(made, ", ")
end

--| Fixtures

-- Turns a machine so its body stands upright with its front facing spec.Face.
local function upright(fixture: Instance, spec)
	local body = fixture:FindFirstChild(spec.Upright, true)
	local front = fixture:FindFirstChild(spec.Front, true)
	if not (fixture:IsA("Model") and body and front) then
		return
	end
	local toFront = body.CFrame:VectorToObjectSpace(front.Position - body.Position)
	local frontLocal = if math.abs(toFront.X) > math.abs(toFront.Z) then Vector3.new(math.sign(toFront.X), 0, 0) else Vector3.new(0, 0, math.sign(toFront.Z))
	local face = Config.Origin:VectorToWorldSpace(Vector3.new(table.unpack(spec.Face))).Unit
	local localFrame = CFrame.fromMatrix(Vector3.zero, frontLocal, Vector3.yAxis, frontLocal:Cross(Vector3.yAxis))
	local worldFrame = CFrame.fromMatrix(Vector3.zero, face, Vector3.yAxis, face:Cross(Vector3.yAxis))
	local target = CFrame.new(body.Position) * worldFrame * localFrame:Inverse()
	fixture:PivotTo(target * body.CFrame:Inverse() * fixture:GetPivot())
end

local function stand(fixture: PVInstance, spec)
	-- Start from where the draft had it every time, so running this twice never moves it twice.
	local draft = fixture:GetAttribute("DraftCFrame")
	if not draft then
		draft = fixture:GetPivot()
		local draftLow = fixture:GetAttribute("DraftLowY") -- set by an older version that lifted in place
		if draftLow then
			draft += Vector3.new(0, draftLow - Kit.bounds(fixture).Y, 0)
		end
		fixture:SetAttribute("DraftCFrame", draft)
	end
	fixture:PivotTo(draft)

	if spec.Upright then
		upright(fixture, spec)
	end
	if spec.Turn then
		-- spin about its own middle (the screens' faces point the way they did on the old map)
		local low, high = Kit.bounds(fixture)
		local middle = CFrame.new((low + high) / 2)
		fixture:PivotTo(middle * CFrame.Angles(0, math.rad(spec.Turn), 0) * middle:Inverse() * fixture:GetPivot())
	end
	if spec.LookAt and spec.X then
		-- turn it to face a point (its front is the side the pivot's LookVector points to)
		local here = fixture:GetPivot().Position
		local toward = Config.Origin:VectorToWorldSpace(Vector3.new(spec.LookAt[1] - spec.X, 0, spec.LookAt[2] - spec.Z))
		fixture:PivotTo(CFrame.lookAt(here, here + toward))
	end
	local low, high = Kit.bounds(fixture)
	local centre = (low + high) / 2
	local by = Vector3.new(0, spec.Lift or 0, 0)
	if spec.X then
		local target = Config.Origin * Vector3.new(spec.X, 0, spec.Z)
		by += Vector3.new(target.X - centre.X, 0, target.Z - centre.Z)
	end
	if spec.Floor then
		by = Vector3.new(by.X, (Config.Origin * Vector3.new(0, spec.Floor, 0)).Y - low.Y, by.Z)
	end
	fixture:PivotTo(fixture:GetPivot() + by)

	if spec.Size and fixture:IsA("BasePart") then
		fixture.Size = Vector3.new(table.unpack(spec.Size))
	end
	if spec.Enable and fixture:IsA("SpawnLocation") then
		fixture.Enabled = true
	end
	if spec.Tone then
		for _, part in fixture:GetDescendants() do
			if part:IsA("BasePart") and string.match(part.Name, spec.Tone.Match) then
				part.Material = Enum.Material[spec.Tone.Material]
				part.Color = Color3.fromHex(spec.Tone.Color)
			end
		end
	end
end

local function find(root: Instance?, path: string): Instance?
	local found = root
	for _, step in string.split(path, ".") do
		found = found and found:FindFirstChild(step)
	end
	return found
end

-- The containers on the way to `path` (Models), made in Map if missing.
local function container(root: Instance, path: string): Instance
	local steps = string.split(path, ".")
	local at = root
	for index = 1, #steps - 1 do
		at = folder(at, steps[index], "Model")
	end
	return at
end

local function legacy(): Instance?
	return game:GetService("ServerStorage"):FindFirstChild("Map_Legacy")
end

-- Finds a fixture where it lives now, or takes it from the old map the first time.
local function adopt(spec): Instance?
	local _, fixtures = roots()
	if not spec.Path then
		return fixtures:FindFirstChild(spec.Name)
	end
	local map = mapRoot()
	local fixture = find(map, spec.Path)
	if fixture then
		return fixture
	end
	local old = find(legacy(), spec.Path)
	if not old then
		return nil
	end
	local steps = string.split(spec.Path, ".")
	local parent = container(map, spec.Path)
	if spec.Pick then
		-- a fresh container holding only the picked children of the old one
		local model = Instance.new("Model")
		model.Name = steps[#steps]
		for _, child in old:GetChildren() do
			if table.find(spec.Pick, child.Name) then
				child.Parent = model
			end
		end
		model.Parent = parent
		return model
	end
	old.Parent = parent
	return old
end

-- Stands every fixture at its Config spot. Safe to run again after editing Config.Fixtures.
function SeoulStreet.AdoptFixtures(): string
	local report = {}
	for _, spec in Config.Fixtures do
		local fixture = adopt(spec)
		if fixture then
			stand(fixture :: PVInstance, spec)
		else
			table.insert(report, "missing " .. spec.Name)
		end
	end
	ChangeHistoryService:SetWaypoint("SeoulStreet fixtures")
	return if #report == 0 then "all fixtures placed" else table.concat(report, ", ")
end

--| Switchover

-- The world transform that carries `live` onto `copy` (same model, different pose), found from a
-- part both have at the same path with the same size.
local function match(copy: Instance, live: Instance): CFrame?
	if copy:IsA("BasePart") and live:IsA("BasePart") then
		return copy.CFrame * live.CFrame:Inverse()
	end
	for _, part in copy:GetDescendants() do
		if part:IsA("BasePart") then
			local twin = find(live, string.sub(part:GetFullName(), #copy:GetFullName() + 2))
			if twin and twin:IsA("BasePart") and (twin.Size - part.Size).Magnitude < 0.01 then
				return part.CFrame * twin.CFrame:Inverse()
			end
		end
	end
	return nil
end

-- One time only: makes the street the game's map.
--   1. the old Workspace.Map goes to ServerStorage.Map_Legacy (kept, to roll back)
--   2. a new Workspace.Map holds the street (Map.SeoulStreet)
--   3. the game's pieces come over from the old map at the same names: duel + party stages, the
--      big screen, leaderboards, street machines, the Daily Song booth, the Christmas tree and
--      snow, the Fan Club machines, the spawn. Each takes the exact pose of the draft copy it
--      replaces; the copies go to ServerStorage.SeoulStreet_RetiredCopies
-- To roll back: delete Workspace.Map, move Map_Legacy back to Workspace and rename it Map.
function SeoulStreet.Switchover(): string
	local ServerStorage = game:GetService("ServerStorage")
	assert(not legacy(), "SeoulStreet: already switched over (ServerStorage.Map_Legacy exists)")
	local street = workspace:FindFirstChild(Config.ModelName)
	assert(street, "SeoulStreet: build the street first (Workspace." .. Config.ModelName .. ")")
	local old = workspace:FindFirstChild(Config.Parent)
	assert(old, "SeoulStreet: no Workspace." .. Config.Parent .. " to replace")

	old.Name = "Map_Legacy"
	old.Parent = ServerStorage
	local rootSpawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if rootSpawn then
		rootSpawn.Name = "SpawnLocation_Root"
		rootSpawn.Enabled = false
		rootSpawn.Parent = old
	end
	local map = Instance.new("Model")
	map.Name = Config.Parent
	map:SetAttribute("SeoulStreet", true)
	map.Parent = workspace
	street.Parent = map

	local _, fixtures = roots()
	local retired = folder(ServerStorage, "SeoulStreet_RetiredCopies")
	for _, spec in Config.Fixtures do
		local fixture = adopt(spec)
		local copy = spec.Copy and fixtures:FindFirstChild(spec.Copy)
		if fixture and copy then
			-- start the live one from the copy's draft pose, so it lands exactly where the copy is
			local carry = match(copy, fixture)
			local draft = copy:GetAttribute("DraftCFrame")
			if carry and draft then
				local offset = (copy :: PVInstance):GetPivot():Inverse() * carry * (fixture :: PVInstance):GetPivot()
				fixture:SetAttribute("DraftCFrame", draft * offset)
			end
			copy.Parent = retired
		end
	end
	-- the draft's other stand-ins
	for _, child in fixtures:GetChildren() do
		if child.Name ~= "Gate" then
			child.Parent = retired
		end
	end
	local report = SeoulStreet.AdoptFixtures()
	ChangeHistoryService:SetWaypoint("SeoulStreet switchover")
	return report
end

--| Lighting

local function apply(instance: Instance, props: { [string]: any })
	for key, value in props do
		(instance :: any)[key] = if typeof(value) == "string" then Color3.fromHex(value) else value
	end
end

function SeoulStreet.Lighting()
	local settings = Config.Lighting
	apply(LightingService, settings.Properties)
	for name, className in { Atmosphere = "Atmosphere", Bloom = "BloomEffect", Grade = "ColorCorrectionEffect" } do
		local effect = LightingService:FindFirstChild(name)
		if not effect then
			effect = Instance.new(className)
			effect.Name = name
			effect.Parent = LightingService
		end
		apply(effect, settings[name])
	end
	ChangeHistoryService:SetWaypoint("SeoulStreet lighting")
end

--| Budget

function SeoulStreet.Count(): string
	local generated = roots()
	local lines = {}
	local total = { 0, 0, 0 }
	for _, section in generated:GetChildren() do
		local parts, lights, signs = 0, 0, 0
		for _, item in section:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
			elseif item:IsA("Light") then
				lights += 1
			elseif item:IsA("SurfaceGui") then
				signs += 1
			end
		end
		total[1] += parts
		total[2] += lights
		total[3] += signs
		table.insert(lines, string.format("%-12s %5d parts %4d lights %4d signs", section.Name, parts, lights, signs))
	end
	table.insert(lines, string.format("%-12s %5d parts %4d lights %4d signs", "TOTAL", total[1], total[2], total[3]))
	return table.concat(lines, "\n")
end

return SeoulStreet
