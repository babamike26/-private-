--!strict
-- BotKit.Senses
-- Shared "what can the bot see" helpers. All are pure functions or single raycasts, safe to call every tick.

local Senses = {}

export type Target = {
	root: BasePart,
	team: any?, -- any value; targets with the same team as the bot are skipped
	model: Model?,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
Senses.flat = flat

-- nearest target to `from` (optionally within `range`, skipping `team` and anything `filter` rejects)
function Senses.nearest(
	from: Vector3,
	targets: { Target },
	range: number?,
	team: any?,
	filter: ((Target) -> boolean)?
): (Target?, number)
	local best: Target? = nil
	local bestDist = range or math.huge
	for _, target in ipairs(targets) do
		if target.root.Parent and (team == nil or target.team ~= team) and (filter == nil or filter(target)) then
			local d = (target.root.Position - from).Magnitude
			if d < bestDist then
				best, bestDist = target, d
			end
		end
	end
	return best, bestDist
end

-- true if nothing blocks the straight line from `from` to `to` (parts in `ignore` don't count)
function Senses.canSee(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(from, to - from, params) == nil
end

-- floor under `pos`: hit position and part, or nil if there is nothing within `depth` studs
function Senses.groundAt(pos: Vector3, ignore: { Instance }, depth: number?): (Vector3?, BasePart?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -(depth or 40) - 3, 0), params)
	if hit and hit.Instance:IsA("BasePart") then
		return hit.Position, hit.Instance
	end
	return nil, nil
end

-- true if a bot could stand at `pos`: there is floor below, it is not a hazard, and it is above `minY`.
-- isHazard(part) lets a mode mark lava, falling tiles and so on.
function Senses.isSafe(pos: Vector3, ignore: { Instance }, isHazard: ((BasePart) -> boolean)?, minY: number?): boolean
	local hitPos, part = Senses.groundAt(pos, ignore)
	if not hitPos or not part then
		return false
	end
	if minY and hitPos.Y < minY then
		return false
	end
	return not (isHazard and isHazard(part))
end

-- best of `count` random points within `radius` of `center` that isSafe accepts, preferring ones near `near`.
-- Returns nil if none is safe.
function Senses.safeSpot(
	center: Vector3,
	radius: number,
	ignore: { Instance },
	rng: Random,
	count: number?,
	isHazard: ((BasePart) -> boolean)?,
	near: Vector3?
): Vector3?
	local best: Vector3? = nil
	local bestDist = math.huge
	for _ = 1, count or 8 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = radius * math.sqrt(rng:NextNumber())
		local p = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if Senses.isSafe(p, ignore, isHazard) then
			local d = if near then (p - near).Magnitude else 0
			if d < bestDist then
				best, bestDist = p, d
			end
		end
	end
	return best
end

-- where to aim at a moving target so a projectile of `speed` meets it. lead (0..1) scales the correction.
function Senses.leadTarget(from: Vector3, targetPos: Vector3, targetVel: Vector3, speed: number, lead: number): Vector3
	if lead <= 0 or speed <= 0 then
		return targetPos
	end
	local t = (targetPos - from).Magnitude / speed
	return targetPos + targetVel * t * lead
end

-- launch direction to hit `to` from `from` at `speed` under `gravity` (the flatter of the two arcs), or nil
function Senses.solveArc(from: Vector3, to: Vector3, speed: number, gravity: number): Vector3?
	local delta = to - from
	local across = flat(delta)
	local d = across.Magnitude
	if d < 1 then
		return nil
	end
	local h = delta.Y
	local v2 = speed * speed
	local disc = v2 * v2 - gravity * (gravity * d * d + 2 * h * v2)
	if disc < 0 then
		return nil
	end
	local pitch = math.atan((v2 - math.sqrt(disc)) / (gravity * d))
	local dir = across / d
	return dir * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)
end

-- `dir` turned by a random error of up to yawDeg sideways and pitchDeg up/down (skill-based aim error)
function Senses.wobble(dir: Vector3, rng: Random, yawDeg: number, pitchDeg: number): Vector3
	local yaw = math.rad(rng:NextNumber(-yawDeg, yawDeg))
	local pitch = math.rad(rng:NextNumber(-pitchDeg, pitchDeg))
	local turned = CFrame.fromAxisAngle(Vector3.yAxis, yaw):VectorToWorldSpace(dir)
	local side = turned:Cross(Vector3.yAxis)
	if side.Magnitude < 0.01 then
		return turned
	end
	return CFrame.fromAxisAngle(side.Unit, pitch):VectorToWorldSpace(turned).Unit
end

-- steering for vehicles: -1 (full left) .. 1 (full right) to turn `cf` toward `target`
function Senses.steer(cf: CFrame, target: Vector3): number
	local localDir = cf:PointToObjectSpace(target)
	local angle = math.atan2(localDir.X, -localDir.Z)
	return math.clamp(angle / (math.pi / 4), -1, 1)
end

return Senses
