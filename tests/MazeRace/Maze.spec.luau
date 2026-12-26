--!strict
return function(t: any)
	local Maze = t.sandbox().require("src/minigames/MazeRace/Maze")
	local Flow = t.sandbox().require("src/shared/MazeRace/Flow")
	local function same(a: any, b: any)
		if type(a) ~= "table" then
			assert(a == b)
			return
		end
		for k, v in a do
			same(v, b[k])
		end
		for k in b do
			assert(a[k] ~= nil)
		end
	end

	local function cost(m: any, a: number, b: number)
		if a == 1 or b == 1 then
			return 28 + m.width / 2
		end
		local r = m.rings[m.ringOf[a]]
		local s = m.rings[m.ringOf[b]]
		if r == s then
			return 2 * math.pi * r.mid / r.count
		end
		if r.count == s.count then
			return m.width
		end
		local inner = if r.mid < s.mid then r else s
		return m.width + math.pi * inner.mid / (2 * inner.count)
	end

	local function verify(m: any)
		local closed = {}
		local used, route = {}, {}
		local shortest = math.huge
		assert(#m.rings >= 8 and #m.rings <= 10 and m.width * #m.rings == 180)
		assert(#m.graph[1] >= 1 and #m.graph[1] <= 3 and #m.rooms <= 4)
		local count = 8
		for _, r in m.rings do
			if r.inner * 2 * math.pi / count > 32 then
				count *= 2
			end
			assert(r.count == count)
		end
		assert(Maze.cell(m, 209, 0) == nil and Maze.cell(m, 0, 0) == 1)
		for id, adj in m.graph do
			closed[id] = table.clone(adj)
			local x, z = Maze.center(m, id)
			assert(x * x + z * z <= 208 ^ 2 and Maze.cell(m, x, z) == id)
			for _, b in adj do
				assert(table.find(m.graph[b], id))
				assert(m.distance[id] <= m.distance[b] + cost(m, id, b) + 1e-7)
			end
			if not table.find(m.exits, id) then
				local b = m.towards[id]
				assert(table.find(adj, b) and math.abs(m.distance[id] - m.distance[b] - cost(m, id, b)) < 1e-7)
			end
		end
		local phases = {}
		assert(#m.gates >= 2 and #m.gates <= 5)
		for _, g in m.gates do
			assert(g.phase >= 0 and g.phase < 6 and not phases[g.phase])
			phases[g.phase] = true
			table.remove(closed[g.a], assert(table.find(closed[g.a], g.b)))
			table.remove(closed[g.b], assert(table.find(closed[g.b], g.a)))
		end
		for id = 1, #closed do
			if table.find(m.exits, id) then
				assert(m.distance[id] == 0)
			else
				assert(table.find(closed[id], m.towards[id]))
			end
		end
		local outer = m.rings[#m.rings]
		assert(#m.starts == 4 and #m.exits == 2)
		for _, ids in { m.starts, m.exits } do
			local n = 0
			for i, id in ids do
				assert(id >= outer.first and not used[id])
				used[id] = true
				if i > 1 then
					assert((id - ids[i - 1]) % outer.count == 1 and table.find(closed[id], ids[i - 1]))
				end
				for _, b in closed[id] do
					if not table.find(ids, b) then
						n += 1
					end
				end
			end
			assert(n >= #ids / 2 and n <= #ids / 2 + 1)
		end
		local angle = (m.starts[3] - outer.first) * outer.step
		for _, a in { 0, math.pi, 1.5 * math.pi } do
			assert(math.acos(math.cos(angle - a)) >= math.rad(20))
		end
		assert(math.acos(-math.cos(angle - (m.exits[2] - outer.first) * outer.step)) <= math.rad(30))
		for _, start in m.starts do
			shortest = math.min(shortest, m.distance[start])
		end
		assert(shortest >= 550 and shortest <= 950 and shortest == m.shortest and shortest == m.distance[m.start])
		local id = m.start
		while m.distance[id] > 0 do
			route[id] = true
			local b = m.towards[id]
			local x, z = Maze.center(m, id)
			local ox, oz = Maze.opening(m, id, b)
			local elapsed = (shortest - m.distance[id]) * 1.25 / 16
			local d = math.max(0, elapsed - 10) * m.speed
			assert(not Flow.inside(m, m.cells, x, z, d))
			local crossing = elapsed + math.sqrt((ox - x) ^ 2 + (oz - z) ^ 2) * 1.25 / 16
			assert(not Flow.inside(m, m.cells, ox, oz, math.max(0, crossing - 10) * m.speed))
			id = b
		end
		local off = 0
		for _, id in m.urns do
			assert(id ~= 1 and not used[id])
			used[id] = true
			if not route[id] then
				off += 1
			end
		end
		assert(#m.urns == math.round((#m.graph - 1) / 7) and off == math.round(#m.urns * 0.7))
		return shortest, shortest
	end

	local function wallTest(boxes: any)
		local bins: any = {}
		for _, b in boxes do
			local c, s = math.cos(b.yaw), math.sin(b.yaw)
			local dx = (math.abs(c) * b.sizeX + math.abs(s) * b.sizeZ) / 2
			local dz = (math.abs(s) * b.sizeX + math.abs(c) * b.sizeZ) / 2
			local box = { x = b.x, z = b.z, c = c, s = s, w = b.sizeX / 2, h = b.sizeZ / 2 }
			for i = math.floor((b.x - dx) / 12), math.floor((b.x + dx) / 12) do
				for j = math.floor((b.z - dz) / 12), math.floor((b.z + dz) / 12) do
					local key = i * 100 + j
					bins[key] = bins[key] or {}
					table.insert(bins[key], box)
				end
			end
		end
		return function(radius: number, angle: number)
			local x, z = radius * math.cos(angle), radius * math.sin(angle)
			local bin = bins[math.floor(x / 12) * 100 + math.floor(z / 12)]
			if bin then
				for _, b in bin do
					local u, v = x - b.x, z - b.z
					if math.abs(u * b.c - v * b.s) <= b.w and math.abs(u * b.s + v * b.c) <= b.h then
						return true
					end
				end
			end
			return false
		end
	end

	t.test("300 seeds match rotated boxes to every boundary, door and outer arc", function()
		local pairs, doors = 0, 0
		for seed = 1, 300 do
			local m = Maze.generate(seed)
			local blocked = wallTest(m.walls)
			for i, r in m.rings do
				local prev = m.rings[i - 1]
				for k = 0, r.count - 1 do
					local id = r.first + k
					local parent = if prev then prev.first + math.floor(k * prev.count / r.count) else 1
					local side = r.first + (k + r.count - 1) % r.count
					local arc = not table.find(m.graph[id], parent)
					local radial = not table.find(m.graph[id], side)
					if parent == 1 and not arc then
						doors += 1
					end
					pairs += 2
					local angle = (k + 0.5) * r.step
					local n = math.ceil(r.inner * r.step / 2)
					for d = -(if arc then n else 5), (if arc then n else 5) do
						local offset = if arc then d * r.step / (2 * n) else d / r.inner
						assert(blocked(r.inner, angle + offset) == arc, `arc {seed} {id} {d}`)
					end
					local half = if radial then math.ceil(m.width / 2) else 5
					for d = -half, half do
						local offset = if radial then d * m.width / (2 * half) else d
						assert(blocked(r.mid + offset, k * r.step) == radial, `side {seed} {id} {d}`)
					end
				end
			end
			for k = 1, 1310 do
				assert(blocked(208, k * 2 * math.pi / 1310))
			end
		end
		print(`300 seeds, {pairs} boundaries, {doors} open centre doors, 1310 perimeter samples per seed`)
	end)

	t.test("500 deterministic fair seeds, 200 distinct layouts", function()
		local start = os.clock()
		local layouts, algorithms, themes, sizes = {}, {}, {}, {}
		local low, high, maxWalls = math.huge, 0, 0
		for seed = 1, 500 do
			local m = Maze.generate(seed)
			assert(m.seed == seed)
			if seed == 1 then
				print("First accepted seed", m.seed)
			end
			local lo, hi = verify(m)
			same(m, Maze.generate(seed))
			low = math.min(low, lo)
			high = math.max(high, hi)
			maxWalls = math.max(maxWalls, #m.walls)
			if seed <= 200 then
				local parts = {}
				for _, wall in m.walls do
					table.insert(parts, table.concat({ wall.x, wall.z, wall.sizeX, wall.sizeZ, wall.yaw }, ","))
				end
				local key = table.concat(parts, "|")
				assert(not layouts[key], `duplicate {seed} and {layouts[key]}`)
				layouts[key] = seed
				algorithms[m.algorithm] = true
				themes[m.theme] = true
				sizes[`{#m.rings}`] = true
			end
		end
		local elapsed = os.clock() - start
		print(
			`500 seeds generated twice and verified in {elapsed}s, route studs {low}-{high}, max merged walls {maxWalls}`
		)
		for i, set in { algorithms, themes, sizes } do
			local names = {}
			for name in set do
				table.insert(names, name)
			end
			table.sort(names)
			print(#names, table.concat(names, ", "))
			assert(#names == ({ 4, 5, 3 })[i])
		end
		assert(elapsed < 20)
	end)

	t.test("cell tracking refuses a wall shortcut and accepts a lasso", function()
		local graph = { { 2 }, { 1, 3 }, { 2, 4 }, { 3, 5 }, { 4, 6 }, { 5 } }
		assert(Maze.validMove(graph, 1, 4, false))
		assert(not Maze.validMove(graph, 1, 6, false))
		assert(Maze.validMove(graph, 1, 6, true))
		assert(not Maze.validMove(graph, 1, 7, true))
	end)
end
