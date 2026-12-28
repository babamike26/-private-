--!strict
return {
	count = 2,
	shower = Color3.fromRGB(212, 175, 55),
	prop = function(i: number)
		return if i == 1 then "prop_stand" else "prop_trophy"
	end,
	pose = function(t: number, i: number, _n: number?, headTop: Vector3?)
		if i == 1 then
			return CFrame.new(4, 0, 0)
		end
		return CFrame.new((headTop or Vector3.new(4, 5.7, 0)) + Vector3.yAxis * 0.3) * CFrame.Angles(0, t * 2, 0)
	end,
}
