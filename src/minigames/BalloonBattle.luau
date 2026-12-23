--!strict
-- BalloonBattle (ModuleScript in ServerStorage > MiniGames)
-- Every player rides their own hot-air balloon with a cannon on the basket rim. The arena floods (a water
-- surface built by this script rises over the sand). Fly with the move keys, Space to rise, Q / Shift to sink.
-- Aim with the mouse and click to fire (phone: Fire button, aims at the screen centre). Each balloon is built
-- brick by brick; a shell blows off every brick near where it bursts, and the balloon goes down when most of
-- its envelope (60%) is gone, when a whole side of it is gone, or when fewer than four ropes are left. The
-- basket hangs from the envelope by eight real ropes: it swings, and tilts as ropes are cut. A damaged balloon also climbs worse (model attribute Damage, used by the
-- client). Anyone whose basket goes below the waterline is out (blown apart, or just flown too low). Last balloon flying wins; at the time limit everyone still up wins.
-- Meant for 3+ players (MinPlayers); for now it stays in the rotation at any player count.
-- Physics: each balloon is two assemblies owned by its player's client: the envelope (bricks welded to an
-- invisible core, the model's PrimaryPart) and the basket (bricks welded to its floor), joined by ropes. The
-- client sets the BalloonLift LinearVelocity and BalloonFacing AlignOrientation on the core and applies the
-- Jolt attribute to the basket (BalloonBattleClient). The server places
-- the balloons, seats the players, fires the cannonballs and decides hits, pops and who is out.
-- Remote: ReplicatedStorage.BalloonBattle   ("Fire", aimPoint: Vector3)
-- Player attributes: BalloonHealth (percent of the envelope left before it goes down). ObjectValue "BalloonBattle" under the player points at the balloon.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")

local BalloonBattle = {}
BalloonBattle.Name = "Balloon Battle"
BalloonBattle.Description =
	"Hot-air balloons with cannons over a flooded arena! Blow the others apart brick by brick and stay above the water!"
BalloonBattle.MinPlayers = 3 -- not enforced yet (the game stays in the rotation at any player count)

local REMOTE_NAME = "BalloonBattle"

-- timing
local COUNTDOWN = 3
local WATER_RISE = 10 -- seconds for the water to reach its full height
local ROUND_TIME = 180
local FIRE_COOLDOWN = 1.5

-- balloons
local ENV_R = 9.5 -- the envelope's widest radius
local ENV_H = 23 -- throat to crown
local BLAST_R = 7 -- a shell blows off every brick this close to where it bursts
local POP_AT = 0.4 -- the balloon goes down when this share of its envelope is left (60% blown away)
local BRICK_LIFE = 4 -- seconds a loose brick lasts
local SECTORS = 8 -- the envelope in eighths by direction; one rope to each; two next to each other make a side
local MIN_ROPES = 4 -- with fewer ropes than this the basket tears loose
local ROPE_CUT_R = 3 -- a shell bursting this close to a rope cuts it
local AIM_YAW = math.rad(45) -- how far the cannon swivels to each side of the basket's front
local AIM_UP = math.rad(50)
local AIM_DOWN = math.rad(45)
local START_HEIGHT = 45 -- basket floor above the sand at the start
local START_R = 120 -- balloons start in a ring this far from the centre
local MAX_HEIGHT = 140 -- the client keeps balloons below this (above the sand)
local MAX_R = 200 -- and inside this radius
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

-- sector: which eighth of the envelope (by compass direction) a brick is in; hold: one of the bricks a rope is
-- tied to (the low rings)
type Brick = { part: BasePart, weld: WeldConstraint, envelope: boolean, sector: number?, hold: boolean }
type Rope = { rope: RopeConstraint, sector: number, top: Attachment, bottom: Attachment }
type Balloon = {
	owner: Player,
	model: Model,
	root: BasePart, -- basket floor
	seat: Seat,
	core: BasePart, -- invisible, in the middle of the envelope: the envelope's bricks are welded to it and the lift acts on it
	ropes: { Rope }, -- the basket hangs from the envelope by these
	sectorLeft: { number }, -- envelope bricks left in each of the 8 sectors
	holdLeft: { number }, -- bricks left that each sector's rope is tied to
	aim: Weld, -- root to the cannon's swivel; C0 = aimBase turned by the aim angles
	aimBase: CFrame,
	muzzleOffset: Vector3, -- the muzzle in the swivel's space
	lift: LinearVelocity,
	color: Color3,
	bricks: { Brick }, -- every piece a shell can blow off: envelope bricks, basket bricks, ropes
	total: number, -- envelope bricks at the start
	left: number, -- envelope bricks still on
	popped: boolean,
	poppedAt: number,
}

-- the envelope's outline from the throat (bottom) to the crown: height and radius as shares of ENV_H and ENV_R
local PROFILE = {
	{ 0.00, 0.20 },
	{ 0.09, 0.36 },
	{ 0.19, 0.54 },
	{ 0.30, 0.72 },
	{ 0.42, 0.88 },
	{ 0.54, 0.98 },
	{ 0.66, 1.00 },
	{ 0.77, 0.93 },
	{ 0.87, 0.76 },
	{ 0.95, 0.50 },
	{ 1.00, 0.18 },
}

local function shade(color: Color3, k: number): Color3
	return Color3.new(math.clamp(color.R * k, 0, 1), math.clamp(color.G * k, 0, 1), math.clamp(color.B * k, 0, 1))
end

-- Builds a balloon with its basket floor centred at `at`, facing `look`. The envelope and the basket walls are
-- laid brick by brick; every brick is welded to the basket floor by its own weld, so a shell can knock it off.
local function buildBalloon(parent: Instance, owner: Player, at: Vector3, look: Vector3, color: Color3): Balloon
	local model = Instance.new("Model")
	model.Name = "Balloon_" .. owner.Name
	model:SetAttribute("BalloonOwner", owner.UserId)
	model:SetAttribute("Damage", 0)
	local base = CFrame.lookAt(at, at + look)
	local function at3(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	-- the bricks: whether each is part of the envelope, its sector and whether a rope is tied to it
	local info: { [BasePart]: { envelope: boolean, sector: number?, hold: boolean } } = {}
	local function brick(
		name: string,
		size: Vector3,
		cf: CFrame,
		col: Color3,
		mat: Enum.Material,
		envelope: boolean,
		sector: number?,
		hold: boolean?
	): Part
		local p = part(model, name, size, cf, col, mat)
		info[p] = { envelope = envelope, sector = sector, hold = hold == true }
		return p
	end

	-- basket: a plank floor and four walls of wicker bricks in a running bond, a wooden rim, sandbags
	local root = part(model, "Basket", Vector3.new(6, 0.6, 6), at3(0, 0, 0), WICKER, Enum.Material.WoodPlanks)
	root.CanCollide = true
	for side = 0, 3 do
		local wall = base * CFrame.Angles(0, side * math.pi / 2, 0)
		for row = 0, 2 do
			local shift = if row % 2 == 0 then 0 else 0.75
			for i = 0, 3 do
				local x = -2.25 + i * 1.5 + shift
				local w = 1.5
				if x + w / 2 > 3 then
					w -= (x + w / 2 - 3) * 2
				end
				if w > 0.3 then
					brick(
						"BasketBrick",
						Vector3.new(w - 0.06, 1.08, 0.5),
						wall * CFrame.new(x, 0.85 + row * 1.14, -2.75),
						shade(WICKER, 0.9 + ((row + i + side) % 3) * 0.08),
						Enum.Material.Fabric,
						false
					)
				end
			end
		end
		brick(
			"Sandbag",
			Vector3.new(1.3, 1.5, 0.9),
			wall * CFrame.new(1.4, 1.5, -3.45),
			Color3.fromRGB(200, 185, 150),
			Enum.Material.Fabric,
			false
		)
	end
	-- an open rim of four rails, and a gunner's bench behind the cannon high enough to see over the rim
	local wood = Color3.fromRGB(110, 75, 40)
	for side = 0, 3 do
		local wall = base * CFrame.Angles(0, side * math.pi / 2, 0)
		part(model, "Rim", Vector3.new(6.5, 0.4, 0.7), wall * CFrame.new(0, 3.95, -2.9), wood, Enum.Material.Wood)
	end
	part(model, "GunnerBench", Vector3.new(3.2, 0.35, 1.7), at3(0, 1.75, 0.5), wood, Enum.Material.WoodPlanks)
	for _, x in ipairs({ -1.35, 1.35 }) do
		part(model, "BenchLeg", Vector3.new(0.35, 1.3, 1.5), at3(x, 0.95, 0.5), wood, Enum.Material.Wood)
	end
	local seat = Instance.new("Seat")
	seat.Name = "BalloonSeat"
	seat.Size = Vector3.new(2, 0.4, 1.6)
	seat.CFrame = at3(0, 2.1, 0.5)
	seat.Transparency = 1
	seat.Anchored = true
	seat.CanCollide = false
	seat.Parent = model

	-- the envelope: rings of bricks following PROFILE, each ring half a brick round from the one below.
	-- Team colour with cream stripes and a gold band at the widest ring.
	local envBase = 8.5 -- the throat above the basket floor
	local cream = Color3.fromRGB(240, 228, 200)
	local gold = Color3.fromRGB(215, 170, 60)
	for i = 1, #PROFILE - 1 do
		local y0, r0 = PROFILE[i][1] * ENV_H, PROFILE[i][2] * ENV_R
		local y1, r1 = PROFILE[i + 1][1] * ENV_H, PROFILE[i + 1][2] * ENV_R
		local r, y = (r0 + r1) / 2, (y0 + y1) / 2
		local slant = math.sqrt((y1 - y0) ^ 2 + (r1 - r0) ^ 2)
		local count = math.max(6, math.floor(2 * math.pi * r / 3.8 + 0.5))
		local band = if i == 6 then gold elseif i % 2 == 0 then cream else color
		for k = 0, count - 1 do
			local a = (k + (i % 2) * 0.5) / count * 2 * math.pi
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local pos = out * r + Vector3.new(0, envBase + y, 0)
			local up = (out * (r1 - r0) + Vector3.new(0, y1 - y0, 0)).Unit -- along the surface, toward the crown
			local normal = (out * (y1 - y0) - Vector3.new(0, r1 - r0, 0)).Unit
			local cf = base * CFrame.lookAt(pos, pos + normal, up)
			local width = 2 * math.pi * math.max(r0, r1) / count
			brick(
				"EnvelopeBrick",
				Vector3.new(width + 0.1, slant + 0.1, 1.1),
				cf,
				shade(band, 0.93 + ((k * 7 + i * 3) % 5) * 0.035),
				Enum.Material.SmoothPlastic,
				true,
				math.floor(a / (2 * math.pi) * SECTORS) % SECTORS + 1,
				i >= 2 and i <= 4
			)
		end
	end
	brick(
		"EnvelopeBrick",
		Vector3.new(4, 0.9, 4),
		at3(0, envBase + ENV_H + 0.1, 0),
		gold,
		Enum.Material.SmoothPlastic,
		true
	)
	local core = part(
		model,
		"EnvelopeCore",
		Vector3.new(4, 4, 4),
		at3(0, envBase + ENV_H * 0.58, 0),
		color,
		Enum.Material.SmoothPlastic
	)
	core.Transparency = 1
	core.CanQuery = false
	-- each must be the root of its own assembly: with the seated character's HumanoidRootPart as the root, the
	-- basket does not move at all
	core.RootPriority = 127
	root.RootPriority = 127

	-- the basket hangs from the envelope by eight real ropes, one to each sector's low rings, so it swings under
	-- the envelope and tilts when ropes on one side are gone. A burner and its flame ride on the basket.
	local ropes: { Rope } = {}
	for k = 0, SECTORS - 1 do
		local a = (k + 0.5) / SECTORS * 2 * math.pi
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local bottom = Instance.new("Attachment")
		bottom.Name = "RopeBottom"
		bottom.Parent = root
		bottom.WorldPosition = (base * CFrame.new(dir * 3.1 + Vector3.new(0, 3.95, 0))).Position
		local top = Instance.new("Attachment")
		top.Name = "RopeTop"
		top.Parent = core
		top.WorldPosition = (base * CFrame.new(
			dir * (PROFILE[3][2] * ENV_R) + Vector3.new(0, envBase + PROFILE[3][1] * ENV_H, 0)
		)).Position
		local rope = Instance.new("RopeConstraint")
		rope.Name = "BasketRope"
		rope.Attachment0 = top
		rope.Attachment1 = bottom
		rope.Length = (top.WorldPosition - bottom.WorldPosition).Magnitude
		rope.Restitution = 0
		rope.Visible = true
		rope.Thickness = 0.22
		rope.Color = BrickColor.new(ROPE)
		rope.Parent = core
		table.insert(ropes, { rope = rope, sector = k + 1, top = top, bottom = bottom })
	end
	-- a small burner tucked up into the envelope's throat, well above the gunner's head, on four thin legs
	-- from the back corners and the middle of the side rails so nothing stands in front of the gunner. The
	-- owner's client hides all of it in first person (BalloonBattleClient).
	for _, c in ipairs({
		{ -2.85, 2.85, -0.85, 0.85 },
		{ 2.85, 2.85, 0.85, 0.85 },
		{ -2.9, 0.4, -0.9, 0 },
		{ 2.9, 0.4, 0.9, 0 },
	}) do
		local foot = at3(c[1], 4.15, c[2]).Position
		local head = at3(c[3], 8.1, c[4]).Position
		part(
			model,
			"BurnerStrut",
			Vector3.new(0.18, 0.18, (head - foot).Magnitude),
			CFrame.lookAt((foot + head) / 2, head),
			IRON,
			Enum.Material.Metal
		)
	end
	local burner = part(model, "Burner", Vector3.new(1.9, 0.5, 1.9), at3(0, 8.3, 0), IRON, Enum.Material.Metal)
	-- a small steady flame (a Fire effect streams a huge trail across the camera when the balloon moves)
	local flame = part(
		model,
		"Flame",
		Vector3.new(1, 2.2, 1),
		at3(0, 9.6, 0),
		Color3.fromRGB(255, 150, 40),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	flame.Transparency = 0.15
	flame.CanQuery = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 60)
	light.Range = 16
	light.Brightness = 2
	light.Parent = burner

	-- a bronze cannon on a swivel on the front rim (front = -Z, the way the balloon faces). Everything that
	-- turns is welded to CannonSwivel; the weld from the basket to the swivel (CannonAim) carries the aim.
	local bronze = Color3.fromRGB(165, 115, 55)
	part(model, "CannonMount", Vector3.new(2.1, 0.75, 1), at3(0, 4.33, -3.05), wood, Enum.Material.Wood)
	for _, x in ipairs({ -0.85, 0.85 }) do
		part(model, "CannonCheek", Vector3.new(0.3, 1.25, 0.9), at3(x, 5.2, -3.05), wood, Enum.Material.Wood)
	end
	local swivelCf = at3(0, 5.5, -3.05)
	local swivel = part(model, "CannonSwivel", Vector3.new(1.4, 0.3, 0.3), swivelCf, IRON, Enum.Material.Metal)
	local turning: { [BasePart]: boolean } = {}
	local function gun(name: string, size: Vector3, cf: CFrame, col: Color3, shape: Enum.PartType?): Part
		local g = part(model, name, size, cf, col, Enum.Material.Metal, shape)
		turning[g] = true
		return g
	end
	local barrelCf = swivelCf * CFrame.new(0, 0, -1.3) * CFrame.Angles(0, math.rad(90), 0)
	gun("CannonBarrel", Vector3.new(4, 1.1, 1.1), barrelCf, bronze, Enum.PartType.Cylinder)
	gun("CannonRing", Vector3.new(0.5, 1.5, 1.5), barrelCf * CFrame.new(-1.9, 0, 0), bronze, Enum.PartType.Cylinder)
	gun("CannonBand", Vector3.new(0.4, 1.35, 1.35), barrelCf * CFrame.new(0.3, 0, 0), IRON, Enum.PartType.Cylinder)
	gun("CannonLip", Vector3.new(0.35, 1.4, 1.4), barrelCf * CFrame.new(1.85, 0, 0), bronze, Enum.PartType.Cylinder)
	gun("CannonBreech", Vector3.new(1.15, 1.15, 1.15), swivelCf * CFrame.new(0, 0, 0.8), bronze, Enum.PartType.Ball)
	-- a bead on the muzzle to aim along
	gun("CannonSight", Vector3.new(0.12, 0.3, 0.12), swivelCf * CFrame.new(0, 0.8, -3.1), IRON)
	local muzzleOffset = Vector3.new(0, 0, -3.6)

	-- the envelope's bricks are welded to the core, everything else to the basket floor; each brick keeps its own
	-- weld so it can be cut
	local bricks: { Brick } = {}
	local total = 0
	local sectorLeft = table.create(SECTORS, 0)
	local holdLeft = table.create(SECTORS, 0)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= root and d ~= core and d ~= swivel then
			local i = info[d]
			local w = Instance.new("WeldConstraint")
			w.Part0 = if i and i.envelope then core elseif turning[d] then swivel else root
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
			if i then
				table.insert(bricks, { part = d, weld = w, envelope = i.envelope, sector = i.sector, hold = i.hold })
				if i.envelope then
					total += 1
					if i.sector then
						sectorLeft[i.sector] += 1
						if i.hold then
							holdLeft[i.sector] += 1
						end
					end
				end
			end
		end
	end
	local aimBase = root.CFrame:ToObjectSpace(swivelCf)
	local aim = Instance.new("Weld")
	aim.Name = "CannonAim"
	aim.Part0 = root
	aim.Part1 = swivel
	aim.C0 = aimBase
	aim:SetAttribute("Base", aimBase)
	aim.Parent = root
	swivel.Anchored = false
	swivel.Massless = true
	-- movers on the envelope, driven by the owner's client
	local att = Instance.new("Attachment")
	att.Name = "BalloonAttachment"
	att.Parent = core
	local lift = Instance.new("LinearVelocity")
	lift.Name = "BalloonLift"
	lift.Attachment0 = att
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.VectorVelocity = Vector3.zero
	lift.MaxForce = 4e5
	lift.Parent = core
	local face = Instance.new("AlignOrientation")
	face.Name = "BalloonFacing"
	face.Mode = Enum.OrientationAlignmentMode.OneAttachment
	face.Attachment0 = att
	face.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
	face.MaxTorque = 1e6
	face.Responsiveness = 12
	face.Parent = core
	-- the basket turns with the envelope (so the cannon points where the player looks) but is free to swing
	-- fore and aft on its ropes: only its side-to-side axis is held
	local basketAtt = Instance.new("Attachment")
	basketAtt.Name = "BasketAttachment"
	basketAtt.Parent = root
	local turn = Instance.new("AlignOrientation")
	turn.Name = "BasketFacing"
	turn.Attachment0 = basketAtt
	turn.Attachment1 = att
	turn.PrimaryAxisOnly = true
	turn.MaxTorque = 3e5
	turn.Responsiveness = 18
	turn.Parent = root
	-- and a little drag so the swing dies down
	local calm = Instance.new("AngularVelocity")
	calm.Name = "BasketCalm"
	calm.Attachment0 = basketAtt
	calm.RelativeTo = Enum.ActuatorRelativeTo.World
	calm.AngularVelocity = Vector3.zero
	calm.MaxTorque = 900
	calm.Parent = root
	model.PrimaryPart = core -- BalloonBattleClient finds the movers on the PrimaryPart
	model.Parent = parent
	return {
		owner = owner,
		model = model,
		root = root,
		seat = seat,
		core = core,
		ropes = ropes,
		sectorLeft = sectorLeft,
		holdLeft = holdLeft,
		aim = aim,
		aimBase = aimBase,
		muzzleOffset = muzzleOffset,
		lift = lift,
		color = color,
		bricks = bricks,
		total = total,
		left = total,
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
	local debrisFolder = Instance.new("Folder")
	debrisFolder.Name = "LooseBricks"
	debrisFolder.Parent = folder

	local oldRemote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = REMOTE_NAME
	remote:SetAttribute("MaxHeight", SAND_TOP + MAX_HEIGHT + 8.5 + ENV_H * 0.58) -- the client measures at the envelope core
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
	-- the arena's own flames (torches, braziers) that the flood will cover: each goes out while the water is
	-- over it and comes back when the water has gone
	type Flame = { effect: any, y: number, doused: boolean }
	local flames: { Flame } = {}
	local FLAME_WORDS = { "torch", "brazier", "fire", "flame", "ember", "lantern", "candle" }
	local function isFlame(d: Instance): boolean
		if d:IsA("Fire") then
			return true
		end
		local at: Instance? = d
		for _ = 1, 4 do
			if not at or at == workspace then
				break
			end
			local name = string.lower(at.Name)
			for _, word in ipairs(FLAME_WORDS) do
				if string.find(name, word, 1, true) then
					return true
				end
			end
			at = at.Parent
		end
		return false
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if
			(d:IsA("Fire") or d:IsA("Smoke") or d:IsA("ParticleEmitter") or d:IsA("Light"))
			and not d:IsDescendantOf(folder)
			and isFlame(d)
		then
			local holder = d.Parent
			local pos: Vector3? = nil
			if holder and holder:IsA("Attachment") then
				pos = holder.WorldPosition
			elseif holder and holder:IsA("BasePart") then
				pos = holder.Position
			end
			if pos and pos.Y < SAND_TOP + WATER_DEPTH + 1 and Vector3.new(pos.X, 0, pos.Z).Magnitude < WATER_R + 15 then
				table.insert(flames, { effect = d, y = pos.Y, doused = false })
			end
		end
	end
	local function setWater(level: number)
		waterLevel = level
		for _, f in ipairs(flames) do
			local under = f.y < level - 0.5
			if under and not f.doused and f.effect.Enabled then
				f.doused = true
				f.effect.Enabled = false
			elseif not under and f.doused then
				f.doused = false
				f.effect.Enabled = true
			end
		end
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
		player:SetAttribute("BalloonHealth", 100)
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

	-- cuts a brick loose and throws it: away from `from`, with a share of the shell's own direction
	local function blowOff(b: Balloon, br: Brick, from: Vector3, push: Vector3, power: number)
		local p = br.part
		br.weld:Destroy()
		if br.envelope then
			b.left -= 1
			if br.sector then
				b.sectorLeft[br.sector] -= 1
				if br.hold then
					b.holdLeft[br.sector] -= 1
				end
			end
		end
		if not p.Parent then
			return
		end
		p.Parent = debrisFolder
		p.CanQuery = false
		p.CanCollide = false
		p.Massless = false
		local away = p.Position - from
		away = if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis
		pcall(function()
			p:SetNetworkOwner(nil)
		end)
		p.AssemblyLinearVelocity = away * power * (0.6 + math.random() * 0.8) + push + Vector3.new(0, 12, 0)
		p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 24
		Debris:AddItem(p, BRICK_LIFE)
	end

	-- a short burst from a new emitter: the emitter runs for a moment, because the muzzle smoke did not show
	-- with Emit() called in the frame the emitter was made
	local function burst(emitter: ParticleEmitter, count: number, seconds: number)
		emitter.Rate = count / seconds
		emitter.Enabled = true
		task.delay(seconds, function()
			emitter.Enabled = false
		end)
	end

	local function boom(at: Vector3, color: Color3, size: number)
		local blast = part(folder, "Blast", Vector3.one, CFrame.new(at), color, Enum.Material.Neon)
		blast.Transparency = 1
		blast.CanQuery = false
		local flash = Instance.new("ParticleEmitter")
		flash.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150), Color3.fromRGB(90, 80, 75))
		flash.LightEmission = 0.6
		flash.Size = NumberSequence.new(size * 0.5, size * 1.4)
		flash.Transparency = NumberSequence.new(0.1, 1)
		flash.Lifetime = NumberRange.new(0.35, 0.7)
		flash.Speed = NumberRange.new(6, 18)
		flash.SpreadAngle = Vector2.new(180, 180)
		flash.Parent = blast
		burst(flash, 14, 0.1)
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://3149249837"
		sound.Volume = 0.5
		sound.RollOffMaxDistance = 400
		sound.PlaybackSpeed = 1.1 + math.random() * 0.3
		sound.Parent = blast
		sound:Play()
		Debris:AddItem(blast, 2.5)
	end

	-- the cannon's report, in layers that ride on the muzzle so they stay with a moving balloon: a flash, a
	-- fast jet of smoke straight out of the barrel, a slow cloud that billows and rises ahead of it, a spray
	-- of embers, a puff from the touch hole and a wisp that curls out of the barrel afterwards. The cloud
	-- starts thin and well ahead of the gun so the gunner's first-person view clears within about a second.
	local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
	local FIRE = "rbxasset://textures/particles/fire_main.dds"
	local function keys(...: number): NumberSequence
		local list = { ... }
		local points = {}
		for i = 1, #list, 2 do
			table.insert(points, NumberSequenceKeypoint.new(list[i], list[i + 1]))
		end
		return NumberSequence.new(points)
	end
	local function report(b: Balloon)
		local swivel = b.aim.Part1
		if not swivel then
			return
		end
		-- emitters fire along their attachment's Y: the muzzle's is turned to the front
		local mouth = Instance.new("Attachment")
		mouth.Name = "MuzzleBlast"
		mouth.CFrame = CFrame.new(b.muzzleOffset) * CFrame.Angles(math.rad(-90), 0, 0)
		mouth.Parent = swivel
		local vent = Instance.new("Attachment")
		vent.Name = "TouchHole"
		vent.CFrame = CFrame.new(0, 0.6, 0.55)
		vent.Parent = swivel

		local flash = Instance.new("ParticleEmitter")
		flash.Texture = FIRE
		flash.Color = ColorSequence.new(Color3.fromRGB(255, 244, 200), Color3.fromRGB(255, 130, 30))
		flash.LightEmission = 1
		flash.Brightness = 4
		flash.Size = keys(0, 1.2, 0.3, 3.2, 1, 0.3)
		flash.Transparency = keys(0, 0, 0.6, 0.2, 1, 1)
		flash.Lifetime = NumberRange.new(0.06, 0.13)
		flash.Speed = NumberRange.new(25, 55)
		flash.SpreadAngle = Vector2.new(13, 13)
		flash.Rotation = NumberRange.new(0, 360)
		flash.Parent = mouth
		burst(flash, 14, 0.06)

		local jet = Instance.new("ParticleEmitter")
		jet.Texture = SMOKE
		jet.Color = ColorSequence.new(Color3.fromRGB(245, 242, 235), Color3.fromRGB(150, 147, 142))
		jet.LightEmission = 0.15
		jet.Size = keys(0, 0.7, 0.25, 3.2, 1, 6.5)
		jet.Transparency = keys(0, 0.3, 0.4, 0.62, 1, 1)
		jet.Lifetime = NumberRange.new(0.9, 1.7)
		jet.Speed = NumberRange.new(45, 75)
		jet.Drag = 4.5
		jet.SpreadAngle = Vector2.new(7, 7)
		jet.Rotation = NumberRange.new(0, 360)
		jet.RotSpeed = NumberRange.new(-60, 60)
		jet.Parent = mouth
		burst(jet, 28, 0.12)

		local cloud = Instance.new("ParticleEmitter")
		cloud.Texture = SMOKE
		cloud.Color = ColorSequence.new(Color3.fromRGB(225, 222, 215), Color3.fromRGB(105, 103, 100))
		cloud.Size = keys(0, 2, 0.35, 7, 1, 12)
		cloud.Transparency = keys(0, 0.5, 0.5, 0.72, 1, 1)
		cloud.Lifetime = NumberRange.new(2.6, 4.2)
		cloud.Speed = NumberRange.new(14, 26)
		cloud.Drag = 3
		cloud.Acceleration = Vector3.new(1.5, 1.8, 0.8)
		cloud.SpreadAngle = Vector2.new(30, 30)
		cloud.Rotation = NumberRange.new(0, 360)
		cloud.RotSpeed = NumberRange.new(-25, 25)
		cloud.Parent = mouth
		burst(cloud, 20, 0.25)

		local embers = Instance.new("ParticleEmitter")
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 210, 120), Color3.fromRGB(255, 90, 20))
		embers.LightEmission = 1
		embers.Brightness = 3
		embers.Size = keys(0, 0.28, 1, 0)
		embers.Lifetime = NumberRange.new(0.35, 0.9)
		embers.Speed = NumberRange.new(40, 85)
		embers.Drag = 2
		embers.Acceleration = Vector3.new(0, -45, 0)
		embers.SpreadAngle = Vector2.new(15, 15)
		embers.Parent = mouth
		burst(embers, 20, 0.05)

		local wisp = Instance.new("ParticleEmitter")
		wisp.Texture = SMOKE
		wisp.Color = ColorSequence.new(Color3.fromRGB(215, 212, 205))
		wisp.Size = keys(0, 0.45, 1, 2)
		wisp.Transparency = keys(0, 0.5, 1, 1)
		wisp.Lifetime = NumberRange.new(1, 1.7)
		wisp.Speed = NumberRange.new(1.5, 3.5)
		wisp.Acceleration = Vector3.new(0, 3.5, 0)
		wisp.SpreadAngle = Vector2.new(20, 20)
		wisp.RotSpeed = NumberRange.new(-30, 30)
		wisp.Parent = mouth
		task.delay(0.25, function()
			burst(wisp, 26, 1.8)
		end)

		local puff = Instance.new("ParticleEmitter")
		puff.Texture = SMOKE
		puff.Color = ColorSequence.new(Color3.fromRGB(240, 238, 230))
		puff.Size = keys(0, 0.3, 1, 1.7)
		puff.Transparency = keys(0, 0.4, 1, 1)
		puff.Lifetime = NumberRange.new(0.5, 0.9)
		puff.Speed = NumberRange.new(6, 11)
		puff.Drag = 3
		puff.SpreadAngle = Vector2.new(14, 14)
		puff.Parent = vent
		burst(puff, 8, 0.05)

		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 190, 90)
		glow.Brightness = 2.5
		glow.Range = 14
		glow.Parent = mouth
		task.delay(0.09, function()
			glow:Destroy()
		end)
		local bang = Instance.new("Sound")
		bang.SoundId = "rbxassetid://3149249837"
		bang.Volume = 1.4
		bang.PlaybackSpeed = 0.62 + math.random() * 0.12
		bang.RollOffMinDistance = 40
		bang.RollOffMaxDistance = 700
		bang.Parent = mouth
		bang:Play()
		Debris:AddItem(mouth, 6.5)
		Debris:AddItem(vent, 3)
	end

	-- cuts one rope: the constraint goes and a loose length of rope falls away
	local function snap(r: Rope)
		if not r.rope.Parent then
			return
		end
		local from, to = r.bottom.WorldPosition, r.top.WorldPosition
		r.rope:Destroy()
		if (to - from).Magnitude > 1 then
			local piece = part(
				debrisFolder,
				"LooseRope",
				Vector3.new(0.22, 0.22, (to - from).Magnitude),
				CFrame.lookAt((from + to) / 2, to),
				ROPE,
				Enum.Material.Fabric
			)
			piece.CanQuery = false
			piece.Anchored = false
			piece.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 8
			Debris:AddItem(piece, 3)
		end
	end

	-- the balloon is finished: every rope goes, so the basket drops with its player, and what is left of the
	-- envelope bursts
	local function pop(b: Balloon, why: string)
		if b.popped then
			return
		end
		b.popped = true
		b.poppedAt = os.clock()
		b.lift.Enabled = false
		b.model:SetAttribute("Damage", 1)
		for _, r in ipairs(b.ropes) do
			snap(r)
		end
		local mid = b.core.Position
		boom(mid, b.color, 9)
		for _, br in ipairs(b.bricks) do
			if br.weld.Parent and br.envelope then
				blowOff(b, br, mid, Vector3.zero, 38)
			end
		end
		b.owner:SetAttribute("BalloonHealth", 0)
		ctx.SetStatus(b.owner.Name .. why)
	end

	-- a shell burst at `at`: every brick of this balloon within BLAST_R is blown off. The balloon stays up until
	-- POP_AT of its envelope is left.
	local function hit(b: Balloon, at: Vector3, shellVel: Vector3)
		if b.popped or out[b.owner] then
			return
		end
		boom(at, b.color, 5)
		local push = if shellVel.Magnitude > 1 then shellVel.Unit * 22 else Vector3.zero
		for _, br in ipairs(b.bricks) do
			if br.weld.Parent and (br.part.Position - at).Magnitude <= BLAST_R then
				blowOff(b, br, at, push, 46)
			end
		end
		-- ropes: one goes when a shell bursts right by it, or when the bricks it was tied to are gone. The basket
		-- then hangs from the rest and tilts.
		local ropesLeft = 0
		for _, r in ipairs(b.ropes) do
			if r.rope.Parent then
				local from, to = r.bottom.WorldPosition, r.top.WorldPosition
				local along = math.clamp((at - from):Dot(to - from) / math.max(1e-3, (to - from):Dot(to - from)), 0, 1)
				local near = (from + (to - from) * along - at).Magnitude
				if near <= ROPE_CUT_R or b.holdLeft[r.sector] <= 0 then
					snap(r)
				else
					ropesLeft += 1
				end
			end
		end
		-- the basket swings away from the blast (its owner's client applies the push)
		b.model:SetAttribute("Jolt", push * 0.6 + Vector3.new(0, 4, 0))
		b.model:SetAttribute("JoltId", ((b.model:GetAttribute("JoltId") :: any) or 0) + 1)
		if TestBots.isBot(b.owner) then
			b.root:ApplyImpulse((push * 0.6 + Vector3.new(0, 4, 0)) * b.root.AssemblyMass)
		end
		local health = math.clamp(b.left / math.max(1, b.total), 0, 1)
		-- shown as what is left before it goes down
		local shown = math.clamp((health - POP_AT) / (1 - POP_AT), 0, 1)
		b.owner:SetAttribute("BalloonHealth", math.ceil(shown * 100))
		b.model:SetAttribute("Damage", 1 - shown)
		-- a whole side blown away: two sectors next to each other with nothing left
		local sideGone = false
		for k = 1, SECTORS do
			if b.sectorLeft[k] <= 0 and b.sectorLeft[k % SECTORS + 1] <= 0 then
				sideGone = true
			end
		end
		if sideGone then
			pop(b, "'s balloon lost a whole side and collapsed!")
		elseif ropesLeft < MIN_ROPES then
			pop(b, "'s basket tore loose!")
		elseif health <= POP_AT then
			pop(b, "'s balloon was blown apart!")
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
		local valid, action, aim, pitchAsked = gate:check(player, ...)
		if not valid then
			return
		end
		local b = balloons[player]
		if roundOver or not b or b.popped or out[player] or remote:GetAttribute("Flying") ~= true then
			return
		end
		if action == "Aim" then
			-- the owner's client turns its own cannon every frame; this shows the others where it points
			b.aim.C0 = b.aimBase
				* CFrame.Angles(0, math.clamp(aim, -AIM_YAW, AIM_YAW), 0)
				* CFrame.Angles(math.clamp(pitchAsked, -AIM_DOWN, AIM_UP), 0, 0)
			return
		end
		local now = os.clock()
		if lastFire[player] and now - lastFire[player] < FIRE_COOLDOWN then
			return
		end
		lastFire[player] = now
		-- the cannon turns to the aim point as far as its swivel allows, and the shell leaves along the barrel
		local swivelAt = b.root.CFrame * b.aimBase
		local want = swivelAt:VectorToObjectSpace(aim - swivelAt.Position)
		if want.Magnitude < 1 then
			return
		end
		local yaw = math.clamp(math.atan2(-want.X, -want.Z), -AIM_YAW, AIM_YAW)
		local pitch = math.clamp(math.atan2(want.Y, math.sqrt(want.X ^ 2 + want.Z ^ 2)), -AIM_DOWN, AIM_UP)
		local turned = b.aimBase * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
		b.aim.C0 = turned
		local barrel = b.root.CFrame * turned
		local from = barrel:PointToWorldSpace(b.muzzleOffset)
		local to = barrel.LookVector * math.max(want.Magnitude - 3.6, 1)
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
		-- a thin trail behind the shell, so its arc can be followed
		local trail = Instance.new("ParticleEmitter")
		trail.Texture = SMOKE
		trail.Color = ColorSequence.new(Color3.fromRGB(205, 202, 196))
		trail.Size = keys(0, 0.5, 1, 1.6)
		trail.Transparency = keys(0, 0.55, 1, 1)
		trail.Lifetime = NumberRange.new(0.5, 0.9)
		trail.Speed = NumberRange.new(0, 1)
		trail.Rate = 45
		trail.Parent = p
		report(b)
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
			local skip: { Instance } = { ballFolder, debrisFolder, water }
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
						hit(b, result.Position, f.vel)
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
			b.core.Anchored = false
			if player.Parent then
				pcall(function()
					b.root:SetNetworkOwner(player)
					b.core:SetNetworkOwner(player)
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
				else "Blow the other balloons apart! Click to fire"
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
	-- straight back to the Emperor's Box. A client takes its character back when the seat weld goes and can
	-- still put it where the basket was, so the move is made a moment after and checked once more.
	local lobby = workspace:FindFirstChild("Lobby")
	local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
	if viewer and viewer:IsA("BasePart") then
		for pass = 1, 2 do
			task.wait(if pass == 1 then 0.15 else 0.35)
			for player in pairs(balloons) do
				local character = player.Character
				local hrp = character and character:FindFirstChild("HumanoidRootPart")
				if
					character
					and hrp
					and hrp:IsA("BasePart")
					and not player:GetAttribute("AdminMode")
					and (hrp.Position - viewer.Position).Magnitude > 40
				then
					character:PivotTo(viewer.CFrame * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end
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
				player:SetAttribute("BalloonHealth", nil)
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
		setWater(SAND_TOP - 100)
		folder:Destroy()
	end)
	return winners
end

return BalloonBattle
