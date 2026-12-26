--!strict
local shared = script.Parent.Parent:FindFirstChild("shared") or game:GetService("ReplicatedStorage")
local Flow = require(shared.MazeRace.Flow)
type Layout = Flow.Layout
type Cell = Flow.Cell
local Sludge = { blobs = 188, faces = 10, features = 16 }
local V = Vector3.new
local function radial(a: number)
	return V(math.cos(a), 0, math.sin(a))
end

function Sludge.boxes(m: Layout, cells: { Cell })
	local boxes = {}
	local function add(id: number, index: number, count: number, waiting: boolean)
		table.insert(boxes, { id = id, index = index, count = count, waiting = waiting })
	end
	for id, c in cells do
		local count = if id == 1 then 56 else math.ceil(m.rings[m.ringOf[id]].step / math.rad(8))
		for i = 1, count do
			add(id, i, count, false)
		end
		if c[2] == 0 then
			add(id, 1, 1, true)
		end
	end
	return boxes
end

function Sludge.box(
	m: Layout,
	c: Cell,
	b: { id: number, index: number, count: number, waiting: boolean },
	d: number,
	t: number
): (CFrame?, Vector3?)
	local side = c[1]
	local length = c[3] - c[2]
	local amount = math.clamp(d - c[2], 0, length)
	local pos, axis, width, depth
	local endAt = c[3]
	if b.id == 1 then
		local x = b.index - 1
		depth = math.min(1, amount - x)
		if depth < 0.01 then
			return nil, nil
		end
		axis = radial(side)
		pos = axis * (28 - x - depth / 2)
		width = 2 * math.sqrt(784 - math.max(0, math.abs(28.5 - b.index) - 0.5) ^ 2)
		endAt = c[2] + b.index
	else
		local r = m.rings[m.ringOf[b.id]]
		local step = r.step / b.count
		local a = (b.id - r.first) * r.step
		local lo, hi = r.inner, r.inner + m.width
		if b.waiting then
			lo, hi = 208, 218
			endAt = -7
		elseif side == Flow.outer then
			lo = hi - amount
		elseif side == Flow.inner then
			hi = lo + amount
		else
			local span = math.min(step, amount / r.mid - (b.index - 1) * step)
			if span * r.mid < 0.01 then
				return nil, nil
			end
			a += if side == Flow.low then (b.index - 1) * step else r.step - (b.index - 1) * step - span
			endAt = c[2] + b.index * step * r.mid
			step = span
		end
		if side <= Flow.inner then
			a += (b.index - 1) * step
		end
		axis = radial(a + step / 2)
		width = 2 * math.min(hi * math.tan(step / 2), lo * math.tan(step / 2) + 1.48)
		depth = hi - lo
		if depth < 0.01 then
			return nil, nil
		end
		pos = axis * ((lo + hi) / 2)
	end
	local h = 3.6 + math.clamp((d - endAt) / 16, 0, 1) * (16.4 + math.sin(t * 1.8 - endAt * 0.16))
	local center = pos + V(0, h / 2, 0)
	return CFrame.lookAt(center, center + axis), V(width, h, depth)
end

function Sludge.front(m: Layout, id: number, c: Cell, x: number): (CFrame, number)
	local side = c[1]
	local dir, pos, width
	if id == 1 then
		dir = -radial(side)
		pos = dir * (x - 28)
		width = 2 * math.sqrt(math.max(0, x * (56 - x)))
	else
		local r = m.rings[m.ringOf[id]]
		local a = (id - r.first) * r.step
		if side <= Flow.inner then
			local unit = radial(a + r.step / 2)
			local radius = if side == Flow.outer then r.inner + m.width - x else r.inner + x
			dir = if side == Flow.outer then -unit else unit
			pos = unit * radius
			width = 2 * radius * math.sin(r.step / 2)
		else
			local sign = if side == Flow.low then 1 else -1
			a += if sign == 1 then x / r.mid else r.step - x / r.mid
			pos = radial(a) * r.mid
			dir = radial(a + sign * math.pi / 2)
			width = m.width
		end
	end
	return CFrame.lookAt(pos, pos + dir), width
end

function Sludge.blob(m: Layout, id: number, c: Cell, d: number, t: number, tier: number): (CFrame?, Vector3?)
	local phase = t * 3 + id * 1.73 + tier * 2
	local pulse = math.sin(phase)
	local back = if tier == 0 then 0.45 * (1 + pulse) else tier * 4 + 0.8 * pulse
	local x = d - c[2] - back
	if (x <= 0 and c[2] ~= 0) or x > c[3] - c[2] + 4 then
		return nil, nil
	end
	local depth = math.min(x + (if c[2] == 0 then 10 else 0), if tier == 0 then 6 else 10 + 1.2 * pulse)
	if depth < 0.01 then
		return nil, nil
	end
	local cf, width = Sludge.front(m, id, c, math.min(c[3] - c[2], x) - depth / 2)
	if id ~= 1 and c[1] >= Flow.low then
		cf = Sludge.front(m, id, c, math.min(c[3] - c[2], x)) * CFrame.new(0, 0, depth / 2)
		width -= depth ^ 2 / (4 * cf.Position.Magnitude)
	elseif id == 1 then
		width = math.min(width, 2 * math.sqrt(28 * math.max(0, 28 - cf.Position.Magnitude)))
	elseif c[1] == Flow.outer then
		local r = m.rings[m.ringOf[id]]
		local outer = if c[2] == 0 then 218 else r.inner + m.width
		width = math.min(width, 2 * math.sqrt(math.max(0, (outer - cf.Position.Magnitude) * outer)))
	elseif c[1] == Flow.inner then
		width = math.min(width, 2 * math.sqrt(depth * cf.Position.Magnitude / 2))
	end
	local roll = if tier == 0 then 0 else -0.34 * math.sin(phase - 1.2) * math.min(1, depth / 8)
	local h = if tier == 0 then 4 + 0.3 * pulse else 5 + back + math.cos(phase)
	return cf * CFrame.new(0, h * 0.45, 0) * CFrame.Angles(roll, 0, 0.06 * math.cos(phase)),
		V(width * 0.99, h * 1.1, depth)
end

function Sludge.guard(m: Layout, cells: { Cell }, d: number, head: Vector3, camera: Vector3): Vector3
	local delta = camera - head
	local len = delta.Magnitude
	if len < 0.001 then
		return camera
	end
	local u = delta.Unit
	local cuts = { 0, len }
	local function cut(s: number)
		if s > 0 and s < len then
			table.insert(cuts, s)
		end
	end
	local dot = head.X * u.X + head.Z * u.Z
	local k = u.X ^ 2 + u.Z ^ 2
	local function circle(r: number)
		local det = dot ^ 2 - k * (head.X ^ 2 + head.Z ^ 2 - r ^ 2)
		if det >= 0 and k > 0 then
			cut((-dot - math.sqrt(det)) / k)
			cut((-dot + math.sqrt(det)) / k)
		end
	end
	local function line(a: number, b: number)
		local x, z = math.cos(a), math.sin(a)
		local den = u.X * x + u.Z * z
		if den ~= 0 then
			cut((b - head.X * x - head.Z * z) / den)
		end
	end
	circle(218)
	circle(208)
	circle(28)
	line(cells[1][1], 28 - math.clamp(d - cells[1][2], 0, 56))
	local radius = math.sqrt(head.X ^ 2 + head.Z ^ 2)
	for _, r in m.rings do
		if radius + len < r.inner or radius - len > r.inner + m.width + 10 then
			continue
		end
		circle(r.inner)
		circle(r.inner + m.width)
		for j = 0, r.count - 1 do
			local a = j * r.step
			line(a + math.pi / 2, 0)
			local c = cells[r.first + j]
			local f = Flow.fill(c, d)
			if f > 0 and f < 1 then
				if c[1] <= Flow.inner then
					circle(r.inner + m.width * (if c[1] == Flow.inner then f else 1 - f))
				else
					line(a + r.step * (if c[1] == Flow.low then f else 1 - f) + math.pi / 2, 0)
				end
			end
		end
	end
	table.sort(cuts)
	for i, s in cuts do
		local p = head + u * ((s + (cuts[i + 1] or s)) / 2)
		if Flow.inside(m, cells, p.X, p.Z, d) then
			return head + u * math.max(0, s - 1)
		end
	end
	return camera
end
return Sludge
