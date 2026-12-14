--!strict
-- BurningVillage (ModuleScript in ServerStorage > MiniGames)
-- A ring-shaped stone clock tower stands round the arena's lava pit, with a timber village of tall houses around
-- it. Players start in the streets and climb (ladders on the houses and on the tower).
-- When the clock strikes, the tower's four gates lift, the pit doors open and lava wells up out of the pit, then
-- floods the whole arena and keeps rising.
-- The houses are tall (up to 70 studs) and built from real physics pieces welded together on a stone footing.
-- They catch fire one after another: the walls of the ground floor burn and fall away one by one, starting on one
-- side, and when the last one goes the whole house above tips over that way and breaks apart as it falls.
-- Late in the round the clock tower starts crumbling from the bottom (its layers sink). Keep moving!
-- Touch the lava and you're out. Last player standing wins; at the time limit everyone still standing wins.
-- Everything is made by this script and removed after the round; the pit doors are closed again afterwards
-- (door code copied from SpinningCube / ChariotDodge). Server-only; no client script.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local BurningVillage = {}
BurningVillage.Name = "Burning Village"
BurningVillage.Description = "The clock strikes, the pit opens and lava floods the burning village! Climb the towering houses before they collapse!"

-- round
local COUNTDOWN = 3
local CLIMB_TIME = 8 -- seconds before the clock strikes
local ROUND_LIMIT = 150
local CHECK = 0.1
local DOOR_TIME = 2.5

-- lava
local LAVA_R = 218
local PIT_R = 108 -- the arena's lava pit (radius 109, lava at Y -40)
local PIT_LAVA_Y = -40
local PIT_FILL_TIME = 10 -- seconds for the lava to well up out of the pit to the arena floor
local LAVA_TOP = 50 -- above the arena floor, by the end of the round
local LAVA_KILL = 2

-- clock tower (a ring round the pit)
local TOWER_R = 114
local TOWER_T = 6
local TOWER_SEGMENTS = 48
local TOWER_LAYERS = 8
local LAYER_H = 5
local TOWER_CRUMBLE = 105 -- seconds after the clock strikes
local GATE_ANGLES = { 0, 90, 180, 270 }

-- houses
local STOREY_H = 5
local HOUSE_W = 17
local CLUSTERS = 10
local CLUSTER_R = 168
local CLUSTER_PITCH = 22 -- house width + a 5-stud alley
local MIN_STOREYS, MAX_STOREYS = 6, 14 -- 30 to 70 studs tall
local FIRST_FIRE, LAST_FIRE = 4, 115 -- seconds after the clock strikes
local SMOULDER = 1.5 -- seconds of fire before the first wall falls
local WALL_STEP_MIN, WALL_STEP_MAX = 0.45, 0.8 -- seconds between ground-floor walls burning away
local TOPPLE_SPIN = 0.7 -- how hard a collapsing house tips over (radians per second)
local BREAKUP_TIME = 3.5 -- seconds a collapsing house keeps breaking apart
local BREAKUP_STEP = 0.08
local WRECK_LIFE = 18 -- seconds before the wreckage is removed
local SINK_TIME = 0.6

local PLASTER = Color3.fromRGB(226, 212, 180)
local PLASTER_DARK = Color3.fromRGB(200, 182, 148)
local TIMBER = Color3.fromRGB(92, 62, 38)
local STONE = Color3.fromRGB(160, 150, 134)
local STONE_DARK = Color3.fromRGB(128, 120, 108)
local ROOF = Color3.fromRGB(150, 72, 44)
local GLASS = Color3.fromRGB(255, 200, 110)
local CHARRED = Color3.fromRGB(45, 32, 26)
local LAVA = Color3.fromRGB(255, 100, 20)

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

type DoorInfo = { door: Model, closed: CFrame, hinge: CFrame, axis: Vector3 }

local function worldBounds(model: Model): (Vector3, Vector3)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			local c, sz, cf = p.Position, p.Size, p.CFrame
			local e = Vector3.new(
				(math.abs(cf.RightVector.X) * sz.X + math.abs(cf.UpVector.X) * sz.Y + math.abs(cf.LookVector.X) * sz.Z) / 2,
				(math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) / 2,
				(math.abs(cf.RightVector.Z) * sz.X + math.abs(cf.UpVector.Z) * sz.Y + math.abs(cf.LookVector.Z) * sz.Z) / 2
			)
			mn = mn:Min(c - e)
			mx = mx:Max(c + e)
		end
	end
	return mn, mx
end

local function doorInfos(): { DoorInfo }
	local infos = {}
	for _, door in ipairs(getDoors()) do
		local closed = door:GetAttribute("ClosedPivot") :: CFrame
		door:PivotTo(closed)
		local mn, mx = worldBounds(door)
		local centre = (mn + mx) / 2
		local out = Vector3.new(centre.X, 0, centre.Z)
		out = out.Magnitude > 0.1 and out.Unit or Vector3.new(1, 0, 0)
		local reach = -math.huge
		for _, x in ipairs({ mn.X, mx.X }) do
			for _, z in ipairs({ mn.Z, mx.Z }) do
				reach = math.max(reach, out:Dot(Vector3.new(x, 0, z)))
			end
		end
		local hingePos = out * reach + Vector3.new(0, mx.Y, 0)
		table.insert(infos, { door = door, closed = closed, hinge = CFrame.new(hingePos), axis = out:Cross(Vector3.yAxis) })
	end
	return infos
end

local function placeTrapDoors(infos: { DoorInfo }, amount: number)
	for _, d in ipairs(infos) do
		local swing = math.clamp(amount * 2, 0, 1)
		local sink = math.clamp(amount * 2 - 1, 0, 1)
		local rot = d.hinge * CFrame.fromAxisAngle(d.axis, math.rad(90) * (swing * swing)) * d.hinge:Inverse()
		d.door:PivotTo((rot * d.closed) - Vector3.new(0, 70 * sink * sink, 0))
	end
end

local function moveTrapDoors(infos: { DoorInfo }, open: boolean, seconds: number)
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		local t = i / steps
		placeTrapDoors(infos, open and t or (1 - t))
		task.wait(1 / 30)
	end
	if not open then
		for _, d in ipairs(infos) do
			d.door:PivotTo(d.closed)
		end
	end
end

-- ===== structures that burn (or crumble) from the bottom, piece by piece =====
-- layers[1] is the bottom. Each layer is a list of pieces; the last piece listed falls last (the floor).
type Structure = {
	name: string,
	layers: { { BasePart } },
	layerH: number,
	fireAt: number,
	step: number,
	perStep: number,
	next: number,
	burning: boolean,
	fireHolder: BasePart?,
	crumble: boolean, -- stone: dust instead of fire
}

local function newStructure(name: string, layerH: number): Structure
	return { name = name, layers = {}, layerH = layerH, fireAt = math.huge, step = 0.3, perStep = 1, next = 0, burning = false, fireHolder = nil, crumble = false }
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
	local wall = if rng:NextNumber() < 0.5 then PLASTER else PLASTER_DARK
	local ladderX = if rng:NextNumber() < 0.5 then -1 else 1
	local wallH = STOREY_H - 1
	local footing = part(m, "Footing", Vector3.new(HOUSE_W + 1, 1, HOUSE_W + 1), base * CFrame.new(0, -0.45, 0), STONE_DARK, Enum.Material.Cobblestone)
	local below: BasePart = footing
	local ground: { BasePart } = {}
	local pieces: { BasePart } = {}
	for k = 1, storeys do
		local y0 = (k - 1) * STOREY_H
		local walls: { BasePart } = {}
		local function add(p: BasePart)
			table.insert(walls, p)
		end
		-- front: two panels, a window (the door on the ground floor) and a header
		local panelW = (HOUSE_W - 5) / 2
		for _, x in ipairs({ -1, 1 }) do
			add(part(m, "Wall", Vector3.new(panelW, wallH, 1), base * CFrame.new(x * (2.5 + panelW / 2), y0 + wallH / 2, -(half - 0.5)), wall, Enum.Material.Plaster))
		end
		if k > 1 then
			local glass = part(m, "Window", Vector3.new(5, 2.4, 0.5), base * CFrame.new(0, y0 + 1.6, -(half - 0.5)), GLASS, Enum.Material.Neon)
			glass.Transparency = 0.25
			add(glass)
		end
		add(part(m, "Header", Vector3.new(5, 1.2, 1), base * CFrame.new(0, y0 + wallH - 0.6, -(half - 0.5)), TIMBER, Enum.Material.Wood))
		-- back and sides
		add(part(m, "Wall", Vector3.new(HOUSE_W, wallH, 1), base * CFrame.new(0, y0 + wallH / 2, half - 0.5), if k % 2 == 0 then wall else TIMBER, if k % 2 == 0 then Enum.Material.Plaster else Enum.Material.WoodPlanks))
		for _, x in ipairs({ -1, 1 }) do
			add(part(m, "Wall", Vector3.new(1, wallH, HOUSE_W - 2), base * CFrame.new(x * (half - 0.5), y0 + wallH / 2, 0), if k % 2 == 0 then TIMBER else wall, if k % 2 == 0 then Enum.Material.WoodPlanks else Enum.Material.Plaster))
		end
		-- this storey's piece of ladder, outside one side wall
		add(truss(m, Vector3.new(2, STOREY_H, 2), base * CFrame.new(ladderX * (half + 1), y0 + STOREY_H / 2, 0)))
		-- the floor above (the roof on the top storey)
		local slab = part(m, "Floor", Vector3.new(HOUSE_W, 1, HOUSE_W), base * CFrame.new(0, y0 + STOREY_H - 0.5, 0), if k == storeys then ROOF else TIMBER, if k == storeys then Enum.Material.Slate else Enum.Material.WoodPlanks)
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
	-- a parapet and a chimney on the roof
	local topY = storeys * STOREY_H
	for _, z in ipairs({ -1, 1 }) do
		local pp = part(m, "Parapet", Vector3.new(HOUSE_W, 1, 0.8), base * CFrame.new(0, topY + 0.5, z * (half - 0.4)), ROOF, Enum.Material.Slate)
		weld(pp, below)
		table.insert(pieces, pp)
	end
	local chimney = part(m, "Chimney", Vector3.new(2.5, 3.5, 2.5), base * CFrame.new(-ladderX * (half - 3), topY + 1.75, half - 3), STONE, Enum.Material.Brick)
	weld(chimney, below)
	table.insert(pieces, chimney)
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
	return { model = m, centre = c, ground = ground, pieces = pieces, lean = lean, fireAt = math.huge, step = 0.6, next = 0, state = "standing", fire = nil }
end

-- ===== the clock tower: a stone ring round the pit =====
type Clock = { face: BasePart, hour: BasePart, minute: BasePart }

local function buildTower(parent: Instance, floorY: number): (Structure, { BasePart }, { Clock })
	local m = Instance.new("Model")
	m.Name = "ClockTower"
	m.Parent = parent
	local s = newStructure("ClockTower", LAYER_H)
	s.crumble = true
	s.perStep = 1
	s.step = 0.15
	local gates: { BasePart } = {}
	local clocks: { Clock } = {}
	local segAngle = 360 / TOWER_SEGMENTS
	local len = 2 * (TOWER_R + TOWER_T / 2) * math.sin(math.rad(segAngle / 2)) + 0.4
	local function isGate(deg: number): boolean
		for _, g in ipairs(GATE_ANGLES) do
			local d = math.abs((deg - g + 180) % 360 - 180)
			if d < segAngle * 0.6 then
				return true
			end
		end
		return false
	end
	for k = 1, TOWER_LAYERS do
		local pieces: { BasePart } = {}
		local y = floorY + (k - 0.5) * LAYER_H
		for i = 0, TOWER_SEGMENTS - 1 do
			local deg = (i + 0.5) * segAngle
			if not (k <= 2 and isGate(deg)) then
				local a = math.rad(deg)
				local pos = Vector3.new(math.cos(a) * TOWER_R, y, math.sin(a) * TOWER_R)
				local cf = CFrame.lookAt(pos, Vector3.new(0, y, 0))
				table.insert(pieces, part(m, "Stone", Vector3.new(len, LAYER_H, TOWER_T), cf, if (i + k) % 2 == 0 then STONE else STONE_DARK, Enum.Material.Cobblestone))
			end
		end
		-- ladders up the outside, half-way between the gates
		for _, g in ipairs(GATE_ANGLES) do
			local a = math.rad(g + 45)
			local pos = Vector3.new(math.cos(a) * (TOWER_R + TOWER_T / 2 + 1), y, math.sin(a) * (TOWER_R + TOWER_T / 2 + 1))
			table.insert(pieces, truss(m, Vector3.new(2, LAYER_H, 2), CFrame.lookAt(pos, Vector3.new(0, y, 0))))
		end
		-- the top: battlements on the outer edge and four clock turrets over the gates
		if k == TOWER_LAYERS then
			local top = floorY + TOWER_LAYERS * LAYER_H
			for i = 0, TOWER_SEGMENTS - 1, 2 do
				local a = math.rad((i + 0.5) * segAngle)
				local pos = Vector3.new(math.cos(a) * (TOWER_R + TOWER_T / 2 - 0.6), top + 1.5, math.sin(a) * (TOWER_R + TOWER_T / 2 - 0.6))
				table.insert(pieces, part(m, "Merlon", Vector3.new(len * 0.6, 3, 1.2), CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)), STONE, Enum.Material.Cobblestone))
			end
			for _, g in ipairs(GATE_ANGLES) do
				local a = math.rad(g)
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				local c = out * TOWER_R + Vector3.new(0, top + 6, 0)
				local cf = CFrame.lookAt(c, c - out) -- -Z faces the middle, +Z faces out
				table.insert(pieces, part(m, "Turret", Vector3.new(16, 12, TOWER_T + 2), cf, STONE_DARK, Enum.Material.Cobblestone))
				table.insert(pieces, part(m, "TurretRoof", Vector3.new(18, 1.5, TOWER_T + 4), cf * CFrame.new(0, 6.75, 0), Color3.fromRGB(60, 80, 110), Enum.Material.Slate))
				-- the clock face on the outside, with two hands
				local faceCF = cf * CFrame.new(0, 0, (TOWER_T + 2) / 2 + 0.2) * CFrame.Angles(0, math.rad(90), 0)
				local face = part(m, "ClockFace", Vector3.new(0.4, 10, 10), faceCF, Color3.fromRGB(240, 232, 205), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
				face.CanCollide = false
				local rim = part(m, "ClockRim", Vector3.new(0.3, 11, 11), faceCF * CFrame.new(0.1, 0, 0), Color3.fromRGB(190, 150, 60), Enum.Material.Metal, Enum.PartType.Cylinder)
				rim.CanCollide = false
				local hour = part(m, "HourHand", Vector3.new(0.3, 2.8, 0.5), faceCF, Color3.fromRGB(20, 20, 20), Enum.Material.Metal)
				local minute = part(m, "MinuteHand", Vector3.new(0.3, 4.2, 0.35), faceCF, Color3.fromRGB(20, 20, 20), Enum.Material.Metal)
				hour.CanCollide = false
				minute.CanCollide = false
				for _, p in ipairs({ face, rim, hour, minute }) do
					table.insert(pieces, p)
				end
				table.insert(clocks, { face = face, hour = hour, minute = minute })
			end
		end
		table.insert(s.layers, pieces)
	end
	-- the four gates: iron portcullises filling the gaps in the bottom two layers
	for _, g in ipairs(GATE_ANGLES) do
		local a = math.rad(g)
		local pos = Vector3.new(math.cos(a) * TOWER_R, floorY + LAYER_H, math.sin(a) * TOWER_R)
		local gate = part(m, "Gate", Vector3.new(len + 1, LAYER_H * 2, 1.5), CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)), Color3.fromRGB(50, 50, 56), Enum.Material.DiamondPlate)
		table.insert(gates, gate)
		table.insert(s.layers[2], 1, gate) -- the gates come down with the second layer when the tower crumbles
	end
	return s, gates, clocks
end

-- clock hands: minute hand at an angle (degrees, 0 = 12 o'clock), hour hand at a twelfth of it
local function setClock(c: Clock, minuteDeg: number)
	local cf = c.face.CFrame
	for _, pair in ipairs({ { c.minute, minuteDeg, 2.1 }, { c.hour, minuteDeg / 12 + 300, 1.4 } }) do
		local hand = pair[1] :: BasePart
		local deg = pair[2] :: number
		local reach = pair[3] :: number
		-- the face's -X axis points out of the clock; turn round that axis, hand extends along its own Y
		hand.CFrame = cf * CFrame.new(-0.35, 0, 0) * CFrame.Angles(math.rad(deg), 0, 0) * CFrame.new(0, reach, 0)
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
	local rng = Random.new(1666)
	local structures: { Structure } = {}
	local tower, gates, clocks = buildTower(folder, floorY)
	tower.fireAt = TOWER_CRUMBLE
	table.insert(structures, tower)
	local spots: { Vector3 } = {}
	local houses: { House } = {}
	for c = 0, CLUSTERS - 1 do
		-- a block of four houses (2 x 2) with narrow alleys between them
		local a = math.rad(18 + c * 360 / CLUSTERS)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local side = Vector3.new(-out.Z, 0, out.X)
		local centre = out * CLUSTER_R + Vector3.new(0, floorY, 0)
		for _, ox in ipairs({ -0.5, 0.5 }) do
			for _, oy in ipairs({ -0.5, 0.5 }) do
				local pos = centre + side * (ox * CLUSTER_PITCH) + out * (oy * CLUSTER_PITCH)
				local h = buildHouse(folder, CFrame.lookAt(pos, pos - out), rng:NextInteger(MIN_STOREYS, MAX_STOREYS), rng)
				h.fireAt = FIRST_FIRE + rng:NextNumber() * (LAST_FIRE - FIRST_FIRE)
				h.step = WALL_STEP_MIN + rng:NextNumber() * (WALL_STEP_MAX - WALL_STEP_MIN)
				table.insert(houses, h)
			end
		end
		table.insert(spots, centre + Vector3.new(0, 3.5, 0)) -- where the alleys cross
		table.insert(spots, centre - out * (CLUSTER_PITCH + 3) + Vector3.new(0, 3.5, 0))
		local between = math.rad(c * 360 / CLUSTERS)
		table.insert(spots, Vector3.new(math.cos(between) * CLUSTER_R, floorY + 3.5, math.sin(between) * CLUSTER_R))
	end

	-- the lava: one part that wells up in the pit, one that floods the arena (the map's own lava is not touched)
	local pitLava = part(folder, "PitLava", Vector3.new(0.2, PIT_R * 2, PIT_R * 2), CFrame.new(0, PIT_LAVA_Y, 0) * CFrame.Angles(0, 0, math.rad(90)), LAVA, Enum.Material.Neon, Enum.PartType.Cylinder)
	pitLava.CanCollide = false
	pitLava.CanQuery = false
	pitLava.Transparency = 1
	local lava = part(folder, "RisingLava", Vector3.new(0.2, LAVA_R * 2, LAVA_R * 2), CFrame.new(0, floorY - 1, 0) * CFrame.Angles(0, 0, math.rad(90)), LAVA, Enum.Material.Neon, Enum.PartType.Cylinder)
	lava.CanCollide = false
	lava.CanQuery = false
	lava.Transparency = 1
	local pitLevel, lavaLevel = PIT_LAVA_Y, floorY - 2
	local function setPitLava(level: number)
		pitLevel = level
		local h = math.max(0.2, level - PIT_LAVA_Y)
		pitLava.Transparency = 0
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
	local function lavaAt(p: Vector3): number
		if Vector3.new(p.X, 0, p.Z).Magnitude < PIT_R then
			return math.max(pitLevel, lavaLevel)
		end
		return lavaLevel
	end

	-- ===== burning =====
	local function embers(pos: Vector3, stone: boolean)
		local holder = part(fx, "Embers", Vector3.one, CFrame.new(pos), LAVA, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		if stone then
			e.Color = ColorSequence.new(Color3.fromRGB(170, 160, 145))
			e.Size = NumberSequence.new(2, 4)
			e.Transparency = NumberSequence.new(0.3, 1)
			e.Speed = NumberRange.new(3, 8)
		else
			e.Color = ColorSequence.new(Color3.fromRGB(255, 160, 40), Color3.fromRGB(120, 30, 10))
			e.LightEmission = 1
			e.Size = NumberSequence.new(0.7, 0.1)
			e.Speed = NumberRange.new(6, 14)
		end
		e.Lifetime = NumberRange.new(0.8, 1.5)
		e.SpreadAngle = Vector2.new(70, 70)
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0
		e.Parent = holder
		e:Emit(if stone then 12 else 18)
		Debris:AddItem(holder, 2)
	end

	local function ignite(s: Structure)
		s.burning = true
		local bottom = s.layers[1]
		if not bottom or #bottom == 0 then
			return
		end
		-- the fire burns at the base of the structure (where each new bottom storey arrives)
		local floorPiece = bottom[#bottom]
		local pos = floorPiece.Position
		local holder = part(fx, "FireAt", Vector3.new(2, 2, 2), CFrame.new(pos.X, floorY + 2, pos.Z), LAVA, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		if s.crumble then
			local dust = Instance.new("Smoke")
			dust.Color = Color3.fromRGB(150, 140, 125)
			dust.Opacity = 0.25
			dust.RiseVelocity = 4
			dust.Size = 12
			dust.Parent = holder
		else
			local f = Instance.new("Fire")
			f.Size = 16
			f.Heat = 22
			f.Color = Color3.fromRGB(255, 120, 30)
			f.SecondaryColor = Color3.fromRGB(255, 220, 60)
			f.Parent = holder
			local smoke = Instance.new("Smoke")
			smoke.Color = Color3.fromRGB(55, 50, 46)
			smoke.Opacity = 0.35
			smoke.RiseVelocity = 9
			smoke.Size = 7
			smoke.Parent = holder
		end
		s.fireHolder = holder
	end

	-- knock one piece off the bottom layer; when the layer is empty, everything above drops a layer
	local function burnPiece(s: Structure)
		local bottom = s.layers[1]
		if not bottom then
			return
		end
		if #bottom > 0 then
			-- random pieces first, the floor (listed last) at the very end
			local i = if #bottom > 1 then math.random(1, #bottom - 1) else 1
			local p = table.remove(bottom, i) :: BasePart
			if not s.crumble then
				p.Color = CHARRED
				p.Material = Enum.Material.Slate
			end
			p.Anchored = false
			p.CanCollide = true
			local out = Vector3.new(p.Position.X, 0, p.Position.Z)
			out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
			p.AssemblyLinearVelocity = out * (4 + math.random() * 6) + Vector3.new(math.random() * 4 - 2, 4, math.random() * 4 - 2)
			if math.random() < 0.35 then
				embers(p.Position, s.crumble)
			end
			Debris:AddItem(p, 5)
		end
		if #bottom == 0 then
			table.remove(s.layers, 1)
			local info = TweenInfo.new(SINK_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			for _, layer in ipairs(s.layers) do
				for _, p in ipairs(layer) do
					if p.Parent then
						TweenService:Create(p, info, { CFrame = p.CFrame - Vector3.new(0, s.layerH, 0) }):Play()
					end
				end
			end
			if #s.layers == 0 and s.fireHolder then
				s.fireHolder:Destroy()
				s.fireHolder = nil
			end
		end
	end

	-- ===== houses: the ground floor burns away, then the house tips over and breaks up =====
	local function igniteHouse(h: House)
		h.state = "burning"
		local holder = part(fx, "FireAt", Vector3.new(2, 2, 2), CFrame.new(h.centre + Vector3.new(0, 2, 0)), LAVA, Enum.Material.SmoothPlastic)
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
		p.AssemblyLinearVelocity += out * speed + Vector3.new(math.random() * 4 - 2, math.random() * 3, math.random() * 4 - 2)
		p.AssemblyAngularVelocity += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 4
	end

	local function collapse(h: House)
		h.state = "collapsed"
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
		embers(h.centre + Vector3.new(0, 4, 0), false)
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
							embers(p.Position, false)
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

	-- one ground-floor wall burns away (the lean side first); when they're all gone the house comes down
	local function burnWall(h: House)
		local p = table.remove(h.ground, 1)
		if p then
			breakOff(p, h.centre, 6)
			embers(p.Position, false)
		end
		if #h.ground == 0 then
			collapse(h)
		end
	end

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
	for _, c in ipairs(clocks) do
		setClock(c, 0)
	end

	-- ===== the round =====
	local doors = doorInfos()
	local pitOpened = false
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("The village sleeps... " .. i)
			task.wait(1)
		end
		-- climb while the clock counts down (the minute hand sweeps round to twelve)
		local c0 = os.clock()
		while os.clock() - c0 < CLIMB_TIME do
			local k = (os.clock() - c0) / CLIMB_TIME
			for _, c in ipairs(clocks) do
				setClock(c, 360 * k)
			end
			ctx.SetStatus(string.format("CLIMB! When the clock strikes, the pit opens... %d", math.ceil(CLIMB_TIME - (os.clock() - c0))))
			task.wait(0.1)
		end
		for _, c in ipairs(clocks) do
			setClock(c, 0)
		end
		-- the clock strikes: gates up, pit open, lava wells up
		ctx.SetStatus("The clock strikes! The pit is open and the lava is coming!")
		for _, g in ipairs(gates) do
			TweenService:Create(g, TweenInfo.new(DOOR_TIME, Enum.EasingStyle.Quad), { CFrame = g.CFrame + Vector3.new(0, LAYER_H * 2 - 0.5, 0) }):Play()
		end
		pitOpened = true
		setPitOpen(true)
		task.spawn(moveTrapDoors, doors, true, DOOR_TIME)
		setPitLava(PIT_LAVA_Y)
		local t0 = os.clock()
		local news, newsUntil = "", 0
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			-- lava: up out of the pit to the floor, then over the whole arena
			if t < PIT_FILL_TIME then
				setPitLava(PIT_LAVA_Y + (floorY + 0.5 - PIT_LAVA_Y) * (t / PIT_FILL_TIME))
			else
				setPitLava(floorY + 0.5)
				local k = math.clamp((t - PIT_FILL_TIME) / (ROUND_LIMIT - PIT_FILL_TIME), 0, 1)
				setLava(floorY - 1 + (LAVA_TOP + 1) * k)
			end
			-- the clock keeps ticking (one turn of the minute hand per minute)
			for _, c in ipairs(clocks) do
				if c.face.Parent and c.face.Anchored then
					setClock(c, (math.floor(t) * 6) % 360)
				end
			end
			-- burning houses
			for _, h in ipairs(houses) do
				if h.state == "standing" and t >= h.fireAt then
					igniteHouse(h)
					h.next = t + SMOULDER
				elseif h.state == "burning" and t >= h.next then
					burnWall(h)
					h.next = t + h.step
				end
			end
			-- the crumbling tower
			for _, s in ipairs(structures) do
				if #s.layers > 0 then
					if not s.burning and t >= s.fireAt then
						ignite(s)
						s.next = t + 1
					elseif s.burning and t >= s.next then
						for _ = 1, s.perStep do
							burnPiece(s)
						end
						s.next = t + s.step
					end
				end
			end
			-- the lava
			local left = 0
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and root.Position.Y < lavaAt(root.Position) + LAVA_KILL then
					embers(root.Position, false)
					news = player.Name .. " fell into the lava!"
					newsUntil = os.clock() + 2
					ctx.Eliminate(player)
				else
					left += 1
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need then
				break
			end
			if os.clock() < newsUntil then
				ctx.SetStatus(news)
			elseif t < PIT_FILL_TIME then
				ctx.SetStatus("The lava is welling up out of the pit! Get high!")
			else
				ctx.SetStatus(string.format("The village burns! Climb high! | %d left | %ds", left, math.max(0, math.ceil(ROUND_LIMIT - t))))
			end
			task.wait(CHECK)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
		if #winners == 1 then
			ctx.SetStatus(winners[1].Name .. " survived the burning village and wins!")
		elseif #winners > 1 then
			ctx.SetStatus(#winners .. " survivors escaped the flames!")
		end
	end)
	if not ok then
		warn("Burning Village error: " .. tostring(err))
	end

	-- after everyone has been moved out: lower the lava, close the pit, clear the village
	task.delay(0.5, function()
		local from, fromPit = lavaLevel, pitLevel
		local d0 = os.clock()
		while os.clock() - d0 < 3 do
			local k = (os.clock() - d0) / 3
			setLava(from + (floorY - 2 - from) * k)
			setPitLava(fromPit + (PIT_LAVA_Y - fromPit) * k)
			task.wait()
		end
		folder:Destroy()
		if pitOpened then
			moveTrapDoors(doors, false, 3)
			setPitOpen(false)
		end
	end)
	return winners
end

return BurningVillage
