import bpy, sys, os, math
import numpy as np
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import rbxkit as K

OUT = os.environ.get("SHIELDWALL_OUT", os.path.join(os.environ.get("TEMP", "/tmp"), "shieldwall_models"))
SAMPLES = int(os.environ.get("SAMPLES", "64"))
ONLY = os.environ.get("ONLY", "")

TEAMS = {"Crimson": (150, 30, 30), "Azure": (34, 72, 152)}
GOLD = (220, 176, 66)
STONE = (205, 196, 178)
WOOD = (110, 76, 48)
BRONZE = (128, 90, 42)


def rbox(g, size, center, sw, bevel=0.05, rot=(0, 0, 0), name="Box"):
    o = g.box(size, (0, 0, 0), sw, bevel=bevel, rot=rot, name=name)
    o.location += K.R(*center)
    return o


def image_swatch(name, rgb, pixels, w, h, axes, size, material="Fabric"):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    b = N["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.85
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs["Vector"])
    comb = N.new("ShaderNodeCombineXYZ")
    for src, dst, sz in zip(axes, ("X", "Y"), size):
        mul = N.new("ShaderNodeMath")
        mul.operation = "MULTIPLY_ADD"
        mul.inputs[1].default_value = 1 / sz[1]
        mul.inputs[2].default_value = -sz[0] / sz[1]
        L.new(sep.outputs[src], mul.inputs[0])
        L.new(mul.outputs[0], comb.inputs[dst])
    im = bpy.data.images.new(name + "Img", w, h)
    im.pixels = pixels.ravel()
    im.pack()
    it = N.new("ShaderNodeTexImage")
    it.image = im
    it.extension = "EXTEND"
    L.new(comb.outputs["Vector"], it.inputs["Vector"])
    L.new(it.outputs["Color"], b.inputs["Base Color"])
    sw = K.Swatch(name + "Sw", rgb, material)
    sw.mat = m
    return sw


def cloth_pixels(team, cw, ch, seed):
    ppu = 120
    w, h = int(cw * ppu), int(ch * ppu)
    xs = (np.arange(w) + 0.5) / ppu - cw / 2
    ys = (np.arange(h) + 0.5) / ppu - ch / 2
    X, Y = np.meshgrid(xs, ys)
    ax = np.abs(X)
    paint = np.array(TEAMS[team]) / 255.0
    gold = np.zeros_like(X, dtype=bool)
    gold |= np.abs(np.maximum(ax - (cw / 2 - 0.16), np.abs(Y - 0.1) - (ch / 2 - 0.36))) < 0.04
    gold |= Y < -ch / 2 + 0.28
    for i in range(10):
        t = math.radians(-80 + i * 17)
        for off, tilt in ((-0.05, -0.3), (0.05, 0.3)):
            r = 0.72 + off
            for s in (-1, 1):
                cx, cy = s * r * math.cos(t), 0.2 + r * math.sin(t)
                ang = t + math.pi / 2 + tilt
                if s < 0:
                    ang = math.pi - ang
                ca, sa = math.cos(ang), math.sin(ang)
                u = (X - cx) * ca + (Y - cy) * sa
                v = -(X - cx) * sa + (Y - cy) * ca
                gold |= (np.abs(u) / 0.11) ** 2.2 + (np.abs(v) / 0.04) ** 2.2 < 1
    gold |= np.hypot(X, Y - 0.2) < 0.3
    img = np.where(gold[..., None], np.array(GOLD) / 255.0, paint).astype(np.float32)
    fringe = (Y < -ch / 2 + 0.28) & (np.abs(((X + 0.06) % 0.12) - 0.06) < 0.012)
    img = np.where(fringe[..., None], img * 0.6, img)
    fold = 0.88 + 0.12 * np.sin(X * 9.0 + np.sin(Y * 1.3) * 0.8)
    img *= fold[..., None]
    img = K.weather_np(img, X, Y, seed=seed, amount=0.3)
    return np.concatenate([np.clip(img, 0, 1), np.ones((h, w, 1), np.float32)], axis=2), w, h


def build_standard(team):
    g = K.Group("Standard_" + team)
    cw, ch = 3.0, 4.0
    pix, w, h = cloth_pixels(team, cw, ch, seed=len(team))
    cloth = image_swatch("Cloth" + team, TEAMS[team], pix, w, h, ("Y", "Z"), ((-cw / 2, cw), (-ch / 2, ch)))
    wood = K.painted("SWood" + team, (84, 58, 38), "wood")
    gold = K.painted("SGold" + team, GOLD, "bronze", rough=0.35)
    n = 14
    verts, faces = [], []
    for i in range(n + 1):
        z = -cw / 2 + cw * i / n
        x = 0.12 * math.sin(i / n * math.pi * 2.0)
        verts += [(x + 0.06, -ch / 2, z), (x + 0.06, ch / 2, z), (x - 0.06, ch / 2, z), (x - 0.06, -ch / 2, z)]
    for i in range(n):
        a, b = i * 4, (i + 1) * 4
        for k in range(4):
            faces.append((a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k))
    faces.append((0, 3, 2, 1))
    faces.append((n * 4, n * 4 + 1, n * 4 + 2, n * 4 + 3))
    g.mesh(verts, faces, cloth, name="Cloth")
    g.cyl(cw + 0.5, 0.16, (0, ch / 2 + 0.1, 0), "z", gold, seg=10, name="Crossbar")
    for s in (-1, 1):
        g.ball(0.3, (0, ch / 2 + 0.1, s * (cw / 2 + 0.3)), gold, seg=10, name="BarEnd")
    g.cyl(10.6, 0.24, (-0.3, -2.7, 0), "y", wood, seg=10, name="Pole")
    g.lathe([(0, 0.0), (0.001, 0.14), (0.25, 0.18), (0.4, 0.1), (0.5, 0)], (-0.3, ch / 2 + 0.55, 0), (0, 1, 0), gold, seg=12, name="Knob")
    eagle_y = ch / 2 + 1.25
    g.lathe([(0, 0.0), (0.001, 0.12), (0.3, 0.15), (0.6, 0.1), (0.7, 0)], (-0.3, eagle_y - 0.3, 0), (0, 1, 0), gold, seg=10, name="EagleBody")
    g.ball(0.26, (-0.3, eagle_y + 0.5, 0), gold, seg=10, name="EagleHead")
    g.lathe([(0, 0.08), (0.2, 0)], (-0.3, eagle_y + 0.5, -0.12), (0, 0, -1), gold, seg=6, name="Beak")
    for s in (-1, 1):
        for i in range(3):
            rbox(g, (0.1, 0.22, 0.9 - i * 0.18), (-0.3 + 0.035 * (i - 1), eagle_y + 0.12 + i * 0.13 + (0.9 - i * 0.18) * 0.28, s * (0.12 + (0.9 - i * 0.18) * 0.42)), gold, bevel=0.03, rot=(s * math.radians(-34), 0, 0), name="Wing")
    for s in (-1, 1):
        g.cyl(1.0, 0.06, (0, ch / 2 - 0.4, s * (cw / 2 + 0.3)), "y", gold, seg=6, name="Cord")
    return g


def build_gate():
    g = K.Group("Gate")
    stone = K.painted("Marble", STONE, "plain", material="Marble")
    trim = K.painted("MarbleTrim", (186, 176, 158), "plain", material="Marble")
    bronze = K.painted("GateBronze", BRONZE, "bronze", rough=0.4)
    for s in (-1, 1):
        z = s * 11.5
        g.box((4.2, 1.2, 4.2), (0, 0.6, z), trim, bevel=0.1, name="Plinth")
        g.lathe([(0, 1.55), (0.35, 1.55), (0.55, 1.35), (0.7, 1.32)], (0, 1.2, z), (0, 1, 0), trim, seg=20, name="Torus")
        g.lathe([(0, 1.3), (13.6, 1.18), (14.0, 1.18)], (0, 1.9, z), (0, 1, 0), stone, seg=20, name="Shaft")
        for k in range(10):
            a = 2 * math.pi * k / 10
            g.box((0.16, 13.2, 0.16), (math.cos(a) * 1.22, 8.6, z + math.sin(a) * 1.22), trim, bevel=0.0, name="Flute")
        g.lathe([(0, 1.18), (0.3, 1.3), (0.7, 1.7), (0.75, 0)], (0, 15.9, z), (0, 1, 0), trim, seg=20, name="Echinus")
        g.box((3.8, 1.4, 3.8), (0, 17.3, z), stone, bevel=0.08, name="Abacus")
    g.box((4.0, 1.2, 27.0), (0, 18.6, 0), trim, bevel=0.06, name="Architrave")
    g.box((3.6, 1.2, 26.4), (0, 19.8, 0), stone, bevel=0.04, name="Frieze")
    g.box((4.6, 0.6, 28.0), (0, 20.7, 0), trim, bevel=0.08, name="Cornice")
    for k in range(-6, 7):
        g.box((0.25, 0.9, 0.5), (-1.85, 19.8, k * 2.0), trim, bevel=0.03, name="Triglyph")
    n = 18
    for i in range(n):
        a0, a1 = math.pi * i / n, math.pi * (i + 1) / n
        am = (a0 + a1) / 2
        r = 9.6
        c = (0, 8.0 + r * math.sin(am), -r * math.cos(am))
        L = 2 * (r + 0.55) * math.sin((a1 - a0) / 2) + 0.04
        rbox(g, (2.2 + 0.08 * (i % 2), 1.1, L), c, trim, bevel=0.04, rot=(am - math.pi / 2, 0, 0), name="Voussoir")
    g.box((0.5, 1.4, 1.0), (-1.3, 17.7, 0), bronze, bevel=0.1, name="Keystone")
    return g


def build_archer():
    g = K.Group("Archer")
    skin = K.painted("Skin", (214, 168, 128), "plain")
    tunic = K.painted("Tunic", (96, 88, 58), "cloth")
    leather = K.painted("Leather", (92, 60, 36), "plain")
    bronze = K.painted("ABronze", BRONZE, "bronze", rough=0.4)
    wood = K.painted("BowWood", (100, 66, 38), "wood")
    for s in (-1, 1):
        g.box((0.5, 1.5, 0.5), (0, 0.85, s * 0.34), skin, bevel=0.08, name="Leg")
        g.box((0.7, 0.35, 0.55), (-0.08, 0.18, s * 0.34), leather, bevel=0.08, name="Boot")
    g.lathe([(0, 0.0), (0.001, 0.62), (0.6, 0.55), (1.3, 0.62), (1.75, 0.66), (1.85, 0)], (0, 1.45, 0), (0, 1, 0), tunic, seg=12, name="Tunic")
    g.cyl(0.18, 1.3, (0, 2.0, 0), "y", leather, seg=12, name="Belt")
    g.ball(0.95, (0, 3.75, 0), skin, seg=14, name="Head")
    g.lathe([(0, 0.53), (0.25, 0.5), (0.55, 0.32), (0.8, 0.1), (0.95, 0)], (0, 3.82, 0), (0, 1, 0), bronze, seg=14, name="Helmet")
    g.cyl(0.08, 1.15, (0, 3.82, 0), "y", bronze, seg=14, name="Brim")
    rbox(g, (0.3, 0.75, 0.3), (-0.35, 2.75, -0.62), tunic, bevel=0.08, rot=(0, 0, math.radians(-70)), name="ArmBow")
    rbox(g, (0.3, 0.6, 0.3), (-0.3, 2.85, 0.55), tunic, bevel=0.08, rot=(math.radians(-25), 0, math.radians(-45)), name="ArmDraw")
    g.cyl(1.4, 0.42, (0.42, 2.7, 0.15), "y", leather, seg=10, name="Quiver")
    for k in range(4):
        g.cyl(0.4, 0.05, (0.42 + (k % 2) * 0.1 - 0.05, 3.55, 0.05 + (k // 2) * 0.12), "y", (wood), seg=5, name="Shaft")
    pts = []
    for i in range(13):
        t = -1 + 2 * i / 12
        pts.append((-1.0 - 0.38 * (1 - t * t), 2.75 + t * 1.75, -0.65))
    for p, q in zip(pts, pts[1:]):
        c = tuple((a + b) / 2 for a, b in zip(p, q))
        L = math.dist(p, q)
        ang = math.atan2(q[0] - p[0], q[1] - p[1])
        rbox(g, (0.14, L + 0.04, 0.14), c, wood, bevel=0.0, rot=(0, 0, -ang), name="Limb")
    g.cyl(3.5, 0.03, (-1.0, 2.75, -0.65), "y", leather, seg=4, name="String")
    return g


def build_tower():
    g = K.Group("ArcherTower")
    plank = K.painted("TPlank", (122, 86, 54), "plank")
    beam = K.painted("TBeam", WOOD, "wood")
    rope = K.painted("TRope", (150, 122, 80), "rope")
    g.box((8.0, 1.0, 24.0), (0, 11.5, 0), plank, bevel=0.06, name="Deck")
    for sx in (-1, 1):
        for sz in (-1, 0, 1):
            g.box((1.0, 12.0, 1.0), (sx * 3.4, 6.0, sz * 10.8), beam, bevel=0.08, name="Post")
    for sx in (-1, 1):
        for sz0, sz1 in ((-10.8, 0), (0, 10.8)):
            L = math.hypot(sz1 - sz0, 9.0)
            a = math.atan2(9.0, sz1 - sz0)
            for flip in (1, -1):
                rbox(g, (0.3, 0.6, L), (sx * (3.4 + 0.18 * flip), 6.0, (sz0 + sz1) / 2), beam, bevel=0.04, rot=(flip * a, 0, 0), name="Brace")
    for y in (3.0, 10.4):
        for sx in (-1, 1):
            g.box((0.6, 0.6, 22.6), (sx * 3.4, y, 0), beam, bevel=0.04, name="Rail")
    for k in range(-11, 12):
        h = 1.3 + 0.2 * ((k * 7) % 3)
        g.box((0.55, h, 0.95), (-3.9, 12.0 + h / 2, k * 1.0), plank, bevel=0.06, name="Stake")
        g.lathe([(0, 0.32), (0.4, 0)], (-3.9, 12.0 + h, k * 1.0), (0, 1, 0), plank, seg=4, name="Point")
    g.box((0.4, 0.4, 23.0), (-3.6, 13.0, 0), rope, bevel=0.0, name="Lash")
    for k in range(9):
        g.box((0.25, 0.25, 1.8), (4.2, 1.0 + k * 1.3, 0), beam, bevel=0.02, name="Rung")
    for s in (-1, 1):
        g.box((0.3, 12.4, 0.3), (4.2, 6.2, s * 0.9), beam, bevel=0.03, name="LadderSide")
    return g


def build_arrow():
    g = K.Group("Arrow")
    wood = K.painted("ArShaft", (140, 102, 62), "wood")
    iron = K.painted("ArIron", (90, 90, 96), "metal", rough=0.5)
    feather = K.painted("ArFeather", (226, 220, 204), "cloth")
    g.cyl(2.5, 0.07, (0, 0, 0.15), "z", wood, seg=6, name="Shaft")
    g.lathe([(0, 0.0), (0.001, 0.09), (0.1, 0.11), (0.45, 0)], (0, 0, -1.1), (0, 0, -1), iron, seg=4, name="Head")
    for k in range(3):
        a = 2 * math.pi * k / 3
        c = (math.cos(a) * 0.07, math.sin(a) * 0.07, 1.15)
        g.box((0.015 + 0.1 * abs(math.cos(a)), 0.015 + 0.1 * abs(math.sin(a)), 0.55), c, feather, bevel=0.0, name="Fletch")
    return g


def move(g, M):
    for o, _ in g.objs:
        o.matrix_world = M @ o.matrix_world


K.reset()
builders = {
    "Gate": build_gate,
    "ArcherTower": build_tower,
    "Archer": build_archer,
    "Arrow": build_arrow,
    "Standard_Crimson": lambda: build_standard("Crimson"),
    "Standard_Azure": lambda: build_standard("Azure"),
}
names = ONLY.split(",") if ONLY else list(builders)
groups = [builders[n]() for n in names]
if os.environ.get("EXPORT", "0") == "1":
    sizes = {"Gate": 1024, "ArcherTower": 1024, "Archer": 512, "Arrow": 256, "Standard_Crimson": 512, "Standard_Azure": 512}
    print("MANIFEST", K.finish_textured(groups, os.path.join(OUT, "props"), tex_size=sizes, tri_limit=12000))
else:
    place = {
        "Gate": (0, 0, 0),
        "ArcherTower": (26 - 8, 0, 0),
        "Archer": (26 - 8, 12, -2.25),
        "Arrow": (-6, 6, 2),
        "Standard_Crimson": (-14, 8, -5),
        "Standard_Azure": (-14, 8, 5),
    }
    for g in groups:
        x, y, z = place[g.name]
        M = Matrix.Translation(K.R(x, y, z))
        if g.name.startswith("Standard"):
            M = M @ Matrix.Rotation(math.radians(90), 4, "Z")
        move(g, M)
    bpy.ops.object.light_add(type="AREA", location=K.R(-30, 30, 20))
    bpy.context.object.data.energy = 30000
    bpy.context.object.data.size = 20
    bpy.context.object.rotation_euler = (math.radians(55), 0, math.radians(-120))
    close = os.environ.get("VIEW") == "close"
    K.preview(
        os.path.join(OUT, "concepts", "props_close.png" if close else "props.png"),
        target=(-14, 10, 0) if close else (2, 8, 0),
        cam_offset=(-12, 1, 8) if close else (-42, 14, 34),
        lens=40, res=(1800, 1100), samples=SAMPLES, ground_rgb=(168, 140, 100))
