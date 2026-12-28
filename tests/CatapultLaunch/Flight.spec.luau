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
		expect(Flight.stage(Flight.apex(Flight.HEAVEN_AT - 1))).toBe(4)
		expect(Flight.stage(Flight.apex(Flight.HEAVEN_AT))).toBe(5)
		expect(Flight.apex(Flight.MAX_CRANKS + 50)).toBe(5)
		expect(Flight.apex(-5)).toBe(Flight.MIN_APEX)
	end)

	t.test("a flight leaves the ground, peaks at its apex and comes back", function()
		for _, cranks in { 0, 20, 50, 85, 119, 120, 149, 150, 200 } do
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

	t.test(
		"the Sun stage slings round without a stop, the Heavens fly past to the gates, no flight passes 30 seconds",
		function()
			local _, orbit = Flight.times(3.99)
			expect(orbit).toBe(0)
			local _, sunOrbit, sunHang = Flight.times(4)
			expect(sunOrbit).toBe(Flight.ORBIT_TIME)
			expect(sunHang).toBe(0)
			local _, heavenOrbit, gates = Flight.times(5)
			expect(heavenOrbit).toBe(0)
			expect(gates).toBe(Flight.GATES_TIME)
			expect(Flight.duration(4) < 30).toBe(true)
			expect(Flight.duration(5) < 30).toBe(true)
			local function seen(apex: number): { [string]: boolean }
				local names = {}
				for i = 0, 600 do
					names[(Flight.phase(apex, Flight.duration(apex) * i / 600))] = true
				end
				return names
			end
			local sun, heaven = seen(4), seen(5)
			for _, name in { "rise", "orbit", "fall", "chute" } do
				expect(sun[name]).toBe(true)
			end
			expect(sun.hang).toBe(nil)
			expect(seen(3.5).hang).toBe(true)
			for _, name in { "rise", "gates", "fall", "chute" } do
				expect(heaven[name]).toBe(true)
			end
			expect(heaven.orbit).toBe(nil)
			expect(heaven.hang).toBe(nil)
			expect((Flight.phase(4, Flight.duration(4) + 1))).toBe("done")
		end
	)

	t.test("the parachute opens low and the last stretch is slower than the free fall", function()
		for _, apex in { Flight.MIN_APEX, 1, 2.5, 4, 5 } do
			local open = Flight.chuteAt(apex)
			expect(open > 0 and open < apex and open <= 0.45).toBe(true)
			local rise, orbit, hang, fall, chute = Flight.times(apex)
			local start = rise + orbit + hang
			expect(math.abs(Flight.altitude(apex, start + fall) - open) < 1e-6).toBe(true)
			local last = apex
			for i = 0, 200 do
				local a = Flight.altitude(apex, start + (fall + chute) * i / 200)
				expect(a <= last + 1e-9).toBe(true)
				last = a
			end
			expect(chute).toBe(Flight.CHUTE_TIME)
		end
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
		expect(Flight.distanceText(9)).toBe("5,880,000,000,000 miles")
	end)
end
