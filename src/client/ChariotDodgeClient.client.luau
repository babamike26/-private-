--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAME = "ChariotDodge"
local TUMBLE_TIME = 1.5

local player = Players.LocalPlayer

local function applyHit(vel: Vector3, spin: Vector3)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then
		return
	end
	hum.PlatformStand = true
	root.AssemblyLinearVelocity = vel
	root.AssemblyAngularVelocity = spin
	task.delay(TUMBLE_TIME, function()
		if hum.Parent then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local function watch(remote: RemoteEvent)
	remote.OnClientEvent:Connect(function(kind: any, vel: any, spin: any)
		local fast = typeof(vel) == "Vector3" and vel.Magnitude < 400
		if kind == "Hit" and fast and typeof(spin) == "Vector3" and spin.Magnitude < 60 then
			applyHit(vel, spin)
		end
	end)
end

ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == REMOTE_NAME and child:IsA("RemoteEvent") then
		watch(child)
	end
end)
local existing = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if existing and existing:IsA("RemoteEvent") then
	watch(existing)
end
