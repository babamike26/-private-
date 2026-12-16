# Floating debris for the fully destructible ship (Naval Battle).
#   blender -b --factory-startup -P make_debris.py
# When a part is blown off, the game removes it and spawns one or more of these pieces at its place. They float,
# bob and drift with the whirlpool current, then sink after about 20 s (at most ~40 per ship). Pieces marked
# "walkable" in the manifest are big enough for players to stand on (CanCollide on, light density).
# Origins are the centre of each piece; the long axis is Roblox X.
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, bmesh, math, os, sys, random, json

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K
from mathutils import Vector

OUT = os.path.join(os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "ship"), "debris")
os.makedirs(OUT, exist_ok=True)
K.reset()

WOOD = K.painted("DbWood", (112, 82, 54), "wood")
RAW = K.painted("DbRaw", (150, 116, 78), "wood")  # fresh splintered wood inside the break
PAINT = K.painted("DbPaint", (70, 40, 34), "wood")  # old dark hull paint on the outer face
DARK = K.painted("DbDark", (64, 44, 30), "wood")
IRON = K.painted("DbIron", (54, 54, 58), "metal")
BRONZE = K.painted("DbBronze", (122, 96, 60), "bronze")
CLOTH = K.painted("DbCloth", (196, 186, 164), "cloth")
ROPE = K.painted("DbRope", (132, 108, 76), "rope")

rng = random.Random(11)
groups = []
info = {}


def jagged_plank(g, length, width, thick, center=(0, 0, 0), sw=WOOD, top_sw=None, seed=0, n=6, rot=(0, 0, 0)):
    """A plank along X with both ends snapped into splinters (random lengths across the width)."""
    r = random.Random(seed)
    cx, cy, cz = center
    zs = [-width / 2 + width * i / n for i in range(n + 1)]
    ends = []
    for side in (-1, 1):
        offs = []
        for i in range(n + 1):
            jag = r.uniform(0, length * 0.18)
            if r.random() < 0.3:
                jag = -r.uniform(0, length * 0.08)  # a long splinter sticking out
            offs.append(side * (length / 2 - jag))
        ends.append(offs)
    verts, faces = [], []

    def v(x, y, z):
        verts.append((x, y, z))
        return len(verts) - 1

    T = [[v(ends[e][i], thick / 2, zs[i]) for i in range(n + 1)] for e in range(2)]
    Bm = [[v(ends[e][i], -thick / 2, zs[i]) for i in range(n + 1)] for e in range(2)]
    for i in range(n):
        faces.append((T[0][i], T[0][i + 1], T[1][i + 1], T[1][i]))
        faces.append((Bm[0][i + 1], Bm[0][i], Bm[1][i], Bm[1][i + 1]))
        for e in range(2):
            faces.append((T[e][i], Bm[e][i], Bm[e][i + 1], T[e][i + 1]))
    for i in (0, n):
        faces.append((T[0][i], T[1][i], Bm[1][i], Bm[0][i]))
    o = g.mesh(verts, faces, sw, name="Plank")
    from mathutils import Matrix

    if any(rot):
        o.data.transform(K.rmat(rot))
    o.location += K.R(cx, cy, cz)
    if top_sw is not None:  # a thin coat of paint on the outer face
        p = g.mesh([(x, y + 0.012, z) for (x, y, z) in verts[: 2 * (n + 1)]],
                   [(i, i + 1, n + 1 + i + 1, n + 1 + i) for i in range(n)], top_sw, name="Paint")
        if any(rot):
            p.data.transform(K.rmat(rot))
        p.location += K.R(cx, cy, cz)
    return o


def splinters(g, at, count, spread, seed):
    r = random.Random(seed)
    for k in range(count):
        a = r.uniform(0, math.pi * 2)
        g.box((r.uniform(0.6, 1.4), 0.12, 0.14), (at[0] + math.cos(a) * spread, at[1] + r.uniform(-0.1, 0.1), at[2] + math.sin(a) * spread),
              RAW, bevel=0, rot=(r.uniform(-0.3, 0.3), a, r.uniform(-0.3, 0.3)))


def add(g, walkable, kind, note):
    groups.append(g)
    info[g.name] = {"walkable": walkable, "kind": kind, "note": note}


# ---------------------------------------------------------------- hull planks (three lengths) and a hull chunk
for name, L in (("DebrisPlankL", 7.5), ("DebrisPlankM", 4.8), ("DebrisPlankS", 2.6)):
    g = K.Group(name)
    jagged_plank(g, L, 0.9, 0.35, sw=WOOD, top_sw=PAINT, seed=len(name) * 3 + int(L))
    add(g, L > 4, "plank", "from a hull or deck panel; spawn 2-4 per broken panel")
g = K.Group("DebrisHullChunk")  # three planks still nailed to a rib: a small raft
for k in range(3):
    jagged_plank(g, 6.0 - k * 0.6, 0.9, 0.35, center=(k * 0.25, 0, (k - 1) * 0.92), top_sw=PAINT, seed=40 + k)
for x in (-1.6, 1.4):
    g.box((0.45, 0.5, 3.2), (x, -0.4, 0), DARK, bevel=0.05)
    for z in (-0.92, 0, 0.92):
        g.cyl(0.12, 0.14, (x, 0.2, z), "y", IRON, seg=6)
add(g, True, "chunk", "from a big hull hit; players can stand on it")

# ---------------------------------------------------------------- deck and rail pieces
g = K.Group("DebrisDeckChunk")
for k in range(4):
    jagged_plank(g, 4.5 + rng.uniform(-0.6, 0.6), 1.3, 0.3, center=(rng.uniform(-0.3, 0.3), 0, (k - 1.5) * 1.32), sw=RAW, seed=60 + k)
g.box((0.4, 0.4, 5.4), (0.2, -0.33, 0), DARK, bevel=0.05)
add(g, True, "chunk", "from a broken deck tile")
g = K.Group("DebrisRail")
jagged_plank(g, 5.0, 2.3, 0.5, sw=DARK, seed=77, rot=(math.pi / 2, 0, 0))
g.box((5.2, 0.35, 0.7), (0, 1.25, 0), DARK, bevel=0.06)  # cap rail
add(g, False, "rail", "from a bulwark or quarter rail")

# ---------------------------------------------------------------- mast log, broken yard with torn sail, sail scrap
g = K.Group("DebrisMastLog")
g.lathe([(-4.5, 0.85), (4.2, 0.8), (4.2, 0.0)], (0, 0, 0), (1, 0, 0), WOOD, seg=12)
for k in range(12):  # the snapped end
    a = k / 12 * math.pi * 2
    h = rng.uniform(0.4, 1.6)
    g.box((h, 0.28, 0.2), (-4.5 - h / 2 + 0.1, math.sin(a) * 0.6, math.cos(a) * 0.6), RAW, bevel=0, rot=(a, rng.uniform(-0.2, 0.2), 0))
for x in (-2.0, 2.6):
    g.lathe([(-0.18, 0.88), (0.18, 0.88)], (x, 0, 0), (1, 0, 0), IRON, seg=12)
add(g, True, "mast", "from a snapped mast (after MastStump/MastBrokenTop); players can stand on it")

g = K.Group("DebrisYard")
g.lathe([(-6, 0.0), (-6, 0.25), (0, 0.4), (5, 0.3)], (0, 0, 0), (1, 0, 0), DARK, seg=8)
for k in range(8):
    a = k / 8 * math.pi * 2
    g.box((rng.uniform(0.3, 0.9), 0.14, 0.12), (5.2, math.sin(a) * 0.2, math.cos(a) * 0.2), RAW, bevel=0, rot=(a, 0, 0))
# torn sail still lashed to it: a ragged sheet hanging along -Y
verts, faces = [], []
nx, ny = 10, 4
for j in range(ny + 1):
    for i in range(nx + 1):
        x = -5.5 + 10 * i / nx
        drop = 3.2 * j / ny
        if j == ny:
            drop *= rng.uniform(0.35, 1.0)  # ragged hem
        verts.append((x, -0.3 - drop, 0.25 * math.sin(i * 1.3 + j)))
for j in range(ny):
    for i in range(nx):
        a = j * (nx + 1) + i
        faces.append((a, a + 1, a + nx + 2, a + nx + 1))
s = g.mesh(verts, faces, CLOTH, name="SailRag")
sol = s.modifiers.new("T", "SOLIDIFY")
sol.thickness = 0.08
add(g, False, "yard", "from a broken yard; the sail rag hangs in the water")

g = K.Group("DebrisSailScrap")
verts, faces = [], []
nx, ny = 8, 6
for j in range(ny + 1):
    for i in range(nx + 1):
        x, z = -3 + 6 * i / nx, -2 + 4 * j / ny
        if i in (0, nx) or j in (0, ny):
            x *= rng.uniform(0.75, 1.0)
            z *= rng.uniform(0.75, 1.0)
        verts.append((x, 0.25 * math.sin(x * 1.4) * math.cos(z * 1.1), z))
for j in range(ny):
    for i in range(nx):
        a = j * (nx + 1) + i
        faces.append((a, a + 1, a + nx + 2, a + nx + 1))
s = g.mesh(verts, faces, CLOTH, name="Scrap")
sol = s.modifiers.new("T", "SOLIDIFY")
sol.thickness = 0.06
add(g, False, "cloth", "from a torn sail; floats flat on the surface")

# ---------------------------------------------------------------- cargo and fittings
g = K.Group("DebrisBarrel")
g.lathe([(-1.0, 0.0), (-1.0, 0.72), (-0.6, 0.82), (0, 0.88), (0.6, 0.82), (1.0, 0.72), (1.0, 0.0)], (0, 0, 0), (1, 0, 0), WOOD, seg=16)
for x in (-0.65, 0.65):
    g.lathe([(-0.08, 0.86), (0.08, 0.86)], (x, 0, 0), (1, 0, 0), IRON, seg=16)
add(g, False, "cargo", "a powder keg or water barrel; floats on its side and rolls")

g = K.Group("DebrisCrate")
g.box((2.0, 2.0, 2.0), (0, 0, 0), WOOD, bevel=0.06)
for ax in range(3):
    for s_ in (-1, 1):
        p = [0, 0, 0]
        p[ax] = s_ * 1.02
        size = [2.06, 2.06, 2.06]
        size[ax] = 0.06
        sz = list(size)
        sz[(ax + 1) % 3] = 0.3
        g.box(tuple(sz), tuple(p), DARK, bevel=0.01)  # cross battens
g.box((0.06, 2.0, 0.6), (1.04, 0, 0), DARK, bevel=0.01)
add(g, True, "cargo", "a supply crate; floats low, players can stand on it")

g = K.Group("DebrisCarriage")  # half a cannon carriage: one cheek and a wheel
g.box((0.45, 1.35, 3.3), (0, 0.4, 0), WOOD, bevel=0.07)
g.box((1.2, 0.5, 3.0), (0.5, -0.3, 0.1), DARK, bevel=0.05, rot=(0, 0, 0.12))
g.cyl(0.5, 1.4, (0.5, -0.4, 1.2), "x", DARK, seg=16, bevel=0.06)
splinters(g, (0.9, -0.3, 0), 6, 0.6, 5)
add(g, False, "fitting", "from a destroyed cannon (the barrel sinks: reuse CannonBarrel)")

g = K.Group("DebrisRopeCoil")
for k in range(4):  # loops of rope lying flat, each a thin torus
    bpy.ops.mesh.primitive_torus_add(major_radius=0.7 + k * 0.24, minor_radius=0.12, major_segments=18, minor_segments=5,
                                     location=K.R(0, 0.1 + (k % 2) * 0.12, 0), rotation=(0, 0, 0))
    g._place(bpy.context.object, ROPE)
add(g, False, "cargo", "a coil of rope")

g = K.Group("DebrisWheelHalf")
for k in range(10):
    a0, a1 = k / 20 * math.pi * 2, (k + 1) / 20 * math.pi * 2
    p0 = Vector((math.cos(a0) * 1.58, 0, math.sin(a0) * 1.58))
    p1 = Vector((math.cos(a1) * 1.58, 0, math.sin(a1) * 1.58))
    g.lathe([(-0.03, 0.17), ((p1 - p0).length + 0.03, 0.17)], tuple(p0), tuple((p1 - p0).normalized()), DARK, seg=6)
g.cyl(0.5, 0.9, (0, 0, 0), "y", BRONZE, seg=12)
for k in range(6):  # spokes with turned handles past the rim
    a = k / 10 * math.pi * 2
    g.lathe([(0, 0.09), (1.5, 0.1), (1.6, 0.16), (2.1, 0.12), (2.2, 0.0)], (0, 0, 0), (math.cos(a), 0, math.sin(a)), WOOD, seg=6)
splinters(g, (0, 0, -0.3), 4, 0.4, 9)
add(g, False, "fitting", "the ship's wheel, broken in half")

m = K.finish_textured(groups, OUT, tex_size=256)
for n, g in m["groups"].items():
    g.update(info[n])
m["reuse_as_debris"] = {
    "FigureheadRoman/Greek/Pirate/Royal": "float face up",
    "LanternFrame+LanternGlass": "floats briefly, then sinks",
    "CannonBarrel": "sinks at once",
    "MastBrokenTop": "the top part of a snapped mast, with yards and sails attached in code",
    "CabinWall_*_Broken, Splinter1..4": "as before",
}
m["rules"] = {"float_seconds": 20, "max_pieces_per_ship": 40, "small_splinters": "particles, not parts"}
with open(os.path.join(OUT, "manifest_debris.json"), "w") as f:
    json.dump(m, f, indent=1)
os.remove(os.path.join(OUT, "manifest.json"))
print("DEBRIS_TRIS", {k: v["triangles"] for k, v in m["groups"].items()})

# ---------------------------------------------------------------- preview: the debris field floating on dark water
names = list(m["groups"])
for i, n in enumerate(names):
    o = bpy.data.objects[n]
    a = i / len(names) * math.pi * 2
    rr = 7 + (i % 3) * 4
    o.location = K.R(math.cos(a) * rr, 0.1, math.sin(a) * rr)
    o.rotation_euler = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), rng.uniform(0, 6.28))
K.preview(os.path.join(OUT, "preview_debris.png"), target=(0, 0, 0), cam_offset=(20, 30, -30), lens=30, samples=int(os.environ.get("SAMPLES", "48")), ground_rgb=(28, 64, 82))
print("DONE")
