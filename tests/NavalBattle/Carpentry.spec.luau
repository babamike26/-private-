--!strict
return function(t)
	local expect = t.expect
	local Carpentry = t.sandbox().require("src/minigames/NavalBattle/Carpentry.luau")

	t.test("no holes, no job", function()
		expect(Carpentry.pick({}, 0, 0)).toBe(nil)
	end)

	t.test("a waterline hole comes before a nearer hole higher up", function()
		local pick = Carpentry.pick({
			{ row = 2, x = 1, z = 0 },
			{ row = 1, x = 6, z = -30 },
		}, 0, 0)
		expect(pick).toBe(2)
	end)

	t.test("in the same row the nearest hole comes first", function()
		local pick = Carpentry.pick({
			{ row = 1, x = 6, z = 20 },
			{ row = 1, x = -6, z = 4 },
			{ row = 1, x = 6, z = -25 },
		}, 0, 0)
		expect(pick).toBe(2)
	end)
end
