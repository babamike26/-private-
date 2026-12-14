--!strict
-- OlympusRoll (ModuleScript in ServerStorage > MiniGames)
-- Mount Olympus Ball Roll. Everyone watches from the Emperor's Box while the pit doors drop open and Mount
-- Olympus rises out of the lava: a rocky mountain with a temple on the summit and a marble track that spirals
-- down around it, then runs out across the pit onto the sand to a finish gate.
-- Everyone is shrunk and sealed inside a glass ball on the summit. 3, 2, 1, the gate drops and it's a race to
-- the bottom. Roll with the normal move controls (WASD / joystick / thumbstick); Space hops. On the way down
-- there are fallen columns to steer around, Zeus's spinning lightning bars, and gaps in the outer rail. Fall off
-- the track (or into the lava) and you're put back at your last checkpoint. First ball through the finish gate
-- wins; if nobody finishes in time, whoever got furthest down wins. Everyone is back to normal size afterwards.
--
-- How the balls work: each ball belongs to its player's computer (network owner), and OlympusBallClient
-- (StarterPlayerScripts) rolls it from the move controls, so it feels smooth. The shrunk character rides in the
-- middle of the ball (AlignPosition), standing upright, and doesn't collide with anything. There are no
-- RemoteEvents: the server only reads where each ball is. Progress along the track can only move forward a few
-- studs per check, so shortcuts and teleports don't count, and the finish is decided here on the server.
-- (Like ChariotDodge and HotPotatoTorch, this game opens the pit doors and closes them again in cleanup. It does
-- not touch the sand.)

local PhysicsService = game:GetService("PhysicsService")
local TestBots = require(game:GetService("ReplicatedStorage"):WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")

local OlympusRoll = {}
OlympusRoll.Name = "Mount Olympus Ball Roll"
OlympusRoll.Description =
	"Mount Olympus rises from the lava! Get shrunk into a ball and race down the mountain. First to the bottom wins!"

-- ===== round =====
local START_DELAY = 3 -- countdown in the Emperor's Box before the pit opens
local DOOR_TIME = 2.5 -- seconds for the pit doors to drop open
local RISE_TIME = 6 -- seconds for the mountain to rise out of the lava
local RISE_DEPTH = 135 -- the mountain starts this far down (fully under the lava)
local COUNTDOWN = 3 -- 3, 2, 1, GO on the summit
local ROUND_LIMIT = 150 -- seconds of racing before the furthest ball wins
local FINISH_GRACE = 12 -- after the winner finishes, the others get this long to finish too
local LAVA_Y = -34 -- a ball below this has fallen into the lava (the lava surface is at -40)
local OFF_GRACE = 0.8 -- seconds off the track before a ball is put back at its checkpoint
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
-- The track is a spiral (a helix) around the mountain: it leaves the summit at R_START and winds outward and
-- down TURNS times to R_END at Y_END, at an even slope. Then it runs straight on (along its last direction) over
-- the pit edge onto the sand, to the finish at R_FINISH, about in front of the Emperor's Box.
local Y_TOP = 70 -- summit (top of the track)
local Y_END = 2 -- bottom of the spiral and the final straight (the sand top is about 1)
local DISC_R = 22 -- summit platform radius
local TRACK_W = 16
local TRACK_T = 1.5 -- track thickness
local RAIL_H = 4.5 -- rails are taller than half a ball, so a ball can't bounce over them
local R_START = DISC_R + TRACK_W / 2 -- track centre where it leaves the summit
local R_END = 98 -- track centre at the bottom of the spiral (the pit wall is at about 109)
local R_FINISH = 124 -- the finish line, out on the sand
local TURNS = 2.75
local SEG_LEN = 4 -- studs between track samples
local BANK = math.rad(8) -- the spiral is banked: its outer edge is higher
local FINISH_ANGLE = math.rad(92) -- the finish is roughly in front of the Emperor's Box (+Z)

-- obstacles: placed between checkpoints (sample 15k + 7), so a put-back ball never lands on one
local COLUMN_EVERY = { 2, 3, 4, 5, 6, 7, 8 } -- checkpoint gaps that get a fallen column
local BAR_EVERY = { 10, 12, 14, 16 } -- checkpoint gaps that get a spinning lightning bar
local RAIL_GAP_EVERY = { 9, 11, 13, 15 } -- checkpoint gaps with a hole in the outer rail
local BAR_SPIN = 1.7 -- radians per second
local COLUMN_RADIUS = 1.8

local MARBLE = Color3.fromRGB(236, 232, 222)
local MARBLE_DARK = Color3.fromRGB(214, 208, 196)
local GOLD = Color3.fromRGB(212, 170, 60)
local ROCK_LOW = Color3.fromRGB(104, 96, 86)
local ROCK_HIGH = Color3.fromRGB(176, 170, 160)
local LIGHTNING = Color3.fromRGB(120, 220, 255)
local CLOUD = Color3.fromRGB(250, 250, 255)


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

-- Each door half is hinged on its outer edge (at the pit wall): the centre seam drops open, the door
-- swings down flat against the wall, then sinks into the lava. Closing plays it backwards.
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


-- ===== the track path =====
-- Returns the track centreline (top surface) as samples SEG_LEN apart: sample 1 is the middle of the summit,
-- sample 2 is where the track leaves the summit, helixEnd is the bottom of the spiral, the last is the finish.
type Path = { points: { Vector3 }, helixEnd: number, startAngle: number }

local function buildPath(): Path
	local sweep = 2 * math.pi * TURNS
	local straight = math.sqrt(R_FINISH * R_FINISH - R_END * R_END)
	local endAngle = FINISH_ANGLE - math.atan2(straight, R_END)
	local startAngle = endAngle - sweep

	-- fine steps along the spiral, measuring its length
	local fine: { Vector3 } = {}
	local lengths: { number } = {}
	local total = 0
	local steps = 4000
	for i = 0, steps do
		local t = i / steps
		local a = startAngle + sweep * t
		local r = R_START + (R_END - R_START) * t
		local p = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if i > 0 then
			total += (p - fine[#fine]).Magnitude
		end
		table.insert(fine, p)
		table.insert(lengths, total)
	end

	-- even samples along it, dropping at a steady slope from Y_TOP to Y_END
	local points: { Vector3 } = { Vector3.new(0, Y_TOP, 0) }
	local count = math.floor(total / SEG_LEN)
	local k = 1
	for s = 0, count do
		local want = total * s / count
		while k < #fine - 1 and lengths[k + 1] < want do
			k += 1
		end
		local span = lengths[k + 1] - lengths[k]
		local f = if span > 0 then (want - lengths[k]) / span else 0
		local p = fine[k]:Lerp(fine[k + 1], f)
		table.insert(points, Vector3.new(p.X, Y_TOP + (Y_END - Y_TOP) * (want / total), p.Z))
	end
	local helixEnd = #points

	-- the final straight: on along the last direction until the finish radius
	local last = points[helixEnd]
	local before = points[helixEnd - 1]
	local dir = Vector3.new(last.X - before.X, 0, last.Z - before.Z).Unit
	local p = last
	while Vector3.new(p.X, 0, p.Z).Magnitude < R_FINISH do
		p = p + dir * SEG_LEN
		table.insert(points, Vector3.new(p.X, Y_END, p.Z))
	end
	return { points = points, helixEnd = helixEnd, startAngle = startAngle }
end

-- the track's inner edge radius at a height (used to size the mountain under the spiral)
local function innerRadiusAt(path: Path, y: number): number
	if y >= Y_TOP then
		return DISC_R
	end
	for i = 2, path.helixEnd do
		local p = path.points[i]
		if p.Y <= y then
			return Vector3.new(p.X, 0, p.Z).Magnitude - TRACK_W / 2
		end
	end
	return R_END - TRACK_W / 2
end

local function horizontal(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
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

type Bar = { part: BasePart, post: BasePart, center: Vector3, phase: number }
type Mountain = {
	model: Model,
	root: BasePart, -- everything except the spinning bars is welded to this, so the mountain moves as one piece
	bars: { Bar },
	gate: { BasePart },
	spots: { Vector3 },
}

local function buildMountain(path: Path): Mountain
	local model = Instance.new("Model")
	model.Name = "MountOlympus"
	local points = path.points
	local bars: { Bar } = {}
	local gate: { BasePart } = {}

	-- the rocky mountain under the spiral: stacked rings, narrowing to the summit
	local y = -46
	while y < Y_TOP - 1 do
		local band = math.min(4, Y_TOP - 1 - y)
		local radius = math.max(DISC_R - 1, innerRadiusAt(path, y + band) - 1)
		local t = math.clamp((y + 46) / (Y_TOP + 46), 0, 1)
		local rock = cylinder(model, "Rock", radius, band, Vector3.new(0, y + band / 2, 0), ROCK_LOW:Lerp(ROCK_HIGH, t), Enum.Material.Rock)
		solid(rock)
		y += band
	end

	-- summit platform with a glass start wall, a gate facing the track, and temple columns
	local disc = cylinder(model, "Summit", DISC_R, 2, Vector3.new(0, Y_TOP - 1, 0), MARBLE, Enum.Material.Marble)
	solid(disc)
	local gateAngle = path.startAngle
	local gateHalf = (TRACK_W / 2) / DISC_R
	local wallCount = 36
	for i = 1, wallCount do
		local a = (i - 0.5) / wallCount * 2 * math.pi
		local diff = math.atan2(math.sin(a - gateAngle), math.cos(a - gateAngle))
		local pos = Vector3.new(math.cos(a) * (DISC_R + 0.4), Y_TOP + 3, math.sin(a) * (DISC_R + 0.4))
		local width = 2 * math.pi * (DISC_R + 0.4) / wallCount + 0.3
		local cf = CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
		if math.abs(diff) < gateHalf then
			-- the start gate: removed at GO
			local g = part(model, "StartGate", Vector3.new(width, 6, 0.8), cf, GOLD, Enum.Material.Glass)
			g.Transparency = 0.4
			solid(g)
			table.insert(gate, g)
		else
			local w = part(model, "SummitWall", Vector3.new(width, 6, 0.8), cf, Color3.fromRGB(200, 230, 255), Enum.Material.Glass)
			w.Transparency = 0.6
			solid(w)
		end
	end
	-- (only where the first loop of track has already moved out of their way)
	for i = 1, 9 do
		local a = gateAngle + math.rad(60) + (i - 1) / 8 * math.rad(260)
		local pos = Vector3.new(math.cos(a) * (DISC_R + 1.6), Y_TOP + 7, math.sin(a) * (DISC_R + 1.6))
		local col = cylinder(model, "TempleColumn", 1.2, 14, pos, MARBLE, Enum.Material.Marble)
		solid(col)
		cylinder(model, "ColumnCap", 1.7, 0.8, pos + Vector3.new(0, 7.4, 0), GOLD, Enum.Material.Metal)
	end

	-- start spots for the balls on the summit: rings around the middle
	local spots: { Vector3 } = {}
	for _, ring in ipairs({ { 0, 1 }, { 7, 6 }, { 13.5, 11 }, { 19, 15 } }) do
		local r, n = ring[1], ring[2]
		for i = 1, n do
			local a = gateAngle + math.pi + (i - 1) / n * 2 * math.pi
			table.insert(spots, Vector3.new(math.cos(a) * r, Y_TOP + BALL_SIZE / 2 + 0.3, math.sin(a) * r))
		end
	end

	-- an apron where the track leaves the gate (so balls coming out of the gate have floor under them)
	do
		local p2 = points[2]
		local tangent = horizontal(points[3] - p2).Unit
		local out = horizontal(p2).Unit
		local cf = CFrame.lookAt(p2 - Vector3.new(0, TRACK_T / 2, 0), p2 - Vector3.new(0, TRACK_T / 2, 0) + tangent)
		local apron = part(model, "Apron", Vector3.new(TRACK_W + 2, TRACK_T, TRACK_W + 4), cf, MARBLE, Enum.Material.Marble)
		solid(apron)
		-- rails behind and outside the apron
		local back = p2 - tangent * (TRACK_W / 2 + 2.5) + Vector3.new(0, RAIL_H / 2, 0)
		local backRail = part(model, "Rail", Vector3.new(TRACK_W + 2, RAIL_H, 1), CFrame.lookAt(back, back + tangent), MARBLE_DARK, Enum.Material.Marble)
		solid(backRail)
		local side = p2 + out * (TRACK_W / 2 + 1.5) - tangent * 2 + Vector3.new(0, RAIL_H / 2, 0)
		local sideRail = part(model, "Rail", Vector3.new(1, RAIL_H, TRACK_W + 2), CFrame.lookAt(side, side + tangent), MARBLE_DARK, Enum.Material.Marble)
		solid(sideRail)
	end

	-- the track: one banked marble segment per sample, with rails
	local function inSet(index: number, list: { number }): boolean
		local gap = math.floor(index / CHECKPOINT_EVERY)
		return table.find(list, gap) ~= nil
	end
	for i = 2, #points - 1 do
		local a, b = points[i], points[i + 1]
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
		local bank = if onSpiral then BANK else 0
		local up = (up0 * math.cos(bank) - side * math.sin(bank)).Unit
		local center = mid - up * (TRACK_T / 2)
		local cf = CFrame.lookAt(center, center + fu, up)
		local shade = if math.floor(i / 6) % 2 == 0 then MARBLE else MARBLE_DARK
		local floor = part(model, "Track", Vector3.new(TRACK_W, TRACK_T, len + 1.6), cf, shade, Enum.Material.Marble)
		solid(floor)

		local right = cf.RightVector
		local outSign = if right:Dot(side) > 0 then 1 else -1
		local railUp = up * (RAIL_H / 2 - TRACK_T / 2)
		-- outer rail (with a few gaps on the spiral)
		local gapHere = onSpiral and inSet(i, RAIL_GAP_EVERY) and (i % CHECKPOINT_EVERY >= 5 and i % CHECKPOINT_EVERY <= 9)
		if not gapHere then
			local pos = center + right * outSign * (TRACK_W / 2 + 0.5) + railUp
			local rail = part(model, "Rail", Vector3.new(1, RAIL_H, len + 1.6), CFrame.lookAt(pos, pos + fu, up), GOLD, Enum.Material.Marble)
			solid(rail)
		end
		-- inner rail (against the mountain), and both sides on the final straight; none right next to the
		-- summit, where the glass wall is the edge and the gate opens onto the track
		local pos = center - right * outSign * (TRACK_W / 2 + 0.5) + railUp
		if horizontal(pos).Magnitude > DISC_R + 2 then
			local inner = part(model, "Rail", Vector3.new(1, RAIL_H, len + 1.6), CFrame.lookAt(pos, pos + fu, up), MARBLE_DARK, Enum.Material.Marble)
			solid(inner)
		end

		-- obstacles, midway between checkpoints
		if onSpiral and i % CHECKPOINT_EVERY == 7 then
			local gap = math.floor(i / CHECKPOINT_EVERY)
			if table.find(COLUMN_EVERY, gap) then
				-- a fallen column lying across half the track (alternating inside and outside)
				local towardOut = if gap % 2 == 0 then 1 else -1
				local colLen = TRACK_W / 2 + 1
				local cpos = a + right * outSign * towardOut * (TRACK_W / 2 - colLen / 2 + 0.5) + up * COLUMN_RADIUS
				local col = part(
					model,
					"FallenColumn",
					Vector3.new(colLen, COLUMN_RADIUS * 2, COLUMN_RADIUS * 2),
					CFrame.lookAt(cpos, cpos + fu, up),
					MARBLE,
					Enum.Material.Marble,
					Enum.PartType.Cylinder
				)
				solid(col)
			elseif table.find(BAR_EVERY, gap) then
				-- Zeus's lightning bar: spins across the whole track around a post in the middle
				local barCenter = a + Vector3.new(0, 2.4, 0)
				local bar = part(model, "LightningBar", Vector3.new(TRACK_W - 1.5, 1.2, 1.2), CFrame.new(barCenter), LIGHTNING, Enum.Material.Neon)
				solid(bar)
				local post = cylinder(model, "LightningPost", 0.7, 3, a + Vector3.new(0, 1.2, 0), GOLD, Enum.Material.Metal)
				solid(post)
				local light = Instance.new("PointLight")
				light.Color = LIGHTNING
				light.Range = 14
				light.Brightness = 2
				light.Parent = bar
				table.insert(bars, { part = bar, post = post, center = barCenter, phase = gap * 1.3 })
			end
		end
	end

	-- the finish gate: two gold columns and a crossbar, with a chequered line
	do
		local last = points[#points]
		local prev = points[#points - 1]
		local fu = horizontal(last - prev).Unit
		local right = fu:Cross(Vector3.yAxis).Unit
		for _, s in ipairs({ -1, 1 }) do
			local pos = last + right * s * (TRACK_W / 2 + 2) + Vector3.new(0, 7, 0)
			local post = cylinder(model, "FinishPost", 1.2, 14, pos, GOLD, Enum.Material.Metal)
			solid(post)
		end
		local top = last + Vector3.new(0, 14.5, 0)
		part(model, "FinishBar", Vector3.new(TRACK_W + 6, 1.5, 1.5), CFrame.lookAt(top, top + fu), GOLD, Enum.Material.Metal)
		for k = 0, 7 do
			local x = -TRACK_W / 2 + (k + 0.5) * TRACK_W / 8
			local pos = last + right * x + Vector3.new(0, 0.05, 0)
			part(
				model,
				"FinishLine",
				Vector3.new(TRACK_W / 8, 0.1, 2),
				CFrame.lookAt(pos, pos + fu),
				if k % 2 == 0 then Color3.new(1, 1, 1) else Color3.new(0.1, 0.1, 0.1),
				Enum.Material.SmoothPlastic
			)
		end
	end

	-- clouds around the upper mountain (decoration only: nothing hits them)
	for i = 1, 9 do
		local a = i / 9 * 2 * math.pi + 0.3
		local r = 60 + (i % 3) * 12
		local pos = Vector3.new(math.cos(a) * r, 46 + (i % 4) * 6, math.sin(a) * r)
		local c = part(model, "Cloud", Vector3.new(26, 12, 20), CFrame.new(pos) * CFrame.Angles(0, a, 0), CLOUD, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		c.Transparency = 0.35
		c.CastShadow = false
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
	local m: Mountain = { model = model, root = root, bars = bars, gate = gate, spots = spots }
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

local function moveMountain(m: Mountain, up: boolean, seconds: number)
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		local t = i / steps
		local eased = t * t * (3 - 2 * t)
		placeMountain(m, if up then eased else 1 - eased)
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
	local barConnection: RBXScriptConnection? = nil
	local holdInBox = false

	local ok, err = pcall(function()
		setupCollisionGroups()
		local path = buildPath()
		local points = path.points
		local last = #points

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

		-- the mountain is built now, hidden under the lava, while the countdown runs
		local m = buildMountain(path)
		mountain = m
		m.model.Parent = folder
		for i = START_DELAY, 1, -1 do
			ctx.SetStatus("The gods are stirring under the arena... " .. i)
			task.wait(1)
		end

		-- 1. BOOM: the pit doors drop open
		explode(Vector3.new(0, floorY + 2, 0), folder)
		setPitOpen(true)
		doors = doorInfos()
		task.spawn(moveTrapDoors, doors, true, DOOR_TIME)
		ctx.SetStatus("BOOM! The pit is open!")
		task.wait(DOOR_TIME)

		-- 2. Mount Olympus rises out of the lava
		ctx.SetStatus("Mount Olympus is rising from the lava!")
		moveMountain(m, true, RISE_TIME)

		-- 3. everyone is shrunk into a ball on the summit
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

		-- 4. GO: the gate opens and the balls are let go
		for _, g in ipairs(m.gate) do
			g:Destroy()
		end
		local raceStart = os.clock()
		for _, r in ipairs(racers) do
			releaseBall(r)
		end
		ctx.SetStatus("GO!")

		-- Zeus's lightning bars spin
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
			if pos.Y < LAVA_Y then
				putBack(r, now)
				return
			end
			local onTrack = false
			if r.prog < 2.5 then
				-- still on the summit
				if horizontal(pos).Magnitude <= DISC_R + 2 and pos.Y > Y_TOP - 3 then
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
				if dh <= TRACK_W / 2 + 2.5 and dy > -2 and dy < 12 and dh < best then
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
								r.ball.Anchored = true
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
				moveMountain(mountain, false, 3)
			end
			folder:Destroy()
			if #doors > 0 then
				moveTrapDoors(doors, false, 3)
			end
		end)
		if not reset then
			warn("Mount Olympus Ball Roll cleanup error: " .. tostring(resetErr))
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

return OlympusRoll
