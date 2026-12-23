--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local Gatehouses = require(game:GetService("ServerScriptService"):WaitForChild("Gatehouses"))

local LionPit = {}
LionPit.Name = "Lion Pit"
LionPit.Description =
	"The gates are opening and the lions are hungry! Climb the ruins, keep climbing as the lions learn to leap, and shove your rivals off the temple roof!"

local ROUND_TIME = 110
local COUNTDOWN = 3
local RISE_TIME = 6
local GATES_OPEN_AT = 1.5
local GATE_LIFT_TIME = 2
local LIONS_FROM = 3
local LION_EVERY = 0.4
local LIONS_PER_PLAYER = 2
local MIN_LIONS, MAX_LIONS = 6, 36
local REACH_STAGES = {
	{ at = 0, reach = 6, msg = "Climb the ruins! Lions reach the first step!" },
	{ at = 25, reach = 11, msg = "The lions are leaping higher! Get above the second step!" },
	{ at = 45, reach = 16, msg = "They leap higher still! Climb the temple!" },
	{ at = 60, reach = 21, msg = "Higher! The lions can reach the temple walkway!" },
	{ at = 72, reach = 26, msg = "Keep climbing! Click to shove your rivals off!" },
	{ at = 84, reach = 36, msg = "Only the temple roof is safe! Shove them off!" },
}
local QUAKE_AT = 17
local TEMPLE_WARN = 26
local TEMPLE_AT = 30
local TEMPLE_RISE = 6
local OUTER_SINK_FROM, OUTER_SINK_EVERY = 20, 5
local INNER_SINK_FROM, INNER_SINK_EVERY = 55, 6
local SHOVE_RANGE = 7.5
local SHOVE_COOLDOWN = 1
local SHOVE_PUSH = 46
local SHOVE_LIFT = 24
local SHAKE_TIME = 2.5
local SINK_TIME = 1.6

local LION_SPEED_START, LION_SPEED_END = 13.5, 16.5
local LION_TURN = 6
local CATCH_RADIUS = 4.2
local GROUND_REACH = 4.5
local LEAP_RANGE = 16
local LEAP_CATCH = 4.5
local CROUCH_TIME = 0.3
local PERCH_TIME = 0.3
local DROP_TIME = 0.4
local SNAP_TIME = 0.7
local ORBIT_R = 9
local LION_GAP = 4.5
local LION_CLEAR = 2.2
local ARENA_R = 212
local ENTER_DIST = 16
local RETARGET = 0.5

local SAND_TOP = 1.0
local PIT_R = 109
local PLAZA_R = 108.6
local PIT_DROP = 70
local OUTER_DROP = 30
local TEMPLE_DROP = 52
local GATE_LIFT = 14.5
local HIP = 3

local TAN = Color3.fromRGB(196, 150, 84)
local TAN_DARK = Color3.fromRGB(170, 125, 70)
local MANE = Color3.fromRGB(122, 70, 32)
local MANE_DARK = Color3.fromRGB(92, 52, 26)
local DARK = Color3.fromRGB(30, 22, 18)
local MARBLE = Color3.fromRGB(232, 226, 210)
local MARBLE_OLD = Color3.fromRGB(203, 196, 178)
local MARBLE_DARK = Color3.fromRGB(160, 152, 136)
local PAVING = Color3.fromRGB(150, 140, 124)
local PAVING_DARK = Color3.fromRGB(104, 96, 88)
local MOSS = Color3.fromRGB(92, 116, 70)
local BRONZE = Color3.fromRGB(120, 84, 44)
local GOLD = Color3.fromRGB(212, 170, 70)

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
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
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

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function polar(deg: number, r: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
end

local function smooth(k: number): number
	return k * k * (3 - 2 * k)
end

type GatePart = { part: BasePart, closed: CFrame }
type Gate = { angle: number, out: Vector3, spawn: Vector3, parts: { GatePart } }

local function findGates(): { Gate }
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("Decor")
	local gates: { Gate } = {}
	if not decor then
		return gates
	end
	for _, d in ipairs(decor:GetChildren()) do
		if d.Name == "GateDoor" and d:IsA("BasePart") then
			local p = flat(d.Position)
			local out = if p.Magnitude > 1 then p.Unit else Vector3.new(1, 0, 0)
			table.insert(gates, {
				angle = math.atan2(p.Z, p.X),
				out = out,
				spawn = out * 218,
				parts = { { part = d, closed = d.CFrame } },
			})
		end
	end
	for _, d in ipairs(decor:GetChildren()) do
		if d.Name == "GateBar" and d:IsA("BasePart") then
			local best: Gate? = nil
			local bestDist = math.huge
			for _, g in ipairs(gates) do
				local dist = (flat(d.Position) - g.out * 220).Magnitude
				if dist < bestDist then
					best, bestDist = g, dist
				end
			end
			if best and bestDist < 30 then
				table.insert(best.parts, { part = d, closed = d.CFrame })
			end
		end
	end
	if #gates == 0 then
		for _, deg in ipairs({ 0, 180, 270 }) do
			local a = math.rad(deg)
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			table.insert(gates, { angle = a, out = out, spawn = out * 218, parts = {} })
		end
	end
	return gates
end

local gateLift = 0

local function liftGates(gates: { Gate }, amount: number)
	gateLift = amount
	Gatehouses.set(amount)
	for _, g in ipairs(gates) do
		for _, gp in ipairs(g.parts) do
			gp.part.CFrame = gp.closed + Vector3.new(0, GATE_LIFT * amount, 0)
		end
	end
end

local function animateGates(gates: { Gate }, from: number, to: number, seconds: number)
	local t0 = os.clock()
	while true do
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = k * k * (3 - 2 * k)
		liftGates(gates, from + (to - from) * e)
		if k >= 1 then
			break
		end
		task.wait()
	end
end

type Lion = {
	model: Model,
	root: BasePart,
	pos: Vector3,
	look: Vector3,
	state: string,
	pose: string,
	enterFrom: Vector3,
	target: Player?,
	nextRetarget: number,
	orbit: number,
	stateT: number,
	from: Vector3,
	to: Vector3,
	fromY: number,
	toY: number,
	home: Vector3,
	flight: number,
	nextLeap: number,
	bob: number,
}

local LION_BODY_Y = SAND_TOP + 2.9

local function buildLion(parent: Instance, at: Vector3, look: Vector3): Lion
	local model = Instance.new("Model")
	model.Name = "Lion"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local origin = Vector3.new(at.X, LION_BODY_Y, at.Z)
	local base = CFrame.lookAt(origin, origin + look)
	local fur = Enum.Material.SmoothPlastic
	local hair = Enum.Material.Fabric
	local ball = Enum.PartType.Ball
	local function at3(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	local root = part(model, "Body", Vector3.new(2.7, 2.4, 4.4), at3(0, 0, 0), TAN, fur)
	local function fixed(p: BasePart, to: BasePart)
		local w = Instance.new("WeldConstraint")
		w.Part0 = to
		w.Part1 = p
		w.Parent = p
		p.Anchored = false
		p.Massless = true
	end
	local function joint(name: string, p: BasePart, pivot: CFrame)
		local w = Instance.new("Weld")
		w.Name = name
		w.Part0 = root
		w.Part1 = p
		w.C0 = root.CFrame:ToObjectSpace(pivot)
		w.C1 = p.CFrame:ToObjectSpace(pivot)
		w.Parent = root
		p.Anchored = false
		p.Massless = true
	end
	fixed(part(model, "Chest", Vector3.new(3, 2.8, 2.4), at3(0, 0.2, -2.6), TAN, fur), root)
	fixed(part(model, "Haunch", Vector3.new(2.9, 2.6, 2.2), at3(0, 0.05, 2.3), TAN, fur), root)
	fixed(part(model, "Belly", Vector3.new(2.3, 0.6, 3.6), at3(0, -1.3, 0), Color3.fromRGB(222, 190, 140), fur), root)
	fixed(part(model, "Mane", Vector3.new(4, 4, 4), at3(0, 1.2, -3.6), MANE, hair, ball), root)
	fixed(part(model, "ManeLow", Vector3.new(3.2, 3.2, 3.2), at3(0, -0.1, -3.3), MANE_DARK, hair, ball), root)
	fixed(part(model, "ManeBack", Vector3.new(2.9, 2.9, 2.9), at3(0, 1.5, -2.4), MANE, hair, ball), root)
	fixed(part(model, "Head", Vector3.new(2.1, 2.1, 2.2), at3(0, 1.3, -4.7), TAN, fur), root)
	fixed(
		part(model, "Muzzle", Vector3.new(1.4, 1.1, 1.2), at3(0, 0.9, -5.85), Color3.fromRGB(222, 190, 140), fur),
		root
	)
	fixed(part(model, "Nose", Vector3.new(0.6, 0.4, 0.3), at3(0, 1.3, -6.42), DARK, fur), root)
	local jaw = part(model, "Jaw", Vector3.new(1.2, 0.4, 1.2), at3(0, 0.2, -5.7), Color3.fromRGB(150, 40, 40), fur)
	joint("Jaw", jaw, at3(0, 0.35, -5.1))
	for _, s in ipairs({ -1, 1 }) do
		local eye = Color3.fromRGB(255, 200, 40)
		fixed(part(model, "Eye", Vector3.new(0.3, 0.3, 0.2), at3(0.55 * s, 1.75, -5.78), eye, Enum.Material.Neon), root)
		fixed(part(model, "Ear", Vector3.new(0.7, 0.7, 0.35), at3(0.9 * s, 2.5, -4.3), MANE, fur, ball), root)
		fixed(part(model, "Fang", Vector3.new(0.2, 0.4, 0.2), at3(0.4 * s, 0.25, -6.2), Color3.new(1, 1, 1), fur), root)
		for _, zf in ipairs({ -1, 1 }) do
			local z = 2.3 * zf
			local leg = part(model, "Leg", Vector3.new(0.95, 2.4, 1.05), at3(0.95 * s, -1.5, z), TAN, fur)
			local paw = part(model, "Paw", Vector3.new(1.15, 0.5, 1.45), at3(0.95 * s, -2.65, z - 0.2), TAN_DARK, fur)
			fixed(paw, leg)
			local name = (if zf < 0 then "LegF" else "LegB") .. (if s < 0 then "L" else "R")
			joint(name, leg, at3(0.95 * s, -0.4, z))
		end
	end
	local tail =
		part(model, "Tail", Vector3.new(0.35, 0.35, 3), at3(0, 0.15, 4.6) * CFrame.Angles(math.rad(20), 0, 0), TAN, fur)
	fixed(part(model, "TailTuft", Vector3.new(0.9, 0.9, 0.9), at3(0, -0.45, 6.05), MANE, hair, ball), tail)
	joint("Tail", tail, at3(0, 0.65, 3.2))
	model.PrimaryPart = root
	model:SetAttribute("Pose", "run")
	model.Parent = parent
	local ground = Vector3.new(at.X, 0, at.Z)
	return {
		model = model,
		root = root,
		pos = ground,
		look = look,
		state = "enter",
		pose = "run",
		enterFrom = ground,
		target = nil,
		nextRetarget = 0,
		orbit = if math.random() < 0.5 then -1 else 1,
		stateT = 0,
		from = ground,
		to = ground,
		fromY = 0,
		toY = 0,
		home = ground,
		flight = 0.5,
		nextLeap = 0,
		bob = math.random() * 10,
	}
end

local function placeLion(l: Lion, lift: number, tilt: number)
	local p = Vector3.new(l.pos.X, LION_BODY_Y + lift, l.pos.Z)
	l.root.CFrame = CFrame.lookAt(p, p + l.look) * CFrame.Angles(tilt, 0, 0)
end

local function setPose(l: Lion, pose: string)
	if l.pose ~= pose then
		l.pose = pose
		l.model:SetAttribute("Pose", pose)
	end
end

type Top = { pos: Vector3, r: number, h: number }
type Obstacle = { a: Vector3, b: Vector3, r: number }
type Group = {
	kind: string,
	parts: { BasePart },
	cfs: { CFrame },
	tops: { Top },
	obstacles: { Obstacle },
	center: Vector3,
	radius: number,
	height: number,
	offset: number,
	solid: boolean,
}

local function newGroup(kind: string, center: Vector3, radius: number, height: number): Group
	return {
		kind = kind,
		parts = {},
		cfs = {},
		tops = {},
		obstacles = {},
		center = center,
		radius = radius,
		height = height,
		offset = 0,
		solid = false,
	}
end

local function place(g: Group, dy: number, jx: number?, jz: number?)
	g.offset = dy
	local off = Vector3.new(jx or 0, dy, jz or 0)
	local out = table.create(#g.parts)
	for i, cf in ipairs(g.cfs) do
		out[i] = cf + off
	end
	workspace:BulkMoveTo(g.parts, out, Enum.BulkMoveMode.FireCFrameChanged)
end

local MARBLE_MAT = Enum.Material.Marble
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function stone(
	g: Group,
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	collide: boolean,
	shape: Enum.PartType?
): Part
	local p = part(parent, name, size, cf, color, mat, shape)
	p.CanCollide = collide
	p.CanQuery = collide
	table.insert(g.parts, p)
	table.insert(g.cfs, cf)
	return p
end

local function addTop(g: Group, pos: Vector3, r: number, h: number)
	table.insert(g.tops, { pos = flat(pos), r = r, h = h })
end

local function addObstacle(g: Group, a: Vector3, b: Vector3, r: number)
	table.insert(g.obstacles, { a = flat(a), b = flat(b), r = r })
end

local function column(g: Group, parent: Instance, at: Vector3, r: number, h: number, color: Color3, capital: boolean)
	local x, z = at.X, at.Z
	local yaw = CFrame.Angles(0, math.random() * math.pi, 0)
	local cyl = Enum.PartType.Cylinder
	stone(
		g,
		parent,
		"Plinth",
		Vector3.new(r * 2 + 1.6, 1, r * 2 + 1.6),
		CFrame.new(x, SAND_TOP + 0.5, z) * yaw,
		MARBLE_DARK,
		MARBLE_MAT,
		true
	)
	local capH = if capital then 1.2 else 0
	local shaftH = h - 1 - capH
	local mid = SAND_TOP + 1 + shaftH / 2
	stone(
		g,
		parent,
		"Shaft",
		Vector3.new(shaftH, r * 2, r * 2),
		CFrame.new(x, mid, z) * UPRIGHT,
		color,
		MARBLE_MAT,
		true,
		cyl
	)
	local joints = math.floor(shaftH / 5)
	for i = 1, joints do
		local y = SAND_TOP + 1 + shaftH * i / (joints + 1)
		stone(
			g,
			parent,
			"Joint",
			Vector3.new(0.18, r * 2 + 0.14, r * 2 + 0.14),
			CFrame.new(x, y, z) * UPRIGHT,
			MARBLE_DARK,
			MARBLE_MAT,
			false,
			cyl
		)
	end
	if capital then
		local top = SAND_TOP + h
		stone(
			g,
			parent,
			"Echinus",
			Vector3.new(0.7, r * 2 + 1, r * 2 + 1),
			CFrame.new(x, top - 1.5, z) * UPRIGHT,
			MARBLE_OLD,
			MARBLE_MAT,
			false,
			cyl
		)
		stone(
			g,
			parent,
			"Capital",
			Vector3.new(r * 2 + 1.8, 1.2, r * 2 + 1.8),
			CFrame.new(x, top - 0.6, z) * yaw,
			MARBLE_OLD,
			MARBLE_MAT,
			true
		)
		addTop(g, at, r + 1.1, h)
	else
		for _ = 1, 3 do
			local a = math.random() * 2 * math.pi
			local s = 0.9 + math.random() * 0.9
			local cf = CFrame.new(x + math.cos(a) * (r - 0.5), SAND_TOP + h - s * 0.55, z + math.sin(a) * (r - 0.5))
				* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
			stone(g, parent, "Chip", Vector3.new(s, s, s), cf, MARBLE_DARK, MARBLE_MAT, false)
		end
		addTop(g, at, r + 0.3, h)
	end
	addObstacle(g, at, at, r + 0.8)
end

local function pier(
	g: Group,
	parent: Instance,
	at: Vector3,
	sx: number,
	sz: number,
	h: number,
	yawDeg: number,
	color: Color3
)
	local rot = CFrame.Angles(0, -math.rad(yawDeg), 0)
	local cf = CFrame.new(at.X, SAND_TOP + h / 2, at.Z) * rot
	stone(g, parent, "Pier", Vector3.new(sx, h, sz), cf, color, MARBLE_MAT, true)
	local courses = math.floor(h / 5)
	for i = 0, courses - 1 do
		local y = SAND_TOP + 0.4 + i * 5
		local band = CFrame.new(at.X, y, at.Z) * rot
		stone(g, parent, "Course", Vector3.new(sx + 0.3, 0.8, sz + 0.3), band, MARBLE_DARK, MARBLE_MAT, false)
	end
	if math.random() < 0.6 then
		local side = if math.random() < 0.5 then -1 else 1
		local moss = CFrame.new(at.X, SAND_TOP + h * 0.45, at.Z) * rot * CFrame.new(side * (sx / 2 + 0.06), 0, 0)
		stone(g, parent, "Moss", Vector3.new(0.12, h * 0.5, sz * 0.6), moss, MOSS, Enum.Material.Grass, false)
	end
	addTop(g, at, math.sqrt(sx * sx + sz * sz) / 2, h)
	local short, long = math.min(sx, sz), math.max(sx, sz)
	local axis = if sx >= sz then rot.XVector else rot.ZVector
	local half = (long - short) / 2
	addObstacle(g, at - axis * half, at + axis * half, short / 2 + 0.4)
end

local function beam(
	g: Group,
	parent: Instance,
	a: Vector3,
	b: Vector3,
	width: number,
	thick: number,
	top: number,
	color: Color3
)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	local y = SAND_TOP + top - thick / 2
	local cf = CFrame.lookAt(Vector3.new(mid.X, y, mid.Z), Vector3.new(b.X, y, b.Z))
	stone(g, parent, "Beam", Vector3.new(width, thick, len + 3), cf, color, MARBLE_MAT, true)
	stone(
		g,
		parent,
		"Cornice",
		Vector3.new(width + 0.5, 0.5, len + 2.4),
		cf * CFrame.new(0, -thick / 2 + 0.25, 0),
		MARBLE_DARK,
		MARBLE_MAT,
		false
	)
	for i = 0, 4 do
		addTop(g, a:Lerp(b, i / 4), width / 2 + 0.4, top)
	end
end

local function rubble(g: Group, parent: Instance, at: Vector3, spread: number, count: number)
	for _ = 1, count do
		local a = math.random() * 2 * math.pi
		local d = math.random() * spread
		local s = 0.8 + math.random() * 1.8
		local cf = CFrame.new(at.X + math.cos(a) * d, SAND_TOP + s * 0.3, at.Z + math.sin(a) * d)
			* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
		local color = if math.random() < 0.5 then MARBLE_OLD else MARBLE_DARK
		stone(g, parent, "Rubble", Vector3.new(s, s * 0.7, s * 1.2), cf, color, MARBLE_MAT, false)
	end
end

local function brazier(g: Group, parent: Instance, at: Vector3)
	local cyl = Enum.PartType.Cylinder
	pier(g, parent, at, 4, 4, 5, 0, MARBLE_OLD)
	g.tops[#g.tops].h = 6.2
	local bowlCF = CFrame.new(at.X, SAND_TOP + 5.6, at.Z) * UPRIGHT
	local bowl = stone(g, parent, "Bowl", Vector3.new(1.2, 5, 5), bowlCF, BRONZE, Enum.Material.Metal, true, cyl)
	local coals = CFrame.new(at.X, SAND_TOP + 6.25, at.Z) * UPRIGHT
	stone(
		g,
		parent,
		"Coals",
		Vector3.new(0.2, 4.2, 4.2),
		coals,
		Color3.fromRGB(255, 120, 40),
		Enum.Material.Neon,
		false,
		cyl
	)
	local fire = Instance.new("Fire")
	fire.Size = 9
	fire.Heat = 12
	fire.Parent = bowl
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 40
	light.Brightness = 1.6
	light.Parent = bowl
end

local function buildCluster(g: Group, parent: Instance, count: number, ringR: number)
	local start = math.random() * 360
	local step = 360 / count
	for i = 1, count do
		local at = g.center + polar(start + (i - 1) * step, ringR)
		local h = 5 * i
		if i % 2 == 1 then
			column(g, parent, at, 4.2, h, if i == 1 then MARBLE_OLD else MARBLE, i == count)
		else
			pier(g, parent, at, 7.6, 7.6, h, start + (i - 1) * step, MARBLE_OLD)
		end
	end
	local core = CFrame.new(g.center.X, SAND_TOP + 1.2, g.center.Z) * CFrame.Angles(0, math.random() * 3, 0)
	stone(g, parent, "Core", Vector3.new(5, 2.4, 5), core, MARBLE_DARK, MARBLE_MAT, true)
	rubble(g, parent, g.center, ringR + 7, 9)
end

local function buildTemple(g: Group, parent: Instance)
	local cyl = Enum.PartType.Cylinder
	local missing = { [2] = true, [8] = true }
	local cols: { Vector3 } = {}
	for k = 0, 11 do
		cols[k + 1] = polar(15 + 30 * k, 38)
		column(g, parent, cols[k + 1], 3.2, 17.5, MARBLE, true)
	end
	for k = 0, 11 do
		local a, b = cols[k + 1], cols[(k + 1) % 12 + 1]
		if missing[k] then
			local lying = polar(30 * (k + 1), 53)
			local dir = polar(30 * (k + 1) + 70, 10)
			local y = SAND_TOP + 1.2
			local cf =
				CFrame.lookAt(Vector3.new(lying.X, y, lying.Z), Vector3.new(lying.X + dir.X, y + 0.9, lying.Z + dir.Z))
			stone(g, parent, "FallenBeam", Vector3.new(6.5, 2.5, 20), cf, MARBLE_OLD, MARBLE_MAT, true)
			addObstacle(g, lying - dir, lying + dir, 3.6)
			rubble(g, parent, lying, 9, 6)
		else
			beam(g, parent, a, b, 6.5, 2.5, if k % 2 == 0 then 20 else 19.94, MARBLE)
		end
	end
	for _, k in ipairs({ 1, 4, 7, 10 }) do
		local deg = 15 + 30 * k
		pier(g, parent, polar(deg, 62), 8, 8, 5, deg, MARBLE_OLD)
		pier(g, parent, polar(deg, 54), 8, 8, 10, deg, MARBLE_OLD)
		pier(g, parent, polar(deg, 46), 8, 8, 15, deg, MARBLE_OLD)
	end
	for _, deg in ipairs({ 0, 120, 180, 300 }) do
		pier(g, parent, polar(deg, 28.5), 7, 7, 25, deg, MARBLE_OLD)
	end
	local piers: { Vector3 } = {}
	for k = 0, 5 do
		piers[k + 1] = polar(60 * k, 19)
		pier(g, parent, piers[k + 1], 6.5, 6.5, if k == 1 or k == 4 then 35 else 29.9, 60 * k, MARBLE)
	end
	for k = 0, 5 do
		beam(g, parent, piers[k + 1], piers[(k + 1) % 6 + 1], 5.5, 2.5, if k % 2 == 0 then 30 else 29.94, MARBLE_OLD)
	end
	local function drum(name: string, r: number, y0: number, y1: number, color: Color3, collide: boolean)
		local cf = CFrame.new(0, SAND_TOP + (y0 + y1) / 2, 0) * UPRIGHT
		stone(g, parent, name, Vector3.new(y1 - y0, r * 2, r * 2), cf, color, MARBLE_MAT, collide, cyl)
	end
	drum("TowerStep", 10.5, 0, 2, MARBLE_DARK, true)
	drum("Tower", 9, 2, 37, MARBLE, true)
	drum("TowerBand", 9.15, 14, 14.6, MARBLE_DARK, false)
	drum("TowerBand", 9.15, 27, 27.6, MARBLE_DARK, false)
	drum("RoofCorbel", 12, 37, 38.5, MARBLE_OLD, true)
	drum("Roof", 15.5, 38.5, 40, MARBLE, true)
	drum("RoofRing", 14.6, 39.98, 40.02, MARBLE_DARK, false)
	drum("RoofFloor", 13.4, 40, 40.04, MARBLE_OLD, false)
	drum("RoofEmblem", 4, 40.02, 40.06, GOLD, false)
	addTop(g, Vector3.zero, 15.8, 40)
	addObstacle(g, Vector3.zero, Vector3.zero, 10.5)
	rubble(g, parent, Vector3.zero, 58, 30)
end

local function buildPlaza(g: Group, parent: Instance)
	local cyl = Enum.PartType.Cylinder
	local slab = CFrame.new(0, SAND_TOP - 3, 0) * UPRIGHT
	stone(g, parent, "Plaza", Vector3.new(6, PLAZA_R * 2, PLAZA_R * 2), slab, PAVING, Enum.Material.Slate, true, cyl)
	local rings = {
		{ r = 105, color = PAVING_DARK },
		{ r = 101, color = PAVING },
		{ r = 71, color = PAVING_DARK },
		{ r = 68, color = MARBLE_OLD },
		{ r = 13, color = PAVING_DARK },
		{ r = 11, color = GOLD },
	}
	for i, ring in ipairs(rings) do
		local cf = CFrame.new(0, SAND_TOP - 0.05 + i * 0.02, 0) * UPRIGHT
		stone(
			g,
			parent,
			"Mosaic",
			Vector3.new(0.1, ring.r * 2, ring.r * 2),
			cf,
			ring.color,
			Enum.Material.Slate,
			false,
			cyl
		)
	end
	for _, deg in ipairs({ 30, 150, 210, 330 }) do
		brazier(g, parent, polar(deg, 99))
	end
end

local function dust(parent: Instance, at: Vector3, count: number)
	local white = Color3.new(1, 1, 1)
	local p = part(
		parent,
		"Dust",
		Vector3.new(1, 1, 1),
		CFrame.new(at.X, SAND_TOP + 1, at.Z),
		white,
		Enum.Material.SmoothPlastic
	)
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(Color3.fromRGB(214, 190, 150))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 11) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.2, 2.2)
	e.Speed = NumberRange.new(14, 30)
	e.SpreadAngle = Vector2.new(180, 25)
	e.Rate = 0
	e.Parent = p
	e:Emit(count)
	task.delay(3, function()
		p:Destroy()
	end)
end

local function feetHeight(root: BasePart): number
	return root.Position.Y - HIP - SAND_TOP
end

local function play(ctx: any, folder: Folder, undo: { () -> () }): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local players = ctx.Players :: { Player }
	local gates = findGates()
	local lions: { Lion } = {}
	local caught: { [Player]: boolean } = {}
	local roundOver = false
	local t0 = os.clock()
	local reach = REACH_STAGES[1].reach

	local lobby = workspace:FindFirstChild("Lobby")
	local colosseum = lobby and lobby:FindFirstChild("Colosseum")
	local floor = colosseum and colosseum:FindFirstChild("Floor")
	local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
	local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
	local function toBox(player: Player)
		if boxSpot then
			ctx.Teleport(player, boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
		end
	end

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
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			placeDoors(from + (to - from) * smooth(i / steps))
			task.wait(1 / 30)
		end
	end
	local function setPitOpen(on: boolean)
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

	type Hidden = { inst: BasePart, transparency: number, collide: boolean }
	local hidden: { Hidden } = {}
	local decor = colosseum and colosseum:FindFirstChild("FloorDecor")
	if decor and #doors > 0 then
		for _, d in ipairs(decor:GetDescendants()) do
			if d:IsA("BasePart") and flat(d.Position).Magnitude < PIT_R + 2 then
				table.insert(hidden, { inst = d, transparency = d.Transparency, collide = d.CanCollide })
				d.Transparency = 1
				d.CanCollide = false
			end
		end
	end
	local doorsOpen = false
	table.insert(undo, function()
		for _, h in ipairs(hidden) do
			if h.inst.Parent then
				h.inst.Transparency = h.transparency
				h.inst.CanCollide = h.collide
			end
		end
		liftGates(gates, 0)
		placeDoors(0)
		setPitOpen(false)
	end)

	local plaza = newGroup("plaza", Vector3.zero, PIT_R + 2, 8)
	buildPlaza(plaza, folder)
	local temple = newGroup("temple", Vector3.zero, 72, 41)
	local templeFolder = Instance.new("Folder")
	templeFolder.Name = "Temple"
	templeFolder.Parent = folder
	buildTemple(temple, templeFolder)
	local inner: { Group } = {}
	local outer: { Group } = {}
	local groups: { Group } = { plaza, temple }
	for _, deg in ipairs({ 0, 90, 180, 270 }) do
		local g = newGroup("inner", polar(deg, 86), 20, 26)
		buildCluster(g, folder, 5, 8)
		table.insert(inner, g)
		table.insert(groups, g)
	end
	for _, deg in ipairs({ 45, 90, 135, 225, 315 }) do
		local g = newGroup("outer", polar(deg, 162), 19, 21)
		buildCluster(g, folder, 4, 7)
		table.insert(outer, g)
		table.insert(groups, g)
	end
	local function placeAll(k: number)
		local down = PIT_DROP * (1 - k)
		place(plaza, -down)
		place(temple, -down - TEMPLE_DROP)
		for _, g in ipairs(inner) do
			place(g, -down)
		end
		for _, g in ipairs(outer) do
			place(g, -OUTER_DROP * (1 - k))
		end
	end
	placeAll(0)

	for _, player in ipairs(players) do
		toBox(player)
	end

	local function topUnder(p: Vector3, feet: number): number
		local best = 0
		for _, g in ipairs(groups) do
			if g.solid and (p - g.center).Magnitude < g.radius then
				for _, top in ipairs(g.tops) do
					local h = top.h + g.offset
					if h > best and h <= feet + 1.5 and (p - top.pos).Magnitude < top.r + 0.8 then
						best = h
					end
				end
			end
		end
		return best
	end

	local function nearest(o: Obstacle, p: Vector3): Vector3
		local ab = o.b - o.a
		local len2 = ab:Dot(ab)
		if len2 < 0.01 then
			return o.a
		end
		return o.a + ab * math.clamp((p - o.a):Dot(ab) / len2, 0, 1)
	end

	local function blocked(p: Vector3): boolean
		for _, g in ipairs(groups) do
			if g.solid and (p - g.center).Magnitude < g.radius then
				for _, o in ipairs(g.obstacles) do
					if (p - nearest(o, p)).Magnitude < o.r + LION_CLEAR - 0.4 then
						return true
					end
				end
			end
		end
		return false
	end

	local function pushOut(l: Lion)
		for _, g in ipairs(groups) do
			if g.solid and (l.pos - g.center).Magnitude < g.radius + 6 then
				for _, o in ipairs(g.obstacles) do
					local q = nearest(o, l.pos)
					local off = l.pos - q
					local m = off.Magnitude
					local keep = o.r + LION_CLEAR
					if m < keep then
						local dir = if m > 0.01 then off.Unit else (if q.Magnitude > 1 then q.Unit else Vector3.xAxis)
						l.pos = q + dir * keep
					end
				end
			end
		end
	end

	local function catchPlayer(player: Player, how: string)
		if roundOver or caught[player] or not ctx.IsAlive(player) then
			return
		end
		caught[player] = true
		ctx.SetStatus(player.Name .. how)
		task.delay(0.4, function()
			if ctx.IsAlive(player) then
				ctx.Eliminate(player)
			end
		end)
	end

	local function sinkGroup(g: Group)
		local s0 = os.clock()
		dust(folder, g.center, 30)
		while os.clock() - s0 < SHAKE_TIME and not roundOver do
			place(g, 0, (math.random() - 0.5) * 0.5, (math.random() - 0.5) * 0.5)
			task.wait()
		end
		dust(folder, g.center, 50)
		local f0 = os.clock()
		local depth = g.height + 4
		while not roundOver do
			local k = math.clamp((os.clock() - f0) / SINK_TIME, 0, 1)
			place(g, -depth * k * k)
			if k >= 1 then
				break
			end
			task.wait()
		end
		if roundOver then
			return
		end
		g.solid = false
		for _, p in ipairs(g.parts) do
			p.CanCollide = false
		end
	end

	local function riseTemple()
		temple.solid = true
		for _, deg in ipairs({ 0, 60, 120, 180, 240, 300 }) do
			dust(folder, polar(deg, 38), 30)
		end
		local r0 = os.clock()
		while not roundOver do
			local k = math.clamp((os.clock() - r0) / TEMPLE_RISE, 0, 1)
			place(temple, -TEMPLE_DROP * (1 - smooth(k)))
			if k >= 1 then
				break
			end
			task.wait()
		end
	end

	local function speedNow(t: number): number
		return LION_SPEED_START + (LION_SPEED_END - LION_SPEED_START) * math.clamp(t / ROUND_TIME, 0, 1)
	end

	local function leapers(player: Player): number
		local n = 0
		for _, l in ipairs(lions) do
			if l.target == player and (l.state == "crouch" or l.state == "leap") then
				n += 1
			end
		end
		return n
	end

	local function aim(l: Lion, root: BasePart)
		local tp = flat(root.Position)
		local feet = feetHeight(root)
		local y = topUnder(tp, feet)
		if feet - y > 3 then
			local character = root.Parent
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
				y = feet
			end
		end
		l.to = tp
		l.toY = math.max(0, y)
		local d = tp - l.pos
		if d.Magnitude > 0.1 then
			l.look = d.Unit
		end
	end

	local function stepLion(l: Lion, dt: number, now: number, t: number, alive: { Player })
		local k = now - l.stateT
		local targetRoot: BasePart? = nil
		if l.target and not caught[l.target] and table.find(alive, l.target) then
			targetRoot = ctx.GetRoot(l.target)
		end
		if l.state == "pounce" then
			local u = k / 0.5
			if u >= 1 then
				l.state = "hunt"
				setPose(l, "run")
				placeLion(l, 0, 0)
			else
				placeLion(l, math.sin(u * math.pi) * 3, -math.sin(u * math.pi) * 0.5)
			end
			return
		elseif l.state == "crouch" then
			if targetRoot then
				aim(l, targetRoot)
			end
			placeLion(l, -0.5 * math.min(1, k / CROUCH_TIME), 0.2)
			if k >= CROUCH_TIME then
				l.state = "leap"
				l.stateT = now
				l.from = l.pos
				l.home = l.pos
				l.flight = 0.5 + 0.012 * l.toY
				setPose(l, "leap")
			end
			return
		elseif l.state == "leap" then
			local u = math.clamp(k / l.flight, 0, 1)
			if u < 0.5 and targetRoot then
				aim(l, targetRoot)
			end
			l.pos = l.from:Lerp(l.to, u)
			local lift = l.toY * smooth(u) + math.sin(u * math.pi) * (2.5 + 0.15 * l.toY)
			placeLion(l, lift, math.cos(u * math.pi) * 0.55)
			if u >= 1 then
				l.state = "perch"
				l.stateT = now
				setPose(l, "perch")
				if targetRoot and l.target then
					local feet = feetHeight(targetRoot)
					local close = (flat(targetRoot.Position) - l.to).Magnitude < LEAP_CATCH
					if close and feet < l.toY + 4 and feet < reach + 0.5 then
						catchPlayer(l.target, " was dragged down by a lion!")
					end
				end
			end
			return
		elseif l.state == "perch" then
			placeLion(l, l.toY, 0)
			if k >= PERCH_TIME then
				l.state = "drop"
				l.stateT = now
				l.from = l.pos
				l.fromY = l.toY
				setPose(l, "leap")
			end
			return
		elseif l.state == "drop" then
			local u = math.clamp(k / DROP_TIME, 0, 1)
			l.pos = l.from:Lerp(l.home, u)
			placeLion(l, l.fromY * (1 - u * u), -0.3 * math.sin(u * math.pi))
			if u >= 1 then
				l.state = "hunt"
				l.nextLeap = now + 2.2 + math.random() * 1.8
				setPose(l, "run")
			end
			return
		elseif l.state == "snap" then
			local u = math.clamp(k / SNAP_TIME, 0, 1)
			l.pos = l.from:Lerp(l.to, u)
			placeLion(l, math.sin(u * math.pi) * l.toY, math.cos(u * math.pi) * 0.5)
			if u >= 1 then
				l.state = "hunt"
				l.nextLeap = now + 3 + math.random() * 3
				setPose(l, "run")
			end
			return
		end

		local speed = speedNow(t)
		local goal: Vector3
		if l.state == "enter" then
			goal = l.enterFrom - flat(l.enterFrom).Unit * (ENTER_DIST + 5)
			if (l.pos - l.enterFrom).Magnitude >= ENTER_DIST then
				l.state = "hunt"
			end
		else
			if now >= l.nextRetarget or not targetRoot then
				l.nextRetarget = now + RETARGET
				local best: Player? = nil
				local bestD, bestReach = math.huge, false
				for _, player in ipairs(alive) do
					local root = ctx.GetRoot(player)
					if root and not caught[player] then
						local d = (flat(root.Position) - l.pos).Magnitude
						local inReach = feetHeight(root) < reach
						if (inReach and not bestReach) or (inReach == bestReach and d < bestD) then
							best, bestD, bestReach = player, d, inReach
						end
					end
				end
				l.target = best
				targetRoot = if best then ctx.GetRoot(best) else nil
			end
			goal = Vector3.zero
			if targetRoot and l.target then
				local tp = flat(targetRoot.Position)
				local feet = feetHeight(targetRoot)
				local away = l.pos - tp
				local dist = away.Magnitude
				if feet >= reach then
					local ang = math.atan2(away.Z, away.X) + l.orbit * (speed / ORBIT_R) * dt * 0.6
					goal = tp + Vector3.new(math.cos(ang), 0, math.sin(ang)) * ORBIT_R
					if dist < 14 and now >= l.nextLeap then
						l.state = "snap"
						l.stateT = now
						l.from = l.pos
						l.to = l.pos - (if dist > 0.1 then away.Unit else l.look) * math.min(3, dist)
						l.toY = math.max(2, reach * 0.7)
						l.look = if dist > 0.1 then -away.Unit else l.look
						setPose(l, "leap")
						return
					end
				else
					goal = tp
					local needsLeap = feet >= GROUND_REACH or blocked(tp)
					if needsLeap and dist < LEAP_RANGE and now >= l.nextLeap and leapers(l.target) < 2 then
						l.state = "crouch"
						l.stateT = now
						aim(l, targetRoot)
						setPose(l, "crouch")
						return
					end
				end
			end
		end
		local to = goal - l.pos
		local dist = to.Magnitude
		if dist > 0.5 then
			local want = to.Unit
			l.look = l.look + (want - l.look) * math.min(1, LION_TURN * dt)
			if l.look.Magnitude < 0.01 then
				l.look = want
			end
			l.look = l.look.Unit
			l.pos += l.look * math.min(dist, speed * dt)
		end
		pushOut(l)
		if l.pos.Magnitude > ARENA_R and l.state ~= "enter" then
			l.pos = l.pos.Unit * ARENA_R
		end
		l.bob += dt * speed * 0.9
		placeLion(l, math.abs(math.sin(l.bob)) * 0.35, math.sin(l.bob * 2) * 0.04)
	end

	local function separate()
		for i = 1, #lions do
			local a = lions[i]
			if a.state == "hunt" then
				for j = i + 1, #lions do
					local b = lions[j]
					if b.state == "hunt" then
						local off = a.pos - b.pos
						local d = off.Magnitude
						if d < LION_GAP and d > 0.01 then
							local push = off.Unit * (LION_GAP - d) * 0.5
							a.pos += push
							b.pos -= push
						end
					end
				end
			end
		end
	end

	local stepConn = RunService.Heartbeat:Connect(function(dt)
		if roundOver then
			return
		end
		local now = os.clock()
		local t = now - t0
		local alive = ctx.GetAlive()
		for _, l in ipairs(lions) do
			stepLion(l, dt, now, t, alive)
		end
		separate()
		for _, player in ipairs(alive) do
			if not caught[player] then
				local root = ctx.GetRoot(player)
				if root and feetHeight(root) < GROUND_REACH then
					local p = flat(root.Position)
					for _, l in ipairs(lions) do
						if (l.state == "hunt" or l.state == "enter") and (l.pos - p).Magnitude < CATCH_RADIUS then
							l.state = "pounce"
							l.stateT = now
							l.look = if (p - l.pos).Magnitude > 0.1 then (p - l.pos).Unit else l.look
							setPose(l, "leap")
							catchPlayer(player, " was caught by a lion!")
							break
						end
					end
				end
			end
		end
	end)
	table.insert(undo, function()
		roundOver = true
		stepConn:Disconnect()
	end)

	local remote = Instance.new("RemoteEvent")
	remote.Name = "LionPit"
	remote:SetAttribute("Phase", "Starting")
	remote.Parent = ReplicatedStorage
	table.insert(undo, function()
		remote:Destroy()
	end)
	local lastShove: { [Player]: number } = {}
	local gate = Remotes.gate("LionPit")
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if not gate:check(player, ...) or roundOver or caught[player] or not ctx.IsAlive(player) then
			return
		end
		if remote:GetAttribute("Phase") ~= "Fight" then
			return
		end
		local now = os.clock()
		if now - (lastShove[player] or 0) < SHOVE_COOLDOWN then
			return
		end
		local root = ctx.GetRoot(player)
		if not root then
			return
		end
		lastShove[player] = now
		local look = flat(root.CFrame.LookVector)
		if look.Magnitude < 0.01 then
			return
		end
		look = look.Unit
		local best: Player? = nil
		local bestD = math.huge
		for _, other in ipairs(ctx.GetAlive()) do
			if other ~= player and not caught[other] then
				local r = ctx.GetRoot(other)
				if r then
					local d = flat(r.Position - root.Position)
					local dist = d.Magnitude
					local level = math.abs(r.Position.Y - root.Position.Y) < 5
					if dist < SHOVE_RANGE and level and (dist < 2 or d.Unit:Dot(look) > 0.2) and dist < bestD then
						best, bestD = other, dist
					end
				end
			end
		end
		if best then
			local r = ctx.GetRoot(best)
			if r then
				local d = flat(r.Position - root.Position)
				local dir = if d.Magnitude > 0.1 then d.Unit else look
				local vel = dir * SHOVE_PUSH + Vector3.new(0, SHOVE_LIFT, 0)
				if TestBots.isBot(best) then
					TestBots.push(best, vel)
				else
					remote:FireClient(best, "Push", vel)
				end
			end
		end
	end)

	local function spawnPlayers()
		local spots: { number } = {}
		for deg = 4, 356, 8 do
			local clear = true
			for _, gate in ipairs({ 0, 180, 270, 360 }) do
				if math.abs(deg - gate) < 14 then
					clear = false
				end
			end
			if clear then
				table.insert(spots, deg)
			end
		end
		for i = #spots, 2, -1 do
			local j = math.random(1, i)
			spots[i], spots[j] = spots[j], spots[i]
		end
		for i, player in ipairs(players) do
			if ctx.IsAlive(player) then
				local pos = polar(spots[(i - 1) % #spots + 1], 120 + (i % 3) * 7) + Vector3.new(0, floorY + 3.5, 0)
				ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
			end
		end
	end

	ctx.SetStatus("The floor opens...")
	if #doors > 0 then
		doorsOpen = true
		setPitOpen(true)
		moveDoors(0, 1, 3)
	end
	ctx.SetStatus("Ancient ruins rise out of the pit!")
	for _, g in ipairs(outer) do
		dust(folder, g.center, 40)
	end
	local r0 = os.clock()
	while true do
		local k = math.clamp((os.clock() - r0) / RISE_TIME, 0, 1)
		placeAll(smooth(k))
		if k >= 1 then
			break
		end
		task.wait()
	end
	placeAll(1)
	setPitOpen(false)
	plaza.solid = true
	for _, g in ipairs(inner) do
		g.solid = true
	end
	for _, g in ipairs(outer) do
		g.solid = true
		dust(folder, g.center, 30)
	end
	task.wait(0.6)
	spawnPlayers()
	for i = COUNTDOWN, 1, -1 do
		ctx.SetStatus("The lions are coming! Climb the ruins... " .. i)
		task.wait(1)
	end
	t0 = os.clock()
	remote:SetAttribute("Phase", "Fight")

	local function shuffled(list: { Group }): { Group }
		local out = table.clone(list)
		for i = #out, 2, -1 do
			local j = math.random(1, i)
			out[i], out[j] = out[j], out[i]
		end
		return out
	end
	local sinkPlan: { { at: number, group: Group } } = {}
	for i, g in ipairs(shuffled(outer)) do
		table.insert(sinkPlan, { at = OUTER_SINK_FROM + (i - 1) * OUTER_SINK_EVERY, group = g })
	end
	for i, g in ipairs(shuffled(inner)) do
		table.insert(sinkPlan, { at = INNER_SINK_FROM + (i - 1) * INNER_SINK_EVERY, group = g })
	end

	local n = math.max(1, #players)
	local lionTotal = math.clamp(LIONS_PER_PLAYER * n, MIN_LIONS, MAX_LIONS)
	local lionsOut = 0
	local nextLion = LIONS_FROM
	local gatesOpened = false
	local stage = 1
	local sunk = 0
	local templeWarned = false
	local quaked = false
	local templeUp = false
	local nextStatus = 0
	local msg = "The gates are opening..."
	local flash: string? = nil
	local flashUntil = 0
	while ctx.ShouldContinue() do
		local t = os.clock() - t0
		if t > ROUND_TIME then
			break
		end
		if not gatesOpened and t >= GATES_OPEN_AT then
			gatesOpened = true
			task.spawn(animateGates, gates, 0, 1, GATE_LIFT_TIME)
		end
		if lionsOut < lionTotal and t >= nextLion and #gates > 0 then
			local g = gates[(lionsOut % #gates) + 1]
			local side = g.out:Cross(Vector3.yAxis)
			local at = g.spawn + side * ((math.random() - 0.5) * 16)
			table.insert(lions, buildLion(folder, at, -g.out))
			lionsOut += 1
			nextLion = t + LION_EVERY
			if lionsOut == 1 then
				msg = REACH_STAGES[1].msg
			end
		end
		local nextStage = REACH_STAGES[stage + 1]
		if nextStage and t >= nextStage.at then
			stage += 1
			reach = nextStage.reach
			msg = nextStage.msg
		end
		local nextSink = sinkPlan[sunk + 1]
		if nextSink and t >= nextSink.at then
			sunk += 1
			flash = if nextSink.group.kind == "outer"
				then "The outer ruins are sinking!"
				else "More ruins are sinking! Get to the temple!"
			flashUntil = t + 4
			task.spawn(sinkGroup, nextSink.group)
		end
		if not quaked and t >= QUAKE_AT then
			quaked = true
			flash = "The ground is shaking... the outer ruins are about to sink!"
			flashUntil = t + 3
			for _, g in ipairs(outer) do
				dust(folder, g.center, 25)
			end
		end
		if not templeWarned and t >= TEMPLE_WARN then
			templeWarned = true
			flash = "The ground shakes... something is rising in the middle!"
			flashUntil = t + 4
			dust(folder, Vector3.zero, 60)
		end
		if not templeUp and t >= TEMPLE_AT then
			templeUp = true
			flash = "A temple rises! Its roof is the highest ground!"
			flashUntil = t + 5
			task.spawn(riseTemple)
		end
		if t >= nextStatus then
			nextStatus = t + 0.5
			local left = 0
			for _, p in ipairs(ctx.GetAlive()) do
				if not caught[p] then
					left += 1
				end
			end
			local line = if flash and t < flashUntil then flash else msg
			ctx.SetStatus(string.format("%s | %d left | %ds", line, left, math.max(0, math.ceil(ROUND_TIME - t))))
		end
		task.wait(0.1)
	end
	roundOver = true
	stepConn:Disconnect()
	remote:SetAttribute("Phase", "Over")

	local winners: { Player } = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not caught[p] then
			table.insert(winners, p)
		end
	end
	for _, player in ipairs(players) do
		if player.Parent and ctx.GetRoot(player) then
			toBox(player)
		end
	end
	for _, l in ipairs(lions) do
		l.model:Destroy()
	end
	task.spawn(animateGates, gates, gateLift, 0, 1.5)
	if doorsOpen then
		setPitOpen(true)
		local start: { [Group]: number } = {}
		for _, g in ipairs(groups) do
			start[g] = g.offset
		end
		local steps = 3 * 20
		for i = 1, steps do
			local k = i / steps
			for _, g in ipairs(groups) do
				place(g, start[g] - (if g.kind == "outer" then OUTER_DROP else PIT_DROP) * k * k)
			end
			task.wait(1 / 20)
		end
		for _, g in ipairs(groups) do
			for _, p in ipairs(g.parts) do
				p.Transparency = 1
				p.CanCollide = false
			end
		end
		moveDoors(1, 0, 2)
	end
	return winners
end

function LionPit.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("LionPit")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "LionPit"
	folder.Parent = arenas
	local undo: { () -> () } = {}
	local ok, result = pcall(play, ctx, folder, undo)
	if not ok then
		warn("Lion Pit error: " .. tostring(result))
	end
	folder:Destroy()
	for i = #undo, 1, -1 do
		undo[i]()
	end
	return if ok then result else {}
end

return LionPit
