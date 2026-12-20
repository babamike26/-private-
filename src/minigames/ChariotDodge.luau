--!strict
-- ChariotDodge (ModuleScript in ServerStorage > MiniGames)
-- The arena floor opens over the lava pit and chariots race laps around it, following the raked
-- loops in the sand (radius 140, 170 and 200). Stand on the sand between the loops and dodge.
-- The three gates in the arena wall get a stone gatehouse for the round (a porch with a pitch-dark passage
-- and a portcullis); chariots drive out of the dark onto the outer loop and swerve to the inner loops
-- (a red path flashes first). Get hit and you're flung, limp; you get up again unless you land in the lava.
-- Q (or the on-screen button) is a dive roll that can't be hit; a chariot passing right beside you gives a
-- short speed boost and a coin. Now and then two chariots race and crash, or one loses a wheel: the cart
-- tumbles and the horses run loose. In the last 15 seconds every gate keeps sending chariots.
-- The sand between the tracks falls away band by band: the band by the wall first (so nobody can hide
-- against the wall; a causeway stays in front of each gate), then two of the other three in a random order.
-- A band trembles and darkens before it goes, and falls in a wave from a random place or scattered.
-- Chariots leap a fallen band when they swerve across it.
-- The round starts with an explosion: the pit doors swing down like trap doors and sink into the lava,
-- then rise and swing shut again in cleanup (they end exactly at ClosedPivot).
-- For the round the arena sand is swapped for a tiled copy (so bands can fall); the original
-- ArenaSand, loop patterns and SandCollision are restored in cleanup.
-- All chariots race the same way round (like a Roman circus race) and keep a gap: they slow behind
-- the one in front and only swerve into a clear lane.
-- Client: ChariotDodgeClient applies the knockback. Remote: ReplicatedStorage.ChariotDodge (this round only).

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))

local ChariotDodge = {}
ChariotDodge.Name = "Chariot Dodge"
ChariotDodge.Description =
	"The pit is open and chariots are racing laps around it! Stay between the loops, dodge the chariots and don't fall in the lava!"

local ROUND_TIME = 100 -- seconds of racing
local LOOPS = { 140, 170, 200 } -- radii of the raked loops in the sand
local SAFE_BANDS = { { 116, 132 }, { 148, 162 }, { 178, 192 } } -- where players start
local HIT_HALF_WIDTH = 5.5 -- half the width of a chariot (two horses side by side)
local HIT_FRONT, HIT_BACK = 10.5, 10 -- hit box: horse heads in front, cart wheels behind the pivot
local HIT_HEIGHT = 14 -- players higher than this above the sand are safe
local FLING_SPEED = 95 -- along the chariot's path
local FLING_UP = 78
local RAGDOLL_TIME = 2.2 -- seconds limp after a hit; then you get up and carry on (unless you landed in lava)
local HIT_GRACE = 1 -- seconds after getting up before you can be hit again
local DIVE_COOLDOWN = 3
local DIVE_TIME = 0.45 -- a dive roll can't be hit for this long
local DODGE_NEAR = 5.5 -- a chariot passing this close beside you (without hitting) is a close dodge
local DODGE_SPEED, DODGE_BOOST_TIME = 24, 3 -- the reward: walk speed for a few seconds
local DODGE_COINS = 1
local FINALE_TIME = 15 -- the last seconds: every gate keeps sending chariots
local FINALE_CHARIOTS = 13
local CRASH_FIRST, CRASH_EVERY = 16, 11 -- seconds: the first crash or lost wheel, then roughly this often
local WRECK_TIME = 5 -- a wrecked cart knocks players down for this long
local WRECK_R = 9
local LOOSE_TIME = 11 -- loose horses run wild this long
local FALL_DEPTH = 14 -- this far under the sand you are in the lava of a fallen band
local BURN_TIME = 1.2
local WARN_TIME = 1.6 -- loop glows this long before a chariot enters
local SWERVE_WARN = 1.2 -- red path shows this long before a chariot changes loop
local SWERVE_TIME = 1.4 -- seconds a swerve takes
local RING_SEGMENTS = 64
local COLLAPSE_TIMES = { 8, 30, 52 } -- seconds into the round when the bands fall (the one by the wall first)
local INNER_INNER, INNER_OUTER = 109.3, 134 -- the band by the pit (loop 1 track at 140 stays)
local MID1_INNER, MID1_OUTER = 146, 164 -- the band between loops 1 and 2
local OUTER_INNER = 206 -- the band by the wall runs from here to the edge of the sand
local COLLAPSE_WARN = 3 -- seconds of trembling before a band falls
local GATE_CAUSEWAY = 0.11 -- radians either side of a gate where the outer band stays (the way in)
local GATE_FACE_R = 219.8 -- just in front of the dark arch on the arena wall
local GATE_DEPTH = 11 -- how far the archway reaches into the arena
local GATE_VEILS = 6 -- see-through black sheets inside the passage: things fade in from the dark
local ENTRY_R = 236 -- chariots start this far out, inside the wall behind the dark
local TURN_R = 14 -- radius of the turn from the gate onto the outer loop
local LEAP_HEIGHT = 4.5 -- a chariot leaps this high when it swerves across a fallen band
local SAND_INNER, SAND_OUTER = 109.3, 221 -- arena sand ring (the pit is inside 109)
local MOAT_INNER, MOAT_OUTER = 176, 194 -- the band between loops 2 and 3, over Floor.LavaMoat
local SAND_BOTTOM, SAND_TOP = -0.4, 1.0 -- same height as the SandCollision blocks
local TILE_COUNT = 64
local RACE_DIR = 1 -- every chariot laps the same way round, so none run head-on
local MIN_GAP = 30 -- studs a chariot keeps behind the one in front on the same loop
local LANE_WIDTH = 9 -- chariots closer than this in radius share a lane
local STRIDE = 13 -- studs travelled per gallop stride

-- difficulty over the round: t goes 0 -> 1
local function settings(t: number): (number, number, number)
	local maxChariots = 2 + math.floor(t * 7.5) -- 2 -> 9 on the track
	local speed = 62 + 63 * t -- studs per second: 62 -> 125 (each chariot runs 0.75 to 1.3 times this)
	local swerveChance = t < 0.05 and 0 or 0.3 + 0.35 * t -- chance per second that a chariot changes loop
	return maxChariots, speed, swerveChance
end

local WARN_COLOR = Color3.fromRGB(255, 40, 30)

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
				(math.abs(cf.RightVector.X) * sz.X + math.abs(cf.UpVector.X) * sz.Y + math.abs(cf.LookVector.X) * sz.Z)
					/ 2,
				(math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z)
					/ 2,
				(math.abs(cf.RightVector.Z) * sz.X + math.abs(cf.UpVector.Z) * sz.Y + math.abs(cf.LookVector.Z) * sz.Z)
					/ 2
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
		table.insert(
			infos,
			{ door = door, closed = closed, hinge = CFrame.new(hingePos), axis = out:Cross(Vector3.yAxis) }
		)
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
local function tileRing(
	parent: Instance,
	name: string,
	r0: number,
	r1: number,
	y0: number,
	y1: number,
	look: BasePart?,
	color: Color3,
	mat: Enum.Material,
	collide: boolean
): { Part }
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

type Band = { name: string, r0: number, r1: number, tiles: { Part }, fallen: boolean, warning: string, open: () -> () }
type Floor =
	{ restore: () -> (), bands: { Band }, shake: (band: Band, seconds: number) -> (), drop: (band: Band) -> () }

local function buildTiledFloor(parent: Instance, gateAngles: { number }): Floor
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
	local sandMat = Enum.Material.Sand
	local f = Instance.new("Folder")
	f.Name = "TiledFloor"
	f.Parent = parent
	local function sandRing(name: string, r0: number, r1: number): { Part }
		return tileRing(f, name, r0, r1, SAND_BOTTOM, SAND_TOP, sand, sandColor, sandMat, true)
	end
	-- tiled copy of the sand: four bands that can fall, with the three chariot tracks between them
	local innerTiles = sandRing("InnerBandTile", INNER_INNER, INNER_OUTER)
	sandRing("TrackTile", INNER_OUTER, MID1_INNER)
	local mid1Tiles = sandRing("Mid1BandTile", MID1_INNER, MID1_OUTER)
	sandRing("TrackTile", MID1_OUTER, MOAT_INNER)
	local mid2Tiles = sandRing("BandTile", MOAT_INNER, MOAT_OUTER)
	sandRing("TrackTile", MOAT_OUTER, OUTER_INNER)
	local outerAll = sandRing("OuterBandTile", OUTER_INNER, SAND_OUTER)
	-- the outer band keeps a causeway in front of each gate, so the chariots can still drive in
	local outerTiles = {}
	for i, tile in ipairs(outerAll) do
		local a = (i - 0.5) / TILE_COUNT * 2 * math.pi
		local keep = false
		for _, g in ipairs(gateAngles) do
			local d = math.abs((a - g + math.pi) % (2 * math.pi) - math.pi)
			if d < GATE_CAUSEWAY then
				keep = true
			end
		end
		if not keep then
			table.insert(outerTiles, tile)
		end
	end
	for _, r in ipairs(LOOPS) do
		local line = Color3.fromRGB(170, 140, 95)
		for _, t in
			ipairs(tileRing(f, "LoopLine", r - 0.7, r + 0.7, SAND_TOP, SAND_TOP + 0.06, nil, line, sandMat, false))
		do
			t.CastShadow = false
		end
	end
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
	-- a ring of lava with basalt walls under a band; its lights come on when the band falls
	local basalt = Enum.Material.Basalt
	local function lavaRing(
		name: string,
		r0: number,
		r1: number,
		innerWall: boolean,
		outerWall: boolean
	): { PointLight }
		local lights = {}
		local lavaColor = Color3.fromRGB(255, 90, 15)
		tileRing(f, name .. "Lava", r0 - 0.3, r1 + 0.5, -48, -40, nil, lavaColor, Enum.Material.CrackedLava, false)
		local glow = Color3.fromRGB(255, 120, 30)
		for _, t in
			ipairs(tileRing(f, name .. "Glow", r0 - 0.3, r1 + 0.5, -39.9, -39.7, nil, glow, Enum.Material.Neon, false))
		do
			t.Transparency = 0.45
			t.CastShadow = false
		end
		local wallColor = Color3.fromRGB(60, 45, 40)
		local walls = {}
		if outerWall then
			table.insert(walls, tileRing(f, name .. "Wall", r1, r1 + 1.5, -50, -0.45, wallRef, wallColor, basalt, true))
		end
		if innerWall then
			table.insert(walls, tileRing(f, name .. "Wall", r0 - 1.5, r0, -50, -0.45, wallRef, wallColor, basalt, true))
		end
		for _, ring in ipairs(walls) do
			for i, t in ipairs(ring) do
				if i % 8 == 0 then
					local l = Instance.new("PointLight")
					l.Range = 40
					l.Brightness = 2.5
					l.Color = Color3.fromRGB(255, 110, 35)
					l.Enabled = false
					l.Parent = t
					table.insert(lights, l)
				end
			end
		end
		tileRing(f, name .. "Bed", r0 - 2, r1 + 1.5, -50, -48, nil, Color3.fromRGB(40, 30, 25), basalt, true)
		return lights
	end
	local innerLights = lavaRing("Inner", INNER_INNER, INNER_OUTER, false, true)
	local mid1Lights = lavaRing("Mid1", MID1_INNER, MID1_OUTER, true, true)
	local outerLights = lavaRing("Outer", OUTER_INNER, SAND_OUTER, true, true)
	local function lightUp(lights: { PointLight })
		for _, l in ipairs(lights) do
			l.Enabled = true
		end
	end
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

	-- before a band falls its tiles tremble and darken (no lines on the sand)
	local function shake(band: Band, seconds: number)
		local homes = table.create(#band.tiles)
		local colors = table.create(#band.tiles)
		for i, tile in ipairs(band.tiles) do
			homes[i] = tile.CFrame
			colors[i] = tile.Color
		end
		local dark = Color3.fromRGB(120, 78, 50)
		local t0 = os.clock()
		while os.clock() - t0 < seconds do
			local k = (os.clock() - t0) / seconds
			for i, tile in ipairs(band.tiles) do
				if tile.Parent then
					local amp = 0.05 + 0.3 * k
					tile.CFrame = homes[i]
						* CFrame.new(0, (math.random() - 0.5) * amp, 0)
						* CFrame.Angles((math.random() - 0.5) * 0.02 * k, 0, (math.random() - 0.5) * 0.02 * k)
					tile.Color = colors[i]:Lerp(dark, k * 0.6)
				end
			end
			task.wait(1 / 15)
		end
		for i, tile in ipairs(band.tiles) do
			if tile.Parent then
				tile.CFrame = homes[i]
			end
		end
	end

	-- the tiles go in a wave from a random place in a random direction, or scattered at random
	local function drop(band: Band)
		band.fallen = true
		band.open()
		local n = #band.tiles
		local start = math.random(1, n)
		local dirSign = if math.random() < 0.5 then 1 else -1
		local scatter = math.random() < 0.35
		for i, tile in ipairs(band.tiles) do
			local order = ((i - start) * dirSign) % n
			local wait = if scatter then math.random() * 2.2 else order * 0.045 + math.random() * 0.12
			task.delay(wait, function()
				if not tile.Parent then
					return
				end
				tile.CanCollide = false
				tile.CanQuery = false
				local from = tile.CFrame
				local tilt = CFrame.Angles(math.rad(math.random(-25, 25)), 0, math.rad(math.random(-25, 25)))
				local steps = 45
				for k = 1, steps do
					local e = k / steps
					tile.CFrame = (from - Vector3.new(0, 42 * e * e, 0)) * tilt:Lerp(CFrame.identity, 1 - e)
					tile.Transparency = math.max(0, (e - 0.75) * 4)
					task.wait(1 / 30)
				end
				tile.Transparency = 1
			end)
		end
	end

	local bands: { Band } = {
		{
			name = "outer",
			r0 = OUTER_INNER,
			r1 = SAND_OUTER,
			tiles = outerTiles,
			fallen = false,
			warning = "The ground by the wall is giving way! Get off the wall!",
			open = function()
				lightUp(outerLights)
			end,
		},
		{
			name = "inner",
			r0 = INNER_INNER,
			r1 = INNER_OUTER,
			tiles = innerTiles,
			fallen = false,
			warning = "The ground by the pit is giving way! Move away from the pit!",
			open = function()
				for _, w in ipairs(pitWalls) do
					hide(w)
				end
				lightUp(innerLights)
			end,
		},
		{
			name = "mid1",
			r0 = MID1_INNER,
			r1 = MID1_OUTER,
			tiles = mid1Tiles,
			fallen = false,
			warning = "The ground between the inner tracks is giving way!",
			open = function()
				lightUp(mid1Lights)
			end,
		},
		{
			name = "mid2",
			r0 = MOAT_INNER,
			r1 = MOAT_OUTER,
			tiles = mid2Tiles,
			fallen = false,
			warning = "The ground between the outer tracks is giving way!",
			open = function()
				setMoatOpen(lavaMoat, true)
			end,
		},
	}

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

	return { restore = restore, bands = bands, shake = shake, drop = drop }
end

-- ===== chariot model =====
-- A two-horse racing chariot facing -Z (forward); its pivot sits on the sand between the horses and the cart.
-- It is made of "bones": anchored parts that the script moves every frame, each with its other parts welded on.
type Bone = {
	part: BasePart,
	offset: CFrame, -- the bone's place relative to the chariot pivot
	kind: string,
	hip: CFrame?, -- legs: the joint the upper leg swings about (relative to the pivot)
	knee: CFrame?, -- lower legs: the joint below the hip
	phase: number,
	front: boolean,
}

local TEAMS = {
	{ cloth = Color3.fromRGB(170, 30, 30), trim = Color3.fromRGB(212, 175, 55) },
	{ cloth = Color3.fromRGB(40, 80, 170), trim = Color3.fromRGB(225, 225, 230) },
	{ cloth = Color3.fromRGB(40, 130, 60), trim = Color3.fromRGB(212, 175, 55) },
	{ cloth = Color3.fromRGB(235, 232, 220), trim = Color3.fromRGB(150, 28, 28) },
}
local HORSE_COATS = {
	{ coat = Color3.fromRGB(110, 70, 40), hair = Color3.fromRGB(40, 28, 20) },
	{ coat = Color3.fromRGB(232, 226, 214), hair = Color3.fromRGB(200, 195, 185) },
	{ coat = Color3.fromRGB(48, 38, 32), hair = Color3.fromRGB(20, 16, 14) },
	{ coat = Color3.fromRGB(150, 92, 48), hair = Color3.fromRGB(232, 220, 190) },
}
local LEATHER = Color3.fromRGB(70, 48, 32)
local SKIN = Color3.fromRGB(230, 190, 150)
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0)

local function buildChariot(parent: Instance, floorY: number): (Model, { Bone })
	local m = Instance.new("Model")
	m.Name = "Chariot"
	local base = CFrame.new(0, floorY, 0)
	local bones: { Bone } = {}
	local smooth = Enum.Material.SmoothPlastic
	local wood = Enum.Material.Wood
	local metal = Enum.Material.Metal
	local cloth = Enum.Material.Fabric
	local ball = Enum.PartType.Ball
	local cyl = Enum.PartType.Cylinder
	local team = TEAMS[math.random(1, #TEAMS)]

	local function bone(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		kind: string,
		shape: Enum.PartType?
	): Bone
		local p = part(m, name, size, base * cf, color, mat, shape)
		local b: Bone = { part = p, offset = cf, kind = kind, hip = nil, knee = nil, phase = 0, front = false }
		table.insert(bones, b)
		return b
	end
	local function on(
		b: Bone,
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = part(m, name, size, base * cf, color, mat, shape)
		p.Anchored = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = b.part
		w.Part1 = p
		w.Parent = p
		return p
	end

	-- cart: a light platform with a curved breastwork, behind the horses at +Z
	local cart = bone(
		"CartFloor",
		Vector3.new(4.6, 0.4, 3.8),
		CFrame.new(0, 2.7, 6.4),
		LEATHER,
		Enum.Material.WoodPlanks,
		"cart"
	)
	for i = -2, 2 do
		local a = math.rad(i * 36)
		local cf = CFrame.new(math.sin(a) * 2.25, 4.2, 6.9 - math.cos(a) * 2.25) * CFrame.Angles(0, -a, 0)
		on(cart, "Breastwork", Vector3.new(1.55, 2.7, 0.3), cf, team.cloth, Enum.Material.WoodPlanks)
		on(cart, "BreastRail", Vector3.new(1.6, 0.3, 0.42), cf * CFrame.new(0, 1.5, 0), team.trim, metal)
		on(cart, "BreastFoot", Vector3.new(1.6, 0.25, 0.4), cf * CFrame.new(0, -1.3, 0), team.trim, metal)
	end
	on(cart, "Emblem", Vector3.new(0.2, 1.3, 1.3), CFrame.new(0, 4.3, 4.56) * ALONG_Z, team.trim, metal, cyl)
	for _, s in ipairs({ -1, 1 }) do
		on(cart, "SideRail", Vector3.new(0.3, 0.3, 2.2), CFrame.new(s * 2.2, 4.6, 7.7), team.trim, metal)
		on(cart, "SidePost", Vector3.new(0.3, 1.9, 0.3), CFrame.new(s * 2.2, 3.75, 8.6), LEATHER, wood)
	end
	on(cart, "Axle", Vector3.new(8, 0.45, 0.45), CFrame.new(0, 2.3, 6.9), LEATHER, wood, cyl)
	local poleFrom, poleTo = Vector3.new(0, 2.7, 4.6), Vector3.new(0, 6.25, -5.7)
	local poleCF = CFrame.lookAt((poleFrom + poleTo) / 2, poleTo)
	on(cart, "Pole", Vector3.new(0.4, 0.4, (poleTo - poleFrom).Magnitude), poleCF, LEATHER, wood)
	on(cart, "Yoke", Vector3.new(6.4, 0.4, 0.5), CFrame.new(0, 6.3, -5.7), LEATHER, wood)
	for _, s in ipairs({ -1, 1 }) do
		local from, to = Vector3.new(s * 0.5, 6.1, 5.2), Vector3.new(s * 2.3, 8.2, -8.6)
		on(
			cart,
			"Rein",
			Vector3.new(0.12, 0.12, (to - from).Magnitude),
			CFrame.lookAt((from + to) / 2, to),
			LEATHER,
			cloth
		)
	end
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(215, 190, 140))
	dust.Size = NumberSequence.new(2, 7)
	dust.Transparency = NumberSequence.new(0.4, 1)
	dust.Lifetime = NumberRange.new(0.8, 1.6)
	dust.Rate = 55
	dust.Speed = NumberRange.new(2, 6)
	dust.SpreadAngle = Vector2.new(40, 40)
	dust.Parent = cart.part
	local hooves = Instance.new("Sound")
	hooves.Name = "Hooves"
	hooves.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
	hooves.Looped = true
	hooves.PlaybackSpeed = 1.6
	hooves.Volume = 0.8
	hooves.RollOffMaxDistance = 220
	hooves.Parent = cart.part
	hooves:Play()

	-- spoked wheels
	for _, s in ipairs({ -1, 1 }) do
		local hub = CFrame.new(s * 3.7, 2.3, 6.9)
		local wheel = bone("WheelHub", Vector3.new(0.9, 1, 1), hub, team.trim, metal, "wheel", cyl)
		for i = 0, 11 do
			local a = i * math.pi / 6
			local cf = hub * CFrame.Angles(a, 0, 0) * CFrame.new(0, 2.15, 0)
			on(wheel, "WheelRim", Vector3.new(0.5, 0.4, 1.25), cf, LEATHER, wood)
		end
		for i = 0, 3 do
			local cf = hub * CFrame.Angles(i * math.pi / 4, 0, 0)
			on(wheel, "Spoke", Vector3.new(0.25, 4.1, 0.25), cf, Color3.fromRGB(110, 78, 50), wood)
		end
	end

	-- the charioteer leans forward over the breastwork; the cape streams behind
	local driver = bone(
		"DriverBody",
		Vector3.new(1.8, 2.3, 1),
		CFrame.new(0, 5.6, 6.5) * CFrame.Angles(math.rad(-12), 0, 0),
		team.cloth,
		cloth,
		"driver"
	)
	local dcf = driver.offset
	on(driver, "Breastplate", Vector3.new(1.9, 1.5, 0.3), dcf * CFrame.new(0, 0.3, -0.5), team.trim, metal)
	on(driver, "Belt", Vector3.new(1.9, 0.35, 1.1), dcf * CFrame.new(0, -0.9, 0), LEATHER, cloth)
	on(driver, "Head", Vector3.new(1.25, 1.25, 1.25), dcf * CFrame.new(0, 1.85, 0), SKIN, smooth, ball)
	on(driver, "Helmet", Vector3.new(1.45, 0.9, 1.45), dcf * CFrame.new(0, 2.3, 0.05), team.trim, metal)
	on(driver, "Crest", Vector3.new(0.3, 1, 1.7), dcf * CFrame.new(0, 3.05, 0.1), team.cloth, cloth)
	for _, s in ipairs({ -1, 1 }) do
		on(driver, "Leg", Vector3.new(0.7, 2, 0.8), CFrame.new(s * 0.5, 3.8, 6.8), SKIN, smooth)
		local arm = dcf * CFrame.new(s * 1.1, 0.4, -0.9) * CFrame.Angles(math.rad(-70), 0, 0)
		on(driver, "Arm", Vector3.new(0.55, 1.9, 0.55), arm, SKIN, smooth)
	end
	local whipFrom, whipTo = Vector3.new(1.2, 6.4, 5.3), Vector3.new(2.6, 9.6, 2.6)
	on(
		driver,
		"Whip",
		Vector3.new(0.12, 0.12, (whipTo - whipFrom).Magnitude),
		CFrame.lookAt((whipFrom + whipTo) / 2, whipTo),
		LEATHER,
		cloth
	)
	local cape = bone(
		"Cape",
		Vector3.new(1.7, 2.9, 0.15),
		CFrame.new(0, 5.2, 7.5) * CFrame.Angles(math.rad(28), 0, 0),
		team.cloth,
		cloth,
		"cape"
	)
	cape.hip = CFrame.new(0, 6.6, 7.1)

	-- two horses in front
	local coat = HORSE_COATS[math.random(1, #HORSE_COATS)]
	for _, s in ipairs({ -1, 1 }) do
		local x = s * 2.3
		local phase = if s > 0 then 0.45 else 0
		local body = bone(
			"HorseBody",
			Vector3.new(4.6, 2.5, 2.5),
			CFrame.new(x, 5.25, -4.2) * ALONG_Z,
			coat.coat,
			smooth,
			"body",
			cyl
		)
		body.phase = phase
		on(body, "Chest", Vector3.new(2.7, 2.7, 2.7), CFrame.new(x, 5.35, -6.3), coat.coat, smooth, ball)
		on(body, "Rump", Vector3.new(2.85, 2.85, 2.85), CFrame.new(x, 5.4, -2.1), coat.coat, smooth, ball)
		on(body, "Collar", Vector3.new(2.75, 2.75, 0.4), CFrame.new(x, 5.4, -5.7), team.trim, metal)
		on(body, "SaddleCloth", Vector3.new(2.6, 0.2, 1.8), CFrame.new(x, 6.55, -4), team.cloth, cloth)
		on(body, "Girth", Vector3.new(2.6, 2.6, 0.25), CFrame.new(x, 5.3, -4.4), LEATHER, cloth)
		local neckCF = CFrame.new(x, 7.3, -7.5) * CFrame.Angles(math.rad(-38), 0, 0)
		local neck = bone("HorseNeck", Vector3.new(1.15, 3.6, 1.6), neckCF, coat.coat, smooth, "head")
		neck.phase = phase
		neck.hip = CFrame.new(x, 6.2, -6.6)
		on(neck, "Mane", Vector3.new(0.3, 3.4, 0.7), neckCF * CFrame.new(0, 0.1, 1), coat.hair, cloth)
		local headCF = CFrame.new(x, 8.75, -9.25) * CFrame.Angles(math.rad(-32), 0, 0)
		on(neck, "Head", Vector3.new(1.05, 1.35, 2.5), headCF, coat.coat, smooth)
		on(neck, "Muzzle", Vector3.new(0.85, 0.95, 1.1), headCF * CFrame.new(0, -0.15, -1.6), coat.coat, smooth)
		on(neck, "Bridle", Vector3.new(1.15, 1.45, 0.2), headCF * CFrame.new(0, 0, -0.9), team.trim, metal)
		on(neck, "Plume", Vector3.new(0.35, 1.3, 0.8), headCF * CFrame.new(0, 1.2, 0.9), team.cloth, cloth)
		for _, e in ipairs({ -1, 1 }) do
			on(neck, "Ear", Vector3.new(0.25, 0.6, 0.3), headCF * CFrame.new(e * 0.35, 0.9, 1), coat.coat, smooth)
			on(
				neck,
				"Eye",
				Vector3.new(0.12, 0.22, 0.22),
				headCF * CFrame.new(e * 0.54, 0.25, -0.2),
				Color3.new(0, 0, 0),
				smooth
			)
		end
		local tail = bone(
			"HorseTail",
			Vector3.new(0.55, 2.9, 0.55),
			CFrame.new(x, 4.6, -0.55) * CFrame.Angles(math.rad(-24), 0, 0),
			coat.hair,
			cloth,
			"tail"
		)
		tail.hip = CFrame.new(x, 5.9, -0.9)
		tail.phase = phase
		for _, front in ipairs({ true, false }) do
			local z = if front then -6.1 else -2.2
			for _, lx in ipairs({ -0.65, 0.65 }) do
				local hip = CFrame.new(x + lx, 4.4, z)
				local knee = CFrame.new(x + lx, 2.2, z)
				local legPhase = (if front then 0 else math.pi * 0.9) + (if lx * s > 0 then 0.35 else 0) + phase
				local upper = bone(
					"HorseLeg",
					Vector3.new(0.75, 2.5, 0.85),
					CFrame.new(x + lx, 3.3, z),
					coat.coat,
					smooth,
					"upper"
				)
				upper.hip, upper.phase, upper.front = hip, legPhase, front
				local lower = bone(
					"HorseShin",
					Vector3.new(0.5, 2, 0.55),
					CFrame.new(x + lx, 1.25, z),
					coat.coat,
					smooth,
					"lower"
				)
				lower.hip, lower.knee, lower.phase, lower.front = hip, knee, legPhase, front
				on(lower, "Hoof", Vector3.new(0.65, 0.45, 0.75), CFrame.new(x + lx, 0.22, z - 0.05), coat.hair, smooth)
			end
		end
	end
	m.WorldPivot = base
	m.Parent = parent
	return m, bones
end

-- Places every bone of a chariot for this frame (one BulkMoveTo per chariot). `lift` raises the whole
-- chariot (a leap over a fallen band), `pitch` tips its nose up or down.
local function poseChariot(bones: { Bone }, pivot: CFrame, gait: number, wheelSpin: number, speedK: number)
	local parts, cfs = table.create(#bones), table.create(#bones)
	local reach = math.rad(26 + 16 * speedK)
	for i, b in ipairs(bones) do
		local cf: CFrame
		local hip = b.hip
		if (b.kind == "upper" or b.kind == "lower") and hip then
			local swing = math.sin(gait + b.phase) * reach
			local thigh = pivot * hip * CFrame.Angles(swing, 0, 0) * hip:Inverse()
			local knee = b.knee
			if b.kind == "lower" and knee then
				-- the shin folds up while the leg comes forward, and stretches out as it strikes the ground
				local fold = math.max(0, math.cos(gait + b.phase)) * math.rad(62)
				cf = thigh
					* knee
					* CFrame.Angles(if b.front then -fold else fold * 0.75, 0, 0)
					* knee:Inverse()
					* b.offset
			else
				cf = thigh * b.offset
			end
		elseif b.kind == "body" then
			local s = math.sin(gait + b.phase)
			cf = pivot * CFrame.new(0, math.abs(s) * 0.5, 0) * b.offset * CFrame.Angles(0, 0, s * math.rad(3.5))
		elseif b.kind == "head" and hip then
			local nod = math.sin(gait + b.phase + 0.7)
			cf = pivot
				* CFrame.new(0, math.abs(math.sin(gait + b.phase)) * 0.5, 0)
				* hip
				* CFrame.Angles(nod * math.rad(9), 0, 0)
				* hip:Inverse()
				* b.offset
		elseif b.kind == "tail" and hip then
			local sway = math.sin(gait * 0.5 + b.phase)
			cf = pivot
				* CFrame.new(0, math.abs(math.sin(gait + b.phase)) * 0.5, 0)
				* hip
				* CFrame.Angles(math.rad(-18) * speedK + math.sin(gait + b.phase) * 0.12, sway * 0.25, 0)
				* hip:Inverse()
				* b.offset
		elseif b.kind == "wheel" then
			cf = pivot
				* CFrame.new(0, math.abs(math.sin(gait * 2)) * 0.08, 0)
				* b.offset
				* CFrame.Angles(-wheelSpin, 0, 0)
		elseif b.kind == "cart" or b.kind == "driver" then
			cf = pivot * CFrame.new(0, math.abs(math.sin(gait * 2)) * 0.12, 0) * b.offset
		elseif b.kind == "cape" and hip then
			local flap = math.rad(22) * speedK + math.sin(gait * 1.7) * math.rad(10)
			cf = pivot * hip * CFrame.Angles(flap, 0, 0) * hip:Inverse() * b.offset
		else
			cf = pivot * b.offset
		end
		parts[i] = b.part
		cfs[i] = cf
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ===== the gates in the arena wall =====
-- Each gate in Colosseum.Decor is a dark arch disc on the wall (GateArch) with a plank door (GateDoor) and
-- bars (GateBar) in front. For the round the door and bars are hidden and a stone archway is built around
-- the dark arch: a barrel-vaulted porch whose inside fades to pure black, with an arched portcullis.
-- Chariots drive out of the dark.
type Gate = {
	angle: number,
	out: Vector3,
	frame: CFrame, -- on the sand at the wall, looking at the middle of the arena
	hidden: { { part: BasePart, transparency: number } },
	grille: { BasePart },
	home: { CFrame },
	drop: number,
}

local STONE_LIGHT = Color3.fromRGB(214, 200, 172)
local STONE_DARK = Color3.fromRGB(150, 138, 118)
local IRON = Color3.fromRGB(46, 46, 50)

local function buildGates(parent: Instance, floorY: number): { Gate }
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("Decor")
	local found: { { out: Vector3, radius: number, spring: number, parts: { BasePart } } } = {}
	local sandTop = floorY - 0.4
	if decor then
		for _, d in ipairs(decor:GetChildren()) do
			if d.Name == "GateArch" and d:IsA("BasePart") then
				local p = Vector3.new(d.Position.X, 0, d.Position.Z)
				local out = if p.Magnitude > 1 then p.Unit else Vector3.xAxis
				local radius = math.clamp(d.Size.Y / 2, 10, 18)
				table.insert(found, { out = out, radius = radius, spring = d.Position.Y - sandTop, parts = {} })
			end
		end
		for _, d in ipairs(decor:GetChildren()) do
			if (d.Name == "GateBar" or d.Name == "GateDoor") and d:IsA("BasePart") then
				for _, g in ipairs(found) do
					if (Vector3.new(d.Position.X, 0, d.Position.Z) - g.out * 220).Magnitude < 30 then
						table.insert(g.parts, d)
						break
					end
				end
			end
		end
	end
	if #found == 0 then
		for _, deg in ipairs({ 0, 180, 270 }) do
			local a = math.rad(deg)
			table.insert(
				found,
				{ out = Vector3.new(math.cos(a), 0, math.sin(a)), radius = 14, spring = 14, parts = {} }
			)
		end
	end
	local gates: { Gate } = {}
	local stone = Enum.Material.Sandstone
	local black = Color3.new(0, 0, 0)
	for gi, g in ipairs(found) do
		local R = g.radius -- the arch's radius: half the width of the opening
		local S = g.spring -- height where the round top starts
		local D = GATE_DEPTH
		local at = g.out * GATE_FACE_R + Vector3.new(0, sandTop, 0)
		local frame = CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
		local model = Instance.new("Model")
		model.Name = "Gatehouse" .. gi
		model.Parent = parent
		local function block(
			name: string,
			size: Vector3,
			cf: CFrame,
			color: Color3,
			mat: Enum.Material,
			collide: boolean
		): Part
			local p = part(model, name, size, frame * cf, color, mat)
			p.CanCollide = collide
			p.CanQuery = collide
			return p
		end
		local hidden = {}
		for _, p in ipairs(g.parts) do
			table.insert(hidden, { part = p, transparency = p.Transparency })
			p.Transparency = 1
		end
		-- pure black over the dark arch at the back, then veils of shadow in front of it: anything coming
		-- out of the passage fades in from nothing
		local function archFill(name: string, z: number, color: Color3, mat: Enum.Material, transparency: number)
			local sheets = { block(name, Vector3.new(R * 2, S, 0.1), CFrame.new(0, S / 2, z), color, mat, false) }
			local strips = 9
			for i = 1, strips do
				local y0, y1 = (i - 1) / strips * R, i / strips * R
				local half = math.sqrt(math.max(0, R * R - ((y0 + y1) / 2) ^ 2))
				local cf = CFrame.new(0, S + (y0 + y1) / 2, z)
				table.insert(sheets, block(name, Vector3.new(half * 2, y1 - y0, 0.1), cf, color, mat, false))
			end
			for _, p in ipairs(sheets) do
				p.Transparency = transparency
				p.CastShadow = false
			end
		end
		archFill("Shadow", 0.15, black, Enum.Material.Neon, 0)
		for i = 1, GATE_VEILS do
			archFill("ShadowVeil", -(i - 0.5) * (D * 0.8 / GATE_VEILS), black, Enum.Material.SmoothPlastic, 0.5)
		end
		-- the lining of the passage darkens with depth
		local slices = 4
		local ring = 12
		for i = 1, slices do
			local k = (i - 0.5) / slices -- 0 at the mouth, 1 at the back
			local z = -D + (i - 0.5) * (D / slices)
			local shade = Color3.fromRGB(78, 68, 58):Lerp(black, 0.25 + 0.75 * k)
			local len = D / slices + 0.05
			for _, s in ipairs({ -1, 1 }) do
				block(
					"PassageWall",
					Vector3.new(0.4, S, len),
					CFrame.new(s * (R - 0.2), S / 2, z),
					shade,
					Enum.Material.Slate,
					false
				)
			end
			for j = 1, ring do
				local a = (j - 0.5) / ring * math.pi
				local cf = CFrame.new(math.cos(a) * (R - 0.2), S + math.sin(a) * (R - 0.2), z)
					* CFrame.Angles(0, 0, a - math.pi / 2)
				block(
					"PassageVault",
					Vector3.new(math.pi * R / ring + 0.15, 0.4, len),
					cf,
					shade,
					Enum.Material.Slate,
					false
				)
			end
			local ground = Color3.fromRGB(150, 128, 92):Lerp(black, k)
			block(
				"PassageFloor",
				Vector3.new(R * 2, 0.12, len),
				CFrame.new(0, 0.5, z),
				ground,
				Enum.Material.Sand,
				false
			)
		end
		-- the stone archway: piers, imposts and a ring of voussoirs with a keystone
		local T = 4 -- thickness of the stonework around the opening
		for _, s in ipairs({ -1, 1 }) do
			local x = s * (R + T / 2)
			block("Pier", Vector3.new(T, S, D + 0.6), CFrame.new(x, S / 2, -D / 2), STONE_LIGHT, stone, true)
			block("PierBase", Vector3.new(T + 1, 1.8, D + 1.6), CFrame.new(x, 0.9, -D / 2), STONE_DARK, stone, true)
			block("Impost", Vector3.new(T + 1, 1.2, D + 1.6), CFrame.new(x, S - 0.2, -D / 2), STONE_DARK, stone, true)
			local torch = block(
				"TorchBowl",
				Vector3.new(1.4, 0.7, 1.4),
				CFrame.new(x, S * 0.6, -D - 1.2),
				IRON,
				Enum.Material.Metal,
				false
			)
			block(
				"TorchArm",
				Vector3.new(0.3, 0.3, 1.2),
				CFrame.new(x, S * 0.6 - 0.3, -D - 0.6),
				IRON,
				Enum.Material.Metal,
				false
			)
			local fire = Instance.new("Fire")
			fire.Size = 5
			fire.Heat = 9
			fire.Parent = torch
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 170, 90)
			light.Range = 22
			light.Parent = torch
		end
		local stones = 13
		for j = 1, stones do
			local a = (j - 0.5) / stones * math.pi
			local mid = R + T / 2
			local cf = CFrame.new(math.cos(a) * mid, S + math.sin(a) * mid, -D / 2)
				* CFrame.Angles(0, 0, a - math.pi / 2)
			local key = j == (stones + 1) / 2
			local size = Vector3.new(
				math.pi * (R + T) / stones + 0.1,
				if key then T + 1.4 else T,
				D + (if key then 1.4 else 0.6)
			)
			local color = if key then Color3.fromRGB(176, 128, 60) elseif j % 2 == 0 then STONE_LIGHT else STONE_DARK
			block(
				if key then "Keystone" else "Voussoir",
				size,
				cf,
				color,
				if key then Enum.Material.Metal else stone,
				true
			)
		end
		-- the portcullis at the mouth follows the arch; it sinks into the sand to open
		local grille: { BasePart } = {}
		local bars = math.max(6, math.floor(R * 2 / 2.3))
		for i = 1, bars - 1 do
			local x = -R + i * (R * 2 / bars)
			local h = S + math.sqrt(math.max(0, R * R - x * x)) - 0.3
			table.insert(
				grille,
				block("Bar", Vector3.new(0.5, h, 0.5), CFrame.new(x, h / 2, -D + 0.5), IRON, Enum.Material.Metal, false)
			)
		end
		for _, y in ipairs({ S * 0.3, S * 0.75, S + R * 0.45 }) do
			local half = if y > S then math.sqrt(math.max(0, R * R - (y - S) * (y - S))) else R
			table.insert(
				grille,
				block(
					"CrossBar",
					Vector3.new(half * 2 - 0.4, 0.5, 0.6),
					CFrame.new(0, y, -D + 0.5),
					IRON,
					Enum.Material.Metal,
					false
				)
			)
		end
		local home = table.create(#grille)
		for i, p in ipairs(grille) do
			home[i] = p.CFrame
		end
		table.insert(gates, {
			angle = math.atan2(g.out.Z, g.out.X),
			out = g.out,
			frame = frame,
			hidden = hidden,
			grille = grille,
			home = home,
			drop = S + R + 1,
		})
	end
	return gates
end

local function moveGrilles(gates: { Gate }, open: boolean, seconds: number)
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = t * t * (3 - 2 * t)
		local amount = if open then e else 1 - e
		for _, g in ipairs(gates) do
			local out = table.create(#g.grille)
			for i, cf in ipairs(g.home) do
				out[i] = cf - Vector3.new(0, g.drop * amount, 0)
			end
			workspace:BulkMoveTo(g.grille, out, Enum.BulkMoveMode.FireCFrameChanged)
		end
		if t >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

local function restoreGates(gates: { Gate })
	for _, g in ipairs(gates) do
		for _, h in ipairs(g.hidden) do
			if h.part.Parent then
				h.part.Transparency = h.transparency
			end
		end
	end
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
			local p = part(
				parent,
				"LoopWarning" .. li,
				Vector3.new(HIT_HALF_WIDTH * 2, 0.2, len),
				CFrame.lookAt(pos, pos + tangent),
				WARN_COLOR,
				Enum.Material.Neon
			)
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
local function swervePath(
	parent: Instance,
	floorY: number,
	fromR: number,
	toR: number,
	angle: number,
	dirSign: number,
	angSpeed: number
): { Part }
	local parts = {}
	local n = 8
	for i = 0, n do
		local k = i / n
		local a = angle + dirSign * angSpeed * (SWERVE_WARN + SWERVE_TIME * k)
		local r = fromR + (toR - fromR) * (k * k * (3 - 2 * k))
		local pos = Vector3.new(math.cos(a) * r, floorY + 0.14, math.sin(a) * r)
		local p = part(
			parent,
			"SwerveWarning",
			Vector3.new(HIT_HALF_WIDTH * 2, 0.2, 8),
			CFrame.new(pos),
			WARN_COLOR,
			Enum.Material.Neon
		)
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
	local gates = buildGates(folder, floorY)
	local gateAngles = {}
	for i, g in ipairs(gates) do
		gateAngles[i] = g.angle
	end
	local tiled = buildTiledFloor(folder, gateAngles)

	local oldRemote = ReplicatedStorage:FindFirstChild("ChariotDodge")
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "ChariotDodge"
	remote.Parent = ReplicatedStorage

	-- players start on the sand between the loops, facing the middle
	for _, player in ipairs(ctx.Players) do
		local band = SAFE_BANDS[math.random(1, #SAFE_BANDS)]
		local a = math.random() * 2 * math.pi
		local r = band[1] + math.random() * (band[2] - band[1])
		local pos = Vector3.new(math.cos(a) * r, floorY + 3.5, math.sin(a) * r)
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
	end

	-- countdown, then an explosion blows the pit doors down like trap doors and the gates open
	local doors = doorInfos()
	for i = 3, 1, -1 do
		ctx.SetStatus("Stay between the loops... " .. i)
		task.wait(1)
	end
	explode(Vector3.new(0, floorY + 2, 0))
	setPitOpen(true)
	task.spawn(moveTrapDoors, doors, true, 2.5)
	task.spawn(moveGrilles, gates, true, 2)
	ctx.SetStatus("BOOM! The gates are opening!")

	local knocked: { [Player]: boolean } = {}
	local roundOver = false
	type Chariot = {
		model: Model,
		anim: { Bone },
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
		gate: Gate?, -- set while it drives in from a gate
		entry: number, -- distance driven along the way in
		pos: Vector3,
		dir: Vector3,
		loose: boolean, -- the cart is gone: just the horses, running wild
		looseUntil: number,
		ram: any, -- the chariot ahead that this one is racing (they crash when it catches up)
		pace: number, -- this team's own pace: its speed is the round's speed times this
		swerveTime: number, -- how long this swerve takes (some cut across fast, some drift)
	}
	local chariots: { Chariot } = {}
	local pending = 0 -- chariots announced but not on the track yet

	local downUntil: { [Player]: number } = {}
	local diveUntil: { [Player]: number } = {}
	local nextDive: { [Player]: number } = {}

	-- limp for a moment: the character's joints are swapped for ball sockets, then put back
	local function ragdoll(character: Model, seconds: number)
		local motors: { Motor6D } = {}
		local sockets: { Instance } = {}
		for _, m in ipairs(character:GetDescendants()) do
			if
				m:IsA("Motor6D")
				and m.Enabled
				and m.Part0
				and m.Part1
				and m.Name ~= "Root"
				and m.Name ~= "RootJoint"
			then
				local a0 = m.Part0:FindFirstChild(m.Name .. "RigAttachment")
				local a1 = m.Part1:FindFirstChild(m.Name .. "RigAttachment")
				if a0 and a1 and a0:IsA("Attachment") and a1:IsA("Attachment") then
					local socket = Instance.new("BallSocketConstraint")
					socket.Name = "ChariotRagdoll"
					socket.Attachment0 = a0
					socket.Attachment1 = a1
					socket.LimitsEnabled = true
					socket.UpperAngle = 55
					socket.TwistLimitsEnabled = true
					socket.TwistLowerAngle = -40
					socket.TwistUpperAngle = 40
					socket.Parent = m.Part0
					m.Enabled = false
					table.insert(motors, m)
					table.insert(sockets, socket)
				end
			end
		end
		task.delay(seconds, function()
			for _, m in ipairs(motors) do
				if m.Parent then
					m.Enabled = true
				end
			end
			for _, socket in ipairs(sockets) do
				socket:Destroy()
			end
		end)
	end

	-- a hit throws you, limp, along the chariot's path; you get up again unless you land in the lava
	local function knockOut(player: Player, root: BasePart, dir: Vector3, speed: number)
		downUntil[player] = os.clock() + RAGDOLL_TIME + HIT_GRACE
		local out = Vector3.new(root.Position.X, 0, root.Position.Z)
		out = out.Magnitude > 0.1 and out.Unit or Vector3.new(1, 0, 0)
		local side = if math.random() < 0.5 then 1 else -1
		local across = Vector3.new(-dir.Z, 0, dir.X) * side
		local power = math.clamp(speed / 80, 0.7, 1.4)
		local vel = (dir * FLING_SPEED + across * 30 + out * 10) * power + Vector3.new(0, FLING_UP, 0)
		local spin = Vector3.new(math.random(-9, 9), math.random(-6, 6), math.random(-9, 9))
		if TestBots.isBot(player) then
			TestBots.push(player, vel)
		else
			local character = root.Parent
			if character and character:IsA("Model") then
				ragdoll(character, RAGDOLL_TIME)
			end
			root.AssemblyLinearVelocity = vel
			remote:FireClient(player, "Hit", vel, spin, RAGDOLL_TIME)
		end
		local fx = part(
			folder,
			"HitFX",
			Vector3.one,
			CFrame.new(root.Position),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		fx.Transparency = 1
		local puff = Instance.new("ParticleEmitter")
		puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
		puff.Color = ColorSequence.new(Color3.fromRGB(215, 190, 140))
		puff.Size = NumberSequence.new(3, 9)
		puff.Transparency = NumberSequence.new(0.3, 1)
		puff.Lifetime = NumberRange.new(0.6, 1.2)
		puff.Speed = NumberRange.new(10, 26)
		puff.SpreadAngle = Vector2.new(180, 180)
		puff.Rate = 0
		puff.Parent = fx
		puff:Emit(24)
		local thud = Instance.new("Sound")
		thud.SoundId = "rbxasset://sounds/collide.wav"
		thud.Volume = 1.4
		thud.PlaybackSpeed = 0.7
		thud.RollOffMaxDistance = 250
		thud.Parent = fx
		thud:Play()
		Debris:AddItem(fx, 2)
	end

	-- dive roll: asked for by the player's own computer (which also moves the character); for a moment
	-- chariots can't hit you
	local gate = Remotes.gate("ChariotDodge")
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if not gate:check(player, ...) or roundOver or knocked[player] or not ctx.IsAlive(player) then
			return
		end
		local now = os.clock()
		if now < (nextDive[player] or 0) or now < (downUntil[player] or 0) - HIT_GRACE then
			return
		end
		nextDive[player] = now + DIVE_COOLDOWN
		diveUntil[player] = now + DIVE_TIME
		player:SetAttribute("ChariotDiveReadyAt", workspace:GetServerTimeNow() + DIVE_COOLDOWN)
	end)
	for _, player in ipairs(ctx.Players) do
		if typeof(player) == "Instance" then
			player:SetAttribute("ChariotDiveReadyAt", 0)
		end
	end

	-- a chariot thundering past right beside you: a short burst of speed and a coin
	local nearBy: { [Player]: { chariot: any, at: number } } = {}
	local nextDodge: { [Player]: number } = {}
	local function closeDodge(player: Player, root: BasePart)
		local now = os.clock()
		if now < (nextDodge[player] or 0) or TestBots.isBot(player) then
			return
		end
		nextDodge[player] = now + 2
		local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = DODGE_SPEED
			task.delay(DODGE_BOOST_TIME, function()
				if hum.Parent and os.clock() >= (nextDodge[player] or 0) + DODGE_BOOST_TIME - 2.1 then
					hum.WalkSpeed = 16
				end
			end)
		end
		local stats = player:FindFirstChild("leaderstats")
		local coins = stats and stats:FindFirstChild("Coins")
		if coins and coins:IsA("IntValue") then
			coins.Value += DODGE_COINS
		end
		remote:FireClient(player, "Dodge", DODGE_BOOST_TIME)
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

	-- where a chariot coming out of a gate joins the outer loop
	local outerLoop = LOOPS[#LOOPS]
	local function mergeAngle(g: Gate): number
		return g.angle + RACE_DIR * math.atan2(TURN_R, outerLoop)
	end

	-- a chariot drives out of a gate onto the outer loop; it reaches the inner loops by swerving
	local function addChariot(speed: number)
		local open: { Gate } = {}
		for _, g in ipairs(gates) do
			local a = mergeAngle(g)
			local room = true
			for _, o in ipairs(chariots) do
				if o.gate == g then
					room = false
				elseif math.abs(laneOf(o) - outerLoop) < LANE_WIDTH then
					local back = aheadDist(o.angle, a, outerLoop)
					local fwd = aheadDist(a, o.angle, outerLoop)
					if back < o.curSpeed * (WARN_TIME + 1.2) + MIN_GAP or fwd < MIN_GAP * 1.5 then
						room = false
					end
				end
			end
			if room then
				table.insert(open, g)
			end
		end
		if #open == 0 then
			return -- no gate has room right now; try again next time
		end
		local gate = open[math.random(1, #open)]
		pending += 1
		flash(rings[#LOOPS], WARN_TIME)
		task.delay(WARN_TIME, function()
			pending -= 1
			if roundOver then
				return
			end
			local model, bones = buildChariot(folder, floorY)
			local pace = 0.75 + math.random() * 0.55
			table.insert(chariots, {
				model = model,
				anim = bones,
				r = ENTRY_R,
				angle = gate.angle,
				dirSign = RACE_DIR,
				speed = speed * pace,
				curSpeed = speed * pace * 0.7,
				gait = math.random() * 2 * math.pi,
				travelled = 0,
				swerveT = 0,
				swerving = true,
				gate = gate,
				entry = 0,
				pos = gate.out * ENTRY_R,
				dir = -gate.out,
				loose = false,
				looseUntil = 0,
				ram = nil,
				pace = pace,
				swerveTime = SWERVE_TIME,
			})
		end)
	end

	local function startSwerve(c: Chariot, wild: boolean?)
		local options = {}
		for _, r in ipairs(LOOPS) do
			if math.abs(r - c.r) > 1 and (math.abs(r - c.r) < 35 or math.random() < 0.3) then
				table.insert(options, r)
			end
		end
		if #options == 0 then
			return
		end
		local toR = options[math.random(1, #options)]
		-- only swerve into a clear lane: check around where it will merge
		local merge = c.angle + c.dirSign * (c.curSpeed / c.r) * (SWERVE_WARN + SWERVE_TIME)
		if not wild and (not laneClear(toR, merge, MIN_GAP * 1.6, c) or not laneClear(toR, c.angle, MIN_GAP, c)) then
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
			c.swerveTime = SWERVE_TIME * (0.6 + math.random() * 0.9)
		end)
	end

	-- does a swerve between these radii cross a band that has fallen? (the chariot leaps it)
	local function crossesGap(a: number, b: number): boolean
		for _, band in ipairs(tiled.bands) do
			if band.fallen and math.min(a, b) < band.r0 + 1 and math.max(a, b) > band.r1 - 1 then
				return true
			end
		end
		return false
	end

	-- the cart breaks away and tumbles (it knocks players down while it lies there); the horses run on, loose
	local wrecks: { { part: BasePart, untilT: number } } = {}
	local function wreck(c: Chariot)
		if c.loose or c.gate then
			return
		end
		local now = os.clock()
		local keep: { Bone } = {}
		local horse: BasePart? = nil
		local cartPart: BasePart? = nil
		for _, b in ipairs(c.anim) do
			if b.kind == "cart" or b.kind == "wheel" or b.kind == "driver" or b.kind == "cape" then
				b.part.Anchored = false
				b.part.CanCollide = b.kind ~= "cape"
				local toss = Vector3.new(math.random(-22, 22), 22 + math.random() * 26, math.random(-22, 22))
				b.part.AssemblyLinearVelocity = c.dir * c.curSpeed * (0.35 + math.random() * 0.4) + toss
				b.part.AssemblyAngularVelocity =
					Vector3.new(math.random(-12, 12), math.random(-8, 8), math.random(-12, 12))
				Debris:AddItem(b.part, WRECK_TIME + 1.5)
				if b.kind == "cart" then
					cartPart = b.part
					table.insert(wrecks, { part = b.part, untilT = now + WRECK_TIME })
				end
			else
				table.insert(keep, b)
				if b.kind == "body" then
					horse = horse or b.part
				end
			end
		end
		if cartPart and horse then
			for _, child in ipairs(cartPart:GetChildren()) do
				if child:IsA("Sound") or child:IsA("ParticleEmitter") then
					child.Parent = horse
				end
			end
		end
		c.anim = keep
		c.pace = 1.1 + math.random() * 0.4
		c.loose = true
		c.looseUntil = now + LOOSE_TIME
		c.ram = nil
		local fx = part(
			folder,
			"CrashFX",
			Vector3.one,
			CFrame.new(c.pos + Vector3.new(0, floorY + 3, 0)),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		fx.Transparency = 1
		local puff = Instance.new("ParticleEmitter")
		puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
		puff.Color = ColorSequence.new(Color3.fromRGB(215, 190, 140))
		puff.Size = NumberSequence.new(5, 14)
		puff.Transparency = NumberSequence.new(0.3, 1)
		puff.Lifetime = NumberRange.new(0.8, 1.6)
		puff.Speed = NumberRange.new(14, 34)
		puff.SpreadAngle = Vector2.new(180, 180)
		puff.Rate = 0
		puff.Parent = fx
		puff:Emit(40)
		local crash = Instance.new("Sound")
		crash.SoundId = "rbxasset://sounds/collide.wav"
		crash.Volume = 2
		crash.PlaybackSpeed = 0.5
		crash.RollOffMaxDistance = 400
		crash.Parent = fx
		crash:Play()
		Debris:AddItem(fx, 3)
	end

	-- now and then: two chariots race each other and crash, or one loses a wheel. Returns what to announce.
	local function crashEvent(): string?
		local ready: { Chariot } = {}
		for _, c in ipairs(chariots) do
			if not c.gate and not c.loose and not c.swerving and not c.ram then
				table.insert(ready, c)
			end
		end
		if #ready == 0 then
			return nil
		end
		local c = ready[math.random(1, #ready)]
		if math.random() < 0.5 then
			for _, o in ipairs(ready) do
				if o ~= c and math.abs(o.r - c.r) < LANE_WIDTH and aheadDist(o.angle, c.angle, c.r) < 160 then
					o.ram = c
					return "Two chariots are racing each other... they're going to crash!"
				end
			end
		end
		wreck(c)
		return "A chariot has lost a wheel! Loose horses!"
	end

	-- move chariots and check hits every frame
	local stepConn = RunService.Heartbeat:Connect(function(dt: number)
		for _, c in ipairs(chariots) do
			local lift, pitch = 0, 0
			local gate = c.gate
			if gate then
				-- out of the dark, straight in, then a quarter turn onto the outer loop
				c.curSpeed += (c.speed - c.curSpeed) * math.min(1, dt * 2)
				c.entry += c.curSpeed * dt
				local straight = ENTRY_R - (outerLoop + TURN_R)
				local tangent = Vector3.new(-math.sin(gate.angle), 0, math.cos(gate.angle)) * RACE_DIR
				if c.entry <= straight then
					c.pos = gate.out * (ENTRY_R - c.entry)
					c.dir = -gate.out
				else
					local phi = math.min(math.pi / 2, (c.entry - straight) / TURN_R)
					local centre = gate.out * (outerLoop + TURN_R) + tangent * TURN_R
					c.pos = centre - tangent * (TURN_R * math.cos(phi)) - gate.out * (TURN_R * math.sin(phi))
					c.dir = -gate.out * math.cos(phi) + tangent * math.sin(phi)
					if phi >= math.pi / 2 then
						c.gate = nil
						c.r = c.pos.Magnitude
						c.angle = math.atan2(c.pos.Z, c.pos.X)
						c.swerveFrom, c.swerveTo, c.swerveT = c.r, outerLoop, 0
					end
				end
			else
				local from, to = c.swerveFrom, c.swerveTo
				if from and to then
					c.swerveT += dt / c.swerveTime
					local k = math.min(1, c.swerveT)
					c.r = from + (to - from) * (k * k * (3 - 2 * k))
					if crossesGap(from, to) then
						lift = math.sin(k * math.pi) * LEAP_HEIGHT
						pitch = math.cos(k * math.pi) * math.rad(10)
					end
					if k >= 1 then
						c.r = to
						c.swerveFrom, c.swerveTo = nil, nil
						c.swerving = false
					end
				end
				-- keep a gap: slow down behind the nearest chariot ahead in the same lane
				local target = c.speed
				local ram = c.ram
				if ram and (ram.loose or not ram.model.Parent or math.abs(ram.r - c.r) > LANE_WIDTH) then
					c.ram = nil
					ram = nil
				end
				if ram then
					-- racing the chariot ahead: flat out until they lock wheels
					target = math.max(c.speed, ram.curSpeed) * 1.5
					if aheadDist(c.angle, ram.angle, c.r) < 17 then
						wreck(ram)
						wreck(c)
					end
				else
					for _, o in ipairs(chariots) do
						if o ~= c and not o.gate and math.abs(laneOf(o) - c.r) < LANE_WIDTH then
							local gap = aheadDist(c.angle, o.angle, c.r)
							if gap < MIN_GAP then
								target = math.min(target, o.curSpeed * (gap < MIN_GAP * 0.6 and 0.7 or 0.95))
							end
						end
					end
				end
				c.curSpeed += (target - c.curSpeed) * math.min(1, dt * 4)
				c.angle += c.dirSign * (c.curSpeed / c.r) * dt
				c.pos = Vector3.new(math.cos(c.angle) * c.r, 0, math.sin(c.angle) * c.r)
				c.dir = Vector3.new(-math.sin(c.angle), 0, math.cos(c.angle)) * c.dirSign
			end
			c.travelled += c.curSpeed * dt
			c.gait += (c.curSpeed / STRIDE) * 2 * math.pi * dt
			local pos = Vector3.new(c.pos.X, floorY + lift, c.pos.Z)
			local dir = c.dir
			local speedK = math.clamp((c.curSpeed - 50) / 60, 0, 1)
			local pivot = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(pitch, 0, 0)
			poseChariot(c.anim, pivot, c.gait, c.travelled / 2.3, speedK)
			if not roundOver then
				local now = os.clock()
				local back = if c.loose then 1 else HIT_BACK
				for _, player in ipairs(ctx.GetAlive()) do
					if not knocked[player] and now >= (downUntil[player] or 0) then
						local root = ctx.GetRoot(player)
						if root then
							local rel = root.Position - pos
							local along = rel:Dot(dir)
							local across = math.abs(rel.X * -dir.Z + rel.Z * dir.X)
							local level = rel.Y < HIT_HEIGHT
							local near = nearBy[player]
							if along < HIT_FRONT and along > -back and across < HIT_HALF_WIDTH + 1 and level then
								if now >= (diveUntil[player] or 0) then
									nearBy[player] = nil
									knockOut(player, root, dir, c.curSpeed)
								end
							elseif
								along < HIT_FRONT
								and along > -back
								and across < HIT_HALF_WIDTH + DODGE_NEAR
								and level
							then
								nearBy[player] = { chariot = c, at = now }
							elseif near and near.chariot == c then
								nearBy[player] = nil
								if along <= -back and now - near.at < 0.6 then
									closeDodge(player, root)
								end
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
					if root and root.Position.Y < floorY - FALL_DEPTH then
						burn(player, root)
					end
				end
			end
			local now = os.clock()
			for i = #wrecks, 1, -1 do
				local w = wrecks[i]
				if now > w.untilT or not w.part.Parent then
					table.remove(wrecks, i)
				else
					for _, player in ipairs(ctx.GetAlive()) do
						local root = ctx.GetRoot(player)
						local free = not knocked[player]
							and now >= (downUntil[player] or 0)
							and now >= (diveUntil[player] or 0)
						if root and free and (root.Position - w.part.Position).Magnitude < WRECK_R then
							local away =
								Vector3.new(root.Position.X - w.part.Position.X, 0, root.Position.Z - w.part.Position.Z)
							knockOut(player, root, if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis, 60)
						end
					end
				end
			end
		end
	end)

	local ok, err = pcall(function()
		local t0 = os.clock()
		local nextAdd = 2.2
		local nextSwerveCheck = 0
		local nextStatus = 0
		-- the band by the wall always goes first; then two of the other three, in a random order
		local others = { tiled.bands[2], tiled.bands[3], tiled.bands[4] }
		for i = #others, 2, -1 do
			local j = math.random(1, i)
			others[i], others[j] = others[j], others[i]
		end
		local plan = { tiled.bands[1], others[1], others[2] }
		local nextBand = 1
		local warning: string? = nil
		local warnUntil = 0
		local nextCrash = CRASH_FIRST
		while ctx.ShouldContinue() do
			local t = os.clock() - t0
			if t > ROUND_TIME then
				break
			end
			local band = plan[nextBand]
			if band and t >= COLLAPSE_TIMES[nextBand] - COLLAPSE_WARN then
				nextBand += 1
				warning = band.warning
				warnUntil = t + COLLAPSE_WARN + 1.5
				task.spawn(function()
					tiled.shake(band, COLLAPSE_WARN)
					if not roundOver then
						tiled.drop(band)
					end
				end)
			end
			local maxChariots, speed, swerveChance = settings(math.clamp(t / ROUND_TIME, 0, 1))
			local finale = t >= ROUND_TIME - FINALE_TIME
			if finale then
				maxChariots = FINALE_CHARIOTS
				speed *= 1.08
			end
			if t >= nextAdd and #chariots + pending < maxChariots then
				nextAdd = t + (if finale then 0.7 else 1.7)
				addChariot(speed)
			end
			if t >= nextCrash then
				nextCrash = t + CRASH_EVERY * (0.8 + math.random() * 0.5)
				local news = crashEvent()
				if news then
					warning = news
					warnUntil = t + 4
				end
			end
			local now = os.clock()
			for i = #chariots, 1, -1 do
				local c = chariots[i]
				if c.loose and now > c.looseUntil then
					c.model:Destroy()
					table.remove(chariots, i)
				end
			end
			for _, c in ipairs(chariots) do
				c.speed += (speed * c.pace - c.speed) * 0.03 -- chariots on the track speed up with the round
			end
			if t >= nextSwerveCheck then
				nextSwerveCheck = t + 1
				for _, c in ipairs(chariots) do
					if c.loose then
						if not c.swerving and not c.laneTo then
							startSwerve(c, true)
						end
					elseif not c.swerving and not c.ram and math.random() < swerveChance then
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
				if warning and t < warnUntil then
					msg = warning
				elseif t >= ROUND_TIME - FINALE_TIME then
					msg = "FINALE! Every gate is open!"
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
	remote:Destroy()
	for _, player in ipairs(ctx.Players) do
		if typeof(player) == "Instance" then
			player:SetAttribute("ChariotDiveReadyAt", nil)
			local character = player.Character
			local hum = character and character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.WalkSpeed = 16
			end
		end
	end

	local winners: { Player } = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not knocked[p] then
			table.insert(winners, p)
		end
	end

	-- after everyone has been moved out: clear the track and close the floor and the gates
	task.delay(0.5, function()
		stepConn:Disconnect()
		tiled.restore()
		restoreGates(gates)
		folder:Destroy()
		moveTrapDoors(doors, false, 3)
		setPitOpen(false)
	end)
	return winners
end

return ChariotDodge
