--!strict
local Maze = require(script.Parent.Maze)
local Rules = require(script.Parent.Rules)
local Looks = {}
local M = Enum.Material
local V = Vector3.new
local rgb = Color3.fromRGB

local themes = {
	["Hedge Garden"] = { M.LeafyGrass, rgb(44, 107, 52), M.Grass, rgb(121, 148, 74), rgb(176, 217, 85), "Vine" },
	Catacomb = { M.Cobblestone, rgb(74, 68, 80), M.Slate, rgb(94, 88, 82), rgb(255, 138, 47), "Torch" },
	["White Marble Palace"] = {
		M.Marble,
		rgb(242, 236, 219),
		M.Marble,
		rgb(194, 201, 211),
		rgb(216, 168, 60),
		"Column",
	},
	["Sandstone Ruins"] = { M.Sandstone, rgb(192, 128, 78), M.Sand, rgb(232, 196, 138), rgb(152, 68, 35), "Column" },
	["Bronze Labyrinth"] = { M.Metal, rgb(142, 87, 46), M.DiamondPlate, rgb(76, 66, 53), rgb(67, 214, 173), "Torch" },
}

function Looks.radius(pos: Vector3): number
	return math.sqrt(pos.X ^ 2 + pos.Z ^ 2)
end

function Looks.overlaps(pos: Vector3, box: BasePart, padding: number): boolean
	local point = box.CFrame:PointToObjectSpace(pos)
	return math.abs(point.X) < box.Size.X / 2 + padding and math.abs(point.Z) < box.Size.Z / 2 + padding
end

function Looks.start(m: any, i: number, total: number, y: number): CFrame
	local n = #m.starts
	local slot = math.floor((i - 1) * n / total)
	local first = math.ceil(slot * total / n)
	local last = math.ceil((slot + 1) * total / n) - 1
	local x, z = Maze.center(m, m.starts[slot + 1])
	local pos = V(x, y, z)
		+ V(-z, 0, x).Unit * ((i - 1 - (first + last) / 2) * math.min(4, 10 / math.max(1, last - first)))
	return CFrame.lookAt(pos, V(0, y, 0))
end

function Looks.hide(hidden: { () -> () })
	local lobby = workspace:FindFirstChild("Lobby")
	local arena = lobby and lobby:FindFirstChild("Colosseum")
	local decor = arena and arena:FindFirstChild("FloorDecor")
	if not decor then
		return
	end
	for _, name in { "GladiatorProps", "SandPatterns" } do
		local group = decor:FindFirstChild(name)
		if not group then
			continue
		end
		for _, p in group:GetDescendants() do
			if p:IsA("BasePart") and Looks.radius(p.Position) <= Rules.outerRadius + p.Size.Magnitude / 2 then
				local alpha, collide = p.Transparency, p.CanCollide
				table.insert(hidden, function()
					if p.Parent then
						p.Transparency = alpha
						p.CanCollide = collide
					end
				end)
				p.Transparency = 1
				p.CanCollide = false
			end
		end
	end
end

function Looks.build(folder: Folder, m: any, y: number)
	local theme: any = (themes :: any)[m.theme]
	local count = 0
	local edible: { Part } = {}
	local walls: { Part } = {}
	local function part(
		name: string,
		size: Vector3,
		pos: Vector3,
		mat: Enum.Material,
		color: Color3,
		solid: boolean,
		parent: Part?
	): Part
		count += 1
		if count % 20 == 0 then
			task.wait()
		end
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Position = pos
		p.Anchored = true
		p.CanCollide = solid
		p.CanTouch = false
		p.Material = mat
		p.Color = color
		p.Parent = parent or folder
		if not parent and name ~= "Floor" and name ~= "Gate" and name ~= "Exit" and name ~= "Beam" then
			table.insert(edible, p)
		end
		return p
	end
	local function center(id: number): Vector3
		local x, z = Maze.center(m, id)
		return V(x, y, z)
	end
	local diameter = Rules.outerRadius * 2
	local floor = part("Floor", V(3, diameter, diameter), V(0, y - 1.5, 0), theme[3], theme[4], true)
	floor.Shape = Enum.PartType.Cylinder
	floor.Orientation = V(0, 0, 90)
	for i, b in m.walls do
		local base = V(b.x, y, b.z)
		local wall = part("Wall", V(b.sizeX, 24, b.sizeZ), base + V(0, 12, 0), theme[1], theme[2], true)
		wall.CFrame = CFrame.new(wall.Position) * CFrame.Angles(0, b.yaw, 0)
		table.insert(walls, wall)
		if b.outer then
			wall.Transparency = 1
			wall.CastShadow = false
			continue
		end
		if b.sizeX > b.sizeZ then
			local trim =
				part("Trim", V(b.sizeX + 0.4, 0.8, b.sizeZ + 0.4), base + V(0, 23, 0), M.Metal, theme[5], false)
			trim.CFrame = wall.CFrame + V(0, 11, 0)
		end
		if i % 8 == 0 then
			local kind = theme[6]
			if kind == "Column" then
				part(kind, V(4, 23, 4), base + V(0, 11.5, 0), theme[1], theme[5], false)
			elseif kind == "Vine" then
				part(kind, V(3.5, 14, 3.5), base + V(0, 17, 0), M.Grass, theme[5], false)
			else
				local torch = part(kind, V(4, 2, 4), base + V(0, 9, 0), M.Neon, theme[5], false)
				local light = Instance.new("PointLight")
				light.Color = theme[5]
				light.Range = 13
				light.Parent = torch
			end
		end
	end
	local exit = center(m.exit)
	local pad = part("Exit", V(0.1, Rules.exitRadius * 2, Rules.exitRadius * 2), exit, M.Neon, theme[5], false)
	pad.Shape = Enum.PartType.Cylinder
	pad.Orientation = V(0, 0, 90)
	pad.Transparency = 0.65
	for i, diam in { 5, 11, 18 } do
		local beam = part("Beam", V(120, diam, diam), exit + V(0, 60, 0), M.Neon, theme[5], false)
		beam.Shape = Enum.PartType.Cylinder
		beam.Orientation = V(0, 0, 90)
		beam.Transparency = 0.65 + i * 0.08
		beam.CanQuery = false
		beam.CastShadow = false
	end
	local gates = {}
	for _, edge in m.gates do
		local x, z = Maze.opening(m, edge.a, edge.b)
		local angle = math.atan2(z, x)
		local radial = m.ringOf[edge.a] == m.ringOf[edge.b]
		local ring = m.rings[m.ringOf[math.max(edge.a, edge.b)]]
		local pieces = if radial then 1 else math.ceil(ring.step / math.rad(8))
		local half = ring.step / (2 * pieces)
		local offset = ring.inner * math.cos(half)
		local size = if radial
			then V(m.width, Maze.height, Maze.thickness)
			else V(Maze.thickness, Maze.height, 2 * (offset + Maze.thickness / 2) * math.tan(half) + 0.02)
		local parts: { Part } = {}
		for k = 1, pieces do
			local a = angle + (2 * k - 1 - pieces) * half
			local pos = V(math.cos(a), 0, math.sin(a)) * (if radial then ring.mid else offset)
				+ V(0, y + Maze.height / 2, 0)
			local gate = part("Gate", size, pos, M.Metal, theme[5], false)
			gate.CFrame = CFrame.new(pos) * CFrame.Angles(0, -a, 0)
			gate.Transparency = 1
			gate.CanQuery = false
			table.insert(parts, gate)
		end
		table.insert(gates, { parts = parts, a = edge.a, b = edge.b, phase = edge.phase, closed = false })
	end
	local urns: { [number]: Part } = {}
	for _, id in m.urns do
		local pos = center(id)
		local pot = part("Urn", V(3, 3.6, 3), pos + V(0, 1.9, 0), M.SmoothPlastic, theme[5], false)
		pot.Shape = Enum.PartType.Block
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = pot
		local gold = rgb(255, 210, 105)
		local function ring(name: string, height: number, diameter: number, level: number)
			local cylinder = part(name, V(height, diameter, diameter), pos + V(0, level, 0), M.Metal, gold, false, pot)
			cylinder.Shape = Enum.PartType.Cylinder
			cylinder.Orientation = V(0, 0, 90)
		end
		ring("Neck", 1.1, 1.25, 3.8)
		ring("Lip", 0.3, 1.85, 4.35)
		for _, side in { -1, 1 } do
			local a = pos + V(side * 0.55, 4, 0)
			for _, b in { pos + V(side * 1.8, 3.7, 0), pos + V(side * 1.15, 2.75, 0) } do
				local handle =
					part("Handle", V(0.3, 0.3, (b - a).Magnitude + 0.15), (a + b) / 2, M.Metal, gold, false, pot)
				handle.CFrame = CFrame.lookAt(handle.Position, b)
				a = b
			end
		end
		local glow = Instance.new("PointLight")
		glow.Color = gold
		glow.Range = 8
		glow.Brightness = 0.7
		glow.Parent = pot
		urns[id] = pot
	end
	local shrinking: { [Part]: Part } = {}
	local function eat(front: number)
		for i = #edible, 1, -1 do
			local p = edible[i]
			if not p.Parent then
				table.remove(edible, i)
				continue
			end
			local radius = Looks.radius(p.Position)
			local radial = (p.Name == "Wall" or p.Name == "Trim") and p.Size.X > p.Size.Z
			if radial then
				local inner = radius - p.Size.X / 2
				if front <= inner then
					p.Transparency = 1
					p.CastShadow = false
					if shrinking[p] then
						shrinking[p]:Destroy()
					end
					table.remove(edible, i)
				elseif front < radius + p.Size.X / 2 then
					local visual = shrinking[p]
					if not visual then
						visual = p:Clone()
						visual.CanCollide = false
						visual.CanQuery = false
						visual.Parent = p
						shrinking[p] = visual
						p.Transparency = 1
						p.CastShadow = false
					end
					visual.Size = V(front - inner, p.Size.Y, p.Size.Z)
					visual.CFrame = p.CFrame * CFrame.new((visual.Size.X - p.Size.X) / 2, 0, 0)
				end
			elseif radius > front then
				if p.CanCollide then
					p.Transparency = 1
					p.CastShadow = false
				else
					p:Destroy()
				end
				table.remove(edible, i)
			end
		end
	end
	return center, gates, urns, eat, walls
end

function Looks.tar(folder: Folder, pos: Vector3): Part
	local p = Instance.new("Part")
	p.Name = "Tar"
	p.Shape = Enum.PartType.Cylinder
	p.Size = V(0.15, 10, 10)
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	p.Color = rgb(32, 20, 41)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Parent = folder
	return p
end
return Looks
