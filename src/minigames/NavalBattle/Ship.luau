--!strict
-- Ship (ModuleScript inside NavalBattle)
-- Builds one large war galley in code and sails it round the whirlpool.
--
-- The ship is an unanchored assembly owned by the server, so players standing on the deck ride along:
-- - AlignPosition (Y only) holds it at the water surface, with a small bob. A flooding ship rides lower.
-- - LinearVelocity (flat plane) carries it round the whirlpool on its orbit (angle `theta`, radius `r`).
-- - AlignOrientation points the bow along the orbit and lists the ship toward its holed side.
-- The helmsman does not steer freely: W/S change the speed round the whirlpool, A/D edge the ship away from
-- the centre or in toward it. The whirlpool always pulls inward (`pull`, set by the round loop).
--
-- Local axes: the bow points along -Z, +X is starboard (right). The hull core is 16 x 4 x 60; the lower deck's
-- floor lies on it (top at Y +2.4). The main deck top is at Y +15, so the lower deck has 12 studs of headroom; the
-- quarterdeck (wheel) is at Y +19. The waterline is at Y +0.8.
-- Starboard faces the whirlpool (ships circle with theta rising), so the cannons are on the starboard side only.
--
-- Destructible sections (attribute NavalBreak on the part):
--   "Hull"  side, bow and stern planks in three rows. Row 1 is at the waterline (its top 1.6 studs show above
--           the lower deck's floor), row 2 and 3 wall the lower deck. A cannonball breaks a plank and flies on
--           through the ship (see Combat.luau). A hole in row 1 or 2 lets water in until a crew member patches
--           it from the lower deck (ProximityPrompt).
--   "Rail"  bulwark sections round the main deck and the cabin walls.
--   "Deck"  main deck planks: a broken one drops the crew to the lower deck (ladders lead back up).
--   "Mast"  three hits bring a mast down; each lost mast slows the ship.
--   "Gun"   a hit cannon is wrecked (Cannon.luau).
-- `water` (0 to 100) is how flooded the ship is. At 100 it sinks.

local Debris = game:GetService("Debris")

local Cannon = require(script.Parent.Cannon)
local Flotsam = require(script.Parent.Flotsam)
local NavalAssets = require(script.Parent.NavalAssets)
local ShipThemes = require(script.Parent.ShipThemes)

local Ship = {}

export type Team = { name: string, color: Color3 }

export type Breach = {
	cf: CFrame, -- the lost plank, in hull space
	size: Vector3,
	row: number,
	side: number,
	anchor: BasePart, -- carries the patch prompt and the water spray
}

export type Mast = { post: BasePart, parts: { BasePart }, hp: number, down: boolean }

export type Ship = {
	index: number,
	team: Team,
	model: Model,
	root: BasePart,
	helm: VehicleSeat,
	guns: { Cannon.Gun },
	gunSeats: { Seat }, -- gunSeats[i], barrels[i] and sides[i] belong to guns[i]
	barrels: { BasePart },
	sides: { number },
	masts: { Mast },
	mastsDown: number,
	breakables: { BasePart },
	breaches: { Breach },
	standSpots: { CFrame },
	debris: Instance,
	center: Vector3, -- whirlpool centre (floating wreckage drifts round it)
	water: number,
	speed: number,
	radial: number,
	theta: number,
	r: number,
	rMin: number,
	rMax: number,
	pull: number,
	yaw: number,
	steer: number,
	list: number,
	waterY: number,
	phase: number,
	sinking: boolean,
	sinkStart: number,
	sunk: boolean,
	alignPos: AlignPosition,
	alignOri: AlignOrientation,
	linVel: LinearVelocity,
	hpLabel: TextLabel,
	bilge: BasePart,
	bilgeWeld: Weld,
	nextBilge: number,
	-- set by the round loop: may this player patch a hole on this ship?
	canPatch: ((player: Player, anchor: BasePart) -> boolean)?,
	onPatched: ((player: Player) -> ())?,
	-- set by Bots.luau when a bot steers this ship (used only while no player sits at the helm)
	botThrottle: number?,
	botSteer: number?,
}

Ship.MAX_WATER = 100
Ship.HALF_WIDTH = 9 -- outer hull, studs from the centre line
Ship.DECK_Y = 15 -- main deck top, hull space
Ship.LOWER_Y = 2.4 -- lower deck top, hull space
Ship.BOW_Z = -46
Ship.STERN_Z = 31
Ship.GAP = 25 -- two ships side by side keep their centre lines this far apart (rails about 7 studs apart)

local BASE_SPEED = 13 -- studs per second round the whirlpool with the helm untouched
local SPEED_UP = 7 -- added at full ahead (W)
local SPEED_DOWN = 7 -- taken off at full astern (S)
local ACCEL = 4 -- studs per second per second
local RADIAL_SPEED = 6 -- studs per second toward or away from the whirlpool at full helm
local RADIAL_ACCEL = 5
local MAST_SLOW = 0.3 -- share of speed and helm lost per fallen mast
local FLOOD_SLOW = 0.45 -- share of speed lost when fully flooded
local TRACK_GAIN = 2 -- how hard the ship is pulled back onto its orbit point
local FLOAT_OFFSET = -0.8 -- hull core centre relative to the water surface
local FLOOD_DROP = 5.5 -- studs a fully flooded ship rides lower
local BOB_HEIGHT = 0.3
local BOB_ROLL = math.rad(1.2)
local TURN_LEAN = math.rad(2.5)
local MAX_LIST = math.rad(9)
local SINK_SPEED = 1.9 -- studs per second
local SINK_TIME = 12 -- seconds until a sinking ship is removed
local LEAK_ROW1 = 0.5 -- flooding per second for one open hole at the waterline
local LEAK_ROW2 = 0.13 -- one open hole in the lower deck wall
local LOW_AT = 45 -- above this flooding the row 2 holes are at the waterline too
local LOW_LEAK = 3 -- and leak this many times faster
local HIT_FLOOD = 2 -- flooding added at once by a hull hit
local MAST_HP = 3
local PATCH_HOLD = 2 -- seconds to hold the patch prompt

local WOOD = Color3.fromRGB(110, 74, 42)
local DARK_WOOD = Color3.fromRGB(70, 46, 26)
local TAR = Color3.fromRGB(46, 34, 26)
local HOLD_DARK = Color3.fromRGB(30, 22, 16)
local DECK = Color3.fromRGB(150, 116, 74)
local DECK_STRONG = Color3.fromRGB(124, 94, 60)
local PATCH = Color3.fromRGB(196, 160, 110)
local BRONZE = Color3.fromRGB(176, 120, 52)
local IRON = Color3.fromRGB(50, 50, 55)
local SAILCLOTH = Color3.fromRGB(226, 214, 186)
local ROPE = Color3.fromRGB(150, 122, 82)
local BILGE = Color3.fromRGB(40, 90, 130)
local EYE_WHITE = Color3.fromRGB(232, 226, 210)
local EYE_DARK = Color3.fromRGB(28, 24, 20)

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function outOf(theta: number): Vector3
	return Vector3.new(math.cos(theta), 0, math.sin(theta))
end

local function tangentOf(theta: number): Vector3
	return Vector3.new(-math.sin(theta), 0, math.cos(theta))
end

function Ship.new(
	index: number,
	team: Team,
	center: Vector3,
	theta: number,
	r: number,
	waterY: number,
	parent: Instance,
	debris: Instance
): Ship
	local model = Instance.new("Model")
	model.Name = "Ship_" .. team.name
	model:SetAttribute("NavalShip", index)

	local where = center + outOf(theta) * r
	local yaw = math.pi - theta
	local base = CFrame.new(where.X, waterY + FLOAT_OFFSET, where.Z) * CFrame.Angles(0, yaw, 0)

	local theme = ShipThemes[team.name]
	local hullColor = if theme then theme.hull else WOOD
	local trimColor = if theme then theme.trim else DARK_WOOD
	local paint = team.color:Lerp(Color3.new(0, 0, 0), 0.25)

	-- the hull core: a solid keel block. Nothing breaks it; with a plank gone it shows as the dark inside.
	local root = Instance.new("Part")
	root.Name = "Hull"
	root.Size = Vector3.new(16, 4, 60)
	root.Material = Enum.Material.Wood
	root.Color = HOLD_DARK
	root.CFrame = base
	root.CustomPhysicalProperties = PhysicalProperties.new(2, 0.5, 0.1)
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model
	model.PrimaryPart = root

	local breakables: { BasePart } = {}

	-- adds a part at a local offset, welded to the hull
	local function add(
		className: string,
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		solid: boolean
	): BasePart
		local p = Instance.new(className :: any) :: BasePart
		p.Name = name
		p.Size = size
		p.CFrame = base * offset
		p.Color = color
		p.Material = material
		p.CanCollide = solid
		p.CanTouch = false
		p.CanQuery = solid
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
		return p
	end

	local function cylinder(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		solid: boolean
	): Part
		local p = add("Part", name, size, offset, color, material, solid) :: Part
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	-- a section a cannonball (or the kraken) can break
	local function breakable(p: BasePart, kind: string, row: number, side: number): BasePart
		p:SetAttribute("NavalBreak", kind)
		p:SetAttribute("NavalRow", row)
		p:SetAttribute("NavalSide", side)
		table.insert(breakables, p)
		return p
	end

	-- a wall between two points on the deck plan (x, z), from yMin to yMax
	local function wall(
		name: string,
		a: Vector2,
		b: Vector2,
		yMin: number,
		yMax: number,
		thickness: number,
		color: Color3,
		material: Enum.Material
	): BasePart
		local pa = Vector3.new(a.X, (yMin + yMax) / 2, a.Y)
		local pb = Vector3.new(b.X, (yMin + yMax) / 2, b.Y)
		return add(
			"Part",
			name,
			Vector3.new(thickness, yMax - yMin, (pb - pa).Magnitude),
			CFrame.lookAt((pa + pb) / 2, pb),
			color,
			material,
			true
		)
	end

	-- hull rows: { yMin, yMax, colour }
	local ROWS = {
		{ -2, 4, TAR },
		{ 4, 9, hullColor },
		{ 9, 14, paint },
	}
	local GUN_COLUMNS = { [3] = true, [5] = true, [7] = true }
	local LADDER_COLUMNS = { [1] = true, [8] = true }

	-- ===== the sides: 10 columns of planks, 3 rows, and the bulwark round the main deck =====
	for _, side in ipairs({ -1, 1 }) do
		for col = 1, 10 do
			local z = -33 + 6 * col
			for row, def in ipairs(ROWS) do
				local yMin, yMax = def[1] :: number, def[2] :: number
				breakable(
					add(
						"Part",
						"Plank",
						Vector3.new(1, yMax - yMin, 6),
						CFrame.new(side * 8.5, (yMin + yMax) / 2, z),
						def[3] :: Color3,
						Enum.Material.WoodPlanks,
						true
					),
					"Hull",
					row,
					side
				)
			end
			if GUN_COLUMNS[col] and side == 1 then
				-- a gun port: only a low sill, so the cannon fires over it
				add(
					"Part",
					"PortSill",
					Vector3.new(0.6, 0.6, 6),
					CFrame.new(side * 8.7, Ship.DECK_Y + 0.3, z),
					trimColor,
					Enum.Material.Wood,
					true
				)
			elseif not LADDER_COLUMNS[col] and col <= 8 then
				breakable(
					add(
						"Part",
						"Bulwark",
						Vector3.new(0.6, 2.5, 6),
						CFrame.new(side * 8.7, Ship.DECK_Y + 1.25, z),
						trimColor,
						Enum.Material.Wood,
						true
					),
					"Rail",
					4,
					side
				)
			end
		end
		-- the wale: a heavy dark strake along the side (decoration)
		add(
			"Part",
			"Wale",
			Vector3.new(0.3, 0.5, 60),
			CFrame.new(side * 9.1, 9, 0),
			trimColor,
			Enum.Material.Wood,
			false
		)
	end

	-- ===== the bow: the hull narrows to the stem =====
	for _, side in ipairs({ -1, 1 }) do
		local turn = CFrame.Angles(0, 0, -side * math.pi / 2)
		add(
			"WedgePart",
			"BowCore",
			Vector3.new(4, 8, 16),
			CFrame.new(side * 4, 0, -38) * turn,
			HOLD_DARK,
			Enum.Material.Wood,
			true
		)
		add(
			"WedgePart",
			"BowDeck",
			Vector3.new(1, 8, 16),
			CFrame.new(side * 4, Ship.DECK_Y - 0.5, -38) * turn,
			DECK_STRONG,
			Enum.Material.WoodPlanks,
			true
		)
		local a = Vector2.new(side * 8.5, -30)
		local b = Vector2.new(side * 0.4, -46.4)
		for row, def in ipairs(ROWS) do
			breakable(
				wall(
					"BowPlank",
					a,
					b,
					def[1] :: number,
					def[2] :: number,
					1,
					def[3] :: Color3,
					Enum.Material.WoodPlanks
				),
				"Hull",
				row,
				side
			)
		end
		breakable(
			wall("BowBulwark", a, b, Ship.DECK_Y, Ship.DECK_Y + 2.5, 0.6, trimColor, Enum.Material.Wood),
			"Rail",
			4,
			side
		)
		-- painted eye, as on a Greek galley
		local eye = CFrame.lookAt(Vector3.new(side * 6.4, 11.4, -35), Vector3.new(side * 20, 11.4, -42.4))
			* CFrame.Angles(0, math.pi / 2, 0)
		cylinder("BowEye", Vector3.new(0.12, 2.6, 2.6), eye, EYE_WHITE, Enum.Material.SmoothPlastic, false)
		cylinder(
			"BowEyePupil",
			Vector3.new(0.14, 1.2, 1.2),
			eye * CFrame.new(side * -0.02, 0, 0),
			EYE_DARK,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	add("Part", "Stem", Vector3.new(1.3, 22, 1.3), CFrame.new(0, 9, -46.6), trimColor, Enum.Material.Wood, true)
	add("Part", "Ram", Vector3.new(2.2, 1.4, 7), CFrame.new(0, -0.6, -49), BRONZE, Enum.Material.Metal, true)
	cylinder(
		"Bowsprit",
		Vector3.new(18, 0.9, 0.9),
		CFrame.new(0, 19.5, -52) * CFrame.Angles(math.rad(18), 0, 0) * CFrame.Angles(0, math.pi / 2, 0),
		trimColor,
		Enum.Material.Wood,
		false
	)

	-- ===== the stern: transom, cabin and quarterdeck with the helm =====
	for i = -1, 1 do
		for row, def in ipairs(ROWS) do
			local yMin, yMax = def[1] :: number, def[2] :: number
			breakable(
				add(
					"Part",
					"SternPlank",
					Vector3.new(6, yMax - yMin, 1),
					CFrame.new(i * 6, (yMin + yMax) / 2, 30.5),
					def[3] :: Color3,
					Enum.Material.WoodPlanks,
					true
				),
				"Hull",
				row,
				0
			)
		end
	end
	add(
		"Part",
		"Quarterdeck",
		Vector3.new(18, 1, 10.5),
		CFrame.new(0, 18.5, 25.25),
		DECK_STRONG,
		Enum.Material.WoodPlanks,
		true
	)
	add("Part", "CabinBack", Vector3.new(18, 3, 1), CFrame.new(0, 16.5, 30.5), trimColor, Enum.Material.Wood, true)
	for _, side in ipairs({ -1, 1 }) do
		breakable(
			add(
				"Part",
				"CabinWall",
				Vector3.new(1, 3, 10),
				CFrame.new(side * 8.5, 16.5, 25),
				trimColor,
				Enum.Material.Wood,
				true
			),
			"Rail",
			4,
			side
		)
		breakable(
			add(
				"Part",
				"CabinFront",
				Vector3.new(5.5, 3, 0.8),
				CFrame.new(side * 5.75, 16.5, 20.4),
				trimColor,
				Enum.Material.Wood,
				true
			),
			"Rail",
			4,
			side
		)
		local window = add(
			"Part",
			"CabinWindow",
			Vector3.new(2.2, 1.4, 0.2),
			CFrame.new(side * 4.5, 16.6, 31.05),
			Color3.fromRGB(255, 200, 110),
			Enum.Material.Neon,
			false
		)
		window.CastShadow = false
		add(
			"Part",
			"QuarterRail",
			Vector3.new(0.5, 2.2, 10.5),
			CFrame.new(side * 8.75, 20.1, 25.25),
			trimColor,
			Enum.Material.Wood,
			true
		)
		add(
			"Part",
			"QuarterRail",
			Vector3.new(5.5, 2.2, 0.5),
			CFrame.new(side * 5.75, 20.1, 20.25),
			trimColor,
			Enum.Material.Wood,
			true
		)
		-- stern lanterns
		add(
			"Part",
			"LanternPost",
			Vector3.new(0.3, 2.4, 0.3),
			CFrame.new(side * 8, 22.4, 30.2),
			IRON,
			Enum.Material.Metal,
			false
		)
		local lamp = add(
			"Part",
			"Lantern",
			Vector3.new(1, 1.2, 1),
			CFrame.new(side * 8, 24, 30.2),
			Color3.fromRGB(255, 190, 90),
			Enum.Material.Neon,
			false
		)
		lamp.CastShadow = false
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 180, 90)
		light.Range = 22
		light.Brightness = 1.6
		light.Parent = lamp
	end
	add(
		"Part",
		"QuarterRail",
		Vector3.new(18, 2.2, 0.5),
		CFrame.new(0, 20.1, 30.25),
		trimColor,
		Enum.Material.Wood,
		true
	)
	add("WedgePart", "Stair", Vector3.new(6, 4, 6), CFrame.new(0, 17, 17), DECK_STRONG, Enum.Material.WoodPlanks, true)
	add("Part", "Rudder", Vector3.new(0.6, 7, 3.4), CFrame.new(0, -0.5, 32.6), trimColor, Enum.Material.Wood, false)

	-- the wheel (for show while the ships are on rails; the seat is disabled by the round loop)
	local helm = Instance.new("VehicleSeat")
	helm.Name = "Helm"
	helm.Size = Vector3.new(2, 1, 2)
	helm.CFrame = base * CFrame.new(0, 19.5, 27)
	helm.Color = DARK_WOOD
	helm.Material = Enum.Material.Wood
	helm.MaxSpeed = 0
	helm.Torque = 0
	helm.HeadsUpDisplay = false
	helm.Massless = true
	helm.Parent = model
	local helmWeld = Instance.new("WeldConstraint")
	helmWeld.Part0 = root
	helmWeld.Part1 = helm
	helmWeld.Parent = helm
	add("Part", "WheelPost", Vector3.new(0.7, 2.8, 0.7), CFrame.new(0, 20.4, 24.8), DARK_WOOD, Enum.Material.Wood, true)
	cylinder(
		"Wheel",
		Vector3.new(0.35, 3.4, 3.4),
		CFrame.new(0, 21.9, 24.5) * CFrame.Angles(0, math.pi / 2, 0),
		DARK_WOOD,
		Enum.Material.Wood,
		false
	)
	for _, angle in ipairs({ 0, 45, 90, 135 }) do
		add(
			"Part",
			"WheelSpoke",
			Vector3.new(0.22, 4.2, 0.22),
			CFrame.new(0, 21.9, 24.5) * CFrame.Angles(0, 0, math.rad(angle)),
			BRONZE,
			Enum.Material.Metal,
			false
		)
	end

	-- the lower deck's floor: planks over the keel block, lit by the lanterns, where the crew patches the hull
	add(
		"Part",
		"LowerDeck",
		Vector3.new(16, 0.4, 60),
		CFrame.new(0, Ship.LOWER_Y - 0.2, 0),
		DECK,
		Enum.Material.WoodPlanks,
		true
	)

	-- ===== the main deck: planks that can break, hatches with ladders to the lower deck =====
	local HATCHES = { [1] = true, [4] = true } -- centre plank left out in these columns
	for col = 1, 10 do
		local z = -33 + 6 * col
		for j = -1, 1 do
			if not (j == 0 and HATCHES[col]) then
				-- planks under a mast, a cannon or the stair do not break (what stands on them would hang in the air)
				local strong = (j == 0 and (col == 2 or col == 6 or col == 8 or col == 9 or GUN_COLUMNS[col]))
					or (j ~= 0 and GUN_COLUMNS[col])
				local tile = add(
					"Part",
					"DeckPlank",
					Vector3.new(16 / 3, 1, 6),
					CFrame.new(j * 16 / 3, Ship.DECK_Y - 0.5, z),
					if strong then DECK_STRONG else DECK,
					Enum.Material.WoodPlanks,
					true
				)
				if not strong then
					breakable(tile, "Deck", 5, j)
				end
			end
		end
		if HATCHES[col] then
			local ladder = Instance.new("TrussPart")
			ladder.Name = "HatchLadder"
			ladder.Size = Vector3.new(2, 13, 2)
			ladder.CFrame = base * CFrame.new(0, 8.5, z + 2)
			ladder.Color = DARK_WOOD
			ladder.Material = Enum.Material.Wood
			ladder.Massless = true
			ladder.Parent = model
			local ladderWeld = Instance.new("WeldConstraint")
			ladderWeld.Part0 = root
			ladderWeld.Part1 = ladder
			ladderWeld.Parent = ladder
		end
	end

	-- lanterns under the main deck, so the lower deck (where the holes are patched) is not pitch dark
	for _, z in ipairs({ -22, -3, 15 }) do
		local lamp = add(
			"Part",
			"HoldLantern",
			Vector3.new(0.7, 0.9, 0.7),
			CFrame.new(3.2, 13.3, z),
			Color3.fromRGB(255, 190, 90),
			Enum.Material.Neon,
			false
		)
		lamp.CastShadow = false
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 185, 100)
		glow.Range = 34
		glow.Brightness = 1.8
		glow.Shadows = false
		glow.Parent = lamp
	end

	-- climbable ladders on both sides, from below the waterline to the deck, so swimmers can get back aboard
	for _, side in ipairs({ -1, 1 }) do
		for col in pairs(LADDER_COLUMNS) do
			local ladder = Instance.new("TrussPart")
			ladder.Name = "Ladder"
			ladder.Size = Vector3.new(2, 19, 2)
			ladder.CFrame = base * CFrame.new(side * 10, 6.5, -33 + 6 * col)
			ladder.Color = DARK_WOOD
			ladder.Material = Enum.Material.Wood
			ladder.Massless = true
			ladder.Parent = model
			local ladderWeld = Instance.new("WeldConstraint")
			ladderWeld.Part0 = root
			ladderWeld.Part1 = ladder
			ladderWeld.Parent = ladder
		end
	end

	-- ===== masts, yards and sails =====
	local masts: { Mast } = {}
	local function mast(z: number, top: number, lowerWidth: number)
		local parts: { BasePart } = {}
		local post = cylinder(
			"Mast",
			Vector3.new(top - 2, 1.7, 1.7),
			CFrame.new(0, (top + 2) / 2, z) * UPRIGHT,
			DARK_WOOD,
			Enum.Material.Wood,
			true
		)
		post:SetAttribute("NavalBreak", "Mast")
		post:SetAttribute("NavalMast", #masts + 1)
		local function piece(p: BasePart)
			table.insert(parts, p)
		end
		piece(post)
		local lowerYard = top - 13
		piece(
			add(
				"Part",
				"Yard",
				Vector3.new(lowerWidth + 2, 0.7, 0.7),
				CFrame.new(0, lowerYard, z - 1),
				DARK_WOOD,
				Enum.Material.Wood,
				false
			)
		)
		piece(
			add(
				"Part",
				"Yard",
				Vector3.new(lowerWidth - 4, 0.6, 0.6),
				CFrame.new(0, top - 3, z - 1),
				DARK_WOOD,
				Enum.Material.Wood,
				false
			)
		)
		local sailColor = if theme then theme.sail else SAILCLOTH
		piece(
			add(
				"Part",
				"Sail",
				Vector3.new(lowerWidth, 12.5, 0.3),
				CFrame.new(0, lowerYard - 6.4, z - 1.3),
				sailColor,
				Enum.Material.Fabric,
				false
			)
		)
		piece(
			add(
				"Part",
				"Sail",
				Vector3.new(lowerWidth - 5.5, 8.6, 0.3),
				CFrame.new(0, top - 7.5, z - 1.3),
				sailColor,
				Enum.Material.Fabric,
				false
			)
		)
		-- painted bands in the fleet colour (a little thicker than the sail, so they show on both faces)
		piece(
			add(
				"Part",
				"SailBand",
				Vector3.new(lowerWidth, 2, 0.38),
				CFrame.new(0, lowerYard - 3.4, z - 1.3),
				team.color,
				Enum.Material.Fabric,
				false
			)
		)
		piece(
			add(
				"Part",
				"SailBand",
				Vector3.new(lowerWidth, 1, 0.38),
				CFrame.new(0, lowerYard - 10.4, z - 1.3),
				team.color,
				Enum.Material.Fabric,
				false
			)
		)
		piece(
			add(
				"Part",
				"SailBand",
				Vector3.new(lowerWidth - 5.5, 1.4, 0.38),
				CFrame.new(0, top - 6, z - 1.3),
				team.color,
				Enum.Material.Fabric,
				false
			)
		)
		piece(
			cylinder(
				"CrowsNest",
				Vector3.new(0.6, 5, 5),
				CFrame.new(0, lowerYard + 3, z) * UPRIGHT,
				DARK_WOOD,
				Enum.Material.Wood,
				false
			)
		)
		piece(
			add(
				"Part",
				"Pennant",
				Vector3.new(0.15, 2, 5),
				CFrame.new(0, top - 1.2, z + 3.2),
				team.color,
				Enum.Material.Fabric,
				false
			)
		)
		for _, side in ipairs({ -1, 1 }) do
			for _, dz in ipairs({ 2.5, 5 }) do
				local from = Vector3.new(side * 8.6, Ship.DECK_Y + 2.4, z + dz)
				local to = Vector3.new(side * 0.5, lowerYard + 2.6, z)
				piece(
					add(
						"Part",
						"Shroud",
						Vector3.new(0.18, 0.18, (to - from).Magnitude),
						CFrame.lookAt((from + to) / 2, to),
						ROPE,
						Enum.Material.Fabric,
						false
					)
				)
			end
		end
		table.insert(masts, { post = post, parts = parts, hp = MAST_HP, down = false })
	end
	mast(0, 50, 19) -- main mast
	mast(-21, 44, 16) -- fore mast

	-- ===== cannons: three on the main deck, all to starboard (the side that faces the whirlpool and the enemy) =====
	local guns: { Cannon.Gun } = {}
	local gunSeats: { Seat } = {}
	local barrels: { BasePart } = {}
	local sides: { number } = {}
	for _, z in ipairs({ -15, -3, 9 }) do
		for _, side in ipairs({ 1 }) do
			local mount = CFrame.new(side * 5, Ship.DECK_Y, z) * CFrame.Angles(0, -side * math.pi / 2, 0)
			local gun = Cannon.build(#guns + 1, side, mount, root, base, model)
			table.insert(guns, gun)
			table.insert(gunSeats, gun.seat)
			table.insert(barrels, gun.pivot)
			table.insert(sides, side)
		end
	end

	-- water in the lower deck (grows with the flooding)
	local bilge = Instance.new("Part")
	bilge.Name = "BilgeWater"
	bilge.Size = Vector3.new(15.8, 0.2, 59.6)
	bilge.CFrame = base * CFrame.new(0, Ship.LOWER_Y + 0.1, 0)
	bilge.Color = BILGE
	bilge.Material = Enum.Material.Glass
	bilge.Transparency = 1
	bilge.CanCollide = false
	bilge.CanTouch = false
	bilge.CanQuery = false
	bilge.Massless = true
	bilge.CastShadow = false
	bilge.Parent = model
	local bilgeWeld = Instance.new("Weld")
	bilgeWeld.Part0 = root
	bilgeWeld.Part1 = bilge
	bilgeWeld.C0 = CFrame.new(0, Ship.LOWER_Y + 0.1, 0)
	bilgeWeld.Parent = bilge

	-- name and hull state above the ship
	local board = Instance.new("BillboardGui")
	board.Name = "ShipBoard"
	board.Size = UDim2.fromOffset(190, 44)
	board.StudsOffset = Vector3.new(0, 58, 0)
	board.MaxDistance = 600
	board.AlwaysOnTop = true
	board.Adornee = root
	board.Parent = root
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.TextColor3 = team.color
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = board

	-- physics: float, move and turn
	local attachment = Instance.new("Attachment")
	attachment.Name = "ShipAttachment"
	attachment.Parent = root

	local alignPos = Instance.new("AlignPosition")
	alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
	alignPos.Attachment0 = attachment
	alignPos.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	alignPos.ForceRelativeTo = Enum.ActuatorRelativeTo.World
	alignPos.Responsiveness = 20
	alignPos.Position = base.Position
	alignPos.Parent = root

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.Attachment0 = attachment
	alignOri.Responsiveness = 12
	alignOri.CFrame = base - base.Position
	alignOri.Parent = root

	local linVel = Instance.new("LinearVelocity")
	linVel.Attachment0 = attachment
	linVel.RelativeTo = Enum.ActuatorRelativeTo.World
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	linVel.PrimaryTangentAxis = Vector3.xAxis
	linVel.SecondaryTangentAxis = Vector3.zAxis
	linVel.PlaneVelocity = Vector2.zero
	linVel.Parent = root

	model.Parent = parent

	local mass = root.AssemblyMass
	alignPos.MaxAxesForce = Vector3.new(0, (mass + 400) * workspace.Gravity * 6, 0)
	alignOri.MaxTorque = mass * 12000
	linVel.MaxForce = mass * 150 -- strong enough to push through terrain water drag
	pcall(function()
		root:SetNetworkOwner(nil)
	end)

	local ship: Ship = {
		index = index,
		team = team,
		model = model,
		root = root,
		helm = helm,
		guns = guns,
		gunSeats = gunSeats,
		barrels = barrels,
		sides = sides,
		masts = masts,
		mastsDown = 0,
		breakables = breakables,
		breaches = {},
		-- where crew without a station start: along the middle of the main deck
		standSpots = {
			-- between the cannons, clear of the gun seats and the hatches
			CFrame.new(-5, 18, 3),
			CFrame.new(-5, 18, -21),
			CFrame.new(-5, 18, 15),
			CFrame.new(-5, 18, -9),
			CFrame.new(-5, 18, -15),
			CFrame.new(-5, 18, 9),
		},
		debris = debris,
		center = center,
		water = 0,
		speed = 0,
		radial = 0,
		theta = theta,
		r = r,
		rMin = r,
		rMax = r,
		pull = 0,
		yaw = yaw,
		steer = 0,
		list = 0,
		waterY = waterY,
		phase = index * 1.7,
		sinking = false,
		sinkStart = 0,
		sunk = false,
		alignPos = alignPos,
		alignOri = alignOri,
		linVel = linVel,
		hpLabel = label,
		bilge = bilge,
		bilgeWeld = bilgeWeld,
		nextBilge = 0,
		canPatch = nil,
		onPatched = nil,
		botThrottle = nil,
		botSteer = nil,
	}
	for _, gun in ipairs(guns) do
		Cannon.pose(gun)
		Cannon.setLoaded(gun, true)
	end
	NavalAssets.dressShip(ship.model, ship.root, team.name)
	NavalAssets.dressMasts(ship.masts, ship.root)
	Flotsam.markShip(ship.model)
	Ship.updateLabel(ship)
	return ship
end

function Ship.updateLabel(ship: Ship)
	if ship.sinking then
		ship.hpLabel.Text = ship.team.name .. ": SINKING"
	else
		ship.hpLabel.Text = string.format(
			"%s  hull %d%%%s",
			ship.team.name,
			math.max(0, math.ceil(Ship.MAX_WATER - ship.water)),
			if #ship.breaches > 0 then string.format("  (%d holes)", #ship.breaches) else ""
		)
	end
end

-- frees everyone sitting on the ship (a seated character is welded to the ship)
function Ship.unseatAll(ship: Ship)
	local seats: { BasePart } = { ship.helm }
	for _, gun in ipairs(ship.guns) do
		if not gun.destroyed then
			table.insert(seats, gun.seat)
		end
	end
	for _, seat in ipairs(seats) do
		local occupant = (seat :: any).Occupant :: Humanoid?
		if occupant then
			occupant.Sit = false
		end
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
end

local function startSinking(ship: Ship)
	if ship.sinking then
		return
	end
	ship.water = Ship.MAX_WATER
	ship.sinking = true
	ship.sinkStart = os.clock()
	Ship.unseatAll(ship)
	Ship.updateLabel(ship)
end

-- adds flooding; returns true if this sank the ship
function Ship.flood(ship: Ship, amount: number): boolean
	if ship.sinking or amount <= 0 then
		return false
	end
	ship.water += amount
	if ship.water >= Ship.MAX_WATER then
		startSinking(ship)
		return true
	end
	Ship.updateLabel(ship)
	return false
end

-- a broken section flies off as wreckage
local function shatter(ship: Ship, part: BasePart, impulse: Vector3)
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("WeldConstraint") or child:IsA("Weld") then
			child:Destroy()
		end
	end
	part:SetAttribute("NavalWasBreak", part:GetAttribute("NavalBreak"))
	part:SetAttribute("NavalBreak", nil)
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = false
	part.Parent = ship.debris
	local rng = Random.new()
	part.AssemblyLinearVelocity = impulse
		+ Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(4, 14), rng:NextNumber(-6, 6))
	part.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-7, 7), rng:NextNumber(-7, 7))
	-- with the Naval meshes imported, the plank becomes floating debris pieces; without them the part itself floats
	if NavalAssets.spawnDebris(part, ship.debris, ship.index, ship.center, ship.waterY, impulse) then
		part:Destroy()
		return
	end
	if math.max(part.Size.X, part.Size.Y, part.Size.Z) < 1.5 then
		Debris:AddItem(part, 3) -- tiny bits just fly off
		return
	end
	Flotsam.add(part, ship.index, ship.center, ship.waterY)
end

local function removeBreach(ship: Ship, breach: Breach)
	local i = table.find(ship.breaches, breach)
	if i then
		table.remove(ship.breaches, i)
	end
	breach.anchor:Destroy()
end

-- nails a new plank over a hole
function Ship.patch(ship: Ship, breach: Breach)
	if ship.sinking or not table.find(ship.breaches, breach) then
		return
	end
	removeBreach(ship, breach)
	local p = Instance.new("Part")
	p.Name = "Patch"
	p.Size = breach.size
	p.CFrame = ship.root.CFrame * breach.cf
	p.Color = PATCH
	p.Material = Enum.Material.WoodPlanks
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("NavalBreak", "Hull")
	p:SetAttribute("NavalRow", breach.row)
	p:SetAttribute("NavalSide", breach.side)
	p.Parent = ship.model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = ship.root
	weld.Part1 = p
	weld.Parent = p
	table.insert(ship.breakables, p)
	Ship.updateLabel(ship)
end

-- a hole in the hull: water sprays in, and the crew can patch it from the lower deck
local function addBreach(ship: Ship, part: BasePart, row: number, side: number)
	local cf = ship.root.CFrame:ToObjectSpace(part.CFrame)
	local p = cf.Position
	local toward = Vector3.new(0, p.Y, math.clamp(p.Z, -34, 26))
	local inward = toward - p
	inward = if inward.Magnitude > 0.1 then inward.Unit else Vector3.zAxis
	local at = Vector3.new(p.X, math.max(p.Y, Ship.LOWER_Y + 1.4), p.Z) + inward * 1.7

	local anchor = Instance.new("Part")
	anchor.Name = "Breach"
	anchor.Size = Vector3.one
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Massless = true
	anchor.CFrame = ship.root.CFrame * CFrame.lookAt(at, at + inward)
	anchor.Parent = ship.model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = ship.root
	weld.Part1 = anchor
	weld.Parent = anchor

	local spray = Instance.new("ParticleEmitter")
	spray.Name = "Spray"
	spray.Color = ColorSequence.new(Color3.fromRGB(200, 230, 255))
	spray.Size = NumberSequence.new(0.5, 1.4)
	spray.Transparency = NumberSequence.new(0.25, 1)
	spray.Lifetime = NumberRange.new(0.4, 0.8)
	spray.Speed = NumberRange.new(6, 11)
	spray.SpreadAngle = Vector2.new(18, 18)
	spray.Acceleration = Vector3.new(0, -30, 0)
	spray.EmissionDirection = Enum.NormalId.Front
	spray.Rate = if row == 1 then 30 else 10
	spray.Parent = anchor

	local breach: Breach = { cf = cf, size = part.Size, row = row, side = side, anchor = anchor }

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PatchPrompt"
	prompt.ActionText = "Patch the hole"
	prompt.ObjectText = if row == 1 then "Leak at the waterline" else "Hull breach"
	prompt.HoldDuration = PATCH_HOLD
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt:SetAttribute("NavalShip", ship.index)
	prompt:SetAttribute("NavalFor", "Patch")
	prompt.Parent = anchor
	prompt.Triggered:Connect(function(player: Player)
		if ship.canPatch and ship.canPatch(player, anchor) then
			Ship.patch(ship, breach)
			if ship.onPatched then
				ship.onPatched(player)
			end
		end
	end)

	table.insert(ship.breaches, breach)
end

local function breakSection(ship: Ship, part: BasePart, impulse: Vector3)
	local kind = part:GetAttribute("NavalBreak")
	local row = part:GetAttribute("NavalRow")
	local side = part:GetAttribute("NavalSide")
	local i = table.find(ship.breakables, part)
	if i then
		table.remove(ship.breakables, i)
	end
	if kind == "Hull" and type(row) == "number" and row <= 2 then
		addBreach(ship, part, row, if type(side) == "number" then side else 0)
	end
	shatter(ship, part, impulse)
end

local function fellMast(ship: Ship, mast: Mast, dir: Vector3)
	mast.down = true
	ship.mastsDown += 1
	local wreck = Instance.new("Model")
	wreck.Name = "FallenMast"
	local post = mast.post
	for _, p in ipairs(mast.parts) do
		for _, child in ipairs(p:GetChildren()) do
			if child:IsA("WeldConstraint") then
				child:Destroy()
			end
		end
		p:SetAttribute("NavalBreak", nil)
		p.CanCollide = false
		p.CanQuery = false
		p.Parent = wreck
		if p ~= post then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = post
			weld.Part1 = p
			weld.Parent = p
		end
	end
	post.Massless = false
	wreck.PrimaryPart = post -- so GetPivot follows the falling mast (Flotsam moves it by its pivot)
	wreck.Parent = ship.debris
	local flat = Vector3.new(dir.X, 0, dir.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
	post.AssemblyLinearVelocity = ship.root.AssemblyLinearVelocity + flat * 5
	post.AssemblyAngularVelocity = Vector3.new(0, 1, 0):Cross(flat) * 0.9 -- topples the way the shot was going
	-- once it has toppled into the sea, the mast floats with the rest of the wreckage
	task.delay(2.5, function()
		if wreck.Parent then
			Flotsam.add(wreck, ship.index, ship.center, ship.waterY)
		end
	end)
end

-- A cannonball hit `part` of this ship. Returns what happened:
--   "pierce"  a section broke and the ball flies on
--   "gun"     a cannon was wrecked
--   "mast"    a mast came down
--   "sunk"    the hit sank the ship
--   "stop"    the ball stopped (hull core, mast still standing, anything that does not break)
function Ship.hitPart(ship: Ship, part: BasePart, velocity: Vector3): string
	if ship.sinking or ship.sunk then
		return "stop"
	end
	local kind = part:GetAttribute("NavalBreak")
	local dir = if velocity.Magnitude > 0.01 then velocity.Unit else Vector3.yAxis
	if kind == "Gun" then
		local gunModel = part.Parent
		local gunIndex = gunModel and gunModel:GetAttribute("NavalGunIndex")
		local gun = if type(gunIndex) == "number" then ship.guns[gunIndex] else nil
		if gun and not gun.destroyed then
			Cannon.destroy(gun, dir * 18, ship.debris)
			return if Ship.flood(ship, HIT_FLOOD) then "sunk" else "gun"
		end
		return "stop"
	elseif kind == "Mast" then
		local mastIndex = part:GetAttribute("NavalMast")
		local mast = if type(mastIndex) == "number" then ship.masts[mastIndex] else nil
		if mast and not mast.down then
			mast.hp -= 1
			if mast.hp <= 0 then
				fellMast(ship, mast, dir)
				return "mast"
			end
		end
		return "stop"
	elseif kind == "Hull" or kind == "Rail" or kind == "Deck" then
		breakSection(ship, part, dir * 22)
		if kind == "Hull" and Ship.flood(ship, HIT_FLOOD) then
			return "sunk"
		end
		Ship.updateLabel(ship)
		return "pierce"
	end
	return if Ship.flood(ship, HIT_FLOOD * 0.5) then "sunk" else "stop"
end

-- The kraken brings an arm down across the deck at hull-space z: the bulwarks and deck planks there break.
function Ship.smash(ship: Ship, z: number): boolean
	if ship.sinking or ship.sunk then
		return false
	end
	local rootCf = ship.root.CFrame
	for _, part in ipairs(table.clone(ship.breakables)) do
		local kind = part:GetAttribute("NavalBreak")
		if part.Parent == ship.model and (kind == "Rail" or kind == "Deck") then
			local p = rootCf:PointToObjectSpace(part.Position)
			if math.abs(p.Z - z) < 3.5 and (kind == "Rail" or math.abs(p.X) > 2) then
				breakSection(ship, part, Vector3.new(0, -14, 0))
			end
		end
	end
	return Ship.flood(ship, 5)
end

-- true if a world point is inside the ship's hull or on its decks (so not "in the water")
function Ship.contains(ship: Ship, point: Vector3): boolean
	if ship.sunk or not ship.root.Parent then
		return false
	end
	local p = ship.root.CFrame:PointToObjectSpace(point)
	return math.abs(p.X) <= Ship.HALF_WIDTH + 0.3
		and p.Z >= Ship.BOW_Z
		and p.Z <= Ship.STERN_Z
		and p.Y >= -2.5
		and p.Y <= 27
end

-- two ships side by side never close to less than GAP between their centre lines
function Ship.separate(a: Ship, b: Ship)
	if a.sunk or b.sunk or a.sinking or b.sinking then
		return
	end
	local dTheta = (a.theta - b.theta + math.pi) % (2 * math.pi) - math.pi
	local arc = math.abs(dTheta) * (a.r + b.r) / 2
	local gap = math.abs(a.r - b.r)
	if arc > 74 or gap >= Ship.GAP then
		return
	end
	local outer, inner = a, b
	if b.r > a.r or (b.r == a.r and b.index > a.index) then
		outer, inner = b, a
	end
	local push = (Ship.GAP - gap) / 2
	local newOuter = math.min(outer.rMax, outer.r + push)
	local newInner = math.max(inner.rMin, inner.r - (Ship.GAP - gap - (newOuter - outer.r)))
	newOuter = math.min(outer.rMax, math.max(newOuter, newInner + Ship.GAP))
	outer.r, inner.r = newOuter, newInner
	outer.radial = math.max(outer.radial, 0)
	inner.radial = math.min(inner.radial, 0)
end

local function updateBilge(ship: Ship)
	local share = math.clamp(ship.water / Ship.MAX_WATER, 0, 1)
	if share < 0.04 then
		ship.bilge.Transparency = 1
		return
	end
	local height = 0.2 + share * 5.6
	ship.bilge.Transparency = 0.35
	ship.bilge.Size = Vector3.new(15.8, height, 59.6)
	ship.bilgeWeld.C0 = CFrame.new(0, Ship.LOWER_Y + height / 2, 0)
end

-- called every frame by the round loop
function Ship.step(ship: Ship, dt: number, now: number, center: Vector3, locked: boolean)
	if ship.sunk or not ship.root.Parent then
		return
	end

	local out = outOf(ship.theta)
	local tangent = tangentOf(ship.theta)

	if ship.sinking then
		-- going down: the whirlpool drags the wreck inward, stern first
		local t = now - ship.sinkStart
		ship.speed = math.max(0, ship.speed - 3 * dt)
		ship.r = math.max(30, ship.r - 5 * dt)
		ship.theta += ship.speed / ship.r * dt
		local want = center + out * ship.r
		local pos = ship.root.Position
		local velocity = tangent * ship.speed - out * 5 + Vector3.new(want.X - pos.X, 0, want.Z - pos.Z)
		ship.linVel.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
		ship.alignPos.Position = Vector3.new(0, ship.waterY + FLOAT_OFFSET - FLOOD_DROP - t * SINK_SPEED, 0)
		ship.alignOri.CFrame = CFrame.Angles(0, ship.yaw, 0)
			* CFrame.Angles(math.rad(math.min(t * 4, 32)), 0, ship.list + math.rad(math.min(t * 2.5, 14)))
		if t > SINK_TIME then
			ship.sunk = true
			ship.model:Destroy()
		end
		return
	end

	-- flooding through open holes
	local leak, lean = 0, 0
	local low = if ship.water > LOW_AT then LOW_LEAK else 1
	for _, breach in ipairs(ship.breaches) do
		local rate = if breach.row == 1 then LEAK_ROW1 else LEAK_ROW2 * low
		leak += rate
		lean += rate * breach.side
	end
	if leak > 0 and not locked then
		ship.water += leak * dt
		if ship.water >= Ship.MAX_WATER then
			startSinking(ship)
			return
		end
	end
	-- +X is starboard: holes to starboard roll the ship that way (a negative roll about Z)
	local listGoal = math.clamp(-lean * math.rad(5), -MAX_LIST, MAX_LIST) * (0.4 + 0.6 * ship.water / Ship.MAX_WATER)
	ship.list += math.clamp(listGoal - ship.list, -math.rad(2) * dt, math.rad(2) * dt)
	if now >= ship.nextBilge then
		ship.nextBilge = now + 0.25
		updateBilge(ship)
		Ship.updateLabel(ship)
	end

	local throttle, steer = 0, 0
	-- a helmsman who touches the controls has the ship; an idle one leaves it to the autopilot (if there is one)
	local manned = ship.helm.Occupant ~= nil
		and (ship.botThrottle == nil or ship.helm.ThrottleFloat ~= 0 or ship.helm.SteerFloat ~= 0)
	if not locked and manned then
		throttle = ship.helm.ThrottleFloat
		steer = ship.helm.SteerFloat
	elseif not locked and ship.botThrottle then
		throttle = ship.botThrottle :: number
		steer = ship.botSteer or 0
	end

	local rig = math.max(0.25, 1 - MAST_SLOW * ship.mastsDown)
	local heavy = 1 - FLOOD_SLOW * ship.water / Ship.MAX_WATER
	local target = if locked
		then 0
		else (BASE_SPEED + (if throttle >= 0 then throttle * SPEED_UP else throttle * SPEED_DOWN)) * rig * heavy
	ship.speed += math.clamp(target - ship.speed, -ACCEL * dt, ACCEL * dt)
	-- steering right (toward starboard) turns in toward the whirlpool
	local radialGoal = if locked then 0 else -steer * RADIAL_SPEED * rig - ship.pull
	ship.radial += math.clamp(radialGoal - ship.radial, -RADIAL_ACCEL * dt, RADIAL_ACCEL * dt)
	local newR = math.clamp(ship.r + ship.radial * dt, ship.rMin, ship.rMax)
	if newR == ship.rMin then
		ship.radial = math.max(ship.radial, 0)
	elseif newR == ship.rMax then
		ship.radial = math.min(ship.radial, 0)
	end
	ship.r = newR
	ship.theta += ship.speed / ship.r * dt
	ship.steer = steer

	out = outOf(ship.theta)
	tangent = tangentOf(ship.theta)
	local want = center + out * ship.r
	local pos = ship.root.Position
	local err = Vector3.new(want.X - pos.X, 0, want.Z - pos.Z)
	if err.Magnitude > 15 then
		err = err.Unit * 15
	end
	local course = tangent * ship.speed + out * ship.radial
	local velocity = course + err * TRACK_GAIN
	ship.linVel.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	if course.Magnitude > 0.5 then
		local wantYaw = math.atan2(-course.X, -course.Z)
		local diff = (wantYaw - ship.yaw + math.pi) % (2 * math.pi) - math.pi
		ship.yaw += math.clamp(diff, -math.rad(40) * dt, math.rad(40) * dt)
	else
		ship.yaw = math.pi - ship.theta
	end

	local bob = math.sin(now * 1.3 + ship.phase)
	local drop = FLOOD_DROP * ship.water / Ship.MAX_WATER
	ship.alignPos.Position = Vector3.new(0, ship.waterY + FLOAT_OFFSET - drop + bob * BOB_HEIGHT, 0)
	ship.alignOri.CFrame = CFrame.Angles(0, ship.yaw, 0)
		* CFrame.Angles(
			math.cos(now * 1.1 + ship.phase) * BOB_ROLL * 0.5,
			0,
			bob * BOB_ROLL + steer * TURN_LEAN + ship.list
		)

	-- the helm seat may hand physics to the helmsman's client; keep the server in charge
	pcall(function()
		if ship.root:GetNetworkOwner() ~= nil then
			ship.root:SetNetworkOwner(nil)
		end
	end)
end

-- the ship's velocity over the water (for bot gunners leading their shots)
function Ship.velocity(ship: Ship): Vector3
	return tangentOf(ship.theta) * ship.speed + outOf(ship.theta) * ship.radial
end

function Ship.destroy(ship: Ship)
	Ship.unseatAll(ship)
	ship.sunk = true
	ship.model:Destroy()
end

return Ship
