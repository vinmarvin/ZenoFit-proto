class_name OrbitFlowMechanic
extends MechanicBase

## Orbit Flow (Smooth Shoulder Circles on Tilted 25 deg Zen Table Plane).
## Mirrored left/right sweeps with on-ring guide sparks, signed-angle anti-cheat, and cadence
## band evaluation. A steel handpan (`HandpanProp`) lies under each ring: stroking over one of its
## 8 tone fields flashes it and plays that field's note (`handpan_0..7`, D Kurd), and the fields
## along the current circle light up as progress. The 12 progress beads are only the fallback
## when Handpan.glb is missing.

const RING_LEFT_COL := Color(0.32, 0.85, 0.72)
const RING_RIGHT_COL := Color(0.95, 0.68, 0.28)
const SPARK_COL := Color(0.96, 0.99, 0.90)
const PROGRESS_LIT_COL := Color(0.98, 0.86, 0.40)

const PLANE_TILT_DEG: float = 25.0
const DIRECTION_SWITCH_SECONDS: float = 12.0
const PROGRESS_SEGMENTS: int = 12
const PLANE_DIST_TOL_M: float = 0.22
## A stroke over a tone field needs the palm close to the pan and near the traced circle.
const STROKE_PLANE_TOL_M: float = 0.12
const STROKE_RADIUS_MIN_RATIO: float = 0.6
const STROKE_RADIUS_MAX_RATIO: float = 1.45
const STROKE_WINDOW_RAD: float = 0.30
const HANDPAN_SFX_PREFIX: String = "handpan_"
## Half the minimum gap between the two handpan rims at the midline.
const PAN_GAP_HALF_M: float = 0.006

## Handpans under the rings ([left, right]; null when unused or Handpan.glb is missing).
var handpans: Array[HandpanProp] = [null, null]
var _prev_field: Array[int] = [-1, -1]
var notes_played: int = 0
var last_note: int = -1

var _left_ring: Node3D = null
var _right_ring: Node3D = null
var _left_sparks: Array[MeshInstance3D] = []
var _right_sparks: Array[MeshInstance3D] = []
var _left_progress_beads: Array[MeshInstance3D] = []
var _right_progress_beads: Array[MeshInstance3D] = []
var _left_progress_mats: Array[StandardMaterial3D] = []
var _right_progress_mats: Array[StandardMaterial3D] = []

var _center_l_spec: Vector3 = Vector3(-0.26, -0.08, 0.46)
var _center_r_spec: Vector3 = Vector3(0.26, -0.08, 0.46)
var _u_axis_spec: Vector3 = Vector3.RIGHT
var _v_axis_spec: Vector3 = Vector3(0.0, sin(deg_to_rad(PLANE_TILT_DEG)), cos(deg_to_rad(PLANE_TILT_DEG)))
var _n_axis_spec: Vector3 = Vector3(0.0, cos(deg_to_rad(PLANE_TILT_DEG)), -sin(deg_to_rad(PLANE_TILT_DEG)))

var _outward_sweep: bool = true
var _dir_timer_s: float = 0.0
var _guide_phase: float = 0.0
var _has_prev_l: bool = false
var _has_prev_r: bool = false
var _prev_ang_l: float = 0.0
var _prev_ang_r: float = 0.0
var _signed_progress_rad: float = 0.0
var _loop_elapsed_s: float = 0.0

func _compute_plane_and_centers() -> void:
	var tilt_rad := deg_to_rad(PLANE_TILT_DEG)
	_u_axis_spec = Vector3.RIGHT
	_v_axis_spec = Vector3(0.0, sin(tilt_rad), cos(tilt_rad))
	_n_axis_spec = Vector3(0.0, cos(tilt_rad), -sin(tilt_rad))

	var r := preset.orbit_radius_m
	# Rings far enough apart that the two handpans (shell wider than the ring) never touch.
	var center_x := maxf(maxf(profile.shoulder_width_m * 0.5 + 0.04, r + 0.07), HandpanProp.shell_radius_for_path(r) + PAN_GAP_HALF_M)
	# Table plane at ~75% of the calibrated forward reach; raised if its near (lowest) edge
	# would dip into the desk zone.
	var rf := minf(profile.left_reach_forward_m, profile.right_reach_forward_m)
	var center_z := clampf(rf * 0.75 + get_target_distance_offset_m(), 0.30, 0.70)
	var center_y := -0.08
	var low_pt := Vector3(0.0, center_y, center_z) - _v_axis_spec * r
	center_y += maxf(0.0, profile.get_min_target_y_at(low_pt.z) - low_pt.y)
	_center_l_spec = Vector3(-center_x, center_y, center_z)
	_center_r_spec = Vector3(center_x, center_y, center_z)

func sample_ring_point_spec(center_spec: Vector3, radius_m: float, angle_rad: float) -> Vector3:
	return center_spec + _u_axis_spec * (radius_m * cos(angle_rad)) + _v_axis_spec * (radius_m * sin(angle_rad))

func _create_tilted_ring(center_spec: Vector3, radius_m: float, col: Color) -> Node3D:
	var root := Node3D.new()
	var torus := MechanicBase.make_thin_torus(radius_m, 0.005, 40, 10)
	_attach_mesh(torus, _make_clean_material(col, 0.45, 0.78), root)
	if arena_root != null:
		arena_root.add_child(root)
	_set_node_world_pos(root, center_spec)
	root.basis = Basis(Vector3.UP, body_frame.get_godot_yaw_rad()) * Basis(Vector3.RIGHT, deg_to_rad(PLANE_TILT_DEG))
	return root

func _create_ring_sparks(col: Color, out_sparks: Array[MeshInstance3D]) -> void:
	for i in range(3):
		var sphere := SphereMesh.new()
		var rad := 0.026 if i == 0 else (0.018 if i == 1 else 0.012)
		sphere.radius = rad
		sphere.height = rad * 2.0
		sphere.radial_segments = 12
		sphere.rings = 8
		var alpha := 0.96 if i == 0 else (0.62 if i == 1 else 0.35)
		var c := SPARK_COL if i == 0 else col.lightened(0.25)
		var mi := _attach_mesh(sphere, _make_clean_material(c, 0.80 if i == 0 else 0.50, alpha), arena_root)
		out_sparks.append(mi)

func _create_progress_beads(col: Color, out_beads: Array[MeshInstance3D], out_mats: Array[StandardMaterial3D]) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.010
	sphere.height = 0.020
	sphere.radial_segments = 10
	sphere.rings = 6
	for _i in range(PROGRESS_SEGMENTS):
		var mat := _make_clean_material(col, 0.30, 0.32)
		var mi := _attach_mesh(sphere, mat, arena_root)
		out_beads.append(mi)
		out_mats.append(mat)

func get_practice_hand_position(hand: int, phase: float) -> Vector3:
	var is_left := hand == ZenoEnums.Hand.LEFT
	var angle := TAU * phase * (_dir_sign_left() if is_left else _dir_sign_right())
	return sample_ring_point_spec(_center_l_spec if is_left else _center_r_spec, preset.orbit_radius_m, angle + (0.0 if is_left else PI))

func on_tracking_interrupted() -> void:
	_has_prev_l = false
	_has_prev_r = false

func _on_start() -> void:
	_outward_sweep = true
	_dir_timer_s = 0.0
	_guide_phase = 0.0
	_has_prev_l = false
	_has_prev_r = false
	_signed_progress_rad = 0.0
	_loop_elapsed_s = 0.0
	_compute_plane_and_centers()

	var r := preset.orbit_radius_m
	_prev_field = [-1, -1]
	if hand_mode != ZenoEnums.HandMode.RIGHT_ONLY:
		_left_ring = _create_tilted_ring(_center_l_spec, r, RING_LEFT_COL)
		if not _spawn_handpan(true):
			_create_progress_beads(RING_LEFT_COL, _left_progress_beads, _left_progress_mats)
		_create_ring_sparks(RING_LEFT_COL, _left_sparks)
	if hand_mode != ZenoEnums.HandMode.LEFT_ONLY:
		_right_ring = _create_tilted_ring(_center_r_spec, r, RING_RIGHT_COL)
		if not _spawn_handpan(false):
			_create_progress_beads(RING_RIGHT_COL, _right_progress_beads, _right_progress_mats)
		_create_ring_sparks(RING_RIGHT_COL, _right_sparks)
	_layout_progress_beads(0.0)
	_update_sparks()
	status_hint = ZenoI18n.pick(
		"Trace mirrored outward circles along the tilted Zen rings",
		"Putar keluar simetris mengikuti cincin Zen miring"
	)
	if practice_mode:
		status_hint = ZenoI18n.pick(
			"Look down and follow the moving guide around the ring.",
			"Lihat ke bawah dan ikuti panduan yang bergerak mengelilingi cincin."
		)

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_compute_plane_and_centers()
	if _left_ring != null:
		_set_node_world_pos(_left_ring, _center_l_spec)
	if _right_ring != null:
		_set_node_world_pos(_right_ring, _center_r_spec)
	_place_handpans()
	_layout_progress_beads(clampf(_signed_progress_rad / TAU, 0.0, 1.0))
	_update_sparks()

func _spawn_handpan(is_left: bool) -> bool:
	if arena_root == null:
		return false
	var pan := HandpanProp.new()
	if not pan.setup(RING_LEFT_COL if is_left else RING_RIGHT_COL, not is_left):
		pan.free()
		return false
	arena_root.add_child(pan)
	handpans[0 if is_left else 1] = pan
	_place_handpans()
	return true

func _spec_dir_world(p_spec: Vector3, d_spec: Vector3) -> Vector3:
	if body_frame == null:
		return SpecSpace.to_godot(d_spec)
	return (body_frame.to_godot_world(p_spec + d_spec) - body_frame.to_godot_world(p_spec)).normalized()

func _place_handpans() -> void:
	var r := preset.orbit_radius_m
	for i in range(2):
		var pan := handpans[i]
		if pan == null:
			continue
		var c := _center_l_spec if i == 0 else _center_r_spec
		var cw := body_frame.to_godot_world(c) if body_frame != null else c
		pan.place(cw, _spec_dir_world(c, _u_axis_spec), _spec_dir_world(c, _v_axis_spec), _spec_dir_world(c, _n_axis_spec), r)

## Tone-field stroke detection for one hand: entering a new field flashes it and plays its note.
## Returns the note struck this frame, or -1.
func _stroke_handpan(hand_spec: Vector3, is_left: bool) -> int:
	var idx := 0 if is_left else 1
	var pan := handpans[idx]
	if pan == null:
		return -1
	var c := _center_l_spec if is_left else _center_r_spec
	var rel := hand_spec - c
	var p2 := Vector2(rel.dot(_u_axis_spec), rel.dot(_v_axis_spec))
	var r := preset.orbit_radius_m
	var field := -1
	if absf(rel.dot(_n_axis_spec)) <= STROKE_PLANE_TOL_M and p2.length() >= r * STROKE_RADIUS_MIN_RATIO and p2.length() <= r * STROKE_RADIUS_MAX_RATIO:
		field = pan.field_at_angle(atan2(p2.y, p2.x), STROKE_WINDOW_RAD)
	var prev := _prev_field[idx]
	_prev_field[idx] = field
	if field < 0 or field == prev:
		return -1
	pan.strike(field)
	return pan.note_of_field(field)

func _update_handpans(dt: float, left_spec: Vector3, right_spec: Vector3) -> void:
	var note_l := _stroke_handpan(left_spec, true) if hand_mode != ZenoEnums.HandMode.RIGHT_ONLY else -1
	var note_r := _stroke_handpan(right_spec, false) if hand_mode != ZenoEnums.HandMode.LEFT_ONLY else -1
	# Mirrored circles strike the same note with both hands together: play it once.
	for note in ([note_l] if note_l == note_r else [note_l, note_r]):
		if note >= 0:
			_play_sfx(HANDPAN_SFX_PREFIX + str(note))
			last_note = note
			notes_played += 1
	for pan in handpans:
		if pan != null:
			pan.update_prop(dt)

func _dir_sign_left() -> float:
	return 1.0 if _outward_sweep else -1.0

func _dir_sign_right() -> float:
	return -1.0 if _outward_sweep else 1.0

func _layout_progress_beads(progress_ratio: float) -> void:
	var r := preset.orbit_radius_m
	var lit_count := int(floor(clampf(progress_ratio, 0.0, 1.0) * float(PROGRESS_SEGMENTS) + 0.001))
	var fields_lit := int(floor(clampf(progress_ratio, 0.0, 1.0) * float(HandpanProp.TONE_FIELDS) + 0.001))
	if handpans[0] != null:
		handpans[0].set_progress(0.0, _dir_sign_left(), fields_lit)
	if handpans[1] != null:
		handpans[1].set_progress(PI, _dir_sign_right(), fields_lit)
	_layout_hand_progress_beads(_center_l_spec, r, 0.0, _dir_sign_left(), lit_count, RING_LEFT_COL, _left_progress_beads, _left_progress_mats)
	_layout_hand_progress_beads(_center_r_spec, r, PI, _dir_sign_right(), lit_count, RING_RIGHT_COL, _right_progress_beads, _right_progress_mats)

func _layout_hand_progress_beads(
	center_spec: Vector3,
	radius_m: float,
	start_ang: float,
	dir_sign: float,
	lit_count: int,
	base_col: Color,
	beads: Array[MeshInstance3D],
	mats: Array[StandardMaterial3D]
) -> void:
	for i in range(beads.size()):
		var ang := start_ang + dir_sign * (float(i) / float(PROGRESS_SEGMENTS)) * TAU
		_set_node_world_pos(beads[i], sample_ring_point_spec(center_spec, radius_m, ang))
		var is_lit := i < lit_count
		beads[i].scale = Vector3.ONE * (1.35 if is_lit else 0.85)
		var col := PROGRESS_LIT_COL if is_lit else base_col
		mats[i].albedo_color = Color(col.r, col.g, col.b, 0.92 if is_lit else 0.28)
		mats[i].emission = col
		mats[i].emission_energy_multiplier = 0.85 if is_lit else 0.25

func _update_sparks() -> void:
	var r := preset.orbit_radius_m
	var dir_l := _dir_sign_left()
	var dir_r := _dir_sign_right()
	var head_ang_l := 0.0 + dir_l * _guide_phase
	var head_ang_r := PI + dir_r * _guide_phase
	for i in range(_left_sparks.size()):
		_set_node_world_pos(_left_sparks[i], sample_ring_point_spec(_center_l_spec, r, head_ang_l - dir_l * 0.22 * float(i)))
	for i in range(_right_sparks.size()):
		_set_node_world_pos(_right_sparks[i], sample_ring_point_spec(_center_r_spec, r, head_ang_r - dir_r * 0.22 * float(i)))

func update_mechanic(
	dt: float,
	_head_local_spec: Vector3,
	_head_fwd_local_spec: Vector3,
	_head_speed_deg_s: float,
	_prev_left_local_spec: Vector3,
	curr_left_local_spec: Vector3,
	_left_speed_mps: float,
	_prev_right_local_spec: Vector3,
	curr_right_local_spec: Vector3,
	_right_speed_mps: float,
	_left_roll_deg: float,
	_right_roll_deg: float
) -> void:
	_dir_timer_s += dt
	_loop_elapsed_s += dt
	if not practice_mode and _dir_timer_s >= DIRECTION_SWITCH_SECONDS:
		_dir_timer_s = 0.0
		_outward_sweep = not _outward_sweep
		_signed_progress_rad = 0.0
		_has_prev_l = false
		_has_prev_r = false
		var dir_lbl := ZenoI18n.pick("outward", "ke luar") if _outward_sweep else ZenoI18n.pick("inward", "ke dalam")
		status_hint = ZenoI18n.pick("Switch direction — circle smoothly %s!", "Ganti arah — putar halus %s!") % dir_lbl

	_guide_phase = fmod(_guide_phase + dt * preset.orbit_cadence_hz * TAU, TAU)
	_update_sparks()
	_update_handpans(dt, curr_left_local_spec, curr_right_local_spec)

	var min_r := maxf(0.10, preset.orbit_radius_m * 0.55)
	var step_delta := 0.0
	var dir_l := _dir_sign_left()
	var dir_r := _dir_sign_right()

	if hand_mode == ZenoEnums.HandMode.LEFT_ONLY:
		step_delta = _step_hand_orbit(curr_left_local_spec, _center_l_spec, dir_l, min_r, true)
	elif hand_mode == ZenoEnums.HandMode.RIGHT_ONLY:
		step_delta = _step_hand_orbit(curr_right_local_spec, _center_r_spec, dir_r, min_r, false)
	else:
		var dl := _step_hand_orbit(curr_left_local_spec, _center_l_spec, dir_l, min_r, true)
		var dr := _step_hand_orbit(curr_right_local_spec, _center_r_spec, dir_r, min_r, false)
		step_delta = (dl + dr) * 0.5

	_signed_progress_rad = maxf(0.0, _signed_progress_rad + step_delta)
	_layout_progress_beads(clampf(_signed_progress_rad / TAU, 0.0, 1.0))

	if _signed_progress_rad >= TAU:
		_signed_progress_rad -= TAU
		_complete_circle()
	elif step_delta < -0.02:
		var dir_lbl := ZenoI18n.pick("outward", "ke luar") if _outward_sweep else ZenoI18n.pick("inward", "ke dalam")
		status_hint = ZenoI18n.pick("Follow the glowing sparks %s!", "Ikuti percikan cahaya %s!") % dir_lbl

func _step_hand_orbit(hand_spec: Vector3, center_spec: Vector3, dir_sign: float, min_r: float, is_left: bool) -> float:
	var rel := hand_spec - center_spec
	var plane_2d := Vector2(rel.dot(_u_axis_spec), rel.dot(_v_axis_spec))
	var plane_err := absf(rel.dot(_n_axis_spec))
	var ang := atan2(plane_2d.y, plane_2d.x)
	var has_prev := _has_prev_l if is_left else _has_prev_r
	var prev_ang := _prev_ang_l if is_left else _prev_ang_r
	if is_left:
		_prev_ang_l = ang
		_has_prev_l = true
	else:
		_prev_ang_r = ang
		_has_prev_r = true
	if not has_prev or plane_err > PLANE_DIST_TOL_M:
		return 0.0
	var eval := MechanicsMath.orbit_flow_evaluate_signed(prev_ang, ang, plane_2d, Vector2.ZERO, dir_sign, min_r)
	return float(eval["effective_delta_rad"])

func _complete_circle() -> void:
	var measured_hz := 1.0 / maxf(0.25, _loop_elapsed_s)
	var cad := MechanicsMath.orbit_flow_cadence(measured_hz, preset.orbit_cadence_hz, preset.orbit_radius_m, 0.30)
	var in_band := bool(cad["in_band"])
	var res := _record_direct_hit_and_notify(ZenoEnums.Hand.RIGHT, 130 if in_band else 100, in_band)
	_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT)
	_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
	spawn_hit_vfx(_center_l_spec if hand_mode == ZenoEnums.HandMode.LEFT_ONLY else _center_r_spec, SPARK_COL)
	var dir_lbl := ZenoI18n.pick("outward", "ke luar") if _outward_sweep else ZenoI18n.pick("inward", "ke dalam")
	status_hint = _format_hit_status(ZenoI18n.pick("Smooth %s circle!", "Putaran %s halus!") % dir_lbl, res)
	_loop_elapsed_s = 0.0

func simulate_auto_action() -> void:
	_loop_elapsed_s = 1.0 / maxf(0.1, preset.orbit_cadence_hz)
	_complete_circle()

func clear_arena() -> void:
	for i in range(2):
		if handpans[i] != null:
			_retire_node(handpans[i])
		handpans[i] = null
	_left_ring = null
	_right_ring = null
	_left_sparks.clear()
	_right_sparks.clear()
	_left_progress_beads.clear()
	_right_progress_beads.clear()
	_left_progress_mats.clear()
	_right_progress_mats.clear()
	super.clear_arena()
