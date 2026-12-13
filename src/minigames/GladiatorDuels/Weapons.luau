--!strict
-- Weapons.luau (child of GladiatorDuels)
-- The weapon pool, and the code that builds a weapon (and shield) and puts it in a fighter's hands.
--
-- Every weapon is built with its grip at the origin and the blade pointing along +Y.
-- One part per weapon is the "Edge": the only part that deals damage. It carries the weapon's mass, so heavy
-- heads (mace) swing slower but hit harder. Shields and the other weapon parts are "guards": a blade that
-- touches them is parried.
--
-- Control: the grip has an AlignPosition and an AlignOrientation (both OneAttachment mode). The fighter's own
-- client sets their targets from mouse / touch / stick input every frame. Their force and torque limits are
-- the fighter's "arm strength": a heavier weapon accelerates slower under the same force.

local PhysicsService = game:GetService("PhysicsService")

local Weapons = {}

export type Def = {
	Id: string,
	Name: string,
	Weight: number, -- damage multiplier
	Mass: number, -- physical mass of the Edge part
	Reach: number, -- grip to tip, studs (used to validate hits)
	TwoHanded: boolean,
	Shield: string?, -- "Scutum" (tall rectangle) or "Parma" (round), or nil
}

export type Rig = {
	Def: Def,
	Model: Model,
	Handle: BasePart,
	Edge: BasePart,
	Grip: Attachment,
	Weld: Weld,
	LeftWeld: Weld?,
	AlignPos: AlignPosition,
	AlignRot: AlignOrientation,
	Shield: Model?,
	ShieldWeld: Weld?,
}

-- Matched loadouts: both fighters in a duel get the same one.
Weapons.Pool = {
	{
		Id = "Gladius",
		Name = "Gladius and scutum",
		Weight = 1.0,
		Mass = 4,
		Reach = 3.6,
		TwoHanded = false,
		Shield = "Scutum",
	},
	{
		Id = "Hasta",
		Name = "Spear and round shield",
		Weight = 0.9,
		Mass = 4,
		Reach = 6.4,
		TwoHanded = false,
		Shield = "Parma",
	},
	{ Id = "Mace", Name = "Mace", Weight = 1.45, Mass = 8, Reach = 3.6, TwoHanded = false, Shield = nil },
	{ Id = "Spatha", Name = "Two-handed sword", Weight = 1.3, Mass = 7, Reach = 5.4, TwoHanded = true, Shield = nil },
} :: { Def }

-- Arm strength. Tune these first if swings feel too floaty (raise) or too twitchy (lower).
local ARM_FORCE = 4500 -- AlignPosition.MaxForce on the grip
local ARM_SPEED = 90 -- AlignPosition.MaxVelocity, studs/s
local ARM_RESPONSIVENESS = 35
local WRIST_TORQUE = 3000 -- AlignOrientation.MaxTorque on the grip
local WRIST_SPEED = 22 -- AlignOrientation.MaxAngularVelocity, rad/s
local WRIST_RESPONSIVENESS = 30
local GRIP_TILT = math.rad(40) -- blade tilt from the line of the arm towards the front of the fist

local STEEL = Color3.fromRGB(196, 200, 206)
local BRONZE = Color3.fromRGB(176, 124, 58)
local WOOD = Color3.fromRGB(105, 70, 40)
local LEATHER = Color3.fromRGB(70, 45, 30)
local SHIELD_RED = Color3.fromRGB(150, 30, 30)
local SHIELD_BLUE = Color3.fromRGB(45, 65, 120)

-- Collision groups (registered once per server):
-- PD_Body: a fighter's limbs. PD_Root: HumanoidRootParts. PD_Weapon: weapons and shields.
-- Weapons pass through bodies (hits are found by overlap queries) but clash with other weapons and shields.
function Weapons.SetupCollisionGroups()
	for _, name in ipairs({ "PD_Body", "PD_Root", "PD_Weapon" }) do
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
	part.CustomPhysicalProperties = PhysicalProperties.new(density, 0.4, 0.3)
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

-- Builds the weapon model at the origin. Returns the model, the handle and the edge, and the grips
-- (right hand, and left hand for two-handed weapons) as CFrames in the handle's space.
local function buildWeapon(def: Def): (Model, BasePart, BasePart, CFrame, CFrame?)
	local model = Instance.new("Model")
	model.Name = "PD_Weapon"
	model:SetAttribute("WeaponId", def.Id)
	local handle: BasePart
	local edge: BasePart
	local leftGrip: CFrame? = nil

	if def.Id == "Gladius" then
		handle = makePart(model, "Handle", Vector3.new(0.3, 1, 0.3), CFrame.new(0, 0, 0), LEATHER, Enum.Material.Fabric)
		makePart(model, "Guard", Vector3.new(0.9, 0.2, 0.35), CFrame.new(0, 0.6, 0), BRONZE, Enum.Material.Metal)
		makePart(
			model,
			"Pommel",
			Vector3.new(0.4, 0.4, 0.4),
			CFrame.new(0, -0.6, 0),
			BRONZE,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		edge = makePart(model, "Edge", Vector3.new(0.45, 2.8, 0.12), CFrame.new(0, 2.1, 0), STEEL, Enum.Material.Metal)
	elseif def.Id == "Hasta" then
		handle = makePart(model, "Handle", Vector3.new(0.25, 7, 0.25), CFrame.new(0, 1.5, 0), WOOD, Enum.Material.Wood)
		edge = makePart(model, "Edge", Vector3.new(0.5, 1.4, 0.15), CFrame.new(0, 5.7, 0), STEEL, Enum.Material.Metal)
	elseif def.Id == "Mace" then
		handle = makePart(model, "Handle", Vector3.new(0.3, 3, 0.3), CFrame.new(0, 0.9, 0), WOOD, Enum.Material.Wood)
		edge = makePart(
			model,
			"Edge",
			Vector3.new(1.3, 1.3, 1.3),
			CFrame.new(0, 2.8, 0),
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
				CFrame.new(0, 2.8, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 0.55),
				BRONZE,
				Enum.Material.Metal
			)
		end
	else -- Spatha (two-handed)
		handle =
			makePart(model, "Handle", Vector3.new(0.3, 1.8, 0.3), CFrame.new(0, -0.2, 0), LEATHER, Enum.Material.Fabric)
		makePart(model, "Guard", Vector3.new(1.4, 0.25, 0.35), CFrame.new(0, 0.8, 0), BRONZE, Enum.Material.Metal)
		edge = makePart(model, "Edge", Vector3.new(0.55, 4.4, 0.15), CFrame.new(0, 3.1, 0), STEEL, Enum.Material.Metal)
		leftGrip = handle.CFrame:Inverse() * CFrame.new(0, -0.85, 0)
	end

	setMass(edge, def.Mass)
	setMass(handle, 0.5)
	edge:SetAttribute("PD_Edge", true)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			p:SetAttribute("PD_Guard", true)
		end
	end
	model.PrimaryPart = handle
	weldModel(model, handle)
	local grip = handle.CFrame:Inverse() -- the grip (origin) in the handle's space
	return model, handle, edge, grip, leftGrip
end

local function buildShield(kind: string, color: Color3): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "PD_Shield"
	-- The shield's face points along +Z (the forearm's front when the arm is raised to block).
	local main: BasePart
	if kind == "Scutum" then
		main = makePart(model, "Board", Vector3.new(2.3, 3.4, 0.3), CFrame.identity, color, Enum.Material.Wood)
		makePart(
			model,
			"Rim",
			Vector3.new(2.5, 3.6, 0.2),
			CFrame.new(0, 0, -0.06),
			Color3.fromRGB(212, 175, 55),
			Enum.Material.Metal
		)
	else
		main = makePart(
			model,
			"Board",
			Vector3.new(0.3, 2.7, 2.7),
			CFrame.Angles(0, math.pi / 2, 0),
			color,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end
	makePart(
		model,
		"Boss",
		Vector3.new(0.7, 0.7, 0.7),
		CFrame.new(0, 0, 0.18),
		BRONZE,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	setMass(main, 1.5)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			p:SetAttribute("PD_Guard", true)
		end
	end
	model.PrimaryPart = main
	weldModel(model, main)
	return model, main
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

-- Builds the loadout and puts it in the fighter's hands. side picks the shield colour (1 or 2).
function Weapons.Equip(character: Model, def: Def, side: number): Rig?
	local rightHand = findPart(character, { "RightHand", "Right Arm" })
	if not rightHand then
		return nil
	end
	local isR15 = rightHand.Name == "RightHand"
	local model, handle, edge, grip, leftGrip = buildWeapon(def)

	-- Hand space: weapon +Y (the blade) runs on along the arm (hand -Y), tilted GRIP_TILT towards the front of
	-- the fist (hand -Z). With the blade roughly in line with the arm, the hand target and the blade direction
	-- the client sets agree, so the wrist never has to twist the weapon round behind the arm.
	local handGrip = (isR15 and CFrame.new(0, -0.15, 0) or CFrame.new(0, -1, 0))
		* CFrame.Angles(math.pi + GRIP_TILT, 0, 0)
	model:PivotTo(rightHand.CFrame * handGrip * grip:Inverse())
	model.Parent = character
	local weld = weldTo(rightHand, handle, handGrip, grip, "PD_GripWeld")

	local leftWeld: Weld? = nil
	if leftGrip then
		local leftHand = findPart(character, { "LeftHand", "Left Arm" })
		if leftHand then
			local lc0 = (isR15 and CFrame.new(0, -0.15, 0) or CFrame.new(0, -1, 0))
				* CFrame.Angles(math.pi + GRIP_TILT, 0, 0)
			leftWeld = weldTo(leftHand, handle, lc0, leftGrip, "PD_LeftGripWeld")
		end
	end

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

	local rig: Rig = {
		Def = def,
		Model = model,
		Handle = handle,
		Edge = edge,
		Grip = att,
		Weld = weld,
		LeftWeld = leftWeld,
		AlignPos = alignPos,
		AlignRot = alignRot,
		Shield = nil,
		ShieldWeld = nil,
	}

	if def.Shield then
		local forearm = findPart(character, { "LeftLowerArm", "Left Arm" })
		if forearm then
			local shield, main = buildShield(def.Shield, side == 1 and SHIELD_RED or SHIELD_BLUE)
			local mainBuild = main.CFrame -- the main part relative to the shield's centre
			-- On the front of the forearm (forearm +Z faces forward when the arm is raised to block).
			local c0 = isR15 and CFrame.new(0, -0.2, 0.45) or CFrame.new(0, -0.4, -0.7) * CFrame.Angles(0, math.pi, 0)
			shield:PivotTo(forearm.CFrame * c0 * mainBuild)
			shield.Parent = character
			rig.Shield = shield
			rig.ShieldWeld = weldTo(forearm, main, c0, mainBuild:Inverse(), "PD_ShieldWeld")
		end
	end

	character:SetAttribute("PD_WeaponId", def.Id)
	return rig
end

-- Knocks the weapon (or the shield) out of the hand. It falls to the ground until Regrip.
function Weapons.Drop(rig: Rig, which: string)
	if which == "Shield" then
		if rig.ShieldWeld then
			rig.ShieldWeld.Enabled = false
		end
		return
	end
	rig.Weld.Enabled = false
	if rig.LeftWeld then
		rig.LeftWeld.Enabled = false
	end
	rig.AlignPos.Enabled = false
	rig.AlignRot.Enabled = false
end

-- Puts a dropped weapon or shield back in the hand.
function Weapons.Regrip(rig: Rig, which: string)
	if which == "Shield" then
		local w = rig.ShieldWeld
		if w and w.Part0 and w.Part1 and rig.Shield then
			rig.Shield:PivotTo(w.Part0.CFrame * w.C0 * w.C1:Inverse())
			w.Enabled = true
		end
		return
	end
	local w = rig.Weld
	if w.Part0 then
		rig.Model:PivotTo(w.Part0.CFrame * w.C0 * w.C1:Inverse())
	end
	w.Enabled = true
	if rig.LeftWeld then
		rig.LeftWeld.Enabled = true
	end
	rig.AlignPos.Enabled = true
	rig.AlignRot.Enabled = true
end

function Weapons.Unequip(character: Model?, rig: Rig?)
	if rig then
		rig.Model:Destroy()
		if rig.Shield then
			rig.Shield:Destroy()
		end
	end
	if character then
		character:SetAttribute("PD_WeaponId", nil)
	end
end

return Weapons
