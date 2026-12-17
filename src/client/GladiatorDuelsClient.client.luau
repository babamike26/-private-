--!strict
-- GladiatorDuelsClient (LocalScript in StarterPlayerScripts)
-- The local half of the Gladiator Duels mini game (ServerStorage.MiniGames.GladiatorDuels).
-- Does nothing until the server sets the player attribute PD_Active = true.
--
-- This client owns the physics of its own character, so it drives the body here:
-- 1. Weapon: moves the weapon's AlignPosition / AlignOrientation targets from the player's aim.
--    The aim is a direction (yaw, pitch) around the right shoulder:
--      PC: hold the left mouse button and move the mouse. Right mouse button or F: block.
--      Phone: drag on the swing pad (right side of the screen). Block button.
--      Console: hold RT and point the right stick. LT: block.
--    Moves: thrust (double click / X / Thrust button), side-step dodge (Ctrl / B / Dodge; the side you are
--    walking to, or back), sprint (hold Shift / L3). Thrust damage is judged on the server.
--    The weapon collides with the opponent, their weapon, the ground and walls, and deflects off them.
--    Physics limits how fast the weapon can follow, so fast aim changes become heavy swings.
-- 2. Muscles: sets the active ragdoll's joint targets (walk cycle, guard arm, leaning into swings).
-- 3. Facing and camera: the body turns to the opponent; the camera sits behind you, looking at them.
-- 4. HUD: health bars, countdown, results, hit numbers.
-- 5. Swing effects: a trail and a swing sound on every duelling weapon that moves fast (all players).
-- The client sends nothing to the server; hits are judged on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")

local DuelPose = require(ReplicatedStorage:WaitForChild("DuelPose"))

local player = Players.LocalPlayer

local MOUSE_SENS = math.rad(0.25) -- aim radians per pixel of mouse movement
local TOUCH_SENS = math.rad(0.35) -- aim radians per pixel of finger movement
local STICK_RATE = 14 -- how fast the aim follows the right stick (per second)
local RETURN_RATE = 2.5 -- how fast the aim settles back to guard when you are not swinging
local YAW_LIMIT = math.rad(100) -- side to side: far enough round for a full cut from either shoulder
local AIM_SLEW = math.rad(560) -- fastest the weapon's aim can turn, per second
-- The aim eases towards its goal (a critically damped spring) instead of starting and stopping at full speed:
-- seconds to cover most of the way while swinging, and while changing stance (to guard, to block).
local AIM_SMOOTH_SWING, AIM_SMOOTH_STANCE = 0.06, 0.14
local PITCH_MIN, PITCH_MAX = math.rad(-55), math.rad(95) -- up and down: from a low guard to over the head
-- Strokes: while the swing button is held, a quick drag is read as a cut in that direction. The weapon first
-- winds up on the opposite side (drag down and right: up over the left shoulder), then follows the drag through.
-- A slow drag just moves the tip, as before. Rest the mouse for a moment and drag again for the next cut.
local STROKE_START = 350 -- pixels per second: a drag at least this fast starts a stroke
local STROKE_IDLE = 60 -- pixels per second: slower than this counts as resting
local STROKE_REST = 0.1 -- seconds of rest before the next drag is a new stroke
local STROKE_WINDUP = 0.22 -- seconds the weapon gets to reach the wind-up before it follows the drag
local STROKE_GAIN = 2 -- during a stroke the aim moves this many times further per pixel
local WIND_YAW = math.rad(85) -- wind-up for a sideways drag
local WIND_HIGH = math.rad(90) -- wind-up for a downward drag: over the head
local WIND_LOW = math.rad(50) -- wind-up for an upward drag: low, by the hip
-- No wind-up when it would turn the aim further than this: the weapon is already at the end of an arc and the
-- player keeps dragging the same way. Without this, a short pause there flung the weapon right across to the
-- other side (J-Rose, Dec 16: "swung back the other way really hard").
local WIND_MAX_TURN = math.rad(110)
-- Pole weapons (character attribute PD_WeaponId) are held low by the right hip, the point forward and the shaft
-- running back past the right side, never through the body (J-Rose, Dec 16). The aim turns less to the right
-- than to the left: aimed right, the butt swings across to the left, behind the body.
local POLE_WEAPONS = { Spear = true, Trident = true }
local POLE_YAW_LEFT, POLE_YAW_RIGHT = math.rad(60), math.rad(35)
-- Where the left (rear) hand holds the shaft, from the right shoulder: X out to the side, Y down, Z forward
-- (negative). The right hand is further up the shaft, towards the point.
local POLE_HIP = Vector3.new(1.3, -1.6, -0.45)
-- The body as a box round the root (half sizes, studs; Y from the feet to above the shoulders). If the shaft
-- behind the rear hand would pass through it, the hands slide forward along the aim until it clears.
local BODY_HALF_X, BODY_HALF_Z, BODY_TOP, BODY_BOTTOM = 1.05, 0.6, 2.2, -3.2
local POLE_SLIDE_MAX = 2.5
local GUARD_YAW, GUARD_PITCH = math.rad(8), math.rad(12) -- at rest the point is up, towards the opponent's face
local BLOCK_YAW, BLOCK_PITCH = math.rad(45), math.rad(30) -- block: blade held across the body
local HAND_DISTANCE = DuelPose.HAND_REACH -- the tip rides a sphere this much bigger than the blade is long
-- The aim is the weapon tip's point on a sphere round the chest: a mouse swipe from left to right moves the
-- tip along the same arc.
local TIP_MARKER = true -- show a small dot where the tip is being pulled while swinging
-- Centre of the swing arc, from the right shoulder: X is the share of the shoulder's sideways offset kept
-- (0 = the middle of the chest), Y is studs below the shoulder (negative), Z is studs in front (negative).
local ARC_CENTRE = Vector3.new(0.25, -0.2, -0.8)
-- Thrust (stab): double click / gamepad X / the Thrust button. The hand and tip pull back, then drive forward along the aim
-- while the body lunges. Times in seconds; reach in studs along the aim (negative = pulled back).
local THRUST_WINDUP, THRUST_STAB, THRUST_HOLD, THRUST_RECOVER = 0.12, 0.13, 0.08, 0.25
local THRUST_BACK, THRUST_REACH = -1.0, 1.3
local THRUST_LUNGE = 16 -- forward speed (studs/s) added to the body when the stab starts
local THRUST_YAW_LIMIT = math.rad(20) -- a thrust goes forward: the aim is pulled into this cone
local THRUST_PITCH_MIN, THRUST_PITCH_MAX = math.rad(-30), math.rad(15)
local THRUST_LEAN = math.rad(14)
local DOUBLE_CLICK = 0.3 -- seconds between two left clicks that count as a double click
-- Sprint: hold Shift / gamepad L3. Walk speed times this (the server still sets the base speed: injuries, slows).
local SPRINT_MULT = 1.5
-- Dodge (side-step): Ctrl / gamepad B / the Dodge button. A quick hop to the side you are moving to (A or D),
-- or straight back when you are not moving sideways.
local DODGE_SPEED = 30
local DODGE_COOLDOWN = 0.9
local CAM_BACK, CAM_UP, CAM_SIDE = 11, 5, 2.5
local CAM_SMOOTH = 9

type Session = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	isR15: boolean,
	targets: { [string]: { att: Attachment, c0: CFrame } },
	shoulderRest: Vector3, -- right shoulder position in root space, measured at the start
	facing: AlignOrientation?,
	weaponTarget: Attachment?, -- on the root: where the weapon grip is pulled to (root space)
	bladeLength: number, -- grip to weapon tip, studs
	tailLength: number, -- grip to the butt end (the part of the weapon below the hand), studs
	offGripLength: number, -- grip to the left hand's place on the shaft, studs
	marker: Part?, -- the tip marker (local only)
	yaw: number,
	aimYaw: number, -- the aim the weapon actually follows (yaw/pitch, rate-limited)
	aimPitch: number,
	aimYawVel: number, -- how fast the followed aim is turning (rad/s)
	aimPitchVel: number,
	pitch: number,
	swingMouse: boolean,
	swingPad: boolean,
	swingTouch: InputObject?,
	touchDelta: Vector2, -- finger movement since the last frame
	swingHeld: boolean, -- the swing button was held last frame
	idle: number, -- seconds the swing drag has been resting
	windUntil: number, -- os.clock() until which the current stroke is winding up
	windBuffer: Vector2, -- drag made during the wind-up, applied after it
	touchLast: Vector3?,
	stick: Vector2,
	blocking: boolean,
	thrustAt: number?, -- os.clock() when the current thrust started
	lunged: boolean, -- the current thrust's lunge has been applied
	requests: { [string]: boolean }, -- moves asked for (Thrust, Dodge), handled in update
	lastClick: number, -- os.clock() of the last left click (a second one soon after is a thrust)
	sprinting: boolean,
	baseSpeed: number, -- the walk speed the server last set
	setSpeed: number?, -- the walk speed this script last set
	nextDodge: number, -- os.clock() when the next dodge is allowed
	phase: number,
	camCF: CFrame?,
	connections: { RBXScriptConnection },
	gui: ScreenGui?,
	labels: { [string]: TextLabel },
	bars: { [string]: Frame },
	body: { [string]: { [string]: Frame } }, -- body diagrams: Me / Opp -> segment name -> frame
	pose: DuelPose.Pose?, -- R15 body pose (stance, stepping feet); nil on other rigs
}

local session: Session? = nil
local debugMoveAt = 0 -- os.clock() of the last PD_DebugMove (Studio-only test hook)

-- ===== HUD =====
local function makeLabel(parent: Instance, name: string, pos: UDim2, size: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.4
	l.Text = ""
	l.Parent = parent
	return l
end

local function makeBar(parent: Instance, name: string, pos: UDim2, color: Color3, rightToLeft: boolean): Frame
	local back = Instance.new("Frame")
	back.Name = name .. "Back"
	back.AnchorPoint = Vector2.new(0.5, 0.5)
	back.Position = pos
	back.Size = UDim2.new(0.22, 0, 0, 14)
	back.BackgroundColor3 = Color3.fromRGB(30, 20, 20)
	back.BorderSizePixel = 0
	back.Parent = parent
	local fill = Instance.new("Frame")
	fill.Name = name
	fill.AnchorPoint = rightToLeft and Vector2.new(1, 0) or Vector2.new(0, 0)
	fill.Position = rightToLeft and UDim2.fromScale(1, 0) or UDim2.fromScale(0, 0)
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	return fill
end

local function controlsHint(): string
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return "Drag on the swing pad to swing. Thrust stabs, Dodge side-steps. Hold Block to block."
	elseif string.find(last.Name, "Gamepad") then
		return "Hold RT and point the right stick to swing. X thrusts, B dodges, L3 sprints. LT blocks."
	end
	return "Hold left mouse and drag to cut that way. Double click: thrust. Ctrl: dodge. Shift: sprint. Right mouse or F blocks."
end

-- ===== Body diagram (limb health) =====
-- Each panel is a small figure seen from behind (your left is on the left). Each limb segment shows the health of
-- the joint above it: upper arm = shoulder, forearm = elbow, hand = wrist; the same for hip, knee and ankle.
-- Green = healthy, yellow to red = hurt, black = broken, gone = severed. Head and torso follow overall health.
local BODY_SEGMENTS: { { name: string, joint: string?, x: number, y: number, w: number, h: number } } = {
	{ name = "Head", joint = nil, x = 36, y = 0, w = 20, h = 20 },
	{ name = "Torso", joint = nil, x = 31, y = 22, w = 30, h = 50 },
	{ name = "LeftShoulder", joint = "LeftShoulder", x = 11, y = 22, w = 18, h = 22 },
	{ name = "LeftElbow", joint = "LeftElbow", x = 11, y = 46, w = 18, h = 22 },
	{ name = "LeftWrist", joint = "LeftWrist", x = 13, y = 70, w = 14, h = 10 },
	{ name = "RightShoulder", joint = "RightShoulder", x = 63, y = 22, w = 18, h = 22 },
	{ name = "RightElbow", joint = "RightElbow", x = 63, y = 46, w = 18, h = 22 },
	{ name = "RightWrist", joint = "RightWrist", x = 65, y = 70, w = 14, h = 10 },
	{ name = "LeftHip", joint = "LeftHip", x = 31, y = 74, w = 14, h = 30 },
	{ name = "LeftKnee", joint = "LeftKnee", x = 31, y = 106, w = 14, h = 30 },
	{ name = "LeftAnkle", joint = "LeftAnkle", x = 29, y = 138, w = 16, h = 8 },
	{ name = "RightHip", joint = "RightHip", x = 47, y = 74, w = 14, h = 30 },
	{ name = "RightKnee", joint = "RightKnee", x = 47, y = 106, w = 14, h = 30 },
	{ name = "RightAnkle", joint = "RightAnkle", x = 47, y = 138, w = 16, h = 8 },
}
local BODY_W, BODY_H = 92, 146

local function makeBody(gui: ScreenGui, name: string, anchorX: number, title: string): { [string]: Frame }
	local panel = Instance.new("Frame")
	panel.Name = "Body" .. name
	-- Bottom corners on desktop. On touch screens the thumbstick and buttons are there, so the top corners.
	local touch = UserInputService.TouchEnabled
	panel.AnchorPoint = Vector2.new(anchorX, if touch then 0 else 1)
	panel.Position =
		UDim2.new(anchorX, if anchorX == 0 then 16 else -16, if touch then 0 else 1, if touch then 60 else -48)
	panel.Size = UDim2.fromOffset(BODY_W + 16, BODY_H + 34)
	panel.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	panel.BackgroundTransparency = 0.35
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = panel
	local label = makeLabel(panel, "Title", UDim2.new(0.5, 0, 0, 12), UDim2.new(1, 0, 0, 16), 13)
	label.Text = title
	local segments: { [string]: Frame } = {}
	for _, seg in ipairs(BODY_SEGMENTS) do
		local fr = Instance.new("Frame")
		fr.Name = seg.name
		fr.Position = UDim2.fromOffset(8 + seg.x, 26 + seg.y)
		fr.Size = UDim2.fromOffset(seg.w, seg.h)
		fr.BackgroundColor3 = Color3.fromRGB(90, 190, 90)
		fr.BorderSizePixel = 0
		fr.Parent = panel
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0, if seg.name == "Head" then 10 else 3)
		round.Parent = fr
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.fromRGB(0, 0, 0)
		edge.Thickness = 1
		edge.Transparency = 0.3
		edge.Parent = fr
		segments[seg.name] = fr
	end
	return segments
end

-- Health 0..100 to colour: green (100) -> yellow -> red (1); 0 = black (broken).
local function healthColor(hp: number): Color3
	if hp <= 0 then
		return Color3.fromRGB(20, 20, 20)
	end
	local t = math.clamp(hp / 100, 0, 1)
	if t > 0.6 then
		return Color3.fromRGB(230, 200, 60):Lerp(Color3.fromRGB(90, 190, 90), (t - 0.6) / 0.4)
	end
	return Color3.fromRGB(200, 40, 30):Lerp(Color3.fromRGB(230, 200, 60), t / 0.6)
end

local function updateBody(segments: { [string]: Frame }, prefix: string, overall: any)
	for _, seg in ipairs(BODY_SEGMENTS) do
		local fr = segments[seg.name]
		local hp: any = if seg.joint then player:GetAttribute(prefix .. seg.joint) else overall
		if typeof(hp) ~= "number" then
			hp = 100
		end
		fr.Visible = hp >= 0 -- -1 = severed: the segment is gone
		if hp >= 0 then
			fr.BackgroundColor3 = healthColor(hp)
			local edge = fr:FindFirstChildOfClass("UIStroke")
			if edge then
				edge.Color = if hp <= 0 then Color3.fromRGB(150, 30, 30) else Color3.fromRGB(0, 0, 0)
			end
		end
	end
end

local function buildHud(s: Session)
	local gui = Instance.new("ScreenGui")
	gui.Name = "GladiatorDuelsHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	s.gui = gui
	s.bars.Me = makeBar(gui, "Me", UDim2.new(0.37, 0, 0, 92), Color3.fromRGB(80, 190, 90), false)
	s.bars.Opp = makeBar(gui, "Opp", UDim2.new(0.63, 0, 0, 92), Color3.fromRGB(200, 60, 50), true)
	s.labels.MeName = makeLabel(gui, "MeName", UDim2.new(0.37, 0, 0, 74), UDim2.new(0.22, 0, 0, 20), 16)
	s.labels.OppName = makeLabel(gui, "OppName", UDim2.new(0.63, 0, 0, 74), UDim2.new(0.22, 0, 0, 20), 16)
	s.labels.Weapon = makeLabel(gui, "Weapon", UDim2.new(0.5, 0, 0, 112), UDim2.new(0.4, 0, 0, 18), 14)
	s.labels.Big = makeLabel(gui, "Big", UDim2.fromScale(0.5, 0.32), UDim2.new(0.6, 0, 0, 60), 44)
	s.labels.Small = makeLabel(gui, "Small", UDim2.fromScale(0.5, 0.4), UDim2.new(0.6, 0, 0, 30), 22)
	s.labels.Small.TextColor3 = Color3.fromRGB(255, 210, 90)
	s.labels.Hint = makeLabel(gui, "Hint", UDim2.new(0.5, 0, 1, -24), UDim2.new(0.8, 0, 0, 20), 14)
	s.labels.Hint.TextTransparency = 0.2
	s.labels.MeName.Text = "You"
	s.body.Me = makeBody(gui, "Me", 0, "You")
	s.body.Opp = makeBody(gui, "Opp", 1, "Opponent")

	if UserInputService.TouchEnabled then
		-- Swing pad: the right side of the screen, above the jump button.
		local pad = Instance.new("Frame")
		pad.Name = "SwingPad"
		pad.AnchorPoint = Vector2.new(1, 0)
		pad.Position = UDim2.new(1, -10, 0.18, 0)
		pad.Size = UDim2.fromScale(0.42, 0.47)
		pad.BackgroundColor3 = Color3.new(1, 1, 1)
		pad.BackgroundTransparency = 0.9
		pad.Active = true
		pad.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 16)
		corner.Parent = pad
		local padText = makeLabel(pad, "Text", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 0.2), 16)
		padText.Text = "Swipe here to swing"
		padText.TextTransparency = 0.5

		table.insert(
			s.connections,
			pad.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch and not s.swingTouch then
					s.swingTouch = input
					s.touchLast = input.Position
				end
			end)
		)

		local block = Instance.new("TextButton")
		block.Name = "Block"
		block.AnchorPoint = Vector2.new(1, 1)
		block.Position = UDim2.new(1, -150, 1, -40)
		block.Size = UDim2.fromOffset(90, 90)
		block.BackgroundColor3 = Color3.fromRGB(150, 30, 30)
		block.BackgroundTransparency = 0.3
		block.Text = "Block"
		block.Font = Enum.Font.GothamBold
		block.TextSize = 18
		block.TextColor3 = Color3.new(1, 1, 1)
		block.Parent = gui
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = block
		table.insert(
			s.connections,
			block.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.blocking = true
				end
			end)
		)
		table.insert(
			s.connections,
			block.InputEnded:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch then
					s.blocking = false
				end
			end)
		)

		-- Move buttons in a row left of Block. A press is queued in s.requests and started in update.
		local moves = {
			{ name = "Thrust", x = -245, color = Color3.fromRGB(176, 124, 58) },
			{ name = "Dodge", x = -320, color = Color3.fromRGB(70, 130, 90) },
		}
		for _, move in ipairs(moves) do
			local button = Instance.new("TextButton")
			button.Name = move.name
			button.AnchorPoint = Vector2.new(1, 1)
			button.Position = UDim2.new(1, move.x, 1, -40)
			button.Size = UDim2.fromOffset(70, 70)
			button.BackgroundColor3 = move.color
			button.BackgroundTransparency = 0.3
			button.Text = move.name
			button.Font = Enum.Font.GothamBold
			button.TextSize = 14
			button.TextColor3 = Color3.new(1, 1, 1)
			button.Parent = gui
			local buttonRound = Instance.new("UICorner")
			buttonRound.CornerRadius = UDim.new(1, 0)
			buttonRound.Parent = button
			table.insert(
				s.connections,
				button.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.Touch then
						s.requests[move.name] = true
					end
				end)
			)
		end
	end
end

local function popText(at: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = at
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.StudsOffset = Vector3.new(0, 1.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = anchor
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.3
	l.Text = text
	l.Parent = bb
	anchor.Parent = workspace
	task.spawn(function()
		for i = 1, 20 do
			bb.StudsOffset = Vector3.new(0, 1.5 + i * 0.08, 0)
			l.TextTransparency = math.max(0, (i - 10) / 10)
			task.wait(0.04)
		end
	end)
	Debris:AddItem(anchor, 1)
end

-- ===== Pose helpers =====
local function aimDir(yaw: number, pitch: number): Vector3
	return (CFrame.Angles(0, -yaw, 0) * CFrame.Angles(pitch, 0, 0)).LookVector
end

-- Eases `current` towards `goal` like a critically damped spring: no jump in speed at the start or the end.
-- `time` is roughly how long most of the way takes; `maxSpeed` caps the rate. Returns the new value and speed.
local function smoothDamp(
	current: number,
	goal: number,
	velocity: number,
	time: number,
	maxSpeed: number,
	dt: number
): (number, number)
	local omega = 2 / math.max(time, 1e-3)
	local x = omega * dt
	local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local reach = maxSpeed * time
	local change = math.clamp(current - goal, -reach, reach)
	local temp = (velocity + omega * change) * dt
	local newVelocity = (velocity - omega * temp) * decay
	local value = current - change + (change + temp) * decay
	-- never overshoot the goal
	if (goal - current > 0) == (value > goal) then
		value = goal
		newVelocity = 0
	end
	return value, newVelocity
end

local function isPole(s: Session): boolean
	return POLE_WEAPONS[s.character:GetAttribute("PD_WeaponId") or ""] == true and s.tailLength > 1
end

-- Side-to-side aim limits for the weapon in hand: to the left (a negative yaw) and to the right.
local function yawLimits(s: Session): (number, number)
	if isPole(s) then
		return POLE_YAW_LEFT, POLE_YAW_RIGHT
	end
	return YAW_LIMIT, YAW_LIMIT
end

-- How far (studs) the hands must slide forward along `aim` so that the shaft behind the rear hand, `back` studs
-- long, stays out of the body box. All in the facing frame `basis`.
local function poleSlide(basis: CFrame, rear: Vector3, aim: Vector3, back: number): number
	local slide = 0
	while slide < POLE_SLIDE_MAX do
		local clear = true
		for k = 0, 6 do
			local p = basis:PointToObjectSpace(rear + aim * (slide - back * k / 6))
			if math.abs(p.X) < BODY_HALF_X and math.abs(p.Z) < BODY_HALF_Z and p.Y < BODY_TOP and p.Y > BODY_BOTTOM then
				clear = false
				break
			end
		end
		if clear then
			break
		end
		slide += 0.1
	end
	return slide
end

-- One frame of swing drag (`d` in pixels, X right, Y down). A quick drag after a rest starts a stroke: the aim
-- jumps to the wind-up on the opposite side, and the drag made meanwhile is applied once the weapon is there.
local function drag(s: Session, d: Vector2, sens: number, dt: number)
	local now = os.clock()
	if not s.swingHeld then
		s.swingHeld = true
		s.idle = STROKE_REST
		s.windUntil = 0
	end
	local speed = d.Magnitude / math.max(dt, 1e-3)
	if speed < STROKE_IDLE then
		s.idle += dt
	elseif s.idle >= STROKE_REST and speed >= STROKE_START then
		local dir = d.Unit
		s.idle = 0
		local left, right = yawLimits(s)
		local windYaw = math.clamp(-dir.X * WIND_YAW, -left, right)
		local windPitch = GUARD_PITCH * (1 - math.abs(dir.Y)) + dir.Y * (if dir.Y > 0 then WIND_HIGH else WIND_LOW)
		if math.max(math.abs(windYaw - s.aimYaw), math.abs(windPitch - s.aimPitch)) <= WIND_MAX_TURN then
			s.yaw, s.pitch = windYaw, windPitch
			s.windUntil = now + STROKE_WINDUP
			s.windBuffer = Vector2.zero
		end
	elseif speed >= STROKE_START then
		s.idle = 0
	end
	if now < s.windUntil then
		s.windBuffer += d
		return
	end
	local gain = if s.windUntil > 0 then STROKE_GAIN else 1
	d = (d + s.windBuffer) * gain
	s.windBuffer = Vector2.zero
	if s.idle >= STROKE_REST * 3 then
		s.windUntil = 0 -- a long rest ends the stroke: back to fine aim
	end
	s.yaw += d.X * sens
	s.pitch -= d.Y * sens
end

local function setTarget(s: Session, joint: string, rot: CFrame)
	local t = s.targets[joint]
	if t then
		t.att.CFrame = t.c0 * rot
	end
end

-- How far the current thrust has moved the hand and tip along the aim (studs), or nil when not thrusting.
-- Wind-up eases back, the stab drives forward fast, a short hold, then an eased return to the guard.
local function thrustReach(s: Session): number?
	local at = s.thrustAt
	if not at then
		return nil
	end
	local t = os.clock() - at
	if t < THRUST_WINDUP then
		return THRUST_BACK * math.sin(t / THRUST_WINDUP * math.pi / 2)
	end
	t -= THRUST_WINDUP
	if t < THRUST_STAB then
		return THRUST_BACK + (THRUST_REACH - THRUST_BACK) * (t / THRUST_STAB)
	end
	t -= THRUST_STAB
	if t < THRUST_HOLD then
		return THRUST_REACH
	end
	t -= THRUST_HOLD
	if t < THRUST_RECOVER then
		return THRUST_REACH * (1 - t / THRUST_RECOVER)
	end
	s.thrustAt = nil
	return nil
end

local function startThrust(s: Session)
	if s.thrustAt or s.blocking or s.humanoid.PlatformStand then
		return
	end
	s.thrustAt = os.clock()
	s.lunged = false
end

-- Adds a velocity to every loose body part (each ragdoll limb is its own assembly), like a server Shove.
local function pushBody(s: Session, velocity: Vector3)
	for _, part in ipairs(s.character:GetDescendants()) do
		if part:IsA("BasePart") and part.AssemblyRootPart == part and not part.Anchored then
			part.AssemblyLinearVelocity += velocity
		end
	end
end

-- Side-step: a hop to the side the player is walking towards (relative to facing), or back if not sideways.
local function dodge(s: Session, basis: CFrame)
	local now = os.clock()
	if now < s.nextDodge or s.humanoid.PlatformStand or s.humanoid.FloorMaterial == Enum.Material.Air then
		return
	end
	s.nextDodge = now + DODGE_COOLDOWN
	local move = basis:VectorToObjectSpace(s.humanoid.MoveDirection)
	local dir = if math.abs(move.X) > 0.3 then Vector3.new(math.sign(move.X), 0, 0) else Vector3.new(0, 0, 1)
	pushBody(s, basis:VectorToWorldSpace(dir) * DODGE_SPEED + Vector3.new(0, 6, 0))
end

local function opponentFocus(): Vector3?
	local id = player:GetAttribute("PD_OppId")
	if typeof(id) == "number" and id > 0 then
		local opp = Players:GetPlayerByUserId(id)
		local head = opp and opp.Character and opp.Character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			return head.Position
		end
	end
	local focus = player:GetAttribute("PD_Focus")
	if typeof(focus) == "Vector3" then
		return focus
	end
	return nil
end

-- ===== Per-frame update =====
local function update(s: Session, dt: number)
	local root = s.root
	if not root.Parent then
		return
	end
	local camera = workspace.CurrentCamera

	-- Facing (yaw only)
	local focus = opponentFocus()
	local look = root.CFrame.LookVector
	if focus then
		local flat = Vector3.new(focus.X - root.Position.X, 0, focus.Z - root.Position.Z)
		if flat.Magnitude > 0.5 then
			look = flat.Unit
		end
	end
	look = Vector3.new(look.X, 0, look.Z)
	look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
	local basis = CFrame.lookAt(root.Position, root.Position + look)
	if s.facing then
		s.facing.CFrame = basis
	end

	-- Aim input
	-- Never trust a missed button-up event (e.g. focus lost while holding): check the button itself.
	if s.swingMouse and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		s.swingMouse = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	-- Studio-only test hook: the workspace attribute PD_DebugStroke (Vector2, screen direction: X right, Y down)
	-- makes a fast drag that way for half a second, every 1.6 seconds.
	local debugStroke = if RunService:IsStudio() then workspace:GetAttribute("PD_DebugStroke") else nil
	if s.swingMouse then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		drag(s, UserInputService:GetMouseDelta(), MOUSE_SENS, dt)
	elseif s.swingTouch then
		drag(s, s.touchDelta, TOUCH_SENS, dt)
	elseif typeof(debugStroke) == "Vector2" and debugStroke.Magnitude > 0 and os.clock() % 1.6 < 0.5 then
		drag(s, debugStroke.Unit * 1500 * dt, MOUSE_SENS, dt)
	else
		s.swingHeld = false
	end
	s.touchDelta = Vector2.zero
	if s.swingPad then
		local a = 1 - math.exp(-STICK_RATE * dt)
		s.yaw += (s.stick.X * YAW_LIMIT - s.yaw) * a
		s.pitch += (s.stick.Y * PITCH_MAX - s.pitch) * a
	end
	-- Studio-only test hook: a server-set player attribute PD_DebugAim (Vector2, degrees) holds the aim there.
	local debugAim = if RunService:IsStudio() then player:GetAttribute("PD_DebugAim") else nil
	-- The workspace attribute PD_DebugSweep (number: sweeps per second) swings the aim in a figure of eight.
	local debugSweep = if RunService:IsStudio() then workspace:GetAttribute("PD_DebugSweep") else nil
	if type(debugSweep) == "number" and debugSweep > 0 then
		local t = os.clock() * debugSweep * math.pi * 2
		debugAim = Vector2.new(55 * math.sin(t), 35 * math.sin(t * 2))
	end
	if typeof(debugAim) == "Vector2" then
		s.yaw, s.pitch = math.rad(debugAim.X), math.rad(debugAim.Y)
	end
	-- Studio-only test hook: the workspace attribute PD_DebugWalk (Vector3 in the facing frame: X right,
	-- Z back) walks the fighter that way and back again, 1.2 s each, to check the stepping without holding keys.
	local debugWalk = if RunService:IsStudio() then workspace:GetAttribute("PD_DebugWalk") else nil
	if typeof(debugWalk) == "Vector3" and debugWalk.Magnitude > 0 then
		local there = os.clock() % 2.4 < 1.2
		s.humanoid:Move(basis:VectorToWorldSpace(if there then debugWalk else -debugWalk))
	end
	local swinging = s.swingMouse or s.swingPad or s.swingTouch ~= nil or debugAim ~= nil or s.swingHeld
	if not swinging and not s.blocking then
		local a = 1 - math.exp(-RETURN_RATE * dt)
		s.yaw += (GUARD_YAW - s.yaw) * a
		s.pitch += (GUARD_PITCH - s.pitch) * a
	end
	-- Clamp before use: one big flick on a large mouse pad can add hundreds of degrees in a single frame.
	local yawLeft, yawRight = yawLimits(s)
	s.yaw = math.clamp(s.yaw, -yawLeft, yawRight)
	s.pitch = math.clamp(s.pitch, PITCH_MIN, PITCH_MAX)
	local goalYaw, goalPitch = s.yaw, s.pitch
	if s.blocking then
		s.thrustAt = nil -- blocking cancels a thrust
		goalYaw, goalPitch = BLOCK_YAW, BLOCK_PITCH
	end
	-- Studio-only test hook: the workspace attribute PD_DebugMove ("Thrust" or "Dodge") does that
	-- move every 2 seconds.
	local debugMove = if RunService:IsStudio() then workspace:GetAttribute("PD_DebugMove") else nil
	if type(debugMove) == "string" and os.clock() - debugMoveAt > 2 then
		debugMoveAt = os.clock()
		s.requests[debugMove] = true
	end
	-- Moves pressed since the last frame (keys, gamepad buttons and phone buttons all queue here).
	if s.requests.Thrust then
		startThrust(s)
	end
	if s.requests.Dodge then
		dodge(s, basis)
	end
	table.clear(s.requests)
	local reach = thrustReach(s)
	if reach then
		goalYaw = math.clamp(goalYaw, -THRUST_YAW_LIMIT, THRUST_YAW_LIMIT)
		goalPitch = math.clamp(goalPitch, THRUST_PITCH_MIN, THRUST_PITCH_MAX)
		if not s.lunged and os.clock() - (s.thrustAt :: number) >= THRUST_WINDUP then
			s.lunged = true
			if not s.humanoid.PlatformStand then
				pushBody(s, look * THRUST_LUNGE)
			end
		end
	end
	-- The aim the weapon follows turns at most AIM_SLEW rad/s, so a flick becomes a fast swing the weapon can
	-- keep up with, instead of a jump that lets the blade's momentum carry it round the head.
	local smooth = if swinging and not s.blocking then AIM_SMOOTH_SWING else AIM_SMOOTH_STANCE
	s.aimYaw, s.aimYawVel = smoothDamp(s.aimYaw, goalYaw, s.aimYawVel, smooth, AIM_SLEW, dt)
	s.aimPitch, s.aimPitchVel = smoothDamp(s.aimPitch, goalPitch, s.aimPitchVel, smooth, AIM_SLEW, dt)

	-- Sprint: the server sets the base walk speed (injuries, slows); a change this script did not make is the
	-- server's, and becomes the new base.
	local humanoid = s.humanoid
	if s.setSpeed == nil or math.abs(humanoid.WalkSpeed - s.setSpeed) > 0.01 then
		s.baseSpeed = humanoid.WalkSpeed
	end
	local walkSpeed = s.baseSpeed * (if s.sprinting and not s.blocking then SPRINT_MULT else 1)
	if humanoid.WalkSpeed ~= walkSpeed then
		humanoid.WalkSpeed = walkSpeed
	end
	s.setSpeed = walkSpeed
	local yaw, pitch = s.aimYaw, s.aimPitch

	-- Weapon targets
	-- Everything is measured from points fixed to the root (the shoulder was measured once at the start). Using
	-- the live, swaying body would make the target chase the body, and the body chase the target.
	if s.weaponTarget then
		-- The aim picks the tip point on a sphere round the chest (ARC_CENTRE, in front of the body). The hand
		-- sits close to the body, on the line from the belt to that point (DuelPose.handPoint), and the blade
		-- points from the hand to it, so the tip
		-- follows the mouse's arc and the sphere's centre keeps it in front of the face, never behind the head.
		local centre = basis:PointToWorldSpace(
			Vector3.new(s.shoulderRest.X * ARC_CENTRE.X, s.shoulderRest.Y + ARC_CENTRE.Y, ARC_CENTRE.Z)
		)
		local aimWorld = basis:VectorToWorldSpace(aimDir(yaw, pitch))
		local tipPos = centre + aimWorld * (HAND_DISTANCE + s.bladeLength)
		local handPos = DuelPose.handPoint(basis, s.shoulderRest, tipPos, s.bladeLength, pitch)
		if isPole(s) then
			-- Pole weapon: the rear hand by the right hip, the shaft along the aim, slid forward if the part
			-- behind the rear hand would go through the body.
			local rear = basis:PointToWorldSpace(Vector3.new(POLE_HIP.X, s.shoulderRest.Y + POLE_HIP.Y, POLE_HIP.Z))
			rear += aimWorld * poleSlide(basis, rear, aimWorld, math.max(0, s.tailLength - s.offGripLength))
			handPos = rear + aimWorld * s.offGripLength
			tipPos = handPos + aimWorld * s.bladeLength
		end
		if reach then
			-- Thrust: hand and tip move together along the aim, so the blade drives in point first.
			tipPos += aimWorld * reach
			handPos += aimWorld * reach
		end
		local aim = (tipPos - handPos).Unit
		local up = basis.UpVector
		if math.abs(aim:Dot(up)) > 0.97 then
			up = -basis.LookVector
		end
		-- Weapon +Y runs along the blade: turn lookAt's -Z onto +Y. The target lives on the root, in root space.
		local goal = CFrame.lookAt(handPos, handPos + aim, up) * CFrame.Angles(-math.pi / 2, 0, 0)
		s.weaponTarget.CFrame = root.CFrame:ToObjectSpace(goal)
		local marker = s.marker
		if marker then
			marker.Position = tipPos
			marker.Transparency = (swinging or reach ~= nil) and 0.35 or 1
		end
	end

	-- Muscles
	local vel = root.AssemblyLinearVelocity
	local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local moving = math.clamp(speed / 12, 0, 1)
	s.phase += dt * (4 + speed * 0.6)
	local stride = math.rad(35) * moving
	local swingL = math.sin(s.phase) * stride
	local kneeL = math.max(0, math.cos(s.phase)) * stride * 1.3
	local kneeR = math.max(0, -math.cos(s.phase)) * stride * 1.3
	local pose = s.pose
	if pose then
		-- R15: the shared pose (stance, stepping feet, arm shape, head). See ReplicatedStorage.DuelPose.
		DuelPose.step(pose, dt, {
			basis = basis,
			yaw = yaw,
			pitch = pitch,
			blocking = s.blocking,
			lunge = if reach then math.max(0, reach) / THRUST_REACH else 0,
			shoveLift = nil,
			shoveElbow = 0,
			focus = focus,
		})
	elseif s.isR15 then
		-- R15 rig the shared pose could not use (a joint is missing): the simple walk cycle.
		local lean = if reach then THRUST_LEAN * math.max(0, reach) / THRUST_REACH else 0
		setTarget(s, "Root", CFrame.Angles(-math.rad(8) * moving - lean, 0, 0))
		setTarget(s, "Waist", CFrame.Angles(0, -yaw * 0.3, 0))
		setTarget(s, "LeftHip", CFrame.Angles(swingL + math.rad(8), 0, 0))
		setTarget(s, "RightHip", CFrame.Angles(-swingL + math.rad(8), 0, 0))
		setTarget(s, "LeftKnee", CFrame.Angles(-kneeL - math.rad(12), 0, 0))
		setTarget(s, "RightKnee", CFrame.Angles(-kneeR - math.rad(12), 0, 0))
		setTarget(s, "RightElbow", CFrame.Angles(math.rad(25), 0, 0))
		-- Free left arm: fist up in a guard, swinging against the weapon arm for balance; higher when blocking.
		do
			local guardLift = s.blocking and math.rad(70) or math.rad(40)
			setTarget(s, "LeftShoulder", CFrame.Angles(0, yaw * 0.25, 0) * CFrame.Angles(guardLift, 0, 0))
			setTarget(s, "LeftElbow", CFrame.Angles(math.rad(85), 0, 0))
		end
	else
		-- R6: legs only swing (the classic rig has no knees or elbows)
		setTarget(s, "LeftHip", CFrame.Angles(0, 0, -swingL))
		setTarget(s, "RightHip", CFrame.Angles(0, 0, -swingL))
		local r6Lift = if s.blocking then -math.rad(70) else -math.rad(30)
		setTarget(s, "LeftShoulder", CFrame.Angles(0, 0, r6Lift))
	end

	-- Camera: behind you, looking past you at the opponent
	if camera then
		camera.CameraType = Enum.CameraType.Scriptable
		local head = s.character:FindFirstChild("Head")
		local myHead = (head and head:IsA("BasePart")) and head.Position or root.Position + Vector3.new(0, 1.5, 0)
		local target = focus or (myHead + look * 10)
		local right = look:Cross(Vector3.yAxis)
		local pos = root.Position - look * CAM_BACK + Vector3.new(0, CAM_UP, 0) + right * CAM_SIDE
		local goal = CFrame.lookAt(pos, myHead:Lerp(target, 0.6))
		-- Studio-only test hook: the workspace attribute PD_DebugCam (Vector3: right, up, back from your own
		-- fighter) moves the camera there, looking at the space between the fighters (to check poses side on).
		local debugCam = if RunService:IsStudio() then workspace:GetAttribute("PD_DebugCam") else nil
		if typeof(debugCam) == "Vector3" then
			local from = root.Position + right * debugCam.X + Vector3.new(0, debugCam.Y, 0) - look * debugCam.Z
			goal = CFrame.lookAt(from, root.Position + look * 2.5)
		end
		local current = s.camCF or goal
		current = current:Lerp(goal, 1 - math.exp(-CAM_SMOOTH * dt))
		s.camCF = current
		camera.CFrame = current
	end

	-- HUD
	local hp = player:GetAttribute("PD_HP")
	local oppHp = player:GetAttribute("PD_OppHP")
	local maxHpAttr = player:GetAttribute("PD_MaxHP")
	local maxHp = if typeof(maxHpAttr) == "number" and maxHpAttr > 0 then maxHpAttr else 100
	if typeof(hp) == "number" then
		s.bars.Me.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
	end
	if typeof(oppHp) == "number" then
		s.bars.Opp.Size = UDim2.fromScale(math.clamp(oppHp / maxHp, 0, 1), 1)
	end
	s.labels.OppName.Text = tostring(player:GetAttribute("PD_OppName") or "")
	if s.body.Me then
		updateBody(s.body.Me, "PD_J_", if typeof(hp) == "number" then hp / maxHp * 100 else hp)
		updateBody(s.body.Opp, "PD_OJ_", if typeof(oppHp) == "number" then oppHp / maxHp * 100 else oppHp)
	end
	s.labels.Weapon.Text = tostring(player:GetAttribute("PD_Weapon") or "")
	local result = player:GetAttribute("PD_Result")
	local fightAt = player:GetAttribute("PD_FightAt")
	local now = workspace:GetServerTimeNow()
	if typeof(result) == "string" and result ~= "" then
		s.labels.Big.Text = result
	elseif typeof(fightAt) == "number" and now < fightAt then
		s.labels.Big.Text = tostring(math.ceil(fightAt - now))
	elseif typeof(fightAt) == "number" and now < fightAt + 1 then
		s.labels.Big.Text = "FIGHT!"
	else
		s.labels.Big.Text = ""
	end
	s.labels.Small.Text = tostring(player:GetAttribute("PD_Disarmed") or "")
	s.labels.Hint.Text = controlsHint()
end

-- ===== Start / stop =====
local function stop()
	local s = session
	session = nil
	if not s then
		return
	end
	RunService:UnbindFromRenderStep("GladiatorDuels")
	ContextActionService:UnbindAction("PD_Block")
	ContextActionService:UnbindAction("PD_PadSwing")
	ContextActionService:UnbindAction("PD_Stick")
	ContextActionService:UnbindAction("PD_Thrust")
	ContextActionService:UnbindAction("PD_Sprint")
	if s.setSpeed and s.humanoid.Parent then
		s.humanoid.WalkSpeed = s.baseSpeed
	end
	ContextActionService:UnbindAction("PD_Dodge")
	for _, c in ipairs(s.connections) do
		c:Disconnect()
	end
	if s.gui then
		s.gui:Destroy()
	end
	if s.marker then
		s.marker:Destroy()
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = s.humanoid
	end
	task.delay(0.2, function()
		if s.humanoid.Parent and s.humanoid.Health > 0 then
			s.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local function start()
	stop()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	-- Wait for the server's joints and weapon to replicate.
	local deadline = os.clock() + 4
	while
		(not root:FindFirstChild("PD_Facing") or not root:FindFirstChild("PD_WeaponTarget"))
		and os.clock() < deadline
	do
		task.wait(0.05)
	end
	if player:GetAttribute("PD_Active") ~= true then
		return
	end

	local s: Session = {
		character = character,
		humanoid = humanoid,
		root = root,
		isR15 = humanoid.RigType == Enum.HumanoidRigType.R15,
		targets = {},
		shoulderRest = Vector3.new(1, 1.4, 0),
		facing = nil,
		weaponTarget = nil,
		bladeLength = 3.5,
		tailLength = 0,
		offGripLength = 0,
		marker = nil,
		yaw = GUARD_YAW,
		aimYaw = GUARD_YAW,
		aimPitch = GUARD_PITCH,
		aimYawVel = 0,
		aimPitchVel = 0,
		pitch = GUARD_PITCH,
		swingMouse = false,
		swingPad = false,
		swingTouch = nil,
		touchDelta = Vector2.zero,
		swingHeld = false,
		idle = 1,
		windUntil = 0,
		windBuffer = Vector2.zero,
		touchLast = nil,
		stick = Vector2.zero,
		blocking = false,
		thrustAt = nil,
		lunged = false,
		requests = {},
		lastClick = 0,
		sprinting = false,
		baseSpeed = humanoid.WalkSpeed,
		setSpeed = nil,
		nextDodge = 0,
		phase = 0,
		camCF = nil,
		connections = {},
		gui = nil,
		labels = {},
		bars = {},
		body = {},
		pose = nil,
	}

	-- Joints: Motor6Ds on classic rigs, AnimationConstraints on rigs with the avatar joint upgrade.
	-- The server disabled them and added a target attachment "PD_T_<joint>" on each joint's Part0.
	for _, joint in ipairs(character:GetDescendants()) do
		local part0: Instance? = nil
		local c0 = CFrame.identity
		if joint:IsA("Motor6D") then
			part0, c0 = joint.Part0, joint.C0
		elseif joint:IsA("AnimationConstraint") and joint.Attachment0 then
			part0, c0 = joint.Attachment0.Parent, joint.Attachment0.CFrame
		end
		if part0 then
			local key = (string.gsub(joint.Name, " ", ""))
			local t = part0:FindFirstChild("PD_T_" .. joint.Name)
			if t and t:IsA("Attachment") then
				s.targets[key] = { att = t, c0 = c0 }
			end
			if key == "RightShoulder" and part0:IsA("BasePart") then
				local a0 = part0:FindFirstChild("PD_A0_" .. joint.Name)
				if a0 and a0:IsA("Attachment") then
					s.shoulderRest = root.CFrame:PointToObjectSpace(a0.WorldPosition)
				end
			end
		end
	end
	local facing = root:FindFirstChild("PD_Facing")
	if facing and facing:IsA("AlignOrientation") then
		s.facing = facing
	end
	local weaponTarget = root:FindFirstChild("PD_WeaponTarget")
	if weaponTarget and weaponTarget:IsA("Attachment") then
		s.weaponTarget = weaponTarget
	end
	-- Blade length: from the grip to the far end of the Edge part.
	local weapon = character:FindFirstChild("PD_Weapon")
	local handle = weapon and weapon:FindFirstChild("Handle")
	local grip = handle and handle:FindFirstChild("PD_Grip")
	local edge = weapon and weapon:FindFirstChild("Edge")
	if grip and grip:IsA("Attachment") and edge and edge:IsA("BasePart") then
		local tip = if edge.Shape == Enum.PartType.Ball
			then edge.Position + (edge.Position - grip.WorldPosition).Unit * edge.Size.X / 2
			else (edge.CFrame * CFrame.new(0, edge.Size.Y / 2, 0)).Position
		s.bladeLength = (tip - grip.WorldPosition).Magnitude
		-- Tail: how far the weapon reaches below the grip (a spear's shaft and butt spike).
		local gripFrame = grip.WorldCFrame
		local lowest = 0
		for _, part in ipairs((weapon :: Instance):GetDescendants()) do
			if part:IsA("BasePart") then
				local rel = gripFrame:PointToObjectSpace(part.Position)
				lowest = math.min(lowest, rel.Y - math.max(part.Size.X, part.Size.Y, part.Size.Z) / 2)
			end
		end
		s.tailLength = -lowest
		local offGrip = handle and handle:FindFirstChild("PD_OffGrip")
		if offGrip and offGrip:IsA("Attachment") then
			s.offGripLength = (offGrip.WorldPosition - grip.WorldPosition).Magnitude
		end
	end
	if TIP_MARKER then
		local marker = Instance.new("Part")
		marker.Name = "PD_TipMarker"
		marker.Shape = Enum.PartType.Ball
		marker.Size = Vector3.new(0.25, 0.25, 0.25)
		marker.Material = Enum.Material.Neon
		marker.Color = Color3.fromRGB(255, 230, 160)
		marker.Anchored = true
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CanTouch = false
		marker.CastShadow = false
		marker.Transparency = 1
		marker.Parent = workspace.CurrentCamera
		s.marker = marker
	end
	s.pose = DuelPose.new(character)
	session = s
	buildHud(s)

	-- Input
	table.insert(
		s.connections,
		UserInputService.InputBegan:Connect(function(input, processed)
			if input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
				s.swingMouse = true
				-- A double click is a thrust.
				local now = os.clock()
				if now - s.lastClick <= DOUBLE_CLICK then
					s.requests.Thrust = true
					s.lastClick = 0
				else
					s.lastClick = now
				end
			end
		end)
	)
	table.insert(
		s.connections,
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				s.swingMouse = false
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			elseif input == s.swingTouch then
				s.swingTouch = nil
				s.touchLast = nil
			end
		end)
	)
	table.insert(
		s.connections,
		UserInputService.TouchMoved:Connect(function(touch)
			if touch == s.swingTouch and s.touchLast then
				local d = touch.Position - s.touchLast
				s.touchLast = touch.Position
				s.touchDelta += Vector2.new(d.X, d.Y)
			end
		end)
	)
	table.insert(
		s.connections,
		humanoid:GetPropertyChangedSignal("PlatformStand"):Connect(function()
			-- The server makes the body limp for knockdowns; get back up when it ends.
			if not humanoid.PlatformStand and humanoid.Health > 0 then
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end)
	)
	ContextActionService:BindActionAtPriority("PD_Block", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			s.blocking = true
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			s.blocking = false
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2, Enum.KeyCode.F)
	ContextActionService:BindActionAtPriority("PD_PadSwing", function(_, inputState)
		s.swingPad = inputState == Enum.UserInputState.Begin or inputState == Enum.UserInputState.Change
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.ButtonR2)
	ContextActionService:BindActionAtPriority("PD_Stick", function(_, inputState, input)
		if inputState == Enum.UserInputState.Cancel then
			s.stick = Vector2.zero
		else
			s.stick = Vector2.new(input.Position.X, input.Position.Y)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Thumbstick2)
	-- Moves: queued here, started in update (see s.requests).
	for move, keys in
		{
			Thrust = { Enum.KeyCode.ButtonX },
			Dodge = { Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl, Enum.KeyCode.ButtonB },
		}
	do
		ContextActionService:BindActionAtPriority("PD_" .. move, function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				s.requests[move] = true
			end
			return Enum.ContextActionResult.Sink
		end, false, 3000, table.unpack(keys))
	end

	ContextActionService:BindActionAtPriority("PD_Sprint", function(_, inputState)
		s.sprinting = inputState == Enum.UserInputState.Begin
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)

	RunService:BindToRenderStep("GladiatorDuels", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if session == s then
			update(s, dt)
		end
	end)
end

player:GetAttributeChangedSignal("PD_Active"):Connect(function()
	if player:GetAttribute("PD_Active") == true then
		start()
	else
		stop()
	end
end)

-- ===== Server events (shoves, hit numbers) =====
local function onEvent(kind: string, a: any, b: any, c: any)
	local s = session
	if kind == "Shove" and s and typeof(a) == "Vector3" then
		-- Push every loose body part (each ragdoll limb is its own assembly).
		for _, part in ipairs(s.character:GetDescendants()) do
			if part:IsA("BasePart") and part.AssemblyRootPart == part and not part.Anchored then
				part.AssemblyLinearVelocity += a
			end
		end
		-- "Hit" (damage numbers, "Stab") and "Parry" ("Parried") popups are not shown (J-Rose, Dec 16): the server
		-- still sends them, the client ignores them.
	elseif kind == "Injury" and typeof(a) == "Vector3" and type(b) == "string" then
		-- A joint got worse ("Left knee broken!"). Shown a little above the hit so it does not cover the number.
		popText(
			a + Vector3.new(0, 1.5, 0),
			b,
			c == true and Color3.fromRGB(255, 140, 40) or Color3.fromRGB(255, 200, 120)
		)
	end
end

local function hookRemote(remote: Instance)
	if remote.Name == "GladiatorDuelsEvent" and remote:IsA("RemoteEvent") then
		remote.OnClientEvent:Connect(onEvent)
	end
end
for _, child in ipairs(ReplicatedStorage:GetChildren()) do
	hookRemote(child)
end
ReplicatedStorage.ChildAdded:Connect(hookRemote)

-- ===== Swing effects for every duelling weapon (trail and swing sound) =====
-- Runs for all players' weapons, not just your own, so everyone sees and hears a fast swing. Purely visual:
-- speed here is measured locally from the edge's movement and never affects damage.
local TRAIL_SPEED = 22 -- edge speed (studs/s) above which the trail shows
local WHOOSH_SPEED = 45 -- edge speed above which a swing sound plays
local WHOOSH_GAP = 0.35 -- seconds before the same weapon can whoosh again
local WHOOSH_SOUND = "rbxasset://sounds/swordlunge.wav"

type WeaponFx = { last: Vector3?, nextWhoosh: number, sound: Sound? }
local weaponFx: { [BasePart]: WeaponFx } = setmetatable({}, { __mode = "k" }) :: any

RunService.Heartbeat:Connect(function(dt)
	if dt <= 0 then
		return
	end
	local now = os.clock()
	for _, p in ipairs(Players:GetPlayers()) do
		local weapon = p.Character and p.Character:FindFirstChild("PD_Weapon")
		local edge = weapon and weapon:FindFirstChild("Edge")
		if edge and edge:IsA("BasePart") then
			local fx = weaponFx[edge]
			if not fx then
				fx = { last = nil, nextWhoosh = 0, sound = nil }
				weaponFx[edge] = fx
			end
			local pos = edge.Position
			local speed = fx.last and (pos - fx.last).Magnitude / dt or 0
			fx.last = pos
			local trail = edge:FindFirstChild("PD_Trail")
			if trail and trail:IsA("Trail") then
				trail.Enabled = speed > TRAIL_SPEED
			end
			if speed > WHOOSH_SPEED and now >= fx.nextWhoosh then
				fx.nextWhoosh = now + WHOOSH_GAP
				local sound = fx.sound
				if not sound then
					local newSound = Instance.new("Sound")
					newSound.Name = "PD_Whoosh"
					newSound.SoundId = WHOOSH_SOUND
					newSound.RollOffMaxDistance = 80
					newSound.Parent = edge
					fx.sound = newSound
					sound = newSound
				end
				if sound then
					sound.Volume = math.clamp(speed / 90, 0.3, 1)
					sound.PlaybackSpeed = 0.9 + math.random() * 0.2
					sound:Play()
				end
			end
		end
	end
end)

-- ===== Spectating (out of the tournament) =====
-- The server marks an eliminated player PD_Spectate and lists every running duel as a "PD_Duel" card in
-- workspace.Arenas.GladiatorDuels (names, the two root parts, Done). The camera circles one duel; a click, tap,
-- E / Q or R1 / L1 switches duel, and a finished duel is left for one still going.
local SPECTATE_DISTANCE, SPECTATE_HEIGHT = 24, 11
local SPECTATE_TURN = math.rad(12) -- camera orbit speed, per second

local spectating = false
local spectateIndex = 1
local spectateAngle = 0
local spectateGui: ScreenGui? = nil
local spectateLabel: TextLabel? = nil
local spectateConn: RBXScriptConnection? = nil

local function duelCards(): { Configuration }
	local out: { Configuration } = {}
	local arenas = workspace:FindFirstChild("Arenas")
	local folder = arenas and arenas:FindFirstChild("GladiatorDuels")
	if folder then
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("Configuration") and d.Name == "PD_Duel" then
				table.insert(out, d)
			end
		end
	end
	return out
end

local function cardRoots(card: Configuration): (BasePart?, BasePart?)
	local a, b = card:FindFirstChild("RootA"), card:FindFirstChild("RootB")
	local ra = if a and a:IsA("ObjectValue") then a.Value else nil
	local rb = if b and b:IsA("ObjectValue") then b.Value else nil
	return if ra and ra:IsA("BasePart") and ra.Parent then ra else nil,
		if rb and rb:IsA("BasePart") and rb.Parent then rb else nil
end

local function spectateStep(dt: number)
	local camera = workspace.CurrentCamera
	local label = spectateLabel
	if not camera or session then
		return
	end
	local cards = duelCards()
	-- Prefer duels still going; with none, show the last ones until the round folder goes.
	local live: { Configuration } = {}
	for _, card in ipairs(cards) do
		if card:GetAttribute("Done") ~= true then
			table.insert(live, card)
		end
	end
	local list = if #live > 0 then live else cards
	spectateAngle += SPECTATE_TURN * dt
	camera.CameraType = Enum.CameraType.Scriptable
	if #list == 0 then
		-- Between rounds: the whole arena from above.
		local eye = Vector3.new(math.cos(spectateAngle) * 150, 90, math.sin(spectateAngle) * 150)
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, Vector3.new(0, 0, 0)), math.min(1, dt * 3))
		if label then
			label.Text = "Spectating. Next round soon..."
		end
		return
	end
	spectateIndex = (spectateIndex - 1) % #list + 1
	local card = list[spectateIndex]
	local ra, rb = cardRoots(card)
	local focus: Vector3
	if ra and rb then
		focus = (ra.Position + rb.Position) / 2
	elseif ra or rb then
		focus = ((ra or rb) :: BasePart).Position
	else
		spectateIndex += 1
		return
	end
	local eye = focus
		+ Vector3.new(
			math.cos(spectateAngle) * SPECTATE_DISTANCE,
			SPECTATE_HEIGHT,
			math.sin(spectateAngle) * SPECTATE_DISTANCE
		)
	camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, focus + Vector3.new(0, 1, 0)), math.min(1, dt * 6))
	if label then
		label.Text = string.format(
			"Spectating %d of %d: %s vs %s%s\nClick, tap or E / Q to switch",
			spectateIndex,
			#list,
			tostring(card:GetAttribute("NameA")),
			tostring(card:GetAttribute("NameB")),
			if card:GetAttribute("Done") == true then " (over)" else ""
		)
	end
end

local function stopSpectating()
	if not spectating then
		return
	end
	spectating = false
	RunService:UnbindFromRenderStep("GladiatorDuelsSpectate")
	ContextActionService:UnbindAction("PD_SpectateNext")
	ContextActionService:UnbindAction("PD_SpectatePrev")
	if spectateConn then
		spectateConn:Disconnect()
		spectateConn = nil
	end
	if spectateGui then
		spectateGui:Destroy()
		spectateGui = nil
		spectateLabel = nil
	end
	local camera = workspace.CurrentCamera
	if camera and not session then
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function startSpectating()
	if spectating then
		return
	end
	spectating = true
	spectateIndex = 1
	local gui = Instance.new("ScreenGui")
	gui.Name = "GladiatorDuelsSpectate"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -30)
	label.Size = UDim2.fromOffset(520, 56)
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.Text = "Spectating"
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	gui.Parent = player:WaitForChild("PlayerGui")
	spectateGui = gui
	spectateLabel = label

	spectateConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			spectateIndex += 1
		end
	end)
	ContextActionService:BindActionAtPriority("PD_SpectateNext", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			spectateIndex += 1
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.E, Enum.KeyCode.ButtonR1)
	ContextActionService:BindActionAtPriority("PD_SpectatePrev", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			spectateIndex -= 1
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Q, Enum.KeyCode.ButtonL1)
	RunService:BindToRenderStep("GladiatorDuelsSpectate", Enum.RenderPriority.Camera.Value + 2, spectateStep)
end

local function spectateChanged()
	if player:GetAttribute("PD_Spectate") == true then
		startSpectating()
	else
		stopSpectating()
	end
end
player:GetAttributeChangedSignal("PD_Spectate"):Connect(spectateChanged)
spectateChanged()
