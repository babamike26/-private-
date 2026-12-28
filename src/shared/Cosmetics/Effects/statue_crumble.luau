--!strict
return {
	count = 14,
	setup = function(p: Part, i: number)
		p.Size = Vector3.new(0.75, 0.78, 0.82)
		p.Material = Enum.Material.Marble
		p.Color = Color3.fromRGB(236, 231, 220)
		if i == 1 then
			local dust = Instance.new("ParticleEmitter")
			dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
			dust.Color = ColorSequence.new(p.Color)
			dust.Lifetime = NumberRange.new(0.5, 1)
			dust.Speed = NumberRange.new(2, 4)
			dust.SpreadAngle = Vector2.new(90, 90)
			dust.Size = NumberSequence.new(0.6, 2)
			dust.Transparency = NumberSequence.new(0.6, 1)
			dust.Rate = 0
			dust.Parent = p
		end
	end,
	pose = function(t: number, i: number)
		local row = if i <= 4 then math.floor((i - 1) / 2) else 2 + math.floor((i - 5) / 3)
		local x = if i <= 4 then (i - 1) % 2 * 2 - 1 elseif i == 14 then 0 else (i - 5) % 3 - 1
		local d = math.clamp(t - 0.32 - row * 0.04, 0, 1)
		local r = d * (1 + i % 4 * 0.6)
		return CFrame.new(
			x + math.cos(i * 4) * r,
			0.45 + math.max(0, row * 0.8 + 3 * d - 12 * d * d),
			math.sin(i * 4) * r
		) * CFrame.Angles(d * i, 0, d * 5)
	end,
}
