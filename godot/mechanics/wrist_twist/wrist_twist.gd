class_name WristTwistMechanic
extends MechanicBase

## Wrist Twist (Anti-RSI Forearm Steady + Controlled Wrist Rotation).
## Dual dials face the player and track gimbal-free forearm roll (thumb-up = 0 deg,
## Platform -> ZenoGeometry.compute_twist_roll_deg). Rotation is MIRRORED: both thumbs
## turn outward together, then inward together, like a natural forearm roll.
## Forearm-steady check is relative to where each hand was when the rep started (dials glide
## to follow the hands), so slow fatigue drift never blocks a correct rotation, while swinging
## the whole arm during a rep (> REP_ZONE_RADIUS_M) is still rejected. Each hand latches its
## own short hold and then stays LOCKED: once one wrist reaches its marker that hand can relax
## (its fan snaps fully open and stays on the target) while the other hand finishes the turn.
## Each hand holds a folding fan (`TessenProp`, ChineseFan.glb) that turns with the wrist and
## opens wider the closer it gets to the target; a translucent ghost fan shows the target pose.
## The old dials are only the fallback when ChineseFan.glb is missing.

const DIAL_LEFT_COL := Color(0.32, 0.85, 0.72)
const DIAL_RIGHT_COL := Color(0.95, 0.68, 0.28)
const MARKER_GOLD := Color(0.96, 0.82, 0.36)
const MARKER_DONE := Color(0.45, 0.95, 0.62)
const HOLD_REQUIRED_S: float = 0.15
## Side offset of each hand's home / anchor from the midline (hands 0.56 m apart, a little wider
## than the shoulders) so the two open fans never crowd each other.
const HAND_X_M: float = 0.28
const FAN_SNAP_SFX: String = "fan_snap"
## Fan opening while seeking the target (fraction of full open); full open once locked.
const FAN_SEEK_OPEN_MAX: float = 0.78
## Rotating the wrist moves the tracked palm/controller point a few cm (it is off the forearm
## axis), so the steady zone must not be tight; only real arm swings (> 0.22 m) are rejected.
const REP_ZONE_RADIUS_M: float = 0.22
## Hands must still be roughly in front of the body (sanity bound around the default anchors).
const HOME_ZONE_RADIUS_M: float = 0.46
const DIAL_FOLLOW_RATE: float = 4.0
## Angle tolerance before the marker (needle visually on the marker always counts).
const ANGLE_TOL_DEG: float = 20.0
## Slow forearm drift during a rep drags the steady-zone anchor along (m/s), so posture creep
## never blocks a correct roll; a fast swing still leaves the zone.
const ANCHOR_DRIFT_RATE_MPS: float = 0.05
const PRACTICE_HINT_SETTLE_S: float = 0.20
const PRACTICE_TURN_STARTED_DEG: float = 10.0

## Higher priority wins when the two wrists need different corrections.
enum PracticeCorrection { NONE, FARTHER, EASE_BACK, REVERSE, RETURN_TO_ARROW }

var _left_dial: Dictionary = {}
var _right_dial: Dictionary = {}
var _anchor_l: Vector3 = Vector3(-HAND_X_M, -0.02, 0.42)
var _anchor_r: Vector3 = Vector3(HAND_X_M, -0.02, 0.42)
var _home_l: Vector3 = Vector3(-HAND_X_M, -0.02, 0.42)
var _home_r: Vector3 = Vector3(HAND_X_M, -0.02, 0.42)
var _rep_anchor_l: Vector3 = Vector3(-HAND_X_M, -0.02, 0.42)
var _rep_anchor_r: Vector3 = Vector3(HAND_X_M, -0.02, 0.42)
var _needs_rep_anchor: bool = true
var _target_sign: float = 1.0
var _hold_l: float = 0.0
var _hold_r: float = 0.0
var _done_l: bool = false
var _done_r: bool = false
var _elapsed_s: float = 0.0
var _practice_hint_candidate: String = ""
var _practice_hint_elapsed_s: float = 0.0
## Held fans and target ghost fans ([left, right]; null when unused or ChineseFan.glb missing).
var fans: Array[TessenProp] = [null, null]
var ghost_fans: Array[TessenProp] = [null, null]
var fan_snaps: int = 0

func _update_anchor_positions() -> void:
	# Forearms forward at ~75% of the calibrated forward reach, dials kept out of the desk zone.
	var rf := minf(profile.left_reach_forward_m, profile.right_reach_forward_m)
	var z_pos := clampf(rf * 0.75 + get_target_distance_offset_m(), 0.30, 0.70)
	_home_l = profile.clear_desk_zone(Vector3(-HAND_X_M, -0.02, z_pos), false)
	_home_r = profile.clear_desk_zone(Vector3(HAND_X_M, -0.02, z_pos), false)
	_anchor_l = _home_l
	_anchor_r = _home_r
	_needs_rep_anchor = true
	if not _left_dial.is_empty():
		_set_node_world_pos(_left_dial["root"] as Node3D, _anchor_l)
		_face_player(_left_dial["root"] as Node3D)
	if not _right_dial.is_empty():
		_set_node_world_pos(_right_dial["root"] as Node3D, _anchor_r)
		_face_player(_right_dial["root"] as Node3D)

func _face_player(node: Node3D) -> void:
	if node != null and body_frame != null:
		node.rotation = Vector3(0.0, body_frame.get_godot_yaw_rad(), 0.0)

## Outward = thumb away from the body centre: right hand rolls +, left hand rolls -.
func _target_deg_for(hand: int) -> float:
	var outward := 1.0 if hand == ZenoEnums.Hand.RIGHT else -1.0
	return _target_sign * outward * preset.wrist_target_deg

func _uses_left() -> bool:
	return hand_mode != ZenoEnums.HandMode.RIGHT_ONLY

func _uses_right() -> bool:
	return hand_mode != ZenoEnums.HandMode.LEFT_ONLY

func get_practice_hand_position(hand: int, _phase: float) -> Vector3:
	return _anchor_l if hand == ZenoEnums.Hand.LEFT else _anchor_r

func get_practice_hand_roll(hand: int, phase: float) -> float:
	return get_practice_target_roll(hand) * practice_motion_progress(phase)

func get_practice_target_roll(hand: int) -> float:
	return _target_deg_for(hand)

func is_practice_wrist_locked(hand: int) -> bool:
	return _done_l if hand == ZenoEnums.Hand.LEFT else _done_r

func _on_start() -> void:
	_target_sign = 1.0
	_practice_hint_candidate = ""
	_practice_hint_elapsed_s = 0.0
	_reset_rep_state()
	_elapsed_s = 0.0
	_update_anchor_positions()
	if _uses_left() and not _spawn_fans(ZenoEnums.Hand.LEFT):
		_left_dial = create_dial_prop(0.13, DIAL_LEFT_COL)
		_set_node_world_pos(_left_dial["root"] as Node3D, _anchor_l)
		_face_player(_left_dial["root"] as Node3D)
	if _uses_right() and not _spawn_fans(ZenoEnums.Hand.RIGHT):
		_right_dial = create_dial_prop(0.13, DIAL_RIGHT_COL)
		_set_node_world_pos(_right_dial["root"] as Node3D, _anchor_r)
		_face_player(_right_dial["root"] as Node3D)
	_update_fans(_home_l, _home_r, 0.0, 0.0)
	_update_target_markers()
	status_hint = _get_practice_instruction() if practice_mode else ZenoEnums.get_exercise_cue(exercise_id)

func _spawn_fans(hand: int) -> bool:
	if arena_root == null:
		return false
	var col := DIAL_LEFT_COL if hand == ZenoEnums.Hand.LEFT else DIAL_RIGHT_COL
	var fan := TessenProp.new()
	if not fan.setup(col):
		fan.free()
		return false
	var ghost := TessenProp.new()
	ghost.setup(col, true)
	arena_root.add_child(ghost)
	arena_root.add_child(fan)
	var i := 0 if hand == ZenoEnums.Hand.LEFT else 1
	fans[i] = fan
	ghost_fans[i] = ghost
	return true

## Seek progress 0..1: 0 at the opposite marker, 1 on this rep's marker.
func _seek_progress(roll_deg: float, target_deg: float) -> float:
	var span := maxf(10.0, absf(target_deg) * 2.0)
	return clampf(1.0 - absf(roll_deg - target_deg) / span, 0.0, 1.0)

## Held fans follow the hands and the wrist roll; a locked hand's fan stays fully open on its
## target (glowing) no matter what that wrist does next.
## Fingers wrap the fan's pivot while the round runs.
func get_hand_pose_override() -> int:
	return HAND_POSE_GRIP

func _update_fans(left_spec: Vector3, right_spec: Vector3, left_roll: float, right_roll: float) -> void:
	var yaw := body_frame.get_godot_yaw_rad() if body_frame != null else 0.0
	for i in range(2):
		var fan := fans[i]
		if fan == null:
			continue
		var hand := ZenoEnums.Hand.LEFT if i == 0 else ZenoEnums.Hand.RIGHT
		var hand_spec := left_spec if i == 0 else right_spec
		var roll := left_roll if i == 0 else right_roll
		var done := _done_l if i == 0 else _done_r
		var hold := _hold_l if i == 0 else _hold_r
		var target := _target_deg_for(hand)
		var wp := body_frame.to_godot_world(hand_spec) if body_frame != null else hand_spec
		var grip = get_hand_grip_world(hand)
		var held := grip is Transform3D
		if held:
			wp = (grip as Transform3D).origin
		fan.place(wp, yaw)
		var ghost := ghost_fans[i]
		if ghost != null:
			ghost.place(wp, yaw)
			ghost.set_roll_deg(target)
			ghost.visible = not done
			ghost.set_glow(hold / HOLD_REQUIRED_S)
		if done:
			if held:
				fan.place_in_grip(grip, target - roll)
				fan.roll_deg = target
			else:
				fan.set_roll_deg(target)
			fan.set_open_deg(TessenProp.OPEN_MAX_DEG)
			fan.set_glow(1.0)
		else:
			if held:
				fan.place_in_grip(grip)
				fan.roll_deg = roll
			else:
				fan.set_roll_deg(roll)
			var seek := _seek_progress(roll, target)
			fan.set_open_deg(lerpf(TessenProp.OPEN_MIN_DEG, TessenProp.OPEN_MAX_DEG * FAN_SEEK_OPEN_MAX, seek))
			fan.set_glow(0.35 * hold / HOLD_REQUIRED_S)

func is_hand_locked(hand: int) -> bool:
	return _done_l if hand == ZenoEnums.Hand.LEFT else _done_r

func _reset_rep_state() -> void:
	_hold_l = 0.0
	_hold_r = 0.0
	_done_l = false
	_done_r = false
	_needs_rep_anchor = true

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_update_anchor_positions()

func _update_target_markers() -> void:
	# Dial faces the player: rotation.z = -deg turns clockwise as seen from the seat.
	if not _left_dial.is_empty():
		(_left_dial["target"] as Node3D).rotation.z = deg_to_rad(-_target_deg_for(ZenoEnums.Hand.LEFT))
	if not _right_dial.is_empty():
		(_right_dial["target"] as Node3D).rotation.z = deg_to_rad(-_target_deg_for(ZenoEnums.Hand.RIGHT))
	_tint_marker(_left_dial, false)
	_tint_marker(_right_dial, false)

func _tint_marker(dial: Dictionary, done: bool) -> void:
	if dial.is_empty():
		return
	var pivot := dial["target"] as Node3D
	if pivot == null or pivot.get_child_count() == 0:
		return
	var mi := pivot.get_child(0) as MeshInstance3D
	if mi != null and mi.material_override is StandardMaterial3D:
		var m := mi.material_override as StandardMaterial3D
		var c := MARKER_DONE if done else MARKER_GOLD
		m.albedo_color = Color(c.r, c.g, c.b, m.albedo_color.a)
		m.emission = c

## Marker swells while that hand holds on it, so each wrist sees its own progress.
func _scale_marker(dial: Dictionary, ratio: float) -> void:
	if dial.is_empty():
		return
	var pivot := dial["target"] as Node3D
	if pivot != null and pivot.get_child_count() > 0:
		(pivot.get_child(0) as Node3D).scale = Vector3.ONE * lerpf(1.0, 1.7, clampf(ratio, 0.0, 1.0))

## Hold timer for one hand; returns [new_hold, done, in_zone, angle_reached].
func _step_hand(hand_pos: Vector3, rep_anchor: Vector3, home: Vector3, roll_deg: float, target_deg: float, hold: float, done: bool, dt: float) -> Array:
	var ev := MechanicsMath.wrist_twist_evaluate(hand_pos, rep_anchor, roll_deg, target_deg, REP_ZONE_RADIUS_M, ANGLE_TOL_DEG)
	var in_zone := bool(ev["in_zone"]) and hand_pos.distance_to(home) <= HOME_ZONE_RADIUS_M
	var angle_reached := in_zone and bool(ev["angle_reached"])
	if done:
		return [hold, true, in_zone, angle_reached]
	if angle_reached:
		hold += dt
	else:
		# Drain slowly: a one-frame tracking wobble at the marker must not wipe the hold.
		hold = maxf(0.0, hold - dt * 0.25)
	return [hold, hold >= HOLD_REQUIRED_S, in_zone, angle_reached]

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
	left_roll_deg: float,
	right_roll_deg: float
) -> void:
	if is_exercise_completed():
		status_hint = ZenoI18n.pick("Wrists done! Shake them out gently", "Pergelangan selesai! Goyangkan pelan")
		return
	_elapsed_s += dt

	# Re-anchor at the start of every rep to wherever the hands comfortably are right now.
	if _needs_rep_anchor:
		_needs_rep_anchor = false
		_rep_anchor_l = curr_left_local_spec if curr_left_local_spec.distance_to(_home_l) <= HOME_ZONE_RADIUS_M else _home_l
		_rep_anchor_r = curr_right_local_spec if curr_right_local_spec.distance_to(_home_r) <= HOME_ZONE_RADIUS_M else _home_r

	var drift := ANCHOR_DRIFT_RATE_MPS * dt
	_rep_anchor_l = _rep_anchor_l.move_toward(curr_left_local_spec, drift)
	_rep_anchor_r = _rep_anchor_r.move_toward(curr_right_local_spec, drift)

	# Dials glide toward the rep anchors so the visual matches where the forearms are.
	var follow := clampf(dt * DIAL_FOLLOW_RATE, 0.0, 1.0)
	_anchor_l = _anchor_l.lerp(_rep_anchor_l, follow)
	_anchor_r = _anchor_r.lerp(_rep_anchor_r, follow)
	if not _left_dial.is_empty():
		_set_node_world_pos(_left_dial["root"] as Node3D, _anchor_l)
		(_left_dial["needle"] as Node3D).rotation.z = deg_to_rad(-left_roll_deg)
	if not _right_dial.is_empty():
		_set_node_world_pos(_right_dial["root"] as Node3D, _anchor_r)
		(_right_dial["needle"] as Node3D).rotation.z = deg_to_rad(-right_roll_deg)

	var left_in_zone := true
	var right_in_zone := true
	var left_angle_reached := false
	var right_angle_reached := false
	if _uses_left():
		var sl := _step_hand(curr_left_local_spec, _rep_anchor_l, _home_l, left_roll_deg, _target_deg_for(ZenoEnums.Hand.LEFT), _hold_l, _done_l, dt)
		_hold_l = sl[0]
		_scale_marker(_left_dial, 1.0 if _done_l else _hold_l / HOLD_REQUIRED_S)
		if bool(sl[1]) and not _done_l:
			_done_l = true
			_tint_marker(_left_dial, true)
			_on_hand_locked(ZenoEnums.Hand.LEFT)
		elif not _done_l:
			left_in_zone = bool(sl[2])
			left_angle_reached = bool(sl[3])
	if _uses_right():
		var sr := _step_hand(curr_right_local_spec, _rep_anchor_r, _home_r, right_roll_deg, _target_deg_for(ZenoEnums.Hand.RIGHT), _hold_r, _done_r, dt)
		_hold_r = sr[0]
		_scale_marker(_right_dial, 1.0 if _done_r else _hold_r / HOLD_REQUIRED_S)
		if bool(sr[1]) and not _done_r:
			_done_r = true
			_tint_marker(_right_dial, true)
			_on_hand_locked(ZenoEnums.Hand.RIGHT)
		elif not _done_r:
			right_in_zone = bool(sr[2])
			right_angle_reached = bool(sr[3])
	_update_fans(curr_left_local_spec, curr_right_local_spec, left_roll_deg, right_roll_deg)

	var all_done := (_done_l or not _uses_left()) and (_done_r or not _uses_right())
	if all_done:
		_complete_twist()
		_update_fans(curr_left_local_spec, curr_right_local_spec, left_roll_deg, right_roll_deg)
		return

	if practice_mode:
		var left_correction := _classify_practice_turn(ZenoEnums.Hand.LEFT, left_roll_deg, left_in_zone, left_angle_reached) \
			if _uses_left() and not _done_l else PracticeCorrection.NONE
		var right_correction := _classify_practice_turn(ZenoEnums.Hand.RIGHT, right_roll_deg, right_in_zone, right_angle_reached) \
			if _uses_right() and not _done_r else PracticeCorrection.NONE
		var side := ZenoEnums.Hand.RIGHT if right_correction > left_correction else ZenoEnums.Hand.LEFT
		_update_practice_hint(_get_wrist_correction(side, maxi(left_correction, right_correction)), dt)
		return

	if not (left_in_zone and right_in_zone):
		status_hint = ZenoI18n.pick("Keep forearms steady — rotate only the wrists", "Jaga lengan bawah tetap diam — putar pergelangan saja")
		return

	var best_hold := 0.0
	if _uses_left() and not _done_l:
		best_hold = maxf(best_hold, _hold_l)
	if _uses_right() and not _done_r:
		best_hold = maxf(best_hold, _hold_r)
	var one_locked := _uses_left() and _uses_right() and (_done_l != _done_r)
	if best_hold > 0.0:
		status_hint = ZenoI18n.pick("Hold steady... %.0f%%", "Tahan sebentar... %.0f%%") % clampf(best_hold / HOLD_REQUIRED_S * 100.0, 0.0, 100.0)
	elif one_locked:
		var lbl := ZenoI18n.pick("right", "kanan") if _done_l else ZenoI18n.pick("left", "kiri")
		status_hint = ZenoI18n.pick("Nice, that fan is locked: relax it and turn the %s wrist", "Bagus, kipas itu terkunci: santaikan, sekarang putar pergelangan %s") % lbl
	elif _target_sign > 0.0:
		status_hint = ZenoI18n.pick("Turn both thumbs outward to the gold marker", "Putar kedua jempol ke luar sampai tanda emas")
	else:
		status_hint = ZenoI18n.pick("Turn both thumbs inward to the gold marker", "Putar kedua jempol ke dalam sampai tanda emas")

func _get_practice_instruction() -> String:
	return ZenoI18n.pick("Keep your forearm still and turn your wrist along the arrow.", "Jaga lengan bawah tetap diam dan putar pergelangan mengikuti panah.")

func _classify_practice_turn(hand: int, roll_deg: float, in_zone: bool, angle_reached: bool) -> int:
	if not in_zone:
		return PracticeCorrection.RETURN_TO_ARROW
	if angle_reached:
		return PracticeCorrection.NONE
	var target := _target_deg_for(hand)
	var progress := wrapf(roll_deg, -180.0, 180.0) * signf(target)
	if progress < -PRACTICE_TURN_STARTED_DEG:
		return PracticeCorrection.REVERSE
	if progress > absf(target):
		return PracticeCorrection.EASE_BACK
	if progress > PRACTICE_TURN_STARTED_DEG:
		return PracticeCorrection.FARTHER
	return PracticeCorrection.NONE

func _get_wrist_correction(hand: int, correction: int) -> String:
	var side := ZenoI18n.pick("left", "kiri") if hand == ZenoEnums.Hand.LEFT else ZenoI18n.pick("right", "kanan")
	match correction:
		PracticeCorrection.RETURN_TO_ARROW:
			return ZenoI18n.pick("Bring your %s hand back to the arrow.", "Bawa kembali tangan %s ke panah.") % side
		PracticeCorrection.REVERSE:
			return ZenoI18n.pick("Turn your %s thumb the other way.", "Putar jempol %s ke arah sebaliknya.") % side
		PracticeCorrection.EASE_BACK:
			return ZenoI18n.pick("Ease your %s wrist back to the arrow.", "Putar balik pergelangan %s pelan ke arah panah.") % side
		PracticeCorrection.FARTHER:
			return ZenoI18n.pick("Turn your %s thumb a little farther along the arrow.", "Putar jempol %s sedikit lagi mengikuti panah.") % side
	return ""

func _update_practice_hint(correction: String, dt: float) -> void:
	var next_hint := correction if not correction.is_empty() else _get_practice_instruction()
	if correction.is_empty() and _uses_left() and _uses_right() and (_done_l != _done_r):
		var side := ZenoI18n.pick("right", "kanan") if _done_l else ZenoI18n.pick("left", "kiri")
		next_hint = ZenoI18n.pick("Now follow the arrow with your %s wrist.", "Sekarang ikuti panah dengan pergelangan %s.") % side
	if next_hint != _practice_hint_candidate:
		_practice_hint_candidate = next_hint
		_practice_hint_elapsed_s = 0.0
	_practice_hint_elapsed_s += dt
	if _practice_hint_elapsed_s >= PRACTICE_HINT_SETTLE_S:
		status_hint = next_hint

func _on_hand_locked(hand: int) -> void:
	_play_haptic("play_haptic_light_touch", hand)
	if fans[0 if hand == ZenoEnums.Hand.LEFT else 1] != null:
		_play_sfx(FAN_SNAP_SFX)
		fan_snaps += 1

func _complete_twist() -> void:
	var res := _record_hit_and_notify(ZenoEnums.Hand.RIGHT, _elapsed_s, 3.0, false)
	if _uses_left():
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT)
	if _uses_right():
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
	status_hint = _format_hit_status(ZenoI18n.pick("Clean wrist rotation!", "Putaran rapi!"), res)
	_count_rep()
	_target_sign *= -1.0
	_reset_rep_state()
	_elapsed_s = 0.0
	_update_target_markers()

func simulate_auto_action() -> void:
	_elapsed_s = 0.5
	_complete_twist()

func clear_arena() -> void:
	for arr in [fans, ghost_fans]:
		for i in range(2):
			if arr[i] != null:
				_retire_node(arr[i])
			arr[i] = null
	super.clear_arena()
