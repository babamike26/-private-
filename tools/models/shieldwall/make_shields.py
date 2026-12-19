import bpy, sys, os, math
import numpy as np
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import rbxkit as K

DESIGN = os.environ.get("DESIGN", "ALL")
OUT = os.environ.get("SHIELDWALL_OUT", os.path.join(os.environ.get("TEMP", "/tmp"), "shieldwall_models"))
SAMPLES = int(os.environ.get("SAMPLES", "64"))

TEAMS = {
    "Crimson": dict(paint=(150, 30, 30), seed=3),
    "Azure": dict(paint=(34, 72, 152), seed=7),
}
GOLD = (220, 176, 66)
WEAR = 0.6

SW, SH = 3.0, 4.4
SAG = 0.28
CURVE_R = (SW * SW / 4 + SAG * SAG) / (2 * SAG)
X0 = 0.09
BOARD = 0.12


def front_x(u):
    return X0 - (CURVE_R - math.sqrt(CURVE_R * CURVE_R - u * u))


def dilate(mask, r):
    out = mask.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dx * dx + dy * dy <= r * r:
                out |= np.roll(np.roll(mask, dy, 0), dx, 1)
    return out


def emblem_mask(design, X, Z):
    ax, az = np.abs(X), np.abs(Z)

    def seg(px, pz, a, b, wd):
        a, b = np.array(a), np.array(b)
        d = b - a
        t = np.clip(((px - a[0]) * d[0] + (pz - a[1]) * d[1]) / (d @ d), 0, 1)
        return np.hypot(px - (a[0] + t * d[0]), pz - (a[1] + t * d[1])) < wd / 2

    def tri(px, pz, p, q, r):
        def side(a, b):
            return (px - a[0]) * (b[1] - a[1]) - (pz - a[1]) * (b[0] - a[0])

        s1, s2, s3 = side(p, q), side(q, r), side(r, p)
        return ((s1 >= 0) & (s2 >= 0) & (s3 >= 0)) | ((s1 <= 0) & (s2 <= 0) & (s3 <= 0))

    def ell(px, pz, c, ang, a, b, p=2.6):
        ca, sa = math.cos(ang), math.sin(ang)
        u = (px - c[0]) * ca + (pz - c[1]) * sa
        v = -(px - c[0]) * sa + (pz - c[1]) * ca
        return (np.abs(u) / a) ** p + (np.abs(v) / b) ** p < 1

    def border(n, step=0.09, wd=0.022):
        m = np.zeros_like(X, dtype=bool)
        for k in range(n):
            m |= np.abs(np.maximum(ax - (SW / 2 - 0.2 - k * step), az - (SH / 2 - 0.2 - k * step))) < wd
        return m

    g = np.zeros_like(X, dtype=bool)
    if design == "A":
        nx, nz = ax * 2.3 / SW, az * 3.0 / SH
        for i in range(6):
            a = math.radians(2 + i * 5.0)
            L = 0.66 - i * 0.06
            cx, cz = math.cos(a), math.sin(a)
            rx, rz = 0.55 - i * 0.045, 0.045 + i * 0.118
            g |= ell(nx, nz, (rx + cx * L / 2, rz + cz * L / 2), a, L / 2, 0.05)
        g |= seg(nx, nz, (0, 0.62), (0, 1.12), 0.06)
        g |= seg(nx, nz, (0, 0.78), (0.11, 0.68), 0.04)
        g |= seg(nx, nz, (0, 0.97), (0.11, 0.87), 0.04)
        g |= tri(nx, nz, (-0.001, 1.3), (0.11, 1.1), (-0.001, 1.1))
        pts = [(0.44, 0.86), (0.60, 0.94), (0.55, 1.02), (0.74, 1.10)]
        for p, q in zip(pts, pts[1:]):
            g |= seg(nx, nz, p, q, 0.05)
        g |= tri(nx, nz, (0.86, 1.22), (0.78, 1.02), (0.68, 1.13))
        g |= border(1)
    elif design == "B":
        for side in (-1, 1):
            for i in range(9):
                t = math.radians(-78 + i * 17)
                for off, tilt in ((-0.06, -0.5), (0.06, 0.5)):
                    r = 0.86 + off
                    c = (side * r * math.cos(t), r * math.sin(t))
                    ang = t + math.pi / 2 + tilt * 0.6
                    if side < 0:
                        ang = math.pi - ang
                    g |= ell(X, Z, c, ang, 0.13, 0.05, 2.2)
        g |= seg(X, Z, (-0.18, -0.95), (0.18, -0.85), 0.05) | seg(X, Z, (0.18, -0.95), (-0.18, -0.85), 0.05)
        g |= ell(X, Z, (0, 1.38), math.pi / 2, 0.24, 0.11)
        g |= ell(X, Z, (0, 1.66), 0, 0.09, 0.09, 2)
        g |= tri(X, Z, (0.07, 1.68), (0.2, 1.62), (0.07, 1.6))
        for k in (-1, 0, 1):
            g |= ell(X, Z, (k * 0.07, 1.12), math.pi / 2 + k * 0.35, 0.16, 0.045)
        for i in range(6):
            a = math.radians(12 + i * 10)
            L = 0.72 - i * 0.06
            g |= ell(ax, Z, (0.1 + math.cos(a) * L / 2, 1.42 + math.sin(a) * L / 2), a, L / 2, 0.055)
        for side in (-1, 1):
            pts = [(0.22, -1.05), (0.42, -1.25), (0.34, -1.38), (0.56, -1.62)]
            for p, q in zip(pts, pts[1:]):
                g |= seg(X * side, Z, p, q, 0.06)
            g |= tri(X * side, Z, (0.66, -1.78), (0.5, -1.58), (0.64, -1.52))
        g |= border(1)
    else:
        g |= (ax < 0.16) | (az < 0.16)
        g |= border(2, step=0.11, wd=0.035)
        for sx in (-1, 1):
            for sz in (-1, 1):
                g |= np.hypot(X - sx * 0.82, Z - sz * 1.42) < 0.12
    return g


def face_image(design, team):
    look = TEAMS[team]
    ppu = 300
    w, h = int(SW * ppu), int(SH * ppu)
    xs = (np.arange(w) + 0.5) / ppu - SW / 2
    zs = (np.arange(h) + 0.5) / ppu - SH / 2
    X, Z = np.meshgrid(xs, zs)
    ax, az = np.abs(X), np.abs(Z)
    gold = emblem_mask(design, X, Z)
    paint = np.array(look["paint"]) / 255.0
    gcol = np.array(GOLD) / 255.0
    img = np.where(gold[..., None], gcol, paint).astype(np.float32)
    outline = dilate(gold, 4) & ~gold
    img = np.where(outline[..., None], paint * 0.55, img)
    rs = np.random.RandomState(look["seed"])

    def vnoise(f, oct_=5):
        n = np.zeros_like(X)
        for k in range(oct_):
            a = rs.uniform(0, 6.28, 3)
            fx, fy = rs.uniform(0.7, 1.3, 2) * f * (1.8**k)
            n += np.sin(X * fx + a[0] + np.sin(Z * fy * 0.7 + a[1])) * np.sin(Z * fy + a[2]) / (1.5**k)
        return n / 2.0

    seam = np.abs(((X + 0.25) % 0.5) - 0.25) < 0.006
    img *= np.where(seam, 0.84, 1.0)[..., None]
    edge = np.clip(1 - np.minimum(SW / 2 - ax, SH / 2 - az) / 0.4, 0, 1)
    chip = vnoise(4.5) + 0.35 * vnoise(15, 3) + edge * 0.55
    bare = chip > (1.08 - 0.3 * WEAR)
    wood = np.array((98, 70, 46)) / 255.0
    img = np.where(bare[..., None], wood * (0.85 + 0.3 * vnoise(9, 2)[..., None]), img)
    rub = (vnoise(7.0) > (0.95 - 0.2 * WEAR)) & gold & ~bare
    img = np.where(rub[..., None], paint * 0.9, img)
    for _ in range(int(2 + 5 * WEAR)):
        cx, cz = rs.uniform(-1.2, 1.2), rs.uniform(-1.9, 1.9)
        a = rs.uniform(-1.2, 1.2)
        L = rs.uniform(0.3, 1.0)
        u = (X - cx) * math.cos(a) + (Z - cz) * math.sin(a)
        v = -(X - cx) * math.sin(a) + (Z - cz) * math.cos(a)
        taper = np.clip(1 - (u / (L / 2)) ** 2, 0, 1)
        img = np.where((np.abs(v) < 0.012 * taper)[..., None], img * 0.4, img)
        img = np.where((np.abs(v - 0.018) < 0.006 * taper)[..., None], np.clip(img * 1.3 + 0.05, 0, 1), img)
    img = K.weather_np(img, X, Z, seed=look["seed"], amount=0.45 * WEAR)
    img *= np.clip((np.hypot(X, Z) - 0.5) / 0.12, 0.55, 1)[..., None]
    rgba = np.concatenate([np.clip(img, 0, 1), np.ones((h, w, 1), np.float32)], axis=2)
    im = bpy.data.images.new("Face" + design + team, w, h)
    im.pixels = rgba.ravel()
    im.pack()
    return im


def board_material(design, team):
    m = bpy.data.materials.new("Board" + design + team)
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.7
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs["Vector"])
    comb = N.new("ShaderNodeCombineXYZ")
    for src, dst, size in (("Y", "X", SW), ("Z", "Y", SH)):
        mul = N.new("ShaderNodeMath")
        mul.operation = "MULTIPLY_ADD"
        mul.inputs[1].default_value = 1 / size
        mul.inputs[2].default_value = 0.5
        L.new(sep.outputs[src], mul.inputs[0])
        L.new(mul.outputs[0], comb.inputs[dst])
    it = N.new("ShaderNodeTexImage")
    it.image = face_image(design, team)
    it.extension = "EXTEND"
    L.new(comb.outputs["Vector"], it.inputs["Vector"])
    wave = N.new("ShaderNodeTexWave")
    wave.bands_direction = "Y"
    wave.inputs["Scale"].default_value = 2.0
    wave.inputs["Distortion"].default_value = 1.2
    wave.inputs["Detail"].default_value = 3
    L.new(tc.outputs["Object"], wave.inputs["Vector"])
    ramp = N.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = K._srgb((58, 40, 28))
    ramp.color_ramp.elements[1].color = K._srgb((108, 78, 50))
    L.new(wave.outputs["Fac"], ramp.inputs["Fac"])
    nsep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Normal"], nsep.inputs["Vector"])
    gt = N.new("ShaderNodeMath")
    gt.operation = "GREATER_THAN"
    gt.inputs[1].default_value = 0.3
    L.new(nsep.outputs["X"], gt.inputs[0])
    mix = N.new("ShaderNodeMixRGB")
    L.new(gt.outputs[0], mix.inputs["Fac"])
    L.new(ramp.outputs["Color"], mix.inputs["Color1"])
    L.new(it.outputs["Color"], mix.inputs["Color2"])
    L.new(mix.outputs["Color"], b.inputs["Base Color"])
    sw = K.Swatch("BoardSw" + design + team, TEAMS[team]["paint"], "Wood")
    sw.mat = m
    return sw


def curved_slab(g, u0, u1, v0, v1, proud, thick, n, sw, name):
    verts, faces = [], []
    for i in range(n + 1):
        u = u0 + (u1 - u0) * i / n
        xf = front_x(u) + proud
        verts += [(xf, v0, u), (xf, v1, u), (xf - thick, v1, u), (xf - thick, v0, u)]
    for i in range(n):
        a, b = i * 4, (i + 1) * 4
        for k in range(4):
            faces.append((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k))
    faces.append((0, 3, 2, 1))
    e = n * 4
    faces.append((e, e + 1, e + 2, e + 3))
    return g.mesh(verts, faces, sw, name=name, smooth=True)


def build_shield(design, team, name=None):
    tag = design + team
    g = K.Group(name or ("Shield" + tag))
    board = board_material(design, team)
    bronze = K.painted("Bronze" + tag, (128, 90, 42), "bronze", rough=0.45)
    wood = K.painted("Wood" + tag, (84, 58, 38), "plain")
    curved_slab(g, -SW / 2, SW / 2, -SH / 2, SH / 2, 0, BOARD, 16, board, "Board")
    for s in (-1, 1):
        va, vb = sorted((s * (SH / 2 - 0.1), s * (SH / 2 + 0.05)))
        curved_slab(g, -SW / 2 - 0.05, SW / 2 + 0.05, va, vb, 0.035, BOARD + 0.07, 16, bronze, "RimEnd")
        ua, ub = sorted((s * (SW / 2 - 0.1), s * (SW / 2 + 0.05)))
        curved_slab(g, ua, ub, -SH / 2 + 0.1, SH / 2 - 0.1, 0.035, BOARD + 0.07, 2, bronze, "RimSide")
    g.lathe(
        [(0, 0.62), (0.04, 0.62), (0.06, 0.46), (0.11, 0.44), (0.17, 0.34), (0.21, 0.19), (0.225, 0)],
        (X0, 0, 0),
        (1, 0, 0),
        bronze,
        seg=20,
        name="Boss",
    )
    back = X0 - BOARD
    for v in (-1.3, 1.3):
        curved_slab(g, -SW / 2 + 0.12, SW / 2 - 0.12, v - 0.11, v + 0.11, -BOARD, 0.06, 12, wood, "Batten")
    g.cyl(0.9, 0.14, (back - 0.24, 0, 0), "z", wood, seg=8, name="Grip")
    for s in (-1, 1):
        g.box((0.26, 0.14, 0.12), (back - 0.12, 0, s * 0.42), bronze, bevel=0.02, name="GripPost")
    return g


def move(g, M):
    for o, _ in g.objs:
        o.matrix_world = M @ o.matrix_world


def key_light(loc, rot, energy=1400):
    bpy.ops.object.light_add(type="AREA", location=loc)
    lt = bpy.context.object
    lt.data.energy = energy
    lt.data.size = 10
    lt.rotation_euler = rot


K.reset()
if DESIGN == "ALL":
    for i, d in enumerate("ABC"):
        for j, team in enumerate(TEAMS):
            sh = build_shield(d, team)
            by = (i - 1) * 8.4 + (j - 0.5) * 3.7
            move(sh, Matrix.Translation((0, by, SH / 2 + 0.05)) @ Matrix.Rotation(math.radians(-14 + 28 * j), 4, "Z"))
    key_light((14, 6, 9), (math.radians(60), 0, math.radians(110)))
    os.makedirs(os.path.join(OUT, "concepts"), exist_ok=True)
    K.preview(
        os.path.join(OUT, "concepts", "shields_ABC.png"),
        target=(0, 2.3, 0),
        cam_offset=(38, 2.5, 0),
        lens=50,
        res=(2000, 760),
        samples=SAMPLES,
        ground_rgb=(168, 140, 100),
    )
else:
    groups = [build_shield(DESIGN, team, "Scutum_" + team) for team in TEAMS]
    if os.environ.get("EXPORT", "0") == "1":
        print("MANIFEST", K.finish_textured(groups, os.path.join(OUT, "shields"), tex_size=1024, tri_limit=4000))
