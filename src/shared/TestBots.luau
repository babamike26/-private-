--!strict
-- TestBots (ModuleScript in ReplicatedStorage, server use only)
-- Fake test players for solo playtests in Studio. Each bot has a gamertag, a character that spawns in the
-- Emperor's Box like a real player, Wins/Coins leaderstats, and plays every mini game as a "simple mover":
-- it wanders around, steers away from lava, water and drops, jumps when stuck, and gets knocked out,
-- wins or loses like anyone else.
--
-- Studio only: bots never exist on a live Roblox server (RunService:IsStudio() is false there).
-- Turn them on with the ServerStorage attribute TestBots = true (15 bots) or a number (1-20), or during a
-- playtest with the "Test players" button in the admin panel (AdminServer calls TestBots.setEnabled).
-- ReplicatedStorage attribute TestBotsOn tells clients whether they are on (for the button text).
--
-- Bots are not real Player objects. A bot is a table that answers the parts of the Player API the mini games
-- use (Name, DisplayName, UserId, Character, Parent, Get/SetAttribute, FindFirstChild("leaderstats"),
-- FindFirstChildOfClass("Backpack")). Code that needs a real Player (RemoteEvent:FireClient,
-- Part:SetNetworkOwner, Players:GetPlayerFromCharacter) goes through the helpers below instead.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local TestBots = {}

local DEFAULT_COUNT = 15
local MAX_COUNT = 20
local RESPAWN_DELAY = 4
local THINK = 0.4 -- seconds between a bot's movement decisions
local WANDER = 28 -- studs a bot looks around for its next spot
local MAX_DROP = 7 -- a bot won't walk to a spot more than this far below its feet
local ARENA_RADIUS = 205 -- keep wander spots inside the arena wall (r 220) while on the arena floor
local PATH_REFRESH = 5 -- seconds before a bot following a route works it out again
local PATH_AGENT = {
	AgentRadius = 2,
	AgentHeight = 5,
	AgentCanJump = true,
	AgentCanClimb = true, -- ladders (TrussParts)
	WaypointSpacing = 5,
}

local GAMERTAGS = {
	"xX_SandStorm_Xx",
	"LavaLeaper2009",
	"CaesarSalad_77",
	"GladiatorGabe",
	"NoobSlayer_Rex",
	"TileTapperTina",
	"Spartacus_Jr",
	"PixelPompeii",
	"MaximusMeme",
	"BricksByBrutus",
	"ToastyTitus",
	"ColosseumKid",
	"RoboRomulus",
	"JuliusSneezer",
	"OliveOilOllie",
	"NeroNoScope",
	"AquaductAva",
	"MinotaurMilo",
	"VestaVibes",
	"CenturionCam",
}

local SKIN = {
	Color3.fromRGB(255, 204, 153),
	Color3.fromRGB(234, 184, 146),
	Color3.fromRGB(204, 142, 105),
	Color3.fromRGB(160, 106, 72),
	Color3.fromRGB(124, 82, 56),
	Color3.fromRGB(86, 58, 40),
}
local SHIRTS = {
	Color3.fromRGB(196, 40, 28),
	Color3.fromRGB(13, 105, 172),
	Color3.fromRGB(75, 151, 75),
	Color3.fromRGB(245, 205, 48),
	Color3.fromRGB(107, 50, 124),
	Color3.fromRGB(218, 133, 65),
	Color3.fromRGB(27, 42, 53),
	Color3.fromRGB(242, 243, 243),
}

-- ===== the fake player object =====

type Signal = { Connect: (any, any) -> { Disconnect: (any) -> () } }
local DEAD_SIGNAL: Signal = {
	Connect = function()
		return { Disconnect = function() end }
	end,
}

local BotPlayer = {}
BotPlayer.__index = BotPlayer
BotPlayer.__tostring = function(self: any): string
	return self.Name
end

function BotPlayer.GetAttribute(self: any, name: string): any
	return self._attributes[name]
end

function BotPlayer.SetAttribute(self: any, name: string, value: any)
	self._attributes[name] = value
end

function BotPlayer.GetAttributes(self: any): { [string]: any }
	return table.clone(self._attributes)
end

-- children of a bot (leaderstats, Backpack, ObjectValues the games add) live in its folder in ServerStorage
function BotPlayer.FindFirstChild(self: any, name: string): Instance?
	return self._folder:FindFirstChild(name)
end

function BotPlayer.WaitForChild(self: any, name: string): Instance?
	return BotPlayer.FindFirstChild(self, name)
end

function BotPlayer.FindFirstChildOfClass(self: any, className: string): Instance?
	return self._folder:FindFirstChildOfClass(className)
end

function BotPlayer.FindFirstChildWhichIsA(self: any, className: string): Instance?
	return self._folder:FindFirstChildWhichIsA(className)
end

function BotPlayer.GetChildren(self: any): { Instance }
	return self._folder:GetChildren()
end

function BotPlayer.IsA(_self: any, className: string): boolean
	return className == "Player" or className == "Instance"
end

function BotPlayer.GetAttributeChangedSignal(): Signal
	return DEAD_SIGNAL
end

function BotPlayer.GetPropertyChangedSignal(): Signal
	return DEAD_SIGNAL
end

function BotPlayer.DistanceFromCharacter(self: any, point: Vector3): number
	local root = self.Character and self.Character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then (root.Position - point).Magnitude else 0
end

function BotPlayer.Kick() end

-- ===== state =====

local bots: { any } = {}
local byModel: { [Model]: any } = {}
local started = false
local generation = 0 -- bumps on every start/stop so loops from an earlier start end
local round: any = nil -- the ctx of the round being played, or nil between rounds
local goal: ((bot: any, pos: Vector3) -> Vector3?)? = nil -- a mini game's "go here" for this round
local goalOptions: { pathTo: Vector3? } = {}
local dataFolder: Folder? = nil

function TestBots.enabled(): boolean
	if not RunService:IsStudio() then
		return false
	end
	local value = ServerStorage:GetAttribute("TestBots")
	return value == true or (type(value) == "number" and value > 0)
end

local function wantedCount(): number
	local value = ServerStorage:GetAttribute("TestBots")
	if type(value) == "number" then
		return math.clamp(math.floor(value), 1, MAX_COUNT)
	end
	return DEFAULT_COUNT
end

-- ===== helpers for game code (safe with or without bots) =====

function TestBots.isBot(player: any): boolean
	return type(player) == "table" and getmetatable(player) == BotPlayer
end

-- every real player plus the bots
function TestBots.allPlayers(): { any }
	local list: { any } = Players:GetPlayers()
	for _, bot in ipairs(bots) do
		table.insert(list, bot)
	end
	return list
end

-- Players:GetPlayerFromCharacter that also finds bots
function TestBots.playerFromCharacter(model: Instance?): any
	if not model then
		return nil
	end
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		return player
	end
	return if model:IsA("Model") then byModel[model] else nil
end

-- where to parent something "inside the player" (an ObjectValue for a client script, say): the player itself,
-- or a bot's folder in ServerStorage
function TestBots.container(player: any): Instance
	if typeof(player) == "Instance" then
		return player
	end
	return player._folder
end

-- RemoteEvent:FireClient that skips bots (they have no client)
function TestBots.fireClient(remote: RemoteEvent, player: any, ...: any)
	if typeof(player) == "Instance" then
		remote:FireClient(player, ...)
	end
end

-- Part:SetNetworkOwner that gives a bot's parts to the server
function TestBots.setNetworkOwner(part: BasePart, player: any)
	if typeof(player) == "Instance" then
		part:SetNetworkOwner(player)
	else
		part:SetNetworkOwner(nil)
	end
end

-- the "Push" knockback the games send to a player's client, done on the server for a bot
function TestBots.push(bot: any, velocity: Vector3)
	local character = bot.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	humanoid.PlatformStand = true
	root.AssemblyLinearVelocity = velocity
	task.delay(0.35, function()
		if humanoid.Parent then
			humanoid.PlatformStand = false
		end
	end)
end

-- ===== spawning =====

local function lobbySpot(): CFrame
	local lobby = workspace:FindFirstChild("Lobby")
	local pads: { BasePart } = {}
	if lobby then
		for _, s in ipairs(lobby:GetDescendants()) do
			if s:IsA("SpawnLocation") then
				table.insert(pads, s)
			end
		end
	end
	local pad: BasePart? = pads[math.random(1, math.max(1, #pads))]
	if not pad and lobby then
		local spawn = lobby:FindFirstChild("LobbySpawn")
		pad = if spawn and spawn:IsA("BasePart") then spawn else nil
	end
	if not pad then
		return CFrame.new(0, 70, 245)
	end
	local spread =
		CFrame.new((math.random() - 0.5) * math.max(0, pad.Size.X - 4), 3, (math.random() - 0.5) * math.max(0, pad.Size.Z - 2))
	return pad.CFrame * spread
end

local function spawnCharacter(bot: any)
	local old = bot.Character
	if old then
		byModel[old] = nil
		old:Destroy()
		bot.Character = nil
	end
	local description = Instance.new("HumanoidDescription")
	local skin = SKIN[math.random(1, #SKIN)]
	local shirt = SHIRTS[math.random(1, #SHIRTS)]
	local pants = SHIRTS[math.random(1, #SHIRTS)]
	description.HeadColor = skin
	description.LeftArmColor = skin
	description.RightArmColor = skin
	description.TorsoColor = shirt
	description.LeftLegColor = pants
	description.RightLegColor = pants
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		ok, model = pcall(function()
			return (Players :: any):CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
		end)
	end
	if not ok or not model then
		warn("[TestBots] could not make a character for " .. bot.Name .. ": " .. tostring(model))
		return
	end
	local character = model :: Model
	character.Name = bot.Name
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayName = bot.DisplayName
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.NameDisplayDistance = 120
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
	character:SetAttribute("TestBot", true)
	character:PivotTo(lobbySpot())
	character.Parent = workspace
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root:SetNetworkOwner(nil)
	end
	bot.Character = character
	byModel[character] = bot
	bot._lastPos = nil
	bot._stuck = 0
	humanoid.Died:Connect(function()
		task.delay(RESPAWN_DELAY, function()
			if bot.Character == character and started and bot.Parent then
				spawnCharacter(bot)
			end
		end)
	end)
end

local function newBot(index: number): any
	local name = GAMERTAGS[index] or ("TestBot" .. index)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = dataFolder

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Parent = leaderstats
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = leaderstats
	leaderstats.Parent = folder

	local backpack = Instance.new("Backpack")
	backpack.Parent = folder

	local bot = setmetatable({
		Name = name,
		DisplayName = name,
		UserId = -index,
		Parent = Players, -- "still in the server", like a real player
		Character = nil :: Model?,
		Backpack = backpack,
		Team = nil,
		IsTestBot = true,
		CharacterAdded = DEAD_SIGNAL,
		CharacterRemoving = DEAD_SIGNAL,
		_attributes = {},
		_folder = folder,
	}, BotPlayer)
	return bot
end

-- ===== simple mover brain =====

local function isHazard(result: RaycastResult): boolean
	local material = result.Material
	if material == Enum.Material.CrackedLava or material == Enum.Material.Water then
		return true
	end
	local name = string.lower(result.Instance.Name)
	return string.find(name, "lava") ~= nil
		or string.find(name, "water") ~= nil
		or string.find(name, "acid") ~= nil
		or string.find(name, "kill") ~= nil
end

local function groundAt(point: Vector3, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = false
	return workspace:Raycast(point + Vector3.new(0, 6, 0), Vector3.new(0, -60, 0), params)
end

local function characterList(): { Instance }
	local list: { Instance } = {}
	for _, p in ipairs(TestBots.allPlayers()) do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

-- follow a PathfindingService route to `destination` (stairs, ramps, ladders). Works the route out in the
-- background and again every PATH_REFRESH seconds or when the bot is stuck. Returns false when there is no route
-- (yet), so the caller can do something simpler.
local function followPath(bot: any, humanoid: Humanoid, pos: Vector3, destination: Vector3): boolean
	local now = os.clock()
	if not bot._computing and (bot._path == nil or now - (bot._pathAt or 0) > PATH_REFRESH or bot._stuck >= 4) then
		bot._computing = true
		task.spawn(function()
			local path = PathfindingService:CreatePath(PATH_AGENT)
			local ok = pcall(function()
				path:ComputeAsync(pos, destination)
			end)
			bot._computing = false
			bot._pathAt = os.clock()
			if ok and path.Status == Enum.PathStatus.Success then
				bot._path = path:GetWaypoints()
				bot._wp = 2
			else
				bot._path = nil
			end
		end)
	end
	local waypoints = bot._path
	if not waypoints then
		return false
	end
	local wp = waypoints[bot._wp]
	while wp do
		local flat = Vector3.new(wp.Position.X - pos.X, 0, wp.Position.Z - pos.Z).Magnitude
		if flat < 2.5 and math.abs(wp.Position.Y - (pos.Y - 3)) < 4 then
			bot._wp += 1
			wp = waypoints[bot._wp]
		else
			break
		end
	end
	if not wp then
		bot._path = nil -- reached the end: work out a new route next time if still not there
		return false
	end
	if bot._pushing then
		bot._pushing = false
		humanoid:Move(Vector3.zero)
	end
	if wp.Action == Enum.PathWaypointAction.Jump then
		humanoid.Jump = true
	end
	humanoid:MoveTo(wp.Position)
	return true
end

local function think(bot: any, ignore: { Instance })
	local character = bot.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return
	end
	local inRound = round ~= nil and round.IsAlive(bot)
	if not inRound then
		-- waiting in the box: stand still
		if bot._idle ~= true then
			humanoid:Move(Vector3.zero)
			humanoid:MoveTo(root.Position)
			bot._idle = true
			bot._pushing = false
		end
		return
	end
	bot._idle = false
	if humanoid.Sit or humanoid.PlatformStand then
		return -- riding something the game controls (ship, balloon, ball)
	end

	local pos = root.Position
	-- stuck check: barely moved since the last think -> jump
	if bot._lastPos and (bot._lastPos - pos).Magnitude < 0.6 then
		bot._stuck += 1
	else
		bot._stuck = 0
	end
	bot._lastPos = pos
	if bot._stuck >= 3 or math.random() < 0.06 then
		humanoid.Jump = true
	end

	-- the mini game gave the bots a goal (climb this ladder, reach that platform): push straight at it.
	-- Pressing into a TrussPart makes a Humanoid climb it.
	local target = goal and goal(bot, pos)
	if target and goalOptions.pathTo and followPath(bot, humanoid, pos, goalOptions.pathTo) then
		return
	end
	if target then
		bot._pushing = true
		local away = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
		local climbing = humanoid:GetState() == Enum.HumanoidStateType.Climbing
		if climbing then
			bot._stuck = 0
			bot._detours = 0
		end
		if (bot._detourUntil or 0) > os.clock() then
			humanoid:Move(bot._detour)
		elseif bot._stuck >= 3 and not climbing then
			-- blocked by a wall or a crowd: sidestep (alternating sides, longer each time), then try again
			bot._detours = (bot._detours or 0) + 1
			local side = Vector3.new(-away.Z, 0, away.X)
			side = if side.Magnitude > 0.1 then side.Unit else Vector3.xAxis
			local dir = if bot._detours % 2 == 0 then 1 else -1
			bot._detour = (side * dir - (if away.Magnitude > 0.1 then away.Unit else Vector3.zero) * 0.3).Unit
			bot._detourUntil = os.clock() + math.min(3, 0.8 + bot._detours * 0.4)
			bot._stuck = 0
			humanoid:Move(bot._detour)
			humanoid.Jump = true
		elseif away.Magnitude > 0.05 then
			humanoid:Move(away.Unit)
			if away.Magnitude < 5 and not climbing then
				humanoid.Jump = true -- hop onto the ladder
			end
		end
		return
	end
	if bot._pushing then
		bot._pushing = false
		humanoid:Move(Vector3.zero)
	end

	local here = groundAt(pos, ignore)
	local onHazard = here ~= nil and isHazard(here)
	target = bot._target :: Vector3?
	local needNew = target == nil
		or onHazard
		or bot._stuck >= 4
		or (Vector3.new(target.X, pos.Y, target.Z) - pos).Magnitude < 3
		or math.random() < 0.12
	if not needNew then
		humanoid:MoveTo(target :: Vector3)
		return
	end

	local feet = pos.Y - 3
	local best: Vector3? = nil
	local bestScore = -math.huge
	for _ = 1, 8 do
		local angle = math.random() * math.pi * 2
		local dist = math.random(6, WANDER)
		local probe = pos + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		local flat = Vector2.new(probe.X, probe.Z)
		if flat.Magnitude > ARENA_RADIUS and Vector2.new(pos.X, pos.Z).Magnitude <= ARENA_RADIUS then
			probe = pos + (Vector3.new(-pos.X, 0, -pos.Z).Unit * dist)
		end
		local hit = groundAt(probe, ignore)
		if hit and not isHazard(hit) and hit.Position.Y > feet - MAX_DROP then
			-- prefer higher ground (rising lava/water games) with some randomness
			local score = hit.Position.Y - feet + math.random() * 6
			if score > bestScore then
				best, bestScore = hit.Position, score
			end
		end
	end
	bot._target = best
	if best then
		if best.Y > feet + 1.5 then
			humanoid.Jump = true
		end
		humanoid:MoveTo(best)
	else
		humanoid:MoveTo(pos) -- nowhere safe nearby: hold still
	end
end

-- ===== lifecycle (called by GameLoop) =====

local function publish()
	game:GetService("ReplicatedStorage"):SetAttribute("TestBotsOn", started)
end

function TestBots.start()
	if started or not TestBots.enabled() then
		publish()
		return
	end
	started = true
	generation += 1
	local myGeneration = generation
	local folder = Instance.new("Folder")
	folder.Name = "TestBotData"
	folder.Parent = ServerStorage
	dataFolder = folder
	for i = 1, wantedCount() do
		local bot = newBot(i)
		table.insert(bots, bot)
		task.spawn(spawnCharacter, bot)
	end
	task.spawn(function()
		while started and generation == myGeneration do
			local ignore = characterList()
			for _, bot in ipairs(bots) do
				local ok, err = pcall(think, bot, ignore)
				if not ok then
					warn("[TestBots] " .. bot.Name .. ": " .. tostring(err))
				end
			end
			task.wait(THINK)
		end
	end)
	-- watchdog: a bot whose character fell out of the world gets a new one
	task.spawn(function()
		while started and generation == myGeneration do
			task.wait(2)
			for _, bot in ipairs(bots) do
				local character = bot.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if character and (character.Parent == nil or not root) and not bot._respawning then
					bot._respawning = true
					task.delay(RESPAWN_DELAY, function()
						bot._respawning = nil
						if started and bot.Parent then
							spawnCharacter(bot)
						end
					end)
				end
			end
		end
	end)
	publish()
	print(("[TestBots] %d test bots spawned (Studio only)"):format(#bots))
end

-- remove every bot (knocked out of a running round first, so the round counts them as out)
function TestBots.stop()
	if not started then
		publish()
		return
	end
	started = false
	generation += 1
	local list = bots
	bots = {}
	for _, bot in ipairs(list) do
		if round and round.IsAlive(bot) then
			pcall(round.Eliminate, bot)
		end
		local character = bot.Character
		if character then
			byModel[character] = nil
			character:Destroy()
		end
		bot.Character = nil
		bot.Parent = nil -- gone from the server, like a player who left
	end
	if dataFolder then
		dataFolder:Destroy()
		dataFolder = nil
	end
	publish()
	print("[TestBots] test bots removed")
end

-- the admin panel's on/off button (Studio only; ignored on live servers)
function TestBots.setEnabled(on: boolean)
	if not RunService:IsStudio() then
		return
	end
	if on then
		local value = ServerStorage:GetAttribute("TestBots")
		if not (value == true or (type(value) == "number" and value > 0)) then
			ServerStorage:SetAttribute("TestBots", DEFAULT_COUNT)
		end
		TestBots.start()
	else
		TestBots.stop()
	end
end

function TestBots.list(): { any }
	return table.clone(bots)
end

-- the GameLoop tells the bots when a round runs, so they only wander while they are in it
function TestBots.roundStarted(ctx: any)
	round = ctx
	for _, bot in ipairs(bots) do
		bot._target = nil
		bot._stuck = 0
	end
end

function TestBots.roundEnded()
	round = nil
	goal = nil
	goalOptions = {}
	for _, bot in ipairs(bots) do
		bot._path = nil
	end
end

-- a mini game can steer the bots for this round (cleared when the round ends):
--   fn(bot, position) returns where to head (the bot runs straight at it, climbing a TrussPart it runs into),
--   or nil to wander.
--   options.pathTo: while fn returns a target, follow a PathfindingService route to this point instead
--   (stairs, ramps, ladders); fn's target is the fallback when no route is found.
function TestBots.setGoal(fn: ((bot: any, pos: Vector3) -> Vector3?)?, options: { pathTo: Vector3? }?)
	goal = fn
	goalOptions = options or {}
	for _, bot in ipairs(bots) do
		bot._path = nil
	end
end

return TestBots
