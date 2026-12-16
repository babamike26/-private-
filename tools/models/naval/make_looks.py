# Fleet-look ornaments v2: carved figureheads that follow the line of the bow, and a galley oar.
#   blender -b --factory-startup -P make_looks.py
# Figureheads sit on the stem under the bowsprit: origin (0, 15.5, -47.6), facing -Z (ship forward). They are
# sculpted with metaballs (organic shapes), given carved-surface noise, decimated for phones and baked.
#   Roman: a bronze eagle diving forward, wings swept back along the bow
#   Greek: a carved wooden owl with folded wings
#   Pirate: an old ivory horned skull
#   Royal: a gilded carved lion, roaring
# The oar's origin is the oarlock (pivot); the shaft runs along -X from there (port side; mirror for starboard).
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, math, os, sys
from mathutils import Vector, noise

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K

OUT = os.path.join(os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "ship"), "looks")
os.makedirs(OUT, exist_ok=True)
K.reset()
R = K.R
scene = bpy.context.scene

BRONZE = K.painted("LkBronze", (112, 96, 62), "bronze")  # aged bronze, brown-green
OAKP = K.painted("LkOak", (120, 88, 58), "wood")
IVORY = K.painted("LkIvory", (186, 174, 146), "plain")
GILT = K.painted("LkGilt", (150, 120, 64), "bronze", rough=0.4)
DARK = K.painted("LkDark", (30, 26, 24), "plain")
WOOD = K.painted("LkWood", (104, 76, 50), "wood")
IRON = K.painted("LkIron", (60, 60, 64), "metal")

FH = Vector((0, 15.5, -47.6))
groups = []


def sculpt(g, name, blobs, swatch, target_tris, bumps=0.12, res=0.16):
    """blobs: list of (pos (Roblox, relative to the group origin), radius, negative?, stiffness)."""
    mb = bpy.data.metaballs.new(name)
    mb.resolution = res
    mb.render_resolution = res
    mb.threshold = 0.35  # lower threshold: neighbouring blobs melt into one carved form
    mo = bpy.data.objects.new(name, mb)
    scene.collection.objects.link(mo)
    for p, r, neg, stiff in blobs:
        e = mb.elements.new()
        e.co = R(*(Vector(p) + g.origin))
        e.radius = r * 1.05
        e.use_negative = neg
        e.stiffness = stiff
    bpy.ops.object.select_all(action="DESELECT")
    mo.select_set(True)
    bpy.context.view_layer.objects.active = mo
    bpy.ops.object.convert(target="MESH")
    o = bpy.context.object
    o.name = name
    for v in o.data.vertices:  # chisel marks: a carved, not moulded, surface
        v.co += v.normal * noise.noise(v.co * 2.2) * bumps
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if tris > target_tris:
        mod = o.modifiers.new("Dec", "DECIMATE")
        mod.ratio = target_tris / tris
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.materials.append(swatch.mat)
    g.objs.append((o, swatch))
    return o


def B(p, r, neg=False, stiff=2.0):
    return (p, r, neg, stiff)


def chain(a, b, r0, r1, n, stiff=2.0):
    a, b = Vector(a), Vector(b)
    n = max(n, int((b - a).length / (min(r0, r1) * 0.6)) + 2)  # dense enough to make one smooth limb
    return [B(tuple(a.lerp(b, k / (n - 1))), r0 + (r1 - r0) * k / (n - 1), False, stiff) for k in range(n)]


# ---------------------------------------------------------------- Roman: bronze eagle, diving forward
g = K.Group("FigureheadRoman", tuple(FH))
# Roman aquila: chest forward, head thrust out with a hooked beak, both wings raised up and back in a V
blobs = chain((0, -0.2, 1.0), (0, 0.6, -1.1), 1.3, 1.1, 6)  # body
blobs += chain((0, 0.7, -1.2), (0, 1.3, -1.8), 1.05, 0.95, 5)  # short thick neck
blobs += [B((0, 1.6, -2.2), 1.05), B((0, 1.3, -1.95), 0.95)]  # head
blobs += chain((0, 1.75, -2.85), (0, 1.5, -3.55), 0.55, 0.32, 6, stiff=3) + chain((0, 1.5, -3.55), (0, 0.95, -3.7), 0.32, 0.1, 5, stiff=3)  # hooked beak
blobs += [B((s * 0.5, 2.1, -2.6), 0.36, False, 3) for s in (-1, 1)]  # fierce brow
for s in (-1, 1):
    lead = [Vector((s * 0.9, 1.0, -0.5)), Vector((s * 2.4, 2.8, -0.1)), Vector((s * 3.6, 4.2, 0.6)), Vector((s * 4.5, 5.0, 1.4))]
    for a_, b_ in zip(lead, lead[1:]):  # thick leading edge of the wing
        blobs += chain(tuple(a_), tuple(b_), 0.55, 0.45, 5, stiff=2.4)
    for k in range(16):  # the wing web: a dense sheet between the leading edge and the trailing feathers
        t = k / 15
        a_ = lead[0].lerp(lead[3], t)
        b_ = a_ + Vector((s * 0.2, -1.3 - t * 0.5, 1.8 + t * 0.3))
        blobs += chain(tuple(a_), tuple(b_), 0.6, 0.5, 6, stiff=2.0)
    for k in range(11):  # long flight feathers, overlapping and fanned back
        t = k / 10
        a_ = lead[0].lerp(lead[3], 0.3 + t * 0.7) + Vector((s * 0.2, -1.2, 1.9))
        b_ = a_ + Vector((s * 0.4, -1.0 + t * 0.6, 1.6 + t * 0.6))
        blobs += chain(tuple(a_), tuple(b_), 0.45, 0.22, 6, stiff=2.2)
for k in range(5):  # tail fan against the stem
    a = (k - 2) * 0.28
    blobs += chain((0, -0.8, 1.4), (math.sin(a) * 1.3, -2.2, 2.6), 0.5, 0.25, 6, stiff=2.6)
sculpt(g, "Eagle", blobs, BRONZE, 2600, bumps=0.07)
for s in (-1, 1):
    g.ball(0.2, (s * 0.62, 1.78, -2.65), DARK, seg=8)
groups.append(g)

# ---------------------------------------------------------------- Greek: carved owl with folded wings
g = K.Group("FigureheadGreek", tuple(FH))
blobs = chain((0, -1.6, 0.5), (0, 0.4, -0.2), 1.75, 1.55, 6)  # round body
blobs += [B((0, 1.85, -0.45), 1.6), B((0, 2.1, -0.1), 1.3)]  # big round head
for s in (-1, 1):
    blobs += [B((s * 0.66, 1.9, -2.0), 0.78, True, 1.4)]  # shallow facial discs
    blobs += chain((s * 1.0, 3.0, -0.7), (s * 1.6, 3.65, -0.5), 0.42, 0.14, 5, stiff=3)  # ear tufts, angled out
    blobs += chain((s * 1.5, 1.1, -0.3), (s * 1.35, -1.9, 0.9), 0.85, 0.45, 7)  # folded wing
    for k in range(3):  # wing feather tips at the bottom
        blobs += chain((s * (1.0 + k * 0.25), -1.6, 0.8 + k * 0.2), (s * (0.9 + k * 0.25), -2.6, 1.2 + k * 0.2), 0.3, 0.12, 4, stiff=3)
    blobs += chain((s * 0.5, -2.2, -0.6), (s * 0.45, -2.75, -1.15), 0.4, 0.3, 4, stiff=3)  # talons on the stem
for row in range(4):  # chevrons of breast feathers carved into the chest
    y = 0.3 - row * 0.6
    for c in range(-2, 3):
        blobs += [B((c * 0.42 + (row % 2) * 0.21, y, -1.72 + abs(c) * 0.12), 0.17, True, 3.0)]
blobs += chain((0, 1.75, -2.05), (0, 1.15, -2.3), 0.3, 0.12, 5, stiff=3)  # small hooked beak
sculpt(g, "Owl", blobs, OAKP, 2400, bumps=0.06)
for s in (-1, 1):  # large staring eyes: bronze ring, dark pupil
    g.ball(0.46, (s * 0.66, 1.92, -1.55), K.painted("LkOwlRing", (150, 120, 64), "bronze"), seg=12)
    g.ball(0.3, (s * 0.66, 1.92, -1.85), DARK, seg=10)
groups.append(g)

# ---------------------------------------------------------------- Pirate: horned ivory skull
g = K.Group("FigureheadPirate", tuple(FH))
blobs = [B((0, 1.0, -0.4), 1.75), B((0, 0.6, -1.1), 1.35)]  # cranium and brow
blobs += [B((s * 0.95, 0.2, -1.4), 0.65) for s in (-1, 1)]  # cheekbones
blobs += chain((0, -0.55, -1.2), (0, -1.0, -1.5), 0.85, 0.65, 3)  # upper jaw and teeth row
blobs += [B((s * 0.55, 0.6, -2.2), 0.7, True, 2.5) for s in (-1, 1)]  # eye sockets
blobs += [B((0, -0.05, -2.2), 0.28, True, 3)]  # nose hole
for s in (-1, 1):  # ram horns curling back and down
    for k in range(32):
        a = k / 31 * math.pi * 1.3
        blobs.append(B((s * (1.3 + 0.85 * (1 - math.cos(a))), 1.5 + math.sin(a) * 1.4, -0.2 + (1 - math.cos(a)) * 1.1), 0.62 - k * 0.013, stiff=2.2))
sculpt(g, "Skull", blobs, IVORY, 2200, bumps=0.08)
for s in (-1, 1):
    g.ball(0.8, (s * 0.55, 0.6, -1.6), DARK, seg=10)  # shadowed sockets, set back inside the skull
for k in range(6):
    g.box((0.16, 0.34, 0.12), (-0.45 + k * 0.18, -1.15, -2.05), IVORY, bevel=0.03)  # teeth
groups.append(g)

# ---------------------------------------------------------------- Royal: gilded lion, roaring
g = K.Group("FigureheadRoyal", tuple(FH))
blobs = [B((0, 0.8, -0.8), 1.7), B((0, 0.3, -1.9), 1.1), B((0, 0.6, 0.6), 2.3)]  # head, muzzle, mane mass
blobs += [B((0, -0.25, -2.55), 0.62, True, 2.5)]  # the open, roaring mouth
blobs += [B((s * 0.55, 1.3, -1.95), 0.3, True, 3) for s in (-1, 1)]  # eyes under a heavy brow
blobs += [B((s * 1.05, 2.0, -0.6), 0.45) for s in (-1, 1)]  # ears
for k in range(16):  # the mane: thick locks flowing back
    a = k / 16 * math.pi * 2
    blobs += chain((math.cos(a) * 1.5, 0.7 + math.sin(a) * 1.5, -0.2), (math.cos(a) * 2.4, 0.4 + math.sin(a) * 2.3, 1.1), 0.7, 0.35, 4, stiff=2.2)
blobs += chain((0, -1.4, 0.2), (0, -2.6, 1.0), 1.2, 0.8, 3)  # chest
for s in (-1, 1):  # paws on the stem
    blobs += chain((s * 0.9, -2.0, -0.9), (s * 0.8, -3.0, -1.3), 0.55, 0.45, 3)
sculpt(g, "Lion", blobs, GILT, 2600)
for s in (-1, 1):
    g.ball(0.28, (s * 0.55, 1.3, -1.7), DARK, seg=8)
for s in (-1, 1):  # fangs
    g.lathe([(0, 0.12), (0.4, 0.0)], (s * 0.35, 0.05, -2.45), (0, -1, 0), IVORY, seg=5)
groups.append(g)

# ---------------------------------------------------------------- the galley oar: pivot at the oarlock, blade outboard (-X) and down
g = K.Group("Oar", (0, 0, 0))
g.lathe([(-3.0, 0.18), (0, 0.22), (11.0, 0.16)], (0, 0, 0), (-1, -0.25, 0), WOOD, seg=8)
g.box((3.4, 1.1, 0.14), (-11.8, -2.95, 0), WOOD, bevel=0.05, rot=(0, 0, 0.245))
g.box((0.6, 0.5, 0.5), (0, 0, 0), IRON, bevel=0.05)
groups.append(g)

m = K.finish_textured(groups, OUT, tex_size=512)
os.replace(os.path.join(OUT, "manifest.json"), os.path.join(OUT, "manifest_looks.json"))
print("LOOKS_TRIS", {k: v["triangles"] for k, v in m["groups"].items()})

# ---------------------------------------------------------------- preview: each figurehead on a stem post, three-quarter view
stem = K.Group("PreviewStem", (0, 0, 0))
names = ("FigureheadRoman", "FigureheadGreek", "FigureheadPirate", "FigureheadRoyal")
for i, n in enumerate(names):
    x = (1.5 - i) * 9
    o = bpy.data.objects[n]
    o.location = K.R(x, 6, 0)
    stem.box((1.3, 12, 1.3), (x, 4, 2.2), K.Swatch(f"StemP{i}", (90, 30, 26), "Wood"), bevel=0.1)
bpy.data.objects["Oar"].hide_render = True
K.preview(os.path.join(OUT, "preview_looks.png"), target=(0, 6, 0), cam_offset=(-14, 4, -34), lens=40, samples=int(os.environ.get("SAMPLES", "48")))
print("DONE")
