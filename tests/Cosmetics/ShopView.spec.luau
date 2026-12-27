--!strict
return function(t)
	local box = t.sandbox()
	local view = box.require("src/client/ShopView.luau")
	local catalog = box.require("src/shared/Cosmetics/Catalog.luau")
	local function check(item, state, label, action)
		local _, text, request = view.describe(item, state)
		t.expect(text).toBe(label)
		t.expect(request).toBe(action)
	end
	t.test("shop action follows server balance, ownership and equipment", function()
		local duck = catalog.get("centurion_duck")
		local state = { loaded = false, coins = 249, owned = {}, equipped = {} }
		check(duck, nil, "Loading…", nil)
		check(duck, state, "Loading…", nil)
		state.loaded = true
		check(duck, state, "Need 1 more coin", nil)
		state.coins = 250
		check(duck, state, "Buy for 250  ◉", "Buy")
		state.owned[duck.id] = true
		state.coins = 0
		check(duck, state, "Wear", "Equip")
		state.equipped.Pet = duck.id
		check(duck, state, "Take off", "Clear")
	end)
	t.test("earned items unlock Wear and future items never offer purchases", function()
		local state = { loaded = true, coins = 10000, owned = {}, equipped = {} }
		for _, item in catalog.items do
			if item.source == "earned" then
				check(item, state, item.earn.text, nil)
				state.owned[item.id] = true
				check(item, state, "Wear", "Equip")
			elseif item.source ~= "coins" then
				check(item, state, "Coming soon", nil)
			end
		end
	end)
end
