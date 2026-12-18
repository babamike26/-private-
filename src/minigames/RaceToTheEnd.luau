--!strict
-- RaceToTheEnd (ModuleScript in ServerStorage > MiniGames)
-- An obby round the open lava pit. The pit doors slide apart (like Lava Rising) and a ring of Roman pillars
-- rises out of the lava. Run the ring counter-clockwise from the pier in front of the Emperor's Box: plain
-- pillars, a stair up, pillars that pump up and down, a stair down, broken lintels and column stumps, the
-- maze (a block of pillars where only a random path holds and the rest collapse), big pistons, then the grand stair to the round temple in the middle of the pit. First to the golden pad wins;
-- at the time limit the player furthest along wins.
-- Falling off, or stepping on the arena sand outside the start, sends you back to your last landing
-- (the wide platforms with braziers are checkpoints).
-- Everything is built for 20 players: pillar tops are 16 studs across, stairs and landings 18 to 20 wide.
-- Server-only; no client script. Test it with ForceGame = "RaceToTheEnd".

local RunService = game:GetService("RunService")

local Race = {}
Race.Name = "Race to the End"
Race.Description =
	"Pillars rise from the lava pit! Run the ring, ride the moving pillars and climb to the temple. Fall and you go back to your last landing."

local TIME_LIMIT = 180
local PIT_R = 109 -- the pit under the pit doors
local PIT_BOTTOM = -46 -- the pillars stand in the lava (surface at -40)
local LAVA_Y = -40
local RING_R = 80 -- centre line of the course
local STEP_DEG = 15 -- one station every 15 degrees (21 studs)
local START_DEG = 90 -- the pier: the +Z side, in front of the Emperor's Box
local CAP = 16 -- pillar top, studs across
local PERIOD = 5 -- seconds for a moving pillar to go up and down once
local RISE = 96 -- the course waits this far down in the pit and rises once the doors are open
local TEMPLE_R = 24
local TEMPLE_UP = 52 -- temple floor above the sand
local TERRACE_R = 40 -- the tower's lower level: a round terrace the grand stair lands on
local TERRACE_UP = 38
local SPIRAL_FROM, SPIRAL_SWEEP = 25, 150 -- the second stair winds round the tower from the terrace to the temple (degrees past the grand stair)
local PAD_R = 7
local GRID_ROWS = 5
local GRID_ROW_DEG = 8.24 -- 11.5 studs between rows
local GRID_COL = 10.5 -- studs between the three columns
local GRID_CAP = 8.5
local COLLAPSE_DROP = 70

local MARBLE = Color3.fromRGB(236, 231, 221)
local STONE = Color3.fromRGB(205, 195, 175)
local GOLD = Color3.fromRGB(212, 175, 55)
local RED = Color3.fromRGB(150, 24, 28)
local BRONZE = Color3.fromRGB(150, 105, 50)
local TERRACOTTA = Color3.fromRGB(168, 82, 52)
local LAPIS = Color3.fromRGB(46, 84, 140)
local PURPLE = Color3.fromRGB(98, 48, 110)
local DARK = Color3.fromRGB(88, 76, 66)
local UP = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder upright

-- station k (1..19) sits at START_DEG + k * STEP_DEG. height = top above the sand.
type Station = {
	kind: "pillar" | "stairs" | "landing" | "moving" | "beams" | "stumps" | "grid" | "gridside",
	height: number,
	to: number?,
	amp: number?,
	phase: number?,
}
local STATIONS: { Station } = {
	-- level 1: off the pier and up the first stair
	{ kind = "pillar", height = 0 },
	{ kind = "pillar", height = 2 },
	{ kind = "pillar", height = 4 },
	{ kind = "stairs", height = 4, to = 11 },
	{ kind = "landing", height = 11 },
	{ kind = "moving", height = 11, amp = 3, phase = 0 },
	{ kind = "moving", height = 11, amp = 4, phase = math.pi },
	{ kind = "moving", height = 11, amp = 4, phase = 0 },
	{ kind = "landing", height = 12 },
	-- level 2: the second stair, the broken lintels and stumps, then the maze
	{ kind = "stairs", height = 12, to = 19 },
	{ kind = "beams", height = 19 },
	{ kind = "stumps", height = 19 },
	{ kind = "landing", height = 19 },
	-- the maze: three stations wide. Only one pillar in each row holds; the others collapse under you.
	{ kind = "gridside", height = 20 },
	{ kind = "grid", height = 20 },
	{ kind = "gridside", height = 20 },
	{ kind = "landing", height = 20 },
	-- level 3: the third stair, then the pistons carry on upward
	{ kind = "stairs", height = 20, to = 27 },
	{ kind = "moving", height = 28, amp = 5, phase = 0 },
	{ kind = "moving", height = 29, amp = 5, phase = math.pi },
	{ kind = "moving", height = 30, amp = 5, phase = 0 },
	{ kind = "landing", height = 30 },
}
local LAST = #STATIONS -- the grand stair leaves from here
local STAIR_INDEX, TERRACE_INDEX, TEMPLE_INDEX = LAST + 1, LAST + 2, LAST + 3

local function polar(deg: number, r: number, y: number): Vector3
	local a = math.rad(deg)
	return Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
end

-- at (deg, r, y): X runs outward, Z runs along the course (counter-clockwise)
local function frame(deg: number, r: number, y: number): CFrame
	local a = math.rad(deg)
	local pos = Vector3.new(math.cos(a) * r, y, math.sin(a) * r)
	return CFrame.lookAt(pos, pos - Vector3.new(-math.sin(a), 0, math.cos(a)))
end

local function getFloor(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

function Race.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("RaceArena")
	if old then
		old:Destroy()
	end
	local arena = Instance.new("Model")
	arena.Name = "RaceArena"
	arena.Parent = arenas

	-- ===== the pit doors (same opening as Lava Rising) =====
	local floor = getFloor()
	local doors: { Model } = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	local function placeDoors(amount: number)
		for _, door in ipairs(doors) do
			local closed = door:GetAttribute("ClosedPivot") :: CFrame
			local dir = (door:GetAttribute("SlideX") :: number?) or 1
			local dist = (door:GetAttribute("SlideDist") :: number?) or 113
			local drop = math.min(1, amount * 3) * 3.2
			local slide = math.max(0, (amount - 1 / 3) * 1.5) * dist
			door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
		end
	end
	local function moveDoors(from: number, to: number, seconds: number)
		local steps = math.max(1, math.floor(seconds * 30))
		for i = 1, steps do
			local t = i / steps
			placeDoors(from + (to - from) * t * t * (3 - 2 * t))
			task.wait(1 / 30)
		end
	end
	local function setPitOpen(on: boolean)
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
	-- sand patterns lying over the pit would hang in the air: hidden for the round
	local hidden: { { inst: BasePart, transparency: number } } = {}
	local decor = floor and floor.Parent and (floor.Parent :: Instance):FindFirstChild("FloorDecor")
	local patterns = decor and decor:FindFirstChild("SandPatterns")
	if patterns then
		for _, d in ipairs(patterns:GetDescendants()) do
			if d:IsA("BasePart") and Vector3.new(d.Position.X, 0, d.Position.Z).Magnitude < PIT_R + 2 then
				table.insert(hidden, { inst = d, transparency = d.Transparency })
				d.Transparency = 1
			end
		end
	end

	-- ===== building =====
	local course = Instance.new("Model")
	course.Name = "Course"
	course.Parent = arena
	local allParts: { BasePart } = {}
	local allBase: { CFrame } = {}
	type Mover = { parts: { BasePart }, base: { CFrame }, amp: number, phase: number }
	local movers: { Mover } = {}
	local collect: { BasePart }? = nil -- while set, new parts are also added to this list

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if shape then
			p.Shape = shape
		end
		p.Parent = course
		table.insert(allParts, p)
		table.insert(allBase, cf)
		if collect then
			table.insert(collect, p)
		end
		return p
	end
	local function drum(name: string, at: Vector3, radius: number, y0: number, y1: number, color: Color3, mat: Enum.Material): Part
		return part(
			name,
			Vector3.new(y1 - y0, radius * 2, radius * 2),
			CFrame.new(at.X, (y0 + y1) / 2, at.Z) * UP,
			color,
			mat,
			Enum.PartType.Cylinder
		)
	end
	-- a trap pillar of the maze drops into the lava the moment someone lands on it, and stays down
	type Trap = { parts: { BasePart }, fallen: boolean }
	local racing = false
	local function collapse(trap: Trap)
		if trap.fallen then
			return
		end
		trap.fallen = true
		local from: { CFrame } = {}
		local to: { CFrame } = {}
		for i, p in ipairs(trap.parts) do
			p.CanCollide = false
			from[i] = p.CFrame
			to[i] = p.CFrame + Vector3.new(0, -COLLAPSE_DROP, 0)
			local index = table.find(allParts, p)
			if index then
				allBase[index] = to[i] -- so the end-of-round sink does not bring it back up
			end
		end
		task.spawn(function()
			local steps = 24
			for n = 1, steps do
				if not course.Parent then
					return
				end
				local t = n / steps
				local cfs = table.create(#from) :: { CFrame }
				for i, cf in ipairs(from) do
					cfs[i] = cf:Lerp(to[i], t * t) * CFrame.Angles(math.rad(6 * t), 0, math.rad(4 * t))
				end
				workspace:BulkMoveTo(trap.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
				task.wait(1 / 30)
			end
			workspace:BulkMoveTo(trap.parts, to, Enum.BulkMoveMode.FireCFrameChanged)
		end)
	end

	-- a Roman pillar standing in the lava: shaft, a round cushion, and a square top to stand on
	local accent = TERRACOTTA -- the colour of the level being built
	local function deco(p: BasePart): BasePart
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		return p
	end
	local function pillar(deg: number, r: number, top: number, cap: number, trim: Color3?)
		local at = polar(deg, r, 0)
		drum("Shaft", at, cap * 0.31, PIT_BOTTOM, top - 3.4, MARBLE, Enum.Material.Marble)
		drum("Neck", at, cap * 0.35, top - 3.4, top - 2.6, GOLD, Enum.Material.Metal)
		drum("Cushion", at, cap * 0.42, top - 2.6, top - 1.4, trim or STONE, if trim then Enum.Material.Metal else Enum.Material.Limestone)
		part("Top", Vector3.new(cap, 1.4, cap), frame(deg, r, top - 0.7), MARBLE, Enum.Material.Marble)
		-- a mosaic panel set into the top, and bands round the shaft
		deco(part("Mosaic", Vector3.new(cap - 2.4, 0.12, cap - 2.4), frame(deg, r, top + 0.04), accent, Enum.Material.Slate))
		deco(part("MosaicInner", Vector3.new(cap - 5, 0.12, cap - 5), frame(deg, r, top + 0.07), MARBLE, Enum.Material.Marble))
		if cap >= 8 then
			deco(drum("MosaicDisc", Vector3.new(at.X, 0, at.Z), cap * 0.13, top + 0.08, top + 0.2, GOLD, Enum.Material.Metal))
			drum("ShaftBand", at, cap * 0.34, top - 13, top - 12, STONE, Enum.Material.Limestone)
			drum("ShaftBand", at, cap * 0.34, top - 25, top - 24, STONE, Enum.Material.Limestone)
		end
		if trim then
			-- moving pillars carry a glowing band so they read as different
			local band = drum("GlowBand", at, cap * 0.33, top - 6, top - 5.4, Color3.fromRGB(255, 150, 60), Enum.Material.Neon)
			deco(band)
		end
	end
	local function brazier(at: Vector3)
		drum("BrazierStand", at, 0.6, at.Y, at.Y + 3.2, BRONZE, Enum.Material.Metal)
		local bowl = drum("BrazierBowl", at, 1.6, at.Y + 3.2, at.Y + 4.2, BRONZE, Enum.Material.Metal)
		local fire = Instance.new("Fire")
		fire.Heat = 9
		fire.Size = 6
		fire.Parent = bowl
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 110)
		light.Range = 28
		light.Parent = bowl
	end
	-- a wide checkpoint platform on four pillars, with gold trim and two braziers
	local function landing(deg: number, top: number)
		for _, dr in ipairs({ -5.5, 5.5 }) do
			for _, dd in ipairs({ -3.6, 3.6 }) do
				local at = polar(deg + dd, RING_R + dr, 0)
				drum("Shaft", at, 2.6, PIT_BOTTOM, top - 2.2, MARBLE, Enum.Material.Marble)
			end
		end
		part("LandingTrim", Vector3.new(19.6, 1, 21.6), frame(deg, RING_R, top - 1.7), GOLD, Enum.Material.Metal)
		part("Landing", Vector3.new(18, 1.4, 20), frame(deg, RING_R, top - 0.7), MARBLE, Enum.Material.Marble)
		deco(part("Mosaic", Vector3.new(14.5, 0.12, 16.5), frame(deg, RING_R, top + 0.04), accent, Enum.Material.Slate))
		deco(part("MosaicInner", Vector3.new(11.5, 0.12, 13.5), frame(deg, RING_R, top + 0.07), MARBLE, Enum.Material.Marble))
		deco(part("MosaicCore", Vector3.new(4, 0.12, 4), frame(deg, RING_R, top + 0.1) * CFrame.Angles(0, math.rad(45), 0), GOLD, Enum.Material.Metal))
		for _, dr in ipairs({ -7.4, 7.4 }) do
			brazier(polar(deg, RING_R + dr, top))
		end
		-- a post with a gold orb on each corner, and two tall standards on the outer side
		local cf = frame(deg, RING_R, top)
		for _, x in ipairs({ -8.3, 8.3 }) do
			for _, z in ipairs({ -9.3, 9.3 }) do
				local at = (cf * CFrame.new(x, 0, z)).Position
				drum("CornerPost", at, 0.6, top, top + 2.6, MARBLE, Enum.Material.Marble)
				deco(part("CornerOrb", Vector3.new(1.7, 1.7, 1.7), CFrame.new(at.X, top + 3.3, at.Z), GOLD, Enum.Material.Metal, Enum.PartType.Ball))
				if x > 0 then
					drum("Standard", at, 0.35, top + 4, top + 17, BRONZE, Enum.Material.Metal)
					deco(part("StandardBar", Vector3.new(0.4, 0.4, 3.6), cf * CFrame.new(x, 16.4, z), GOLD, Enum.Material.Metal))
					deco(part("StandardCloth", Vector3.new(0.2, 7, 3.2), cf * CFrame.new(x, 12.6, z), RED, Enum.Material.Fabric))
					deco(part("StandardEagle", Vector3.new(1.6, 1.6, 1.6), CFrame.new(at.X, top + 17.8, at.Z), GOLD, Enum.Material.Metal, Enum.PartType.Ball))
				end
			end
		end
	end
	-- a flight of steps from one height to another, across one station (along the course) or along a
	-- straight line (the grand stair). Each step is a solid block down to a pier.
	local function flight(from: Vector3, to: Vector3, width: number, steps: number)
		local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		local dir = flat.Unit
		local tread = flat.Magnitude / steps
		local rise = (to.Y - from.Y) / steps
		for i = 1, steps do
			local mid = from + dir * (tread * (i - 0.5))
			local top = from.Y + rise * (if rise > 0 then i else i - 1)
			local cf = CFrame.lookAt(Vector3.new(mid.X, top - 2, mid.Z), Vector3.new(mid.X, top - 2, mid.Z) + dir)
			part("Step", Vector3.new(width, 4, tread), cf, MARBLE, Enum.Material.Marble)
			-- a low wall each side with a gold rail, and a coloured runner down the middle
			for _, side in ipairs({ -1, 1 }) do
				part("StairWall", Vector3.new(1.2, 2.6, tread), cf * CFrame.new(side * (width / 2 - 0.6), 3.3, 0), STONE, Enum.Material.Limestone)
				deco(part("StairRail", Vector3.new(1.5, 0.4, tread), cf * CFrame.new(side * (width / 2 - 0.6), 4.8, 0), GOLD, Enum.Material.Metal))
			end
			deco(part("Runner", Vector3.new(width - 9, 0.1, tread), cf * CFrame.new(0, 2.04, 0), accent, Enum.Material.Fabric))
		end
		-- piers under the two ends and the middle
		for _, f in ipairs({ 0.12, 0.5, 0.88 }) do
			local at = from + flat * f
			local top = from.Y + (to.Y - from.Y) * f - 3
			part(
				"Pier",
				Vector3.new(width - 3, top - PIT_BOTTOM, 4),
				CFrame.lookAt(Vector3.new(at.X, (top + PIT_BOTTOM) / 2, at.Z), Vector3.new(at.X, (top + PIT_BOTTOM) / 2, at.Z) + dir),
				STONE,
				Enum.Material.Limestone
			)
		end
	end

	-- the pier from the rim to the ring, flush with the sand
	local pierOut = PIT_R - 0.4 -- stops just short of the sand, and sits a hair above it, so the two never share a face
	local pierLen = pierOut - (RING_R - 9)
	part("Pier", Vector3.new(pierLen, 1.4, 18), frame(START_DEG, (pierOut + RING_R - 9) / 2, floorY - 0.62), MARBLE, Enum.Material.Marble)
	part("PierTrim", Vector3.new(pierLen - 0.6, 0.8, 19.4), frame(START_DEG, (pierOut + RING_R - 9) / 2, floorY - 1.7), GOLD, Enum.Material.Metal)
	for _, r in ipairs({ RING_R - 4, RING_R + 14 }) do
		for _, dd in ipairs({ -4, 4 }) do
			drum("Shaft", polar(START_DEG + dd * 80 / r, r, 0), 2.4, PIT_BOTTOM, floorY - 2, MARBLE, Enum.Material.Marble)
		end
	end

	-- low posts with orbs down both sides of the pier
	for _, side in ipairs({ -1, 1 }) do
		for n = 0, 3 do
			local at = (frame(START_DEG, RING_R - 6 + n * 11, floorY) * CFrame.new(0, 0, side * 8.2)).Position
			drum("PierPost", at, 0.6, floorY, floorY + 2.6, MARBLE, Enum.Material.Marble)
			deco(part("PierOrb", Vector3.new(1.7, 1.7, 1.7), CFrame.new(at.X, floorY + 3.3, at.Z), GOLD, Enum.Material.Metal, Enum.PartType.Ball))
		end
	end

	for k, st in ipairs(STATIONS) do
		local deg = START_DEG + k * STEP_DEG
		local top = floorY + st.height
		accent = if k <= 9 then TERRACOTTA elseif k <= 17 then LAPIS else PURPLE
		if st.kind == "pillar" then
			pillar(deg, RING_R, top, CAP)
		elseif st.kind == "moving" then
			local parts: { BasePart } = {}
			collect = parts
			pillar(deg, RING_R, top, CAP, GOLD)
			collect = nil
			local base: { CFrame } = {}
			for _, p in ipairs(parts) do
				table.insert(base, p.CFrame)
			end
			table.insert(movers, { parts = parts, base = base, amp = st.amp or 3, phase = st.phase or 0 })
		elseif st.kind == "landing" then
			landing(deg, top)
		elseif st.kind == "stairs" then
			local half = STEP_DEG / 2 - 1.2
			local a, b = polar(deg - half, RING_R, top), polar(deg + half, RING_R, floorY + (st.to or st.height))
			flight(a, b, 18, 8)
		elseif st.kind == "beams" then
			-- two broken lintels side by side, each on two short pillars
			for _, dr in ipairs({ -5, 5 }) do
				part("Lintel", Vector3.new(5.5, 1.6, 20), frame(deg, RING_R + dr, top - 0.8), STONE, Enum.Material.Limestone)
				for _, dd in ipairs({ -5, 5 }) do
					drum("Shaft", polar(deg + dd, RING_R + dr, 0), 2, PIT_BOTTOM, top - 1.6, MARBLE, Enum.Material.Marble)
				end
			end
		elseif st.kind == "grid" then
			-- five rows of three pillars. One pillar per row holds; the safe one moves at most one column
			-- from row to row, and the path is drawn afresh every round.
			local safe = math.random(1, 3)
			for row = 1, GRID_ROWS do
				for col = 1, 3 do
					local parts: { BasePart } = {}
					collect = parts
					pillar(deg + (row - (GRID_ROWS + 1) / 2) * GRID_ROW_DEG, RING_R + (col - 2) * GRID_COL, top, GRID_CAP)
					collect = nil
					if col ~= safe then
						local trap: Trap = { parts = parts, fallen = false }
						for _, p in ipairs(parts) do
							if p.Name == "Top" then
								p.Touched:Connect(function(hit)
									local model = hit.Parent
									if racing and model and model:FindFirstChildOfClass("Humanoid") then
										collapse(trap)
									end
								end)
							end
						end
					end
				end
				safe = math.clamp(safe + math.random(-1, 1), 1, 3)
			end
		elseif st.kind == "stumps" then
			-- column stumps in two rows, zigzag
			for i, dd in ipairs({ -4.7, 0, 4.7 }) do
				for row, dr in ipairs({ -5.5, 5.5 }) do
					local shift = if (i + row) % 2 == 0 then 1.6 else -1.6
					pillar(deg + dd, RING_R + dr + shift, top + (if i == 2 then 1.2 else 0), 6)
				end
			end
		end
	end

	-- the tower has two levels. The grand stair climbs from the last landing to a round terrace; a second
	-- stair winds round the tower from the terrace up to the temple.
	local lastDeg = START_DEG + LAST * STEP_DEG
	local centre = Vector3.new(0, 0, 0)
	local terraceTop = floorY + TERRACE_UP
	local templeTop = floorY + TEMPLE_UP
	local stairFrom = polar(lastDeg, RING_R - 9.15, floorY + STATIONS[LAST].height)
	local stairTo = polar(lastDeg, TERRACE_R + 0.15, terraceTop)
	flight(stairFrom, stairTo, 18, 11)
	drum("TowerBase", centre, TERRACE_R - 4, PIT_BOTTOM, terraceTop - 2.4, STONE, Enum.Material.Limestone)
	drum("TerraceTrim", centre, TERRACE_R + 0.8, terraceTop - 2.4, terraceTop - 1.4, GOLD, Enum.Material.Metal)
	drum("Terrace", centre, TERRACE_R, terraceTop - 1.4, terraceTop, MARBLE, Enum.Material.Marble)
	drum("TowerDrum", centre, TEMPLE_R + 0.4, terraceTop, templeTop - 2.4, STONE, Enum.Material.Limestone)
	-- the lower tower: pilasters all round, two gold bands, dark arched niches between the pilasters
	drum("TowerBand", centre, TERRACE_R - 3.5, terraceTop - 9, terraceTop - 8, GOLD, Enum.Material.Metal)
	drum("TowerBand", centre, TERRACE_R - 3.5, floorY + 6, floorY + 7, GOLD, Enum.Material.Metal)
	for n = 0, 23 do
		local deg = n * 15
		local baseY = floorY - 30
		deco(part(
			"Pilaster",
			Vector3.new(1.4, terraceTop - 2.4 - baseY, 2.6),
			frame(deg, TERRACE_R - 3.6, (terraceTop - 2.4 + baseY) / 2),
			MARBLE,
			Enum.Material.Marble
		))
		deco(part("PilasterCap", Vector3.new(2, 1.2, 3.4), frame(deg, TERRACE_R - 3.4, terraceTop - 3.4), GOLD, Enum.Material.Metal))
		deco(part("Niche", Vector3.new(0.6, 14, 5), frame(deg + 7.5, TERRACE_R - 3.9, terraceTop - 18), DARK, Enum.Material.Slate))
		deco(part(
			"NicheArch",
			Vector3.new(0.6, 5, 5),
			frame(deg + 7.5, TERRACE_R - 3.9, terraceTop - 11),
			DARK,
			Enum.Material.Slate,
			Enum.PartType.Cylinder
		))
	end
	-- the terrace: a mosaic ring and a balustrade all round, open where the grand stair arrives
	deco(drum("TerraceMosaic", centre, TERRACE_R - 1.5, terraceTop + 0.02, terraceTop + 0.1, PURPLE, Enum.Material.Slate))
	deco(drum("TerraceMosaicInner", centre, TERRACE_R - 3, terraceTop + 0.02, terraceTop + 0.14, MARBLE, Enum.Material.Marble))
	for n = 0, 35 do
		local deg = lastDeg + n * 10
		local away = math.abs((deg - lastDeg + 180) % 360 - 180)
		if away > 16 then
			local at = polar(deg, TERRACE_R - 0.9, 0)
			drum("Baluster", at, 0.55, terraceTop, terraceTop + 2.8, MARBLE, Enum.Material.Marble)
			local awayNext = math.abs((deg + 10 - lastDeg + 180) % 360 - 180)
			if awayNext > 16 then
				part("TerraceRail", Vector3.new(0.9, 0.6, 7.2), frame(deg + 5, TERRACE_R - 0.9, terraceTop + 3.1), GOLD, Enum.Material.Metal)
			end
		end
	end
	-- the upper tower: pilasters on the side the winding stair does not cover
	for n = 0, 6 do
		local deg = lastDeg + SPIRAL_FROM + SPIRAL_SWEEP + 22 + n * 26
		deco(part(
			"Pilaster",
			Vector3.new(1.2, templeTop - 2.4 - terraceTop, 2.2),
			frame(deg, TEMPLE_R + 0.7, (templeTop - 2.4 + terraceTop) / 2),
			MARBLE,
			Enum.Material.Marble
		))
		deco(part("Niche", Vector3.new(0.5, 8, 4), frame(deg + 13, TEMPLE_R + 0.5, terraceTop + 5.5), DARK, Enum.Material.Slate))
	end
	for _, dd in ipairs({ -16, 16 }) do
		brazier(polar(lastDeg + dd, TERRACE_R - 3, terraceTop))
	end
	local SPIRAL_STEPS = 20
	local spiralIn, spiralOut = TEMPLE_R + 0.6, TERRACE_R - 2.5
	local spiralEnd = lastDeg + SPIRAL_FROM + SPIRAL_SWEEP
	for n = 1, SPIRAL_STEPS do
		local deg = lastDeg + SPIRAL_FROM + (n - 0.5) / SPIRAL_STEPS * SPIRAL_SWEEP
		local top = terraceTop + (templeTop - terraceTop) * n / SPIRAL_STEPS
		local tread = math.rad(SPIRAL_SWEEP / SPIRAL_STEPS) * spiralOut + 0.3
		part(
			"SpiralStep",
			Vector3.new(spiralOut - spiralIn, top - terraceTop, tread),
			frame(deg, (spiralIn + spiralOut) / 2, (top + terraceTop) / 2),
			MARBLE,
			Enum.Material.Marble
		)
		part("SpiralWall", Vector3.new(1.2, 2.8, tread), frame(deg, spiralOut - 0.6, top + 1.4), STONE, Enum.Material.Limestone)
		deco(part("SpiralRail", Vector3.new(1.5, 0.4, tread), frame(deg, spiralOut - 0.6, top + 3), GOLD, Enum.Material.Metal))
		deco(part("Runner", Vector3.new(5, 0.1, tread - 0.4), frame(deg, (spiralIn + spiralOut) / 2 - 0.4, top + 0.04), PURPLE, Enum.Material.Fabric))
	end

	-- the head of the winding stair: a broad threshold that carries the last step into the temple floor (a hair
	-- lower than the floor, so the two never share a face), with a gilded post each side of the way in
	part(
		"Threshold",
		Vector3.new(spiralOut - TEMPLE_R + 1.2, 2.4, 11),
		frame(spiralEnd + 9.5, (spiralOut + TEMPLE_R - 1.2) / 2, templeTop - 0.04 - 1.2),
		MARBLE,
		Enum.Material.Marble
	)
	part(
		"ThresholdTrim",
		Vector3.new(spiralOut - TEMPLE_R + 2, 1, 12),
		frame(spiralEnd + 9.5, (spiralOut + TEMPLE_R - 1.2) / 2 + 0.4, templeTop - 2.9),
		GOLD,
		Enum.Material.Metal
	)
	drum("ThresholdPier", polar(spiralEnd + 9.5, (spiralOut + TEMPLE_R) / 2 + 2, 0), 3.2, terraceTop, templeTop - 3.4, STONE, Enum.Material.Limestone)
	for _, dd in ipairs({ -2, 18 }) do
		local at = polar(spiralEnd + dd, TEMPLE_R + 1.6, 0)
		drum("EntryPost", at, 1, templeTop, templeTop + 6, MARBLE, Enum.Material.Marble)
		local orb = part("EntryOrb", Vector3.new(2.6, 2.6, 2.6), CFrame.new(at.X, templeTop + 7.2, at.Z), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		orb.CanCollide = false
	end

	-- the temple: a round podium on the tower, a ring of columns, a gilded roof and the golden pad
	drum("TempleTrim", centre, TEMPLE_R + 0.8, templeTop - 2.4, templeTop - 1.4, GOLD, Enum.Material.Metal)
	drum("TempleFloor", centre, TEMPLE_R, templeTop - 1.4, templeTop, MARBLE, Enum.Material.Marble)
	local openDeg = spiralEnd + 9.5 -- no columns where the stair arrives
	for i = 0, 11 do
		local deg = i * 30 + 15
		local away = math.abs((deg - openDeg + 180) % 360 - 180)
		if away > 24 then
			local at = polar(deg, TEMPLE_R - 3, 0)
			drum("ColumnBase", at, 1.9, templeTop, templeTop + 0.8, MARBLE, Enum.Material.Marble)
			drum("Column", at, 1.4, templeTop + 0.8, templeTop + 15, MARBLE, Enum.Material.Marble)
			drum("ColumnCap", at, 1.9, templeTop + 15, templeTop + 16, GOLD, Enum.Material.Metal)
		end
	end
	drum("Entablature", centre, TEMPLE_R - 0.6, templeTop + 16, templeTop + 18.2, MARBLE, Enum.Material.Marble)
	drum("Cornice", centre, TEMPLE_R + 0.4, templeTop + 18.2, templeTop + 19, GOLD, Enum.Material.Metal)
	drum("Roof1", centre, TEMPLE_R - 4, templeTop + 19, templeTop + 21, RED, Enum.Material.Slate)
	drum("Roof2", centre, TEMPLE_R - 11, templeTop + 21, templeTop + 23, RED, Enum.Material.Slate)
	local finial = part("Finial", Vector3.new(4, 4, 4), CFrame.new(0, templeTop + 25, 0), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
	finial.CanCollide = false
	local pad = drum("FinishPad", centre, PAD_R, templeTop, templeTop + 0.3, Color3.fromRGB(255, 215, 0), Enum.Material.Neon)
	pad.CanCollide = false
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 220, 120)
	glow.Range = 40
	glow.Brightness = 2
	glow.Parent = pad
	for _, deg in ipairs({ 45, 135, 225, 315 }) do
		brazier(polar(deg, 12, templeTop))
	end
	-- rings in the floor round the pad, gold dust rising from it, orbs along the cornice and a spire
	deco(drum("FloorRing", centre, PAD_R + 4.5, templeTop + 0.02, templeTop + 0.08, RED, Enum.Material.Slate))
	deco(drum("FloorRingInner", centre, PAD_R + 3, templeTop + 0.02, templeTop + 0.12, MARBLE, Enum.Material.Marble))
	deco(drum("FloorRingGold", centre, PAD_R + 1, templeTop + 0.02, templeTop + 0.16, GOLD, Enum.Material.Metal))
	local dust = Instance.new("ParticleEmitter")
	dust.Rate = 14
	dust.Lifetime = NumberRange.new(2, 3)
	dust.Speed = NumberRange.new(2, 4)
	dust.SpreadAngle = Vector2.new(25, 25)
	dust.EmissionDirection = Enum.NormalId.Right -- the pad is a cylinder on its side: Right points up
	dust.LightEmission = 1
	dust.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120))
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	dust.Parent = pad
	for n = 0, 11 do
		local at = polar(n * 30, TEMPLE_R - 0.6, 0)
		deco(part("CorniceOrb", Vector3.new(2, 2, 2), CFrame.new(at.X, templeTop + 20, at.Z), GOLD, Enum.Material.Metal, Enum.PartType.Ball))
	end
	deco(drum("Spire", centre, 0.5, templeTop + 26.5, templeTop + 33, GOLD, Enum.Material.Metal))
	deco(part("SpireOrb", Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, templeTop + 34, 0), GOLD, Enum.Material.Metal, Enum.PartType.Ball))
	-- embers rising out of the lava round the pit
	for n = 0, 9 do
		local ember = deco(part("Embers", Vector3.new(10, 0.4, 10), CFrame.new(polar(n * 36 + 10, if n % 2 == 0 then 58 else 100, LAVA_Y + 2)), DARK, Enum.Material.Slate))
		ember.Transparency = 1
		local sparks = Instance.new("ParticleEmitter")
		sparks.Rate = 7
		sparks.Lifetime = NumberRange.new(4, 6)
		sparks.Speed = NumberRange.new(6, 11)
		sparks.SpreadAngle = Vector2.new(18, 18)
		sparks.LightEmission = 1
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 150, 50))
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
		sparks.Parent = ember
	end

	-- the start: a triumphal gate on the sand at the head of the pier, and a barrier until GO. The gate rises
	-- out of the ground with the course and sinks again at the end.
	local gate = Instance.new("Model")
	gate.Name = "StartGate"
	gate.Parent = arena
	local gateParts: { BasePart } = {}
	local gateBase: { CFrame } = {}
	local GATE_R = PIT_R + 6
	local GATE_DROP = 36
	local function gatePart(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if shape then
			p.Shape = shape
		end
		p.Parent = gate
		table.insert(gateParts, p)
		table.insert(gateBase, cf)
		return p
	end
	-- X of `at` runs outward, Z along the gate; (z, y) below are along the gate and up from the sand
	local at = frame(START_DEG, GATE_R, floorY)
	local function block(name: string, size: Vector3, z: number, y: number, color: Color3, mat: Enum.Material): Part
		return gatePart(name, size, at * CFrame.new(0, y, z), color, mat)
	end
	for _, side in ipairs({ -1, 1 }) do
		local z = side * 14
		block("GatePlinth", Vector3.new(8, 2, 8), z, 1, STONE, Enum.Material.Limestone)
		block("GatePier", Vector3.new(6, 20, 6), z, 12, MARBLE, Enum.Material.Marble)
		block("GatePierBand", Vector3.new(6.6, 1, 6.6), z, 8, GOLD, Enum.Material.Metal)
		block("GateCapital", Vector3.new(7.4, 1.4, 7.4), z, 22.7, GOLD, Enum.Material.Metal)
		-- a red pennant on the front of each pier
		local pennant = block("GatePennant", Vector3.new(0.3, 9, 3.4), z, 15, RED, Enum.Material.Fabric)
		pennant.CFrame = at * CFrame.new(3.2, 15, z)
		gateBase[#gateBase] = pennant.CFrame
		pennant.CanCollide = false
		-- a wedge under the beam on the inner side, so the opening reads as an arch
		local wedge = Instance.new("WedgePart")
		wedge.Name = "GateArch"
		wedge.Anchored = true
		wedge.Size = Vector3.new(5, 5, 5)
		wedge.Color = MARBLE
		wedge.Material = Enum.Material.Marble
		wedge.CFrame = at * CFrame.new(0, 20.9, side * 8.5) * CFrame.Angles(0, if side > 0 then math.pi else 0, math.pi)
		wedge.Parent = gate
		table.insert(gateParts, wedge)
		table.insert(gateBase, wedge.CFrame)
	end
	block("GateBeam", Vector3.new(6.6, 2, 35.4), 0, 24.4, MARBLE, Enum.Material.Marble)
	block("GateCornice", Vector3.new(7.6, 0.8, 36.8), 0, 25.8, GOLD, Enum.Material.Metal)
	local sign = block("GateSign", Vector3.new(5.4, 7, 32), 0, 29.7, RED, Enum.Material.SmoothPlastic)
	block("GateTop", Vector3.new(7.6, 0.9, 34), 0, 33.65, GOLD, Enum.Material.Metal)
	for _, side in ipairs({ -1, 1 }) do
		local urn = gatePart("GateUrn", Vector3.new(3, 3, 3), at * CFrame.new(0, 35.6, side * 14), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		local fire = Instance.new("Fire")
		fire.Heat = 10
		fire.Size = 7
		fire.Parent = urn
	end
	for _, side in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = side
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.LightInfluence = 0
		local frameUi = Instance.new("Frame")
		frameUi.Size = UDim2.fromScale(1, 1)
		frameUi.BackgroundColor3 = Color3.fromRGB(110, 18, 22)
		frameUi.BorderSizePixel = 0
		frameUi.Parent = gui
		local stroke = Instance.new("UIStroke")
		stroke.Color = GOLD
		stroke.Thickness = 6
		stroke.Parent = frameUi
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(0.88, 0.7) -- well inside the board, so no letter is cut off
		label.Position = UDim2.fromScale(0.06, 0.15)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Bodoni
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 214, 110)
		label.Text = "RACE TO THE END"
		label.Parent = frameUi
		gui.Parent = sign
	end
	local function setGate(down: number)
		local cfs = table.create(#gateBase) :: { CFrame }
		for n, cf in ipairs(gateBase) do
			cfs[n] = cf + Vector3.new(0, -down, 0)
		end
		workspace:BulkMoveTo(gateParts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	setGate(GATE_DROP)
	-- until GO an unseen wall rings the whole pit, as tall as the tower
	local barrier = Instance.new("Model")
	barrier.Name = "StartBarrier"
	barrier.Parent = arena
	local WALL_SEGS = 48
	local wallR = PIT_R + 1.5
	local wallH = TEMPLE_UP + 50
	for n = 0, WALL_SEGS - 1 do
		local wall = Instance.new("Part")
		wall.Name = "Wall"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanQuery = false
		wall.CastShadow = false
		wall.Size = Vector3.new(2, wallH, 2 * math.pi * wallR / WALL_SEGS + 1)
		wall.CFrame = frame((n + 0.5) / WALL_SEGS * 360, wallR, floorY - 4 + wallH / 2)
		wall.Parent = barrier
	end

	-- the whole course starts down in the pit
	local function setRise(down: number)
		local cfs = table.create(#allBase) :: { CFrame }
		for i, cf in ipairs(allBase) do
			cfs[i] = cf + Vector3.new(0, -down, 0)
		end
		workspace:BulkMoveTo(allParts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
	setRise(RISE)

	-- ===== players =====
	local CHECKPOINTS: { number } = { 0 }
	for k, st in ipairs(STATIONS) do
		if st.kind == "landing" then
			table.insert(CHECKPOINTS, k)
		end
	end
	table.insert(CHECKPOINTS, TERRACE_INDEX)
	local best: { [Player]: number } = {}
	local function checkpointOf(player: Player): number
		local reached = best[player] or 0
		local cp = 0
		for _, k in ipairs(CHECKPOINTS) do
			if k <= reached then
				cp = k
			end
		end
		return cp
	end
	local function sendBack(player: Player)
		local cp = checkpointOf(player)
		local spot: Vector3
		if cp == 0 then
			spot = polar(START_DEG + math.random(-70, 70) / 10, PIT_R + 15 + math.random(0, 16), floorY + 4)
		elseif cp == TERRACE_INDEX then
			spot = polar(START_DEG + LAST * STEP_DEG + math.random(-80, 80) / 10, TERRACE_R - 5, floorY + TERRACE_UP + 4)
		else
			local deg = START_DEG + cp * STEP_DEG
			spot = polar(deg + math.random(-30, 30) / 10, RING_R + math.random(-5, 5), floorY + STATIONS[cp].height + 4)
		end
		ctx.Teleport(player, CFrame.lookAt(spot, Vector3.new(0, spot.Y, 0)))
	end
	-- how far along the course a position is: 0 = start, 1..LAST = station, then the grand stair, the terrace
	-- and the temple
	local function progressAt(pos: Vector3): number?
		local r = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
		if pos.Y < floorY - 9 then
			return nil
		end
		if r < TEMPLE_R + 1 and pos.Y > floorY + TEMPLE_UP - 2 then
			return TEMPLE_INDEX
		end
		if r < TERRACE_R + 1 and pos.Y > floorY + TERRACE_UP - 2 then
			return TERRACE_INDEX
		end
		local rel = (math.deg(math.atan2(pos.Z, pos.X)) - START_DEG) % 360
		if r < RING_R - 16 then
			-- on the grand stair: within its width of the line from the last landing to the temple
			local off = math.rad((rel - LAST * STEP_DEG + 180) % 360 - 180) * r
			return if math.abs(off) < 11 then STAIR_INDEX else nil
		end
		if r > RING_R + 16 then
			return nil
		end
		local k = math.floor(rel / STEP_DEG + 0.5)
		return if k >= 0 and k <= LAST then k else nil
	end

	local connection: RBXScriptConnection? = nil
	local winner: Player? = nil
	local ok, err = pcall(function()
		for _, player in ipairs(ctx.Players) do
			best[player] = 0
			sendBack(player)
		end
		ctx.SetStatus("The pit opens...")
		setPitOpen(true)
		moveDoors(0, 1, 3)
		ctx.SetStatus("Pillars rise from the lava!")
		local steps = 4 * 20
		for i = 1, steps do
			local t = i / steps
			local e = t * t * (3 - 2 * t)
			setRise(RISE * (1 - e))
			setGate(GATE_DROP * (1 - e))
			task.wait(1 / 20)
		end

		-- the moving pillars
		local t0 = os.clock()
		connection = RunService.Heartbeat:Connect(function()
			local t = os.clock() - t0
			for _, m in ipairs(movers) do
				local y = m.amp * math.sin(t * 2 * math.pi / PERIOD + m.phase)
				local cfs = table.create(#m.base) :: { CFrame }
				for i, cf in ipairs(m.base) do
					cfs[i] = cf + Vector3.new(0, y, 0)
				end
				workspace:BulkMoveTo(m.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end)

		for i = 3, 1, -1 do
			ctx.SetStatus("Race starts in " .. i .. "...")
			task.wait(1)
		end
		barrier:Destroy()
		racing = true
		ctx.SetStatus("GO!")

		local timeLeft = TIME_LIMIT
		local lastSent: { [Player]: number } = {}
		while timeLeft > 0 and not winner and #ctx.GetAlive() > 0 do
			local leader: Player? = nil
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root then
					local pos = root.Position
					local r = math.sqrt(pos.X * pos.X + pos.Z * pos.Z)
					local here = progressAt(pos)
					if here and here > (best[player] or 0) and here <= (best[player] or 0) + 3 then
						best[player] = here
					end
					local rel = (math.deg(math.atan2(pos.Z, pos.X)) - START_DEG + 180) % 360 - 180
					local inStart = math.abs(rel) < 16 and r < PIT_R + 45
					local fell = pos.Y < floorY - 16
					local onSand = r > PIT_R + 1.5 and not inStart and pos.Y < floorY + 8
					local now = os.clock()
					if (fell or onSand) and now - (lastSent[player] or 0) > 1 then
						lastSent[player] = now
						sendBack(player)
					elseif r < PAD_R and pos.Y > floorY + TEMPLE_UP - 1 and (best[player] or 0) >= TERRACE_INDEX then
						winner = player
					end
				end
				if not leader or (best[player] or 0) > (best[leader] or 0) then
					leader = player
				end
			end
			if timeLeft < TIME_LIMIT - 1 then
				local text = "Race to the End | " .. math.ceil(timeLeft) .. "s"
				if leader and (best[leader] or 0) > 0 then
					text ..= " | Leader: " .. leader.DisplayName
				end
				ctx.SetStatus(text)
			end
			task.wait(0.1)
			timeLeft -= 0.1
		end
		if not winner then
			-- time is up: the player furthest along wins, if anyone left the start
			local top: Player? = nil
			for _, player in ipairs(ctx.GetAlive()) do
				if (best[player] or 0) > 0 and (not top or (best[player] or 0) > (best[top] or 0)) then
					top = player
				end
			end
			winner = top
		end
	end)
	if not ok then
		warn("Race to the End error: " .. tostring(err))
	end

	-- cleanup: the course sinks, the doors close, everything is put back
	racing = false
	if connection then
		connection:Disconnect()
	end
	-- The course drops away under everyone. The moment a player reaches the lava they are put in the
	-- Emperor's Box; anyone still in the pit when the doors are about to close goes there too.
	local lobby = workspace:FindFirstChild("Lobby")
	local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
	local boxSpot: CFrame? = if viewer and viewer:IsA("BasePart") then viewer.CFrame else nil
	local function toBox(player: Player)
		if boxSpot then
			ctx.Teleport(player, boxSpot * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
		else
			ctx.Teleport(player, CFrame.new(polar(START_DEG, PIT_R + 20, floorY + 4)))
		end
	end
	local function rescue(everyoneInPit: boolean): number
		local falling = 0
		for _, player in ipairs(ctx.Players) do
			local root = player.Parent and ctx.GetRoot(player)
			if root then
				local pos = root.Position
				local inPit = math.sqrt(pos.X * pos.X + pos.Z * pos.Z) < PIT_R + 2 and pos.Y < floorY - 2
				if inPit and (everyoneInPit or pos.Y < LAVA_Y + 4) then
					toBox(player)
				elseif inPit then
					falling += 1
				end
			end
		end
		return falling
	end
	-- the race is over (someone reached the pad, or time ran out): everyone goes to the box at once
	for _, player in ipairs(ctx.Players) do
		if player.Parent and ctx.GetRoot(player) then
			toBox(player)
		end
	end
	if ok then
		local steps = 2 * 20
		for i = 1, steps do
			local t = i / steps
			local e = t * t * (3 - 2 * t)
			setRise(RISE * e)
			setGate(GATE_DROP * e)
			rescue(false)
			task.wait(1 / 20)
		end
		local deadline = os.clock() + 2.5
		while rescue(false) > 0 and os.clock() < deadline do
			task.wait(1 / 30)
		end
	end
	rescue(true)
	arena:Destroy()
	if ok then
		moveDoors(1, 0, 2)
	end
	placeDoors(0)
	setPitOpen(false)
	for _, h in ipairs(hidden) do
		if h.inst.Parent then
			h.inst.Transparency = h.transparency
		end
	end
	return if winner then { winner } else {}
end

return Race
