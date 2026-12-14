--!strict
-- build-test-copy.luau: make a clean local test copy from a saved base map plus the code of one worktree.
--
-- Run by tools/playtest.ps1. Manual use (from the worktree folder):
--   rojo build default.project.json -o builds/code.rbxl
--   lune run tools/lune/build-test-copy.luau <base-map.rbxl> <code.rbxl> <out.rbxl> <default.project.json> [Name=Value ...]
--
-- What it does:
--   1. Loads the base map (a place file that holds the map, UI and assets).
--   2. In every Rojo-mapped container ($path nodes in default.project.json), removes:
--        - every script (Script, LocalScript, ModuleScript) at the top level of the container;
--        - every instance with the same name as an instance that the code build puts there;
--        - everything in ServerStorage.MiniGames (only mini game modules live there).
--      This removes stale scripts that Rojo never deletes ($ignoreUnknownInstances).
--   3. Copies the code build's instances into those containers.
--   4. Clears the test attributes on ServerStorage (ForceGame, Bots, BotSkill, <Mode>Bots, <Mode>BotSkill,
--      NavalTestRole), then sets the Name=Value pairs given on the command line.
--   5. Writes the result to <out.rbxl>. The base map file is never changed.
-- Values: "true"/"false" become booleans, numbers become numbers, everything else is a string.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

type Instance = roblox.Instance

local args = process.args
if #args < 4 then
	print("Usage: lune run build-test-copy.luau <base-map.rbxl> <code.rbxl> <out.rbxl> <project.json> [Name=Value ...]")
	process.exit(2)
end
local basePath, codePath, outPath, projectPath = args[1], args[2], args[3], args[4]

local function fail(message: string): never
	print("STOPPED: " .. message)
	process.exit(1)
	error(message)
end

for _, p in { basePath, codePath, projectPath } do
	if not fs.isFile(p) then
		fail("file not found: " .. p)
	end
end
if outPath == basePath then
	fail("the output file must not be the base map")
end

-- Test-only attributes on ServerStorage. Keep in sync with tools/studio-plugins/PlaytestGuard.server.lua.
local function isTestAttribute(name: string): boolean
	return name == "ForceGame"
		or name == "NavalTestRole"
		or string.match(name, "Bots$") ~= nil
		or string.match(name, "BotSkill$") ~= nil
end

-- 1. Rojo-mapped containers: every node with a $path.
local project = serde.decode("json", fs.readFile(projectPath))
local containers: { { string } } = {}
local function walk(node: { [string]: any }, path: { string })
	for key, child in node do
		if string.sub(key, 1, 1) ~= "$" and type(child) == "table" then
			local childPath = table.clone(path)
			table.insert(childPath, key)
			if child["$path"] ~= nil then
				table.insert(containers, childPath)
			end
			walk(child, childPath)
		end
	end
end
walk(project.tree, {})
if #containers == 0 then
	fail("no $path nodes in " .. projectPath)
end

local base = roblox.deserializePlace(fs.readFile(basePath))
local code = roblox.deserializePlace(fs.readFile(codePath))

local function resolve(game: any, path: { string }, create: Instance?): Instance?
	local current: Instance = game:GetService(path[1])
	for i = 2, #path do
		local nextChild = current:FindFirstChild(path[i])
		if not nextChild then
			if not create then
				return nil
			end
			-- create the missing folder in the base map, same class as in the code build
			local made = roblox.Instance.new(create.ClassName)
			made.Name = path[i]
			made.Parent = current
			nextChild = made
		end
		current = nextChild :: Instance
	end
	return current
end

local removed, added, kept = 0, 0, 0
for _, path in containers do
	local label = table.concat(path, ".")
	local codeContainer = resolve(code, path, nil)
	if not codeContainer then
		print(`  {label}: not in the code build, skipped`)
		continue
	end
	local baseContainer = resolve(base, path, codeContainer) :: Instance
	local isMiniGames = path[#path] == "MiniGames"

	local codeNames: { [string]: boolean } = {}
	for _, child in codeContainer:GetChildren() do
		codeNames[child.Name] = true
	end

	for _, child in baseContainer:GetChildren() do
		if isMiniGames or child:IsA("LuaSourceContainer") or codeNames[child.Name] then
			print(`  removed {label}.{child.Name} ({child.ClassName})`)
			child:Destroy()
			removed += 1
		else
			kept += 1
		end
	end

	for _, child in codeContainer:GetChildren() do
		child:Clone().Parent = baseContainer
		added += 1
	end
	print(`  {label}: {#codeContainer:GetChildren()} from the code build`)
end

-- 4. attributes
local serverStorage = base:GetService("ServerStorage")
for name in serverStorage:GetAttributes() do
	if isTestAttribute(name) then
		serverStorage:SetAttribute(name, nil)
		print(`  cleared ServerStorage.{name}`)
	end
end
for i = 5, #args do
	local name, raw = string.match(args[i], "^([%w_]+)=(.*)$")
	if not name or not raw then
		fail("bad attribute argument (use Name=Value): " .. args[i])
	end
	local value: any = raw
	if raw == "true" then
		value = true
	elseif raw == "false" then
		value = false
	elseif tonumber(raw) ~= nil then
		value = tonumber(raw)
	end
	serverStorage:SetAttribute(name :: string, value)
	print(`  set ServerStorage.{name} = {raw}`)
end

fs.writeFile(outPath, roblox.serializePlace(base))
print(`Test copy written: {outPath} ({removed} removed, {added} added, {kept} non-script objects kept)`)
