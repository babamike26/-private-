--!strict
-- NavalCombatClient (LocalScript in StarterPlayerScripts)
-- Naval Battle controls and effects. Only active while the server gives this player a crew role
-- (player attribute "NavalRole"); does nothing in every other mini game.
--   Gunner (seated at a cannon): click where you want the cannonball to land (phone: tap Fire, aims at the
--     middle of the screen; controller: R2). A marker shows where the shot will come down.
--     R / X: load the cannon yourself when your ship has no loaders left (5 s).
--   Loader: hold the Spear tool and click to throw it. Take a cannonball from the crate on deck and carry it
--     to a cannon (F at the prompts). Prompts for other ships are hidden.
-- The server checks and decides everything; this script only sends an aim direction and shows effects.

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local REMOTE_NAME = "NavalCombat"
local FIRE_ACTION = "NavalFire"
local LOAD_ACTION = "NavalSelfLoad"

local player = Players.LocalPlayer

local function getRemote(): RemoteEvent?
	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	return if remote and remote:IsA("RemoteEvent") then remote else nil
end

local function num(remote: RemoteEvent, name: string, default: number): number
	local v = remote:GetAttribute(name)
	return if type(v) == "number" then v else default
end

-- ===== aiming =====
-- the world point under the mouse (or the screen centre on touch / controller)
local function aimPoint(useMouse: boolean): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray: Ray
	if useMouse and UserInputService.MouseEnabled then
		local m = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(m.X, m.Y)
	else
		ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = {}
	if player.Character then
		table.insert(skip, player.Character)
	end
	params.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if hit then
		return hit.Position
	end
	-- nothing hit: use where the ray crosses the water
	local remote = getRemote()
	local waterY = if remote then num(remote, "WaterY", 0) else 0
	if math.abs(ray.Direction.Y) > 1e-3 then
		local t = (waterY - ray.Origin.Y) / ray.Direction.Y
		if t > 0 then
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

local function currentGun(): (BasePart?, number?)
	local side = player:GetAttribute("NavalGun")
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if type(side) ~= "number" or not seat then
		return nil, nil
	end
	local ship = seat.Parent
	if not ship then
		return nil, nil
	end
	-- the barrel on this seat's side of the ship
	for _, d in ipairs(ship:GetChildren()) do
		if d:IsA("BasePart") and d.Name == "Cannon" then
			local localPos = seat.CFrame:PointToObjectSpace(d.Position)
			if localPos.Magnitude < 6 then
				return d, side
			end
		end
	end
	return nil, side
end

-- the same arc limits the server uses (so the marker shows where the shot will really go)
local function clampAim(barrel: BasePart, side: number, aim: Vector3, remote: RemoteEvent): Vector3
	local ship = barrel.Parent
	local hull = ship and ship:FindFirstChild("Hull")
	local right = if hull and hull:IsA("BasePart") then hull.CFrame.RightVector else Vector3.xAxis
	local out = Vector3.new(right.X, 0, right.Z)
	out = if out.Magnitude > 0.01 then out.Unit * side else Vector3.xAxis * side
	local arc = math.rad(num(remote, "ArcYaw", 55))
	local flat = Vector3.new(aim.X, 0, aim.Z)
	local yaw = if flat.Magnitude > 0.01 then math.atan2(out:Cross(flat).Y, out:Dot(flat)) else 0
	yaw = math.clamp(yaw, -arc, arc)
	local pitch = math.clamp(
		math.asin(math.clamp(aim.Y, -1, 1)),
		math.rad(num(remote, "PitchMin", -8)),
		math.rad(num(remote, "PitchMax", 35))
	)
	local dirFlat = CFrame.fromAxisAngle(Vector3.yAxis, yaw):VectorToWorldSpace(out)
	return dirFlat * math.cos(pitch) + Vector3.yAxis * math.sin(pitch)
end

local function cannonAim(useMouse: boolean): (Vector3?, Vector3?)
	local remote = getRemote()
	local barrel, side = currentGun()
	local target = aimPoint(useMouse)
	if not (remote and barrel and side and target) then
		return nil, nil
	end
	local speed = num(remote, "CannonSpeed", 130)
	local gravity = num(remote, "CannonGravity", 70)
	local dir = clampAim(barrel, side, ballistic(barrel.Position, target, speed, gravity), remote)
	return dir, barrel.Position
end

-- ===== the landing marker =====
local marker: BasePart? = nil
local function setMarker(pos: Vector3?)
	if pos then
		if not marker then
			local m = Instance.new("Part")
			m.Name = "NavalAimMarker"
			m.Shape = Enum.PartType.Cylinder
			m.Size = Vector3.new(0.3, 6, 6)
			m.Color = Color3.fromRGB(255, 80, 60)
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
		(marker :: BasePart).CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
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
	local pos = from + Vector3.new(dir.X, 0, dir.Z).Unit * 2.2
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

-- ===== the hint and loaded indicator =====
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
			l.Size = UDim2.fromOffset(440, 34)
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
local function fire(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local useMouse = input.UserInputType == Enum.UserInputType.MouseButton1
	local dir = cannonAim(useMouse)
	local remote = getRemote()
	if dir and remote then
		remote:FireServer("Fire", dir)
	end
	return Enum.ContextActionResult.Sink
end

local function selfLoad(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = getRemote()
	if remote then
		remote:FireServer("SelfLoad")
	end
	return Enum.ContextActionResult.Sink
end

local fireBound = false
local loadBound = false
local function setBindings(gunner: boolean, canSelfLoad: boolean)
	if gunner and not fireBound then
		ContextActionService:BindAction(FIRE_ACTION, fire, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
		ContextActionService:SetTitle(FIRE_ACTION, "Fire")
		fireBound = true
	elseif not gunner and fireBound then
		ContextActionService:UnbindAction(FIRE_ACTION)
		fireBound = false
	end
	local wantLoad = gunner and canSelfLoad
	if wantLoad and not loadBound then
		ContextActionService:BindAction(LOAD_ACTION, selfLoad, true, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
		ContextActionService:SetTitle(LOAD_ACTION, "Load")
		ContextActionService:SetPosition(LOAD_ACTION, UDim2.new(1, -170, 1, -90))
		loadBound = true
	elseif not wantLoad and loadBound then
		ContextActionService:UnbindAction(LOAD_ACTION)
		loadBound = false
	end
end

-- spear: the server-made Spear tool; clicking with it equipped throws
local spearConnections: { [Tool]: RBXScriptConnection } = {}
local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or tool:GetAttribute("NavalSpear") ~= true or spearConnections[tool] then
		return
	end
	spearConnections[tool] = tool.Activated:Connect(function()
		local remote = getRemote()
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		if not (remote and head and head:IsA("BasePart")) then
			return
		end
		local target = aimPoint(UserInputService.MouseEnabled and not UserInputService.TouchEnabled)
		if not target then
			return
		end
		local from = head.Position + Vector3.new(0, 1, 0)
		remote:FireServer(
			"Spear",
			ballistic(from, target, num(remote, "SpearSpeed", 100), num(remote, "SpearGravity", 35))
		)
	end)
	tool.AncestryChanged:Connect(function()
		if not tool.Parent then
			local c = spearConnections[tool]
			if c then
				c:Disconnect()
			end
			spearConnections[tool] = nil
		end
	end)
end

local function hookCharacter(character: Model)
	for _, child in ipairs(character:GetChildren()) do
		watchTool(child)
	end
	character.ChildAdded:Connect(watchTool)
end
if player.Character then
	hookCharacter(player.Character)
end
player.CharacterAdded:Connect(hookCharacter)

-- prompts: only this ship's prompts, and only the ones this player can use right now
-- (Enabled set here stays on this client; the server still checks every prompt use)
local nextPromptCheck = 0
local function updatePrompts(now: number)
	if now < nextPromptCheck then
		return
	end
	nextPromptCheck = now + 0.25
	local arenas = workspace:FindFirstChild("Arenas")
	local battle = arenas and arenas:FindFirstChild("NavalBattle")
	if not battle then
		return
	end
	local myShip = player:GetAttribute("NavalShip")
	local loader = player:GetAttribute("NavalRole") == "Loader"
	local carrying = player:GetAttribute("NavalCarry") == true
	for _, d in ipairs(battle:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d:GetAttribute("NavalShip") ~= nil then
			local mine = d:GetAttribute("NavalShip") == myShip
			local who = d:GetAttribute("NavalFor")
			d.Enabled = mine
				and (
					(who == "Loader" and loader and not carrying)
					or (who == "Carry" and carrying and d:GetAttribute("NavalLoaded") ~= true)
				)
		end
	end
end

-- ===== per frame: bindings, hint, marker =====
RunService.RenderStepped:Connect(function()
	local role = player:GetAttribute("NavalRole")
	if type(role) ~= "string" then
		setBindings(false, false)
		setHint(nil)
		setMarker(nil)
		return
	end
	local remote = getRemote()
	local barrel, side = currentGun()
	local gunner = barrel ~= nil and side ~= nil
	local canSelfLoad = player:GetAttribute("NavalSelfLoad") == true
	setBindings(gunner, canSelfLoad)
	updatePrompts(os.clock())

	if gunner and remote then
		local loaded = player:GetAttribute("NavalLoaded") == true
		local reloadEnd = player:GetAttribute("NavalReloadEnd")
		local text: string
		if loaded then
			text = "LOADED: click where to fire"
		elseif type(reloadEnd) == "number" then
			text = string.format("Loading... %ds", math.max(0, math.ceil(reloadEnd - workspace:GetServerTimeNow())))
		elseif canSelfLoad then
			text = "EMPTY: no loaders left, press R / Load to load it yourself (5 s)"
		else
			text = "EMPTY: a loader must bring a cannonball"
		end
		setHint(text)
		local dir, from = cannonAim(true)
		if dir and from then
			setMarker(predictLanding(from, dir, remote, barrel and barrel.Parent))
		else
			setMarker(nil)
		end
	else
		setMarker(nil)
		if role == "Loader" then
			if player:GetAttribute("NavalCarry") == true then
				setHint("Carrying a cannonball: take it to an empty cannon (F)")
			else
				setHint("Loader: throw your spear (click), or take a cannonball from the crate (F)")
			end
		elseif role == "Helmsman" then
			setHint("Helmsman: W/S sail, A/D steer, ram the enemy!")
		else
			setHint(nil)
		end
	end
end)

-- ===== effects (sent by the server) =====
local function burst(pos: Vector3, color: Color3, count: number, speed: number, size: number, up: boolean)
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
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.Size = NumberSequence.new(size, size * 0.3)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Lifetime = NumberRange.new(0.5, 1)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = if up then Vector2.new(25, 25) else Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, if up then -40 else -10, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = holder
	e:Emit(count)
	Debris:AddItem(holder, 1.5)
end

local function onEffect(kind: any, pos: any)
	if typeof(pos) ~= "Vector3" then
		return
	end
	if kind == "Splash" then
		burst(pos, Color3.fromRGB(220, 240, 255), 24, 30, 1.6, true)
	elseif kind == "Boom" then
		burst(pos, Color3.fromRGB(190, 190, 190), 14, 8, 2.2, false)
	elseif kind == "Crack" then
		burst(pos, Color3.fromRGB(120, 84, 48), 16, 18, 0.8, false)
	elseif kind == "Hit" then
		burst(pos, Color3.fromRGB(255, 230, 120), 12, 14, 0.7, false)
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
