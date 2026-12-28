--!strict
return {
	count = 1,
	shower = Color3.fromRGB(150, 52, 40),
	prop = function()
		return "prop_lectern"
	end,
	pose = function(t: number)
		return CFrame.new(0, -3 * math.max(0, 1 - t * 2) ^ 2, -2.6)
	end,
}
