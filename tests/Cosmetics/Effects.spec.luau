--!strict
return function(t)
	local box = t.sandbox()
	local Catalog = box.require("src/shared/Cosmetics/Catalog.luau")
	local State = box.require("src/shared/Cosmetics/EffectState.luau")
	local roblox = require("@lune/roblox")
	local frame = roblox.CFrame.new
	local camera = frame().Position
	local counts = { duck_parade = 4, pigeon_airlift = 5 }
	local props = {
		duck_parade = "prop_duckling",
		coin_spill = "prop_coin",
		senator_scrolls = "prop_scroll",
		potted = "prop_pot",
		pigeon_airlift = "prop_pigeon",
		thumbs_down = "prop_thumb",
	}
	for _, item in Catalog.items do
		if item.slot ~= "Trail" and item.slot ~= "KoEffect" then
			continue
		end
		t.test(item.id .. " draws the expected pieces", function()
			local effect = box.require("src/shared/Cosmetics/Effects/" .. item.id .. ".luau")
			t.expect(effect.count > 0 and effect.count <= 20).toBeTruthy()
			if counts[item.id] then
				t.expect(effect.count).toBe(counts[item.id])
			end
			for i = 1, effect.count do
				if props[item.id] then
					t.expect(effect.prop(i, 1)).toBe(props[item.id])
					if item.id == "senator_scrolls" then
						t.expect(effect.prop(i, 3)).toBe("prop_coin")
					end
				else
					local part = roblox.Instance.new("Part")
					effect.setup(part, i)
					t.expect(part.Size.X > 0).toBeTruthy()
					local size = part.Size
					if size.X ~= size.Y or size.Y ~= size.Z then
						t.expect(part.Shape == roblox.Enum.PartType.Ball).toBe(false)
					end
					if
						item.id == "rose_petals"
						or item.id == "olive_oil"
						or (item.id == "jupiter_says_no" and i == 8)
						or (item.id == "jupiter_storm" and i ~= 4)
					then
						t.expect(part.Shape).toBe(roblox.Enum.PartType.Block)
						t.expect(part:FindFirstChildOfClass("SpecialMesh").MeshType).toBe(roblox.Enum.MeshType.Sphere)
					end
				end
				for _, age in { 0, 0.5, 1.4, 2.49 } do
					local pose, alpha = effect.pose(age, i, 1)
					t.expect(pose).toBeType("CFrame")
					t.expect((alpha or 0) >= 0 and (alpha or 0) <= 1).toBeTruthy()
				end
			end
		end)
	end

	t.test("trail cap, expiry, stationary, swap, distance and death", function()
		local s = State.new()
		local function step(now, x, id)
			State.step(s, now, camera, if x then frame(x, 0, 0) else nil, nil, id, 3, id == "duck_parade", nil)
		end
		for i = 1, 30 do
			step(i / 100, i * 2, "rose_petals")
		end
		t.expect(#s.stamps).toBe(6)
		step(2, 60, "rose_petals")
		step(3, 60, "rose_petals")
		t.expect(#s.stamps).toBe(0)
		step(4, 150, "duck_parade")
		step(5, 149, "duck_parade")
		t.expect(#s.stamps).toBe(1)
		step(6, 151, "duck_parade")
		t.expect(#s.stamps).toBe(0)
		step(7, 10, "rose_petals")
		step(8, 10, nil)
		t.expect(#s.stamps).toBe(0)
		step(9, 10, "duck_parade")
		step(10, nil, "duck_parade")
		t.expect(#s.stamps).toBe(0)
	end)

	t.test("one KO at last in position survives teleport for 2.5 seconds", function()
		local s = State.new()
		local function step(now, x, round, id)
			State.step(s, now, camera, if x then frame(x, 0, 0) else nil, round, nil, 1, false, id)
		end
		step(0, 1, "out", "potted")
		t.expect(s.burst).toBeNil()
		step(1, 4, "in", "potted")
		step(2, 8, "in", "potted")
		step(3, nil, "in", "potted")
		step(4, 500, "out", "potted")
		step(6.49, 500, "out", "potted")
		t.expect(s.burst.frame.Position.X).toBe(8)
		t.expect(s.burst.start).toBe(4)
		step(6.5, 500, "out", "potted")
		t.expect(s.burst).toBeNil()
		step(7, 8, "in", "potted")
		step(8, 500, "out", "potted")
		step(9, 500, "out", nil)
		t.expect(s.burst).toBeNil()
	end)
end
