--!strict
return function(t)
	local box = t.sandbox()
	local Rules = box.require("src/shared/Cosmetics/Rules.luau")
	local Catalog = box.require("src/shared/Cosmetics/Catalog.luau")

	local function check(mode, hidden)
		t.test("visibility in " .. (if mode == "" then "lobby" else mode), function()
			for _, item in Catalog.items do
				local key = if item.slot == "Back" and item.big then "BigBack" else item.slot
				t.expect(Rules.shows(item, mode)).toBe(not hidden[key])
			end
		end)
	end

	check("", {})
	check("FallingTiles", {})
	check("StatueHide", { Hat = true, Back = true, BigBack = true, Pet = true, Trail = true, Title = true })
	for _, mode in { "MazeRace", "MedusaGaze", "NavalBattle", "ChariotRace", "BallSumo", "OlympusRoll" } do
		check(mode, { Pet = true, Trail = true, BigBack = true })
	end
	for _, mode in { "GladiatorDuels", "ShieldWall" } do
		check(mode, { Pet = true, BigBack = true })
	end
end
