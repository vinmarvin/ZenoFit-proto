class_name HorizonGazeMechanic
extends MechanicBase

## Horizon Gaze (Gentle Seated Neck Mobility — Level B).
## Uses 6DoF-parallax-free head gaze vector toward horizon lanterns, smoothed head speed
## (<= 60 deg/s, pitch <= 22 deg), a visible head-gaze reticle, and an on-lantern 3D progress ring.

const WARM_LANTERN_COL := Color(0.98, 0.84, 0.44)
const RETICLE_IDLE_COL := Color(0.78, 0.94, 0.88)
const RETICLE_LOCK_COL := Color(0.98, 0.86, 0.38)
const RETICLE_FAST_COL := Color(1.0, 0.42, 0.34)
const PROGRESS_TICKS: int = 12
const YAW_TOLERANCE_DEG: float = 9.5
const MAX_PITCH_DEG: float = 22.0
const MAX_HEAD_SPEED_DEG_S: float = 60.0
const REQUIRED_DWELL_S: float = 1.0
const NECK_K_BONUS: float = 0.12
const NECK_MIN_DEG: float = 28.0
const NECK_MAX_DEG: float = 62.0

var _target_node: Node3D = null
var _lantern_progress_root: Node3D = null
var _progress_ticks: Array[MeshInstance3D] = []
var _progress_mats: Array[StandardMaterial3D] = []

var _gaze_reticle: Node3D = null
var _reticle_mat: StandardMaterial3D = null
var _left_turn_cue: MeshInstance3D = null
var _right_turn_cue: MeshInstance3D = null

var _target_yaw_deg: float = 38.0
var _target_pos_spec: Vector3 = Vector3(0.0, 0.22, 2.2)
var _dwell_s: float = 0.0
var _smooth_all_the_way: bool = true
var _spawn_idx: int = 0

func requires_hands() -> bool:
	return false

func get_practice_gaze_target() -> Vector3:
	return _target_pos_spec

func _on_start() -> void:
	_spawn_idx = 0
	_ensure_reticle()
	_spawn_lantern()
	status_hint = ZenoI18n.pick("Aim the head ring slowly onto the lantern", "Arahkan cincin kepala perlahan ke lentera")

func _ensure_reticle() -> void:
	if _gaze_reticle != null:
		return
	_gaze_reticle = Node3D.new()
	_gaze_reticle.name = "HeadGazeReticle"
	if arena_root != null:
		arena_root.add_child(_gaze_reticle)

	_reticle_mat = _make_clean_material(RETICLE_IDLE_COL, 0.80, 0.88)
	var torus := MechanicBase.make_thin_torus(0.052, 0.0028, 28, 8)
	var ring_mi := _attach_mesh(torus, _reticle_mat, _gaze_reticle)
	ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)

	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.0065
	dot_mesh.height = 0.013
	dot_mesh.radial_segments = 10
	dot_mesh.rings = 6
	_attach_mesh(dot_mesh, _reticle_mat, _gaze_reticle)

	var arrow_mesh := BoxMesh.new()
	arrow_mesh.size = Vector3(0.024, 0.008, 0.004)
	_left_turn_cue = _attach_mesh(arrow_mesh, _reticle_mat, _gaze_reticle)
	_left_turn_cue.position = Vector3(-0.088, 0.0, 0.0)
	_left_turn_cue.visible = false

	_right_turn_cue = _attach_mesh(arrow_mesh, _reticle_mat, _gaze_reticle)
	_right_turn_cue.position = Vector3(0.088, 0.0, 0.0)
	_right_turn_cue.visible = false

func _create_lantern_progress_ring() -> void:
	_retire_lantern_progress_ring()
	_lantern_progress_root = Node3D.new()
	_lantern_progress_root.name = "LanternProgressRing"
	if arena_root != null:
		arena_root.add_child(_lantern_progress_root)
	_set_node_world_pos(_lantern_progress_root, _target_pos_spec)
	_lantern_progress_root.rotation.y = body_frame.get_godot_yaw_rad() + SpecSpace.yaw_deg_to_godot_rad(_target_yaw_deg)

	var tick_mesh := SphereMesh.new()
	tick_mesh.radius = 0.012
	tick_mesh.height = 0.024
	tick_mesh.radial_segments = 10
	tick_mesh.rings = 6
	var ring_r := 0.19
	for i in range(PROGRESS_TICKS):
		var ang := (PI * 0.5) - float(i) * (TAU / float(PROGRESS_TICKS))
		var mat := _make_clean_material(WARM_LANTERN_COL, 0.35, 0.30)
		var mi := _attach_mesh(tick_mesh, mat, _lantern_progress_root)
		mi.position = Vector3(cos(ang) * ring_r, sin(ang) * ring_r, 0.0)
		_progress_ticks.append(mi)
		_progress_mats.append(mat)

func _retire_lantern_progress_ring() -> void:
	if _lantern_progress_root != null:
		_retire_node(_lantern_progress_root)
		_lantern_progress_root = null
	_progress_ticks.clear()
	_progress_mats.clear()

func _update_lantern_progress_visual(dwell_ratio: float) -> void:
	var lit_count := int(floor(clampf(dwell_ratio, 0.0, 1.0) * float(PROGRESS_TICKS) + 0.001))
	for i in range(_progress_ticks.size()):
		var is_lit := i < lit_count
		_progress_ticks[i].scale = Vector3.ONE * (1.42 if is_lit else 0.80)
		var col := Color(1.0, 0.96, 0.72) if is_lit else WARM_LANTERN_COL
		_progress_mats[i].albedo_color = Color(col.r, col.g, col.b, 0.96 if is_lit else 0.28)
		_progress_mats[i].emission = col
		_progress_mats[i].emission_energy_multiplier = 0.95 if is_lit else 0.30
	if _target_node != null:
		_target_node.scale = Vector3.ONE * (1.25 * lerpf(1.0, 1.16, clampf(dwell_ratio, 0.0, 1.0)))

func _update_reticle(
	head_local_spec: Vector3,
	head_fwd_local_spec: Vector3,
	signed_yaw_err_deg: float,
	on_target: bool,
	too_fast: bool
) -> void:
	_ensure_reticle()
	if _gaze_reticle == null:
		return
	var fwd := head_fwd_local_spec.normalized() if head_fwd_local_spec.length_squared() > 1e-6 else Vector3.FORWARD
	var dist := clampf(head_local_spec.distance_to(_target_pos_spec) - 0.14, 1.0, 2.5)
	var ret_spec := head_local_spec + fwd * dist
	_set_node_world_pos(_gaze_reticle, ret_spec)

	var head_world := body_frame.to_godot_world(head_local_spec)
	var ret_world := body_frame.to_godot_world(ret_spec)
	var to_head := head_world - ret_world
	if to_head.length_squared() > 1e-5:
		var yaw := atan2(to_head.x, to_head.z)
		var pitch := atan2(-to_head.y, maxf(0.001, Vector2(to_head.x, to_head.z).length()))
		_gaze_reticle.rotation = Vector3(pitch, yaw, 0.0)

	var col := RETICLE_FAST_COL if too_fast else (RETICLE_LOCK_COL if on_target else RETICLE_IDLE_COL)
	if _reticle_mat != null:
		_reticle_mat.albedo_color = Color(col.r, col.g, col.b, 0.92 if on_target else 0.78)
		_reticle_mat.emission = col
		_reticle_mat.emission_energy_multiplier = 0.95 if on_target else 0.70

	if _left_turn_cue != null and _right_turn_cue != null:
		_left_turn_cue.visible = (not on_target) and (signed_yaw_err_deg < -14.0)
		_right_turn_cue.visible = (not on_target) and (signed_yaw_err_deg > 14.0)

func update_mechanic(
	dt: float,
	head_local_spec: Vector3,
	head_fwd_local_spec: Vector3,
	head_speed_deg_s: float,
	_prev_left_local_spec: Vector3,
	_curr_left_local_spec: Vector3,
	_left_speed_mps: float,
	_prev_right_local_spec: Vector3,
	_curr_right_local_spec: Vector3,
	_right_speed_mps: float,
	_left_roll_deg: float,
	_right_roll_deg: float
) -> void:
	if is_exercise_completed():
		status_hint = ZenoI18n.pick("Neck scan done! Look ahead and relax", "Tolehan selesai! Lihat ke depan dan rileks")
		return
	if _target_node == null:
		_spawn_lantern()
		return

	var angles := MechanicsMath.horizon_gaze_target_angles(head_local_spec, head_fwd_local_spec, _target_pos_spec)
	var err_deg := float(angles["yaw_err_deg"])
	var signed_err_deg := float(angles["signed_yaw_err_deg"])
	var head_pitch_deg := float(angles["head_pitch_deg"])

	var step := MechanicsMath.horizon_gaze_step(
		_dwell_s, err_deg, head_pitch_deg, head_speed_deg_s, dt,
		YAW_TOLERANCE_DEG, MAX_PITCH_DEG, MAX_HEAD_SPEED_DEG_S, REQUIRED_DWELL_S
	)
	_dwell_s = float(step["dwell_s"])
	var on_target := bool(step["on_target"])
	var too_fast := bool(step["show_slower_cue"])

	_update_reticle(head_local_spec, head_fwd_local_spec, signed_err_deg, on_target, too_fast)
	_update_lantern_progress_visual(_dwell_s / REQUIRED_DWELL_S)

	if too_fast:
		_smooth_all_the_way = false
		var slow_msg := ZenoI18n.pick("Turn your head a little slower", "Tolehkan kepala sedikit lebih pelan")
		status_hint = slow_msg
		_emit_safety_cue(slow_msg)
	elif on_target:
		status_hint = ZenoI18n.pick("Hold steady on lantern... %.0f%%", "Tahan stabil di lentera... %.0f%%") % clampf(_dwell_s * 100.0, 0.0, 100.0)
	else:
		var side_lbl := ZenoI18n.pick("left", "ke kiri") if signed_err_deg < 0.0 else ZenoI18n.pick("right", "ke kanan")
		status_hint = ZenoI18n.pick("Look slowly %s toward the lantern", "Lihat perlahan %s ke arah lentera") % side_lbl

	if bool(step["scan_complete"]):
		var bonus := 15 if _smooth_all_the_way else 0
		var res := _record_hit_and_notify(ZenoEnums.Hand.RIGHT, 0.6, 2.0, _smooth_all_the_way, bonus)
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
		spawn_hit_vfx(_target_pos_spec, WARM_LANTERN_COL)
		status_hint = _format_hit_status(ZenoI18n.pick("Smooth focus!", "Fokus halus!"), res)
		_count_rep()
		_retire_node(_target_node)
		_target_node = null
		_retire_lantern_progress_ring()

func _spawn_lantern() -> void:
	var go_left := (_spawn_idx % 2 == 0)
	_spawn_idx += 1
	var max_neck := profile.neck_deg_l if go_left else profile.neck_deg_r
	var sign_dir := -1.0 if go_left else 1.0
	# A little further than k * range so the neck gets a real (still gentle) stretch.
	_target_yaw_deg = sign_dir * clampf(minf(preset.reach_factor_k + NECK_K_BONUS, 1.0) * max_neck, NECK_MIN_DEG, NECK_MAX_DEG)
	_dwell_s = 0.0
	_smooth_all_the_way = true

	var d := 2.2
	var rad := deg_to_rad(_target_yaw_deg)
	_target_pos_spec = Vector3(d * sin(rad), 0.22, d * cos(rad))
	_target_node = create_lantern_prop(WARM_LANTERN_COL, 1.25)
	_set_node_world_pos(_target_node, _target_pos_spec)
	_create_lantern_progress_ring()
	_update_lantern_progress_visual(0.0)

func simulate_auto_action() -> void:
	if _target_node == null:
		_spawn_lantern()
	var res := _record_hit_and_notify(ZenoEnums.Hand.RIGHT, 0.6, 2.0, true, 15)
	status_hint = _format_hit_status(ZenoI18n.pick("Smooth focus!", "Fokus halus!"), res)
	_count_rep()
	if _target_node != null:
		_retire_node(_target_node)
		_target_node = null
	_retire_lantern_progress_ring()

func clear_arena() -> void:
	if _target_node != null:
		_retire_node(_target_node)
		_target_node = null
	_retire_lantern_progress_ring()
	if _gaze_reticle != null:
		_retire_node(_gaze_reticle)
		_gaze_reticle = null
	_reticle_mat = null
	_left_turn_cue = null
	_right_turn_cue = null
	super.clear_arena()
