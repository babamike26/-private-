--!strict
-- BallSumo (ModuleScript in ServerStorage > MiniGames)
-- A round marble platform stands high above the arena sand on a column. Everyone is shrunk into a glass ball
-- (the same balls as Mount Olympus Ball Roll) on the platform. Roll into the others to knock them off. Every
-- SHRINK_EVERY seconds the platform's outer edge glows red and then the platform shrinks. Fall off and you're
-- out. Last ball on the platform wins; at the time limit everyone still on it wins.
-- The balls are rolled by OlympusBallClient (it switches on for any player with an "OlympusBall" ObjectValue):
-- move keys / joystick roll, Space hops. The arena floor and pit are not touched.

local PhysicsService = game:GetService("PhysicsService")
local TestBots = require(game:GetService("ReplicatedStorage"):WaitForChild("TestBots")) -- Studio-only fake test players

local BallSumo = {}
BallSumo.Name = "Ball Sumo"
BallSumo.Description = "Everyone's in a ball on a shrinking platform! Roll into the others and knock them off!"

-- round
local COUNTDOWN = 3
local ROUND_LIMIT = 120
local SHRINK_EVERY = 20
local SHRINK_WARN = 3 -- the outer edge glows this long before it goes
local SHRINK_TIME = 2
local RADII = { 56, 44, 34, 25, 17, 11 } -- platform radius, step by step
local CHECK_RATE = 10

-- platform
local TOP = 30 -- platform top (the sand is at about 1)
local THICK = 3
local OUT_BELOW = TOP - 8 -- a ball whose centre drops below this has fallen off
local START_R = 38 -- balls start in a ring this far from the centre

-- balls (same as Mount Olympus)
local SHRINK = 0.35
local BALL_SIZE = 5.5
local BALL_GROUP = "OlympusBall"
local RIDER_GROUP = "OlympusRider"
local BALL_COLORS = {
	Color3.fromRGB(80, 170, 255),
	Color3.fromRGB(255, 90, 90),
	Color3.fromRGB(110, 220, 110),
	Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(200, 120, 255),
	Color3.fromRGB(255, 150, 60),
	Color3.fromRGB(80, 230, 220),
	Color3.fromRGB(255, 120, 200),
	Color3.fromRGB(240, 240, 240),
	Color3.fromRGB(160, 110, 70),
}

local MARBLE = Color3.fromRGB(236, 232, 222)
local GOLD = Color3.fromRGB(212, 170, 60)
local WARN = Color3.fromRGB(255, 50, 40)

local function cylinder(parent: Instance, name: string, radius: number, height: number, center: Vector3, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.Size = Vector3.new(height, radius * 2, radius * 2)
	p.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function setRadius(p: BasePart, radius: number)
	p.Size = Vector3.new(p.Size.X, radius * 2, radius * 2)
end

-- ===== balls (copied from OlympusRoll so the two games stay independent) =====
local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function setupCollisionGroups()
	for _, name in ipairs({ BALL_GROUP, RIDER_GROUP }) do
		if not PhysicsService:IsCollisionGroupRegistered(name) then
			PhysicsService:RegisterCollisionGroup(name)
		end
	end
	for _, group in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
		PhysicsService:CollisionGroupSetCollidable(RIDER_GROUP, group.name, false)
	end
end

type Saved = { group: string, massless: boolean, canTouch: boolean }
type Racer = {
	player: Player,
	character: Model,
	ball: Part,
	value: ObjectValue,
	riderAttachment: Attachment,
	saved: { [BasePart]: Saved },
	scale: number,
	platformStand: boolean,
	gone: boolean,
}

local function makeRacer(player: Player, spot: Vector3, color: Color3, parent: Instance): Racer?
	local character = player.Character
	local root = getRoot(player)
	local humanoid = getHumanoid(player)
	if not (character and root and humanoid and humanoid.Health > 0) then
		return nil
	end
	local ball = Instance.new("Part")
	ball.Name = "Ball_" .. player.UserId
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.one * BALL_SIZE
	ball.Material = Enum.Material.Glass
	ball.Color = color
	ball.Transparency = 0.45
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.CustomPhysicalProperties = PhysicalProperties.new(1, 0.7, 0.25, 1, 1)
	ball.CollisionGroup = BALL_GROUP
	ball.Anchored = true
	ball.CFrame = CFrame.new(spot)
	ball.Parent = parent
	local center = Instance.new("Attachment")
	center.Name = "Center"
	center.Parent = ball

	local scale = character:GetScale()
	local platformStand = humanoid.PlatformStand
	humanoid.PlatformStand = true
	character:ScaleTo(scale * SHRINK)
	local saved: { [BasePart]: Saved } = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("BasePart") then
			saved[d] = { group = d.CollisionGroup, massless = d.Massless, canTouch = d.CanTouch }
			d.CollisionGroup = RIDER_GROUP
			d.Massless = true
			d.CanTouch = false
		end
	end
	character:PivotTo(CFrame.new(spot))
	root.AssemblyLinearVelocity = Vector3.zero

	local riderAttachment = Instance.new("Attachment")
	riderAttachment.Name = "OlympusRider"
	riderAttachment.Parent = root
	local follow = Instance.new("AlignPosition")
	follow.Name = "RiderFollow"
	follow.Attachment0 = riderAttachment
	follow.Attachment1 = center
	follow.RigidityEnabled = true
	follow.Parent = ball
	local upright = Instance.new("AlignOrientation")
	upright.Name = "RiderFacing" -- OlympusBallClient turns this to face the way the ball rolls
	upright.Mode = Enum.OrientationAlignmentMode.OneAttachment
	upright.Attachment0 = riderAttachment
	upright.RigidityEnabled = true
	upright.CFrame = CFrame.new()
	upright.Parent = ball

	local value = Instance.new("ObjectValue")
	value.Name = "OlympusBall" -- OlympusBallClient watches for this
	value.Value = ball
	value.Parent = TestBots.container(player)

	return {
		player = player,
		character = character,
		ball = ball,
		value = value,
		riderAttachment = riderAttachment,
		saved = saved,
		scale = scale,
		platformStand = platformStand,
		gone = false,
	}
end

local function releaseBall(r: Racer)
	if r.gone or not r.ball.Parent then
		return
	end
	r.ball.Anchored = false
	if r.player.Parent then
		pcall(function()
			r.ball:SetNetworkOwner(r.player)
		end)
	end
end

local function unmakeRacer(r: Racer)
	if r.gone then
		return
	end
	r.gone = true
	pcall(function()
		r.value:Destroy()
	end)
	pcall(function()
		r.ball:Destroy()
	end)
	pcall(function()
		r.riderAttachment:Destroy()
	end)
	local character = r.character
	if character.Parent and r.player.Character == character then
		pcall(function()
			for p, s in pairs(r.saved) do
				if p.Parent then
					p.CollisionGroup = s.group
					p.Massless = s.massless
					p.CanTouch = s.canTouch
				end
			end
			character:ScaleTo(r.scale)
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.PlatformStand = r.platformStand
			end
		end)
	end
end

-- ===== the round =====
function BallSumo.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("BallSumo")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BallSumo"
	folder.Parent = arenas
	setupCollisionGroups()

	-- the platform: a marble disc with a gold edge on a column; a red disc under it shows the edge that goes next
	local radius = RADII[1]
	local column = cylinder(folder, "Column", 9, TOP - THICK, Vector3.new(0, (TOP - THICK) / 2, 0), MARBLE, Enum.Material.Marble)
	column.CanCollide = true
	local edge = cylinder(folder, "GoldEdge", radius + 0.6, THICK - 0.4, Vector3.new(0, TOP - THICK / 2 - 0.1, 0), GOLD, Enum.Material.Metal)
	edge.CanCollide = false
	local warnDisc = cylinder(folder, "WarnEdge", radius, 0.2, Vector3.new(0, TOP + 0.05, 0), WARN, Enum.Material.Neon)
	warnDisc.CanCollide = false
	warnDisc.CanQuery = false
	warnDisc.Transparency = 1
	local disc = cylinder(folder, "Platform", radius, THICK, Vector3.new(0, TOP - THICK / 2, 0), MARBLE, Enum.Material.Marble)
	disc.CanCollide = true
	-- during a warning: a marble cap (looks only) over the part that stays, so just the outer band shows red
	local cap = cylinder(folder, "SafeCap", radius, 0.2, Vector3.new(0, TOP + 0.1, 0), MARBLE, Enum.Material.Marble)
	cap.CanCollide = false
	cap.CanQuery = false
	cap.Transparency = 1

	-- balls in a ring on the platform
	local racers: { [Player]: Racer } = {}
	local players = ctx.Players :: { Player }
	for i, player in ipairs(players) do
		local a = (i - 1) / math.max(1, #players) * 2 * math.pi
		local spot = Vector3.new(math.cos(a) * START_R, TOP + BALL_SIZE / 2 + 0.2, math.sin(a) * START_R)
		local r = makeRacer(player, spot, BALL_COLORS[(i - 1) % #BALL_COLORS + 1], folder)
		if r then
			racers[player] = r
		else
			ctx.Eliminate(player)
		end
	end

	local function knockOut(player: Player, why: string)
		local r = racers[player]
		if not r or r.gone then
			return
		end
		ctx.SetStatus(player.Name .. why)
		unmakeRacer(r)
		if ctx.IsAlive(player) then
			ctx.Eliminate(player)
		end
	end

	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Ball Sumo! Knock everyone off the platform... " .. i)
			task.wait(1)
		end
		ctx.SetStatus("GO! Roll into the others!")
		for _, r in pairs(racers) do
			releaseBall(r)
		end
		local t0 = os.clock()
		local step = 1 -- index into RADII
		local nextShrink = SHRINK_EVERY
		local warning = false
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			-- shrink the platform: warn, then shrink smoothly
			if step < #RADII and not warning and t >= nextShrink - SHRINK_WARN then
				warning = true
				local from, to = RADII[step], RADII[step + 1]
				step += 1
				task.spawn(function()
					-- warn: the band between the next radius and the edge glows red (the platform is still whole)
					setRadius(warnDisc, from)
					setRadius(cap, to)
					cap.Transparency = 0
					local w0 = os.clock()
					while os.clock() - w0 < SHRINK_WARN do
						warnDisc.Transparency = 0.1 + 0.5 * (math.sin((os.clock() - w0) * 10) * 0.5 + 0.5)
						task.wait()
					end
					-- shrink: the platform (and its red edge) pull in to the next radius
					local s0 = os.clock()
					while os.clock() - s0 < SHRINK_TIME do
						local k = (os.clock() - s0) / SHRINK_TIME
						local r = from + (to - from) * k
						setRadius(disc, r)
						setRadius(warnDisc, r)
						setRadius(edge, r + 0.6)
						task.wait()
					end
					setRadius(disc, to)
					setRadius(edge, to + 0.6)
					setRadius(warnDisc, to)
					warnDisc.Transparency = 1
					cap.Transparency = 1
					radius = to
					warning = false
				end)
				nextShrink += SHRINK_EVERY
			end
			-- who has fallen off
			local left = 0
			for player, r in pairs(racers) do
				if not r.gone then
					if not ctx.IsAlive(player) or not r.ball.Parent then
						unmakeRacer(r)
					elseif r.ball.Position.Y < OUT_BELOW then
						knockOut(player, " fell off the platform!")
					else
						left += 1
					end
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need then
				break
			end
			local msg = if warning then "The edge is crumbling! Get to the middle!" else "Knock them off!"
			ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_LIMIT - t))))
			task.wait(1 / CHECK_RATE)
		end
		for player, r in pairs(racers) do
			if not r.gone and ctx.IsAlive(player) then
				table.insert(winners, player)
			end
		end
	end)
	if not ok then
		warn("Ball Sumo error: " .. tostring(err))
	end

	-- everyone back to normal size before the game loop moves them out
	for _, r in pairs(racers) do
		unmakeRacer(r)
	end
	task.delay(0.5, function()
		folder:Destroy()
	end)
	return winners
end

return BallSumo
