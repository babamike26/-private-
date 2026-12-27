--!strict
return {
	count = 1,
	prop = function()
		return "prop_thumb"
	end,
	pose = function(t: number)
		local verdict = math.min(1, t * 2)
		return CFrame.new(0, 5 - 1.6 * verdict + 0.2 * math.sin(t * 6), 0) * CFrame.Angles(0, 0, math.pi * verdict)
	end,
}
