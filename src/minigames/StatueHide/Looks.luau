--!strict
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Looks = {}
local SET = "romangods_v02"
local gods = { "Jupiter", "Neptune", "Mars", "Minerva", "Mercury", "Pluto" }
local marble = Color3.fromRGB(242, 236, 219)
local gold = Color3.fromRGB(255, 189, 50)
local templates: { Model } = {}

local function part(parent: Instance, cf: CFrame, size: Vector3, color: Color3)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Material = if color == gold then Enum.Material.Metal else Enum.Material.Marble
	p.Color = color
	p.Parent = parent
	return p
end

local OFFSET: { [string]: Vector3 } = {
	Jupiter = Vector3.new(0.3107, 0, -0.1474),
	Neptune = Vector3.new(-0.1814, 0, -0.1456),
	Mars = Vector3.new(-0.0694, 0, -0.0721),
	Minerva = Vector3.new(-0.0495, 0, 0.0059),
	Mercury = Vector3.new(-0.281, 0, -0.0636),
	Pluto = Vector3.new(0.1628, 0, -0.6116),
}
local pedestal: MeshPart? = nil

local function loadMesh(set: any, name: string): MeshPart?
	local asset = set and set[name]
	if not asset then
		return nil
	end
	local ok, result = pcall(function()
		local mesh = AssetService:CreateMeshPartAsync(asset.mesh, { CollisionFidelity = Enum.CollisionFidelity.Box })
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanTouch = false
		if asset.texture then
			mesh.TextureID = asset.texture
		else
			mesh.Material = Enum.Material.Marble
			mesh.Color = marble
		end
		return mesh
	end)
	if ok then
		return result
	end
	warn("[StatueHide] Using parts for " .. name .. ": " .. tostring(result))
	return nil
end

function Looks.prepare()
	if #templates > 0 then
		return
	end
	local assets: any = require(ReplicatedStorage:WaitForChild("ModelAssets"))
	local set = assets[SET]
	pedestal = loadMesh(set, "Pedestal")
	for i, name in gods do
		local model = Instance.new("Model")
		model.Name = name
		model.WorldPivot = CFrame.identity
		local mesh = loadMesh(set, name)
		if mesh then
			mesh.CFrame = CFrame.new(Vector3.yAxis * (mesh.Size.Y / 2) + OFFSET[name]) * CFrame.Angles(0, math.pi, 0)
			mesh.Parent = model
			templates[i] = model
			continue
		end
		part(model, CFrame.new(0, 2, 0), Vector3.new(3, 4, 2), marble)
		part(model, CFrame.new(0, 4, 0), Vector3.new(3.2, 0.5, 2.2), gold)
		part(model, CFrame.new(0, 5.5, 0), Vector3.new(3, 2.6, 2), marble)
		part(model, CFrame.new(0, 7.8, 0), Vector3.new(2, 2, 2), marble).Shape = Enum.PartType.Ball
		part(model, CFrame.new(0, 8.7, 0), Vector3.new(2.1, 0.6, 2.1), gold)
		for _, side in { -1, 1 } do
			part(model, CFrame.new(side * 1.9, 5.3, 0), Vector3.new(0.8, 3, 1), marble)
		end
		part(model, CFrame.new(1.9, 3.8, -1), Vector3.new(0.25, 7.6, 0.25), gold)
		local tips = ({ 1, 3, 1, 2, 2, 1 })[i]
		for k = 1, tips do
			local tip =
				part(model, CFrame.new(1.9 + (k - (tips + 1) / 2) * 0.45, 7.9, -1), Vector3.new(0.35, 1.2, 0.35), gold)
			if i == 1 then
				tip.CFrame *= CFrame.Angles(0, 0, 0.6)
			elseif i == 6 then
				tip.Shape = Enum.PartType.Ball
				tip.Size = Vector3.one
			elseif i == 5 then
				tip.CFrame *= CFrame.Angles(0, 0, k - 1.5)
			end
		end
		templates[i] = model
	end
end

function Looks.pad(parent: Instance, pos: Vector3)
	local pad = part(parent, CFrame.new(pos - Vector3.yAxis * 1), Vector3.new(6.5, 2, 6.5), marble)
	pad.CanCollide = true
	if pedestal then
		local mesh = pedestal:Clone()
		mesh.CFrame = CFrame.new(pos - Vector3.yAxis * (mesh.Size.Y / 2)) * CFrame.Angles(0, math.pi, 0)
		mesh.Parent = pad
		pad.Transparency = 1
	end
	return pad
end

function Looks.publish(parent: Instance)
	for i, model in templates do
		local clone = model:Clone()
		clone.Name = tostring(i)
		clone.Parent = parent
	end
end
return Looks
