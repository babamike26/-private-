--!strict
local Maze = require(script.Parent.Maze)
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

function Looks.hide(hidden: { () -> () }, w: number, h: number)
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
			if
				p:IsA("BasePart")
				and math.abs(p.Position.X) <= w * 10 + p.Size.X / 2
				and math.abs(p.Position.Z) <= h * 10 + p.Size.Z / 2
			then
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
		if not parent and name ~= "Floor" and name ~= "Gate" then
			table.insert(edible, p)
		end
		return p
	end
	local function center(id: number): Vector3
		local x, z = Maze.center(m.cols, m.rows, id)
		return V(x, y, z)
	end
	part("Floor", V(m.cols * 20, 3, m.rows * 20), V(0, y - 1.5, 0), theme[3], theme[4], true)
	for i, b in m.walls do
		local base = V(b.x, y, b.z)
		local wall = part("Wall", V(b.sizeX, 24, b.sizeZ), base + V(0, 12, 0), theme[1], theme[2], true)
		if b.z == m.startZ - 10 then
			wall.Transparency = 1
			wall.CastShadow = false
			continue
		end
		part("Trim", V(b.sizeX + 0.4, 0.8, b.sizeZ + 0.4), base + V(0, 23, 0), M.Metal, theme[5], false)
		if i % 2 == 0 then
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
	for _, side in { -9, 9 } do
		part("Exit", V(2, 22, 2), exit + V(side, 11, 9), M.Neon, theme[5], false)
	end
	part("Exit", V(20, 2, 2), exit + V(0, 22, 9), M.Neon, theme[5], false)
	local gates = {}
	for _, edge in m.gates do
		local base = (center(edge.a) + center(edge.b)) / 2 + V(0, 12, 0)
		local size = if edge.b - edge.a == 1 then V(3, 24, 20) else V(20, 24, 3)
		local open = base - V(0, size.Y + 0.5, 0)
		local visual = part("Gate", size, open, M.Metal, theme[5], false)
		visual.CanQuery = false
		local collider = visual:Clone()
		collider.Position = base
		collider.Transparency = 1
		collider.CastShadow = false
		collider.Parent = folder
		table.insert(
			gates,
			{ part = collider, visual = visual, open = open, base = base, a = edge.a, b = edge.b, phase = edge.phase }
		)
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
			for _, b in { pos + V(side * 1.85, 3.8, 0), pos + V(side * 1.85, 3.15, 0), pos + V(side * 1.15, 2.75, 0) } do
				local handle =
					part("Handle", V(0.24, 0.24, (b - a).Magnitude + 0.15), (a + b) / 2, M.Metal, gold, false, pot)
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
			local far = p.Position.Z + p.Size.Z / 2
			if not p.Parent or far <= front then
				shrinking[p] = nil
				p:Destroy()
				table.remove(edible, i)
			elseif p.Name == "Wall" or p.Name == "Trim" then
				if front > far - p.Size.Z then
					if shrinking[p] then
						p = shrinking[p]
					elseif p.CanCollide then
						if p.Transparency == 1 then
							continue
						end
						local visual = p:Clone()
						visual.CanCollide = false
						visual.CanQuery = false
						visual.Parent = p
						p.Transparency = 1
						p.CastShadow = false
						shrinking[p] = visual
						p = visual
					end
					p.Size = V(p.Size.X, p.Size.Y, far - front)
					p.Position = V(p.Position.X, p.Position.Y, (far + front) / 2)
				end
			end
		end
	end
	return center, gates, urns, eat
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
