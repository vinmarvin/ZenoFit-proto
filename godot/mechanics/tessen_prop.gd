class_name TessenProp
extends Node3D

## Folding fan held in one hand during Wrist Twist (`ChineseFan.glb`: "Chinese Hand Fan" by Alex
## Sanches, Sketchfab, CC BY 4.0, prepared by `asset/Objects/fan_prepare.py`: pivot at the origin,
## cut into FOLD_COUNT wedges `Fold_0..10` + a static `Fan_Hub`, hand-colour rivet `Fan_Rivet`).
## The script folds the wedges about the pivot so turning the wrist visibly opens the fan from
## OPEN_MIN_DEG to its native spread OPEN_MAX_DEG. The rivet (`Tessen_Accent`) and a thin band along
## the leaf edge are tinted with the hand colour (Mint = LEFT, Amber = RIGHT). `ghost = true` draws
## the same fan fully open in translucent, unshaded hand colour (the target pose).
## Frame: the fan lies in local XY, points +Y and faces local ±Z (painted side +Z);
## `set_roll_deg()` turns it about Z exactly like the old dial needle (rotation.z = -roll).
## Shadows OFF.

const GLB_PATH: String = "res://assets/ChineseFan.glb"
const FOLD_COUNT: int = 11
## Native spread of the model (fan_prepare.py prints SPREAD_DEG); fully open = as authored.
const OPEN_MAX_DEG: float = 149.14
const OPEN_MIN_DEG: float = 24.0
const LEAF_OUTER_M: float = 0.235
const EDGE_BAND_INNER_M: float = 0.231
const EDGE_BAND_OUTER_M: float = 0.243
## Folded wedges are staggered along Z (0 when fully open) so overlapping paper never z-fights.
const FOLD_STAGGER_M: float = 0.0007
const GHOST_ALPHA: float = 0.22

var model_loaded: bool = false
var is_ghost: bool = false
var accent_color: Color = Color.WHITE
var open_deg: float = OPEN_MIN_DEG
var roll_deg: float = 0.0
var tinted_surfaces: int = 0
var glow: float = 0.0

var _fan: Node3D = null
var _folds: Array[Node3D] = []
var _band: MeshInstance3D = null
var _band_mat: StandardMaterial3D = null
var _ghost_mat: StandardMaterial3D = null
var _accent_mats: Array[BaseMaterial3D] = []
var _built_open: float = -1.0

func setup(p_accent: Color, ghost: bool = false) -> bool:
	accent_color = p_accent
	is_ghost = ghost
	name = "TessenGhost" if ghost else "Tessen"
	_fan = Node3D.new()
	_fan.name = "Fan"
	add_child(_fan)
	_make_materials()
	_band = MeshInstance3D.new()
	_band.name = "TessenEdgeBand"
	_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fan.add_child(_band)
	var scene_root := DojoEnvironmentLoader.load_glb_scene(GLB_PATH) as Node3D
	if scene_root == null:
		model_loaded = false
		set_open_deg(OPEN_MAX_DEG if ghost else OPEN_MIN_DEG)
		return false
	_fan.add_child(scene_root)
	_folds.resize(FOLD_COUNT)
	_prepare(scene_root)
	model_loaded = _folds.all(func(f): return f != null)
	set_open_deg(OPEN_MAX_DEG if ghost else OPEN_MIN_DEG)
	return model_loaded

## World placement: pivot at `pos_world`, facing the player (body yaw).
func place(pos_world: Vector3, yaw_rad: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw_rad), pos_world)
	if is_inside_tree():
		global_transform = xf
	else:
		transform = xf

## Held placement: pivot in the fist, fan out of the thumb side (grip +Y), painted side along grip
## +Z (toward the player for a thumb-up hold), so the fan turns with the real forearm roll.
## `extra_roll_deg` turns the fan about the pivot on top of the hand (a locked fan stays on its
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
	var closed := 1.0 - (open_deg - OPEN_MIN_DEG) / (OPEN_MAX_DEG - OPEN_MIN_DEG)
	for i in range(_folds.size()):
		var f := _folds[i]
		if f == null:
			continue
		var native := _fold_native_deg(i)
		# Fan angle is measured from +Y toward +X, i.e. against rotation.z.
		f.rotation.z = -deg_to_rad(get_fold_angle_deg(i) - native)
		f.position.z = (float(i) - float(FOLD_COUNT - 1) * 0.5) * FOLD_STAGGER_M * closed
	if absf(open_deg - _built_open) > 0.5:
		_band.mesh = _build_band_mesh(open_deg)
		_built_open = open_deg

## 0..1 accent glow (rivet, edge band) — full when the fan is locked open on the target.
func set_glow(p_glow: float) -> void:
	glow = clampf(p_glow, 0.0, 1.0)
	for m in _accent_mats:
		m.emission_energy_multiplier = 0.35 + 1.2 * glow
	if _band_mat != null and not is_ghost:
		_band_mat.emission_energy_multiplier = 0.25 + 1.3 * glow

## Centre angle (deg, from +Y toward +X) of wedge `i` at the current opening.
func get_fold_angle_deg(i: int) -> float:
	return _fold_native_deg(i) * open_deg / OPEN_MAX_DEG

## Centre angle of wedge `i` as authored (fully open).
static func _fold_native_deg(i: int) -> float:
	return -OPEN_MAX_DEG * 0.5 + OPEN_MAX_DEG * (float(i) + 0.5) / float(FOLD_COUNT)

func _make_materials() -> void:
	_band_mat = StandardMaterial3D.new()
	_band_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if is_ghost:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, GHOST_ALPHA)
		_band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_band_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_band_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.42)
		tinted_surfaces += 1
		return
	_band_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
	_band_mat.emission_enabled = true
	_band_mat.emission = accent_color
	_band_mat.emission_energy_multiplier = 0.25
	tinted_surfaces += 1

## Thin hand-coloured band just along the leaf edge, following the current opening.
func _build_band_mesh(p_open_deg: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := FOLD_COUNT * 4
	for c in range(cols):
		var a0 := deg_to_rad(-p_open_deg * 0.5 + p_open_deg * float(c) / float(cols))
		var a1 := deg_to_rad(-p_open_deg * 0.5 + p_open_deg * float(c + 1) / float(cols))
		var p00 := Vector3(sin(a0) * EDGE_BAND_INNER_M, cos(a0) * EDGE_BAND_INNER_M, 0.0)
		var p01 := Vector3(sin(a0) * EDGE_BAND_OUTER_M, cos(a0) * EDGE_BAND_OUTER_M, 0.0)
		var p10 := Vector3(sin(a1) * EDGE_BAND_INNER_M, cos(a1) * EDGE_BAND_INNER_M, 0.0)
		var p11 := Vector3(sin(a1) * EDGE_BAND_OUTER_M, cos(a1) * EDGE_BAND_OUTER_M, 0.0)
		st.set_normal(Vector3.BACK)
		for v in [p00, p01, p11, p00, p11, p10]:
			st.add_vertex(v)
	st.commit(mesh)
	mesh.surface_set_material(0, _band_mat)
	return mesh

func _prepare(node: Node) -> void:
	var nm := String(node.name)
	if nm.begins_with("Fold_") and node is Node3D:
		var idx := int(nm.trim_prefix("Fold_"))
		if idx >= 0 and idx < FOLD_COUNT:
			_folds[idx] = node as Node3D
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				if is_ghost:
					mi.set_surface_override_material(s, _ghost_mat)
					continue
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
