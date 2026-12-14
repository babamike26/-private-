--!strict
-- Bots (ModuleScript inside NavalBattle)
-- Crew bots fill every empty role so all ships sail full: helmsman, 2 gunners, 2 loaders.
--
-- Kept cheap for up to 18 bots:
-- - a bot is 3 massless, non-colliding parts welded to its ship (no Humanoid, no pathfinding)
-- - loaders "walk" by tweening their weld along the deck
-- - the AI thinks TICK times a second
-- Bots use the same cannon, loading and spear rules as players (Combat.luau bot API).
-- A bot knocked overboard is out (it falls and is removed). Bots never count as players: they can't win,
-- and a ship crewed only by bots can't win the round either.
--
-- ServerStorage attributes (read at the start of each battle):
--   NavalBots = false        no bots (default: on)
--   NavalBotSkill = "Easy" | "Medium" | "Hard" (default "Medium")

local Debris = game:GetService("Debris")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Combat = require(script.Parent.Combat)
local Ship = require(script.Parent.Ship)

local Bots = {}

local TICK = 0.2 -- seconds between AI decisions (5 Hz)
local TORSO_Y = 4.5 -- torso height above the hull centre when standing on deck
local SEAT_Y = 2.2 -- torso height above a seat
local SPEAR_RANGE = 80
local CANNON_RANGE = 260
local WALL_TURN = 40 -- studs inside the edge where the helmsman turns back toward the middle
local REMOVE_AFTER = 3 -- seconds a knocked-off bot falls before it is removed
local HOLD_FIRE = 20 -- bot gunners don't fire for this long after the battle starts
local FIRE_SLOWDOWN = 2 -- bot gunners wait this many times longer between shots (half the old rate)
local STANDOFF = 110 -- bot helmsmen stop closing in at this distance and sail alongside (broadside) instead of ramming
local AVOID = 60 -- an enemy this close and ahead: bot helmsmen turn away hard
local PREFERRED_WEIGHT = 0.25 -- a gunner's own target ship counts as 4x closer than it is
local STANDOFF_THROTTLE = 0.55 -- share of full speed while sailing alongside an enemy

local SKIN = Color3.fromRGB(234, 184, 146)
local LEGS = Color3.fromRGB(60, 50, 40)

type Skill = {
	yaw: number, -- aim error, degrees either way
	pitch: number,
	reactMin: number, -- seconds before firing again
	reactMax: number,
	lead: number, -- how much of a moving ship's travel the gunner allows for (0..1)
	walk: number, -- loader speed, studs per second
	spear: number, -- spear cooldown multiplier
	throttle: number,
}

local SKILLS: { [string]: Skill } = {
	Easy = { yaw = 7, pitch = 3, reactMin = 1.6, reactMax = 3, lead = 0, walk = 9, spear = 2, throttle = 0.75 },
	Medium = {
		yaw = 6,
		pitch = 2.5,
		reactMin = 0.8,
		reactMax = 1.8,
		lead = 0.5,
		walk = 12,
		spear = 1.5,
		throttle = 1,
	},
	Hard = { yaw = 1.2, pitch = 0.6, reactMin = 0.3, reactMax = 0.8, lead = 1, walk = 15, spear = 1.1, throttle = 1 },
}

export type CrewSlots = {
	ship: Ship.Ship,
	team: Ship.Team,
	occupied: { [number]: boolean }, -- role slots taken by players (1 helm, 2-3 guns, 4-5 loaders)
}

export type Target = { root: BasePart, crew: number }

export type Options = {
	crews: { CrewSlots },
	center: Vector3,
	limit: number, -- ships are pushed back past this distance from the centre
	folder: Instance,
	playerTargets: () -> { Target }, -- alive players and their crew
}

type Bot = {
	crew: number,
	role: string, -- "Helmsman" | "Gunner" | "Loader"
	gunIndex: number,
	model: Model,
	torso: BasePart,
	weld: Weld,
	alive: boolean,
	home: CFrame, -- weld C0 (ship-local) of its station
	state: string, -- loaders: "idle" | "toCrate" | "toCannon" | "home"
	goalGun: number,
	moveEnd: number,
	tween: Tween?,
	ball: BasePart?,
	nextAct: number,
	selfLoadEnd: number?,
}

export type Handle = {
	attach: (api: Combat.BotApi) -> (),
	step: (now: number) -> (),
	stop: () -> (),
	loaders: (index: number) -> number,
	aliveCount: (index: number) -> number,
	folders: { [number]: Instance },
	onHit: (model: Model, dir: Vector3, push: number, lift: number) -> (),
	count: () -> number,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- direction to throw at `speed` under `gravity` from `from` to land on `to` (the flatter of the two arcs)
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

local function wobble(dir: Vector3, rng: Random, yawDeg: number, pitchDeg: number): Vector3
	local yaw = math.rad(rng:NextNumber(-yawDeg, yawDeg))
	local pitch = math.rad(rng:NextNumber(-pitchDeg, pitchDeg))
	local turned = CFrame.fromAxisAngle(Vector3.yAxis, yaw):VectorToWorldSpace(dir)
	local side = turned:Cross(Vector3.yAxis)
	if side.Magnitude < 0.01 then
		return turned
	end
	return CFrame.fromAxisAngle(side.Unit, pitch):VectorToWorldSpace(turned).Unit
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
	part.CanQuery = true -- cannonballs and spears can hit it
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
	local reserved: { [number]: { [number]: Bot } } = {}
	local nextTick = 0
	local holdUntil: number? = nil -- set on the first tick after the start countdown

	-- ===== spawn =====
	for index, crew in ipairs(opts.crews) do
		local ship = crew.ship
		local crewFolder = Instance.new("Folder")
		crewFolder.Name = "Bots_" .. crew.team.name
		crewFolder.Parent = opts.folder
		folders[index] = crewFolder
		reserved[index] = {}
		local root = ship.root
		for slot = 1, 5 do
			if not crew.occupied[slot] then
				local role = if slot == 1 then "Helmsman" elseif slot <= 3 then "Gunner" else "Loader"
				local home: CFrame
				if slot == 1 then
					home = root.CFrame:ToObjectSpace(ship.helm.CFrame) * CFrame.new(0, SEAT_Y, 0)
				elseif slot <= 3 then
					home = root.CFrame:ToObjectSpace(ship.gunSeats[slot - 1].CFrame) * CFrame.new(0, SEAT_Y, 0)
				else
					local spot = ship.standSpots[(slot - 4) % #ship.standSpots + 1]
					home = CFrame.new(spot.X, TORSO_Y, spot.Z)
				end
				local model, torso = buildRig(crew.team, role, index, root.CFrame * home, crewFolder)
				local weld = Instance.new("Weld")
				weld.Part0 = root
				weld.Part1 = torso
				weld.C0 = home
				weld.Parent = torso
				local bot: Bot = {
					crew = index,
					role = role,
					gunIndex = if role == "Gunner" then slot - 1 else 0,
					model = model,
					torso = torso,
					weld = weld,
					alive = true,
					home = home,
					state = "idle",
					goalGun = 0,
					moveEnd = 0,
					tween = nil,
					ball = nil,
					nextAct = 0,
					selfLoadEnd = nil,
				}
				table.insert(bots, bot)
				byModel[model] = bot
			end
		end
	end

	-- ===== helpers =====
	local function dropBall(bot: Bot)
		if bot.ball then
			bot.ball:Destroy()
			bot.ball = nil
		end
	end

	local function release(bot: Bot)
		local list = reserved[bot.crew]
		if list and bot.goalGun > 0 and list[bot.goalGun] == bot then
			list[bot.goalGun] = nil
		end
		bot.goalGun = 0
	end

	local function remove(bot: Bot)
		if not bot.alive then
			return
		end
		bot.alive = false
		release(bot)
		dropBall(bot)
		if bot.tween then
			bot.tween:Cancel()
		end
		if bot.role == "Helmsman" then
			local ship = opts.crews[bot.crew].ship
			ship.botThrottle = nil
			ship.botSteer = nil
		end
		byModel[bot.model] = nil
	end

	-- walk along the deck to a ship-local spot (the weld carries the bot with the ship)
	local function walkTo(bot: Bot, goal: CFrame, now: number)
		local from = bot.weld.C0.Position
		local to = goal.Position
		local dist = (to - from).Magnitude
		local look = if flat(to - from).Magnitude > 0.1
			then CFrame.lookAt(from, Vector3.new(to.X, from.Y, to.Z))
			else bot.weld.C0
		local target = CFrame.new(to) * (look - look.Position)
		bot.weld.C0 = CFrame.new(from) * (look - look.Position)
		local time = math.max(0.15, dist / skill.walk)
		if bot.tween then
			bot.tween:Cancel()
		end
		local tween = TweenService:Create(bot.weld, TweenInfo.new(time, Enum.EasingStyle.Linear), { C0 = target })
		tween:Play()
		bot.tween = tween
		bot.moveEnd = now + time
	end

	local function crateSpot(index: number): CFrame
		local ship = opts.crews[index].ship
		local p = ship.root.CFrame:PointToObjectSpace(ship.crate.Position)
		return CFrame.new(p.X + 2.2, TORSO_Y, p.Z)
	end

	local function cannonSpot(index: number, gunIndex: number): CFrame
		local ship = opts.crews[index].ship
		local p = ship.root.CFrame:PointToObjectSpace(ship.barrels[gunIndex].Position)
		local side = ship.sides[gunIndex]
		return CFrame.new(p.X - side * 1.8, TORSO_Y, p.Z + 1.8)
	end

	-- enemies a bot of crew `index` can aim at: ships, players and other bots
	local function enemies(index: number): { { pos: Vector3, vel: Vector3, isShip: boolean, crew: number } }
		local list = {}
		for other, crew in ipairs(opts.crews) do
			local ship = crew.ship
			if other ~= index and not ship.sinking and not ship.sunk and ship.root.Parent then
				table.insert(
					list,
					{
						pos = ship.root.Position + Vector3.new(0, 1, 0),
						vel = Ship.velocity(ship),
						isShip = true,
						crew = other,
					}
				)
			end
		end
		for _, t in ipairs(opts.playerTargets()) do
			if t.crew ~= index and t.root.Parent then
				table.insert(list, { pos = t.root.Position, vel = Vector3.zero, isShip = false, crew = t.crew })
			end
		end
		for _, other in ipairs(bots) do
			if other.alive and other.crew ~= index then
				table.insert(
					list,
					{ pos = other.torso.Position, vel = Vector3.zero, isShip = false, crew = other.crew }
				)
			end
		end
		return list
	end

	-- ===== roles =====
	local function steerHelm(bot: Bot)
		local ship = opts.crews[bot.crew].ship
		if ship.helm.Occupant then
			ship.botThrottle = nil -- a player took the helm
			return
		end
		local pos = ship.root.Position
		local best: Vector3? = nil
		local bestDist = math.huge
		for other, crew in ipairs(opts.crews) do
			local s = crew.ship
			if other ~= bot.crew and not s.sinking and not s.sunk and s.root.Parent then
				local d = (s.root.Position - pos).Magnitude
				if d < bestDist then
					best, bestDist = s.root.Position, d
				end
			end
		end
		local desired = flat((best or opts.center) - pos)
		local offset = flat(pos - opts.center)
		local forward = flat(ship.root.CFrame.LookVector)
		local throttle = skill.throttle
		if best and bestDist < STANDOFF and desired.Magnitude > 0.1 then
			-- close enough: turn side-on so the cannons bear, and ease off (two bots ramming head-on sink both ships)
			local side = Vector3.new(-desired.Z, 0, desired.X)
			desired = if side:Dot(forward) >= 0 then side else -side
			throttle = skill.throttle * STANDOFF_THROTTLE
			local toward = flat((best :: Vector3) - pos)
			if bestDist < AVOID and forward.Magnitude > 0.1 and forward.Unit:Dot(toward.Unit) > 0.2 then
				desired = -toward
				throttle = skill.throttle * 0.4
			end
		end
		if offset.Magnitude > opts.limit - WALL_TURN and forward:Dot(offset) > 0 then
			desired = -offset -- heading for the wall: turn back toward the middle
		end
		if desired.Magnitude < 0.1 or forward.Magnitude < 0.1 then
			ship.botThrottle = skill.throttle
			ship.botSteer = 0
			return
		end
		desired = desired.Unit
		forward = forward.Unit
		local angle = math.atan2(-forward:Cross(desired).Y, forward:Dot(desired)) -- + = target to starboard
		ship.botSteer = math.clamp(angle / math.rad(25), -1, 1)
		ship.botThrottle = throttle
	end

	local function gunnerThink(bot: Bot, a: Combat.BotApi, now: number)
		local ship = opts.crews[bot.crew].ship
		if ship.gunSeats[bot.gunIndex].Occupant then
			return -- a player sits at this cannon
		end
		local loaded, ready = a.gun(bot.crew, bot.gunIndex)
		if not loaded then
			-- nobody left to bring balls: load from the seat, slowly (like a player gunner)
			if bot.selfLoadEnd then
				if now >= bot.selfLoadEnd then
					bot.selfLoadEnd = nil
					a.load(bot.crew, bot.gunIndex)
				end
			elseif ready and a.loadersLeft(bot.crew) == 0 then
				bot.selfLoadEnd = now + Combat.SELF_LOAD_TIME
			end
			return
		end
		bot.selfLoadEnd = nil
		if now < bot.nextAct or now < (holdUntil or math.huge) then
			return
		end
		local barrel = ship.barrels[bot.gunIndex]
		local from = barrel.Position
		local outward = flat(ship.root.CFrame.RightVector) * ship.sides[bot.gunIndex]
		if outward.Magnitude < 0.1 then
			return
		end
		outward = outward.Unit
		local bestDir: Vector3? = nil
		local bestScore = math.huge
		-- spread fire: each gunner prefers its own enemy ship (by crew and gun number), so the 8 bot gunners
		-- don't all pound the nearest ship. Out of arc or range, it takes whatever else it can hit.
		local living: { number } = {}
		for other, crew in ipairs(opts.crews) do
			if other ~= bot.crew and not crew.ship.sinking and not crew.ship.sunk then
				table.insert(living, other)
			end
		end
		local preferred = if #living > 0 then living[(bot.crew + bot.gunIndex) % #living + 1] else 0
		for _, e in ipairs(enemies(bot.crew)) do
			local dist = (e.pos - from).Magnitude
			if dist < CANNON_RANGE then
				local aimAt = e.pos
				if e.isShip and skill.lead > 0 then
					aimAt += e.vel * (dist / Combat.CANNON_SPEED) * skill.lead
				end
				local across = flat(aimAt - from)
				if across.Magnitude > 1 then
					local yaw = math.atan2(outward:Cross(across.Unit).Y, outward:Dot(across.Unit))
					if math.abs(yaw) <= Combat.ARC_YAW - math.rad(4) then
						local dir = solve(from, aimAt, Combat.CANNON_SPEED, Combat.CANNON_GRAVITY)
						local score = if e.isShip then dist * 0.7 else dist
						if e.isShip and e.crew == preferred then
							score *= PREFERRED_WEIGHT
						end
						if dir and score < bestScore then
							bestDir, bestScore = dir, score
						end
					end
				end
			end
		end
		if bestDir then
			if a.fire(bot.crew, bot.gunIndex, wobble(bestDir, rng, skill.yaw, skill.pitch)) then
				bot.nextAct = now
					+ (Combat.CANNON_COOL + rng:NextNumber(skill.reactMin, skill.reactMax)) * FIRE_SLOWDOWN
			end
		end
	end

	local function loaderThink(bot: Bot, a: Combat.BotApi, now: number)
		if now < bot.moveEnd then
			return -- still walking
		end
		local index = bot.crew
		local ship = opts.crews[index].ship
		if bot.state == "toCrate" then
			-- take a ball and carry it to the cannon that needs it
			local ball = newPart("CarriedCannonball", Vector3.one * 1.1, Color3.fromRGB(40, 40, 45), bot.model)
			ball.Shape = Enum.PartType.Ball
			ball.CanQuery = false
			ball.CFrame = bot.torso.CFrame * CFrame.new(1.2, -0.4, -0.6)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bot.torso
			weld.Part1 = ball
			weld.Parent = ball
			bot.ball = ball
			bot.state = "toCannon"
			walkTo(bot, cannonSpot(index, bot.goalGun), now)
			return
		elseif bot.state == "toCannon" then
			local loaded, ready = a.gun(index, bot.goalGun)
			if loaded then
				release(bot) -- someone else loaded it; keep the ball for the next one
				bot.state = "idle"
			elseif ready and a.load(index, bot.goalGun) then
				dropBall(bot)
				release(bot)
				bot.state = "idle"
			end
			if bot.state ~= "idle" then
				return -- wait at the cannon for it to cool
			end
		end

		-- idle: find an empty cannon nobody is bringing a ball to
		for gunIndex = 1, #ship.barrels do
			local loaded = a.gun(index, gunIndex)
			if not loaded and not reserved[index][gunIndex] then
				reserved[index][gunIndex] = bot
				bot.goalGun = gunIndex
				if bot.ball then
					bot.state = "toCannon"
					walkTo(bot, cannonSpot(index, gunIndex), now)
				else
					bot.state = "toCrate"
					walkTo(bot, crateSpot(index), now)
				end
				return
			end
		end

		-- nothing to load: throw a spear at a nearby enemy, otherwise go back to the station
		if not bot.ball and now >= bot.nextAct then
			local from = bot.torso.Position + Vector3.new(0, 2, 0)
			local bestDir: Vector3? = nil
			local bestDist = SPEAR_RANGE
			for _, e in ipairs(enemies(index)) do
				if not e.isShip then
					local dist = (e.pos - from).Magnitude
					if dist < bestDist then
						local dir = solve(from, e.pos, Combat.SPEAR_SPEED, Combat.SPEAR_GRAVITY)
						if dir then
							bestDir, bestDist = dir, dist
						end
					end
				end
			end
			if bestDir then
				local aim = wobble(bestDir, rng, skill.yaw * 1.5, skill.pitch * 1.5)
				a.spear(index, from + flat(aim) * 2, aim)
				bot.nextAct = now + Combat.SPEAR_COOLDOWN * skill.spear + rng:NextNumber(0, 1)
			end
		end
		if bot.state ~= "home" and (bot.weld.C0.Position - bot.home.Position).Magnitude > 1 then
			bot.state = "home"
			walkTo(bot, bot.home, now)
		end
	end

	-- ===== handle =====
	local function step(now: number)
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
				elseif not ship.sinking then
					if bot.role == "Helmsman" then
						steerHelm(bot)
					elseif a and not a.isLocked() then
						if bot.role == "Gunner" then
							gunnerThink(bot, a, now)
						else
							loaderThink(bot, a, now)
						end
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

	local function loaders(index: number): number
		local n = 0
		for _, bot in ipairs(bots) do
			if bot.alive and bot.crew == index and bot.role == "Loader" then
				n += 1
			end
		end
		return n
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
		for _, crew in ipairs(opts.crews) do
			crew.ship.botThrottle = nil
			crew.ship.botSteer = nil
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
		loaders = loaders,
		aliveCount = aliveCount,
		folders = folders,
		onHit = onHit,
		count = count,
	}
end

return Bots
