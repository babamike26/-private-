--!strict
-- Gatehouses (ModuleScript in ServerScriptService)
-- The stone archways around the three gates in the arena wall, built once when the server starts and kept
-- for every mini game. Each gate in Colosseum.Decor is a dark arch disc on the wall (GateArch) with a plank
-- door (GateDoor) and bars (GateBar) in front: the door and bars are hidden and a barrel-vaulted porch is
-- built around the dark arch, its inside fading to pure black, with an arched portcullis that sinks into
-- the sand to open. Mini games open and close the portcullis with Gatehouses.set / Gatehouses.move.
-- While a mini game that needs the ground by the wall is running (CLEAR_FOR: its folder in workspace.Arenas),
-- the archways are hidden and the plank doors are shown again.
local RunService = game:GetService("RunService")

local Gatehouses = {}

local FLOOR_Y = 1.4 -- ctx.FloorY: 0.4 above the top of the arena sand
local GATE_FACE_R = 219.8 -- just in front of the dark arch on the arena wall
local GATE_DEPTH = 11 -- how far the archway reaches into the arena
local BACK = 3 -- the black back of the passage stands this far in front of the wall: the wall's red and gold bands run behind it
local GATE_VEILS = 6 -- see-through black sheets inside the passage: things fade in from the dark
local CLEAR_FOR = { ChariotRaceArena = true, GladiatorGauntlet = true } -- these build right up to the wall

export type Gate = {
	angle: number,
	out: Vector3,
	frame: CFrame, -- on the sand at the wall, looking at the middle of the arena
	hidden: { { part: BasePart, transparency: number } },
	grille: { BasePart },
	home: { CFrame },
	drop: number,
}

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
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
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local models: { Model } = {}

local STONE_LIGHT = Color3.fromRGB(222, 212, 192)
local STONE_DARK = Color3.fromRGB(188, 176, 154)
local IRON = Color3.fromRGB(46, 46, 50)

local function buildGates(parent: Instance, floorY: number): { Gate }
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local decor = col and col:FindFirstChild("Decor")
	local found: { { out: Vector3, radius: number, spring: number, parts: { BasePart } } } = {}
	local sandTop = floorY - 0.4
	if decor then
		for _, d in ipairs(decor:GetChildren()) do
			if d.Name == "GateArch" and d:IsA("BasePart") then
				local p = Vector3.new(d.Position.X, 0, d.Position.Z)
				local out = if p.Magnitude > 1 then p.Unit else Vector3.xAxis
				local radius = math.clamp(d.Size.Y / 2, 10, 18)
				table.insert(found, { out = out, radius = radius, spring = d.Position.Y - sandTop, parts = {} })
			end
		end
		for _, d in ipairs(decor:GetChildren()) do
			if (d.Name == "GateBar" or d.Name == "GateDoor") and d:IsA("BasePart") then
				for _, g in ipairs(found) do
					if (Vector3.new(d.Position.X, 0, d.Position.Z) - g.out * 220).Magnitude < 30 then
						table.insert(g.parts, d)
						break
					end
				end
			end
		end
	end
	if #found == 0 then
		for _, deg in ipairs({ 0, 180, 270 }) do
			local a = math.rad(deg)
			table.insert(
				found,
				{ out = Vector3.new(math.cos(a), 0, math.sin(a)), radius = 14, spring = 14, parts = {} }
			)
		end
	end
	local gates: { Gate } = {}
	local stone = Enum.Material.Marble -- the same stone as the arena wall; its grain has no direction to clash on turned blocks
	local black = Color3.new(0, 0, 0)
	for gi, g in ipairs(found) do
		local R = g.radius -- the arch's radius: half the width of the opening
		local S = g.spring -- height where the round top starts
		local D = GATE_DEPTH
		local at = g.out * GATE_FACE_R + Vector3.new(0, sandTop, 0)
		local frame = CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
		local model = Instance.new("Model")
		model.Name = "Gatehouse" .. gi
		model.Parent = parent
		table.insert(models, model)
		local function block(
			name: string,
			size: Vector3,
			cf: CFrame,
			color: Color3,
			mat: Enum.Material,
			collide: boolean
		): Part
			local p = part(model, name, size, frame * cf, color, mat)
			p.CanCollide = collide
			p.CanQuery = collide
			return p
		end
		local hidden = {}
		for _, p in ipairs(g.parts) do
			table.insert(hidden, { part = p, transparency = p.Transparency })
			p.Transparency = 1
		end
		-- pure black over the dark arch at the back, then veils of shadow in front of it: anything coming
		-- out of the passage fades in from nothing
		local function archFill(name: string, z: number, color: Color3, mat: Enum.Material, transparency: number)
			local sheets = { block(name, Vector3.new(R * 2, S, 0.1), CFrame.new(0, S / 2, z), color, mat, false) }
			local strips = 9
			for i = 1, strips do
				local y0, y1 = (i - 1) / strips * R, i / strips * R
				local half = math.sqrt(math.max(0, R * R - ((y0 + y1) / 2) ^ 2))
				local cf = CFrame.new(0, S + (y0 + y1) / 2, z)
				table.insert(sheets, block(name, Vector3.new(half * 2, y1 - y0, 0.1), cf, color, mat, false))
			end
			for _, p in ipairs(sheets) do
				p.Transparency = transparency
				p.CastShadow = false
			end
		end
		archFill("Shadow", -BACK, black, Enum.Material.Neon, 0)
		for i = 1, GATE_VEILS do
			archFill("ShadowVeil", -BACK - (i - 0.5) * ((D * 0.8 - BACK) / GATE_VEILS), black, Enum.Material.Neon, 0.5)
		end
		-- the lining of the passage is one unlit black all the way in: no bands, and the veils leave no line on it
		local ring = 12
		block(
			"PassageWall",
			Vector3.new(0.4, S, D),
			CFrame.new(-(R - 0.2), S / 2, -D / 2),
			black,
			Enum.Material.Neon,
			false
		)
		block(
			"PassageWall",
			Vector3.new(0.4, S, D),
			CFrame.new(R - 0.2, S / 2, -D / 2),
			black,
			Enum.Material.Neon,
			false
		)
		for j = 1, ring do
			local a = (j - 0.5) / ring * math.pi
			local cf = CFrame.new(math.cos(a) * (R - 0.2), S + math.sin(a) * (R - 0.2), -D / 2)
				* CFrame.Angles(0, 0, a - math.pi / 2)
			block("PassageVault", Vector3.new(math.pi * R / ring + 0.15, 0.4, D), cf, black, Enum.Material.Neon, false)
		end
		block(
			"PassageFloor",
			Vector3.new(R * 2, 0.12, D - 1),
			CFrame.new(0, 0.5, -(D - 1) / 2),
			black,
			Enum.Material.Neon,
			false
		)
		-- the stone archway: piers, imposts and a ring of voussoirs with a keystone
		local T = 4 -- thickness of the stonework around the opening
		for _, s in ipairs({ -1, 1 }) do
			local x = s * (R + T / 2)
			block("Pier", Vector3.new(T, S, D + 0.6), CFrame.new(x, S / 2, -D / 2), STONE_LIGHT, stone, true)
			block("PierBase", Vector3.new(T + 1, 1.8, D + 1.6), CFrame.new(x, 0.9, -D / 2), STONE_DARK, stone, true)
			block("Impost", Vector3.new(T + 1, 1.2, D + 1.6), CFrame.new(x, S - 0.2, -D / 2), STONE_DARK, stone, true)
			local torch = block(
				"TorchBowl",
				Vector3.new(1.4, 0.7, 1.4),
				CFrame.new(x, S * 0.6, -D - 1.2),
				IRON,
				Enum.Material.Metal,
				false
			)
			block(
				"TorchArm",
				Vector3.new(0.3, 0.3, 1.2),
				CFrame.new(x, S * 0.6 - 0.3, -D - 0.6),
				IRON,
				Enum.Material.Metal,
				false
			)
			local fire = Instance.new("Fire")
			fire.Size = 5
			fire.Heat = 9
			fire.Parent = torch
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 170, 90)
			light.Range = 22
			light.Parent = torch
		end
		local stones = 13
		for j = 1, stones do
			local a = (j - 0.5) / stones * math.pi
			local mid = R + T / 2
			local cf = CFrame.new(math.cos(a) * mid, S + math.sin(a) * mid, -D / 2)
				* CFrame.Angles(0, 0, a - math.pi / 2)
			local key = j == (stones + 1) / 2
			local size = Vector3.new(
				math.pi * (R + T) / stones + 0.1,
				if key then T + 1.4 else T,
				D + (if key then 1.4 else 0.6)
			)
			local color = if key
				then Color3.fromRGB(176, 128, 60)
				else STONE_LIGHT:Lerp(STONE_DARK, 0.12 + 0.2 * ((j * 7) % 5) / 4)
			block(
				if key then "Keystone" else "Voussoir",
				size,
				cf,
				color,
				if key then Enum.Material.Metal else stone,
				true
			)
		end
		-- the portcullis at the mouth follows the arch; it sinks into the sand to open
		local grille: { BasePart } = {}
		local bars = math.max(6, math.floor(R * 2 / 2.3))
		for i = 1, bars - 1 do
			local x = -R + i * (R * 2 / bars)
			local h = S + math.sqrt(math.max(0, R * R - x * x)) - 0.3
			table.insert(
				grille,
				block("Bar", Vector3.new(0.5, h, 0.5), CFrame.new(x, h / 2, -D + 0.5), IRON, Enum.Material.Metal, false)
			)
		end
		for _, y in ipairs({ S * 0.3, S * 0.75, S + R * 0.45 }) do
			local half = if y > S then math.sqrt(math.max(0, R * R - (y - S) * (y - S))) else R
			table.insert(
				grille,
				block(
					"CrossBar",
					Vector3.new(half * 2 - 0.4, 0.5, 0.6),
					CFrame.new(0, y, -D + 0.5),
					IRON,
					Enum.Material.Metal,
					false
				)
			)
		end
		local home = table.create(#grille)
		for i, p in ipairs(grille) do
			home[i] = p.CFrame
		end
		table.insert(gates, {
			angle = math.atan2(g.out.Z, g.out.X),
			out = g.out,
			frame = frame,
			hidden = hidden,
			grille = grille,
			home = home,
			drop = S + R + 1,
		})
	end
	return gates
end

local gates: { Gate }? = nil
local amountNow = 0
local saved: { { part: BasePart, transparency: number, collide: boolean } } = {}
local cleared = false

-- how far the portcullises are open: 0 = shut, 1 = sunk into the sand
function Gatehouses.set(amount: number)
	amountNow = amount
	for _, g in ipairs(Gatehouses.get()) do
		local out = table.create(#g.grille)
		for i, cf in ipairs(g.home) do
			out[i] = cf - Vector3.new(0, g.drop * amount, 0)
		end
		workspace:BulkMoveTo(g.grille, out, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- open or shut them over `seconds` (yields)
function Gatehouses.move(open: boolean, seconds: number)
	local from = amountNow
	local to = if open then 1 else 0
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		Gatehouses.set(from + (to - from) * (t * t * (3 - 2 * t)))
		if t >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

-- hides the archways and shows the plank doors again (true), or the reverse. Runs by itself when a CLEAR_FOR
-- game's folder appears; a game calls it first when it needs the doors back before it touches the wall.
function Gatehouses.setCleared(on: boolean)
	Gatehouses.get()
	if on == cleared then
		return
	end
	cleared = on
	if on then
		saved = {}
		for _, model in ipairs(models) do
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(saved, { part = d, transparency = d.Transparency, collide = d.CanCollide })
					d.Transparency = 1
					d.CanCollide = false
				elseif d:IsA("Fire") or d:IsA("PointLight") then
					(d :: any).Enabled = false
				end
			end
		end
	else
		for _, e in ipairs(saved) do
			if e.part.Parent then
				e.part.Transparency = e.transparency
				e.part.CanCollide = e.collide
			end
		end
		for _, model in ipairs(models) do
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("Fire") or d:IsA("PointLight") then
					(d :: any).Enabled = true
				end
			end
		end
	end
	for _, g in ipairs(Gatehouses.get()) do
		for _, h in ipairs(g.hidden) do
			if h.part.Parent then
				h.part.Transparency = if on then h.transparency else 1
			end
		end
	end
end

-- the gates (built the first time this is called)
function Gatehouses.get(): { Gate }
	local built = gates
	if built then
		return built
	end
	local old = workspace:FindFirstChild("Gatehouses")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Gatehouses"
	folder.Parent = workspace
	local made = buildGates(folder, FLOOR_Y)
	gates = made
	local arenas = workspace:FindFirstChild("Arenas")
	if arenas then
		local function check()
			local need = false
			for _, child in ipairs(arenas:GetChildren()) do
				if CLEAR_FOR[child.Name] then
					need = true
				end
			end
			Gatehouses.setCleared(need)
		end
		arenas.ChildAdded:Connect(check)
		arenas.ChildRemoved:Connect(function()
			task.defer(check)
		end)
		check()
	end
	return made
end

return Gatehouses
