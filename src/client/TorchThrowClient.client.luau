--!strict
-- TorchThrowClient (LocalScript in StarterPlayerScripts)
-- Hot Potato Torch: while the server says you may throw the torch (player attribute "TorchThrow" is true),
-- shows a Throw button (left mouse button, X / R2 on a controller, an on-screen button on phones) and a hint.
-- Holding it charges the throw and letting go tells the server how full the charge was and which way you're aiming (where the mouse points, or the middle of the screen on
-- a controller or phone); the server throws the torch that way and checks everything.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ACTION = "ThrowTorch"
local ATTRIBUTE = "TorchThrow"
local CHARGE_FULL = 1.2 -- seconds of holding for the longest throw

local player = Players.LocalPlayer

local hint: ScreenGui? = nil
local bar: Frame? = nil
local chargeStart: number? = nil

local function showHint(on: boolean)
	if on and not hint then
		local gui = Instance.new("ScreenGui")
		gui.Name = "TorchThrowHint"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -110)
		label.Size = UDim2.fromOffset(470, 36)
		label.BackgroundColor3 = Color3.fromRGB(60, 25, 10)
		label.BackgroundTransparency = 0.25
		label.TextColor3 = Color3.fromRGB(255, 200, 90)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Text = "You have the torch! Hold left click to charge, let go to throw (1 per round)"
		label.Parent = gui
		local back = Instance.new("Frame")
		back.AnchorPoint = Vector2.new(0.5, 1)
		back.Position = UDim2.new(0.5, 0, 1, -92)
		back.Size = UDim2.fromOffset(360, 12)
		back.BackgroundColor3 = Color3.fromRGB(40, 18, 8)
		back.BackgroundTransparency = 0.25
		back.BorderSizePixel = 0
		back.Parent = gui
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(255, 160, 50)
		fill.BorderSizePixel = 0
		fill.Parent = back
		bar = fill
		gui.Parent = player:WaitForChild("PlayerGui")
		hint = gui
	elseif not on and hint then
		hint:Destroy()
		hint = nil
		bar = nil
	end
end

-- the direction from just above your head to whatever you're pointing at
local function aimDirection(input: InputObject): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray: Ray
	if
		(input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Keyboard)
		and UserInputService.MouseEnabled
	then
		local mouse = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	else
		ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	end
	local character = player.Character
	local skip: { Instance } = {}
	if character then
		table.insert(skip, character)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local point = ray.Origin + ray.Direction * 120
	for _ = 1, 4 do
		params.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		if not hit then
			break
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if model and model.Name == "Torch" then
			table.insert(skip, model) -- look past the torch itself
		else
			point = hit.Position
			break
		end
	end
	local head = character and character:FindFirstChild("Head")
	local from = if head and head:IsA("BasePart") then head.Position + Vector3.new(0, 3, 0) else ray.Origin
	local d = point - from
	return if d.Magnitude > 0.1 then d.Unit else ray.Direction.Unit
end

local function chargeNow(): number
	local started = chargeStart
	return if started then math.clamp((os.clock() - started) / CHARGE_FULL, 0, 1) else 0
end

-- press and hold to charge, let go to throw: the longer the hold, the farther it flies
local function throw(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		chargeStart = os.clock()
		return Enum.ContextActionResult.Sink
	end
	if state ~= Enum.UserInputState.End or not chargeStart then
		return Enum.ContextActionResult.Pass
	end
	local charge = chargeNow()
	chargeStart = nil
	local remote = ReplicatedStorage:FindFirstChild("TorchThrow")
	local aim = aimDirection(input)
	if remote and remote:IsA("RemoteEvent") and aim then
		remote:FireServer(aim, charge)
	end
	return Enum.ContextActionResult.Sink
end

RunService.RenderStepped:Connect(function()
	local fill = bar
	if fill then
		local charge = chargeNow()
		fill.Size = UDim2.fromScale(charge, 1)
		fill.BackgroundColor3 = if charge >= 1 then Color3.fromRGB(255, 70, 40) else Color3.fromRGB(255, 160, 50)
	end
end)

local function update()
	local canThrow = player:GetAttribute(ATTRIBUTE) == true
	if canThrow then
		ContextActionService:BindAction(
			ACTION,
			throw,
			true,
			Enum.UserInputType.MouseButton1,
			Enum.KeyCode.ButtonX,
			Enum.KeyCode.ButtonR2
		)
		ContextActionService:SetTitle(ACTION, "Throw")
	else
		ContextActionService:UnbindAction(ACTION)
		chargeStart = nil
	end
	showHint(canThrow)
end

-- caught in a blast (player attribute "TorchRagdollUntil", a server time): thrown limp, and the camera is
-- locked to first person until you get up or are out
local RAGDOLL_ATTRIBUTE = "TorchRagdollUntil"
local BLAST_ATTRIBUTE = "TorchBlastVelocity"
local ragdollRun = 0
local savedMode: Enum.CameraMode? = nil

local function endRagdoll()
	if savedMode then
		player.CameraMode = savedMode
		savedMode = nil
		-- leaving first person does not move the camera back by itself: push it out, then free the zoom again
		local minZoom = player.CameraMinZoomDistance
		player.CameraMinZoomDistance = 12
		task.delay(0.3, function()
			player.CameraMinZoomDistance = minZoom
		end)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
end

local function ragdollChanged()
	local untilTime = player:GetAttribute(RAGDOLL_ATTRIBUTE)
	local left = if typeof(untilTime) == "number" then untilTime - workspace:GetServerTimeNow() else 0
	ragdollRun += 1
	local run = ragdollRun
	if left <= 0 then
		endRagdoll()
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		local velocity = player:GetAttribute(BLAST_ATTRIBUTE)
		if typeof(velocity) == "Vector3" then
			root.AssemblyLinearVelocity = velocity
			root.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-5, 5), math.random(-8, 8))
		end
	end
	if not savedMode then
		savedMode = player.CameraMode
	end
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	task.delay(left, function()
		if run == ragdollRun then
			endRagdoll()
		end
	end)
end

player:GetAttributeChangedSignal(RAGDOLL_ATTRIBUTE):Connect(ragdollChanged)
player.CharacterAdded:Connect(endRagdoll)

player:GetAttributeChangedSignal(ATTRIBUTE):Connect(update)
update()
