--!strict
-- SpinningCubeClient (LocalScript in StarterPlayerScripts)
-- Spinning Cube: while the cube is turning (the remote's attribute "Phase" is "Spin") left click (R2 on a
-- controller, a button on phones) shoves the player in front of you; a shove you receive is applied here,
-- because this computer simulates your own character. When you fall off (player attribute "CubeFallUntil",
-- a server time) you go limp and the camera is locked to first person until you are out.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAME = "SpinningCube"
local SHOVE_ACTION = "SpinningCubeShove"
local KNOCK_TIME = 0.35
local FALL_ATTRIBUTE = "CubeFallUntil"

local player = Players.LocalPlayer
local hint: ScreenGui? = nil
local bound = false

local function showHint(on: boolean)
	if on and not hint then
		local gui = Instance.new("ScreenGui")
		gui.Name = "SpinningCubeHint"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -24)
		label.Size = UDim2.fromOffset(380, 34)
		label.BackgroundColor3 = Color3.fromRGB(20, 40, 70)
		label.BackgroundTransparency = 0.3
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 18
		label.Text = "Left click to SHOVE  |  Brace against the posts"
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = label
		label.Parent = gui
		gui.Parent = player:WaitForChild("PlayerGui")
		hint = gui
	elseif not on and hint then
		hint:Destroy()
		hint = nil
	end
end

local function unbind()
	if bound then
		ContextActionService:UnbindAction(SHOVE_ACTION)
		bound = false
	end
	showHint(false)
end

local function bind(remote: RemoteEvent)
	if bound then
		return
	end
	bound = true
	ContextActionService:BindAction(SHOVE_ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			remote:FireServer("Shove")
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2)
	ContextActionService:SetTitle(SHOVE_ACTION, "Shove")
	ContextActionService:SetPosition(SHOVE_ACTION, UDim2.new(1, -170, 1, -150))
	showHint(true)
end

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

local function watch(remote: RemoteEvent)
	local conns: { RBXScriptConnection } = {}
	local function phase()
		if remote:GetAttribute("Phase") == "Spin" then
			bind(remote)
		else
			unbind()
		end
	end
	table.insert(conns, remote:GetAttributeChangedSignal("Phase"):Connect(phase))
	table.insert(
		conns,
		remote.OnClientEvent:Connect(function(kind: any, value: any)
			if kind == "Push" and typeof(value) == "Vector3" and value.Magnitude < 200 then
				applyPush(value)
			end
		end)
	)
	table.insert(
		conns,
		remote.AncestryChanged:Connect(function()
			if not remote.Parent then
				unbind()
				for _, c in ipairs(conns) do
					c:Disconnect()
				end
			end
		end)
	)
	phase()
end

ReplicatedStorage.ChildAdded:Connect(function(child: Instance)
	if child.Name == REMOTE_NAME and child:IsA("RemoteEvent") then
		watch(child)
	end
end)
local existing = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if existing and existing:IsA("RemoteEvent") then
	watch(existing)
end

-- falling off the cube: limp, and in first person all the way down
local fallRun = 0
local savedMode: Enum.CameraMode? = nil

local function endFall()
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

local function fallChanged()
	local untilTime = player:GetAttribute(FALL_ATTRIBUTE)
	local left = if typeof(untilTime) == "number" then untilTime - workspace:GetServerTimeNow() else 0
	fallRun += 1
	local run = fallRun
	if left <= 0 then
		endFall()
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
	if not savedMode then
		savedMode = player.CameraMode
	end
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	task.delay(left, function()
		if run == fallRun then
			endFall()
		end
	end)
end

player:GetAttributeChangedSignal(FALL_ATTRIBUTE):Connect(fallChanged)
player.CharacterAdded:Connect(endFall)
