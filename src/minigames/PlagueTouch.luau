--!strict
-- PlagueTouch (ModuleScript in ServerStorage > MiniGames)
-- A plague village fills the arena floor: rings of houses you can run into and through (door in front, open
-- inside), market stalls, carts, hay and barrels, and a well in the square in the middle.
-- One random player is Patient Zero. Everyone else gets a head start while Patient Zero waits by the well.
-- The infected glow sickly green, have a green cloud around them and "INFECTED" over their heads, and run a
-- little faster. Touch a healthy player and they're infected too and join the hunt.
-- The last healthy player wins. If time runs out, everyone still healthy wins.
-- Nobody is knocked out: the infected keep playing as hunters until the end.
-- Everything is made by this script and removed after the round. Server-only; no client script.

local Debris = game:GetService("Debris")

local PlagueTouch = {}
PlagueTouch.Name = "Plague Touch"
PlagueTouch.Description =
	"The plague is loose in the village! One player is infected: their touch spreads it. Be the last one healthy!"

-- round
local COUNTDOWN = 3
local HEAD_START = 6 -- seconds Patient Zero waits while everyone else runs
local ROUND_LIMIT = 150
local CHECK = 0.1
local TOUCH_R = 4.5
local HEALTHY_SPEED = 16
local INFECTED_SPEED = 17.5

-- village
local RINGS = { { r = 60, n = 8 }, { r = 112, n = 12 }, { r = 165, n = 16 } }
local HOUSE_W = 18 -- across (along the street)
local HOUSE_D = 14 -- deep (towards the middle)
local HOUSE_H = 10
local DOOR_W = 6
local WALL_T = 1
local SPAWN_RINGS = { 86, 138, 192 } -- streets between the rings of houses

local PLASTER = Color3.fromRGB(222, 206, 172)
local PLASTER_DARK = Color3.fromRGB(196, 178, 142)
local TIMBER = Color3.fromRGB(96, 66, 40)
local ROOF = Color3.fromRGB(160, 78, 48)
local ROOF_DARK = Color3.fromRGB(128, 62, 40)
local SICK = Color3.fromRGB(90, 200, 60)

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

local function wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = mat
	w.Parent = parent
	return w
end

-- a house: walls with a doorway facing the middle of the arena, open inside, a gabled roof
local function house(parent: Instance, cf: CFrame, rng: Random)
	local m = Instance.new("Model")
	m.Name = "House"
	m.Parent = parent
	local wallColor = if rng:NextNumber() < 0.5 then PLASTER else PLASTER_DARK
	local hw, hd = HOUSE_W / 2, HOUSE_D / 2
	local y = HOUSE_H / 2
	-- back and sides
	part(
		m,
		"Wall",
		Vector3.new(HOUSE_W, HOUSE_H, WALL_T),
		cf * CFrame.new(0, y, hd - WALL_T / 2),
		wallColor,
		Enum.Material.Plaster
	)
	part(
		m,
		"Wall",
		Vector3.new(WALL_T, HOUSE_H, HOUSE_D),
		cf * CFrame.new(-hw + WALL_T / 2, y, 0),
		wallColor,
		Enum.Material.Plaster
	)
	part(
		m,
		"Wall",
		Vector3.new(WALL_T, HOUSE_H, HOUSE_D),
		cf * CFrame.new(hw - WALL_T / 2, y, 0),
		wallColor,
		Enum.Material.Plaster
	)
	-- front, with a doorway (and a back door in some houses, so they can be run through)
	local side = (HOUSE_W - DOOR_W) / 2
	for _, s in ipairs({ -1, 1 }) do
		part(
			m,
			"Wall",
			Vector3.new(side, HOUSE_H, WALL_T),
			cf * CFrame.new(s * (DOOR_W / 2 + side / 2), y, -hd + WALL_T / 2),
			wallColor,
			Enum.Material.Plaster
		)
	end
	part(
		m,
		"Lintel",
		Vector3.new(DOOR_W, HOUSE_H - 7, WALL_T),
		cf * CFrame.new(0, 7 + (HOUSE_H - 7) / 2, -hd + WALL_T / 2),
		TIMBER,
		Enum.Material.Wood
	)
	-- timber beams on the corners
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local post = part(
				m,
				"Beam",
				Vector3.new(1.3, HOUSE_H, 1.3),
				cf * CFrame.new(sx * (hw - 0.3), y, sz * (hd - 0.3)),
				TIMBER,
				Enum.Material.Wood
			)
			post.CanCollide = false
		end
	end
	-- the roof: two slopes meeting along the middle
	local roofH = 5
	local roofColor = if rng:NextNumber() < 0.5 then ROOF else ROOF_DARK
	wedge(
		m,
		"Roof",
		Vector3.new(HOUSE_W + 2, roofH, hd + 1),
		cf * CFrame.new(0, HOUSE_H + roofH / 2, -(hd + 1) / 2),
		roofColor,
		Enum.Material.Slate
	)
	wedge(
		m,
		"Roof",
		Vector3.new(HOUSE_W + 2, roofH, hd + 1),
		cf * CFrame.new(0, HOUSE_H + roofH / 2, (hd + 1) / 2) * CFrame.Angles(0, math.rad(180), 0),
		roofColor,
		Enum.Material.Slate
	)
	-- a lamp-lit window box on the front (just for looks)
	local box = part(
		m,
		"Window",
		Vector3.new(3, 2.5, 0.3),
		cf * CFrame.new(-side / 2 - DOOR_W / 2, 6, -hd - 0.1),
		Color3.fromRGB(255, 210, 120),
		Enum.Material.Neon
	)
	box.CanCollide = false
end

local function stall(parent: Instance, cf: CFrame, rng: Random)
	local m = Instance.new("Model")
	m.Name = "Stall"
	m.Parent = parent
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			part(
				m,
				"Post",
				Vector3.new(0.8, 7, 0.8),
				cf * CFrame.new(sx * 4.5, 3.5, sz * 3),
				TIMBER,
				Enum.Material.Wood
			)
		end
	end
	local colors = {
		Color3.fromRGB(170, 40, 40),
		Color3.fromRGB(40, 90, 160),
		Color3.fromRGB(200, 160, 40),
		Color3.fromRGB(60, 130, 70),
	}
	local cloth = part(
		m,
		"Awning",
		Vector3.new(10, 0.4, 7.5),
		cf * CFrame.new(0, 7.2, 0) * CFrame.Angles(math.rad(10), 0, 0),
		colors[rng:NextInteger(1, #colors)],
		Enum.Material.Fabric
	)
	cloth.CanCollide = false
	part(m, "Counter", Vector3.new(9, 3, 2), cf * CFrame.new(0, 1.5, -2.5), TIMBER, Enum.Material.WoodPlanks)
end

local function clutter(parent: Instance, pos: Vector3, rng: Random)
	local kind = rng:NextInteger(1, 3)
	if kind == 1 then
		part(
			parent,
			"HayBale",
			Vector3.new(5, 3, 3),
			CFrame.new(pos + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0),
			Color3.fromRGB(214, 186, 96),
			Enum.Material.Grass
		)
	elseif kind == 2 then
		for k = 1, rng:NextInteger(2, 3) do
			part(
				parent,
				"Barrel",
				Vector3.new(3.5, 3, 3),
				CFrame.new(pos + Vector3.new(k * 3 - 6, 1.75, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(120, 84, 50),
				Enum.Material.Wood,
				Enum.PartType.Cylinder
			)
		end
	else
		local cf = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0)
		part(parent, "Cart", Vector3.new(5, 1.5, 8), cf * CFrame.new(0, 2.5, 0), TIMBER, Enum.Material.WoodPlanks)
		for _, s in ipairs({ -1, 1 }) do
			local wheel = part(
				parent,
				"Wheel",
				Vector3.new(0.6, 4, 4),
				cf * CFrame.new(s * 2.8, 2, 1),
				Color3.fromRGB(80, 56, 34),
				Enum.Material.Wood,
				Enum.PartType.Cylinder
			)
			wheel.CanCollide = false
		end
	end
end

local function buildVillage(parent: Instance, floorY: number)
	local rng = Random.new(1347) -- the same village every time
	local village = Instance.new("Folder")
	village.Name = "Village"
	village.Parent = parent
	-- the well in the square
	part(
		village,
		"Well",
		Vector3.new(3, 10, 10),
		CFrame.new(0, floorY + 1.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(150, 140, 125),
		Enum.Material.Cobblestone,
		Enum.PartType.Cylinder
	)
	local water = part(
		village,
		"WellWater",
		Vector3.new(0.2, 8, 8),
		CFrame.new(0, floorY + 2.9, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(60, 90, 70),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	water.CanCollide = false
	for _, s in ipairs({ -1, 1 }) do
		part(
			village,
			"WellPost",
			Vector3.new(0.8, 7, 0.8),
			CFrame.new(s * 4.2, floorY + 3.5, 0),
			TIMBER,
			Enum.Material.Wood
		)
	end
	wedge(village, "WellRoof", Vector3.new(11, 2.5, 4), CFrame.new(0, floorY + 8.2, -2), ROOF, Enum.Material.Slate)
	wedge(
		village,
		"WellRoof",
		Vector3.new(11, 2.5, 4),
		CFrame.new(0, floorY + 8.2, 2) * CFrame.Angles(0, math.rad(180), 0),
		ROOF,
		Enum.Material.Slate
	)
	-- rings of houses with their doors facing the square; stalls and clutter in the gaps
	for ri, ring in ipairs(RINGS) do
		local offset = ri * 11
		for k = 1, ring.n do
			local a = math.rad(offset + (k - 1) * 360 / ring.n)
			local pos = Vector3.new(math.cos(a) * ring.r, floorY, math.sin(a) * ring.r)
			local cf = CFrame.lookAt(pos, Vector3.new(0, floorY, 0))
			house(village, cf, rng)
			-- between this house and the next: a stall or some clutter
			local b = a + math.rad(180 / ring.n)
			local gap = Vector3.new(math.cos(b) * ring.r, floorY, math.sin(b) * ring.r)
			if rng:NextNumber() < 0.45 then
				stall(village, CFrame.lookAt(gap, Vector3.new(0, floorY, 0)), rng)
			elseif rng:NextNumber() < 0.7 then
				clutter(village, gap, rng)
			end
		end
	end
	-- a little more clutter along the streets
	for _, r in ipairs(SPAWN_RINGS) do
		for k = 1, 5 do
			local a = rng:NextNumber() * 2 * math.pi
			clutter(
				village,
				Vector3.new(
					math.cos(a) * (r + rng:NextNumber(-6, 6)),
					floorY,
					math.sin(a) * (r + rng:NextNumber(-6, 6))
				),
				rng
			)
		end
	end
end

-- the look of an infected player: green glow, a cloud of green flies, a label
local function infectLook(char: Model)
	if char:FindFirstChild("PlagueGlow") then
		return
	end
	local h = Instance.new("Highlight")
	h.Name = "PlagueGlow"
	h.FillColor = SICK
	h.FillTransparency = 0.55
	h.OutlineColor = Color3.fromRGB(30, 80, 20)
	h.Parent = char
	local root = char:FindFirstChild("HumanoidRootPart")
	if root then
		local e = Instance.new("ParticleEmitter")
		e.Name = "PlagueCloud"
		e.Color = ColorSequence.new(Color3.fromRGB(120, 200, 70), Color3.fromRGB(60, 90, 30))
		e.Size = NumberSequence.new(0.6, 1.6)
		e.Transparency = NumberSequence.new(0.4, 1)
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Speed = NumberRange.new(1, 3)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 18
		e.Parent = root
	end
	local head = char:FindFirstChild("Head")
	if head then
		local bb = Instance.new("BillboardGui")
		bb.Name = "PlagueLabel"
		bb.Size = UDim2.fromOffset(120, 30)
		bb.StudsOffset = Vector3.new(0, 2.6, 0)
		bb.AlwaysOnTop = true
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Text = "INFECTED"
		t.TextColor3 = SICK
		t.TextStrokeTransparency = 0.2
		t.Font = Enum.Font.GothamBlack
		t.TextScaled = true
		t.Parent = bb
		bb.Parent = head
	end
end

local function clearLook(char: Model?)
	if not char then
		return
	end
	for _, name in ipairs({ "PlagueGlow" }) do
		local x = char:FindFirstChild(name)
		if x then
			x:Destroy()
		end
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	local cloud = root and root:FindFirstChild("PlagueCloud")
	if cloud then
		cloud:Destroy()
	end
	local head = char:FindFirstChild("Head")
	local label = head and head:FindFirstChild("PlagueLabel")
	if label then
		label:Destroy()
	end
end

function PlagueTouch.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("PlagueTouch")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlagueTouch"
	folder.Parent = arenas
	buildVillage(folder, floorY)

	local players = ctx.Players :: { Player }
	local infected: { [Player]: boolean } = {}
	local savedSpeed: { [Humanoid]: number } = {}
	local function setSpeed(player: Player, speed: number)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			if savedSpeed[hum] == nil then
				savedSpeed[hum] = hum.WalkSpeed
			end
			hum.WalkSpeed = speed
		end
	end

	-- Patient Zero by the well, everyone else spread round the streets
	local zero = players[math.random(1, #players)]
	local spots: { Vector3 } = {}
	for _, r in ipairs(SPAWN_RINGS) do
		for k = 1, 10 do
			local a = math.rad(k * 36 + r)
			table.insert(spots, Vector3.new(math.cos(a) * r, floorY + 3.5, math.sin(a) * r))
		end
	end
	for i = #spots, 2, -1 do
		local j = math.random(1, i)
		spots[i], spots[j] = spots[j], spots[i]
	end
	local n = 0
	for _, player in ipairs(players) do
		if player == zero then
			ctx.Teleport(player, CFrame.new(0, floorY + 3.5, 9))
		else
			n += 1
			local p = spots[(n - 1) % #spots + 1]
			ctx.Teleport(player, CFrame.lookAt(p, Vector3.new(p.X * 2, p.Y, p.Z * 2)))
		end
		setSpeed(player, 0)
	end

	local function burst(pos: Vector3)
		local holder = part(folder, "Burst", Vector3.one, CFrame.new(pos), SICK, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(SICK)
		e.Size = NumberSequence.new(1.5, 0.3)
		e.Transparency = NumberSequence.new(0.1, 1)
		e.Lifetime = NumberRange.new(0.6, 1.1)
		e.Speed = NumberRange.new(6, 14)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 0
		e.Parent = holder
		e:Emit(35)
		Debris:AddItem(holder, 1.5)
	end

	local function infect(player: Player)
		infected[player] = true
		local char = player.Character
		if char then
			infectLook(char)
		end
		setSpeed(player, INFECTED_SPEED)
	end

	local function healthyList(): { Player }
		local list = {}
		for _, player in ipairs(ctx.GetAlive()) do
			if not infected[player] then
				table.insert(list, player)
			end
		end
		return list
	end

	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("The plague has come to the village... " .. i)
			task.wait(1)
		end
		infect(zero)
		setSpeed(zero, 0)
		for _, player in ipairs(players) do
			if player ~= zero then
				setSpeed(player, HEALTHY_SPEED)
			end
		end
		for i = HEAD_START, 1, -1 do
			ctx.SetStatus(zero.Name .. " is Patient Zero! RUN! The hunt starts in " .. i)
			task.wait(1)
		end
		setSpeed(zero, INFECTED_SPEED)
		local t0 = os.clock()
		local news, newsUntil = "", 0
		-- a solo round (testing) just runs for a short while so the village and the infected look can be seen
		local solo = (ctx.StartCount or #players) < 2
		local limit = if solo then 40 else ROUND_LIMIT
		while true do
			local t = os.clock() - t0
			if t > limit then
				break
			end
			-- infected touching healthy players
			local healthy = healthyList()
			local newly: { Player } = {}
			for _, sick in ipairs(ctx.GetAlive()) do
				if infected[sick] then
					local sr = ctx.GetRoot(sick)
					if sr then
						for _, h in ipairs(healthy) do
							if not table.find(newly, h) then
								local hr = ctx.GetRoot(h)
								if hr and (hr.Position - sr.Position).Magnitude < TOUCH_R then
									table.insert(newly, h)
									burst(hr.Position)
									news = sick.Name .. " infected " .. h.Name .. "!"
									newsUntil = os.clock() + 2
								end
							end
						end
					end
				end
			end
			for _, h in ipairs(newly) do
				infect(h)
			end
			healthy = healthyList()
			if not solo and #healthy <= 1 then
				break
			end
			local sickCount = 0
			for _, p in ipairs(ctx.GetAlive()) do
				if infected[p] then
					sickCount += 1
				end
			end
			if os.clock() < newsUntil then
				ctx.SetStatus(news)
			else
				ctx.SetStatus(
					string.format(
						"Plague! %d healthy | %d infected | %ds",
						#healthy,
						sickCount,
						math.max(0, math.ceil(limit - t))
					)
				)
			end
			task.wait(CHECK)
		end
		local healthy = healthyList()
		if #healthy == 1 then
			ctx.SetStatus(healthy[1].Name .. " is the last one healthy and wins!")
		elseif #healthy > 1 then
			ctx.SetStatus("Time's up! " .. #healthy .. " villagers survived the plague!")
		else
			ctx.SetStatus("The plague took everyone!")
		end
		for _, p in ipairs(healthy) do
			table.insert(winners, p)
		end
	end)
	if not ok then
		warn("Plague Touch error: " .. tostring(err))
	end

	-- cure everyone and restore speeds
	for _, player in ipairs(players) do
		clearLook(player.Character)
	end
	for hum, speed in pairs(savedSpeed) do
		if hum.Parent then
			hum.WalkSpeed = speed
		end
	end
	task.delay(0.5, function()
		folder:Destroy()
	end)
	return winners
end

return PlagueTouch
