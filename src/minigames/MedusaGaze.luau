--!strict
-- MedusaGaze (ModuleScript in ServerStorage > MiniGames)
-- Red light, green light with Medusa. Everyone starts on a line at one end of the arena; Medusa stands on a
-- pedestal at the other end with her back turned.
--   While her back is turned, run towards her.
--   Just before she turns, her snakes glow and the status says she stirs. Sometimes it's a fake-out: she twitches
--     and turns back away.
--   When she looks (eyes glow green), anyone she can see moving is turned to stone and is out. Their stone statue
--     stays where they stood. Broken columns and statues block her view: hide behind one and you're safe.
-- The first player to touch Medusa wins. At the time limit, the player closest to her wins.
-- Everything (Medusa, pedestal, start line, columns, statues) is made by this script and removed after the round.
-- Server-only; no client script.
-- Looks: J-Rose's medusa_v01 meshes (ReplicatedStorage.ModelAssets) are loaded once per server with
-- AssetService:CreateMeshPartAsync and cloned each round. Anything that fails to load falls back to the old
-- block version, so the game still runs. The meshes are only the look: collision and line of sight still use
-- invisible parts with the same sizes as before (new decor pieces use box collision).

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MedusaGaze = {}
MedusaGaze.Name = "Medusa's Gaze"
MedusaGaze.Description = "Sneak up on Medusa while her back is turned. If she sees you move, you turn to stone! First to touch her wins."

-- round
local COUNTDOWN = 3
local ROUND_LIMIT = 150
local CHECK = 0.05

-- layout (z runs from the start line towards Medusa)
local START_Z = 160
local START_HALF = 70 -- the start line runs from x -70 to 70
local MEDUSA_Z = -165
local PEDESTAL_R = 7
local PEDESTAL_H = 5
local TOUCH_R = 10 -- this close to the pedestal's centre counts as touching her
local COLUMNS = {
	Vector3.new(-50, 0, -115),
	Vector3.new(40, 0, -85),
	Vector3.new(-15, 0, -45),
	Vector3.new(60, 0, -15),
	Vector3.new(-62, 0, 20),
	Vector3.new(18, 0, 50),
	Vector3.new(-35, 0, 88),
	Vector3.new(55, 0, 112),
}

-- timing (start of round -> end of round)
local BACK_MIN = { 3, 1.5 } -- seconds her back is turned
local BACK_MAX = { 6, 3.5 }
local WARN = { 0.9, 0.45 } -- snakes glow this long before she turns
local FAKE_CHANCE = 0.25
local GAZE_MIN = 2.5
local GAZE_MAX = 4
local TURN_TIME = 0.3
local GRACE = 0.35 -- after she has turned, this long to stop (covers network lag)

-- what counts as moving while she looks
local MOVE_DIST = 1.2
local MOVE_SPEED = 3
local JUMP_SPEED = 4

local ROBE = Color3.fromRGB(46, 84, 62)
local SKIN = Color3.fromRGB(150, 176, 140)
local SNAKE = Color3.fromRGB(70, 130, 60)
local SNAKE_GLOW = Color3.fromRGB(150, 255, 90)
local EYE_OFF = Color3.fromRGB(30, 40, 30)
local EYE_ON = Color3.fromRGB(120, 255, 120)
local MARBLE = Color3.fromRGB(225, 220, 208)
local STONE = Color3.fromRGB(128, 128, 124)

-- mesh version (colours from the medusa_v01 README)
local MESH_EYE_OFF = Color3.fromRGB(209, 219, 199)
local MESH_SNAKE_EYE_OFF = Color3.fromRGB(70, 110, 40)
local MESH_SNAKE_EYE_ON = Color3.fromRGB(153, 255, 51)
local MESH_EYE_OFFSET = Vector3.new(0, 10.46, -4.02) -- her eyes, from the pivot (middle of the pedestal top)
-- where each mesh sits, from its pivot (manifest.json "center")
local CENTER: { [string]: Vector3 } = {
	Medusa_Body = Vector3.new(0.0111, 8.0028, -2.4252),
	Medusa_Tail = Vector3.new(0.2811, 3.1301, 0.2401),
	Medusa_Snakes = Vector3.new(0.2284, 12.871, -4.332),
	Medusa_Eyes = Vector3.new(0, 10.4556, -4.0175),
	Medusa_SnakeEyes = Vector3.new(0.1749, 13.21, -4.2709),
	Pedestal = Vector3.new(0, 2.5, 0),
	Column_Tall = Vector3.new(0, 7.3576, 0),
	Column_Mid = Vector3.new(0, 5.3647, 0),
	Column_Drum = Vector3.new(-0.1772, 2.2, -0.1072),
	Rubble = Vector3.new(0.4887, 1.0965, 0.0373),
	Statue_Run = Vector3.new(0.2948, 2.6211, -0.1),
	Statue_Shield = Vector3.new(-0.031, 2.6925, -0.1),
}
local MEDUSA_PARTS = { "Medusa_Tail", "Medusa_Body", "Medusa_Snakes", "Medusa_Eyes", "Medusa_SnakeEyes" }
-- extra cover in the field (pivot on the floor); they face Medusa
local DECOR = {
	{ name = "Statue_Run", at = Vector3.new(-25, 0, -80), yaw = 0 },
	{ name = "Statue_Shield", at = Vector3.new(30, 0, 10), yaw = 0 },
	{ name = "Column_Drum", at = Vector3.new(-45, 0, 60), yaw = 30 },
	{ name = "Column_Drum", at = Vector3.new(35, 0, -130), yaw = -50 },
}
local LOAD_WAIT = 8 -- seconds a round waits for the meshes before using the block version

-- mesh templates, loaded once per server
local templates: { [string]: MeshPart } = {}
local loading = false
local loaded = false

local function loadTemplates()
	if loading then
		return
	end
	loading = true
	local ok, assets = pcall(function()
		return require(ReplicatedStorage:WaitForChild("ModelAssets", 5) :: ModuleScript) :: any
	end)
	local set = ok and assets and assets.medusa_v01
	if not set then
		warn("[MedusaGaze] ModelAssets.medusa_v01 not found; using the block version")
		loaded = true
		return
	end
	local pending = 0
	for name, a in pairs(set) do
		pending += 1
		task.spawn(function()
			local okMesh, mp = pcall(function()
				return AssetService:CreateMeshPartAsync(a.mesh, { CollisionFidelity = Enum.CollisionFidelity.Box })
			end)
			if okMesh and mp then
				mp.Name = name
				if a.texture then
					mp.TextureID = a.texture
				end
				mp.Anchored = true
				mp.CanCollide = false
				mp.CanQuery = false
				mp.CanTouch = false
				templates[name] = mp
			else
				warn("[MedusaGaze] could not load mesh " .. name .. ": " .. tostring(mp))
			end
			pending -= 1
			if pending == 0 then
				loaded = true
			end
		end)
	end
end

local function waitForTemplates()
	loadTemplates()
	local t = 0
	while not loaded and t < LOAD_WAIT do
		t += task.wait(0.1)
	end
end

-- a copy of a loaded mesh at cf, or nil if it didn't load
local function mesh(name: string, parent: Instance, cf: CFrame): MeshPart?
	local t = templates[name]
	if not t then
		return nil
	end
	local m = t:Clone()
	m.CFrame = cf
	m.Parent = parent
	return m
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function lerp(range: { number }, k: number): number
	return range[1] + (range[2] - range[1]) * math.clamp(k, 0, 1)
end

type Medusa = {
	model: Model,
	base: Vector3,
	snakes: { BasePart },
	eyes: { BasePart },
	light: SpotLight,
	isMesh: boolean,
}

-- the light that shines from her eyes while she looks
local function gazeLight(model: Model, cf: CFrame): SpotLight
	local holder = part(model, "GazeLight", Vector3.new(0.2, 0.2, 0.2), cf, EYE_OFF, Enum.Material.SmoothPlastic)
	holder.CanCollide = false
	holder.CanQuery = false
	holder.Transparency = 1
	local light = Instance.new("SpotLight")
	light.Color = EYE_ON
	light.Range = 60
	light.Angle = 70
	light.Brightness = 0
	light.Face = Enum.NormalId.Front
	light.Parent = holder
	return light
end

-- the medusa_v01 meshes around the pivot (middle of the pedestal top), facing -Z; nil if any didn't load
local function buildMeshMedusa(parent: Instance, base: Vector3): Medusa?
	for _, name in ipairs(MEDUSA_PARTS) do
		if not templates[name] then
			return nil
		end
	end
	local model = Instance.new("Model")
	model.Name = "Medusa"
	local parts: { [string]: MeshPart } = {}
	for _, name in ipairs(MEDUSA_PARTS) do
		local m = mesh(name, model, CFrame.new(CENTER[name]) * CFrame.Angles(0, math.pi, 0))
		if m then
			parts[name] = m
		end
	end
	local eyes = parts.Medusa_Eyes
	eyes.Material = Enum.Material.Neon
	eyes.Color = MESH_EYE_OFF
	local snakeEyes = parts.Medusa_SnakeEyes
	snakeEyes.Material = Enum.Material.SmoothPlastic
	snakeEyes.Color = MESH_SNAKE_EYE_OFF
	local light = gazeLight(model, CFrame.new(MESH_EYE_OFFSET + Vector3.new(0, 0, -0.6)))
	model.WorldPivot = CFrame.new()
	model.Parent = parent
	model:PivotTo(CFrame.new(base))
	return { model = model, base = base, snakes = { snakeEyes }, eyes = { eyes }, light = light, isMesh = true }
end

-- Medusa is built around her feet at the origin, facing -Z, then placed with PivotTo
local function buildMedusa(parent: Instance, base: Vector3): Medusa
	local meshMedusa = buildMeshMedusa(parent, base)
	if meshMedusa then
		return meshMedusa
	end
	local model = Instance.new("Model")
	model.Name = "Medusa"
	model.Parent = parent
	local function mp(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = part(model, name, size, cf, color, mat, shape)
		p.CanCollide = false
		return p
	end
	-- a long robe (cone-ish: three stacked cylinders), arms, head
	local robe = mp("Robe", Vector3.new(4, 7, 7), CFrame.new(0, 2, 0) * CFrame.Angles(0, 0, math.rad(90)), ROBE, Enum.Material.Fabric, Enum.PartType.Cylinder)
	model.PrimaryPart = robe
	mp("Waist", Vector3.new(4, 5.4, 5.4), CFrame.new(0, 6, 0) * CFrame.Angles(0, 0, math.rad(90)), ROBE, Enum.Material.Fabric, Enum.PartType.Cylinder)
	mp("Chest", Vector3.new(4.5, 4.4, 3), CFrame.new(0, 9.6, 0), ROBE, Enum.Material.Fabric)
	mp("ArmL", Vector3.new(1.3, 5, 1.3), CFrame.new(-2.9, 9.4, -0.6) * CFrame.Angles(math.rad(25), 0, math.rad(-12)), SKIN, Enum.Material.SmoothPlastic)
	mp("ArmR", Vector3.new(1.3, 5, 1.3), CFrame.new(2.9, 9.4, -0.6) * CFrame.Angles(math.rad(25), 0, math.rad(12)), SKIN, Enum.Material.SmoothPlastic)
	mp("Neck", Vector3.new(1.2, 1, 1.2), CFrame.new(0, 12.2, 0), SKIN, Enum.Material.SmoothPlastic)
	mp("Head", Vector3.new(3.2, 3.2, 3.2), CFrame.new(0, 14, 0), SKIN, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	local eyes: { BasePart } = {}
	for _, x in ipairs({ -0.6, 0.6 }) do
		local e = mp("Eye", Vector3.new(0.5, 0.35, 0.3), CFrame.new(x, 14.3, -1.45), EYE_OFF, Enum.Material.Neon)
		table.insert(eyes, e)
	end
	-- snake hair: wriggly chains of balls coming out of the head
	local snakes: { BasePart } = {}
	for i = 1, 12 do
		local a = (i - 0.5) / 12 * 2 * math.pi
		local dir = Vector3.new(math.cos(a), 0.55 + (i % 3) * 0.2, math.sin(a)).Unit
		local p = Vector3.new(0, 14.4, 0) + dir * 1.3
		for seg = 1, 4 do
			local size = 0.75 - seg * 0.1
			table.insert(snakes, mp("Snake", Vector3.one * size, CFrame.new(p), SNAKE, Enum.Material.SmoothPlastic, Enum.PartType.Ball))
			local wiggle = Vector3.new(math.cos(a + seg), 0, math.sin(a + seg)) * 0.25
			p += dir * 0.6 + wiggle + Vector3.new(0, -0.15 * seg, 0)
		end
	end
	local holder = mp("GazeLight", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 14.3, -1.6), EYE_OFF, Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	local light = Instance.new("SpotLight")
	light.Color = EYE_ON
	light.Range = 60
	light.Angle = 70
	light.Brightness = 0
	light.Face = Enum.NormalId.Front
	light.Parent = holder
	model:PivotTo(CFrame.new(base))
	return { model = model, base = base, snakes = snakes, eyes = eyes, light = light, isMesh = false }
end

-- turn Medusa: 0 = back to the players (facing -Z), 180 = looking at them
local function face(m: Medusa, deg: number)
	m.model:PivotTo(CFrame.new(m.base) * CFrame.Angles(0, math.rad(deg), 0))
end

local function glowSnakes(m: Medusa, on: boolean)
	for _, s in ipairs(m.snakes) do
		if m.isMesh then
			s.Color = if on then MESH_SNAKE_EYE_ON else MESH_SNAKE_EYE_OFF
		else
			s.Color = if on then SNAKE_GLOW else SNAKE
		end
		s.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function eyesOn(m: Medusa, on: boolean)
	for _, e in ipairs(m.eyes) do
		e.Color = if on then EYE_ON elseif m.isMesh then MESH_EYE_OFF else EYE_OFF
	end
	m.light.Brightness = if on then 3 else 0
end

-- a grey stone copy of a player's character, left where they stood
local function makeStatue(char: Model, parent: Instance)
	local was = char.Archivable
	char.Archivable = true
	local ok, copy = pcall(function()
		return char:Clone()
	end)
	char.Archivable = was
	if not ok or not copy then
		return
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("Decal") or d:IsA("BodyColors") or d:IsA("SurfaceAppearance") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("ForceField") then
			d:Destroy()
		end
	end
	local hum = copy:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:Destroy()
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.Color = STONE
			d.Material = Enum.Material.Slate
			d.CanCollide = d.Name ~= "HumanoidRootPart"
			d.CanQuery = true
			if d.Name == "HumanoidRootPart" then
				d.Transparency = 1
			end
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
		elseif d:IsA("SpecialMesh") then
			d.TextureId = ""
		end
	end
	copy.Name = "Statue"
	copy.Parent = parent
end

function MedusaGaze.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("MedusaGaze")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "MedusaGaze"
	folder.Parent = arenas
	local cover = Instance.new("Folder") -- things that block her view: columns and statues
	cover.Name = "Cover"
	cover.Parent = folder

	-- the pedestal, Medusa, the start line, broken columns
	waitForTemplates()
	local pedestal = part(folder, "Pedestal", Vector3.new(PEDESTAL_H, PEDESTAL_R * 2, PEDESTAL_R * 2), CFrame.new(0, floorY + PEDESTAL_H / 2, MEDUSA_Z) * CFrame.Angles(0, 0, math.rad(90)), MARBLE, Enum.Material.Marble, Enum.PartType.Cylinder)
	local step = part(folder, "PedestalStep", Vector3.new(1.5, PEDESTAL_R * 2 + 4, PEDESTAL_R * 2 + 4), CFrame.new(0, floorY + 0.75, MEDUSA_Z) * CFrame.Angles(0, 0, math.rad(90)), MARBLE, Enum.Material.Marble, Enum.PartType.Cylinder)
	if mesh("Pedestal", folder, CFrame.new(Vector3.new(0, floorY, MEDUSA_Z) + CENTER.Pedestal)) then
		pedestal.Transparency = 1 -- the mesh is the look; these stay for collision
		step.Transparency = 1
	end
	local medusa = buildMedusa(folder, Vector3.new(0, floorY + PEDESTAL_H, MEDUSA_Z))
	face(medusa, 0)
	local line = part(folder, "StartLine", Vector3.new(START_HALF * 2 + 8, 0.2, 2), CFrame.new(0, floorY + 0.1, START_Z - 4), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	line.CanCollide = false
	line.CanQuery = false
	for i, c in ipairs(COLUMNS) do
		local h = 9 + (i * 7) % 8
		-- Column_Tall for 13 studs and up, Column_Mid below that; the collision column takes the mesh's height
		local colName = if h >= 13 then "Column_Tall" else "Column_Mid"
		local colLook = templates[colName]
		if colLook then
			h = colLook.Size.Y
		end
		local column = part(cover, "Column", Vector3.new(h, 5, 5), CFrame.new(c.X, floorY + h / 2, c.Z) * CFrame.Angles(0, 0, math.rad(90)), MARBLE, Enum.Material.Marble, Enum.PartType.Cylinder)
		if mesh(colName, folder, CFrame.new(c.X, floorY + CENTER[colName].Y, c.Z) * CFrame.Angles(0, math.rad(i * 45), 0)) then
			column.Transparency = 1
		end
		local rubbleCf = CFrame.new(c.X + 4, floorY, c.Z + 2) * CFrame.Angles(0, math.rad(i * 37), 0)
		local chunk = part(cover, "Rubble", Vector3.new(4, 2, 3), CFrame.new(c.X + 4, floorY + 1, c.Z + 2) * CFrame.Angles(0, math.rad(i * 37), math.rad(10)), MARBLE, Enum.Material.Marble)
		chunk.CanQuery = false
		if mesh("Rubble", folder, rubbleCf * CFrame.new(CENTER.Rubble)) then
			chunk.Transparency = 1
		end
	end
	-- fallen column drums and old stone statues (only with the meshes): they block her view too
	for _, d in ipairs(DECOR) do
		local m = mesh(d.name, cover, CFrame.new(d.at.X, floorY, d.at.Z) * CFrame.Angles(0, math.rad(d.yaw), 0) * CFrame.new(CENTER[d.name]))
		if m then
			m.CanCollide = true
			m.CanQuery = true
		end
	end

	-- players onto the start line, frozen until GO
	local players = ctx.Players :: { Player }
	local savedSpeed: { [Humanoid]: number } = {}
	for i, player in ipairs(players) do
		local x = if #players == 1 then 0 else -START_HALF + (i - 1) / (#players - 1) * START_HALF * 2
		ctx.Teleport(player, CFrame.lookAt(Vector3.new(x, floorY + 3.5, START_Z), Vector3.new(x, floorY + 3.5, MEDUSA_Z)))
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			savedSpeed[hum] = hum.WalkSpeed
			hum.WalkSpeed = 0
		end
	end
	local function unfreeze()
		for hum, speed in pairs(savedSpeed) do
			if hum.Parent then
				hum.WalkSpeed = speed
			end
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { cover }
	local function canSee(target: Vector3): boolean
		local eye = if medusa.isMesh then medusa.model:GetPivot():PointToWorldSpace(MESH_EYE_OFFSET) else medusa.base + Vector3.new(0, 14.3, 0)
		local hit = workspace:Raycast(eye, target - eye, params)
		return hit == nil
	end

	local winner: Player? = nil
	local t0 = 0
	local lastStatus = ""

	local function distToMedusa(p: Vector3): number
		return Vector3.new(p.X, 0, p.Z - MEDUSA_Z).Magnitude
	end

	-- checks every frame of a phase; returns true when the round is over
	local function phase(duration: number, gaze: boolean, status: string): boolean
		local start = os.clock()
		local baseline: { [Player]: Vector3 } = {}
		local watching = false
		while os.clock() - start < duration do
			if os.clock() - t0 > ROUND_LIMIT then
				return true
			end
			if gaze and not watching and os.clock() - start >= GRACE then
				watching = true
				for _, player in ipairs(ctx.GetAlive()) do
					local root = ctx.GetRoot(player)
					if root then
						baseline[player] = root.Position
					end
				end
			end
			local caught: { Player } = {}
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root then
					local p = root.Position
					if watching then
						local b = baseline[player]
						if not b then
							baseline[player] = p
							b = p
						end
						local v = root.AssemblyLinearVelocity
						local moved = Vector3.new(p.X - b.X, 0, p.Z - b.Z).Magnitude > MOVE_DIST
							or math.abs(p.Y - b.Y) > 1.5
							or Vector3.new(v.X, 0, v.Z).Magnitude > MOVE_SPEED
							or math.abs(v.Y) > JUMP_SPEED
						if moved then
							local char = player.Character
							local head = char and char:FindFirstChild("Head") :: BasePart?
							if canSee(if head then head.Position else p) then
								table.insert(caught, player)
							else
								baseline[player] = p -- hidden: they may move behind cover
							end
						end
					end
					if not table.find(caught, player) and distToMedusa(p) < TOUCH_R then
						winner = player
						return true
					end
				end
			end
			for _, player in ipairs(caught) do
				local char = player.Character
				if char then
					makeStatue(char, cover)
				end
				ctx.SetStatus(player.Name .. " was turned to stone!")
				ctx.Eliminate(player)
			end
			if #ctx.GetAlive() == 0 then
				return true
			end
			if #caught == 0 then
				local left = math.max(0, math.ceil(ROUND_LIMIT - (os.clock() - t0)))
				local text = string.format("%s | %d left | %ds", status, #ctx.GetAlive(), left)
				if text ~= lastStatus then
					lastStatus = text
					ctx.SetStatus(text)
				end
			else
				lastStatus = ""
			end
			task.wait(CHECK)
		end
		return false
	end

	local function turn(from: number, to: number, time: number)
		local s = os.clock()
		while true do
			local k = math.clamp((os.clock() - s) / time, 0, 1)
			face(medusa, from + (to - from) * (1 - (1 - k) ^ 2))
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end

	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Medusa has her back turned... get ready to sneak! " .. i)
			task.wait(1)
		end
		unfreeze()
		t0 = os.clock()
		while true do
			local k = (os.clock() - t0) / ROUND_LIMIT
			-- back turned: go!
			if phase(lerp(BACK_MIN, k) + math.random() * (lerp(BACK_MAX, k) - lerp(BACK_MIN, k)), false, "Her back is turned: GO!") then
				break
			end
			-- the warning
			glowSnakes(medusa, true)
			if phase(lerp(WARN, k), false, "Medusa stirs...") then
				break
			end
			if math.random() < FAKE_CHANCE then
				-- fake-out: a twitch, then back away again
				turn(0, 50, 0.2)
				if phase(0.3, false, "Medusa stirs...") then
					break
				end
				turn(50, 0, 0.3)
				glowSnakes(medusa, false)
				continue
			end
			-- she looks
			turn(0, 180, TURN_TIME)
			eyesOn(medusa, true)
			local over = phase(GAZE_MIN + math.random() * (GAZE_MAX - GAZE_MIN), true, "FREEZE! Medusa is watching")
			eyesOn(medusa, false)
			glowSnakes(medusa, false)
			if over then
				break
			end
			turn(180, 0, TURN_TIME)
		end
		if winner then
			ctx.SetStatus(winner.Name .. " touched Medusa and wins!")
			table.insert(winners, winner)
		else
			-- time up: the closest player still standing wins
			local best, bestD = nil, math.huge
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and distToMedusa(root.Position) < bestD then
					best, bestD = player, distToMedusa(root.Position)
				end
			end
			if best then
				ctx.SetStatus("Time's up! " .. best.Name .. " got closest to Medusa and wins!")
				table.insert(winners, best)
			end
		end
	end)
	if not ok then
		warn("Medusa's Gaze error: " .. tostring(err))
		unfreeze()
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end

	-- after everyone has been moved out: clear Medusa, columns and statues
	task.delay(0.5, function()
		folder:Destroy()
	end)
	return winners
end

-- start loading the meshes as soon as the server loads this module, so the first round rarely waits
task.spawn(loadTemplates)

return MedusaGaze
