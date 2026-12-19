--!strict
local RunService = game:GetService("RunService")

type Rig = {
	root: BasePart,
	welds: { [string]: Weld },
	base: { [string]: CFrame },
	last: Vector3,
	speed: number,
	phase: number,
	seed: number,
}

local rigs: { [Instance]: Rig } = {}

local function rigFor(model: Instance): Rig?
	local rig = rigs[model]
	if rig then
		return rig
	end
	local root = model:FindFirstChild("Body")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local made: Rig = {
		root = root,
		welds = {},
		base = {},
		last = root.Position,
		speed = 0,
		phase = math.random() * 6,
		seed = math.random() * 6,
	}
	rigs[model] = made
	return made
end

local function turn(rig: Rig, name: string, x: number, y: number)
	local weld = rig.welds[name]
	if not weld then
		local found = rig.root:FindFirstChild(name)
		if not found or not found:IsA("Weld") then
			return
		end
		weld = found
		rig.welds[name] = found
		rig.base[name] = found.C0
	end
	weld.C0 = rig.base[name] * CFrame.Angles(x, y, 0)
end

RunService.RenderStepped:Connect(function(dt)
	local arenas = workspace:FindFirstChild("Arenas")
	local folder = arenas and arenas:FindFirstChild("LionPit")
	if not folder then
		if next(rigs) then
			table.clear(rigs)
		end
		return
	end
	local now = os.clock()
	for _, model in ipairs(folder:GetChildren()) do
		if model.Name == "Lion" then
			local rig = rigFor(model)
			if rig then
				local pos = rig.root.Position
				local moved = Vector3.new(pos.X - rig.last.X, 0, pos.Z - rig.last.Z).Magnitude
				rig.last = pos
				rig.speed += (moved / math.max(dt, 0.001) - rig.speed) * math.min(1, dt * 8)
				rig.phase += rig.speed * dt * 0.42
				local pose = model:GetAttribute("Pose")
				local sway = math.sin(now * 2.2 + rig.seed) * 0.35
				if pose == "leap" then
					turn(rig, "LegFL", 1.1, 0)
					turn(rig, "LegFR", 1.0, 0)
					turn(rig, "LegBL", -1.0, 0)
					turn(rig, "LegBR", -0.9, 0)
					turn(rig, "Jaw", -0.5, 0)
					turn(rig, "Tail", -0.5, sway * 0.5)
				elseif pose == "crouch" then
					turn(rig, "LegFL", 0.55, 0)
					turn(rig, "LegFR", 0.55, 0)
					turn(rig, "LegBL", -0.45, 0)
					turn(rig, "LegBR", -0.45, 0)
					turn(rig, "Jaw", -0.25, 0)
					turn(rig, "Tail", 0.3, sway * 2)
				elseif pose == "perch" then
					turn(rig, "LegFL", 0, 0)
					turn(rig, "LegFR", 0, 0)
					turn(rig, "LegBL", 0, 0)
					turn(rig, "LegBR", 0, 0)
					turn(rig, "Jaw", -0.55, 0)
					turn(rig, "Tail", 0, sway)
				else
					local amp = math.clamp(rig.speed / 10, 0, 1) * 0.75
					turn(rig, "LegFL", math.sin(rig.phase) * amp, 0)
					turn(rig, "LegFR", math.sin(rig.phase + 0.6) * amp, 0)
					turn(rig, "LegBL", math.sin(rig.phase + math.pi) * amp, 0)
					turn(rig, "LegBR", math.sin(rig.phase + math.pi + 0.6) * amp, 0)
					turn(rig, "Jaw", -0.12 - 0.1 * math.sin(now * 3 + rig.seed), 0)
					turn(rig, "Tail", 0, sway)
				end
			end
		end
	end
	for model in pairs(rigs) do
		if not model.Parent then
			rigs[model] = nil
		end
	end
end)
