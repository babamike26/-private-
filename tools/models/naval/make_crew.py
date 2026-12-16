# Crew bots v2 for the Naval Battle mode: blocky sailors in the shape of Roblox avatars, with real gear.
#   blender -b --factory-startup -P make_crew.py
# Rig (Bots.luau): Torso 2 x 2 x 1, Head ball 1.3 at Torso * (0, 1.65, 0), Legs 1.8 x 2 x 0.9 at (0, -2, 0).
# Meshes (origins = the rig part centres):
#   CrewCoat   untextured: the game sets its Color to the team colour (coat body and sleeves)
#   CrewGear   textured: belts, buttons, cuffs, collar, pouches, hands, cutlass (weld to the Torso)
#   CrewHead   textured: blocky head with a plain face
#   CrewLegs   textured: trousers and boots
#   Hat<Look>  textured: Roman helmet, Greek helmet, pirate bandana, royal tricorn
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, math, os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K

OUT = os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "crew")
K.reset()

SKIN = K.painted("Skin", (188, 142, 110), "plain")
DARKSKIN = K.painted("SkinShade", (150, 108, 82), "plain")
EYE = K.painted("Eye", (24, 22, 22), "plain")
BROW = K.painted("Brow", (46, 32, 24), "plain")
HAIR = K.painted("Hair", (44, 30, 22), "plain")
LIP = K.painted("Lip", (120, 72, 62), "plain")
PANTS = K.painted("Pants", (58, 54, 50), "cloth")
BOOT = K.painted("Boot", (38, 28, 22), "plain", rough=0.5)
LEATHER = K.painted("Leather", (84, 56, 36), "plain")
BRASS = K.painted("Brass", (132, 106, 62), "bronze")
IRON = K.painted("Iron", (70, 70, 74), "metal")
LINEN = K.painted("Linen", (176, 166, 146), "cloth")
COAT = K.Swatch("Coat", (160, 160, 160), "Fabric")  # untextured: team colour in game
CREST_R = K.painted("CrestRed", (110, 30, 28), "cloth")
CREST_B = K.painted("CrestBlue", (36, 54, 96), "cloth")
BANDANA = K.painted("Bandana", (112, 32, 30), "cloth")
FELT = K.painted("Felt", (30, 28, 28), "cloth")

# ---------------------------------------------------------------- coat (team colour)
coat = K.Group("CrewCoat", (0, 0, 0))
coat.box((1.7, 2.0, 0.95), (0, 0, 0), COAT, bevel=0.08)  # body
for s in (-1, 1):
    coat.box((0.62, 1.95, 0.7), (s * 1.18, 0.0, 0.0), COAT, bevel=0.08, rot=(0, 0, s * 0.04))  # sleeves
coat.box((1.74, 0.55, 1.0), (0, -0.78, 0.02), COAT, bevel=0.06)  # coat skirt over the hips

# ---------------------------------------------------------------- gear (textured)
gear = K.Group("CrewGear", (0, 0, 0))
gear.box((0.7, 0.5, 0.1), (0, 0.82, -0.47), LINEN, bevel=0.03)  # shirt collar / neckerchief
gear.box((0.36, 0.38, 0.08), (0, 0.5, -0.5), LINEN, bevel=0.02, rot=(0, 0, math.pi / 4))
gear.box((1.78, 0.24, 1.02), (0, -0.52, 0), LEATHER, bevel=0.03)  # belt
gear.box((0.32, 0.28, 0.06), (0, -0.52, -0.53), BRASS, bevel=0.02)  # buckle
gear.box((0.24, 2.5, 0.06), (0.05, 0.05, -0.5), LEATHER, bevel=0.02, rot=(0, 0, -0.62))  # baldric (cross-belt)
gear.box((0.24, 2.5, 0.06), (0.05, 0.05, 0.5), LEATHER, bevel=0.02, rot=(0, 0, 0.62))
for k in range(3):
    gear.ball(0.11, (-0.3, 0.55 - k * 0.38, -0.5), BRASS, seg=6)  # coat buttons
for s in (-1, 1):
    gear.box((0.66, 0.26, 0.74), (s * 1.18, -0.78, 0), LINEN, bevel=0.03)  # cuffs
    gear.box((0.5, 0.42, 0.5), (s * 1.18, -1.12, -0.02), SKIN, bevel=0.1)  # hands
    gear.box((0.66, 0.14, 0.74), (s * 1.18, 0.86, 0), BRASS, bevel=0.02)  # shoulder trim
gear.box((0.42, 0.44, 0.26), (-0.55, -0.6, -0.54), LEATHER, bevel=0.05)  # pouch
gear.box((0.36, 0.36, 0.24), (0.6, -0.62, 0.55), LEATHER, bevel=0.05)
# cutlass on the left hip: scabbard and hilt
gear.box((0.14, 1.7, 0.32), (-0.98, -1.25, 0.25), LEATHER, bevel=0.04, rot=(0.35, 0, 0))
gear.box((0.16, 0.12, 0.5), (-0.98, -0.42, -0.05), BRASS, bevel=0.02, rot=(0.35, 0, 0))  # guard
gear.box((0.12, 0.4, 0.12), (-0.98, -0.2, -0.12), LEATHER, bevel=0.02, rot=(0.35, 0, 0))  # grip

# detail (Dec 16): powder flask on the cross-belt, a dagger on the right hip, a coiled rope over the back shoulder,
# and a back pack strap
gear.box((0.26, 0.4, 0.16), (0.5, 0.25, -0.56), LEATHER, bevel=0.06, rot=(0, 0, -0.62))  # powder flask
gear.cyl(0.12, 0.12, (0.62, 0.48, -0.56), "y", BRASS, seg=8)  # its brass spout
gear.box((0.1, 0.55, 0.14), (0.88, -0.85, -0.3), LEATHER, bevel=0.03)  # dagger sheath
gear.box((0.18, 0.06, 0.18), (0.88, -0.55, -0.3), BRASS, bevel=0.01)  # dagger guard
for k in range(3):  # coiled rope over the left shoulder, on the back
    gear.cyl(0.12, 0.95 - k * 0.12, (-0.45, 0.35, 0.55 + k * 0.04), "z", LEATHER, seg=12)
gear.box((0.2, 2.3, 0.06), (0.0, 0.05, 0.5), LEATHER, bevel=0.02, rot=(0, 0, 0.62))  # cross-belt seen from the back

# ---------------------------------------------------------------- head: blocky, plain face (front = -Z)
head = K.Group("CrewHead", (0, 0, 0))
head.cyl(1.2, 1.22, (0, 0, 0), "y", SKIN, seg=20, bevel=0.28)
head.cyl(0.3, 1.25, (0, 0.47, 0.03), "y", HAIR, seg=20, bevel=0.1)  # short hair under the hat
for s in (-1, 1):
    head.box((0.13, 0.17, 0.06), (s * 0.24, 0.08, -0.6), EYE, bevel=0.02)
    head.box((0.28, 0.07, 0.06), (s * 0.24, 0.26, -0.6), BROW, bevel=0.01, rot=(0, 0, s * -0.12))
    head.box((0.08, 0.26, 0.2), (s * 0.62, 0.0, 0.0), DARKSKIN, bevel=0.03)  # ears
head.box((0.14, 0.24, 0.12), (0, -0.05, -0.63), DARKSKIN, bevel=0.04)  # nose
head.box((0.34, 0.05, 0.06), (0, -0.3, -0.6), LIP, bevel=0.01)  # straight mouth
head.box((0.9, 0.35, 0.05), (0, -0.4, -0.58), DARKSKIN, bevel=0.03)  # jaw shadow / stubble

# ---------------------------------------------------------------- legs: trousers and boots
legs = K.Group("CrewLegs", (0, 0, 0))
for s in (-1, 1):
    legs.box((0.82, 1.2, 0.82), (s * 0.44, 0.38, 0), PANTS, bevel=0.06)
    legs.box((0.86, 0.85, 0.86), (s * 0.44, -0.55, 0), BOOT, bevel=0.06)
    legs.box((0.92, 0.2, 0.92), (s * 0.44, -0.1, 0), BOOT, bevel=0.04)  # boot cuff
    legs.box((0.86, 0.22, 0.3), (s * 0.44, -0.9, -0.52), BOOT, bevel=0.05)  # toe

# ---------------------------------------------------------------- hats (origin = head centre)
roman = K.Group("HatRoman", (0, 0, 0))  # iron galea: bowl, neck guard, cheek pieces, low red crest
roman.lathe([(0, 0.68), (0.25, 0.7), (0.5, 0.58), (0.7, 0.32), (0.78, 0.0)], (0, 0.18, 0), (0, 1, 0), IRON, seg=16)
roman.box((1.4, 0.12, 0.5), (0, 0.15, 0.62), IRON, bevel=0.04, rot=(-0.35, 0, 0))
for s in (-1, 1):
    roman.box((0.1, 0.62, 0.48), (s * 0.66, -0.15, -0.18), IRON, bevel=0.04)
roman.box((1.42, 0.12, 0.14), (0, 0.22, -0.64), BRASS, bevel=0.02)
roman.box((0.16, 0.32, 1.1), (0, 0.98, 0.05), CREST_R, bevel=0.06)
greek = K.Group("HatGreek", (0, 0, 0))  # bronze Corinthian helmet with a nose guard and a dark blue crest
greek.lathe([(0, 0.7), (0.3, 0.72), (0.6, 0.56), (0.85, 0.2), (0.9, 0.0)], (0, 0.05, 0), (0, 1, 0), BRASS, seg=16)
greek.box((0.14, 0.5, 0.1), (0, 0.05, -0.68), BRASS, bevel=0.03)
for s in (-1, 1):
    greek.box((0.42, 0.7, 0.1), (s * 0.4, -0.25, -0.62), BRASS, bevel=0.03, rot=(0, s * -0.4, 0))
greek.lathe([(-0.65, 0.0), (-0.6, 0.12), (0, 0.24), (0.6, 0.14), (0.7, 0.0)], (0, 1.02, 0.05), (0, 0, 1), CREST_B, seg=8)
pirate = K.Group("HatPirate", (0, 0, 0))  # dark red bandana with knot tails, and an eye patch
pirate.lathe([(0, 0.66), (0.2, 0.68), (0.42, 0.52), (0.5, 0.0)], (0, 0.28, 0), (0, 1, 0), BANDANA, seg=16)
pirate.box((0.3, 0.26, 0.22), (0.2, 0.28, 0.66), BANDANA, bevel=0.06)
for s in (-1, 1):
    pirate.box((0.16, 0.6, 0.06), (0.2 + s * 0.14, -0.05, 0.72), BANDANA, bevel=0.03, rot=(0.2, 0, s * 0.25))
pirate.box((0.32, 0.3, 0.06), (0.24, 0.1, -0.63), FELT, bevel=0.04)  # eye patch
pirate.box((1.3, 0.05, 0.05), (0.0, 0.28, -0.58), FELT, bevel=0, rot=(0, 0, -0.22))
royal = K.Group("HatRoyal", (0, 0, 0))  # black tricorn with brass edging
royal.lathe([(0, 1.05), (0.1, 1.05), (0.12, 0.6), (0.45, 0.5), (0.52, 0.0)], (0, 0.4, 0), (0, 1, 0), FELT, seg=3)
royal.lathe([(0, 1.07), (0.04, 1.07), (0.04, 0.0)], (0, 0.42, 0), (0, 1, 0), BRASS, seg=3)
royal.ball(0.22, (0, 0.72, -0.5), BRASS, seg=6)

groups = [coat, gear, head, legs, roman, greek, pirate, royal]
m = K.finish_textured(groups, OUT, tex_size=256)
print("CREW_TRIS", {k: v["triangles"] for k, v in m["groups"].items()})

# ---------------------------------------------------------------- preview: four sailors, one per look, in the two team colours
for o in bpy.data.objects:
    o.hide_render = True
team = [(140, 40, 36), (40, 62, 110)]
for i, hat in enumerate(("HatRoman", "HatGreek", "HatPirate", "HatRoyal")):
    x = (i - 1.5) * 3.6
    mat = bpy.data.materials.new(f"Team{i}")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = tuple((c / 255) ** 2.2 for c in team[i % 2]) + (1,)
    bsdf.inputs["Roughness"].default_value = 0.75
    for name, y in (("CrewLegs", 1.0), ("CrewCoat", 3.0), ("CrewGear", 3.0), ("CrewHead", 4.65), (hat, 4.65)):
        src = bpy.data.objects[name]
        c = src.copy()
        c.data = src.data.copy() if name == "CrewCoat" else src.data
        bpy.context.scene.collection.objects.link(c)
        c.hide_render = False
        c.location = K.R(x, y, 0)
        c.rotation_euler = (0, 0, math.radians((i - 1.5) * -10))
        if name == "CrewCoat":
            c.data.materials.clear()
            c.data.materials.append(mat)
K.preview(os.path.join(OUT, "preview_crew.png"), target=(0, 2.7, 0), cam_offset=(3, 2.2, -17), lens=45, samples=int(os.environ.get("SAMPLES", "48")))
print("DONE")
