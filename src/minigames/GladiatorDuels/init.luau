--!strict
-- GladiatorDuels (ModuleScript in ServerStorage > MiniGames)
-- WORK IN PROGRESS: physics melee duels. Not merged into main until it has been playtested.
-- Test it with the ServerStorage attribute ForceGame = "GladiatorDuels".
--
-- ===== The game =====
-- Bracket of 1v1 duels for up to 20 fighters. Bot gladiators (Bot.luau, built on BotKit) fill the bracket up to
-- DuelsFill fighters (ServerStorage attribute, default 20; 0 = players only), and fight each other and the
-- players. Once every player is out the game ends (DuelsWatchBots = true lets the bots fight on, for testing).
-- A player who is out watches the rest: the server marks them PD_Spectate and lists each duel (PD_Duel cards in
-- the round folder); their client flies the camera round a duel and lets them switch.
-- Fighters are paired up at random; every duel of a round runs at the same time, each in
-- its own sand ring on the arena floor. Duel winners go through to the next round (an odd player out gets a
-- bye) until one champion is left. With 20 players that is 5 rounds.
-- DuelsFill = 2 with one player is a long practice duel against one bot. With bots off (ServerStorage
-- DuelsBots = false or Bots = false) a lone player gets a training post: knock it out in time.
--
-- Win a duel by knockout (opponent's health to 0) or ring-out (opponent leaves the ring).
-- At the time limit the fighter with more health wins (tie: the one nearer the ring centre).
-- Duel losers are knocked out of the round with ctx.Eliminate. The champion is the round's winner.
--
-- ===== The fighting =====
-- Both fighters in a duel get the same random two-handed weapon (Weapons.luau): longsword or war mace.
-- (Spears, shields and two-handed weapons are out for now, 2026-12-13.)
-- Bodies are active ragdolls (Ragdoll.luau). The fighter's own client (src/client/GladiatorDuelsClient)
-- moves the weapon from mouse / touch / gamepad input with physics constraints, so a swing has weight and
-- momentum.
-- Hits are found here on the server, by overlapping each weapon's Edge part with the opponent's body. Damage
-- = (edge speed - MIN_SPEED) x DAMAGE_PER_SPEED x weapon weight x body zone:
--   head x1.6, torso x1.0; arm x0.5 (a hit that breaks a weapon-arm joint drops the weapon for DISARM_TIME);
--   leg x0.5 and the fighter is slowed for SLOW_TIME.
-- Thrust (stab, client double click / X button / Thrust button): an edge moving tip first along the blade counts as a
-- thrust (isThrust). It hits at lower speed than a swing, with its own damage (THRUST_*) and cooldown; the
-- longsword stabs hard (Sharp Thrust x1.3), the mace only jabs (Blunt Thrust x0.7).
-- Dodge (Ctrl / B / Dodge button) is a client-only side-step hop, and sprint (Shift / L3) a client-only speed-up.
-- Weapons collide with the opponent's body and weapon (not their owner's body) and deflect off them; a hit is
-- a fast edge touching the opponent (found with the weapon's probe, a little bigger than the edge).
-- Every limb joint also has its own health (injure): a hurt joint's muscle weakens, a broken one hangs limp.
-- Hurt or broken legs slow the fighter; an injured weapon arm swings weaker. The longsword is Sharp (wears joints
-- down fast, less knockback); the mace is Blunt (more knockback, a heavy hit breaks a joint outright).
-- A Sharp hit on an already broken joint severs the limb there (it falls off; no blood). A severed weapon arm
-- drops the weapon for the rest of the duel. Teardown puts limbs back after the duel.
-- Big hits stagger (weak muscles) or knock down (limp ragdoll). A blade that touches the other weapon first
-- is parried. The edge speed is measured from the server's own view of the edge's position, capped at
-- MAX_SPEED, and the edge must be within the weapon's reach of its owner, so a client cannot fake a hit.
-- Clients send nothing to the server in this game: the only RemoteEvent is server -> client.
--
-- ===== Map use =====
-- Rings are built in workspace.Arenas on the closed sand floor (heights are measured with a raycast, because
-- the Colosseum has moved since the guide's numbers). The pit doors, Colosseum and GameLoop are not touched.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Weapons = require(script.Weapons)
local Ragdoll = require(script.Ragdoll)
local Bot = require(script.Bot)
local DuelPose = require(ReplicatedStorage:WaitForChild("DuelPose"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))

local GladiatorDuels = {}
GladiatorDuels.Name = "Gladiator Duels"
GladiatorDuels.Description =
	"1v1 physics sword fights! Hold the mouse button and move to swing (swipe on phone, RT + right stick on console)."

-- ===== Tuning =====
local MAX_HP = 120 -- 300, then 200 on Dec 17; 120 later that day (J-Rose: "make the characters less strong", best of 3 bouts)
local ROUND_TIME = 50 -- seconds per bout in the bracket
local BOUTS, BOUT_WINS = 3, 2 -- each pairing fights up to 3 bouts; 2 wins take it (J-Rose, Dec 17)
local PRACTICE_BOUT_TIME = 90 -- seconds per bout against the bot in practice
local SOLO_TIME = 180 -- seconds of practice against the training post or the bot (60 until 2026-12-14)
local COUNTDOWN = 3
local RESULT_TIME = 3 -- seconds the result shows (and knocked-out fighters lie on the sand) after a round
local BETWEEN_ROUNDS = 3
local RING_RADIUS = 23 -- opened up from 14, then 20 (Jon, 2026-12-14)
local RING_HEIGHT = 1.5
local RING_SPREAD = 95 -- ring centres sit on a circle this far from the arena centre
local FILL_TO = 20 -- bots fill the bracket up to this many fighters (ServerStorage DuelsFill overrides, 0 = none)
local BOT_NAMES = {
	"Maximus",
	"Crixus",
	"Spartacus",
	"Flamma",
	"Priscus",
	"Verus",
	"Commodus",
	"Tetraites",
	"Hermes",
	"Carpophorus",
	"Spiculus",
	"Oenomaus",
	"Gannicus",
	"Marcus",
	"Lucius",
	"Titus",
	"Cassius",
	"Brutus",
	"Felix",
	"Nero",
}
local BYE_SPOT = Vector3.new(0, 0, 45) -- where a player with a bye waits (Y is measured)
local START_GAP = 6 -- each fighter starts this far from the ring centre
local RING_OUT_MARGIN = 1.5 -- out when the root is this far past the ring edge
local MIN_SPEED = 14 -- edge speed (studs/s) below which a touch does no damage
local MAX_SPEED = 130 -- edge speed cap (also limits what a cheating client could do); 110 until Dec 17
local DAMAGE_PER_SPEED = 1.1 -- 0.8 until Dec 17 (J-Rose: "stronger hits")
local MAX_HIT = 60
local HIT_COOLDOWN = 0.45 -- seconds between two hits by the same fighter
local SPEED_WINDOW = 0.1 -- seconds of edge positions used to measure its speed
local REACH_MARGIN = 5 -- the edge must be within Reach + this of its owner's root
-- Body zones (J-Rose, Dec 16: more hitboxes): one per R15 body part, each with its own damage multiplier.
-- Arm and leg zones carry no side in this table: "LeftLowerArm" uses LowerArm.
local ZONE_MULT: { [string]: number } = {
	Head = 1.6,
	UpperTorso = 1.0,
	LowerTorso = 0.9,
	UpperArm = 0.8, -- limbs raised on Dec 17 (J-Rose: hands and legs "take like no damage")
	LowerArm = 0.75,
	Hand = 0.6,
	UpperLeg = 0.8,
	LowerLeg = 0.75,
	Foot = 0.6,
}
local HAND_DROP_DAMAGE = 8 -- a hand hit this hard knocks the weapon (right) or shield (left) out of it
local SHIELD_HITS = 8 -- blocked blows before the shield breaks
local SHIELD_PUSH = 7 -- shove speed (studs/s) on the defender for each blocked blow
local SHIELD_BACK_TIME = 2.5 -- seconds before a knocked-off shield is back on the arm
-- Thrust (stab): the edge moving along the blade, tip first. A thrust is slower than a swing, so it has its own
-- damage: THRUST_BASE + (speed - THRUST_MIN_SPEED) x DAMAGE_PER_SPEED, times weapon weight and the damage type's
-- Thrust multiplier. Its own cooldown stops a client from poking back and forth for cheap hits.
local THRUST_MIN_SPEED = 9
local THRUST_MAX_SPEED = 30 -- thrust speed above this adds no more thrust damage
local THRUST_ALIGN = 0.75 -- share of the edge's speed that must be along the blade (cosine of the angle)
local THRUST_BASE = 12
local THRUST_COOLDOWN = 0.9
local BLADE_PUSH = 0.7 -- share of a hit's push that follows the blade's travel (the rest: away from the attacker)
local HIT_DRIVE, HIT_DRIVE_MAX = 0.45, 0.8 -- share of the blade's speed the struck part takes, and the most
-- Buried blade (Dec 17, J-Rose: "you could bury the sword into the Roblox character"): a hit of LODGE_DAMAGE or
-- more does not bounce off. The blade passes into the victim's body for LODGE_TIME (no collision between the
-- two), and the attacker's client holds the blade in the struck part for that time before it pulls free.
local LODGE_DAMAGE, LODGE_TIME = 25, 0.45 -- lesser hits stop on the body and bounce (solid limbs)
local KNOCKDOWN_DAMAGE = 30
local DISARM_TIME = 2
local SLOW_TIME = 4
local SLOW_WALKSPEED = 7
-- Balance (Dec 17, settled with J-Rose: 1a 2a 3a 4a). Every fighter has balance 1..0. A hit takes
-- damage * BALANCE_PER_DAMAGE off it (a leg hit LEG_BALANCE times that) and the whole body gets unsteadier as
-- it drops (muscle strength falls to UNSTEADY_STRENGTH at 0). It comes back at BALANCE_REGEN a second, starting
-- BALANCE_WAIT after the last hit. A fighter falls when balance runs out, on a hit of KNOCKDOWN_DAMAGE or more,
-- or on a hit of RISE_KNOCK_DAMAGE or more while getting up. Down: limp for DOWN_TIME, then RISE_TIME of
-- struggling up on weak muscles (both times LEG_SLOW_RISE per hurt-leg stage longer). A fighter on the ground
-- can still be hit. A hit that does not fell the fighter is a stumble: weak muscles for STUMBLE_TIME.
local BALANCE_PER_DAMAGE = 1 / 40
local LEG_BALANCE = 1.6
local BALANCE_WAIT, BALANCE_REGEN = 0.7, 0.35
local UNSTEADY_STRENGTH = 0.5
local DOWN_TIME, RISE_TIME = 1.0, 0.6
local LEG_SLOW_RISE = { [0] = 1, [1] = 1.4, [2] = 1.9, [3] = 2.4 }
local RISE_KNOCK_DAMAGE = 5
local RISE_WALKSPEED = 3
local STUMBLE_TIME, STUMBLE_STRENGTH = 0.35, 0.55
local FALL_BALANCE = 0.6 -- balance a fighter has again once back on his feet
local KNOCKBACK = 1.4 -- shove speed (studs/s) per point of damage (0.9 until Dec 17)
local PARRY_SHOVE = 10 -- shove speed for the defender when a hard swing is parried
local PARRY_HARD_SPEED = 55

-- Joint injuries (see injure). Every limb joint has its own health. A hit damages the joint nearest the part
-- it lands on (upper arm = shoulder, lower arm = elbow, hand = wrist; the same for hip, knee and ankle).
local JOINT_HP = 100
local JOINT_WEAR = 1.0 -- share of a hit's damage a joint takes (0.4 until Dec 17: limbs were almost never hurt)
local HURT_AT = 60 -- joint health at or below this: "hurt"
-- Stages: 0 healthy, 1 hurt, 2 broken, 3 severed (only Sharp weapons sever, see DAMAGE_TYPES.Sever).
local STAGE_MUSCLE = { [0] = 1, [1] = 0.45, [2] = 0.04, [3] = 0 } -- muscle multiplier
local STAGE_ARM = { [0] = 1, [1] = 0.75, [2] = 0.4, [3] = 0 } -- weapon arm: grip strength per stage
local STAGE_LEG = { [0] = 1, [1] = 0.75, [2] = 0.45, [3] = 0.25 } -- each leg: walk speed per stage
-- The joints below each joint: severing one takes these off with it (and the parts listed in SEVER_PARTS).
local BELOW: { [string]: { string } } = {
	Shoulder = { "Elbow", "Wrist" },
	Elbow = { "Wrist" },
	Wrist = {},
	Hip = { "Knee", "Ankle" },
	Knee = { "Ankle" },
	Ankle = {},
}
local SEVER_PARTS: { [string]: { string } } = {
	Shoulder = { "UpperArm", "LowerArm", "Hand", " Arm" },
	Elbow = { "LowerArm", "Hand" },
	Wrist = { "Hand" },
	Hip = { "UpperLeg", "LowerLeg", "Foot", " Leg" },
	Knee = { "LowerLeg", "Foot" },
	Ankle = { "Foot" },
}
-- Damage types. Joint = share of the hit (before the body-zone multiplier) that goes into the joint.
-- Knockback scales the shove. A single Blunt hit of Fracture or more (before zones) breaks the joint outright.
-- Sever: a hit of this much or more (before zones) on an already broken joint cuts the limb off there.
-- Thrust: damage multiplier for a thrust (a longsword stabs well; a mace only jabs; a spear or trident is made for it).
type DamageType = { Joint: number, Knockback: number, Fracture: number?, Sever: number?, Thrust: number }
local DAMAGE_TYPES: { [string]: DamageType } = {
	Sharp = { Joint = 0.9, Knockback = 0.7, Fracture = nil, Sever = 22, Thrust = 1.3 },
	Blunt = { Joint = 0.6, Knockback = 1.3, Fracture = 40, Sever = nil, Thrust = 0.7 },
	Pierce = { Joint = 0.5, Knockback = 0.6, Fracture = nil, Sever = nil, Thrust = 1.9 },
	Lash = { Joint = 0.2, Knockback = 0.3, Fracture = nil, Sever = nil, Thrust = 0.3 },
	Slap = { Joint = 0.2, Knockback = 2.2, Fracture = nil, Sever = nil, Thrust = 0.5 },
}
local LIMB_JOINTS = {
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

local MARBLE = Color3.fromRGB(236, 231, 220)
local RED = Color3.fromRGB(150, 30, 30)
local STRAW = Color3.fromRGB(214, 180, 100)
local WOOD = Color3.fromRGB(105, 70, 40)
local HIT_SOUND = "rbxasset://sounds/swordslash.wav"
local CLANG_SOUND = "rbxasset://sounds/collide.wav"

type Sample = { t: number, p: Vector3 }

type Fighter = {
	Player: Player?,
	Name: string,
	Character: Model,
	Root: BasePart,
	IsDummy: boolean,
	IsBot: boolean,
	Bot: Bot.Handle?,
	Side: number,
	Hp: number,
	Rig: Weapons.Rig?,
	Opponent: Fighter?,
	Overlap: OverlapParams?,
	Samples: { Sample },
	NextHit: number,
	NextThrust: number,
	StaggerUntil: number,
	KnockUntil: number,
	RiseUntil: number, -- after KnockUntil: struggling back up until this time
	Balance: number, -- 1 steady .. 0 falls
	BalanceHitAt: number, -- time of the last hit taken (balance comes back BALANCE_WAIT later)
	BalanceTick: number, -- time of the last balance update
	SlowUntil: number,
	WeaponBackAt: number,
	ShieldBackAt: number, -- > 0: the shield was knocked off the hand and comes back at this time
	ShieldHits: number, -- blows the shield has blocked (it breaks at SHIELD_HITS)
	JointHp: { [string]: number }, -- limb joint health (LIMB_JOINTS)
	JointStage: { [string]: number }, -- 0 healthy, 1 hurt, 2 broken
	KO: boolean,
	Released: boolean,
}

type Duel = {
	A: Fighter,
	B: Fighter,
	Center: Vector3, -- centre of the ring's top surface
	Def: Weapons.Def,
	Winner: Fighter?,
	Loser: Fighter?,
	Reason: string,
}

-- ===== Helpers =====
local function shuffle<T>(list: { T })
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function getHumanoid(character: Model?): Humanoid?
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Height of the sand at (x, z). Skips invisible parts; falls back to the guide's floor height.
local function sandTopAt(x: number, z: number, fallback: number): number
	local exclude: { Instance } = {}
	local arenas = workspace:FindFirstChild("Arenas")
	if arenas then
		table.insert(exclude, arenas)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	for _ = 1, 8 do
		params.FilterDescendantsInstances = exclude
		local result = workspace:Raycast(Vector3.new(x, fallback + 150, z), Vector3.new(0, -400, 0), params)
		if not result then
			return fallback
		end
		local inst = result.Instance
		if inst:IsA("BasePart") and inst.Transparency >= 0.95 then
			table.insert(exclude, inst)
		else
			return result.Position.Y
		end
	end
	return fallback
end

local function anchoredPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A low round platform with a red rim. Returns the centre of its top surface.
local function buildRing(parent: Instance, x: number, z: number, floorY: number): Vector3
	local y = sandTopAt(x, z, floorY)
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- cylinders lie along X: stand them up
	local rim = anchoredPart(
		parent,
		"RingRim",
		Vector3.new(RING_HEIGHT - 0.2, RING_RADIUS * 2 + 1.2, RING_RADIUS * 2 + 1.2),
		CFrame.new(x, y + (RING_HEIGHT - 0.2) / 2, z) * upright,
		RED
	)
	rim.Shape = Enum.PartType.Cylinder
	rim.Material = Enum.Material.Brick
	local top = anchoredPart(
		parent,
		"Ring",
		Vector3.new(RING_HEIGHT, RING_RADIUS * 2, RING_RADIUS * 2),
		CFrame.new(x, y + RING_HEIGHT / 2, z) * upright,
		MARBLE
	)
	top.Shape = Enum.PartType.Cylinder
	top.Material = Enum.Material.Marble
	return Vector3.new(x, y + RING_HEIGHT, z)
end

-- Training post for solo practice: anchored, in the PD_Body group so blades pass into it.
local function buildDummy(parent: Instance, pos: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "TrainingPost"
	local leg = anchoredPart(model, "Leg", Vector3.new(0.8, 3, 0.8), CFrame.new(pos + Vector3.new(0, 1.5, 0)), WOOD)
	local torso =
		anchoredPart(model, "Torso", Vector3.new(2, 2.2, 1.1), CFrame.new(pos + Vector3.new(0, 4.1, 0)), STRAW)
	local head =
		anchoredPart(model, "Head", Vector3.new(1.4, 1.4, 1.4), CFrame.new(pos + Vector3.new(0, 5.9, 0)), STRAW)
	head.Shape = Enum.PartType.Ball
	for _, p in ipairs({ leg, torso, head }) do
		p.Material = Enum.Material.Fabric
		p.CollisionGroup = "PD_Body"
	end
	leg.Material = Enum.Material.Wood
	model.PrimaryPart = torso
	model.Parent = parent
	return model
end

local function newFighter(player: Player?, name: string, character: Model, root: BasePart, side: number): Fighter
	local jointHp = {}
	for _, key in ipairs(LIMB_JOINTS) do
		jointHp[key] = JOINT_HP
	end
	return {
		Player = player,
		Name = name,
		Character = character,
		Root = root,
		IsDummy = player == nil,
		IsBot = false,
		Bot = nil,
		Side = side,
		Hp = MAX_HP,
		Rig = nil,
		Opponent = nil,
		Overlap = nil,
		Samples = {},
		NextHit = 0,
		NextThrust = 0,
		StaggerUntil = 0,
		KnockUntil = 0,
		RiseUntil = 0,
		Balance = 1,
		BalanceHitAt = 0,
		BalanceTick = 0,
		SlowUntil = 0,
		WeaponBackAt = 0,
		ShieldBackAt = 0,
		ShieldHits = 0,
		JointHp = jointHp,
		JointStage = {},
		KO = false,
		Released = false,
	}
end

local function playSound(at: Vector3, id: string, volume: number, parent: Instance)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = at
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.RollOffMaxDistance = 120
	s.Parent = p
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	burst.Color = ColorSequence.new(Color3.fromRGB(255, 230, 160))
	burst.Size = NumberSequence.new(0.6, 0)
	burst.Lifetime = NumberRange.new(0.2, 0.4)
	burst.Speed = NumberRange.new(8, 16)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Enabled = false
	burst.Parent = p
	p.Parent = parent
	s:Play()
	burst:Emit(10)
	Debris:AddItem(p, 2)
end

local PLAYER_ATTRIBUTES = {
	"PD_Active",
	"PD_HP",
	"PD_MaxHP",
	"PD_OppHP",
	"PD_OppName",
	"PD_OppId",
	"PD_Focus",
	"PD_Ring",
	"PD_RingRadius",
	"PD_Weapon",
	"PD_FightAt",
	"PD_Result",
	"PD_Disarmed",
	"PD_ShieldLeft",
	"PD_Score",
}

local function clearAttributes(player: Player)
	for _, a in ipairs(PLAYER_ATTRIBUTES) do
		player:SetAttribute(a, nil)
	end
	for _, key in ipairs(LIMB_JOINTS) do
		player:SetAttribute("PD_J_" .. key, nil)
		player:SetAttribute("PD_OJ_" .. key, nil)
	end
end

-- Gives every loose part of the character (and the weapon welded to it) to the player's client to simulate.
local function giveOwnership(f: Fighter)
	local player = f.Player
	if not player then
		return
	end
	for _, d in ipairs(f.Character:GetDescendants()) do
		if d:IsA("BasePart") and not d.Anchored then
			local ok = d:CanSetNetworkOwnership()
			if ok then
				TestBots.setNetworkOwner(d, player) -- a TestBots bot is not a real Player: its parts stay on the server
			end
		end
	end
end

-- Puts a fighter back to normal: weapon gone, joints back, HUD off. Safe to call more than once.
local function release(f: Fighter)
	if f.Released or f.IsDummy then
		return
	end
	if f.IsBot then
		f.Released = true
		local handle = f.Bot
		f.Bot = nil
		f.Rig = nil
		if handle then
			pcall(handle.stop)
		end
		return
	end
	f.Released = true
	if f.Player then
		f.Player:SetAttribute("PD_Active", false)
	end
	pcall(Weapons.Unequip, f.Character, f.Rig)
	f.Rig = nil
	pcall(Ragdoll.Teardown, f.Character) -- re-enables the joints, which also puts severed limbs back
	for _, d in ipairs(f.Character:GetChildren()) do
		if d:IsA("BasePart") and d:GetAttribute("PD_Severed") then
			d:SetAttribute("PD_Severed", nil)
		end
	end
	if f.Player then
		clearAttributes(f.Player)
	end
end

-- Is this fighter still able to fight (in the game, same character, not dead)?
local function present(f: Fighter): boolean
	if f.IsDummy then
		return f.Character.Parent ~= nil
	end
	if f.IsBot then
		local humanoid = getHumanoid(f.Character)
		return f.Character.Parent ~= nil and humanoid ~= nil and humanoid.Health > 0
	end
	local player = f.Player
	if not player or player.Parent == nil or player.Character ~= f.Character then
		return false
	end
	local humanoid = getHumanoid(f.Character)
	return humanoid ~= nil and humanoid.Health > 0
end

local function zoneOf(part: BasePart): string?
	if part:GetAttribute("PD_Guard") then
		return "Guard"
	end
	local n = part.Name
	if n == "Head" or n == "UpperTorso" or n == "LowerTorso" then
		return n
	elseif n == "Torso" then -- R6
		return "UpperTorso"
	end
	local side = if string.sub(n, 1, 4) == "Left" then "Left" elseif string.sub(n, 1, 5) == "Right" then "Right" else nil
	if not side then
		return nil -- root, accessories
	end
	local rest = string.sub(n, #side + 1)
	if ZONE_MULT[rest] then
		return n
	elseif rest == " Arm" then -- R6
		return side .. "UpperArm"
	elseif rest == " Leg" then
		return side .. "UpperLeg"
	end
	return nil
end

-- Distance from a point to the surface of a part's box (0 inside it).
local function distanceToPart(part: BasePart, p: Vector3): number
	local q = part.CFrame:PointToObjectSpace(p)
	local h = part.Size / 2
	local outside = Vector3.new(
		math.max(math.abs(q.X) - h.X, 0),
		math.max(math.abs(q.Y) - h.Y, 0),
		math.max(math.abs(q.Z) - h.Z, 0)
	)
	return outside.Magnitude
end

-- A short white flash on the body part a blow lands on, seen by everyone (no blood).
local function flashPart(part: BasePart)
	local h = Instance.new("Highlight")
	h.Name = "PD_HitFlash"
	h.Adornee = part
	h.FillColor = Color3.new(1, 1, 1)
	h.FillTransparency = 0.35
	h.OutlineTransparency = 1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = part
	Debris:AddItem(h, 0.15)
end

-- Damage multiplier of a zone ("LeftLowerArm" -> LowerArm).
local function zoneMult(zone: string): number
	local part = string.match(zone, "^Left(%u.*)$") or string.match(zone, "^Right(%u.*)$") or zone
	return ZONE_MULT[part] or 0
end

local function isLegZone(zone: string): boolean
	return string.find(zone, "Leg") ~= nil or string.find(zone, "Foot") ~= nil
end

-- The limb joint nearest a body part (R15 and R6), or nil for the head, torso and anything else.
local function jointOf(part: BasePart): string?
	local n = part.Name
	local side = if string.find(n, "Left") then "Left" elseif string.find(n, "Right") then "Right" else nil
	if not side then
		return nil
	elseif string.find(n, "UpperArm") or n == side .. " Arm" then
		return side .. "Shoulder"
	elseif string.find(n, "LowerArm") then
		return side .. "Elbow"
	elseif string.find(n, "Hand") then
		return side .. "Wrist"
	elseif string.find(n, "UpperLeg") or n == side .. " Leg" then
		return side .. "Hip"
	elseif string.find(n, "LowerLeg") then
		return side .. "Knee"
	elseif string.find(n, "Foot") then
		return side .. "Ankle"
	end
	return nil
end

local function jointLabel(key: string): string
	local side, joint = string.match(key, "^(%u%l+)(%u%l+)$")
	return if side and joint then side .. " " .. string.lower(joint) else key
end

-- Worst injury stage of a group of joints.
local function worstStage(f: Fighter, keys: { string }): number
	local worst = 0
	for _, k in ipairs(keys) do
		worst = math.max(worst, f.JointStage[k] or 0)
	end
	return worst
end

local function isWeaponArm(key: string): boolean
	return string.find(key, "^Right") ~= nil
		and (
			string.find(key, "Shoulder") ~= nil
			or string.find(key, "Elbow") ~= nil
			or string.find(key, "Wrist") ~= nil
		)
end

-- Cuts a limb off at a joint: the joint and every joint below it become severed (stage 3), the limb parts are
-- marked PD_Severed (hits on them no longer count), and a severed weapon arm drops the weapon for the duel.
local function sever(victim: Fighter, key: string)
	local side, joint = string.match(key, "^(%u%l+)(%u%l+)$")
	if not side or not joint then
		return
	end
	Ragdoll.Sever(victim.Character, key)
	victim.JointStage[key] = 3
	victim.JointHp[key] = 0
	for _, below in ipairs(BELOW[joint] or {}) do
		victim.JointStage[side .. below] = 3
		victim.JointHp[side .. below] = 0
	end
	for _, d in ipairs(victim.Character:GetChildren()) do
		if d:IsA("BasePart") and string.find(d.Name, side, 1, true) then
			for _, suffix in ipairs(SEVER_PARTS[joint] or {}) do
				if string.sub(d.Name, -#suffix) == suffix then
					d:SetAttribute("PD_Severed", true)
				end
			end
		end
	end
	local rig = victim.Rig
	if rig and side == "Left" and (joint == "Shoulder" or joint == "Elbow" or joint == "Wrist") then
		Weapons.ReleaseOffHand(rig) -- the cut arm no longer holds the hilt
		if rig.Shield then
			Weapons.DropShield(rig) -- nor the shield, for the rest of the duel
			victim.ShieldBackAt = math.huge
		end
	end
	if rig and isWeaponArm(key) then
		Weapons.Drop(rig)
		victim.WeaponBackAt = math.huge -- never regripped this duel
	end
end

-- Damages one joint. Returns a message ("Left knee broken!") when the joint gets worse, else nil.
-- kind decides fractures (Blunt) and severing (Sharp hits on a joint that is already broken).
local function injure(victim: Fighter, key: string, base: number, kind: DamageType): string?
	local old = victim.JointStage[key] or 0
	if old >= 3 then
		return nil
	end
	if old == 2 and kind.Sever and base >= kind.Sever then
		sever(victim, key)
		local _, joint = string.match(key, "^(%u%l+)(%u%l+)$")
		local limb = if joint == "Wrist" then "hand" elseif joint == "Ankle" then "foot" else nil
		if limb then
			return string.gsub(jointLabel(key), "%l+$", limb) .. " severed!"
		end
		local part = if joint == "Shoulder" or joint == "Elbow" then "arm" else "leg"
		return (string.match(key, "^%u%l+") or "") .. " " .. part .. " severed!"
	end
	local hp = math.max(0, (victim.JointHp[key] or JOINT_HP) - base * kind.Joint * JOINT_WEAR)
	if kind.Fracture and base >= kind.Fracture then
		hp = 0
	end
	victim.JointHp[key] = hp
	local stage = if hp <= 0 then 2 elseif hp <= HURT_AT then 1 else 0
	if stage <= old then
		return nil
	end
	victim.JointStage[key] = stage
	Ragdoll.SetJointMult(victim.Character, key, STAGE_MUSCLE[stage])
	local rig = victim.Rig
	if rig and isWeaponArm(key) then
		local arm = worstStage(victim, { "RightShoulder", "RightElbow", "RightWrist" })
		Weapons.SetArmStrength(rig, STAGE_ARM[arm])
	end
	return jointLabel(key) .. (if stage == 2 then " broken!" else " hurt")
end

-- ===== One duel =====
local function finishDuel(duel: Duel, winner: Fighter, reason: string)
	if duel.Winner then
		return
	end
	duel.Winner = winner
	duel.Loser = (winner == duel.A) and duel.B or duel.A
	duel.Reason = reason
	if winner.Player then
		winner.Player:SetAttribute("PD_Result", "Victory! (" .. reason .. ")")
	end
	local loser = duel.Loser :: Fighter
	if loser.Player then
		loser.Player:SetAttribute("PD_Result", "Defeated (" .. reason .. ")")
	end
end

local function edgePoint(rig: Weapons.Rig): Vector3
	local e = rig.Edge
	if e.Shape == Enum.PartType.Ball then
		return e.Position
	end
	return (e.CFrame * CFrame.new(0, e.Size.Y * 0.25, 0)).Position -- towards the tip
end

-- The edge's speed (capped at MAX_SPEED) and its average velocity over the last SPEED_WINDOW.
local function edgeSpeed(f: Fighter, rig: Weapons.Rig, now: number): (number, Vector3)
	local p = edgePoint(rig)
	table.insert(f.Samples, { t = now, p = p })
	while #f.Samples > 2 and now - f.Samples[2].t >= SPEED_WINDOW do
		table.remove(f.Samples, 1)
	end
	local first = f.Samples[1]
	local dt = now - first.t
	if dt < 1 / 90 then
		return 0, Vector3.zero
	end
	local velocity = (p - first.p) / dt
	return math.min(velocity.Magnitude, MAX_SPEED), velocity
end

-- True when the edge is moving tip first along the blade fast enough to count as a thrust.
local function isThrust(rig: Weapons.Rig, speed: number, velocity: Vector3): boolean
	if speed < THRUST_MIN_SPEED or velocity.Magnitude < 1e-3 then
		return false
	end
	local axis = edgePoint(rig) - rig.Grip.WorldPosition
	if axis.Magnitude < 0.1 then
		return false
	end
	return velocity.Unit:Dot(axis.Unit) >= THRUST_ALIGN
end

-- hitPart, hitVelocity: the struck body part and the extra velocity the blade drives into it.
local function shove(f: Fighter, velocity: Vector3, remote: RemoteEvent, hitPart: string?, hitVelocity: Vector3?)
	if f.Player then
		TestBots.fireClient(remote, f.Player, "Shove", velocity, hitPart, hitVelocity)
	elseif f.IsBot then
		-- the server owns the bot's body: push it here (each ragdoll limb is its own assembly)
		DuelPose.Shove(f.Character, velocity, hitPart, hitVelocity)
	end
end

local function applyHit(
	duel: Duel,
	attacker: Fighter,
	victim: Fighter,
	zone: string,
	part: BasePart,
	speed: number,
	thrust: boolean,
	at: Vector3,
	now: number,
	remote: RemoteEvent,
	fx: Instance,
	velocity: Vector3
)
	local rig = attacker.Rig :: Weapons.Rig
	local kind = DAMAGE_TYPES[rig.Def.DamageType] or DAMAGE_TYPES.Sharp
	-- Faster swings hit disproportionately harder (Dec 17): +1% damage per stud/s above MIN_SPEED.
	local over = math.max(0, speed - MIN_SPEED)
	local raw = over * DAMAGE_PER_SPEED * (1 + over / 100) * rig.Def.Weight
	if thrust then
		-- A thrust never does less than the same speed as a swing would.
		local push = math.min(speed, THRUST_MAX_SPEED) - THRUST_MIN_SPEED
		raw = math.max(raw, (THRUST_BASE + push * DAMAGE_PER_SPEED) * rig.Def.Weight * kind.Thrust)
	end
	local base = math.min(raw, MAX_HIT) -- before body zones
	local damage = math.floor(math.min(raw * zoneMult(zone), MAX_HIT) + 0.5)
	if damage < 1 then
		return
	end
	attacker.NextHit = now + HIT_COOLDOWN
	if thrust then
		attacker.NextThrust = now + THRUST_COOLDOWN
	end
	victim.Hp = math.max(0, victim.Hp - damage)
	if damage >= LODGE_DAMAGE and not victim.IsDummy then
		for _, d in ipairs(victim.Character:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				for _, blade in ipairs({ rig.Edge, rig.Handle }) do
					local through = Instance.new("NoCollisionConstraint")
					through.Name = "PD_Lodge"
					through.Part0 = blade
					through.Part1 = d
					through.Parent = blade
					Debris:AddItem(through, LODGE_TIME)
				end
			end
		end
	end
	playSound(at, HIT_SOUND, 0.6 + damage / 60, fx)
	flashPart(part)

	local away = victim.Root.Position - attacker.Root.Position
	away = Vector3.new(away.X, 0, away.Z)
	away = away.Magnitude > 0.1 and away.Unit or Vector3.new(0, 0, 1)
	-- The blow carries the blade's own direction (Dec 17, J-Rose: "the weight of the strike"): the body is
	-- pushed mostly the way the blade was travelling, and the struck part is driven along with the blade
	-- (a share of its speed, growing with the weapon's weight), so a cut to the arm throws the arm, a blow to
	-- the head snaps the head. No upward pop: fighters stay on their feet and rock (DuelPose.Shove).
	local flatVel = Vector3.new(velocity.X, 0, velocity.Z)
	local dir = away
	if flatVel.Magnitude > 1 then
		local blend = flatVel.Unit * BLADE_PUSH + away * (1 - BLADE_PUSH)
		dir = if blend.Magnitude > 0.05 then blend.Unit else away
	end
	local drive = velocity * math.min(HIT_DRIVE_MAX, HIT_DRIVE * rig.Def.Weight)
	shove(victim, dir * damage * KNOCKBACK * kind.Knockback, remote, part.Name, drive)

	-- Joint injury (players and bots; the training post has no joints)
	local brokeWeaponArm = false
	local key = if victim.IsDummy then nil else jointOf(part)
	if key then
		local message = injure(victim, key, base, kind)
		if message then
			brokeWeaponArm = isWeaponArm(key) and victim.JointStage[key] == 2
			for _, f in ipairs({ attacker, victim }) do
				if f.Player then
					TestBots.fireClient(remote, f.Player, "Injury", part.Position, message, f == victim)
				end
			end
		end
	end

	local vrig = victim.Rig
	-- Disarm: only when this hit broke a joint of the weapon arm. (Until 2026-12-14 any weapon-arm hit of
	-- DISARM_DAMAGE or more did it; with both hands on the hilt in front of the body that was most hits.)
	-- A hard hand hit (Dec 16) knocks the weapon (right hand) or the shield (left hand) out of it.
	local handHit = damage >= HAND_DROP_DAMAGE
	if vrig and victim.WeaponBackAt == 0 and (brokeWeaponArm or (handHit and zone == "RightHand")) then
		Weapons.Drop(vrig)
		victim.WeaponBackAt = now + DISARM_TIME
	elseif vrig and vrig.Shield and victim.ShieldBackAt == 0 and handHit and zone == "LeftHand" then
		Weapons.DropShield(vrig)
		victim.ShieldBackAt = now + SHIELD_BACK_TIME
	elseif isLegZone(zone) then
		victim.SlowUntil = now + SLOW_TIME
	end
	-- Balance: stumble or fall
	victim.Balance -= damage * BALANCE_PER_DAMAGE * (if isLegZone(zone) then LEG_BALANCE else 1)
	victim.BalanceHitAt = now
	local down = now < victim.KnockUntil
	local rising = not down and now < victim.RiseUntil
	if down then
		victim.Balance = math.max(victim.Balance, 0) -- already on the ground: hit, but not kept down longer
	elseif damage >= KNOCKDOWN_DAMAGE or victim.Balance <= 0 or (rising and damage >= RISE_KNOCK_DAMAGE) then
		local legs = math.max(
			worstStage(victim, { "LeftHip", "LeftKnee", "LeftAnkle" }),
			worstStage(victim, { "RightHip", "RightKnee", "RightAnkle" })
		)
		local slow = LEG_SLOW_RISE[legs] or 1
		victim.KnockUntil = now + DOWN_TIME * slow
		victim.RiseUntil = victim.KnockUntil + RISE_TIME * slow
		victim.Balance = FALL_BALANCE
	else
		victim.StaggerUntil = now + STUMBLE_TIME
	end

	for _, f in ipairs({ attacker, victim }) do
		if f.Player then
			TestBots.fireClient(remote, f.Player, "Hit", at, damage, zone, f == victim, thrust, part)
		end
	end

	if victim.Hp <= 0 then
		victim.KO = true
		finishDuel(duel, attacker, "knockout")
	end
end

local function checkHits(duel: Duel, attacker: Fighter, now: number, remote: RemoteEvent, fx: Instance)
	local victim = attacker.Opponent
	local rig = attacker.Rig
	if not victim or not rig or attacker.IsDummy then
		return
	end
	local speed, velocity = edgeSpeed(attacker, rig, now)
	if now < attacker.NextHit or attacker.KO or now < attacker.RiseUntil or attacker.WeaponBackAt > 0 then
		return
	end
	-- No thrusts with gladius and shield (Dec 16: the Thrust move was removed; only the four slashes).
	local thrust = not rig.Def.Shield and now >= attacker.NextThrust and isThrust(rig, speed, velocity)
	if speed < MIN_SPEED and not thrust then
		return
	end
	if (rig.Edge.Position - attacker.Root.Position).Magnitude > rig.Def.Reach + REACH_MARGIN then
		return -- the edge is further away than the weapon can reach: ignore it
	end
	local overlap = attacker.Overlap
	if not overlap then
		overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Include
		overlap.FilterDescendantsInstances = { victim.Character }
		attacker.Overlap = overlap
	end
	-- The edge collides with the opponent, so it rarely gets inside them: the probe is a little bigger.
	local touched = workspace:GetPartsInPart(rig.Probe, overlap)
	if #touched == 0 then
		return
	end
	-- The part nearest the edge's striking point is what was hit (Dec 17). Until then the zone with the highest
	-- damage won, so a blow that brushed the torso never counted on the arm or leg it really struck, and a touch
	-- on the weapon or shield anywhere blocked it.
	local strike = edgePoint(rig)
	local best: string? = nil
	local bestPart: BasePart? = nil
	local bestDist = math.huge
	for _, found in ipairs(touched) do
		-- a limb's solid shell (Ragdoll: "PD_Col") counts as the limb itself
		local limb = if found.Name == "PD_Col" then found.Parent else found
		local part = if limb and limb:IsA("BasePart") then limb else found
		local zone = if part:GetAttribute("PD_Severed") then nil else zoneOf(part)
		if zone then
			local dist = distanceToPart(part, strike)
			if dist < bestDist then
				bestDist = dist
				best = if zone == "Guard" and part:GetAttribute("PD_Shield") then "Shield" else zone
				bestPart = part
			end
		end
	end
	if not best then
		return
	end
	local at = edgePoint(rig)
	if best == "Shield" then
		-- Blocked by the shield (Dec 16): no damage, a small push back. It breaks after SHIELD_HITS blocks.
		attacker.NextHit = now + HIT_COOLDOWN
		playSound(at, CLANG_SOUND, 0.9, fx)
		local away = victim.Root.Position - attacker.Root.Position
		away = Vector3.new(away.X, 0, away.Z)
		if away.Magnitude > 0.1 then
			shove(victim, away.Unit * SHIELD_PUSH, remote)
		end
		victim.ShieldHits += 1
		local vrig = victim.Rig
		local broke = victim.ShieldHits >= SHIELD_HITS and vrig ~= nil and vrig.Shield ~= nil
		if broke and vrig then
			Weapons.BreakShield(vrig)
		end
		for _, f in ipairs({ attacker, victim }) do
			if f.Player and broke then
				TestBots.fireClient(remote, f.Player, "Injury", at, "Shield broken!", f == victim)
			end
		end
		if victim.Player then
			victim.Player:SetAttribute("PD_ShieldLeft", if broke then 0 else SHIELD_HITS - victim.ShieldHits)
		end
		return
	elseif best == "Guard" then
		attacker.NextHit = now + HIT_COOLDOWN
		playSound(at, CLANG_SOUND, 0.8, fx)
		if speed >= PARRY_HARD_SPEED then
			local away = victim.Root.Position - attacker.Root.Position
			away = Vector3.new(away.X, 0, away.Z)
			if away.Magnitude > 0.1 then
				shove(victim, away.Unit * PARRY_SHOVE, remote)
			end
		end
		for _, f in ipairs({ attacker, victim }) do
			if f.Player then
				TestBots.fireClient(remote, f.Player, "Parry", at)
			end
		end
		return
	end
	if bestPart then
		applyHit(duel, attacker, victim, best, bestPart, speed, thrust, at, now, remote, fx, velocity)
	end
end

-- Muscle strength, limp, walk speed, regrip after a disarm, and the HUD numbers.
local function updateFighter(f: Fighter, now: number, fighting: boolean)
	if f.IsDummy or f.Released then
		return
	end
	local character = f.Character
	local strength, limp = 1, false
	if f.KO then
		strength, limp = 0.05, true
	elseif now < f.KnockUntil then
		strength, limp = 0.08, true
	elseif now < f.RiseUntil then
		-- struggling up: the muscles come back from weak to nearly full over the rise
		local left = (f.RiseUntil - now) / math.max(0.05, f.RiseUntil - f.KnockUntil)
		strength = 0.9 - 0.65 * math.clamp(left, 0, 1)
	else
		-- on his feet: balance comes back, and the lower it is the unsteadier the whole body
		if now - f.BalanceHitAt > BALANCE_WAIT and f.BalanceTick > 0 then
			f.Balance = math.min(1, f.Balance + BALANCE_REGEN * math.min(0.2, now - f.BalanceTick))
		end
		strength = UNSTEADY_STRENGTH + (1 - UNSTEADY_STRENGTH) * math.clamp(f.Balance, 0, 1)
		if now < f.StaggerUntil then
			strength = math.min(strength, STUMBLE_STRENGTH)
		end
	end
	f.BalanceTick = now
	-- (steps of 0.05, so the muscles are not rewritten every frame)
	Ragdoll.SetStrength(character, math.floor(strength * 20 + 0.5) / 20)
	Ragdoll.SetLimp(character, limp)

	local speed = Ragdoll.DUEL_WALKSPEED
	if not fighting or now < f.KnockUntil then
		speed = 0
	elseif now < f.RiseUntil then
		speed = RISE_WALKSPEED
	elseif now < f.SlowUntil then
		speed = SLOW_WALKSPEED
	end
	if fighting then
		-- Hurt or broken legs: each leg scales the walk speed.
		local left = worstStage(f, { "LeftHip", "LeftKnee", "LeftAnkle" })
		local right = worstStage(f, { "RightHip", "RightKnee", "RightAnkle" })
		speed = math.floor(speed * STAGE_LEG[left] * STAGE_LEG[right] * 10 + 0.5) / 10
	end
	local humanoid = getHumanoid(character)
	if humanoid and humanoid.WalkSpeed ~= speed then
		Ragdoll.SetWalkSpeed(character, speed)
	end

	local rig = f.Rig
	if rig and f.WeaponBackAt > 0 and now >= f.WeaponBackAt then
		f.WeaponBackAt = 0
		Weapons.Regrip(rig)
	end
	if rig and f.ShieldBackAt > 0 and now >= f.ShieldBackAt then
		f.ShieldBackAt = 0
		if (f.JointStage.LeftWrist or 0) < 3 then
			Weapons.RegripShield(rig)
		end
	end

	local player = f.Player
	if player then
		player:SetAttribute("PD_HP", f.Hp)
		local opp = f.Opponent
		player:SetAttribute("PD_OppHP", opp and opp.Hp or 0)
		if opp and opp.Player == nil then -- training post or bot: the client looks at PD_Focus
			local head = opp.Character:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				player:SetAttribute("PD_Focus", head.Position)
			end
		end
		local disarmed = ""
		if f.WeaponBackAt > 0 then
			disarmed = "Weapon knocked away!"
		end
		if player:GetAttribute("PD_Disarmed") ~= disarmed then
			player:SetAttribute("PD_Disarmed", disarmed)
		end
		-- Body diagram (client HUD): joint health 0..100 for you (PD_J_) and your opponent (PD_OJ_); -1 = severed.
		for _, key in ipairs(LIMB_JOINTS) do
			local mine = if (f.JointStage[key] or 0) >= 3 then -1 else math.floor(f.JointHp[key] or JOINT_HP)
			if player:GetAttribute("PD_J_" .. key) ~= mine then
				player:SetAttribute("PD_J_" .. key, mine)
			end
			local theirs = JOINT_HP
			if opp and not opp.IsDummy then
				theirs = if (opp.JointStage[key] or 0) >= 3 then -1 else math.floor(opp.JointHp[key] or JOINT_HP)
			end
			if player:GetAttribute("PD_OJ_" .. key) ~= theirs then
				player:SetAttribute("PD_OJ_" .. key, theirs)
			end
		end
	end
end

local function stepDuel(duel: Duel, now: number, fighting: boolean, remote: RemoteEvent, fx: Instance)
	if duel.Winner then
		updateFighter(duel.A, now, false)
		updateFighter(duel.B, now, false)
		return
	end
	-- Someone left, died or reset
	local aIn, bIn = present(duel.A), present(duel.B)
	if not aIn or not bIn then
		finishDuel(duel, aIn and duel.A or duel.B, "opponent left")
		return
	end
	-- Ring-out (only once the fight has started: fighters are still being moved in during the countdown)
	for _, f in ipairs({ duel.A, duel.B }) do
		if fighting and not f.IsDummy then
			local offset = f.Root.Position - duel.Center
			local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if flat > RING_RADIUS + RING_OUT_MARGIN or offset.Y < -10 then
				finishDuel(duel, (f == duel.A) and duel.B or duel.A, "ring-out")
				return
			end
		end
	end
	if fighting then
		checkHits(duel, duel.A, now, remote, fx)
		if not duel.Winner then
			checkHits(duel, duel.B, now, remote, fx)
		end
	end
	updateFighter(duel.A, now, fighting)
	updateFighter(duel.B, now, fighting)
end

-- At the time limit: more health wins, then nearer the ring centre. A training post is never beaten on time.
local function resolveOnTime(duel: Duel)
	if duel.Winner then
		return
	end
	local a, b = duel.A, duel.B
	if a.IsDummy or b.IsDummy then
		finishDuel(duel, a.IsDummy and a or b, "time")
		return
	end
	if a.Hp ~= b.Hp then
		finishDuel(duel, a.Hp > b.Hp and a or b, "more health at the time limit")
		return
	end
	local da = (a.Root.Position - duel.Center).Magnitude
	local db = (b.Root.Position - duel.Center).Magnitude
	finishDuel(duel, da <= db and a or b, "held the centre at the time limit")
end

-- Puts both fighters in the ring and arms them. Returns false if a fighter couldn't be set up.
local function setupDuel(ctx: any, duel: Duel, fightAt: number): boolean
	local ok = true
	local axis = Vector3.new(duel.Center.X, 0, duel.Center.Z)
	axis = axis.Magnitude > 1 and axis.Unit:Cross(Vector3.yAxis) or Vector3.xAxis -- across the ring, tangent to the arena
	for i, f in ipairs({ duel.A, duel.B }) do
		local sign = (i == 1) and -1 or 1
		if f.IsDummy then
			continue
		end
		if f.IsBot then
			local pos = duel.Center + axis * (START_GAP * sign) + Vector3.new(0, 3.5, 0)
			f.Character:PivotTo(CFrame.lookAt(pos, Vector3.new(duel.Center.X, pos.Y, duel.Center.Z)))
			continue
		end
		local player = f.Player :: Player
		local pos = duel.Center + axis * (START_GAP * sign) + Vector3.new(0, 3.5, 0)
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(duel.Center.X, pos.Y, duel.Center.Z)))
	end
	task.wait(0.3)
	for _, f in ipairs({ duel.A, duel.B }) do
		if f.IsDummy then
			continue
		end
		if f.IsBot then
			local handle = f.Bot
			if not handle or not present(f) or not Ragdoll.Setup(f.Character) then
				ok = false
				continue
			end
			f.Rig = Weapons.Equip(f.Character, duel.Def)
			local me = f
			local opp = f.Opponent :: Fighter
			handle.start({
				ringCenter = duel.Center,
				ringRadius = RING_RADIUS,
				opponentRoot = function()
					return if present(opp) then opp.Root else nil
				end,
				opponentEdge = function()
					local rig = opp.Rig
					return if rig and opp.WeaponBackAt == 0 then rig.Edge else nil
				end,
				canFight = function()
					return duel.Winner == nil and workspace:GetServerTimeNow() >= fightAt and not me.KO
				end,
				stunned = function()
					local now = workspace:GetServerTimeNow()
					return me.KO or now < me.KnockUntil or now < me.StaggerUntil
				end,
				disarmed = function()
					return me.WeaponBackAt > 0
				end,
			})
			continue
		end
		local player = f.Player :: Player
		if not present(f) or not Ragdoll.Setup(f.Character) then
			ok = false
			continue
		end
		f.Rig = Weapons.Equip(f.Character, duel.Def)
		giveOwnership(f)
		local opp = f.Opponent :: Fighter
		player:SetAttribute("PD_MaxHP", MAX_HP)
		player:SetAttribute("PD_HP", f.Hp)
		player:SetAttribute("PD_OppHP", opp.Hp)
		player:SetAttribute("PD_OppName", opp.Name)
		player:SetAttribute("PD_OppId", opp.Player and opp.Player.UserId or 0)
		local head = opp.Character:FindFirstChild("Head")
		player:SetAttribute("PD_Focus", (head and head:IsA("BasePart")) and head.Position or opp.Root.Position)
		player:SetAttribute("PD_Ring", duel.Center)
		player:SetAttribute("PD_RingRadius", RING_RADIUS)
		player:SetAttribute("PD_Weapon", duel.Def.Name)
		player:SetAttribute("PD_FightAt", fightAt)
		player:SetAttribute("PD_Result", "")
		player:SetAttribute("PD_Disarmed", "")
		player:SetAttribute("PD_Active", true)
	end
	return ok
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- One place in the bracket: a player, or a bot (Player = nil). A bot gets a new body every round.
type Entrant = { Player: Player?, Name: string, Tunic: Color3? }

-- Runs one round of the bracket. Returns the entrants who go through (winners and the bye).
local function runRound(
	ctx: any,
	parent: Instance,
	remote: RemoteEvent,
	fighters: { Entrant },
	roundNo: number,
	totalRounds: number,
	allFighters: { Fighter },
	practice: boolean
): { Entrant }
	local folder = Instance.new("Folder")
	folder.Name = "Round" .. roundNo
	folder.Parent = parent

	shuffle(fighters)
	local solo = #fighters == 1
	local bye: Entrant? = nil
	if not solo and #fighters % 2 == 1 then
		-- The bye goes to a bot if there is one, so no player sits a round out.
		local pick = #fighters
		for index, e in ipairs(fighters) do
			if not e.Player then
				pick = index
				break
			end
		end
		bye = table.remove(fighters, pick)
	end
	local duelCount = solo and 1 or #fighters // 2

	-- Rings, and who fights in each. A lone player (bots off) fights the training post.
	local centers: { Vector3 } = {}
	local pairsOf: { { Entrant } } = {}
	for i = 1, duelCount do
		local x, z = 0, 0
		if duelCount > 1 then
			local angle = (i - 1) * 2 * math.pi / duelCount
			x, z = math.cos(angle) * RING_SPREAD, math.sin(angle) * RING_SPREAD
		end
		centers[i] = buildRing(folder, x, z, ctx.FloorY)
		pairsOf[i] = { fighters[i * 2 - 1], fighters[i * 2] }
	end

	-- Bot bodies: Roblox builds each one in its own time, so all are asked for at once.
	local handles: { [Entrant]: Bot.Handle } = {}
	local pending = 0
	for i = 1, duelCount do
		for side, e in ipairs(pairsOf[i]) do
			if not e.Player then
				pending += 1
				task.spawn(function()
					local sign = if side == 1 then -1 else 1
					local at = centers[i] + Vector3.xAxis * (START_GAP * sign) + Vector3.new(0, 3.5, 0)
					local okSpawn, handle = pcall(Bot.spawn, folder, CFrame.new(at), e.Name, e.Tunic)
					if okSpawn and handle then
						handles[e] = handle
					end
					pending -= 1
				end)
			end
		end
	end
	local giveUp = os.clock() + 15
	while pending > 0 and os.clock() < giveUp do
		task.wait(0.1)
	end

	local function fighterFor(e: Entrant?, side: number): Fighter?
		if not e then
			return nil
		end
		local player = e.Player
		if player then
			local root = ctx.GetRoot(player)
			if root and player.Character then
				return newFighter(player, e.Name, player.Character, root, side)
			end
			return nil
		end
		local handle = handles[e]
		if not handle then
			return nil
		end
		local f = newFighter(nil, e.Name, handle.model, handle.root, side)
		f.IsDummy = false
		f.IsBot = true
		f.Bot = handle
		return f
	end

	-- Each pairing fights a series of bouts (J-Rose, Dec 17: "3 rounds for each pairing"): first to BOUT_WINS
	-- wins the pairing. Every bout starts fresh: full health, no injuries, new weapons (a bot gets a new body).
	-- A lone player against the training post fights one bout.
	type Series = {
		EA: Entrant,
		EB: Entrant?,
		Center: Vector3,
		Def: Weapons.Def,
		WinsA: number,
		WinsB: number,
		Duel: Duel?, -- the current bout
		Winner: Entrant?,
		Loser: Entrant?,
		Card: Configuration?,
		Done: boolean, -- the series is decided (or could not go on)
	}
	local series: { Series } = {}
	local forced = game:GetService("ServerStorage"):GetAttribute("DuelsWeapon")
	for i = 1, duelCount do
		local def = Weapons.Pool[math.random(1, #Weapons.Pool)]
		-- ServerStorage attribute DuelsWeapon (a weapon Id, e.g. "Flail") gives every duel that weapon: for testing.
		for _, list in ipairs({ Weapons.Pool, Weapons.Hidden, Weapons.Shelved }) do
			for _, d in ipairs(list) do
				if d.Id == forced then
					def = d
				end
			end
		end
		table.insert(series, {
			EA = pairsOf[i][1],
			EB = pairsOf[i][2],
			Center = centers[i],
			Def = def,
			WinsA = 0,
			WinsB = 0,
			Duel = nil,
			Winner = nil,
			Loser = nil,
			Card = nil,
			Done = false,
		})
	end

	-- New bot bodies for the next bout (the old ones were removed when the bout ended).
	local function respawnBots(list: { Series })
		local waiting = 0
		for _, sr in ipairs(list) do
			for side, e in ipairs({ sr.EA, sr.EB }) do
				if e and not e.Player then
					waiting += 1
					task.spawn(function()
						local sign = if side == 1 then -1 else 1
						local at = sr.Center + Vector3.xAxis * (START_GAP * sign) + Vector3.new(0, 3.5, 0)
						local okSpawn, handle = pcall(Bot.spawn, folder, CFrame.new(at), e.Name, e.Tunic)
						handles[e] = if okSpawn and handle then handle else nil
						waiting -= 1
					end)
				end
			end
		end
		local stopAt = os.clock() + 15
		while waiting > 0 and os.clock() < stopAt do
			task.wait(0.1)
		end
	end

	-- The fighters for one bout of a series. Returns nil, and ends the series, if one side is missing.
	local function newBout(sr: Series): Duel?
		local a = fighterFor(sr.EA, 1)
		local b = fighterFor(sr.EB, 2)
		if solo and a then
			local dummy = buildDummy(folder, sr.Center + Vector3.xAxis * START_GAP)
			b = newFighter(nil, "Training post", dummy, dummy.PrimaryPart :: BasePart, 2)
		end
		if a and b then
			a.Opponent = b
			b.Opponent = a
			table.insert(allFighters, a)
			table.insert(allFighters, b)
			return { A = a, B = b, Center = sr.Center, Def = sr.Def, Winner = nil, Loser = nil, Reason = "" }
		end
		-- One side could not be set up: the other goes through (or the earlier bouts decide).
		for _, f in ipairs({ a, b }) do
			if f and f.Bot then
				f.Bot.stop()
			end
		end
		-- The side still here goes through, unless the other side is ahead on bouts already.
		sr.Done = true
		if sr.WinsA ~= sr.WinsB then
			sr.Winner = if sr.WinsA > sr.WinsB then sr.EA else sr.EB
			sr.Loser = if sr.WinsA > sr.WinsB then sr.EB else sr.EA
		else
			sr.Winner = if a then sr.EA elseif b then sr.EB else nil
		end
		return nil
	end

	local byePlayer = bye and bye.Player
	if bye and byePlayer then
		local y = sandTopAt(BYE_SPOT.X, BYE_SPOT.Z, ctx.FloorY)
		ctx.Teleport(byePlayer, CFrame.new(BYE_SPOT.X, y + 3.5, BYE_SPOT.Z))
		ctx.SetStatus(bye.Name .. " gets a bye this round!")
	end

	local fx = Instance.new("Folder")
	fx.Name = "Effects"
	fx.Parent = folder
	local label = if solo
		then "Practice: knock out the training post!"
		elseif practice then "Practice: beat the bot gladiator!"
		else string.format("Stage %d of %d", roundNo, totalRounds)
	local bouts = if solo then 1 else BOUTS

	for bout = 1, bouts do
		local active: { Series } = {}
		for _, sr in ipairs(series) do
			if not sr.Done then
				table.insert(active, sr)
			end
		end
		if #active == 0 then
			break
		end
		if bout > 1 then
			respawnBots(active)
		end
		local duels: { Duel } = {}
		for _, sr in ipairs(active) do
			sr.Duel = newBout(sr)
			if sr.Duel then
				table.insert(duels, sr.Duel)
			end
		end
		if #duels == 0 then
			break
		end

		-- For spectators (eliminated players, see the client): who is fighting where.
		for _, sr in ipairs(active) do
			if sr.Card then
				sr.Card:Destroy()
				sr.Card = nil
			end
			local duel = sr.Duel
			if duel then
				local card = Instance.new("Configuration")
				card.Name = "PD_Duel"
				card:SetAttribute("NameA", duel.A.Name)
				card:SetAttribute("NameB", duel.B.Name)
				card:SetAttribute("Done", false)
				for key, f in pairs({ RootA = duel.A, RootB = duel.B }) do
					local ref = Instance.new("ObjectValue")
					ref.Name = key
					ref.Value = f.Root
					ref.Parent = card
				end
				card.Parent = folder
				sr.Card = card
			end
		end

		local fightAt = workspace:GetServerTimeNow() + 0.3 + COUNTDOWN
		for _, sr in ipairs(active) do
			local duel = sr.Duel
			if duel then
				task.spawn(function()
					if not setupDuel(ctx, duel, fightAt) then
						warn("Gladiator Duels: a fighter could not be set up (no character / humanoid)")
					end
					-- The series score on the HUD ("Round 2 of 3: 1 - 0").
					for _, f in ipairs({ duel.A, duel.B }) do
						if f.Player then
							local mine = if f == duel.A then sr.WinsA else sr.WinsB
							local theirs = if f == duel.A then sr.WinsB else sr.WinsA
							f.Player:SetAttribute(
								"PD_Score",
								if bouts > 1
									then string.format("Round %d of %d   You %d - %d", bout, bouts, mine, theirs)
									else ""
							)
						end
					end
				end)
			end
		end
		task.wait(0.4)

		local limit = if solo then SOLO_TIME elseif practice then PRACTICE_BOUT_TIME else ROUND_TIME
		local endAt = fightAt + limit
		local warned = false
		local conn = RunService.Heartbeat:Connect(function()
			local now = workspace:GetServerTimeNow()
			local fighting = now >= fightAt
			for _, duel in ipairs(duels) do
				local ok, err = pcall(stepDuel, duel, now, fighting, remote, fx)
				if not ok and not warned then
					warned = true
					warn("Gladiator Duels step error: " .. tostring(err))
				end
			end
		end)

		local roundText = if bouts > 1 then string.format("%s, round %d of %d", label, bout, bouts) else label
		while true do
			local now = workspace:GetServerTimeNow()
			local open = 0
			for _, sr in ipairs(active) do
				local duel = sr.Duel
				if duel and not duel.Winner then
					open += 1
				end
			end
			if open == 0 or now >= endAt then
				break
			end
			if now < fightAt then
				ctx.SetStatus(string.format("Gladiator Duels: %s. Fight in %d...", roundText, math.ceil(fightAt - now)))
			else
				ctx.SetStatus(
					string.format("Gladiator Duels: %s. %s. Duels left: %d", roundText, formatTime(endAt - now), open)
				)
			end
			task.wait(0.25)
		end

		-- Score the bout. The series ends when one side has BOUT_WINS (or after the last bout).
		for _, sr in ipairs(active) do
			local duel = sr.Duel
			if duel then
				resolveOnTime(duel)
				if duel.Winner == duel.A then
					sr.WinsA += 1
				elseif duel.Winner == duel.B then
					sr.WinsB += 1
				end
				local decided = sr.WinsA >= BOUT_WINS or sr.WinsB >= BOUT_WINS or bout == bouts or solo
				if decided then
					sr.Done = true
					local aWon = sr.WinsA > sr.WinsB or (sr.WinsA == sr.WinsB and duel.Winner == duel.A)
					sr.Winner = if aWon then sr.EA else sr.EB
					sr.Loser = if aWon then sr.EB else sr.EA
				end
				for _, f in ipairs({ duel.A, duel.B }) do
					if f.Player then
						local mine = if f == duel.A then sr.WinsA else sr.WinsB
						local theirs = if f == duel.A then sr.WinsB else sr.WinsA
						local wonBout = duel.Winner == f
						local text
						if decided and bouts > 1 then
							text = string.format(
								"%s %d - %d",
								if mine > theirs then "You win the match!" else "You lose the match.",
								mine,
								theirs
							)
						elseif bouts > 1 then
							text = string.format(
								"%s round %d.  %d - %d",
								if wonBout then "You win" else "You lose",
								bout,
								mine,
								theirs
							)
						end
						if text then
							f.Player:SetAttribute("PD_Result", text)
						end
					end
				end
				if decided and sr.Card then
					sr.Card:SetAttribute("Done", true)
				end
			end
		end
		ctx.SetStatus(string.format("Gladiator Duels: %s is over!", if bouts > 1 then "round " .. bout else "practice"))
		task.wait(RESULT_TIME)
		conn:Disconnect()
		for _, duel in ipairs(duels) do
			release(duel.A)
			release(duel.B)
		end
	end

	local through: { Entrant } = {}
	for _, sr in ipairs(series) do
		local loser = sr.Loser
		if loser and loser.Player then
			ctx.Eliminate(loser.Player)
			loser.Player:SetAttribute("PD_Spectate", true) -- watches the rest of the tournament
		end
		local e = sr.Winner
		if e and (not e.Player or ctx.IsAlive(e.Player)) then
			table.insert(through, e)
		end
	end
	if bye and (not bye.Player or ctx.IsAlive(bye.Player)) then
		table.insert(through, bye)
	end
	folder:Destroy()
	return through
end

function GladiatorDuels.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas")
	if not arenas then
		arenas = Instance.new("Folder")
		arenas.Name = "Arenas"
		arenas.Parent = workspace
	end
	local folder = Instance.new("Folder")
	folder.Name = "GladiatorDuels"
	folder.Parent = arenas

	local old = ReplicatedStorage:FindFirstChild("GladiatorDuelsEvent")
	if old then
		old:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "GladiatorDuelsEvent" -- server -> client only (shoves and hit effects)
	remote.Parent = ReplicatedStorage

	local allFighters: { Fighter } = {}
	local winners: { Player } = {}

	local ok, err = pcall(function()
		Weapons.SetupCollisionGroups()
		local remaining: { Entrant } = {}
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(remaining, { Player = p, Name = p.DisplayName, Tunic = nil })
		end
		if #remaining == 0 then
			return
		end
		-- Bots fill the bracket up to DuelsFill fighters (ServerStorage attribute, default FILL_TO; 0 = no bots).
		local fill = FILL_TO
		local fillAttr = game:GetService("ServerStorage"):GetAttribute("DuelsFill")
		if typeof(fillAttr) == "number" then
			fill = math.clamp(math.floor(fillAttr), 0, FILL_TO)
		end
		if Bot.enabled() then
			local names = table.clone(BOT_NAMES)
			shuffle(names)
			local n = 0
			while #remaining < math.max(fill, 2) and n < #names do
				n += 1
				table.insert(remaining, {
					Player = nil,
					Name = names[n],
					Tunic = Color3.fromHSV(math.random(), 0.65, 0.6),
				})
			end
		end
		local practice = #remaining <= 2
		local watchBots = game:GetService("ServerStorage"):GetAttribute("DuelsWatchBots") == true
		local totalRounds = math.max(1, math.ceil(math.log(#remaining, 2) - 1e-9))
		local roundNo = 0
		while #remaining >= 2 or roundNo == 0 do
			roundNo += 1
			remaining = runRound(ctx, folder, remote, remaining, roundNo, totalRounds, allFighters, practice)
			local humans = 0
			for _, e in ipairs(remaining) do
				if e.Player then
					humans += 1
				end
			end
			-- With every player out, the bots do not fight on (unless DuelsWatchBots is set, for testing).
			if humans == 0 and not watchBots then
				break
			end
			if #remaining >= 2 then
				ctx.SetStatus(string.format("Gladiator Duels: %d fighters left. Next round soon...", #remaining))
				task.wait(BETWEEN_ROUNDS)
				local alive = {}
				for _, e in ipairs(remaining) do
					local p = e.Player
					if not p or (ctx.IsAlive(p) and p.Parent) then
						table.insert(alive, e)
					end
				end
				remaining = alive
			end
		end
		if #remaining == 1 and not remaining[1].Player then
			ctx.SetStatus("Gladiator Duels: " .. remaining[1].Name .. " is the champion!")
			task.wait(RESULT_TIME)
		end
		for _, e in ipairs(remaining) do
			if e.Player and #remaining == 1 then
				table.insert(winners, e.Player)
			end
		end
	end)
	if not ok then
		warn("Gladiator Duels error: " .. tostring(err))
	end

	-- Everyone must have their normal body back before GameLoop moves them to the box.
	for _, f in ipairs(allFighters) do
		release(f)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		clearAttributes(p)
		p:SetAttribute("PD_Spectate", nil)
	end
	task.delay(0.5, function()
		folder:Destroy()
		remote:Destroy()
	end)
	return winners
end

return GladiatorDuels
