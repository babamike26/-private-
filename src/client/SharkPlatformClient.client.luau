--!strict
-- SharkPlatformClient (LocalScript in StarterPlayerScripts)
-- Controls for the Shark Platform mini game. Does nothing unless ReplicatedStorage.SharkPlatform exists.
--   Click (or the Shove button on touch screens, or R2 on a controller) to shove the player in front of you.
--   When the server says this player was shoved or hit by a shark's ram, the push is applied here, because the
--   player's own computer moves their character.
-- The server picks who gets shoved and how hard; this script only sends "Shove" and applies pushes it is sent.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAME = "SharkPlatform"
local SHOVE_ACTION = "SharkPlatformShove"
local KNOCK_TIME = 0.35 -- seconds without control after a push, so the push carries

local player = Players.LocalPlayer

local hint: ScreenGui? = nil
local bound = false

local function showHint(on: boolean)
	if on and not hint then
		local gui = Instance.new("ScreenGui")
		gui.Name = "SharkPlatformHint"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -24)
		label.Size = UDim2.fromOffset(320, 34)
		label.BackgroundColor3 = Color3.fromRGB(20, 40, 60)
		label.BackgroundTransparency = 0.3
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 18
		label.Text = "Click to SHOVE  |  Stay out of the water!"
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

local function unbind()
	if bound then
		ContextActionService:UnbindAction(SHOVE_ACTION)
		bound = false
	end
	showHint(false)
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
		if remote:GetAttribute("Phase") == "Fight" then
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
	-- a character that stands still falls asleep and stops following the rocking raft, so it sinks into the
	-- deck: a nudge too small to see keeps it awake for the round
	local flip = 1
	table.insert(
		conns,
		RunService.Heartbeat:Connect(function()
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and not root.Anchored then
				flip = -flip
				root.AssemblyLinearVelocity += Vector3.new(0, 0.03 * flip, 0)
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

ReplicatedStorage.ChildAdded:Connect(function(child)
	if child.Name == REMOTE_NAME and child:IsA("RemoteEvent") then
		watch(child)
	end
end)
local existing = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if existing and existing:IsA("RemoteEvent") then
	watch(existing)
end
