--!strict
-- ChariotRace.Chariot (child module of ChariotRace)
-- Builds a two-horse chariot (biga) and drives it. One simulation for players and bots, so both follow the
-- same rules: the driver only sets throttle (-1..1) and steer (-1..1) and can whip.
--
-- How it moves: the server keeps position, heading and speed for each chariot and moves its invisible Root
-- with a rigid AlignPosition + AlignOrientation. The server owns the physics (smooth replication, like the
-- Naval Battle ships). Every visible part is welded to Root, Massless and non-colliding. Horse legs, horse
-- bodies and wheels hang on Motor6Ds; ChariotRaceClient animates them on each client from the Root speed.
--
-- Players sit in a VehicleSeat: its ThrottleFloat (W/S) and SteerFloat (A/D) replicate to the server, so
-- keyboard, touch and gamepad work without a RemoteEvent. Bots set botThrottle and botGoal instead.
--
-- Contact: the track edges are walls (Track.HALF_WIDTH minus half a chariot). A glancing hit scrapes
-- speed off; a hard hit (CRASH_IMPACT) wrecks the chariot (naufragium) for WRECK_TIME seconds. Chariots
-- bump each other (two circles per chariot); a hard hit into another chariot's side wrecks that chariot.

local Track = require(script.Parent.Track)

local Chariot = {}

Chariot.MAX_SPEED = 72 -- studs per second at full throttle
Chariot.ACCEL = 20
Chariot.BRAKE = 50
Chariot.COAST = 10 -- slow-down per second with no throttle
Chariot.OVER_DRAG = 30 -- slow-down per second while above the current top speed
Chariot.TURN_LOW = 1.9 -- radians per second at low speed
Chariot.TURN_HIGH = 0.95 -- radians per second at top speed (turn radius ~76 studs: lift a little in the turns)
Chariot.HALF_WIDTH = 5 -- half the width of the chariot (two horses side by side)
Chariot.CRASH_IMPACT = 38 -- studs/s into a wall that wreck the chariot
Chariot.RAM_WRECK = 34 -- closing speed of a side hit that wrecks the chariot that is hit
Chariot.WRECK_TIME = 2.5
Chariot.GHOST_TIME = 1.5 -- after a wreck the chariot passes through others for this long
Chariot.WHIP_BOOST = 1.22 -- top speed multiplier while whipped
Chariot.WHIP_KICK = 6 -- instant speed gain
Chariot.WHIP_TIME = 2.2
Chariot.WHIP_COOLDOWN = 7
Chariot.FACTIONS = { -- the four circus factions (factiones)
	{ name = "Russata", color = Color3.fromRGB(190, 35, 35) },
	{ name = "Veneta", color = Color3.fromRGB(40, 95, 200) },
	{ name = "Prasina", color = Color3.fromRGB(45, 150, 70) },
	{ name = "Albata", color = Color3.fromRGB(235, 235, 230) },
}

local ROOT_HEIGHT = 1 -- Root centre above the sand
local CIRCLE_R = 4.5
local CIRCLE_OFFSET = 5 -- circle centres in front of / behind the pivot
local WOOD = Color3.fromRGB(120, 35, 30)
local GOLD = Color3.fromRGB(212, 175, 55)
local DARK = Color3.fromRGB(60, 45, 35)
local HORSE_COLORS = { Color3.fromRGB(110, 70, 40), Color3.fromRGB(235, 230, 220), Color3.fromRGB(40, 30, 25) }

export type Chariot = {
	model: Model,
	root: Part,
	seat: VehicleSeat,
	alignPos: AlignPosition,
	alignOri: AlignOrientation,
	dust: ParticleEmitter,
	hooves: Sound,
	floorY: number,
	name: string,
	color: Color3,
	driver: Player?,
	isBot: boolean,
	-- motion
	pos: Vector3, -- flat (y = 0)
	yaw: number,
	speed: number,
	-- input
	botThrottle: number,
	botGoal: Vector3?, -- bots steer toward this point every frame (set by the bot brain)
	throttle: number, -- last applied input (for bots and debugging)
	steer: number,
	-- race
	s: number,
	d: number,
	dist: number, -- distance raced (laps * Track.LENGTH + s); negative on the grid
	finished: boolean,
	finishTime: number?,
	place: number,
	wreckedUntil: number,
	ghostUntil: number,
	whipUntil: number,
	whipReadyAt: number,
	dusty: boolean,
	wrecks: number,
}

local function newPart(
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
	p.Anchored = true -- unanchored once welded
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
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

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

-- Motor6D from Root to `p`, pivoting at world CFrame `pivot`. kind/phase tell the client how to animate it.
local function motor(root: BasePart, p: BasePart, pivot: CFrame, kind: string, phase: number)
	local m = Instance.new("Motor6D")
	m.Name = "Anim"
	m.Part0 = root
	m.Part1 = p
	m.C0 = root.CFrame:ToObjectSpace(pivot)
	m.C1 = p.CFrame:ToObjectSpace(pivot)
	m:SetAttribute("Kind", kind)
	m:SetAttribute("Phase", phase)
	m.Parent = p
end

local function flatYaw(v: Vector3): number
	-- yaw whose LookVector (-sin, 0, -cos) points along v
	return math.atan2(-v.X, -v.Z)
end
Chariot.flatYaw = flatYaw

local function forwardOf(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end
Chariot.forwardOf = forwardOf

-- Builds a chariot at flat position `pos` facing `yaw`. isBot: true adds a charioteer figure (players sit instead).
function Chariot.new(
	parent: Instance,
	floorY: number,
	pos: Vector3,
	yaw: number,
	name: string,
	color: Color3,
	isBot: boolean
): Chariot
	local m = Instance.new("Model")
	m.Name = "Chariot"
	local base = CFrame.new(pos.X, floorY, pos.Z) * CFrame.Angles(0, yaw, 0)
	local function at(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end

	local root = newPart(m, "Root", Vector3.new(4, 1, 8), at(0, ROOT_HEIGHT, 0), color, Enum.Material.SmoothPlastic)
	root.Transparency = 1
	root.Massless = false
	m.PrimaryPart = root

	local statics: { BasePart } = {}
	local function static(p: BasePart): BasePart
		table.insert(statics, p)
		return p
	end
	-- cart (behind the horses, at +Z)
	local floor = static(newPart(m, "CartFloor", Vector3.new(6, 0.6, 5), at(0, 2.4, 6), WOOD, Enum.Material.WoodPlanks))
	static(newPart(m, "CartFront", Vector3.new(6, 3.6, 0.6), at(0, 4.5, 3.8), color, Enum.Material.WoodPlanks))
	static(newPart(m, "CartSideL", Vector3.new(0.5, 2.6, 4.6), at(-2.9, 4, 6), color, Enum.Material.WoodPlanks))
	static(newPart(m, "CartSideR", Vector3.new(0.5, 2.6, 4.6), at(2.9, 4, 6), color, Enum.Material.WoodPlanks))
	static(newPart(m, "CartRim", Vector3.new(6.4, 0.4, 0.8), at(0, 6.4, 3.8), GOLD, Enum.Material.Metal))
	static(newPart(m, "Axle", Vector3.new(8.2, 0.4, 0.4), at(0, 2.2, 7), DARK, Enum.Material.Wood))
	static(newPart(m, "Pole", Vector3.new(0.4, 0.4, 9), at(0, 3, -0.5), DARK, Enum.Material.Wood))
	for _, sx in ipairs({ -1, 1 }) do
		local wheel = newPart(
			m,
			"Wheel",
			Vector3.new(0.6, 4.4, 4.4),
			at(sx * 3.8, 2.2, 7),
			DARK,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		local hub = newPart(
			m,
			"WheelHub",
			Vector3.new(0.8, 1.2, 1.2),
			at(sx * 4.1, 2.2, 7),
			GOLD,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		motor(root, wheel, wheel.CFrame, "wheel", 0)
		weld(wheel, hub)
	end

	-- driver's seat (players sit here); bots get a charioteer figure instead
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = Vector3.new(2, 0.6, 2)
	seat.CFrame = at(0, 3, 6.4)
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanTouch = false -- players are seated by the server only
	seat.Massless = true
	seat.Transparency = 1
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.HeadsUpDisplay = false
	seat.Parent = m
	static(seat)
	if isBot then
		static(newPart(m, "DriverBody", Vector3.new(2, 2.6, 1.2), at(0, 5.3, 6.4), color, Enum.Material.Fabric))
		static(
			newPart(
				m,
				"DriverHead",
				Vector3.new(1.3, 1.3, 1.3),
				at(0, 7.3, 6.4),
				Color3.fromRGB(230, 190, 150),
				Enum.Material.SmoothPlastic
			)
		)
		static(newPart(m, "DriverHelmet", Vector3.new(1.5, 0.8, 1.5), at(0, 8.1, 6.4), GOLD, Enum.Material.Metal))
		static(newPart(m, "HelmetCrest", Vector3.new(0.3, 0.9, 1.6), at(0, 8.8, 6.4), color, Enum.Material.Fabric))
	end

	-- two horses (in front, at -Z)
	local horseColor = HORSE_COLORS[math.random(1, #HORSE_COLORS)]
	for hi, sx in ipairs({ -1, 1 }) do
		local x = sx * 2.2
		local side = if sx > 0 then 0.4 else 0
		local body =
			newPart(m, "HorseBody", Vector3.new(2.2, 2.6, 6), at(x, 5, -4), horseColor, Enum.Material.SmoothPlastic)
		motor(root, body, body.CFrame, "body", side)
		weld(
			body,
			newPart(
				m,
				"HorseNeck",
				Vector3.new(1.4, 3, 1.6),
				at(x, 7, -7.2) * CFrame.Angles(math.rad(-30), 0, 0),
				horseColor,
				Enum.Material.SmoothPlastic
			)
		)
		weld(
			body,
			newPart(m, "HorseHead", Vector3.new(1.3, 1.4, 3), at(x, 8.4, -8.8), horseColor, Enum.Material.SmoothPlastic)
		)
		weld(body, newPart(m, "HorsePlume", Vector3.new(0.4, 1.2, 0.8), at(x, 9.6, -8.2), color, Enum.Material.Fabric))
		weld(body, newPart(m, "Harness", Vector3.new(2.4, 0.5, 0.6), at(x, 5.6, -2.2), GOLD, Enum.Material.Metal))
		for _, lz in ipairs({ -6.4, -1.6 }) do
			for _, lx in ipairs({ -0.7, 0.7 }) do
				local leg = newPart(
					m,
					"HorseLeg",
					Vector3.new(0.6, 3.8, 0.6),
					at(x + lx, 1.9, lz),
					horseColor,
					Enum.Material.SmoothPlastic
				)
				-- rotary gallop: front and back pairs out of step, left and right slightly apart
				local phase = (if lz < -4 then 0 else math.pi * 0.9)
					+ (if math.abs(x + lx) > 2.2 then 0.35 else 0)
					+ (if hi == 2 then 0.2 else 0)
				motor(root, leg, leg.CFrame * CFrame.new(0, 1.9, 0), "leg", phase)
			end
		end
	end
	for _, p in ipairs(statics) do
		weld(root, p)
	end

	-- name label
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(160, 28)
	gui.StudsOffset = Vector3.new(0, 11, 4)
	gui.MaxDistance = 250
	gui.Adornee = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = name
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = root

	-- dust trail and hooves
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(215, 190, 140))
	dust.Size = NumberSequence.new(2, 6)
	dust.Transparency = NumberSequence.new(0.4, 1)
	dust.Lifetime = NumberRange.new(0.8, 1.4)
	dust.Rate = 30
	dust.Speed = NumberRange.new(2, 5)
	dust.SpreadAngle = Vector2.new(40, 40)
	dust.Enabled = false
	dust.Parent = floor
	local hooves = Instance.new("Sound")
	hooves.Name = "Hooves"
	hooves.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
	hooves.Looped = true
	hooves.PlaybackSpeed = 1.6
	hooves.Volume = 0
	hooves.RollOffMaxDistance = 200
	hooves.Parent = floor
	hooves:Play()

	-- rigid movers (server-owned)
	local att = Instance.new("Attachment")
	att.Name = "Mover"
	att.Parent = root
	local alignPos = Instance.new("AlignPosition")
	alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPos.Attachment0 = att
	alignPos.RigidityEnabled = true
	alignPos.Position = root.Position
	alignPos.Parent = root
	local alignOri = Instance.new("AlignOrientation")
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.Attachment0 = att
	alignOri.RigidityEnabled = true
	alignOri.CFrame = root.CFrame.Rotation
	alignOri.Parent = root

	m:SetAttribute("ChariotName", name)
	m.Parent = parent
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local s, d = Track.project(pos)
	return {
		model = m,
		root = root,
		seat = seat,
		alignPos = alignPos,
		alignOri = alignOri,
		dust = dust,
		hooves = hooves,
		floorY = floorY,
		name = name,
		color = color,
		driver = nil,
		isBot = isBot,
		pos = Vector3.new(pos.X, 0, pos.Z),
		yaw = yaw,
		speed = 0,
		botThrottle = 0,
		botGoal = nil,
		throttle = 0,
		steer = 0,
		s = s,
		d = d,
		dist = Track.delta(0, s),
		finished = false,
		finishTime = nil,
		place = 0,
		wreckedUntil = 0,
		ghostUntil = 0,
		whipUntil = 0,
		whipReadyAt = 0,
		dusty = false,
		wrecks = 0,
	}
end

function Chariot.isWrecked(c: Chariot, now: number): boolean
	return now < c.wreckedUntil
end

local function wreck(c: Chariot, now: number)
	if now < c.wreckedUntil or now < c.ghostUntil then
		return
	end
	c.wreckedUntil = now + Chariot.WRECK_TIME
	c.ghostUntil = c.wreckedUntil + Chariot.GHOST_TIME
	c.whipUntil = 0
	c.wrecks += 1
	c.dust:Emit(40)
end
Chariot.wreck = wreck

-- crack the whip: a short speed burst. Returns false if not ready.
function Chariot.whip(c: Chariot, now: number): boolean
	if now < c.whipReadyAt or now < c.wreckedUntil or c.finished then
		return false
	end
	c.whipUntil = now + Chariot.WHIP_TIME
	c.whipReadyAt = now + Chariot.WHIP_COOLDOWN
	c.speed += Chariot.WHIP_KICK
	c.dust:Emit(12)
	return true
end

-- advance one chariot by dt. locked: no throttle (countdown); the chariot still coasts.
function Chariot.step(c: Chariot, dt: number, now: number, locked: boolean)
	local throttle, steer = 0, 0
	if c.driver then
		throttle, steer = c.seat.ThrottleFloat, c.seat.SteerFloat
	else
		throttle = c.botThrottle
		local goal = c.botGoal
		if goal then
			-- same steering as BotKit.Senses.steer, every frame so bots don't weave between brain ticks
			local localDir = CFrame.new(c.pos) * CFrame.Angles(0, c.yaw, 0)
			local o = localDir:PointToObjectSpace(Vector3.new(goal.X, 0, goal.Z))
			steer = math.clamp(math.atan2(o.X, -o.Z) / (math.pi / 6), -1, 1)
		end
	end
	throttle = math.clamp(if throttle == throttle then throttle else 0, -1, 1)
	steer = math.clamp(if steer == steer then steer else 0, -1, 1)
	local wrecked = now < c.wreckedUntil
	if locked or wrecked then
		throttle = 0
	end
	if c.finished then
		throttle = math.min(throttle, 0.3)
	end
	c.throttle, c.steer = throttle, steer

	-- speed
	local top = Chariot.MAX_SPEED * (if now < c.whipUntil then Chariot.WHIP_BOOST else 1)
	local speed = c.speed
	if wrecked then
		speed = math.max(0, speed - Chariot.BRAKE * 2 * dt)
	elseif speed > top then
		speed = math.max(top, speed - Chariot.OVER_DRAG * dt)
	elseif throttle > 0 then
		speed = math.min(top, speed + Chariot.ACCEL * throttle * dt)
	elseif throttle < 0 then
		speed = math.max(0, speed + Chariot.BRAKE * throttle * dt)
	else
		speed = math.max(0, speed - Chariot.COAST * dt)
	end

	-- heading: slower turning at speed, and only a little when standing (so a stopped chariot can still line up)
	if not wrecked then
		local t = math.clamp(speed / Chariot.MAX_SPEED, 0, 1)
		local rate = Chariot.TURN_LOW + (Chariot.TURN_HIGH - Chariot.TURN_LOW) * t
		rate *= math.clamp(0.35 + speed / 12, 0.35, 1)
		c.yaw -= steer * rate * dt
	end
	local fwd = forwardOf(c.yaw)
	local pos = c.pos + fwd * speed * dt

	-- track edges are walls
	local s, d, tangent, normal = Track.project(pos)
	local limit = Track.HALF_WIDTH - Chariot.HALF_WIDTH
	if math.abs(d) > limit then
		local side = if d > 0 then 1 else -1
		local wallN = normal * side -- points into the wall
		pos -= normal * (d - side * limit)
		local into = fwd:Dot(wallN)
		local impact = speed * math.max(0, into)
		if impact > Chariot.CRASH_IMPACT and not wrecked then
			wreck(c, now)
		else
			speed *= 1 - 0.55 * math.clamp(impact / Chariot.CRASH_IMPACT, 0, 1)
		end
		-- slide along the wall
		if into > 0 then
			local along = fwd - wallN * into
			if along.Magnitude > 0.05 then
				c.yaw = flatYaw(along)
			end
		end
		s, d = Track.project(pos)
	end
	c.speed = speed
	c.pos = pos
	c.dist += Track.delta(c.s, s)
	c.s, c.d = s, d

	-- when a wreck ends, the chariot is set straight along the track
	if wrecked and now + dt >= c.wreckedUntil then
		c.yaw = flatYaw(tangent)
	end
end

-- pose the Root for this frame (wrecked chariots tip over on their side)
function Chariot.pose(c: Chariot, now: number)
	local cf = CFrame.new(c.pos.X, c.floorY + ROOT_HEIGHT, c.pos.Z) * CFrame.Angles(0, c.yaw, 0)
	if now < c.wreckedUntil then
		local t = 1 - (c.wreckedUntil - now) / Chariot.WRECK_TIME
		local tip = math.sin(math.clamp(t * 3, 0, 1) * math.pi / 2) * (1 - math.clamp((t - 0.8) * 5, 0, 1))
		cf *= CFrame.new(0, tip * 1.5, 0) * CFrame.Angles(0, 0, tip * math.rad(55))
	else
		cf *= CFrame.Angles(0, 0, c.steer * math.clamp(c.speed / Chariot.MAX_SPEED, 0, 1) * math.rad(4))
	end
	c.alignPos.Position = cf.Position
	c.alignOri.CFrame = cf.Rotation

	local dusty = c.speed > 15
	if dusty ~= c.dusty then
		c.dusty = dusty
		c.dust.Enabled = dusty
		c.hooves.Volume = if dusty then 0.7 else 0
	end
	-- a seated player can hand physics to their client; keep the server in charge
	pcall(function()
		if c.root:GetNetworkOwner() ~= nil then
			c.root:SetNetworkOwner(nil)
		end
	end)
end

-- push two overlapping chariots apart and trade speed. A hard hit into the side of a chariot wrecks it.
function Chariot.collide(a: Chariot, b: Chariot, now: number)
	if now < a.ghostUntil or now < b.ghostUntil then
		return
	end
	local delta = a.pos - b.pos
	if delta.Magnitude > 2 * (CIRCLE_OFFSET + CIRCLE_R) then
		return
	end
	local fa, fb = forwardOf(a.yaw), forwardOf(b.yaw)
	local bestOverlap, bestN = 0, Vector3.zero
	for _, oa in ipairs({ CIRCLE_OFFSET, -CIRCLE_OFFSET }) do
		for _, ob in ipairs({ CIRCLE_OFFSET, -CIRCLE_OFFSET }) do
			local pa, pb = a.pos + fa * oa, b.pos + fb * ob
			local v = pa - pb
			local dist = v.Magnitude
			local overlap = 2 * CIRCLE_R - dist
			if overlap > bestOverlap then
				bestOverlap = overlap
				bestN = if dist > 1e-3 then v / dist else (if delta.Magnitude > 1e-3 then delta.Unit else Vector3.xAxis)
			end
		end
	end
	if bestOverlap <= 0 then
		return
	end
	a.pos += bestN * bestOverlap / 2
	b.pos -= bestN * bestOverlap / 2
	local va, vb = fa * a.speed, fb * b.speed
	local closing = (vb - va):Dot(bestN) -- > 0 when they move into each other
	if closing <= 0 then
		return
	end
	-- side hit: the chariot whose heading is across the contact normal is the one hit in the side
	if closing > Chariot.RAM_WRECK then
		local sideA, sideB = math.abs(fa:Dot(bestN)), math.abs(fb:Dot(bestN))
		if sideB < 0.5 and sideA > sideB then
			wreck(b, now)
		elseif sideA < 0.5 and sideB > sideA then
			wreck(a, now)
		end
	end
	local va2 = va + bestN * closing * 0.6
	local vb2 = vb - bestN * closing * 0.6
	a.speed = math.max(0, va2:Dot(fa))
	b.speed = math.max(0, vb2:Dot(fb))
end

-- frees the driver (a seated character is welded to the seat)
function Chariot.unseat(c: Chariot)
	local occupant = c.seat.Occupant
	if occupant then
		occupant.Sit = false
	end
	local w = c.seat:FindFirstChild("SeatWeld")
	if w then
		w:Destroy()
	end
end

function Chariot.destroy(c: Chariot)
	Chariot.unseat(c)
	c.model:Destroy()
end

return Chariot
