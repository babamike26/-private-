--!strict
-- Whirlpool (ModuleScript inside NavalBattle)
-- The maelstrom in the middle of the flooded arena.
--
-- 1. The funnel: a stepped pit carved out of the terrain water (air cylinders, wider and shallower toward the
--    rim). It is real water, so swimmers slide down it. The round's normal drain removes it with the rest.
-- 2. The look: foam streaks along the funnel and current streaks on the open water, in rings. The server only
--    builds them; NavalCombatClient turns each ring (attribute "Spin", radians per second) on every client.
--    Mist rises from the pit.
-- 3. The current: flow() gives the water's velocity at a point. The round loop moves swimmers with it.
-- 4. The storm: a ColorCorrectionEffect in Lighting (removed afterwards) with lightning flashes and thunder.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local Whirlpool = {}

-- the funnel, rim to centre: { radius, depth below the surface }
Whirlpool.FUNNEL = {
	{ 50, 2 },
	{ 40, 5 },
	{ 31, 9 },
	{ 23, 13 },
	{ 16, 18 },
}
Whirlpool.PIT_DEPTH = 18
Whirlpool.RIM = 50

local FOAM = Color3.fromRGB(235, 245, 250)
local STORM_TINT = Color3.fromRGB(170, 190, 215)

export type Handle = {
	flow: (pos: Vector3, strength: number) -> Vector3,
	step: (now: number) -> (),
	stop: () -> (),
}

-- depth of the funnel surface below the water level at distance r from the centre
function Whirlpool.depthAt(r: number): number
	local steps = Whirlpool.FUNNEL
	if r >= steps[1][1] then
		return 0
	end
	for i = 1, #steps - 1 do
		local outer, inner = steps[i], steps[i + 1]
		if r >= inner[1] then
			local k = (outer[1] - r) / (outer[1] - inner[1])
			return outer[2] + (inner[2] - outer[2]) * k
		end
	end
	return steps[#steps][2]
end

local function streak(parent: Instance, from: Vector3, to: Vector3, width: number, transparency: number)
	local p = Instance.new("Part")
	p.Name = "Foam"
	p.Size = Vector3.new(width, 0.25, (to - from).Magnitude + 0.6)
	p.CFrame = CFrame.lookAt((from + to) / 2, to)
	p.Color = FOAM
	p.Material = Enum.Material.Neon
	p.Transparency = transparency
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Parent = parent
end

function Whirlpool.start(
	center: Vector3,
	waterY: number,
	radius: number,
	folder: Instance,
	useTerrain: boolean,
	fx: (kind: string, pos: Vector3, extra: any?) -> ()
): Handle
	local origin = Vector3.new(center.X, waterY, center.Z)

	-- 1. the funnel
	if useTerrain then
		for _, def in ipairs(Whirlpool.FUNNEL) do
			local r, depth = def[1], def[2]
			-- from 3 studs above the surface down to the step's depth
			workspace.Terrain:FillCylinder(
				CFrame.new(origin.X, waterY + 3 - (depth + 3) / 2, origin.Z),
				depth + 3,
				r,
				Enum.Material.Air
			)
		end
	end

	-- 2. the look
	local model = Instance.new("Model")
	model.Name = "Whirlpool"
	model:SetAttribute("Center", origin)

	local function ring(name: string, spin: number): Model
		local m = Instance.new("Model")
		m.Name = name
		m:SetAttribute("Spin", spin)
		m.Parent = model
		return m
	end

	-- spiral arms down the funnel
	local funnel = ring("Funnel", 0.55)
	for arm = 0, 5 do
		local a0 = arm / 6 * math.pi * 2
		local prev: Vector3? = nil
		for k = 0, 12 do
			local r = 54 - k * 3.3
			local a = a0 + k * 0.3
			local p = origin + Vector3.new(math.cos(a) * r, 0.7 - Whirlpool.depthAt(r), math.sin(a) * r)
			if prev then
				streak(funnel, prev, p, 1.8 - k * 0.09, 0.3)
			end
			prev = p
		end
	end
	-- faint current streaks on the open water (faster near the middle)
	for i, r in ipairs({ 68, 88, 110, 134, 160 }) do
		if r < radius - 8 then
			local m = ring("Current" .. i, 0.22 * 68 / r)
			for s = 0, 4 do
				local a = s / 5 * math.pi * 2 + i * 0.7
				local span = 16 / r
				local from = origin + Vector3.new(math.cos(a) * r, 0.3, math.sin(a) * r)
				local to = origin + Vector3.new(math.cos(a + span) * (r - 1.5), 0.3, math.sin(a + span) * (r - 1.5))
				streak(m, from, to, 0.7, 0.6)
			end
		end
	end

	-- mist rising from the pit
	local mistPart = Instance.new("Part")
	mistPart.Name = "Mist"
	mistPart.Size = Vector3.new(40, 1, 40)
	mistPart.CFrame = CFrame.new(origin - Vector3.new(0, 12, 0))
	mistPart.Transparency = 1
	mistPart.Anchored = true
	mistPart.CanCollide = false
	mistPart.CanTouch = false
	mistPart.CanQuery = false
	mistPart.Parent = model
	local mist = Instance.new("ParticleEmitter")
	mist.Color = ColorSequence.new(Color3.fromRGB(215, 230, 240))
	mist.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 5),
		NumberSequenceKeypoint.new(1, 14),
	})
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Lifetime = NumberRange.new(3, 5)
	mist.Rate = 14
	mist.Speed = NumberRange.new(4, 8)
	mist.SpreadAngle = Vector2.new(25, 25)
	mist.Rotation = NumberRange.new(0, 360)
	mist.RotSpeed = NumberRange.new(-25, 25)
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Parent = mistPart

	model.Parent = folder

	-- 4. the storm
	local storm = Instance.new("ColorCorrectionEffect")
	storm.Name = "NavalStorm"
	storm.Parent = Lighting
	TweenService:Create(
		storm,
		TweenInfo.new(3),
		{ TintColor = STORM_TINT, Brightness = -0.08, Contrast = 0.12, Saturation = -0.25 }
	):Play()
	local rng = Random.new()
	local nextFlash = os.clock() + rng:NextNumber(5, 9)
	local stopped = false

	local function flow(pos: Vector3, strength: number): Vector3
		local d = Vector3.new(pos.X - origin.X, 0, pos.Z - origin.Z)
		local r = d.Magnitude
		if r < 0.5 then
			return Vector3.zero
		end
		local out = d / r
		local tangent = Vector3.new(-out.Z, 0, out.X)
		local k = math.clamp((radius - r) / (radius - 30), 0, 1)
		local inward = if r < 19 then 0 else (4 + 18 * k * k) * strength
		return tangent * (8 + 16 * k) - out * inward
	end

	local function step(now: number)
		if stopped or now < nextFlash then
			return
		end
		nextFlash = now + rng:NextNumber(8, 15)
		-- lightning: a white flash, then back to the storm look; the clients play the thunder
		storm.Brightness = 0.55
		TweenService
			:Create(storm, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = -0.08 })
			:Play()
		local a = rng:NextNumber(0, math.pi * 2)
		fx("Thunder", origin + Vector3.new(math.cos(a) * 120, 60, math.sin(a) * 120))
	end

	local function stop()
		if stopped then
			return
		end
		stopped = true
		model:Destroy()
		local fade = TweenService:Create(
			storm,
			TweenInfo.new(2),
			{ TintColor = Color3.new(1, 1, 1), Brightness = 0, Contrast = 0, Saturation = 0 }
		)
		fade:Play()
		task.delay(2.2, function()
			storm:Destroy()
		end)
	end

	return { flow = flow, step = step, stop = stop }
end

return Whirlpool
