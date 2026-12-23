--!strict
-- HotPotatoTorch (ModuleScript in ServerStorage > MiniGames)
-- The pit doors slide open, the first sand ring around it crumbles into the lava, and the altar of the
-- flame rises out of it: a round altar with a burning brazier in the middle and a network of square Roman
-- columns around it (winding paths and choke points). Everyone is put on
-- the columns. A lit torch drifts over to the nearest player and floats above their head. Pass it on by
-- touching someone, or throw it once (hold left click to charge a longer throw, let go to throw) where you aim: it flies in an arc, anyone
-- it passes catches it, and when it lands it chases the closest player. The fuse keeps running throughout.
-- The fuse is hidden: the torch ticks slowly at first and faster and faster right up to the blast, and
-- whoever holds it glows, pulsing faster as it runs down.
-- When it goes off, a shockwave 24 studs wide throws the holder hard and everyone else inside it less so;
-- all of them go limp for 3 seconds and see it in first person. Land in the lava, or
-- back on the sand, and you're out; land on a column and you're still in. An invisible wall round the
-- pit keeps everyone over the lava: nobody can jump out to the sand. The torch then drifts to the next
-- player. With a big crowd there are several torches. Last one standing wins.
-- The arena shrinks: after 15 seconds the outermost columns give way one at a time (a column shudders and
-- settles for a moment before it drops), and a blast drops the column under it. The altar never sinks.
-- Everyone watches the opening from the Emperor's Box and is kept there until they are put on the columns.
-- Each player can throw the torch only once per round, so it can't be spammed away from a blast.
-- (This game is allowed to change the arena floor: it opens the pit and drops the 1st sand ring, and puts
-- everything back in cleanup: the ring slides back as the doors close. Door and ring code is copied from ChariotDodge.)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local RunService = game:GetService("RunService")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))

local HotPotatoTorch = {}
HotPotatoTorch.Name = "Hot Potato Torch"
HotPotatoTorch.Description =
	"The pit opens and platforms rise from the lava! Pass the torch before it blows, or get blasted into the lava!"

-- ===== round =====
local START_DELAY = 3 -- countdown before the pit opens
local RISE_TIME = 4 -- seconds for the columns to rise out of the lava
local ROUND_LIMIT = 150 -- seconds of torch play before the survivors win
local LAVA_TOUCH = -36 -- pit lava surface is at -40
local BURN_TIME = 1.2
local SAND_OUT_R = 130 -- standing on the sand outside this radius (below SAND_OUT_Y) is out
local SAND_OUT_Y = 6

-- ===== torch =====
local PLAYERS_PER_TORCH = 6 -- one torch per this many players still in (at least one)
local FUSE_MIN, FUSE_MAX = 9, 16 -- seconds a torch burns before it goes off (random each time)
local PASS_RANGE = 4.5 -- studs between two players for the torch to pass
local PASS_HEIGHT = 5 -- and at most this far apart up and down
local CATCH_COOLDOWN = 0.75 -- seconds after getting the torch before you can pass it on
local NO_PASS_BACK = 1.5 -- seconds before the torch can go straight back to the player who passed it
local HOLDER_SPEED = 20 -- the holder runs a little faster than everyone else (normal is 16)
local FLY_TIME_MAX = 2.5 -- a drifting torch gives up and jumps to its player after this long
local FLY_PULL = 4 -- how quickly a drifting torch closes in (higher = snappier)
local HOLDER_KNOCK = 75 -- sideways speed the blast gives the holder
local HOLDER_LIFT = 45 -- and upwards
local BLAST_RADIUS = 24 -- everyone this close to the blast is thrown and goes limp (the shockwave shows it)
local RAGDOLL_TIME = 3 -- seconds limp (and in first person) after a blast
local RAGDOLL_ATTRIBUTE = "TorchRagdollUntil" -- player attribute (server time); TorchThrowClient watches it
local BLAST_ATTRIBUTE = "TorchBlastVelocity" -- player attribute: the throw the blast gave them
local NEAR_KNOCK = 65 -- sideways speed at the centre of the blast (less further out)
local NEAR_LIFT = 32

-- ===== throwing =====
-- A thrown torch flies where the thrower aims, then chases the closest player.
local THROW_SPEED_MIN, THROW_SPEED = 70, 130 -- studs per second as it leaves the hand: a tap, a full charge
local THROW_LIFT = 12 -- a little extra upward push so it arcs
local THROW_GRAVITY = 40 -- how fast the arc drops (lighter than real gravity so it carries)
local THROW_RANGE_MIN, THROW_RANGE = 40, 115 -- studs it flies before it starts chasing: a tap, a full charge
local THROW_TIME_MIN, THROW_TIME_MAX = 1, 2 -- seconds in the air at most: a tap, a full charge
local CATCH_RADIUS = 5 -- a player this close to a flying torch catches it
local CHASE_SPEED = 18 -- studs per second when it starts chasing (players walk at 16)
local CHASE_SPEEDUP = 1.5 -- it gets this much faster every second it chases
local CHASE_SPEED_MAX = 28
local CHASE_GRAB = 3 -- studs from the target's head to land on them
local REMOTE_NAME = "TorchThrow" -- RemoteEvent in ReplicatedStorage, fired by TorchThrowClient
local THROW_ATTRIBUTE = "TorchThrow" -- player attribute: true while that player may throw

-- ===== columns =====
-- The columns sit on a hex grid, but only about half the spots get one: they are grown outward from the
-- middle as one connected network (preferring spots that touch just one column), which makes winding
-- paths, dead ends and choke points. Every column joins the network through a neighbour at most
-- COLUMN_STEP higher or lower, so there is always a path you can jump.
local COLUMN_SIZE = 10 -- square top, studs
local COLUMN_SPACING = 17.5 -- centre to centre (gap of 7.5 between neighbours)
local COLUMN_MAX_R = 118 -- column centres stay inside this radius (the widened pit reaches 134)
local COLUMN_KEEP = 0.5 -- share of grid spots that get a column
local COLUMN_TOP_MIN, COLUMN_TOP_MAX = 2, 8 -- column top heights
local COLUMN_STEP = 3 -- most a column on the path is higher or lower than the one it joins
local COLUMN_BOTTOM = -50 -- bottom of the pit
local HIDDEN_TOP = -43 -- column tops start under the lava
local BARRIER_R = 133 -- the invisible wall round the pit stands just inside the edge of the sand (134)
local DAIS_SIZE = 22 -- the round altar in the middle is this wide
local SINK_START = 15 -- seconds of torch play before the outer columns start to give way
local SINK_SETTLE = 2.2 -- a column shudders and settles this long before it drops
local SINK_DROP = 1.4 -- then takes this long to go under
local BLAST_BREAK = 7.5 -- a blast drops the column this close under it

-- ===== arena floor (same values as ChariotDodge) =====
local LOOPS = { 140, 170, 200 } -- raked loop lines in the sand
local INNER_INNER, INNER_OUTER = 109.3, 134 -- the 1st sand ring, which falls
local SAND_OUTER = 221
local SAND_BOTTOM, SAND_TOP = -0.4, 1.0 -- same height as the SandCollision blocks
local TILE_COUNT = 64
local SPAWN_MIN_R, SPAWN_MAX_R = 145, 200 -- only if the Emperor's Box is missing: start on the sand instead
local BOX_LEASH = 40 -- during the opening, anyone this far from the Emperor's Box is put back in it

local TICK_SOUND = "rbxasset://sounds/electronicpingshort.wav"
local BOOM_SOUND = "rbxasset://sounds/collide.wav"
local WOOD = Color3.fromRGB(95, 62, 35)
local FLAME = Color3.fromRGB(255, 140, 40)
local STONE = Color3.fromRGB(196, 186, 168)
local STONE_TOP = Color3.fromRGB(226, 216, 196)
local STONE_DARK = Color3.fromRGB(168, 158, 140)
local BRONZE = Color3.fromRGB(150, 104, 52)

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

-- The doors drop a little and slide apart under the sand, like in Lava Rising; once open they are hidden,
-- because the ring that falls would bare them.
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

-- ===== tiled arena floor, so the 1st ring can fall (copied from ChariotDodge, without the moat band) =====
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

type Floor = { restore: () -> (), collapseInner: () -> (), close: (seconds: number) -> () }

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
	-- tiled copy of the sand: the ring that falls, then the rest
	local innerBand = tileRing(
		f,
		"InnerBandTile",
		INNER_INNER,
		INNER_OUTER,
		SAND_BOTTOM,
		SAND_TOP,
		sand,
		sandColor,
		Enum.Material.Sand,
		true
	)
	tileRing(f, "SandTile", INNER_OUTER, SAND_OUTER, SAND_BOTTOM, SAND_TOP, sand, sandColor, Enum.Material.Sand, true)
	local lineColor = Color3.fromRGB(170, 140, 95)
	for _, r in ipairs(LOOPS) do
		local lines = tileRing(
			f,
			"LoopLine",
			r - 0.7,
			r + 0.7,
			SAND_TOP,
			SAND_TOP + 0.06,
			nil,
			lineColor,
			Enum.Material.Sand,
			false
		)
		for _, t in ipairs(lines) do
			t.CastShadow = false
		end
	end
	-- lava ring under the 1st ring; it joins the pit's lava once the old pit wall is hidden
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
	local innerLights = {}
	local lavaColor = Color3.fromRGB(255, 90, 15)
	local glowColor = Color3.fromRGB(255, 120, 30)
	tileRing(
		f,
		"InnerLava",
		INNER_INNER - 0.3,
		INNER_OUTER + 0.5,
		-48,
		-40,
		nil,
		lavaColor,
		Enum.Material.CrackedLava,
		false
	)
	local glow = tileRing(
		f,
		"InnerGlow",
		INNER_INNER - 0.3,
		INNER_OUTER + 0.5,
		-39.9,
		-39.7,
		nil,
		glowColor,
		Enum.Material.Neon,
		false
	)
	for _, t in ipairs(glow) do
		t.Transparency = 0.45
		t.CastShadow = false
	end
	local wallColor = Color3.fromRGB(60, 45, 40)
	local walls = tileRing(
		f,
		"InnerWall",
		INNER_OUTER,
		INNER_OUTER + 1.5,
		-50,
		-0.45,
		wallRef,
		wallColor,
		Enum.Material.Basalt,
		true
	)
	for i, t in ipairs(walls) do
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
	local bedColor = Color3.fromRGB(40, 30, 25)
	tileRing(f, "InnerBed", INNER_INNER - 2, INNER_OUTER + 1.5, -50, -48, nil, bedColor, Enum.Material.Basalt, true)
	-- swap: hide the real sand, its loop patterns and props, turn off the real collision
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

	-- the ring falls in a wave around the circle: drop, tilt, sink into the lava far below
	local homes: { [Part]: CFrame } = {}
	local closing = false
	local function dropTiles(tiles: { Part })
		local n = #tiles
		local first = math.random(1, n)
		local dirSign = if math.random() < 0.5 then 1 else -1
		for i, tile in ipairs(tiles) do
			task.delay(((i - first) * dirSign % n) * 0.045 + math.random() * 0.12, function()
				if not tile.Parent or closing then
					return
				end
				tile.CanCollide = false
				tile.CanQuery = false
				local start = tile.CFrame
				homes[tile] = start
				local tilt = CFrame.Angles(math.rad(math.random(-25, 25)), 0, math.rad(math.random(-25, 25)))
				local steps = 45
				for k = 1, steps do
					local e = k / steps
					tile.CFrame = (start - Vector3.new(0, 42 * e * e, 0)) * tilt:Lerp(CFrame.identity, 1 - e)
					tile.Transparency = math.max(0, (e - 0.75) * 4)
					task.wait(1 / 30)
					if closing then
						return
					end
				end
				tile.Transparency = 1
			end)
		end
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

	-- the fallen ring comes back while the pit doors close: each tile slides out from the pit side, a little
	-- below the surface, and rises into place at the end
	local function close(seconds: number)
		closing = true
		local sunk = SAND_TOP - SAND_BOTTOM + 0.05
		local width = INNER_OUTER - INNER_INNER
		local moving: { BasePart } = {}
		local from: { CFrame } = {}
		local to: { CFrame } = {}
		for _, tile in ipairs(innerBand) do
			local home = homes[tile]
			if home and tile.Parent then
				local flat = Vector3.new(home.Position.X, 0, home.Position.Z)
				local inward = if flat.Magnitude > 1 then -flat.Unit else Vector3.zero
				tile.Transparency = 0
				table.insert(moving, tile)
				table.insert(from, home + inward * width - Vector3.new(0, sunk, 0))
				table.insert(to, home)
			end
		end
		local t0 = os.clock()
		local now = table.create(#moving)
		while #moving > 0 do
			local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
			local slide = math.clamp(t / 0.8, 0, 1)
			slide = slide * slide * (3 - 2 * slide)
			local rise = math.clamp((t - 0.8) / 0.2, 0, 1)
			rise = rise * rise * (3 - 2 * rise)
			for i, a in ipairs(from) do
				local b = to[i]
				local flat = a.Position:Lerp(Vector3.new(b.Position.X, a.Position.Y, b.Position.Z), slide)
				now[i] = b.Rotation + Vector3.new(flat.X, a.Position.Y + (b.Position.Y - a.Position.Y) * rise, flat.Z)
			end
			workspace:BulkMoveTo(moving, now, Enum.BulkMoveMode.FireCFrameChanged)
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end

	local function restore()
		for _, s0 in ipairs(saved) do
			if s0.inst.Parent then
				s0.inst.Transparency = s0.transparency
				s0.inst.CanCollide = s0.collide
			end
		end
		f:Destroy()
	end

	return { restore = restore, collapseInner = collapseInner, close = close }
end

-- ===== the columns that rise from the lava =====
type Column = {
	parts: { BasePart },
	rel: { CFrame }, -- each part's place relative to the middle of the column's top
	x: number,
	z: number,
	top: number, -- height of the top when fully risen
	y: number, -- height of the top right now
	state: string, -- "up", "sinking" or "gone"
	dais: boolean, -- the round altar in the middle: bigger, and it never sinks
}

local function columnPart(col: Column, p: Part, rel: CFrame, collide: boolean)
	p.CanCollide = collide
	p.CanQuery = collide
	p.CFrame = CFrame.new(col.x, col.y, col.z) * rel
	table.insert(col.parts, p)
	table.insert(col.rel, rel)
end

local function buildColumns(parent: Instance): { Column }
	local f = Instance.new("Folder")
	f.Name = "Columns"
	f.Parent = parent
	-- every spot on the hex grid inside the pit
	local spots: { Vector2 } = {}
	local rowStep = COLUMN_SPACING * math.sqrt(3) / 2 -- hex grid: every other row shifted half a step
	local rows = math.floor(COLUMN_MAX_R / rowStep)
	local cols = math.floor(COLUMN_MAX_R / COLUMN_SPACING) + 1
	for row = -rows, rows do
		local z = row * rowStep
		local shift = if row % 2 == 0 then 0 else COLUMN_SPACING / 2
		for c = -cols, cols do
			local x = c * COLUMN_SPACING + shift
			if math.sqrt(x * x + z * z) <= COLUMN_MAX_R then
				table.insert(spots, Vector2.new(x, z))
			end
		end
	end
	local neighbours: { { number } } = {}
	for i, a in ipairs(spots) do
		neighbours[i] = {}
		for j, b in ipairs(spots) do
			if i ~= j and (a - b).Magnitude < COLUMN_SPACING * 1.1 then
				table.insert(neighbours[i], j)
			end
		end
	end

	-- grow one connected network outward from the spot nearest the middle
	local start, best = 1, math.huge
	for i, s in ipairs(spots) do
		if s.Magnitude < best then
			start, best = i, s.Magnitude
		end
	end
	local tops: { [number]: number } = { [start] = 5 }
	local kept: { number } = { start }
	local edges: { { number } } = {} -- { from, to } pairs to grow along
	local function addEdges(from: number)
		for _, to in ipairs(neighbours[from]) do
			if not tops[to] then
				table.insert(edges, { from, to })
			end
		end
	end
	local function keptAround(i: number): number
		local n = 0
		for _, j in ipairs(neighbours[i]) do
			if tops[j] then
				n += 1
			end
		end
		return n
	end
	addEdges(start)
	local target = math.floor(#spots * COLUMN_KEEP)
	local tries = 0
	while #kept < target and #edges > 0 and tries < 20000 do
		tries += 1
		local k = math.random(1, #edges)
		local from, to = edges[k][1], edges[k][2]
		if tops[to] then
			table.remove(edges, k)
			continue
		end
		-- prefer spots touching just one column: long thin paths and choke points
		local around = keptAround(to)
		local chance = if around <= 1 then 1 elseif around == 2 then 0.25 else 0.05
		if math.random() <= chance then
			table.remove(edges, k)
			local step = ({ -COLUMN_STEP, 0, COLUMN_STEP })[math.random(1, 3)]
			tops[to] = math.clamp(tops[from] + step, COLUMN_TOP_MIN, COLUMN_TOP_MAX)
			table.insert(kept, to)
			addEdges(to)
		end
	end

	local columns: { Column } = {}
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- cylinders lie along X: stand them up
	local marble = Enum.Material.Marble
	local cyl = Enum.PartType.Cylinder
	for _, i in ipairs(kept) do
		local x, z = spots[i].X, spots[i].Y
		local top = tops[i]
		local height = top - COLUMN_BOTTOM
		local col: Column = {
			parts = {},
			rel = {},
			x = x,
			z = z,
			top = top,
			y = HIDDEN_TOP,
			state = "up",
			dais = i == start,
		}
		if col.dais then
			-- the altar of the flame: a wide round platform on a drum, with the brazier the torches are lit from
			local drum = part(f, "AltarDrum", Vector3.new(height - 2, 17, 17), CFrame.new(), STONE, marble, cyl)
			columnPart(col, drum, CFrame.new(0, -2 - (height - 2) / 2, 0) * upright, true)
			local step = part(f, "AltarStep", Vector3.new(1, 19.5, 19.5), CFrame.new(), STONE_DARK, marble, cyl)
			columnPart(col, step, CFrame.new(0, -1.5, 0) * upright, true)
			local deck =
				part(f, "AltarDeck", Vector3.new(1, DAIS_SIZE, DAIS_SIZE), CFrame.new(), STONE_TOP, marble, cyl)
			columnPart(col, deck, CFrame.new(0, -0.5, 0) * upright, true)
			local stem =
				part(f, "BrazierStem", Vector3.new(2.6, 1.6, 1.6), CFrame.new(), BRONZE, Enum.Material.Metal, cyl)
			columnPart(col, stem, CFrame.new(0, 1.3, 0) * upright, true)
			local bowl = part(f, "BrazierBowl", Vector3.new(1.1, 5, 5), CFrame.new(), BRONZE, Enum.Material.Metal, cyl)
			columnPart(col, bowl, CFrame.new(0, 3.15, 0) * upright, true)
			local coals =
				part(f, "BrazierCoals", Vector3.new(0.3, 4.2, 4.2), CFrame.new(), FLAME, Enum.Material.Neon, cyl)
			columnPart(col, coals, CFrame.new(0, 3.8, 0) * upright, false)
			local fire = Instance.new("Fire")
			fire.Size = 9
			fire.Heat = 12
			fire.Parent = coals
			local light = Instance.new("PointLight")
			light.Color = FLAME
			light.Range = 40
			light.Brightness = 1.5
			light.Parent = coals
		else
			-- a square Roman pier: shaft, a neck moulding and a capital slab on top. No two faces share a
			-- plane (the old cap's top lay in the same plane as the column's and flickered).
			local shade = 0.9 + math.random() * 0.1
			local capColor = Color3.new(STONE_TOP.R * shade, STONE_TOP.G * shade, STONE_TOP.B * shade)
			local shaftH = height - 1.6
			local shaft = part(f, "Column", Vector3.new(8.4, shaftH, 8.4), CFrame.new(), STONE, marble)
			columnPart(col, shaft, CFrame.new(0, -1.6 - shaftH / 2, 0), true)
			local neck = part(f, "Neck", Vector3.new(9.2, 0.6, 9.2), CFrame.new(), STONE_DARK, marble)
			columnPart(col, neck, CFrame.new(0, -1.3, 0), true)
			local cap = part(f, "Capital", Vector3.new(COLUMN_SIZE, 1, COLUMN_SIZE), CFrame.new(), capColor, marble)
			columnPart(col, cap, CFrame.new(0, -0.5, 0), true)
			-- shallow flutes down each face of the shaft
			for side = 0, 3 do
				local turn = CFrame.Angles(0, side * math.pi / 2, 0)
				for k = -1, 1 do
					local flute = part(f, "Flute", Vector3.new(1.1, shaftH, 0.2), CFrame.new(), STONE_DARK, marble)
					flute.CastShadow = false
					columnPart(col, flute, turn * CFrame.new(k * 2.4, -1.6 - shaftH / 2, -4.22), false)
				end
			end
		end
		table.insert(columns, col)
	end
	return columns
end

local function placeColumn(col: Column, y: number)
	col.y = y
	local base = CFrame.new(col.x, y, col.z)
	local cfs = table.create(#col.parts)
	for i, rel in ipairs(col.rel) do
		cfs[i] = base * rel
	end
	workspace:BulkMoveTo(col.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- every standing column goes up out of the lava (or back down into it), eased
local function moveColumns(columns: { Column }, up: boolean, seconds: number)
	local from: { number } = {}
	for i, col in ipairs(columns) do
		from[i] = col.y
	end
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = t * t * (3 - 2 * t)
		for i, col in ipairs(columns) do
			if col.state == "up" then
				local goal = if up then col.top else HIDDEN_TOP
				placeColumn(col, from[i] + (goal - from[i]) * e)
			end
		end
		if t >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

-- a column gives way: unless `fast`, it shudders and settles a little first (time to jump off), then it
-- drops into the lava for good
local function sinkColumn(col: Column, fast: boolean)
	if col.state ~= "up" or col.dais then
		return
	end
	col.state = "sinking"
	task.spawn(function()
		local startY = col.y
		if not fast then
			local t0 = os.clock()
			while os.clock() - t0 < SINK_SETTLE do
				local k = (os.clock() - t0) / SINK_SETTLE
				placeColumn(col, startY - 2.5 * k * k + (math.random() - 0.5) * 0.12)
				RunService.Heartbeat:Wait()
			end
			startY -= 2.5
		end
		local t0 = os.clock()
		while true do
			local k = math.clamp((os.clock() - t0) / SINK_DROP, 0, 1)
			placeColumn(col, startY + (HIDDEN_TOP - 4 - startY) * k * k)
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		col.state = "gone"
		for _, p in ipairs(col.parts) do
			p.CanCollide = false
			p.Transparency = 1
		end
	end)
end

-- ===== the torch =====
type Torch = {
	model: Model,
	stick: BasePart,
	head: BasePart,
	fire: Fire,
	light: PointLight,
	tick: Sound,
	glow: Highlight, -- lights up whoever holds the torch
	holder: Player?,
	fuseStart: number,
	fuse: number,
	nextTick: number,
	caughtAt: number,
	lastGiver: Player?,
	lastGiveAt: number,
	flyingTo: Player?,
	flyStart: number,
	thrown: boolean, -- the fuse keeps running while it travels (thrown, or its holder went out)
	canThrow: boolean, -- the holder still has their throw
	flying: boolean, -- thrown and still in the air
	flyVel: Vector3,
	flyFrom: Vector3,
	flyRange: number, -- how far this throw carries (set by how long it was charged)
	flyTime: number,
	thrower: Player?,
	chasing: boolean, -- landed from a throw: chasing the closest player
	chaseTarget: Player?,
	chaseStart: number,
	gone: boolean,
}

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- the torch floats this far above the holder's head
local HOVER_HEIGHT = 3

-- the part the torch floats over (the head, else the root)
local function getHead(player: Player): BasePart?
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return getRoot(player)
end

local function makeTorch(parent: Instance, at: Vector3): Torch
	local model = Instance.new("Model")
	model.Name = "Torch"
	local stickCf = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2)
	local stick =
		part(model, "Stick", Vector3.new(2.6, 0.35, 0.35), stickCf, WOOD, Enum.Material.Wood, Enum.PartType.Cylinder)
	stick.Massless = true
	local headCf = CFrame.new(at + Vector3.new(0, 1.4, 0))
	local head = part(model, "Head", Vector3.new(0.8, 0.8, 0.8), headCf, FLAME, Enum.Material.Neon, Enum.PartType.Ball)
	head.Massless = true
	head.CastShadow = false
	local headWeld = Instance.new("WeldConstraint")
	headWeld.Part0 = stick
	headWeld.Part1 = head
	headWeld.Parent = head

	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 9
	fire.Color = FLAME
	fire.SecondaryColor = Color3.fromRGB(255, 220, 80)
	fire.Parent = head
	local light = Instance.new("PointLight")
	light.Color = FLAME
	light.Range = 10
	light.Brightness = 2
	light.Parent = head
	local tick = Instance.new("Sound")
	tick.SoundId = TICK_SOUND
	tick.Volume = 0.5
	tick.RollOffMaxDistance = 120
	tick.Parent = head

	local glow = Instance.new("Highlight")
	glow.Name = "HolderGlow"
	glow.FillColor = FLAME
	glow.OutlineColor = Color3.fromRGB(255, 220, 120)
	glow.FillTransparency = 0.7
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Enabled = false
	glow.Parent = model
	model.PrimaryPart = stick
	model.Parent = parent
	return {
		glow = glow,
		model = model,
		stick = stick,
		head = head,
		fire = fire,
		light = light,
		tick = tick,
		holder = nil,
		fuseStart = 0,
		fuse = 0,
		nextTick = 0,
		caughtAt = 0,
		lastGiver = nil,
		lastGiveAt = 0,
		flyingTo = nil,
		flyStart = 0,
		thrown = false,
		canThrow = false,
		flying = false,
		flyVel = Vector3.zero,
		flyFrom = at,
		flyRange = THROW_RANGE,
		flyTime = THROW_TIME_MAX,
		thrower = nil,
		chasing = false,
		chaseTarget = nil,
		chaseStart = 0,
		gone = false,
	}
end

-- shows or hides the Throw button for a player (TorchThrowClient watches this attribute)
local function setThrowButton(player: Player?, on: boolean)
	if player and player.Parent then
		player:SetAttribute(THROW_ATTRIBUTE, if on then true else nil)
	end
end

-- lets go of the torch: it stays where it is (it is anchored and moved by the server, never welded)
local function release(torch: Torch)
	setThrowButton(torch.holder, false)
	torch.holder = nil
	torch.canThrow = false
end

-- the torch now floats over this player's head
local function attach(torch: Torch, player: Player): boolean
	if not getHead(player) then
		return false
	end
	release(torch)
	torch.holder = player
	torch.flyingTo = nil
	torch.thrown = false
	torch.flying = false
	torch.chasing = false
	torch.chaseTarget = nil
	torch.canThrow = true
	setThrowButton(player, true)
	return true
end

-- the torch going off: a small explosion (looks only; the knock-back is done separately)
local function boom(position: Vector3, parent: Instance)
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = BLAST_RADIUS
	explosion.BlastPressure = 0
	explosion.DestroyJointRadiusPercent = 0
	explosion.ExplosionType = Enum.ExplosionType.NoCraters
	explosion.Parent = parent
	-- the shockwave: a ball of fire that swells to the edge of the blast, so you can see who is caught
	local wave =
		part(parent, "Shockwave", Vector3.one * 2, CFrame.new(position), FLAME, Enum.Material.Neon, Enum.PartType.Ball)
	wave.CastShadow = false
	local flash = Instance.new("PointLight")
	flash.Color = FLAME
	flash.Range = 60
	flash.Brightness = 6
	flash.Parent = wave
	task.spawn(function()
		local t0 = os.clock()
		while wave.Parent do
			local k = math.clamp((os.clock() - t0) / 0.4, 0, 1)
			local e = 1 - (1 - k) * (1 - k)
			wave.Size = Vector3.one * (2 + (BLAST_RADIUS * 2 - 2) * e)
			wave.Transparency = 0.35 + 0.65 * k
			flash.Brightness = 6 * (1 - k)
			if k >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		wave:Destroy()
	end)
	local holder =
		part(parent, "BoomSound", Vector3.one, CFrame.new(position), Color3.new(), Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	local sound = Instance.new("Sound")
	sound.SoundId = BOOM_SOUND
	sound.Volume = 1
	sound.PlaybackSpeed = 0.6
	sound.Parent = holder
	sound:Play()
	task.delay(2, function()
		holder:Destroy()
	end)
end

-- every joint but the root turns into a loose ball socket for a while (works on R15 and R6 bodies)
local function ragdoll(character: Model, seconds: number)
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or character:GetAttribute("TorchRagdoll") then
		return
	end
	character:SetAttribute("TorchRagdoll", true)
	local needsNeck = hum.RequiresNeck
	hum.RequiresNeck = false -- a switched-off neck joint would count as a lost head
	local motors: { Motor6D } = {}
	local made: { Instance } = {}
	for _, m in ipairs(character:GetDescendants()) do
		if m:IsA("Motor6D") and m.Enabled and m.Part0 and m.Part1 and m.Part1.Name ~= "HumanoidRootPart" then
			if m.Part0.Name == "HumanoidRootPart" then
				continue
			end
			local a0 = Instance.new("Attachment")
			a0.Name = "TorchRagdollA"
			a0.CFrame = m.C0
			a0.Parent = m.Part0
			local a1 = Instance.new("Attachment")
			a1.Name = "TorchRagdollB"
			a1.CFrame = m.C1
			a1.Parent = m.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = "TorchRagdoll"
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = if m.Name == "Neck" then 35 else 70
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -45
			socket.TwistUpperAngle = 45
			socket.Parent = m.Part0
			m.Enabled = false
			table.insert(motors, m)
			table.insert(made, socket)
			table.insert(made, a0)
			table.insert(made, a1)
		end
	end
	task.delay(seconds, function()
		for _, m in ipairs(motors) do
			if m.Parent then
				m.Enabled = true
			end
		end
		for _, inst in ipairs(made) do
			inst:Destroy()
		end
		if hum.Parent then
			hum.RequiresNeck = needsNeck
		end
		if character.Parent then
			character:SetAttribute("TorchRagdoll", nil)
		end
	end)
end

-- throws a player caught in a blast: limp, flying off with this velocity. Their own computer (TorchThrowClient)
-- does the same throw and locks the camera to first person until they get up or are out.
local function knock(player: Player, velocity: Vector3)
	local root = getRoot(player)
	local humanoid = getHumanoid(player)
	if not root then
		return
	end
	local character = root.Parent
	if character and character:IsA("Model") then
		ragdoll(character, RAGDOLL_TIME)
	end
	if humanoid then
		humanoid.Sit = false
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
	root.AssemblyLinearVelocity = velocity
	root.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-5, 5), math.random(-8, 8))
	if humanoid and TestBots.isBot(player) then
		task.delay(RAGDOLL_TIME, function()
			if humanoid.Parent and humanoid:GetState() == Enum.HumanoidStateType.Physics then
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end)
	end
	if typeof(player) == "Instance" then
		player:SetAttribute(BLAST_ATTRIBUTE, velocity)
		player:SetAttribute(RAGDOLL_ATTRIBUTE, workspace:GetServerTimeNow() + RAGDOLL_TIME)
	end
end

function HotPotatoTorch.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas")
	local folder = Instance.new("Folder")
	folder.Name = "HotPotatoTorch"
	folder.Parent = arenas or workspace

	local torches: { Torch } = {}
	local savedSpeed: { [Player]: number } = {}
	local out: { [Player]: boolean } = {}
	local winners: { Player } = {}
	local connection: RBXScriptConnection? = nil
	local tiled: Floor? = nil
	local doors: { DoorInfo } = {}
	local columns: { Column } = {}
	local throwConnection: RBXScriptConnection? = nil
	local usedThrow: { [Player]: boolean } = {} -- each player gets one throw per round
	local holdInBox = false -- true while players are kept in the Emperor's Box during the opening

	local function alivePlayers(): { Player }
		local list = {}
		for _, player in ipairs(ctx.GetAlive()) do
			if not out[player] and getRoot(player) then
				table.insert(list, player)
			end
		end
		return list
	end

	-- ===== Studio test players =====
	-- A bot hops from column to column: it waits a moment, picks a standing neighbour it can jump to, runs
	-- at it and jumps at the edge. Holding a torch it heads for the nearest player to pass it on; with a
	-- torch near it runs away; on a column that is giving way it leaves at once.
	type Mind = { target: Column?, from: Column?, waitUntil: number }
	local botMind: { [any]: Mind } = {}

	local function columnUnder(pos: Vector3): Column?
		for _, col in ipairs(columns) do
			if col.state ~= "gone" and pos.Y > col.y - 1 then
				local dx, dz = pos.X - col.x, pos.Z - col.z
				local inside = if col.dais
					then dx * dx + dz * dz <= (DAIS_SIZE / 2) ^ 2
					else math.abs(dx) <= COLUMN_SIZE / 2 + 0.3 and math.abs(dz) <= COLUMN_SIZE / 2 + 0.3
				if inside then
					return col
				end
			end
		end
		return nil
	end

	local function botStep(t: number)
		local holders: { [any]: boolean } = {}
		for _, torch in ipairs(torches) do
			if not torch.gone and torch.holder then
				holders[torch.holder] = true
			end
		end
		for _, bot in ipairs(ctx.GetAlive()) do
			if not TestBots.isBot(bot) or out[bot] then
				continue
			end
			local root = getRoot(bot)
			local humanoid = getHumanoid(bot)
			if not root or not humanoid then
				continue
			end
			local state = humanoid:GetState()
			if state == Enum.HumanoidStateType.Physics or humanoid.PlatformStand then
				continue -- thrown by a blast
			end
			local mind = botMind[bot]
			if not mind then
				mind = { target = nil, from = nil, waitUntil = t + 1 + math.random() * 2 }
				botMind[bot] = mind
			end
			local pos = root.Position
			local on = columnUnder(pos)
			local target = mind.target
			if
				target
				and (target.state ~= "up" or (on == target and (pos.X - target.x) ^ 2 + (pos.Z - target.z) ^ 2 < 6))
			then
				target = nil
				mind.target = nil
				mind.waitUntil = t + (if holders[bot] then 0.1 else 0.4 + math.random() * 2.2)
			end
			if not target and on then
				-- the nearest torch held by someone else, and the nearest player to hand a torch to
				local threat: Vector3? = nil
				local prey: Vector3? = nil
				local threatD, preyD = 45, math.huge
				for _, other in ipairs(alivePlayers()) do
					local otherRoot = if other ~= bot then getRoot(other) else nil
					if otherRoot then
						local d = (otherRoot.Position - pos).Magnitude
						if holders[other] and d < threatD then
							threat, threatD = otherRoot.Position, d
						elseif holders[bot] and not holders[other] and d < preyD then
							prey, preyD = otherRoot.Position, d
						end
					end
				end
				if on.state == "sinking" or prey or threat or t >= mind.waitUntil then
					local best: Column? = nil
					local bestScore = -math.huge
					for _, col in ipairs(columns) do
						local reach = if col.dais or on.dais then 24 else COLUMN_SPACING * 1.1
						local d = math.sqrt((col.x - on.x) ^ 2 + (col.z - on.z) ^ 2)
						if col ~= on and col.state == "up" and d <= reach and col.y - on.y <= COLUMN_STEP + 0.3 then
							local at = Vector3.new(col.x, pos.Y, col.z)
							local score = math.random() * 10
							if prey then
								score -= (at - prey).Magnitude
							elseif threat then
								score += (at - threat).Magnitude
							end
							score -= math.sqrt(col.x * col.x + col.z * col.z) * 0.08 -- drift toward the middle
							if score > bestScore then
								best, bestScore = col, score
							end
						end
					end
					if best then
						target = best
						mind.target = best
						mind.from = on
					else
						mind.waitUntil = t + 1
					end
				end
			end
			if target then
				local away = Vector3.new(target.x - pos.X, 0, target.z - pos.Z)
				local dir = if away.Magnitude > 0.1 then away.Unit else Vector3.zero
				humanoid:Move(dir)
				-- jump as it comes to the edge of the column it is leaving
				if on and on ~= target then
					local along = (pos.X - on.x) * dir.X + (pos.Z - on.z) * dir.Z
					local edge = if on.dais then DAIS_SIZE / 2 - 1.6 else COLUMN_SIZE / 2 - 1.4
					if along >= edge then
						humanoid.Jump = true
					end
				end
			elseif on then
				-- waiting: stay near the middle of the column
				local back = Vector3.new(on.x - pos.X, 0, on.z - pos.Z)
				humanoid:Move(if back.Magnitude > 2.5 then back.Unit else Vector3.zero)
			end
		end
	end

	local function holdsTorch(player: Player, except: Torch?): boolean
		for _, torch in ipairs(torches) do
			local busy = torch.holder == player or torch.flyingTo == player or torch.chaseTarget == player
			if not torch.gone and torch ~= except and busy then
				return true
			end
		end
		return false
	end

	local function setSpeed(player: Player, holding: boolean)
		local humanoid = getHumanoid(player)
		if not humanoid then
			return
		end
		if savedSpeed[player] == nil then
			savedSpeed[player] = humanoid.WalkSpeed
		end
		humanoid.WalkSpeed = if holding then HOLDER_SPEED else savedSpeed[player]
	end

	-- nearest player still in who isn't holding (or about to get) a torch
	local function nearestFree(from: Vector3, except: Player?): Player?
		local best: Player? = nil
		local bestDist = math.huge
		for _, player in ipairs(alivePlayers()) do
			if player ~= except and not holdsTorch(player) then
				local root = getRoot(player)
				if root then
					local d = (root.Position - from).Magnitude
					if d < bestDist then
						best, bestDist = player, d
					end
				end
			end
		end
		return best
	end

	local function startFuse(torch: Torch, now: number)
		torch.fuseStart = now
		torch.fuse = FUSE_MIN + math.random() * (FUSE_MAX - FUSE_MIN)
		torch.nextTick = now
	end

	local function sendTo(torch: Torch, player: Player, now: number)
		release(torch)
		torch.flyingTo = player
		torch.flyStart = now
		torch.thrown = false
		torch.flying = false
		torch.chasing = false
		torch.chaseTarget = nil
	end

	-- the holder throws the torch where they aim: it flies in an arc, and anyone it passes catches it.
	-- When it lands or hits something it chases the closest player. The fuse keeps running.
	local function throwTorch(player: Player, aim: Vector3, charge: number): boolean
		local now = os.clock()
		for _, torch in ipairs(torches) do
			if not torch.gone and torch.holder == player and torch.canThrow then
				if now - torch.caughtAt < CATCH_COOLDOWN then
					return false
				end
				local head = getHead(player)
				local root = getRoot(player)
				if not head or not root then
					return false
				end
				local dir = aim.Unit
				if Vector3.new(dir.X, 0, dir.Z).Magnitude < 0.05 then
					dir = root.CFrame.LookVector -- straight up or down: throw it forward instead
				elseif dir.Y < -0.6 then
					dir = Vector3.new(dir.X, -0.6, dir.Z).Unit -- not straight into your own feet
				end
				usedThrow[player] = true
				setSpeed(player, false)
				release(torch)
				torch.lastGiver = player
				torch.lastGiveAt = now
				torch.thrown = true
				torch.flying = true
				torch.chasing = false
				torch.chaseTarget = nil
				torch.thrower = player
				torch.flyFrom = head.Position + Vector3.new(0, HOVER_HEIGHT, 0)
				torch.flyVel = dir * (THROW_SPEED_MIN + (THROW_SPEED - THROW_SPEED_MIN) * charge)
					+ Vector3.new(0, THROW_LIFT, 0)
				torch.flyRange = THROW_RANGE_MIN + (THROW_RANGE - THROW_RANGE_MIN) * charge
				torch.flyTime = THROW_TIME_MIN + (THROW_TIME_MAX - THROW_TIME_MIN) * charge
				torch.flyStart = now
				torch.model:PivotTo(CFrame.new(torch.flyFrom) * CFrame.Angles(0, 0, math.pi / 2))
				return true
			end
		end
		return false
	end

	local function giveTo(torch: Torch, player: Player, now: number)
		local previous = torch.holder
		if attach(torch, player) then
			if previous then
				setSpeed(previous, false)
				torch.lastGiver = previous
				torch.lastGiveAt = now
			end
			setSpeed(player, true)
			torch.caughtAt = now
			if usedThrow[player] then
				-- already used their one throw this round: no button (stops spamming it away)
				torch.canThrow = false
				setThrowButton(player, false)
			end
		end
	end

	local function removeTorch(torch: Torch)
		if torch.holder then
			setSpeed(torch.holder, false)
		end
		torch.gone = true
		torch.model:Destroy()
	end

	local function wantedTorches(): number
		return math.max(1, math.floor(#alivePlayers() / PLAYERS_PER_TORCH))
	end

	local function activeTorches(): number
		local n = 0
		for _, torch in ipairs(torches) do
			if not torch.gone then
				n += 1
			end
		end
		return n
	end

	local function newTorch(now: number)
		local torch = makeTorch(folder, Vector3.new(0, 14, 0)) -- lit from the brazier on the altar
		table.insert(torches, torch)
		local target = nearestFree(torch.head.Position, nil)
		if target then
			sendTo(torch, target, now)
		else
			removeTorch(torch)
		end
	end

	-- the fuse: ticks faster and the flame grows as it burns down; returns how far it has burned (0 to 1)
	local function burnFuse(torch: Torch, t: number): number
		local progress = math.clamp((t - torch.fuseStart) / math.max(torch.fuse, 0.01), 0, 1)
		local left = math.max(0, torch.fuse - (t - torch.fuseStart))
		torch.fire.Size = 3 + progress * 7
		torch.light.Range = 10 + progress * 10
		-- nothing shows how long is left: the ticking starts slow and speeds up all the way to the blast
		if t >= torch.nextTick then
			torch.tick.PlaybackSpeed = 0.9 + progress * 0.9
			torch.tick:Play()
			torch.nextTick = t + math.min(left + 0.01, 0.07 + 1.0 * (1 - progress) ^ 1.6)
		end
		-- the holder glows, pulsing faster and brighter as the fuse runs down
		local character = torch.holder and torch.holder.Character
		torch.glow.Adornee = character
		torch.glow.Enabled = character ~= nil
		if character then
			local pulse = 0.5 + 0.5 * math.sin(t * (4 + 14 * progress))
			torch.glow.FillTransparency = 0.8 - 0.45 * pulse * (0.4 + 0.6 * progress)
			torch.glow.OutlineTransparency = 0.5 * (1 - pulse)
			torch.glow.FillColor = FLAME:Lerp(Color3.fromRGB(255, 50, 20), progress)
		end
		return progress
	end

	-- pushes everyone near a blast (except the holder, who is thrown separately)
	local function pushNear(at: Vector3, except: Player?)
		for _, other in ipairs(alivePlayers()) do
			local otherRoot = getRoot(other)
			if other ~= except and otherRoot then
				local d = otherRoot.Position - at
				if d.Magnitude <= BLAST_RADIUS then
					local strength = 1 - d.Magnitude / BLAST_RADIUS
					local flat = Vector3.new(d.X, 0, d.Z)
					local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(1, 0, 0)
					local push = dir * (NEAR_KNOCK * (0.45 + 0.55 * strength))
					knock(other, push + Vector3.new(0, NEAR_LIFT * (0.6 + 0.4 * strength), 0))
				end
			end
		end
	end

	-- a torch still flying or chasing when its fuse runs out goes off where it is
	local function airFuse(torch: Torch, t: number): boolean
		if burnFuse(torch, t) < 1 then
			return false
		end
		local at = torch.head.Position
		boom(at, folder)
		pushNear(at, nil)
		ctx.SetStatus("BOOM! The torch went off in the air!")
		torch.flying = false
		torch.chasing = false
		torch.chaseTarget = nil
		if activeTorches() > wantedTorches() then
			removeTorch(torch)
		else
			local nextPlayer = nearestFree(at, nil)
			if nextPlayer then
				sendTo(torch, nextPlayer, t) -- drifts over and starts a fresh fuse
			else
				removeTorch(torch)
			end
		end
		return true
	end

	-- what a thrown torch can hit: everything except the torches and the players
	local flightRay = RaycastParams.new()
	flightRay.FilterType = Enum.RaycastFilterType.Exclude

	-- out: burn in the lava for a moment, then off to the Emperor's Box
	local function burnOut(player: Player, root: BasePart)
		out[player] = true
		setSpeed(player, false)
		local fire = Instance.new("Fire")
		fire.Name = "LavaFire"
		fire.Size = 8
		fire.Heat = 15
		fire.Parent = root
		task.delay(BURN_TIME, function()
			if fire.Parent then
				fire:Destroy()
			end
			if typeof(player) == "Instance" then
				player:SetAttribute(RAGDOLL_ATTRIBUTE, 0)
			end
			if ctx.IsAlive(player) then
				ctx.Eliminate(player)
			end
		end)
	end

	local ok, err = pcall(function()
		-- the sand is swapped for tiles so the 1st ring can fall
		tiled = buildTiledFloor(folder)
		-- everyone watches the opening from the Emperor's Box, and stays there until they are put on the
		-- columns (anyone who walks or falls out is put straight back)
		local lobby = workspace:FindFirstChild("Lobby")
		local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
		local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
		local seats: { [Player]: CFrame } = {}
		for _, player in ipairs(ctx.Players) do
			if ctx.IsAlive(player) then
				if boxSpot then
					seats[player] = boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2))
					ctx.Teleport(player, seats[player])
				else
					local angle = math.random() * math.pi * 2
					local r = SPAWN_MIN_R + math.random() * (SPAWN_MAX_R - SPAWN_MIN_R)
					local pos = Vector3.new(math.cos(angle) * r, floorY + 3, math.sin(angle) * r)
					ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
				end
			end
		end
		holdInBox = boxSpot ~= nil
		if boxSpot then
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
		for i = START_DELAY, 1, -1 do
			ctx.SetStatus("Something is stirring under the arena... " .. i)
			task.wait(1)
		end

		-- 1. the pit doors drop and slide apart
		setPitOpen(true)
		doors = doorInfos()
		ctx.SetStatus("The floor is opening!")
		moveTrapDoors(doors, true, 4)
		-- 2. the 1st sand ring crumbles into the lava in a wave
		local floor = tiled :: Floor
		floor.collapseInner()
		ctx.SetStatus("The ground is falling away!")
		task.wait(2.5)
		-- 3. stone columns rise out of the lava
		ctx.SetStatus("The altar of the flame rises from the lava!")
		columns = buildColumns(folder)
		-- an invisible wall all the way round the pit: nobody jumps (or is blown) from the columns to the sand
		local wallSegments = 48
		for i = 1, wallSegments do
			local a = (i - 0.5) / wallSegments * 2 * math.pi
			local at = Vector3.new(math.cos(a) * BARRIER_R, 12, math.sin(a) * BARRIER_R)
			local wall = part(
				folder,
				"PitBarrier",
				Vector3.new(2 * math.pi * BARRIER_R / wallSegments + 1, 120, 1),
				CFrame.lookAt(at, Vector3.new(0, 12, 0)),
				Color3.new(1, 1, 1),
				Enum.Material.SmoothPlastic
			)
			wall.Transparency = 1
			wall.CanCollide = true
			wall.CastShadow = false
		end
		moveColumns(columns, true, RISE_TIME)

		-- everyone onto the columns, one each (spread out)
		holdInBox = false
		local free = table.clone(columns)
		for _, player in ipairs(alivePlayers()) do
			if #free == 0 then
				free = table.clone(columns)
			end
			local col = table.remove(free, math.random(1, #free)) :: Column
			ctx.Teleport(player, CFrame.new(col.x, col.top + 3.5, col.z))
		end
		-- Studio test players: this game steers them itself (botStep, every frame), because their own
		-- wandering walks them off the columns. The goal only tells TestBots to leave them alone.
		TestBots.setGoal(function(bot: any, pos: Vector3): Vector3?
			bot._stuck = 0
			bot._detourUntil = 0
			if not botMind[bot] then
				local humanoid = getHumanoid(bot)
				if humanoid then
					humanoid:Move(Vector3.zero)
				end
			end
			return pos
		end)
		for i = 3, 1, -1 do
			ctx.SetStatus("Pass the torch! Don't fall in the lava!  " .. i)
			task.wait(1)
		end

		-- 4. the torch round
		-- throwing: TorchThrowClient fires this with the camera's look direction (checked here, never trusted)
		local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
		if not remote then
			remote = Instance.new("RemoteEvent")
			remote.Name = REMOTE_NAME
			remote.Parent = ReplicatedStorage
		end
		if remote and remote:IsA("RemoteEvent") then
			local gate = Remotes.gate(REMOTE_NAME)
			throwConnection = remote.OnServerEvent:Connect(function(player: Player, ...: any)
				local valid, dir, charge = gate:check(player, ...)
				if valid and ctx.IsAlive(player) and not out[player] then
					throwTorch(player, dir, if typeof(charge) == "number" then math.clamp(charge, 0, 1) else 0)
				end
			end)
		end

		local now = os.clock()
		for _ = 1, wantedTorches() do
			newTorch(now)
		end
		local startTime = now
		local done = false
		connection = RunService.Heartbeat:Connect(function(dt: number)
			if done then
				return
			end
			local t = os.clock()
			botStep(t)

			-- lava and sand checks
			for _, player in ipairs(alivePlayers()) do
				local root = getRoot(player)
				if root then
					local p = root.Position
					if p.Y < LAVA_TOUCH then
						burnOut(player, root)
					elseif p.Y < SAND_OUT_Y and Vector3.new(p.X, 0, p.Z).Magnitude > SAND_OUT_R then
						out[player] = true
						setSpeed(player, false)
						ctx.Eliminate(player)
					end
				end
			end

			for _, torch in ipairs(torches) do
				if torch.gone then
					continue
				end
				if not torch.holder then
					torch.glow.Enabled = false
				end

				-- thrown: flying in an arc where the thrower aimed
				if torch.flying then
					local skip: { Instance } = {}
					for _, other in ipairs(torches) do
						if not other.gone then
							table.insert(skip, other.model)
						end
					end
					for _, player in ipairs(ctx.Players) do
						if player.Character then
							table.insert(skip, player.Character)
						end
					end
					flightRay.FilterDescendantsInstances = skip
					torch.flyVel -= Vector3.new(0, THROW_GRAVITY * dt, 0)
					local pos = torch.stick.Position
					local step = torch.flyVel * dt
					local hit = if step.Magnitude > 0.001 then workspace:Raycast(pos, step, flightRay) else nil
					local newPos = if hit then hit.Position - step.Unit * 1.5 else pos + step
					torch.model:PivotTo(CFrame.new(newPos) * CFrame.Angles(t * 15, t * 9, math.pi / 2))
					-- anyone it flies past catches it (not the thrower)
					local catcher: Player? = nil
					for _, other in ipairs(alivePlayers()) do
						if other ~= torch.thrower and not holdsTorch(other, torch) then
							local r = getRoot(other)
							local h = getHead(other)
							local close = (r and (r.Position - newPos).Magnitude <= CATCH_RADIUS)
								or (h and (h.Position - newPos).Magnitude <= CATCH_RADIUS)
							if close then
								catcher = other
								break
							end
						end
					end
					if catcher then
						giveTo(torch, catcher, t) -- the fuse keeps running
					elseif
						hit
						or (newPos - torch.flyFrom).Magnitude >= torch.flyRange
						or t - torch.flyStart > torch.flyTime
						or newPos.Y < floorY - 4
					then
						torch.flying = false
						torch.chasing = true
						torch.chaseStart = t
					end
					if torch.holder == nil then
						airFuse(torch, t)
					end
					continue
				end

				-- landed from a throw: chases whoever is closest (the thrower too, after a moment)
				if torch.chasing then
					local pos = torch.stick.Position
					local throwerOk = t - torch.lastGiveAt >= NO_PASS_BACK
					local target: Player? = nil
					local targetHead: BasePart? = nil
					local best = math.huge
					for _, other in ipairs(alivePlayers()) do
						if (other ~= torch.thrower or throwerOk) and not holdsTorch(other, torch) then
							local h = getHead(other)
							if h then
								local d = (h.Position - pos).Magnitude
								if d < best then
									target, targetHead, best = other, h, d
								end
							end
						end
					end
					torch.chaseTarget = target
					if target and targetHead then
						local goal = targetHead.Position + Vector3.new(0, HOVER_HEIGHT, 0)
						local speed = math.min(CHASE_SPEED_MAX, CHASE_SPEED + (t - torch.chaseStart) * CHASE_SPEEDUP)
						local d = goal - pos
						local newPos = if d.Magnitude <= speed * dt then goal else pos + d.Unit * speed * dt
						torch.model:PivotTo(
							CFrame.new(newPos) * CFrame.Angles(0, t * 8, 0) * CFrame.Angles(0, 0, math.pi / 2)
						)
						if (goal - newPos).Magnitude < CHASE_GRAB then
							giveTo(torch, target, t) -- the fuse keeps running
							continue
						end
					else
						-- nobody to chase yet: hang in the air, burning
						local bob = math.sin(t * 5) * 0.03
						torch.model:PivotTo(torch.model:GetPivot() * CFrame.new(0, bob, 0))
					end
					airFuse(torch, t)
					continue
				end

				-- drifting toward a player
				local target = torch.flyingTo
				if target then
					local head = if ctx.IsAlive(target) and not out[target] then getHead(target) else nil
					if not head then
						local nextPlayer = nearestFree(torch.head.Position, target)
						if nextPlayer then
							local keepFuse = torch.thrown
							sendTo(torch, nextPlayer, t)
							torch.thrown = keepFuse
						else
							removeTorch(torch)
						end
						continue
					end
					-- on its way to the next player with the fuse still burning (its holder went out, or it was
					-- thrown): it keeps ticking the whole way, and goes off in the air if the fuse runs out
					if torch.thrown and airFuse(torch, t) then
						continue
					end
					local goal = head.Position + Vector3.new(0, HOVER_HEIGHT, 0)
					local pos = torch.stick.Position
					local pull = if torch.thrown then FLY_PULL * 1.75 else FLY_PULL
					local newPos = pos + (goal - pos) * math.min(1, dt * pull)
					local spin = CFrame.Angles(0, t * (if torch.thrown then 12 else 4), 0)
					torch.model:PivotTo(CFrame.new(newPos) * spin * CFrame.Angles(0, 0, math.pi / 2))
					if (goal - newPos).Magnitude < 2 or t - torch.flyStart > FLY_TIME_MAX then
						local keepFuse = torch.thrown
						giveTo(torch, target, t)
						if not keepFuse then
							startFuse(torch, t) -- a fresh torch (or one after a blast) starts a new fuse
						end
					end
					continue
				end

				local holder = torch.holder
				local holderHead = holder and getHead(holder)
				if not holder or not holderHead or not ctx.IsAlive(holder) or out[holder] or not torch.stick.Parent then
					-- the holder is out or gone: drift to the next player, the fuse carries on
					local nextPlayer = nearestFree(torch.head.Position, holder)
					if nextPlayer then
						sendTo(torch, nextPlayer, t)
						torch.thrown = true -- keeps the fuse running
					else
						removeTorch(torch)
					end
					continue
				end

				-- the torch floats over the holder's head, slowly turning
				do
					local goal = holderHead.Position + Vector3.new(0, HOVER_HEIGHT, 0)
					local pos = torch.stick.Position
					local newPos = pos + (goal - pos) * math.min(1, dt * 15)
					local bob = math.sin(t * 5) * 0.25
					torch.model:PivotTo(
						CFrame.new(newPos + Vector3.new(0, bob, 0))
							* CFrame.Angles(0, t * 2, 0)
							* CFrame.Angles(0, 0, math.pi / 2)
					)
				end

				-- the fuse: ticks faster and the flame grows as it burns down
				local progress = burnFuse(torch, t)

				if progress >= 1 then
					-- BOOM: the blast throws the holder hard and pushes everyone near
					local at = torch.head.Position
					boom(at, folder)
					local holderRoot = getRoot(holder)
					setSpeed(holder, false)
					release(torch)
					if holderRoot then
						-- mostly outward toward the lava ring, a bit random
						local away = Vector3.new(holderRoot.Position.X, 0, holderRoot.Position.Z)
						local a = math.random() * math.pi * 2
						local dir = (if away.Magnitude > 1 then away.Unit else Vector3.zero) * 0.6
							+ Vector3.new(math.cos(a), 0, math.sin(a)) * 0.4
						dir = if dir.Magnitude > 0.01 then dir.Unit else Vector3.new(1, 0, 0)
						knock(holder, dir * HOLDER_KNOCK + Vector3.new(0, HOLDER_LIFT, 0))
					end
					pushNear(at, holder)
					for _, col in ipairs(columns) do
						if math.abs(col.x - at.X) <= BLAST_BREAK and math.abs(col.z - at.Z) <= BLAST_BREAK then
							sinkColumn(col, true)
						end
					end
					ctx.SetStatus("BOOM! " .. holder.DisplayName .. " got blasted!")
					if activeTorches() > wantedTorches() then
						removeTorch(torch) -- fewer players now: fewer torches
					else
						-- the torch drifts on to the nearest player who wasn't holding it
						local nextPlayer = nearestFree(at, holder)
						if nextPlayer then
							sendTo(torch, nextPlayer, t)
						else
							removeTorch(torch)
						end
					end
					continue
				end

				-- passing: touch someone without a torch to hand it over
				if t - torch.caughtAt >= CATCH_COOLDOWN then
					local root = getRoot(holder)
					if root then
						for _, other in ipairs(alivePlayers()) do
							if other ~= holder and not holdsTorch(other) then
								local backTooSoon = other == torch.lastGiver and t - torch.lastGiveAt < NO_PASS_BACK
								local otherRoot = getRoot(other)
								if otherRoot and not backTooSoon then
									local d = otherRoot.Position - root.Position
									local flat = Vector3.new(d.X, 0, d.Z).Magnitude
									if flat <= PASS_RANGE and math.abs(d.Y) <= PASS_HEIGHT then
										giveTo(torch, other, t)
										break
									end
								end
							end
						end
					end
				end
			end
		end)

		-- runs until one player is left (or nobody, in a solo game), or time runs out
		local nextStatus = 0
		local nextSink = SINK_START
		local sinkEvery = math.max(0.8, (ROUND_LIMIT - SINK_START - 20) / math.max(1, #columns))
		while true do
			task.wait(0.1)
			local alive = alivePlayers()
			local solo = ctx.StartCount < 2
			if (not solo and #alive <= 1) or #alive == 0 then
				break
			end
			local left = ROUND_LIMIT - (os.clock() - startTime)
			if left <= 0 then
				break
			end
			if activeTorches() == 0 then
				newTorch(os.clock())
			end
			-- the arena shrinks from the outside in: one of the outermost columns gives way at a time
			local elapsed = os.clock() - startTime
			if elapsed >= nextSink then
				nextSink += sinkEvery
				local standing: { Column } = {}
				for _, col in ipairs(columns) do
					if col.state == "up" and not col.dais then
						table.insert(standing, col)
					end
				end
				table.sort(standing, function(a, b)
					return a.x * a.x + a.z * a.z > b.x * b.x + b.z * b.z
				end)
				if #standing > 0 then
					sinkColumn(standing[math.random(1, math.min(4, #standing))], false)
				end
			end
			if os.clock() >= nextStatus then
				nextStatus = os.clock() + 1
				local names = {}
				for _, torch in ipairs(torches) do
					if not torch.gone and torch.holder then
						table.insert(names, torch.holder.DisplayName)
					end
				end
				local who = if #names > 0 then "Torch: " .. table.concat(names, ", ") else "The torch is on its way..."
				ctx.SetStatus(string.format("%s  |  %d left  |  %ds", who, #alive, math.ceil(left)))
			end
		end
		done = true

		winners = alivePlayers()
		if ctx.StartCount < 2 and #winners > 0 then
			ctx.SetStatus("You survived the torch!")
		elseif #winners == 1 then
			ctx.SetStatus(winners[1].DisplayName .. " survived the torch!")
		elseif #winners > 1 then
			ctx.SetStatus("Time's up! The survivors win!")
		else
			ctx.SetStatus("The lava got everyone!")
		end
		task.wait(2)
	end)
	holdInBox = false -- in case the round stopped early
	if not ok then
		warn("Hot Potato Torch error: " .. tostring(err))
	end

	-- stop the torches and put walk speeds back now; the arena resets after players are back in the box
	if connection then
		connection:Disconnect()
	end
	if throwConnection then
		throwConnection:Disconnect()
	end
	for _, player in ipairs(ctx.Players) do
		setThrowButton(player, false)
		if typeof(player) == "Instance" then
			player:SetAttribute(RAGDOLL_ATTRIBUTE, 0)
		end
	end
	for _, torch in ipairs(torches) do
		if not torch.gone then
			removeTorch(torch)
		end
	end
	for player, speed in pairs(savedSpeed) do
		local humanoid = player.Parent and getHumanoid(player)
		if humanoid then
			humanoid.WalkSpeed = speed
		end
	end

	task.delay(0.5, function()
		local reset, resetErr = pcall(function()
			if #columns > 0 then
				moveColumns(columns, false, 2)
			end
			if tiled then
				task.spawn(tiled.close, 3.5)
			end
			if #doors > 0 then
				moveTrapDoors(doors, false, 3.5)
			end
			if tiled then
				tiled.restore()
			end
			folder:Destroy()
		end)
		if not reset then
			warn("Hot Potato Torch cleanup error: " .. tostring(resetErr))
			if tiled then
				pcall(tiled.restore)
			end
			pcall(function()
				folder:Destroy()
			end)
			showDoors(doors, true)
			for _, d in ipairs(doors) do
				d.door:PivotTo(d.closed)
			end
		end
		setPitOpen(false)
	end)

	return winners
end

return HotPotatoTorch
