"""Procedural low-poly ZenoFit dojo props: Furin (wind chime) and Chawan (tea bowl).

Run headless (Blender 5.x):
  flatpak run org.blender.Blender -b --python asset/Objects/zen_props_build.py -- <out_dir> [preview_dir]

Outputs <out_dir>/Furin.glb, <out_dir>/Chawan.glb and <out_dir>/ZenProps.blend.
Every prop keeps a separate "*_Accent" material so Godot can tint it Mint (left hand) /
Amber (right hand) at runtime, matching the hand-identity markers. Origins sit at the
visual centre of the part the player touches (bell body / bowl body). Units: metres, Z up
in Blender (glTF export converts to +Y up).
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(argv[0]) if argv else os.path.dirname(os.path.abspath(__file__))
PREVIEW_DIR = os.path.abspath(argv[1]) if len(argv) > 1 else ""


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


def make_material(name, color, roughness=0.5, metallic=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Alpha"].default_value = alpha
    if alpha < 0.999:
        try:
            mat.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            pass
    mat.diffuse_color = (color[0], color[1], color[2], alpha)
    return mat


def lathe(name, profile, steps, materials, mat_for_face=None, closed=False):
    """Spin an (r, z) profile around Z. mat_for_face(r_mid, z_mid, outward) -> material index."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for m in materials:
        mesh.materials.append(m)
    bm = bmesh.new()
    verts = [bm.verts.new((r, 0.0, z)) for r, z in profile]
    edges = [bm.edges.new((verts[i], verts[i + 1])) for i in range(len(verts) - 1)]
    if closed:
        edges.append(bm.edges.new((verts[-1], verts[0])))
    bmesh.ops.spin(bm, geom=verts + edges, axis=(0, 0, 1), cent=(0, 0, 0),
                   steps=steps, angle=math.tau, use_duplicate=False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # Drop degenerate faces produced by profile points on the axis.
    bad = [f for f in bm.faces if f.calc_area() < 1e-10]
    if bad:
        bmesh.ops.delete(bm, geom=bad, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if mat_for_face is not None:
        for f in bm.faces:
            c = f.calc_center_median()
            r = math.hypot(c.x, c.y)
            radial = Vector((c.x, c.y, 0.0)).normalized() if r > 1e-6 else Vector((0, 0, 1))
            outward = f.normal.dot(radial) > 0.0
            try:
                f.material_index = mat_for_face(r, c.z, outward, f.normal, c)
            except TypeError:
                f.material_index = mat_for_face(r, c.z, outward, f.normal)
    bm.to_mesh(mesh)
    bm.free()
    return obj


def smooth(obj, angle_deg=40.0):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle_deg))
    except Exception:
        bpy.ops.object.shade_smooth()


def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def add_box(name, size, loc, mat, parent):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj.location = loc
    obj.parent = parent
    return obj


def add_cylinder(name, radius, depth, loc, mat, parent, verts=8):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts,
                          radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj.location = loc
    obj.parent = parent
    return obj


def add_torus(name, major, minor, loc, rot, mat, parent, seg=12, minor_seg=6):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = math.tau * i / seg
        ring = []
        for j in range(minor_seg):
            b = math.tau * j / minor_seg
            rr = major + minor * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), minor * math.sin(b))))
        rings.append(ring)
    for i in range(seg):
        for j in range(minor_seg):
            a = rings[i][j]
            b = rings[(i + 1) % seg][j]
            c = rings[(i + 1) % seg][(j + 1) % minor_seg]
            d = rings[i][(j + 1) % minor_seg]
            bm.faces.new((a, b, c, d))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(mat)
    obj.location = loc
    obj.rotation_euler = rot
    obj.parent = parent
    return obj


def tri_count(objs):
    total = 0
    for o in objs:
        if o.type == "MESH":
            for p in o.data.polygons:
                total += len(p.vertices) - 2
    return total


def export_glb(root, path):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    root.select_set(True)
    for c in root.children_recursive:
        c.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_cameras=False,
                              export_lights=False, export_animations=False)


# ------------------------------------------------------------------------------
# Furin (wind chime): clear glass bell with a painted accent band, glass clapper,
# string and a tanzaku paper strip. Origin = bell body centre.
# ------------------------------------------------------------------------------
def build_furin():
    glass = make_material("Furin_Glass", (0.86, 0.94, 0.97), roughness=0.08, alpha=0.55)
    accent = make_material("Furin_Accent", (0.95, 0.68, 0.28), roughness=0.35)
    string = make_material("Furin_String", (0.80, 0.18, 0.16), roughness=0.8)
    paper = make_material("Furin_Tanzaku", (0.96, 0.93, 0.84), roughness=0.9)
    clapper_m = make_material("Furin_Clapper", (0.70, 0.86, 0.92), roughness=0.15, alpha=0.8)

    root = bpy.data.objects.new("Furin", None)
    bpy.context.collection.objects.link(root)

    # Bell profile (r, z): small top opening, rounded dome, flared lip. Bell centre ~ z = 0.
    bell_profile = [
        (0.004, 0.028), (0.014, 0.026), (0.024, 0.020), (0.032, 0.011),
        (0.037, 0.000), (0.040, -0.012), (0.042, -0.022), (0.045, -0.028),
    ]

    def bell_mat(_r, z, _outward, _n):
        return 1 if -0.016 <= z <= 0.006 else 0  # painted band around the belly

    bell = lathe("Furin_Bell", bell_profile, 28, [glass, accent], bell_mat)
    sol = bell.modifiers.new("Thickness", "SOLIDIFY")
    sol.thickness = 0.0022
    sol.offset = -1.0
    apply_modifiers(bell)
    bell.parent = root
    smooth(bell, 50.0)

    add_torus("Furin_Hook", 0.006, 0.0012, (0, 0, 0.038), (math.radians(90), 0, 0), string, root, 10, 5)
    add_cylinder("Furin_StringTop", 0.0009, 0.006, (0, 0, 0.030), string, root, 6)
    add_cylinder("Furin_String", 0.0009, 0.088, (0, 0, -0.024), string, root, 6)
    clap = add_cylinder("Furin_Clapper", 0.0065, 0.010, (0, 0, -0.030), clapper_m, root, 10)
    smooth(clap, 50.0)
    add_box("Furin_Tanzaku", (0.026, 0.0015, 0.085), (0, 0, -0.112), paper, root)
    # Thin accent stripe across the tanzaku so the hand colour also reads from below.
    add_box("Furin_TanzakuStripe", (0.027, 0.0019, 0.010), (0, 0, -0.082), accent, root)
    return root


# ------------------------------------------------------------------------------
# Chawan (tea bowl): raku-style bowl with foot ring, dark outer glaze, light inner
# glaze, accent drip band under the rim, optional matcha surface (separate node).
# Origin = bowl body centre.
# ------------------------------------------------------------------------------
def build_chawan():
    outer = make_material("Chawan_Glaze", (0.20, 0.16, 0.14), roughness=0.45)
    inner = make_material("Chawan_Inner", (0.86, 0.82, 0.74), roughness=0.4)
    accent = make_material("Chawan_Accent", (0.32, 0.85, 0.72), roughness=0.3)
    clay = make_material("Chawan_Clay", (0.62, 0.45, 0.32), roughness=0.85)
    matcha = make_material("Chawan_Matcha", (0.42, 0.55, 0.20), roughness=0.3)

    root = bpy.data.objects.new("Chawan", None)
    bpy.context.collection.objects.link(root)

    zc = -0.037  # shift so the bowl body centre is the origin
    p = [
        (0.000, 0.004), (0.021, 0.004), (0.023, 0.000), (0.030, 0.000), (0.031, 0.008),
        (0.034, 0.010), (0.047, 0.019), (0.057, 0.034), (0.0595, 0.042), (0.061, 0.047), (0.062, 0.052),
        (0.063, 0.058), (0.064, 0.067),
        (0.0645, 0.073), (0.062, 0.0755), (0.059, 0.072), (0.058, 0.058), (0.054, 0.040),
        (0.045, 0.025), (0.032, 0.015), (0.016, 0.0105), (0.000, 0.010),
    ]
    profile = [(r, z + zc) for r, z in p]

    def bowl_mat(r, z, outward, n, c=None):
        zz = z - zc
        if zz < 0.009 and r < 0.032:
            return 3  # unglazed clay foot ring
        if outward or (zz > 0.073):
            ang = math.atan2(c.y, c.x) if c is not None else 0.0
            # Wavy lower edge: glaze "drips" like a raku rim.
            drip = 0.052 - 0.010 * max(0.0, math.sin(ang * 5.0)) ** 3
            if zz >= drip:
                return 2  # accent glaze band under the rim
            return 0
        return 1  # inner glaze

    bowl = lathe("Chawan_Bowl", profile, 40, [outer, inner, accent, clay], bowl_mat)
    bowl.parent = root
    smooth(bowl, 45.0)

    # Matcha surface: a flat disc a bit below the rim (hide it in Godot if not wanted).
    mesh = bpy.data.meshes.new("Chawan_Matcha")
    disc = bpy.data.objects.new("Chawan_Matcha", mesh)
    bpy.context.collection.objects.link(disc)
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, cap_tris=False, segments=24, radius=0.0525)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(matcha)
    disc.location = (0, 0, 0.044 + zc)
    disc.parent = root
    return root


def render_preview(root, path):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.film_transparent = True
    objs = [root] + list(root.children_recursive)
    pts = []
    for o in objs:
        if o.type == "MESH":
            pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector((min(v.x for v in pts), min(v.y for v in pts), min(v.z for v in pts)))
    hi = Vector((max(v.x for v in pts), max(v.y for v in pts), max(v.z for v in pts)))
    centre = (lo + hi) * 0.5
    size = (hi - lo).length
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = centre + Vector((0.9, -1.4, 0.7)).normalized() * size * 2.2
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    hidden = [o for o in bpy.context.scene.objects if o not in objs and o != cam]
    for o in hidden:
        o.hide_render = True
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    bpy.data.objects.remove(cam)


def main():
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    furin = build_furin()
    chawan = build_chawan()
    chawan.location = (0.20, 0, 0)
    report = []
    for root, fname in ((furin, "Furin.glb"), (chawan, "Chawan.glb")):
        saved = root.location.copy()
        root.location = (0, 0, 0)
        bpy.context.view_layer.update()
        objs = list(root.children_recursive)
        pts = [o.matrix_world @ Vector(c) for o in objs if o.type == "MESH" for c in o.bound_box]
        dims = Vector((max(v.x for v in pts) - min(v.x for v in pts),
                       max(v.y for v in pts) - min(v.y for v in pts),
                       max(v.z for v in pts) - min(v.z for v in pts)))
        export_glb(root, os.path.join(OUT_DIR, fname))
        if PREVIEW_DIR:
            os.makedirs(PREVIEW_DIR, exist_ok=True)
            render_preview(root, os.path.join(PREVIEW_DIR, fname.replace(".glb", ".png")))
        report.append("%s: %d tris, %.3f x %.3f x %.3f m, nodes=%s" % (
            fname, tri_count(objs), dims.x, dims.y, dims.z, ",".join(o.name for o in objs)))
        root.location = saved
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "ZenProps.blend"))
    for line in report:
        print("ZEN_PROPS", line)


main()
