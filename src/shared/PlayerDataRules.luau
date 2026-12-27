--!strict
local Rules = {}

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
	for _, field in { "owned", "equipped", "receipts" } do
		if type(data[field]) ~= "table" then
			data[field] = {}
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
