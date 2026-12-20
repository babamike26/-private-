--!strict
-- LavaBoltClient (LocalScript in StarterPlayerScripts)
-- Lightning bolt for the Lava Rising mini game. Does nothing unless the server is running it
-- (it creates ReplicatedStorage.LavaBolt for the round and removes it afterwards).
--   Click (or press E) to shoot a bolt from your hand towards the mouse; hold it to charge a stronger bolt
--   (you walk slowly while charging); on touch screens the lightning button
--   shoots where the camera looks. The first player near the bolt's path is knocked back. The server picks
--   the target, checks the cooldown and draws the bolt.
--   Also applies the knockback when this player is the one struck (the player's own computer moves
--   their character).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local REMOTE_NAME = "LavaBolt"
local ACTION = "LavaBoltStrike"
local KNOCK_TIME = 0.45 -- seconds without control after a hit, so the knockback carries
local CHARGE_AFTER = 0.25 -- holding longer than this starts a charge
local CHARGE_FULL = 1.5 -- seconds of holding for a full charge
local CHARGE_WALK = 6 -- walk speed while charging

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local gui: ScreenGui? = nil
local button: TextButton? = nil
local remote: RemoteEvent? = nil
local holdStart: number? = nil
local holdMouse = false
local slowed = false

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
	local held = holdStart
	if held and os.clock() - held > CHARGE_AFTER then
		local charge = math.clamp((os.clock() - held - CHARGE_AFTER) / (CHARGE_FULL - CHARGE_AFTER), 0, 1)
		button.Text = if charge >= 1 then "FULL CHARGE!" else string.format("Charging %d%%", math.floor(charge * 100))
		button.BackgroundColor3 = Color3.fromRGB(70, 90, 200):Lerp(Color3.fromRGB(255, 230, 110), charge)
		return
	end
	local readyAt = player:GetAttribute("LavaBoltReadyAt")
	local left = if typeof(readyAt) == "number" then readyAt - Workspace:GetServerTimeNow() else 0
	if left > 0 then
		button.Text = string.format("Lightning  %.0f", math.ceil(left))
		button.BackgroundColor3 = Color3.fromRGB(50, 50, 70)
	else
		button.Text = "Lightning: Left Click (hold to charge)"
		button.BackgroundColor3 = Color3.fromRGB(70, 90, 200)
	end
end

-- where the bolt should go: the 3D point under the mouse, or (touch / no mouse) 40 studs ahead of the camera
local function aimPoint(useMouse: boolean): Vector3
	local camera = Workspace.CurrentCamera
	if useMouse and UserInputService.MouseEnabled then
		return mouse.Hit.Position
	end
	local cf = if camera then camera.CFrame else CFrame.new()
	return cf.Position + cf.LookVector * 40
end

local function setSlow(on: boolean)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if on and not slowed and hum then
		slowed = true
		hum.WalkSpeed = CHARGE_WALK
	elseif not on and slowed then
		slowed = false
		if hum then
			hum.WalkSpeed = 16
		end
	end
end

local function strike(useMouse: boolean, charge: number)
	local r = remote
	if not r or not r.Parent then
		return
	end
	r:FireServer("Strike", aimPoint(useMouse), charge)
end

local function beginHold(useMouse: boolean)
	if not remote or holdStart then
		return
	end
	holdStart = os.clock()
	holdMouse = useMouse
end

local function endHold()
	local held = holdStart
	if not held then
		return
	end
	holdStart = nil
	setSlow(false)
	local t = os.clock() - held
	strike(holdMouse, math.clamp((t - CHARGE_AFTER) / (CHARGE_FULL - CHARGE_AFTER), 0, 1))
end

local function stop()
	ContextActionService:UnbindAction(ACTION)
	holdStart = nil
	setSlow(false)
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
	b.Size = UDim2.fromOffset(330, 50)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 17
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 240, 140)
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	b.Parent = g
	b.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			beginHold(false)
		end
	end)
	b.InputEnded:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			endHold()
		end
	end)
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
	button = b
	refreshButton()
	ContextActionService:BindAction(ACTION, function(_name, state, input)
		if state == Enum.UserInputState.Begin then
			beginHold(input.KeyCode == Enum.KeyCode.E)
		elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
			endHold()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
	r.OnClientEvent:Connect(function(kind: any, value: any)
		if kind == "Push" and typeof(value) == "Vector3" and value.Magnitude < 200 then
			applyPush(value)
		end
	end)
end

-- left click shoots towards the mouse (clicks on buttons and other UI don't count)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not remote then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		beginHold(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		endHold()
	end
end)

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
		local held = holdStart
		if held and os.clock() - held > CHARGE_AFTER then
			setSlow(true)
		end
		task.wait(0.1)
	end
end)
