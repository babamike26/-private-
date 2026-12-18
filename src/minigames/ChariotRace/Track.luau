--!strict
-- ChariotRace.Track (child module of ChariotRace)
-- The race course: one big ring round the open pit in the middle of the arena. The pit doors slide apart
-- (like Lava Rising) and the pit is full of water, level with the sand. All geometry is flat (X/Z); the sand
-- top is ctx.FloorY.
--
-- Track coordinates:
--   s  distance along the centre line, 0 .. LENGTH. s = 0 is the start/finish line in front of the
--      Emperor's Box (+Z side). The race runs counter-clockwise, toward -X at the line.
--   d  sideways offset from the centre line. d < 0 is toward the pool, d > 0 toward the arena wall.
--      The racing surface is -HALF_WIDTH .. +HALF_WIDTH.
--
-- Layout: the pool is r 0 .. PIT_R (109). The track is the whole arena floor, r 111 .. 218 (the arena wall is at r 220).

local Track = {}

Track.PIT_R = 109 -- the pit under the pit doors
Track.RADIUS = 164.5 -- centre-line radius of the ring
Track.HALF_WIDTH = 53.5 -- half the width of the racing surface
Track.LENGTH = 2 * math.pi * Track.RADIUS -- about 1034 studs

local PIT_R = Track.PIT_R
local R = Track.RADIUS
local W = Track.HALF_WIDTH
local L = Track.LENGTH

local STONE = Color3.fromRGB(205, 195, 175)
local MARBLE = Color3.fromRGB(235, 230, 220)
local BRONZE = Color3.fromRGB(170, 120, 55)
local GOLD = Color3.fromRGB(212, 175, 55)
local WOOD = Color3.fromRGB(110, 70, 40)
local RED = Color3.fromRGB(170, 30, 30)
local WATER = Color3.fromRGB(70, 150, 190)
local DEEP = Color3.fromRGB(22, 70, 105)
local UP = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder upright

local function wrap(s: number): number
	return s % L
end
Track.wrap = wrap

-- signed shortest step from s0 to s1 along the track (-L/2 .. L/2)
function Track.delta(s0: number, s1: number): number
	local ds = (s1 - s0) % L
	if ds > L / 2 then
		ds -= L
	end
	return ds
end

-- centre-line point (y = 0), unit tangent (direction of travel) and unit outward normal at s
function Track.frame(s: number): (Vector3, Vector3, Vector3)
	local phi = math.pi / 2 + s / R
	local n = Vector3.new(math.cos(phi), 0, math.sin(phi))
	return n * R, Vector3.new(-n.Z, 0, n.X), n
end

-- world point (y = 0) at track coordinates (s, d)
function Track.point(s: number, d: number): Vector3
	local p, _, n = Track.frame(s)
	return p + n * d
end

-- track coordinates of a world point: s, d, unit tangent, unit outward normal
function Track.project(pos: Vector3): (number, number, Vector3, Vector3)
	local x, z = pos.X, pos.Z
	local dist = math.sqrt(x * x + z * z)
	local n = if dist > 1e-6 then Vector3.new(x / dist, 0, z / dist) else Vector3.new(0, 0, 1)
	local phi = math.atan2(n.Z, n.X)
	return wrap((phi - math.pi / 2) * R), dist - R, Vector3.new(-n.Z, 0, n.X), n
end

-- The ring is one long, even bend: there are no separate turns to brake for.
function Track.inTurn(_s: number, _lead: number?): boolean
	return false
end

-- ===== building =====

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
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
Track.part = part

-- a wall that follows the track at offset d, made of straight pieces about `step` studs long
local function edgeWall(
	parent: Instance,
	name: string,
	d: number,
	floorY: number,
	height: number,
	thick: number,
	color: Color3,
	mat: Enum.Material,
	step: number
)
	local count = math.ceil(L / step)
	for i = 0, count - 1 do
		local a = Track.point(i * L / count, d)
		local b = Track.point((i + 1) * L / count, d)
		local mid = (a + b) / 2
		local len = (b - a).Magnitude + thick * 0.6
		part(
			parent,
			name,
			Vector3.new(thick, height, len),
			CFrame.lookAt(mid, b) + Vector3.new(0, floorY + height / 2, 0),
			color,
			mat
		)
	end
end

export type Built = {
	model: Model,
	island: Model, -- the fountain and statue; Track.pit raises and lowers it
	setLap: (lap: number, laps: number, leader: string?) -> (), -- lap boards; lap > laps means the race is won
	gates: { Part }, -- starting gate bars, dropped at the start
}

-- builds the course into `parent` (workspace.Arenas).
function Track.build(parent: Instance, floorY: number): Built
	local model = Instance.new("Model")
	model.Name = "Circus"

	-- no fences: a low marble rim at the water's edge; the arena wall is the outer edge
	edgeWall(model, "PoolRim", PIT_R + 1 - R, floorY, 1.2, 2, MARBLE, Enum.Material.Marble, 9)

	-- an island in the middle of the pool with the fountain, the lap board and the statue
	local island = Instance.new("Model")
	island.Name = "Island"
	island.Parent = model
	part(
		island,
		"IslandBase",
		Vector3.new(60, 30, 30),
		CFrame.new(0, floorY - 28.5, 0) * UP,
		STONE,
		Enum.Material.Limestone,
		Enum.PartType.Cylinder
	)
	part(
		island,
		"IslandTop",
		Vector3.new(0.8, 26, 26),
		CFrame.new(0, floorY + 1.9, 0) * UP,
		MARBLE,
		Enum.Material.Marble,
		Enum.PartType.Cylinder
	)
	-- the fountain: two marble tiers with a bowl of water, jets round the bowl, and a marble statue on top
	local function drum(name: string, radius: number, y0: number, y1: number, color: Color3, mat: Enum.Material): Part
		return part(
			island,
			name,
			Vector3.new(y1 - y0, radius * 2, radius * 2),
			CFrame.new(0, floorY + (y0 + y1) / 2, 0) * UP,
			color,
			mat,
			Enum.PartType.Cylinder
		)
	end
	drum("FountainStep", 10, 2.3, 4.3, MARBLE, Enum.Material.Marble)
	drum("FountainDrum", 7, 4.3, 9.3, STONE, Enum.Material.Marble)
	drum("FountainBowl", 11, 9.3, 10.8, MARBLE, Enum.Material.Marble)
	local bowlWater = drum("BowlWater", 10, 10.8, 11.1, WATER, Enum.Material.Glass)
	bowlWater.Transparency = 0.3
	drum("FountainColumn", 4, 10.8, 16.3, MARBLE, Enum.Material.Marble)
	drum("GoldBand", 4.3, 15.5, 16.3, GOLD, Enum.Material.Metal)
	-- the lap board: a block under the statue with the leader's lap on all four sides
	local boards: { TextLabel } = {}
	local function face(on: BasePart, side: Enum.NormalId)
		local gui = Instance.new("SurfaceGui")
		gui.Face = side
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.LightInfluence = 0
		gui.Brightness = 1.4
		local back = Instance.new("Frame")
		back.Size = UDim2.fromScale(1, 1)
		back.BackgroundColor3 = Color3.fromRGB(95, 16, 20)
		back.BorderSizePixel = 0
		back.Parent = gui
		local edge = Instance.new("UIStroke")
		edge.Color = GOLD
		edge.Thickness = 8
		edge.Parent = back
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(0.92, 0.84)
		label.Position = UDim2.fromScale(0.04, 0.08)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Bodoni
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 214, 110)
		label.Text = ""
		label.Parent = back
		gui.Parent = on
		table.insert(boards, label)
	end
	local block =
		part(island, "LapBoard", Vector3.new(20, 10, 20), CFrame.new(0, floorY + 21.3, 0), MARBLE, Enum.Material.Marble)
	for _, side in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		face(block, side)
	end
	part(island, "BoardCap", Vector3.new(21.5, 0.8, 21.5), CFrame.new(0, floorY + 26.7, 0), GOLD, Enum.Material.Metal)
	part(island, "BoardFoot", Vector3.new(21.5, 0.8, 21.5), CFrame.new(0, floorY + 15.9, 0), GOLD, Enum.Material.Metal)
	local STATUE_FEET = floorY + 27.1
	for k = 0, 7 do
		local deg = 22.5 + k * 45
		local a = math.rad(deg)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local nozzle = part(
			island,
			"Jet",
			Vector3.new(0.6, 0.6, 0.6),
			CFrame.lookAt(out * 10.6 + Vector3.new(0, floorY + 11, 0), out * 30 + Vector3.new(0, floorY + 26, 0)),
			GOLD,
			Enum.Material.Metal
		)
		local jet = Instance.new("ParticleEmitter")
		jet.EmissionDirection = Enum.NormalId.Front
		jet.Speed = NumberRange.new(26, 30)
		jet.Acceleration = Vector3.new(0, -38, 0)
		jet.Lifetime = NumberRange.new(1.5, 1.8)
		jet.Rate = 45
		jet.SpreadAngle = Vector2.new(3, 3)
		jet.Color = ColorSequence.new(Color3.fromRGB(225, 242, 255))
		jet.LightEmission = 0.3
		jet.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 1.8) })
		jet.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.9) })
		jet.Parent = nozzle
	end

	-- The statue: a robed goddess in white marble, facing the Emperor's Box. She holds a gilded torch high in
	-- one hand and pours water from an urn with the other. Built from rounded parts (drums, balls, rods).
	local WHITE = Color3.fromRGB(244, 242, 236)
	local K = 1.15 -- scale: she stands about 50 studs tall
	local function at(x: number, y: number, z: number): Vector3
		return Vector3.new(x * K, STATUE_FEET + y * K, z * K)
	end
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3?, shape: Enum.PartType?): Part
		local p = part(island, name, size * K, cf, color or WHITE, Enum.Material.Marble, shape)
		if color == GOLD then
			p.Material = Enum.Material.Metal
		else
			p.Reflectance = 0.04
		end
		return p
	end
	local function ring(name: string, radius: number, y0: number, y1: number, color: Color3?)
		piece(name, Vector3.new(y1 - y0, radius * 2, radius * 2), CFrame.new(at(0, (y0 + y1) / 2, 0)) * UP, color, Enum.PartType.Cylinder)
	end
	local function ball(name: string, d: number, x: number, y: number, z: number, color: Color3?): Part
		return piece(name, Vector3.new(d, d, d), CFrame.new(at(x, y, z)), color, Enum.PartType.Ball)
	end
	local function rod(name: string, a: Vector3, b: Vector3, radius: number, color: Color3?)
		piece(
			name,
			Vector3.new((b - a).Magnitude / K, radius * 2, radius * 2),
			CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0),
			color,
			Enum.PartType.Cylinder
		)
	end
	-- robe: a hem and a stack of drums that narrows to the waist, so it reads as falling cloth
	ring("Hem", 5.3, 0, 1.2)
	for n = 0, 9 do
		local y0 = 1.2 + n * 2.1
		ring("Robe", 5.0 - n * 0.2, y0, y0 + 2.2)
	end
	ring("Sash", 3.35, 22.0, 23.0, GOLD)
	ring("Torso", 3.0, 23.0, 30.2)
	ball("Chest", 6.2, 0, 28.2, 0.5)
	-- cloak falling from the shoulders down the back
	piece("Cloak", Vector3.new(7.4, 27, 0.9), CFrame.new(at(0, 17.5, -3.6)) * CFrame.Angles(math.rad(-7), 0, 0))
	-- shoulders, neck, head, hair and a gold laurel wreath
	rod("Shoulders", at(-4.3, 30.4, 0), at(4.3, 30.4, 0), 1.6)
	ball("ShoulderL", 3.2, -4.3, 30.4, 0)
	ball("ShoulderR", 3.2, 4.3, 30.4, 0)
	ring("Neck", 1.15, 30.2, 33.2)
	ball("Head", 5.0, 0, 35.2, 0)
	ball("Hair", 5.0, 0, 35.6, -0.7)
	ball("HairBun", 2.8, 0, 36.4, -3.0)
	ring("Laurel", 2.75, 36.2, 36.8, GOLD)
	-- right arm raised with the torch
	local elbowR, handR = at(7.0, 34.0, 0.6), at(8.2, 40.5, 1.2)
	rod("UpperArmR", at(4.3, 30.4, 0), elbowR, 1.05)
	ball("ElbowR", 2.2, 7.0, 34.0, 0.6)
	rod("ForearmR", elbowR, handR, 0.95)
	ball("HandR", 2.0, 8.2, 40.5, 1.2)
	rod("TorchShaft", at(8.2, 38.5, 1.2), at(8.2, 45.5, 1.2), 0.55, GOLD)
	local cup = piece("TorchCup", Vector3.new(1.6, 3.4, 3.4), CFrame.new(at(8.2, 46.2, 1.2)) * UP, GOLD, Enum.PartType.Cylinder)
	local flame = ball("Flame", 2.6, 8.2, 47.8, 1.2, Color3.fromRGB(255, 170, 60))
	flame.Material = Enum.Material.Neon
	local fire = Instance.new("Fire")
	fire.Heat = 14
	fire.Size = 9
	fire.Parent = cup
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 190, 110)
	glow.Range = 60
	glow.Brightness = 1.6
	glow.Parent = flame
	-- left arm down and forward with the urn; water pours from it into the bowl
	local elbowL, handL = at(-6.2, 25.5, 1.0), at(-5.2, 22.5, 5.0)
	rod("UpperArmL", at(-4.3, 30.4, 0), elbowL, 1.05)
	ball("ElbowL", 2.2, -6.2, 25.5, 1.0)
	rod("ForearmL", elbowL, handL, 0.95)
	ball("Urn", 4.4, -5.0, 22.2, 6.6)
	rod("UrnNeck", at(-5.0, 22.0, 7.6), at(-5.0, 20.4, 9.6), 1.0)
	rod("UrnLip", at(-5.0, 20.5, 9.5), at(-5.0, 20.0, 10.1), 1.5, GOLD)
	local spout = part(island, "UrnSpout", Vector3.new(0.4, 0.4, 0.4), CFrame.new(at(-5.0, 20.0, 10.2)) * CFrame.Angles(math.rad(180), 0, 0), WHITE, Enum.Material.Marble)
	spout.Transparency = 1
	local pour = Instance.new("ParticleEmitter")
	pour.EmissionDirection = Enum.NormalId.Top
	pour.Speed = NumberRange.new(4, 6)
	pour.Acceleration = Vector3.new(0, -40, 4)
	pour.Lifetime = NumberRange.new(1.2, 1.4)
	pour.Rate = 60
	pour.SpreadAngle = Vector2.new(4, 4)
	pour.Color = ColorSequence.new(Color3.fromRGB(215, 238, 255))
	pour.LightEmission = 0.3
	pour.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 1.6) })
	pour.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.9) })
	pour.Parent = spout
	-- start / finish line from the water's edge to the arena wall, with a post each end and a banner over it
	local line, tangent = Track.frame(0)
	part(
		model,
		"FinishLine",
		Vector3.new(1.5, 0.2, 2 * W),
		CFrame.lookAt(line, line + tangent) * CFrame.Angles(0, math.pi / 2, 0) + Vector3.new(0, floorY + 0.05, 0),
		MARBLE,
		Enum.Material.SmoothPlastic
	)
	for _, d in ipairs({ -W - 0.5, W + 1 }) do
		local p = Track.point(0, d)
		part(
			model,
			"FinishPost",
			Vector3.new(2, 24, 2),
			CFrame.new(p + Vector3.new(0, floorY + 12, 0)),
			MARBLE,
			Enum.Material.Marble
		)
	end
	local a, b = Track.point(0, -W - 0.5), Track.point(0, W + 1)
	part(
		model,
		"FinishBanner",
		Vector3.new(0.3, 5, (b - a).Magnitude),
		CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, floorY + 21, 0),
		RED,
		Enum.Material.Fabric
	)

	-- a big lap board in the middle of the banner, readable from both sides
	local sign = part(
		model,
		"FinishBoard",
		Vector3.new(0.8, 11, 46),
		CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, floorY + 22, 0),
		GOLD,
		Enum.Material.Metal
	)
	face(sign, Enum.NormalId.Left)
	face(sign, Enum.NormalId.Right)

	local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }
	local function setLap(lap: number, laps: number, leader: string?)
		local text: string
		local color = Color3.fromRGB(255, 214, 110)
		if lap > laps then
			text = "VICTORY"
			color = Color3.fromRGB(255, 255, 255)
		elseif lap == laps and laps > 1 then
			text = "FINAL LAP"
			color = Color3.fromRGB(255, 120, 90)
		else
			text = "LAP " .. (ROMAN[lap] or tostring(lap)) .. " OF " .. (ROMAN[laps] or tostring(laps))
		end
		if leader and leader ~= "" then
			text ..= "\n" .. leader
		end
		for _, label in ipairs(boards) do
			label.Text = text
			label.TextColor3 = color
		end
	end
	for _, label in ipairs(boards) do
		label.Text = "CHARIOT RACE"
	end

	-- starting gates (carceres): a bar across the track just behind the line; it drops at the start
	local gates: { Part } = {}
	local ga, gb = Track.point(-8, -W), Track.point(-8, W)
	table.insert(
		gates,
		part(
			model,
			"StartGate",
			Vector3.new(0.6, 1, (gb - ga).Magnitude),
			CFrame.lookAt((ga + gb) / 2, gb) + Vector3.new(0, floorY + 4, 0),
			RED,
			Enum.Material.Fabric
		)
	)
	for i = 0, 10 do
		local p = Track.point(-8, -W + i * W / 5)
		table.insert(
			gates,
			part(
				model,
				"GatePost",
				Vector3.new(1, 5, 1),
				CFrame.new(p + Vector3.new(0, floorY + 2.5, 0)),
				WOOD,
				Enum.Material.Wood
			)
		)
	end

	model.Parent = parent
	return { model = model, island = island, setLap = setLap, gates = gates }
end

-- ===== the pit: doors and water =====

local function getFloor(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

export type Pit = {
	attach: (island: Model) -> (), -- the fountain: starts lowered in the pit, out of sight
	open: (seconds: number) -> (), -- doors drop and slide apart, the water comes up, then the fountain rises
	close: (seconds: number) -> (), -- the fountain sinks first, then the doors close (0 = at once)
}

-- The same opening as Lava Rising: each door drops a little, then slides sideways under the sand
-- (ClosedPivot / SlideX / SlideDist attributes on PitDoorA and PitDoorB). The pit lava stays dark; a body of
-- water built here fills the pit instead.
function Track.pit(parent: Instance, floorY: number): Pit
	local floor = getFloor()
	local doors: { Model } = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end

	-- sand patterns lying over the pit would hang in the air: hidden for the round
	local hidden: { { inst: BasePart, transparency: number } } = {}
	local decor = floor and floor.Parent and (floor.Parent :: Instance):FindFirstChild("FloorDecor")
	local patterns = decor and decor:FindFirstChild("SandPatterns")
	if patterns then
		for _, d in ipairs(patterns:GetDescendants()) do
			if d:IsA("BasePart") and Vector3.new(d.Position.X, 0, d.Position.Z).Magnitude < PIT_R + 2 then
				table.insert(hidden, { inst = d, transparency = d.Transparency })
				d.Transparency = 1
			end
		end
	end

	local water = Instance.new("Model")
	water.Name = "PitWater"
	local LOW, HIGH = floorY - 9, floorY - 0.45 -- surface height: hidden under the closed doors, then level
	local body = part(
		water,
		"WaterBody",
		Vector3.new(50, PIT_R * 2, PIT_R * 2),
		CFrame.new(0, LOW - 25.6, 0) * UP,
		DEEP,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	local surface = part(
		water,
		"WaterSurface",
		Vector3.new(0.6, PIT_R * 2, PIT_R * 2),
		CFrame.new(0, LOW - 0.3, 0) * UP,
		WATER,
		Enum.Material.Glass,
		Enum.PartType.Cylinder
	)
	surface.Transparency = 0.35
	surface.Reflectance = 0.15
	water.Parent = parent

	local function place(amount: number)
		for _, door in ipairs(doors) do
			local closed = door:GetAttribute("ClosedPivot") :: CFrame
			local dir = (door:GetAttribute("SlideX") :: number?) or 1
			local dist = (door:GetAttribute("SlideDist") :: number?) or 113
			local drop = math.min(1, amount * 3) * 3.2
			local slide = math.max(0, (amount - 1 / 3) * 1.5) * dist
			door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
		end
		-- the water rises over the second half of the opening
		local y = LOW + (HIGH - LOW) * math.clamp((amount - 0.45) / 0.55, 0, 1)
		if water.Parent then
			body.CFrame = CFrame.new(0, y - 25.6, 0) * UP
			surface.CFrame = CFrame.new(0, y - 0.3, 0) * UP
		end
	end

	local ISLAND_DROP = 92 -- the statue's torch is about 85 studs above the sand
	local island: Model? = nil
	local islandUp: CFrame? = nil
	local islandAt = 0 -- 0 = down in the pit, 1 = up
	local function placeIsland(amount: number)
		islandAt = amount
		if island and islandUp and island.Parent then
			island:PivotTo(islandUp + Vector3.new(0, -ISLAND_DROP * (1 - amount), 0))
		end
	end
	local function moveIsland(to: number, seconds: number)
		local from = islandAt
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			local t = i / steps
			placeIsland(from + (to - from) * t * t * (3 - 2 * t))
			if i < steps then
				task.wait(1 / 30)
			end
		end
	end

	local current = 0
	local function move(to: number, seconds: number)
		local from = current
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			local t = i / steps
			local e = t * t * (3 - 2 * t)
			current = from + (to - from) * e
			place(current)
			if i < steps then
				task.wait(1 / 30)
			end
		end
	end

	return {
		attach = function(model: Model)
			island = model
			islandUp = model:GetPivot()
			placeIsland(0)
		end,
		open = function(seconds: number)
			move(1, seconds)
			moveIsland(1, 3.5)
		end,
		close = function(seconds: number)
			if seconds > 0 and islandAt > 0 then
				moveIsland(0, 2.5)
			end
			move(0, seconds)
			for _, h in ipairs(hidden) do
				if h.inst.Parent then
					h.inst.Transparency = h.transparency
				end
			end
			table.clear(hidden)
			water:Destroy()
		end,
	}
end

-- Gladiator props on the arena floor would sit on the track: hide them for the round (same pattern as
-- ChariotDodge). Returns a function that puts them back exactly as they were.
function Track.hideProps(): () -> ()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("FloorDecor")
	local props = decor and decor:FindFirstChild("GladiatorProps")
	local saved: { { inst: BasePart, transparency: number, collide: boolean } } = {}
	if props then
		for _, d in ipairs(props:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(saved, { inst = d, transparency = d.Transparency, collide = d.CanCollide })
				d.Transparency = 1
				d.CanCollide = false
			end
		end
	end
	return function()
		for _, s in ipairs(saved) do
			s.inst.Transparency = s.transparency
			s.inst.CanCollide = s.collide
		end
		table.clear(saved)
	end
end

return Track
