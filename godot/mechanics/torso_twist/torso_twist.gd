class_name TorsoTwistMechanic
extends MechanicBase

## Torso Twist (Seated Spinal Twist on Standard Chair — Level B).
## Requires keeping hands inside chest guard (<= 0.32 m) AND turning head + chest together
## to shatter side KarateBoard.glb targets at ±35..50 deg.

const GUARD_RING_COL := Color(0.32, 0.85, 0.72)
const BOARD_ACCENT_COL := Color(0.95, 0.68, 0.28)
const TWIST_K_BONUS: float = 0.20
const TWIST_MIN_DEG_GENTLE: float = 32.0
const TWIST_MIN_DEG_STANDARD: float = 42.0
const TWIST_MIN_DEG_ACTIVE: float = 48.0
const TWIST_MAX_DEG: float = 60.0
const BOARD_DISTANCE_M: float = 1.35
const AIM_TOL_DEG: float = 10.0

var _target_board: KarateBoardProp = null
var _guard_ring: Node3D = null
var _aim_beam: MeshInstance3D = null
var _target_yaw_deg: float = 35.0
var _lock_timer_s: float = 0.0
var _spawn_idx: int = 0
var _elapsed_s: float = 0.0

func get_practice_hand_position(hand: int, phase: float) -> Vector3:
	var turn := deg_to_rad(_target_yaw_deg) * practice_motion_progress(phase)
	var side := -1.0 if hand == ZenoEnums.Hand.LEFT else 1.0
	var lateral := side * 0.045 if hand_mode == ZenoEnums.HandMode.BOTH_HANDS else 0.0
	return Vector3(0.21 * sin(turn) + lateral * cos(turn), 0.03, 0.21 * cos(turn) - lateral * sin(turn))

func get_practice_gaze_target() -> Vector3:
	var yaw := deg_to_rad(_target_yaw_deg)
	return Vector3(1.4 * sin(yaw), 0.26, 1.4 * cos(yaw))

func _on_start() -> void:
	_spawn_idx = 0
	_guard_ring = create_glow_ring(0.16, 0.012, GUARD_RING_COL, 0.45)
	_set_node_world_pos(_guard_ring, Vector3(0.0, 0.0, 0.22))
	_aim_beam = create_aim_beam(GUARD_RING_COL)
	_spawn_side_board()
	status_hint = ZenoEnums.get_exercise_cue(exercise_id)

func update_mechanic(
	dt: float,
	_head_local_spec: Vector3,
	head_fwd_local_spec: Vector3,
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
	if is_exercise_completed():
		status_hint = ZenoI18n.pick("Twists done! Face forward and breathe", "Putaran selesai! Hadap depan dan bernapas")
		return
	if _target_board == null:
		_spawn_side_board()
		return

	_elapsed_s += dt
	var eval := MechanicsMath.torso_twist_evaluate(
		curr_left_local_spec, curr_right_local_spec, head_fwd_local_spec,
		_target_yaw_deg, 0.32, AIM_TOL_DEG, 22.0, hand_mode
	)

	var aim_yaw_deg := float(eval["aim_yaw_deg"])
	if _aim_beam != null:
		var beam_len := 1.15
		var rad := deg_to_rad(aim_yaw_deg)
		var mid_spec := Vector3(sin(rad) * (beam_len * 0.5), 0.02, cos(rad) * (beam_len * 0.5))
		_set_node_world_pos(_aim_beam, mid_spec)
		_set_node_world_rot(_aim_beam, Vector3(deg_to_rad(90.0), body_frame.get_godot_yaw_rad() + SpecSpace.yaw_deg_to_godot_rad(aim_yaw_deg), 0.0))

	if not bool(eval["hands_in_guard"]):
		_lock_timer_s = maxf(0.0, _lock_timer_s - dt * 0.5)
		status_hint = ZenoI18n.pick("Bring your hand close to your chest.", "Dekatkan tangan ke depan dada.") if practice_mode and hand_mode != ZenoEnums.HandMode.BOTH_HANDS else \
			ZenoI18n.pick("Bring hands close to your chest", "Dekatkan kedua tangan ke depan dada")
		return

	if not bool(eval["head_synced"]):
		_lock_timer_s = maxf(0.0, _lock_timer_s - dt * 0.5)
		status_hint = ZenoI18n.pick("Turn your chest and head together", "Putar dada dan kepala bersamaan")
		return

	if bool(eval["aim_locked"]):
		_lock_timer_s += dt
		status_hint = ZenoI18n.pick("Hold twist... %.0f%%", "Tahan putaran... %.0f%%") % clampf(_lock_timer_s / 0.35 * 100.0, 0.0, 100.0)
		if _lock_timer_s >= 0.35:
			_shatter_side_board()
	else:
		_lock_timer_s = maxf(0.0, _lock_timer_s - dt * 0.5)
		var side_lbl := ZenoI18n.pick("left", "ke kiri") if _target_yaw_deg < 0.0 else ZenoI18n.pick("right", "ke kanan")
		status_hint = ZenoI18n.pick("Rotate %s toward the board", "Putar tubuh %s menghadap papan") % side_lbl

func _spawn_side_board() -> void:
	var go_left := (_spawn_idx % 2 == 0)
	_spawn_idx += 1
	var max_deg := profile.twist_deg_l if go_left else profile.twist_deg_r
	var side_sign := -1.0 if go_left else 1.0
	# Deeper seated rotation than the plain k * range: boost k, floor per tier, hard cap 60 deg.
	var min_deg := TWIST_MIN_DEG_GENTLE if preset.tier == ZenoEnums.DifficultyTier.GENTLE else (
		TWIST_MIN_DEG_ACTIVE if preset.tier == ZenoEnums.DifficultyTier.ACTIVE else TWIST_MIN_DEG_STANDARD
	)
	var mag := clampf(minf(preset.reach_factor_k + TWIST_K_BONUS, 1.0) * max_deg, min_deg, TWIST_MAX_DEG)
	_target_yaw_deg = side_sign * mag
	var rad := deg_to_rad(_target_yaw_deg)
	var info := {"position": Vector3(BOARD_DISTANCE_M * sin(rad), 0.0, BOARD_DISTANCE_M * cos(rad))}
	_lock_timer_s = 0.0
	_elapsed_s = 0.0

	var board := KarateBoardProp.new()
	# Natural wood: amber/mint are reserved for "this hand" cues, and the twist uses both hands.
	board.setup_board(BOARD_ACCENT_COL, "none", false)
	if arena_root != null:
		arena_root.add_child(board)
	_set_node_world_pos(board, info["position"])
	board.rotation.y = body_frame.get_godot_yaw_rad() + SpecSpace.yaw_deg_to_godot_rad(_target_yaw_deg)
	_target_board = board

func _shatter_side_board() -> void:
	var res := _record_hit_and_notify(ZenoEnums.Hand.RIGHT, minf(_elapsed_s, 1.8), 3.0, false)
	_play_haptic("play_haptic_solid_strike", ZenoEnums.Hand.LEFT if _target_yaw_deg < 0.0 else ZenoEnums.Hand.RIGHT)
	status_hint = _format_hit_status(ZenoI18n.pick("Great torso rotation!", "Putaran tubuh bagus!"), res)
	_count_rep()
	if _target_board != null:
		_target_board.trigger_break()
		if not _target_board.is_inside_tree():
			_retire_node(_target_board)
		_target_board = null

func simulate_auto_action() -> void:
	if _target_board == null:
		_spawn_side_board()
	_elapsed_s = 0.5
	_shatter_side_board()
