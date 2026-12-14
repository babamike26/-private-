--!strict
-- Weapons.luau (child of GladiatorDuels)
-- The weapon pool, and the code that builds a weapon and puts it in a fighter's right hand.
--
-- Two-handed weapons (Jon, 2026-12-14, from a longsword reference sheet): a long hilt, the right hand under the
-- guard and the left hand lower down by the pommel. The right hand is welded to the hilt; the left hand is
-- pulled to it ("PD_OffHandPull") and lets go for a shove. Spears and shields are still out.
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

local PhysicsService = game:GetService("PhysicsService")

local Weapons = {}

export type Def = {
	Id: string,
	Name: string,
	Weight: number, -- damage multiplier
	Mass: number, -- physical mass of the Edge part
	Reach: number, -- grip to tip, studs (used to validate hits)
	DamageType: string, -- "Sharp" (cuts: wears joints down fast) or "Blunt" (heavy knockback, can break a joint in one hit)
}

export type Rig = {
	Def: Def,
	Model: Model,
	Handle: BasePart,
	Edge: BasePart,
	Probe: BasePart, -- unseen copy of the Edge, a little bigger: what it overlaps counts as touched by the edge
	Grip: Attachment,
	OffHand: AlignPosition?, -- pulls the left hand to the hilt (nil if the rig has no left hand)
	Weld: Weld,
	AlignPos: AlignPosition,
	AlignRot: AlignOrientation,
}

-- Matched loadouts: both fighters in a duel get the same one.
Weapons.Pool = {
	{ Id = "Longsword", Name = "Longsword", Weight = 1.0, Mass = 4, Reach = 4.8, DamageType = "Sharp" },
	{ Id = "Mace", Name = "War mace", Weight = 1.35, Mass = 5, Reach = 4.5, DamageType = "Blunt" },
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
	for _, name in ipairs({ "PD_Body", "PD_Root", "PD_Weapon", "PD_Edge" }) do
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

-- Welds every other part of a model to its main part, keeping their current offsets.
local function weldModel(model: Model, main: BasePart)
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and d ~= main then
			weldTo(main, d, main.CFrame:Inverse() * d.CFrame, CFrame.identity, "PD_PartWeld")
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
		if p:IsA("BasePart") then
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
	weldModel(model, handle)
	local grip = handle.CFrame:Inverse() -- the grip (origin) in the handle's space
	return model, handle, edge, grip, probe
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
	alignPos.MaxForce = ARM_FORCE
	alignPos.MaxVelocity = ARM_SPEED
	alignPos.Responsiveness = ARM_RESPONSIVENESS
	alignPos.Parent = handle

	local alignRot = Instance.new("AlignOrientation")
	alignRot.Name = "PD_WeaponRot"
	alignRot.Mode = Enum.OrientationAlignmentMode.TwoAttachment
	alignRot.Attachment0 = att
	alignRot.Attachment1 = target
	alignRot.ReactionTorqueEnabled = true
	alignRot.MaxTorque = WRIST_TORQUE
	alignRot.MaxAngularVelocity = WRIST_SPEED
	alignRot.Responsiveness = WRIST_RESPONSIVENESS
	alignRot.Parent = handle

	-- The left hand holds the hilt below the right one. It is pulled there rather than welded, so the fighter's
	-- own pose code can let go (a shove, a severed arm) by switching the pull off.
	local offGrip = Instance.new("Attachment")
	offGrip.Name = "PD_OffGrip"
	offGrip.CFrame = grip * CFrame.new(0, -OFF_GRIP, 0)
	offGrip.Parent = handle
	local offHand: AlignPosition? = nil
	local leftHand = findPart(character, { "LeftHand", "Left Arm" })
	if leftHand then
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
	return {
		OffHand = offHand,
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
	rig.AlignPos.MaxForce = ARM_FORCE * mult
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

function Weapons.Unequip(character: Model?, rig: Rig?)
	if rig then
		if rig.OffHand and rig.OffHand.Attachment0 then
			rig.OffHand.Attachment0:Destroy()
		end
		rig.Model:Destroy()
	end
	if character then
		character:SetAttribute("PD_WeaponId", nil)
	end
end

return Weapons
