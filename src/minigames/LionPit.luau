--!strict
-- LionPit (ModuleScript in ServerStorage > MiniGames)
-- Big stepped rocks crash down from the sky onto the arena sand (a red shadow marks each landing spot first;
-- anyone under a rock when it lands is crushed). Then the three arena gates lift and lions pour out: two per
-- player. Lions run down anyone on the ground. Climb a rock to get out of reach: lions can't reach the second
-- step of a rock, so they prowl around its base instead. Late in the round the lions start leaping higher,
-- and only the top step of a rock is safe. Survive until the time runs out to win.
-- The pit floor stays closed. The gate doors and portcullis bars are lifted for the round and put back
-- exactly where they were in cleanup. Lions and rocks are built by this script (anchored root part + welded,
-- unanchored parts, so moving the root moves the whole model as one).

local RunService = game:GetService("RunService")

local LionPit = {}
LionPit.Name = "Lion Pit"
LionPit.Description = "The gates are opening and the lions are hungry! Climb the falling rocks to stay out of reach!"

-- timing (seconds after the countdown)
local ROUND_TIME = 90
local GATES_OPEN_AT = 4 -- gates start lifting
local GATE_LIFT_TIME = 2
local LIONS_FROM = 5.5 -- first lion runs out
local LION_EVERY = 0.35 -- seconds between lions leaving the gates
local LEAP_AT = 55 -- lions start leaping higher
local EXTRA_ROCK_EVERY = 10
local MAX_ROCKS = 12

-- lions
local LIONS_PER_PLAYER = 2
local MAX_LIONS = 40
local LION_SPEED_START = 15 -- studs per second (players walk at 16)
local LION_SPEED_END = 21
local LION_TURN = 6 -- how fast a lion turns (higher = snappier)
local CATCH_RADIUS = 4.2 -- from the lion's centre to the player
local REACH_LOW = 6 -- feet higher than this above the sand are out of reach (rock step 2 is 9 up)
local REACH_HIGH = 10.5 -- after LEAP_AT (rock step 3 is 13 up)
local LION_GAP = 4.5 -- lions keep this far apart
local ARENA_R = 212 -- lions stay inside this radius
local ENTER_DIST = 16 -- lions walk straight out of the gate this far before hunting
local RETARGET = 0.5

-- rocks: three stacked steps, each low enough to jump onto
local STEPS = { -- { diameter, top height above the sand }
	{ 22, 4.5 },
	{ 15, 9 },
	{ 8, 13 },
}
local ROCK_R = 11 -- radius of the bottom step
local ROCK_WARN = 2 -- seconds the red shadow shows before the rock lands
local ROCK_FALL = 0.9 -- seconds of the fall itself
local ROCK_DROP_HEIGHT = 140
local ROCK_MIN_GAP = 34 -- centres at least this far apart
local ROCK_R_MIN, ROCK_R_MAX = 28, 185 -- where rocks land (distance from the arena centre)

local SAND_TOP = 1.0
local GATE_LIFT = 14.5 -- the doors are 15 tall; the arch is 28 tall
local HIP = 3 -- character root is about this far above the feet

local TAN = Color3.fromRGB(196, 150, 84)
local MANE = Color3.fromRGB(122, 70, 32)
local DARK = Color3.fromRGB(30, 22, 18)
local ROCK_COLORS = { Color3.fromRGB(120, 112, 100), Color3.fromRGB(138, 126, 108), Color3.fromRGB(104, 98, 92) }
local WARN_COLOR = Color3.fromRGB(255, 40, 30)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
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

-- Weld every part of a model to its root and unanchor them, so moving the anchored root moves it all.
-- Parts must already be in place: weld offsets come from where the parts are now.
local function weldToRoot(model: Model, root: BasePart)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root then
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
		end
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- ===== gates =====
type GatePart = { part: BasePart, closed: CFrame }
type Gate = { angle: number, out: Vector3, spawn: Vector3, parts: { GatePart } }

local function findGates(): { Gate }
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("Decor")
	local gates: { Gate } = {}
	if not decor then
		return gates
	end
	-- one gate per GateDoor; bars belong to the nearest door
	for _, d in ipairs(decor:GetChildren()) do
		if d.Name == "GateDoor" and d:IsA("BasePart") then
			local p = flat(d.Position)
			local out = if p.Magnitude > 1 then p.Unit else Vector3.new(1, 0, 0)
			table.insert(gates, {
				angle = math.atan2(p.Z, p.X),
				out = out,
				spawn = out * 218,
				parts = { { part = d, closed = d.CFrame } },
			})
		end
	end
	for _, d in ipairs(decor:GetChildren()) do
		if d.Name == "GateBar" and d:IsA("BasePart") then
			local best: Gate? = nil
			local bestDist = math.huge
			for _, g in ipairs(gates) do
				local dist = (flat(d.Position) - g.out * 220).Magnitude
				if dist < bestDist then
					best, bestDist = g, dist
				end
			end
			if best and bestDist < 30 then
				table.insert(best.parts, { part = d, closed = d.CFrame })
			end
		end
	end
	if #gates == 0 then
		-- fallback: the gate positions from the Developer guide (0, 180 and 270 degrees)
		for _, deg in ipairs({ 0, 180, 270 }) do
			local a = math.rad(deg)
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			table.insert(gates, { angle = a, out = out, spawn = out * 218, parts = {} })
		end
	end
	return gates
end

local gateLift = 0 -- how far the gates are lifted right now (0 = closed, 1 = open)

local function liftGates(gates: { Gate }, amount: number)
	gateLift = amount
	for _, g in ipairs(gates) do
		for _, gp in ipairs(g.parts) do
			gp.part.CFrame = gp.closed + Vector3.new(0, GATE_LIFT * amount, 0)
		end
	end
end

local function animateGates(gates: { Gate }, from: number, to: number, seconds: number)
	local t0 = os.clock()
	while true do
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = k * k * (3 - 2 * k)
		liftGates(gates, from + (to - from) * e)
		if k >= 1 then
			break
		end
		task.wait()
	end
end

-- ===== lions =====
type Lion = {
	model: Model,
	root: BasePart,
	pos: Vector3, -- on the sand, at the lion's centre
	look: Vector3,
	state: string, -- "enter" | "hunt" | "pounce"
	enterFrom: Vector3,
	target: Player?,
	nextRetarget: number,
	orbit: number, -- +1 / -1, which way it circles a rock
	pounceT: number,
	bob: number,
}

local LION_BODY_Y = SAND_TOP + 2.8

local function buildLion(parent: Instance, at: Vector3, look: Vector3): Lion
	local model = Instance.new("Model")
	model.Name = "Lion"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local base = CFrame.lookAt(Vector3.new(at.X, LION_BODY_Y, at.Z), Vector3.new(at.X, LION_BODY_Y, at.Z) + look)
	local function at3(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	local fur = Enum.Material.SmoothPlastic
	local root = part(model, "Body", Vector3.new(2.6, 2.3, 5.6), at3(0, 0, 0), TAN, fur)
	part(model, "Chest", Vector3.new(2.8, 2.6, 2), at3(0, 0.15, -2.2), TAN, fur)
	part(model, "Mane", Vector3.new(3.6, 3.6, 3.6), at3(0, 1.1, -3.1), MANE, Enum.Material.Fabric, Enum.PartType.Ball)
	part(model, "Head", Vector3.new(2, 2, 2.1), at3(0, 1.1, -3.9), TAN, fur)
	part(model, "Muzzle", Vector3.new(1.3, 1, 1.1), at3(0, 0.6, -5.0), Color3.fromRGB(222, 190, 140), fur)
	part(model, "Nose", Vector3.new(0.6, 0.4, 0.3), at3(0, 1.0, -5.55), DARK, fur)
	part(model, "Jaw", Vector3.new(1.1, 0.35, 0.9), at3(0, 0.05, -4.9), Color3.fromRGB(150, 40, 40), fur)
	for _, s in ipairs({ -1, 1 }) do
		part(model, "Eye", Vector3.new(0.3, 0.3, 0.2), at3(0.5 * s, 1.5, -4.96), Color3.fromRGB(255, 200, 40), Enum.Material.Neon)
		part(model, "Ear", Vector3.new(0.6, 0.6, 0.3), at3(0.8 * s, 2.3, -3.6), MANE, fur, Enum.PartType.Ball)
		for _, zf in ipairs({ -1, 1 }) do
			local z = if zf < 0 then -2.0 else 2.0
			part(model, "Leg", Vector3.new(0.85, 2.4, 0.85), at3(0.85 * s, -1.6, z), TAN, fur)
			part(model, "Paw", Vector3.new(1, 0.45, 1.2), at3(0.85 * s, -2.6, z - 0.15), Color3.fromRGB(170, 125, 70), fur)
		end
	end
	part(model, "Tail", Vector3.new(0.3, 0.3, 2.8), at3(0, 0.5, 3.9) * CFrame.Angles(math.rad(25), 0, 0), TAN, fur)
	part(model, "TailTuft", Vector3.new(0.8, 0.8, 0.8), at3(0, -0.05, 5.2), MANE, Enum.Material.Fabric, Enum.PartType.Ball)
	model.PrimaryPart = root
	weldToRoot(model, root)
	model.Parent = parent
	return {
		model = model,
		root = root,
		pos = Vector3.new(at.X, 0, at.Z),
		look = look,
		state = "enter",
		enterFrom = Vector3.new(at.X, 0, at.Z),
		target = nil,
		nextRetarget = 0,
		orbit = if math.random() < 0.5 then -1 else 1,
		pounceT = 0,
		bob = math.random() * 10,
	}
end

local function placeLion(l: Lion, lift: number, tilt: number)
	local p = Vector3.new(l.pos.X, LION_BODY_Y + lift, l.pos.Z)
	l.root.CFrame = CFrame.lookAt(p, p + l.look) * CFrame.Angles(tilt, 0, 0)
end

-- ===== rocks =====
type Rock = { model: Model, root: BasePart, center: Vector3, landed: boolean }

local function buildRock(parent: Instance, center: Vector3): Rock
	local model = Instance.new("Model")
	model.Name = "Rock"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local color = ROCK_COLORS[math.random(1, #ROCK_COLORS)]
	local mat = Enum.Material.Slate
	local root: BasePart? = nil
	local bottom = SAND_TOP - 1 -- the bottom step sinks 1 stud into the sand
	for i, step in ipairs(STEPS) do
		local d, top = step[1], SAND_TOP + step[2]
		local h = top - bottom
		local cf = CFrame.new(center.X, bottom + h / 2, center.Z) * CFrame.Angles(0, math.random() * math.pi, math.rad(90))
		local p = part(model, "Step" .. i, Vector3.new(h, d, d), cf, color, mat, Enum.PartType.Cylinder)
		p.CanCollide = true
		p.CanQuery = true
		if i == 1 then
			root = p
		end
		-- a few rough chunks around the step's edge (decoration, no collision so they can't trap anyone)
		for k = 1, 4 do
			local a = math.random() * 2 * math.pi
			local r = d / 2 - 0.6
			local s = 1.6 + math.random() * 1.6
			local ccf = CFrame.new(center.X + math.cos(a) * r, top - s * 0.35, center.Z + math.sin(a) * r)
				* CFrame.Angles(math.random() * 3, math.random() * 3, math.random() * 3)
			part(model, "Chunk", Vector3.new(s, s * 0.8, s), ccf, color:Lerp(Color3.new(0, 0, 0), 0.12 * (k % 2)), mat)
		end
		bottom = top - 0.5
	end
	assert(root, "rock has no steps")
	model.PrimaryPart = root
	weldToRoot(model, root)
	model.Parent = parent
	return { model = model, root = root, center = Vector3.new(center.X, 0, center.Z), landed = false }
end

-- ===== helpers =====
local function feetHeight(root: BasePart): number
	return root.Position.Y - HIP - SAND_TOP
end

local function dust(parent: Instance, at: Vector3)
	local p = part(parent, "Dust", Vector3.new(1, 1, 1), CFrame.new(at.X, SAND_TOP + 1, at.Z), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	p.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(Color3.fromRGB(214, 190, 150))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 10) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1, 1.8)
	e.Speed = NumberRange.new(20, 35)
	e.SpreadAngle = Vector2.new(180, 20)
	e.Rate = 0
	e.Parent = p
	e:Emit(40)
	task.delay(2.5, function()
		p:Destroy()
	end)
end

function LionPit.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("LionPit")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "LionPit"
	folder.Parent = arenas
	local floorY: number = ctx.FloorY or 1.4

	local gates = findGates()
	local rocks: { Rock } = {}
	local lions: { Lion } = {}
	local caught: { [Player]: boolean } = {}
	local roundOver = false
	local t0 = os.clock()
	local reach = REACH_LOW

	-- players start spread around the middle of the arena
	for _, player in ipairs(ctx.Players) do
		local a = math.random() * 2 * math.pi
		local r = 30 + math.random() * 90
		local pos = Vector3.new(math.cos(a) * r, floorY + 3.5, math.sin(a) * r)
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
	end

	local function catchPlayer(player: Player, how: string)
		if roundOver or caught[player] or not ctx.IsAlive(player) then
			return
		end
		caught[player] = true
		ctx.SetStatus(player.Name .. how)
		task.delay(0.4, function()
			if ctx.IsAlive(player) then
				ctx.Eliminate(player)
			end
		end)
	end

	-- pick a landing spot clear of other rocks (and of the gates' runways)
	local function pickRockSpot(): Vector3?
		for _ = 1, 40 do
			local a = math.random() * 2 * math.pi
			local r = ROCK_R_MIN + math.random() * (ROCK_R_MAX - ROCK_R_MIN)
			local c = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
			local ok = true
			for _, rk in ipairs(rocks) do
				if (rk.center - c).Magnitude < ROCK_MIN_GAP then
					ok = false
					break
				end
			end
			if ok then
				for _, g in ipairs(gates) do
					if (g.spawn - c).Magnitude < 30 then
						ok = false
						break
					end
				end
			end
			if ok then
				return c
			end
		end
		return nil
	end

	local pendingRocks = 0
	local function dropRock()
		local c = pickRockSpot()
		if not c then
			return
		end
		pendingRocks += 1
		-- reserve the spot now so two rocks never pick the same place
		local rock = buildRock(folder, Vector3.new(c.X, 0, c.Z))
		table.insert(rocks, rock)
		local landCF = rock.root.CFrame
		rock.root.CFrame = landCF + Vector3.new(0, ROCK_DROP_HEIGHT, 0)
		local shadow = part(folder, "RockShadow", Vector3.new(0.2, ROCK_R * 2 + 2, ROCK_R * 2 + 2), CFrame.new(c.X, SAND_TOP + 0.08, c.Z) * CFrame.Angles(0, 0, math.rad(90)), WARN_COLOR, Enum.Material.Neon, Enum.PartType.Cylinder)
		shadow.Transparency = 0.45
		task.spawn(function()
			local w0 = os.clock()
			while os.clock() - w0 < ROCK_WARN - ROCK_FALL and not roundOver do
				shadow.Transparency = 0.3 + 0.35 * (math.sin((os.clock() - w0) * 14) * 0.5 + 0.5)
				task.wait()
			end
			local f0 = os.clock()
			while not roundOver do
				local k = math.clamp((os.clock() - f0) / ROCK_FALL, 0, 1)
				rock.root.CFrame = landCF + Vector3.new(0, ROCK_DROP_HEIGHT * (1 - k * k), 0)
				shadow.Transparency = 0.3 + 0.6 * k
				if k >= 1 then
					break
				end
				task.wait()
			end
			shadow:Destroy()
			pendingRocks -= 1
			if roundOver then
				return
			end
			rock.landed = true
			dust(folder, c)
			-- anyone under it is crushed; lions under it are gone
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and (flat(root.Position) - c).Magnitude < ROCK_R and feetHeight(root) < STEPS[3][2] then
					catchPlayer(player, " was crushed by a falling rock!")
				end
			end
			for i = #lions, 1, -1 do
				local l = lions[i]
				if (l.pos - c).Magnitude < ROCK_R then
					l.model:Destroy()
					table.remove(lions, i)
				end
			end
		end)
	end

	-- which landed rock (if any) a point is standing over
	local function rockUnder(p: Vector3): Rock?
		for _, rk in ipairs(rocks) do
			if rk.landed and (flat(p) - rk.center).Magnitude < ROCK_R + 1 then
				return rk
			end
		end
		return nil
	end

	local function speedNow(t: number): number
		local k = math.clamp(t / ROUND_TIME, 0, 1)
		return LION_SPEED_START + (LION_SPEED_END - LION_SPEED_START) * k
	end

	-- a step of lion movement
	local function stepLion(l: Lion, dt: number, now: number, t: number, alive: { Player })
		if l.state == "pounce" then
			local k = (now - l.pounceT) / 0.5
			if k >= 1 then
				l.state = "hunt"
				placeLion(l, 0, 0)
			else
				placeLion(l, math.sin(k * math.pi) * 3, -math.sin(k * math.pi) * 0.5)
			end
			return
		end
		local speed = speedNow(t)
		local goal: Vector3
		if l.state == "enter" then
			goal = l.enterFrom - flat(l.enterFrom).Unit * (ENTER_DIST + 5)
			if (l.pos - l.enterFrom).Magnitude >= ENTER_DIST then
				l.state = "hunt"
			end
		else
			-- choose a target: nearest player in reach, else nearest player at all (to prowl around their rock)
			if now >= l.nextRetarget or not (l.target and table.find(alive, l.target)) then
				l.nextRetarget = now + RETARGET
				local best: Player? = nil
				local bestD, bestReach = math.huge, false
				for _, player in ipairs(alive) do
					local root = ctx.GetRoot(player)
					if root and not caught[player] then
						local d = (flat(root.Position) - l.pos).Magnitude
						local inReach = feetHeight(root) < reach
						-- players in reach always win over players out of reach
						if (inReach and not bestReach) or (inReach == bestReach and d < bestD) then
							best, bestD, bestReach = player, d, inReach
						end
					end
				end
				l.target = best
			end
			goal = Vector3.zero
			local root = l.target and ctx.GetRoot(l.target)
			if root then
				local tp = flat(root.Position)
				local rk = if feetHeight(root) >= reach then rockUnder(tp) else nil
				if rk then
					-- out of reach on a rock: circle its base
					local off = l.pos - rk.center
					local ang = math.atan2(off.Z, off.X) + l.orbit * (speed / (ROCK_R + 3)) * dt * 0.6
					goal = rk.center + Vector3.new(math.cos(ang), 0, math.sin(ang)) * (ROCK_R + 3)
				else
					goal = tp
				end
			end
		end
		local to = goal - l.pos
		local dist = to.Magnitude
		if dist > 0.5 then
			local want = to.Unit
			l.look = (l.look + (want - l.look) * math.min(1, LION_TURN * dt))
			if l.look.Magnitude < 0.01 then
				l.look = want
			end
			l.look = l.look.Unit
			local move = l.look * math.min(dist, speed * dt)
			l.pos += move
		end
		-- stay out of rocks, apart from each other and inside the arena
		for _, rk in ipairs(rocks) do
			if rk.landed then
				local off = l.pos - rk.center
				local m = off.Magnitude
				if m < ROCK_R + 2.5 and m > 0.01 then
					l.pos = rk.center + off.Unit * (ROCK_R + 2.5)
				end
			end
		end
		if l.pos.Magnitude > ARENA_R and l.state ~= "enter" then
			l.pos = l.pos.Unit * ARENA_R
		end
		l.bob += dt * speed * 0.9
		placeLion(l, math.abs(math.sin(l.bob)) * 0.35, math.sin(l.bob * 2) * 0.04)
	end

	local function separate()
		for i = 1, #lions do
			local a = lions[i]
			for j = i + 1, #lions do
				local b = lions[j]
				local off = a.pos - b.pos
				local d = off.Magnitude
				if d < LION_GAP and d > 0.01 then
					local push = off.Unit * (LION_GAP - d) * 0.5
					a.pos += push
					b.pos -= push
				end
			end
		end
	end

	local stepConn = RunService.Heartbeat:Connect(function(dt)
		if roundOver then
			return
		end
		local now = os.clock()
		local t = now - t0
		local alive = ctx.GetAlive()
		for _, l in ipairs(lions) do
			stepLion(l, dt, now, t, alive)
		end
		separate()
		-- catches
		for _, player in ipairs(alive) do
			if not caught[player] then
				local root = ctx.GetRoot(player)
				if root and feetHeight(root) < reach then
					local p = flat(root.Position)
					for _, l in ipairs(lions) do
						if l.state ~= "pounce" and (l.pos - p).Magnitude < CATCH_RADIUS then
							l.state = "pounce"
							l.pounceT = now
							l.look = if (p - l.pos).Magnitude > 0.1 then (p - l.pos).Unit else l.look
							catchPlayer(player, " was caught by a lion!")
							break
						end
					end
				end
			end
		end
	end)

	-- countdown
	for i = 3, 1, -1 do
		ctx.SetStatus("Lions are coming! Climb the rocks... " .. i)
		task.wait(1)
	end
	t0 = os.clock()

	local ok, err = pcall(function()
		local n = math.max(1, #ctx.Players)
		local firstRocks = math.clamp(math.ceil(n / 4) + 2, 3, 8)
		local lionTotal = math.min(MAX_LIONS, LIONS_PER_PLAYER * n)
		local rocksDropped = 0
		local lionsOut = 0
		local nextRock = 0
		local nextLion = LIONS_FROM
		local gatesOpened = false
		local leaping = false
		local nextStatus = 0
		local msg = "Rocks are falling! Watch the red shadows!"
		while ctx.ShouldContinue() do
			local t = os.clock() - t0
			if t > ROUND_TIME then
				break
			end
			-- rocks: a first wave, then one more every few seconds
			if t >= nextRock and #rocks < MAX_ROCKS then
				dropRock()
				rocksDropped += 1
				nextRock = if rocksDropped < firstRocks then t + 0.6 else t + EXTRA_ROCK_EVERY
			end
			if not gatesOpened and t >= GATES_OPEN_AT then
				gatesOpened = true
				msg = "The gates are opening... LIONS!"
				task.spawn(animateGates, gates, 0, 1, GATE_LIFT_TIME)
			end
			if lionsOut < lionTotal and t >= nextLion and #gates > 0 then
				local g = gates[(lionsOut % #gates) + 1]
				local side = g.out:Cross(Vector3.yAxis)
				local at = g.spawn + side * ((math.random() - 0.5) * 16)
				table.insert(lions, buildLion(folder, at, -g.out))
				lionsOut += 1
				nextLion = t + LION_EVERY
				if lionsOut == lionTotal then
					msg = "Climb a rock! Lions can't reach the second step!"
				end
			end
			if not leaping and t >= LEAP_AT then
				leaping = true
				reach = REACH_HIGH
				msg = "The lions are leaping higher! Get to the TOP of a rock!"
			end
			if t >= nextStatus then
				nextStatus = t + 0.5
				local left = 0
				for _, p in ipairs(ctx.GetAlive()) do
					if not caught[p] then
						left += 1
					end
				end
				ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_TIME - t))))
			end
			task.wait(0.1)
		end
	end)
	if not ok then
		warn("Lion Pit error: " .. tostring(err))
	end
	roundOver = true

	local winners: { Player } = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not caught[p] then
			table.insert(winners, p)
		end
	end

	-- after everyone has been moved out: clear the lions and rocks and close the gates
	task.delay(0.5, function()
		stepConn:Disconnect()
		folder:Destroy()
		if gateLift > 0 then
			animateGates(gates, gateLift, 0, 1.5)
		end
		liftGates(gates, 0) -- exactly back where they were
	end)
	return winners
end

return LionPit
