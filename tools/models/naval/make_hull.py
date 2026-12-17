# Ship hull for the Naval Battle mode: a curved hull skin cut into the same breakable panels as Ship.luau.
#   blender -b --factory-startup -P make_hull.py
# Every panel replaces one part of Ship.luau and keeps its place:
#   Plank   side planks: side S (starboard +1) / P (port -1), column 1..10, row 1..3
#   BowPlank, SternPlank, DeckPlank, Bulwark, BowBulwark
# Each panel also has a broken version (jagged hole with splinters) and there are loose splinter shards.
# Texture: one atlas per fleet look; all panels share one UV layout (planar by hull position), so one
# texture covers the whole ship. Outputs in this folder:
#   HullPanels.fbx, HullPanelsBroken.fbx, Splinters.fbx, Hull_<look>.png, manifest.json, preview_hull.png
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, bmesh, math, os, sys, random, json

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K
from mathutils import Vector, noise

OUT = os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "ship")
K.reset()
scene = bpy.context.scene
R = K.R
rng = random.Random(11)

DECK_Y = 15
ROWS = [(-2, 4), (4, 9), (9, 14)]

# ---------------------------------------------------------------- hull shape (Roblox space, studs)


def halfw(y, z):
    """Outer half-width of the hull at height y and position z (amidships 9, like Ship.HALF_WIDTH)."""
    if y < 4:
        w = 9 - 1.1 * ((4 - y) / 6) ** 1.6  # turns in toward the keel
    else:
        w = 9 - 0.25 * ((y - 4) / 13)  # a little tumblehome above
    if z > 20:
        w *= 1 - 0.07 * ((z - 20) / 11) ** 2  # the run narrows to the stern
    return w


def bow_end(y):
    """z of the stem at height y: the cutwater sweeps back below the waterline."""
    return -46.4 + max(0.0, 4 - y) ** 1.4 * 0.45


def side_pt(s, z, y):
    return Vector((s * halfw(y, z), y, z))


def bow_pt(s, t, y):
    """t 0 at z = -30 (joins the side) .. 1 at the stem. Convex in plan, like a real bow."""
    z0, z1 = -30.0, bow_end(y)
    z = z0 + (z1 - z0) * t
    w = halfw(y, -30) * math.cos(t * math.pi / 2) ** 1.1 + 0.45 * t  # fine entry, pointed stem
    return Vector((s * w, y, z))


def stern_pt(x_frac, y):
    """x_frac -1..1 across the transom; the transom bulges aft a little."""
    w = halfw(y, 30)
    return Vector((x_frac * w, y, 30.0 + 1.0 - 0.6 * x_frac ** 2))


# ---------------------------------------------------------------- texture atlas
# u: hull length (z -50 .. +34), v 0.25..1: the painted outside (y -3 .. +18); v 0..0.25: raw inside wood
U0, U1 = -50.0, 34.0
Y0, Y1 = -3.0, 18.0


def uv_out(p):
    return ((p.z - U0) / (U1 - U0), 0.25 + 0.75 * (p.y - Y0) / (Y1 - Y0))


def uv_in(p):
    return ((p.z - U0) / (U1 - U0), 0.02 + 0.21 * ((p.y - Y0) / (Y1 - Y0)))


def uv_deck(p):
    # deck tiles use the inside strip too, but scaled so planks run along z
    return ((p.z - U0) / (U1 - U0), 0.02 + 0.21 * ((p.x + 9) / 18))


LOOKS = {
    # name: (bottom, lower, stripe, trim, gold) - deep, weathered colours
    "Roman": ((74, 58, 48), (150, 44, 36), (186, 144, 66), (82, 44, 34), (176, 140, 70)),
    "Greek": ((58, 62, 68), (196, 190, 174), (48, 82, 146), (38, 52, 88), (176, 150, 84)),
    "Pirate": ((48, 42, 38), (52, 48, 46), (140, 40, 36), (34, 30, 30), (156, 126, 72)),
    "Royal": ((62, 56, 44), (38, 96, 66), (180, 144, 68), (30, 62, 46), (184, 150, 76)),
}


def make_atlas(look, cols, W=2048, H=512):
    import numpy as np

    bottom, lower, stripe, trim, gold = [np.array(c, dtype=np.float32) / 255 for c in cols]
    vs = (np.arange(H) + 0.5) / H
    us = (np.arange(W) + 0.5) / W
    U, V = np.meshgrid(us, vs)
    z = U0 + U * (U1 - U0)
    img = np.zeros((H, W, 3), dtype=np.float32)
    outside = V >= 0.25
    y = Y0 + (V - 0.25) / 0.75 * (Y1 - Y0)
    # paint bands by height (waterline at +0.8): bottom paint, main colour, a bright stripe, trim at the top
    col = np.where((y < 1.0)[..., None], bottom, lower)
    col = np.where(((y >= 9.6) & (y < 12.4))[..., None], stripe, col)
    col = np.where(((y >= 12.4) & (y < 13.0))[..., None], gold, col)
    col = np.where((y >= 13.0)[..., None], trim, col)
    col = np.where(((y >= 8.6) & (y < 9.6))[..., None], trim * 0.8, col)  # the wale
    # planks: horizontal seams every 0.9 studs, butt joints staggered every 6 studs
    plank = np.floor(y / 0.9)
    seam = (np.abs(y / 0.9 - np.round(y / 0.9)) < 0.03).astype(np.float32)
    butt_z = z + (plank % 4) * 3.0
    butt = (np.abs(butt_z / 12 - np.round(butt_z / 12)) < 0.0015).astype(np.float32)
    # gentle wood grain and per-plank tone
    rs = np.random.RandomState(3)
    tone = rs.uniform(-0.05, 0.05, size=4096)[(plank.astype(int) * 37 + np.floor(butt_z / 12).astype(int) * 11) % 4096]
    grain = 0.03 * np.sin(z * 9.0 + np.sin(y * 3.1) * 2.0 + plank * 1.7)
    shade = 1 + tone[..., None] + grain[..., None] - 0.22 * np.maximum(seam, butt)[..., None]
    # nail heads on the frames (every 2 studs along z, two per plank)
    nail = ((np.abs(z / 2 - np.round(z / 2)) < 0.02) & (np.abs((y / 0.9) % 1 - 0.5) < 0.12)).astype(np.float32)
    out = np.clip(col * shade - 0.25 * nail[..., None], 0, 1)
    # detail (Dec 16): painted panels framed in gold along the stripe, with thin gold pinstripes at its edges
    pin = ((np.abs(y - 9.72) < 0.06) | (np.abs(y - 12.28) < 0.06)).astype(np.float32)
    pz = np.abs(((z + 2) % 4.0) - 2.0)  # distance from the panel centre along the hull
    frame = (((np.abs(pz - 1.65) < 0.07) & (y > 10.0) & (y < 12.0)) | ((np.abs(y - 10.05) < 0.06) | (np.abs(y - 11.95) < 0.06)) & (pz < 1.72)).astype(np.float32)
    deco = np.maximum(pin, frame)[..., None]
    out = out * (1 - deco) + gold * 0.9 * deco
    # copper sheathing below the waterline: overlapping plates with dark edges, rivets and green verdigris
    sb = (y < 1.0)
    row = np.floor(y / 0.7)
    pzs = z + (row % 2) * 0.7
    edge = ((np.abs(y / 0.7 - np.round(y / 0.7)) < 0.05) | (np.abs(pzs / 1.4 - np.round(pzs / 1.4)) < 0.025)).astype(np.float32)
    rivet = ((np.abs((y / 0.7) % 1 - 0.12) < 0.06) & (np.abs(((pzs / 0.35) % 1) - 0.5) < 0.12)).astype(np.float32)
    rng_t = rs.uniform(-0.06, 0.06, size=4096)[(row.astype(int) * 53 + np.floor(pzs / 1.4).astype(int) * 7) % 4096]
    copper = np.array((120, 84, 52), np.float32) / 255
    verd = np.array((70, 110, 92), np.float32) / 255
    vmix = np.clip(0.45 + 0.35 * np.sin(z * 0.7 + y * 2.3) * np.cos(z * 0.23), 0, 1)[..., None]
    plate = (copper * (1 - vmix) + verd * vmix) * (1 + rng_t[..., None]) * (1 - 0.35 * edge[..., None]) * (1 - 0.3 * rivet[..., None])
    out = np.where(sb[..., None], plate, out)
    # weathering: grime, drips from the scuppers, scuffs; a dark tide line and green slime below it
    out = K.weather_np(out, z, y, seed=sum(map(ord, look)), amount=0.6)
    slime = np.clip((1.6 - y) / 2.0, 0, 1)[..., None]
    out = out * (1 - 0.35 * slime) + np.array((0.16, 0.2, 0.12), np.float32) * 0.35 * slime
    # inside: warm raw wood, planks running along z
    wood = np.array((128, 92, 60), dtype=np.float32) / 255
    iv = V / 0.25
    plank_i = np.floor(iv * 20)
    tone_i = rs.uniform(-0.07, 0.07, size=64)[plank_i.astype(int) % 64]
    seam_i = (np.abs(iv * 20 - np.round(iv * 20)) < 0.06).astype(np.float32)
    inside = np.clip(wood * (1 + tone_i[..., None] + 0.04 * np.sin(z * 7 + plank_i)[..., None] - 0.3 * seam_i[..., None]), 0, 1)
    img = np.where(outside[..., None], out, inside)
    rgba = np.concatenate([img ** 2.2, np.ones((H, W, 1), np.float32)], axis=2)  # store linear; Blender saves sRGB
    im = bpy.data.images.new(f"Hull_{look}", W, H)
    im.pixels.foreach_set(rgba.astype(np.float32).ravel())
    im.filepath_raw = os.path.join(OUT, f"Hull_{look}.png")
    im.file_format = "PNG"
    im.save()
    return im


atlases = {k: make_atlas(k, v) for k, v in LOOKS.items()}
hull_mat = bpy.data.materials.new("HullMat")
hull_mat.use_nodes = True
tex = hull_mat.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = atlases["Roman"]
bsdf = hull_mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.35
hull_mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

# ---------------------------------------------------------------- panel builder


def panel(name, S, nu, nv, thick, center_ref, broken=False, inner_uv=uv_in, outer_uv=uv_out, seed=0):
    """S(u, v) -> Roblox point on the outer surface, u, v in 0..1. Builds a solid shell panel.
    broken: cells inside a jagged hole are left out, and the hole edge is pulled into splinters."""
    r = random.Random(seed)
    if broken:
        nu, nv = max(nu, 14), max(nv, 12)
    keep = [[True] * nv for _ in range(nu)]
    if broken:
        cu, cv = 0.5 + r.uniform(-0.12, 0.12), 0.5 + r.uniform(-0.12, 0.12)
        rad = r.uniform(0.4, 0.47)
        ph = r.uniform(0, 6.28)
        for i in range(nu):
            for j in range(nv):
                du = (i + 0.5) / nu - cu
                dv = ((j + 0.5) / nv - cv) * 1.15
                a = math.atan2(dv, du)
                lim = rad * (1 + 0.28 * math.sin(a * 5 + ph) + 0.18 * math.sin(a * 11 + ph * 2) + r.uniform(-0.12, 0.12))
                if math.hypot(du, dv) < lim:
                    keep[i][j] = False
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UV")
    outer, inner = {}, {}
    pts = {}

    def P(i, j):
        if (i, j) not in pts:
            pts[(i, j)] = S(i / nu, j / nv)
        return pts[(i, j)]

    def inset(p, i, j):
        # inward normal by finite differences, flipped toward the hull centre
        a = S(min(1, i / nu + 0.01), j / nv) - S(max(0, i / nu - 0.01), j / nv)
        b = S(i / nu, min(1, j / nv + 0.01)) - S(i / nu, max(0, j / nv - 0.01))
        n = a.cross(b)
        if n.length < 1e-9:
            n = Vector((0, 0, 1))
        n.normalize()
        ref = center_ref(p)
        if (p - n - ref).length > (p + n - ref).length:
            n = -n
        return p - n * thick

    # boundary vertices of a broken panel: jitter along the surface so the hole edge looks splintered
    def hole_edge(i, j):
        if not broken:
            return False
        cells = [(i - 1, j - 1), (i, j - 1), (i - 1, j), (i, j)]
        ins = [0 <= a < nu and 0 <= b < nv for a, b in cells]
        ks = [keep[a][b] for (a, b), ok in zip(cells, ins) if ok]
        return any(ks) and not all(ks)

    for i in range(nu + 1):
        for j in range(nv + 1):
            p = P(i, j).copy()
            if hole_edge(i, j):
                # splinter: push the point along the surface u direction by a random amount (spiky edge)
                du = S(min(1, i / nu + 0.02), j / nv) - S(max(0, i / nu - 0.02), j / nv)
                if du.length > 0:
                    p += du.normalized() * r.uniform(-0.45, 0.45) * (1.0 / nu) * 8
            outer[(i, j)] = bm.verts.new(R(*p))
            q = inset(P(i, j), i, j)
            inner[(i, j)] = bm.verts.new(R(*q))
    vpos = {}
    for (i, j), v in outer.items():
        vpos[v] = ("o", P(i, j))
    for (i, j), v in inner.items():
        vpos[v] = ("i", P(i, j))

    def face(vs, mode):
        try:
            f = bm.faces.new(vs)
        except ValueError:
            return
        for loop in f.loops:
            kind, p = vpos[loop.vert]
            if mode == "out":
                loop[uvl].uv = outer_uv(p)
            else:
                loop[uvl].uv = inner_uv(p)

    def kept(i, j):
        return 0 <= i < nu and 0 <= j < nv and keep[i][j]

    for i in range(nu):
        for j in range(nv):
            if not keep[i][j]:
                continue
            face([outer[(i, j)], outer[(i + 1, j)], outer[(i + 1, j + 1)], outer[(i, j + 1)]], "out")
            face([inner[(i, j + 1)], inner[(i + 1, j + 1)], inner[(i + 1, j)], inner[(i, j)]], "in")
            # walls where the neighbour is missing (panel border or hole)
            if not kept(i - 1, j):
                face([outer[(i, j)], outer[(i, j + 1)], inner[(i, j + 1)], inner[(i, j)]], "in")
            if not kept(i + 1, j):
                face([outer[(i + 1, j + 1)], outer[(i + 1, j)], inner[(i + 1, j)], inner[(i + 1, j + 1)]], "in")
            if not kept(i, j - 1):
                face([outer[(i + 1, j)], outer[(i, j)], inner[(i, j)], inner[(i + 1, j)]], "in")
            if not kept(i, j + 1):
                face([outer[(i, j + 1)], outer[(i + 1, j + 1)], inner[(i + 1, j + 1)], inner[(i, j + 1)]], "in")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    o.data.materials.append(hull_mat)
    for p in me.polygons:
        p.use_smooth = True
    me.use_auto_smooth = True
    me.auto_smooth_angle = math.radians(35)
    return o


def to_center(o, roblox_center):
    """Put the object's origin on the part centre Ship.luau uses, so code can place it with the part's CFrame."""
    bpy.context.scene.cursor.location = R(*roblox_center)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")


def hull_ref(p):
    return Vector((0, p.y, max(-28, min(28, p.z))))


# ---------------------------------------------------------------- build every panel, intact and broken
records = []
intact, broken = [], []


def build(kind, key, S, nu, nv, thick, center, ref=hull_ref, inner_uv=uv_in, outer_uv=uv_out):
    name = f"{kind}_{key}"
    seed = sum(ord(c) * (k + 1) for k, c in enumerate(name)) % 100000
    a = panel(name, S, nu, nv, thick, ref, False, inner_uv, outer_uv, seed)
    b = panel(name + "_Broken", S, nu, nv, thick, ref, True, inner_uv, outer_uv, seed)
    for o in (a, b):
        to_center(o, center)
    intact.append(a)
    broken.append(b)
    records.append({"kind": kind, "key": key, "part_center": list(center), "mesh": a.name, "broken_mesh": b.name})


for s, sname in ((-1, "P"), (1, "S")):
    for col in range(1, 11):
        zc = -33 + 6 * col
        for row, (y0, y1) in enumerate(ROWS, start=1):
            S = (lambda s, zc, y0, y1: lambda u, v: side_pt(s, zc - 3 + 6 * u, y0 + (y1 - y0) * v))(s, zc, y0, y1)
            nv = 3 if row == 1 else 2
            build("Plank", f"{sname}_C{col:02d}_R{row}", S, 2, nv, 1.0, (s * 8.5, (y0 + y1) / 2, zc))
        # bulwark (rail) panels on top of the deck edge; the game leaves some columns open (gun ports, ladders)
        Sb = (lambda s, zc: lambda u, v: Vector((s * (halfw(15, zc) - 0.15), 15 + 2.5 * v, zc - 3 + 6 * u)))(s, zc)
        build("Bulwark", f"{sname}_C{col:02d}", Sb, 2, 1, 0.6, (s * 8.7, DECK_Y + 1.25, zc))
    for row, (y0, y1) in enumerate(ROWS, start=1):
        S = (lambda s, y0, y1: lambda u, v: bow_pt(s, u, y0 + (y1 - y0) * v))(s, y0, y1)
        a, b = Vector((s * 8.5, 0, -30)), Vector((s * 0.4, 0, -46.4))
        mid = (a + b) / 2
        build("BowPlank", f"{sname}_R{row}", S, 8, 3 if row == 1 else 2, 1.0, (mid.x, (y0 + y1) / 2, mid.z))
    Sbb = (lambda s: lambda u, v: bow_pt(s, u, 14) * 1 + Vector((0, 1 + 2.5 * v, 0)) - Vector((s * 0.15 * (1 - u), 0, 0)))(s)
    a, b = Vector((s * 8.5, 0, -30)), Vector((s * 0.4, 0, -46.4))
    mid = (a + b) / 2
    build("BowBulwark", sname, Sbb, 8, 1, 0.6, (mid.x, DECK_Y + 1.25, mid.z))
for i in (-1, 0, 1):
    for row, (y0, y1) in enumerate(ROWS, start=1):
        S = (lambda i, y0, y1: lambda u, v: stern_pt((i * 6 - 3 + 6 * u) / 9, y0 + (y1 - y0) * v))(i, y0, y1)
        build("SternPlank", f"X{i + 1}_R{row}", S, 3, 2, 1.0, (i * 6, (y0 + y1) / 2, 30.5), ref=lambda p: Vector((0, p.y, 20)))
# deck tiles (the game skips the centre tile of hatch columns 1 and 4, and some never break)
for col in range(1, 11):
    zc = -33 + 6 * col
    for j in (-1, 0, 1):
        x0 = j * 16 / 3 - 8 / 3
        S = (lambda x0, zc: lambda u, v: Vector((x0 + 16 / 3 * v, DECK_Y, zc - 3 + 6 * u)))(x0, zc)
        build("DeckPlank", f"C{col:02d}_J{j + 1}", S, 2, 2, 1.0, (j * 16 / 3, DECK_Y - 0.5, zc), ref=lambda p: Vector((p.x, 0, p.z)), inner_uv=uv_deck, outer_uv=uv_deck)

# ---------------------------------------------------------------- loose splinters (flying debris when a panel breaks)
splinters = []
for n in range(4):
    r2 = random.Random(100 + n)
    L = r2.uniform(1.6, 3.2)
    w = r2.uniform(0.25, 0.5)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UV")
    # a flat jagged shard: a strip whose two ends are cut into points
    left = [Vector((-w / 2 + r2.uniform(-0.05, 0.05), 0, t * L)) for t in (0, 0.35, 0.7, 1)]
    right = [Vector((w / 2 + r2.uniform(-0.05, 0.05), 0, t * L)) for t in (0, 0.35, 0.7, 1)]
    left[0].z -= r2.uniform(0.1, 0.5)
    right[-1].z += r2.uniform(0.2, 0.7)
    th = 0.18
    vs_top = [bm.verts.new(R(p.x, th / 2, p.z)) for p in left + list(reversed(right))]
    vs_bot = [bm.verts.new(R(p.x, -th / 2, p.z)) for p in left + list(reversed(right))]
    ft = bm.faces.new(vs_top)
    fb = bm.faces.new(list(reversed(vs_bot)))
    k = len(vs_top)
    for a in range(k):
        bm.faces.new((vs_top[a], vs_top[(a + 1) % k], vs_bot[(a + 1) % k], vs_bot[a]))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for f in bm.faces:
        for loop in f.loops:
            loop[uvl].uv = (0.5 + loop.vert.co.y * 0.02, 0.1)  # raw-wood strip of the atlas
    me = bpy.data.meshes.new(f"Splinter{n + 1}")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(f"Splinter{n + 1}", me)
    scene.collection.objects.link(o)
    o.data.materials.append(hull_mat)
    to_center(o, (0, 0, L / 2))
    splinters.append(o)


# ---------------------------------------------------------------- export + manifest
def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, name + ".fbx"),
        use_selection=True,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        bake_space_transform=True,
        path_mode="COPY",
        embed_textures=True,
    )
    print("EXPORT", name, len(objs), "meshes", sum(tri_count(o) for o in objs), "tris")


def bbox_center_offset(o):
    ws = [o.matrix_world @ v.co for v in o.data.vertices]
    lo = Vector((min(p.x for p in ws), min(p.y for p in ws), min(p.z for p in ws)))
    hi = Vector((max(p.x for p in ws), max(p.y for p in ws), max(p.z for p in ws)))
    c = (lo + hi) / 2 - o.location
    return [round(c.x, 4), round(c.z, 4), round(-c.y, 4)]


for rec in records:
    a = bpy.data.objects[rec["mesh"]]
    b = bpy.data.objects[rec["broken_mesh"]]
    rec["triangles"] = tri_count(a)
    rec["broken_triangles"] = tri_count(b)
    rec["mesh_center_offset"] = bbox_center_offset(a)
    rec["broken_center_offset"] = bbox_center_offset(b)
export(intact, "HullPanels")
export(broken, "HullPanelsBroken")
export(splinters, "Splinters")
with open(os.path.join(OUT, "manifest_hull.json"), "w") as f:
    json.dump({"units": "studs", "note": "offsets are MeshPart centre minus the Ship.luau part centre, in hull space", "looks": list(LOOKS), "panels": records}, f, indent=1)
print("INTACT_TRIS", sum(tri_count(o) for o in intact))

# ---------------------------------------------------------------- preview: the Roman look, a few panels broken
for o in broken + splinters:
    o.hide_render = True
show_broken = {"Plank_S_C04_R2", "Plank_S_C05_R1", "Bulwark_S_C06", "DeckPlank_C03_J2", "BowPlank_S_R3"}
for o in intact:
    if o.name in show_broken:
        o.hide_render = True
        bpy.data.objects[o.name + "_Broken"].hide_render = False
# a dark core so holes show the hold, as in the game
core = K.Group("Core")
dark = K.Swatch("Hold", (30, 22, 16), "Wood")
core.box((15, 13.6, 59), (0, 7.2, 0), dark, bevel=0)
# water
bpy.ops.mesh.primitive_plane_add(size=600, location=R(0, 0.8, 0))
wm = bpy.data.materials.new("Water")
wm.use_nodes = True
wb = wm.node_tree.nodes["Principled BSDF"]
wb.inputs["Base Color"].default_value = (0.03, 0.18, 0.32, 1)
wb.inputs["Roughness"].default_value = 0.05
wb.inputs["Transmission"].default_value = 0.6
bpy.context.object.data.materials.append(wm)
K.preview(os.path.join(OUT, os.environ.get("PREVIEW_NAME", "preview_hull.png")), target=tuple(float(v) for v in os.environ.get("TGT", "0,8,-20").split(",")), cam_offset=tuple(float(v) for v in os.environ.get("CAM", "46,20,-46").split(",")), lens=40, ground=False, samples=int(os.environ.get("SAMPLES", "64")))
print("DONE")
