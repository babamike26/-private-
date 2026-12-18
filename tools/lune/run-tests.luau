--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

type Test = { file: string, name: string, fn: () -> () }

local tests: { Test } = {}
local currentFile = ""

local function show(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local function expect(actual: any)
	local function fail(message: string): never
		error(message, 3)
	end
	local e = {}
	function e.toBe(expected: any)
		if actual ~= expected then
			fail(`expected {show(expected)}, got {show(actual)}`)
		end
	end
	function e.never(expected: any)
		if actual == expected then
			fail(`expected anything but {show(expected)}`)
		end
	end
	function e.toBeNear(expected: number, epsilon: number?)
		if type(actual) ~= "number" or not (math.abs(actual - expected) <= (epsilon or 1e-6)) then
			fail(`expected {show(expected)} (+-{epsilon or 1e-6}), got {show(actual)}`)
		end
	end
	function e.toBeTruthy()
		if not actual then
			fail(`expected a truthy value, got {show(actual)}`)
		end
	end
	function e.toBeNil()
		if actual ~= nil then
			fail(`expected nil, got {show(actual)}`)
		end
	end
	function e.toBeType(expected: string)
		if typeof(actual) ~= expected then
			fail(`expected type {expected}, got {typeof(actual)} ({show(actual)})`)
		end
	end
	function e.toMatch(pattern: string)
		if type(actual) ~= "string" or string.match(actual, pattern) == nil then
			fail(`expected a string matching {show(pattern)}, got {show(actual)}`)
		end
	end
	function e.toThrow(pattern: string?)
		if type(actual) ~= "function" then
			fail(`expected a function, got {show(actual)}`)
		end
		local ok, err = pcall(actual)
		if ok then
			fail("expected an error, got none")
		end
		if pattern and not string.find(tostring(err), pattern) then
			fail(`expected an error matching {show(pattern)}, got {show(err)}`)
		end
	end
	return e
end

local Random = {}
Random.__index = Random

function Random.new(seed: number?)
	return setmetatable({ state = math.floor(seed or os.clock() * 1e6) % 2147483647 + 1 }, Random)
end

function Random.step(self: any): number
	self.state = (self.state * 48271) % 2147483647
	return (self.state - 1) / 2147483646
end

function Random.NextNumber(self: any, min: number?, max: number?): number
	local lo, hi = min or 0, max or 1
	return lo + (hi - lo) * Random.step(self)
end

function Random.NextInteger(self: any, min: number, max: number): number
	return min + math.floor(Random.step(self) * (max - min + 1) - 1e-9)
end

local ROBLOX_TYPES = {
	"Axes",
	"BrickColor",
	"CFrame",
	"Color3",
	"ColorSequence",
	"ColorSequenceKeypoint",
	"Enum",
	"Faces",
	"Font",
	"Instance",
	"NumberRange",
	"NumberSequence",
	"NumberSequenceKeypoint",
	"PhysicalProperties",
	"Ray",
	"Rect",
	"Region3",
	"Region3int16",
	"UDim",
	"UDim2",
	"Vector2",
	"Vector2int16",
	"Vector3",
	"Vector3int16",
}

local base: { [string]: any } = {
	assert = assert,
	bit32 = bit32,
	buffer = buffer,
	coroutine = coroutine,
	error = error,
	getmetatable = getmetatable,
	ipairs = ipairs,
	math = math,
	next = next,
	os = os,
	pairs = pairs,
	pcall = pcall,
	print = print,
	rawequal = rawequal,
	rawget = rawget,
	rawlen = rawlen,
	rawset = rawset,
	select = select,
	setmetatable = setmetatable,
	string = string,
	table = table,
	task = task,
	tick = os.clock,
	time = os.clock,
	tonumber = tonumber,
	tostring = tostring,
	type = type,
	typeof = typeof,
	utf8 = utf8,
	vector = vector,
	warn = print,
	xpcall = xpcall,
}
for _, name in ROBLOX_TYPES do
	base[name] = (roblox :: any)[name]
end

local files: { [string]: boolean } = {}
local dirs: { [string]: boolean } = {}

local function scan(dir: string)
	dirs[dir] = true
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			scan(p)
		else
			files[p] = true
		end
	end
end
scan("src")

local function sandbox()
	local game = roblox.Instance.new("DataModel")
	local cache: { [string]: any } = {}
	local loading: { [string]: boolean } = {}
	local random = table.clone(Random)
	random.__index = random
	function random.new(seed: number?)
		return setmetatable({ state = math.floor(seed or os.clock() * 1e6) % 2147483647 + 1 }, random)
	end
	local loadFile: (file: string, script: any) -> any

	local function node(path: string): any
		local function file(): string?
			if files[path .. ".luau"] then
				return path .. ".luau"
			elseif files[path .. "/init.luau"] then
				return path .. "/init.luau"
			end
			return nil
		end
		local function child(name: string): any
			local p = path .. "/" .. name
			if files[p .. ".luau"] or dirs[p] then
				return node(p)
			end
			return nil
		end
		local self = {}
		return setmetatable(self, {
			__index = function(_, key: string): any
				if key == "Name" then
					return string.match(path, "([^/]+)$")
				elseif key == "Parent" then
					return node(string.match(path, "^(.*)/[^/]+$") or ".")
				elseif key == "FindFirstChild" or key == "WaitForChild" then
					return function(_, name: string)
						return child(name)
					end
				elseif key == "IsA" then
					return function(_, class: string)
						return class == "ModuleScript" and file() ~= nil
					end
				elseif key == "__file" then
					return file()
				end
				local found = child(key)
				if found == nil then
					error(`{key} is not a valid member of {path}`, 2)
				end
				return found
			end,
		})
	end

	local function requireNode(target: any): any
		local file = if type(target) == "table" then target.__file else nil
		if not file then
			error(`require: not a module in the repo: {tostring(target)}`, 2)
		end
		return loadFile(file, target)
	end

	function loadFile(file: string, script: any): any
		if loading[file] then
			error(`require: cyclic require of {file}`, 2)
		end
		if cache[file] == nil then
			loading[file] = true
			local env = table.clone(base)
			env.Random = random
			env.game = game
			env.workspace = game:GetService("Workspace")
			env.script = script
			env.require = requireNode
			local chunk = luau.load(fs.readFile(file), { debugName = file, environment = env :: any })
			local ok, result = pcall(chunk)
			loading[file] = nil
			if not ok then
				error(result, 0)
			end
			cache[file] = result
		end
		return cache[file]
	end

	return {
		game = game,
		require = function(file: string): any
			local path = string.gsub(string.gsub(file, "\\", "/"), "%.luau$", "")
			path = string.gsub(path, "/init$", "")
			return requireNode(node(path))
		end,
	}
end

local t = {
	expect = expect,
	sandbox = sandbox,
	Random = Random,
	test = function(name: string, fn: () -> ())
		table.insert(tests, { file = currentFile, name = name, fn = fn })
	end,
}

local function collect(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			collect(p, out)
		elseif string.match(name, "%.spec%.luau$") then
			table.insert(out, p)
		end
	end
end

local filter = process.args[1]
local specs = {}
collect("tests", specs)
table.sort(specs)

for _, spec in specs do
	if filter and not string.find(spec, filter, 1, true) then
		continue
	end
	currentFile = spec
	local chunk = luau.load(fs.readFile(spec), { debugName = spec })
	local ok, register = pcall(chunk)
	if not ok or type(register) ~= "function" then
		table.insert(tests, {
			file = spec,
			name = "(load)",
			fn = function()
				error(if ok then "a spec file must return function(t)" else register, 0)
			end,
		})
	else
		local registered, err = pcall(register, t)
		if not registered then
			table.insert(tests, {
				file = spec,
				name = "(register)",
				fn = function()
					error(err, 0)
				end,
			})
		end
	end
end

local failed = 0
for _, test in tests do
	local ok, err = pcall(test.fn)
	if ok then
		print(`PASS  {test.file}: {test.name}`)
	else
		failed += 1
		print(`FAIL  {test.file}: {test.name}\n      {err}`)
	end
end

print(`\n{#tests - failed} passed, {failed} failed, {#tests} total`)
if #tests == 0 or failed > 0 then
	process.exit(1)
end
