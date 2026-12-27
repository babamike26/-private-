--!strict

return function(t)
	local expect = t.expect
	local AdminRules = t.sandbox().require("src/server/AdminRules.luau")
	local names = { "ohBabamiki" }

	t.test("the user owner is an admin", function()
		expect(AdminRules.isAdmin(7, "Owner", 7, true, names)).toBe(true)
	end)

	t.test("a user ID matching the group ID grants no access", function()
		expect(AdminRules.isAdmin(7, "Other", 7, false, names)).toBe(false)
	end)

	t.test("another user is not an admin", function()
		expect(AdminRules.isAdmin(8, "Other", 7, true, names)).toBe(false)
	end)

	t.test("listed names ignore case under both ownership types", function()
		for _, name in { "ohBabamiki", "OHBABAMIKI", "ohbabamiki", "OhBaBaMiKi" } do
			expect(AdminRules.isAdmin(8, name, 7, true, names)).toBe(true)
			expect(AdminRules.isAdmin(8, name, 7, false, names)).toBe(true)
		end
	end)

	t.test("under group ownership both listed admins match regardless of case", function()
		local admins = { "ohBabamiki", "MakeNoMistakesPlease" }
		for _, name in admins do
			expect(AdminRules.isAdmin(8, name, 7, false, admins)).toBe(true)
			expect(AdminRules.isAdmin(8, string.upper(name), 7, false, admins)).toBe(true)
			expect(AdminRules.isAdmin(8, string.lower(name), 7, false, admins)).toBe(true)
		end
		expect(AdminRules.isAdmin(8, "Other", 7, false, admins)).toBe(false)
	end)

	t.test("containing a listed name is insufficient", function()
		expect(AdminRules.isAdmin(8, "XohBabamikiX", 7, false, names)).toBe(false)
	end)

	t.test("an empty list grants nobody access under group ownership", function()
		expect(AdminRules.isAdmin(7, "ohBabamiki", 7, false, {})).toBe(false)
	end)
end
