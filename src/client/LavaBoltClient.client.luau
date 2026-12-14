--!strict
-- LavaBoltClient (LocalScript in StarterPlayerScripts)
-- Lightning bolt for the Lava Rising mini game. Does nothing unless the server is running it
-- (it creates ReplicatedStorage.LavaBolt for the round and removes it afterwards).
--   Press E, or tap the lightning button, to call a bolt down on the nearest player in front of you:
--   it knocks them back. The server picks the target, checks the cooldown and draws the bolt.
--   Also applies the knockback when this player is the one struck (the player's own computer moves
--   their character).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local REMOTE_NAME = "LavaBolt"
local ACTION = "LavaBoltStrike"
local KNOCK_TIME = 0.45 -- seconds without control after a hit, so the knockback carries

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local button: TextButton? = nil
local remote: RemoteEvent? = nil

local function applyPush(vel: Vector3)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	hum.PlatformStand = true
	root.AssemblyLinearVelocity = vel
	task.delay(KNOCK_TIME, function()
		if hum.Parent then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end)
end

local function refreshButton()
	if not button then
		return
	end
	local readyAt = player:GetAttribute("LavaBoltReadyAt")
	local left = if typeof(readyAt) == "number" then readyAt - Workspace:GetServerTimeNow() else 0
	if left > 0 then
		button.Text = string.format("Lightning (E)  %.0f", math.ceil(left))
		button.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
	else
		button.Text = "Lightning (E)"
		button.BackgroundColor3 = Color3.fromRGB(70, 90, 200)
	end
end

local function strike()
	local r = remote
	if not r or not r.Parent then
		return
	end
	local camera = Workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else Vector3.new(0, 0, -1)
	r:FireServer("Strike", look)
end

local function stop()
	ContextActionService:UnbindAction(ACTION)
	if gui then
		gui:Destroy()
	end
	gui = nil
	button = nil
	remote = nil
end

local function start(r: RemoteEvent)
	stop()
	remote = r
	local g = Instance.new("ScreenGui")
	g.Name = "LavaBoltGui"
	g.ResetOnSpawn = false
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -20, 1, -110)
	b.Size = UDim2.fromOffset(190, 50)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 20
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 240, 140)
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	b.Parent = g
	b.Activated:Connect(strike)
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
	button = b
	refreshButton()
	ContextActionService:BindAction(ACTION, function(_name, state)
		if state == Enum.UserInputState.Begin then
			strike()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
	r.OnClientEvent:Connect(function(kind: any, value: any)
		if kind == "Push" and typeof(value) == "Vector3" and value.Magnitude < 200 then
			applyPush(value)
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

-- keep the cooldown countdown on the button up to date
task.spawn(function()
	while true do
		refreshButton()
		task.wait(0.25)
	end
end)
