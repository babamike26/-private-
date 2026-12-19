--!strict
-- Kraken (ModuleScript inside NavalBattle)
-- The beast in the pit of the whirlpool.
--
-- The body (head dome, eyes, the fleshy mouth ring and a squid's beak: two hooked, curved mandibles like a
-- parrot's) and eight idle tentacles are anchored parts. The server builds them once; NavalCombatClient sways the
-- idle tentacles on every client (model attributes Angle, Base, SegLen, Phase; maths in
-- ReplicatedStorage.NavalKrakenPose), so the sway costs no network traffic.
-- A tentacle is a chain of tapered cylinders (S1..Sn) with a ball at every joint (J1..Jn), so it bends smoothly.
--
-- Three more arms are moved by the server, only while they act:
--   2 grab arms: a swimmer the current carries to the pit is seized, lifted over the beak, dropped in and
--     crunched, then knocked out of the round (grab()).
--   1 strike arm: now and then it rises beside a ship (a 2 s warning) and comes down across the deck: bulwarks
--     and deck planks break there and crew in the way are thrown off. A ship that drifts close to the pit is
--     struck much more often.
-- A seized player's HumanoidRootPart is anchored by the server for the few seconds of the sequence.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KrakenPose = require(ReplicatedStorage:WaitForChild("NavalKrakenPose"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local Ship = require(script.Parent.Ship)

local Kraken = {}

Kraken.GRAB_RADIUS = 27 -- a swimmer this close to the centre is seized (if an arm is free)

local DOME_RADIUS = 14
local DOME_DEPTH = 24 -- dome centre below the water surface
local IDLE_ARMS = 8
local IDLE_SEGMENTS = 13
local IDLE_SEG_LENGTH = 3.6
local IDLE_BASE_RADIUS = 20
local IDLE_BASE_DEPTH = 17
local GRAB_SEGMENTS = 14
local STRIKE_SEGMENTS = 16
local JAW_IDLE = 0.62 -- how far shut the beak rests (0 = wide open, 1 = shut)
local JAW_OPEN, JAW_SWING = -40, 46 -- degrees: a mandible's lean at 0, and how far it swings in to 1
local BEAK_PIECES = 6 -- each mandible is a chain of plates, every one turned a little further inward
local BEAK_CURL = math.rad(14)

-- the seizing of a swimmer, seconds from the grab
local T_REACH = 0.5 -- the arm reaches the swimmer
local T_LIFT = 2.0 -- lifted over the beak
local T_HOLD = 2.7 -- held there, beak open
local T_DROP = 3.1 -- dropped into the beak
local T_DONE = 3.9 -- crunched twice; knocked out

-- the strike on a ship, seconds from its start
local S_RISE = 1.6
local S_HANG = 2.2
local S_SLAM = 2.5
local S_LIE = 3.4
local S_DONE = 4.5
Kraken.EMERGE_TIME = 6 -- seconds the entrance takes
local LURK_DEPTH = -55 -- how far below its resting place the beast waits before the entrance
local EMERGE_HEIGHT = 26 -- how far above its resting place it rears up (the eyes clear the water)
local LIMB_RISE_MAX = 6 -- the idle tentacles come up with the body only this far (their roots stay under water)
local E_STIR, E_UP, E_ROAR, E_DOWN = 0.8, 2.6, 4.2, 6.0
local FIRST_STRIKE = 25 -- seconds into the battle
local STRIKE_GAP_MIN, STRIKE_GAP_MAX = 20, 28
local DANGER_RADIUS = 82 -- a ship closer to the centre than this is struck every DANGER_GAP seconds
local DANGER_GAP = 9
local STRIKE_PUSH, STRIKE_LIFT = 55, 30

local BODY = Color3.fromRGB(104, 28, 40)
local BODY_DARK = Color3.fromRGB(70, 18, 30)
local BODY_PALE = Color3.fromRGB(168, 84, 88)
local BEAK = Color3.fromRGB(38, 30, 34)
local BEAK_BASE = Color3.fromRGB(122, 84, 48) -- a squid's beak is amber at the root and black at the tip
local BEAK_TIP = Color3.fromRGB(14, 10, 10)
local GULLET = Color3.fromRGB(170, 20, 30)
local EYE = Color3.fromRGB(255, 205, 40)

export type Options = {
	center: Vector3,
	waterY: number,
	folder: Instance,
	ships: { Ship.Ship },
	fx: (kind: string, pos: Vector3, extra: any?) -> (),
	isAlive: (player: Player) -> boolean,
	getRoot: (player: Player) -> BasePart?,
	eliminate: (player: Player) -> (),
	knockback: (player: Player, dir: Vector3, push: number, lift: number) -> (),
	players: () -> { Player }, -- everyone still in the round
	onGrab: (player: Player) -> (), -- before the arm takes them (drop the sword, leave the seat)
	onTaken: (player: Player) -> (), -- after the crunch
	onStrike: (shipIndex: number, sunk: boolean) -> (),
	botFolders: { [number]: Instance }?,
	onBotHit: ((model: Model, dir: Vector3, push: number, lift: number) -> ())?,
}

export type Handle = {
	step: (dt: number, now: number, locked: boolean) -> (),
	grab: (player: Player) -> boolean,
	isHeld: (player: Player) -> boolean,
	-- the entrance: from t, the beast comes up out of the whirlpool, roars and settles back (Kraken.EMERGE_TIME)
	emerge: (at: number) -> (),
	stop: () -> (),
}

type Arm = { parts: { BasePart }, joints: { BasePart }, dias: { number }, busy: boolean, shown: boolean }

type Grab = {
	player: Player,
	root: BasePart,
	humanoid: Humanoid?,
	arm: Arm,
	t0: number,
	from: Vector3,
	side: Vector3, -- flat direction from the centre toward where they were taken
	crunches: number,
}

type Strike = { ship: Ship.Ship, z: number, t0: number, hit: boolean }

local function smooth(t: number, a: number, b: number): number
	local x = math.clamp((t - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function Kraken.start(opts: Options): Handle
	local origin = Vector3.new(opts.center.X, opts.waterY, opts.center.Z)
	local domeCentre = origin - Vector3.new(0, DOME_DEPTH, 0)
	local mouth = domeCentre + Vector3.new(0, DOME_RADIUS + 0.3, 0)
	local hidden = CFrame.new(origin - Vector3.new(0, 70, 0))
	local rng = Random.new()

	local model = Instance.new("Model")
	model.Name = "Kraken"
	model:SetAttribute("Center", origin)

	-- ===== the body =====
	local dome = block(model, "Head", Vector3.one * DOME_RADIUS * 2, CFrame.new(domeCentre), BODY)
	dome.Shape = Enum.PartType.Ball
	dome.Reflectance = 0.08
	dome.CanCollide = true
	dome.CanQuery = true
	local mantle = block(model, "Mantle", Vector3.one * 34, CFrame.new(domeCentre - Vector3.new(0, 20, 0)), BODY_DARK)
	mantle.Shape = Enum.PartType.Ball
	-- the mouth: a fleshy ring of lobes round a dark throat; the beak stands in it
	local throat =
		block(model, "Throat", Vector3.new(1.2, 13, 13), CFrame.new(mouth) * CFrame.Angles(0, 0, math.pi / 2), BEAK)
	throat.Shape = Enum.PartType.Cylinder
	local gullet = block(
		model,
		"Gullet",
		Vector3.new(1.3, 5.5, 5.5),
		CFrame.new(mouth + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		GULLET
	)
	gullet.Shape = Enum.PartType.Cylinder
	gullet.Material = Enum.Material.Neon
	local gulletLight = Instance.new("PointLight")
	gulletLight.Color = GULLET
	gulletLight.Range = 26
	gulletLight.Brightness = 2
	gulletLight.Parent = gullet
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		local lobe = block(
			model,
			"Lip",
			Vector3.new(4.6, 3.4, 4.6),
			CFrame.new(mouth + Vector3.new(math.cos(a) * 8.2, -0.9, math.sin(a) * 8.2)),
			BODY_PALE
		)
		lobe.Shape = Enum.PartType.Ball
	end
	-- darker blotches on the head, and a heavy brow over each eye
	for i = 1, 9 do
		local a = i * 2.4
		local tilt = math.rad(38 + (i * 37) % 40)
		local dir = Vector3.new(math.cos(a) * math.sin(tilt), math.cos(tilt), math.sin(a) * math.sin(tilt))
		local spot = block(
			model,
			"Blotch",
			Vector3.one * (2.6 + (i % 3) * 1.1),
			CFrame.new(domeCentre + dir * (DOME_RADIUS - 0.75)),
			BODY_DARK
		)
		spot.Shape = Enum.PartType.Ball
	end
	-- eyes, on the side of the head that faces the Emperor's Box (+Z)
	for _, s in ipairs({ -1, 1 }) do
		local dir = (CFrame.Angles(0, s * math.rad(36), 0) * CFrame.Angles(math.rad(44), 0, 0)):VectorToWorldSpace(
			Vector3.yAxis
		)
		local at = domeCentre + dir * (DOME_RADIUS - 0.6)
		local eye = block(model, "Eye", Vector3.one * 5, CFrame.new(at), EYE)
		eye.Shape = Enum.PartType.Ball
		eye.Material = Enum.Material.Neon
		local light = Instance.new("PointLight")
		light.Color = EYE
		light.Range = 30
		light.Brightness = 2.5
		light.Parent = eye
		block(
			model,
			"Pupil",
			Vector3.new(4.2, 1.1, 0.6),
			CFrame.lookAt(at + dir * 2.3, at + dir * 4, Vector3.yAxis),
			Color3.new(0, 0, 0)
		)
		-- the brow: a slab that leans down toward the middle, so the beast scowls
		block(
			model,
			"Brow",
			Vector3.new(6.4, 1.5, 2.6),
			CFrame.lookAt(at + dir * 1.6 + Vector3.new(0, 2.7, 0), at + dir * 4 + Vector3.new(0, 2.7, 0), Vector3.yAxis)
				* CFrame.Angles(0, 0, s * math.rad(-20)),
			BODY_DARK
		)
	end

	-- the beak: two hooked mandibles hinged at the rim of the throat, like a parrot's beak. Each is a chain of
	-- plates that narrows and curls inward to a point. The larger one overlaps the smaller when the beak shuts.
	local jaws: { Model } = {}
	local function jawCf(s: number, close: number): CFrame
		local angle = math.rad(JAW_OPEN + JAW_SWING * close)
		return CFrame.new(mouth + Vector3.new(s * 6.2, 0, 0)) * CFrame.Angles(0, 0, s * angle)
	end
	for _, s in ipairs({ -1, 1 }) do
		local jaw = Instance.new("Model")
		jaw.Name = "Jaw"
		local hinge = jawCf(s, JAW_IDLE)
		local pin = block(jaw, "Hinge", Vector3.one * 0.4, hinge, BEAK)
		pin.Transparency = 1
		local scale = if s < 0 then 1 else 0.8 -- the upper mandible is the bigger one
		local length = 2.1 * scale
		local at = hinge
		for i = 1, BEAK_PIECES do
			local k = (i - 1) / (BEAK_PIECES - 1)
			local color = BEAK_BASE:Lerp(BEAK_TIP, math.min(1, k * 1.5))
			local width = (9.5 - 7.9 * k * k) * scale
			local thick = (2.5 - 1.6 * k) * scale
			local mid = at * CFrame.new(0, length / 2, 0)
			local plate = block(jaw, "Plate", Vector3.new(thick, length * 1.45, width), mid, color)
			plate.Reflectance = 0.18
			-- rounded shoulders, so the mandible reads as a curved shell and not as a flat board
			for _, z in ipairs({ -1, 1 }) do
				local edge = block(
					jaw,
					"Edge",
					Vector3.new(length * 1.45, thick * 1.5, thick * 1.5),
					mid * CFrame.new(-s * thick * 0.35, 0, z * width / 2) * CFrame.Angles(0, 0, math.pi / 2),
					color
				)
				edge.Shape = Enum.PartType.Cylinder
				edge.Reflectance = 0.18
			end
			-- the ridge down the back of the beak
			local ridge = block(
				jaw,
				"Ridge",
				Vector3.new(thick * 0.9, length * 1.45, width * 0.3),
				mid * CFrame.new(s * thick * 0.45, 0, 0),
				color:Lerp(BEAK_TIP, 0.4)
			)
			ridge.Reflectance = 0.22
			at = at * CFrame.new(0, length, 0) * CFrame.Angles(0, 0, s * BEAK_CURL)
		end
		-- the hooked point
		local tip = Instance.new("WedgePart")
		tip.Name = "Hook"
		tip.Size = Vector3.new(1.5 * scale, 2.6 * scale, 1.5 * scale)
		tip.CFrame = at * CFrame.new(0, 1.0 * scale, 0) * CFrame.Angles(0, s * math.pi / 2, 0)
		tip.Color = BEAK_TIP
		tip.Material = Enum.Material.SmoothPlastic
		tip.Reflectance = 0.22
		tip.Anchored = true
		tip.CanCollide = false
		tip.CanTouch = false
		tip.CanQuery = false
		tip.Parent = jaw
		jaw.PrimaryPart = pin
		jaw.Parent = model
		table.insert(jaws, jaw)
	end
	local jawClose = JAW_IDLE
	local function setJaws(close: number)
		if math.abs(close - jawClose) < 0.01 then
			return
		end
		jawClose = close
		for i, s in ipairs({ -1, 1 }) do
			jaws[i]:PivotTo(jawCf(s, close))
		end
	end

	-- ===== tentacles =====
	local function segment(parent: Instance, name: string, dia: number, length: number): Part
		local p = block(parent, name, Vector3.new(length, dia, dia), hidden, BODY)
		p.Shape = Enum.PartType.Cylinder
		p.Reflectance = 0.06
		return p
	end

	-- the ball that rounds off the joint at the far end of a segment
	local function joint(parent: Instance, name: string, dia: number): Part
		local p = block(parent, name, Vector3.one * dia, hidden, BODY)
		p.Shape = Enum.PartType.Ball
		p.Reflectance = 0.06
		return p
	end

	-- idle ones: built in their t = 0 pose; the clients sway them
	for i = 1, IDLE_ARMS do
		local angle = (i - 0.5) / IDLE_ARMS * math.pi * 2
		local base = origin
			+ Vector3.new(math.cos(angle) * IDLE_BASE_RADIUS, -IDLE_BASE_DEPTH, math.sin(angle) * IDLE_BASE_RADIUS)
		local phase = i * 1.37
		local tentacle = Instance.new("Model")
		tentacle.Name = "Tentacle" .. i
		tentacle:SetAttribute("Angle", angle)
		tentacle:SetAttribute("Base", base)
		tentacle:SetAttribute("SegLen", IDLE_SEG_LENGTH)
		tentacle:SetAttribute("Phase", phase)
		local frames = KrakenPose.sway(base, angle, IDLE_SEGMENTS, IDLE_SEG_LENGTH, phase, 0)
		for s = 1, IDLE_SEGMENTS do
			-- a smooth taper: thick at the root, a fine tip
			local function diaAt(n: number): number
				local k = (n - 1) / IDLE_SEGMENTS
				return 5.4 * (1 - k) ^ 0.8 + 0.7
			end
			local p = segment(tentacle, "S" .. s, (diaAt(s) + diaAt(s + 1)) / 2, IDLE_SEG_LENGTH)
			p.CFrame = frames[s]
			local j = joint(tentacle, "J" .. s, diaAt(s + 1))
			j.CFrame = frames[s] * CFrame.new(IDLE_SEG_LENGTH / 2, 0, 0)
		end
		tentacle.Parent = model
	end

	local function makeArm(name: string, segments: number, baseDia: number, tipDia: number): Arm
		local holder = Instance.new("Model")
		holder.Name = name
		local parts: { BasePart } = {}
		local joints: { BasePart } = {}
		local dias: { number } = {}
		for s = 1, segments do
			local dia = baseDia + (tipDia - baseDia) * (s - 1) / (segments - 1)
			local nextDia = baseDia + (tipDia - baseDia) * math.min(s, segments - 1) / (segments - 1)
			parts[s] = segment(holder, "S" .. s, dia, 5)
			joints[s] = joint(holder, "J" .. s, (dia + nextDia) / 2)
			dias[s] = dia
		end
		holder.Parent = model
		return { parts = parts, joints = joints, dias = dias, busy = false, shown = false }
	end

	local function poseArm(arm: Arm, p0: Vector3, p1: Vector3, p2: Vector3)
		local frames, lengths = KrakenPose.reach(p0, p1, p2, #arm.parts)
		for i, part in ipairs(arm.parts) do
			local want = math.max(0.5, lengths[i])
			if math.abs(part.Size.X - want) > 0.3 then
				part.Size = Vector3.new(want, arm.dias[i], arm.dias[i])
			end
			part.CFrame = frames[i]
			arm.joints[i].CFrame = frames[i] * CFrame.new(lengths[i] / 2, 0, 0)
		end
		arm.shown = true
	end

	local function hideArm(arm: Arm)
		if arm.shown then
			for i, part in ipairs(arm.parts) do
				part.CFrame = hidden
				arm.joints[i].CFrame = hidden
			end
			arm.shown = false
		end
	end

	local grabArms = { makeArm("GrabArm1", GRAB_SEGMENTS, 4.4, 1.6), makeArm("GrabArm2", GRAB_SEGMENTS, 4.4, 1.6) }
	local strikeArm = makeArm("StrikeArm", STRIKE_SEGMENTS, 7.5, 2.6)

	-- ===== the entrance =====
	-- The body (not the tentacles) is moved by the server; the idle tentacles are posed by the clients, which add
	-- the model's "Rise" attribute to their height.
	local bodyParts: { BasePart } = {}
	local bodyRest: { CFrame } = {}
	for _, child in ipairs(model:GetChildren()) do
		if child:IsA("BasePart") then
			table.insert(bodyParts, child)
			table.insert(bodyRest, child.CFrame)
		end
	end
	local rise = 0
	local emergeAt: number? = nil
	local emergeCue = 0
	local function setRise(y: number, jaw: number)
		rise = y
		local lift = Vector3.new(0, y, 0)
		for i, part in ipairs(bodyParts) do
			part.CFrame = bodyRest[i] + lift
		end
		for i, s in ipairs({ -1, 1 }) do
			jaws[i]:PivotTo(jawCf(s, jaw) + lift)
		end
		jawClose = if y == 0 then jaw else -1 -- -1: the next setJaws puts the beak back in place
		model:SetAttribute("Rise", math.min(y, LIMB_RISE_MAX))
	end
	setRise(LURK_DEPTH, JAW_IDLE) -- out of sight until the entrance

	model.Parent = opts.folder

	local grabs: { [Player]: Grab } = {}
	local strike: Strike? = nil
	local battleStart: number? = nil
	local nextStrike = math.huge
	local lastDanger = 0
	local lastStruck: { [Ship.Ship]: number } = {}
	local cameraFocus = ReplicatedStorage:FindFirstChild("CameraFocus")

	-- ===== seizing swimmers =====
	local function release(g: Grab)
		g.arm.busy = false
		hideArm(g.arm)
		grabs[g.player] = nil
		if g.root.Parent then
			g.root.Anchored = false
		end
		if g.humanoid and g.humanoid.Parent then
			g.humanoid.PlatformStand = false
		end
	end

	local function grab(player: Player): boolean
		if grabs[player] or rise ~= 0 or not opts.isAlive(player) then
			return false
		end
		local arm: Arm? = nil
		for _, a in ipairs(grabArms) do
			if not a.busy then
				arm = a
				break
			end
		end
		local root = opts.getRoot(player)
		if not arm or not root then
			return false
		end
		opts.onGrab(player)
		arm.busy = true
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local flat = Vector3.new(root.Position.X - origin.X, 0, root.Position.Z - origin.Z)
		flat = if flat.Magnitude > 0.5 then flat.Unit else Vector3.xAxis
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
		if humanoid then
			humanoid.PlatformStand = true
		end
		grabs[player] = {
			player = player,
			root = root,
			humanoid = humanoid,
			arm = arm,
			t0 = os.clock(),
			from = root.Position,
			side = flat,
			crunches = 0,
		}
		opts.fx("Roar", mouth)
		if cameraFocus and cameraFocus:IsA("RemoteEvent") then
			TestBots.fireClient(cameraFocus, player, mouth)
		end
		return true
	end

	local function stepGrab(g: Grab, now: number): number
		local t = now - g.t0
		if not g.root.Parent or not opts.isAlive(g.player) then
			release(g)
			return JAW_IDLE
		end
		local shoulder = origin + g.side * 13 - Vector3.new(0, 15, 0)
		local held = mouth + Vector3.new(0, 34, 0) + g.side * 5
		local pos: Vector3
		local jaw = JAW_IDLE
		if t < T_REACH then
			pos = g.from
		elseif t < T_LIFT then
			local k = smooth(t, T_REACH, T_LIFT)
			pos = g.from:Lerp(held, k) + Vector3.new(0, math.sin(k * math.pi) * 6, 0)
			jaw = JAW_IDLE * (1 - k)
		elseif t < T_HOLD then
			pos = held + Vector3.new(math.sin(t * 16) * 1.2, math.cos(t * 13) * 0.8, math.cos(t * 16) * 1.2)
			jaw = 0
		elseif t < T_DROP then
			local k = (t - T_HOLD) / (T_DROP - T_HOLD)
			pos = held:Lerp(mouth + Vector3.new(0, 1.5, 0), k * k)
			jaw = 0
		else
			pos = mouth + Vector3.new(0, 1.5, 0)
			-- two bites
			local bite = t - T_DROP
			jaw = if bite < 0.15 then 1 elseif bite < 0.4 then 0.45 else 1
			local due = if bite >= 0.4 then 2 else 1
			if g.crunches < due then
				g.crunches = due
				opts.fx("Crunch", mouth)
			end
		end
		-- dangling head down while held
		local spin = CFrame.Angles(0, t * 2.4, 0) * CFrame.Angles(math.pi * smooth(t, T_REACH, T_REACH + 0.5), 0, 0)
		g.root.CFrame = CFrame.new(pos) * spin

		if t < T_HOLD then
			-- the arm: out to the swimmer, then carrying them
			local reachK = smooth(t, 0, T_REACH)
			local tip = shoulder:Lerp(pos, reachK)
			local bend = (shoulder + tip) / 2 + Vector3.new(0, 16 * reachK, 0) + g.side * 8
			poseArm(g.arm, shoulder, bend, tip)
		else
			-- let go: the arm slides back under
			local k = smooth(t, T_HOLD, T_DROP + 0.3)
			local tip = held:Lerp(shoulder, k)
			poseArm(g.arm, shoulder, (shoulder + tip) / 2 + g.side * 8 * (1 - k), tip)
		end

		if t >= T_DONE then
			local player = g.player
			release(g)
			opts.eliminate(player)
			opts.onTaken(player)
			return JAW_IDLE
		end
		return jaw
	end

	-- ===== striking ships =====
	local function afloat(): { Ship.Ship }
		local list = {}
		for _, ship in ipairs(opts.ships) do
			if not ship.sinking and not ship.sunk and ship.root.Parent then
				table.insert(list, ship)
			end
		end
		return list
	end

	local function startStrike(ship: Ship.Ship, now: number)
		strike = { ship = ship, z = rng:NextNumber(-22, 14), t0 = now, hit = false }
		strikeArm.busy = true
		opts.fx("Roar", ship.root.Position)
		opts.onStrike(ship.index, false)
	end

	local function strikeImpact(s: Strike)
		local ship = s.ship
		local rootCf = ship.root.CFrame
		local away = -rootCf.RightVector -- to port: away from the whirlpool
		local sunk = Ship.smash(ship, s.z)
		opts.fx("Crack", (rootCf * CFrame.new(0, Ship.DECK_Y + 1, s.z)).Position)
		local function inPath(point: Vector3): boolean
			local p = rootCf:PointToObjectSpace(point)
			return math.abs(p.Z - s.z) < 5.5 and math.abs(p.X) < Ship.HALF_WIDTH + 1.5 and p.Y > Ship.DECK_Y - 1.5
		end
		for _, player in ipairs(opts.players()) do
			local root = opts.getRoot(player)
			if root and not grabs[player] and inPath(root.Position) then
				opts.knockback(player, away, STRIKE_PUSH, STRIKE_LIFT)
			end
		end
		local folder = opts.botFolders and opts.botFolders[ship.index]
		if folder and opts.onBotHit then
			for _, bot in ipairs(folder:GetChildren()) do
				if bot:IsA("Model") and bot.PrimaryPart and inPath(bot.PrimaryPart.Position) then
					opts.onBotHit(bot, away, STRIKE_PUSH, STRIKE_LIFT)
				end
			end
		end
		if sunk then
			opts.onStrike(ship.index, true)
		end
	end

	local function stepStrike(s: Strike, now: number)
		local ship = s.ship
		local t = now - s.t0
		if t >= S_DONE or ship.sunk or not ship.root.Parent then
			strike = nil
			strikeArm.busy = false
			hideArm(strikeArm)
			return
		end
		local rootCf = ship.root.CFrame
		local function at(x: number, y: number): Vector3
			return (rootCf * CFrame.new(x, y, s.z)).Position
		end
		local base = at(15, -8) -- in the water on the whirlpool side
		local up = at(11, Ship.DECK_Y + 27)
		local across = at(-12, Ship.DECK_Y + 1.6)
		local tip: Vector3
		local bend: Vector3
		if t < S_RISE then
			local k = smooth(t, 0, S_RISE)
			tip = base:Lerp(up, k)
			bend = (base + tip) / 2 + rootCf.RightVector * 7 * k
		elseif t < S_HANG then
			local sway = math.sin((t - S_RISE) * 9) * 2.5
			tip = up + rootCf.LookVector * sway
			bend = (base + up) / 2 + rootCf.RightVector * 7
		elseif t < S_SLAM then
			local k = (t - S_HANG) / (S_SLAM - S_HANG)
			k *= k
			tip = up:Lerp(across, k)
			bend = ((base + up) / 2 + rootCf.RightVector * 7):Lerp(at(6, Ship.DECK_Y + 9), k)
		elseif t < S_LIE then
			if not s.hit then
				s.hit = true
				strikeImpact(s)
			end
			tip = across
			bend = at(6, Ship.DECK_Y + 9 - 5 * smooth(t, S_SLAM, S_SLAM + 0.2))
		else
			local k = smooth(t, S_LIE, S_DONE)
			tip = across:Lerp(base - Vector3.new(0, 12, 0), k)
			bend = at(6, Ship.DECK_Y + 4):Lerp(base, k)
		end
		poseArm(strikeArm, base, bend, tip)
	end

	local function step(_dt: number, now: number, locked: boolean)
		-- the beak: a bite wins over an open beak when two swimmers are taken at once
		local open: number? = nil
		local biting: number? = nil
		for _, g in pairs(table.clone(grabs)) do
			local want = stepGrab(g, now)
			if want > JAW_IDLE then
				biting = math.max(biting or 0, want)
			else
				open = math.min(open or JAW_IDLE, want)
			end
		end
		if rise ~= 0 then
			-- the entrance (or, before it, lurking out of sight)
			local t = if emergeAt then now - emergeAt else -1
			if t >= E_DOWN then
				setRise(0, JAW_IDLE)
				emergeAt = nil
				model:SetAttribute("Emerging", false)
			elseif t >= 0 then
				local y: number
				local jaw = JAW_IDLE
				if t < E_STIR then
					y = LURK_DEPTH
				elseif t < E_UP then
					local k = smooth(t, E_STIR, E_UP)
					y = LURK_DEPTH + (EMERGE_HEIGHT - LURK_DEPTH) * k
					jaw = JAW_IDLE * (1 - k)
				elseif t < E_ROAR then
					y = EMERGE_HEIGHT + math.sin(t * 9) * 0.8
					jaw = 0
				else
					local k = smooth(t, E_ROAR, E_DOWN)
					y = EMERGE_HEIGHT * (1 - k)
					jaw = JAW_IDLE * k
				end
				setRise(y, jaw)
				-- cues: the water boils, the head breaks the surface, two roars, thunder
				local cue = if t < E_STIR then 1 elseif t < E_UP - 0.5 then 2 elseif t < E_UP + 0.9 then 3 else 4
				if cue > emergeCue then
					emergeCue = cue
					if cue == 1 then
						opts.fx("Thunder", origin + Vector3.new(0, 60, 0))
						-- the clients watch the entrance from beside their own ship (NavalCombatClient)
						model:SetAttribute("Emerging", true)
					elseif cue == 2 then
						for i = 0, 5 do
							local a = i / 6 * math.pi * 2
							opts.fx("Splash", origin + Vector3.new(math.cos(a) * 16, 0, math.sin(a) * 16))
						end
					else
						opts.fx("Roar", origin + Vector3.new(0, 14, 0))
						opts.fx("Splash", origin)
					end
				end
			end
		else
			setJaws(biting or open or JAW_IDLE)
		end

		if locked then
			return
		end
		if not battleStart then
			battleStart = now
			nextStrike = now + FIRST_STRIKE
			lastDanger = now + FIRST_STRIKE - DANGER_GAP
		end
		local current = strike
		if current then
			stepStrike(current, now)
			return
		end
		-- a ship too close to the pit is struck again and again
		local target: Ship.Ship? = nil
		local ships = afloat()
		for _, ship in ipairs(ships) do
			if ship.r < DANGER_RADIUS and now - lastDanger >= DANGER_GAP then
				target = ship
				lastDanger = now
				break
			end
		end
		if not target and now >= nextStrike and #ships > 0 then
			-- otherwise: either ship (the danger zone is what punishes the nearer one)
			local oldest = math.huge
			local pool: { Ship.Ship } = {}
			for _, ship in ipairs(ships) do
				local t = lastStruck[ship] or -math.huge
				if t < oldest then
					oldest = t
					pool = { ship }
				elseif t == oldest then
					table.insert(pool, ship)
				end
			end
			target = pool[rng:NextInteger(1, #pool)]
		end
		if target then
			lastStruck[target] = now
			nextStrike = now + rng:NextNumber(STRIKE_GAP_MIN, STRIKE_GAP_MAX)
			startStrike(target, now)
		end
	end

	local function stop()
		for _, g in pairs(table.clone(grabs)) do
			release(g)
		end
		strike = nil
		model:Destroy()
	end

	return {
		step = step,
		grab = grab,
		isHeld = function(player: Player): boolean
			return grabs[player] ~= nil
		end,
		emerge = function(at: number)
			if rise ~= 0 then
				emergeAt = at
				emergeCue = 0
			end
		end,
		stop = stop,
	}
end

return Kraken
