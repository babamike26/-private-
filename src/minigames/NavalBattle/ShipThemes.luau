--!strict
-- ShipThemes (ModuleScript inside NavalBattle)
-- One mythic look per fleet, built from plain parts only (Parts, WedgeParts, balls, cylinders).
-- Everything here is decoration: no collisions, no raycasts, no mass. The hull footprint, seats, cannons,
-- ladders and physics come from Ship.luau and are the same for every ship, so gameplay does not change.
--
-- Local axes (same as Ship.luau): the bow points along -Z, +X is starboard, the deck top is at Y +1.5,
-- the bow tip is at Z -22, the stern post ends at Z +19, the mast stands at Z -2 up to Y +23.5.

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

local NEON = Enum.Material.Neon
local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local FABRIC = Enum.Material.Fabric

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Y_90 = CFrame.Angles(0, math.pi / 2, 0)

-- a serpent neck and head rising over the bow: shared by the Leviathan and the Hydra
local function serpentHead(d: Deco, x: number, lean: number, scale: number, skin: Color3, eye: Color3, jawOpen: number)
	local function at(px: number, py: number, pz: number): CFrame
		return CFrame.new(x + px + lean * (-pz - 19) * 0.25, py, pz)
	end
	d.ball("SerpentNeck", 3 * scale, at(0, 2.8, -20.5), skin)
	d.ball("SerpentNeck", 2.6 * scale, at(0, 4.6 * scale + 0.6, -22.3), skin)
	d.ball("SerpentNeck", 2.2 * scale, at(0, 6 * scale + 0.8, -23.8), skin)
	local head = at(0, 7 * scale + 1, -25.5)
	d.part("SerpentHead", Vector3.new(2.4, 1.6, 3.6) * scale, head, skin)
	d.wedge(
		"SerpentJaw",
		Vector3.new(2.3, 0.8, 3) * scale,
		head * CFrame.new(0, 0.6 * scale, -2.6 * scale) * CFrame.Angles(-jawOpen, 0, 0),
		skin
	)
	d.wedge(
		"SerpentJaw",
		Vector3.new(2.1, 0.6, 2.8) * scale,
		head * CFrame.new(0, -0.7 * scale, -2.4 * scale) * CFrame.Angles(math.pi + jawOpen, math.pi, 0),
		skin
	)
	for _, side in ipairs({ -1, 1 }) do
		local e = d.ball(
			"SerpentEye",
			0.55 * scale,
			head * CFrame.new(side * 1.05 * scale, 0.45 * scale, -0.9 * scale),
			eye,
			NEON
		)
		e.CastShadow = false
	end
	d.wedge("SerpentCrest", Vector3.new(0.3, 1.4, 2.4) * scale, head * CFrame.new(0, 1.4 * scale, 0.9 * scale), skin)
end

local Themes: { [string]: Theme } = {}

-- 1. Corcyra: the Leviathan, a sea serpent ship with a fin sail and blue lanterns
Themes.Corcyra = {
	title = "Leviathan",
	hull = rgb(36, 104, 118),
	hullMaterial = Enum.Material.Slate,
	trim = rgb(22, 66, 82),
	sail = rgb(70, 175, 200),
	hideBaseSail = true,
	decorate = function(d: Deco)
		local skin = rgb(40, 130, 140)
		local glow = rgb(90, 220, 255)
		serpentHead(d, 0, 0, 1.5, skin, glow, 0.35)
		-- a ridge of fins along both rails
		for _, side in ipairs({ -1, 1 }) do
			for i, z in ipairs({ -12, -6, 0, 6 }) do
				d.wedge("Fin", Vector3.new(0.3, 1.6 + (i % 2) * 0.6, 3), CFrame.new(side * 5.7, 3.7, z), skin)
			end
		end
		-- the sail is a tall fin
		d.wedge("FinSail", Vector3.new(0.4, 10, 10), CFrame.new(0, 15.5, -2.9) * Y_90, rgb(70, 175, 200), FABRIC)
		-- blue lanterns on the stern posts and the mast top
		for _, side in ipairs({ -1, 1 }) do
			d.part("LanternPost", Vector3.new(0.4, 2.2, 0.4), CFrame.new(side * 5, 4.1, 15.2), rgb(22, 66, 82))
			local lamp = d.ball("Lantern", 0.9, CFrame.new(side * 5, 5.5, 15.2), glow, NEON)
			d.glow(lamp, glow, 14)
		end
		local top = d.ball("MastLantern", 1, CFrame.new(0, 24.2, -2), glow, NEON)
		d.glow(top, glow, 18)
		-- sea spray at the bow
		d.emitter(CFrame.new(0, 0.5, -23), {
			Rate = 10,
			Lifetime = NumberRange.new(0.8, 1.4),
			Speed = NumberRange.new(4, 7),
			SpreadAngle = Vector2.new(35, 35),
			Acceleration = Vector3.new(0, -12, 0),
			Size = NumberSequence.new(0.4, 1.2),
			Transparency = NumberSequence.new(0.3, 1),
			Color = ColorSequence.new(rgb(220, 245, 255)),
			EmissionDirection = Enum.NormalId.Front,
		})
	end,
}

-- 2. Corinth: the Phoenix, a firebird ship with flame wings and embers
Themes.Corinth = {
	title = "Phoenix",
	hull = rgb(122, 36, 28),
	hullMaterial = Enum.Material.Wood,
	trim = rgb(214, 120, 36),
	sail = rgb(236, 104, 30),
	decorate = function(d: Deco)
		local red = rgb(200, 45, 30)
		local orange = rgb(245, 130, 30)
		local yellow = rgb(255, 205, 60)
		-- firebird figurehead
		d.ball("BirdBody", 4.6, CFrame.new(0, 3.6, -21), red)
		d.ball("BirdNeck", 3.2, CFrame.new(0, 6.6, -23), orange)
		local head = CFrame.new(0, 9, -24.6)
		d.ball("BirdHead", 3.2, head, red)
		d.wedge("BirdBeak", Vector3.new(1, 1, 2.6), head * CFrame.new(0, -0.3, -2.2), yellow, METAL)
		for _, side in ipairs({ -1, 1 }) do
			local e = d.ball("BirdEye", 0.65, head * CFrame.new(side * 1.2, 0.5, -0.8), yellow, NEON)
			e.CastShadow = false
		end
		for i, c in ipairs({ yellow, orange, red }) do
			d.wedge(
				"BirdCrest",
				Vector3.new(0.3, 1.8 + i * 0.4, 2.2),
				head * CFrame.new(0, 1.8 + i * 0.2, 0.5 + i * 0.7) * CFrame.Angles(-0.3, 0, 0),
				c,
				NEON
			)
		end
		-- wings sweeping up from both sides
		for _, side in ipairs({ -1, 1 }) do
			for i, c in ipairs({ red, orange, yellow }) do
				d.wedge(
					"Wing",
					Vector3.new(0.4, 10 - i * 1.5, 13 - i * 2),
					CFrame.new(side * (8 + i * 0.3), 4.5 + i * 0.5, -1 + i * 1.5)
						* CFrame.Angles(0, 0, -side * (1 + i * 0.1))
						* CFrame.Angles(0, math.pi, 0),
					c,
					if i == 3 then NEON else SMOOTH
				)
			end
		end
		-- flames licking up from the top of the sail
		for _, x in ipairs({ -3.5, 0, 3.5 }) do
			d.wedge("SailFlame", Vector3.new(0.3, 2.5, 2), CFrame.new(x, 22.4, -2.6) * Y_90, orange, NEON)
		end
		-- tail feathers behind the stern
		for i, c in ipairs({ red, orange, yellow }) do
			d.wedge(
				"TailFeather",
				Vector3.new(0.3, 4, 3),
				CFrame.new((i - 2) * 2.2, 4.5, 19) * CFrame.Angles(0, (i - 2) * 0.35, 0),
				c,
				if i == 2 then NEON else SMOOTH
			)
		end
		local brazier = d.ball("Brazier", 1, CFrame.new(0, 5.5, 16), orange, NEON)
		d.glow(brazier, orange, 16)
		-- embers from the stern
		d.emitter(CFrame.new(0, 5.5, 16), {
			Rate = 14,
			Lifetime = NumberRange.new(1, 2),
			Speed = NumberRange.new(2, 5),
			SpreadAngle = Vector2.new(25, 25),
			Acceleration = Vector3.new(0, 3, 0),
			Size = NumberSequence.new(0.35, 0),
			Transparency = NumberSequence.new(0, 1),
			Color = ColorSequence.new(yellow, red),
			LightEmission = 1,
			EmissionDirection = Enum.NormalId.Top,
		})
	end,
}

-- 3. Athens: the Owl of Athena, a pale ship with an owl figurehead, gold laurels and an owl-eye sail
Themes.Athens = {
	title = "Owl of Athena",
	hull = rgb(214, 204, 182),
	hullMaterial = Enum.Material.Marble,
	trim = rgb(212, 172, 52),
	sail = rgb(246, 244, 236),
	decorate = function(d: Deco)
		local gold = rgb(212, 172, 52)
		local feather = rgb(128, 104, 80)
		local cream = rgb(236, 224, 196)
		local eyeGlow = rgb(255, 214, 80)
		-- owl figurehead
		d.ball("OwlBody", 4.8, CFrame.new(0, 3.8, -21), feather)
		local head = CFrame.new(0, 8.2, -23.2)
		d.ball("OwlHead", 5.6, head, feather)
		d.cyl("OwlFace", Vector3.new(0.4, 4.6, 4.6), head * CFrame.new(0, 0, -2.5) * Y_90, cream)
		for _, side in ipairs({ -1, 1 }) do
			local eye = d.ball("OwlEye", 1.8, head * CFrame.new(side * 1.15, 0.45, -2.75), eyeGlow, NEON)
			eye.CastShadow = false
			d.ball("OwlPupil", 0.75, head * CFrame.new(side * 1.15, 0.45, -3.55), rgb(20, 20, 20), SMOOTH)
			d.wedge(
				"OwlTuft",
				Vector3.new(0.5, 2, 1.6),
				head * CFrame.new(side * 1.8, 2.8, 0) * CFrame.Angles(0, 0, -side * 0.35),
				feather
			)
			if side == 1 then
				d.glow(eye, eyeGlow, 16)
			end
		end
		d.wedge(
			"OwlBeak",
			Vector3.new(0.7, 1.2, 1),
			head * CFrame.new(0, -0.6, -2.95) * CFrame.Angles(math.pi, 0, 0),
			gold,
			METAL
		)
		-- gold laurel trim along the rails
		for _, side in ipairs({ -1, 1 }) do
			d.part("LaurelRail", Vector3.new(0.35, 0.35, 29), CFrame.new(side * 5.7, 3, 0), gold, METAL)
			for _, z in ipairs({ -12, -6, 0, 6 }) do
				d.part(
					"LaurelLeaf",
					Vector3.new(0.2, 0.5, 1.4),
					CFrame.new(side * 6.05, 2.7, z) * CFrame.Angles(0.5, 0, 0),
					rgb(150, 160, 70)
				)
			end
		end
		-- owl-eye emblem on the sail (front face)
		for _, side in ipairs({ -1, 1 }) do
			d.cyl("SailEye", Vector3.new(0.12, 3, 3), CFrame.new(side * 2.2, 17, -2.8) * Y_90, gold, METAL)
			d.cyl("SailPupil", Vector3.new(0.14, 1.3, 1.3), CFrame.new(side * 2.2, 17, -2.88) * Y_90, rgb(30, 30, 40))
		end
		-- small owl wings folded at the stern
		for _, side in ipairs({ -1, 1 }) do
			d.wedge(
				"OwlWing",
				Vector3.new(0.4, 3.5, 5),
				CFrame.new(side * 6.3, 4.4, 14.5) * CFrame.Angles(0, 0, -side * 0.3) * CFrame.Angles(0, math.pi, 0),
				feather
			)
		end
	end,
}

-- 4. Sparta: the Hydra, a dark green ship with three serpent heads, bronze shields and a crested helmet
Themes.Sparta = {
	title = "Hydra",
	hull = rgb(30, 70, 42),
	hullMaterial = Enum.Material.Slate,
	trim = rgb(150, 100, 45),
	sail = rgb(44, 104, 58),
	decorate = function(d: Deco)
		local skin = rgb(48, 110, 60)
		local bronze = rgb(176, 120, 52)
		local eye = rgb(255, 70, 40)
		serpentHead(d, 0, 0, 1.3, skin, eye, 0.45)
		serpentHead(d, -3, -1, 1, skin, eye, 0.3)
		serpentHead(d, 3, 1, 1, skin, eye, 0.3)
		-- bronze round shields along the rails
		for _, side in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -13, -8, 2, 6 }) do
				d.cyl("Shield", Vector3.new(0.3, 2, 2), CFrame.new(side * 6.15, 2.5, z), bronze, METAL)
			end
		end
		-- lambda emblem on the sail
		for _, side in ipairs({ -1, 1 }) do
			d.part(
				"SailLambda",
				Vector3.new(0.6, 6.5, 0.1),
				CFrame.new(side * 1.4, 16.5, -2.8) * CFrame.Angles(0, 0, side * 0.42),
				bronze,
				METAL
			)
		end
		-- crested helmet on top of the mast
		local helmet = d.ball("Helmet", 2.4, CFrame.new(0, 24.2, -2), bronze, METAL)
		d.part("HelmetCrest", Vector3.new(0.5, 1.4, 4), CFrame.new(0, 25.6, -2), rgb(170, 30, 30), FABRIC)
		for _, side in ipairs({ -1, 1 }) do
			d.wedge(
				"HelmetHorn",
				Vector3.new(0.4, 2, 1),
				CFrame.new(side * 1.3, 25.2, -2) * CFrame.Angles(0, 0, -side * 0.6),
				rgb(230, 220, 190)
			)
		end
		d.glow(helmet, rgb(255, 120, 60), 10)
	end,
}

return Themes
