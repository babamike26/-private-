--!strict
-- TorchThrowClient (LocalScript in StarterPlayerScripts)
-- Hot Potato Torch: while the server says you may throw the torch (player attribute "TorchThrow" is true),
-- shows a Throw button (left mouse button, X / R2 on a controller, an on-screen button on phones) and a hint.
-- Pressing it tells the server which way you're aiming (where the mouse points, or the middle of the screen on
-- a controller or phone); the server throws the torch that way and checks everything.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ACTION = "ThrowTorch"
local ATTRIBUTE = "TorchThrow"

local player = Players.LocalPlayer

local hint: ScreenGui? = nil

local function showHint(on: boolean)
	if on and not hint then
		local gui = Instance.new("ScreenGui")
		gui.Name = "TorchThrowHint"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -110)
		label.Size = UDim2.fromOffset(360, 36)
		label.BackgroundColor3 = Color3.fromRGB(60, 25, 10)
		label.BackgroundTransparency = 0.25
		label.TextColor3 = Color3.fromRGB(255, 200, 90)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Text = "You have the torch! Aim and left click to throw it (1 per round)"
		label.Parent = gui
		gui.Parent = player:WaitForChild("PlayerGui")
		hint = gui
	elseif not on and hint then
		hint:Destroy()
		hint = nil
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

local function throw(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = ReplicatedStorage:FindFirstChild("TorchThrow")
	local aim = aimDirection(input)
	if remote and remote:IsA("RemoteEvent") and aim then
		remote:FireServer(aim)
	end
	return Enum.ContextActionResult.Sink
end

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
	end
	showHint(canThrow)
end

player:GetAttributeChangedSignal(ATTRIBUTE):Connect(update)
update()
