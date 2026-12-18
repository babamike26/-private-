--!strict
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local REMOTE_NAME = "ShieldWall"
local FRONT_ACTION = "ShieldWallFront"
local OVERHEAD_ACTION = "ShieldWallOverhead"

local player = Players.LocalPlayer

local gui: ScreenGui? = nil
local hint: TextLabel? = nil
local banner: TextLabel? = nil
local bar: Frame? = nil
local bound = false
local volleyToken = 0

local function label(parent: Instance, size: UDim2, pos: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = size
	l.Position = pos
	l.BackgroundColor3 = Color3.fromRGB(40, 24, 16)
	l.BackgroundTransparency = 0.25
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.TextScaled = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = l
	l.Parent = parent
	return l
end

local function ensureGui()
	if gui then
		return
	end
	local g = Instance.new("ScreenGui")
	g.Name = "ShieldWallHud"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = true
	hint = label(g, UDim2.fromOffset(420, 34), UDim2.new(0.5, 0, 1, -40), 18)
	local b = label(g, UDim2.fromOffset(460, 70), UDim2.fromScale(0.5, 0.3), 34)
	b.Visible = false
	banner = b
	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.Position = UDim2.new(0.5, 0, 1, 4)
	track.Size = UDim2.new(1, 0, 0, 8)
	track.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	track.BorderSizePixel = 0
	track.Parent = b
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(232, 190, 70)
	fill.BorderSizePixel = 0
	fill.Parent = track
	bar = fill
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
end

local function setHint(text: string)
	ensureGui()
	if hint then
		hint.Text = text
	end
end

local function bind(remote: RemoteEvent)
	if bound then
		return
	end
	bound = true
	local function handler(dir: string)
		return function(_, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				remote:FireServer("Raise", dir)
			end
			return Enum.ContextActionResult.Pass
		end
	end
	ContextActionService:BindAction(FRONT_ACTION, handler("Front"), true, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
	ContextActionService:SetTitle(FRONT_ACTION, "Front")
	ContextActionService:SetPosition(FRONT_ACTION, UDim2.new(1, -230, 1, -150))
	ContextActionService:BindAction(OVERHEAD_ACTION, handler("Overhead"), true, Enum.KeyCode.E, Enum.KeyCode.ButtonR1)
	ContextActionService:SetTitle(OVERHEAD_ACTION, "Up")
	ContextActionService:SetPosition(OVERHEAD_ACTION, UDim2.new(1, -140, 1, -210))
	setHint("Shields: Q = FRONT   E = OVERHEAD")
end

local function unbind()
	if bound then
		ContextActionService:UnbindAction(FRONT_ACTION)
		ContextActionService:UnbindAction(OVERHEAD_ACTION)
		bound = false
		setHint("You are out of the wall.")
	end
end

local function teardown()
	unbind()
	if gui then
		gui:Destroy()
		gui = nil
		hint = nil
		banner = nil
		bar = nil
	end
end

local function showVolley(dir: string, warnTime: number)
	ensureGui()
	local b, fill = banner, bar
	if not b or not fill then
		return
	end
	volleyToken += 1
	local token = volleyToken
	b.Text = if dir == "Front" then "ARROWS AHEAD!  FRONT [Q]" else "ARROWS ABOVE!  OVERHEAD [E]"
	b.BackgroundColor3 = if dir == "Front" then Color3.fromRGB(150, 40, 30) else Color3.fromRGB(40, 60, 150)
	b.Visible = true
	fill.Size = UDim2.fromScale(1, 1)
	TweenService:Create(fill, TweenInfo.new(warnTime, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
	task.delay(warnTime + 0.4, function()
		if token == volleyToken and banner then
			banner.Visible = false
		end
	end)
end

local function showHit(stun: number)
	ensureGui()
	local b = banner
	if b then
		volleyToken += 1
		local token = volleyToken
		b.Text = "HIT! Stunned"
		b.BackgroundColor3 = Color3.fromRGB(90, 20, 20)
		b.Visible = true
		task.delay(math.clamp(stun, 0, 5), function()
			if token == volleyToken and banner then
				banner.Visible = false
			end
		end)
	end
	local camera = Workspace.CurrentCamera
	if camera then
		task.spawn(function()
			for i = 1, 8 do
				local k = (8 - i) / 8 * 0.6
				camera.CFrame *= CFrame.new(math.random(-10, 10) / 10 * k, math.random(-10, 10) / 10 * k, 0)
				task.wait()
			end
		end)
	end
end

local function watch(remote: RemoteEvent)
	local conns: { RBXScriptConnection } = {}
	local function phase()
		local p = remote:GetAttribute("Phase")
		if p == "Over" then
			teardown()
		end
	end
	table.insert(conns, remote:GetAttributeChangedSignal("Phase"):Connect(phase))
	table.insert(
		conns,
		remote.OnClientEvent:Connect(function(kind: any, a: any, b: any)
			if kind == "Join" then
				setHint(
					if a == true
						then "Step on a glowing slot in your lane!"
						else "The legions are full. Watch this round!"
				)
			elseif kind == "Locked" then
				if a == true then
					bind(remote)
				else
					unbind()
				end
			elseif kind == "Volley" and (a == "Front" or a == "Overhead") and type(b) == "number" then
				if bound then
					showVolley(a, math.clamp(b, 0.2, 5))
				end
			elseif kind == "Hit" and type(a) == "number" then
				showHit(a)
			end
		end)
	)
	table.insert(
		conns,
		remote.AncestryChanged:Connect(function()
			if not remote.Parent then
				teardown()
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
