--!strict
-- OlympusRoll (ModuleScript in ServerStorage > MiniGames)
-- Mount Olympus Ball Roll. Everyone watches from the Emperor's Box while the pit doors drop open and Mount
-- Olympus rises out of the lava: a tall dome of rock in a bank of cloud, with a marble citadel and a gold Jupiter
-- on the summit, temples and a theatre on its ledges, and a road that winds down around it, then runs out over
-- the clouds onto the sand to a triumphal arch.
-- Everyone is shrunk and sealed inside a glass ball on the summit. 3, 2, 1, the gate drops and it's a race to
-- the bottom. Roll with the normal move controls (WASD / joystick / thumbstick); Space hops. On the way down:
-- an arcade, a roofed temple with legion standards and statues to weave through, a grand staircase, the legion's
-- road blocks (shield walls, supply carts, amphorae, stake barricades), Jupiter's spinning
-- lightning bars, a broken outer rail and a narrow cliff path with no rail at all. Fall off
-- the track (or into the lava) and you're put back at your last checkpoint. First ball through the finish gate
-- wins; if nobody finishes in time, whoever got furthest down wins. Everyone is back to normal size afterwards.
--
-- How the balls work: each ball belongs to its player's computer (network owner), and OlympusBallClient
-- (StarterPlayerScripts) rolls it from the move controls, so it feels smooth. The shrunk character rides in the
-- middle of the ball (AlignPosition), standing upright, and doesn't collide with anything. There are no
-- RemoteEvents: the server only reads where each ball is. Progress along the track can only move forward a few
-- studs per check, so shortcuts and teleports don't count, and the finish is decided here on the server.
-- (Like ChariotDodge and HotPotatoTorch, this game slides open the pit doors and then the sand rings over a lava lake,
-- so the mountain can fill most of the arena; cleanup closes the doors and puts the real sand back as it was.)

local PhysicsService = game:GetService("PhysicsService")
local TestBots = require(game:GetService("ReplicatedStorage"):WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local OlympusRoll = {}
OlympusRoll.Name = "Mount Olympus Ball Roll"
OlympusRoll.Description =
	"Mount Olympus rises from the lava! Get shrunk into a ball and race down the mountain. First to the bottom wins!"

-- ===== round =====
local START_DELAY = 3 -- countdown in the Emperor's Box before the pit opens
local RISE_TIME = 10 -- seconds for the mountain to rise out of the lava
local FLOOR_OPEN_TIME = 8 -- seconds for the whole floor to slide open from the middle out, under the last ring
local RIG_DELAY = 3 -- seconds into the floor opening before the scoreboard starts down (the hole is big enough)
local RISE_DEPTH = 350 -- the mountain starts this far down (fully under the lava, Jupiter included)
local COUNTDOWN = 3 -- 3, 2, 1, GO on the summit
local ROUND_LIMIT = 210 -- seconds of racing before the furthest ball wins
local FINISH_GRACE = 15 -- after the winner finishes, the others get this long to finish too
local LAVA_Y = -34 -- a ball below this has fallen into the lava (the lava surface is at -40)
local OFF_GRACE = 1.5 -- seconds off the track before a ball is put back at its checkpoint
local PUT_BACK_HOLD = 0.8 -- seconds a put-back ball is held still before it can roll again
local CHECK_RATE = 10 -- progress checks per second
local PROGRESS_WINDOW = 6 -- track samples a ball may move forward per check (about 24 studs)
local CHECKPOINT_EVERY = 15 -- track samples between checkpoints (about 60 studs)
local BOX_LEASH = 40 -- during the opening, anyone this far from the Emperor's Box is put back in it

-- ===== players and balls =====
local SHRINK = 0.35 -- characters are this size inside the balls
local BALL_SIZE = 5.5
local BALL_GROUP = "OlympusBall" -- collision group: balls hit the world and each other
local RIDER_GROUP = "OlympusRider" -- collision group: shrunk riders hit nothing
local BALL_COLORS = {
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(110, 220, 110),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(200, 120, 255),
	Color3.fromRGB(255, 150, 60),
	Color3.fromRGB(80, 230, 220),
	Color3.fromRGB(255, 120, 200),
	Color3.fromRGB(240, 240, 240),
	Color3.fromRGB(160, 110, 70),
}

-- ===== the mountain =====
-- Mount Olympus, after the classic picture, built Roman style (travertine, brick and terracotta, round arches,
-- crimson SPQR banners, umbrella pines, bronze domes, Jupiter with his eagle): a tall dome of grey-blue rock wrapped in a bank of cloud at its foot,
-- a marble citadel on the summit (palace, tower and a gold statue of Jupiter), and temples, a theatre and stairways
-- set into ledges up its cliffs. The race track is a road cut into the mountain: it leaves the summit plaza
-- through a gate and winds TURNS times down and around to the bottom, then runs out over the clouds onto the
-- sand to a triumphal arch. The road changes along the way (see SECTIONS): a colonnade, a roofed temple with
-- columns to weave through, a grand staircase, a theatre, Jupiter's lightning bars, broken rails, a narrow cliff
-- path with no rail, and the gate of the base temple.
local Y_TOP = 190 -- the summit plaza (and the top of the road)
local Y_END = 2 -- bottom of the spiral and the final straight (the sand top is about 1)
local PLATEAU_R = 52 -- summit plaza radius (the citadel stands on its back half)
local CS = PLATEAU_R / 40 -- the citadel's scale
local TRACK_W = 60 -- normal road width: room for all 20 balls at once (SECTIONS change it)
local TRACK_T = 1.5 -- road thickness
local ARCH_H = (TRACK_W + 1) / 2 + 6 -- the finish arch's height to the top of its opening's stonework
local WALL_H = 15 -- invisible walls stand this high over the road on both sides
local RAIL_H = 4.5 -- rails are taller than half a ball, so a ball can't bounce over them
local R_START = PLATEAU_R + 29 -- road centre where it leaves the summit
local R_END = 188 -- road centre at the bottom of the spiral (the sand rings fall away out to FALL_OUTER)
local R_FINISH = 204 -- the finish line, on a bridge over the lava: the arch stands close to the arena wall and the exit tunnel runs into it
local TURNS = 3
local SEG_LEN = 4 -- studs between track samples
local BANK = math.rad(8) -- the spiral is banked: its outer edge is higher
local FINISH_ANGLE = math.rad(92) -- the finish is roughly in front of the Emperor's Box (+Z)
local BAND = 4 -- the rock is built in bands this tall ...
local SECTORS = 48 -- ... of this many wedges round (so ledges can be cut into it for the temples)
local BASE_Y = -46 -- the bottom of the rock
local BASE_R = 194 -- the rock's foot (under the clouds) flares out to this

-- ===== the arena floor: after the pit doors, the sand rings slide out into each other over the lava, so the mountain can fill the arena =====
local PIT_R = 109.3 -- the lava pit under the pit doors
-- the floor that slides open, from the middle out (the real pit doors are hidden and these rings cover the pit)
local FALL_RINGS = { { 0, 20 }, { 20, 50 }, { 50, 80 }, { 80, PIT_R }, { PIT_R, 140 }, { 140, 170 }, { 170, 200 }, { 200, 220 } }
local FALL_OUTER = 220 -- lava out to here, the foot of the arena wall: the whole floor goes (only a lip to SAND_OUTER stays)
local SAND_OUTER = 221
local SAND_BOTTOM, SAND_TOP = -0.4, 1.0 -- same height as the SandCollision blocks
local TILE_COUNT = 72

-- the road, top to bottom: from / to (share of the spiral's length), kind, width, steepness (relative)
local SECTIONS = {
	{ 0.00, 0.07, "colonnade", 58, 1.3 }, -- along a colonnade below the citadel
	{ 0.07, 0.16, "temple", 68, 0.45 }, -- through a long roofed temple: weave between its columns
	{ 0.16, 0.21, "columns", 60, 1.0 }, -- the legion's road blocks (shield walls, carts, amphorae, barricades)
	{ 0.21, 0.28, "stairs", 60, 3.0 }, -- the grand staircase: bounce down the steps
	{ 0.28, 0.40, "theatre", 62, 0.9 }, -- past the theatre
	{ 0.40, 0.58, "lightning", 60, 1.0 }, -- spinning blades of fire
	{ 0.58, 0.70, "gaps", 60, 1.0 }, -- the leap: a ramp and a hole in the road (miss it and you're out)
	{ 0.70, 0.80, "cliff", 54, 1.1 }, -- a narrower cliff path, with the second leap
	{ 0.80, 1.00, "mixed", 60, 0.9 }, -- road blocks and bars down to the base temple
}

-- obstacles: placed between checkpoints (sample 15k + 7), so a put-back ball never lands on one
local BAR_SPIN = 1.7 -- radians per second

-- Roman colours: warm travertine, terracotta roofs, brick, crimson and bronze
local MARBLE = Color3.fromRGB(238, 230, 214)
local MARBLE_DARK = Color3.fromRGB(216, 204, 184)
local MARBLE_SHADE = Color3.fromRGB(196, 182, 160)
local ROOF = Color3.fromRGB(184, 90, 58)
local BRICK = Color3.fromRGB(158, 82, 58)
local CRIMSON = Color3.fromRGB(150, 22, 30)
local BRONZE = Color3.fromRGB(104, 146, 124) -- weathered bronze (domes)
local WOOD = Color3.fromRGB(110, 76, 48)
local TERRACOTTA = Color3.fromRGB(176, 96, 60)
local LAUREL = Color3.fromRGB(90, 120, 52)
local GOLD = Color3.fromRGB(212, 170, 60)
local ROCK_LOW = Color3.fromRGB(92, 94, 102)
local ROCK_HIGH = Color3.fromRGB(150, 150, 154)
local ROCK_BLUE = Color3.fromRGB(116, 128, 142)
local PINE = Color3.fromRGB(38, 66, 46)
local PINE_LIGHT = Color3.fromRGB(56, 88, 60)
local LIGHTNING = Color3.fromRGB(120, 220, 255)
local FIRE = Color3.fromRGB(255, 120, 20)
local CLOUD = Color3.fromRGB(250, 250, 255)
local CLOUD_SHADE = Color3.fromRGB(204, 204, 224)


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

-- ===== pit doors (copied from ChariotDodge) =====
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

-- The two door halves (see placeTrapDoors): each drops a little, slides apart, then sinks into the lava.
-- Closing plays it backwards. (hinge/axis are no longer used for the movement.)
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

-- the same opening as the other games: drop a little, slide apart under the sand (SlideX / SlideDist on each
-- door); here they then sink into the lava, because the floor they slide under opens too
local function slideAmounts(amount: number): (number, number, number)
	local drop = math.clamp(amount / 0.15, 0, 1) * 3.2
	local s = math.clamp((amount - 0.15) / 0.55, 0, 1)
	local sink = math.clamp((amount - 0.7) / 0.3, 0, 1)
	return drop, s * s * (3 - 2 * s), 70 * sink * sink
end

local function placeTrapDoors(infos: { DoorInfo }, amount: number)
	local drop, slide, sink = slideAmounts(amount)
	for _, d in ipairs(infos) do
		local dir = d.door:GetAttribute("SlideX") or 1
		local dist = d.door:GetAttribute("SlideDist") or 113
		d.door:PivotTo(d.closed + Vector3.new(dir * slide * dist, -(drop + sink), 0))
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

-- big harmless explosion (visual only) for the pit opening
local function explode(at: Vector3, parent: Instance)
	local e = Instance.new("Explosion")
	e.Position = at
	e.BlastRadius = 30
	e.BlastPressure = 0
	e.DestroyJointRadiusPercent = 0
	e.ExplosionType = Enum.ExplosionType.NoCraters
	e.Parent = parent
	local p = part(parent, "BlastFX", Vector3.new(30, 1, 30), CFrame.new(at), Color3.new(), Enum.Material.SmoothPlastic)
	p.Transparency = 1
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
	local light = Instance.new("PointLight")
	light.Range = 120
	light.Brightness = 6
	light.Color = Color3.fromRGB(255, 150, 60)
	light.Parent = p
	fire:Emit(80)
	task.delay(0.4, function()
		light.Enabled = false
	end)
	task.delay(4, function()
		p:Destroy()
	end)
end


-- ===== tiled arena floor, so the sand rings can fall (after HotPotatoTorch / ChariotDodge) =====
-- The real sand is hidden and swapped for a tiled copy; the rings fall into a lava lake built under them, and
-- cleanup puts the real sand back exactly as it was.
local function sandRefs(): (BasePart?, Instance?, Instance?, Instance?)
	local floor = getFloor()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("FloorDecor")
	local sand = floor and floor:FindFirstChild("ArenaSand")
	return (sand and sand:IsA("BasePart")) and sand or nil,
		floor and floor:FindFirstChild("SandCollision"),
		decor and decor:FindFirstChild("SandPatterns"),
		decor and decor:FindFirstChild("GladiatorProps")
end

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

-- sand pouring and dust kicking up where the floor comes apart: a dust puff and falling grains, off by default
local SAND_DUST = Color3.fromRGB(222, 198, 150)
local function sandEffect(parent: Instance): { ParticleEmitter }
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "SandDust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(SAND_DUST)
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	dust.Lifetime = NumberRange.new(1.2, 2.4)
	dust.Speed = NumberRange.new(3, 9)
	dust.SpreadAngle = Vector2.new(50, 50)
	dust.Acceleration = Vector3.new(0, -4, 0)
	dust.Drag = 1.5
	dust.RotSpeed = NumberRange.new(-40, 40)
	dust.Rotation = NumberRange.new(0, 360)
	dust.Rate = 5
	dust.Enabled = false
	dust.Parent = parent
	local grains = Instance.new("ParticleEmitter")
	grains.Name = "SandGrains"
	grains.Color = ColorSequence.new(Color3.fromRGB(196, 166, 112))
	grains.LightEmission = 0
	grains.Size = NumberSequence.new(0.35)
	grains.Lifetime = NumberRange.new(1.5, 2.5)
	grains.Speed = NumberRange.new(1, 4)
	grains.SpreadAngle = Vector2.new(70, 70)
	grains.Acceleration = Vector3.new(0, -45, 0)
	grains.Rate = 14
	grains.Enabled = false
	grains.Parent = parent
	return { dust, grains }
end

local function setSand(emitters: { ParticleEmitter }, on: boolean, burst: number?)
	for _, e in ipairs(emitters) do
		e.Enabled = on
		if burst then
			e:Emit(if e.Name == "SandDust" then burst else burst * 3)
		end
	end
end

type Floor = { restore: () -> (), open: (seconds: number) -> (), close: (seconds: number) -> () }

local function buildTiledFloor(parent: Instance): Floor
	local sand, collision, patterns, props = sandRefs()
	local saved: { { inst: BasePart, transparency: number, collide: boolean } } = {}
	local function hide(p: BasePart)
		table.insert(saved, { inst = p, transparency = p.Transparency, collide = p.CanCollide })
		p.Transparency = 1
		p.CanCollide = false
	end
	local sandColor = Color3.fromRGB(214, 186, 132)
	local f = Instance.new("Folder")
	f.Name = "TiledFloor"
	f.Parent = parent
	-- tiled copy of the sand: the rings that fall, then the last ring that stays
	-- the rings all slide outward together, level, under the last ring (which sits a hair higher); a ring that has
	-- gone all the way under is hidden, so nothing shows through the gates in the arena wall
	type Ring = { tiles: { BasePart }, closed: { CFrame }, out: { Vector3 }, inner: number, sand: { ParticleEmitter } }
	local rings: { Ring } = {}
	-- wide enough that no gaps open between the tiles as they spread out to the last ring
	local wide = 2 * FALL_OUTER * math.sin(math.pi / TILE_COUNT) + 0.3
	for i, ring in ipairs(FALL_RINGS) do
		local tiles = tileRing(f, "FloorPanel", ring[1], ring[2], SAND_BOTTOM, SAND_TOP, sand, sandColor, Enum.Material.Sand, true)
		local r: Ring = { tiles = {}, closed = {}, out = {}, inner = ring[1], sand = {} }
		for n, t in ipairs(tiles) do
			t.Size = Vector3.new(wide, t.Size.Y, t.Size.Z)
			if n % 2 == 0 then
				t.CFrame = t.CFrame - Vector3.new(0, 0.02, 0)
			end
			table.insert(r.tiles, t)
			table.insert(r.closed, t.CFrame)
			table.insert(r.out, Vector3.new(t.Position.X, 0, t.Position.Z).Unit)
			if i == 1 and n % 3 == 0 then
				-- sand spills off the moving inner edge of the floor
				local at = Instance.new("Attachment")
				at.Name = "SandEdge"
				at.Position = Vector3.new(0, t.Size.Y / 2, t.Size.Z / 2)
				at.Parent = t
				for _, e in ipairs(sandEffect(at)) do
					table.insert(r.sand, e)
				end
			end
		end
		rings[i] = r
	end
	tileRing(f, "SandTile", FALL_OUTER, SAND_OUTER, SAND_BOTTOM, SAND_TOP + 0.15, sand, sandColor, Enum.Material.Sand, true)
	-- the lava lake under the rings; it joins the pit's lava once the old pit wall is hidden
	local floorFolder = getFloor()
	local pit = floorFolder and floorFolder:FindFirstChild("LavaPit")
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
	-- (a touch below the pit's own lava, so the two never flicker where they meet)
	tileRing(f, "LakeLava", PIT_R - 0.3, FALL_OUTER + 0.5, -48, -40.15, nil, Color3.fromRGB(255, 90, 15), Enum.Material.CrackedLava, false)
	local lights = {}
	for i, t in ipairs(tileRing(f, "LakeWall", FALL_OUTER, FALL_OUTER + 1.5, -50, -0.45, wallRef, Color3.fromRGB(60, 45, 40), Enum.Material.Basalt, true)) do
		if i % 8 == 0 then
			local l = Instance.new("PointLight")
			l.Range = 50
			l.Brightness = 2.5
			l.Color = Color3.fromRGB(255, 110, 35)
			l.Enabled = false
			l.Parent = t
			table.insert(lights, l)
		end
	end
	tileRing(f, "LakeBed", PIT_R - 2, FALL_OUTER + 1.5, -50, -48, nil, Color3.fromRGB(40, 30, 25), Enum.Material.Basalt, true)
	-- swap: hide the real sand, its patterns and props, turn off the real collision
	if sand then
		hide(sand)
	end
	-- everything in the sand patterns (rake rings, sand, and the sand drifts that slope down into the pit)
	if patterns then
		for _, d in ipairs(patterns:GetDescendants()) do
			if d:IsA("BasePart") then
				hide(d)
			end
		end
	end
	-- the real pit doors: hidden, the sand rings above cover the pit instead and slide away with the rest
	if floorFolder then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floorFolder:FindFirstChild(name)
			if door then
				for _, d in ipairs(door:GetDescendants()) do
					if d:IsA("BasePart") then
						hide(d)
					end
				end
			end
		end
	end
	-- the hidden lava moat ring (its walls would stand in the lake as a dark band) and its lights
	local moat = floorFolder and floorFolder:FindFirstChild("LavaMoat")
	local savedLights: { { light: Light, enabled: boolean } } = {}
	if moat then
		for _, d in ipairs(moat:GetDescendants()) do
			if d:IsA("BasePart") then
				hide(d)
			elseif d:IsA("Light") then
				table.insert(savedLights, { light = d, enabled = d.Enabled })
				d.Enabled = false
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

	local total = FALL_OUTER - FALL_RINGS[1][1] + 1 -- the inner edge slides all the way to the last ring
	local function place(x: number)
		local parts: { BasePart } = {}
		local cfs: { CFrame } = {}
		for _, r in ipairs(rings) do
			local gone = r.inner + x >= FALL_OUTER
			for n, cf in ipairs(r.closed) do
				local tile = r.tiles[n]
				tile.Transparency = if gone then 1 else 0
				table.insert(parts, tile)
				table.insert(cfs, cf + r.out[n] * x)
			end
		end
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	local current = 0
	local function slideTo(target: number, seconds: number, dusty: boolean)
		local from = current
		local steps = math.max(1, math.floor(seconds * 30))
		local edge = rings[1]
		if dusty and edge then
			setSand(edge.sand, true, 2)
		end
		for n = 1, steps do
			local t = n / steps
			current = from + (target - from) * (t * t * (3 - 2 * t))
			place(current)
			task.wait(1 / 30)
		end
		if edge then
			setSand(edge.sand, false)
		end
	end
	local function open(seconds: number)
		for _, w in ipairs(pitWalls) do
			hide(w)
		end
		for _, r in ipairs(rings) do
			for _, tile in ipairs(r.tiles) do
				tile.CanCollide = false
				tile.CanQuery = false
			end
		end
		for _, l in ipairs(lights) do
			l.Enabled = true
		end
		slideTo(total, seconds, true)
	end
	-- the rings slide back in again (the restore puts the real sand back afterwards)
	local function close(seconds: number)
		slideTo(0, seconds, false)
	end

	local function restore()
		for _, l in ipairs(savedLights) do
			if l.light.Parent then
				l.light.Enabled = l.enabled
			end
		end
		for _, s0 in ipairs(saved) do
			if s0.inst.Parent then
				s0.inst.Transparency = s0.transparency
				s0.inst.CanCollide = s0.collide
			end
		end
		f:Destroy()
	end

	return { restore = restore, open = open, close = close }
end


-- ===== the track path =====
-- Returns the road's centreline (top surface) as samples SEG_LEN apart: sample 1 is the middle of the summit
-- plaza, sample 2 is where the road leaves the summit gate, helixEnd is the bottom of the spiral, the last is the
-- finish. Each sample also has the road's width and its section kind there.
type Path = {
	points: { Vector3 },
	widths: { number },
	kinds: { string },
	helixEnd: number,
	startAngle: number,
	gateDir: Vector3,
}

local function sectionAt(s: number): (string, number, number)
	for _, sec in ipairs(SECTIONS) do
		if s < sec[2] then
			return sec[3], sec[4], sec[5]
		end
	end
	local last = SECTIONS[#SECTIONS]
	return last[3], last[4], last[5]
end

local function buildPath(): Path
	local sweep = 2 * math.pi * TURNS
	local straight = math.sqrt(R_FINISH * R_FINISH - R_END * R_END)
	local endAngle = FINISH_ANGLE - math.atan2(straight, R_END)
	local startAngle = endAngle - sweep

	-- fine steps along the spiral, measuring its length. The radius grows slowly near the top and faster lower
	-- down, so the mountain is a tall peak that flares out into a wide bell at its foot, like the picture.
	local fine: { Vector3 } = {}
	local lengths: { number } = {}
	local total = 0
	local steps = 6000
	for i = 0, steps do
		local t = i / steps
		local a = startAngle + sweep * t
		local r = R_START + (R_END - R_START) * (0.4 * t + 0.6 * t * t)
		local p = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if i > 0 then
			total += (p - fine[#fine]).Magnitude
		end
		table.insert(fine, p)
		table.insert(lengths, total)
	end

	-- even samples along it; the drop between samples follows each section's steepness
	local count = math.floor(total / SEG_LEN)
	local rawWidths: { number } = {}
	local kinds: { string } = {}
	local weights: { number } = {}
	local sum = 0
	for s = 0, count do
		local kind, width, steep = sectionAt(s / count)
		table.insert(kinds, kind)
		table.insert(rawWidths, width)
		if s > 0 then
			sum += steep
		end
		table.insert(weights, sum)
	end

	local gateDir = Vector3.new(math.cos(startAngle), 0, math.sin(startAngle))
	local points: { Vector3 } = { gateDir * 16 + Vector3.new(0, Y_TOP, 0) }
	local widths: { number } = { TRACK_W }
	local kindList: { string } = { "summit" }
	local k = 1
	for s = 0, count do
		local want = total * s / count
		while k < #fine - 1 and lengths[k + 1] < want do
			k += 1
		end
		local span = lengths[k + 1] - lengths[k]
		local f = if span > 0 then (want - lengths[k]) / span else 0
		local p = fine[k]:Lerp(fine[k + 1], f)
		table.insert(points, Vector3.new(p.X, Y_TOP + (Y_END - Y_TOP) * (weights[s + 1] / sum), p.Z))
		-- widths change smoothly over a few samples (so a rail never sticks out into the road)
		local w, n = 0, 0
		for d = -3, 3 do
			local j = math.clamp(s + 1 + d, 1, #rawWidths)
			w += rawWidths[j]
			n += 1
		end
		table.insert(widths, w / n)
		table.insert(kindList, kinds[s + 1])
	end
	local helixEnd = #points

	-- the final straight: on along the last direction, through the base temple and over the clouds to the finish
	local last = points[helixEnd]
	local before = points[helixEnd - 1]
	local dir = Vector3.new(last.X - before.X, 0, last.Z - before.Z).Unit
	local p = last
	local n = 0
	while Vector3.new(p.X, 0, p.Z).Magnitude < R_FINISH do
		-- after the base temple the road turns, a little each step, to head straight out to the arena wall
		n += 1
		if n > 5 then
			local radial = Vector3.new(p.X, 0, p.Z).Unit
			dir = dir:Lerp(radial, 0.25).Unit
		end
		p = p + dir * SEG_LEN
		table.insert(points, Vector3.new(p.X, Y_END, p.Z))
		table.insert(widths, TRACK_W)
		table.insert(kindList, "finish")
	end
	return {
		points = points,
		widths = widths,
		kinds = kindList,
		helixEnd = helixEnd,
		startAngle = startAngle,
		gateDir = gateDir,
	}
end

-- the leap: one hole in the road with a ramp before it, in the first even checkpoint stretch of the "gaps"
-- section (even stretches have no road block). Segments ramp0..hole0-1 carry the ramp; hole0..hole1 have no floor.
type Jump = { ramp0: number, hole0: number, hole1: number }
local function jumpRanges(path: Path): { Jump }
	local jumps: { Jump } = {}
	local function find(kind: string, evenOnly: boolean)
		for g = 2, math.floor(path.helixEnd / CHECKPOINT_EVERY) - 1 do
			local base = g * CHECKPOINT_EVERY
			if (not evenOnly or g % 2 == 0) and path.kinds[base + 2] == kind and path.kinds[base + 12] == kind then
				table.insert(jumps, { ramp0 = base + 4, hole0 = base + 6, hole1 = base + 8 })
				return
			end
		end
	end
	find("gaps", true) -- even stretches of "gaps" have no road block
	find("cliff", false) -- the cliff path has no obstacles
	return jumps
end

-- the road's inner edge radius at a height: the rock surface there (the mountain is sized to fit under the road)
local function innerRadiusAt(path: Path, y: number): number
	if y >= Y_TOP - 1 then
		return PLATEAU_R
	end
	if y < Y_END then
		local t = math.clamp((Y_END - y) / (Y_END - BASE_Y), 0, 1)
		return (R_END - TRACK_W / 2) + (BASE_R - (R_END - TRACK_W / 2)) * t
	end
	for i = 2, path.helixEnd do
		local p = path.points[i]
		if p.Y <= y then
			return math.max(PLATEAU_R - 1, Vector3.new(p.X, 0, p.Z).Magnitude - path.widths[i] / 2)
		end
	end
	return R_END - TRACK_W / 2
end

local function horizontal(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function angleOf(v: Vector3): number
	return math.atan2(v.Z, v.X)
end

local function angleDiff(a: number, b: number): number
	return math.atan2(math.sin(a - b), math.cos(a - b))
end

-- ===== the Colosseum's chain rig (workspace.GrandPillars) =====
-- Four long chains run from the grand pillars to a hub over the arena, and the hanging scoreboard hangs from the
-- hub. In this game the hub and scoreboard ride down into the pit, then the long chains haul the mountain up by a
-- hub on top of its tower. The real rig is only hidden while the game runs: copies do the moving, and the real
-- parts are shown again afterwards, exactly as they were.
local RIG_TIME = 5 -- seconds for the scoreboard to sink into the pit (and to come back up after the round)
local CHAIN_STEP = 4.4 -- most studs between two links of a long chain

type Rig = {
	hubRest: CFrame, -- the real hub
	hubPieces: { BasePart }, -- the real Hub and HubCore (copied onto the mountain)
	template: Model, -- an untouched copy of the hub, scoreboard and its four short chains
	link: BasePart, -- one real chain link, to copy for the long chains
	anchors: { Vector3 }, -- where the long chains meet the grand pillars
	hidden: { BasePart }, -- every real part that is hidden during the game
}

local function findRig(): Rig?
	local g = workspace:FindFirstChild("GrandPillars")
	local hub = g and g:FindFirstChild("Hub")
	local chains = g and g:FindFirstChild("Chains")
	if not (g and chains and hub and hub:IsA("BasePart")) then
		return nil
	end
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local boards = col and col:FindFirstChild("TopBoards")
	local hubY = hub.Position.Y
	local centre: { BasePart } = {} -- the hub and the scoreboard box
	local hubPieces: { BasePart } = {}
	for _, c in ipairs(g:GetChildren()) do
		if c:IsA("BasePart") then
			table.insert(centre, c)
			if c.Name == "Hub" or c.Name == "HubCore" then
				table.insert(hubPieces, c)
			end
		end
	end
	if boards then
		for _, c in ipairs(boards:GetChildren()) do
			if c:IsA("BasePart") and c.Name:sub(1, 13) == "HangingBoard_" then
				table.insert(centre, c)
			end
		end
	end
	local links: { BasePart } = {}
	local short: { BasePart } = {} -- the four short chains from the hub down to the scoreboard
	local far: { [number]: BasePart } = {} -- the outermost link of each long chain
	for _, l in ipairs(chains:GetDescendants()) do
		if l:IsA("BasePart") then
			table.insert(links, l)
			local h = horizontal(l.Position)
			if l.Position.Y < hubY - 3.5 and h.Magnitude < 26 then
				table.insert(short, l)
			elseif h.Magnitude > 30 then
				local key = math.floor((math.atan2(h.Z, h.X) % (2 * math.pi)) / (math.pi / 2)) % 4
				local best = far[key]
				if not best or h.Magnitude > horizontal(best.Position).Magnitude then
					far[key] = l
				end
			end
		end
	end
	if #links == 0 then
		return nil
	end
	local anchors: { Vector3 } = {}
	for _, l in pairs(far) do
		table.insert(anchors, l.Position + horizontal(l.Position).Unit * 2)
	end
	-- the copy is made before anything is hidden, so it keeps the real look
	local template = Instance.new("Model")
	template.Name = "ScoreboardRig"
	for _, list in ipairs({ centre, short }) do
		for _, p in ipairs(list) do
			local c = p:Clone()
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BaseScript") then
					d:Destroy()
				end
			end
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.Parent = template
		end
	end
	local hidden: { BasePart } = table.clone(centre)
	for _, l in ipairs(links) do
		table.insert(hidden, l)
	end
	return {
		hubRest = hub.CFrame,
		hubPieces = hubPieces,
		template = template,
		link = links[1],
		anchors = anchors,
		hidden = hidden,
	}
end

type Chains = { parts: { BasePart }, chains: { { anchor: Vector3, links: { BasePart } } }, last: Vector3? }

-- builds the long chains (copies of a real link), long enough to reach down to `lowest`
local function buildLongChains(parent: Instance, rig: Rig, lowest: Vector3): Chains
	local out: Chains = { parts = {}, chains = {}, last = nil }
	for _, a in ipairs(rig.anchors) do
		local n = math.ceil((lowest - a).Magnitude * 1.03 / CHAIN_STEP)
		local links = {}
		for _ = 1, n do
			local l = rig.link:Clone()
			for _, d in ipairs(l:GetChildren()) do
				d:Destroy()
			end
			l.Anchored = true
			l.CanCollide = false
			l.CanQuery = false
			l.CanTouch = false
			l.Transparency = 0
			l.Parent = parent
			table.insert(links, l)
			table.insert(out.parts, l)
		end
		table.insert(out.chains, { anchor = a, links = links })
	end
	return out
end

-- lays every long chain from its pillar to `hub`, sagging a little
local function layChains(c: Chains, hub: Vector3)
	if c.last and (c.last - hub).Magnitude < 0.05 then
		return
	end
	c.last = hub
	local cfs: { CFrame } = {}
	for _, chain in ipairs(c.chains) do
		local a = chain.anchor
		local d = hub - a
		local sag = d.Magnitude * 0.035
		local n = #chain.links
		for i = 1, n do
			local t = (i - 0.5) / n
			local pos = a + d * t - Vector3.new(0, sag * 4 * t * (1 - t), 0)
			local tangent = d - Vector3.new(0, sag * 4 * (1 - 2 * t), 0)
			table.insert(cfs, CFrame.lookAt(pos, pos + tangent) * CFrame.Angles(0, 0, if i % 2 == 0 then math.pi / 2 else 0))
		end
	end
	workspace:BulkMoveTo(c.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

type HiddenRig = { restore: () -> () }

-- hides the real rig (parts, scoreboard screens, decals) and returns how to show it again exactly as it was
local function hideRig(rig: Rig): HiddenRig
	local saved: { { inst: Instance, prop: string, value: any } } = {}
	local function set(inst: Instance, prop: string, value: any)
		table.insert(saved, { inst = inst, prop = prop, value = (inst :: any)[prop] })
		;(inst :: any)[prop] = value
	end
	for _, p in ipairs(rig.hidden) do
		set(p, "Transparency", 1)
		set(p, "CanCollide", false)
		for _, d in ipairs(p:GetDescendants()) do
			if d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Light") then
				set(d, "Enabled", false)
			elseif d:IsA("Decal") then
				set(d, "Transparency", 1)
			end
		end
	end
	return {
		restore = function()
			for i = #saved, 1, -1 do
				local e = saved[i]
				if e.inst.Parent then
					(e.inst :: any)[e.prop] = e.value
				end
			end
		end,
	}
end

-- a vertical cylinder (Roblox cylinders lie along X, so turn it upright)
local function cylinder(parent: Instance, name: string, radius: number, height: number, center: Vector3, color: Color3, mat: Enum.Material): Part
	local c = part(
		parent,
		name,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		mat,
		Enum.PartType.Cylinder
	)
	return c
end

local function solid(p: BasePart)
	p.CanCollide = true
	p.CanQuery = true
end

-- a fluted marble column standing on `base` (its foot), with a base and a capital; returns the shaft
local function column(parent: Instance, base: Vector3, height: number, radius: number, isSolid: boolean, gilded: boolean?): Part
	local plinth = part(parent, "ColumnBase", Vector3.new(radius * 2.6, 0.8, radius * 2.6), CFrame.new(base + Vector3.new(0, 0.4, 0)), MARBLE_DARK, Enum.Material.Marble)
	local shaft = cylinder(parent, "Column", radius, height - 1.8, base + Vector3.new(0, 0.8 + (height - 1.8) / 2, 0), MARBLE, Enum.Material.Marble)
	local cap = part(
		parent,
		"Capital",
		Vector3.new(radius * 2.8, 1, radius * 2.8),
		CFrame.new(base + Vector3.new(0, height - 0.5, 0)),
		if gilded then GOLD else MARBLE_DARK,
		if gilded then Enum.Material.Metal else Enum.Material.Marble
	)
	if isSolid then
		solid(plinth)
		solid(shaft)
		solid(cap)
	end
	return shaft
end

-- a crimson SPQR banner with a gold rod and fringe; `cf` is its middle, the lettered face towards LookVector
local function banner(parent: Instance, cf: CFrame, w: number, h: number)
	local cloth = part(parent, "Banner", Vector3.new(w, h, 0.15), cf, CRIMSON, Enum.Material.Fabric)
	part(parent, "BannerRod", Vector3.new(w + 0.8, 0.3, 0.3), cf * CFrame.new(0, h / 2 + 0.15, 0), GOLD, Enum.Material.Metal)
	part(parent, "BannerFringe", Vector3.new(w, 0.35, 0.2), cf * CFrame.new(0, -h / 2 - 0.15, 0), GOLD, Enum.Material.Fabric)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SPQR"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 1
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.4)
	label.Position = UDim2.fromScale(0, 0.3)
	label.Text = "SPQR"
	label.Font = Enum.Font.Fondamento
	label.TextScaled = true
	label.TextColor3 = GOLD
	label.Parent = gui
	gui.Parent = cloth
	return cloth
end

-- ===== the buildings on the cliffs =====
-- Every building is drawn inside its own box and nothing of it reaches outside: `cf` is the middle of the box's
-- front edge at floor level, x across, y up, z into the cliff (fromMatrix's third vector is +Z), and the box is
-- `hw` either side of x = 0, `d` deep and `h` tall. The placer checks the box against the road and the other
-- buildings and cuts the rock to the box's back, so a building can't clip into anything.

-- a gable roof (two wedges) over the full width, from z0 to z1, its ridge `pedH` above `y`
local function gableRoof(parent: Instance, cf: CFrame, hw: number, y: number, z0: number, z1: number, pedH: number, color: Color3)
	for _, side in ipairs({ -1, 1 }) do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Roof"
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanTouch = false
		wedge.CanQuery = false
		wedge.Size = Vector3.new(z1 - z0, pedH, hw)
		wedge.CFrame = cf * CFrame.new(side * hw / 2, y + pedH / 2, (z0 + z1) / 2) * CFrame.Angles(0, side * -math.pi / 2, 0)
		wedge.Color = color
		wedge.Material = Enum.Material.Slate
		wedge.Parent = parent
	end
end

-- a Roman temple (prostyle): a podium with a step, a row of columns across the front only, the cella (shrine)
-- behind them as wide as the podium, the entablature and a gable roof. No columns down the sides, so none can
-- pass through the cella walls. Needs h of at least 17.
local function cliffTemple(parent: Instance, cf: CFrame, hw: number, d: number, h: number, gilded: boolean)
	local model = Instance.new("Model")
	model.Name = "Temple"
	model.Parent = parent
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	local P = 1.4 -- podium height
	local E = 1.8 -- architrave and cornice
	local pedH = math.clamp(hw * 0.3, 3, 5.5)
	local colH = h - P - E - pedH - 1.2
	-- the step at the front and the podium behind it (the podium runs 1 stud into the rock below, so it never floats)
	part(model, "Step", Vector3.new(hw * 2 - 4, 1.6, 1.2), at(0, -0.2, 0.6), MARBLE_DARK, Enum.Material.Marble)
	part(model, "Podium", Vector3.new(hw * 2, P + 1, d - 1.2), at(0, (P - 1) / 2, 1.2 + (d - 1.2) / 2), MARBLE_DARK, Enum.Material.Marble)
	-- the front columns
	local n = if hw >= 12 then 6 else 4
	local r = math.clamp(hw * 2 / (n * 5), 0.8, 1.3)
	for c = 0, n - 1 do
		local x = -(hw - 1.9) + c * (2 * (hw - 1.9)) / (n - 1)
		column(model, at(x, P, 3).Position, colH, r, false, gilded)
	end
	-- the cella: from behind the porch to the back of the box, as wide as the podium
	local cz0 = 3 + r * 1.4 + 1.6
	part(model, "Cella", Vector3.new(hw * 2 - 1, colH, d - cz0 - 0.3), at(0, P + colH / 2, cz0 + (d - cz0 - 0.3) / 2), MARBLE_SHADE, Enum.Material.Marble)
	part(model, "Door", Vector3.new(3.2, math.min(colH * 0.62, 8), 0.3), at(0, P + math.min(colH * 0.62, 8) / 2, cz0 - 0.1), WOOD, Enum.Material.Wood)
	for _, side in ipairs({ -1, 1 }) do
		banner(model, at(side * 3.6, P + colH * 0.55, cz0 - 0.2), 2, math.min(colH * 0.45, 7))
	end
	-- entablature: architrave with a gold frieze, then the cornice
	local top = P + colH
	part(model, "Architrave", Vector3.new(hw * 2 - 0.4, 1.2, d - 1.4), at(0, top + 0.6, 1.2 + (d - 1.4) / 2), MARBLE, Enum.Material.Marble)
	part(model, "Frieze", Vector3.new(hw * 2 - 0.3, 0.45, 0.2), at(0, top + 0.75, 1.1), GOLD, Enum.Material.Metal)
	part(model, "Cornice", Vector3.new(hw * 2, 0.6, d - 0.8), at(0, top + 1.5, 0.8 + (d - 0.8) / 2), MARBLE, Enum.Material.Marble)
	-- the gable roof and a gold acroterion on the front of the ridge
	gableRoof(model, cf, hw, top + E, 0.8, d, pedH, ROOF)
	part(model, "Acroterion", Vector3.new(1, 1.2, 1), at(0, top + E + pedH + 0.6, 1.3), GOLD, Enum.Material.Metal)
	return model
end

-- a tholos: a round shrine with a ring of columns and a stepped bronze dome. Box: hw 9, d 16, h at least 15.
local function cliffTholos(parent: Instance, cf: CFrame, h: number)
	local model = Instance.new("Model")
	model.Name = "Tholos"
	model.Parent = parent
	local function at(x: number, y: number, z: number): Vector3
		return (cf * CFrame.new(x, y, z)).Position
	end
	local P = 1.4
	local colH = h - P - 1.2 - 3.6 - 1
	local cz = 8.5 -- the middle of the round building
	part(model, "Step", Vector3.new(7, 1.6, 1.4), cf * CFrame.new(0, -0.2, 0.7), MARBLE_DARK, Enum.Material.Marble)
	cylinder(model, "Podium", 7.4, P + 1, at(0, (P - 1) / 2, cz), MARBLE_DARK, Enum.Material.Marble)
	cylinder(model, "Cella", 4, colH, at(0, P + colH / 2, cz), MARBLE_SHADE, Enum.Material.Marble)
	part(model, "Door", Vector3.new(2.2, math.min(colH * 0.6, 6), 0.3), cf * CFrame.new(0, P + math.min(colH * 0.6, 6) / 2, cz - 4.05), WOOD, Enum.Material.Wood)
	for k = 0, 9 do
		local a = (k + 0.5) / 10 * 2 * math.pi
		column(model, at(math.cos(a) * 6, P, cz + math.sin(a) * 6), colH, 0.55, false, k % 2 == 0)
	end
	local top = P + colH
	cylinder(model, "Entablature", 6.9, 1.2, at(0, top + 0.6, cz), MARBLE, Enum.Material.Marble)
	cylinder(model, "Frieze", 6.95, 0.4, at(0, top + 0.6, cz), GOLD, Enum.Material.Metal)
	for k, rr in ipairs({ 6.2, 4.6, 2.8 }) do
		cylinder(model, "Dome", rr, 1.2, at(0, top + 1.2 + (k - 0.5) * 1.2, cz), BRONZE, Enum.Material.Metal)
	end
	cylinder(model, "Finial", 0.4, 1, at(0, top + 1.2 + 3.6 + 0.5, cz), GOLD, Enum.Material.Metal)
	return model
end

-- an exedra: a curved marble wall with a bench and three statues on pedestals, for low ledges.
-- Box: hw 12, d 9, h at least 10.
local function cliffExedra(parent: Instance, cf: CFrame, h: number)
	local model = Instance.new("Model")
	model.Name = "Exedra"
	model.Parent = parent
	local wallH = math.min(h - 0.8, 12)
	part(model, "Floor", Vector3.new(24, 1.4, 9), cf * CFrame.new(0, -0.3, 4.5), MARBLE_DARK, Enum.Material.Marble)
	-- the wall: seven straight pieces round a half circle (radius 8, centre 1 stud in from the front)
	local segs = 7
	for k = 0, segs - 1 do
		local th = (k + 0.5) / segs * math.pi -- 0 = right end, pi = left end, pi/2 = the back
		local x, z = math.cos(th) * 8, 1 + math.sin(th) * 7.2
		local seg = 8 * math.pi / segs * 1.1
		local wcf = cf * CFrame.new(x, 0.4 + wallH / 2, z) * CFrame.Angles(0, -th + math.pi / 2, 0)
		part(model, "ExedraWall", Vector3.new(seg, wallH, 1), wcf, MARBLE, Enum.Material.Marble)
		part(model, "ExedraCoping", Vector3.new(seg + 0.2, 0.4, 1.3), wcf * CFrame.new(0, wallH / 2 + 0.2, 0), GOLD, Enum.Material.Metal)
		part(model, "Bench", Vector3.new(seg, 1, 1.2), cf * CFrame.new(math.cos(th) * 6.8, 0.9, 1 + math.sin(th) * 6.1) * CFrame.Angles(0, -th + math.pi / 2, 0), MARBLE_DARK, Enum.Material.Marble)
	end
	-- three statues standing in front of the wall
	for _, x in ipairs({ -4.5, 0, 4.5 }) do
		local z = 1 + math.sqrt(math.max(0, 64 - x * x)) * 0.9 - 3.4
		local base = cf * CFrame.new(x, 0.4, z)
		part(model, "Pedestal", Vector3.new(1.8, 1.6, 1.8), base * CFrame.new(0, 0.8, 0), MARBLE_DARK, Enum.Material.Marble)
		part(model, "StatueRobe", Vector3.new(1.4, 3.2, 1), base * CFrame.new(0, 3.2, 0), MARBLE, Enum.Material.Marble)
		part(model, "StatueHead", Vector3.new(0.9, 0.9, 0.9), base * CFrame.new(0, 5.25, 0), MARBLE, Enum.Material.Marble, Enum.PartType.Ball)
	end
	return model
end

-- a Roman theatre: a half-bowl of seats rising up and back into the cliff, facing out over the road, with a ring
-- of statues on columns round its top. Box: hw 28, d 29, h at least 20.
local function cliffTheatre(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "Theatre"
	model.Parent = parent
	local center = cf * CFrame.new(0, 0, 1.5)
	cylinder(model, "Orchestra", 3.5, 0.3, (center * CFrame.new(0, 0.15, 2)).Position, MARBLE, Enum.Material.Marble)
	for tier = 1, 12 do
		local rho = 3 + tier * 1.8
		local segs = 12
		for k = 0, segs - 1 do
			local th = (k + 0.5) / segs * math.pi -- 0..pi, the bowl opens towards the road
			local hh = tier * 1.1
			local segLen = rho * math.pi / segs * 1.12
			local seatCf = center * CFrame.new(math.cos(th) * rho, hh / 2, math.sin(th) * rho) * CFrame.Angles(0, -th + math.pi / 2, 0)
			part(model, "Seat", Vector3.new(segLen, hh, 1.9), seatCf, if tier % 2 == 0 then MARBLE else MARBLE_DARK, Enum.Material.Marble)
		end
	end
	for k = 0, 8 do
		local th = k / 8 * math.pi
		local rho = 3 + 12 * 1.8
		local pos = (center * CFrame.new(math.cos(th) * rho, 0, math.sin(th) * rho)).Position
		column(model, pos + Vector3.new(0, 13.2, 0), 6, 0.7, false, k % 2 == 0)
	end
	return model
end

-- a Mediterranean cypress: a thin trunk and three stacked dark cones (cylinders and balls)
local function cypress(parent: Instance, base: Vector3, height: number)
	local r = height * 0.13
	cylinder(parent, "Trunk", r * 0.3, height * 0.25, base + Vector3.new(0, height * 0.12, 0), Color3.fromRGB(70, 52, 38), Enum.Material.Wood)
	for k = 0, 2 do
		local f = 1 - k * 0.28
		local y = height * (0.32 + k * 0.22)
		local leaf = part(parent, "Pine", Vector3.new(r * 2 * f, height * 0.42, r * 2 * f), CFrame.new(base + Vector3.new(0, y, 0)), if k % 2 == 0 then PINE else PINE_LIGHT, Enum.Material.Grass, Enum.PartType.Ball)
		leaf.CastShadow = true
	end
end

-- a round Roman arch of stone blocks; `cf` is the middle of the opening at its foot (RightVector across the
-- opening, UpVector up). The arch springs at `springY` and spans `span`; with `fillTo`, the wall above it is
-- filled up to that height (the spandrels), so it reads as an arcade wall and not a loose ring
local function arch(parent: Instance, cf: CFrame, span: number, springY: number, thick: number, depth: number, color: Color3, mat: Enum.Material, fillTo: number?)
	local r = span / 2
	local n = math.max(5, math.floor(span * 0.6) + 1)
	if n % 2 == 0 then
		n += 1 -- an odd count, so there is a keystone at the top
	end
	for k = 0, n - 1 do
		local a0 = math.pi * k / n
		local a1 = math.pi * (k + 1) / n
		local am = (a0 + a1) / 2
		local rm = r + thick / 2
		local segLen = 2 * (r + thick) * math.sin((a1 - a0) / 2) + 0.12
		local key = k == (n - 1) // 2
		part(
			parent,
			if key then "Keystone" else "Voussoir",
			Vector3.new(segLen, thick + (if key then 0.4 else 0), depth + (if key then 0.2 else 0)),
			cf * CFrame.new(math.cos(am) * rm, springY + math.sin(am) * rm, 0) * CFrame.Angles(0, 0, am - math.pi / 2),
			color,
			mat
		)
		if fillTo then
			local x0, x1 = math.cos(a0) * (r + thick), math.cos(a1) * (r + thick)
			local yTop = springY + math.min(math.sin(a0), math.sin(a1)) * (r + thick)
			local h = fillTo - yTop
			if h > 0.2 then
				part(parent, "Spandrel", Vector3.new(math.abs(x1 - x0) + 0.1, h, depth * 0.85), cf * CFrame.new((x0 + x1) / 2, yTop + h / 2, 0), color, mat)
			end
		end
	end
end

-- ===== the legion's road blocks (in place of the old fallen columns) =====
-- `cf` is the middle of the block's foot on the road: RightVector runs across the road for `len`, UpVector is up.
-- `solidParent` gets the parts balls hit, `deco` the trimmings.

-- a wall of red legionary shields (scuta), leaning back a little, with spears behind
local function shieldWall(solidParent: Instance, deco: Instance, cf: CFrame, len: number)
	local n = math.max(2, math.floor(len / 2.7))
	local w = len / n
	for k = 0, n - 1 do
		local x = -len / 2 + (k + 0.5) * w
		local scf = cf * CFrame.new(x, 2.4, 0) * CFrame.Angles(math.rad(-8), 0, 0)
		solid(part(solidParent, "Shield", Vector3.new(w - 0.15, 4.8, 0.6), scf, CRIMSON, Enum.Material.Wood))
		part(deco, "ShieldBoss", Vector3.new(1, 1, 1), scf * CFrame.new(0, 0, -0.4), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		part(deco, "ShieldRim", Vector3.new(w - 0.1, 0.25, 0.7), scf * CFrame.new(0, 2.3, 0), GOLD, Enum.Material.Metal)
		part(deco, "ShieldRim", Vector3.new(w - 0.1, 0.25, 0.7), scf * CFrame.new(0, -2.3, 0), GOLD, Enum.Material.Metal)
		part(deco, "ShieldBar", Vector3.new(0.3, 4.3, 0.66), scf, GOLD, Enum.Material.Metal)
		if k % 2 == 0 then
			local spear = cf * CFrame.new(x, 4.5, 1.4) * CFrame.Angles(math.rad(-14), 0, 0)
			part(deco, "Spear", Vector3.new(0.25, 8, 0.25), spear, WOOD, Enum.Material.Wood)
			part(deco, "SpearTip", Vector3.new(0.35, 1, 0.35), spear * CFrame.new(0, 4.4, 0), Color3.fromRGB(170, 170, 176), Enum.Material.Metal)
		end
	end
end

-- a supply wagon left across the road, loaded with amphorae and sacks
local function supplyCart(solidParent: Instance, deco: Instance, cf: CFrame, len: number)
	local bodyLen = len - 1
	solid(part(solidParent, "CartBed", Vector3.new(bodyLen, 2.6, 4.4), cf * CFrame.new(0, 2.5, 0), WOOD, Enum.Material.WoodPlanks))
	for _, z in ipairs({ -2.3, 2.3 }) do
		part(deco, "CartSide", Vector3.new(bodyLen, 1.2, 0.3), cf * CFrame.new(0, 4.3, z), Color3.fromRGB(128, 90, 58), Enum.Material.WoodPlanks)
	end
	for _, x in ipairs({ -bodyLen / 2 + 1.8, bodyLen / 2 - 1.8 }) do
		for _, z in ipairs({ -2.6, 2.6 }) do
			-- a wheel: a cylinder turned so its axle runs along the road
			solid(part(solidParent, "CartWheel", Vector3.new(0.5, 3.6, 3.6), cf * CFrame.new(x, 1.8, z) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(84, 58, 38), Enum.Material.Wood, Enum.PartType.Cylinder))
			part(deco, "WheelHub", Vector3.new(0.6, 0.9, 0.9), cf * CFrame.new(x, 1.8, z) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(60, 60, 64), Enum.Material.Metal, Enum.PartType.Cylinder)
		end
	end
	for k = 0, math.floor(bodyLen / 2.4) - 1 do
		local x = -bodyLen / 2 + 1.4 + k * 2.4
		if k % 3 == 2 then
			part(deco, "Sack", Vector3.new(2, 1.4, 2.6), cf * CFrame.new(x, 4.5, 0), Color3.fromRGB(196, 176, 130), Enum.Material.Fabric)
		else
			local acf = cf * CFrame.new(x, 4.6, 0) * CFrame.Angles(math.rad(70), 0, 0)
			part(deco, "Amphora", Vector3.new(1.6, 2.4, 1.6), acf, TERRACOTTA, Enum.Material.Slate, Enum.PartType.Ball)
		end
	end
end

-- a row of big wine amphorae standing across the road
local function amphoraRow(solidParent: Instance, deco: Instance, cf: CFrame, len: number)
	local n = math.max(2, math.floor(len / 2.6))
	local w = len / n
	for k = 0, n - 1 do
		local x = -len / 2 + (k + 0.5) * w
		local base = cf * CFrame.new(x, 0, (if k % 2 == 0 then 0.4 else -0.4))
		local color = if k % 2 == 0 then TERRACOTTA else TERRACOTTA:Lerp(Color3.new(0, 0, 0), 0.15)
		solid(part(solidParent, "AmphoraFoot", Vector3.new(1.2, 1.2, 1.2), base * CFrame.new(0, 0.6, 0), color, Enum.Material.Slate, Enum.PartType.Ball))
		solid(part(solidParent, "AmphoraBody", Vector3.new(2.8, w - 0.2, w - 0.2), base * CFrame.new(0, 2.4, 0) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.Material.Slate, Enum.PartType.Cylinder))
		solid(part(solidParent, "AmphoraShoulder", Vector3.new(w - 0.2, w - 0.2, w - 0.2), base * CFrame.new(0, 3.8, 0), color, Enum.Material.Slate, Enum.PartType.Ball))
		part(deco, "AmphoraNeck", Vector3.new(1.4, 0.8, 0.8), base * CFrame.new(0, 5.3, 0) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.Material.Slate, Enum.PartType.Cylinder)
		for _, sd in ipairs({ -1, 1 }) do
			part(deco, "AmphoraHandle", Vector3.new(0.3, 1.5, 0.3), base * CFrame.new(sd * 0.75, 5.1, 0) * CFrame.Angles(0, 0, sd * math.rad(25)), color, Enum.Material.Slate)
		end
		part(deco, "AmphoraBand", Vector3.new(0.25, w - 0.1, w - 0.1), base * CFrame.new(0, 3.0, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(40, 30, 26), Enum.Material.Slate, Enum.PartType.Cylinder)
	end
end

-- a legion barricade: a log with sharpened stakes crossed through it
local function barricade(solidParent: Instance, deco: Instance, cf: CFrame, len: number)
	solid(part(solidParent, "BarricadeLog", Vector3.new(len, 2.2, 2.2), cf * CFrame.new(0, 1.1, 0), WOOD, Enum.Material.Wood, Enum.PartType.Cylinder))
	local n = math.max(2, math.floor(len / 2.6))
	for k = 0, n - 1 do
		local x = -len / 2 + (k + 0.5) * len / n
		for _, sd in ipairs({ -1, 1 }) do
			local scf = cf * CFrame.new(x, 2.2, 0) * CFrame.Angles(sd * math.rad(38), 0, 0)
			solid(part(solidParent, "Stake", Vector3.new(0.5, 6, 0.5), scf, Color3.fromRGB(150, 112, 74), Enum.Material.Wood))
			part(deco, "StakeTip", Vector3.new(0.55, 0.8, 0.55), scf * CFrame.new(0, 3.3, 0), Color3.fromRGB(210, 190, 150), Enum.Material.Wood)
		end
	end
end

-- (`facing` points towards whoever is looking: the balls coming down the road)
-- a legion standard: a weighted base, a pole with gold discs, a crimson vexillum and the gold eagle on top
local function legionStandard(solidParent: Instance, deco: Instance, base: Vector3, facing: Vector3)
	local cf = CFrame.lookAt(base, base + facing)
	solid(part(solidParent, "StandardBase", Vector3.new(2.8, 1.4, 2.8), cf * CFrame.new(0, 0.7, 0), MARBLE_DARK, Enum.Material.Marble))
	solid(part(solidParent, "StandardPole", Vector3.new(12, 0.7, 0.7), cf * CFrame.new(0, 7.4, 0) * CFrame.Angles(0, 0, math.pi / 2), WOOD, Enum.Material.Wood, Enum.PartType.Cylinder))
	for k = 0, 2 do
		part(deco, "Phalera", Vector3.new(0.3, 1.2, 1.2), cf * CFrame.new(0, 2.6 + k * 1.5, -0.45) * CFrame.Angles(0, math.pi / 2, 0), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
	end
	part(deco, "StandardBar", Vector3.new(4.2, 0.3, 0.3), cf * CFrame.new(0, 11.2, 0), GOLD, Enum.Material.Metal)
	banner(deco, cf * CFrame.new(0, 9.3, -0.45), 3.6, 3.4)
	-- the eagle (aquila): body, head and spread wings
	local e = cf * CFrame.new(0, 13.8, 0)
	part(deco, "EagleBody", Vector3.new(1.2, 1.2, 1.2), e, GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	part(deco, "EagleHead", Vector3.new(0.7, 0.7, 0.7), e * CFrame.new(0, 0.7, -0.5), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	for _, sd in ipairs({ -1, 1 }) do
		part(deco, "EagleWing", Vector3.new(2.4, 0.9, 0.2), e * CFrame.new(sd * 1.3, 0.6, 0) * CFrame.Angles(0, 0, sd * math.rad(35)), GOLD, Enum.Material.Metal)
	end
	part(deco, "EaglePerch", Vector3.new(1.6, 0.4, 0.5), e * CFrame.new(0, -0.8, 0), GOLD, Enum.Material.Metal)
end

-- a marble statue of an emperor (raised arm, crimson cloak) on a tall pedestal
local function emperorStatue(solidParent: Instance, deco: Instance, base: Vector3, facing: Vector3, gilded: boolean)
	local cf = CFrame.lookAt(base, base + facing)
	local stone = if gilded then GOLD else MARBLE
	local stoneMat = if gilded then Enum.Material.Metal else Enum.Material.Marble
	solid(part(solidParent, "Pedestal", Vector3.new(3.2, 5, 3.2), cf * CFrame.new(0, 2.5, 0), MARBLE_DARK, Enum.Material.Marble))
	part(deco, "PedestalCornice", Vector3.new(3.7, 0.5, 3.7), cf * CFrame.new(0, 5.2, 0), MARBLE, Enum.Material.Marble)
	part(deco, "PedestalPlaque", Vector3.new(2, 1.2, 0.1), cf * CFrame.new(0, 3.2, -1.62), GOLD, Enum.Material.Metal)
	part(deco, "StatueToga", Vector3.new(1.9, 4.6, 1.3), cf * CFrame.new(0, 7.75, 0), stone, stoneMat)
	part(deco, "StatueCloak", Vector3.new(2.1, 4, 0.3), cf * CFrame.new(0, 8, 0.75), CRIMSON, Enum.Material.Fabric)
	part(deco, "StatueHead", Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 10.7, 0), stone, stoneMat, Enum.PartType.Ball)
	part(deco, "StatueWreath", Vector3.new(0.25, 1.3, 1.3), cf * CFrame.new(0, 11.05, 0) * CFrame.Angles(0, 0, math.pi / 2), LAUREL, Enum.Material.Grass, Enum.PartType.Cylinder)
	part(deco, "StatueArm", Vector3.new(0.5, 2.6, 0.5), cf * CFrame.new(1.25, 10.4, -0.3) * CFrame.Angles(math.rad(25), 0, math.rad(-20)), stone, stoneMat)
	part(deco, "StatueArm", Vector3.new(0.5, 2.4, 0.5), cf * CFrame.new(-1.15, 8.3, 0) * CFrame.Angles(0, 0, math.rad(8)), stone, stoneMat)
end

type Bar = { part: BasePart, post: BasePart, center: Vector3, phase: number }
type Mountain = {
	model: Model,
	root: BasePart, -- everything except the spinning bars is welded to this, so the mountain moves as one piece
	bars: { Bar },
	gate: { BasePart },
	spots: { Vector3 },
	hubTop: Vector3?, -- where the chain hub sits on top of the tower when the mountain has risen
}
-- a building's box: `cf` its middle (upright, z into the cliff), `half` its half size, `front` the middle of
-- its front edge at floor level, `sag` how far its front is set back from the rail at the middle
type Box = { cf: CFrame, half: Vector3, kind: string, front: CFrame, h: number, sag: number, index: number, rail: number }
type Loop = { index: number, y: number, r: number, w: number, kind: string }

-- the road loops that pass a given angle around the mountain, top first
local function loopsAt(path: Path, angle: number): { Loop }
	local found: { Loop } = {}
	local lastIndex = -10
	for i = 2, path.helixEnd do
		local p = path.points[i]
		local r = horizontal(p).Magnitude
		local d = math.abs(angleDiff(angleOf(p), angle))
		if d < (SEG_LEN * 0.6) / r then
			if i - lastIndex > 3 then
				table.insert(found, { index = i, y = p.Y, r = r, w = path.widths[i], kind = path.kinds[i] })
			end
			lastIndex = i
		end
	end
	return found
end

-- the exit tunnel behind the finish line (the builder and the race both use it): it runs on along the last
-- direction of the road from the finish line to just in front of the arena wall. Distances are along that
-- direction from the finish line. A finished ball glides in to `parkDist`, behind the last (solid) veil at
-- `hideDist`, so it disappears into the dark instead of stopping at the line.
type Exit = { last: Vector3, fu: Vector3, width: number, height: number, startDist: number, hideDist: number, parkDist: number, endDist: number }
local function exitGeometry(path: Path): Exit
	local points = path.points
	local last = points[#points]
	local fu = horizontal(last - points[#points - 1]).Unit
	local tunnelEnd = 218.5 -- just in front of the arena wall
	local reach = (tunnelEnd - horizontal(last).Magnitude) / math.max(0.3, fu:Dot(horizontal(last).Unit))
	local startDist = 3.5
	local endDist = math.max(startDist + 14, reach)
	local parkDist = endDist - BALL_SIZE / 2 - 1.2
	local hideDist = parkDist - BALL_SIZE / 2 - 1.5
	return {
		last = last,
		fu = fu,
		width = TRACK_W + 1,
		height = ARCH_H - 5,
		startDist = startDist,
		hideDist = hideDist,
		parkDist = parkDist,
		endDist = endDist,
	}
end

local function buildMountain(path: Path, rig: Rig?): Mountain
	local model = Instance.new("Model")
	model.Name = "MountOlympus"
	local points = path.points
	local bars: { Bar } = {}
	local gate: { BasePart } = {}
	local rng = Random.new(1234) -- the same mountain every round
	local gateDir = path.gateDir
	local gateSide = gateDir:Cross(Vector3.yAxis).Unit
	local deco = Instance.new("Model")
	deco.Name = "Scenery"
	deco.Parent = model

	-- ===== where the buildings go (from the temple run, the pillar maze, down) =====
	-- Each building is a box standing on the rock just behind the inner rail of a road loop, under the loop above.
	-- A box is used only if it is clear of every bit of road (with its rails and the rock under it) and of the
	-- other buildings; then the rock is cut back to the box, so every building stands in its own alcove and
	-- nothing passes through anything.
	local boxes: { Box } = {}
	local function addBox(b: Box)
		table.insert(boxes, b)
	end
	-- the base temple gateway at the foot of the spiral (drawn with the road) gets a box too, so the rock is cut
	-- back from its inner columns and roof
	do
		local a = points[path.helixEnd]
		local fu = horizontal(points[path.helixEnd + 1] - a).Unit
		local right = fu:Cross(Vector3.yAxis).Unit
		local center = a + fu * 6 + Vector3.new(0, 13, 0)
		addBox({ cf = CFrame.fromMatrix(center, right, Vector3.yAxis, -fu), half = Vector3.new(TRACK_W / 2 + 5, 14, 9.5), kind = "gateway", front = CFrame.new(center), h = 0, sag = 0, index = 0, rail = 0 })
	end
	local function boxClear(cf: CFrame, half: Vector3, margin: number): boolean
		local center = cf.Position
		for i = 2, #points do
			local p = points[i]
			-- the road takes from 7 studs under its surface (the rock under it) to the top of its rails
			if p.Y - 7 < center.Y + half.Y and p.Y + RAIL_H + 1.5 > center.Y - half.Y then
				local q = cf:PointToObjectSpace(p)
				local dx = math.max(math.abs(q.X) - half.X, 0)
				local dz = math.max(math.abs(q.Z) - half.Z, 0)
				if dx * dx + dz * dz < (path.widths[i] / 2 + 1.2) ^ 2 then
					return false
				end
			end
		end
		for _, b in ipairs(boxes) do
			if math.abs(b.cf.Y - center.Y) < b.half.Y + half.Y + margin then
				local reachA = Vector3.new(b.half.X, 0, b.half.Z).Magnitude
				local reachB = Vector3.new(half.X, 0, half.Z).Magnitude
				if horizontal(b.cf.Position - center).Magnitude < reachA + reachB + margin then
					return false
				end
			end
		end
		return true
	end
	-- the kinds of building: half width, depth, and the lowest and highest they can be
	local KINDS: { [string]: { hw: number, d: number, hMin: number, hMax: number } } = {
		theatre = { hw = 28, d = 29, hMin = 20, hMax = 20 },
		temple = { hw = 13, d = 17, hMin = 20, hMax = 28 },
		smallTemple = { hw = 10.5, d = 14, hMin = 16, hMax = 22 },
		tholos = { hw = 9, d = 16, hMin = 15, hMax = 21 },
		exedra = { hw = 12, d = 9, hMin = 10, hMax = 12 },
	}
	local CYCLE = { "temple", "tholos", "smallTemple", "exedra", "temple", "smallTemple" }
	local templeRunStart = path.helixEnd
	for i = 2, path.helixEnd do
		if path.kinds[i] == "temple" then
			templeRunStart = i
			break
		end
	end
	local placed = 0
	local theatres = 0
	local ANGLES = 40
	for step = 0, ANGLES - 1 do
		local angle = path.startAngle + step * (2 * math.pi / ANGLES) + 0.05
		local loops = loopsAt(path, angle)
		for li = 1, #loops do
			local lower = loops[li]
			local upperY = if li == 1 then Y_TOP else loops[li - 1].y
			local okKind = lower.kind ~= "temple" and lower.kind ~= "colonnade" and lower.kind ~= "finish"
			if okKind and lower.index > templeRunStart and lower.index < path.helixEnd - 6 then
				-- the banked road's inner edge is lower than its middle: the building stands at the edge's height
				local floorY = lower.y + 0.3 - (if lower.kind == "stairs" then 0 else math.sin(BANK) * lower.w / 2)
				local room = upperY - 7.5 - floorY
				local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
				local across = Vector3.yAxis:Cross(out).Unit
				-- the cycle's next kind first, then the others, biggest first
				local order: { string } = {}
				if theatres < 2 and (lower.kind == "theatre" or lower.kind == "lightning") then
					table.insert(order, "theatre")
				end
				table.insert(order, CYCLE[placed % #CYCLE + 1])
				for _, k in ipairs({ "temple", "smallTemple", "tholos", "exedra" }) do
					table.insert(order, k)
				end
				for _, kind in ipairs(order) do
					local spec = KINDS[kind]
					-- the road keeps dropping: across the building's width it must stay nearly level, or one end of
					-- the building would sit low and the other float over the road
					local k = math.ceil(spec.hw / SEG_LEN) + 1
					local up = points[math.max(2, lower.index - k)]
					local down = points[math.min(path.helixEnd, lower.index + k)]
					local level = math.abs(up.Y - down.Y) <= 4.5
					if level and room >= spec.hMin then
						local h = math.min(room, spec.hMax)
						-- the box's front is straight but the road curves: set it back by the sag of the curve, so
						-- its front corners are behind the rail too
						local front0 = lower.r - lower.w / 2 - 3.5
						local sag = spec.hw * spec.hw / (2 * front0)
						local front = front0 - sag
						if front - spec.d > 12 then
							local cf = CFrame.fromMatrix(out * front + Vector3.new(0, floorY, 0), across, Vector3.yAxis, -out)
							local boxCf = cf * CFrame.new(0, (h - 1) / 2, spec.d / 2)
							local half = Vector3.new(spec.hw, (h + 1) / 2, spec.d / 2)
							if boxClear(boxCf, half, 6) then
								placed += 1
								if kind == "theatre" then
									theatres += 1
								end
								addBox({ cf = boxCf, half = half, kind = kind, front = cf, h = h, sag = sag, index = placed, rail = lower.r - lower.w / 2 - 1.1 })
								break
							end
						end
					end
				end
			end
		end
	end

	-- where a ray from the mountain's axis (at the box's height) first meets a box, or nil
	local function rayEntry(b: Box, dir: Vector3): number?
		local o = b.cf:PointToObjectSpace(Vector3.new(0, b.cf.Y, 0))
		local d = b.cf:VectorToObjectSpace(dir)
		local tmin, tmax = -math.huge, math.huge
		for _, axis in ipairs({ { o.X, d.X, b.half.X }, { o.Z, d.Z, b.half.Z } }) do
			local oo, dd, hh = axis[1], axis[2], axis[3]
			if math.abs(dd) < 1e-6 then
				if math.abs(oo) > hh then
					return nil
				end
			else
				local t1, t2 = (-hh - oo) / dd, (hh - oo) / dd
				tmin = math.max(tmin, math.min(t1, t2))
				tmax = math.min(tmax, math.max(t1, t2))
			end
		end
		if tmax < math.max(tmin, 0) then
			return nil
		end
		return math.max(tmin, 0)
	end
	-- how far a point is outside a box (0 inside)
	local function outsideBox(b: Box, pos: Vector3): number
		local q = b.cf:PointToObjectSpace(pos)
		local dx = math.max(math.abs(q.X) - b.half.X, 0)
		local dy = math.max(math.abs(q.Y) - b.half.Y, 0)
		local dz = math.max(math.abs(q.Z) - b.half.Z, 0)
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end

	-- ===== the rock: bands of wedges, each cut back where it would reach into a building's box =====
	local y = BASE_Y
	local sectorAngle = 2 * math.pi / SECTORS
	while y < Y_TOP - 1 do
		local band = math.min(BAND, Y_TOP - 1 - y)
		local mid = y + band / 2
		local radius = innerRadiusAt(path, y + band) - 0.6
		local t = math.clamp((y - BASE_Y) / (Y_TOP - BASE_Y), 0, 1)
		for s = 0, SECTORS - 1 do
			local a = path.startAngle + (s + 0.5) * sectorAngle
			local reach = radius - rng:NextNumber(0, 2.2) -- uneven faces, never out into the road
			for _, b in ipairs(boxes) do
				-- a band is cut if any of it is above the building's floor and below its top
				local floorY = b.cf.Y - b.half.Y + 1
				if y + band > floorY + 0.1 and y < b.cf.Y + b.half.Y + 0.5 then
					for _, f in ipairs({ -0.55, -0.25, 0, 0.25, 0.55 }) do
						local ra = a + f * sectorAngle
						local hit = rayEntry(b, Vector3.new(math.cos(ra), 0, math.sin(ra)))
						if hit then
							reach = math.min(reach, hit - 0.3)
						end
					end
				end
			end
			if reach > 1 then
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				local wide = 2 * reach * math.tan(sectorAngle / 2) * 1.06 + 0.4
				local shade = ROCK_LOW:Lerp(ROCK_HIGH, t):Lerp(ROCK_BLUE, rng:NextNumber(0, 0.45))
				shade = shade:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12))
				local center = out * (reach / 2) + Vector3.new(0, mid, 0)
				local rock = part(model, "Rock", Vector3.new(wide, band + 0.05, reach), CFrame.lookAt(center, center + out), shade, if rng:NextNumber() < 0.7 then Enum.Material.Rock else Enum.Material.Slate)
				solid(rock)
			end
		end
		y += band
	end

	-- loose boulders and crags on the cliff faces (scenery only), kept clear of the road and the buildings
	local function clearOfRoad(pos: Vector3, size: number): boolean
		for i = 2, #points do
			local p = points[i]
			local dy = pos.Y - p.Y
			if dy > -size - 7 and dy < size + 9 then
				if horizontal(pos - p).Magnitude < path.widths[i] / 2 + size + 1.5 then
					return false
				end
			end
		end
		for _, b in ipairs(boxes) do
			if outsideBox(b, pos) < size + 3 + b.sag then
				return false
			end
		end
		return true
	end
	for _ = 1, 1500 do
		local a = rng:NextNumber(0, 2 * math.pi)
		local cy = rng:NextNumber(BASE_Y + 30, Y_TOP - 4)
		local size = rng:NextNumber(3, 9)
		local tall = rng:NextNumber() < 0.35 -- some are tall ribs of rock running down the cliff
		local dims = if tall
			then Vector3.new(size * rng:NextNumber(0.5, 0.8), size * rng:NextNumber(1.6, 2.6), size * rng:NextNumber(0.5, 0.8))
			else Vector3.new(size * rng:NextNumber(0.8, 1.5), size * rng:NextNumber(0.6, 1.2), size * rng:NextNumber(0.6, 1.1))
		local reach = dims.Magnitude / 2 -- how far the crag can stick out from its centre, whichever way it turns
		local r = innerRadiusAt(path, cy) - size * 0.35
		local pos = Vector3.new(math.cos(a) * r, cy, math.sin(a) * r)
		if cy + reach < Y_TOP - 1 and clearOfRoad(pos, reach) then
			local shade = ROCK_LOW:Lerp(ROCK_HIGH, rng:NextNumber(0.2, 1)):Lerp(ROCK_BLUE, rng:NextNumber(0, 0.5))
			local crag = part(
				deco,
				"Crag",
				dims,
				if tall
					then CFrame.new(pos) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 6.3), rng:NextNumber(-0.25, 0.25))
					else CFrame.new(pos) * CFrame.Angles(rng:NextNumber(0, 6.3), rng:NextNumber(0, 6.3), rng:NextNumber(0, 6.3)),
				shade,
				Enum.Material.Rock
			)
			crag.CastShadow = true
		end
	end
	-- cypress trees on the steps of the rock
	for _ = 1, 320 do
		local a = rng:NextNumber(0, 2 * math.pi)
		local cy = math.floor(rng:NextNumber(Y_END + 6, Y_TOP - 6) / BAND) * BAND + (BASE_Y % BAND)
		local here = innerRadiusAt(path, cy)
		local above = innerRadiusAt(path, cy + BAND)
		if here - above > 1.1 then
			local h = rng:NextNumber(5, 9)
			local base = Vector3.new(math.cos(a) * (above + 0.4), cy, math.sin(a) * (above + 0.4))
			if clearOfRoad(base + Vector3.new(0, h / 2, 0), h / 2 + 1) then
				cypress(deco, base, h)
			end
		end
	end

	-- ===== the buildings, each in its box =====
	for _, b in ipairs(boxes) do
		if b.kind ~= "gateway" then
			local cf = b.front
			local d = b.half.Z * 2
			-- the paved terrace: only under the building itself (nothing in front of it, so no base can reach the
			-- rail or the road), down to the cut rock below
			part(deco, "Terrace", Vector3.new(b.half.X * 2, 5, d), cf * CFrame.new(0, -2.55, d / 2), MARBLE_DARK, Enum.Material.Marble)
			if b.kind == "theatre" then
				cliffTheatre(deco, cf)
			elseif b.kind == "temple" or b.kind == "smallTemple" then
				cliffTemple(deco, cf, b.half.X, d, b.h, b.index % 3 == 0)
			elseif b.kind == "tholos" then
				cliffTholos(deco, cf, b.h)
			else
				cliffExedra(deco, cf, b.h)
			end
		end
	end

	-- ===== the summit: the plaza, the citadel and Jupiter =====
	local plaza = cylinder(model, "Summit", PLATEAU_R, 2, Vector3.new(0, Y_TOP - 1, 0), MARBLE, Enum.Material.Marble)
	solid(plaza)
	cylinder(deco, "Mosaic", PLATEAU_R - 6, 0.1, Vector3.new(0, Y_TOP + 0.03, 0), MARBLE_DARK, Enum.Material.Marble)
	cylinder(deco, "MosaicRing", PLATEAU_R - 8, 0.12, Vector3.new(0, Y_TOP + 0.05, 0), GOLD, Enum.Material.Metal)
	cylinder(deco, "MosaicInner", PLATEAU_R - 9, 0.14, Vector3.new(0, Y_TOP + 0.07, 0), MARBLE, Enum.Material.Marble)
	-- the rim: a glass wall, with the start gate facing the road
	local gateAngle = path.startAngle
	local gateHalf = (path.widths[2] / 2 + 1) / PLATEAU_R
	local wallCount = 64
	for i = 1, wallCount do
		local a = (i - 0.5) / wallCount * 2 * math.pi
		local diff = angleDiff(a, gateAngle)
		local pos = Vector3.new(math.cos(a) * (PLATEAU_R + 0.4), Y_TOP + 3, math.sin(a) * (PLATEAU_R + 0.4))
		local width = 2 * math.pi * (PLATEAU_R + 0.4) / wallCount + 0.3
		local cf = CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
		if math.abs(diff) < gateHalf then
			local g = part(model, "StartGate", Vector3.new(width, 6, 0.8), cf, GOLD, Enum.Material.Glass)
			g.Transparency = 0.4
			solid(g)
			table.insert(gate, g)
		else
			local w = part(model, "SummitWall", Vector3.new(width, 6, 0.8), cf, Color3.fromRGB(200, 230, 255), Enum.Material.Glass)
			w.Transparency = 0.6
			solid(w)
			if i % 4 == 0 and math.abs(diff) > math.rad(100) then
				-- statues of the gods along the rim
				local s = pos * Vector3.new(0.95, 0, 0.95) + Vector3.new(0, Y_TOP, 0)
				local ped = part(deco, "Pedestal", Vector3.new(2.2, 2, 2.2), CFrame.new(s + Vector3.new(0, 1, 0)), MARBLE_DARK, Enum.Material.Marble)
				solid(ped)
				part(deco, "Statue", Vector3.new(1.2, 3.6, 0.9), CFrame.new(s + Vector3.new(0, 3.8, 0)), MARBLE, Enum.Material.Marble)
				part(deco, "StatueHead", Vector3.new(0.9, 0.9, 0.9), CFrame.new(s + Vector3.new(0, 6.1, 0)), MARBLE, Enum.Material.Marble, Enum.PartType.Ball)
			end
		end
	end

	-- the citadel stands on the back half of the plaza (gateDir points to the gate, so "back" is -gateDir)
	local function on(across: number, back: number, up: number): CFrame
		local pos = (gateSide * across - gateDir * back + Vector3.new(0, up, 0)) * CS + Vector3.new(0, Y_TOP, 0)
		return CFrame.fromMatrix(pos, gateSide, Vector3.yAxis, -gateDir) -- LookVector faces the gate
	end
	local function block(name: string, size: Vector3, cf: CFrame, color: Color3, isSolid: boolean?)
		local b = part(deco, name, size * CS, cf, color, if color == BRICK then Enum.Material.Brick else Enum.Material.Marble)
		if isSolid then
			solid(b)
		end
		return b
	end
	-- the plinth, with wide steps down to the plaza
	block("Plinth", Vector3.new(44, 6, 26), on(0, 20, 3), MARBLE_DARK, true)
	for k = 1, 3 do
		block("PlinthStep", Vector3.new(30, 2 * k, 1.6), on(0, 7 - 0.8 - (3 - k) * 1.6, k), if k % 2 == 0 then MARBLE else MARBLE_DARK, true)
	end
	-- the palace, with a colonnade facing the plaza
	block("Palace", Vector3.new(36, 13, 16), on(0, 22, 12.5), BRICK, false)
	for _, x in ipairs({ -14.2, -7.1, 7.1, 14.2 }) do
		banner(deco, on(x, 13.9, 12), 2.6 * CS, 7 * CS)
	end
	for c = 0, 9 do
		local x = -16 + c * (32 / 9)
		column(deco, on(x, 12.5, 6).Position, 13 * CS, 0.9 * CS, false, false)
	end
	block("PalaceRoof", Vector3.new(38, 1.6, 20), on(0, 20.5, 19.8), MARBLE_DARK, false)
	part(deco, "PalaceFrieze", Vector3.new(38.2, 0.6, 0.3) * CS, on(0, 10.6, 19.4), GOLD, Enum.Material.Metal)
	-- upper hall and its pediment
	block("UpperHall", Vector3.new(24, 9, 11), on(0, 24, 25.1), BRICK, false)
	for c = 0, 5 do
		column(deco, on(-10 + c * 4, 18.2, 20.6).Position, 9 * CS, 0.7 * CS, false, true)
	end
	block("UpperRoof", Vector3.new(26, 1.2, 14), on(0, 22.6, 30.2), MARBLE_DARK, false)
	for _, side in ipairs({ -1, 1 }) do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "PalacePediment"
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanTouch = false
		wedge.CanQuery = false
		wedge.Size = Vector3.new(14, 4, 13) * CS
		wedge.CFrame = on(side * 6.5, 22.6, 32.8) * CFrame.Angles(0, side * -math.pi / 2, 0)
		wedge.Color = ROOF
		wedge.Material = Enum.Material.Slate
		wedge.Parent = deco
	end
	-- the high tower in the middle, with a ring of columns on top and Jupiter standing above it all
	block("Tower", Vector3.new(10, 26, 10), on(0, 26, 43), BRICK, false)
	banner(deco, on(0, 20.9, 45), 5 * CS, 10 * CS)
	block("TowerBand", Vector3.new(10.6, 1, 10.6), on(0, 26, 41), MARBLE_DARK, false)
	part(deco, "TowerFrieze", Vector3.new(10.8, 0.5, 10.8) * CS, on(0, 26, 50), GOLD, Enum.Material.Metal)
	block("TowerCornice", Vector3.new(12.5, 1.2, 12.5), on(0, 26, 56.6), MARBLE_DARK, false)
	for c = 0, 7 do
		local a = c / 8 * 2 * math.pi
		column(deco, on(math.cos(a) * 5, 26 + math.sin(a) * 5, 57.2).Position, 7 * CS, 0.55 * CS, false, true)
	end
	block("TowerTop", Vector3.new(12.5, 1.2, 12.5), on(0, 26, 64.8), MARBLE_DARK, false)
	cylinder(deco, "TowerDome", 4.5 * CS, 1.6 * CS, on(0, 26, 66.2).Position, GOLD, Enum.Material.Metal)
	-- Jupiter: a gold figure raising a thunderbolt
	local z = on(0, 26, 67)
	part(deco, "JupiterPedestal", Vector3.new(3.5, 2, 3.5) * CS, z * CFrame.new(Vector3.new(0, 1, 0) * CS), MARBLE, Enum.Material.Marble)
	for _, side in ipairs({ -1, 1 }) do
		part(deco, "JupiterLeg", Vector3.new(1.1, 3.6, 1.2) * CS, z * CFrame.new(Vector3.new(side * 0.7, 3.8, 0) * CS), GOLD, Enum.Material.Metal)
	end
	part(deco, "JupiterRobe", Vector3.new(3, 2.4, 1.8) * CS, z * CFrame.new(Vector3.new(0, 3.2, 0) * CS), GOLD, Enum.Material.Metal)
	part(deco, "JupiterBody", Vector3.new(2.8, 3.4, 1.6) * CS, z * CFrame.new(Vector3.new(0, 7.3, 0) * CS), GOLD, Enum.Material.Metal)
	part(deco, "JupiterHead", Vector3.new(1.5, 1.6, 1.5) * CS, z * CFrame.new(Vector3.new(0, 9.9, 0) * CS), GOLD, Enum.Material.Metal)
	part(deco, "JupiterBeard", Vector3.new(1.3, 1.2, 0.5) * CS, z * CFrame.new(Vector3.new(0, 9.1, -0.8) * CS), Color3.fromRGB(240, 236, 220), Enum.Material.Marble)
	part(deco, "JupiterArm", Vector3.new(0.9, 3.6, 0.9) * CS, z * CFrame.new(Vector3.new(1.9, 10, 0) * CS) * CFrame.Angles(0, 0, math.rad(-20)), GOLD, Enum.Material.Metal)
	part(deco, "JupiterArm", Vector3.new(0.9, 3, 0.9) * CS, z * CFrame.new(Vector3.new(-1.8, 6.8, -0.4) * CS) * CFrame.Angles(math.rad(20), 0, math.rad(12)), GOLD, Enum.Material.Metal)
	local bolt = part(deco, "Thunderbolt", Vector3.new(0.5, 5, 0.5) * CS, z * CFrame.new(Vector3.new(2.6, 13, 0) * CS) * CFrame.Angles(0, 0, math.rad(-25)), LIGHTNING, Enum.Material.Neon)
	part(deco, "Thunderbolt", Vector3.new(0.5, 2.5, 0.5) * CS, z * CFrame.new(Vector3.new(3.3, 15.4, 0) * CS) * CFrame.Angles(0, 0, math.rad(30)), LIGHTNING, Enum.Material.Neon)
	part(deco, "JupiterCloak", Vector3.new(3.2, 6.2, 0.4) * CS, z * CFrame.new(Vector3.new(0, 6.4, 1) * CS), CRIMSON, Enum.Material.Fabric)
	part(deco, "JupiterWreath", Vector3.new(0.4, 1.75, 1.75) * CS, z * CFrame.new(Vector3.new(0, 10.4, 0) * CS) * CFrame.Angles(0, 0, math.pi / 2), LAUREL, Enum.Material.Grass, Enum.PartType.Cylinder)
	local eagle = z * CFrame.new(Vector3.new(-1.3, 2.6, -1.3) * CS)
	part(deco, "EagleBody", Vector3.new(1.3, 1.3, 1.3) * CS, eagle, GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	part(deco, "EagleHead", Vector3.new(0.8, 0.8, 0.8) * CS, eagle * CFrame.new(Vector3.new(0, 0.8, -0.5) * CS), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	for _, sd in ipairs({ -1, 1 }) do
		part(deco, "EagleWing", Vector3.new(2.2, 0.9, 0.2) * CS, eagle * CFrame.new(Vector3.new(sd * 1.2, 0.7, 0) * CS) * CFrame.Angles(0, 0, sd * math.rad(40)), GOLD, Enum.Material.Metal)
	end
	local glow = Instance.new("PointLight")
	glow.Color = LIGHTNING
	glow.Range = 40
	glow.Brightness = 3
	glow.Parent = bolt
	-- the chain hub on the tower roof, round Jupiter's feet: the long chains haul the mountain up by it
	local hubTop: Vector3? = nil
	if rig then
		local top = on(0, 26, 65.4).Position + Vector3.new(0, 1.6, 0)
		local hubCf = CFrame.new(top) * rig.hubRest.Rotation
		for _, piece in ipairs(rig.hubPieces) do
			local c = piece:Clone()
			for _, d in ipairs(c:GetChildren()) do
				d:Destroy()
			end
			c.Transparency = 0
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.CFrame = hubCf * rig.hubRest:ToObjectSpace(piece.CFrame)
			c.Parent = deco
		end
		hubTop = top
	end
	-- side towers with gold domes, and two round shrines (tholoi) at the front corners of the citadel
	for _, side in ipairs({ -1, 1 }) do
		block("SideTower", Vector3.new(7, 20, 7), on(side * 19, 22, 16), BRICK, false)
		block("SideTowerCap", Vector3.new(8.4, 1.2, 8.4), on(side * 19, 22, 26.6), MARBLE_DARK, false)
		part(deco, "SideDome", Vector3.new(6, 6, 6) * CS, on(side * 19, 22, 28), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		local tholos = on(side * 25, 3, 0)
		local floor = cylinder(deco, "TholosFloor", 5 * CS, 1 * CS, (tholos * CFrame.new(Vector3.new(0, 0.5, 0) * CS)).Position, MARBLE_DARK, Enum.Material.Marble)
		solid(floor)
		for c = 0, 7 do
			local a = c / 8 * 2 * math.pi
			column(deco, (tholos * CFrame.new(Vector3.new(math.cos(a) * 4, 1, math.sin(a) * 4) * CS)).Position, 8 * CS, 0.5 * CS, true, false)
		end
		cylinder(deco, "TholosRoof", 5.2 * CS, 1 * CS, (tholos * CFrame.new(Vector3.new(0, 9.5, 0) * CS)).Position, MARBLE, Enum.Material.Marble)
		part(deco, "TholosDome", Vector3.new(8, 4, 8) * CS, tholos * CFrame.new(Vector3.new(0, 10.5, 0) * CS), BRONZE, Enum.Material.Metal, Enum.PartType.Ball)
	end

	-- start spots for the balls: rows on the front half of the plaza, nearest the gate first
	local spots: { Vector3 } = {}
	for _, d in ipairs({ 0.75 * PLATEAU_R, 0.59 * PLATEAU_R, 0.43 * PLATEAU_R, 0.27 * PLATEAU_R, 0.11 * PLATEAU_R }) do
		local reach = math.sqrt(math.max(0, (PLATEAU_R - 3) ^ 2 - d * d)) - 3
		local n = math.floor(reach * 2 / 6.5) + 1
		for c = 0, n - 1 do
			local x = -((n - 1) * 6.5) / 2 + c * 6.5
			table.insert(spots, gateDir * d + gateSide * x + Vector3.new(0, Y_TOP + BALL_SIZE / 2 + 0.3, 0))
		end
	end

	-- an apron where the road leaves the gate (so balls coming out of the gate have floor under them)
	do
		local p2 = points[2]
		local tangent = horizontal(points[3] - p2).Unit
		local out = horizontal(p2).Unit
		local cf = CFrame.lookAt(p2 - Vector3.new(0, TRACK_T / 2, 0), p2 - Vector3.new(0, TRACK_T / 2, 0) + tangent)
		local apron = part(model, "Apron", Vector3.new(path.widths[2] + 2, TRACK_T, path.widths[2] + 4), cf, MARBLE, Enum.Material.Marble)
		solid(apron)
		local back = p2 - tangent * (path.widths[2] / 2 + 2.5) + Vector3.new(0, RAIL_H / 2, 0)
		local backRail = part(model, "Rail", Vector3.new(path.widths[2] + 2, RAIL_H, 1), CFrame.lookAt(back, back + tangent), MARBLE_DARK, Enum.Material.Marble)
		solid(backRail)
		local side = p2 + out * (path.widths[2] / 2 + 1.5) - tangent * 2 + Vector3.new(0, RAIL_H / 2, 0)
		local sideRail = part(model, "Rail", Vector3.new(1, RAIL_H, path.widths[2] + 2), CFrame.lookAt(side, side + tangent), MARBLE_DARK, Enum.Material.Marble)
		solid(sideRail)
	end

	-- ===== the road =====
	local templeStart, templeEnd = math.huge, 0
	local lastPier: Vector3? = nil -- the arcade's previous pier foot (to span an arch from it)
	local jumps = jumpRanges(path)
	for i = 2, #points - 1 do
		local a, b = points[i], points[i + 1]
		local kind = path.kinds[i]
		local width = (path.widths[i] + path.widths[i + 1]) / 2
		local f = (b - a)
		local len = f.Magnitude
		local fu = f.Unit
		local mid = (a + b) / 2
		local onSpiral = i < path.helixEnd
		local out = horizontal(mid)
		out = if out.Magnitude > 0.01 then out.Unit else Vector3.xAxis
		local side = (out - fu * fu:Dot(out))
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
		local up0 = fu:Cross(side)
		if up0.Y < 0 then
			up0 = -up0
		end
		local flat = kind == "stairs" or kind == "temple"
		local bank = if onSpiral and not flat then BANK else 0
		local up = (up0 * math.cos(bank) - side * math.sin(bank)).Unit
		local center = mid - up * (TRACK_T / 2)
		local cf = CFrame.lookAt(center, center + fu, up)
		local floorLen = len + 1.6
		local edgeCf, edgeLen = cf, floorLen -- rails, walls and the rock follow the slope, even on the stairs
		if kind == "stairs" then
			-- a level step at this sample's height: the next one is lower, so the road comes down in steps
			local h = horizontal(f)
			local stepCenter = Vector3.new(mid.X, a.Y - TRACK_T / 2, mid.Z)
			cf = CFrame.lookAt(stepCenter, stepCenter + h.Unit, Vector3.yAxis)
			up = Vector3.yAxis
			center = stepCenter
			floorLen = h.Magnitude + 0.4
		end
		local shade = if kind == "stairs"
			then (if i % 2 == 0 then MARBLE else MARBLE_SHADE)
			elseif math.floor(i / 6) % 2 == 0 then MARBLE
			else MARBLE_DARK
		local inHole = false
		local rampJump: Jump? = nil
		for _, jp in ipairs(jumps) do
			if i >= jp.hole0 and i <= jp.hole1 then
				inHole = true
			end
			if i == jp.ramp0 then
				rampJump = jp
			end
		end
		if not inHole then
			local floor = part(model, "Track", Vector3.new(width, TRACK_T, floorLen), cf, shade, Enum.Material.Marble)
			solid(floor)
		end
		if kind == "stairs" then
			part(deco, "StepNosing", Vector3.new(width - 0.2, 0.3, 0.4), cf * CFrame.new(0, TRACK_T / 2 + 0.05, -floorLen / 2 + 0.3), GOLD, Enum.Material.Metal)
		end
		-- the rock under the road, so it reads as a ledge cut into the mountain (on the stairs it runs under the
		-- lowest edge of each step, so no step hangs over it)
		if kind ~= "finish" and not inHole then
			local rockCf = edgeCf * CFrame.new(0, -TRACK_T / 2 - 2.5 - (if kind == "stairs" then 1.5 else 0), 0)
			local under = part(deco, "Ledge", Vector3.new(width - 1, 5, edgeLen), rockCf, ROCK_LOW:Lerp(ROCK_BLUE, (i % 7) / 10), Enum.Material.Rock)
			under.CastShadow = true
		end

		local right = edgeCf.RightVector
		local outSign = if right:Dot(side) > 0 then 1 else -1
		local railH = if kind == "stairs" then RAIL_H + 2 else RAIL_H
		local edgeUp = edgeCf.UpVector
		local edgeCenter = edgeCf.Position
		local railUp = edgeUp * (railH / 2 - TRACK_T / 2 - (if kind == "stairs" then 1 else 0))
		local gap = math.floor(i / CHECKPOINT_EVERY)
		local inGap = i % CHECKPOINT_EVERY
		-- outer rail, all the way down: a marble balustrade with a gold coping
		do
			local pos = edgeCenter + right * outSign * (width / 2 + 0.5) + railUp
			local rail = part(model, "Rail", Vector3.new(1, railH, edgeLen), CFrame.lookAt(pos, pos + edgeCf.LookVector, edgeUp), MARBLE_DARK, Enum.Material.Marble)
			solid(rail)
			part(deco, "Coping", Vector3.new(1.4, 0.4, edgeLen), CFrame.lookAt(pos + edgeUp * (railH / 2 + 0.2), pos + edgeUp * (railH / 2 + 0.2) + edgeCf.LookVector, edgeUp), GOLD, Enum.Material.Metal)
		end
		-- invisible walls above both rails, so a hopping ball can't leave the road on either side
		for _, sd in ipairs({ 1, -1 }) do
			local wpos = edgeCenter + right * outSign * sd * (width / 2 + 0.5) + edgeUp * (WALL_H / 2 - TRACK_T / 2)
			if sd == 1 or horizontal(wpos).Magnitude > PLATEAU_R + 2 then
				local wall = part(model, "InvisibleWall", Vector3.new(1, WALL_H, edgeLen), CFrame.lookAt(wpos, wpos + edgeCf.LookVector, edgeUp), MARBLE, Enum.Material.SmoothPlastic)
				wall.Transparency = 1
				wall.CastShadow = false
				wall.CanCollide = true
			end
		end
		-- the ramp before the leap: it rises 2 studs to a gold lip at the edge of the hole
		if rampJump then
			local p1 = points[rampJump.hole0] + edgeUp * 2
			local dir = (p1 - a).Unit
			local upv = (-dir):Cross(right).Unit
			local rcf = CFrame.fromMatrix((a + p1) / 2 - upv * 0.5, right, upv)
			local rampLen = (p1 - a).Magnitude
			solid(part(model, "JumpRamp", Vector3.new(width, 1, rampLen), rcf, MARBLE, Enum.Material.Marble))
			part(deco, "JumpLip", Vector3.new(width, 0.3, 1), rcf * CFrame.new(0, 0.55, -rampLen / 2 + 0.5), GOLD, Enum.Material.Metal)
			for k = 1, 3 do
				part(deco, "JumpStripe", Vector3.new(width, 0.1, 0.6), rcf * CFrame.new(0, 0.52, rampLen / 2 - k * 2), CRIMSON, Enum.Material.SmoothPlastic)
			end
		end
		-- inner rail (against the mountain), and both sides on the final straight; in the temple, its wall
		local innerPos = edgeCenter - right * outSign * (width / 2 + 0.5) + railUp
		if horizontal(innerPos).Magnitude > PLATEAU_R + 2 then
			if kind == "temple" then
				local wallH = 16
				local wpos = center - right * outSign * (width / 2 + 0.5) + up * (wallH / 2 - TRACK_T / 2)
				local wall = part(model, "TempleWall", Vector3.new(1, wallH, floorLen), CFrame.lookAt(wpos, wpos + cf.LookVector, up), BRICK, Enum.Material.Brick)
				solid(wall)
			else
				local inner = part(model, "Rail", Vector3.new(1, railH, edgeLen), CFrame.lookAt(innerPos, innerPos + edgeCf.LookVector, edgeUp), MARBLE_SHADE, Enum.Material.Marble)
				solid(inner)
			end
		end

		-- the arcade (Roman round arches) along the outer rail, joined by a beam on top
		if kind == "colonnade" then
			-- the piers stand on a base strip and carry the arches and a beam, both a little wider than the piers,
			-- so nothing sticks out past them
			local edge = center + right * outSign * (width / 2 + 0.5)
			local strip = edge + up * (TRACK_T / 2 + 0.45)
			part(deco, "Stylobate", Vector3.new(3.2, 0.9, floorLen), CFrame.lookAt(strip, strip + cf.LookVector, up), MARBLE_DARK, Enum.Material.Marble)
			local beam = edge + up * (TRACK_T / 2 + 15.6)
			part(deco, "Beam", Vector3.new(3.4, 1.4, floorLen), CFrame.lookAt(beam, beam + cf.LookVector, up), MARBLE, Enum.Material.Marble)
			if i % 3 == 0 then
				local foot = edge + up * (TRACK_T / 2 + 0.9)
				local pcf = CFrame.lookAt(foot, foot + cf.LookVector, up)
				part(deco, "Pier", Vector3.new(1.9, 14, 1.9), pcf * CFrame.new(0, 7, 0), MARBLE, Enum.Material.Marble)
				if lastPier then
					local dir = foot - lastPier
					local dist = dir.Magnitude
					if dist < 20 then
						local across = dir.Unit
						local upO = (up - across * up:Dot(across)).Unit
						local span = dist - 1.9
						local thick = 1
						local springY = 14 - span / 2 - thick
						if springY > 3 then
							local acf = CFrame.fromMatrix((foot + lastPier) / 2, across, upO)
							arch(deco, acf, span, springY, thick, 1.7, MARBLE_DARK, Enum.Material.Marble, 14)
							for _, sd in ipairs({ -1, 1 }) do
								part(deco, "Impost", Vector3.new(0.5, 0.5, 2.2), acf * CFrame.new(sd * (span / 2 + 0.25), springY - 0.25, 0), MARBLE, Enum.Material.Marble)
							end
						end
					end
				end
				lastPier = foot
				-- a crimson SPQR banner on every other pier, facing the road
				if i % 6 == 0 then
					local bpos = foot + up * 9 - right * outSign * 1.05
					banner(deco, CFrame.lookAt(bpos, bpos - right * outSign, up), 2.2, 4)
				end
			end
		end
		-- the temple run: a roof overhead, columns along the outside, and columns standing in the road
		if kind == "temple" then
			templeStart = math.min(templeStart, i)
			templeEnd = math.max(templeEnd, i)
			local roofCf = cf * CFrame.new(0, 16.5, 0)
			part(deco, "TempleRoof", Vector3.new(width + 3, 1.4, floorLen), roofCf, MARBLE, Enum.Material.Marble)
			part(deco, "TempleTiles", Vector3.new(width + 4, 0.8, floorLen), roofCf * CFrame.new(0, 1.1, 0), ROOF, Enum.Material.Slate)
			part(deco, "TempleFrieze", Vector3.new(0.3, 1, floorLen), roofCf * CFrame.new(outSign * (width / 2 + 1.6), -0.9, 0), GOLD, Enum.Material.Metal)
			if i % 2 == 0 then
				column(deco, (cf * CFrame.new(outSign * (width / 2 + 0.5), TRACK_T / 2, 0)).Position, 15.8, 1, false, false)
			end
			-- in the road every 20 studs: two legion standards near the edges, then an emperor's statue in the
			-- middle, with room to pass
			if i % 5 == 0 then
				local pair = (i // 5) % 2 == 0
				local offsets = if pair then { -width * 0.24, width * 0.24 } else { 0 }
				for _, o in ipairs(offsets) do
					local foot = (cf * CFrame.new(o, TRACK_T / 2, 0)).Position
					if pair then
						legionStandard(model, deco, foot, -cf.LookVector)
					else
						emperorStatue(model, deco, foot, -cf.LookVector, (i // 5) % 4 == 3)
					end
				end
			end
		end

		-- obstacles, midway between checkpoints
		if onSpiral and inGap == 7 then
			local wantColumn = kind == "columns" or kind == "theatre" or (kind == "gaps" and gap % 2 == 1) or (kind == "mixed" and gap % 2 == 0)
			local wantBar = kind == "lightning" or (kind == "mixed" and gap % 2 == 1)
			if wantColumn then
				-- a road block across half the road (alternating inside and outside): a shield wall, a supply cart,
				-- a row of amphorae or a stake barricade, taking turns
				local towardOut = if gap % 2 == 0 then 1 else -1
				local blockLen = width / 2 + 1
				local foot = a + right * outSign * towardOut * (width / 2 - blockLen / 2 + 0.5)
				local back = (fu - up * fu:Dot(up)).Unit -- downhill, along the road
				local bcf = CFrame.fromMatrix(foot, up:Cross(back).Unit, up, back) -- LookVector faces the oncoming balls
				local which = (gap // 2) % 4
				if which == 0 then
					shieldWall(model, deco, bcf, blockLen)
				elseif which == 1 then
					supplyCart(model, deco, bcf, blockLen)
				elseif which == 2 then
					amphoraRow(model, deco, bcf, blockLen)
				else
					barricade(model, deco, bcf, blockLen)
				end
			elseif wantBar then
				-- a blade of fire: a glowing blade wrapped in flames, spinning across the whole road around a post
				local barCenter = a + Vector3.new(0, 2.4, 0)
				local bar = part(model, "FireBlade", Vector3.new(width - 1.5, 2, 0.6), CFrame.new(barCenter), FIRE, Enum.Material.Neon)
				solid(bar)
				local post = cylinder(model, "FireBladePost", 0.7, 3, a + Vector3.new(0, 1.2, 0), Color3.fromRGB(60, 50, 46), Enum.Material.Metal)
				solid(post)
				local flames = Instance.new("ParticleEmitter")
				flames.Texture = "rbxasset://textures/particles/fire_main.dds"
				flames.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90), Color3.fromRGB(230, 60, 10))
				flames.LightEmission = 0.8
				flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.6), NumberSequenceKeypoint.new(1, 0.4) })
				flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
				flames.Lifetime = NumberRange.new(0.4, 0.8)
				flames.Rate = 140
				flames.Speed = NumberRange.new(2, 5)
				flames.EmissionDirection = Enum.NormalId.Top
				flames.SpreadAngle = Vector2.new(20, 20)
				flames.Rotation = NumberRange.new(0, 360)
				flames.LockedToPart = false
				flames.Parent = bar
				local light = Instance.new("PointLight")
				light.Color = FIRE
				light.Range = 18
				light.Brightness = 2.5
				light.Parent = bar
				table.insert(bars, { part = bar, post = post, center = barCenter, phase = gap * 1.3 })
			end
		end
	end

	-- gables at both ends of the temple run
	for _, idx in ipairs({ templeStart, templeEnd }) do
		if idx <= #points - 1 and idx > 1 then
			local a = points[idx]
			local fu = horizontal(points[idx + 1] - a).Unit
			local width = path.widths[idx]
			-- the entablature across the end (architrave, gold frieze, cornice), resting on the roof's edge, with the
			-- pediment on top of it, so the front reads as one piece from the columns up
			local ecf = CFrame.lookAt(a, a + fu)
			part(deco, "Architrave", Vector3.new(width + 3, 2, 1.6), ecf * CFrame.new(0, 14.6, 0), MARBLE, Enum.Material.Marble)
			part(deco, "EndFrieze", Vector3.new(width + 3.1, 0.9, 1.7), ecf * CFrame.new(0, 16.05, 0), GOLD, Enum.Material.Metal)
			part(deco, "Cornice", Vector3.new(width + 5, 1, 2.4), ecf * CFrame.new(0, 17.0, 0), MARBLE_DARK, Enum.Material.Marble)
			for _, s in ipairs({ -1, 1 }) do
				column(deco, (ecf * CFrame.new(s * (width / 2 + 0.5), 0, 0)).Position, 13.6, 1.1, false, false)
			end
			local gcf = ecf * CFrame.new(0, 17.5, 0)
			for _, s in ipairs({ -1, 1 }) do
				local wedge = Instance.new("WedgePart")
				wedge.Name = "TempleGable"
				wedge.Anchored = true
				wedge.CanCollide = false
				wedge.CanTouch = false
				wedge.CanQuery = false
				wedge.Size = Vector3.new(1, 6, width / 2 + 2)
				wedge.CFrame = gcf * CFrame.new(s * (width / 4 + 1), 3, 0) * CFrame.Angles(0, s * -math.pi / 2, 0)
				wedge.Color = MARBLE
				wedge.Material = Enum.Material.Marble
				wedge.Parent = deco
			end
			part(deco, "GableAcroterion", Vector3.new(1.4, 2, 1.4), gcf * CFrame.new(0, 7, 0), GOLD, Enum.Material.Metal)
		end
	end

	-- ===== the base temple gateway, the bridge over the clouds and the triumphal arch at the finish =====
	do
		local a = points[path.helixEnd]
		local fu = horizontal(points[path.helixEnd + 1] - a).Unit
		local right = fu:Cross(Vector3.yAxis).Unit
		local gcf = CFrame.fromMatrix(a, right, Vector3.yAxis, -fu) -- LookVector = along the road
		for row = 0, 2 do
			for _, s in ipairs({ -1, 1 }) do
				column(deco, (gcf * CFrame.new(s * (TRACK_W / 2 + 1.8), 0, -row * 6)).Position, 18, 1.3, false, row == 1)
			end
		end
		part(deco, "GateRoof", Vector3.new(TRACK_W + 8, 1.8, 16), gcf * CFrame.new(0, 18.9, -6), MARBLE, Enum.Material.Marble)
		part(deco, "GateFrieze", Vector3.new(TRACK_W + 8.2, 0.7, 0.3), gcf * CFrame.new(0, 18.3, 2.1), GOLD, Enum.Material.Metal)
		for _, s in ipairs({ -1, 1 }) do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "GateGable"
			wedge.Anchored = true
			wedge.CanCollide = false
			wedge.CanTouch = false
			wedge.CanQuery = false
			wedge.Size = Vector3.new(16, 7, TRACK_W / 2 + 4)
			wedge.CFrame = gcf * CFrame.new(s * (TRACK_W / 4 + 2), 23.3, -6) * CFrame.Angles(0, s * -math.pi / 2, 0)
			wedge.Color = ROOF
			wedge.Material = Enum.Material.Slate
			wedge.Parent = deco
		end
		-- piers under the bridge over the pit
		for k = 1, 8 do
			local i = path.helixEnd + k * 3
			if i <= #points and horizontal(points[i]).Magnitude < FALL_OUTER - 3 then
				local p = points[i]
				part(deco, "BridgePier", Vector3.new(TRACK_W - 6, 44, 5), CFrame.lookAt(p - Vector3.new(0, 23.5, 0), p - Vector3.new(0, 23.5, 0) + fu), MARBLE_SHADE, Enum.Material.Marble)
			end
		end
	end
	do
		local last = points[#points]
		local prev = points[#points - 1]
		local fu = horizontal(last - prev).Unit
		local right = fu:Cross(Vector3.yAxis).Unit
		-- past the finish line the road runs on into the exit: the triumphal arch stands against the arena wall
		-- with a dark gateway in it, and the balls roll in under the arch and stop at the gate
		local runLen = 4
		local runCf = CFrame.fromMatrix(last + fu * (runLen / 2) - Vector3.new(0, TRACK_T / 2, 0), right, Vector3.yAxis, -fu)
		local runFloor = part(model, "ExitRoad", Vector3.new(TRACK_W, TRACK_T, runLen + 1), runCf, MARBLE, Enum.Material.Marble)
		solid(runFloor)
		for _, s in ipairs({ -1, 1 }) do
			local railCf = runCf * CFrame.new(s * (TRACK_W / 2 + 0.5), RAIL_H / 2, 0)
			local rail = part(model, "Rail", Vector3.new(1, RAIL_H, runLen + 1), railCf, MARBLE_DARK, Enum.Material.Marble)
			solid(rail)
			part(deco, "Coping", Vector3.new(1.4, 0.4, runLen + 1), railCf * CFrame.new(0, RAIL_H / 2 + 0.2, 0), GOLD, Enum.Material.Metal)
		end
		local acf = CFrame.fromMatrix(last + fu * (runLen + 0.5), right, Vector3.yAxis, -fu)
		part(deco, "GateLintel", Vector3.new(TRACK_W + 2, 1, 1.4), acf * CFrame.new(0, ARCH_H + 0.2, -3.2), GOLD, Enum.Material.Metal)
		-- the tunnel: through the arch the road runs into a dark tunnel on the sand strip. Inside it is black, and
		-- see-through black veils get darker and darker until the last is solid, so a ball rolling in fades out of
		-- sight. Outside it is clad in stone, so from the arena it reads as part of the arch, not a black box, and
		-- nothing of it casts a shadow. The veils can't be touched: finished balls glide through them (see the race).
		local BLACK = Color3.fromRGB(6, 5, 5)
		local ex = exitGeometry(path)
		local tunnelW, tunnelH = ex.width, ex.height
		local startDist, endDist = ex.startDist, ex.endDist
		local len = endDist - startDist
		local mid = last + fu * ((startDist + endDist) / 2)
		local tcf = CFrame.fromMatrix(mid, right, Vector3.yAxis, -fu) -- LookVector = into the tunnel
		local function noShadow(p: BasePart): BasePart
			p.CastShadow = false
			return p
		end
		local fl = part(model, "TunnelFloor", Vector3.new(tunnelW, TRACK_T, len + 0.6), tcf * CFrame.new(0, -TRACK_T / 2, 0), Color3.fromRGB(26, 22, 20), Enum.Material.Slate)
		solid(noShadow(fl))
		for _, sd in ipairs({ -1, 1 }) do
			-- black inside, stone outside
			local wall = part(model, "TunnelWall", Vector3.new(1.4, tunnelH, len + 0.6), tcf * CFrame.new(sd * (tunnelW / 2 + 0.7), tunnelH / 2 - TRACK_T, 0), BLACK, Enum.Material.SmoothPlastic)
			solid(noShadow(wall))
			noShadow(part(deco, "TunnelShell", Vector3.new(2, tunnelH + 3.2, len + 1), tcf * CFrame.new(sd * (tunnelW / 2 + 2.4), tunnelH / 2 - TRACK_T + 0.6, 0), MARBLE_SHADE, Enum.Material.Marble))
			noShadow(part(deco, "TunnelShellBase", Vector3.new(2.6, 1.2, len + 1.2), tcf * CFrame.new(sd * (tunnelW / 2 + 2.4), -TRACK_T + 0.1, 0), MARBLE_DARK, Enum.Material.Marble))
		end
		noShadow(part(deco, "TunnelRoof", Vector3.new(tunnelW + 2.8, 1.4, len + 0.6), tcf * CFrame.new(0, tunnelH - TRACK_T + 0.7, 0), BLACK, Enum.Material.SmoothPlastic))
		noShadow(part(deco, "TunnelShellRoof", Vector3.new(tunnelW + 7, 1.6, len + 1.4), tcf * CFrame.new(0, tunnelH - TRACK_T + 2.2, 0), MARBLE_SHADE, Enum.Material.Marble))
		noShadow(part(deco, "TunnelShellCoping", Vector3.new(tunnelW + 7.6, 0.6, len + 1.8), tcf * CFrame.new(0, tunnelH - TRACK_T + 3.3, 0), GOLD, Enum.Material.Metal))
		-- the veils: from nearly clear at the mouth to solid black (the last one hides the finished balls behind it)
		local veilCount = math.max(4, math.floor((ex.hideDist - startDist - 1) / 2))
		for k = 1, veilCount do
			local d = startDist + 1 + (k - 1) * (ex.hideDist - startDist - 1) / (veilCount - 1)
			local t = (k - 1) / (veilCount - 1)
			local vp = last + fu * d + Vector3.new(0, tunnelH / 2 - TRACK_T, 0)
			local veil = part(deco, "TunnelDark", Vector3.new(tunnelW, tunnelH, 0.2), CFrame.lookAt(vp, vp + fu), BLACK, Enum.Material.SmoothPlastic)
			veil.Transparency = if k == veilCount then 0 else 0.85 * (1 - t) ^ 1.4
			veil.CastShadow = false
		end
		local endP = last + fu * endDist
		local endWall = part(model, "TunnelEnd", Vector3.new(tunnelW + 2.8, tunnelH + 1.4, 2), CFrame.lookAt(endP + Vector3.new(0, tunnelH / 2 - TRACK_T, 0), endP + Vector3.new(0, tunnelH / 2 - TRACK_T, 0) + fu), BLACK, Enum.Material.SmoothPlastic)
		solid(noShadow(endWall))
		local capP = endP + fu * 1.6 + Vector3.new(0, tunnelH / 2 - TRACK_T + 0.6, 0)
		noShadow(part(deco, "TunnelShellEnd", Vector3.new(tunnelW + 7, tunnelH + 3.2, 1.2), CFrame.lookAt(capP, capP + fu), MARBLE_SHADE, Enum.Material.Marble))
		for _, s in ipairs({ -1, 1 }) do
			local pier = part(deco, "ArchPier", Vector3.new(6, ARCH_H + 2, 6), acf * CFrame.new(s * (TRACK_W / 2 + 3.5), ARCH_H / 2 + 1, 0), MARBLE, Enum.Material.Marble)
			solid(pier)
			column(deco, (acf * CFrame.new(s * (TRACK_W / 2 + 3.5), 0, -3.8)).Position, ARCH_H - 1, 0.9, false, true)
		end
		arch(deco, acf, TRACK_W + 1, ARCH_H - (TRACK_W + 1) / 2 - 1.6, 1.6, 6.4, MARBLE, Enum.Material.Marble, ARCH_H)
		local attic = part(deco, "ArchAttic", Vector3.new(TRACK_W + 14, 6, 7), acf * CFrame.new(0, ARCH_H + 5, 0), MARBLE, Enum.Material.Marble)
		local inscription = Instance.new("SurfaceGui")
		inscription.Name = "Inscription"
		inscription.Face = Enum.NormalId.Back -- the side the balls roll up to
		inscription.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		inscription.PixelsPerStud = 20
		inscription.LightInfluence = 1
		local words = Instance.new("TextLabel")
		words.BackgroundTransparency = 1
		words.Size = UDim2.fromScale(0.9, 0.6)
		words.Position = UDim2.fromScale(0.05, 0.2)
		words.Text = "SENATVS POPVLVSQVE ROMANVS"
		words.Font = Enum.Font.Fondamento
		words.TextScaled = true
		words.TextColor3 = Color3.fromRGB(120, 92, 40)
		words.Parent = inscription
		inscription.Parent = attic
		part(deco, "ArchFrieze", Vector3.new(TRACK_W + 14.2, 1, 7.2), acf * CFrame.new(0, ARCH_H + 2.5, 0), GOLD, Enum.Material.Metal)
		part(deco, "ArchBeam", Vector3.new(TRACK_W + 1, 2, 6.4), acf * CFrame.new(0, ARCH_H + 1, 0), MARBLE_DARK, Enum.Material.Marble)
		-- a gold chariot (quadriga) on top
		part(deco, "Quadriga", Vector3.new(5, 3, 4), acf * CFrame.new(0, ARCH_H + 9.5, 0), GOLD, Enum.Material.Metal)
		for h = -1.5, 1.5 do
			part(deco, "QuadrigaHorse", Vector3.new(1, 3.2, 4), acf * CFrame.new(h * 1.4, ARCH_H + 9.8, -4), GOLD, Enum.Material.Metal)
		end
		for k = 0, 7 do
			local x = -TRACK_W / 2 + (k + 0.5) * TRACK_W / 8
			local pos = last + right * x + Vector3.new(0, 0.05, 0)
			part(model, "FinishLine", Vector3.new(TRACK_W / 8, 0.1, 2), CFrame.lookAt(pos, pos + fu), if k % 2 == 0 then Color3.new(1, 1, 1) else Color3.new(0.1, 0.1, 0.1), Enum.Material.SmoothPlastic)
		end
	end

	-- ===== clouds and mist (scenery: nothing hits it) =====
	-- puffy clouds: each one a cluster of white balls laid along a curve, so the clouds wrap round the mountain
	local function cloud(center: Vector3, along: Vector3, length: number, size: number)
		local n = math.max(3, math.floor(length / (size * 0.55)))
		local out = horizontal(center).Unit
		for k = 1, n do
			local t = (k - 0.5) / n - 0.5
			local s0 = size * (1 - math.abs(t) * 0.9) * rng:NextNumber(0.8, 1.15) -- biggest in the middle
			local pos = center + along * (t * length) + out * rng:NextNumber(-2, 2) + Vector3.new(0, rng:NextNumber(-1, 1) * s0 * 0.12, 0)
			local look = CFrame.lookAt(pos, pos + along)
			local c = part(deco, "Cloud", Vector3.new(s0 * 0.9, s0 * 0.55, s0 * 1.2), look, CLOUD:Lerp(CLOUD_SHADE, math.clamp(-pos.Y / 60, 0, 0.5)), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
			c.Transparency = rng:NextNumber(0.05, 0.18)
			c.CastShadow = false
			-- a flatter, greyer base under the bigger puffs
			if s0 > size * 0.75 then
				local b0 = part(deco, "CloudBase", Vector3.new(s0 * 1.1, s0 * 0.3, s0 * 1.4), look - Vector3.new(0, s0 * 0.18, 0), CLOUD_SHADE, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
				b0.Transparency = 0.2
				b0.CastShadow = false
			end
		end
	end
	-- a cloud on an arc round the mountain at height y, as close to the rock as the road allows
	local function arcCloud(angle: number, y: number, spanDeg: number, size: number, minR: number?, maxR: number?)
		local base = innerRadiusAt(path, math.min(y, Y_TOP - 2))
		for push = 6, 70, 4 do
			local r = math.max(base + push, minR or 0)
			if maxR and r > maxR then
				return
			end
			local center = Vector3.new(math.cos(angle) * r, y, math.sin(angle) * r)
			local along = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			local length = r * math.rad(spanDeg)
			local ok = clearOfRoad(center, size * 0.6)
				and clearOfRoad(center + along * (length / 2), size * 0.6)
				and clearOfRoad(center - along * (length / 2), size * 0.6)
			if ok then
				cloud(center, along, length, size)
				return
			end
		end
	end
	-- the sea of cloud round the foot of the mountain, all the way round
	for i = 1, 30 do
		local a = i / 30 * 2 * math.pi + rng:NextNumber(-0.04, 0.04)
		arcCloud(a, rng:NextNumber(-20, -8), 16, rng:NextNumber(20, 28), 150, FALL_OUTER - 14)
	end
	for i = 1, 24 do
		local a = (i + 0.5) / 24 * 2 * math.pi
		arcCloud(a, rng:NextNumber(-4, 6), 12, rng:NextNumber(14, 20), nil, FALL_OUTER - 12)
	end
	-- bands of cloud wrapping part of the way round the mountain higher up, and a ring round the peak
	for _, band in ipairs({ { 40, 4, 34 }, { 85, 4, 30 }, { 125, 5, 28 }, { Y_TOP - 25, 6, 26 }, { Y_TOP + 5, 5, 22 } }) do
		local y, count, spanDeg = band[1], band[2], band[3]
		local offset = rng:NextNumber(0, 2 * math.pi)
		for k = 1, count do
			local a = offset + k / count * 2 * math.pi
			arcCloud(a, y + rng:NextNumber(-5, 5), spanDeg, rng:NextNumber(14, 22), nil, FALL_OUTER - 10)
		end
	end
	-- rolling mist: big soft particles round the foot of the mountain (thickest at the bottom) and round the peak
	local function mist(pos: Vector3, size: number, rate: number)
		local holder = part(deco, "Mist", Vector3.new(30, 2, 30), CFrame.new(pos), CLOUD, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CastShadow = false
		local e = Instance.new("ParticleEmitter")
		e.Name = "Mist"
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(240, 244, 250))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.6), NumberSequenceKeypoint.new(1, size) })
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Lifetime = NumberRange.new(7, 11)
		e.Speed = NumberRange.new(1, 3)
		e.SpreadAngle = Vector2.new(180, 20)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-8, 8)
		e.Rate = rate
		e.Parent = holder
	end
	for i = 1, 24 do
		local a = i / 24 * 2 * math.pi
		mist(Vector3.new(math.cos(a) * 170, -28, math.sin(a) * 170), 34, 1.2)
		mist(Vector3.new(math.cos(a + 0.13) * 140, -18, math.sin(a + 0.13) * 140), 26, 0.8)
	end
	for i = 1, 10 do
		local a = i / 10 * 2 * math.pi
		local r = innerRadiusAt(path, Y_TOP - 20) + 25
		mist(Vector3.new(math.cos(a) * r, Y_TOP - 20, math.sin(a) * r), 30, 0.6)
	end

	-- sink it all under the lava first, then weld everything (except the spinning bars) to one anchored root,
	-- so moving the root moves the whole mountain and only one position goes over the network each frame.
	-- (Everything must be in place before the welds are made, or other computers see the welds offset.)
	local root = part(model, "MountainRoot", Vector3.one, CFrame.new(), MARBLE, Enum.Material.SmoothPlastic)
	root.Transparency = 1
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame - Vector3.new(0, RISE_DEPTH, 0)
		end
	end
	local isBar: { [BasePart]: boolean } = {}
	for _, bar in ipairs(bars) do
		isBar[bar.part] = true
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root and not isBar[d] then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = d
			weld.Parent = d
			d.Anchored = false
		end
	end
	local m: Mountain = {
		model = model,
		root = root,
		bars = bars,
		gate = gate,
		spots = spots,
		hubTop = hubTop,
	}
	return m
end

-- moves the whole mountain: 0 = hidden under the lava, 1 = risen
local function placeMountain(m: Mountain, amount: number)
	local drop = Vector3.new(0, RISE_DEPTH * (1 - amount), 0)
	m.root.CFrame = CFrame.new() - drop
	for _, bar in ipairs(m.bars) do
		bar.part.CFrame = CFrame.new(bar.center - drop)
	end
end

local function moveMountain(m: Mountain, up: boolean, seconds: number, onStep: (() -> ())?)
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		local t = i / steps
		local eased = t * t * (3 - 2 * t)
		placeMountain(m, if up then eased else 1 - eased)
		if onStep then
			onStep() -- in the same step, so the chains never lag behind the mountain
		end
		task.wait(1 / 30)
	end
end

-- ===== players =====
local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function setupCollisionGroups()
	for _, name in ipairs({ BALL_GROUP, RIDER_GROUP }) do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	for _, group in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
		PhysicsService:CollisionGroupSetCollidable(RIDER_GROUP, group.name, false)
	end
end

type Saved = { group: string, massless: boolean, canTouch: boolean }
type Racer = {
	player: Player,
	character: Model,
	ball: Part,
	value: ObjectValue,
	riderAttachment: Attachment,
	saved: { [BasePart]: Saved },
	scale: number,
	platformStand: boolean,
	prog: number,
	checkpoint: number,
	offSince: number?,
	holdUntil: number,
	finishedAt: number?,
	place: number?,
	gone: boolean,
}

-- shrinks a player into a glass ball at a spot (the ball starts anchored)
local function makeRacer(player: Player, spot: Vector3, color: Color3, parent: Instance): Racer?
	local character = player.Character
	local root = getRoot(player)
	local humanoid = getHumanoid(player)
	if not (character and root and humanoid and humanoid.Health > 0) then
		return nil
	end
	local ball = Instance.new("Part")
	ball.Name = "Ball_" .. player.UserId
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * BALL_SIZE
	ball.Material = Enum.Material.Glass
	ball.Color = color
	ball.Transparency = 0.45
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CustomPhysicalProperties = PhysicalProperties.new(1, 0.7, 0.25, 1, 1)
	ball.CollisionGroup = BALL_GROUP
	ball.Anchored = true
	ball.CFrame = CFrame.new(spot)
	ball.Parent = parent
	local center = Instance.new("Attachment")
	center.Name = "Center"
	center.Parent = ball

	local scale = character:GetScale()
	local platformStand = humanoid.PlatformStand
	humanoid.PlatformStand = true
	character:ScaleTo(scale * SHRINK)
	local saved: { [BasePart]: Saved } = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			saved[d] = { group = d.CollisionGroup, massless = d.Massless, canTouch = d.CanTouch }
			d.CollisionGroup = RIDER_GROUP
			d.Massless = true
			d.CanTouch = false
		end
	end
	character:PivotTo(CFrame.new(spot))
	root.AssemblyLinearVelocity = Vector3.zero

	local riderAttachment = Instance.new("Attachment")
	riderAttachment.Name = "OlympusRider"
	riderAttachment.Parent = root
	local follow = Instance.new("AlignPosition")
	follow.Name = "RiderFollow"
	follow.Attachment0 = riderAttachment
	follow.Attachment1 = center
	follow.RigidityEnabled = true
	follow.Parent = ball
	local upright = Instance.new("AlignOrientation")
	upright.Name = "RiderFacing" -- OlympusBallClient turns this to face the way the ball rolls
	upright.Mode = Enum.OrientationAlignmentMode.OneAttachment
	upright.Attachment0 = riderAttachment
	upright.RigidityEnabled = true
	upright.CFrame = CFrame.new()
	upright.Parent = ball

	local value = Instance.new("ObjectValue")
	value.Name = "OlympusBall" -- OlympusBallClient watches for this
	value.Value = ball
	value.Parent = TestBots.container(player)

	return {
		player = player,
		character = character,
		ball = ball,
		value = value,
		riderAttachment = riderAttachment,
		saved = saved,
		scale = scale,
		platformStand = platformStand,
		prog = 1,
		checkpoint = 1,
		offSince = nil,
		holdUntil = 0,
		finishedAt = nil,
		place = nil,
		gone = false,
	}
end

-- lets go of a ball: it rolls under its player's control
local function releaseBall(r: Racer)
	if r.gone or not r.ball.Parent then
		return
	end
	r.ball.Anchored = false
	if r.player.Parent then
		pcall(function()
			r.ball:SetNetworkOwner(r.player)
		end)
	end
end

-- takes a player out of their ball and back to normal size
local function unmakeRacer(r: Racer)
	r.gone = true
	pcall(function()
		r.value:Destroy()
	end)
	pcall(function()
		r.ball:Destroy()
	end)
	pcall(function()
		r.riderAttachment:Destroy()
	end)
	r.player:SetAttribute("OlympusPlace", nil)
	local character = r.character
	if character.Parent and r.player.Character == character then
		pcall(function()
			for p, s in pairs(r.saved) do
				if p.Parent then
					p.CollisionGroup = s.group
					p.Massless = s.massless
					p.CanTouch = s.canTouch
				end
			end
			character:ScaleTo(r.scale)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.PlatformStand = r.platformStand
			end
		end)
	end
end

-- ===== the round =====
function OlympusRoll.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas")
	local folder = Instance.new("Folder")
	folder.Name = "OlympusRoll"
	folder.Parent = arenas or workspace
	local ballsFolder = Instance.new("Folder")
	ballsFolder.Name = "Balls"
	ballsFolder.Parent = folder

	local winners: { Player } = {}
	local racers: { Racer } = {}
	local doors: { DoorInfo } = {}
	local mountain: Mountain? = nil
	local tiled: Floor? = nil
	local rig: Rig? = nil
	local rigFolder: Folder? = nil
	local hiddenRig: HiddenRig? = nil
	local longChains: Chains? = nil
	local chainHub: (() -> Vector3)? = nil -- where the long chains are pulled to right now
	local function syncChains()
		local c, get = longChains, chainHub
		if c and get then
			layChains(c, get())
		end
	end
	local barConnection: RBXScriptConnection? = nil
	local holdInBox = false

	local ok, err = pcall(function()
		setupCollisionGroups()
		local path = buildPath()
		local points = path.points
		local last = #points
		local exit = exitGeometry(path)
		local jumps = jumpRanges(path)
		-- a finished ball doesn't stop at the line: it glides on into the dark tunnel, through the veils, and parks
		-- behind the last (solid) one, out of sight
		local function glideIntoTunnel(r: Racer)
			local ball = r.ball
			ball.Anchored = true
			local offset = ball.Position - exit.last
			local along = offset:Dot(exit.fu)
			local side = exit.fu:Cross(Vector3.yAxis).Unit
			local room = exit.width / 2 - BALL_SIZE / 2 - 0.6
			local lateral = math.clamp(offset:Dot(side), -room, room)
			local target = exit.last + exit.fu * exit.parkDist + side * lateral + Vector3.new(0, BALL_SIZE / 2, 0)
			local seconds = math.clamp((exit.parkDist - along) / 8, 1.2, 3)
			TweenService:Create(
				ball,
				TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
				{ CFrame = CFrame.new(target) * ball.CFrame.Rotation }
			):Play()
		end

		-- everyone watches the opening from the Emperor's Box (anyone who wanders off is put back)
		local lobby = workspace:FindFirstChild("Lobby")
		local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
		local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
		if boxSpot then
			local seats: { [Player]: CFrame } = {}
			for _, player in ipairs(ctx.Players) do
				if ctx.IsAlive(player) then
					seats[player] = boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2))
					ctx.Teleport(player, seats[player])
				end
			end
			holdInBox = true
			local center = boxSpot.Position
			task.spawn(function()
				while holdInBox do
					for player, seat in pairs(seats) do
						local root = getRoot(player)
						if root and ctx.IsAlive(player) and (root.Position - center).Magnitude > BOX_LEASH then
							root.AssemblyLinearVelocity = Vector3.zero
							ctx.Teleport(player, seat)
						end
					end
					task.wait(0.2)
				end
			end)
		end

		-- the mountain is built now, hidden under the lava, while the countdown runs; the sand is swapped for
		-- tiles so its rings can fall
		rig = findRig()
		local m = buildMountain(path, rig)
		mountain = m
		m.model.Parent = folder
		local floorTiles = buildTiledFloor(folder)
		tiled = floorTiles
		for i = START_DELAY, 1, -1 do
			ctx.SetStatus("The gods are stirring under the arena... " .. i)
			task.wait(1)
		end

		-- 1. BOOM: the whole floor slides open from the middle out, sand pouring off its edge into the lava
		explode(Vector3.new(0, floorY + 2, 0), folder)
		setPitOpen(true)
		ctx.SetStatus("BOOM! The arena floor is opening!")
		local floorOpen = false
		task.spawn(function()
			floorTiles.open(FLOOR_OPEN_TIME)
			floorOpen = true
		end)
		task.wait(RIG_DELAY)

		-- 2. once the hole is big enough, the hanging scoreboard rides its chains down into the pit (the real rig is
		-- hidden and a copy moves) while the floor keeps sliding open
		local rigDone = true
		local rigNow = rig
		if rigNow and m.hubTop then
			local f = Instance.new("Folder")
			f.Name = "OlympusChains"
			f.Parent = workspace
			rigFolder = f
			local low = m.hubTop - Vector3.new(0, RISE_DEPTH, 0)
			local chains = buildLongChains(f, rigNow, low)
			longChains = chains
			local board = rigNow.template:Clone()
			board.Parent = f
			local start = board:GetPivot()
			-- the hub comes down on a slant, so it ends exactly where the hub on the sunken mountain's tower is
			-- and the chains carry on from there without a jump
			local from = rigNow.hubRest.Position
			local hubPos = from
			chainHub = function()
				return hubPos
			end
			syncChains()
			hiddenRig = hideRig(rigNow)
			rigDone = false
			task.spawn(function()
				local steps = math.floor(RIG_TIME * 30)
				for i = 1, steps do
					local t = i / steps
					hubPos = from:Lerp(low, t * t * (3 - 2 * t))
					board:PivotTo(start + (hubPos - from))
					syncChains()
					task.wait(1 / 30)
				end
				-- deep under the lava now: from here the chains pull on the hub on top of the mountain
				local top = m.hubTop :: Vector3
				chainHub = function()
					return top + m.root.Position
				end
				board:Destroy()
				syncChains()
				rigDone = true
			end)
		end
		while not floorOpen do
			task.wait(0.1)
		end
		while not rigDone do
			task.wait(0.1)
		end

		-- 3. the chains haul Mount Olympus up out of the lava
		ctx.SetStatus(if longChains then "The chains are hauling Mount Olympus out of the lava!" else "Mount Olympus is rising from the lava!")
		moveMountain(m, true, RISE_TIME, syncChains)

		-- 4. everyone is shrunk into a ball on the summit
		holdInBox = false
		local order = {}
		for _, player in ipairs(ctx.Players) do
			if ctx.IsAlive(player) then
				table.insert(order, player)
			end
		end
		for i, player in ipairs(order) do
			local spot = m.spots[((i - 1) % #m.spots) + 1]
			local color = BALL_COLORS[((i - 1) % #BALL_COLORS) + 1]
			local r = makeRacer(player, spot, color, ballsFolder)
			if r then
				table.insert(racers, r)
			end
		end
		if #racers == 0 then
			ctx.SetStatus("Nobody made it to the summit!")
			task.wait(2)
			return
		end
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Roll with your move keys, Space to hop! Race to the bottom!  " .. i)
			task.wait(1)
		end

		-- 5. GO: the gate opens and the balls are let go
		for _, g in ipairs(m.gate) do
			g:Destroy()
		end
		local raceStart = os.clock()
		for _, r in ipairs(racers) do
			releaseBall(r)
		end
		ctx.SetStatus("GO!")

		-- the blades of fire spin
		barConnection = RunService.Heartbeat:Connect(function()
			local t = os.clock() - raceStart
			for _, bar in ipairs(m.bars) do
				bar.part.CFrame = CFrame.new(bar.center) * CFrame.Angles(0, bar.phase + t * BAR_SPIN, 0)
			end
		end)

		-- puts a ball back at its last checkpoint (held still for a moment)
		local function putBack(r: Racer, now: number)
			local cp = r.checkpoint
			local at = points[cp] + Vector3.new(0, BALL_SIZE / 2 + 0.6, 0)
			if cp == 1 then
				at = m.spots[math.random(1, math.min(#m.spots, 7))]
			end
			r.ball.Anchored = true
			r.ball.CFrame = CFrame.new(at)
			r.character:PivotTo(CFrame.new(at))
			r.offSince = nil
			r.holdUntil = now + PUT_BACK_HOLD
		end

		-- how far along the track a ball is: the furthest sample it's on, only a little ahead of last time
		local function checkRacer(r: Racer, now: number)
			local pos = r.ball.Position
			if r.holdUntil > 0 then
				if now < r.holdUntil then
					return
				end
				r.holdUntil = 0
				releaseBall(r)
				return
			end
			-- missed the leap: out of the race, back to the Emperor's Box to watch
			for _, jp in ipairs(jumps) do
				if r.prog >= jp.ramp0 - 1 and r.prog <= jp.hole1 + 2 and pos.Y < points[jp.hole1 + 1].Y - 6 then
					local player = r.player
					unmakeRacer(r)
					if boxSpot then
						ctx.Teleport(player, boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
					end
					return
				end
			end
			if pos.Y < LAVA_Y then
				putBack(r, now)
				return
			end
			local onTrack = false
			if r.prog < 2.5 then
				-- still on the summit
				if horizontal(pos).Magnitude <= PLATEAU_R + 2 and pos.Y > Y_TOP - 3 then
					onTrack = true
				end
			end
			local base = math.max(1, math.floor(r.prog))
			local best = math.huge
			local bestProg: number? = nil
			for j = math.max(1, base - 3), math.min(last - 1, base + PROGRESS_WINDOW) do
				local a, b = points[j], points[j + 1]
				local ab = b - a
				local abh = horizontal(ab)
				local t = math.clamp(horizontal(pos - a):Dot(abh) / math.max(abh:Dot(abh), 1e-6), 0, 1)
				local q = a + ab * t
				local dh = horizontal(pos - q).Magnitude
				local dy = pos.Y - q.Y
				if dh <= path.widths[j] / 2 + 2.5 and dy > -2 and dy < 12 and dh < best then
					best = dh
					bestProg = j + t
				end
			end
			if bestProg then
				onTrack = true
				if bestProg > r.prog then
					r.prog = bestProg
					local cp = math.floor(r.prog / CHECKPOINT_EVERY) * CHECKPOINT_EVERY
					if cp > r.checkpoint and cp <= path.helixEnd then
						r.checkpoint = cp
					end
				end
			end
			if onTrack then
				r.offSince = nil
			else
				r.offSince = r.offSince or now
				if now - (r.offSince :: number) > OFF_GRACE then
					putBack(r, now)
				end
			end
		end

		local places = 0
		local firstFinish: number? = nil
		local nextCheck = 0
		local nextStatus = 0
		while true do
			local now = os.clock()
			local stillRacing = 0
			if now >= nextCheck then
				nextCheck = now + 1 / CHECK_RATE
				for _, r in ipairs(racers) do
					if not r.gone then
						local alive = r.player.Parent ~= nil
							and ctx.IsAlive(r.player)
							and r.player.Character == r.character
							and r.ball.Parent ~= nil
						if not alive then
							unmakeRacer(r)
						elseif not r.finishedAt then
							checkRacer(r, now)
							if r.prog >= last - 0.6 then
								-- through the finish gate
								places += 1
								r.place = places
								r.finishedAt = now
								r.player:SetAttribute("OlympusPlace", places)
								glideIntoTunnel(r)
								if places == 1 then
									firstFinish = now
									table.insert(winners, r.player)
								end
							end
						end
					end
				end
			end
			for _, r in ipairs(racers) do
				if not r.gone and not r.finishedAt then
					stillRacing += 1
				end
			end

			if now >= nextStatus then
				nextStatus = now + 0.5
				local left = math.max(0, math.ceil(ROUND_LIMIT - (now - raceStart)))
				if firstFinish then
					local grace = math.max(0, math.ceil(FINISH_GRACE - (now - firstFinish)))
					ctx.SetStatus(winners[1].DisplayName .. " wins! Finish in " .. grace .. "s to place")
				else
					local leader: Racer? = nil
					for _, r in ipairs(racers) do
						if not r.gone and (not leader or r.prog > leader.prog) then
							leader = r
						end
					end
					local name = if leader then leader.player.DisplayName else "?"
					ctx.SetStatus(string.format("Leader: %s  |  %d:%02d", name, left // 60, left % 60))
				end
			end

			if stillRacing == 0 then
				break
			end
			if firstFinish and now - firstFinish >= FINISH_GRACE then
				break
			end
			if now - raceStart >= ROUND_LIMIT then
				break
			end
			task.wait()
		end

		-- nobody finished: whoever got furthest wins
		if #winners == 0 then
			local best: Racer? = nil
			for _, r in ipairs(racers) do
				if not r.gone and r.player.Parent and (not best or r.prog > best.prog) then
					best = r
				end
			end
			if best and best.prog > 2 then
				table.insert(winners, best.player)
				ctx.SetStatus("Time's up! " .. best.player.DisplayName .. " got the furthest!")
			else
				ctx.SetStatus("Time's up!")
			end
		else
			ctx.SetStatus(winners[1].DisplayName .. " conquered Mount Olympus!")
		end
		task.wait(2.5)
	end)
	holdInBox = false
	if not ok then
		warn("Mount Olympus Ball Roll error: " .. tostring(err))
	end

	-- everyone out of their ball and back to normal size now; the arena resets after they're back in the box
	if barConnection then
		barConnection:Disconnect()
	end
	for _, r in ipairs(racers) do
		if not r.gone then
			unmakeRacer(r)
		end
	end

	task.delay(0.5, function()
		local reset, resetErr = pcall(function()
			if mountain then
				moveMountain(mountain, false, 4, syncChains)
			end
			-- the scoreboard rides back up out of the pit to its place, the floor slides shut, then the real rig,
			-- sand and pit doors are shown again
			local rigNow = rig
			local f = rigFolder
			if rigNow and f and hiddenRig and mountain and mountain.hubTop then
				local board = rigNow.template:Clone()
				local start = board:GetPivot()
				local rest = rigNow.hubRest.Position
				local low = mountain.hubTop - Vector3.new(0, RISE_DEPTH, 0)
				local hubPos = low
				board:PivotTo(start + (hubPos - rest))
				board.Parent = f
				chainHub = function()
					return hubPos
				end
				local steps = math.floor(RIG_TIME * 30)
				for i = 1, steps do
					local t = i / steps
					hubPos = low:Lerp(rest, t * t * (3 - 2 * t))
					board:PivotTo(start + (hubPos - rest))
					syncChains()
					task.wait(1 / 30)
				end
			end
			-- then the floor slides shut over the pit again
			if tiled then
				tiled.close(4)
			end
			if hiddenRig then
				hiddenRig.restore()
				hiddenRig = nil
			end
			if rigFolder then
				rigFolder:Destroy()
			end
			if tiled then
				tiled.restore()
			end
			folder:Destroy()
			if #doors > 0 then
				moveTrapDoors(doors, false, 3)
			end
		end)
		if not reset then
			warn("Mount Olympus Ball Roll cleanup error: " .. tostring(resetErr))
			pcall(function()
				if hiddenRig then
					hiddenRig.restore()
				end
				if rigFolder then
					rigFolder:Destroy()
				end
			end)
			pcall(function()
				if tiled then
					tiled.restore()
				end
			end)
			pcall(function()
				folder:Destroy()
			end)
			for _, d in ipairs(doors) do
				d.door:PivotTo(d.closed)
			end
		end
		setPitOpen(false)
	end)

	return winners
end


-- Studio only: builds the risen mountain in workspace.OlympusPreview so it can be looked at in edit mode
-- (command bar: require(game.ServerStorage.MiniGames.OlympusRoll).Preview()). Delete the folder afterwards.
function OlympusRoll.Preview(): Instance?
	if not RunService:IsStudio() then
		return nil
	end
	local old = workspace:FindFirstChild("OlympusPreview")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "OlympusPreview"
	local m = buildMountain(buildPath(), findRig())
	for _, d in ipairs(m.model:GetDescendants()) do
		if d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	for _, d in ipairs(m.model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CFrame = d.CFrame + Vector3.new(0, RISE_DEPTH, 0)
		end
	end
	m.model.Parent = folder
	folder.Parent = workspace
	return m.model
end

return OlympusRoll
