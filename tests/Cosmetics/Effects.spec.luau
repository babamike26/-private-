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

	local petals = box.require("src/shared/Cosmetics/Effects/rose_petals.luau")
	t.test("both petals land flat by 0.4 seconds and stay there", function()
		t.expect(petals.count).toBe(2)
		for i = 1, petals.count do
			local landed = petals.pose(0.4, i, 1)
			t.expect(math.abs(landed.Y - 0.06) < 0.001).toBeTruthy()
			t.expect(landed.UpVector.Y).toBe(1)
			t.expect(petals.pose(1, i, 1)).toBe(landed)
		end
	end)

	t.test("oil stamps only on the ground and expires in the air", function()
		local s = State.new()
		local ground = frame(0, 2, 0)
		State.step(s, 0, camera, frame(0, 3, 0), nil, "olive_oil", 1, false, nil, nil, ground)
		State.step(s, 1, camera, frame(0, 8, 0), nil, "olive_oil", 1, false, nil, nil, nil)
		t.expect(#s.stamps).toBe(1)
		t.expect(s.stamps[1].frame).toBe(ground)
		State.step(s, 2, camera, frame(0, 9, 0), nil, "olive_oil", 1, false, nil, nil, nil)
		t.expect(#s.stamps).toBe(0)
	end)

	t.test("KO after a 30-stud fall uses this round's ground at 234 and 350 studs but not 351", function()
		local s = State.new()
		local function step(now, distance, round, feet, ground)
			State.step(s, now, frame(distance, 0, 0).Position, feet, round, nil, 1, false, "potted", nil, ground)
		end
		local fallen = frame(0, -30, 0)
		step(0, 0, "in", frame(0, 1, 0), frame())
		step(1, 0, "in", fallen, nil)
		step(2, 234, "out", nil, nil)
		t.expect(s.burst.frame).toBe(frame())
		step(3, 350, "out", nil, nil)
		t.expect(s.burst.frame).toBe(frame())
		step(4, 351, "out", nil, nil)
		t.expect(s.burst).toBeNil()
		step(5, 0, "in", fallen, nil)
		step(6, 0, "out", nil, nil)
		t.expect(s.burst.frame).toBe(fallen)
		step(7, 0, "in", frame(), frame())
		step(8, 351, "out", nil, nil)
		t.expect(s.burst).toBeNil()
	end)

	t.test("trail cap, expiry, stationary, swap, distance and death", function()
		local s = State.new()
		local function step(now, x, id)
			local feet = if x then frame(x, 0, 0) else nil
			local follow = id == "duck_parade"
			State.step(s, now, camera, feet, nil, id, petals.count, follow, nil, nil, if follow then nil else feet)
		end
		for i = 1, 30 do
			step(i / 100, i * 2, "rose_petals")
		end
		t.expect(#s.stamps).toBe(10)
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
