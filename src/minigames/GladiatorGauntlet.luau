--!strict
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))

local GladiatorGauntlet = {}
GladiatorGauntlet.Name = "Gladiator Gauntlet"
GladiatorGauntlet.Description =
	"One lap round the open lava pit! Spikes, pillar jumps, blades, boulders, sweepers, fire and crushers. 5 lives. First to the temple wins!"

local COUNTDOWN = 3
local ROUND_LIMIT = 240
local START_DEG = 11
local FINISH_DEG = 352
local LIVES = 5
local INVULNERABLE = 1.5
local FALL_GRACE = 4

local PIT_R = 109
local PIT_BOTTOM = -46
local R_IN = 109.5
local R_OUT = 219
local R_WALL = 219
local DROP = 64

local SPIKE_FROM, SPIKE_TO = 16, 46
local SPIKE_ROWS, SPIKE_COLS = 8, 10
local SPIKE_CYCLE, SPIKE_WARN, SPIKE_UP = 2.4, 0.6, 0.6

local JETTY_IN, JETTY_OUT = 52, 100.5
local JETTY_R = 72
local ROUTES = { 101, 89, 77 }

local BLADE_FROM, BLADE_TO = 105, 141
local BLADE_IN, BLADE_OUT = R_IN, R_OUT
local BLADE_BEAMS = { 110, 115, 120, 125, 130, 135 }
local BLADE_PIVOTS = { 123, 150.5, 178, 205.5 }
local BLADE_PIVOT_H = 24
local BLADE_ARM = 20
local BLADE_SWING = math.rad(50)
local BLADE_PERIOD = 2.0

local RAMP_FROM, RAMP_TOP, RAMP_END = 146, 186, 200
local RAMP_IN, RAMP_OUT = 125, 217.5
local BOULDER_LANES = 9
local RAMP_H = 20
local BOULDER_SIZE = 9
local BOULDER_SPEED = 30
local BOULDER_EVERY = 0.7

local DECK_R = 13
local ARM_LEN = 12
local TOWER_DEG, TOWER_R = 246, 130

local FIRE_LINES = { 274, 279, 284, 289, 294, 299, 304, 309 }
local FIRE_SEGS = 8
local FIRE_STEP = 1.6

local STOMP_FROM, STOMP_TO = 314, 348
local STOMP_IN, STOMP_OUT = R_IN, R_OUT
local STOMP_ROWS = { 319, 325, 331, 337, 343 }
local STOMP_COLS = 8
local STOMP_CYCLE = 2.8
local STOMP_LIFT = 12

local PUSH_BACK = 46
local PUSH_UP = 30

local MARBLE = Color3.fromRGB(232, 226, 212)
local TRAVERTINE = Color3.fromRGB(196, 178, 146)
local STONE_DARK = Color3.fromRGB(120, 104, 86)
local IRON = Color3.fromRGB(66, 66, 72)
local STEEL = Color3.fromRGB(210, 212, 220)
local WOOD = Color3.fromRGB(104, 70, 40)
local GOLD = Color3.fromRGB(212, 170, 60)
local CRIMSON = Color3.fromRGB(150, 24, 24)
local LAVA = Color3.fromRGB(255, 110, 20)
local WARN = Color3.fromRGB(210, 40, 30)
local AMBER = Color3.fromRGB(240, 160, 40)

local CHECKPOINTS = {
	{ deg = 6, r = 163, up = 0 },
	{ deg = 48.5, r = 125, up = 0 },
	{ deg = 101, r = 118, up = 0 },
	{ deg = 143, r = 162, up = 0 },
	{ deg = 191, r = 162, up = RAMP_H },
	{ deg = 264, r = 140, up = 0 },
	{ deg = 311, r = 163, up = 0 },
}

local function at(deg: number, r: number, y: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

local function radial(deg: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

local function tangent(deg: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(-math.sin(a), 0, math.cos(a))
end

-- local X points at the middle of the arena, local -Z is the running direction
local function trackCF(deg: number, r: number, y: number): CFrame
	local p = at(deg, r, y)
	return CFrame.lookAt(p, p + tangent(deg))
end

local function angleOf(p: Vector3): number
	return math.deg(math.atan2(p.Z, p.X)) % 360
end

local function getColosseum(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	return lobby and lobby:FindFirstChild("Colosseum")
end

function GladiatorGauntlet.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("GladiatorGauntlet")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Model")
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

	local colosseum = getColosseum()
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
	local function setPitOpen(on: boolean)
		local pit = floor and floor:FindFirstChild("LavaPit")
		if pit then
			pit:SetAttribute("Open", on)
			for _, l in ipairs(pit:GetDescendants()) do
				if l:IsA("PointLight") then
					l.Enabled = on
				end
			end
		end
	end

	type Hidden = { inst: BasePart, transparency: number, collide: boolean }
	local hidden: { Hidden } = {}
	local decor = colosseum and colosseum:FindFirstChild("FloorDecor")
	if decor then
		local patterns = decor:FindFirstChild("SandPatterns")
		local props = decor:FindFirstChild("GladiatorProps")
		for _, group in ipairs({ patterns, props }) do
			if group then
				for _, d in ipairs(group:GetDescendants()) do
					if d:IsA("BasePart") then
						local inPit = Vector3.new(d.Position.X, 0, d.Position.Z).Magnitude < PIT_R + 2
						if
							group == props
							or inPit
							or d.Name == "SandDrift"
							or (d.Parent :: Instance).Name == "SandDrift"
						then
							table.insert(hidden, { inst = d, transparency = d.Transparency, collide = d.CanCollide })
							d.Transparency = 1
							d.CanCollide = false
						end
					end
				end
			end
		end
	end

	local allParts: { BasePart } = {}
	local allBase: { CFrame } = {}
	local sink = DROP

	local function raw(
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
	local function part(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = raw(folder, name, size, cf, color, mat, shape)
		table.insert(allParts, p)
		table.insert(allBase, cf)
		return p
	end
	local function ghost(p: BasePart): BasePart
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		return p
	end
	-- a moving piece: placed every frame, never by the rise
	local function dyn(name: string, size: Vector3, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		return raw(folder, name, size, CFrame.new(0, -500, 0), color, mat, shape)
	end
	local function blk(
		name: string,
		deg: number,
		r: number,
		y0: number,
		y1: number,
		across: number,
		along: number,
		color: Color3,
		mat: Enum.Material
	): Part
		return part(name, Vector3.new(across, y1 - y0, along), trackCF(deg, r, (y0 + y1) / 2), color, mat)
	end
	local function drum(
		name: string,
		pos: Vector3,
		y0: number,
		y1: number,
		dia: number,
		color: Color3,
		mat: Enum.Material
	): Part
		return part(
			name,
			Vector3.new(y1 - y0, dia, dia),
			CFrame.new(pos.X, (y0 + y1) / 2, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			mat,
			Enum.PartType.Cylinder
		)
	end
	local function arcWall(
		name: string,
		r: number,
		d0: number,
		d1: number,
		y0: number,
		top: (number) -> number,
		thick: number,
		color: Color3,
		mat: Enum.Material
	)
		local n = math.max(1, math.ceil((d1 - d0) / 3))
		local step = (d1 - d0) / n
		local along = 2 * (r + thick) * math.sin(math.rad(step / 2)) + 0.3
		for i = 0, n - 1 do
			local deg = d0 + (i + 0.5) * step
			local y1 = top(deg)
			blk(name, deg, r, y0, y1, thick, along, color, mat)
			ghost(
				blk(
					name .. "Cap",
					deg,
					r,
					y1,
					y1 + 0.7,
					thick + 1,
					along,
					if i % 2 == 0 then GOLD else STONE_DARK,
					Enum.Material.Marble
				)
			)
		end
	end
	local function flat(y: number): (number) -> number
		return function(_deg: number): number
			return y
		end
	end
	local function radialWall(name: string, deg: number, r0: number, r1: number, y0: number, y1: number)
		if r1 - r0 < 1 then
			return
		end
		blk(name, deg, (r0 + r1) / 2, y0, y1, r1 - r0, 2, TRAVERTINE, Enum.Material.Limestone)
		ghost(blk(name .. "Cap", deg, (r0 + r1) / 2, y1, y1 + 0.7, r1 - r0, 3, GOLD, Enum.Material.Marble))
	end
	local function beam(
		name: string,
		from: Vector3,
		to: Vector3,
		width: number,
		color: Color3,
		mat: Enum.Material
	): Part
		local mid = (from + to) / 2
		return part(
			name,
			Vector3.new(width, 1.5, (to - from).Magnitude),
			CFrame.lookAt(mid, to) * CFrame.new(0, -0.75, 0),
			color,
			mat
		)
	end
	local function brazier(pos: Vector3)
		local bowl = part(
			"Brazier",
			Vector3.new(1.4, 4.5, 4.5),
			CFrame.new(pos + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		ghost(bowl)
		local fire = Instance.new("Fire")
		fire.Size = 7
		fire.Heat = 12
		fire.Parent = bowl
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Range = 26
		light.Brightness = 1.2
		light.Parent = bowl
	end

	local wallTop = floorY + 14

	-- ===== start =====
	local mid = (R_IN + R_OUT) / 2
	ghost(
		blk(
			"StartLine",
			START_DEG,
			mid,
			floorY,
			floorY + 0.15,
			R_OUT - R_IN,
			3,
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
	)
	for _, r in ipairs({ R_IN + 3.5, R_OUT - 4 }) do
		blk("Pylon", START_DEG, r, floorY, floorY + 34, 7, 7, MARBLE, Enum.Material.Marble)
		ghost(blk("PylonBand", START_DEG, r, floorY + 28, floorY + 30, 8, 8, GOLD, Enum.Material.Metal))
		brazier(at(START_DEG, r, floorY + 34))
	end
	ghost(blk("Lintel", START_DEG, mid, floorY + 26, floorY + 29, R_OUT - R_IN, 3, MARBLE, Enum.Material.Marble))
	for k = 0, 5 do
		if k ~= 2 and k ~= 3 then
			ghost(
				blk(
					"Banner",
					START_DEG,
					R_IN + 12 + k * (R_OUT - R_IN - 24) / 5,
					floorY + 15,
					floorY + 26,
					10,
					0.4,
					CRIMSON,
					Enum.Material.Fabric
				)
			)
		end
	end
	local function sign(board: BasePart, text: string, w: number, h: number)
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.CanvasSize = Vector2.new(w, h)
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(0.94, 0.8)
			label.Position = UDim2.fromScale(0.03, 0.1)
			label.BackgroundTransparency = 1
			label.Text = text
			label.Font = Enum.Font.Antique
			label.TextScaled = true
			label.TextColor3 = GOLD
			label.Parent = gui
			gui.Parent = board
		end
	end
	sign(
		ghost(blk("Sign", START_DEG, mid, floorY + 29, floorY + 38, 44, 2, STONE_DARK, Enum.Material.Marble)),
		"GLADIATOR GAUNTLET",
		880,
		180
	)
	for row = 0, 2 do
		for col = 0, 4 do
			local tip = trackCF(8.6 + row * 3.4, R_IN + 15 + col * (R_OUT - R_IN - 30) / 4, floorY + 0.12)
			for _, turn in ipairs({ -0.62, 0.62 }) do
				local arm = ghost(
					part(
						"Arrow",
						Vector3.new(1.6, 0.2, 9),
						tip * CFrame.Angles(0, turn, 0) * CFrame.new(0, 0, 4.5),
						GOLD,
						Enum.Material.Neon
					)
				)
				arm.Transparency = 0.15
			end
		end
	end

	-- ===== finish: a temple front across the whole track =====
	ghost(
		blk(
			"FinishLine",
			FINISH_DEG,
			mid,
			floorY,
			floorY + 0.15,
			R_OUT - R_IN,
			3,
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
	)
	local across = R_OUT - R_IN
	blk("TempleStep", 354.6, mid, floorY, floorY + 1.2, across, 14, MARBLE, Enum.Material.Marble)
	blk("TempleStep", 355.4, mid, floorY + 1.2, floorY + 2.4, across, 9.5, MARBLE, Enum.Material.Marble)
	blk("TempleWall", 357.6, mid, floorY, floorY + 36, across, 3, TRAVERTINE, Enum.Material.Limestone)
	for k = 0, 9 do
		local r = R_IN + 6 + k * (across - 12) / 9
		local pos = at(355.3, r, 0)
		drum("TempleColumn", pos, floorY + 2.4, floorY + 28.5, 5, MARBLE, Enum.Material.Marble)
		ghost(blk("TempleCapital", 355.3, r, floorY + 28.5, floorY + 30, 6.5, 6.5, GOLD, Enum.Material.Metal))
		ghost(blk("TempleBase", 355.3, r, floorY + 2.4, floorY + 3.4, 6.5, 6.5, MARBLE, Enum.Material.Marble))
	end
	ghost(blk("TempleBeam", 355.5, mid, floorY + 30, floorY + 34, across, 10, MARBLE, Enum.Material.Marble))
	ghost(blk("TempleFrieze", 353.7, mid, floorY + 31, floorY + 33, across - 4, 0.6, GOLD, Enum.Material.Metal))
	for k = 0, 4 do
		ghost(
			blk(
				"TemplePediment",
				355.5,
				mid,
				floorY + 34 + k * 3,
				floorY + 37 + k * 3,
				across * (1 - k * 0.19),
				10,
				if k % 2 == 0 then MARBLE else TRAVERTINE,
				Enum.Material.Marble
			)
		)
	end
	sign(
		ghost(blk("TempleSign", 353.6, mid, floorY + 37.5, floorY + 45.5, 40, 0.6, STONE_DARK, Enum.Material.Marble)),
		"VICTORY",
		800,
		160
	)
	local doorGlow = ghost(blk("TempleDoor", 356.9, mid, floorY + 2.4, floorY + 26, 22, 1, GOLD, Enum.Material.Neon))
	do
		local light = Instance.new("PointLight")
		light.Color = GOLD
		light.Range = 40
		light.Brightness = 2
		light.Parent = doorGlow
		for _, r in ipairs({ mid - 16, mid + 16 }) do
			brazier(at(354.2, r, floorY + 1.2))
		end
	end
	local confetti = Instance.new("ParticleEmitter")
	confetti.Color = ColorSequence.new(GOLD, CRIMSON)
	confetti.Size = NumberSequence.new(0.9)
	confetti.Lifetime = NumberRange.new(2, 3.5)
	confetti.Speed = NumberRange.new(30, 55)
	confetti.SpreadAngle = Vector2.new(70, 70)
	confetti.EmissionDirection = Enum.NormalId.Back
	confetti.Acceleration = Vector3.new(0, -30, 0)
	confetti.Rotation = NumberRange.new(0, 360)
	confetti.RotSpeed = NumberRange.new(-200, 200)
	confetti.Rate = 0
	confetti.Parent = doorGlow

	-- ===== 1: spike field =====
	type Pad = { pad: BasePart, spikes: { BasePart }, down: { CFrame }, phase: number, state: number }
	local pads: { { Pad } } = {}
	local spikeRowDeg = (SPIKE_TO - SPIKE_FROM) / SPIKE_ROWS
	local spikeColW = (R_OUT - R_IN) / SPIKE_COLS
	for row = 0, SPIKE_ROWS - 1 do
		pads[row + 1] = {}
		local deg = SPIKE_FROM + (row + 0.5) * spikeRowDeg
		for col = 0, SPIKE_COLS - 1 do
			local r = R_IN + (col + 0.5) * spikeColW
			local along = math.rad(spikeRowDeg) * r - 0.8
			local cf = trackCF(deg, r, floorY + 0.12)
			local pad =
				ghost(part("SpikePad", Vector3.new(spikeColW - 0.8, 0.24, along), cf, IRON, Enum.Material.DiamondPlate))
			local spikes: { BasePart } = {}
			local down: { CFrame } = {}
			for sx = -1, 1, 2 do
				for sz = -1, 1, 2 do
					local scf = cf * CFrame.new(sx * spikeColW / 4, -1.8, sz * along / 4)
					table.insert(spikes, ghost(part("Spike", Vector3.new(1, 3.2, 1), scf, STEEL, Enum.Material.Metal)))
					table.insert(down, scf)
				end
			end
			pads[row + 1][col + 1] =
				{ pad = pad, spikes = spikes, down = down, phase = row * 0.5 + ((row + col) % 2) * 1.0, state = 0 }
		end
	end

	-- ===== 2: pillar jumps over the pit =====
	radialWall("WallIn", 56.5, PIT_R, R_WALL, floorY, floorY + 18)
	radialWall("WallOut", 95, PIT_R, R_WALL, floorY, floorY + 18)
	arcWall("RimWall", PIT_R + 1.5, 56.5, 95, floorY, flat(floorY + 16), 2, TRAVERTINE, Enum.Material.Limestone)
	for _, deg in ipairs({ JETTY_IN, JETTY_OUT }) do
		blk(
			"Jetty",
			deg,
			(JETTY_R + PIT_R + 1) / 2,
			floorY - 2,
			floorY,
			PIT_R + 1 - JETTY_R,
			14,
			MARBLE,
			Enum.Material.Marble
		)
		for _, r in ipairs({ JETTY_R + 4, 92 }) do
			drum("JettyPier", at(deg, r, 0), PIT_BOTTOM, floorY - 2, 7, TRAVERTINE, Enum.Material.Limestone)
		end
		brazier(at(deg - 3.2, PIT_R + 4, floorY))
		brazier(at(deg + 3.2, PIT_R + 4, floorY))
	end
	type Pillar = { parts: { BasePart }, base: { CFrame }, pos: Vector3, kind: string, phase: number, touched: number }
	local pillars: { Pillar } = {}
	for route, r in ipairs(ROUTES) do
		local edge = math.deg(13.5 / r)
		local a0, a1 = JETTY_IN + edge, JETTY_OUT - edge
		local n = math.max(1, math.floor(math.rad(a1 - a0) * r / 13.5 + 0.5))
		for k = 0, n do
			local deg = a0 + k * (a1 - a0) / n
			local top = floorY + (if route == 1 and k % 2 == 1 then 2.5 else 0)
			local pos = at(deg, r, top)
			local shaft = raw(
				folder,
				"PillarShaft",
				Vector3.new(top - 1.2 - PIT_BOTTOM, 5, 5),
				CFrame.new(pos.X, (top - 1.2 + PIT_BOTTOM) / 2, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
				TRAVERTINE,
				Enum.Material.Limestone,
				Enum.PartType.Cylinder
			)
			local cap = raw(
				folder,
				"Top",
				Vector3.new(1.2, 7, 7),
				CFrame.new(pos.X, top - 0.6, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
				if route == 3 then STONE_DARK else MARBLE,
				Enum.Material.Marble,
				Enum.PartType.Cylinder
			)
			local ring = ghost(
				raw(
					folder,
					"PillarRing",
					Vector3.new(0.5, 6, 6),
					CFrame.new(pos.X, top - 1.5, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
					if route == 2 then GOLD else IRON,
					Enum.Material.Metal,
					Enum.PartType.Cylinder
				)
			)
			local kind = if route == 1 then "still" elseif route == 2 then "bob" else "crumble"
			table.insert(pillars, {
				parts = { shaft, cap, ring },
				base = { shaft.CFrame, cap.CFrame, ring.CFrame },
				pos = pos,
				kind = kind,
				phase = k * 1.1,
				touched = -100,
			})
		end
	end

	-- ===== 3: swinging blades =====
	type Blade = { deg: number, r: number, arm: BasePart, blade: BasePart, phase: number }
	local blades: { Blade } = {}
	for i, deg in ipairs(BLADE_BEAMS) do
		ghost(
			blk(
				"BladeBeam",
				deg,
				(BLADE_IN + BLADE_OUT) / 2,
				floorY + BLADE_PIVOT_H,
				floorY + BLADE_PIVOT_H + 1.6,
				BLADE_OUT - BLADE_IN,
				1.6,
				WOOD,
				Enum.Material.Wood
			)
		)
		for _, r in ipairs({ BLADE_IN + 0.8, BLADE_OUT - 0.8 }) do
			ghost(blk("BladePost", deg, r, floorY, floorY + BLADE_PIVOT_H, 1.6, 1.6, WOOD, Enum.Material.Wood))
		end
		for j, r in ipairs(BLADE_PIVOTS) do
			local arm = ghost(dyn("BladeArm", Vector3.new(0.6, BLADE_ARM, 0.6), IRON, Enum.Material.Metal))
			local blade = ghost(dyn("Blade", Vector3.new(8, 3.4, 0.5), STEEL, Enum.Material.Metal))
			table.insert(blades, {
				deg = deg,
				r = r,
				arm = arm,
				blade = blade,
				phase = (i - 1) * 0.6 * math.pi + (j - 1) * 0.5 * math.pi,
			})
		end
	end

	-- ===== 4: boulder ramp =====
	local function rampTop(deg: number): number
		return floorY + RAMP_H * math.clamp((deg - RAMP_FROM) / (RAMP_TOP - RAMP_FROM), 0, 1)
	end
	local rampMid = (RAMP_IN + RAMP_OUT) / 2
	local slope = math.atan(RAMP_H / (math.rad(RAMP_TOP - RAMP_FROM) * rampMid))
	radialWall("RampGate", RAMP_FROM - 1, PIT_R, RAMP_IN - 1.5, floorY, wallTop)
	radialWall("RampGate", RAMP_FROM - 1, RAMP_OUT + 1.5, R_WALL, floorY, wallTop)
	do
		local step = 2
		local along = 2 * RAMP_OUT * math.sin(math.rad(step / 2)) / math.cos(slope) + 0.6
		for deg = RAMP_FROM, RAMP_END - step, step do
			local mid = deg + step / 2
			local onRamp = mid < RAMP_TOP
			local cf = trackCF(mid, rampMid, rampTop(mid))
				* CFrame.Angles(if onRamp then slope else 0, 0, 0)
				* CFrame.new(0, -1, 0)
			part(
				"Ramp",
				Vector3.new(RAMP_OUT - RAMP_IN, 2, along),
				cf,
				if onRamp then TRAVERTINE else MARBLE,
				if onRamp then Enum.Material.Limestone else Enum.Material.Marble
			)
		end
	end
	local function railTop(deg: number): number
		return rampTop(deg) + 9
	end
	arcWall("RampWall", RAMP_OUT + 0.75, RAMP_FROM, RAMP_END, floorY, railTop, 1.5, TRAVERTINE, Enum.Material.Limestone)
	arcWall("RampWall", RAMP_IN - 0.75, RAMP_FROM, 194.5, floorY, railTop, 1.5, TRAVERTINE, Enum.Material.Limestone)
	arcWall(
		"RampWall",
		RAMP_IN - 0.75,
		194.5,
		197.5,
		floorY,
		flat(floorY + RAMP_H - 0.1),
		1.5,
		TRAVERTINE,
		Enum.Material.Limestone
	)
	arcWall("RampWall", RAMP_IN - 0.75, 197.5, RAMP_END, floorY, railTop, 1.5, TRAVERTINE, Enum.Material.Limestone)
	radialWall("RampEnd", RAMP_END + 0.4, PIT_R, RAMP_OUT + 1.5, floorY, floorY + RAMP_H + 9)
	do
		local n = 18
		for i = 0, n - 1 do
			local deg = RAMP_FROM - 1 + (i + 0.5) * (RAMP_END + 1.4 - RAMP_FROM) / n
			local moat = ghost(
				blk(
					"Moat",
					deg,
					(PIT_R + RAMP_IN - 1.5) / 2,
					floorY,
					floorY + 0.35,
					RAMP_IN - 1.5 - PIT_R,
					math.rad(56 / n) * RAMP_IN + 0.4,
					LAVA,
					Enum.Material.Neon
				)
			)
			moat.Transparency = 0.1
		end
	end
	type Boulder = { part: BasePart, deg: number, r: number, spin: number }
	local boulders: { Boulder } = {}
	local function spawnBoulder()
		local r = RAMP_IN + 6 + math.random(0, BOULDER_LANES - 1) * 10.5
		local b = ghost(
			raw(
				fx,
				"Boulder",
				Vector3.one * BOULDER_SIZE,
				CFrame.new(at(RAMP_TOP - 1, r, rampTop(RAMP_TOP) + BOULDER_SIZE / 2)),
				STONE_DARK,
				Enum.Material.Slate,
				Enum.PartType.Ball
			)
		)
		table.insert(boulders, { part = b, deg = RAMP_TOP - 1, r = r, spin = 0 })
	end
	brazier(at(RAMP_TOP, RAMP_IN + 3, floorY + RAMP_H))
	brazier(at(RAMP_TOP, RAMP_OUT - 3, floorY + RAMP_H))

	-- ===== 5: sweeper decks high over the pit =====
	local deckY = floorY + RAMP_H
	type Deck = { pos: Vector3, bars: { BasePart }, speed: number }
	local decks: { Deck } = {}
	local deckSpots = {
		{ deg = 198, r = 88, bars = 1, speed = 2.2 },
		{ deg = 219, r = 62, bars = 2, speed = -1.9 },
		{ deg = 240, r = 88, bars = 1, speed = 3.0 },
	}
	for _, spot in ipairs(deckSpots) do
		local pos = at(spot.deg, spot.r, deckY)
		drum("Deck", pos, deckY - 2, deckY, DECK_R * 2, MARBLE, Enum.Material.Marble)
		ghost(drum("DeckTrim", pos, deckY - 2.6, deckY - 2, DECK_R * 2 + 1.5, GOLD, Enum.Material.Metal))
		drum("DeckShaft", pos, PIT_BOTTOM, deckY - 2.6, 9, TRAVERTINE, Enum.Material.Limestone)
		drum("Hub", pos, deckY, deckY + 3.2, 3.4, IRON, Enum.Material.Metal)
		local bars: { BasePart } = {}
		for _ = 1, spot.bars do
			table.insert(bars, ghost(dyn("Sweeper", Vector3.new(ARM_LEN * 2, 1.6, 1.6), WARN, Enum.Material.Metal)))
		end
		table.insert(decks, { pos = pos, bars = bars, speed = spot.speed })
	end
	local towerPos = at(TOWER_DEG, TOWER_R, deckY)
	local function edgeToward(from: Vector3, to: Vector3, back: number): Vector3
		local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Unit
		return from + d * back
	end
	do
		local bridgeStart = at(196, RAMP_IN - 1.5, deckY)
		beam(
			"Bridge",
			bridgeStart,
			edgeToward(decks[1].pos, bridgeStart, DECK_R - 1),
			5,
			WOOD,
			Enum.Material.WoodPlanks
		)
		beam(
			"Bridge",
			edgeToward(decks[1].pos, decks[2].pos, DECK_R - 1),
			edgeToward(decks[2].pos, decks[1].pos, DECK_R - 1),
			4,
			WOOD,
			Enum.Material.WoodPlanks
		)
		beam(
			"Bridge",
			edgeToward(decks[2].pos, decks[3].pos, DECK_R - 1),
			edgeToward(decks[3].pos, decks[2].pos, DECK_R - 1),
			4,
			WOOD,
			Enum.Material.WoodPlanks
		)
		beam(
			"Bridge",
			edgeToward(decks[3].pos, towerPos, DECK_R - 1),
			edgeToward(towerPos, decks[3].pos, 8),
			5,
			WOOD,
			Enum.Material.WoodPlanks
		)
		part(
			"Tower",
			Vector3.new(18, deckY - floorY, 18),
			trackCF(TOWER_DEG, TOWER_R, (deckY + floorY) / 2),
			MARBLE,
			Enum.Material.Marble
		)
		ghost(
			part(
				"TowerBand",
				Vector3.new(19, 1.2, 19),
				trackCF(TOWER_DEG, TOWER_R, deckY - 2.5),
				GOLD,
				Enum.Material.Metal
			)
		)
		local fwd = tangent(TOWER_DEG)
		local top = towerPos + fwd * 9
		local foot = Vector3.new(top.X, floorY + 0.2, top.Z) + fwd * 42
		beam("TowerRamp", top, foot, 14, TRAVERTINE, Enum.Material.Limestone)
		brazier(towerPos + radial(TOWER_DEG) * 7 - fwd * 7)
		brazier(towerPos - radial(TOWER_DEG) * 7 - fwd * 7)
	end

	-- ===== 6: fire lines =====
	type Jet = { flame: BasePart, emitter: ParticleEmitter, nozzle: BasePart, state: number }
	local jets: { { Jet } } = {}
	local fireSegW = (R_OUT - R_IN) / FIRE_SEGS
	for i, deg in ipairs(FIRE_LINES) do
		jets[i] = {}
		for j = 0, FIRE_SEGS - 1 do
			local r = R_IN + (j + 0.5) * fireSegW
			local nozzle = ghost(
				blk("FireGrate", deg, r, floorY, floorY + 0.3, fireSegW - 0.6, 2.4, IRON, Enum.Material.DiamondPlate)
			)
			local flame =
				ghost(blk("Flame", deg, r, floorY + 0.3, floorY + 8.5, fireSegW - 0.8, 1.6, LAVA, Enum.Material.Neon))
			flame.Transparency = 1
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/fire_main.dds"
			e.Color = ColorSequence.new(Color3.fromRGB(255, 190, 80), Color3.fromRGB(230, 60, 20))
			e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3.5), NumberSequenceKeypoint.new(1, 0.5) })
			e.Transparency = NumberSequence.new(0.1, 1)
			e.Lifetime = NumberRange.new(0.5, 0.8)
			e.Speed = NumberRange.new(10, 14)
			e.EmissionDirection = Enum.NormalId.Top
			e.LightEmission = 0.8
			e.Rate = 22
			e.Enabled = false
			e.Parent = nozzle
			jets[i][j + 1] = { flame = flame, emitter = e, nozzle = nozzle, state = 0 }
		end
	end
	local function fireOn(line: number, seg: number, k: number): boolean
		local dir = if line % 2 == 0 then 1 else -1
		local gap = (dir * k + line * 3) % FIRE_SEGS
		return seg ~= gap and seg ~= (gap + 1) % FIRE_SEGS
	end

	-- ===== 7: crushers =====
	type Stomper = { block: BasePart, shadow: BasePart, cf: CFrame, phase: number, h: number, state: number }
	local stompers: { { Stomper } } = {}
	local stompW = (STOMP_OUT - STOMP_IN) / STOMP_COLS
	for row, deg in ipairs(STOMP_ROWS) do
		stompers[row] = {}
		ghost(
			blk(
				"CrushBeam",
				deg,
				(STOMP_IN + STOMP_OUT) / 2,
				floorY + STOMP_LIFT + 11,
				floorY + STOMP_LIFT + 13,
				STOMP_OUT - STOMP_IN,
				3,
				WOOD,
				Enum.Material.Wood
			)
		)
		for _, r in ipairs({ STOMP_IN + 1, STOMP_OUT - 1 }) do
			ghost(blk("CrushPost", deg, r, floorY, floorY + STOMP_LIFT + 11, 2, 2, WOOD, Enum.Material.Wood))
		end
		for col = 0, STOMP_COLS - 1 do
			local r = STOMP_IN + (col + 0.5) * stompW
			local cf = trackCF(deg, r, floorY)
			local shadow = ghost(
				part(
					"CrushMark",
					Vector3.new(stompW - 1, 0.2, 13),
					cf * CFrame.new(0, 0.1, 0),
					STONE_DARK,
					Enum.Material.Slate
				)
			)
			local block = dyn("Crusher", Vector3.new(stompW - 1, 10, 13), TRAVERTINE, Enum.Material.Marble)
			stompers[row][col + 1] =
				{ block = block, shadow = shadow, cf = cf, phase = row * 0.7 + col * 1.1, h = 1, state = 0 }
		end
	end

	local function setRise(down: number)
		local cfs = table.create(#allBase) :: { CFrame }
		local off = Vector3.new(0, -down, 0)
		for i, cf in ipairs(allBase) do
			cfs[i] = cf + off
		end
		workspace:BulkMoveTo(allParts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		sink = down
	end
	setRise(DROP)

	-- ===== players =====
	local players = ctx.Players :: { Player }
	local savedSpeed: { [Humanoid]: number } = {}
	local progress: { [Player]: number } = {}
	local lastDeg: { [Player]: number } = {}
	local hits: { [Player]: number } = {}
	local lastHit: { [Player]: number } = {}
	local lobby = workspace:FindFirstChild("Lobby")
	local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
	local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
	local function toBox(player: Player)
		if boxSpot then
			ctx.Teleport(player, boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
		else
			ctx.Teleport(player, trackCF(6, 163, floorY + 4))
		end
	end
	for _, player in ipairs(players) do
		progress[player] = 0
		lastDeg[player] = 0
		hits[player] = 0
		toBox(player)
	end
	local function spawnOnGrid()
		for i, player in ipairs(players) do
			if player.Parent and ctx.IsAlive(player) then
				local row = math.floor((i - 1) / 7)
				local col = (i - 1) % 7
				local deg = 3 + row * 2.2
				local r = R_IN + 22 + col * 11
				ctx.Teleport(player, trackCF(deg, r, floorY + 3.5))
				if not TestBots.isBot(player) then
					remote:FireClient(player, "Look", tangent(deg))
				end
				progress[player] = deg
				lastDeg[player] = deg
				player:SetAttribute("GauntletLives", LIVES)
				local char = player.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum then
					savedSpeed[hum] = hum.WalkSpeed
					hum.WalkSpeed = 0
				end
			end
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
		local holder = ghost(raw(fx, "Flash", Vector3.one, CFrame.new(pos), color, Enum.Material.SmoothPlastic))
		holder.Transparency = 1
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

	local function loseLife(player: Player, what: string): boolean
		hits[player] += 1
		local left = LIVES - hits[player]
		player:SetAttribute("GauntletLives", left)
		local now = os.clock()
		if left <= 0 then
			statusMsg = player.Name .. " was knocked out by the " .. what .. "!"
			statusUntil = now + 2
			ctx.Eliminate(player)
			return false
		end
		statusMsg = player.Name
			.. " got hit by the "
			.. what
			.. "! "
			.. left
			.. (if left == 1 then " life" else " lives")
			.. " left"
		statusUntil = now + 1.5
		return true
	end

	local function hit(player: Player, push: Vector3, what: string)
		if not running or not ctx.IsAlive(player) then
			return
		end
		local now = os.clock()
		if now - (lastHit[player] or -10) < INVULNERABLE then
			return
		end
		lastHit[player] = now
		local root = ctx.GetRoot(player)
		if root then
			flash(root.Position, WARN)
		end
		if loseLife(player, what) then
			if TestBots.isBot(player) then
				TestBots.push(player, push)
			else
				remote:FireClient(player, "Push", push)
			end
		end
	end

	local function checkpointCF(deg: number): CFrame
		local cp = CHECKPOINTS[1]
		for _, c in ipairs(CHECKPOINTS) do
			if c.deg <= deg + 0.5 then
				cp = c
			end
		end
		return trackCF(cp.deg + math.random() * 1.5, cp.r + math.random(-8, 8), floorY + cp.up + 3.5)
	end

	-- into the lava: back to the last checkpoint; costs a life unless a trap just threw you in
	local function fall(player: Player, deg: number, pos: Vector3)
		if not ctx.IsAlive(player) then
			return
		end
		local now = os.clock()
		local alive = true
		if running and now - (lastHit[player] or -10) > FALL_GRACE then
			lastHit[player] = now
			flash(pos, LAVA)
			alive = loseLife(player, "lava")
		end
		if alive then
			ctx.Teleport(player, checkpointCF(deg))
		end
	end

	local function backPush(deg: number): Vector3
		return -tangent(deg) * PUSH_BACK + Vector3.new(0, PUSH_UP, 0)
	end

	-- ===== traps in motion =====
	local clock = 0
	local nextBoulder = 0
	local stepConn = RunService.Heartbeat:Connect(function(dt)
		clock += dt
		local off = Vector3.new(0, -sink, 0)

		if sink == 0 then
			for _, row in ipairs(pads) do
				for _, pd in ipairs(row) do
					local t = (clock + pd.phase) % SPIKE_CYCLE
					local state = if t >= SPIKE_CYCLE - SPIKE_UP
						then 2
						elseif t >= SPIKE_CYCLE - SPIKE_UP - SPIKE_WARN then 1
						else 0
					if state ~= pd.state then
						pd.state = state
						pd.pad.Color = if state == 0 then IRON elseif state == 1 then AMBER else WARN
						for n, s in ipairs(pd.spikes) do
							s.CFrame = pd.down[n] + Vector3.new(0, if state == 2 then 3.2 else 0, 0)
						end
					end
				end
			end
		end

		for _, pl in ipairs(pillars) do
			local dy = 0
			if pl.kind == "bob" then
				dy = math.sin(clock * 2 * math.pi / 3.2 + pl.phase) * 3
			elseif pl.kind == "crumble" then
				local t = clock - pl.touched
				if t < 1.1 then
					dy = math.sin(clock * 40) * 0.15
				elseif t < 1.7 then
					dy = -34 * (t - 1.1) / 0.6
				elseif t < 4.5 then
					dy = -34
				elseif t < 5.5 then
					dy = -34 * (5.5 - t)
				end
			end
			if pl.kind ~= "still" or sink > 0 then
				local v = off + Vector3.new(0, dy, 0)
				for n, p in ipairs(pl.parts) do
					p.CFrame = pl.base[n] + v
				end
			elseif pl.phase ~= -1 then
				pl.phase = -1
				for n, p in ipairs(pl.parts) do
					p.CFrame = pl.base[n]
				end
			end
		end

		for _, b in ipairs(blades) do
			local theta = math.sin(clock * 2 * math.pi / BLADE_PERIOD + b.phase) * BLADE_SWING
			local pivot = at(b.deg, b.r, floorY + BLADE_PIVOT_H) + off
			local down = (radial(b.deg) * math.sin(theta) - Vector3.yAxis * math.cos(theta)).Unit
			local tan = tangent(b.deg)
			local up = -down
			local swingDir = tan:Cross(up).Unit
			b.arm.CFrame = CFrame.fromMatrix(pivot + down * (BLADE_ARM / 2), tan, up, swingDir)
			b.blade.CFrame = CFrame.fromMatrix(pivot + down * (BLADE_ARM + 0.5), tan, up, swingDir)
		end

		for _, deck in ipairs(decks) do
			for n, bar in ipairs(deck.bars) do
				local th = clock * deck.speed + (n - 1) * math.pi / #deck.bars
				bar.CFrame = CFrame.fromMatrix(
					deck.pos + off + Vector3.new(0, 1.6, 0),
					Vector3.new(math.cos(th), 0, math.sin(th)),
					Vector3.yAxis
				)
			end
		end

		local fireK = math.floor(clock / FIRE_STEP)
		local fireFrac = clock / FIRE_STEP - fireK
		for i, line in ipairs(jets) do
			for j, jet in ipairs(line) do
				local on = running and fireOn(i, j - 1, fireK)
				local state = if on
					then 2
					elseif running and fireFrac > 0.6 and fireOn(i, j - 1, fireK + 1) then 1
					else 0
				if state ~= jet.state then
					jet.state = state
					jet.flame.Transparency = if state == 2 then 0.45 else 1
					jet.emitter.Enabled = state == 2
					jet.nozzle.Color = if state == 0 then IRON else WARN
				end
			end
		end

		for _, row in ipairs(stompers) do
			for _, st in ipairs(row) do
				local t = (clock + st.phase) % STOMP_CYCLE
				local h, state = 1, 0
				if t >= 2.3 then
					h = (t - 2.3) / 0.5
				elseif t >= 1.92 then
					h, state = 0, 2
				elseif t >= 1.8 then
					h, state = 1 - (t - 1.8) / 0.12, 2
				elseif t >= 1.3 then
					state = 1
				end
				if not running then
					h, state = 1, 0
				end
				st.h = h
				st.block.CFrame = st.cf * CFrame.new(0, 5.2 + h * STOMP_LIFT, 0) + off
				if state ~= st.state then
					st.state = state
					st.shadow.Color = if state == 0 then STONE_DARK else WARN
				end
			end
		end

		if running and clock >= nextBoulder then
			spawnBoulder()
			nextBoulder = clock + BOULDER_EVERY * (0.7 + math.random() * 0.6)
		end
		for i = #boulders, 1, -1 do
			local bo = boulders[i]
			bo.deg -= math.deg(BOULDER_SPEED * dt / bo.r)
			bo.spin += BOULDER_SPEED * dt / (BOULDER_SIZE / 2)
			if bo.deg <= RAMP_FROM + 1.5 or not running then
				flash(bo.part.Position, STONE_DARK)
				bo.part:Destroy()
				table.remove(boulders, i)
			else
				local pos = at(bo.deg, bo.r, rampTop(bo.deg) + BOULDER_SIZE / 2)
				bo.part.CFrame = CFrame.lookAt(pos, pos - tangent(bo.deg)) * CFrame.Angles(-bo.spin, 0, 0)
			end
		end

		if sink > 0 then
			return
		end
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root then
				local p = root.Position
				local deg = angleOf(p)
				local r = math.sqrt(p.X * p.X + p.Z * p.Z)
				local inPit = p.Y < floorY - 12 and r < PIT_R + 3
				local inMoat = deg > RAMP_FROM - 1
					and deg < RAMP_END + 0.4
					and r > PIT_R
					and r < RAMP_IN - 1.5
					and p.Y < floorY + 6
				if inPit or inMoat then
					fall(player, deg, p)
				elseif not running then
					continue
				elseif deg >= SPIKE_FROM and deg < SPIKE_TO and r >= R_IN and r < R_OUT then
					local pd =
						pads[math.floor((deg - SPIKE_FROM) / spikeRowDeg) + 1][math.floor((r - R_IN) / spikeColW) + 1]
					if pd and pd.state == 2 and p.Y < floorY + 6.5 then
						hit(player, backPush(deg) + Vector3.new(0, 15, 0), "spikes")
					end
				elseif deg > JETTY_IN and deg < JETTY_OUT and r < PIT_R then
					for _, pl in ipairs(pillars) do
						if pl.kind == "crumble" and clock - pl.touched > 5.5 then
							local dx, dz = p.X - pl.pos.X, p.Z - pl.pos.Z
							if dx * dx + dz * dz < 20 and p.Y > pl.pos.Y and p.Y < pl.pos.Y + 6 then
								pl.touched = clock
							end
						end
					end
				elseif deg > BLADE_FROM and deg < BLADE_TO then
					for _, b in ipairs(blades) do
						if math.abs(deg - b.deg) < 3 then
							local lp = b.blade.CFrame:PointToObjectSpace(p)
							if math.abs(lp.X) < 5 and math.abs(lp.Y) < 4.3 and math.abs(lp.Z) < 1.9 then
								local vel = math.cos(clock * 2 * math.pi / BLADE_PERIOD + b.phase)
								local swingDir = b.blade.CFrame.ZVector
								local dir = if math.abs(vel) > 0.2
									then swingDir * math.sign(vel)
									else swingDir * math.sign(lp.Z + 0.001)
								hit(
									player,
									Vector3.new(dir.X, 0, dir.Z).Unit * PUSH_BACK
										- tangent(b.deg) * 14
										+ Vector3.new(0, PUSH_UP, 0),
									"blade"
								)
							end
						end
					end
				elseif deg > RAMP_FROM and deg < RAMP_TOP + 2 and r > RAMP_IN and r < RAMP_OUT then
					for _, bo in ipairs(boulders) do
						if (p - bo.part.Position).Magnitude < BOULDER_SIZE / 2 + 2 then
							hit(player, -tangent(bo.deg) * PUSH_BACK * 1.2 + Vector3.new(0, PUSH_UP + 8, 0), "boulder")
						end
					end
				elseif deg > 185 and deg < 250 and r < PIT_R and p.Y > deckY and p.Y < deckY + 5.2 then
					for _, deck in ipairs(decks) do
						local dx, dz = p.X - deck.pos.X, p.Z - deck.pos.Z
						if dx * dx + dz * dz < (ARM_LEN + 1) * (ARM_LEN + 1) then
							for n = 1, #deck.bars do
								local th = clock * deck.speed + (n - 1) * math.pi / #deck.bars
								local ux, uz = math.cos(th), math.sin(th)
								local along = dx * ux + dz * uz
								if math.abs(dx * uz - dz * ux) < 1.7 and math.abs(along) > 1.5 then
									local s = math.sign(deck.speed) * math.sign(along)
									hit(player, Vector3.new(-uz, 0, ux) * s * 50 + Vector3.new(0, 24, 0), "sweeper")
								end
							end
						end
					end
				elseif deg > FIRE_LINES[1] - 2 and deg < FIRE_LINES[#FIRE_LINES] + 2 and r >= R_IN and r < R_OUT then
					local i = math.floor((deg - FIRE_LINES[1]) / 5 + 0.5) + 1
					local line = jets[i]
					if line and math.abs(math.rad(deg - FIRE_LINES[i]) * r) < 1.9 and p.Y < floorY + 10 then
						local jet = line[math.floor((r - R_IN) / fireSegW) + 1]
						if jet and jet.state == 2 then
							hit(player, backPush(deg), "fire")
						end
					end
				elseif deg > STOMP_FROM and deg < STOMP_TO and r > STOMP_IN and r < STOMP_OUT then
					local row = stompers[math.floor((deg - STOMP_ROWS[1]) / 6 + 0.5) + 1]
					local st = row and row[math.floor((r - STOMP_IN) / stompW) + 1]
					if st and st.h < 0.4 then
						local lp = st.cf:PointToObjectSpace(p)
						if math.abs(lp.X) < stompW / 2 + 0.3 and math.abs(lp.Z) < 7.3 then
							hit(player, backPush(deg) * 0.8, "crusher")
						end
					end
				end
			end
		end
	end)

	-- ===== the round =====
	local winner: Player? = nil
	local ok, err = pcall(function()
		ctx.SetStatus("The pit opens...")
		setPitOpen(true)
		moveDoors(0, 1, 3)
		ctx.SetStatus("The Gauntlet rises!")
		local steps = 4 * 20
		for i = 1, steps do
			local t = i / steps
			setRise(DROP * (1 - t * t * (3 - 2 * t)))
			task.wait(1 / 20)
		end
		setRise(0)
		spawnOnGrid()
		task.wait(1)
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and not TestBots.isBot(player) then
				remote:FireClient(player, "Look", tangent(angleOf(root.Position)))
			end
		end
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Gladiators, take your marks... " .. i)
			task.wait(1)
		end
		unfreeze()
		running = true
		local t0 = os.clock()
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			local leader, best = nil, -math.huge
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root then
					local deg = angleOf(root.Position)
					local d = (deg - lastDeg[player] + 180) % 360 - 180
					lastDeg[player] = deg
					progress[player] += d
					if progress[player] >= FINISH_DEG then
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
				local pct = math.clamp(math.floor((best - START_DEG) / (FINISH_DEG - START_DEG) * 100), 0, 99)
				ctx.SetStatus(
					string.format(
						"Run the Gauntlet! Leader: %s (%d%%) | %d left | %ds",
						if leader then leader.Name else "-",
						pct,
						alive,
						math.max(0, math.ceil(ROUND_LIMIT - t))
					)
				)
			end
			task.wait(0.1)
		end
		running = false
		if winner then
			ctx.SetStatus((winner :: Player).Name .. " reached the temple and wins!")
			confetti:Emit(220)
			task.wait(1.5)
		else
			local bestP = -math.huge
			for _, player in ipairs(ctx.GetAlive()) do
				if progress[player] > bestP then
					winner, bestP = player, progress[player]
				end
			end
			if winner then
				ctx.SetStatus("Time's up! " .. (winner :: Player).Name .. " got the furthest and wins!")
			end
		end
	end)
	if not ok then
		warn("Gladiator Gauntlet error: " .. tostring(err))
	end
	running = false
	unfreeze()
	for _, player in ipairs(players) do
		player:SetAttribute("GauntletLives", nil)
	end

	for _, player in ipairs(players) do
		if player.Parent and ctx.GetRoot(player) then
			toBox(player)
		end
	end
	if ok then
		local steps = 2 * 20
		for i = 1, steps do
			local t = i / steps
			setRise(DROP * t * t * (3 - 2 * t))
			task.wait(1 / 20)
		end
	end
	stepConn:Disconnect()
	remote:Destroy()
	folder:Destroy()
	for _, player in ipairs(players) do
		local root = player.Parent and ctx.GetRoot(player)
		if root and root.Position.Y < floorY - 2 then
			toBox(player)
		end
	end
	if ok then
		moveDoors(1, 0, 2)
	end
	placeDoors(0)
	setPitOpen(false)
	for _, h in ipairs(hidden) do
		if h.inst.Parent then
			h.inst.Transparency = h.transparency
			h.inst.CanCollide = h.collide
		end
	end
	return if winner then { winner :: Player } else {}
end

return GladiatorGauntlet
