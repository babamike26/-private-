--!strict
return function(t)
	local expect = t.expect
	local Scoring = t.sandbox().require("src/minigames/NavalBattle/Scoring.luau")

	t.test("an odd crew split goes to the drier hull", function()
		local pick = Scoring.pick({
			{ alive = 2, size = 2, afloat = true, water = 60 },
			{ alive = 1, size = 1, afloat = true, water = 20 },
		}, 100)
		expect(pick).toBe(2)
	end)

	t.test("an afloat ship beats a sunk ship with more survivors", function()
		local pick = Scoring.pick({
			{ alive = 4, size = 4, afloat = false, water = 100 },
			{ alive = 1, size = 4, afloat = true, water = 90 },
		}, 100)
		expect(pick).toBe(2)
	end)

	t.test("a crew with nobody alive cannot win", function()
		local pick = Scoring.pick({
			{ alive = 0, size = 3, afloat = true, water = 0 },
			{ alive = 1, size = 3, afloat = false, water = 100 },
		}, 100)
		expect(pick).toBe(2)
	end)

	t.test("an exact tie has no winner", function()
		local pick = Scoring.pick({
			{ alive = 2, size = 2, afloat = true, water = 50 },
			{ alive = 2, size = 2, afloat = true, water = 50 },
		}, 100)
		expect(pick).toBe(nil)
	end)

	t.test("nobody alive has no winner", function()
		local pick = Scoring.pick({
			{ alive = 0, size = 2, afloat = true, water = 0 },
			{ alive = 0, size = 2, afloat = false, water = 0 },
		}, 100)
		expect(pick).toBe(nil)
	end)
end
