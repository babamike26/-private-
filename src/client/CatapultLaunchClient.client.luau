--!strict
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Flight = require(ReplicatedStorage:WaitForChild("CatapultFlight"))

local player = Players.LocalPlayer
local ACTION = "CatapultCrank"
local STEP = "CatapultLaunchCamera"
local PAN_TIME = 3
local ZOOM_TIME = 1
local CRANK_GAP = 0.05
local ORBIT_RADIUS = 1500
local AIR_EDGE = 1.25
local FIRE = Color3.fromRGB(255, 150, 40)
local SUN_RADIUS = 1000
local MOON_RADIUS = 380
local MOON_SIDE = 620
local EARTH_RADIUS = 1000
local SET_LIFT = 30000
local STREAKS = 28
local UP = Vector3.yAxis
local GATE_FLOOR = 5
local PUNCH_AT = 0.84
local THUMP = "rbxassetid://9125870973"

local TEXT = Color3.fromRGB(255, 240, 200)
local GOLD = Color3.fromRGB(212, 175, 55)

local mode = "idle"
local remote: RemoteEvent? = nil
local savedMode: Enum.CameraMode? = nil
local savedLight: { [string]: any }? = nil
local bound = false

local base = Vector3.zero
local forward = -Vector3.zAxis
local right = Vector3.xAxis
local windStart, windEnd = 0, 0
local cranks = 0
local lastCrank = 0

local launchAt, apex, origin = 0, 0, Vector3.zero
local panFrom: CFrame? = nil
local zoomFrom: CFrame? = nil
local yaw, pitch = 0, 0
local lastAltitude = 0
local bannerStage = 0
local scenery: Folder? = nil
local space: Folder? = nil
local earthTop = Vector3.zero
local sunGlow: BasePart? = nil
local moonCenter: Vector3? = nil
local sunCenter: Vector3? = nil
local gates: { at: CFrame, fist: BasePart, sleeve: BasePart }? = nil
local spoken = false
local punchedAt = 0
local streaks: { { part: BasePart, angle: number, radius: number, height: number } } = {}

local gui: ScreenGui? = nil
local title: TextLabel? = nil
local big: TextLabel? = nil
local small: TextLabel? = nil
local barFill: Frame? = nil
local bar: Frame? = nil
local banner: TextLabel? = nil
local fade: Frame? = nil
local clouds: Frame? = nil
local heat: { Frame } = {}
local bannerUntil = 0

local function label(parent: Instance, name: string, pos: UDim2, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = pos
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.TextColor3 = TEXT
	l.TextStrokeTransparency = 0.3
	l.Text = ""
	l.Parent = parent
	return l
end

local function buildHud()
	if gui then
		return
	end
	local g = Instance.new("ScreenGui")
	g.Name = "CatapultLaunchHud"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	g.DisplayOrder = 5
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 112)
	panel.Size = UDim2.fromOffset(420, 150)
	panel.BackgroundColor3 = Color3.fromRGB(40, 25, 20)
	panel.BackgroundTransparency = 0.25
	panel.BorderSizePixel = 0
	panel.Parent = g
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel
	title = label(panel, "Title", UDim2.fromOffset(0, 8), UDim2.new(1, 0, 0, 24), 20)
	big = label(panel, "Big", UDim2.fromOffset(0, 32), UDim2.new(1, 0, 0, 52), 46)
	small = label(panel, "Small", UDim2.fromOffset(0, 84), UDim2.new(1, 0, 0, 20), 16)
	local track = Instance.new("Frame")
	track.Name = "Bar"
	track.Position = UDim2.fromOffset(20, 110)
	track.Size = UDim2.new(1, -40, 0, 14)
	track.BackgroundColor3 = Color3.fromRGB(20, 15, 10)
	track.BorderSizePixel = 0
	track.Parent = panel
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = GOLD
	fill.BorderSizePixel = 0
	fill.Parent = track
	local marks = {
		{ 0, "Rome" },
		{ Flight.SPACE_AT, "Space" },
		{ Flight.MOON_AT, "Moon" },
		{ Flight.SUN_AT, "Sun" },
		{ Flight.HEAVEN_AT, "Heavens" },
	}
	for _, mark in marks do
		local x = (mark[1] :: number) / Flight.HEAVEN_AT
		local tick = Instance.new("Frame")
		tick.AnchorPoint = Vector2.new(0.5, 0)
		tick.Position = UDim2.fromScale(x, 0)
		tick.Size = UDim2.new(0, 2, 1, 0)
		tick.BackgroundColor3 = TEXT
		tick.BorderSizePixel = 0
		tick.Parent = track
		local name = label(track, "Mark", UDim2.new(x, -30, 1, 2), UDim2.fromOffset(60, 14), 12)
		name.Text = mark[2] :: string
	end
	bar, barFill = track, fill
	local b = label(g, "Banner", UDim2.fromScale(0, 0.3), UDim2.new(1, 0, 0, 60), 52)
	b.TextColor3 = GOLD
	b.TextTransparency = 1
	b.TextStrokeTransparency = 1
	banner = b
	local f = Instance.new("Frame")
	f.Name = "Fade"
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = 10
	f.Parent = g
	fade = f
	local c = f:Clone()
	c.Name = "Clouds"
	c.BackgroundColor3 = Color3.fromRGB(235, 235, 230)
	c.ZIndex = 9
	c.Parent = g
	clouds = c
	heat = {}
	local edges = {
		{ UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.4), 90 },
		{ UDim2.fromScale(0, 0.6), UDim2.fromScale(1, 0.4), 270 },
		{ UDim2.fromScale(0, 0), UDim2.fromScale(0.3, 1), 0 },
		{ UDim2.fromScale(0.7, 0), UDim2.fromScale(0.3, 1), 180 },
	}
	for i, edge in edges do
		local glow = Instance.new("Frame")
		glow.Name = "Heat"
		glow.Position = edge[1] :: UDim2
		glow.Size = edge[2] :: UDim2
		glow.BackgroundColor3 = FIRE
		glow.BackgroundTransparency = 1
		glow.BorderSizePixel = 0
		glow.ZIndex = 2
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = edge[3] :: number
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = glow
		glow.Parent = g
		heat[i] = glow
	end
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
end

local function showBanner(text: string, seconds: number)
	if banner then
		banner.Text = text
		bannerUntil = os.clock() + seconds
	end
end

local function crank(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin and mode == "wind" then
		local now = workspace:GetServerTimeNow()
		local clock = os.clock()
		if now >= windStart and now < windEnd and clock - lastCrank >= CRANK_GAP and remote then
			lastCrank = clock
			cranks = math.min(cranks + 1, Flight.MAX_CRANKS)
			remote:FireServer("Crank")
		end
	end
	return Enum.ContextActionResult.Sink
end

local function bind(on: boolean)
	if on and not bound then
		bound = true
		ContextActionService:BindActionAtPriority(
			ACTION,
			crank,
			true,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.Space,
			Enum.KeyCode.ButtonA,
			Enum.KeyCode.ButtonR2,
			Enum.UserInputType.MouseButton1
		)
		ContextActionService:SetTitle(ACTION, "WIND")
		ContextActionService:SetPosition(ACTION, UDim2.new(1, -170, 1, -170))
	elseif not on and bound then
		bound = false
		ContextActionService:UnbindAction(ACTION)
	end
end

local LIGHT = { "ClockTime", "Ambient", "OutdoorAmbient", "Brightness" }

local function setSpace(amount: number)
	if not savedLight then
		local saved: { [string]: any } = {}
		for _, key in LIGHT do
			saved[key] = (Lighting :: any)[key]
		end
		local air = Lighting:FindFirstChildOfClass("Atmosphere")
		if air then
			saved.Density, saved.Haze = air.Density, air.Haze
		end
		local sky = Lighting:FindFirstChildOfClass("Sky")
		if sky then
			saved.Stars, saved.Bodies = sky.StarCount, sky.CelestialBodiesShown
		end
		savedLight = saved
	end
	local saved = savedLight :: { [string]: any }
	local from: number = saved.ClockTime
	local night = if from < 12 then 0 else 24
	Lighting.ClockTime = (from + (night - from) * amount) % 24
	local lit = Color3.fromRGB(170, 170, 175)
	Lighting.Ambient = (saved.Ambient :: Color3):Lerp(lit, amount)
	Lighting.OutdoorAmbient = (saved.OutdoorAmbient :: Color3):Lerp(lit, amount)
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if air then
		air.Density = saved.Density * (1 - amount)
		air.Haze = saved.Haze * (1 - amount)
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.StarCount = math.floor(saved.Stars + (3000 - saved.Stars) * amount)
		sky.CelestialBodiesShown = if amount > 0.4 then false else saved.Bodies
	end
end

local function restoreLight()
	local saved = savedLight
	if not saved then
		return
	end
	savedLight = nil
	for _, key in LIGHT do
		(Lighting :: any)[key] = saved[key]
	end
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if air then
		air.Density, air.Haze = saved.Density, saved.Haze
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.StarCount, sky.CelestialBodiesShown = saved.Stars, saved.Bodies
	end
end

local function prop(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function ball(
	parent: Instance,
	name: string,
	center: Vector3,
	radius: number,
	color: Color3,
	material: Enum.Material
): Part
	local p = prop(parent, name, Vector3.one * radius * 2, CFrame.new(center), color, material)
	p.Shape = Enum.PartType.Ball
	return p
end

local function disc(
	parent: Instance,
	center: Vector3,
	radius: number,
	normal: Vector3,
	width: number,
	color: Color3
): Part
	local at = center + normal * radius
	local cf = CFrame.lookAt(at, at + normal, if math.abs(normal.Y) > 0.99 then Vector3.xAxis else UP)
	local p = prop(
		parent,
		"Patch",
		Vector3.new(8, width, width),
		cf * CFrame.Angles(0, math.pi / 2, 0),
		color,
		Enum.Material.Sand
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function scatter(seed: Random, toward: Vector3, spread: number): Vector3
	local side = toward:Cross(if math.abs(toward.Y) > 0.9 then Vector3.xAxis else UP).Unit
	local other = toward:Cross(side).Unit
	local a, b = (seed:NextNumber() - 0.5) * spread, (seed:NextNumber() - 0.5) * spread
	return (toward + side * a + other * b).Unit
end

local function spacePoint(altitude: number): Vector3
	return earthTop + UP * Flight.spaceHeight(altitude)
end

local function buildGates(set: Instance, seed: Random): { at: CFrame, fist: BasePart, sleeve: BasePart }
	local floor = spacePoint(5) - UP * GATE_FLOOR
	local pearl = Color3.fromRGB(236, 231, 220)
	local gold = Color3.fromRGB(212, 175, 55)
	local skin = Color3.fromRGB(214, 170, 130)
	local white = Color3.fromRGB(235, 235, 230)
	local dark = Color3.fromRGB(45, 35, 30)
	local marble, metal, cloth = Enum.Material.Marble, Enum.Material.Metal, Enum.Material.Fabric
	local plain = Enum.Material.SmoothPlastic
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	local ground = prop(set, "CloudFloor", Vector3.new(4, 300, 300), CFrame.new(floor - UP * 2) * flat, white, plain)
	ground.Shape = Enum.PartType.Cylinder
	for _ = 1, 60 do
		local angle, far = seed:NextNumber() * math.pi * 2, 24 + seed:NextNumber() * 110
		local size = 7 + seed:NextNumber() * 11
		local offset = (forward * math.cos(angle) + right * math.sin(angle)) * far
		local along = math.clamp(offset:Dot(forward), 0, 50)
		if (offset - forward * along).Magnitude > size + 7 then
			ball(set, "Cloud", floor + offset - UP * size * 0.45, size, white, plain)
		end
	end

	local gate = CFrame.lookAt(floor + forward * 48, floor)
	for _, x in { -14, 14 } do
		prop(set, "Pillar", Vector3.new(5, 34, 5), gate * CFrame.new(x, 17, 0), pearl, marble)
		ball(set, "Finial", (gate * CFrame.new(x, 36.5, 0)).Position, 3.4, gold, metal)
	end
	prop(set, "Arch", Vector3.new(34, 4, 5.6), gate * CFrame.new(0, 34, 0), pearl, marble)
	prop(set, "ArchTrim", Vector3.new(35, 1, 6.2), gate * CFrame.new(0, 31.6, 0), gold, metal)
	for i = -5, 5 do
		local tall = 27 - math.abs(i) * 0.9
		local bar =
			prop(set, "Bar", Vector3.new(tall, 0.7, 0.7), gate * CFrame.new(i * 2.1, tall / 2, 0) * flat, gold, metal)
		bar.Shape = Enum.PartType.Cylinder
	end
	for _, y in { 6, 20 } do
		prop(set, "Rail", Vector3.new(23, 0.8, 0.8), gate * CFrame.new(0, y, 0), gold, metal)
	end
	local light = Color3.fromRGB(255, 244, 214)
	local glow = prop(set, "Light", Vector3.new(23, 29, 1), gate * CFrame.new(0, 14.5, 2), light, Enum.Material.Neon)
	glow.Transparency = 0.25

	local at = CFrame.lookAt(floor + forward * 19, floor)
	prop(set, "Robe", Vector3.new(4.8, 7.6, 2.8), at * CFrame.new(0, 3.8, 0), white, cloth)
	prop(set, "Sash", Vector3.new(5, 0.9, 3), at * CFrame.new(0, 4.6, 0), gold, cloth)
	prop(set, "Head", Vector3.new(2.6, 2.6, 2.6), at * CFrame.new(0, 9, 0), skin, plain)
	prop(set, "Hair", Vector3.new(2.9, 1, 2.9), at * CFrame.new(0, 10.3, 0.2), white, cloth)
	prop(set, "Beard", Vector3.new(2.8, 2.4, 1), at * CFrame.new(0, 7.9, -1.2), white, cloth)
	for _, x in { -0.6, 0.6 } do
		prop(set, "Eye", Vector3.new(0.4, 0.4, 0.2), at * CFrame.new(x, 9.3, -1.35), dark, plain)
		local tilt = CFrame.Angles(0, 0, if x < 0 then -0.45 else 0.45)
		prop(set, "Brow", Vector3.new(1, 0.28, 0.2), at * CFrame.new(x, 9.75, -1.36) * tilt, white, cloth)
	end
	local halo =
		prop(set, "Halo", Vector3.new(0.3, 4.2, 4.2), at * CFrame.new(0, 11.7, 0) * flat, gold, Enum.Material.Neon)
	halo.Shape = Enum.PartType.Cylinder
	prop(set, "KeyArm", Vector3.new(1.3, 5, 1.3), at * CFrame.new(3.1, 5.4, 0), white, cloth)
	prop(set, "Key", Vector3.new(0.5, 3.4, 0.5), at * CFrame.new(3.1, 2.4, -1), gold, metal)
	prop(set, "KeyBow", Vector3.new(1.6, 1.6, 0.5), at * CFrame.new(3.1, 4.4, -1), gold, metal)
	local sleeve = prop(set, "PunchArm", Vector3.new(1.3, 1.3, 5), at, white, cloth)
	local fist = prop(set, "Fist", Vector3.new(1.8, 1.8, 1.8), at, skin, plain)
	fist.Shape = Enum.PartType.Ball
	return { at = at, fist = fist, sleeve = sleeve }
end

local function buildScenery()
	local folder = Instance.new("Folder")
	folder.Name = "CatapultSky"
	local set = Instance.new("Folder")
	set.Name = "CatapultSpace"
	local seed = Random.new(7)
	moonCenter, sunCenter, sunGlow = nil, nil, nil
	local center = origin + UP * SET_LIFT
	earthTop = center + UP * EARTH_RADIUS
	if apex > Flight.CLOUDS then
		ball(set, "Earth", center, EARTH_RADIUS, Color3.fromRGB(45, 65, 120), Enum.Material.SmoothPlastic)
		for _ = 1, 6 do
			local land = scatter(seed, UP, 1.7)
			for _ = 1, 5 do
				local n = scatter(seed, land, 0.36)
				disc(set, center, EARTH_RADIUS - 6, n, 150 + seed:NextNumber() * 130, Color3.fromRGB(90, 120, 52))
			end
		end
		for _ = 1, 10 do
			local n = scatter(seed, UP, 1.8)
			local cloud =
				disc(set, center, EARTH_RADIUS + 4, n, 120 + seed:NextNumber() * 200, Color3.fromRGB(235, 235, 230))
			cloud.Material = Enum.Material.SmoothPlastic
		end
	end
	if apex > 2.2 then
		local moon = spacePoint(3) - right * MOON_SIDE + forward * 120
		moonCenter = moon
		ball(set, "Moon", moon, MOON_RADIUS, Color3.fromRGB(150, 148, 142), Enum.Material.Slate)
		for _ = 1, 10 do
			local n = scatter(seed, (right - UP * 0.2).Unit, 1.5)
			disc(set, moon, MOON_RADIUS - 6, n, 50 + seed:NextNumber() * 90, Color3.fromRGB(95, 93, 90))
		end
	end
	if apex > 3.2 then
		local sun = spacePoint(4) + forward * ORBIT_RADIUS
		sunCenter = sun
		ball(set, "Sun", sun, SUN_RADIUS, Color3.fromRGB(255, 190, 70), Enum.Material.Neon)
		for _ = 1, 16 do
			local spot = disc(
				set,
				sun,
				SUN_RADIUS - 5,
				seed:NextUnitVector(),
				110 + seed:NextNumber() * 240,
				Color3.fromRGB(255, 140, 40)
			)
			spot.Material = Enum.Material.Neon
		end
		local glow = ball(set, "Corona", sun, 1024, Color3.fromRGB(255, 120, 30), Enum.Material.Neon)
		glow.Transparency = 0.7
		sunGlow = glow
	end
	gates = nil
	if apex >= 5 then
		gates = buildGates(set, seed)
	end
	streaks = {}
	for i = 1, STREAKS do
		local p =
			prop(folder, "Streak", Vector3.new(0.25, 0.25, 26), CFrame.new(), Color3.new(1, 1, 1), Enum.Material.Neon)
		p.Transparency = 1
		streaks[i] = {
			part = p,
			angle = seed:NextNumber() * math.pi * 2,
			radius = 14 + seed:NextNumber() * 56,
			height = (seed:NextNumber() - 0.5) * 320,
		}
	end
	folder.Parent = workspace
	scenery, space = folder, set
end

local function clearScenery()
	if scenery then
		scenery:Destroy()
		scenery = nil
	end
	if space then
		space:Destroy()
		space = nil
	end
	streaks = {}
	moonCenter, sunCenter, sunGlow = nil, nil, nil
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function head(): Vector3
	local character = player.Character
	local part = character and character:FindFirstChild("Head")
	return if part and part:IsA("BasePart") then part.Position else base + UP * 12
end

local function showBody(shown: boolean)
	local character = player.Character
	if character then
		for _, item in character:GetDescendants() do
			if item:IsA("BasePart") then
				item.LocalTransparencyModifier = if shown then 0 else 1
			end
		end
	end
end

local function aim(pos: Vector3, yawAngle: number, pitchAngle: number): CFrame
	local flat = forward * math.cos(yawAngle) + right * math.sin(yawAngle)
	return CFrame.lookAt(pos, pos + flat * math.cos(pitchAngle) + UP * math.sin(pitchAngle))
end

local function angles(dir: Vector3): (number, number)
	return math.atan2(dir:Dot(right), dir:Dot(forward)), math.asin(math.clamp(dir:Dot(UP), -0.985, 0.985))
end

local function flightView(t: number): (Vector3, Vector3, number, Vector3?)
	local altitude = Flight.altitude(apex, t)
	local name, x = Flight.phase(apex, t)
	local pos = if altitude > Flight.CLOUDS
		then spacePoint(altitude)
		else origin + UP * (Flight.cameraHeight(altitude) + 1.5)
	local skyward = (UP + forward * 0.3).Unit
	local ground = (forward * 0.25 - UP).Unit
	local dir = skyward
	local moon, sun = moonCenter, sunCenter
	local top: Vector3? = nil
	if name == "rise" then
		if moon then
			local near = math.clamp(1 - math.abs(altitude - 3) / 0.8, 0, 1)
			dir = dir:Lerp((moon - pos).Unit, near * 0.85).Unit
		end
		if sun and apex >= 5 then
			local near = math.clamp(1 - math.abs(altitude - 4) / 0.6, 0, 1)
			dir = dir:Lerp((sun - pos).Unit, near * 0.8).Unit
			dir = dir:Lerp(forward, smooth((altitude - 4.7) / 0.3)).Unit
		elseif sun and altitude > 3.3 then
			dir = dir:Lerp((sun - pos).Unit, smooth((altitude - 3.3) / 0.7)).Unit
		end
	elseif name == "orbit" and sun then
		local turn = math.pi * (0.2 * x + 0.8 * x * x)
		pos = sun + (UP * math.sin(turn) - forward * math.cos(turn)) * ORBIT_RADIUS
		local tangent = UP * math.cos(turn) + forward * math.sin(turn)
		dir = ((sun - pos).Unit * 0.75 + tangent * 0.65 * smooth(x / 0.12)).Unit
		top = tangent:Lerp(UP, smooth((x - 0.55) / 0.4)).Unit
	elseif name == "gates" then
		dir = (forward + UP * 0.17).Unit
		if x > PUNCH_AT then
			dir = dir:Lerp((UP - forward * 0.2).Unit, smooth((x - PUNCH_AT) / (1 - PUNCH_AT))).Unit
		end
	elseif name == "hang" then
		local from = if sun then (sun - pos).Unit else skyward
		dir = from:Lerp(ground, smooth(x)).Unit
	elseif name == "fall" then
		dir = ground
		if sun and apex < 5 and altitude > Flight.CLOUDS then
			local away = 1 - smooth(x / 0.6)
			pos += forward * ORBIT_RADIUS * 2 * away
			dir = ground:Lerp((earthTop - pos).Unit, math.min(away * 5, 1)).Unit
		end
	elseif name == "chute" or name == "done" then
		local gliding = (forward - UP * 0.75).Unit
		dir = skyward:Lerp(gliding, smooth((x - 0.14) / 0.2)):Lerp(forward, smooth((x - 0.8) / 0.2)).Unit
	end
	return pos, dir, altitude, top
end

local function finish()
	if mode == "idle" then
		return
	end
	mode = "idle"
	bind(false)
	RunService:UnbindFromRenderStep(STEP)
	clearScenery()
	restoreLight()
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	if savedMode then
		player.CameraMode = savedMode
		savedMode = nil
		local closest = player.CameraMinZoomDistance
		player.CameraMinZoomDistance = 12
		task.delay(0.15, function()
			player.CameraMinZoomDistance = closest
		end)
	end
	local g, f = gui, fade
	gui, title, big, small, bar, barFill, banner, fade, clouds = nil, nil, nil, nil, nil, nil, nil, nil, nil
	heat = {}
	if g and f then
		for _, child in g:GetChildren() do
			if child ~= f then
				child:Destroy()
			end
		end
		task.spawn(function()
			task.wait(0.35)
			for i = 1, 20 do
				f.BackgroundTransparency = math.max(f.BackgroundTransparency, i / 20)
				task.wait(0.03)
			end
			g:Destroy()
		end)
	elseif g then
		g:Destroy()
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = workspace:GetServerTimeNow()
	if banner then
		local left = bannerUntil - os.clock()
		local shown = math.clamp(left / 0.4, 0, 1)
		banner.TextTransparency = 1 - shown
		banner.TextStrokeTransparency = 1 - shown * 0.7
	end

	if mode == "wind" then
		local left = windEnd - now
		if title and big and small and barFill then
			if now < windStart then
				title.Text = "GET READY"
				big.Text = tostring(math.ceil(windStart - now))
				small.Text = "Space, click or tap as fast as you can"
			else
				title.Text = "WIND THE SPRING!"
				big.Text = tostring(cranks)
				small.Text = string.format("%.1f s", math.max(left, 0))
			end
			barFill.Size = UDim2.fromScale(math.min(cranks / Flight.HEAVEN_AT, 1), 1)
		end
		if left <= PAN_TIME then
			if not panFrom then
				panFrom = camera.CFrame
				camera.CameraType = Enum.CameraType.Scriptable
			end
			local s = smooth(1 - math.max(left, 0) / PAN_TIME)
			local target = head()
			local around = math.rad(130) * (1 - s)
			local back = -(forward * math.cos(around) + right * math.sin(around))
			local goal = CFrame.lookAt(target + back * (5 + 19 * s) + UP * (1 + 8 * s), target + UP * 1.5)
			camera.CFrame = (panFrom :: CFrame):Lerp(goal, smooth(math.min((PAN_TIME - left) / 0.5, 1)))
			camera.Focus = CFrame.new(target)
			showBody(true)
		end
		return
	end

	if mode ~= "flight" then
		return
	end
	local t = now - launchAt
	local total = Flight.duration(apex)
	if t >= total then
		finish()
		return
	end
	local pos, dir, altitude, top = flightView(t)
	local wantYaw, wantPitch = angles(dir)
	local blend = 1 - math.exp(-dt * 6)
	yaw += ((wantYaw - yaw + math.pi) % (math.pi * 2) - math.pi) * blend
	pitch += (wantPitch - pitch) * blend
	local view = aim(pos, yaw, pitch)
	local name, phaseAt = Flight.phase(apex, t)
	if top then
		view = CFrame.lookAt(pos, pos + dir, top)
		yaw, pitch = wantYaw, wantPitch
	elseif name == "chute" then
		view *= CFrame.Angles(0, 0, math.sin(t * 1.7) * 0.07)
	end
	if apex >= 5 and name == "fall" then
		view *= CFrame.Angles(0, 0, math.pi * 4 * (1 - phaseAt) ^ 2)
	end
	if t < ZOOM_TIME and zoomFrom then
		local e = smooth(t / ZOOM_TIME)
		local chase = zoomFrom + UP * (Flight.bodyHeight(altitude) * 0.85)
		view = chase:Lerp(view, e)
		if e < 0.8 then
			showBody(true)
		end
		if t < 0.6 then
			view *= CFrame.new((math.random() - 0.5) * 0.5, (math.random() - 0.5) * 0.5, 0)
		end
	end
	local burn = if apex > Flight.CLOUDS then math.clamp(1 - math.abs(altitude - AIR_EDGE) / 0.32, 0, 1) else 0
	if burn > 0 then
		local jolt = burn * 0.5
		view *= CFrame.new((math.random() - 0.5) * jolt, (math.random() - 0.5) * jolt, 0) * CFrame.Angles(
			0,
			0,
			(math.random() - 0.5) * 0.03 * burn
		)
	end
	for _, glow in heat do
		glow.BackgroundTransparency = 1 - 0.8 * burn
	end
	camera.CFrame = view
	camera.Focus = view * CFrame.new(0, 0, -1)
	if t >= ZOOM_TIME * 0.8 then
		showBody(false)
	end

	local speed = (altitude - lastAltitude) / math.max(dt, 1e-3)
	lastAltitude = altitude
	local rush = if name == "rise" or name == "fall"
		then math.clamp(speed * 450, -420, 420)
		elseif name == "orbit" then 260
		else 0
	local along = top or UP
	local across = if top then top:Cross(right).Unit else forward
	camera.FieldOfView = 70 + 22 * math.min(math.abs(rush) / 380, 1) + 8 * burn
	local alpha = 1 - math.max(0.55, 0.85 * burn) * math.min(math.abs(rush) / 300, 1)
	local wide = 0.25 + 0.7 * burn
	local tint = Color3.new(1, 1, 1):Lerp(FIRE, burn)
	for _, streak in streaks do
		streak.height -= rush * dt
		if streak.height < -160 then
			streak.height += 320
		elseif streak.height > 160 then
			streak.height -= 320
		end
		local out = across * math.cos(streak.angle) + right * math.sin(streak.angle)
		local at = pos + out * streak.radius + along * streak.height
		streak.part.CFrame = CFrame.lookAt(at, at + along, out)
		streak.part.Transparency = alpha
		streak.part.Color = tint
		streak.part.Size = Vector3.new(wide, wide, 26)
	end

	local heaven = if apex >= 5 then smooth((altitude - 4.5) / 0.2) else 0
	setSpace(smooth((altitude - Flight.CLOUDS) / 0.4) * (1 - heaven))
	local g = gates
	if g then
		local shoulder = (g.at * CFrame.new(-3.1, 7.6, 0)).Position
		local rest = (g.at * CFrame.new(-3.1, 3.2, -0.4)).Position
		local back = (g.at * CFrame.new(-3.8, 8.6, 2.4)).Position
		local fistAt, size = rest, 1.8
		if name == "gates" then
			if phaseAt > 0.74 then
				local hit = smooth((phaseAt - 0.74) / (PUNCH_AT - 0.74))
				fistAt = back:Lerp(pos + forward * 1.4 - UP * 0.2, hit)
				size += 2.4 * hit
			elseif phaseAt > 0.6 then
				fistAt = rest:Lerp(back, smooth((phaseAt - 0.6) / 0.14))
			end
			if phaseAt > 0.24 and not spoken then
				spoken = true
				showBanner('"GET BACK DOWN THERE!"', 2.4)
			end
			if phaseAt >= PUNCH_AT and punchedAt == 0 then
				punchedAt = os.clock()
				local thump = Instance.new("Sound")
				thump.SoundId = THUMP
				thump.Volume = 1.6
				SoundService:PlayLocalSound(thump)
				thump:Destroy()
			end
		end
		g.fist.Size = Vector3.one * size
		g.fist.Position = fistAt
		g.sleeve.Size = Vector3.new(1.3, 1.3, (fistAt - shoulder).Magnitude)
		g.sleeve.CFrame = CFrame.lookAt((shoulder + fistAt) / 2, fistAt)
	end
	if space then
		space.Parent = if altitude > Flight.CLOUDS then workspace else nil
	end
	if clouds then
		local thick = if apex > Flight.CLOUDS then math.clamp(1 - math.abs(altitude - Flight.CLOUDS) / 0.1, 0, 1) else 0
		if apex >= 5 then
			thick = math.max(thick, math.clamp(1 - math.abs(altitude - 4.6) / 0.1, 0, 1))
		end
		if punchedAt > 0 then
			thick = math.max(thick, math.clamp(1 - (os.clock() - punchedAt) / 0.5, 0, 1))
		end
		clouds.BackgroundTransparency = 1 - thick
	end
	if sunGlow then
		sunGlow.Transparency = 0.68 + 0.08 * math.sin(os.clock() * 5)
	end

	local stage = Flight.stage(altitude)
	if name == "rise" and stage > bannerStage and (stage > 1 or t > 0.9) and stage < 4 then
		bannerStage = stage
		showBanner(string.upper(Flight.STAGES[stage]), 1.6)
	elseif name == "orbit" and bannerStage < 4 then
		bannerStage = 4
		showBanner(string.upper(Flight.STAGES[4]), 2.2)
	elseif name == "gates" and bannerStage < 5 then
		bannerStage = 5
		showBanner(string.upper(Flight.STAGES[5]), 1)
	end
	if banner then
		banner.Position = UDim2.fromScale(0, if name == "gates" then 0.72 else 0.3)
	end
	if title and big and small then
		local panel = title.Parent
		if panel and panel:IsA("Frame") then
			panel.Visible = name ~= "gates"
		end
		title.Text = if name == "fall"
			then "COMING DOWN"
			elseif name == "chute" then "PARACHUTE OPEN"
			else string.upper(Flight.STAGES[stage])
		big.Text = Flight.distanceText(altitude)
		small.Text = if name == "hang"
				or name == "gates"
				or name == "fall"
				or name == "chute"
			then `You reached {Flight.distanceText(apex)} with {cranks} turns`
			else `{cranks} turns of the spring`
	end
	if fade then
		fade.BackgroundTransparency = math.clamp((total - t) / 0.4, 0, 1)
	end
end

local function seated(at: Vector3, look: Vector3, startAt: number, endAt: number)
	finish()
	base, forward = at, look.Unit
	right = forward:Cross(UP).Unit
	windStart, windEnd = startAt, endAt
	cranks, lastCrank = 0, 0
	panFrom, zoomFrom = nil, nil
	mode = "wind"
	buildHud()
	if bar then
		bar.Visible = true
	end
	savedMode = player.CameraMode
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	bind(true)
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 1, step)
end

local function launched(at: number, reach: number, counted: number, from: Vector3)
	if mode ~= "wind" then
		return
	end
	bind(false)
	launchAt, apex, cranks, origin = at, reach, counted, from
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		zoomFrom = camera.CFrame
	end
	yaw, pitch = angles((UP + forward * 0.3).Unit)
	lastAltitude, bannerStage = 0, 0
	spoken, punchedAt = false, 0
	buildScenery()
	if bar then
		bar.Visible = false
	end
	mode = "flight"
end

local function hook(event: RemoteEvent)
	remote = event
	event.OnClientEvent:Connect(function(action: any, a: any, b: any, c: any, d: any)
		if action == "Seat" then
			seated(a, b, c, d)
		elseif action == "Launch" then
			launched(a, b, c, d)
		elseif action == "Clear" then
			finish()
		end
	end)
end

local existing = ReplicatedStorage:FindFirstChild("CatapultLaunch")
if existing and existing:IsA("RemoteEvent") then
	hook(existing)
end
ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == "CatapultLaunch" and child:IsA("RemoteEvent") and child ~= remote then
		hook(child)
	end
end)
player.CharacterRemoving:Connect(function()
	finish()
end)
