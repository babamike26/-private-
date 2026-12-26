--!strict
local Rules = require(script.Parent.Rules)
local Maze = { thickness = 3, height = 24 }
local algorithms = { "Backtracker", "Kruskal", "Prim", "Mix" }
local themes = { "Hedge Garden", "Catacomb", "White Marble Palace", "Sandstone Ruins", "Bronze Labyrinth" }
type Graph = { { number } }
type Edge = { a: number, b: number, phase: number? }
type Roll = (number) -> number
type Wall = { x: number, z: number, sizeX: number, sizeZ: number, yaw: number, outer: boolean? }

local function random(seed: number): Roll
	local state = seed % 2147483646 + 1
	return function(n: number)
		state = state * 48271 % 2147483647
		return state % n + 1
	end
end

local function shuffle<T>(list: { T }, roll: Roll)
	for i = #list, 2, -1 do
		local j = roll(i)
		list[i], list[j] = list[j], list[i]
	end
end

local function link(graph: Graph, a: number, b: number)
	if table.find(graph[a], b) then
		return
	end
	table.insert(graph[a], b)
	table.insert(graph[b], a)
end

local function carve(grid: Graph, algorithm: string, roll: Roll): Graph
	local n = #grid
	local graph: Graph = {}
	local edges: { Edge } = {}
	for i = 1, n do
		graph[i] = {}
		if algorithm == "Kruskal" then
			for _, j in grid[i] do
				if j > i then
					table.insert(edges, { a = i, b = j })
				end
			end
		end
	end
	if algorithm == "Kruskal" then
		local parent: { number } = {}
		for i = 1, n do
			parent[i] = i
		end
		local function root(i: number): number
			while parent[i] ~= i do
				parent[i] = parent[parent[i]]
				i = parent[i]
			end
			return i
		end
		shuffle(edges, roll)
		for _, e in edges do
			local a, b = root(e.a), root(e.b)
			if a ~= b then
				parent[a] = b
				link(graph, e.a, e.b)
			end
		end
	else
		local active: { number } = {}
		local seen: { boolean } = {}
		local first = 1 + roll(n - 1)
		active[1] = first
		seen[first] = true
		while #active > 0 do
			local idx = if algorithm == "Prim" or (algorithm == "Mix" and roll(4) == 1) then roll(#active) else #active
			local cell = active[idx]
			local nextCell: number? = nil
			local count = 0
			for _, adj in grid[cell] do
				if not seen[adj] then
					count += 1
					if roll(count) == 1 then
						nextCell = adj
					end
				end
			end
			if nextCell then
				link(graph, cell, nextCell)
				seen[nextCell] = true
				table.insert(active, nextCell)
			else
				table.remove(active, idx)
			end
		end
	end
	local dead = {}
	for i = 2, n do
		if #graph[i] == 1 then
			table.insert(dead, i)
		end
	end
	shuffle(dead, roll)
	local goal = math.round(#dead * (19 + roll(41)) / 100)
	if #dead < 2 then
		return {}
	end
	goal = math.clamp(goal, math.ceil(#dead * 0.2), math.floor(#dead * 0.6))
	for _, i in dead do
		if goal <= 0 then
			break
		end
		if #graph[i] > 1 then
			continue
		end
		local choices = table.clone(grid[i])
		shuffle(choices, roll)
		for _, j in choices do
			local opened = if #graph[j] == 1 then 2 else 1
			if opened <= goal and not table.find(graph[i], j) then
				goal -= opened
				link(graph, i, j)
				break
			end
		end
	end
	return if goal == 0 then graph else {}
end

function Maze.validMove(graph: Graph, from: number, to: number, lasso: boolean): boolean
	if not graph[from] or not graph[to] then
		return false
	end
	if lasso or from == to then
		return true
	end
	for _, a in graph[from] do
		if a == to then
			return true
		end
		for _, b in graph[a] do
			if b == to or table.find(graph[b], to) then
				return true
			end
		end
	end
	return false
end

local tau = 2 * math.pi
type Ring = { first: number, count: number, inner: number, mid: number, step: number }
type Layout = { rings: { Ring }, width: number, ringOf: { number } }
local function at(r: Ring, k: number): number
	return r.first + k % r.count
end

local function layout(count: number)
	local width = (Rules.outerRadius - Rules.exitRadius) / count
	local rings: { Ring } = {}
	local grid: Graph = { {} }
	local ringOf = { 0 }
	local size = 8
	for i = 1, count do
		local inner = Rules.exitRadius + (i - 1) * width
		if inner * tau / size > 32 then
			size *= 2
		end
		local r = { first = #grid + 1, count = size, inner = inner, mid = inner + width / 2, step = tau / size }
		rings[i] = r
		for k = 0, size - 1 do
			grid[r.first + k] = {}
			ringOf[r.first + k] = i
		end
		for k = 0, size - 1 do
			local id = r.first + k
			link(grid, id, at(r, k + 1))
			if i > 1 then
				local prev = rings[i - 1]
				link(grid, id, at(prev, math.floor(k * prev.count / size)))
			end
		end
	end
	return { rings = rings, width = width, ringOf = ringOf }, grid
end

local function polar(radius: number, angle: number): (number, number)
	return radius * math.cos(angle), radius * math.sin(angle)
end

function Maze.center(m: Layout, id: number): (number, number)
	if id == 1 then
		return 0, 0
	end
	local r = m.rings[m.ringOf[id]]
	return polar(r.mid, (id - r.first + 0.5) * r.step)
end

function Maze.cell(m: Layout, x: number, z: number): number?
	local radius = math.sqrt(x * x + z * z)
	if radius > Rules.outerRadius then
		return nil
	end
	if radius <= Rules.exitRadius then
		return 1
	end
	local r = m.rings[math.min(#m.rings, 1 + math.floor((radius - Rules.exitRadius) / m.width))]
	return at(r, math.floor((math.atan2(z, x) % tau) / r.step))
end

function Maze.opening(m: Layout, a: number, b: number): (number, number)
	local outer, inner = math.max(a, b), math.min(a, b)
	local r = m.rings[m.ringOf[outer]]
	if m.ringOf[inner] == m.ringOf[outer] then
		return polar(r.mid, if outer - inner == 1 then (outer - r.first) * r.step else 0)
	end
	return polar(r.inner, (outer - r.first + 0.5) * r.step)
end

function Maze.cost(m: Layout, a: number, b: number): number
	local i, j = m.ringOf[a], m.ringOf[b]
	if i == 0 or j == 0 then
		return m.width / 2
	end
	local r = m.rings[math.min(i, j)]
	if i == j then
		return r.mid * r.step
	end
	return m.width + (if m.rings[math.max(i, j)].count > r.count then r.mid * r.step / 4 else 0)
end

local function routes(m: Layout, graph: Graph)
	local queue = { 1 }
	local dist: { number } = { 0 }
	local towards: { number } = {}
	while #queue > 0 do
		local a = queue[#queue]
		queue[#queue] = nil
		for _, b in graph[a] do
			local d = dist[a] + Maze.cost(m, a, b)
			if not dist[b] or d < dist[b] then
				if dist[b] then
					table.remove(queue, assert(table.find(queue, b)))
				end
				dist[b] = d
				towards[b] = a
				local j = #queue
				while j > 0 and dist[queue[j]] < d do
					j -= 1
				end
				table.insert(queue, j + 1, b)
			end
		end
	end
	return dist, towards
end

local function startsFor(r: Ring, d: { number })
	local spots: { number } = {}
	for id = r.first, r.first + r.count - 1 do
		if d[id] >= 380 and d[id] <= 900 then
			table.insert(spots, id)
		end
	end
	table.sort(spots, function(a, b)
		return d[a] < d[b]
	end)
	local best, longest = {}, 0
	for i, id in spots do
		if #spots - i + 1 < math.max(5, #best) then
			break
		end
		local mask = 0
		local last = i
		for j = i, #spots do
			local other = spots[j]
			if d[other] > d[id] * 1.08 then
				break
			end
			mask = bit32.bor(mask, bit32.lshift(1, math.floor((other - r.first) * 4 / r.count)))
			last = j
		end
		if last - i + 1 >= math.max(5, #best) and (mask == 7 or mask == 11 or mask == 13 or mask >= 14) then
			best = table.move(spots, i, last, 1, {})
			longest = d[spots[last]]
		end
	end
	table.sort(best)
	return best, longest
end

local function safe(m: Layout, starts: { number }, towards: { number }, speed: number)
	local onRoute: { [number]: boolean } = {}
	for _, start in starts do
		local id = start
		local length = 0
		while id ~= 1 do
			onRoute[id] = true
			local nextId = towards[id]
			local r = m.rings[m.ringOf[id]]
			local cost = Maze.cost(m, id, nextId)
			local inward = m.ringOf[id] > m.ringOf[nextId]
			local arc = if inward then 0 elseif m.ringOf[id] == m.ringOf[nextId] then cost else cost - m.width
			if Rules.caught(r.mid, Rules.wallRadius(speed, (length + arc) * 1.25 / Rules.walkSpeed)) then
				return nil
			end
			length += cost
			id = nextId
		end
	end
	return onRoute
end

local function walls(m: Layout, graph: Graph)
	local result: { Wall } = {}
	local function arc(radius: number, start: number, span: number, outer: boolean)
		local pieces = math.ceil(span / math.min(math.rad(8), 2 * math.acos(1 - 0.5 / radius)))
		local half = span / (2 * pieces)
		local offset = radius * math.cos(half)
		local length = 2 * (offset + Maze.thickness / 2) * math.tan(half) + 0.02
		for k = 1, pieces do
			local angle = start + (2 * k - 1) * half
			local x, z = polar(offset, angle)
			table.insert(result, { x = x, z = z, sizeX = Maze.thickness, sizeZ = length, yaw = -angle, outer = outer })
		end
	end
	local runs: { [number]: number } = {}
	local last = m.rings[#m.rings]
	for i, r in m.rings do
		local run = 0
		for k = 0, r.count do
			local id = r.first + k
			local prev = m.rings[i - 1]
			local parent = if prev then at(prev, math.floor(k * prev.count / r.count)) else 1
			if k < r.count and not table.find(graph[id], parent) then
				run += 1
			elseif run > 0 then
				arc(r.inner, (k - run) * r.step, run * r.step, false)
				run = 0
			end
			if k == r.count then
				break
			end
			local key = k * last.count / r.count
			local solid = not table.find(graph[id], at(r, k - 1))
			if solid and not runs[key] then
				runs[key] = r.inner
			end
			if runs[key] and (not solid or r == last) then
				local finish = if solid then Rules.outerRadius else r.inner
				local angle = k * r.step
				local x, z = polar((runs[key] + finish) / 2, angle)
				table.insert(
					result,
					{ x = x, z = z, sizeX = finish - runs[key] + 1, sizeZ = Maze.thickness, yaw = -angle }
				)
				runs[key] = nil
			end
		end
	end
	arc(Rules.outerRadius, 0, tau, true)
	return result
end
local function attempt(m: Layout, grid: Graph, algorithm: string, theme: string, seed: number)
	local roll = random(seed)
	local graph = carve(grid, algorithm, roll)
	if #graph == 0 then
		return nil
	end
	local rings = m.rings
	local rooms = {}
	for _ = 1, roll(5) - 1 do
		local i = roll(#rings - 1)
		local r, s = rings[i], rings[i + 1]
		local first, count = roll(r.count) - 1, 1 + roll(2)
		local scale = s.count / r.count
		table.insert(rooms, { first = at(r, first), count = count })
		for k = 0, count * scale - 1 do
			local child = at(s, first * scale + k)
			local parent = at(r, first + math.floor(k / scale))
			link(graph, parent, child)
			if k > 0 then
				link(graph, child, at(s, first * scale + k - 1))
			end
			if k >= scale then
				link(graph, parent, at(r, first + math.floor(k / scale) - 1))
			end
		end
	end
	local doors = { 2, 3, 4, 5, 6, 7, 8, 9 }
	shuffle(doors, roll)
	for k = 1, roll(3) do
		link(graph, 1, doors[k])
	end
	local dist, towards = routes(m, graph)
	local starts, longest = startsFor(rings[#rings], dist)
	if #starts == 0 then
		return nil
	end
	local speed = Rules.wallSpeed(longest)
	local onRoute = safe(m, starts, towards, speed)
	if not onRoute then
		return nil
	end
	local gates: { Edge } = {}
	local off, along = {}, {}
	for a = 2, #graph do
		for _, b in graph[a] do
			if a < b and towards[a] ~= b and towards[b] ~= a then
				table.insert(gates, { a = a, b = b })
			end
		end
		if m.ringOf[a] > 2 and not table.find(starts, a) then
			table.insert(if onRoute[a] then along else off, a)
		end
	end
	local num = 1 + roll(4)
	if #gates < num then
		return nil
	end
	shuffle(gates, roll)
	while #gates > num do
		table.remove(gates)
	end
	local offset = roll(6000) / 1000
	for i, gate in gates do
		gate.phase = (offset + (i - 1) * 6 / num) % 6
	end
	shuffle(off, roll)
	shuffle(along, roll)
	local urns = {}
	local total = math.round((#graph - 1) / 7)
	local away = math.round(total * 0.7)
	if #off < away or #along < total - away then
		return nil
	end
	for i = 1, total do
		table.insert(urns, if i <= away then off[i] else along[i - away])
	end
	return {
		seed = seed,
		rings = rings,
		width = m.width,
		ringOf = m.ringOf,
		algorithm = algorithm,
		theme = theme,
		rooms = rooms,
		graph = graph,
		gates = gates,
		walls = walls(m, graph),
		urns = urns,
		exit = 1,
		starts = starts,
		longest = longest,
		distance = dist,
		towards = towards,
		speed = speed,
	}
end

local function generate(seed: number)
	local roll = random(seed)
	local m, grid = layout(7 + roll(3))
	local algorithm, theme = algorithms[roll(4)], themes[roll(5)]
	for i = 1, 200 do
		local result = attempt(m, grid, algorithm, theme, roll(2147483646))
		if result then
			result.seed = seed
			result.tries = i
			return result
		end
	end
	return nil
end

function Maze.generate(seed: number)
	return generate(seed) or assert(generate(1))
end

return Maze
