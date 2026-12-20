--!strict
-- BallSumo (ModuleScript in ServerStorage > MiniGames)
-- The pit doors slide open, the pit fills with lava to the brim and a round marble fighting platform rises
-- out of it on a column. Everyone is shrunk into a shield ball on the platform, in a ring, facing the
-- middle: a clear ball with a painted round shield and bronze boss on each side and bronze studs round it
-- (the same rolling balls as Mount Olympus Ball Roll). Roll into the others to knock them off.
-- Collisions: how hard a hit is depends on how fast the two balls were closing. When one was clearly the
-- faster, the slower ball is knocked back the way it was hit (along the faster ball's path) and lifted off
-- the floor, and the faster one only loses a little speed; when they were evenly matched both bounce
-- straight back. Every hit throws sparks; only hard hits make a sound, and not more than one at a time.
-- Left click is a dash: a burst of speed the way you are steering, then it recharges for 3 seconds.
-- The floor tips toward whichever side has more balls on it, so a crowd slides toward the edge. Now and
-- then a geyser of lava bursts up through the floor (the spot steams and glows first) and throws any ball
-- on it into the air.
-- The platform is built in rings of stone blocks. Every SHRINK_EVERY seconds the outermost ring breaks up:
-- its blocks drop into the lava one after another round the ring. Nothing warns of it but the blocks
-- starting to go. Fall into the lava and you're out. Last ball on the platform wins; at the time limit
-- everyone still on it wins. Afterwards the platform sinks back, the lava drains and the doors close.
-- The balls are rolled by OlympusBallClient (it switches on for any player with an "OlympusBall" ObjectValue):
-- move keys / joystick roll, Space hops. For a ball with the attribute "Sumo" it also works out the knock
-- of every hit on its own ball, at once, because each ball is simulated by its own player's computer.
-- Two balls grinding against each other throw a few sparks.

local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
local TestBots = require(game:GetService("ReplicatedStorage"):WaitForChild("TestBots")) -- Studio-only fake test players

local BallSumo = {}
BallSumo.Name = "Ball Sumo"
BallSumo.Description =
	"A platform rises from the lava! Roll your shield ball into the others and knock them off as it crumbles!"

-- round
local COUNTDOWN = 3
local DOOR_TIME = 4 -- the pit doors slide open
local RISE_TIME = 5 -- the platform comes up out of the pit
local ROUND_LIMIT = 120
local SHRINK_EVERY = 18
local SHRINK_TIME = 3 -- seconds for the break-up to travel all the way round a ring
local RADII = { 56, 45, 35, 26, 18, 11 } -- platform radius, ring by ring (the last is the centre disc)

-- platform
local TOP_ABOVE = 14 -- platform top above the arena floor
local THICK = 3
local SUNK = 62 -- how far down it starts, inside the pit
local START_R = 40 -- balls start in a ring this far from the centre
local PIT_R = 108.6
local PIT_LAVA_Y = -40

-- collisions
local HIT_RANGE = 0.9 -- balls this much further apart than touching still count as touching
local HIT_MIN_SPEED = 7 -- closing speed (studs per second) below which it is just a nudge
local HIT_COOLDOWN = 0.35 -- seconds before the same two balls can hit again
local KNOCK_BASE = 13 -- studs per second every real hit gives
local KNOCK_GAIN = 0.95 -- plus this share of the closing speed
local KNOCK_MAX = 70
local KNOCK_KEEP = 0.18 -- the share of the knock the faster ball feels, backwards
local EVEN_RATIO = 1.3 -- one ball counts as the faster when it was closing this many times quicker than the other
local KNOCK_LIFT = 0.2 -- upward speed for the loser, as a share of the knock
local TILT_MAX = 6 -- degrees the floor tips when every ball is on one edge
local TILT_RATE = 0.22 -- how quickly it follows the crowd (higher = snappier); slow, or it throws the balls
local TILT_DEAD = 0.22 -- a crowd this close to balanced does not tip the floor at all
local GEYSER_FIRST, GEYSER_EVERY = 10, 6 -- seconds: the first lava geyser, then roughly this often
local GEYSER_WARM = 1.1 -- seconds the spot steams and glows before the jet
local GEYSER_R = 6 -- a ball this close to the middle of the jet is thrown
local GEYSER_LIFT = 58 -- upward speed it gives
local GEYSER_PUSH = 24 -- and outward
local GEYSER_HEIGHT = 34
local BOT_DASH = 40 -- a Studio test player's dash
local BIG_HIT = 38 -- closing speed for the big ring and flash
local GRIND_EVERY = 0.12 -- seconds between bursts of sparks from two balls grinding together
local SOUND_HIT = 22 -- only hits at least this hard make a sound
local SOUND_GAP = 0.6 -- and no more often than this, however many balls are hitting

-- balls (same as Mount Olympus)
local SHRINK = 0.35
local BALL_SIZE = 5.5
local BALL_GROUP = "OlympusBall"
local RIDER_GROUP = "OlympusRider"
local BALL_COLORS = {
	Color3.fromRGB(150, 30, 30),
	Color3.fromRGB(30, 70, 150),
	Color3.fromRGB(40, 110, 60),
	Color3.fromRGB(200, 150, 40),
	Color3.fromRGB(110, 50, 130),
	Color3.fromRGB(190, 90, 30),
	Color3.fromRGB(30, 120, 120),
	Color3.fromRGB(230, 225, 210),
	Color3.fromRGB(70, 70, 76),
	Color3.fromRGB(150, 70, 90),
}

local MARBLE = Color3.fromRGB(236, 232, 222)
local TRAVERTINE = Color3.fromRGB(214, 200, 176)
local PORPHYRY = Color3.fromRGB(120, 50, 56)
local GOLD = Color3.fromRGB(212, 170, 60)
local BRONZE = Color3.fromRGB(160, 112, 56)
local LAVA = Color3.fromRGB(255, 100, 20)

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function cylinder(
	parent: Instance,
	name: string,
	radius: number,
	height: number,
	center: Vector3,
	color: Color3,
	mat: Enum.Material
): Part
	local p = block(
		parent,
		name,
		Vector3.new(height, radius * 2, radius * 2),
		CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		mat
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- ===== pit doors (copied from ChariotDodge): they drop a little and slide apart, hidden while open =====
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

-- ===== balls (copied from OlympusRoll so the two games stay independent) =====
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

-- the shield look: a painted round shield with a bronze rim and boss on each side of the ball, and bronze
-- studs round the middle. All of it is welded on, weightless and untouchable, so the ball rolls as before.
local function dressBall(ball: Part, color: Color3)
	local function piece(
		name: string,
		size: Vector3,
		rel: CFrame,
		tint: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = ball.CFrame * rel
		p.Color = tint
		p.Material = mat
		if shape then
			p.Shape = shape
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Massless = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CollisionGroup = RIDER_GROUP
		p.Parent = ball
		local w = Instance.new("WeldConstraint")
		w.Part0 = ball
		w.Part1 = p
		w.Parent = p
		return p
	end
	local half = BALL_SIZE / 2
	for _, side in ipairs({ -1, 1 }) do
		-- cylinders lie along X, so these discs face out to the sides
		piece(
			"ShieldRim",
			Vector3.new(0.3, 4.0, 4.0),
			CFrame.new(side * (half - 0.75), 0, 0),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		piece(
			"ShieldFace",
			Vector3.new(0.3, 3.5, 3.5),
			CFrame.new(side * (half - 0.6), 0, 0),
			color,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		piece(
			"ShieldRing",
			Vector3.new(0.3, 2.0, 2.0),
			CFrame.new(side * (half - 0.5), 0, 0),
			GOLD,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		piece(
			"ShieldBoss",
			Vector3.one * 1.3,
			CFrame.new(side * (half - 0.4), 0, 0),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	end
	for i = 1, 10 do
		local a = i / 10 * 2 * math.pi
		piece(
			"Stud",
			Vector3.one * 0.55,
			CFrame.new(0, math.cos(a) * (half - 0.05), math.sin(a) * (half - 0.05)),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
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
	gone: boolean,
}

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
	ball.Transparency = 0.62
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CustomPhysicalProperties = PhysicalProperties.new(1, 0.7, 0.25, 1, 1)
	ball.CollisionGroup = BALL_GROUP
	ball.Anchored = true
	-- facing the middle of the platform: the shields are on its left and right
	local facing = CFrame.lookAt(spot, Vector3.new(0, spot.Y, 0))
	ball.CFrame = facing
	ball:SetAttribute("Sumo", true) -- OlympusBallClient: do Ball Sumo collisions for this ball
	ball:SetAttribute("LookAt", Vector3.new(0, spot.Y, 0)) -- OlympusBallClient turns the camera this way once
	ball.Parent = parent
	dressBall(ball, color)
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
	character:PivotTo(facing)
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
	upright.CFrame = facing.Rotation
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
		gone = false,
	}
end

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

local function unmakeRacer(r: Racer)
	if r.gone then
		return
	end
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

-- ===== the platform =====
-- A centre disc and rings of stone blocks round it, all on a column. Everything keeps its place relative
-- to the platform top, so the whole thing can rise out of the pit and sink back.
type Platform = {
	parts: { BasePart },
	rel: { CFrame }, -- each part's place relative to the middle of the platform top
	rings: { { BasePart } }, -- rings[1] is the outermost
	y: number,
	tilt: CFrame, -- the floor tips; the column and its capital stay upright
	fixed: number, -- the first `fixed` parts do not tip
}

local function buildPlatform(parent: Instance): Platform
	local m = Instance.new("Model")
	m.Name = "Platform"
	m.Parent = parent
	local platform: Platform = { parts = {}, rel = {}, rings = {}, y = 0, tilt = CFrame.identity, fixed = 2 }
	local function add(p: BasePart, rel: CFrame): BasePart
		table.insert(platform.parts, p)
		table.insert(platform.rel, rel)
		return p
	end
	local upright = CFrame.Angles(0, 0, math.rad(90))
	local inner = RADII[#RADII]
	-- the column and its capital
	add(
		cylinder(m, "Column", 8, SUNK + 30, Vector3.zero, MARBLE, Enum.Material.Marble),
		CFrame.new(0, -THICK - 1.5 - (SUNK + 30) / 2, 0) * upright
	)
	add(
		cylinder(m, "Capital", inner - 0.6, 1.5, Vector3.zero, TRAVERTINE, Enum.Material.Marble),
		CFrame.new(0, -THICK - 0.75, 0) * upright
	)
	-- the centre disc with a gold sun in it
	add(
		cylinder(m, "Centre", inner, THICK, Vector3.zero, MARBLE, Enum.Material.Marble),
		CFrame.new(0, -THICK / 2, 0) * upright
	)
	local sun =
		add(cylinder(m, "Sun", 4.5, 0.1, Vector3.zero, GOLD, Enum.Material.Metal), CFrame.new(0, 0.05, 0) * upright)
	sun.CanCollide = false
	local eye = add(
		cylinder(m, "SunEye", 2, 0.1, Vector3.zero, PORPHYRY, Enum.Material.Marble),
		CFrame.new(0, 0.11, 0) * upright
	)
	eye.CanCollide = false
	-- the rings: stone blocks in two marbles, a band of red porphyry on every other ring
	for j = 1, #RADII - 1 do
		local outer, innerR = RADII[j], RADII[j + 1]
		local mid = (outer + innerR) / 2
		local depth = outer - innerR
		local count = math.max(8, math.ceil(2 * math.pi * mid / 11))
		local ring: { BasePart } = {}
		for i = 1, count do
			local a = (i - 0.5) / count * 2 * math.pi
			local at = Vector3.new(math.cos(a) * mid, -THICK / 2, math.sin(a) * mid)
			local tint = if (i + j) % 2 == 0 then MARBLE else TRAVERTINE
			if j % 2 == 0 and i % 4 == 0 then
				tint = PORPHYRY
			end
			local stone = block(
				m,
				"RingStone",
				Vector3.new(2 * math.pi * outer / count + 0.25, THICK, depth + 0.15),
				CFrame.new(),
				tint,
				Enum.Material.Marble
			)
			-- neighbouring stones overlap a little; each sits at its own (tiny) height so that no two tops lie
			-- in the same plane, which is what made the floor flicker
			local sink = Vector3.new(0, 0.03 * j + (if i % 2 == 0 then 0.05 else 0), 0)
			add(stone, CFrame.lookAt(at - sink, Vector3.new(0, at.Y - sink.Y, 0)))
			table.insert(ring, stone)
		end
		platform.rings[j] = ring
	end
	return platform
end

local function placePlatform(platform: Platform, y: number)
	platform.y = y
	local upright = CFrame.new(0, y, 0)
	local base = upright * platform.tilt
	local parts: { BasePart } = {}
	local cfs: { CFrame } = {}
	for i, p in ipairs(platform.parts) do
		if p.Parent and p.Anchored and not p:GetAttribute("Falling") then
			table.insert(parts, p)
			table.insert(cfs, (if i <= platform.fixed then upright else base) * platform.rel[i])
		end
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- a ring breaks up: its blocks drop one after another, the break travelling both ways round from one place
local function dropRing(ring: { BasePart })
	local n = #ring
	local start = math.random(1, n)
	for i, stone in ipairs(ring) do
		local steps = math.min((i - start) % n, (start - i) % n)
		task.delay(steps / math.max(1, n / 2) * SHRINK_TIME, function()
			if not stone.Parent then
				return
			end
			stone:SetAttribute("Falling", true)
			local from = stone.CFrame
			-- it lurches, then goes
			local t0 = os.clock()
			while os.clock() - t0 < 0.3 do
				stone.CFrame = from * CFrame.new(0, -0.5 * (os.clock() - t0) / 0.3 + (math.random() - 0.5) * 0.15, 0)
				RunService.Heartbeat:Wait()
			end
			stone.CanCollide = false
			local tilt = CFrame.Angles((math.random() - 0.5) * 1.2, 0, (math.random() - 0.5) * 1.2)
			t0 = os.clock()
			while os.clock() - t0 < 1.3 and stone.Parent do
				local k = (os.clock() - t0) / 1.3
				stone.CFrame = (from - Vector3.new(0, 0.5 + 60 * k * k, 0)) * CFrame.identity:Lerp(tilt, k)
				RunService.Heartbeat:Wait()
			end
			stone:Destroy()
		end)
	end
end

-- ===== the round =====
function BallSumo.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local top = floorY + TOP_ABOVE
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("BallSumo")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BallSumo"
	folder.Parent = arenas
	setupCollisionGroups()

	local platform = buildPlatform(folder)
	placePlatform(platform, top - SUNK)
	-- the pit fills with lava to the brim as the platform comes up
	local pitLava = cylinder(folder, "PitLava", PIT_R, 0.2, Vector3.new(0, PIT_LAVA_Y, 0), LAVA, Enum.Material.Neon)
	pitLava.CanCollide = false
	pitLava.CanQuery = false
	pitLava.Transparency = 1
	local lavaTop = PIT_LAVA_Y
	local function setPitLava(amount: number)
		lavaTop = PIT_LAVA_Y + (floorY - 0.7 - PIT_LAVA_Y) * amount
		local h = math.max(0.2, lavaTop - PIT_LAVA_Y)
		pitLava.Transparency = if amount > 0.01 then 0 else 1
		pitLava.Size = Vector3.new(h, PIT_R * 2, PIT_R * 2)
		pitLava.CFrame = CFrame.new(0, PIT_LAVA_Y + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	local function movePlatform(up: boolean, seconds: number)
		local t0 = os.clock()
		while true do
			local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
			local e = t * t * (3 - 2 * t)
			local amount = if up then e else 1 - e
			platform.tilt = CFrame.identity
			placePlatform(platform, top - SUNK * (1 - amount))
			setPitLava(amount)
			if t >= 1 then
				return
			end
			RunService.Heartbeat:Wait()
		end
	end

	local players = ctx.Players :: { Player }
	local racers: { [Player]: Racer } = {}
	local doors = doorInfos()
	local pitOpened = false
	local hitStep: RBXScriptConnection? = nil

	-- ===== effects =====
	local lastSound = 0
	local function sparks(at: Vector3, power: number)
		local holder = block(folder, "Hit", Vector3.one, CFrame.new(at), GOLD, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(255, 150, 40))
		e.LightEmission = 1
		e.Size = NumberSequence.new(0.9, 0.1)
		e.Lifetime = NumberRange.new(0.25, 0.6)
		e.Speed = NumberRange.new(14, 30 + power * 0.5)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 0
		e.Parent = holder
		e:Emit(math.floor(4 + power * 0.5))
		if power >= SOUND_HIT and os.clock() - lastSound >= SOUND_GAP then
			lastSound = os.clock()
			local clang = Instance.new("Sound")
			clang.SoundId = "rbxasset://sounds/collide.wav"
			clang.Volume = math.clamp(0.3 + power / 90, 0.3, 1)
			clang.PlaybackSpeed = 1.5 - math.clamp(power / 90, 0, 0.6)
			clang.RollOffMaxDistance = 300
			clang.Parent = holder
			clang:Play()
		end
		if power >= BIG_HIT then
			-- a big hit: a ring of light bursts out along the floor
			local ring = cylinder(folder, "HitRing", 1.5, 0.3, at, Color3.fromRGB(255, 225, 150), Enum.Material.Neon)
			ring.CanCollide = false
			ring.CanQuery = false
			ring.CastShadow = false
			task.spawn(function()
				local t0 = os.clock()
				while ring.Parent do
					local k = math.clamp((os.clock() - t0) / 0.35, 0, 1)
					ring.Size = Vector3.new(0.3, 3 + 22 * k, 3 + 22 * k)
					ring.Transparency = 0.3 + 0.7 * k
					if k >= 1 then
						break
					end
					RunService.Heartbeat:Wait()
				end
				ring:Destroy()
			end)
		end
		Debris:AddItem(holder, 1.5)
	end

	local function splash(at: Vector3)
		local holder =
			block(folder, "Splash", Vector3.one, CFrame.new(at.X, lavaTop + 1, at.Z), LAVA, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(Color3.fromRGB(255, 170, 50), Color3.fromRGB(150, 40, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(1.6, 0.2)
		e.Lifetime = NumberRange.new(0.6, 1.2)
		e.Speed = NumberRange.new(18, 36)
		e.Acceleration = Vector3.new(0, -60, 0)
		e.SpreadAngle = Vector2.new(35, 35)
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0
		e.Parent = holder
		e:Emit(30)
		Debris:AddItem(holder, 2)
	end

	-- ===== knockback =====
	-- Each ball is simulated by its own player's computer, and that computer works out the knock on its own
	-- ball the moment the hit happens (OlympusBallClient, sumoStep: the same rule and numbers as here), so
	-- there is no delay. The server does it only for the balls it simulates itself: the Studio test players'.
	local function knock(r: Racer, velocity: Vector3)
		if not r.gone and r.ball.Parent and TestBots.isBot(r.player) then
			r.ball:ApplyImpulse(velocity * r.ball.AssemblyMass)
		end
	end
	-- something other than a ball throws a ball (a geyser): a player's own computer is asked to apply it
	local knockIds: { [Player]: number } = {}
	local function throw(r: Racer, velocity: Vector3)
		if r.gone or not r.ball.Parent then
			return
		end
		if TestBots.isBot(r.player) then
			r.ball:ApplyImpulse(velocity * r.ball.AssemblyMass)
		else
			knockIds[r.player] = (knockIds[r.player] or 0) + 1
			r.ball:SetAttribute("Knock", velocity)
			r.ball:SetAttribute("KnockId", knockIds[r.player])
		end
	end

	-- ===== the floor tips toward the crowd =====
	-- The more balls on one side, the more the floor tips that way, so a crowd slides toward the edge.
	local tiltX, tiltZ = 0, 0 -- radians about the X and Z axes
	local function stepTilt(dt: number, radius: number)
		local sum = Vector3.zero
		local count = 0
		for _, r in pairs(racers) do
			if not r.gone and r.ball.Parent and r.ball.Position.Y > platform.y - 3 then
				sum += Vector3.new(r.ball.Position.X, 0, r.ball.Position.Z)
				count += 1
			end
		end
		local lean = if count > 0 then sum / count / math.max(radius, 1) else Vector3.zero -- 0 = balanced, 1 = all on the edge
		-- nothing while the crowd is near enough balanced, then more and more
		local amount = math.clamp((lean.Magnitude - TILT_DEAD) / (1 - TILT_DEAD), 0, 1)
		lean = if lean.Magnitude > 0.01 then lean.Unit * amount else Vector3.zero
		local angle = math.rad(TILT_MAX)
		-- the side the balls are on goes down: +X down is a turn about -Z, +Z down is a turn about +X
		local wantX, wantZ = lean.Z * angle, -lean.X * angle
		local k = math.min(1, dt * TILT_RATE)
		tiltX += (wantX - tiltX) * k
		tiltZ += (wantZ - tiltZ) * k
		platform.tilt = CFrame.Angles(tiltX, 0, tiltZ)
		placePlatform(platform, platform.y)
	end

	-- ===== lava geysers =====
	-- A jet of lava bursts up through the floor and throws any ball on it into the air and outward. The spot
	-- steams and glows for a moment first.
	local function geyser(radius: number)
		local spot: Vector3
		local targets: { Racer } = {}
		for _, r in pairs(racers) do
			if not r.gone and r.ball.Parent then
				table.insert(targets, r)
			end
		end
		if #targets > 0 and math.random() < 0.6 then
			local p = targets[math.random(1, #targets)].ball.Position
			spot = Vector3.new(p.X + math.random(-4, 4), 0, p.Z + math.random(-4, 4))
		else
			local a = math.random() * 2 * math.pi
			local d = math.sqrt(math.random()) * radius
			spot = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		end
		if spot.Magnitude > radius - 2 then
			spot = spot.Unit * (radius - 2)
		end
		local function surface(): Vector3
			return (CFrame.new(0, platform.y, 0) * platform.tilt * CFrame.new(spot)).Position
		end
		local vent = cylinder(
			folder,
			"GeyserVent",
			GEYSER_R * 0.7,
			0.12,
			surface() + Vector3.new(0, 0.1, 0),
			LAVA,
			Enum.Material.Neon
		)
		vent.CanCollide = false
		vent.CanQuery = false
		vent.CastShadow = false
		vent.Transparency = 0.6
		local steam = Instance.new("Smoke")
		steam.Color = Color3.fromRGB(230, 220, 210)
		steam.Opacity = 0.3
		steam.Size = 3
		steam.RiseVelocity = 10
		steam.Parent = vent
		local t0 = os.clock()
		while os.clock() - t0 < GEYSER_WARM do
			local k = (os.clock() - t0) / GEYSER_WARM
			vent.CFrame = CFrame.new(surface() + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
			vent.Transparency = 0.6 - 0.5 * k
			RunService.Heartbeat:Wait()
		end
		-- the jet
		local at = surface()
		local jet =
			cylinder(folder, "GeyserJet", GEYSER_R * 0.55, 1, at, Color3.fromRGB(255, 150, 40), Enum.Material.Neon)
		jet.CanCollide = false
		jet.CanQuery = false
		jet.CastShadow = false
		local fire = Instance.new("Fire")
		fire.Size = 14
		fire.Heat = 25
		fire.Parent = vent
		local light = Instance.new("PointLight")
		light.Color = LAVA
		light.Range = 40
		light.Brightness = 4
		light.Parent = vent
		for _, r in ipairs(targets) do
			if not r.gone and r.ball.Parent then
				local d = r.ball.Position - at
				local flat = Vector3.new(d.X, 0, d.Z)
				if flat.Magnitude <= GEYSER_R + BALL_SIZE / 2 and math.abs(d.Y) < 8 then
					local away = if flat.Magnitude > 0.5
						then flat.Unit
						elseif spot.Magnitude > 1 then spot.Unit
						else Vector3.xAxis
					throw(r, away * GEYSER_PUSH + Vector3.new(0, GEYSER_LIFT, 0))
				end
			end
		end
		t0 = os.clock()
		while os.clock() - t0 < 0.9 do
			local k = (os.clock() - t0) / 0.9
			local h = GEYSER_HEIGHT * math.min(1, k * 4) * (1 - math.max(0, k - 0.6) / 0.4)
			h = math.max(0.5, h)
			jet.Size = Vector3.new(h, GEYSER_R * 1.1 * (1 - 0.4 * k), GEYSER_R * 1.1 * (1 - 0.4 * k))
			jet.CFrame = CFrame.new(at + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
			jet.Transparency = 0.1 + 0.6 * math.max(0, k - 0.5) * 2
			RunService.Heartbeat:Wait()
		end
		jet:Destroy()
		vent:Destroy()
	end

	-- two balls grinding against each other (touching, but not a hit): a few sparks, no sound
	local lastGrind: { [string]: number } = {}
	local function grind(at: Vector3)
		local holder = block(folder, "Grind", Vector3.one, CFrame.new(at), GOLD, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 230, 150), Color3.fromRGB(255, 120, 30))
		e.LightEmission = 1
		e.Size = NumberSequence.new(0.5, 0.05)
		e.Lifetime = NumberRange.new(0.15, 0.4)
		e.Speed = NumberRange.new(8, 20)
		e.Acceleration = Vector3.new(0, -40, 0)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 0
		e.Parent = holder
		e:Emit(4)
		Debris:AddItem(holder, 0.6)
	end

	local lastHit: { [string]: number } = {}
	local released = false
	local function collide()
		local list: { Racer } = {}
		for _, r in pairs(racers) do
			if not r.gone and r.ball.Parent then
				table.insert(list, r)
			end
		end
		local now = os.clock()
		for i = 1, #list - 1 do
			local a = list[i]
			for j = i + 1, #list do
				local b = list[j]
				local d = b.ball.Position - a.ball.Position
				if d.Magnitude > BALL_SIZE + HIT_RANGE or d.Magnitude < 0.01 then
					continue
				end
				local n = d.Unit
				local va, vb = a.ball.AssemblyLinearVelocity, b.ball.AssemblyLinearVelocity
				local closing = (va - vb):Dot(n)
				local key = if a.player.UserId < b.player.UserId
					then a.player.UserId .. "_" .. b.player.UserId
					else b.player.UserId .. "_" .. a.player.UserId
				if closing < HIT_MIN_SPEED then
					if
						d.Magnitude <= BALL_SIZE + 0.35
						and (va - vb).Magnitude > 1.5
						and now - (lastGrind[key] or 0) >= GRIND_EVERY
					then
						lastGrind[key] = now
						grind(a.ball.Position + d / 2)
					end
					continue
				end
				if now - (lastHit[key] or 0) < HIT_COOLDOWN then
					continue
				end
				lastHit[key] = now
				-- who was doing the hitting: each ball's own speed toward the other
				local towardB = math.max(0, va:Dot(n))
				local towardA = math.max(0, -vb:Dot(n))
				local power = math.min(KNOCK_MAX, KNOCK_BASE + closing * KNOCK_GAIN)
				local flat = Vector3.new(n.X, 0, n.Z)
				flat = if flat.Magnitude > 0.1 then flat.Unit else n
				local fast, slow, fastV, away = a, b, va, flat
				if towardA > towardB then
					fast, slow, fastV, away = b, a, vb, -flat
				end
				if math.max(towardA, towardB) >= math.min(towardA, towardB) * EVEN_RATIO + 2 then
					-- one ball was clearly the faster: the slower one is knocked back the way it was hit (mostly
					-- along the faster ball's own path, a little along the line between them), and lifted;
					-- the faster one only loses some of its speed
					local travel = Vector3.new(fastV.X, 0, fastV.Z)
					local dir = if travel.Magnitude > 1 then (travel.Unit * 0.7 + away * 0.3).Unit else away
					knock(slow, dir * power + Vector3.new(0, power * KNOCK_LIFT, 0))
					knock(fast, -dir * power * KNOCK_KEEP)
				else
					-- evenly matched: both bounce straight back off each other
					knock(b, flat * power * 0.6 + Vector3.new(0, power * KNOCK_LIFT * 0.4, 0))
					knock(a, -flat * power * 0.6 + Vector3.new(0, power * KNOCK_LIFT * 0.4, 0))
				end
				sparks(a.ball.Position + d / 2, closing)
			end
		end
	end

	local botDash: { [any]: number } = {}
	-- Studio test players roll at the nearest ball (and dash at it now and then), and back toward the middle when they get near the edge
	local function steerBots(dt: number, radius: number)
		for _, r in pairs(racers) do
			if r.gone or not r.ball.Parent or not TestBots.isBot(r.player) then
				continue
			end
			local pos = r.ball.Position
			local flat = Vector3.new(pos.X, 0, pos.Z)
			local dir: Vector3? = nil
			if flat.Magnitude > radius - 7 then
				dir = -flat.Unit
			else
				local best = 60
				for _, other in pairs(racers) do
					if other ~= r and not other.gone and other.ball.Parent then
						local d = other.ball.Position - pos
						if d.Magnitude < best then
							best = d.Magnitude
							dir = Vector3.new(d.X, 0, d.Z)
						end
					end
				end
			end
			if not botDash[r.player] then
				botDash[r.player] = os.clock() + 4 + math.random() * 6 -- not all at once at the start
			end
			if dir and dir.Magnitude > 0.1 and dir.Magnitude < 22 and os.clock() >= botDash[r.player] then
				botDash[r.player] = os.clock() + 4 + math.random() * 5
				r.ball:ApplyImpulse(dir.Unit * r.ball.AssemblyMass * BOT_DASH)
			end
			if dir and dir.Magnitude > 0.1 then
				local v = r.ball.AssemblyLinearVelocity
				if Vector3.new(v.X, 0, v.Z).Magnitude < 34 then
					r.ball:ApplyImpulse(dir.Unit * r.ball.AssemblyMass * 42 * dt)
				end
			end
		end
	end

	local function knockOut(player: Player, why: string)
		local r = racers[player]
		if not r or r.gone then
			return
		end
		ctx.SetStatus(player.Name .. why)
		splash(r.ball.Position)
		unmakeRacer(r)
		if ctx.IsAlive(player) then
			ctx.Eliminate(player)
		end
	end

	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Something is coming up from below... " .. i)
			task.wait(1)
		end
		-- the floor slides open and the platform comes up out of the lava
		ctx.SetStatus("The floor is opening!")
		pitOpened = true
		setPitOpen(true)
		moveTrapDoors(doors, true, DOOR_TIME)
		ctx.SetStatus("The fighting platform rises from the lava!")
		movePlatform(true, RISE_TIME)
		-- everyone into a shield ball, in a ring, facing the middle
		for i, player in ipairs(players) do
			if ctx.IsAlive(player) then
				local a = (i - 1) / math.max(1, #players) * 2 * math.pi
				local spot = Vector3.new(math.cos(a) * START_R, top + BALL_SIZE / 2 + 0.2, math.sin(a) * START_R)
				local r = makeRacer(player, spot, BALL_COLORS[(i - 1) % #BALL_COLORS + 1], folder)
				if r then
					racers[player] = r
				else
					ctx.Eliminate(player)
				end
			end
		end
		for i = 3, 1, -1 do
			ctx.SetStatus("Shield Sumo! Knock everyone into the lava... " .. i)
			task.wait(1)
		end
		ctx.SetStatus("GO! Ram them off!")
		for _, r in pairs(racers) do
			releaseBall(r)
		end
		released = true
		local radius = RADII[1]
		hitStep = RunService.Heartbeat:Connect(function(dt: number)
			if released then
				collide()
				steerBots(dt, radius)
				stepTilt(dt, radius)
			end
		end)
		local t0 = os.clock()
		local ring = 1
		local nextShrink = SHRINK_EVERY
		local nextGeyser = GEYSER_FIRST
		local news, newsUntil = "", 0
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			-- the outermost ring breaks up and falls into the lava
			if ring < #RADII and t >= nextShrink then
				dropRing(platform.rings[ring])
				ring += 1
				radius = RADII[ring]
				nextShrink += SHRINK_EVERY
				news, newsUntil = "The edge is breaking away!", os.clock() + 3
			end
			if t >= nextGeyser then
				nextGeyser = t + GEYSER_EVERY * (0.6 + math.random() * 0.8)
				task.spawn(geyser, radius)
			end
			-- who has gone into the lava
			local left = 0
			for player, r in pairs(racers) do
				if not r.gone then
					if not ctx.IsAlive(player) or not r.ball.Parent then
						unmakeRacer(r)
					elseif r.ball.Position.Y < lavaTop + BALL_SIZE / 2 + 0.5 then
						knockOut(player, " went into the lava!")
						news, newsUntil = player.Name .. " went into the lava!", os.clock() + 2
					else
						left += 1
					end
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need then
				break
			end
			local msg = if os.clock() < newsUntil then news else "Ram them off!"
			ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_LIMIT - t))))
			task.wait(0.1)
		end
		for player, r in pairs(racers) do
			if not r.gone and ctx.IsAlive(player) then
				table.insert(winners, player)
			end
		end
	end)
	released = false
	if hitStep then
		hitStep:Disconnect()
	end
	if not ok then
		warn("Ball Sumo error: " .. tostring(err))
	end

	-- everyone back to normal size before the game loop moves them out
	for _, r in pairs(racers) do
		unmakeRacer(r)
	end
	-- then the platform sinks back into the pit with the lava and the doors close over it
	task.delay(0.5, function()
		movePlatform(false, 4)
		folder:Destroy()
		if pitOpened then
			moveTrapDoors(doors, false, 3.5)
			setPitOpen(false)
		end
	end)
	return winners
end

return BallSumo
