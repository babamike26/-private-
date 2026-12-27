--!strict
return function(t)
	local expect = t.expect
	local box = t.sandbox()
	local Catalog = box.require("src/shared/Cosmetics/Catalog.luau")
	local fs = require("@lune/fs")

	local PRICE = { Common = 40, Uncommon = 100, Rare = 250, Epic = 600 }
	local KINDS = { wins = true, modeWins = true, streak = true, modes = true }
	local SOURCES = { coins = true, earned = true, member = true, robux = true }

	t.test("ids are unique, stable strings and get finds them", function()
		local seen = {}
		for _, item in Catalog.items do
			expect(item.id).toMatch("^[a-z][a-z_]+$")
			expect(seen[item.id]).toBeNil()
			seen[item.id] = true
			expect(Catalog.get(item.id)).toBe(item)
		end
		expect(#Catalog.items).toBe(57)
		expect(Catalog.get("no_such_item")).toBeNil()
	end)

	t.test("each item has a known slot and source, a name and an image string", function()
		local slots = {}
		for _, slot in Catalog.slots do
			slots[slot] = true
		end
		for _, item in Catalog.items do
			expect(slots[item.slot]).toBe(true)
			expect(SOURCES[item.source]).toBe(true)
			expect(#item.name > 0).toBe(true)
			expect(item.image).toBeType("string")
		end
	end)

	t.test("only coin items have a price, and it follows the rarity", function()
		for _, item in Catalog.items do
			if item.source == "coins" then
				expect(item.price).toBe(PRICE[item.rarity])
				expect(item.price).toBeType("number")
			else
				expect(item.price).toBeNil()
			end
		end
	end)

	t.test("only earned items have a goal, and it can be counted", function()
		for _, item in Catalog.items do
			local earn = item.earn
			if item.source ~= "earned" then
				expect(earn).toBeNil()
				continue
			end
			expect(item.rarity).toBe("Legendary")
			expect(KINDS[earn.kind]).toBe(true)
			expect(earn.count > 0 and earn.count % 1 == 0).toBe(true)
			expect(#earn.text > 0).toBe(true)
			if earn.kind == "modeWins" then
				local path = `src/minigames/{earn.mode}`
				expect(fs.isDir(path) or fs.isFile(path .. ".luau")).toBe(true)
			else
				expect(earn.mode).toBeNil()
			end
		end
	end)
end
