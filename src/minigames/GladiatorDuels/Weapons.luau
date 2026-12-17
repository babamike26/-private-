--!strict
-- Weapons.luau (child of GladiatorDuels)
-- The weapon pool, and the code that builds a weapon and puts it in a fighter's right hand.
--
-- Two-handed weapons (Jon, 2026-12-14, from a longsword reference sheet): a long hilt, the right hand under the
-- guard and the left hand lower down by the pommel. The right hand is welded to the hilt; the left hand is
-- pulled to it ("PD_OffHandPull"). Pole weapons (spear, trident), the flail, three Roman arms (gladius, sica, dolabra) and three silly ones
-- (whip, tuna, frying pan) were added later that day.
--
-- Every weapon is built with its grip at the origin and the blade pointing along +Y.
-- One part per weapon is the "Edge": the only part that deals damage. It carries the weapon's mass, so a heavy
-- head (mace) swings slower but hits harder. Every weapon part is a "guard": a blade that touches it is parried.
--
-- Control: the grip is pulled by an AlignPosition and an AlignOrientation towards the attachment
-- "PD_WeaponTarget" on the HumanoidRootPart. The fighter's own client moves that target from mouse / touch /
-- stick input every frame. Their force and torque limits are the fighter's "arm strength": a heavier weapon
-- accelerates slower under the same force.
--
-- Looks: each Edge has a Trail ("PD_Trail", off by default). Every client switches trails on while a weapon
-- is moving fast and plays the swing sound (see GladiatorDuelsClient).

local AssetService = game:GetService("AssetService")
local Debris = game:GetService("Debris")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelAssets = require(ReplicatedStorage:WaitForChild("ModelAssets"))

local Weapons = {}

export type Def = {
	Id: string,
	Name: string,
	Weight: number, -- damage multiplier
	Mass: number, -- physical mass of the Edge part
	Reach: number, -- grip to tip, studs (used to validate hits)
	DamageType: string, -- "Sharp" (cuts: wears joints down fast), "Blunt" (heavy knockback, can break a joint in one hit) "Pierce" (weak cuts, strong thrusts), "Lash" (the whip: stings) or "Slap" (little damage, big knockback)
	OffGrip: number?, -- studs between the hands on the shaft (default OFF_GRIP); pole weapons hold wider
	Shield: boolean?, -- one-handed: the left hand carries a shield instead of holding the hilt
	-- Weight feel (optional; defaults ARM_FORCE, ARM_SPEED, ARM_RESPONSIVENESS, WRIST_RESPONSIVENESS). A lower
	-- force and responsiveness make the weapon lag the aim, build up speed and carry on past it.
	ArmForce: number?,
	ArmSpeed: number?,
	ArmResponsiveness: number?,
	WristResponsiveness: number?,
}

export type Rig = {
	Def: Def,
	Model: Model,
	Handle: BasePart,
	Edge: BasePart,
	Probe: BasePart, -- unseen copy of the Edge, a little bigger: what it overlaps counts as touched by the edge
	Grip: Attachment,
	OffHand: AlignPosition?, -- pulls the left hand to the hilt (nil if the rig has no left hand, or a shield)
	Shield: Model?, -- the shield on the left hand (Def.Shield)
	ShieldWeld: Weld?,
	Weld: Weld,
	AlignPos: AlignPosition,
	AlignRot: AlignOrientation,
}

-- Matched loadouts: both fighters in a duel get the same one.
-- Since 2026-12-16 (J-Rose: "keep it simple for the kids and teens"): every duel is gladius and shield.
Weapons.Pool = {
	{
		-- Dec 17 (J-Rose: "realistic feeling weight", "stronger hits"): a heavier blade pulled by a softer arm, so
		-- the sword builds up speed, swings on past the aim and hits hard; the wrist lets the blade trail the hand.
		Id = "GladiusShield",
		Name = "Gladius and shield",
		Weight = 1.1,
		Mass = 4,
		Reach = 3.4,
		DamageType = "Sharp",
		Shield = true,
		ArmForce = 6500, -- 5200 / 28 felt "a little sluggish" (J-Rose); the client adds more in fast swings
		ArmSpeed = 160,
		ArmResponsiveness = 38,
		WristResponsiveness = 30,
	},
} :: { Def }

-- Hidden: built and equippable, but not picked at random since 2026-12-16. The test attribute DuelsWeapon
-- (a weapon Id) still gives one.
Weapons.Hidden = {
	{ Id = "Longsword", Name = "Longsword", Weight = 1.0, Mass = 4, Reach = 4.8, DamageType = "Sharp" },
	{ Id = "Mace", Name = "War mace", Weight = 1.35, Mass = 5, Reach = 4.5, DamageType = "Blunt" },
	-- Pole weapons: long reach, strong thrusts, weak cuts. Held with the hands wide apart.
	{ Id = "Spear", Name = "Spear", Weight = 0.8, Mass = 2.5, Reach = 6.9, DamageType = "Pierce", OffGrip = 1.5 },
	{ Id = "Trident", Name = "Trident", Weight = 0.95, Mass = 3.5, Reach = 6.3, DamageType = "Pierce", OffGrip = 1.5 },
	-- Roman arms: the legionary's short sword, the Thracian gladiator's curved blade, the legionary's pick-axe.
	{ Id = "Gladius", Name = "Gladius", Weight = 0.9, Mass = 2.5, Reach = 3.4, DamageType = "Sharp", OffGrip = 0.5 },
	{ Id = "Sica", Name = "Sica", Weight = 0.95, Mass = 2.5, Reach = 3.7, DamageType = "Sharp", OffGrip = 0.5 },
	{ Id = "Dolabra", Name = "Dolabra", Weight = 1.25, Mass = 4.5, Reach = 4.0, DamageType = "Sharp" },
	-- Silly ones. The tuna and the pan slap: little damage, a lot of knockback.
	{ Id = "Tuna", Name = "Big tuna", Weight = 0.7, Mass = 3, Reach = 4.6, DamageType = "Slap" },
	{ Id = "Pan", Name = "Frying pan", Weight = 0.75, Mass = 3, Reach = 3.6, DamageType = "Slap", OffGrip = 0.6 },
} :: { Def }

-- Shelved: built and equippable, but never picked at random. Only the test attribute DuelsWeapon gives one.
-- Flail (shelved 2026-12-14, Jon: the chain physics felt janky in the BabaAI playtest; to return to later): the
-- spiked ball hangs from the handle on a chain (a rope constraint), so it whips round faster than the hand.
Weapons.Shelved = {
	{ Id = "Flail", Name = "Flail", Weight = 1.2, Mass = 4, Reach = 4.8, DamageType = "Blunt" },
	-- Whip (shelved 2026-12-14, Jon: "not it" in the BabaAI playtest): a chain of loose links with a stinging tip.
	{ Id = "Whip", Name = "Whip", Weight = 0.6, Mass = 0.6, Reach = 5.4, DamageType = "Lash" },
} :: { Def }

-- Arm strength. Tune these first if swings feel too floaty (raise) or too twitchy (lower).
local ARM_FORCE = 7000 -- AlignPosition.MaxForce on the grip (its reaction pushes the body: too high tosses it)
local ARM_SPEED = 90 -- AlignPosition.MaxVelocity, studs/s
local ARM_RESPONSIVENESS = 80
local WRIST_TORQUE = 8000 -- AlignOrientation.MaxTorque on the grip
local WRIST_SPEED = 26 -- AlignOrientation.MaxAngularVelocity, rad/s
local WRIST_RESPONSIVENESS = 80
local GRIP_TILT = math.rad(45) -- blade tilt from the line of the arm towards the front of the fist
local OFF_GRIP = 0.85 -- the left hand holds the hilt this far below the right hand (towards the pommel)
local OFF_HAND_FORCE = 2600 -- how hard the left hand is held to the hilt
local PROBE_MARGIN = 0.3 -- studs round the edge that count as touching it
local FLAIL_CHAIN = 1.5 -- studs of chain between the flail's handle and its ball
local WHIP_LINKS, WHIP_LINK = 5, 0.75 -- the whip's loose links, and the length of each in studs

local STEEL = Color3.fromRGB(196, 200, 206)
local BRONZE = Color3.fromRGB(176, 124, 58)
local WOOD = Color3.fromRGB(105, 70, 40)
local LEATHER = Color3.fromRGB(70, 45, 30)

-- Collision groups (registered once per server):
-- PD_Body: a fighter's limbs. PD_Root: HumanoidRootParts. PD_Edge: a weapon's Edge and Handle (the blade and
-- hilt, the mace's head and shaft). PD_Weapon: the rest of a weapon (guard, pommel, flanges).
-- A weapon's Edge and Handle collide with bodies and deflect off them; they are kept off their owner's own body
-- with NoCollisionConstraints (Equip). The small parts only clash with other weapons.
function Weapons.SetupCollisionGroups()
	for _, name in ipairs({ "PD_Body", "PD_Root", "PD_Weapon", "PD_Edge", "PD_Limb" }) do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	PhysicsService:CollisionGroupSetCollidable("PD_Body", "PD_Body", true)
	PhysicsService:CollisionGroupSetCollidable("PD_Body", "PD_Root", false)
	PhysicsService:CollisionGroupSetCollidable("PD_Body", "PD_Weapon", false)
	PhysicsService:CollisionGroupSetCollidable("PD_Root", "PD_Weapon", false)
	PhysicsService:CollisionGroupSetCollidable("PD_Root", "PD_Root", true)
	PhysicsService:CollisionGroupSetCollidable("PD_Weapon", "PD_Weapon", true)
	PhysicsService:CollisionGroupSetCollidable("PD_Edge", "PD_Body", true)
	PhysicsService:CollisionGroupSetCollidable("PD_Edge", "PD_Root", false)
	PhysicsService:CollisionGroupSetCollidable("PD_Edge", "PD_Weapon", true)
	PhysicsService:CollisionGroupSetCollidable("PD_Edge", "PD_Edge", true)
	-- PD_Limb: the solid shells round a standing fighter's arms and legs (Ragdoll.Setup). Only blades, hilts and
	-- shields meet them; they never touch the ground, bodies or each other, so they cannot disturb the stance.
	for _, other in ipairs({ "Default", "PD_Body", "PD_Root", "PD_Weapon", "PD_Limb" }) do
		PhysicsService:CollisionGroupSetCollidable("PD_Limb", other, false)
	end
	PhysicsService:CollisionGroupSetCollidable("PD_Limb", "PD_Edge", true)
end

-- Blender models (duel_weapons_v01, Model Factory, Dec 17): a mesh for looks only, welded over the simple parts,
-- which stay as the invisible physics and hit shapes. Until the set is uploaded and in ModelAssets (Mailbox
-- J-005), or if loading fails, the simple parts are shown as before.
-- Offsets: the mesh centre from the weapon's grip (the set's README).
local MESH_SET = "duel_weapons_v01"
local MESH_OFFSET: { [string]: CFrame } = {
	Gladius = CFrame.new(0, 1.0, 0),
	Shield = CFrame.new(0, -0.43, 0),
}
local meshCache: { [string]: MeshPart | false } = {}

-- A copy of the named mesh, or nil if it is not uploaded yet or could not be loaded.
local function loadMesh(name: string): MeshPart?
	local cached = meshCache[name]
	if cached == nil then
		cached = false
		local set = ModelAssets[MESH_SET]
		local asset = set and set[name]
		if asset then
			local ok, part = pcall(function()
				return AssetService:CreateMeshPartAsync(asset.mesh)
			end)
			if ok and part then
				if asset.texture then
					part.TextureID = asset.texture
				end
				cached = part
			else
				warn("Gladiator Duels: could not load mesh " .. name .. ": " .. tostring(part))
			end
		end
		meshCache[name] = cached
	end
	return if cached then cached:Clone() else nil
end

-- Puts the mesh `name` on a weapon built at the origin (grip at the origin) and hides the simple parts.
local function dressWithMesh(model: Model, name: string)
	local mesh = loadMesh(name)
	if not mesh then
		return
	end
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
	mesh.Name = "PD_Look"
	mesh.CFrame = MESH_OFFSET[name] or CFrame.identity
	mesh.Anchored = false
	mesh.Massless = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.CastShadow = false
	mesh.Parent = model
end

-- Makes one weapon part. cf is the part's CFrame relative to the grip (blade along +Y).
local function makePart(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = true
	p.Massless = true
	p.CastShadow = false
	p.CollisionGroup = "PD_Weapon"
	p.Parent = model
	return p
end

-- Gives a part a set mass (Roblox density is clamped to 0.01..100).
local function setMass(part: BasePart, mass: number)
	local volume = part.Size.X * part.Size.Y * part.Size.Z
	if part.Shape == Enum.PartType.Ball then
		volume = math.pi / 6 * part.Size.X ^ 3
	end
	local density = math.clamp(mass / volume, 0.01, 100)
	part.CustomPhysicalProperties = PhysicalProperties.new(density, 0.2, 0.5, 1, 10) -- slippery and springy: a weapon glances off what it hits
	part.Massless = false
end

local function weldTo(part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame, name: string): Weld
	local w = Instance.new("Weld")
	w.Name = name
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.C1 = c1
	w.Parent = part1
	return w
end

-- Welds every other part of a model to its main part, keeping their current offsets. Parts marked PD_OnEdge
-- are welded to the edge instead. An edge marked PD_Loose and parts marked PD_Free are not welded at all (the
-- flail's ball and the whip's links: they hang from the handle).
local function weldModel(model: Model, main: BasePart, edge: BasePart)
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and d ~= main then
			if (d == edge and edge:GetAttribute("PD_Loose")) or d:GetAttribute("PD_Free") then
				continue
			end
			local to = if d ~= edge and d:GetAttribute("PD_OnEdge") then edge else main
			weldTo(to, d, to.CFrame:Inverse() * d.CFrame, CFrame.identity, "PD_PartWeld")
		end
	end
end

-- A swing trail along the edge, from `from` to `to` (in the edge's space). Off until a client switches it on.
local function addTrail(edge: BasePart, from: Vector3, to: Vector3)
	local a0 = Instance.new("Attachment")
	a0.Name = "PD_TrailA"
	a0.Position = from
	a0.Parent = edge
	local a1 = Instance.new("Attachment")
	a1.Name = "PD_TrailB"
	a1.Position = to
	a1.Parent = edge
	local trail = Instance.new("Trail")
	trail.Name = "PD_Trail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.18
	trail.MinLength = 0.05
	trail.FaceCamera = false
	trail.LightEmission = 0.4
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 245, 225))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Enabled = false
	trail.Parent = edge
end

-- Builds the weapon model at the origin. Returns the model, the handle, the edge, and the grip as a CFrame in
-- the handle's space, and the hit probe.
local function buildWeapon(def: Def): (Model, BasePart, BasePart, CFrame, BasePart)
	local model = Instance.new("Model")
	model.Name = "PD_Weapon"
	model:SetAttribute("WeaponId", def.Id)
	local handle: BasePart
	local edge: BasePart

	if def.Id == "Mace" then
		handle = makePart(model, "Handle", Vector3.new(0.3, 4.6, 0.3), CFrame.new(0, 1.0, 0), WOOD, Enum.Material.Wood)
		makePart(model, "Cap", Vector3.new(0.4, 0.25, 0.4), CFrame.new(0, -1.35, 0), BRONZE, Enum.Material.Metal)
		edge = makePart(
			model,
			"Edge",
			Vector3.new(1.3, 1.3, 1.3),
			CFrame.new(0, 3.6, 0),
			STEEL,
			Enum.Material.DiamondPlate,
			Enum.PartType.Ball
		)
		for i = 0, 3 do
			local a = i * math.pi / 2
			makePart(
				model,
				"Flange",
				Vector3.new(0.15, 1.1, 0.6),
				CFrame.new(0, 3.6, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 0.55),
				BRONZE,
				Enum.Material.Metal
			)
		end
		addTrail(edge, Vector3.new(0, -0.5, 0), Vector3.new(0, 0.5, 0))
	elseif def.Id == "Spear" then
		-- Shaft from 2.6 below the grip to 5.2 above it, a leaf-shaped head, a bronze butt spike.
		handle =
			makePart(model, "Handle", Vector3.new(0.24, 7.8, 0.24), CFrame.new(0, 1.3, 0), WOOD, Enum.Material.Wood)
		makePart(model, "Butt", Vector3.new(0.3, 0.4, 0.3), CFrame.new(0, -2.75, 0), BRONZE, Enum.Material.Metal)
		makePart(model, "Socket", Vector3.new(0.34, 0.5, 0.34), CFrame.new(0, 5.2, 0), BRONZE, Enum.Material.Metal)
		edge = makePart(model, "Edge", Vector3.new(0.5, 1.4, 0.14), CFrame.new(0, 6.1, 0), STEEL, Enum.Material.Metal)
		makePart(model, "Point", Vector3.new(0.26, 0.35, 0.1), CFrame.new(0, 6.95, 0), STEEL, Enum.Material.Metal)
		addTrail(edge, Vector3.new(0, -0.7, 0), Vector3.new(0, 0.85, 0))
	elseif def.Id == "Trident" then
		-- Shaft, a cross bar and three prongs. The Edge is an unseen slab over the three prongs, so any of them hits.
		handle =
			makePart(model, "Handle", Vector3.new(0.26, 7.0, 0.26), CFrame.new(0, 0.9, 0), WOOD, Enum.Material.Wood)
		makePart(model, "Butt", Vector3.new(0.32, 0.35, 0.32), CFrame.new(0, -2.7, 0), BRONZE, Enum.Material.Metal)
		makePart(model, "Bar", Vector3.new(1.5, 0.22, 0.22), CFrame.new(0, 4.5, 0), BRONZE, Enum.Material.Metal)
		for _, x in ipairs({ -0.64, 0, 0.64 }) do
			local long = if x == 0 then 1.9 else 1.5
			makePart(
				model,
				"Prong",
				Vector3.new(0.18, long, 0.14),
				CFrame.new(x, 4.5 + long / 2, 0),
				STEEL,
				Enum.Material.Metal
			)
		end
		edge = makePart(model, "Edge", Vector3.new(1.5, 1.8, 0.16), CFrame.new(0, 5.5, 0), STEEL, Enum.Material.Metal)
		edge.Transparency = 1
		addTrail(edge, Vector3.new(0, -0.9, 0), Vector3.new(0, 0.9, 0))
	elseif def.Id == "Flail" then
		-- A short two-handed handle; the spiked ball hangs from its top on a chain.
		handle = makePart(model, "Handle", Vector3.new(0.3, 3.0, 0.3), CFrame.new(0, 0.1, 0), WOOD, Enum.Material.Wood)
		makePart(model, "Cap", Vector3.new(0.4, 0.25, 0.4), CFrame.new(0, -1.45, 0), BRONZE, Enum.Material.Metal)
		makePart(model, "Ring", Vector3.new(0.42, 0.2, 0.42), CFrame.new(0, 1.6, 0), BRONZE, Enum.Material.Metal)
		edge = makePart(
			model,
			"Edge",
			Vector3.new(1.15, 1.15, 1.15),
			CFrame.new(0, 1.7 + FLAIL_CHAIN + 0.55, 0),
			STEEL,
			Enum.Material.DiamondPlate,
			Enum.PartType.Ball
		)
		edge:SetAttribute("PD_Loose", true)
		for n = 0, 5 do
			-- six spikes: along each axis of the ball
			local dir = Vector3.FromAxis(Enum.Axis:GetEnumItems()[n % 3 + 1]) * (if n < 3 then 1 else -1)
			local spike = makePart(
				model,
				"Spike",
				Vector3.new(0.16, 0.16, 0.5),
				CFrame.lookAt(
					edge.Position + dir * 0.7,
					edge.Position + dir * 2,
					if math.abs(dir.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
				),
				BRONZE,
				Enum.Material.Metal
			)
			spike:SetAttribute("PD_OnEdge", true)
		end
		local top = Instance.new("Attachment")
		top.Name = "PD_ChainTop"
		top.Position = Vector3.new(0, 1.6, 0)
		top.Parent = handle
		local ball = Instance.new("Attachment")
		ball.Name = "PD_ChainBall"
		ball.Position = Vector3.new(0, -0.55, 0)
		ball.Parent = edge
		local chain = Instance.new("RopeConstraint")
		chain.Name = "PD_Chain"
		chain.Attachment0 = top
		chain.Attachment1 = ball
		chain.Length = FLAIL_CHAIN
		chain.Restitution = 0.1
		chain.Visible = true
		chain.Thickness = 0.12
		chain.Color = BrickColor.new("Dark stone grey")
		chain.Parent = handle
		-- The ball does not knock against its own handle.
		local off = Instance.new("NoCollisionConstraint")
		off.Name = "PD_OwnHandle"
		off.Part0 = edge
		off.Part1 = handle
		off.Parent = edge
		addTrail(edge, Vector3.new(0, -0.5, 0), Vector3.new(0, 0.5, 0))
	elseif def.Id == "Gladius" or def.Id == "GladiusShield" then
		handle =
			makePart(model, "Handle", Vector3.new(0.28, 1.3, 0.28), CFrame.new(0, -0.3, 0), WOOD, Enum.Material.Wood)
		makePart(model, "Guard", Vector3.new(0.8, 0.25, 0.45), CFrame.new(0, 0.45, 0), BRONZE, Enum.Material.Metal)
		makePart(
			model,
			"Pommel",
			Vector3.new(0.5, 0.5, 0.5),
			CFrame.new(0, -1.1, 0),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		edge = makePart(model, "Edge", Vector3.new(0.55, 2.4, 0.14), CFrame.new(0, 1.75, 0), STEEL, Enum.Material.Metal)
		makePart(model, "Point", Vector3.new(0.3, 0.4, 0.1), CFrame.new(0, 3.1, 0), STEEL, Enum.Material.Metal)
		addTrail(edge, Vector3.new(0, -1.1, 0), Vector3.new(0, 1.3, 0))
		dressWithMesh(model, "Gladius")
	elseif def.Id == "Sica" then
		-- A straight lower blade and a tip that bends forward.
		handle = makePart(
			model,
			"Handle",
			Vector3.new(0.28, 1.3, 0.28),
			CFrame.new(0, -0.3, 0),
			LEATHER,
			Enum.Material.Fabric
		)
		makePart(model, "Guard", Vector3.new(0.6, 0.2, 0.4), CFrame.new(0, 0.42, 0), BRONZE, Enum.Material.Metal)
		edge = makePart(model, "Edge", Vector3.new(0.42, 2.0, 0.12), CFrame.new(0, 1.5, 0), STEEL, Enum.Material.Metal)
		makePart(
			model,
			"Curve",
			Vector3.new(0.36, 1.3, 0.11),
			CFrame.new(0, 2.5, 0) * CFrame.Angles(0, 0, math.rad(-28)) * CFrame.new(0, 0.6, 0),
			STEEL,
			Enum.Material.Metal
		)
		addTrail(edge, Vector3.new(0, -0.9, 0), Vector3.new(0, 1.9, 0))
	elseif def.Id == "Dolabra" then
		-- Pick-axe: an axe blade on one side of the head, a pick on the other.
		handle =
			makePart(model, "Handle", Vector3.new(0.28, 4.0, 0.28), CFrame.new(0, 0.8, 0), WOOD, Enum.Material.Wood)
		makePart(model, "Head", Vector3.new(0.5, 0.5, 0.4), CFrame.new(0, 2.9, 0), STEEL, Enum.Material.Metal)
		edge = makePart(model, "Edge", Vector3.new(1.0, 1.1, 0.14), CFrame.new(0.7, 2.9, 0), STEEL, Enum.Material.Metal)
		makePart(model, "Pick", Vector3.new(0.9, 0.22, 0.2), CFrame.new(-0.65, 2.9, 0), STEEL, Enum.Material.Metal)
		addTrail(edge, Vector3.new(0.4, -0.5, 0), Vector3.new(0.4, 0.5, 0))
	elseif def.Id == "Whip" then
		-- A handle and a chain of loose links joined end to end; the weighted tip is the Edge. The links do not
		-- collide with anything: only the tip stings.
		handle = makePart(
			model,
			"Handle",
			Vector3.new(0.26, 1.8, 0.26),
			CFrame.new(0, -0.1, 0),
			LEATHER,
			Enum.Material.Fabric
		)
		local function joint(a: BasePart, aAt: Vector3, b: BasePart, bAt: Vector3)
			local a0 = Instance.new("Attachment")
			a0.Position = aAt
			a0.Parent = a
			local a1 = Instance.new("Attachment")
			a1.Position = bAt
			a1.Parent = b
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = "PD_WhipJoint"
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.Parent = b
		end
		local last: BasePart, lastTop = handle, Vector3.new(0, 0.9, 0)
		local y = 0.8
		for _ = 1, WHIP_LINKS do
			local link = makePart(
				model,
				"Link",
				Vector3.new(0.13, WHIP_LINK, 0.13),
				CFrame.new(0, y + WHIP_LINK / 2, 0),
				LEATHER,
				Enum.Material.Fabric
			)
			link.CanCollide = false
			link.CanQuery = false
			link:SetAttribute("PD_Free", true)
			joint(last, lastTop, link, Vector3.new(0, -WHIP_LINK / 2, 0))
			last, lastTop = link, Vector3.new(0, WHIP_LINK / 2, 0)
			y += WHIP_LINK
		end
		edge = makePart(
			model,
			"Edge",
			Vector3.new(0.4, 0.4, 0.4),
			CFrame.new(0, y + 0.2, 0),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		edge:SetAttribute("PD_Loose", true)
		joint(last, lastTop, edge, Vector3.new(0, -0.2, 0))
		local off = Instance.new("NoCollisionConstraint")
		off.Name = "PD_OwnHandle"
		off.Part0 = edge
		off.Part1 = handle
		off.Parent = edge
		addTrail(edge, Vector3.new(0, -0.2, 0), Vector3.new(0, 0.2, 0))
	elseif def.Id == "Tuna" then
		-- Held by the tail.
		local FISH = Color3.fromRGB(110, 140, 170)
		handle = makePart(
			model,
			"Handle",
			Vector3.new(0.35, 1.6, 0.25),
			CFrame.new(0, -0.2, 0),
			FISH,
			Enum.Material.SmoothPlastic
		)
		makePart(model, "Tail", Vector3.new(1.3, 0.5, 0.12), CFrame.new(0, -1.1, 0), FISH, Enum.Material.SmoothPlastic)
		edge = makePart(
			model,
			"Edge",
			Vector3.new(1.0, 2.8, 0.6),
			CFrame.new(0, 2.0, 0),
			FISH,
			Enum.Material.SmoothPlastic
		)
		makePart(
			model,
			"Head",
			Vector3.new(0.95, 0.95, 0.95),
			CFrame.new(0, 3.5, 0),
			Color3.fromRGB(150, 175, 200),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		makePart(model, "Fin", Vector3.new(0.12, 0.9, 0.7), CFrame.new(0, 2.2, 0.55), FISH, Enum.Material.SmoothPlastic)
		for _, z in ipairs({ -0.4, 0.4 }) do
			makePart(
				model,
				"Eye",
				Vector3.new(0.2, 0.2, 0.2),
				CFrame.new(0.2, 3.6, z),
				Color3.new(0, 0, 0),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
		addTrail(edge, Vector3.new(0, -1.2, 0), Vector3.new(0, 1.4, 0))
	elseif def.Id == "Pan" then
		local IRON = Color3.fromRGB(45, 45, 50)
		handle = makePart(model, "Handle", Vector3.new(0.24, 2.2, 0.24), CFrame.new(0, 0, 0), WOOD, Enum.Material.Wood)
		-- A cylinder's axis is its X: the pan lies flat across the handle's end, face towards the front.
		edge = makePart(
			model,
			"Edge",
			Vector3.new(0.3, 1.9, 1.9),
			CFrame.new(0, 2.0, 0) * CFrame.Angles(0, math.rad(90), 0),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addTrail(edge, Vector3.new(0, -0.9, 0), Vector3.new(0, 0.9, 0))
	else -- Longsword: hilt long enough for two hands, a wide cross guard, a tapered point
		handle = makePart(
			model,
			"Handle",
			Vector3.new(0.28, 1.8, 0.28),
			CFrame.new(0, -0.5, 0),
			LEATHER,
			Enum.Material.Fabric
		)
		makePart(model, "Guard", Vector3.new(1.5, 0.2, 0.35), CFrame.new(0, 0.5, 0), BRONZE, Enum.Material.Metal)
		makePart(
			model,
			"Pommel",
			Vector3.new(0.45, 0.45, 0.45),
			CFrame.new(0, -1.55, 0),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		edge = makePart(model, "Edge", Vector3.new(0.42, 3.9, 0.12), CFrame.new(0, 2.55, 0), STEEL, Enum.Material.Metal)
		makePart(model, "Point", Vector3.new(0.26, 0.4, 0.1), CFrame.new(0, 4.6, 0), STEEL, Enum.Material.Metal)
		addTrail(edge, Vector3.new(0, -1.7, 0), Vector3.new(0, 1.95, 0))
	end

	setMass(edge, def.Mass)
	setMass(handle, 0.5)
	edge.CollisionGroup = "PD_Edge"
	handle.CollisionGroup = "PD_Edge"
	edge:SetAttribute("PD_Edge", true)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p.Name ~= "PD_Look" then
			p:SetAttribute("PD_Guard", true)
		end
	end
	-- The edge collides with what it hits, so it rarely gets inside it. Hits are found with this probe instead.
	local probe = makePart(
		model,
		"Probe",
		edge.Size + Vector3.one * (PROBE_MARGIN * 2),
		edge.CFrame,
		STEEL,
		Enum.Material.SmoothPlastic,
		(edge :: Part).Shape
	)
	probe.Transparency = 1
	probe.CanCollide = false
	probe.CanQuery = false
	model.PrimaryPart = handle
	if edge:GetAttribute("PD_Loose") then
		probe:SetAttribute("PD_OnEdge", true)
	end
	weldModel(model, handle, edge)
	local grip = handle.CFrame:Inverse() -- the grip (origin) in the handle's space
	return model, handle, edge, grip, probe
end

-- The shield: a red legionary's board with a bronze rim and boss, held by a grip behind the boss. Built with the
-- grip at the origin; the board's face points along -Y (out of the fist), its height along Z, its width along X.
-- Every part is a guard (a blade that touches it is blocked) and marked PD_Shield (blocks are counted).
local SHIELD_SIZE = Vector3.new(2.3, 0.22, 3.0)
local SHIELD_RED = Color3.fromRGB(150, 30, 30)
local function buildShield(): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "PD_Shield"
	local board = makePart(model, "Board", SHIELD_SIZE, CFrame.new(0, -0.45, 0), SHIELD_RED, Enum.Material.Wood)
	local rimT = 0.16
	for _, z in ipairs({ -1, 1 }) do
		makePart(
			model,
			"Rim",
			Vector3.new(SHIELD_SIZE.X + rimT, 0.26, rimT),
			CFrame.new(0, -0.45, z * SHIELD_SIZE.Z / 2),
			BRONZE,
			Enum.Material.Metal
		)
	end
	for _, x in ipairs({ -1, 1 }) do
		makePart(
			model,
			"Rim",
			Vector3.new(rimT, 0.26, SHIELD_SIZE.Z),
			CFrame.new(x * SHIELD_SIZE.X / 2, -0.45, 0),
			BRONZE,
			Enum.Material.Metal
		)
	end
	makePart(
		model,
		"Boss",
		Vector3.new(0.7, 0.7, 0.7),
		CFrame.new(0, -0.6, 0),
		BRONZE,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			p:SetAttribute("PD_Guard", true)
			p:SetAttribute("PD_Shield", true)
		end
	end
	dressWithMesh(model, "Shield")
	model.PrimaryPart = board
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") and p ~= board then
			weldTo(board, p, board.CFrame:Inverse() * p.CFrame, CFrame.identity, "PD_PartWeld")
		end
	end
	return model, board
end

local function findPart(character: Model, names: { string }): BasePart?
	for _, n in ipairs(names) do
		local p = character:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return nil
end

-- Builds the weapon and puts it in the fighter's right hand.
function Weapons.Equip(character: Model, def: Def): Rig?
	local rightHand = findPart(character, { "RightHand", "Right Arm" })
	if not rightHand then
		return nil
	end
	local isR15 = rightHand.Name == "RightHand"
	local model, handle, edge, grip, probe = buildWeapon(def)

	-- Hand space: weapon +Y (the blade) runs on along the arm (hand -Y), tilted GRIP_TILT towards the front of
	-- the fist (hand -Z). With the blade roughly in line with the arm, the hand target and the blade direction
	-- the client sets agree, so the wrist never has to twist the weapon round behind the arm.
	local handGrip = (isR15 and CFrame.new(0, -0.15, 0) or CFrame.new(0, -1, 0))
		* CFrame.Angles(math.pi + GRIP_TILT, 0, 0)
	model:PivotTo(rightHand.CFrame * handGrip * grip:Inverse())
	-- Shield on the left hand, put on before the no-collision pass below so the own blade never hits it.
	local leftHand = findPart(character, { "LeftHand", "Left Arm" })
	local shield: Model? = nil
	local shieldWeld: Weld? = nil
	if def.Shield and leftHand then
		local s, board = buildShield()
		-- With the forearm pointing forward (DuelPose), the hand's Z axis stands upright: so does the shield's long side.
		local handHold = if leftHand.Name == "LeftHand" then CFrame.new(0, -0.15, 0) else CFrame.new(0, -1, 0)
		s:PivotTo(leftHand.CFrame * handHold)
		s.Parent = character
		shieldWeld = weldTo(leftHand, board, handHold * CFrame.new(0, -0.45, 0), CFrame.identity, "PD_ShieldWeld")
		shield = s
		character:SetAttribute("PD_Shield", true)
	end
	-- The blade and hilt collide with bodies, but never with their owner's.
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			for _, mine in ipairs({ edge, handle }) do
				local off = Instance.new("NoCollisionConstraint")
				off.Name = "PD_OwnBody"
				off.Part0 = mine
				off.Part1 = d
				off.Parent = mine
			end
		end
	end
	model.Parent = character
	-- Dec 17 (J-Rose: "more collision"): the shield is solid against the other fighter's body and blade (it can
	-- bump and push), but never against its owner's own body or weapon.
	if shield then
		local own: { BasePart } = {}
		for _, d in ipairs(character:GetDescendants()) do
			if d:IsA("BasePart") and not d:IsDescendantOf(shield) then
				table.insert(own, d)
			end
		end
		for _, p in ipairs(shield:GetDescendants()) do
			if p:IsA("BasePart") and p.Name ~= "PD_Look" then
				p.CollisionGroup = "PD_Edge"
				p.CanCollide = true
				for _, d in ipairs(own) do
					local off = Instance.new("NoCollisionConstraint")
					off.Name = "PD_OwnBody"
					off.Part0 = p
					off.Part1 = d
					off.Parent = p
				end
			end
		end
	end
	local weld = weldTo(rightHand, handle, handGrip, grip, "PD_GripWeld")

	local att = Instance.new("Attachment")
	att.Name = "PD_Grip"
	att.CFrame = grip
	att.Parent = handle

	-- The weapon is pulled towards a target attachment on the HumanoidRootPart (TwoAttachment mode with
	-- reaction force). The pull is then an internal force: it moves the weapon and arm relative to the body,
	-- but cannot drag the whole fighter around. (A one-attachment pull towards a point that moves with the
	-- body would push the fighter back and forth.) The client sets the target's CFrame in root space.
	local root = findPart(character, { "HumanoidRootPart" }) or rightHand
	local target = Instance.new("Attachment")
	target.Name = "PD_WeaponTarget"
	target.CFrame = root.CFrame:ToObjectSpace(handle.CFrame * grip)
	target.Parent = root

	local alignPos = Instance.new("AlignPosition")
	alignPos.Name = "PD_WeaponPos"
	alignPos.Mode = Enum.PositionAlignmentMode.TwoAttachment
	alignPos.Attachment0 = att
	alignPos.Attachment1 = target
	alignPos.ReactionForceEnabled = true
	alignPos.MaxForce = def.ArmForce or ARM_FORCE
	alignPos.MaxVelocity = def.ArmSpeed or ARM_SPEED
	alignPos.Responsiveness = def.ArmResponsiveness or ARM_RESPONSIVENESS
	alignPos.Parent = handle

	local alignRot = Instance.new("AlignOrientation")
	alignRot.Name = "PD_WeaponRot"
	alignRot.Mode = Enum.OrientationAlignmentMode.TwoAttachment
	alignRot.Attachment0 = att
	alignRot.Attachment1 = target
	alignRot.ReactionTorqueEnabled = true
	alignRot.MaxTorque = WRIST_TORQUE
	alignRot.MaxAngularVelocity = WRIST_SPEED
	alignRot.Responsiveness = def.WristResponsiveness or WRIST_RESPONSIVENESS
	alignRot.Parent = handle

	-- The left hand holds the hilt below the right one. It is pulled there rather than welded, so the fighter's
	-- own pose code can let go (a shove, a severed arm) by switching the pull off.
	local offGrip = Instance.new("Attachment")
	offGrip.Name = "PD_OffGrip"
	offGrip.CFrame = grip * CFrame.new(0, -(def.OffGrip or OFF_GRIP), 0)
	offGrip.Parent = handle
	local offHand: AlignPosition? = nil
	if leftHand and not def.Shield then
		local palm = Instance.new("Attachment")
		palm.Name = "PD_OffHand"
		palm.Position = if leftHand.Name == "LeftHand" then Vector3.new(0, -0.15, 0) else Vector3.new(0, -1, 0)
		palm.Parent = leftHand
		local pull = Instance.new("AlignPosition")
		pull.Name = "PD_OffHandPull"
		pull.Mode = Enum.PositionAlignmentMode.TwoAttachment
		pull.Attachment0 = palm
		pull.Attachment1 = offGrip
		pull.ReactionForceEnabled = true
		pull.MaxForce = OFF_HAND_FORCE
		pull.MaxVelocity = ARM_SPEED
		pull.Responsiveness = ARM_RESPONSIVENESS
		pull.Parent = handle
		offHand = pull
	end

	character:SetAttribute("PD_WeaponId", def.Id)
	character:SetAttribute("PD_OneHanded", if def.Shield then true else nil) -- the client aims it from the shoulder
	return {
		OffHand = offHand,
		Shield = shield,
		ShieldWeld = shieldWeld,
		Def = def,
		Model = model,
		Handle = handle,
		Edge = edge,
		Probe = probe,
		Grip = att,
		Weld = weld,
		AlignPos = alignPos,
		AlignRot = alignRot,
	}
end

-- Weapon-arm injury: scales the grip's pull and wrist torque (1 = healthy).
function Weapons.SetArmStrength(rig: Rig, mult: number)
	rig.AlignPos.MaxForce = (rig.Def.ArmForce or ARM_FORCE) * mult
	rig.AlignPos:SetAttribute("PD_BaseForce", rig.AlignPos.MaxForce) -- the owner's client boosts from this
	rig.AlignRot.MaxTorque = WRIST_TORQUE * mult
end

-- The left hand lets go of the hilt (its arm was cut off, or the weapon was dropped).
function Weapons.ReleaseOffHand(rig: Rig)
	if rig.OffHand then
		rig.OffHand.Enabled = false
	end
end

-- Knocks the weapon out of the hand. It falls to the ground until Regrip.
function Weapons.Drop(rig: Rig)
	rig.Weld.Enabled = false
	Weapons.ReleaseOffHand(rig)
	rig.AlignPos.Enabled = false
	rig.AlignRot.Enabled = false
end

-- Puts a dropped weapon back in the hand.
function Weapons.Regrip(rig: Rig)
	local w = rig.Weld
	if w.Part0 then
		rig.Model:PivotTo(w.Part0.CFrame * w.C0 * w.C1:Inverse())
	end
	w.Enabled = true
	if rig.OffHand then
		rig.OffHand.Enabled = true
	end
	rig.AlignPos.Enabled = true
	rig.AlignRot.Enabled = true
end

-- Knocks the shield off the hand (lowered: the fighter cannot block) until RegripShield.
function Weapons.DropShield(rig: Rig)
	if rig.ShieldWeld then
		rig.ShieldWeld.Enabled = false
	end
	local character = rig.Model.Parent
	if character then
		character:SetAttribute("PD_Shield", false)
	end
end

function Weapons.RegripShield(rig: Rig)
	local w, shield = rig.ShieldWeld, rig.Shield
	if not w or not shield or not shield.Parent then
		return
	end
	if w.Part0 then
		shield:PivotTo(w.Part0.CFrame * w.C0 * w.C1:Inverse())
	end
	w.Enabled = true
	local character = rig.Model.Parent
	if character then
		character:SetAttribute("PD_Shield", true)
	end
end

-- The shield breaks: its pieces fall off and are cleared a few seconds later. The fighter fights on with the
-- sword only.
function Weapons.BreakShield(rig: Rig)
	local shield = rig.Shield
	Weapons.DropShield(rig)
	rig.Shield = nil
	rig.ShieldWeld = nil
	if shield then
		for _, d in ipairs(shield:GetDescendants()) do
			if d:IsA("Weld") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d:SetAttribute("PD_Guard", nil)
				d:SetAttribute("PD_Shield", nil)
				d.CanQuery = false
			end
		end
		shield.Parent = workspace
		Debris:AddItem(shield, 4)
	end
end

function Weapons.Unequip(character: Model?, rig: Rig?)
	if rig and rig.Shield then
		rig.Shield:Destroy()
	end
	if character then
		character:SetAttribute("PD_Shield", nil)
	end
	if rig then
		if rig.OffHand and rig.OffHand.Attachment0 then
			rig.OffHand.Attachment0:Destroy()
		end
		rig.Model:Destroy()
	end
	if character then
		character:SetAttribute("PD_WeaponId", nil)
		character:SetAttribute("PD_OneHanded", nil)
	end
end

return Weapons
