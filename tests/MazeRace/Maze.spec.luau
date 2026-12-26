--!strict
return function(t: any)
	local Maze = t.sandbox().require("src/minigames/MazeRace/Maze")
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

	local function verify(m: any)
		local w, h = m.cols, m.rows
		assert(w >= 6 and w <= 8 and h >= 16 and h <= 18 and m.exit > w * (h - 1) and m.exit <= w * h)
		assert(#m.gates >= 2 and #m.gates <= 5 and #m.rooms <= 4)
		assert(#m.walls + w * h + #m.gates + #m.urns < 600)
		for _, wall in m.walls do
			assert((math.abs(wall.x) + wall.sizeX / 2) ^ 2 + (math.abs(wall.z) + wall.sizeZ / 2) ^ 2 <= 208 ^ 2)
		end
		assert((w * 10) ^ 2 + (m.startZ - 18) ^ 2 <= 208 ^ 2)
		local closed = {}
		for i, adj in m.graph do
			closed[i] = table.clone(adj)
			local x, z = Maze.center(w, h, i)
			assert(Maze.cell(w, h, x, z) == i)
			if i < w then
				assert(table.find(adj, i + 1))
			end
			for _, j in adj do
				local u, v = Maze.center(w, h, j)
				assert(math.abs(x - u) + math.abs(z - v) == 20 and table.find(m.graph[j], i))
				assert(m.distance[i] <= m.distance[j] + 1)
			end
		end
		local phases = {}
		for _, g in m.gates do
			assert(g.phase >= 0 and g.phase < 6 and not phases[g.phase])
			phases[g.phase] = true
			table.remove(closed[g.a], assert(table.find(closed[g.a], g.b)))
			table.remove(closed[g.b], assert(table.find(closed[g.b], g.a)))
		end
		local q = { m.exit }
		local d = { [m.exit] = 0 }
		local head = 1
		while head <= #q do
			local a = q[head]
			head += 1
			for _, b in closed[a] do
				if not d[b] then
					d[b] = d[a] + 1
					table.insert(q, b)
				end
			end
		end
		assert(#q == w * h and #m.route >= 22 and #m.route <= 46)
		for i = 1, w do
			assert(d[i] >= #m.route - 1)
		end
		assert(m.route[1] <= w and m.route[#m.route] == m.exit)
		local seen = {}
		for i, id in m.route do
			seen[id] = true
			assert(d[id] == #m.route - i)
			if i > 1 then
				assert(table.find(closed[m.route[i - 1]], id))
			end
			local _, z = Maze.center(w, h, id)
			assert(z >= m.startZ - 10 + math.max(0, (i - 1) * 1.25 * 20 / 16 - 10) * m.speed)
		end
		local used = {}
		local off = 0
		assert(#m.urns == math.round(w * h / 7))
		for _, id in m.urns do
			assert(id > w and id <= w * (h - 2) and not used[id])
			used[id] = true
			if not seen[id] then
				off += 1
			end
		end
		assert(off == math.round(#m.urns * 0.7))
	end

	t.test("300 seeds match wall boxes to every neighbour and leave the exit open", function()
		local pairs = 0
		for seed = 1, 300 do
			local m = Maze.generate(seed)
			local w, h = m.cols, m.rows
			local function blocked(x: number, z: number, u: number, v: number)
				for _, box in m.walls do
					if
						box.x + box.sizeX / 2 >= x
						and box.x - box.sizeX / 2 <= u
						and box.z + box.sizeZ / 2 >= z
						and box.z - box.sizeZ / 2 <= v
					then
						return true
					end
				end
				return false
			end
			for id = 1, w * h do
				local x, z = Maze.center(w, h, id)
				for _, nextId in { id + 1, id + w } do
					if nextId <= w * h and (nextId ~= id + 1 or id % w ~= 0) then
						local u, v = Maze.center(w, h, nextId)
						assert(
							blocked(x, z, u, v) == (table.find(m.graph[id], nextId) == nil),
							`seed {seed}: {id} to {nextId}`
						)
						pairs += 1
					end
				end
			end
			local x, z = Maze.center(w, h, m.exit)
			assert(not blocked(x - 5, z, x + 5, z + 20), `blocked exit on seed {seed}`)
		end
		print(`300 seeds, {pairs} neighbour pairs, 300 open exits`)
	end)

	t.test("500 deterministic fair seeds, 200 distinct layouts", function()
		local start = os.clock()
		local layouts, algorithms, themes, sizes = {}, {}, {}, {}
		local low, high, maxWalls = 100, 0, 0
		for seed = 1, 500 do
			local m = Maze.generate(seed)
			if seed == 1 then
				print("First accepted seed", m.seed)
			end
			verify(m)
			same(m, Maze.generate(seed))
			low = math.min(low, #m.route)
			high = math.max(high, #m.route)
			maxWalls = math.max(maxWalls, #m.walls)
			if seed <= 200 then
				local parts = {}
				for _, wall in m.walls do
					table.insert(parts, table.concat({ wall.x, wall.z, wall.sizeX, wall.sizeZ }, ","))
				end
				local key = table.concat(parts, "|")
				assert(not layouts[key], `duplicate {seed} and {layouts[key]}`)
				layouts[key] = seed
				algorithms[m.algorithm] = true
				themes[m.theme] = true
				sizes[`{m.cols}x{m.rows}`] = true
			end
		end
		local elapsed = os.clock() - start
		print(
			`500 seeds generated twice and verified in {elapsed}s, route cells {low}-{high}, max merged walls {maxWalls}`
		)
		for i, set in { algorithms, themes, sizes } do
			local names = {}
			for name in set do
				table.insert(names, name)
			end
			table.sort(names)
			print(#names, table.concat(names, ", "))
			assert(#names == ({ 4, 5, 9 })[i])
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
