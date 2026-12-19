--!strict
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SET = "shieldwall_v01"

local OFFSET: { [string]: Vector3 } = {
	Scutum_Crimson = Vector3.new(-0.025, 0, 0),
	Scutum_Azure = Vector3.new(-0.025, 0, 0),
	Standard_Crimson = Vector3.new(-0.148, -1.997, 0),
	Standard_Azure = Vector3.new(-0.148, -1.997, 0),
	Gate = Vector3.new(0, 10.5, 0),
	ArcherTower = Vector3.new(0.088, 7.05, 0),
	Archer = Vector3.new(-0.4, 2.388, 0.001),
	Arrow = Vector3.new(0.025, 0, -0.063),
}

local Looks = {}

-- Studio's 3D importer turns every mesh of this set half a turn about Y.
Looks.TURN = CFrame.Angles(0, math.pi, 0)

local assets: { [string]: any }? = nil
local loaded = false
local cache: { [string]: MeshPart | false } = {}

local function assetSet(): { [string]: any }?
	if not loaded then
		loaded = true
		local module = ReplicatedStorage:FindFirstChild("ModelAssets")
		if module and module:IsA("ModuleScript") then
			local ok, all = pcall(require, module)
			if ok and type(all) == "table" then
				assets = (all :: any)[SET]
			end
		end
	end
	return assets
end

function Looks.get(name: string): MeshPart?
	local cached = cache[name]
	if cached == nil then
		cached = false
		local list = assetSet()
		local asset = list and list[name]
		if asset then
			local ok, result = pcall(function()
				return AssetService:CreateMeshPartAsync(asset.mesh, { CollisionFidelity = Enum.CollisionFidelity.Box })
			end)
			if ok and result then
				if asset.texture then
					result.TextureID = asset.texture
				end
				result.Anchored = true
				result.CanCollide = false
				result.CanQuery = false
				result.CanTouch = false
				cached = result
			else
				warn("[ShieldWall] could not load mesh " .. name .. ": " .. tostring(result))
			end
		end
		cache[name] = cached
	end
	return if cached then cached:Clone() else nil
end

function Looks.preload(name: string)
	local look = Looks.get(name)
	if look then
		look:Destroy()
	end
end

function Looks.place(name: string, parent: Instance, pivot: CFrame): MeshPart?
	local look = Looks.get(name)
	if not look then
		return nil
	end
	look.Name = name
	look.CFrame = pivot * CFrame.new(OFFSET[name] or Vector3.zero) * Looks.TURN
	look.Parent = parent
	return look
end

function Looks.cover(name: string, parent: Instance, pivot: CFrame, hide: { BasePart }): MeshPart?
	local look = Looks.place(name, parent, pivot)
	if look then
		for _, p in ipairs(hide) do
			p.Transparency = 1
		end
	end
	return look
end

function Looks.attach(name: string, base: BasePart): MeshPart?
	local look = Looks.place(name, base, base.CFrame)
	if not look then
		return nil
	end
	look.Anchored = false
	look.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = base
	weld.Part1 = look
	weld.Parent = look
	base.Transparency = 1
	return look
end

return Looks
