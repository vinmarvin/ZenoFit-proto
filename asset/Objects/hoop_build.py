"""Procedural ZenoFit prop: a light bent-wood meditation hoop for Arm Circles (~0.37 m across).

Run headless (Blender 5.x):
  flatpak run --filesystem=<repo>/asset/Objects org.blender.Blender -b \
      --python <repo>/asset/Objects/hoop_build.py -- <out_dir> [preview_dir]

Outputs <out_dir>/MeditationHoop.glb and <out_dir>/MeditationHoop.blend. Units: metres, Z up in
Blender (glTF converts to +Y up). Node / material contract used by
godot/mechanics/meditation_hoop_prop.gd:
  MeditationHoop  root, origin = hoop centre; the hoop lies in Blender XY (normal = Blender +Z,
                  i.e. Godot local +Y). Ring centre-line radius HOOP_MAJOR_M.
  Hoop_Wood       honey hinoki wood with a packed grain texture running along the ring
  Hoop_Accent     thin inlay band on the inner face (tinted per hand: Mint = left, Amber = right)
  Hoop_Brass      four small studs at 12 / 3 / 6 / 9 o'clock on both faces
  Hoop_Binding    dark cord wraps at 45 / 135 / 225 / 315 degrees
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

HOOP_MAJOR_M = 0.17
TUBE_RADIAL_M = 0.016      # half-thickness in the hoop plane
TUBE_AXIAL_M = 0.019       # half-depth along the hoop normal
SEG = 72
MINOR_SEG = 12
GRAIN_W = 512
GRAIN_H = 64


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


def grain_image():
    """Hinoki-like grain: soft growth lines that wander along the ring (u = along the ring)."""
    img = bpy.data.images.new("Hoop_Grain", GRAIN_W, GRAIN_H, alpha=False)
    base = (0.80, 0.58, 0.33)
    px = [0.0] * (GRAIN_W * GRAIN_H * 4)
    for y in range(GRAIN_H):
        for x in range(GRAIN_W):
            u = x / GRAIN_W
            v = y / GRAIN_H
            warp = 1.4 * math.sin(math.tau * (u * 3.0)) + 0.55 * math.sin(math.tau * (u * 11.0 + 0.3))
            s = math.sin(math.tau * v * 5.0 + warp)
            line = max(0.0, s) ** 10
            fine = 0.04 * math.sin(math.tau * (v * 37.0 + u * 2.0))
            k = 1.0 - 0.22 * line + fine
            i = (y * GRAIN_W + x) * 4
            px[i] = base[0] * k
            px[i + 1] = base[1] * k
            px[i + 2] = base[2] * k * 0.96
            px[i + 3] = 1.0
    img.pixels = px
    img.pack()
    return img


def link_mesh(name, bm, materials, parent, smooth=True):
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


def ring_tube(name, major, radial, axial, mat, parent, seg, minor_seg, uv_repeat=0.0, z=0.0):
    """Torus in the XY plane with an elliptic section; optional UVs (u along ring)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap") if uv_repeat > 0.0 else None
    rings = []
    for i in range(seg):
        a = math.tau * i / seg
        ring = []
        for j in range(minor_seg):
            b = math.tau * j / minor_seg
            rr = major + radial * math.cos(b)
            ring.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), z + axial * math.sin(b))))
        rings.append(ring)
    for i in range(seg):
        for j in range(minor_seg):
            i2 = (i + 1) % seg
            j2 = (j + 1) % minor_seg
            f = bm.faces.new((rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2]))
            if uv_layer is not None:
                us = (i / seg * uv_repeat, (i + 1) / seg * uv_repeat)
                vs = (j / minor_seg, (j + 1) / minor_seg)
                for loop, (uu, vv) in zip(f.loops, ((us[0], vs[0]), (us[1], vs[0]), (us[1], vs[1]), (us[0], vs[1]))):
                    loop[uv_layer].uv = (uu, vv)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return link_mesh(name, bm, [mat], parent)


def stud(bm, center, normal, radius, height, seg=10):
    """Low dome sitting on the hoop face."""
    n = Vector(normal).normalized()
    t1 = n.orthogonal().normalized()
    t2 = n.cross(t1)
    base = []
    for k in range(seg):
        a = math.tau * k / seg
        base.append(bm.verts.new(center + (t1 * math.cos(a) + t2 * math.sin(a)) * radius))
    mid = []
    for k in range(seg):
        a = math.tau * k / seg
        mid.append(bm.verts.new(center + n * height * 0.7 + (t1 * math.cos(a) + t2 * math.sin(a)) * radius * 0.7))
    top = bm.verts.new(center + n * height)
    for k in range(seg):
        k2 = (k + 1) % seg
        bm.faces.new((base[k], base[k2], mid[k2], mid[k]))
        bm.faces.new((mid[k], mid[k2], top))


def binding(bm, angle, offsets, radial, axial, minor, seg=10):
    """Cord wraps around the tube at `angle` (several tight loops along the tangent)."""
    radial_dir = Vector((math.cos(angle), math.sin(angle), 0.0))
    tangent = Vector((-math.sin(angle), math.cos(angle), 0.0))
    for off in offsets:
        c = radial_dir * HOOP_MAJOR_M + tangent * off
        rings = []
        for i in range(seg):
            b = math.tau * i / seg
            pc = c + radial_dir * (radial + minor * 0.6) * math.cos(b) + Vector((0, 0, 1)) * (axial + minor * 0.6) * math.sin(b)
            out = (radial_dir * math.cos(b) * (axial / radial) + Vector((0, 0, 1)) * math.sin(b)).normalized()
            ring = []
            for j in range(6):
                g = math.tau * j / 6
                ring.append(bm.verts.new(pc + out * minor * math.cos(g) + tangent * minor * math.sin(g)))
            rings.append(ring)
        for i in range(seg):
            for j in range(6):
                i2 = (i + 1) % seg
                j2 = (j + 1) % 6
                bm.faces.new((rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2]))


def build():
    wood = make_material("Hoop_Wood", (0.80, 0.58, 0.33), roughness=0.5, image=grain_image())
    accent = make_material("Hoop_Accent", (0.32, 0.85, 0.72), roughness=0.3)
    brass = make_material("Hoop_Brass", (0.78, 0.60, 0.26), roughness=0.3, metallic=0.6)
    cord = make_material("Hoop_Binding", (0.24, 0.16, 0.11), roughness=0.85)

    root = bpy.data.objects.new("MeditationHoop", None)
    bpy.context.collection.objects.link(root)
    root.empty_display_size = 0.1

    ring_tube("Hoop_Wood", HOOP_MAJOR_M, TUBE_RADIAL_M, TUBE_AXIAL_M, wood, root, SEG, MINOR_SEG, uv_repeat=3.0)
    # Inlay band slightly proud of the inner face so it reads as a glowing line.
    ring_tube("Hoop_Inlay", HOOP_MAJOR_M - TUBE_RADIAL_M + 0.0018, 0.0026, 0.0052, accent, root, SEG, 6)

    bm = bmesh.new()
    for k in range(4):
        a = math.tau * k / 4 + math.pi * 0.5
        c = Vector((math.cos(a), math.sin(a), 0.0)) * HOOP_MAJOR_M
        for zs in (1.0, -1.0):
            stud(bm, c + Vector((0, 0, zs * TUBE_AXIAL_M * 0.96)), (0, 0, zs), 0.0068, 0.0042)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh("Hoop_Studs", bm, [brass], root)

    bm = bmesh.new()
    for k in range(4):
        a = math.tau * k / 4 + math.pi * 0.25
        binding(bm, a, (-0.009, -0.003, 0.003, 0.009), TUBE_RADIAL_M, TUBE_AXIAL_M, 0.0024)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    link_mesh("Hoop_Bindings", bm, [cord], root)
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
    root.rotation_euler = (math.radians(70), 0.0, math.radians(20))
    bpy.context.view_layer.update()
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    target = Vector((0.0, 0.0, 0.0))
    cam.location = Vector((0.0, -0.95, 0.12))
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
    export_glb(root, os.path.join(OUT_DIR, "MeditationHoop.glb"))
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        render_preview(root, os.path.join(PREVIEW_DIR, "MeditationHoop.png"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "MeditationHoop.blend"))
    print("HOOP MeditationHoop.glb: %d tris, outer diameter %.3f m" % (tri_count(objs), 2 * (HOOP_MAJOR_M + TUBE_RADIAL_M)))


main()
