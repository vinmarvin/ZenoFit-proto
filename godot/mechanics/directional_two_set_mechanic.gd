class_name DirectionalTwoSetMechanic
extends TwoSetTensionMechanic

## Shared directional two-set polyline mechanic with Target Hit / Box Hit + Mechanical Tension.
## Set 1 moves from start -> end along the calibrated tension path.
## Set 2 moves from end -> start along the calibrated tension path.
## Anti-spam rep rules (per hand, using the guide's progress_t along the path):
##  - ARM only near the start of the path (progress <= START_PROGRESS_MAX) inside the corridor.
##  - SCORE only after travelling to progress >= END_PROGRESS_MIN near the end target, i.e. the
##    full range of motion (a small jiggle in the middle can never arm AND score).
##  - Travel must take >= MIN_TRAVEL_S (controlled tempo) and stay in the corridor
##    (>= MIN_ZONE_RATIO of frames; leaving it > MAX_OFF_PATH_S disarms the rep).
##  - Consecutive reps are at least MIN_REP_CYCLE_S apart (the return must be real too).

const START_PROGRESS_MAX: float = 0.15
const END_PROGRESS_MIN: float = 0.88
const MIN_TRAVEL_S: float = 0.45
const MIN_ZONE_RATIO: float = 0.60
const MAX_OFF_PATH_S: float = 0.35
const MIN_REP_CYCLE_S: float = 0.90

const COL_LEFT_TARGET := Color(0.32, 0.85, 0.72)
const COL_RIGHT_TARGET := Color(0.95, 0.68, 0.28)
const COL_PRIME_RING := Color(0.95, 0.84, 0.42)

var _left_waypoints: Array[Vector3] = []
var _right_waypoints: Array[Vector3] = []

var _left_prime_node: Node3D = null
var _right_prime_node: Node3D = null
var _left_target_node: Node3D = null
var _right_target_node: Node3D = null

var _left_primed: bool = false
var _right_primed: bool = false
var _left_hit: bool = false
var _right_hit: bool = false
var _rep_elapsed_s: float = 0.0
var _use_box_targets: bool = false
var _since_last_rep_s: float = 99.0
# per-hand travel bookkeeping while armed
var _travel_s := {0: 0.0, 1: 0.0}
var _zone_frames := {0: 0, 1: 0}
var _total_frames := {0: 0, 1: 0}
var _off_path_s := {0: 0.0, 1: 0.0}
var _reject_hint: String = ""
var _reject_hint_s: float = 0.0

func _build_calibrated_waypoints() -> void:
	pass

func _on_start() -> void:
	_reset_two_set_state()
	_left_primed = false
	_right_primed = false
	_left_hit = false
	_right_hit = false
	_rep_elapsed_s = 0.0
	_build_calibrated_waypoints()
	_setup_tension_guides()
	_spawn_set_targets()
	status_hint = _get_initial_cue()

func _get_initial_cue() -> String:
	return ZenoI18n.pick(
		"Position hands at the start rings to begin Set 1",
		"Arahkan tangan ke cincin awal untuk memulai Set 1"
	)

func _on_set_changed(new_set: int) -> void:
	_left_primed = false
	_right_primed = false
	_left_hit = false
	_right_hit = false
	_rep_elapsed_s = 0.0
	_spawn_set_targets()
	status_hint = "Set %d: %s" % [new_set, _get_set_direction_label(new_set)]

func _setup_tension_guides() -> void:
	var tol := _get_tension_tolerance_m()
	if _uses_left_hand() and _left_waypoints.size() >= 2:
		_left_tension_guide = MechanicalTensionGuide.new()
		_left_tension_guide.setup_polyline(arena_root, body_frame, _left_waypoints, tol)
	if _uses_right_hand() and _right_waypoints.size() >= 2:
		_right_tension_guide = MechanicalTensionGuide.new()
		_right_tension_guide.setup_polyline(arena_root, body_frame, _right_waypoints, tol)

func _get_prime_pos(waypoints: Array[Vector3]) -> Vector3:
	if waypoints.is_empty():
		return Vector3.ZERO
	return waypoints[0] if current_set == 1 else waypoints[waypoints.size() - 1]

func _get_target_pos(waypoints: Array[Vector3]) -> Vector3:
	if waypoints.is_empty():
		return Vector3.ZERO
	return waypoints[waypoints.size() - 1] if current_set == 1 else waypoints[0]

func _retire_targets() -> void:
	for n in [_left_prime_node, _right_prime_node, _left_target_node, _right_target_node]:
		if n != null:
			_retire_node(n)
	_left_prime_node = null
	_right_prime_node = null
	_left_target_node = null
	_right_target_node = null

## Optional themed end-target prop (`ZenPropTarget` GLB path); "" keeps the generated orb/box.
func _get_target_prop_path() -> String:
	return ""

func _get_target_prop_scale() -> float:
	return 1.0

func _create_target_visual(col: Color) -> Node3D:
	var prop_path := _get_target_prop_path()
	if prop_path != "":
		var prop_root := _create_prop_target(prop_path, col)
		if prop_root != null:
			return prop_root
	if _use_box_targets:
		return create_target_box(Vector3(0.11, 0.11, 0.11), col, 0.88)
	return create_glow_orb(0.062, col, 0.90)

## Themed prop + the same soft hit-area halo and thin ring the orb/box targets use.
func _create_prop_target(prop_path: String, col: Color) -> Node3D:
	var prop := ZenPropTarget.new()
	if not prop.setup(prop_path, col, _get_target_prop_scale()):
		prop.free()
		return null
	var root := Node3D.new()
	root.name = "PropTarget"
	root.add_child(prop)
	var halo_r := 0.075
	var fade_sphere := SphereMesh.new()
	fade_sphere.radius = halo_r
	fade_sphere.height = halo_r * 2.0
	fade_sphere.radial_segments = 18
	fade_sphere.rings = 12
	_attach_mesh(fade_sphere, create_soft_fade_material(col.lightened(0.15), 0.22, 2.4), root)
	var ring := make_thin_torus(halo_r * 0.98, 0.003, 28, 8)
	var ring_mi := _attach_mesh(ring, _make_clean_material(col.lightened(0.20), 0.45, 0.60), root)
	ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	if arena_root != null:
		arena_root.add_child(root)
	return root

func _spawn_set_targets() -> void:
	_retire_targets()
	_left_primed = false
	_right_primed = false
	_left_hit = false
	_right_hit = false
	_rep_elapsed_s = 0.0
	_disarm(ZenoEnums.Hand.LEFT)
	_disarm(ZenoEnums.Hand.RIGHT)

	if _uses_left_hand() and _left_waypoints.size() >= 2:
		_left_prime_node = create_glow_ring(0.085, 0.012, COL_PRIME_RING, 0.72)
		_set_node_world_pos(_left_prime_node, _get_prime_pos(_left_waypoints))
		_left_target_node = _create_target_visual(COL_LEFT_TARGET)
		_set_node_world_pos(_left_target_node, _get_target_pos(_left_waypoints))
		_left_target_node.visible = false

	if _uses_right_hand() and _right_waypoints.size() >= 2:
		_right_prime_node = create_glow_ring(0.085, 0.012, COL_PRIME_RING, 0.72)
		_set_node_world_pos(_right_prime_node, _get_prime_pos(_right_waypoints))
		_right_target_node = _create_target_visual(COL_RIGHT_TARGET)
		_set_node_world_pos(_right_target_node, _get_target_pos(_right_waypoints))
		_right_target_node.visible = false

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
	if _completed:
		return
	if _step_transition(dt):
		return

	_rep_elapsed_s += dt
	var tol := _get_tension_tolerance_m()
	var reverse_flow := (current_set == 2)
	var hit_r := get_effective_hit_radius(preset.target_radius_m + 0.025)

	var left_in_zone := true
	var right_in_zone := true
	var eval_l: Dictionary = {}
	var eval_r: Dictionary = {}

	if _uses_left_hand() and _left_tension_guide != null:
		eval_l = _left_tension_guide.evaluate_hand(curr_left_local_spec, tol)
		left_in_zone = bool(eval_l["in_zone"])
		_left_tension_guide.update_visual_feedback(dt, left_in_zone, reverse_flow, true, true)

	if _uses_right_hand() and _right_tension_guide != null:
		eval_r = _right_tension_guide.evaluate_hand(curr_right_local_spec, tol)
		right_in_zone = bool(eval_r["in_zone"])
		_right_tension_guide.update_visual_feedback(dt, right_in_zone, reverse_flow, true, true)

	var both_in_zone := left_in_zone and right_in_zone
	var any_primed := _left_primed or _right_primed
	if any_primed:
		_record_tension_sample(both_in_zone)

	_since_last_rep_s += dt
	_reject_hint_s = maxf(0.0, _reject_hint_s - dt)
	if _uses_left_hand() and _left_tension_guide != null:
		_step_hand_rep(ZenoEnums.Hand.LEFT, curr_left_local_spec, eval_l, _left_waypoints, hit_r, dt)
	if _uses_right_hand() and _right_tension_guide != null:
		_step_hand_rep(ZenoEnums.Hand.RIGHT, curr_right_local_spec, eval_r, _right_waypoints, hit_r, dt)

	if _left_target_node != null and _left_target_node.visible:
		_left_target_node.rotate_y(dt * 1.4)
	if _right_target_node != null and _right_target_node.visible:
		_right_target_node.rotate_y(-dt * 1.4)

	if _reject_hint_s > 0.0:
		status_hint = _reject_hint
	elif not both_in_zone and any_primed:
		status_hint = ZenoI18n.pick(
			"Keep hands inside the glowing tension path!",
			"Jaga tangan di dalam jalur cahaya!"
		)
	elif (_left_primed or not _uses_left_hand()) and (_right_primed or not _uses_right_hand()):
		if not ((_left_hit or not _uses_left_hand()) and (_right_hit or not _uses_right_hand())):
			var active_guide := _right_tension_guide if _right_tension_guide != null else _left_tension_guide
			var tempo_cue := active_guide.get_tempo_phase_label() if active_guide != null else ""
			status_hint = "Set %d: %s • %s" % [current_set, _get_set_direction_label(current_set), tempo_cue]

	var all_done := (_left_hit or not _uses_left_hand()) and (_right_hit or not _uses_right_hand())
	if all_done:
		_since_last_rep_s = 0.0
		var used_hand := ZenoEnums.Hand.LEFT if hand_mode == ZenoEnums.HandMode.LEFT_ONLY else ZenoEnums.Hand.RIGHT
		_complete_rep(used_hand, _rep_elapsed_s, _get_set_direction_label(current_set))
		if not _completed and not _in_set_transition:
			_spawn_set_targets()
		elif _in_set_transition:
			_retire_targets()

func _is_primed(hand: int) -> bool:
	return _left_primed if hand == ZenoEnums.Hand.LEFT else _right_primed

func _set_primed(hand: int, v: bool) -> void:
	if hand == ZenoEnums.Hand.LEFT:
		_left_primed = v
		if _left_prime_node != null:
			_left_prime_node.visible = not v and not _left_hit
		if _left_target_node != null:
			_left_target_node.visible = v and not _left_hit
	else:
		_right_primed = v
		if _right_prime_node != null:
			_right_prime_node.visible = not v and not _right_hit
		if _right_target_node != null:
			_right_target_node.visible = v and not _right_hit

func _disarm(hand: int) -> void:
	var h := 0 if hand == ZenoEnums.Hand.LEFT else 1
	_travel_s[h] = 0.0
	_zone_frames[h] = 0
	_total_frames[h] = 0
	_off_path_s[h] = 0.0
	_set_primed(hand, false)

func _reject(hand: int, hint: String) -> void:
	_disarm(hand)
	_reject_hint = hint
	_reject_hint_s = 1.6

## Directional progress 0 (set start) -> 1 (set target) along the calibrated path.
func _directional_progress(eval: Dictionary) -> float:
	var p := float(eval.get("progress_t", 0.0))
	return p if current_set == 1 else 1.0 - p

func _step_hand_rep(hand: int, pos: Vector3, eval: Dictionary, waypoints: Array[Vector3], hit_r: float, dt: float) -> void:
	var h := 0 if hand == ZenoEnums.Hand.LEFT else 1
	var done := _left_hit if hand == ZenoEnums.Hand.LEFT else _right_hit
	if done:
		return
	var p := _directional_progress(eval)
	var in_corr := bool(eval.get("in_zone", false))
	if not _is_primed(hand):
		if in_corr and p <= START_PROGRESS_MAX and _since_last_rep_s >= MIN_REP_CYCLE_S * 0.5:
			_disarm(hand)
			_set_primed(hand, true)
			spawn_prime_vfx(_get_prime_pos(waypoints), COL_PRIME_RING)
			_play_haptic("play_haptic_light_touch", hand)
		return
	# Armed: track a controlled, in-corridor journey toward the target.
	_travel_s[h] = float(_travel_s[h]) + dt
	_total_frames[h] = int(_total_frames[h]) + 1
	if in_corr:
		_zone_frames[h] = int(_zone_frames[h]) + 1
		_off_path_s[h] = 0.0
	else:
		_off_path_s[h] = float(_off_path_s[h]) + dt
		if float(_off_path_s[h]) > MAX_OFF_PATH_S:
			_reject(hand, ZenoI18n.pick("Left the path — return to the start ring", "Keluar jalur — kembali ke cincin awal"))
			return
	if p <= START_PROGRESS_MAX * 0.5:
		# Still parked at the start: keep the clock fresh so idling there never counts as travel.
		_travel_s[h] = 0.0
		_zone_frames[h] = 0
		_total_frames[h] = 0
		return
	var target := _get_target_pos(waypoints)
	if p >= END_PROGRESS_MIN and pos.distance_to(target) <= hit_r + ZenoGeometry.DEFAULT_HAND_TIP_RADIUS_M:
		var zone_ratio := float(_zone_frames[h]) / maxf(1.0, float(_total_frames[h]))
		if float(_travel_s[h]) < MIN_TRAVEL_S:
			_reject(hand, ZenoI18n.pick("Too fast — move slowly and with control", "Terlalu cepat — gerakkan pelan dan terkontrol"))
			return
		if zone_ratio < MIN_ZONE_RATIO:
			_reject(hand, ZenoI18n.pick("Follow the glowing path all the way", "Ikuti jalur cahaya sampai ujung"))
			return
		if hand == ZenoEnums.Hand.LEFT:
			_left_hit = true
			if _left_target_node != null:
				_left_target_node.visible = false
		else:
			_right_hit = true
			if _right_target_node != null:
				_right_target_node.visible = false
		spawn_hit_vfx(target, Color(1.0, 0.84, 0.32))

func simulate_auto_action() -> void:
	if _completed:
		return
	if _in_set_transition:
		_transition_timer_s = 0.0
		_step_transition(0.02)
		return
	_record_tension_sample(true)
	_complete_rep(ZenoEnums.Hand.RIGHT, 0.8, _get_set_direction_label(current_set))
	if not _completed and not _in_set_transition:
		_spawn_set_targets()
	elif _in_set_transition:
		_retire_targets()

func clear_arena() -> void:
	_retire_targets()
	super.clear_arena()

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_build_calibrated_waypoints()
	if _left_tension_guide != null:
		_left_tension_guide.retire()
		_left_tension_guide = null
	if _right_tension_guide != null:
		_right_tension_guide.retire()
		_right_tension_guide = null
	_setup_tension_guides()
	if _left_prime_node != null and _left_waypoints.size() >= 2:
		_set_node_world_pos(_left_prime_node, _get_prime_pos(_left_waypoints))
	if _right_prime_node != null and _right_waypoints.size() >= 2:
		_set_node_world_pos(_right_prime_node, _get_prime_pos(_right_waypoints))
	if _left_target_node != null and _left_waypoints.size() >= 2:
		_set_node_world_pos(_left_target_node, _get_target_pos(_left_waypoints))
	if _right_target_node != null and _right_waypoints.size() >= 2:
		_set_node_world_pos(_right_target_node, _get_target_pos(_right_waypoints))

