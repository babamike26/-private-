-- GameLoop (Script in ServerScriptService)
-- Runs the cycle: countdown on the Colosseum sand -> a mini game appears in the middle -> play
-- -> knocked-out players watch from the Emperor's Box -> reward winners -> everyone back to the sand.

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Studio-only fake test players (ServerStorage attribute TestBots = true). Does nothing on live servers.
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))

local MIN_PLAYERS = 1      -- players needed to start a round (raise to 2 when you publish)
local INTERMISSION = 15    -- seconds between games
local WIN_COINS = 10       -- coins for winning a round
local PLAY_COINS = 2       -- coins just for playing a round

-- Text shown at the top of everyone's screen
local status = ReplicatedStorage:FindFirstChild("Status")
if not status then
	status = Instance.new("StringValue")
	status.Name = "Status"
	status.Parent = ReplicatedStorage
end

local miniGamesFolder = ServerStorage:WaitForChild("MiniGames")
local lobby = workspace:WaitForChild("Lobby")
local lobbySpawn = lobby:WaitForChild("LobbySpawn")

local PlayerData = require(script.Parent:WaitForChild("PlayerData"))
PlayerData.start()
TestBots.start() -- bots bring their own leaderstats

local function getHumanoid(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- Put a player back in the Emperor's Box (where everyone spawns and waits)
local function sendToLobby(player)
	if player:GetAttribute("AdminMode") then
		return -- admins exploring are left where they are
	end
	local humanoid = getHumanoid(player)
	if humanoid and humanoid.Health > 0 then
		local pads = {}
		for _, s in ipairs(lobby:GetDescendants()) do
			if s:IsA("SpawnLocation") then
				table.insert(pads, s)
			end
		end
		local pad = pads[math.random(1, #pads)] or lobbySpawn
		local spread = CFrame.new((math.random() - 0.5) * (pad.Size.X - 4), 3, (math.random() - 0.5) * (pad.Size.Z - 2))
		player.Character:PivotTo(pad.CFrame * spread)
	end
end

-- Put a knocked-out player in the Emperor's Box to watch
local function sendToViewerBox(player)
	if player:GetAttribute("AdminMode") then
		return
	end
	local spot = lobby:FindFirstChild("ViewerSpot", true)
	if spot and player.Character then
		local offset = CFrame.new(math.random(-16, 16), 3, math.random(-3, 2))
		player.Character:PivotTo(spot.CFrame * offset)
	end
end

local function setRoundState(player, state)
	player:SetAttribute("RoundState", state)
	-- Bot attributes live in a server-only table.
	if typeof(player) == "table" and player.Character then
		player.Character:SetAttribute("RoundState", state)
	end
end

-- The "context" is a toolbox every mini game gets: who is playing, who is still in, and helpers.
local function makeContext(participants)
	local ctx = {}
	local alive = {}
	local connections = {}

	ctx.Players = participants
	ctx.FloorY = 1.4 -- top of the arena sand: mini games build on this by default
	ctx.StartCount = #participants

	for _, player in ipairs(participants) do
		alive[player] = true
		setRoundState(player, "in")
		local humanoid = getHumanoid(player)
		if humanoid then
			table.insert(connections, humanoid.Died:Connect(function()
				alive[player] = nil
				setRoundState(player, "out")
			end))
		end
	end
	table.insert(connections, Players.PlayerRemoving:Connect(function(player)
		alive[player] = nil
	end))

	function ctx.GetAlive()
		local list = {}
		for player in pairs(alive) do
			table.insert(list, player)
		end
		return list
	end

	function ctx.IsAlive(player)
		return alive[player] == true
	end

	-- Knock a player out of the round: they go up to the Emperor's Box to watch
	function ctx.Eliminate(player)
		if alive[player] then
			alive[player] = nil
			setRoundState(player, "out")
			sendToViewerBox(player)
		end
	end

	function ctx.SetStatus(text)
		status.Value = text
	end

	function ctx.Teleport(player, cframe)
		if player.Character then
			player.Character:PivotTo(cframe)
		end
	end

	function ctx.GetRoot(player)
		return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	end

	-- Keep going while 2+ players are in (or, in a solo game, while you're still in)
	function ctx.ShouldContinue()
		local count = #ctx.GetAlive()
		if ctx.StartCount >= 2 then
			return count >= 2
		end
		return count >= 1
	end

	function ctx.Cleanup()
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
	end

	return ctx
end

-- Game rotation: a shuffled playlist ("bag"). Every mini game plays once, in random order, before any
-- game repeats. When a new playlist starts, its first two games can't be either of the last two games
-- played, so a game never comes back within 2 rounds, even across playlists.
local NO_REPEAT_WITHIN = 2
local playlist: { ModuleScript } = {}
local recentGames: { ModuleScript } = {} -- newest first, at most NO_REPEAT_WITHIN long

local function currentGames(): { ModuleScript }
	local games = {}
	for _, module in ipairs(miniGamesFolder:GetChildren()) do
		if module:IsA("ModuleScript") then
			table.insert(games, module)
		end
	end
	return games
end

-- builds the next playlist one slot at a time: each slot gets a random game that wasn't one of the
-- previous NO_REPEAT_WITHIN games (counting the end of the last playlist), when there is one
local function refillPlaylist()
	local remaining = currentGames()
	local window = table.clone(recentGames) -- newest first
	local games = {}
	while #remaining > 0 do
		local candidates = {}
		for i, module in ipairs(remaining) do
			if not table.find(window, module) then
				table.insert(candidates, i)
			end
		end
		if #candidates == 0 then
			-- too few games to avoid every repeat: at least never the same game twice in a row
			for i, module in ipairs(remaining) do
				if module ~= window[1] then
					table.insert(candidates, i)
				end
			end
		end
		local index = if #candidates > 0
			then candidates[math.random(1, #candidates)]
			else math.random(1, #remaining) -- only one game left in the playlist
		local module = table.remove(remaining, index)
		table.insert(games, module)
		table.insert(window, 1, module)
		while #window > NO_REPEAT_WITHIN do
			table.remove(window)
		end
	end
	playlist = games
end

local function nextGame(): ModuleScript?
	for _ = 1, 2 do
		while #playlist > 0 do
			local module = table.remove(playlist, 1)
			-- skip games that were removed from MiniGames since the playlist was made
			if module.Parent == miniGamesFolder then
				return module
			end
		end
		refillPlaylist()
	end
	return nil
end

local function rememberGame(module: ModuleScript)
	local i = table.find(recentGames, module)
	if i then
		table.remove(recentGames, i)
	end
	table.insert(recentGames, 1, module)
	while #recentGames > NO_REPEAT_WITHIN do
		table.remove(recentGames)
	end
end

-- Main loop
ReplicatedStorage:SetAttribute("RoundMode", "")
while true do
	while #Players:GetPlayers() < MIN_PLAYERS do
		status.Value = "Waiting for players..."
		task.wait(1)
	end

	for _, player in ipairs(TestBots.allPlayers()) do
		setRoundState(player, nil)
	end
	for i = INTERMISSION, 1, -1 do
		status.Value = "Next game in " .. i
		task.wait(1)
	end

	-- Pick the next mini game from the shuffled playlist (see "Game rotation" above)
	local chosenModule: ModuleScript
	-- Testing switch: set ServerStorage attribute ForceGame to a mini game's name to always play it (leave blank normally)
	local forced = ServerStorage:GetAttribute("ForceGame")
	local forcedModule = if type(forced) == "string" and forced ~= "" then miniGamesFolder:FindFirstChild(forced) else nil
	if forcedModule and forcedModule:IsA("ModuleScript") then
		chosenModule = forcedModule -- testing only: doesn't use up the playlist
	else
		local picked = nextGame()
		if not picked then
			status.Value = "No mini games found"
			task.wait(5)
			continue
		end
		chosenModule = picked
		rememberGame(chosenModule)
	end
	local miniGame = require(chosenModule)

	-- Everyone alive on the sand plays (test bots too, in Studio)
	local participants = {}
	for _, player in ipairs(TestBots.allPlayers()) do
		local humanoid = getHumanoid(player)
		if humanoid and humanoid.Health > 0 and not player:GetAttribute("AdminMode") then -- admins exploring sit out
			table.insert(participants, player)
		end
	end
	if #participants == 0 then
		continue
	end

	status.Value = miniGame.Name .. "! " .. miniGame.Description
	task.wait(4)

	ReplicatedStorage:SetAttribute("RoundMode", chosenModule.Name)
	local ctx = makeContext(participants)
	TestBots.roundStarted(ctx)
	local ok, result = pcall(miniGame.Run, ctx)
	ReplicatedStorage:SetAttribute("RoundMode", "")
	TestBots.roundEnded()
	ctx.Cleanup()
	if not ok then
		warn("Mini game error: " .. tostring(result))
	end
	local winners = (ok and type(result) == "table") and result or {}

	-- Everyone (players in the game and in the Emperor's Box) back to the sand
	for _, player in ipairs(TestBots.allPlayers()) do
		sendToLobby(player)
	end

	-- Rewards
	for _, player in ipairs(participants) do
		if player.Parent then
			PlayerData.addCoins(player, PLAY_COINS)
		end
	end
	local names = {}
	for _, player in ipairs(winners) do
		if player.Parent then
			setRoundState(player, "won")
			PlayerData.addWin(player)
			PlayerData.addCoins(player, WIN_COINS)
			table.insert(names, player.DisplayName)
		end
	end
	if ok then
		for _, player in ipairs(participants) do
			PlayerData.finishRound(player, chosenModule.Name, table.find(winners, player) ~= nil)
		end
	end
	if #names > 0 then
		status.Value = "Winner: " .. table.concat(names, ", ") .. "!"
	else
		status.Value = "Nobody won this time!"
	end
	task.wait(5)
end
