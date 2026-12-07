"""Procedural ZenoFit hand-held prop: an iron folding fan (tessen, ~0.25 m) for Wrist Twist.

Run headless (Blender 5.x):
  flatpak run --filesystem=<repo>/asset/Objects org.blender.Blender -b \
      --python <repo>/asset/Objects/tessen_build.py -- <out_dir> [preview_dir]

Outputs <out_dir>/Tessen.glb and <out_dir>/Tessen.blend. Units: metres, Z up in Blender (glTF
converts to +Y up). Node / material contract used by godot/mechanics/tessen_prop.gd:
  Tessen          root, origin = the pivot rivet (held in the fist)
  Rib_0..Rib_10   one node per rib, origin at the pivot, built CLOSED: every rib points along
                  Blender +Z (Godot +Y) and lies in the Blender XZ plane (Godot XY; the fan faces
                  Godot +/-Z). Godot spreads them by rotating each node about its local Z.
                  Rib_0 and Rib_10 are the heavy iron guards (Tessen_Iron); the inner ribs are
                  lacquered (Tessen_Rib). The pleated leaf is generated in Godot between ribs.
  Tessen_Rivet    pivot cap (Tessen_Accent, tinted per hand: Mint = left, Amber = right)
  Tessen_Tassel   short cord + tassel hanging below the pivot (Tessen_Cord)
Rib geometry: leaf band from LEAF_INNER_M to LEAF_OUTER_M along the rib.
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

RIB_COUNT = 11
RIB_LENGTH_M = 0.245
LEAF_INNER_M = 0.085
LEAF_OUTER_M = 0.235
PREVIEW_OPEN_DEG = 150.0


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


def link_mesh(name, bm, materials, parent, smooth=False):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    for p in mesh.polygons:
        p.use_smooth = smooth
    return obj


def rib_mesh(bm, length, w_base, w_tip, t_base, t_tip, z0=0.0):
    """Tapered slat along +Z: width in X, thickness in Y, rounded tip, pivot boss at the base."""
    stations = []
    n = 8
    for i in range(n + 1):
        u = i / n
        z = z0 + (length - z0) * u
        w = w_base + (w_tip - w_base) * u
        t = t_base + (t_tip - t_base) * u
        if i == n:
            w *= 0.55
        stations.append((z, w * 0.5, t * 0.5))
    rings = []
    for z, hw, ht in stations:
        rings.append([bm.verts.new((-hw, -ht, z)), bm.verts.new((hw, -ht, z)),
                      bm.verts.new((hw, ht, z)), bm.verts.new((-hw, ht, z))])
    for i in range(len(rings) - 1):
        for k in range(4):
            k2 = (k + 1) % 4
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    tip = bm.verts.new((0.0, 0.0, length + 0.006))
    for k in range(4):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % 4], tip))
    bm.faces.new(list(reversed(rings[0])))
    # Pivot boss: small disc around the rivet so the closed fan reads as one stack.
    seg = 12
    top, bot = [], []
    for k in range(seg):
        a = math.tau * k / seg
        top.append(bm.verts.new((math.cos(a) * w_base * 0.75, t_base * 0.5, math.sin(a) * w_base * 0.75)))
        bot.append(bm.verts.new((math.cos(a) * w_base * 0.75, -t_base * 0.5, math.sin(a) * w_base * 0.75)))
    for k in range(seg):
        k2 = (k + 1) % seg
        bm.faces.new((bot[k], bot[k2], top[k2], top[k]))
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))


def build():
    iron = make_material("Tessen_Iron", (0.20, 0.21, 0.23), roughness=0.45, metallic=0.6)
    rib = make_material("Tessen_Rib", (0.12, 0.08, 0.07), roughness=0.4)
    accent = make_material("Tessen_Accent", (0.95, 0.68, 0.28), roughness=0.3, metallic=0.3)
    cord = make_material("Tessen_Cord", (0.55, 0.12, 0.10), roughness=0.8)

    root = bpy.data.objects.new("Tessen", None)
    bpy.context.collection.objects.link(root)
    root.empty_display_size = 0.05

    for i in range(RIB_COUNT):
        guard = i == 0 or i == RIB_COUNT - 1
        bm = bmesh.new()
        if guard:
            rib_mesh(bm, RIB_LENGTH_M, 0.017, 0.010, 0.0042, 0.0026)
        else:
            rib_mesh(bm, LEAF_OUTER_M - 0.004, 0.011, 0.0055, 0.0018, 0.0012)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        obj = link_mesh("Rib_%d" % i, bm, [iron if guard else rib], root)
        # Stack ribs very slightly along the pivot axis so closed ribs don't z-fight.
        obj.location = (0.0, (i - (RIB_COUNT - 1) * 0.5) * 0.0021, 0.0)

    # Rivet caps on both faces.
    bm = bmesh.new()
    seg = 14
    for side in (1.0, -1.0):
        y0 = side * ((RIB_COUNT - 1) * 0.5 * 0.0021 + 0.0026)
        ring = [bm.verts.new((math.cos(math.tau * k / seg) * 0.0085, y0, math.sin(math.tau * k / seg) * 0.0085)) for k in range(seg)]
        ring2 = [bm.verts.new((math.cos(math.tau * k / seg) * 0.0055, y0 + side * 0.0035, math.sin(math.tau * k / seg) * 0.0055)) for k in range(seg)]
        for k in range(seg):
            k2 = (k + 1) % seg
            bm.faces.new((ring[k], ring[k2], ring2[k2], ring2[k]))
        bm.faces.new(ring2 if side > 0 else list(reversed(ring2)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh("Tessen_Rivet", bm, [accent], root, smooth=True)

    # Tassel: cord loop below the pivot ending in a small bundle.
    bm = bmesh.new()
    pts = [Vector((0.0, 0.0, -0.010)), Vector((0.003, 0.0, -0.030)), Vector((-0.002, 0.0, -0.050)), Vector((0.0, 0.0, -0.062))]
    seg = 6
    prev = None
    for p in pts:
        ring = [bm.verts.new(p + Vector((math.cos(math.tau * k / seg) * 0.0018, math.sin(math.tau * k / seg) * 0.0018, 0.0))) for k in range(seg)]
        if prev is not None:
            for k in range(seg):
                k2 = (k + 1) % seg
                bm.faces.new((prev[k], prev[k2], ring[k2], ring[k]))
        prev = ring
    tassel = []
    for zi, r in ((-0.062, 0.004), (-0.070, 0.0065), (-0.095, 0.0055)):
        tassel.append([bm.verts.new((math.cos(math.tau * k / 10) * r, math.sin(math.tau * k / 10) * r, zi)) for k in range(10)])
    for a, b in zip(tassel, tassel[1:]):
        for k in range(10):
            k2 = (k + 1) % 10
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    bm.faces.new(list(reversed(tassel[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh("Tessen_Tassel", bm, [cord], root, smooth=True)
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
    """Preview shows the fan spread open with a flat stand-in leaf (the real leaf is built in Godot)."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.render.resolution_x = 720
    scene.render.resolution_y = 720
    scene.render.film_transparent = True
    ribs = [o for o in root.children if o.name.startswith("Rib_")]
    ribs.sort(key=lambda o: int(o.name.split("_")[1]))
    for i, o in enumerate(ribs):
        o.rotation_euler = (0.0, math.radians(-PREVIEW_OPEN_DEG * 0.5 + PREVIEW_OPEN_DEG * i / (RIB_COUNT - 1)), 0.0)
    leaf_mat = make_material("Preview_Leaf", (0.13, 0.15, 0.20), roughness=0.8)
    bm = bmesh.new()
    seg = 40
    inner, outer = [], []
    for k in range(seg + 1):
        a = math.radians(-PREVIEW_OPEN_DEG * 0.5 + PREVIEW_OPEN_DEG * k / seg)
        inner.append(bm.verts.new((math.sin(a) * LEAF_INNER_M, -0.001, math.cos(a) * LEAF_INNER_M)))
        outer.append(bm.verts.new((math.sin(a) * LEAF_OUTER_M, -0.001, math.cos(a) * LEAF_OUTER_M)))
    for k in range(seg):
        bm.faces.new((inner[k], inner[k + 1], outer[k + 1], outer[k]))
    leaf = link_mesh("PreviewLeaf", bm, [leaf_mat], root)
    bpy.context.view_layer.update()
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    target = Vector((0.0, 0.0, 0.09))
    cam.location = Vector((0.12, -0.70, 0.20))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 50
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(leaf)
    for o in ribs:
        o.rotation_euler = (0.0, 0.0, 0.0)


def main():
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    root = build()
    bpy.context.view_layer.update()
    objs = list(root.children_recursive)
    export_glb(root, os.path.join(OUT_DIR, "Tessen.glb"))
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        render_preview(root, os.path.join(PREVIEW_DIR, "Tessen.png"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "Tessen.blend"))
    print("TESSEN Tessen.glb: %d tris, %d ribs, length %.3f m" % (tri_count(objs), RIB_COUNT, RIB_LENGTH_M))


main()
