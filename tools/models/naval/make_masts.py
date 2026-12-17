# Masts, yards, sails, rigging, crow's nest and pennant for the Naval Battle ship, plus broken mast pieces.
#   blender -b --factory-startup -P make_masts.py
# Matches Ship.luau mast(z, top, lowerWidth): main mast (0, 50, 19), fore mast (-21, 44, 16), deck at Y 15.
# Outputs (this folder): Mast{Main,Fore}.fbx (post, yards, nest, shrouds; textured), Sail{Main,Fore}{Lower,Upper}.fbx
# (billowing sails, one texture per fleet look: Sail_<look>.png), SailBands*.fbx (untextured: the game paints
# them in the team colour), Pennant.fbx (untextured, team colour), MastStump.fbx, MastBrokenTop.fbx, manifest_masts.json
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, bmesh, math, os, sys, random, json

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K
from mathutils import Vector

OUT = os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "ship")
K.reset()
R = K.R
scene = bpy.context.scene
DECK_Y = 15

WOOD = K.painted("MastWood", (104, 74, 46), "wood")
DARKW = K.painted("MastDark", (64, 44, 30), "wood")
IRON = K.painted("MastIron", (46, 46, 50), "metal")
GOLD = K.painted("MastGold", (150, 122, 66), "bronze", rough=0.35)
ROPE = K.painted("MastRope", (132, 108, 76), "rope")


def rope(g, a, b, dia=0.16, sw=ROPE):
    """A thin 5-sided rope from a to b (Roblox space, relative to the group origin)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    g.lathe([(0, dia / 2), (d.length, dia / 2)], tuple(a), tuple(d.normalized()), sw, seg=5, name="Rope")


def mast_group(name, z, top, w):
    post_c = (0, (top + 2) / 2, z)
    g = K.Group(name, post_c)
    L = top - 2
    # tapered post with iron bands and a gold cap
    g.lathe([(0, 0.9), (L * 0.55, 0.85), (L * 0.85, 0.7), (L, 0.6), (L + 0.01, 0)], (0, 2 - post_c[1], 0), (0, 1, 0), WOOD, seg=16)
    for y in (DECK_Y + 1, DECK_Y + 4, top - 14, top - 9):
        g.cyl(0.35, 1.95, (0, y - post_c[1], 0), "y", IRON, seg=16)
    g.ball(1.5, (0, top + 0.4 - post_c[1], 0), GOLD, seg=14)
    lower = top - 13
    for yy, length, dia in ((lower, w + 2, 0.7), (top - 3, w - 4, 0.6)):
        g.lathe([(-length / 2, 0.0), (-length / 2, dia * 0.35), (0, dia * 0.6), (length / 2, dia * 0.35), (length / 2, 0)], (0, yy - post_c[1], -1), (1, 0, 0), DARKW, seg=10)
        for s in (-1, 1):
            g.ball(dia * 0.9, (s * length / 2, yy - post_c[1], -1), GOLD, seg=10)
        # the sling that holds the yard to the mast
        g.cyl(0.8, dia * 1.3, (0, yy - post_c[1], -0.6), "z", ROPE, seg=8)
    # detail (Dec 16): footropes under each yard, pulley blocks at the yard arms
    for yy, length in ((lower, w + 2), (top - 3, w - 4)):
        for s in (-1, 1):
            p0 = Vector((0, yy - 1.4 - post_c[1], -0.4))
            p1 = Vector((s * length * 0.25, yy - 2.2 - post_c[1], -0.5))
            p2 = Vector((s * (length / 2 - 0.4), yy - 1.2 - post_c[1], -0.6))
            rope(g, p0, p1, 0.09)
            rope(g, p1, p2, 0.09)
            g.box((0.35, 0.5, 0.3), (s * (length / 2 - 0.9), yy - 0.7 - post_c[1], -1), DARKW, bevel=0.08)
    # a pin rail round the foot of the mast with belaying pins
    g.cyl(0.3, 3.4, (0, DECK_Y + 2.6 - post_c[1], 0), "y", DARKW, seg=16, bevel=0.05)
    for k in range(8):
        a = k / 8 * math.pi * 2
        g.cyl(0.9, 0.16, (math.cos(a) * 1.45, DECK_Y + 2.8 - post_c[1], math.sin(a) * 1.45), "y", WOOD, seg=6)
    # crow's nest: a round platform with a rail
    ny = lower + 3 - post_c[1]
    g.cyl(0.5, 5.0, (0, ny, 0), "y", DARKW, seg=20, bevel=0.06)
    for k in range(12):
        a = k / 12 * math.pi * 2
        g.box((0.18, 1.6, 0.18), (math.cos(a) * 2.3, ny + 1.05, math.sin(a) * 2.3), DARKW, bevel=0)
    g.lathe([(-0.12, 2.25), (-0.12, 2.45), (0.12, 2.45), (0.12, 2.25)], (0, ny + 1.9, 0), (0, 1, 0), WOOD, seg=24)
    # shrouds with ratlines (rope ladders) on both sides
    for s in (-1, 1):
        lines = []
        for dz in (2.5, 5):
            a = Vector((s * 8.6, DECK_Y + 2.4, z + dz)) - Vector(post_c)
            b = Vector((s * 0.5, lower + 2.6, z)) - Vector(post_c)
            rope(g, a, b, 0.18)
            lines.append((a, b))
        (a1, b1), (a2, b2) = lines
        n = 14
        for k in range(1, n):
            t = k / n
            rope(g, a1.lerp(b1, t), a2.lerp(b2, t), 0.1)
    # stays: fore and aft to the deck
    rope(g, Vector((0, top - 1 - post_c[1], 0)), Vector((0, DECK_Y + 3, -22 if z == 0 else -40)) - Vector((0, post_c[1], z)), 0.2)
    return g


def sail_mesh(name, width, height, center, belly, look_uv=True, sect=(8, 6), taper=0.12):
    """A billowing square sail: a curved sheet (thin solid), bulging toward -Z. UV 0..1 over the sheet."""
    nu, nv = sect
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UV")
    th = 0.12
    cx, cy, cz = center
    front, back = {}, {}
    for i in range(nu + 1):
        for j in range(nv + 1):
            u, v = i / nu, j / nv
            hw = width / 2 * (1 - taper * (1 - v))  # a little narrower at the foot
            x = (u - 0.5) * 2 * hw
            y = (v - 0.5) * height
            bulge = belly * math.sin(math.pi * u) * (0.35 + 0.65 * math.sin(math.pi * min(1, v * 1.05)))
            p = Vector((cx + x, cy + y, cz - bulge))
            front[(i, j)] = (bm.verts.new(R(p.x, p.y, p.z - th / 2)), (u, v))
            back[(i, j)] = (bm.verts.new(R(p.x, p.y, p.z + th / 2)), (u, v))
    for i in range(nu):
        for j in range(nv):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            for side, verts in (("f", front), ("b", back)):
                vs = [verts[k][0] for k in q]
                f = bm.faces.new(vs if side == "b" else list(reversed(vs)))
                for loop in f.loops:
                    for k in q:
                        if verts[k][0] == loop.vert:
                            uu, vv = verts[k][1]
                            loop[uvl].uv = (uu, vv)
    # rim
    edge = [(i, 0) for i in range(nu)] + [(nu, j) for j in range(nv)] + [(i, nv) for i in range(nu, 0, -1)] + [(0, j) for j in range(nv, 0, -1)]
    for k in range(len(edge)):
        a, b = edge[k], edge[(k + 1) % len(edge)]
        f = bm.faces.new((front[a][0], front[b][0], back[b][0], back[a][0]))
        for loop in f.loops:
            loop[uvl].uv = (0.01, 0.01)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    for p in me.polygons:
        p.use_smooth = True
    return o


# ---------------------------------------------------------------- sail textures, one per fleet look
LOOKS = {
    "Roman": ((218, 208, 186), (140, 40, 34), "laurel"),
    "Greek": ((222, 218, 206), (46, 72, 126), "owl"),
    "Pirate": ((42, 38, 38), (176, 170, 158), "skull"),
    "Royal": ((216, 204, 178), (38, 90, 62), "crown"),
}


def sail_texture(look, cloth, mark, emblem, S=512):
    import numpy as np

    c = np.array(cloth, np.float32) / 255
    m = np.array(mark, np.float32) / 255
    ys, xs = np.mgrid[0:S, 0:S]
    u = (xs + 0.5) / S
    v = (ys + 0.5) / S
    img = np.ones((S, S, 3), np.float32) * c
    # vertical cloth seams and soft shading
    seam = (np.abs((u * 12) % 1 - 0.5) > 0.47).astype(np.float32)
    img *= (1 - 0.08 * seam)[..., None]
    img *= (0.94 + 0.06 * np.sin(v * 40 + u * 3))[..., None]
    # a border hem
    hem = ((u < 0.025) | (u > 0.975) | (v < 0.025) | (v > 0.975)).astype(np.float32)
    img = img * (1 - 0.15 * hem)[..., None]
    X, Y = (u - 0.5) * 2, (v - 0.52) * 2  # emblem space, -1..1
    r = np.sqrt(X ** 2 + Y ** 2)
    mask = np.zeros((S, S), np.float32)
    if emblem == "laurel":  # a ring of leaves round a bold "eagle" diamond
        ring = (np.abs(r - 0.55) < 0.06) & (Y < 0.35)
        leaves = (np.abs(r - 0.55) < 0.15) & (np.sin(np.arctan2(Y, X) * 9 + r * 20) > 0.2) & (Y < 0.35)
        diamond = (np.abs(X) * 1.2 + np.abs(Y + 0.05) < 0.32)
        wings = (np.abs(Y - 0.05) < 0.08 + 0.05 * np.abs(X)) & (np.abs(X) < 0.45)
        mask = (ring | leaves | diamond | wings).astype(np.float32)
    elif emblem == "owl":
        body = ((X / 0.42) ** 2 + ((Y + 0.1) / 0.55) ** 2) < 1
        eyes = (((X - 0.17) ** 2 + (Y - 0.15) ** 2) < 0.012) | (((X + 0.17) ** 2 + (Y - 0.15) ** 2) < 0.012)
        ears = ((np.abs(np.abs(X) - 0.3) < 0.12 - (Y - 0.4) * 0.5) & (Y > 0.3) & (Y < 0.55))
        mask = ((body | ears) & ~eyes).astype(np.float32)
    elif emblem == "skull":
        head = ((X / 0.42) ** 2 + ((Y - 0.12) / 0.4) ** 2) < 1
        jaw = (np.abs(X) < 0.24) & (Y > -0.42) & (Y < -0.15)
        eyes = (((X - 0.16) ** 2 + (Y - 0.1) ** 2) < 0.013) | (((X + 0.16) ** 2 + (Y - 0.1) ** 2) < 0.013)
        nose = (np.abs(X) < 0.05 - (Y + 0.06) * 0.3) & (Y > -0.1) & (Y < 0.0)
        teeth = jaw & (np.abs((X * 10) % 1 - 0.5) > 0.42)
        bones = ((np.abs(X - Y * 1.0) < 0.06) | (np.abs(X + Y * 1.0) < 0.06)) & (r > 0.5) & (r < 0.85)
        mask = (((head | jaw) & ~eyes & ~nose & ~teeth) | bones).astype(np.float32)
    elif emblem == "crown":
        band = (np.abs(X) < 0.45) & (Y > -0.3) & (Y < -0.1)
        spikes = (np.abs(X) < 0.45) & (Y >= -0.1) & (Y < 0.35 - 2.2 * np.abs((X * 2.2) % 1 - 0.5) * 0.6) & (Y < 0.3)
        gems = (((X) ** 2 + (Y + 0.2) ** 2) < 0.004) | (((X - 0.28) ** 2 + (Y + 0.2) ** 2) < 0.003) | (((X + 0.28) ** 2 + (Y + 0.2) ** 2) < 0.003)
        mask = ((band | spikes) & ~gems).astype(np.float32)
    img = img * (1 - mask[..., None]) + m * mask[..., None]
    # detail (Dec 16): rows of reef points, corner reinforcement patches and two stitched repair patches
    reef = ((np.abs(v - 0.12) < 0.008) | (np.abs(v - 0.22) < 0.008)) & (np.abs((u * 24) % 1 - 0.5) < 0.12)
    corner = ((u < 0.09) | (u > 0.91)) & ((v < 0.09) | (v > 0.91))
    img = np.where(reef[..., None], img * 0.55, img)
    img = np.where(corner[..., None], img * 0.88, img)
    for (pu, pv, pw, ph) in ((0.22, 0.7, 0.09, 0.07), (0.74, 0.38, 0.07, 0.1)):
        inside = (np.abs(u - pu) < pw) & (np.abs(v - pv) < ph)
        edge = inside & ((np.abs(np.abs(u - pu) - pw) < 0.006) | (np.abs(np.abs(v - pv) - ph) < 0.006))
        stitch = edge & (np.abs(((u + v) * 90) % 1 - 0.5) < 0.25)
        img = np.where(inside[..., None], img * 0.9 + np.array((0.02, 0.015, 0.0), np.float32), img)
        img = np.where(stitch[..., None], img * 0.6, img)
    img = K.weather_np(img, u * 20, v * 12, seed=sum(map(ord, look)), amount=0.35)
    rgba = np.concatenate([np.clip(img, 0, 1) ** 2.2, np.ones((S, S, 1), np.float32)], axis=2).astype(np.float32)
    im = bpy.data.images.new(f"Sail_{look}", S, S)
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw = os.path.join(OUT, f"Sail_{look}.png")
    im.file_format = "PNG"
    im.save()
    return im


sail_imgs = {k: sail_texture(k, *v) for k, v in LOOKS.items()}
PREVIEW_LOOK = os.environ.get("LOOK", "Roman")
sail_mat = bpy.data.materials.new("SailMat")
sail_mat.use_nodes = True
t = sail_mat.node_tree.nodes.new("ShaderNodeTexImage")
t.image = sail_imgs[PREVIEW_LOOK]
sb = sail_mat.node_tree.nodes["Principled BSDF"]
sb.inputs["Roughness"].default_value = 0.8
sail_mat.node_tree.links.new(t.outputs["Color"], sb.inputs["Base Color"])
band_mat = bpy.data.materials.new("BandMat")
band_mat.use_nodes = True
band_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.15, 0.7, 1)

# ---------------------------------------------------------------- build
manifest = {"units": "studs", "looks": list(LOOKS), "parts": {}}
masts = [("Main", 0, 50, 19), ("Fore", -21, 44, 16)]
mast_groups = [mast_group("Mast" + n, z, top, w) for n, z, top, w in masts]
K.finish_textured(mast_groups, OUT, tex_size=512, decimate={"MastMain": 0.55, "MastFore": 0.55})
with open(os.path.join(OUT, "manifest.json")) as f:
    manifest["parts"].update(json.load(f)["groups"])


def export_one(o, name, extra):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, name + ".fbx"), use_selection=True, apply_unit_scale=True,
                             apply_scale_options="FBX_SCALE_UNITS", axis_forward="-Z", axis_up="Y", mesh_smooth_type="FACE",
                             bake_space_transform=True, path_mode="COPY", embed_textures=True)
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    manifest["parts"][name] = dict(extra, triangles=tris)
    print("EXPORT", name, tris)


def set_origin(o, c):
    scene.cursor.location = R(*c)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")


sails = []
for n, z, top, w in masts:
    lower = top - 13
    for part, width, height, cy in (("Lower", w, 12.5, lower - 6.4), ("Upper", w - 5.5, 8.6, top - 7.5)):
        c = (0, cy, z - 1.3)
        o = sail_mesh(f"Sail{n}{part}", width, height, c, belly=1.6 if part == "Lower" else 1.1)
        o.data.materials.append(sail_mat)
        set_origin(o, c)
        export_one(o, o.name, {"part_center": list(c), "texture": "Sail_<look>.png"})
        sails.append(o)
        # team-colour bands: strips of the same billowing surface, a hair in front of the sail
        bands = [(lower - 3.4, 2.0), (lower - 10.4, 1.0)] if part == "Lower" else [(top - 6, 1.4)]
        for k, (by, bh) in enumerate(bands):
            v0 = (by - bh / 2 - (cy - height / 2)) / height
            v1 = (by + bh / 2 - (cy - height / 2)) / height
            bo = sail_mesh(f"SailBand{n}{part}{k + 1}", width, height, (c[0], c[1], c[2] - 0.08), belly=1.6 if part == "Lower" else 1.1, sect=(8, 6))
            # keep only the strip between v0 and v1: squash the sheet's rows into the strip
            for vtx in bo.data.vertices:
                vy = vtx.co.z  # Blender Z = Roblox Y
                v = (vy - (cy - height / 2)) / height
                vtx.co.z = (cy - height / 2) + (v0 + (v1 - v0) * v) * height
            bo.data.materials.append(band_mat)
            set_origin(bo, (0, by, z - 1.3))
            export_one(bo, bo.name, {"part_center": [0, by, z - 1.3], "color": "team"})
# pennant: a wavy flag, untextured (team colour)
pen = sail_mesh("Pennant", 5, 2, (0, 0, 0), belly=0.0, sect=(10, 2), taper=0.0)
for vtx in pen.data.vertices:
    x = vtx.co.x
    vtx.co.y += 0.35 * math.sin(x * 1.6)  # ripple across (Blender Y = Roblox -Z)
# the game's pennant is 0.15 x 2 x 5 with its long side along Z: turn the flag to run along Z
import mathutils

pen.data.transform(mathutils.Matrix.Rotation(math.pi / 2, 4, "Z"))
pen.data.materials.append(band_mat)
export_one(pen, "Pennant", {"part_size": [0.15, 2, 5], "color": "team"})

# ---------------------------------------------------------------- broken mast: a splintered stump and the snapped top
brk = K.Group("MastStump", (0, DECK_Y, 0))
rng = random.Random(5)
H = 5.0
prof = []
brk.lathe([(0, 0.9), (H - 1.2, 0.88), (H - 1.2, 0.0)], (0, 0, 0), (0, 1, 0), WOOD, seg=16)
for k in range(14):  # jagged splinters round the break
    a = k / 14 * math.pi * 2 + rng.uniform(-0.1, 0.1)
    hgt = rng.uniform(0.6, 2.4)
    r0 = 0.62 + rng.uniform(-0.05, 0.12)
    brk.box((0.32, hgt, 0.22), (math.cos(a) * r0, H - 1.2 + hgt / 2, math.sin(a) * r0), WOOD, bevel=0, rot=(rng.uniform(-0.25, 0.25), -a, rng.uniform(-0.2, 0.2)))
brk.cyl(0.35, 1.95, (0, 1.0, 0), "y", IRON, seg=16)
top_piece = K.Group("MastBrokenTop", (0, 0, 0))
top_piece.lathe([(0, 0.0), (0, 0.86), (10, 0.8), (10.01, 0)], (0, 0, 0), (0, 1, 0), WOOD, seg=16)
for k in range(12):
    a = k / 12 * math.pi * 2 + rng.uniform(-0.1, 0.1)
    hgt = rng.uniform(0.6, 2.0)
    top_piece.box((0.3, hgt, 0.22), (math.cos(a) * 0.6, -hgt / 2 + 0.1, math.sin(a) * 0.6), WOOD, bevel=0, rot=(rng.uniform(-0.25, 0.25), -a, rng.uniform(-0.2, 0.2)))
m2 = K.finish_textured([brk, top_piece], OUT, tex_size=256)
manifest["parts"].update(m2["groups"])
with open(os.path.join(OUT, "manifest_masts.json"), "w") as f:
    json.dump(manifest, f, indent=1)
os.remove(os.path.join(OUT, "manifest.json"))
print("MASTS_TOTAL_TRIS", sum(p.get("triangles", 0) for p in manifest["parts"].values()))

# ---------------------------------------------------------------- preview: both masts over a plain deck
for o in (bpy.data.objects["MastStump"], bpy.data.objects["MastBrokenTop"], bpy.data.objects["Pennant"]):
    o.hide_render = True
for (n, z, top, w) in masts:
    p = bpy.data.objects["Pennant"].copy()
    p.data = bpy.data.objects["Pennant"].data
    scene.collection.objects.link(p)
    p.location = R(0, top - 1.2, z + 3.2)
    p.hide_render = False
deck = K.Group("Deck", (0, 0, 0))
deck.box((18, 1, 78), (0, DECK_Y - 0.5, -8), K.Swatch("DeckC", (150, 116, 74), "WoodPlanks"), bevel=0)
K.preview(os.path.join(OUT, f"preview_masts_{PREVIEW_LOOK}.png"), target=(0, 32, -10), cam_offset=(70, 6, -60), lens=35, ground=False, samples=int(os.environ.get("SAMPLES", "64")))
print("DONE")
