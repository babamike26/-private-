--!strict
-- ChariotRace.Track (child module of ChariotRace)
-- The race course: a stadium-shaped track (two straights and two half-circle turns) round a central spina,
-- like the Circus Maximus. All geometry is flat (X/Z); the sand top is ctx.FloorY.
--
-- Track coordinates:
--   s  distance along the centre line, 0 .. LENGTH. s = 0 is the start/finish line on the home straight,
--      in front of the Emperor's Box (+Z side). The race runs toward -X on the home straight.
--   d  sideways offset from the centre line. d < 0 is toward the infield (spina), d > 0 toward the arena wall.
--      The racing surface is -HALF_WIDTH .. +HALF_WIDTH.
--
-- Layout: turn centres at (-STRAIGHT, 0) and (+STRAIGHT, 0), centre-line radius RADIUS.
-- Outermost point: x = STRAIGHT + RADIUS + HALF_WIDTH = 177 (the arena wall is at r 220).

local Track = {}

Track.STRAIGHT = 85 -- half the length of a straight
Track.RADIUS = 70 -- centre-line radius of the turns
Track.HALF_WIDTH = 22 -- half the width of the racing surface
Track.LENGTH = 4 * Track.STRAIGHT + 2 * math.pi * Track.RADIUS -- about 780 studs

local A = Track.STRAIGHT
local R = Track.RADIUS
local W = Track.HALF_WIDTH
local L = Track.LENGTH
local SEG1 = 2 * A -- end of the home straight (u)
local SEG2 = SEG1 + math.pi * R -- end of the west turn
local SEG3 = SEG2 + 2 * A -- end of the back straight

local STONE = Color3.fromRGB(205, 195, 175)
local MARBLE = Color3.fromRGB(235, 230, 220)
local BRONZE = Color3.fromRGB(170, 120, 55)
local GOLD = Color3.fromRGB(212, 175, 55)
local WOOD = Color3.fromRGB(110, 70, 40)
local RED = Color3.fromRGB(170, 30, 30)

-- u runs from the east end of the home straight; s = 0 is the middle of the home straight (u = A)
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
	local u = (s + A) % L
	if u < SEG1 then
		return Vector3.new(A - u, 0, R), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1)
	elseif u < SEG2 then
		local phi = math.pi / 2 + (u - SEG1) / R
		local n = Vector3.new(math.cos(phi), 0, math.sin(phi))
		return Vector3.new(-A, 0, 0) + n * R, Vector3.new(-math.sin(phi), 0, math.cos(phi)), n
	elseif u < SEG3 then
		return Vector3.new(-A + (u - SEG2), 0, -R), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1)
	else
		local phi = -math.pi / 2 + (u - SEG3) / R
		local n = Vector3.new(math.cos(phi), 0, math.sin(phi))
		return Vector3.new(A, 0, 0) + n * R, Vector3.new(-math.sin(phi), 0, math.cos(phi)), n
	end
end

-- world point (y = 0) at track coordinates (s, d)
function Track.point(s: number, d: number): Vector3
	local p, _, n = Track.frame(s)
	return p + n * d
end

-- track coordinates of a world point: s, d, unit tangent, unit outward normal
function Track.project(pos: Vector3): (number, number, Vector3, Vector3)
	local x, z = pos.X, pos.Z
	local u: number
	if x >= -A and x <= A then
		if z >= 0 then
			u = A - x
			return wrap(u - A), z - R, Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1)
		end
		u = SEG2 + (x + A)
		return wrap(u - A), -z - R, Vector3.new(1, 0, 0), Vector3.new(0, 0, -1)
	end
	local cx = if x < 0 then -A else A
	local dx, dz = x - cx, z
	local dist = math.sqrt(dx * dx + dz * dz)
	local n = if dist > 1e-6 then Vector3.new(dx / dist, 0, dz / dist) else Vector3.new(if x < 0 then -1 else 1, 0, 0)
	local phi = math.atan2(dz, dx)
	if x < 0 then
		if phi < 0 then
			phi += 2 * math.pi
		end
		u = SEG1 + math.clamp(phi - math.pi / 2, 0, math.pi) * R
	else
		u = SEG3 + math.clamp(phi + math.pi / 2, 0, math.pi) * R
	end
	return wrap(u - A), dist - R, Vector3.new(-n.Z, 0, n.X), n
end

-- true if s is on (or within `lead` studs before) one of the turns
function Track.inTurn(s: number, lead: number?): boolean
	local u = (s + (lead or 0) + A) % L
	return (u >= SEG1 and u < SEG2) or u >= SEG3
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

-- builds the course into `parent` (workspace.Arenas). laps: number of lap-counter eggs. gridRows: rows of
-- starting gates to draw behind the line.
function Track.build(parent: Instance, floorY: number, laps: number): Built
	local model = Instance.new("Model")
	model.Name = "Circus"

	-- inner curb (infield edge) and outer barrier
	edgeWall(model, "InnerCurb", -W - 1, floorY, 2.2, 2, STONE, Enum.Material.Limestone, 10)
	edgeWall(model, "OuterBarrier", W + 1.5, floorY, 3.4, 1.2, WOOD, Enum.Material.WoodPlanks, 10)
	-- chalk lines at the racing-surface edges
	edgeWall(model, "EdgeLine", -W + 0.5, floorY, 0.1, 0.6, MARBLE, Enum.Material.SmoothPlastic, 10)
	edgeWall(model, "EdgeLine", W - 0.5, floorY, 0.1, 0.6, MARBLE, Enum.Material.SmoothPlastic, 10)

	-- the spina: a long marble wall down the middle with an obelisk, statues and the turning posts (metae)
	local spina = Instance.new("Model")
	spina.Name = "Spina"
	spina.Parent = model
	part(spina, "SpinaBase", Vector3.new(2 * A, 3, 12), CFrame.new(0, floorY + 1.5, 0), STONE, Enum.Material.Limestone)
	part(
		spina,
		"SpinaTop",
		Vector3.new(2 * A - 4, 0.6, 13),
		CFrame.new(0, floorY + 3.3, 0),
		MARBLE,
		Enum.Material.Marble
	)
	part(
		spina,
		"Euripus",
		Vector3.new(2 * A - 30, 0.4, 7),
		CFrame.new(0, floorY + 3.5, 0),
		Color3.fromRGB(60, 120, 170),
		Enum.Material.Glass
	).Transparency =
		0.3
	-- obelisk in the middle
	part(spina, "ObeliskBase", Vector3.new(7, 4, 7), CFrame.new(0, floorY + 5, 0), MARBLE, Enum.Material.Marble)
	part(
		spina,
		"Obelisk",
		Vector3.new(4, 36, 4),
		CFrame.new(0, floorY + 25, 0),
		Color3.fromRGB(190, 150, 120),
		Enum.Material.Granite
	)
	local tip = Instance.new("WedgePart")
	tip.Name = "ObeliskTip"
	tip.Anchored = true
	tip.CanCollide = false
	tip.CanQuery = false
	tip.CanTouch = false
	tip.Size = Vector3.new(4, 4, 2)
	tip.Color = GOLD
	tip.Material = Enum.Material.Metal
	tip.CFrame = CFrame.new(0, floorY + 45, -1)
	tip.Parent = spina
	local tip2 = tip:Clone()
	tip2.CFrame = CFrame.new(0, floorY + 45, 1) * CFrame.Angles(0, math.pi, 0)
	tip2.Parent = spina
	-- statues on columns along the spina
	for _, x in ipairs({ -55, -30, 30, 55 }) do
		local upright = CFrame.new(x, floorY + 8, 0) * CFrame.Angles(0, 0, math.pi / 2) -- cylinder length is X
		part(spina, "Column", Vector3.new(10, 2.4, 2.4), upright, MARBLE, Enum.Material.Marble, Enum.PartType.Cylinder)
		part(spina, "Statue", Vector3.new(2, 4, 2), CFrame.new(x, floorY + 15, 0), GOLD, Enum.Material.Metal)
	end
	-- metae: three gilded cones on a half-round base at each end
	for _, sx in ipairs({ -1, 1 }) do
		local cx = sx * (A + 2)
		part(
			spina,
			"MetaBase",
			Vector3.new(4, 14, 14),
			CFrame.new(cx, floorY + 2, 0) * CFrame.Angles(0, 0, math.pi / 2),
			STONE,
			Enum.Material.Limestone,
			Enum.PartType.Cylinder
		)
		for _, z in ipairs({ -4, 0, 4 }) do
			part(spina, "Meta", Vector3.new(2.4, 12, 2.4), CFrame.new(cx, floorY + 10, z), GOLD, Enum.Material.Metal)
			part(
				spina,
				"MetaTip",
				Vector3.new(2.6, 2.6, 2.6),
				CFrame.new(cx, floorY + 16.5, z),
				GOLD,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
	end
	-- lap counter: a rack of bronze eggs on the spina; one drops each time the leader completes a lap
	local eggs: { Part } = {}
	local rackX = 15
	part(
		spina,
		"EggRack",
		Vector3.new(4 + laps * 3, 0.6, 2),
		CFrame.new(rackX, floorY + 9, 0),
		WOOD,
		Enum.Material.Wood
	)
	for _, ox in ipairs({ -(2 + laps * 1.5), 2 + laps * 1.5 }) do
		part(
			spina,
			"EggPost",
			Vector3.new(0.8, 6, 0.8),
			CFrame.new(rackX + ox, floorY + 6, 0),
			WOOD,
			Enum.Material.Wood
		)
	end
	for i = 1, laps do
		local x = rackX - (laps - 1) * 1.5 + (i - 1) * 3
		table.insert(
			eggs,
			part(
				spina,
				"LapEgg",
				Vector3.new(1.8, 2.4, 1.8),
				CFrame.new(x, floorY + 10.5, 0),
				BRONZE,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		)
	end

	-- start / finish line across the home straight, and a banner post on the infield side
	local line, tangent = Track.frame(0)
	part(
		model,
		"FinishLine",
		Vector3.new(1.5, 0.2, 2 * W),
		CFrame.lookAt(line, line + tangent) * CFrame.Angles(0, math.pi / 2, 0) + Vector3.new(0, floorY + 0.05, 0),
		MARBLE,
		Enum.Material.SmoothPlastic
	)
	for _, d in ipairs({ -W - 2, W + 3 }) do
		local p = Track.point(0, d)
		part(
			model,
			"FinishPost",
			Vector3.new(1, 14, 1),
			CFrame.new(p + Vector3.new(0, floorY + 7, 0)),
			MARBLE,
			Enum.Material.Marble
		)
	end
	local a, b = Track.point(0, -W - 2), Track.point(0, W + 3)
	part(
		model,
		"FinishBanner",
		Vector3.new(0.3, 2.5, (b - a).Magnitude),
		CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, floorY + 13, 0),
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
	for _, d in ipairs({ -W, -W / 2, 0, W / 2, W }) do
		local p = Track.point(-8, d)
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
