--!strict
-- BalloonBattle (ModuleScript in ServerStorage > MiniGames)
-- Every player rides their own hot-air balloon with a cannon on the basket rim. The arena floods (a water
-- surface built by this script rises over the sand). Fly with the move keys, Space to rise, Q / Shift to sink.
-- Aim with the mouse and click to fire (phone: Fire button, aims at the screen centre). Three cannon hits pop
-- a balloon; it drops into the water. Anyone whose basket goes below the waterline is out (popped, or just
-- flown too low). Last balloon flying wins; at the time limit everyone still up wins.
-- Meant for 3+ players (MinPlayers); for now it stays in the rotation at any player count.
-- Physics: each balloon is one welded assembly (basket floor = root) owned by its player's client, which sets
-- the BalloonLift LinearVelocity and BalloonFacing AlignOrientation (BalloonBattleClient). The server places
-- the balloons, seats the players, fires the cannonballs and decides hits, pops and who is out.
-- Remote: ReplicatedStorage.BalloonBattle   ("Fire", aimPoint: Vector3)
-- Player attributes: BalloonHits (hits left). ObjectValue "BalloonBattle" under the player points at the balloon.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")

local BalloonBattle = {}
BalloonBattle.Name = "Balloon Battle"
BalloonBattle.Description =
	"Hot-air balloons with cannons over a flooded arena! Pop the others and stay above the water!"
BalloonBattle.MinPlayers = 3 -- not enforced yet (the game stays in the rotation at any player count)

local REMOTE_NAME = "BalloonBattle"

-- timing
local COUNTDOWN = 3
local WATER_RISE = 10 -- seconds for the water to reach its full height
local ROUND_TIME = 180
local FIRE_COOLDOWN = 1.5

-- balloons
local HITS = 3
local START_HEIGHT = 45 -- basket floor above the sand at the start
local START_R = 120 -- balloons start in a ring this far from the centre
local MAX_HEIGHT = 140 -- the client keeps balloons below this (above the sand)
local MAX_R = 200 -- and inside this radius
local ENVELOPE = 18 -- balloon diameter
local POP_FALL_LIMIT = 8 -- seconds after a pop before the player is out anyway

-- cannonballs
local BALL_SPEED = 140
local BALL_GRAVITY = 30
local BALL_SIZE = 1.6
local BALL_LIFE = 4

-- water
local SAND_TOP = 1.0
local WATER_DEPTH = 30
local WATER_R = 218

local COLORS = {
	Color3.fromRGB(220, 60, 50),
	Color3.fromRGB(240, 170, 40),
	Color3.fromRGB(60, 160, 220),
	Color3.fromRGB(90, 190, 90),
	Color3.fromRGB(170, 90, 200),
	Color3.fromRGB(240, 120, 170),
	Color3.fromRGB(40, 190, 180),
	Color3.fromRGB(250, 230, 90),
	Color3.fromRGB(150, 100, 60),
	Color3.fromRGB(240, 240, 240),
}
local WICKER = Color3.fromRGB(150, 110, 60)
local IRON = Color3.fromRGB(45, 45, 50)
local ROPE = Color3.fromRGB(200, 180, 140)

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

type Balloon = {
	owner: Player,
	model: Model,
	root: BasePart, -- basket floor
	seat: Seat,
	envelope: BasePart,
	muzzle: BasePart,
	lift: LinearVelocity,
	hits: number,
	popped: boolean,
	poppedAt: number,
}

-- Builds a balloon with its basket floor centred at `at`, facing `look`. Everything is welded to the floor.
local function buildBalloon(parent: Instance, owner: Player, at: Vector3, look: Vector3, color: Color3): Balloon
	local model = Instance.new("Model")
	model.Name = "Balloon_" .. owner.Name
	model:SetAttribute("BalloonOwner", owner.UserId)
	local base = CFrame.lookAt(at, at + look)
	local function at3(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	-- basket
	local root = part(model, "Basket", Vector3.new(6, 0.6, 6), at3(0, 0, 0), WICKER, Enum.Material.WoodPlanks)
	root.CanCollide = true
	for _, w in ipairs({
		{ Vector3.new(6, 3.4, 0.5), Vector3.new(0, 2, -2.75) },
		{ Vector3.new(6, 3.4, 0.5), Vector3.new(0, 2, 2.75) },
		{ Vector3.new(0.5, 3.4, 6), Vector3.new(-2.75, 2, 0) },
		{ Vector3.new(0.5, 3.4, 6), Vector3.new(2.75, 2, 0) },
	}) do
		local p = part(model, "BasketWall", w[1], at3(w[2].X, w[2].Y, w[2].Z), WICKER, Enum.Material.Fabric)
		p.CanCollide = true
	end
	part(model, "Rim", Vector3.new(6.4, 0.4, 6.4), at3(0, 3.8, 0), Color3.fromRGB(110, 75, 40), Enum.Material.Wood)
	local seat = Instance.new("Seat")
	seat.Name = "BalloonSeat"
	seat.Size = Vector3.new(2, 0.4, 2)
	seat.CFrame = at3(0, 0.5, 0.8)
	seat.Transparency = 1
	seat.Anchored = true
	seat.CanCollide = false
	seat.Parent = model
	-- envelope, ropes, burner
	local envY = 4 + 3 + ENVELOPE / 2
	local envelope = part(
		model,
		"Envelope",
		Vector3.new(ENVELOPE, ENVELOPE * 1.1, ENVELOPE),
		at3(0, envY, 0),
		color,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	for _, c in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
		local from = at3(2.8 * c[1], 3.8, 2.8 * c[2]).Position
		local to = at3(4.2 * c[1], envY - ENVELOPE * 0.42, 4.2 * c[2]).Position
		local mid = (from + to) / 2
		part(
			model,
			"Rope",
			Vector3.new(0.2, 0.2, (to - from).Magnitude),
			CFrame.lookAt(mid, to),
			ROPE,
			Enum.Material.Fabric
		)
	end
	local burner = part(
		model,
		"Burner",
		Vector3.new(1.2, 1, 1.2),
		at3(0, envY - ENVELOPE * 0.55 - 1.4, 0),
		IRON,
		Enum.Material.Metal
	)
	-- a small steady flame (a Fire effect streams a huge trail across the camera when the balloon moves)
	local flame = part(
		model,
		"Flame",
		Vector3.new(0.7, 1.4, 0.7),
		at3(0, envY - ENVELOPE * 0.55 - 0.4, 0),
		Color3.fromRGB(255, 150, 40),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	flame.Transparency = 0.15
	flame.CanQuery = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 60)
	light.Range = 12
	light.Brightness = 2
	light.Parent = burner
	-- cannon on the front rim (front = -Z, the way the balloon faces)
	part(
		model,
		"CannonMount",
		Vector3.new(1.4, 0.8, 1.4),
		at3(0, 4.2, -3),
		Color3.fromRGB(90, 60, 35),
		Enum.Material.Wood
	)
	part(
		model,
		"CannonBarrel",
		Vector3.new(3.6, 1, 1),
		at3(0, 4.9, -4.2) * CFrame.Angles(0, math.rad(90), 0),
		IRON,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	local muzzle = part(model, "Muzzle", Vector3.new(0.4, 0.4, 0.4), at3(0, 4.9, -6.2), IRON, Enum.Material.Metal)
	muzzle.Transparency = 1
	-- weld everything to the basket floor
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root then
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
		end
	end
	-- movers, driven by the owner's client
	local att = Instance.new("Attachment")
	att.Name = "BalloonAttachment"
	att.Parent = root
	local lift = Instance.new("LinearVelocity")
	lift.Name = "BalloonLift"
	lift.Attachment0 = att
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.VectorVelocity = Vector3.zero
	lift.MaxForce = 4e5
	lift.Parent = root
	local face = Instance.new("AlignOrientation")
	face.Name = "BalloonFacing"
	face.Mode = Enum.OrientationAlignmentMode.OneAttachment
	face.Attachment0 = att
	face.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
	face.MaxTorque = 1e6
	face.Responsiveness = 12
	face.Parent = root
	model.PrimaryPart = root
	model.Parent = parent
	return {
		owner = owner,
		model = model,
		root = root,
		seat = seat,
		envelope = envelope,
		muzzle = muzzle,
		lift = lift,
		hits = HITS,
		popped = false,
		poppedAt = 0,
	}
end

function BalloonBattle.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("BalloonBattle")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BalloonBattle"
	folder.Parent = arenas
	local ballFolder = Instance.new("Folder")
	ballFolder.Name = "Cannonballs"
	ballFolder.Parent = folder

	local oldRemote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = REMOTE_NAME
	remote:SetAttribute("MaxHeight", SAND_TOP + MAX_HEIGHT)
	remote:SetAttribute("MaxR", MAX_R)
	remote:SetAttribute("FireCooldown", FIRE_COOLDOWN)
	remote:SetAttribute("Flying", false)
	remote.Parent = ReplicatedStorage

	-- the water: a flat cylinder that grows upwards from the sand
	local water = part(
		folder,
		"FloodWater",
		Vector3.new(0.2, WATER_R * 2, WATER_R * 2),
		CFrame.new(0, SAND_TOP, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(40, 110, 150),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	water.CanQuery = false
	water.Reflectance = 0.08
	water.Transparency = 0.15
	local waterLevel = SAND_TOP
	local function setWater(level: number)
		waterLevel = level
		local h = math.max(0.2, level - (SAND_TOP - 0.1))
		water.Size = Vector3.new(h, WATER_R * 2, WATER_R * 2)
		water.CFrame = CFrame.new(0, SAND_TOP - 0.1 + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	setWater(SAND_TOP)

	-- ===== balloons =====
	local balloons: { [Player]: Balloon } = {}
	local out: { [Player]: boolean } = {}
	local saved: { [Humanoid]: { jumpPower: number, jumpHeight: number } } = {}
	local lastFire: { [Player]: number } = {}
	local roundOver = false

	local players = ctx.Players :: { Player }
	for i, player in ipairs(players) do
		local a = (i - 1) / math.max(1, #players) * 2 * math.pi
		local at = Vector3.new(math.cos(a) * START_R, SAND_TOP + START_HEIGHT, math.sin(a) * START_R)
		local look = -Vector3.new(at.X, 0, at.Z).Unit
		local b = buildBalloon(folder, player, at, look, COLORS[(i - 1) % #COLORS + 1])
		balloons[player] = b
		player:SetAttribute("BalloonHits", HITS)
		local ref = Instance.new("ObjectValue")
		ref.Name = "BalloonBattle"
		ref.Value = b.model
		ref.Parent = TestBots.container(player)
		-- sit the player in the basket, with jumping off (jumping would throw them out of the seat)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid then
			saved[humanoid] = { jumpPower = humanoid.JumpPower, jumpHeight = humanoid.JumpHeight }
			humanoid.JumpPower = 0
			humanoid.JumpHeight = 0
			character:PivotTo(b.seat.CFrame + Vector3.new(0, 3, 0))
			b.seat:Sit(humanoid)
		end
	end

	local function unseat(player: Player)
		local c = player.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Sit = false
		end
		local b = balloons[player]
		if b then
			local w = b.seat:FindFirstChild("SeatWeld")
			if w then
				w:Destroy()
			end
		end
	end

	local function knockOut(player: Player, why: string)
		if out[player] or not ctx.IsAlive(player) then
			return
		end
		out[player] = true
		ctx.SetStatus(player.Name .. why)
		unseat(player)
		local b = balloons[player]
		task.delay(0.2, function()
			if ctx.IsAlive(player) then
				ctx.Eliminate(player)
			end
			if b and b.model.Parent then
				Debris:AddItem(b.model, 3)
			end
		end)
	end

	local function pop(b: Balloon)
		if b.popped then
			return
		end
		b.popped = true
		b.poppedAt = os.clock()
		b.lift.Enabled = false
		local burst =
			part(folder, "Pop", Vector3.new(1, 1, 1), b.envelope.CFrame, b.envelope.Color, Enum.Material.Fabric)
		burst.Transparency = 1
		burst.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(b.envelope.Color)
		e.Size = NumberSequence.new(2, 0.5)
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Speed = NumberRange.new(25, 45)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = 0
		e.Parent = burst
		e:Emit(60)
		Debris:AddItem(burst, 2)
		for _, d in ipairs(b.model:GetChildren()) do
			if d.Name == "Envelope" or d.Name == "Rope" then
				d:Destroy()
			end
		end
		ctx.SetStatus(b.owner.Name .. "'s balloon popped!")
	end

	local function hit(b: Balloon)
		if b.popped or out[b.owner] then
			return
		end
		b.hits -= 1
		b.owner:SetAttribute("BalloonHits", math.max(0, b.hits))
		if b.hits <= 0 then
			pop(b)
		else
			-- the balloon sags and darkens as it loses air
			local k = b.hits / HITS
			b.envelope.Size = Vector3.new(ENVELOPE, ENVELOPE * 1.1, ENVELOPE) * (0.75 + 0.25 * k)
			b.envelope.Color = b.envelope.Color:Lerp(Color3.fromRGB(60, 50, 45), 0.25)
		end
	end

	local function balloonOf(inst: Instance): Balloon?
		local model = inst:FindFirstAncestorOfClass("Model")
		while model do
			local owner = model:GetAttribute("BalloonOwner")
			if owner then
				for _, b in pairs(balloons) do
					if b.owner.UserId == owner then
						return b
					end
				end
			end
			local pl = TestBots.playerFromCharacter(model)
			if pl then
				return balloons[pl]
			end
			model = model:FindFirstAncestorOfClass("Model")
		end
		return nil
	end

	-- ===== cannon =====
	type Ball = { part: BasePart, pos: Vector3, vel: Vector3, by: Player, born: number }
	local balls: { Ball } = {}

	local gate = Remotes.gate(REMOTE_NAME)
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		local valid, _, aim = gate:check(player, ...)
		if not valid then
			return
		end
		local b = balloons[player]
		if roundOver or not b or b.popped or out[player] or remote:GetAttribute("Flying") ~= true then
			return
		end
		local now = os.clock()
		if lastFire[player] and now - lastFire[player] < FIRE_COOLDOWN then
			return
		end
		lastFire[player] = now
		local from = b.muzzle.Position
		local to = aim - from
		if to.Magnitude < 1 then
			return
		end
		local t = to.Magnitude / BALL_SPEED
		local vel = to.Unit * BALL_SPEED + Vector3.new(0, 0.5 * BALL_GRAVITY * t, 0)
		local p = part(
			ballFolder,
			"Cannonball",
			Vector3.new(BALL_SIZE, BALL_SIZE, BALL_SIZE),
			CFrame.new(from),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		p.CanQuery = false
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(200, 200, 200))
		smoke.Size = NumberSequence.new(1.5, 4)
		smoke.Transparency = NumberSequence.new(0.3, 1)
		smoke.Lifetime = NumberRange.new(0.6, 1)
		smoke.Speed = NumberRange.new(4, 8)
		smoke.Rate = 0
		smoke.Parent = p
		smoke:Emit(12)
		table.insert(balls, { part = p, pos = from, vel = vel, by = player, born = now })
	end)

	local stepConn = RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for i = #balls, 1, -1 do
			local f = balls[i]
			local newVel = f.vel - Vector3.new(0, BALL_GRAVITY * dt, 0)
			local step = (f.vel + newVel) * 0.5 * dt
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local skip: { Instance } = { ballFolder, water }
			local own = balloons[f.by]
			if own then
				table.insert(skip, own.model)
			end
			if f.by.Character then
				table.insert(skip, f.by.Character)
			end
			params.FilterDescendantsInstances = skip
			local result = workspace:Raycast(f.pos, step, params)
			local hitWater = (f.pos + step).Y < waterLevel
			if result or hitWater or now - f.born > BALL_LIFE then
				if result then
					local b = balloonOf(result.Instance)
					if b and b.owner ~= f.by then
						hit(b)
					end
				end
				f.part:Destroy()
				table.remove(balls, i)
			else
				f.pos += step
				f.vel = newVel
				f.part.CFrame = CFrame.new(f.pos)
			end
		end
	end)

	-- ===== the round =====
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Balloons ready... the arena is flooding! " .. i)
			task.wait(1)
		end
		-- let go: unanchor and hand each balloon to its player's client
		for player, b in pairs(balloons) do
			b.root.Anchored = false
			if player.Parent then
				pcall(function()
					b.root:SetNetworkOwner(player)
				end)
			end
		end
		remote:SetAttribute("Flying", true)
		local t0 = os.clock()
		while true do
			local t = os.clock() - t0
			if t > ROUND_TIME then
				break
			end
			setWater(SAND_TOP + WATER_DEPTH * math.clamp(t / WATER_RISE, 0, 1))
			local left = 0
			for player, b in pairs(balloons) do
				if not out[player] and ctx.IsAlive(player) then
					local c = player.Character
					local hum = c and c:FindFirstChildOfClass("Humanoid")
					-- keep the player in their seat (a stray jump would throw them out)
					if hum and not b.popped and b.seat.Occupant == nil and b.root.Parent then
						b.seat:Sit(hum)
					end
					if b.root.Position.Y < waterLevel then
						knockOut(player, " splashed into the water!")
					elseif b.popped and t > 0 and os.clock() - b.poppedAt > POP_FALL_LIMIT then
						knockOut(player, " went down with their balloon!")
					else
						left += 1
					end
				end
			end
			local need = if (ctx.StartCount or #players) >= 2 then 2 else 1
			if left < need or not ctx.ShouldContinue() then
				break
			end
			local msg = if t < WATER_RISE
				then "The water is rising! Fly up!"
				else "Pop the other balloons! Click to fire"
			ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_TIME - t))))
			task.wait(0.1)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			if not out[p] then
				table.insert(winners, p)
			end
		end
	end)
	if not ok then
		warn("Balloon Battle error: " .. tostring(err))
	end
	roundOver = true
	remote:SetAttribute("Flying", false)

	-- after everyone has been moved out: put jumping back, clear the balloons and drain the water
	for player in pairs(balloons) do
		unseat(player)
	end
	task.delay(0.5, function()
		stepConn:Disconnect()
		for humanoid, s in pairs(saved) do
			if humanoid.Parent then
				humanoid.JumpPower = s.jumpPower
				humanoid.JumpHeight = s.jumpHeight
			end
		end
		for _, player in ipairs(players) do
			if player.Parent then
				player:SetAttribute("BalloonHits", nil)
				local ref = player:FindFirstChild("BalloonBattle")
				if ref then
					ref:Destroy()
				end
			end
		end
		remote:Destroy()
		for _, b in pairs(balloons) do
			if b.model.Parent then
				b.model:Destroy()
			end
		end
		local from = waterLevel
		local d0 = os.clock()
		while os.clock() - d0 < 4 do
			setWater(from + (SAND_TOP - from) * ((os.clock() - d0) / 4))
			task.wait()
		end
		folder:Destroy()
	end)
	return winners
end

return BalloonBattle
