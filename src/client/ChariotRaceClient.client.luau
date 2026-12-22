--!strict
-- ChariotRaceClient (LocalScript in StarterPlayerScripts)
-- Player side of the Chariot Race mini game (ServerStorage.MiniGames.ChariotRace):
--   1. HUD while the player attribute ChariotRacing is true: lap, place, whip charge, finish place.
--   2. Whip: Space / ButtonX / an on-screen button fires ReplicatedStorage.ChariotRaceWhip. Space is taken
--      from jumping while racing, and the Jumping state is off, so the driver can't hop out of the chariot.
--   3. Animation: horse legs, horse bodies and wheels of every chariot in workspace.Arenas.ChariotRaceArena
--      hang on Motor6Ds named "Anim" (attributes Kind = leg / body / neck / tail / wheel, Phase). They are animated here
--      from each chariot's speed, so the server only moves one Root part per chariot.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local STRIDE = 13 -- studs per gallop stride
local WHEEL_RADIUS = 2.6
local WHIP_ACTION = "ChariotRaceWhip"

local function ordinal(n: number): string
	local tens = n % 100
	if tens >= 11 and tens <= 13 then
		return n .. "th"
	end
	local last = n % 10
	return n .. (if last == 1 then "st" elseif last == 2 then "nd" elseif last == 3 then "rd" else "th")
end

-- ===== HUD =====
local gui: ScreenGui? = nil
local lapLabel: TextLabel? = nil
local placeLabel: TextLabel? = nil
local whipFill: Frame? = nil
local whipLabel: TextLabel? = nil

local function label(parent: Instance, name: string, pos: UDim2, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = pos
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.TextColor3 = Color3.fromRGB(255, 240, 200)
	l.TextStrokeTransparency = 0.3
	l.Text = ""
	l.Parent = parent
	return l
end

local function buildHud()
	if gui then
		return
	end
	local g = Instance.new("ScreenGui")
	g.Name = "ChariotRaceHud"
	g.ResetOnSpawn = false
	g.IgnoreGuiInset = false
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.Position = UDim2.new(0, 16, 1, -16)
	panel.Size = UDim2.fromOffset(220, 110)
	panel.BackgroundColor3 = Color3.fromRGB(40, 25, 20)
	panel.BackgroundTransparency = 0.35
	panel.Parent = g
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel
	lapLabel = label(panel, "Lap", UDim2.fromOffset(12, 6), UDim2.new(1, -24, 0, 30), 24)
	placeLabel = label(panel, "Place", UDim2.fromOffset(12, 36), UDim2.new(1, -24, 0, 30), 24)
	local bar = Instance.new("Frame")
	bar.Name = "WhipBar"
	bar.Position = UDim2.fromOffset(12, 76)
	bar.Size = UDim2.new(1, -24, 0, 22)
	bar.BackgroundColor3 = Color3.fromRGB(20, 15, 10)
	bar.Parent = panel
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(212, 175, 55)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	whipFill = fill
	whipLabel = label(bar, "Text", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 14)
	g.Parent = player:WaitForChild("PlayerGui")
	gui = g
end

local function updateHud()
	if not gui then
		return
	end
	local lap = player:GetAttribute("ChariotLap")
	local laps = player:GetAttribute("ChariotLaps")
	local place = player:GetAttribute("ChariotPlace")
	local field = player:GetAttribute("ChariotField")
	local finished = player:GetAttribute("ChariotFinished")
	if lapLabel then
		lapLabel.Text = if type(finished) == "number"
			then "Finished " .. ordinal(finished) .. "!"
			elseif type(lap) == "number" and type(laps) == "number" then "Lap " .. lap .. " / " .. laps
			else ""
	end
	if placeLabel then
		placeLabel.Text = if type(place) == "number" and type(field) == "number"
			then "Place " .. ordinal(place) .. " of " .. field
			else ""
	end
	local readyAt = player:GetAttribute("ChariotWhipReadyAt")
	local cooldown = player:GetAttribute("ChariotWhipCooldown")
	local left = if type(readyAt) == "number" then readyAt - workspace:GetServerTimeNow() else 0
	local total = if type(cooldown) == "number" and cooldown > 0 then cooldown else 1
	local charge = math.clamp(1 - left / total, 0, 1)
	if whipFill then
		whipFill.Size = UDim2.fromScale(charge, 1)
	end
	if whipLabel then
		whipLabel.Text = if charge >= 1 then "WHIP READY (Space)" else "Whip " .. math.ceil(left) .. "s"
	end
end

-- ===== input =====
local bound = false

local function setJumpEnabled(on: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, on)
	end
end

local function onWhip(_name: string, state: Enum.UserInputState, _input: InputObject): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		local remote = ReplicatedStorage:FindFirstChild("ChariotRaceWhip")
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer()
		end
	end
	return Enum.ContextActionResult.Sink
end

local function setRacing(on: boolean)
	if on then
		buildHud()
		setJumpEnabled(false)
		if not bound then
			bound = true
			ContextActionService:BindActionAtPriority(
				WHIP_ACTION,
				onWhip,
				true,
				Enum.ContextActionPriority.High.Value,
				Enum.KeyCode.Space,
				Enum.KeyCode.ButtonX
			)
			ContextActionService:SetTitle(WHIP_ACTION, "WHIP")
			ContextActionService:SetPosition(WHIP_ACTION, UDim2.new(1, -170, 1, -170))
		end
	else
		if bound then
			bound = false
			ContextActionService:UnbindAction(WHIP_ACTION)
		end
		setJumpEnabled(true)
		if gui then
			gui:Destroy()
			gui = nil
			lapLabel, placeLabel, whipFill, whipLabel = nil, nil, nil, nil
		end
	end
end

player:GetAttributeChangedSignal("ChariotRacing"):Connect(function()
	setRacing(player:GetAttribute("ChariotRacing") == true)
end)
player.CharacterAdded:Connect(function()
	if player:GetAttribute("ChariotRacing") == true then
		task.defer(setJumpEnabled, false)
	end
end)
if player:GetAttribute("ChariotRacing") == true then
	setRacing(true)
end

-- ===== driving =====
-- The server reads the VehicleSeat, but its throttle and steer do not always arrive there, so the same two
-- numbers are also sent on ChariotRaceDrive: keyboard and gamepad read here, anything else (touch) from the
-- seat as this client sees it.
local lastThrottle, lastSteer, lastSent = 0, 0, 0
local function driveInput(): (number, number)
	if UserInputService:GetFocusedTextBox() then
		return 0, 0
	end
	local function down(a: Enum.KeyCode, b: Enum.KeyCode): boolean
		return UserInputService:IsKeyDown(a) or UserInputService:IsKeyDown(b)
	end
	local throttle = (if down(Enum.KeyCode.W, Enum.KeyCode.Up) then 1 else 0)
		- (if down(Enum.KeyCode.S, Enum.KeyCode.Down) then 1 else 0)
	local steer = (if down(Enum.KeyCode.D, Enum.KeyCode.Right) then 1 else 0)
		- (if down(Enum.KeyCode.A, Enum.KeyCode.Left) then 1 else 0)
	if throttle == 0 and steer == 0 then
		for _, input in ipairs(UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)) do
			if input.KeyCode == Enum.KeyCode.Thumbstick1 and input.Position.Magnitude > 0.2 then
				throttle, steer = input.Position.Y, input.Position.X
			end
		end
	end
	if throttle == 0 and steer == 0 then
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if seat and seat:IsA("VehicleSeat") then
			throttle, steer = seat.ThrottleFloat, seat.SteerFloat
		end
	end
	return math.clamp(throttle, -1, 1), math.clamp(steer, -1, 1)
end
RunService.Heartbeat:Connect(function()
	if player:GetAttribute("ChariotRacing") ~= true then
		return
	end
	local throttle, steer = driveInput()
	local now = os.clock()
	local changed = throttle ~= lastThrottle or steer ~= lastSteer
	if now - lastSent < (if changed then 0.05 else 0.25) then
		return
	end
	local remote = ReplicatedStorage:FindFirstChild("ChariotRaceDrive")
	if remote and remote:IsA("RemoteEvent") then
		lastThrottle, lastSteer, lastSent = throttle, steer, now
		remote:FireServer(throttle, steer)
	end
end)

-- ===== animation =====
type Rig = {
	root: BasePart,
	motors: { Motor6D },
	kinds: { string },
	phases: { number },
	last: Vector3,
	gait: number,
	spin: number,
}
local rigs: { [Model]: Rig } = {}

local function rigOf(model: Model): Rig?
	local rig = rigs[model]
	if rig then
		return rig
	end
	local root = model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local motors, kinds, phases = {}, {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and d.Name == "Anim" then
			table.insert(motors, d)
			table.insert(kinds, tostring(d:GetAttribute("Kind")))
			local phase = d:GetAttribute("Phase")
			table.insert(phases, if type(phase) == "number" then phase else 0)
		end
	end
	if #motors == 0 then
		return nil -- not fully replicated yet
	end
	local r: Rig =
		{ root = root, motors = motors, kinds = kinds, phases = phases, last = root.Position, gait = 0, spin = 0 }
	rigs[model] = r
	return r
end

RunService.RenderStepped:Connect(function(dt: number)
	local arenas = workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild("ChariotRaceArena")
	local folder = arena and arena:FindFirstChild("Chariots")
	if not folder then
		if next(rigs) then
			table.clear(rigs)
		end
		return
	end
	for model, _ in pairs(rigs) do
		if model.Parent ~= folder then
			rigs[model] = nil
		end
	end
	for _, model in ipairs(folder:GetChildren()) do
		if model:IsA("Model") then
			local rig = rigOf(model)
			if rig then
				local pos = rig.root.Position
				local moved = Vector3.new(pos.X - rig.last.X, 0, pos.Z - rig.last.Z).Magnitude
				rig.last = pos
				if moved > 20 then
					moved = 0 -- teleport, not running
				end
				rig.gait += moved / STRIDE * math.pi * 2
				rig.spin += moved / WHEEL_RADIUS
				local running = math.clamp(moved / math.max(dt, 1e-3) / 20, 0, 1)
				for i, m in ipairs(rig.motors) do
					local kind, phase = rig.kinds[i], rig.phases[i]
					if kind == "leg" then
						m.Transform = CFrame.Angles(math.sin(rig.gait + phase) * math.rad(38) * running, 0, 0)
					elseif kind == "body" then
						m.Transform = CFrame.new(0, math.abs(math.sin(rig.gait + phase)) * 0.45 * running, 0)
					elseif kind == "neck" then
						m.Transform = CFrame.Angles(math.sin(rig.gait + phase) * math.rad(7) * running, 0, 0)
					elseif kind == "tail" then
						m.Transform = CFrame.Angles(
							-(math.rad(38) + math.sin(rig.gait * 0.5 + phase) * math.rad(10)) * running,
							0,
							0
						)
					elseif kind == "wheel" then
						m.Transform = CFrame.Angles(-rig.spin, 0, 0)
					end
				end
			end
		end
	end
	if gui then
		updateHud()
	end
end)
