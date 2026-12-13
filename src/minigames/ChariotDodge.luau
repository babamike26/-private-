--!strict
-- ChariotDodge (ModuleScript in ServerStorage > MiniGames)
-- The arena floor opens over the lava pit and chariots race laps around it, following the raked
-- loops in the sand (radius 140, 170 and 200). Stand on the sand between the loops and dodge.
-- A loop glows red just before a chariot enters it; later chariots swerve onto the next loop
-- (a red path flashes first). Get hit and you're flung out. Fall in the pit and you burn.
-- After COLLAPSE_AT seconds the 3rd sand band (between the middle and outer loops) cracks and
-- falls away into Floor.LavaMoat (a permanent hidden moat as deep as the centre pit). Chariots keep
-- running along its edges but stop swerving across it. Gladiator props are hidden for the round.
-- At 20 s the 1st band (pit edge to loop 1) falls too, widening the lava pit (lava ring built by this script).
-- The round starts with an explosion: the pit doors swing down like trap doors and sink into the lava,
-- then rise and swing shut again in cleanup (they end exactly at ClosedPivot).
-- For the round the arena sand is swapped for a tiled copy (so bands can fall); the original
-- ArenaSand, loop patterns and SandCollision are restored in cleanup.
-- All chariots race the same way round (like a Roman circus race) and keep a gap: they slow behind
-- the one in front, only enter a loop where there's room and only swerve into a clear lane.
-- Horses gallop (legs swing, bodies and heads bob) and wheels spin while they run.
-- Everything else is built by this script.

local RunService = game:GetService("RunService")

local ChariotDodge = {}
ChariotDodge.Name = "Chariot Dodge"
ChariotDodge.Description = "The pit is open and chariots are racing laps around it! Stay between the loops, dodge the chariots and don't fall in the lava!"

local ROUND_TIME = 75 -- seconds of racing
local LOOPS = { 140, 170, 200 } -- radii of the raked loops in the sand
local SAFE_BANDS = { { 116, 132 }, { 148, 162 }, { 178, 192 }, { 207, 214 } } -- where players start (bands 1 and 3 fall later)
local HIT_HALF_WIDTH = 5.5 -- half the width of a chariot (two horses side by side)
local HIT_FRONT, HIT_BACK = 10.5, 10 -- hit box: horse heads in front, cart wheels behind the pivot
local HIT_HEIGHT = 14 -- players higher than this above the sand are safe
local FLING_SPEED = 85
local KNOCKOUT_DELAY = 1.0
local LAVA_TOUCH = -36 -- pit lava surface is at -40
local BURN_TIME = 1.2
local WARN_TIME = 1.6 -- loop glows this long before a chariot enters
local SWERVE_WARN = 1.2 -- red path shows this long before a chariot changes loop
local SWERVE_TIME = 1.4 -- seconds a swerve takes
local RING_SEGMENTS = 64
local COLLAPSE_AT = 10 -- seconds into the round when the 3rd band falls
local INNER_COLLAPSE_AT = 20 -- seconds into the round when the 1st band falls
local INNER_INNER, INNER_OUTER = 109.3, 134 -- the 1st band (loop 1 track at 140 stays)
local COLLAPSE_WARN = 3 -- seconds of cracking before it falls
local SAND_INNER, SAND_OUTER = 109.3, 221 -- arena sand ring (the pit is inside 109)
local MOAT_INNER, MOAT_OUTER = 176, 194 -- the band that collapses (loop tracks at 170 and 200 stay)
local SAND_BOTTOM, SAND_TOP = -0.4, 1.0 -- same height as the SandCollision blocks
local TILE_COUNT = 64
local RACE_DIR = 1 -- every chariot laps the same way round, so none run head-on
local MIN_GAP = 30 -- studs a chariot keeps behind the one in front on the same loop
local LANE_WIDTH = 9 -- chariots closer than this in radius share a lane
local STRIDE = 13 -- studs travelled per gallop stride

-- difficulty over the round: t goes 0 -> 1
local function settings(t: number): (number, number, number)
	local maxChariots = 1 + math.floor(t * 5.5) -- 1 -> 6 on the track
	local speed = 55 + 55 * t -- studs per second: 55 -> 110
	local swerveChance = t < 0.2 and 0 or 0.15 + 0.35 * t -- chance per second that a chariot changes loop
	return maxChariots, speed, swerveChance
end

local WOOD = Color3.fromRGB(120, 35, 30)
local GOLD = Color3.fromRGB(212, 175, 55)
local HORSE_COLORS = { Color3.fromRGB(110, 70, 40), Color3.fromRGB(235, 230, 220), Color3.fromRGB(40, 30, 25) }
local WARN_COLOR = Color3.fromRGB(255, 40, 30)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = true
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

-- ===== pit doors =====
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

-- ===== trap-door doors (this game only) =====
-- Each door half is hinged on its outer edge (at the pit wall): the centre seam drops open, the door
-- swings down flat against the wall, then sinks into the lava. amount: 0 = closed,
-- 0..0.5 = swinging down, 0.5..1 = sinking. Closing plays it backwards and ends exactly at ClosedPivot.
type DoorInfo = { door: Model, closed: CFrame, hinge: CFrame, axis: Vector3 }

-- World-space bounds of a model (its own bounding box can be turned sideways when the parts are rotated).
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
		-- this half lies on the side its centre points to; the hinge is its farthest edge on that side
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
		-- hinged on the outer edge, a positive angle about (out x up) drops the seam (measured in Studio)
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

local function explode(at: Vector3)
	local e = Instance.new("Explosion")
	e.Position = at
	e.BlastRadius = 30 -- visual size only: no pressure and no joint damage, so it can't hurt anyone
	e.BlastPressure = 0
	e.DestroyJointRadiusPercent = 0
	e.ExplosionType = Enum.ExplosionType.NoCraters
	e.Parent = workspace
	local p = Instance.new("Part")
	p.Name = "BlastFX"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(30, 1, 30)
	p.Position = at
	p.Parent = workspace
	local fire = Instance.new("ParticleEmitter")
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 10))
	fire.LightEmission = 1
	fire.Size = NumberSequence.new(10, 2)
	fire.Lifetime = NumberRange.new(0.6, 1.2)
	fire.Speed = NumberRange.new(30, 60)
	fire.SpreadAngle = Vector2.new(80, 80)
	fire.Rate = 0
	fire.Parent = p
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 80, 70))
	smoke.Size = NumberSequence.new(12, 25)
	smoke.Transparency = NumberSequence.new(0.3, 1)
	smoke.Lifetime = NumberRange.new(2, 3.5)
	smoke.Speed = NumberRange.new(10, 25)
	smoke.SpreadAngle = Vector2.new(60, 60)
	smoke.Rate = 0
	smoke.Parent = p
	local light = Instance.new("PointLight")
	light.Range = 120
	light.Brightness = 6
	light.Color = Color3.fromRGB(255, 150, 60)
	light.Parent = p
	fire:Emit(80)
	smoke:Emit(40)
	task.delay(0.4, function()
		light.Enabled = false
	end)
	task.delay(4, function()
		p:Destroy()
	end)
end

-- ===== tiled arena floor (so bands can collapse) =====
local function sandRefs(): (BasePart?, Instance?, Instance?, Instance?, Instance?)
	local floor = getFloor()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("FloorDecor")
	local sand = floor and floor:FindFirstChild("ArenaSand")
	return (sand and sand:IsA("BasePart")) and sand or nil,
		floor and floor:FindFirstChild("SandCollision"),
		decor and decor:FindFirstChild("SandPatterns"),
		decor and decor:FindFirstChild("GladiatorProps"),
		floor and floor:FindFirstChild("LavaMoat")
end

local function setMoatOpen(moat: Instance?, on: boolean)
	if moat then
		moat:SetAttribute("Open", on)
		for _, l in ipairs(moat:GetDescendants()) do
			if l:IsA("PointLight") then
				l.Enabled = on
			end
		end
	end
end

-- One ring of tiles between r0 and r1; returns the tiles.
local function tileRing(parent: Instance, name: string, r0: number, r1: number, y0: number, y1: number, look: BasePart?, color: Color3, mat: Enum.Material, collide: boolean): { Part }
	local tiles = {}
	local width = 2 * r1 * math.sin(math.pi / TILE_COUNT) + 0.3
	for i = 1, TILE_COUNT do
		local a = (i - 0.5) / TILE_COUNT * 2 * math.pi
		local mid = (r0 + r1) / 2
		local pos = Vector3.new(math.cos(a) * mid, (y0 + y1) / 2, math.sin(a) * mid)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local p = part(parent, name, Vector3.new(width, y1 - y0, r1 - r0), CFrame.lookAt(pos, pos + out), color, mat)
		p.CanCollide = collide
		p.CanQuery = collide
		if look then
			p.Color = look.Color
			p.Material = look.Material
			p.MaterialVariant = look.MaterialVariant
		end
		table.insert(tiles, p)
	end
	return tiles
end

type Floor = { restore: () -> (), collapse: () -> (), cracks: { Part }, collapseInner: () -> (), innerCracks: { Part } }

local function buildTiledFloor(parent: Instance): Floor
	local sand, collision, patterns, props, lavaMoat = sandRefs()
	local saved: { { inst: BasePart, transparency: number, collide: boolean } } = {}
	local function hide(p: BasePart, keepCollide: boolean?)
		table.insert(saved, { inst = p, transparency = p.Transparency, collide = p.CanCollide })
		p.Transparency = 1
		if not keepCollide then
			p.CanCollide = false
		end
	end
	local sandColor = Color3.fromRGB(214, 186, 132)
	local f = Instance.new("Folder")
	f.Name = "TiledFloor"
	f.Parent = parent
	-- tiled copy of the sand: inner part, the band that will fall, outer part
	local innerBand = tileRing(f, "InnerBandTile", INNER_INNER, INNER_OUTER, SAND_BOTTOM, SAND_TOP, sand, sandColor, Enum.Material.Sand, true)
	tileRing(f, "SandTile", INNER_OUTER, MOAT_INNER, SAND_BOTTOM, SAND_TOP, sand, sandColor, Enum.Material.Sand, true)
	local band = tileRing(f, "BandTile", MOAT_INNER, MOAT_OUTER, SAND_BOTTOM, SAND_TOP, sand, sandColor, Enum.Material.Sand, true)
	tileRing(f, "SandTile", MOAT_OUTER, SAND_OUTER, SAND_BOTTOM, SAND_TOP, sand, sandColor, Enum.Material.Sand, true)
	-- raked loop lines (the originals are one big piece each, hidden for the round)
	for _, r in ipairs(LOOPS) do
		for _, t in ipairs(tileRing(f, "LoopLine", r - 0.7, r + 0.7, SAND_TOP, SAND_TOP + 0.06, nil, Color3.fromRGB(170, 140, 95), Enum.Material.Sand, false)) do
			t.CastShadow = false
		end
	end
	-- red cracks along the band edges (shown while it cracks)
	local cracks = {}
	for _, r in ipairs({ MOAT_INNER + 0.6, MOAT_OUTER - 0.6, (MOAT_INNER + MOAT_OUTER) / 2 }) do
		for _, t in ipairs(tileRing(f, "Crack", r - 0.4, r + 0.4, SAND_TOP, SAND_TOP + 0.08, nil, Color3.fromRGB(255, 80, 20), Enum.Material.Neon, false)) do
			t.Transparency = 1
			t.CastShadow = false
			table.insert(cracks, t)
		end
	end
	local innerCracks = {}
	for _, r in ipairs({ INNER_OUTER - 0.6, (INNER_INNER + INNER_OUTER) / 2 }) do
		for _, t in ipairs(tileRing(f, "InnerCrack", r - 0.4, r + 0.4, SAND_TOP, SAND_TOP + 0.08, nil, Color3.fromRGB(255, 80, 20), Enum.Material.Neon, false)) do
			t.Transparency = 1
			t.CastShadow = false
			table.insert(innerCracks, t)
		end
	end
	-- lava ring under the 1st band; it joins the pit's lava once the old pit wall is hidden
	local pit = getFloor() and (getFloor() :: Instance):FindFirstChild("LavaPit")
	local wallRef: BasePart? = nil
	local pitWalls: { BasePart } = {}
	if pit then
		for _, d in ipairs(pit:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "PitWall" then
				table.insert(pitWalls, d)
				wallRef = wallRef or d
			end
		end
	end
	local innerLights = {}
	tileRing(f, "InnerLava", INNER_INNER - 0.3, INNER_OUTER + 0.5, -48, -40, nil, Color3.fromRGB(255, 90, 15), Enum.Material.CrackedLava, false)
	for _, t in ipairs(tileRing(f, "InnerGlow", INNER_INNER - 0.3, INNER_OUTER + 0.5, -39.9, -39.7, nil, Color3.fromRGB(255, 120, 30), Enum.Material.Neon, false)) do
		t.Transparency = 0.45
		t.CastShadow = false
	end
	for i, t in ipairs(tileRing(f, "InnerWall", INNER_OUTER, INNER_OUTER + 1.5, -50, -0.45, wallRef, Color3.fromRGB(60, 45, 40), Enum.Material.Basalt, true)) do
		if i % 8 == 0 then
			local l = Instance.new("PointLight")
			l.Range = 40
			l.Brightness = 2.5
			l.Color = Color3.fromRGB(255, 110, 35)
			l.Enabled = false
			l.Parent = t
			table.insert(innerLights, l)
		end
	end
	tileRing(f, "InnerBed", INNER_INNER - 2, INNER_OUTER + 1.5, -50, -48, nil, Color3.fromRGB(40, 30, 25), Enum.Material.Basalt, true)
	-- swap: hide the real sand and its loop patterns, turn off the real collision
	if sand then
		hide(sand)
	end
	if patterns then
		for _, d in ipairs(patterns:GetDescendants()) do
			if d:IsA("BasePart") and (d.Name == "RakeRing" or d.Name == "Sand") then
				hide(d)
			end
		end
	end
	if props then
		for _, d in ipairs(props:GetDescendants()) do
			if d:IsA("BasePart") then
				hide(d)
			end
		end
	end
	if collision then
		for _, d in ipairs(collision:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(saved, { inst = d, transparency = d.Transparency, collide = d.CanCollide })
				d.CanCollide = false
			end
		end
	end

	-- a band falls in a wave around the circle: drop, tilt, sink into the lava far below
	local function dropTiles(tiles: { Part })
		for i, tile in ipairs(tiles) do
			task.delay((i % 16) * 0.06 + math.random() * 0.15, function()
				if not tile.Parent then
					return
				end
				tile.CanCollide = false
				tile.CanQuery = false
				local start = tile.CFrame
				local tilt = CFrame.Angles(math.rad(math.random(-25, 25)), 0, math.rad(math.random(-25, 25)))
				local steps = 45
				for k = 1, steps do
					local e = k / steps
					tile.CFrame = (start - Vector3.new(0, 42 * e * e, 0)) * tilt:Lerp(CFrame.identity, 1 - e)
					tile.Transparency = math.max(0, (e - 0.75) * 4)
					task.wait(1 / 30)
				end
				tile.Transparency = 1
			end)
		end
	end

	local function collapse()
		setMoatOpen(lavaMoat, true)
		dropTiles(band)
	end

	local function collapseInner()
		for _, w in ipairs(pitWalls) do
			hide(w)
		end
		for _, l in ipairs(innerLights) do
			l.Enabled = true
		end
		dropTiles(innerBand)
	end

	local function restore()
		setMoatOpen(lavaMoat, false)
		for _, s0 in ipairs(saved) do
			if s0.inst.Parent then
				s0.inst.Transparency = s0.transparency
				s0.inst.CanCollide = s0.collide
			end
		end
		f:Destroy()
	end

	return { restore = restore, collapse = collapse, cracks = cracks, collapseInner = collapseInner, innerCracks = innerCracks }
end

-- ===== chariot model =====
-- Builds a chariot facing -Z (forward). Its pivot sits on the sand between the horses and the cart.
local function buildChariot(parent: Instance, floorY: number): Model
	local m = Instance.new("Model")
	m.Name = "Chariot"
	local base = CFrame.new(0, floorY, 0)
	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	-- cart (behind the horses, at +Z)
	local floor = part(m, "CartFloor", Vector3.new(6, 0.6, 5), at(0, 2.4, 6), WOOD, Enum.Material.WoodPlanks)
	part(m, "CartFront", Vector3.new(6, 3.6, 0.6), at(0, 4.5, 3.8), WOOD, Enum.Material.WoodPlanks)
	part(m, "CartSideL", Vector3.new(0.5, 2.6, 4.6), at(-2.9, 4, 6), WOOD, Enum.Material.WoodPlanks)
	part(m, "CartSideR", Vector3.new(0.5, 2.6, 4.6), at(2.9, 4, 6), WOOD, Enum.Material.WoodPlanks)
	part(m, "CartRim", Vector3.new(6.4, 0.4, 0.8), at(0, 6.4, 3.8), GOLD, Enum.Material.Metal)
	part(m, "Axle", Vector3.new(8.2, 0.4, 0.4), at(0, 2.2, 7), Color3.fromRGB(60, 45, 35), Enum.Material.Wood)
	for _, s in ipairs({ -1, 1 }) do
		part(m, "Wheel", Vector3.new(0.6, 4.4, 4.4), at(s * 3.8, 2.2, 7), Color3.fromRGB(70, 50, 35), Enum.Material.Wood, Enum.PartType.Cylinder)
		part(m, "WheelHub", Vector3.new(0.8, 1.2, 1.2), at(s * 4.1, 2.2, 7), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
	end
	part(m, "Pole", Vector3.new(0.4, 0.4, 9), at(0, 3, -0.5), Color3.fromRGB(60, 45, 35), Enum.Material.Wood)
	-- driver
	part(m, "DriverBody", Vector3.new(2, 2.6, 1.2), at(0, 5.3, 6.4), Color3.fromRGB(170, 30, 30), Enum.Material.Fabric)
	part(m, "DriverHead", Vector3.new(1.3, 1.3, 1.3), at(0, 7.3, 6.4), Color3.fromRGB(230, 190, 150), Enum.Material.SmoothPlastic)
	part(m, "DriverHelmet", Vector3.new(1.5, 0.8, 1.5), at(0, 8.1, 6.4), GOLD, Enum.Material.Metal)
	part(m, "HelmetCrest", Vector3.new(0.3, 0.9, 1.6), at(0, 8.8, 6.4), Color3.fromRGB(200, 20, 20), Enum.Material.Fabric)
	-- two horses (in front, at -Z)
	local horseColor = HORSE_COLORS[math.random(1, #HORSE_COLORS)]
	for _, s in ipairs({ -1, 1 }) do
		local x = s * 2.2
		part(m, "HorseBody", Vector3.new(2.2, 2.6, 6), at(x, 5, -4), horseColor, Enum.Material.SmoothPlastic)
		part(m, "HorseNeck", Vector3.new(1.4, 3, 1.6), at(x, 7, -7.2) * CFrame.Angles(math.rad(-30), 0, 0), horseColor, Enum.Material.SmoothPlastic)
		part(m, "HorseHead", Vector3.new(1.3, 1.4, 3), at(x, 8.4, -8.8), horseColor, Enum.Material.SmoothPlastic)
		part(m, "HorsePlume", Vector3.new(0.4, 1.2, 0.8), at(x, 9.6, -8.2), Color3.fromRGB(200, 20, 20), Enum.Material.Fabric)
		part(m, "Harness", Vector3.new(2.4, 0.5, 0.6), at(x, 5.6, -2.2), GOLD, Enum.Material.Metal)
		for _, lz in ipairs({ -6.4, -1.6 }) do
			for _, lx in ipairs({ -0.7, 0.7 }) do
				part(m, "HorseLeg", Vector3.new(0.6, 3.8, 0.6), at(x + lx, 1.9, lz), horseColor, Enum.Material.SmoothPlastic)
			end
		end
	end
	-- dust trail and hooves
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(215, 190, 140))
	dust.Size = NumberSequence.new(2, 6)
	dust.Transparency = NumberSequence.new(0.4, 1)
	dust.Lifetime = NumberRange.new(0.8, 1.4)
	dust.Rate = 40
	dust.Speed = NumberRange.new(2, 5)
	dust.SpreadAngle = Vector2.new(40, 40)
	dust.Parent = floor
	local hooves = Instance.new("Sound")
	hooves.Name = "Hooves"
	hooves.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
	hooves.Looped = true
	hooves.PlaybackSpeed = 1.6
	hooves.Volume = 0.8
	hooves.RollOffMaxDistance = 220
	hooves.Parent = floor
	hooves:Play()
	m.WorldPivot = base
	m.Parent = parent
	return m
end

-- Every part's place relative to the chariot's pivot, plus how it moves when the horses gallop.
type AnimPart = { part: BasePart, offset: CFrame, kind: string, hip: CFrame?, phase: number }

local function animParts(m: Model): { AnimPart }
	local base = m.WorldPivot
	local list = {}
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			local offset = base:ToObjectSpace(p.CFrame)
			local x, z = offset.Position.X, offset.Position.Z
			local entry: AnimPart = { part = p, offset = offset, kind = "static", hip = nil, phase = 0 }
			if p.Name == "HorseLeg" then
				-- rotary gallop: front and back pairs out of step, left and right slightly apart
				entry.kind = "leg"
				entry.hip = offset * CFrame.new(0, p.Size.Y / 2, 0)
				local front = z < -4
				local outer = math.abs(x) > 2.2
				entry.phase = (front and 0 or math.pi * 0.9) + (outer and 0.35 or 0) + (x > 0 and 0.2 or 0)
			elseif p.Name == "HorseBody" or p.Name == "Harness" then
				entry.kind = "body"
				entry.phase = x > 0 and 0.4 or 0
			elseif p.Name == "HorseNeck" or p.Name == "HorseHead" or p.Name == "HorsePlume" then
				entry.kind = "head"
				entry.phase = x > 0 and 0.4 or 0
			elseif p.Name == "Wheel" or p.Name == "WheelHub" then
				entry.kind = "wheel"
			elseif p.Name:sub(1, 6) == "Driver" or p.Name == "HelmetCrest" then
				entry.kind = "driver"
			end
			table.insert(list, entry)
		end
	end
	return list
end

-- Places every part of a chariot for this frame (one BulkMoveTo per chariot).
local function poseChariot(anim: { AnimPart }, pivot: CFrame, gait: number, wheelSpin: number)
	local parts, cfs = table.create(#anim), table.create(#anim)
	for i, a in ipairs(anim) do
		local cf: CFrame
		if a.kind == "leg" and a.hip then
			local swing = math.sin(gait + a.phase) * math.rad(38)
			cf = pivot * a.hip * CFrame.Angles(swing, 0, 0) * a.hip:Inverse() * a.offset
		elseif a.kind == "body" then
			cf = pivot * CFrame.new(0, math.abs(math.sin(gait + a.phase)) * 0.45, 0) * a.offset
		elseif a.kind == "head" then
			local bob = math.sin(gait + a.phase + 0.6)
			cf = pivot * CFrame.new(0, math.abs(bob) * 0.45, bob * 0.25) * a.offset
		elseif a.kind == "wheel" then
			cf = pivot * a.offset * CFrame.Angles(-wheelSpin, 0, 0)
		elseif a.kind == "driver" then
			cf = pivot * CFrame.new(0, math.abs(math.sin(gait * 2)) * 0.2, 0) * a.offset
		else
			cf = pivot * a.offset
		end
		parts[i] = a.part
		cfs[i] = cf
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ===== red warnings on the sand =====
-- One glowing ring per loop, made of short segments; hidden until a warning flashes.
local function buildRings(parent: Instance, floorY: number): { { Part } }
	local rings = {}
	for li, r in ipairs(LOOPS) do
		local segs = {}
		local len = 2 * math.pi * r / RING_SEGMENTS + 0.4
		for i = 1, RING_SEGMENTS do
			local a = (i - 0.5) / RING_SEGMENTS * 2 * math.pi
			local pos = Vector3.new(math.cos(a) * r, floorY + 0.12, math.sin(a) * r)
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			local p = part(parent, "LoopWarning" .. li, Vector3.new(HIT_HALF_WIDTH * 2, 0.2, len), CFrame.lookAt(pos, pos + tangent), WARN_COLOR, Enum.Material.Neon)
			p.Transparency = 1
			table.insert(segs, p)
		end
		rings[li] = segs
	end
	return rings
end

local function flash(parts: { Part }, seconds: number)
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			local k = (os.clock() - t0) / seconds
			local tr = 0.35 + 0.4 * (0.5 + 0.5 * math.cos((os.clock() - t0) * (8 + 14 * k)))
			for _, p in ipairs(parts) do
				if p.Parent then
					p.Transparency = tr
				end
			end
			task.wait(1 / 20)
		end
		for _, p in ipairs(parts) do
			if p.Parent then
				p.Transparency = 1
			end
		end
	end)
end

-- A short red path showing where a chariot will swerve.
local function swervePath(parent: Instance, floorY: number, fromR: number, toR: number, angle: number, dirSign: number, angSpeed: number): { Part }
	local parts = {}
	local n = 8
	for i = 0, n do
		local k = i / n
		local a = angle + dirSign * angSpeed * (SWERVE_WARN + SWERVE_TIME * k)
		local r = fromR + (toR - fromR) * (k * k * (3 - 2 * k))
		local pos = Vector3.new(math.cos(a) * r, floorY + 0.14, math.sin(a) * r)
		local p = part(parent, "SwerveWarning", Vector3.new(HIT_HALF_WIDTH * 2, 0.2, 8), CFrame.new(pos), WARN_COLOR, Enum.Material.Neon)
		p.CFrame = CFrame.lookAt(pos, pos + Vector3.new(-math.sin(a), 0, math.cos(a)) * dirSign)
		table.insert(parts, p)
	end
	return parts
end

function ChariotDodge.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("ChariotDodge")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ChariotDodge"
	folder.Parent = arenas
	local floorY: number = ctx.FloorY or 1.4
	local rings = buildRings(folder, floorY)
	local tiled = buildTiledFloor(folder)
	local collapsed = false

	-- players start on the sand between the loops, facing the middle
	for _, player in ipairs(ctx.Players) do
		local band = SAFE_BANDS[math.random(1, #SAFE_BANDS)]
		local a = math.random() * 2 * math.pi
		local r = band[1] + math.random() * (band[2] - band[1])
		local pos = Vector3.new(math.cos(a) * r, floorY + 3.5, math.sin(a) * r)
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
	end

	-- countdown, then an explosion blows the pit doors down like trap doors
	local doors = doorInfos()
	for i = 3, 1, -1 do
		ctx.SetStatus("Stay between the loops... " .. i)
		task.wait(1)
	end
	explode(Vector3.new(0, floorY + 2, 0))
	setPitOpen(true)
	task.spawn(moveTrapDoors, doors, true, 2.5)
	ctx.SetStatus("BOOM! The arena is open!")

	local knocked: { [Player]: boolean } = {}
	local roundOver = false
	type Chariot = {
		model: Model,
		anim: { AnimPart },
		r: number,
		angle: number,
		dirSign: number,
		speed: number, -- the speed it wants to go
		curSpeed: number, -- the speed it is going (slower when stuck behind another chariot)
		gait: number,
		travelled: number,
		laneTo: number?, -- loop it has announced a swerve to
		swerveFrom: number?,
		swerveTo: number?,
		swerveT: number,
		swerving: boolean,
	}
	local chariots: { Chariot } = {}
	local pending = 0 -- chariots announced but not on the track yet

	local function knockOut(player: Player, root: BasePart, dir: Vector3)
		knocked[player] = true
		local out = Vector3.new(root.Position.X, 0, root.Position.Z)
		out = out.Magnitude > 0.1 and out.Unit or Vector3.new(1, 0, 0)
		local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.FallingDown)
		end
		root.AssemblyLinearVelocity = (dir * 0.6 + out * 0.4).Unit * FLING_SPEED + Vector3.new(0, 55, 0)
		task.delay(KNOCKOUT_DELAY, function()
			if not roundOver and ctx.IsAlive(player) then
				ctx.Eliminate(player)
			end
		end)
	end

	local function burn(player: Player, root: BasePart)
		knocked[player] = true
		local fire = Instance.new("Fire")
		fire.Name = "LavaFire"
		fire.Size = 8
		fire.Heat = 15
		fire.Parent = root
		task.delay(BURN_TIME, function()
			if fire.Parent then
				fire:Destroy()
			end
			if not roundOver and ctx.IsAlive(player) then
				ctx.Eliminate(player)
			end
		end)
	end

	-- the loop a chariot counts as being on (a swerving chariot already claims its new loop)
	local function laneOf(c: Chariot): number
		return c.swerveTo or c.laneTo or c.r
	end

	-- arc distance (studs) from angle a forward (in the race direction) to angle b, on radius r
	local function aheadDist(a: number, b: number, r: number): number
		local d = ((b - a) * RACE_DIR) % (2 * math.pi)
		return d * r
	end

	-- is there room on loop r around angle a (no chariot within `gap` studs either side)?
	local function laneClear(r: number, a: number, gap: number, except: Chariot?): boolean
		for _, o in ipairs(chariots) do
			if o ~= except and math.abs(laneOf(o) - r) < LANE_WIDTH then
				local fwd = aheadDist(a, o.angle, r)
				local back = aheadDist(o.angle, a, r)
				if fwd < gap or back < gap then
					return false
				end
			end
		end
		return true
	end

	local function addChariot(speed: number)
		local loopIndex = math.random(1, #LOOPS)
		local r = LOOPS[loopIndex]
		local busy = 0
		for _, o in ipairs(chariots) do
			if math.abs(laneOf(o) - r) < LANE_WIDTH then
				busy += 1
			end
		end
		if busy >= math.floor(2 * math.pi * r / (MIN_GAP * 4)) then
			return -- that loop is full; try again next time
		end
		pending += 1
		flash(rings[loopIndex], WARN_TIME)
		task.delay(WARN_TIME, function()
			pending -= 1
			if roundOver then
				return
			end
			-- enter where there's room on the loop
			local angle: number? = nil
			for _ = 1, 24 do
				local a = math.random() * 2 * math.pi
				if laneClear(r, a, MIN_GAP * 1.5, nil) then
					angle = a
					break
				end
			end
			if not angle then
				return
			end
			local model = buildChariot(folder, floorY)
			table.insert(chariots, {
				model = model,
				anim = animParts(model),
				r = r,
				angle = angle,
				dirSign = RACE_DIR,
				speed = speed,
				curSpeed = speed,
				gait = math.random() * 2 * math.pi,
				travelled = 0,
				swerveT = 0,
				swerving = false,
			})
		end)
	end

	local function startSwerve(c: Chariot)
		local options = {}
		for _, r in ipairs(LOOPS) do
			local crossesMoat = collapsed and math.min(r, c.r) < MOAT_INNER and math.max(r, c.r) > MOAT_OUTER
			if math.abs(r - c.r) > 1 and math.abs(r - c.r) < 35 and not crossesMoat then
				table.insert(options, r)
			end
		end
		if #options == 0 then
			return
		end
		local toR = options[math.random(1, #options)]
		-- only swerve into a clear lane: check around where it will merge
		local mergeAngle = c.angle + c.dirSign * (c.curSpeed / c.r) * (SWERVE_WARN + SWERVE_TIME)
		if not laneClear(toR, mergeAngle, MIN_GAP * 1.6, c) or not laneClear(toR, c.angle, MIN_GAP, c) then
			return
		end
		c.swerving = true
		c.laneTo = toR
		local path = swervePath(folder, floorY, c.r, toR, c.angle, c.dirSign, c.curSpeed / c.r)
		flash(path, SWERVE_WARN)
		task.delay(SWERVE_WARN, function()
			for _, p in ipairs(path) do
				p:Destroy()
			end
			c.swerveFrom = c.r
			c.swerveTo = toR
			c.laneTo = nil
			c.swerveT = 0
		end)
	end

	-- move chariots and check hits every frame
	local stepConn = RunService.Heartbeat:Connect(function(dt: number)
		for _, c in ipairs(chariots) do
			local from, to = c.swerveFrom, c.swerveTo
			if from and to then
				c.swerveT += dt / SWERVE_TIME
				local k = math.min(1, c.swerveT)
				c.r = from + (to - from) * (k * k * (3 - 2 * k))
				if k >= 1 then
					c.r = to
					c.swerveFrom, c.swerveTo = nil, nil
					c.swerving = false
				end
			end
			-- keep a gap: slow down behind the nearest chariot ahead in the same lane
			local target = c.speed
			for _, o in ipairs(chariots) do
				if o ~= c and math.abs(laneOf(o) - c.r) < LANE_WIDTH then
					local gap = aheadDist(c.angle, o.angle, c.r)
					if gap < MIN_GAP then
						target = math.min(target, o.curSpeed * (gap < MIN_GAP * 0.6 and 0.7 or 0.95))
					end
				end
			end
			c.curSpeed += (target - c.curSpeed) * math.min(1, dt * 4)
			c.angle += c.dirSign * (c.curSpeed / c.r) * dt
			c.travelled += c.curSpeed * dt
			c.gait += (c.curSpeed / STRIDE) * 2 * math.pi * dt
			local pos = Vector3.new(math.cos(c.angle) * c.r, floorY, math.sin(c.angle) * c.r)
			local dir = Vector3.new(-math.sin(c.angle), 0, math.cos(c.angle)) * c.dirSign
			poseChariot(c.anim, CFrame.lookAt(pos, pos + dir), c.gait, c.travelled / 2.2)
			if not roundOver then
				for _, player in ipairs(ctx.GetAlive()) do
					if not knocked[player] then
						local root = ctx.GetRoot(player)
						if root then
							local rel = root.Position - pos
							local along = rel:Dot(dir)
							local across = math.abs(rel.X * -dir.Z + rel.Z * dir.X)
							if along < HIT_FRONT and along > -HIT_BACK and across < HIT_HALF_WIDTH + 1 and rel.Y < HIT_HEIGHT then
								knockOut(player, root, dir)
							end
						end
					end
				end
			end
		end
		if not roundOver then
			for _, player in ipairs(ctx.GetAlive()) do
				if not knocked[player] then
					local root = ctx.GetRoot(player)
					if root then
						local flatR = Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude
						local inMoat = collapsed and flatR > MOAT_INNER + 1 and flatR < MOAT_OUTER - 1 and root.Position.Y < floorY - 6
						if root.Position.Y < LAVA_TOUCH or inMoat then
							burn(player, root)
						end
					end
				end
			end
		end
	end)

	local ok, err = pcall(function()
		local t0 = os.clock()
		local nextAdd = 0.5
		local cracking = false
		local innerCracking = false
		local innerCollapsed = false
		local nextSwerveCheck = 0
		local nextStatus = 0
		while ctx.ShouldContinue() do
			local t = os.clock() - t0
			if t > ROUND_TIME then
				break
			end
			if not collapsed and not cracking and t >= COLLAPSE_AT - COLLAPSE_WARN then
				cracking = true
				flash(tiled.cracks, COLLAPSE_WARN)
				task.delay(COLLAPSE_WARN, function()
					if not roundOver then
						collapsed = true
						tiled.collapse()
					end
				end)
			end
			if not innerCracking and t >= INNER_COLLAPSE_AT - COLLAPSE_WARN then
				innerCracking = true
				flash(tiled.innerCracks, COLLAPSE_WARN)
				task.delay(COLLAPSE_WARN, function()
					if not roundOver then
						innerCollapsed = true
						tiled.collapseInner()
					end
				end)
			end
			local maxChariots, speed, swerveChance = settings(math.clamp(t / ROUND_TIME, 0, 1))
			if t >= nextAdd and #chariots + pending < maxChariots then
				nextAdd = t + 2.5
				addChariot(speed * (0.9 + math.random() * 0.2))
			end
			for _, c in ipairs(chariots) do
				c.speed += (speed - c.speed) * 0.02 -- chariots on the track speed up with the round
			end
			if t >= nextSwerveCheck then
				nextSwerveCheck = t + 1
				for _, c in ipairs(chariots) do
					if not c.swerving and math.random() < swerveChance then
						startSwerve(c)
					end
				end
			end
			if t >= nextStatus then
				nextStatus = t + 0.5
				local left = 0
				for _, p in ipairs(ctx.GetAlive()) do
					if not knocked[p] then
						left += 1
					end
				end
				local msg = "Dodge the chariots!"
				if cracking and not collapsed then
					msg = "The ground is cracking! Get off the third ring!"
				elseif innerCracking and not innerCollapsed then
					msg = "The inner ring is cracking! Move away from the pit!"
				end
				ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_TIME - t))))
			end
			task.wait(0.1)
		end
	end)
	if not ok then
		warn("Chariot Dodge error: " .. tostring(err))
	end
	roundOver = true

	local winners: { Player } = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not knocked[p] then
			table.insert(winners, p)
		end
	end

	-- after everyone has been moved out: clear the track and close the floor
	task.delay(0.5, function()
		stepConn:Disconnect()
		tiled.restore()
		folder:Destroy()
		moveTrapDoors(doors, false, 3)
		setPitOpen(false)
	end)
	return winners
end

return ChariotDodge
