--!strict
local V = require("@lune/roblox").Vector3
return function(t)
	local expect = t.expect
	local Rules = t.sandbox().require("src/minigames/StatueHide/Rules.luau")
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
		expect(p).toBe(18)
		expect(d).toBe(11)
	end)
	t.test("seeker groups, fill and pedestal bounds leave room for every hider", function()
		expect(Rules.counts(6, true)).toBe(1)
		expect(Rules.counts(7, true)).toBe(2)
		local _, _, fill, count, decoys = Rules.counts(10, true)
		expect(fill).toBe(0)
		expect(count).toBe(24)
		expect(decoys).toBe(14)
		for n = 2, 50 do
			local s, b, h, p, d = Rules.counts(n, true)
			expect(b).toBe(0)
			expect(n - s + h).toBe(math.max(4, n - s))
			expect(p).toBe(math.clamp(3 * (n - s + h), 18, 42))
			expect(p - d >= n - s + h).toBe(true)
		end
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
