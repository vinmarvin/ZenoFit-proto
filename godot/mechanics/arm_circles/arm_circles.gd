class_name ArmCirclesMechanic
extends TwoSetTensionMechanic

## Arm Circles (Shoulders — Two-Set Forward & Backward + Mechanical Tension Ring).
## Set 1: Forward circles (top -> front -> bottom -> back) along the tension ring & checkpoints.
## Set 2: Backward circles (reverse) along the tension ring & checkpoints.
## Anti-spam: a checkpoint only counts when the hand is ON the ring (radius within
## RING_RADIUS_TOL_RATIO of r) and close to the checkpoint, and a rep additionally needs a real
## correct-direction sweep (>= MIN_SWEEP_RATIO of a full turn, measured on the ring) and at least
## MIN_CIRCLE_TIME_S — tiny circles near the centre or quick back-and-forth flicks never count.
## Both arms circle TOGETHER but independently: each arm runs its own checkpoints, sweep and timer
## and banks one finished circle; a rep scores as soon as every used arm has banked a circle, so
## the arms never have to stay in lock-step (an arm that is ahead simply keeps circling).

const RING_RADIUS_TOL_RATIO: float = 0.45
const CHECKPOINT_RADIUS_M: float = 0.09
const MIN_SWEEP_RATIO: float = 0.70
const MIN_CIRCLE_TIME_S: float = 0.9
## Proper-form arm circles: both arms held straight out at shoulder height, drawing SMALL
## circles in the plane perpendicular to the arm. Arms point ARM_FORWARD_DEG forward of pure
## sideways so the rings stay inside the headset's view.
const ARM_FORWARD_DEG: float = 30.0
const CIRCLE_RADIUS_MIN_M: float = 0.11
const CIRCLE_RADIUS_MAX_M: float = 0.14

const COL_LEFT_ORB := Color(0.32, 0.85, 0.72)
const COL_RIGHT_ORB := Color(0.95, 0.68, 0.28)
const CHECKPOINTS_PER_CIRCLE: int = 4

var _center_l_spec: Vector3 = Vector3(-0.22, 0.06, 0.36)
var _center_r_spec: Vector3 = Vector3(0.22, 0.06, 0.36)
var _radius_m: float = 0.12
## In-plane horizontal axis of each ring (perpendicular to that arm, pointing forward).
var _u_l: Vector3 = Vector3(0.0, 0.0, 1.0)
var _u_r: Vector3 = Vector3(0.0, 0.0, 1.0)

## Arm direction (shoulder -> ring centre) per side; it is the hoop normal.
var _arm_dir_l: Vector3 = Vector3(-1.0, 0.0, 0.0)
var _arm_dir_r: Vector3 = Vector3(1.0, 0.0, 0.0)
## Wooden meditation hoops framing each ring ([left, right]; null when unused or GLB missing).
var hoops: Array[MeditationHoopProp] = [null, null]

var _left_target_orb: Node3D = null
var _right_target_orb: Node3D = null
## Per-arm checkpoint index on its own ring (0..CHECKPOINTS_PER_CIRCLE-1).
var _ckpt_idx_l: int = 0
var _ckpt_idx_r: int = 0
## Per-arm finished real circle waiting for the other arm (capped at 1, so one arm can't farm reps).
var circle_banked_l: bool = false
var circle_banked_r: bool = false

var _has_prev_l: bool = false
var _has_prev_r: bool = false
var _prev_ang_l: float = 0.0
var _prev_ang_r: float = 0.0
var _circle_time_l: float = 0.0
var _circle_time_r: float = 0.0
## Duration of the most recently banked circle per arm (reported with the rep).
var _banked_time_l: float = 0.0
var _banked_time_r: float = 0.0
var _sweep_l: float = 0.0
var _sweep_r: float = 0.0

func _get_set_direction_label(set_num: int) -> String:
	# Side Y-Z plane, both arms together: Set 1 goes over the top toward the front (forward
	# circles), Set 2 reverses (backward circles). "Clockwise" is ambiguous for mirrored arms.
	if set_num == 1:
		return ZenoI18n.pick("Forward", "Ke Depan")
	return ZenoI18n.pick("Backward", "Ke Belakang")

func _compute_circle_geometry() -> void:
	var k := clampf(preset.reach_factor_k, 0.35, ComfortProfile.MAX_REACH_FACTOR_K)
	var a := deg_to_rad(ARM_FORWARD_DEG)
	var z_off := get_target_distance_offset_m()
	var arm := minf(profile.left_arm_length_m, profile.right_arm_length_m)
	var reach := clampf(arm * 0.82, 0.40, 0.70)
	var sl := profile.get_shoulder_local(ZenoEnums.Hand.LEFT)
	var sr := profile.get_shoulder_local(ZenoEnums.Hand.RIGHT)
	var dir_l := Vector3(-cos(a), 0.0, sin(a))
	var dir_r := Vector3(cos(a), 0.0, sin(a))
	_center_l_spec = Vector3(sl.x, clampf(sl.y, 0.0, 0.16), sl.z) + dir_l * reach + Vector3(0.0, 0.0, z_off)
	_center_r_spec = Vector3(sr.x, clampf(sr.y, 0.0, 0.16), sr.z) + dir_r * reach + Vector3(0.0, 0.0, z_off)
	_arm_dir_l = dir_l
	_arm_dir_r = dir_r
	_u_l = Vector3(sin(a), 0.0, cos(a))
	_u_r = Vector3(-sin(a), 0.0, cos(a))
	_radius_m = clampf(arm * k * 0.26, CIRCLE_RADIUS_MIN_M, CIRCLE_RADIUS_MAX_M)
	# Bottom of each ring stays above the desk zone.
	_center_l_spec.y = maxf(_center_l_spec.y, profile.get_min_target_y_at(_center_l_spec.z) + _radius_m)
	_center_r_spec.y = maxf(_center_r_spec.y, profile.get_min_target_y_at(_center_r_spec.z) + _radius_m)

func get_plane_u(is_left: bool) -> Vector3:
	return _u_l if is_left else _u_r

## Hand position in the ring's own 2D plane coords (forward-ish u, up).
func _plane_coords(hand_spec: Vector3, center_spec: Vector3, is_left: bool) -> Vector2:
	var rel := hand_spec - center_spec
	return Vector2(rel.dot(get_plane_u(is_left)), rel.y)

func _setup_circle_guides() -> void:
	var tol := _get_tension_tolerance_m()
	if _uses_left_hand():
		_left_tension_guide = MechanicalTensionGuide.new()
		_left_tension_guide.setup_circle(arena_root, body_frame, _center_l_spec, _radius_m, tol, "yz", _u_l)
	if _uses_right_hand():
		_right_tension_guide = MechanicalTensionGuide.new()
		_right_tension_guide.setup_circle(arena_root, body_frame, _center_r_spec, _radius_m, tol, "yz", _u_r)

func _on_start() -> void:
	_reset_two_set_state()
	_has_prev_l = false
	_has_prev_r = false
	_reset_circle_progress()
	_compute_circle_geometry()
	_setup_circle_guides()

	if _uses_left_hand():
		_left_target_orb = create_glow_orb(0.055, COL_LEFT_ORB, 0.92)
	if _uses_right_hand():
		_right_target_orb = create_glow_orb(0.055, COL_RIGHT_ORB, 0.92)

	_spawn_hoops()
	_place_checkpoint_targets()
	status_hint = ZenoI18n.pick(
		"Set 1: Arms straight out at shoulder height — small circles forward",
		"Set 1: Rentangkan lengan lurus setinggi bahu — putar kecil ke depan"
	)

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_compute_circle_geometry()
	if _left_tension_guide != null:
		_left_tension_guide.retire()
		_left_tension_guide = null
	if _right_tension_guide != null:
		_right_tension_guide.retire()
		_right_tension_guide = null
	_setup_circle_guides()
	_place_hoops()
	_place_checkpoint_targets()

func _reset_circle_progress() -> void:
	_ckpt_idx_l = 0
	_ckpt_idx_r = 0
	circle_banked_l = false
	circle_banked_r = false
	_circle_time_l = 0.0
	_circle_time_r = 0.0
	_banked_time_l = 0.0
	_banked_time_r = 0.0
	_sweep_l = 0.0
	_sweep_r = 0.0

func _on_set_changed(new_set: int) -> void:
	_reset_circle_progress()
	_has_prev_l = false
	_has_prev_r = false
	for h in hoops:
		if h != null:
			h.set_direction(_set_dir_sign())
	_place_checkpoint_targets()
	status_hint = ZenoI18n.pick(
		"Set %d: Circle %s along the tension ring",
		"Set %d: Putar %s mengikuti cincin cahaya"
	) % [new_set, _get_set_direction_label(new_set)]

func _set_dir_sign() -> float:
	return -1.0 if current_set == 1 else 1.0

func _spawn_hoops() -> void:
	_retire_hoops()
	if arena_root == null:
		return
	for hand in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		var is_left: bool = hand == ZenoEnums.Hand.LEFT
		if (is_left and not _uses_left_hand()) or (not is_left and not _uses_right_hand()):
			continue
		var hoop := MeditationHoopProp.new()
		if not hoop.setup(COL_LEFT_ORB if is_left else COL_RIGHT_ORB):
			hoop.free()
			continue
		arena_root.add_child(hoop)
		hoops[0 if is_left else 1] = hoop
	_place_hoops()

func _place_hoops() -> void:
	for i in range(2):
		var hoop := hoops[i]
		if hoop == null:
			continue
		var is_left := i == 0
		var c := _center_l_spec if is_left else _center_r_spec
		var u_w := _spec_dir_world(c, get_plane_u(is_left))
		var d_w := _spec_dir_world(c, _arm_dir_l if is_left else _arm_dir_r)
		hoop.place(body_frame.to_godot_world(c) if body_frame != null else c, u_w, d_w, _radius_m)
		hoop.set_direction(_set_dir_sign())

func _spec_dir_world(p_spec: Vector3, d_spec: Vector3) -> Vector3:
	if body_frame == null:
		return SpecSpace.to_godot(d_spec)
	return (body_frame.to_godot_world(p_spec + d_spec) - body_frame.to_godot_world(p_spec)).normalized()

func _retire_hoops() -> void:
	for i in range(2):
		if hoops[i] != null:
			_retire_node(hoops[i])
		hoops[i] = null

func _update_hoop(dt: float, is_left: bool, hand_spec: Vector3, dir_ok: bool) -> void:
	var hoop := hoops[0 if is_left else 1]
	if hoop == null:
		return
	var c := _center_l_spec if is_left else _center_r_spec
	var on_ring := _on_ring(hand_spec, c, is_left)
	var hw := body_frame.to_godot_world(hand_spec) if body_frame != null else hand_spec
	hoop.update_feedback(dt, on_ring, on_ring and dir_ok and _has_prev(is_left), hw)

func _has_prev(is_left: bool) -> bool:
	return _has_prev_l if is_left else _has_prev_r

func _get_checkpoint_pos(center_spec: Vector3, idx: int, is_left: bool) -> Vector3:
	# Ring plane (perpendicular to the arm): Set 1 (forward) goes top -> front -> bottom -> back.
	var dir_sign := -1.0 if current_set == 1 else 1.0
	var ang := (PI * 0.5) + dir_sign * float(idx) * (TAU / float(CHECKPOINTS_PER_CIRCLE))
	return _sample_circle(center_spec, ang, is_left)

func _sample_circle(center_spec: Vector3, ang: float, is_left: bool) -> Vector3:
	return center_spec + (get_plane_u(is_left) * cos(ang) + Vector3.UP * sin(ang)) * _radius_m

func _place_checkpoint_targets() -> void:
	_place_arm_target(true)
	_place_arm_target(false)

func _place_arm_target(is_left: bool) -> void:
	var orb := _left_target_orb if is_left else _right_target_orb
	if orb == null:
		return
	orb.visible = not (_completed or _in_set_transition)
	var c := _center_l_spec if is_left else _center_r_spec
	_set_node_world_pos(orb, _get_checkpoint_pos(c, _ckpt_idx_l if is_left else _ckpt_idx_r, is_left))

func get_practice_hand_position(hand: int, phase: float) -> Vector3:
	var is_left := hand == ZenoEnums.Hand.LEFT
	var center := _center_l_spec if is_left else _center_r_spec
	return _sample_circle(center, PI * 0.5 + _set_dir_sign() * TAU * phase, is_left)

func on_tracking_interrupted() -> void:
	_has_prev_l = false
	_has_prev_r = false

func get_checkpoint_index(is_left: bool) -> int:
	return _ckpt_idx_l if is_left else _ckpt_idx_r

## True once that arm has finished a real circle and is only waiting for the other arm.
func is_circle_banked(is_left: bool) -> bool:
	return circle_banked_l if is_left else circle_banked_r

## Advances one arm along its own ring. Returns true when that arm just banked a real circle.
func _advance_arm(is_left: bool, hand_spec: Vector3, hit_r: float) -> bool:
	var c := _center_l_spec if is_left else _center_r_spec
	var idx := _ckpt_idx_l if is_left else _ckpt_idx_r
	var ckpt := _get_checkpoint_pos(c, idx, is_left)
	if not (_on_ring(hand_spec, c, is_left) and hand_spec.distance_to(ckpt) <= hit_r):
		return false
	spawn_hit_vfx(ckpt, Color(1.0, 0.84, 0.32))
	_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT if is_left else ZenoEnums.Hand.RIGHT)
	idx += 1
	var banked := false
	if idx >= CHECKPOINTS_PER_CIRCLE:
		if _arm_circle_is_real(is_left):
			idx = 0
			banked = true
			if is_left:
				circle_banked_l = true
				_banked_time_l = _circle_time_l
				_circle_time_l = 0.0
				_sweep_l = 0.0
			else:
				circle_banked_r = true
				_banked_time_r = _circle_time_r
				_circle_time_r = 0.0
				_sweep_r = 0.0
		else:
			# Every checkpoint touched but not a real circle (too fast / no sweep): wait on the last one.
			idx = CHECKPOINTS_PER_CIRCLE - 1
	if is_left:
		_ckpt_idx_l = idx
	else:
		_ckpt_idx_r = idx
	_place_arm_target(is_left)
	return banked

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

	_circle_time_l += dt
	_circle_time_r += dt
	var tol := _get_tension_tolerance_m()
	var dir_sign := -1.0 if current_set == 1 else 1.0
	var reverse_flow := (current_set == 1)
	var hit_r := minf(get_effective_hit_radius(preset.target_radius_m + 0.03), get_effective_hit_radius(CHECKPOINT_RADIUS_M))

	var left_in_zone := true
	var right_in_zone := true
	var dir_ok := true

	if _uses_left_hand() and _left_tension_guide != null:
		var eval_l := _left_tension_guide.evaluate_hand(curr_left_local_spec, tol)
		left_in_zone = bool(eval_l["in_zone"])
		_left_tension_guide.update_visual_feedback(dt, left_in_zone, reverse_flow, true)
		var ok_l := _check_signed_direction(curr_left_local_spec, _center_l_spec, dir_sign, true)
		if not ok_l:
			dir_ok = false
		_update_hoop(dt, true, curr_left_local_spec, ok_l)

	if _uses_right_hand() and _right_tension_guide != null:
		var eval_r := _right_tension_guide.evaluate_hand(curr_right_local_spec, tol)
		right_in_zone = bool(eval_r["in_zone"])
		_right_tension_guide.update_visual_feedback(dt, right_in_zone, reverse_flow, true)
		var ok_r := _check_signed_direction(curr_right_local_spec, _center_r_spec, dir_sign, false)
		if not ok_r:
			dir_ok = false
		_update_hoop(dt, false, curr_right_local_spec, ok_r)

	var both_in_zone := left_in_zone and right_in_zone
	_record_tension_sample(both_in_zone)

	var stalled := false
	if _uses_left_hand():
		_advance_arm(true, curr_left_local_spec, hit_r)
		stalled = stalled or (_ckpt_idx_l == CHECKPOINTS_PER_CIRCLE - 1 and _sweep_l >= TAU * 0.5 and not _arm_circle_is_real(true))
	if _uses_right_hand():
		_advance_arm(false, curr_right_local_spec, hit_r)
		stalled = stalled or (_ckpt_idx_r == CHECKPOINTS_PER_CIRCLE - 1 and _sweep_r >= TAU * 0.5 and not _arm_circle_is_real(false))

	var need_l := _uses_left_hand()
	var need_r := _uses_right_hand()
	var rep_ready := (circle_banked_l or not need_l) and (circle_banked_r or not need_r)

	if not both_in_zone:
		status_hint = ZenoI18n.pick("Stay on the circular tension ring!", "Tetap ikuti jalur cincin cahaya!")
	elif not dir_ok:
		status_hint = ZenoI18n.pick("Follow the %s flow direction!", "Ikuti arah putaran %s!") % _get_set_direction_label(current_set)
	elif need_l and need_r and circle_banked_l != circle_banked_r:
		status_hint = ZenoI18n.pick(
			"%s arm done — keep the %s arm circling",
			"Lengan %s selesai — terus putar lengan %s"
		) % ([ZenoI18n.pick("Left", "kiri"), ZenoI18n.pick("right", "kanan")] if circle_banked_l else [ZenoI18n.pick("Right", "kanan"), ZenoI18n.pick("left", "kiri")])
	elif stalled:
		status_hint = ZenoI18n.pick("Make a full, slow circle along the ring", "Buat satu putaran penuh dan pelan di cincin")
	else:
		status_hint = ZenoI18n.pick(
			"Set %d: Circle %s (%d/%d)",
			"Set %d: Putar %s (%d/%d)"
		) % [current_set, _get_set_direction_label(current_set), reps_in_set, get_reps_per_set()]

	if rep_ready:
		circle_banked_l = false
		circle_banked_r = false
		var used_hand := ZenoEnums.Hand.LEFT if hand_mode == ZenoEnums.HandMode.LEFT_ONLY else ZenoEnums.Hand.RIGHT
		var dur := maxf(_banked_time_l if need_l else 0.0, _banked_time_r if need_r else 0.0)
		_complete_rep(used_hand, dur, _get_set_direction_label(current_set))
		if _completed or _in_set_transition:
			if _left_target_orb != null:
				_left_target_orb.visible = false
			if _right_target_orb != null:
				_right_target_orb.visible = false
		else:
			_place_checkpoint_targets()

func _on_ring(hand_spec: Vector3, center_spec: Vector3, is_left: bool) -> bool:
	var r := _plane_coords(hand_spec, center_spec, is_left).length()
	return absf(r - _radius_m) <= _radius_m * RING_RADIUS_TOL_RATIO

func _arm_circle_is_real(is_left: bool) -> bool:
	var t := _circle_time_l if is_left else _circle_time_r
	var sweep := _sweep_l if is_left else _sweep_r
	return t >= MIN_CIRCLE_TIME_S and sweep >= TAU * MIN_SWEEP_RATIO

func _check_signed_direction(hand_spec: Vector3, center_spec: Vector3, dir_sign: float, is_left: bool) -> bool:
	var hand_yz := _plane_coords(hand_spec, center_spec, is_left)
	var center_yz := Vector2.ZERO
	var ang := atan2(hand_yz.y, hand_yz.x)
	var has_prev := _has_prev_l if is_left else _has_prev_r
	var prev_ang := _prev_ang_l if is_left else _prev_ang_r
	if is_left:
		_prev_ang_l = ang
		_has_prev_l = true
	else:
		_prev_ang_r = ang
		_has_prev_r = true
	if not has_prev:
		return true
	var eval := MechanicsMath.orbit_flow_evaluate_signed(prev_ang, ang, hand_yz, center_yz, dir_sign, _radius_m * 0.45)
	# Correct-direction sweep only accumulates while the hand is actually on the ring.
	var d := float(eval["effective_delta_rad"]) if _on_ring(hand_spec, center_spec, is_left) else 0.0
	if is_left:
		_sweep_l = maxf(0.0, _sweep_l + d)
	else:
		_sweep_r = maxf(0.0, _sweep_r + d)
	# Near the ring centre the angle is jittery; ignore it there (effective delta is 0).
	return float(eval["effective_delta_rad"]) >= -0.06

func simulate_auto_action() -> void:
	if _completed:
		return
	if _in_set_transition:
		_transition_timer_s = 0.0
		_step_transition(0.02)
		return
	_record_tension_sample(true)
	_complete_rep(ZenoEnums.Hand.RIGHT, 1.0, _get_set_direction_label(current_set))
	if not _completed and not _in_set_transition:
		_place_checkpoint_targets()

func clear_arena() -> void:
	_retire_hoops()
	if _left_target_orb != null:
		_retire_node(_left_target_orb)
		_left_target_orb = null
	if _right_target_orb != null:
		_retire_node(_right_target_orb)
		_right_target_orb = null
	super.clear_arena()

