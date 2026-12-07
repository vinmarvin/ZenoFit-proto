"""Procedural ZenoFit hand-held prop: a short wooden practice sword (bokken, ~0.40 m).

Run headless (Blender 5.x):
  flatpak run --filesystem=<repo>/asset/Objects org.blender.Blender -b \
      --python <repo>/asset/Objects/bokken_build.py -- <out_dir> [preview_dir]

Outputs <out_dir>/Bokken.glb and <out_dir>/Bokken.blend. Units: metres, Z up in Blender
(glTF converts to +Y up). Node / material contract used by godot/mechanics/wooden_sword_prop.gd:
  Bokken          root, origin = centre of the grip (where the fist closes)
  blade           points along +Z (Godot +Y); edge-spine axis = Blender Y (Godot -Z);
                  thickness axis = X
  Bokken_Wood     blade wood   (recoloured per exercise in Godot: red oak / white oak)
  Bokken_Grip     grip wood    (recoloured, slightly darker)
  Bokken_Accent   tsuba ring   (tinted per hand: Mint = left, Amber = right)
  Bokken_Stopper  off-white rubber stopper above the tsuba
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

GRIP_BOTTOM = -0.055
GRIP_TOP = 0.062
BLADE_START = 0.074
BLADE_TIP = 0.345
RING_VERTS = 14


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


def make_material(name, color, roughness=0.55, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = (color[0], color[1], color[2], 1.0)
    return mat


def link_mesh(name, bm, materials, parent):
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


def lofted(name, stations, mat, parent, cap_bottom=True, tip=None):
    """stations: list of (z, half_x, half_y, offset_y). Elliptic rings lofted along Z."""
    bm = bmesh.new()
    rings = []
    for z, hx, hy, oy in stations:
        ring = []
        for k in range(RING_VERTS):
            a = math.tau * k / RING_VERTS
            ring.append(bm.verts.new((math.cos(a) * hx, oy + math.sin(a) * hy, z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(RING_VERTS):
            k2 = (k + 1) % RING_VERTS
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    if cap_bottom:
        c = bm.verts.new((0.0, stations[0][3], stations[0][0] - 0.004))
        for k in range(RING_VERTS):
            bm.faces.new((rings[0][(k + 1) % RING_VERTS], rings[0][k], c))
    if tip is not None:
        t = bm.verts.new(tip)
        last = rings[-1]
        for k in range(RING_VERTS):
            bm.faces.new((last[k], last[(k + 1) % RING_VERTS], t))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(name, bm, [mat], parent)


def torus(name, major, minor, z, mat, parent, flatten=1.0, seg=24, minor_seg=8):
    bm = bmesh.new()
    rings = []
    for i in range(seg):
        a = math.tau * i / seg
        ring = []
        for j in range(minor_seg):
            b = math.tau * j / minor_seg
            rr = major + minor * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a) * 0.86, z + minor * flatten * math.sin(b))))
        rings.append(ring)
    for i in range(seg):
        for j in range(minor_seg):
            bm.faces.new((rings[i][j], rings[(i + 1) % seg][j],
                          rings[(i + 1) % seg][(j + 1) % minor_seg], rings[i][(j + 1) % minor_seg]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(name, bm, [mat], parent)


def build():
    wood = make_material("Bokken_Wood", (0.55, 0.22, 0.13), roughness=0.48)
    grip = make_material("Bokken_Grip", (0.42, 0.16, 0.09), roughness=0.62)
    accent = make_material("Bokken_Accent", (0.95, 0.68, 0.28), roughness=0.35)
    stopper = make_material("Bokken_Stopper", (0.93, 0.91, 0.86), roughness=0.7)

    root = bpy.data.objects.new("Bokken", None)
    bpy.context.collection.objects.link(root)
    root.empty_display_size = 0.05

    # Grip (tsuka): oval, slightly swollen in the middle, rounded butt.
    g = []
    n = 9
    for i in range(n):
        t = i / (n - 1)
        z = GRIP_BOTTOM + (GRIP_TOP - GRIP_BOTTOM) * t
        swell = 1.0 + 0.06 * math.sin(math.pi * t)
        end = 0.82 if i == 0 else 1.0
        g.append((z, 0.0118 * swell * end, 0.0150 * swell * end, 0.0))
    lofted("Bokken_Grip", g, grip, root)

    # Tsuba (hand-coloured ring) and the white rubber stopper above it.
    torus("Bokken_Tsuba", 0.024, 0.0075, GRIP_TOP + 0.004, accent, root, flatten=0.55)
    s = [(GRIP_TOP + 0.0, 0.0135, 0.0168, 0.0), (BLADE_START + 0.0, 0.0135, 0.0168, 0.0)]
    lofted("Bokken_Stopper", s, stopper, root, cap_bottom=False)

    # Blade: lenticular section (thin X, deeper edge-spine Y), gentle curve (sori) toward the
    # spine, tapering into a slanted rounded tip.
    b = []
    m = 14
    for i in range(m):
        t = i / (m - 1)
        z = BLADE_START + (BLADE_TIP - 0.028 - BLADE_START) * t
        hx = 0.0098 - 0.0022 * t
        hy = 0.0148 - 0.0030 * t
        sori = 0.010 * t * t
        b.append((z, hx, hy, sori))
    # Tip taper.
    for z_off, f in ((0.010, 0.86), (0.019, 0.62), (0.025, 0.36)):
        z = BLADE_TIP - 0.028 + z_off
        b.append((z, 0.0076 * f, 0.0118 * f, 0.010 + 0.002 * z_off / 0.025 - 0.004 * (1 - f)))
    lofted("Bokken_Blade", b, wood, root, cap_bottom=True, tip=(0.0, 0.0085, BLADE_TIP))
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
    scene.display.shading.color_type = "MATERIAL"
    scene.render.resolution_x = 720
    scene.render.resolution_y = 720
    scene.render.film_transparent = True
    root.rotation_euler = (0.0, math.radians(75), 0.0)
    bpy.context.view_layer.update()
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    target = Vector((0.14, 0.0, 0.04))
    cam.location = Vector((0.14, -0.50, 0.16))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 50
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    root.rotation_euler = (0.0, 0.0, 0.0)


def main():
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    root = build()
    bpy.context.view_layer.update()
    objs = list(root.children_recursive)
    export_glb(root, os.path.join(OUT_DIR, "Bokken.glb"))
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        render_preview(root, os.path.join(PREVIEW_DIR, "Bokken.png"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "Bokken.blend"))
    print("BOKKEN Bokken.glb: %d tris, length %.3f m" % (tri_count(objs), BLADE_TIP - GRIP_BOTTOM))


main()
