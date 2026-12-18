--!strict
return function(t)
	local expect = t.expect
	local Rules = t.sandbox().require("src/minigames/ShieldWall/Rules.luau")

	t.test("team size grows with players and stays between 2 and 9", function()
		expect(Rules.teamSize(1)).toBe(2)
		expect(Rules.teamSize(4)).toBe(2)
		expect(Rules.teamSize(5)).toBe(3)
		expect(Rules.teamSize(18)).toBe(9)
		expect(Rules.teamSize(40)).toBe(9)
	end)

	t.test("players past 18 sit out so every player has a slot", function()
		local list = {}
		for i = 1, 20 do
			list[i] = i
		end
		local kept, benched = Rules.bench(list)
		expect(#kept).toBe(18)
		expect(#benched).toBe(2)
		local a, b = Rules.split(kept)
		expect(#a <= Rules.teamSize(#kept)).toBe(true)
		expect(#b <= Rules.teamSize(#kept)).toBe(true)
		local few, none = Rules.bench({ 1, 2, 3 })
		expect(#few).toBe(3)
		expect(#none).toBe(0)
	end)

	t.test("split alternates players between the two teams", function()
		local a, b = Rules.split({ "p1", "p2", "p3" })
		expect(#a).toBe(2)
		expect(#b).toBe(1)
		expect(b[1]).toBe("p2")
	end)

	t.test("slot offsets are unique, centred, with the front row forward", function()
		for count = 1, 9 do
			local offsets = Rules.slotOffsets(count)
			expect(#offsets).toBe(count)
			local seen = {}
			local sumZ = 0
			for _, o in ipairs(offsets) do
				local key = `{o.X},{o.Z}`
				expect(seen[key]).toBeNil()
				seen[key] = true
				sumZ += o.Z
			end
			if count % 3 == 0 or count <= 3 then
				expect(sumZ).toBeNear(0)
			end
		end
		local nine = Rules.slotOffsets(9)
		expect(nine[1].X > nine[9].X).toBe(true)
	end)

	t.test("warning time falls from 2.5 s to 1.2 s and is clamped", function()
		expect(Rules.warnTime(0)).toBeNear(2.5)
		expect(Rules.warnTime(1)).toBeNear(1.2)
		expect(Rules.warnTime(0.5)).toBeNear(1.85)
		expect(Rules.warnTime(-3)).toBeNear(2.5)
		expect(Rules.warnTime(7)).toBeNear(1.2)
	end)

	t.test("speed scales with ready slots and stops while staggered", function()
		expect(Rules.speed(4, 4, false)).toBeNear(Rules.FULL_SPEED)
		expect(Rules.speed(4, 2, false)).toBeNear(Rules.FULL_SPEED / 2)
		expect(Rules.speed(4, 0, false)).toBe(0)
		expect(Rules.speed(4, 4, true)).toBe(0)
		expect(Rules.speed(0, 0, false)).toBe(0)
		expect(Rules.speed(3, 9, false)).toBeNear(Rules.FULL_SPEED)
	end)

	t.test("only the matching shield blocks", function()
		expect(Rules.isHit("Front", "Front")).toBe(false)
		expect(Rules.isHit("Overhead", "Front")).toBe(true)
		expect(Rules.isHit(nil, "Overhead")).toBe(true)
	end)

	t.test("a raise before the warning does not count", function()
		expect(Rules.stanceFor("Front", 9, 10)).toBeNil()
		expect(Rules.stanceFor("Front", 10.2, 10)).toBe("Front")
		expect(Rules.stanceFor(nil, 11, 10)).toBeNil()
		expect(Rules.stanceFor("Front", nil, 10)).toBeNil()
	end)

	t.test("never three volleys from the same direction in a row", function()
		expect(Rules.nextDirection({ "Front", "Front" }, 0.1)).toBe("Overhead")
		expect(Rules.nextDirection({ "Overhead", "Overhead" }, 0.9)).toBe("Front")
		expect(Rules.nextDirection({ "Front" }, 0.1)).toBe("Front")
		expect(Rules.nextDirection({}, 0.9)).toBe("Overhead")
	end)

	t.test("the leader is the team further along, with a tie margin", function()
		expect(Rules.leader(0.8, 0.5)).toBe(1)
		expect(Rules.leader(0.2, 0.5)).toBe(2)
		expect(Rules.leader(0.5, 0.505)).toBe(0)
	end)
end
