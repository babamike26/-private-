--!strict
return {
	count = 1,
	prop = function()
		return "prop_pot"
	end,
	pose = function(t: number)
		return CFrame.new(0, math.max(0, 1 - 4 * t), 0)
			* CFrame.Angles(0, math.sin(t * 6), 0.25 * math.sin(14 * t) * math.exp(-t))
	end,
}
