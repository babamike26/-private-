--!strict
return {
	count = 4,
	follow = true,
	prop = function()
		return "prop_duckling"
	end,
	pose = function(t: number, i: number)
		local waddle = math.sin(t * 10 - i * 2)
		return CFrame.new(0, 0.15 * math.abs(waddle), i * 1.45) * CFrame.Angles(0, 0, waddle * 0.16)
	end,
}
