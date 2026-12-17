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
	-- naval_v01 (Model Factory queue M-001, Naval Battle). Uploaded Dec 16, 2026 by ohBabamiki: 76 files, 334 meshes.
	-- Placement (centres, origins, part offsets) is in each folder's manifest json in Drive. The alternate fleet
	-- looks (Hull_/Sail_ Greek, Pirate, Royal and the fittings_* textures) are images, not uploaded yet.
	naval_v01 = {
		-- Cannon (naval_models_v01/cannon)
		CannonBarrel = {
			mesh = "rbxassetid://96245457400873",
			texture = "rbxassetid://140031865348922",
			size = Vector3.new(2.60, 1.79, 7.11),
		},
		CannonBase = {
			mesh = "rbxassetid://113425847502624",
			texture = "rbxassetid://79168593587961",
			size = Vector3.new(7.19, 1.80, 4.58),
		},
		CannonCarriage = {
			mesh = "rbxassetid://125706533182415",
			texture = "rbxassetid://87646413598947",
			size = Vector3.new(3.53, 2.65, 5.17),
		},
		CannonCharge = {
			mesh = "rbxassetid://121347420538712",
			texture = "rbxassetid://88826877029971",
			size = Vector3.new(0.72, 0.72, 1.01),
		},
		CannonRamrod = {
			mesh = "rbxassetid://74388594742436",
			texture = "rbxassetid://101106715902520",
			size = Vector3.new(0.83, 0.83, 5.20),
		},
		Cannonball = {
			mesh = "rbxassetid://115599189102415",
			texture = "rbxassetid://103702720511461",
			size = Vector3.new(1.00, 1.00, 1.00),
		},
		-- Crew (crew)
		CrewCoat = {
			mesh = "rbxassetid://102031130576177",
			texture = "rbxassetid://103209308300905",
			size = Vector3.new(3.05, 2.09, 1.00),
		},
		CrewGear = {
			mesh = "rbxassetid://71083928079154",
			texture = "rbxassetid://72455835450728",
			size = Vector3.new(3.02, 3.24, 1.36),
		},
		CrewHead = {
			mesh = "rbxassetid://135905650972065",
			texture = "rbxassetid://76307416219176",
			size = Vector3.new(1.32, 1.22, 1.35),
		},
		CrewLegs = {
			mesh = "rbxassetid://132701298294208",
			texture = "rbxassetid://76579194852843",
			size = Vector3.new(1.80, 1.99, 1.13),
		},
		HatGreek = {
			mesh = "rbxassetid://100029305537939",
			texture = "rbxassetid://119859568622446",
			size = Vector3.new(1.62, 1.86, 1.48),
		},
		HatPirate = {
			mesh = "rbxassetid://126377074433819",
			texture = "rbxassetid://101674305804117",
			size = Vector3.new(1.38, 1.28, 1.48),
		},
		HatRoman = {
			mesh = "rbxassetid://121242435901962",
			texture = "rbxassetid://73973910558463",
			size = Vector3.new(1.42, 1.60, 1.48),
		},
		HatRoyal = {
			mesh = "rbxassetid://86678103488371",
			texture = "rbxassetid://115280029664705",
			size = Vector3.new(1.79, 0.52, 1.79),
		},
		-- Kraken (kraken). KrakenEye.fbx holds 4 meshes: KrakenEye, KrakenPupil, KrakenGlint, KrakenLid
		KrakenBeak = {
			mesh = "rbxassetid://113121607294430",
			texture = "rbxassetid://140437545646957",
			size = Vector3.new(11.26, 9.35, 9.26),
		},
		KrakenBody = {
			mesh = "rbxassetid://121454936102499",
			texture = "rbxassetid://104643833013985",
			size = Vector3.new(30.21, 71.03, 54.19),
		},
		KrakenEye = {
			mesh = "rbxassetid://100919304174893",
			texture = nil,
			size = Vector3.new(5.00, 5.00, 5.00),
		},
		KrakenPupil = {
			mesh = "rbxassetid://122920267649398",
			texture = nil,
			size = Vector3.new(0.64, 3.50, 1.20),
		},
		KrakenGlint = {
			mesh = "rbxassetid://116709842197800",
			texture = nil,
			size = Vector3.new(0.24, 0.18, 0.21),
		},
		KrakenLid = {
			mesh = "rbxassetid://116519788201271",
			texture = nil,
			size = Vector3.new(4.95, 2.93, 4.37),
		},
		KrakenTentacle13 = {
			mesh = "rbxassetid://128939976880108",
			texture = "rbxassetid://93450436742439",
			size = Vector3.new(47.08, 5.53, 6.32),
		},
		KrakenTentacle16 = {
			mesh = "rbxassetid://99543556213931",
			texture = "rbxassetid://117910694220583",
			size = Vector3.new(80.44, 4.19, 4.78),
		},
		-- Masts and sails (ship). Sail bands and Pennant take the team colour (no texture).
		MastMain = {
			mesh = "rbxassetid://90511371151246",
			texture = "rbxassetid://105361799845573",
			size = Vector3.new(21.60, 49.15, 27.15),
		},
		MastFore = {
			mesh = "rbxassetid://111971537893419",
			texture = "rbxassetid://76156143632533",
			size = Vector3.new(18.60, 43.15, 24.12),
		},
		MastStump = {
			mesh = "rbxassetid://119246708019986",
			texture = "rbxassetid://135038904911617",
			size = Vector3.new(2.74, 5.97, 3.17),
		},
		MastBrokenTop = {
			mesh = "rbxassetid://86669026978688",
			texture = "rbxassetid://74589154355066",
			size = Vector3.new(1.87, 11.88, 1.72),
		},
		SailMainLower = {
			mesh = "rbxassetid://75330538107278",
			texture = "rbxassetid://72190037330796",
			size = Vector3.new(19.00, 12.50, 1.72),
		},
		SailMainUpper = {
			mesh = "rbxassetid://120591531291660",
			texture = "rbxassetid://72190037330796",
			size = Vector3.new(13.50, 8.60, 1.22),
		},
		SailForeLower = {
			mesh = "rbxassetid://123415968404873",
			texture = "rbxassetid://72190037330796",
			size = Vector3.new(16.00, 12.50, 1.72),
		},
		SailForeUpper = {
			mesh = "rbxassetid://86511517733842",
			texture = "rbxassetid://72190037330796",
			size = Vector3.new(10.50, 8.60, 1.22),
		},
		SailBandMainLower1 = {
			mesh = "rbxassetid://137150928988528",
			texture = nil,
			size = Vector3.new(19.00, 2.00, 1.72),
		},
		SailBandMainLower2 = {
			mesh = "rbxassetid://88808652044143",
			texture = nil,
			size = Vector3.new(19.00, 1.00, 1.72),
		},
		SailBandMainUpper1 = {
			mesh = "rbxassetid://96833346041709",
			texture = nil,
			size = Vector3.new(13.50, 1.40, 1.22),
		},
		SailBandForeLower1 = {
			mesh = "rbxassetid://108121190910979",
			texture = nil,
			size = Vector3.new(16.00, 2.00, 1.72),
		},
		SailBandForeLower2 = {
			mesh = "rbxassetid://99377165244281",
			texture = nil,
			size = Vector3.new(16.00, 1.00, 1.72),
		},
		SailBandForeUpper1 = {
			mesh = "rbxassetid://118389276236685",
			texture = nil,
			size = Vector3.new(10.50, 1.40, 1.22),
		},
		Pennant = {
			mesh = "rbxassetid://136973382260699",
			texture = nil,
			size = Vector3.new(0.82, 2.00, 5.00),
		},
		-- Splinters (ship/Splinters.fbx, 4 meshes)
		Splinter1 = {
			mesh = "rbxassetid://84553540437728",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.40, 0.18, 2.62),
		},
		Splinter2 = {
			mesh = "rbxassetid://95374040128058",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.32, 0.18, 3.40),
		},
		Splinter3 = {
			mesh = "rbxassetid://124720231733028",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.45, 0.18, 2.64),
		},
		Splinter4 = {
			mesh = "rbxassetid://116479560525578",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.45, 0.18, 3.87),
		},
		-- Debris (ship/debris)
		DebrisBarrel = {
			mesh = "rbxassetid://108791346487770",
			texture = "rbxassetid://100712442040635",
			size = Vector3.new(2.00, 1.76, 1.76),
		},
		DebrisPlankS = {
			mesh = "rbxassetid://139295438802162",
			texture = "rbxassetid://130807823515813",
			size = Vector3.new(2.85, 0.36, 0.90),
		},
		DebrisWheelHalf = {
			mesh = "rbxassetid://78604113811095",
			texture = "rbxassetid://102232045965903",
			size = Vector3.new(4.40, 0.50, 2.64),
		},
		DebrisDeckChunk = {
			mesh = "rbxassetid://97927735290516",
			texture = "rbxassetid://96908217757843",
			size = Vector3.new(5.43, 0.68, 5.40),
		},
		DebrisHullChunk = {
			mesh = "rbxassetid://123950535633514",
			texture = "rbxassetid://118961873875961",
			size = Vector3.new(6.75, 0.91, 3.20),
		},
		DebrisSailScrap = {
			mesh = "rbxassetid://100053883788774",
			texture = "rbxassetid://128855489888687",
			size = Vector3.new(5.91, 0.49, 3.97),
		},
		DebrisYard = {
			mesh = "rbxassetid://73550813024102",
			texture = "rbxassetid://124730423023336",
			size = Vector3.new(11.65, 3.83, 0.80),
		},
		DebrisPlankL = {
			mesh = "rbxassetid://70853764226929",
			texture = "rbxassetid://103776031982605",
			size = Vector3.new(8.04, 0.36, 0.90),
		},
		DebrisCrate = {
			mesh = "rbxassetid://127125366440843",
			texture = "rbxassetid://79352235677775",
			size = Vector3.new(2.12, 2.10, 2.10),
		},
		DebrisMastLog = {
			mesh = "rbxassetid://90082046310992",
			texture = "rbxassetid://127481733032743",
			size = Vector3.new(10.15, 2.24, 2.50),
		},
		DebrisRopeCoil = {
			mesh = "rbxassetid://139723710860902",
			texture = "rbxassetid://119830436231017",
			size = Vector3.new(3.08, 0.35, 3.03),
		},
		DebrisPlankM = {
			mesh = "rbxassetid://128073876359084",
			texture = "rbxassetid://75478006309187",
			size = Vector3.new(5.40, 0.36, 0.90),
		},
		DebrisRail = {
			mesh = "rbxassetid://74437162955516",
			texture = "rbxassetid://110663877995601",
			size = Vector3.new(5.32, 2.57, 0.70),
		},
		DebrisCarriage = {
			mesh = "rbxassetid://115059721652805",
			texture = "rbxassetid://83589054857894",
			size = Vector3.new(2.31, 2.18, 3.55),
		},
		-- Fittings (ship/fittings), default look
		Bowsprit = {
			mesh = "rbxassetid://126438404112099",
			texture = "rbxassetid://101400165825366",
			size = Vector3.new(0.97, 6.36, 17.70),
		},
		CabinFront_P = {
			mesh = "rbxassetid://136152480945088",
			texture = "rbxassetid://115862973563564",
			size = Vector3.new(5.50, 3.00, 0.93),
		},
		CabinFront_P_Broken = {
			mesh = "rbxassetid://82655655303245",
			texture = "rbxassetid://90595632553144",
			size = Vector3.new(5.42, 3.29, 0.80),
		},
		CabinFront_S = {
			mesh = "rbxassetid://102564349672442",
			texture = "rbxassetid://130811205519461",
			size = Vector3.new(5.50, 3.00, 0.93),
		},
		CabinFront_S_Broken = {
			mesh = "rbxassetid://82887687360434",
			texture = "rbxassetid://93294922418165",
			size = Vector3.new(5.42, 3.29, 0.80),
		},
		CabinWall_P = {
			mesh = "rbxassetid://120078006715454",
			texture = "rbxassetid://123913002827557",
			size = Vector3.new(1.10, 3.00, 10.00),
		},
		CabinWall_P_Broken = {
			mesh = "rbxassetid://95285739255451",
			texture = "rbxassetid://124999501078874",
			size = Vector3.new(1.32, 3.09, 9.89),
		},
		CabinWall_S = {
			mesh = "rbxassetid://118744013552989",
			texture = "rbxassetid://140712053488758",
			size = Vector3.new(1.10, 3.00, 10.00),
		},
		CabinWall_S_Broken = {
			mesh = "rbxassetid://70671568083963",
			texture = "rbxassetid://118887547423913",
			size = Vector3.new(1.32, 3.09, 9.89),
		},
		LanternFrame = {
			mesh = "rbxassetid://76341380728827",
			texture = "rbxassetid://93976829938500",
			size = Vector3.new(1.45, 2.41, 1.45),
		},
		LanternGlass = {
			mesh = "rbxassetid://103403275772758",
			texture = "rbxassetid://113521216898780",
			size = Vector3.new(1.12, 1.20, 1.12),
		},
		Ram = {
			mesh = "rbxassetid://135998889637045",
			texture = "rbxassetid://120880717930667",
			size = Vector3.new(2.30, 1.50, 7.00),
		},
		Rudder = {
			mesh = "rbxassetid://129079330176760",
			texture = "rbxassetid://71608355488369",
			size = Vector3.new(0.80, 7.60, 3.70),
		},
		Stair = {
			mesh = "rbxassetid://115650379109758",
			texture = "rbxassetid://138034407655247",
			size = Vector3.new(6.05, 5.89, 6.92),
		},
		Stem = {
			mesh = "rbxassetid://96336413627427",
			texture = "rbxassetid://121230154138775",
			size = Vector3.new(1.99, 23.30, 1.93),
		},
		SternCastle = {
			mesh = "rbxassetid://90086599806325",
			texture = "rbxassetid://129299747025393",
			size = Vector3.new(18.56, 6.63, 11.43),
		},
		Wheel = {
			mesh = "rbxassetid://110974034631142",
			texture = "rbxassetid://114870839837882",
			size = Vector3.new(0.50, 4.40, 4.40),
		},
		WheelPost = {
			mesh = "rbxassetid://88489361074097",
			texture = "rbxassetid://134021684602714",
			size = Vector3.new(1.10, 3.05, 1.10),
		},
		WhirlpoolCurrent = {
			mesh = "rbxassetid://96999471591772",
			texture = "rbxassetid://135873344809870",
			size = Vector3.new(190.00, 0.00, 190.00),
		},
		WhirlpoolFunnel = {
			mesh = "rbxassetid://101838510771023",
			texture = "rbxassetid://86891988605261",
			size = Vector3.new(100.00, 18.00, 100.00),
		},
		-- Looks (ship/looks)
		FigureheadGreek = {
			mesh = "rbxassetid://140114719932380",
			texture = "rbxassetid://113295721698362",
			size = Vector3.new(4.29, 6.72, 4.16),
		},
		FigureheadPirate = {
			mesh = "rbxassetid://102486268709561",
			texture = "rbxassetid://89304261848132",
			size = Vector3.new(6.48, 4.74, 4.32),
		},
		FigureheadRoman = {
			mesh = "rbxassetid://133877377204324",
			texture = "rbxassetid://84872961231334",
			size = Vector3.new(10.51, 7.80, 9.47),
		},
		FigureheadRoyal = {
			mesh = "rbxassetid://93167615395921",
			texture = "rbxassetid://138344897186800",
			size = Vector3.new(5.38, 6.29, 4.90),
		},
		Oar = {
			mesh = "rbxassetid://112208133021999",
			texture = "rbxassetid://99496865425862",
			size = Vector3.new(15.46, 7.56, 0.50),
		},
		-- Hull panels (ship/HullPanels.fbx, 127 meshes): one per Ship.luau hull part; place by manifest_hull.json
		Plank_P_C01_R1 = {
			mesh = "rbxassetid://133852315439104",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C01_R2 = {
			mesh = "rbxassetid://99222317255532",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C01_R3 = {
			mesh = "rbxassetid://87889209502551",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C01 = {
			mesh = "rbxassetid://109076280017439",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C02_R1 = {
			mesh = "rbxassetid://76189609648751",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C02_R2 = {
			mesh = "rbxassetid://123631850841272",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C02_R3 = {
			mesh = "rbxassetid://74891896853954",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C02 = {
			mesh = "rbxassetid://84243314331547",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C03_R1 = {
			mesh = "rbxassetid://90351581827537",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C03_R2 = {
			mesh = "rbxassetid://109811880765352",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C03_R3 = {
			mesh = "rbxassetid://71498935721582",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C03 = {
			mesh = "rbxassetid://135282333751176",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C04_R1 = {
			mesh = "rbxassetid://85498286481972",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C04_R2 = {
			mesh = "rbxassetid://106523995263113",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C04_R3 = {
			mesh = "rbxassetid://127495333086306",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C04 = {
			mesh = "rbxassetid://129542375038505",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C05_R1 = {
			mesh = "rbxassetid://92091005544825",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C05_R2 = {
			mesh = "rbxassetid://77265807772116",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C05_R3 = {
			mesh = "rbxassetid://134945482647429",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C05 = {
			mesh = "rbxassetid://95367324673467",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C06_R1 = {
			mesh = "rbxassetid://129196665062436",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C06_R2 = {
			mesh = "rbxassetid://120685578203106",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C06_R3 = {
			mesh = "rbxassetid://126926745906837",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C06 = {
			mesh = "rbxassetid://117994586123507",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C07_R1 = {
			mesh = "rbxassetid://84257958164269",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C07_R2 = {
			mesh = "rbxassetid://105596351750366",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C07_R3 = {
			mesh = "rbxassetid://83713037608985",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C07 = {
			mesh = "rbxassetid://75453676231540",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C08_R1 = {
			mesh = "rbxassetid://106208349269144",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_P_C08_R2 = {
			mesh = "rbxassetid://116795254426665",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_P_C08_R3 = {
			mesh = "rbxassetid://108679054358122",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C08 = {
			mesh = "rbxassetid://84582256902416",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C09_R1 = {
			mesh = "rbxassetid://128998898685136",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.13, 6.01, 6.00),
		},
		Plank_P_C09_R2 = {
			mesh = "rbxassetid://115568179332108",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Plank_P_C09_R3 = {
			mesh = "rbxassetid://128398359342605",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Bulwark_P_C09 = {
			mesh = "rbxassetid://79137070574541",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_P_C10_R1 = {
			mesh = "rbxassetid://103177555068517",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.43, 6.01, 6.04),
		},
		Plank_P_C10_R2 = {
			mesh = "rbxassetid://130494256065828",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Plank_P_C10_R3 = {
			mesh = "rbxassetid://107787137512412",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Bulwark_P_C10 = {
			mesh = "rbxassetid://86664194362534",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		BowPlank_P_R1 = {
			mesh = "rbxassetid://70379626340515",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 6.08, 16.40),
		},
		BowPlank_P_R2 = {
			mesh = "rbxassetid://123636657395992",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 5.02, 16.40),
		},
		BowPlank_P_R3 = {
			mesh = "rbxassetid://93265269639309",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.34, 5.02, 16.40),
		},
		BowBulwark_P = {
			mesh = "rbxassetid://85700493296910",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(8.74, 2.50, 16.40),
		},
		Plank_S_C01_R1 = {
			mesh = "rbxassetid://96440990325543",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C01_R2 = {
			mesh = "rbxassetid://106914320940688",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C01_R3 = {
			mesh = "rbxassetid://104822959328150",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C01 = {
			mesh = "rbxassetid://85206834591363",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C02_R1 = {
			mesh = "rbxassetid://121574689639100",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C02_R2 = {
			mesh = "rbxassetid://109165165047602",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C02_R3 = {
			mesh = "rbxassetid://108700653599308",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C02 = {
			mesh = "rbxassetid://124227452725521",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C03_R1 = {
			mesh = "rbxassetid://116194953344389",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C03_R2 = {
			mesh = "rbxassetid://75447560091831",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C03_R3 = {
			mesh = "rbxassetid://96466876771464",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C03 = {
			mesh = "rbxassetid://81344384791650",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C04_R1 = {
			mesh = "rbxassetid://75728093174515",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C04_R2 = {
			mesh = "rbxassetid://82150925790496",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C04_R3 = {
			mesh = "rbxassetid://122559872197747",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C04 = {
			mesh = "rbxassetid://76089207496931",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C05_R1 = {
			mesh = "rbxassetid://103549513512456",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C05_R2 = {
			mesh = "rbxassetid://103497141675218",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C05_R3 = {
			mesh = "rbxassetid://71341497002781",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C05 = {
			mesh = "rbxassetid://137031211018459",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C06_R1 = {
			mesh = "rbxassetid://96582261444913",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C06_R2 = {
			mesh = "rbxassetid://87527651087724",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C06_R3 = {
			mesh = "rbxassetid://100657475432080",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C06 = {
			mesh = "rbxassetid://76986337689874",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C07_R1 = {
			mesh = "rbxassetid://109351876768252",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C07_R2 = {
			mesh = "rbxassetid://98786930823343",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C07_R3 = {
			mesh = "rbxassetid://128584556224848",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C07 = {
			mesh = "rbxassetid://93431693233675",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C08_R1 = {
			mesh = "rbxassetid://124056113441085",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C08_R2 = {
			mesh = "rbxassetid://88116599728446",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C08_R3 = {
			mesh = "rbxassetid://130479259866370",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C08 = {
			mesh = "rbxassetid://86952943439085",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C09_R1 = {
			mesh = "rbxassetid://92116273239358",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.13, 6.01, 6.00),
		},
		Plank_S_C09_R2 = {
			mesh = "rbxassetid://110023744452893",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Plank_S_C09_R3 = {
			mesh = "rbxassetid://84860470037353",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.00),
		},
		Bulwark_S_C09 = {
			mesh = "rbxassetid://122114009575595",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		Plank_S_C10_R1 = {
			mesh = "rbxassetid://98103463642154",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.43, 6.01, 6.04),
		},
		Plank_S_C10_R2 = {
			mesh = "rbxassetid://118154057918515",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Plank_S_C10_R3 = {
			mesh = "rbxassetid://85660806033208",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.04),
		},
		Bulwark_S_C10 = {
			mesh = "rbxassetid://107688492514176",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.00),
		},
		BowPlank_S_R1 = {
			mesh = "rbxassetid://79480228990823",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 6.08, 16.40),
		},
		BowPlank_S_R2 = {
			mesh = "rbxassetid://83563787747939",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 5.02, 16.40),
		},
		BowPlank_S_R3 = {
			mesh = "rbxassetid://118201202443871",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.34, 5.02, 16.40),
		},
		BowBulwark_S = {
			mesh = "rbxassetid://78730849124327",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(8.74, 2.50, 16.40),
		},
		SternPlank_X0_R1 = {
			mesh = "rbxassetid://102190915122694",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(6.05, 6.00, 1.52),
		},
		SternPlank_X0_R2 = {
			mesh = "rbxassetid://117824008034594",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.73, 5.00, 1.52),
		},
		SternPlank_X0_R3 = {
			mesh = "rbxassetid://110453654178941",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.67, 5.00, 1.52),
		},
		SternPlank_X1_R1 = {
			mesh = "rbxassetid://140247665844100",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.65, 6.00, 1.06),
		},
		SternPlank_X1_R2 = {
			mesh = "rbxassetid://132802835109555",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.65, 5.00, 1.06),
		},
		SternPlank_X1_R3 = {
			mesh = "rbxassetid://115770891589797",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.59, 5.00, 1.06),
		},
		SternPlank_X2_R1 = {
			mesh = "rbxassetid://102786034940997",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(6.05, 6.00, 1.52),
		},
		SternPlank_X2_R2 = {
			mesh = "rbxassetid://116395348181424",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.73, 5.00, 1.52),
		},
		SternPlank_X2_R3 = {
			mesh = "rbxassetid://70491001659563",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.67, 5.00, 1.52),
		},
		DeckPlank_C01_J0 = {
			mesh = "rbxassetid://102650452359038",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C01_J1 = {
			mesh = "rbxassetid://129947095394750",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C01_J2 = {
			mesh = "rbxassetid://117426782593624",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J0 = {
			mesh = "rbxassetid://98471132795691",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J1 = {
			mesh = "rbxassetid://95714980075316",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J2 = {
			mesh = "rbxassetid://113998553514970",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J0 = {
			mesh = "rbxassetid://97888680072734",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J1 = {
			mesh = "rbxassetid://71348133177958",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J2 = {
			mesh = "rbxassetid://139409775147683",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C04_J0 = {
			mesh = "rbxassetid://96712466011295",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C04_J1 = {
			mesh = "rbxassetid://133146463190987",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C04_J2 = {
			mesh = "rbxassetid://93760337156572",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C05_J0 = {
			mesh = "rbxassetid://101610728694510",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C05_J1 = {
			mesh = "rbxassetid://87535851127571",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C05_J2 = {
			mesh = "rbxassetid://84532280103252",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C06_J0 = {
			mesh = "rbxassetid://122482674970911",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C06_J1 = {
			mesh = "rbxassetid://117092117798579",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C06_J2 = {
			mesh = "rbxassetid://132824234644612",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C07_J0 = {
			mesh = "rbxassetid://72990455065913",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C07_J1 = {
			mesh = "rbxassetid://127707559178532",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C07_J2 = {
			mesh = "rbxassetid://73759109112292",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J0 = {
			mesh = "rbxassetid://118001351943072",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J1 = {
			mesh = "rbxassetid://115262910230517",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J2 = {
			mesh = "rbxassetid://90686278764753",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J0 = {
			mesh = "rbxassetid://97688227522030",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J1 = {
			mesh = "rbxassetid://84466897155866",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J2 = {
			mesh = "rbxassetid://89151403569724",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C10_J0 = {
			mesh = "rbxassetid://109935606339887",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C10_J1 = {
			mesh = "rbxassetid://104663475927602",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C10_J2 = {
			mesh = "rbxassetid://102872003070899",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		-- Broken hull panels (ship/HullPanelsBroken.fbx, 127 meshes)
		Plank_P_C01_R1_Broken = {
			mesh = "rbxassetid://86179158153883",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.24),
		},
		Plank_P_C01_R2_Broken = {
			mesh = "rbxassetid://105354603062875",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.33),
		},
		Plank_P_C01_R3_Broken = {
			mesh = "rbxassetid://100893117755403",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.04),
		},
		Bulwark_P_C01_Broken = {
			mesh = "rbxassetid://73464134414754",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.37),
		},
		Plank_P_C02_R1_Broken = {
			mesh = "rbxassetid://130461834394083",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.16),
		},
		Plank_P_C02_R2_Broken = {
			mesh = "rbxassetid://131346679408445",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.34),
		},
		Plank_P_C02_R3_Broken = {
			mesh = "rbxassetid://102262976407124",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.38),
		},
		Bulwark_P_C02_Broken = {
			mesh = "rbxassetid://99953828893360",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.25),
		},
		Plank_P_C03_R1_Broken = {
			mesh = "rbxassetid://132630689357099",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.19),
		},
		Plank_P_C03_R2_Broken = {
			mesh = "rbxassetid://117823961858928",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.03),
		},
		Plank_P_C03_R3_Broken = {
			mesh = "rbxassetid://113160387480764",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.11),
		},
		Bulwark_P_C03_Broken = {
			mesh = "rbxassetid://124600943495185",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.02),
		},
		Plank_P_C04_R1_Broken = {
			mesh = "rbxassetid://113353833005813",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.35),
		},
		Plank_P_C04_R2_Broken = {
			mesh = "rbxassetid://93777509329881",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.39),
		},
		Plank_P_C04_R3_Broken = {
			mesh = "rbxassetid://111787619433237",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.46),
		},
		Bulwark_P_C04_Broken = {
			mesh = "rbxassetid://96931730250635",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.47),
		},
		Plank_P_C05_R1_Broken = {
			mesh = "rbxassetid://92830035433595",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.13),
		},
		Plank_P_C05_R2_Broken = {
			mesh = "rbxassetid://105420392752486",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.39),
		},
		Plank_P_C05_R3_Broken = {
			mesh = "rbxassetid://101149986063684",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.16),
		},
		Bulwark_P_C05_Broken = {
			mesh = "rbxassetid://74646001410399",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.23),
		},
		Plank_P_C06_R1_Broken = {
			mesh = "rbxassetid://107764559168192",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.30),
		},
		Plank_P_C06_R2_Broken = {
			mesh = "rbxassetid://114749137076036",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.30),
		},
		Plank_P_C06_R3_Broken = {
			mesh = "rbxassetid://106548566765707",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.28),
		},
		Bulwark_P_C06_Broken = {
			mesh = "rbxassetid://113551242233467",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.28),
		},
		Plank_P_C07_R1_Broken = {
			mesh = "rbxassetid://140724089837779",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.20),
		},
		Plank_P_C07_R2_Broken = {
			mesh = "rbxassetid://74152116945937",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.09),
		},
		Plank_P_C07_R3_Broken = {
			mesh = "rbxassetid://130462083274264",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_P_C07_Broken = {
			mesh = "rbxassetid://85716573734206",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.14),
		},
		Plank_P_C08_R1_Broken = {
			mesh = "rbxassetid://101920785953121",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.40),
		},
		Plank_P_C08_R2_Broken = {
			mesh = "rbxassetid://122952624016882",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.49),
		},
		Plank_P_C08_R3_Broken = {
			mesh = "rbxassetid://127923006872603",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.20),
		},
		Bulwark_P_C08_Broken = {
			mesh = "rbxassetid://134404233679145",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.16),
		},
		Plank_P_C09_R1_Broken = {
			mesh = "rbxassetid://125715380620770",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.13, 6.01, 6.40),
		},
		Plank_P_C09_R2_Broken = {
			mesh = "rbxassetid://112126337836101",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.11),
		},
		Plank_P_C09_R3_Broken = {
			mesh = "rbxassetid://88144004534341",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.29),
		},
		Bulwark_P_C09_Broken = {
			mesh = "rbxassetid://138794059347442",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.19),
		},
		Plank_P_C10_R1_Broken = {
			mesh = "rbxassetid://91491797459484",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.43, 6.01, 6.38),
		},
		Plank_P_C10_R2_Broken = {
			mesh = "rbxassetid://91689843633959",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.24),
		},
		Plank_P_C10_R3_Broken = {
			mesh = "rbxassetid://129562257157570",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.26),
		},
		Bulwark_P_C10_Broken = {
			mesh = "rbxassetid://73072508756427",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.24),
		},
		BowPlank_P_R1_Broken = {
			mesh = "rbxassetid://117766295563955",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 6.08, 16.61),
		},
		BowPlank_P_R2_Broken = {
			mesh = "rbxassetid://126022490029667",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 5.02, 16.76),
		},
		BowPlank_P_R3_Broken = {
			mesh = "rbxassetid://104262030281062",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.34, 5.02, 16.40),
		},
		BowBulwark_P_Broken = {
			mesh = "rbxassetid://101644900203170",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(8.74, 2.50, 16.57),
		},
		Plank_S_C01_R1_Broken = {
			mesh = "rbxassetid://90069563962130",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.30),
		},
		Plank_S_C01_R2_Broken = {
			mesh = "rbxassetid://135418430219636",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.21),
		},
		Plank_S_C01_R3_Broken = {
			mesh = "rbxassetid://90172860251994",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C01_Broken = {
			mesh = "rbxassetid://76645885235536",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.23),
		},
		Plank_S_C02_R1_Broken = {
			mesh = "rbxassetid://113876212276950",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.33),
		},
		Plank_S_C02_R2_Broken = {
			mesh = "rbxassetid://80259046602443",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.20),
		},
		Plank_S_C02_R3_Broken = {
			mesh = "rbxassetid://123977105943134",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Bulwark_S_C02_Broken = {
			mesh = "rbxassetid://107185345917991",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.22),
		},
		Plank_S_C03_R1_Broken = {
			mesh = "rbxassetid://124908685902054",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.33),
		},
		Plank_S_C03_R2_Broken = {
			mesh = "rbxassetid://96213534336234",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.38),
		},
		Plank_S_C03_R3_Broken = {
			mesh = "rbxassetid://124075737532648",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.34),
		},
		Bulwark_S_C03_Broken = {
			mesh = "rbxassetid://133874360291543",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.26),
		},
		Plank_S_C04_R1_Broken = {
			mesh = "rbxassetid://113479273712221",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.19),
		},
		Plank_S_C04_R2_Broken = {
			mesh = "rbxassetid://135426404271409",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.30),
		},
		Plank_S_C04_R3_Broken = {
			mesh = "rbxassetid://99583431408956",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.11),
		},
		Bulwark_S_C04_Broken = {
			mesh = "rbxassetid://97421509386521",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.08),
		},
		Plank_S_C05_R1_Broken = {
			mesh = "rbxassetid://121420531168856",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.15),
		},
		Plank_S_C05_R2_Broken = {
			mesh = "rbxassetid://136028210229135",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.04),
		},
		Plank_S_C05_R3_Broken = {
			mesh = "rbxassetid://114891208176998",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.37),
		},
		Bulwark_S_C05_Broken = {
			mesh = "rbxassetid://86684297605209",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.12),
		},
		Plank_S_C06_R1_Broken = {
			mesh = "rbxassetid://132625167720554",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.43),
		},
		Plank_S_C06_R2_Broken = {
			mesh = "rbxassetid://89746400785633",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.12),
		},
		Plank_S_C06_R3_Broken = {
			mesh = "rbxassetid://134916576041684",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.29),
		},
		Bulwark_S_C06_Broken = {
			mesh = "rbxassetid://82591862371939",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.19),
		},
		Plank_S_C07_R1_Broken = {
			mesh = "rbxassetid://138077728634012",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.43),
		},
		Plank_S_C07_R2_Broken = {
			mesh = "rbxassetid://103129196656163",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.00),
		},
		Plank_S_C07_R3_Broken = {
			mesh = "rbxassetid://122988961147597",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.13),
		},
		Bulwark_S_C07_Broken = {
			mesh = "rbxassetid://135373781281826",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.20),
		},
		Plank_S_C08_R1_Broken = {
			mesh = "rbxassetid://124980029396027",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.06, 6.01, 6.00),
		},
		Plank_S_C08_R2_Broken = {
			mesh = "rbxassetid://108167357940654",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.41),
		},
		Plank_S_C08_R3_Broken = {
			mesh = "rbxassetid://114362907437359",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.10, 5.02, 6.05),
		},
		Bulwark_S_C08_Broken = {
			mesh = "rbxassetid://105475381427096",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.40),
		},
		Plank_S_C09_R1_Broken = {
			mesh = "rbxassetid://91821741219443",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.13, 6.01, 6.16),
		},
		Plank_S_C09_R2_Broken = {
			mesh = "rbxassetid://91006065611657",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.07),
		},
		Plank_S_C09_R3_Broken = {
			mesh = "rbxassetid://133556575150396",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.18, 5.02, 6.25),
		},
		Bulwark_S_C09_Broken = {
			mesh = "rbxassetid://131798180694345",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.17),
		},
		Plank_S_C10_R1_Broken = {
			mesh = "rbxassetid://99301816880342",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(2.43, 6.01, 6.29),
		},
		Plank_S_C10_R2_Broken = {
			mesh = "rbxassetid://132281766384831",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.31),
		},
		Plank_S_C10_R3_Broken = {
			mesh = "rbxassetid://128066840029909",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(1.52, 5.02, 6.34),
		},
		Bulwark_S_C10_Broken = {
			mesh = "rbxassetid://104745913872757",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(0.60, 2.50, 6.02),
		},
		BowPlank_S_R1_Broken = {
			mesh = "rbxassetid://122355661607205",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 6.08, 16.40),
		},
		BowPlank_S_R2_Broken = {
			mesh = "rbxassetid://102919930289416",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.43, 5.02, 16.79),
		},
		BowPlank_S_R3_Broken = {
			mesh = "rbxassetid://105339797966667",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(9.34, 5.02, 16.83),
		},
		BowBulwark_S_Broken = {
			mesh = "rbxassetid://108267929339849",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(8.74, 2.50, 16.49),
		},
		SternPlank_X0_R1_Broken = {
			mesh = "rbxassetid://95545070097313",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(6.05, 6.00, 1.52),
		},
		SternPlank_X0_R2_Broken = {
			mesh = "rbxassetid://135667204266298",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.73, 5.00, 1.52),
		},
		SternPlank_X0_R3_Broken = {
			mesh = "rbxassetid://74313359178338",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.80, 5.00, 1.53),
		},
		SternPlank_X1_R1_Broken = {
			mesh = "rbxassetid://87600054980866",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.71, 6.00, 1.07),
		},
		SternPlank_X1_R2_Broken = {
			mesh = "rbxassetid://139873154727703",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.84, 5.00, 1.07),
		},
		SternPlank_X1_R3_Broken = {
			mesh = "rbxassetid://117143374602781",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.83, 5.00, 1.07),
		},
		SternPlank_X2_R1_Broken = {
			mesh = "rbxassetid://107855095174578",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(6.05, 6.00, 1.53),
		},
		SternPlank_X2_R2_Broken = {
			mesh = "rbxassetid://89115572552054",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.87, 5.00, 1.53),
		},
		SternPlank_X2_R3_Broken = {
			mesh = "rbxassetid://80605863655628",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.87, 5.00, 1.53),
		},
		DeckPlank_C01_J0_Broken = {
			mesh = "rbxassetid://137106277311853",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.16),
		},
		DeckPlank_C01_J1_Broken = {
			mesh = "rbxassetid://89217408071591",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.10),
		},
		DeckPlank_C01_J2_Broken = {
			mesh = "rbxassetid://76098068137947",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C02_J0_Broken = {
			mesh = "rbxassetid://70715688865620",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.39),
		},
		DeckPlank_C02_J1_Broken = {
			mesh = "rbxassetid://91026188753078",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.44),
		},
		DeckPlank_C02_J2_Broken = {
			mesh = "rbxassetid://96114228759317",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.34),
		},
		DeckPlank_C03_J0_Broken = {
			mesh = "rbxassetid://103320868197924",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.19),
		},
		DeckPlank_C03_J1_Broken = {
			mesh = "rbxassetid://101748210099834",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C03_J2_Broken = {
			mesh = "rbxassetid://87492923560035",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.15),
		},
		DeckPlank_C04_J0_Broken = {
			mesh = "rbxassetid://121595971110642",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.15),
		},
		DeckPlank_C04_J1_Broken = {
			mesh = "rbxassetid://100311121323855",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.41),
		},
		DeckPlank_C04_J2_Broken = {
			mesh = "rbxassetid://130165603316089",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.16),
		},
		DeckPlank_C05_J0_Broken = {
			mesh = "rbxassetid://123971321873688",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.17),
		},
		DeckPlank_C05_J1_Broken = {
			mesh = "rbxassetid://126440444957595",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.21),
		},
		DeckPlank_C05_J2_Broken = {
			mesh = "rbxassetid://119340268285429",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.28),
		},
		DeckPlank_C06_J0_Broken = {
			mesh = "rbxassetid://74127484417050",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.01),
		},
		DeckPlank_C06_J1_Broken = {
			mesh = "rbxassetid://116211250722489",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.13),
		},
		DeckPlank_C06_J2_Broken = {
			mesh = "rbxassetid://102442381753850",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.09),
		},
		DeckPlank_C07_J0_Broken = {
			mesh = "rbxassetid://133518599045038",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.34),
		},
		DeckPlank_C07_J1_Broken = {
			mesh = "rbxassetid://102967991400241",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.32),
		},
		DeckPlank_C07_J2_Broken = {
			mesh = "rbxassetid://138393346603571",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C08_J0_Broken = {
			mesh = "rbxassetid://76809500569324",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.24),
		},
		DeckPlank_C08_J1_Broken = {
			mesh = "rbxassetid://137556256814617",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.08),
		},
		DeckPlank_C08_J2_Broken = {
			mesh = "rbxassetid://97814470058438",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.23),
		},
		DeckPlank_C09_J0_Broken = {
			mesh = "rbxassetid://126641700737389",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.00),
		},
		DeckPlank_C09_J1_Broken = {
			mesh = "rbxassetid://134866487238983",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.21),
		},
		DeckPlank_C09_J2_Broken = {
			mesh = "rbxassetid://81509848947585",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.14),
		},
		DeckPlank_C10_J0_Broken = {
			mesh = "rbxassetid://115035978195815",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.21),
		},
		DeckPlank_C10_J1_Broken = {
			mesh = "rbxassetid://89466319547672",
			texture = "rbxassetid://78136345611826",
			size = Vector3.new(5.33, 1.00, 6.43),
		},
		DeckPlank_C10_J2_Broken = {
			mesh = "rbxassetid://74934445592037",
			texture = "rbxassetid://78136345611826",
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
}

return ModelAssets
