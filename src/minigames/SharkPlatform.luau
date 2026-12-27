--!strict
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local RunService = game:GetService("RunService")

local SharkPlatform = {}
SharkPlatform.Name = "Shark Platform"
SharkPlatform.Description =
	"Sharks circle the raft, bump it from below, leap across it and bite the planks away! Shove the others in, and climb back before the sharks get you!"

local COUNTDOWN = 3
local ROUND_LIMIT = 150
local CHECK_RATE = 10

local SAND_TOP = 1.0
local WATER_LEVEL = 22
local WATER_R = 218
local SWIM_DEPTH = 3.2
local DEEP_BELOW = 12
local PIT_R = 109
local DRAIN_DROP = 62
local PIT_HALF = -20
local DRAIN_TIME = 5
local PIT_START = -38
local FLOOD_TIME = 7
local SWIM_R = 66
local SWIM_SPEED = 9
local RAFT_SPEED = 16
local SINK_Y = WATER_LEVEL - 8

-- the raft: a round hub and three rings of planks
local HUB_R = 8
local RING_W = 8
local RING_SECTORS = { 8, 12, 16 }
local RAFT_R = HUB_R + RING_W * #RING_SECTORS
local DECK_ABOVE = 1.2
local PLANK_T = 1
local SPRING = 38
local DAMPING = 4.6
local BUMP_KICK = 1.15

local SHARKS_START = 5
local SHARKS_MAX = 8
local SHARK_ADD_EVERY = 45
local CRUISE_SPEED = 12
local CHASE_START = 18
local CHASE_END = 26
local NOTICE = 0.8
local EAT_R = 4.5
local DRAG_TIME = 2.4
local DRAG_DEPTH = 9
local CRUISE_DEPTH = 1.4

local BUMP_START, BUMP_END = 11, 5
local BUMP_SPEED = 24
local BUMP_R = 15
local BUMP_PUSH = 34
local BUMP_LIFT = 34

local BREACH_START, BREACH_END = 4.5, 2
local BREACH_FIRST = 4
local BREACH_MARGIN = 13
local BREACH_WARN = 0.35
local BREACH_SPEED = 46
local BREACH_HIT_R = 5.5
local KNOCK_PUSH = 62
local KNOCK_LIFT = 40

local BITE_START, BITE_END = 5.5, 3
local BITE_FIRST = 9
local BITE_SPEED = 18
local BITE_TIME = 0.9

local SHOVE_RANGE = 7.5
local SHOVE_COOLDOWN = 1
local SHOVE_PUSH = 46
local SHOVE_LIFT = 24

local WOOD_A = Color3.fromRGB(150, 108, 66)
local WOOD_B = Color3.fromRGB(132, 94, 56)
local WOOD_DARK = Color3.fromRGB(96, 66, 40)
local CRACKED = Color3.fromRGB(70, 48, 30)
local ROPE = Color3.fromRGB(196, 170, 120)
local SHARK = Color3.fromRGB(86, 100, 114)
local SHARK_BELLY = Color3.fromRGB(214, 218, 222)
local FOAM = Color3.fromRGB(235, 245, 255)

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

local function ghost(p: BasePart): BasePart
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	return p
end

local function burst(parent: Instance, at: Vector3, color: Color3, count: number, size: number, speed: number)
	local holder = ghost(part(parent, "Burst", Vector3.one, CFrame.new(at), color, Enum.Material.SmoothPlastic))
	holder.Transparency = 1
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

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unitOr(v: Vector3, fallback: Vector3): Vector3
	return if v.Magnitude > 1e-3 then v.Unit else fallback
end

-- ===== the raft =====
type Plank = { part: BasePart, weld: WeldConstraint, ring: number, angle: number, gone: boolean, marked: boolean }

local function buildRaft(parent: Instance, y: number): (BasePart, { Plank }, { Vector3 })
	local model = Instance.new("Model")
	model.Name = "Raft"
	model.Parent = parent
	local root = ghost(part(model, "RaftRoot", Vector3.new(2, 1, 2), CFrame.new(0, y, 0), WOOD_A, Enum.Material.Wood))
	root.Transparency = 1
	local function fix(p: BasePart): WeldConstraint
		p.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		return w
	end
	local planks: { Plank } = {}
	local spots: { Vector3 } = {}
	fix(
		part(
			model,
			"Hub",
			Vector3.new(PLANK_T, HUB_R * 2 + 0.6, HUB_R * 2 + 0.6),
			CFrame.new(0, y + 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)),
			WOOD_B,
			Enum.Material.WoodPlanks,
			Enum.PartType.Cylinder
		)
	)
	for a = 0, 5 do
		table.insert(spots, Vector3.new(math.cos(a) * 4.5, 3.5, math.sin(a) * 4.5))
	end
	for ring, sectors in ipairs(RING_SECTORS) do
		local r0 = HUB_R + (ring - 1) * RING_W
		local r1 = r0 + RING_W
		local width = 2 * r1 * math.tan(math.pi / sectors) + 0.1
		for s = 0, sectors - 1 do
			local angle = (s + (ring % 2) * 0.5) / sectors * 2 * math.pi
			-- neighbours overlap a little, so they sit at slightly different heights and never share a face
			local cf = CFrame.new(0, y + ((s + ring) % 2) * 0.05 + (ring % 2) * 0.025, 0)
				* CFrame.Angles(0, -angle - math.pi / 2, 0)
				* CFrame.new(0, 0, -(r0 + r1) / 2)
			local p = part(
				model,
				"Plank",
				Vector3.new(width, PLANK_T, RING_W - 0.12),
				cf,
				if (s + ring) % 2 == 0 then WOOD_A else WOOD_B,
				Enum.Material.WoodPlanks
			)
			table.insert(planks, { part = p, weld = fix(p), ring = ring, angle = angle, gone = false, marked = false })
			table.insert(spots, Vector3.new(math.cos(angle) * (r0 + r1) / 2, 3.5, math.sin(angle) * (r0 + r1) / 2))
			if ring == #RING_SECTORS and s % 2 == 0 then
				local barrel = ghost(
					part(
						model,
						"Float",
						Vector3.new(3.4, 2.6, 2.6),
						cf * CFrame.new(0, -1.5, -RING_W / 2 + 1.6),
						WOOD_DARK,
						Enum.Material.Wood,
						Enum.PartType.Cylinder
					)
				)
				barrel.Massless = true
				local w = fix(barrel)
				w.Part0 = p
			end
		end
		-- a rope hoop round each ring
		for s = 0, 23 do
			local a = s / 24 * 2 * math.pi
			local rope = ghost(
				part(
					model,
					"Rope",
					Vector3.new(2 * r0 * math.tan(math.pi / 24) + 0.1, 0.25, 0.35),
					CFrame.new(0, y + PLANK_T / 2 + 0.1 + (s % 2) * 0.03, 0)
						* CFrame.Angles(0, a, 0)
						* CFrame.new(0, 0, -r0),
					ROPE,
					Enum.Material.Fabric
				)
			)
			rope.Massless = true
			fix(rope)
		end
	end
	-- a broken mast with a lantern and a torn pennant
	local mast = part(
		model,
		"Mast",
		Vector3.new(11, 1.3, 1.3),
		CFrame.new(0, y + 6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		WOOD_DARK,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	mast.Massless = true
	fix(mast)
	local lantern = ghost(
		part(
			model,
			"Lantern",
			Vector3.new(1.1, 1.4, 1.1),
			CFrame.new(1.2, y + 9.6, 0),
			Color3.fromRGB(255, 200, 110),
			Enum.Material.Neon
		)
	)
	lantern.Massless = true
	fix(lantern)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Range = 28
	light.Brightness = 1.4
	light.Parent = lantern
	local pennant = ghost(
		part(
			model,
			"Pennant",
			Vector3.new(0.15, 2.6, 5),
			CFrame.new(0, y + 9.8, -3.1),
			Color3.fromRGB(150, 28, 28),
			Enum.Material.Fabric
		)
	)
	pennant.Massless = true
	fix(pennant)
	return root, planks, spots
end

-- ===== a shark: a chain of pieces that follows the path its nose took =====
type Piece = { part: BasePart, back: number, offset: CFrame }
type Shark = {
	pieces: { Piece },
	jaw: BasePart,
	jawRest: CFrame,
	pos: Vector3,
	dir: Vector3,
	trail: { Vector3 },
	state: string,
	side: number,
	radius: number,
	phase: number,
	t: number,
	a: Vector3,
	b: Vector3,
	out: Vector3,
	plank: Plank?,
	marker: BasePart?,
	hit: { [Player]: boolean },
	jawOpen: number,
	lastWake: number,
	prey: BasePart?,
	slot: number,
	aim: BasePart?,
	heldAt: number,
}

local function buildShark(parent: Instance, index: number): ({ Piece }, BasePart, CFrame)
	local model = Instance.new("Model")
	model.Name = "Shark" .. index
	model.Parent = parent
	local pieces: { Piece } = {}
	local function piece(
		name: string,
		size: Vector3,
		back: number,
		offset: CFrame,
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
			w.Color = color
			w.Material = Enum.Material.SmoothPlastic
			w.Parent = model
			p = w
		else
			p = part(model, name, size, CFrame.new(0, -200, 0), color, Enum.Material.SmoothPlastic, shape)
		end
		ghost(p)
		table.insert(pieces, { part = p, back = back, offset = offset })
		return p
	end
	local along = CFrame.Angles(0, math.rad(90), 0)
	local cyl = Enum.PartType.Cylinder
	local ball = Enum.PartType.Ball
	piece("Nose", Vector3.new(2.6, 2.6, 2.6), 1, CFrame.new(0, 0.1, 0), SHARK, ball)
	piece("Head", Vector3.new(3.4, 3.1, 3.1), 2.6, along, SHARK, cyl)
	piece("Chest", Vector3.new(4.4, 3.8, 3.8), 6, along, SHARK, cyl)
	piece("ChestBelly", Vector3.new(4.2, 3, 3.2), 6, CFrame.new(0, -0.6, 0) * along, SHARK_BELLY, cyl)
	piece("Mid", Vector3.new(4.2, 3.3, 3.3), 9.6, along, SHARK, cyl)
	piece("MidBelly", Vector3.new(4, 2.6, 2.8), 9.6, CFrame.new(0, -0.5, 0) * along, SHARK_BELLY, cyl)
	piece("Rear", Vector3.new(3.8, 2.4, 2.4), 12.8, along, SHARK, cyl)
	piece("Stock", Vector3.new(3.2, 1.4, 1.4), 15.6, along, SHARK, cyl)
	piece("Fin", Vector3.new(0.5, 3.8, 3.6), 6.4, CFrame.new(0, 3.5, 0), SHARK, nil, true)
	piece(
		"FinL",
		Vector3.new(3.4, 0.3, 1.8),
		5.4,
		CFrame.new(-2.6, -1, 0) * CFrame.Angles(0, math.rad(-25), math.rad(-22)),
		SHARK
	)
	piece(
		"FinR",
		Vector3.new(3.4, 0.3, 1.8),
		5.4,
		CFrame.new(2.6, -1, 0) * CFrame.Angles(0, math.rad(25), math.rad(22)),
		SHARK
	)
	piece("TailUp", Vector3.new(0.4, 4.2, 2.8), 17.6, CFrame.new(0, 2, 0), SHARK, nil, true)
	piece(
		"TailDown",
		Vector3.new(0.4, 2.6, 2.2),
		17.4,
		CFrame.new(0, -1.3, 0) * CFrame.Angles(0, 0, math.rad(180)),
		SHARK,
		nil,
		true
	)
	piece("EyeL", Vector3.new(0.5, 0.5, 0.5), 1.8, CFrame.new(-1.25, 0.6, 0), Color3.new(0, 0, 0), ball)
	piece("EyeR", Vector3.new(0.5, 0.5, 0.5), 1.8, CFrame.new(1.25, 0.6, 0), Color3.new(0, 0, 0), ball)
	piece("Teeth", Vector3.new(2.2, 0.35, 1.8), 1.3, CFrame.new(0, -0.75, 0), Color3.new(1, 1, 1))
	local jawRest = CFrame.new(0, -1.25, 0.2)
	local jaw = piece("Jaw", Vector3.new(2.5, 0.7, 2.8), 1.6, jawRest, SHARK_BELLY)
	return pieces, jaw, jawRest
end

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

	-- ===== water, swimming floor, barrels =====
	local water = ghost(
		part(
			folder,
			"FloodWater",
			Vector3.new(0.2, WATER_R * 2, WATER_R * 2),
			CFrame.new(0, SAND_TOP, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(24, 92, 132),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
	)
	water.Reflectance = 0.1
	water.Transparency = 0.18
	-- a solid layer deep under the surface: see-through parts vanish behind the glass of the Emperor's Box,
	-- so this is what the water looks like from in there
	local deepWater = ghost(
		part(
			folder,
			"DeepWater",
			Vector3.new(0.4, WATER_R * 2, WATER_R * 2),
			CFrame.new(0, SAND_TOP, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(16, 66, 100),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
	)
	deepWater.CastShadow = false
	local waterLevel = PIT_START
	local barrels: { BasePart } = {}
	for k = 1, 28 do
		local a = k / 28 * 2 * math.pi
		table.insert(
			barrels,
			ghost(
				part(
					folder,
					"Barrel",
					Vector3.new(3, 2.4, 2.4),
					CFrame.new(math.cos(a) * SWIM_R, SAND_TOP + 1.2, math.sin(a) * SWIM_R)
						* CFrame.Angles(0, 0, math.rad(90)),
					if k % 2 == 0 then Color3.fromRGB(170, 60, 40) else Color3.fromRGB(230, 220, 200),
					Enum.Material.Wood,
					Enum.PartType.Cylinder
				)
			)
		)
	end
	local function setWater(level: number)
		waterLevel = level
		-- below the sand it is a sheet seen through the open pit; above it, a slab standing on the sand
		local h = math.max(0.3, level - (SAND_TOP - 0.1))
		water.Size = Vector3.new(h, WATER_R * 2, WATER_R * 2)
		water.CFrame = CFrame.new(0, level - h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
		deepWater.Transparency = 0
		deepWater.Size = Vector3.new(0.4, WATER_R * 2, WATER_R * 2)
		local deepY = if level >= SAND_TOP + 0.5 then math.max(SAND_TOP + 0.3, level - DEEP_BELOW) else level - 2
		deepWater.CFrame = CFrame.new(0, deepY, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	setWater(PIT_START)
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

	local function deckY(): number
		return waterLevel + DECK_ABOVE - PLANK_T / 2
	end
	local raftRoot, planks, spots = buildRaft(folder, deckY())
	-- the raft is a real moving body held by two rigid constraints, not a part placed every frame: a player
	-- standing still on a placed part falls asleep and sinks through it as it rocks
	local raftGrip = Instance.new("Attachment")
	raftGrip.Parent = raftRoot
	local raftHold = Instance.new("AlignPosition")
	raftHold.Mode = Enum.PositionAlignmentMode.OneAttachment
	raftHold.Attachment0 = raftGrip
	raftHold.RigidityEnabled = true
	raftHold.Position = raftRoot.Position
	raftHold.Parent = raftRoot
	local raftTurn = Instance.new("AlignOrientation")
	raftTurn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	raftTurn.Attachment0 = raftGrip
	raftTurn.RigidityEnabled = true
	raftTurn.CFrame = raftRoot.CFrame.Rotation
	raftTurn.Parent = raftRoot
	raftRoot.Anchored = false
	pcall(function()
		raftRoot:SetNetworkOwner(nil)
	end)

	-- ripples on the water: flat rings that widen and fade
	type Ripple = { part: BasePart, t: number, life: number, from: number, to: number }
	local ripples: { Ripple } = {}
	local function ripple(at: Vector3, from: number, to: number, life: number)
		if #ripples > 60 then
			return
		end
		local p = ghost(
			part(
				fx,
				"Ripple",
				Vector3.new(0.08, from, from),
				CFrame.new(at.X, waterLevel + 0.05 + math.random() * 0.12, at.Z) * CFrame.Angles(0, 0, math.rad(90)),
				FOAM,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
		)
		p.Transparency = 0.55
		p.CastShadow = false
		table.insert(ripples, { part = p, t = 0, life = life, from = from, to = to })
	end
	local function splash(at: Vector3, size: number)
		burst(fx, Vector3.new(at.X, waterLevel + 0.5, at.Z), FOAM, math.floor(18 * size), 1.6 + size, 14 + 10 * size)
		ripple(at, 3 * size, 14 * size, 1.1)
		ripple(at, 1.5 * size, 9 * size, 0.8)
	end

	-- ===== players =====
	local players = ctx.Players :: { Player }
	local order = table.clone(spots)
	for i = #order, 2, -1 do
		local j = math.random(1, i)
		order[i], order[j] = order[j], order[i]
	end
	local lobbyFolder = workspace:FindFirstChild("Lobby")
	local viewer = lobbyFolder and lobbyFolder:FindFirstChild("ViewerSpot", true)
	local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
	if boxSpot then
		for _, player in ipairs(players) do
			ctx.Teleport(player, boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
		end
	end
	local function boardRaft()
		for i, player in ipairs(players) do
			if ctx.IsAlive(player) then
				local spot = order[(i - 1) % #order + 1]
				ctx.Teleport(
					player,
					CFrame.new(spot.X, deckY() + spot.Y, spot.Z) * CFrame.Angles(0, math.random() * 2 * math.pi, 0)
				)
			end
		end
	end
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

	local function raftRadius(): number
		local ring = 0
		for _, pl in ipairs(planks) do
			if not pl.gone and pl.ring > ring then
				ring = pl.ring
			end
		end
		return HUB_R + ring * RING_W
	end

	local function breakPlank(pl: Plank, pull: Vector3?)
		if pl.gone then
			return
		end
		pl.gone = true
		pl.weld:Destroy()
		local p = pl.part
		p.Color = CRACKED
		burst(fx, p.Position, Color3.fromRGB(110, 80, 50), 12, 1, 16)
		if pull then
			p.AssemblyLinearVelocity = pull
		end
		task.delay(0.5, function()
			if p.Parent then
				p.CanCollide = false
			end
		end)
		Debris:AddItem(p, 5)
	end

	-- ===== the raft floats on a spring: it rocks gently all the time and settles smoothly after a bump =====
	local tilt = Vector3.zero
	local tiltVel = Vector3.zero
	local heave, heaveVel = 0, 0
	local function bump(at: Vector3, out: Vector3)
		tiltVel += out:Cross(Vector3.yAxis) * BUMP_KICK
		heaveVel += 3.5
		splash(at, 2)
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and not inWater(root) then
				local d = flat(root.Position - at).Magnitude
				if d < BUMP_R then
					local k = 1 - d / BUMP_R * 0.6
					push(player, out * BUMP_PUSH * k + Vector3.new(0, BUMP_LIFT * k, 0))
				end
			end
		end
	end

	-- ===== sharks =====
	local sharks: { Shark } = {}
	local function addShark()
		local i = #sharks + 1
		local a = math.random() * 2 * math.pi
		local r = RAFT_R + 14 + math.random() * 12
		local pieces, jaw, jawRest = buildShark(folder, i)
		local pos = Vector3.new(math.cos(a) * (r + 30), waterLevel - CRUISE_DEPTH, math.sin(a) * (r + 30))
		table.insert(sharks, {
			pieces = pieces,
			jaw = jaw,
			jawRest = jawRest,
			pos = pos,
			dir = -unitOr(flat(pos), Vector3.xAxis),
			trail = {},
			state = "circle",
			side = if i % 2 == 0 then 1 else -1,
			radius = r,
			phase = math.random() * 6,
			t = 0,
			a = Vector3.zero,
			b = Vector3.zero,
			out = Vector3.xAxis,
			plank = nil,
			marker = nil,
			hit = {},
			jawOpen = 0,
			lastWake = 0,
			prey = nil,
			slot = i,
			aim = nil,
			heldAt = 0,
		})
	end
	for _ = 1, math.min(SHARKS_MAX, SHARKS_START + math.floor(#players / 8)) do
		addShark()
	end

	local enteredWater: { [Player]: number } = {}
	local grabbed: { [Player]: number } = {}
	local roundT = 0
	local fighting = false
	local flashMsg, flashUntil = "", 0

	-- swim toward a point: the nose turns at a limited rate, so the body curves instead of snapping
	local function steer(s: Shark, goal: Vector3, speed: number, turnRate: number, dt: number): number
		local to = flat(goal - s.pos)
		local dist = to.Magnitude
		local want = unitOr(to, flat(s.dir))
		local cur = unitOr(flat(s.dir), want)
		local angle = math.acos(math.clamp(cur:Dot(want), -1, 1))
		if angle > 1e-3 then
			local step = math.min(angle, turnRate * dt)
			local sign = if cur:Cross(want).Y >= 0 then 1 else -1
			cur = (CFrame.Angles(0, sign * step, 0) * cur).Unit
		end
		s.dir = cur
		s.pos += cur * math.min(speed * dt, math.max(dist, speed * dt * 0.5))
		return dist
	end
	local function depth(s: Shark, target: number, dt: number)
		s.pos = Vector3.new(s.pos.X, s.pos.Y + (target - s.pos.Y) * math.clamp(dt * 3.5, 0, 1), s.pos.Z)
	end

	local function nearestSwimmer(from: Vector3): BasePart?
		local bestRoot, bestD = nil, math.huge
		for player, t in pairs(enteredWater) do
			if os.clock() - t >= NOTICE and ctx.IsAlive(player) then
				local root = ctx.GetRoot(player)
				if root then
					local d = flat(root.Position - from).Magnitude
					if d < bestD then
						bestRoot, bestD = root, d
					end
				end
			end
		end
		return bestRoot
	end

	local function carry(s: Shark)
		local prey = s.prey
		if prey and prey.Parent then
			local at = s.pos + s.dir * 1.6 + Vector3.new(0, -0.4, 0)
			prey.CFrame = CFrame.lookAt(at, at + Vector3.new(-s.dir.Z, 0.01, s.dir.X))
				* CFrame.Angles(0, 0, math.rad(80) + math.sin(s.t * 22) * 0.35)
		end
	end

	local function breachHits(s: Shark)
		local side = Vector3.new(-s.out.Z, 0, s.out.X)
		for _, player in ipairs(ctx.GetAlive()) do
			if not s.hit[player] then
				local root = ctx.GetRoot(player)
				if root and not inWater(root) then
					local rel = root.Position - s.pos
					local alongBody = -rel:Dot(s.dir)
					if alongBody > -3 and alongBody < 15 and (rel + s.dir * alongBody).Magnitude < BREACH_HIT_R then
						s.hit[player] = true
						burst(fx, root.Position, FOAM, 22, 2, 22)
						if not s.prey and not grabbed[player] then
							-- the first one it reaches is taken in its jaws and carried off the raft
							grabbed[player] = os.clock()
							root.Anchored = true
							root.AssemblyLinearVelocity = Vector3.zero
							s.prey = root
							s.heldAt = os.clock()
							flashMsg = player.Name .. " was snatched off the raft by a shark!"
						else
							local which = if rel:Dot(side) >= 0 then 1 else -1
							push(player, (side * which + s.out * 0.5).Unit * KNOCK_PUSH + Vector3.new(0, KNOCK_LIFT, 0))
							flashMsg = player.Name .. " got hit by a leaping shark!"
						end
						flashUntil = os.clock() + 2
					end
				end
			end
		end
	end

	local function clearMarker(s: Shark)
		if s.marker then
			s.marker:Destroy()
			s.marker = nil
		end
	end

	local function trailPoint(s: Shark, back: number): Vector3
		local prev = s.pos
		local left = back
		for _, p in ipairs(s.trail) do
			local seg = (p - prev).Magnitude
			if seg >= left then
				return prev:Lerp(p, left / math.max(seg, 1e-3))
			end
			left -= seg
			prev = p
		end
		return prev - s.dir * left
	end

	local movedParts: { BasePart } = {}
	local movedCFs: { CFrame } = {}
	local function pose(s: Shark, clock: number, dt: number)
		local last = s.trail[1]
		if not last or (last - s.pos).Magnitude > 0.6 then
			table.insert(s.trail, 1, s.pos)
			if #s.trail > 44 then
				table.remove(s.trail)
			end
		end
		local fast = s.state == "bumpIn"
			or s.state == "breach"
			or s.state == "chase"
			or s.state == "biteIn"
			or s.state == "drag"
		local beat = clock * (if fast then 11 else 5.5) + s.phase
		local frames: { [number]: CFrame } = {}
		for _, pc in ipairs(s.pieces) do
			local frame = frames[pc.back]
			if not frame then
				local at = trailPoint(s, pc.back)
				local ahead = trailPoint(s, math.max(0, pc.back - 1.2))
				local fwd = unitOr(ahead - at, s.dir)
				local sway = math.sin(beat - pc.back * 0.42) * (0.05 + pc.back * 0.012)
				local up = if math.abs(fwd.Y) > 0.98 then Vector3.zAxis else Vector3.yAxis
				frame = CFrame.lookAt(at, at + fwd, up) * CFrame.Angles(0, sway, 0)
				frames[pc.back] = frame
			end
			table.insert(movedParts, pc.part)
			table.insert(movedCFs, frame * pc.offset)
		end
		local want = if s.state == "bite" or s.state == "breach" or (s.state == "chase") then 1 else 0
		s.jawOpen += (want - s.jawOpen) * math.clamp(dt * 8, 0, 1)
		for i, pc in ipairs(s.pieces) do
			if pc.part == s.jaw then
				movedCFs[#movedCFs - #s.pieces + i] = frames[pc.back]
					* s.jawRest
					* CFrame.new(0, 0, 1.4)
					* CFrame.Angles(math.rad(-32) * s.jawOpen, 0, 0)
					* CFrame.new(0, 0, -1.4)
			end
		end
		-- a wake where the fin cuts the surface
		if s.pos.Y > waterLevel - 2.2 and s.pos.Y < waterLevel and clock - s.lastWake > 0.45 then
			s.lastWake = clock
			local fin = trailPoint(s, 6.4)
			ripple(fin, 1.5, 6, 0.9)
		end
	end

	local function leave(s: Shark)
		s.state = "leave"
		s.t = 0
		s.plank = nil
		clearMarker(s)
	end

	local clock = 0
	local drain = 0 -- 0 to 1 while everything is drawn down into the open pit at the end
	local stepConn = RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		clock += dt
		-- the raft
		local idle = Vector3.new(math.sin(clock * 0.9) * 0.018, 0, math.cos(clock * 0.7) * 0.018)
		tiltVel += (-(tilt - idle) * SPRING - tiltVel * DAMPING) * dt
		tilt += tiltVel * dt
		heaveVel += (-heave * SPRING - heaveVel * DAMPING) * dt
		heave += heaveVel * dt
		local bob = math.sin(clock * 1.1) * 0.18
		local base = CFrame.new(0, deckY() + heave + bob, 0)
		local lean = if tilt.Magnitude > 1e-4 then CFrame.fromAxisAngle(tilt.Unit, tilt.Magnitude) else CFrame.identity
		raftHold.Position = base.Position - Vector3.new(0, drain * drain * DRAIN_DROP, 0)
		raftTurn.CFrame = CFrame.Angles(0, drain * drain * 9, 0) * lean * CFrame.Angles(drain * 0.5, 0, 0)

		for i = #ripples, 1, -1 do
			local r = ripples[i]
			r.t += dt
			local k = r.t / r.life
			if k >= 1 then
				r.part:Destroy()
				table.remove(ripples, i)
			else
				local d = r.from + (r.to - r.from) * (1 - (1 - k) ^ 2)
				r.part.Size = Vector3.new(0.08, d, d)
				r.part.Transparency = 0.55 + 0.45 * k
			end
		end
		for k, barrel in ipairs(barrels) do
			local a = k / 28 * 2 * math.pi
			local swirl = a + drain * drain * 7
			local br = SWIM_R * (1 - drain * 0.92)
			barrel.CFrame = CFrame.new(
				math.cos(swirl) * br,
				waterLevel + 0.3 + math.sin(clock * 1.3 + k) * 0.15 - drain * drain * DRAIN_DROP,
				math.sin(swirl) * br
			) * CFrame.Angles(0, 0, math.rad(90))
		end

		local chase = CHASE_START + (CHASE_END - CHASE_START) * math.clamp(roundT / ROUND_LIMIT, 0, 1)
		local radius = raftRadius()
		local cruiseY = waterLevel - CRUISE_DEPTH
		table.clear(movedParts)
		table.clear(movedCFs)
		for _, s in ipairs(sharks) do
			s.t += dt
			if drain > 0 then
				-- caught in the whirlpool: round and in and down
				local f = flat(s.pos)
				local a = math.atan2(f.Z, f.X) + dt * (1.2 + drain * 3)
				local r = math.max(3, f.Magnitude * (1 - dt * (0.5 + drain * 1.6)))
				local p = Vector3.new(math.cos(a) * r, cruiseY - drain * drain * DRAIN_DROP, math.sin(a) * r)
				s.dir = unitOr(p - s.pos, s.dir)
				s.pos = p
				s.state = "leave"
				pose(s, clock, dt)
				continue
			end
			if s.state == "bumpIn" then
				local d = steer(s, s.a, BUMP_SPEED, 2.6, dt)
				depth(s, if d < 16 then waterLevel - 5 else cruiseY, dt)
				if d < 2 then
					if fighting then
						bump(s.a, s.out)
					end
					leave(s)
				elseif s.t > 9 then
					leave(s)
				end
			elseif s.state == "breachIn" then
				local d = steer(s, s.a, 22, 2.4, dt)
				depth(s, cruiseY, dt)
				if d < 3 then
					s.state = "breachWarn"
					s.t = 0
					splash(s.a, 1.2)
				elseif s.t > 10 then
					leave(s)
				end
			elseif s.state == "breachWarn" then
				-- circling tight at the start of its run, fin high: the warning
				s.dir = unitOr(flat(s.dir):Lerp(s.out, math.clamp(dt * 5, 0, 1)), s.out)
				s.pos = Vector3.new(s.a.X, s.pos.Y, s.a.Z) - s.out * (2 + 2 * math.sin(s.t * 6))
				depth(s, waterLevel - 0.6, dt)
				if s.t >= BREACH_WARN then
					-- aimed once, at where its target stands right now; it does not follow them after that
					local aim = s.aim
					s.aim = nil
					if aim and aim.Parent and not inWater(aim) then
						local target = flat(aim.Position)
						local u = unitOr(target - flat(s.a), s.out)
						local mid = target:Dot(u)
						local off = (target - u * mid).Magnitude
						local half = math.sqrt(math.max(1, radius * radius - off * off))
						s.out = u
						s.b = target + u * (half - mid + BREACH_MARGIN)
					end
					s.state = "breach"
					s.t = 0
					table.clear(s.hit)
					splash(s.a, 2.4)
				end
			elseif s.state == "breach" then
				local length = (s.b - s.a).Magnitude
				local k = math.clamp(s.t * BREACH_SPEED / length, 0, 1)
				local ramp = BREACH_MARGIN / length
				local up = math.clamp(k / ramp, 0, 1)
				local down = math.clamp((1 - k) / ramp, 0, 1)
				local lift = math.min(up * up * (3 - 2 * up), down * down * (3 - 2 * down))
				local skim = deckY() + PLANK_T / 2 + 2.8
				local y = cruiseY + (skim - cruiseY) * lift + math.sin(k * math.pi) * 2.2
				local p = Vector3.new(s.a.X + (s.b.X - s.a.X) * k, y, s.a.Z + (s.b.Z - s.a.Z) * k)
				s.dir = unitOr(p - s.pos, s.out)
				s.pos = p
				if fighting then
					breachHits(s)
				end
				carry(s)
				if k >= 1 then
					splash(s.b, 2.6)
					if s.prey then
						s.state = "drag"
						s.t = 0
					else
						leave(s)
					end
				end
			elseif s.state == "biteIn" then
				local pl = s.plank
				if not pl or pl.gone then
					leave(s)
				else
					local d = steer(s, s.a, BITE_SPEED, 2.8, dt)
					depth(s, cruiseY, dt)
					if d < 2.5 then
						s.state = "bite"
						s.t = 0
						pl.part.Color = CRACKED
						splash(s.a, 1.3)
					elseif s.t > 9 then
						pl.marked = false
						leave(s)
					end
				end
			elseif s.state == "bite" then
				local pl = s.plank
				s.dir = unitOr(flat(s.dir):Lerp(-s.out, math.clamp(dt * 6, 0, 1)), -s.out)
				s.pos = Vector3.new(s.a.X, s.pos.Y, s.a.Z) + s.out * (1 + 0.5 * math.sin(s.t * 26))
				depth(s, waterLevel + 0.3, dt)
				if s.t >= BITE_TIME then
					if pl and fighting then
						breakPlank(pl, s.out * 16 + Vector3.new(0, -10, 0))
					end
					splash(s.a, 1.6)
					leave(s)
				end
			elseif s.state == "drag" then
				-- it has someone in its jaws: out and down, shaking them
				local prey = s.prey
				local away = unitOr(flat(s.pos), s.out)
				steer(s, s.pos + away * 30 + Vector3.new(-away.Z, 0, away.X) * 10 * s.side, CRUISE_SPEED * 1.2, 1.8, dt)
				s.pos = Vector3.new(s.pos.X, math.max(waterLevel - DRAG_DEPTH, s.pos.Y - 4.2 * dt), s.pos.Z)
				if prey and prey.Parent and os.clock() - s.heldAt < DRAG_TIME - 0.05 then
					carry(s)
					if clock - s.lastWake > 0.3 then
						s.lastWake = clock
						ripple(s.pos, 2, 7, 0.8)
					end
				else
					s.prey = nil
					leave(s)
				end
			elseif s.state == "leave" then
				-- under the raft it keeps going straight and deep, and comes up once it is clear
				local away = unitOr(flat(s.pos), s.out)
				local under = flat(s.pos).Magnitude < radius + 4
				if under then
					steer(s, s.pos + unitOr(flat(s.dir), away) * 20, CRUISE_SPEED * 1.7, 1, dt)
				else
					steer(
						s,
						s.pos + away * 30 + Vector3.new(-away.Z, 0, away.X) * 14 * s.side,
						CRUISE_SPEED * 1.4,
						2.2,
						dt
					)
				end
				depth(s, if under then waterLevel - 5.5 else cruiseY, dt)
				if flat(s.pos).Magnitude > radius + 12 then
					s.state = "circle"
				end
			else
				local root = nearestSwimmer(s.pos)
				if root then
					s.state = "chase"
					steer(s, root.Position, chase, 3.2, dt)
				else
					-- each shark keeps its own place in a ring round the raft, so they surround it
					s.state = "circle"
					local r = radius + 9 + (s.slot % 3) * 5 + math.sin(clock * 0.3 + s.phase) * 2
					local slotAngle = clock * 0.2 + s.slot / #sharks * 2 * math.pi
					local here = math.atan2(s.pos.Z, s.pos.X)
					local behind = (slotAngle - here + math.pi) % (2 * math.pi) - math.pi
					local a = here + math.clamp(behind, -0.2, 0.7)
					steer(
						s,
						Vector3.new(math.cos(a) * r, 0, math.sin(a) * r),
						CRUISE_SPEED * (if behind > 0.5 then 1.6 elseif behind < -0.1 then 0.6 else 1),
						1.8,
						dt
					)
				end
				depth(s, cruiseY + math.sin(clock * 0.8 + s.phase) * 0.35, dt)
			end
			if s.state == "circle" or s.state == "chase" then
				local f = flat(s.pos)
				if f.Magnitude < radius + 2.5 and s.pos.Y > waterLevel - 3 then
					local outward = unitOr(f, Vector3.xAxis) * (radius + 2.5)
					s.pos = Vector3.new(outward.X, s.pos.Y, outward.Z)
				end
			end
			pose(s, clock, dt)
		end
		workspace:BulkMoveTo(movedParts, movedCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end)

	local function freeShark(near: Vector3?): Shark?
		local best, bestD = nil, math.huge
		for _, s in ipairs(sharks) do
			if s.state == "circle" then
				local d = if near then flat(s.pos - near).Magnitude else math.random()
				if d < bestD then
					best, bestD = s, d
				end
			end
		end
		return best
	end

	local function startBump()
		local s = freeShark(nil)
		local radius = raftRadius()
		if not s or radius <= HUB_R then
			return
		end
		local out = unitOr(flat(s.pos), Vector3.xAxis)
		out = (CFrame.Angles(0, (math.random() - 0.5) * 1.2, 0) * out).Unit
		s.out = out
		s.a = out * (radius - 3)
		s.state = "bumpIn"
		s.t = 0
	end

	local function startBreach()
		local radius = raftRadius()
		local onRaft: { BasePart } = {}
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and not inWater(root) then
				table.insert(onRaft, root)
			end
		end
		if #onRaft == 0 then
			return
		end
		local aim = onRaft[math.random(1, #onRaft)]
		local target = flat(aim.Position)
		if target.Magnitude > radius then
			target = target.Unit * radius
		end
		local s = freeShark(nil)
		if not s then
			return
		end
		s.aim = aim
		-- the run goes over the target, in from the shark's side of the raft
		local u = unitOr(flat(target - s.pos), Vector3.xAxis)
		u = (CFrame.Angles(0, (math.random() - 0.5) * 0.5, 0) * u).Unit
		local mid = target:Dot(u)
		local off = (target - u * mid).Magnitude
		local half = math.sqrt(math.max(1, radius * radius - off * off))
		s.a = target - u * (mid + half + BREACH_MARGIN)
		s.b = target + u * (half - mid + BREACH_MARGIN)
		s.out = u
		s.state = "breachIn"
		s.t = 0
	end

	local function startBite()
		local ring = 0
		for _, pl in ipairs(planks) do
			if not pl.gone and not pl.marked and pl.ring > ring then
				ring = pl.ring
			end
		end
		if ring == 0 then
			return
		end
		local s = freeShark(nil)
		if not s then
			return
		end
		local best: Plank? = nil
		local bestD = math.huge
		for _, pl in ipairs(planks) do
			if not pl.gone and not pl.marked and pl.ring == ring then
				local d = (pl.part.Position - s.pos).Magnitude + math.random() * 20
				if d < bestD then
					best, bestD = pl, d
				end
			end
		end
		if not best then
			return
		end
		best.marked = true
		s.plank = best
		s.out = Vector3.new(math.cos(best.angle), 0, math.sin(best.angle))
		s.a = s.out * (HUB_R + ring * RING_W + 2.5)
		s.state = "biteIn"
		s.t = 0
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
		local look = flat(root.CFrame.LookVector)
		if look.Magnitude < 0.01 then
			return
		end
		look = look.Unit
		local best, bestD = nil, math.huge
		for _, other in ipairs(ctx.GetAlive()) do
			if other ~= player then
				local r = ctx.GetRoot(other)
				if r then
					local d = flat(r.Position - root.Position)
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
				local d = flat(r.Position - root.Position)
				local dir = if d.Magnitude > 0.1 then d.Unit else look
				push(best, dir * SHOVE_PUSH + Vector3.new(0, SHOVE_LIFT, 0))
			end
		end
	end)

	-- the pit doors: open for the whole round, so the flood, the raft and the sharks can come up out of the pit
	local lobby = workspace:FindFirstChild("Lobby")
	local colosseum = lobby and lobby:FindFirstChild("Colosseum")
	local floor = colosseum and colosseum:FindFirstChild("Floor")
	local doors: { Model } = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	local function placeDoors(amount: number)
		for _, door in ipairs(doors) do
			local closed = door:GetAttribute("ClosedPivot") :: CFrame
			local dir = (door:GetAttribute("SlideX") :: number?) or 1
			local dist = (door:GetAttribute("SlideDist") :: number?) or 113
			local drop = math.min(1, amount * 3) * 3.2
			local slide = math.max(0, (amount - 1 / 3) * 1.5) * dist
			door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
		end
	end
	local function moveDoors(from: number, to: number, seconds: number)
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			local t = i / steps
			placeDoors(from + (to - from) * t * t * (3 - 2 * t))
			task.wait(1 / 30)
		end
	end
	-- nothing may hang over the open pit, and no lava shows in this game
	local hidden: { { inst: BasePart, transparency: number } } = {}
	local lavaOff: { Instance } = {}
	local decor = colosseum and colosseum:FindFirstChild("FloorDecor")
	if decor and #doors > 0 then
		for _, d in ipairs(decor:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 1 and flat(d.Position).Magnitude < PIT_R + 2 then
				table.insert(hidden, { inst = d, transparency = d.Transparency })
				d.Transparency = 1
			end
		end
	end
	local lavaPit = floor and floor:FindFirstChild("LavaPit")
	if lavaPit then
		for _, d in ipairs(lavaPit:GetDescendants()) do
			if d:IsA("BasePart") then
				if
					d.Transparency < 1
					and (d.Material == Enum.Material.Neon or string.find(string.lower(d.Name), "lava") ~= nil)
				then
					table.insert(hidden, { inst = d, transparency = d.Transparency })
					d.Transparency = 1
				end
			elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Beam") then
				local effect = d :: any
				if effect.Enabled then
					table.insert(lavaOff, d)
					effect.Enabled = false
				end
			end
		end
	end

	-- ===== the round =====
	local winners: { Player } = {}
	local ok, err = pcall(function()
		-- the floor opens and the flood comes up out of the pit, carrying the raft and the sharks with it
		ctx.SetStatus("The floor opens...")
		task.spawn(moveDoors, 0, 1, 3)
		local f0 = os.clock()
		while os.clock() - f0 < FLOOD_TIME do
			local k = (os.clock() - f0) / FLOOD_TIME
			setWater(PIT_START + (WATER_LEVEL - PIT_START) * k * k * (3 - 2 * k))
			if k > 0.4 then
				ctx.SetStatus("The arena floods... and something is in the water!")
			end
			task.wait()
		end
		setWater(WATER_LEVEL)
		task.wait(0.8)
		boardRaft()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Sharks in the water! Get ready to shove... " .. i)
			task.wait(1)
		end
		remote:SetAttribute("Phase", "Fight")
		fighting = true
		local versus = (ctx.StartCount or #players) >= 2
		local champion: Player? = nil
		local lastOut: Player? = nil
		local t0 = os.clock()
		local nextBump = BUMP_START * 0.6
		local nextBreach = BREACH_FIRST
		local nextBite = BITE_FIRST
		local nextShark = SHARK_ADD_EVERY
		local function gap(from: number, to: number, t: number): number
			return (from + (to - from) * math.clamp(t / ROUND_LIMIT, 0, 1)) * (0.8 + math.random() * 0.4)
		end
		while true do
			local t = os.clock() - t0
			roundT = t
			-- with two or more players there is no time limit: it runs until one is left
			if t > ROUND_LIMIT and not versus then
				break
			end
			if t >= nextBump then
				startBump()
				nextBump = t + gap(BUMP_START, BUMP_END, t)
			end
			if t >= nextBreach then
				startBreach()
				nextBreach = t + gap(BREACH_START, BREACH_END, t)
			end
			if t >= nextBite then
				startBite()
				nextBite = t + gap(BITE_START, BITE_END, t)
			end
			if t >= nextShark and #sharks < SHARKS_MAX then
				addShark()
				nextShark = t + SHARK_ADD_EVERY
			end
			local left = 0
			local free: { Player } = {}
			local lastHeld: Player? = nil
			local eatenMsg: string? = nil
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				local out = false
				if root then
					local p = root.Position
					local held = grabbed[player]
					if held then
						if os.clock() - held >= DRAG_TIME then
							eatenMsg = player.Name .. " was dragged under by a shark!"
							burst(fx, Vector3.new(p.X, waterLevel + 0.5, p.Z), Color3.fromRGB(170, 20, 20), 40, 2, 20)
							root.Anchored = false
							grabbed[player] = nil
							out = true
						end
					elseif p.Y < SINK_Y then
						eatenMsg = player.Name .. " sank!"
						out = true
					elseif inWater(root) then
						if not enteredWater[player] then
							enteredWater[player] = os.clock()
							splash(p, 1)
						end
						setSpeed(player, SWIM_SPEED)
						for _, s in ipairs(sharks) do
							if
								(s.state == "circle" or s.state == "chase")
								and not s.prey
								and flat(s.pos - p).Magnitude < EAT_R
							then
								-- the bite: it takes hold and pulls them under
								grabbed[player] = os.clock()
								root.Anchored = true
								root.AssemblyLinearVelocity = Vector3.zero
								s.prey = root
								s.heldAt = os.clock()
								s.state = "drag"
								s.t = 0
								splash(p, 2)
								flashMsg = player.Name .. " was grabbed by a shark!"
								flashUntil = os.clock() + 2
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
					lastOut = player
					ctx.Eliminate(player)
				else
					local since = grabbed[player]
					if not since then
						table.insert(free, player)
					elseif not lastHeld or since > (grabbed[lastHeld] or 0) then
						lastHeld = player
					end
					left += 1
				end
			end
			if versus then
				-- someone in a shark's jaws is as good as gone: the last one still free has won
				if #free == 1 then
					champion = free[1]
					break
				elseif #free == 0 then
					champion = lastHeld or lastOut
					break
				end
			elseif left < 1 then
				break
			end
			ctx.SetStatus(
				eatenMsg
					or (if os.clock() < flashUntil then flashMsg else nil)
					or (
						if versus
							then string.format("Last one alive wins! | %d left", left)
							else string.format(
								"Stay out of the water! | %ds",
								math.max(0, math.ceil(ROUND_LIMIT - t))
							)
					)
			)
			task.wait(1 / CHECK_RATE)
		end
		if champion then
			ctx.SetStatus(champion.Name .. " is the last one alive and wins!")
			table.insert(winners, champion)
		end
		for _, p in ipairs(if versus then {} else ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end)
	if not ok then
		warn("Shark Platform error: " .. tostring(err))
	end
	fighting = false
	for player in pairs(grabbed) do
		local root = ctx.GetRoot(player)
		if root then
			root.Anchored = false
		end
	end
	remote:SetAttribute("Phase", "Over")
	for hum, speed in pairs(savedSpeed) do
		if hum.Parent then
			hum.WalkSpeed = speed
		end
	end

	-- the end: the flood sinks back until the pit is half full, with the raft still floating on it; the doors
	-- close over it, and only then is it all removed and the floor and the lava put back as they were
	task.delay(0.5, function()
		remote:Destroy()
		local from = waterLevel
		local d0 = os.clock()
		while os.clock() - d0 < DRAIN_TIME do
			local k = (os.clock() - d0) / DRAIN_TIME
			setWater(from + (PIT_HALF - from) * k * k * (3 - 2 * k))
			task.wait()
		end
		setWater(PIT_HALF)
		if #doors > 0 then
			moveDoors(1, 0, 2.5)
			placeDoors(0)
		end
		stepConn:Disconnect()
		folder:Destroy()
		for _, h in ipairs(hidden) do
			if h.inst.Parent then
				h.inst.Transparency = h.transparency
			end
		end
		for _, e in ipairs(lavaOff) do
			if e.Parent then
				(e :: any).Enabled = true
			end
		end
	end)
	return winners
end

return SharkPlatform
