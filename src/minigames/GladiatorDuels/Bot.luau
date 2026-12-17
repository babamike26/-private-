--!strict
-- Bot.luau (child of GladiatorDuels)
-- A bot gladiator built on BotKit (ReplicatedStorage.BotKit). Used for solo practice instead of the training post.
--
-- The bot is an R15 character with the same active ragdoll (Ragdoll.luau) and weapon (Weapons.luau) as a player.
-- A player's client moves the muscle targets, the facing and the weapon target every frame
-- (GladiatorDuelsClient). For the bot, the "Controller" below does the same on the server, with the same
-- numbers, so the bot's swings obey the same physics and the same server hit rules as a player's swing.
-- The BotKit brain picks what to do (approach, swing, block, back off the ring edge, recover) at the skill's
-- think rate; the controller then moves the aim smoothly every frame.
--
-- ServerStorage attributes:
--   DuelsBots = false       solo practice uses the training post again (Bots = false does the same for all modes)
--   DuelsBotSkill = "Easy" | "Medium" | "Hard"   (falls back to BotSkill, then "Medium")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BotKitFolder = ReplicatedStorage:WaitForChild("BotKit")
local BotKit = require(BotKitFolder)
local BotBrain = require(BotKitFolder:WaitForChild("Brain"))
local BotRound = require(BotKitFolder:WaitForChild("Round"))
local DuelPose = require(ReplicatedStorage:WaitForChild("DuelPose"))

local Bot = {}

-- ===== The same control numbers as GladiatorDuelsClient =====
local YAW_LIMIT = math.rad(110)
local AIM_SLEW = math.rad(500)
local PITCH_MIN, PITCH_MAX = math.rad(-40), math.rad(110)
local GUARD_YAW, GUARD_PITCH = math.rad(8), math.rad(12)
local BLOCK_YAW, BLOCK_PITCH = math.rad(45), math.rad(30)
local HAND_DISTANCE = DuelPose.HAND_REACH
local ONE_HAND_REACH = 1.6
local ARC_CENTRE = Vector3.new(0.25, -0.2, -0.8)

-- ===== Bot behaviour =====
local STRIKE_RANGE = 5.2 -- start a swing when the opponent's root is this close
local CLOSE_TO = 4.2 -- walk to this distance from the opponent
local EDGE_MARGIN = 3.5 -- back off when this close to the ring edge
local WINDUP_YAW, WINDUP_PITCH = math.rad(95), math.rad(35) -- where a swing starts (side is random)
local STRIKE_YAW, STRIKE_PITCH = math.rad(50), math.rad(-25) -- where it ends, on the other side
-- Overhead chop (Dec 16: the bot uses the player's four slashes too): from over the head down to low in front.
local CHOP_CHANCE = 0.3
local CHOP_YAW, CHOP_HIGH, CHOP_LOW = math.rad(15), math.rad(105), math.rad(-35)
local WINDUP_TIME = 0.35
local STRIKE_TIME = 0.3
local THREAT_RANGE = 8 -- an enemy edge this close and this fast is a swing to block
local THREAT_SPEED = 30
local BLOCK_TIME = 0.5

local SKIN = Color3.fromRGB(204, 142, 105)
local TUNIC = Color3.fromRGB(120, 30, 30)
local LEGS = Color3.fromRGB(90, 70, 50)

-- What the duel tells the bot every think tick.
export type Info = {
	ringCenter: Vector3,
	ringRadius: number,
	opponentRoot: () -> BasePart?,
	opponentEdge: () -> BasePart?,
	canFight: () -> boolean, -- the countdown is over and the duel is not finished
	stunned: () -> boolean, -- knocked down or staggered
	disarmed: () -> boolean,
}

export type Handle = {
	model: Model,
	root: BasePart,
	start: (info: Info) -> (),
	stop: () -> (),
}

type Controller = {
	yaw: number,
	pitch: number,
	aimYaw: number,
	aimPitch: number,
	blocking: boolean,
	slew: number,
	phase: number,
	focus: () -> Vector3?, -- where the bot looks (the opponent's head)
}

function Bot.enabled(): boolean
	return BotKit.Skill.enabled("Duels")
end

-- Builds the bot's character (yields while Roblox builds the body). Parented to `parent`, standing at `cf`.
function Bot.spawn(parent: Instance, cf: CFrame, name: string, tunic: Color3?): Handle?
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = SKIN
	description.LeftArmColor = SKIN
	description.RightArmColor = SKIN
	description.TorsoColor = tunic or TUNIC
	description.LeftLegColor = LEGS
	description.RightLegColor = LEGS
	local ok, model = pcall(BotKit.Body.newCharacter, name, cf, parent, description)
	if not ok or not model then
		warn("Gladiator Duels: could not build the bot: " .. tostring(model))
		return nil
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid then
		model:Destroy()
		return nil
	end
	humanoid.DisplayName = name
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer

	local round: BotRound.Round? = nil
	local conn: RBXScriptConnection? = nil

	local handle: Handle
	handle = {
		model = model,
		root = root,
		start = function(info: Info)
			-- Server owns every part (ragdoll limbs and the weapon are separate assemblies).
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") and not d.Anchored and d:CanSetNetworkOwnership() then
					d:SetNetworkOwner(nil)
				end
			end
			local ctl = Bot.newController(model, root, function()
				local opp = info.opponentRoot()
				local head = opp and opp.Parent and opp.Parent:FindFirstChild("Head")
				if head and head:IsA("BasePart") then
					return head.Position
				end
				return if opp then opp.Position else nil
			end)
			conn = RunService.Heartbeat:Connect(function(dt)
				local okStep, err = pcall(Bot.stepController, ctl, model, root, dt)
				if not okStep then
					warn("Gladiator Duels bot: " .. tostring(err))
					if conn then
						conn:Disconnect()
					end
				end
			end)
			local newRound = BotRound.new({ mode = "Duels", folder = parent })
			round = newRound
			local body = BotKit.Body.custom({
				model = model,
				position = function()
					return if model.Parent and humanoid.Health > 0 then root.Position else nil
				end,
				velocity = function()
					return root.AssemblyLinearVelocity
				end,
				alive = function()
					return model.Parent ~= nil and humanoid.Health > 0
				end,
				moveTo = function(goal: Vector3)
					humanoid:MoveTo(goal)
				end,
				stop = function()
					humanoid:MoveTo(root.Position)
				end,
				destroy = function() end, -- the duel removes the model (Bot.stop)
			})
			newRound.add({ name = name, body = body, actions = Bot.actions(info, ctl, humanoid, root) })
			newRound.start()
		end,
		stop = function()
			if conn then
				conn:Disconnect()
				conn = nil
			end
			local r = round
			round = nil
			if r then
				r.stop()
			end
			model:Destroy()
		end,
	}
	return handle
end

-- ===== Controller: the server-side copy of what a player's client does each frame =====
type Target = { att: Attachment, c0: CFrame }

local targetCache: {
	[Model]: {
		targets: { [string]: Target },
		shoulderRest: Vector3,
		weaponTarget: Attachment?,
		facing: AlignOrientation?,
		bladeLength: number,
		pose: DuelPose.Pose?, -- the shared body pose (ReplicatedStorage.DuelPose)
	},
} =
	{}

function Bot.newController(model: Model, root: BasePart, focus: () -> Vector3?): Controller
	local targets: { [string]: Target } = {}
	local shoulderRest = Vector3.new(1, 1.4, 0)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Attachment") and string.sub(d.Name, 1, 5) == "PD_T_" then
			local name = string.sub(d.Name, 6)
			local part0 = d.Parent
			local a0 = part0 and part0:FindFirstChild("PD_A0_" .. name)
			if a0 and a0:IsA("Attachment") then
				local key = (string.gsub(name, " ", ""))
				targets[key] = { att = d, c0 = a0.CFrame }
				if key == "RightShoulder" then
					shoulderRest = root.CFrame:PointToObjectSpace(a0.WorldPosition)
				end
			end
		end
	end
	local facing = root:FindFirstChild("PD_Facing")
	local weaponTarget = root:FindFirstChild("PD_WeaponTarget")
	local bladeLength = 3.5
	local weapon = model:FindFirstChild("PD_Weapon")
	local handle = weapon and weapon:FindFirstChild("Handle")
	local grip = handle and handle:FindFirstChild("PD_Grip")
	local edge = weapon and weapon:FindFirstChild("Edge")
	if grip and grip:IsA("Attachment") and edge and edge:IsA("BasePart") then
		local tip = if edge:IsA("Part") and edge.Shape == Enum.PartType.Ball
			then edge.Position + (edge.Position - grip.WorldPosition).Unit * edge.Size.X / 2
			else (edge.CFrame * CFrame.new(0, edge.Size.Y / 2, 0)).Position
		bladeLength = (tip - grip.WorldPosition).Magnitude
	end
	targetCache[model] = {
		targets = targets,
		shoulderRest = shoulderRest,
		weaponTarget = if weaponTarget and weaponTarget:IsA("Attachment") then weaponTarget else nil,
		facing = if facing and facing:IsA("AlignOrientation") then facing else nil,
		bladeLength = bladeLength,
		pose = DuelPose.new(model),
	}
	model.Destroying:Once(function()
		targetCache[model] = nil
	end)
	return {
		yaw = GUARD_YAW,
		pitch = GUARD_PITCH,
		aimYaw = GUARD_YAW,
		aimPitch = GUARD_PITCH,
		blocking = false,
		slew = AIM_SLEW,
		phase = 0,
		focus = focus,
	}
end

local function aimDir(yaw: number, pitch: number): Vector3
	return (CFrame.Angles(0, -yaw, 0) * CFrame.Angles(pitch, 0, 0)).LookVector
end

function Bot.stepController(ctl: Controller, model: Model, root: BasePart, dt: number)
	local cache = targetCache[model]
	if not cache or not root.Parent then
		return
	end
	local function setTarget(joint: string, rot: CFrame)
		local t = cache.targets[joint]
		if t then
			t.att.CFrame = t.c0 * rot
		end
	end

	-- Facing (yaw only), towards the opponent
	local look = root.CFrame.LookVector
	local focus = ctl.focus()
	if focus then
		local flat = Vector3.new(focus.X - root.Position.X, 0, focus.Z - root.Position.Z)
		if flat.Magnitude > 0.5 then
			look = flat.Unit
		end
	end
	look = Vector3.new(look.X, 0, look.Z)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local basis = CFrame.lookAt(root.Position, root.Position + look)
	if cache.facing then
		cache.facing.CFrame = basis
	end

	-- Aim: rate-limited like a player's
	local goalYaw = math.clamp(ctl.yaw, -YAW_LIMIT, YAW_LIMIT)
	local goalPitch = math.clamp(ctl.pitch, PITCH_MIN, PITCH_MAX)
	if ctl.blocking then
		-- With a shield the left arm raises it (DuelPose) and the sword stays at guard.
		if model:GetAttribute("PD_Shield") == true then
			goalYaw, goalPitch = GUARD_YAW, GUARD_PITCH
		else
			goalYaw, goalPitch = BLOCK_YAW, BLOCK_PITCH
		end
	end
	local step = ctl.slew * dt
	ctl.aimYaw += math.clamp(goalYaw - ctl.aimYaw, -step, step)
	ctl.aimPitch += math.clamp(goalPitch - ctl.aimPitch, -step, step)
	local yaw, pitch = ctl.aimYaw, ctl.aimPitch

	local weaponTarget = cache.weaponTarget
	if weaponTarget then
		local sr = cache.shoulderRest
		local centre = basis:PointToWorldSpace(Vector3.new(sr.X * ARC_CENTRE.X, sr.Y + ARC_CENTRE.Y, ARC_CENTRE.Z))
		local aimWorld = basis:VectorToWorldSpace(aimDir(yaw, pitch))
		local tipPos = centre + aimWorld * (HAND_DISTANCE + cache.bladeLength)
		local handPos = DuelPose.handPoint(basis, sr, tipPos, cache.bladeLength)
		if model:GetAttribute("PD_OneHanded") == true then
			-- One-handed (the gladius): the hand round the shoulder, the blade straight out, as the client does.
			handPos = basis:PointToWorldSpace(sr) + aimWorld * ONE_HAND_REACH
			tipPos = handPos + aimWorld * cache.bladeLength
		end
		local aim = (tipPos - handPos).Unit
		local up = basis.UpVector
		if math.abs(aim:Dot(up)) > 0.97 then
			up = -basis.LookVector
		end
		local goal = CFrame.lookAt(handPos, handPos + aim, up) * CFrame.Angles(-math.pi / 2, 0, 0)
		weaponTarget.CFrame = root.CFrame:ToObjectSpace(goal)
	end

	-- Muscles: the shared pose (stance, stepping feet, arm shape, head), the same as a player's client uses
	local pose = cache.pose
	if pose then
		DuelPose.step(pose, dt, {
			basis = basis,
			yaw = yaw,
			pitch = pitch,
			blocking = ctl.blocking,
			lunge = 0,
			shoveLift = nil,
			shoveElbow = 0,
			focus = focus,
		})
		return
	end
	-- Fallback if the shared pose could not use this rig: the simple walk cycle
	local vel = root.AssemblyLinearVelocity
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local moving = math.clamp(speed / 12, 0, 1)
	ctl.phase += dt * (4 + speed * 0.6)
	local stride = math.rad(35) * moving
	local swingL = math.sin(ctl.phase) * stride
	local kneeL = math.max(0, math.cos(ctl.phase)) * stride * 1.3
	local kneeR = math.max(0, -math.cos(ctl.phase)) * stride * 1.3
	setTarget("Root", CFrame.Angles(-math.rad(8) * moving, 0, 0))
	setTarget("Waist", CFrame.Angles(0, -yaw * 0.3, 0))
	setTarget("LeftHip", CFrame.Angles(swingL + math.rad(8), 0, 0))
	setTarget("RightHip", CFrame.Angles(-swingL + math.rad(8), 0, 0))
	setTarget("LeftKnee", CFrame.Angles(-kneeL - math.rad(12), 0, 0))
	setTarget("RightKnee", CFrame.Angles(-kneeR - math.rad(12), 0, 0))
	setTarget("RightElbow", CFrame.Angles(math.rad(25), 0, 0))
	local guardLift = if ctl.blocking then math.rad(70) else math.rad(40)
	setTarget("LeftShoulder", CFrame.Angles(0, yaw * 0.25, 0) * CFrame.Angles(guardLift, 0, 0))
	setTarget("LeftElbow", CFrame.Angles(math.rad(85), 0, 0))
end

-- ===== Brain: BotKit actions =====
type BotT = BotRound.Bot

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- keep a goal inside the ring
local function inRing(info: Info, p: Vector3): Vector3
	local off = flat(p - info.ringCenter)
	local maxR = info.ringRadius - EDGE_MARGIN
	if off.Magnitude > maxR then
		off = off.Unit * maxR
	end
	return Vector3.new(info.ringCenter.X + off.X, p.Y, info.ringCenter.Z + off.Z)
end

function Bot.actions(info: Info, ctl: Controller, humanoid: Humanoid, root: BasePart): { BotBrain.Action<BotT> }
	local function guard()
		ctl.yaw, ctl.pitch = GUARD_YAW, GUARD_PITCH
	end
	local function oppDist(): (number, BasePart?)
		local opp = info.opponentRoot()
		if not opp or not opp.Parent then
			return math.huge, nil
		end
		return flat(opp.Position - root.Position).Magnitude, opp
	end

	return {
		-- Knocked down or staggered: stand still and hold guard until the muscles come back.
		{
			name = "Recover",
			score = function()
				return if info.stunned() then 1 else 0
			end,
			run = function()
				humanoid:MoveTo(root.Position)
				guard()
				return if info.stunned() then "running" else "done"
			end,
			cooldown = 0,
		},
		-- Too near the ring edge: walk back towards the middle.
		{
			name = "AwayFromEdge",
			commit = 0.4,
			score = function(bot: BotT)
				if not info.canFight() then
					return 0
				end
				local d = flat(root.Position - info.ringCenter).Magnitude
				local margin = EDGE_MARGIN + bot.skill.hazardMargin * 0.2
				return if d > info.ringRadius - margin then 0.9 else 0
			end,
			run = function()
				humanoid:MoveTo(inRing(info, info.ringCenter + flat(root.Position - info.ringCenter) * 0.3))
				return "running"
			end,
		},
		-- The opponent's weapon is swinging in fast: raise the shield (or the blade across the body) after the
		-- reaction delay. The delay is rolled for each swing, so a slow roll blocks too late.
		{
			name = "Block",
			commit = BLOCK_TIME,
			score = function(bot: BotT, now: number)
				if not info.canFight() or info.disarmed() then
					return 0
				end
				local edge = info.opponentEdge()
				if not edge then
					return 0
				end
				local last = bot.memory.lastEdge :: Vector3?
				local lastT = (bot.memory.lastEdgeT or now) :: number
				bot.memory.lastEdge, bot.memory.lastEdgeT = edge.Position, now
				if not last or now - lastT <= 0 then
					return 0
				end
				local speed = (edge.Position - last).Magnitude / (now - lastT)
				local near = (edge.Position - root.Position).Magnitude < THREAT_RANGE
				if not (near and speed > THREAT_SPEED) then
					bot.memory.threatSince = nil
					return 0
				end
				local since = (bot.memory.threatSince or now) :: number
				if not bot.memory.threatSince then
					bot.memory.threatSince = since
					bot.memory.reactDelay = bot.rng:NextNumber(bot.skill.reactMin, bot.skill.reactMax) * 0.5
				end
				if now - since < ((bot.memory.reactDelay or 0) :: number) then
					return 0 -- not seen it yet
				end
				return 0.7
			end,
			enter = function(bot: BotT, now: number)
				ctl.blocking = true
				bot.memory.blockStart = now
			end,
			run = function(bot: BotT, _dt: number, now: number)
				humanoid:MoveTo(root.Position)
				return if now - ((bot.memory.blockStart or now) :: number) > BLOCK_TIME then "done" else "running"
			end,
			exit = function(bot: BotT)
				ctl.blocking = false
				bot.memory.threatSince = nil
				bot.memory.blockStart = nil
			end,
			cooldown = 0.6,
		},
		-- Disarmed: back away from the opponent until the weapon comes back.
		{
			name = "BackOff",
			score = function()
				return if info.canFight() and info.disarmed() then 0.65 else 0
			end,
			run = function()
				local _, opp = oppDist()
				if opp then
					local away = flat(root.Position - opp.Position)
					away = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
					humanoid:MoveTo(inRing(info, root.Position + away * 6))
				end
				guard()
				return if info.disarmed() then "running" else "done"
			end,
		},
		-- In range: swing. Wind up on one side, then sweep across through the opponent.
		{
			name = "Swing",
			commit = WINDUP_TIME + STRIKE_TIME,
			score = function(bot: BotT, now: number)
				if not info.canFight() or info.disarmed() then
					return 0
				end
				if now < ((bot.memory.nextSwing or 0) :: number) then
					return 0
				end
				local d = oppDist()
				return if d <= STRIKE_RANGE then 0.6 else 0
			end,
			enter = function(bot: BotT, now: number)
				local side = if bot.rng:NextNumber() < 0.5 then 1 else -1
				local err = math.rad(bot.skill.aimYaw)
				local perr = math.rad(bot.skill.aimPitch)
				bot.memory.swingSide = side
				bot.memory.swingStart = now
				ctl.slew = AIM_SLEW * bot.skill.speed
				if bot.rng:NextNumber() < CHOP_CHANCE then
					bot.memory.strikeYaw = CHOP_YAW + bot.rng:NextNumber(-err, err)
					bot.memory.strikePitch = CHOP_LOW + bot.rng:NextNumber(-perr, perr)
					ctl.yaw, ctl.pitch = CHOP_YAW, CHOP_HIGH
				else
					bot.memory.strikeYaw = side * STRIKE_YAW + bot.rng:NextNumber(-err, err)
					bot.memory.strikePitch = STRIKE_PITCH + bot.rng:NextNumber(-perr, perr)
					ctl.yaw, ctl.pitch = -side * WINDUP_YAW, WINDUP_PITCH
				end
			end,
			run = function(bot: BotT, _dt: number, now: number)
				local t = now - (bot.memory.swingStart :: number)
				local _, opp = oppDist()
				if opp then
					humanoid:MoveTo(inRing(info, opp.Position + flat(root.Position - opp.Position).Unit * CLOSE_TO))
				end
				if t < WINDUP_TIME then
					return "running"
				end
				ctl.yaw, ctl.pitch = bot.memory.strikeYaw :: number, bot.memory.strikePitch :: number
				if t < WINDUP_TIME + STRIKE_TIME then
					return "running"
				end
				return "done"
			end,
			exit = function(bot: BotT, now: number)
				guard()
				ctl.slew = AIM_SLEW
				bot.memory.nextSwing = now + bot.rng:NextNumber(bot.skill.reactMin, bot.skill.reactMax)
			end,
			cooldown = 0,
		},
		-- Close in on the opponent.
		{
			name = "Approach",
			score = function()
				if not info.canFight() then
					return 0
				end
				local d = oppDist()
				return if d < math.huge and d > CLOSE_TO then 0.5 else 0
			end,
			run = function()
				local d, opp = oppDist()
				if not opp then
					return "failed"
				end
				humanoid:MoveTo(inRing(info, opp.Position + flat(root.Position - opp.Position).Unit * CLOSE_TO))
				guard()
				return if d > CLOSE_TO then "running" else "done"
			end,
		},
		-- Nothing else to do: hold guard and step a little to the side.
		{
			name = "Guard",
			cooldown = 0.2,
			score = function()
				return 0.1
			end,
			enter = function(bot: BotT)
				bot.memory.strafe = if bot.rng:NextNumber() < 0.5 then 1 else -1
			end,
			run = function(bot: BotT)
				guard()
				local _, opp = oppDist()
				if opp and info.canFight() then
					local toOpp = flat(opp.Position - root.Position)
					if toOpp.Magnitude > 0.1 then
						local side = toOpp.Unit:Cross(Vector3.yAxis) * (bot.memory.strafe :: number)
						humanoid:MoveTo(inRing(info, root.Position + side * 3))
					end
				else
					humanoid:MoveTo(root.Position)
				end
				return "done"
			end,
		},
	}
end

return Bot
