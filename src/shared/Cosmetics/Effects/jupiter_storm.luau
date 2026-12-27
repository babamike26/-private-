--!strict
return {
	count = 4,
	follow = true,
	setup = function(p: Part, i: number)
		if i == 4 then
			p.Size = Vector3.new(0.12, 1.7, 0.12)
			p.Color = Color3.fromRGB(120, 220, 255)
			p.Material = Enum.Material.Neon
		else
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
			p.Size = Vector3.new(1.65, 1.1, 1.5)
			p.Color = Color3.fromRGB(45, 45, 50)
		end
	end,
	pose = function(t: number, i: number)
		local cloud = CFrame.new(0, 4.5 + 0.18 * math.sin(t * 3), 3)
		if i == 4 then
			return cloud * CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, 0.3), if t % 1.2 < 0.16 then 0 else 1
		end
		return cloud * CFrame.new(i - 2, if i == 2 then 0.4 else 0, 0)
	end,
}
