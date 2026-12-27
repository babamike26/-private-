--!strict
return {
	count = 1,
	prop = function()
		return "prop_coin"
	end,
	pose = function(t: number, _i: number, n: number)
		local fall = math.min(t * 2, 1)
		return CFrame.new(math.sin(n * 5) * fall, 2 * (1 - fall) ^ 2 + 0.3 * math.abs(math.sin(fall * math.pi * 2)), 0)
			* CFrame.Angles(0, n, fall * math.pi * 2)
	end,
}
