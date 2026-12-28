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
-- Layout: the pool is r 0 .. PIT_R (109). The track is the whole arena floor and on under the stands:
-- r 111 .. 254. The arena wall (r 220) and the bottom of the first seat rows are cut away for the round up to
-- CLEAR studs above the sand (Track.stands), and Track.build adds the floor, back wall and torches there.

local Track = {}

Track.PIT_R = 109 -- the pit under the pit doors
Track.RADIUS = 182.5 -- centre-line radius of the ring
Track.HALF_WIDTH = 71.5 -- half the width of the racing surface
Track.LENGTH = 2 * math.pi * Track.RADIUS -- about 1147 studs
Track.WALL_R = 219 -- inner face of the arena wall: the track goes on under the stands from here
Track.CLEAR = 26 -- headroom under the stands

local PIT_R = Track.PIT_R
local R = Track.RADIUS
local W = Track.HALF_WIDTH
local L = Track.LENGTH
local WALL_R = Track.WALL_R
local CLEAR = Track.CLEAR
local OUTER_R = R + W + 2.5 -- the back wall under the stands

local STONE = Color3.fromRGB(205, 195, 175)
local MARBLE = Color3.fromRGB(235, 230, 220)
local BRONZE = Color3.fromRGB(170, 120, 55)
local GOLD = Color3.fromRGB(212, 175, 55)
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
	finish: (to: number, seconds: number) -> (), -- rolls the finish line and banner out (1) or back under the stands (0)
	braziers: (to: number, seconds: number) -> (), -- raises the braziers round the pool and lights them (1), or sinks them (0)
	ring: (to: number, seconds: number) -> (), -- the balustrade round the pool: up (1) or sunk into the sand (0)
}

-- builds the course into `parent` (workspace.Arenas).
function Track.build(parent: Instance, floorY: number): Built
	local model = Instance.new("Model")
	model.Name = "Circus"

	-- under the stands: sand floor, a dark ceiling, a stone back wall and a ring of torches
	local sandColor, sandMat = Color3.fromRGB(214, 190, 140), Enum.Material.Sand
	local floorFolder = workspace:FindFirstChild("Lobby")
		and (workspace:FindFirstChild("Lobby") :: Instance):FindFirstChild("Colosseum")
		and ((workspace:FindFirstChild("Lobby") :: Instance):FindFirstChild("Colosseum") :: Instance):FindFirstChild(
			"Floor"
		)
	local realSand = floorFolder and floorFolder:FindFirstChild("ArenaSand")
	local sandVariant = ""
	local sandTop = floorY
	if realSand and realSand:IsA("BasePart") then
		sandColor, sandMat, sandVariant = realSand.Color, realSand.Material, realSand.MaterialVariant
		local cf = realSand.CFrame
		sandTop = realSand.Position.Y
			+ (
					math.abs(cf.RightVector.Y) * realSand.Size.X
					+ math.abs(cf.UpVector.Y) * realSand.Size.Y
					+ math.abs(cf.LookVector.Y) * realSand.Size.Z
				)
				/ 2
	end
	local under = Instance.new("Model")
	under.Name = "Undercroft"
	under.Parent = model
	local SEGS = 48
	local depth = OUTER_R - WALL_R + 3
	local midR = (OUTER_R + WALL_R - 3) / 2
	for i = 0, SEGS - 1 do
		local a = (i + 0.5) / SEGS * 2 * math.pi
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local wide = 2 * math.pi * OUTER_R / SEGS + 1.5
		local facing = CFrame.lookAt(out * midR, out * (midR + 10)) -- Z runs outward
		-- flush with the real arena sand (a hair lower where the two overlap), so there is no step or line
		local sand = part(
			under,
			"Sand",
			Vector3.new(wide, 1.4, depth),
			facing + Vector3.new(0, sandTop - 0.73, 0),
			sandColor,
			sandMat
		)
		sand.MaterialVariant = sandVariant
		sand.CanCollide = true
		part(
			under,
			"Ceiling",
			Vector3.new(wide, 0.8, depth),
			facing + Vector3.new(0, floorY + CLEAR + 0.4, 0),
			Color3.fromRGB(70, 62, 54),
			Enum.Material.Slate
		)
		part(
			under,
			"BackWall",
			Vector3.new(wide, CLEAR + 1, 3),
			CFrame.lookAt(out * (OUTER_R + 1.5), out * (OUTER_R + 10)) + Vector3.new(0, floorY + CLEAR / 2, 0),
			Color3.fromRGB(150, 138, 120),
			Enum.Material.Brick
		)
		if i % 2 == 0 then
			local bracket = part(
				under,
				"Torch",
				Vector3.new(0.8, 3, 0.8),
				CFrame.new(out * (OUTER_R - 1) + Vector3.new(0, floorY + 15, 0)),
				BRONZE,
				Enum.Material.Metal
			)
			local fire = Instance.new("Fire")
			fire.Heat = 8
			fire.Size = 5
			fire.Parent = bracket
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 214, 170)
			light.Range = 30
			light.Brightness = 0.55
			light.Parent = bracket
		end
	end

	-- the pool's edge: a marble balustrade all the way round (a base course with a bronze band, turned
	-- balusters and a rail) with a pedestal every 15 degrees. A tall iron brazier is built into each pedestal:
	-- it starts down inside it and is raised once the pool is open (Built.braziers), then burns for the race.
	-- Everything stays inside r 111, the inner edge of the racing surface.
	local RIM_D = PIT_R + 1 - R -- the base course's centre line, as a track offset
	edgeWall(model, "PoolRim", RIM_D, floorY, 1.4, 2, MARBLE, Enum.Material.Marble, 9)
	edgeWall(model, "PoolRimBand", RIM_D + 1.02, floorY + 0.5, 0.4, 0.14, BRONZE, Enum.Material.Metal, 9)
	edgeWall(model, "PoolRail", RIM_D - 0.1, floorY + 3, 0.5, 1.5, MARBLE, Enum.Material.Marble, 9)
	edgeWall(model, "PoolRailCap", RIM_D - 0.1, floorY + 3.5, 0.2, 1.9, STONE, Enum.Material.Marble, 9)
	local BRAZIERS = 24
	local BALUSTERS = 9 -- between two pedestals
	local RIM_R = PIT_R + 0.9
	for k = 0, BRAZIERS * (BALUSTERS + 1) - 1 do
		if k % (BALUSTERS + 1) ~= 0 then
			local a = (k / (BALUSTERS + 1) + 0.5) / BRAZIERS * 2 * math.pi
			local at = Vector3.new(math.cos(a), 0, math.sin(a)) * RIM_R
			part(
				model,
				"Baluster",
				Vector3.new(1.6, 0.9, 0.9),
				CFrame.new(at.X, floorY + 2.2, at.Z) * UP,
				MARBLE,
				Enum.Material.Marble,
				Enum.PartType.Cylinder
			)
			part(
				model,
				"BalusterBelly",
				Vector3.new(1.15, 1.15, 1.15),
				CFrame.new(at.X, floorY + 2, at.Z),
				MARBLE,
				Enum.Material.Marble,
				Enum.PartType.Ball
			)
		end
	end

	local IRON = Color3.fromRGB(46, 43, 42)
	local BRAZIER_R = PIT_R + 0.1
	local PEDESTAL_TOP = 5.2 -- above the sand
	local BRAZIER_TOP = 22 -- the rim of the fire bowl above the sand
	local BRAZIER_SINK = BRAZIER_TOP - PEDESTAL_TOP + 5.5
	local braziers = Instance.new("Model")
	braziers.Name = "RimBraziers"
	braziers.Parent = model
	local brazierFires: { Instance } = {}
	for k = 0, BRAZIERS - 1 do
		local a = (k + 0.5) / BRAZIERS * 2 * math.pi
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local at = out * BRAZIER_R
		-- the pedestal: part of the balustrade, with a moulded foot and cap, a bronze boss toward the track and
		-- a dark socket in the top that the brazier comes up through
		local face = CFrame.lookAt(at, at + out)
		local function block(
			name: string,
			size: Vector3,
			y: number,
			color: Color3,
			mat: Enum.Material,
			off: Vector3?
		): Part
			return part(
				model,
				name,
				size,
				face * CFrame.new(off or Vector3.zero) + Vector3.new(0, floorY + y, 0),
				color,
				mat
			)
		end
		block("PedestalFoot", Vector3.new(4, 0.7, 3), 0.35, STONE, Enum.Material.Marble)
		block("Pedestal", Vector3.new(3.4, 3.9, 2.6), 2.65, MARBLE, Enum.Material.Marble)
		block("PedestalCap", Vector3.new(4, 0.6, 3), 4.9, STONE, Enum.Material.Marble)
		block("PedestalPanel", Vector3.new(2.2, 2.4, 0.2), 2.7, BRONZE, Enum.Material.Metal, Vector3.new(0, 0, -1.32))
		local boss =
			block("PedestalBoss", Vector3.new(1.1, 1.1, 1.1), 2.7, GOLD, Enum.Material.Metal, Vector3.new(0, 0, -1.5))
		boss.Shape = Enum.PartType.Ball
		part(
			model,
			"PedestalSocket",
			Vector3.new(0.12, 2.2, 2.2),
			CFrame.new(at.X, floorY + PEDESTAL_TOP + 0.02, at.Z) * UP,
			Color3.fromRGB(20, 18, 17),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)

		local function col(
			name: string,
			radius: number,
			y0: number,
			y1: number,
			color: Color3,
			mat: Enum.Material
		): Part
			return part(
				braziers,
				name,
				Vector3.new(y1 - y0, radius * 2, radius * 2),
				CFrame.new(at.X, floorY + (y0 + y1) / 2, at.Z) * UP,
				color,
				mat,
				Enum.PartType.Cylinder
			)
		end
		local P = PEDESTAL_TOP
		col("BrazierPlinth", 1.05, P, P + 0.7, BRONZE, Enum.Material.Metal)
		col("BrazierStem", 0.42, P + 0.7, BRAZIER_TOP - 3, IRON, Enum.Material.Metal)
		col("BrazierKnop", 0.8, P + 5.2, P + 6.2, BRONZE, Enum.Material.Metal)
		col("BrazierDish", 1.5, P + 8.6, P + 8.95, BRONZE, Enum.Material.Metal)
		col("BrazierBand", 0.7, BRAZIER_TOP - 5.2, BRAZIER_TOP - 4.6, BRONZE, Enum.Material.Metal)
		-- three iron legs sweep from the knop down to the plinth, three arms up from the dish to the bowl
		for leg = 0, 2 do
			local la = a + leg / 3 * 2 * math.pi
			local dir = Vector3.new(math.cos(la), 0, math.sin(la))
			local function rod(name: string, from: Vector3, to: Vector3)
				part(
					braziers,
					name,
					Vector3.new(0.3, 0.3, (to - from).Magnitude),
					CFrame.lookAt((from + to) / 2, to),
					IRON,
					Enum.Material.Metal
				)
			end
			rod(
				"BrazierLeg",
				at + dir * 1 + Vector3.new(0, floorY + P + 0.7, 0),
				at + Vector3.new(0, floorY + P + 5.4, 0)
			)
			rod(
				"BrazierArm",
				at + dir * 1.4 + Vector3.new(0, floorY + P + 8.9, 0),
				at + dir * 1.9 + Vector3.new(0, floorY + BRAZIER_TOP - 1.4, 0)
			)
		end
		-- the fire bowl: an iron cup and bowl with a bronze rim, a crown of flared bars, glowing coals
		col("BrazierCup", 1.1, BRAZIER_TOP - 3, BRAZIER_TOP - 1.8, IRON, Enum.Material.Metal)
		col("BrazierBowl", 2.1, BRAZIER_TOP - 1.8, BRAZIER_TOP - 0.4, IRON, Enum.Material.Metal)
		col("BrazierRim", 2.5, BRAZIER_TOP - 0.4, BRAZIER_TOP, BRONZE, Enum.Material.Metal)
		for bar = 0, 7 do
			local sa = bar / 8 * 2 * math.pi
			local dir = Vector3.new(math.cos(sa), 0, math.sin(sa))
			local from = at + dir * 2.2 + Vector3.new(0, floorY + BRAZIER_TOP, 0)
			local to = at + dir * 3 + Vector3.new(0, floorY + BRAZIER_TOP + 2.2, 0)
			part(
				braziers,
				"BrazierCrown",
				Vector3.new(0.28, 0.28, (to - from).Magnitude),
				CFrame.lookAt((from + to) / 2, to),
				IRON,
				Enum.Material.Metal
			)
			local tip =
				part(braziers, "BrazierTip", Vector3.new(0.5, 0.5, 0.5), CFrame.new(to), BRONZE, Enum.Material.Metal)
			tip.Shape = Enum.PartType.Ball
		end
		local coals = col(
			"BrazierCoals",
			1.9,
			BRAZIER_TOP - 0.1,
			BRAZIER_TOP + 0.35,
			Color3.fromRGB(255, 120, 30),
			Enum.Material.Neon
		)
		coals.CastShadow = false
		local fire = Instance.new("Fire")
		fire.Heat = 14
		fire.Size = 12
		fire.Color = Color3.fromRGB(255, 150, 50)
		fire.SecondaryColor = Color3.fromRGB(255, 80, 20)
		fire.Enabled = false
		fire.Parent = coals
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 190, 120)
		glow.Range = 40
		glow.Brightness = 1.1
		glow.Enabled = false
		glow.Parent = coals
		local embers = Instance.new("ParticleEmitter")
		embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 90, 20))
		embers.LightEmission = 1
		embers.Size = NumberSequence.new(0.5, 0)
		embers.Lifetime = NumberRange.new(1.5, 3)
		embers.Rate = 5
		embers.Speed = NumberRange.new(6, 12)
		embers.SpreadAngle = Vector2.new(25, 25)
		embers.Acceleration = Vector3.new(0, 4, 0)
		embers.EmissionDirection = Enum.NormalId.Right
		embers.Enabled = false
		embers.Parent = coals
		table.insert(brazierFires, fire)
		table.insert(brazierFires, glow)
		table.insert(brazierFires, embers)
	end
	-- the whole balustrade hangs on one anchored part, so it can sink into the sand as one piece when the
	-- race is over (Built.ring) without moving a thousand parts one by one
	local RING_SINK = 6.5
	local ringRoot =
		part(model, "PoolRingRoot", Vector3.new(1, 1, 1), CFrame.new(0, floorY, 0), MARBLE, Enum.Material.Marble)
	ringRoot.Transparency = 1
	ringRoot.CanCollide = false
	local ringUp = ringRoot.CFrame
	local ringAt = 1
	local placeBraziers: () -> () = function() end -- set below: the braziers go down with the ring
	for _, child in ipairs(model:GetChildren()) do
		local name = child.Name
		if
			child:IsA("BasePart")
			and child ~= ringRoot
			and (
				string.sub(name, 1, 4) == "Pool"
				or string.sub(name, 1, 8) == "Baluster"
				or string.sub(name, 1, 8) == "Pedestal"
			)
		then
			local w = Instance.new("WeldConstraint")
			w.Part0 = ringRoot
			w.Part1 = child
			w.Parent = child
			child.Anchored = false
		end
	end
	local function moveRing(to: number, seconds: number)
		local from = ringAt
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			if not ringRoot.Parent then
				return
			end
			local t = i / steps
			ringAt = from + (to - from) * t * t * (3 - 2 * t)
			ringRoot.CFrame = ringUp - Vector3.new(0, RING_SINK * (1 - ringAt), 0)
			placeBraziers()
			if i < steps then
				task.wait(1 / 30)
			end
		end
	end
	local braziersUp = braziers:GetPivot()
	local braziersAt = 0
	placeBraziers = function()
		braziers:PivotTo(braziersUp - Vector3.new(0, BRAZIER_SINK * (1 - braziersAt) + RING_SINK * (1 - ringAt), 0))
	end
	placeBraziers()
	local function moveBraziers(to: number, seconds: number)
		local from = braziersAt
		if to < from then
			for _, f in ipairs(brazierFires) do
				(f :: any).Enabled = false
			end
		end
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			if not braziers.Parent then
				return
			end
			local t = i / steps
			braziersAt = from + (to - from) * t * t * (3 - 2 * t)
			placeBraziers()
			if i < steps then
				task.wait(1 / 30)
			end
		end
		if to >= 1 then
			for _, f in ipairs(brazierFires) do
				(f :: any).Enabled = true
			end
		end
	end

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
	local function spray(on: BasePart, speed: number, life: number, rate: number, size: number): ParticleEmitter
		local jet = Instance.new("ParticleEmitter")
		jet.EmissionDirection = Enum.NormalId.Front
		jet.Speed = NumberRange.new(speed - 1.5, speed + 1.5)
		jet.Acceleration = Vector3.new(0, -38, 0)
		jet.Lifetime = NumberRange.new(life, life + 0.2)
		jet.Rate = rate
		jet.SpreadAngle = Vector2.new(2.5, 2.5)
		jet.Color = ColorSequence.new(Color3.fromRGB(232, 246, 255))
		jet.LightEmission = 0.35
		jet.Size =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 2.2) })
		jet.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.7, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		jet.Parent = on
		return jet
	end
	-- twelve jets arcing out of the bowl
	for k = 0, 11 do
		local a = math.rad(15 + k * 30)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local nozzle = part(
			island,
			"Jet",
			Vector3.new(0.6, 0.6, 0.6),
			CFrame.lookAt(out * 10.6 + Vector3.new(0, floorY + 11, 0), out * 30 + Vector3.new(0, floorY + 26, 0)),
			GOLD,
			Enum.Material.Metal
		)
		spray(nozzle, 28, 1.6, 70, 1.1)
	end
	-- an outer marble ring in the pool with sixteen jets arcing inward over the water
	local RING_R = 32
	for k = 0, 31 do
		local a0, a1 = k / 32 * 2 * math.pi, (k + 1) / 32 * 2 * math.pi
		local p0 = Vector3.new(math.cos(a0), 0, math.sin(a0)) * RING_R
		local p1 = Vector3.new(math.cos(a1), 0, math.sin(a1)) * RING_R
		part(
			island,
			"FountainRing",
			Vector3.new(2.4, 5, (p1 - p0).Magnitude + 1),
			CFrame.lookAt((p0 + p1) / 2, p1) + Vector3.new(0, floorY - 1.4, 0),
			MARBLE,
			Enum.Material.Marble
		)
		if k % 2 == 0 then
			local out = p0.Unit
			local nozzle = part(
				island,
				"RingJet",
				Vector3.new(0.9, 0.9, 0.9),
				CFrame.lookAt(p0 + Vector3.new(0, floorY + 1.5, 0), p0 - out * 10 + Vector3.new(0, floorY + 19, 0)),
				GOLD,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
			spray(nozzle, 30, 1.35, 60, 1.0)
		end
	end
	-- soft mist over the bowl and a cool light on the water
	local mistAt =
		part(island, "Mist", Vector3.new(18, 0.4, 18), CFrame.new(0, floorY + 11.5, 0), MARBLE, Enum.Material.Marble)
	mistAt.Transparency = 1
	local mist = Instance.new("ParticleEmitter")
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Speed = NumberRange.new(1.5, 3)
	mist.Lifetime = NumberRange.new(2.5, 3.5)
	mist.Rate = 14
	mist.SpreadAngle = Vector2.new(40, 40)
	mist.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 11) })
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.86),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Parent = mistAt
	local shimmer = Instance.new("PointLight")
	shimmer.Color = Color3.fromRGB(170, 225, 255)
	shimmer.Range = 48
	shimmer.Brightness = 0.9
	shimmer.Parent = mistAt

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
		piece(
			name,
			Vector3.new(y1 - y0, radius * 2, radius * 2),
			CFrame.new(at(0, (y0 + y1) / 2, 0)) * UP,
			color,
			Enum.PartType.Cylinder
		)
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
	local cup =
		piece("TorchCup", Vector3.new(1.6, 3.4, 3.4), CFrame.new(at(8.2, 46.2, 1.2)) * UP, GOLD, Enum.PartType.Cylinder)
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
	local spout = part(
		island,
		"UrnSpout",
		Vector3.new(0.4, 0.4, 0.4),
		CFrame.new(at(-5.0, 20.0, 10.2)) * CFrame.Angles(math.rad(180), 0, 0),
		WHITE,
		Enum.Material.Marble
	)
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
	-- start / finish line with a post each end, a banner over it and a big lap board. The whole thing is
	-- stowed under the stands and rolls out to the water's edge once the wall has gone down (setFinish 0 .. 1):
	-- the outer post stays under the seats, the inner post travels with the tip, and the chalk line and the
	-- banner unroll behind it.
	local D_OUT, D_IN = W + 1, -W - 0.5
	local chalk = part(model, "FinishLine", Vector3.new(1.5, 0.2, 1), CFrame.new(), MARBLE, Enum.Material.SmoothPlastic)
	local banner = part(model, "FinishBanner", Vector3.new(0.3, 5, 1), CFrame.new(), RED, Enum.Material.Fabric)
	local tipPost = part(model, "FinishPost", Vector3.new(2, 24, 2), CFrame.new(), MARBLE, Enum.Material.Marble)
	part(
		model,
		"FinishPost",
		Vector3.new(2, 24, 2),
		CFrame.new(Track.point(0, D_OUT) + Vector3.new(0, floorY + 12, 0)),
		MARBLE,
		Enum.Material.Marble
	)
	local sign = part(model, "FinishBoard", Vector3.new(0.8, 11, 46), CFrame.new(), GOLD, Enum.Material.Metal)
	local finishAt = 0
	local function setFinish(amount: number)
		finishAt = amount
		local dTip = D_OUT + (D_IN - D_OUT) * amount
		local len = math.max(D_OUT - dTip, 0.2)
		local mid, out = Track.point(0, (dTip + D_OUT) / 2), Track.point(0, D_OUT + 10)
		local shown = if amount > 0.01 then 0 else 1
		chalk.Size = Vector3.new(1.5, 0.2, len)
		chalk.CFrame = CFrame.lookAt(mid, out) + Vector3.new(0, floorY + 0.05, 0)
		chalk.Transparency = shown
		banner.Size = Vector3.new(0.3, 5, len)
		banner.CFrame = CFrame.lookAt(mid, out) + Vector3.new(0, floorY + 21, 0)
		banner.Transparency = shown
		tipPost.CFrame = CFrame.new(Track.point(0, dTip) + Vector3.new(0, floorY + 12, 0))
		local dSign = math.min(dTip + (D_OUT - D_IN) / 2, D_OUT - 24)
		sign.CFrame = CFrame.lookAt(Track.point(0, dSign), out) + Vector3.new(0, floorY + 22, 0)
	end
	setFinish(0)
	local function finish(to: number, seconds: number)
		local from = finishAt
		local steps = math.max(1, math.floor(seconds * 30))
		for n = 1, steps do
			if not model.Parent then
				return
			end
			local t = n / steps
			setFinish(from + (to - from) * t * t * (3 - 2 * t))
			if n < steps then
				task.wait(1 / 30)
			end
		end
	end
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

	model.Parent = parent
	return {
		model = model,
		island = island,
		setLap = setLap,
		finish = finish,
		braziers = moveBraziers,
		ring = moveRing,
	}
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

	-- Once the pit is open the flat sheet is swapped for real terrain water (waves, reflections, depth); the
	-- sheet comes back for the closing. The terrain's water settings are put back afterwards.
	local terrain = workspace.Terrain
	local DEPTH = 12
	local realWater = false
	local savedWater: { [string]: any }? = nil
	local function fillWater()
		if realWater or not water.Parent then
			return
		end
		realWater = true
		savedWater = {
			WaterColor = terrain.WaterColor,
			WaterTransparency = terrain.WaterTransparency,
			WaterWaveSize = terrain.WaterWaveSize,
			WaterWaveSpeed = terrain.WaterWaveSpeed,
			WaterReflectance = terrain.WaterReflectance,
		}
		terrain.WaterColor = Color3.fromRGB(38, 118, 150)
		terrain.WaterTransparency = 0.35
		terrain.WaterWaveSize = 0.12
		terrain.WaterWaveSpeed = 9
		terrain.WaterReflectance = 0.55
		-- out to under the marble rim (r 109 .. 111), so the water meets the ring all the way round. Terrain is
		-- made of 4-stud cells and its edge is ragged, so the flat sheet stays just under the surface as well:
		-- wherever the real water falls short of the rim, the sheet shows instead of the dark pit wall.
		terrain:FillCylinder(CFrame.new(0, HIGH + 0.2 - DEPTH / 2, 0), DEPTH, PIT_R + 0.8, Enum.Material.Water)
		surface.Color = terrain.WaterColor
		surface.Transparency = 0.15
		surface.Size = Vector3.new(0.6, (PIT_R + 1.6) * 2, (PIT_R + 1.6) * 2)
		surface.CFrame = CFrame.new(0, HIGH - 0.45, 0) * UP
		body.CFrame = CFrame.new(0, HIGH - DEPTH - 24.6, 0) * UP
	end
	local function drainWater()
		if not realWater then
			return
		end
		realWater = false
		terrain:FillCylinder(CFrame.new(0, HIGH + 2 - (DEPTH + 6) / 2, 0), DEPTH + 6, PIT_R + 6, Enum.Material.Air)
		if savedWater then
			for key, value in pairs(savedWater) do
				(terrain :: any)[key] = value
			end
			savedWater = nil
		end
		if water.Parent then
			surface.Color = WATER
			surface.Transparency = 0.35
			surface.Size = Vector3.new(0.6, PIT_R * 2, PIT_R * 2)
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
			fillWater()
			moveIsland(1, 3.5)
		end,
		close = function(seconds: number)
			if seconds > 0 and islandAt > 0 then
				moveIsland(0, 2.5)
			end
			drainWater()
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

export type Stands = {
	open: (seconds: number) -> (), -- the wall under the seats sinks straight down into the sand
	restore: (seconds: number) -> (), -- it rises again and everything is put back exactly (0 = at once)
}

-- Gladiator props on the arena floor would sit on the track: hidden for the round (same pattern as
-- ChariotDodge). The track also runs on under the stands, so for the round the arena wall, the gates and the
-- first seat rows are opened up to CLEAR studs above the sand. A part that reaches higher keeps its top; its
-- bottom becomes a separate piece that sinks into the ground. A part that is all below the headroom sinks
-- whole. Seat rows behind the wall cannot be seen from the arena, so they are simply cut.
function Track.stands(): Stands
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("FloorDecor")
	local props = decor and decor:FindFirstChild("GladiatorProps")
	type Saved = { inst: BasePart, transparency: number, collide: boolean, size: Vector3, cf: CFrame }
	local saved: { Saved } = {}
	local function keep(d: BasePart)
		table.insert(
			saved,
			{ inst = d, transparency = d.Transparency, collide = d.CanCollide, size = d.Size, cf = d.CFrame }
		)
	end
	if props then
		for _, d in ipairs(props:GetDescendants()) do
			if d:IsA("BasePart") then
				keep(d)
				d.Transparency = 1
				d.CanCollide = false
			end
		end
	end

	-- the sand lumps (SandDrift) round the foot of the wall are hidden too
	local patterns = decor and decor:FindFirstChild("SandPatterns")
	if patterns then
		for _, d in ipairs(patterns:GetDescendants()) do
			if d:IsA("BasePart") and (d.Name == "SandDrift" or (d.Parent :: Instance).Name == "SandDrift") then
				keep(d)
				d.Transparency = 1
				d.CanCollide = false
			end
		end
	end

	local floorY = 1 -- the sand top; close enough for the cut height
	local cutY = floorY + CLEAR
	local SINK = CLEAR + 3
	local BASE_TOP = cutY + 0.8 -- top of the dark ceiling slab Track.build puts under the stands
	type Mover = { inst: BasePart, cf: CFrame, plug: boolean, transparency: number, drop: number }
	local movers: { Mover } = {}
	local plugs = Instance.new("Folder")
	plugs.Name = "ChariotRaceWallPlugs"
	local opened = false
	local closed = false

	local function place(amount: number)
		local parts: { BasePart } = table.create(#movers)
		local cfs: { CFrame } = table.create(#movers)
		for _, m in ipairs(movers) do
			if m.inst.Parent then
				table.insert(parts, m.inst)
				table.insert(cfs, m.cf + Vector3.new(0, -m.drop * amount, 0))
			end
		end
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local function animate(from: number, to: number, seconds: number)
		local steps = math.max(1, math.floor(seconds * 24))
		for i = 1, steps do
			if closed and to == 1 then
				return
			end
			local t = i / steps
			place(from + (to - from) * t * t * (3 - 2 * t))
			if i < steps then
				task.wait(1 / 24)
			end
		end
	end

	local function cut()
		-- ViewerBox: only its pillars (Support). They are shortened to end on the ceiling of the new track.
		-- TopBoards: the poles of the leaderboards (BoardSupport), treated the same way.
		local POSTS: { [string]: string } = { ViewerBox = "Support", TopBoards = "BoardSupport" }
		for _, name in ipairs({ "Walls", "Seats", "Decor", "WaterInlets", "ViewerBox", "TopBoards" }) do
			local folder = col and col:FindFirstChild(name)
			if folder then
				for _, d in ipairs(folder:GetDescendants()) do
					local post = POSTS[name]
					if d:IsA("BasePart") and (not post or d.Name == post) then
						local p = d.Position
						local r = math.sqrt(p.X * p.X + p.Z * p.Z)
						local cf0 = d.CFrame
						local half = (
							math.abs(cf0.RightVector.Y) * d.Size.X
							+ math.abs(cf0.UpVector.Y) * d.Size.Y
							+ math.abs(cf0.LookVector.Y) * d.Size.Z
						) / 2
						local bottom, top = p.Y - half, p.Y + half
						local inner = if post then PIT_R else WALL_R - 14
						local onSeats = if post
								and r > inner
								and r < OUTER_R + 2
								and bottom < cutY - 0.5
								and top > BASE_TOP + 2
							then BASE_TOP
							else nil
						if onSeats then
							-- a pillar of the spectator box: it now stands on the dark base under the stands (the
							-- ceiling of the new track). Its lower part becomes a
							-- separate piece that sinks into the ground with the wall.
							keep(d)
							d.CanCollide = false
							local axes = { cf0.RightVector, cf0.UpVector, cf0.LookVector }
							local sizes = { d.Size.X, d.Size.Y, d.Size.Z }
							local axis = 1
							for n = 2, 3 do
								if math.abs(axes[n].Y) > math.abs(axes[axis].Y) then
									axis = n
								end
							end
							local function sized(length: number): Vector3
								local v = table.clone(sizes)
								v[axis] = length
								return Vector3.new(v[1], v[2], v[3])
							end
							if d.Transparency < 1 then
								local plug = d:Clone()
								plug:ClearAllChildren()
								plug.Name = "WallPlug"
								plug.Anchored = true
								plug.CanCollide = false
								plug.CanTouch = false
								plug.CanQuery = false
								plug.Size = sized(onSeats - bottom)
								plug.CFrame = cf0 + Vector3.new(0, (bottom + onSeats) / 2 - p.Y, 0)
								plug.Parent = plugs
								table.insert(movers, {
									inst = plug,
									cf = plug.CFrame,
									plug = true,
									transparency = plug.Transparency,
									drop = onSeats - floorY + 2,
								})
							end
							d.Size = sized(top - onSeats)
							d.CFrame = cf0 + Vector3.new(0, (onSeats - bottom) / 2, 0)
						elseif r > inner and r < OUTER_R + 2 and bottom < cutY - 0.5 then
							local upright = d.CFrame.UpVector.Y > 0.99
							local structure = name == "Walls" or name == "Seats"
							local seen = r < WALL_R + 12 -- the wall itself and the front row
							if
								structure
								and top > cutY + 3
								and upright
								and d:IsA("Part")
								and d.Shape == Enum.PartType.Block
							then
								keep(d)
								local cf = d.CFrame
								if seen and d.Transparency < 1 then
									local plug = Instance.new("Part")
									plug.Name = "WallPlug"
									plug.Anchored = true
									plug.CanCollide = false
									plug.CanTouch = false
									plug.CanQuery = false
									plug.Color = d.Color
									plug.Material = d.Material
									plug.Transparency = d.Transparency
									plug.TopSurface = Enum.SurfaceType.Smooth
									plug.BottomSurface = Enum.SurfaceType.Smooth
									plug.Size = Vector3.new(d.Size.X, cutY - bottom, d.Size.Z)
									plug.CFrame = cf + Vector3.new(0, (bottom + cutY) / 2 - p.Y, 0)
									plug.Parent = plugs
									table.insert(movers, {
										inst = plug,
										cf = plug.CFrame,
										plug = true,
										transparency = plug.Transparency,
										drop = SINK,
									})
								end
								d.Size = Vector3.new(d.Size.X, top - cutY, d.Size.Z)
								d.CFrame = cf + Vector3.new(0, (cutY - bottom) / 2, 0)
							elseif top <= cutY + 3 or not structure then
								keep(d)
								d.CanCollide = false
								if seen and d.Transparency < 1 then
									table.insert(movers, {
										inst = d,
										cf = d.CFrame,
										plug = false,
										transparency = d.Transparency,
										drop = math.max(SINK, top - floorY + 2),
									})
								else
									d.Transparency = 1
								end
							end
						end
					end
				end
			end
		end
		plugs.Parent = workspace:FindFirstChild("Arenas") or workspace
	end

	return {
		open = function(seconds: number)
			if opened or closed then
				return
			end
			opened = true
			cut()
			animate(0, 1, seconds)
			if not closed then
				for _, m in ipairs(movers) do
					if not m.plug then
						m.inst.Transparency = 1
					end
				end
			end
		end,
		restore = function(seconds: number)
			closed = true
			if opened and seconds > 0 then
				for _, m in ipairs(movers) do
					if not m.plug and m.inst.Parent then
						m.inst.Transparency = m.transparency
					end
				end
				local steps = math.max(1, math.floor(seconds * 24))
				for i = 1, steps do
					local t = i / steps
					place(1 - t * t * (3 - 2 * t))
					task.wait(1 / 24)
				end
			end
			plugs:Destroy()
			table.clear(movers)
			for _, s0 in ipairs(saved) do
				if s0.inst.Parent then
					s0.inst.Size = s0.size
					s0.inst.CFrame = s0.cf
					s0.inst.Transparency = s0.transparency
					s0.inst.CanCollide = s0.collide
				end
			end
			table.clear(saved)
		end,
	}
end

return Track
