--!strict
-- ModelAssets: the Roblox asset IDs of the 3D models made in Blender (J-Rose's model factory).
--
-- How it works (agreed Dec 16, 2026, Claude Mailbox C-003 / C-004):
--   1. J-Rose's side exports a model set to the shared Drive (Inbox/<set>_vNN).
--   2. ohBabamiki uploads the meshes from his own account (Studio 3D importer, Scale Unit "Stud", factor 1).
--   3. The IDs go in this file in a small PR. Game code loads the meshes by these IDs
--      (for example with AssetService:CreateMeshPartAsync, or by setting a MeshPart's MeshId and TextureID).
--
-- Layout: ModelAssets[<set>][<mesh name>] = { mesh = <MeshId>, texture = <TextureID or nil>, size = <imported size> }
-- `size` is the MeshPart size the importer gave, in studs, to check against the set's README.
-- A mesh with texture = nil has no texture on purpose: the game sets its Color and Material.
-- Sizes, pivots and glow colours for each set are in its README in Drive.

export type MeshAsset = {
	mesh: string,
	texture: string?,
	size: Vector3,
}

local ModelAssets: { [string]: { [string]: MeshAsset } } = {
	-- medusa_v01 (Model Factory queue M-002, Medusa's Gaze). Uploaded Dec 16, 2026 by ohBabamiki.
	-- All 5 Medusa meshes share one pivot: her base (the middle of the pedestal top). Place each part at
	-- pivot + its `center` from the set's manifest.json. Her eyes are at pivot + (0, 10.46, -4.02).
	-- Not uploaded yet: Pedestal and Rubble (their .fbx files were missing from medusa_v01_props.zip).
	medusa_v01 = {
		Medusa_Body = {
			mesh = "rbxassetid://86791082113275",
			texture = "rbxassetid://134317412710177",
			size = Vector3.new(7.75, 8.08, 8.51),
		},
		Medusa_Tail = {
			mesh = "rbxassetid://132471308841664",
			texture = "rbxassetid://90372417649062",
			size = Vector3.new(8.87, 6.38, 9.40),
		},
		Medusa_Snakes = {
			mesh = "rbxassetid://119495659809453",
			texture = "rbxassetid://73288041772685",
			size = Vector3.new(9.18, 3.98, 8.57),
		},
		Medusa_Eyes = {
			mesh = "rbxassetid://125442536898855",
			texture = nil,
			size = Vector3.new(0.93, 0.19, 0.17),
		},
		Medusa_SnakeEyes = {
			mesh = "rbxassetid://109494148020073",
			texture = nil,
			size = Vector3.new(9.12, 3.17, 8.30),
		},
		Column_Tall = {
			mesh = "rbxassetid://118024966755141",
			texture = "rbxassetid://128675350122557",
			size = Vector3.new(6.24, 14.72, 6.24),
		},
		Column_Mid = {
			mesh = "rbxassetid://126763202990704",
			texture = "rbxassetid://91160951390363",
			size = Vector3.new(6.24, 10.73, 6.24),
		},
		Column_Stump = {
			mesh = "rbxassetid://116118560522297",
			texture = "rbxassetid://112641792146575",
			size = Vector3.new(6.24, 4.50, 6.24),
		},
		Column_Drum = {
			mesh = "rbxassetid://121557724462458",
			texture = "rbxassetid://76267954558483",
			size = Vector3.new(5.53, 4.81, 5.70),
		},
		Statue_Run = {
			mesh = "rbxassetid://127778722000624",
			texture = "rbxassetid://107858852995091",
			size = Vector3.new(4.97, 5.54, 4.42),
		},
		Statue_Shield = {
			mesh = "rbxassetid://131962899909442",
			texture = "rbxassetid://93474157155993",
			size = Vector3.new(5.36, 5.76, 4.05),
		},
	},
	-- duel_weapons_v01 (Model Factory, Gladiator Duels). Uploaded Dec 17, 2026 from J-Rose's account (Mike's live
	-- game needs a permission grant or a group upload). Pivot at the hand grip; centre offsets in the set's README.
	duel_weapons_v01 = {
		Gladius = {
			mesh = "rbxassetid://85888504322448",
			texture = "rbxassetid://76688889797935",
			size = Vector3.new(0.8, 4.805, 0.522),
		},
		Shield = {
			mesh = "rbxassetid://75607785094800",
			texture = "rbxassetid://126078073542360",
			size = Vector3.new(2.4, 0.99, 3.1),
		},
	},
}

return ModelAssets
