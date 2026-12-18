--!strict
export type Check = (value: any) -> (boolean, any)

local Guard = {}

Guard.MAX_COORD = 1e5

local function finite(n: number): boolean
	return n == n and n > -math.huge and n < math.huge
end

function Guard.finite(n: any): boolean
	return type(n) == "number" and finite(n)
end

function Guard.finiteVector(v: any): boolean
	return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end

function Guard.boolean(value: any): (boolean, any)
	return type(value) == "boolean", value
end

function Guard.oneOf(...: string): Check
	local allowed: { [string]: boolean } = {}
	for _, v in { ... } do
		allowed[v] = true
	end
	return function(value: any): (boolean, any)
		return type(value) == "string" and allowed[value] == true, value
	end
end

function Guard.number(min: number, max: number): Check
	return function(value: any): (boolean, any)
		return Guard.finite(value) and value >= min and value <= max, value
	end
end

function Guard.integer(min: number, max: number): Check
	return function(value: any): (boolean, any)
		return Guard.finite(value) and value % 1 == 0 and value >= min and value <= max, value
	end
end

function Guard.text(maxLength: number): Check
	return function(value: any): (boolean, any)
		return type(value) == "string" and #value <= maxLength and utf8.len(value) ~= nil, value
	end
end

function Guard.point(maxCoord: number?): Check
	local limit = maxCoord or Guard.MAX_COORD
	return function(value: any): (boolean, any)
		if not Guard.finiteVector(value) then
			return false, nil
		end
		local v = value :: Vector3
		return math.abs(v.X) <= limit and math.abs(v.Y) <= limit and math.abs(v.Z) <= limit, v
	end
end

function Guard.direction(minLength: number?, maxLength: number?): Check
	local lo, hi = minLength or 0.01, maxLength or Guard.MAX_COORD
	return function(value: any): (boolean, any)
		if not Guard.finiteVector(value) then
			return false, nil
		end
		local m = (value :: Vector3).Magnitude
		if m < lo or m > hi then
			return false, nil
		end
		return true, (value :: Vector3) / m
	end
end

function Guard.args(checks: { Check }, ...: any): (boolean, { any })
	local n = select("#", ...)
	while n > #checks and select(n, ...) == nil do
		n -= 1
	end
	if n > #checks then
		return false, {}
	end
	local out = table.create(#checks)
	for i, check in checks do
		local ok, value = check((select(i, ...)))
		if not ok then
			return false, {}
		end
		out[i] = value
	end
	return true, out
end

export type Limiter = {
	allow: (self: Limiter, key: any, now: number) -> boolean,
	forget: (self: Limiter, key: any) -> (),
}

function Guard.limiter(gap: number): Limiter
	local last: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
	local limiter = {}
	function limiter.allow(_, key: any, now: number): boolean
		local t = last[key]
		if t and now - t < gap then
			return false
		end
		last[key] = now
		return true
	end
	function limiter.forget(_, key: any)
		last[key] = nil
	end
	return limiter :: any
end

return Guard
