--!strict
-- GladiatorGauntlet (ModuleScript in ServerStorage > MiniGames)
-- A walled running track in a ring on the arena floor (open on top, so everyone in the stands can watch).
-- The track is 48 studs wide (room for 20 runners). It climbs steadily all the way round (14 studs per lap) and
-- drops off a ledge at the finish line, so nobody can run the course backwards: going back over the line means
-- climbing a 14-stud cliff. Run three laps through four trap zones:
--   Spike traps: floor pads glow red, then spikes shoot up.
--   Swinging blades: pendulum blades swing across the track.
--   Lava jumps: a strip of lava with stepping stones; touch the lava and you're sent back to the start of it.
--   Rolling boulders: boulders roll down the track towards the runners.
-- Every trap hit knocks you back and costs a life; the third hit knocks you out. After a hit you can't be hit
-- again for a moment. The first player to finish all three laps wins; at the time limit, whoever is furthest ahead wins.
-- Everything is made by this script and removed after the round. The map is not touched.
-- Client: StarterPlayerScripts > GauntletClient (applies knockback, shows lives). Remote: ReplicatedStorage.Gauntlet.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")

local GladiatorGauntlet = {}
GladiatorGauntlet.Name = "Gladiator Gauntlet"
GladiatorGauntlet.Description = "Run three laps of the trap-filled track! Blades, spikes, lava and boulders: 3 hits and you're out. First to finish wins!"

-- round
local COUNTDOWN = 3
local ROUND_LIMIT = 240
local LAPS = 3
local LIVES = 3
local INVULNERABLE = 1.5 -- seconds after a hit

-- track (angles in degrees, runners go the way the angle grows)
local R_IN = 60
local R_OUT = 108
local R_MID = (R_IN + R_OUT) / 2
local WALL_H = 12 -- too high to jump onto, even from a stepping stone
local WALL_T = 1.5
local WALL_SEGMENTS = 96
local RISE = 14 -- the track climbs this much over one lap, then drops back down at the finish line

-- zones
local SPIKE_FROM, SPIKE_TO = 28, 58
local BLADE_ANGLES = { 78, 90, 102, 114 }
local LAVA_FROM, LAVA_TO = 148, 192
local BOULDER_FROM, BOULDER_TO = 320, 228 -- boulders roll from 320 back to 228 (against the runners)

-- spikes
local SPIKE_ROWS = 5
local SPIKE_COLS = 6
local SPIKE_CYCLE = 2.4
local SPIKE_WARN = 0.7
local SPIKE_UP = 0.8

-- blades
local BLADE_PIVOT_H = 28
local BLADE_ARM = 24
local BLADE_SWING = math.rad(72) -- reaches 23 studs either side of the middle of the track
local BLADE_PERIOD = 2.2

-- boulders
local BOULDER_SIZE = 8
local BOULDER_SPEED = 22
local BOULDER_EVERY = 1.0

-- knockback
local PUSH_BACK = 42
local PUSH_UP = 30

local STONE = Color3.fromRGB(176, 160, 132)
local STONE_DARK = Color3.fromRGB(140, 124, 98)
local IRON = Color3.fromRGB(70, 70, 76)
local WOOD = Color3.fromRGB(120, 84, 48)
local LAVA = Color3.fromRGB(255, 110, 20)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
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

local function at(deg: number, r: number, y: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

local function radial(deg: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

local function tangent(deg: number): Vector3 -- the running direction
	local a = math.rad(deg)
	return Vector3.new(-math.sin(a), 0, math.cos(a))
end

-- a CFrame at a point on the track, facing the running direction
local function trackCF(deg: number, r: number, y: number): CFrame
	local p = at(deg, r, y)
	return CFrame.lookAt(p, p + tangent(deg))
end

local function angleOf(p: Vector3): number
	return math.deg(math.atan2(p.Z, p.X)) % 360
end

local function inArc(deg: number, from: number, to: number): boolean
	local lo, hi = math.min(from, to), math.max(from, to)
	return deg >= lo and deg <= hi
end

function GladiatorGauntlet.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("GladiatorGauntlet")
	if old then
		old:Destroy()
	end
	-- the height of the track surface at an angle: it climbs all the way round
	local function H(deg: number): number
		return floorY + RISE * ((deg % 360) / 360)
	end

	local folder = Instance.new("Folder")
	folder.Name = "GladiatorGauntlet"
	folder.Parent = arenas
	local fx = Instance.new("Folder")
	fx.Name = "Effects"
	fx.Parent = folder

	local oldRemote = ReplicatedStorage:FindFirstChild("Gauntlet")
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Gauntlet"
	remote:SetAttribute("Lives", LIVES)
	remote.Parent = ReplicatedStorage

	-- ===== the track: a climbing floor, walls on both sides, open on top =====
	for i = 0, WALL_SEGMENTS - 1 do
		local deg = (i + 0.5) * 360 / WALL_SEGMENTS
		local top = H(deg)
		-- the floor: a solid block from the arena floor up to the track surface (small steps, too low to notice)
		local slabH = math.max(0.2, top - floorY)
		local slabLen = 2 * R_OUT * math.sin(math.rad(180 / WALL_SEGMENTS)) + 0.6
		part(folder, "Floor", Vector3.new(slabLen, slabH, R_OUT - R_IN + 0.4), trackCF(deg, R_MID, top - slabH / 2) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(205, 180, 140), Enum.Material.Sand)
		local wallH = top - floorY + WALL_H
		for _, r in ipairs({ R_IN - WALL_T / 2, R_OUT + WALL_T / 2 }) do
			local len = 2 * r * math.sin(math.rad(180 / WALL_SEGMENTS)) + 0.6
			part(folder, "Wall", Vector3.new(len, wallH, WALL_T), trackCF(deg, r, floorY + wallH / 2) * CFrame.Angles(0, math.rad(90), 0), if i % 2 == 0 then STONE else STONE_DARK, Enum.Material.Cobblestone)
		end
		-- a cap stone on top of every other segment of the outer wall, for looks
		if i % 2 == 0 then
			local cap = part(folder, "Cap", Vector3.new(2.5, 1, 2.5), CFrame.new(at(deg, R_OUT + WALL_T / 2, top + WALL_H + 0.5)), STONE_DARK, Enum.Material.Cobblestone)
			cap.CanCollide = false
		end
	end
	-- start / finish line and an arch over it
	local line = part(folder, "FinishLine", Vector3.new(R_OUT - R_IN, 0.2, 2), trackCF(0, R_MID, H(0) + 0.1), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	line.CanCollide = false
	line.CanQuery = false
	for _, r in ipairs({ R_IN + 1, R_OUT - 1 }) do
		part(folder, "ArchPost", Vector3.new(2, 22, 2), CFrame.new(at(0, r, floorY + 11)), STONE, Enum.Material.Marble)
	end
	local banner = part(folder, "Banner", Vector3.new(R_OUT - R_IN, 3, 0.6), trackCF(0, R_MID, floorY + 21), Color3.fromRGB(170, 30, 30), Enum.Material.Fabric)
	banner.CanCollide = false

	-- ===== spike traps =====
	type Pad = { pad: BasePart, spikes: { BasePart }, cf: CFrame, size: Vector3, phase: number }
	local pads: { Pad } = {}
	do
		local width = (R_OUT - R_IN) / SPIKE_COLS
		for row = 0, SPIKE_ROWS - 1 do
			local deg = SPIKE_FROM + (row + 0.5) * (SPIKE_TO - SPIKE_FROM) / SPIKE_ROWS
			local arcLen = math.rad((SPIKE_TO - SPIKE_FROM) / SPIKE_ROWS) * R_MID
			for col = 0, SPIKE_COLS - 1 do
				local r = R_IN + (col + 0.5) * width
				local size = Vector3.new(width - 0.6, 0.4, arcLen - 0.6)
				local cf = trackCF(deg, r, H(deg) + 0.2)
				local pad = part(folder, "SpikePad", size, cf, IRON, Enum.Material.DiamondPlate)
				pad.CanCollide = false
				local spikes: { BasePart } = {}
				for sx = -1, 1 do
					for sz = -1, 1 do
						local s = part(folder, "Spike", Vector3.new(0.8, 3, 0.8), cf * CFrame.new(sx * size.X / 3, -1.4, sz * size.Z / 3), Color3.fromRGB(200, 200, 205), Enum.Material.Metal)
						s.CanCollide = false
						s.CanQuery = false
						table.insert(spikes, s)
					end
				end
				-- a wave of spikes that runs down the zone, alternate columns offset
				table.insert(pads, { pad = pad, spikes = spikes, cf = cf, size = size, phase = row * 0.45 + (col % 2) * 1.2 })
			end
		end
	end

	-- ===== swinging blades =====
	type Blade = { deg: number, arm: BasePart, blade: BasePart, phase: number }
	local blades: { Blade } = {}
	for i, deg in ipairs(BLADE_ANGLES) do
		-- a beam across the track holds the pivot
		part(folder, "BladeBeam", Vector3.new(R_OUT - R_IN + 4, 1.5, 1.5), trackCF(deg, R_MID, H(deg) + BLADE_PIVOT_H + 0.75), WOOD, Enum.Material.Wood)
		local postH = H(deg) - floorY + BLADE_PIVOT_H + 1.5
		for _, r in ipairs({ R_IN - 1, R_OUT + 1 }) do
			part(folder, "BladePost", Vector3.new(1.5, postH, 1.5), CFrame.new(at(deg, r, floorY + postH / 2)), WOOD, Enum.Material.Wood)
		end
		local arm = part(folder, "BladeArm", Vector3.new(0.6, BLADE_ARM, 0.6), CFrame.new(), IRON, Enum.Material.Metal)
		arm.CanCollide = false
		arm.CanQuery = false
		local blade = part(folder, "Blade", Vector3.new(7, 3.2, 0.5), CFrame.new(), Color3.fromRGB(215, 215, 222), Enum.Material.Metal)
		blade.CanCollide = false
		blade.CanQuery = false
		table.insert(blades, { deg = deg, arm = arm, blade = blade, phase = (i - 1) * 0.55 * math.pi })
	end

	-- ===== lava with stepping stones =====
	local lavaParts: { BasePart } = {}
	do
		local steps = 8
		for k = 0, steps - 1 do
			local deg = LAVA_FROM + (k + 0.5) * (LAVA_TO - LAVA_FROM) / steps
			local arcLen = math.rad((LAVA_TO - LAVA_FROM) / steps) * (R_OUT + 1) + 0.4
			local lava = part(folder, "Lava", Vector3.new(R_OUT - R_IN, 0.6, arcLen), trackCF(deg, R_MID, H(deg) + 0.3), LAVA, Enum.Material.Neon)
			lava.CanQuery = false
			table.insert(lavaParts, lava)
		end
		local glow = Instance.new("PointLight")
		glow.Color = LAVA
		glow.Range = 30
		glow.Brightness = 2
		glow.Parent = lavaParts[math.ceil(#lavaParts / 2)]
		-- three zig-zag paths of stepping stones
		local n = 7
		for k = 0, n - 1 do
			local deg = LAVA_FROM + (k + 0.5) * (LAVA_TO - LAVA_FROM) / n
			local wob = if k % 2 == 0 then -3 else 3
			for _, r in ipairs({ 68 + wob, 84 - wob, 100 + wob }) do
				part(folder, "SteppingStone", Vector3.new(3, 6, 6), CFrame.new(at(deg, r, H(deg) + 1.5)) * CFrame.Angles(0, 0, math.rad(90)), STONE_DARK, Enum.Material.Basalt, Enum.PartType.Cylinder)
			end
		end
	end

	-- ===== boulders =====
	type Boulder = { part: BasePart, deg: number, r: number, spin: number }
	local boulders: { Boulder } = {}
	local function spawnBoulder()
		local lanes = { R_IN + 6, R_IN + 18, R_MID, R_OUT - 18, R_OUT - 6 }
		local r = lanes[math.random(1, #lanes)]
		local b = part(fx, "Boulder", Vector3.one * BOULDER_SIZE, CFrame.new(at(BOULDER_FROM, r, H(BOULDER_FROM) + BOULDER_SIZE / 2)), Color3.fromRGB(120, 108, 96), Enum.Material.Slate, Enum.PartType.Ball)
		b.CanCollide = false
		b.CanQuery = false
		table.insert(boulders, { part = b, deg = BOULDER_FROM, r = r, spin = 0 })
	end

	-- ===== players =====
	local players = ctx.Players :: { Player }
	local savedSpeed: { [Humanoid]: number } = {}
	local progress: { [Player]: number } = {} -- degrees travelled (unwrapped)
	local lastDeg: { [Player]: number } = {}
	local hits: { [Player]: number } = {}
	local lastHit: { [Player]: number } = {}
	for i, player in ipairs(players) do
		-- a grid just past the start line, 5 across
		local row = math.floor((i - 1) / 5)
		local col = (i - 1) % 5
		local deg = 2 + row * 2.2
		local r = R_IN + 6 + col * (R_OUT - R_IN - 12) / 4
		ctx.Teleport(player, trackCF(deg, r, H(deg) + 3.5))
		progress[player] = deg
		lastDeg[player] = deg
		hits[player] = 0
		player:SetAttribute("GauntletLives", LIVES)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			savedSpeed[hum] = hum.WalkSpeed
			hum.WalkSpeed = 0
		end
	end
	local function unfreeze()
		for hum, speed in pairs(savedSpeed) do
			if hum.Parent then
				hum.WalkSpeed = speed
			end
		end
	end

	local running = false
	local statusMsg, statusUntil = "", 0

	local function flash(pos: Vector3, color: Color3)
		local holder = part(fx, "Flash", Vector3.one, CFrame.new(pos), color, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(color)
		e.Size = NumberSequence.new(1.2, 0.2)
		e.Transparency = NumberSequence.new(0, 1)
		e.Lifetime = NumberRange.new(0.4, 0.8)
		e.Speed = NumberRange.new(10, 20)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 0
		e.Parent = holder
		e:Emit(25)
		Debris:AddItem(holder, 1.5)
	end

	-- a trap hit: knock back and lose a life (the third one knocks you out)
	local function hit(player: Player, push: Vector3, what: string, sendTo: CFrame?): boolean
		if not running or not ctx.IsAlive(player) then
			return false
		end
		local now = os.clock()
		if now - (lastHit[player] or -10) < INVULNERABLE then
			return false
		end
		lastHit[player] = now
		hits[player] += 1
		local left = LIVES - hits[player]
		player:SetAttribute("GauntletLives", left)
		local root = ctx.GetRoot(player)
		if root then
			flash(root.Position, Color3.fromRGB(220, 40, 40))
		end
		if left <= 0 then
			statusMsg = player.Name .. " was knocked out by the " .. what .. "!"
			statusUntil = now + 2
			ctx.Eliminate(player)
			return true
		end
		statusMsg = player.Name .. " got hit by the " .. what .. "! " .. left .. (if left == 1 then " life" else " lives") .. " left"
		statusUntil = now + 1.5
		if sendTo then
			ctx.Teleport(player, sendTo)
		else
			if TestBots.isBot(player) then
				TestBots.push(player, push)
			else
				remote:FireClient(player, "Push", push)
			end
		end
		return true
	end

	local function backPush(deg: number): Vector3
		return -tangent(deg) * PUSH_BACK + Vector3.new(0, PUSH_UP, 0)
	end

	-- ===== traps in motion =====
	local clock = 0
	local nextBoulder = 0
	local stepConn = RunService.Heartbeat:Connect(function(dt)
		clock += dt
		local alive = ctx.GetAlive()
		-- spikes
		for _, pd in ipairs(pads) do
			local t = (clock + pd.phase) % SPIKE_CYCLE
			local warn = t >= SPIKE_CYCLE - SPIKE_UP - SPIKE_WARN and t < SPIKE_CYCLE - SPIKE_UP
			local up = t >= SPIKE_CYCLE - SPIKE_UP
			pd.pad.Color = if warn or up then Color3.fromRGB(200, 40, 30) else IRON
			for _, s in ipairs(pd.spikes) do
				local local0 = pd.cf:PointToObjectSpace(s.Position)
				s.CFrame = pd.cf * CFrame.new(local0.X, if up then 1.5 else -1.4, local0.Z)
			end
			if up and running then
				for _, player in ipairs(alive) do
					local root = ctx.GetRoot(player)
					if root then
						local lp = pd.cf:PointToObjectSpace(root.Position)
						if math.abs(lp.X) < pd.size.X / 2 + 0.8 and math.abs(lp.Z) < pd.size.Z / 2 + 0.8 and lp.Y < 5.5 then
							hit(player, backPush(angleOf(root.Position)) + Vector3.new(0, 15, 0), "spikes")
						end
					end
				end
			end
		end
		-- blades
		for _, b in ipairs(blades) do
			local theta = math.sin(clock * 2 * math.pi / BLADE_PERIOD + b.phase) * BLADE_SWING
			local pivot = at(b.deg, R_MID, H(b.deg) + BLADE_PIVOT_H)
			local out = radial(b.deg)
			local down = (out * math.sin(theta) - Vector3.yAxis * math.cos(theta)).Unit
			local tan = tangent(b.deg)
			local armMid = pivot + down * (BLADE_ARM / 2)
			local bladePos = pivot + down * (BLADE_ARM + 0.5)
			-- X along the track, Y along the arm (up towards the pivot), Z the way it swings
			local up = -down
			local swingDir = tan:Cross(up).Unit
			b.arm.CFrame = CFrame.fromMatrix(armMid, tan, up, swingDir)
			b.blade.CFrame = CFrame.fromMatrix(bladePos, tan, up, swingDir)
			if running then
				for _, player in ipairs(alive) do
					local root = ctx.GetRoot(player)
					if root then
						local lp = b.blade.CFrame:PointToObjectSpace(root.Position)
						if math.abs(lp.X) < 3.5 + 1 and math.abs(lp.Y) < 1.6 + 2.6 and math.abs(lp.Z) < 0.25 + 1.6 then
							local side = if lp.Z > 0 then swingDir else -swingDir
							local vel = math.cos(clock * 2 * math.pi / BLADE_PERIOD + b.phase)
							local dir = if math.abs(vel) > 0.2 then swingDir * math.sign(vel) else side
							hit(player, Vector3.new(dir.X, 0, dir.Z).Unit * PUSH_BACK * 1.1 - tan * 12 + Vector3.new(0, PUSH_UP, 0), "blade")
						end
					end
				end
			end
		end
		-- boulders roll back down the track
		if running and clock >= nextBoulder then
			spawnBoulder()
			nextBoulder = clock + BOULDER_EVERY * (0.7 + math.random() * 0.6)
		end
		for i = #boulders, 1, -1 do
			local bo = boulders[i]
			local step = math.deg(BOULDER_SPEED * dt / bo.r)
			bo.deg -= step
			bo.spin += BOULDER_SPEED * dt / (BOULDER_SIZE / 2)
			if bo.deg <= BOULDER_TO then
				flash(bo.part.Position, Color3.fromRGB(150, 140, 120))
				bo.part:Destroy()
				table.remove(boulders, i)
			else
				local pos = at(bo.deg, bo.r, H(bo.deg) + BOULDER_SIZE / 2)
				bo.part.CFrame = CFrame.lookAt(pos, pos - tangent(bo.deg)) * CFrame.Angles(-bo.spin, 0, 0)
				if running then
					for _, player in ipairs(alive) do
						local root = ctx.GetRoot(player)
						if root and (root.Position - pos).Magnitude < BOULDER_SIZE / 2 + 2 then
							hit(player, -tangent(bo.deg) * PUSH_BACK * 1.2 + Vector3.new(0, PUSH_UP + 10, 0), "boulder")
						end
					end
				end
			end
		end
		-- lava: touch it and you're sent back to the start of the lava
		if running then
			for _, player in ipairs(alive) do
				local root = ctx.GetRoot(player)
				if root then
					local p = root.Position
					local r = Vector3.new(p.X, 0, p.Z).Magnitude
					if r > R_IN and r < R_OUT and inArc(angleOf(p), LAVA_FROM, LAVA_TO) and p.Y < H(angleOf(p)) + 4.4 then
						flash(p, LAVA)
						hit(player, Vector3.zero, "lava", trackCF(LAVA_FROM - 4, math.clamp(r, R_IN + 3, R_OUT - 3), H(LAVA_FROM - 4) + 3.5))
					end
				end
			end
		end
	end)

	-- ===== the round =====
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Gladiators, take your marks... " .. i)
			task.wait(1)
		end
		unfreeze()
		running = true
		local t0 = os.clock()
		local winner: Player? = nil
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			-- progress round the track
			local leader, best = nil, -math.huge
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root then
					local deg = angleOf(root.Position)
					local d = (deg - lastDeg[player] + 180) % 360 - 180
					lastDeg[player] = deg
					progress[player] += d
					if progress[player] >= LAPS * 360 then
						winner = player
						break
					end
					if progress[player] > best then
						leader, best = player, progress[player]
					end
				end
			end
			if winner then
				break
			end
			local alive = #ctx.GetAlive()
			if alive == 0 then
				break
			end
			if os.clock() < statusUntil then
				ctx.SetStatus(statusMsg)
			else
				local lap = if leader then math.clamp(math.floor(best / 360) + 1, 1, LAPS) else 1
				ctx.SetStatus(string.format("Run the Gauntlet! Leader: %s (lap %d/%d) | %d left | %ds", if leader then leader.Name else "-", lap, LAPS, alive, math.max(0, math.ceil(ROUND_LIMIT - t))))
			end
			task.wait(0.1)
		end
		running = false
		if winner then
			ctx.SetStatus(winner.Name .. " finished the Gauntlet and wins!")
			table.insert(winners, winner)
		else
			local best, bestP = nil, -math.huge
			for _, player in ipairs(ctx.GetAlive()) do
				if progress[player] > bestP then
					best, bestP = player, progress[player]
				end
			end
			if best then
				ctx.SetStatus("Time's up! " .. best.Name .. " got the furthest and wins!")
				table.insert(winners, best)
			end
		end
	end)
	if not ok then
		warn("Gladiator Gauntlet error: " .. tostring(err))
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end
	running = false
	unfreeze()
	for _, player in ipairs(players) do
		player:SetAttribute("GauntletLives", nil)
	end

	-- after everyone has been moved out: clear the track
	task.delay(0.5, function()
		stepConn:Disconnect()
		remote:Destroy()
		folder:Destroy()
	end)
	return winners
end

return GladiatorGauntlet
