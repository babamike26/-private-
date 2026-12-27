--!strict
return {
	count = 1,
	prop = function()
		return "prop_horse"
	end,
	pose = function(t: number)
		local lap = t * 2 * math.pi / 5
		local hop = math.abs(math.sin(lap * 5))
		return CFrame.Angles(0, lap, 0) * CFrame.new(3, 0.2 + hop * 0.8, 0) * CFrame.Angles(hop * 0.3, 0, 0)
	end,
}
