--!strict
return {
	count = 4,
	follow = true,
	scale = 0.55,
	distance = function(i: number)
		return 2 + (i - 1) * 1.6
	end,
	prop = function()
		return "prop_duckling"
	end,
	pose = function(t: number, i: number)
		local waddle = math.sin(t * 10 - i * 2)
		return CFrame.new(0, 0.15 * math.abs(waddle), 0) * CFrame.Angles(0, 0, waddle * 0.16)
	end,
}
