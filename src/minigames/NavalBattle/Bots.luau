--!strict
-- Bots (ModuleScript inside NavalBattle)
-- Crew bots fill the cannons no player took, so both ships always fight.
--
-- Kept cheap (up to 14 bots):
-- - a bot is 3 massless, non-colliding parts welded to its ship (no Humanoid, no pathfinding)
-- - the AI thinks TICK times a second
-- Bot gunners use the same cannon rules as players (Combat.luau bot API): the cannon turns at its swivel speed and
-- reloads in its own time; the bot's figure walks the reload drill (Cannon.luau moves it through gun.crewWeld).
-- A bot steps aside when a player sits down at its cannon, and stays aside while that player reloads.
-- A ship with players aboard also gets a bot carpenter in the lower deck, with a few planks for the holes.
-- A cannonball knocks a bot flat for a few seconds. The kraken's arm throws it overboard and it is out.
-- Bots never count as players.
--
-- ServerStorage attributes (read at the start of each battle):
--   NavalBots = false        no bots (default: on)
--   NavalBotSkill = "Easy" | "Medium" | "Hard" (default "Medium")

local Debris = game:GetService("Debris")
local ServerStorage = game:GetService("ServerStorage")

local Carpentry = require(script.Parent.Carpentry)
local Combat = require(script.Parent.Combat)
local Ship = require(script.Parent.Ship)

local Bots = {}

local TICK = 0.2 -- seconds between AI decisions (5 Hz)
local SEAT_Y = 2.2 -- torso height above a seat
local CANNON_RANGE = 240
local REMOVE_AFTER = 3 -- seconds a knocked-off bot falls before it is removed
local HOLD_FIRE = 8 -- bot gunners don't fire for this long after the battle starts
local STEP_ASIDE = CFrame.new(0, 0, 3) -- where a bot stands while a player uses its cannon
local STUN_TIME = 7 -- seconds a bot lies flat after a cannonball hit
local FLAT = CFrame.new(0, -1.4, 1.6) * CFrame.Angles(math.rad(80), 0, 0)
local WALK_SPEED = 8
local CARPENTER_HOME = CFrame.new(0, Ship.LOWER_Y + 3, -4)

local SKIN = Color3.fromRGB(234, 184, 146)
local LEGS = Color3.fromRGB(60, 50, 40)

type Skill = {
	miss: number, -- aim error at the target, studs either way
	reactMin: number, -- seconds after a shot before the gunner lays the cannon again
	reactMax: number,
	lead: number, -- how much of a moving ship's travel the gunner allows for (0..1)
	noise: number,
	work: number, -- seconds a carpenter needs to nail a plank over a hole
}

local SKILLS: { [string]: Skill } = {
	Easy = { miss = 9, reactMin = 3, reactMax = 7, lead = 0.3, noise = 3, work = 9 },
	Medium = { miss = 5, reactMin = 1.5, reactMax = 4, lead = 0.7, noise = 1.5, work = 6 },
	Hard = { miss = 1.5, reactMin = 0.3, reactMax = 1, lead = 1, noise = 0.4, work = 4 },
}

export type CrewSlots = {
	ship: Ship.Ship,
	team: Ship.Team,
	helm: boolean, -- a bot stands at the helm
	guns: { [number]: boolean }, -- cannon numbers a bot crews
	carpenter: boolean,
}

export type Options = {
	crews: { CrewSlots },
	folder: Instance,
}

type Bot = {
	crew: number,
	role: string, -- "Helmsman" | "Gunner" | "Carpenter"
	gunIndex: number,
	model: Model,
	torso: BasePart,
	weld: Weld,
	alive: boolean,
	home: CFrame, -- weld C0 (hull space) of its station
	aside: boolean,
	nextAct: number,
	noise: Vector2?,
	aim: Vector3?, -- the point on the enemy ship (in its hull space) this gunner is laying on
	downUntil: number?, -- knocked flat by a cannonball until this time
	job: Ship.Breach?,
	walkFrom: CFrame?,
	walkTo: CFrame?,
	walkStart: number,
	walkEnd: number,
	workEnd: number?,
	planks: number,
}

export type Handle = {
	attach: (api: Combat.BotApi) -> (),
	step: (now: number) -> (),
	stop: () -> (),
	aliveCount: (index: number) -> number,
	folders: { [number]: Instance },
	onHit: (model: Model, dir: Vector3, push: number, lift: number) -> (),
	-- a cannonball: the bot is knocked flat for a few seconds, not lost
	stun: (model: Model) -> (),
	count: () -> number,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- direction to fire at `speed` under `gravity` from `from` to land on `to` (the flatter of the two arcs)
local function solve(from: Vector3, to: Vector3, speed: number, gravity: number): Vector3?
	local delta = to - from
	local across = flat(delta)
	local d = across.Magnitude
	if d < 1 then
		return nil
	end
	local h = delta.Y
	local v2 = speed * speed
	local disc = v2 * v2 - gravity * (gravity * d * d + 2 * h * v2)
	if disc < 0 then
		return nil
	end
	local pitch = math.atan((v2 - math.sqrt(disc)) / (gravity * d))
	local dir = across / d
	return dir * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)
end

local function readSettings(): (boolean, Skill)
	local enabled = ServerStorage:GetAttribute("NavalBots") ~= false
	local name = ServerStorage:GetAttribute("NavalBotSkill")
	local skill = SKILLS[if type(name) == "string" then name else "Medium"] or SKILLS.Medium
	return enabled, skill
end

function Bots.enabled(): boolean
	return (readSettings())
end

local function newPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true -- cannonballs and swords can hit it
	part.Massless = true
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function buildRig(
	team: Ship.Team,
	role: string,
	crewIndex: number,
	cf: CFrame,
	parent: Instance
): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "Bot"
	model:SetAttribute("NavalBotCrew", crewIndex)
	local torso = newPart("Torso", Vector3.new(2, 2, 1), team.color, model)
	torso.CFrame = cf
	local head = newPart("Head", Vector3.new(1.3, 1.3, 1.3), SKIN, model)
	head.Shape = Enum.PartType.Ball
	local legs = newPart("Legs", Vector3.new(1.8, 2, 0.9), LEGS, model)
	head.CFrame = torso.CFrame * CFrame.new(0, 1.65, 0)
	legs.CFrame = torso.CFrame * CFrame.new(0, -2, 0)
	for _, part in ipairs({ head, legs }) do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = torso
		weld.Part1 = part
		weld.Parent = part
	end
	model.PrimaryPart = torso

	local tag = Instance.new("BillboardGui")
	tag.Name = "BotTag"
	tag.Size = UDim2.fromOffset(120, 18)
	tag.StudsOffset = Vector3.new(0, 1.6, 0)
	tag.MaxDistance = 80
	tag.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = team.color
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "Bot " .. role
	label.Parent = tag
	tag.Parent = head

	model.Parent = parent
	return model, torso
end

function Bots.start(opts: Options): Handle
	local _, skill = readSettings()
	local rng = Random.new()
	local api: Combat.BotApi? = nil
	local bots: { Bot } = {}
	local byModel: { [Model]: Bot } = {}
	local folders: { [number]: Instance } = {}
	local nextTick = 0
	local holdUntil: number? = nil -- set on the first tick after the start countdown

	-- ===== spawn =====
	for index, crew in ipairs(opts.crews) do
		local ship = crew.ship
		local crewFolder = Instance.new("Folder")
		crewFolder.Name = "Bots_" .. crew.team.name
		crewFolder.Parent = opts.folder
		folders[index] = crewFolder
		local root = ship.root

		local function addBot(role: string, gunIndex: number, home: CFrame)
			local model, torso = buildRig(crew.team, role, index, root.CFrame * home, crewFolder)
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = torso
			weld.C0 = home
			weld.Parent = torso
			local gun = ship.guns[gunIndex]
			if gun then
				gun.crewWeld = weld
				gun.crewHome = home
			end
			local bot: Bot = {
				crew = index,
				role = role,
				gunIndex = gunIndex,
				model = model,
				torso = torso,
				weld = weld,
				alive = true,
				home = home,
				aside = false,
				nextAct = 0,
				aim = nil,
				downUntil = nil,
				walkStart = 0,
				walkEnd = 0,
				planks = if role == "Carpenter" then Carpentry.PLANKS else 0,
			}
			table.insert(bots, bot)
			byModel[model] = bot
		end

		local function seatHome(seat: BasePart): CFrame
			return root.CFrame:ToObjectSpace(seat.CFrame) * CFrame.new(0, SEAT_Y, 0)
		end
		if crew.helm then
			addBot("Helmsman", 0, seatHome(ship.helm))
		end
		for gunIndex, seat in ipairs(ship.gunSeats) do
			if crew.guns[gunIndex] then
				addBot("Gunner", gunIndex, seatHome(seat))
			end
		end
		if crew.carpenter then
			addBot("Carpenter", 0, CARPENTER_HOME)
		end
	end

	-- hands the bot's figure to the cannon's reload drill, or takes it back (stunned, aside, gone)
	local function setDrill(bot: Bot, on: boolean)
		local gun = opts.crews[bot.crew].ship.guns[bot.gunIndex]
		if gun then
			gun.crewWeld = if on then bot.weld else nil
			gun.crewHome = if on then bot.home else nil
		end
	end

	local function remove(bot: Bot)
		if not bot.alive then
			return
		end
		setDrill(bot, false)
		bot.alive = false
		byModel[bot.model] = nil
	end

	local function enemyShip(index: number): Ship.Ship?
		for other, crew in ipairs(opts.crews) do
			local ship = crew.ship
			if other ~= index and not ship.sinking and not ship.sunk and ship.root.Parent then
				return ship
			end
		end
		return nil
	end

	-- ===== roles =====
	local function standBy(bot: Bot, seat: BasePart)
		-- make room for a player who takes this station (and who keeps it while reloading)
		local aside = (seat :: any).Occupant ~= nil or seat:GetAttribute("NavalBusy") == true
		if aside ~= bot.aside then
			bot.aside = aside
			setDrill(bot, not aside)
			bot.weld.C0 = if aside then bot.home * STEP_ASIDE else bot.home
		end
	end

	local function gunnerThink(bot: Bot, a: Combat.BotApi, now: number)
		local ship = opts.crews[bot.crew].ship
		local gun = ship.guns[bot.gunIndex]
		if not gun or gun.destroyed then
			return
		end
		standBy(bot, gun.seat)
		if bot.aside or not a.gun(bot.crew, bot.gunIndex) then
			return
		end
		if now < bot.nextAct or now < (holdUntil or math.huge) then
			return
		end
		local enemy = enemyShip(bot.crew)
		if not enemy then
			return
		end
		-- pick a point on the enemy ship: somewhere along the hull, at the waterline, the gun deck or the main deck
		local aim = bot.aim
		if not aim then
			local heights = { 1, 6.5, 6.5, 11.5, 16.5 }
			aim = Vector3.new(
				rng:NextNumber(-skill.miss, skill.miss),
				heights[rng:NextInteger(1, #heights)] + rng:NextNumber(-skill.miss, skill.miss) * 0.3,
				rng:NextNumber(-34, 24) + rng:NextNumber(-skill.miss, skill.miss)
			)
			bot.aim = aim
		end
		local from = ship.barrels[bot.gunIndex].Position
		local outward = flat(ship.root.CFrame.RightVector) * ship.sides[bot.gunIndex]
		if outward.Magnitude < 0.1 then
			return
		end
		outward = outward.Unit
		local target = enemy.root.CFrame:PointToWorldSpace(aim :: Vector3)
		local dist = (target - from).Magnitude
		if dist > CANNON_RANGE then
			return
		end
		-- both ships move: allow for the enemy's travel relative to this ship while the ball flies
		target += (Ship.velocity(enemy) - Ship.velocity(ship)) * (dist / Combat.CANNON_SPEED) * skill.lead
		local across = flat(target - from)
		if across.Magnitude < 1 then
			return
		end
		local yaw = math.atan2(outward:Cross(across.Unit).Y, outward:Dot(across.Unit))
		if math.abs(yaw) > Combat.ARC_YAW - math.rad(3) then
			bot.aim = nil -- that point does not bear: try another next time
			bot.noise = nil
			return
		end
		local dir = solve(from, target, Combat.CANNON_SPEED, Combat.CANNON_GRAVITY)
		if dir then
			local noise = bot.noise
			if not noise then
				noise = Vector2.new(
					rng:NextNumber(-skill.noise, skill.noise),
					rng:NextNumber(-skill.noise, skill.noise) * 0.5
				)
				bot.noise = noise
			end
			dir = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(noise.X)):VectorToWorldSpace(dir)
			local side = dir:Cross(Vector3.yAxis)
			if side.Magnitude > 0.01 then
				dir = CFrame.fromAxisAngle(side.Unit, math.rad(noise.Y)):VectorToWorldSpace(dir)
			end
		end
		if dir and a.fire(bot.crew, bot.gunIndex, dir) then
			bot.aim = nil
			bot.noise = nil
			bot.nextAct = now + Combat.RELOAD_TIME + rng:NextNumber(skill.reactMin, skill.reactMax)
		end
	end

	local function dropJob(bot: Bot)
		bot.job = nil
		bot.walkTo = nil
		bot.workEnd = nil
	end

	local function carpenterThink(bot: Bot, ship: Ship.Ship, now: number)
		local job = bot.job
		if job and not table.find(ship.breaches, job) then
			dropJob(bot)
			bot.weld.C0 = bot.home
			job = nil
		end
		if job then
			if bot.workEnd and now >= bot.workEnd then
				Ship.patch(ship, job)
				bot.planks -= 1
				dropJob(bot)
				bot.weld.C0 = bot.home
				bot.nextAct = now + rng:NextNumber(skill.reactMin, skill.reactMax)
			end
			return
		end
		if bot.planks <= 0 or #ship.breaches == 0 then
			bot.nextAct = math.max(bot.nextAct, now + rng:NextNumber(skill.reactMin, skill.reactMax))
			return
		end
		if now < bot.nextAct then
			return
		end
		local holes: { Carpentry.Hole } = {}
		local spots: { CFrame } = {}
		for i, breach in ipairs(ship.breaches) do
			local anchor = ship.root.CFrame:ToObjectSpace(breach.anchor.CFrame)
			local inward = flat(anchor.LookVector)
			inward = if inward.Magnitude > 0.1 then inward.Unit else Vector3.zAxis
			local stand = Vector3.new(anchor.X, CARPENTER_HOME.Y, anchor.Z) + inward * 1.5
			spots[i] = CFrame.lookAt(stand, Vector3.new(anchor.X, stand.Y, anchor.Z))
			holes[i] = { row = breach.row, x = anchor.X, z = anchor.Z }
		end
		local i = Carpentry.pick(holes, bot.home.X, bot.home.Z)
		if not i then
			return
		end
		local to = spots[i]
		bot.job = ship.breaches[i]
		bot.walkFrom = bot.weld.C0
		bot.walkTo = to
		bot.walkStart = now
		bot.walkEnd = now + (to.Position - bot.home.Position).Magnitude / WALK_SPEED
		bot.workEnd = bot.walkEnd + skill.work
		bot.home = to
	end

	local function moveCarpenter(bot: Bot, now: number)
		local from, to = bot.walkFrom, bot.walkTo
		if not from or not to or bot.downUntil then
			return
		end
		if now < bot.walkEnd then
			local t = (now - bot.walkStart) / math.max(bot.walkEnd - bot.walkStart, 0.01)
			bot.weld.C0 = from:Lerp(to, math.clamp(t, 0, 1)) * CFrame.new(0, math.abs(math.sin(now * 9)) * 0.3, 0)
		else
			bot.weld.C0 = to * CFrame.Angles(-math.rad(15 + 12 * math.abs(math.sin(now * 7))), 0, 0)
		end
	end

	-- ===== handle =====
	local function step(now: number)
		for _, bot in ipairs(bots) do
			if bot.alive and bot.role == "Carpenter" then
				moveCarpenter(bot, now)
			end
		end
		if now < nextTick then
			return
		end
		nextTick = now + TICK
		local a = api
		if a and not holdUntil and not a.isLocked() then
			holdUntil = now + HOLD_FIRE
		end
		for _, bot in ipairs(bots) do
			if bot.alive then
				local ship = opts.crews[bot.crew].ship
				if ship.sunk or not ship.root.Parent or not bot.torso.Parent then
					remove(bot)
					bot.model:Destroy()
				elseif bot.downUntil then
					if now >= bot.downUntil then
						bot.downUntil = nil
						setDrill(bot, not bot.aside)
						bot.weld.C0 = if bot.aside then bot.home * STEP_ASIDE else bot.home
					end
				elseif not ship.sinking then
					if bot.role == "Helmsman" then
						standBy(bot, ship.helm)
					elseif bot.role == "Carpenter" then
						if a and not a.isLocked() then
							carpenterThink(bot, ship, now)
						end
					elseif a and not a.isLocked() then
						gunnerThink(bot, a, now)
					end
				end
			end
		end
	end

	local function onHit(model: Model, dir: Vector3, push: number, lift: number)
		local bot = byModel[model]
		if not bot or not bot.alive then
			return
		end
		remove(bot)
		-- knocked overboard: unweld, fling, remove
		bot.weld:Destroy()
		bot.torso.Massless = false
		local across = flat(dir)
		across = if across.Magnitude > 0.01 then across.Unit else Vector3.zero
		pcall(function()
			bot.torso:SetNetworkOwner(nil)
		end)
		bot.torso.AssemblyLinearVelocity = across * push + Vector3.new(0, lift, 0)
		bot.torso.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4))
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") then
				part.CanQuery = false
			end
		end
		Debris:AddItem(model, REMOVE_AFTER)
	end

	local function stun(model: Model)
		local bot = byModel[model]
		if not bot or not bot.alive then
			return
		end
		local now = os.clock()
		local from, to = bot.walkFrom, bot.walkTo
		if from and to and now < bot.walkEnd then
			local t = (now - bot.walkStart) / math.max(bot.walkEnd - bot.walkStart, 0.01)
			bot.home = from:Lerp(to, math.clamp(t, 0, 1))
		end
		bot.downUntil = now + STUN_TIME
		bot.aim = nil
		if bot.job then
			dropJob(bot)
		end
		setDrill(bot, false)
		bot.weld.C0 = bot.home * FLAT
	end

	local function aliveCount(index: number): number
		local n = 0
		for _, bot in ipairs(bots) do
			if bot.alive and bot.crew == index then
				n += 1
			end
		end
		return n
	end

	local function count(): number
		local n = 0
		for _, bot in ipairs(bots) do
			if bot.alive then
				n += 1
			end
		end
		return n
	end

	local function stop()
		for _, bot in ipairs(bots) do
			remove(bot)
		end
		for _, f in pairs(folders) do
			f:Destroy()
		end
		table.clear(bots)
	end

	return {
		attach = function(a: Combat.BotApi)
			api = a
		end,
		step = step,
		stop = stop,
		aliveCount = aliveCount,
		folders = folders,
		onHit = onHit,
		stun = stun,
		count = count,
	}
end

return Bots
