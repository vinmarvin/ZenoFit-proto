"""ZenoFit handpan: the Sketchfab "handpan modell" by paluskaEszti (CC BY 4.0,
https://sketchfab.com/3d-models/handpan-modell-04e2a36c789b4ade9497c2468bec1b3a, source file
asset/handpan_model_ori.glb) re-textured and split into tone fields for Orbit Flow.

Changes made by Team ZenoFit (CC BY 4.0 "indicate changes"):
  * centred on the rim plane and scaled to 0.50 m across (shell radius 0.25 m);
  * the 8 tone fields are found from the geometry and split into ToneField_0..7 (material
    Tone_Accent) so the game can light each one in the hand colour;
  * new smooth nitrided-steel PBR texture set generated here (blue steel with teal heat tint;
    base colour with soft darker tone fields, normal, roughness/metal, tone-field glow mask),
    planar UVs, replacing the plain untextured grey material.

Run headless (Blender 5.x):
  flatpak run --filesystem=<repo>/asset org.blender.Blender -b \
      --python <repo>/asset/Objects/handpan_retexture.py -- <repo>/asset [preview_dir]

Outputs <repo>/asset/Objects/HandpanSketchfab.glb (+ .blend). Copy the GLB to
godot/assets/Handpan.glb. Node / material contract used by godot/mechanics/handpan_prop.gd:
  Handpan          root, origin = centre of the rim plane, top shell (ding side) toward Blender +Z
                   (Godot local +Y); shell radius 0.25 m.
  Pan_Steel        smooth nitrided-steel shells (textured)
  ToneField_0..7   tone fields, field i nearest plane angle i * 45 deg from Blender +X toward +Y
                   (Godot +X toward -Z); node origin = field centre on the shell; material
                   Tone_Accent (same textures, tinted per hand in game).
Prints FIELD_RING_RATIO and FIELD_HEIGHT for handpan_prop.gd.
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
SRC = os.path.join(ASSET_DIR, "handpan_model_ori.glb")
OUT_DIR = os.path.join(ASSET_DIR, "Objects")

PAN_RADIUS_M = 0.25
FIELDS = 8
TEX = 1024
TILE_REPEAT = 1.0          # texture spans the pan diameter once (planar top-down)
FIELD_MASK_INNER = 0.62    # darker field colour / glow mask: full inside this x field radius,
FIELD_MASK_OUTER = 0.98    # fading to 0 here (the face cut is at 1.05, so no hard edge shows)
BOTTOM_UV_SCALE = 0.12     # bottom shell samples the plain centre of the texture


# ---------------------------------------------------------------- textures
def _periodic_noise(n, rng, octaves=((1, 0.5), (2, 0.3), (3, 0.2), (5, 0.12))):
    u = (np.arange(n) + 0.5) / n
    uu, vv = np.meshgrid(u, u)
    out = np.zeros((n, n))
    for f, a in octaves:
        for _ in range(3):
            fx, fy = rng.integers(-f, f + 1, size=2)
            if fx == 0 and fy == 0:
                fx = f
            out += a * np.sin(2 * math.pi * (fx * uu + fy * vv) + rng.random() * 6.283)
    out -= out.min()
    return out / max(out.max(), 1e-6)


def nitrided_maps(n=TEX, seed=11):
    """Seamless smooth nitrided-steel maps (dark blue steel, mottled teal heat tint, satin finish).
    Returns shell albedo, tone-field albedo (deeper, darker blue), normal, metal/rough.
    Arrays have row 0 = bottom (Blender pixel order)."""
    rng = np.random.default_rng(seed)
    low = _periodic_noise(n, rng)
    low2 = _periodic_noise(n, rng, ((2, 0.6), (3, 0.35), (5, 0.15)))
    fine = rng.random((n, n))
    for _ in range(3):  # soft grain, no visible pattern
        fine = (fine + np.roll(fine, 1, 0) + np.roll(fine, 1, 1) + np.roll(fine, (1, 1), (0, 1))) * 0.25
    navy = np.array([0.16, 0.24, 0.34])
    steel_blue = np.array([0.30, 0.42, 0.53])
    teal = np.array([0.22, 0.40, 0.42])
    t = np.clip(low * 1.2 - 0.1, 0.0, 1.0)[..., None]
    base = navy * (1 - t) + steel_blue * t
    tt = np.clip((low2 - 0.55) * 1.8, 0.0, 0.45)[..., None]
    base = base * (1 - tt) + teal * tt
    shade = (0.96 + 0.06 * (fine - 0.5))[..., None]
    albedo = np.clip(base * shade, 0.0, 1.0)
    field = np.clip(albedo * np.array([0.72, 0.80, 0.90]), 0.0, 1.0)
    # Nearly flat normal: faint low-frequency waviness so reflections are not mirror-perfect.
    h = low2 * 0.6 + fine * 0.15
    gx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    gy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nrm = np.dstack([-gx * 1.5, -gy * 1.5, np.ones_like(h)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    normal = nrm * 0.5 + 0.5
    rough = np.clip(0.30 + 0.10 * low + 0.04 * (fine - 0.5), 0.18, 0.5)
    metal = np.full((n, n), 0.75)
    mr = np.dstack([np.ones_like(rough), rough, metal])
    return albedo, field, normal, mr


def make_image(name, rgb, non_color):
    n = rgb.shape[0]
    img = bpy.data.images.new(name, n, n, alpha=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    px = np.dstack([rgb, np.ones((n, n))]).astype(np.float32)
    img.pixels.foreach_set(px.ravel())
    img.file_format = "PNG"
    img.pack()
    return img


def make_material(name, imgs, emission_img=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    t_col = nt.nodes.new("ShaderNodeTexImage")
    t_col.image = imgs[0]
    nt.links.new(t_col.outputs["Color"], bsdf.inputs["Base Color"])
    t_nrm = nt.nodes.new("ShaderNodeTexImage")
    t_nrm.image = imgs[1]
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.inputs["Strength"].default_value = 1.0
    nt.links.new(t_nrm.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    t_mr = nt.nodes.new("ShaderNodeTexImage")
    t_mr.image = imgs[2]
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(t_mr.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    if emission_img is not None:
        t_em = nt.nodes.new("ShaderNodeTexImage")
        t_em.image = emission_img
        nt.links.new(t_em.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.0
    return mat


def field_mask(by_k, n=TEX):
    """Soft round tone-field mask in planar-UV space (1 inside a field, 0 at the face cut)."""
    g = (np.arange(n) + 0.5) / n
    uu, vv = np.meshgrid(g, g)
    xs = (uu - 0.5) * 2 * PAN_RADIUS_M / TILE_REPEAT
    ys = (vv - 0.5) * 2 * PAN_RADIUS_M / TILE_REPEAT
    mask = np.zeros((n, n))
    for c, rad in by_k.values():
        d = np.hypot(xs - c.x, ys - c.y)
        t = np.clip((rad * FIELD_MASK_OUTER - d) / (rad * (FIELD_MASK_OUTER - FIELD_MASK_INNER)), 0.0, 1.0)
        mask = np.maximum(mask, t * t * (3 - 2 * t))
    return mask


# ---------------------------------------------------------------- geometry
def load_and_normalise():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.ops.import_scene.gltf(filepath=SRC)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    pan = bpy.context.view_layer.objects.active
    for o in list(bpy.context.scene.objects):
        if o != pan:
            bpy.data.objects.remove(o, do_unlink=True)
    me = pan.data
    co = np.array([v.co[:] for v in me.vertices])
    r = np.hypot(co[:, 0] - co[:, 0].mean(), co[:, 1] - co[:, 1].mean())
    cx, cy = (co[:, 0].min() + co[:, 0].max()) * 0.5, (co[:, 1].min() + co[:, 1].max()) * 0.5
    r = np.hypot(co[:, 0] - cx, co[:, 1] - cy)
    rim = r > r.max() * 0.995
    rim_z = float(np.median(co[rim, 2]))
    s = PAN_RADIUS_M / float(r.max())
    me.transform(Matrix.Scale(s, 4) @ Matrix.Translation((-cx, -cy, -rim_z)))
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(me)
    bm.free()
    me.update()
    pan.name = "Pan_Shell"
    return pan


def find_fields(pan):
    me = pan.data
    co = np.array([v.co[:] for v in me.vertices])
    nz = np.array([v.normal.z for v in me.vertices])
    r = np.hypot(co[:, 0], co[:, 1])
    top = (co[:, 2] > 0.004) & (nz > 0.15)
    bins = np.linspace(0, PAN_RADIUS_M, 61)
    idx = np.clip(np.digitize(r, bins) - 1, 0, 59)
    prof = np.zeros(60)
    for b in range(60):
        sel = top & (idx == b)
        prof[b] = np.percentile(co[sel, 2], 70) if sel.sum() > 5 else np.nan
    centres = (bins[:-1] + bins[1:]) * 0.5
    ok = ~np.isnan(prof)
    smooth = np.interp(r, centres[ok], prof[ok])
    resid = co[:, 2] - smooth
    ann = top & (r > 0.42 * PAN_RADIUS_M) & (r < 0.95 * PAN_RADIUS_M)
    cand = ann & (resid < np.percentile(resid[ann], 30))
    pts = co[cand, :2]
    w = -resid[cand] - (-resid[cand]).min() + 1e-5
    ang = np.arctan2(pts[:, 1], pts[:, 0])
    # k-means on angle (fields share one ring), seeded from the 8 strongest angle-histogram peaks.
    hist, edges = np.histogram(ang, bins=144, range=(-math.pi, math.pi), weights=w)
    hist = np.convolve(np.r_[hist[-3:], hist, hist[:3]], np.ones(7) / 7, mode="same")[3:-3]
    seeds = []
    order = np.argsort(hist)[::-1]
    for i in order:
        a = (edges[i] + edges[i + 1]) * 0.5
        if all(abs(math.remainder(a - s, math.tau)) > math.radians(25) for s in seeds):
            seeds.append(a)
        if len(seeds) == FIELDS:
            break
    cent = np.array(seeds)
    for _ in range(30):
        d = np.abs(np.remainder(ang[:, None] - cent[None, :] + math.pi, math.tau) - math.pi)
        lab = d.argmin(axis=1)
        for k in range(FIELDS):
            m = lab == k
            if m.any():
                cent[k] = math.atan2((np.sin(ang[m]) * w[m]).sum(), (np.cos(ang[m]) * w[m]).sum())
    fields = []
    for k in range(FIELDS):
        m = lab == k
        p = (pts[m] * w[m, None]).sum(axis=0) / w[m].sum()
        dist = np.hypot(*(pts[m] - p).T)
        fields.append((Vector((p[0], p[1], 0.0)), float(np.percentile(dist, 92))))
    return fields


def surface_point(pan, xy):
    """Top-shell point above xy (ray cast down)."""
    hit, loc, _n, _i = pan.ray_cast(Vector((xy.x, xy.y, 1.0)), Vector((0, 0, -1)))
    return loc if hit else Vector((xy.x, xy.y, 0.0))


def build():
    pan = load_and_normalise()
    fields = find_fields(pan)
    angs = [math.atan2(c.y, c.x) for c, _ in fields]
    step = math.tau / FIELDS
    # Rotate so the fields best match plane angles k * 45 deg.
    off = math.atan2(sum(math.sin(FIELDS * a) for a in angs), sum(math.cos(FIELDS * a) for a in angs)) / FIELDS
    rot = Matrix.Rotation(-off, 4, "Z")
    pan.data.transform(rot)
    pan.data.update()
    fields = [(rot @ c, rad) for c, rad in fields]
    order = sorted(range(FIELDS), key=lambda i: math.atan2(fields[i][0].y, fields[i][0].x) % math.tau)
    # field index by nearest k*45
    by_k = {}
    for i in order:
        a = math.atan2(fields[i][0].y, fields[i][0].x) % math.tau
        by_k[int(round(a / step)) % FIELDS] = fields[i]
    assert len(by_k) == FIELDS, "tone fields not separable: %s" % sorted(by_k)

    # Planar UVs over the whole pan.
    me = pan.data
    for uvl in list(me.uv_layers):
        me.uv_layers.remove(uvl)
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        bottom = poly.normal.z < 0.0 or poly.center.z < 0.002
        sc = TILE_REPEAT * (BOTTOM_UV_SCALE if bottom else 1.0)
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index].co
            uvl.data[li].uv = (v.x / (2 * PAN_RADIUS_M) * sc + 0.5, v.y / (2 * PAN_RADIUS_M) * sc + 0.5)

    albedo, field, normal, mr = nitrided_maps()
    mask = field_mask(by_k)
    albedo = albedo * (1 - mask[..., None]) + field * mask[..., None]
    col_img = make_image("Pan_Nitrided_Color", albedo, False)
    nrm_img = make_image("Pan_Nitrided_Normal", normal, True)
    mr_img = make_image("Pan_Nitrided_MR", mr, True)
    glow_img = make_image("Pan_Field_Glow", np.dstack([mask] * 3), False)
    steel = make_material("Pan_Steel", (col_img, nrm_img, mr_img))
    tone = make_material("Tone_Accent", (col_img, nrm_img, mr_img), glow_img)
    me.materials.clear()
    me.materials.append(steel)

    root = bpy.data.objects.new("Handpan", None)
    bpy.context.collection.objects.link(root)
    pan.parent = root
    pan.name = "Pan_Steel"

    ring, heights = [], []
    for k in range(FIELDS):
        c, rad = by_k[k]
        centre = surface_point(pan, c)
        ring.append(c.length)
        heights.append(centre.z)
        bm = bmesh.new()
        bm.from_mesh(pan.data)
        bm.faces.ensure_lookup_table()
        rad_t = rad * 1.05
        pick = [f for f in bm.faces if f.normal.z > 0.1 and f.calc_center_median().z > 0.003
                and (f.calc_center_median().to_2d() - c.to_2d()).length < rad_t]
        sel_idx = {f.index for f in pick}
        bm.free()
        # split the picked faces into their own object
        for p in pan.data.polygons:
            p.select = p.index in sel_idx
        bpy.ops.object.select_all(action="DESELECT")
        pan.select_set(True)
        bpy.context.view_layer.objects.active = pan
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.object.mode_set(mode="OBJECT")
        for p in pan.data.polygons:
            p.select = p.index in sel_idx
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        part = next(o for o in bpy.context.selected_objects if o != pan)
        part.data.materials.clear()
        part.data.materials.append(tone)
        part.data.transform(Matrix.Translation(-centre))
        part.location = centre
        part.name = "ToneField_%d" % k
        part.data.name = "ToneField_%d" % k
        part.parent = root
    for o in [pan] + [o for o in root.children]:
        for p in o.data.polygons:
            p.use_smooth = True
    print("FIELD_RING_RATIO %.4f  FIELD_HEIGHT %.4f  per-field r %s  angles %s" % (
        sum(ring) / FIELDS / PAN_RADIUS_M, sum(heights) / FIELDS,
        [round(x / PAN_RADIUS_M, 3) for x in ring],
        [round(math.degrees(math.atan2(by_k[k][0].y, by_k[k][0].x)), 1) for k in range(FIELDS)]))
    print("TRIS", sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in root.children))
    return root


def export(root):
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for o in root.children_recursive:
        o.select_set(True)
    path = os.path.join(OUT_DIR, "HandpanSketchfab.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_image_format="AUTO")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "HandpanSketchfab.blend"))
    print("EXPORTED", path)


def render_preview(root, path):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 700
    scene.render.film_transparent = True
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    env = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
    hdri = os.path.join(bpy.utils.system_resource("DATAFILES"), "studiolights", "world", "interior.exr")
    env.image = bpy.data.images.load(hdri)
    world.node_tree.links.new(env.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    scene.world = world
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = 50
    scene.collection.objects.link(cam)
    scene.camera = cam
    for tag, loc in (("", (0.0, -0.95, 0.62)), ("_top", (0.0, -0.35, 0.95))):
        cam.location = loc
        cam.rotation_euler = (Vector((0, 0, 0.02)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = path.replace(".png", tag + ".png")
        bpy.ops.render.render(write_still=True)



if __name__ == "__main__":
    root = build()
    export(root)
    if PREVIEW_DIR:
        os.makedirs(PREVIEW_DIR, exist_ok=True)
        # Preview as seen in game with no hand playing: glow off.
        tone_bsdf = next(n for n in bpy.data.materials["Tone_Accent"].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        tone_bsdf.inputs["Emission Strength"].default_value = 0.0
        render_preview(root, os.path.join(PREVIEW_DIR, "HandpanSketchfab.png"))
