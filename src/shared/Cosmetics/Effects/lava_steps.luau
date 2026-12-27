--!strict
return {
	count = 1,
	setup = function(p: Part)
		p.Size = Vector3.new(0.64, 0.07, 1.1)
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(255, 100, 20)
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40))
		sparks.Lifetime = NumberRange.new(0.2, 0.4)
		sparks.Speed = NumberRange.new(1, 3)
		sparks.Size = NumberSequence.new(0.14, 0)
		sparks.Rate = 0
		sparks.Parent = p
	end,
	pose = function(t: number, _i: number, n: number)
		local side = if n % 2 == 0 then 1 else -1
		return CFrame.new(0.46 * side, 0.05, 0) * CFrame.Angles(0, -side * 0.16, 0), math.min(0.8, t * 0.55)
	end,
}
