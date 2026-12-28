--!nocheck
-- lune run tools/hall/build_grand_hall.luau <in.rbxl> <out.rbxl>
-- Rebuilds the Emperor's Box of a place FILE as one grand hall. Never run it on the live place file in use:
-- it reads one file and writes another.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3, Enum, UDim2 =
	roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum, roblox.UDim2

local FLOOR, CEILING = 61, 95
local HALF, FRONT, BACK = 84, 226, 288
local MARBLE, LIMESTONE, TRAVERTINE =
	Color3.fromRGB(236, 231, 220), Color3.fromRGB(214, 196, 160), Color3.fromRGB(214, 200, 176)
local GOLD, BRONZE, IRON = Color3.fromRGB(212, 175, 55), Color3.fromRGB(150, 104, 50), Color3.fromRGB(45, 45, 50)
local OAK, DARK_WOOD = Color3.fromRGB(120, 84, 48), Color3.fromRGB(70, 46, 26)
local CRIMSON, LINEN, PURPLE = Color3.fromRGB(140, 22, 22), Color3.fromRGB(226, 214, 186), Color3.fromRGB(90, 30, 110)
local PORPHYRY, TERRACOTTA, FIRE =
	Color3.fromRGB(105, 40, 85), Color3.fromRGB(184, 90, 58), Color3.fromRGB(255, 150, 40)
local SKIN = Color3.fromRGB(214, 170, 130)
local M = Enum.Material

local function part(parent, name, size, cf, color, material, class)
	local p = Instance.new(class or "Part")
	p.Name = name
	p.Size = size
	p.CFrame = if typeof(cf) == "Vector3" then CFrame.new(cf) else cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function post(parent, name, at, height, wide, color, material)
	local p = part(
		parent,
		name,
		Vector3.new(height, wide, wide),
		CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function sign(parent, name, size, cf, text, back, ink)
	local board = part(parent, name, size, cf, back, M.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.FontFace = roblox.Font.fromEnum(Enum.Font.Garamond)
	label.TextScaled = true
	label.TextColor3 = ink
	label.Text = text
	label.Parent = gui
	gui.Parent = board
	return board
end

local function brazier(parent, at)
	post(parent, "BrazierStand", at + Vector3.new(0, 2, 0), 4, 0.8, IRON, M.Metal)
	local bowl = post(parent, "BrazierBowl", at + Vector3.new(0, 4.4, 0), 1, 3.4, BRONZE, M.Metal)
	local flame = part(parent, "Flame", Vector3.new(1.6, 1.8, 1.6), at + Vector3.new(0, 5.6, 0), FIRE, M.Neon)
	flame.CanCollide = false
	flame.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = FIRE
	light.Range = 30
	light.Brightness = 1.4
	light.Parent = flame
	local fire = Instance.new("Fire")
	fire.Size = 4
	fire.Heat = 7
	fire.Parent = bowl
end

local function aabb(d)
	local cf, s = d.CFrame, d.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local ex = (math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z) / 2
	local ey = (math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z) / 2
	local ez = (math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z) / 2
	local p = cf.Position
	return p.X - ex, p.X + ex, p.Y - ey, p.Y + ey, p.Z - ez, p.Z + ez
end

local function shift(model, offset)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + offset
		end
	end
end

local function build(game)
	local lobby = game:GetService("Workspace").Lobby
	local col = lobby.Colosseum
	local box = col.ViewerBox
	local boards = col.TopBoards

	-- 1. keep the Emperor, his throne, the guards and the viewer spot; clear the rest of the old box
	local guards = {}
	for _, d in box.ThroneRoom:GetChildren() do
		if d.Name == "PraetorianGuard" then
			d.Parent = box
			table.insert(guards, d)
		end
	end
	local supportTurn
	for _, d in box:GetChildren() do
		if d.Name == "Support" and not supportTurn then
			supportTurn = d.CFrame - d.CFrame.Position
		end
		if d.Name ~= "Emperor" and d.Name ~= "Throne" and d.Name ~= "ViewerSpot" and d.Name ~= "PraetorianGuard" then
			d:Destroy()
		end
	end
	for _, d in col.ShopHall:GetChildren() do
		d:Destroy()
	end

	-- 2. the roof sign goes up, the outside boards move clear of the wider front
	for _, name in { "Sign", "SignBack" } do
		local d = col.Decor:FindFirstChild(name)
		if d then
			d.CFrame = d.CFrame + Vector3.new(0, 16, 0)
		end
	end
	for _, d in boards:GetChildren() do
		if d:IsA("BasePart") then
			if d.Name == "GalleryBoardFinial" then
				d:Destroy()
			elseif
				d.Name == "Board_Wins"
				or d.Name == "Board_Coins"
				or d.Name == "BoardFrame"
				or d.Name == "BoardSupport"
			then
				d.CFrame = d.CFrame + Vector3.new(if d.CFrame.Position.X > 0 then 44 else -44, 0, 6)
			end
		end
	end

	-- 3. cut the stands where the hall goes
	local cut = 0
	for _, name in { "Seats", "Walls", "Decor" } do
		for _, d in col[name]:GetDescendants() do
			if d:IsA("BasePart") then
				local x0, x1, y0, y1, z0, z1 = aabb(d)
				if x1 > -HALF and x0 < HALF and z1 > FRONT and z0 < BACK and y1 > FLOOR - 1.5 and y0 < CEILING + 4 then
					d:Destroy()
					cut += 1
				end
			end
		end
	end

	-- 4. shell
	local hall = Instance.new("Model")
	hall.Name = "GrandHall"
	part(hall, "BoxFloor", Vector3.new(176, 2, 62), Vector3.new(0, FLOOR - 1, 257), MARBLE, M.Marble)
	part(hall, "Podium", Vector3.new(168, FLOOR - 2, 26), Vector3.new(0, (FLOOR - 2) / 2, 275), LIMESTONE, M.Limestone)
	part(hall, "BackMass", Vector3.new(216, 99, 16), Vector3.new(0, 49.5, 296), LIMESTONE, M.Limestone)
	for _, side in { -1, 1 } do
		part(hall, "Pylon", Vector3.new(24, 99, 38), Vector3.new(side * 96, 49.5, 269), LIMESTONE, M.Limestone)
		part(hall, "PylonCap", Vector3.new(26, 2, 40), Vector3.new(side * 96, 100, 269), MARBLE, M.Marble)
		part(
			hall,
			"SideWall",
			Vector3.new(4, CEILING - FLOOR, 24),
			Vector3.new(side * 86, (CEILING + FLOOR) / 2, 238),
			TRAVERTINE,
			M.Limestone
		)
		part(hall, "SideBanner", Vector3.new(0.3, 16, 8), Vector3.new(side * 83.8, 80, 238), CRIMSON, M.Fabric)
		part(hall, "SideBannerTrim", Vector3.new(0.35, 1, 8), Vector3.new(side * 83.8, 72.4, 238), GOLD, M.Fabric)
		for z = 256, 280, 12 do
			part(
				hall,
				"Pilaster",
				Vector3.new(1.2, CEILING - FLOOR, 3),
				Vector3.new(side * 83.4, (CEILING + FLOOR) / 2, z - 2),
				MARBLE,
				M.Marble
			)
		end
	end
	for x = -72, 72, 24 do
		part(
			hall,
			"Pilaster",
			Vector3.new(3, CEILING - FLOOR, 1.2),
			Vector3.new(x, (CEILING + FLOOR) / 2, BACK - 0.6),
			MARBLE,
			M.Marble
		)
	end
	for x = -60, 60, 24 do
		if math.abs(x) > 20 then
			part(hall, "WallBanner", Vector3.new(7, 15, 0.3), Vector3.new(x, 82, BACK - 0.3), CRIMSON, M.Fabric)
			part(hall, "WallBannerTrim", Vector3.new(7, 1, 0.35), Vector3.new(x, 75, BACK - 0.3), GOLD, M.Fabric)
		end
	end
	part(hall, "Ceiling", Vector3.new(184, 4, 86), Vector3.new(0, CEILING + 2, 262), TRAVERTINE, M.Limestone)
	for x = -72, 72, 24 do
		part(hall, "CeilingBeam", Vector3.new(3, 2, 60), Vector3.new(x, CEILING - 1, 258), DARK_WOOD, M.Wood)
	end
	part(hall, "RoofTrim", Vector3.new(186, 1.2, 1.2), Vector3.new(0, CEILING + 3.4, 218.6), GOLD, M.Metal)

	-- 5. open front: columns, low rail, unseen wall above the rail
	part(hall, "Entablature", Vector3.new(176, 4, 6), Vector3.new(0, CEILING - 2, 229), MARBLE, M.Marble)
	part(hall, "Frieze", Vector3.new(176, 1, 6.4), Vector3.new(0, CEILING - 4.4, 229), GOLD, M.Metal)
	local columns = { -82, -60, -36, -12, 12, 36, 60, 82 }
	for _, x in columns do
		post(hall, "Column", Vector3.new(x, FLOOR + 14.5, 229), 26, 5, MARBLE, M.Marble)
		part(hall, "ColumnBase", Vector3.new(6.6, 1.8, 6.6), Vector3.new(x, FLOOR + 0.9, 229), MARBLE, M.Marble)
		part(hall, "ColumnCapital", Vector3.new(6.6, 1.6, 6.6), Vector3.new(x, FLOOR + 28.2, 229), GOLD, M.Metal)
	end
	for i = 1, #columns - 1 do
		local a, b = columns[i] + 3.3, columns[i + 1] - 3.3
		part(hall, "Rail", Vector3.new(b - a, 2.6, 1.2), Vector3.new((a + b) / 2, FLOOR + 1.3, 227.4), MARBLE, M.Marble)
		part(
			hall,
			"RailCap",
			Vector3.new(b - a, 0.5, 1.8),
			Vector3.new((a + b) / 2, FLOOR + 2.85, 227.4),
			GOLD,
			M.Metal
		)
	end
	local unseen = part(
		hall,
		"FrontGlass",
		Vector3.new(176, CEILING - FLOOR - 3, 1),
		Vector3.new(0, (CEILING + FLOOR + 3) / 2, 226.4),
		MARBLE,
		M.SmoothPlastic
	)
	unseen.Transparency = 1
	unseen.CastShadow = false
	for _, side in { -1, 1 } do
		local at = Vector3.new(side * 35, CEILING + 4 + 8, 226.5)
		local wedge = part(
			hall,
			"Pediment",
			Vector3.new(2, 16, 70),
			CFrame.lookAt(at, at + Vector3.new(side, 0, 0)),
			MARBLE,
			M.Marble,
			"WedgePart"
		)
		wedge.Name = if side < 0 then "PedimentLeft" else "PedimentRight"
	end
	sign(
		hall,
		"SPQR",
		Vector3.new(30, 6, 0.4),
		CFrame.lookAt(Vector3.new(0, CEILING + 8, 225.2), Vector3.new(0, CEILING + 8, 0)),
		"S · P · Q · R",
		CRIMSON,
		GOLD
	)
	local orb = part(hall, "EagleOrb", Vector3.new(5, 5, 5), Vector3.new(0, CEILING + 23, 226.5), GOLD, M.Metal)
	orb.Shape = Enum.PartType.Ball
	for _, x in { -78, -50, -20, 20, 50, 78 } do
		for _, z in { 232, 247 } do
			local s = part(
				box,
				"Support",
				Vector3.new(FLOOR - 2, 4, 4),
				(supportTurn or CFrame.Angles(0, 0, math.pi / 2)) + Vector3.new(x, (FLOOR - 2) / 2, z),
				MARBLE,
				M.Marble
			)
			s.Name = "Support"
		end
	end

	-- 6. floor dressing
	local carpet =
		part(hall, "Carpet", Vector3.new(14, 0.12, 15), Vector3.new(0, FLOOR + 0.06, 236.5), PURPLE, M.Fabric)
	carpet.CanCollide = false
	for _, x in { -7.4, 7.4 } do
		part(hall, "CarpetEdge", Vector3.new(0.8, 0.14, 15), Vector3.new(x, FLOOR + 0.07, 236.5), GOLD, M.Fabric).CanCollide =
			false
	end
	part(hall, "FloorBand", Vector3.new(160, 0.1, 2), Vector3.new(0, FLOOR + 0.05, 242), PORPHYRY, M.Marble).CanCollide =
		false
	part(hall, "FloorBand", Vector3.new(160, 0.1, 2), Vector3.new(0, FLOOR + 0.05, 277), PORPHYRY, M.Marble).CanCollide =
		false
	for _, x in { -60, -36, 36, 60 } do
		brazier(hall, Vector3.new(x, FLOOR, 234))
	end
	hall.Parent = box

	-- 7. the Emperor's dais
	local dais = Instance.new("Model")
	dais.Name = "ThroneRoom"
	part(dais, "Step", Vector3.new(40, 2, 30), Vector3.new(0, FLOOR + 1, 259), MARBLE, M.Marble)
	part(dais, "Step", Vector3.new(34, 2, 26), Vector3.new(0, FLOOR + 3, 260), MARBLE, M.Marble)
	part(dais, "Step", Vector3.new(28, 2, 22), Vector3.new(0, FLOOR + 5, 261), PORPHYRY, M.Marble)
	part(dais, "StepTrim", Vector3.new(28.4, 0.4, 22.4), Vector3.new(0, FLOOR + 5.9, 261), GOLD, M.Metal)
	part(dais, "DaisCarpet", Vector3.new(12, 0.12, 20), Vector3.new(0, FLOOR + 6.06, 261), PURPLE, M.Fabric).CanCollide =
		false
	part(dais, "ThroneWall", Vector3.new(26, 27, 2), Vector3.new(0, FLOOR + 19.5, 273.5), MARBLE, M.Marble)
	part(dais, "ThroneCurtain", Vector3.new(20, 23, 0.4), Vector3.new(0, FLOOR + 19, 272.3), PURPLE, M.Fabric)
	local laurel = part(
		dais,
		"Laurel",
		Vector3.new(0.6, 9, 9),
		CFrame.new(0, FLOOR + 26.5, 272) * CFrame.Angles(0, math.pi / 2, 0),
		GOLD,
		M.Metal
	)
	laurel.Shape = Enum.PartType.Cylinder
	part(dais, "Canopy", Vector3.new(28, 1, 14), Vector3.new(0, FLOOR + 27, 266), PURPLE, M.Fabric)
	part(dais, "CanopyTrim", Vector3.new(28.6, 1.4, 0.6), Vector3.new(0, FLOOR + 27, 258.8), GOLD, M.Metal)
	for _, x in { -13, 13 } do
		post(dais, "CanopyPost", Vector3.new(x, FLOOR + 16.2, 259.6), 20.6, 1.2, GOLD, M.Metal)
		brazier(dais, Vector3.new(x * 1.35, FLOOR + 2, 246.5))
	end
	dais.Parent = box
	shift(box.Throne, Vector3.new(0, 6, 7))
	shift(box.Emperor, Vector3.new(0, 6, 7))
	for _, g in guards do
		local x = 0
		for _, d in g:GetDescendants() do
			if d:IsA("BasePart") then
				x = d.CFrame.Position.X
				break
			end
		end
		shift(g, Vector3.new(if x > 0 then 16 else -16, 0, -9))
	end
	box.ViewerSpot.CFrame = CFrame.new(0, FLOOR + 0.5, 235)

	-- 8. open shop on the +X wall; Shop.server finds ShopHall.Fixtures.CounterTop
	local shop = col.ShopHall
	local fix = Instance.new("Model")
	fix.Name = "Fixtures"
	part(fix, "CounterTop", Vector3.new(4.4, 0.8, 30), Vector3.new(71.5, FLOOR + 3.9, 265), OAK, M.WoodPlanks)
	part(fix, "CounterFront", Vector3.new(0.8, 3.5, 30), Vector3.new(69.8, FLOOR + 1.75, 265), DARK_WOOD, M.Wood)
	part(fix, "CounterEnd", Vector3.new(4, 3.5, 0.8), Vector3.new(71.8, FLOOR + 1.75, 250.4), DARK_WOOD, M.Wood)
	part(fix, "CounterEnd", Vector3.new(4, 3.5, 0.8), Vector3.new(71.8, FLOOR + 1.75, 279.6), DARK_WOOD, M.Wood)
	for _, y in { 3.5, 7.5, 11.5 } do
		part(fix, "Shelf", Vector3.new(2.6, 0.5, 26), Vector3.new(82.4, FLOOR + y, 265), OAK, M.WoodPlanks)
	end
	for z = 252, 278, 13 do
		part(fix, "ShelfPost", Vector3.new(2.6, 13, 0.6), Vector3.new(82.4, FLOOR + 6.5, z), DARK_WOOD, M.Wood)
	end
	local wares = { TERRACOTTA, BRONZE, LINEN, GOLD, CRIMSON, TERRACOTTA, IRON, LINEN, BRONZE }
	for i, color in wares do
		local z = 253.5 + (i - 1) * 2.9
		local y = ({ 3.5, 7.5, 11.5 })[(i - 1) % 3 + 1]
		local ware = post(
			fix,
			"Ware",
			Vector3.new(82.3, FLOOR + y + 1.25, z),
			2,
			1.5,
			color,
			if color == GOLD or color == BRONZE or color == IRON then M.Metal else M.Sand
		)
		ware.CanCollide = false
	end
	for i = 0, 5 do
		local stripe = part(
			fix,
			"Awning",
			Vector3.new(15, 0.4, 5.2),
			CFrame.new(76.5, FLOOR + 15.2, 252.4 + i * 5.2) * CFrame.Angles(0, 0, math.rad(14)),
			if i % 2 == 0 then CRIMSON else LINEN,
			M.Fabric
		)
		stripe.CanCollide = false
	end
	for _, z in { 250.4, 279.6 } do
		post(fix, "AwningPost", Vector3.new(69.6, FLOOR + 6.7, z), 13.4, 0.7, BRONZE, M.Metal)
	end
	sign(
		fix,
		"Banner",
		Vector3.new(24, 4, 0.5),
		CFrame.lookAt(Vector3.new(68.9, FLOOR + 17.5, 265), Vector3.new(0, FLOOR + 17.5, 265)),
		"MERCATUS · SHOP",
		CRIMSON,
		GOLD
	)
	for i = 1, 6 do
		local z = 251 + (i - 1) * 5.6
		part(fix, "DisplayPlinth", Vector3.new(3.4, 3, 3.4), Vector3.new(62, FLOOR + 1.5, z), MARBLE, M.Marble)
		part(fix, "DisplayPlinthCap", Vector3.new(3.8, 0.4, 3.8), Vector3.new(62, FLOOR + 3.2, z), GOLD, M.Metal)
		local slot = part(
			fix,
			"DisplaySlot" .. i,
			Vector3.new(1, 1, 1),
			CFrame.lookAt(Vector3.new(62, FLOOR + 5.4, z), Vector3.new(0, FLOOR + 5.4, z)),
			MARBLE,
			M.SmoothPlastic
		)
		slot.Transparency = 1
		slot.CanCollide = false
		slot:SetAttribute("Slot", i)
	end
	local spot = part(
		fix,
		"ShopkeeperSpot",
		Vector3.new(2, 1, 2),
		CFrame.lookAt(Vector3.new(77, FLOOR + 0.5, 265), Vector3.new(0, FLOOR + 0.5, 265)),
		MARBLE,
		M.SmoothPlastic
	)
	spot.Transparency = 1
	spot.CanCollide = false
	local keeper = Instance.new("Model")
	keeper.Name = "Shopkeeper"
	local at = CFrame.lookAt(Vector3.new(77, FLOOR, 265), Vector3.new(0, FLOOR, 265))
	for _, x in { -0.55, 0.55 } do
		part(keeper, "Leg", Vector3.new(1, 2, 1), at * CFrame.new(x, 1, 0), SKIN, M.SmoothPlastic)
		part(
			keeper,
			"Arm",
			Vector3.new(0.9, 2.2, 0.9),
			at * CFrame.new(x * 3, 3.1, -0.3) * CFrame.Angles(math.rad(-25), 0, 0),
			SKIN,
			M.SmoothPlastic
		)
	end
	part(keeper, "Tunic", Vector3.new(2.3, 2.6, 1.3), at * CFrame.new(0, 3.1, 0), LINEN, M.Fabric)
	part(keeper, "Apron", Vector3.new(2, 2.4, 0.2), at * CFrame.new(0, 2.6, -0.7), TERRACOTTA, M.Fabric)
	part(keeper, "Belt", Vector3.new(2.4, 0.4, 1.4), at * CFrame.new(0, 2.4, 0), DARK_WOOD, M.Fabric)
	part(keeper, "Head", Vector3.new(1.5, 1.5, 1.5), at * CFrame.new(0, 5.2, 0), SKIN, M.SmoothPlastic)
	part(keeper, "Hair", Vector3.new(1.6, 0.5, 1.6), at * CFrame.new(0, 6.1, 0.1), DARK_WOOD, M.Fabric)
	part(keeper, "Beard", Vector3.new(1.5, 0.7, 0.4), at * CFrame.new(0, 4.7, -0.7), DARK_WOOD, M.Fabric)
	for _, x in { -0.35, 0.35 } do
		part(keeper, "Eye", Vector3.new(0.22, 0.22, 0.1), at * CFrame.new(x, 5.4, -0.76), IRON, M.SmoothPlastic)
	end
	part(keeper, "CoinPouch", Vector3.new(0.8, 0.9, 0.6), at * CFrame.new(1, 2, -0.8), BRONZE, M.Fabric)
	keeper.Parent = fix
	for _, z in { 247, 283 } do
		post(fix, "Amphora", Vector3.new(80, FLOOR + 2.2, z), 4.4, 2.6, TERRACOTTA, M.Sand)
		post(fix, "Amphora", Vector3.new(77, FLOOR + 1.6, z), 3.2, 2.2, TERRACOTTA, M.Sand)
	end
	local crate = part(fix, "Crate", Vector3.new(4, 3, 4), Vector3.new(66, FLOOR + 1.5, 284), OAK, M.WoodPlanks)
	crate.Name = "Crate"
	fix.Parent = shop

	-- 9. leaderboards on the -X wall (the updater ranks every board in TopBoards that has a Stat)
	local n = 0
	for _, name in { "GalleryBoard_Wins", "GalleryBoard_Coins" } do
		local board = boards:FindFirstChild(name)
		if board then
			local at = Vector3.new(-83.2, FLOOR + 17, 254 + n * 26)
			board.Size = Vector3.new(22, 16, 0.3)
			board.CFrame = CFrame.lookAt(at, at + Vector3.new(1, 0, 0))
			n += 1
		end
	end
	n = 0
	for _, d in boards:GetChildren() do
		if d.Name == "GalleryBoardFrame" then
			local at = Vector3.new(-83.5, FLOOR + 17, 254 + n * 26)
			d.Size = Vector3.new(23.4, 17.4, 0.3)
			d.CFrame = CFrame.lookAt(at, at + Vector3.new(1, 0, 0))
			n += 1
		end
	end
	sign(
		hall,
		"BoardsTitle",
		Vector3.new(30, 3.4, 0.4),
		CFrame.lookAt(Vector3.new(-83.3, FLOOR + 29, 267), Vector3.new(0, FLOOR + 29, 267)),
		"TOP GLADIATORS",
		CRIMSON,
		GOLD
	)

	-- 10. spawn pads along the back wall
	local pads = Instance.new("Model")
	pads.Name = "SpawnPads"
	local first = true
	for _, x in { -21, 21, -35, 35, -49, 49, -63, 63, -77 } do
		local at = Vector3.new(x, FLOOR, 281.5)
		post(pads, "Pedestal", at + Vector3.new(0, 0.8, 0), 1.6, 9, MARBLE, M.Marble)
		post(pads, "PedestalRing", at + Vector3.new(0, 1.5, 0), 0.4, 9.6, GOLD, M.Metal)
		local pad
		if first then
			pad = lobby.LobbySpawn
			first = false
		else
			pad = Instance.new("SpawnLocation")
			pad.Name = "SpawnPad"
			pad.Parent = lobby
		end
		pad.Anchored = true
		pad.Neutral = true
		pad.Duration = 0
		pad.Size = Vector3.new(6, 0.4, 6)
		pad.CFrame = CFrame.new(at + Vector3.new(0, 1.9, 0))
		pad.Color = CRIMSON
		pad.Material = M.Fabric
		pad.Transparency = 0
		pad.TopSurface = Enum.SurfaceType.Smooth
		for _, d in pad:GetChildren() do
			if d:IsA("Decal") then
				d:Destroy()
			end
		end
	end
	pads.Parent = box
	return cut
end

local input, output = process.args[1], process.args[2]
assert(input and output and input ~= output, "usage: build_grand_hall.luau <in.rbxl> <out.rbxl>")
local game = roblox.deserializePlace(fs.readFile(input))
local cut = build(game)
fs.writeFile(output, roblox.serializePlace(game))
print(`grand hall built: {cut} stand parts cut, wrote {output}`)
