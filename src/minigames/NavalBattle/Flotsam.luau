--!strict
-- Flotsam (ModuleScript inside NavalBattle)
-- Wreckage that floats after it is blown off a ship (agreed with J-Rose, Dec 16):
-- - a broken piece flies off, lands in the water, then floats: it bobs, turns slowly and drifts round the
--   whirlpool with the current (a little inward), following the funnel surface;
-- - after FLOAT_TIME seconds it sinks and is removed;
-- - at most MAX_PER_SHIP pieces per ship float at once: the oldest one sinks early to make room;
-- - big pieces (a plank, a mast, a deck chunk) keep CanCollide on so players can stand on them; nobody can
--   pick them up.
-- Pieces are anchored and moved by CFrame each frame on the server (cheap for ~160 pieces, no physics).

local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")

local Whirlpool = require(script.Parent.Whirlpool)

local Flotsam = {}

local FLOAT_TIME = 20 -- seconds afloat before a piece sinks
local SINK_TIME = 4 -- seconds to go under
local SINK_DEPTH = 8
local MAX_PER_SHIP = 40
local LAND_TIME = 1.2 -- seconds of free flight before a piece settles on the water
local DRIFT = 5 -- studs per second along the current at the rim (faster further in)
local INWARD = 0.6 -- studs per second toward the centre
local BOB = 0.2
local WALKABLE = 4 -- a piece with its longest side at least this long can be stood on
local VEL_EPSILON = 0.05

type Item = {
	inst: Instance, -- a BasePart or a Model
	owner: number,
	born: number,
	sinkAt: number,
	center: Vector3,
	waterY: number,
	floatY: number, -- how high the piece's pivot rides above the surface
	spin: number,
	phase: number,
	yaw: number,
	tilt: Vector3,
	settled: boolean,
	walkable: boolean, -- big enough to stand on: solid once it has settled (never while it still flies)
	base: CFrame,
	parts: { BasePart },
	offsets: { CFrame },
	pivot: CFrame,
	vel: Vector3,
}

-- floating pieces never collide with the ships (a ship must not snag on a plank), only with players
local FLOTSAM_GROUP = "NavalFlotsam"
local SHIP_GROUP = "NavalShip"
local groupsReady = false

local function ensureGroups()
	if groupsReady then
		return
	end
	groupsReady = true
	for _, name in ipairs({ FLOTSAM_GROUP, SHIP_GROUP }) do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	PhysicsService:CollisionGroupSetCollidable(FLOTSAM_GROUP, SHIP_GROUP, false)
end

local items: { Item } = {}
local conn: RBXScriptConnection? = nil
local moveParts: { BasePart } = {}
local moveCFs: { CFrame } = {}

local function pivotOf(inst: Instance): CFrame
	if inst:IsA("Model") then
		return inst:GetPivot()
	end
	return (inst :: BasePart).CFrame
end

local function eachPart(inst: Instance, fn: (BasePart) -> ())
	if inst:IsA("BasePart") then
		fn(inst)
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			fn(d)
		end
	end
end

local function surfaceY(item: Item, p: Vector3): number
	local flat = Vector3.new(p.X - item.center.X, 0, p.Z - item.center.Z)
	return item.waterY - Whirlpool.depthAt(flat.Magnitude)
end

local function step(dt: number)
	local now = os.clock()
	local i = 1
	local n = 0
	while i <= #items do
		local item = items[i]
		if not item.inst.Parent then
			table.remove(items, i)
			continue
		end
		local age = now - item.born
		if age < LAND_TIME then
			i += 1
			continue
		end
		if not item.settled then
			item.settled = true
			local yaw = select(2, pivotOf(item.inst):ToEulerAnglesYXZ())
			item.yaw = yaw
			local solid = item.walkable
			item.pivot = pivotOf(item.inst)
			local inv = item.pivot:Inverse()
			for k, p in ipairs(item.parts) do
				p.Anchored = true
				p.CanCollide = solid
				p.AssemblyLinearVelocity = Vector3.zero
				p.AssemblyAngularVelocity = Vector3.zero
				item.offsets[k] = inv * p.CFrame
			end
		end
		local cf = item.pivot
		local p = cf.Position
		local flat = Vector3.new(p.X - item.center.X, 0, p.Z - item.center.Z)
		local r = math.max(flat.Magnitude, 1)
		local out = flat / r
		local along = Vector3.new(-out.Z, 0, out.X) -- ships circle with theta rising; the current goes the same way
		local speed = DRIFT * math.clamp(60 / r, 1, 2.5)
		p += (along * speed - out * INWARD) * dt
		item.yaw += item.spin * dt
		local y = surfaceY(item, p) + item.floatY + math.sin(now * 1.6 + item.phase) * BOB
		if now >= item.sinkAt then
			local k = math.clamp((now - item.sinkAt) / SINK_TIME, 0, 1)
			y -= k * SINK_DEPTH
			if k >= 1 then
				item.inst:Destroy()
				table.remove(items, i)
				continue
			end
		end
		local rock = CFrame.Angles(
			item.tilt.X + math.sin(now * 1.3 + item.phase) * 0.06,
			0,
			item.tilt.Z + math.cos(now * 1.1 + item.phase) * 0.06
		)
		local before = cf.Position
		local newPivot = CFrame.new(p.X, y, p.Z) * CFrame.Angles(0, item.yaw, 0) * rock * item.base
		item.pivot = newPivot
		for k, part in ipairs(item.parts) do
			if part.Parent then
				n += 1
				moveParts[n] = part
				moveCFs[n] = newPivot * item.offsets[k]
			end
		end
		if item.walkable and dt > 0 then
			-- An anchored part that is moved by CFrame does not carry a player who stands on it. A velocity on an
			-- anchored part does (conveyor rule), so the piece gets the velocity of its own drift.
			local vel = (Vector3.new(p.X, y, p.Z) - before) / dt
			if (vel - item.vel).Magnitude > VEL_EPSILON then
				item.vel = vel
				for _, part in ipairs(item.parts) do
					part.AssemblyLinearVelocity = vel
				end
			end
		end
		i += 1
	end
	for k = #moveParts, n + 1, -1 do
		moveParts[k] = nil
		moveCFs[k] = nil
	end
	if n > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if #items == 0 and conn then
		conn:Disconnect()
		conn = nil
	end
end

-- the rotation that turns the thinnest side of a piece to face up, so wreckage floats lying flat
local function flatRotation(size: Vector3): CFrame
	if size.X <= size.Y and size.X <= size.Z then
		return CFrame.Angles(0, 0, math.pi / 2)
	elseif size.Z <= size.Y then
		return CFrame.Angles(math.pi / 2, 0, 0)
	end
	return CFrame.identity
end

-- Lets `inst` (already parented, still flying from the hit) float. `owner` is the ship index for the per-ship cap.
function Flotsam.add(inst: Instance, owner: number, center: Vector3, waterY: number)
	local count, oldest = 0, nil :: Item?
	for _, item in ipairs(items) do
		if item.owner == owner and os.clock() < item.sinkAt then
			count += 1
			if not oldest or item.born < oldest.born then
				oldest = item
			end
		end
	end
	if count >= MAX_PER_SHIP and oldest then
		oldest.sinkAt = os.clock()
	end

	local size = if inst:IsA("Model") then inst:GetExtentsSize() else (inst :: BasePart).Size
	local longest = math.max(size.X, size.Y, size.Z)
	local shortest = math.min(size.X, size.Y, size.Z)
	local walkable = longest >= WALKABLE
	ensureGroups()
	eachPart(inst, function(p: BasePart)
		p.CanCollide = false -- a flying piece must not hit players; walkable pieces turn solid when they settle
		p.CanQuery = false
		p.CanTouch = false
		p.CollisionGroup = FLOTSAM_GROUP
	end)

	local parts: { BasePart } = {}
	eachPart(inst, function(p: BasePart)
		table.insert(parts, p)
	end)
	local rng = Random.new()
	local now = os.clock()
	table.insert(items, {
		inst = inst,
		owner = owner,
		born = now,
		sinkAt = now + FLOAT_TIME + rng:NextNumber(-2, 2),
		center = center,
		waterY = waterY,
		floatY = shortest * 0.5 + 0.3, -- rides on top of the water, so it stays visible
		base = flatRotation(size),
		spin = rng:NextNumber(-0.25, 0.25),
		phase = rng:NextNumber(0, 6.28),
		yaw = 0,
		tilt = Vector3.new(rng:NextNumber(-0.12, 0.12), 0, rng:NextNumber(-0.12, 0.12)),
		settled = false,
		walkable = walkable,
		parts = parts,
		offsets = {},
		pivot = pivotOf(inst),
		vel = Vector3.zero,
	})
	if not conn then
		conn = RunService.Heartbeat:Connect(step)
	end
end

-- puts every part of a ship (and parts added later) in the ship group, so floating pieces pass through it
function Flotsam.markShip(model: Model)
	ensureGroups()
	eachPart(model, function(p: BasePart)
		p.CollisionGroup = SHIP_GROUP
	end)
	model.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("BasePart") then
			d.CollisionGroup = SHIP_GROUP
		end
	end)
end

-- pieces of one ship still afloat (for tests)
function Flotsam.count(owner: number): number
	local n = 0
	for _, item in ipairs(items) do
		if item.owner == owner then
			n += 1
		end
	end
	return n
end

return Flotsam
