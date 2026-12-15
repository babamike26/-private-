--!strict
-- NavalBattle (ModuleScript in ServerStorage > MiniGames)
-- Phase 3: the flood, then two large galleys that circle a whirlpool with a kraken in its pit.
-- Test it with ForceGame = "NavalBattle".
--
-- ===== The battle =====
-- Two ships, Corcyra (inside) and Corinth (outside), players split evenly; bots crew the empty stations.
-- The ships circle the whirlpool. The helm does not steer freely: W/S change the speed round the whirlpool,
-- A/D edge the ship in or out. The whirlpool's pull grows through the round. A ship with nobody at the helm
-- sails itself (autopilot below).
-- Child modules:
--   Ship.luau       builds and sails a galley; sections break, hull holes leak, a flooded ship sinks.
--   Cannon.luau     one swivel cannon with its 10 second reload drill.
--   Combat.luau     aiming, firing, cannonballs. NavalCombatClient (src/client) is the player side.
--   Sword.luau      a one-handed physics sword for everyone (from Gladiator Duels): hits shove, they do not wound.
--   Whirlpool.luau  the funnel in the water, the current and the storm.
--   Kraken.luau     seizes swimmers who reach the pit and eats them; strikes the ships with an arm.
--   Bots.luau       crew bots at the cannons.
-- In the water the current carries a swimmer round and inward. Ladders on the hulls lead back aboard (either
-- ship: boarding the enemy is allowed). Whoever reaches the pit is the kraken's and is out.
-- The round ends when one crew has nobody left, a short time after a ship has sunk, or at the time limit.
-- Winner: the crew with players left whose ship is afloat (then most players, then the drier hull).
-- Studio test switch: ServerStorage attribute NavalTestRole = "Gunner" | "Marine" | "Overboard" changes where
-- the first player of each crew starts ("Overboard": the first player starts in the water near the whirlpool).
--
-- ===== History: the naumachia =====
-- A naumachia was a staged sea battle put on as a show. Augustus dug a huge basin across the Tiber for one
-- in 2 BC (a re-enactment of Athenians against Persians), and Claudius staged one on the Fucine Lake in AD 52.
-- At the opening of the Colosseum in AD 80, Emperor Titus held 100 days of games. Cassius Dio, writing about
-- a century later, says Titus suddenly filled the arena with water and staged a sea fight between the
-- "Corcyraeans" and the "Corinthians" (the Greek naval rivals whose clash in 433 BC led into the
-- Peloponnesian War). Dio adds that horses and bulls, trained to swim, were led into the water too.
-- Suetonius puts Titus's sea fight in Augustus's old basin instead, so historians still argue about how
-- much of it happened inside the arena. The poet Martial, who was there, writes about the arena turning
-- into a sea and back into dry land, faster than seems likely. The fighters were usually prisoners of war
-- or condemned criminals, split into two fleets named after famous navies of the past.
-- Nobody knows for sure how the arena was flooded: one idea is that water was brought in from a nearby
-- aqueduct. Domitian later built the underground rooms (the hypogeum) under the arena floor, which ended
-- floods in the Colosseum; after that, sea battles moved to a separate basin.
-- In this game, the water arrives the way the theory says: down the aqueduct cascade and out of the
-- sluice gates in the arena wall.
--
-- Gameplay ideas to pick from next: two fleets, Corcyra (blue) against Corinth (red); small biremes with a
-- bronze ram on the bow; boarding planks; swimming horses and bulls as hazards; the last ship afloat wins.
--
-- ===== The flood (uses the hidden water system already in the map; see the developer guide) =====
-- 1. The cascade: ChuteWater segments in Lobby.Colosseum.AqueductCascade light up from the top down,
--    then the Waterfall parts, Splash and Mist emitters.
-- 2. The sluice gates (Lobby.Colosseum.WaterInlets.SluiceGate) lift, and WaterStream + WaterPour start.
-- 3. AqueductCascade.FloodWater appears and rises smoothly FLOOD_DEPTH studs (capped under the arena wall top).
--    Terrain water fills in just under it; once full, the part fades out and players swim in the terrain water.
-- Cleanup runs everything backwards and puts every part, emitter and attribute back exactly as it was.
-- The pit doors stay closed: the water floods over the sand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Combat = require(script.Combat)
local Bots = require(script.Bots)
local Kraken = require(script.Kraken)
local Ship = require(script.Ship)
local Sword = require(script.Sword)
local Whirlpool = require(script.Whirlpool)

local NavalBattle = {}
NavalBattle.Name = "Naval Battle"
NavalBattle.Description = "The Colosseum floods! Two galleys fight round a whirlpool, and something lives in it."

local TEAMS: { Ship.Team } = {
	{ name = "Corcyra", color = Color3.fromRGB(45, 110, 220) },
	{ name = "Corinth", color = Color3.fromRGB(210, 50, 45) },
}
local BATTLE_TIME = 240 -- seconds before the round ends on time
local START_DELAY = 5 -- seconds after boarding before the ships move and the cannons work
local WATER_GRACE = 1.5 -- seconds after boarding before the water counts
local IN_WATER_MARGIN = 1.5 -- a player whose body centre is below the surface + this counts as in the water
local EDGE_MARGIN = 25 -- ships stay this far inside the water's edge
local OUTER_START = 146 -- studs from the centre where the outer ship starts
local START_GAP = 34 -- the inner ship starts this much closer in
local FIGHT_GAP = 34 -- the autopilot keeps the ships this far apart (a broadside)
local MIN_RADIUS = 62 -- no ship can be steered or dragged closer to the centre than this
local SAFE_RADIUS = 88 -- the autopilot turns hard out when closer than this (the kraken strikes inside 82)
local AUTOPILOT_HOLD = 0.8 -- share of the whirlpool's pull the autopilot steers against
local HELM_IDLE = 4 -- seconds without helm input before the autopilot takes the ship back
local PULL_START, PULL_END = 0.3, 2.4 -- studs per second the whirlpool draws a ship inward, first to last second
local CURRENT_START, CURRENT_END = 0.7, 1.6 -- strength of the current on swimmers, first to last second
local CURRENT_SHIPLESS = 0.9 -- added for a crew whose ship has sunk (the sea means to have them)
local SWIM_SPEED = 15 -- studs per second a swimmer makes against the current
local WET_HOLD = 1.2 -- seconds out of the water before a swimmer counts as out
local CASTAWAY_TIME = 30 -- seconds the round goes on after a ship has sunk (less if nobody is in the water)

local CHUTE_STEP = 0.2 -- seconds between chute segments lighting up (the water running down the stands)
local FADE_TIME = 0.5 -- seconds for a water part to fade in or out
local GATE_TIME = 1.8 -- seconds for a sluice gate to lift or drop
local FILL_TIME = 24 -- seconds for the arena to fill to full depth
local DRAIN_TIME = 8 -- seconds for the water to drain away after the round
local UPDATE_RATE = 10 -- water level updates per second (server side, as the guide suggests)
-- Real Roblox Terrain water: players swim, parts float, waves. Filled only where the arena is empty air
-- and fully removed after the round. If the arena has any terrain in it, the FloodWater part is used instead.
local USE_TERRAIN_WATER = true
local TERRAIN_RATE = 3 -- terrain water updates per second while filling (each update is a big terrain write)
local SURFACE_LEAD = 1 -- while filling, terrain water stays this far under the visible FloodWater surface
local TERRAIN_SETTLE = 1.5 -- seconds between the last terrain write and fading the surface part out
local TERRAIN_EDGE = 1 -- terrain water radius is this much smaller than the FloodWater part
-- Heights are relative to the map, not absolute: the Colosseum has been moved since the guide was written,
-- so FloodWater's MaxY/FloorY attributes are out of date and are not used.
local FLOOD_DEPTH = 32 -- studs the water rises above its starting level (the sand)
local WALL_MARGIN = 1 -- the water stops at least this far below the top of the arena wall
local GATE_TO_WALL_TOP = 12 -- fallback: the wall top is this far above the sluice gates (24 -> 36 in the guide)
local FALLBACK_WALL_HEIGHT = 34 -- last fallback: wall top above the water's starting level
-- Water look. The map's ShowMaterial/ShowTransparency attributes say Glass 0.25, but the Emperor's Box has
-- Glass windows, and Roblox does not draw transparent parts behind Glass: the water vanished when seen
-- through them. So the water is shown opaque and non-Glass. Cleanup restores the original look.
local WATER_MATERIAL = Enum.Material.SmoothPlastic
local WATER_TRANSPARENCY = 0
local WATER_REFLECTANCE = 0.08

type SavedPart = { part: BasePart, material: Enum.Material, transparency: number, reflectance: number }
type SavedEmitter = { emitter: ParticleEmitter, enabled: boolean }
type Gate = { part: BasePart, closed: CFrame, open: CFrame, wasOpen: any }

-- ===== finding the water system =====
local function getColosseum(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	return lobby and lobby:FindFirstChild("Colosseum")
end

local function partsNamed(root: Instance?, name: string): { BasePart }
	local list = {}
	if root then
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == name then
				table.insert(list, d)
			end
		end
	end
	return list
end

local function emittersNamed(root: Instance?, name: string): { ParticleEmitter }
	local list = {}
	if root then
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("ParticleEmitter") and d.Name == name then
				table.insert(list, d)
			end
		end
	end
	return list
end

-- ===== showing and hiding water parts (remembers how they looked so cleanup can put them back) =====
local saved: { SavedPart } = {}
local savedEmitters: { SavedEmitter } = {}

local function showMaterialOf(_part: BasePart): Enum.Material
	return WATER_MATERIAL
end

local function showTransparencyOf(_part: BasePart): number
	return WATER_TRANSPARENCY
end

local function showPart(part: BasePart)
	table.insert(
		saved,
		{ part = part, material = part.Material, transparency = part.Transparency, reflectance = part.Reflectance }
	)
	part.Reflectance = WATER_REFLECTANCE
	part.Material = showMaterialOf(part)
	part.Transparency = 1
	TweenService:Create(part, TweenInfo.new(FADE_TIME), { Transparency = showTransparencyOf(part) }):Play()
end

local function hidePart(part: BasePart)
	for _, s in ipairs(saved) do
		if s.part == part then
			TweenService:Create(part, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
			task.delay(FADE_TIME, function()
				part.Material = s.material
				part.Transparency = s.transparency
				part.Reflectance = s.reflectance
			end)
			return
		end
	end
end

local function setEmitters(list: { ParticleEmitter }, on: boolean)
	for _, e in ipairs(list) do
		if on then
			table.insert(savedEmitters, { emitter = e, enabled = e.Enabled })
		end
		e.Enabled = on
	end
end

-- puts every part and emitter back to how it was before the round (instantly)
local function restoreAll()
	for _, s in ipairs(saved) do
		if s.part.Parent then
			s.part.Material = s.material
			s.part.Transparency = s.transparency
			s.part.Reflectance = s.reflectance
		end
	end
	for _, s in ipairs(savedEmitters) do
		s.emitter.Enabled = s.enabled
	end
	table.clear(saved)
	table.clear(savedEmitters)
end

-- ===== the flood surface =====
-- FloodWater is a big flat cylinder. This finds which of its axes points up, keeps its bottom where it is,
-- and stretches it upwards so the surface sits at the level asked for.
-- world Y of the highest point of a part, whatever its rotation
local function topY(part: BasePart): number
	local cf, s = part.CFrame, part.Size
	return cf.Position.Y
		+ (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
end

-- top of the arena wall: the Lobby.Colosseum.Walls "Podium" parts, else sluice gates + GATE_TO_WALL_TOP
local function findWallTop(colosseum: Instance?, gates: { Gate }, startLevel: number): number
	local walls = colosseum and colosseum:FindFirstChild("Walls")
	local best: number? = nil
	if walls then
		for _, d in ipairs(walls:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "Podium" then
				local y = topY(d)
				if not best or y > best then
					best = y
				end
			end
		end
	end
	if best then
		return best
	end
	for _, gate in ipairs(gates) do
		local y = gate.closed.Position.Y + GATE_TO_WALL_TOP
		if not best or y > best then
			best = y
		end
	end
	if best then
		return best
	end
	warn("Naval Battle: arena wall not found, using a fallback height")
	return startLevel + FALLBACK_WALL_HEIGHT
end

local function makeFlood(flood: BasePart)
	local cf = flood.CFrame
	local size = flood.Size
	local rotation = cf - cf.Position
	local axes = { cf.RightVector, cf.UpVector, cf.LookVector }
	local up = 1
	for i, v in ipairs(axes) do
		if math.abs(v.Y) > math.abs(axes[up].Y) then
			up = i
		end
	end
	local thickness = if up == 1 then size.X elseif up == 2 then size.Y else size.Z
	local bottom = cf.Position.Y - thickness / 2
	local startLevel = cf.Position.Y + thickness / 2

	local function setLevel(y: number)
		local h = math.max(thickness, y - bottom)
		flood.Size = if up == 1
			then Vector3.new(h, size.Y, size.Z)
			elseif up == 2 then Vector3.new(size.X, h, size.Z)
			else Vector3.new(size.X, size.Y, h)
		flood.CFrame = CFrame.new(cf.Position.X, bottom + h / 2, cf.Position.Z) * rotation
	end

	local function reset()
		flood.Size = size
		flood.CFrame = cf
	end

	-- the water's radius: half the smaller of the two flat dimensions
	local radius = if up == 1
		then math.min(size.Y, size.Z) / 2
		elseif up == 2 then math.min(size.X, size.Z) / 2
		else math.min(size.X, size.Y) / 2

	return startLevel, setLevel, reset, radius
end

-- ===== terrain water =====
local function arenaRegion(center: Vector3, radius: number, bottom: number, top: number): Region3
	return Region3.new(
		Vector3.new(center.X - radius - 4, bottom, center.Z - radius - 4),
		Vector3.new(center.X + radius + 4, top, center.Z + radius + 4)
	):ExpandToGrid(4)
end

-- true if the arena space holds no terrain at all (so filling and clearing it can't destroy anything)
local function terrainIsClear(region: Region3): boolean
	local ok, materials = pcall(function()
		return (workspace.Terrain:ReadVoxels(region, 4))
	end)
	if not ok then
		return false
	end
	local size = materials.Size
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				if materials[x][y][z] ~= Enum.Material.Air then
					return false
				end
			end
		end
	end
	return true
end

local function fillTerrainWater(center: Vector3, radius: number, bottom: number, level: number)
	local height = level - bottom
	if height > 0 then
		workspace.Terrain:FillCylinder(
			CFrame.new(center.X, bottom + height / 2, center.Z),
			height,
			radius,
			Enum.Material.Water
		)
	end
end

-- removes the water one 4-stud layer at a time from the top, then everything left in the arena space
local function drainTerrainWater(center: Vector3, radius: number, bottom: number, top: number, seconds: number)
	local y0 = math.floor(bottom / 4) * 4
	local y1 = math.ceil(top / 4) * 4
	local layers = math.max(1, (y1 - y0) / 4)
	for k = layers - 1, 0, -1 do
		local ly = y0 + k * 4
		workspace.Terrain:ReplaceMaterial(
			arenaRegion(center, radius, ly, ly + 4),
			4,
			Enum.Material.Water,
			Enum.Material.Air
		)
		task.wait(seconds / layers)
	end
end

local function clearTerrainWater(region: Region3)
	workspace.Terrain:ReplaceMaterial(region, 4, Enum.Material.Water, Enum.Material.Air)
end

-- moves the water level from one height to another over some seconds, with smooth easing
local function animateLevel(
	setLevel: (number) -> (),
	from: number,
	to: number,
	seconds: number,
	onStep: ((number) -> ())?
)
	local steps = math.max(1, math.floor(seconds * UPDATE_RATE))
	for i = 1, steps do
		local t = i / steps
		local e = t * t * (3 - 2 * t)
		setLevel(from + (to - from) * e)
		if onStep then
			onStep(t)
		end
		task.wait(1 / UPDATE_RATE)
	end
end

-- ===== the battle =====
type Crew = { ship: Ship.Ship, team: Ship.Team, players: { Player } }

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- a seated character is welded to the ship: free it before moving the player anywhere
local function unseat(player: Player)
	local humanoid = getHumanoid(player)
	local seat = humanoid and humanoid.SeatPart
	if humanoid and seat then
		humanoid.Sit = false
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
end

-- role name over the player's head, in the team colour
local function addRoleTag(player: Player, role: string, team: Ship.Team): BillboardGui?
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return nil
	end
	local tag = Instance.new("BillboardGui")
	tag.Name = "NavalRole"
	tag.Size = UDim2.fromOffset(150, 22)
	tag.StudsOffset = Vector3.new(0, 2.6, 0)
	tag.MaxDistance = 90
	tag.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = team.color
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = role .. " (" .. team.name .. ")"
	label.Parent = tag
	tag.Parent = head
	return tag
end

local function aliveIn(ctx: any, crew: Crew): { Player }
	local list = {}
	for _, player in ipairs(crew.players) do
		if ctx.IsAlive(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function afloat(ship: Ship.Ship): boolean
	return not ship.sinking and not ship.sunk and ship.root.Parent ~= nil
end

local function wrapAngle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- Studio only: lines the automated playtest reads back from the log
local function note(text: string)
	if RunService:IsStudio() then
		print("Naval Battle: " .. text)
	end
end

type Station = { role: string, seat: BasePart?, gunIndex: number?, spot: CFrame? }

local function runBattle(ctx: any, center: Vector3, waterY: number, radius: number, useTerrain: boolean): { Player }
	-- a line of text shown only to one player, under the status bar (the swimmer's warning)
	local swimGuis: { [Player]: ScreenGui } = {}
	local function setSwimText(player: Player, text: string?)
		local gui = swimGuis[player]
		if not text then
			if gui then
				gui:Destroy()
				swimGuis[player] = nil
			end
			return
		end
		if not gui or not gui.Parent then
			local playerGui = player:FindFirstChildOfClass("PlayerGui")
			if not playerGui then
				return
			end
			local newGui = Instance.new("ScreenGui")
			newGui.Name = "NavalSwim"
			newGui.ResetOnSpawn = false
			local label = Instance.new("TextLabel")
			label.Name = "Text"
			label.AnchorPoint = Vector2.new(0.5, 0)
			label.Position = UDim2.new(0.5, 0, 0, 70)
			label.Size = UDim2.fromOffset(420, 40)
			label.BackgroundColor3 = Color3.fromRGB(20, 40, 70)
			label.BackgroundTransparency = 0.3
			label.TextColor3 = Color3.fromRGB(255, 220, 90)
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.Parent = newGui
			newGui.Parent = playerGui
			swimGuis[player] = newGui
			gui = newGui
		end
		local label = (gui :: ScreenGui):FindFirstChild("Text")
		if label and label:IsA("TextLabel") and label.Text ~= text then
			label.Text = text
		end
	end

	local arenas = workspace:FindFirstChild("Arenas")
	local folder = Instance.new("Folder")
	folder.Name = "NavalBattle"
	folder.Parent = arenas or workspace
	local wreckage = Instance.new("Folder")
	wreckage.Name = "Wreckage"
	wreckage.Parent = folder

	local players: { Player } = {}
	for _, player in ipairs(ctx.GetAlive()) do
		table.insert(players, player)
	end
	for i = #players, 2, -1 do
		local j = math.random(1, i)
		players[i], players[j] = players[j], players[i]
	end

	local useBots = Bots.enabled()
	local limit = radius - EDGE_MARGIN
	local outerR = math.min(OUTER_START, limit - 12)
	local innerR = outerR - START_GAP
	local crews: { Crew } = {}
	local tags: { BillboardGui } = {}
	local winners: { Player } = {}
	local combat: Combat.Handle? = nil
	local bots: Bots.Handle? = nil
	local whirlpool: Whirlpool.Handle? = nil
	local kraken: Kraken.Handle? = nil
	local sword: Sword.Handle? = nil

	-- the current's hold on each swimmer: a flat push that leaves rising and sinking to the swimmer
	local vortex: { [Player]: { attachment: Attachment, push: LinearVelocity } } = {}
	local function freeFromCurrent(player: Player)
		local v = vortex[player]
		if v then
			v.push:Destroy()
			v.attachment:Destroy()
			vortex[player] = nil
		end
	end
	local function carry(player: Player, root: BasePart, velocity: Vector3)
		local v = vortex[player]
		if not v or not v.push.Parent then
			freeFromCurrent(player)
			local attachment = Instance.new("Attachment")
			attachment.Name = "NavalVortex"
			attachment.Parent = root
			local push = Instance.new("LinearVelocity")
			push.Name = "NavalVortex"
			push.Attachment0 = attachment
			push.RelativeTo = Enum.ActuatorRelativeTo.World
			push.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
			push.PrimaryTangentAxis = Vector3.xAxis
			push.SecondaryTangentAxis = Vector3.zAxis
			push.MaxForce = math.max(root.AssemblyMass, 10) * 220
			push.Parent = root
			v = { attachment = attachment, push = push }
			vortex[player] = v
		end
		(v :: any).push.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	end

	local function knockOut(player: Player)
		if sword then
			sword.remove(player)
		end
		freeFromCurrent(player)
		setSwimText(player, nil)
		unseat(player)
		ctx.Eliminate(player)
	end

	local ok, err = pcall(function()
		-- two galleys side by side, already circling: Corcyra inside, Corinth outside
		local theta0 = math.random() * math.pi * 2
		for i = 1, 2 do
			local team = TEAMS[i]
			local r = if i == 1 then innerR else outerR
			local ship = Ship.new(i, team, center, theta0, r, waterY, folder, wreckage)
			ship.rMin = MIN_RADIUS
			ship.rMax = limit - 12
			ship.pull = 0
			crews[i] = { ship = ship, team = team, players = {} }
		end

		for n, player in ipairs(players) do
			table.insert(crews[(n - 1) % 2 + 1].players, player)
		end

		-- stations: the helm, then the cannons that face the enemy, then the other cannons, then the open deck
		local testRole = if RunService:IsStudio() then ServerStorage:GetAttribute("NavalTestRole") else nil
		local stations: { [Player]: Station } = {}
		local botSlots: { Bots.CrewSlots } = {}
		for index, crew in ipairs(crews) do
			local ship = crew.ship
			local engaged = if index == 1 then -1 else 1 -- Corcyra's port side faces out toward Corinth
			local order: { number } = {}
			for pass = 1, 2 do
				for g, side in ipairs(ship.sides) do
					if (side == engaged) == (pass == 1) then
						table.insert(order, g)
					end
				end
			end
			local slots: Bots.CrewSlots = { ship = ship, team = crew.team, helm = true, guns = {} }
			for g in ipairs(ship.guns) do
				slots.guns[g] = true
			end
			for rawSlot, player in ipairs(crew.players) do
				local slot = rawSlot
				if rawSlot == 1 and testRole == "Gunner" then
					slot = 2
				elseif rawSlot == 1 and (testRole == "Marine" or testRole == "Overboard") then
					slot = 100
				end
				local station: Station
				if slot == 1 then
					station = { role = "Helmsman", seat = ship.helm }
					slots.helm = false
				elseif order[slot - 1] then
					local g = order[slot - 1]
					station = { role = "Gunner", seat = ship.gunSeats[g], gunIndex = g }
					slots.guns[g] = false
				else
					local spots = ship.standSpots
					station = { role = "Marine", spot = spots[(rawSlot - 1) % #spots + 1] }
				end
				stations[player] = station
			end
			botSlots[index] = slots
		end

		-- board
		for _, crew in ipairs(crews) do
			local ship = crew.ship
			for _, player in ipairs(crew.players) do
				local station = stations[player]
				local seat = station.seat
				local spot = if seat
					then seat.CFrame + Vector3.new(0, 3, 0)
					else ship.root.CFrame * (station.spot or ship.standSpots[1])
				if getHumanoid(player) then
					ctx.Teleport(player, spot)
					local tag = addRoleTag(player, station.role, crew.team)
					if tag then
						table.insert(tags, tag)
					end
					if seat then
						task.delay(0.3, function()
							local humanoid = getHumanoid(player)
							if humanoid and humanoid.Health > 0 and seat.Parent and not (seat :: any).Occupant then
								(seat :: any):Sit(humanoid)
							end
						end)
					end
				else
					ctx.Eliminate(player)
				end
			end
		end

		local nextStatus = 0
		local function announce(text: string)
			ctx.SetStatus(text)
			nextStatus = os.clock() + 3
			note(text)
		end

		if useBots then
			bots = Bots.start({ crews = botSlots, folder = folder })
		end
		local botHandle = bots

		local infos: { Combat.CrewInfo } = {}
		for index, crew in ipairs(crews) do
			local roles: { [Player]: string } = {}
			for _, player in ipairs(crew.players) do
				roles[player] = stations[player].role
			end
			infos[index] = { ship = crew.ship, players = crew.players, roles = roles }
		end
		local fight = Combat.start({
			crews = infos,
			waterY = waterY,
			folder = folder,
			isAlive = function(player: Player): boolean
				return ctx.IsAlive(player)
			end,
			unseat = unseat,
			onEvent = function(kind: string, target: number, by: number)
				local victim, shooter = crews[target].team.name, crews[by].team.name
				if kind == "sunk" then
					announce(shooter .. " holed " .. victim .. " below the waterline. " .. victim .. " is going down!")
				elseif kind == "mast" then
					announce(victim .. " has lost a mast!")
				elseif kind == "gun" then
					announce(shooter .. " wrecked one of " .. victim .. "'s cannons!")
				end
			end,
			extraExclude = if botHandle then botHandle.folders else nil,
			-- a cannonball knocks a bot flat for a while; only the sword and the kraken put one overboard
			onBotHit = if botHandle
				then function(model: Model, _dir: Vector3, _push: number, _lift: number)
					botHandle.stun(model)
				end
				else nil,
		})
		combat = fight
		if botHandle then
			botHandle.attach(fight.bot)
		end

		local pool = Whirlpool.start(center, waterY, radius, folder, useTerrain, fight.fx)
		whirlpool = pool

		local ships: { Ship.Ship } = {}
		for index, crew in ipairs(crews) do
			ships[index] = crew.ship
		end
		local beast: Kraken.Handle
		beast = Kraken.start({
			center = center,
			waterY = waterY,
			folder = folder,
			ships = ships,
			fx = fight.fx,
			isAlive = function(player: Player): boolean
				return ctx.IsAlive(player)
			end,
			getRoot = function(player: Player): BasePart?
				return ctx.GetRoot(player)
			end,
			eliminate = knockOut,
			knockback = fight.knockback,
			players = function(): { Player }
				return ctx.GetAlive()
			end,
			onGrab = function(player: Player)
				if sword then
					sword.remove(player)
				end
				freeFromCurrent(player)
				unseat(player)
				setSwimText(player, "The kraken has you!")
				announce("The kraken has seized " .. tostring(player.Name) .. "!")
			end,
			onTaken = function(player: Player)
				setSwimText(player, nil)
				note("kraken ate " .. tostring(player.Name))
			end,
			onStrike = function(shipIndex: number, sunk: boolean)
				local name = crews[shipIndex].team.name
				if sunk then
					announce("The kraken has broken " .. name .. " apart!")
				else
					announce("The kraken rises beside " .. name .. "! Clear the deck!")
				end
			end,
			botFolders = if botHandle then botHandle.folders else nil,
			onBotHit = if botHandle then botHandle.onHit else nil,
		})
		kraken = beast

		local blades = Sword.start({
			crewOf = fight.crewOf,
			isAlive = function(player: Player): boolean
				return ctx.IsAlive(player)
			end,
			isHeld = beast.isHeld,
			knockback = fight.knockback,
			fx = fight.fx,
			onBotHit = if botHandle then botHandle.onHit else nil,
		})
		sword = blades

		local crewed = 0
		for _, crew in ipairs(crews) do
			if #crew.players > 0 then
				crewed += 1
			end
		end
		local lastManStanding = crewed >= 2

		local boardTime = os.clock()
		local startTime = boardTime + START_DELAY
		local armed = false
		local endAt: number? = nil
		local wasWet: { [Player]: boolean } = {}
		local lastWet: { [Player]: number } = {}
		ctx.SetStatus("Two galleys circle the maelstrom! Fire the cannons, hold the deck, stay out of the water!")
		note(
			string.format(
				"battle start, radius %.0f, orbits %.0f and %.0f, terrain water %s, bots %s",
				radius,
				innerR,
				outerR,
				tostring(useTerrain),
				tostring(useBots)
			)
		)

		-- with nobody at the helm (or a helmsman who has not touched the controls for a while) a ship sails itself:
		-- it keeps level with the enemy and a broadside apart, and fights the whirlpool's pull only in part, so both
		-- ships are drawn slowly inward
		local lastHelmInput: { [number]: number } = {}
		local function autopilot(index: number, now: number)
			local ship = crews[index].ship
			local helm = ship.helm
			if helm.Occupant and (helm.ThrottleFloat ~= 0 or helm.SteerFloat ~= 0) then
				lastHelmInput[index] = now
			end
			local manned = helm.Occupant ~= nil and now - (lastHelmInput[index] or -math.huge) < HELM_IDLE
			if manned or not afloat(ship) then
				ship.botThrottle = nil
				ship.botSteer = nil
				return
			end
			local enemy = crews[3 - index].ship
			local throttle, steer = 0, 0
			if afloat(enemy) then
				throttle = math.clamp(wrapAngle(enemy.theta - ship.theta) * enemy.r / 12, -1, 1)
				local side = if ship.r >= enemy.r then 1 else -1
				local wantR = enemy.r + side * FIGHT_GAP
				steer = math.clamp((ship.r - wantR) / 8, -1, 1) -- steering right is inward
			end
			steer -= ship.pull / 6 * AUTOPILOT_HOLD
			if ship.r < SAFE_RADIUS then
				steer = math.min(steer, -0.7)
			end
			ship.botThrottle = throttle
			ship.botSteer = math.clamp(steer, -1, 1)
		end

		-- Studio only: how long ships, combat and bots take per frame (printed every 10 s)
		local measure = RunService:IsStudio()
		local perfSum, perfMax, perfFrames, perfNext = 0, 0, 0, os.clock() + 10

		while true do
			local dt = RunService.Heartbeat:Wait()
			local now = os.clock()
			local workStart = os.clock()
			local locked = now < startTime
			local progress = math.clamp((now - startTime) / BATTLE_TIME, 0, 1)

			if not armed and now - boardTime > 1 then
				armed = true
				for _, player in ipairs(ctx.GetAlive()) do
					blades.add(player)
				end
				if testRole == "Overboard" and players[1] then
					-- test hook: the first player starts in the water, in the whirlpool's reach
					local a = math.random() * math.pi * 2
					ctx.Teleport(
						players[1],
						CFrame.new(center.X + math.cos(a) * 72, waterY + 4, center.Z + math.sin(a) * 72)
					)
				end
			end

			local pull = PULL_START + (PULL_END - PULL_START) * progress
			for index, crew in ipairs(crews) do
				crew.ship.pull = if locked then 0 else pull
				autopilot(index, now)
				Ship.step(crew.ship, dt, now, center, locked)
			end
			Ship.separate(crews[1].ship, crews[2].ship)
			fight.step(dt, now, locked)
			if botHandle then
				botHandle.step(now)
			end
			beast.step(dt, now, locked)
			pool.step(now)
			blades.step(now)

			-- the water: the current carries swimmers round and inward; the kraken takes whoever reaches the pit
			if now - boardTime > WATER_GRACE then
				for _, crew in ipairs(crews) do
					local shipless = not afloat(crew.ship)
					local strength = CURRENT_START
						+ (CURRENT_END - CURRENT_START) * progress
						+ (if shipless then CURRENT_SHIPLESS else 0)
					for _, player in ipairs(crew.players) do
						local root = ctx.IsAlive(player) and ctx.GetRoot(player)
						if not root or beast.isHeld(player) then
							continue
						end
						local pos = root.Position
						-- a swimmer bobs at the surface: once wet, a player stays wet until well clear of the water
						local wet = pos.Y < waterY + IN_WATER_MARGIN + (if wasWet[player] then 2.5 else 0)
						if wet then
							for _, other in ipairs(crews) do
								if Ship.contains(other.ship, pos) then
									wet = false
									break
								end
							end
						end
						-- a swimmer who pops up for a moment (a jump at the surface, a brush with a hull) is still a swimmer
						if wet then
							lastWet[player] = now
						elseif wasWet[player] and now - (lastWet[player] or 0) < WET_HOLD then
							continue
						end
						if wet ~= (wasWet[player] or false) then
							wasWet[player] = wet
							note(tostring(player.Name) .. (if wet then " is in the water" else " is out of the water"))
						end
						if not wet then
							if vortex[player] then
								freeFromCurrent(player)
								setSwimText(player, nil)
							end
							continue
						end
						if not useTerrain then
							knockOut(player) -- no real water to swim in
							continue
						end
						local flat = Vector3.new(pos.X - center.X, 0, pos.Z - center.Z)
						if flat.Magnitude < Kraken.GRAB_RADIUS then
							if beast.grab(player) then
								continue
							end
						end
						local humanoid = getHumanoid(player)
						if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Climbing then
							freeFromCurrent(player) -- on a ladder: the ship has them
							setSwimText(player, nil)
							continue
						end
						local swim = if humanoid then humanoid.MoveDirection * SWIM_SPEED else Vector3.zero
						carry(player, root, pool.flow(pos, strength) + swim)
						setSwimText(
							player,
							if flat.Magnitude < Whirlpool.RIM + 15
								then "The maelstrom has you!"
								else "The current is dragging you in! Swim for a ladder!"
						)
					end
				end
			end

			if measure then
				local took = os.clock() - workStart
				perfSum += took
				perfMax = math.max(perfMax, took)
				perfFrames += 1
				if now >= perfNext then
					print(
						string.format(
							"Naval Battle perf: %d bots, round loop %.2f ms avg, %.2f ms max per frame; "
								.. "%s r %.0f water %.0f, %s r %.0f water %.0f",
							if botHandle then botHandle.count() else 0,
							perfSum / math.max(perfFrames, 1) * 1000,
							perfMax * 1000,
							crews[1].team.name,
							crews[1].ship.r,
							crews[1].ship.water,
							crews[2].team.name,
							crews[2].ship.r,
							crews[2].ship.water
						)
					)
					perfSum, perfMax, perfFrames, perfNext = 0, 0, 0, now + 10
				end
			end

			-- the end
			local crewsLeft, shipsLeft, castaways = 0, 0, 0
			for _, crew in ipairs(crews) do
				local alive = #aliveIn(ctx, crew)
				if alive > 0 then
					crewsLeft += 1
				end
				if afloat(crew.ship) then
					shipsLeft += 1
				else
					castaways += alive
				end
			end
			if #ctx.GetAlive() == 0 or (lastManStanding and crewsLeft <= 1) then
				break
			end
			if now - startTime >= BATTLE_TIME then
				break
			end
			if shipsLeft <= 1 then
				-- one ship (or none) is left: the sea gets a little time to take the crew in the water
				endAt = endAt or now + CASTAWAY_TIME
				if now >= endAt or (castaways == 0 and now >= endAt - CASTAWAY_TIME + 5) then
					break
				end
			end

			if now >= nextStatus and not locked then
				nextStatus = now + 0.5
				local parts = {}
				for index, crew in ipairs(crews) do
					local ship = crew.ship
					local hull = if afloat(ship)
						then string.format("hull %d%%", math.max(0, math.ceil(Ship.MAX_WATER - ship.water)))
						else "SUNK"
					local botCount = if botHandle then botHandle.aliveCount(index) else 0
					local crewText = tostring(#aliveIn(ctx, crew))
						.. (if botCount > 0 then "+" .. botCount .. " bots" else "")
					table.insert(parts, string.format("%s %s (%s)", crew.team.name, hull, crewText))
				end
				local left = math.max(0, BATTLE_TIME - (now - startTime))
				table.insert(parts, string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60)))
				ctx.SetStatus(table.concat(parts, "  |  "))
			end
		end

		-- the winner: a crew with someone left, first by a ship still afloat, then by heads, then by the drier hull
		local best: Crew? = nil
		local bestScore = -1
		local tie = false
		for _, crew in ipairs(crews) do
			local count = #aliveIn(ctx, crew)
			if count > 0 then
				local score = (if afloat(crew.ship) then 1000 else 0)
					+ count * 10
					+ (Ship.MAX_WATER - crew.ship.water) / Ship.MAX_WATER * 9
				if score > bestScore then
					best, bestScore, tie = crew, score, false
				elseif score == bestScore then
					tie = true
				end
			end
		end
		if best and not tie then
			winners = aliveIn(ctx, best)
			ctx.SetStatus(best.team.name .. " rules the waves!")
			note(best.team.name .. " wins")
		else
			ctx.SetStatus("The sea took them all!")
			note("no winner")
		end
		task.wait(2)
	end)
	if not ok then
		warn("Naval Battle battle error: " .. tostring(err))
	end

	-- remove everything before the game loop moves players (seated players would drag a ship along)
	local function close(name: string, fn: (() -> ())?)
		if fn then
			local stopped, stopErr = pcall(fn)
			if not stopped then
				warn("Naval Battle " .. name .. " cleanup error: " .. tostring(stopErr))
			end
		end
	end
	close("sword", sword and sword.stop)
	close("kraken", kraken and kraken.stop)
	close("combat", combat and combat.stop)
	close("bots", bots and bots.stop)
	close("whirlpool", whirlpool and whirlpool.stop)
	for player in pairs(table.clone(vortex)) do
		freeFromCurrent(player)
	end
	for _, player in ipairs(players) do
		unseat(player)
	end
	for _, crew in ipairs(crews) do
		Ship.destroy(crew.ship)
	end
	for _, tag in ipairs(tags) do
		tag:Destroy()
	end
	for _, gui in pairs(swimGuis) do
		gui:Destroy()
	end
	folder:Destroy()

	return winners
end

function NavalBattle.Run(ctx: any): { Player }
	local colosseum = getColosseum()
	local cascade = colosseum and colosseum:FindFirstChild("AqueductCascade")
	local inlets = colosseum and colosseum:FindFirstChild("WaterInlets")
	local floodPart = cascade and cascade:FindFirstChild("FloodWater")
	if not (floodPart and floodPart:IsA("BasePart")) then
		warn("Naval Battle: Lobby.Colosseum.AqueductCascade.FloodWater not found, skipping the round")
		return {}
	end
	local flood: BasePart = floodPart
	local floodCollide = flood.CanCollide

	-- chutes light up from the top of the stands downwards, like water running down
	local chutes = partsNamed(cascade, "ChuteWater")
	table.sort(chutes, function(a, b)
		return a.Position.Y > b.Position.Y
	end)
	local waterfalls = partsNamed(cascade, "Waterfall")
	local streams = partsNamed(inlets, "WaterStream")
	local splashes = emittersNamed(cascade, "Splash")
	local mist = emittersNamed(cascade, "Mist")
	local pours = emittersNamed(inlets, "WaterPour")

	-- sluice gates lift straight up by their own height, into the wall
	local gates: { Gate } = {}
	local focus = Vector3.zero
	for _, part in ipairs(partsNamed(inlets, "SluiceGate")) do
		local lift = part.Size.Y + 0.5
		table.insert(gates, {
			part = part,
			closed = part.CFrame,
			open = part.CFrame + Vector3.new(0, lift, 0),
			wasOpen = part:GetAttribute("Open"),
		})
		focus += part.Position
	end
	focus = if #gates > 0 then focus / #gates else flood.Position

	local startLevel, setLevel, resetFlood, waterRadius = makeFlood(flood)
	local center = Vector3.new(flood.Position.X, 0, flood.Position.Z)
	local winners: { Player } = {}
	local wallTop = findWallTop(colosseum, gates, startLevel)
	local maxLevel = math.min(startLevel + FLOOD_DEPTH, wallTop - WALL_MARGIN)
	local level = startLevel

	-- terrain water if the arena space is empty, else the FloodWater part
	local terrainBottom = startLevel - 3
	local terrainRadius = waterRadius - TERRAIN_EDGE
	local region = arenaRegion(center, terrainRadius, terrainBottom - 4, maxLevel + 8)
	local useTerrain = USE_TERRAIN_WATER and terrainIsClear(region)
	if USE_TERRAIN_WATER and not useTerrain then
		warn("Naval Battle: the arena has terrain in it, using the FloodWater part instead of terrain water")
	end
	local fillCalls, fillTotal, fillMax = 0, 0, 0
	local lastFill = 0
	local function setWaterLevel(y: number)
		level = y
		-- the FloodWater part is the visible surface and rises smoothly every update (10 per second);
		-- terrain water fills in behind it a little below the surface, in fewer, bigger writes
		setLevel(y)
		if not useTerrain then
			return
		end
		local now = os.clock()
		if now - lastFill >= 1 / TERRAIN_RATE or y >= maxLevel then
			lastFill = now
			fillTerrainWater(center, terrainRadius, terrainBottom, if y >= maxLevel then y else y - SURFACE_LEAD)
			local ms = (os.clock() - now) * 1000
			fillCalls += 1
			fillTotal += ms
			fillMax = math.max(fillMax, ms)
		end
	end

	-- everyone watches from the Emperor's Box: turn their cameras toward the water coming in
	local cameraFocus = ReplicatedStorage:FindFirstChild("CameraFocus")
	if cameraFocus and cameraFocus:IsA("RemoteEvent") then
		for _, player in ipairs(ctx.Players) do
			if typeof(player) == "Instance" then -- test bots have no client
				cameraFocus:FireClient(player, focus)
			end
		end
	end

	local ok, err = pcall(function()
		ctx.SetStatus("By order of the Emperor, the arena will become a sea!")

		-- 1. water arrives from the aqueduct and runs down the stands
		for _, chute in ipairs(chutes) do
			showPart(chute)
			task.wait(CHUTE_STEP)
		end
		for _, fall in ipairs(waterfalls) do
			showPart(fall)
		end
		setEmitters(splashes, true)
		setEmitters(mist, true)

		-- 2. the sluice gates in the arena wall open
		ctx.SetStatus("Open the sluice gates!")
		for _, gate in ipairs(gates) do
			gate.part:SetAttribute("Open", true)
			TweenService:Create(gate.part, TweenInfo.new(GATE_TIME, Enum.EasingStyle.Sine), { CFrame = gate.open })
				:Play()
		end
		task.wait(GATE_TIME * 0.6)
		for _, stream in ipairs(streams) do
			showPart(stream)
		end
		setEmitters(pours, true)

		-- 3. the arena fills: the FloodWater part is always the visible, smoothly rising surface
		-- (terrain writes reach players in chunks, so terrain alone looked invisible, then all at once)
		flood.CanCollide = false
		showPart(flood)
		animateLevel(setWaterLevel, startLevel, maxLevel, FILL_TIME, function(t)
			ctx.SetStatus(string.format("The Colosseum is flooding... %d%%", math.floor(t * 100)))
		end)

		if useTerrain then
			-- the terrain is full now: give it a moment to reach every player, then fade the surface part out
			-- so players swim in the real water
			task.wait(TERRAIN_SETTLE)
			hidePart(flood)
			task.delay(FADE_TIME + 0.1, resetFlood)
			print(
				string.format(
					"Naval Battle: terrain water fill %d writes, max %.1f ms, total %.1f ms",
					fillCalls,
					fillMax,
					fillTotal
				)
			)
		end

		-- the inflow stops once it's full
		setEmitters(pours, false)
		for _, stream in ipairs(streams) do
			hidePart(stream)
		end

		ctx.SetStatus("The arena is a sea! To the ships!")
		task.wait(1)

		-- 4. the sea battle
		-- without terrain water nobody can swim, so falling in is out at once
		winners = runBattle(ctx, center, level, waterRadius, useTerrain)
	end)
	if not ok then
		warn("Naval Battle error: " .. tostring(err))
	end

	-- reset after everyone has been moved back to the box: stop the water, close the gates, drain
	task.delay(0.5, function()
		local drained, drainErr = pcall(function()
			setEmitters(pours, false)
			setEmitters(splashes, false)
			setEmitters(mist, false)
			for _, stream in ipairs(streams) do
				hidePart(stream)
			end
			for i = #chutes, 1, -1 do
				hidePart(chutes[i])
			end
			for _, fall in ipairs(waterfalls) do
				hidePart(fall)
			end
			for _, gate in ipairs(gates) do
				TweenService
					:Create(gate.part, TweenInfo.new(GATE_TIME, Enum.EasingStyle.Sine), { CFrame = gate.closed })
					:Play()
			end
			if useTerrain then
				drainTerrainWater(center, terrainRadius, terrainBottom - 4, level + 4, DRAIN_TIME)
			else
				animateLevel(setLevel, level, startLevel, DRAIN_TIME)
				hidePart(flood)
			end
			task.wait(FADE_TIME + 0.1)
		end)
		if not drained then
			warn("Naval Battle cleanup error: " .. tostring(drainErr))
		end
		-- whatever happened above, everything ends exactly as it started
		if useTerrain then
			local cleared, clearErr = pcall(clearTerrainWater, region)
			if not cleared then
				warn("Naval Battle: could not clear the terrain water: " .. tostring(clearErr))
			end
		end
		resetFlood()
		flood.CanCollide = floodCollide
		for _, gate in ipairs(gates) do
			gate.part.CFrame = gate.closed
			gate.part:SetAttribute("Open", gate.wasOpen)
		end
		restoreAll()
	end)

	return winners
end

return NavalBattle
