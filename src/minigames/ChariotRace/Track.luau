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
-- Layout: the pool is r 0 .. PIT_R (109). The track is r 112 .. 170 (the sand ends at the moat wall, r 175).

local Track = {}

Track.PIT_R = 109 -- the pit under the pit doors
Track.RADIUS = 141 -- centre-line radius of the ring
Track.HALF_WIDTH = 29 -- half the width of the racing surface
Track.LENGTH = 2 * math.pi * Track.RADIUS -- about 886 studs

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
	eggs: { Part }, -- lap counter, one per lap; lowered as the leader completes laps
	gates: { Part }, -- starting gate bars, dropped at the start
}

-- builds the course into `parent` (workspace.Arenas). laps: number of lap-counter eggs.
function Track.build(parent: Instance, floorY: number, laps: number): Built
	local model = Instance.new("Model")
	model.Name = "Circus"

	-- no fences: a low marble rim at the water's edge and chalk lines at the edges of the racing surface
	edgeWall(model, "PoolRim", PIT_R + 1 - R, floorY, 1.2, 2, MARBLE, Enum.Material.Marble, 9)
	edgeWall(model, "EdgeLine", -W + 0.5, floorY, 0.1, 0.6, MARBLE, Enum.Material.SmoothPlastic, 10)
	edgeWall(model, "EdgeLine", W - 0.5, floorY, 0.1, 0.6, MARBLE, Enum.Material.SmoothPlastic, 12)

	-- an island in the middle of the pool with the obelisk and the lap counter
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
	part(island, "ObeliskBase", Vector3.new(9, 5, 9), CFrame.new(0, floorY + 4.8, 0), MARBLE, Enum.Material.Marble)
	part(
		island,
		"Obelisk",
		Vector3.new(5, 46, 5),
		CFrame.new(0, floorY + 30.3, 0),
		Color3.fromRGB(190, 150, 120),
		Enum.Material.Granite
	)
	local tip = Instance.new("WedgePart")
	tip.Name = "ObeliskTip"
	tip.Anchored = true
	tip.CanCollide = false
	tip.CanQuery = false
	tip.CanTouch = false
	tip.Size = Vector3.new(5, 5, 2.5)
	tip.Color = GOLD
	tip.Material = Enum.Material.Metal
	tip.CFrame = CFrame.new(0, floorY + 55.8, -1.25)
	tip.Parent = island
	local tip2 = tip:Clone()
	tip2.CFrame = CFrame.new(0, floorY + 55.8, 1.25) * CFrame.Angles(0, math.pi, 0)
	tip2.Parent = island
	-- lap counter: a rack of big bronze eggs facing the Emperor's Box; one drops each time the leader
	-- completes a lap
	local eggs: { Part } = {}
	local rackZ = 9
	part(
		island,
		"EggRack",
		Vector3.new(6 + laps * 5, 0.8, 2.5),
		CFrame.new(0, floorY + 12, rackZ),
		WOOD,
		Enum.Material.Wood
	)
	for _, ox in ipairs({ -(3 + laps * 2.5), 3 + laps * 2.5 }) do
		part(
			island,
			"EggPost",
			Vector3.new(1, 10, 1),
			CFrame.new(ox, floorY + 7.3, rackZ),
			WOOD,
			Enum.Material.Wood
		)
	end
	for i = 1, laps do
		local x = -(laps - 1) * 2.5 + (i - 1) * 5
		table.insert(
			eggs,
			part(
				island,
				"LapEgg",
				Vector3.new(3.4, 4.4, 3.4),
				CFrame.new(x, floorY + 14.6, rackZ),
				BRONZE,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		)
	end

	-- start / finish line across the track, with a post each side and a banner over it
	local line, tangent = Track.frame(0)
	part(
		model,
		"FinishLine",
		Vector3.new(1.5, 0.2, 2 * W),
		CFrame.lookAt(line, line + tangent) * CFrame.Angles(0, math.pi / 2, 0) + Vector3.new(0, floorY + 0.05, 0),
		MARBLE,
		Enum.Material.SmoothPlastic
	)
	for _, d in ipairs({ -W - 1, W + 1 }) do
		local p = Track.point(0, d)
		part(
			model,
			"FinishPost",
			Vector3.new(1.4, 18, 1.4),
			CFrame.new(p + Vector3.new(0, floorY + 9, 0)),
			MARBLE,
			Enum.Material.Marble
		)
	end
	local a, b = Track.point(0, -W - 1), Track.point(0, W + 1)
	part(
		model,
		"FinishBanner",
		Vector3.new(0.3, 3, (b - a).Magnitude),
		CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, floorY + 16.5, 0),
		RED,
		Enum.Material.Fabric
	)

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
	for i = 0, 6 do
		local p = Track.point(-8, -W + i * W / 3)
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
	return { model = model, eggs = eggs, gates = gates }
end

-- ===== the pit: doors and water =====

local function getFloor(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

export type Pit = {
	open: (seconds: number) -> (), -- doors drop and slide apart; the water comes up to the sand
	close: (seconds: number) -> (), -- the reverse; ends with the doors exactly closed (0 = at once)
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
		open = function(seconds: number)
			move(1, seconds)
		end,
		close = function(seconds: number)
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
