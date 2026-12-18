--!strict

local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local CFrame = roblox.CFrame

return function(t)
	local expect = t.expect
	local Guard = t.sandbox().require("src/shared/Net/Guard.luau")
	local nan = 0 / 0
	local inf = math.huge

	t.test("point accepts a normal position and rejects NaN, infinity, huge and non-vectors", function()
		local point = Guard.point()
		expect((point(Vector3.new(10, -5, 300)))).toBe(true)
		for _, bad in
			{
				Vector3.new(nan, 0, 0),
				Vector3.new(0, nan, 0),
				Vector3.new(0, 0, nan),
				Vector3.new(inf, 0, 0),
				Vector3.new(0, -inf, 0),
				Vector3.new(0, 0, 2e5),
				nil,
				5,
				"1,2,3",
				{},
				CFrame.new(),
				Vector2.new(1, 2),
			}
		do
			expect((point(bad))).toBe(false)
		end
	end)

	t.test("direction returns a unit vector and rejects zero, too long and NaN", function()
		local dir = Guard.direction(0.5, 10)
		local ok, v = dir(Vector3.new(0, 0, -4))
		expect(ok).toBe(true)
		expect(v.Magnitude).toBeNear(1)
		expect(v.Z).toBeNear(-1)
		for _, bad in
			{
				Vector3.zero,
				Vector3.new(0.1, 0, 0),
				Vector3.new(20, 0, 0),
				Vector3.new(nan, 1, 0),
				Vector3.new(inf, 1, 0),
				true,
			}
		do
			expect((dir(bad))).toBe(false)
		end
	end)

	t.test("oneOf, boolean, number, integer and text", function()
		local kind = Guard.oneOf("Large", "Small")
		expect((kind("Large"))).toBe(true)
		expect((kind("large"))).toBe(false)
		expect((kind(1))).toBe(false)
		expect((Guard.boolean(false))).toBe(true)
		expect((Guard.boolean(nil))).toBe(false)
		expect((Guard.boolean("true"))).toBe(false)
		local n = Guard.number(0, 10)
		expect((n(10))).toBe(true)
		expect((n(10.5))).toBe(false)
		expect((n(nan))).toBe(false)
		expect((n(-inf))).toBe(false)
		local i = Guard.integer(1, 3)
		expect((i(2))).toBe(true)
		expect((i(2.5))).toBe(false)
		local text = Guard.text(4)
		expect((text("abcd"))).toBe(true)
		expect((text("abcde"))).toBe(false)
		expect((text("\255\254"))).toBe(false)
	end)

	t.test("args rejects extra, missing and bad arguments", function()
		local checks = { Guard.boolean, Guard.point() }
		local ok, out = Guard.args(checks, true, Vector3.new(1, 2, 3))
		expect(ok).toBe(true)
		expect(out[2]).toBe(Vector3.new(1, 2, 3))
		expect((Guard.args(checks, true, Vector3.new(1, 2, 3), "extra"))).toBe(false)
		expect((Guard.args(checks, true))).toBe(false)
		expect((Guard.args(checks, Vector3.new(1, 2, 3), true))).toBe(false)
		expect((Guard.args({}, nil))).toBe(true)
		expect((Guard.args({}, 1))).toBe(false)
	end)

	t.test("limiter allows one packet per gap for each key", function()
		local limit = Guard.limiter(0.5)
		local a, b = {}, {}
		expect(limit:allow(a, 10)).toBe(true)
		expect(limit:allow(a, 10.2)).toBe(false)
		expect(limit:allow(b, 10.2)).toBe(true)
		expect(limit:allow(a, 10.5)).toBe(true)
		limit:forget(a)
		expect(limit:allow(a, 10.6)).toBe(true)
	end)
end
