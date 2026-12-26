--!strict
return function(t: any)
	local env = t.sandbox()
	local Maze = env.require("src/minigames/MazeRace/Maze")
	local Looks = env.require("src/minigames/MazeRace/Looks")
	local rb = require("@lune/roblox")
	local v = rb.Vector3.new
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
	t.test("rotated walls, gate openings, floor, beam and radial eating", function()
		local arc, radial = 0, 0
		for seed = 1, 3 do
			local m = Maze.generate(seed)
			local folder = rb.Instance.new("Folder")
			local _, gates, urns, eat, walls = Looks.build(folder, m, 7)
			local count = 0
			local beams = 0
			for _, p in folder:GetDescendants() do
				if p:IsA("Part") then
					count += 1
				end
				if p.Name == "Beam" then
					beams += 1
					t.expect(Looks.radius(p.Position)).toBe(0)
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
					assert(p.CanCollide and p.Transparency == 1)
				end
			end
			for _, g in gates do
				local x, z = Maze.opening(m, g.a, g.b)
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
			eat(140)
			for id, p in urns do
				local x, z = Maze.center(m, id)
				t.expect(p.Parent ~= nil).toBe(math.sqrt(x * x + z * z) <= 140)
			end
			eat(28)
			print("seed", seed, "parts", count, "walls", #walls, "gates", #gates, "beams", beams)
			folder:Destroy()
		end
		print("gate openings on arcs", arc, "on radii", radial)
		assert(arc > 0 and radial > 0)
	end)
end
