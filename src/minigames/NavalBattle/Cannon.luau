--!strict
-- Cannon (ModuleScript inside NavalBattle)
-- Builds one detailed deck cannon and moves it: swivel (yaw), elevation (pitch), recoil and the reload drill.
--
-- Gun space: the origin is the swivel point on the deck top, -Z is straight out over the ship's side, +Y is up.
-- `mount` is gun space in the ship hull's space.
--
-- Moving groups (each is welded to the ship's hull with one Weld; the server changes only that Weld's C0):
--   Yoke    the carriage: bed, cheeks, axles, wheels. Turns (yaw) and slides back (recoil).
--   Pivot   the barrel, on its trunnions. Turns with the carriage and tilts (pitch). Its LookVector is the bore.
--   Rod, Charge, Ball   the reload drill: a ramrod, a powder charge and a cannonball. The gunner works them: a
--                       player's own character walks the drill (Combat.luau sends it from place to place), a
--                       crew bot's figure is moved through it here (crewWeld). Nobody else has to load.
-- Everything else (turntable, seat, powder keg, ball stack) is welded in place.

local Debris = game:GetService("Debris")

local Cannon = {}

export type Gun = {
	index: number,
	side: number, -- -1 port, +1 starboard
	mount: CFrame,
	model: Model,
	root: BasePart, -- the ship's hull
	seat: Seat,
	pivot: BasePart,
	yokeWeld: Weld,
	pivotWeld: Weld,
	rodWeld: Weld,
	chargeWeld: Weld,
	ballWeld: Weld,
	-- a crew bot at this cannon (set by Bots.luau): the weld that holds its figure to the hull, and its C0 at rest
	crewWeld: Weld?,
	crewHome: CFrame?,
	charge: BasePart,
	ball: BasePart,
	match: BasePart, -- glows while the gun is loaded
	yaw: number,
	pitch: number,
	recoil: number,
	destroyed: boolean,
}

Cannon.RELOAD_TIME = 10 -- seconds from the shot to "loaded"
Cannon.RECOIL = 1.6 -- studs the carriage runs back
Cannon.MUZZLE = 4.2 -- studs from the trunnions to the muzzle
local TRUNNION = Vector3.new(0, 2.2, -0.4) -- the barrel's pivot in gun space
Cannon.TRUNNION = TRUNNION

local DARK_WOOD = Color3.fromRGB(70, 46, 26)
local OAK = Color3.fromRGB(112, 78, 46)
local IRON = Color3.fromRGB(46, 46, 52)
local BLACK = Color3.fromRGB(12, 12, 14)
local BRONZE = Color3.fromRGB(176, 120, 52)
local LINEN = Color3.fromRGB(226, 214, 186)

local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0) -- a cylinder with its axis along Z
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a cylinder with its axis along Y

-- the reload drill's places, in gun space
local ROD_REST = CFrame.new(2.0, 0.32, 0.6)
local CHARGE_REST = CFrame.new(3.6, 2.25, 1.2)
local BALL_REST = CFrame.new(3.6, 1.45, -0.6)
-- (all on one line beside the carriage, clear of its cheeks and wheels: the gunner walks, and must not climb it)
local HOME = Vector3.new(2.7, 0, 3.4)
local AT_MUZZLE = Vector3.new(2.6, 0, -1.9)
local AT_KEG = Vector3.new(2.5, 0, 1.3)
local AT_STACK = Vector3.new(2.5, 0, -0.5)
local FACE_OUT, FACE_GUN, FACE_STORE = 0, math.pi / 2, -math.pi / 2
local TORSO_Y = 3 -- the gunner's body centre above the deck
local ROD_LENGTH = 5.2
local SEAT_Z = 5.2 -- the gunner's seat, behind the carriage's recoil

type Key = { t: number, p: Vector3, face: number }
local WALK: { Key } = {
	{ t = 0, p = HOME, face = FACE_OUT },
	{ t = 0.7, p = HOME, face = FACE_OUT }, -- (a player gets here from the seat first, round the carriage)
	{ t = 1.4, p = AT_MUZZLE, face = FACE_GUN },
	{ t = 3.0, p = AT_MUZZLE, face = FACE_GUN },
	{ t = 3.8, p = AT_KEG, face = FACE_STORE },
	{ t = 4.1, p = AT_KEG, face = FACE_STORE },
	{ t = 4.9, p = AT_MUZZLE, face = FACE_GUN },
	{ t = 6.3, p = AT_MUZZLE, face = FACE_GUN },
	{ t = 7.0, p = AT_STACK, face = FACE_STORE },
	{ t = 7.3, p = AT_STACK, face = FACE_STORE },
	{ t = 8.0, p = AT_MUZZLE, face = FACE_GUN },
	{ t = 9.2, p = AT_MUZZLE, face = FACE_GUN },
	{ t = 9.9, p = HOME, face = FACE_OUT },
	{ t = 10, p = HOME, face = FACE_OUT },
}

local function smooth(t: number, a: number, b: number): number
	local x = math.clamp((t - a) / (b - a), 0, 1)
	return x * x * (3 - 2 * x)
end

-- up to 1 and back to 0 between a and b (one push of the rod)
local function stroke(t: number, a: number, b: number): number
	if t <= a or t >= b then
		return 0
	end
	local mid = a + (b - a) * 0.55
	return if t < mid then smooth(t, a, mid) else 1 - smooth(t, mid, b)
end

type Built = {
	gun: Gun,
	solid: { BasePart }, -- parts a cannonball can hit
}

-- base: the hull's CFrame while building. parent: the ship model.
function Cannon.build(index: number, side: number, mount: CFrame, root: BasePart, base: CFrame, parent: Instance): Gun
	local model = Instance.new("Model")
	model.Name = "Cannon" .. index
	model:SetAttribute("NavalGunIndex", index)
	local origin = base * mount

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = origin * cf
		p.Color = color
		p.Material = material
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local function fix(p: BasePart, to: BasePart)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = to
		weld.Part1 = p
		weld.Parent = p
	end

	-- a part welded to the hull with a Weld the server can move (C0 is in hull space)
	local function moving(p: BasePart, rest: CFrame): Weld
		local weld = Instance.new("Weld")
		weld.Name = "Move"
		weld.Part0 = root
		weld.Part1 = p
		weld.C0 = mount * rest
		weld.Parent = p
		return weld
	end

	local function solid(p: BasePart)
		p.CanCollide = true
		p.CanQuery = true
		p:SetAttribute("NavalBreak", "Gun")
	end

	local function cyl(name: string, length: number, dia: number, cf: CFrame, color: Color3, material: Enum.Material)
		local p = part(name, Vector3.new(length, dia, dia), cf, color, material)
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	local function ball(name: string, dia: number, cf: CFrame, color: Color3, material: Enum.Material)
		local p = part(name, Vector3.one * dia, cf, color, material)
		p.Shape = Enum.PartType.Ball
		return p
	end

	-- ===== fixed to the deck =====
	local turntable = cyl("Turntable", 0.3, 4.6, CFrame.new(0, 0.15, 0.3) * UPRIGHT, DARK_WOOD, Enum.Material.Wood)
	fix(turntable, root)
	local ring = cyl("TurntableRing", 0.34, 1.2, CFrame.new(0, 0.17, 0) * UPRIGHT, BRONZE, Enum.Material.Metal)
	fix(ring, root)
	local keg = cyl("PowderKeg", 1.8, 1.6, CFrame.new(3.6, 0.9, 1.2) * UPRIGHT, OAK, Enum.Material.Wood)
	fix(keg, root)
	for _, y in ipairs({ 0.35, 1.45 }) do
		fix(cyl("KegHoop", 0.15, 1.7, CFrame.new(3.6, y, 1.2) * UPRIGHT, IRON, Enum.Material.Metal), root)
	end
	fix(part("ShotRack", Vector3.new(2.4, 0.3, 2.4), CFrame.new(3.6, 0.15, -0.6), DARK_WOOD, Enum.Material.Wood), root)
	for _, o in ipairs({ Vector3.new(-0.5, 0.75, -0.5), Vector3.new(0.5, 0.75, -0.5), Vector3.new(0, 0.75, 0.4) }) do
		fix(ball("Shot", 0.95, CFrame.new(3.6 + o.X, o.Y, -0.6 + o.Z), IRON, Enum.Material.Metal), root)
	end

	local seat = Instance.new("Seat")
	seat.Name = "GunSeat"
	seat.Size = Vector3.new(2, 0.6, 2)
	seat.CFrame = origin * CFrame.new(0, 0.3, SEAT_Z)
	seat.Color = DARK_WOOD
	seat.Material = Enum.Material.Wood
	seat.Massless = true
	seat:SetAttribute("NavalGun", index)
	seat.Parent = parent -- beside the ship's other seats, not inside the gun model
	fix(seat, root)

	-- ===== the carriage (yaw + recoil) =====
	local yoke = part("Yoke", Vector3.new(0.4, 0.4, 0.4), CFrame.identity, IRON, Enum.Material.Metal)
	yoke.Transparency = 1
	local yokeWeld = moving(yoke, CFrame.identity)
	local bed = part("Bed", Vector3.new(2.3, 0.5, 4.6), CFrame.new(0, 0.95, 0.4), DARK_WOOD, Enum.Material.Wood)
	solid(bed)
	fix(bed, yoke)
	for _, sx in ipairs({ -1, 1 }) do
		local cheek =
			part("Cheek", Vector3.new(0.45, 1.35, 3.3), CFrame.new(sx * 0.95, 1.85, -0.15), OAK, Enum.Material.Wood)
		solid(cheek)
		fix(cheek, yoke)
		-- the stepped rear of the cheek, and the iron strap over the trunnion
		fix(
			part("CheekStep", Vector3.new(0.45, 0.85, 1.0), CFrame.new(sx * 0.95, 1.6, 2.0), OAK, Enum.Material.Wood),
			yoke
		)
		fix(
			part("CheekHeel", Vector3.new(0.45, 0.45, 0.8), CFrame.new(sx * 0.95, 1.4, 2.9), OAK, Enum.Material.Wood),
			yoke
		)
		fix(
			part("CapSquare", Vector3.new(0.5, 0.14, 0.8), CFrame.new(sx * 0.95, 2.6, -0.4), IRON, Enum.Material.Metal),
			yoke
		)
		fix(ball("RingBolt", 0.3, CFrame.new(sx * 1.22, 1.5, 1.2), IRON, Enum.Material.Metal), yoke)
		for _, z in ipairs({ -1.2, 1.9 }) do
			fix(cyl("Wheel", 0.5, 1.4, CFrame.new(sx * 1.45, 0.7, z), DARK_WOOD, Enum.Material.Wood), yoke)
			fix(cyl("Hub", 0.6, 0.45, CFrame.new(sx * 1.47, 0.7, z), IRON, Enum.Material.Metal), yoke)
		end
	end
	for _, z in ipairs({ -1.2, 1.9 }) do
		fix(cyl("Axle", 3.0, 0.4, CFrame.new(0, 0.7, z), DARK_WOOD, Enum.Material.Wood), yoke)
	end
	local quoin = Instance.new("WedgePart")
	quoin.Name = "Quoin"
	quoin.Size = Vector3.new(0.9, 0.5, 1.4)
	quoin.CFrame = origin * CFrame.new(0, 1.45, 1.9)
	quoin.Color = OAK
	quoin.Material = Enum.Material.Wood
	quoin.CanCollide = false
	quoin.CanTouch = false
	quoin.CanQuery = false
	quoin.Massless = true
	quoin.CastShadow = false
	quoin.Parent = model
	fix(quoin, yoke)

	-- ===== the barrel (pitch) =====
	local at = CFrame.new(TRUNNION)
	local pivot = part("Pivot", Vector3.new(0.4, 0.4, 0.4), at, IRON, Enum.Material.Metal)
	pivot.Transparency = 1
	local pivotWeld = moving(pivot, at)
	local function barrel(name: string, length: number, dia: number, z: number, color: Color3): Part
		local p = cyl(name, length, dia, at * CFrame.new(0, 0, z) * ALONG_Z, color, Enum.Material.Metal)
		fix(p, pivot)
		return p
	end
	solid(barrel("Tube", 5.2, 1.15, -1.3, IRON))
	solid(barrel("Reinforce", 2.0, 1.42, 0.7, IRON))
	barrel("Band", 0.22, 1.36, -1.0, BRONZE)
	barrel("Band", 0.22, 1.3, -2.5, BRONZE)
	barrel("Astragal", 0.16, 1.5, -0.25, IRON)
	barrel("MuzzleSwell", 0.55, 1.5, -3.85, IRON)
	barrel("MuzzleLip", 0.14, 1.62, -4.12, BRONZE)
	barrel("Bore", 0.08, 0.78, -4.2, BLACK)
	barrel("BaseRing", 0.25, 1.6, 1.7, BRONZE)
	fix(cyl("Trunnions", 2.6, 0.5, at, IRON, Enum.Material.Metal), pivot)
	fix(ball("Breech", 1.3, at * CFrame.new(0, 0, 1.85), IRON, Enum.Material.Metal), pivot)
	fix(ball("Cascabel", 0.55, at * CFrame.new(0, 0, 2.65), BRONZE, Enum.Material.Metal), pivot)
	fix(part("Vent", Vector3.new(0.2, 0.2, 0.2), at * CFrame.new(0, 0.72, 1.1), BRONZE, Enum.Material.Metal), pivot)
	-- the slow match by the vent: glows while the gun is loaded
	local match =
		part("Match", Vector3.new(0.14, 0.5, 0.14), at * CFrame.new(0.3, 0.95, 1.1), LINEN, Enum.Material.Neon)
	match.Color = Color3.fromRGB(255, 150, 60)
	fix(match, pivot)
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow.Color = Color3.fromRGB(255, 160, 70)
	glow.Range = 5
	glow.Brightness = 1.5
	glow.Parent = match
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0, -Cannon.MUZZLE)
	muzzle.Parent = pivot

	-- ===== the reload drill =====
	local rod = part("Ramrod", Vector3.new(0.24, 0.24, ROD_LENGTH), ROD_REST, OAK, Enum.Material.Wood)
	local rodWeld = moving(rod, ROD_REST)
	local sponge = cyl(
		"Sponge",
		0.8,
		0.8,
		ROD_REST * CFrame.new(0, 0, ROD_LENGTH / 2 - 0.4) * ALONG_Z,
		LINEN,
		Enum.Material.Fabric
	)
	fix(sponge, rod)
	local charge = cyl("Charge", 0.9, 0.72, CHARGE_REST * ALONG_Z, LINEN, Enum.Material.Fabric)
	local chargeWeld = moving(charge, CHARGE_REST * ALONG_Z)
	local shot = ball("LoadShot", 0.95, BALL_REST, IRON, Enum.Material.Metal)
	local ballWeld = moving(shot, BALL_REST)

	model.Parent = parent

	return {
		index = index,
		side = side,
		mount = mount,
		model = model,
		root = root,
		seat = seat,
		pivot = pivot,
		yokeWeld = yokeWeld,
		pivotWeld = pivotWeld,
		rodWeld = rodWeld,
		chargeWeld = chargeWeld,
		ballWeld = ballWeld,
		crewWeld = nil,
		crewHome = nil,
		charge = charge,
		ball = shot,
		match = match,
		yaw = 0,
		pitch = 0,
		recoil = 0,
		destroyed = false,
	}
end

-- writes the gun's yaw, pitch and recoil to its welds
function Cannon.pose(gun: Gun)
	if gun.destroyed then
		return
	end
	local turned = gun.mount * CFrame.Angles(0, gun.yaw, 0) * CFrame.new(0, 0, gun.recoil)
	gun.yokeWeld.C0 = turned
	gun.pivotWeld.C0 = turned * CFrame.new(TRUNNION) * CFrame.Angles(gun.pitch, 0, 0)
end

-- the bore's direction and the muzzle's position in the world, from the gun's own angles (not from the parts,
-- which may be a frame behind)
function Cannon.bore(gun: Gun): (Vector3, Vector3)
	local cf = gun.root.CFrame
		* gun.mount
		* CFrame.Angles(0, gun.yaw, 0)
		* CFrame.new(0, 0, gun.recoil)
		* CFrame.new(TRUNNION)
		* CFrame.Angles(gun.pitch, 0, 0)
	return cf.LookVector, cf.Position + cf.LookVector * Cannon.MUZZLE
end

-- yaw and pitch (in gun space) that point the bore along a world direction
function Cannon.anglesFor(gun: Gun, dir: Vector3): (number, number)
	local l = (gun.root.CFrame * gun.mount):VectorToObjectSpace(dir)
	return math.atan2(-l.X, -l.Z), math.asin(math.clamp(l.Y, -1, 1))
end

function Cannon.setLoaded(gun: Gun, loaded: boolean)
	if gun.destroyed then
		return
	end
	gun.match.Transparency = if loaded then 0 else 1
	local glow = gun.match:FindFirstChild("Glow")
	if glow and glow:IsA("PointLight") then
		glow.Enabled = loaded
	end
end

-- Where the gunner should be walking to at t seconds into the drill: the number of that step, and the place in
-- gun space (on the deck). Combat.luau sends a player's character there when the step number changes.
function Cannon.drillTarget(t: number): (number, Vector3)
	for i = 1, #WALK - 1 do
		if t <= WALK[i + 1].t then
			return i + 1, WALK[i + 1].p
		end
	end
	return #WALK, WALK[#WALK].p
end

-- The reload drill at t seconds after the shot. Sets the recoil and every drill weld; the caller poses the gun.
-- The barrel should be level and straight (yaw 0, pitch 0) from about t = 1 to t = 9.2: Combat.luau holds it there.
-- `body` is the body frame (in gun space) of the player who works the gun: what is carried goes with them.
-- Without it the drill runs to its own timing, and a crew bot's figure (crewWeld) is walked through it.
function Cannon.reloadPose(gun: Gun, t: number, body: CFrame?)
	if gun.destroyed then
		return
	end
	local mount = gun.mount
	-- recoil: kicked back by the shot, run out again at the end
	gun.recoil = Cannon.RECOIL * (smooth(t, 0, 0.35) - smooth(t, 9.2, 9.8))
	local muzzleZ = TRUNNION.Z + gun.recoil - Cannon.MUZZLE
	local axisY = TRUNNION.Y

	-- the gunner
	local hand: CFrame
	if body then
		hand = body
	else
		local a, b = WALK[1], WALK[#WALK]
		for i = 1, #WALK - 1 do
			if t >= WALK[i].t and t <= WALK[i + 1].t then
				a, b = WALK[i], WALK[i + 1]
				break
			end
		end
		local k = if b.t > a.t then smooth(t, a.t, b.t) else 1
		local pos = a.p:Lerp(b.p, k)
		local face = a.face + (b.face - a.face) * k
		local step = if a.p ~= b.p then math.abs(math.sin(t * 14)) * 0.18 else 0 -- a little bounce while walking
		hand = CFrame.new(pos.X, TORSO_Y + step, pos.Z) * CFrame.Angles(0, face, 0)
		if gun.crewWeld then
			gun.crewWeld.C0 = mount * hand
		end
	end

	-- the ramrod: at rest on the deck, carried upright, or on the bore's line being pushed in
	local depth = stroke(t, 1.3, 2.15) + stroke(t, 2.15, 3.0) + stroke(t, 5.4, 6.3) + stroke(t, 8.4, 9.2)
	local onAxis = (t >= 1.3 and t <= 3.0) or (t >= 5.4 and t <= 6.3) or (t >= 8.4 and t <= 9.2)
	local carried = hand * CFrame.new(1.25, 0.5, -0.5) * CFrame.Angles(math.pi / 2, 0, 0)
	local rod: CFrame
	if onAxis then
		rod = CFrame.new(0, axisY, muzzleZ - ROD_LENGTH / 2 + 0.2 + depth * 3.3)
	elseif t < 0.3 then
		rod = ROD_REST
	elseif t < 0.6 then
		rod = ROD_REST:Lerp(carried, smooth(t, 0.3, 0.6))
	elseif t > 9.6 then
		rod = carried:Lerp(ROD_REST, smooth(t, 9.6, 9.95))
	else
		rod = carried
	end
	gun.rodWeld.C0 = mount * rod

	-- the powder charge: from the keg, carried, into the muzzle
	local inFront = hand * CFrame.new(-0.2, 0.3, -1.3)
	local mouth = CFrame.new(0, axisY, muzzleZ - 0.7)
	local chargeCf: CFrame
	local chargeShown = true
	if t < 3.8 then
		chargeCf = CHARGE_REST
	elseif t < 4.1 then
		chargeCf = CHARGE_REST:Lerp(inFront, smooth(t, 3.8, 4.1))
	elseif t < 4.9 then
		chargeCf = inFront
	elseif t < 5.4 then
		chargeCf = inFront:Lerp(mouth, smooth(t, 4.9, 5.15)) * CFrame.new(0, 0, smooth(t, 5.15, 5.4) * 2)
	else
		chargeCf = CHARGE_REST
		chargeShown = t >= Cannon.RELOAD_TIME - 0.05 -- the next charge appears on the keg when the drill ends
	end
	gun.chargeWeld.C0 = mount * chargeCf * ALONG_Z
	gun.charge.Transparency = if chargeShown then 0 else 1

	-- the cannonball: from the stack, carried, into the muzzle
	local ballCf: CFrame
	local ballShown = true
	if t < 7.0 then
		ballCf = BALL_REST
	elseif t < 7.3 then
		ballCf = BALL_REST:Lerp(inFront, smooth(t, 7.0, 7.3))
	elseif t < 8.0 then
		ballCf = inFront
	elseif t < 8.4 then
		ballCf = inFront:Lerp(mouth, smooth(t, 8.0, 8.2)) * CFrame.new(0, 0, smooth(t, 8.2, 8.4) * 2)
	else
		ballCf = BALL_REST
		ballShown = t >= Cannon.RELOAD_TIME - 0.05
	end
	gun.ballWeld.C0 = mount * ballCf
	gun.ball.Transparency = if ballShown then 0 else 1
end

-- puts the drill parts back at rest (after the drill, or when it is cut short)
function Cannon.restPose(gun: Gun)
	if gun.destroyed then
		return
	end
	gun.recoil = 0
	gun.rodWeld.C0 = gun.mount * ROD_REST
	gun.chargeWeld.C0 = gun.mount * CHARGE_REST * ALONG_Z
	gun.ballWeld.C0 = gun.mount * BALL_REST
	if gun.crewWeld and gun.crewHome then
		gun.crewWeld.C0 = gun.crewHome
	end
	gun.charge.Transparency = 0
	gun.ball.Transparency = 0
end

-- A cannonball smashed this gun: every part flies off as wreckage and the seat goes with it.
function Cannon.destroy(gun: Gun, impulse: Vector3, debris: Instance)
	if gun.destroyed then
		return
	end
	gun.destroyed = true
	local occupant = gun.seat.Occupant
	if occupant then
		occupant.Sit = false
	end
	local seatWeld = gun.seat:FindFirstChild("SeatWeld")
	if seatWeld then
		seatWeld:Destroy()
	end
	gun.seat:Destroy()
	local rng = Random.new()
	for _, d in ipairs(gun.model:GetDescendants()) do
		if d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("PointLight") then
			d:Destroy()
		end
	end
	for _, d in ipairs(gun.model:GetChildren()) do
		if d:IsA("BasePart") then
			d:SetAttribute("NavalBreak", nil)
			d.CanCollide = false
			d.CanQuery = false
			d.Massless = false
			if d.Transparency >= 1 then
				d:Destroy()
			else
				d.AssemblyLinearVelocity = impulse
					+ Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(8, 24), rng:NextNumber(-12, 12))
				d.AssemblyAngularVelocity =
					Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-8, 8))
			end
		end
	end
	gun.model.Parent = debris
	Debris:AddItem(gun.model, 3.5)
end

return Cannon
