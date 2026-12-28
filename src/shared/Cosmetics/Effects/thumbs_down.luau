--!strict
return {
	count = 1,
	prop = function()
		return "prop_thumb"
	end,
	pose = function(t: number)
		local verdict = math.min(1, t * 2)
		return CFrame.new(0, 3.7 + 1.6 * (1 - verdict) + 0.2 * math.sin(t * 6), 0)
			* CFrame.Angles(0, 0, math.pi * (1 - verdict))
			* CFrame.new(0, -3.1, 0)
	end,
}
