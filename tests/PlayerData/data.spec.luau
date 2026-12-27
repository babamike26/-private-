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
			if seconds >= 3 then
				db.waiter = coroutine.running()
				coroutine.yield()
			end
		end)
		return api, db, rules
	end

	t.test("coin purchases refuse unloaded, unknown, non-coin, unaffordable and duplicate items", function()
		local api, db = setup()
		local p = player(1)
		db.failures = 3
		api.join(p)
		api.addCoins(p, 80)
		expect(api.buy(p, "pigeon_nest")).toBe(false)
		expect(api.equip(p, "Hat", "")).toBe(false)
		task.spawn(db.waiter)
		for _, id in { "missing", "senator", "sundial", "crowd_favorite", "duck_legionary" } do
			expect(api.buy(p, id)).toBe(false)
			expect(api.get(p).owned[id]).toBeNil()
		end
		expect(api.get(p).coins).toBe(80)
		expect(api.buy(p, "pigeon_nest")).toBe(true)
		expect(api.buy(p, "pigeon_nest")).toBe(false)
		expect(p.leaderstats.Coins.Value).toBe(40)
		expect(api.buy(p, "scrub_centurion")).toBe(true)
		expect(api.get(p).coins).toBe(0)
	end)

	t.test("old saves grant total wins, validate equipment and restore attributes", function()
		local api, db = setup()
		local p = player(1)
		db.rows["1"] = { wins = 100, coins = 40 }
		api.join(p)
		local data = api.get(p)
		expect(data.streak).toBe(0)
		expect(next(data.modeWins)).toBeNil()
		for _, id in { "tiny_colosseum", "thumbs_down", "crowd_favorite" } do
			expect(data.owned[id]).toBe(true)
		end
		for _, slot in { "Hat", "Back", "Pet", "Trail", "KoEffect", "WinPose", "Title" } do
			expect(p:GetAttribute("Cosmetic_" .. slot)).toBe("")
		end
		expect(api.equip(p, "Hat", "pigeon_nest")).toBe(false)
		expect(api.equip(p, "Hat", "missing")).toBe(false)
		expect(api.equip(p, "Fake", "")).toBe(false)
		expect(api.buy(p, "pigeon_nest")).toBe(true)
		expect(api.equip(p, "Back", "pigeon_nest")).toBe(false)
		expect(api.equip(p, "Hat", "pigeon_nest")).toBe(true)
		expect(p:GetAttribute("Cosmetic_Hat")).toBe("pigeon_nest")
		api.leave(p)
		api.join(p)
		expect(p:GetAttribute("Cosmetic_Hat")).toBe("pigeon_nest")
		expect(api.get(p).owned.pigeon_nest).toBe(true)
		expect(api.equip(p, "Hat", "")).toBe(true)
		expect(p:GetAttribute("Cosmetic_Hat")).toBe("")
		expect(api.get(p).equipped.Hat).toBeNil()
	end)

	t.test("distinct modes count positive wins only and total wins stay separate", function()
		local api, db = setup()
		local p = player(1)
		db.rows["1"] = { wins = 24, modeWins = { Other = 0 } }
		api.join(p)
		local data = api.get(p)
		for i = 1, 9 do
			api.finishRound(p, tostring(i), true)
		end
		api.finishRound(p, "9", true)
		expect(data.owned.jupiter_storm).toBeNil()
		expect(data.owned.crowd_favorite).toBeNil()
		api.addWin(p)
		api.finishRound(p, "10", true)
		expect(data.owned.jupiter_storm).toBe(true)
		expect(data.owned.crowd_favorite).toBe(true)
		expect(data.wins).toBe(25)
	end)

	t.test("retry replays pre-claim rounds once and preserves grants across a loss", function()
		local api, db = setup()
		local p = player(1)
		db.rows["1"] = { streak = 2, modeWins = { NavalBattle = 9 } }
		db.failures = 4
		api.join(p)
		api.finishRound(p, "NavalBattle", true)
		task.spawn(db.waiter)
		api.finishRound(p, "NavalBattle", false)
		expect(api.get(p).streak).toBe(0)
		api.finishRound(p, "Duels", true)
		task.spawn(db.waiter)
		api.autosave()
		api.finishRound(p, "Duels", true)
		expect(db.rows["1"].modeWins.Duels).toBe(1)
		api.leave(p)
		api.join(p)
		local data = api.get(p)
		expect(data.owned.cerberus_pup).toBe(true)
		expect(data.owned.kraken_hug).toBe(true)
		expect(data.modeWins.NavalBattle).toBe(10)
		expect(data.modeWins.Duels).toBe(2)
		expect(data.streak).toBe(2)
	end)

	t.test("bots have no shop or round state", function()
		local api = setup(true)
		local bot = {}
		api.join(bot)
		api.finishRound(bot, "Duels", true)
		expect(api.buy(bot, "pigeon_nest")).toBe(false)
		expect(api.equip(bot, "Hat", "")).toBe(false)
		expect(api.get(bot)).toBeNil()
	end)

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

	t.test("offline join recovers after 3 seconds and merges once", function()
		local api, db = setup()
		local p = player(1)
		db.rows["1"] = { coins = 7, wins = 2 }
		db.failures = 3
		api.join(p)
		expect(api.isLoaded(p)).toBe(false)
		expect(p.leaderstats.Coins.Value).toBe(0)
		api.addCoins(p, 10)
		api.addWin(p)
		expect(api.spendCoins(p, 1)).toBe(false)
		expect(table.concat(db.delays, ",")).toBe("1,2,3")
		task.spawn(db.waiter)
		expect(api.isLoaded(p)).toBe(true)
		expect(p.leaderstats.Coins.Value).toBe(17)
		expect(p.leaderstats.Wins.Value).toBe(3)
		api.autosave()
		api.leave(p)
		expect(db.rows["1"].coins).toBe(17)
		expect(db.rows["1"].wins).toBe(3)
		expect(db.calls).toBe(6)
	end)

	t.test("held lock backs off and never writes through close", function()
		local api, db = setup()
		local p = player(1)
		db.rows["1"] = { coins = 8, lock = { server = "B", time = os.time() } }
		api.join(p)
		api.addCoins(p, 10)
		for _ = 1, 4 do
			task.spawn(db.waiter)
		end
		expect(table.concat(db.delays, ",")).toBe("3,5,10,30,30")
		expect(api.isLoaded(p)).toBe(false)
		api.autosave()
		api.close()
		expect(db.calls).toBe(6)
		expect(db.writes).toBe(0)
		expect(db.rows["1"].coins).toBe(8)
	end)

	t.test("leave and shutdown cancel the wait and claim once before release", function()
		for _, shutdown in { false, true } do
			local api, db = setup()
			local p = player(1)
			db.rows["1"] = { coins = 8, wins = 3, lock = { server = "B", time = os.time() } }
			api.join(p)
			api.addCoins(p, 2)
			api.addWin(p)
			db.rows["1"].lock = nil
			if shutdown then
				api.close()
			else
				api.leave(p)
			end
			expect(coroutine.status(db.waiter)).toBe("dead")
			expect(db.calls).toBe(3)
			expect(db.rows["1"].coins).toBe(10)
			expect(db.rows["1"].wins).toBe(4)
			expect(db.rows["1"].lock).toBeNil()
		end
	end)

	t.test("takeover only after 600 seconds and former owner cannot save", function()
		local api, db, rules = setup()
		local p = player(9)
		db.rows["9"] = { coins = 7 }
		api.join(p)
		local row = db.rows["9"]
		expect(rules.claim(row, "B", "b", row.lock.time + 600)).toBeNil()
		db.rows["9"] = rules.claim(row, "B", "b", row.lock.time + 601)
		api.addCoins(p, 5)
		api.autosave()
		expect(api.isLoaded(p)).toBe(false)
		expect(api.get(p).coins).toBe(12)
		expect(api.spendCoins(p, 1)).toBe(false)
		db.rows["9"].lock = nil
		api.leave(p)
		expect(db.calls).toBe(2)
		expect(db.rows["9"].coins).toBe(7)
		expect(db.writes).toBe(1)
	end)

	t.test("memory sessions and table bots never reach store", function()
		local api, db = setup(true)
		local p = player(4)
		api.join(p)
		expect(api.isLoaded(p)).toBe(true)
		api.addCoins(p, 3)
		expect(api.spendCoins(p, 3)).toBe(true)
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
