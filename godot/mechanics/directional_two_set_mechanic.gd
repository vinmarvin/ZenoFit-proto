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
## Both hands move AT THE SAME TIME: each hand arms, travels and lands on its own (a hand that lands
## first just waits at its target), and a rejected hand is named in the hint so the player knows
## which side to redo. Every arm / land / reject / rep is logged as "[Rep] ..." for playtests.

const START_PROGRESS_MAX: float = 0.15
const END_PROGRESS_MIN: float = 0.88
const MIN_TRAVEL_S: float = 0.35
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

## Keep every waypoint out of the desk zone (ComfortProfile.clear_desk_zone) so a rep path never
## runs into the desk. Mechanics with a natural fix (e.g. Bicep Curl's start angle) apply it first.
func _apply_desk_clearance() -> void:
	for i in range(_left_waypoints.size()):
		_left_waypoints[i] = profile.clear_desk_zone(_left_waypoints[i])
	for i in range(_right_waypoints.size()):
		_right_waypoints[i] = profile.clear_desk_zone(_right_waypoints[i])

## Reach diagnostics report the full rep paths, not just the props on screen.
func get_reach_debug_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.append_array(_left_waypoints)
	out.append_array(_right_waypoints)
	return out

func get_practice_hand_position(hand: int, phase: float) -> Vector3:
	var waypoints := _left_waypoints if hand == ZenoEnums.Hand.LEFT else _right_waypoints
	if waypoints.size() < 2:
		return Vector3.INF
	var distance := practice_motion_progress(phase) * float(waypoints.size() - 1)
	var segment := mini(int(distance), waypoints.size() - 2)
	return waypoints[segment].lerp(waypoints[segment + 1], distance - float(segment))

func _on_start() -> void:
	_reset_two_set_state()
	_left_primed = false
	_right_primed = false
	_left_hit = false
	_right_hit = false
	_rep_elapsed_s = 0.0
	_build_calibrated_waypoints()
	_apply_desk_clearance()
	_setup_tension_guides()
	_spawn_set_targets()
	_spawn_held_swords()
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

## Hand-held wooden sword (`WoodenSwordProp.Wood`), or -1 for none. Mechanics that return a
## wood get a sword in each used hand that follows the palm, plus a translucent "ghost" sword at
## the end target showing the pose to finish in.
## Fingers wrap the sword handle while the round runs.
func get_hand_pose_override() -> int:
	return HAND_POSE_GRIP if _get_held_sword_wood() >= 0 else super.get_hand_pose_override()

func _get_held_sword_wood() -> int:
	return -1

## Blade direction (chest-local SpecSpace) for a sword gripped at `hand_spec`.
func _sword_blade_dir_spec(_hand: int, _hand_spec: Vector3) -> Vector3:
	return Vector3(0.0, 0.0, 1.0)

## Uniform scale of the ghost sword target (1.0 = same size as the held sword).
func _sword_ghost_scale() -> float:
	return 1.0

func _create_target_visual(col: Color) -> Node3D:
	var wood := _get_held_sword_wood()
	if wood >= 0:
		var ghost_root := _create_sword_ghost_target(wood, col)
		if ghost_root != null:
			return ghost_root
	if _use_box_targets:
		return create_target_box(Vector3(0.11, 0.11, 0.11), col, 0.88)
	return create_glow_orb(0.062, col, 0.90)

## Ghost sword (oriented later in _orient_sword_ghost) inside the usual soft halo + thin ring.
func _create_sword_ghost_target(wood: int, col: Color) -> Node3D:
	var ghost := WoodenSwordProp.new()
	if not ghost.setup(wood, col, true):
		ghost.free()
		return null
	var root := Node3D.new()
	root.name = "SwordGhostTarget"
	root.add_child(ghost)
	var halo_r := 0.07
	var fade_sphere := SphereMesh.new()
	fade_sphere.radius = halo_r
	fade_sphere.height = halo_r * 2.0
	fade_sphere.radial_segments = 18
	fade_sphere.rings = 12
	_attach_mesh(fade_sphere, create_soft_fade_material(col.lightened(0.15), 0.20, 2.4), root)
	var ring := make_thin_torus(halo_r * 0.98, 0.003, 28, 8)
	var ring_mi := _attach_mesh(ring, _make_clean_material(col.lightened(0.20), 0.45, 0.60), root)
	ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	if arena_root != null:
		arena_root.add_child(root)
	return root

func _orient_sword_ghost(target_root: Node3D, hand: int, target_spec: Vector3) -> void:
	if target_root == null:
		return
	for c in target_root.get_children():
		if c is WoodenSwordProp:
			var bd := _spec_dir_to_world(target_spec, _sword_blade_dir_spec(hand, target_spec))
			var side := _spec_dir_to_world(target_spec, Vector3.RIGHT)
			(c as WoodenSwordProp).place(Vector3.ZERO, bd, side, true)
			(c as WoodenSwordProp).scale = Vector3.ONE * _sword_ghost_scale()

func _spec_dir_to_world(p_spec: Vector3, d_spec: Vector3) -> Vector3:
	if body_frame == null:
		return SpecSpace.to_godot(d_spec)
	return body_frame.to_godot_world(p_spec + d_spec) - body_frame.to_godot_world(p_spec)

var held_swords: Array[WoodenSwordProp] = [null, null]

func _spawn_held_swords() -> void:
	_retire_held_swords()
	var wood := _get_held_sword_wood()
	if wood < 0 or arena_root == null:
		return
	for hand in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		var uses := _uses_left_hand() if hand == ZenoEnums.Hand.LEFT else _uses_right_hand()
		var wps := _left_waypoints if hand == ZenoEnums.Hand.LEFT else _right_waypoints
		if not uses or wps.size() < 2:
			continue
		var sword := WoodenSwordProp.new()
		if not sword.setup(wood, COL_LEFT_TARGET if hand == ZenoEnums.Hand.LEFT else COL_RIGHT_TARGET):
			sword.free()
			continue
		arena_root.add_child(sword)
		held_swords[0 if hand == ZenoEnums.Hand.LEFT else 1] = sword
		_place_held_sword(hand, _get_prime_pos(wps))

func _place_held_sword(hand: int, hand_spec: Vector3) -> void:
	var sword := held_swords[0 if hand == ZenoEnums.Hand.LEFT else 1]
	if sword == null or body_frame == null:
		return
	var grip = get_hand_grip_world(hand)
	if grip is Transform3D:
		# In the player's fist: grip centred in the closed hand, blade out of the thumb side.
		var g: Transform3D = grip
		sword.place(g.origin, g.basis.y, g.basis.x)
		return
	sword.place(body_frame.to_godot_world(hand_spec),
		_spec_dir_to_world(hand_spec, _sword_blade_dir_spec(hand, hand_spec)),
		_spec_dir_to_world(hand_spec, Vector3.RIGHT))

func _retire_held_swords() -> void:
	for i in range(2):
		if held_swords[i] != null:
			_retire_node(held_swords[i])
		held_swords[i] = null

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
		_orient_sword_ghost(_left_target_node, ZenoEnums.Hand.LEFT, _get_target_pos(_left_waypoints))

	if _uses_right_hand() and _right_waypoints.size() >= 2:
		_right_prime_node = create_glow_ring(0.085, 0.012, COL_PRIME_RING, 0.72)
		_set_node_world_pos(_right_prime_node, _get_prime_pos(_right_waypoints))
		_right_target_node = _create_target_visual(COL_RIGHT_TARGET)
		_set_node_world_pos(_right_target_node, _get_target_pos(_right_waypoints))
		_right_target_node.visible = false
		_orient_sword_ghost(_right_target_node, ZenoEnums.Hand.RIGHT, _get_target_pos(_right_waypoints))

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
	if _uses_left_hand():
		_place_held_sword(ZenoEnums.Hand.LEFT, curr_left_local_spec)
	if _uses_right_hand():
		_place_held_sword(ZenoEnums.Hand.RIGHT, curr_right_local_spec)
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
	elif _uses_left_hand() and _uses_right_hand() and _left_hit != _right_hit:
		status_hint = ZenoI18n.pick(
			"%s is there — bring the %s up to its target too",
			"%s sudah sampai — bawa tangan %s ke targetnya juga"
		) % [_hand_name(ZenoEnums.Hand.LEFT if _left_hit else ZenoEnums.Hand.RIGHT), ZenoI18n.pick("right hand", "kanan") if _left_hit else ZenoI18n.pick("left hand", "kiri")]
	elif (_left_primed or not _uses_left_hand()) and (_right_primed or not _uses_right_hand()):
		if not ((_left_hit or not _uses_left_hand()) and (_right_hit or not _uses_right_hand())):
			var active_guide := _right_tension_guide if _right_tension_guide != null else _left_tension_guide
			var tempo_cue := active_guide.get_tempo_phase_label() if active_guide != null else ""
			status_hint = "Set %d: %s • %s" % [current_set, _get_set_direction_label(current_set), tempo_cue]

	var all_done := (_left_hit or not _uses_left_hand()) and (_right_hit or not _uses_right_hand())
	if all_done:
		_since_last_rep_s = 0.0
		var used_hand := ZenoEnums.Hand.LEFT if hand_mode == ZenoEnums.HandMode.LEFT_ONLY else ZenoEnums.Hand.RIGHT
		_rep_log("REP %d" % (reps_done + 1))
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
	_reject_hint = "%s: %s" % [_hand_name(hand), hint]
	_reject_hint_s = 1.6
	_rep_log("%s REJECT %s" % [_hand_tag(hand), hint])

func _hand_name(hand: int) -> String:
	return ZenoI18n.pick("Left hand", "Tangan kiri") if hand == ZenoEnums.Hand.LEFT else ZenoI18n.pick("Right hand", "Tangan kanan")

func _hand_tag(hand: int) -> String:
	return "L" if hand == ZenoEnums.Hand.LEFT else "R"

## Playtest diagnostics (one line per event, never per frame).
func _rep_log(msg: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	print("[Rep] %s set%d %s" % [str(ZenoEnums.ExerciseId.find_key(exercise_id)), current_set, msg])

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
			_rep_log("%s ARM" % _hand_tag(hand))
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
			_reject(hand, ZenoI18n.pick("left the path — return to the start ring", "keluar jalur — kembali ke cincin awal"))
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
			_reject(hand, ZenoI18n.pick("too fast — move slowly and with control", "terlalu cepat — gerakkan pelan dan terkontrol") + " (%.2fs)" % float(_travel_s[h]))
			return
		if zone_ratio < MIN_ZONE_RATIO:
			_reject(hand, ZenoI18n.pick("follow the glowing path all the way", "ikuti jalur cahaya sampai ujung") + " (%d%%)" % int(zone_ratio * 100.0))
			return
		_rep_log("%s LAND travel=%.2fs zone=%d%%" % [_hand_tag(hand), float(_travel_s[h]), int(zone_ratio * 100.0)])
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
	_retire_held_swords()
	super.clear_arena()

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_build_calibrated_waypoints()
	_apply_desk_clearance()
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
	if _left_target_node != null and _left_waypoints.size() >= 2:
		_orient_sword_ghost(_left_target_node, ZenoEnums.Hand.LEFT, _get_target_pos(_left_waypoints))
	if _right_target_node != null and _right_waypoints.size() >= 2:
		_orient_sword_ghost(_right_target_node, ZenoEnums.Hand.RIGHT, _get_target_pos(_right_waypoints))

