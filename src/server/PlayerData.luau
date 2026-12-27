--!strict
local PlayerData = {}
local sessions: { [Player]: any } = {}
local rules: any
local store: any
local server: string
local pause: (number) -> ()
local serial = 0
local closing = false

function PlayerData.configure(profileRules: any, backend: any, serverId: string, backoff: (number) -> ())
	rules, store, server, pause = profileRules, backend, serverId, backoff
end

local function update(s: any, transform: (any) -> any): (boolean, any)
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return store:UpdateAsync(s.key, transform)
		end)
		if ok then
			return true, result
		end
		if attempt < 3 then
			pause(2 ^ (attempt - 1))
		end
	end
	return false, nil
end

local function temporary(s: any)
	s.persistent = false
	warn(`PlayerData {s.key}: store or session lock unavailable. Progress is temporary.`)
end

local function display(s: any)
	s.stats.Wins.Value = s.data.wins
	s.stats.Coins.Value = s.data.coins
end

function PlayerData.join(player: Player)
	if closing or sessions[player] or type(player) == "table" then
		return
	end
	local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	stats.Name = "leaderstats"
	for _, name in { "Wins", "Coins" } do
		local value = stats:FindFirstChild(name) or Instance.new("IntValue")
		value.Name = name
		value.Parent = stats
	end
	stats.Parent = player
	serial += 1
	local s: any = {
		key = tostring(player.UserId),
		id = server .. "/" .. tostring(serial),
		stats = stats,
		data = rules.repair(nil),
		busy = true,
		loaded = false,
		persistent = false,
	}
	sessions[player] = s
	display(s)
	if store then
		local ok, data = update(s, function(raw)
			return rules.claim(raw, server, s.id, os.time())
		end)
		if ok and rules.owns(data, server, s.id) then
			data = rules.repair(data)
			data.coins = rules.count(data.coins + s.data.coins)
			data.wins = rules.count(data.wins + s.data.wins)
			s.data = data
			s.persistent = true
		else
			temporary(s)
		end
	end
	s.loaded = true
	s.busy = false
	if not s.leaving then
		display(s)
	end
end

function PlayerData.get(player: Player): any
	local s = sessions[player]
	return if s then s.data else nil
end

function PlayerData.isLoaded(player: Player): boolean
	local s = sessions[player]
	return s ~= nil and s.loaded
end

local function change(player: any, field: string, stat: string, delta: number): boolean
	if type(player) == "table" then
		local folder = player:FindFirstChild("leaderstats")
		local value = folder and folder:FindFirstChild(stat)
		if not value or value.Value + delta < 0 then
			return false
		end
		value.Value = rules.count(value.Value + delta)
		return true
	end
	local s = sessions[player]
	if not s or s.leaving or s.data[field] + delta < 0 then
		return false
	end
	s.data[field] = rules.count(s.data[field] + delta)
	display(s)
	return true
end

function PlayerData.addCoins(player: any, n: number)
	change(player, "coins", "Coins", rules.count(n))
end

function PlayerData.addWin(player: any)
	change(player, "wins", "Wins", 1)
end

function PlayerData.spendCoins(player: any, n: number): boolean
	return rules.count(n) == n and n > 0 and change(player, "coins", "Coins", -n)
end

local function save(s: any, release: boolean)
	if not s.persistent or s.busy then
		return
	end
	s.busy = true
	local coins, wins = s.data.coins, s.data.wins
	local ok, result = update(s, function(raw)
		if not rules.owns(raw, server, s.id) then
			return nil
		end
		local data = rules.repair(raw)
		data.coins, data.wins = coins, wins
		data.lock = if release then nil else { server = server, session = s.id, time = os.time() }
		return data
	end)
	s.busy = false
	if not ok then
		warn(`PlayerData {s.key}: save failed after retries`)
	elseif not result then
		temporary(s)
	end
end

function PlayerData.leave(player: Player)
	local s = sessions[player]
	if not s or s.leaving then
		return
	end
	s.leaving = true
	while s.busy do
		task.wait()
	end
	save(s, true)
	sessions[player] = nil
end

function PlayerData.autosave()
	for _, s in sessions do
		if not s.leaving then
			task.spawn(save, s, false)
		end
	end
end

function PlayerData.close()
	closing = true
	for player in table.clone(sessions) do
		task.spawn(PlayerData.leave, player)
	end
	while next(sessions) do
		task.wait()
	end
end

function PlayerData.start()
	local players = game:GetService("Players")
	local profileRules = require(game:GetService("ReplicatedStorage"):WaitForChild("PlayerDataRules"))
	local backend = nil
	local id = game.JobId
	if
		not game:GetService("RunService"):IsStudio()
		or game:GetService("ServerStorage"):GetAttribute("SaveInStudio") == true
	then
		if id == "" then
			id = game:GetService("HttpService"):GenerateGUID(false)
		end
		local ok, result = pcall(function()
			return game:GetService("DataStoreService"):GetDataStore("PlayerData")
		end)
		if ok then
			backend = result
		else
			warn("PlayerData unavailable. Progress is temporary.")
		end
	end
	PlayerData.configure(profileRules, backend, id, task.wait)
	players.PlayerRemoving:Connect(PlayerData.leave)
	game:BindToClose(PlayerData.close)
	players.PlayerAdded:Connect(PlayerData.join)
	for _, player in players:GetPlayers() do
		task.spawn(PlayerData.join, player)
	end
	task.spawn(function()
		while not closing do
			task.wait(120)
			if not closing then
				PlayerData.autosave()
			end
		end
	end)
end

return PlayerData
