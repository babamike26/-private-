--!strict
local V = require("@lune/roblox").Vector3
return function(t)
	local expect = t.expect
	local Rules = t.sandbox().require("src/minigames/StatueHide/Rules.luau")
	t.test("romangods_v02 has exactly six gods and the pedestal", function()
		local set = t.sandbox().require("src/shared/ModelAssets.luau").romangods_v02
		for _, name in { "Jupiter", "Neptune", "Mars", "Minerva", "Mercury", "Pluto", "Pedestal" } do
			assert(set[name], "Missing " .. name)
		end
		local count = 0
		for _ in set do
			count += 1
		end
		expect(count).toBe(7)
	end)
	t.test("six lights and five intervening dark phases total 155 seconds with setup", function()
		local total = 0
		for i = 1, 12 do
			local phase, seconds = Rules.phase(i)
			expect(phase).toBe(if i % 2 == 0 then "Light" else "Dark")
			expect(seconds).toBe(if i == 1 then 10 elseif i % 2 == 0 then 20 else 5)
			total += seconds
		end
		expect(total).toBe(155)
		expect(Rules.phase(13)).toBe("End")
	end)
	t.test("solo hides with three allies and a bot seeker", function()
		local s, b, h, p, d = Rules.counts(1, true)
		expect(s).toBe(0)
		expect(b).toBe(1)
		expect(h).toBe(3)
		expect(p).toBe(30)
		expect(d).toBe(20)
	end)
	t.test("seeker groups, fill and pedestal bounds leave room for every hider", function()
		expect(Rules.counts(6, true)).toBe(1)
		expect(Rules.counts(7, true)).toBe(2)
		local _, _, fill, count, decoys = Rules.counts(8, true)
		expect(fill).toBe(0)
		expect(count).toBe(36)
		expect(decoys).toBe(23)
		local _, _, _, pads20, decoys20 = Rules.counts(20, true)
		expect(pads20).toBe(60)
		expect(decoys20).toBe(36)
		for n = 2, 50 do
			local s, b, h, p, d = Rules.counts(n, true)
			expect(b).toBe(0)
			expect(n - s + h).toBe(math.max(4, n - s))
			expect(p).toBe(math.clamp(6 * (n - s + h), 30, 60))
			local total = n - s + h
			expect(p - d >= math.min(p, total + math.ceil(total / 2))).toBe(true)
		end
	end)
	t.test("rings grow outward and keep every pair at least 12 studs apart", function()
		for count = 30, 60 do
			local pads = Rules.layout(count, 0)
			expect(#pads).toBe(count)
			local rings = { [30] = 0, [80] = 0, [130] = 0 }
			local minimum = math.huge
			for i, pos in pads do
				local radius = math.round(pos.Magnitude)
				rings[radius] += 1
				for j = 1, i - 1 do
					minimum = math.min(minimum, (pos - pads[j]).Magnitude)
				end
			end
			expect(rings[30] < rings[80] and rings[80] < rings[130]).toBe(true)
			expect(minimum >= 12).toBe(true)
			if count % 6 == 0 then
				print(
					string.format(
						"%d pads: %d/%d/%d, minimum %.4f studs",
						count,
						rings[30],
						rings[80],
						rings[130],
						minimum
					)
				)
			end
		end
	end)
	t.test("AI selects any of five nearest statues and ignores empty pads and glow", function()
		local pads = {}
		for i = 1, 7 do
			pads[i] = V.xAxis * (8 - i)
		end
		local gods = { 1, 1, 2, -3, 4, 6, 0 }
		for rank = 1, 5 do
			expect(Rules.chooseGoal(V.zero, pads, gods, function(limit)
				expect(limit).toBe(5)
				return rank
			end)).toBe(7 - rank)
		end
		expect(Rules.chooseGoal(V.zero, pads, { 0, 3 }, function(limit)
			return limit
		end)).toBe(2)
		expect(Rules.chooseGoal(V.zero, pads, { 0 }, function()
			return 1
		end)).toBeNil()
	end)
	t.test("dark release clears a diagonal pad without changing height", function()
		local pad = V.new(21, 40, -21)
		local offset = Rules.releasePoint(pad) - pad
		expect(offset.Magnitude).toBeNear(8, 0.0001)
		expect(offset.Y).toBe(0)
		expect(offset.X > 0 and offset.Z < 0).toBe(true)
		expect(Rules.inRange(offset)).toBe(false)
		expect(Rules.inRange(offset * 0.75)).toBe(true)
	end)
	t.test("refill consumes only free pads up to the starting count", function()
		local gods = { 2, 0, 4, 0, 0 }
		local free = { 2, 4, 5 }
		Rules.refill(gods, free, 4, function()
			return 6
		end)
		expect(#free).toBe(1)
		expect(gods[1]).toBe(2)
		expect(gods[2]).toBe(0)
		expect(gods[3]).toBe(4)
		expect(gods[4]).toBe(6)
		expect(gods[5]).toBe(6)
		Rules.refill(gods, free, 4, function()
			return 1
		end)
		expect(#free).toBe(1)
	end)
	t.test("claim includes side contact on both axes", function()
		expect(Rules.inRange(V.new(-4.5, 5, 4.5))).toBe(true)
		expect(Rules.inRange(V.new(4.51, 0, 0))).toBe(false)
		expect(Rules.inRange(V.new(0, 0, -4.51))).toBe(false)
		expect(Rules.inRange(V.new(0, 5.1, 0))).toBe(false)
	end)
	t.test("strike selects nearest facing statue including ten studs and rejects rear, side and beyond", function()
		local targets = { [2] = -V.xAxis, [5] = V.zAxis, [8] = V.xAxis * 10.01 }
		expect(Rules.target(V.zero, V.xAxis, targets)).toBeNil()
		targets[9] = V.xAxis * 10
		expect(Rules.target(V.zero, V.xAxis, targets)).toBe(9)
		targets[10] = V.new(4, 0, 1)
		expect(Rules.target(V.zero, V.xAxis, targets)).toBe(10)
		expect(Rules.target(V.zero, -V.xAxis, targets)).toBe(2)
	end)
	t.test("only survivors win unless all caught, then only original human seekers", function()
		local members = {
			{ player = "first", first = true, seeker = true },
			{ player = "caught", seeker = true },
			{ player = "hidden" },
			{ ai = true, first = true, seeker = true },
			{ ai = true },
		}
		local wins = Rules.winners(members)
		expect(#wins).toBe(1)
		expect(wins[1]).toBe("hidden")
		members[3].seeker = true
		expect(#Rules.winners(members)).toBe(0)
		members[5].seeker = true
		wins = Rules.winners(members)
		expect(#wins).toBe(1)
		expect(wins[1]).toBe("first")
	end)
end
