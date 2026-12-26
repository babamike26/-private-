--!strict
local shared = script.Parent.Parent:FindFirstChild("shared") or game:GetService("ReplicatedStorage")
local Flow = require(shared.MazeFlow)
type Layout = Flow.Layout
type Cell = Flow.Cell
local Sludge = { cap = 1300, full = 28, simple = 8, faces = 10, features = 16 }
local V = Vector3.new
local function radial(a: number)
	return V(math.cos(a), 0, math.sin(a))
end

function Sludge.height(b: number): number
	local s = math.min(1, b / 18)
	return 2.6 * math.sqrt(math.min(b, 2.5) / 2.5) + 16.4 * s * s * (3 - 2 * s)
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

function Sludge.boxes(m: Layout, cells: { Cell })
	local boxes = {}
	local exits: { [number]: { CFrame } } = {}
	for id, c in cells do
		local source = c[4]
		if source ~= 0 then
			exits[source] = exits[source] or {}
			local opening = Sludge.front(m, id, c, 0)
			table.insert(exits[source], opening)
		end
	end
	local function add(id: number, index: number, count: number, waiting: boolean)
		table.insert(boxes, { id = id, index = index, count = count, waiting = waiting, exits = exits[id] })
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
	b: { id: number, index: number, count: number, waiting: boolean, exits: { CFrame }? },
	d: number,
	t: number
): (CFrame?, Vector3?)
	local side = c[1]
	local length = c[3] - c[2]
	local amount = math.clamp(d - 13 - c[2], 0, length)
	local pos, axis, width, depth
	local endAt = c[2] + amount
	if b.id == 1 then
		local x = b.index - 1
		depth = math.min(1, amount - x)
		if depth < 0.01 then
			return nil, nil
		end
		axis = radial(side)
		pos = axis * (28 - x - depth / 2)
		width = 2 * math.sqrt(784 - math.max(0, math.abs(28.5 - b.index) - 0.5) ^ 2)
		endAt = c[2] + x + depth
	else
		local r = m.rings[m.ringOf[b.id]]
		local step = r.step / b.count
		local a = (b.id - r.first) * r.step
		local lo, hi = r.inner, r.inner + m.width
		if b.waiting then
			lo, hi = math.max(208, 221 - d), 232
			endAt = 208 - lo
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
			endAt = c[2] + ((b.index - 1) * step + span) * r.mid
			step = span
		end
		if side <= Flow.inner then
			a += (b.index - 1) * step
		end
		axis = radial(a + step / 2)
		width = 2 * math.min(hi * math.tan(step / 2), lo * math.tan(step / 2) + 1.48)
		if not b.waiting and side == Flow.inner and d - 13 < c[3] + 2 then
			hi = math.min(hi, math.sqrt(math.max(0, (r.inner + d - 13 - c[2]) ^ 2 - (width / 2) ^ 2)))
		elseif side >= Flow.low and d - 13 < c[3] then
			width = math.min(width, 2 * lo * math.tan(step / 2 + math.max(0, d - 13 - endAt) / r.mid))
		end
		depth = hi - lo
		if depth < 0.01 or width < 0.01 then
			return nil, nil
		end
		pos = axis * ((lo + hi) / 2)
	end
	local back = d - endAt
	local h = Sludge.height(back) - 1.2
	if back > 18 then
		h += math.sin(t * 1.8 - endAt * 0.16) * math.min(1, (back - 18) / 3)
	end
	local p = d - c[3]
	if b.exits and p >= 0 and p <= 18 then
		local right = V(-axis.Z, 0, axis.X)
		for _, opening in b.exits do
			local normal = opening.LookVector
			local reach = (math.abs(normal:Dot(axis)) * depth + math.abs(normal:Dot(right)) * width) / 2
			local q = math.max(0, (opening.Position - pos):Dot(normal) - reach)
			h = math.min(h, Sludge.height(p + q) - 1.2)
		end
		if h < 0.5 then
			return nil, nil
		end
	end
	local center = pos + V(0, h / 2, 0)
	return CFrame.lookAt(center, center + axis), V(width, h, depth)
end

local function extent(cf: CFrame, size: Vector3, normal: Vector3, block: boolean)
	local n = cf:VectorToObjectSpace(normal)
	local x, y, z = n.X * size.X, n.Y * size.Y, n.Z * size.Z
	return if block then (math.abs(x) + math.abs(y) + math.abs(z)) / 2 else math.sqrt(x * x + y * y + z * z) / 2
end

type Draw = (number, CFrame, Vector3, number, number) -> ()
function Sludge.draw(
	m: Layout,
	cells: { Cell },
	id: number,
	d: number,
	t: number,
	full: boolean,
	target: Vector3?,
	draw: Draw
)
	local cell = cells[id]
	local tail = d >= cell[3]
	if d >= cell[3] + 18 then
		return
	end
	local function path(b: number)
		local cf, w = Sludge.front(m, id, cell, d - cell[2] - b)
		return cf, math.max(9, w - 3)
	end
	local line = Sludge.front(m, id, cell, math.min(d, cell[3]) - cell[2])
	local forward = line.LookVector
	local outward = id ~= 1 and cells[id][1] == Flow.inner
	local function fit(cf: CFrame, size: Vector3, block: boolean): CFrame
		local normal = forward
		local reach = extent(cf, size, normal, block)
		local over = cf.Position:Dot(normal)
			+ reach
			- (if outward then line.Position.Magnitude else line.Position:Dot(normal))
		if outward then
			local right = V(-normal.Z, 0, normal.X)
			local x = math.abs(cf.Position:Dot(right))
			local w = extent(cf, size, right, block)
			local radius = line.Position.Magnitude
			-- A wide lip can cross a circular line at its shoulders even when its tip is safe.
			if x > 0.001 or block or math.abs(cf.RightVector.Y) > 0.001 then
				over += radius - math.sqrt(math.max(0, radius ^ 2 - (x + w) ^ 2))
			elseif w * w > radius * reach then
				over += radius - reach - math.sqrt(math.max(0, (radius ^ 2 - w * w) * (1 - reach ^ 2 / (w * w))))
			end
		end
		if over > 0 then
			cf -= normal * over
		end
		return cf
	end
	local function put(n: number, cf: CFrame, size: Vector3, color: number, alpha: number?)
		if n == 0 or n == 10 or n == 11 or n == 15 or n == 16 then
			cf = fit(cf, size, false)
		end
		draw(n, cf, size, color, alpha or 0)
	end
	local function blob(
		b: number,
		x: number,
		y: number,
		width: number,
		h: number,
		depth: number,
		color: number,
		relative: boolean,
		roll: number?,
		alpha: number?
	)
		if tail and d - b > cell[3] - depth / 2 then
			return
		end
		local cf, c = path(b)
		local pitch = math.atan((Sludge.height(b + 0.01) - Sludge.height(b - 0.01)) * 50)
		put(
			0,
			cf * CFrame.new(x * c, y, 0) * CFrame.Angles(-pitch, 0, roll or 0),
			V(if relative then width * c else width, h, depth),
			color,
			alpha
		)
	end
	for i = 0, 3 do
		local b = 7 + 3.8 * i
		if tail and i == 0 then
			local back = d - cell[3] + 5
			if back <= 18 then
				local cf, width = path(back)
				local h = Sludge.height(back)
				put(0, cf * CFrame.new(0, 0.36 * h, 0), V(1.17 * width, 1.2 * h, 10), 1)
			end
			continue
		end
		local h = Sludge.height(b)
		blob(b, 0, 0.36 * h, 1.17, 1.2 * h, 10, 1, true)
	end
	if not tail then
		blob(4.6, 0, 0.5, 1.22, 3.6, 8.4, 3, true)
	end
	local function cycle(u: number)
		return 20.5 - 16 * u, math.min(1, 5 * u) * math.min(1, 4 - 4 * u)
	end
	for k = 0, 5, if full then 1 else 2 do
		local u = (0.11 * t + k / 6) % 1
		local b, g = cycle(u)
		local h = (4.6 - 1.6 * u) * g
		blob(b, 0, Sludge.height(b) - 0.22 * h, 1.2, h, 9, 1 + k % 3, true, 0.08 * math.sin(id * 78.23 + k * 31.71))
	end
	if not full then
		return
	end
	for k = 0, 7 do
		local b, g = cycle((0.15 * t + k / 8) % 1)
		blob(b, if k % 2 == 0 then -0.5 else 0.5, Sludge.height(b) - g, 6 * g, 5 * g, 7 * g, 1 + k % 3, false)
	end
	if tail then
		return
	end
	for k = -1, 1 do
		local phase = t * 0.9 + k * 2.1 + id
		local depth = 6 + math.sin(phase)
		local edge = 0.65 + 0.35 * math.cos(phase)
		local b = edge + depth / 2
		for _ = 1, 3 do
			local slope = (Sludge.height(b + 0.01) - Sludge.height(b - 0.01)) * 50
			b = edge + 0.5 * math.sqrt((depth ^ 2 + 9 * slope ^ 2) / (1 + slope ^ 2))
		end
		blob(b, k * 0.34, 0.35, 0.5, 3, depth, 3, true)
	end
	for k = 0, 5 do
		local age = (t * 0.68 + k / 6 + id * 0.27) % 1
		local b = 5 + ((k * 7 + id) % 13)
		local width = 1 + 1.8 * age
		blob(b, 0.42 * math.sin(id + k * 4), Sludge.height(b) + age * 0.8, width, width, width, 3, false, nil, age ^ 10)
	end
	local phase = t * 3.4 + id * 2.4
	local base, c = path(4.2)
	local scale = math.clamp(c / 19, 0.45, 1.2)
	local mouth = fit(base * CFrame.new(0, 7, 0), V(10 * scale, 5, 3), true)
	local opening = 3 + 1.8 * math.sin(phase * 1.5)
	put(5, mouth, V(10 * scale, opening, 2), 4)
	put(6, mouth * CFrame.new(0, -opening * 0.28, -1), V(6 * scale, 1, 1), 2)
	for j = 1, 4 do
		put(j, mouth * CFrame.new((j - 2.5) * 1.55 * scale, opening / 2 - 1.05, -1), V(1.25 * scale, 1.3, 0.6), 5)
	end
	local eyes, w = path(7.6)
	local s = math.clamp(w / 19, 0.45, 1.2)
	local blink = math.max(0, 1 - math.abs((t + id * 0.3) % 3.7 - 0.14) / 0.14)
	for j, side in { -1, 1 } do
		local n = 7 + (j - 1) * 5
		local eye = fit(CFrame.new(eyes * V(side * 3 * s, 14, 0)) * base.Rotation, V(5, 5, 5) * s, true)
		local gaze = eye:PointToObjectSpace(target or (eye.Position + eye.LookVector))
		gaze /= math.max(0.01, gaze.Magnitude)
		local hide = if blink > 0.9 then 1 else 0
		put(n, eye, V(5, 5, 3.6) * s, 5, hide)
		put(
			n + 1,
			eye * CFrame.new(V(gaze.X + 0.28 * math.sin(phase), gaze.Y + 0.28 * math.cos(phase), -1.7) * s),
			V(2.3, 2.3, 1) * s,
			4,
			hide
		)
		put(n + 2, eye * CFrame.new(0, (1 - blink) * 1.9 * s - 0.4, -2 * s), V(5, 1.3 + 3.8 * blink, 1) * s, 2)
		local arm, cw = path(6)
		local hand, hw = path(3.2 - 1.2 * math.cos(phase + side))
		local palm = hand * CFrame.new(side * hw * 0.4, 7 + 2 * math.sin(phase + side), 0)
		local shoulder = (arm * CFrame.new(side * cw * 0.47, 10, 0)).Position
		local mid = (shoulder + palm.Position) / 2
		put(n + 3, CFrame.lookAt(mid, palm.Position), V(2, 2, (palm.Position - shoulder).Magnitude + 1), 2)
		put(n + 4, palm, V(3, 3, 2), 1)
	end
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
