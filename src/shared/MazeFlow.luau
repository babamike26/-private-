--!strict
local Flow = {}
local tau = 2 * math.pi
export type Ring = { first: number, count: number, inner: number, mid: number, step: number }
export type Layout = { rings: { Ring }, width: number, ringOf: { number } }
export type Cell = { number }
Flow.outer = 1
Flow.inner = 2
Flow.low = 3
Flow.high = 4

function Flow.layout(count: number): Layout
	local width = 180 / count
	local rings: { Ring } = {}
	local ringOf = { 0 }
	local size = 8
	for i = 1, count do
		local inner = 28 + (i - 1) * width
		if inner * tau / size > 32 then
			size *= 2
		end
		rings[i] = { first = #ringOf + 1, count = size, inner = inner, mid = inner + width / 2, step = tau / size }
		for _ = 1, size do
			table.insert(ringOf, i)
		end
	end
	return { rings = rings, width = width, ringOf = ringOf }
end

function Flow.cell(m: Layout, x: number, z: number): number?
	local radius = math.sqrt(x * x + z * z)
	if radius > 208 then
		return nil
	end
	if radius <= 28 then
		return 1
	end
	local r = m.rings[math.min(#m.rings, 1 + math.floor((radius - 28) / m.width))]
	return r.first + math.floor((math.atan2(z, x) % tau) / r.step) % r.count
end

local function entry(m: Layout, id: number, from: number): (number, number)
	if id == 1 then
		local first = m.rings[1]
		return (from - first.first + 0.5) * first.step, 56
	end
	local i, j = m.ringOf[id], m.ringOf[from]
	if i ~= j then
		return if i > j then Flow.inner else Flow.outer, m.width
	end
	local r = m.rings[i]
	return if (id - from) % r.count == 1 then Flow.low else Flow.high, r.mid * r.step
end

function Flow.build(m: Layout, graph: { { number } }, starts: { number }): { Cell }
	local cells: { Cell } = {}
	local queue = table.clone(starts)
	for _, id in starts do
		cells[id] = { Flow.outer, 0, m.width, 0 }
	end
	-- Only completed cells can claim a neighbour. Equal arrivals keep the first entry.
	while #queue > 0 do
		local a = table.remove(queue) :: number
		local start = cells[a][3]
		for _, b in graph[a] do
			if cells[b] then
				continue
			end
			local side, length = entry(m, b, a)
			local finish = start + length
			cells[b] = { side, start, finish, a }
			local j = #queue
			while j > 0 and cells[queue[j]][3] < finish do
				j -= 1
			end
			table.insert(queue, j + 1, b)
		end
	end
	return cells
end

function Flow.fill(cell: Cell, distance: number): number
	return math.clamp((distance - cell[2]) / (cell[3] - cell[2]), 0, 1)
end

function Flow.gap(m: Layout, cells: { Cell }, x: number, z: number, distance: number): number
	local id = Flow.cell(m, x, z)
	local radius = math.sqrt(x * x + z * z)
	if not id then
		if radius > 218 then
			return math.huge
		end
		local edge = Flow.cell(m, x * 207 / radius, z * 207 / radius) :: number
		return if cells[edge][2] == 0 then 0 else math.huge
	end
	local cell = cells[id]
	local side = cell[1]
	local offset: number
	if id == 1 then
		offset = 28 - x * math.cos(side) - z * math.sin(side)
	else
		local r = m.rings[m.ringOf[id]]
		if side == Flow.outer then
			offset = r.inner + m.width - radius
		elseif side == Flow.inner then
			offset = radius - r.inner
		else
			local angle = math.atan2(z, x) % tau
			local localAngle = angle - (id - r.first) * r.step
			if localAngle > math.pi then
				localAngle -= tau
			end
			offset = r.mid * (if side == Flow.low then localAngle else r.step - localAngle)
		end
	end
	return math.clamp(cell[2] + offset, cell[2], cell[3]) - distance
end

function Flow.inside(m: Layout, cells: { Cell }, x: number, z: number, distance: number): boolean
	return Flow.gap(m, cells, x, z, distance) <= 0
end
return Flow
