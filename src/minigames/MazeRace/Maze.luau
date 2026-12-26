--!strict
local Rules = require(script.Parent.Rules)
local shared = script.Parent.Parent.Parent:FindFirstChild("shared") or game:GetService("ReplicatedStorage")
local Flow = require(shared.MazeRace.Flow)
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
type Ring = Flow.Ring
type Layout = Flow.Layout
local function at(r: Ring, k: number): number
	return r.first + k % r.count
end

local function layout(count: number)
	local m = Flow.layout(count)
	local grid: Graph = { {} }
	for i, r in m.rings do
		for k = 0, r.count - 1 do
			grid[r.first + k] = {}
		end
		for k = 0, r.count - 1 do
			local id = r.first + k
			link(grid, id, at(r, k + 1))
			if i > 1 then
				local prev = m.rings[i - 1]
				link(grid, id, at(prev, math.floor(k * prev.count / r.count)))
			end
		end
	end
	return m, grid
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

Maze.cell = Flow.cell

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
		return 28 + m.width / 2
	end
	local r = m.rings[math.min(i, j)]
	if i == j then
		return r.mid * r.step
	end
	return m.width + (if m.rings[math.max(i, j)].count > r.count then r.mid * r.step / 4 else 0)
end

local function routes(m: Layout, graph: Graph, exits: { number })
	local queue = table.clone(exits)
	local dist: { number } = {}
	for _, id in exits do
		dist[id] = 0
	end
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

local function room(r: Ring, graph: Graph, grid: Graph, roll: Roll, opposite: number?)
	local size = if opposite then 2 else 4
	local candidates = {}
	for k = 0, r.count - 1 do
		local valid = true
		if opposite then
			valid = math.abs((k - opposite + r.count / 2) % r.count - r.count / 2) * r.step <= math.rad(30)
		else
			for _, gate in { 0, math.pi, 1.5 * math.pi } do
				if math.abs((k * r.step - gate + math.pi) % tau - math.pi) < math.rad(20) then
					valid = false
				end
			end
		end
		if valid then
			table.insert(candidates, k)
		end
	end
	shuffle(candidates, roll)
	for _, k in candidates do
		local ids = {}
		for j = 1, size do
			table.insert(ids, at(r, k - size / 2 + j - 1))
		end
		local openings = 0
		local extra: { Edge } = {}
		for _, id in ids do
			for _, b in grid[id] do
				if table.find(ids, b) then
					continue
				end
				if table.find(graph[id], b) then
					openings += 1
				else
					table.insert(extra, { a = id, b = b })
				end
			end
		end
		local minimum = size / 2
		if openings > minimum + 1 then
			continue
		end
		for j = 2, size do
			link(graph, ids[j - 1], ids[j])
		end
		shuffle(extra, roll)
		for j = 1, minimum - openings do
			link(graph, extra[j].a, extra[j].b)
		end
		return ids, k
	end
	return nil, nil
end

local function safe(
	m: Layout,
	cells: { Flow.Cell },
	towards: { number },
	dist: { number },
	start: number,
	speed: number
)
	local route: { [number]: boolean } = {}
	local id = start
	local elapsed = 0
	while dist[id] > 0 do
		route[id] = true
		local b = towards[id]
		local cost = Maze.cost(m, id, b)
		local half = if id == 1 then 28 elseif m.ringOf[id] == m.ringOf[b] then cost / 2 else m.width / 2
		if m.ringOf[id] < m.ringOf[b] and id ~= 1 then
			half += cost - m.width
		end
		local crossing = elapsed + half * 1.25 / Rules.walkSpeed
		if Rules.wallDistance(speed, crossing) >= cells[id][2] and crossing >= Rules.wallDelay then
			return nil
		end
		elapsed += cost * 1.25 / Rules.walkSpeed
		id = b
	end
	return route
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
	local outer = rings[#rings]
	local starts, middle = room(outer, graph, grid, roll, nil)
	if not starts or not middle then
		return nil
	end
	local exits = room(outer, graph, grid, roll, middle + outer.count / 2)
	if not exits then
		return nil
	end
	local dist, towards = routes(m, graph, exits)
	local start = starts[1]
	for _, id in starts do
		if dist[id] < dist[start] then
			start = id
		end
	end
	local shortest = dist[start]
	if shortest < 550 or shortest > 950 then
		return nil
	end
	local cells = Flow.build(m, graph, starts)
	local exitDistance = math.min(cells[exits[1]][2], cells[exits[2]][2])
	local speed = Rules.wallSpeed(shortest, exitDistance)
	local onRoute = safe(m, cells, towards, dist, start, speed)
	if not onRoute then
		return nil
	end
	local function special(id: number)
		return table.find(starts, id) or table.find(exits, id)
	end
	local gates: { Edge } = {}
	local off, along = {}, {}
	for a = 2, #graph do
		for _, b in graph[a] do
			if not special(a) and not special(b) and a < b and towards[a] ~= b and towards[b] ~= a then
				table.insert(gates, { a = a, b = b })
			end
		end
		if not special(a) then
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
		exit = exits[1],
		exits = exits,
		start = start,
		cells = cells,
		exitDistance = exitDistance,
		starts = starts,
		shortest = shortest,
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
