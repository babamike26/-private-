--!strict
return function(t)
	local expect = t.expect

	local function setup()
		local Brain = t.sandbox().require("src/shared/BotKit/Brain.luau")
		local log = {}
		local function action(name: string, score: number, status: string?, extra: { [string]: any }?)
			local a: any = {
				name = name,
				score = function()
					return score
				end,
				enter = function()
					table.insert(log, "enter " .. name)
				end,
				exit = function()
					table.insert(log, "exit " .. name)
				end,
				run = function()
					return status or "running"
				end,
			}
			for k, v in extra or {} do
				a[k] = v
			end
			return a
		end
		return Brain, action, log
	end

	t.test("picks the highest scoring action", function()
		local Brain, action = setup()
		local brain = Brain.new({ action("walk", 0.3), action("attack", 0.8), action("flee", 0.5) })
		Brain.step(brain, {}, 0.1, 0)
		expect(Brain.describe(brain)).toBe("attack")
	end)

	t.test("idle when no action scores above zero", function()
		local Brain, action = setup()
		local brain = Brain.new({ action("walk", 0), action("attack", -1) })
		Brain.step(brain, {}, 0.1, 0)
		expect(Brain.describe(brain)).toBe("idle")
		expect(brain.current).toBeNil()
	end)

	t.test("keeps the active action when a rival is only slightly better", function()
		local Brain, action = setup()
		local scoreB = 0
		local a = action("a", 0.5)
		local b = action("b", 0)
		b.score = function()
			return scoreB
		end
		local brain = Brain.new({ a, b })
		Brain.step(brain, {}, 0.1, 0)
		expect(Brain.describe(brain)).toBe("a")
		scoreB = 0.55
		Brain.step(brain, {}, 0.1, 1)
		expect(Brain.describe(brain)).toBe("a")
		scoreB = 0.7
		Brain.step(brain, {}, 0.1, 2)
		expect(Brain.describe(brain)).toBe("b")
	end)

	t.test("commit holds the action until the time is up", function()
		local Brain, action = setup()
		local scoreB = 0
		local a = action("a", 0.5, nil, { commit = 2 })
		local b = action("b", 0)
		b.score = function()
			return scoreB
		end
		local brain = Brain.new({ a, b })
		Brain.step(brain, {}, 0.1, 0)
		scoreB = 5
		Brain.step(brain, {}, 0.1, 1.9)
		expect(Brain.describe(brain)).toBe("a")
		Brain.step(brain, {}, 0.1, 2)
		expect(Brain.describe(brain)).toBe("b")
	end)

	t.test("calls enter and exit once per switch", function()
		local Brain, action, log = setup()
		local scoreB = 0
		local b = action("b", 0)
		b.score = function()
			return scoreB
		end
		local brain = Brain.new({ action("a", 0.5), b })
		Brain.step(brain, {}, 0.1, 0)
		Brain.step(brain, {}, 0.1, 1)
		scoreB = 1
		Brain.step(brain, {}, 0.1, 2)
		Brain.stop(brain, {}, 3)
		expect(table.concat(log, ",")).toBe("enter a,exit a,enter b,exit b")
		expect(Brain.describe(brain)).toBe("idle")
	end)

	t.test("a finished action cools down before it runs again", function()
		local Brain, action = setup()
		local brain = Brain.new({ action("jump", 1, "done", { cooldown = 1 }), action("walk", 0.2) })
		Brain.step(brain, {}, 0.1, 0)
		expect(brain.cooldowns.jump).toBe(1)
		expect(Brain.describe(brain)).toBe("idle")
		Brain.step(brain, {}, 0.1, 0.5)
		expect(Brain.describe(brain)).toBe("walk")
		expect(brain.scores.jump).toBe(0)
		Brain.step(brain, {}, 0.1, 1)
		expect(brain.scores.jump).toBe(1)
	end)

	t.test("the default cooldown is a quarter second", function()
		local Brain, action = setup()
		local brain = Brain.new({ action("swing", 1, "failed") })
		Brain.step(brain, {}, 0.1, 10)
		expect(brain.cooldowns.swing).toBeNear(10.25)
	end)

	t.test("mistake makes the bot take the second best action", function()
		local Brain, action = setup()
		local brain = Brain.new({ action("best", 0.9), action("second", 0.6), action("worst", 0.1) })
		local always = {
			NextNumber = function()
				return 0
			end,
		}
		local never = {
			NextNumber = function()
				return 0.99
			end,
		}
		expect(Brain.choose(brain, {}, 0, always, 0.5).name).toBe("second")
		expect(Brain.choose(brain, {}, 0, never, 0.5).name).toBe("best")
		expect(Brain.choose(brain, {}, 0, always, 0).name).toBe("best")
	end)
end
