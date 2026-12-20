--!strict
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local REMOTE_NAME = "ChariotDodge"
local ACTION = "ChariotDodgeDive"
local DIVE_SPEED = 62
local DIVE_HOP = 16
local DIVE_ROLL = 0.38 -- seconds of rolling

local player = Players.LocalPlayer
local remote: RemoteEvent? = nil
local gui: ScreenGui? = nil
local button: TextButton? = nil
local popup: TextLabel? = nil
local down = false

local function parts(): (BasePart?, Humanoid?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if root and root:IsA("BasePart") then root else nil, hum
end

local function applyHit(vel: Vector3, spin: Vector3, seconds: number)
	local root, hum = parts()
	if not root or not hum then
		return
	end
	down = true
	hum:ChangeState(Enum.HumanoidStateType.Physics)
	root.AssemblyLinearVelocity = vel
	root.AssemblyAngularVelocity = spin
	task.delay(seconds, function()
		down = false
		if hum.Parent then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local function readyIn(): number
	local readyAt = player:GetAttribute("ChariotDiveReadyAt")
	return if typeof(readyAt) == "number" then readyAt - Workspace:GetServerTimeNow() else 0
end

local function dive()
	local r = remote
	local root, hum = parts()
	if not r or not r.Parent or not root or not hum or down or readyIn() > 0 then
		return
	end
	r:FireServer("Dive")
	local dir = hum.MoveDirection
	if dir.Magnitude < 0.1 then
		dir = root.CFrame.LookVector
	end
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	local right = Vector3.new(-dir.Z, 0, dir.X)
	down = true
	hum.PlatformStand = true
	root.AssemblyLinearVelocity = dir * DIVE_SPEED + Vector3.new(0, DIVE_HOP, 0)
	root.AssemblyAngularVelocity = right * (-2 * math.pi / DIVE_ROLL)
	task.delay(DIVE_ROLL, function()
		down = false
		if hum.Parent then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local function showPopup(text: string)
	local label = popup
	if not label then
		return
	end
	label.Text = text
	label.Visible = true
	task.delay(1.6, function()
		if label.Parent and label.Text == text then
			label.Visible = false
		end
	end)
end

local function stop()
	ContextActionService:UnbindAction(ACTION)
	if gui then
		gui:Destroy()
	end
	gui = nil
	button = nil
	popup = nil
	remote = nil
	down = false
end

local function start(r: RemoteEvent)
	stop()
	remote = r
	local g = Instance.new("ScreenGui")
	g.Name = "ChariotDodgeGui"
	g.ResetOnSpawn = false
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -20, 1, -110)
	b.Size = UDim2.fromOffset(190, 50)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 18
	b.Text = "Dive roll (Q)"
	b.BackgroundColor3 = Color3.fromRGB(150, 60, 30)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = b
	b.Activated:Connect(dive)
	b.Parent = g
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, 0, 0.3, 0)
	label.Size = UDim2.fromOffset(420, 44)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 225, 120)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 30
	label.Visible = false
	label.Parent = g
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
	button = b
	popup = label
	ContextActionService:BindAction(ACTION, function(_name, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			dive()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
	r.OnClientEvent:Connect(function(kind: any, a: any, b2: any, c: any)
		if kind == "Hit" then
			local fast = typeof(a) == "Vector3" and a.Magnitude < 400
			local turning = typeof(b2) == "Vector3" and b2.Magnitude < 60
			if fast and turning and typeof(c) == "number" and c > 0 and c < 6 then
				applyHit(a, b2, c)
			end
		elseif kind == "Dodge" then
			showPopup("CLOSE DODGE!  Speed boost +1 coin")
		end
	end)
end

ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == REMOTE_NAME and child:IsA("RemoteEvent") then
		start(child)
	end
end)
ReplicatedStorage.ChildRemoved:Connect(function(child)
	if child == remote then
		stop()
	end
end)
local existing = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if existing and existing:IsA("RemoteEvent") then
	start(existing)
end

task.spawn(function()
	while true do
		local b = button
		if b then
			local left = readyIn()
			if left > 0 then
				b.Text = string.format("Dive roll  %.0f", math.ceil(left))
				b.BackgroundColor3 = Color3.fromRGB(70, 50, 44)
			else
				b.Text = "Dive roll (Q)"
				b.BackgroundColor3 = Color3.fromRGB(150, 60, 30)
			end
		end
		task.wait(0.2)
	end
end)
