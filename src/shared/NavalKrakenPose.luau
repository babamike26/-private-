--!strict
-- NavalKrakenPose (ModuleScript in ReplicatedStorage)
-- Shared maths for the Naval Battle kraken's tentacles. The server uses it to build the tentacles and to move
-- the arms that grab players and strike ships; every client uses it to sway the idle tentacles (so the sway is
-- smooth and costs no network traffic).
--
-- A tentacle is a chain of cylinder parts. A cylinder's axis is its X axis, so every CFrame returned here has
-- its X axis along the limb.

local KrakenPose = {}

local ALONG_X = CFrame.Angles(0, math.pi / 2, 0) -- turns a lookAt frame so X points where -Z pointed

-- Idle sway. `base` is where the tentacle leaves the water, `angle` its direction from the kraken's centre
-- (radians, atan2(z, x)). Returns one CFrame per segment and the tip position.
function KrakenPose.sway(
	base: Vector3,
	angle: number,
	segments: number,
	segLength: number,
	phase: number,
	t: number
): ({ CFrame }, Vector3)
	local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local tangent = Vector3.new(-math.sin(angle), 0, math.cos(angle))
	local dir = (Vector3.yAxis + out * 0.3).Unit
	local pos = base
	local frames = table.create(segments)
	-- the bend is shared out over the segments, so a limb of many short segments has the same shape as one of
	-- a few long ones, only smoother (the numbers were tuned for 9 segments)
	local share = 9 / segments
	for i = 1, segments do
		local k = i / segments
		local n = i * share
		-- curl in and out (about the tangent) and sway side to side (about the outward axis), more at the tip
		local curl = (math.sin(t * 0.9 + phase + n * 0.55) * 0.2 * (0.35 + k) - 0.06 * k) * share
		local side = math.sin(t * 0.6 + phase * 1.7 + n * 0.4) * 0.13 * k * share
		dir = (CFrame.fromAxisAngle(tangent, curl) * CFrame.fromAxisAngle(out, side)):VectorToWorldSpace(dir)
		local nextPos = pos + dir * segLength
		frames[i] = CFrame.lookAt((pos + nextPos) / 2, nextPos) * ALONG_X
		pos = nextPos
	end
	return frames, pos
end

-- A limb bent along a quadratic curve from p0 through the pull of p1 to p2.
-- Returns one CFrame and one length per segment.
function KrakenPose.reach(p0: Vector3, p1: Vector3, p2: Vector3, segments: number): ({ CFrame }, { number })
	local frames = table.create(segments)
	local lengths = table.create(segments)
	local prev = p0
	for i = 1, segments do
		local t = i / segments
		local a = p0:Lerp(p1, t)
		local b = p1:Lerp(p2, t)
		local p = a:Lerp(b, t)
		local d = p - prev
		local length = d.Magnitude
		lengths[i] = length
		frames[i] = if length > 1e-3 then CFrame.lookAt((prev + p) / 2, p) * ALONG_X else CFrame.new(p)
		prev = p
	end
	return frames, lengths
end

return KrakenPose
