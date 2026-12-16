--!strict
-- NavalAssets (ModuleScript inside NavalBattle)
-- Dresses the code-built ships with the Blender meshes, if ohBabamiki has imported them into
-- ServerStorage.Assets.Naval (see the Developer guide, Claude note of Dec 16). Without that folder nothing changes:
-- the ships keep their plain parts.
--
-- How it works: the code still builds every part (collisions, attributes, welds and the breaking rules stay the
-- same). A matching MeshPart "skin" is welded on top of a part and the part itself is made invisible. When the part
-- breaks, the skin goes with it, or the part is swapped for floating debris meshes (spawnDebris).
--
-- Textures: the FBX import does not carry textures. Set an attribute on ServerStorage.Assets.Naval for each texture,
-- with the asset id as its value, for example Hull_Royal = "rbxassetid://123", DebrisPlankL = "rbxassetid://456".
-- A mesh with no attribute keeps whatever TextureID it was imported with.
--
-- Fleet looks: each team uses one look. Override for tests with the ServerStorage attribute NavalLook.

local ServerStorage = game:GetService("ServerStorage")

local Flotsam = require(script.Parent.Flotsam)
local NavalMeshMap = require(script.Parent.NavalMeshMap)

local NavalAssets = {}

-- Royal galleon is the main look (J-Rose, Dec 16), so the first team gets it.
local LOOK_BY_TEAM: { [string]: string } = {
	Corcyra = "Royal",
	Corinth = "Roman",
	Athens = "Greek",
	Sparta = "Pirate",
}

local MATCH_DIST = 0.75 -- a part matches a hull panel if its centre is this close (hull space)

-- debris pieces spawned for each kind of broken section
local DEBRIS_FOR: { [string]: { string } } = {
	Hull = { "DebrisPlankM", "DebrisPlankS" },
	Rail = { "DebrisRail" },
	Deck = { "DebrisDeckChunk" },
}

function NavalAssets.folder(): Folder?
	local assets = ServerStorage:FindFirstChild("Assets")
	local naval = assets and assets:FindFirstChild("Naval")
	return if naval and naval:IsA("Folder") then naval else nil
end

function NavalAssets.lookFor(teamName: string): string
	local forced = ServerStorage:GetAttribute("NavalLook")
	if type(forced) == "string" and forced ~= "" then
		return forced
	end
	return LOOK_BY_TEAM[teamName] or "Royal"
end

local function texture(folder: Folder, name: string): string?
	local id = folder:GetAttribute(name)
	return if type(id) == "string" and id ~= "" then id else nil
end

local function cloneMesh(folder: Folder, name: string): MeshPart?
	local template = folder:FindFirstChild(name)
	if template and template:IsA("MeshPart") then
		local m = template:Clone()
		local tex = texture(folder, name)
		if tex then
			m.TextureID = tex
		end
		return m
	end
	return nil
end

-- welds `skin` onto `part` at world CFrame `cf` and hides the part
local function skinPart(part: BasePart, skin: MeshPart, cf: CFrame)
	skin.Anchored = false
	skin.CanCollide = false
	skin.CanQuery = false
	skin.CanTouch = false
	skin.Massless = true
	skin.CFrame = cf
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = skin
	weld.Parent = skin
	skin.Parent = part
	part.Transparency = 1
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("Decal") or child:IsA("Texture") then
			child.Transparency = 1
		end
	end
end

-- Puts the hull panel meshes on a freshly built ship. Returns how many parts were dressed.
function NavalAssets.dressShip(model: Model, root: BasePart, teamName: string): number
	local folder = NavalAssets.folder()
	if not folder then
		return 0
	end
	local look = NavalAssets.lookFor(teamName)
	model:SetAttribute("NavalLook", look)
	local hullTex = texture(folder, "Hull_" .. look)
	local rootCf = root.CFrame
	local dressed = 0
	for _, part in ipairs(model:GetDescendants()) do
		if not part:IsA("BasePart") then
			continue
		end
		local kind = part:GetAttribute("NavalBreak")
		if kind ~= "Hull" and kind ~= "Rail" and kind ~= "Deck" then
			continue
		end
		local p = rootCf:PointToObjectSpace(part.Position)
		for _, entry in ipairs(NavalMeshMap.hull) do
			if (entry.at - p).Magnitude < MATCH_DIST then
				local skin = cloneMesh(folder, entry.mesh)
				if skin then
					if hullTex then
						skin.TextureID = hullTex
					end
					skinPart(part, skin, rootCf * CFrame.new(entry.at + entry.offset))
					dressed += 1
				end
				break
			end
		end
	end
	return dressed
end

-- Puts the mast meshes (post, yards, crow's nest, shrouds) on the masts and hides those parts. The sails, sail
-- bands and pennant stay as parts (they carry the team colour). Returns how many masts were dressed.
function NavalAssets.dressMasts(masts: { { post: BasePart, parts: { BasePart } } }, root: BasePart): number
	local folder = NavalAssets.folder()
	if not folder then
		return 0
	end
	local rootCf = root.CFrame
	local dressed = 0
	for _, mast in ipairs(masts) do
		local p = rootCf:PointToObjectSpace(mast.post.Position)
		for _, entry in ipairs(NavalMeshMap.masts) do
			if (entry.at - p).Magnitude < MATCH_DIST then
				local skin = cloneMesh(folder, entry.mesh)
				if skin then
					skinPart(mast.post, skin, rootCf * CFrame.new(entry.at + entry.offset))
					for _, part in ipairs(mast.parts) do
						if part.Name ~= "Sail" and part.Name ~= "SailBand" and part.Name ~= "Pennant" then
							part.Transparency = 1
						end
					end
					dressed += 1
				end
				break
			end
		end
	end
	return dressed
end

-- Replaces a broken section with floating debris meshes. Returns false (and spawns nothing) without the meshes,
-- so the caller can float the part itself instead.
function NavalAssets.spawnDebris(
	part: BasePart,
	parent: Instance,
	owner: number,
	center: Vector3,
	waterY: number,
	impulse: Vector3
): boolean
	local folder = NavalAssets.folder()
	local kind = part:GetAttribute("NavalBreak") or part:GetAttribute("NavalWasBreak")
	local names = if type(kind) == "string" then DEBRIS_FOR[kind] else nil
	if not folder or not names then
		return false
	end
	local rng = Random.new()
	local spawned = false
	for _, name in ipairs(names) do
		local piece = cloneMesh(folder, name)
		if piece then
			piece.Anchored = false
			piece.CFrame = part.CFrame
				* CFrame.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.5, 0.5), rng:NextNumber(-1, 1))
				* CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
			piece.Parent = parent
			piece.AssemblyLinearVelocity = impulse
				+ Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(4, 14), rng:NextNumber(-6, 6))
			piece.AssemblyAngularVelocity =
				Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-7, 7), rng:NextNumber(-7, 7))
			Flotsam.add(piece, owner, center, waterY)
			spawned = true
		end
	end
	return spawned
end

return NavalAssets
