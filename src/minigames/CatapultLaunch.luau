--!strict
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local Flight = require(ReplicatedStorage:WaitForChild("CatapultFlight"))

local CatapultLaunch = {}
CatapultLaunch.Name = "Catapult Launch"
CatapultLaunch.Description = "Mash to wind the spring. The hardest launch flies the furthest!"

local RING_RADIUS = 158
local GET_READY = 4
local RESULT_TIME = 4
local BARRIER_RADIUS = 212
local BARRIER_HEIGHT = 1500
local BARRIER_PANELS = 40
local DIAGONAL_CLEAR = 8
local BOX_CLEAR = 16

local ARM_REST = math.rad(26)
local ARM_WOUND = math.rad(8)
local ARM_FIRED = math.rad(97)
local SEAT_LEVEL = math.rad(17)
local SWING_TIME = 0.22
local PIVOT = Vector3.new(0, 6.2, 1)
local SPRING_AT = 8
local SPRING_RINGS = 7
local MAST = Vector3.new(-9, 0, 12)
local FLAG_LOW = 3
local FLAG_RISE = 14

local DARK_WOOD = Color3.fromRGB(70, 46, 26)
local OAK = Color3.fromRGB(120, 84, 48)
local BRONZE = Color3.fromRGB(150, 104, 50)
local IRON = Color3.fromRGB(45, 45, 50)
local ROPE = Color3.fromRGB(150, 122, 82)
local CRIMSON = Color3.fromRGB(140, 22, 22)
local GOLD = Color3.fromRGB(212, 175, 55)
local SAND = Color3.fromRGB(222, 192, 140)

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local THUMP = "rbxassetid://9125870973"

type Machine = {
	player: any,
	cf: CFrame,
	model: Model,
	arm: Model,
	seat: Seat,
	wheel: Model,
	rings: { BasePart },
	lever: BasePart,
	flag: BasePart,
	angle: number,
	cranks: number,
	shown: number,
	botRate: number,
	botDue: number,
	apex: number,
	origin: Vector3,
	landed: boolean,
	jump: { power: number, height: number }?,
	trail: { Instance },
	chute: Model?,
}

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function strut(parent: Instance, name: string, from: Vector3, to: Vector3, thick: number, cf: CFrame)
	local a, b = cf:PointToWorldSpace(from), cf:PointToWorldSpace(to)
	part(
		parent,
		name,
		Vector3.new(thick, thick, (a - b).Magnitude),
		CFrame.lookAt((a + b) / 2, b),
		DARK_WOOD,
		Enum.Material.Wood
	)
end

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function armCFrame(cf: CFrame, angle: number): CFrame
	return cf * CFrame.new(PIVOT) * CFrame.Angles(-angle, 0, 0)
end

local function leverCFrame(cf: CFrame, tilt: number): CFrame
	return cf * CFrame.new(7, 5.6, -6.5) * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, 2.5, 0)
end

local function buildMachine(folder: Instance, cf: CFrame): Machine
	local model = Instance.new("Model")
	model.Name = "Catapult"
	local wood, planks, metal = Enum.Material.Wood, Enum.Material.WoodPlanks, Enum.Material.Metal
	local cylinder = Enum.PartType.Cylinder

	for _, x in { -5, 5 } do
		part(model, "SideBeam", Vector3.new(2.4, 2.4, 24), cf * CFrame.new(x, 4.2, 1), DARK_WOOD, wood)
		part(model, "Upright", Vector3.new(2.2, 14, 2.2), cf * CFrame.new(x, 12.4, -4), DARK_WOOD, wood)
		strut(model, "FrontBrace", Vector3.new(x, 17, -4), Vector3.new(x, 5.4, -10), 1.4, cf)
		strut(model, "RearBrace", Vector3.new(x, 15, -4), Vector3.new(x, 5.4, 5), 1.4, cf)
		part(model, "SkeinCap", Vector3.new(0.6, 3.8, 3.8), cf * CFrame.new(x * 0.82, 6.2, 1), BRONZE, metal, cylinder)
		for _, z in { -7, 9 } do
			local sign = if x > 0 then 1 else -1
			local at = cf * CFrame.new(x + 2 * sign, 3, z)
			part(model, "Wheel", Vector3.new(1.6, 6, 6), at, OAK, planks, cylinder)
			part(model, "Hub", Vector3.new(2, 1.6, 1.6), at, IRON, metal, cylinder)
		end
	end
	for _, z in { -7, 9 } do
		part(model, "Axle", Vector3.new(15.6, 0.8, 0.8), cf * CFrame.new(0, 3, z), IRON, metal, cylinder)
	end
	part(model, "CrossFront", Vector3.new(12.4, 2, 2.4), cf * CFrame.new(0, 4.2, -10), DARK_WOOD, wood)
	part(model, "CrossBack", Vector3.new(12.4, 2, 2.4), cf * CFrame.new(0, 4.2, 12), DARK_WOOD, wood)
	part(model, "SpringBed", Vector3.new(12.4, 1.6, 3), cf * CFrame.new(0, 4.6, 1 + SPRING_AT), DARK_WOOD, wood)
	part(model, "Crossbar", Vector3.new(12.2, 2.4, 2.4), cf * CFrame.new(0, 18.2, -4), DARK_WOOD, wood)
	part(model, "Pad", Vector3.new(7, 2.2, 1), cf * CFrame.new(0, 18.2, -2.4), CRIMSON, Enum.Material.Fabric)
	part(model, "Skein", Vector3.new(7.6, 3, 3), cf * CFrame.new(PIVOT), ROPE, Enum.Material.Fabric, cylinder)

	local arm = Instance.new("Model")
	arm.Name = "Arm"
	local armAt = armCFrame(cf, ARM_REST)
	local pivot = part(arm, "Pivot", Vector3.new(1, 1, 1), armAt, IRON, metal)
	pivot.Transparency = 1
	pivot.CanCollide = false
	arm.PrimaryPart = pivot
	part(arm, "Beam", Vector3.new(1.6, 1.6, 17), armAt * CFrame.new(0, 0, 8.5), OAK, wood)
	for _, z in { 3, 13.5 } do
		part(arm, "Band", Vector3.new(1.9, 1.9, 0.8), armAt * CFrame.new(0, 0, z), IRON, metal)
	end
	local cup = armAt * CFrame.new(0, 1.2, 17.5) * CFrame.Angles(SEAT_LEVEL, 0, 0)
	part(arm, "CupFloor", Vector3.new(6, 0.8, 6), cup, OAK, planks)
	part(arm, "CupBack", Vector3.new(6, 2, 0.8), cup * CFrame.new(0, 1.4, 2.6), DARK_WOOD, wood)
	for _, x in { -2.6, 2.6 } do
		part(arm, "CupSide", Vector3.new(0.8, 2, 6), cup * CFrame.new(x, 1.4, 0), DARK_WOOD, wood)
	end
	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Size = Vector3.new(3, 0.6, 3)
	seat.CFrame = cup * CFrame.new(0, 0.7, 0)
	seat.Color = CRIMSON
	seat.Material = Enum.Material.Fabric
	seat.Anchored = true
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = arm
	arm.Parent = model

	local rings = {}
	for i = 1, SPRING_RINGS do
		rings[i] = part(model, "Spring", Vector3.new(0.45, 3.2, 3.2), cf, BRONZE, metal, cylinder)
	end

	local wheel = Instance.new("Model")
	wheel.Name = "Windlass"
	local hubAt = cf * CFrame.new(7.2, 6.2, 4)
	wheel.PrimaryPart = part(wheel, "Hub", Vector3.new(1.4, 2, 2), hubAt, IRON, metal, cylinder)
	for i = 0, 1 do
		local spoke = hubAt * CFrame.Angles(i * math.pi / 2, 0, 0)
		part(wheel, "Spoke", Vector3.new(0.5, 6.6, 0.5), spoke, OAK, wood)
	end
	wheel.Parent = model

	part(model, "LeverBase", Vector3.new(1.4, 1.4, 1.4), cf * CFrame.new(7, 5.6, -6.5), IRON, metal)
	local lever = part(model, "Lever", Vector3.new(0.6, 5, 0.6), leverCFrame(cf, 0.5), BRONZE, metal)

	local mast = cf * CFrame.new(MAST)
	part(model, "Mast", Vector3.new(18, 0.7, 0.7), mast * CFrame.new(0, 9, 0) * UPRIGHT, DARK_WOOD, wood, cylinder)
	for i, cranks in { Flight.SPACE_AT, Flight.MOON_AT, Flight.SUN_AT, Flight.HEAVEN_AT } do
		local y = FLAG_LOW + FLAG_RISE * cranks / Flight.HEAVEN_AT
		local color = if i == 4 then GOLD else BRONZE
		part(model, "Mark", Vector3.new(0.5, 1.2, 1.2), mast * CFrame.new(0, y, 0) * UPRIGHT, color, metal, cylinder)
	end
	local flag = part(
		model,
		"Flag",
		Vector3.new(0.2, 2.2, 3.6),
		mast * CFrame.new(0, FLAG_LOW, 2.1),
		CRIMSON,
		Enum.Material.Fabric
	)

	model.Parent = folder
	return {
		player = nil,
		cf = cf,
		model = model,
		arm = arm,
		seat = seat,
		wheel = wheel,
		rings = rings,
		lever = lever,
		flag = flag,
		angle = ARM_REST,
		cranks = 0,
		shown = -1,
		botRate = 0,
		botDue = 0,
		apex = 0,
		origin = seat.Position,
		landed = false,
		jump = nil,
		trail = {},
		chute = nil,
	}
end

local function pose(m: Machine, angle: number)
	m.angle = angle
	m.arm:PivotTo(armCFrame(m.cf, angle))
	local base = m.cf * CFrame.new(0, 5.6, 1 + SPRING_AT)
	local top = math.min(PIVOT.Y + SPRING_AT * math.tan(math.min(angle, 1.2)) - 1, 12)
	for i, ring in m.rings do
		local y = 5.6 + (top - 5.6) * (i - 0.5) / SPRING_RINGS
		ring.CFrame = base * CFrame.new(0, y - 5.6, 0) * UPRIGHT
	end
end

local function show(m: Machine)
	if m.shown == m.cranks then
		return
	end
	m.shown = m.cranks
	local power = math.min(m.cranks / Flight.HEAVEN_AT, 1)
	pose(m, ARM_REST + (ARM_WOUND - ARM_REST) * power)
	m.wheel:PivotTo(m.cf * CFrame.new(7.2, 6.2, 4) * CFrame.Angles(m.cranks * 0.45, 0, 0))
	m.flag.CFrame = m.cf * CFrame.new(MAST) * CFrame.new(0, FLAG_LOW + FLAG_RISE * power, 2.1)
end

local function burst(emitter: ParticleEmitter, seconds: number)
	emitter.Enabled = true
	task.delay(seconds, function()
		emitter.Enabled = false
	end)
end

local function dust(folder: Instance, at: Vector3, size: number)
	local holder = part(folder, "Dust", Vector3.new(1, 1, 1), CFrame.new(at), SAND, Enum.Material.Sand)
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanQuery = false
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Color = ColorSequence.new(SAND)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5),
		NumberSequenceKeypoint.new(1, size * 2),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(1.2, 2.2)
	e.Speed = NumberRange.new(6, 18)
	e.SpreadAngle = Vector2.new(80, 80)
	e.Rate = 90
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Enabled = false
	e.Parent = holder
	local thump = Instance.new("Sound")
	thump.SoundId = THUMP
	thump.Volume = 1.2
	thump.PlaybackSpeed = 0.75 + math.random() * 0.2
	thump.RollOffMaxDistance = 600
	thump.Parent = holder
	thump:Play()
	burst(e, 0.25)
	Debris:AddItem(holder, 4)
end

local function openChute(folder: Instance, root: BasePart): Model
	local chute = Instance.new("Model")
	chute.Name = "Parachute"
	local function hang(p: BasePart)
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
	end
	local top = root.CFrame * CFrame.new(0, 15, 0)
	local canopy = part(chute, "Canopy", Vector3.new(17, 8, 17), top, CRIMSON, Enum.Material.Fabric)
	local dome = Instance.new("SpecialMesh")
	dome.MeshType = Enum.MeshType.Sphere
	dome.Parent = canopy
	hang(canopy)
	local crown = part(chute, "Crown", Vector3.new(6, 2.2, 6), top * CFrame.new(0, 3.2, 0), GOLD, Enum.Material.Fabric)
	local cap = Instance.new("SpecialMesh")
	cap.MeshType = Enum.MeshType.Sphere
	cap.Parent = crown
	hang(crown)
	local harness = root.Position + Vector3.new(0, 1, 0)
	for i = 1, 8 do
		local angle = i / 8 * math.pi * 2
		local rim = (top * CFrame.new(math.cos(angle) * 7.6, -1.2, math.sin(angle) * 7.6)).Position
		local line = part(
			chute,
			"Line",
			Vector3.new(0.15, 0.15, (rim - harness).Magnitude),
			CFrame.lookAt((rim + harness) / 2, rim),
			ROPE,
			Enum.Material.Fabric
		)
		hang(line)
	end
	chute.Parent = folder
	return chute
end

local function buildBarrier(folder: Instance, floorY: number)
	local width = 2 * BARRIER_RADIUS * math.tan(math.pi / BARRIER_PANELS) + 1
	for i = 1, BARRIER_PANELS do
		local angle = (i - 1) / BARRIER_PANELS * math.pi * 2
		local at =
			Vector3.new(math.cos(angle) * BARRIER_RADIUS, floorY + BARRIER_HEIGHT / 2, math.sin(angle) * BARRIER_RADIUS)
		local wall = part(
			folder,
			"SkyBarrier",
			Vector3.new(width, BARRIER_HEIGHT, 2),
			CFrame.lookAt(at, Vector3.new(0, at.Y, 0)),
			SAND,
			Enum.Material.SmoothPlastic
		)
		wall.Transparency = 1
		wall.CastShadow = false
		wall.CanQuery = false
		wall.CanTouch = false
	end
end

local function ringAngles(count: number): { number }
	local angles = {}
	for i = 1, count do
		local angle = (90 + (i - 0.5) * 360 / count) % 360
		if math.abs(angle - 90) < BOX_CLEAR then
			angle = 90 + (if angle < 90 then -BOX_CLEAR else BOX_CLEAR)
		end
		local off = (angle - 45) % 90
		if off < DIAGONAL_CLEAR then
			angle += DIAGONAL_CLEAR - off
		elseif off > 90 - DIAGONAL_CLEAR then
			angle -= off - (90 - DIAGONAL_CLEAR)
		end
		angles[i] = math.rad(angle)
	end
	return angles
end

local function getRemote(): RemoteEvent
	local remote = ReplicatedStorage:FindFirstChild("CatapultLaunch")
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	local r = Instance.new("RemoteEvent")
	r.Name = "CatapultLaunch"
	r.Parent = ReplicatedStorage
	return r
end

local function body(player: any): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

local function viewerSpot(): BasePart?
	local lobby = workspace:FindFirstChild("Lobby")
	local spot = lobby and lobby:FindFirstChild("ViewerSpot", true)
	return if spot and spot:IsA("BasePart") then spot else nil
end

function CatapultLaunch.Run(ctx: any): { any }
	local floorY: number = ctx.FloorY
	local folder = Instance.new("Folder")
	folder.Name = "CatapultLaunch"
	folder.Parent = workspace:FindFirstChild("Arenas") or workspace
	local remote = getRemote()
	local gate = Remotes.gate("CatapultLaunch")
	local machines: { Machine } = {}
	local byPlayer: { [any]: Machine } = {}
	local phase = "ready"
	local winners: { any } = {}

	local connection = remote.OnServerEvent:Connect(function(player: Player, ...: any)
		local valid = gate:check(player, ...)
		if not valid then
			return
		end
		local m = byPlayer[player]
		if phase ~= "wind" or not m or not ctx.IsAlive(player) then
			return
		end
		m.cranks = math.min(m.cranks + 1, Flight.MAX_CRANKS)
	end)

	local function release(m: Machine)
		local humanoid, root = body(m.player)
		for _, item in m.trail do
			item:Destroy()
		end
		m.trail = {}
		if m.chute then
			m.chute:Destroy()
			m.chute = nil
		end
		if humanoid and root then
			root.Anchored = false
			root.AssemblyLinearVelocity = Vector3.zero
			humanoid.PlatformStand = false
			humanoid.Sit = false
			if m.jump then
				humanoid.JumpPower = m.jump.power
				humanoid.JumpHeight = m.jump.height
				m.jump = nil
			end
		end
	end

	local function toBox(m: Machine)
		local spot = viewerSpot()
		local character = m.player.Character
		if spot and character then
			character:PivotTo(spot.CFrame * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
		end
	end

	local ok, problem = pcall(function()
		buildBarrier(folder, floorY)
		local players: { any } = ctx.GetAlive()
		table.sort(players, function(a, b)
			return a.Name < b.Name
		end)
		for i, angle in ringAngles(#players) do
			local player = players[i]
			local at = Vector3.new(math.cos(angle) * RING_RADIUS, floorY, math.sin(angle) * RING_RADIUS)
			local m = buildMachine(folder, CFrame.lookAt(at, Vector3.new(0, floorY, 0)))
			m.player = player
			m.botRate = 3 + math.random() * 13
			pose(m, ARM_REST)
			show(m)
			machines[i] = m
			byPlayer[player] = m
			local humanoid = body(player)
			if humanoid and player.Character then
				m.jump = { power = humanoid.JumpPower, height = humanoid.JumpHeight }
				humanoid.JumpPower = 0
				humanoid.JumpHeight = 0
				player.Character:PivotTo(m.seat.CFrame + Vector3.new(0, 3, 0))
				m.seat:Sit(humanoid)
			end
		end

		local windStart = workspace:GetServerTimeNow() + GET_READY
		local windEnd = windStart + Flight.WIND_TIME
		for _, m in machines do
			TestBots.fireClient(remote, m.player, "Seat", m.cf.Position, m.cf.LookVector, windStart, windEnd)
		end

		local function keepSeated()
			for _, m in machines do
				local humanoid = body(m.player)
				if humanoid and ctx.IsAlive(m.player) and m.seat.Occupant == nil then
					m.seat:Sit(humanoid)
				end
			end
		end

		while workspace:GetServerTimeNow() < windStart do
			local left = math.ceil(windStart - workspace:GetServerTimeNow())
			ctx.SetStatus(`Catapult Launch | Get ready to wind the spring | {left}`)
			keepSeated()
			task.wait(0.1)
		end

		phase = "wind"
		local last = os.clock()
		while workspace:GetServerTimeNow() < windEnd do
			local now = os.clock()
			local dt = now - last
			last = now
			for _, m in machines do
				if TestBots.isBot(m.player) then
					m.botDue += m.botRate * dt * (0.6 + math.random() * 0.8)
					local presses = math.floor(m.botDue)
					m.botDue -= presses
					m.cranks = math.min(m.cranks + presses, Flight.MAX_CRANKS)
				end
				show(m)
			end
			keepSeated()
			local left = math.max(math.ceil(windEnd - workspace:GetServerTimeNow()), 0)
			ctx.SetStatus(`Mash Space, click or tap to wind the spring! | {left}s`)
			RunService.Heartbeat:Wait()
		end
		phase = "flight"

		local launchAt = workspace:GetServerTimeNow()
		local longest = 0
		for _, m in machines do
			show(m)
			local humanoid, root = body(m.player)
			if not ctx.IsAlive(m.player) or not humanoid or not root then
				m.landed = true
				continue
			end
			m.apex = Flight.apex(m.cranks)
			longest = math.max(longest, Flight.duration(m.apex))
			m.origin = root.Position
			local weld = m.seat:FindFirstChild("SeatWeld")
			if weld then
				weld:Destroy()
			end
			m.seat.Disabled = true
			humanoid.Sit = false
			humanoid.PlatformStand = true
			root.Anchored = true
			root.CFrame = CFrame.new(m.origin) * m.cf.Rotation
			local high, low = Instance.new("Attachment"), Instance.new("Attachment")
			high.Position = Vector3.new(0, 1.2, 0)
			low.Position = Vector3.new(0, -1.2, 0)
			local trail = Instance.new("Trail")
			trail.Attachment0 = high
			trail.Attachment1 = low
			trail.Lifetime = 1.4
			trail.Color = ColorSequence.new(Color3.fromRGB(235, 235, 230))
			trail.Transparency = NumberSequence.new(0.3, 1)
			trail.LightEmission = 0.4
			high.Parent, low.Parent, trail.Parent = root, root, root
			m.trail = { high, low, trail }
			TestBots.fireClient(remote, m.player, "Launch", launchAt, m.apex, m.cranks, m.origin)
		end

		task.spawn(function()
			local from: { number } = {}
			for i, m in machines do
				from[i] = m.angle
				m.lever.CFrame = leverCFrame(m.cf, -0.6)
				dust(folder, m.cf:PointToWorldSpace(Vector3.new(0, 2, 6)), 5)
			end
			local started = os.clock()
			while folder.Parent do
				local x = math.min((os.clock() - started) / SWING_TIME, 1)
				for i, m in machines do
					pose(m, from[i] + (ARM_FIRED - from[i]) * x * x)
				end
				if x >= 1 then
					break
				end
				RunService.Heartbeat:Wait()
			end
		end)

		local nextStatus = 0
		while true do
			local t = workspace:GetServerTimeNow() - launchAt
			local flying = 0
			local leader: Machine? = nil
			local leaderAt = -1
			for _, m in machines do
				if m.landed then
					continue
				end
				local _, root = body(m.player)
				if not root or not ctx.IsAlive(m.player) then
					m.landed = true
					continue
				end
				if t >= Flight.duration(m.apex) then
					m.landed = true
					if m.chute then
						m.chute:Destroy()
						m.chute = nil
					end
					dust(folder, Vector3.new(m.origin.X, floorY + 1, m.origin.Z), 5)
					toBox(m)
					task.delay(0.25, function()
						release(m)
						task.wait(0.4)
						local spot = viewerSpot()
						local _, landedRoot = body(m.player)
						if spot and landedRoot and (landedRoot.Position - spot.Position).Magnitude > 60 then
							toBox(m)
						end
					end)
					continue
				end
				flying += 1
				local altitude = Flight.altitude(m.apex, t)
				if altitude > leaderAt then
					leader, leaderAt = m, altitude
				end
				root.CFrame = CFrame.new(m.origin + Vector3.new(0, Flight.bodyHeight(altitude), 0)) * m.cf.Rotation
				if not m.chute and Flight.phase(m.apex, t) == "chute" then
					m.chute = openChute(folder, root)
				end
			end
			if flying == 0 or t > longest + 2 then
				break
			end
			if leader and os.clock() >= nextStatus then
				nextStatus = os.clock() + 0.2
				local name = Flight.STAGES[Flight.stage(leaderAt)]
				local who = leader.player.DisplayName or leader.player.Name
				ctx.SetStatus(`{who}: {name} | {Flight.distanceText(leaderAt)}`)
			end
			RunService.Heartbeat:Wait()
		end

		local ranked: { Machine } = {}
		for _, m in machines do
			if ctx.IsAlive(m.player) and m.apex > 0 then
				table.insert(ranked, m)
			end
		end
		table.sort(ranked, function(a, b)
			return a.cranks > b.cranks
		end)
		local lines = {}
		for i, m in ranked do
			if m.cranks == ranked[1].cranks and m.cranks > 0 then
				table.insert(winners, m.player)
			end
			if i <= 3 then
				local who = m.player.DisplayName or m.player.Name
				local place = ({ "1st", "2nd", "3rd" })[i]
				table.insert(lines, `{place} {who}: {Flight.STAGES[Flight.stage(m.apex)]} ({m.cranks})`)
			end
		end
		ctx.SetStatus(if #lines > 0 then table.concat(lines, " | ") else "Nobody left the ground!")
		task.wait(RESULT_TIME)
	end)

	phase = "done"
	connection:Disconnect()
	for _, m in machines do
		release(m)
		if not m.landed then
			toBox(m)
		end
	end
	remote:FireAllClients("Clear")
	folder:Destroy()
	if not ok then
		error(problem, 0)
	end
	return winners
end

return CatapultLaunch
