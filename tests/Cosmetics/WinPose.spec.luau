--!strict
return function(t)
	local box = t.sandbox()
	local Catalog = box.require("src/shared/Cosmetics/Catalog.luau")
	local Rules = box.require("src/shared/Cosmetics/Rules.luau")
	local State = box.require("src/shared/Cosmetics/EffectState.luau")
	local frame = require("@lune/roblox").CFrame.new

	t.test("preview is Studio only, ignores unknown ids and uses the last item per slot", function()
		local ids = "senator, missing, lyre_solo, stick_horse"
		t.expect(next(Rules.preview(false, ids, Catalog.get))).toBeNil()
		t.expect(next(Rules.preview(true, nil, Catalog.get))).toBeNil()
		local preview = Rules.preview(true, ids, Catalog.get)
		t.expect(preview.Title).toBe("senator")
		t.expect(preview.WinPose).toBe("stick_horse")
		for _, item in Catalog.items do
			t.expect(Rules.preview(true, item.id, Catalog.get)[item.slot]).toBe(item.id)
		end
	end)

	local props = {
		lyre_solo = { "prop_lyre" },
		stick_horse = { "prop_horse" },
		grape_break = { "prop_couch", "prop_grapes", "prop_pigeon" },
		own_statue = { "prop_stand", "prop_trophy" },
		senator_speech = { "prop_lectern" },
	}
	for _, item in Catalog.items do
		if item.slot ~= "WinPose" then
			continue
		end
		t.test(item.id .. " winner props", function()
			local effect = box.require("src/shared/Cosmetics/Effects/" .. item.id .. ".luau")
			t.expect(effect.count).toBe(#props[item.id])
			for i, prop in props[item.id] do
				t.expect(effect.prop(i)).toBe(prop)
				for _, age in { 0, 1, 2.5, 4.99 } do
					t.expect(effect.pose(age, i)).toBeType("CFrame")
				end
			end
		end)
	end

	t.test("winner follows for five seconds without replay on reentry or swap", function()
		local s = State.new()
		local function step(now, round, x, id)
			State.step(s, now, frame().Position, x and frame(x, 0, 0), round, nil, 1, false, nil, id)
			return s.pose
		end
		local id = "lyre_solo"
		t.expect(step(1, "in", 1, id)).toBeNil()
		local pose = step(2, "won", 2, id)
		t.expect(step(3, "won", 150, id)).toBe(pose)
		t.expect(pose.frame.Position.X).toBe(150)
		t.expect(step(4, "won", 151, id)).toBeNil()
		t.expect(step(5, "won", 0, nil)).toBeNil()
		t.expect(step(6.99, "won", 0, "stick_horse").start).toBe(2)
		t.expect(step(7, "won", 0, id)).toBeNil()
		t.expect(step(8, nil, 0, id)).toBeNil()
		t.expect(step(9, "won", 0, id).start).toBe(9)
		t.expect(step(10, "won", nil, id)).toBeNil()
	end)
end
