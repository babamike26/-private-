--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAME = "MedusaGaze"
local player = Players.LocalPlayer
local running: RBXScriptConnection? = nil

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- the camera backs out of the caught player's head, swings round to the front and holds on the statue
local function petrifyShot(statue: CFrame, seconds: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if running then
		running:Disconnect()
	end
	local head = statue.Position + Vector3.new(0, 1.5, 0)
	local fwd = Vector3.new(statue.LookVector.X, 0, statue.LookVector.Z).Unit
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local from = camera.CFrame
	local behind = CFrame.lookAt(head - fwd * 9 + Vector3.new(0, 3, 0), head)
	local t0 = os.clock()
	camera.CameraType = Enum.CameraType.Scriptable
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t >= seconds then
			conn:Disconnect()
			if running == conn then
				running = nil
			end
			camera.CameraType = Enum.CameraType.Custom
			return
		end
		if t < 0.7 then
			camera.CFrame = from:Lerp(behind, ease(t / 0.7))
		else
			local k = ease((t - 0.7) / 1.3)
			local angle = math.pi * (1 - k)
			local hold = ease((t - 2) / math.max(0.1, seconds - 2))
			local radius = 9 - k * 1 - hold * 2
			local dir = fwd * math.cos(angle) + right * math.sin(angle)
			camera.CFrame = CFrame.lookAt(head + dir * radius + Vector3.new(0, 3 - k * 2, 0), head)
		end
	end)
	running = conn
end

local function watch(remote: RemoteEvent)
	remote.OnClientEvent:Connect(function(kind: any, where: any, seconds: any)
		if kind == "Petrify" and typeof(where) == "CFrame" and typeof(seconds) == "number" and seconds > 0 and seconds < 10 then
			petrifyShot(where, seconds)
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
