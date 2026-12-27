--!strict
return {
	count = 1,
	setup = function(p: Part)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		p.Size = Vector3.new(1.7, 0.06, 2.4)
		p.Color = Color3.fromRGB(90, 120, 52)
		p.Reflectance = 0.25
	end,
	pose = function(_t: number, _i: number, n: number)
		return CFrame.new(0.2 * math.sin(n), 0.04, 0) * CFrame.Angles(0, 0.25 * math.sin(n), 0), 0.32
	end,
}
