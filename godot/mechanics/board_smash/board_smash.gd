class_name BoardSmashMechanic
extends MechanicBase

## Board Smash (Seated Karate Board Break: Straight, Cross, High, Hook and Uppercut strikes).
## Bare-hand strikes (palm -> knuckle segment, ZenoGeometry.HAND_STRIKE_REACH_M) break
## KarateBoard.glb boards tinted in the matching hand color. No batons, no arrow markers.
##
## Boards are STATIC: each one pops in at a random spot and depth inside the player's calibrated
## reach and waits there, so the player has to reach out and punch it (a board never travels into
## a resting fist). A break needs a real punch: the striking hand must be pulled back clear of the
## board first (re-arm), and must arrive at punch speed. A slow push only nudges the board.
## Boards are not tied to the hand's own side: Cross boards sit across the body midline (right hand
## punches to the left, and vice versa) and High boards sit a little higher, so the player has to
## move each hand left, right and up instead of repeating one motion.

const MINT_LEFT := Color(0.32, 0.85, 0.72)
const AMBER_RIGHT := Color(0.95, 0.68, 0.28)

const PATTERN_FRONT := "front"
const PATTERN_CROSS := "cross"
const PATTERN_HIGH := "high"
const PATTERN_HOOK := "hook"
const PATTERN_UPPERCUT := "uppercut"

var _active_board: KarateBoardProp = null
var _active_hand: int = ZenoEnums.Hand.LEFT
var _pattern: String = PATTERN_FRONT
var _slash_dir: String = "down"
var _hit_pos_spec: Vector3 = Vector3.ZERO
var _elapsed_s: float = 0.0
var _lifetime_s: float = 2.0
var _beat_timer_s: float = 0.20
var _spawn_count: int = 0
var _rng := RandomNumberGenerator.new()
var _prev_hit_pos_spec: Vector3 = Vector3(0.0, -10.0, 0.0)
var _same_pattern_run: int = 0
var _hand_armed: Dictionary = {ZenoEnums.Hand.LEFT: false, ZenoEnums.Hand.RIGHT: false}
var _soft_hint_s: float = 0.0
var _nudge_s: float = 0.0

## Minimum distance between consecutive boards so the next one is never in nearly the same spot.
const MIN_SPAWN_SEPARATION_M: float = 0.12
## Own-side boards (Straight / High / Hook / Uppercut) keep this gap from the body midline;
## Cross boards sit on the OTHER side of it.
const SIDE_MIDLINE_GAP_M: float = 0.05
const SIDE_OUTER_LIMIT_M: float = 0.32
const CROSS_X_MIN_M: float = 0.04
const CROSS_X_MAX_M: float = 0.18
## Strike heights stay around the chest (chest-local Y): never so low that a punch follows through
## into the desk. High boards go up to about chin height, never overhead.
const STRIKE_Y_MIN_M: float = -0.02
const STRIKE_Y_MAX_M: float = 0.18
const STRIKE_Y_HIGH_MIN_M: float = 0.13
const STRIKE_Y_HIGH_MAX_M: float = 0.24
## Board depth: the palm reaches between (k - REACH_BAND_K) and k of the calibrated forward reach
## (k = preset.reach_factor_k <= 0.85), plus the palm -> knuckle offset. Depth is re-rolled per board.
const REACH_BAND_K: float = 0.15
const KNUCKLE_OFFSET_M: float = 0.08
const BOARD_Z_MIN_M: float = 0.30
const BOARD_Z_MAX_M: float = 0.80
## Diagonal boards (Cross / Hook / Uppercut) are pulled in so the palm stays within the calibrated
## arm length measured from that hand's shoulder.
const ARM_REACH_LIMIT_FACTOR: float = 1.0
## Extra time on top of the beat lifetime: the player has to reach a board that does not come to them.
const REACH_TIME_BONUS_S: float = 0.6
## A hand re-arms once its knuckles are this far outside the board's hit radius ("pull back").
const REARM_MARGIN_M: float = 0.07
## Punch speed (m/s) needed to break a board, and to count as a Solid break, per difficulty tier.
const MIN_PUNCH_SPEED_GENTLE: float = 0.40
const MIN_PUNCH_SPEED_STANDARD: float = 0.55
const MIN_PUNCH_SPEED_ACTIVE: float = 0.70
const SOLID_PUNCH_SPEED_GENTLE: float = 0.90
const SOLID_PUNCH_SPEED_STANDARD: float = 1.10
const SOLID_PUNCH_SPEED_ACTIVE: float = 1.30
const POP_IN_S: float = 0.16

func has_pending_interaction() -> bool:
	return _active_board != null

## Clamp |x| into [min_m, max_m] on the side given by side_sign (-1 = left, +1 = right).
static func _clamp_to_side(x: float, side_sign: float, min_m: float, max_m: float) -> float:
	return side_sign * clampf(x * side_sign, min_m, max_m)

func _clamp_to_hand_side(x: float, side_sign: float) -> float:
	return _clamp_to_side(x, side_sign, SIDE_MIDLINE_GAP_M, SIDE_OUTER_LIMIT_M)

func uses_hand_strike() -> bool:
	return true

func get_active_pattern() -> String:
	return _pattern

func get_min_punch_speed_mps() -> float:
	match preset.tier:
		ZenoEnums.DifficultyTier.GENTLE: return MIN_PUNCH_SPEED_GENTLE
		ZenoEnums.DifficultyTier.ACTIVE: return MIN_PUNCH_SPEED_ACTIVE
		_: return MIN_PUNCH_SPEED_STANDARD

func get_solid_punch_speed_mps() -> float:
	match preset.tier:
		ZenoEnums.DifficultyTier.GENTLE: return SOLID_PUNCH_SPEED_GENTLE
		ZenoEnums.DifficultyTier.ACTIVE: return SOLID_PUNCH_SPEED_ACTIVE
		_: return SOLID_PUNCH_SPEED_STANDARD

## Depth band (board centre z, chest-local) for the given hand before pattern adjustments.
func get_board_depth_range(hand: int) -> Vector2:
	var rf := profile.get_reach_forward_m(hand)
	var k := clampf(preset.reach_factor_k, 0.30, ComfortProfile.MAX_REACH_FACTOR_K)
	var off := get_target_distance_offset_m()
	var z_lo := clampf(rf * (k - REACH_BAND_K) + KNUCKLE_OFFSET_M + off, BOARD_Z_MIN_M, BOARD_Z_MAX_M)
	var z_hi := clampf(rf * k + KNUCKLE_OFFSET_M + off, BOARD_Z_MIN_M, BOARD_Z_MAX_M)
	return Vector2(z_lo, maxf(z_lo, z_hi))

func _on_start() -> void:
	_beat_timer_s = 0.20
	_spawn_count = 0
	_rng.randomize()
	_prev_hit_pos_spec = Vector3(0.0, -10.0, 0.0)
	_same_pattern_run = 0
	_pattern = PATTERN_FRONT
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
	_soft_hint_s = maxf(0.0, _soft_hint_s - dt)
	_update_nudge(dt)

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
		_hit_pos_spec, hit_radius,
		prev_left_local_spec, l_prev_tip,
		curr_left_local_spec, l_curr_tip,
		ZenoGeometry.HAND_STRIKE_RADIUS_M
	)
	var hit_r := ZenoGeometry.check_valid_strike_hit(
		ZenoEnums.Hand.RIGHT, profile.right_enabled, hand_mode, req_hand,
		_hit_pos_spec, hit_radius,
		prev_right_local_spec, r_prev_tip,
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
		if _pattern == PATTERN_UPPERCUT and swing_vec.y > 0.01:
			y_check = maxf(y_check, 0.03)
		var strike_pos := Vector3(tip_curr.x, y_check, maxf(hand_curr.z, tip_curr.z))
		if not bool(_hand_armed.get(used_hand, false)):
			# Hand was already resting at / inside the board: it must pull back and punch again.
			_show_soft_hint(ZenoI18n.pick("Pull your fist back, then punch!", "Tarik kepalan dulu, lalu pukul!"))
		elif not MechanicsMath.board_smash_is_valid_strike(strike_pos, eff_speed, _pattern, 0.16, get_min_punch_speed_mps()):
			# Too slow (or an uppercut that is not rising): the board only wobbles; pull back and retry.
			_hand_armed[used_hand] = false
			_nudge_board()
			_show_soft_hint(ZenoI18n.pick(
				"Drive upward through the high board",
				"Dorong ke atas menembus papan tinggi"
			) if _pattern == PATTERN_UPPERCUT else ZenoI18n.pick(
				"Too soft! Pull back and punch through it",
				"Terlalu pelan! Tarik lalu pukul tembus"
			))
		else:
			var solid_speed := get_solid_punch_speed_mps()
			var is_solid := MechanicsMath.board_smash_is_solid_hit(eff_speed, solid_speed) or (
				eff_speed >= lerpf(get_min_punch_speed_mps(), solid_speed, 0.5)
				and MechanicsMath.board_smash_slash_alignment_ok(swing_vec, _pattern, used_hand)
			)
			_strike_board(used_hand, is_solid)
			return

	_update_hand_arming(l_curr_tip, r_curr_tip, hit_radius)

	if _elapsed_s >= _lifetime_s:
		_record_miss_and_notify()
		_tempo().record_target_outcome(false)
		status_hint = ZenoI18n.pick("Reach out and punch before the board fades", "Julurkan tangan dan pukul sebelum papan hilang")
		_retire_node(_active_board)
		_active_board = null
		_beat_timer_s = maxf(0.18, _tempo().get_current_interval_seconds() * 0.28)

## A hand can break the board only after its knuckles have been clear of it (pulled back).
func _update_hand_arming(l_tip: Vector3, r_tip: Vector3, hit_radius: float) -> void:
	var clear_m := hit_radius + REARM_MARGIN_M
	if l_tip.distance_to(_hit_pos_spec) > clear_m:
		_hand_armed[ZenoEnums.Hand.LEFT] = true
	if r_tip.distance_to(_hit_pos_spec) > clear_m:
		_hand_armed[ZenoEnums.Hand.RIGHT] = true

func is_hand_armed(hand: int) -> bool:
	return bool(_hand_armed.get(hand, false))

func _show_soft_hint(msg: String) -> void:
	if _soft_hint_s > 0.0:
		return
	status_hint = msg
	_soft_hint_s = 0.8

func _nudge_board() -> void:
	_nudge_s = 0.22
	_play_haptic("play_haptic_light_touch", _active_hand)

func _update_nudge(dt: float) -> void:
	if _active_board == null:
		return
	var wobble := Vector3.ZERO
	if _nudge_s > 0.0:
		_nudge_s = maxf(0.0, _nudge_s - dt)
		wobble.z = 0.015 * sin(_nudge_s * 60.0) * (_nudge_s / 0.22)
	_set_node_world_pos(_active_board, _hit_pos_spec + wobble)

func _pick_pattern() -> String:
	# Weighted mix, never 3 of a kind in a row. Gentle: Straight / Cross / High only.
	var weights: Dictionary
	if preset.tier == ZenoEnums.DifficultyTier.GENTLE:
		weights = {PATTERN_FRONT: 0.45, PATTERN_CROSS: 0.35, PATTERN_HIGH: 0.20}
	else:
		weights = {PATTERN_FRONT: 0.28, PATTERN_CROSS: 0.26, PATTERN_HIGH: 0.16, PATTERN_HOOK: 0.15, PATTERN_UPPERCUT: 0.15}
	var prev := _pattern
	var roll := _rng.randf()
	var picked: String = PATTERN_FRONT
	var acc := 0.0
	for key in weights.keys():
		acc += float(weights[key])
		if roll <= acc:
			picked = key
			break
	_same_pattern_run = (_same_pattern_run + 1) if (picked == prev and _spawn_count > 1) else 1
	if _same_pattern_run >= 3:
		picked = PATTERN_CROSS if prev != PATTERN_CROSS else PATTERN_FRONT
		_same_pattern_run = 1
	return picked

func _spawn_board() -> void:
	_active_hand = pick_hand_for_spawn(_spawn_count)
	_spawn_count += 1
	_pattern = _pick_pattern()

	var side_sign := -1.0 if _active_hand == ZenoEnums.Hand.LEFT else 1.0
	var depth := get_board_depth_range(_active_hand)
	var spread := 0.6 if preset.tier == ZenoEnums.DifficultyTier.GENTLE else 1.0

	# Randomised strike spot per pattern so the player has to move each hand left, right and up.
	var target := Vector3.ZERO
	for _attempt in range(6):
		target = _roll_spot(side_sign, spread, depth)
		if Vector2(target.x, target.y).distance_to(Vector2(_prev_hit_pos_spec.x, _prev_hit_pos_spec.y)) >= MIN_SPAWN_SEPARATION_M:
			break

	var local_rot_deg := Vector3.ZERO
	match _pattern:
		PATTERN_HOOK:
			local_rot_deg = Vector3(0.0, -side_sign * 26.0, 0.0)
			_slash_dir = "right" if _active_hand == ZenoEnums.Hand.LEFT else "left"
			status_hint = ZenoI18n.pick("Hook inward through the angled board", "Pukul hook ke dalam menembus papan miring")
		PATTERN_UPPERCUT:
			local_rot_deg = Vector3(18.0, 0.0, 0.0)
			_slash_dir = "up"
			status_hint = ZenoI18n.pick("Uppercut up through the high board", "Uppercut ke atas menembus papan tinggi")
		PATTERN_CROSS:
			# Board faces the striking hand's shoulder, across the body.
			local_rot_deg = Vector3(0.0, -side_sign * 22.0, 0.0)
			_slash_dir = "right" if _active_hand == ZenoEnums.Hand.LEFT else "left"
			status_hint = ZenoI18n.pick(
				"Cross punch: LEFT hand across to the right" if _active_hand == ZenoEnums.Hand.LEFT else "Cross punch: RIGHT hand across to the left",
				"Pukulan silang: tangan KIRI ke kanan" if _active_hand == ZenoEnums.Hand.LEFT else "Pukulan silang: tangan KANAN ke kiri"
			)
		PATTERN_HIGH:
			local_rot_deg = Vector3(-8.0, 0.0, 0.0)
			_slash_dir = "any"
			status_hint = ZenoI18n.pick("High punch: reach up a little", "Pukulan atas: julurkan sedikit ke atas")
		_:
			_slash_dir = "any" if (_spawn_count % 2 == 1) else "down"
			status_hint = ZenoI18n.pick("Reach out and punch the board in your hand's color", "Julurkan dan pukul papan yang sewarna dengan tanganmu")

	var resolved := profile.resolve_obstacle_free_position(target, preset.target_radius_m)
	_hit_pos_spec = _constrain_spot(resolved["position"], side_sign)
	_prev_hit_pos_spec = _hit_pos_spec
	_elapsed_s = 0.0
	_nudge_s = 0.0
	_soft_hint_s = 0.0
	_lifetime_s = ZenoScoring.compute_lifetime_seconds(preset.target_lifetime_beats, _tempo().current_bpm) + REACH_TIME_BONUS_S
	# Any hand already sitting where the board appears must pull back before it can score.
	_hand_armed = {ZenoEnums.Hand.LEFT: false, ZenoEnums.Hand.RIGHT: false}

	var col := MINT_LEFT if _active_hand == ZenoEnums.Hand.LEFT else AMBER_RIGHT
	var board := KarateBoardProp.new()
	board.setup_board(col, "none")
	if arena_root != null:
		arena_root.add_child(board)
	_set_node_world_pos(board, _hit_pos_spec)
	_set_node_world_rot(board, Vector3(
		deg_to_rad(local_rot_deg.x),
		body_frame.get_godot_yaw_rad() + deg_to_rad(local_rot_deg.y),
		deg_to_rad(local_rot_deg.z)
	))
	if board.is_inside_tree():
		board.scale = Vector3.ONE * 0.45
		var tw := board.create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(board, "scale", Vector3.ONE, POP_IN_S)
	_active_board = board

func _roll_spot(side_sign: float, spread: float, depth: Vector2) -> Vector3:
	var z := _rng.randf_range(depth.x, depth.y)
	var x := 0.0
	var y := 0.0
	match _pattern:
		PATTERN_CROSS:
			x = -side_sign * _rng.randf_range(CROSS_X_MIN_M, lerpf(0.10, CROSS_X_MAX_M, spread))
			y = _rng.randf_range(0.0, lerpf(0.10, 0.16, spread))
			z *= 0.92
		PATTERN_HIGH:
			x = side_sign * _rng.randf_range(SIDE_MIDLINE_GAP_M, lerpf(0.12, 0.20, spread))
			y = _rng.randf_range(STRIKE_Y_HIGH_MIN_M, lerpf(0.19, STRIKE_Y_HIGH_MAX_M, spread))
			z *= 0.95
		PATTERN_HOOK:
			x = side_sign * _rng.randf_range(0.16, lerpf(0.20, 0.30, spread))
			y = _rng.randf_range(0.0, lerpf(0.08, 0.14, spread))
			z *= 0.88
		PATTERN_UPPERCUT:
			x = side_sign * _rng.randf_range(0.07, lerpf(0.12, 0.20, spread))
			y = _rng.randf_range(0.08, lerpf(0.12, STRIKE_Y_MAX_M, spread))
			z *= 0.88
		_:
			x = side_sign * _rng.randf_range(0.07, lerpf(0.16, 0.26, spread))
			y = _rng.randf_range(lerpf(0.02, STRIKE_Y_MIN_M, spread), lerpf(0.10, 0.16, spread))
	return Vector3(x, y, z)

## Keep a (possibly obstacle-shifted) spot on the pattern's side, in its height band, and with the
## palm inside the calibrated arm length from the striking hand's shoulder.
func _constrain_spot(p: Vector3, side_sign: float) -> Vector3:
	var out := p
	if _pattern == PATTERN_CROSS:
		out.x = _clamp_to_side(out.x, -side_sign, CROSS_X_MIN_M, CROSS_X_MAX_M)
	else:
		out.x = _clamp_to_hand_side(out.x, side_sign)
	if _pattern == PATTERN_HIGH:
		out.y = clampf(out.y, STRIKE_Y_HIGH_MIN_M, STRIKE_Y_HIGH_MAX_M)
	else:
		out.y = clampf(out.y, STRIKE_Y_MIN_M, STRIKE_Y_MAX_M)
	out.z = clampf(out.z, BOARD_Z_MIN_M, BOARD_Z_MAX_M)
	var shoulder := profile.get_shoulder_local(_active_hand)
	var limit := profile.get_arm_length_m(_active_hand) * ARM_REACH_LIMIT_FACTOR
	for _i in range(12):
		var palm := out - Vector3(0.0, 0.0, KNUCKLE_OFFSET_M)
		if palm.distance_to(shoulder) <= limit or out.z <= BOARD_Z_MIN_M + 1e-4:
			break
		out.z = maxf(BOARD_Z_MIN_M, out.z - 0.02)
	return out

func _strike_board(hand: int, is_solid: bool) -> void:
	var res := _record_hit_and_notify(hand, _elapsed_s, _lifetime_s, is_solid)
	_tempo().record_target_outcome(true)
	_play_haptic("play_haptic_solid_strike" if is_solid else "play_haptic_light_strike", hand)
	var break_lbl := ZenoI18n.pick("Solid Break!", "Patahan Kuat!") if is_solid else ZenoI18n.pick("Clean Break!", "Patahan Rapi!")
	status_hint = _format_hit_status(break_lbl, res)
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
