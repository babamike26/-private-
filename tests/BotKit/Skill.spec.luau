--!strict
return function(t)
	local expect = t.expect

	local function setup(attributes: { [string]: any }?)
		local box = t.sandbox()
		local storage = box.game:GetService("ServerStorage")
		for name, value in attributes or {} do
			storage:SetAttribute(name, value)
		end
		return box.require("src/shared/BotKit/Skill.luau")
	end

	t.test("Medium when no attribute is set", function()
		expect(setup().read("Duels").name).toBe("Medium")
		expect(setup().read().name).toBe("Medium")
	end)

	t.test("BotSkill sets every mode", function()
		local Skill = setup({ BotSkill = "Hard" })
		expect(Skill.read("Duels").name).toBe("Hard")
		expect(Skill.read("Naval").name).toBe("Hard")
	end)

	t.test("<Mode>BotSkill overrides BotSkill for that mode only", function()
		local Skill = setup({ BotSkill = "Hard", DuelsBotSkill = "Easy" })
		expect(Skill.read("Duels").name).toBe("Easy")
		expect(Skill.read("Naval").name).toBe("Hard")
	end)

	t.test("an unknown skill name falls back to Medium", function()
		expect(setup({ BotSkill = "Impossible" }).read("Duels").name).toBe("Medium")
		expect(setup({ BotSkill = 3 }).read().name).toBe("Medium")
	end)

	t.test("Bots = false turns bots off everywhere", function()
		local Skill = setup({ Bots = false })
		expect(Skill.enabled()).toBe(false)
		expect(Skill.enabled("Naval")).toBe(false)
	end)

	t.test("<Mode>Bots = false turns bots off in that mode only", function()
		local Skill = setup({ NavalBots = false })
		expect(Skill.enabled("Naval")).toBe(false)
		expect(Skill.enabled("Duels")).toBe(true)
		expect(Skill.enabled()).toBe(true)
	end)

	t.test("harder profiles react faster, aim better and make fewer mistakes", function()
		local p = setup().Profiles
		for _, field in { "think", "reactMin", "reactMax", "aimYaw", "aimPitch", "mistake" } do
			expect(p.Easy[field] > p.Medium[field] and p.Medium[field] > p.Hard[field]).toBe(true)
		end
		for _, field in { "lead", "speed", "hazardMargin" } do
			expect(p.Easy[field] < p.Medium[field] and p.Medium[field] < p.Hard[field]).toBe(true)
		end
	end)

	t.test("react stays inside the profile range", function()
		local Skill = setup()
		local rng = t.Random.new(7)
		for _, profile in Skill.Profiles do
			for _ = 1, 200 do
				local delay = Skill.react(profile, rng)
				expect(delay >= profile.reactMin and delay <= profile.reactMax).toBe(true)
			end
		end
	end)
end
