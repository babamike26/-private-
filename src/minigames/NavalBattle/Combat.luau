--!strict
-- Combat (ModuleScript inside NavalBattle)
-- Phase 2: cannons, cannonball loading and throwing spears. Everything is decided on the server.
--
-- Gunners sit at the port or starboard cannon. NavalCombatClient (StarterPlayerScripts) sends an aim
-- direction when they click; the server checks the seat, the crew and that the cannon is loaded, clamps the
-- aim into the cannon's arc and simulates the cannonball (a server-moved anchored ball, spherecast each frame).
-- Loaders take a ball from the crate (ProximityPrompt), carry it (visible in the hand) and load a cannon at its
-- prompt. A crew with no loaders left lets its gunners load from the seat, but slower.
-- Loaders also carry a Spear tool: click throws it (knockback, no ship damage).
-- A cannonball does CANNON_DAMAGE to another ship and knocks a player hard, usually overboard.
--
-- RemoteEvent ReplicatedStorage.NavalCombat (made here if missing), client -> server:
--   ("Fire", aim: Vector3)   seated gunner fires the cannon in front of them
--   ("Spear", aim: Vector3)  loader throws the equipped spear
--   ("SelfLoad")             seated gunner starts loading from the seat (only when the crew has no loaders)
-- server -> clients: ("Boom" | "Splash" | "Hit" | "Crack", position: Vector3) for effects only.
-- Player attributes the client reads: NavalRole, NavalShip, NavalGun (side), NavalLoaded, NavalSelfLoad,
-- NavalCarry, NavalReloadEnd (server time). All are removed when the battle ends.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local Ship = require(script.Parent.Ship)

local Combat = {}

Combat.REMOTE_NAME = "NavalCombat"

local CANNON_SPEED = 130 -- studs per second at the muzzle
local CANNON_GRAVITY = 70 -- lighter than real gravity so shots carry across the arena
local CANNON_RADIUS = 1.2 -- hit radius of a cannonball
local CANNON_DAMAGE = 15 -- hull points per hit on another ship
local CANNON_KNOCK = 80 -- sideways speed given to a player hit by a cannonball
local CANNON_LIFT = 45 -- upward speed given to a player hit by a cannonball
local CANNON_COOL = 1.5 -- seconds after a shot before the cannon takes a new ball
local ARC_YAW = math.rad(55) -- a cannon turns this far left or right of straight out
local PITCH_MIN = math.rad(-8)
local PITCH_MAX = math.rad(35)
local SELF_LOAD_TIME = 5 -- seconds for a gunner to load alone

local SPEAR_SPEED = 100
local SPEAR_GRAVITY = 35
local SPEAR_RADIUS = 0.8
local SPEAR_COOLDOWN = 3
local SPEAR_KNOCK = 60
local SPEAR_LIFT = 35

local KNOCK_TIME = 0.25 -- seconds the knockback push lasts
local PROJECTILE_LIFE = 5 -- seconds before a projectile that hit nothing is removed
local MAX_PROJECTILES = 16 -- oldest is removed past this (keeps phones happy)
local MIN_EVENT_GAP = 0.1 -- seconds between remote events from one player

local IRON = Color3.fromRGB(40, 40, 45)
local SPEAR_WOOD = Color3.fromRGB(120, 84, 48)
local BRONZE = Color3.fromRGB(176, 120, 52)

local ATTRIBUTES =
	{ "NavalRole", "NavalShip", "NavalGun", "NavalLoaded", "NavalSelfLoad", "NavalCarry", "NavalReloadEnd" }

export type CrewInfo = {
	ship: Ship.Ship,
	players: { Player },
	roles: { [Player]: string }, -- "Helmsman" | "Gunner" | "Loader"
}

export type Options = {
	crews: { CrewInfo },
	waterY: number,
	folder: Instance,
	isAlive: (Player) -> boolean,
	unseat: (Player) -> (),
	onSunk: (target: number, by: number) -> (),
	-- crew bots (Bots.luau); all optional
	botLoaders: ((index: number) -> number)?, -- bot loaders still aboard ship `index`
	extraExclude: { [number]: Instance }?, -- per crew: things its own projectiles pass through (its bots)
	onBotHit: ((model: Model, dir: Vector3, push: number, lift: number) -> ())?,
}

-- what bots can do; mirrors the checks a player goes through
export type BotApi = {
	gun: (index: number, gunIndex: number) -> (boolean, boolean), -- loaded, ready for a new ball
	fire: (index: number, gunIndex: number, aim: Vector3) -> boolean,
	load: (index: number, gunIndex: number) -> boolean,
	spear: (index: number, from: Vector3, aim: Vector3) -> (),
	isLocked: () -> boolean,
	loadersLeft: (index: number) -> number, -- player and bot loaders still in the crew
}

export type Handle = {
	step: (dt: number, now: number, locked: boolean) -> (),
	stop: () -> (),
	bot: BotApi,
}

Combat.CANNON_SPEED = CANNON_SPEED
Combat.CANNON_GRAVITY = CANNON_GRAVITY
Combat.SPEAR_SPEED = SPEAR_SPEED
Combat.SPEAR_GRAVITY = SPEAR_GRAVITY
Combat.ARC_YAW = ARC_YAW
Combat.SELF_LOAD_TIME = SELF_LOAD_TIME
Combat.CANNON_COOL = CANNON_COOL
Combat.SPEAR_COOLDOWN = SPEAR_COOLDOWN

type Cannon = {
	crewIndex: number,
	ship: Ship.Ship,
	seat: Seat,
	barrel: BasePart,
	side: number,
	loaded: boolean,
	firedAt: number,
	selfLoadEnd: number?,
	selfLoader: Player?,
	prompt: ProximityPrompt?,
}

type Projectile = {
	part: BasePart,
	pos: Vector3,
	vel: Vector3,
	gravity: number,
	radius: number,
	born: number,
	kind: string, -- "ball" | "spear"
	crewIndex: number,
	params: RaycastParams,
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

-- keeps an aim direction inside the cannon's arc: ARC_YAW either way of straight out, PITCH_MIN..PITCH_MAX
local function clampAim(cannon: Cannon, aim: Vector3): Vector3
	local right = cannon.ship.root.CFrame.RightVector
	local out = Vector3.new(right.X, 0, right.Z)
	out = if out.Magnitude > 0.01 then out.Unit * cannon.side else Vector3.xAxis * cannon.side
	local flat = Vector3.new(aim.X, 0, aim.Z)
	local yaw = 0
	if flat.Magnitude > 0.01 then
		yaw = math.atan2(out:Cross(flat).Y, out:Dot(flat))
	end
	yaw = math.clamp(yaw, -ARC_YAW, ARC_YAW)
	local pitch = math.clamp(math.asin(math.clamp(aim.Y, -1, 1)), PITCH_MIN, PITCH_MAX)
	local dirFlat = CFrame.fromAxisAngle(Vector3.yAxis, yaw):VectorToWorldSpace(out)
	return dirFlat * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)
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

local function makeSpear(): Tool
	local tool = Instance.new("Tool")
	tool.Name = "Spear"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Click to throw"
	tool:SetAttribute("NavalSpear", true)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.3, 0.3, 5)
	handle.Color = SPEAR_WOOD
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	local tip = Instance.new("WedgePart")
	tip.Name = "Tip"
	tip.Size = Vector3.new(0.3, 0.5, 0.8)
	tip.Color = BRONZE
	tip.Material = Enum.Material.Metal
	tip.CanCollide = false
	tip.Massless = true
	tip.CFrame = handle.CFrame * CFrame.new(0, 0, -2.9) * CFrame.Angles(0, math.pi, 0)
	tip.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = tip
	weld.Parent = tip
	-- held point-forward over the shoulder
	tool.Grip = CFrame.new(0, 0, 0.5)
	return tool
end

function Combat.start(opts: Options): Handle
	local remote = getRemote()
	remote:SetAttribute("CannonSpeed", CANNON_SPEED)
	remote:SetAttribute("CannonGravity", CANNON_GRAVITY)
	remote:SetAttribute("SpearSpeed", SPEAR_SPEED)
	remote:SetAttribute("SpearGravity", SPEAR_GRAVITY)
	remote:SetAttribute("ArcYaw", math.deg(ARC_YAW))
	remote:SetAttribute("PitchMin", math.deg(PITCH_MIN))
	remote:SetAttribute("PitchMax", math.deg(PITCH_MAX))
	remote:SetAttribute("WaterY", opts.waterY)

	local projectileFolder = Instance.new("Folder")
	projectileFolder.Name = "Projectiles"
	projectileFolder.Parent = opts.folder

	local crewOf: { [Player]: number } = {}
	local roleOf: { [Player]: string } = {}
	local cannons: { Cannon } = {}
	local cannonBySeat: { [BasePart]: Cannon } = {}
	local cannonsByCrew: { [number]: { Cannon } } = {}
	local carried: { [Player]: BasePart } = {}
	local spears: { [Player]: Tool } = {}
	local lastSpear: { [Player]: number } = {}
	local lastEvent: { [Player]: number } = {}
	local projectiles: { Projectile } = {}
	local connections: { RBXScriptConnection } = {}
	local locked = true
	local nextAttr = 0

	local function fx(kind: string, pos: Vector3)
		remote:FireAllClients(kind, pos)
	end

	local function setAttr(player: Player, name: string, value: any)
		if player:GetAttribute(name) ~= value then
			player:SetAttribute(name, value)
		end
	end

	local function shipOf(player: Player): Ship.Ship?
		local index = crewOf[player]
		local crew = index and opts.crews[index]
		return crew and crew.ship
	end

	local function equipSpear(player: Player)
		local tool = spears[player]
		local humanoid = getHumanoid(player)
		if tool and humanoid and humanoid.Health > 0 and tool.Parent then
			humanoid:EquipTool(tool)
		end
	end

	local function dropCarried(player: Player)
		local ball = carried[player]
		if ball then
			ball:Destroy()
			carried[player] = nil
		end
		setAttr(player, "NavalCarry", nil)
	end

	-- ===== projectiles =====
	local function removeProjectile(i: number)
		local p = table.remove(projectiles, i)
		if p then
			p.part:Destroy()
		end
	end

	local function launch(kind: string, from: Vector3, dir: Vector3, crewIndex: number, exclude: { Instance })
		if #projectiles >= MAX_PROJECTILES then
			removeProjectile(1)
		end
		local part: BasePart
		if kind == "ball" then
			local ball = Instance.new("Part")
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.one * 1.2
			ball.Color = IRON
			ball.Material = Enum.Material.Metal
			part = ball
		else
			local spear = Instance.new("Part")
			spear.Size = Vector3.new(0.3, 0.3, 5)
			spear.Color = SPEAR_WOOD
			spear.Material = Enum.Material.Wood
			part = spear
		end
		part.Name = if kind == "ball" then "Cannonball" else "ThrownSpear"
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.CFrame = CFrame.lookAt(from, from + dir)
		part.Parent = projectileFolder

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local skip = table.clone(exclude)
		table.insert(skip, projectileFolder)
		local extra = opts.extraExclude and opts.extraExclude[crewIndex]
		if extra then
			table.insert(skip, extra)
		end
		params.FilterDescendantsInstances = skip
		params.IgnoreWater = true

		local speed = if kind == "ball" then CANNON_SPEED else SPEAR_SPEED
		table.insert(projectiles, {
			part = part,
			pos = from,
			vel = dir * speed,
			gravity = if kind == "ball" then CANNON_GRAVITY else SPEAR_GRAVITY,
			radius = if kind == "ball" then CANNON_RADIUS else SPEAR_RADIUS,
			born = os.clock(),
			kind = kind,
			crewIndex = crewIndex,
			params = params,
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

	local function onHit(p: Projectile, result: RaycastResult)
		local inst = result.Instance
		local model = inst:FindFirstAncestorWhichIsA("Model")
		local player = model and TestBots.playerFromCharacter(model)
		if player then
			if opts.isAlive(player) and crewOf[player] ~= p.crewIndex then
				if p.kind == "ball" then
					knockback(player, p.vel, CANNON_KNOCK, CANNON_LIFT)
				else
					knockback(player, p.vel, SPEAR_KNOCK, SPEAR_LIFT)
				end
				fx("Hit", result.Position)
			end
			return
		end
		local botCrew = model and model:GetAttribute("NavalBotCrew")
		if model and type(botCrew) == "number" then
			if botCrew ~= p.crewIndex and opts.onBotHit then
				if p.kind == "ball" then
					opts.onBotHit(model, p.vel, CANNON_KNOCK, CANNON_LIFT)
				else
					opts.onBotHit(model, p.vel, SPEAR_KNOCK, SPEAR_LIFT)
				end
				fx("Hit", result.Position)
			end
			return
		end
		local index = model and model:GetAttribute("NavalShip")
		if type(index) == "number" and index ~= p.crewIndex then
			local crew = opts.crews[index]
			if crew and p.kind == "ball" then
				fx("Crack", result.Position)
				if Ship.damage(crew.ship, CANNON_DAMAGE) then
					opts.onSunk(index, p.crewIndex)
				end
				return
			end
		end
		fx(if p.kind == "ball" then "Crack" else "Hit", result.Position)
	end

	local function stepProjectiles(dt: number, now: number)
		for i = #projectiles, 1, -1 do
			local p = projectiles[i]
			local newVel = p.vel - Vector3.new(0, p.gravity * dt, 0)
			local delta = (p.vel + newVel) * 0.5 * dt
			local result = workspace:Spherecast(p.pos, p.radius, delta, p.params)
			if result then
				onHit(p, result)
				removeProjectile(i)
			else
				p.pos += delta
				p.vel = newVel
				if p.pos.Y <= opts.waterY then
					fx("Splash", Vector3.new(p.pos.X, opts.waterY, p.pos.Z))
					removeProjectile(i)
				elseif now - p.born > PROJECTILE_LIFE then
					removeProjectile(i)
				else
					p.part.CFrame = CFrame.lookAt(p.pos, p.pos + newVel)
				end
			end
		end
	end

	-- ===== actions =====
	local function seatedCannon(player: Player): Cannon?
		local humanoid = getHumanoid(player)
		local seat = humanoid and humanoid.SeatPart
		local cannon = seat and cannonBySeat[seat]
		if cannon and cannon.crewIndex == crewOf[player] and not cannon.ship.sinking then
			return cannon
		end
		return nil
	end

	local function fire(player: Player, aim: Vector3)
		local cannon = seatedCannon(player)
		if not cannon or not cannon.loaded then
			return
		end
		local dir = clampAim(cannon, aim)
		cannon.loaded = false
		cannon.firedAt = os.clock()
		local from = cannon.barrel.Position + Vector3.new(dir.X, 0, dir.Z).Unit * 2.2
		local exclude: { Instance } = { cannon.ship.model }
		if player.Character then
			table.insert(exclude, player.Character)
		end
		launch("ball", from, dir, cannon.crewIndex, exclude)
		fx("Boom", from)
	end

	local function loadersLeft(index: number): number
		local count = 0
		local crew = opts.crews[index]
		for _, player in ipairs(crew.players) do
			if roleOf[player] == "Loader" and opts.isAlive(player) then
				count += 1
			end
		end
		if opts.botLoaders then
			count += opts.botLoaders(index)
		end
		return count
	end

	local function selfLoad(player: Player)
		local cannon = seatedCannon(player)
		if
			not cannon
			or cannon.loaded
			or cannon.selfLoadEnd
			or os.clock() - cannon.firedAt < CANNON_COOL
			or loadersLeft(cannon.crewIndex) > 0
		then
			return
		end
		cannon.selfLoadEnd = os.clock() + SELF_LOAD_TIME
		cannon.selfLoader = player
		setAttr(player, "NavalReloadEnd", workspace:GetServerTimeNow() + SELF_LOAD_TIME)
	end

	local function throwSpear(player: Player, aim: Vector3)
		local character = player.Character
		local tool = spears[player]
		local head = character and character:FindFirstChild("Head")
		if
			not (tool and character and tool.Parent == character and head and head:IsA("BasePart"))
			or carried[player]
			or roleOf[player] ~= "Loader"
		then
			return
		end
		local now = os.clock()
		if lastSpear[player] and now - lastSpear[player] < SPEAR_COOLDOWN then
			return
		end
		lastSpear[player] = now
		local from = head.Position + Vector3.new(0, 1, 0) + aim * 2
		local ship = shipOf(player)
		local exclude: { Instance } = { character }
		if ship then
			table.insert(exclude, ship.model)
		end
		launch("spear", from, aim, crewOf[player], exclude)
		-- the spear in the hand disappears until it's ready again
		local handle = tool:FindFirstChild("Handle")
		local tip = tool:FindFirstChild("Tip")
		for _, part in ipairs({ handle, tip }) do
			if part and part:IsA("BasePart") then
				part.Transparency = 1
				task.delay(SPEAR_COOLDOWN, function()
					if part.Parent then
						part.Transparency = 0
					end
				end)
			end
		end
	end

	table.insert(
		connections,
		remote.OnServerEvent:Connect(function(player: Player, action: any, aim: any)
			if locked or not crewOf[player] or not opts.isAlive(player) then
				return
			end
			local now = os.clock()
			if lastEvent[player] and now - lastEvent[player] < MIN_EVENT_GAP then
				return
			end
			lastEvent[player] = now
			if action == "Fire" then
				local dir = validAim(aim)
				if dir then
					fire(player, dir)
				end
			elseif action == "Spear" then
				local dir = validAim(aim)
				if dir then
					throwSpear(player, dir)
				end
			elseif action == "SelfLoad" then
				selfLoad(player)
			end
		end)
	)

	-- ===== crews, prompts and tools =====
	for index, crew in ipairs(opts.crews) do
		for _, player in ipairs(crew.players) do
			crewOf[player] = index
			local role = crew.roles[player] or "Loader"
			roleOf[player] = role
			player:SetAttribute("NavalRole", role)
			player:SetAttribute("NavalShip", index)
			if role == "Loader" then
				local tool = makeSpear()
				local backpack = player:FindFirstChildOfClass("Backpack")
				tool.Parent = backpack or player.Character
				spears[player] = tool
				equipSpear(player)
			end
		end

		local ship = crew.ship
		for i, seat in ipairs(ship.gunSeats) do
			local cannon: Cannon = {
				crewIndex = index,
				ship = ship,
				seat = seat,
				barrel = ship.barrels[i],
				side = ship.sides[i],
				loaded = true, -- each cannon starts with a ball in it
				firedAt = -math.huge,
				selfLoadEnd = nil,
				selfLoader = nil,
				prompt = nil,
			}
			table.insert(cannons, cannon)
			cannonBySeat[seat] = cannon
			cannonsByCrew[index] = cannonsByCrew[index] or {}
			table.insert(cannonsByCrew[index], cannon)

			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "LoadPrompt"
			prompt.ActionText = "Load cannon"
			prompt.ObjectText = "Cannon"
			prompt.HoldDuration = 0.6
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.KeyboardKeyCode = Enum.KeyCode.F
			prompt:SetAttribute("NavalShip", index)
			prompt:SetAttribute("NavalFor", "Carry")
			prompt.Parent = cannon.barrel
			cannon.prompt = prompt
			table.insert(
				connections,
				prompt.Triggered:Connect(function(player: Player)
					if
						locked
						or crewOf[player] ~= index
						or not carried[player]
						or cannon.loaded
						or ship.sinking
						or not opts.isAlive(player)
						or os.clock() - cannon.firedAt < CANNON_COOL
					then
						return
					end
					dropCarried(player)
					cannon.loaded = true
					equipSpear(player)
				end)
			)
		end

		local cratePrompt = Instance.new("ProximityPrompt")
		cratePrompt.Name = "CratePrompt"
		cratePrompt.ActionText = "Take cannonball"
		cratePrompt.ObjectText = "Cannonballs"
		cratePrompt.HoldDuration = 0.3
		cratePrompt.MaxActivationDistance = 9
		cratePrompt.RequiresLineOfSight = false
		cratePrompt.KeyboardKeyCode = Enum.KeyCode.F
		cratePrompt:SetAttribute("NavalShip", index)
		cratePrompt:SetAttribute("NavalFor", "Loader")
		cratePrompt.Parent = ship.crate
		table.insert(
			connections,
			cratePrompt.Triggered:Connect(function(player: Player)
				if
					locked
					or crewOf[player] ~= index
					or roleOf[player] ~= "Loader"
					or carried[player]
					or ship.sinking
					or not opts.isAlive(player)
				then
					return
				end
				local character = player.Character
				local hand = character
					and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
				if not (hand and hand:IsA("BasePart")) then
					return
				end
				local humanoid = getHumanoid(player)
				if humanoid then
					humanoid:UnequipTools()
				end
				local ball = Instance.new("Part")
				ball.Name = "CarriedCannonball"
				ball.Shape = Enum.PartType.Ball
				ball.Size = Vector3.one * 1.1
				ball.Color = IRON
				ball.Material = Enum.Material.Metal
				ball.CanCollide = false
				ball.CanTouch = false
				ball.CanQuery = false
				ball.Massless = true
				ball.CFrame = hand.CFrame * CFrame.new(0, -hand.Size.Y / 2 - 0.4, 0)
				ball.Parent = character
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = hand
				weld.Part1 = ball
				weld.Parent = ball
				carried[player] = ball
				setAttr(player, "NavalCarry", true)
			end)
		)
	end

	-- ===== per frame =====
	local function step(dt: number, now: number, isLocked: boolean)
		locked = isLocked
		stepProjectiles(dt, now)

		for _, cannon in ipairs(cannons) do
			local prompt = cannon.prompt
			if prompt and prompt:GetAttribute("NavalLoaded") ~= cannon.loaded then
				prompt:SetAttribute("NavalLoaded", cannon.loaded) -- the client hides Load on loaded cannons
			end
			local finish = cannon.selfLoadEnd
			if finish then
				local loader = cannon.selfLoader
				local humanoid = loader and getHumanoid(loader)
				if not (humanoid and humanoid.SeatPart == cannon.seat) or cannon.ship.sinking then
					cannon.selfLoadEnd = nil
					cannon.selfLoader = nil
					if loader then
						setAttr(loader, "NavalReloadEnd", nil)
					end
				elseif now >= finish then
					cannon.loaded = true
					cannon.selfLoadEnd = nil
					cannon.selfLoader = nil
					if loader then
						setAttr(loader, "NavalReloadEnd", nil)
					end
				end
			end
		end

		-- what each crew member's screen should show (a few times a second is plenty)
		if now >= nextAttr then
			nextAttr = now + 0.2
			for index, crew in ipairs(opts.crews) do
				local noLoaders = loadersLeft(index) == 0
				for _, player in ipairs(crew.players) do
					if opts.isAlive(player) then
						local cannon = seatedCannon(player)
						setAttr(player, "NavalGun", if cannon then cannon.side else nil)
						setAttr(player, "NavalLoaded", if cannon then cannon.loaded else nil)
						setAttr(player, "NavalSelfLoad", if cannon then noLoaders else nil)
					else
						dropCarried(player)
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
		for player in pairs(crewOf) do
			dropCarried(player)
			local tool = spears[player]
			if tool then
				tool:Destroy()
			end
			for _, name in ipairs(ATTRIBUTES) do
				player:SetAttribute(name, nil)
			end
		end
	end

	-- ===== bots (Bots.luau calls these on the server; same rules as players) =====
	local function botCannon(index: number, gunIndex: number): Cannon?
		local list = cannonsByCrew[index]
		return list and list[gunIndex]
	end

	local bot: BotApi = {
		gun = function(index: number, gunIndex: number): (boolean, boolean)
			local cannon = botCannon(index, gunIndex)
			if not cannon or cannon.ship.sinking then
				return false, false
			end
			return cannon.loaded, not cannon.loaded and os.clock() - cannon.firedAt >= CANNON_COOL
		end,
		fire = function(index: number, gunIndex: number, aim: Vector3): boolean
			local cannon = botCannon(index, gunIndex)
			local dir = validAim(aim)
			-- a player sitting at this cannon has it, not the bot
			if locked or not cannon or not dir or not cannon.loaded or cannon.ship.sinking or cannon.seat.Occupant then
				return false
			end
			local shot = clampAim(cannon, dir)
			cannon.loaded = false
			cannon.firedAt = os.clock()
			local from = cannon.barrel.Position + Vector3.new(shot.X, 0, shot.Z).Unit * 2.2
			launch("ball", from, shot, index, { cannon.ship.model })
			fx("Boom", from)
			return true
		end,
		load = function(index: number, gunIndex: number): boolean
			local cannon = botCannon(index, gunIndex)
			if
				locked
				or not cannon
				or cannon.loaded
				or cannon.ship.sinking
				or os.clock() - cannon.firedAt < CANNON_COOL
			then
				return false
			end
			cannon.loaded = true
			return true
		end,
		spear = function(index: number, from: Vector3, aim: Vector3)
			local dir = validAim(aim)
			local crew = opts.crews[index]
			if locked or not dir or not crew or crew.ship.sinking then
				return
			end
			launch("spear", from, dir, index, { crew.ship.model })
		end,
		isLocked = function(): boolean
			return locked
		end,
		loadersLeft = loadersLeft,
	}

	return { step = step, stop = stop, bot = bot }
end

return Combat
