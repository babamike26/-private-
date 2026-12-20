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

-- Ball Sumo collisions. This computer simulates this player's own ball, so it works out what a hit does
-- to that ball the moment it happens, with no round trip to the server: when the other ball was clearly
-- the faster, this one is knocked back the way it was hit and lifted; when this one was the faster it
-- only loses a little speed; when they were evenly matched it bounces straight back. (The same rule and
-- the same numbers are in src/minigames/BallSumo.luau, which does it for the Studio test players' balls.)
local SUMO_RANGE = 0.9
local SUMO_MIN_SPEED = 7
local SUMO_COOLDOWN = 0.35
local SUMO_BASE = 13
local SUMO_GAIN = 0.95
local SUMO_MAX = 70
local SUMO_KEEP = 0.18
local SUMO_LIFT = 0.2
local SUMO_EVEN = 1.3
local sumoLast: { [BasePart]: number } = {}

local function sumoStep(b: BasePart)
	local parent = b.Parent
	if not parent then
		return
	end
	local now = os.clock()
	local size = b.Size.X
	local mine = b.AssemblyLinearVelocity
	for _, other in ipairs(parent:GetChildren()) do
		if other ~= b and other:IsA("BasePart") and other:GetAttribute("Sumo") == true then
			local d = other.Position - b.Position
			if d.Magnitude > size + SUMO_RANGE or d.Magnitude < 0.01 then
				continue
			end
			local n = d.Unit -- from this ball to the other
			local theirs = other.AssemblyLinearVelocity
			local closing = (mine - theirs):Dot(n)
			if closing < SUMO_MIN_SPEED or now - (sumoLast[other] or 0) < SUMO_COOLDOWN then
				continue
			end
			sumoLast[other] = now
			local myPush = math.max(0, mine:Dot(n))
			local theirPush = math.max(0, -theirs:Dot(n))
			local power = math.min(SUMO_MAX, SUMO_BASE + closing * SUMO_GAIN)
			local flat = Vector3.new(n.X, 0, n.Z)
			flat = if flat.Magnitude > 0.1 then flat.Unit else n
			local knock: Vector3
			if theirPush >= myPush * SUMO_EVEN + 2 then
				-- they hit me: back along their path, and up
				local travel = Vector3.new(theirs.X, 0, theirs.Z)
				local dir = if travel.Magnitude > 1 then (travel.Unit * 0.7 - flat * 0.3).Unit else -flat
				knock = dir * power + Vector3.new(0, power * SUMO_LIFT, 0)
			elseif myPush >= theirPush * SUMO_EVEN + 2 then
				-- I hit them: I only lose a little speed
				local travel = Vector3.new(mine.X, 0, mine.Z)
				local dir = if travel.Magnitude > 1 then (travel.Unit * 0.7 + flat * 0.3).Unit else flat
				knock = -dir * power * SUMO_KEEP
			else
				knock = -flat * power * 0.6 + Vector3.new(0, power * SUMO_LIFT * 0.4, 0)
			end
			b:ApplyImpulse(knock * b.AssemblyMass)
			mine = b.AssemblyLinearVelocity
		end
	end
end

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

-- Ball Sumo: a dash. Left click (or X on a controller) throws the ball forward the way the move controls
-- point (or the way the camera looks), then it has to recharge.
local DASH_SPEED = 44
local DASH_COOLDOWN = 3
local lastDash = 0

UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.KeyCode ~= Enum.KeyCode.ButtonX then
		return
	end
	local b = ball
	if not b or b.Anchored or b:GetAttribute("Sumo") ~= true then
		return
	end
	local now = os.clock()
	if now - lastDash < DASH_COOLDOWN then
		return
	end
	local humanoid = getHumanoid()
	local dir = if humanoid then humanoid.MoveDirection else Vector3.zero
	if dir.Magnitude < 0.1 then
		local camera = workspace.CurrentCamera
		local look = if camera then camera.CFrame.LookVector else Vector3.zAxis
		dir = Vector3.new(look.X, 0, look.Z)
	end
	if dir.Magnitude < 0.1 then
		return
	end
	lastDash = now
	b:ApplyImpulse(dir.Unit * b.AssemblyMass * DASH_SPEED)
	b:SetAttribute("DashedAt", workspace:GetServerTimeNow()) -- the server shows the burst to everyone
end)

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
	if b:GetAttribute("Sumo") == true and not b.Anchored then
		sumoStep(b)
	end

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
	local cap = if os.clock() - lastDash < 0.6 then MAX_SPEED + 30 else MAX_SPEED
	if not b.Anchored and v.Magnitude > cap then
		b.AssemblyLinearVelocity = v.Unit * (cap + (v.Magnitude - cap) * 0.85)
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
	elseif b:GetAttribute("Sumo") == true then
		local wait = DASH_COOLDOWN - (os.clock() - lastDash)
		setHint(
			if wait > 0
				then string.format("Roll: move keys   Hop: Space   Dash: %.0f", math.ceil(wait))
				else "Roll: move keys   Hop: Space   Dash: Left click"
		)
	else
		setHint("Roll: move keys / joystick   Hop: Space")
	end
end)
