class_name TessenProp
extends Node3D

## Iron folding fan (`Tessen.glb`, procedural Blender model by `asset/Objects/tessen_build.py`)
## held in one hand during Wrist Twist. The 11 ribs come from the GLB (built closed, pivot at
## the origin, pointing local +Y); this script spreads them to `open_deg` and generates the
## pleated leaf between them, so turning the wrist visibly opens the fan. The rivet
## (`Tessen_Accent`) and a band along the leaf edge are tinted with the hand colour (Mint = LEFT,
## Amber = RIGHT). `ghost = true` draws only a translucent hand-coloured leaf (the target pose).
## Frame: the fan lies in local XY and faces local ±Z; `set_roll_deg()` turns it about Z exactly
## like the old dial needle (rotation.z = -roll). Shadows OFF.

const GLB_PATH: String = "res://assets/Tessen.glb"
const RIB_COUNT: int = 11
const LEAF_INNER_M: float = 0.085
const LEAF_OUTER_M: float = 0.235
const EDGE_BAND_M: float = 0.022
const PLEAT_DEPTH_M: float = 0.0035
const OPEN_MIN_DEG: float = 24.0
const OPEN_MAX_DEG: float = 150.0
const LEAF_COLOR := Color(0.12, 0.14, 0.19)

var model_loaded: bool = false
var is_ghost: bool = false
var accent_color: Color = Color.WHITE
var open_deg: float = OPEN_MIN_DEG
var roll_deg: float = 0.0
var tinted_surfaces: int = 0
var glow: float = 0.0

var _fan: Node3D = null
var _ribs: Array[Node3D] = []
var _leaf: MeshInstance3D = null
var _leaf_mat: StandardMaterial3D = null
var _band_mat: StandardMaterial3D = null
var _accent_mats: Array[BaseMaterial3D] = []
var _built_open: float = -1.0

func setup(p_accent: Color, ghost: bool = false) -> bool:
	accent_color = p_accent
	is_ghost = ghost
	name = "TessenGhost" if ghost else "Tessen"
	_fan = Node3D.new()
	_fan.name = "Fan"
	add_child(_fan)
	_make_leaf_materials()
	_leaf = MeshInstance3D.new()
	_leaf.name = "TessenLeaf"
	_leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fan.add_child(_leaf)
	if ghost:
		model_loaded = true
		set_open_deg(OPEN_MAX_DEG)
		return true
	var scene_root := DojoEnvironmentLoader.load_glb_scene(GLB_PATH) as Node3D
	if scene_root == null:
		model_loaded = false
		set_open_deg(OPEN_MIN_DEG)
		return false
	_fan.add_child(scene_root)
	_ribs.resize(RIB_COUNT)
	_prepare(scene_root)
	model_loaded = _ribs.all(func(r): return r != null)
	set_open_deg(OPEN_MIN_DEG)
	return model_loaded

## World placement: pivot at `pos_world`, facing the player (body yaw).
func place(pos_world: Vector3, yaw_rad: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw_rad), pos_world)
	if is_inside_tree():
		global_transform = xf
	else:
		transform = xf

## Held placement: pivot in the fist, ribs out of the thumb side (grip +Y), leaf facing along grip
## +Z (toward the player for a thumb-up hold), so the fan turns with the real forearm roll.
## `extra_roll_deg` turns the leaf about the pivot on top of the hand (a locked fan stays on its
## target while the wrist relaxes). Same convention as set_roll_deg(): rotation.z = -deg.
func place_in_grip(grip_world: Transform3D, extra_roll_deg: float = 0.0) -> void:
	if is_inside_tree():
		global_transform = grip_world
	else:
		transform = grip_world
	if _fan != null:
		_fan.rotation.z = deg_to_rad(-extra_roll_deg)

func set_roll_deg(p_roll_deg: float) -> void:
	roll_deg = p_roll_deg
	if _fan != null:
		_fan.rotation.z = deg_to_rad(-roll_deg)

func set_open_deg(p_open_deg: float) -> void:
	open_deg = clampf(p_open_deg, OPEN_MIN_DEG, OPEN_MAX_DEG)
	for i in range(_ribs.size()):
		if _ribs[i] != null:
			_ribs[i].rotation.z = -deg_to_rad(_rib_angle_deg(i))
	if absf(open_deg - _built_open) > 0.5:
		_leaf.mesh = _build_leaf_mesh(open_deg)
		_built_open = open_deg

## 0..1 accent glow (rivet, edge band) — full when the fan is locked open on the target.
func set_glow(p_glow: float) -> void:
	glow = clampf(p_glow, 0.0, 1.0)
	for m in _accent_mats:
		m.emission_energy_multiplier = 0.35 + 1.2 * glow
	if _band_mat != null and not is_ghost:
		_band_mat.emission_energy_multiplier = 0.25 + 1.3 * glow

func get_rib_angle_deg(i: int) -> float:
	if i < 0 or i >= _ribs.size() or _ribs[i] == null:
		return _rib_angle_deg(i)
	return -rad_to_deg(_ribs[i].rotation.z)

func _rib_angle_deg(i: int) -> float:
	return -open_deg * 0.5 + open_deg * float(i) / float(RIB_COUNT - 1)

func _make_leaf_materials() -> void:
	_leaf_mat = StandardMaterial3D.new()
	_leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_band_mat = StandardMaterial3D.new()
	_band_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if is_ghost:
		for m in [_leaf_mat, _band_mat]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_leaf_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.16)
		_band_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.42)
		tinted_surfaces += 1
		return
	_leaf_mat.albedo_color = LEAF_COLOR
	_leaf_mat.roughness = 0.85
	_band_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
	_band_mat.emission_enabled = true
	_band_mat.emission = accent_color
	_band_mat.emission_energy_multiplier = 0.25
	tinted_surfaces += 1

## Pleated leaf: one vertex column per half-rib step, alternating ±PLEAT_DEPTH_M in Z (deeper
## folds when closed). Surface 0 = leaf, surface 1 = hand-coloured edge band.
func _build_leaf_mesh(p_open_deg: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var cols := (RIB_COUNT - 1) * 2
	var depth := PLEAT_DEPTH_M * lerpf(2.2, 1.0, (p_open_deg - OPEN_MIN_DEG) / (OPEN_MAX_DEG - OPEN_MIN_DEG))
	var radii := [[LEAF_INNER_M, LEAF_OUTER_M - EDGE_BAND_M], [LEAF_OUTER_M - EDGE_BAND_M, LEAF_OUTER_M]]
	var mats := [_leaf_mat, _band_mat]
	for band in range(2):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r0: float = radii[band][0]
		var r1: float = radii[band][1]
		for c in range(cols):
			var a0 := deg_to_rad(-p_open_deg * 0.5 + p_open_deg * float(c) / float(cols))
			var a1 := deg_to_rad(-p_open_deg * 0.5 + p_open_deg * float(c + 1) / float(cols))
			var z0 := depth if c % 2 == 1 else -depth
			var z1 := depth if (c + 1) % 2 == 1 else -depth
			# Fan angle a measured from +Y toward +X (matches the rib spread).
			var p00 := Vector3(sin(a0) * r0, cos(a0) * r0, z0 * 0.4)
			var p01 := Vector3(sin(a0) * r1, cos(a0) * r1, z0)
			var p10 := Vector3(sin(a1) * r0, cos(a1) * r0, z1 * 0.4)
			var p11 := Vector3(sin(a1) * r1, cos(a1) * r1, z1)
			var n := (p01 - p00).cross(p10 - p00).normalized()
			st.set_normal(n)
			for v in [p00, p01, p11, p00, p11, p10]:
				st.add_vertex(v)
		st.commit(mesh)
		mesh.surface_set_material(band, mats[band])
	return mesh

func _prepare(node: Node) -> void:
	var nm := String(node.name)
	if nm.begins_with("Rib_") and node is Node3D:
		var idx := int(nm.trim_prefix("Rib_"))
		if idx >= 0 and idx < RIB_COUNT:
			_ribs[idx] = node as Node3D
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if mat == null or not String(mat.resource_name).ends_with("_Accent"):
					continue
				var m := mat.duplicate() as BaseMaterial3D
				m.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
				m.emission_enabled = true
				m.emission = accent_color
				m.emission_energy_multiplier = 0.35
				mi.set_surface_override_material(s, m)
				_accent_mats.append(m)
				tinted_surfaces += 1
	for c in node.get_children():
		_prepare(c)
