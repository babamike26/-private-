# rbxkit: helpers to build Roblox meshes in Blender, headless.
# Coordinates are given in Roblox space (studs, Y up, -Z forward) and converted here.
# One "group" = one FBX = one Roblox Model. Inside it, one mesh object per Roblox color+material,
# so the game can set MeshPart.Color and MeshPart.Material (same look as the existing parts).
import bpy, bmesh, math, os, json
from mathutils import Vector, Matrix

SEG = 24


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def R(x, y, z):
    """Roblox point to Blender (x, -z, y)."""
    return Vector((x, -z, y))


def rmat(rot):
    """Roblox CFrame.Angles(x, y, z) as a Blender 4x4 matrix (Rx * Ry * Rz in Roblox axes)."""
    x, y, z = rot
    return Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(y, 4, "Z") @ Matrix.Rotation(-z, 4, "Y")


class Swatch:
    def __init__(self, name, rgb, material, metal=0.0, rough=0.8):
        self.name, self.rgb, self.material = name, rgb, material
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        p = m.node_tree.nodes["Principled BSDF"]
        p.inputs["Base Color"].default_value = tuple((c / 255) ** 2.2 for c in rgb) + (1.0,)
        p.inputs["Metallic"].default_value = metal
        p.inputs["Roughness"].default_value = rough
        self.mat = m


class Group:
    """A set of pieces that move together. origin = the Roblox-space point the code pivots on."""

    def __init__(self, name, origin=(0, 0, 0)):
        self.name = name
        self.origin = Vector(origin)
        self.objs = []  # (obj, swatch)

    # every builder takes Roblox-space values, relative to the group origin
    def _place(self, o, swatch):
        o.location += R(*self.origin)
        o.data.materials.append(swatch.mat)
        self.objs.append((o, swatch))
        return o

    def box(self, size, center, swatch, bevel=0.05, rot=(0, 0, 0), name="Box"):
        sx, sy, sz = size
        bpy.ops.mesh.primitive_cube_add(size=1, location=R(*center))
        o = bpy.context.object
        o.name = name
        o.scale = (sx, sz, sy)
        bpy.ops.object.transform_apply(scale=True)
        if any(rot):
            # rot is Roblox Euler (x, y, z) in radians, applied about the box centre
            o.data.transform(rmat(rot))
        if bevel:
            md = o.modifiers.new("Bevel", "BEVEL")
            md.width = bevel
            md.segments = 1
            md.limit_method = "ANGLE"
        return self._place(o, swatch)

    def cyl(self, length, dia, center, axis, swatch, seg=SEG, bevel=0.0, name="Cyl"):
        """axis 'x', 'y' or 'z' in Roblox space."""
        bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=dia / 2, depth=length, location=R(*center))
        o = bpy.context.object
        o.name = name
        if axis == "x":
            o.rotation_euler = (0, math.pi / 2, 0)
        elif axis == "z":
            o.rotation_euler = (math.pi / 2, 0, 0)
        bpy.ops.object.transform_apply(rotation=True)
        if bevel:
            md = o.modifiers.new("Bevel", "BEVEL")
            md.width = bevel
            md.segments = 2
            md.limit_method = "ANGLE"
        self.smooth(o)
        return self._place(o, swatch)

    def ball(self, dia, center, swatch, seg=SEG, name="Ball"):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=max(6, seg // 2), radius=dia / 2, location=R(*center))
        o = bpy.context.object
        o.name = name
        bpy.ops.object.shade_smooth()
        return self._place(o, swatch)

    def lathe(self, profile, center, axis_dir, swatch, seg=SEG, name="Lathe", ranges=None):
        """profile: [(t, radius)] along axis_dir (Roblox unit vector) from center. Returns the object."""
        c = Vector(center)
        a = Vector(axis_dir).normalized()
        u = a.orthogonal().normalized()
        v = a.cross(u)
        bm = bmesh.new()
        rings = []
        for t, r in profile:
            ring = []
            for i in range(seg):
                ang = 2 * math.pi * i / seg
                p = c + a * t + (u * math.cos(ang) + v * math.sin(ang)) * r
                ring.append(bm.verts.new(R(*p)))
            rings.append(ring)
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
        if profile[0][1] > 0:
            bm.faces.new(list(reversed(rings[0])))
        if profile[-1][1] > 0:
            bm.faces.new(rings[-1])
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(o)
        self.smooth(o)
        return self._place(o, swatch)

    def mesh(self, verts, faces, swatch, name="Mesh", smooth=False):
        """Raw mesh from Roblox-space verts (relative to the origin)."""
        me = bpy.data.meshes.new(name)
        me.from_pydata([R(*p) for p in verts], [], faces)
        me.validate()
        o = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(o)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        if smooth:
            self.smooth(o)
        return self._place(o, swatch)

    @staticmethod
    def smooth(o, angle=40):
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.use_auto_smooth = True
        o.data.auto_smooth_angle = math.radians(angle)


def _apply_mods(o):
    bpy.context.view_layer.objects.active = o
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def finish(groups, out_dir, tri_limit=20000):
    """Join each group's pieces per swatch, export one FBX per group and write manifest.json."""
    os.makedirs(out_dir, exist_ok=True)
    manifest = {"units": "studs", "axes": "Roblox (Y up, -Z forward)", "groups": {}}
    joined_all = []
    for g in groups:
        by = {}
        for o, sw in g.objs:
            _apply_mods(o)
            by.setdefault(sw.name, (sw, []))[1].append(o)
        meshes = []
        for swname, (sw, objs) in by.items():
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            j = bpy.context.view_layer.objects.active
            j.name = f"{g.name}_{swname}"
            # origin of every mesh object = the group origin, so the parts line up on import
            bpy.context.scene.cursor.location = R(*g.origin)
            bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
            tris = sum(len(p.vertices) - 2 for p in j.data.polygons)
            assert tris <= tri_limit, f"{j.name}: {tris} triangles"
            ws = [j.matrix_world @ v.co for v in j.data.vertices]
            lo = Vector((min(p.x for p in ws), min(p.y for p in ws), min(p.z for p in ws)))
            hi = Vector((max(p.x for p in ws), max(p.y for p in ws), max(p.z for p in ws)))
            mid = (lo + hi) / 2 - R(*g.origin)
            size = hi - lo
            meshes.append(
                {
                    "name": j.name,
                    "color": list(sw.rgb),
                    "material": sw.material,
                    "triangles": tris,
                    # MeshPart centre relative to the group origin, in Roblox space
                    "center": [round(mid.x, 4), round(mid.z, 4), round(-mid.y, 4)],
                    "size": [round(size.x, 4), round(size.z, 4), round(size.y, 4)],
                }
            )
            joined_all.append(j)
        bpy.ops.object.select_all(action="DESELECT")
        for m in meshes:
            bpy.data.objects[m["name"]].select_set(True)
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(out_dir, g.name + ".fbx"),
            use_selection=True,
            apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_UNITS",
            axis_forward="-Z",
            axis_up="Y",
            mesh_smooth_type="FACE",
            bake_space_transform=True,
        )
        manifest["groups"][g.name] = {
            "origin": list(g.origin),
            "triangles": sum(m["triangles"] for m in meshes),
            "meshes": meshes,
        }
        print(f"GROUP {g.name}: {manifest['groups'][g.name]['triangles']} tris, {len(meshes)} meshes")
    with open(os.path.join(out_dir, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=2)
    return joined_all


WEAR = float(os.environ.get("WEAR", "1"))


def _srgb(rgb):
    return tuple((c / 255) ** 2.2 for c in rgb) + (1.0,)


def painted(name, rgb, kind="wood", material=None, rough=None):
    """A Swatch whose Blender material is procedural paint (baked to a texture by finish_textured).
    kind: wood (grain along Roblox Z), plank, metal, bronze, cloth, rope, plain."""
    sw = Swatch(name, rgb, material or {"wood": "Wood", "plank": "WoodPlanks", "metal": "Metal", "bronze": "Metal", "cloth": "Fabric", "rope": "Fabric"}.get(kind, "SmoothPlastic"))
    nt = sw.mat.node_tree
    N, L = nt.nodes, nt.links
    b = N["Principled BSDF"]
    tc = N.new("ShaderNodeTexCoord")
    base = N.new("ShaderNodeRGB")
    base.outputs[0].default_value = _srgb(rgb)
    out = base.outputs[0]
    if kind in ("wood", "plank"):
        wave = N.new("ShaderNodeTexWave")
        wave.wave_type = "BANDS"
        wave.bands_direction = "Y"  # Blender Y = Roblox Z: grain runs along the length
        wave.inputs["Scale"].default_value = 1.6
        wave.inputs["Distortion"].default_value = 6
        wave.inputs["Detail"].default_value = 3
        L.new(tc.outputs["Object"], wave.inputs["Vector"])
        mix = N.new("ShaderNodeMixRGB")
        mix.blend_type = "MULTIPLY"
        mix.inputs["Fac"].default_value = 0.22
        L.new(out, mix.inputs["Color1"])
        L.new(wave.outputs["Color"], mix.inputs["Color2"])
        out = mix.outputs["Color"]
        if kind == "plank":
            # dark seams every 0.9 studs across (Blender X)
            br = N.new("ShaderNodeTexBrick")
            br.inputs["Scale"].default_value = 1.0
            br.inputs["Mortar Size"].default_value = 0.02
            br.inputs["Brick Width"].default_value = 6.0
            br.inputs["Row Height"].default_value = 0.9
            br.inputs["Color1"].default_value = (1, 1, 1, 1)
            br.inputs["Color2"].default_value = (0.92, 0.92, 0.92, 1)
            br.inputs["Mortar"].default_value = (0.45, 0.45, 0.45, 1)
            mp = N.new("ShaderNodeMapping")
            mp.inputs["Rotation"].default_value = (0, 0, math.pi / 2)
            L.new(tc.outputs["Object"], mp.inputs["Vector"])
            L.new(mp.outputs["Vector"], br.inputs["Vector"])
            m2 = N.new("ShaderNodeMixRGB")
            m2.blend_type = "MULTIPLY"
            m2.inputs["Fac"].default_value = 1
            L.new(out, m2.inputs["Color1"])
            L.new(br.outputs["Color"], m2.inputs["Color2"])
            out = m2.outputs["Color"]
        b.inputs["Roughness"].default_value = rough if rough is not None else 0.45
    elif kind in ("metal", "bronze"):
        nz = N.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 3
        nz.inputs["Detail"].default_value = 6
        L.new(tc.outputs["Object"], nz.inputs["Vector"])
        mix = N.new("ShaderNodeMixRGB")
        mix.blend_type = "OVERLAY"
        mix.inputs["Fac"].default_value = 0.18
        L.new(out, mix.inputs["Color1"])
        L.new(nz.outputs["Color"], mix.inputs["Color2"])
        out = mix.outputs["Color"]
        b.inputs["Metallic"].default_value = 0.9
        b.inputs["Roughness"].default_value = rough if rough is not None else (0.25 if kind == "bronze" else 0.4)
    elif kind in ("cloth", "rope"):
        nz = N.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 12 if kind == "cloth" else 30
        L.new(tc.outputs["Object"], nz.inputs["Vector"])
        mix = N.new("ShaderNodeMixRGB")
        mix.blend_type = "OVERLAY"
        mix.inputs["Fac"].default_value = 0.12
        L.new(out, mix.inputs["Color1"])
        L.new(nz.outputs["Color"], mix.inputs["Color2"])
        out = mix.outputs["Color"]
        b.inputs["Roughness"].default_value = 0.85
    if WEAR > 0 and kind != "glow":
        # weathering: blotchy grime (darker), small scuffs (lighter), a little less saturation
        hs = N.new("ShaderNodeHueSaturation")
        hs.inputs["Saturation"].default_value = 1 - 0.12 * WEAR
        L.new(out, hs.inputs["Color"])
        out = hs.outputs["Color"]
        gn = N.new("ShaderNodeTexNoise")
        gn.inputs["Scale"].default_value = 0.9
        gn.inputs["Detail"].default_value = 8
        gn.inputs["Roughness"].default_value = 0.65
        L.new(tc.outputs["Object"], gn.inputs["Vector"])
        gr = N.new("ShaderNodeValToRGB")
        gr.color_ramp.elements[0].position = 0.35
        gr.color_ramp.elements[0].color = (1 - 0.35 * WEAR,) * 3 + (1,)
        gr.color_ramp.elements[1].position = 0.65
        gr.color_ramp.elements[1].color = (1, 1, 1, 1)
        L.new(gn.outputs["Fac"], gr.inputs["Fac"])
        mg = N.new("ShaderNodeMixRGB")
        mg.blend_type = "MULTIPLY"
        mg.inputs["Fac"].default_value = 1
        L.new(out, mg.inputs["Color1"])
        L.new(gr.outputs["Color"], mg.inputs["Color2"])
        out = mg.outputs["Color"]
        sn = N.new("ShaderNodeTexNoise")
        sn.inputs["Scale"].default_value = 14
        sn.inputs["Detail"].default_value = 2
        L.new(tc.outputs["Object"], sn.inputs["Vector"])
        sr = N.new("ShaderNodeValToRGB")
        sr.color_ramp.elements[0].position = 0.68
        sr.color_ramp.elements[0].color = (0, 0, 0, 1)
        sr.color_ramp.elements[1].position = 0.72
        sr.color_ramp.elements[1].color = (0.035 * WEAR,) * 3 + (1,)
        L.new(sn.outputs["Fac"], sr.inputs["Fac"])
        ms = N.new("ShaderNodeMixRGB")
        ms.blend_type = "ADD"
        ms.inputs["Fac"].default_value = 1
        L.new(out, ms.inputs["Color1"])
        L.new(sr.outputs["Color"], ms.inputs["Color2"])
        out = ms.outputs["Color"]
        b.inputs["Roughness"].default_value = max(b.inputs["Roughness"].default_value, 0.55)
    L.new(out, b.inputs["Base Color"])
    return sw


def weather_np(img, x, y, seed=0, amount=1.0):
    """Numpy weathering for generated textures. img HxWx3 in 0..1 (display colour); x, y in studs (HxW).
    Blotchy grime, vertical drip streaks, light scuffs and a little desaturation."""
    import numpy as np

    rs = np.random.RandomState(seed)

    def vnoise(f):
        # smooth value noise from random sine sums (no scipy needed)
        n = np.zeros_like(x)
        for k in range(6):
            a = rs.uniform(0, 2 * math.pi, 3)
            fx, fy = rs.uniform(0.6, 1.4, 2) * f * (1.7 ** k)
            n += np.sin(x * fx + a[0] + np.sin(y * fy * 0.7 + a[1])) * np.sin(y * fy + a[2]) / (1.6 ** k)
        return n / 2.2

    grey = img.mean(axis=2, keepdims=True)
    img = img * (1 - 0.25 * amount) + grey * 0.25 * amount
    grime = np.clip(vnoise(0.35) * 0.5 + 0.5, 0, 1)
    img = img * (1 - 0.4 * amount * np.clip(grime - 0.35, 0, 1)[..., None] / 0.65)
    streak = np.clip(np.sin(x * 2.3 + vnoise(0.2) * 3) * 0.5 + 0.5, 0, 1) ** 8 * np.clip(vnoise(0.15) + 0.3, 0, 1)
    img = img * (1 - 0.22 * amount * streak[..., None])
    scuff = (np.clip(vnoise(3.0), 0, 1) > 0.55).astype(np.float32)
    img = img + 0.07 * amount * scuff[..., None]
    return np.clip(img, 0, 1)


def finish_textured(groups, out_dir, tex_size=512, tri_limit=20000, decimate=None, plain=None):
    """Join each group into ONE mesh, smart-UV it, bake its paint to <group>_color.png, export <group>.fbx
    with that texture, and write manifest.json (MeshPart centre offset from the group origin, Roblox space).
    tex_size: one number, or {group name: size} (512 for names not listed).
    plain: {group name: {"color": [r, g, b], "material": "Neon"}} for groups with no texture (the game sets
    MeshPart.Color and Material, for example glowing eyes)."""
    plain = plain or {}
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    os.makedirs(out_dir, exist_ok=True)
    manifest = {"units": "studs", "axes": "Roblox (Y up, -Z forward)", "groups": {}}
    for g in groups:
        objs = [o for o, _ in g.objs]
        for o in objs:
            _apply_mods(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        j = bpy.context.view_layer.objects.active
        j.name = g.name
        if decimate and g.name in decimate:
            # phone budget: collapse to a ratio of the triangles (keeps the silhouette, drops round detail)
            mod = j.modifiers.new("Dec", "DECIMATE")
            mod.ratio = decimate[g.name]
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.context.scene.cursor.location = R(*g.origin)
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        if g.name not in plain:
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006)
            bpy.ops.object.mode_set(mode="OBJECT")
            png = os.path.join(out_dir, g.name + "_color.png")
            ts = tex_size.get(g.name, 512) if isinstance(tex_size, dict) else tex_size
            img = bpy.data.images.new(g.name + "_color", ts, ts)
            for m in j.data.materials:
                nt = m.node_tree
                # the diffuse colour pass scales by (1 - metallic): bake metals as plain colour
                if "Principled BSDF" in nt.nodes:
                    nt.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.0
                t = nt.nodes.new("ShaderNodeTexImage")
                t.image = img
                nt.nodes.active = t
            scene.cycles.bake_type = "DIFFUSE"
            scene.render.bake.use_pass_direct = False
            scene.render.bake.use_pass_indirect = False
            scene.render.bake.use_pass_color = True
            scene.render.bake.margin = 4
            bpy.ops.object.bake(type="DIFFUSE")
            img.filepath_raw = png
            img.file_format = "PNG"
            img.save()
            # one material with the baked image, so Roblox gets one MeshPart with one texture
            bm_ = bpy.data.materials.new(g.name + "_Baked")
            bm_.use_nodes = True
            t = bm_.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = img
            bm_.node_tree.links.new(t.outputs["Color"], bm_.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
            j.data.materials.clear()
            j.data.materials.append(bm_)
        tris = sum(len(p.vertices) - 2 for p in j.data.polygons)
        assert tris <= tri_limit, f"{j.name}: {tris} triangles"
        ws = [j.matrix_world @ v.co for v in j.data.vertices]
        lo = Vector((min(p.x for p in ws), min(p.y for p in ws), min(p.z for p in ws)))
        hi = Vector((max(p.x for p in ws), max(p.y for p in ws), max(p.z for p in ws)))
        mid = (lo + hi) / 2 - R(*g.origin)
        size = hi - lo
        bpy.ops.object.select_all(action="DESELECT")
        j.select_set(True)
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(out_dir, g.name + ".fbx"),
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
        manifest["groups"][g.name] = {
            "origin": list(g.origin),
            "triangles": tris,
            **(plain[g.name] if g.name in plain else {"texture": g.name + "_color.png"}),
            "center": [round(mid.x, 4), round(mid.z, 4), round(-mid.y, 4)],
            "size": [round(size.x, 4), round(size.z, 4), round(size.y, 4)],
        }
        print(f"GROUP {g.name}: {tris} tris")
    with open(os.path.join(out_dir, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=2)
    return manifest


def preview(path, target=(0, 1.5, 0), cam_offset=(9, 6, 9), lens=50, ground=True, res=(1280, 800), samples=96, ground_rgb=(150, 120, 85)):
    scene = bpy.context.scene
    if ground:
        bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
        g = bpy.context.object
        m = bpy.data.materials.new("Ground")
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = tuple((c / 255) ** 2.2 for c in ground_rgb) + (1,)
        g.data.materials.append(m)
    world = bpy.data.worlds.new("Sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.65, 0.8, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.world = world
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(30)))
    bpy.context.object.data.energy = 3.5
    bpy.context.object.data.angle = math.radians(5)
    t = R(*target)
    bpy.ops.object.camera_add(location=t + R(*cam_offset))
    cam = bpy.context.object
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.clip_end = 2000
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "CUDA"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:
        print("GPU render not available:", e)
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.view_settings.look = "Medium High Contrast"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
