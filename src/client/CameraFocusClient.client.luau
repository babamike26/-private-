-- Turns the camera to look at a spot when a mini game asks (e.g. at the siege tower at the start of Lava Rising)
local Players = game:GetService("Players")
local ev = game:GetService("ReplicatedStorage"):WaitForChild("CameraFocus")
ev.OnClientEvent:Connect(function(target)
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if not root or not cam or typeof(target) ~= "Vector3" then
		return
	end
	task.wait(0.15)
	local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
	if flat.Magnitude < 1 then
		return
	end
	local dir = flat.Unit
	cam.CFrame = CFrame.lookAt(root.Position - dir * 14 + Vector3.new(0, 7, 0), target)
end)
