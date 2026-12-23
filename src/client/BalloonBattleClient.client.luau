--!strict
-- BalloonBattleClient (LocalScript in StarterPlayerScripts)
-- Flies this player's balloon in the Balloon Battle mini game. Does nothing unless the server has given the
-- player a balloon (ObjectValue "BalloonBattle" under the player) and ReplicatedStorage.BalloonBattle says
-- Flying = true.
--   Move keys / joystick: drift around (camera-relative). Space / A: rise. Q / Shift / B: sink.
--   The balloon turns to face where the camera looks; the cannon is on the front of the basket.
--   Click / R2 / the Fire button: fire the cannon where you aim (phone: aims at the screen centre).
--   V / Y / the Aim button (or zooming all the way in): first person from the gunner's bench, looking along
--   the cannon. The cannon swivels to the aim point in either view (weld CannonAim on the basket).
-- A balloon that has lost bricks (model attribute Damage, 0 to 1) climbs worse and sinks slowly.
-- The balloon is owned by this client, so this script sets its BalloonLift velocity and BalloonFacing
-- direction. The server fires the cannonballs and decides hits, pops and who is out.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local REMOTE_NAME = "BalloonBattle"
local RISE_ACTION = "BalloonRise"
local SINK_ACTION = "BalloonSink"
local FIRE_ACTION = "BalloonFire"
local VIEW_ACTION = "BalloonView"

local AIM_YAW = math.rad(45) -- the same limits as the server's
local AIM_UP = math.rad(50)
local AIM_DOWN = math.rad(45)
local EYE = Vector3.new(0, 1.2, 1.6) -- the first-person eye in the cannon's space: behind the breech, just over the barrel

local H_SPEED = 26 -- studs per second sideways
local V_SPEED = 16 -- up / down
local EASE = 1.6 -- how quickly the balloon reaches the speed asked for (lower = floatier)

local player = Players.LocalPlayer
local rising, sinking = false, false
local active = false
local velocity = Vector3.zero
local lastJolt: any = nil
local savedMode: Enum.CameraMode? = nil
local burnerHidden = 0
local sentYaw, sentPitch, sentAt = 0, 0, 0

local controls: any = nil
task.spawn(function()
	local ok, module = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any)
	end)
	if ok and module then
		controls = module:GetControls()
	end
end)

local function getRemote(): RemoteEvent?
	local r = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	return if r and r:IsA("RemoteEvent") then r else nil
end

local function myBalloon(): Model?
	local ref = player:FindFirstChild("BalloonBattle")
	if ref and ref:IsA("ObjectValue") and ref.Value and ref.Value:IsA("Model") then
		return ref.Value
	end
	return nil
end

local function aimPoint(balloon: Model): Vector3?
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
	local skip: { Instance } = { balloon }
	if player.Character then
		table.insert(skip, player.Character)
	end
	local arena = workspace:FindFirstChild("Arenas")
	local bb = arena and arena:FindFirstChild("BalloonBattle")
	local water = bb and bb:FindFirstChild("FloodWater")
	if water then
		table.insert(skip, water)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 800, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * 400
end

-- ===== actions =====
local function riseAction(_n: string, state: Enum.UserInputState, _i: InputObject): Enum.ContextActionResult
	rising = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	return Enum.ContextActionResult.Sink
end

local function sinkAction(_n: string, state: Enum.UserInputState, _i: InputObject): Enum.ContextActionResult
	sinking = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
	return Enum.ContextActionResult.Sink
end

local function fireAction(_n: string, state: Enum.UserInputState, _i: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = getRemote()
	local balloon = myBalloon()
	if remote and balloon then
		local target = aimPoint(balloon)
		if target then
			remote:FireServer("Fire", target)
		end
	end
	return Enum.ContextActionResult.Sink
end

local function viewAction(_n: string, state: Enum.UserInputState, _i: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	if player.CameraMode == Enum.CameraMode.LockFirstPerson then
		player.CameraMode = Enum.CameraMode.Classic
	else
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	end
	return Enum.ContextActionResult.Sink
end

local function inFirstPerson(): boolean
	if player.CameraMode == Enum.CameraMode.LockFirstPerson then
		return true
	end
	-- zoomed all the way in: the camera sits at the head (moved by the humanoid's CameraOffset)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local head = character and character:FindFirstChild("Head")
	if not (camera and hum and hrp and hrp:IsA("BasePart") and head and head:IsA("BasePart")) then
		return false
	end
	local eye = hrp.CFrame:PointToWorldSpace(Vector3.new(0, 1.5, 0) + hum.CameraOffset)
	return (camera.CFrame.Position - eye).Magnitude < 2
end

-- ===== HUD =====
local gui: ScreenGui? = nil
local label: TextLabel? = nil
local dot: Frame? = nil
local function setHud(on: boolean)
	if not on then
		if gui then
			gui:Destroy()
			gui = nil
			label = nil
			dot = nil
		end
		return
	end
	if not gui then
		local g = Instance.new("ScreenGui")
		g.Name = "BalloonBattleHud"
		g.ResetOnSpawn = false
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 1)
		l.Position = UDim2.new(0.5, 0, 1, -90)
		l.Size = UDim2.new(0, 640, 0, 30)
		l.BackgroundColor3 = Color3.fromRGB(20, 40, 60)
		l.BackgroundTransparency = 0.3
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Font = Enum.Font.GothamBold
		l.TextScaled = true
		local corner = Instance.new("UICorner")
		corner.Parent = l
		l.Parent = g
		local d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale(0.5, 0.5)
		d.Size = UDim2.fromOffset(6, 6)
		d.BackgroundColor3 = Color3.new(1, 1, 1)
		d.Visible = false
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = d
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.new(0, 0, 0)
		edge.Parent = d
		d.Parent = g
		g.IgnoreGuiInset = true
		g.Parent = player:WaitForChild("PlayerGui")
		gui = g
		label = l
		dot = d
	end
	local health = player:GetAttribute("BalloonHealth")
	local l = label :: TextLabel
	l.Text = string.format(
		"Balloon: %s%% left  |  Space up, Q down  |  Click to fire  |  V first person",
		tostring(health or "?")
	)
	if dot then
		dot.Visible = inFirstPerson()
	end
end

local function setActive(on: boolean)
	if on == active then
		return
	end
	active = on
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if on then
		ContextActionService:BindActionAtPriority(
			RISE_ACTION,
			riseAction,
			true,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.Space,
			Enum.KeyCode.ButtonA
		)
		ContextActionService:SetTitle(RISE_ACTION, "Up")
		ContextActionService:BindActionAtPriority(
			SINK_ACTION,
			sinkAction,
			true,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.Q,
			Enum.KeyCode.LeftShift,
			Enum.KeyCode.ButtonB
		)
		ContextActionService:SetTitle(SINK_ACTION, "Down")
		ContextActionService:BindActionAtPriority(
			FIRE_ACTION,
			fireAction,
			true,
			Enum.ContextActionPriority.High.Value,
			Enum.UserInputType.MouseButton1,
			Enum.KeyCode.ButtonR2
		)
		ContextActionService:SetTitle(FIRE_ACTION, "Fire")
		ContextActionService:BindActionAtPriority(
			VIEW_ACTION,
			viewAction,
			true,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.V,
			Enum.KeyCode.ButtonY
		)
		ContextActionService:SetTitle(VIEW_ACTION, "Aim")
		savedMode = player.CameraMode
		if hum then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
	else
		ContextActionService:UnbindAction(RISE_ACTION)
		ContextActionService:UnbindAction(SINK_ACTION)
		ContextActionService:UnbindAction(FIRE_ACTION)
		ContextActionService:UnbindAction(VIEW_ACTION)
		burnerHidden = 0
		if savedMode then
			player.CameraMode = savedMode
			savedMode = nil
		end
		if hum then
			hum.CameraOffset = Vector3.zero
		end
		rising, sinking = false, false
		velocity = Vector3.zero
		if hum then
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	local remote = getRemote()
	local balloon = myBalloon()
	local root = balloon and balloon.PrimaryPart
	local lift = root and root:FindFirstChild("BalloonLift")
	local face = root and root:FindFirstChild("BalloonFacing")
	local flying = remote ~= nil and remote:GetAttribute("Flying") == true
	setHud(balloon ~= nil)
	if not (flying and root and lift and lift:IsA("LinearVelocity") and face and face:IsA("AlignOrientation")) then
		setActive(false)
		return
	end
	setActive(true)
	-- a shell burst near the balloon: the server names the push, this client (which owns the basket) applies it
	local joltId = (balloon :: Model):GetAttribute("JoltId")
	if joltId ~= lastJolt then
		lastJolt = joltId
		local jolt = (balloon :: Model):GetAttribute("Jolt")
		local basket = (balloon :: Model):FindFirstChild("Basket")
		if typeof(jolt) == "Vector3" and basket and basket:IsA("BasePart") then
			basket:ApplyImpulse(jolt * basket.AssemblyMass)
		end
	end
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not lift.Enabled then
		if hum then
			hum.CameraOffset = Vector3.zero
		end
		return -- popped: the server let go of the balloon
	end
	local camera = workspace.CurrentCamera
	local basket = (balloon :: Model):FindFirstChild("Basket")
	if basket and basket:IsA("BasePart") then
		-- the cannon swivels to the aim point; the server is told a few times a second so the others see it
		local sight = basket.CFrame * CFrame.new(0, 5.5, -3.05)
		local weld = basket:FindFirstChild("CannonAim")
		local aimBase = weld and weld:GetAttribute("Base")
		local target = aimPoint(balloon :: Model)
		if weld and weld:IsA("Weld") and typeof(aimBase) == "CFrame" and target then
			local swivelAt = basket.CFrame * aimBase
			local want = swivelAt:VectorToObjectSpace(target - swivelAt.Position)
			if want.Magnitude > 1 then
				local yaw = math.clamp(math.atan2(-want.X, -want.Z), -AIM_YAW, AIM_YAW)
				local pitch = math.clamp(math.atan2(want.Y, math.sqrt(want.X ^ 2 + want.Z ^ 2)), -AIM_DOWN, AIM_UP)
				weld.C0 = aimBase * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
				sight = basket.CFrame * weld.C0
				local now = os.clock()
				if now - sentAt > 0.12 and (math.abs(yaw - sentYaw) > 0.02 or math.abs(pitch - sentPitch) > 0.02) then
					sentAt, sentYaw, sentPitch = now, yaw, pitch;
					(remote :: RemoteEvent):FireServer("Aim", yaw, pitch)
				end
			end
		end
		-- the burner overhead is hidden from its own gunner in first person
		local hide = if inFirstPerson() then 1 else 0
		if hide ~= burnerHidden then
			burnerHidden = hide
			for _, d in ipairs((balloon :: Model):GetChildren()) do
				if d:IsA("BasePart") and (d.Name == "Burner" or d.Name == "BurnerStrut" or d.Name == "Flame") then
					d.LocalTransparencyModifier = hide
				end
			end
		end
		-- in first person the eye sits at the gunner's place whatever the avatar's size
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		local head = character and character:FindFirstChild("Head")
		if hum and hrp and hrp:IsA("BasePart") and head and head:IsA("BasePart") then
			if inFirstPerson() then
				-- the eye rides behind the cannon and turns with it, so the view is always along the barrel
				local eye = sight:PointToWorldSpace(EYE)
				-- the camera follows a point 1.5 above the root part, not the head itself
				local offset = hrp.CFrame:PointToObjectSpace(eye) - Vector3.new(0, 1.5, 0)
				hum.CameraOffset = hum.CameraOffset:Lerp(offset, math.min(1, dt * 12))
			else
				hum.CameraOffset = hum.CameraOffset:Lerp(Vector3.zero, math.min(1, dt * 12))
			end
		end
	end
	-- sideways input, relative to the camera
	local move = Vector3.zero
	-- keys first (a seated player's move vector can read as zero), then the touch / gamepad stick
	local function key(...: Enum.KeyCode): number
		for _, k in ipairs({ ... }) do
			if UserInputService:IsKeyDown(k) then
				return 1
			end
		end
		return 0
	end
	local mv = Vector3.new(
		key(Enum.KeyCode.D, Enum.KeyCode.Right) - key(Enum.KeyCode.A, Enum.KeyCode.Left),
		0,
		key(Enum.KeyCode.S, Enum.KeyCode.Down) - key(Enum.KeyCode.W, Enum.KeyCode.Up)
	)
	if mv.Magnitude < 0.05 and controls then
		mv = controls:GetMoveVector()
	end
	do
		if mv.Magnitude > 0.05 and camera then
			local look = camera.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)
			local right = flatLook:Cross(Vector3.yAxis)
			move = (right * mv.X - flatLook * mv.Z)
			if move.Magnitude > 1 then
				move = move.Unit
			end
		end
	end
	local up = (if rising then 1 else 0) - (if sinking then 1 else 0)
	-- a holed balloon climbs worse and slowly loses height on its own
	local damage = math.clamp(((balloon :: Model):GetAttribute("Damage") :: any) or 0, 0, 1)
	local climb = if up > 0 then V_SPEED * (1 - 0.55 * damage) else V_SPEED
	local target = move * H_SPEED * (1 - 0.25 * damage) + Vector3.new(0, up * climb - 3.5 * damage, 0)
	-- keep inside the arena and below the ceiling
	local maxR: number = ((remote :: RemoteEvent):GetAttribute("MaxR") :: any) or 200
	local maxY: number = ((remote :: RemoteEvent):GetAttribute("MaxHeight") :: any) or 140
	local p = root.Position
	local flat = Vector3.new(p.X, 0, p.Z)
	if flat.Magnitude > maxR then
		target += -flat.Unit * (flat.Magnitude - maxR + 4) * 2
	end
	if p.Y > maxY then
		target = Vector3.new(target.X, math.min(target.Y, -6), target.Z)
	end
	velocity = velocity:Lerp(target, math.min(1, dt * EASE))
	lift.VectorVelocity = velocity
	-- face where the camera looks (the cannon is on the front)
	if camera then
		local look = camera.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude > 0.01 then
			face.CFrame = CFrame.lookAt(Vector3.zero, flatLook.Unit)
		end
	end
end)

player:GetAttributeChangedSignal("BalloonHealth"):Connect(function()
	if gui then
		setHud(true)
	end
end)
