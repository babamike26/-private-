--!strict
return function(t: any)
	local env = t.sandbox()
	local Maze = env.require("src/minigames/MazeRace/Maze")
	local Flow = env.require("src/shared/MazeRace/Flow")
	local Pose = env.require("src/client/MazeSludge")
	local V = require("@lune/roblox").Vector3.new
	t.test("mock full sludge stays within walls and pool limits across 200 seeds", function()
		local counts = {}
		local total = 0
		for seed = 1, 200 do
			local m = Maze.generate(seed)
			local layout = Flow.layout(#m.rings)
			local boxes = Pose.boxes(layout, m.cells)
			local all = #boxes + Pose.blobs + Pose.faces * Pose.features
			assert(#boxes <= 700 and all <= 1000)
			if not counts[#m.rings] then
				counts[#m.rings] = true
				print("rings", #m.rings, "full boxes", #boxes, "all parts", all)
			end
			for _, b in boxes do
				local mock = {}
				mock.CFrame, mock.Size = Pose.box(layout, m.cells[b.id], b, 1e5, 0)
				local size = mock.Size
				assert(size.Y >= 19 and size.Y <= 21)
				for _, x in { -1, 1 } do
					for _, z in { -1, 1 } do
						local p = mock.CFrame * V(size.X * x / 2, -size.Y / 2, size.Z * z / 2)
						if b.id == 1 then
							assert(p.Magnitude <= 29.501)
						else
							local r = layout.rings[layout.ringOf[b.id]]
							local mid = (b.id - r.first + 0.5) * r.step
							local angle = math.abs((math.atan2(p.Z, p.X) - mid + math.pi) % (2 * math.pi) - math.pi)
							assert(p.Magnitude >= (if b.waiting then 208 else r.inner) - 1.501)
							assert(p.Magnitude <= (if b.waiting then 218 else r.inner + m.width) + 1.501)
							assert(math.sin(angle - r.step / 2) * p.Magnitude <= 1.501)
							assert(r.step / b.count <= math.rad(8))
						end
					end
				end
				total += 1
			end
		end
		assert(counts[8] and counts[9] and counts[10])
		print("200 seeds, full body poses", total)
	end)
	t.test("rounded lips stay on filled side through turns, wrap and centre", function()
		local checks = 0
		for seed = 1, 6 do
			local m = Maze.generate(seed)
			local layout = Flow.layout(#m.rings)
			for id, c in m.cells do
				for _, f in { 0.08, 0.5, 0.95 } do
					local d = c[2] + (c[3] - c[2]) * f
					local front = Pose.front(layout, id, c, d - c[2])
					local p = front.Position
					assert(math.abs(Flow.gap(layout, m.cells, p.X, p.Z, d)) < 0.001)
					for _, time in { 0, 0.35, 1.2 } do
						local cf, size = Pose.blob(layout, id, c, d, time, 0)
						assert(cf and size)
						for i = -8, 8 do
							local a = i * math.pi / 16
							local q = cf * V(size.X / 2 * math.sin(a), 0, -size.Z / 2 * math.cos(a))
							local gap = Flow.gap(layout, m.cells, q.X, q.Z, d)
							assert(gap <= 0.001, `seed {seed} cell {id} side {c[1]} gap {gap} sample {i}`)
							if i == 0 then
								assert(gap >= -1.001)
							end
							checks += 1
						end
					end
				end
			end
		end
		print("lip samples", checks)
	end)
	t.test("guard stops one stud short even with a clear camera endpoint", function()
		local m = Maze.generate(1)
		local layout = Flow.layout(#m.rings)
		local c = m.cells[1]
		local u = V(math.cos(c[1]), 0, math.sin(c[1]))
		local head = -u * 6
		local camera = u * 6 + V(0, 5, 0)
		local p = Pose.guard(layout, m.cells, c[2] + 28, head, camera)
		assert((p - (head + (camera - head).Unit * 5.5)).Magnitude < 0.001)
		assert(Pose.guard(layout, m.cells, 0, head, camera) == camera)
		local start = m.starts[1]
		local dir = Pose.front(layout, start, m.cells[start], 0).Position.Unit
		assert(math.abs(Pose.guard(layout, m.cells, 0, dir * 206, dir * 219).Magnitude - 207) < 0.001)
	end)
end
