--!strict
local Shop = require(script.Parent.ShopRules)
local Rules = { shop = Shop }

function Rules.count(value: any): number
	if type(value) ~= "number" or not (value >= 0 and value < math.huge) then
		return 0
	end
	return math.min(math.floor(value), 9007199254740991)
end

function Rules.repair(raw: any): any
	local data: any = if type(raw) == "table" then table.clone(raw) else {}
	data.version = math.max(1, Rules.count(data.version))
	data.coins = Rules.count(data.coins)
	data.wins = Rules.count(data.wins)
	data.streak = Rules.count(data.streak)
	for _, field in { "owned", "equipped", "receipts", "modeWins" } do
		data[field] = if type(data[field]) == "table" then table.clone(data[field]) else {}
	end
	for mode, count in data.modeWins do
		data.modeWins[mode] = if type(mode) == "string" then Rules.count(count) else nil
	end
	for slot, id in data.equipped do
		if type(id) ~= "string" or not Shop.equip(data, slot, id) then
			data.equipped[slot] = nil
		end
	end
	return data
end

function Rules.owns(raw: any, server: string, session: string): boolean
	local lock = type(raw) == "table" and raw.lock
	return type(lock) == "table" and lock.server == server and lock.session == session
end

function Rules.claim(raw: any, server: string, session: string, now: number): any
	local data = Rules.repair(raw)
	local lock = data.lock
	if type(lock) == "table" and type(lock.server) == "string" and not Rules.owns(data, server, session) then
		local stamp = Rules.count(lock.time)
		if stamp > 0 and now - stamp <= 600 then
			return nil
		end
	end
	data.lock = { server = server, session = session, time = now }
	return data
end

return Rules
