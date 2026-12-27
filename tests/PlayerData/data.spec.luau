--!strict
local Instance = require("@lune/roblox").Instance
local task = require("@lune/task")

local function player(id: number): any
	local p = Instance.new("Player")
	p.UserId = id
	return p
end

return function(t: any)
	local expect = t.expect
	local function setup(memory: boolean?)
		local env = t.sandbox()
		local rules = env.require("src/shared/PlayerDataRules")
		local api = env.require("src/server/PlayerData")
		local db: any = { rows = {}, calls = 0, writes = 0, failures = 0, delays = {} }
		function db:UpdateAsync(key, transform)
			self.calls += 1
			if self.failures > 0 then
				self.failures -= 1
				error("offline")
			end
			if self.before then
				self.before()
			end
			local data = transform(self.rows[key])
			if data then
				self.rows[key] = table.clone(data)
				self.writes += 1
			end
			return data
		end
		api.configure(rules, if memory then nil else db, "A", function(seconds)
			table.insert(db.delays, seconds)
		end)
		return api, db, rules
	end

	t.test("repair keeps unknown fields and allocates independent defaults", function()
		local _, _, rules = setup()
		local d = rules.repair({ version = 0, coins = 4.9, wins = -1, owned = false, extra = 7 })
		expect(d.version).toBe(1)
		expect(d.coins).toBe(4)
		expect(d.wins).toBe(0)
		expect(d.extra).toBe(7)
		for _, key in { "owned", "equipped", "receipts" } do
			expect(d[key]).toBeType("table")
			expect(d[key]).never(rules.repair(nil)[key])
		end
		expect(rules.repair({ coins = 0 / 0 }).coins).toBe(0)
		expect(rules.repair({ wins = math.huge }).wins).toBe(0)
	end)

	t.test("early earnings merge, spending uses profile, leave releases and rejoin restores", function()
		local api, db = setup()
		local p = player(42)
		db.rows["42"] = { coins = 5, wins = 1, extra = true }
		db.before = function()
			expect(api.isLoaded(p)).toBe(false)
			api.addCoins(p, 2)
			api.addWin(p)
		end
		api.join(p)
		db.before = nil
		expect(api.isLoaded(p)).toBe(true)
		expect(p.leaderstats.Coins.Value).toBe(7)
		expect(p.leaderstats.Wins.Value).toBe(2)
		p.leaderstats.Coins.Value = 100
		expect(api.spendCoins(p, 8)).toBe(false)
		expect(api.get(p).coins).toBe(7)
		expect(db.writes).toBe(1)
		expect(api.spendCoins(p, 3)).toBe(true)
		api.autosave()
		expect(db.rows["42"].coins).toBe(4)
		expect(db.rows["42"].lock.server).toBe("A")
		api.addCoins(p, 1)
		api.leave(p)
		expect(db.rows["42"].lock).toBeNil()
		expect(db.rows["42"].extra).toBe(true)
		local nextPlayer = player(42)
		api.join(nextPlayer)
		expect(api.get(nextPlayer).coins).toBe(5)
		expect(api.get(nextPlayer).wins).toBe(2)
	end)

	t.test("failed or locked loads stay temporary through close", function()
		for _, failures in { 0, 3 } do
			local api, db = setup()
			local p = player(1)
			db.failures = failures
			if failures == 0 then
				db.rows["1"] = { lock = { server = "B", time = os.time() } }
			end
			api.join(p)
			api.addCoins(p, 10)
			expect(p.leaderstats.Coins.Value).toBe(10)
			db.rows["1"] = nil
			api.autosave()
			api.close()
			expect(db.calls).toBe(if failures == 0 then 1 else 3)
			expect(db.writes).toBe(0)
			if failures > 0 then
				expect(table.concat(db.delays, ",")).toBe("1,2")
			end
		end
	end)

	t.test("takeover only after 600 seconds and former owner cannot save", function()
		local api, db, rules = setup()
		local p = player(9)
		api.join(p)
		local row = db.rows["9"]
		expect(rules.claim(row, "B", "b", row.lock.time + 600)).toBeNil()
		db.rows["9"] = rules.claim(row, "B", "b", row.lock.time + 601)
		api.addCoins(p, 5)
		api.autosave()
		api.leave(p)
		expect(db.rows["9"].lock.server).toBe("B")
		expect(db.writes).toBe(1)
	end)

	t.test("memory sessions and table bots never reach store", function()
		local api, db = setup(true)
		local p = player(4)
		api.join(p)
		api.addCoins(p, 0 / 0)
		expect(api.get(p).coins).toBe(0)
		api.leave(p)
		local bot = {
			FindFirstChild = function()
				return p.leaderstats
			end,
		}
		api.join(bot)
		api.addCoins(bot, 2)
		api.addWin(bot)
		expect(p.leaderstats.Coins.Value).toBe(2)
		expect(p.leaderstats.Wins.Value).toBe(1)
		expect(api.get(bot)).toBeNil()
		api.close()
		expect(db.calls).toBe(0)
	end)

	t.test("leave waits for autosave and retries the final balance", function()
		local api, db = setup()
		local p = player(8)
		api.join(p)
		db.before = function()
			db.before = nil
			db.failures = 1
			task.wait()
		end
		api.autosave()
		api.addCoins(p, 10)
		api.leave(p)
		expect(db.rows["8"].coins).toBe(10)
		expect(db.rows["8"].lock).toBeNil()
		expect(db.delays[1]).toBe(1)
	end)

	t.test("close waits for concurrent final saves including a pending load", function()
		local api, db = setup()
		api.join(player(1))
		api.join(player(3))
		local p = player(2)
		local active, peak = 0, 0
		db.before = function()
			active += 1
			peak = math.max(peak, active)
			task.wait()
			active -= 1
		end
		task.spawn(api.join, p)
		api.addCoins(p, 3)
		api.close()
		expect(peak).toBe(3)
		expect(db.rows["3"].lock).toBeNil()
		expect(db.rows["2"].coins).toBe(3)
		expect(db.rows["1"].lock).toBeNil()
		expect(db.rows["2"].lock).toBeNil()
	end)
end
