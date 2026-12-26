--!strict
return function(t: any)
	local env = t.sandbox()
	local Maze = env.require("src/minigames/MazeRace/Maze")
	local Flow = env.require("src/shared/MazeFlow")
	local Pose = env.require("src/client/MazeSludge")
	local V = require("@lune/roblox").Vector3.new
	t.test("mock full sludge stays within walls and pool limits across 200 seeds", function()
		local counts = {}
		local total, peak = 0, 0
		for seed = 1, 200 do
			local m = Maze.generate(seed)
			local layout = Flow.layout(#m.rings)
			local boxes = Pose.boxes(layout, m.cells)
			local events = {}
			for _, cell in m.cells do
				table.insert(events, cell[2])
				table.insert(events, -cell[3])
			end
			table.sort(events, function(a, b)
				return math.abs(a) < math.abs(b) or (math.abs(a) == math.abs(b) and a < b)
			end)
			local active, high = 0, 0
			for _, event in events do
				active += if event < 0 then -1 else 1
				high = math.max(high, active)
			end
			peak = math.max(peak, high)
			local all = #boxes + Pose.faces * (Pose.full + Pose.features) + math.max(0, high - Pose.faces) * Pose.simple
			assert(#boxes <= 700 and all <= Pose.cap and Pose.cap == 1300)
			if not counts[#m.rings] then
				counts[#m.rings] = true
				print("rings", #m.rings, "full boxes", #boxes, "allocated", Pose.cap)
			end
			for _, b in boxes do
				local mock = {}
				mock.CFrame, mock.Size = Pose.box(layout, m.cells[b.id], b, 1e5, 0)
				local size = mock.Size
				assert(size.Y >= 16.799 and size.Y <= 18.801)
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
							assert(p.Magnitude <= (if b.waiting then 232 else r.inner + m.width) + 1.501)
							assert(math.sin(angle - r.step / 2) * p.Magnitude <= 1.501)
							assert(r.step / b.count <= math.rad(8))
						end
					end
				end
				total += 1
			end
		end
		assert(counts[8] and counts[9] and counts[10])
		print("200 seeds, full body poses", total, "peak fronts", peak)
	end)
	t.test("box corners trail the line by 13 and waves start past 18", function()
		local m = Maze.generate(1)
		local layout = Flow.layout(#m.rings)
		local checks = 0
		for _, b in Pose.boxes(layout, m.cells) do
			local c = m.cells[b.id]
			for _, x in { 0, 0.5, 4, 13, 15, 18, 22, 30, 45, 65 } do
				local d = c[2] + x
				local cf, size = Pose.box(layout, c, b, d, 0)
				if not b.waiting and x <= 13 then
					assert(not cf)
				end
				if cf then
					for _, u in { -0.5, 0.5 } do
						for _, v in { -0.5, 0.5 } do
							local q = cf * V(size.X * u, -size.Y / 2, size.Z * v)
							local back
							if b.waiting then
								back = d + q.Magnitude - 208
							elseif b.id == 1 then
								back = x - 28 + q:Dot(V(math.cos(c[1]), 0, math.sin(c[1])))
							else
								local r = layout.rings[layout.ringOf[b.id]]
								if c[1] == Flow.outer then
									back = x - r.inner - layout.width + q.Magnitude
								elseif c[1] == Flow.inner then
									back = x + r.inner - q.Magnitude
								else
									local a = (math.atan2(q.Z, q.X) - (b.id - r.first) * r.step + math.pi)
											% (2 * math.pi)
										- math.pi
									back = x - r.mid * (if c[1] == Flow.low then a else r.step - a)
								end
							end
							assert(back >= 12.999, `box {b.id} back {back}`)
							checks += 1
						end
					end
					if x <= 18 then
						local _, later = Pose.box(layout, c, b, d, 1)
						assert(size.Y == later.Y)
					end
				end
			end
		end
		print("box corners", checks)
	end)
	t.test("full and distant fronts follow their own cell and stay behind the line", function()
		local checks = 0
		for seed = 1, 3 do
			local m = Maze.generate(seed)
			local layout = Flow.layout(#m.rings)
			for id, c in m.cells do
				for _, f in { 0, 0.08, 0.5, 0.95 } do
					local d = c[2] + (c[3] - c[2]) * f
					local line = Pose.front(layout, id, c, d - c[2])
					if d == 0 then
						assert(math.abs(line.Position.Magnitude - 208) < 0.001)
					end
					for _, time in { 0, 0.35, 1.2 } do
						local blobs, features = 0, 0
						local full = time ~= 0.35
						Pose.draw(layout, m.cells, id, d, time, full, nil, function(n, cf, size)
							if n == 0 then
								blobs += 1
							else
								features += 1
							end
							if n == 5 then
								assert(cf.Position.Y == 7)
							end
							if n == 7 or n == 12 then
								assert(cf.Position.Y == 14)
							end
							do
								if n == 5 or n == 7 then
									local expected = Pose.front(layout, id, c, d - c[2] - (if n == 5 then 4.2 else 7.6))
									assert(math.abs((cf.Position - expected.Position):Dot(expected.LookVector)) < 0.001)
								end
							end
							do
								local normal = cf:VectorToObjectSpace(line.LookVector)
								local v = V(normal.X * size.X, normal.Y * size.Y, normal.Z * size.Z)
								local reach = if n > 0 and n <= 4
									then math.abs(v.X) + math.abs(v.Y) + math.abs(v.Z)
									else v.Magnitude
								assert((cf.Position - line.Position):Dot(line.LookVector) + reach / 2 < 0.001)
								checks += 1
							end
						end)
						assert(blobs == (if full then 28 else 8) and features == (if full then 16 else 0))
					end
				end
			end
		end
		print("piece bounds", checks)
	end)
	t.test("bend features share a facing and source boxes stay below each exit slope", function()
		local m = Maze.generate(1)
		local layout = Flow.layout(#m.rings)
		local faces, limits, hidden = 0, 0, 0
		local boxes = Pose.boxes(layout, m.cells)
		for id, c in m.cells do
			if c[4] == 0 then
				continue
			end
			local entry = Pose.front(layout, id, c, 0)
			for p = 0, 18 do
				local d = c[2] + p
				if d < c[3] then
					local facing = Pose.front(layout, id, c, p - 4.2).LookVector
					Pose.draw(layout, m.cells, id, d, 0, true, nil, function(n, cf)
						if n == 5 or n == 7 or n == 9 or n == 12 or n == 14 then
							assert(cf.LookVector:Dot(facing) > 0.99999)
							faces += 1
						end
					end)
				end
				for _, b in boxes do
					if b.id ~= c[4] then
						continue
					end
					local cf, size = Pose.box(layout, m.cells[b.id], b, d, 1)
					if not cf then
						hidden += 1
						continue
					end
					local q = math.huge
					for _, x in { -0.5, 0.5 } do
						for _, z in { -0.5, 0.5 } do
							q = math.min(q, (entry.Position - cf * V(size.X * x, 0, size.Z * z)):Dot(entry.LookVector))
						end
					end
					assert(size.Y >= 0.5 and size.Y <= Pose.height(p + math.max(q, 0)) - 1.199)
					limits += 1
				end
			end
		end
		assert(faces > 0 and limits > 0 and hidden > 0)
		print("progress 0..18 facing checks", faces, "box limits", limits, "hidden or unfilled", hidden)
	end)
	t.test("dead end tails meet the advancing body and respect the end wall", function()
		local m = Maze.generate(1)
		local layout = Flow.layout(#m.rings)
		local checks, worst, gap = 0, -math.huge, 0
		for id, c in m.cells do
			if id == 1 or #m.graph[id] ~= 1 then
				continue
			end
			local line = Pose.front(layout, id, c, c[3] - c[2])
			for p = 0, 17 do
				for _, time in { 0, 0.35, 1.2 } do
					local spans = {}
					Pose.draw(layout, m.cells, id, c[3] + p, time, true, nil, function(n, cf, size)
						assert(n == 0)
						if math.min(size.X, size.Y, size.Z) < 0.01 then
							return
						end
						local normal = cf:VectorToObjectSpace(line.LookVector)
						local reach = V(normal.X * size.X, normal.Y * size.Y, normal.Z * size.Z).Magnitude / 2
						local back = (line.Position - cf.Position):Dot(line.LookVector)
						worst = math.max(worst, reach - back)
						table.insert(spans, { back - reach, back + reach })
						checks += 1
					end)
					table.sort(spans, function(a, b)
						return a[2] > b[2]
					end)
					local edge = math.max(0, 13 - p)
					for _, span in spans do
						if span[2] >= edge then
							edge = math.min(edge, span[1])
						end
					end
					gap = math.max(gap, edge)
				end
			end
			Pose.draw(layout, m.cells, id, c[3] + 18, 0, true, nil, function()
				error("expired tail")
			end)
		end
		print("dead end 0..17, last 13 studs, pieces", checks, "max wall overrun", worst, "max remaining gap", gap)
		assert(checks > 0 and worst <= 1.5 and gap < 0.01)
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
