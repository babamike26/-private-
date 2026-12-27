-- AdminClient (LocalScript in StarterPlayer > StarterPlayerScripts)
-- The Admin Mode panel. It only appears for admins (see AdminServer).
-- While Admin Mode is on you are left out of the mini games and can:
--   F = fly on/off    N = walk through walls on/off
--   while flying: WASD to move where you look, Space or E = up, Q or Left Ctrl = down
-- Turning Admin Mode off puts you back in the Emperor's Box.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("AdminRemote")

-- Wait for the server to say whether we are an admin
while player:GetAttribute("IsAdmin") == nil do
	player:GetAttributeChangedSignal("IsAdmin"):Wait()
end
if not player:GetAttribute("IsAdmin") then
	return
end

-- Reads W/A/S/D (and arrow keys) as a direction relative to the camera
local function getMoveVector()
	local v = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		v += Vector3.new(0, 0, -1)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		v += Vector3.new(0, 0, 1)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		v += Vector3.new(-1, 0, 0)
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		v += Vector3.new(1, 0, 0)
	end
	if v.Magnitude > 0 then
		v = v.Unit
	end
	return v
end

local ADMIN_WALKSPEED = 50
local NORMAL_WALKSPEED = 16
local FLY_SPEEDS = { { "Slow", 40 }, { "Medium", 120 }, { "Fast", 350 } }

local adminOn, flying, noclip = false, false, false
local speedIndex = 2
local savedCollisions = {}

local function getCharacter()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, root
end

local function teleportTo(position)
	local character = getCharacter()
	if character and position then
		character:PivotTo(CFrame.new(position))
		local _, _, root = getCharacter()
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

-- Finds the top of a model or part in the map, so teleports land on it
local function topOf(path)
	local obj = workspace
	for _, name in ipairs(path) do
		obj = obj and obj:FindFirstChild(name)
	end
	if not obj then
		return nil
	end
	if obj:IsA("BasePart") then
		return obj.Position + Vector3.new(0, obj.Size.Y / 2 + 5, 0)
	end
	local cf, size = obj:GetBoundingBox()
	return cf.Position + Vector3.new(0, size.Y / 2 + 5, 0)
end

local function boxPosition()
	local spawn = workspace:FindFirstChild("Lobby") and workspace.Lobby:FindFirstChild("LobbySpawn")
	return spawn and spawn.Position + Vector3.new(0, 4, 0)
end

local DESTINATIONS = {
	{ "Emperor's Box", boxPosition },
	{
		"Arena floor (center)",
		function()
			return Vector3.new(0, 8, 0)
		end,
	},
	{
		"Top of the Colosseum",
		function()
			return Vector3.new(0, 195, -363)
		end,
	},
	{
		"Outside the south gate",
		function()
			return Vector3.new(0, 6, -420)
		end,
	},
	{
		"Triumphal arch",
		function()
			return topOf({ "RomeCity", "Avenue", "ArchStatue" })
		end,
	},
	{
		"Temple of Jupiter",
		function()
			return topOf({ "RomeCity", "Temples", "TempleOfJupiter" })
		end,
	},
	{
		"Palace",
		function()
			return topOf({ "RomeCity", "Temples", "Palace" })
		end,
	},
	{
		"Pantheon",
		function()
			return topOf({ "RomeCity", "Temples", "Pantheon" })
		end,
	},
	{
		"Watchtower",
		function()
			return topOf({ "RomeCity", "Watchtower", "Platform" })
		end,
	},
	{
		"Aqueduct",
		function()
			return topOf({ "RomeCity", "Aqueduct", "WaterTower" })
		end,
	},
	{
		"Colosseum aqueduct",
		function()
			return topOf({ "RomeCity", "ColosseumAqueduct", "Castellum" })
		end,
	},
}

-- ===== The on-screen panel =====
local gui = Instance.new("ScreenGui")
gui.Name = "AdminGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local GOLD_TEXT = Color3.fromRGB(255, 225, 150)

local function style(element, color)
	element.BackgroundColor3 = color or Color3.fromRGB(60, 20, 20)
	element.BackgroundTransparency = 0.1
	element.TextColor3 = GOLD_TEXT
	element.Font = Enum.Font.GothamBold
	element.TextScaled = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = element
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 5)
	pad.PaddingBottom = UDim.new(0, 5)
	pad.Parent = element
end

local toggle = Instance.new("TextButton")
toggle.Name = "AdminToggle"
toggle.AnchorPoint = Vector2.new(0, 1)
toggle.Position = UDim2.new(0, 12, 1, -12)
toggle.Size = UDim2.new(0, 170, 0, 40)
toggle.Text = "ADMIN MODE: OFF"
style(toggle, Color3.fromRGB(40, 40, 45))
toggle.Parent = gui

local panel = Instance.new("ScrollingFrame")
panel.Name = "AdminPanel"
panel.AnchorPoint = Vector2.new(0, 1)
panel.Position = UDim2.new(0, 12, 1, -60)
panel.Size = UDim2.new(0, 240, 0, 400)
panel.BackgroundColor3 = Color3.fromRGB(25, 15, 15)
panel.BackgroundTransparency = 0.2
panel.BorderSizePixel = 0
panel.ScrollBarThickness = 6
panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
panel.CanvasSize = UDim2.new(0, 0, 0, 0)
panel.Visible = false
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 8)
panelCorner.Parent = panel
local list = Instance.new("UIListLayout")
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Padding = UDim.new(0, 4)
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.Parent = panel
local panelPad = Instance.new("UIPadding")
panelPad.PaddingTop = UDim.new(0, 6)
panelPad.PaddingBottom = UDim.new(0, 6)
panelPad.Parent = panel

local order = 0
local function addLabel(text)
	order += 1
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 0, 24)
	label.LayoutOrder = order
	label.Text = text
	style(label)
	label.BackgroundTransparency = 1
	label.Parent = panel
	return label
end
local function addButton(text, onClick)
	order += 1
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, -12, 0, 30)
	button.LayoutOrder = order
	button.Text = text
	style(button)
	button.Parent = panel
	button.MouseButton1Click:Connect(onClick)
	return button
end

-- ===== Fly and walk-through-walls =====
local flyButton, noclipButton, speedButton

local function refreshButtons()
	flyButton.Text = "Fly: " .. (flying and "ON" or "OFF") .. "  (F)"
	noclipButton.Text = "Walk through walls: " .. (noclip and "ON" or "OFF") .. "  (N)"
	speedButton.Text = "Fly speed: " .. FLY_SPEEDS[speedIndex][1]
end

-- Flying uses a LinearVelocity + AlignOrientation on the character, so it holds
-- position every physics step (no slow sinking when no keys are pressed).
local flyAtt, flyVel, flyAlign
local function removeFlyMovers()
	for _, inst in ipairs({ flyVel, flyAlign, flyAtt }) do
		if inst then
			inst:Destroy()
		end
	end
	flyAtt, flyVel, flyAlign = nil, nil, nil
end
local function ensureFlyMovers(root)
	if flyAtt and flyAtt.Parent == root and flyVel and flyVel.Parent and flyAlign and flyAlign.Parent then
		return
	end
	removeFlyMovers()
	flyAtt = Instance.new("Attachment")
	flyAtt.Name = "AdminFlyAttachment"
	flyAtt.Parent = root
	flyVel = Instance.new("LinearVelocity")
	flyVel.Name = "AdminFlyVelocity"
	flyVel.Attachment0 = flyAtt
	flyVel.RelativeTo = Enum.ActuatorRelativeTo.World
	flyVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	flyVel.MaxForce = math.huge
	flyVel.VectorVelocity = Vector3.zero
	flyVel.Parent = root
	flyAlign = Instance.new("AlignOrientation")
	flyAlign.Name = "AdminFlyAlign"
	flyAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	flyAlign.Attachment0 = flyAtt
	flyAlign.MaxTorque = math.huge
	flyAlign.Responsiveness = 60
	flyAlign.CFrame = root.CFrame.Rotation
	flyAlign.Parent = root
end

local function setFly(on)
	if not on then
		removeFlyMovers()
	end
	flying = on
	local _, humanoid, root = getCharacter()
	if humanoid then
		humanoid.PlatformStand = on
	end
	if root and not on then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	refreshButtons()
end

local function setNoclip(on)
	noclip = on
	if not on then
		for part, canCollide in pairs(savedCollisions) do
			if part.Parent then
				part.CanCollide = canCollide
			end
		end
		table.clear(savedCollisions)
	end
	refreshButtons()
end

RunService.RenderStepped:Connect(function()
	if not (adminOn and flying) then
		return
	end
	local _, humanoid, root = getCharacter()
	if not root then
		return
	end
	local camera = workspace.CurrentCamera
	local speed = FLY_SPEEDS[speedIndex][2]
	local direction = camera.CFrame:VectorToWorldSpace(getMoveVector())
	local up = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
		up += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
		up -= 1
	end
	ensureFlyMovers(root)
	flyVel.VectorVelocity = direction * speed + Vector3.new(0, up * speed, 0)
	local look = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
	if look.Magnitude > 0.01 then
		flyAlign.CFrame = CFrame.lookAt(Vector3.zero, look)
	end
	if humanoid then
		humanoid.PlatformStand = true
	end
end)

RunService.Stepped:Connect(function()
	if not (adminOn and noclip) then
		return
	end
	local character = player.Character
	if not character then
		return
	end
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			if savedCollisions[part] == nil then
				savedCollisions[part] = part.CanCollide
			end
			part.CanCollide = false
		end
	end
end)

-- ===== Turning Admin Mode on and off =====
local function setAdmin(on)
	adminOn = on
	remote:FireServer("SetAdminMode", on)
	panel.Visible = on
	toggle.Text = on and "ADMIN MODE: ON" or "ADMIN MODE: OFF"
	toggle.BackgroundColor3 = on and Color3.fromRGB(140, 22, 22) or Color3.fromRGB(40, 40, 45)
	local _, humanoid = getCharacter()
	if humanoid then
		humanoid.WalkSpeed = on and ADMIN_WALKSPEED or NORMAL_WALKSPEED
	end
	if not on then
		setFly(false)
		setNoclip(false)
		teleportTo(boxPosition())
	end
end

toggle.MouseButton1Click:Connect(function()
	setAdmin(not adminOn)
end)

addLabel("ADMIN MODE")
addLabel("You're out of the rounds")
flyButton = addButton("Fly", function()
	setFly(not flying)
end)
noclipButton = addButton("Walk through walls", function()
	setNoclip(not noclip)
end)
speedButton = addButton("Fly speed", function()
	speedIndex = speedIndex % #FLY_SPEEDS + 1
	refreshButtons()
end)

-- ===== Test players (the 15 Studio-only TestBots) =====
-- Only shown in Studio playtests; live servers never have test bots.
if RunService:IsStudio() then
	local botsButton
	local function refreshBots()
		local on = ReplicatedStorage:GetAttribute("TestBotsOn") == true
		botsButton.Text = "Test players: " .. (on and "ON" or "OFF")
		botsButton.BackgroundColor3 = on and Color3.fromRGB(30, 110, 50) or Color3.fromRGB(60, 20, 20)
	end
	botsButton = addButton("Test players", function()
		local on = ReplicatedStorage:GetAttribute("TestBotsOn") == true
		remote:FireServer("SetTestBots", not on)
	end)
	ReplicatedStorage:GetAttributeChangedSignal("TestBotsOn"):Connect(refreshBots)
	refreshBots()
end
addLabel("TELEPORT")
for _, destination in ipairs(DESTINATIONS) do
	addButton(destination[1], function()
		teleportTo(destination[2]())
	end)
end
refreshButtons()

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or not adminOn then
		return
	end
	if input.KeyCode == Enum.KeyCode.F then
		setFly(not flying)
	elseif input.KeyCode == Enum.KeyCode.N then
		setNoclip(not noclip)
	end
end)

-- After respawning, keep admin walk speed but start on the ground
player.CharacterAdded:Connect(function(character)
	local humanoid = character:WaitForChild("Humanoid")
	flying = false
	table.clear(savedCollisions)
	humanoid.WalkSpeed = adminOn and ADMIN_WALKSPEED or NORMAL_WALKSPEED
	refreshButtons()
end)
