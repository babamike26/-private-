--!strict
-- BuildBattleClient (LocalScript in StarterPlayerScripts)
-- Controls for the Build & Battle mini game. Does nothing unless ReplicatedStorage.BuildBattle exists and the
-- server has put this player on a team (player attribute "BBTeam").
--   Large Stone / Small Stone tools: a see-through preview shows where the block will go (green = OK,
--     red = not allowed). Click to place, R (or the Turn button) turns it 90 degrees.
--   Spear: click to stab, E (or the Throw button / controller Y) to throw where you aim.
-- Top of the screen: your team and how many hits you have left.
-- The server checks every request; this script only sends what the player asked for.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local REMOTE_NAME = "BuildBattle"
local TOOL_ATTR = "BuildBattleTool"
local TURN_ACTION = "BuildBattleTurn"
local THROW_ACTION = "BuildBattleThrow"

local player = Players.LocalPlayer

local function getRemote(): RemoteEvent?
	local r = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	return if r and r:IsA("RemoteEvent") then r else nil
end

local function attr(remote: RemoteEvent, name: string, default: any): any
	local v = remote:GetAttribute(name)
	return if v ~= nil then v else default
end

-- ===== aiming =====
local function aimRay(): Ray?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	if UserInputService.MouseEnabled and not UserInputService.TouchEnabled then
		local m = UserInputService:GetMouseLocation()
		return camera:ViewportPointToRay(m.X, m.Y)
	end
	return camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
end

local function cast(skip: { Instance }, dist: number): (RaycastResult?, Ray?)
	local ray = aimRay()
	if not ray then
		return nil, nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	return workspace:Raycast(ray.Origin, ray.Direction * dist, params), ray
end

local function aimPoint(): Vector3?
	local skip: { Instance } = {}
	if player.Character then
		table.insert(skip, player.Character)
	end
	local hit, ray = cast(skip, 600)
	if hit then
		return hit.Position
	end
	return if ray then ray.Origin + ray.Direction * 300 else nil
end

-- ===== block preview =====
local turned = false
local ghost: Part? = nil
local ghostOk = false
local ghostPos: Vector3? = nil
local equippedKind: string? = nil

-- same rule as the server's snap()
local function snap(pos: Vector3, size: Vector3, grid: number, sand: number): Vector3
	local function axis(v: number, len: number): number
		local half = len / 2
		return math.floor((v - half) / grid + 0.5) * grid + half
	end
	local y0 = sand + size.Y / 2
	local y = y0 + math.max(0, math.floor((pos.Y - y0) / grid + 0.5) * grid)
	return Vector3.new(axis(pos.X, size.X), y, axis(pos.Z, size.Z))
end

local function blockSize(remote: RemoteEvent, kind: string): Vector3
	local s: Vector3 = attr(remote, kind .. "Size", if kind == "Large" then Vector3.new(8, 4, 4) else Vector3.new(4, 4, 4))
	return if turned then Vector3.new(s.Z, s.Y, s.X) else s
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostPos = nil
end

local function updateGhost()
	local remote = getRemote()
	local kind = equippedKind
	if not (remote and kind and attr(remote, "Phase", "") == "Build") then
		clearGhost()
		return
	end
	local size = blockSize(remote, kind)
	if not ghost then
		local g = Instance.new("Part")
		g.Name = "BuildBattleGhost"
		g.Anchored = true
		g.CanCollide = false
		g.CanQuery = false
		g.CanTouch = false
		g.Material = Enum.Material.ForceField
		g.Transparency = 0.3
		g.Parent = workspace.CurrentCamera
		ghost = g
	end
	local g = ghost :: Part
	g.Size = size
	local skip: { Instance } = { g }
	if player.Character then
		table.insert(skip, player.Character)
	end
	local hit = cast(skip, 120)
	if not hit then
		g.Transparency = 1
		ghostPos = nil
		return
	end
	local n = hit.Normal
	local half = math.abs(n.X) * size.X / 2 + math.abs(n.Y) * size.Y / 2 + math.abs(n.Z) * size.Z / 2
	local grid = attr(remote, "Grid", 2)
	local sand = attr(remote, "SandTop", 1)
	local center = snap(hit.Position + n * half, size, grid, sand)
	-- quick checks (the server makes the real decision)
	local ok = true
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) or (root.Position - center).Magnitude > attr(remote, "BuildReach", 32) then
		ok = false
	end
	local side = if player:GetAttribute("BBTeam") == "Red" then -1 else 1
	local gap = attr(remote, "NetGap", 2)
	if side < 0 and center.X + size.X / 2 > -gap then
		ok = false
	elseif side > 0 and center.X - size.X / 2 < gap then
		ok = false
	end
	local r: number = attr(remote, "BuildR", 200)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local cx, cz = center.X + sx * size.X / 2, center.Z + sz * size.Z / 2
			if cx * cx + cz * cz > r * r then
				ok = false
			end
		end
	end
	if center.Y + size.Y / 2 > sand + attr(remote, "BuildTop", 40) then
		ok = false
	end
	g.CFrame = CFrame.new(center)
	g.Color = if ok then Color3.fromRGB(60, 220, 90) else Color3.fromRGB(230, 50, 40)
	g.Transparency = 0.3
	ghostOk = ok
	ghostPos = center
end

RunService.RenderStepped:Connect(function()
	if equippedKind then
		updateGhost()
	end
end)

local function turnAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		turned = not turned
	end
	return Enum.ContextActionResult.Sink
end

-- ===== spear =====
local function throwAction(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	local remote = getRemote()
	local target = aimPoint()
	if remote and target then
		remote:FireServer("Throw", target)
	end
	return Enum.ContextActionResult.Sink
end

local function poke(tool: Tool)
	local base = tool.Grip
	tool.Grip = base * CFrame.new(0, 0, 2.5)
	task.delay(0.15, function()
		if tool.Parent then
			tool.Grip = base
		end
	end)
end

-- ===== tools =====
local hooked: { [Tool]: boolean } = {}
local function hookTool(tool: Instance)
	if not tool:IsA("Tool") or hooked[tool] then
		return
	end
	local kind = tool:GetAttribute(TOOL_ATTR)
	if type(kind) ~= "string" then
		return
	end
	hooked[tool] = true
	tool.Equipped:Connect(function()
		if kind == "Spear" then
			ContextActionService:BindAction(THROW_ACTION, throwAction, true, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
			ContextActionService:SetTitle(THROW_ACTION, "Throw")
		else
			equippedKind = kind
			ContextActionService:BindAction(TURN_ACTION, turnAction, true, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
			ContextActionService:SetTitle(TURN_ACTION, "Turn")
		end
	end)
	tool.Unequipped:Connect(function()
		if kind == "Spear" then
			ContextActionService:UnbindAction(THROW_ACTION)
		else
			if equippedKind == kind then
				equippedKind = nil
				clearGhost()
			end
			ContextActionService:UnbindAction(TURN_ACTION)
		end
	end)
	tool.Activated:Connect(function()
		local remote = getRemote()
		if not remote then
			return
		end
		if kind == "Spear" then
			local character = player.Character
			local head = character and character:FindFirstChild("Head")
			local target = aimPoint()
			if head and head:IsA("BasePart") and target then
				local dir = target - head.Position
				if dir.Magnitude > 0.1 then
					remote:FireServer("Stab", dir.Unit)
					poke(tool)
				end
			end
		else
			updateGhost()
			if ghostPos and ghostOk then
				remote:FireServer("Place", kind, ghostPos, turned)
			end
		end
	end)
	tool.AncestryChanged:Connect(function()
		if not tool.Parent then
			hooked[tool] = nil
			if equippedKind == kind and kind ~= "Spear" then
				equippedKind = nil
				clearGhost()
				ContextActionService:UnbindAction(TURN_ACTION)
			elseif kind == "Spear" then
				ContextActionService:UnbindAction(THROW_ACTION)
			end
		end
	end)
end

local function watch(container: Instance)
	for _, c in ipairs(container:GetChildren()) do
		hookTool(c)
	end
	container.ChildAdded:Connect(hookTool)
end

player.CharacterAdded:Connect(watch)
if player.Character then
	watch(player.Character)
end
local function watchBackpack()
	local bp = player:WaitForChild("Backpack", 30)
	if bp then
		watch(bp)
	end
end
task.spawn(watchBackpack)
player.ChildAdded:Connect(function(c)
	if c:IsA("Backpack") then
		watch(c)
	end
end)

-- ===== team / hits display =====
local gui: ScreenGui? = nil
local label: TextLabel? = nil
local function refreshGui()
	local team = player:GetAttribute("BBTeam")
	if type(team) ~= "string" then
		if gui then
			gui:Destroy()
			gui = nil
			label = nil
		end
		return
	end
	if not gui then
		local g = Instance.new("ScreenGui")
		g.Name = "BuildBattleHud"
		g.ResetOnSpawn = false
		local l = Instance.new("TextLabel")
		l.AnchorPoint = Vector2.new(0.5, 0)
		l.Position = UDim2.new(0.5, 0, 0, 70)
		l.Size = UDim2.new(0, 260, 0, 34)
		l.BackgroundTransparency = 0.25
		l.TextColor3 = Color3.new(1, 1, 1)
		l.Font = Enum.Font.GothamBold
		l.TextScaled = true
		local corner = Instance.new("UICorner")
		corner.Parent = l
		l.Parent = g
		g.Parent = player:WaitForChild("PlayerGui")
		gui = g
		label = l
	end
	local hits = player:GetAttribute("BBHits")
	local l = label :: TextLabel
	l.BackgroundColor3 = if team == "Red" then Color3.fromRGB(170, 30, 30) else Color3.fromRGB(30, 70, 180)
	l.Text = string.format("%s TEAM  |  Hits left: %s", string.upper(team), tostring(hits or "?"))
end
player:GetAttributeChangedSignal("BBTeam"):Connect(refreshGui)
player:GetAttributeChangedSignal("BBHits"):Connect(refreshGui)
refreshGui()
