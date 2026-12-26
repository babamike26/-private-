--!strict
return function(t: any)
	local env = t.sandbox()
	local Maze = env.require("src/minigames/MazeRace/Maze")
	local Flow = env.require("src/shared/MazeFlow")
	t.test("200 seeds fill from the first completed neighbour and match the catch line", function()
		local total, ties = 0, 0
		for seed = 1, 200 do
			local m = Maze.generate(seed)
			local layout = Flow.layout(#m.rings)
			assert(#m.cells == #m.graph)
			local exit = math.min(m.cells[m.exits[1]][2], m.cells[m.exits[2]][2])
			t.expect(exit / m.speed).toBeNear(1.9 * m.shortest / 16)
			for id, adj in m.graph do
				local cell = m.cells[id]
				local side, start, finish = cell[1], cell[2], cell[3]
				local earliest = math.huge
				for _, b in adj do
					earliest = math.min(earliest, m.cells[b][3])
				end
				if table.find(m.starts, id) then
					assert(start == 0 and side == Flow.outer and cell[4] == 0)
					local x, z = Maze.center(m, id)
					assert(Flow.inside(layout, m.cells, x * 1.08, z * 1.08, 0))
				else
					assert(start == earliest and table.find(adj, cell[4]) and m.cells[cell[4]][3] == start)
					local arrivals = 0
					for _, b in adj do
						if m.cells[b][3] == start then
							arrivals += 1
						end
					end
					if arrivals > 1 then
						ties += 1
					end
				end
				local r = m.rings[m.ringOf[id]]
				local length = if id == 1 then 56 elseif side <= 2 then m.width else r.mid * r.step
				t.expect(finish - start).toBeNear(length)
				for _, u in { 0.15, 0.5, 0.85 } do
					for _, v in { 0.2, 0.8 } do
						local x, z, f
						if id == 1 then
							local a = (u - 0.5) * 56
							local b = (v - 0.5) * 28
							x, z = a * math.cos(side) - b * math.sin(side), a * math.sin(side) + b * math.cos(side)
							f = 1 - u
						else
							local radius = r.inner + u * m.width
							local angle = (id - r.first + v) * r.step
							x, z = radius * math.cos(angle), radius * math.sin(angle)
							f = ({ 1 - u, u, v, 1 - v })[side]
						end
						local d = start + f * length
						assert(Flow.cell(layout, x, z) == id)
						assert(not Flow.inside(layout, m.cells, x, z, d - 0.01))
						assert(Flow.inside(layout, m.cells, x, z, d + 0.01))
						t.expect(Flow.gap(layout, m.cells, x, z, d - 1)).toBeNear(1)
						t.expect(Flow.fill(cell, d)).toBeNear(f)
					end
				end
				total += 1
			end
		end
		print("200 flow seeds, cells", total, "simultaneous arrivals", ties)
		assert(ties > 0)
	end)
end
