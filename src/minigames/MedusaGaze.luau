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
MedusaGaze.Description =
	"Sneak up on Medusa while her back is turned. If she sees you move, you turn to stone! First to touch her wins."

-- round
local COUNTDOWN = 3
local ROUND_LIMIT = 150
local CHECK = 0.05

-- layout (z runs from the start line towards Medusa)
local START_Z = 160
local MEDUSA_Z = -165
local SCALE = 4
local TRENCH_DEPTH = 3
local TRENCH_HALF = 95
local PEDESTAL_R = 25
local PEDESTAL_H = 10
local STEP_R = 32
local TOUCH_R = 36 -- this close to the pedestal's centre counts as touching her
local COLUMNS = {
	Vector3.new(-50, 0, -115),
	Vector3.new(40, 0, -85),
	Vector3.new(-15, 0, -45),
	Vector3.new(60, 0, -15),
	Vector3.new(-62, 0, 20),
	Vector3.new(18, 0, 50),
	Vector3.new(-35, 0, 88),
	Vector3.new(55, 0, 112),
	Vector3.new(-78, 0, -70),
	Vector3.new(80, 0, -60),
	Vector3.new(10, 0, -100),
	Vector3.new(-30, 0, 5),
	Vector3.new(30, 0, -40),
	Vector3.new(-70, 0, 70),
	Vector3.new(75, 0, 60),
	Vector3.new(-5, 0, 105),
}

-- timing (start of round -> end of round)
local TURN_TIME = 0.45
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
	{ name = "Statue_Run", at = Vector3.new(-25, 0, -80), yaw = 180 },
	{ name = "Statue_Shield", at = Vector3.new(30, 0, 10), yaw = 180 },
	{ name = "Statue_Run", at = Vector3.new(48, 0, -52), yaw = 160 },
	{ name = "Statue_Shield", at = Vector3.new(-48, 0, -20), yaw = 200 },
	{ name = "Statue_Run", at = Vector3.new(8, 0, 22), yaw = 175 },
	{ name = "Statue_Shield", at = Vector3.new(-20, 0, 62), yaw = 190 },
	{ name = "Statue_Run", at = Vector3.new(66, 0, 88), yaw = 170 },
	{ name = "Statue_Shield", at = Vector3.new(-58, 0, 118), yaw = 185 },
	{ name = "Statue_Run", at = Vector3.new(-66, 0, -105), yaw = 150 },
	{ name = "Statue_Shield", at = Vector3.new(62, 0, -112), yaw = 215 },
	{ name = "Column_Drum", at = Vector3.new(15, 0, 80), yaw = 75 },
	{ name = "Column_Drum", at = Vector3.new(-12, 0, -62), yaw = 10 },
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

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	shape: Enum.PartType?
): Part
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
	local function mp(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = part(model, name, size, cf, color, mat, shape)
		p.CanCollide = false
		return p
	end
	-- a long robe (cone-ish: three stacked cylinders), arms, head
	local robe = mp(
		"Robe",
		Vector3.new(4, 7, 7),
		CFrame.new(0, 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		ROBE,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	model.PrimaryPart = robe
	mp(
		"Waist",
		Vector3.new(4, 5.4, 5.4),
		CFrame.new(0, 6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		ROBE,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	mp("Chest", Vector3.new(4.5, 4.4, 3), CFrame.new(0, 9.6, 0), ROBE, Enum.Material.Fabric)
	mp(
		"ArmL",
		Vector3.new(1.3, 5, 1.3),
		CFrame.new(-2.9, 9.4, -0.6) * CFrame.Angles(math.rad(25), 0, math.rad(-12)),
		SKIN,
		Enum.Material.SmoothPlastic
	)
	mp(
		"ArmR",
		Vector3.new(1.3, 5, 1.3),
		CFrame.new(2.9, 9.4, -0.6) * CFrame.Angles(math.rad(25), 0, math.rad(12)),
		SKIN,
		Enum.Material.SmoothPlastic
	)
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
			table.insert(
				snakes,
				mp("Snake", Vector3.one * size, CFrame.new(p), SNAKE, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			)
			local wiggle = Vector3.new(math.cos(a + seg), 0, math.sin(a + seg)) * 0.25
			p += dir * 0.6 + wiggle + Vector3.new(0, -0.15 * seg, 0)
		end
	end
	local holder =
		mp("GazeLight", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 14.3, -1.6), EYE_OFF, Enum.Material.SmoothPlastic)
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
		if
			d:IsA("LuaSourceContainer")
			or d:IsA("Clothing")
			or d:IsA("ShirtGraphic")
			or d:IsA("Decal")
			or d:IsA("BodyColors")
			or d:IsA("SurfaceAppearance")
			or d:IsA("Sound")
			or d:IsA("ParticleEmitter")
			or d:IsA("ForceField")
		then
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

local PETRIFY_TIME = 4

-- a copy of the caught player throws its arms up, then turns to stone from the feet up and stays as a statue
local function petrify(char: Model, parent: Instance): CFrame?
	local was = char.Archivable
	char.Archivable = true
	local ok, copy = pcall(function()
		return char:Clone()
	end)
	char.Archivable = was
	if not ok or not copy then
		return nil
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("ForceField") then
			d:Destroy()
		end
	end
	local hum = copy:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
	local parts: { BasePart } = {}
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = d.Name ~= "HumanoidRootPart"
			d.CanQuery = true
			d.AssemblyLinearVelocity = Vector3.zero
			if d.Name == "HumanoidRootPart" then
				d.Transparency = 1
			else
				table.insert(parts, d)
			end
		end
	end
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = (copy:FindFirstChild("UpperTorso") or copy:FindFirstChild("Torso")) :: BasePart?
	local head = copy:FindFirstChild("Head") :: BasePart?
	if not root or not torso then
		copy:Destroy()
		return nil
	end
	copy.Name = "Statue"
	copy.Parent = parent

	-- the pieces that swing: each arm about its shoulder, the head (and what it wears) about the neck
	type Swing = { parts: { BasePart }, base: { CFrame }, pivot: Vector3, side: number, isHead: boolean }
	local swings: { Swing } = {}
	local function rides(handle: BasePart, on: BasePart): boolean
		for _, w in ipairs(handle:GetChildren()) do
			if
				(w:IsA("Weld") or w:IsA("WeldConstraint") or w:IsA("Motor6D"))
				and ((w :: any).Part0 == on or (w :: any).Part1 == on)
			then
				return true
			end
		end
		return false
	end
	local function addSwing(names: { string }, jointName: string, side: number, isHead: boolean)
		local list: { BasePart } = {}
		for _, n in ipairs(names) do
			local p = copy:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				table.insert(list, p)
			end
		end
		if #list == 0 then
			return
		end
		local first = list[1]
		local joint = first:FindFirstChild(jointName) or (torso :: BasePart):FindFirstChild(jointName)
		local pivot = first.Position + (torso :: BasePart).CFrame.UpVector * (first.Size.Y / 2 - 0.2)
		if isHead then
			pivot = first.Position - (torso :: BasePart).CFrame.UpVector * (first.Size.Y / 2)
		elseif joint and joint:IsA("Motor6D") and joint.Part0 then
			pivot = (joint.Part0.CFrame * joint.C0).Position
		end
		for _, acc in ipairs(copy:GetChildren()) do
			local handle = acc:IsA("Accessory") and acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				for _, p in ipairs(table.clone(list)) do
					if rides(handle, p) then
						table.insert(list, handle)
						break
					end
				end
			end
		end
		local base: { CFrame } = {}
		for i, p in ipairs(list) do
			base[i] = p.CFrame
		end
		table.insert(swings, { parts = list, base = base, pivot = pivot, side = side, isHead = isHead })
	end
	addSwing({ "RightUpperArm", "RightLowerArm", "RightHand" }, "RightShoulder", 1, false)
	addSwing({ "LeftUpperArm", "LeftLowerArm", "LeftHand" }, "LeftShoulder", -1, false)
	addSwing({ "Right Arm" }, "Right Shoulder", 1, false)
	addSwing({ "Left Arm" }, "Left Shoulder", -1, false)
	if head then
		addSwing({ "Head" }, "Neck", 0, true)
	end
	local rightAxis = torso.CFrame.RightVector
	local lookAxis = torso.CFrame.LookVector
	local function pose(k: number)
		for _, sw in ipairs(swings) do
			local turn = if sw.isHead
				then CFrame.fromAxisAngle(rightAxis, math.rad(16) * k)
				else CFrame.fromAxisAngle(lookAxis, sw.side * math.rad(20) * k) * CFrame.fromAxisAngle(
					rightAxis,
					math.rad(155) * k
				)
			local move = CFrame.new(sw.pivot) * turn * CFrame.new(-sw.pivot)
			for i, p in ipairs(sw.parts) do
				p.CFrame = move * sw.base[i]
			end
		end
	end

	local where = root.CFrame
	task.spawn(function()
		task.wait(1.2)
		for i = 1, 14 do
			if not copy.Parent then
				return
			end
			local k = i / 14
			pose(1 - (1 - k) ^ 3)
			task.wait(0.035)
		end
		task.wait(0.3)
		if not copy.Parent then
			return
		end
		table.sort(parts, function(a, b)
			return a.Position.Y < b.Position.Y
		end)
		local dust = Instance.new("ParticleEmitter")
		dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dust.Color = ColorSequence.new(STONE)
		dust.Size = NumberSequence.new(1.5, 4)
		dust.Transparency = NumberSequence.new(0.4, 1)
		dust.Lifetime = NumberRange.new(0.6, 1.2)
		dust.Speed = NumberRange.new(2, 6)
		dust.SpreadAngle = Vector2.new(180, 180)
		dust.Rate = 0
		dust.Parent = root
		local n = #parts
		for i, p in ipairs(parts) do
			if not copy.Parent then
				return
			end
			if i == math.ceil(n * 0.3) then
				for _, c in ipairs(copy:GetChildren()) do
					if c:IsA("Pants") then
						c:Destroy()
					end
				end
			elseif i == math.ceil(n * 0.6) then
				for _, c in ipairs(copy:GetChildren()) do
					if c:IsA("Shirt") or c:IsA("ShirtGraphic") then
						c:Destroy()
					end
				end
			end
			p.Color = STONE
			p.Material = Enum.Material.Slate
			if p:IsA("MeshPart") then
				p.TextureID = ""
			end
			for _, d in ipairs(p:GetDescendants()) do
				if d:IsA("SpecialMesh") then
					d.TextureId = ""
				elseif d:IsA("Decal") or d:IsA("SurfaceAppearance") then
					d:Destroy()
				end
			end
			if i % 3 == 0 then
				dust:Emit(6)
			end
			task.wait(1.3 / n)
		end
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("Humanoid") or d:IsA("Clothing") or d:IsA("ShirtGraphic") or d:IsA("BodyColors") then
				d:Destroy()
			end
		end
		dust:Emit(20)
	end)
	return where
end

local function play(ctx: any, undo: { () -> () }): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("MedusaGaze")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "MedusaGaze"
	folder.Parent = arenas
	local oldRemote = ReplicatedStorage:FindFirstChild("MedusaGaze")
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "MedusaGaze"
	remote.Parent = ReplicatedStorage
	local cover = Instance.new("Folder") -- things that block her view: columns and statues
	cover.Name = "Cover"
	cover.Parent = folder

	-- the pedestal, Medusa, the start line, broken columns
	waitForTemplates()
	local pedestal = part(
		folder,
		"Pedestal",
		Vector3.new(PEDESTAL_H, PEDESTAL_R * 2, PEDESTAL_R * 2),
		CFrame.new(0, floorY + PEDESTAL_H / 2, MEDUSA_Z) * CFrame.Angles(0, 0, math.rad(90)),
		MARBLE,
		Enum.Material.Marble,
		Enum.PartType.Cylinder
	)
	local step = part(
		folder,
		"PedestalStep",
		Vector3.new(1.5, STEP_R * 2, STEP_R * 2),
		CFrame.new(0, floorY + 0.75, MEDUSA_Z) * CFrame.Angles(0, 0, math.rad(90)),
		MARBLE,
		Enum.Material.Marble,
		Enum.PartType.Cylinder
	)
	local pedestalLook = mesh("Pedestal", folder, CFrame.new(0, floorY + PEDESTAL_H / 2, MEDUSA_Z))
	if pedestalLook then
		pedestalLook.Size = Vector3.new(STEP_R * 2, PEDESTAL_H, STEP_R * 2)
		pedestal.Transparency = 1 -- the mesh is the look; these stay for collision
		step.Transparency = 1
	end
	local medusa = buildMedusa(folder, Vector3.new(0, floorY + PEDESTAL_H, MEDUSA_Z))
	medusa.model:ScaleTo(SCALE)
	face(medusa, 0)

	-- the raised stone circle in the middle of the floor sinks flush with the sand for this round
	local sunk: { { inst: BasePart, cf: CFrame } } = {}
	do
		local lobby = workspace:FindFirstChild("Lobby")
		local col = lobby and lobby:FindFirstChild("Colosseum")
		for _, name in ipairs({ "Floor", "FloorDecor" }) do
			local group = col and col:FindFirstChild(name)
			if group then
				for _, d in ipairs(group:GetDescendants()) do
					if d:IsA("BasePart") and d.Anchored and math.max(d.Size.X, d.Size.Y, d.Size.Z) < 70 then
						local pos = d.Position
						local cf = d.CFrame
						local half = (
							math.abs(cf.XVector.Y) * d.Size.X
							+ math.abs(cf.YVector.Y) * d.Size.Y
							+ math.abs(cf.ZVector.Y) * d.Size.Z
						) / 2
						local top = pos.Y + half
						if
							Vector3.new(pos.X, 0, pos.Z).Magnitude < 34
							and top > floorY + 0.08
							and top < floorY + 4
							and pos.Y - half > floorY - 1.5
						then
							table.insert(sunk, { inst = d, cf = d.CFrame })
							d.CFrame = d.CFrame - Vector3.new(0, top - floorY + 0.06, 0)
						end
					end
				end
			end
		end
	end

	-- her gaze: a green shaft from her eyes to the start line, a glow on the sand and green light on the field
	local gazeParts: { BasePart } = {}
	local gazeLights: { PointLight } = {}
	local gazeShadows: { BasePart } = {}
	local brazierFires: { Fire } = {}
	local brazierLights: { PointLight } = {}
	local FIRE_WARM, FIRE_WARM2 = Color3.fromRGB(236, 139, 70), Color3.fromRGB(139, 80, 55)
	local FIRE_GREEN, FIRE_GREEN2 = Color3.fromRGB(90, 255, 110), Color3.fromRGB(20, 120, 40)
	local LIGHT_WARM, LIGHT_GREEN = Color3.fromRGB(255, 170, 90), Color3.fromRGB(120, 255, 140)
	local gazeBeam: Beam
	do
		local eyeY = floorY + PEDESTAL_H + MESH_EYE_OFFSET.Y * SCALE
		local eyeZ = MEDUSA_Z - MESH_EYE_OFFSET.Z * SCALE
		local holder =
			part(folder, "GazeFx", Vector3.new(1, 1, 1), CFrame.new(0, eyeY, eyeZ), EYE_ON, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local a0 = Instance.new("Attachment")
		a0.Parent = holder
		local a1 = Instance.new("Attachment")
		a1.WorldPosition = Vector3.new(0, floorY + 6, START_Z + 6)
		a1.Parent = holder
		gazeBeam = Instance.new("Beam")
		gazeBeam.Attachment0 = a0
		gazeBeam.Attachment1 = a1
		gazeBeam.Width0 = 14
		gazeBeam.Width1 = 170
		gazeBeam.FaceCamera = true
		gazeBeam.Color = ColorSequence.new(EYE_ON)
		gazeBeam.LightEmission = 0.6
		gazeBeam.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.95) })
		gazeBeam.Segments = 1
		gazeBeam.Enabled = false
		gazeBeam.Parent = holder
		local strips = 10
		for i = 0, strips - 1 do
			local z0 = eyeZ + 20 + i * (START_Z - 12 - eyeZ - 20) / strips
			local z1 = eyeZ + 20 + (i + 1) * (START_Z - 12 - eyeZ - 20) / strips
			local w = 40 + (i + 0.5) / strips * 130
			local glow = part(
				folder,
				"GazeGlow",
				Vector3.new(w, 0.1, z1 - z0),
				CFrame.new(0, floorY + 0.07, (z0 + z1) / 2),
				EYE_ON,
				Enum.Material.Neon
			)
			glow.CanCollide = false
			glow.CanQuery = false
			glow.Transparency = 1
			table.insert(gazeParts, glow)
			for _, x in ipairs({ -w / 3, 0, w / 3 }) do
				if i % 2 == 0 then
					local lamp = part(
						folder,
						"GazeLamp",
						Vector3.new(1, 1, 1),
						CFrame.new(x, floorY + 22, (z0 + z1) / 2),
						EYE_ON,
						Enum.Material.SmoothPlastic
					)
					lamp.Transparency = 1
					lamp.CanCollide = false
					lamp.CanQuery = false
					local light = Instance.new("PointLight")
					light.Color = EYE_ON
					light.Range = 60
					light.Brightness = 1.4
					light.Enabled = false
					light.Parent = lamp
					table.insert(gazeLights, light)
				end
			end
		end
	end
	local function gazeFx(on: boolean)
		gazeBeam.Enabled = on
		for _, g in ipairs(gazeParts) do
			g.Transparency = if on then 0.9 else 1
		end
		for _, l in ipairs(gazeLights) do
			l.Enabled = on
		end
		for _, sh in ipairs(gazeShadows) do
			sh.Transparency = if on then 0.45 else 1
		end
		for _, f in ipairs(brazierFires) do
			f.Color = if on then FIRE_GREEN else FIRE_WARM
			f.SecondaryColor = if on then FIRE_GREEN2 else FIRE_WARM2
		end
		for _, l in ipairs(brazierLights) do
			l.Color = if on then LIGHT_GREEN else LIGHT_WARM
			l.Brightness = if on then 1.6 else 0.7
		end
	end

	-- ruins: a broken colonnade behind her, low walls for cover, braziers with green fire, mist round her base
	do
		for i = 0, 8 do
			local a = math.rad(200 + i * 17.5)
			local x, z = math.cos(a) * 42, MEDUSA_Z + math.sin(a) * 42
			local h = ({ 62, 38, 70, 70, 54, 70, 70, 30, 58 })[i + 1]
			local shaft = part(
				folder,
				"RuinColumn",
				Vector3.new(h, 9, 9),
				CFrame.new(x, floorY + 3 + h / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
				MARBLE,
				Enum.Material.Marble,
				Enum.PartType.Cylinder
			)
			shaft.CanQuery = false
			part(
				folder,
				"RuinBase",
				Vector3.new(12, 3, 12),
				CFrame.new(x, floorY + 1.5, z) * CFrame.Angles(0, -a, 0),
				MARBLE,
				Enum.Material.Marble
			).CanQuery =
				false
			if h == 70 then
				part(
					folder,
					"RuinCapital",
					Vector3.new(12, 3, 12),
					CFrame.new(x, floorY + 74.5, z) * CFrame.Angles(0, -a, 0),
					MARBLE,
					Enum.Material.Marble
				).CanQuery =
					false
			end
		end
		for _, pair in ipairs({ { 2, 3 }, { 5, 6 } }) do
			local a0, a1 = math.rad(200 + pair[1] * 17.5), math.rad(200 + pair[2] * 17.5)
			local p0 = Vector3.new(math.cos(a0) * 42, floorY + 79, MEDUSA_Z + math.sin(a0) * 42)
			local p1 = Vector3.new(math.cos(a1) * 42, floorY + 79, MEDUSA_Z + math.sin(a1) * 42)
			part(
				folder,
				"RuinLintel",
				Vector3.new(11, 6, (p1 - p0).Magnitude + 12),
				CFrame.lookAt((p0 + p1) / 2, p1),
				MARBLE,
				Enum.Material.Marble
			).CanQuery =
				false
		end
		local walls = {
			{ -40, -60, 20, 7 },
			{ 22, -70, -30, 6 },
			{ 58, -30, 80, 8 },
			{ -75, -10, -15, 6 },
			{ 0, 0, 5, 7 },
			{ 40, 30, -40, 6 },
			{ -45, 40, 35, 8 },
			{ 70, 20, 100, 6 },
			{ -10, 60, -10, 7 },
			{ 35, 90, 25, 6 },
			{ -70, 100, -25, 7 },
		}
		for _, w in ipairs(walls) do
			local cf = CFrame.new(w[1], floorY, w[2]) * CFrame.Angles(0, math.rad(w[3]), 0)
			part(
				cover,
				"RuinWall",
				Vector3.new(13, w[4], 3),
				cf * CFrame.new(0, w[4] / 2, 0),
				MARBLE,
				Enum.Material.Marble
			)
			part(
				cover,
				"RuinWall",
				Vector3.new(6, w[4] * 0.55, 3),
				cf * CFrame.new(9.5, w[4] * 0.275, 0),
				STONE,
				Enum.Material.Slate
			)
			local chip = part(
				folder,
				"RuinBlock",
				Vector3.new(4, 2.5, 3),
				cf * CFrame.new(-10, 1.25, 3) * CFrame.Angles(0, 0.6, 0.15),
				MARBLE,
				Enum.Material.Marble
			)
			chip.CanQuery = false
		end
		-- a broken wall just ahead of the start line: everyone starts out of her sight
		for i = -3, 3 do
			local x = i * 26
			local h = if i % 2 == 0 then 10.5 else 9.5
			part(
				cover,
				"StartWall",
				Vector3.new(18, h, 3.5),
				CFrame.new(x, floorY + h / 2, START_Z - 22),
				MARBLE,
				Enum.Material.Marble
			)
			part(
				cover,
				"StartWall",
				Vector3.new(7, h * 0.6, 3.5),
				CFrame.new(x + (if i % 2 == 0 then 6 else -6), floorY + h + h * 0.3 - 0.01, START_Z - 22),
				STONE,
				Enum.Material.Slate
			)
			local foot = part(
				folder,
				"StartWallFoot",
				Vector3.new(19.5, 1.2, 5),
				CFrame.new(x, floorY + 0.6, START_Z - 22),
				STONE,
				Enum.Material.Slate
			)
			foot.CanQuery = false
		end
		for _, x in ipairs({ -92, 92 }) do
			for z = -120, 150, 54 do
				part(
					folder,
					"BrazierPost",
					Vector3.new(2, 7, 2),
					CFrame.new(x, floorY + 3.5, z),
					STONE,
					Enum.Material.Slate
				).CanQuery =
					false
				local bowl = part(
					folder,
					"Brazier",
					Vector3.new(1.5, 5, 5),
					CFrame.new(x, floorY + 7.6, z) * CFrame.Angles(0, 0, math.rad(90)),
					Color3.fromRGB(70, 60, 40),
					Enum.Material.Metal,
					Enum.PartType.Cylinder
				)
				bowl.CanQuery = false
				local fire = Instance.new("Fire")
				fire.Color = FIRE_WARM
				fire.SecondaryColor = FIRE_WARM2
				table.insert(brazierFires, fire)
				fire.Size = 8
				fire.Heat = 14
				fire.Parent = bowl
				local light = Instance.new("PointLight")
				light.Color = LIGHT_WARM
				light.Range = 24
				light.Brightness = 0.7
				light.Parent = bowl
				table.insert(brazierLights, light)
			end
		end
		local mist = Instance.new("ParticleEmitter")
		mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
		mist.Color = ColorSequence.new(Color3.fromRGB(150, 160, 150))
		mist.Size = NumberSequence.new(14, 26)
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		})
		mist.Lifetime = NumberRange.new(5, 8)
		mist.Speed = NumberRange.new(1, 3)
		mist.SpreadAngle = Vector2.new(180, 180)
		mist.Rate = 10
		mist.Parent = step
	end
	-- the start trench, dug into the floor: the arena sand is swapped for four slabs that leave a slot, with
	-- earth banks, plank walls, duckboards, six ramps out, and kit left lying about
	local floorSaved: { { inst: BasePart, transparency: number, collide: boolean } } = {}
	local function restoreFloor()
		for _, k in ipairs(sunk) do
			if k.inst.Parent then
				k.inst.CFrame = k.cf
			end
		end
		for _, k in ipairs(floorSaved) do
			if k.inst.Parent then
				k.inst.Transparency = k.transparency
				k.inst.CanCollide = k.collide
			end
		end
	end
	table.insert(undo, restoreFloor)
	do
		local sandTop = floorY - 0.4
		local bottom = sandTop - TRENCH_DEPTH
		local frontZ, backZ = START_Z - 4, START_Z + 4
		local lobby = workspace:FindFirstChild("Lobby")
		local col = lobby and lobby:FindFirstChild("Colosseum")
		local floorFolder = col and col:FindFirstChild("Floor")
		local sand = floorFolder and floorFolder:FindFirstChild("ArenaSand")
		local look: BasePart? = if sand and sand:IsA("BasePart") then sand else nil
		local SAND = if look then look.Color else Color3.fromRGB(214, 186, 132)
		local function sandy(p: BasePart)
			p.Color = SAND
			p.Material = if look then look.Material else Enum.Material.Sand
			if look then
				p.MaterialVariant = look.MaterialVariant
			end
		end
		local dug = false
		local blocks = floorFolder and floorFolder:FindFirstChild("SandCollision")
		if look and blocks then
			dug = true
			table.insert(floorSaved, { inst = look, transparency = look.Transparency, collide = look.CanCollide })
			look.Transparency = 1
			for _, d in ipairs(blocks:GetDescendants()) do
				if d:IsA("BasePart") then
					local angle = math.deg(math.atan2(d.Position.Z, d.Position.X))
					if angle > 50 and angle < 130 then
						table.insert(floorSaved, { inst = d, transparency = d.Transparency, collide = d.CanCollide })
						d.CanCollide = false
					end
				end
			end
			local function slab(x0: number, x1: number, z0: number, z1: number, top: number)
				local p = part(
					folder,
					"TrenchSand",
					Vector3.new(x1 - x0, 5, z1 - z0),
					CFrame.new((x0 + x1) / 2, top - 2.5, (z0 + z1) / 2),
					SAND,
					Enum.Material.Sand
				)
				sandy(p)
				p.CanQuery = false
			end
			slab(-221, 221, -221, frontZ, sandTop - 0.02)
			slab(-221, 221, backZ, 221, sandTop - 0.02)
			slab(-221, -TRENCH_HALF, frontZ, backZ, sandTop - 0.02)
			slab(TRENCH_HALF, 221, frontZ, backZ, sandTop - 0.02)
			slab(-TRENCH_HALF, TRENCH_HALF, frontZ, backZ, bottom)
		else
			bottom = sandTop
		end

		local WOOD = Color3.fromRGB(122, 88, 54)
		local WOOD_DARK = Color3.fromRGB(86, 60, 38)
		local IRON = Color3.fromRGB(88, 88, 94)
		local RED = Color3.fromRGB(150, 28, 28)
		local BRASS = Color3.fromRGB(205, 165, 70)
		local function prop(
			name: string,
			size: Vector3,
			cf: CFrame,
			color: Color3,
			mat: Enum.Material,
			shape: Enum.PartType?
		): Part
			local p = part(folder, name, size, cf, color, mat, shape)
			p.CanCollide = false
			p.CanQuery = false
			return p
		end
		local function wedge(name: string, size: Vector3, cf: CFrame): WedgePart
			local w = Instance.new("WedgePart")
			w.Name = name
			w.Anchored = true
			w.Size = size
			w.CFrame = cf
			w.CanQuery = false
			w.Parent = folder
			return w
		end
		local bankH = if dug then 2.2 else 4
		local function bank(x: number, z: number, width: number, height: number, depth: number, turn: number)
			sandy(
				wedge(
					"TrenchBank",
					Vector3.new(width, height, depth),
					CFrame.new(x, sandTop + height / 2, z) * CFrame.Angles(0, turn, 0)
				)
			)
		end
		local wallH = sandTop + bankH - bottom
		local rows = math.max(3, math.floor(wallH / 1.2))
		for i = -3, 3 do
			local x = i * 26
			local h = bankH + (i % 3) * 0.25
			bank(x, frontZ - 3.5, 19, h, 7, 0)
			bank(x, backZ + 3.5, 19, h + 0.4, 7, math.pi)
			for _, z in ipairs({ frontZ + 0.2, backZ - 0.2 }) do
				for row = 0, rows - 1 do
					prop(
						"TrenchPlank",
						Vector3.new(19, 1.1, 0.4),
						CFrame.new(x, bottom + 0.6 + row * 1.2, z) * CFrame.Angles(0, 0, math.rad((row + i) % 3 - 1)),
						if row % 2 == 0 then WOOD else WOOD_DARK,
						Enum.Material.WoodPlanks
					)
				end
				for _, dx in ipairs({ -8.5, -3, 3, 8.5 }) do
					prop(
						"TrenchPost",
						Vector3.new(0.7, wallH + 0.8, 0.7),
						CFrame.new(x + dx, bottom + (wallH + 0.8) / 2, z + (if z < START_Z then 0.4 else -0.4)),
						WOOD_DARK,
						Enum.Material.Wood
					)
				end
			end
		end
		for i = -3, 2 do
			local x = i * 26 + 13
			-- the gaps: a plank ramp up and out under a timber frame; the back bank is closed behind it
			bank(x, backZ + 3.5, 7, bankH + 0.2, 7, math.pi)
			if dug then
				local ramp = wedge(
					"TrenchRamp",
					Vector3.new(7, TRENCH_DEPTH, 6.5),
					CFrame.new(x, bottom + TRENCH_DEPTH / 2, frontZ + 3.25) * CFrame.Angles(0, math.pi, 0)
				)
				ramp.Color = WOOD
				ramp.Material = Enum.Material.WoodPlanks
			end
			for _, dx in ipairs({ -3.6, 3.6 }) do
				prop(
					"TrenchFrame",
					Vector3.new(0.9, 7, 0.9),
					CFrame.new(x + dx, sandTop + 3.5, frontZ - 0.5),
					WOOD_DARK,
					Enum.Material.Wood
				)
			end
			prop(
				"TrenchFrame",
				Vector3.new(8.8, 0.9, 0.9),
				CFrame.new(x, sandTop + 7, frontZ - 0.5),
				WOOD,
				Enum.Material.Wood
			)
		end
		for _, side in ipairs({ -1, 1 }) do
			sandy(
				wedge(
					"TrenchBank",
					Vector3.new(15, bankH, 7),
					CFrame.new(side * (TRENCH_HALF + 3.5), sandTop + bankH / 2, START_Z)
						* CFrame.Angles(0, -side * math.pi / 2, 0)
				)
			)
		end
		for x = -TRENCH_HALF + 3, TRENCH_HALF - 3, 4.3 do
			prop(
				"Duckboard",
				Vector3.new(3.9, 0.25, 6.4),
				CFrame.new(x, bottom + 0.13, START_Z) * CFrame.Angles(0, math.rad(((x * 7) % 9) - 4), 0),
				if (x // 4.3) % 2 == 0 then WOOD else WOOD_DARK,
				Enum.Material.WoodPlanks
			)
		end
		local function shovel(at: Vector3, lean: number, yaw: number)
			local base = CFrame.new(at) * CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(lean), 0, 0)
			prop("ShovelHandle", Vector3.new(0.3, 4.4, 0.3), base * CFrame.new(0, 2.6, 0), WOOD, Enum.Material.Wood)
			prop("ShovelGrip", Vector3.new(1.1, 0.3, 0.3), base * CFrame.new(0, 4.8, 0), WOOD_DARK, Enum.Material.Wood)
			prop("ShovelBlade", Vector3.new(1.2, 1.5, 0.15), base * CFrame.new(0, 0.3, 0), IRON, Enum.Material.Metal)
		end
		local function dirtPile(x: number, z: number, size: number)
			sandy(
				prop(
					"DirtPile",
					Vector3.new(size, size, size),
					CFrame.new(x, sandTop - size * 0.18, z),
					SAND,
					Enum.Material.Sand,
					Enum.PartType.Ball
				)
			)
			sandy(
				prop(
					"DirtPile",
					Vector3.new(size * 0.6, size * 0.6, size * 0.6),
					CFrame.new(x + size * 0.45, sandTop - size * 0.12, z + size * 0.2),
					SAND,
					Enum.Material.Sand,
					Enum.PartType.Ball
				)
			)
		end
		local function shield(x: number, z: number, yaw: number)
			local base = CFrame.new(x, bottom, z)
				* CFrame.Angles(0, math.rad(yaw), 0)
				* CFrame.Angles(math.rad(-14), 0, 0)
			prop("Shield", Vector3.new(2.4, 3.6, 0.3), base * CFrame.new(0, 1.8, 0), RED, Enum.Material.SmoothPlastic)
			prop("ShieldRim", Vector3.new(2.6, 0.25, 0.36), base * CFrame.new(0, 3.6, 0), BRASS, Enum.Material.Metal)
			prop("ShieldRim", Vector3.new(2.6, 0.25, 0.36), base * CFrame.new(0, 0.1, 0), BRASS, Enum.Material.Metal)
			prop(
				"ShieldBoss",
				Vector3.new(0.9, 0.9, 0.9),
				base * CFrame.new(0, 1.8, -0.25),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
		local function helmet(x: number, z: number)
			prop(
				"HelmetPost",
				Vector3.new(0.5, 3.2, 0.5),
				CFrame.new(x, bottom + 1.6, z),
				WOOD_DARK,
				Enum.Material.Wood
			)
			prop(
				"Helmet",
				Vector3.new(1.5, 1.5, 1.5),
				CFrame.new(x, bottom + 3.7, z),
				IRON,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
			prop("HelmetCrest", Vector3.new(0.3, 0.9, 1.7), CFrame.new(x, bottom + 4.6, z), RED, Enum.Material.Fabric)
		end
		local function spear(x: number, z: number, yaw: number)
			local base = CFrame.new(x, bottom, z)
				* CFrame.Angles(0, math.rad(yaw), 0)
				* CFrame.Angles(math.rad(-12), 0, 0)
			prop("Spear", Vector3.new(0.25, 7.5, 0.25), base * CFrame.new(0, 3.75, 0), WOOD, Enum.Material.Wood)
			prop("SpearTip", Vector3.new(0.3, 1.3, 0.12), base * CFrame.new(0, 8.1, 0), IRON, Enum.Material.Metal)
		end
		for i = -3, 3 do
			local x = i * 26
			local wallZ = frontZ + 0.9
			if i % 2 == 0 then
				shield(x - 8, wallZ, 0)
				spear(x + 8.2, wallZ - 0.2, 6)
				helmet(x + 9, backZ - 1)
			else
				shield(x + 8, wallZ, 0)
				shield(x + 5.3, wallZ, 4)
				spear(x - 8.4, wallZ - 0.2, -5)
				local crate = part(
					folder,
					"Crate",
					Vector3.new(2.4, 2.4, 2.4),
					CFrame.new(x - 8, bottom + 1.2, backZ - 1.6) * CFrame.Angles(0, 0.2, 0),
					WOOD,
					Enum.Material.WoodPlanks
				)
				crate.CanQuery = false
			end
			shovel(Vector3.new(x + (if i % 2 == 0 then -4 else 3), sandTop + bankH * 0.45, frontZ - 2.6), -18, i * 40)
			dirtPile(x + (if i % 2 == 0 then 6 else -6), backZ + 9.5, 5 + (i % 3))
		end
		dirtPile(-20, frontZ - 9, 4.5)
		dirtPile(47, frontZ - 8.5, 5)
		shovel(Vector3.new(-17.5, sandTop + 0.6, frontZ - 9), -10, 70)
		shovel(Vector3.new(49.5, sandTop + 0.6, frontZ - 8.5), 14, 200)
	end
	for i, c in ipairs(COLUMNS) do
		local h = 9 + (i * 7) % 8
		-- Column_Tall for 13 studs and up, Column_Mid below that; the collision column takes the mesh's height
		local colName = if h >= 13 then "Column_Tall" else "Column_Mid"
		local colLook = templates[colName]
		if colLook then
			h = colLook.Size.Y
		end
		local column = part(
			cover,
			"Column",
			Vector3.new(h, 5, 5),
			CFrame.new(c.X, floorY + h / 2, c.Z) * CFrame.Angles(0, 0, math.rad(90)),
			MARBLE,
			Enum.Material.Marble,
			Enum.PartType.Cylinder
		)
		if
			mesh(
				colName,
				folder,
				CFrame.new(c.X, floorY + CENTER[colName].Y, c.Z) * CFrame.Angles(0, math.rad(i * 45), 0)
			)
		then
			column.Transparency = 1
		end
		local rubbleCf = CFrame.new(c.X + 4, floorY, c.Z + 2) * CFrame.Angles(0, math.rad(i * 37), 0)
		local chunk = part(
			cover,
			"Rubble",
			Vector3.new(4, 2, 3),
			CFrame.new(c.X + 4, floorY + 1, c.Z + 2) * CFrame.Angles(0, math.rad(i * 37), math.rad(10)),
			MARBLE,
			Enum.Material.Marble
		)
		chunk.CanQuery = false
		if mesh("Rubble", folder, rubbleCf * CFrame.new(CENTER.Rubble)) then
			chunk.Transparency = 1
		end
	end
	-- fallen column drums and old stone statues (only with the meshes): they block her view too
	for _, d in ipairs(DECOR) do
		local m = mesh(
			d.name,
			cover,
			CFrame.new(d.at.X, floorY, d.at.Z) * CFrame.Angles(0, math.rad(d.yaw), 0) * CFrame.new(CENTER[d.name])
		)
		if m then
			m.CanCollide = true
			m.CanQuery = true
		end
	end

	-- in her light every column, wall and statue throws a long shadow away from her
	do
		local eyeH = PEDESTAL_H + MESH_EYE_OFFSET.Y * SCALE
		local eyeZ = MEDUSA_Z - MESH_EYE_OFFSET.Z * SCALE
		for _, c in ipairs(cover:GetChildren()) do
			if c:IsA("BasePart") and c.CanQuery then
				local cf = c.CFrame
				local size = c.Size
				local function extent(axis: Vector3): number
					return (
						math.abs(cf.XVector:Dot(axis)) * size.X
						+ math.abs(cf.YVector:Dot(axis)) * size.Y
						+ math.abs(cf.ZVector:Dot(axis)) * size.Z
					) / 2
				end
				local flat = Vector3.new(c.Position.X, 0, c.Position.Z - eyeZ)
				local d = flat.Magnitude
				local top = c.Position.Y + extent(Vector3.yAxis) - floorY
				if d > 20 and top > 1.5 and top < eyeH - 4 then
					local dir = flat.Unit
					local perp = Vector3.new(-dir.Z, 0, dir.X)
					local length = math.min(140, top * d / (eyeH - top))
					if dir.Z > 0.05 then
						length = math.min(length, math.max(4, (START_Z - 12 - c.Position.Z) / dir.Z))
					end
					local width = 2 * extent(perp) * (1 + length / d / 2)
					local from = Vector3.new(c.Position.X, floorY + 0.16, c.Position.Z)
					local mid = from + dir * (length / 2)
					local shadow = part(
						folder,
						"GazeShadow",
						Vector3.new(width, 0.06, length),
						CFrame.lookAt(mid, mid + dir),
						Color3.new(0, 0, 0),
						Enum.Material.SmoothPlastic
					)
					shadow.CanCollide = false
					shadow.CanQuery = false
					shadow.CastShadow = false
					shadow.Transparency = 1
					table.insert(gazeShadows, shadow)
				end
			end
		end
	end

	-- players onto the start line, frozen until GO
	local players = ctx.Players :: { Player }
	local savedSpeed: { [Humanoid]: number } = {}
	for i, player in ipairs(players) do
		-- three to a wall segment, the middle segments first
		local order = { 0, -1, 1, -2, 2, -3, 3 }
		local x = order[(i - 1) % 7 + 1] * 26 + (math.floor((i - 1) / 7) % 3 - 1) * 5.5
		local y = floorY - 0.4 - TRENCH_DEPTH + 3.5
		ctx.Teleport(player, CFrame.lookAt(Vector3.new(x, y, START_Z), Vector3.new(x, y, MEDUSA_Z)))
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
		local eye = if medusa.isMesh
			then medusa.model:GetPivot():PointToWorldSpace(MESH_EYE_OFFSET * SCALE)
			else medusa.base + Vector3.new(0, 14.3 * SCALE, 0)
		local hit = workspace:Raycast(eye, target - eye, params)
		return hit == nil
	end

	local winner: Player? = nil
	local petrifying: { [Player]: boolean } = {}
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
				if root and not petrifying[player] then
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
				ctx.SetStatus(player.Name .. " was turned to stone!")
				petrifying[player] = true
				task.spawn(function()
					local where = char and petrify(char, cover)
					local root = ctx.GetRoot(player)
					if where and root then
						-- the player stays here, out of sight under the sand, while their copy turns to stone
						root.Anchored = true
						root.AssemblyLinearVelocity = Vector3.zero
						ctx.Teleport(player, where - Vector3.new(0, 14, 0))
						if typeof(player) == "Instance" and player:IsA("Player") then
							remote:FireClient(player, "Petrify", where, PETRIFY_TIME + 1.1)
						end
						task.wait(PETRIFY_TIME + 0.8)
						if root.Parent then
							root.Anchored = false
							if root.Position.Y < floorY then
								ctx.Teleport(player, where + Vector3.new(0, 2, 0))
							end
						end
					elseif char and not where then
						makeStatue(char, cover)
					end
					petrifying[player] = nil
					ctx.Eliminate(player)
				end)
			end
			if #ctx.GetAlive() == 0 then
				return true
			end
			if #caught == 0 then
				local text = string.format("%s | %d left", status, #ctx.GetAlive())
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
			face(medusa, from + (to - from) * (k * k * (3 - 2 * k)))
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
		local GO = "Her back is turned: GO!"
		local LOOK = "FREEZE! Medusa is watching"
		local function rand(lo: number, hi: number): number
			return lo + math.random() * (hi - lo)
		end
		local function look(seconds: number): boolean
			turn(0, 180, TURN_TIME)
			eyesOn(medusa, true)
			gazeFx(true)
			local over = phase(seconds, true, LOOK)
			eyesOn(medusa, false)
			gazeFx(false)
			glowSnakes(medusa, false)
			if not over then
				turn(180, 0, TURN_TIME)
			end
			return over
		end
		while true do
			local pace = 1 - 0.4 * math.clamp((os.clock() - t0) / ROUND_LIMIT, 0, 1)
			-- how long her back stays turned: sometimes a blink, sometimes a long wait
			local roll = math.random()
			local back = if roll < 0.25 then rand(0.7, 2) elseif roll < 0.8 then rand(2.5, 5) else rand(5.5, 8.5)
			if phase(back * pace, false, GO) then
				break
			end
			glowSnakes(medusa, true)
			local fake = math.random()
			if fake < 0.14 then
				-- her snakes flare and nothing follows
				if phase(rand(0.3, 0.9), false, GO) then
					break
				end
				glowSnakes(medusa, false)
				continue
			elseif fake < 0.38 then
				-- she starts to turn, once or twice, and settles again
				if phase(rand(0.25, 0.7), false, GO) then
					break
				end
				local over = false
				for _ = 1, if math.random() < 0.3 then 2 else 1 do
					local angle = rand(35, 80)
					turn(0, angle, 0.25)
					over = phase(rand(0.2, 0.5), false, GO)
					if over then
						break
					end
					turn(angle, 0, 0.35)
				end
				if over then
					break
				end
				glowSnakes(medusa, false)
				continue
			end
			if phase(rand(0.3, 1) * pace, false, GO) then
				break
			end
			if look(rand(1.6, 4.5)) then
				break
			end
			-- now and then she turns away and whips straight back
			if math.random() < 0.18 then
				if phase(rand(0.4, 1), false, GO) then
					break
				end
				glowSnakes(medusa, true)
				if phase(0.3, false, GO) then
					break
				end
				if look(rand(1.2, 2.5)) then
					break
				end
			end
		end
		if winner then
			ctx.SetStatus(winner.Name .. " touched Medusa and wins!")
			table.insert(winners, winner)
		else
			-- time up: the closest player still standing wins
			local best, bestD = nil, math.huge
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and not petrifying[player] and distToMedusa(root.Position) < bestD then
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
		restoreFloor()
		remote:Destroy()
		folder:Destroy()
	end)
	return winners
end

-- if building the arena fails, the arena sand and the centre circle are still put back
function MedusaGaze.Run(ctx: any): { Player }
	local undo: { () -> () } = {}
	local ok, result = pcall(play, ctx, undo)
	if ok then
		return result
	end
	warn("Medusa's Gaze error: " .. tostring(result))
	for _, fix in ipairs(undo) do
		pcall(fix)
	end
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local left = arenas:FindFirstChild("MedusaGaze")
	if left then
		left:Destroy()
	end
	return {}
end

-- start loading the meshes as soon as the server loads this module, so the first round rarely waits
task.spawn(loadTemplates)

return MedusaGaze
