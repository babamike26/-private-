--!strict
return {
	count = 5,
	prop = function()
		return "prop_pigeon"
	end,
	pose = function(t: number, i: number)
		local a = i * math.pi * 2 / 5 + t * 2
		local r = 1.3 + math.max(0, 1 - t * 3) * 2
		return CFrame.new(0, 1.6 + 2 * t * t + 0.2 * math.sin(t * 16 + i), 0)
			* CFrame.Angles(0, a, 0)
			* CFrame.new(r, 0, 0)
			* CFrame.Angles(-0.35, 0, 0.22 * math.sin(t * 16 + i))
	end,
}
