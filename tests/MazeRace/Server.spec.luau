--!strict
return function(t: any)
	local env = t.sandbox()
	local Maze = env.require("src/minigames/MazeRace/Maze")
	local Rules = env.require("src/minigames/MazeRace/Rules")
	local Looks = env.require("src/minigames/MazeRace/Looks")
	local rb = require("@lune/roblox")
	local v = rb.Vector3.new
	local function walk(m: any, start: number): number
		local x, z = Maze.center(m, start)
		local destination = start
		local crossing = false
		local gx, gz = x, z
		local routeTime = m.distance[start] / Rules.walkSpeed
		local ticks = 0
		while true do
			local cell = assert(Maze.cell(m, x, z))
			if table.find(m.exits, cell) then
				return ticks * 0.4 / routeTime
			end
			local distance = math.sqrt((gx - x) ^ 2 + (gz - z) ^ 2)
			if Rules.reached(distance, crossing, cell, destination) then
				if crossing then
					gx, gz = Maze.center(m, destination)
				else
					destination = m.towards[cell]
					gx, gz = Maze.opening(m, cell, destination)
				end
				crossing = not crossing
			end
			local dx, dz = gx - x, gz - z
			local scale = Rules.walkSpeed * 0.4 / math.sqrt(dx ^ 2 + dz ^ 2)
			x, z = x + dx * scale, z + dz * scale
			ticks += 1
			assert(ticks * 0.4 < 1.4 * routeTime, `start {start} exceeded route budget`)
		end
	end

	t.test("all starts reach the exit at 0.4 second steering intervals", function()
		local total, worst = 0, 0
		assert(Rules.walkSpeed == 16)
		for seed = 1, 50 do
			local m = Maze.generate(seed)
			for _, start in m.starts do
				local ratio = walk(m, start)
				worst = math.max(worst, ratio)
				total += 1
			end
		end
		print("50 seeds, walkers", total, "maximum time ratio", worst)
	end)

	t.test("each urn has two two-part handles within the maze part budget", function()
		for seed = 1, 50 do
			local folder = rb.Instance.new("Folder")
			local m = Maze.generate(seed)
			local _, _, urns = Looks.build(folder, m, 7)
			local count = 0
			for _, p in folder:GetDescendants() do
				if p:IsA("BasePart") then
					count += 1
				end
			end
			assert(count < 1000)
			for _, id in m.urns do
				local handles = 0
				for _, child in urns[id]:GetChildren() do
					if child:IsA("Part") and child.Name == "Handle" then
						handles += 1
					end
				end
				assert(handles == 4)
			end
			print("seed", seed, "starts", #m.starts, "parts", count, "urns", #m.urns)
			folder:Destroy()
		end
	end)

	t.test("starts spread over fair cells and face the centre", function()
		for seed = 1, 10 do
			local m = Maze.generate(seed)
			for i = 1, 20 do
				local cf = Looks.start(m, i, 20, 6)
				local pos = cf.Position
				assert(table.find(m.starts, Maze.cell(m, pos.X, pos.Z)))
				t.expect(cf.LookVector:Dot((v(0, 6, 0) - pos).Unit)).toBeNear(1, 0.00001)
			end
		end
		print("200 inward starts across 10 seeds")
	end)
	t.test("rotated walls, gate openings, floor, exit beam and transparent start boundary", function()
		local arc, radial = 0, 0
		for seed = 1, 3 do
			local m = Maze.generate(seed)
			local folder = rb.Instance.new("Folder")
			local _, gates, _, walls = Looks.build(folder, m, 7)
			local count = 0
			local beams = 0
			for _, p in folder:GetDescendants() do
				if p:IsA("Part") then
					count += 1
				end
				if p.Name == "Beam" then
					beams += 1
					t.expect(Looks.radius(p.Position)).toBeNear(m.rings[#m.rings].mid, 0.0001)
				elseif p.Name == "Floor" then
					t.expect(p.Position.Y + p.Size.X / 2).toBe(7)
					t.expect(p.Size.Z).toBe(416)
				end
			end
			t.expect(beams).toBe(3)
			for i, p in walls do
				local b = m.walls[i]
				assert(Looks.overlaps(p.Position, p, 2))
				assert(not Looks.overlaps(p.Position + p.CFrame.RightVector * (b.sizeX / 2 + 2.1), p, 2))
				t.expect(p.CFrame.RightVector.Z).toBeNear(-math.sin(b.yaw), 0.00001)
				if b.outer then
					assert(p.CanCollide)
					local id = Maze.cell(m, b.x, b.z)
					if table.find(m.starts, id) then
						assert(p.Transparency == 1)
					end
					if table.find(m.exits, id) then
						assert(p.Transparency == 0)
					end
				end
			end
			for _, g in gates do
				local x, z = Maze.opening(m, g.a, g.b)
				t.expect(g.openAt).toBe(math.min(m.cells[g.a][3], m.cells[g.b][3]))
				local point = v(x, 7, z)
				local blocked = false
				for _, p in g.parts do
					if Looks.overlaps(point, p, 0) then
						blocked = true
					end
				end
				assert(blocked)
				for _, p in walls do
					assert(not Looks.overlaps(point, p, 2))
				end
				if m.ringOf[g.a] == m.ringOf[g.b] then
					radial += 1
				else
					arc += 1
				end
			end
			print("seed", seed, "parts", count, "walls", #walls, "gates", #gates, "beams", beams)
			folder:Destroy()
		end
		print("gate openings on arcs", arc, "on radii", radial)
		assert(arc > 0 and radial > 0)
	end)
end
