--!strict
-- Sword (ModuleScript inside NavalBattle)
-- A one-handed boarding sword for every crew member, built on the Gladiator Duels physics combat.
--
-- What is reused from GladiatorDuels (ServerStorage.MiniGames.GladiatorDuels):
--   Weapons.Equip builds the gladius, welds its hilt to the right hand and pulls the grip toward the attachment
--   "PD_WeaponTarget" on the HumanoidRootPart with an AlignPosition and an AlignOrientation. The player's own
--   client moves that target (NavalCombatClient), so the blade has weight: it lags behind fast aim changes.
--   Hits are judged here on the server from the weapon's probe and the speed of its edge, as in the duels.
-- What is different on a ship:
--   Only the sword arm is made physical (shoulder, elbow, wrist become ball sockets). The rest of the body keeps
--   its normal animations, so players walk, climb and swim as usual. The left hand stays free (one-handed).
--   The blade does not collide with anything (a blade wedged in the deck would lever its owner about).
--   A hit does no damage: it shoves the victim, harder for a faster swing. Overboard is where it counts.
--   The sword is put away while its owner sits at the helm or a cannon.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local Duels = script.Parent.Parent:WaitForChild("GladiatorDuels")
local Weapons = require(Duels:WaitForChild("Weapons"))
local Ragdoll = require(Duels:WaitForChild("Ragdoll"))

local Sword = {}

local ARM_JOINTS = { RightShoulder = true, RightElbow = true, RightWrist = true }
local ARM_STRENGTH = 0.4 -- share of the duel's arm force (the body here is light and not braced)
local MIN_SPEED = 13 -- edge speed (studs/s, relative to its owner) below which a touch does nothing
local MAX_SPEED = 90 -- cap on the speed that counts (also limits what a cheating client could do)
local PUSH_PER_SPEED = 1.1 -- shove speed per stud/s of edge speed
local PUSH_MIN, PUSH_MAX = 28, 70
local LIFT = 16
local HIT_COOLDOWN = 0.55 -- seconds between two hits by the same sword
local SPEED_WINDOW = 0.1 -- seconds of edge positions used to measure its speed
local REACH_MARGIN = 5 -- the edge must be within the sword's reach + this of its owner
local EQUIP_DELAY = 0.4 -- seconds after standing up before the sword is drawn

export type Options = {
	crewOf: (player: Player) -> number?,
	isAlive: (player: Player) -> boolean,
	isHeld: (player: Player) -> boolean, -- in the kraken's grip: no sword, cannot be hit
	knockback: (player: Player, dir: Vector3, push: number, lift: number) -> (),
	fx: (kind: string, pos: Vector3, extra: any?) -> (),
	onBotHit: ((model: Model, dir: Vector3, push: number, lift: number) -> ())?,
}

export type Handle = {
	add: (player: Player) -> (),
	remove: (player: Player) -> (),
	step: (now: number) -> (),
	stop: () -> (),
}

type Sample = { t: number, p: Vector3 }

type Held = {
	character: Model,
	root: BasePart,
	rig: Weapons.Rig,
	motors: { Instance }, -- the arm's own joints, switched off while the sword is out
	sockets: { BallSocketConstraint }, -- the rig's own arm sockets, switched off too
	made: { Instance }, -- what equip added to the character
	samples: { Sample },
	lastHit: number,
}

local function gladius(): Weapons.Def?
	for _, def in ipairs(Weapons.Pool) do
		if def.Id == "Gladius" then
			return def
		end
	end
	return Weapons.Pool[1]
end

function Sword.start(opts: Options): Handle
	Weapons.SetupCollisionGroups()
	local def = gladius()
	local held: { [Player]: Held } = {}
	local tracked: { [Player]: { RBXScriptConnection } } = {}
	local stopped = false

	local function sheathe(player: Player)
		local h = held[player]
		if not h then
			return
		end
		held[player] = nil
		Weapons.Unequip(h.character, h.rig)
		for _, inst in ipairs(h.made) do
			inst:Destroy()
		end
		for _, motor in ipairs(h.motors) do
			if motor.Parent then
				(motor :: any).Enabled = true
			end
		end
		for _, socket in ipairs(h.sockets) do
			if socket.Parent then
				socket.Enabled = true
			end
		end
		local target = h.root:FindFirstChild("PD_WeaponTarget")
		if target then
			target:Destroy()
		end
		if h.character.Parent then
			h.character:SetAttribute("NavalSword", nil)
		end
	end

	local function draw(player: Player)
		if stopped or held[player] or not def or not opts.isAlive(player) or opts.isHeld(player) then
			return
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not (character and humanoid and root and root:IsA("BasePart"))
			or humanoid.Health <= 0
			or humanoid.SeatPart
		then
			return
		end

		-- free the sword arm: each of its joints becomes a ball socket
		local motors: { Instance } = {}
		local sockets: { BallSocketConstraint } = {}
		local made: { Instance } = {}
		local armParts: { BasePart } = {}
		for _, joint in ipairs(Ragdoll.GetJoints(character)) do
			local key = (string.gsub(joint.name, " ", ""))
			if ARM_JOINTS[key] then
				local a0 = Instance.new("Attachment")
				a0.Name = "NS_A0_" .. joint.name
				a0.CFrame = joint.c0
				a0.Parent = joint.part0
				local a1 = Instance.new("Attachment")
				a1.Name = "NS_A1_" .. joint.name
				a1.CFrame = joint.c1
				a1.Parent = joint.part1
				local socket = Instance.new("BallSocketConstraint")
				socket.Name = "NS_Socket_" .. joint.name
				socket.Attachment0 = a0
				socket.Attachment1 = a1
				socket.Parent = joint.part1
				local off = Instance.new("NoCollisionConstraint")
				off.Name = "NS_NoCollide_" .. joint.name
				off.Part0 = joint.part0
				off.Part1 = joint.part1
				off.Parent = joint.part1
				for _, inst in ipairs({ a0, a1, socket, off } :: { Instance }) do
					table.insert(made, inst)
				end
				(joint.inst :: any).Enabled = false
				table.insert(motors, joint.inst)
				table.insert(armParts, joint.part1)
				local own = joint.part1:FindFirstChild(joint.name .. "BallSocket")
				if own and own:IsA("BallSocketConstraint") and own.Enabled then
					own.Enabled = false
					table.insert(sockets, own)
				end
			end
		end

		local rig = Weapons.Equip(character, def)
		if not rig then
			for _, inst in ipairs(made) do
				inst:Destroy()
			end
			for _, motor in ipairs(motors) do
				(motor :: any).Enabled = true
			end
			for _, socket in ipairs(sockets) do
				socket.Enabled = true
			end
			return
		end
		Weapons.ReleaseOffHand(rig) -- one-handed
		Weapons.SetArmStrength(rig, ARM_STRENGTH)
		for _, d in ipairs(rig.Model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CanCollide = false
				table.insert(armParts, d)
			end
		end
		-- the owner's client runs the arm and the sword (the server, for a test bot)
		for _, part in ipairs(armParts) do
			pcall(function()
				if part:CanSetNetworkOwnership() then
					TestBots.setNetworkOwner(part, player)
				end
			end)
		end
		character:SetAttribute("NavalSword", true)
		held[player] = {
			character = character,
			root = root,
			rig = rig,
			motors = motors,
			sockets = sockets,
			made = made,
			samples = {},
			lastHit = 0,
		}
	end

	local function add(player: Player)
		if stopped or tracked[player] then
			return
		end
		local list: { RBXScriptConnection } = {}
		tracked[player] = list
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			-- put away at a seat, drawn again a moment after standing up
			table.insert(
				list,
				humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
					if humanoid.SeatPart then
						sheathe(player)
					else
						task.delay(EQUIP_DELAY, function()
							if tracked[player] and not humanoid.SeatPart then
								draw(player)
							end
						end)
					end
				end)
			)
		end
		draw(player)
	end

	local function remove(player: Player)
		local list = tracked[player]
		if list then
			for _, connection in ipairs(list) do
				connection:Disconnect()
			end
			tracked[player] = nil
		end
		sheathe(player)
	end

	-- who a touched part belongs to, if it is an enemy of crew `mine`
	local function victimOf(part: BasePart, mine: number?): (any, Model?)
		local node: Instance? = part
		while node and node ~= workspace do
			if node:IsA("Model") then
				local player = TestBots.playerFromCharacter(node)
				if player then
					if opts.crewOf(player) ~= mine and opts.isAlive(player) and not opts.isHeld(player) then
						return player, nil
					end
					return nil, nil
				end
				local botCrew = node:GetAttribute("NavalBotCrew")
				if type(botCrew) == "number" then
					return nil, if botCrew ~= mine then node else nil
				end
			end
			node = node.Parent
		end
		return nil, nil
	end

	local function step(now: number)
		for player, h in pairs(table.clone(held)) do
			if not h.character.Parent or not h.rig.Model.Parent or not opts.isAlive(player) then
				remove(player)
				continue
			end
			local rig = h.rig
			-- the edge's place in its owner's own frame: the ship's travel and the owner's walking do not count
			local here = h.root.CFrame:PointToObjectSpace(rig.Edge.Position)
			local samples = h.samples
			table.insert(samples, { t = now, p = here })
			while #samples > 2 and now - samples[2].t >= SPEED_WINDOW do
				table.remove(samples, 1)
			end
			local oldest = samples[1]
			local elapsed = now - oldest.t
			if elapsed < 0.03 or now - h.lastHit < HIT_COOLDOWN then
				continue
			end
			local moved = here - oldest.p
			local speed = math.min(moved.Magnitude / elapsed, MAX_SPEED)
			if speed < MIN_SPEED then
				continue
			end
			if (rig.Edge.Position - h.root.Position).Magnitude > rig.Def.Reach + REACH_MARGIN then
				continue
			end
			local mine = opts.crewOf(player)
			for _, part in ipairs(workspace:GetPartsInPart(rig.Probe)) do
				local victim, bot = victimOf(part, mine)
				if victim or bot then
					local dir = h.root.CFrame:VectorToWorldSpace(moved)
					dir = Vector3.new(dir.X, 0, dir.Z)
					if dir.Magnitude < 0.05 then
						dir = part.Position - h.root.Position
						dir = Vector3.new(dir.X, 0, dir.Z)
					end
					local push = math.clamp(speed * PUSH_PER_SPEED, PUSH_MIN, PUSH_MAX)
					if victim then
						opts.knockback(victim, dir, push, LIFT)
					elseif bot and opts.onBotHit then
						opts.onBotHit(bot, dir, push, LIFT)
					end
					h.lastHit = now
					opts.fx("Slash", rig.Edge.Position)
					break
				end
			end
		end
	end

	local function stop()
		stopped = true
		for player in pairs(table.clone(tracked)) do
			remove(player)
		end
		for player in pairs(table.clone(held)) do
			sheathe(player)
		end
	end

	return { add = add, remove = remove, step = step, stop = stop }
end

return Sword
