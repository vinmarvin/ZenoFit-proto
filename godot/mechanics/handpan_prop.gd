class_name HandpanProp
extends Node3D

## Nitrided-steel handpan (`Handpan.glb`: "handpan modell" by paluskaEszti, Sketchfab, CC BY 4.0,
## re-textured and split into tone fields by `asset/Objects/handpan_retexture.py`) lying under one
## Orbit Flow ring. Its 8 tone fields sit on the traced circle; stroking over a field glows it in
## the hand colour (Mint = LEFT, Amber = RIGHT) through the GLB's soft round field mask (emission
## texture, so no face edges show) and the mechanic plays that field's note, and fields along the
## current circle's progress stay softly lit. Shadows OFF.
##
## Node frame: local X = ring u axis, local Y = ring plane normal (dome side, toward the player),
## local -Z = ring v axis. The real fields are not on an exact 45 deg grid, so each field's plane
## angle is read from its `ToneField_k` node (within ~8 deg of k * 45 deg). The right pan is a
## mirror image (model X scale -1), so field k sits at PI - angle_k and both hands strike the same
## note together on mirrored circles.

const GLB_PATH: String = "res://assets/Handpan.glb"
const MODEL_RADIUS_M: float = 0.25
## Mean tone-field circle as a fraction of the shell radius (handpan_retexture.py prints it).
const TONE_RING_RATIO: float = 0.694
## Mean upper-shell height at the tone-field centres in the GLB (handpan_retexture.py).
const MODEL_FIELD_HEIGHT_M: float = 0.058
## Palm clearance: the field surface sits this far below the traced plane.
const PALM_CLEARANCE_M: float = 0.03
const TONE_FIELDS: int = 8
const FLASH_DECAY_PER_S: float = 3.2

var model_loaded: bool = false
var accent_color: Color = Color.WHITE
var mirrored: bool = false
var pan_scale: float = 1.0
var tinted_surfaces: int = 0
var strike_count: int = 0

var _model: Node3D = null
var _field_nodes: Array[Node3D] = []
var _field_mats: Array[BaseMaterial3D] = []
var _field_base_col: Color = Color(0.40, 0.30, 0.21)
## Model-frame plane angle (local X toward -Z) and radius of each field, read from the GLB.
var _field_angles: PackedFloat32Array = PackedFloat32Array()
var _field_radii: PackedFloat32Array = PackedFloat32Array()
## true when the field material glows through an emission mask (albedo is then left alone).
var _masked_glow: bool = false
var _flash: PackedFloat32Array = PackedFloat32Array()
var _lit: Array[bool] = []

func setup(p_accent: Color, p_mirrored: bool) -> bool:
	accent_color = p_accent
	mirrored = p_mirrored
	name = "Handpan"
	var scene_root := DojoEnvironmentLoader.load_glb_scene(GLB_PATH) as Node3D
	if scene_root == null:
		model_loaded = false
		return false
	_model = scene_root
	add_child(_model)
	_field_nodes.resize(TONE_FIELDS)
	_field_mats.resize(TONE_FIELDS)
	_flash.resize(TONE_FIELDS)
	_lit.resize(TONE_FIELDS)
	for i in range(TONE_FIELDS):
		_lit[i] = false
	_prepare(_model)
	model_loaded = _field_nodes.all(func(n): return n != null)
	_field_angles.resize(TONE_FIELDS)
	_field_radii.resize(TONE_FIELDS)
	for k in range(TONE_FIELDS):
		var p := _model_local(_field_nodes[k]) if _field_nodes[k] != null else Vector3.ZERO
		var grid := default_field_angle(k)
		_field_angles[k] = atan2(-p.z, p.x) if p.length() > 0.01 else grid
		_field_radii[k] = Vector2(p.x, p.z).length() if p.length() > 0.01 else MODEL_RADIUS_M * TONE_RING_RATIO
	_apply_field_visuals()
	return model_loaded

## Shell scale so the tone fields sit on a traced circle of `path_radius_m`.
static func scale_for_path(path_radius_m: float) -> float:
	return path_radius_m / (MODEL_RADIUS_M * TONE_RING_RATIO)

## Outer shell radius once scaled to `path_radius_m`.
static func shell_radius_for_path(path_radius_m: float) -> float:
	return MODEL_RADIUS_M * scale_for_path(path_radius_m)

## How far below the traced plane the rim plane (node origin) sits.
static func drop_for_path(path_radius_m: float) -> float:
	return MODEL_FIELD_HEIGHT_M * scale_for_path(path_radius_m) + PALM_CLEARANCE_M

## `center_world` = ring centre on the traced plane; axes are the ring's world u / v / n.
func place(center_world: Vector3, u_world: Vector3, v_world: Vector3, n_world: Vector3, path_radius_m: float) -> void:
	pan_scale = scale_for_path(path_radius_m)
	var origin := center_world - n_world.normalized() * drop_for_path(path_radius_m)
	transform = Transform3D(Basis(u_world.normalized(), n_world.normalized(), -v_world.normalized()), origin)
	if _model != null:
		var sx := -pan_scale if mirrored else pan_scale
		_model.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(sx, pan_scale, pan_scale)), Vector3.ZERO)

## Ideal grid angle of field `k` (k * 45 deg); the fallback when a field node is missing.
static func default_field_angle(k: int) -> float:
	return float(k) * TAU / float(TONE_FIELDS)

## Plane angle (radians, u toward v) of physical field `k` on this pan (mirrored: PI - angle).
func field_angle(k: int) -> float:
	var a := _field_angles[k] if k >= 0 and k < _field_angles.size() else default_field_angle(k)
	return wrapf(PI - a, -PI, PI) if mirrored else a

## Distance of field `k` from the ring centre once the pan is fitted to `path_radius_m`.
func field_ring_radius(k: int, path_radius_m: float) -> float:
	var rr := _field_radii[k] if k >= 0 and k < _field_radii.size() else MODEL_RADIUS_M * TONE_RING_RATIO
	return rr * scale_for_path(path_radius_m)

## Physical field nearest to plane angle `ang`, or -1 if the hand is between fields.
func field_at_angle(ang: float, window_rad: float = 0.30) -> int:
	var best := -1
	var best_diff := window_rad
	for k in range(TONE_FIELDS):
		var diff := absf(angle_difference(ang, field_angle(k)))
		if diff <= best_diff:
			best_diff = diff
			best = k
	return best

## Note index (0 = lowest) of physical field `k`. The right pan is a geometric mirror image, so
## the same field index sits at the mirrored angle and both pans use the same mapping.
func note_of_field(k: int) -> int:
	return k

## Physical field holding note `note`.
func field_of_note(note: int) -> int:
	return note

func strike(k: int) -> void:
	if k < 0 or k >= TONE_FIELDS:
		return
	_flash[k] = 1.0
	strike_count += 1
	_apply_field_visuals()

## Lights the first `count` fields along the circle from plane angle `start_ang` in `dir_sign`.
func set_progress(start_ang: float, dir_sign: float, count: int) -> void:
	for i in range(TONE_FIELDS):
		_lit[i] = false
	var step := TAU / float(TONE_FIELDS)
	for i in range(clampi(count, 0, TONE_FIELDS)):
		var k := field_at_angle(start_ang + dir_sign * float(i) * step, step * 0.5)
		if k >= 0:
			_lit[k] = true
	_apply_field_visuals()

func update_prop(dt: float) -> void:
	var changed := false
	for i in range(TONE_FIELDS):
		if _flash[i] > 0.0:
			_flash[i] = maxf(0.0, _flash[i] - dt * FLASH_DECAY_PER_S)
			changed = true
	if changed:
		_apply_field_visuals()

func get_field_flash(k: int) -> float:
	return _flash[k] if k >= 0 and k < TONE_FIELDS else 0.0

func is_field_lit(k: int) -> bool:
	return k >= 0 and k < TONE_FIELDS and _lit[k]

func lit_field_count() -> int:
	return _lit.count(true)

func get_field_world(k: int) -> Vector3:
	if k < 0 or k >= _field_nodes.size() or _field_nodes[k] == null:
		return global_position if is_inside_tree() else position
	var n := _field_nodes[k]
	if n.is_inside_tree():
		return n.global_position
	return transform * (_model.transform * n.position)

func _apply_field_visuals() -> void:
	for i in range(_field_mats.size()):
		var m := _field_mats[i]
		if m == null:
			continue
		var f := _flash[i]
		var lit_amt := 0.45 if _lit[i] else 0.0
		var amt := clampf(maxf(lit_amt, f), 0.0, 1.0)
		m.emission = accent_color
		if _masked_glow:
			# The soft mask shapes the glow; albedo keeps the steel texture.
			m.emission_energy_multiplier = 0.12 + 0.9 * lit_amt + 2.2 * f
		else:
			m.albedo_color = _field_base_col.lerp(accent_color, amt * 0.75)
			m.emission_energy_multiplier = 0.15 + 0.5 * lit_amt + 1.4 * f

func _prepare(node: Node) -> void:
	var field_idx := -1
	if node.name.begins_with("ToneField_"):
		field_idx = int(String(node.name).trim_prefix("ToneField_"))
		if field_idx >= 0 and field_idx < TONE_FIELDS and node is Node3D:
			_field_nodes[field_idx] = node as Node3D
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if mat == null or not String(mat.resource_name).ends_with("_Accent"):
					continue
				var m := mat.duplicate() as BaseMaterial3D
				_field_base_col = mat.albedo_color
				_masked_glow = mat.emission_texture != null
				m.emission_enabled = true
				mi.set_surface_override_material(s, m)
				var k := field_idx if field_idx >= 0 else _index_from_ancestors(mi)
				if k >= 0 and k < TONE_FIELDS:
					_field_mats[k] = m
					tinted_surfaces += 1
	for c in node.get_children():
		_prepare(c)

## Position of `n` in the model's own (unscaled) frame.
func _model_local(n: Node3D) -> Vector3:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != _model:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf.origin

func _index_from_ancestors(n: Node) -> int:
	var p := n
	while p != null:
		if String(p.name).begins_with("ToneField_"):
			return int(String(p.name).trim_prefix("ToneField_"))
		p = p.get_parent()
	return -1
