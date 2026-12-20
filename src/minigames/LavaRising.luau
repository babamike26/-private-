-- LavaRising (ModuleScript in ServerStorage > MiniGames)
-- The arena floor splits open and a siege tower rises out of the lava pit.
-- A glass barrier rises around the arena to hold the lava in (without blocking the crowd's view).
-- Once the tower is fully up, everyone is put on its bottom deck and the floor doors slide all the way open.
-- Lava climbs up the pit, then floods the arena fast up to the 3rd floor. Climb the tower - three ways up:
--   inside switchback stairs, the outside spiral ramp, or the center climbing ladder.
-- From the 3rd floor up the lava slows, but the top three floors catch fire: the flames spread, the wood
-- chars and pieces break off, and in the end the top of the tower collapses into the lava.
-- Touch the lava and you burn. Last one standing wins (if the collapse takes everyone, the last to fall win).
-- The tower stands on a stone pedestal built at the start of the round, so it doesn't look like it floats.
-- The climbing ladders only go up to the 3rd floor; above that it's the stairs or the outside ramp.
-- Two small side towers stand east and west with plank bridges to floors 3 and 5 (the floor-5 bridges burn
-- through). A stone summit on the top deck outlasts the fire; its tiles drop in the last seconds. Weak spots
-- break holes in the decks, bronze shields block one bolt, and holding the lightning button charges it.
-- Lightning: click (or press E / the on-screen button) to shoot a bolt from your hand towards where you clicked;
-- the first player near its path gets knocked back (1 s cooldown). Client: LavaBoltClient. Remote: ReplicatedStorage.LavaBolt (this round only).
-- Uses ServerStorage.MiniGameAssets.SiegeTower and .LavaBarrier (built in their final, raised positions).

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local LavaRising = {}
LavaRising.Name = "Lava Rising"
LavaRising.Description =
	"A siege tower rises from the arena! Climb it before the lava floods the Colosseum. Stay above the lava to win!"

local LAVA_START = -40 -- lava surface in the pit
local LAVA_FLOOR = -1 -- lava reaches the arena floor at the end of phase 1
local LAVA_SLOW_AT = 56 -- just under the 3rd floor (deck at 58.2): from here the lava slows down
local LAVA_MAX = 110 -- tower top deck is at about 118
local PHASE1 = 6 -- seconds for the lava to fill the pit (the bottom deck goes under at the end)
local PHASE_FAST = 13 -- seconds for the lava to rise from the arena floor to LAVA_SLOW_AT
local PHASE_SLOW = 31 -- seconds for the last climb from LAVA_SLOW_AT to LAVA_MAX
local HOLD = 8 -- seconds at the top before the round ends
local FIRE_MIN_Y = 77 -- parts at or above this height (4th floor deck at 78.2 and up) can burn
local COLLAPSE_AFTER = 18 -- seconds after the fire starts before the burnt top of the tower collapses
local BURN_MIN, BURN_MAX = 6, 11 -- a burning part breaks off after this many seconds
local SPREAD_UP, SPREAD_SIDE = 0.35, 0.15 -- chance per half second that fire jumps to a part above / beside
local MAX_FIRES = 70 -- at most this many Fire effects at once (performance)
local CHAR = Color3.fromRGB(28, 20, 16)
local FLOOR3_ABOVE_BOTTOM = 60 -- the 3rd floor deck is 60 studs above the bottom deck (58.2 vs -1.8)
local BOLT_COOLDOWN = 1 -- seconds between a player's lightning bolts
local BOLT_RANGE = 45 -- studs: how far away a bolt can strike
local BOLT_WIDTH = 5 -- studs: a player this close to the bolt's path gets hit (so you don't need a perfect click)
local BOLT_PUSH = 90 -- knockback speed away from the caster
local BOLT_LIFT = 46 -- and upward
local BOLT_SOUND = "rbxasset://sounds/electronicpingshort.wav"
local TOWER_DROP = 175 -- the tower waits this far below its raised position
local GLASS_DROP = 127 -- the glass waits this far down (hidden under the arena floor)
local DOOR_FULL = 113 -- the floor slides all the way open (PitDoor SlideDist): the side towers need the whole pit
local TOWER_RISE_DELAY = 1.5 -- seconds after the doors start opening before the tower starts rising
local TOWER_RISE_TIME = 7
local ARENA_R = 210 -- lava radius (just inside the glass)
local BURN_TIME = 1.2 -- seconds of burning in the lava: the damage over this time is enough to kill
local BURN_TICKS = 4 -- the burn damage comes in this many hits (each one flashes the health bar)
local BURN_SOUND = "rbxassetid://135070355372217" -- "Sizzling" (Creator Store)
local UP = CFrame.Angles(0, 0, math.rad(90))
local FLOOR3_Y, FLOOR4_Y, FLOOR5_Y, TOP_Y = 58.2, 78.2, 98.2, 118.2 -- deck tops of the main tower
local GROUND_Y = -1.8 -- top of the main tower's bottom deck
local MAIN_HALF0, MAIN_HALF3, MAIN_HALF5 = 38, 27, 20 -- half-widths of the ground deck and floors 3 and 5 (where the bridges leave)
local MAIN_FLOORS = {
	{ y = 18.2, half = 30 },
	{ y = 38.2, half = 30 },
	{ y = 58.2, half = 27 },
	{ y = 78.2, half = 24 },
	{ y = 98.2, half = 20 },
}
local SIDE_X = 66 -- the two side towers stand this far east and west of the main tower
local SIDE_HALF = 11
local BRIDGE_W = 7
local BRIDGE_LIFT = 1.1 -- the bridges sit this far above the decks, clear of the deck rim beams
local BRIDGE_BURN_AFTER = 12 -- seconds after the fire starts before the floor-5 bridges burn through
local SUMMIT_T = 0.6 -- thickness of the stone tiles on the top deck
local SUMMIT_BREAK = 15 -- the summit tiles drop over the last this-many seconds (the last 2 s are the cap only)
local WEAK_EVERY = 3 -- seconds between new weak spots
local WEAK_WARN = 2.5 -- a weak spot glows this long before it breaks
local WEAK_SIZE = 7
local WEAK_MAX = 10
local SHIELDS = 4 -- shield pickups on the tower at once
local SHIELD_EVERY = 8 -- seconds before a taken shield is replaced
local CHARGE_RANGE = 15 -- a full charge adds this much range
local CHARGE_WIDTH = 2
local CHARGE_PUSH = 0.8 -- and this share more knockback
local CHARGE_COOLDOWN = 1 -- and this many seconds more cooldown
local WOOD_DECK = Color3.fromRGB(150, 110, 70)
local WOOD_DARK = Color3.fromRGB(96, 66, 40)
local ROPE = Color3.fromRGB(170, 140, 96)
local BRONZE_TRIM = Color3.fromRGB(176, 128, 60)

-- ===== helpers =====
local function animatePivot(model, fromCF, toCF, seconds)
	local t0 = os.clock()
	while model.Parent do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		model:PivotTo(fromCF:Lerp(toCF, t * t * (3 - 2 * t)))
		if t >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

local function getFloor()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

local function getDoors()
	local floor = getFloor()
	local doors = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	return doors
end

-- amount 0..1: the first third drops the doors, the rest slides them out to `slideDist`
local function placeDoors(doors, amount, slideDist)
	for _, door in ipairs(doors) do
		local closed = door:GetAttribute("ClosedPivot")
		local dir = door:GetAttribute("SlideX") or 1
		local drop = math.min(1, amount * 3) * 3.2
		local slide = math.max(0, (amount - 1 / 3) * 1.5) * slideDist
		door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
	end
end

local function moveDoors(open, seconds, slideDist)
	local doors = getDoors()
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = t * t * (3 - 2 * t)
		placeDoors(doors, open and e or (1 - e), slideDist)
		if t >= 1 then
			return
		end
		RunService.Heartbeat:Wait()
	end
end

-- free standing spots on the tower's bottom deck (not inside stairs, walls or the ladder)
local function deckSpots(tower, count)
	local deck = tower.PrimaryPart or tower:FindFirstChild("GroundDeck", true)
	local spots = {}
	if not deck or not deck:IsA("BasePart") then
		return spots
	end
	local top = deck.Position.Y + deck.Size.Y / 2
	local halfX, halfZ = deck.Size.X / 2 - 4, deck.Size.Z / 2 - 4
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { tower }
	local boxParams = OverlapParams.new()
	boxParams.FilterType = Enum.RaycastFilterType.Include
	boxParams.FilterDescendantsInstances = { tower }
	for _ = 1, count * 12 do
		if #spots >= count then
			break
		end
		local p = deck.CFrame * Vector3.new((math.random() * 2 - 1) * halfX, 0, (math.random() * 2 - 1) * halfZ)
		local hit = workspace:Raycast(Vector3.new(p.X, top + 12, p.Z), Vector3.new(0, -16, 0), rayParams)
		if hit and math.abs(hit.Position.Y - top) < 0.6 then
			local clear =
				workspace:GetPartBoundsInBox(CFrame.new(p.X, top + 3.2, p.Z), Vector3.new(3, 5.5, 3), boxParams)
			if #clear == 0 then
				table.insert(spots, Vector3.new(p.X, top + 3, p.Z))
			end
		end
	end
	return spots, top
end

-- a stone pedestal under the tower's bottom deck, down below the pit bed, so the tower stands on something
local function addPedestal(tower)
	local deck = tower.PrimaryPart
	if not deck then
		return
	end
	local top = deck.Position.Y - deck.Size.Y / 2
	local base = LAVA_START - 14
	local h = top - base
	local cx, cz = deck.Position.X, deck.Position.Z
	local model = Instance.new("Model")
	model.Name = "Pedestal"
	local function block(name, size, cf, color, material)
		local b = Instance.new("Part")
		b.Name = name
		b.Anchored = true
		b.Size = size
		b.CFrame = cf
		b.Color = color
		b.Material = material
		b.TopSurface = Enum.SurfaceType.Smooth
		b.BottomSurface = Enum.SurfaceType.Smooth
		b.Parent = model
	end
	local stone = Color3.fromRGB(92, 84, 76)
	local dark = Color3.fromRGB(64, 58, 52)
	block("Column", Vector3.new(50, h, 50), CFrame.new(cx, base + h / 2, cz), stone, Enum.Material.Slate)
	block("Cap", Vector3.new(58, 2, 58), CFrame.new(cx, top - 1, cz), dark, Enum.Material.Slate)
	block(
		"CapBand",
		Vector3.new(54, 1.2, 54),
		CFrame.new(cx, top - 2.6, cz),
		Color3.fromRGB(150, 112, 62),
		Enum.Material.Cobblestone
	)
	for k = 0, 3 do
		local a = k * math.pi / 2
		local dx, dz = math.cos(a), math.sin(a)
		block(
			"Buttress",
			Vector3.new(7, h - 3, 7),
			CFrame.new(cx + dx * 26, base + (h - 3) / 2, cz + dz * 26),
			dark,
			Enum.Material.Slate
		)
		block(
			"Buttress",
			Vector3.new(7, h - 3, 7),
			CFrame.new(cx + (dx - dz) * 26, base + (h - 3) / 2, cz + (dz + dx) * 26),
			dark,
			Enum.Material.Slate
		)
	end
	model.Parent = tower
end

-- the climbing ladders (TrussParts) stop at the 3rd floor: pieces above it are removed, a piece that crosses
-- it is shortened (truss lengths snap to 2 studs). Call while the tower is at its raised position.
local function trimLadders(tower)
	local deck = tower.PrimaryPart
	if not deck then
		return
	end
	local floor3 = deck.Position.Y + deck.Size.Y / 2 + FLOOR3_ABOVE_BOTTOM
	local limit = floor3 + 4 -- a little above the deck, so you can step off at the top
	for _, d in ipairs(tower:GetDescendants()) do
		if d:IsA("TrussPart") then
			local bottom = d.Position.Y - d.Size.Y / 2
			local top = d.Position.Y + d.Size.Y / 2
			if bottom >= floor3 - 1 then
				d:Destroy()
			elseif top > limit then
				local h = math.max(2, math.floor((limit - bottom) / 2) * 2)
				local rotation = d.CFrame - d.CFrame.Position
				d.Size = Vector3.new(d.Size.X, h, d.Size.Z)
				d.CFrame = CFrame.new(d.Position.X, bottom + h / 2, d.Position.Z) * rotation
			end
		end
	end
end

-- where a bolt leaves the caster: the right hand (R15), the right arm (R6), or chest height
local function handPosition(character: Model?, root: BasePart): Vector3
	local hand = character and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if hand and hand:IsA("BasePart") then
		return if hand.Name == "Right Arm" then (hand.CFrame * CFrame.new(0, -0.9, 0)).Position else hand.Position
	end
	return root.Position + root.CFrame.RightVector * 1.5 + Vector3.new(0, 0.5, 0)
end

-- a jagged lightning bolt from `from` (the caster's hand) to `to`, with a flash and a crack where it lands
local function drawBolt(from: Vector3, to: Vector3)
	local folder = Instance.new("Model")
	folder.Name = "LightningBolt"
	local dir = to - from
	local length = dir.Magnitude
	local frame = CFrame.lookAt(from, to)
	local points = { from }
	local steps = math.clamp(math.floor(length / 4), 4, 12)
	local jag = math.clamp(length * 0.06, 0.6, 2.5) -- how far the zigzag wanders off the straight line
	for i = 1, steps - 1 do
		local p = from:Lerp(to, i / steps)
		local side = frame.RightVector * (math.random() * 2 - 1) * jag + frame.UpVector * (math.random() * 2 - 1) * jag
		table.insert(points, p + side)
	end
	table.insert(points, to)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local seg = Instance.new("Part")
		seg.Name = "Bolt"
		seg.Anchored = true
		seg.CanCollide = false
		seg.CanQuery = false
		seg.CanTouch = false
		seg.Material = Enum.Material.Neon
		seg.Color = Color3.fromRGB(190, 220, 255)
		seg.Size = Vector3.new(0.6, 0.6, (b - a).Magnitude + 0.3)
		seg.CFrame = CFrame.lookAt((a + b) / 2, b)
		seg.Parent = folder
	end
	local flash = Instance.new("Part")
	flash.Name = "Flash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.Transparency = 1
	flash.Size = Vector3.new(1, 1, 1)
	flash.Position = to
	flash.Parent = folder
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 210, 255)
	light.Range = 40
	light.Brightness = 8
	light.Parent = flash
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(220, 240, 255), Color3.fromRGB(120, 170, 255))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.9, 0.1)
	sparks.Lifetime = NumberRange.new(0.3, 0.7)
	sparks.Speed = NumberRange.new(18, 34)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 0
	sparks.Parent = flash
	local sound = Instance.new("Sound")
	sound.SoundId = BOLT_SOUND
	sound.Volume = 1.5
	sound.PlaybackSpeed = 0.35
	sound.RollOffMaxDistance = 300
	sound.Parent = flash
	folder.Parent = workspace:FindFirstChild("Arenas") or workspace
	sparks:Emit(40)
	sound:Play()
	-- flicker, then fade
	task.spawn(function()
		for i = 1, 6 do
			for _, seg in ipairs(folder:GetChildren()) do
				if seg:IsA("BasePart") and seg.Name == "Bolt" then
					seg.Transparency = if i % 2 == 0 then 0.6 else i * 0.1
				end
			end
			light.Brightness = 8 - i
			task.wait(0.05)
		end
	end)
	Debris:AddItem(folder, 1)
end

-- the top three floors catch fire, char, break apart piece by piece and finally collapse
local function makeBurner(tower)
	local rng = Random.new()
	local pedestal = tower:FindFirstChild("Pedestal")
	local entries = {}
	local lowerLadders = {} -- ladder (TrussPart) pieces below the burning floors: they come down with the collapse
	for _, d in ipairs(tower:GetDescendants()) do
		if d:IsA("BasePart") and not (pedestal and d:IsDescendantOf(pedestal)) then
			if d.Position.Y >= FIRE_MIN_Y then
				table.insert(entries, { part = d, pos = d.Position, color = d.Color, near = {} })
			elseif d:IsA("TrussPart") then
				table.insert(lowerLadders, { part = d, pos = d.Position, color = d.Color, near = {} })
			end
		end
	end
	for i, a in ipairs(entries) do
		for j, b in ipairs(entries) do
			if i ~= j and (a.pos - b.pos).Magnitude < 14 then
				table.insert(a.near, b)
			end
		end
	end
	local fires = 0

	local function ignite(e, now)
		if e.litAt or not e.part.Parent then
			return
		end
		e.litAt = now
		e.fallAt = now + rng:NextNumber(BURN_MIN, BURN_MAX)
		if fires < MAX_FIRES then
			fires += 1
			local f = Instance.new("Fire")
			f.Name = "TowerFire"
			local s = math.clamp(math.max(e.part.Size.X, e.part.Size.Z) * 0.6, 3, 9)
			f.Size = s
			f.Heat = 12
			f.Color = Color3.fromRGB(255, 130, 30)
			f.SecondaryColor = Color3.fromRGB(255, 50, 0)
			f.Parent = e.part
			e.fire = f
		end
	end

	local function crumble(e, push)
		if e.fallen then
			return
		end
		e.fallen = true
		local part = e.part
		if not part.Parent then
			return
		end
		for _, joint in ipairs(part:GetJoints()) do
			joint:Destroy()
		end
		part.Anchored = false
		part.CanCollide = true
		part.Color = CHAR
		part.AssemblyLinearVelocity = push
		part.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-2, 2), rng:NextNumber(-2, 2), rng:NextNumber(-2, 2))
		if e.fire then
			fires -= 1
			task.delay(3, function()
				if e.fire then
					e.fire.Enabled = false
				end
			end)
		end
		Debris:AddItem(part, 9)
	end

	local burner = {}

	-- light the lowest burnable parts (the 4th floor)
	function burner.start(now)
		table.sort(entries, function(a, b)
			return a.pos.Y < b.pos.Y
		end)
		local n = math.min(8, #entries)
		for i = 1, n do
			ignite(entries[rng:NextInteger(1, math.min(#entries, 40))], now)
		end
	end

	-- spread, char and drop pieces (call about twice a second)
	function burner.step(now)
		for _, e in ipairs(entries) do
			if e.litAt and not e.fallen then
				local age = now - e.litAt
				e.part.Color = e.color:Lerp(CHAR, math.min(1, age / 10) * 0.85)
				if age > 1 then
					for _, n in ipairs(e.near) do
						if not n.litAt then
							-- fire climbs faster than it spreads sideways
							local chance = if n.pos.Y > e.pos.Y + 1 then SPREAD_UP else SPREAD_SIDE
							if rng:NextNumber() < chance then
								ignite(n, now)
							end
						end
					end
				end
				if now >= e.fallAt then
					crumble(e, Vector3.new(rng:NextNumber(-4, 4), -6, rng:NextNumber(-4, 4)))
				end
			end
		end
	end

	-- everything still standing up there comes down, lowest first
	function burner.collapse()
		table.sort(entries, function(a, b)
			return a.pos.Y < b.pos.Y
		end)
		task.spawn(function()
			for i, e in ipairs(entries) do
				if not e.fallen then
					local out = Vector3.new(e.pos.X, 0, e.pos.Z)
					out = if out.Magnitude > 1 then out.Unit else Vector3.new(1, 0, 0)
					crumble(e, out * rng:NextNumber(4, 14) + Vector3.new(0, rng:NextNumber(-8, 4), 0))
				end
				if i % 12 == 0 then
					task.wait(0.05)
				end
			end
			-- the ladders hung off the top of the tower: they fall with it, top pieces first
			table.sort(lowerLadders, function(a, b)
				return a.pos.Y > b.pos.Y
			end)
			for _, e in ipairs(lowerLadders) do
				local out = Vector3.new(e.pos.X, 0, e.pos.Z)
				out = if out.Magnitude > 1
					then out.Unit
					else Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)).Unit
				crumble(e, out * rng:NextNumber(3, 8) + Vector3.new(0, -4, 0))
				task.wait(0.08)
			end
		end)
	end

	return burner
end

local function setPitOpen(on)
	local floor = getFloor()
	local pit = floor and floor:FindFirstChild("LavaPit")
	if pit then
		pit:SetAttribute("Open", on)
		for _, l in ipairs(pit:GetDescendants()) do
			if l:IsA("PointLight") then
				l.Enabled = on
			end
		end
	end
end

-- ===== the rising lava =====
local function makeLava(parent)
	local m = Instance.new("Model")
	m.Name = "RisingLava"
	local movers = {}
	local function mk(name, size, cf, color, mat, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.Parent = m
		return p
	end
	local body = mk(
		"LavaBody",
		Vector3.new(1, ARENA_R * 2, ARENA_R * 2),
		CFrame.new(0, LAVA_START, 0) * UP,
		Color3.fromRGB(255, 90, 15),
		Enum.Material.CrackedLava,
		Enum.PartType.Cylinder
	)
	local glow = mk(
		"LavaGlow",
		Vector3.new(0.3, ARENA_R * 2 - 2, ARENA_R * 2 - 2),
		CFrame.new(0, 0.15, 0) * UP,
		Color3.fromRGB(255, 130, 30),
		Enum.Material.Neon,
		Enum.PartType.Cylinder
	)
	glow.Transparency = 0.6
	table.insert(movers, { part = glow, base = glow.CFrame })
	for k = 0, 8 do
		local a = k / 8 * 2 * math.pi
		local r = k == 0 and 0 or 120
		local h = mk(
			"LavaLight",
			Vector3.new(1, 1, 1),
			CFrame.new(math.cos(a) * r, 8, math.sin(a) * r),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		h.Transparency = 1
		local l = Instance.new("PointLight")
		l.Range = 60
		l.Brightness = 2.5
		l.Color = Color3.fromRGB(255, 110, 35)
		l.Parent = h
		table.insert(movers, { part = h, base = h.CFrame })
	end
	for k = 0, 11 do
		local a = k / 12 * 2 * math.pi
		local r = (k % 2 == 0) and 90 or 170
		local fx = mk(
			"FXEmitter",
			Vector3.new(36, 1, 36),
			CFrame.new(math.cos(a) * r, 0.5, math.sin(a) * r),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		fx.Transparency = 1
		local e = Instance.new("ParticleEmitter")
		e.Name = "Embers"
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(0.6, 0.1)
		e.Lifetime = NumberRange.new(2.5, 4)
		e.Speed = NumberRange.new(6, 14)
		e.SpreadAngle = Vector2.new(20, 20)
		e.Acceleration = Vector3.new(0, 3, 0)
		e.Rate = 10
		e.Parent = fx
		local f = Instance.new("Fire")
		f.Size = 14
		f.Heat = 14
		f.Color = Color3.fromRGB(255, 120, 20)
		f.SecondaryColor = Color3.fromRGB(255, 40, 0)
		f.Parent = fx
		table.insert(movers, { part = fx, base = fx.CFrame })
	end
	m.Parent = parent
	-- surface lights/flames/embers only show once the lava is over the arena floor
	local effects = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("PointLight") or d:IsA("Fire") or d:IsA("ParticleEmitter") then
			table.insert(effects, d)
		end
	end
	local effectsOn = nil
	local function setLevel(y)
		local on = y > -0.5
		if on ~= effectsOn then
			effectsOn = on
			for _, e in ipairs(effects) do
				e.Enabled = on
			end
		end
		local bottom = LAVA_START - 8
		local h = math.max(1, y - bottom)
		body.Size = Vector3.new(h, ARENA_R * 2, ARENA_R * 2)
		body.CFrame = CFrame.new(0, bottom + h / 2, 0) * UP
		for _, mv in ipairs(movers) do
			mv.part.CFrame = mv.base + Vector3.new(0, y, 0)
		end
	end
	setLevel(LAVA_START)
	return m, setLevel
end

-- fiery splash where a player hits the lava, and sets them on fire
local function lavaSplash(root, lavaY)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.Position = Vector3.new(root.Position.X, lavaY + 0.5, root.Position.Z)
	holder.Parent = workspace
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 100), Color3.fromRGB(255, 70, 10))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.8, 0.1)
	sparks.Lifetime = NumberRange.new(0.6, 1.3)
	sparks.Speed = NumberRange.new(22, 40)
	sparks.SpreadAngle = Vector2.new(50, 50)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Rate = 0
	sparks.Parent = holder
	sparks:Emit(50)
	local blob = Instance.new("ParticleEmitter")
	blob.Texture = "rbxasset://textures/particles/fire_main.dds"
	blob.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 50, 0))
	blob.LightEmission = 0.8
	blob.Size = NumberSequence.new(4, 9)
	blob.Transparency = NumberSequence.new(0.1, 1)
	blob.Lifetime = NumberRange.new(0.5, 1)
	blob.Speed = NumberRange.new(8, 16)
	blob.SpreadAngle = Vector2.new(70, 70)
	blob.EmissionDirection = Enum.NormalId.Top
	blob.Rate = 0
	blob.Parent = holder
	blob:Emit(20)
	-- the burn: a sizzle on the player (it follows them), and damage until they're out
	local sound = Instance.new("Sound")
	sound.Name = "BurnSound"
	sound.SoundId = BURN_SOUND
	sound.Volume = 1.2
	sound.RollOffMaxDistance = 200
	sound.Parent = root
	sound:Play()
	task.delay(BURN_TIME + 0.6, function()
		sound:Stop()
		sound:Destroy()
	end)
	Debris:AddItem(holder, 2.5)
	local character = root.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		task.spawn(function()
			local hit = humanoid.MaxHealth / BURN_TICKS + 1
			for _ = 1, BURN_TICKS do
				if humanoid.Health <= 0 or not humanoid.Parent then
					break
				end
				humanoid:TakeDamage(hit)
				task.wait(BURN_TIME / BURN_TICKS)
			end
		end)
	end
	local fire = Instance.new("Fire")
	fire.Name = "LavaFire"
	fire.Size = 8
	fire.Heat = 15
	fire.Parent = root
end

-- ===== side towers, bridges, summit, weak floors, shields, lava fountains =====
local function woodPart(parent, name, size, cf, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- a plank bridge along X from x0 (main tower side) to x1 (side tower side), deck top at `top`
local function buildBridge(parent, name, x0, x1, top)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local dir = if x1 > x0 then 1 else -1
	local length = math.abs(x1 - x0)
	local count = math.max(2, math.floor(length / 4 + 0.5))
	local step = length / count
	local planks = {}
	for i = 1, count do
		local x = x0 + dir * (i - 0.5) * step
		local color = if i % 2 == 0 then WOOD_DECK else WOOD_DARK
		local size = Vector3.new(step - 0.15, 0.8, BRIDGE_W)
		local plank = woodPart(model, "BridgePlank", size, CFrame.new(x, top - 0.4, 0), color, Enum.Material.WoodPlanks)
		table.insert(planks, plank)
	end
	local mid = (x0 + x1) / 2
	for _, s in ipairs({ -1, 1 }) do
		local z = s * (BRIDGE_W / 2 - 0.2)
		for _, x in ipairs({ x0 + dir * 0.6, x1 - dir * 0.6 }) do
			woodPart(
				model,
				"BridgePost",
				Vector3.new(0.7, 4, 0.7),
				CFrame.new(x, top + 2, z),
				WOOD_DARK,
				Enum.Material.Wood
			)
		end
		for _, y in ipairs({ top + 3.4, top + 1.8 }) do
			local rope = Vector3.new(length - 1.2, 0.3, 0.3)
			woodPart(model, "BridgeRope", rope, CFrame.new(mid, y, z), ROPE, Enum.Material.Fabric, false)
		end
		local beam = Vector3.new(length, 0.6, 0.6)
		woodPart(model, "BridgeBeam", beam, CFrame.new(mid, top - 1.1, z * 0.8), WOOD_DARK, Enum.Material.Wood, false)
	end
	-- ramps over the deck rim at both ends (the bridge sits BRIDGE_LIFT above the decks)
	for _, e in ipairs({ { x = x0, out = -dir }, { x = x1, out = dir } }) do
		local ramp = Instance.new("WedgePart")
		ramp.Name = "BridgeRamp"
		ramp.Anchored = true
		ramp.Size = Vector3.new(BRIDGE_W, BRIDGE_LIFT, 3.5)
		local at = Vector3.new(e.x + e.out * 1.75, top - BRIDGE_LIFT / 2, 0)
		ramp.CFrame = CFrame.lookAt(at, at + Vector3.new(e.out, 0, 0))
		ramp.Color = WOOD_DECK
		ramp.Material = Enum.Material.WoodPlanks
		ramp.Parent = model
	end
	return planks
end

-- a small open timber tower at x = side * SIDE_X with a deck at every floor of the main tower (ground to
-- floor 5), switchback stairs all the way up, and bridges to the main tower at the ground, floor 3 and floor 5.
-- Built at its raised position.
local function buildSideTower(parent, side)
	local model = Instance.new("Model")
	model.Name = if side > 0 then "SideTowerEast" else "SideTowerWest"
	local cx = side * SIDE_X
	local half = SIDE_HALF
	local stone = Color3.fromRGB(92, 84, 76)
	local dark = Color3.fromRGB(64, 58, 52)
	local base = LAVA_START - 14
	local footTop = GROUND_Y - 1
	local column = Vector3.new(half * 2 - 2, footTop - base, half * 2 - 2)
	local root = woodPart(model, "Column", column, CFrame.new(cx, (base + footTop) / 2, 0), stone, Enum.Material.Slate)
	model.PrimaryPart = root
	local cap = Vector3.new(half * 2 + 2, 2, half * 2 + 2)
	woodPart(model, "Cap", cap, CFrame.new(cx, footTop - 1, 0), dark, Enum.Material.Slate)
	local postTop = FLOOR5_Y + 5
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local x, z = cx + sx * (half - 1), sz * (half - 1)
			local post = Vector3.new(2, postTop - footTop, 2)
			woodPart(model, "Post", post, CFrame.new(x, (postTop + footTop) / 2, z), WOOD_DARK, Enum.Material.Wood)
			local tip = Vector3.new(2.6, 1, 2.6)
			woodPart(model, "PostCap", tip, CFrame.new(x, postTop + 0.5, z), BRONZE_TRIM, Enum.Material.Metal)
		end
	end
	local floors = { GROUND_Y, 18.2, 38.2, FLOOR3_Y, FLOOR4_Y, FLOOR5_Y }
	local plank = Enum.Material.WoodPlanks
	for level, y in ipairs(floors) do
		local top = level == #floors
		-- the deck: everything but the stairwell strip (z 5..11) that the flight from below comes up through
		local main = if level == 1 then half * 2 else half + 5
		local mainZ = if level == 1 then 0 else (-half + 5) / 2
		woodPart(model, "SideDeck", Vector3.new(half * 2, 1, main), CFrame.new(cx, y - 0.5, mainZ), WOOD_DECK, plank)
		if level > 1 then
			woodPart(
				model,
				"SideDeck",
				Vector3.new(2, 1, half - 5),
				CFrame.new(cx - half + 1, y - 0.5, (half + 5) / 2),
				WOOD_DECK,
				plank
			)
		end
		for face = 0, 3 do
			local a = face * math.pi / 2
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local at = Vector3.new(cx, y - 1.4, 0) + out * (half - 0.5)
			woodPart(
				model,
				"SideRim",
				Vector3.new(half * 2, 1.2, 1),
				CFrame.lookAt(at, at + out),
				WOOD_DARK,
				Enum.Material.Wood,
				false
			)
		end
		if not top then
			-- flight 1 along z = -8 (rising towards +x), a landing across the +x end, flight 2 back along z = +8
			for i = 1, 10 do
				local x1 = cx - 8 + (i - 0.5) * 1.4
				woodPart(model, "Step", Vector3.new(1.4, 1, 5), CFrame.new(x1, y + i - 0.5, -8), WOOD_DARK, plank)
				local x2 = cx + 5 - (i - 0.5) * 1.4
				woodPart(model, "Step", Vector3.new(1.4, 1, 5), CFrame.new(x2, y + 10 + i - 0.5, 8), WOOD_DARK, plank)
			end
			woodPart(
				model,
				"Landing",
				Vector3.new(6, 1, half * 2),
				CFrame.new(cx + half - 3, y + 9.5, 0),
				WOOD_DECK,
				plank
			)
			for _, f in ipairs({
				{ z = -8, x0 = cx - 8, x1 = cx + 6, y0 = y, y1 = y + 10 },
				{ z = 8, x0 = cx + 5, x1 = cx - 9, y0 = y + 10, y1 = y + 20 },
			}) do
				for _, dz in ipairs({ -2.7, 2.7 }) do
					local from = Vector3.new(f.x0, f.y0 - 0.6, f.z + dz)
					local to = Vector3.new(f.x1, f.y1 - 0.6, f.z + dz)
					local size = Vector3.new(0.5, 1, (to - from).Magnitude)
					woodPart(
						model,
						"Stringer",
						size,
						CFrame.lookAt((from + to) / 2, to),
						WOOD_DARK,
						Enum.Material.Wood,
						false
					)
				end
			end
		else
			for k = 0, 7 do
				local a = k * math.pi / 4
				local sq = math.max(math.abs(math.cos(a)), math.abs(math.sin(a)))
				local at = Vector3.new(cx + math.cos(a) / sq * (half - 0.6), y + 1.5, math.sin(a) / sq * (half - 0.6))
				if k % 2 == 0 and math.abs(at.Z) < 1 then
					continue
				end
				woodPart(model, "Merlon", Vector3.new(2.4, 3, 2.4), CFrame.new(at), WOOD_DARK, Enum.Material.Wood)
			end
		end
	end
	-- a banner on the outer face
	local flagX = cx + side * (half + 0.2)
	local banner = Vector3.new(0.2, 12, 7)
	woodPart(
		model,
		"Banner",
		banner,
		CFrame.new(flagX, FLOOR5_Y - 8, 0),
		Color3.fromRGB(150, 28, 28),
		Enum.Material.Fabric,
		false
	)
	woodPart(
		model,
		"BannerTrim",
		Vector3.new(0.3, 0.8, 7.4),
		CFrame.new(flagX, FLOOR5_Y - 1.8, 0),
		BRONZE_TRIM,
		Enum.Material.Metal,
		false
	)
	local inner = cx - side * half
	buildBridge(model, "Bridge0", side * MAIN_HALF0, inner, GROUND_Y + BRIDGE_LIFT)
	buildBridge(model, "Bridge3", side * MAIN_HALF3, inner, FLOOR3_Y + BRIDGE_LIFT)
	local burnPlanks = buildBridge(model, "Bridge5", side * MAIN_HALF5, inner, FLOOR5_Y + BRIDGE_LIFT)
	model.Parent = parent
	return model, burnPlanks
end

-- the stone summit: a pillar up the middle of the top floors with a tiled platform on the top deck. The
-- wooden tower burns away around it; in the last seconds its tiles drop one by one until only the cap is left.
local function buildSummit(parent, tower)
	local model = Instance.new("Model")
	model.Name = "Summit"
	local stone = Color3.fromRGB(120, 112, 104)
	local dark = Color3.fromRGB(64, 58, 52)
	local pillar = Vector3.new(5, TOP_Y - FLOOR4_Y + 0.7, 5)
	local root =
		woodPart(model, "Pillar", pillar, CFrame.new(0, (TOP_Y + FLOOR4_Y - 0.7) / 2, 0), stone, Enum.Material.Slate)
	model.PrimaryPart = root
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local from = Vector3.new(sx * 2.5, TOP_Y - 15, sz * 2.5)
			local to = Vector3.new(sx * 12, TOP_Y - 1.2, sz * 12)
			local size = Vector3.new(1.6, 1.6, (to - from).Magnitude)
			woodPart(model, "Brace", size, CFrame.lookAt((from + to) / 2, to), dark, Enum.Material.Slate, false)
		end
	end
	local capTop = TOP_Y + SUMMIT_T
	woodPart(
		model,
		"Cap",
		Vector3.new(8, SUMMIT_T + 1, 8),
		CFrame.new(0, capTop - (SUMMIT_T + 1) / 2, 0),
		stone,
		Enum.Material.Slate
	)
	woodPart(
		model,
		"CapMark",
		Vector3.new(4, 0.1, 4),
		CFrame.new(0, capTop + 0.05, 0),
		BRONZE_TRIM,
		Enum.Material.Metal,
		false
	)
	local decks = {}
	for _, d in ipairs(tower:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "TopDeck" then
			table.insert(decks, d)
		end
	end
	local tiles = {}
	local span = 16
	for x = -span + 2, span - 2, 4 do
		for z = -span + 2, span - 2, 4 do
			if math.max(math.abs(x), math.abs(z)) > 4 then
				local over = false
				for _, d in ipairs(decks) do
					local l = d.CFrame:PointToObjectSpace(Vector3.new(x, d.Position.Y, z))
					if math.abs(l.X) <= d.Size.X / 2 + 0.3 and math.abs(l.Z) <= d.Size.Z / 2 + 0.3 then
						over = true
						break
					end
				end
				if over then
					local color = if ((x + z) / 4) % 2 == 0 then stone else dark
					local size = Vector3.new(3.9, SUMMIT_T, 3.9)
					local tile = woodPart(
						model,
						"SummitTile",
						size,
						CFrame.new(x, TOP_Y + SUMMIT_T / 2, z),
						color,
						Enum.Material.Slate
					)
					table.insert(tiles, tile)
				end
			end
		end
	end
	model.Parent = parent
	return model, tiles
end

-- lava fountains around the pit while the floor opens
local function lavaFountains(parent, seconds)
	local holders = {}
	for i = 1, 8 do
		local a = (i - 0.5) / 8 * 2 * math.pi
		local at = CFrame.new(math.cos(a) * 92, LAVA_START + 1, math.sin(a) * 92)
		local holder =
			woodPart(parent, "LavaFountain", Vector3.new(4, 1, 4), at, Color3.new(1, 1, 1), Enum.Material.Neon, false)
		holder.Transparency = 1
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 70, 10))
		e.LightEmission = 0.9
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(1, 1.5) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.8) })
		e.Lifetime = NumberRange.new(1.4, 2.2)
		e.Speed = NumberRange.new(70, 105)
		e.Acceleration = Vector3.new(0, -95, 0)
		e.SpreadAngle = Vector2.new(9, 9)
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0
		e.Parent = holder
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 130, 40)
		light.Range = 50
		light.Brightness = 0
		light.Parent = holder
		table.insert(holders, { emitter = e, light = light })
	end
	task.spawn(function()
		local t0 = os.clock()
		local turn = 0
		while os.clock() - t0 < seconds do
			turn += 1
			for i, h in ipairs(holders) do
				if (i + turn) % 3 == 0 then
					h.emitter:Emit(26)
					h.light.Brightness = 5
				else
					h.light.Brightness = math.max(0, h.light.Brightness - 2)
				end
			end
			task.wait(0.45)
		end
		for _, h in ipairs(holders) do
			h.light.Brightness = 0
			Debris:AddItem(h.emitter.Parent, 3)
		end
	end)
end

-- a free spot on one of the main tower's floors (random, away from the edges and from openings)
local function floorSpot(tower, minY)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { tower }
	local open = {}
	for _, f in ipairs(MAIN_FLOORS) do
		if f.y > minY then
			table.insert(open, f)
		end
	end
	if #open == 0 then
		return nil
	end
	for _ = 1, 12 do
		local f = open[math.random(1, #open)]
		local x = (math.random() * 2 - 1) * (f.half - 5)
		local z = (math.random() * 2 - 1) * (f.half - 5)
		local hit = workspace:Raycast(Vector3.new(x, f.y + 7, z), Vector3.new(0, -9, 0), params)
		local onFloor = hit and hit.Instance.Parent and hit.Instance.Parent.Name == "Floors"
		if hit and onFloor and math.abs(hit.Position.Y - f.y) < 0.7 then
			return Vector3.new(x, f.y, z), f
		end
	end
	return nil
end

function LavaRising.Run(ctx)
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	for _, n in ipairs({ "SiegeTower", "LavaBarrier", "RisingLava", "LavaExtras" }) do
		local old = arenas:FindFirstChild(n)
		if old then
			old:Destroy()
		end
	end
	local assets = game:GetService("ServerStorage"):WaitForChild("MiniGameAssets")
	local tower = assets.SiegeTower:Clone()
	addPedestal(tower) -- built at the raised position, then lowered with the tower
	trimLadders(tower) -- ladders only up to the 3rd floor
	local extras = Instance.new("Folder")
	extras.Name = "LavaExtras"
	extras.Parent = arenas
	-- everything that rises and sinks with the tower: the summit and the two side towers with their bridges
	local riders = {}
	local summit, summitTiles = buildSummit(extras, tower)
	table.insert(riders, summit)
	local burnBridges = {}
	for _, side in ipairs({ -1, 1 }) do
		local sideTower, planks = buildSideTower(extras, side)
		table.insert(riders, sideTower)
		table.insert(burnBridges, planks)
	end
	local towerUp = tower:GetPivot()
	local towerDown = towerUp - Vector3.new(0, TOWER_DROP, 0)
	tower:PivotTo(towerDown)
	tower.Parent = arenas
	local riderUp = {}
	for i, m in ipairs(riders) do
		riderUp[i] = m:GetPivot()
		m:PivotTo(riderUp[i] - Vector3.new(0, TOWER_DROP, 0))
	end
	local glass = assets.LavaBarrier:Clone()
	local glassUp = glass:GetPivot()
	local glassDown = glassUp - Vector3.new(0, GLASS_DROP, 0)
	glass:PivotTo(glassDown)
	glass.Parent = arenas
	local lava, setLevel = makeLava(arenas)
	local lavaY = LAVA_START

	-- the reveal (players watch from the Emperor's Box): floor splits, glass and tower rise
	setPitOpen(true)
	task.spawn(moveDoors, true, 4, DOOR_FULL)
	lavaFountains(extras, TOWER_RISE_DELAY + TOWER_RISE_TIME + 2)
	task.spawn(animatePivot, glass, glassDown, glassUp, 6)
	local towerUpDone = false
	task.spawn(function()
		task.wait(TOWER_RISE_DELAY)
		for i, m in ipairs(riders) do
			task.spawn(animatePivot, m, m:GetPivot(), riderUp[i], TOWER_RISE_TIME)
		end
		animatePivot(tower, towerDown, towerUp, TOWER_RISE_TIME)
		towerUpDone = true
	end)
	local riseEnd = os.clock() + TOWER_RISE_DELAY + TOWER_RISE_TIME + 3
	while not towerUpDone and os.clock() < riseEnd do
		ctx.SetStatus("The siege tower rises from the pit... " .. math.max(1, math.ceil(riseEnd - 3 - os.clock())))
		task.wait(0.25)
	end
	tower:PivotTo(towerUp)
	for i, m in ipairs(riders) do
		m:PivotTo(riderUp[i])
	end

	-- the tower is all the way up: everyone starts on its bottom deck
	local spots, deckTop = deckSpots(tower, #ctx.Players)
	for i, player in ipairs(ctx.Players) do
		local pos = spots[i]
		if not pos then
			-- not enough free spots found: stand near the middle of the deck
			pos = Vector3.new((math.random() - 0.5) * 20, (deckTop or -1.8) + 3, (math.random() - 0.5) * 20)
		end
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
	end
	local focus = game:GetService("ReplicatedStorage"):FindFirstChild("CameraFocus")
	if focus then
		task.delay(0.3, function()
			for _, player in ipairs(ctx.Players) do
				if typeof(player) == "Instance" then -- test bots have no client
					focus:FireClient(player, Vector3.new(0, 40, 0))
				end
			end
		end)
	end

	-- test bots race for the top: head for the nearest climbing ladder (TrussPart) and climb it
	local ladders = {}
	for _, d in ipairs(tower:GetDescendants()) do
		if d:IsA("TrussPart") then
			table.insert(ladders, d)
		end
	end
	local topDeckY = (deckTop or -1.8) + 120 -- the top deck is 120 studs above the bottom deck
	-- a free spot on the top deck for the bots' route (found with a few raycasts around the middle)
	local towerDeck = tower.PrimaryPart
	local cx = if towerDeck then towerDeck.Position.X else 0
	local cz = if towerDeck then towerDeck.Position.Z else 0
	local topGoal = Vector3.new(cx + 8, topDeckY, cz + 8)
	do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { tower }
		for _, o in ipairs({ { 8, 8 }, { -8, 8 }, { 8, -8 }, { -8, -8 }, { 11, 0 }, { -11, 0 }, { 0, 11 }, { 0, -11 } }) do
			local hit =
				workspace:Raycast(Vector3.new(cx + o[1], topDeckY + 25, cz + o[2]), Vector3.new(0, -40, 0), params)
			if hit and math.abs(hit.Position.Y - topDeckY) < 3 then
				topGoal = hit.Position
				break
			end
		end
	end
	-- bots find a route to the top deck (stairs, outside ramp, ladders) with pathfinding; when no route is
	-- found they fall back to running at the nearest ladder on their floor
	TestBots.setGoal(function(_bot, pos)
		if pos.Y > topDeckY - 2 then
			return nil -- made it to the top deck: just stay up there
		end
		-- the nearest ladder that starts at or below this floor and goes higher
		local best, bestDist = nil, math.huge
		for _, l in ipairs(ladders) do
			local bottom, top = l.Position.Y - l.Size.Y / 2, l.Position.Y + l.Size.Y / 2
			if l.Parent and l.Anchored and top > pos.Y + 1 and bottom < pos.Y + 4 then
				local d = Vector2.new(l.Position.X - pos.X, l.Position.Z - pos.Z).Magnitude
				if d < bestDist then
					best, bestDist = l, d
				end
			end
		end
		-- no ladder from here (3rd floor and up): head for the middle of the floor
		return if best then Vector3.new(best.Position.X, pos.Y, best.Position.Z) else Vector3.new(cx, pos.Y, cz)
	end, { pathTo = topGoal })

	-- lightning bolts: E / the on-screen button calls one down on the nearest player in front of you
	local old = ReplicatedStorage:FindFirstChild("LavaBolt")
	if old then
		old:Destroy()
	end
	local boltRemote = Instance.new("RemoteEvent")
	boltRemote.Name = "LavaBolt"
	boltRemote.Parent = ReplicatedStorage
	local shieldOf: { [any]: BasePart } = {} -- a held shield blocks one bolt
	local nextBolt: { [any]: number } = {}
	local boltBurning: { [any]: boolean } = {} -- filled in below (players already in the lava can't strike)
	local boltGate = Remotes.gate("LavaBolt")
	boltRemote.OnServerEvent:Connect(function(player, ...)
		local valid, _, aimPoint, charge = boltGate:check(player, ...)
		if not valid then
			return
		end
		if not ctx.IsAlive(player) or boltBurning[player] then
			return
		end
		local now = os.clock()
		if (nextBolt[player] or 0) > now then
			return
		end
		local root = ctx.GetRoot(player)
		if not root then
			return
		end
		charge = if type(charge) == "number" then math.clamp(charge, 0, 1) else 0
		local cooldown = BOLT_COOLDOWN + CHARGE_COOLDOWN * charge
		nextBolt[player] = now + cooldown
		player:SetAttribute("LavaBoltReadyAt", workspace:GetServerTimeNow() + cooldown)
		-- the bolt flies from the hand towards the clicked point, up to BOLT_RANGE
		local hand = handPosition(player.Character, root)
		local toAim = aimPoint - hand
		local dir = if toAim.Magnitude > 0.1 then toAim.Unit else root.CFrame.LookVector
		local reach = math.min(BOLT_RANGE + CHARGE_RANGE * charge, math.max(toAim.Magnitude, 8))
		local width = BOLT_WIDTH + CHARGE_WIDTH * charge
		local aim = Vector3.new(dir.X, 0, dir.Z)
		aim = if aim.Magnitude > 0.05 then aim.Unit else root.CFrame.LookVector
		-- the first living player (or test bot) close to that path gets hit
		local target, targetRoot, best = nil, nil, math.huge
		for _, other in ipairs(ctx.GetAlive()) do
			if other ~= player and not boltBurning[other] then
				local r = ctx.GetRoot(other)
				if r then
					local along = (r.Position - hand):Dot(dir)
					if along > 0 and along <= reach + width then
						local off = ((hand + dir * along) - r.Position).Magnitude
						if off <= width and along < best then
							target, targetRoot, best = other, r, along
						end
					end
				end
			end
		end
		if not target or not targetRoot then
			drawBolt(hand, hand + dir * reach) -- a miss still shoots to where you clicked
			return
		end
		drawBolt(hand, targetRoot.Position)
		if charge > 0.5 then
			drawBolt(hand, targetRoot.Position)
		end
		local shield = shieldOf[target]
		if shield then
			shieldOf[target] = nil
			local spark = Instance.new("Explosion")
			spark.BlastPressure = 0
			spark.BlastRadius = 3
			spark.DestroyJointRadiusPercent = 0
			spark.Position = shield.Position
			spark.Parent = workspace
			shield:Destroy()
			return
		end
		local away = Vector3.new(targetRoot.Position.X - root.Position.X, 0, targetRoot.Position.Z - root.Position.Z)
		away = if away.Magnitude > 0.1 then away.Unit else aim
		local push = (away * BOLT_PUSH + Vector3.new(0, BOLT_LIFT, 0)) * (1 + CHARGE_PUSH * charge)
		if TestBots.isBot(target) then
			TestBots.push(target, push)
		else
			boltRemote:FireClient(target, "Push", push)
		end
	end)
	for _, player in ipairs(ctx.Players) do
		player:SetAttribute("LavaBoltReadyAt", 0)
	end

	-- then the floor slides all the way open around the tower
	for i = 3, 1, -1 do
		ctx.SetStatus("The lava is coming... climb! " .. i)
		task.wait(1)
	end

	local burning = boltBurning
	local burnedAt = {} -- when each player hit the lava (for "last to fall" if nobody is left)
	local roundOver = false
	local burner = makeBurner(tower)
	local fireStarted, collapsed = false, false
	local fireAt = PHASE1 + PHASE_FAST
	-- weak spots: a patch of deck glows, then breaks; anyone who steps on the hole drops to the floor below
	local weak = {}
	local nextWeak = PHASE1
	local dropped: { [any]: number } = {}
	local function addWeak(lt)
		local pos = floorSpot(tower, lavaY + 8)
		if not pos or #weak >= WEAK_MAX then
			return
		end
		local size = Vector3.new(WEAK_SIZE, 0.3, WEAK_SIZE)
		local cf = CFrame.new(pos.X, pos.Y + 0.16, pos.Z)
		local patch = woodPart(extras, "WeakSpot", size, cf, Color3.fromRGB(255, 120, 30), Enum.Material.Neon, false)
		patch.Transparency = 0.45
		patch.CanQuery = false
		table.insert(weak, { part = patch, pos = pos, breakAt = lt + WEAK_WARN, broken = false })
	end
	local function stepWeak(lt)
		for i = #weak, 1, -1 do
			local w = weak[i]
			local gone = w.pos.Y < lavaY or (collapsed and w.pos.Y >= FIRE_MIN_Y)
			if gone or not w.part.Parent then
				w.part:Destroy()
				table.remove(weak, i)
			elseif not w.broken then
				w.part.Transparency = 0.25 + 0.3 * math.abs(math.sin(lt * 9))
				if lt >= w.breakAt then
					w.broken = true
					w.part.Material = Enum.Material.SmoothPlastic
					w.part.Color = Color3.new(0, 0, 0)
					w.part.Transparency = 0
					for _ = 1, 4 do
						local off = Vector3.new(math.random(-2, 2), -1.6, math.random(-2, 2))
						local plank = woodPart(
							extras,
							"BrokenPlank",
							Vector3.new(1.2, 0.5, 4),
							CFrame.new(w.pos + off),
							WOOD_DECK,
							Enum.Material.WoodPlanks,
							false
						)
						plank.Anchored = false
						plank.AssemblyAngularVelocity = Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))
						Debris:AddItem(plank, 3)
					end
				end
			end
		end
		local now = os.clock()
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and now - (dropped[player] or 0) > 1 then
				for _, w in ipairs(weak) do
					local d = root.Position - w.pos
					local inside = math.abs(d.X) < WEAK_SIZE / 2 and math.abs(d.Z) < WEAK_SIZE / 2
					if w.broken and inside and d.Y > 1 and d.Y < 5 then
						dropped[player] = now
						ctx.Teleport(player, root.CFrame - Vector3.new(0, 7.5, 0))
						break
					end
				end
			end
		end
	end

	-- shield pickups: walk into one to carry it; it blocks one lightning bolt
	local pickups = {}
	local nextShield = 0
	local function addShield()
		local pos = floorSpot(tower, lavaY + 12)
		if not pos then
			return
		end
		local cf = CFrame.new(pos.X, pos.Y + 2.6, pos.Z)
		local disc =
			woodPart(extras, "ShieldPickup", Vector3.new(0.5, 3.4, 3.4), cf, BRONZE_TRIM, Enum.Material.Metal, false)
		disc.Shape = Enum.PartType.Cylinder
		disc.CanQuery = false
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 210, 120)
		light.Range = 12
		light.Parent = disc
		table.insert(pickups, { part = disc, pos = pos })
	end
	local function giveShield(player, root)
		local character = root.Parent
		local arm = character and (character:FindFirstChild("LeftLowerArm") or character:FindFirstChild("Left Arm"))
		local onto = if arm and arm:IsA("BasePart") then arm else root
		local disc = Instance.new("Part")
		disc.Name = "LavaShield"
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(0.4, 3, 3)
		disc.Color = BRONZE_TRIM
		disc.Material = Enum.Material.Metal
		disc.CanCollide = false
		disc.CanQuery = false
		disc.Massless = true
		disc.CFrame = onto.CFrame * CFrame.new(if onto == root then -1.9 else -0.7, 0, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = onto
		weld.Part1 = disc
		weld.Parent = disc
		disc.Parent = character
		shieldOf[player] = disc
	end
	local function stepShields(lt)
		for i = #pickups, 1, -1 do
			local s = pickups[i]
			if s.pos.Y < lavaY + 1 or (collapsed and s.pos.Y >= FIRE_MIN_Y) then
				s.part:Destroy()
				table.remove(pickups, i)
			else
				s.part.CFrame = CFrame.new(s.pos.X, s.pos.Y + 2.6 + math.sin(lt * 2) * 0.3, s.pos.Z)
					* CFrame.Angles(0, lt * 2, 0)
				for _, player in ipairs(ctx.GetAlive()) do
					local root = ctx.GetRoot(player)
					if root and not shieldOf[player] and (root.Position - s.part.Position).Magnitude < 4.5 then
						giveShield(player, root)
						s.part:Destroy()
						table.remove(pickups, i)
						nextShield = lt + SHIELD_EVERY
						break
					end
				end
			end
		end
		if #pickups < SHIELDS and lt >= nextShield then
			nextShield = lt + 1
			addShield()
		end
	end

	-- the floor-5 bridges burn through, plank by plank from the main tower outwards
	local bridgeLit, bridgeNext, bridgeIndex = false, 0, 0
	local function stepBridges(lt)
		if lt < fireAt + BRIDGE_BURN_AFTER - 6 then
			return
		end
		if not bridgeLit then
			bridgeLit = true
			for _, planks in ipairs(burnBridges) do
				for i, plank in ipairs(planks) do
					if i % 2 == 1 then
						local fire = Instance.new("Fire")
						fire.Size = 6
						fire.Heat = 8
						fire.Parent = plank
					end
					plank.Color = CHAR
				end
			end
		end
		if lt >= fireAt + BRIDGE_BURN_AFTER and lt >= bridgeNext then
			bridgeNext = lt + 0.45
			bridgeIndex += 1
			for _, planks in ipairs(burnBridges) do
				local plank = planks[bridgeIndex]
				if plank and plank.Parent then
					plank.Anchored = false
					plank.CanCollide = false
					Debris:AddItem(plank, 3)
				end
			end
		end
	end

	-- the summit tiles drop in the last seconds, outside first, until only the cap is left
	local tileOrder = {}
	for _, tile in ipairs(summitTiles) do
		tileOrder[tile] = math.max(math.abs(tile.Position.X), math.abs(tile.Position.Z)) + math.random() * 3
	end
	table.sort(summitTiles, function(a, b)
		return tileOrder[a] > tileOrder[b]
	end)
	local summitIndex = 0
	local function stepSummit(t, total)
		local from = total - SUMMIT_BREAK
		if t < from or #summitTiles == 0 then
			return
		end
		local due = math.floor((t - from) / (SUMMIT_BREAK - 2) * #summitTiles)
		while summitIndex < math.min(due, #summitTiles) do
			summitIndex += 1
			local tile = summitTiles[summitIndex]
			if tile.Parent then
				tile.Color = Color3.fromRGB(255, 120, 30)
				tile.Material = Enum.Material.Neon
				task.delay(0.8, function()
					if tile.Parent then
						tile.Anchored = false
						tile.CanCollide = false
						Debris:AddItem(tile, 3)
					end
				end)
			end
		end
	end

	local ok, err = pcall(function()
		local t0 = os.clock()
		local total = PHASE1 + PHASE_FAST + PHASE_SLOW + HOLD
		local nextStatus = 0
		local nextBurn = 0
		-- Studio test switch: ServerStorage attribute LavaPaused = true freezes the lava and the fire
		-- (the round timer keeps running). Ignored in live servers.
		local isStudio = game:GetService("RunService"):IsStudio()
		local ServerStorage = game:GetService("ServerStorage")
		local lavaClock, lastTick, paused = 0, os.clock(), false
		while ctx.ShouldContinue() do
			local now = os.clock()
			local t = now - t0
			if t > total then
				break
			end
			paused = isStudio and ServerStorage:GetAttribute("LavaPaused") == true
			if not paused then
				lavaClock += now - lastTick
			end
			lastTick = now
			local lt = lavaClock -- lava/fire time (stops while paused)
			if lt < PHASE1 then
				lavaY = LAVA_START + (LAVA_FLOOR - LAVA_START) * (lt / PHASE1)
			elseif lt < PHASE1 + PHASE_FAST then
				lavaY = LAVA_FLOOR + (LAVA_SLOW_AT - LAVA_FLOOR) * ((lt - PHASE1) / PHASE_FAST)
			elseif lt < PHASE1 + PHASE_FAST + PHASE_SLOW then
				lavaY = LAVA_SLOW_AT + (LAVA_MAX - LAVA_SLOW_AT) * ((lt - PHASE1 - PHASE_FAST) / PHASE_SLOW)
			else
				lavaY = LAVA_MAX
			end
			setLevel(lavaY)
			-- the top of the tower burns once the lava reaches the 3rd floor, then collapses
			if not fireStarted and lt >= fireAt then
				fireStarted = true
				burner.start(lt)
			end
			if fireStarted and not paused and lt >= nextBurn then
				nextBurn = lt + 0.5
				burner.step(lt)
			end
			if not collapsed and lt >= fireAt + COLLAPSE_AFTER then
				collapsed = true
				burner.collapse()
			end
			if not paused then
				if lt >= nextWeak then
					nextWeak = lt + WEAK_EVERY
					addWeak(lt)
				end
				stepWeak(lt)
				stepShields(lt)
				stepBridges(lt)
				stepSummit(t, total)
			end
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if not root then
					ctx.Eliminate(player)
				elseif not burning[player] and root.Position.Y < lavaY + 2.5 then
					burning[player] = true
					burnedAt[player] = t
					lavaSplash(root, lavaY)
					task.delay(BURN_TIME, function()
						local f = root:FindFirstChild("LavaFire")
						if f then
							f:Destroy()
						end
						if not roundOver and ctx.IsAlive(player) then
							ctx.Eliminate(player)
						end
					end)
				end
			end
			if t >= nextStatus then
				nextStatus = t + 0.5
				local left = 0
				for _, p in ipairs(ctx.GetAlive()) do
					if not burning[p] then
						left += 1
					end
				end
				local msg = if paused
					then "Lava paused (test)"
					elseif lt < PHASE1 then "Climb the tower! Lava filling the pit"
					elseif not fireStarted then "Lava rising fast!"
					elseif not collapsed then "The top of the tower is on fire!"
					elseif t < total - SUMMIT_BREAK then "The tower is collapsing! Get to the stone summit!"
					else "The summit is breaking apart! Last one standing wins!"
				ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(total - t))))
			end
			task.wait(0.1)
		end
	end)
	if not ok then
		warn("Lava Rising error: " .. tostring(err))
	end
	roundOver = true
	for _, disc in pairs(shieldOf) do
		disc:Destroy()
	end
	boltRemote:Destroy()
	for _, player in ipairs(ctx.Players) do
		player:SetAttribute("LavaBoltReadyAt", nil)
	end
	local winners = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not burning[p] then
			table.insert(winners, p)
		end
	end
	if #winners == 0 then
		-- the collapse took everyone: whoever fell last (within a second) wins
		local last = -math.huge
		for _, at in pairs(burnedAt) do
			last = math.max(last, at)
		end
		for p, at in pairs(burnedAt) do
			if at >= last - 1 and p.Parent then
				table.insert(winners, p)
			end
		end
	end

	-- reset after everyone has been moved out: drain, lower, close
	task.delay(0.5, function()
		local fromY = lavaY
		local steps = 5 * 30
		for i = 1, steps do
			local t = i / steps
			setLevel(fromY + (LAVA_START - fromY) * (t * t * (3 - 2 * t)))
			task.wait(1 / 30)
		end
		local done = 0
		for _, m in ipairs(riders) do
			if m.Parent then
				task.spawn(animatePivot, m, m:GetPivot(), m:GetPivot() - Vector3.new(0, TOWER_DROP, 0), 6)
			end
		end
		task.spawn(function()
			animatePivot(tower, tower:GetPivot(), towerDown, 6)
			done += 1
		end)
		task.spawn(function()
			animatePivot(glass, glass:GetPivot(), glassDown, 5)
			done += 1
		end)
		while done < 2 do
			task.wait(0.1)
		end
		moveDoors(false, 3.5, DOOR_FULL)
		setPitOpen(false)
		tower:Destroy()
		glass:Destroy()
		lava:Destroy()
		extras:Destroy()
	end)
	return winners
end

return LavaRising
