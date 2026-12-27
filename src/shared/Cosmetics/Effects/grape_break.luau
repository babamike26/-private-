--!strict
return {
	count = 3,
	prop = function(i: number)
		return if i == 1 then "prop_couch" elseif i == 2 then "prop_grapes" else "prop_pigeon"
	end,
	pose = function(t: number, i: number)
		if i == 1 then
			return CFrame.new(0, 0, 1.5)
		end
		local approach = math.max(0, 1 - t / 2) ^ 2
		local delivery = CFrame.new(1.4 + approach * 6, 3.4 + approach * 3 + 0.1 * math.sin(t * 8), -1)
		return if i == 2 then delivery else delivery * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, math.pi / 2, 0)
	end,
}
