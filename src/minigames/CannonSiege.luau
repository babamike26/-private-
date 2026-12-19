--!strict
-- CannonSiege (ModuleScript in ServerStorage > MiniGames)
-- The arena floods and a stepped stone lighthouse tower stands in the middle (60 x 60 studs at the base,
-- seven decks that step in to a beacon at the top, ladders between them, room for 20+). Eight cannons on pedestals around the arena fire at will at the tower, each on its own timer,
-- faster and faster as the round goes on. A cannonball hit blasts the stones around it loose (real physics
-- pieces, pushed by the blast). Fall into the water and you're out. Last player standing wins; at the time
-- limit everyone still on the tower wins.
-- How it breaks: every stone is a physics part welded to the stones it touches, and the whole tower stands on
-- an anchored footing. A hit cuts every weld of the stones in the blast, so chunks get blasted out; any part
-- of the tower that is no longer joined to the footing through some chain of welds falls under its own
-- weight, so walls, decks and whole corners can cave in. Everything is built by this script and removed after
-- the round. The water is this script's own part (the map's flood system is not touched).

local AssetService = game:GetService("AssetService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CannonSiege = {}
CannonSiege.Name = "Cannon Siege"
CannonSiege.Description =
	"Cannons are firing at the tower! Stay on it as it gets blown apart, and don't fall in the water!"

-- round
local COUNTDOWN = 3
local DOOR_TIME = 4
local RISE_TIME = 9
local SINK_TIME = 5
local DEEP_GAP = 8 -- the solid deep-water layer sits this far under the surface (see-through parts vanish behind the box glass)
local RISE_DEPTH = 142 -- the tower starts this far down, wholly under the closed floor
local PIT_R = 109
local PIT_FLOOR = -40 -- where the lava surface is: the dark cover and the bottom of the water
local CANNON_SCALE = 1.7
local WATER_RISE = 8
local ROUND_LIMIT = 120
local FIRST_SHOT = 3 -- seconds after GO before the first cannon can fire
local RELOAD_START = 9 -- seconds between one cannon's shots at the start (each cannon also waits a random extra)
local RELOAD_END = 3 -- by the end of the round
local RELOAD_JITTER = 3 -- up to this many extra seconds, random, so the cannons fire at will, out of step
local CHECK_RATE = 10

-- water
local SAND_TOP = 1.0
local WATER_LEVEL = 35 -- water surface height: the pit filled right up to the arena wall (top at Y 36)
local WATER_R = 218

-- tower (square, centred on the arena)
local CELL = 6 -- floor tile size; walls are built in CELL-wide blocks
local LEVELS = {
	{ top = 42, cells = 10 },
	{ top = 56, cells = 10 },
	{ top = 70, cells = 8 },
	{ top = 84, cells = 8 },
	{ top = 98, cells = 6 },
	{ top = 112, cells = 6 },
	{ top = 126, cells = 4 },
}
local DEBRIS_LIFE = 2.5 -- a stone blasted loose crumbles away after this long, so rubble never makes a floor
local FALL_LIFE = 4 -- a chunk cut off from the footing crumbles this long after it starts to fall
local HUNT_CHANCE = 0.5 -- how often a cannon aims at the stones a player is standing on
local HUNT_R = 9
local BASE_FAILS_AT = 0.5 -- the foundation starts to go when this much of the first deck is gone
local BASE_RATE = 4 -- foundation stones let go per check (10 checks a second), top row first
local DECK_T = 2
local WALL_T = 1.5
local WALL_ROW = 6 -- wall block height
local WINDOW_ROW = 2 -- on decks 1 and 2, the second wall row has windows (every other block left out)

-- cannons
local CANNONS = 8
local CANNON_R = 175
local PEDESTAL_TOP = 40 -- above the water
local BALL_SPEED = 150
local BALL_GRAVITY = 40
local BALL_SIZE = 2.5
local BLAST_R = 11 -- stones within this of a hit are blasted loose (all their welds are cut)
local BLAST_PRESSURE = 180000
local JOIN_GAP = 0.3 -- stones this close are welded together when the tower is built

local STONE = Color3.fromRGB(176, 160, 132)
local STONE_DARK = Color3.fromRGB(140, 124, 98)
local WOOD = Color3.fromRGB(120, 84, 48)
local IRON = Color3.fromRGB(45, 45, 50)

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

type Stone = {
	part: BasePart,
	welds: { WeldConstraint },
	links: { Stone },
	grounded: boolean,
	loose: boolean,
	freedAt: number,
	life: number,
}

local function buildTower(parent: Instance): ({ Stone }, { Vector3 }, { BasePart })
	local model = Instance.new("Model")
	model.Name = "Tower"
	model.Parent = parent
	local stones: { Stone } = {}
	local spots: { Vector3 } = {}
	local function track(p: BasePart)
		table.insert(
			stones,
			{ part = p, welds = {}, links = {}, grounded = false, loose = false, freedAt = 0, life = 0 }
		)
	end
	local function stone(name: string, size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material): Part
		local p = part(model, name, size, CFrame.new(pos), color, mat)
		track(p)
		return p
	end
	local function ring(cells: number, y: number, h: number, name: string, keep: (k: number) -> boolean)
		local half = cells * CELL / 2
		for k = 0, cells - 1 do
			if keep(k) then
				local along = -half + (k + 0.5) * CELL
				local c = if (k + math.floor(y / h)) % 2 == 0 then STONE else STONE_DARK
				local mat = Enum.Material.Cobblestone
				stone(name, Vector3.new(CELL, h, WALL_T), Vector3.new(along, y, -half + WALL_T / 2), c, mat)
				stone(name, Vector3.new(CELL, h, WALL_T), Vector3.new(along, y, half - WALL_T / 2), c, mat)
				stone(name, Vector3.new(WALL_T, h, CELL), Vector3.new(-half + WALL_T / 2, y, along), c, mat)
				stone(name, Vector3.new(WALL_T, h, CELL), Vector3.new(half - WALL_T / 2, y, along), c, mat)
			end
		end
	end
	local function every(_k: number): boolean
		return true
	end

	local baseCells = LEVELS[1].cells
	local baseHalf = baseCells * CELL / 2
	local baseTop = LEVELS[1].top - DECK_T
	local baseRows = math.max(1, math.floor((baseTop - SAND_TOP) / WALL_ROW))
	local baseH = (baseTop - SAND_TOP) / baseRows
	for row = 1, baseRows do
		ring(baseCells, SAND_TOP + (row - 0.5) * baseH, baseH, "Wall", every)
	end
	for i = 1, baseCells - 2, 2 do
		for j = 1, baseCells - 2, 2 do
			local x = -baseHalf + (i + 1) * CELL
			local z = -baseHalf + (j + 1) * CELL
			local size = Vector3.new(4, baseTop - SAND_TOP, 4)
			stone("Pier", size, Vector3.new(x, (SAND_TOP + baseTop) / 2, z), STONE_DARK, Enum.Material.Cobblestone)
		end
	end

	for d, level in ipairs(LEVELS) do
		local cells, top = level.cells, level.top
		local half = cells * CELL / 2
		local above = LEVELS[d + 1]
		local hole: Vector3? = nil
		if d > 1 then
			local s = if d % 2 == 0 then 1 else -1
			hole = Vector3.new(s * (half - CELL * 1.5), 0, s * (half - CELL * 1.5))
		end
		for i = 0, cells - 1 do
			for j = 0, cells - 1 do
				local x = -half + (i + 0.5) * CELL
				local z = -half + (j + 0.5) * CELL
				local open = hole ~= nil and (Vector3.new(x, 0, z) - hole).Magnitude < CELL * 0.75
				if not open then
					local c = if (i + j) % 2 == 0 then Color3.fromRGB(150, 110, 70) else Color3.fromRGB(135, 98, 62)
					stone(
						"Deck",
						Vector3.new(CELL, DECK_T, CELL),
						Vector3.new(x, top - DECK_T / 2, z),
						c,
						Enum.Material.WoodPlanks
					)
					local inside = i >= 1 and i <= cells - 2 and j >= 1 and j <= cells - 2
					if inside and (i + j) % 2 == 0 and above then
						table.insert(spots, Vector3.new(x, top + 3.5, z))
					end
				end
			end
		end
		if above then
			local inner = above.cells
			local gap = above.top - DECK_T - top
			local rows = math.max(1, math.floor(gap / WALL_ROW))
			local rowH = gap / rows
			local terrace = inner < cells
			for row = 1, rows do
				ring(inner, top + (row - 0.5) * rowH, rowH, "Wall", function(k: number): boolean
					if terrace and row == 1 then
						return k ~= inner / 2 - 1 and k ~= inner / 2
					end
					return not (row == WINDOW_ROW and k % 2 == 1)
				end)
			end
			if terrace then
				ring(cells, top + 2, 4, "Merlon", function(k: number): boolean
					return k % 2 == 0
				end)
			end
			local s = if d % 2 == 1 then 1 else -1
			local innerHalf = inner * CELL / 2
			local lx, lz = s * (innerHalf - CELL * 1.5), s * (innerHalf - CELL * 1.5)
			local ladder = Instance.new("TrussPart")
			ladder.Name = "Ladder"
			ladder.Anchored = true
			ladder.Size = Vector3.new(2, above.top - top + 4, 2)
			ladder.CFrame = CFrame.new(lx, top + ladder.Size.Y / 2, lz)
			ladder.Color = WOOD
			ladder.Material = Enum.Material.Wood
			ladder.Parent = model
			track(ladder)
		else
			ring(cells, top + 2, 4, "Merlon", function(k: number): boolean
				return k % 2 == 0
			end)
			stone(
				"BeaconBase",
				Vector3.new(5, 5, 5),
				Vector3.new(5, top + 2.5, 5),
				STONE_DARK,
				Enum.Material.Cobblestone
			)
			local bowl = stone(
				"BeaconBowl",
				Vector3.new(6.5, 1.5, 6.5),
				Vector3.new(5, top + 5.75, 5),
				IRON,
				Enum.Material.Metal
			)
			local fire = Instance.new("Fire")
			fire.Size = 16
			fire.Heat = 18
			fire.Parent = bowl
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 170, 90)
			light.Range = 60
			light.Brightness = 2
			light.Parent = bowl
		end
	end

	local footing = Vector3.new(baseHalf * 2, 1, baseHalf * 2)
	local fixedParts: { BasePart } = {
		part(model, "Footing", footing, CFrame.new(0, SAND_TOP - 0.5, 0), STONE_DARK, Enum.Material.Cobblestone),
	}
	local byPart: { [BasePart]: Stone } = {}
	for _, st in ipairs(stones) do
		byPart[st.part] = st
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { model }
	local joined: { [BasePart]: { [BasePart]: boolean } } = {}
	for _, st in ipairs(stones) do
		local p = st.part
		for _, q in ipairs(workspace:GetPartBoundsInBox(p.CFrame, p.Size + Vector3.one * JOIN_GAP, params)) do
			if q ~= p and not (joined[q] and joined[q][p]) and not (joined[p] and joined[p][q]) then
				local w = Instance.new("WeldConstraint")
				w.Part0 = p
				w.Part1 = q
				w.Parent = p
				joined[p] = joined[p] or {}
				joined[p][q] = true
				table.insert(st.welds, w)
				local other = byPart[q]
				if other then
					table.insert(other.welds, w)
					table.insert(st.links, other)
					table.insert(other.links, st)
				else
					st.grounded = true
				end
			end
		end
	end
	local plinthH = SAND_TOP - 1 - PIT_FLOOR + 12
	local plinth = Vector3.new(baseHalf * 2 - 4, plinthH, baseHalf * 2 - 4)
	local plinthCF = CFrame.new(0, SAND_TOP - 1 - plinthH / 2, 0)
	table.insert(fixedParts, part(model, "Plinth", plinth, plinthCF, STONE_DARK, Enum.Material.Slate))
	return stones, spots, fixedParts
end

type Cannon = {
	model: Model,
	muzzle: Vector3,
	aim: Vector3,
	barrel: { BasePart },
	base: { CFrame },
	back: Vector3,
}

local BOOM_SOUND = "rbxassetid://3149249837"
local BRONZE = Color3.fromRGB(150, 112, 60)
local GUNMETAL = Color3.fromRGB(52, 54, 60)
local DARK_WOOD = Color3.fromRGB(84, 58, 36)

local function buildGun(model: Model, look: CFrame): ({ BasePart }, CFrame)
	local cyl = Enum.PartType.Cylinder
	local metal = Enum.Material.Metal
	local wood = Enum.Material.Wood
	local function fixed(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = part(model, name, size, look * cf, color, mat, shape)
		p.CanCollide = false
		p.CanQuery = false
		return p
	end
	local acrossX = CFrame.new()
	fixed("Bed", Vector3.new(4.4, 0.7, 8.4), CFrame.new(0, 1.25, 0.6), DARK_WOOD, wood)
	fixed("Transom", Vector3.new(4.4, 1.2, 0.8), CFrame.new(0, 2.1, -2.9), WOOD, wood)
	for _, sx in ipairs({ -1, 1 }) do
		fixed("Cheek", Vector3.new(0.75, 2.7, 4.6), CFrame.new(sx * 1.85, 2.9, -1.1), WOOD, wood)
		fixed("CheekStep", Vector3.new(0.75, 1.8, 2), CFrame.new(sx * 1.85, 2.45, 2.2), WOOD, wood)
		fixed("CheekStep", Vector3.new(0.75, 0.95, 1.6), CFrame.new(sx * 1.85, 2.02, 4), WOOD, wood)
		fixed("CapSquare", Vector3.new(0.85, 0.22, 1.5), CFrame.new(sx * 1.85, 4.36, -0.6), GUNMETAL, metal)
		fixed("Strap", Vector3.new(0.8, 0.16, 4.7), CFrame.new(sx * 1.85, 1.62, -1.1), GUNMETAL, metal)
		for _, z in ipairs({ -2.9, -1.2, 0.6 }) do
			fixed("Bolt", Vector3.new(0.2, 0.34, 0.34), CFrame.new(sx * 2.26, 3.2, z) * acrossX, GUNMETAL, metal, cyl)
		end
		fixed("Ring", Vector3.new(0.16, 0.9, 0.9), CFrame.new(sx * 2.3, 2.4, 2.2), GUNMETAL, metal, cyl)
		for _, z in ipairs({ -2.4, 3 }) do
			fixed("Wheel", Vector3.new(0.9, 2.7, 2.7), CFrame.new(sx * 2.75, 1.35, z), DARK_WOOD, wood, cyl)
			fixed("Tyre", Vector3.new(0.5, 2.9, 2.9), CFrame.new(sx * 2.75, 1.35, z), GUNMETAL, metal, cyl)
			fixed("Hub", Vector3.new(1.2, 0.9, 0.9), CFrame.new(sx * 2.8, 1.35, z), GUNMETAL, metal, cyl)
		end
	end
	for _, z in ipairs({ -2.4, 3 }) do
		fixed("Axle", Vector3.new(5.4, 0.6, 0.6), CFrame.new(0, 1.35, z), DARK_WOOD, wood, cyl)
	end
	local quoin = Instance.new("WedgePart")
	quoin.Name = "Quoin"
	quoin.Anchored = true
	quoin.CanCollide = false
	quoin.CanQuery = false
	quoin.Size = Vector3.new(1.4, 0.9, 2.6)
	quoin.CFrame = look * CFrame.new(0, 2.05, 2.6)
	quoin.Color = WOOD
	quoin.Material = wood
	quoin.Parent = model
	fixed(
		"Rope",
		Vector3.new(5, 0.3, 0.3),
		CFrame.new(0, 2.6, 4.9),
		Color3.fromRGB(170, 140, 96),
		Enum.Material.Fabric,
		cyl
	)

	local pivot = look * CFrame.new(0, 3.95, -0.6) * CFrame.Angles(math.rad(12), 0, 0)
	local alongZ = CFrame.Angles(0, math.rad(90), 0)
	local barrel: { BasePart } = {}
	local function tube(name: string, z0: number, z1: number, dia: number, color: Color3)
		local cf = pivot * CFrame.new(0, 0, (z0 + z1) / 2) * alongZ
		local p = part(model, name, Vector3.new(math.abs(z1 - z0), dia, dia), cf, color, metal, cyl)
		p.CanCollide = false
		p.CanQuery = false
		table.insert(barrel, p)
	end
	tube("Breech", 3, 1.4, 2.6, GUNMETAL)
	tube("Reinforce", 1.4, -2, 2.35, GUNMETAL)
	tube("Chase", -2, -6.4, 1.95, GUNMETAL)
	tube("MuzzleSwell", -6.4, -7.2, 2.5, GUNMETAL)
	tube("MuzzleLip", -7.2, -7.5, 2.2, BRONZE)
	tube("Bore", -7.5, -7.56, 1.3, Color3.new(0, 0, 0))
	for _, z in ipairs({ 2.9, 1.4, -0.3, -2, -4.2, -6.3 }) do
		tube("Band", z + 0.2, z - 0.2, 2.75 - math.max(0, -z) * 0.07, BRONZE)
	end
	tube("CascabelNeck", 3.5, 3, 1, GUNMETAL)
	local knob = part(
		model,
		"Cascabel",
		Vector3.new(1.3, 1.3, 1.3),
		pivot * CFrame.new(0, 0, 3.9),
		BRONZE,
		metal,
		Enum.PartType.Ball
	)
	knob.CanCollide = false
	knob.CanQuery = false
	table.insert(barrel, knob)
	local trunnion = part(model, "Trunnions", Vector3.new(4.6, 0.95, 0.95), pivot, GUNMETAL, metal, cyl)
	trunnion.CanCollide = false
	trunnion.CanQuery = false
	table.insert(barrel, trunnion)
	local vent = part(model, "Vent", Vector3.new(0.4, 0.3, 0.4), pivot * CFrame.new(0, 1.3, 2.2), BRONZE, metal)
	vent.CanCollide = false
	vent.CanQuery = false
	table.insert(barrel, vent)
	for _, sx in ipairs({ -1, 1 }) do
		local handle =
			part(model, "Dolphin", Vector3.new(0.25, 0.5, 1.3), pivot * CFrame.new(sx * 0.45, 1.3, -0.6), BRONZE, metal)
		handle.CanCollide = false
		handle.CanQuery = false
		table.insert(barrel, handle)
	end

	local ball = Enum.PartType.Ball
	for i, o in ipairs({ { 0, 0 }, { 1.5, 0 }, { 0.75, 1.3 }, { 0.75, 0.45 } }) do
		local y = if i == 4 then 1.85 else 0.75
		fixed("Shot", Vector3.new(1.5, 1.5, 1.5), CFrame.new(5.4 + o[1], y, 1 + o[2]), GUNMETAL, metal, ball)
	end
	local keg = CFrame.new(-6, 1.6, 2.2) * CFrame.Angles(0, 0, math.rad(90))
	fixed("Keg", Vector3.new(3.2, 2.4, 2.4), keg, WOOD, wood, cyl)
	for _, dy in ipairs({ -1, 1 }) do
		fixed("KegHoop", Vector3.new(0.25, 2.55, 2.55), keg * CFrame.new(dy, 0, 0), GUNMETAL, metal, cyl)
	end
	local rod = CFrame.new(-5.2, 3, -1.5) * CFrame.Angles(math.rad(-68), math.rad(20), 0)
	fixed("Ramrod", Vector3.new(0.3, 0.3, 8), rod, WOOD, wood)
	fixed(
		"RamHead",
		Vector3.new(1.2, 0.9, 0.9),
		rod * CFrame.new(0, 0, -4.2) * alongZ,
		Color3.fromRGB(190, 176, 150),
		Enum.Material.Fabric,
		cyl
	)
	return barrel, pivot
end

local MESH_NAMES = { "CannonBase", "CannonCarriage", "CannonBarrel" }
local meshCache: { [string]: MeshPart } = {}
local meshTried = false

local function loadMeshes()
	if meshTried then
		return
	end
	meshTried = true
	local module = ReplicatedStorage:FindFirstChild("ModelAssets")
	if not (module and module:IsA("ModuleScript")) then
		return
	end
	local ok, assets = pcall(require, module)
	local set = if ok and type(assets) == "table" then (assets :: any).naval_v01 else nil
	if type(set) ~= "table" then
		return
	end
	for _, name in ipairs(MESH_NAMES) do
		local entry = set[name]
		if type(entry) == "table" and type(entry.mesh) == "string" then
			task.spawn(function()
				local options = { CollisionFidelity = Enum.CollisionFidelity.Box }
				local okMesh, made = pcall(function()
					return (AssetService :: any):CreateMeshPartAsync(Content.fromUri(entry.mesh), options)
				end)
				if not okMesh then
					okMesh, made = pcall(function()
						return (AssetService :: any):CreateMeshPartAsync(entry.mesh, options)
					end)
				end
				if okMesh and made then
					made.Name = name
					made.Anchored = true
					if typeof(entry.size) == "Vector3" then
						made.Size = entry.size
					end
					if type(entry.texture) == "string" then
						made.TextureID = entry.texture
					end
					meshCache[name] = made
				else
					warn("[CannonSiege] could not load mesh " .. name .. ": " .. tostring(made))
				end
			end)
		end
	end
end

local function meshesReady(): boolean
	for _, name in ipairs(MESH_NAMES) do
		if not meshCache[name] then
			return false
		end
	end
	return true
end

local function buildTurret(model: Model, pos: Vector3, look: CFrame)
	local cyl = Enum.PartType.Cylinder
	local up = CFrame.Angles(0, 0, math.rad(90))
	local stoneMat = Enum.Material.Cobblestone
	local h = PEDESTAL_TOP - SAND_TOP
	local function drum(name: string, r: number, y0: number, y1: number, color: Color3, mat: Enum.Material)
		local cf = CFrame.new(pos.X, SAND_TOP + (y0 + y1) / 2, pos.Z) * up
		part(model, name, Vector3.new(y1 - y0, r * 2, r * 2), cf, color, mat, cyl)
	end
	drum("Foot", 9.5, 0, 3, STONE_DARK, stoneMat)
	drum("FootStep", 8.5, 3, 5, STONE, stoneMat)
	drum("Shaft", 7, 5, h - 4, STONE, stoneMat)
	drum("Band", 7.25, h * 0.4, h * 0.4 + 1, STONE_DARK, Enum.Material.Slate)
	drum("Band", 7.25, h * 0.7, h * 0.7 + 1, STONE_DARK, Enum.Material.Slate)
	drum("Corbel", 8.6, h - 4, h - 2.5, STONE_DARK, stoneMat)
	drum("Corbel", 9.6, h - 2.5, h - 1.2, STONE, stoneMat)
	drum("Platform", 10.5, h - 1.2, h, STONE_DARK, Enum.Material.Slate)
	local centre = CFrame.new(pos.X, PEDESTAL_TOP, pos.Z) * (look - look.Position)
	for k = 0, 11 do
		local deg = k * 30
		if deg > 45 and deg < 315 then
			local cf = centre * CFrame.Angles(0, math.rad(deg), 0) * CFrame.new(0, 1.4, -9.6)
			part(model, "Merlon", Vector3.new(3.2, 2.8, 1.6), cf, STONE, stoneMat)
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		local slit = centre * CFrame.Angles(0, math.rad(side * 40), 0) * CFrame.new(0, -h * 0.45, -7)
		local s =
			part(model, "ArrowSlit", Vector3.new(0.8, 4.5, 0.3), slit, Color3.fromRGB(20, 18, 16), Enum.Material.Slate)
		s.CanCollide = false
		local post = centre * CFrame.Angles(0, math.rad(180 + side * 28), 0) * CFrame.new(0, 2.5, -8.6)
		part(model, "TorchPost", Vector3.new(0.6, 5, 0.6), post, WOOD, Enum.Material.Wood)
		local bowl = part(
			model,
			"TorchBowl",
			Vector3.new(1.6, 0.8, 1.6),
			post * CFrame.new(0, 2.9, 0),
			IRON,
			Enum.Material.Metal
		)
		local fire = Instance.new("Fire")
		fire.Size = 5
		fire.Heat = 9
		fire.Parent = bowl
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Range = 24
		light.Parent = bowl
	end
	local red = Color3.fromRGB(150, 28, 28)
	local gold = Color3.fromRGB(212, 170, 70)
	local banner =
		part(model, "Banner", Vector3.new(5, 11, 0.2), centre * CFrame.new(0, -9.5, -7.2), red, Enum.Material.Fabric)
	banner.CanCollide = false
	local trim = part(
		model,
		"BannerTrim",
		Vector3.new(5.4, 0.7, 0.3),
		centre * CFrame.new(0, -4.2, -7.25),
		gold,
		Enum.Material.Metal
	)
	trim.CanCollide = false
	local hem = part(
		model,
		"BannerHem",
		Vector3.new(5, 0.7, 0.25),
		centre * CFrame.new(0, -14.6, -7.22),
		gold,
		Enum.Material.Fabric
	)
	hem.CanCollide = false
	local crest = part(
		model,
		"BannerCrest",
		Vector3.new(0.3, 2.6, 2.6),
		centre * CFrame.new(0, -9, -7.35) * CFrame.Angles(0, math.rad(90), 0),
		gold,
		Enum.Material.Metal,
		cyl
	)
	crest.CanCollide = false
end

local function buildCannons(parent: Instance): { Cannon }
	loadMeshes()
	local w0 = os.clock()
	while not meshesReady() and os.clock() - w0 < 6 do
		task.wait(0.1)
	end
	local useMeshes = meshesReady()
	local S = CANNON_SCALE
	local list: { Cannon } = {}
	for i = 1, CANNONS do
		local a = (i - 0.5) / CANNONS * 2 * math.pi
		local pos = Vector3.new(math.cos(a) * CANNON_R, 0, math.sin(a) * CANNON_R)
		local model = Instance.new("Model")
		model.Name = "Cannon" .. i
		model.Parent = parent
		local look = CFrame.lookAt(Vector3.new(pos.X, PEDESTAL_TOP, pos.Z), Vector3.new(0, PEDESTAL_TOP, 0))
		buildTurret(model, pos, look)
		if useMeshes then
			local function mesh(name: string, cf: CFrame): MeshPart
				local m = meshCache[name]:Clone()
				m.Size = m.Size * S
				m.CFrame = cf * CFrame.Angles(0, math.pi, 0)
				m.CanCollide = false
				m.CanQuery = false
				m.Parent = model
				return m
			end
			mesh("CannonBase", look * CFrame.new(Vector3.new(1.3, 0.9, 0.3) * S))
			mesh("CannonCarriage", look * CFrame.new(Vector3.new(0, 1.34, 0.7) * S))
			local pivot = look * CFrame.new(Vector3.new(0, 2.2, -0.4) * S) * CFrame.Angles(math.rad(12), 0, 0)
			local barrel = mesh("CannonBarrel", pivot * CFrame.new(Vector3.new(0, 0.08, -0.65) * S))
			table.insert(list, {
				model = model,
				muzzle = (pivot * CFrame.new(0, 0, -4.3 * S)).Position,
				aim = pivot.LookVector,
				barrel = { barrel },
				base = { barrel.CFrame },
				back = -pivot.LookVector * 1.6,
			})
		else
			local barrel, pivot = buildGun(model, look)
			local base: { CFrame } = {}
			for j, p in ipairs(barrel) do
				base[j] = p.CFrame
			end
			table.insert(list, {
				model = model,
				muzzle = (pivot * CFrame.new(0, 0, -7.8)).Position,
				aim = pivot.LookVector,
				barrel = barrel,
				base = base,
				back = -pivot.LookVector * 1.6,
			})
		end
	end
	return list
end

function CannonSiege.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("CannonSiege")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "CannonSiege"
	folder.Parent = arenas
	local ballFolder = Instance.new("Folder")
	ballFolder.Name = "Cannonballs"
	ballFolder.Parent = folder

	local players = ctx.Players :: { Player }
	local lobby = workspace:FindFirstChild("Lobby")
	local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
	local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
	local function toBox(player: Player)
		if boxSpot then
			ctx.Teleport(player, boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
		end
	end
	for _, player in ipairs(players) do
		toBox(player)
	end
	ctx.SetStatus("The cannons are being rolled out...")

	local stones, spots, fixedParts = buildTower(folder)
	local risers: { BasePart } = {}
	local riserCFs: { CFrame } = {}
	for _, st in ipairs(stones) do
		table.insert(risers, st.part)
		table.insert(riserCFs, st.part.CFrame)
	end
	for _, p in ipairs(fixedParts) do
		table.insert(risers, p)
		table.insert(riserCFs, p.CFrame)
	end
	local deckOne: { Stone } = {}
	local baseStones: { Stone } = {}
	local firstTop = LEVELS[1].top
	for _, st in ipairs(stones) do
		local y = st.part.Position.Y
		if st.part.Name == "Deck" and math.abs(y - (firstTop - DECK_T / 2)) < 0.1 then
			table.insert(deckOne, st)
		elseif (st.part.Name == "Wall" or st.part.Name == "Pier") and y < firstTop - DECK_T then
			table.insert(baseStones, st)
		end
	end
	table.sort(baseStones, function(a: Stone, b: Stone): boolean
		return a.part.Position.Y + a.part.Size.Y / 2 > b.part.Position.Y + b.part.Size.Y / 2
	end)
	local baseNext = 1
	local baseFailing = false
	local function setRise(down: number)
		local off = Vector3.new(0, -down, 0)
		local out = table.create(#risers)
		for i, cf in ipairs(riserCFs) do
			out[i] = cf + off
		end
		workspace:BulkMoveTo(risers, out, Enum.BulkMoveMode.FireCFrameChanged)
	end
	setRise(RISE_DEPTH)
	local cannons = buildCannons(folder)

	local colosseum = lobby and lobby:FindFirstChild("Colosseum")
	local floor = colosseum and colosseum:FindFirstChild("Floor")
	local doors: { Model } = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	local function placeDoors(amount: number)
		for _, door in ipairs(doors) do
			local closed = door:GetAttribute("ClosedPivot") :: CFrame
			local dir = (door:GetAttribute("SlideX") :: number?) or 1
			local dist = (door:GetAttribute("SlideDist") :: number?) or 113
			local drop = math.min(1, amount * 3) * 3.2
			local slide = math.max(0, (amount - 1 / 3) * 1.5) * dist
			door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
		end
	end
	local function moveDoors(from: number, to: number, seconds: number)
		local m0 = os.clock()
		while true do
			local k = math.clamp((os.clock() - m0) / seconds, 0, 1)
			placeDoors(from + (to - from) * k * k * (3 - 2 * k))
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end
	type Hidden = { inst: BasePart, transparency: number, collide: boolean }
	local hidden: { Hidden } = {}
	local effectsOff: { Instance } = {}
	local function hide(d: BasePart)
		table.insert(hidden, { inst = d, transparency = d.Transparency, collide = d.CanCollide })
		d.Transparency = 1
	end
	local decor = colosseum and colosseum:FindFirstChild("FloorDecor")
	if decor and #doors > 0 then
		for _, d in ipairs(decor:GetDescendants()) do
			if d:IsA("BasePart") and Vector3.new(d.Position.X, 0, d.Position.Z).Magnitude < PIT_R + 2 then
				hide(d)
				d.CanCollide = false
			end
		end
	end
	local lavaPit = floor and floor:FindFirstChild("LavaPit")
	if lavaPit and #doors > 0 then
		for _, d in ipairs(lavaPit:GetDescendants()) do
			if d:IsA("BasePart") then
				local lava = d.Material == Enum.Material.Neon or string.find(string.lower(d.Name), "lava") ~= nil
				if lava and d.Transparency < 1 then
					hide(d)
				end
			elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Beam") then
				local effect = d :: any
				if effect.Enabled then
					table.insert(effectsOff, d)
					effect.Enabled = false
				end
			end
		end
	end
	local function restoreFloor()
		for _, h in ipairs(hidden) do
			if h.inst.Parent then
				h.inst.Transparency = h.transparency
				h.inst.CanCollide = h.collide
			end
		end
		for _, d in ipairs(effectsOff) do
			if d.Parent then
				(d :: any).Enabled = true
			end
		end
		placeDoors(0)
	end
	local darkCF = CFrame.new(0, PIT_FLOOR + 0.5, 0) * CFrame.Angles(0, 0, math.rad(90))
	local dark = part(
		folder,
		"PitDark",
		Vector3.new(1, PIT_R * 2 + 6, PIT_R * 2 + 6),
		darkCF,
		Color3.new(0, 0, 0),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	dark.CanCollide = false
	dark.CanQuery = false
	dark.CastShadow = false

	-- the water
	local water = part(
		folder,
		"FloodWater",
		Vector3.new(0.2, WATER_R * 2, WATER_R * 2),
		CFrame.new(0, SAND_TOP, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(40, 110, 150),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	water.CanCollide = false
	water.CanQuery = false
	water.Reflectance = 0.08
	water.Transparency = 0.15
	local deep = part(
		folder,
		"DeepWater",
		Vector3.new(0.2, WATER_R * 2, WATER_R * 2),
		CFrame.new(0, SAND_TOP, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(24, 74, 110),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	deep.CanCollide = false
	deep.CanQuery = false
	deep.CastShadow = false
	local waterBottom = if #doors > 0 then PIT_FLOOR + 1 else SAND_TOP - 0.1
	local waterLevel = waterBottom
	local function setWater(level: number)
		waterLevel = level
		local h = math.max(0.2, level - waterBottom)
		water.Size = Vector3.new(h, WATER_R * 2, WATER_R * 2)
		water.CFrame = CFrame.new(0, waterBottom + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
		local dh = math.max(0.2, level - DEEP_GAP - waterBottom)
		deep.Size = Vector3.new(dh, WATER_R * 2, WATER_R * 2)
		deep.CFrame = CFrame.new(0, waterBottom + dh / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	setWater(waterBottom)

	-- players onto the decks, spread out (top deck first)
	local order = {}
	for i = #spots, 1, -1 do
		table.insert(order, spots[i])
	end
	local function boardTower()
		for i, player in ipairs(players) do
			if ctx.IsAlive(player) then
				local spot = order[(i - 1) % #order + 1]
				ctx.Teleport(player, CFrame.new(spot) * CFrame.Angles(0, math.random() * 2 * math.pi, 0))
			end
		end
	end

	-- ===== breaking the tower =====
	local function loosen(st: Stone)
		if st.loose or not st.part.Parent then
			return
		end
		st.loose = true
		st.freedAt = os.clock()
		st.life = DEBRIS_LIFE
		for _, w in ipairs(st.welds) do
			w:Destroy()
		end
		table.clear(st.welds)
	end

	local function blast(at: Vector3)
		-- cut the stones in the blast free; anything no longer joined to the footing falls by itself
		for _, st in ipairs(stones) do
			if not st.loose and st.part.Parent and (st.part.Position - at).Magnitude < BLAST_R then
				loosen(st)
			end
		end
		local reached: { [Stone]: boolean } = {}
		local queue: { Stone } = {}
		for _, st in ipairs(stones) do
			if st.grounded and not st.loose and st.part.Parent then
				reached[st] = true
				table.insert(queue, st)
			end
		end
		local head = 1
		while head <= #queue do
			local st = queue[head]
			head += 1
			for _, other in ipairs(st.links) do
				if not reached[other] and not other.loose and other.part.Parent then
					reached[other] = true
					table.insert(queue, other)
				end
			end
		end
		for _, st in ipairs(stones) do
			if not st.loose and st.part.Parent and not reached[st] then
				st.loose = true
				st.freedAt = os.clock()
				st.life = FALL_LIFE
			end
		end
		-- a real explosion throws the loose stones (and anyone standing there) outwards; it hurts nobody
		local e = Instance.new("Explosion")
		e.Position = at
		e.BlastRadius = BLAST_R
		e.BlastPressure = BLAST_PRESSURE
		e.DestroyJointRadiusPercent = 0
		e.ExplosionType = Enum.ExplosionType.NoCraters
		e.Parent = workspace
	end

	-- ===== cannons =====
	type Ball = { part: BasePart, pos: Vector3, vel: Vector3, born: number }
	local balls: { Ball } = {}

	-- one cannon fires at a stone still standing above the water (no warning: they fire at will)
	local function fire(cannon: Cannon)
		local standing: { Stone } = {}
		for _, st in ipairs(stones) do
			if
				not st.loose
				and st.part.Parent
				and st.part.Name ~= "Ladder"
				and st.part.Position.Y + st.part.Size.Y / 2 > WATER_LEVEL + 1
			then
				table.insert(standing, st)
			end
		end
		if #standing == 0 then
			return
		end
		local aim = standing[math.random(1, #standing)].part.Position
		local alive = ctx.GetAlive()
		if #alive > 0 and math.random() < HUNT_CHANCE then
			local root = ctx.GetRoot(alive[math.random(1, #alive)])
			if root then
				local near: { Stone } = {}
				for _, st in ipairs(standing) do
					if (st.part.Position - root.Position).Magnitude < HUNT_R then
						table.insert(near, st)
					end
				end
				if #near > 0 then
					aim = near[math.random(1, #near)].part.Position
				end
			end
		end
		local from = cannon.muzzle
		local flight = (aim - from).Magnitude / BALL_SPEED
		local vel = (aim - from).Unit * BALL_SPEED + Vector3.new(0, 0.5 * BALL_GRAVITY * flight, 0)
		local ball = part(
			ballFolder,
			"Cannonball",
			Vector3.one * BALL_SIZE,
			CFrame.new(from),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		ball.CanCollide = false
		ball.CanQuery = false
		table.insert(balls, { part = ball, pos = from, vel = vel, born = os.clock() })
		local holder =
			part(ballFolder, "MuzzleFx", Vector3.one, CFrame.lookAt(from, from + cannon.aim), IRON, Enum.Material.Metal)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		Debris:AddItem(holder, 5)
		local boom = Instance.new("Sound")
		boom.SoundId = BOOM_SOUND
		boom.Volume = 1.6
		boom.PlaybackSpeed = 0.85 + math.random() * 0.2
		boom.RollOffMinDistance = 60
		boom.RollOffMaxDistance = 700
		boom.Parent = holder
		boom:Play()
		local flame = Instance.new("ParticleEmitter")
		flame.Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(255, 110, 20))
		flame.LightEmission = 1
		flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3.5), NumberSequenceKeypoint.new(1, 0.5) })
		flame.Transparency = NumberSequence.new(0, 1)
		flame.Lifetime = NumberRange.new(0.12, 0.3)
		flame.Speed = NumberRange.new(50, 110)
		flame.SpreadAngle = Vector2.new(13, 13)
		flame.EmissionDirection = Enum.NormalId.Front
		flame.Rate = 0
		flame.Parent = holder
		flame:Emit(40)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(235, 232, 225), Color3.fromRGB(120, 118, 115))
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 15) })
		smoke.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		smoke.Lifetime = NumberRange.new(2, 3.6)
		smoke.Speed = NumberRange.new(10, 34)
		smoke.Drag = 2.2
		smoke.Acceleration = Vector3.new(0, 3, 0)
		smoke.SpreadAngle = Vector2.new(24, 24)
		smoke.EmissionDirection = Enum.NormalId.Front
		smoke.RotSpeed = NumberRange.new(-40, 40)
		smoke.Rate = 0
		smoke.Parent = holder
		smoke:Emit(45)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 180, 90)
		glow.Range = 60
		glow.Brightness = 8
		glow.Parent = holder
		local flash = part(
			ballFolder,
			"MuzzleFlash",
			Vector3.one * 3,
			CFrame.new(from + cannon.aim * 2),
			Color3.fromRGB(255, 220, 140),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		flash.CanCollide = false
		flash.CanQuery = false
		flash.CastShadow = false
		local ringCF = CFrame.lookAt(from + cannon.aim * 3, from + cannon.aim * 4) * CFrame.Angles(0, math.rad(90), 0)
		local ring = part(
			ballFolder,
			"Shockwave",
			Vector3.new(0.4, 4, 4),
			ringCF,
			Color3.new(1, 1, 1),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CastShadow = false
		ring.Transparency = 0.55
		local rippleCF = CFrame.new(from.X, waterLevel + 0.15, from.Z) * CFrame.Angles(0, 0, math.rad(90))
		local ripple = part(
			ballFolder,
			"Ripple",
			Vector3.new(0.1, 8, 8),
			rippleCF,
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		ripple.CanCollide = false
		ripple.CanQuery = false
		ripple.CastShadow = false
		ripple.Transparency = 0.6
		task.spawn(function()
			local f0 = os.clock()
			while true do
				local t = os.clock() - f0
				local kick = math.clamp(t / 0.08, 0, 1) * (1 - math.clamp((t - 0.08) / 0.6, 0, 1))
				for j, p in ipairs(cannon.barrel) do
					if p.Parent then
						p.CFrame = cannon.base[j] + cannon.back * kick
					end
				end
				if flash.Parent then
					local k = math.clamp(t / 0.14, 0, 1)
					flash.Size = Vector3.one * (3 + 9 * k)
					flash.Transparency = k
					glow.Brightness = 8 * (1 - k)
				end
				if ring.Parent then
					local k = math.clamp(t / 0.4, 0, 1)
					local d = 4 + 50 * k
					ring.Size = Vector3.new(0.4, d, d)
					ring.Transparency = 0.55 + 0.45 * k
				end
				if ripple.Parent then
					local k = math.clamp(t / 0.9, 0, 1)
					local d = 8 + 70 * k
					ripple.Size = Vector3.new(0.1, d, d)
					ripple.Transparency = 0.6 + 0.4 * k
				end
				if t > 0.9 then
					break
				end
				RunService.Heartbeat:Wait()
			end
			flash:Destroy()
			ring:Destroy()
			ripple:Destroy()
			glow:Destroy()
		end)
	end

	local stepConn = RunService.Heartbeat:Connect(function(dt)
		for i = #balls, 1, -1 do
			local f = balls[i]
			local newVel = f.vel - Vector3.new(0, BALL_GRAVITY * dt, 0)
			local step = (f.vel + newVel) * 0.5 * dt
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local skip: { Instance } = { ballFolder, water }
			for _, c in ipairs(cannons) do
				table.insert(skip, c.model)
			end
			params.FilterDescendantsInstances = skip
			local hit = workspace:Raycast(f.pos, step, params)
			if hit or (f.pos + step).Y < waterLevel or os.clock() - f.born > 5 then
				if hit then
					blast(hit.Position)
				end
				f.part:Destroy()
				table.remove(balls, i)
			else
				f.pos += step
				f.vel = newVel
				f.part.CFrame = CFrame.new(f.pos)
			end
		end
	end)

	-- ===== the round =====
	local winners: { Player } = {}
	local ok, err = pcall(function()
		ctx.SetStatus("The floor opens...")
		if #doors > 0 then
			moveDoors(0, 1, DOOR_TIME)
		end
		ctx.SetStatus("A tower rises out of the dark!")
		local r0 = os.clock()
		while true do
			local k = math.clamp((os.clock() - r0) / RISE_TIME, 0, 1)
			setRise(RISE_DEPTH * (1 - k * k * (3 - 2 * k)))
			setWater(waterBottom + (SAND_TOP - waterBottom) * k)
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		setRise(0)
		task.wait(0.5)
		for _, st in ipairs(stones) do
			st.part.Anchored = false
		end
		boardTower()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Hold the tower! The cannons are loading... " .. i)
			setWater(SAND_TOP + (WATER_LEVEL - SAND_TOP) * (COUNTDOWN - i + 1) / (COUNTDOWN + WATER_RISE))
			task.wait(1)
		end
		local t0 = os.clock()
		local nextShot: { number } = {}
		for i = 1, #cannons do
			nextShot[i] = FIRST_SHOT + math.random() * RELOAD_JITTER -- each cannon on its own timer
		end
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			local fillK = math.clamp((t + COUNTDOWN) / (COUNTDOWN + WATER_RISE), 0, 1)
			setWater(SAND_TOP + (WATER_LEVEL - SAND_TOP) * fillK)
			local reload = RELOAD_START + (RELOAD_END - RELOAD_START) * math.clamp(t / ROUND_LIMIT, 0, 1)
			for i, cannon in ipairs(cannons) do
				if t >= nextShot[i] then
					fire(cannon)
					nextShot[i] = t + reload + math.random() * RELOAD_JITTER
				end
			end
			local now = os.clock()
			for _, st in ipairs(stones) do
				if st.loose and st.part.Parent then
					if now - st.freedAt > st.life or st.part.Position.Y < waterLevel - 3 then
						st.part:Destroy()
					end
				end
			end
			if not baseFailing then
				local gone = 0
				for _, st in ipairs(deckOne) do
					if st.loose or not st.part.Parent then
						gone += 1
					end
				end
				baseFailing = #deckOne > 0 and gone / #deckOne >= BASE_FAILS_AT
			else
				local freed = 0
				while freed < BASE_RATE and baseNext <= #baseStones do
					local st = baseStones[baseNext]
					baseNext += 1
					if not st.loose and st.part.Parent then
						loosen(st)
						st.part.AssemblyLinearVelocity = Vector3.new(st.part.Position.X, 0, st.part.Position.Z).Unit
							* 14
						freed += 1
					end
				end
			end
			local left = 0
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and root.Position.Y < waterLevel + 0.5 then
					ctx.SetStatus(player.Name .. " fell into the water!")
					ctx.Eliminate(player)
				else
					left += 1
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need then
				break
			end
			ctx.SetStatus(
				string.format(
					"Cannons firing! Hold on to the tower | %d left | %ds",
					left,
					math.max(0, math.ceil(ROUND_LIMIT - t))
				)
			)
			task.wait(1 / CHECK_RATE)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end)
	if not ok then
		warn("Cannon Siege error: " .. tostring(err))
	end

	stepConn:Disconnect()
	for _, player in ipairs(players) do
		if player.Parent and ctx.GetRoot(player) then
			toBox(player)
		end
	end
	local endParts: { BasePart } = {}
	local endCFs: { CFrame } = {}
	for _, p in ipairs(risers) do
		if p.Parent then
			p.Anchored = true
			table.insert(endParts, p)
			table.insert(endCFs, p.CFrame)
		end
	end
	local sinkFrom = waterLevel
	local s0 = os.clock()
	while true do
		local k = math.clamp((os.clock() - s0) / SINK_TIME, 0, 1)
		local e = k * k * (3 - 2 * k)
		setWater(sinkFrom + (waterBottom - sinkFrom) * e)
		local off = Vector3.new(0, -RISE_DEPTH * e, 0)
		local out = table.create(#endParts)
		for j, cf in ipairs(endCFs) do
			out[j] = cf + off
		end
		workspace:BulkMoveTo(endParts, out, Enum.BulkMoveMode.FireCFrameChanged)
		if k >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	folder:Destroy()
	if #doors > 0 and ok then
		moveDoors(1, 0, DOOR_TIME)
	end
	restoreFloor()
	return winners
end

return CannonSiege
