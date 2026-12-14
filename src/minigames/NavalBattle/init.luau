--!strict
-- NavalBattle (ModuleScript in ServerStorage > MiniGames)
-- Phase 2: the flood, then up to 4 ships with crews of 5 that steer, ram, fire cannons and throw spears.
-- Combat.luau runs the cannons, loading and spears; NavalCombatClient (src/client) is the player side.
-- Test it with ForceGame = "NavalBattle".
--
-- ===== The battle =====
-- Ships: clamp(ceil(players / 5), 2, 4), players split evenly. Roles in order: Helmsman (sits at the helm,
-- W/S speed, A/D steer), Port gunner, Starboard gunner, Loader, Loader.
-- Ramming: a ship that drives into another deals damage by closing speed (more with the bronze ram).
-- At 0 hull points a ship sinks. Players can swim (terrain water) and climb the ladders back aboard,
-- but SWIM_TIME seconds in the water knocks them out.
-- The last crew with players left wins. At the time limit, the crew with the most players left wins (tie: no one).
-- Ship.luau (child module) builds and sails the ships.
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
local Ship = require(script.Ship)

local NavalBattle = {}
NavalBattle.Name = "Naval Battle"
NavalBattle.Description = "The Colosseum floods! Crew your ship and sink the other fleets."

local TEAMS: { Ship.Team } = {
	{ name = "Corcyra", color = Color3.fromRGB(45, 110, 220) },
	{ name = "Corinth", color = Color3.fromRGB(210, 50, 45) },
	{ name = "Athens", color = Color3.fromRGB(235, 190, 60) },
	{ name = "Sparta", color = Color3.fromRGB(60, 160, 80) },
}
local CREW_SIZE = 5
local MIN_SHIPS = 2
local MAX_SHIPS = 4
local ROLE_NAMES = { "Helmsman", "Port gunner", "Starboard gunner", "Loader", "Loader" }
-- Studio-only test switch: ServerStorage attribute NavalTestRole = "Gunner" or "Loader" gives the first player of
-- every crew that role (so loading and spears can be tested with 1-2 players). Ignored in live servers.
local function roleSlot(slot: number): number
	if slot == 1 and RunService:IsStudio() then
		local test = ServerStorage:GetAttribute("NavalTestRole")
		if test == "Gunner" then
			return 2
		elseif test == "Loader" then
			return 4
		end
	end
	return slot
end
local BATTLE_TIME = 180 -- seconds before the round ends on time
local START_DELAY = 4 -- seconds after boarding before the helms work
local WATER_GRACE = 1.5 -- seconds after boarding before the swim timer starts
local SWIM_TIME = 15 -- seconds a player can stay in the water before being knocked out (resets back aboard)
local IN_WATER_MARGIN = 1.5 -- a player whose body centre is below the surface + this counts as in the water
local SPAWN_RING = 120 -- studs from the arena centre where ships start
local EDGE_MARGIN = 25 -- ships are pushed back this far inside the water's edge
local RAM_MIN_SPEED = 5 -- closing speed (studs/s) below which a bump does no damage
local RAM_DAMAGE = 3 -- damage per stud/s of closing speed when the bronze ram hits
local BUMP_DAMAGE = 1.5 -- damage per stud/s when any other part of the ship hits
local RAM_SELF_DAMAGE = 0.4 -- the rammer takes this much per stud/s
local RAM_COOLDOWN = 1 -- seconds between damage from the same ship pair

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
type Crew = { ship: Ship.Ship, team: Ship.Team, players: { Player }, velocity: Vector3 }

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

local function runBattle(ctx: any, center: Vector3, waterY: number, radius: number, swimLimit: number): { Player }
	-- per-player swim timer, shown only to that player under the status bar
	local swimTime: { [Player]: number } = {}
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
			label.Size = UDim2.fromOffset(320, 40)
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
		if label and label:IsA("TextLabel") then
			label.Text = text
		end
	end

	local arenas = workspace:FindFirstChild("Arenas")
	local folder = Instance.new("Folder")
	folder.Name = "NavalBattle"
	folder.Parent = arenas or workspace

	local players: { Player } = {}
	for _, player in ipairs(ctx.GetAlive()) do
		table.insert(players, player)
	end
	for i = #players, 2, -1 do
		local j = math.random(1, i)
		players[i], players[j] = players[j], players[i]
	end

	-- with crew bots on, all 4 ships always sail (bots fill the empty roles)
	local useBots = Bots.enabled()
	local shipCount = if useBots then MAX_SHIPS else math.clamp(math.ceil(#players / CREW_SIZE), MIN_SHIPS, MAX_SHIPS)
	local limit = radius - EDGE_MARGIN
	local ring = math.min(SPAWN_RING, limit - 20)
	local crews: { Crew } = {}
	local tags: { BillboardGui } = {}
	local connections: { RBXScriptConnection } = {}
	local winners: { Player } = {}
	local combat: Combat.Handle? = nil
	local bots: Bots.Handle? = nil

	local ok, err = pcall(function()
		-- ships on a ring, bows toward the centre
		for i = 1, shipCount do
			local angle = (i - 1) / shipCount * math.pi * 2 + math.pi / 4
			local pos = center + Vector3.new(math.cos(angle) * ring, 0, math.sin(angle) * ring)
			local cf = CFrame.lookAt(pos, Vector3.new(center.X, pos.Y, center.Z))
			local team = TEAMS[i]
			crews[i] =
				{ ship = Ship.new(i, team, cf, waterY, folder), team = team, players = {}, velocity = Vector3.zero }
		end

		-- players split evenly: 1st to ship 1, 2nd to ship 2, ...
		for n, player in ipairs(players) do
			table.insert(crews[(n - 1) % shipCount + 1].players, player)
		end

		-- board: helmsman and gunners sit at their stations, loaders stand on deck
		for _, crew in ipairs(crews) do
			local ship = crew.ship
			for rawSlot, player in ipairs(crew.players) do
				local slot = roleSlot(rawSlot)
				local role = ROLE_NAMES[slot] or "Loader"
				local seat: BasePart? = if slot == 1
					then ship.helm
					elseif slot <= 3 then ship.gunSeats[slot - 1]
					else nil
				local spot = if seat
					then seat.CFrame + Vector3.new(0, 3, 0)
					else ship.root.CFrame * ship.standSpots[(slot - 4) % #ship.standSpots + 1]
				if getHumanoid(player) then
					ctx.Teleport(player, spot)
					local tag = addRoleTag(player, role, crew.team)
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

		-- cannons, loading and spears (Combat.luau)
		local infos: { Combat.CrewInfo } = {}
		for index, crew in ipairs(crews) do
			local roles: { [Player]: string } = {}
			for rawSlot, player in ipairs(crew.players) do
				local slot = roleSlot(rawSlot)
				roles[player] = if slot == 1 then "Helmsman" elseif slot <= 3 then "Gunner" else "Loader"
			end
			infos[index] = { ship = crew.ship, players = crew.players, roles = roles }
		end

		-- crew bots in every role no player took
		if useBots then
			local slots: { Bots.CrewSlots } = {}
			for index, crew in ipairs(crews) do
				local occupied: { [number]: boolean } = {}
				for rawSlot in ipairs(crew.players) do
					occupied[roleSlot(rawSlot)] = true
				end
				slots[index] = { ship = crew.ship, team = crew.team, occupied = occupied }
			end
			bots = Bots.start({
				crews = slots,
				center = center,
				limit = limit,
				folder = folder,
				playerTargets = function(): { Bots.Target }
					local list: { Bots.Target } = {}
					for index, crew in ipairs(crews) do
						for _, player in ipairs(crew.players) do
							local root = ctx.IsAlive(player) and ctx.GetRoot(player)
							if root then
								table.insert(list, { root = root, crew = index })
							end
						end
					end
					return list
				end,
			})
		end
		local botHandle = bots
		combat = Combat.start({
			crews = infos,
			waterY = waterY,
			folder = folder,
			isAlive = function(player: Player): boolean
				return ctx.IsAlive(player)
			end,
			unseat = unseat,
			onSunk = function(target: number, by: number)
				ctx.SetStatus(crews[by].team.name .. " sank " .. crews[target].team.name .. " with cannon fire!")
				nextStatus = os.clock() + 3
			end,
			botLoaders = if botHandle then botHandle.loaders else nil,
			extraExclude = if botHandle then botHandle.folders else nil,
			onBotHit = if botHandle then botHandle.onHit else nil,
		})
		if botHandle and combat then
			botHandle.attach(combat.bot)
		end

		-- ramming: the ship that drives into another deals damage by its own speed toward it
		local lastHit: { [string]: number } = {}
		local function onTouch(crew: Crew, myPart: BasePart, other: BasePart)
			local model = other:FindFirstAncestorWhichIsA("Model")
			local index = model and model:GetAttribute("NavalShip")
			if type(index) ~= "number" or index == crew.ship.index then
				return
			end
			local target = crews[index]
			if not target or crew.ship.sinking or target.ship.sinking then
				return
			end
			local now = os.clock()
			local key = crew.ship.index .. ">" .. target.ship.index
			if lastHit[key] and now - lastHit[key] < RAM_COOLDOWN then
				return
			end
			local dir = target.ship.root.Position - crew.ship.root.Position
			dir = Vector3.new(dir.X, 0, dir.Z)
			if dir.Magnitude < 0.1 then
				return
			end
			local speedToward = crew.velocity:Dot(dir.Unit)
			if speedToward < RAM_MIN_SPEED then
				return
			end
			lastHit[key] = now
			local perSpeed = if myPart.Name == "Ram" or myPart.Name == "Bow" then RAM_DAMAGE else BUMP_DAMAGE
			if Ship.damage(target.ship, speedToward * perSpeed) then
				ctx.SetStatus(
					crew.team.name .. " rammed " .. target.team.name .. ". " .. target.team.name .. " is sinking!"
				)
				nextStatus = now + 3
			end
			if Ship.damage(crew.ship, speedToward * RAM_SELF_DAMAGE) then
				ctx.SetStatus(crew.team.name .. " is sinking!")
				nextStatus = now + 3
			end
		end
		for _, crew in ipairs(crews) do
			for _, part in ipairs(crew.ship.collisionParts) do
				table.insert(
					connections,
					part.Touched:Connect(function(other)
						onTouch(crew, part, other)
					end)
				)
			end
		end

		local crewed = 0
		for _, crew in ipairs(crews) do
			if #crew.players > 0 then
				crewed += 1
			end
		end
		local lastManStanding = crewed >= 2

		local boardTime = os.clock()
		local startTime = boardTime + START_DELAY
		ctx.SetStatus("Man your ships! Helmsman steers, gunners fire, loaders carry cannonballs and throw spears!")

		-- Studio only: how long ships, combat and bots take per frame (printed every 10 s)
		local measure = RunService:IsStudio()
		local perfSum, perfMax, perfFrames, perfNext = 0, 0, 0, os.clock() + 10

		while true do
			local dt = RunService.Heartbeat:Wait()
			local now = os.clock()
			local workStart = os.clock()

			for _, crew in ipairs(crews) do
				if crew.ship.root.Parent then
					crew.velocity = crew.ship.root.AssemblyLinearVelocity
				end
				Ship.step(crew.ship, dt, now, center, limit, now < startTime)
			end
			if combat then
				combat.step(dt, now, now < startTime)
			end
			if botHandle then
				botHandle.step(now)
			end
			if measure then
				local took = os.clock() - workStart
				perfSum += took
				perfMax = math.max(perfMax, took)
				perfFrames += 1
				if now >= perfNext then
					print(
						string.format(
							"Naval Battle perf: %d bots, ships+combat+bots %.2f ms avg, %.2f ms max per frame",
							if botHandle then botHandle.count() else 0,
							perfSum / math.max(perfFrames, 1) * 1000,
							perfMax * 1000
						)
					)
					perfSum, perfMax, perfFrames, perfNext = 0, 0, 0, now + 10
				end
			end

			-- players in the water have swimLimit seconds to get back aboard (the timer resets once they do)
			if now - boardTime > WATER_GRACE then
				for _, player in ipairs(ctx.GetAlive()) do
					local root = ctx.GetRoot(player)
					if root and root.Position.Y < waterY + IN_WATER_MARGIN then
						local t = (swimTime[player] or 0) + dt
						swimTime[player] = t
						if t >= swimLimit then
							setSwimText(player, nil)
							unseat(player)
							ctx.Eliminate(player)
						else
							setSwimText(player, string.format("Swim back aboard! %ds", math.ceil(swimLimit - t)))
						end
					elseif swimTime[player] then
						swimTime[player] = nil
						setSwimText(player, nil)
					end
				end
			end

			local crewsLeft = 0
			for _, crew in ipairs(crews) do
				if #aliveIn(ctx, crew) > 0 then
					crewsLeft += 1
				end
			end
			if lastManStanding and crewsLeft <= 1 then
				break
			elseif #ctx.GetAlive() == 0 then
				break
			end
			if now - startTime >= BATTLE_TIME then
				break
			end

			if now >= nextStatus and now >= startTime then
				nextStatus = now + 0.5
				local parts = {}
				for index, crew in ipairs(crews) do
					local hp = if crew.ship.sinking then "sinking" else tostring(math.ceil(crew.ship.hp))
					local botCount = if botHandle then botHandle.aliveCount(index) else 0
					local crewText = tostring(#aliveIn(ctx, crew))
						.. (if botCount > 0 then "+" .. botCount .. " bots" else "")
					table.insert(parts, string.format("%s %s (%s)", crew.team.name, hp, crewText))
				end
				local left = math.max(0, BATTLE_TIME - (now - startTime))
				table.insert(parts, string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60)))
				ctx.SetStatus(table.concat(parts, "  |  "))
			end
		end

		-- the crew with the most players left wins; a tie means no winner
		local best: Crew? = nil
		local bestCount = 0
		local tie = false
		for _, crew in ipairs(crews) do
			local count = #aliveIn(ctx, crew)
			if count > bestCount then
				best, bestCount, tie = crew, count, false
			elseif count == bestCount and count > 0 then
				tie = true
			end
		end
		if best and not tie then
			winners = aliveIn(ctx, best)
			ctx.SetStatus(best.team.name .. " rules the waves!")
		else
			ctx.SetStatus("No fleet won the sea battle!")
		end
		task.wait(2)
	end)
	if not ok then
		warn("Naval Battle battle error: " .. tostring(err))
	end

	-- remove ships before the game loop moves players (seated players would drag a ship along)
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	if combat then
		local stopped, stopErr = pcall(combat.stop)
		if not stopped then
			warn("Naval Battle combat cleanup error: " .. tostring(stopErr))
		end
	end
	if bots then
		local stopped, stopErr = pcall(bots.stop)
		if not stopped then
			warn("Naval Battle bot cleanup error: " .. tostring(stopErr))
		end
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
		winners = runBattle(ctx, center, level, waterRadius, if useTerrain then SWIM_TIME else 0)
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
