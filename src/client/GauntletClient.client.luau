--!strict
-- GauntletClient (LocalScript in StarterPlayerScripts)
-- For the Gladiator Gauntlet mini game. Does nothing unless the server is running it.
--   Shows this player's lives (player attribute "GauntletLives") at the bottom of the screen.
--   Applies the knockback the server sends when a trap hits this player (the player's own computer moves their
--   character). Remote: ReplicatedStorage.Gauntlet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAME = "Gauntlet"
local KNOCK_TIME = 0.35 -- seconds without control after a hit, so the knockback carries

local player = Players.LocalPlayer
local gui: ScreenGui? = nil
local label: TextLabel? = nil

local function showLives()
	local lives = player:GetAttribute("GauntletLives")
	if typeof(lives) ~= "number" then
		if gui then
			gui:Destroy()
			gui = nil
			label = nil
		end
		return
	end
	if not gui then
		local g = Instance.new("ScreenGui")
		g.Name = "GauntletLives"
		g.ResetOnSpawn = false
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 1)
		l.Position = UDim2.new(0.5, 0, 1, -24)
		l.Size = UDim2.fromOffset(260, 36)
		l.BackgroundColor3 = Color3.fromRGB(60, 20, 20)
		l.BackgroundTransparency = 0.3
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Font = Enum.Font.GothamBold
		l.TextSize = 20
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = l
		l.Parent = g
		g.Parent = player:WaitForChild("PlayerGui")
		gui = g
		label = l
	end
	if label then
		label.Text = "Lives: " .. string.rep("I ", math.max(0, lives)) .. "(" .. lives .. ")"
	end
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
	remote.OnClientEvent:Connect(function(kind: any, value: any)
		if kind == "Push" and typeof(value) == "Vector3" and value.Magnitude < 200 then
			applyPush(value)
		elseif kind == "Look" and typeof(value) == "Vector3" and value.Magnitude > 0.5 then
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local camera = workspace.CurrentCamera
			if root and camera then
				local dir = Vector3.new(value.X, 0, value.Z).Unit
				camera.CFrame = CFrame.lookAt(root.Position - dir * 16 + Vector3.new(0, 7, 0), root.Position + dir * 12)
			end
		end
	end)
end

player:GetAttributeChangedSignal("GauntletLives"):Connect(showLives)
showLives()
ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == REMOTE_NAME and child:IsA("RemoteEvent") then
		watch(child)
	end
end)
local existing = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if existing and existing:IsA("RemoteEvent") then
	watch(existing)
end
