--!strict
return function(t)
	local expect = t.expect
	local box = t.sandbox()
	local ModelAssets = box.require("src/shared/ModelAssets.luau")
	local NavalMeshMap = box.require("src/minigames/NavalBattle/NavalMeshMap.luau")

	t.test("every mesh has an asset id, an optional texture id and a size with no negative side", function()
		local count = 0
		for setName, set in ModelAssets do
			for meshName, entry in set do
				local where = `{setName}.{meshName}`
				expect(entry.mesh).toMatch("^rbxassetid://%d+$")
				if entry.texture ~= nil then
					expect(entry.texture).toMatch("^rbxassetid://%d+$")
				end
				expect(entry.size).toBeType("Vector3")
				local s = entry.size
				if s.X < 0 or s.Y < 0 or s.Z < 0 or s.Magnitude == 0 then
					error(`{where}: bad size {s}`)
				end
				count += 1
			end
		end
		expect(count > 0).toBe(true)
	end)

	t.test("naval mesh map names exist in ModelAssets.naval_v01", function()
		local set = ModelAssets.naval_v01
		local missing = {}
		local function check(name: string?)
			if name and set[name] == nil then
				table.insert(missing, name)
			end
		end
		for _, entry in NavalMeshMap.hull do
			check(entry.mesh)
			check(entry.broken)
		end
		for _, entry in NavalMeshMap.masts do
			check(entry.mesh)
		end
		for name in NavalMeshMap.debris do
			check(name)
		end
		expect(table.concat(missing, ", ")).toBe("")
	end)

	t.test("hull panels sit at different places", function()
		local seen = {}
		for _, entry in NavalMeshMap.hull do
			local key = tostring(entry.at)
			expect(seen[key]).toBeNil()
			seen[key] = true
		end
	end)
end
