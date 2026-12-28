--!strict
return function(t)
	local box = t.sandbox()
	local Catalog = box.require("src/shared/Cosmetics/Catalog.luau")
	local set = box.require("src/shared/ModelAssets.luau").cosmetics_v01

	t.test("every hat, back item and pet has a mesh with a center", function()
		for _, item in Catalog.items do
			if item.slot == "Hat" or item.slot == "Back" or item.slot == "Pet" then
				t.expect(set[item.id]).toBeTruthy()
				t.expect(set[item.id].center).toBeTruthy()
			end
		end
	end)

	t.test("every item except titles has its own picture", function()
		local seen = {}
		for _, item in Catalog.items do
			if item.slot ~= "Title" then
				t.expect(item.image).toMatch("^rbxassetid://%d+$")
				t.expect(seen[item.image]).toBeNil()
				seen[item.image] = true
			end
		end
	end)

	t.test("every prop of a trail, knock-out effect or win pose has a mesh", function()
		for _, item in Catalog.items do
			if item.slot ~= "Trail" and item.slot ~= "KoEffect" and item.slot ~= "WinPose" then
				continue
			end
			local effect = box.require("src/shared/Cosmetics/Effects/" .. item.id .. ".luau")
			if effect.prop then
				for i = 1, effect.count do
					for n = 1, 3 do
						t.expect(set[effect.prop(i, n)]).toBeTruthy()
					end
				end
			end
		end
	end)
end
