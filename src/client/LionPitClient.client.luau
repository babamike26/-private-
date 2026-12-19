--!strict
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAME = "LionPit"
local SHOVE_ACTION = "LionPitShove"
local KNOCK_TIME = 0.35

local player = Players.LocalPlayer
local hint: ScreenGui? = nil
local bound = false

local function showHint(on: boolean)
	if on and not hint then
		local gui = Instance.new("ScreenGui")
		gui.Name = "LionPitHint"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -24)
		label.Size = UDim2.fromOffset(340, 34)
		label.BackgroundColor3 = Color3.fromRGB(60, 36, 20)
		label.BackgroundTransparency = 0.3
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Font = Enum.Font.GothamBold
		label.TextSize = 18
		label.Text = "Click to SHOVE  |  Stay above the lions!"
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

type Rig = {
	root: BasePart,
	welds: { [string]: Weld },
	base: { [string]: CFrame },
	last: Vector3,
	speed: number,
	phase: number,
	seed: number,
}

local rigs: { [Instance]: Rig } = {}

local function rigFor(model: Instance): Rig?
	local rig = rigs[model]
	if rig then
		return rig
	end
	local root = model:FindFirstChild("Body")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local made: Rig = {
		root = root,
		welds = {},
		base = {},
		last = root.Position,
		speed = 0,
		phase = math.random() * 6,
		seed = math.random() * 6,
	}
	rigs[model] = made
	return made
end

local function turn(rig: Rig, name: string, x: number, y: number)
	local weld = rig.welds[name]
	if not weld then
		local found = rig.root:FindFirstChild(name)
		if not found or not found:IsA("Weld") then
			return
		end
		weld = found
		rig.welds[name] = found
		rig.base[name] = found.C0
	end
	weld.C0 = rig.base[name] * CFrame.Angles(x, y, 0)
end

RunService.RenderStepped:Connect(function(dt)
	local arenas = workspace:FindFirstChild("Arenas")
	local folder = arenas and arenas:FindFirstChild("LionPit")
	if not folder then
		if next(rigs) then
			table.clear(rigs)
		end
		return
	end
	local now = os.clock()
	for _, model in ipairs(folder:GetChildren()) do
		if model.Name == "Lion" then
			local rig = rigFor(model)
			if rig then
				local pos = rig.root.Position
				local moved = Vector3.new(pos.X - rig.last.X, 0, pos.Z - rig.last.Z).Magnitude
				rig.last = pos
				rig.speed += (moved / math.max(dt, 0.001) - rig.speed) * math.min(1, dt * 8)
				rig.phase += rig.speed * dt * 0.42
				local pose = model:GetAttribute("Pose")
				local sway = math.sin(now * 2.2 + rig.seed) * 0.35
				if pose == "leap" then
					turn(rig, "LegFL", 1.1, 0)
					turn(rig, "LegFR", 1.0, 0)
					turn(rig, "LegBL", -1.0, 0)
					turn(rig, "LegBR", -0.9, 0)
					turn(rig, "Jaw", -0.5, 0)
					turn(rig, "Tail", -0.5, sway * 0.5)
				elseif pose == "crouch" then
					turn(rig, "LegFL", 0.55, 0)
					turn(rig, "LegFR", 0.55, 0)
					turn(rig, "LegBL", -0.45, 0)
					turn(rig, "LegBR", -0.45, 0)
					turn(rig, "Jaw", -0.25, 0)
					turn(rig, "Tail", 0.3, sway * 2)
				elseif pose == "perch" then
					turn(rig, "LegFL", 0, 0)
					turn(rig, "LegFR", 0, 0)
					turn(rig, "LegBL", 0, 0)
					turn(rig, "LegBR", 0, 0)
					turn(rig, "Jaw", -0.55, 0)
					turn(rig, "Tail", 0, sway)
				else
					local amp = math.clamp(rig.speed / 10, 0, 1) * 0.75
					turn(rig, "LegFL", math.sin(rig.phase) * amp, 0)
					turn(rig, "LegFR", math.sin(rig.phase + 0.6) * amp, 0)
					turn(rig, "LegBL", math.sin(rig.phase + math.pi) * amp, 0)
					turn(rig, "LegBR", math.sin(rig.phase + math.pi + 0.6) * amp, 0)
					turn(rig, "Jaw", -0.12 - 0.1 * math.sin(now * 3 + rig.seed), 0)
					turn(rig, "Tail", 0, sway)
				end
			end
		end
	end
	for model in pairs(rigs) do
		if not model.Parent then
			rigs[model] = nil
		end
	end
end)
