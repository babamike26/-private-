--!strict
-- BurningVillage (ModuleScript in ServerStorage > MiniGames)
-- A Roman village of tall houses stands round the arena. The pit doors slide open and a volcano (a craggy
-- mountain of boulders with ridges and gullies, steep near the top) rises out
-- of the pit while the pit fills with lava to the brim; then it erupts. Lava cascades down the mountain
-- step by step (a fall down each step, a pool across it) to the pit. Lava bombs arc out of the crater: a bomb sets fire to any house it lands on
-- or beside, and anyone it lands on is out. Lava runs down the mountain (its rock is deadly to touch once
-- it erupts), floods the arena and keeps rising until one player is left.
-- The houses are built from real physics pieces welded together on a stone footing (stucco walls, a red
-- ground floor, shutters, a pitched tile roof, a ladder up one side). A burning house loses its
-- ground-floor walls one by one, starting on one side, while the fire climbs the storeys above (blackened
-- walls, glowing shutters, flames and smoke on the walls); when the
-- last wall goes the whole house tips over that way and breaks apart as it falls, and the fire jumps to
-- the houses next door. Houses also catch fire on their own through the round.
-- Plank bridges join the roofs of neighbouring houses and long rope bridges cross some of the streets; a
-- bridge burns through and drops when a house at either end catches fire.
-- Touch the lava and you're out. Last player standing wins.
-- Nothing on the ground warns where a bomb will land: you see it coming through the air.
-- Everything is made by this script and removed after the round: every house left burns down into the
-- lava at once, the wreckage goes down with the lava as it drains, the volcano sinks back and the pit
-- doors close over it (door code copied from ChariotDodge). Server-only; no client script.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local RunService = game:GetService("RunService")

local BurningVillage = {}
BurningVillage.Name = "Burning Village"
BurningVillage.Description =
	"A volcano rises out of the pit and rains fire on the village! Climb the burning houses and outlive everyone as the lava rises!"

-- round
local COUNTDOWN = 3
local DOOR_TIME = 4 -- the pit doors slide open
local RISE_TIME = 7 -- the volcano comes up out of the pit: time to start climbing
local ROUND_LIMIT = 150 -- seconds after the eruption for the lava to reach LAVA_TOP
local CHECK = 0.1

-- lava
local LAVA_R = 218
local FLOOD_START = 8 -- seconds after the eruption before lava spreads over the arena floor
local LAVA_TOP = 72 -- above the arena floor, at ROUND_LIMIT: higher than every roof, so there is always a last one
local LAVA_KILL = 2

-- volcano
local CONE_LAYERS = 12
local CONE_LAYER_H = 6.5 -- 78 studs tall
local CHANNEL_OUT = 1.8 -- a river's bed of rock stands this far out of the boulders round it
local CHANNEL_UP = 2.1 -- and this far above them
local CONE_BASE_R = 100 -- the pit is 109
local CONE_TOP_R = 26
local RIVERS = 7 -- rivers of lava running down the mountain
local RIVER_TIME = 13 -- seconds for a river to pour from the crater down to the pit
local RIVER_PULSES = 5 -- bright surges running down each river
local PIT_R = 108.6 -- the lava in the pit, round the foot of the mountain
local PIT_LAVA_Y = -40

-- lava bombs
local BOMB_EVERY_START, BOMB_EVERY_END = 3.2, 1.1 -- seconds between bombs, at the start and at the end
local BOMB_TIME_MIN, BOMB_TIME_MAX = 2.4, 3.6 -- seconds in the air (near, far)
local BOMB_ARC = 55 -- how high above a straight line it flies
local BOMB_SIZE = 6
local BOMB_FIRE_R = 14 -- a house this close to where it lands catches fire
local BOMB_KILL_R = 7 -- a player this close to where it lands is out

-- houses
local STOREY_H = 5
local HOUSE_W = 17
local CLUSTERS = 10
local CLUSTER_R = 168
local CLUSTER_PITCH = 22 -- house width + a 5-stud alley
local MIN_STOREYS, MAX_STOREYS = 5, 12 -- 25 to 60 studs tall
local FIRST_FIRE, LAST_FIRE = 12, 120 -- seconds after the eruption: houses that no bomb has hit catch fire anyway
local SPREAD_RANGE = 32 -- a collapsing house sets fire to standing houses this close
local SPREAD_MIN, SPREAD_MAX = 3, 9 -- seconds for the fire to jump
local SMOULDER = 3.5 -- seconds of fire before the first wall falls
local WALL_STEP_MIN, WALL_STEP_MAX = 0.9, 1.4 -- seconds between ground-floor walls burning away
local TOPPLE_SPIN = 0.7 -- how hard a collapsing house tips over (radians per second)
local BREAKUP_TIME = 3.5 -- seconds a collapsing house keeps breaking apart
local BREAKUP_STEP = 0.08
local WRECK_LIFE = 18 -- seconds before the wreckage is removed
local END_BURN = 2.2 -- seconds at the end of the round for every house left to burn down into the lava
local CLIMB_RATE = 9 -- pieces of a burning house the fire climbs past each second
local HOUSE_FIRES = 9 -- flames on one burning house at most

local STUCCO = {
	Color3.fromRGB(232, 220, 194),
	Color3.fromRGB(222, 196, 150),
	Color3.fromRGB(226, 204, 182),
	Color3.fromRGB(214, 206, 188),
}
local POMPEII_RED = Color3.fromRGB(150, 52, 40)
local TIMBER = Color3.fromRGB(92, 62, 38)
local ROPE = Color3.fromRGB(170, 140, 96)
local SHUTTER = Color3.fromRGB(74, 52, 36)
local LAMP = Color3.fromRGB(255, 200, 110)
local STONE_DARK = Color3.fromRGB(128, 120, 108)
local ROOF = Color3.fromRGB(184, 88, 52)
local ROOF_DARK = Color3.fromRGB(160, 74, 46)
local CHARRED = Color3.fromRGB(45, 32, 26)
local LAVA = Color3.fromRGB(255, 100, 20)
local LAVA_BRIGHT = Color3.fromRGB(255, 128, 28)
local LAVA_HOT = Color3.fromRGB(255, 210, 100)
local ROCKS = {
	Color3.fromRGB(58, 52, 50),
	Color3.fromRGB(46, 42, 42),
	Color3.fromRGB(70, 60, 54),
	Color3.fromRGB(38, 34, 36),
	Color3.fromRGB(62, 58, 60),
}
local ROCK_HOT = Color3.fromRGB(96, 44, 30) -- the rock near the crater is scorched red
local ROCK_DARK = Color3.fromRGB(36, 32, 32)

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

local function truss(parent: Instance, size: Vector3, cf: CFrame): TrussPart
	local t = Instance.new("TrussPart")
	t.Name = "Ladder"
	t.Anchored = true
	t.Size = size
	t.CFrame = cf
	t.Color = TIMBER
	t.Material = Enum.Material.Wood
	t.Parent = parent
	return t
end

-- ===== pit doors (copied from SpinningCube) =====
local function getFloor(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

local function getDoors(): { Model }
	local floor = getFloor()
	local doors = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	return doors
end

local function setPitOpen(on: boolean)
	local floor = getFloor()
	local pit = floor and floor:FindFirstChild("LavaPit")
	if pit then
		pit:SetAttribute("Open", on)
		for _, l in ipairs(pit:GetDescendants()) do
			if l:IsA("PointLight") then
				l.Enabled = on
			end
		end
	end
end

-- the doors drop a little and slide apart under the sand, like in Lava Rising; hidden while open
type DoorInfo = {
	door: Model,
	closed: CFrame,
	slide: Vector3,
	hidden: { { inst: Instance, transparency: number, collide: boolean } },
}

local DOOR_DROP = 3.2

local function doorInfos(): { DoorInfo }
	local infos = {}
	for _, door in ipairs(getDoors()) do
		local closed = door:GetAttribute("ClosedPivot") :: CFrame
		door:PivotTo(closed)
		local dir = (door:GetAttribute("SlideX") :: number?) or 1
		local dist = (door:GetAttribute("SlideDist") :: number?) or 113
		table.insert(infos, { door = door, closed = closed, slide = Vector3.new(dir * dist, 0, 0), hidden = {} })
	end
	return infos
end

-- amount 0..1, like Lava Rising: the first third drops the doors, the rest slides them out under the sand
local function placeTrapDoors(infos: { DoorInfo }, amount: number)
	for _, d in ipairs(infos) do
		local drop = math.min(1, amount * 3) * DOOR_DROP
		local slide = math.max(0, (amount - 1 / 3) * 1.5)
		d.door:PivotTo(d.closed + d.slide * slide - Vector3.new(0, drop, 0))
	end
end

-- the open panels lie under the sand ring, where the falling tiles would bare them: hide them while open
local function showDoors(infos: { DoorInfo }, shown: boolean)
	for _, d in ipairs(infos) do
		if shown then
			for _, h in ipairs(d.hidden) do
				if h.inst.Parent then
					(h.inst :: any).Transparency = h.transparency
					if h.inst:IsA("BasePart") then
						h.inst.CanCollide = h.collide
					end
				end
			end
			d.hidden = {}
		elseif #d.hidden == 0 then
			for _, inst in ipairs(d.door:GetDescendants()) do
				if inst:IsA("BasePart") then
					table.insert(d.hidden, { inst = inst, transparency = inst.Transparency, collide = inst.CanCollide })
					inst.Transparency = 1
					inst.CanCollide = false
				elseif inst:IsA("Decal") or inst:IsA("Texture") then
					table.insert(d.hidden, { inst = inst, transparency = inst.Transparency, collide = false })
					inst.Transparency = 1
				end
			end
		end
	end
end

local function moveTrapDoors(infos: { DoorInfo }, open: boolean, seconds: number)
	if not open then
		showDoors(infos, true)
	end
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = t * t * (3 - 2 * t)
		placeTrapDoors(infos, if open then e else 1 - e)
		if t >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	if open then
		showDoors(infos, false)
	else
		for _, d in ipairs(infos) do
			d.door:PivotTo(d.closed)
		end
	end
end

-- ===== a house =====
-- Built round its base centre, facing the middle (front door and windows front, ladder on one side). Every piece is
-- welded to the floor slab under it and the one over it, the bottom storey to an anchored stone footing; all but
-- the footing are unanchored, so while the house stands it is one anchored assembly (no physics cost), and when
-- the ground-floor walls are gone the rest falls for real.
type House = {
	model: Model,
	centre: Vector3,
	ground: { BasePart }, -- ground-floor walls, in the order they burn (the lean side first)
	pieces: { BasePart }, -- everything above the ground-floor walls
	lean: Vector3,
	fireAt: number,
	step: number,
	next: number,
	state: string, -- "standing" | "burning" | "collapsed"
	fire: BasePart?,
	height: number, -- top of the roof slab above the ground
	ladder: Vector3, -- foot of the ladder
	front: number, -- how far up the fire has climbed (index into pieces, which are listed bottom to top)
	fires: number,
}

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function unweld(p: BasePart)
	for _, w in ipairs(p:GetJoints()) do
		if w:IsA("WeldConstraint") then
			w:Destroy()
		end
	end
	-- welds held by other parts that point at this one
	for _, w in ipairs(p:GetChildren()) do
		if w:IsA("WeldConstraint") then
			w:Destroy()
		end
	end
end

local function buildHouse(parent: Instance, base: CFrame, storeys: number, rng: Random): House
	local m = Instance.new("Model")
	m.Name = "House"
	m.Parent = parent
	local half = HOUSE_W / 2
	local stucco = STUCCO[rng:NextInteger(1, #STUCCO)]
	local ladderX = if rng:NextNumber() < 0.5 then -1 else 1
	local wallH = STOREY_H - 1
	local footing = part(
		m,
		"Footing",
		Vector3.new(HOUSE_W + 1, 1, HOUSE_W + 1),
		base * CFrame.new(0, -0.45, 0),
		STONE_DARK,
		Enum.Material.Cobblestone
	)
	local below: BasePart = footing
	local ground: { BasePart } = {}
	local pieces: { BasePart } = {}
	for k = 1, storeys do
		local y0 = (k - 1) * STOREY_H
		local walls: { BasePart } = {}
		local wall = if k == 1 then POMPEII_RED else stucco
		local function add(p: BasePart)
			table.insert(walls, p)
		end
		-- front: two panels, a window (the door on the ground floor) and a header
		local panelW = (HOUSE_W - 5) / 2
		for _, x in ipairs({ -1, 1 }) do
			add(
				part(
					m,
					"Wall",
					Vector3.new(panelW, wallH, 1),
					base * CFrame.new(x * (2.5 + panelW / 2), y0 + wallH / 2, -(half - 0.5)),
					wall,
					Enum.Material.Plaster
				)
			)
		end
		if k > 1 then
			-- wooden shutters; a few windows have a lamp burning behind them
			local lit = rng:NextNumber() < 0.25
			add(
				part(
					m,
					"Window",
					Vector3.new(5, 2.4, 0.5),
					base * CFrame.new(0, y0 + 1.6, -(half - 0.5)),
					if lit then LAMP else SHUTTER,
					if lit then Enum.Material.Neon else Enum.Material.Wood
				)
			)
		end
		add(
			part(
				m,
				"Header",
				Vector3.new(5, 1.2, 1),
				base * CFrame.new(0, y0 + wallH - 0.6, -(half - 0.5)),
				TIMBER,
				Enum.Material.Wood
			)
		)
		-- back and sides
		add(
			part(
				m,
				"Wall",
				Vector3.new(HOUSE_W, wallH, 1),
				base * CFrame.new(0, y0 + wallH / 2, half - 0.5),
				wall,
				Enum.Material.Plaster
			)
		)
		for _, x in ipairs({ -1, 1 }) do
			add(
				part(
					m,
					"Wall",
					Vector3.new(1, wallH, HOUSE_W - 2),
					base * CFrame.new(x * (half - 0.5), y0 + wallH / 2, 0),
					wall,
					Enum.Material.Plaster
				)
			)
		end
		-- this storey's piece of ladder, outside one side wall
		add(truss(m, Vector3.new(2, STOREY_H, 2), base * CFrame.new(ladderX * (half + 1), y0 + STOREY_H / 2, 0)))
		-- the floor above (the roof on the top storey)
		local slab = part(
			m,
			"Floor",
			Vector3.new(HOUSE_W, 1, HOUSE_W),
			base * CFrame.new(0, y0 + STOREY_H - 0.5, 0),
			if k == storeys then ROOF else TIMBER,
			if k == storeys then Enum.Material.Slate else Enum.Material.WoodPlanks
		)
		for _, p in ipairs(walls) do
			weld(p, below)
			weld(p, slab)
		end
		if k == 1 then
			for _, p in ipairs(walls) do
				table.insert(ground, p)
			end
		else
			for _, p in ipairs(walls) do
				table.insert(pieces, p)
			end
		end
		table.insert(pieces, slab)
		below = slab
	end
	-- a low pitched roof of terracotta tiles, ridge running side to side
	local topY = storeys * STOREY_H
	-- the ladder carries on past the gable so climbers can step onto the roof
	local ladderTop = truss(m, Vector3.new(2, 4, 2), base * CFrame.new(ladderX * (half + 1), topY + 2, 0))
	weld(ladderTop, below)
	table.insert(pieces, ladderTop)
	for _, z in ipairs({ -1, 1 }) do
		local w = Instance.new("WedgePart")
		w.Name = "Roof"
		w.Anchored = true
		w.Size = Vector3.new(HOUSE_W, 3.5, HOUSE_W / 2 + 0.75)
		w.CFrame = base
			* CFrame.new(0, topY + 1.75, z * (HOUSE_W / 4 + 0.375))
			* CFrame.Angles(0, if z > 0 then math.pi else 0, 0)
		w.Color = if (storeys + z) % 2 == 0 then ROOF else ROOF_DARK
		w.Material = Enum.Material.Slate
		w.TopSurface = Enum.SurfaceType.Smooth
		w.BottomSurface = Enum.SurfaceType.Smooth
		w.Parent = m
		weld(w, below)
		table.insert(pieces, w)
	end
	-- everything but the footing becomes a physics part (still held up by its welds to the footing)
	for _, p in ipairs(ground) do
		p.Anchored = false
	end
	for _, p in ipairs(pieces) do
		p.Anchored = false
	end
	-- it will lean (and burn first) towards a random side
	local a = rng:NextNumber() * 2 * math.pi
	local lean = base:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
	local c = base.Position
	table.sort(ground, function(p, q)
		return (p.Position - c):Dot(lean) > (q.Position - c):Dot(lean)
	end)
	return {
		model = m,
		centre = c,
		ground = ground,
		pieces = pieces,
		lean = lean,
		fireAt = math.huge,
		step = 0.6,
		next = 0,
		state = "standing",
		fire = nil,
		height = storeys * STOREY_H,
		ladder = (base * CFrame.new(ladderX * (half + 1), 0, 0)).Position,
		front = 0,
		fires = 0,
	}
end

-- ===== the volcano: a craggy mountain of dark rock that rises out of the pit =====
-- It is built in layers, each a ring of rough boulders round a solid core. The outline is not a circle:
-- ridges and gullies run down it, the slope is gentle at the foot and steep near the top, and every
-- boulder has its own size, turn and shade. Each river of lava has a channel of flat rock cut for it
-- at every layer, so the lava always lies on top of the stone.
type Volcano = {
	parts: { BasePart },
	home: { CFrame },
	crater: BasePart,
	smoke: Smoke,
	fire: Fire,
	light: PointLight,
	riverAngles: { { number } }, -- riverAngles[river][layer]
	riverWidths: { number },
	ridges: { number }, -- phases of the outline's ridges
}

-- the round outline at a height (before ridges and gullies): wide and gentle at the foot, steep at the top
local function coneRadius(y: number, floorY: number): number
	local k = math.clamp((y - floorY) / (CONE_LAYERS * CONE_LAYER_H), 0, 1)
	return CONE_TOP_R + (CONE_BASE_R - CONE_TOP_R) * (1 - k) ^ 1.5
end

local function layerTop(k: number, floorY: number): number
	return floorY - 1 + k * CONE_LAYER_H
end

-- how far the mountain reaches at this angle on layer k (1 = the foot)
local function layerRadius(v: { ridges: { number } }, k: number, angle: number, floorY: number): number
	local r = coneRadius(layerTop(k - 1, floorY) + 1, floorY)
	local wobble = 0.09 * math.sin(3 * angle + v.ridges[1])
		+ 0.06 * math.sin(5 * angle + v.ridges[2] + k * 0.25)
		+ 0.04 * math.sin(9 * angle + v.ridges[3])
	-- the foot stays inside the pit; the ridges grow with height
	local room = math.min(1, (CONE_BASE_R + 3 - r) / (r * 0.19))
	return r * (1 + wobble * math.clamp(room, 0, 1))
end

-- where a river's channel ends on layer k, and how high its bed is
local function channelRadius(v: Volcano, river: number, k: number, floorY: number): number
	return layerRadius(v, k, v.riverAngles[river][k], floorY) + CHANNEL_OUT
end

local function buildVolcano(parent: Instance, floorY: number, rng: Random): Volcano
	local m = Instance.new("Model")
	m.Name = "Volcano"
	m.Parent = parent
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local parts: { BasePart } = {}
	local function add(p: BasePart): BasePart
		table.insert(parts, p)
		return p
	end
	local ridges = { rng:NextNumber() * 6.28, rng:NextNumber() * 6.28, rng:NextNumber() * 6.28 }
	local shape = { ridges = ridges }
	-- the rivers' paths are chosen first: each wanders a little on its way down
	local riverAngles: { { number } } = {}
	local riverWidths: { number } = {}
	for i = 1, RIVERS do
		local angle = (i + rng:NextNumber() * 0.5) / RIVERS * 2 * math.pi
		local path: { number } = {}
		for k = CONE_LAYERS, 1, -1 do
			path[k] = angle
			angle += (rng:NextNumber() - 0.5) * 5 / coneRadius(layerTop(k - 1, floorY), floorY)
		end
		riverAngles[i] = path
		riverWidths[i] = 4 + rng:NextNumber() * 3
	end
	for k = 1, CONE_LAYERS do
		local y0 = layerTop(k - 1, floorY)
		local base = coneRadius(y0 + 1, floorY)
		local high = k / CONE_LAYERS
		-- a solid core, so there are no holes between the boulders
		local core = add(
			part(
				m,
				"Core",
				Vector3.new(CONE_LAYER_H, base * 1.6, base * 1.6),
				CFrame.new(0, y0 + CONE_LAYER_H / 2, 0) * upright,
				ROCK_DARK,
				Enum.Material.Basalt,
				Enum.PartType.Cylinder
			)
		)
		core.CastShadow = false
		-- the ring of boulders
		local count = math.max(9, math.floor(2 * math.pi * base / 15))
		local turn = rng:NextNumber()
		for i = 1, count do
			local a = (i + turn + (rng:NextNumber() - 0.5) * 0.3) / count * 2 * math.pi
			local reach = layerRadius(shape, k, a, floorY) + (rng:NextNumber() - 0.5) * 2.4
			local depth = math.clamp(base * 0.5, 12, 30)
			local wide = 2 * math.pi * base / count * (1.15 + rng:NextNumber() * 0.35)
			local tall = CONE_LAYER_H + 1 + rng:NextNumber() * 1.6
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local at = out * (reach - depth / 2) + Vector3.new(0, y0 - 1 + tall / 2, 0)
			local shade = ROCKS[rng:NextInteger(1, #ROCKS)]:Lerp(ROCK_HOT, high * high * 0.35)
			local rock = add(
				part(
					m,
					"Rock",
					Vector3.new(wide, tall, depth),
					CFrame.lookAt(at, at + out) * CFrame.Angles(0, (rng:NextNumber() - 0.5) * 0.4, 0),
					shade,
					if rng:NextNumber() < 0.7 then Enum.Material.Basalt else Enum.Material.Slate
				)
			)
			rock.CastShadow = k % 2 == 0
			-- now and then a loose boulder sits on the ledge in front
			if k < CONE_LAYERS - 1 and rng:NextNumber() < 0.16 then
				local size = 3 + rng:NextNumber() * 4
				local spot = out * (reach + 1 + rng:NextNumber() * 3) + Vector3.new(0, y0 + size * 0.3, 0)
				add(
					part(
						m,
						"Boulder",
						Vector3.new(size, size * 0.8, size * 1.1),
						CFrame.new(spot)
							* CFrame.Angles(rng:NextNumber() * 0.6, rng:NextNumber() * 6.28, rng:NextNumber() * 0.6),
						ROCKS[rng:NextInteger(1, #ROCKS)],
						Enum.Material.Basalt
					)
				)
			end
		end
		-- a flat bed of rock for each river on this layer, standing just proud of the boulders round it
		for i = 1, RIVERS do
			local a = riverAngles[i][k]
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local reach = layerRadius(shape, k, a, floorY) + CHANNEL_OUT
			local depth = math.clamp(base * 0.5, 12, 30)
			local tall = CONE_LAYER_H + 1 + CHANNEL_UP
			local at = out * (reach - depth / 2) + Vector3.new(0, y0 - 1 + tall / 2, 0)
			add(
				part(
					m,
					"Channel",
					Vector3.new(riverWidths[i] * 1.5 ^ (1 - high) + 5, tall, depth),
					CFrame.lookAt(at, at + out),
					ROCK_DARK,
					Enum.Material.Basalt
				)
			)
		end
	end
	local top = layerTop(CONE_LAYERS, floorY)
	-- the crater: a jagged rim (lower where a river breaks through) with glowing lava inside
	local rimCount = 14
	for i = 1, rimCount do
		local a = i / rimCount * 2 * math.pi
		local breached = false
		for r = 1, RIVERS do
			local d = math.abs((a - riverAngles[r][CONE_LAYERS] + math.pi) % (2 * math.pi) - math.pi)
			if d < 0.28 then
				breached = true
			end
		end
		local h = if breached then 2.4 else 5 + rng:NextNumber() * 6
		local at =
			Vector3.new(math.cos(a) * (CONE_TOP_R - 5), top + CHANNEL_UP + h / 2 - 0.5, math.sin(a) * (CONE_TOP_R - 5))
		add(
			part(
				m,
				"CraterRim",
				Vector3.new(2 * math.pi * (CONE_TOP_R - 5) / rimCount + 2.5, h, 7 + rng:NextNumber() * 3),
				CFrame.lookAt(at, Vector3.new(0, at.Y, 0)) * CFrame.Angles(0, (rng:NextNumber() - 0.5) * 0.5, 0),
				ROCKS[rng:NextInteger(1, #ROCKS)]:Lerp(ROCK_HOT, 0.35),
				Enum.Material.Basalt
			)
		)
	end
	local crater = add(
		part(
			m,
			"CraterLava",
			Vector3.new(1.2, (CONE_TOP_R - 4) * 2, (CONE_TOP_R - 4) * 2),
			CFrame.new(0, top + CHANNEL_UP + 0.3, 0) * upright,
			LAVA,
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
	)
	crater.CanCollide = false
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(60, 54, 50)
	smoke.Opacity = 0.15
	smoke.Size = 20
	smoke.RiseVelocity = 12
	smoke.Parent = crater
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 20
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(255, 220, 60)
	fire.Parent = crater
	local light = Instance.new("PointLight")
	light.Color = LAVA
	light.Range = 60
	light.Brightness = 1
	light.Parent = crater
	local home = table.create(#parts)
	for i, p in ipairs(parts) do
		home[i] = p.CFrame
	end
	return {
		parts = parts,
		home = home,
		crater = crater,
		smoke = smoke,
		fire = fire,
		light = light,
		riverAngles = riverAngles,
		riverWidths = riverWidths,
		ridges = ridges,
	}
end

-- amount 0 = sunk under the pit, 1 = fully risen
local function placeVolcano(v: Volcano, amount: number)
	local drop = (1 - amount) * (CONE_LAYERS * CONE_LAYER_H + 12)
	local cfs = table.create(#v.parts)
	for i, cf in ipairs(v.home) do
		cfs[i] = cf - Vector3.new(0, drop, 0)
	end
	workspace:BulkMoveTo(v.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

local function moveVolcano(v: Volcano, up: boolean, seconds: number, each: ((amount: number) -> ())?)
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = t * t * (3 - 2 * t)
		-- it shudders on the way up
		placeVolcano(v, (if up then e else 1 - e) + (if up and t < 1 then (math.random() - 0.5) * 0.004 else 0))
		if each then
			each(if up then e else 1 - e)
		end
		if t >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

function BurningVillage.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("BurningVillage")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BurningVillage"
	folder.Parent = arenas
	local fx = Instance.new("Folder")
	fx.Name = "Effects"
	fx.Parent = folder

	-- ===== build =====
	local rng = Random.new(os.time())
	local volcano = buildVolcano(folder, floorY, rng)
	placeVolcano(volcano, 0)
	local spots: { Vector3 } = {}
	local houses: { House } = {}
	-- the blocks of houses are turned so that a gap between two blocks faces the Emperor's Box
	local lobby = workspace:FindFirstChild("Lobby")
	local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
	local firstDeg = 18
	if viewer and viewer:IsA("BasePart") then
		firstDeg = math.deg(math.atan2(viewer.Position.Z, viewer.Position.X)) + 180 / CLUSTERS
	end
	for c = 0, CLUSTERS - 1 do
		-- a block of four houses (2 x 2) with narrow alleys between them
		local a = math.rad(firstDeg + c * 360 / CLUSTERS)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local side = Vector3.new(-out.Z, 0, out.X)
		local centre = out * CLUSTER_R + Vector3.new(0, floorY, 0)
		-- the two houses side by side in a row are the same height, so a plank bridge can join their roofs
		local rowStoreys = {
			[-0.5] = rng:NextInteger(MIN_STOREYS, MAX_STOREYS),
			[0.5] = rng:NextInteger(MIN_STOREYS, MAX_STOREYS),
		}
		for _, ox in ipairs({ -0.5, 0.5 }) do
			for _, oy in ipairs({ -0.5, 0.5 }) do
				local pos = centre + side * (ox * CLUSTER_PITCH) + out * (oy * CLUSTER_PITCH)
				local h = buildHouse(folder, CFrame.lookAt(pos, pos - out), rowStoreys[oy], rng)
				h.fireAt = FIRST_FIRE + rng:NextNumber() * (LAST_FIRE - FIRST_FIRE)
				h.step = WALL_STEP_MIN + rng:NextNumber() * (WALL_STEP_MAX - WALL_STEP_MIN)
				table.insert(houses, h)
			end
		end
		table.insert(spots, centre + Vector3.new(0, 3.5, 0)) -- where the alleys cross
		table.insert(spots, centre - out * (CLUSTER_PITCH + 3) + Vector3.new(0, 3.5, 0))
		local between = math.rad(firstDeg - 180 / CLUSTERS + c * 360 / CLUSTERS)
		table.insert(spots, Vector3.new(math.cos(between) * CLUSTER_R, floorY + 3.5, math.sin(between) * CLUSTER_R))
	end

	-- ===== bridges between the roofs =====
	-- A short plank bridge joins the two roofs in every row of a block, and a long rope bridge crosses the
	-- street from one block to the next (every other street). A bridge burns away, plank by plank, as
	-- soon as a house at either end catches fire.
	type Bridge = { planks: { BasePart }, a: House, b: House, state: string }
	local bridges: { Bridge } = {}
	local function buildBridge(a: House, b: House, zOffset: number, lift: number)
		local flat = Vector3.new(b.centre.X - a.centre.X, 0, b.centre.Z - a.centre.Z)
		local dir = flat.Unit
		local function roofPoint(h: House, toward: Vector3): Vector3
			local inward = -Vector3.new(h.centre.X, 0, h.centre.Z).Unit -- the front of every house faces the middle
			return h.centre + toward * (HOUSE_W / 2 - 1.2) + inward * zOffset + Vector3.new(0, h.height + lift, 0)
		end
		local from, to = roofPoint(a, dir), roofPoint(b, -dir)
		local length = (to - from).Magnitude
		local count = math.max(1, math.ceil(length / 6))
		local sag = if count > 1 then length * 0.04 else 0
		local planks: { BasePart } = {}
		local function point(k: number): Vector3
			return from:Lerp(to, k) - Vector3.new(0, sag * 4 * k * (1 - k), 0)
		end
		for i = 1, count do
			local p0, p1 = point((i - 1) / count), point(i / count)
			local mid = (p0 + p1) / 2
			local seg = (p1 - p0).Magnitude
			local cf = CFrame.lookAt(mid, p1)
			local plank =
				part(folder, "BridgePlank", Vector3.new(4.5, 0.5, seg + 0.3), cf, TIMBER, Enum.Material.WoodPlanks)
			table.insert(planks, plank)
			for _, x in ipairs({ -1, 1 }) do
				local rope = part(
					plank,
					"Rope",
					Vector3.new(0.25, 0.25, seg + 0.3),
					cf * CFrame.new(x * 2.2, 2.6, 0),
					ROPE,
					Enum.Material.Fabric
				)
				rope.CanCollide = false
				rope.CanQuery = false
				weld(rope, plank)
				rope.Anchored = false
				if i % 2 == 1 then
					local post = part(
						plank,
						"Post",
						Vector3.new(0.3, 2.6, 0.3),
						cf * CFrame.new(x * 2.2, 1.3, 0),
						TIMBER,
						Enum.Material.Wood
					)
					post.CanCollide = false
					post.CanQuery = false
					weld(post, plank)
					post.Anchored = false
				end
			end
		end
		table.insert(bridges, { planks = planks, a = a, b = b, state = "up" })
	end
	for c = 0, CLUSTERS - 1 do
		local first = c * 4 -- this block's houses: +1 inner left, +2 outer left, +3 inner right, +4 outer right
		buildBridge(houses[first + 1], houses[first + 3], 5.5, 1.5)
		buildBridge(houses[first + 2], houses[first + 4], 5.5, 1.5)
		if c % 2 == 0 then
			local nextFirst = ((c + 1) % CLUSTERS) * 4
			buildBridge(houses[first + 4], houses[nextFirst + 2], 4, 2.2)
		end
	end
	-- a bridge with a burning house at one end burns through from that end and drops
	local function burnBridge(br: Bridge)
		br.state = "burning"
		local fromB = br.a.state == "standing"
		local n = #br.planks
		for i = 1, n do
			local plank = br.planks[if fromB then n - i + 1 else i]
			task.delay(1 + i * (if n > 3 then 0.35 else 0.8), function()
				if not plank.Parent then
					return
				end
				plank.Color = CHARRED
				for _, child in ipairs(plank:GetChildren()) do
					if child:IsA("BasePart") then
						child.Color = CHARRED
					end
				end
				local flame = Instance.new("Fire")
				flame.Size = 6
				flame.Heat = 8
				flame.Parent = plank
				plank.Anchored = false
				plank.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 3
				Debris:AddItem(plank, 6)
			end)
		end
	end

	-- the lava that floods the arena (the map's own lava is not touched)
	local lava = part(
		folder,
		"RisingLava",
		Vector3.new(0.2, LAVA_R * 2, LAVA_R * 2),
		CFrame.new(0, floorY - 1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		LAVA,
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	lava.CanCollide = false
	lava.CanQuery = false
	lava.Transparency = 1
	local lavaLevel = floorY - 2
	-- the pit fills to the brim round the foot of the mountain as it comes up
	local pitLava = part(
		folder,
		"PitLava",
		Vector3.new(0.2, PIT_R * 2, PIT_R * 2),
		CFrame.new(0, PIT_LAVA_Y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		LAVA,
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	pitLava.CanCollide = false
	pitLava.CanQuery = false
	pitLava.Transparency = 1
	local function setPitLava(amount: number)
		local top = PIT_LAVA_Y + (floorY - 0.7 - PIT_LAVA_Y) * amount
		local h = math.max(0.2, top - PIT_LAVA_Y)
		pitLava.Transparency = if amount > 0.01 then 0 else 1
		pitLava.Size = Vector3.new(h, PIT_R * 2, PIT_R * 2)
		pitLava.CFrame = CFrame.new(0, PIT_LAVA_Y + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end

	local function setLava(level: number)
		lavaLevel = level
		local h = math.max(0.2, level - (floorY - 1.1))
		lava.Transparency = if level > floorY - 1 then 0 else 1
		lava.Size = Vector3.new(h, LAVA_R * 2, LAVA_R * 2)
		lava.CFrame = CFrame.new(0, floorY - 1.1 + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end

	-- ===== fire =====
	local function embers(pos: Vector3, big: boolean?)
		local holder = part(fx, "Embers", Vector3.one, CFrame.new(pos), LAVA, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(Color3.fromRGB(255, 160, 40), Color3.fromRGB(120, 30, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(if big then 2.2 else 0.7, 0.1)
		e.Speed = NumberRange.new(if big then 18 else 6, if big then 40 else 14)
		e.Lifetime = NumberRange.new(0.8, 1.5)
		e.SpreadAngle = Vector2.new(if big then 180 else 70, if big then 180 else 70)
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0
		e.Parent = holder
		e:Emit(if big then 45 else 18)
		Debris:AddItem(holder, 2)
	end

	local function igniteHouse(h: House)
		if h.state ~= "standing" then
			return
		end
		h.state = "burning"
		local holder = part(
			fx,
			"FireAt",
			Vector3.new(2, 2, 2),
			CFrame.new(h.centre + Vector3.new(0, 2, 0)),
			LAVA,
			Enum.Material.SmoothPlastic
		)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local f = Instance.new("Fire")
		f.Size = 18
		f.Heat = 25
		f.Color = Color3.fromRGB(255, 120, 30)
		f.SecondaryColor = Color3.fromRGB(255, 220, 60)
		f.Parent = holder
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(55, 50, 46)
		smoke.Opacity = 0.4
		smoke.RiseVelocity = 12
		smoke.Size = 9
		smoke.Parent = holder
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 130, 40)
		glow.Range = 45
		glow.Brightness = 2.5
		glow.Parent = holder
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 190, 70), Color3.fromRGB(255, 70, 20))
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new(0.9, 0.1)
		sparks.Lifetime = NumberRange.new(2, 4)
		sparks.Speed = NumberRange.new(10, 22)
		sparks.Acceleration = Vector3.new(0, 6, 0)
		sparks.SpreadAngle = Vector2.new(35, 35)
		sparks.EmissionDirection = Enum.NormalId.Top
		sparks.Rate = 30
		sparks.Parent = holder
		h.fire = holder
		for _, p in ipairs(h.ground) do
			p.Color = p.Color:Lerp(CHARRED, 0.6)
		end
	end

	local function breakOff(p: BasePart, from: Vector3, speed: number)
		unweld(p)
		p.Color = CHARRED
		local out = Vector3.new(p.Position.X - from.X, 0, p.Position.Z - from.Z)
		out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
		p.AssemblyLinearVelocity += out * speed + Vector3.new(
			math.random() * 4 - 2,
			math.random() * 3,
			math.random() * 4 - 2
		)
		p.AssemblyAngularVelocity += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 4
	end

	-- the fire climbs a burning house storey by storey: what it has passed is blackened, the shutters burn
	-- through and glow, and flames and smoke hang on the walls (they stay on the pieces when the house falls)
	local function climbFire(h: House, dt: number)
		local to = math.min(#h.pieces, h.front + CLIMB_RATE * dt)
		for i = math.floor(h.front) + 1, math.floor(to) do
			local p = h.pieces[i]
			if p and p.Parent then
				if p.Name == "Window" then
					p.Color = Color3.fromRGB(255, 140, 40)
					p.Material = Enum.Material.Neon
				else
					p.Color = p.Color:Lerp(CHARRED, 0.45 + math.random() * 0.4)
				end
				if h.fires < HOUSE_FIRES and (p.Name == "Window" or p.Name == "Wall") and i % 5 == 0 then
					h.fires += 1
					local f = Instance.new("Fire")
					f.Size = 7 + math.random() * 6
					f.Heat = 14
					f.Color = Color3.fromRGB(255, 120, 30)
					f.SecondaryColor = Color3.fromRGB(255, 220, 60)
					f.Parent = p
					if h.fires % 3 == 0 then
						local smoke = Instance.new("Smoke")
						smoke.Color = Color3.fromRGB(45, 40, 38)
						smoke.Opacity = 0.35
						smoke.RiseVelocity = 14
						smoke.Size = 6
						smoke.Parent = p
					end
				end
			end
		end
		h.front = to
		-- the fire at the foot of the house follows the flames up
		local holder = h.fire
		if holder then
			local k = if #h.pieces > 0 then h.front / #h.pieces else 1
			holder.CFrame = CFrame.new(h.centre + Vector3.new(0, 2 + h.height * 0.5 * k, 0))
		end
	end

	local roundTime = 0 -- seconds since the eruption began
	local function collapse(h: House)
		h.state = "collapsed"
		-- the fire jumps to the houses next door
		for _, other in ipairs(houses) do
			if other.state == "standing" and (other.centre - h.centre).Magnitude <= SPREAD_RANGE then
				other.fireAt =
					math.min(other.fireAt, roundTime + SPREAD_MIN + math.random() * (SPREAD_MAX - SPREAD_MIN))
			end
		end
		-- the house above is free: tip it over towards its lean side
		local base = nil
		for _, p in ipairs(h.pieces) do
			if p.Name == "Floor" and p.Parent then
				base = p
				break
			end
		end
		if base then
			local axis = Vector3.yAxis:Cross(h.lean)
			base.AssemblyAngularVelocity = axis * TOPPLE_SPIN
			base.AssemblyLinearVelocity = h.lean * 4
		end
		embers(h.centre + Vector3.new(0, 4, 0))
		-- and it breaks apart as it falls
		task.spawn(function()
			local stop = os.clock() + BREAKUP_TIME
			local list = table.clone(h.pieces)
			while os.clock() < stop and #list > 0 do
				for _ = 1, 2 do
					if #list == 0 then
						break
					end
					local p = table.remove(list, math.random(1, #list))
					if p.Parent then
						breakOff(p, h.centre, 3)
						if math.random() < 0.15 then
							embers(p.Position)
						end
					end
				end
				task.wait(BREAKUP_STEP)
			end
		end)
		task.delay(6, function()
			if h.fire then
				h.fire:Destroy()
				h.fire = nil
			end
		end)
		Debris:AddItem(h.model, WRECK_LIFE)
	end

	-- one ground-floor wall burns away (the lean side first) while the fire blackens the storeys above;
	-- when the ground floor is gone the house comes down
	local function burnWall(h: House)
		local p = table.remove(h.ground, 1)
		if p then
			breakOff(p, h.centre, 6)
			embers(p.Position)
		end
		if #h.ground == 0 then
			collapse(h)
		end
	end

	-- ===== lava cascading down the mountain =====
	-- A river is a chain of pieces that follow the steps of the cone: a sheet of lava falling down the face
	-- of a step, then a pool spreading across the step below, then the next fall, wandering a little to one
	-- side or the other as it goes and getting wider on the way down. The pieces appear one after another
	-- (each fall pours down, each pool spreads out) from the crater to the pit, and bright surges keep
	-- running down the chain: dropping down the falls, sliding across the pools.
	type Segment = {
		part: BasePart,
		fall: boolean, -- a fall down a step face (else a pool on a step)
		at: CFrame, -- where the lava enters this piece: -Z is the way it flows, Y is up
		length: number,
		width: number,
		start: number, -- seconds after the river starts
		time: number,
		done: boolean,
	}
	type River = {
		segments: { Segment },
		pulses: { BasePart },
		head: BasePart,
		total: number, -- seconds for the lava to reach the pit
		delay: number,
		phase: number,
	}
	local rivers: { River } = {}
	local function buildRivers()
		for i = 1, RIVERS do
			local width = volcano.riverWidths[i]
			local segments: { Segment } = {}
			local clock = 0
			local function add(fall: boolean, at: CFrame, length: number, seconds: number)
				local p = part(
					fx,
					if fall then "LavaFall" else "LavaPool",
					Vector3.new(width, 0.2, 0.2),
					at,
					if #segments % 2 == 0 then LAVA else LAVA_BRIGHT,
					Enum.Material.Neon
				)
				p.CanCollide = false
				p.CanQuery = false
				p.CastShadow = false
				p.Transparency = 1
				table.insert(segments, {
					part = p,
					fall = fall,
					at = at,
					length = length,
					width = width,
					start = clock,
					time = seconds,
					done = false,
				})
				clock += seconds
			end
			-- out of the crater across the top step, then down: a fall and a pool for every step
			local rIn = CONE_TOP_R - 7
			for k = CONE_LAYERS, 1, -1 do
				local angle = volcano.riverAngles[i][k]
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local r = channelRadius(volcano, i, k, floorY)
				local top = layerTop(k, floorY) + CHANNEL_UP
				local from = out * rIn + Vector3.new(0, top + 0.3, 0)
				add(false, CFrame.lookAt(from, from + out), r - rIn + 0.9, 0.5 + math.random() * 0.25)
				-- over the edge and down the face of this layer (the last one drops into the pit)
				local drop = if k > 1 then CONE_LAYER_H else top - (floorY - 0.7)
				local lip = out * (r + 0.45) + Vector3.new(0, top + 0.3, 0)
				add(true, CFrame.lookAt(lip, lip - Vector3.yAxis, out), drop + 0.3, 0.28 + math.random() * 0.12)
				rIn = r - 3
				width = math.min(13, width * (1.02 + math.random() * 0.1))
			end
			local head = part(fx, "RiverHead", Vector3.one, segments[1].at, LAVA, Enum.Material.SmoothPlastic)
			head.Transparency = 1
			head.CanCollide = false
			head.CanQuery = false
			local fire = Instance.new("Fire")
			fire.Size = 12
			fire.Heat = 6
			fire.Color = Color3.fromRGB(255, 120, 30)
			fire.SecondaryColor = Color3.fromRGB(255, 220, 60)
			fire.Enabled = false
			fire.Parent = head
			local smoke = Instance.new("Smoke")
			smoke.Color = Color3.fromRGB(60, 52, 48)
			smoke.Opacity = 0.25
			smoke.Size = 8
			smoke.RiseVelocity = 8
			smoke.Enabled = false
			smoke.Parent = head
			local light = Instance.new("PointLight")
			light.Color = LAVA
			light.Range = 36
			light.Brightness = 2
			light.Enabled = false
			light.Parent = head
			local pulses: { BasePart } = {}
			for _ = 1, RIVER_PULSES do
				local pulse = part(fx, "LavaSurge", Vector3.one, segments[1].at, LAVA_HOT, Enum.Material.Neon)
				pulse.CanCollide = false
				pulse.CanQuery = false
				pulse.CastShadow = false
				pulse.Transparency = 1
				table.insert(pulses, pulse)
			end
			table.insert(rivers, {
				segments = segments,
				pulses = pulses,
				head = head,
				total = clock,
				delay = math.random() * 4,
				phase = math.random(),
			})
		end
	end

	-- one piece, `amount` (0 to 1) of the way poured or spread from where the lava enters it
	local function placeSegment(seg: Segment, amount: number)
		local len = math.max(0.2, seg.length * amount)
		seg.part.Transparency = 0
		if seg.fall then
			seg.part.Size = Vector3.new(seg.width * 0.92, 0.7, len)
		else
			seg.part.Size = Vector3.new(seg.width, 0.6, len)
		end
		seg.part.CFrame = seg.at * CFrame.new(0, 0, -len / 2)
	end

	local function stepRivers(t: number)
		for _, r in ipairs(rivers) do
			local local_t = (t - r.delay) * r.total / RIVER_TIME -- the whole run takes RIVER_TIME seconds
			if local_t <= 0 then
				continue
			end
			local front: Segment? = nil
			local frontAmount = 1
			for _, seg in ipairs(r.segments) do
				if seg.done then
					front = seg
					continue
				end
				local amount = (local_t - seg.start) / seg.time
				if amount <= 0 then
					break
				end
				amount = math.min(1, amount)
				placeSegment(seg, if seg.fall then amount * amount else 1 - (1 - amount) * (1 - amount))
				front, frontAmount = seg, amount
				if amount >= 1 then
					seg.done = true
					if seg.fall then
						-- the fall hits the step below (or the pit) and spatters
						embers((seg.at * CFrame.new(0, 0, -seg.length)).Position)
					end
				end
			end
			if front then
				r.head.CFrame = front.at * CFrame.new(0, 0, -front.length * frontAmount) + Vector3.new(0, 1, 0)
				for _, child in ipairs(r.head:GetChildren()) do
					if child:IsA("Fire") or child:IsA("Smoke") or child:IsA("PointLight") then
						(child :: any).Enabled = true
					end
				end
			end
			-- surges: each one runs down the chain again and again, only over the part that is already flowing
			for i, pulse in ipairs(r.pulses) do
				local u = ((t * 0.11 + r.phase + i / RIVER_PULSES) % 1) * r.total
				local shown = false
				if u < local_t - 0.2 then
					for _, seg in ipairs(r.segments) do
						if u >= seg.start and u < seg.start + seg.time then
							local k = (u - seg.start) / seg.time
							local along = seg.length * (if seg.fall then k * k else k)
							if seg.fall then
								pulse.Size = Vector3.new(seg.width * 0.55, 1.1, 2.6)
							else
								pulse.Size = Vector3.new(seg.width * 0.6, 0.9, 2.2)
							end
							pulse.CFrame = seg.at * CFrame.new(0, 0, -along)
							pulse.Transparency = 0.1
							shown = true
							break
						end
					end
				end
				if not shown then
					pulse.Transparency = 1
				end
			end
		end
	end

	-- ===== lava bombs =====
	type Bomb = { ball: BasePart, from: Vector3, to: Vector3, t0: number, time: number, arc: number }
	local bombs: { Bomb } = {}
	local erupting = false
	local news, newsUntil = "", 0
	local craterTop = Vector3.new(0, floorY - 1 + CONE_LAYERS * CONE_LAYER_H + CHANNEL_UP + 4, 0)

	local function launchBomb()
		local target: Vector3? = nil
		local roll = math.random()
		if roll < 0.5 then
			local standing: { House } = {}
			for _, h in ipairs(houses) do
				if h.state == "standing" then
					table.insert(standing, h)
				end
			end
			if #standing > 0 then
				local h = standing[math.random(1, #standing)]
				target = h.centre + Vector3.new(math.random(-5, 5), h.height, math.random(-5, 5))
			end
		elseif roll < 0.8 then
			local alive = ctx.GetAlive()
			if #alive > 0 then
				local root = ctx.GetRoot(alive[math.random(1, #alive)])
				if root then
					target = root.Position + Vector3.new(math.random(-9, 9), -2, math.random(-9, 9))
				end
			end
		end
		if not target then
			local a = math.random() * 2 * math.pi
			local r = 125 + math.random() * 85
			target = Vector3.new(math.cos(a) * r, math.max(floorY, lavaLevel), math.sin(a) * r)
		end
		local ball = part(
			fx,
			"LavaBomb",
			Vector3.one * BOMB_SIZE,
			CFrame.new(craterTop),
			LAVA,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		ball.CanCollide = false
		ball.CanQuery = false
		ball.CastShadow = false
		local fire = Instance.new("Fire")
		fire.Size = 9
		fire.Heat = 0
		fire.Color = Color3.fromRGB(255, 120, 30)
		fire.SecondaryColor = Color3.fromRGB(255, 220, 60)
		fire.Parent = ball
		local tail = Instance.new("Smoke")
		tail.Color = Color3.fromRGB(50, 44, 40)
		tail.Opacity = 0.35
		tail.Size = 3
		tail.RiseVelocity = 2
		tail.Parent = ball
		local light = Instance.new("PointLight")
		light.Color = LAVA
		light.Range = 24
		light.Parent = ball
		local flat = Vector3.new(target.X, 0, target.Z).Magnitude
		table.insert(bombs, {
			ball = ball,
			from = craterTop,
			to = target :: Vector3,
			t0 = os.clock(),
			time = BOMB_TIME_MIN + (BOMB_TIME_MAX - BOMB_TIME_MIN) * math.clamp(flat / 215, 0, 1),
			arc = BOMB_ARC + math.random() * 25,
		})
		-- the crater coughs
		embers(craterTop + Vector3.new(0, 2, 0), true)
	end

	local function landBomb(b: Bomb)
		local at = b.to
		local e = Instance.new("Explosion")
		e.Position = at
		e.BlastRadius = BOMB_FIRE_R
		e.BlastPressure = 0
		e.DestroyJointRadiusPercent = 0
		e.ExplosionType = Enum.ExplosionType.NoCraters
		e.Parent = fx
		embers(at, true)
		local thud = part(fx, "BombSound", Vector3.one, CFrame.new(at), LAVA, Enum.Material.SmoothPlastic)
		thud.Transparency = 1
		thud.CanCollide = false
		thud.CanQuery = false
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://3149249837"
		sound.Volume = 1.2
		sound.PlaybackSpeed = 0.8 + math.random() * 0.3
		sound.RollOffMaxDistance = 400
		sound.Parent = thud
		sound:Play()
		Debris:AddItem(thud, 3)
		-- it sets fire to any house it lands on or beside
		for _, h in ipairs(houses) do
			local d = Vector3.new(h.centre.X - at.X, 0, h.centre.Z - at.Z).Magnitude
			if h.state == "standing" and d <= HOUSE_W / 2 + BOMB_FIRE_R * 0.5 then
				igniteHouse(h)
				h.next = roundTime + SMOULDER
			end
		end
		-- and anyone it lands on is out
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and (root.Position - at).Magnitude <= BOMB_KILL_R then
				news = player.Name .. " was hit by a lava bomb!"
				newsUntil = os.clock() + 2.5
				ctx.Eliminate(player)
			end
		end
	end

	local eruptedAt: number? = nil
	local bombStep = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if eruptedAt then
			stepRivers(now - eruptedAt)
		end
		for i = #bombs, 1, -1 do
			local b = bombs[i]
			local k = (now - b.t0) / b.time
			if k >= 1 then
				table.remove(bombs, i)
				b.ball:Destroy()
				if erupting then
					landBomb(b)
				end
			else
				local pos = b.from:Lerp(b.to, k) + Vector3.new(0, 4 * b.arc * k * (1 - k), 0)
				b.ball.CFrame = CFrame.new(pos)
			end
		end
	end)

	-- ===== players: in the streets =====
	local players = ctx.Players :: { Player }
	for i = #spots, 2, -1 do
		local j = math.random(1, i)
		spots[i], spots[j] = spots[j], spots[i]
	end
	for i, player in ipairs(players) do
		local p = spots[(i - 1) % #spots + 1]
		ctx.Teleport(player, CFrame.lookAt(p, Vector3.new(0, p.Y, 0)))
	end

	-- Studio test players run for the ladder of the nearest house that is still standing and not on fire,
	-- climb it and wait on the roof; when their house catches fire they pick another
	TestBots.setGoal(function(_bot: any, pos: Vector3): Vector3?
		local best: House? = nil
		local bestD = math.huge
		for _, h in ipairs(houses) do
			if h.state == "standing" then
				local d = (h.ladder - pos).Magnitude
				if d < bestD then
					best, bestD = h, d
				end
			end
		end
		if not best then
			return nil
		end
		local onRoof = pos.Y > best.centre.Y + best.height + 1
			and math.abs(pos.X - best.centre.X) < HOUSE_W / 2 + 3
			and math.abs(pos.Z - best.centre.Z) < HOUSE_W / 2 + 3
		return if onRoof then best.centre + Vector3.new(0, best.height + 3, 0) else best.ladder
	end)

	-- ===== the round =====
	local doors = doorInfos()
	local pitOpened = false
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("The village sleeps... " .. i)
			task.wait(1)
		end
		-- the ground splits and the mountain comes up out of the pit: time to start climbing
		ctx.SetStatus("The ground is splitting open!")
		pitOpened = true
		setPitOpen(true)
		moveTrapDoors(doors, true, DOOR_TIME)
		ctx.SetStatus("A volcano is rising! Climb the houses!")
		moveVolcano(volcano, true, RISE_TIME, setPitLava)
		-- the eruption
		erupting = true
		volcano.smoke.Opacity = 0.5
		volcano.smoke.Size = 45
		volcano.smoke.RiseVelocity = 30
		volcano.fire.Size = 30
		volcano.light.Brightness = 4
		embers(craterTop, true)
		local t0 = os.clock()
		local nextBomb = 1.5
		buildRivers()
		eruptedAt = t0
		while true do
			local t = os.clock() - t0
			roundTime = t
			-- the lava floods the arena and never stops rising: the last one alive wins
			if t >= FLOOD_START then
				setLava(floorY - 1 + (LAVA_TOP + 1) * (t - FLOOD_START) / (ROUND_LIMIT - FLOOD_START))
			end
			-- lava bombs: more and more of them
			if t >= nextBomb then
				local k = math.clamp(t / ROUND_LIMIT, 0, 1)
				nextBomb = t
					+ (BOMB_EVERY_START + (BOMB_EVERY_END - BOMB_EVERY_START) * k) * (0.7 + math.random() * 0.6)
				launchBomb()
			end
			for _, br in ipairs(bridges) do
				if br.state == "up" and (br.a.state ~= "standing" or br.b.state ~= "standing") then
					burnBridge(br)
				end
			end
			-- burning houses
			for _, h in ipairs(houses) do
				if h.state == "standing" and t >= h.fireAt then
					igniteHouse(h)
					h.next = t + SMOULDER
				elseif h.state == "burning" then
					climbFire(h, CHECK)
					if t >= h.next then
						burnWall(h)
						h.next = t + h.step
					end
				end
			end
			-- the lava, and the mountain itself: its rock is burning hot once it erupts
			local left = 0
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				local out = false
				if root then
					local p = root.Position
					local r = Vector3.new(p.X, 0, p.Z).Magnitude
					if p.Y < lavaLevel + LAVA_KILL then
						news = player.Name .. " fell into the lava!"
						out = true
					elseif
						r < math.min(112, coneRadius(p.Y - 5, floorY) * 1.19 + 3)
						and p.Y < floorY + CONE_LAYERS * CONE_LAYER_H + 14
					then
						news = player.Name .. " touched the volcano!"
						out = true
					end
					if out then
						embers(p)
						newsUntil = os.clock() + 2
						ctx.Eliminate(player)
					end
				end
				if not out then
					left += 1
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need or t > ROUND_LIMIT + 10 then
				break
			end
			if os.clock() < newsUntil then
				ctx.SetStatus(news)
			elseif t < FLOOD_START then
				ctx.SetStatus("The volcano erupts! Get off the ground!")
			else
				ctx.SetStatus(string.format("The village burns! Climb high! | %d left", left))
			end
			task.wait(CHECK)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
		if #winners == 1 then
			ctx.SetStatus(winners[1].Name .. " outlived the volcano and wins!")
		elseif #winners > 1 then
			ctx.SetStatus(#winners .. " survivors outlived the volcano!")
		end
	end)
	erupting = false
	if not ok then
		warn("Burning Village error: " .. tostring(err))
	end

	-- after everyone has been moved out: the lava drains, the mountain sinks back, the pit closes
	task.delay(0.5, function()
		-- the ending: every house still up goes up in flames at once and comes down into the lava
		for _, br in ipairs(bridges) do
			if br.state == "up" then
				burnBridge(br)
			end
		end
		for _, h in ipairs(houses) do
			if h.state ~= "collapsed" then
				task.delay(math.random() * 1.2, function()
					if h.state == "standing" then
						igniteHouse(h)
					end
					for _, p in ipairs(h.pieces) do
						if p.Parent and p.Name ~= "Window" then
							p.Color = p.Color:Lerp(CHARRED, 0.5 + math.random() * 0.4)
						end
					end
					while h.state == "burning" and #h.ground > 0 do
						burnWall(h)
					end
				end)
			end
		end
		task.wait(END_BURN)
		-- the wreckage goes down with the lava: nothing is left lying on the sand
		for _, h in ipairs(houses) do
			if h.model.Parent then
				for _, d in ipairs(h.model:GetDescendants()) do
					if d:IsA("BasePart") then
						if d.Anchored then
							d:Destroy() -- the stone footing
						else
							d.CanCollide = false
						end
					end
				end
			end
		end
		for _, br in ipairs(bridges) do
			for _, plank in ipairs(br.planks) do
				if plank.Parent then
					plank.Anchored = false
					plank.CanCollide = false
				end
			end
		end
		volcano.smoke.Enabled = false
		volcano.fire.Enabled = false
		local from = lavaLevel
		local d0 = os.clock()
		while os.clock() - d0 < 2.5 do
			local k = (os.clock() - d0) / 2.5
			setLava(from + (floorY - 2 - from) * k * k)
			task.wait()
		end
		lava.Transparency = 1
		eruptedAt = nil
		for _, r in ipairs(rivers) do
			r.head:Destroy()
			for _, seg in ipairs(r.segments) do
				seg.part:Destroy()
			end
			for _, pulse in ipairs(r.pulses) do
				pulse:Destroy()
			end
		end
		moveVolcano(volcano, false, 3, setPitLava)
		bombStep:Disconnect()
		folder:Destroy()
		if pitOpened then
			moveTrapDoors(doors, false, 3.5)
			setPitOpen(false)
		end
	end)
	return winners
end

return BurningVillage
