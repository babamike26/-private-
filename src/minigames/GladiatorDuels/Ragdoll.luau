--!strict
-- Ragdoll.luau (child of GladiatorDuels)
-- Turns a character into an active ragdoll for the duel, and back again afterwards.
--
-- How it works:
-- Every animated joint in the character (Motor6D, or AnimationConstraint on rigs with the avatar joint upgrade),
-- including the root joint between HumanoidRootPart and the torso, is disabled and replaced by a BallSocketConstraint (keeps the joint together) and an AlignOrientation (a
-- "muscle" that pulls the limb towards a target pose). The Humanoid still walks the HumanoidRootPart around,
-- but the torso hangs off it on a muscle, so the whole body sways, balances and gets knocked around.
--
-- The muscle targets are Attachments named "PD_T_<joint>" on the joint's Part0. The fighter's own client
-- moves them every frame (walk cycle, guard arm, leaning). The server only changes how strong the muscles
-- are (Strength): 1 = normal, lower = staggered, near 0 = limp (knocked down or knocked out).
-- Everything the duel adds is named "PD_..." so Teardown can find and remove it.

local Ragdoll = {}

-- Muscle strength per joint (AlignOrientation.MaxTorque at Strength 1). Names are the Motor6D names with
-- spaces removed, so R6 joints ("Left Shoulder") share entries with R15 ones where they can.
local TORQUE: { [string]: number } = {
	Root = 9000,
	RootJoint = 9000,
	Waist = 6000,
	Neck = 900,
	LeftShoulder = 1500, -- free arm: holds a guard
	RightShoulder = 350, -- weapon arm: the weapon leads, the arm follows
	LeftElbow = 1200,
	RightElbow = 250,
	LeftWrist = 300,
	RightWrist = 150,
	LeftHip = 3500,
	RightHip = 3500,
	LeftKnee = 2000,
	RightKnee = 2000,
	LeftAnkle = 600,
	RightAnkle = 600,
}
local DEFAULT_TORQUE = 800
-- Weight (Dec 17, J-Rose: "a center of gravity, like they're on their feet", "more gravity"):
-- the body parts are this many times denser (arms less, so the sword arm stays quick), gravity pulls the body
-- EXTRA_GRAVITY times harder than the world's on top (a VectorForce per part, the duel only), and every
-- muscle is TORQUE_SCALE times stronger to carry the extra weight. A blade meets a heavy body instead of
-- batting a light limb aside, and a hit rocks the fighter instead of lifting him.
local BODY_DENSITY, ARM_DENSITY = 3, 1.5
local EXTRA_GRAVITY = 1.0
local TORQUE_SCALE = 3
local RESPONSIVENESS = 30
local MAX_ANGULAR_SPEED = 25 -- rad/s: stops limbs snapping instantly, gives the swaying feel

local DUEL_WALKSPEED = 12
-- Ragdolled, the HumanoidRootPart is its own assembly of under 3 mass, lighter than a weapon. The weapon's pull
-- pushes back on it (reaction force), which tossed fighters around. A heavy root keeps the stance planted.
local ROOT_MASS = 80 -- 40 until Dec 17: the body is heavier now (BODY_DENSITY, EXTRA_GRAVITY)
-- R15 fighters stand this much lower (share of the Humanoid's HipHeight), so the legs have room to bend into
-- a fighting stance and to step. ReplicatedStorage.DuelPose places the feet on the ground from HipHeight.
local CROUCH = 0.04

-- Joint limits (R15 only), in degrees. Each socket gets its own limit attachments whose axes are Part0's axes
-- (X = the body's right), so on every joint:
--   Bend = rotation round the right axis (a ball socket's "twist"). Positive swings the limb forward: an elbow
--          bends positive, a knee bends negative.
--   Cone = how far the limb may lean sideways or turn about its own length.
-- Shoulders are left free: the weapon arm needs its whole range, and the rig's own arm limits blocked swings.
local LIMITS: { [string]: { Cone: number, BendMin: number, BendMax: number } } = {
	Waist = { Cone = 30, BendMin = -30, BendMax = 45 },
	Neck = { Cone = 45, BendMin = -40, BendMax = 50 },
	LeftElbow = { Cone = 45, BendMin = -5, BendMax = 150 },
	RightElbow = { Cone = 45, BendMin = -5, BendMax = 150 },
	LeftWrist = { Cone = 70, BendMin = -70, BendMax = 70 },
	RightWrist = { Cone = 70, BendMin = -70, BendMax = 70 },
	LeftHip = { Cone = 45, BendMin = -40, BendMax = 110 },
	RightHip = { Cone = 45, BendMin = -40, BendMax = 110 },
	LeftKnee = { Cone = 15, BendMin = -150, BendMax = 5 },
	RightKnee = { Cone = 15, BendMin = -150, BendMax = 5 },
	LeftAnkle = { Cone = 25, BendMin = -40, BendMax = 45 },
	RightAnkle = { Cone = 25, BendMin = -40, BendMax = 45 },
}

type Saved = {
	motors: { Motor6D | AnimationConstraint },
	sockets: { BallSocketConstraint }, -- the rig's own sockets switched off for the duel
	aligns: { [AlignOrientation]: number }, -- base torque
	alignKey: { [AlignOrientation]: string }, -- joint key of each muscle
	jointMult: { [string]: number }, -- injury multiplier per joint (1 = healthy)
	groups: { [BasePart]: string },
	collide: { [BasePart]: boolean },
	props: { [BasePart]: PhysicalProperties? }, -- each body part's own physical properties, put back in Teardown
	walkSpeed: number,
	jumpPower: number,
	jumpHeight: number,
	hipHeight: number,
	autoRotate: boolean,
	breakJoints: boolean,
	requiresNeck: boolean,
	strength: number,
	limp: boolean,
	root: BasePart,
	rootProps: PhysicalProperties?,
	animate: BaseScript?, -- the character's Animate script, switched off for the duel
}

local saved: { [Model]: Saved } = {}

local function jointKey(name: string): string
	return (string.gsub(name, " ", ""))
end

export type Joint = {
	inst: Motor6D | AnimationConstraint,
	name: string,
	part0: BasePart,
	part1: BasePart,
	c0: CFrame, -- joint frame in part0's space
	c1: CFrame, -- joint frame in part1's space
}

-- The character's animated joints. Classic rigs use Motor6Ds; rigs with Roblox's avatar joint upgrade use
-- AnimationConstraints (with Attachment0 on Part0 and Attachment1 on Part1) instead. Both are handled.
function Ragdoll.GetJoints(character: Model): { Joint }
	local list: { Joint } = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("Motor6D") and d.Enabled and d.Part0 and d.Part1 then
			table.insert(list, {
				inst = d,
				name = d.Name,
				part0 = d.Part0 :: BasePart,
				part1 = d.Part1 :: BasePart,
				c0 = d.C0,
				c1 = d.C1,
			})
		elseif d:IsA("AnimationConstraint") and d.Enabled and d.Attachment0 and d.Attachment1 then
			local a0 = d.Attachment0 :: Attachment
			local a1 = d.Attachment1 :: Attachment
			local p0, p1 = a0.Parent, a1.Parent
			if p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") then
				table.insert(list, { inst = d, name = d.Name, part0 = p0, part1 = p1, c0 = a0.CFrame, c1 = a1.CFrame })
			end
		end
	end
	return list
end

function Ragdoll.IsRagdolled(character: Model): boolean
	return saved[character] ~= nil
end

function Ragdoll.Setup(character: Model): boolean
	if saved[character] then
		return true
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return false
	end

	local s: Saved = {
		motors = {},
		sockets = {},
		aligns = {},
		alignKey = {},
		jointMult = {},
		groups = {},
		collide = {},
		walkSpeed = humanoid.WalkSpeed,
		jumpPower = humanoid.JumpPower,
		jumpHeight = humanoid.JumpHeight,
		hipHeight = humanoid.HipHeight,
		autoRotate = humanoid.AutoRotate,
		breakJoints = humanoid.BreakJointsOnDeath,
		requiresNeck = humanoid.RequiresNeck,
		strength = 1,
		limp = false,
		root = root,
		rootProps = root.CustomPhysicalProperties,
		props = {},
		animate = nil,
	}
	saved[character] = s

	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.AutoRotate = false -- the client turns the fighter to face the opponent
	humanoid.WalkSpeed = DUEL_WALKSPEED
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	local size = root.Size
	local density = math.clamp(ROOT_MASS / (size.X * size.Y * size.Z), 0.01, 100)
	root.CustomPhysicalProperties = PhysicalProperties.new(density, 0.7, 0, 1, 1)
	-- Walk/idle animations fight the ragdoll muscles and pile up tracks (64-track limit warnings): off.
	local animate = character:FindFirstChild("Animate")
	if animate and animate:IsA("BaseScript") and animate.Enabled then
		animate.Enabled = false
		s.animate = animate
	end

	-- Collision groups (see Weapons.SetupCollisionGroups)
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") and not d:FindFirstAncestor("PD_Weapon") and not d:FindFirstAncestor("PD_Shield") then
			s.groups[d] = d.CollisionGroup
			s.collide[d] = d.CanCollide
			d.CollisionGroup = (d == root) and "PD_Root" or "PD_Body"
			if d ~= root then
				-- Heavier body parts, and the extra pull of gravity on each
				s.props[d] = d.CustomPhysicalProperties
				local isArm = string.find(d.Name, "Arm") ~= nil or string.find(d.Name, "Hand") ~= nil
				local base = PhysicalProperties.new(d.Material)
				d.CustomPhysicalProperties = PhysicalProperties.new(
					base.Density * (if isArm then ARM_DENSITY else BODY_DENSITY),
					base.Friction,
					base.Elasticity,
					base.FrictionWeight,
					base.ElasticityWeight
				)
			end
		end
		if d:IsA("BasePart") and d ~= root and s.groups[d] then
			-- (not the root: the Humanoid holds it up, and an outside pull would sink it)
			local weightAtt = Instance.new("Attachment")
			weightAtt.Name = "PD_WeightAtt"
			weightAtt.Parent = d
			local weight = Instance.new("VectorForce")
			weight.Name = "PD_Weight"
			weight.Attachment0 = weightAtt
			weight.RelativeTo = Enum.ActuatorRelativeTo.World
			weight.ApplyAtCenterOfMass = true
			weight.Force = Vector3.new(0, -d:GetMass() * workspace.Gravity * EXTRA_GRAVITY, 0)
			weight.Parent = d
		end
	end

	-- Solid limbs (Dec 17, J-Rose: "more collision"). A Humanoid switches CanCollide off on its arms and legs
	-- every frame while it stands, so until now a blade passed straight through them: only the torso and head
	-- were solid. Each limb part gets an unseen shell welded to it that IS solid, to blades and shields only
	-- (collision group PD_Limb). A blade now stops on an arm or a leg and pushes it.
	local limbs: { BasePart } = {}
	for part in pairs(s.groups) do
		local n = part.Name
		if
			part ~= root
			and part.Parent == character
			and (string.find(n, "Arm") or string.find(n, "Hand") or string.find(n, "Leg") or string.find(n, "Foot"))
		then
			table.insert(limbs, part)
		end
	end
	for _, part in ipairs(limbs) do
		local shell = Instance.new("Part")
		shell.Name = "PD_Col"
		shell.Size = part.Size
		shell.CFrame = part.CFrame
		shell.Transparency = 1
		shell.Massless = true
		shell.CanCollide = true
		shell.CanTouch = false
		shell.CastShadow = false
		shell.CollisionGroup = "PD_Limb"
		local weld = Instance.new("WeldConstraint")
		weld.Name = "PD_ColWeld"
		weld.Part0 = part
		weld.Part1 = shell
		weld.Parent = shell
		shell.Parent = part
	end

	local isR15 = character:FindFirstChild("UpperTorso") ~= nil
	if isR15 then
		humanoid.HipHeight = s.hipHeight * (1 - CROUCH)
	end
	for _, joint in ipairs(Ragdoll.GetJoints(character)) do
		local part0, part1, name = joint.part0, joint.part1, joint.name
		local key = jointKey(name)

		local a0 = Instance.new("Attachment")
		a0.Name = "PD_A0_" .. name
		a0.CFrame = joint.c0
		a0.Parent = part0

		local a1 = Instance.new("Attachment")
		a1.Name = "PD_A1_" .. name
		a1.CFrame = joint.c1
		a1.Parent = part1

		local target = Instance.new("Attachment")
		target.Name = "PD_T_" .. name
		target.CFrame = joint.c0
		target.Parent = part0

		local socket = Instance.new("BallSocketConstraint")
		socket.Name = "PD_Socket_" .. name
		socket.Attachment0 = a0
		socket.Attachment1 = a1
		local limit = isR15 and LIMITS[key] or nil
		if limit then
			-- Limit frames: Part0's axes at the joint point, and the matching frame on Part1 in the rest pose
			-- (Part1 = Part0 * C0 * C1:Inverse()), so the limits measure bending from the rest pose.
			local l0 = Instance.new("Attachment")
			l0.Name = "PD_L0_" .. name
			l0.CFrame = CFrame.new(joint.c0.Position)
			l0.Parent = part0
			local l1 = Instance.new("Attachment")
			l1.Name = "PD_L1_" .. name
			l1.CFrame = joint.c1 * joint.c0:Inverse() * CFrame.new(joint.c0.Position)
			l1.Parent = part1
			socket.Attachment0 = l0
			socket.Attachment1 = l1
			socket.LimitsEnabled = true
			socket.UpperAngle = limit.Cone
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = limit.BendMin
			socket.TwistUpperAngle = limit.BendMax
		end
		socket.Parent = part1

		-- When aligned: Part1.CFrame * C1 == Part0.CFrame * target.CFrame, the same equation a Motor6D (or an
		-- AnimationConstraint) uses with Transform = C0:Inverse() * target.CFrame.
		local align = Instance.new("AlignOrientation")
		align.Name = "PD_Align_" .. name
		align.Mode = Enum.OrientationAlignmentMode.TwoAttachment
		align.Attachment0 = a1
		align.Attachment1 = target
		align.ReactionTorqueEnabled = true
		align.RigidityEnabled = false
		align.Responsiveness = RESPONSIVENESS
		align.MaxAngularVelocity = MAX_ANGULAR_SPEED
		local torque = (TORQUE[key] or DEFAULT_TORQUE) * TORQUE_SCALE
		align.MaxTorque = torque
		align.Parent = part1
		s.aligns[align] = torque
		s.alignKey[align] = key

		-- Neighbouring parts overlap at the joint: never let them collide with each other.
		local nc = Instance.new("NoCollisionConstraint")
		nc.Name = "PD_NoCollide_" .. name
		nc.Part0 = part0
		nc.Part1 = part1
		nc.Parent = part1

		joint.inst.Enabled = false
		table.insert(s.motors, joint.inst)

		-- Rigs with the avatar joint upgrade also carry their own limited "<Joint>BallSocket" for ragdolls.
		-- The duel's own sockets and LIMITS replace them (their arm cones blocked forward swings), so they are
		-- switched off for the duel (and back on in Teardown).
		do
			local rigSocket = part1:FindFirstChild(name .. "BallSocket")
			if rigSocket and rigSocket:IsA("BallSocketConstraint") and rigSocket.Enabled then
				rigSocket.Enabled = false
				table.insert(s.sockets, rigSocket)
			end
		end
	end

	-- Facing: the client turns the root towards the opponent with this (it only sets the CFrame).
	local faceAtt = Instance.new("Attachment")
	faceAtt.Name = "PD_FaceAtt"
	faceAtt.Parent = root
	local face = Instance.new("AlignOrientation")
	face.Name = "PD_Facing"
	face.Mode = Enum.OrientationAlignmentMode.OneAttachment
	face.Attachment0 = faceAtt
	face.MaxTorque = 1e6
	face.Responsiveness = 25
	face.CFrame = root.CFrame
	face.Parent = root

	return true
end

-- Muscle strength for the whole body: 1 = normal, 0.25 = staggered, 0.05 = limp.
function Ragdoll.SetStrength(character: Model, strength: number)
	local s = saved[character]
	if not s or math.abs(s.strength - strength) < 1e-3 then
		return
	end
	s.strength = strength
	for align, torque in pairs(s.aligns) do
		if align.Parent then
			align.MaxTorque = torque * strength * (s.jointMult[s.alignKey[align]] or 1)
		end
	end
end

-- Injury: scales one joint's muscle (1 = healthy, about 0.45 = hurt, near 0 = broken and hanging limp).
-- key is the joint name without spaces (e.g. "LeftKnee").
function Ragdoll.SetJointMult(character: Model, key: string, mult: number)
	local s = saved[character]
	if not s then
		return
	end
	s.jointMult[key] = mult
	for align, torque in pairs(s.aligns) do
		if s.alignKey[align] == key and align.Parent then
			align.MaxTorque = torque * s.strength * mult
		end
	end
end

-- Severs a joint: its socket and muscle are removed, so the limb below it falls off under physics. The joint's
-- Motor6D / AnimationConstraint stays disabled until Teardown, which puts the limb back.
function Ragdoll.Sever(character: Model, key: string)
	local s = saved[character]
	if not s then
		return
	end
	for align in pairs(table.clone(s.aligns)) do
		if s.alignKey[align] == key then
			local part1 = align.Parent
			local name = string.sub(align.Name, #"PD_Align_" + 1)
			local socket = part1 and part1:FindFirstChild("PD_Socket_" .. name)
			if socket then
				socket:Destroy()
			end
			s.aligns[align] = nil
			s.alignKey[align] = nil
			align:Destroy()
		end
	end
end

-- Limp: the body falls over as a full ragdoll (knockdown and knockout). The client sets PlatformStand
-- (it owns its character's Humanoid); the server also sets it so the state survives a slow client.
function Ragdoll.SetLimp(character: Model, limp: boolean)
	local s = saved[character]
	if not s or s.limp == limp then
		return
	end
	s.limp = limp
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = limp
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	for part, wasCollide in pairs(s.collide) do
		if part.Parent and part ~= root then
			-- Limbs collide with the ground only while limp, so standing legs never fight the Humanoid.
			part.CanCollide = limp or wasCollide
		end
	end
	local face = root and root:FindFirstChild("PD_Facing")
	if face and face:IsA("AlignOrientation") then
		face.Enabled = not limp
	end
end

function Ragdoll.SetWalkSpeed(character: Model, speed: number)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and saved[character] then
		humanoid.WalkSpeed = speed
	end
end

Ragdoll.DUEL_WALKSPEED = DUEL_WALKSPEED

-- Puts the character back exactly as it was. Safe to call twice and on a character that is gone.
function Ragdoll.Teardown(character: Model)
	local s = saved[character]
	saved[character] = nil
	if not s then
		return
	end
	for _, d in ipairs(character:GetDescendants()) do
		if
			string.sub(d.Name, 1, 3) == "PD_"
			and not d:IsA("Model")
			and d.Parent
			and not d:FindFirstAncestor("PD_Weapon")
			and not d:FindFirstAncestor("PD_Shield")
		then
			if
				d:IsA("Attachment")
				or d.Name == "PD_Col"
				or d:IsA("Constraint")
				or d:IsA("NoCollisionConstraint")
				or d:IsA("AlignOrientation")
			then
				d:Destroy()
			end
		end
	end
	for _, motor in ipairs(s.motors) do
		if motor.Parent then
			motor.Enabled = true
		end
	end
	for _, socket in ipairs(s.sockets) do
		if socket.Parent then
			socket.Enabled = true
		end
	end
	for part, group in pairs(s.groups) do
		if part.Parent then
			part.CollisionGroup = group
			part.CanCollide = s.collide[part]
		end
	end
	if s.root.Parent then
		s.root.CustomPhysicalProperties = s.rootProps
	end
	for part, props in pairs(s.props) do
		if part.Parent then
			part.CustomPhysicalProperties = props
		end
	end
	local animate = s.animate
	if animate and animate.Parent then
		animate.Enabled = true
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = false
		humanoid.WalkSpeed = s.walkSpeed
		humanoid.JumpPower = s.jumpPower
		humanoid.JumpHeight = s.jumpHeight
		humanoid.HipHeight = s.hipHeight
		humanoid.AutoRotate = s.autoRotate
		humanoid.BreakJointsOnDeath = s.breakJoints
		humanoid.RequiresNeck = s.requiresNeck
	end
end

return Ragdoll
