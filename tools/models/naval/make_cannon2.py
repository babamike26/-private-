# Naval cannon v2: textured, split into the groups Cannon.luau moves separately.
#   blender -b --factory-startup -P make_cannon2.py
# Group origins are in gun space (Cannon.luau): Base (0,0,0) fixed to the deck, Carriage = Yoke (0,0,0),
# Barrel = Pivot at TRUNNION (0, 2.2, -0.4) with the bore along -Z, Ramrod at ROD_REST, Charge, Cannonball.
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, math, os, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K
from mathutils import Vector

OUT = os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "cannon")
K.reset()

DARK = K.painted("DarkWood", (70, 50, 34), "wood")
OAK = K.painted("Oak", (118, 86, 56), "wood")
IRON = K.painted("Iron", (46, 46, 50), "metal")
BRONZE = K.painted("Bronze", (128, 100, 62), "bronze")
BLACK = K.painted("Black", (14, 12, 14), "plain")
LINEN = K.painted("Linen", (176, 164, 140), "cloth")
ROPE = K.painted("Rope", (132, 108, 76), "rope")
GOLD = K.painted("Gold", (150, 122, 66), "bronze", rough=0.35)

TR = (0, 2.2, -0.4)

# ---------------------------------------------------------------- deck fittings (fixed)
base = K.Group("CannonBase", (0, 0, 0))
base.cyl(0.3, 4.6, (0, 0.15, 0.3), "y", DARK, seg=32, bevel=0.06)
base.cyl(0.34, 1.2, (0, 0.17, 0), "y", BRONZE, seg=20, bevel=0.04)
# powder keg: bulging staves and two iron hoops
base.lathe([(-0.9, 0.0), (-0.9, 0.7), (-0.6, 0.8), (0, 0.86), (0.6, 0.8), (0.9, 0.7), (0.9, 0.0)], (3.6, 0.9, 1.2), (0, 1, 0), OAK, seg=20)
for y in (0.35, 1.45):
    base.cyl(0.15, 1.72, (3.6, y, 1.2), "y", IRON, seg=20)
base.box((2.4, 0.3, 2.4), (3.6, 0.15, -0.6), DARK, bevel=0.06)
base.box((2.6, 0.12, 0.2), (3.6, 0.36, -1.75), OAK, bevel=0.03)  # lip that keeps the shot on the rack
for o in ((-0.5, 0.75, -0.5), (0.5, 0.75, -0.5), (0, 0.75, 0.4)):
    base.ball(0.95, (3.6 + o[0], o[1], -0.6 + o[2]), IRON, seg=16)

# ---------------------------------------------------------------- carriage (yaw + recoil)
car = K.Group("CannonCarriage", (0, 0, 0))
car.box((2.3, 0.5, 4.6), (0, 0.95, 0.4), DARK, bevel=0.06)
for sx in (-1, 1):
    car.box((0.45, 1.35, 3.3), (sx * 0.95, 1.85, -0.15), OAK, bevel=0.07)
    car.box((0.45, 0.85, 1.0), (sx * 0.95, 1.6, 2.0), OAK, bevel=0.07)
    car.box((0.45, 0.45, 0.8), (sx * 0.95, 1.4, 2.9), OAK, bevel=0.07)
    car.box((0.5, 0.14, 0.8), (sx * 0.95, 2.6, -0.4), IRON, bevel=0.03)
    car.ball(0.3, (sx * 1.22, 1.5, 1.2), IRON, seg=12)
    car.cyl(0.06, 0.42, (sx * 1.22, 1.5, 1.2), "z", IRON, seg=12)  # the ring of the ring bolt
    for z in (-1.2, 1.9):
        car.cyl(0.5, 1.4, (sx * 1.45, 0.7, z), "x", DARK, seg=24, bevel=0.06)
        car.cyl(0.6, 0.45, (sx * 1.47, 0.7, z), "x", IRON, seg=12, bevel=0.03)
    # bolts along the cheek
    for z in (-1.4, -0.4, 0.8):
        car.cyl(0.5, 0.14, (sx * 0.95, 1.3, z), "x", IRON, seg=8)
for z in (-1.2, 1.9):
    car.cyl(3.0, 0.4, (0, 0.7, z), "x", DARK, seg=12)
car.box((0.9, 0.5, 1.4), (0, 1.45, 1.9), OAK, bevel=0.05)
# the breeching rope: from the ring bolts round the cascabel
car.cyl(2.44, 0.12, (0, 1.5, 1.2), "x", ROPE, seg=8)

# detail (Dec 16): the quoin (aiming wedge) under the breech with its handle, and the side tackle blocks with rope
car.box((0.8, 0.32, 1.1), (0, 1.38, 1.15), OAK, bevel=0.04, rot=(-0.18, 0, 0))
car.cyl(0.5, 0.12, (0, 1.42, 1.85), "z", DARK, seg=8)
car.ball(0.11, (0, 1.42, 2.1), DARK, seg=8)
for sx in (-1, 1):
    car.box((0.22, 0.42, 0.3), (sx * 1.3, 1.25, 2.6), OAK, bevel=0.06)  # tackle block
    car.cyl(0.08, 0.26, (sx * 1.3, 1.25, 2.6), "x", IRON, seg=10)  # its sheave pin
    car.cyl(1.25, 0.09, (sx * 1.27, 1.4, 1.95), "z", ROPE, seg=6)  # rope run to the ring bolt
    for z in (-1.0, 0.2, 1.6):  # iron straps over the cheeks
        car.box((0.5, 0.06, 0.14), (sx * 0.95, 2.53, z), IRON, bevel=0.01)

# ---------------------------------------------------------------- barrel (pitch), origin at the trunnions
bar = K.Group("CannonBarrel", TR)
# lathe profile along -Z from the trunnion: (t along -Z, radius); muzzle at t = 4.2
prof = [
    (4.2, 0.39), (4.2, 0.81), (4.06, 0.81), (4.06, 0.75), (3.6, 0.75), (3.3, 0.6),
    (2.61, 0.6), (2.61, 0.66), (2.39, 0.66), (2.39, 0.6),
    (1.11, 0.6), (1.11, 0.69), (0.89, 0.69), (0.89, 0.6),
    (0.33, 0.62), (0.33, 0.75), (0.17, 0.75), (0.17, 0.71),
    (-1.55, 0.71), (-1.58, 0.8), (-1.82, 0.8), (-1.85, 0.7),
    (-2.15, 0.5), (-2.35, 0.22), (-2.45, 0.22), (-2.5, 0.28), (-2.7, 0.27), (-2.85, 0.12), (-2.9, 0.0),
]
bar.lathe(prof, (0, 0, 0), (0, 0, -1), BRONZE, seg=28)
bar.cyl(0.3, 0.78, (0, 0, -4.06), "z", BLACK, seg=20)
bar.cyl(2.6, 0.5, (0, 0, 0), "x", BRONZE, seg=16, bevel=0.04)
bar.box((0.2, 0.2, 0.2), (0, 0.72, 1.1), GOLD, bevel=0.03)
# two "dolphins" (lifting handles) on top, a gold crest band
for z in (-0.25, 0.55):
    bar.box((0.12, 0.3, 0.5), (0.28, 0.82, z), GOLD, bevel=0.04)
    bar.box((0.12, 0.3, 0.5), (-0.28, 0.82, z), GOLD, bevel=0.04)
bar.cyl(0.12, 1.52, (0, 0, -3.88), "z", GOLD, seg=28)
# a cast emblem on top of the reinforce, and the vent pan round the touch hole
bar.cyl(0.08, 0.62, (0, 0.62, -1.75), "y", GOLD, seg=16)
bar.cyl(0.05, 0.4, (0, 0.67, -1.75), "y", BRONZE, seg=12)
bar.box((0.36, 0.06, 0.3), (0, 0.73, 1.2), BRONZE, bevel=0.02)
bar.cyl(0.08, 0.07, (0, 0.77, 1.2), "y", BLACK, seg=6)

# ---------------------------------------------------------------- ramrod with sponge (origin = the part centre)
rod = K.Group("CannonRamrod", (2.0, 0.32, 0.6))
rod.cyl(5.2, 0.2, (0, 0, 0), "z", OAK, seg=10)
rod.lathe([(0, 0), (0, 0.4), (0.15, 0.42), (0.7, 0.4), (0.8, 0.0)], (0, 0, 5.2 / 2 - 0.8), (0, 0, 1), LINEN, seg=14)

# ---------------------------------------------------------------- powder charge (a linen bag) and cannonball
chg = K.Group("CannonCharge", (0, 0, 0))
chg.lathe([(-0.45, 0), (-0.45, 0.3), (-0.4, 0.36), (0.35, 0.36), (0.42, 0.24), (0.5, 0.12), (0.56, 0.0)], (0, 0, 0), (0, 0, -1), LINEN, seg=16)
chg.cyl(0.06, 0.5, (0, 0, -0.42), "z", ROPE, seg=12)  # the tie

ball = K.Group("Cannonball", (0, 0, 0))
ball.ball(1.0, (0, 0, 0), IRON, seg=20)  # scaled in game: Shot 0.95, projectile 1.2

groups = [base, car, bar, rod, chg, ball]
m = K.finish_textured(groups, OUT, tex_size=512, decimate={"CannonBase": 0.25, "CannonCarriage": 0.28, "CannonBarrel": 0.55})
total = sum(g["triangles"] for g in m["groups"].values())
print("CANNON_TOTAL_TRIS", total)

# ---------------------------------------------------------------- preview: the assembled gun, slightly elevated barrel
from mathutils import Matrix

b = bpy.data.objects["CannonBarrel"]
b.rotation_euler = (math.radians(6), 0, 0)
for name in ("Cannonball",):
    bpy.data.objects[name].location = K.R(-1.5, 0.5, -3)
K.preview(os.path.join(OUT, "preview_cannon.png"), target=(0.8, 1.3, 0), cam_offset=(9, 5.5, -9), lens=40)
print("DONE")
