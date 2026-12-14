--!strict
-- ShipThemes (ModuleScript inside NavalBattle)
-- One look per fleet: wooden Greek galleys, built from plain parts only (Parts, WedgeParts, balls, cylinders).
-- All four share the same build (painted hull stripe, painted bow eyes, carved stem post, rigged mast with a
-- carved masthead, linen sail with painted bands) and differ in wood tone and one carved ornament each.
-- Everything here is decoration: no collisions, no raycasts, no mass. The hull footprint, seats, cannons,
-- ladders and physics come from Ship.luau and are the same for every ship, so gameplay does not change.
--
-- Local axes (same as Ship.luau): the bow points along -Z, +X is starboard, the deck top is at Y +1.5,
-- the hull sides are at X +-6, the bow tip is at Z -22, the stern post ends at Z +19,
-- the mast stands at Z -2 up to Y +23.5, the yard is at Y +21, the sail hangs at Z -2.6 (Y 12 to 21).

export type Deco = {
	part: (name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?) -> BasePart,
	wedge: (name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?) -> BasePart,
	ball: (name: string, diameter: number, offset: CFrame, color: Color3, material: Enum.Material?) -> BasePart,
	cyl: (name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?) -> BasePart,
	glow: (part: BasePart, color: Color3, range: number) -> (),
	emitter: (offset: CFrame, props: { [string]: any }) -> (),
}

export type Theme = {
	title: string,
	hull: Color3,
	hullMaterial: Enum.Material,
	trim: Color3,
	sail: Color3,
	hideBaseSail: boolean?, -- true if decorate() builds its own sail
	decorate: (d: Deco) -> (),
}

local WOOD = Enum.Material.Wood
local PLANKS = Enum.Material.WoodPlanks
local FABRIC = Enum.Material.Fabric
local METAL = Enum.Material.Metal

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LINEN = rgb(226, 214, 186)
local ROPE = rgb(150, 122, 82)
local BRONZE = rgb(150, 104, 50)
local EYE_WHITE = rgb(232, 226, 210)
local EYE_DARK = rgb(28, 24, 20)
local ACROSS = CFrame.Angles(0, 0, math.pi / 2) -- turns a cylinder upright (axis along Y)

-- a run of straight carved pieces through the given points (curved posts, scrolls, ropes)
local function chain(
	d: Deco,
	name: string,
	points: { Vector3 },
	width: number,
	depth: number,
	color: Color3,
	material: Enum.Material
)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local length = (b - a).Magnitude
		if length > 0.01 then
			-- each piece runs a little long so the joints don't show gaps
			d.part(
				name,
				Vector3.new(width, depth, length + depth * 0.5),
				CFrame.lookAt((a + b) / 2, b),
				color,
				material
			)
		end
	end
end

-- points on a circle in the ship's YZ plane (x fixed), from angle a0 to a1 in degrees
local function arc(x: number, cy: number, cz: number, r: number, a0: number, a1: number, steps: number): { Vector3 }
	local points = {}
	for i = 0, steps do
		local a = math.rad(a0 + (a1 - a0) * i / steps)
		table.insert(points, Vector3.new(x, cy + r * math.sin(a), cz + r * math.cos(a)))
	end
	return points
end

local function rope(d: Deco, from: Vector3, to: Vector3)
	chain(d, "Rope", { from, to }, 0.18, 0.18, ROPE, FABRIC)
end

type Look = {
	wood: Color3, -- hull planks
	dark: Color3, -- carved work, mast fittings
	paint: Color3, -- the fleet colour: hull stripe and sail bands
}

-- the parts every galley shares
local function galley(d: Deco, look: Look)
	-- painted stripe and a heavy wale along both sides, and a painted eye on each side of the bow
	for _, side in ipairs({ -1, 1 }) do
		d.part("PaintStripe", Vector3.new(0.08, 0.55, 30), CFrame.new(side * 6.04, 0.75, 0), look.paint, WOOD)
		d.part("Wale", Vector3.new(0.25, 0.35, 30), CFrame.new(side * 6.1, -0.35, 0), look.dark, WOOD)
		local eye = CFrame.new(side * 6.05, -0.35, -17.3)
		d.cyl("BowEye", Vector3.new(0.08, 1.3, 1.3), eye, EYE_WHITE, WOOD)
		d.cyl("BowEyePupil", Vector3.new(0.1, 0.65, 0.65), eye * CFrame.new(side * 0.03, 0, -0.1), EYE_DARK, WOOD)
	end

	-- carved stem post rising from the bow above the ram
	chain(d, "StemPost", {
		Vector3.new(0, -1.3, -21.3),
		Vector3.new(0, 1.2, -22.1),
		Vector3.new(0, 3, -22.4),
		Vector3.new(0, 4.5, -22.1),
	}, 0.9, 0.9, look.dark, WOOD)

	-- mast fittings: partner block at the deck, carved bands, masthead block, ring and finial
	d.part("MastPartner", Vector3.new(2, 0.8, 2), CFrame.new(0, 1.9, -2), look.dark, WOOD)
	for _, y in ipairs({ 6, 11 }) do
		d.cyl("MastBand", Vector3.new(0.35, 1.45, 1.45), CFrame.new(0, y, -2) * ACROSS, look.dark, WOOD)
	end
	d.part("Masthead", Vector3.new(1.6, 1.4, 1.6), CFrame.new(0, 23.6, -2), look.dark, WOOD)
	d.cyl("MastheadRing", Vector3.new(0.3, 1.9, 1.9), CFrame.new(0, 24.4, -2) * ACROSS, look.wood, WOOD)
	d.ball("MastFinial", 1.1, CFrame.new(0, 25.1, -2), look.dark, WOOD)
	for _, side in ipairs({ -1, 1 }) do
		d.ball("YardEnd", 0.8, CFrame.new(side * 6, 21, -2), look.dark, WOOD)
	end

	-- painted bands across the linen sail, on both faces
	for _, z in ipairs({ -2.78, -2.42 }) do
		d.part("SailBand", Vector3.new(11, 1.1, 0.06), CFrame.new(0, 19.4, z), look.paint, FABRIC)
		d.part("SailBand", Vector3.new(11, 0.5, 0.06), CFrame.new(0, 13.2, z), look.paint, FABRIC)
	end

	-- rigging: forestay to the stem post, two shrouds, two backstays to the stern rails
	local top = Vector3.new(0, 23, -2)
	rope(d, top, Vector3.new(0, 4.4, -22))
	for _, side in ipairs({ -1, 1 }) do
		rope(d, top + Vector3.new(side * 0.6, 0, 0), Vector3.new(side * 5.6, 2.9, -0.5))
		rope(d, top + Vector3.new(side * 0.6, 0, 0.4), Vector3.new(side * 5.6, 3.2, 9))
	end

	-- deck planking over the hull top
	d.part("DeckPlanks", Vector3.new(10.8, 0.06, 22), CFrame.new(0, 1.53, -3), look.wood, PLANKS)
end

local function sternPost(d: Deco, look: Look, lean: number)
	chain(d, "SternPost", {
		Vector3.new(0, -1.3, 18.4),
		Vector3.new(0, 1.2, 19.2),
		Vector3.new(0, 3.6, 19.6),
		Vector3.new(0, 5.6, 19.2 - lean),
	}, 0.8, 0.7, look.dark, WOOD)
end

local Themes: { [string]: Theme } = {}

-- 1. Corcyra: oak hull, blue paint, a fan of carved slats on the stern (aphlaston)
local corcyra: Look = { wood = rgb(124, 88, 54), dark = rgb(84, 56, 32), paint = rgb(45, 90, 170) }
Themes.Corcyra = {
	title = "Corcyra",
	hull = corcyra.wood,
	hullMaterial = WOOD,
	trim = corcyra.dark,
	sail = LINEN,
	decorate = function(d: Deco)
		galley(d, corcyra)
		chain(d, "SternPost", { Vector3.new(0, -1.3, 18.4), Vector3.new(0, 1.8, 19) }, 0.8, 0.7, corcyra.dark, WOOD)
		local base = Vector3.new(0, 1.8, 19)
		for i = -2, 2 do
			local tilt = math.rad(i * 14)
			local tip = base + Vector3.new(math.sin(tilt) * 4.2, math.cos(tilt) * 4.6, 1.2)
			local bend = base + (tip - base) * 0.55 + Vector3.new(0, 0, 0.5)
			chain(d, "Aphlaston", { base, bend, tip }, 0.45, 0.35, corcyra.dark, WOOD)
		end
		d.ball("StemFinial", 0.9, CFrame.new(0, 4.9, -22), corcyra.dark, WOOD)
	end,
}

-- 2. Corinth: walnut hull, red paint, a stern post that curls forward over the helm, a scroll on the bow
local corinth: Look = { wood = rgb(92, 60, 38), dark = rgb(58, 37, 22), paint = rgb(170, 44, 38) }
Themes.Corinth = {
	title = "Corinth",
	hull = corinth.wood,
	hullMaterial = WOOD,
	trim = corinth.dark,
	sail = LINEN,
	decorate = function(d: Deco)
		galley(d, corinth)
		local curl = arc(0, 5.6, 17.2, 3.6, -60, 215, 9)
		table.insert(curl, 1, Vector3.new(0, -1.3, 18.3))
		chain(d, "SternCurl", curl, 0.8, 0.7, corinth.dark, WOOD)
		chain(d, "StemScroll", arc(0, 5.2, -21.4, 0.8, -150, 160, 5), 0.6, 0.45, corinth.dark, WOOD)
	end,
}

-- 3. Athens: light pine hull, ochre paint, a carved wooden owl on the stem post
local athens: Look = { wood = rgb(160, 120, 76), dark = rgb(106, 76, 44), paint = rgb(196, 150, 46) }
Themes.Athens = {
	title = "Athens",
	hull = athens.wood,
	hullMaterial = WOOD,
	trim = athens.dark,
	sail = LINEN,
	decorate = function(d: Deco)
		galley(d, athens)
		local owl = CFrame.new(0, 5.6, -22.1)
		d.ball("OwlBody", 1.5, owl, athens.dark, WOOD)
		d.ball("OwlHead", 1.15, owl * CFrame.new(0, 1.05, -0.1), athens.dark, WOOD)
		for _, side in ipairs({ -1, 1 }) do
			d.wedge(
				"OwlEar",
				Vector3.new(0.25, 0.5, 0.35),
				owl * CFrame.new(side * 0.35, 1.75, -0.1),
				athens.dark,
				WOOD
			)
			d.ball("OwlEye", 0.38, owl * CFrame.new(side * 0.25, 1.15, -0.55), athens.wood, WOOD)
		end
		d.wedge("OwlBeak", Vector3.new(0.18, 0.3, 0.3), owl * CFrame.new(0, 0.9, -0.62), athens.wood, WOOD)
		sternPost(d, athens, 0.4)
	end,
}

-- 4. Sparta: dark hull, green paint, a row of painted wooden shields along both rails
local sparta: Look = { wood = rgb(80, 52, 32), dark = rgb(50, 33, 19), paint = rgb(52, 120, 64) }
Themes.Sparta = {
	title = "Sparta",
	hull = sparta.wood,
	hullMaterial = WOOD,
	trim = sparta.dark,
	sail = LINEN,
	decorate = function(d: Deco)
		galley(d, sparta)
		for _, side in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -13, -7.5, 1, 6.5 }) do
				d.cyl("Shield", Vector3.new(0.25, 2.4, 2.4), CFrame.new(side * 6.15, 2.4, z), sparta.paint, WOOD)
				d.cyl("ShieldBoss", Vector3.new(0.3, 0.7, 0.7), CFrame.new(side * 6.25, 2.4, z), BRONZE, METAL)
			end
		end
		d.part("StemCap", Vector3.new(1.1, 0.5, 1.1), CFrame.new(0, 4.8, -22.1), sparta.dark, WOOD)
		sternPost(d, sparta, 0.6)
	end,
}

return Themes
