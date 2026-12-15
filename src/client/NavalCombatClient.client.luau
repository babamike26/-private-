--!strict
-- NavalCombatClient (LocalScript in StarterPlayerScripts)
-- Naval Battle controls and effects. The controls are active only while the server gives this player a crew role
-- (player attribute "NavalRole"); the script does nothing in every other mini game.
--   Gunner (seated at a cannon): the cannon turns toward where you point (mouse; screen centre on a phone or
--     controller) at its own swivel speed. A marker shows where the shot would land right now. Click, tap Fire
--     or press R2 to fire. The cannon then reloads by itself (10 s).
--   On foot: you carry a one-handed sword. Click, tap Slash or press R2 to swing it. A hit shoves the enemy;
--     a faster swing shoves harder. The blade has weight: it follows your hand a moment late.
--   Hull breaches on your own ship show a "Patch the hole" prompt (hold F).
-- The server checks and decides everything; this script sends an aim direction and a fire request, moves the
-- player's own sword hand, and shows effects.
-- It also animates two things on every client so they cost no network traffic: the whirlpool's foam rings
-- (attribute Spin) and the kraken's idle tentacles (ReplicatedStorage.NavalKrakenPose).

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local KrakenPose = require(ReplicatedStorage:WaitForChild("NavalKrakenPose"))

local REMOTE_NAME = "NavalCombat"
local FIRE_ACTION = "NavalFire"
local SLASH_ACTION = "NavalSlash"
local AIM_RATE = 10 -- aim messages per second while seated at a cannon

local player = Players.LocalPlayer

local function getRemote(): RemoteEvent?
	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	return if remote and remote:IsA("RemoteEvent") then remote else nil
end

local function num(remote: RemoteEvent, name: string, default: number): number
	local v = remote:GetAttribute(name)
	return if type(v) == "number" then v else default
end

local function battleFolder(): Instance?
	local arenas = workspace:FindFirstChild("Arenas")
	return arenas and arenas:FindFirstChild("NavalBattle")
end

-- ===== aiming =====
-- the world point under the mouse (or the screen centre on touch / controller)
local function aimPoint(ownShip: Instance?): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray: Ray
	if UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
		local m = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(m.X, m.Y)
	else
		ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = {}
	for _, item in ipairs({ player.Character, ownShip } :: { Instance? }) do
		if item then
			table.insert(skip, item)
		end
	end
	params.FilterDescendantsInstances = skip
	params.IgnoreWater = true
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if hit then
		return hit.Position
	end
	-- nothing hit: use where the ray crosses the water
	local remote = getRemote()
	local waterY = if remote then num(remote, "WaterY", 0) else 0
	if math.abs(ray.Direction.Y) > 1e-3 then
		local t = (waterY - ray.Origin.Y) / ray.Direction.Y
		if t > 0 and t < 600 then
			return ray.Origin + ray.Direction * t
		end
	end
	return ray.Origin + ray.Direction * 300
end

-- launch direction (lower arc) that lands a shot of this speed and gravity on the target point
local function ballistic(from: Vector3, to: Vector3, speed: number, gravity: number): Vector3
	local d = to - from
	local flat = Vector3.new(d.X, 0, d.Z)
	local x = flat.Magnitude
	if x < 0.5 then
		return if d.Magnitude > 0.01 then d.Unit else Vector3.yAxis
	end
	local y = d.Y
	local v2 = speed * speed
	local root = v2 * v2 - gravity * (gravity * x * x + 2 * y * v2)
	local angle = if root >= 0 then math.atan((v2 - math.sqrt(root)) / (gravity * x)) else math.rad(45)
	return flat.Unit * math.cos(angle) + Vector3.yAxis * math.sin(angle)
end

-- the cannon this player sits at: its barrel pivot (looks along the bore) and its ship
local function currentGun(): (BasePart?, Instance?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not seat or seat.Name ~= "GunSeat" then
		return nil, nil
	end
	local index = seat:GetAttribute("NavalGun")
	local ship = seat.Parent
	if type(index) ~= "number" or not ship then
		return nil, nil
	end
	local gun = ship:FindFirstChild("Cannon" .. index)
	local pivot = gun and gun:FindFirstChild("Pivot")
	if pivot and pivot:IsA("BasePart") then
		return pivot, ship
	end
	return nil, nil
end

-- ===== the landing marker =====
local marker: BasePart? = nil
local function setMarker(pos: Vector3?, ready: boolean)
	if pos then
		if not marker then
			local m = Instance.new("Part")
			m.Name = "NavalAimMarker"
			m.Shape = Enum.PartType.Cylinder
			m.Size = Vector3.new(0.3, 6, 6)
			m.Material = Enum.Material.Neon
			m.Transparency = 0.35
			m.Anchored = true
			m.CanCollide = false
			m.CanQuery = false
			m.CanTouch = false
			m.CastShadow = false
			m.Parent = workspace.CurrentCamera
			marker = m
		end
		local m = marker :: BasePart
		m.Color = if ready then Color3.fromRGB(255, 80, 60) else Color3.fromRGB(150, 150, 150)
		m.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	elseif marker then
		marker:Destroy()
		marker = nil
	end
end

-- where a shot fired now would come down (same simple physics as the server)
local function predictLanding(from: Vector3, dir: Vector3, remote: RemoteEvent, ownShip: Instance?): Vector3?
	local speed = num(remote, "CannonSpeed", 130)
	local gravity = num(remote, "CannonGravity", 70)
	local waterY = num(remote, "WaterY", 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = {}
	for _, item in ipairs({ player.Character, ownShip, marker } :: { Instance? }) do
		if item then
			table.insert(skip, item)
		end
	end
	params.FilterDescendantsInstances = skip
	params.IgnoreWater = true
	local pos = from
	local vel = dir * speed
	local dt = 1 / 20
	for _ = 1, 100 do
		local newVel = vel - Vector3.new(0, gravity * dt, 0)
		local delta = (vel + newVel) * 0.5 * dt
		local hit = workspace:Raycast(pos, delta, params)
		if hit then
			return hit.Position
		end
		pos += delta
		vel = newVel
		if pos.Y <= waterY then
			return Vector3.new(pos.X, waterY + 0.2, pos.Z)
		end
	end
	return nil
end

-- ===== the hint line =====
local gui: ScreenGui? = nil
local label: TextLabel? = nil
local function setHint(text: string?)
	if text then
		if not gui then
			local g = Instance.new("ScreenGui")
			g.Name = "NavalCombatHint"
			g.ResetOnSpawn = false
			local l = Instance.new("TextLabel")
			l.AnchorPoint = Vector2.new(0.5, 1)
			l.Position = UDim2.new(0.5, 0, 1, -110)
			l.Size = UDim2.fromOffset(520, 34)
			l.BackgroundColor3 = Color3.fromRGB(15, 30, 55)
			l.BackgroundTransparency = 0.25
			l.TextColor3 = Color3.fromRGB(255, 225, 140)
			l.Font = Enum.Font.GothamBold
			l.TextScaled = true
			l.Parent = g
			g.Parent = player:WaitForChild("PlayerGui")
			gui = g
			label = l
		end
		if label and label.Text ~= text then
			label.Text = text
		end
	elseif gui then
		gui:Destroy()
		gui = nil
		label = nil
	end
end

-- ===== the sword =====
-- The server gives the sword (character attribute NavalSword) and pulls its grip toward the attachment
-- PD_WeaponTarget on the HumanoidRootPart. This script moves that target, in the root's own space: the target's
-- position is the hand, its +Y axis is the blade.
type Key = { t: number, hand: Vector3, blade: Vector3 }

local GUARD: Key = { t = 0, hand = Vector3.new(1.25, 0.1, -1.2), blade = Vector3.new(-0.25, 0.85, -0.45) }
-- three cuts, used in turn: right to left, left to right, straight down
local CUTS: { { Key } } = {
	{
		{ t = 0.14, hand = Vector3.new(2.1, 1.3, 0.1), blade = Vector3.new(0.75, 0.6, 0.35) },
		{ t = 0.3, hand = Vector3.new(-0.9, 0.3, -2.1), blade = Vector3.new(-0.85, 0.1, -0.55) },
		{ t = 0.42, hand = Vector3.new(-1.1, 0.1, -1.7), blade = Vector3.new(-0.9, 0, -0.3) },
	},
	{
		{ t = 0.14, hand = Vector3.new(-0.7, 1.2, -0.9), blade = Vector3.new(-0.8, 0.6, 0.1) },
		{ t = 0.3, hand = Vector3.new(2.1, 0.4, -1.6), blade = Vector3.new(0.85, 0.1, -0.55) },
		{ t = 0.42, hand = Vector3.new(2.2, 0.2, -1.1), blade = Vector3.new(0.9, 0, -0.2) },
	},
	{
		{ t = 0.16, hand = Vector3.new(1.2, 2.3, 0.2), blade = Vector3.new(0, 0.7, 0.7) },
		{ t = 0.3, hand = Vector3.new(0.8, -0.3, -2.1), blade = Vector3.new(0, -0.35, -0.95) },
		{ t = 0.42, hand = Vector3.new(0.8, -0.5, -1.8), blade = Vector3.new(0, -0.5, -0.85) },
	},
}
local CUT_TIME = 0.62 -- seconds from the click until the hand is back on guard
local cutStart: number? = nil
local cutIndex = 0

local function bladeFrame(hand: Vector3, blade: Vector3): CFrame
	local up = blade.Unit
	local right = up:Cross(Vector3.zAxis)
	if right.Magnitude < 0.05 then
		right = up:Cross(Vector3.xAxis)
	end
	return CFrame.fromMatrix(hand, right.Unit, up)
end

local function swordTarget(): Attachment?
	local character = player.Character
	if not character or character:GetAttribute("NavalSword") ~= true then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local target = root and root:FindFirstChild("PD_WeaponTarget")
	return if target and target:IsA("Attachment") then target else nil
end

local function driveSword(now: number)
	local target = swordTarget()
	if not target then
		cutStart = nil
		return
	end
	local hand, blade = GUARD.hand, GUARD.blade
	local start = cutStart
	if start then
		local t = now - start
		if t >= CUT_TIME then
			cutStart = nil
		else
			local keys = CUTS[cutIndex]
			local from: Key = GUARD
			local to: Key = { t = CUT_TIME, hand = GUARD.hand, blade = GUARD.blade }
			for _, key in ipairs(keys) do
				if t < key.t then
					to = key
					break
				end
				from = key
			end
			local k = math.clamp((t - from.t) / math.max(to.t - from.t, 0.01), 0, 1)
			k = k * k * (3 - 2 * k)
			hand = from.hand:Lerp(to.hand, k)
			blade = from.blade:Lerp(to.blade, k)
		end
	end
	-- a slow breathing sway on guard, so the blade is never dead still
	if not cutStart then
		hand += Vector3.new(0, math.sin(now * 2.2) * 0.06, 0)
	end
	target.CFrame = bladeFrame(hand, blade)
end

local function slash(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local now = os.clock()
	if cutStart and now - cutStart < CUT_TIME * 0.75 then
		return Enum.ContextActionResult.Sink
	end
	cutStart = now
	cutIndex = cutIndex % #CUTS + 1
	-- face the way the camera looks, so the cut goes where the player is looking
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local camera = workspace.CurrentCamera
	if root and root:IsA("BasePart") and humanoid and camera then
		local state2 = humanoid:GetState()
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if
			flat.Magnitude > 0.1
			and state2 ~= Enum.HumanoidStateType.Climbing
			and state2 ~= Enum.HumanoidStateType.Swimming
		then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
		end
	end
	return Enum.ContextActionResult.Sink
end

-- ===== input =====
local function fire(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = getRemote()
	if remote then
		remote:FireServer("Fire")
	end
	return Enum.ContextActionResult.Sink
end

local fireBound = false
local slashBound = false
local function setBindings(gunner: boolean, armed: boolean)
	if gunner and not fireBound then
		ContextActionService:BindAction(FIRE_ACTION, fire, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
		ContextActionService:SetTitle(FIRE_ACTION, "Fire")
		fireBound = true
	elseif not gunner and fireBound then
		ContextActionService:UnbindAction(FIRE_ACTION)
		fireBound = false
	end
	if armed and not slashBound then
		ContextActionService:BindAction(
			SLASH_ACTION,
			slash,
			true,
			Enum.UserInputType.MouseButton1,
			Enum.KeyCode.ButtonR2
		)
		ContextActionService:SetTitle(SLASH_ACTION, "Slash")
		slashBound = true
	elseif not armed and slashBound then
		ContextActionService:UnbindAction(SLASH_ACTION)
		slashBound = false
	end
end

-- prompts: only this ship's holes can be patched
-- (Enabled set here stays on this client; the server still checks every prompt use)
local nextPromptCheck = 0
local function updatePrompts(now: number)
	if now < nextPromptCheck then
		return
	end
	nextPromptCheck = now + 0.3
	local battle = battleFolder()
	if not battle then
		return
	end
	local myShip = player:GetAttribute("NavalShip")
	for _, ship in ipairs(battle:GetChildren()) do
		local index = ship:GetAttribute("NavalShip")
		if index ~= nil then
			for _, d in ipairs(ship:GetDescendants()) do
				if d:IsA("ProximityPrompt") and d.Name == "PatchPrompt" then
					d.Enabled = index == myShip
				end
			end
		end
	end
end

-- ===== the whirlpool and the kraken (looks only) =====
type Ring = { model: Model, base: CFrame, spin: number }
type Limb = { parts: { BasePart }, base: Vector3, angle: number, segLen: number, phase: number }

local scenery: Instance? = nil
local rings: { Ring } = {}
local limbs: { Limb } = {}
local sceneCenter = Vector3.zero
local nextSceneCheck = 0

local krakenModel: Instance? = nil
local function findScenery(now: number)
	if now < nextSceneCheck then
		return
	end
	nextSceneCheck = now + 1
	local battle = battleFolder()
	if battle == scenery then
		-- the same battle: pick up a whirlpool or kraken that arrived after the folder did
		if not battle or (#rings > 0 and #limbs > 0) then
			return
		end
	end
	scenery = battle
	table.clear(rings)
	table.clear(limbs)
	if not battle then
		return
	end
	local pool = battle:FindFirstChild("Whirlpool")
	if pool then
		local c = pool:GetAttribute("Center")
		if typeof(c) == "Vector3" then
			sceneCenter = c
		end
		for _, child in ipairs(pool:GetChildren()) do
			local spin = child:GetAttribute("Spin")
			if child:IsA("Model") and type(spin) == "number" then
				table.insert(rings, { model = child, base = child:GetPivot(), spin = spin })
			end
		end
	end
	local beast = battle:FindFirstChild("Kraken")
	krakenModel = beast
	if beast then
		for _, child in ipairs(beast:GetChildren()) do
			local base = child:GetAttribute("Base")
			local angle = child:GetAttribute("Angle")
			local segLen = child:GetAttribute("SegLen")
			local phase = child:GetAttribute("Phase")
			if
				child:IsA("Model")
				and typeof(base) == "Vector3"
				and type(angle) == "number"
				and type(segLen) == "number"
				and type(phase) == "number"
			then
				local parts: { BasePart } = {}
				for i = 1, 40 do
					local p = child:FindFirstChild("S" .. i)
					if not (p and p:IsA("BasePart")) then
						break
					end
					parts[i] = p
				end
				if #parts > 0 then
					table.insert(limbs, { parts = parts, base = base, angle = angle, segLen = segLen, phase = phase })
				end
			end
		end
	end
end

local ringZero: number? = nil
local function animateScenery(now: number)
	findScenery(now)
	if #rings == 0 and #limbs == 0 then
		ringZero = nil
		return
	end
	local zero = ringZero or now
	ringZero = zero
	local centre = CFrame.new(sceneCenter)
	for _, ring in ipairs(rings) do
		if ring.model.Parent then
			-- the water turns the way the ships sail (x toward z)
			ring.model:PivotTo(centre * CFrame.Angles(0, -ring.spin * (now - zero), 0) * centre:Inverse() * ring.base)
		end
	end
	local t = workspace:GetServerTimeNow()
	-- during its entrance the kraken (and the roots of its arms) is lower or higher than at rest
	local riseValue = krakenModel and krakenModel:GetAttribute("Rise")
	local lift = Vector3.new(0, if type(riseValue) == "number" then riseValue else 0, 0)
	for _, limb in ipairs(limbs) do
		if limb.parts[1].Parent then
			local frames = KrakenPose.sway(limb.base + lift, limb.angle, #limb.parts, limb.segLen, limb.phase, t)
			for i, part in ipairs(limb.parts) do
				part.CFrame = frames[i]
			end
		end
	end
end

-- The kraken's entrance: while the server marks the model "Emerging", the camera stands over the water beside
-- the player's own ship and looks at the pit (the enemy ship is behind the beast).
local introCamera = false
local function entranceCamera()
	local camera = workspace.CurrentCamera
	local beast = krakenModel
	local emerging = beast ~= nil and beast.Parent ~= nil and beast:GetAttribute("Emerging") == true
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local centre = beast and beast:GetAttribute("Center")
	if emerging and camera and root and root:IsA("BasePart") and typeof(centre) == "Vector3" then
		local flat = Vector3.new(root.Position.X - centre.X, 0, root.Position.Z - centre.Z)
		if flat.Magnitude > 40 then
			introCamera = true
			camera.CameraType = Enum.CameraType.Scriptable
			local eye = centre + flat.Unit * (flat.Magnitude - 24) + Vector3.new(0, 15, 0)
			camera.CFrame = CFrame.lookAt(eye, centre + Vector3.new(0, 9, 0))
			return
		end
	end
	if introCamera then
		introCamera = false
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
end

-- ===== per frame =====
local lastAim = 0
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	animateScenery(now)
	entranceCamera()

	local role = player:GetAttribute("NavalRole")
	if type(role) ~= "string" then
		setBindings(false, false)
		setHint(nil)
		setMarker(nil, false)
		cutStart = nil
		return
	end
	local remote = getRemote()
	local pivot, ship = currentGun()
	local armed = swordTarget() ~= nil
	setBindings(pivot ~= nil, armed and pivot == nil)
	updatePrompts(now)
	driveSword(now)

	if pivot and remote then
		local loaded = player:GetAttribute("NavalLoaded") == true
		local reloadEnd = player:GetAttribute("NavalReloadEnd")
		if loaded then
			setHint("LOADED: point the cannon, then click to fire")
		elseif type(reloadEnd) == "number" then
			setHint(
				string.format(
					"Reloading: swab, charge, ram, ball... %ds",
					math.max(0, math.ceil(reloadEnd - workspace:GetServerTimeNow()))
				)
			)
		else
			setHint("Cannon: point with the mouse, click to fire")
		end
		local look = pivot.CFrame.LookVector
		local muzzle = pivot.Position + look * num(remote, "MuzzleLength", 4.2)
		-- tell the server where to turn the cannon
		if now - lastAim >= 1 / AIM_RATE then
			lastAim = now
			local target = aimPoint(ship)
			if target then
				remote:FireServer(
					"Aim",
					ballistic(muzzle, target, num(remote, "CannonSpeed", 130), num(remote, "CannonGravity", 70))
				)
			end
		end
		setMarker(predictLanding(muzzle, look, remote, ship), loaded)
	else
		setMarker(nil, false)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if seat and seat:IsA("VehicleSeat") then
			setHint("Helm: W/S faster or slower round the whirlpool, A out, D in. Keep clear of the centre!")
		elseif armed then
			setHint("Sword: click to slash. Sit at a cannon to fire it. Do not fall in!")
		else
			setHint(nil)
		end
	end
end)

-- ===== effects (sent by the server) =====
local SOUNDS: { [string]: { id: string, volume: number, range: number, pitch: number } } = {
	Boom = { id = "rbxasset://sounds/Rocket shot.wav", volume = 1, range = 400, pitch = 0.6 },
	Splash = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.8, range = 250, pitch = 0.8 },
	Crack = { id = "rbxasset://sounds/collide.wav", volume = 1, range = 300, pitch = 0.7 },
	Hit = { id = "rbxasset://sounds/snap.mp3", volume = 0.9, range = 200, pitch = 0.9 },
	Slash = { id = "rbxasset://sounds/swordslash.wav", volume = 0.8, range = 120, pitch = 1 },
	Crunch = { id = "rbxasset://sounds/snap.mp3", volume = 2, range = 600, pitch = 0.45 },
	Roar = { id = "rbxasset://sounds/HalloweenGhost.wav", volume = 1.6, range = 700, pitch = 0.5 },
	Thunder = { id = "rbxasset://sounds/HalloweenThunder.wav", volume = 1, range = 900, pitch = 1 },
}

local function holderAt(pos: Vector3, life: number): Part
	local holder = Instance.new("Part")
	holder.Name = "NavalFX"
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(pos)
	holder.Parent = workspace.CurrentCamera
	Debris:AddItem(holder, life)
	return holder
end

local function playSound(kind: string, pos: Vector3)
	local def = SOUNDS[kind]
	if not def then
		return
	end
	local holder = holderAt(pos, 5)
	local sound = Instance.new("Sound")
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitch * (0.92 + math.random() * 0.16)
	sound.RollOffMaxDistance = def.range
	sound.RollOffMinDistance = 25
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.Parent = holder
	sound:Play()
end

local function burst(
	pos: Vector3,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	up: boolean,
	toward: Vector3?
)
	local holder = holderAt(pos, 2.5)
	if toward and toward.Magnitude > 0.1 then
		-- the emitter's top face looks along `toward`
		holder.CFrame = CFrame.lookAt(pos, pos + toward) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(size, size * 0.3)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(0.5, 1.2)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = if up or toward then Vector2.new(22, 22) else Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, if up then -40 else -8, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = holder
	e:Emit(count)
end

local function flash(pos: Vector3, color: Color3, brightness: number, range: number)
	local holder = holderAt(pos, 0.2)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Parent = holder
end

local function onEffect(kind: any, pos: any, extra: any)
	if type(kind) ~= "string" or typeof(pos) ~= "Vector3" then
		return
	end
	playSound(kind, pos)
	if kind == "Splash" then
		burst(pos, Color3.fromRGB(220, 240, 255), 30, 34, 1.8, true)
	elseif kind == "Boom" then
		local dir = if typeof(extra) == "Vector3" then extra else nil
		burst(pos, Color3.fromRGB(255, 190, 90), 10, 40, 1.4, false, dir)
		burst(pos, Color3.fromRGB(190, 190, 190), 22, 16, 3, false, dir)
		flash(pos, Color3.fromRGB(255, 180, 80), 6, 28)
	elseif kind == "Crack" then
		burst(pos, Color3.fromRGB(120, 84, 48), 22, 22, 0.9, false)
	elseif kind == "Hit" then
		burst(pos, Color3.fromRGB(255, 230, 120), 12, 14, 0.7, false)
	elseif kind == "Slash" then
		burst(pos, Color3.fromRGB(240, 240, 255), 8, 10, 0.5, false)
	elseif kind == "Crunch" then
		burst(pos, Color3.fromRGB(170, 20, 30), 26, 26, 1.3, true)
	end
end

local hooked = false
local function hookRemote()
	local remote = getRemote()
	if remote and not hooked then
		hooked = true
		remote.OnClientEvent:Connect(onEffect)
	end
end
hookRemote()
if not hooked then
	ReplicatedStorage.ChildAdded:Connect(function(child)
		if child.Name == REMOTE_NAME then
			hookRemote()
		end
	end)
end
