--!strict
return function(t: any)
	local env = t.sandbox()
	local R = env.require("src/minigames/MazeRace/Rules")
	local v = require("@lune/roblox").Vector3.new
	local function racer(distance: number, x: number): any
		return { distance = distance, position = v(x, 0, 0) }
	end

	t.test("wall delay, pace, elimination and occupied gate", function()
		local speed = R.wallSpeed(480)
		t.expect(R.wallRadius(speed, 0)).toBe(210)
		t.expect(R.wallRadius(speed, 10)).toBe(210)
		t.expect(R.wallRadius(speed, 67)).toBeNear(28)
		t.expect(R.wallRadius(speed, 38.5)).toBeNear(119)
		assert(R.wallRadius(speed, 100) == 28)
		assert(R.caught(141, 140) and not R.caught(140, 140))
		assert(R.gateClosed(0, false) and not R.gateClosed(1, true))
		assert(not R.gateClosed(2, false) and R.gateClosed(6, false))
	end)

	t.test("urn taken once, single slot, exact percent weights", function()
		for i, expected in { { 10, 15, 45, 30 }, { 25, 25, 25, 25 }, { 40, 30, 10, 20 } } do
			local counts = { Lasso = 0, Net = 0, Tar = 0, Mask = 0 }
			for p = 1, 100 do
				counts[R.roll(i, 3, p)] += 1
			end
			for j, name in { "Lasso", "Net", "Tar", "Mask" } do
				assert(counts[name] == expected[j])
			end
		end
		local taken = {}
		local a = racer(10, 0)
		assert(R.take(a, taken, 1, 1, 6, 1))
		assert(not R.take(a, taken, 2, 1, 6, 50))
		assert(not R.take(racer(3, 0), taken, 1, 2, 6, 1))
	end)

	t.test("waypoints tolerate overshoot and entry into the destination", function()
		assert(R.reached(5, false, 2, 3) and not R.reached(5.01, false, 3, 3))
		assert(R.reached(6, true, 3, 3) and not R.reached(6, true, 2, 3))
		assert(R.reached(3.2, true, 2, 3))
	end)

	t.test("net and lasso require both route and horizontal range", function()
		for _, item in { "Net", "Lasso" } do
			local user, far, outside, inside = racer(200, -120), racer(199, 120), racer(198, -120), racer(190, -120)
			user.item = item
			outside.position = v(-120, 0, 81)
			inside.position = v(-120, 50, 79)
			assert(not R.use(user, { far, outside }, 0) and user.item == item)
			local used, targets = R.use(user, { far, outside, inside }, 0)
			assert(used == item and targets[1] == inside and inside.effect == item)
		end
	end)

	t.test("nearest eligible ahead, net, immunity and lasso chains", function()
		local a, b, c, d = racer(200, 0), racer(180, 80), racer(40, 1), racer(39, 2)
		local group = { a, c, d, b }
		a.item = "Net"
		assert(not R.use(a, group, -1))
		local item, targets = R.use(a, group, 0)
		assert(item == "Net" and targets[1] == b and b.endsAt == 2)
		b.item = "Tar"
		assert(not R.use(b, group, 1))
		a.item = "Lasso"
		assert(R.targets(a, group, 1)[1] == c)
		R.update(b, 2, false)
		assert(R.use(a, group, 2) == "Lasso" and c.endsAt == 2.6)
		R.update(c, 2.6, false)
		a.item = "Net"
		assert(not R.use(a, group, 5.99) and a.item == "Net")
		assert(R.targets(a, group, 6)[1] == b)
	end)

	t.test("lasso follows corners and falls back at obstacles or flesh", function()
		local pos = v(4, 0, 14)
		local path = { v(0, 0, 0), v(0, 0, 14) }
		local function clear()
			return true
		end
		assert(R.landing(pos, path, 20, clear) == v(0, 0, 12))
		assert(R.landing(pos, path, 19, clear) == pos)
		assert(R.landing(pos, path, 30, function()
			return false
		end) == pos)
		assert(R.landing(pos, {}, 30, clear) == pos)
	end)

	t.test("mask area, tar boundaries and immunity after leaving", function()
		local a, b, c = racer(1, 0), racer(2, 40), racer(3, 41)
		a.item = "Mask"
		assert(not R.use(a, { a, c }, 0) and a.item == "Mask")
		assert(R.use(a, { a, b, c }, 0) == "Mask" and b.endsAt == 3 and not c.effect)
		a.item = "Tar"
		assert(R.use(a, { a }, 0) == "Tar")
		assert(not R.tar(a, a, a.position, 1, 1))
		assert(not R.tar(a, c, v(35, 0, 0), 1, 1))
		assert(R.tar(a, c, v(36, 0, 0), 1, 1) and R.tarSpeed == 0.5)
		R.update(c, 2, false)
		assert(not R.tar(a, c, c.position, 5, 5))
		assert(R.tar(a, c, c.position, 6, 6))
		assert(not R.tar(a, c, c.position, 12, 12))
	end)

	t.test("winner slots for 1, 5, 6 and 20 players, bot exclusion and round ends", function()
		for _, n in { 1, 5, 6, 20 } do
			local limit, bots = R.counts(n)
			assert(limit == (if n <= 5 then 1 else 3) and bots == math.max(0, 6 - n))
			local bot = racer(0, 0)
			bot.bot = true
			assert(not R.finish(bot, 9, 9, limit) and bot.finished)
			local won = 0
			for _ = 1, n do
				local r = racer(0, 0)
				assert(not R.finish(r, 8, 9, limit - won))
				if R.finish(r, 9, 9, limit - won) then
					won += 1
				end
				assert(not R.finish(r, 9, 9, limit - won))
			end
			assert(won == limit and R.roundOver(won, limit, 1, 29))
			assert(not R.roundOver(0, limit, 1, 29))
			assert(R.roundOver(0, limit, 0, 29) and R.roundOver(0, limit, 1, 28))
		end
	end)
end
