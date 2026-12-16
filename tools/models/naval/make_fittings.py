# Deck fittings for the Naval Battle ship (Ship.luau positions, ship space) and the whirlpool water skin.
#   blender -b --factory-startup -P make_fittings.py
# Every group's origin is the centre of the code part it replaces, so MeshPart.CFrame = part.CFrame * center offset
# (manifest_fittings.json). Breakable cabin walls keep their own meshes (with a broken variant).
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, bmesh, math, os, sys, json, random

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K
from mathutils import Vector

LOOK = os.environ.get("LOOK", "Roman")
TRIMS = {"Roman": (124, 38, 32), "Greek": (44, 68, 116), "Pirate": (44, 38, 38), "Royal": (34, 78, 56)}
OUT = os.path.join(os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "ship"), "fittings" if LOOK == "Roman" else "fittings_" + LOOK)
os.makedirs(OUT, exist_ok=True)
K.reset()
R = K.R

WOOD = K.painted("FitWood", (112, 80, 50), "wood")
DARK = K.painted("FitDark", (64, 44, 30), "wood")
PLANK = K.painted("FitPlank", (118, 86, 56), "plank")
TRIM = K.painted("FitTrim", TRIMS[LOOK], "wood")  # look colour (Roman red); the other looks repaint the texture
GOLD = K.painted("FitGold", (150, 122, 66), "bronze", rough=0.35)
BRONZE = K.painted("FitBronze", (128, 98, 58), "bronze")
IRON = K.painted("FitIron", (46, 46, 50), "metal")
GLASS = K.painted("FitGlass", (232, 170, 90), "glow")
ROPE = K.painted("FitRope", (132, 108, 76), "rope")

groups = []

# ---------------------------------------------------------------- stern castle (static: CabinBack, QuarterRails, Quarterdeck look)
sc = K.Group("SternCastle", (0, 18.5, 25.25))
o = Vector(sc.origin)


def at(x, y, z):
    return (x - o.x, y - o.y, z - o.z)


sc.box((18.2, 1.0, 10.7), at(0, 18.5, 25.25), PLANK, bevel=0.05)
sc.box((18.6, 0.4, 11.0), at(0, 18.15, 25.3), DARK, bevel=0.05)  # deck edge moulding
sc.box((18, 3, 1), at(0, 16.5, 30.5), TRIM, bevel=0.08)
for s in (-1, 1):
    # gallery windows on the back, with gold frames
    sc.box((2.6, 1.8, 0.25), at(s * 4.5, 16.6, 31.0), GOLD, bevel=0.04)
    sc.box((2.2, 1.4, 0.3), at(s * 4.5, 16.6, 31.05), GLASS, bevel=0.02)
    sc.box((0.15, 1.4, 0.35), at(s * 4.5, 16.6, 31.08), GOLD, bevel=0)
# rails with turned balusters: side rails (z 20..30.5), front rails either side of the stair, back rail
def rail(x0, z0, x1, z1):
    d = Vector((x1 - x0, 0, z1 - z0))
    n = max(2, int(d.length / 0.9))
    for k in range(n + 1):
        t = k / n
        x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        sc.lathe([(0, 0.0), (0, 0.17), (0.25, 0.2), (0.55, 0.11), (0.95, 0.22), (1.35, 0.12), (1.92, 0.12), (1.93, 0.0)], at(x, 19.0, z), (0, 1, 0), WOOD, seg=8)
    mid = ((x0 + x1) / 2, 21.05, (z0 + z1) / 2)
    size = (0.5, 0.35, d.length + 0.5) if abs(d.x) < 1e-6 else (d.length + 0.5, 0.35, 0.5)
    sc.box(size, at(*mid), TRIM, bevel=0.08)


for s in (-1, 1):
    rail(s * 8.75, 20.25, s * 8.75, 30.25)
    rail(s * 8.75, 20.25, s * 3.0, 20.25)
rail(-8.75, 30.25, 8.75, 30.25)
for s in (-1, 1):  # gold finials on the corners
    for z in (20.25, 30.25):
        sc.ball(0.55, at(s * 8.75, 21.4, z), GOLD, seg=10)
groups.append(sc)

# ---------------------------------------------------------------- breakable cabin walls (intact and broken)
def cabin_panel(name, size, center, door=False, broken=False):
    g = K.Group(name, center)
    sx, sy, sz = size
    g.box(size, (0, 0, 0), TRIM, bevel=0.08)
    long_z = sz > sx
    # raised panels and a gold beading line
    n = 3 if long_z else 2
    for k in range(n):
        t = (k + 0.5) / n - 0.5
        off = (0, 0, t * sz * 0.9) if long_z else (t * sx * 0.9, 0, 0)
        face = (sx / 2 + 0.05, 0, 0) if long_z else (0, 0, -(sz / 2 + 0.05))
        p = tuple(a + b for a, b in zip(off, face))
        psz = (0.1, sy * 0.6, sz / n * 0.7) if long_z else (sx / n * 0.7, sy * 0.6, 0.1)
        g.box(psz, p, DARK, bevel=0.03)
    if door:
        g.box((1.6, 2.5, 0.15), (-sx / 2 + 1.2 if center[0] > 0 else sx / 2 - 1.2, -0.25, -(sz / 2 + 0.06)), DARK, bevel=0.05)
    if broken:
        # splintered: the panel is knocked out, leaving jagged boards round a hole
        rng = random.Random(len(name) * 7)
        g.objs = g.objs[:1]
        bpy.data.objects.remove(g.objs[0][0])
        g.objs = []
        L = sz if long_z else sx
        nb = 7
        for k in range(nb):
            t = (k + 0.5) / nb - 0.5
            h = sy * rng.uniform(0.15, 0.55)
            for top in (True, False):
                hh = h if top else sy * rng.uniform(0.1, 0.4)
                y = sy / 2 - hh / 2 if top else -sy / 2 + hh / 2
                pos = (0, y, t * L) if long_z else (t * L, y, 0)
                bs = (sx, hh, L / nb * 0.92) if long_z else (L / nb * 0.92, hh, sz)
                g.box(bs, pos, TRIM, bevel=0.02, rot=(0, 0, rng.uniform(-0.12, 0.12)))
    return g


for s, tag in ((-1, "P"), (1, "S")):
    for broken in (False, True):
        sfx = "_Broken" if broken else ""
        groups.append(cabin_panel(f"CabinWall_{tag}{sfx}", (1, 3, 10), (s * 8.5, 16.5, 25), broken=broken))
        groups.append(cabin_panel(f"CabinFront_{tag}{sfx}", (5.5, 3, 0.8), (s * 5.75, 16.5, 20.4), door=True, broken=broken))

# ---------------------------------------------------------------- stair (WedgePart 6 x 4 x 6, high end toward +Z)
st = K.Group("Stair", (0, 17, 17))
for k in range(6):
    y = -2 + (k + 0.5) * 4 / 6
    z = -3 + (k + 0.5) * 1.0
    st.box((5.4, 0.25, 1.05), (0, y + 0.2, z), PLANK, bevel=0.04)
    st.box((5.4, 4 / 6, 0.15), (0, y - 0.1, z - 0.45), DARK, bevel=0.02)
for s in (-1, 1):
    st.box((0.35, 0.6, 7.3), (s * 2.85, 0, 0), WOOD, bevel=0.06, rot=(-math.atan2(4, 6), 0, 0))
    st.box((0.25, 0.25, 7.2), (s * 2.85, 1.6, 0.2), TRIM, bevel=0.06, rot=(-math.atan2(4, 6), 0, 0))  # hand rail
    for k in range(4):
        z = -2.4 + k * 1.6
        st.cyl(1.5, 0.16, (s * 2.85, -1.6 + (z + 3) * 4 / 6 + 0.9, z), "y", WOOD, seg=6)
groups.append(st)

# ---------------------------------------------------------------- the ship's wheel (spins about Roblox X in code)
wh = K.Group("Wheel", (0, 21.9, 24.5))
for k in range(20):  # the rim: short curved segments
    a = (k + 0.5) / 20 * math.pi * 2
    a0, a1 = k / 20 * math.pi * 2, (k + 1) / 20 * math.pi * 2
    p0 = Vector((0, math.cos(a0) * 1.58, math.sin(a0) * 1.58))
    p1 = Vector((0, math.cos(a1) * 1.58, math.sin(a1) * 1.58))
    dd = p1 - p0
    wh.lathe([(-0.03, 0.17), (dd.length + 0.03, 0.17)], tuple(p0), tuple(dd.normalized()), DARK, seg=6)
wh.cyl(0.5, 0.9, (0, 0, 0), "x", BRONZE, seg=16)
for k in range(8):
    a = k / 8 * math.pi * 2
    c, s = math.cos(a), math.sin(a)
    wh.lathe([(0, 0.09), (1.0, 0.11), (1.6, 0.09)], (0, c * 0.35, s * 0.35), (0, c, s), WOOD, seg=6)
    wh.lathe([(0, 0.13), (0.15, 0.17), (0.4, 0.12), (0.55, 0.0)], (0, c * 1.65, s * 1.65), (0, c, s), WOOD, seg=8)  # handles
groups.append(wh)
wp = K.Group("WheelPost", (0, 20.4, 24.8))
wp.box((0.8, 2.8, 0.8), (0, 0, 0), DARK, bevel=0.1)
wp.box((1.1, 0.3, 1.1), (0, -1.25, 0), DARK, bevel=0.06)
wp.ball(0.5, (0, 1.4, 0), GOLD, seg=10)
groups.append(wp)

# ---------------------------------------------------------------- bow: stem post with a carved scroll, bronze ram, bowsprit
stem = K.Group("Stem", (0, 9, -46.6))
stem.box((1.3, 22, 1.3), (0, 0, 0), TRIM, bevel=0.15)
stem.lathe([(0, 0.0), (0, 0.9), (0.5, 1.0), (1.1, 0.7), (1.4, 0.0)], (0, 11, 0), (0, 1, -0.4), GOLD, seg=14)  # scroll knob
for y in (-6, -1, 4, 8):
    stem.box((1.45, 0.3, 1.45), (0, y, 0), GOLD, bevel=0.04)
groups.append(stem)
ram = K.Group("Ram", (0, -0.6, -49))
ram.lathe([(-3.5, 0.0), (-3.4, 0.35), (-2.6, 0.5), (0, 0.72), (2.6, 0.8), (3.5, 0.85), (3.5, 0.0)], (0, 0, 0), (0, 0, 1), BRONZE, seg=4)
for z in (-2.4, -1.2):  # three-bladed fins of a classical ram
    ram.box((2.3, 0.16, 0.5), (0, 0.2, z), BRONZE, bevel=0.04)
    ram.box((0.16, 1.5, 0.5), (0, 0, z), BRONZE, bevel=0.04)
groups.append(ram)
bs = K.Group("Bowsprit", (0, 19.5, -52))
d = Vector((0, math.sin(math.radians(18)), -math.cos(math.radians(18))))
bs.lathe([(-9, 0.45), (6, 0.4), (9, 0.28), (9.01, 0)], (0, 0, 0), tuple(d), WOOD, seg=12)
for t in (-6, 0, 5):
    bs.lathe([(-0.15, 0.5), (0.15, 0.5)], tuple(d * t), tuple(d), IRON, seg=12)
bs.ball(0.7, tuple(d * 9.1), GOLD, seg=10)
groups.append(bs)

# ---------------------------------------------------------------- rudder (hinged, iron straps)
ru = K.Group("Rudder", (0, -0.5, 32.6))
ru.box((0.6, 7, 3.4), (0, 0, 0.1), TRIM, bevel=0.1)
ru.box((0.8, 7.6, 0.6), (0, 0.3, -1.6), DARK, bevel=0.1)  # the stock
for y in (-2.4, 0, 2.4):
    ru.box((0.75, 0.3, 3.0), (0, y, -0.2), IRON, bevel=0.03)
groups.append(ru)

# ---------------------------------------------------------------- stern lantern (glass is a separate group: Neon in game)
la = K.Group("LanternFrame", (0, 24, 0))
la.lathe([(0, 0.0), (0, 0.7), (0.12, 0.7), (0.12, 0.0)], (0, -0.66, 0), (0, 1, 0), IRON, seg=6)
la.lathe([(0, 0.75), (0.35, 0.4), (0.45, 0.12), (0.55, 0.0)], (0, 0.6, 0), (0, 1, 0), IRON, seg=6)
for k in range(6):
    a = k / 6 * math.pi * 2
    la.box((0.08, 1.2, 0.08), (math.cos(a) * 0.62, 0, math.sin(a) * 0.62), IRON, bevel=0)
la.lathe([(0, 0.18), (0.2, 0.18), (0.3, 0.0)], (0, 1.15, 0), (0, 1, 0), GOLD, seg=8)
la.box((0.12, 0.5, 0.12), (0, 1.5, 0), IRON, bevel=0)
groups.append(la)
lg = K.Group("LanternGlass", (0, 24, 0))
lg.lathe([(-0.6, 0.0), (-0.6, 0.58), (0.6, 0.58), (0.6, 0.0)], (0, 0, 0), (0, 1, 0), GLASS, seg=6)
groups.append(lg)

m = K.finish_textured(groups, OUT, tex_size=512, decimate={"SternCastle": 0.25, "Wheel": 0.5, "Stair": 0.5})
with open(os.path.join(OUT, "manifest.json")) as f:
    man = json.load(f)
os.remove(os.path.join(OUT, "manifest.json"))

# ---------------------------------------------------------------- whirlpool skin: the funnel plus an outer current ring
FUNNEL = [(50, 2), (40, 5), (31, 9), (23, 13), (16, 18)]


def depth_at(r):
    if r >= 50:
        return 0
    for (r0, d0), (r1, d1) in zip(FUNNEL, FUNNEL[1:]):
        if r >= r1:
            return d0 + (d1 - d0) * (r0 - r) / (r0 - r1)
    return 18


def spiral_texture(name, S=1024, arms=5, twist=3.0, inner=True):
    import numpy as np

    ys, xs = np.mgrid[0:S, 0:S]
    u = (xs + 0.5) / S
    v = (ys + 0.5) / S
    ang = u * 2 * math.pi
    rad = v
    phase = ang * arms + rad * twist * 2 * math.pi
    streak = (np.sin(phase) * 0.5 + 0.5) ** 6
    fine = (np.sin(phase * 3.1 + rad * 40) * 0.5 + 0.5) ** 10
    foam = np.clip(streak * 0.85 + fine * 0.35, 0, 1)
    deep = np.array([10, 40, 62], np.float32) / 255
    shallow = np.array([28, 88, 112], np.float32) / 255
    water = deep[None, None] * (1 - rad[..., None]) + shallow[None, None] * rad[..., None] if inner else shallow[None, None] * np.ones((S, S, 1))
    white = np.array([0.74, 0.8, 0.82], np.float32)
    col = water * (1 - foam[..., None]) + white * foam[..., None]
    alpha = (0.55 + 0.45 * foam) if inner else (foam * 0.9)
    rgba = np.concatenate([np.clip(col, 0, 1) ** 2.2, alpha[..., None]], axis=2).astype(np.float32)
    im = bpy.data.images.new(name, S, S, alpha=True)
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw = os.path.join(OUT, name + ".png")
    im.file_format = "PNG"
    im.save()
    return im


def ring_mesh(name, r_in, r_out, seg_a, seg_r, height, img):
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UV")
    vs = {}
    for i in range(seg_a + 1):
        a = i / seg_a * math.pi * 2
        for j in range(seg_r + 1):
            r = r_in + (r_out - r_in) * j / seg_r
            vs[(i, j)] = bm.verts.new(R(math.cos(a) * r, height(r), math.sin(a) * r))
    for i in range(seg_a):
        for j in range(seg_r):
            q = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            f = bm.faces.new([vs[k] for k in q])
            for loop, k in zip(f.loops, q):
                loop[uvl].uv = (k[0] / seg_a, k[1] / seg_r)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    # face up
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    mat = bpy.data.materials.new(name + "Mat")
    mat.use_nodes = True
    mat.blend_method = "BLEND"
    t = mat.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    b = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    mat.node_tree.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = 0.08
    me.materials.append(mat)
    if me.polygons[0].normal.z < 0:
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.flip_normals()
        bpy.ops.object.mode_set(mode="OBJECT")
    return ob


funnel = ring_mesh("WhirlpoolFunnel", 4, 50, 64, 16, lambda r: 0.7 - depth_at(r), spiral_texture("WhirlpoolFunnel_color"))
outer = ring_mesh("WhirlpoolCurrent", 50, 95, 64, 4, lambda r: 0.3, spiral_texture("WhirlpoolCurrent_color", arms=7, twist=1.2, inner=False))
for ob in (funnel, outer):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, ob.name + ".fbx"), use_selection=True, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_UNITS", axis_forward="-Z", axis_up="Y", mesh_smooth_type="FACE",
                             bake_space_transform=True, path_mode="COPY", embed_textures=True)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    man["groups"][ob.name] = {"origin": [0, 0, 0], "note": "centre of the whirlpool at the water level; give it a Spin attribute", "triangles": tris, "texture": ob.name + "_color.png"}
    print("EXPORT", ob.name, tris)
with open(os.path.join(OUT, "manifest_fittings.json"), "w") as f:
    json.dump(man, f, indent=1)
print("FITTINGS_TRIS", sum(g["triangles"] for g in man["groups"].values()))

# ---------------------------------------------------------------- preview: the stern castle area, then the whirlpool
if LOOK != "Roman":
    print("DONE")
    raise SystemExit
for ob in (funnel, outer):
    ob.hide_render = True
for n in list(man["groups"]):
    if n.endswith("_Broken"):
        bpy.data.objects[n].hide_render = True
lamp = bpy.data.objects["LanternFrame"]
glass = bpy.data.objects["LanternGlass"]
for s in (-1, 1):
    for src in (lamp, glass):
        c = src.copy()
        bpy.context.scene.collection.objects.link(c)
        c.location = R(s * 8, 24, 30.2)
    for src in (lamp, glass):
        src.hide_render = True
deck = K.Group("PreviewDeck", (0, 0, 0))
deck.box((18, 1, 60), (0, 14.5, 0), K.Swatch("DeckP", (170, 128, 80), "WoodPlanks"), bevel=0)
K.preview(os.path.join(OUT, "preview_fittings.png"), target=(0, 18, 22), cam_offset=(-20, 12, -20), lens=35, ground=False, samples=int(os.environ.get("SAMPLES", "48")))
for o in bpy.data.objects:
    o.hide_render = o not in (funnel, outer)
K.preview(os.path.join(OUT, "preview_whirlpool.png"), target=(0, -8, 0), cam_offset=(0.01, 95, 70), lens=35, ground=False, samples=int(os.environ.get("SAMPLES", "48")))
print("DONE")
