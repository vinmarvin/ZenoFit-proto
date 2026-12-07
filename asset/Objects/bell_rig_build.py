"""Procedural ZenoFit Shoulder Press prop: a hanging bronze bell rig with a rope pulley.

Run headless (Blender 5.x):
  flatpak run org.blender.Blender -b --python asset/Objects/bell_rig_build.py -- <out_dir> [preview_dir]

Outputs <out_dir>/BellRig.glb and <out_dir>/BellRig.blend. Units: metres, Z up in Blender
(glTF export converts to +Y up; Blender -Y faces the player = Godot +Z).

Node contract used by godot/mechanics/bell_rope_rig.gd:
  BellRig            root, origin = bell swing pivot (just under the beam)
  BellPivot          rotate about X to swing the bell (toward / away from the player)
    ClapperPivot     child of BellPivot; lags the bell swing so the clapper strikes the lip
  Pulley             grooved wheel in front of the bell; rotate about its local Y (glTF Z)
  RopeAnchor_L / _R  where the two ropes leave the pulley groove (left / right edge)
  RopeHandle         wooden grip template (origin = hand centre), duplicated per hand at runtime;
    HandleTop        where the rope joins the grip
Every material named "*_Accent" is tinted per hand in Godot (Mint = left, Amber = right).
Shadows are disabled in Godot; geometry stays low-poly with smooth shading.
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

BELL_STEPS = 36
HANDLE_STEPS = 16


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


def make_material(name, color, roughness=0.5, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = (color[0], color[1], color[2], 1.0)
    return mat


def new_empty(name, loc, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.empty_display_size = 0.03
    obj.location = loc
    obj.parent = parent
    return obj


def link_mesh(name, bm, materials, loc, parent):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    obj.parent = parent
    return obj


def lathe(name, profile, steps, materials, loc, parent, mat_for_face=None):
    """Spin an open (r, z) profile around Z. mat_for_face(r, z, outward) -> material index."""
    bm = bmesh.new()
    verts = [bm.verts.new((r, 0.0, z)) for r, z in profile]
    edges = [bm.edges.new((verts[i], verts[i + 1])) for i in range(len(verts) - 1)]
    bmesh.ops.spin(bm, geom=verts + edges, axis=(0, 0, 1), cent=(0, 0, 0),
                   steps=steps, angle=math.tau, use_duplicate=False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bad = [f for f in bm.faces if f.calc_area() < 1e-10]
    if bad:
        bmesh.ops.delete(bm, geom=bad, context="FACES")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if mat_for_face is not None:
        for f in bm.faces:
            c = f.calc_center_median()
            r = math.hypot(c.x, c.y)
            radial = Vector((c.x, c.y, 0.0)).normalized() if r > 1e-6 else Vector((0, 0, 1))
            f.material_index = mat_for_face(r, c.z, f.normal.dot(radial) > 0.0)
    return link_mesh(name, bm, materials, loc, parent)


def box(name, size, loc, mat, parent, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES",
                        profile=0.5)
    return link_mesh(name, bm, [mat], loc, parent)


def cylinder(name, radius, depth, loc, mat, parent, verts=12, rot=(0.0, 0.0, 0.0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts,
                          radius1=radius, radius2=radius, depth=depth)
    obj = link_mesh(name, bm, [mat], loc, parent)
    obj.rotation_euler = rot
    return obj


def sphere(name, radius, loc, mat, parent, seg=14, rings=8):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=radius)
    return link_mesh(name, bm, [mat], loc, parent)


def torus(name, major, minor, loc, mat, parent, seg=24, minor_seg=8, rot=(0.0, 0.0, 0.0)):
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
            bm.faces.new((rings[i][j], rings[(i + 1) % seg][j],
                          rings[(i + 1) % seg][(j + 1) % minor_seg], rings[i][(j + 1) % minor_seg]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = link_mesh(name, bm, [mat], loc, parent)
    obj.rotation_euler = rot
    return obj


def shade_smooth(obj, angle_deg=35.0):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = True
    try:
        bpy.context.view_layer.objects.active = obj
        for o in bpy.context.selected_objects:
            o.select_set(False)
        obj.select_set(True)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle_deg))
    except Exception:
        pass


def build_rig():
    wood = make_material("Rig_Wood", (0.36, 0.23, 0.13), roughness=0.62)
    wood_dark = make_material("Rig_WoodDark", (0.20, 0.13, 0.08), roughness=0.55)
    iron = make_material("Rig_Iron", (0.10, 0.10, 0.11), roughness=0.45, metallic=0.6)
    bronze = make_material("Bell_Bronze", (0.24, 0.30, 0.23), roughness=0.38, metallic=0.75)
    trim = make_material("Bell_Trim", (0.70, 0.53, 0.28), roughness=0.30, metallic=0.85)
    rope = make_material("Rig_Rope", (0.72, 0.62, 0.45), roughness=0.85)
    accent = make_material("Handle_Accent", (0.95, 0.68, 0.28), roughness=0.35)

    root = new_empty("BellRig", (0, 0, 0))

    # Crossbeam the bell hangs from, held up by two iron rods that disappear into the rafters.
    box("Beam", (0.66, 0.08, 0.08), (0, 0, 0.05), wood, root, bevel=0.010)
    for side in (-1, 1):
        cylinder("Hanger_%s" % ("L" if side < 0 else "R"), 0.011, 1.30,
                 (side * 0.29, 0, 0.09 + 0.65), iron, root, verts=10)
        box("HangerCap_%s" % ("L" if side < 0 else "R"), (0.05, 0.09, 0.012),
            (side * 0.29, 0, 0.096), iron, root, bevel=0.003)
    box("BellBracket", (0.07, 0.06, 0.018), (0, 0, 0.004), iron, root, bevel=0.004)

    # Bell: smooth bronze shell (outer flare + inner wall) with a warm trim at the lip.
    pivot = new_empty("BellPivot", (0, 0, 0), root)
    outer = [(0.0, -0.022), (0.048, -0.024), (0.076, -0.036), (0.091, -0.060), (0.097, -0.100),
             (0.101, -0.150), (0.108, -0.200), (0.122, -0.245), (0.142, -0.280), (0.158, -0.300),
             (0.163, -0.312), (0.160, -0.318), (0.150, -0.318)]
    inner = [(0.140, -0.304), (0.124, -0.278), (0.105, -0.238), (0.093, -0.180), (0.087, -0.120),
             (0.081, -0.072), (0.064, -0.047), (0.0, -0.040)]
    bell = lathe("Bell", outer + inner, BELL_STEPS, [bronze, trim], (0, 0, 0), pivot,
                 lambda r, z, out: 1 if (z < -0.286 and r > 0.135) else 0)
    torus("Bell_Crown", 0.022, 0.007, (0, 0, -0.012), trim, pivot, seg=16, minor_seg=6,
          rot=(math.radians(90), 0, 0))
    torus("Bell_BandTop", 0.0985, 0.0042, (0, 0, -0.105), trim, pivot, seg=BELL_STEPS, minor_seg=6)
    torus("Bell_BandLow", 0.1285, 0.0042, (0, 0, -0.255), trim, pivot, seg=BELL_STEPS, minor_seg=6)
    clapper = new_empty("ClapperPivot", (0, 0, -0.045), pivot)
    cylinder("Clapper_Rod", 0.006, 0.20, (0, 0, -0.100), iron, clapper, verts=8)
    sphere("Clapper_Ball", 0.027, (0, 0, -0.215), iron, clapper)

    # Pulley: a wooden arm reaches forward over the player; the grooved wheel hangs in a fork.
    box("PulleyArm", (0.05, 0.22, 0.045), (0, -0.115, 0.05), wood_dark, root, bevel=0.006)
    for side in (-1, 1):
        box("PulleyFork_%s" % ("B" if side > 0 else "F"), (0.034, 0.006, 0.075),
            (0, -0.215 + side * 0.018, -0.005), iron, root, bevel=0.002)
    pulley = new_empty("Pulley", (0, -0.215, -0.030), root)
    pulley.rotation_euler = (math.radians(90), 0, 0)  # wheel axis along Blender Y (toward player)
    wheel = [(0.010, -0.012), (0.058, -0.012), (0.058, -0.006), (0.050, 0.0), (0.058, 0.006),
             (0.058, 0.012), (0.010, 0.012)]
    lathe("Pulley_Wheel", wheel, 28, [wood], (0, 0, 0), pulley)
    cylinder("Pulley_Hub", 0.014, 0.034, (0, 0, 0), iron, pulley, verts=12)
    for i in range(4):
        a = math.tau * i / 4.0 + math.radians(45)
        for face in (-1, 1):
            cylinder("Pulley_Bolt_%d%s" % (i, "F" if face < 0 else "B"), 0.006, 0.006,
                     (math.cos(a) * 0.034, math.sin(a) * 0.034, face * 0.0125), iron, pulley, verts=8)
    # Ropes leave the groove at the wheel's left/right edge (radius 0.050).
    new_empty("RopeAnchor_L", (-0.050, -0.215, -0.030), root)
    new_empty("RopeAnchor_R", (0.050, -0.215, -0.030), root)

    # Rope grip template: rounded wooden sleeve with tinted end bands and a rope knot.
    handle = new_empty("RopeHandle", (0.45, 0, -0.45), root)
    sleeve = [(0.0, -0.068), (0.012, -0.067), (0.019, -0.062), (0.022, -0.052), (0.0210, -0.020),
              (0.0205, 0.020), (0.022, 0.052), (0.019, 0.062), (0.012, 0.067), (0.0, 0.068)]
    lathe("Handle_Grip", sleeve, HANDLE_STEPS, [wood, accent], (0, 0, 0), handle,
          lambda r, z, out: 1 if abs(z) > 0.046 else 0)
    cylinder("Handle_RopeStub", 0.0085, 0.024, (0, 0, 0.078), rope, handle, verts=10)
    torus("Handle_Knot", 0.011, 0.0075, (0, 0, -0.078), rope, handle, seg=12, minor_seg=6)
    new_empty("HandleTop", (0, 0, 0.088), handle)

    for o in root.children_recursive:
        shade_smooth(o, 50.0 if o.name.startswith(("Bell", "Handle_Grip", "Clapper_Ball")) else 32.0)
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
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    bpy.context.collection.objects.link(cam)
    # Player-ish view: below and in front of the bell, looking up at it.
    target = Vector((0.1, -0.05, -0.20))
    cam.location = Vector((0.55, -1.25, -0.75))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 40
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def main():
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    root = build_rig()
    bpy.context.view_layer.update()
    objs = list(root.children_recursive)
    export_glb(root, os.path.join(OUT_DIR, "BellRig.glb"))
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        render_preview(root, os.path.join(PREVIEW_DIR, "BellRig.png"))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "BellRig.blend"))
    print("BELL_RIG BellRig.glb: %d tris, nodes=%s" % (tri_count(objs), ",".join(o.name for o in objs if o.type == "EMPTY")))


main()
