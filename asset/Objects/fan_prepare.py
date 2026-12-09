"""ZenoFit Wrist Twist fan: the Sketchfab "Chinese Hand Fan" by Alex Sanches (CC BY 4.0,
https://sketchfab.com/3d-models/chinese-hand-fan-735311cf14d544b1adbd61d7d8d6232e, source file
asset/chinese_hand_fan.glb) prepared for the game. Textures are kept as authored.

Changes made by Team ZenoFit (CC BY 4.0 "indicate changes"):
  * pivot moved to the origin, fan turned to point up and scaled to a 0.235 m radius;
  * the single mesh is cut into FOLDS angular wedges (Fold_0..N-1, origins at the pivot) plus a
    static hub, so the game can fold the fan shut and spread it open as the wrist turns;
  * a small hand-colour rivet cap (Fan_Rivet, material Tessen_Accent) is added at the pivot.

Run headless (Blender 5.x):
  flatpak run --filesystem=<repo>/asset org.blender.Blender -b \
      --python <repo>/asset/Objects/fan_prepare.py -- <repo>/asset [preview_dir]

Outputs <repo>/asset/Objects/ChineseFan.glb (+ .blend); copy the GLB to godot/assets/ChineseFan.glb.
Contract used by godot/mechanics/tessen_prop.gd (Godot axes): the fan lies in local XY, faces
±Z, points +Y from the pivot at the origin; wedge i covers the angle range
[-S/2 + S*i/N, -S/2 + S*(i+1)/N] measured from +Y toward +X, S = native spread (printed).
"""
import bpy
import bmesh
import math
import os
import sys

import numpy as np
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ASSET_DIR = ARGS[0] if ARGS else os.path.join(os.path.dirname(__file__), "..")
PREVIEW_DIR = ARGS[1] if len(ARGS) > 1 else None
SRC = os.path.join(ASSET_DIR, "chinese_hand_fan.glb")
OUT_DIR = os.path.join(ASSET_DIR, "Objects")

FAN_RADIUS_M = 0.235
FOLDS = 11
HUB_RATIO = 0.07          # faces this close to the pivot stay put (rivet, rib roots)
RIVET_RADIUS_M = 0.0062


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.ops.import_scene.gltf(filepath=SRC)
    obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.context.scene.objects):
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)
    return obj


def normalise(obj):
    me = obj.data
    co = np.array([v.co[:] for v in me.vertices])
    # Pivot = centre of the leaf's outer arc: the point near the handle end (+X) from which the
    # outer edge is most nearly a constant distance (coarse-to-fine 2D search).
    zmax = np.abs(co[:, 2]).max()
    # The pivot end is the narrow one; the leaf points from it along sgn * X.
    lo_w = np.ptp(co[co[:, 0] < co[:, 0].min() + 0.3, 1])
    hi_w = np.ptp(co[co[:, 0] > co[:, 0].max() - 0.3, 1])
    sgn = 1.0 if lo_w < hi_w else -1.0
    tip = co[:, 0] < co[:, 0].min() + 0.25 if sgn > 0 else co[:, 0] > co[:, 0].max() - 0.25
    py = float(co[tip, 1].mean())

    def score(px):
        """Relative spread of the outer-edge distance over 10-degree bins within +-65 deg."""
        d = np.hypot(co[:, 0] - px, co[:, 1] - py)
        a = np.degrees(np.arctan2(co[:, 1] - py, sgn * (co[:, 0] - px)))
        edge = np.array([d[(a >= lo) & (a < lo + 10)].max() for lo in range(-65, 65, 10)
                         if ((a >= lo) & (a < lo + 10)).sum() > 10])
        return edge.std() / edge.mean()
    # Pivot on the symmetry line, between the rivet knob tip and 0.15 R into the fan.
    x0 = co[:, 0].min() if sgn > 0 else co[:, 0].max()
    reach = 0.15 * np.ptp(co[:, 0])
    best = min((score(x0 + sgn * t), x0 + sgn * t, py) for t in np.linspace(0.0, reach, 61))
    pivot = Vector((best[1], best[2], 0.0))
    print("PIVOT_FIT score %.4f sgn %+d" % (best[0], sgn))
    near = np.hypot(co[:, 0] - pivot.x, co[:, 1]) < 0.12
    zmax = np.abs(co[near, 2]).max() if near.any() else zmax
    me.transform(Matrix.Translation(-pivot))
    co = co - np.array(pivot[:])
    # Turn the leaf (sgn * X from the pivot) to point +Z (Godot +Y), spread along X, faces along Y
    # (Godot ∓Z).
    if sgn > 0:
        m = Matrix(((0.0, 1.0, 0.0), (0.0, 0.0, 1.0), (1.0, 0.0, 0.0))).to_4x4()
    else:
        m = Matrix(((0.0, 1.0, 0.0), (0.0, 0.0, -1.0), (-1.0, 0.0, 0.0))).to_4x4()
    # Painted side toward Blender -Y (Godot +Z, the side the player sees on a thumb-up hold).
    m = Matrix.Rotation(math.pi, 4, "Z") @ m
    me.transform(m)
    co = np.array([v.co[:] for v in me.vertices])
    dist = np.hypot(co[:, 0], co[:, 2])
    far = dist > 0.5 * dist.max()
    ang = np.arctan2(co[far, 0], co[far, 2])
    centre = (ang.min() + ang.max()) * 0.5
    # Centre the spread on +Z (rotation about Y adds the angle to atan2(x, z)).
    me.transform(Matrix.Rotation(-centre, 4, "Y"))
    co = np.array([v.co[:] for v in me.vertices])
    dist = np.hypot(co[:, 0], co[:, 2])
    far = dist > 0.5 * dist.max()
    ang = np.arctan2(co[far, 0], co[far, 2])
    spread = float(ang.max() - ang.min())
    s = FAN_RADIUS_M / float(dist.max())
    me.transform(Matrix.Scale(s, 4))
    me.update()
    print("PIVOT_OFFSET", tuple(round(x, 3) for x in pivot), "SPREAD_DEG %.2f" % math.degrees(spread),
          "centre %.2f" % math.degrees(centre), "thickness_m %.4f" % (zmax * s * 2))
    return spread, zmax * s


def split(obj, spread):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    label = []
    for f in bm.faces:
        c = f.calc_center_median()
        d = math.hypot(c.x, c.z)
        if d < HUB_RATIO * FAN_RADIUS_M:
            label.append(-1)
        else:
            a = math.atan2(c.x, c.z)
            label.append(min(FOLDS - 1, max(0, int((a + spread * 0.5) / spread * FOLDS))))
    bm.free()
    root = bpy.data.objects.new("ChineseFan", None)
    bpy.context.collection.objects.link(root)
    parts = {}
    for key in [-1] + list(range(FOLDS)):
        idx = {i for i, k in enumerate(label) if k == key}
        if not idx:
            continue
        new_me = me.copy()
        bm = bmesh.new()
        bm.from_mesh(new_me)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in idx], context="FACES")
        bm.to_mesh(new_me)
        bm.free()
        name = "Fan_Hub" if key < 0 else "Fold_%d" % key
        new_me.name = name
        o = bpy.data.objects.new(name, new_me)
        bpy.context.collection.objects.link(o)
        o.parent = root
        parts[key] = o
    bpy.data.objects.remove(obj, do_unlink=True)
    return root, parts


def add_rivet(root, half_thickness):
    mat = bpy.data.materials.new("Tessen_Accent")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.75, 0.62, 0.32, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.6
    bsdf.inputs["Roughness"].default_value = 0.35
    bm = bmesh.new()
    depth = half_thickness * 2.0 + 0.003
    bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=RIVET_RADIUS_M, radius2=RIVET_RADIUS_M,
                          depth=depth, matrix=Matrix.Rotation(math.radians(90), 4, "X"))
    for f in bm.faces:
        f.smooth = False
    me = bpy.data.meshes.new("Fan_Rivet")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new("Fan_Rivet", me)
    bpy.context.collection.objects.link(o)
    o.parent = root


def export(root):
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for o in root.children_recursive:
        o.select_set(True)
    path = os.path.join(OUT_DIR, "ChineseFan.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "ChineseFan.blend"))
    print("EXPORTED", path)


def render_preview(root, path, spread, fold_to_deg=None):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 800
    scene.render.resolution_y = 700
    scene.render.film_transparent = True
    if scene.world is None:
        world = bpy.data.worlds.new("W")
        world.use_nodes = True
        bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
        env = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
        env.image = bpy.data.images.load(os.path.join(bpy.utils.system_resource("DATAFILES"), "studiolights", "world", "interior.exr"))
        world.node_tree.links.new(env.outputs["Color"], bg.inputs["Color"])
        scene.world = world
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        cam.data.lens = 50
        cam.location = (0.05, -0.75, 0.16)
        cam.rotation_euler = (Vector((0, 0, 0.13)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(cam)
        scene.camera = cam
    for i in range(FOLDS):
        o = bpy.data.objects.get("Fold_%d" % i)
        if o is None:
            continue
        c = -spread * 0.5 + spread * (i + 0.5) / FOLDS
        tgt = c if fold_to_deg is None else c * math.radians(fold_to_deg) / spread
        o.rotation_euler = (0.0, tgt - c, 0.0)
        o.location = (0.0, 0.0 if fold_to_deg is None else (i - (FOLDS - 1) * 0.5) * 0.0006, 0.0)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    obj = load()
    spread, half_t = normalise(obj)
    root, parts = split(obj, spread)
    add_rivet(root, half_t)
    print("PARTS", sorted(o.name for o in root.children), "TRIS",
          sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in root.children))
    export(root)
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        render_preview(root, os.path.join(PREVIEW_DIR, "ChineseFan_open.png"), spread)
        render_preview(root, os.path.join(PREVIEW_DIR, "ChineseFan_half.png"), spread, 70.0)
