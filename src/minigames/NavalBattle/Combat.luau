--!strict
-- Combat (ModuleScript inside NavalBattle)
-- Swivel cannons and their cannonballs. Everything is decided on the server.
--
-- Gunners sit at a cannon. NavalCombatClient (StarterPlayerScripts) sends the direction they aim at a few
-- times a second; the server turns the cannon toward it at a fixed swivel speed, inside the cannon's arc.
-- A click fires along the bore as it points on the server at that moment (not where the click was).
-- After a shot the gunner reloads (Cannon.luau, 10 s): the player's character leaves the seat and is walked
-- through the drill (muzzle, powder keg, muzzle, shot rack, muzzle), then sits down again at the loaded gun.
-- A player who walks away from the gun gives it up; the drill still ends by itself.
-- A cannonball is a server-moved anchored ball (spherecast each frame). It breaks the ship section it hits and
-- can fly on through the hull (Ship.hitPart), and it knocks a player hard, usually overboard.
--
-- RemoteEvent ReplicatedStorage.NavalCombat (made here if missing), client -> server:
--   ("Aim", direction: Vector3)   seated gunner: turn my cannon toward this direction
--   ("Fire")                      seated gunner: fire it
-- server -> clients, for effects only: (kind: string, position: Vector3, extra: any?)
--   "Boom" (extra = bore direction), "Splash", "Crack" (extra = the ball's direction), "Hit", and the kinds
--   init.luau and Kraken.luau send.
-- Player attributes the client reads: NavalRole, NavalShip, NavalGun (cannon number), NavalLoaded,
-- NavalReloadEnd (server time). All are removed when the battle ends.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local Cannon = require(script.Parent.Cannon)
local Ship = require(script.Parent.Ship)

local Combat = {}

Combat.REMOTE_NAME = "NavalCombat"

local CANNON_SPEED = 130 -- studs per second at the muzzle
local CANNON_GRAVITY = 70 -- lighter than real gravity so shots carry across the arena
local CANNON_RADIUS = 1.1 -- hit radius of a cannonball
local CANNON_KNOCK = 80 -- sideways speed given to a player hit by a cannonball
local CANNON_LIFT = 45 -- upward speed given to a player hit by a cannonball
local ARC_YAW = math.rad(60) -- a cannon swivels this far left or right of straight out
local PITCH_MIN = math.rad(-10)
local PITCH_MAX = math.rad(35)
local SWIVEL_RATE = math.rad(75) -- how fast a cannon turns, per second
local ELEVATE_RATE = math.rad(45)
local HOLD_LEVEL_UNTIL = 9.2 -- during the reload drill the barrel is held straight and level until this time
local BOT_AIM_TOLERANCE = math.rad(2.5) -- a bot fires once its cannon points this close to its aim
local DRILL_REACH = 13 -- a reloading player farther than this from the gun has left it
local BUSY_ATTRIBUTE = "NavalBusy" -- on a gun seat: a player is reloading this gun (its bot stays aside)
local MAX_PIERCE = 2 -- sections one ball can break and fly through
local PIERCE_KEEP = 0.6 -- share of its speed a ball keeps after breaking a section
local SINK_DEPTH = 7 -- a ball is removed this far under the surface
local WATER_DRAG = 3 -- how fast a ball slows under water

local KNOCK_TIME = 0.25 -- seconds the knockback push lasts
local PROJECTILE_LIFE = 6 -- seconds before a projectile that hit nothing is removed
local MAX_PROJECTILES = 24 -- oldest is removed past this (keeps phones happy)

local IRON = Color3.fromRGB(40, 40, 45)

local IDLE_ATTRIBUTES = { "NavalRole", "NavalGun", "NavalLoaded", "NavalReloadEnd" }
local PATCH_REACH = 12

local ATTRIBUTES = { "NavalRole", "NavalShip", "NavalGun", "NavalLoaded", "NavalReloadEnd" }

export type CrewInfo = {
	ship: Ship.Ship,
	players: { Player },
	roles: { [Player]: string }, -- "Helmsman" | "Gunner" | "Marine"
}

export type Options = {
	crews: { CrewInfo },
	waterY: number,
	folder: Instance,
	isAlive: (Player) -> boolean,
	unseat: (Player) -> (),
	-- something worth a line in the status bar: "sunk", "mast" or "gun" on ship `target`, by crew `by`
	onEvent: (kind: string, target: number, by: number) -> (),
	-- crew bots (Bots.luau); all optional
	extraExclude: { [number]: Instance }?, -- per crew: things its own projectiles pass through (its bots)
	onBotHit: ((model: Model, dir: Vector3, push: number, lift: number) -> ())?,
}

-- what bots can do; mirrors the checks a player goes through
export type BotApi = {
	gun: (index: number, gunIndex: number) -> (boolean, boolean), -- usable, loaded
	-- turns the cannon toward `aim`; fires (and returns true) once it is loaded and points there
	fire: (index: number, gunIndex: number, aim: Vector3) -> boolean,
	isLocked: () -> boolean,
}

export type Handle = {
	step: (dt: number, now: number, locked: boolean) -> (),
	stop: () -> (),
	bot: BotApi,
	knockback: (player: Player, dir: Vector3, push: number, lift: number) -> (),
	fx: (kind: string, pos: Vector3, extra: any?) -> (),
	crewOf: (player: Player) -> number?,
}

Combat.CANNON_SPEED = CANNON_SPEED
Combat.CANNON_GRAVITY = CANNON_GRAVITY
Combat.ARC_YAW = ARC_YAW
Combat.RELOAD_TIME = Cannon.RELOAD_TIME

type Piece = {
	crewIndex: number,
	ship: Ship.Ship,
	gun: Cannon.Gun,
	loaded: boolean,
	reloadStart: number?,
	reloadEnd: number?, -- server time, for the gunner's screen
	wantYaw: number,
	wantPitch: number,
	operator: Player?, -- the player who fired and is now reloading
	drillStep: number,
	nextMove: number,
}

type Projectile = {
	part: BasePart,
	pos: Vector3,
	vel: Vector3,
	born: number,
	crewIndex: number,
	pierced: number,
	wet: boolean,
	params: RaycastParams,
	shooter: Player?,
}

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- a direction from a client: a real, finite, non-zero Vector3
local function validAim(v: any): Vector3?
	if typeof(v) ~= "Vector3" then
		return nil
	end
	local m = v.Magnitude
	if m ~= m or m < 0.01 or m > 1e5 then
		return nil
	end
	return v / m
end

local function getRemote(): RemoteEvent
	local existing = ReplicatedStorage:FindFirstChild(Combat.REMOTE_NAME)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = Combat.REMOTE_NAME
	remote.Parent = ReplicatedStorage
	return remote
end

function Combat.start(opts: Options): Handle
	local remote = getRemote()
	local gate = Remotes.gate(Combat.REMOTE_NAME)
	remote:SetAttribute("CannonSpeed", CANNON_SPEED)
	remote:SetAttribute("CannonGravity", CANNON_GRAVITY)
	remote:SetAttribute("WaterY", opts.waterY)
	remote:SetAttribute("MuzzleLength", Cannon.MUZZLE)

	local projectileFolder = Instance.new("Folder")
	projectileFolder.Name = "Projectiles"
	projectileFolder.Parent = opts.folder

	local crewOf: { [Player]: number } = {}
	local pieces: { Piece } = {}
	local pieceBySeat: { [BasePart]: Piece } = {}
	local piecesByCrew: { [number]: { Piece } } = {}
	local projectiles: { Projectile } = {}
	local connections: { RBXScriptConnection } = {}
	local locked = true
	local nextAttr = 0

	local function fx(kind: string, pos: Vector3, extra: any?)
		remote:FireAllClients(kind, pos, extra)
	end

	local function setAttr(player: Player, name: string, value: any)
		if player:GetAttribute(name) ~= value then
			player:SetAttribute(name, value)
		end
	end

	-- ===== projectiles =====
	local function removeProjectile(i: number)
		local p = table.remove(projectiles, i)
		if p then
			p.part:Destroy()
		end
	end

	local function launch(from: Vector3, dir: Vector3, crewIndex: number, exclude: { Instance }, shooter: Player?)
		if #projectiles >= MAX_PROJECTILES then
			removeProjectile(1)
		end
		local ball = Instance.new("Part")
		ball.Name = "Cannonball"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * 1.2
		ball.Color = IRON
		ball.Material = Enum.Material.Metal
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanTouch = false
		ball.CanQuery = false
		ball.CastShadow = false
		ball.CFrame = CFrame.new(from)
		-- a smoke trail, so shots can be followed by eye
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.45, 0)
		a0.Parent = ball
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.45, 0)
		a1.Parent = ball
		local trail = Instance.new("Trail")
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.35
		trail.Color = ColorSequence.new(Color3.fromRGB(200, 200, 200))
		trail.Transparency = NumberSequence.new(0.5, 1)
		trail.Parent = ball
		ball.Parent = projectileFolder

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local skip = table.clone(exclude)
		table.insert(skip, projectileFolder)
		table.insert(skip, opts.crews[crewIndex].ship.debris)
		local extra = opts.extraExclude and opts.extraExclude[crewIndex]
		if extra then
			table.insert(skip, extra)
		end
		params.FilterDescendantsInstances = skip
		params.IgnoreWater = true

		table.insert(projectiles, {
			part = ball,
			pos = from,
			vel = dir * CANNON_SPEED,
			born = os.clock(),
			crewIndex = crewIndex,
			pierced = 0,
			wet = false,
			params = params,
			shooter = shooter,
		})
	end

	local function knockback(player: Player, dir: Vector3, push: number, lift: number)
		local root = getRoot(player)
		if not root then
			return
		end
		opts.unseat(player)
		local flat = Vector3.new(dir.X, 0, dir.Z)
		flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zero
		local velocity = flat * push + Vector3.new(0, lift, 0)
		-- the character belongs to its player's client, so push it with a short-lived constraint that
		-- replicates and runs there (setting the velocity alone would be overwritten by the client)
		local attachment = Instance.new("Attachment")
		attachment.Name = "NavalKnock"
		attachment.Parent = root
		local push2 = Instance.new("LinearVelocity")
		push2.Attachment0 = attachment
		push2.RelativeTo = Enum.ActuatorRelativeTo.World
		push2.MaxForce = 1e6
		push2.VectorVelocity = velocity
		push2.Parent = root
		root.AssemblyLinearVelocity = velocity
		Debris:AddItem(push2, KNOCK_TIME)
		Debris:AddItem(attachment, KNOCK_TIME)
	end

	-- what a hit instance belongs to: a player's character, a crew bot or a ship
	local function ownerOf(inst: Instance): (string?, any)
		local node: Instance? = inst
		while node and node ~= workspace do
			if node:IsA("Model") then
				local player = TestBots.playerFromCharacter(node)
				if player then
					return "player", player
				end
				if type(node:GetAttribute("NavalBotCrew")) == "number" then
					return "bot", node
				end
				local index = node:GetAttribute("NavalShip")
				if type(index) == "number" then
					return "ship", index
				end
			end
			node = node.Parent
		end
		return nil, nil
	end

	local function confirm(p: Projectile, pos: Vector3, what: string)
		if p.shooter and p.shooter.Parent then
			remote:FireClient(p.shooter, "HitConfirm", pos, what)
		end
	end

	-- returns true if the ball is spent
	local function onHit(p: Projectile, result: RaycastResult): boolean
		local inst = result.Instance
		local kind, who = ownerOf(inst)
		if kind == "player" then
			local character = who.Character
			if crewOf[who] == p.crewIndex or not opts.isAlive(who) then
				if character then
					p.params:AddToFilter(character)
				end
				p.pos = result.Position
				return false
			end
			knockback(who, p.vel, CANNON_KNOCK, CANNON_LIFT)
			fx("Hit", result.Position)
			confirm(p, result.Position, "crew")
			return true
		elseif kind == "bot" then
			local model = who :: Model
			if model:GetAttribute("NavalBotCrew") ~= p.crewIndex and opts.onBotHit then
				opts.onBotHit(model, p.vel, CANNON_KNOCK, CANNON_LIFT)
				fx("Hit", result.Position)
				confirm(p, result.Position, "crew")
			end
			return true
		elseif kind == "ship" then
			local index = who :: number
			local crew = opts.crews[index]
			fx("Crack", result.Position, if p.vel.Magnitude > 0.01 then p.vel.Unit else nil)
			if not crew or index == p.crewIndex or not inst:IsA("BasePart") then
				return true
			end
			local enemy = crew.ship
			local breakKind = inst:GetAttribute("NavalBreak")
			local live = not (enemy.sinking or enemy.sunk)
			local mastUp = false
			if breakKind == "Mast" then
				local mastIndex = inst:GetAttribute("NavalMast")
				local mast = if type(mastIndex) == "number" then enemy.masts[mastIndex] else nil
				mastUp = mast ~= nil and not mast.down
			end
			local outcome = Ship.hitPart(enemy, inst, p.vel)
			if live then
				if breakKind == "Gun" then
					if outcome ~= "stop" then
						confirm(p, result.Position, "gun")
					end
				elseif breakKind == "Mast" then
					if mastUp then
						confirm(p, result.Position, "mast")
					end
				else
					confirm(p, result.Position, "hull")
				end
			end
			if outcome == "sunk" or outcome == "mast" or outcome == "gun" then
				opts.onEvent(outcome, index, p.crewIndex)
			end
			if outcome == "pierce" and p.pierced < MAX_PIERCE then
				p.pierced += 1
				p.vel *= PIERCE_KEEP
				p.pos = result.Position
				return false
			end
			return true
		end
		fx("Crack", result.Position)
		return true
	end

	local function stepProjectiles(dt: number, now: number)
		for i = #projectiles, 1, -1 do
			local p = projectiles[i]
			local newVel = p.vel - Vector3.new(0, CANNON_GRAVITY * dt, 0)
			if p.wet then
				newVel *= math.max(0, 1 - WATER_DRAG * dt)
			end
			local delta = (p.vel + newVel) * 0.5 * dt
			local result = if delta.Magnitude > 1e-4
				then workspace:Spherecast(p.pos, CANNON_RADIUS, delta, p.params)
				else nil
			if result then
				if onHit(p, result) then
					removeProjectile(i)
				end
			else
				p.pos += delta
				p.vel = newVel
				if not p.wet and p.pos.Y <= opts.waterY then
					-- into the sea: a splash, then it sinks on for a moment (it can still hole a hull below the waterline)
					p.wet = true
					fx("Splash", Vector3.new(p.pos.X, opts.waterY, p.pos.Z))
				end
				if p.pos.Y < opts.waterY - SINK_DEPTH or now - p.born > PROJECTILE_LIFE then
					removeProjectile(i)
				else
					p.part.CFrame = CFrame.new(p.pos)
				end
			end
		end
	end

	-- ===== cannons =====
	local function setWant(piece: Piece, dir: Vector3)
		local yaw, pitch = Cannon.anglesFor(piece.gun, dir)
		piece.wantYaw = math.clamp(yaw, -ARC_YAW, ARC_YAW)
		piece.wantPitch = math.clamp(pitch, PITCH_MIN, PITCH_MAX)
	end

	local function usable(piece: Piece?): boolean
		return piece ~= nil
			and not piece.gun.destroyed
			and not piece.ship.sinking
			and not piece.ship.sunk
			and piece.ship.root.Parent ~= nil
	end

	-- the gun a player is reloading (they are on their feet, so they have no seat to find it by)
	local drilling: { [Player]: Piece } = {}

	local function endDrill(piece: Piece)
		local player = piece.operator
		if not player then
			return
		end
		piece.operator = nil
		if drilling[player] == piece then
			drilling[player] = nil
		end
		local seat = piece.gun.seat
		if seat.Parent then
			seat.Disabled = false
			seat:SetAttribute(BUSY_ATTRIBUTE, nil)
		end
	end

	local function firePiece(piece: Piece, shooter: Player?)
		local dir, from = Cannon.bore(piece.gun)
		piece.loaded = false
		piece.reloadStart = os.clock()
		piece.reloadEnd = workspace:GetServerTimeNow() + Cannon.RELOAD_TIME
		Cannon.setLoaded(piece.gun, false)
		local exclude: { Instance } = { piece.ship.model }
		local character = shooter and shooter.Character
		if character then
			table.insert(exclude, character)
		end
		launch(from, dir, piece.crewIndex, exclude, shooter)
		fx("Boom", from, dir)
		if shooter then
			-- the gunner gets up and reloads; the seat is kept for them
			piece.operator = shooter
			piece.drillStep = 0
			piece.nextMove = 0
			drilling[shooter] = piece
			opts.unseat(shooter)
			piece.gun.seat.Disabled = true
			piece.gun.seat:SetAttribute(BUSY_ATTRIBUTE, true)
		end
	end

	-- The reloading player's body frame in gun space, or nil if they have left the gun (dead, taken by the
	-- kraken, overboard, walked off or sat down somewhere else).
	local function operatorBody(piece: Piece): (CFrame?, Humanoid?)
		local player = piece.operator
		if not player or not opts.isAlive(player) then
			return nil, nil
		end
		local humanoid = getHumanoid(player)
		local root = getRoot(player)
		if not humanoid or not root or humanoid.SeatPart or root.Anchored then
			return nil, nil
		end
		local body = (piece.ship.root.CFrame * piece.gun.mount):ToObjectSpace(root.CFrame)
		if body.Position.Magnitude > DRILL_REACH then
			return nil, nil
		end
		return body, humanoid
	end

	local function seatedPiece(player: Player): Piece?
		local humanoid = getHumanoid(player)
		local seat = humanoid and humanoid.SeatPart
		local piece = seat and pieceBySeat[seat]
		if piece and piece.crewIndex == crewOf[player] and usable(piece) then
			return piece
		end
		return nil
	end

	table.insert(
		connections,
		remote.OnServerEvent:Connect(function(player: Player, ...: any)
			local valid, action, aim = gate:check(player, ...)
			if not valid or locked or not crewOf[player] or not opts.isAlive(player) then
				return
			end
			if action == "Aim" then
				local piece = seatedPiece(player)
				if piece then
					setWant(piece, aim)
				end
			elseif action == "Fire" then
				local piece = seatedPiece(player)
				if piece and piece.loaded then
					firePiece(piece, player)
				end
			end
		end)
	)

	-- ===== crews =====
	for index, crew in ipairs(opts.crews) do
		for _, player in ipairs(crew.players) do
			crewOf[player] = index
			player:SetAttribute("NavalRole", crew.roles[player] or "Marine")
			player:SetAttribute("NavalShip", index)
		end
		local ship = crew.ship
		piecesByCrew[index] = {}
		for _, gun in ipairs(ship.guns) do
			local piece: Piece = {
				crewIndex = index,
				ship = ship,
				gun = gun,
				loaded = true, -- each cannon starts with a ball in it
				reloadStart = nil,
				reloadEnd = nil,
				wantYaw = 0,
				wantPitch = 0,
				operator = nil,
				drillStep = 0,
				nextMove = 0,
			}
			table.insert(pieces, piece)
			pieceBySeat[gun.seat] = piece
			table.insert(piecesByCrew[index], piece)
		end
		-- holes are patched by the ship's own living crew only
		ship.canPatch = function(player: Player, anchor: BasePart): boolean
			if locked or crewOf[player] ~= index or not opts.isAlive(player) then
				return false
			end
			local root = getRoot(player)
			return root ~= nil and anchor.Parent ~= nil and (anchor.Position - root.Position).Magnitude <= PATCH_REACH
		end
	end

	-- ===== per frame =====
	local function step(dt: number, now: number, isLocked: boolean)
		locked = isLocked
		stepProjectiles(dt, now)

		for _, piece in ipairs(pieces) do
			if usable(piece) then
				local gun = piece.gun
				local moved = false
				local wantYaw, wantPitch = piece.wantYaw, piece.wantPitch
				local start = piece.reloadStart
				if start then
					local t = now - start
					local body, humanoid = operatorBody(piece)
					if piece.operator and not body and t > 0.7 then -- (the first moment: still getting up)
						endDrill(piece) -- they left: the gun finishes by itself and is free for anyone
					end
					if t >= Cannon.RELOAD_TIME then
						piece.reloadStart = nil
						piece.reloadEnd = nil
						piece.loaded = true
						Cannon.restPose(gun)
						Cannon.setLoaded(gun, true)
						endDrill(piece)
						-- back to the seat, ready to fire
						if humanoid and gun.seat.Parent and not gun.seat.Occupant then
							gun.seat:Sit(humanoid)
						end
					else
						Cannon.reloadPose(gun, t, body)
						if body and humanoid then
							local stepIndex, spot = Cannon.drillTarget(t)
							-- Walk to the step's place. The deck moves, so the goal (a world point) is renewed a few
							-- times a second; a goal is dropped once the gunner is there, so they stand still to work.
							local away = Vector3.new(spot.X - body.Position.X, 0, spot.Z - body.Position.Z).Magnitude
							if stepIndex ~= piece.drillStep or (away > 1 and now >= piece.nextMove) then
								piece.drillStep = stepIndex
								piece.nextMove = now + 0.15
								local goal = piece.ship.root.CFrame * gun.mount * CFrame.new(spot.X, 3, spot.Z)
								humanoid:MoveTo(goal.Position)
							end
						end
						if t < HOLD_LEVEL_UNTIL then
							wantYaw, wantPitch = 0, 0
						end
					end
					moved = true
				end
				local dYaw = math.clamp(wantYaw - gun.yaw, -SWIVEL_RATE * dt, SWIVEL_RATE * dt)
				local dPitch = math.clamp(wantPitch - gun.pitch, -ELEVATE_RATE * dt, ELEVATE_RATE * dt)
				if dYaw ~= 0 or dPitch ~= 0 then
					gun.yaw += dYaw
					gun.pitch += dPitch
					moved = true
				end
				if moved then
					Cannon.pose(gun)
				end
			elseif piece.operator then
				endDrill(piece) -- the gun is wrecked or the ship is going down
			end
		end

		-- what each crew member's screen should show (a few times a second is plenty)
		if now >= nextAttr then
			nextAttr = now + 0.2
			for _, crew in ipairs(opts.crews) do
				for _, player in ipairs(crew.players) do
					if opts.isAlive(player) then
						local piece = seatedPiece(player) or drilling[player]
						setAttr(player, "NavalGun", if piece then piece.gun.index else nil)
						setAttr(player, "NavalLoaded", if piece then piece.loaded else nil)
						setAttr(player, "NavalReloadEnd", if piece then piece.reloadEnd else nil)
					else
						for _, name in ipairs(IDLE_ATTRIBUTES) do
							setAttr(player, name, nil)
						end
					end
				end
			end
		end
	end

	local function stop()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		table.clear(connections)
		for i = #projectiles, 1, -1 do
			removeProjectile(i)
		end
		projectileFolder:Destroy()
		for _, crew in ipairs(opts.crews) do
			crew.ship.canPatch = nil
		end
		for player in pairs(crewOf) do
			for _, name in ipairs(ATTRIBUTES) do
				player:SetAttribute(name, nil)
			end
		end
	end

	-- ===== bots (Bots.luau calls these on the server; same rules as players) =====
	local function botPiece(index: number, gunIndex: number): Piece?
		local list = piecesByCrew[index]
		return list and list[gunIndex]
	end

	local bot: BotApi = {
		gun = function(index: number, gunIndex: number): (boolean, boolean)
			local piece = botPiece(index, gunIndex)
			if not piece or not usable(piece) then
				return false, false
			end
			return true, piece.loaded
		end,
		fire = function(index: number, gunIndex: number, aim: Vector3): boolean
			local piece = botPiece(index, gunIndex)
			local dir = validAim(aim)
			-- a player sitting at this cannon has it, not the bot
			if locked or not piece or not dir or not usable(piece) or piece.gun.seat.Occupant or piece.operator then
				return false
			end
			setWant(piece, dir)
			if
				piece.loaded
				and math.abs(piece.gun.yaw - piece.wantYaw) < BOT_AIM_TOLERANCE
				and math.abs(piece.gun.pitch - piece.wantPitch) < BOT_AIM_TOLERANCE
			then
				firePiece(piece, nil)
				return true
			end
			return false
		end,
		isLocked = function(): boolean
			return locked
		end,
	}

	return {
		step = step,
		stop = stop,
		bot = bot,
		knockback = knockback,
		fx = fx,
		crewOf = function(player: Player): number?
			return crewOf[player]
		end,
	}
end

return Combat
