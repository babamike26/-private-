--!strict
return {
	count = 2,
	shower = Color3.fromRGB(212, 175, 55),
	prop = function(i: number)
		return if i == 1 then "prop_stand" else "prop_trophy"
	end,
	pose = function(t: number, i: number)
		if i == 1 then
			return CFrame.new()
		end
		return CFrame.new(0, 6 + 0.25 * math.sin(t * 4), 0) * CFrame.Angles(0, t * 2, 0)
	end,
}
