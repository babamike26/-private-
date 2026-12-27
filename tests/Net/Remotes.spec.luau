--!strict
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local CFrame = roblox.CFrame

return function(t)
	local expect = t.expect
	local Remotes = t.sandbox().require("src/shared/Net/Remotes.luau")
	local nan = 0 / 0

	local GOOD = { true, "Large", "Front", Vector3.new(3, 4, 0), 1, "Hat", "pigeon_nest" }
	local BAD = {
		nil,
		false,
		0,
		nan,
		math.huge,
		-1e300,
		"",
		"Fire",
		string.rep("x", 5000),
		{},
		{ X = 1, Y = 2, Z = 3 },
		Vector3.new(nan, 0, 0),
		Vector3.new(0, math.huge, 0),
		Vector3.new(0, 0, -1e9),
		Vector3.zero,
		Vector2.new(1, 1),
		CFrame.new(),
	}

	local function clockAt(v: { now: number }): () -> number
		return function()
			return v.now
		end
	end

	local function goodArgs(checks: { any }): { any }
		local out = {}
		for i, check in checks do
			for _, value in GOOD do
				if check(value) then
					out[i] = value
					break
				end
			end
			if out[i] == nil then
				error(`no good sample for argument {i}`)
			end
		end
		return out
	end

	local function each(fn: (name: string, key: string?, action: any) -> ())
		for name, spec in Remotes.list do
			if spec.plain then
				fn(name, nil, spec.plain)
			end
			for key, action in spec.toServer or {} do
				fn(name, key, action)
			end
		end
	end

	local function send(gate: any, player: any, key: string?, args: { any }, n: number): boolean
		if key then
			return (gate:check(player, key, table.unpack(args, 1, n)))
		end
		return (gate:check(player, table.unpack(args, 1, n)))
	end

	t.test("every listed client-to-server action accepts a good packet", function()
		each(function(name, key, action)
			local v = { now = 100 }
			local gate = Remotes.gate(name, clockAt(v))
			local args = goodArgs(action.args)
			if not send(gate, {}, key, args, #action.args) then
				error(`{name}.{key or "(plain)"} rejected a good packet`)
			end
		end)
	end)

	t.test("every argument of every action rejects bad values", function()
		each(function(name, key, action)
			local v = { now = 100 }
			local gate = Remotes.gate(name, clockAt(v))
			local good = goodArgs(action.args)
			for i, check in action.args do
				for b, bad in BAD do
					if check(bad) then
						continue
					end
					local args = table.clone(good)
					args[i] = bad
					v.now += 10
					if send(gate, {}, key, args, #action.args) then
						error(`{name}.{key or "(plain)"} argument {i} accepted bad value #{b} ({tostring(bad)})`)
					end
				end
			end
		end)
	end)

	t.test("unknown actions, missing action names and extra arguments are dropped", function()
		each(function(name, key, action)
			local v = { now = 100 }
			local gate = Remotes.gate(name, clockAt(v))
			local args = goodArgs(action.args)
			args[#action.args + 1] = "extra"
			expect(send(gate, {}, key, args, #action.args + 1)).toBe(false)
			if key then
				for _, bad in { "NoSuchAction", 1, nil, true, string.lower(key) .. "x" } do
					v.now += 10
					expect((gate:check({}, bad, table.unpack(goodArgs(action.args))))).toBe(false)
				end
			end
		end)
	end)

	t.test("a flood is cut to one packet per gap, per player", function()
		each(function(name, key, action)
			local v = { now = 100 }
			local gate = Remotes.gate(name, clockAt(v))
			local args = goodArgs(action.args)
			local p1, p2 = {}, {}
			expect(send(gate, p1, key, args, #action.args)).toBe(true)
			expect(send(gate, p1, key, args, #action.args)).toBe(false)
			expect(send(gate, p2, key, args, #action.args)).toBe(true)
			v.now += action.gap + 1e-6
			expect(send(gate, p1, key, args, #action.args)).toBe(true)
		end)
	end)

	t.test("a server-to-client remote has no gate", function()
		expect(function()
			Remotes.gate("Gauntlet")
		end).toThrow("not a client%-to%-server remote")
		expect(function()
			Remotes.gate("NotListed")
		end).toThrow("not a client%-to%-server remote")
	end)

	local function luauFiles(dir: string, out: { string })
		for _, entry in fs.readDir(dir) do
			local p = dir .. "/" .. entry
			if fs.isDir(p) then
				luauFiles(p, out)
			elseif string.match(entry, "%.luau$") then
				table.insert(out, p)
			end
		end
		return out
	end

	local function code(path: string): string
		local lines = {}
		for line in string.gmatch(fs.readFile(path), "[^\n]*") do
			table.insert(lines, (string.gsub(line, "%-%-.*$", "")))
		end
		return table.concat(lines, "\n")
	end

	local function count(text: string, pattern: string): number
		local n = 0
		for _ in string.gmatch(text, pattern) do
			n += 1
		end
		return n
	end

	t.test("every server handler file checks its packets through a listed gate", function()
		local problems = {}
		for _, path in luauFiles("src", {}) do
			local text = code(path)
			local handlers = count(text, "%.OnServerEvent%s*:%s*Connect") + count(text, "%.OnServerInvoke%s*=")
			if handlers == 0 then
				continue
			end
			if string.match(path, "^src/client/") or string.match(path, "^src/character/") then
				table.insert(problems, `{path}: server handler in a client script`)
			elseif count(text, "Remotes%.gate%s*%(") < handlers then
				table.insert(problems, `{path}: {handlers} handler(s) without a Remotes.gate`)
			end
			for gateName in string.gmatch(text, 'Remotes%.gate%(%s*"([^"]+)"') do
				if not Remotes.list[gateName] then
					table.insert(problems, `{path}: Remotes.gate("{gateName}") is not in the list`)
				end
			end
		end
		if #problems > 0 then
			error(table.concat(problems, "\n"))
		end
	end)

	t.test("every listed remote's owner file exists and names it", function()
		for name, spec in Remotes.list do
			if not fs.isFile(spec.owner) then
				error(`{name}: owner {spec.owner} does not exist`)
			end
			local text = fs.readFile(spec.owner)
			if not string.find(text, `"{name}"`, 1, true) then
				error(`{name}: {spec.owner} does not mention "{name}"`)
			end
		end
	end)

	t.test("no server script calls InvokeClient", function()
		for _, path in luauFiles("src", {}) do
			if string.find(code(path), ":InvokeClient(", 1, true) then
				error(`{path}: InvokeClient lets a client hang the server`)
			end
		end
	end)
end
