--!strict
-- DuelPose (ModuleScript in ReplicatedStorage)
-- The body pose of a Gladiator Duels fighter: every frame it sets the active ragdoll's muscle targets
-- (the "PD_T_<joint>" attachments made by ServerStorage.MiniGames.GladiatorDuels.Ragdoll) so the fighter
-- stands, steps and holds its arms like a person instead of a mannequin.
--
-- Used by the player's own client (GladiatorDuelsClient) and by the bot's controller on the server
-- (GladiatorDuels.Bot), so both move the same way. R15 only: DuelPose.new returns nil for other rigs and the
-- caller keeps its simple pose.
--
-- What it does:
--   Stance   A fencing stance: weapon (right) foot forward, left foot back and turned out, knees bent
--            (Ragdoll lowers the hips a little), hips and chest turned to bring the weapon side forward.
--   Feet     Each foot is planted on the ground in the world. When the body has moved or turned far enough
--            from a foot's place in the stance, that foot takes a step to catch up. The legs follow the feet
--            with two-bone IK (hip, knee, ankle), so steps go where the body goes: forward, back, sideways,
--            after a shove, into a lunge.
--   Arms     The weapon arm is pulled around by the weapon (physics). IK from the live hand position only
--            chooses where the elbow points (down and out), so the arm keeps a natural shape and never fights
--            the weapon. The free arm holds a guard by the chest, higher when blocking.
--   Head     Looks at the opponent whatever the chest is doing.
--   Life     Breathing, a slow weight shift, leaning into movement and into a thrust.
--
-- Joint maths: a muscle target is the joint's rest frame (C0) times a rotation. The rotations here assume the
-- rest frames are not rotated (true for R15), and that a limb hangs along -Y. Rotation about X is the hinge:
-- positive swings a limb forward (elbows bend positive, knees bend negative).

local DuelPose = {}

-- ===== Tuning =====
local STANCE_YAW = math.rad(14) -- hips turned left, so the weapon side leads
local STANCE_LEAN = math.rad(4) -- forward lean at rest
local MOVE_LEAN = math.rad(5) -- extra lean at full speed, forward or back
local STRAFE_LEAN = math.rad(4)
local LUNGE_LEAN = math.rad(14) -- extra forward lean at the end of a thrust
local AIM_TWIST = 0.45 -- share of the aim's yaw the chest follows (0.35 until Dec 17)
-- A fast swing is thrown from the hips: the hips and chest turn ahead of the aim by this much per rad/s of aim
-- speed, up to SWING_TURN_MAX (Dec 17, J-Rose: "more natural").
local SWING_LEAD, SWING_TURN_MAX = 0.06, math.rad(30)
local AIM_ARCH = 0.15 -- share of the aim's pitch the chest follows (leans back for a high guard)
local FULL_SPEED = 12 -- studs/s that counts as full speed for leans and steps

-- Foot distances are shares of the leg's reach: how far a foot can be from the point under its hip with the
-- knee still a little bent (worked out every frame from the leg's length and the hip's height).
local FRONT_FOOT = 0.45 -- weapon foot this far forward of its hip
local BACK_FOOT = 0.5 -- other foot this far back
local FOOT_SPREAD = 0.12 -- studs: each foot this much wider than its hip joint
local FRONT_TOE_OUT = math.rad(8)
local BACK_TOE_OUT = math.rad(40)
local LUNGE_STEP = 0.45 -- the front foot reaches this much further in a thrust

local STEP_TRIGGER = 0.4 -- a foot steps when it is this far from its place (grows a little with speed)
local STEP_FORCE = 0.75 -- this far: step now, even if the other foot is still in the air
local STEP_LEAD = 0.5 -- how far ahead of its place a foot lands at full speed
local STEP_TIME_SLOW, STEP_TIME_FAST = 0.26, 0.16 -- seconds per step, standing and at full speed
local STEP_LIFT_SLOW, STEP_LIFT_FAST = 0.3, 0.6 -- how high a stepping foot rises
local FOOT_SNAP = 3 -- studs: further than this from its place (thrown, teleported), a foot is simply put back

local GUARD_LIFT = math.rad(38) -- free arm: upper arm raised forward
local GUARD_ELBOW = math.rad(100)
local BLOCK_LIFT = math.rad(70)
local GUARD_SWING = 0.25 -- share of the aim's yaw the free arm swings with, for balance
-- Shield arm (character attribute PD_Shield): the forearm points forward, so the shield (gripped behind its boss)
-- stands upright in front of the body. Elbow + lift = 90 degrees keeps the forearm level. Raised, the arm comes
-- in across the chest and up, so the shield covers from the eyes to the belt (J-Rose, Dec 17: it was "up in
-- the air"). Lowered, it is held at the side, lower down.
local SHIELD_REST_LIFT, SHIELD_REST_ELBOW, SHIELD_REST_YAW = math.rad(15), math.rad(70), math.rad(0)
local SHIELD_UP_LIFT, SHIELD_UP_ELBOW, SHIELD_UP_YAW = math.rad(50), math.rad(40), math.rad(-38)
local ELBOW_POLE = Vector3.new(0.55, -1, 0.4) -- where the weapon elbow points, in chest space (out, down, back)
local OFF_ELBOW_POLE = Vector3.new(-0.7, -1, 0.3) -- the same for the left elbow while its hand is on the hilt
-- Where the hands work: the weapon hand sits HAND_REACH from a point at the belt (HANDS_CENTRE: X right, Y from
-- the weapon shoulder, Z back), on the line from that point to the weapon's tip. The blade then swings round
-- the hands, which stay close to the body, as in a two-handed guard.
local HAND_REACH = 0.9
local HANDS_CENTRE = Vector3.new(0.15, -1.1, -0.35)
local HEAD_PITCH_LIMIT = math.rad(35)

local BREATH_RATE = 1.9 -- radians per second (about 0.3 breaths a second)
local BREATH = math.rad(1.3)
local SWAY_RATE = 1.1
local SWAY = math.rad(1.2)

-- ===== Types =====
type JointRef = {
	target: Attachment, -- PD_T_<joint>, on the joint's Part0
	a0: Attachment, -- PD_A0_<joint>, on Part0
	a1: Attachment?, -- PD_A1_<joint>, on Part1
	c0: CFrame,
}

type Foot = {
	side: number, -- -1 left, 1 right
	hipX: number, -- the hip joint's sideways offset from the root (studs, + = right)
	reach: number, -- how far the foot can be from the point under its hip (studs), updated every frame
	toeOut: number,
	pos: Vector3, -- where the sole is, in the world
	from: Vector3,
	t: number, -- step progress 0..1 (1 = planted)
	time: number, -- this step's length, seconds
	lift: number, -- this step's height
	hip: JointRef,
	knee: JointRef,
	ankle: JointRef,
	upper: number, -- hip to knee
	lower: number, -- knee to ankle
	drop: number, -- ankle to sole
}

export type Pose = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	pelvis: BasePart,
	chest: BasePart,
	joints: { [string]: JointRef },
	feet: { Foot },
	planted: boolean, -- false until the feet have been placed (and after a knockdown)
	clock: number,
	upperArm: number,
	lowerArm: number,
	leftUpperArm: number,
	leftLowerArm: number,
	offGrip: Attachment?, -- the left hand's place on the hilt (found when first needed)
	offPull: AlignPosition?, -- holds the left hand there
	gripWeld: Weld?, -- the weapon hand's weld: off while the weapon is dropped
}

export type Input = {
	basis: CFrame, -- at the root, looking at the opponent (yaw only)
	yaw: number, -- the weapon's aim, as the caller uses it
	pitch: number,
	blocking: boolean,
	lunge: number, -- 0..1: how far into a thrust's reach
	shoveLift: number?, -- free arm pose during a shove (shoulder lift, elbow bend), nil when not shoving
	shoveElbow: number,
	focus: Vector3?, -- what to look at (the opponent's head)
	yawSpeed: number?, -- how fast the aim is turning (rad/s): the chest and hips lead into a fast swing
}

-- ===== Maths =====
local function unit(v: Vector3, fallback: Vector3): Vector3
	return if v.Magnitude > 1e-4 then v.Unit else fallback
end

-- Two-bone IK. `d` is the vector from the limb's root joint to where its end should be, `a` and `b` the two
-- bone lengths, `pole` the direction the middle joint (knee, elbow) should point. All in one space.
-- Returns the upper bone's direction, how far the middle joint bends (radians, >= 0) and the unit direction
-- the lower bone leans away from the upper one.
local function solve(d: Vector3, a: number, b: number, pole: Vector3): (Vector3, number, Vector3)
	local t = unit(d, Vector3.new(0, -1, 0))
	local length = math.clamp(d.Magnitude, math.abs(a - b) + 0.02, (a + b) * 0.995)
	local out = unit(pole - t * pole:Dot(t), unit(t:Cross(Vector3.xAxis), Vector3.zAxis))
	local cosA = math.clamp((a * a + length * length - b * b) / (2 * a * length), -1, 1)
	local u = t * cosA + out * math.sqrt(1 - cosA * cosA)
	local f = unit(t * length - u * a, t)
	local bend = math.acos(math.clamp(u:Dot(f), -1, 1))
	local away = unit(f - u * f:Dot(u), -unit(out - u * out:Dot(u), Vector3.zAxis))
	return u, bend, away
end

-- The rotation that points a hanging limb (-Y) along `u`, with its hinge (X) set so that bending by
-- `sign` x angle moves the lower bone towards `away`.
local function limbFrame(u: Vector3, away: Vector3, sign: number): CFrame
	local x = if sign > 0 then u:Cross(away) else away:Cross(u)
	return CFrame.fromMatrix(Vector3.zero, unit(x, Vector3.xAxis), -u)
end

local function setJoint(ref: JointRef?, rot: CFrame)
	if ref and ref.target.Parent then
		ref.target.CFrame = ref.c0 * rot
	end
end

-- ===== Setup =====
local function findJoints(character: Model): { [string]: JointRef }
	local a1s: { [string]: Attachment } = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("Attachment") and string.sub(d.Name, 1, 6) == "PD_A1_" then
			a1s[string.sub(d.Name, 7)] = d
		end
	end
	local joints: { [string]: JointRef } = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("Attachment") and string.sub(d.Name, 1, 5) == "PD_T_" then
			local name = string.sub(d.Name, 6)
			local a0 = d.Parent and d.Parent:FindFirstChild("PD_A0_" .. name)
			if a0 and a0:IsA("Attachment") then
				joints[(string.gsub(name, " ", ""))] = { target = d, a0 = a0, a1 = a1s[name], c0 = a0.CFrame }
			end
		end
	end
	return joints
end

-- Distance between two joints that sit on the same part: the first joint's Part1 is the second one's Part0.
local function boneLength(first: JointRef, second: JointRef): number?
	local a1 = first.a1
	if not a1 or a1.Parent ~= second.a0.Parent then
		return nil
	end
	return (second.a0.Position - a1.Position).Magnitude
end

-- Builds the pose for a character that Ragdoll.Setup has already prepared. Returns nil if the rig is not R15
-- (or a joint this needs is missing).
function DuelPose.new(character: Model): Pose?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return nil
	end
	local joints = findJoints(character)
	local feet: { Foot } = {}
	for _, side in ipairs({ -1, 1 }) do
		local name = if side < 0 then "Left" else "Right"
		local hip, knee, ankle = joints[name .. "Hip"], joints[name .. "Knee"], joints[name .. "Ankle"]
		if not hip or not knee or not ankle then
			return nil
		end
		local upper, lower = boneLength(hip, knee), boneLength(knee, ankle)
		local footPart = ankle.a1 and ankle.a1.Parent
		if not upper or not lower or not footPart or not footPart:IsA("BasePart") then
			return nil
		end
		table.insert(feet, {
			side = side,
			hipX = side * math.abs(root.CFrame:PointToObjectSpace(hip.a0.WorldPosition).X),
			reach = 0.5,
			toeOut = if side > 0 then -FRONT_TOE_OUT else BACK_TOE_OUT,
			pos = Vector3.zero,
			from = Vector3.zero,
			t = 1,
			time = STEP_TIME_SLOW,
			lift = STEP_LIFT_SLOW,
			hip = hip,
			knee = knee,
			ankle = ankle,
			upper = upper,
			lower = lower,
			drop = (ankle.a1 :: Attachment).Position.Y + footPart.Size.Y / 2,
		})
	end
	local pelvis = feet[1].hip.a0.Parent
	local shoulder, elbow, wrist = joints.RightShoulder, joints.RightElbow, joints.RightWrist
	local chest = shoulder and shoulder.a0.Parent
	if not pelvis or not pelvis:IsA("BasePart") or not chest or not chest:IsA("BasePart") then
		return nil
	end
	if not joints.Root or not joints.Waist or not elbow or not wrist then
		return nil
	end
	return {
		character = character,
		humanoid = humanoid,
		root = root,
		pelvis = pelvis,
		chest = chest,
		joints = joints,
		feet = feet,
		planted = false,
		clock = math.random() * 10,
		upperArm = boneLength(shoulder, elbow) or 0.8,
		lowerArm = boneLength(elbow, wrist) or 0.8,
		leftUpperArm = if joints.LeftShoulder and joints.LeftElbow
			then boneLength(joints.LeftShoulder, joints.LeftElbow) or 0.8
			else 0.8,
		leftLowerArm = if joints.LeftElbow and joints.LeftWrist
			then boneLength(joints.LeftElbow, joints.LeftWrist) or 0.8
			else 0.8,
	}
end

-- ===== Feet =====
local function groundY(p: Pose): number
	return p.root.Position.Y - p.root.Size.Y / 2 - p.humanoid.HipHeight
end

-- Where a foot belongs in the stance, on the ground. The weapon (right) foot leads, further in a thrust; the
-- left foot is behind.
local function footHome(foot: Foot, basis: CFrame, ground: number, lunge: number): Vector3
	local z = if foot.side > 0 then -(FRONT_FOOT + LUNGE_STEP * lunge) else BACK_FOOT
	local home = basis:PointToWorldSpace(Vector3.new(foot.hipX + foot.side * FOOT_SPREAD, 0, z * foot.reach))
	return Vector3.new(home.X, ground, home.Z)
end

local function stepFeet(p: Pose, dt: number, basis: CFrame, velocity: Vector3, lunge: number)
	local ground = groundY(p)
	local speed = velocity.Magnitude
	local pace = math.clamp(speed / FULL_SPEED, 0, 1)
	local heading = if speed > 0.5 then velocity.Unit else Vector3.zero

	-- Each leg's reach: with the hip this high, how far from the point under it the foot can stand.
	for _, foot in ipairs(p.feet) do
		local height = foot.hip.a0.WorldPosition.Y - ground - foot.drop
		local length = (foot.upper + foot.lower) * 0.98
		foot.reach = math.clamp(math.sqrt(math.max(0, length * length - height * height)), 0.2, 1.2)
	end

	if not p.planted then
		for _, foot in ipairs(p.feet) do
			foot.pos = footHome(foot, basis, ground, lunge)
			foot.t = 1
		end
		p.planted = true
	end

	local stepping = 0
	for _, foot in ipairs(p.feet) do
		if foot.t < 1 then
			stepping += 1
		end
	end

	-- Which planted foot is furthest from its place?
	local worst: Foot? = nil
	local worstErr = 0
	for _, foot in ipairs(p.feet) do
		local home = footHome(foot, basis, ground, lunge)
		local offset = Vector3.new(foot.pos.X - home.X, 0, foot.pos.Z - home.Z)
		local err = offset.Magnitude
		if err > FOOT_SNAP then
			foot.pos = home
			foot.t = 1
		elseif foot.t >= 1 then
			-- Too far from the hip to stay planted (the body outran it): it slides along at the limit of the
			-- leg's reach.
			local hipAt = foot.hip.a0.WorldPosition
			local fromHip = Vector3.new(foot.pos.X - hipAt.X, 0, foot.pos.Z - hipAt.Z)
			if fromHip.Magnitude > foot.reach then
				fromHip = fromHip.Unit * foot.reach
			end
			foot.pos = Vector3.new(hipAt.X + fromHip.X, ground, hipAt.Z + fromHip.Z)
			-- How far it is from its place, as a share of its reach
			err = Vector3.new(foot.pos.X - home.X, 0, foot.pos.Z - home.Z).Magnitude / foot.reach
			if err > worstErr then
				worst, worstErr = foot, err
			end
		end
	end
	if worst and (worstErr > STEP_FORCE or (stepping == 0 and worstErr > STEP_TRIGGER + 0.2 * pace)) then
		worst.from = worst.pos
		worst.t = 0
		worst.time = STEP_TIME_SLOW + (STEP_TIME_FAST - STEP_TIME_SLOW) * pace
		worst.lift = (STEP_LIFT_SLOW + (STEP_LIFT_FAST - STEP_LIFT_SLOW) * pace) * worst.reach
	end

	-- Move the feet that are in the air. The landing spot follows the body while the foot is on its way.
	for _, foot in ipairs(p.feet) do
		if foot.t < 1 then
			foot.t = math.min(1, foot.t + dt / foot.time)
			local goal = footHome(foot, basis, ground, lunge) + heading * (STEP_LEAD * pace * foot.reach)
			local ease = foot.t * foot.t * (3 - 2 * foot.t)
			local flat = foot.from:Lerp(goal, ease)
			foot.pos = Vector3.new(flat.X, ground + math.sin(foot.t * math.pi) * foot.lift, flat.Z)
		end
	end
end

local function poseLeg(p: Pose, foot: Foot, basis: CFrame)
	local pelvisCF = p.pelvis.CFrame
	local pelvisRot = pelvisCF.Rotation
	local ankleAt = foot.pos + Vector3.new(0, foot.drop, 0)
	local d = pelvisCF:VectorToObjectSpace(ankleAt - foot.hip.a0.WorldPosition)
	-- Knees point forward and a little outwards.
	local pole = pelvisCF:VectorToObjectSpace(basis.LookVector + basis.RightVector * foot.side * 0.3)
	local u, bend, away = solve(d, foot.upper, foot.lower, pole)
	local hipRot = limbFrame(u, away, -1)
	local kneeRot = CFrame.Angles(-bend, 0, 0)
	setJoint(foot.hip, hipRot)
	setJoint(foot.knee, kneeRot)
	-- The foot stays flat, toes turned out, and points its toes down a little while it is in the air.
	local inAir = if foot.t < 1 then math.sin(foot.t * math.pi) else 0
	local footRot = basis.Rotation * CFrame.Angles(0, foot.toeOut, 0) * CFrame.Angles(-math.rad(18) * inAir, 0, 0)
	setJoint(foot.ankle, (pelvisRot * hipRot * kneeRot):Inverse() * footRot)
end

-- ===== Hands =====
local HAND_LIFT = 2.3 -- studs the hands rise for an overhead aim
local HAND_LIFT_FROM, HAND_LIFT_FULL = math.rad(30), math.rad(90) -- aim pitch where the rise starts and is complete
-- Where the weapon hand goes for a tip at `tipPos` (world). `shoulderRest` is the weapon shoulder in root space,
-- `bladeLength` the distance from the grip to the tip. `pitch` (optional, the aim's pitch) raises the hands for a
-- high aim: at a full overhead wind-up they are above the head.
function DuelPose.handPoint(
	basis: CFrame,
	shoulderRest: Vector3,
	tipPos: Vector3,
	bladeLength: number,
	pitch: number?
): Vector3
	local t = math.clamp(((pitch or 0) - HAND_LIFT_FROM) / (HAND_LIFT_FULL - HAND_LIFT_FROM), 0, 1)
	local lift = HAND_LIFT * t * t * (3 - 2 * t) -- eased in and out
	local centre =
		basis:PointToWorldSpace(Vector3.new(HANDS_CENTRE.X, shoulderRest.Y + HANDS_CENTRE.Y + lift, HANDS_CENTRE.Z))
	return tipPos - unit(tipPos - centre, basis.LookVector) * bladeLength
end

-- Switches the left hand's hold on the hilt on or off, and returns its place on the hilt while it holds.
-- It holds when `want` is true, the weapon is in the weapon hand and the left hand has not been cut off.
local function offHand(p: Pose, want: boolean): Attachment?
	local pull = p.offPull
	if not pull or not pull.Parent then
		local weapon = p.character:FindFirstChild("PD_Weapon")
		local handle = weapon and weapon:FindFirstChild("Handle")
		local found = handle and handle:FindFirstChild("PD_OffHandPull")
		local grip = handle and handle:FindFirstChild("PD_OffGrip")
		local weld = handle and handle:FindFirstChild("PD_GripWeld")
		if not (found and found:IsA("AlignPosition") and grip and grip:IsA("Attachment")) then
			return nil
		end
		pull = found
		p.offPull = found
		p.offGrip = grip
		p.gripWeld = if weld and weld:IsA("Weld") then weld else nil
	end
	local palm = pull.Attachment0
	local hand = palm and palm.Parent
	local weld = p.gripWeld
	local hold = want
		and hand ~= nil
		and not hand:GetAttribute("PD_Severed")
		and (weld == nil or weld.Enabled)
		and not p.humanoid.PlatformStand
	if pull.Enabled ~= hold then
		pull.Enabled = hold
	end
	return if hold then p.offGrip else nil
end

-- ===== Every frame =====
function DuelPose.step(p: Pose, dt: number, input: Input)
	local root = p.root
	if not root.Parent or not p.pelvis.Parent or not p.chest.Parent then
		return
	end
	local basis = input.basis
	local joints = p.joints
	p.clock += dt
	local breath = math.sin(p.clock * BREATH_RATE)
	local sway = math.sin(p.clock * SWAY_RATE)

	local velocity = root.AssemblyLinearVelocity
	velocity = Vector3.new(velocity.X, 0, velocity.Z)
	local localVel = basis:VectorToObjectSpace(velocity)
	local forward = math.clamp(-localVel.Z / FULL_SPEED, -1, 1)
	local strafe = math.clamp(localVel.X / FULL_SPEED, -1, 1)
	local lunge = math.clamp(input.lunge, 0, 1)

	-- Hips and chest
	local lead = math.clamp((input.yawSpeed or 0) * SWING_LEAD, -SWING_TURN_MAX, SWING_TURN_MAX)
	local rootRot = CFrame.Angles(0, STANCE_YAW - lead * 0.5, 0)
		* CFrame.Angles(-STANCE_LEAN - MOVE_LEAN * forward - LUNGE_LEAN * lunge, 0, -STRAFE_LEAN * strafe + SWAY * sway)
	local waistRot = CFrame.Angles(0, -input.yaw * AIM_TWIST - lead * 0.5, 0)
		* CFrame.Angles(input.pitch * AIM_ARCH + BREATH * breath, 0, -SWAY * sway * 0.6)
	setJoint(joints.Root, rootRot)
	setJoint(joints.Waist, waistRot)

	-- Head: face the opponent, whatever the hips and chest are doing
	local lookPitch = -math.rad(4)
	local focus = input.focus
	local head = p.character:FindFirstChild("Head")
	if focus and head and head:IsA("BasePart") then
		local to = focus - head.Position
		local flat = Vector3.new(to.X, 0, to.Z).Magnitude
		if flat > 0.5 then
			lookPitch = math.clamp(math.atan2(to.Y, flat), -HEAD_PITCH_LIMIT, HEAD_PITCH_LIMIT)
		end
	end
	setJoint(joints.Neck, (rootRot * waistRot):Inverse() * CFrame.Angles(lookPitch, 0, 0))

	-- Left arm: on the hilt below the weapon hand. A shove lets go and drives it straight out; with the weapon
	-- dropped (or the arm cut) it is a guard by the chest instead.
	local shoveLift = input.shoveLift
	local offGrip = offHand(p, shoveLift == nil)
	local leftShoulder = joints.LeftShoulder
	if offGrip and leftShoulder and leftShoulder.a0.Parent then
		local d = p.chest.CFrame:VectorToObjectSpace(offGrip.WorldPosition - leftShoulder.a0.WorldPosition)
		local u, bend, away = solve(d, p.leftUpperArm, p.leftLowerArm, OFF_ELBOW_POLE)
		setJoint(leftShoulder, limbFrame(u, away, 1))
		setJoint(joints.LeftElbow, CFrame.Angles(bend, 0, 0))
	elseif shoveLift then
		setJoint(joints.LeftShoulder, CFrame.Angles(0, -STANCE_YAW, 0) * CFrame.Angles(shoveLift, 0, 0))
		setJoint(joints.LeftElbow, CFrame.Angles(input.shoveElbow, 0, 0))
	elseif p.character:GetAttribute("PD_Shield") == true then
		local up = input.blocking
		local lift = (if up then SHIELD_UP_LIFT else SHIELD_REST_LIFT) + BREATH * breath
		local yaw = if up then SHIELD_UP_YAW else SHIELD_REST_YAW + input.yaw * GUARD_SWING
		setJoint(joints.LeftShoulder, CFrame.Angles(0, yaw, 0) * CFrame.Angles(lift, 0, 0))
		setJoint(joints.LeftElbow, CFrame.Angles(if up then SHIELD_UP_ELBOW else SHIELD_REST_ELBOW, 0, 0))
	else
		local lift = (if input.blocking then BLOCK_LIFT else GUARD_LIFT) + BREATH * breath - math.rad(6) * forward
		setJoint(
			joints.LeftShoulder,
			CFrame.Angles(0, input.yaw * GUARD_SWING, 0) * CFrame.Angles(lift, 0, math.rad(8))
		)
		setJoint(joints.LeftElbow, CFrame.Angles(GUARD_ELBOW, 0, 0))
	end
	setJoint(joints.LeftWrist, CFrame.identity)

	-- Weapon (right) arm: the weapon moves the hand; this only shapes the arm behind it
	local shoulder, wrist = joints.RightShoulder, joints.RightWrist
	local wristAt = wrist.a1
	if shoulder.a0.Parent and wristAt and wristAt.Parent then
		local chestCF = p.chest.CFrame
		local d = chestCF:VectorToObjectSpace(wristAt.WorldPosition - shoulder.a0.WorldPosition)
		local u, bend, away = solve(d, p.upperArm, p.lowerArm, ELBOW_POLE)
		setJoint(shoulder, limbFrame(u, away, 1))
		setJoint(joints.RightElbow, CFrame.Angles(bend, 0, 0))
	end

	-- Legs: not while knocked down (the body is limp); the feet are placed again on getting up
	if p.humanoid.PlatformStand then
		p.planted = false
		return
	end
	stepFeet(p, dt, basis, velocity, lunge)
	for _, foot in ipairs(p.feet) do
		poseLeg(p, foot, basis)
	end
end

DuelPose.HAND_REACH = HAND_REACH

-- A hit's push (Dec 17, J-Rose: "on their feet"). The fighter is planted: the root (and so the feet) slides
-- at most ROOT_SHOVE studs/s and never up, the upper body takes the whole push and rocks back on its muscles,
-- and the legs take none. velocity: studs/s, from the server.
local ROOT_SHOVE = 14
local UPPER = {
	UpperTorso = 1,
	Torso = 1,
	Head = 1.1,
	LowerTorso = 0.5,
	LeftUpperArm = 0.8,
	RightUpperArm = 0.8,
	LeftLowerArm = 0.8,
	RightLowerArm = 0.8,
	LeftHand = 0.8,
	RightHand = 0.8,
	["Left Arm"] = 0.8,
	["Right Arm"] = 0.8,
}
-- hitPart, hitVelocity (optional): the struck part also takes this velocity, whichever part it is.
function DuelPose.Shove(character: Model, velocity: Vector3, hitPart: string?, hitVelocity: Vector3?)
	if hitPart and hitVelocity then
		local struck = character:FindFirstChild(hitPart)
		if struck and struck:IsA("BasePart") and struck.Name ~= "HumanoidRootPart" and not struck.Anchored then
			struck:ApplyImpulse(hitVelocity * struck.AssemblyMass)
		end
	end
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local root = character:FindFirstChild("HumanoidRootPart")
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") and part.AssemblyRootPart == part and not part.Anchored then
			if part == root then
				local push = if flat.Magnitude > ROOT_SHOVE then flat.Unit * ROOT_SHOVE else flat
				part.AssemblyLinearVelocity += push
			else
				local share = UPPER[part.Name]
				if share then
					part.AssemblyLinearVelocity += flat * share
				elseif part.Parent ~= character then
					part.AssemblyLinearVelocity += flat -- a loose piece (a dropped weapon or shield)
				end
			end
		end
	end
end

return DuelPose

local function zzBroken(
