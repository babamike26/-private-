--!strict
local Rules = require(script.Parent.Rules)
local Maze = { cellSize = 20, thickness = 3, height = 24 }
local algorithms = { "Backtracker", "Kruskal", "Prim", "Mix" }
local themes = { "Hedge Garden", "Catacomb", "White Marble Palace", "Sandstone Ruins", "Bronze Labyrinth" }
type Graph = { { number } }
type Edge = { a: number, b: number, phase: number? }
type Roll = (number) -> number
type Wall = { x: number, z: number, sizeX: number, sizeZ: number }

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

local function carve(w: number, n: number, algorithm: string, roll: Roll): Graph
	local graph: Graph = {}
	local grid: Graph = {}
	local edges: { Edge } = {}
	for i = 1, n do
		graph[i] = {}
		grid[i] = {}
		if (i - 1) % w ~= 0 then
			link(grid, i - 1, i)
			if i <= w then
				link(graph, i - 1, i)
			else
				table.insert(edges, { a = i - 1, b = i })
			end
		end
		if i > w then
			link(grid, i - w, i)
			table.insert(edges, { a = i - w, b = i })
		end
	end
	if algorithm == "Kruskal" then
		local parent: { number } = {}
		for i = 1, n do
			parent[i] = if i <= w then 1 else i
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
		for i = 1, w do
			table.insert(active, i)
			seen[i] = true
		end
		shuffle(active, roll)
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
	for i = w + 1, n do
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
		shuffle(grid[i], roll)
		for _, j in grid[i] do
			local opened = if j > w and #graph[j] == 1 then 2 else 1
			if opened <= goal and not table.find(graph[i], j) then
				goal -= opened
				link(graph, i, j)
				break
			end
		end
	end
	return if goal == 0 then graph else {}
end

function Maze.center(w: number, h: number, id: number): (number, number)
	return ((id - 1) % w - (w - 1) / 2) * 20, (math.floor((id - 1) / w) - (h - 1) / 2) * 20
end

function Maze.cell(w: number, h: number, x: number, z: number): number?
	local col, row = math.floor(x / 20 + w / 2), math.floor(z / 20 + h / 2)
	if col >= 0 and col < w and row >= 0 and row < h then
		return row * w + col + 1
	end
	return nil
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

local function routes(graph: Graph, exit: number)
	local queue = { exit }
	local dist: { number } = { [exit] = 0 }
	local towards: { number } = {}
	local head = 1
	while head <= #queue do
		local a = queue[head]
		head += 1
		for _, b in graph[a] do
			if not dist[b] then
				dist[b] = dist[a] + 1
				towards[b] = a
				table.insert(queue, b)
			end
		end
	end
	return dist, towards, #queue
end

local function walls(graph: Graph, w: number, h: number, exit: number): { Wall }
	local result: { Wall } = {}
	for _, horizontal in { true, false } do
		local length, lines = if horizontal then w else h, if horizontal then h else w
		for line = 0, lines do
			local run = 0
			for i = 1, length + 1 do
				local id = if horizontal then (line - 1) * w + i else (i - 1) * w + line
				local solid = i <= length
					and (
						line == 0
						or (line == lines and (not horizontal or id ~= exit))
						or (line < lines and not table.find(graph[id], id + (if horizontal then w else 1)))
					)
				if solid then
					run += 1
				elseif run > 0 then
					local mid = (i - 1 - run / 2 - length / 2) * 20
					local cross = (line - lines / 2) * 20
					local size = run * 20 + Maze.thickness
					table.insert(result, {
						x = if horizontal then mid else cross,
						z = if horizontal then cross else mid,
						sizeX = if horizontal then size else Maze.thickness,
						sizeZ = if horizontal then Maze.thickness else size,
					})
					run = 0
				end
			end
		end
	end
	return result
end

local function attempt(seed: number)
	local roll = random(seed)
	local w, h = 5 + roll(3), 15 + roll(3)
	local n = w * h
	local algorithm, theme = algorithms[roll(4)], themes[roll(5)]
	local graph = carve(w, n, algorithm, roll)
	if #graph == 0 then
		return nil
	end
	local rooms = {}
	for _ = 1, roll(5) - 1 do
		local shape = roll(3)
		local width, depth = if shape == 2 then 3 else 2, if shape == 3 then 3 else 2
		local first = roll(h - depth) * w + roll(w - width + 1)
		table.insert(rooms, { first = first, width = width, depth = depth })
		for y = 0, depth - 1 do
			for x = 0, width - 1 do
				local id = first + y * w + x
				if x > 0 then
					link(graph, id - 1, id)
				end
				if y > 0 then
					link(graph, id - w, id)
				end
			end
		end
	end
	local exit = n - w + roll(w)
	local dist, towards, count = routes(graph, exit)
	if count ~= n then
		return nil
	end
	local start = 1
	for i = 2, w do
		if dist[i] < dist[start] then
			start = i
		end
	end
	local steps = dist[start]
	if steps + 1 < 22 or steps + 1 > 46 then
		return nil
	end
	local startZ, exitZ = -(h - 1) * 10, (h - 1) * 10
	local speed = Rules.wallSpeed(startZ, exitZ, steps)
	local route: { number } = {}
	local onRoute: { [number]: boolean } = {}
	local id = start
	for step = 0, steps do
		local _, z = Maze.center(w, h, id)
		if Rules.caught(z, Rules.wallZ(startZ, speed, step * 20 / Rules.walkSpeed * 1.25)) then
			return nil
		end
		table.insert(route, id)
		onRoute[id] = true
		if id ~= exit then
			id = towards[id]
		end
	end
	local gates: { Edge } = {}
	for a = w + 1, n do
		for _, b in graph[a] do
			if a < b and towards[a] ~= b and towards[b] ~= a then
				table.insert(gates, { a = a, b = b })
			end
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
	local off, along = {}, {}
	for i = w + 1, n - 2 * w do
		table.insert(if onRoute[i] then along else off, i)
	end
	shuffle(off, roll)
	shuffle(along, roll)
	local urns = {}
	local total = math.round(n / 7)
	for i = 1, total do
		table.insert(urns, table.remove(if i <= math.round(total * 0.7) then off else along))
	end
	local offset = roll(6000) / 1000
	for i, gate in gates do
		gate.phase = (offset + (i - 1) * 6 / #gates) % 6
	end
	return {
		seed = seed,
		cols = w,
		rows = h,
		algorithm = algorithm,
		theme = theme,
		rooms = rooms,
		graph = graph,
		gates = gates,
		walls = walls(graph, w, h, exit),
		urns = urns,
		exit = exit,
		route = route,
		distance = dist,
		towards = towards,
		startZ = startZ,
		exitZ = exitZ,
		speed = speed,
	}
end

function Maze.generate(seed: number)
	local nextSeed = random(seed)
	for _ = 1, 60 do
		local result = attempt(seed)
		if result then
			return result
		end
		seed = nextSeed(2147483646)
	end
	return assert(attempt(1))
end

return Maze
