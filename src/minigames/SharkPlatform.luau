--!strict
-- SharkPlatform (ModuleScript in ServerStorage > MiniGames)
-- The arena floods and everyone starts on one big wooden raft in the middle. Sharks circle the raft.
--   Shove: click (or tap the Shove button) to push the nearest player in front of you.
--   Rams: every few seconds a shark charges the raft. The raft dips towards the hit, planks there break off, and
--     anyone standing near that edge is thrown towards the water.
--   Leaps: sharks also jump out of the water at a player on the raft, flop onto the deck and slide back off.
--     Anyone the shark touches on the way is knocked hard off the raft.
--   Shrinking: the raft's outer ring of planks cracks (turns dark) and breaks away every 35 seconds.
--   In the water you can swim slowly and climb back onto the raft (jump), but the sharks come for you. A shark
--     that reaches you eats you (out). Swim past the ring of floating barrels and you sink (out).
-- Last player standing wins; at the time limit everyone still alive wins.
-- Everything (water, raft, sharks, barrels, the remote) is made by this script and removed after the round.
-- The water is this script's own part (the map's flood system is not touched).
-- Controls are in StarterPlayerScripts > SharkPlatformClient. Remote: ReplicatedStorage.SharkPlatform.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")

local SharkPlatform = {}
SharkPlatform.Name = "Shark Platform"
SharkPlatform.Description =
	"Sharks circle the raft and leap out at you! Shove the others into the water, and climb back before the sharks get you!"

-- round
local COUNTDOWN = 3
local WATER_RISE = 3 -- seconds after GO for the water to finish rising
local ROUND_LIMIT = 150
local CHECK_RATE = 10

-- water
local SAND_TOP = 1.0
local WATER_LEVEL = 22
local WATER_R = 218
local SWIM_DEPTH = 3.2 -- the swimming floor is this far under the surface (chest deep)
local SWIM_R = 62 -- past this the swimming floor ends and you sink
local SWIM_SPEED = 9
local RAFT_SPEED = 16
local SINK_Y = WATER_LEVEL - 8 -- below this you've sunk

-- raft
local PLANK = 6
local RAFT_TILES = 8 -- 48 x 48 studs
local RAFT_TOP = WATER_LEVEL + 1.2
local PLANK_T = 1
local SHRINK_AT = { 35, 70, 105 } -- each time, the outer ring breaks away
local SHRINK_WARN = 3

-- sharks
local SHARKS_START = 3
local SHARKS_MAX = 6
local SHARK_ADD_EVERY = 45
local CIRCLE_SPEED = 12
local CHASE_START = 9
local CHASE_END = 14
local NOTICE = 0.8 -- seconds in the water before the sharks notice you
local EAT_R = 4.5
local RAM_START = 10 -- seconds between rams at the start
local RAM_END = 4 -- by the end
local RAM_RUNUP = 26
local WINDUP_SPEED = 20
local CHARGE_SPEED = 34
local RAM_R = 15 -- players within this of the hit are thrown
local RAM_PUSH = 42
local RAM_LIFT = 30
local LEAP_START = 9 -- seconds between leaps at the start
local LEAP_END = 3.5 -- by the end
local LEAP_FIRST = 6
local LEAP_OUT = 10 -- the shark jumps from this far outside the raft edge
local LEAP_IN = 7 -- and lands this far past its target
local LEAP_H = 6 -- how high the arc goes
local LEAP_TIME = 1.0
local LEAP_SURGE = 0.5 -- the fin rises and the water splashes this long before the jump (the warning)
local SLIDE_SPEED = 24
local LEAP_HIT_R = 5.5 -- players this close to the shark's body are hit
local KNOCK_PUSH = 72
local KNOCK_LIFT = 46
local TILT = math.rad(11)
local TILT_TIME = 0.9

-- shove
local SHOVE_RANGE = 7.5
local SHOVE_COOLDOWN = 1
local SHOVE_PUSH = 46
local SHOVE_LIFT = 24

local WOOD_A = Color3.fromRGB(150, 108, 66)
local WOOD_B = Color3.fromRGB(132, 94, 56)
local CRACKED = Color3.fromRGB(70, 48, 30)
local SHARK = Color3.fromRGB(96, 108, 120)
local SHARK_BELLY = Color3.fromRGB(205, 210, 214)

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function burst(parent: Instance, at: Vector3, color: Color3, count: number, size: number, speed: number)
	local holder = part(parent, "Burst", Vector3.one, CFrame.new(at), color, Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanQuery = false
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(size, size * 0.3)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(60, 60)
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, -30, 0)
	e.Rate = 0
	e.Parent = holder
	e:Emit(count)
	Debris:AddItem(holder, 2)
end

-- ===== the raft =====
type Plank = { part: BasePart, weld: WeldConstraint, ring: number, gone: boolean }

local function buildRaft(parent: Instance): (BasePart, { Plank }, { Vector3 })
	local model = Instance.new("Model")
	model.Name = "Raft"
	model.Parent = parent
	local root = part(
		model,
		"RaftRoot",
		Vector3.new(2, 1, 2),
		CFrame.new(0, RAFT_TOP - PLANK_T / 2, 0),
		WOOD_A,
		Enum.Material.Wood
	)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	local planks: { Plank } = {}
	local spots: { Vector3 } = {}
	local half = PLANK * RAFT_TILES / 2
	for i = 0, RAFT_TILES - 1 do
		for j = 0, RAFT_TILES - 1 do
			local x = -half + (i + 0.5) * PLANK
			local z = -half + (j + 0.5) * PLANK
			local ring = math.min(i, j, RAFT_TILES - 1 - i, RAFT_TILES - 1 - j) -- 0 = outer ring
			local p = part(
				model,
				"Plank",
				Vector3.new(PLANK - 0.15, PLANK_T, PLANK - 0.15),
				CFrame.new(x, RAFT_TOP - PLANK_T / 2, z),
				if (i + j) % 2 == 0 then WOOD_A else WOOD_B,
				Enum.Material.WoodPlanks
			)
			p.Anchored = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = p
			w.Parent = p
			table.insert(planks, { part = p, weld = w, ring = ring, gone = false })
			table.insert(spots, Vector3.new(x, RAFT_TOP + 3, z))
		end
	end
	-- logs under the raft (for looks; they go down with the outer ring)
	for k = 0, RAFT_TILES - 1 do
		local z = -half + (k + 0.5) * PLANK
		local log = part(
			model,
			"Log",
			Vector3.new(PLANK * RAFT_TILES - 1, 1.6, 1.6),
			CFrame.new(0, RAFT_TOP - PLANK_T - 0.6, z),
			Color3.fromRGB(96, 66, 40),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		log.Anchored = false
		log.CanCollide = false
		log.CanQuery = false
		log.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = log
		w.Parent = log
		if k == 0 or k == RAFT_TILES - 1 then
			-- the outer logs belong to the outer ring
			table.insert(planks, { part = log, weld = w, ring = 0, gone = false })
		end
	end
	return root, planks, spots
end

-- ===== a shark =====
local function buildShark(parent: Instance, index: number): Model
	local model = Instance.new("Model")
	model.Name = "Shark" .. index
	model.Parent = parent
	local function sp(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		shape: Enum.PartType?,
		wedge: boolean?
	): BasePart
		local p: BasePart
		if wedge then
			local w = Instance.new("WedgePart")
			w.Name = name
			w.Anchored = true
			w.Size = size
			w.CFrame = cf
			w.Color = color
			w.Material = Enum.Material.SmoothPlastic
			w.Parent = model
			p = w
		else
			p = part(model, name, size, cf, color, Enum.Material.SmoothPlastic, shape)
		end
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		return p
	end
	-- built around the origin, facing -Z, then moved every frame with PivotTo
	local body = sp("Body", Vector3.new(10, 3.2, 3.2), CFrame.Angles(0, math.rad(90), 0), SHARK, Enum.PartType.Cylinder)
	model.PrimaryPart = body
	sp(
		"Belly",
		Vector3.new(8, 2.4, 2.6),
		CFrame.new(0, -0.6, 0) * CFrame.Angles(0, math.rad(90), 0),
		SHARK_BELLY,
		Enum.PartType.Cylinder
	)
	sp("Nose", Vector3.new(3.2, 3.2, 3.2), CFrame.new(0, 0, -5), SHARK, Enum.PartType.Ball)
	sp("Fin", Vector3.new(0.5, 3.4, 3.4), CFrame.new(0, 3, 0.6), SHARK, nil, true)
	sp("Tail", Vector3.new(0.4, 4, 2.6), CFrame.new(0, 0.4, 5.8) * CFrame.Angles(0, math.rad(180), 0), SHARK, nil, true)
	sp("FinL", Vector3.new(3, 0.3, 1.6), CFrame.new(-2, -0.8, -1) * CFrame.Angles(0, 0, math.rad(-20)), SHARK)
	sp("FinR", Vector3.new(3, 0.3, 1.6), CFrame.new(2, -0.8, -1) * CFrame.Angles(0, 0, math.rad(20)), SHARK)
	sp("EyeL", Vector3.new(0.5, 0.5, 0.5), CFrame.new(-1.3, 0.5, -4.6), Color3.new(0, 0, 0), Enum.PartType.Ball)
	sp("EyeR", Vector3.new(0.5, 0.5, 0.5), CFrame.new(1.3, 0.5, -4.6), Color3.new(0, 0, 0), Enum.PartType.Ball)
	return model
end

type Shark = {
	model: Model,
	pos: Vector3, -- y is ignored; the shark swims just under the surface
	dir: Vector3,
	state: string, -- "circle" | "chase" | "windup" | "charge" | "back" | "leapwind" | "surge" | "leap" | "slide"
	angle: number,
	radius: number,
	target: Player?,
	ramAt: Vector3,
	ramOut: Vector3,
	leapFrom: Vector3,
	leapTo: Vector3,
	leapT: number,
	hit: { [Player]: boolean },
	y: number?, -- set while out of the water
}

function SharkPlatform.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("SharkPlatform")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "SharkPlatform"
	folder.Parent = arenas
	local fx = Instance.new("Folder")
	fx.Name = "Effects"
	fx.Parent = folder

	local oldRemote = ReplicatedStorage:FindFirstChild("SharkPlatform")
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "SharkPlatform"
	remote:SetAttribute("Phase", "Starting")
	remote.Parent = ReplicatedStorage

	-- the water
	local water = part(
		folder,
		"FloodWater",
		Vector3.new(0.2, WATER_R * 2, WATER_R * 2),
		CFrame.new(0, SAND_TOP, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(30, 100, 140),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	water.CanCollide = false
	water.CanQuery = false
	water.Reflectance = 0.08
	water.Transparency = 0.15
	local waterLevel = SAND_TOP
	local function setWater(level: number)
		waterLevel = level
		local h = math.max(0.2, level - (SAND_TOP - 0.1))
		water.Size = Vector3.new(h, WATER_R * 2, WATER_R * 2)
		water.CFrame = CFrame.new(0, SAND_TOP - 0.1 + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end

	-- the swimming floor (invisible, chest deep) and the ring of barrels that marks where it ends
	local swimFloor = part(
		folder,
		"SwimFloor",
		Vector3.new(1, SWIM_R * 2, SWIM_R * 2),
		CFrame.new(0, WATER_LEVEL - SWIM_DEPTH - 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.new(0, 0, 0),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	swimFloor.Transparency = 1
	swimFloor.CanQuery = false
	for k = 1, 28 do
		local a = k / 28 * 2 * math.pi
		local barrel = part(
			folder,
			"Barrel",
			Vector3.new(3, 2.4, 2.4),
			CFrame.new(math.cos(a) * SWIM_R, WATER_LEVEL + 0.3, math.sin(a) * SWIM_R)
				* CFrame.Angles(0, 0, math.rad(90)),
			if k % 2 == 0 then Color3.fromRGB(170, 60, 40) else Color3.fromRGB(230, 220, 200),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		barrel.CanCollide = false
		barrel.CanQuery = false
	end

	local raftRoot, planks, spots = buildRaft(folder)
	local raftBase = raftRoot.CFrame
	local raftHalf = PLANK * RAFT_TILES / 2

	-- players onto the raft, spread out
	local players = ctx.Players :: { Player }
	local order = table.clone(spots)
	for i = #order, 2, -1 do
		local j = math.random(1, i)
		order[i], order[j] = order[j], order[i]
	end
	for i, player in ipairs(players) do
		local spot = order[(i - 1) % #order + 1]
		ctx.Teleport(player, CFrame.new(spot) * CFrame.Angles(0, math.random() * 2 * math.pi, 0))
	end

	-- walk speeds (slow in the water), restored at the end
	local savedSpeed: { [Humanoid]: number } = {}
	local function setSpeed(player: Player, speed: number)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			if savedSpeed[hum] == nil then
				savedSpeed[hum] = hum.WalkSpeed
			end
			if hum.WalkSpeed ~= speed then
				hum.WalkSpeed = speed
			end
		end
	end

	local function push(player: Player, vel: Vector3)
		if TestBots.isBot(player) then
			TestBots.push(player, vel)
		else
			remote:FireClient(player, "Push", vel)
		end
	end

	local function inWater(root: BasePart): boolean
		return root.Position.Y < waterLevel + 1
	end

	-- ===== breaking planks =====
	local function breakPlank(pl: Plank)
		if pl.gone then
			return
		end
		pl.gone = true
		pl.weld:Destroy()
		local p = pl.part
		p.Color = CRACKED
		burst(fx, p.Position, Color3.fromRGB(110, 80, 50), 8, 1, 14)
		task.delay(0.6, function()
			if p.Parent then
				p.CanCollide = false
			end
		end)
		Debris:AddItem(p, 5)
	end

	local function currentHalf(): number
		-- half-size of what's left of the raft (by rings still there)
		local minRing = math.huge
		for _, pl in ipairs(planks) do
			if not pl.gone and pl.part.Name == "Plank" then
				minRing = math.min(minRing, pl.ring)
			end
		end
		if minRing == math.huge then
			return 0
		end
		return raftHalf - minRing * PLANK
	end

	-- ===== the raft dipping when a shark hits it =====
	local tiltAxis = Vector3.new(1, 0, 0)
	local tiltT = -1
	local function ram(at: Vector3, out: Vector3)
		tiltAxis = out:Cross(Vector3.yAxis)
		tiltT = 0
		burst(fx, Vector3.new(at.X, waterLevel + 1, at.Z), Color3.fromRGB(235, 245, 255), 40, 2.5, 30)
		-- the planks right at the hit break off (up to two)
		local near: { Plank } = {}
		for _, pl in ipairs(planks) do
			if not pl.gone and pl.part.Name == "Plank" then
				local d = Vector3.new(pl.part.Position.X - at.X, 0, pl.part.Position.Z - at.Z).Magnitude
				if d < PLANK * 1.1 then
					table.insert(near, pl)
				end
			end
		end
		table.sort(near, function(a, b)
			return (a.part.Position - at).Magnitude < (b.part.Position - at).Magnitude
		end)
		for k = 1, math.min(2, #near) do
			breakPlank(near[k])
		end
		-- everyone near that edge is thrown towards the water
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and not inWater(root) then
				local d = Vector3.new(root.Position.X - at.X, 0, root.Position.Z - at.Z).Magnitude
				if d < RAM_R then
					local k = 1 - d / RAM_R * 0.5
					push(player, out * RAM_PUSH * k + Vector3.new(0, RAM_LIFT * k, 0))
				end
			end
		end
	end

	-- ===== sharks =====
	local sharks: { Shark } = {}
	local function addShark()
		local i = #sharks + 1
		local a = math.random() * 2 * math.pi
		local r = raftHalf + 14 + math.random() * 10
		table.insert(sharks, {
			model = buildShark(folder, i),
			pos = Vector3.new(math.cos(a) * (r + 30), 0, math.sin(a) * (r + 30)),
			dir = Vector3.new(0, 0, -1),
			state = "circle",
			angle = a,
			radius = r,
			target = nil,
			ramAt = Vector3.zero,
			ramOut = Vector3.zero,
			leapFrom = Vector3.zero,
			leapTo = Vector3.zero,
			leapT = 0,
			hit = {},
			y = nil,
		})
	end
	for _ = 1, math.min(SHARKS_MAX, SHARKS_START + math.floor(#players / 8)) do
		addShark()
	end

	local function keepOffRaft(p: Vector3): Vector3
		local h = currentHalf() + 2.5
		if math.abs(p.X) < h and math.abs(p.Z) < h then
			if h - math.abs(p.X) < h - math.abs(p.Z) then
				return Vector3.new(math.sign(p.X + 1e-3) * h, 0, p.Z)
			else
				return Vector3.new(p.X, 0, math.sign(p.Z + 1e-3) * h)
			end
		end
		return p
	end

	local enteredWater: { [Player]: number } = {}
	local roundT = 0
	local fighting = false

	local function moveToward(s: Shark, goal: Vector3, speed: number, dt: number): boolean
		local d = Vector3.new(goal.X - s.pos.X, 0, goal.Z - s.pos.Z)
		local dist = d.Magnitude
		if dist < 0.5 then
			return true
		end
		local step = math.min(dist, speed * dt)
		local want = d.Unit
		-- turn smoothly
		local turned = s.dir:Lerp(want, math.clamp(dt * 6, 0, 1))
		s.dir = if turned.Magnitude > 0.01 then turned.Unit else want
		s.pos += want * step
		return dist - step < 0.5
	end

	local function nearestSwimmer(from: Vector3): (Player?, BasePart?)
		local best, bestRoot, bestD = nil, nil, math.huge
		for player, t in pairs(enteredWater) do
			if os.clock() - t >= NOTICE and ctx.IsAlive(player) then
				local root = ctx.GetRoot(player)
				if root then
					local d = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z).Magnitude
					if d < bestD then
						best, bestRoot, bestD = player, root, d
					end
				end
			end
		end
		return best, bestRoot
	end

	local flashMsg, flashUntil = "", 0
	-- a leaping or sliding shark knocks off anyone it touches (once per leap)
	local function leapHits(s: Shark, at: Vector3)
		for _, player in ipairs(ctx.GetAlive()) do
			if not s.hit[player] then
				local root = ctx.GetRoot(player)
				if root and not inWater(root) and (root.Position - at).Magnitude < LEAP_HIT_R then
					s.hit[player] = true
					local away = Vector3.new(root.Position.X - at.X, 0, root.Position.Z - at.Z)
					local dir = s.ramOut * 1.2 + (if away.Magnitude > 0.1 then away.Unit else Vector3.zero)
					dir = Vector3.new(dir.X, 0, dir.Z)
					dir = if dir.Magnitude > 0.1 then dir.Unit else s.ramOut
					push(player, dir * KNOCK_PUSH + Vector3.new(0, KNOCK_LIFT, 0))
					burst(fx, root.Position, Color3.fromRGB(235, 245, 255), 25, 2, 22)
					flashMsg = player.Name .. " got hit by a shark!"
					flashUntil = os.clock() + 2
				end
			end
		end
	end

	local stepConn = RunService.Heartbeat:Connect(function(dt)
		-- raft dip
		if tiltT >= 0 then
			tiltT += dt
			local k = tiltT / TILT_TIME
			if k >= 1 then
				tiltT = -1
				raftRoot.CFrame = raftBase
			else
				local a = -TILT * math.sin(k * math.pi) * (1 - k * 0.4)
				raftRoot.CFrame = CFrame.new(raftBase.Position - Vector3.new(0, 0.6 * math.sin(k * math.pi), 0))
					* CFrame.fromAxisAngle(tiltAxis.Unit, a)
			end
		end
		-- sharks
		local chase = CHASE_START + (CHASE_END - CHASE_START) * math.clamp(roundT / ROUND_LIMIT, 0, 1)
		local half = currentHalf()
		for _, s in ipairs(sharks) do
			if s.state == "leapwind" then
				if moveToward(s, s.leapFrom, WINDUP_SPEED, dt) then
					s.state = "surge"
					s.leapT = 0
					s.dir = -s.ramOut
					burst(fx, Vector3.new(s.pos.X, waterLevel + 0.5, s.pos.Z), Color3.fromRGB(235, 245, 255), 30, 2, 16)
				end
			elseif s.state == "surge" then
				s.leapT += dt
				s.dir = -s.ramOut
				s.y = waterLevel - 1.6 + 1.2 * math.clamp(s.leapT / LEAP_SURGE, 0, 1)
				if s.leapT >= LEAP_SURGE then
					s.state = "leap"
					s.leapT = 0
					table.clear(s.hit)
					burst(fx, Vector3.new(s.pos.X, waterLevel + 0.5, s.pos.Z), Color3.fromRGB(235, 245, 255), 50, 3, 34)
				end
			elseif s.state == "leap" then
				s.leapT += dt
				local k = math.clamp(s.leapT / LEAP_TIME, 0, 1)
				local base = waterLevel - 1.6
				local deckY = RAFT_TOP + 1.4
				local prevY = s.y or base
				s.pos = s.leapFrom:Lerp(s.leapTo, k)
				s.y = base + (deckY - base) * k + 4 * LEAP_H * k * (1 - k)
				local vy = ((s.y :: number) - prevY) / math.max(dt, 1e-3)
				local horiz = (s.leapTo - s.leapFrom).Magnitude / LEAP_TIME
				s.dir = (-s.ramOut * horiz + Vector3.new(0, vy, 0)).Unit
				if fighting then
					leapHits(s, Vector3.new(s.pos.X, s.y :: number, s.pos.Z))
				end
				if k >= 1 then
					s.state = "slide"
					burst(fx, Vector3.new(s.pos.X, deckY, s.pos.Z), Color3.fromRGB(235, 245, 255), 30, 2, 20)
				end
			elseif s.state == "slide" then
				-- flop on the deck and slide back off the edge, tail first
				s.dir = -s.ramOut
				s.pos += s.ramOut * SLIDE_SPEED * dt
				s.y = RAFT_TOP + 1.4
				if fighting then
					leapHits(s, Vector3.new(s.pos.X, s.y :: number, s.pos.Z))
				end
				local h = currentHalf()
				if math.abs(s.pos.X) > h + 3 or math.abs(s.pos.Z) > h + 3 then
					s.y = nil
					s.state = "back"
					burst(fx, Vector3.new(s.pos.X, waterLevel + 0.5, s.pos.Z), Color3.fromRGB(235, 245, 255), 40, 3, 26)
				end
			elseif s.state == "windup" then
				if moveToward(s, s.ramAt + s.ramOut * RAM_RUNUP, WINDUP_SPEED, dt) then
					s.state = "charge"
				end
			elseif s.state == "charge" then
				s.dir = -s.ramOut
				local goal = s.ramAt + s.ramOut * 2
				if moveToward(s, goal, CHARGE_SPEED, dt) then
					s.dir = -s.ramOut
					if fighting then
						ram(s.ramAt, s.ramOut)
					end
					s.state = "back"
				end
			elseif s.state == "back" then
				local out = s.pos + s.ramOut * 14
				if moveToward(s, Vector3.new(out.X, 0, out.Z), CIRCLE_SPEED, dt) or (s.pos.Magnitude > half + 12) then
					s.angle = math.atan2(s.pos.Z, s.pos.X)
					s.state = "circle"
				end
			else
				local who, root = nearestSwimmer(s.pos)
				if who and root then
					s.state = "chase"
					s.target = who
					moveToward(s, root.Position, chase, dt)
				else
					s.state = "circle"
					s.target = nil
					s.radius = math.max(half + 10, math.min(s.radius, half + 24))
					s.angle += CIRCLE_SPEED / s.radius * dt
					local goal = Vector3.new(math.cos(s.angle) * s.radius, 0, math.sin(s.angle) * s.radius)
					moveToward(s, goal, CIRCLE_SPEED * 1.6, dt)
				end
			end
			local outOfWater = s.state == "leap" or s.state == "slide"
			if s.state ~= "charge" and not outOfWater then
				s.pos = keepOffRaft(s.pos)
			end
			if not outOfWater and s.state ~= "surge" then
				s.y = nil
			end
			local y = s.y or (waterLevel - 1.6 + math.sin(os.clock() * 2 + s.angle) * 0.2)
			local p = Vector3.new(s.pos.X, y, s.pos.Z)
			local look = if s.dir.Magnitude > 0.01 then s.dir else Vector3.new(0, 0, -1)
			local wag = math.sin(os.clock() * (if s.state == "charge" or outOfWater then 14 else 6)) * 0.12
			s.model:PivotTo(CFrame.lookAt(p, p + look) * CFrame.Angles(0, wag, 0))
		end
	end)

	local function startRam()
		local free: { Shark } = {}
		for _, s in ipairs(sharks) do
			if s.state == "circle" then
				table.insert(free, s)
			end
		end
		if #free == 0 then
			return
		end
		local s = free[math.random(1, #free)]
		local half = currentHalf()
		if half <= 0 then
			return
		end
		-- a point on the edge of what's left, on the side the shark is nearest
		local out: Vector3
		if math.abs(s.pos.X) > math.abs(s.pos.Z) then
			out = Vector3.new(math.sign(s.pos.X), 0, 0)
		else
			out = Vector3.new(0, 0, math.sign(s.pos.Z))
		end
		local along = (math.random() * 2 - 1) * (half - PLANK * 0.5)
		local at = out * half + Vector3.new(out.Z, 0, out.X) * along
		s.ramAt = at
		s.ramOut = out
		s.state = "windup"
		s.target = nil
	end

	local function startLeap()
		local half = currentHalf()
		if half <= 0 then
			return
		end
		-- a target on the raft, preferring someone near the edge
		local onRaft: { BasePart } = {}
		local nearEdge: { BasePart } = {}
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and not inWater(root) then
				table.insert(onRaft, root)
				local edge = half - math.max(math.abs(root.Position.X), math.abs(root.Position.Z))
				if edge < 12 then
					table.insert(nearEdge, root)
				end
			end
		end
		local pool = if #nearEdge > 0 then nearEdge else onRaft
		if #pool == 0 then
			return
		end
		local target = pool[math.random(1, #pool)].Position
		local out: Vector3
		if math.abs(target.X) > math.abs(target.Z) then
			out = Vector3.new(math.sign(target.X + 1e-3), 0, 0)
		else
			out = Vector3.new(0, 0, math.sign(target.Z + 1e-3))
		end
		local flat = Vector3.new(target.X, 0, target.Z)
		local edgePoint = flat - out * flat:Dot(out) + out * half
		-- the circling shark nearest to that side jumps
		local best, bestD = nil, math.huge
		for _, s in ipairs(sharks) do
			if s.state == "circle" then
				local d = (s.pos - edgePoint).Magnitude
				if d < bestD then
					best, bestD = s, d
				end
			end
		end
		if not best then
			return
		end
		best.ramOut = out
		best.leapFrom = edgePoint + out * LEAP_OUT
		best.leapTo = flat - out * LEAP_IN
		best.state = "leapwind"
		best.target = nil
	end

	-- shoves
	local lastShove: { [Player]: number } = {}
	local gate = Remotes.gate("SharkPlatform")
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if not gate:check(player, ...) or not fighting or not ctx.IsAlive(player) then
			return
		end
		local now = os.clock()
		if now - (lastShove[player] or 0) < SHOVE_COOLDOWN then
			return
		end
		local root = ctx.GetRoot(player)
		if not root then
			return
		end
		lastShove[player] = now
		local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		if look.Magnitude < 0.01 then
			return
		end
		look = look.Unit
		local best, bestD = nil, math.huge
		for _, other in ipairs(ctx.GetAlive()) do
			if other ~= player then
				local r = ctx.GetRoot(other)
				if r then
					local d = Vector3.new(r.Position.X - root.Position.X, 0, r.Position.Z - root.Position.Z)
					local dist = d.Magnitude
					if
						dist < SHOVE_RANGE
						and math.abs(r.Position.Y - root.Position.Y) < 5
						and (dist < 2 or d.Unit:Dot(look) > 0.2)
						and dist < bestD
					then
						best, bestD = other, dist
					end
				end
			end
		end
		remote:FireAllClients("Shoved", player)
		if best then
			local r = ctx.GetRoot(best)
			if r then
				local d = Vector3.new(r.Position.X - root.Position.X, 0, r.Position.Z - root.Position.Z)
				local dir = if d.Magnitude > 0.1 then d.Unit else look
				push(best, dir * SHOVE_PUSH + Vector3.new(0, SHOVE_LIFT, 0))
			end
		end
	end)

	-- ===== the round =====
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Sharks in the water! Get ready to shove... " .. i)
			setWater(SAND_TOP + (WATER_LEVEL - SAND_TOP) * (COUNTDOWN - i + 1) / (COUNTDOWN + WATER_RISE))
			task.wait(1)
		end
		remote:SetAttribute("Phase", "Fight")
		fighting = true
		local t0 = os.clock()
		local nextRam = RAM_START * 0.6
		local nextLeap = LEAP_FIRST
		local nextShark = SHARK_ADD_EVERY
		local shrinkStep = 1
		local warned = false
		while true do
			local t = os.clock() - t0
			roundT = t
			if t > ROUND_LIMIT then
				break
			end
			local fillK = math.clamp((t + COUNTDOWN) / (COUNTDOWN + WATER_RISE), 0, 1)
			setWater(SAND_TOP + (WATER_LEVEL - SAND_TOP) * fillK)
			-- rams
			if t >= nextRam then
				startRam()
				local gap = RAM_START + (RAM_END - RAM_START) * math.clamp(t / ROUND_LIMIT, 0, 1)
				nextRam = t + gap * (0.8 + math.random() * 0.4)
			end
			-- leaps
			if t >= nextLeap then
				startLeap()
				local gap = LEAP_START + (LEAP_END - LEAP_START) * math.clamp(t / ROUND_LIMIT, 0, 1)
				nextLeap = t + gap * (0.8 + math.random() * 0.4)
			end
			-- more sharks
			if t >= nextShark and #sharks < SHARKS_MAX then
				addShark()
				nextShark = t + SHARK_ADD_EVERY
			end
			-- the raft shrinks
			local at = SHRINK_AT[shrinkStep]
			if at then
				if not warned and t >= at - SHRINK_WARN then
					warned = true
					for _, pl in ipairs(planks) do
						if not pl.gone and pl.ring == shrinkStep - 1 then
							pl.part.Color = CRACKED
						end
					end
				end
				if t >= at then
					for _, pl in ipairs(planks) do
						if pl.ring == shrinkStep - 1 then
							breakPlank(pl)
						end
					end
					shrinkStep += 1
					warned = false
				end
			end
			-- players: swimming, sinking, eaten
			local left = 0
			local eatenMsg: string? = nil
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				local out = false
				if root then
					local p = root.Position
					if p.Y < SINK_Y then
						eatenMsg = player.Name .. " sank!"
						out = true
					elseif inWater(root) then
						if not enteredWater[player] then
							enteredWater[player] = os.clock()
							burst(fx, Vector3.new(p.X, waterLevel + 0.5, p.Z), Color3.fromRGB(235, 245, 255), 20, 2, 18)
						end
						setSpeed(player, SWIM_SPEED)
						for _, s in ipairs(sharks) do
							if Vector3.new(s.pos.X - p.X, 0, s.pos.Z - p.Z).Magnitude < EAT_R then
								eatenMsg = player.Name .. " was eaten by a shark!"
								burst(
									fx,
									Vector3.new(p.X, waterLevel + 0.5, p.Z),
									Color3.fromRGB(170, 20, 20),
									40,
									2,
									20
								)
								out = true
								break
							end
						end
					else
						enteredWater[player] = nil
						setSpeed(player, RAFT_SPEED)
					end
				end
				if out then
					enteredWater[player] = nil
					ctx.Eliminate(player)
				else
					left += 1
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need then
				break
			end
			ctx.SetStatus(
				eatenMsg
					or (if os.clock() < flashUntil then flashMsg else nil)
					or string.format(
						"Shove them off! Watch the sharks | %d left | %ds",
						left,
						math.max(0, math.ceil(ROUND_LIMIT - t))
					)
			)
			task.wait(1 / CHECK_RATE)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end)
	if not ok then
		warn("Shark Platform error: " .. tostring(err))
	end
	fighting = false
	remote:SetAttribute("Phase", "Over")
	for hum, speed in pairs(savedSpeed) do
		if hum.Parent then
			hum.WalkSpeed = speed
		end
	end

	-- after everyone has been moved out: drain the water, clear the raft, sharks and barrels
	task.delay(0.5, function()
		stepConn:Disconnect()
		remote:Destroy()
		local from = waterLevel
		local d0 = os.clock()
		while os.clock() - d0 < 3 do
			setWater(from + (SAND_TOP - from) * ((os.clock() - d0) / 3))
			task.wait()
		end
		folder:Destroy()
	end)
	return winners
end

return SharkPlatform
