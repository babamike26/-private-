# Kraken for the Naval Battle mode. Run headless:
#   blender -b --factory-startup -P make_kraken.py
# Sizes match src/minigames/NavalBattle/Kraken.luau (DOME_RADIUS 14, mantle 34, eyes, beak, tentacles).
# Outputs (studs, Roblox axes):
#   KrakenBody.fbx      head + mantle + mouth rim + brows, one textured mesh (origin = dome centre)
#   KrakenEye.fbx       one eye (sclera) + slit pupil, origin = eye centre, looking along -Z
#   KrakenBeak.fbx      one mandible, origin = hinge; grows along +Y and curls toward -X (scale 0.8 for the small one)
#   KrakenTentacle13.fbx / KrakenTentacle16.fbx   skinned tentacles, bones B1..Bn along +X, suckers on -Y
#   *_color.png         painted color textures (baked)
#   preview.png
# Output: $NAVAL_OUT (default ~/Documents/roblox-assets/naval), never inside the repo.
import bpy, bmesh, math, os, sys, random

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbxkit as K
from mathutils import Vector, Matrix, noise

OUT = os.path.join(os.environ.get("NAVAL_OUT", os.path.join(os.path.expanduser("~"), "Documents", "roblox-assets", "naval")), "kraken")
# Dec 16: J-Rose chose the armoured kraken (K2) with no horns, no barnacles and the saggy mantle: KR_FINAL is the game model.
# Other values build the concept sketches into concepts/<VARIANT>; VARIANT=V2 rebuilds the old dome kraken
# (into concepts/V2, so it never overwrites the game model).
VARIANT = os.environ.get("VARIANT", "KR_FINAL")
if VARIANT != "KR_FINAL":
    OUT = os.path.join(OUT, "concepts", VARIANT)
os.makedirs(OUT, exist_ok=True)
if VARIANT == "V2":
    VARIANT = ""
CURL_SIGN = float(os.environ.get("CURL_SIGN", "-1"))
PREVIEW_NAME = os.environ.get("PREVIEW_NAME", "preview.png")
SAMPLES = int(os.environ.get("SAMPLES", "64"))
RES = (1280, 800) if SAMPLES > 20 else (640, 400)
random.seed(7)
K.reset()
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 16
R = K.R

DOME_R = 14
MOUTH_Y = DOME_R + 0.3


def srgb(c):
    return tuple((v / 255) ** 2.2 for v in c) + (1.0,)


SKIN_TOP = (74, 22, 52)  # deep wet red-purple
SKIN_SIDE = (58, 18, 44)
SKIN_UNDER = (160, 92, 90)  # dull flesh belly and suckers
SPOT = (24, 8, 22)
MOUTH = (48, 8, 18)
BEAK_ROOT = (120, 96, 62)
BEAK_TIP = (40, 30, 34)
if VARIANT == "SQUID":  # abyssal giant squid: slate-teal with pale glowing spots
    SKIN_TOP, SKIN_SIDE, SKIN_UNDER, SPOT, MOUTH = (34, 58, 70), (26, 44, 56), (120, 130, 126), (110, 210, 214), (20, 20, 30)
elif VARIANT.startswith(("LEV", "KR")):  # ancient leviathan: craggy brown-red, crusted with barnacles
    SKIN_TOP, SKIN_SIDE, SKIN_UNDER, SPOT, MOUTH = (82, 44, 34), (64, 36, 30), (150, 116, 92), (150, 140, 120), (30, 12, 10)
if VARIANT.startswith(("LEV_", "KR")):  # darker mottling instead of pale polka dots
    SPOT = (40, 22, 18)
elif VARIANT == "CROWN":  # abyssal horror: black-purple with a blood-red underside
    SKIN_TOP, SKIN_SIDE, SKIN_UNDER, SPOT, MOUTH = (30, 20, 36), (40, 18, 40), (120, 24, 30), (90, 10, 24), (20, 4, 8)


def select_only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


# ---------------------------------------------------------------- materials (procedural, then baked)
def skin_material(name, mode):
    """mode 'body': colour by height and mouth distance. mode 'arm': colour by side (+Y top, -Y belly)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.16
    bsdf.inputs["Specular"].default_value = 0.7
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])
    ramp = N.new("ShaderNodeValToRGB")  # top -> side -> belly
    ramp.color_ramp.elements[0].color = srgb(SKIN_UNDER)
    ramp.color_ramp.elements[1].color = srgb(SKIN_TOP)
    e = ramp.color_ramp.elements.new(0.55)
    e.color = srgb(SKIN_SIDE)
    ramp.color_ramp.elements[0].position = 0.38
    ramp.color_ramp.elements[1].position = 0.75
    mapr = N.new("ShaderNodeMapRange")
    if mode == "body":
        # Blender Z = Roblox Y; dome spans about -37 .. +15
        mapr.inputs["From Min"].default_value = -30
        mapr.inputs["From Max"].default_value = 14
        L.new(sep.outputs["Z"], mapr.inputs["Value"])
    else:
        # Blender Z = Roblox Y across the arm: belly at -r, top at +r (radius up to 3.1)
        mapr.inputs["From Min"].default_value = -1.6
        mapr.inputs["From Max"].default_value = 1.6
        L.new(sep.outputs["Z"], mapr.inputs["Value"])
    L.new(mapr.outputs["Result"], ramp.inputs["Fac"])
    # spots: a voronoi mask darkens the top
    vor = N.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = (0.22 if mode == "body" else 0.6) * (2.6 if VARIANT == "SQUID" else 1.0)
    vor.feature = "F1"
    L.new(tc.outputs["Object"], vor.inputs["Vector"])
    spot_r = N.new("ShaderNodeMapRange")
    spot_r.inputs["From Min"].default_value = 0.18
    spot_r.inputs["From Max"].default_value = 0.30
    spot_r.inputs["To Min"].default_value = 1
    spot_r.inputs["To Max"].default_value = 0
    L.new(vor.outputs["Distance"], spot_r.inputs["Value"])
    topmask = N.new("ShaderNodeMapRange")  # spots only on the top half
    topmask.inputs["From Min"].default_value = 0.5
    topmask.inputs["From Max"].default_value = 0.8
    L.new(mapr.outputs["Result"], topmask.inputs["Value"])
    smask = N.new("ShaderNodeMath")
    smask.operation = "MULTIPLY"
    L.new(spot_r.outputs["Result"], smask.inputs[0])
    L.new(topmask.outputs["Result"], smask.inputs[1])
    mix = N.new("ShaderNodeMixRGB")
    mix.inputs["Color2"].default_value = srgb(SPOT)
    L.new(smask.outputs["Value"], mix.inputs["Fac"])
    L.new(ramp.outputs["Color"], mix.inputs["Color1"])
    # soft mottling for a painted look
    nz = N.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.35 if mode == "body" else 1.2
    nz.inputs["Detail"].default_value = 4
    L.new(tc.outputs["Object"], nz.inputs["Vector"])
    mott = N.new("ShaderNodeMixRGB")
    mott.blend_type = "OVERLAY"
    mott.inputs["Fac"].default_value = 0.25
    L.new(mix.outputs["Color"], mott.inputs["Color1"])
    L.new(nz.outputs["Color"], mott.inputs["Color2"])
    last = mott.outputs["Color"]
    if mode == "body":
        # the mouth pit: dark red within 9 studs of the mouth centre
        vec = N.new("ShaderNodeVectorMath")
        vec.operation = "DISTANCE"
        vec.inputs[1].default_value = (0, 0, MOUTH_Y)
        L.new(tc.outputs["Object"], vec.inputs[0])
        mm = N.new("ShaderNodeMapRange")
        mm.inputs["From Min"].default_value = 5.5
        mm.inputs["From Max"].default_value = 8.5
        mm.inputs["To Min"].default_value = 1
        mm.inputs["To Max"].default_value = 0
        L.new(vec.outputs["Value"], mm.inputs["Value"])
        mx = N.new("ShaderNodeMixRGB")
        mx.inputs["Color2"].default_value = srgb(MOUTH)
        L.new(mm.outputs["Result"], mx.inputs["Fac"])
        L.new(last, mx.inputs["Color1"])
        last = mx.outputs["Color"]
    L.new(last, bsdf.inputs["Base Color"])
    return m


def bake_color(o, png, size=1024):
    """Smart-UV the object, bake its base colour to png, and switch its material to that image."""
    select_only(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(os.path.basename(png), size, size)
    mat = o.active_material
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    scene.cycles.bake_type = "DIFFUSE"
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    scene.render.bake.use_pass_color = True
    scene.render.bake.margin = 6
    bpy.ops.object.bake(type="DIFFUSE")
    img.filepath_raw = png
    img.file_format = "PNG"
    img.save()
    # rewire: the baked image drives the colour from now on (so FBX carries it)
    bsdf = nt.nodes["Principled BSDF"]
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return img


def flat_material(name, rgb, rough=0.3, metal=0.0, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = srgb(rgb)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission"].default_value = srgb(rgb)
        b.inputs["Emission Strength"].default_value = emit
    return m


def decimate_to(o, tris):
    select_only(o)
    cur = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if cur > tris:
        md = o.modifiers.new("Dec", "DECIMATE")
        md.ratio = tris / cur
        bpy.ops.object.modifier_apply(modifier=md.name)
    bpy.ops.object.shade_smooth()


def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def export(objs, name, armature=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    if armature:
        armature.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT, name + ".fbx"),
        use_selection=True,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
        bake_space_transform=False,
        add_leaf_bones=False,
        use_armature_deform_only=True,
        path_mode="COPY",
        embed_textures=True,
    )
    print("EXPORT", name, sum(tri_count(o) for o in objs), "tris")


# ---------------------------------------------------------------- body (metaballs -> mesh)
mb = bpy.data.metaballs.new("KrakenBody")
mb.resolution = 0.9
mb.render_resolution = 0.9
mbo = bpy.data.objects.new("KrakenBody", mb)
scene.collection.objects.link(mbo)


def blob(p, r, kind="BALL", size=None, neg=False, stiff=2.0, rot=None):
    e = mb.elements.new()
    e.type = kind
    e.co = R(*p)
    e.radius = r
    e.stiffness = stiff
    e.use_negative = neg
    if size:
        e.size_x, e.size_y, e.size_z = size
    if rot is not None:
        e.rotation = rot
    return e


blob((0, 0, 0), DOME_R * 1.22)  # head dome (metaball radius is a bit larger than the surface)
blob((0, -20, 0), 17 * 1.22)  # mantle
blob((0, -10, 0), 15 * 1.2)  # neck that joins them
for i in (range(0) if VARIANT.startswith("KR") else range(18)):  # the fleshy mouth rim: many soft blobs that melt into one ring
    a = i / 18 * math.pi * 2
    blob((math.cos(a) * 7.6, MOUTH_Y - 2.6, math.sin(a) * 7.6), 3.1, stiff=1.0)
if not VARIANT.startswith("KR"):
    blob((0, MOUTH_Y + 1.5, 0), 6.0, neg=True, stiff=2.4)  # the pit of the mouth
# eye sockets: brows that scowl toward the middle
EYES = []
for s in (-1, 1):
    # (Roblox rotations: CFrame.Angles(0, s*36deg, 0) * CFrame.Angles(44deg, 0, 0) applied to +Y)
    rd = K.rmat((0, s * math.radians(36), 0)).to_3x3() @ K.rmat((math.radians(44), 0, 0)).to_3x3() @ Vector((0, 0, 1))
    dir_r = Vector((rd.x, rd.z, -rd.y))  # back to Roblox axes
    at = dir_r * (DOME_R - 0.6)
    EYES.append((at, dir_r))
    blob(tuple(at + dir_r * 0.3), 3.4, neg=True, stiff=2.2)  # socket the eye sits in

import random as _rnd
_rr = _rnd.Random(7)
if VARIANT == "SQUID":
    # tall torpedo mantle rising out of the head, with two side fins at the top; the mouth rim sinks in
    for k in range(8):
        blob((0, 10 + k * 4.5, 1.0 + k * 0.6), (11.5 - k * 1.2) * 1.2)
    for sx in (-1, 1):
        for k in range(6):
            blob((sx * (6 + k * 1.6), 36 + k * 0.4, 4.5), (3.6 - k * 0.45), stiff=2.5)
elif VARIANT == "LEVIATHAN":
    # barnacle crust and rocky lumps over the dome; a heavy brow ridge over each eye
    for k in range(46):
        u, v = _rr.uniform(0, 2 * math.pi), _rr.uniform(0.1, 0.85)
        d = Vector((math.cos(u) * math.sqrt(1 - v * v), v, math.sin(u) * math.sqrt(1 - v * v)))
        blob(tuple(d * (DOME_R - 0.8)), _rr.uniform(3.2, 4.6), stiff=1.4)
    for at, d in EYES:
        for k in range(5):  # heavy brow: a ridge of overlapping lumps
            off = Vector((d.z, 0, -d.x)).normalized() * (k - 2) * 1.4
            blob(tuple(at + Vector((0, 3.0 - abs(k - 2) * 0.4, 0)) + d * 0.2 + off), 3.2, stiff=1.6)
elif VARIANT.startswith(("LEV_", "KR")):
    def brow(at, d, lift=2.6, n=9, r=2.4):  # a smooth heavy brow: many close blobs that melt into one ridge
        side = Vector((d.z, 0, -d.x)).normalized()
        for k in range(n):
            t = (k / (n - 1)) * 2 - 1
            blob(tuple(at + Vector((0, lift - t * t * 1.2 - t * 0.6 * (1 if side.x > 0 else -1), 0)) + d * 0.4 + side * t * 3.4), r, stiff=2.0)
    for at, d in EYES:
        brow(at, d)
    if VARIANT == "LEV_SCARRED":
        # smooth old hide; the back of the head sweeps up and back; deep scar grooves and a few barnacle patches
        for k in range(6):
            blob((0, 4 + k * 2.6, -4 - k * 2.4), (12 - k * 1.3) * 1.2)
        for (x0, y0, z0, x1, y1, z1) in ((-9, 12, 4, -3, 17, -2), (5, 16, 2, 11, 9, -3), (-12, 4, -6, -8, 12, -12)):
            for k in range(10):
                t = k / 9
                blob((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t), 1.1, neg=True, stiff=3.0)
        for cx, cy, cz in ((10, 10, -6), (-11, 8, -3), (3, 18, -10)):
            for k in range(9):
                blob((cx + _rr.uniform(-2, 2), cy + _rr.uniform(-1.5, 1.5), cz + _rr.uniform(-2, 2)), _rr.uniform(0.7, 1.1), stiff=4.0)
    elif VARIANT == "LEV_PLATED":
        # armoured ridges running front to back over the head, like an ancient shell
        for m in range(-3, 4):
            a = m * 0.32
            for k in range(16):
                th = -0.2 + k / 15 * 2.3
                d = Vector((math.sin(a) * math.sin(th), math.cos(th) * 0.9 + 0.1, -math.cos(a) * math.sin(th) * -1))
                d = Vector((math.sin(a) * math.sin(th), math.cos(th), math.cos(a) * math.sin(th) * (1 if th < 0 else -1)))
                blob(tuple(d.normalized() * (DOME_R + 0.6)), 1.6 + 0.4 * math.sin(k / 15 * math.pi), stiff=3.2)
    if VARIANT.startswith("KR"):
        # the kraken mantle: a huge soft sack rising up and back behind the eyes (the mouth is hidden underneath)
        long = VARIANT in ("KR_ELDER", "KR_FINAL")
        n = 12
        axis = []
        for k in range(n):  # narrow neck behind the eyes, a big bulb leaning back, the tip sagging on the elder
            t = k / (n - 1)
            y = 7 + t * (24 if not long else 26) - (t ** 2.5) * (0 if not long else 12)
            z = -1 - t * (24 if not long else 32)
            r = (10.5 + 6.5 * math.sin(min(1.0, t * 1.35) * math.pi * 0.62) - max(0.0, t - 0.75) * 22) * 1.2
            axis.append((Vector((0, y, z)), r))
            blob((0, y, z), r)
        for k in range(4):  # wrinkle grooves round the neck
            for j in range(16):
                a = -1.3 + j / 15 * 2.6
                c, r = axis[2 + k]
                blob(tuple(c + Vector((math.sin(a) * r * 0.8, math.cos(a) * r * 0.55, math.cos(a) * r * 0.5))), 0.8, neg=True, stiff=3.0)
        hs = 1.5 if long else 1.35
        for sx in (() if VARIANT == "KR_FINAL" else (-1, 1)):  # B2 horns, bigger
            for k in range(30):
                t = k / 29
                ang = t * 2.4
                blob((sx * (8 + (t * 9 + math.sin(ang) * 2) * hs), 8 + math.sin(ang) * 10 * hs, 4 - (math.cos(ang) * 6 + t * 10) * hs + 6 * hs - 6), (3.6 - t * 2.8) * (1.1 if long else 1.0), stiff=2.4)
        if VARIANT in ("KR_ARMORED", "KR_FINAL"):
            for k in range(3, n - 1):  # short back-swept spikes along the ridge of the mantle
                c, r = axis[k]
                tan = (axis[k + 1][0] - axis[k - 1][0]).normalized()  # follow the curve of the mantle
                nrm = Vector((0, -tan.z, tan.y)).normalized()
                if nrm.y < 0:
                    nrm = -nrm
                base = c + nrm * (r / 1.22 - 0.6)
                for j in range(5):
                    blob(tuple(base + nrm * j * 1.0 + Vector((0, 0, -j * 0.7))), 2.0 - j * 0.38, stiff=3.0)
        if VARIANT in ("KR_ARMORED", "KR_ELDER"):
            for k in (3, 6, 8):  # barnacle patches on the mantle
                c, r = axis[k]
                for sx in (-1, 1):
                    d = Vector((sx * 0.8, 0.5, -0.2)).normalized()
                    for m in range(7):
                        blob(tuple(c + d * (r / 1.22 - 0.9) + Vector((_rr.uniform(-2, 2), _rr.uniform(-2, 2), _rr.uniform(-2, 2)))), _rr.uniform(0.7, 1.1), stiff=4.0)
    elif VARIANT == "LEV_HORNED":
        # smooth head, a ridge crest down the middle and two big horns curling back from behind the eyes
        for k in range(18):
            th = k / 17 * 2.4 - 0.5
            blob((0, math.cos(th) * (DOME_R + 0.4), -math.sin(th) * (DOME_R + 0.4)), 2.2 - abs(k - 8) * 0.08, stiff=2.6)
        for sx in (-1, 1):
            for k in range(26):
                t = k / 25
                ang = t * 2.4
                x = sx * (9 + t * 9 + math.sin(ang) * 2)
                y = 8 + math.sin(ang) * 10
                z = -2 - math.cos(ang) * 6 + 6 - t * 10
                blob((x, y, z), 3.0 - t * 2.3, stiff=2.4)
elif VARIANT == "CROWN":
    # a crown of curved spines round the top, and a second, smaller pair of eyes
    for k in range(9):
        a = k / 9 * math.pi * 2
        for j in range(9):
            r = 8.0 + j * 0.8
            blob((math.cos(a) * r, 8 + j * 1.5, math.sin(a) * r), 3.6 - j * 0.2, stiff=1.6)
    for s in (-1, 1):
        rd = K.rmat((0, s * math.radians(58), 0)).to_3x3() @ K.rmat((math.radians(64), 0, 0)).to_3x3() @ Vector((0, 0, 1))
        dir_r = Vector((rd.x, rd.z, -rd.y))
        at = dir_r * (DOME_R - 0.6)
        EYES.append((at, dir_r))
        blob(tuple(at + dir_r * 0.3), 2.6, neg=True, stiff=2.2)

select_only(mbo)
bpy.ops.object.convert(target="MESH")
body = bpy.context.object
body.name = "KrakenBody"
# gentle organic bumps
for v in body.data.vertices:
    n = noise.noise(v.co * 0.18)
    v.co += v.normal * n * 0.45
decimate_to(body, 6000)
body.data.materials.clear()
body.data.materials.append(skin_material("KrakenSkin", "body"))
bake_color(body, os.path.join(OUT, "KrakenBody_color.png"), 1024)
print("BODY tris", tri_count(body))

# ---------------------------------------------------------------- eye (one; the game places two)
eye_mat = flat_material("KrakenEyeMat", (236, 150, 24), rough=0.1, emit=1.4)
pupil_mat = flat_material("KrakenPupilMat", (10, 8, 12), rough=0.05)
bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=2.5, location=(0, 0, 0))
eye = bpy.context.object
eye.name = "KrakenEye"
bpy.ops.object.shade_smooth()
eye.data.materials.append(eye_mat)
# slit pupil on the -Z (Roblox) face = Blender +Y
bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1, location=(0, 2.1, 0))
pupil = bpy.context.object
pupil.name = "KrakenPupil"
pupil.scale = (1.75, 0.6, 0.32)  # narrow slit (vertical once the eye is placed)
bpy.ops.object.transform_apply(scale=True)
bpy.ops.object.shade_smooth()
pupil.data.materials.append(pupil_mat)
# a small wet highlight (kept tiny: no cartoon glint)
bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=3, radius=0.12, location=(0.4, 2.45, 0.7))
glint = bpy.context.object
glint.name = "KrakenGlint"
glint.data.materials.append(flat_material("KrakenGlintMat", (255, 236, 200), emit=0.8))
# heavy upper lid: a skin shell over the top of the eye, angled down toward the middle (a scowl)
bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=2.68, location=(0, 0, 0), rotation=(0, math.pi / 2, 0))
bpy.ops.object.transform_apply(rotation=True)
lid = bpy.context.object
lid.name = "KrakenLid"
import bmesh as _bm
_b = _bm.new()
_b.from_mesh(lid.data)
_bm.ops.delete(_b, geom=[v for v in _b.verts if v.co.x > -0.6], context="VERTS")
_b.to_mesh(lid.data)
_b.free()
lid.rotation_euler = (0, 0, math.radians(-28))  # bring the lid forward over the eye
bpy.ops.object.transform_apply(rotation=True)
sol = lid.modifiers.new("Thick", "SOLIDIFY")
sol.thickness = 0.25
bpy.ops.object.modifier_apply(modifier=sol.name)
bpy.ops.object.shade_smooth()
lid.data.materials.append(flat_material("KrakenLidMat", SKIN_SIDE, rough=0.2))

# ---------------------------------------------------------------- beak (one mandible)
beak_mat = bpy.data.materials.new("KrakenBeakMat")
beak_mat.use_nodes = True
bm_nt = beak_mat.node_tree
bb = bm_nt.nodes["Principled BSDF"]
bb.inputs["Roughness"].default_value = 0.2
attr = bm_nt.nodes.new("ShaderNodeVertexColor")
bm_nt.links.new(attr.outputs["Color"], bb.inputs["Base Color"])

PIECES, CURL = 16, math.radians(14) * 6 / 16
bmb = bmesh.new()
col_layer = bmb.loops.layers.color.new("Col")
rings = []
ring_k = []
at = Matrix.Identity(4)
seg_len = 2.1 * 6 / PIECES
N_SECT = 14
for i in range(PIECES + 1):
    k = i / PIECES
    width = 9.5 - 7.9 * k * k
    thick = 2.5 - 1.6 * k
    if i == PIECES:
        width, thick = 0.3, 0.3
    ring = []
    for j in range(N_SECT):
        a = 2 * math.pi * j / N_SECT
        # cross-section: a shell, rounder on the outside (+X side for s = -1 is the back)
        x = math.cos(a) * thick / 2 * (1.25 if math.cos(a) < 0 else 0.8)
        z = math.sin(a) * width / 2
        p = at @ Vector((x, 0, z, 1))
        ring.append(bmb.verts.new(R(p.x, p.y, p.z)))
    rings.append(ring)
    ring_k.append(k)
    at = at @ Matrix.Translation((0, seg_len, 0)) @ Matrix.Rotation(-CURL, 4, "Z")
# hooked tip: one last point that juts further and curls in
tip = at @ Matrix.Translation((0, 1.6, 0)) @ Vector((0.9, 0, 0, 1))
tipv = bmb.verts.new(R(tip.x, tip.y, tip.z))
for r0, r1 in zip(rings, rings[1:]):
    for j in range(N_SECT):
        bmb.faces.new((r0[j], r0[(j + 1) % N_SECT], r1[(j + 1) % N_SECT], r1[j]))
for j in range(N_SECT):
    bmb.faces.new((rings[-1][j], rings[-1][(j + 1) % N_SECT], tipv))
bmb.faces.new(list(reversed(rings[0])))
bmesh.ops.recalc_face_normals(bmb, faces=bmb.faces)
# colour: amber root to black tip (vertex colours, baked to a texture below)
vk = {}
for ring, k in zip(rings, ring_k):
    for v in ring:
        vk[v] = k
vk[tipv] = 1.0
for f in bmb.faces:
    for loop in f.loops:
        k = min(1.0, vk.get(loop.vert, 1.0) * 1.5)
        c = [BEAK_ROOT[n] + (BEAK_TIP[n] - BEAK_ROOT[n]) * k for n in range(3)]
        loop[col_layer] = srgb(c)
me = bpy.data.meshes.new("KrakenBeak")
bmb.to_mesh(me)
bmb.free()
beak = bpy.data.objects.new("KrakenBeak", me)
scene.collection.objects.link(beak)
beak.data.materials.append(beak_mat)
select_only(beak)
bpy.ops.object.shade_smooth()
bake_color(beak, os.path.join(OUT, "KrakenBeak_color.png"), 256)


# ---------------------------------------------------------------- tentacles (skinned)
def make_tentacle(name, segments, seg_len, dia_at, ring_step=0.9, sect=12, sucker_every=1.15):
    L = segments * seg_len
    bm = bmesh.new()
    rings = []
    xs = []
    n = max(2, int(L / ring_step))
    for i in range(n + 1):
        x = L * i / n
        k = x / L
        r = dia_at(k) / 2 * (1 + 0.07 * max(0.0, math.sin(x * 2.6)))  # ridged, ringed muscle
        ring = []
        for j in range(sect):
            a = 2 * math.pi * j / sect
            y = math.sin(a) * r
            z = math.cos(a) * r
            if y < 0:
                y *= 0.75  # flatter belly
            ring.append(bm.verts.new(R(x, y, z)))
        rings.append(ring)
        xs.append(x)
    for r0, r1 in zip(rings, rings[1:]):
        for j in range(sect):
            bm.faces.new((r0[j], r0[(j + 1) % sect], r1[(j + 1) % sect], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    tipv = bm.verts.new(R(L + dia_at(1) * 0.4, 0, 0))
    for j in range(sect):
        bm.faces.new((rings[-1][j], rings[-1][(j + 1) % sect], tipv))
    body_faces = list(bm.faces)
    # suckers: two staggered rows of cups under the belly
    cups = []
    x = 1.2
    row = 0
    while x < L - 0.8:
        k = x / L
        r = dia_at(k) / 2
        cr = max(0.1, r * 0.2)
        for side in ((-1,) if row % 2 else (1,)):
            z = side * r * 0.42
            y = -r * 0.75 * math.sqrt(max(0.0, 1 - (z / r) ** 2)) - 0.02
            cups.append((x, y, z, cr))
        x += sucker_every * max(0.35, r / 2.6)
        row += 1
    cup_faces = []
    for x, y, z, cr in cups:
        res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=cr * 0.7, radius2=cr * 1.15, depth=cr * 0.55)
        vs = res["verts"]
        # cone is along Blender Z; turn it to point down (Roblox -Y = Blender -Z) and move it
        bmesh.ops.translate(bm, verts=vs, vec=R(x, y - cr * 0.1, z))
        cup_faces.extend({f for v in vs for f in v.link_faces})
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    select_only(o)
    bpy.ops.object.shade_smooth()
    o.data.use_auto_smooth = True
    o.data.auto_smooth_angle = math.radians(50)
    # armature: bone i covers segment i (from x = (i-1)*seg_len), pointing along +X (Roblox)
    arm_data = bpy.data.armatures.new(name + "Rig")
    arm = bpy.data.objects.new(name + "Rig", arm_data)
    scene.collection.objects.link(arm)
    select_only(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    prev = None
    for i in range(segments):
        b = arm_data.edit_bones.new(f"B{i + 1}")
        b.head = R(i * seg_len, 0, 0)
        b.tail = R((i + 1) * seg_len, 0, 0)
        b.roll = 0
        if prev:
            b.parent = prev
            b.use_connect = True
        prev = b
    bpy.ops.object.mode_set(mode="OBJECT")
    # weights: each vertex is shared by the two nearest bones (smooth bend at the joints)
    groups = [o.vertex_groups.new(name=f"B{i + 1}") for i in range(segments)]
    for v in o.data.vertices:
        xr = v.co.x  # Blender X = Roblox X
        t = xr / seg_len - 0.5  # bone centres at 0.5, 1.5, ...
        i0 = max(0, min(segments - 1, math.floor(t)))
        i1 = max(0, min(segments - 1, i0 + 1))
        w1 = max(0.0, min(1.0, t - i0)) if i1 != i0 else 0.0
        groups[i0].add([v.index], 1 - w1, "REPLACE")
        if w1 > 0:
            groups[i1].add([v.index], w1, "REPLACE")
    md = o.modifiers.new("Armature", "ARMATURE")
    md.object = arm
    o.parent = arm
    o.data.materials.append(skin_material(name + "Skin", "arm"))
    return o, arm


def idle_dia(k):
    return 5.4 * (1 - k) ** 0.8 + 0.7


def arm_dia(k):
    return 4.6 + (1.1 - 4.6) * k  # grab/strike arms: a straight taper (code: baseDia -> tipDia)


t13, rig13 = make_tentacle("KrakenTentacle13", 13, 3.6, idle_dia)
t16, rig16 = make_tentacle("KrakenTentacle16", 16, 5.0, arm_dia)
for t in (t13, t16):
    bake_color(t, os.path.join(OUT, t.name + "_color.png"), 512)
    print("TENTACLE", t.name, tri_count(t), "tris")

# ---------------------------------------------------------------- export
export([body], "KrakenBody")
# turn the eye so the lid is on top (Roblox +Y) and the slit is vertical; front stays -Z
for _o in (eye, pupil, glint, lid):
    _o.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
export([eye, pupil, glint, lid], "KrakenEye")
export([beak], "KrakenBeak")
export([t13], "KrakenTentacle13", rig13)
export([t16], "KrakenTentacle16", rig16)
total = tri_count(body) + 2 * (tri_count(eye) + tri_count(pupil) + tri_count(glint) + tri_count(lid)) + 2 * tri_count(beak) + 8 * tri_count(t13) + 3 * tri_count(t16)
print("SCENE_TOTAL_TRIS", total)

# ---------------------------------------------------------------- preview scene: the beast as it rears up
# body at the origin, eyes and beaks placed as in the game, tentacles posed in curls
for at, d in EYES:
    for src in (eye, pupil, glint, lid):
        c = src.copy()
        c.data = src.data
        scene.collection.objects.link(c)
        # turn the -Z (Roblox) look direction to d
        look = R(*d)
        fy = look.normalized()  # eye front (Blender +Y) -> look; eye top (Blender +Z) -> world up
        up = Vector((0, 0, 1))
        uz = (up - fy * up.dot(fy)).normalized()
        ux = fy.cross(uz)
        rot = Matrix((ux, fy, uz)).transposed().to_4x4()
        c.matrix_world = Matrix.Translation(R(*at)) @ rot
    pass
for s, scale in ((-1, 1.0), (1, 0.8)):
    c = beak.copy()
    c.data = beak.data
    scene.collection.objects.link(c)
    ang = math.radians(-40 + 46 * 0.62)
    hinge = Matrix.Translation(R(s * 6.2, MOUTH_Y, 0))
    flip = Matrix.Scale(-1, 4, (1, 0, 0)) if s > 0 else Matrix.Identity(4)
    if VARIANT.startswith("KR"):  # the mouth is underneath: the beak is not seen
        hinge = Matrix.Translation(R(0, -40, 0))
    elif VARIANT:  # concepts: the beak stays low inside the mouth, not sticking up like horns
        scale *= 0.45
        hinge = Matrix.Translation(R(s * 3.0, MOUTH_Y - 3.0, 0))
    c.matrix_world = hinge @ K.rmat((0, 0, s * ang)) @ flip @ Matrix.Scale(scale, 4)
# tentacles: copies of the rig, bent with a pose
for i in range(8):
    a = (i + 0.5) / 8 * math.pi * 2
    rig = rig13.copy()
    rig.data = rig13.data
    scene.collection.objects.link(rig)
    mesh = t13.copy()
    mesh.data = t13.data
    scene.collection.objects.link(mesh)
    mesh.parent = rig
    mesh.modifiers["Armature"].object = rig
    base = Vector((math.cos(a) * 20, 24 - 17 - 6, math.sin(a) * 20))  # water at Y +24 above the dome centre
    rig.matrix_world = Matrix.Translation(R(*base)) @ K.rmat((0, -a, 0)) @ K.rmat((0, 0, math.radians(55)))
    select_only(rig)
    bpy.ops.object.mode_set(mode="POSE")
    for j, pb in enumerate(rig.pose.bones):
        pb.rotation_mode = "XYZ"
        # curl outward and down along the arm, a little twist per arm
        pb.rotation_euler = (math.radians(CURL_SIGN * (8 + 3 * math.sin(i + j * 0.6))), 0, 0)
    bpy.ops.object.mode_set(mode="OBJECT")
# hide the rest-pose sources from the render
for o in (eye, pupil, glint, lid, beak, t16, rig13, rig16, t13):
    o.hide_render = True

# water plane at the surface (Y +24 above the dome centre), a little see-through
bpy.ops.mesh.primitive_plane_add(size=500, location=R(0, 24, 0))
water = bpy.context.object
wm = bpy.data.materials.new("Water")
wm.use_nodes = True
wb = wm.node_tree.nodes["Principled BSDF"]
wb.inputs["Base Color"].default_value = srgb((40, 120, 170))
wb.inputs["Roughness"].default_value = 0.08
wb.inputs["Transmission"].default_value = 0.75
wb.inputs["Alpha"].default_value = 0.8
water.data.materials.append(wm)
# raise the beast as in its entrance (EMERGE_HEIGHT 26): move everything except water up
for o in list(scene.objects):
    if o is not water and o.parent is None and o.type in ("MESH", "ARMATURE"):
        o.location.z += 26
K.preview(os.path.join(OUT, PREVIEW_NAME), target=(0, 44 if VARIANT == "SQUID" else 40 if VARIANT.startswith("KR") else 36, -8 if VARIANT.startswith("KR") else 0), cam_offset=(92, 34, 92) if VARIANT.startswith("KR") else (34, 46, 74) if VARIANT.startswith("LEV_") else (6, 22, 118 if VARIANT == "SQUID" else 88), lens=38, ground=False, samples=SAMPLES, res=RES)
print("DONE")
