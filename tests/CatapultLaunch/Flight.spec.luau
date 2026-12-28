--!strict
return function(t)
	local expect = t.expect
	local Flight = t.sandbox().require("src/shared/CatapultFlight.luau")

	t.test("more cranks never fly lower, and the stages start at their thresholds", function()
		local last = 0
		for n = 0, Flight.MAX_CRANKS do
			local apex = Flight.apex(n)
			expect(apex >= last).toBe(true)
			last = apex
		end
		expect(Flight.apex(0)).toBe(Flight.MIN_APEX)
		expect(Flight.stage(Flight.apex(Flight.SPACE_AT - 1))).toBe(1)
		expect(Flight.stage(Flight.apex(Flight.SPACE_AT))).toBe(2)
		expect(Flight.stage(Flight.apex(Flight.MOON_AT))).toBe(3)
		expect(Flight.stage(Flight.apex(Flight.SUN_AT - 1))).toBe(3)
		expect(Flight.stage(Flight.apex(Flight.SUN_AT))).toBe(4)
		expect(Flight.apex(Flight.MAX_CRANKS + 50)).toBe(4)
		expect(Flight.apex(-5)).toBe(Flight.MIN_APEX)
	end)

	t.test("a flight leaves the ground, peaks at its apex and comes back", function()
		for _, cranks in { 0, 20, 35, 60, 84, 85, 200 } do
			local apex = Flight.apex(cranks)
			local total = Flight.duration(apex)
			expect(Flight.altitude(apex, -1)).toBe(0)
			expect(Flight.altitude(apex, 0)).toBe(0)
			expect(Flight.altitude(apex, total) < 1e-9).toBe(true)
			expect(Flight.altitude(apex, total + 5)).toBe(0)
			local peak = 0
			for i = 0, 400 do
				local a = Flight.altitude(apex, total * i / 400)
				expect(a >= 0 and a <= apex + 1e-9).toBe(true)
				peak = math.max(peak, a)
			end
			expect(math.abs(peak - apex) < 1e-6).toBe(true)
		end
	end)

	t.test("only a flight to the Sun has an orbit, and the longest flight stays under 25 seconds", function()
		local _, orbit = Flight.times(3.99)
		expect(orbit).toBe(0)
		local _, sunOrbit = Flight.times(4)
		expect(sunOrbit).toBe(Flight.ORBIT_TIME)
		expect(Flight.duration(4) < 25).toBe(true)
		expect(Flight.duration(4) > Flight.duration(3.99)).toBe(true)
		local name = Flight.phase(4, 2.5 + 2.2 * 4 + 1)
		expect(name).toBe("orbit")
		expect((Flight.phase(4, Flight.duration(4) + 1))).toBe("done")
	end)

	t.test("the body stays near the arena while the camera goes on", function()
		expect(Flight.bodyHeight(0)).toBe(0)
		expect(Flight.bodyHeight(Flight.MIN_APEX) > 190).toBe(true)
		expect(Flight.bodyHeight(4) < 660).toBe(true)
		expect(Flight.cameraHeight(1)).toBe(Flight.bodyHeight(1))
		local last = 0
		for i = 0, 80 do
			local h = Flight.cameraHeight(i / 20)
			expect(h >= last).toBe(true)
			last = h
		end
		expect(Flight.cameraHeight(Flight.CLOUDS) > 800).toBe(true)
		local space = 0
		for i = 0, 60 do
			local h = Flight.spaceHeight(Flight.CLOUDS + i / 20)
			expect(h > space).toBe(true)
			space = h
		end
		expect(Flight.spaceHeight(0)).toBe(150)
	end)

	t.test("distance text uses feet, miles and commas", function()
		expect(Flight.distanceText(0)).toBe("0 feet")
		expect(Flight.distanceText(2)).toBe("62 miles")
		expect(Flight.distanceText(3)).toBe("238,900 miles")
		expect(Flight.distanceText(4)).toBe("93,000,000 miles")
		expect(Flight.distanceText(9)).toBe("93,000,000 miles")
	end)
end
