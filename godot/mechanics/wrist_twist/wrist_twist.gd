class_name WristTwistMechanic
extends MechanicBase

## Wrist Twist (Anti-RSI Forearm Steady + Controlled Wrist Rotation).
## Dual dials face the player and track gimbal-free forearm roll (thumb-up = 0 deg,
## Platform -> ZenoGeometry.compute_twist_roll_deg). Rotation is MIRRORED: both thumbs
## turn outward together, then inward together, like a natural forearm roll.
## Forearm-steady check is relative to where each hand was when the rep started (dials glide
## to follow the hands), so slow fatigue drift never blocks a correct rotation, while swinging
## the whole arm during a rep (> REP_ZONE_RADIUS_M) is still rejected. Each hand latches its
## own 0.30 s hold, so the two wrists do not have to hit the marker on the exact same frame.

const DIAL_LEFT_COL := Color(0.32, 0.85, 0.72)
const DIAL_RIGHT_COL := Color(0.95, 0.68, 0.28)
const MARKER_GOLD := Color(0.96, 0.82, 0.36)
const MARKER_DONE := Color(0.45, 0.95, 0.62)
const HOLD_REQUIRED_S: float = 0.25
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

var _left_dial: Dictionary = {}
var _right_dial: Dictionary = {}
var _anchor_l: Vector3 = Vector3(-0.22, -0.02, 0.42)
var _anchor_r: Vector3 = Vector3(0.22, -0.02, 0.42)
var _home_l: Vector3 = Vector3(-0.22, -0.02, 0.42)
var _home_r: Vector3 = Vector3(0.22, -0.02, 0.42)
var _rep_anchor_l: Vector3 = Vector3(-0.22, -0.02, 0.42)
var _rep_anchor_r: Vector3 = Vector3(0.22, -0.02, 0.42)
var _needs_rep_anchor: bool = true
var _target_sign: float = 1.0
var _hold_l: float = 0.0
var _hold_r: float = 0.0
var _done_l: bool = false
var _done_r: bool = false
var _elapsed_s: float = 0.0

func _update_anchor_positions() -> void:
	var z_pos := clampf(0.46 + get_target_distance_offset_m(), 0.34, 0.70)
	_home_l = Vector3(-0.22, -0.02, z_pos)
	_home_r = Vector3(0.22, -0.02, z_pos)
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

func _on_start() -> void:
	_target_sign = 1.0
	_reset_rep_state()
	_elapsed_s = 0.0
	_update_anchor_positions()
	if _uses_left():
		_left_dial = create_dial_prop(0.13, DIAL_LEFT_COL)
		_set_node_world_pos(_left_dial["root"] as Node3D, _anchor_l)
		_face_player(_left_dial["root"] as Node3D)
	if _uses_right():
		_right_dial = create_dial_prop(0.13, DIAL_RIGHT_COL)
		_set_node_world_pos(_right_dial["root"] as Node3D, _anchor_r)
		_face_player(_right_dial["root"] as Node3D)
	_update_target_markers()
	status_hint = ZenoEnums.get_exercise_cue(exercise_id)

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

## Hold timer for one hand; returns [new_hold, done, in_zone].
func _step_hand(hand_pos: Vector3, rep_anchor: Vector3, home: Vector3, roll_deg: float, target_deg: float, hold: float, done: bool, dt: float) -> Array:
	var ev := MechanicsMath.wrist_twist_evaluate(hand_pos, rep_anchor, roll_deg, target_deg, REP_ZONE_RADIUS_M, ANGLE_TOL_DEG)
	var in_zone := bool(ev["in_zone"]) and hand_pos.distance_to(home) <= HOME_ZONE_RADIUS_M
	if done:
		return [hold, true, in_zone]
	if in_zone and bool(ev["angle_reached"]):
		hold += dt
	else:
		# Drain slowly: a one-frame tracking wobble at the marker must not wipe the hold.
		hold = maxf(0.0, hold - dt * 0.25)
	return [hold, hold >= HOLD_REQUIRED_S, in_zone]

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

	var zone_ok := true
	if _uses_left():
		var sl := _step_hand(curr_left_local_spec, _rep_anchor_l, _home_l, left_roll_deg, _target_deg_for(ZenoEnums.Hand.LEFT), _hold_l, _done_l, dt)
		_hold_l = sl[0]
		_scale_marker(_left_dial, 1.0 if _done_l else _hold_l / HOLD_REQUIRED_S)
		if bool(sl[1]) and not _done_l:
			_done_l = true
			_tint_marker(_left_dial, true)
			_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT)
		zone_ok = zone_ok and bool(sl[2])
	if _uses_right():
		var sr := _step_hand(curr_right_local_spec, _rep_anchor_r, _home_r, right_roll_deg, _target_deg_for(ZenoEnums.Hand.RIGHT), _hold_r, _done_r, dt)
		_hold_r = sr[0]
		_scale_marker(_right_dial, 1.0 if _done_r else _hold_r / HOLD_REQUIRED_S)
		if bool(sr[1]) and not _done_r:
			_done_r = true
			_tint_marker(_right_dial, true)
			_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
		zone_ok = zone_ok and bool(sr[2])

	var all_done := (_done_l or not _uses_left()) and (_done_r or not _uses_right())
	if all_done:
		_complete_twist()
		return

	if not zone_ok:
		status_hint = ZenoI18n.pick("Keep forearms steady — rotate only the wrists", "Jaga lengan bawah tetap diam — putar pergelangan saja")
		return

	var best_hold := 0.0
	if _uses_left() and not _done_l:
		best_hold = maxf(best_hold, _hold_l)
	if _uses_right() and not _done_r:
		best_hold = maxf(best_hold, _hold_r)
	if best_hold > 0.0:
		status_hint = ZenoI18n.pick("Hold steady... %.0f%%", "Tahan sebentar... %.0f%%") % clampf(best_hold / HOLD_REQUIRED_S * 100.0, 0.0, 100.0)
	elif _target_sign > 0.0:
		status_hint = ZenoI18n.pick("Turn both thumbs outward to the gold marker", "Putar kedua jempol ke luar sampai tanda emas")
	else:
		status_hint = ZenoI18n.pick("Turn both thumbs inward to the gold marker", "Putar kedua jempol ke dalam sampai tanda emas")

func _complete_twist() -> void:
	var res := _record_hit_and_notify(ZenoEnums.Hand.RIGHT, _elapsed_s, 3.0, false)
	if _uses_left():
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT)
	if _uses_right():
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
	status_hint = ZenoI18n.pick("Clean wrist rotation! +%d", "Putaran rapi! +%d") % int(res["combo_points"])
	_count_rep()
	_target_sign *= -1.0
	_reset_rep_state()
	_elapsed_s = 0.0
	_update_target_markers()

func simulate_auto_action() -> void:
	_elapsed_s = 0.5
	_complete_twist()
