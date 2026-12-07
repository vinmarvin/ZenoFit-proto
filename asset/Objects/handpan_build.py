"""Procedural ZenoFit prop: a steel handpan for Orbit Flow (0.50 m across at build scale).

Run headless (Blender 5.x):
  flatpak run --filesystem=<repo>/asset/Objects org.blender.Blender -b \
      --python <repo>/asset/Objects/handpan_build.py -- <out_dir> [preview_dir]

Outputs <out_dir>/Handpan.glb and <out_dir>/Handpan.blend. Units: metres, Z up in Blender
(glTF converts to +Y up). Node / material contract used by godot/mechanics/handpan_prop.gd:
  Handpan          root, origin = centre of the rim plane; the top shell (ding side) faces
                   Blender +Z (Godot local +Y). Shell radius PAN_RADIUS_M.
  Pan_Steel        raw iron/steel shells (cool grey, packed hammered-metal texture, planar UVs)
  Pan_Rim          darker rim band where the two shells meet
  ToneField_0..7   8 tone-field dimples on a circle at TONE_RING_RATIO * PAN_RADIUS_M, field i at
                   angle i * 45 deg from Blender +X toward +Y (Godot +X toward -Z). Each node's
                   origin is the field centre on the shell; material Tone_Accent (lit per hand).
  Ding             raised centre dome (Pan_Steel)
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

PAN_RADIUS_M = 0.25
TOP_HEIGHT_M = 0.085
BOTTOM_HEIGHT_M = 0.072
DING_RADIUS_M = 0.058
DING_RISE_M = 0.016
GU_RADIUS_M = 0.06
TONE_FIELDS = 8
TONE_RING_RATIO = 0.80
FIELD_RADIAL_M = 0.044
FIELD_TANGENT_M = 0.036
LATHE_SEG = 48


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


def make_material(name, color, roughness=0.55, metallic=0.0, image=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.diffuse_color = (color[0], color[1], color[2], 1.0)
    return mat


IRON_TEX = 256


def iron_image():
    """Hammered iron: cool grey with soft hammer dimples, faint concentric tooling rings and
    fine speckle (seeded, so the GLB is reproducible)."""
    import random
    rnd = random.Random(1907)
    n = IRON_TEX
    val = [[0.0] * n for _ in range(n)]
    for _ in range(420):
        cx, cy = rnd.uniform(0, n), rnd.uniform(0, n)
        rad = rnd.uniform(4.0, 11.0)
        amp = rnd.uniform(-0.07, 0.06)
        for y in range(int(cy - rad), int(cy + rad) + 1):
            for x in range(int(cx - rad), int(cx + rad) + 1):
                d = math.hypot(x - cx, y - cy) / rad
                if d < 1.0:
                    val[y % n][x % n] += amp * (1.0 - d * d)
    img = bpy.data.images.new("Pan_Iron", n, n, alpha=False)
    base = (0.50, 0.52, 0.55)
    px = [0.0] * (n * n * 4)
    for y in range(n):
        for x in range(n):
            r = math.hypot(x - n / 2, y - n / 2) / (n / 2)
            rings = 0.025 * math.sin(r * 90.0)
            k = 1.0 + val[y][x] + rings + rnd.uniform(-0.03, 0.03)
            i = (y * n + x) * 4
            px[i] = base[0] * k
            px[i + 1] = base[1] * k
            px[i + 2] = base[2] * k
            px[i + 3] = 1.0
    img.pixels = px
    img.pack()
    return img


def link_mesh(name, bm, materials, parent, uv_offset=None):
    # Planar top-down UVs over the whole pan (one hammered-iron texture across the shell).
    uv = bm.loops.layers.uv.new("UVMap")
    off = uv_offset if uv_offset is not None else Vector((0.0, 0.0, 0.0))
    span = 2.0 * (PAN_RADIUS_M + 0.01)
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co + off
            loop[uv].uv = (co.x / span + 0.5, co.y / span + 0.5)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    for p in mesh.polygons:
        p.use_smooth = True
    return obj


def top_z(rho):
    """Upper shell height at radius rho (flattened dome, steeper near the rim)."""
    q = max(0.0, 1.0 - (rho / PAN_RADIUS_M) ** 2)
    return TOP_HEIGHT_M * q ** 0.8


def top_normal(rho, ang):
    e = 0.0005
    dz = (top_z(rho + e) - top_z(max(0.0, rho - e))) / (2 * e)
    radial = Vector((math.cos(ang), math.sin(ang), 0.0))
    return Vector((0.0, 0.0, 1.0)) - radial * dz


def lathe(name, profile, mat, parent, cap_top=None):
    """profile: list of (rho, z) from centre outward. Revolved around Z."""
    bm = bmesh.new()
    rings = []
    for rho, z in profile:
        ring = []
        for k in range(LATHE_SEG):
            a = math.tau * k / LATHE_SEG
            ring.append(bm.verts.new((rho * math.cos(a), rho * math.sin(a), z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(LATHE_SEG):
            k2 = (k + 1) % LATHE_SEG
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    if cap_top is not None:
        c = bm.verts.new((0.0, 0.0, cap_top))
        for k in range(LATHE_SEG):
            bm.faces.new((rings[0][(k + 1) % LATHE_SEG], rings[0][k], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(name, bm, [mat], parent)


def tone_field(name, idx, mat, parent):
    """Elliptic dimple conforming to the shell: raised rim, gently sunken centre (always above
    the shell so it never z-fights)."""
    ang = math.tau * idx / TONE_FIELDS
    rho0 = PAN_RADIUS_M * TONE_RING_RATIO
    radial = Vector((math.cos(ang), math.sin(ang), 0.0))
    tangent = Vector((-math.sin(ang), math.cos(ang), 0.0))
    centre = radial * rho0 + Vector((0, 0, top_z(rho0)))
    obj_origin = centre.copy()
    bm = bmesh.new()
    rings_n = 5
    seg = 20
    centre_v = None
    rings = []
    for r_i in range(rings_n + 1):
        t = r_i / rings_n
        ring = []
        for k in range(seg if r_i > 0 else 1):
            a = math.tau * k / seg
            pr = radial * (rho0 + math.cos(a) * FIELD_RADIAL_M * t) + tangent * (math.sin(a) * FIELD_TANGENT_M * t)
            rho = pr.length
            pa = math.atan2(pr.y, pr.x)
            lift = 0.0012 + 0.0026 * t ** 3
            p = Vector((pr.x, pr.y, top_z(rho))) + top_normal(rho, pa).normalized() * lift
            ring.append(bm.verts.new(p - obj_origin))
        rings.append(ring)
    centre_v = rings[0][0]
    for k in range(seg):
        bm.faces.new((centre_v, rings[1][k], rings[1][(k + 1) % seg]))
    for r_i in range(1, rings_n):
        for k in range(seg):
            k2 = (k + 1) % seg
            bm.faces.new((rings[r_i][k], rings[r_i + 1][k], rings[r_i + 1][k2], rings[r_i][k2]))
    # Short skirt down to the shell so the rim reads as a raised lip from the side.
    skirt = []
    for k in range(seg):
        a = math.tau * k / seg
        pr = radial * (rho0 + math.cos(a) * FIELD_RADIAL_M * 1.04) + tangent * (math.sin(a) * FIELD_TANGENT_M * 1.04)
        skirt.append(bm.verts.new(Vector((pr.x, pr.y, top_z(pr.length) - 0.001)) - obj_origin))
    for k in range(seg):
        k2 = (k + 1) % seg
        bm.faces.new((rings[rings_n][k], skirt[k], skirt[k2], rings[rings_n][k2]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = link_mesh(name, bm, [mat], parent, uv_offset=obj_origin)
    obj.location = obj_origin
    return obj


def build():
    steel = make_material("Pan_Steel", (0.50, 0.52, 0.55), roughness=0.42, metallic=0.55, image=iron_image())
    rim_mat = make_material("Pan_Rim", (0.17, 0.18, 0.19), roughness=0.55, metallic=0.5)
    tone = make_material("Tone_Accent", (0.38, 0.40, 0.43), roughness=0.35, metallic=0.55)

    root = bpy.data.objects.new("Handpan", None)
    bpy.context.collection.objects.link(root)
    root.empty_display_size = 0.12

    # Upper shell (ding opening in the middle is covered by the Ding dome).
    top = []
    n = 16
    for i in range(n + 1):
        rho = DING_RADIUS_M * 0.92 + (PAN_RADIUS_M - DING_RADIUS_M * 0.92) * (i / n) ** 0.9
        top.append((rho, top_z(rho)))
    lathe("Pan_TopShell", top, steel, root)

    # Ding: raised centre dome blending into the shell.
    ding = []
    base_z = top_z(DING_RADIUS_M)
    m = 8
    for i in range(m + 1):
        t = i / m
        rho = DING_RADIUS_M * t
        ding.append((rho, base_z + DING_RISE_M * (1.0 - t * t) ** 0.7))
    lathe("Ding", ding[1:], steel, root, cap_top=base_z + DING_RISE_M)

    # Lower shell with the Gu opening.
    bottom = []
    for i in range(n + 1):
        rho = PAN_RADIUS_M - (PAN_RADIUS_M - GU_RADIUS_M) * (i / n)
        q = max(0.0, 1.0 - (rho / PAN_RADIUS_M) ** 2)
        bottom.append((rho, -BOTTOM_HEIGHT_M * q ** 0.85))
    lathe("Pan_BottomShell", bottom, steel, root)
    gu_z = bottom[-1][1]
    lathe("Pan_GuLip", [(GU_RADIUS_M, gu_z), (GU_RADIUS_M * 0.97, gu_z + 0.012)], rim_mat, root)

    # Rim band where the shells are glued.
    bm = bmesh.new()
    rings = []
    for i in range(LATHE_SEG):
        a = math.tau * i / LATHE_SEG
        ring = []
        for j in range(8):
            b = math.tau * j / 8
            rr = PAN_RADIUS_M + 0.004 + 0.0055 * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), 0.0075 * math.sin(b))))
        rings.append(ring)
    for i in range(LATHE_SEG):
        for j in range(8):
            bm.faces.new((rings[i][j], rings[(i + 1) % LATHE_SEG][j],
                          rings[(i + 1) % LATHE_SEG][(j + 1) % 8], rings[i][(j + 1) % 8]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh("Pan_Rim", bm, [rim_mat], root)

    for i in range(TONE_FIELDS):
        tone_field("ToneField_%d" % i, i, tone, root)
    return root


def tri_count(objs):
    return sum(len(p.vertices) - 2 for o in objs if o.type == "MESH" for p in o.data.polygons)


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


def render_preview(root, path):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.render.resolution_x = 720
    scene.render.resolution_y = 720
    scene.render.film_transparent = True
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    target = Vector((0.0, 0.0, 0.0))
    cam.location = Vector((0.0, -0.95, 0.70))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 50
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def main():
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    root = build()
    bpy.context.view_layer.update()
    objs = list(root.children_recursive)
    export_glb(root, os.path.join(OUT_DIR, "Handpan.glb"))
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        render_preview(root, os.path.join(PREVIEW_DIR, "Handpan.png"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "Handpan.blend"))
    print("HANDPAN Handpan.glb: %d tris, diameter %.3f m, %d tone fields" % (tri_count(objs), 2 * PAN_RADIUS_M, TONE_FIELDS))


main()
