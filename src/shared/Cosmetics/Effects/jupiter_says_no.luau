--!strict
return {
	count = 8,
	setup = function(p: Part, i: number)
		if i == 8 then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			p.Size = Vector3.new(3, 0.08, 3)
			p.Color = Color3.fromRGB(48, 38, 34)
		else
			p.Size = Vector3.new(0.24, 2.35, 0.24)
			p.Material = Enum.Material.Neon
			p.Color = Color3.fromRGB(120, 220, 255)
		end
	end,
	pose = function(t: number, i: number)
		if i == 8 then
			return CFrame.new(0, 0.05, 0)
		end
		return CFrame.new(0.5, 2 * i - 1, 0) * CFrame.Angles(0, 0, if i % 2 == 0 then 0.464 else -0.464),
			math.clamp((t - 0.24) * 3, 0, 1)
	end,
}
