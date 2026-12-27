--!strict
return {
	count = 1,
	prop = function()
		return "prop_lyre"
	end,
	pose = function(t: number)
		local beat = math.sin(t * 10)
		return CFrame.new(0.6, 2.6 + 0.12 * beat, -1.4) * CFrame.Angles(0, -0.25, beat * 0.24)
	end,
}
