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
	center: Vector3?,
	mesh: string,
	texture: string?,
	size: Vector3,
}

local ModelAssets: { [string]: { [string]: MeshAsset } } = {
	-- cosmetics_v01 (coin shop items, #137). Uploaded Dec 27, 2026 by J-Rose. `center` runs from the anchor to the mesh middle.
	cosmetics_v01 = {
		amphora_jet = {
			mesh = "rbxassetid://86871743613254",
			texture = "rbxassetid://134633589207511",
			size = Vector3.new(2.22, 3.876, 2.18),
			center = Vector3.new(0, -0.311, -0.01),
		},
		big_cheese = {
			mesh = "rbxassetid://106274995750998",
			texture = "rbxassetid://81910576464357",
			size = Vector3.new(2.001, 1.45, 1.955),
			center = Vector3.new(0.001, 0.685, 0.021),
		},
		breadius = {
			mesh = "rbxassetid://97016437360371",
			texture = "rbxassetid://80696172527463",
			size = Vector3.new(2.969, 2.997, 1.906),
			center = Vector3.new(0, 0.178, -0.167),
		},
		bucket_kraken = {
			mesh = "rbxassetid://130798518958057",
			texture = "rbxassetid://140445256895022",
			size = Vector3.new(3.077, 2.7, 3.014),
			center = Vector3.new(0, 1.35, -0.032),
		},
		centurion_duck = {
			mesh = "rbxassetid://89165762712093",
			texture = "rbxassetid://106728986542444",
			size = Vector3.new(2.674, 3.041, 2.534),
			center = Vector3.new(0.147, 1.521, -0.077),
		},
		cerberus_pup = {
			mesh = "rbxassetid://98048151746120",
			texture = "rbxassetid://131456862087591",
			size = Vector3.new(2.933, 3.11, 3.702),
			center = Vector3.new(-0.012, 1.535, 0.181),
		},
		duck_aqueduct = {
			mesh = "rbxassetid://128089410898450",
			texture = "rbxassetid://77285308992995",
			size = Vector3.new(5.218, 3.7, 1.996),
			center = Vector3.new(0.407, 0.83, -0.102),
		},
		grumpy_caesar = {
			mesh = "rbxassetid://138182807008271",
			texture = "rbxassetid://113751816819954",
			size = Vector3.new(2, 3.163, 1.602),
			center = Vector3.new(0, 1.587, -0.12),
		},
		i_tried = {
			mesh = "rbxassetid://137124419585922",
			texture = "rbxassetid://77258296899750",
			size = Vector3.new(2.541, 6.43, 1.454),
			center = Vector3.new(0, 1.915, 0.292),
		},
		icarus = {
			mesh = "rbxassetid://136303065973424",
			texture = "rbxassetid://88166047280051",
			size = Vector3.new(9.574, 3.078, 1.599),
			center = Vector3.new(0.009, 0.49, -0.28),
		},
		kraken_hug = {
			mesh = "rbxassetid://133404899436331",
			texture = "rbxassetid://128377853658037",
			size = Vector3.new(6.285, 5.271, 1.72),
			center = Vector3.new(0, 0.64, 0.129),
		},
		lion_cub = {
			mesh = "rbxassetid://105158290199396",
			texture = "rbxassetid://105400528282618",
			size = Vector3.new(3.394, 3.562, 2.911),
			center = Vector3.new(-0.397, 0.881, 0.094),
		},
		mimic_amphora = {
			mesh = "rbxassetid://137339539788381",
			texture = "rbxassetid://133892248694083",
			size = Vector3.new(2.277, 2.92, 2.362),
			center = Vector3.new(0, 1.46, -0.236),
		},
		mini_taur = {
			mesh = "rbxassetid://127329628269005",
			texture = "rbxassetid://122631393796542",
			size = Vector3.new(2.455, 3.406, 1.605),
			center = Vector3.new(-0.197, 1.713, -0.219),
		},
		pasta_crash = {
			mesh = "rbxassetid://100711931424256",
			texture = "rbxassetid://115165253250844",
			size = Vector3.new(2.278, 3.499, 2.119),
			center = Vector3.new(-0.138, 0.422, -0.008),
		},
		pigeon_nest = {
			mesh = "rbxassetid://108388695994748",
			texture = "rbxassetid://83770127786932",
			size = Vector3.new(2.034, 1.581, 2.045),
			center = Vector3.new(-0.01, 0.612, 0.153),
		},
		pizza_shield = {
			mesh = "rbxassetid://126174721567660",
			texture = "rbxassetid://135554139193562",
			size = Vector3.new(2.932, 2.966, 1.713),
			center = Vector3.new(0, 0.032, -0.217),
		},
		pocket_vesuvius = {
			mesh = "rbxassetid://94769801932802",
			texture = "rbxassetid://105222028344463",
			size = Vector3.new(2.48, 3.04, 2.504),
			center = Vector3.new(0.009, 1.4, -0.018),
		},
		pot_head = {
			mesh = "rbxassetid://90477893112077",
			texture = "rbxassetid://117510406928893",
			size = Vector3.new(1.992, 2.2, 1.869),
			center = Vector3.new(0, -0.15, -0.007),
		},
		prop_coin = {
			mesh = "rbxassetid://77195831780900",
			texture = "rbxassetid://77605370673080",
			size = Vector3.new(0.552, 0.121, 0.552),
			center = Vector3.new(0, 0.02, 0),
		},
		prop_couch = {
			mesh = "rbxassetid://71423674017970",
			texture = "rbxassetid://72854915431882",
			size = Vector3.new(6.09, 2.629, 2.1),
			center = Vector3.new(-0.195, 1.314, 0.1),
		},
		prop_duckling = {
			mesh = "rbxassetid://115324393400584",
			texture = "rbxassetid://73549082346566",
			size = Vector3.new(1.664, 3.041, 2.524),
			center = Vector3.new(0, 1.519, -0.072),
		},
		prop_grapes = {
			mesh = "rbxassetid://112941006037784",
			texture = "rbxassetid://102832827364812",
			size = Vector3.new(0.865, 1.552, 0.866),
			center = Vector3.new(-0.015, -0.276, -0.017),
		},
		prop_horse = {
			mesh = "rbxassetid://105750705763317",
			texture = "rbxassetid://140240545105996",
			size = Vector3.new(1.044, 4.517, 5.253),
			center = Vector3.new(-0.113, 2.388, -0.607),
		},
		prop_lectern = {
			mesh = "rbxassetid://82092490302310",
			texture = "rbxassetid://119777872285494",
			size = Vector3.new(3.6, 2.315, 3.1),
			center = Vector3.new(0, 1.152, -0.25),
		},
		prop_lyre = {
			mesh = "rbxassetid://94370438908680",
			texture = "rbxassetid://89582221726067",
			size = Vector3.new(2, 2.36, 0.558),
			center = Vector3.new(0, 0.15, 0),
		},
		prop_pigeon = {
			mesh = "rbxassetid://135882131760685",
			texture = "rbxassetid://117984670406383",
			size = Vector3.new(2.311, 1.317, 1.923),
			center = Vector3.new(0, 0.618, 0.089),
		},
		prop_pot = {
			mesh = "rbxassetid://128937486833483",
			texture = "rbxassetid://139346474723858",
			size = Vector3.new(1.855, 3.623, 1.98),
			center = Vector3.new(0, 2.099, -0.062),
		},
		prop_scroll = {
			mesh = "rbxassetid://122448350313831",
			texture = "rbxassetid://107339072113744",
			size = Vector3.new(0.98, 1.333, 0.2),
			center = Vector3.new(0, 0, 0),
		},
		prop_stand = {
			mesh = "rbxassetid://94345374677155",
			texture = "rbxassetid://133173057351596",
			size = Vector3.new(3.4, 1.5, 3.4),
			center = Vector3.new(0, 0.75, 0),
		},
		prop_thumb = {
			mesh = "rbxassetid://94443842559078",
			texture = "rbxassetid://76508299678300",
			size = Vector3.new(4.656, 6.19, 2.51),
			center = Vector3.new(-0.772, 3.095, 0.045),
		},
		prop_trophy = {
			mesh = "rbxassetid://128460155940212",
			texture = "rbxassetid://85660490264426",
			size = Vector3.new(1.526, 1.3, 1.1),
			center = Vector3.new(0, 0.65, 0),
		},
		scrub_centurion = {
			mesh = "rbxassetid://85392150130583",
			texture = "rbxassetid://85813724327884",
			size = Vector3.new(1.921, 2.292, 3.093),
			center = Vector3.new(0, 0.006, 0.596),
		},
		senator_goat = {
			mesh = "rbxassetid://97470330202206",
			texture = "rbxassetid://122690830546802",
			size = Vector3.new(1.611, 2.968, 2.922),
			center = Vector3.new(0, 1.484, -0.054),
		},
		senator_laurel = {
			mesh = "rbxassetid://138714446927795",
			texture = "rbxassetid://120463204126272",
			size = Vector3.new(1.71, 0.681, 1.594),
			center = Vector3.new(0, -0.173, -0.016),
		},
		senator_toga = {
			mesh = "rbxassetid://77714760879016",
			texture = "rbxassetid://106912409129878",
			size = Vector3.new(3.186, 3.642, 1.833),
			center = Vector3.new(0.007, -0.771, -0.3),
		},
		shark_bite = {
			mesh = "rbxassetid://131407323875744",
			texture = "rbxassetid://79446816855050",
			size = Vector3.new(3.1, 2.984, 4.07),
			center = Vector3.new(0, 0.019, 0.635),
		},
		sock_medusa = {
			mesh = "rbxassetid://84925011447741",
			texture = "rbxassetid://97162752178338",
			size = Vector3.new(3.75, 2.022, 3.088),
			center = Vector3.new(0, 0.591, -0.154),
		},
		sundial = {
			mesh = "rbxassetid://136628928446134",
			texture = "rbxassetid://122330423014124",
			size = Vector3.new(2.5, 1.47, 2.5),
			center = Vector3.new(0, 0.685, 0),
		},
		tiny_colosseum = {
			mesh = "rbxassetid://130418213228413",
			texture = "rbxassetid://92061525837593",
			size = Vector3.new(2.438, 1.84, 2.66),
			center = Vector3.new(-0.005, 0.8, 0),
		},
		trojan_pony = {
			mesh = "rbxassetid://97410424337480",
			texture = "rbxassetid://114654296157745",
			size = Vector3.new(1.76, 3.44, 4.119),
			center = Vector3.new(0, 1.72, -0.316),
		},
		war_snail = {
			mesh = "rbxassetid://74928034901697",
			texture = "rbxassetid://86169296399206",
			size = Vector3.new(2.04, 3.216, 3.153),
			center = Vector3.new(0, 1.578, -0.067),
		},
	},
	-- medusa_v01 (Model Factory queue M-002, Medusa's Gaze). Uploaded Dec 16, 2026 by ohBabamiki.
	-- All 5 Medusa meshes share one pivot: her base (the middle of the pedestal top). Place each part at
	-- pivot + its `center` from the set's manifest.json. Her eyes are at pivot + (0, 10.46, -4.02).
	-- Pedestal and Rubble were uploaded later the same day (from medusa_v01_props_fix.zip).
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
		Pedestal = {
			mesh = "rbxassetid://70724336370078",
			texture = "rbxassetid://113959544285059",
			size = Vector3.new(18.00, 5.00, 18.00),
		},
		Rubble = {
			mesh = "rbxassetid://139711190486326",
			texture = "rbxassetid://77655319578082",
			size = Vector3.new(5.10, 2.72, 3.92),
		},
	},
	-- naval_v01 (Model Factory queue M-001, Naval Battle). Uploaded again Dec 16, 2026 from J-Rose's account
	-- (Studio 3D importer, Scale Unit Stud, factor 1): 76 files, 334 meshes. The first upload (ohBabamiki's account)
	-- could not be loaded in J-Rose's tests (asset permission), so these IDs replace it.
	-- Placement (centres, origins, part offsets) is in each folder's manifest json in Drive. The alternate fleet
	-- looks (Hull_/Sail_ Greek, Pirate, Royal and the fittings_* textures) are images, not uploaded yet.
	naval_v01 = {
		-- Cannon (naval_models_v01/cannon)
		CannonBarrel = {
			mesh = "rbxassetid://108608485733902",
			texture = "rbxassetid://103260458309643",
			size = Vector3.new(2.60, 1.79, 7.11),
		},
		CannonBase = {
			mesh = "rbxassetid://102665553831022",
			texture = "rbxassetid://113625217288227",
			size = Vector3.new(7.19, 1.80, 4.58),
		},
		CannonCarriage = {
			mesh = "rbxassetid://95501644535116",
			texture = "rbxassetid://126325570438732",
			size = Vector3.new(3.53, 2.65, 5.17),
		},
		CannonCharge = {
			mesh = "rbxassetid://78067146490681",
			texture = "rbxassetid://77274484361456",
			size = Vector3.new(0.72, 0.72, 1.01),
		},
		CannonRamrod = {
			mesh = "rbxassetid://136578401564537",
			texture = "rbxassetid://128610522716191",
			size = Vector3.new(0.83, 0.83, 5.20),
		},
		Cannonball = {
			mesh = "rbxassetid://75602696567783",
			texture = "rbxassetid://107086021269183",
			size = Vector3.new(1.00, 1.00, 1.00),
		},
		-- Crew (crew)
		CrewCoat = {
			mesh = "rbxassetid://119190810545073",
			texture = "rbxassetid://98626901152142",
			size = Vector3.new(3.05, 2.09, 1.00),
		},
		CrewGear = {
			mesh = "rbxassetid://109713877908775",
			texture = "rbxassetid://89306435101182",
			size = Vector3.new(3.02, 3.24, 1.36),
		},
		CrewHead = {
			mesh = "rbxassetid://130949913912522",
			texture = "rbxassetid://122320711396316",
			size = Vector3.new(1.32, 1.22, 1.35),
		},
		CrewLegs = {
			mesh = "rbxassetid://140234829098088",
			texture = "rbxassetid://75842282283380",
			size = Vector3.new(1.80, 1.99, 1.13),
		},
		HatGreek = {
			mesh = "rbxassetid://124132269192470",
			texture = "rbxassetid://128971091216889",
			size = Vector3.new(1.62, 1.86, 1.48),
		},
		HatPirate = {
			mesh = "rbxassetid://90787241817752",
			texture = "rbxassetid://127168072873968",
			size = Vector3.new(1.38, 1.28, 1.48),
		},
		HatRoman = {
			mesh = "rbxassetid://78532550803872",
			texture = "rbxassetid://81681409567751",
			size = Vector3.new(1.42, 1.60, 1.48),
		},
		HatRoyal = {
			mesh = "rbxassetid://105221401714223",
			texture = "rbxassetid://135907921970219",
			size = Vector3.new(1.79, 0.52, 1.79),
		},
		-- Kraken (kraken). KrakenEye.fbx holds 4 meshes: KrakenEye, KrakenPupil, KrakenGlint, KrakenLid
		KrakenBeak = {
			mesh = "rbxassetid://104819529773640",
			texture = "rbxassetid://88842681905206",
			size = Vector3.new(11.26, 9.35, 9.26),
		},
		KrakenBody = {
			mesh = "rbxassetid://105401298477012",
			texture = "rbxassetid://75878466570245",
			size = Vector3.new(30.21, 71.03, 54.19),
		},
		KrakenEye = {
			mesh = "rbxassetid://115605663523281",
			texture = nil,
			size = Vector3.new(5.00, 5.00, 5.00),
		},
		KrakenPupil = {
			mesh = "rbxassetid://123516971847063",
			texture = nil,
			size = Vector3.new(0.64, 3.50, 1.20),
		},
		KrakenGlint = {
			mesh = "rbxassetid://120771016499094",
			texture = nil,
			size = Vector3.new(0.24, 0.18, 0.21),
		},
		KrakenLid = {
			mesh = "rbxassetid://77891708668510",
			texture = nil,
			size = Vector3.new(4.95, 2.93, 4.37),
		},
		KrakenTentacle13 = {
			mesh = "rbxassetid://139872248817342",
			texture = "rbxassetid://93290760362243",
			size = Vector3.new(47.08, 5.53, 6.32),
		},
		KrakenTentacle16 = {
			mesh = "rbxassetid://76747618293832",
			texture = "rbxassetid://127903247251101",
			size = Vector3.new(80.44, 4.19, 4.78),
		},
		-- Masts and sails (ship). Sail bands and Pennant take the team colour (no texture).
		MastMain = {
			mesh = "rbxassetid://71150171851179",
			texture = "rbxassetid://89830330290626",
			size = Vector3.new(21.60, 49.15, 27.15),
		},
		MastFore = {
			mesh = "rbxassetid://92901117991574",
			texture = "rbxassetid://78326167982949",
			size = Vector3.new(18.60, 43.15, 24.12),
		},
		MastStump = {
			mesh = "rbxassetid://118793539642419",
			texture = "rbxassetid://80979708424967",
			size = Vector3.new(2.74, 5.97, 3.17),
		},
		MastBrokenTop = {
			mesh = "rbxassetid://89702818671637",
			texture = "rbxassetid://109383802168775",
			size = Vector3.new(1.87, 11.88, 1.72),
		},
		SailMainLower = {
			mesh = "rbxassetid://125769179766914",
			texture = "rbxassetid://137127451794689",
			size = Vector3.new(19.00, 12.50, 1.72),
		},
		SailMainUpper = {
			mesh = "rbxassetid://130390362167750",
			texture = "rbxassetid://137127451794689",
			size = Vector3.new(13.50, 8.60, 1.22),
		},
		SailForeLower = {
			mesh = "rbxassetid://138783240632008",
			texture = "rbxassetid://137127451794689",
			size = Vector3.new(16.00, 12.50, 1.72),
		},
		SailForeUpper = {
			mesh = "rbxassetid://121260481825811",
			texture = "rbxassetid://137127451794689",
			size = Vector3.new(10.50, 8.60, 1.22),
		},
		SailBandMainLower1 = {
			mesh = "rbxassetid://133053999715722",
			texture = nil,
			size = Vector3.new(19.00, 2.00, 1.72),
		},
		SailBandMainLower2 = {
			mesh = "rbxassetid://84048507733578",
			texture = nil,
			size = Vector3.new(19.00, 1.00, 1.72),
		},
		SailBandMainUpper1 = {
			mesh = "rbxassetid://91279186125071",
			texture = nil,
			size = Vector3.new(13.50, 1.40, 1.22),
		},
		SailBandForeLower1 = {
			mesh = "rbxassetid://137694595630648",
			texture = nil,
			size = Vector3.new(16.00, 2.00, 1.72),
		},
		SailBandForeLower2 = {
			mesh = "rbxassetid://92917642686484",
			texture = nil,
			size = Vector3.new(16.00, 1.00, 1.72),
		},
		SailBandForeUpper1 = {
			mesh = "rbxassetid://132493761428479",
			texture = nil,
			size = Vector3.new(10.50, 1.40, 1.22),
		},
		Pennant = {
			mesh = "rbxassetid://100226010650010",
			texture = nil,
			size = Vector3.new(0.82, 2.00, 5.00),
		},
		-- Splinters (ship/Splinters.fbx, 4 meshes)
		Splinter1 = {
			mesh = "rbxassetid://122834222761797",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.40, 0.18, 2.62),
		},
		Splinter2 = {
			mesh = "rbxassetid://97529528222331",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.32, 0.18, 3.40),
		},
		Splinter3 = {
			mesh = "rbxassetid://85574135812912",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.45, 0.18, 2.64),
		},
		Splinter4 = {
			mesh = "rbxassetid://96594584027522",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.45, 0.18, 3.87),
		},
		-- Debris (ship/debris)
		DebrisBarrel = {
			mesh = "rbxassetid://82873284313690",
			texture = "rbxassetid://127814206374710",
			size = Vector3.new(2.00, 1.76, 1.76),
		},
		DebrisPlankS = {
			mesh = "rbxassetid://108245960083350",
			texture = "rbxassetid://74707719538005",
			size = Vector3.new(2.85, 0.36, 0.90),
		},
		DebrisWheelHalf = {
			mesh = "rbxassetid://99340062741999",
			texture = "rbxassetid://77523400102420",
			size = Vector3.new(4.40, 0.50, 2.64),
		},
		DebrisDeckChunk = {
			mesh = "rbxassetid://94116133663683",
			texture = "rbxassetid://84464043082385",
			size = Vector3.new(5.43, 0.68, 5.40),
		},
		DebrisHullChunk = {
			mesh = "rbxassetid://83021642775739",
			texture = "rbxassetid://84846043399601",
			size = Vector3.new(6.75, 0.91, 3.20),
		},
		DebrisSailScrap = {
			mesh = "rbxassetid://135216257917800",
			texture = "rbxassetid://77389069934652",
			size = Vector3.new(5.91, 0.49, 3.97),
		},
		DebrisYard = {
			mesh = "rbxassetid://117640040195899",
			texture = "rbxassetid://75768790265524",
			size = Vector3.new(11.65, 3.83, 0.80),
		},
		DebrisPlankL = {
			mesh = "rbxassetid://100445829877442",
			texture = "rbxassetid://137666656986056",
			size = Vector3.new(8.04, 0.36, 0.90),
		},
		DebrisCrate = {
			mesh = "rbxassetid://89286895510735",
			texture = "rbxassetid://101363802679202",
			size = Vector3.new(2.12, 2.10, 2.10),
		},
		DebrisMastLog = {
			mesh = "rbxassetid://73573279635969",
			texture = "rbxassetid://115054864974400",
			size = Vector3.new(10.15, 2.24, 2.50),
		},
		DebrisRopeCoil = {
			mesh = "rbxassetid://104556305516740",
			texture = "rbxassetid://73178912593974",
			size = Vector3.new(3.08, 0.35, 3.03),
		},
		DebrisPlankM = {
			mesh = "rbxassetid://94285097416066",
			texture = "rbxassetid://98180082673238",
			size = Vector3.new(5.40, 0.36, 0.90),
		},
		DebrisRail = {
			mesh = "rbxassetid://93696674088865",
			texture = "rbxassetid://133194100180883",
			size = Vector3.new(5.32, 2.57, 0.70),
		},
		DebrisCarriage = {
			mesh = "rbxassetid://117471750871359",
			texture = "rbxassetid://134175892011438",
			size = Vector3.new(2.31, 2.18, 3.55),
		},
		-- Fittings (ship/fittings), default look
		Bowsprit = {
			mesh = "rbxassetid://90660284061810",
			texture = "rbxassetid://106553264797110",
			size = Vector3.new(0.97, 6.36, 17.70),
		},
		CabinFront_P = {
			mesh = "rbxassetid://94099686650429",
			texture = "rbxassetid://84328153711533",
			size = Vector3.new(5.50, 3.00, 0.93),
		},
		CabinFront_P_Broken = {
			mesh = "rbxassetid://107908814339480",
			texture = "rbxassetid://114840803533203",
			size = Vector3.new(5.42, 3.29, 0.80),
		},
		CabinFront_S = {
			mesh = "rbxassetid://89280036523959",
			texture = "rbxassetid://83531067619754",
			size = Vector3.new(5.50, 3.00, 0.93),
		},
		CabinFront_S_Broken = {
			mesh = "rbxassetid://124922776835650",
			texture = "rbxassetid://114745827330107",
			size = Vector3.new(5.42, 3.29, 0.80),
		},
		CabinWall_P = {
			mesh = "rbxassetid://98725102480619",
			texture = "rbxassetid://126897588055777",
			size = Vector3.new(1.10, 3.00, 10.00),
		},
		CabinWall_P_Broken = {
			mesh = "rbxassetid://105359890278521",
			texture = "rbxassetid://77114381529432",
			size = Vector3.new(1.32, 3.09, 9.89),
		},
		CabinWall_S = {
			mesh = "rbxassetid://140442094237464",
			texture = "rbxassetid://133899567583885",
			size = Vector3.new(1.10, 3.00, 10.00),
		},
		CabinWall_S_Broken = {
			mesh = "rbxassetid://72784940887607",
			texture = "rbxassetid://103218848909206",
			size = Vector3.new(1.32, 3.09, 9.89),
		},
		LanternFrame = {
			mesh = "rbxassetid://71897019447615",
			texture = "rbxassetid://78716248176600",
			size = Vector3.new(1.45, 2.41, 1.45),
		},
		LanternGlass = {
			mesh = "rbxassetid://133450992168318",
			texture = "rbxassetid://77876333965663",
			size = Vector3.new(1.12, 1.20, 1.12),
		},
		Ram = {
			mesh = "rbxassetid://80395162981355",
			texture = "rbxassetid://136949156039536",
			size = Vector3.new(2.30, 1.50, 7.00),
		},
		Rudder = {
			mesh = "rbxassetid://140311555946893",
			texture = "rbxassetid://106928505377586",
			size = Vector3.new(0.80, 7.60, 3.70),
		},
		Stair = {
			mesh = "rbxassetid://130666189665009",
			texture = "rbxassetid://111166637716066",
			size = Vector3.new(6.05, 5.89, 6.92),
		},
		Stem = {
			mesh = "rbxassetid://120912735304935",
			texture = "rbxassetid://90155731284351",
			size = Vector3.new(1.99, 23.30, 1.93),
		},
		SternCastle = {
			mesh = "rbxassetid://115972927932912",
			texture = "rbxassetid://107250478821117",
			size = Vector3.new(18.56, 6.63, 11.43),
		},
		Wheel = {
			mesh = "rbxassetid://128185400608158",
			texture = "rbxassetid://111480246548586",
			size = Vector3.new(0.50, 4.40, 4.40),
		},
		WheelPost = {
			mesh = "rbxassetid://125279322242702",
			texture = "rbxassetid://110530485436183",
			size = Vector3.new(1.10, 3.05, 1.10),
		},
		WhirlpoolCurrent = {
			mesh = "rbxassetid://108026079210505",
			texture = "rbxassetid://72602266124835",
			size = Vector3.new(190.00, 0.00, 190.00),
		},
		WhirlpoolFunnel = {
			mesh = "rbxassetid://114019529396555",
			texture = "rbxassetid://79591742085182",
			size = Vector3.new(100.00, 18.00, 100.00),
		},
		-- Looks (ship/looks)
		FigureheadGreek = {
			mesh = "rbxassetid://77067731735783",
			texture = "rbxassetid://77751426789059",
			size = Vector3.new(4.29, 6.72, 4.16),
		},
		FigureheadPirate = {
			mesh = "rbxassetid://134816933593946",
			texture = "rbxassetid://112183674330177",
			size = Vector3.new(6.48, 4.74, 4.32),
		},
		FigureheadRoman = {
			mesh = "rbxassetid://108200773927782",
			texture = "rbxassetid://85024102217878",
			size = Vector3.new(10.51, 7.80, 9.47),
		},
		FigureheadRoyal = {
			mesh = "rbxassetid://89325807648779",
			texture = "rbxassetid://103119977107213",
			size = Vector3.new(5.38, 6.29, 4.90),
		},
		Oar = {
			mesh = "rbxassetid://104169291466729",
			texture = "rbxassetid://113339339000027",
			size = Vector3.new(15.46, 7.56, 0.50),
		},
		-- Hull panels (ship/HullPanels.fbx, 127 meshes): one per Ship.luau hull part; place by manifest_hull.json
		Plank_P_C01_R1 = {
			mesh = "rbxassetid://122047424013950",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C01_R2 = {
			mesh = "rbxassetid://91859867710217",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C01_R3 = {
			mesh = "rbxassetid://135964970358940",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C01 = {
			mesh = "rbxassetid://96693472671361",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C02_R1 = {
			mesh = "rbxassetid://75521843611856",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C02_R2 = {
			mesh = "rbxassetid://72990315670068",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C02_R3 = {
			mesh = "rbxassetid://134389871699560",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C02 = {
			mesh = "rbxassetid://129839683948772",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C03_R1 = {
			mesh = "rbxassetid://123812958795270",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C03_R2 = {
			mesh = "rbxassetid://135413529259836",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C03_R3 = {
			mesh = "rbxassetid://78105033747308",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C03 = {
			mesh = "rbxassetid://123298368410625",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C04_R1 = {
			mesh = "rbxassetid://75348587464108",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C04_R2 = {
			mesh = "rbxassetid://101780974735493",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C04_R3 = {
			mesh = "rbxassetid://134361761341604",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C04 = {
			mesh = "rbxassetid://77215484330273",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C05_R1 = {
			mesh = "rbxassetid://74630837016430",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C05_R2 = {
			mesh = "rbxassetid://99997819726634",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C05_R3 = {
			mesh = "rbxassetid://99339099362689",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C05 = {
			mesh = "rbxassetid://101377929831278",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C06_R1 = {
			mesh = "rbxassetid://97228952978428",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C06_R2 = {
			mesh = "rbxassetid://82136209451542",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C06_R3 = {
			mesh = "rbxassetid://133857187164810",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C06 = {
			mesh = "rbxassetid://117744783522459",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C07_R1 = {
			mesh = "rbxassetid://87248400516864",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C07_R2 = {
			mesh = "rbxassetid://94875693059281",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C07_R3 = {
			mesh = "rbxassetid://71131448874949",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C07 = {
			mesh = "rbxassetid://103602234771414",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C08_R1 = {
			mesh = "rbxassetid://109227950142706",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C08_R2 = {
			mesh = "rbxassetid://127078874615667",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C08_R3 = {
			mesh = "rbxassetid://129454523052542",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C08 = {
			mesh = "rbxassetid://95814475907453",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C09_R1 = {
			mesh = "rbxassetid://100042008278338",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.13, 6.01, 6.00),
		},
		Plank_P_C09_R2 = {
			mesh = "rbxassetid://75718843270813",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Plank_P_C09_R3 = {
			mesh = "rbxassetid://95519542669606",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Bulwark_P_C09 = {
			mesh = "rbxassetid://119856137593493",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C10_R1 = {
			mesh = "rbxassetid://109825302529745",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.43, 6.01, 6.04),
		},
		Plank_P_C10_R2 = {
			mesh = "rbxassetid://74451189513822",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Plank_P_C10_R3 = {
			mesh = "rbxassetid://119519900854574",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Bulwark_P_C10 = {
			mesh = "rbxassetid://96218661272933",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		BowPlank_P_R1 = {
			mesh = "rbxassetid://133877847526554",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 6.08, 16.40),
		},
		BowPlank_P_R2 = {
			mesh = "rbxassetid://97448404904386",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 5.02, 16.40),
		},
		BowPlank_P_R3 = {
			mesh = "rbxassetid://89437446345297",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.34, 5.02, 16.40),
		},
		BowBulwark_P = {
			mesh = "rbxassetid://116123792874643",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(8.74, 2.50, 16.40),
		},
		Plank_S_C01_R1 = {
			mesh = "rbxassetid://94188976228675",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C01_R2 = {
			mesh = "rbxassetid://116522033646424",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C01_R3 = {
			mesh = "rbxassetid://89073100138503",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C01 = {
			mesh = "rbxassetid://82566945176078",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C02_R1 = {
			mesh = "rbxassetid://127937011872807",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C02_R2 = {
			mesh = "rbxassetid://87301489520139",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C02_R3 = {
			mesh = "rbxassetid://109990381803648",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C02 = {
			mesh = "rbxassetid://120081255206219",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C03_R1 = {
			mesh = "rbxassetid://76328255090163",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C03_R2 = {
			mesh = "rbxassetid://75473909481037",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C03_R3 = {
			mesh = "rbxassetid://102362377551658",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C03 = {
			mesh = "rbxassetid://87282913253731",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C04_R1 = {
			mesh = "rbxassetid://120740558647824",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C04_R2 = {
			mesh = "rbxassetid://92185119408824",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C04_R3 = {
			mesh = "rbxassetid://72255569744089",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C04 = {
			mesh = "rbxassetid://108089947592424",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C05_R1 = {
			mesh = "rbxassetid://111611044647105",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C05_R2 = {
			mesh = "rbxassetid://105395967970276",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C05_R3 = {
			mesh = "rbxassetid://125916425312732",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C05 = {
			mesh = "rbxassetid://93670931813058",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C06_R1 = {
			mesh = "rbxassetid://78884805160351",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C06_R2 = {
			mesh = "rbxassetid://112330520786394",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C06_R3 = {
			mesh = "rbxassetid://127200993370620",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C06 = {
			mesh = "rbxassetid://137675437541956",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C07_R1 = {
			mesh = "rbxassetid://104858528290580",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C07_R2 = {
			mesh = "rbxassetid://71780647601453",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C07_R3 = {
			mesh = "rbxassetid://82242161686955",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C07 = {
			mesh = "rbxassetid://90662735337235",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C08_R1 = {
			mesh = "rbxassetid://107119440743377",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C08_R2 = {
			mesh = "rbxassetid://106237601947102",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C08_R3 = {
			mesh = "rbxassetid://114603640814153",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C08 = {
			mesh = "rbxassetid://137502584624938",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C09_R1 = {
			mesh = "rbxassetid://128434281615717",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.13, 6.01, 6.00),
		},
		Plank_S_C09_R2 = {
			mesh = "rbxassetid://109564402487365",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Plank_S_C09_R3 = {
			mesh = "rbxassetid://132051443572187",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Bulwark_S_C09 = {
			mesh = "rbxassetid://123915039327635",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C10_R1 = {
			mesh = "rbxassetid://95267881868472",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.43, 6.01, 6.04),
		},
		Plank_S_C10_R2 = {
			mesh = "rbxassetid://114283519579433",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Plank_S_C10_R3 = {
			mesh = "rbxassetid://126773529952942",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Bulwark_S_C10 = {
			mesh = "rbxassetid://80176024128555",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		BowPlank_S_R1 = {
			mesh = "rbxassetid://94266140476113",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 6.08, 16.40),
		},
		BowPlank_S_R2 = {
			mesh = "rbxassetid://104881328238792",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 5.02, 16.40),
		},
		BowPlank_S_R3 = {
			mesh = "rbxassetid://139274307058692",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.34, 5.02, 16.40),
		},
		BowBulwark_S = {
			mesh = "rbxassetid://103854968331894",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(8.74, 2.50, 16.40),
		},
		SternPlank_X0_R1 = {
			mesh = "rbxassetid://116544599006598",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(6.05, 6.00, 1.52),
		},
		SternPlank_X0_R2 = {
			mesh = "rbxassetid://84399444080610",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.73, 5.00, 1.52),
		},
		SternPlank_X0_R3 = {
			mesh = "rbxassetid://73542171424382",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.67, 5.00, 1.52),
		},
		SternPlank_X1_R1 = {
			mesh = "rbxassetid://116392440170057",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.65, 6.00, 1.06),
		},
		SternPlank_X1_R2 = {
			mesh = "rbxassetid://81539584482960",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.65, 5.00, 1.06),
		},
		SternPlank_X1_R3 = {
			mesh = "rbxassetid://87198487834691",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.59, 5.00, 1.06),
		},
		SternPlank_X2_R1 = {
			mesh = "rbxassetid://104558113459604",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(6.05, 6.00, 1.52),
		},
		SternPlank_X2_R2 = {
			mesh = "rbxassetid://91473705645482",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.73, 5.00, 1.52),
		},
		SternPlank_X2_R3 = {
			mesh = "rbxassetid://124399813701742",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.67, 5.00, 1.52),
		},
		DeckPlank_C01_J0 = {
			mesh = "rbxassetid://139563056043857",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C01_J1 = {
			mesh = "rbxassetid://83289572310548",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C01_J2 = {
			mesh = "rbxassetid://76053509211879",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J0 = {
			mesh = "rbxassetid://98329082158094",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J1 = {
			mesh = "rbxassetid://88208472571884",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J2 = {
			mesh = "rbxassetid://124127084686999",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J0 = {
			mesh = "rbxassetid://84216033504343",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J1 = {
			mesh = "rbxassetid://97377525543983",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J2 = {
			mesh = "rbxassetid://105996908451803",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C04_J0 = {
			mesh = "rbxassetid://109692294299967",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C04_J1 = {
			mesh = "rbxassetid://72413693671409",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C04_J2 = {
			mesh = "rbxassetid://109683385315218",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C05_J0 = {
			mesh = "rbxassetid://120717049259152",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C05_J1 = {
			mesh = "rbxassetid://107687463015424",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C05_J2 = {
			mesh = "rbxassetid://130484739516828",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C06_J0 = {
			mesh = "rbxassetid://86657996012084",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C06_J1 = {
			mesh = "rbxassetid://94030467700522",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C06_J2 = {
			mesh = "rbxassetid://114603434168442",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C07_J0 = {
			mesh = "rbxassetid://89898062033855",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C07_J1 = {
			mesh = "rbxassetid://75335494048860",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C07_J2 = {
			mesh = "rbxassetid://91215477558770",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J0 = {
			mesh = "rbxassetid://72393115179083",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J1 = {
			mesh = "rbxassetid://120609448987875",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J2 = {
			mesh = "rbxassetid://85522958091242",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J0 = {
			mesh = "rbxassetid://140625553601044",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J1 = {
			mesh = "rbxassetid://89420034081859",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J2 = {
			mesh = "rbxassetid://127004223389655",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C10_J0 = {
			mesh = "rbxassetid://110314110224237",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C10_J1 = {
			mesh = "rbxassetid://133071117557981",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C10_J2 = {
			mesh = "rbxassetid://99265603249335",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		-- Broken hull panels (ship/HullPanelsBroken.fbx, 127 meshes)
		Plank_P_C01_R1_Broken = {
			mesh = "rbxassetid://77355618869638",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.24),
		},
		Plank_P_C01_R2_Broken = {
			mesh = "rbxassetid://126027829914252",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.33),
		},
		Plank_P_C01_R3_Broken = {
			mesh = "rbxassetid://86908072807156",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.04),
		},
		Bulwark_P_C01_Broken = {
			mesh = "rbxassetid://138881727107831",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.37),
		},
		Plank_P_C02_R1_Broken = {
			mesh = "rbxassetid://123716275464591",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.16),
		},
		Plank_P_C02_R2_Broken = {
			mesh = "rbxassetid://129439534233889",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.34),
		},
		Plank_P_C02_R3_Broken = {
			mesh = "rbxassetid://108405244751310",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.38),
		},
		Bulwark_P_C02_Broken = {
			mesh = "rbxassetid://97838228873909",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.25),
		},
		Plank_P_C03_R1_Broken = {
			mesh = "rbxassetid://125584070794347",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.19),
		},
		Plank_P_C03_R2_Broken = {
			mesh = "rbxassetid://118826768576053",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.03),
		},
		Plank_P_C03_R3_Broken = {
			mesh = "rbxassetid://88231530446609",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.11),
		},
		Bulwark_P_C03_Broken = {
			mesh = "rbxassetid://134875926305066",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.02),
		},
		Plank_P_C04_R1_Broken = {
			mesh = "rbxassetid://128273407389951",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.35),
		},
		Plank_P_C04_R2_Broken = {
			mesh = "rbxassetid://100843611518521",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.39),
		},
		Plank_P_C04_R3_Broken = {
			mesh = "rbxassetid://95840977629239",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.46),
		},
		Bulwark_P_C04_Broken = {
			mesh = "rbxassetid://71398097704120",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.47),
		},
		Plank_P_C05_R1_Broken = {
			mesh = "rbxassetid://128818794488032",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.13),
		},
		Plank_P_C05_R2_Broken = {
			mesh = "rbxassetid://98044677561419",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.39),
		},
		Plank_P_C05_R3_Broken = {
			mesh = "rbxassetid://110727695010642",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.16),
		},
		Bulwark_P_C05_Broken = {
			mesh = "rbxassetid://105069837656878",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.23),
		},
		Plank_P_C06_R1_Broken = {
			mesh = "rbxassetid://139936008883874",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.30),
		},
		Plank_P_C06_R2_Broken = {
			mesh = "rbxassetid://79530568801839",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.30),
		},
		Plank_P_C06_R3_Broken = {
			mesh = "rbxassetid://88760325646375",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.28),
		},
		Bulwark_P_C06_Broken = {
			mesh = "rbxassetid://135647253518066",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.28),
		},
		Plank_P_C07_R1_Broken = {
			mesh = "rbxassetid://121467143516961",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.20),
		},
		Plank_P_C07_R2_Broken = {
			mesh = "rbxassetid://113099963152169",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.09),
		},
		Plank_P_C07_R3_Broken = {
			mesh = "rbxassetid://131374629854584",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C07_Broken = {
			mesh = "rbxassetid://107326087256981",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.14),
		},
		Plank_P_C08_R1_Broken = {
			mesh = "rbxassetid://116500829501832",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.40),
		},
		Plank_P_C08_R2_Broken = {
			mesh = "rbxassetid://94232444598670",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.49),
		},
		Plank_P_C08_R3_Broken = {
			mesh = "rbxassetid://85292998678599",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.20),
		},
		Bulwark_P_C08_Broken = {
			mesh = "rbxassetid://119417530147060",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.16),
		},
		Plank_P_C09_R1_Broken = {
			mesh = "rbxassetid://133355256000516",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.13, 6.01, 6.40),
		},
		Plank_P_C09_R2_Broken = {
			mesh = "rbxassetid://103041029718829",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.11),
		},
		Plank_P_C09_R3_Broken = {
			mesh = "rbxassetid://81675869369265",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.29),
		},
		Bulwark_P_C09_Broken = {
			mesh = "rbxassetid://120053773646509",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.19),
		},
		Plank_P_C10_R1_Broken = {
			mesh = "rbxassetid://75311420063186",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.43, 6.01, 6.38),
		},
		Plank_P_C10_R2_Broken = {
			mesh = "rbxassetid://72559748329521",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.24),
		},
		Plank_P_C10_R3_Broken = {
			mesh = "rbxassetid://71218394621287",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.26),
		},
		Bulwark_P_C10_Broken = {
			mesh = "rbxassetid://88336710157506",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.24),
		},
		BowPlank_P_R1_Broken = {
			mesh = "rbxassetid://85636085562305",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 6.08, 16.61),
		},
		BowPlank_P_R2_Broken = {
			mesh = "rbxassetid://94765557449597",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 5.02, 16.76),
		},
		BowPlank_P_R3_Broken = {
			mesh = "rbxassetid://86995817685390",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.34, 5.02, 16.40),
		},
		BowBulwark_P_Broken = {
			mesh = "rbxassetid://83303951586811",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(8.74, 2.50, 16.57),
		},
		Plank_S_C01_R1_Broken = {
			mesh = "rbxassetid://108430233102356",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.30),
		},
		Plank_S_C01_R2_Broken = {
			mesh = "rbxassetid://122887637583575",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.21),
		},
		Plank_S_C01_R3_Broken = {
			mesh = "rbxassetid://129366271304147",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C01_Broken = {
			mesh = "rbxassetid://72159894886343",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.23),
		},
		Plank_S_C02_R1_Broken = {
			mesh = "rbxassetid://94166818993607",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.33),
		},
		Plank_S_C02_R2_Broken = {
			mesh = "rbxassetid://99078027952026",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.20),
		},
		Plank_S_C02_R3_Broken = {
			mesh = "rbxassetid://133394676483958",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C02_Broken = {
			mesh = "rbxassetid://118022920418433",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.22),
		},
		Plank_S_C03_R1_Broken = {
			mesh = "rbxassetid://126385837977445",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.33),
		},
		Plank_S_C03_R2_Broken = {
			mesh = "rbxassetid://104301136548807",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.38),
		},
		Plank_S_C03_R3_Broken = {
			mesh = "rbxassetid://76177465054086",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.34),
		},
		Bulwark_S_C03_Broken = {
			mesh = "rbxassetid://96943677077776",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.26),
		},
		Plank_S_C04_R1_Broken = {
			mesh = "rbxassetid://90043229846647",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.19),
		},
		Plank_S_C04_R2_Broken = {
			mesh = "rbxassetid://97877849562031",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.30),
		},
		Plank_S_C04_R3_Broken = {
			mesh = "rbxassetid://126941207508325",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.11),
		},
		Bulwark_S_C04_Broken = {
			mesh = "rbxassetid://119745121626253",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.08),
		},
		Plank_S_C05_R1_Broken = {
			mesh = "rbxassetid://92185055658784",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.15),
		},
		Plank_S_C05_R2_Broken = {
			mesh = "rbxassetid://112507407383637",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.04),
		},
		Plank_S_C05_R3_Broken = {
			mesh = "rbxassetid://80832375365989",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.37),
		},
		Bulwark_S_C05_Broken = {
			mesh = "rbxassetid://72626377559837",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.12),
		},
		Plank_S_C06_R1_Broken = {
			mesh = "rbxassetid://129932607991016",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.43),
		},
		Plank_S_C06_R2_Broken = {
			mesh = "rbxassetid://126643336823636",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.12),
		},
		Plank_S_C06_R3_Broken = {
			mesh = "rbxassetid://124851170767003",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.29),
		},
		Bulwark_S_C06_Broken = {
			mesh = "rbxassetid://90176780095789",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.19),
		},
		Plank_S_C07_R1_Broken = {
			mesh = "rbxassetid://84993794059302",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.43),
		},
		Plank_S_C07_R2_Broken = {
			mesh = "rbxassetid://76151078145530",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C07_R3_Broken = {
			mesh = "rbxassetid://113330552299816",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.13),
		},
		Bulwark_S_C07_Broken = {
			mesh = "rbxassetid://133834373035340",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.20),
		},
		Plank_S_C08_R1_Broken = {
			mesh = "rbxassetid://93222582777918",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C08_R2_Broken = {
			mesh = "rbxassetid://108466958790063",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.41),
		},
		Plank_S_C08_R3_Broken = {
			mesh = "rbxassetid://73677118897809",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.10, 5.02, 6.05),
		},
		Bulwark_S_C08_Broken = {
			mesh = "rbxassetid://82862964205284",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.40),
		},
		Plank_S_C09_R1_Broken = {
			mesh = "rbxassetid://98015030403107",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.13, 6.01, 6.16),
		},
		Plank_S_C09_R2_Broken = {
			mesh = "rbxassetid://94195302385860",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.07),
		},
		Plank_S_C09_R3_Broken = {
			mesh = "rbxassetid://123328690212508",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.18, 5.02, 6.25),
		},
		Bulwark_S_C09_Broken = {
			mesh = "rbxassetid://99619302331435",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.17),
		},
		Plank_S_C10_R1_Broken = {
			mesh = "rbxassetid://87231232198931",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(2.43, 6.01, 6.29),
		},
		Plank_S_C10_R2_Broken = {
			mesh = "rbxassetid://82985032697880",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.31),
		},
		Plank_S_C10_R3_Broken = {
			mesh = "rbxassetid://95145641676344",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(1.52, 5.02, 6.34),
		},
		Bulwark_S_C10_Broken = {
			mesh = "rbxassetid://70741754205750",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(0.60, 2.50, 6.02),
		},
		BowPlank_S_R1_Broken = {
			mesh = "rbxassetid://84258914754449",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 6.08, 16.40),
		},
		BowPlank_S_R2_Broken = {
			mesh = "rbxassetid://105599539803747",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.43, 5.02, 16.79),
		},
		BowPlank_S_R3_Broken = {
			mesh = "rbxassetid://100047068522946",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(9.34, 5.02, 16.83),
		},
		BowBulwark_S_Broken = {
			mesh = "rbxassetid://103155594207144",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(8.74, 2.50, 16.49),
		},
		SternPlank_X0_R1_Broken = {
			mesh = "rbxassetid://136724339704969",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(6.05, 6.00, 1.52),
		},
		SternPlank_X0_R2_Broken = {
			mesh = "rbxassetid://136701643928211",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.73, 5.00, 1.52),
		},
		SternPlank_X0_R3_Broken = {
			mesh = "rbxassetid://101844766286687",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.80, 5.00, 1.53),
		},
		SternPlank_X1_R1_Broken = {
			mesh = "rbxassetid://110890509082009",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.71, 6.00, 1.07),
		},
		SternPlank_X1_R2_Broken = {
			mesh = "rbxassetid://76384342756783",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.84, 5.00, 1.07),
		},
		SternPlank_X1_R3_Broken = {
			mesh = "rbxassetid://73928101273458",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.83, 5.00, 1.07),
		},
		SternPlank_X2_R1_Broken = {
			mesh = "rbxassetid://91520212607147",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(6.05, 6.00, 1.53),
		},
		SternPlank_X2_R2_Broken = {
			mesh = "rbxassetid://72511750255927",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.87, 5.00, 1.53),
		},
		SternPlank_X2_R3_Broken = {
			mesh = "rbxassetid://137453787625443",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.87, 5.00, 1.53),
		},
		DeckPlank_C01_J0_Broken = {
			mesh = "rbxassetid://115046773651503",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.16),
		},
		DeckPlank_C01_J1_Broken = {
			mesh = "rbxassetid://94206031339796",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.10),
		},
		DeckPlank_C01_J2_Broken = {
			mesh = "rbxassetid://70433595346312",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J0_Broken = {
			mesh = "rbxassetid://79694256045461",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.39),
		},
		DeckPlank_C02_J1_Broken = {
			mesh = "rbxassetid://112912163108528",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.44),
		},
		DeckPlank_C02_J2_Broken = {
			mesh = "rbxassetid://81105698118466",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.34),
		},
		DeckPlank_C03_J0_Broken = {
			mesh = "rbxassetid://102583422446232",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.19),
		},
		DeckPlank_C03_J1_Broken = {
			mesh = "rbxassetid://108802540119104",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J2_Broken = {
			mesh = "rbxassetid://73454307307931",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.15),
		},
		DeckPlank_C04_J0_Broken = {
			mesh = "rbxassetid://140420571180364",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.15),
		},
		DeckPlank_C04_J1_Broken = {
			mesh = "rbxassetid://125098343720648",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.41),
		},
		DeckPlank_C04_J2_Broken = {
			mesh = "rbxassetid://71307929445752",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.16),
		},
		DeckPlank_C05_J0_Broken = {
			mesh = "rbxassetid://122845185279562",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.17),
		},
		DeckPlank_C05_J1_Broken = {
			mesh = "rbxassetid://79589680681729",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.21),
		},
		DeckPlank_C05_J2_Broken = {
			mesh = "rbxassetid://106884287192263",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.28),
		},
		DeckPlank_C06_J0_Broken = {
			mesh = "rbxassetid://139681180819553",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.01),
		},
		DeckPlank_C06_J1_Broken = {
			mesh = "rbxassetid://107353718763022",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.13),
		},
		DeckPlank_C06_J2_Broken = {
			mesh = "rbxassetid://114013935166086",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.09),
		},
		DeckPlank_C07_J0_Broken = {
			mesh = "rbxassetid://87613710329539",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.34),
		},
		DeckPlank_C07_J1_Broken = {
			mesh = "rbxassetid://81802716724918",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.32),
		},
		DeckPlank_C07_J2_Broken = {
			mesh = "rbxassetid://114898063883777",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J0_Broken = {
			mesh = "rbxassetid://84806930680296",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.24),
		},
		DeckPlank_C08_J1_Broken = {
			mesh = "rbxassetid://99638366678551",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.08),
		},
		DeckPlank_C08_J2_Broken = {
			mesh = "rbxassetid://88948327221433",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.23),
		},
		DeckPlank_C09_J0_Broken = {
			mesh = "rbxassetid://94191614155240",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J1_Broken = {
			mesh = "rbxassetid://106855296235962",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.21),
		},
		DeckPlank_C09_J2_Broken = {
			mesh = "rbxassetid://133096893102778",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.14),
		},
		DeckPlank_C10_J0_Broken = {
			mesh = "rbxassetid://73997015510263",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.21),
		},
		DeckPlank_C10_J1_Broken = {
			mesh = "rbxassetid://92892991765339",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.43),
		},
		DeckPlank_C10_J2_Broken = {
			mesh = "rbxassetid://82730143398546",
			texture = "rbxassetid://85418952268491",
			size = Vector3.new(5.33, 1.00, 6.12),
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
	shieldwall_v01 = {
		ArcherTower = {
			mesh = "rbxassetid://93271852713888",
			texture = "rbxassetid://113189379495234",
			size = Vector3.new(8.525, 14.100, 24.000),
		},
		Archer = {
			mesh = "rbxassetid://131333276047525",
			texture = "rbxassetid://103513130993225",
			size = Vector3.new(2.101, 4.765, 1.543),
		},
		Arrow = {
			mesh = "rbxassetid://112157600940766",
			texture = "rbxassetid://92217906473851",
			size = Vector3.new(0.205, 0.223, 2.975),
		},
		Gate = {
			mesh = "rbxassetid://72044658088855",
			texture = "rbxassetid://121574473611812",
			size = Vector3.new(4.600, 21.000, 28.000),
		},
		Scutum_Azure = {
			mesh = "rbxassetid://108809555716367",
			texture = "rbxassetid://112505061793852",
			size = Vector3.new(0.680, 4.500, 3.100),
		},
		Scutum_Crimson = {
			mesh = "rbxassetid://77233737594663",
			texture = "rbxassetid://81734425480859",
			size = Vector3.new(0.680, 4.500, 3.100),
		},
		Standard_Azure = {
			mesh = "rbxassetid://127883616850472",
			texture = "rbxassetid://138412172912359",
			size = Vector3.new(0.651, 12.007, 3.900),
		},
		Standard_Crimson = {
			mesh = "rbxassetid://96116389577009",
			texture = "rbxassetid://97248132285149",
			size = Vector3.new(0.651, 12.007, 3.900),
		},
	},
	-- romangods_v02. Uploaded Dec 23, 2026 from J-Rose's account.
	romangods_v02 = {
		Jupiter = {
			mesh = "rbxassetid://111154342752792",
			texture = "rbxassetid://106087993620794",
			size = Vector3.new(5.988, 10.420, 3.752),
		},
		Neptune = {
			mesh = "rbxassetid://109258999934044",
			texture = "rbxassetid://122880217961271",
			size = Vector3.new(5.980, 10.581, 3.843),
		},
		Mars = {
			mesh = "rbxassetid://110981778723445",
			texture = "rbxassetid://74692009926516",
			size = Vector3.new(5.454, 10.205, 3.508),
		},
		Minerva = {
			mesh = "rbxassetid://78171952770449",
			texture = "rbxassetid://86727522640269",
			size = Vector3.new(4.754, 8.998, 3.400),
		},
		Mercury = {
			mesh = "rbxassetid://81895432068600",
			texture = "rbxassetid://126089759557121",
			size = Vector3.new(5.755, 9.720, 3.197),
		},
		Pluto = {
			mesh = "rbxassetid://139998113803494",
			texture = "rbxassetid://118707289765408",
			size = Vector3.new(5.980, 10.291, 4.916),
		},
		Pedestal = {
			mesh = "rbxassetid://134412549282514",
			texture = "rbxassetid://109000047577491",
			size = Vector3.new(6.500, 2.000, 6.500),
		},
	},
}

return ModelAssets
