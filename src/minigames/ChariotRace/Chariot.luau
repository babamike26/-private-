--!strict
-- ChariotRace.Chariot (child module of ChariotRace)
-- Builds a two-horse chariot (biga) and drives it. One simulation for players and bots, so both follow the
-- same rules: the driver only sets throttle (-1..1) and steer (-1..1) and can whip.
--
-- How it moves: the server keeps position, heading and speed for each chariot and moves its invisible Root
-- with a rigid AlignPosition + AlignOrientation. The server owns the physics (smooth replication, like the
-- Naval Battle ships). Every visible part is welded to Root, Massless and non-colliding. Horse legs, bodies,
-- necks, tails and the wheels hang on Motor6Ds (Kind = leg / body / neck / tail / wheel); ChariotRaceClient
-- animates them on each client from the Root speed.
--
-- Drivers stand in the car, welded to Root (Chariot.mount); there is no seat. ChariotRaceClient sends throttle
-- and steer (-1 .. 1) on the ChariotRaceDrive remote. Studio test players stand in the same way; Drivers
-- sets botThrottle and botGoal for them.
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
Chariot.WRECK_TIME = 2
Chariot.RESTART_SPEED = 24 -- a righted chariot rolls on at this speed, not from a standstill
Chariot.GHOST_TIME = 1.5 -- after a wreck the chariot passes through others for this long
Chariot.WHIP_BOOST = 1.22 -- top speed multiplier while whipped
Chariot.WHIP_KICK = 6 -- instant speed gain
Chariot.WHIP_TIME = 2.2
Chariot.WHIP_COOLDOWN = 1
-- The horses tire. Stamina runs 0 .. 1: a crack of the whip costs WHIP_COST, it comes back at STAMINA_REGEN a
-- second while the whip is not on (faster in a slipstream or off the throttle), and a spent team is slower.
Chariot.WHIP_COST = 0.24
Chariot.STAMINA_REGEN = 0.07
Chariot.STAMINA_REST = 0.04 -- extra while easing off (throttle under a half)
Chariot.TIRED_BELOW = 0.25 -- under this the top speed drops, by up to TIRED_LOSS at 0
Chariot.TIRED_LOSS = 0.07
-- The inside lane is the shorter way round, but a team cannot gallop as fast through the tighter turn: the top
-- speed goes with (radius / centre-line radius) ^ LANE_POWER. At 1 every lane would take the same time; at 0
-- (the old rule) the inside rail was more than twice as quick as the outside. At 0.7 the rail is about 15%
-- quicker than the middle of the track and the outside about 9% slower.
Chariot.LANE_POWER = 0.7
-- Slipstream: close behind another chariot the team runs a little faster and gets its wind back sooner.
Chariot.DRAFT_NEAR = 7
Chariot.DRAFT_FAR = 34
Chariot.DRAFT_WIDTH = 6.5
Chariot.DRAFT_BOOST = 1.05
Chariot.DRAFT_REGEN = 0.05
-- The further back in the field, the fresher the horses run: up to this much top speed for the last place.
Chariot.CATCH_UP = 0.05
Chariot.FACTIONS = { -- the four circus factions (factiones)
	{ name = "Russata", color = Color3.fromRGB(190, 35, 35) },
	{ name = "Veneta", color = Color3.fromRGB(40, 95, 200) },
	{ name = "Prasina", color = Color3.fromRGB(45, 150, 70) },
	{ name = "Albata", color = Color3.fromRGB(235, 235, 230) },
}

local ROOT_HEIGHT = 1 -- Root centre above the sand
local CAR_FLOOR_TOP = 3 -- top of the car's floor above the sand
local STAND_Z = 6.9 -- where the driver stands, behind the pivot
local STEER_EASE = 7 -- how fast the applied steering follows the input (per second)
local CIRCLE_R = 4.5
local CIRCLE_OFFSET = 5 -- circle centres in front of / behind the pivot
local WOOD = Color3.fromRGB(120, 35, 30)
local GOLD = Color3.fromRGB(212, 175, 55)
local DARK = Color3.fromRGB(60, 45, 35)
local WOOD_LIGHT = Color3.fromRGB(150, 105, 60)
local BRONZE = Color3.fromRGB(150, 105, 50)
local WHEEL_R = 2.6 -- ChariotRaceClient spins the wheels with the same radius
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
-- coat, mane and tail, muzzle, and the socks above the hooves
local HORSE_COATS = {
	{ body = rgb(120, 72, 40), mane = rgb(35, 26, 22), dark = rgb(70, 45, 30), sock = rgb(40, 30, 25) }, -- bay
	{ body = rgb(232, 228, 220), mane = rgb(200, 196, 188), dark = rgb(150, 145, 140), sock = rgb(215, 210, 202) }, -- grey
	{ body = rgb(42, 34, 30), mane = rgb(20, 16, 15), dark = rgb(28, 22, 20), sock = rgb(230, 225, 215) }, -- black, white socks
	{ body = rgb(160, 85, 40), mane = rgb(215, 175, 110), dark = rgb(110, 60, 32), sock = rgb(235, 228, 215) }, -- chestnut
	{ body = rgb(205, 165, 95), mane = rgb(240, 232, 215), dark = rgb(150, 115, 70), sock = rgb(240, 232, 215) }, -- palomino
}

export type Chariot = {
	model: Model,
	root: Part,
	riderWeld: WeldConstraint?,
	rider: Humanoid?,
	steerNow: number, -- the steering actually applied: eased toward the input so the chariot swings, not snaps
	lean: number,
	pitch: number,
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
	inThrottle: number, -- the driver's keys as their client sent them (ChariotRaceDrive)
	inSteer: number,
	inputAt: number,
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
	stamina: number,
	drafting: boolean,
	catchUp: number, -- 0 for the leader .. 1 for the last place (set by the race)
	shown: string, -- the horse state last written to the model for the clients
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

-- Builds a chariot at flat position `pos` facing `yaw`. isBot: its driver is a Studio test player, steered by
-- ChariotRace.Drivers (botThrottle, botGoal) instead of the remote.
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
	root.RootPriority = 127 -- stays the root of the assembly when a driver is welded on, so the server keeps the physics
	m.PrimaryPart = root

	local statics: { BasePart } = {}
	local function static(p: BasePart): BasePart
		table.insert(statics, p)
		return p
	end
	local function piece(
		name: string,
		size: Vector3,
		cf: CFrame,
		col: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		return static(newPart(m, name, size, cf, col, mat, shape)) :: Part
	end
	-- a thin straight bar from one point to another (local coordinates)
	local function bar(name: string, from: Vector3, to: Vector3, thick: number, col: Color3, mat: Enum.Material): Part
		local a, b = base * from, base * to
		return newPart(m, name, Vector3.new(thick, thick, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), col, mat)
	end

	-- ===== the car: a light racing chariot with a curved breastwork, open at the back =====
	local floor = piece("CartFloor", Vector3.new(6, 0.5, 5.2), at(0, 2.75, 6.3), WOOD, Enum.Material.WoodPlanks)
	piece("CartSill", Vector3.new(6.3, 0.35, 0.5), at(0, 2.75, 9), BRONZE, Enum.Material.Metal)
	local PANELS = 9
	for i = 1, PANELS do
		local a = math.rad(-80 + (i - 1) * 160 / (PANELS - 1))
		local h = 2.5 + 1.7 * math.cos(a) -- tallest at the front, sweeping down to the sides
		local cf = at(3.05 * math.sin(a), 0, 6.9 - 3.3 * math.cos(a)) * CFrame.Angles(0, -a, 0)
		piece(
			"CartPanel",
			Vector3.new(1.3, h, 0.4),
			cf * CFrame.new(0, 3 + h / 2, 0),
			color,
			Enum.Material.SmoothPlastic
		)
		piece("CartRim", Vector3.new(1.4, 0.4, 0.65), cf * CFrame.new(0, 3.1 + h, 0), GOLD, Enum.Material.Metal)
		piece("CartFoot", Vector3.new(1.4, 0.4, 0.6), cf * CFrame.new(0, 3.05, 0), BRONZE, Enum.Material.Metal)
		if i % 2 == 0 then
			piece(
				"CartStud",
				Vector3.new(0.5, 0.5, 0.5),
				cf * CFrame.new(0, 3 + h * 0.55, -0.25),
				GOLD,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
	end
	-- the faction's emblem on the bow: a gold sun disc with a laurel bar
	piece(
		"Emblem",
		Vector3.new(0.3, 2.3, 2.3),
		at(0, 5.3, 3.42) * CFrame.Angles(0, math.rad(90), 0),
		GOLD,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	piece(
		"EmblemCore",
		Vector3.new(0.4, 1.2, 1.2),
		at(0, 5.3, 3.38) * CFrame.Angles(0, math.rad(90), 0),
		color,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	-- hand rails sweeping back from the sides, and a faction pennant on a staff
	for _, sx in ipairs({ -1, 1 }) do
		static(
			bar(
				"HandRail",
				Vector3.new(sx * 3.0, 5.7, 6.4),
				Vector3.new(sx * 3.0, 4.2, 9),
				0.35,
				GOLD,
				Enum.Material.Metal
			)
		)
		static(
			bar(
				"RailPost",
				Vector3.new(sx * 3.0, 4.3, 8.9),
				Vector3.new(sx * 3.0, 3, 8.9),
				0.35,
				GOLD,
				Enum.Material.Metal
			)
		)
	end
	piece("Staff", Vector3.new(0.25, 6, 0.25), at(-2.95, 6.9, 8.9), DARK, Enum.Material.Wood)
	piece("StaffTip", Vector3.new(0.6, 0.6, 0.6), at(-2.95, 10.1, 8.9), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	piece("Pennant", Vector3.new(0.12, 1.5, 2.6), at(-2.95, 9, 10.3), color, Enum.Material.Fabric)
	piece("PennantTail", Vector3.new(0.12, 0.8, 1.2), at(-2.95, 9, 12.1), color, Enum.Material.Fabric)

	-- axle and two big spoked wheels
	piece("Axle", Vector3.new(9.2, 0.5, 0.5), at(0, WHEEL_R, 7), DARK, Enum.Material.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		local hubCf = at(sx * 4.1, WHEEL_R, 7)
		local wheel = newPart(
			m,
			"Wheel",
			Vector3.new(0.5, WHEEL_R * 2, WHEEL_R * 2),
			hubCf,
			DARK,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		motor(root, wheel, wheel.CFrame, "wheel", 0)
		local face = newPart(
			m,
			"WheelFace",
			Vector3.new(0.56, WHEEL_R * 2 - 0.9, WHEEL_R * 2 - 0.9),
			hubCf,
			WOOD_LIGHT,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		weld(wheel, face)
		for k = 0, 3 do
			local spoke = newPart(
				m,
				"Spoke",
				Vector3.new(0.64, WHEEL_R * 2 - 0.5, 0.36),
				hubCf * CFrame.Angles(k * math.pi / 4, 0, 0),
				BRONZE,
				Enum.Material.Metal
			)
			weld(wheel, spoke)
		end
		weld(
			wheel,
			newPart(m, "WheelHub", Vector3.new(1.1, 1.3, 1.3), hubCf, GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
		)
		weld(
			wheel,
			newPart(
				m,
				"HubSpike",
				Vector3.new(1.3, 0.4, 0.4),
				hubCf * CFrame.new(sx * 1, 0, 0),
				Color3.fromRGB(200, 200, 205),
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		)
	end

	-- pole and yoke
	static(bar("Pole", Vector3.new(0, 3, 3.6), Vector3.new(0, 5.9, -6), 0.45, DARK, Enum.Material.Wood))
	piece("Yoke", Vector3.new(6.6, 0.45, 0.6), at(0, 6.55, -5.9), DARK, Enum.Material.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		piece(
			"YokeCap",
			Vector3.new(0.7, 0.7, 0.7),
			at(sx * 3.4, 6.55, -5.9),
			GOLD,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	end

	-- ===== two horses (in front, at -Z), a matched pair =====
	local coat = HORSE_COATS[math.random(1, #HORSE_COATS)]
	for hi, sx in ipairs({ -1, 1 }) do
		local x = sx * 2.3
		local side = if sx > 0 then 0.4 else 0
		local function hp(
			name: string,
			size: Vector3,
			cf: CFrame,
			col: Color3,
			mat: Enum.Material?,
			shape: Enum.PartType?
		): Part
			return newPart(m, name, size, cf, col, mat or Enum.Material.SmoothPlastic, shape)
		end
		local body = hp("HorseBody", Vector3.new(2, 2.4, 4.4), at(x, 5.1, -4), coat.body)
		motor(root, body, body.CFrame, "body", side)
		weld(body, hp("HorseChest", Vector3.new(2.25, 2.8, 1.7), at(x, 5.25, -6.3), coat.body))
		weld(body, hp("HorseHaunch", Vector3.new(2.3, 2.9, 1.9), at(x, 5.2, -1.8), coat.body))
		weld(body, hp("HorseBelly", Vector3.new(1.7, 0.6, 3.4), at(x, 3.75, -4), coat.body))
		-- neck and head nod on their own joint
		local neckCf = at(x, 7.2, -7.25) * CFrame.Angles(math.rad(-34), 0, 0)
		local neck = hp("HorseNeck", Vector3.new(1.3, 3.5, 1.6), neckCf, coat.body)
		motor(body, neck, at(x, 6, -6.5), "neck", side)
		local headCf = at(x, 8.75, -8.95) * CFrame.Angles(math.rad(-24), 0, 0)
		weld(neck, hp("HorseHead", Vector3.new(1.15, 1.35, 2.3), headCf, coat.body))
		weld(neck, hp("HorseMuzzle", Vector3.new(0.95, 0.95, 1), headCf * CFrame.new(0, -0.1, -1.5), coat.dark))
		for _, ex in ipairs({ -0.35, 0.35 }) do
			weld(neck, hp("HorseEar", Vector3.new(0.25, 0.65, 0.3), headCf * CFrame.new(ex, 0.9, 0.75), coat.body))
			weld(
				neck,
				hp(
					"HorseEye",
					Vector3.new(0.12, 0.25, 0.3),
					headCf * CFrame.new(ex * 1.7, 0.2, -0.2),
					Color3.fromRGB(20, 16, 14)
				)
			)
		end
		weld(neck, hp("HorseMane", Vector3.new(0.4, 3.6, 0.7), neckCf * CFrame.new(0, 0.1, 1), coat.mane))
		weld(neck, hp("HorseForelock", Vector3.new(0.4, 0.5, 0.9), headCf * CFrame.new(0, 0.85, 0.2), coat.mane))
		weld(
			neck,
			hp("Bridle", Vector3.new(1.25, 0.25, 0.3), headCf * CFrame.new(0, 0.1, -0.7), GOLD, Enum.Material.Metal)
		)
		weld(
			neck,
			hp("BridleBrow", Vector3.new(1.25, 0.25, 0.3), headCf * CFrame.new(0, 0.55, 0.6), GOLD, Enum.Material.Metal)
		)
		weld(
			neck,
			hp("HorsePlume", Vector3.new(0.4, 1.5, 1), headCf * CFrame.new(0, 1.6, 0.5), color, Enum.Material.Fabric)
		)
		-- tail streams out behind at speed
		local tail = hp(
			"HorseTail",
			Vector3.new(0.55, 3.2, 0.6),
			at(x, 4.6, -0.35) * CFrame.Angles(math.rad(-18), 0, 0),
			coat.mane
		)
		motor(body, tail, at(x, 6.1, -0.85), "tail", side)
		-- tack in the faction's colour
		weld(body, hp("BreastCollar", Vector3.new(2.35, 0.7, 0.45), at(x, 5.6, -7.2), color, Enum.Material.Fabric))
		weld(body, hp("CollarBoss", Vector3.new(0.7, 0.7, 0.3), at(x, 5.6, -7.45), GOLD, Enum.Material.Metal))
		weld(body, hp("Girth", Vector3.new(2.12, 2.52, 0.45), at(x, 5.1, -5), GOLD, Enum.Material.Metal))
		weld(body, hp("SaddleCloth", Vector3.new(2.14, 0.25, 2.2), at(x, 6.33, -3.7), color, Enum.Material.Fabric))
		weld(body, hp("SaddleTrim", Vector3.new(2.2, 0.27, 0.3), at(x, 6.33, -2.5), GOLD, Enum.Material.Metal))
		weld(
			body,
			hp("SaddleDrape", Vector3.new(0.15, 1.2, 2.2), at(x + sx * 1.02, 5.7, -3.7), color, Enum.Material.Fabric)
		)
		-- reins back to the driver
		weld(
			body,
			bar(
				"Rein",
				Vector3.new(x + sx * 0.3, 7.9, -8.4),
				Vector3.new(sx * 0.8, 6.9, 4.3),
				0.12,
				DARK,
				Enum.Material.Fabric
			)
		)
		for _, lz in ipairs({ -6.4, -1.7 }) do
			for _, lx in ipairs({ -0.7, 0.7 }) do
				local leg = hp("HorseLeg", Vector3.new(0.62, 3.9, 0.66), at(x + lx, 1.95, lz), coat.body)
				weld(leg, hp("HorseSock", Vector3.new(0.66, 0.9, 0.7), at(x + lx, 0.95, lz), coat.sock))
				weld(
					leg,
					hp(
						"HorseHoof",
						Vector3.new(0.74, 0.5, 0.82),
						at(x + lx, 0.25, lz - 0.05),
						Color3.fromRGB(35, 28, 24)
					)
				)
				-- rotary gallop: front and back pairs out of step, left and right slightly apart
				local phase = (if lz < -4 then 0 else math.pi * 0.9)
					+ (if math.abs(x + lx) > 2.3 then 0.35 else 0)
					+ (if hi == 2 then 0.2 else 0)
				motor(root, leg, leg.CFrame * CFrame.new(0, 1.95, 0), "leg", phase)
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
	gui.StudsOffset = Vector3.new(0, 12.5, 4)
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
		riderWeld = nil,
		rider = nil,
		steerNow = 0,
		lean = 0,
		pitch = 0,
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
		inThrottle = 0,
		inSteer = 0,
		inputAt = 0,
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
		stamina = 1,
		drafting = false,
		catchUp = 0,
		shown = "",
	}
end

-- the top speed of this chariot right now: lane, whip, slipstream, place in the field and tired horses
function Chariot.topSpeed(c: Chariot, now: number): number
	local lane = ((Track.RADIUS + c.d) / Track.RADIUS) ^ Chariot.LANE_POWER
	local top = Chariot.MAX_SPEED * lane * (1 + Chariot.CATCH_UP * c.catchUp)
	if now < c.whipUntil then
		top *= Chariot.WHIP_BOOST
	end
	if c.drafting then
		top *= Chariot.DRAFT_BOOST
	end
	if c.stamina < Chariot.TIRED_BELOW then
		top *= 1 - Chariot.TIRED_LOSS * (1 - c.stamina / Chariot.TIRED_BELOW)
	end
	return top
end

-- is c in the slipstream of another chariot? Sets c.drafting.
function Chariot.draft(c: Chariot, everyone: { Chariot }, now: number)
	local here = CFrame.new(c.pos) * CFrame.Angles(0, c.yaw, 0)
	local found = false
	for _, o in ipairs(everyone) do
		if o ~= c and o.speed > 30 and now >= o.wreckedUntil then
			local rel = here:PointToObjectSpace(o.pos)
			if -rel.Z > Chariot.DRAFT_NEAR and -rel.Z < Chariot.DRAFT_FAR and math.abs(rel.X) < Chariot.DRAFT_WIDTH then
				found = true
				break
			end
		end
	end
	c.drafting = found and c.speed > 30 and now >= c.wreckedUntil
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
	if now < c.whipReadyAt or now < c.wreckedUntil or c.finished or c.stamina < Chariot.WHIP_COST then
		return false
	end
	c.stamina -= Chariot.WHIP_COST
	c.whipUntil = now + Chariot.WHIP_TIME
	c.whipReadyAt = now + Chariot.WHIP_COOLDOWN
	c.speed += Chariot.WHIP_KICK
	c.dust:Emit(12)
	return true
end

-- advance one chariot by dt. locked: no throttle (countdown); the chariot still coasts.
function Chariot.step(c: Chariot, dt: number, now: number, locked: boolean)
	local throttle, steer = 0, 0
	if c.driver and not c.isBot then
		if now - c.inputAt < 0.6 then
			throttle, steer = c.inThrottle, c.inSteer
		end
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
	c.steerNow += (steer - c.steerNow) * math.min(1, dt * STEER_EASE)
	steer = c.steerNow
	local speedBefore = c.speed

	-- speed
	local top = Chariot.topSpeed(c, now)
	if now >= c.whipUntil then
		local regen = Chariot.STAMINA_REGEN
		if c.drafting then
			regen += Chariot.DRAFT_REGEN
		end
		if throttle < 0.5 then
			regen += Chariot.STAMINA_REST
		end
		c.stamina = math.min(1, c.stamina + regen * dt)
	end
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
	-- the car leans into a turn and rocks back a little as the horses pull away; both eased
	local k = math.min(1, dt * 5)
	local pace = math.clamp(speed / Chariot.MAX_SPEED, 0, 1)
	c.lean += (c.steerNow * pace * math.rad(7) - c.lean) * k
	local accel = math.clamp((speed - speedBefore) / math.max(dt, 1e-3), -40, 40)
	c.pitch += (accel / 40 * math.rad(3) - c.pitch) * k
	c.dist += Track.delta(c.s, s)
	c.s, c.d = s, d

	-- when a wreck ends, the chariot is set straight along the track
	if wrecked and now + dt >= c.wreckedUntil then
		c.yaw = flatYaw(tangent)
		c.speed = math.max(c.speed, Chariot.RESTART_SPEED)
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
		cf *= CFrame.Angles(c.pitch, 0, c.lean)
	end
	c.alignPos.Position = cf.Position
	c.alignOri.CFrame = cf.Rotation

	-- how the horses are going, for the clients' animation (ChariotRaceClient): written only when it changes
	local state = if now < c.whipUntil then "whipped" elseif c.stamina < Chariot.TIRED_BELOW then "tired" else ""
	if state ~= c.shown then
		c.shown = state
		c.model:SetAttribute("Horses", state)
	end
	local dusty = c.speed > 15
	if dusty ~= c.dusty then
		c.dusty = dusty
		c.dust.Enabled = dusty
		c.hooves.Volume = if dusty then 0.7 else 0
	end
	-- a welded-on driver can hand physics to their client; keep the server in charge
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

-- Stands a character in the car and welds it to the chariot: no seat, the driver stands like a Roman
-- charioteer. PlatformStand keeps the Humanoid from walking or balancing against the weld. True if it is riding.
function Chariot.mount(c: Chariot, character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp or not hrp:IsA("BasePart") or humanoid.Health <= 0 then
		return false
	end
	local weld = c.riderWeld
	if weld and weld.Parent and weld.Part1 == hrp then
		if not humanoid.PlatformStand then
			humanoid.PlatformStand = true
		end
		return true
	end
	Chariot.unseat(c)
	humanoid.Sit = false
	humanoid.PlatformStand = true
	local up = if humanoid.RigType == Enum.HumanoidRigType.R15 then humanoid.HipHeight + hrp.Size.Y / 2 else 3
	character:PivotTo(c.root.CFrame * CFrame.new(0, CAR_FLOOR_TOP - ROOT_HEIGHT + up, STAND_Z))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	local w = Instance.new("WeldConstraint")
	w.Name = "RiderWeld"
	w.Part0 = c.root
	w.Part1 = hrp
	w.Parent = c.root
	c.riderWeld = w
	c.rider = humanoid
	return true
end

function Chariot.isRiding(c: Chariot, character: Model?): boolean
	local weld = c.riderWeld
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	return weld ~= nil and weld.Parent ~= nil and hrp ~= nil and weld.Part1 == hrp
end

-- frees the driver
function Chariot.unseat(c: Chariot)
	local weld = c.riderWeld
	if weld then
		weld:Destroy()
		c.riderWeld = nil
	end
	local humanoid = c.rider
	if humanoid and humanoid.Parent then
		humanoid.PlatformStand = false
	end
	c.rider = nil
end

function Chariot.destroy(c: Chariot)
	Chariot.unseat(c)
	c.model:Destroy()
end

return Chariot
