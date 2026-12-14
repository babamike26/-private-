-- LavaRising (ModuleScript in ServerStorage > MiniGames)
-- The arena floor splits open and a siege tower rises out of the lava pit.
-- A glass barrier rises around the arena to hold the lava in (without blocking the crowd's view).
-- Lava climbs up the pit, then floods the whole arena. Climb the tower - three ways up:
--   inside switchback stairs, the outside spiral ramp, or the center climbing ladder.
-- Touch the lava and you burn. Everyone still above the lava when time runs out wins.
-- Uses ServerStorage.MiniGameAssets.SiegeTower and .LavaBarrier (built in their final, raised positions).

local Debris = game:GetService("Debris")

local LavaRising = {}
LavaRising.Name = "Lava Rising"
LavaRising.Description = "A siege tower rises from the arena! Climb it before the lava floods the Colosseum. Stay above the lava to win!"

local LAVA_START = -40     -- lava surface in the pit
local LAVA_FLOOR = -1      -- lava reaches the arena floor at the end of phase 1
local LAVA_MAX = 110       -- tower top deck is at about 118
local PHASE1 = 22          -- seconds for the lava to fill the pit (time to reach the tower)
local PHASE2 = 75          -- seconds for the lava to rise from the floor to LAVA_MAX
local HOLD = 5             -- seconds at the top before the round ends
local TOWER_DROP = 175     -- the tower waits this far below its raised position
local GLASS_DROP = 127     -- the glass waits this far down (hidden under the arena floor)
local DOOR_SLIDE = 42      -- the floor only opens enough for the tower
local ARENA_R = 210        -- lava radius (just inside the glass)
local BURN_TIME = 1.2
local SPLASH_SOUND = "rbxasset://sounds/splat.wav"
local UP = CFrame.Angles(0, 0, math.rad(90))

-- ===== helpers =====
local function animatePivot(model, fromCF, toCF, seconds)
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		if not model.Parent then return end
		local t = i / steps
		local e = t * t * (3 - 2 * t)
		model:PivotTo(fromCF:Lerp(toCF, e))
		task.wait(1 / 30)
	end
end

local function getFloor()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

local function getDoors()
	local floor = getFloor()
	local doors = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:GetAttribute("ClosedPivot") then table.insert(doors, door) end
		end
	end
	return doors
end

local function placeDoors(doors, amount)
	for _, door in ipairs(doors) do
		local closed = door:GetAttribute("ClosedPivot")
		local dir = door:GetAttribute("SlideX") or 1
		local drop = math.min(1, amount * 3) * 3.2
		local slide = math.max(0, (amount - 1 / 3) * 1.5) * DOOR_SLIDE
		door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
	end
end

local function moveDoors(open, seconds)
	local doors = getDoors()
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		local t = i / steps
		local e = t * t * (3 - 2 * t)
		placeDoors(doors, open and e or (1 - e))
		task.wait(1 / 30)
	end
end

local function setPitOpen(on)
	local floor = getFloor()
	local pit = floor and floor:FindFirstChild("LavaPit")
	if pit then
		pit:SetAttribute("Open", on)
		for _, l in ipairs(pit:GetDescendants()) do
			if l:IsA("PointLight") then l.Enabled = on end
		end
	end
end

-- ===== the rising lava =====
local function makeLava(parent)
	local m = Instance.new("Model")
	m.Name = "RisingLava"
	local movers = {}
	local function mk(name, size, cf, color, mat, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		if shape then p.Shape = shape end
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.Parent = m
		return p
	end
	local body = mk("LavaBody", Vector3.new(1, ARENA_R * 2, ARENA_R * 2), CFrame.new(0, LAVA_START, 0) * UP, Color3.fromRGB(255, 90, 15), Enum.Material.CrackedLava, Enum.PartType.Cylinder)
	local glow = mk("LavaGlow", Vector3.new(0.3, ARENA_R * 2 - 2, ARENA_R * 2 - 2), CFrame.new(0, 0.15, 0) * UP, Color3.fromRGB(255, 130, 30), Enum.Material.Neon, Enum.PartType.Cylinder)
	glow.Transparency = 0.6
	table.insert(movers, { part = glow, base = glow.CFrame })
	for k = 0, 8 do
		local a = k / 8 * 2 * math.pi
		local r = k == 0 and 0 or 120
		local h = mk("LavaLight", Vector3.new(1, 1, 1), CFrame.new(math.cos(a) * r, 8, math.sin(a) * r), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		h.Transparency = 1
		local l = Instance.new("PointLight")
		l.Range = 60
		l.Brightness = 2.5
		l.Color = Color3.fromRGB(255, 110, 35)
		l.Parent = h
		table.insert(movers, { part = h, base = h.CFrame })
	end
	for k = 0, 11 do
		local a = k / 12 * 2 * math.pi
		local r = (k % 2 == 0) and 90 or 170
		local fx = mk("FXEmitter", Vector3.new(36, 1, 36), CFrame.new(math.cos(a) * r, 0.5, math.sin(a) * r), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		fx.Transparency = 1
		local e = Instance.new("ParticleEmitter")
		e.Name = "Embers"
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(0.6, 0.1)
		e.Lifetime = NumberRange.new(2.5, 4)
		e.Speed = NumberRange.new(6, 14)
		e.SpreadAngle = Vector2.new(20, 20)
		e.Acceleration = Vector3.new(0, 3, 0)
		e.Rate = 10
		e.Parent = fx
		local f = Instance.new("Fire")
		f.Size = 14
		f.Heat = 14
		f.Color = Color3.fromRGB(255, 120, 20)
		f.SecondaryColor = Color3.fromRGB(255, 40, 0)
		f.Parent = fx
		table.insert(movers, { part = fx, base = fx.CFrame })
	end
	m.Parent = parent
	-- surface lights/flames/embers only show once the lava is over the arena floor
	local effects = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("PointLight") or d:IsA("Fire") or d:IsA("ParticleEmitter") then
			table.insert(effects, d)
		end
	end
	local effectsOn = nil
	local function setLevel(y)
		local on = y > -0.5
		if on ~= effectsOn then
			effectsOn = on
			for _, e in ipairs(effects) do e.Enabled = on end
		end
		local bottom = LAVA_START - 8
		local h = math.max(1, y - bottom)
		body.Size = Vector3.new(h, ARENA_R * 2, ARENA_R * 2)
		body.CFrame = CFrame.new(0, bottom + h / 2, 0) * UP
		for _, mv in ipairs(movers) do
			mv.part.CFrame = mv.base + Vector3.new(0, y, 0)
		end
	end
	setLevel(LAVA_START)
	return m, setLevel
end

-- fiery splash where a player hits the lava, and sets them on fire
local function lavaSplash(root, lavaY)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.Position = Vector3.new(root.Position.X, lavaY + 0.5, root.Position.Z)
	holder.Parent = workspace
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 100), Color3.fromRGB(255, 70, 10))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.8, 0.1)
	sparks.Lifetime = NumberRange.new(0.6, 1.3)
	sparks.Speed = NumberRange.new(22, 40)
	sparks.SpreadAngle = Vector2.new(50, 50)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Rate = 0
	sparks.Parent = holder
	sparks:Emit(50)
	local blob = Instance.new("ParticleEmitter")
	blob.Texture = "rbxasset://textures/particles/fire_main.dds"
	blob.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 50, 0))
	blob.LightEmission = 0.8
	blob.Size = NumberSequence.new(4, 9)
	blob.Transparency = NumberSequence.new(0.1, 1)
	blob.Lifetime = NumberRange.new(0.5, 1)
	blob.Speed = NumberRange.new(8, 16)
	blob.SpreadAngle = Vector2.new(70, 70)
	blob.EmissionDirection = Enum.NormalId.Top
	blob.Rate = 0
	blob.Parent = holder
	blob:Emit(20)
	local sound = Instance.new("Sound")
	sound.SoundId = SPLASH_SOUND
	sound.Volume = 1
	sound.PlaybackSpeed = 0.55
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 2.5)
	local fire = Instance.new("Fire")
	fire.Name = "LavaFire"
	fire.Size = 8
	fire.Heat = 15
	fire.Parent = root
end

function LavaRising.Run(ctx)
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	for _, n in ipairs({ "SiegeTower", "LavaBarrier", "RisingLava" }) do
		local old = arenas:FindFirstChild(n)
		if old then old:Destroy() end
	end
	local assets = game:GetService("ServerStorage"):WaitForChild("MiniGameAssets")
	local tower = assets.SiegeTower:Clone()
	local towerUp = tower:GetPivot()
	local towerDown = towerUp - Vector3.new(0, TOWER_DROP, 0)
	tower:PivotTo(towerDown)
	tower.Parent = arenas
	local glass = assets.LavaBarrier:Clone()
	local glassUp = glass:GetPivot()
	local glassDown = glassUp - Vector3.new(0, GLASS_DROP, 0)
	glass:PivotTo(glassDown)
	glass.Parent = arenas
	local lava, setLevel = makeLava(arenas)
	local lavaY = LAVA_START

	-- players start on the sand around the arena, facing the middle
	for _, player in ipairs(ctx.Players) do
		local a = math.random() * 2 * math.pi
		local r = 135 + math.random() * 45
		local pos = Vector3.new(math.cos(a) * r, 5, math.sin(a) * r)
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, 5, 0)))
	end
	local focus = game:GetService("ReplicatedStorage"):FindFirstChild("CameraFocus")
	if focus then
		task.delay(0.3, function()
			for _, player in ipairs(ctx.Players) do
				if typeof(player) == "Instance" then -- test bots have no client
					focus:FireClient(player, Vector3.new(0, 40, 0))
				end
			end
		end)
	end

	-- the reveal: floor splits, glass and tower rise
	setPitOpen(true)
	task.spawn(moveDoors, true, 4)
	task.spawn(animatePivot, glass, glassDown, glassUp, 6)
	task.spawn(function()
		task.wait(1.5)
		animatePivot(tower, towerDown, towerUp, 7)
	end)
	for i = 3, 1, -1 do
		ctx.SetStatus("The siege tower rises... " .. i)
		task.wait(1)
	end

	local burning = {}
	local roundOver = false
	local ok, err = pcall(function()
		local t0 = os.clock()
		local total = PHASE1 + PHASE2 + HOLD
		local nextStatus = 0
		while ctx.ShouldContinue() do
			local t = os.clock() - t0
			if t > total then break end
			if t < PHASE1 then
				lavaY = LAVA_START + (LAVA_FLOOR - LAVA_START) * (t / PHASE1)
			elseif t < PHASE1 + PHASE2 then
				lavaY = LAVA_FLOOR + (LAVA_MAX - LAVA_FLOOR) * ((t - PHASE1) / PHASE2)
			else
				lavaY = LAVA_MAX
			end
			setLevel(lavaY)
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if not root then
					ctx.Eliminate(player)
				elseif not burning[player] and root.Position.Y < lavaY + 2.5 then
					burning[player] = true
					lavaSplash(root, lavaY)
					task.delay(BURN_TIME, function()
						local f = root:FindFirstChild("LavaFire")
						if f then f:Destroy() end
						if not roundOver and ctx.IsAlive(player) then
							ctx.Eliminate(player)
						end
					end)
				end
			end
			if t >= nextStatus then
				nextStatus = t + 0.5
				local left = 0
				for _, p in ipairs(ctx.GetAlive()) do
					if not burning[p] then left += 1 end
				end
				local msg = t < PHASE1 and "Climb the tower! Lava filling the pit" or "Lava Rising"
				ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(total - t))))
			end
			task.wait(0.1)
		end
	end)
	if not ok then
		warn("Lava Rising error: " .. tostring(err))
	end
	roundOver = true
	local winners = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not burning[p] then table.insert(winners, p) end
	end

	-- reset after everyone has been moved out: drain, lower, close
	task.delay(0.5, function()
		local fromY = lavaY
		local steps = 5 * 30
		for i = 1, steps do
			local t = i / steps
			setLevel(fromY + (LAVA_START - fromY) * (t * t * (3 - 2 * t)))
			task.wait(1 / 30)
		end
		local done = 0
		task.spawn(function() animatePivot(tower, tower:GetPivot(), towerDown, 6) done += 1 end)
		task.spawn(function() animatePivot(glass, glass:GetPivot(), glassDown, 5) done += 1 end)
		while done < 2 do task.wait(0.1) end
		moveDoors(false, 3.5)
		setPitOpen(false)
		tower:Destroy()
		glass:Destroy()
		lava:Destroy()
	end)
	return winners
end

return LavaRising
