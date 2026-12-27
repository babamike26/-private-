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

local function update(s: any, transform: (any) -> any, attempts: number?): (boolean, any)
	local limit = attempts or 3
	for attempt = 1, limit do
		local ok, result = pcall(function()
			return store:UpdateAsync(s.key, transform)
		end)
		if ok then
			return true, result
		end
		if attempt < limit then
			pause(2 ^ (attempt - 1))
		end
	end
	return false, nil
end

local function temporary(s: any)
	s.persistent = false
	s.loaded = false
	warn(`PlayerData {s.key}: store or session lock unavailable. Progress is temporary.`)
end

local function display(s: any)
	s.stats.Wins.Value = s.data.wins
	s.stats.Coins.Value = s.data.coins
end

local function showEquipment(s: any)
	for _, slot in rules.shop.slots do
		s.player:SetAttribute("Cosmetic_" .. slot, s.data.equipped[slot] or "")
	end
end

local function claim(s: any, attempts: number)
	s.busy = true
	local ok, data = update(s, function(raw)
		return rules.claim(raw, server, s.id, os.time())
	end, attempts)
	s.busy = false
	if not ok or not rules.owns(data, server, s.id) then
		return
	end
	data = rules.repair(data)
	data.coins = rules.count(data.coins + s.data.coins)
	data.wins = rules.count(data.wins + s.data.wins)
	rules.shop.grant(data)
	for _, round in s.pendingRounds do
		rules.shop.finishRound(data, round.mode, round.won)
	end
	table.clear(s.pendingRounds)
	s.data = data
	s.persistent = true
	s.claimed = true
	s.loaded = true
	if not s.leaving then
		display(s)
		showEquipment(s)
	end
end

local function retryClaims(s: any)
	local delays = { 3, 5, 10, 30 }
	local index = 1
	while not s.leaving and not closing and not s.claimed do
		s.waiter = coroutine.running()
		pause(delays[index])
		s.waiter = nil
		if s.leaving or closing then
			return
		end
		claim(s, 1)
		index = math.min(index + 1, #delays)
	end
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
		player = player,
		pendingRounds = {},
		key = tostring(player.UserId),
		id = server .. "/" .. tostring(serial),
		stats = stats,
		data = rules.repair(nil),
		busy = false,
		claimed = false,
		loaded = false,
		persistent = false,
	}
	sessions[player] = s
	display(s)
	showEquipment(s)
	if not store then
		s.loaded = true
		return
	end
	claim(s, 3)
	if not s.claimed and not s.leaving then
		warn(`PlayerData {s.key}: store or session lock unavailable. Retrying in the background.`)
		task.spawn(retryClaims, s)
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
	if not s or s.leaving or (delta < 0 and not s.loaded) or s.data[field] + delta < 0 then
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
	if change(player, "wins", "Wins", 1) and sessions[player] then
		rules.shop.grant(sessions[player].data)
	end
end

function PlayerData.buy(player: Player, id: string): boolean
	local s = sessions[player]
	if not s or s.leaving or not rules.shop.buy(s.data, s.loaded, id) then
		return false
	end
	display(s)
	return true
end

function PlayerData.equip(player: Player, slot: string, id: string): boolean
	local s = sessions[player]
	if not s or s.leaving or not s.loaded or not rules.shop.equip(s.data, slot, id) then
		return false
	end
	player:SetAttribute("Cosmetic_" .. slot, id)
	return true
end

function PlayerData.finishRound(player: Player, mode: string, won: boolean)
	local s = sessions[player]
	if not s or s.leaving then
		return
	end
	if store and not s.claimed then
		table.insert(s.pendingRounds, { mode = mode, won = won })
	end
	rules.shop.finishRound(s.data, mode, won)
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
	local owned, equipped = table.clone(s.data.owned), table.clone(s.data.equipped)
	local modeWins, streak = table.clone(s.data.modeWins), s.data.streak
	local ok, result = update(s, function(raw)
		if not rules.owns(raw, server, s.id) then
			return nil
		end
		local data = rules.repair(raw)
		data.coins, data.wins = coins, wins
		data.owned, data.equipped = owned, equipped
		data.modeWins, data.streak = modeWins, streak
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
	if s.waiter then
		task.cancel(s.waiter)
		s.waiter = nil
	end
	while s.busy do
		task.wait()
	end
	if store and not s.claimed then
		claim(s, 1)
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
	local deadline = os.clock() + 20
	for player in table.clone(sessions) do
		task.spawn(PlayerData.leave, player)
	end
	while next(sessions) and os.clock() < deadline do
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
