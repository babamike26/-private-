--!strict
-- TorchThrowClient (LocalScript in StarterPlayerScripts)
-- Hot Potato Torch: while the server says you may throw the torch (player attribute "TorchThrow" is true),
-- shows a Throw button (E on keyboard, X / R2 on a controller, an on-screen button on phones) and a hint.
-- Pressing it tells the server which way you're looking; the server picks the player and checks everything.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
		label.Text = "You have the torch! Press E to throw it"
		label.Parent = gui
		gui.Parent = player:WaitForChild("PlayerGui")
		hint = gui
	elseif not on and hint then
		hint:Destroy()
		hint = nil
	end
end

local function throw(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = ReplicatedStorage:FindFirstChild("TorchThrow")
	local camera = workspace.CurrentCamera
	if remote and remote:IsA("RemoteEvent") and camera then
		remote:FireServer(camera.CFrame.LookVector)
	end
	return Enum.ContextActionResult.Sink
end

local function update()
	local canThrow = player:GetAttribute(ATTRIBUTE) == true
	if canThrow then
		ContextActionService:BindAction(ACTION, throw, true, Enum.KeyCode.E, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonR2)
		ContextActionService:SetTitle(ACTION, "Throw")
	else
		ContextActionService:UnbindAction(ACTION)
	end
	showHint(canThrow)
end

player:GetAttributeChangedSignal(ATTRIBUTE):Connect(update)
update()
