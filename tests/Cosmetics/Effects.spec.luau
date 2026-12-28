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

	local function effect(id)
		return box.require("src/shared/Cosmetics/Effects/" .. id .. ".luau")
	end
	local function close(a, b)
		t.expect(math.abs(a - b) < 0.0001).toBeTruthy()
	end
	t.test("ducks follow corners, hold positions and reset only beyond 20 studs", function()
		local ducks = effect("duck_parade")
		close(ducks.scale, 0.55)
		local s = State.new()
		local function move(cf)
			State.step(s, 0, camera, cf, nil, "duck_parade", 4, true, nil, nil, cf)
		end
		move(frame())
		for i, d in { 2, 3.6, 5.2, 6.8 } do
			close(ducks.distance(i), d)
			close(State.frameBack(s.path, d).Z, d)
			close(ducks.pose(0, i).Z, 0)
		end
		move(frame(0, 0, -5))
		move(frame(3, 0, -5))
		local first = State.frameBack(s.path, 2)
		close(first.X, 1)
		close(first.LookVector.X, 1)
		local second = State.frameBack(s.path, 3.6)
		close(second.Z, -4.4)
		close(second.LookVector.Z, -1)
		move(frame(3, 0, -5) * roblox.CFrame.Angles(0, 1, 0))
		t.expect(State.frameBack(s.path, 2)).toBe(first)
		move(frame(23, 0, -5))
		close(State.frameBack(s.path, 2).X, 21)
		move(frame(44, 0, -5))
		t.expect(#s.path).toBe(1)
		close(State.frameBack(s.path, 2).Z, -3)
	end)
	t.test("ducks hold floor height and spacing through a standing jump", function()
		local s = State.new()
		local function step(z, y, ground)
			State.step(s, 0, camera, frame(0, y, z), nil, "duck_parade", 4, true, nil, nil, ground)
		end
		step(0, 4, nil)
		step(0, 2, nil)
		t.expect(#s.path).toBe(1)
		close(s.path[1].Y, 4)
		step(0, 0.1, frame())
		t.expect(#s.path).toBe(1)
		local floor = frame(0, 0, -8)
		for _, y in { 0, 2, 6, 3, 0 } do
			step(-8, y, if y == 0 then floor else nil)
			for _, d in { 2, 3.6, 5.2, 6.8 } do
				local duck = State.frameBack(s.path, d)
				close(duck.Y, 0)
				close(duck.Z, -8 + d)
				close(duck.X, 0)
			end
		end
	end)
	t.test("thumb rotates around its middle and scrolls and coins settle flat", function()
		local thumb = effect("thumbs_down")
		for _, age in { 0, 0.25, 0.5, 1 } do
			local v = math.min(1, age * 2)
			local pose = thumb.pose(age)
			close((pose * frame(0, 3.1, 0)).Y, 3.7 + 1.6 * (1 - v) + 0.2 * math.sin(age * 6))
			close(pose.UpVector.Y, math.cos(math.pi * (1 - v)))
		end
		local scroll = effect("senator_scrolls")
		for _, age in { 0, 0.5, 1, 1.4 } do
			local h = math.max(0, 1 - age)
			local pose = scroll.pose(age, 1, 2)
			close(pose.Y, 0.1 + 1.8 * h)
			local expected = roblox.CFrame.Angles(0, 2, 0) * roblox.CFrame.Angles(math.pi / 2 + 5 * h, 0, 0)
			close((pose.UpVector - expected.UpVector).Magnitude, 0)
			local coin = scroll.pose(age, 1, 3)
			close(coin.Y, 0.02 + 1.8 * h)
			local flat = roblox.CFrame.Angles(0, 3, 0) * roblox.CFrame.Angles(5 * h, 0, 0)
			close((coin.UpVector - flat.UpVector).Magnitude, 0)
		end
	end)
	t.test("winner props clear the winner and trophy tracks head height", function()
		local statue = effect("own_statue")
		close(statue.pose(1, 1).X, 4)
		local trophy = statue.pose(1, 2, 1, frame(4, 7, 0).Position)
		close(trophy.X, 4)
		close(trophy.Y, 7.3)
		close(effect("senator_speech").pose(1).Z, -2.6)
		local grapes = effect("grape_break").pose(2, 2)
		close(grapes.X, 2.6)
		close(grapes.Y, 4.2)
		close(grapes.Z, -0.6)
	end)
	t.test("crumble starts as two legs, nine torso blocks and one head", function()
		local figure = effect("statue_crumble")
		t.expect(figure.count).toBe(14)
		local i = 0
		for row, columns in { { -1, 1 }, { -1, 1 }, { -1, 0, 1 }, { -1, 0, 1 }, { -1, 0, 1 }, { 0 } } do
			for _, x in columns do
				i += 1
				local pose = figure.pose(0, i)
				close(pose.X, x)
				close(pose.Y, 0.45 + (row - 1) * 0.8)
				close(figure.pose(2, i).Y, 0.45)
			end
		end
	end)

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
