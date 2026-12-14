--!strict
-- Ship (ModuleScript inside NavalBattle)
-- Builds one low-part trireme in code and sails it on the flood water.
--
-- The ship is an unanchored assembly owned by the server, so players standing on the deck ride along:
-- - AlignPosition (Y only) holds it at the water surface, with a small bob
-- - LinearVelocity (flat plane) moves it forward/back at the speed the helmsman sets
-- - AlignOrientation turns it to the heading the helmsman sets
-- Local axes: the bow points along -Z, +X is starboard (right), the deck top is at Y +1.5.

local ShipThemes = require(script.Parent.ShipThemes)

local Ship = {}

export type Team = { name: string, color: Color3 }

export type Ship = {
	index: number,
	team: Team,
	model: Model,
	root: BasePart,
	helm: VehicleSeat,
	gunSeats: { Seat },
	barrels: { BasePart }, -- barrels[i] belongs to gunSeats[i]; side -1 = port, +1 = starboard
	sides: { number },
	crate: BasePart, -- cannonball crate on deck (Combat.luau adds the prompt)
	standSpots: { CFrame },
	collisionParts: { BasePart },
	hp: number,
	speed: number,
	yaw: number,
	steer: number,
	waterY: number,
	phase: number,
	sinking: boolean,
	sinkStart: number,
	sunk: boolean,
	alignPos: AlignPosition,
	alignOri: AlignOrientation,
	linVel: LinearVelocity,
	hpLabel: TextLabel,
	-- set by Bots.luau when a bot steers this ship (used only while no player sits at the helm)
	botThrottle: number?,
	botSteer: number?,
}

Ship.MAX_HP = 100
local MAX_SPEED = 22 -- studs per second, full ahead
local REVERSE_SPEED = 8 -- studs per second, full astern
local ACCEL = 8 -- studs per second per second
local TURN_RATE = math.rad(32) -- radians per second at full speed
local TURN_RATE_STOPPED = 0.35 -- fraction of TURN_RATE when not moving
local FLOAT_OFFSET = 0.5 -- hull centre above the water surface (deck sits about 2 studs above the water)
local BOB_HEIGHT = 0.3
local BOB_ROLL = math.rad(1.5)
local TURN_LEAN = math.rad(3)
local SINK_SPEED = 3 -- studs per second
local SINK_TIME = 8 -- seconds until a sinking ship is removed
local WALL_PUSH = 2 -- how hard ships are pushed back from the arena edge

local WOOD = Color3.fromRGB(110, 74, 42)
local DARK_WOOD = Color3.fromRGB(70, 46, 26)
local BRONZE = Color3.fromRGB(176, 120, 52)
local IRON = Color3.fromRGB(50, 50, 55)
local SAILCLOTH = Color3.fromRGB(236, 228, 205)

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function forwardOf(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function Ship.new(index: number, team: Team, spawnCFrame: CFrame, waterY: number, parent: Instance): Ship
	local model = Instance.new("Model")
	model.Name = "Ship_" .. team.name
	model:SetAttribute("NavalShip", index)

	local base = CFrame.new(spawnCFrame.Position.X, waterY + FLOAT_OFFSET, spawnCFrame.Position.Z)
		* CFrame.Angles(0, yawOf(spawnCFrame), 0)

	local root = Instance.new("Part")
	root.Name = "Hull"
	root.Size = Vector3.new(12, 3, 30)
	local theme = ShipThemes[team.name]
	local hullColor = if theme then theme.hull else WOOD
	local hullMaterial = if theme then theme.hullMaterial else Enum.Material.Wood
	local trimColor = if theme then theme.trim else DARK_WOOD
	root.Material = hullMaterial
	root.Color = hullColor
	root.CFrame = base
	root.CustomPhysicalProperties = PhysicalProperties.new(2, 0.5, 0.1)
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model
	model.PrimaryPart = root

	local collisionParts: { BasePart } = { root }

	-- adds a part at a local offset, welded to the hull
	local function add(
		className: string,
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		solid: boolean
	): BasePart
		local p = Instance.new(className :: any) :: BasePart
		p.Name = name
		p.Size = size
		p.CFrame = base * offset
		p.Color = color
		p.Material = material
		p.CanCollide = solid
		p.CanTouch = solid
		p.CanQuery = solid
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
		if solid then
			table.insert(collisionParts, p)
		end
		return p
	end

	local function cylinder(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		solid: boolean
	)
		local p = add("Part", name, size, offset, color, material, solid) :: Part
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	-- hull ends, ram and decks
	add("WedgePart", "Bow", Vector3.new(12, 3, 7), CFrame.new(0, 0, -18.5), hullColor, hullMaterial, true)
	add("Part", "Ram", Vector3.new(2, 1.2, 5), CFrame.new(0, -1, -23), BRONZE, Enum.Material.Metal, true)
	add("Part", "Stern", Vector3.new(12, 1.5, 7), CFrame.new(0, 2.25, 11.5), DARK_WOOD, Enum.Material.Wood, true)
	add(
		"WedgePart",
		"SternPost",
		Vector3.new(12, 3, 4),
		CFrame.new(0, 0, 17) * CFrame.Angles(0, math.pi, 0),
		hullColor,
		hullMaterial,
		true
	)
	for _, side in ipairs({ -1, 1 }) do
		add(
			"Part",
			"Rail",
			Vector3.new(0.6, 1.4, 30),
			CFrame.new(side * 5.7, 2.2, 0),
			trimColor,
			Enum.Material.Wood,
			true
		)
	end

	-- climbable ladders on both sides, from below the waterline to the rail, so swimmers can get back aboard
	for _, side in ipairs({ -1, 1 }) do
		local ladder = Instance.new("TrussPart")
		ladder.Name = "Ladder"
		ladder.Size = Vector3.new(2, 8, 2)
		ladder.CFrame = base * CFrame.new(side * 7, -1, 8)
		ladder.Color = DARK_WOOD
		ladder.Material = Enum.Material.Wood
		ladder.Massless = true
		ladder.Parent = model
		local ladderWeld = Instance.new("WeldConstraint")
		ladderWeld.Part0 = root
		ladderWeld.Part1 = ladder
		ladderWeld.Parent = ladder
	end

	-- helm: the helmsman sits here; W/S set the speed, A/D steer
	local helm = Instance.new("VehicleSeat")
	helm.Name = "Helm"
	helm.Size = Vector3.new(2, 1, 2)
	helm.CFrame = base * CFrame.new(0, 3.5, 13)
	helm.Color = DARK_WOOD
	helm.Material = Enum.Material.Wood
	helm.MaxSpeed = 0
	helm.Torque = 0
	helm.HeadsUpDisplay = false
	helm.Massless = true
	helm.Parent = model
	local helmWeld = Instance.new("WeldConstraint")
	helmWeld.Part0 = root
	helmWeld.Part1 = helm
	helmWeld.Parent = helm
	add("Part", "Tiller", Vector3.new(0.4, 2, 0.4), CFrame.new(0, 4.5, 11.6), DARK_WOOD, Enum.Material.Wood, false)

	-- mast, yard and sail in the team colour
	cylinder(
		"Mast",
		Vector3.new(22, 1.2, 1.2),
		CFrame.new(0, 12.5, -2) * CFrame.Angles(0, 0, math.pi / 2),
		DARK_WOOD,
		Enum.Material.Wood,
		true
	)
	local yard =
		add("Part", "Yard", Vector3.new(12, 0.6, 0.6), CFrame.new(0, 21, -2), DARK_WOOD, Enum.Material.Wood, false)
	if not (theme and theme.hideBaseSail) then
		add(
			"Part",
			"Sail",
			Vector3.new(11, 9, 0.3),
			CFrame.new(0, 16.5, -2.6),
			if theme then theme.sail else SAILCLOTH,
			Enum.Material.Fabric,
			false
		)
	end

	-- cannons on both sides: the gunner sits behind each one (Combat.luau fires them)
	local gunSeats: { Seat } = {}
	local barrels: { BasePart } = {}
	local sides: { number } = {}
	for _, side in ipairs({ -1, 1 }) do
		add(
			"Part",
			"CannonCarriage",
			Vector3.new(2, 1, 2),
			CFrame.new(side * 4, 2, -6),
			DARK_WOOD,
			Enum.Material.Wood,
			true
		)
		local barrel = cylinder(
			"Cannon",
			Vector3.new(3.4, 1.1, 1.1),
			CFrame.new(side * 5.3, 2.9, -6),
			IRON,
			Enum.Material.Metal,
			false
		)
		table.insert(barrels, barrel)
		table.insert(sides, side)
		local seat = Instance.new("Seat")
		seat.Name = if side < 0 then "PortGun" else "StarboardGun"
		seat.Size = Vector3.new(2, 0.6, 2)
		seat.CFrame = base
			* CFrame.new(side * 2, 1.8, -6)
			* CFrame.Angles(0, if side < 0 then math.pi / 2 else -math.pi / 2, 0)
		seat.Color = DARK_WOOD
		seat.Material = Enum.Material.Wood
		seat.Massless = true
		seat.Parent = model
		local seatWeld = Instance.new("WeldConstraint")
		seatWeld.Part0 = root
		seatWeld.Part1 = seat
		seatWeld.Parent = seat
		table.insert(gunSeats, seat)
	end

	-- cannonball crate on the deck behind the mast (loaders take balls from it)
	local crate = add(
		"Part",
		"BallCrate",
		Vector3.new(2.4, 1.4, 2.4),
		CFrame.new(0, 2.2, 3),
		DARK_WOOD,
		Enum.Material.Wood,
		false
	)
	for i, x in ipairs({ -0.5, 0.5 }) do
		local ball = add(
			"Part",
			"CrateBall",
			Vector3.one,
			CFrame.new(x, 3, 3 + (i - 1.5) * 0.6),
			IRON,
			Enum.Material.Metal,
			false
		) :: Part
		ball.Shape = Enum.PartType.Ball
	end

	-- the fleet's carved wood and paint (decoration only, see ShipThemes.luau)
	if theme then
		local function deco(
			className: string,
			name: string,
			size: Vector3,
			offset: CFrame,
			color: Color3,
			material: Enum.Material?
		): BasePart
			local p = add(className, name, size, offset, color, material or Enum.Material.SmoothPlastic, false)
			if material == Enum.Material.Neon then
				p.CastShadow = false
			end
			return p
		end
		local d: ShipThemes.Deco = {
			part = function(name, size, offset, color, material)
				return deco("Part", name, size, offset, color, material)
			end,
			wedge = function(name, size, offset, color, material)
				return deco("WedgePart", name, size, offset, color, material)
			end,
			ball = function(name, diameter, offset, color, material)
				local p = deco("Part", name, Vector3.one * diameter, offset, color, material) :: Part
				p.Shape = Enum.PartType.Ball
				return p
			end,
			cyl = function(name, size, offset, color, material)
				local p = deco("Part", name, size, offset, color, material) :: Part
				p.Shape = Enum.PartType.Cylinder
				return p
			end,
			glow = function(part, color, range)
				local light = Instance.new("PointLight")
				light.Color = color
				light.Range = range
				light.Brightness = 2
				light.Parent = part
			end,
			emitter = function(offset, props)
				local a = Instance.new("Attachment")
				a.Name = "Effect"
				a.CFrame = offset
				a.Parent = root
				local e = Instance.new("ParticleEmitter")
				for key, value in pairs(props) do
					(e :: any)[key] = value
				end
				e.Parent = a
			end,
		}
		local ok, err = pcall(theme.decorate, d)
		if not ok then
			warn("Naval Battle: ship decoration failed for " .. team.name .. ": " .. tostring(err))
		end
	end

	-- oars (decoration, no collisions)
	for _, side in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -10, -2, 4, 9 }) do
			add(
				"Part",
				"Oar",
				Vector3.new(8, 0.3, 0.4),
				CFrame.new(side * 9, 0.2, z) * CFrame.Angles(0, 0, -side * 0.35),
				DARK_WOOD,
				Enum.Material.Wood,
				false
			)
		end
	end

	-- name and hull points above the mast
	local board = Instance.new("BillboardGui")
	board.Name = "ShipBoard"
	board.Size = UDim2.fromOffset(170, 44)
	board.StudsOffset = Vector3.new(0, 3, 0)
	board.MaxDistance = 500
	board.AlwaysOnTop = true
	board.Adornee = yard
	board.Parent = yard
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.TextColor3 = team.color
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = board

	-- physics: float, move and turn
	local attachment = Instance.new("Attachment")
	attachment.Name = "ShipAttachment"
	attachment.Parent = root

	local alignPos = Instance.new("AlignPosition")
	alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPos.Attachment0 = attachment
	alignPos.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	alignPos.ForceRelativeTo = Enum.ActuatorRelativeTo.World
	alignPos.Responsiveness = 20
	alignPos.Position = base.Position
	alignPos.Parent = root

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.Attachment0 = attachment
	alignOri.Responsiveness = 12
	alignOri.CFrame = base - base.Position
	alignOri.Parent = root

	local linVel = Instance.new("LinearVelocity")
	linVel.Attachment0 = attachment
	linVel.RelativeTo = Enum.ActuatorRelativeTo.World
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	linVel.PrimaryTangentAxis = Vector3.xAxis
	linVel.SecondaryTangentAxis = Vector3.zAxis
	linVel.PlaneVelocity = Vector2.zero
	linVel.Parent = root

	model.Parent = parent

	local mass = root.AssemblyMass
	alignPos.MaxAxesForce = Vector3.new(0, (mass + 150) * workspace.Gravity * 6, 0)
	alignOri.MaxTorque = mass * 4000
	linVel.MaxForce = mass * 150 -- strong enough to push through terrain water drag
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local ship: Ship = {
		index = index,
		team = team,
		model = model,
		root = root,
		helm = helm,
		gunSeats = gunSeats,
		barrels = barrels,
		sides = sides,
		crate = crate,
		standSpots = { CFrame.new(-2.5, 5, 3), CFrame.new(2.5, 5, 3), CFrame.new(0, 5, 6), CFrame.new(0, 5, -12) },
		collisionParts = collisionParts,
		hp = Ship.MAX_HP,
		speed = 0,
		yaw = yawOf(base),
		steer = 0,
		waterY = waterY,
		phase = index * 1.7,
		sinking = false,
		sinkStart = 0,
		sunk = false,
		alignPos = alignPos,
		alignOri = alignOri,
		linVel = linVel,
		hpLabel = label,
		botThrottle = nil,
		botSteer = nil,
	}
	Ship.updateLabel(ship)
	return ship
end

function Ship.updateLabel(ship: Ship)
	if ship.sinking then
		ship.hpLabel.Text = ship.team.name .. ": SINKING"
	else
		ship.hpLabel.Text = string.format("%s  %d/%d", ship.team.name, math.max(0, math.ceil(ship.hp)), Ship.MAX_HP)
	end
end

-- frees everyone sitting on the ship (a seated character is welded to the ship)
function Ship.unseatAll(ship: Ship)
	local seats: { BasePart } = { ship.helm }
	for _, s in ipairs(ship.gunSeats) do
		table.insert(seats, s)
	end
	for _, seat in ipairs(seats) do
		local occupant = (seat :: any).Occupant :: Humanoid?
		if occupant then
			occupant.Sit = false
		end
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
end

-- returns true if this hit sank the ship
function Ship.damage(ship: Ship, amount: number): boolean
	if ship.sinking or amount <= 0 then
		return false
	end
	ship.hp -= amount
	if ship.hp <= 0 then
		ship.hp = 0
		ship.sinking = true
		ship.sinkStart = os.clock()
		ship.speed = 0
		Ship.unseatAll(ship)
		Ship.updateLabel(ship)
		return true
	end
	Ship.updateLabel(ship)
	return false
end

-- called every frame by the round loop
function Ship.step(ship: Ship, dt: number, now: number, center: Vector3, limit: number, locked: boolean)
	if ship.sunk or not ship.root.Parent then
		return
	end

	if ship.sinking then
		local t = now - ship.sinkStart
		ship.linVel.PlaneVelocity = Vector2.zero
		ship.alignPos.Position = Vector3.new(0, ship.waterY + FLOAT_OFFSET - t * SINK_SPEED, 0)
		ship.alignOri.CFrame = CFrame.Angles(0, ship.yaw, 0)
			* CFrame.Angles(math.rad(math.min(t * 5, 25)), 0, math.rad(math.min(t * 3, 12)))
		if t > SINK_TIME then
			ship.sunk = true
			ship.model:Destroy()
		end
		return
	end

	local throttle, steer = 0, 0
	if not locked and ship.helm.Occupant then
		throttle = ship.helm.ThrottleFloat
		steer = ship.helm.SteerFloat
	elseif not locked and ship.botThrottle then
		throttle = ship.botThrottle :: number
		steer = ship.botSteer or 0
	end

	local target = if throttle >= 0 then throttle * MAX_SPEED else throttle * REVERSE_SPEED
	ship.speed += math.clamp(target - ship.speed, -ACCEL * dt, ACCEL * dt)
	local turnScale = TURN_RATE_STOPPED + (1 - TURN_RATE_STOPPED) * math.min(1, math.abs(ship.speed) / MAX_SPEED)
	ship.yaw -= steer * TURN_RATE * turnScale * dt
	ship.steer = steer

	local velocity = forwardOf(ship.yaw) * ship.speed
	local pos = ship.root.Position
	local offset = Vector3.new(pos.X - center.X, 0, pos.Z - center.Z)
	local r = offset.Magnitude
	if r > limit and r > 0 then
		local out = offset / r
		local outward = velocity:Dot(out)
		if outward > 0 then
			velocity -= out * outward
		end
		velocity -= out * (r - limit) * WALL_PUSH
	end
	ship.linVel.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)

	local bob = math.sin(now * 1.3 + ship.phase)
	ship.alignPos.Position = Vector3.new(0, ship.waterY + FLOAT_OFFSET + bob * BOB_HEIGHT, 0)
	ship.alignOri.CFrame = CFrame.Angles(0, ship.yaw, 0)
		* CFrame.Angles(math.cos(now * 1.1 + ship.phase) * BOB_ROLL * 0.5, 0, bob * BOB_ROLL + steer * TURN_LEAN)

	-- the helm seat may hand physics to the helmsman's client; keep the server in charge
	pcall(function()
		if ship.root:GetNetworkOwner() ~= nil then
			ship.root:SetNetworkOwner(nil)
		end
	end)
end

-- the ship's forward speed vector as the helm commands it (used for ramming)
function Ship.velocity(ship: Ship): Vector3
	return forwardOf(ship.yaw) * ship.speed
end

function Ship.destroy(ship: Ship)
	Ship.unseatAll(ship)
	ship.sunk = true
	ship.model:Destroy()
end

return Ship
