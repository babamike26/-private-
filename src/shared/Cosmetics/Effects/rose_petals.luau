--!strict
return {
	count = 2,
	setup = function(p: Part, i: number)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		p.Size = Vector3.new(0.28, 0.06, 0.45)
		p.Color = if i == 2 then Color3.fromRGB(150, 52, 40) else Color3.fromRGB(140, 22, 22)
	end,
	pose = function(t: number, i: number, n: number)
		local a = i * 2.1 + n
		local h = math.max(0, 1 - t / 0.4)
		return CFrame.new(math.cos(a) * (1 - h + 0.3), 0.06 + h, math.sin(a)) * CFrame.Angles(h * 4, a + h * 3, 0)
	end,
}
