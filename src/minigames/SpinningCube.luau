--!strict
-- SpinningCube (ModuleScript in ServerStorage > MiniGames)
-- The pit doors slide open and the pit fills with lava. The hanging scoreboard rides its four great chains
-- down into the lava; the chains spread and come back up carrying a great bronze ring, and floating in the
-- middle of the ring is a giant marble die. Nothing touches the die: lightning from the ring holds it in
-- place and turns it. Everyone starts on its top face.
-- The die tumbles all the way round about a level axis that slowly swings, so it rolls every way in turn,
-- and it speeds up over the round. Now and then the lightning flares and the die stops and rolls back the
-- other way. Every full turn it gets a little smaller. Bronze posts stand on every face to brace against;
-- later they start to snap off, and stones drop out of the faces, leaving pits. Left click shoves the
-- player in front of you. Fall off and you go limp, in first person, all the way down into the lava.
-- Last player standing wins; at the time limit everyone still up wins. Afterwards the ring sinks back,
-- the scoreboard rides up to its place, the lava drains and the doors close.
-- The die is real physics (a ball joint to a fixed point and an AngularVelocity motor), owned by the server,
-- so its faces carry players with them and everyone sees the same spin. The Colosseum's real chain rig
-- (workspace.GrandPillars) is only hidden while the game runs; copies do the moving (code from OlympusRoll).
-- Shoves and the fall camera are done by SpinningCubeClient.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))

local SpinningCube = {}
SpinningCube.Name = "Spinning Cube"
SpinningCube.Description =
	"A giant die spins in a ring of lightning over the lava! Keep your feet, shove the others off, and don't fall!"

-- round
local COUNTDOWN = 3
local DOOR_TIME = 4
local RIG_TIME = 4.5 -- seconds for the scoreboard to sink into the lava (and to come back up after the round)
local RISE_TIME = 8 -- the ring and the die come up
local ROUND_LIMIT = 120
local SPIN_START = 0.38 -- radians per second at the start (the top face moves at about 6 studs a second)
local SPIN_END = 1.6 -- after RAMP_TIME (faster than a player can run)
local RAMP_TIME = 100
local AXIS_TURN = 0.2 -- radians per second the tumble axis swings round
local REVERSE_FIRST, REVERSE_MIN, REVERSE_MAX = 16, 12, 22 -- seconds: the first reversal, then this far apart
local REVERSE_TIME = 1.8 -- seconds to stop and get up to speed the other way
local SHRINK_STEP = 0.035 -- the die loses this much of its size every full turn
local SHRINK_MIN = 0.7
local POSTS_FROM, POSTS_EVERY = 35, 5 -- seconds: when posts start to snap off, and how often
local CRUMBLE_FROM, CRUMBLE_EVERY = 45, 4.5 -- seconds: when face stones start to drop out, and how often
local CRUMBLE_MAX = 26 -- of 54 face stones
local SHOVE_RANGE = 7.5
local SHOVE_COOLDOWN = 1
local SHOVE_PUSH = 42
local SHOVE_LIFT = 22
local FALL_TIME = 6 -- seconds limp and in first person after falling off

-- the die
local SIZE = 30
local SKIN = 3 -- thickness of the face stones and the bronze frame
local CENTER_ABOVE = 34.6 -- the die's middle above the arena floor
local SUNK = 106 -- how far down the ring and the die start: under the bottom of the pit, out of sight
local DIP = 18 -- how far under the arena floor the scoreboard's hub goes
local CHAIN_SWAP = 1.4 -- seconds for the chains to move between the scoreboard and the ring, under the lava
local PIT_R = 108.6
local PIT_LAVA_Y = -40

-- the ring and its lightning
local OUTER_R = 54 -- the heavy bronze ring the chains hold
local OUTER_SEGMENTS = 48
local INNER_R = 43 -- the thin gold ring the lightning comes from; it turns against the orbs
local INNER_SEGMENTS = 40
local MID_R = 48.5 -- the orbs of light run round between the two rings
local ORBS = 10
local ORB_SPEED = 0.9 -- radians per second
local ARCS = 10
local ARC_STEPS = 5
local ARC_EVERY = 0.07 -- seconds between new shapes for the lightning

local MARBLE = Color3.fromRGB(238, 234, 224)
local MARBLE_WARM = Color3.fromRGB(224, 214, 196)
local STONE_DARK = Color3.fromRGB(120, 108, 92)
local GOLD = Color3.fromRGB(212, 170, 60)
local BRONZE = Color3.fromRGB(150, 104, 52)
local BRONZE_DARK = Color3.fromRGB(96, 68, 38)
local SPARK = Color3.fromRGB(130, 220, 255)
local SPARK_HOT = Color3.fromRGB(235, 220, 255)
local LAVA = Color3.fromRGB(255, 100, 20)
local CHARRED = Color3.fromRGB(45, 32, 26)

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function horizontal(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- ===== pit doors (copied from ChariotDodge): they drop a little and slide apart, hidden while open =====
local function getFloor(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

local function getDoors(): { Model }
	local floor = getFloor()
	local doors = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	return doors
end

local function setPitOpen(on: boolean)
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

type DoorInfo = {
	door: Model,
	closed: CFrame,
	slide: Vector3,
	hidden: { { inst: Instance, transparency: number, collide: boolean } },
}

local DOOR_DROP = 3.2

local function doorInfos(): { DoorInfo }
	local infos = {}
	for _, door in ipairs(getDoors()) do
		local closed = door:GetAttribute("ClosedPivot") :: CFrame
		door:PivotTo(closed)
		local dir = (door:GetAttribute("SlideX") :: number?) or 1
		local dist = (door:GetAttribute("SlideDist") :: number?) or 113
		table.insert(infos, { door = door, closed = closed, slide = Vector3.new(dir * dist, 0, 0), hidden = {} })
	end
	return infos
end

-- amount 0..1, like Lava Rising: the first third drops the doors, the rest slides them out under the sand
local function placeTrapDoors(infos: { DoorInfo }, amount: number)
	for _, d in ipairs(infos) do
		local drop = math.min(1, amount * 3) * DOOR_DROP
		local slide = math.max(0, (amount - 1 / 3) * 1.5)
		d.door:PivotTo(d.closed + d.slide * slide - Vector3.new(0, drop, 0))
	end
end

-- the open panels lie under the sand ring, where the falling tiles would bare them: hide them while open
local function showDoors(infos: { DoorInfo }, shown: boolean)
	for _, d in ipairs(infos) do
		if shown then
			for _, h in ipairs(d.hidden) do
				if h.inst.Parent then
					(h.inst :: any).Transparency = h.transparency
					if h.inst:IsA("BasePart") then
						h.inst.CanCollide = h.collide
					end
				end
			end
			d.hidden = {}
		elseif #d.hidden == 0 then
			for _, inst in ipairs(d.door:GetDescendants()) do
				if inst:IsA("BasePart") then
					table.insert(d.hidden, { inst = inst, transparency = inst.Transparency, collide = inst.CanCollide })
					inst.Transparency = 1
					inst.CanCollide = false
				elseif inst:IsA("Decal") or inst:IsA("Texture") then
					table.insert(d.hidden, { inst = inst, transparency = inst.Transparency, collide = false })
					inst.Transparency = 1
				end
			end
		end
	end
end

local function moveTrapDoors(infos: { DoorInfo }, open: boolean, seconds: number)
	if not open then
		showDoors(infos, true)
	end
	local t0 = os.clock()
	while true do
		local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = t * t * (3 - 2 * t)
		placeTrapDoors(infos, if open then e else 1 - e)
		if t >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	if open then
		showDoors(infos, false)
	else
		for _, d in ipairs(infos) do
			d.door:PivotTo(d.closed)
		end
	end
end

-- ===== the Colosseum's chain rig (workspace.GrandPillars), copied from OlympusRoll =====
-- Four long chains run from the grand pillars to a hub over the arena, and the hanging scoreboard hangs from
-- the hub. The real rig is only hidden while the game runs: copies do the moving, and the real parts are
-- shown again afterwards, exactly as they were.
local CHAIN_STEP = 4.4 -- most studs between two links of a long chain

type Rig = {
	hubRest: CFrame, -- the real hub
	hubPieces: { BasePart }, -- the real Hub and HubCore (copied onto the mountain)
	template: Model, -- an untouched copy of the hub, scoreboard and its four short chains
	link: BasePart, -- one real chain link, to copy for the long chains
	anchors: { Vector3 }, -- where the long chains meet the grand pillars
	hidden: { BasePart }, -- every real part that is hidden during the game
}

local function findRig(): Rig?
	local g = workspace:FindFirstChild("GrandPillars")
	local hub = g and g:FindFirstChild("Hub")
	local chains = g and g:FindFirstChild("Chains")
	if not (g and chains and hub and hub:IsA("BasePart")) then
		return nil
	end
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local boards = col and col:FindFirstChild("TopBoards")
	local hubY = hub.Position.Y
	local centre: { BasePart } = {} -- the hub and the scoreboard box
	local hubPieces: { BasePart } = {}
	for _, c in ipairs(g:GetChildren()) do
		if c:IsA("BasePart") then
			table.insert(centre, c)
			if c.Name == "Hub" or c.Name == "HubCore" then
				table.insert(hubPieces, c)
			end
		end
	end
	if boards then
		for _, c in ipairs(boards:GetChildren()) do
			if c:IsA("BasePart") and c.Name:sub(1, 13) == "HangingBoard_" then
				table.insert(centre, c)
			end
		end
	end
	local links: { BasePart } = {}
	local short: { BasePart } = {} -- the four short chains from the hub down to the scoreboard
	local far: { [number]: BasePart } = {} -- the outermost link of each long chain
	for _, l in ipairs(chains:GetDescendants()) do
		if l:IsA("BasePart") then
			table.insert(links, l)
			local h = horizontal(l.Position)
			if l.Position.Y < hubY - 3.5 and h.Magnitude < 26 then
				table.insert(short, l)
			elseif h.Magnitude > 30 then
				local key = math.floor((math.atan2(h.Z, h.X) % (2 * math.pi)) / (math.pi / 2)) % 4
				local best = far[key]
				if not best or h.Magnitude > horizontal(best.Position).Magnitude then
					far[key] = l
				end
			end
		end
	end
	if #links == 0 then
		return nil
	end
	local anchors: { Vector3 } = {}
	for _, l in pairs(far) do
		table.insert(anchors, l.Position + horizontal(l.Position).Unit * 2)
	end
	-- the copy is made before anything is hidden, so it keeps the real look
	local template = Instance.new("Model")
	template.Name = "ScoreboardRig"
	for _, list in ipairs({ centre, short }) do
		for _, p in ipairs(list) do
			local c = p:Clone()
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BaseScript") then
					d:Destroy()
				end
			end
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.Parent = template
		end
	end
	local hidden: { BasePart } = table.clone(centre)
	for _, l in ipairs(links) do
		table.insert(hidden, l)
	end
	return {
		hubRest = hub.CFrame,
		hubPieces = hubPieces,
		template = template,
		link = links[1],
		anchors = anchors,
		hidden = hidden,
	}
end

type Chains = { parts: { BasePart }, chains: { { anchor: Vector3, links: { BasePart } } }, last: Vector3? }

-- builds the long chains (copies of a real link), long enough to reach down to `lowest`
local function buildLongChains(parent: Instance, rig: Rig, lowest: Vector3): Chains
	local out: Chains = { parts = {}, chains = {}, last = nil }
	for _, a in ipairs(rig.anchors) do
		local n = math.ceil((lowest - a).Magnitude * 1.03 / CHAIN_STEP)
		local links = {}
		for _ = 1, n do
			local l = rig.link:Clone()
			for _, d in ipairs(l:GetChildren()) do
				d:Destroy()
			end
			l.Anchored = true
			l.CanCollide = false
			l.CanQuery = false
			l.CanTouch = false
			l.Transparency = 0
			l.Parent = parent
			table.insert(links, l)
			table.insert(out.parts, l)
		end
		table.insert(out.chains, { anchor = a, links = links })
	end
	return out
end

type HiddenRig = { restore: () -> () }

-- hides the real rig (parts, scoreboard screens, decals) and returns how to show it again exactly as it was
local function hideRig(rig: Rig): HiddenRig
	local saved: { { inst: Instance, prop: string, value: any } } = {}
	local function set(inst: Instance, prop: string, value: any)
		table.insert(saved, { inst = inst, prop = prop, value = (inst :: any)[prop] });
		(inst :: any)[prop] = value
	end
	for _, p in ipairs(rig.hidden) do
		set(p, "Transparency", 1)
		set(p, "CanCollide", false)
		for _, d in ipairs(p:GetDescendants()) do
			if d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Light") then
				set(d, "Enabled", false)
			elseif d:IsA("Decal") then
				set(d, "Transparency", 1)
			end
		end
	end
	return {
		restore = function()
			for i = #saved, 1, -1 do
				local e = saved[i]
				if e.inst.Parent then
					(e.inst :: any)[e.prop] = e.value
				end
			end
		end,
	}
end

-- lays each long chain from its pillar to its own point (one point per chain, in the rig's anchor order)
local function layChainsTo(c: Chains, points: { Vector3 })
	local cfs: { CFrame } = {}
	for index, chain in ipairs(c.chains) do
		local a = chain.anchor
		local d = (points[index] or points[1]) - a
		local sag = d.Magnitude * 0.035
		local n = #chain.links
		for i = 1, n do
			local t = (i - 0.5) / n
			local pos = a + d * t - Vector3.new(0, sag * 4 * t * (1 - t), 0)
			local tangent = d - Vector3.new(0, sag * 4 * (1 - 2 * t), 0)
			table.insert(
				cfs,
				CFrame.lookAt(pos, pos + tangent) * CFrame.Angles(0, 0, if i % 2 == 0 then math.pi / 2 else 0)
			)
		end
	end
	workspace:BulkMoveTo(c.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- ===== the die =====
-- A marble core with a skin on it: nine stones on every face (the pips are inlaid in gold on them) inside a
-- frame of bronze along the edges and gold at the corners, and four bronze posts standing on every face.
-- Everything is welded to the core, so it is one body; a stone or a post that comes off is just unwelded.
type Die = { model: Model, core: Part, stones: { BasePart }, posts: { BasePart } }

local PIPS: { [number]: { { number } } } = {
	[1] = { { 0, 0 } },
	[2] = { { -1, -1 }, { 1, 1 } },
	[3] = { { -1, -1 }, { 0, 0 }, { 1, 1 } },
	[4] = { { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } },
	[5] = { { -1, -1 }, { -1, 1 }, { 0, 0 }, { 1, -1 }, { 1, 1 } },
	[6] = { { -1, -1 }, { -1, 0 }, { -1, 1 }, { 1, -1 }, { 1, 0 }, { 1, 1 } },
}

local function buildDie(parent: Instance, at: Vector3): Die
	local model = Instance.new("Model")
	model.Name = "Die"
	local inner = SIZE - SKIN * 2
	local grip = PhysicalProperties.new(0.7, 0.95, 0, 1, 1) -- grippy, no bounce
	local core = block(model, "Core", Vector3.one * inner, CFrame.new(at), STONE_DARK, Enum.Material.Slate)
	core.CustomPhysicalProperties = grip
	local stones: { BasePart } = {}
	local posts: { BasePart } = {}
	local function attach(p: BasePart, to: BasePart)
		local w = Instance.new("WeldConstraint")
		w.Part0 = to
		w.Part1 = p
		w.Parent = p
		p.Anchored = false
		p.Massless = true
	end
	local out = inner / 2 + SKIN / 2
	local tile = inner / 3
	-- faces: normal, the two directions across the face, and the number of pips (opposite faces add up to 7)
	local faces = {
		{ n = Vector3.yAxis, u = Vector3.xAxis, v = Vector3.zAxis, pips = 1 },
		{ n = -Vector3.yAxis, u = Vector3.xAxis, v = -Vector3.zAxis, pips = 6 },
		{ n = Vector3.xAxis, u = Vector3.zAxis, v = Vector3.yAxis, pips = 2 },
		{ n = -Vector3.xAxis, u = -Vector3.zAxis, v = Vector3.yAxis, pips = 5 },
		{ n = Vector3.zAxis, u = Vector3.yAxis, v = Vector3.xAxis, pips = 3 },
		{ n = -Vector3.zAxis, u = -Vector3.yAxis, v = Vector3.xAxis, pips = 4 },
	}
	for _, face in ipairs(faces) do
		for i = -1, 1 do
			for j = -1, 1 do
				local pos = at + face.n * out + face.u * (tile * i) + face.v * (tile * j)
				-- the stone's Y axis points out of the face
				local cf = CFrame.fromMatrix(pos, face.u, face.n)
				local stone = block(
					model,
					"FaceStone",
					Vector3.new(tile, SKIN, tile),
					cf,
					if (i + j) % 2 == 0 then MARBLE else MARBLE_WARM,
					Enum.Material.Marble
				)
				stone.CustomPhysicalProperties = grip
				attach(stone, core)
				table.insert(stones, stone)
				for _, pip in ipairs(PIPS[face.pips]) do
					if pip[1] == i and pip[2] == j then
						-- a gold disc inlaid in the stone, standing a little proud of it (cylinders lie along X)
						local disc = block(
							stone,
							"Pip",
							Vector3.new(0.4, tile * 0.56, tile * 0.56),
							CFrame.fromMatrix(pos + face.n * (SKIN / 2 + 0.05), face.n, face.u),
							GOLD,
							Enum.Material.Metal
						)
						disc.Shape = Enum.PartType.Cylinder
						disc.CanCollide = false
						disc.CanQuery = false
						attach(disc, stone)
					end
				end
			end
		end
		-- four bronze posts to brace against, where the stones meet
		for _, a in ipairs({ -1, 1 }) do
			for _, b in ipairs({ -1, 1 }) do
				local pos = at + face.n * (SIZE / 2 + 2.2) + face.u * (tile / 2 * a) + face.v * (tile / 2 * b)
				local post = block(
					model,
					"Post",
					Vector3.new(4.6, 1.5, 1.5),
					CFrame.fromMatrix(pos, face.n, face.u),
					BRONZE,
					Enum.Material.Metal
				)
				post.Shape = Enum.PartType.Cylinder
				attach(post, core)
				table.insert(posts, post)
			end
		end
	end
	-- the frame: bronze beams along the twelve edges, gold blocks on the eight corners
	for _, axis in ipairs({ Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }) do
		local u = if axis == Vector3.xAxis
			then Vector3.yAxis
			elseif axis == Vector3.yAxis then Vector3.zAxis
			else Vector3.xAxis
		local v = axis:Cross(u)
		for _, a in ipairs({ -1, 1 }) do
			for _, b in ipairs({ -1, 1 }) do
				local beam = block(
					model,
					"EdgeBeam",
					Vector3.new(SKIN, inner, SKIN),
					CFrame.fromMatrix(at + u * (out * a) + v * (out * b), u, axis),
					BRONZE,
					Enum.Material.Metal
				)
				beam.CustomPhysicalProperties = grip
				attach(beam, core)
			end
		end
	end
	for _, x in ipairs({ -1, 1 }) do
		for _, y in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -1, 1 }) do
				local corner = block(
					model,
					"Corner",
					Vector3.one * (SKIN + 0.4),
					CFrame.new(at + Vector3.new(x, y, z) * out),
					GOLD,
					Enum.Material.Metal
				)
				attach(corner, core)
			end
		end
	end
	model.PrimaryPart = core
	model.Parent = parent
	return { model = model, core = core, stones = stones, posts = posts }
end

-- ===== the ring =====
-- A great bronze ring, level, with the die in the middle of it. Four gold housings on it hold glowing
-- crystals: that is where the chains are made fast and where the lightning comes from.
type Spinner = { parts: { BasePart }, rel: { CFrame } }
type Ring = {
	parts: { BasePart },
	rel: { CFrame },
	nodes: { Vector3 },
	crystals: { BasePart },
	orbs: Spinner,
	inner: Spinner,
}

local function buildRing(parent: Instance, nodeDirs: { Vector3 }): Ring
	local m = Instance.new("Model")
	m.Name = "MagicRing"
	m.Parent = parent
	local ring: Ring = {
		parts = {},
		rel = {},
		nodes = {},
		crystals = {},
		orbs = { parts = {}, rel = {} },
		inner = { parts = {}, rel = {} },
	}
	local function addTo(list: { parts: { BasePart }, rel: { CFrame } }, p: BasePart, rel: CFrame): BasePart
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		table.insert(list.parts, p)
		table.insert(list.rel, rel)
		return p
	end
	local function add(p: BasePart, rel: CFrame): BasePart
		return addTo(ring, p, rel)
	end
	local function piece(name: string, size: Vector3, color: Color3, mat: Enum.Material): Part
		local p = block(m, name, size, CFrame.new(), color, mat)
		if mat == Enum.Material.Neon then
			p.CastShadow = false
		end
		return p
	end

	-- the outer ring: a heavy bronze hoop with a gold cap, gold rivets and glowing runes on its outer face
	local len = 2 * math.pi * OUTER_R / OUTER_SEGMENTS + 0.5
	for i = 1, OUTER_SEGMENTS do
		local a = (i - 0.5) / OUTER_SEGMENTS * 2 * math.pi
		local at = Vector3.new(math.cos(a) * OUTER_R, 0, math.sin(a) * OUTER_R)
		local cf = CFrame.lookAt(at, Vector3.zero)
		local dark = i % 2 == 0
		add(
			piece("OuterRing", Vector3.new(len, 4.6, 4.4), if dark then BRONZE_DARK else BRONZE, Enum.Material.Metal),
			cf
		)
		add(piece("OuterCap", Vector3.new(len, 0.7, 3), GOLD, Enum.Material.Metal), cf * CFrame.new(0, 2.6, 0))
		add(
			piece("OuterKeel", Vector3.new(len, 0.7, 2.4), BRONZE_DARK, Enum.Material.Metal),
			cf * CFrame.new(0, -2.6, 0)
		)
		if dark then
			add(piece("Rune", Vector3.new(2.6, 2, 0.3), SPARK, Enum.Material.Neon), cf * CFrame.new(0, 0, 2.3))
		else
			local rivet = add(piece("Rivet", Vector3.one * 1.3, GOLD, Enum.Material.Metal), cf * CFrame.new(0, 0, 2.2))
			rivet.Shape = Enum.PartType.Ball
		end
		add(piece("OuterGlow", Vector3.new(len, 0.6, 0.3), SPARK, Enum.Material.Neon), cf * CFrame.new(0, 0, -2.3))
	end

	-- where the chains hold it: a gold housing with a bronze collar, a spire, and a great crystal facing inward
	for _, dir in ipairs(nodeDirs) do
		local at = dir * OUTER_R
		local cf = CFrame.lookAt(at, Vector3.zero)
		add(piece("Housing", Vector3.new(9, 8, 8.4), GOLD, Enum.Material.Metal), cf)
		add(piece("Collar", Vector3.new(10.4, 2, 9.6), BRONZE_DARK, Enum.Material.Metal), cf)
		add(piece("Spire", Vector3.new(2.2, 7, 2.2), BRONZE, Enum.Material.Metal), cf * CFrame.new(0, 7.4, 0))
		local tip = add(piece("SpireTip", Vector3.one * 2.6, SPARK, Enum.Material.Neon), cf * CFrame.new(0, 11.6, 0))
		tip.Shape = Enum.PartType.Ball
		add(piece("Fang", Vector3.new(1.6, 6, 1.6), BRONZE, Enum.Material.Metal), cf * CFrame.new(0, -6.6, 0))
		local crystal = add(piece("Crystal", Vector3.one * 5.4, SPARK, Enum.Material.Neon), cf * CFrame.new(0, 0, -4.6))
		crystal.Shape = Enum.PartType.Ball
		local light = Instance.new("PointLight")
		light.Color = SPARK
		light.Range = 55
		light.Brightness = 2.5
		light.Parent = crystal
		table.insert(ring.nodes, at + Vector3.new(0, 4.5, 0))
		table.insert(ring.crystals, crystal)
		-- a smaller pylon half way to the next housing
		local midCf = CFrame.Angles(0, math.rad(45), 0) * cf
		add(piece("Pylon", Vector3.new(5, 6.4, 6), GOLD, Enum.Material.Metal), midCf)
		local small = add(piece("Crystal", Vector3.one * 3, SPARK, Enum.Material.Neon), midCf * CFrame.new(0, 0, -3.4))
		small.Shape = Enum.PartType.Ball
		table.insert(ring.crystals, small)
	end

	-- the inner ring: thin gold with a line of light inside and prongs that point at the die
	local inLen = 2 * math.pi * INNER_R / INNER_SEGMENTS + 0.4
	for i = 1, INNER_SEGMENTS do
		local a = (i - 0.5) / INNER_SEGMENTS * 2 * math.pi
		local at = Vector3.new(math.cos(a) * INNER_R, 0, math.sin(a) * INNER_R)
		local cf = CFrame.lookAt(at, Vector3.zero)
		addTo(ring.inner, piece("InnerRing", Vector3.new(inLen, 2.2, 2.2), GOLD, Enum.Material.Metal), cf)
		addTo(
			ring.inner,
			piece("InnerGlow", Vector3.new(inLen, 0.5, 0.3), SPARK_HOT, Enum.Material.Neon),
			cf * CFrame.new(0, 0, -1.2)
		)
		if i % 5 == 0 then
			addTo(
				ring.inner,
				piece("Prong", Vector3.new(1, 1, 4.5), BRONZE, Enum.Material.Metal),
				cf * CFrame.new(0, 0, -3.2)
			)
			local bead = addTo(
				ring.inner,
				piece("ProngBead", Vector3.one * 1.6, SPARK, Enum.Material.Neon),
				cf * CFrame.new(0, 0, -5.6)
			)
			bead.Shape = Enum.PartType.Ball
		end
	end

	-- between the two rings: orbs of light chasing each other round, each with a fading tail
	for i = 1, ORBS do
		local a = i / ORBS * 2 * math.pi
		for k, size in ipairs({ 3.4, 2.4, 1.6, 1 }) do
			local b = a - (k - 1) * 0.055
			local at = Vector3.new(math.cos(b) * MID_R, 0, math.sin(b) * MID_R)
			local orb = addTo(
				ring.orbs,
				piece("Orb", Vector3.one * size, if k == 1 then SPARK_HOT else SPARK, Enum.Material.Neon),
				CFrame.new(at)
			)
			orb.Shape = Enum.PartType.Ball
			orb.Transparency = (k - 1) * 0.22
			if k == 1 and i % 2 == 0 then
				local light = Instance.new("PointLight")
				light.Color = SPARK
				light.Range = 26
				light.Brightness = 1.5
				light.Parent = orb
			end
		end
	end
	return ring
end

local function placeRing(ring: Ring, centre: Vector3)
	local base = CFrame.new(centre)
	local cfs = table.create(#ring.parts)
	for i, rel in ipairs(ring.rel) do
		cfs[i] = base * rel
	end
	workspace:BulkMoveTo(ring.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- the orbs run one way round and the inner ring turns slowly the other way
local function placeSpinners(ring: Ring, centre: Vector3, angle: number)
	for _, pair in ipairs({ { ring.orbs, angle } :: { any }, { ring.inner, -angle * 0.35 } }) do
		local list: Spinner = pair[1]
		local base = CFrame.new(centre) * CFrame.Angles(0, pair[2], 0)
		local cfs = table.create(#list.parts)
		for i, rel in ipairs(list.rel) do
			cfs[i] = base * rel
		end
		workspace:BulkMoveTo(list.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- every joint but the root turns into a loose ball socket for a while (works on R15 and R6 bodies)
local function ragdoll(character: Model, seconds: number)
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or character:GetAttribute("CubeRagdoll") then
		return
	end
	character:SetAttribute("CubeRagdoll", true)
	local needsNeck = hum.RequiresNeck
	hum.RequiresNeck = false -- a switched-off neck joint would count as a lost head
	local motors: { Motor6D } = {}
	local made: { Instance } = {}
	for _, m in ipairs(character:GetDescendants()) do
		if m:IsA("Motor6D") and m.Enabled and m.Part0 and m.Part1 and m.Part1.Name ~= "HumanoidRootPart" then
			if m.Part0.Name == "HumanoidRootPart" then
				continue
			end
			local a0 = Instance.new("Attachment")
			a0.Name = "CubeRagdollA"
			a0.CFrame = m.C0
			a0.Parent = m.Part0
			local a1 = Instance.new("Attachment")
			a1.Name = "CubeRagdollB"
			a1.CFrame = m.C1
			a1.Parent = m.Part1
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = "CubeRagdoll"
			socket.Attachment0 = a0
			socket.Attachment1 = a1
			socket.LimitsEnabled = true
			socket.UpperAngle = if m.Name == "Neck" then 35 else 70
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle = -45
			socket.TwistUpperAngle = 45
			socket.Parent = m.Part0
			m.Enabled = false
			table.insert(motors, m)
			table.insert(made, socket)
			table.insert(made, a0)
			table.insert(made, a1)
		end
	end
	task.delay(seconds, function()
		for _, m in ipairs(motors) do
			if m.Parent then
				m.Enabled = true
			end
		end
		for _, inst in ipairs(made) do
			inst:Destroy()
		end
		if hum.Parent then
			hum.RequiresNeck = needsNeck
		end
		if character.Parent then
			character:SetAttribute("CubeRagdoll", nil)
		end
	end)
end

-- ===== the round =====
function SpinningCube.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local centre = Vector3.new(0, floorY + CENTER_ABOVE, 0)
	local low = centre - Vector3.new(0, SUNK, 0)
	local dip = Vector3.new(0, floorY - DIP, 0)
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("SpinningCube")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "SpinningCube"
	folder.Parent = arenas
	local fx = Instance.new("Folder")
	fx.Name = "Effects"
	fx.Parent = folder

	-- ===== the chain rig, the ring and the die =====
	local rig = findRig()
	local nodeDirs: { Vector3 } = {}
	if rig then
		for _, a in ipairs(rig.anchors) do
			table.insert(nodeDirs, horizontal(a).Unit)
		end
	end
	if #nodeDirs == 0 then
		for i = 0, 3 do
			local a = math.rad(45 + i * 90)
			table.insert(nodeDirs, Vector3.new(math.cos(a), 0, math.sin(a)))
		end
	end
	local ring = buildRing(folder, nodeDirs)
	local die = buildDie(folder, low)
	local ringAt = low
	local spinAngle = 0
	placeRing(ring, ringAt)
	placeSpinners(ring, ringAt, spinAngle)
	local chains: Chains? = nil
	local hiddenRig: HiddenRig? = nil
	local rigFolder: Folder? = nil
	local function ringPoints(): { Vector3 }
		local points = table.create(#ring.nodes)
		for i, node in ipairs(ring.nodes) do
			points[i] = ringAt + node
		end
		return points
	end
	-- the chain ends around the scoreboard's hub: together at the hub (spread 0) or as far apart as the ring's
	-- four holds (spread 1)
	local function hubPoints(hub: Vector3, spread: number): { Vector3 }
		local points = table.create(#nodeDirs)
		for i, dir in ipairs(nodeDirs) do
			points[i] = hub + dir * (OUTER_R * spread) + Vector3.new(0, 4.5 * spread, 0)
		end
		return points
	end
	local function layChains(points: { Vector3 })
		local c = chains
		if c then
			layChainsTo(c, points)
		end
	end
	local function chainsToRing()
		layChains(ringPoints())
	end
	local function smooth(t: number): number
		local k = math.clamp(t, 0, 1)
		return k * k * (3 - 2 * k)
	end
	local function glideChains(from: { Vector3 }, to: { Vector3 }, seconds: number)
		if not chains then
			return
		end
		local t0 = os.clock()
		while true do
			local t = (os.clock() - t0) / seconds
			local k = smooth(t)
			local points = table.create(#from)
			for i, p in ipairs(from) do
				points[i] = p:Lerp(to[i], k)
			end
			layChains(points)
			if t >= 1 then
				return
			end
			RunService.Heartbeat:Wait()
		end
	end

	-- the lava in the pit, to the brim
	local pitLava = block(
		folder,
		"PitLava",
		Vector3.new(0.2, PIT_R * 2, PIT_R * 2),
		CFrame.new(0, PIT_LAVA_Y, 0) * CFrame.Angles(0, 0, math.rad(90)),
		LAVA,
		Enum.Material.Neon
	)
	pitLava.Shape = Enum.PartType.Cylinder
	pitLava.CanCollide = false
	pitLava.CanQuery = false
	pitLava.Transparency = 1
	local lavaTop = PIT_LAVA_Y
	local function setPitLava(amount: number)
		lavaTop = PIT_LAVA_Y + (floorY - 0.7 - PIT_LAVA_Y) * amount
		local h = math.max(0.2, lavaTop - PIT_LAVA_Y)
		pitLava.Transparency = if amount > 0.01 then 0 else 1
		pitLava.Size = Vector3.new(h, PIT_R * 2, PIT_R * 2)
		pitLava.CFrame = CFrame.new(0, PIT_LAVA_Y + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end

	-- the ring and the die go up or down together (the die is still anchored), the chains with them
	local function moveRing(from: Vector3, to: Vector3, seconds: number)
		local t0 = os.clock()
		while true do
			local t = math.clamp((os.clock() - t0) / seconds, 0, 1)
			ringAt = from:Lerp(to, t * t * (3 - 2 * t))
			placeRing(ring, ringAt)
			placeSpinners(ring, ringAt, spinAngle)
			if die.model.Parent then
				die.model:PivotTo(CFrame.new(ringAt) * die.model:GetPivot().Rotation)
			end
			chainsToRing()
			if t >= 1 then
				return
			end
			RunService.Heartbeat:Wait()
		end
	end

	-- ===== the lightning that holds the die =====
	local arcs: { BasePart } = {}
	for i = 1, ARCS * ARC_STEPS do
		local p = block(
			fx,
			"Lightning",
			Vector3.new(0.35, 0.35, 1),
			CFrame.new(low),
			if i % 2 == 0 then SPARK else SPARK_HOT,
			Enum.Material.Neon
		)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		table.insert(arcs, p)
	end
	local scale = 1
	local flare = 0 -- 0 = calm, 1 = a reversal: thicker, whiter, wilder
	local function drawLightning(t: number)
		local cfs = table.create(#arcs)
		local reach = SIZE * 0.62 * scale
		local index = 0
		for a = 1, ARCS do
			local angle = a / ARCS * 2 * math.pi + t * 0.5
			local from = ringAt + Vector3.new(math.cos(angle) * (INNER_R - 6), 0, math.sin(angle) * (INNER_R - 6))
			local toward = (ringAt - from).Unit
			local tilt = Vector3.new(0, (math.random() - 0.5) * 1.2, 0)
			local to = ringAt - (toward - tilt).Unit * reach
			local last = from
			for s = 1, ARC_STEPS do
				local k = s / ARC_STEPS
				local point = from:Lerp(to, k)
				if s < ARC_STEPS then
					local wild = 2.2 + 3 * flare
					point += Vector3.new(
						(math.random() - 0.5) * wild,
						(math.random() - 0.5) * wild,
						(math.random() - 0.5) * wild
					)
				end
				index += 1
				local seg = arcs[index]
				local len = (point - last).Magnitude
				local thick = 0.3 + 0.5 * flare + math.random() * 0.2
				seg.Size = Vector3.new(thick, thick, len)
				cfs[index] = CFrame.lookAt((last + point) / 2, point)
				last = point
			end
		end
		workspace:BulkMoveTo(arcs, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		for _, crystal in ipairs(ring.crystals) do
			crystal.Color = SPARK:Lerp(SPARK_HOT, flare)
		end
	end
	local function showLightning(on: boolean)
		for _, p in ipairs(arcs) do
			p.Transparency = if on then 0 else 1
		end
	end
	showLightning(false)

	-- ===== effects =====
	local function thunder(at: Vector3, volume: number)
		local holder = block(fx, "Thunder", Vector3.one, CFrame.new(at), SPARK, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://3149249837"
		sound.Volume = volume
		sound.PlaybackSpeed = 0.55
		sound.RollOffMaxDistance = 500
		sound.Parent = holder
		sound:Play()
		Debris:AddItem(holder, 3)
	end
	local function splash(at: Vector3)
		local holder =
			block(fx, "Splash", Vector3.one, CFrame.new(at.X, lavaTop + 1, at.Z), LAVA, Enum.Material.SmoothPlastic)
		holder.Transparency = 1
		holder.CanCollide = false
		holder.CanQuery = false
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(Color3.fromRGB(255, 170, 50), Color3.fromRGB(150, 40, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(1.8, 0.2)
		e.Lifetime = NumberRange.new(0.6, 1.2)
		e.Speed = NumberRange.new(18, 38)
		e.Acceleration = Vector3.new(0, -60, 0)
		e.SpreadAngle = Vector2.new(35, 35)
		e.EmissionDirection = Enum.NormalId.Top
		e.Rate = 0
		e.Parent = holder
		e:Emit(34)
		Debris:AddItem(holder, 2)
	end
	-- a stone or a post comes off the die and falls into the lava
	local function breakOff(p: BasePart)
		for _, w in ipairs(p:GetChildren()) do
			if w:IsA("WeldConstraint") and w.Part1 == p then
				w:Destroy()
			end
		end
		p.Massless = false
		p.Parent = fx
		local away = p.Position - die.core.Position
		p.AssemblyLinearVelocity = (if away.Magnitude > 0.1 then away.Unit else Vector3.yAxis) * 12
		Debris:AddItem(p, 6)
	end

	-- ===== shoving =====
	local remote = Instance.new("RemoteEvent")
	remote.Name = "SpinningCube"
	remote:SetAttribute("Phase", "Starting")
	remote.Parent = ReplicatedStorage
	local gate = Remotes.gate("SpinningCube")
	local lastShove: { [Player]: number } = {}
	local fallen: { [Player]: boolean } = {}
	local roundOver = false
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		if not gate:check(player, ...) or roundOver or fallen[player] or not ctx.IsAlive(player) then
			return
		end
		if remote:GetAttribute("Phase") ~= "Spin" then
			return
		end
		local now = os.clock()
		if now - (lastShove[player] or 0) < SHOVE_COOLDOWN then
			return
		end
		local root = ctx.GetRoot(player)
		if not root then
			return
		end
		lastShove[player] = now
		local look = root.CFrame.LookVector
		local best: Player? = nil
		local bestD = math.huge
		for _, other in ipairs(ctx.GetAlive()) do
			if other ~= player and not fallen[other] then
				local r = ctx.GetRoot(other)
				if r then
					-- the die's faces tilt, so "in front" is measured in the open, not on the flat
					local d = r.Position - root.Position
					local dist = d.Magnitude
					if dist < SHOVE_RANGE and (dist < 2 or d.Unit:Dot(look) > 0.2) and dist < bestD then
						best, bestD = other, dist
					end
				end
			end
		end
		if best then
			local r = ctx.GetRoot(best)
			if r then
				local d = r.Position - root.Position
				local dir = if d.Magnitude > 0.1 then d.Unit else look
				-- "up" is away from the middle of the die: off the face they are standing on
				local up = (r.Position - die.core.Position).Unit
				local vel = dir * SHOVE_PUSH + up * SHOVE_LIFT
				if TestBots.isBot(best) then
					TestBots.push(best, vel)
				else
					remote:FireClient(best, "Push", vel)
				end
			end
		end
	end)

	local players = ctx.Players :: { Player }
	local n = #players
	local doors = doorInfos()
	local pitOpened = false
	local lightningStep: RBXScriptConnection? = nil
	local winners: { Player } = {}
	local ok, err = pcall(function()
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("Something is stirring under the arena... " .. i)
			task.wait(1)
		end
		-- 1. the floor slides open and the pit fills with lava
		ctx.SetStatus("The floor is opening!")
		pitOpened = true
		setPitOpen(true)
		task.spawn(moveTrapDoors, doors, true, DOOR_TIME)
		local d0 = os.clock()
		while os.clock() - d0 < DOOR_TIME do
			setPitLava(math.clamp((os.clock() - d0) / DOOR_TIME, 0, 1))
			RunService.Heartbeat:Wait()
		end
		setPitLava(1)
		-- 2. the scoreboard rides its chains down into the lava (the real rig is hidden and a copy moves)
		local rigNow = rig
		if rigNow then
			ctx.SetStatus("The scoreboard is going down into the lava!")
			local f = Instance.new("Folder")
			f.Name = "SpinningCubeChains"
			f.Parent = workspace
			rigFolder = f
			chains = buildLongChains(f, rigNow, low + Vector3.new(0, -4, 0))
			local board = rigNow.template:Clone()
			board.Parent = f
			local start = board:GetPivot()
			local from = rigNow.hubRest.Position
			layChains(hubPoints(from, 0))
			hiddenRig = hideRig(rigNow)
			local t0 = os.clock()
			while true do
				local t = math.clamp((os.clock() - t0) / RIG_TIME, 0, 1)
				local hubPos = from:Lerp(dip, smooth(t))
				board:PivotTo(start + (hubPos - from))
				-- on the way down the chains drift apart, out to where the ring's four holds will be
				layChains(hubPoints(hubPos, smooth((t - 0.3) / 0.7)))
				if t >= 1 then
					break
				end
				RunService.Heartbeat:Wait()
			end
			board:Destroy()
			-- under the lava the chains let go of the scoreboard and reach down to the ring
			glideChains(hubPoints(dip, 1), ringPoints(), CHAIN_SWAP)
		end
		-- 3. the chains haul the ring up, with the die held in the middle of it by lightning
		ctx.SetStatus("The chains are hauling something up out of the lava!")
		showLightning(true)
		local started = os.clock()
		local nextArc = 0
		lightningStep = RunService.Heartbeat:Connect(function(dt: number)
			local now = os.clock()
			spinAngle += dt * ORB_SPEED * (1 + 3 * flare)
			placeSpinners(ring, ringAt, spinAngle)
			if now >= nextArc then
				nextArc = now + ARC_EVERY
				drawLightning(now - started)
			end
		end)
		moveRing(low, centre, RISE_TIME)
		thunder(centre, 0.8)
		-- Studio test players keep walking back toward the middle of whichever face is on top
		local spots: { [any]: Vector3 } = {}
		TestBots.setGoal(function(bot: any, pos: Vector3): Vector3?
			local spot = spots[bot]
			if not spot or math.random() < 0.03 then
				local a = math.random() * 2 * math.pi
				spot = Vector3.new(math.cos(a), 0, math.sin(a)) * (2 + math.random() * 7)
				spots[bot] = spot
			end
			bot._stuck = 0
			bot._detourUntil = 0
			local mid = die.core.Position
			local to = Vector3.new(mid.X + spot.X * scale, pos.Y, mid.Z + spot.Z * scale)
			return if horizontal(to - pos).Magnitude > 2 then to else pos
		end)

		-- everyone onto the top face, spread out
		local cols = math.max(1, math.ceil(math.sqrt(n)))
		for i, player in ipairs(players) do
			if ctx.IsAlive(player) then
				local r = (i - 1) // cols
				local c = (i - 1) % cols
				local span = SIZE - 9
				local x = -span / 2 + span * (if cols > 1 then c / (cols - 1) else 0.5)
				local rows = math.max(1, math.ceil(n / cols))
				local z = -span / 2 + span * (if rows > 1 then r / (rows - 1) else 0.5)
				local pos = centre + Vector3.new(x, SIZE / 2 + 3.5, z)
				ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0.01)))
			end
		end
		for i = 3, 1, -1 do
			ctx.SetStatus("The die starts turning in " .. i)
			task.wait(1)
		end
		-- 4. the die is let go: a ball joint holds its middle in place and a motor turns it
		local axle = block(fx, "Axle", Vector3.new(2, 2, 2), CFrame.new(centre), STONE_DARK, Enum.Material.Metal)
		axle.Transparency = 1
		axle.CanCollide = false
		axle.CanQuery = false
		local a0 = Instance.new("Attachment")
		a0.Parent = axle
		local a1 = Instance.new("Attachment")
		a1.Parent = die.core
		local joint = Instance.new("BallSocketConstraint")
		joint.Attachment0 = a0
		joint.Attachment1 = a1
		joint.Parent = die.core
		local motor = Instance.new("AngularVelocity")
		motor.Attachment0 = a1
		motor.RelativeTo = Enum.ActuatorRelativeTo.World
		motor.MaxTorque = 1e13
		motor.AngularVelocity = Vector3.zero
		motor.Parent = die.core
		die.core.Anchored = false
		pcall(function()
			die.core:SetNetworkOwner(nil) -- the server turns it, so it looks the same for everyone
		end)
		remote:SetAttribute("Phase", "Spin")
		local t0 = os.clock()
		local last = t0
		local phase = math.random() * 2 * math.pi
		local dir = 1
		local reverseAt = REVERSE_FIRST
		local reversing: number? = nil -- when the reversal under way began
		local turned = 0 -- radians since the last shrink
		local nextPost, nextStone = POSTS_FROM, CRUMBLE_FROM
		local dropped = 0
		local news, newsUntil = "", 0
		while true do
			local now = os.clock()
			local t = now - t0
			local dt = now - last
			last = now
			if t > ROUND_LIMIT then
				break
			end
			-- a reversal: the lightning flares, the die slows to a stop and rolls back the other way
			local factor = dir
			if not reversing and t >= reverseAt then
				reversing = t
				thunder(centre, 1)
				news, newsUntil = "The lightning flares! The die is turning back!", now + 2.5
			end
			if reversing then
				local k = (t - reversing) / REVERSE_TIME
				if k >= 1 then
					dir = -dir
					factor = dir
					reversing = nil
					reverseAt = t + REVERSE_MIN + math.random() * (REVERSE_MAX - REVERSE_MIN)
					flare = 0
				else
					factor = dir * math.cos(math.pi * k)
					flare = math.sin(math.pi * k)
				end
			end
			local speed = SPIN_START + (SPIN_END - SPIN_START) * math.clamp(t / RAMP_TIME, 0, 1)
			-- the tumble axis lies level and swings slowly round, so the die rolls every way in turn
			local a = phase + AXIS_TURN * t
			motor.AngularVelocity = Vector3.new(math.cos(a), 0, math.sin(a)) * speed * factor
			-- every full turn the die gets a little smaller
			turned += math.abs(speed * factor) * dt
			if turned >= 2 * math.pi and scale > SHRINK_MIN then
				turned -= 2 * math.pi
				scale = math.max(SHRINK_MIN, scale - SHRINK_STEP)
				pcall(function()
					die.model:ScaleTo(scale)
				end)
			end
			-- posts snap off, then stones drop out of the faces
			if t >= nextPost and #die.posts > 0 then
				nextPost = t + POSTS_EVERY
				breakOff(table.remove(die.posts, math.random(1, #die.posts)) :: BasePart)
			end
			if t >= nextStone and dropped < CRUMBLE_MAX and #die.stones > 0 then
				nextStone = t + CRUMBLE_EVERY
				dropped += 1
				local stone = table.remove(die.stones, math.random(1, #die.stones)) :: BasePart
				stone.Color = CHARRED
				breakOff(stone)
			end
			-- who has fallen off, and who has reached the lava
			local left = 0
			local half = SIZE / 2 * scale
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				local out = false
				if root then
					local y = root.Position.Y
					if not fallen[player] and y < centre.Y - half - 9 then
						-- off the die: limp, and in first person, all the way down
						fallen[player] = true
						local character = root.Parent
						if character and character:IsA("Model") then
							ragdoll(character, FALL_TIME)
						end
						if typeof(player) == "Instance" then
							player:SetAttribute("CubeFallUntil", workspace:GetServerTimeNow() + FALL_TIME)
						end
					end
					if y < lavaTop + 3 or (fallen[player] and y < floorY + 6) then
						out = true
						splash(root.Position)
						news, newsUntil = player.Name .. " fell into the lava!", now + 2
						if typeof(player) == "Instance" then
							player:SetAttribute("CubeFallUntil", 0)
						end
						ctx.Eliminate(player)
					end
				end
				if not out then
					left += 1
				end
			end
			local need = if (ctx.StartCount or n) >= 2 then 2 else 1
			if left < need then
				break
			end
			local msg = if now < newsUntil then news else "Keep your feet! Left click shoves!"
			ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_LIMIT - t))))
			task.wait(0.1)
		end
		motor.AngularVelocity = Vector3.zero
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end)
	roundOver = true
	remote:SetAttribute("Phase", "Over")
	if not ok then
		warn("Spinning Cube error: " .. tostring(err))
	end
	for _, player in ipairs(players) do
		if typeof(player) == "Instance" then
			player:SetAttribute("CubeFallUntil", 0)
		end
	end

	-- after everyone has been moved out: the ring sinks back into the lava with the die, the scoreboard rides
	-- back up to its place, the lava drains and the doors close
	task.delay(0.5, function()
		local reset, resetErr = pcall(function()
			die.core.Anchored = true
			flare = 0
			moveRing(ringAt, low, 4)
			if lightningStep then
				lightningStep:Disconnect()
			end
			showLightning(false)
			local rigNow = rig
			local f = rigFolder
			if rigNow and f and hiddenRig then
				local board = rigNow.template:Clone()
				local start = board:GetPivot()
				local rest = rigNow.hubRest.Position
				board:PivotTo(start + (dip - rest))
				board.Parent = f
				glideChains(ringPoints(), hubPoints(dip, 1), 1)
				local t0 = os.clock()
				while true do
					local t = math.clamp((os.clock() - t0) / 3.5, 0, 1)
					local hubPos = dip:Lerp(rest, smooth(t))
					board:PivotTo(start + (hubPos - rest))
					layChains(hubPoints(hubPos, 1 - smooth(t / 0.7)))
					if t >= 1 then
						break
					end
					RunService.Heartbeat:Wait()
				end
			end
		end)
		if not reset then
			warn("Spinning Cube cleanup error: " .. tostring(resetErr))
		end
		if lightningStep then
			lightningStep:Disconnect()
		end
		if hiddenRig then
			hiddenRig.restore()
		end
		if rigFolder then
			rigFolder:Destroy()
		end
		remote:Destroy()
		if pitOpened then
			task.spawn(function()
				local d0 = os.clock()
				while os.clock() - d0 < 3.5 do
					setPitLava(1 - (os.clock() - d0) / 3.5)
					RunService.Heartbeat:Wait()
				end
				folder:Destroy()
			end)
			moveTrapDoors(doors, false, 3.5)
			setPitOpen(false)
		else
			folder:Destroy()
		end
	end)
	return winners
end

return SpinningCube
