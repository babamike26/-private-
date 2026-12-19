--!strict
-- NavalCombatClient (LocalScript in StarterPlayerScripts)
-- Naval Battle controls and effects. The controls are active only while the server gives this player a crew role
-- (player attribute "NavalRole"); the script does nothing in every other mini game.
--   Gunner (seated at a cannon): the cannon turns toward where you point (mouse; screen centre on a phone or
--     controller) at its own swivel speed. A faint arc shows the path the shot would take right now, and a
--     marker shows where it would land. Click, tap Fire or press R2 to fire. Your character then gets up and
--     reloads (10 s; the server walks it through the drill) and sits down again.
--   Hull breaches on your own ship show a "Patch the hole" prompt (hold F).
-- The server checks and decides everything; this script sends an aim direction and a fire request, and shows
-- effects.
-- It also animates two things on every client so they cost no network traffic: the whirlpool's foam rings
-- (attribute Spin) and the kraken's idle tentacles (ReplicatedStorage.NavalKrakenPose).
-- Sound and feel: Creator Store sounds for every effect, looped waves and a whirlpool roar during the battle, and
-- a camera shake on cannon fire, hits, kraken attacks and thunder (stronger when closer).

local ContentProvider = game:GetService("ContentProvider")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local KrakenPose = require(ReplicatedStorage:WaitForChild("NavalKrakenPose"))

local REMOTE_NAME = "NavalCombat"
local FIRE_ACTION = "NavalFire"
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

local sharedParams = RaycastParams.new()
sharedParams.FilterType = Enum.RaycastFilterType.Exclude
sharedParams.IgnoreWater = true
local paramsCharacter: Instance? = nil
local paramsShip: Instance? = nil
local function castParams(ownShip: Instance?): RaycastParams
	local character = player.Character
	if character ~= paramsCharacter or ownShip ~= paramsShip then
		paramsCharacter = character
		paramsShip = ownShip
		local skip: { Instance } = {}
		for _, item in ipairs({ character, ownShip } :: { Instance? }) do
			if item then
				table.insert(skip, item)
			end
		end
		sharedParams.FilterDescendantsInstances = skip
	end
	return sharedParams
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
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, castParams(ownShip))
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
local MARKER_HOLD = 3 -- seconds the marker stays after a shot
local MARKER_BASE = 0.35
local marker: BasePart? = nil
local lastLanding: Vector3? = nil
local heldLanding: Vector3? = nil
local heldStart = 0
local pendingLanding: Vector3? = nil
local pendingAt = 0
player:GetAttributeChangedSignal("NavalLoaded"):Connect(function()
	if player:GetAttribute("NavalLoaded") ~= true and pendingLanding and os.clock() - pendingAt < 1 then
		heldLanding = pendingLanding
		heldStart = os.clock()
	end
	pendingLanding = nil
end)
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
		m.Transparency = MARKER_BASE
		m.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	elseif marker then
		marker:Destroy()
		marker = nil
	end
end

local function holdingMarker(now: number): boolean
	return heldLanding ~= nil and now - heldStart < MARKER_HOLD
end

local function showHeldMarker(now: number)
	if heldLanding and now - heldStart < MARKER_HOLD then
		setMarker(heldLanding, true)
		if marker then
			marker.Transparency = MARKER_BASE + (1 - MARKER_BASE) * ((now - heldStart) / MARKER_HOLD)
		end
	else
		heldLanding = nil
		setMarker(nil, false)
	end
end

-- ===== the shot's arc =====
-- a row of thin, see-through rods along the path (a pool of parts, made once and moved)
local ARC_MAX = 48
local arcParts: { BasePart } = {}
local arcShown = 0
local function setArc(points: { Vector3 }?, ready: boolean)
	local count = if points then math.min(#points - 1, ARC_MAX) else 0
	for i = 1, count do
		local part = arcParts[i]
		if not part then
			local p = Instance.new("Part")
			p.Name = "NavalAimArc"
			p.Shape = Enum.PartType.Cylinder
			p.Material = Enum.Material.Neon
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Parent = workspace.CurrentCamera
			arcParts[i] = p
			part = p
		end
		local a, b = (points :: { Vector3 })[i], (points :: { Vector3 })[i + 1]
		local length = (b - a).Magnitude
		-- fades out toward the far end, so the marker stays the clear thing to look at
		part.Transparency = 0.55 + 0.3 * (i / math.max(count, 1))
		part.Color = if ready then Color3.fromRGB(255, 120, 80) else Color3.fromRGB(170, 170, 170)
		part.Size = Vector3.new(math.max(length, 0.05), 0.35, 0.35)
		if length > 1e-3 then
			part.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0)
		end
	end
	for i = count + 1, arcShown do
		local part = arcParts[i]
		if part then
			part.Transparency = 1
		end
	end
	arcShown = count
end

-- where a shot fired now would come down, and the path it takes (same simple physics as the server)
local function predictLanding(
	from: Vector3,
	dir: Vector3,
	remote: RemoteEvent,
	ownShip: Instance?
): (Vector3?, { Vector3 })
	local speed = num(remote, "CannonSpeed", 130)
	local gravity = num(remote, "CannonGravity", 70)
	local waterY = num(remote, "WaterY", 0)
	local params = castParams(ownShip)
	local pos = from
	local vel = dir * speed
	local dt = 1 / 30
	local path: { Vector3 } = { from }
	for _ = 1, 150 do
		local newVel = vel - Vector3.new(0, gravity * dt, 0)
		local delta = (vel + newVel) * 0.5 * dt
		local hit = workspace:Raycast(pos, delta, params)
		if hit then
			table.insert(path, hit.Position)
			return hit.Position, path
		end
		pos += delta
		vel = newVel
		if pos.Y <= waterY then
			local landing = Vector3.new(pos.X, waterY + 0.2, pos.Z)
			table.insert(path, landing)
			return landing, path
		end
		table.insert(path, pos)
	end
	return nil, path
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

-- ===== input =====
local function fire(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = getRemote()
	if remote then
		if lastLanding and player:GetAttribute("NavalLoaded") == true then
			pendingLanding = lastLanding
			pendingAt = os.clock()
		end
		remote:FireServer("Fire")
	end
	return Enum.ContextActionResult.Sink
end

local fireBound = false
local function setBindings(gunner: boolean)
	if gunner and not fireBound then
		ContextActionService:BindAction(FIRE_ACTION, fire, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
		ContextActionService:SetTitle(FIRE_ACTION, "Fire")
		fireBound = true
	elseif not gunner and fireBound then
		ContextActionService:UnbindAction(FIRE_ACTION)
		fireBound = false
	end
end

-- prompts: only this ship's holes can be patched
-- (Enabled set here stays on this client; the server still checks every prompt use)
local nextPromptCheck = 0
local promptBattle: Instance? = nil
local promptList: { ProximityPrompt } = {}
local promptConns: { RBXScriptConnection } = {}
local function watchPrompts(battle: Instance?)
	if battle == promptBattle then
		return
	end
	for _, c in ipairs(promptConns) do
		c:Disconnect()
	end
	table.clear(promptConns)
	table.clear(promptList)
	promptBattle = battle
	if not battle then
		return
	end
	for _, d in ipairs(battle:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Name == "PatchPrompt" then
			table.insert(promptList, d)
		end
	end
	table.insert(
		promptConns,
		battle.DescendantAdded:Connect(function(d)
			if d:IsA("ProximityPrompt") and d.Name == "PatchPrompt" then
				table.insert(promptList, d)
			end
		end)
	)
	table.insert(
		promptConns,
		battle.DescendantRemoving:Connect(function(d)
			local i = table.find(promptList, d :: any)
			if i then
				table.remove(promptList, i)
			end
		end)
	)
end

local function updatePrompts(now: number)
	if now < nextPromptCheck then
		return
	end
	nextPromptCheck = now + 0.3
	local battle = battleFolder()
	watchPrompts(battle)
	if not battle then
		return
	end
	local myShip = player:GetAttribute("NavalShip")
	for _, prompt in ipairs(promptList) do
		local ship = prompt.Parent
		while ship and ship.Parent ~= battle do
			ship = ship.Parent
		end
		if ship then
			local index = ship:GetAttribute("NavalShip")
			if index ~= nil then
				prompt.Enabled = index == myShip
			end
		end
	end
end

-- ===== the whirlpool and the kraken (looks only) =====
type Ring = { model: Model, base: CFrame, spin: number }
type Limb = {
	parts: { BasePart },
	joints: { BasePart? }, -- the ball at the far end of each segment
	base: Vector3,
	angle: number,
	segLen: number,
	phase: number,
}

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
				local joints: { BasePart? } = {}
				for i = 1, 40 do
					local p = child:FindFirstChild("S" .. i)
					if not (p and p:IsA("BasePart")) then
						break
					end
					parts[i] = p
					local j = child:FindFirstChild("J" .. i)
					joints[i] = if j and j:IsA("BasePart") then j else nil
				end
				if #parts > 0 then
					table.insert(
						limbs,
						{ parts = parts, joints = joints, base = base, angle = angle, segLen = segLen, phase = phase }
					)
				end
			end
		end
	end
end

local bulkParts: { BasePart } = {}
local bulkFrames: { CFrame } = {}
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
	table.clear(bulkParts)
	table.clear(bulkFrames)
	for _, limb in ipairs(limbs) do
		if limb.parts[1].Parent then
			local frames = KrakenPose.sway(limb.base + lift, limb.angle, #limb.parts, limb.segLen, limb.phase, t)
			local toEnd = CFrame.new(limb.segLen / 2, 0, 0)
			for i, part in ipairs(limb.parts) do
				table.insert(bulkParts, part)
				table.insert(bulkFrames, frames[i])
				local j = limb.joints[i]
				if j then
					table.insert(bulkParts, j)
					table.insert(bulkFrames, frames[i] * toEnd)
				end
			end
		end
	end
	if #bulkParts > 0 then
		workspace:BulkMoveTo(bulkParts, bulkFrames, Enum.BulkMoveMode.FireCFrameChanged)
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
local PREDICT_RATE = 20
local lastAim = 0
local lastPredict = 0
local predictLoaded = false
local cachedLanding: Vector3? = nil
local cachedPath: { Vector3 }? = nil
local livePath: { Vector3 } = {}
local function shipFrame(ship: Instance?): CFrame
	return if ship and ship:IsA("Model") then ship:GetPivot() else CFrame.identity
end
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	animateScenery(now)

	local role = player:GetAttribute("NavalRole")
	if type(role) ~= "string" then
		setBindings(false)
		setHint(nil)
		heldLanding = nil
		lastLanding = nil
		setMarker(nil, false)
		setArc(nil, false)
		return
	end
	local remote = getRemote()
	local pivot, ship = currentGun()
	setBindings(pivot ~= nil)
	updatePrompts(now)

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
		if now - lastPredict >= 1 / PREDICT_RATE or loaded ~= predictLoaded or not cachedPath then
			lastPredict = now
			predictLoaded = loaded
			local frame = shipFrame(ship)
			local landingNow, pathNow = predictLanding(muzzle, look, remote, ship)
			cachedLanding = if landingNow then frame:PointToObjectSpace(landingNow) else nil
			for i, point in ipairs(pathNow) do
				pathNow[i] = frame:PointToObjectSpace(point)
			end
			cachedPath = pathNow
		end
		local frame = shipFrame(ship)
		local landing = if cachedLanding then frame:PointToWorldSpace(cachedLanding) else nil
		table.clear(livePath)
		for i, point in ipairs(cachedPath :: { Vector3 }) do
			livePath[i] = frame:PointToWorldSpace(point)
		end
		local path = livePath
		lastLanding = landing
		if holdingMarker(now) then
			showHeldMarker(now)
		else
			setMarker(landing, loaded)
		end
		setArc(path, loaded)
	else
		lastLanding = nil
		cachedPath = nil
		showHeldMarker(now)
		setArc(nil, false)
		local reloadEnd = player:GetAttribute("NavalReloadEnd")
		if type(reloadEnd) == "number" then
			-- on your feet, working the gun (the server walks the character through the drill)
			setHint(
				string.format(
					"Reloading: swab, charge, ram, ball... %ds",
					math.max(0, math.ceil(reloadEnd - workspace:GetServerTimeNow()))
				)
			)
		else
			setHint("Sit at a cannon to fire it. Below deck: hold F at a leak to patch it. Do not fall in!")
		end
	end
end)

-- ===== effects (sent by the server) =====
-- Free Creator Store sounds (Roblox and the ProSoundEffect library that Roblox publishes).
local SOUNDS: { [string]: { id: string, volume: number, range: number, pitch: number } } = {
	Boom = { id = "rbxassetid://3149249837", volume = 1.3, range = 500, pitch = 0.9 }, -- "Cannon_Explode" (Roblox)
	Splash = { id = "rbxassetid://9120585530", volume = 0.9, range = 260, pitch = 1 }, -- "Water Splash Big ... 3"
	Crack = { id = "rbxassetid://9126242477", volume = 1.4, range = 350, pitch = 0.9 }, -- "Wood Crate Smash ... Splinter"
	Hit = { id = "rbxassetid://9125870973", volume = 1, range = 250, pitch = 1 }, -- "Rock Hitting Wood Crash Bangs"
	Crunch = { id = "rbxassetid://9126239755", volume = 2, range = 600, pitch = 0.8 }, -- "Wood Crack Thick Splintering"
	Roar = { id = "rbxassetid://9113980319", volume = 2, range = 800, pitch = 0.6 }, -- "Giant Crab Monster Roar Growl 1"
	Thunder = { id = "rbxassetid://9120016037", volume = 1.3, range = 2000, pitch = 1 }, -- "Thunder Cracks Big Rumbling"
}
-- looped ambience while a naval battle runs: the open sea everywhere, and the whirlpool's roar at its centre
local WAVES_SOUND = "rbxassetid://9112871350" -- "Ship Stern Wash 2" (ProSoundEffect)
local POOL_ROAR_SOUND = "rbxassetid://9114437912" -- "Fire Hose Constant Water Rushing 1", pitched down
local POOL_SWIRL_SOUND = "rbxassetid://9120673937" -- "Whirlpool Flowing 2"

-- load every sound once, so the first shot is not silent; report any sound that will not load
task.spawn(function()
	local preload: { Instance } = {}
	for _, id in ipairs({ WAVES_SOUND, POOL_ROAR_SOUND, POOL_SWIRL_SOUND }) do
		local s = Instance.new("Sound")
		s.SoundId = id
		table.insert(preload, s)
	end
	for _, def in pairs(SOUNDS) do
		local s = Instance.new("Sound")
		s.SoundId = def.id
		table.insert(preload, s)
	end
	ContentProvider:PreloadAsync(preload, function(id: string, status: Enum.AssetFetchStatus)
		if status ~= Enum.AssetFetchStatus.Success then
			warn("[NavalSound] could not load " .. id .. ": " .. status.Name)
		end
	end)
	for _, s in ipairs(preload) do
		s:Destroy()
	end
end)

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
	local holder = holderAt(pos, 10)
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

-- ===== camera shake =====
-- Each effect adds "trauma" (0..1), less the farther it is from your character; the camera shakes by trauma
-- squared and the trauma fades. Only cannon fire, hits, kraken attacks and thunder shake the camera.
local SHAKES: { [string]: { amount: number, range: number? } } = {
	Boom = { amount = 0.35, range = 90 },
	Crack = { amount = 0.55, range = 80 },
	Hit = { amount = 0.25, range = 50 },
	Crunch = { amount = 0.85, range = 160 },
	Roar = { amount = 0.4, range = 260 },
	Thunder = { amount = 0.2 }, -- the storm is overhead: the same for everyone
}
local SHAKE_DECAY = 1.4 -- trauma lost per second
local SHAKE_ANGLE = math.rad(2.2) -- the largest tilt, at full trauma
local SHAKE_MOVE = 0.5 -- studs, at full trauma
local trauma = 0

local function addShake(kind: string, pos: Vector3)
	local def = SHAKES[kind]
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not def or not (root and root:IsA("BasePart")) then
		return
	end
	local amount = def.amount
	if def.range then
		amount *= math.clamp(1 - (root.Position - pos).Magnitude / def.range, 0, 1)
	end
	trauma = math.min(1, trauma + amount)
end

local function applyShake(dt: number)
	if trauma <= 0 then
		return
	end
	local camera = workspace.CurrentCamera
	if camera then
		local s = trauma * trauma
		local t = os.clock() * 18
		camera.CFrame = camera.CFrame
			* CFrame.new(math.noise(t, 1.3) * SHAKE_MOVE * s, math.noise(t, 2.7) * SHAKE_MOVE * s, 0)
			* CFrame.Angles(
				math.noise(t, 4.1) * SHAKE_ANGLE * s,
				math.noise(t, 5.9) * SHAKE_ANGLE * s,
				math.noise(t, 7.3) * SHAKE_ANGLE * s
			)
	end
	trauma = math.max(0, trauma - SHAKE_DECAY * dt)
end

-- ===== ambience =====
-- Looped sounds while a naval battle exists: waves everywhere (not positional), and at the whirlpool's centre a
-- deep roar and a swirl that grow louder as you get closer (positional, so Roblox fades them with distance).
local ambience: { Instance } = {}
local ambiencePool = false

local function loop(id: string, volume: number, pitch: number, parent: Instance, minRange: number?, maxRange: number?)
	local sound = Instance.new("Sound")
	sound.Name = "NavalAmbience"
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	if minRange and maxRange then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = minRange
		sound.RollOffMaxDistance = maxRange
	end
	sound.Parent = parent
	sound:Play()
	table.insert(ambience, sound)
end

local function stopAmbience()
	for _, item in ipairs(ambience) do
		item:Destroy()
	end
	table.clear(ambience)
	ambiencePool = false
end

local function updateAmbience()
	if not scenery then
		if #ambience > 0 then
			stopAmbience()
		end
		return
	end
	if ambiencePool and not (rings[1] and rings[1].model.Parent) then
		-- the whirlpool is gone (the round drained it): drop its sounds, the waves start again below
		stopAmbience()
	end
	if #ambience == 0 then
		loop(WAVES_SOUND, 0.45, 1, SoundService)
	end
	if not ambiencePool and #rings > 0 then
		ambiencePool = true
		local holder = Instance.new("Part")
		holder.Name = "NavalAmbience"
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Size = Vector3.one * 0.2
		holder.CFrame = CFrame.new(sceneCenter)
		holder.Parent = workspace.CurrentCamera
		table.insert(ambience, holder)
		loop(POOL_ROAR_SOUND, 1.6, 0.45, holder, 40, 420)
		loop(POOL_SWIRL_SOUND, 1.2, 0.75, holder, 30, 260)
	end
end

-- after the default camera has moved: the kraken's entrance view, then the shake
RunService:BindToRenderStep("NavalCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	entranceCamera()
	applyShake(dt)
	updateAmbience()
end)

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

-- a slow, rolling puff of smoke or dust that hangs for a moment
local function smoke(pos: Vector3, color: Color3, count: number, size: number, life: number, toward: Vector3?)
	local holder = holderAt(pos, life + 1)
	if toward and toward.Magnitude > 0.1 then
		holder.CFrame = CFrame.lookAt(pos, pos + toward) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.25))
	e.Size = NumberSequence.new(size * 0.4, size)
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.4, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(3, 11)
	e.Drag = 3
	e.SpreadAngle = if toward then Vector2.new(35, 35) else Vector2.new(180, 180)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Acceleration = Vector3.new(0, 3, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = holder
	e:Emit(count)
end

-- wood splinters thrown out of a hit: small real parts that tumble, fall and vanish (this client only)
local SPLINTER_COLORS = { Color3.fromRGB(150, 110, 66), Color3.fromRGB(110, 74, 42), Color3.fromRGB(196, 160, 110) }
local function splinters(pos: Vector3, dir: Vector3?, count: number)
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - pos).Magnitude > 350 then
		return -- too far away to see
	end
	local along = if dir and dir.Magnitude > 0.1 then dir.Unit else Vector3.yAxis
	for _ = 1, count do
		local p = Instance.new("Part")
		p.Name = "NavalSplinter"
		p.Size = Vector3.new(0.18 + math.random() * 0.2, 0.18 + math.random() * 0.2, 0.7 + math.random() * 1.5)
		p.Color = SPLINTER_COLORS[math.random(1, #SPLINTER_COLORS)]
		p.Material = Enum.Material.Wood
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		-- most fly on the way the ball was going (into the ship), some spray back out of the hole
		local spread = Vector3.new(math.random() - 0.5, math.random() * 0.9, math.random() - 0.5) * 34
		local forward = along * (if math.random() < 0.7 then 1 else -0.6) * (12 + math.random() * 30)
		p.AssemblyLinearVelocity = forward + spread
		p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 40
		p.Parent = camera
		Debris:AddItem(p, 1.4 + math.random() * 0.8)
	end
end

local function flash(pos: Vector3, color: Color3, brightness: number, range: number)
	local holder = holderAt(pos, 0.2)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Parent = holder
end

local HIT_TEXT: { [string]: string } = {
	hull = "HIT!",
	mast = "MAST HIT!",
	gun = "CANNON WRECKED!",
	crew = "MAN OVERBOARD!",
}
local HIT_SHOW = 1.2
local hitGui: ScreenGui? = nil
local hitLabel: TextLabel? = nil
local hitScale: UIScale? = nil
local hitToken = 0

local function showHit(what: any)
	local text = if type(what) == "string" then HIT_TEXT[what] else nil
	if not text then
		return
	end
	if not hitGui then
		local g = Instance.new("ScreenGui")
		g.Name = "NavalHitConfirm"
		g.ResetOnSpawn = false
		g.IgnoreGuiInset = true
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, 0.4)
		l.Size = UDim2.fromOffset(460, 60)
		l.BackgroundTransparency = 1
		l.TextColor3 = Color3.fromRGB(255, 225, 140)
		l.TextStrokeTransparency = 0.3
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		local scale = Instance.new("UIScale")
		scale.Parent = l
		l.Parent = g
		g.Parent = player:WaitForChild("PlayerGui")
		hitGui = g
		hitLabel = l
		hitScale = scale
	end
	local l, scale = hitLabel :: TextLabel, hitScale :: UIScale
	hitToken += 1
	local token = hitToken
	l.Text = text
	l.Visible = true
	scale.Scale = 1.6
	TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	local camera = workspace.CurrentCamera
	if camera then
		playSound("Hit", camera.CFrame.Position)
	end
	task.delay(HIT_SHOW, function()
		if token == hitToken then
			l.Visible = false
		end
	end)
end

local function onEffect(kind: any, pos: any, extra: any)
	if type(kind) ~= "string" or typeof(pos) ~= "Vector3" then
		return
	end
	if kind == "HitConfirm" then
		showHit(extra)
		return
	end
	playSound(kind, pos)
	addShake(kind, pos)
	if kind == "Splash" then
		burst(pos, Color3.fromRGB(220, 240, 255), 30, 34, 1.8, true)
	elseif kind == "Boom" then
		local dir = if typeof(extra) == "Vector3" then extra else nil
		burst(pos, Color3.fromRGB(255, 190, 90), 10, 40, 1.4, false, dir)
		smoke(pos, Color3.fromRGB(205, 205, 205), 16, 7, 2.4, dir)
		flash(pos, Color3.fromRGB(255, 180, 80), 6, 28)
	elseif kind == "Crack" then
		-- a hit on wood: a flash of sparks, a spray of chips, flying splinters, then smoke and dust that hang
		local dir = if typeof(extra) == "Vector3" then extra else nil
		burst(pos, Color3.fromRGB(255, 200, 120), 8, 30, 0.6, false)
		burst(pos, Color3.fromRGB(120, 84, 48), 26, 26, 0.9, false)
		splinters(pos, dir, 14)
		smoke(pos, Color3.fromRGB(96, 90, 84), 10, 8, 2.6, nil)
		smoke(pos, Color3.fromRGB(176, 150, 116), 8, 5, 1.6, nil)
		flash(pos, Color3.fromRGB(255, 190, 110), 3, 18)
	elseif kind == "Hit" then
		burst(pos, Color3.fromRGB(255, 230, 120), 12, 14, 0.7, false)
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
