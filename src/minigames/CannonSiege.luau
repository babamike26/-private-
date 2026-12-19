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

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")

local CannonSiege = {}
CannonSiege.Name = "Cannon Siege"
CannonSiege.Description =
	"Cannons are firing at the tower! Stay on it as it gets blown apart, and don't fall in the water!"

-- round
local COUNTDOWN = 3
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

local function buildTower(parent: Instance): ({ Stone }, { Vector3 })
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
	part(model, "Footing", footing, CFrame.new(0, SAND_TOP - 0.5, 0), STONE_DARK, Enum.Material.Cobblestone)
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
	for _, st in ipairs(stones) do
		st.part.Anchored = false
	end
	return stones, spots
end

type Cannon = { model: Model, muzzle: Vector3, barrel: BasePart, base: CFrame }

local function buildCannons(parent: Instance): { Cannon }
	local list: { Cannon } = {}
	for i = 1, CANNONS do
		local a = (i - 0.5) / CANNONS * 2 * math.pi
		local pos = Vector3.new(math.cos(a) * CANNON_R, 0, math.sin(a) * CANNON_R)
		local model = Instance.new("Model")
		model.Name = "Cannon" .. i
		model.Parent = parent
		local h = PEDESTAL_TOP - SAND_TOP
		part(
			model,
			"Pedestal",
			Vector3.new(12, h, 12),
			CFrame.new(pos.X, SAND_TOP + h / 2, pos.Z),
			STONE_DARK,
			Enum.Material.Cobblestone
		)
		local look = CFrame.lookAt(Vector3.new(pos.X, PEDESTAL_TOP, pos.Z), Vector3.new(0, PEDESTAL_TOP, 0))
		local carriage =
			part(model, "Carriage", Vector3.new(4, 2.5, 7), look * CFrame.new(0, 1.25, 0), WOOD, Enum.Material.Wood)
		for _, s in ipairs({ -1, 1 }) do
			local w = part(
				model,
				"Wheel",
				Vector3.new(0.8, 4, 4),
				look * CFrame.new(s * 2.4, 2, 1.5),
				WOOD,
				Enum.Material.Wood,
				Enum.PartType.Cylinder
			)
			w.CanCollide = false
		end
		local barrelCF = look * CFrame.new(0, 3.6, -1.5) * CFrame.Angles(math.rad(12), 0, 0)
		local barrel = part(model, "Barrel", Vector3.new(2.2, 2.2, 9), barrelCF, IRON, Enum.Material.Metal)
		carriage.CanCollide = false
		table.insert(
			list,
			{ model = model, muzzle = (barrelCF * CFrame.new(0, 0, -5)).Position, barrel = barrel, base = barrelCF }
		)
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

	local stones, spots = buildTower(folder)
	local cannons = buildCannons(folder)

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
	local waterLevel = SAND_TOP
	local function setWater(level: number)
		waterLevel = level
		local h = math.max(0.2, level - (SAND_TOP - 0.1))
		water.Size = Vector3.new(h, WATER_R * 2, WATER_R * 2)
		water.CFrame = CFrame.new(0, SAND_TOP - 0.1 + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end

	-- players onto the decks, spread out (top deck first)
	local players = ctx.Players :: { Player }
	local order = {}
	for i = #spots, 1, -1 do
		table.insert(order, spots[i])
	end
	for i, player in ipairs(players) do
		local spot = order[(i - 1) % #order + 1]
		ctx.Teleport(player, CFrame.new(spot) * CFrame.Angles(0, math.random() * 2 * math.pi, 0))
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
				and st.part.Position.Y > WATER_LEVEL + 2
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
		-- muzzle smoke and a kick of the barrel
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(210, 210, 210))
		smoke.Size = NumberSequence.new(3, 8)
		smoke.Transparency = NumberSequence.new(0.2, 1)
		smoke.Lifetime = NumberRange.new(0.8, 1.5)
		smoke.Speed = NumberRange.new(6, 12)
		smoke.Rate = 0
		local puff = part(ballFolder, "Smoke", Vector3.one, CFrame.new(from), IRON, Enum.Material.Metal)
		puff.Transparency = 1
		puff.CanCollide = false
		puff.CanQuery = false
		smoke.Parent = puff
		smoke:Emit(20)
		Debris:AddItem(puff, 2)
		cannon.barrel.CFrame = cannon.base * CFrame.new(0, 0, 1.2)
		task.delay(0.25, function()
			if cannon.barrel.Parent then
				cannon.barrel.CFrame = cannon.base
			end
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

	-- after everyone has been moved out: drain the water, clear the tower, cannons and rubble
	task.delay(0.5, function()
		stepConn:Disconnect()
		local from = waterLevel
		local d0 = os.clock()
		while os.clock() - d0 < 3 do
			setWater(from + (SAND_TOP - from) * ((os.clock() - d0) / 3))
			task.wait()
		end
		folder:Destroy()
	end)
	return winners
end

return CannonSiege
