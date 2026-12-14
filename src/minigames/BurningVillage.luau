--!strict
-- BurningVillage (ModuleScript in ServerStorage > MiniGames)
-- A tight village of tall timber-and-plaster houses fills the middle of the arena, with a bell tower in the
-- centre. Lava rises from the arena floor. Climb the ladders on the sides of the houses and jump from roof to roof.
-- The trick: the lava sets the houses on fire one after another. A burning house loses its bottom floor every few
-- seconds and sinks down into the lava, so its roof gets lower and lower. Keep moving to houses that aren't burning.
-- Touch the lava and you're out. Last player standing wins; at the time limit everyone still standing wins.
-- Everything is made by this script and removed after the round. Server-only; no client script.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local BurningVillage = {}
BurningVillage.Name = "Burning Village"
BurningVillage.Description = "Lava is rising and the village is on fire! Climb the houses, but burning houses sink into the lava. Keep moving!"

-- round
local COUNTDOWN = 3
local CLIMB_TIME = 6 -- seconds before the lava starts to rise
local ROUND_LIMIT = 150
local CHECK = 0.1

-- lava
local LAVA_R = 218
local LAVA_TOP = 30 -- the lava rises to this height (above the arena floor) by the end of the round
local LAVA_KILL = 2 -- you're out when your root part is this close to the lava

-- village
local PITCH = 22 -- house footprint 16 + 6-stud alleys
local FOOTPRINT = 16
local VILLAGE_R = 120
local FLOOR_H = 4.5 -- one storey: one jump high, so you can hop up a storey onto the next roof
local MIN_FLOORS, MAX_FLOORS = 3, 8
local TOWER_FLOORS = 12

-- burning
local FIRST_FIRE = 8 -- the first houses catch fire this many seconds after the lava starts
local LAST_FIRE = 115 -- and the last ones by this time
local TOWER_FIRE = 100 -- the bell tower lasts longest
local BURN_STEP_MIN, BURN_STEP_MAX = 5, 8 -- seconds between storeys burning away
local SINK_TIME = 0.7

local PLASTER = Color3.fromRGB(226, 212, 180)
local PLASTER_DARK = Color3.fromRGB(198, 180, 146)
local TIMBER = Color3.fromRGB(92, 62, 38)
local STONE = Color3.fromRGB(150, 140, 125)
local ROOF = Color3.fromRGB(150, 72, 44)
local CHARRED = Color3.fromRGB(45, 32, 26)
local LAVA = Color3.fromRGB(255, 100, 20)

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

-- a house is a stack of storeys (bottom first). Each storey has its block and a piece of ladder on one side.
type Storey = { parts: { BasePart } }
type House = { model: Model, storeys: { Storey }, fireAt: number, step: number, nextBurn: number, burning: boolean, fire: Fire?, smoke: Smoke? }

local function buildHouse(parent: Instance, base: Vector3, floors: number, rng: Random, tower: boolean): House
	local model = Instance.new("Model")
	model.Name = if tower then "BellTower" else "House"
	model.Parent = parent
	local storeys: { Storey } = {}
	local size = if tower then FOOTPRINT + 4 else FOOTPRINT
	-- the ladder goes up one side, chosen at random
	local sides = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }
	local ladderSide = sides[rng:NextInteger(1, 4)]
	local wallColor = if rng:NextNumber() < 0.5 then PLASTER else PLASTER_DARK
	for k = 1, floors do
		local y = base.Y + (k - 0.5) * FLOOR_H
		local color = if tower then STONE elseif k % 2 == 0 then wallColor else TIMBER
		local mat = if tower then Enum.Material.Cobblestone elseif k % 2 == 0 then Enum.Material.Plaster else Enum.Material.WoodPlanks
		if k == floors and not tower then
			color = ROOF
			mat = Enum.Material.Slate
		end
		local block = part(model, "Storey", Vector3.new(size, FLOOR_H, size), CFrame.new(base.X, y, base.Z), color, mat)
		local ladder = Instance.new("TrussPart")
		ladder.Name = "Ladder"
		ladder.Anchored = true
		ladder.Size = Vector3.new(2, FLOOR_H, 2)
		ladder.CFrame = CFrame.new(Vector3.new(base.X, y, base.Z) + ladderSide * (size / 2 + 1))
		ladder.Color = TIMBER
		ladder.Material = Enum.Material.Wood
		ladder.Parent = model
		table.insert(storeys, { parts = { block, ladder } })
	end
	-- a little chimney or bell on top, for looks (it goes down with the top storey)
	local topY = base.Y + floors * FLOOR_H
	local extra: BasePart
	if tower then
		extra = part(model, "Bell", Vector3.new(4, 4, 4), CFrame.new(base.X, topY + 2, base.Z), Color3.fromRGB(190, 150, 60), Enum.Material.Metal, Enum.PartType.Ball)
		extra.CanCollide = false
	else
		extra = part(model, "Chimney", Vector3.new(2, 3, 2), CFrame.new(base.X + size / 2 - 2, topY + 1.5, base.Z + size / 2 - 2), STONE, Enum.Material.Brick)
	end
	table.insert(storeys[#storeys].parts, extra)
	return { model = model, storeys = storeys, fireAt = 0, step = 6, nextBurn = 0, burning = false, fire = nil, smoke = nil }
end

function BurningVillage.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("BurningVillage")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BurningVillage"
	folder.Parent = arenas

	-- ===== the village =====
	local rng = Random.new(1666)
	local houses: { House } = {}
	local tower = buildHouse(folder, Vector3.new(0, floorY, 0), TOWER_FLOORS, rng, true)
	tower.fireAt = TOWER_FIRE
	table.insert(houses, tower)
	local cells = math.floor(VILLAGE_R / PITCH)
	for i = -cells, cells do
		for j = -cells, cells do
			if not (i == 0 and j == 0) and Vector3.new(i, 0, j).Magnitude * PITCH <= VILLAGE_R then
				local h = buildHouse(folder, Vector3.new(i * PITCH, floorY, j * PITCH), rng:NextInteger(MIN_FLOORS, MAX_FLOORS), rng, false)
				h.fireAt = FIRST_FIRE + rng:NextNumber() * (LAST_FIRE - FIRST_FIRE)
				h.step = BURN_STEP_MIN + rng:NextNumber() * (BURN_STEP_MAX - BURN_STEP_MIN)
				table.insert(houses, h)
			end
		end
	end

	-- the lava (its own part; the map's lava pit is not touched)
	local lava = part(folder, "RisingLava", Vector3.new(0.2, LAVA_R * 2, LAVA_R * 2), CFrame.new(0, floorY, 0) * CFrame.Angles(0, 0, math.rad(90)), LAVA, Enum.Material.Neon, Enum.PartType.Cylinder)
	lava.CanCollide = false
	lava.CanQuery = false
	local lavaLevel = floorY - 1
	local function setLava(level: number)
		lavaLevel = level
		local h = math.max(0.2, level - (floorY - 1.1))
		lava.Size = Vector3.new(h, LAVA_R * 2, LAVA_R * 2)
		lava.CFrame = CFrame.new(0, floorY - 1.1 + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	setLava(floorY - 1)

	-- ===== burning =====
	local function ignite(h: House)
		h.burning = true
		local bottom = h.storeys[1]
		if not bottom then
			return
		end
		local block = bottom.parts[1]
		local f = Instance.new("Fire")
		f.Size = 14
		f.Heat = 20
		f.Color = Color3.fromRGB(255, 120, 30)
		f.SecondaryColor = Color3.fromRGB(255, 220, 60)
		f.Parent = block
		local s = Instance.new("Smoke")
		s.Color = Color3.fromRGB(60, 55, 50)
		s.Opacity = 0.35
		s.RiseVelocity = 8
		s.Size = 6
		s.Parent = block
		h.fire, h.smoke = f, s
		for _, st in ipairs(h.storeys) do
			for _, p in ipairs(st.parts) do
				if p.Name == "Storey" and p ~= block then
					p.Color = p.Color:Lerp(CHARRED, 0.25)
				end
			end
		end
		block.Color = CHARRED
	end

	local function embers(pos: Vector3)
		local holder = part(folder, "Embers", Vector3.one, CFrame.new(pos), LAVA, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(Color3.fromRGB(255, 160, 40), Color3.fromRGB(120, 30, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(0.8, 0.1)
		e.Lifetime = NumberRange.new(0.8, 1.6)
		e.Speed = NumberRange.new(8, 18)
		e.SpreadAngle = Vector2.new(70, 70)
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0
		e.Parent = holder
		e:Emit(40)
		Debris:AddItem(holder, 2)
	end

	-- the bottom storey burns away and everything above it sinks down one storey
	local function burnStorey(h: House)
		local bottom = table.remove(h.storeys, 1)
		if not bottom then
			return
		end
		local pos = bottom.parts[1].Position
		embers(pos)
		for _, p in ipairs(bottom.parts) do
			p:Destroy()
		end
		local info = TweenInfo.new(SINK_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		for _, st in ipairs(h.storeys) do
			for _, p in ipairs(st.parts) do
				TweenService:Create(p, info, { CFrame = p.CFrame - Vector3.new(0, FLOOR_H, 0) }):Play()
			end
		end
		-- the fire moves up to the new bottom storey
		local nb = h.storeys[1]
		if nb then
			local block = nb.parts[1]
			block.Color = CHARRED
			if h.fire then
				h.fire.Parent = block
			end
			if h.smoke then
				h.smoke.Parent = block
			end
		else
			h.model:Destroy()
		end
	end

	-- ===== players: in the streets, they have to climb =====
	local players = ctx.Players :: { Player }
	local spots: { Vector3 } = {}
	for i = -cells, cells - 1 do
		for j = -cells, cells - 1 do
			local p = Vector3.new((i + 0.5) * PITCH, floorY + 3.5, (j + 0.5) * PITCH) -- street crossings
			if p.Magnitude <= VILLAGE_R - 10 then
				table.insert(spots, p)
			end
		end
	end
	for i = #spots, 2, -1 do
		local j = math.random(1, i)
		spots[i], spots[j] = spots[j], spots[i]
	end
	for i, player in ipairs(players) do
		ctx.Teleport(player, CFrame.new(spots[(i - 1) % #spots + 1]) * CFrame.Angles(0, math.random() * 2 * math.pi, 0))
	end

	-- ===== the round =====
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("The village is about to burn... " .. i)
			task.wait(1)
		end
		for i = CLIMB_TIME, 1, -1 do
			ctx.SetStatus("CLIMB! The lava rises in " .. i)
			task.wait(1)
		end
		local t0 = os.clock()
		local news, newsUntil = "", 0
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			setLava(floorY - 1 + (LAVA_TOP + 1) * math.clamp(t / ROUND_LIMIT, 0, 1))
			-- houses catch fire and burn away from the bottom
			for _, h in ipairs(houses) do
				if #h.storeys > 0 then
					if not h.burning and t >= h.fireAt then
						ignite(h)
						h.nextBurn = t + h.step
					elseif h.burning and t >= h.nextBurn then
						burnStorey(h)
						h.nextBurn = t + h.step
					end
				end
			end
			-- the lava
			local left = 0
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and root.Position.Y < lavaLevel + LAVA_KILL then
					embers(root.Position)
					news = player.Name .. " fell into the lava!"
					newsUntil = os.clock() + 2
					ctx.Eliminate(player)
				else
					left += 1
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need then
				break
			end
			if os.clock() < newsUntil then
				ctx.SetStatus(news)
			else
				ctx.SetStatus(string.format("The village burns! Climb high! | %d left | %ds", left, math.max(0, math.ceil(ROUND_LIMIT - t))))
			end
			task.wait(CHECK)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
		if #winners == 1 then
			ctx.SetStatus(winners[1].Name .. " survived the burning village and wins!")
		elseif #winners > 1 then
			ctx.SetStatus(#winners .. " survivors escaped the flames!")
		end
	end)
	if not ok then
		warn("Burning Village error: " .. tostring(err))
	end

	-- after everyone has been moved out: lower the lava and clear the village
	task.delay(0.5, function()
		local from = lavaLevel
		local d0 = os.clock()
		while os.clock() - d0 < 3 do
			setLava(from + (floorY - 1 - from) * ((os.clock() - d0) / 3))
			task.wait()
		end
		folder:Destroy()
	end)
	return winners
end

return BurningVillage
