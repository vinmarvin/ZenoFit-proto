class_name BoardSmashMechanic
extends MechanicBase

## Board Smash (Seated Karate Board Break: Front Chop/Punch, Side Hook, High Uppercut).
## Bare-hand strikes (palm -> knuckle segment, ZenoGeometry.HAND_STRIKE_REACH_M) break
## KarateBoard.glb boards tinted in the matching hand color. No batons, no arrow markers.

const MINT_LEFT := Color(0.32, 0.85, 0.72)
const AMBER_RIGHT := Color(0.95, 0.68, 0.28)
const HIT_THRESHOLD_Z_MIN: float = 0.10

var _active_board: KarateBoardProp = null
var _active_hand: int = ZenoEnums.Hand.LEFT
var _pattern: String = "front"
var _slash_dir: String = "down"
var _spawn_pos_spec: Vector3 = Vector3.ZERO
var _hit_pos_spec: Vector3 = Vector3.ZERO
var _curr_pos_spec: Vector3 = Vector3.ZERO
var _speed_mps: float = 0.95
var _elapsed_s: float = 0.0
var _lifetime_s: float = 2.0
var _beat_timer_s: float = 0.20
var _spawn_count: int = 0
var _rng := RandomNumberGenerator.new()
var _prev_hit_pos_spec: Vector3 = Vector3(0.0, -10.0, 0.0)
var _same_pattern_run: int = 0
## Minimum distance between consecutive boards so the next one is never in nearly the same spot.
const MIN_SPAWN_SEPARATION_M: float = 0.12
## Each hand's boards stay on that hand's own side of the body midline (left hand -> x <= -0.05,
## right hand -> x >= +0.05), so the hand colour always means "this side, this hand".
const SIDE_MIDLINE_GAP_M: float = 0.05
const SIDE_OUTER_LIMIT_M: float = 0.32
## Strike heights stay in a comfortable mid band around the lower chest (chest-local Y): never
## overhead, and never so low that a punch follows through into the desk.
const STRIKE_Y_MIN_M: float = -0.02
const STRIKE_Y_MAX_M: float = 0.18

func has_pending_interaction() -> bool:
	return _active_board != null

func _clamp_to_hand_side(x: float, side_sign: float) -> float:
	return side_sign * clampf(x * side_sign, SIDE_MIDLINE_GAP_M, SIDE_OUTER_LIMIT_M)

func uses_hand_strike() -> bool:
	return true

func _on_start() -> void:
	_beat_timer_s = 0.20
	_spawn_count = 0
	_rng.randomize()
	_prev_hit_pos_spec = Vector3(0.0, -10.0, 0.0)
	_same_pattern_run = 0
	status_hint = ZenoEnums.get_exercise_cue(exercise_id)

func update_mechanic(
	dt: float,
	_head_local_spec: Vector3,
	_head_fwd_local_spec: Vector3,
	_head_speed_deg_s: float,
	prev_left_local_spec: Vector3,
	curr_left_local_spec: Vector3,
	left_speed_mps: float,
	prev_right_local_spec: Vector3,
	curr_right_local_spec: Vector3,
	right_speed_mps: float,
	_left_roll_deg: float,
	_right_roll_deg: float
) -> void:
	if _active_board == null:
		if _winding_down:
			status_hint = ZenoI18n.pick("Time! Nice work — relax your arms", "Waktu habis! Bagus — rilekskan lengan")
			return
		_beat_timer_s -= dt
		if _beat_timer_s <= 0.0:
			_spawn_board()
		return

	_elapsed_s += dt
	var prev_board_pos := _curr_pos_spec
	_curr_pos_spec.z -= _speed_mps * dt
	# Boards glide in from an offset launch point and settle onto their strike spot (less predictable).
	var travel := maxf(0.001, _spawn_pos_spec.z - _hit_pos_spec.z)
	var t_arrive := clampf((_spawn_pos_spec.z - _curr_pos_spec.z) / travel, 0.0, 1.0)
	var ease_t := 1.0 - pow(1.0 - t_arrive, 2.0)
	_curr_pos_spec.x = lerpf(_spawn_pos_spec.x, _hit_pos_spec.x, ease_t)
	_curr_pos_spec.y = lerpf(_spawn_pos_spec.y, _hit_pos_spec.y, ease_t)
	var board_step := _curr_pos_spec - prev_board_pos
	_set_node_world_pos(_active_board, _curr_pos_spec)

	var l_prev_tip := prev_left_tip_spec if has_strike_kinematics else (prev_left_local_spec + Vector3(0.0, 0.0, ZenoGeometry.HAND_STRIKE_REACH_M))
	var l_curr_tip := curr_left_tip_spec if has_strike_kinematics else (curr_left_local_spec + Vector3(0.0, 0.0, ZenoGeometry.HAND_STRIKE_REACH_M))
	var l_tip_spd := left_tip_speed_mps if has_strike_kinematics else left_speed_mps
	var r_prev_tip := prev_right_tip_spec if has_strike_kinematics else (prev_right_local_spec + Vector3(0.0, 0.0, ZenoGeometry.HAND_STRIKE_REACH_M))
	var r_curr_tip := curr_right_tip_spec if has_strike_kinematics else (curr_right_local_spec + Vector3(0.0, 0.0, ZenoGeometry.HAND_STRIKE_REACH_M))
	var r_tip_spd := right_tip_speed_mps if has_strike_kinematics else right_speed_mps

	var req_hand := ZenoEnums.TargetHand.LEFT if _active_hand == ZenoEnums.Hand.LEFT else ZenoEnums.TargetHand.RIGHT
	var hit_radius := get_effective_hit_radius(maxf(0.16, preset.target_radius_m + 0.06))
	var hit_l := ZenoGeometry.check_valid_strike_hit(
		ZenoEnums.Hand.LEFT, profile.left_enabled, hand_mode, req_hand,
		_curr_pos_spec, hit_radius,
		prev_left_local_spec + board_step, l_prev_tip + board_step,
		curr_left_local_spec, l_curr_tip,
		ZenoGeometry.HAND_STRIKE_RADIUS_M
	)
	var hit_r := ZenoGeometry.check_valid_strike_hit(
		ZenoEnums.Hand.RIGHT, profile.right_enabled, hand_mode, req_hand,
		_curr_pos_spec, hit_radius,
		prev_right_local_spec + board_step, r_prev_tip + board_step,
		curr_right_local_spec, r_curr_tip,
		ZenoGeometry.HAND_STRIKE_RADIUS_M
	)

	if hit_l or hit_r:
		var used_hand := ZenoEnums.Hand.LEFT if hit_l else ZenoEnums.Hand.RIGHT
		var tip_curr := l_curr_tip if hit_l else r_curr_tip
		var tip_prev := l_prev_tip if hit_l else r_prev_tip
		var hand_curr := curr_left_local_spec if hit_l else curr_right_local_spec
		var eff_speed := maxf(left_speed_mps if hit_l else right_speed_mps, l_tip_spd if hit_l else r_tip_spd)
		var swing_vec := tip_curr - tip_prev
		var y_check := maxf(hand_curr.y, tip_curr.y)
		if _pattern == "uppercut" and swing_vec.y > 0.01:
			y_check = maxf(y_check, 0.03)
		var strike_pos := Vector3(tip_curr.x, y_check, maxf(hand_curr.z, tip_curr.z))
		if not MechanicsMath.board_smash_is_valid_strike(strike_pos, eff_speed, _pattern, 0.16, 0.18):
			status_hint = ZenoI18n.pick(
				"Drive upward through the high board",
				"Dorong ke atas menembus papan tinggi"
			) if _pattern == "uppercut" else ZenoI18n.pick(
				"Strike crisply through the board",
				"Pukul tegas menembus papan"
			)
		else:
			var is_solid := MechanicsMath.board_smash_is_solid_hit(eff_speed, 0.45) or (eff_speed >= 0.28 and MechanicsMath.board_smash_slash_alignment_ok(swing_vec, _pattern, used_hand))
			_strike_board(used_hand, is_solid)
			return

	if _curr_pos_spec.z <= HIT_THRESHOLD_Z_MIN or _elapsed_s >= _lifetime_s:
		_record_miss_and_notify()
		_tempo().record_target_outcome(false)
		status_hint = ZenoI18n.pick("Stay on beat and reach smoothly", "Ikuti ketukan dan ayunkan dengan halus")
		_retire_node(_active_board)
		_active_board = null
		_beat_timer_s = maxf(0.18, _tempo().get_current_interval_seconds() * 0.28)

func _spawn_board() -> void:
	_active_hand = pick_hand_for_spawn(_spawn_count)
	_spawn_count += 1

	if preset.tier == ZenoEnums.DifficultyTier.GENTLE:
		_pattern = "front"
	else:
		# Weighted random mix (front 50% / hook 25% / uppercut 25%), never 3 of a kind in a row.
		var prev_pattern := _pattern
		var roll := _rng.randf()
		_pattern = "front" if roll < 0.5 else ("hook" if roll < 0.75 else "uppercut")
		_same_pattern_run = (_same_pattern_run + 1) if _pattern == prev_pattern else 1
		if _same_pattern_run >= 3:
			_pattern = "hook" if prev_pattern == "front" else "front"
			_same_pattern_run = 1

	var rf := profile.get_reach_forward_m(_active_hand)
	var params := MechanicsMath.board_smash_params(rf, preset.reach_factor_k, 1.45, 1.0)
	_speed_mps = float(params["v_a"])
	var z_hit := clampf(float(params["z_hit"]) + get_target_distance_offset_m(), 0.24, 0.72)
	var side_sign := -1.0 if _active_hand == ZenoEnums.Hand.LEFT else 1.0

	# Randomised strike spot per pattern: low/high and inside/outside, so the player has to move.
	var spread := 0.6 if preset.tier == ZenoEnums.DifficultyTier.GENTLE else 1.0
	var target_x := 0.0
	var target_y := 0.0
	for _attempt in range(6):
		if _pattern == "hook":
			target_x = side_sign * _rng.randf_range(0.16, lerpf(0.20, 0.30, spread))
			target_y = _rng.randf_range(0.0, lerpf(0.08, 0.14, spread))
		elif _pattern == "uppercut":
			target_x = side_sign * _rng.randf_range(0.07, lerpf(0.12, 0.20, spread))
			target_y = _rng.randf_range(0.08, lerpf(0.12, STRIKE_Y_MAX_M, spread))
		else:
			target_x = side_sign * _rng.randf_range(0.07, lerpf(0.16, 0.26, spread))
			target_y = _rng.randf_range(lerpf(0.02, STRIKE_Y_MIN_M, spread), lerpf(0.10, 0.16, spread))
		target_x = _clamp_to_hand_side(target_x, side_sign)
		target_y = clampf(target_y, STRIKE_Y_MIN_M, STRIKE_Y_MAX_M)
		if Vector2(target_x, target_y).distance_to(Vector2(_prev_hit_pos_spec.x, _prev_hit_pos_spec.y)) >= MIN_SPAWN_SEPARATION_M:
			break
	z_hit = clampf(z_hit + _rng.randf_range(-0.05, 0.05) * spread, 0.24, 0.72)
	var local_rot_deg := Vector3.ZERO
	if _pattern == "hook":
		z_hit = maxf(0.26, z_hit * 0.88)
		local_rot_deg = Vector3(0.0, -side_sign * 26.0, 0.0)
		_slash_dir = "right" if _active_hand == ZenoEnums.Hand.LEFT else "left"
		status_hint = ZenoI18n.pick("Hook inward through the angled board", "Pukul hook ke dalam menembus papan miring")
	elif _pattern == "uppercut":
		z_hit = maxf(0.26, z_hit * 0.88)
		local_rot_deg = Vector3(18.0, 0.0, 0.0)
		_slash_dir = "up"
		status_hint = ZenoI18n.pick("Uppercut up through the high board", "Uppercut ke atas menembus papan tinggi")
	else:
		_slash_dir = "any" if (_spawn_count % 2 == 1) else "down"
		status_hint = ZenoI18n.pick("Strike the board matching your hand color", "Pukul papan yang sewarna dengan tanganmu")

	var candidate := Vector3(target_x, target_y, z_hit)
	var resolved := profile.resolve_obstacle_free_position(candidate, preset.target_radius_m)
	_hit_pos_spec = resolved["position"]
	# Obstacle avoidance may rotate the spot sideways: keep it on the hand's side and mid height.
	_hit_pos_spec.x = _clamp_to_hand_side(_hit_pos_spec.x, side_sign)
	_hit_pos_spec.y = clampf(_hit_pos_spec.y, STRIKE_Y_MIN_M, STRIKE_Y_MAX_M)
	var spawn_z := maxf(float(params["z0"]), _hit_pos_spec.z + 0.55)
	_prev_hit_pos_spec = _hit_pos_spec
	var launch_x := _clamp_to_hand_side(_hit_pos_spec.x + _rng.randf_range(-0.18, 0.18) * spread, side_sign)
	var launch_y := clampf(_hit_pos_spec.y + _rng.randf_range(-0.08, 0.10) * spread, STRIKE_Y_MIN_M, STRIKE_Y_MAX_M + 0.08)
	_spawn_pos_spec = Vector3(launch_x, launch_y, spawn_z)
	_curr_pos_spec = _spawn_pos_spec
	_elapsed_s = 0.0
	_lifetime_s = ZenoScoring.compute_lifetime_seconds(preset.target_lifetime_beats, _tempo().current_bpm)

	var col := MINT_LEFT if _active_hand == ZenoEnums.Hand.LEFT else AMBER_RIGHT
	var board := KarateBoardProp.new()
	board.setup_board(col, "none")
	if arena_root != null:
		arena_root.add_child(board)
	_set_node_world_pos(board, _curr_pos_spec)
	_set_node_world_rot(board, Vector3(
		deg_to_rad(local_rot_deg.x),
		body_frame.get_godot_yaw_rad() + deg_to_rad(local_rot_deg.y),
		deg_to_rad(local_rot_deg.z)
	))
	_active_board = board

func _strike_board(hand: int, is_solid: bool) -> void:
	var res := _record_hit_and_notify(hand, _elapsed_s, _lifetime_s, is_solid)
	_tempo().record_target_outcome(true)
	_play_haptic("play_haptic_solid_strike" if is_solid else "play_haptic_light_strike", hand)
	var break_lbl := ZenoI18n.pick("Solid Break!", "Patahan Kuat!") if is_solid else ZenoI18n.pick("Clean Break!", "Patahan Rapi!")
	status_hint = "%s +%d" % [break_lbl, int(res["combo_points"])]
	if _active_board != null:
		_active_board.trigger_break()
		if not _active_board.is_inside_tree():
			_retire_node(_active_board)
		_active_board = null
	_beat_timer_s = maxf(0.18, _tempo().get_current_interval_seconds() * 0.25)

func simulate_auto_action() -> void:
	if _active_board == null:
		_spawn_board()
	_elapsed_s = 0.35
	_strike_board(_active_hand, true)
