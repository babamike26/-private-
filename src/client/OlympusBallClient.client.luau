--!strict
-- OlympusBallClient (LocalScript in StarterPlayerScripts)
-- Mount Olympus Ball Roll: rolls this player's ball. Only active while the server has put the player in a ball
-- (an ObjectValue "OlympusBall" under the player); does nothing in every other mini game.
-- The ball belongs to this computer (network owner), so it's moved here: the normal move controls (WASD,
-- joystick, thumbstick) spin it in the direction you want to go, Space / jump hops when it's on the ground,
-- and its speed is capped. The camera follows the ball. The server decides the race; this only rolls.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MAX_SPEED = 55 -- studs per second (the ball is slowed down above this)
local SPIN = 18 -- the controls spin the ball up to this (radians per second) in the direction held
local SPIN_ACCEL = 30 -- how quickly the controls spin it up (radians per second, per second)
local PUSH = 14 -- plus a small direct push in the direction held (studs per second, per second)
local HOP = 38 -- upward speed of a hop
local HOP_COOLDOWN = 0.9

local player = Players.LocalPlayer

local ball: BasePart? = nil
local lastHop = 0
local hint: ScreenGui? = nil
local hintLabel: TextLabel? = nil

-- the move controls as a world direction (from the humanoid, or straight from the control module)
local controls: any = nil
pcall(function()
	local module = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10)
	if module and module:IsA("ModuleScript") then
		controls = (require(module) :: any):GetControls()
	end
end)

local function getHumanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function setHint(text: string?)
	if text then
		if not hint then
			local gui = Instance.new("ScreenGui")
			gui.Name = "OlympusHint"
			gui.ResetOnSpawn = false
			local label = Instance.new("TextLabel")
			label.AnchorPoint = Vector2.new(0.5, 1)
			label.Position = UDim2.new(0.5, 0, 1, -110)
			label.Size = UDim2.fromOffset(420, 34)
			label.BackgroundColor3 = Color3.fromRGB(30, 40, 70)
			label.BackgroundTransparency = 0.25
			label.TextColor3 = Color3.fromRGB(255, 220, 120)
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.Parent = gui
			gui.Parent = player:WaitForChild("PlayerGui")
			hint = gui
			hintLabel = label
		end
		if hintLabel and hintLabel.Text ~= text then
			hintLabel.Text = text
		end
	elseif hint then
		hint:Destroy()
		hint = nil
		hintLabel = nil
	end
end

local function ordinal(n: number): string
	local last = n % 10
	local teen = n % 100 >= 11 and n % 100 <= 13
	if last == 1 and not teen then
		return n .. "st"
	elseif last == 2 and not teen then
		return n .. "nd"
	elseif last == 3 and not teen then
		return n .. "rd"
	end
	return n .. "th"
end

local knockConnection: RBXScriptConnection? = nil

local function stopRolling()
	ball = nil
	if knockConnection then
		knockConnection:Disconnect()
		knockConnection = nil
	end
	local camera = workspace.CurrentCamera
	local humanoid = getHumanoid()
	if camera and humanoid then
		camera.CameraSubject = humanoid
	end
	setHint(nil)
end

local function startRolling(newBall: BasePart)
	stopRolling()
	ball = newBall
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraSubject = newBall
		-- a game can ask for the camera to start out looking at a point (Ball Sumo: the middle of the platform)
		local lookAt = newBall:GetAttribute("LookAt")
		if typeof(lookAt) == "Vector3" then
			local toward = Vector3.new(lookAt.X - newBall.Position.X, 0, lookAt.Z - newBall.Position.Z)
			if toward.Magnitude > 1 then
				local from = newBall.Position - toward.Unit * 22 + Vector3.new(0, 11, 0)
				camera.CFrame = CFrame.lookAt(from, newBall.Position + toward.Unit * 6)
			end
		end
	end
	-- a knock the server asks for (Ball Sumo collisions): this computer simulates the ball, so it applies it
	knockConnection = newBall:GetAttributeChangedSignal("KnockId"):Connect(function()
		local velocity = newBall:GetAttribute("Knock")
		if typeof(velocity) == "Vector3" and velocity.Magnitude <= 120 and not newBall.Anchored then
			newBall:ApplyImpulse(velocity * newBall.AssemblyMass)
		end
	end)
end

-- watch for the server putting this player in a ball (and taking them out)
local function currentValue(): ObjectValue?
	local v = player:FindFirstChild("OlympusBall")
	return if v and v:IsA("ObjectValue") then v else nil
end

local function onGround(b: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip: { Instance } = { b }
	if player.Character then
		table.insert(skip, player.Character)
	end
	params.FilterDescendantsInstances = skip
	return workspace:Raycast(b.Position, Vector3.new(0, -(b.Size.Y / 2 + 0.8), 0), params) ~= nil
end

UserInputService.JumpRequest:Connect(function()
	local b = ball
	if not b or b.Anchored then
		return
	end
	local now = os.clock()
	if now - lastHop < HOP_COOLDOWN or not onGround(b) then
		return
	end
	lastHop = now
	b:ApplyImpulse(Vector3.new(0, HOP * b.AssemblyMass, 0))
end)

RunService.RenderStepped:Connect(function(dt: number)
	local value = currentValue()
	local target = value and value.Value
	if not (target and target:IsA("BasePart") and target.Parent) then
		if ball then
			stopRolling()
		end
		return
	end
	if target ~= ball then
		startRolling(target)
	end
	local b = target :: BasePart

	-- spin toward the direction the move controls point (camera-relative, from the normal controls)
	local humanoid = getHumanoid()
	local move = if humanoid then humanoid.MoveDirection else Vector3.zero
	if move.Magnitude < 0.1 and controls then
		local ok, raw = pcall(function()
			return controls:GetMoveVector()
		end)
		local camera = workspace.CurrentCamera
		if ok and typeof(raw) == "Vector3" and raw.Magnitude > 0.1 and camera then
			local look = camera.CFrame.LookVector
			local forward = Vector3.new(look.X, 0, look.Z)
			forward = if forward.Magnitude > 0.01 then forward.Unit else Vector3.new(0, 0, -1)
			local right = forward:Cross(Vector3.yAxis)
			move = right * raw.X - forward * raw.Z
		end
	end
	move = Vector3.new(move.X, 0, move.Z)
	-- (impulses wake the ball up; a ball that has come to rest stops reacting to constraints)
	if move.Magnitude > 0.1 and not b.Anchored then
		local dir = move.Unit
		local axis = Vector3.yAxis:Cross(dir) -- spinning about this rolls the ball toward dir
		local radius = b.Size.X / 2
		local inertia = 0.4 * b.AssemblyMass * radius * radius
		if b.AssemblyAngularVelocity:Dot(axis) < SPIN then
			b:ApplyAngularImpulse(axis * inertia * SPIN_ACCEL * dt)
		end
		b:ApplyImpulse(dir * b.AssemblyMass * PUSH * dt)
	end

	-- speed cap
	local v = b.AssemblyLinearVelocity
	if not b.Anchored and v.Magnitude > MAX_SPEED then
		b.AssemblyLinearVelocity = v.Unit * (MAX_SPEED + (v.Magnitude - MAX_SPEED) * 0.85)
	end

	-- the rider faces the way the ball rolls
	local facing = b:FindFirstChild("RiderFacing")
	local flat = Vector3.new(v.X, 0, v.Z)
	if facing and facing:IsA("AlignOrientation") and flat.Magnitude > 2 then
		facing.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
	end

	local place = player:GetAttribute("OlympusPlace")
	if type(place) == "number" then
		setHint("You finished " .. ordinal(place) .. "!")
	elseif b.Anchored then
		setHint("Get ready to roll!")
	else
		setHint("Roll: move keys / joystick   Hop: Space")
	end
end)
