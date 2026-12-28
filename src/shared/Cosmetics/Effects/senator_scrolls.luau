--!strict
return {
	count = 1,
	prop = function(_i: number, n: number)
		return if n % 3 == 0 then "prop_coin" else "prop_scroll"
	end,
	pose = function(t: number, _i: number, n: number)
		local h = math.max(0, 1 - t)
		return CFrame.new(math.sin(n * 2) * (1 - h), 0.1 + 1.8 * h, 0)
			* CFrame.Angles(0, n, 0)
			* CFrame.Angles(math.pi / 2 + 5 * h, 0, 0)
	end,
}
