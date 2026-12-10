class_name BoardSmashMechanic
extends MechanicBase

## Board Smash (Seated Karate Board Break: Straight, Long Jab, Cross, High, Hook and Uppercut strikes).
## Bare-hand strikes (palm -> knuckle segment, ZenoGeometry.HAND_STRIKE_REACH_M) break
## KarateBoard.glb boards tinted in the matching hand color. No batons, no arrow markers.
##
## Boards are STATIC: each one pops in at a random spot and depth inside the player's calibrated
## reach and waits there, so the player has to reach out and punch it (a board never travels into
## a resting fist). A break needs a real punch: the striking hand must be pulled back clear of the
## board first (re-arm), and must arrive at punch speed. A slow push only nudges the board.
## The knuckles must actually reach the board (CONTACT_DEPTH_M of its plane) before a contact counts,
## so boards sit out at a real arm's reach instead of breaking while the fist is still near the chest.
## Boards are not tied to the hand's own side: Cross boards sit well across the body midline (right
## hand punches over to the left, and vice versa, and the knuckles must cross the midline), Long Jab
## boards sit near the end of the calibrated reach, and High boards sit a little higher, so the player
## has to cross over, stretch out and reach up instead of repeating one short punch.

const MINT_LEFT := Color(0.32, 0.85, 0.72)
const AMBER_RIGHT := Color(0.95, 0.68, 0.28)

const PATTERN_FRONT := "front"
const PATTERN_REACH := "reach"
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
var _practice_guide: ZenoHandVisual
var _practice_guide_time_s: float = 0.0
## Board face normal (pointing at the player) in spec space, set when the board spawns.
var _board_normal_spec: Vector3 = Vector3(0.0, 0.0, -1.0)
var _board_rot_deg: Vector3 = Vector3.ZERO

## Minimum distance between consecutive boards so the next one is never in nearly the same spot.
const MIN_SPAWN_SEPARATION_M: float = 0.12
## Own-side boards (Straight / Long Jab / High / Hook / Uppercut) keep this gap from the body
## midline; Cross boards sit on the OTHER side of it.
const SIDE_MIDLINE_GAP_M: float = 0.05
const SIDE_OUTER_LIMIT_M: float = 0.34
## Cross boards sit this far across the midline: out to about the opposite shoulder.
const CROSS_X_MIN_M: float = 0.10
const CROSS_X_MAX_M: float = 0.30
## A Cross contact only counts once the knuckles are across the midline (at most this far on the
## striking hand's own side), so the arm really crosses the body.
const CROSS_MIDLINE_TOL_M: float = 0.02
## Strike heights stay around the chest (chest-local Y): never so low that a punch follows through
## into the desk. High boards go up to about chin height, never overhead.
const STRIKE_Y_MIN_M: float = -0.02
const STRIKE_Y_MAX_M: float = 0.18
const STRIKE_Y_HIGH_MIN_M: float = 0.13
const STRIKE_Y_HIGH_MAX_M: float = 0.24
## Board depth = where the PALM is when the knuckles make contact, as a fraction of the calibrated
## forward reach rf (k = preset.reach_factor_k, never above ComfortProfile.MAX_REACH_FACTOR_K):
##   Straight   k - 0.10 .. k              Long Jab   k + 0.02 .. k + 0.10 (capped at 0.85)
##   Cross/High k - 0.12 .. k - 0.02       Hook / Uppercut  bent-arm strikes, closer in
## plus the palm -> board distance (knuckle segment + contact depth). Re-rolled per board.
const REACH_BAND_K: float = 0.10
const STRETCH_K_MIN_BONUS: float = 0.02
const STRETCH_K_MAX_BONUS: float = 0.10
const ANGLED_K_MIN_DROP: float = 0.12
const ANGLED_K_MAX_DROP: float = 0.02
const HOOK_K_MIN_DROP: float = 0.25
const HOOK_K_MAX_DROP: float = 0.12
const UPPERCUT_K_MIN_DROP: float = 0.30
const UPPERCUT_K_MAX_DROP: float = 0.15
## The knuckles must get within this distance of the board's plane (chest-local z) before a
## contact counts; Hook / Uppercut arc into the board, so they get a little more slack.
const CONTACT_DEPTH_M: float = 0.07
const ARC_CONTACT_DEPTH_M: float = 0.10
const BOARD_Z_MIN_M: float = 0.36
const BOARD_Z_MAX_M: float = 0.95
## Every board is pulled in (and Cross boards also slid back toward the striking shoulder) so the
## palm stays within the calibrated arm length measured from that hand's shoulder.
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
## Board tilt limits (spec/Godot degrees relative to the body): turn sideways (Y) up to 45 deg either
## way, tip the top toward the player (X) up to 30 deg, lean like a clock hand (Z) at any angle.
const BOARD_YAW_MAX_DEG: float = 45.0
const BOARD_TIP_MAX_DEG: float = 30.0
const BOARD_LEAN_MAX_DEG: float = 90.0
## Only a centre hit breaks the board: the fist must land within this radius of the board centre
## (measured on the board face). Gentle widens it. The fist's own size adds HAND_STRIKE_RADIUS_M / 2.
const CENTER_ZONE_RADIUS_M: float = 0.07
const CENTER_ZONE_GENTLE_BONUS_M: float = 0.02
const PRACTICE_BOARD_SCALE: float = 0.80
const PRACTICE_GUIDE_SCALE: float = 0.64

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

## Knuckle -> board-plane slack for the pattern (see CONTACT_DEPTH_M).
static func get_contact_depth_m(pattern: String) -> float:
	return ARC_CONTACT_DEPTH_M if (pattern == PATTERN_HOOK or pattern == PATTERN_UPPERCUT) else CONTACT_DEPTH_M

## Palm -> board centre distance (along +z) at the moment of contact for the pattern.
static func get_palm_to_board_m(pattern: String) -> float:
	return ZenoGeometry.HAND_STRIKE_REACH_M + get_contact_depth_m(pattern)

## Palm-at-contact band for the pattern, as fractions of the calibrated forward reach.
func get_palm_reach_band(pattern: String) -> Vector2:
	var cap := ComfortProfile.MAX_REACH_FACTOR_K
	var k := clampf(preset.reach_factor_k, 0.30, cap)
	var lo := k - REACH_BAND_K
	var hi := k
	match pattern:
		PATTERN_REACH:
			lo = minf(k + STRETCH_K_MIN_BONUS, cap - 0.04)
			hi = minf(k + STRETCH_K_MAX_BONUS, cap)
		PATTERN_CROSS, PATTERN_HIGH:
			lo = k - ANGLED_K_MIN_DROP
			hi = k - ANGLED_K_MAX_DROP
		PATTERN_HOOK:
			lo = k - HOOK_K_MIN_DROP
			hi = k - HOOK_K_MAX_DROP
		PATTERN_UPPERCUT:
			lo = k - UPPERCUT_K_MIN_DROP
			hi = k - UPPERCUT_K_MAX_DROP
	return Vector2(clampf(lo, 0.25, cap), clampf(hi, 0.25, cap))

## Depth band (board centre z, chest-local) for the given hand and pattern, before the arm-length pull-in.
func get_board_depth_range(hand: int, pattern: String = PATTERN_FRONT) -> Vector2:
	var rf := profile.get_reach_forward_m(hand)
	var band := get_palm_reach_band(pattern)
	var off := get_palm_to_board_m(pattern) + get_target_distance_offset_m()
	var z_lo := clampf(rf * band.x + off, BOARD_Z_MIN_M, BOARD_Z_MAX_M)
	var z_hi := clampf(rf * band.y + off, BOARD_Z_MIN_M, BOARD_Z_MAX_M)
	return Vector2(z_lo, maxf(z_lo, z_hi))

## True once the striking fist has actually reached the board: knuckles at (or past) its plane and,
## for a Cross board, across the body midline. Short of that a sphere graze is not a strike yet.
func _knuckles_reached_board(strike_pos: Vector3) -> bool:
	if strike_pos.z < _hit_pos_spec.z - get_contact_depth_m(_pattern) - 1e-5:
		return false
	if _pattern == PATTERN_CROSS:
		var side_sign := -1.0 if _active_hand == ZenoEnums.Hand.LEFT else 1.0
		if strike_pos.x * side_sign > CROSS_MIDLINE_TOL_M + 1e-5:
			return false
	return true

func _on_start() -> void:
	_beat_timer_s = 0.20
	_spawn_count = 0
	_rng.randomize()
	_prev_hit_pos_spec = Vector3(0.0, -10.0, 0.0)
	_same_pattern_run = 0
	_pattern = PATTERN_FRONT
	status_hint = ZenoEnums.get_exercise_cue(exercise_id)

func start_practice() -> void:
	practice_mode = true
	_spawn_board()
	if _active_board == null or arena_root == null:
		return
	var is_left := practice_uses_left_hand()
	_practice_guide = ZenoHandVisual.new()
	arena_root.add_child(_practice_guide)
	_practice_guide.setup_ghost(is_left, PackedFloat32Array(ZenoHandVisual.FIST_CURLS))
	_practice_guide.name = "PracticeGhostHand"
	update_practice_guide(0.0)

func practice_uses_left_hand() -> bool:
	return _active_hand == ZenoEnums.Hand.LEFT

func on_tracking_interrupted() -> void:
	_hand_armed[ZenoEnums.Hand.LEFT] = false
	_hand_armed[ZenoEnums.Hand.RIGHT] = false

func update_practice_guide(dt: float) -> void:
	if _practice_guide == null or practice_completed:
		return
	_practice_guide_time_s = fposmod(_practice_guide_time_s + dt, 2.4)
	var t := _practice_guide_time_s
	var progress := smoothstep(0.75, 1.13, t) * (1.0 - smoothstep(1.30, 1.95, t))
	var forward := get_palm_to_board_m(PATTERN_FRONT)
	var pullback := _get_hit_radius() + REARM_MARGIN_M + 0.02 + ZenoGeometry.HAND_STRIKE_REACH_M
	var pose := _hit_pos_spec - Vector3(0.0, 0.0, lerpf(pullback, forward, progress))
	# Keep the preview visible during the pullback and align it to the strike point at extension.
	var pullback_fraction := 1.0 - progress
	pose.x += (0.07 if practice_uses_left_hand() else -0.07) * pullback_fraction
	pose.y += 0.14 * pullback_fraction
	pose.z = maxf(pose.z, minf(0.23, _hit_pos_spec.z - forward))
	var yaw := Basis(Vector3.UP, body_frame.get_godot_yaw_rad())
	_practice_guide.place_from_controller(body_frame.to_godot_world(pose), yaw)
	_practice_guide.scale = Vector3.ONE * PRACTICE_GUIDE_SCALE
	_practice_guide.update_ghost_trail(dt)

func _get_hit_radius() -> float:
	return get_effective_hit_radius(maxf(0.16, preset.target_radius_m + 0.06))

func get_center_zone_radius_m() -> float:
	return CENTER_ZONE_RADIUS_M + (CENTER_ZONE_GENTLE_BONUS_M if preset.tier == ZenoEnums.DifficultyTier.GENTLE else 0.0)

func get_board_rotation_deg() -> Vector3:
	return _board_rot_deg

## Spec-space face normal (toward the player) for a board rotated by `rot_deg` (Godot Euler, YXZ)
## relative to the body. Spec is Godot with Z flipped (spec +Z = forward).
static func board_normal_spec_for(rot_deg: Vector3) -> Vector3:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var n_g := b * Vector3(0.0, 0.0, 1.0)
	return Vector3(n_g.x, n_g.y, -n_g.z).normalized()

## Distance on the board face between the board centre and the closest point of this frame's
## knuckle path (works for straight punches and for chops that sweep across the face).
static func off_center_distance_m(center: Vector3, normal: Vector3, tip_prev: Vector3, tip_curr: Vector3) -> float:
	var seg := tip_curr - tip_prev
	var t := 0.0
	if seg.length_squared() > 1e-8:
		t = clampf((center - tip_prev).dot(seg) / seg.length_squared(), 0.0, 1.0)
	var rel := tip_prev + seg * t - center
	return (rel - normal * rel.dot(normal)).length()

func is_center_hit(tip_prev: Vector3, tip_curr: Vector3) -> bool:
	return off_center_distance_m(_hit_pos_spec, _board_normal_spec, tip_prev, tip_curr) \
		<= get_center_zone_radius_m() + ZenoGeometry.HAND_STRIKE_RADIUS_M * 0.5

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
		if practice_mode:
			return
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
	var hit_radius := _get_hit_radius()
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
		if not _knuckles_reached_board(strike_pos):
			# Still on the way (short of the board, or a Cross punch not yet over the midline):
			# not a strike yet, and no penalty.
			pass
		elif not bool(_hand_armed.get(used_hand, false)):
			# Hand was already resting at / inside the board: it must pull back and punch again.
			_show_soft_hint(ZenoI18n.pick("Pull back your %s fist, then punch.", "Tarik kepalan %s, lalu pukul.") % _target_hand_label())
		elif not is_center_hit(tip_prev, tip_curr):
			# Off-centre (edge) hit: a tilted board only splits when struck in the middle.
			_hand_armed[used_hand] = false
			_nudge_board()
			_show_soft_hint(ZenoI18n.pick(
				"Edge hit! Aim your %s fist at the centre ring.",
				"Kena pinggir! Arahkan kepalan %s ke lingkaran tengah."
			) % _target_hand_label())
		elif not MechanicsMath.board_smash_is_valid_strike(strike_pos, eff_speed, _pattern, 0.16, get_min_punch_speed_mps()):
			# Too slow (or an uppercut that is not rising): the board only wobbles; pull back and retry.
			_hand_armed[used_hand] = false
			_nudge_board()
			_show_soft_hint(ZenoI18n.pick(
				"Drive your %s fist upward through the board.",
				"Dorong kepalan %s ke atas menembus papan."
			) % _target_hand_label() if _pattern == PATTERN_UPPERCUT else ZenoI18n.pick(
				"Slow push. Pull back, then punch with your %s hand.",
				"Dorongannya pelan. Tarik tangan %s, lalu pukul."
			) % _target_hand_label())
		else:
			var solid_speed := get_solid_punch_speed_mps()
			var is_solid := MechanicsMath.board_smash_is_solid_hit(eff_speed, solid_speed) or (
				eff_speed >= lerpf(get_min_punch_speed_mps(), solid_speed, 0.5)
				and MechanicsMath.board_smash_slash_alignment_ok(swing_vec, _pattern, used_hand)
			)
			_strike_board(used_hand, is_solid)
			return
	elif hand_mode == ZenoEnums.HandMode.BOTH_HANDS and _soft_hint_s <= 0.0:
		var wrong_left := _active_hand == ZenoEnums.Hand.RIGHT
		var wrong_hand := ZenoEnums.Hand.LEFT if wrong_left else ZenoEnums.Hand.RIGHT
		var tip := l_curr_tip if wrong_left else r_curr_tip
		var speed := maxf(left_speed_mps, l_tip_spd) if wrong_left else maxf(right_speed_mps, r_tip_spd)
		if speed >= get_min_punch_speed_mps() and _knuckles_reached_board(tip) and ZenoGeometry.check_valid_strike_hit(
			wrong_hand, profile.left_enabled if wrong_left else profile.right_enabled,
			hand_mode, ZenoEnums.TargetHand.EITHER, _hit_pos_spec, hit_radius,
			prev_left_local_spec if wrong_left else prev_right_local_spec, l_prev_tip if wrong_left else r_prev_tip,
			curr_left_local_spec if wrong_left else curr_right_local_spec, tip, ZenoGeometry.HAND_STRIKE_RADIUS_M
		):
			_show_soft_hint(ZenoI18n.pick("Use your %s hand for this board.", "Gunakan tangan %s untuk papan ini.") % _target_hand_label())

	_update_hand_arming(l_curr_tip, r_curr_tip, hit_radius)

	if practice_mode and _soft_hint_s <= 0.0:
		status_hint = _get_practice_instruction()
	if not practice_mode and _elapsed_s >= _lifetime_s:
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
	# Weighted mix, never 3 of a kind in a row. Gentle: Straight / Cross / Long Jab / High only.
	var weights: Dictionary
	if preset.tier == ZenoEnums.DifficultyTier.GENTLE:
		weights = {PATTERN_FRONT: 0.35, PATTERN_CROSS: 0.30, PATTERN_REACH: 0.15, PATTERN_HIGH: 0.20}
	else:
		weights = {PATTERN_FRONT: 0.20, PATTERN_CROSS: 0.24, PATTERN_REACH: 0.18, PATTERN_HIGH: 0.14, PATTERN_HOOK: 0.12, PATTERN_UPPERCUT: 0.12}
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
	_pattern = PATTERN_FRONT if practice_mode else _pick_pattern()

	var side_sign := -1.0 if _active_hand == ZenoEnums.Hand.LEFT else 1.0
	var depth := get_board_depth_range(_active_hand, _pattern)
	var spread := 0.6 if preset.tier == ZenoEnums.DifficultyTier.GENTLE else 1.0

	var target := Vector3.ZERO
	if practice_mode:
		var shoulder := profile.get_shoulder_local(_active_hand)
		target = Vector3(_clamp_to_hand_side(shoulder.x, side_sign), 0.13, depth.x)
		target = profile.clear_desk_zone(target, false)
	else:
		# Vary the spot so workout rounds use different reaches and strike directions.
		for _attempt in range(6):
			target = _roll_spot(side_sign, spread, depth)
			if Vector2(target.x, target.y).distance_to(Vector2(_prev_hit_pos_spec.x, _prev_hit_pos_spec.y)) >= MIN_SPAWN_SEPARATION_M:
				break

	var local_rot_deg := Vector3.ZERO
	match _pattern:
		PATTERN_HOOK:
			local_rot_deg = Vector3(_rng.randf_range(0.0, 10.0), -side_sign * _rng.randf_range(26.0, BOARD_YAW_MAX_DEG), 0.0)
			_slash_dir = "right" if _active_hand == ZenoEnums.Hand.LEFT else "left"
			status_hint = ZenoI18n.pick("Hook inward through the angled board", "Pukul hook ke dalam menembus papan miring")
		PATTERN_UPPERCUT:
			local_rot_deg = Vector3(_rng.randf_range(18.0, BOARD_TIP_MAX_DEG), _rng.randf_range(-10.0, 10.0), 0.0)
			_slash_dir = "up"
			status_hint = ZenoI18n.pick("Uppercut up through the high board", "Uppercut ke atas menembus papan tinggi")
		PATTERN_CROSS:
			# Board faces the striking hand's shoulder, across the body (yaw refined once placed).
			local_rot_deg = Vector3(0.0, -side_sign * 22.0, 0.0)
			_slash_dir = "right" if _active_hand == ZenoEnums.Hand.LEFT else "left"
			status_hint = ZenoI18n.pick(
				"Cross punch: LEFT hand across to the right" if _active_hand == ZenoEnums.Hand.LEFT else "Cross punch: RIGHT hand across to the left",
				"Pukulan silang: tangan KIRI ke kanan" if _active_hand == ZenoEnums.Hand.LEFT else "Pukulan silang: tangan KANAN ke kiri"
			)
		PATTERN_REACH:
			local_rot_deg = Vector3(_rng.randf_range(0.0, 8.0), _rng.randf_range(-10.0, 10.0), 0.0)
			_slash_dir = "any"
			status_hint = ZenoI18n.pick("Long jab: stretch your arm all the way out", "Jab jauh: julurkan lengan sampai lurus")
		PATTERN_HIGH:
			local_rot_deg = Vector3(_rng.randf_range(0.0, 12.0), _rng.randf_range(-10.0, 10.0), 0.0)
			_slash_dir = "any"
			status_hint = ZenoI18n.pick("High punch: reach up a little", "Pukulan atas: julurkan sedikit ke atas")
		_:
			if not practice_mode:
				local_rot_deg = Vector3(_rng.randf_range(0.0, 10.0), _rng.randf_range(-15.0, 15.0), 0.0)
			_slash_dir = "any" if (_spawn_count % 2 == 1) else "down"
			status_hint = ZenoI18n.pick("Reach out and punch the board in your hand's color", "Julurkan dan pukul papan yang sewarna dengan tanganmu")

	var resolved := profile.resolve_obstacle_free_position(target, preset.target_radius_m)
	_hit_pos_spec = _constrain_spot(resolved["position"], side_sign)
	if practice_mode:
		var contact := _hit_pos_spec - Vector3(0.0, 0.0, get_palm_to_board_m(_pattern))
		if not bool(resolved["valid"]) or profile.is_in_desk_zone(_hit_pos_spec) \
			or profile.is_violating_obstacle_zone(_hit_pos_spec, preset.target_radius_m) \
			or contact.distance_to(profile.get_shoulder_local(_active_hand)) > profile.get_arm_length_m(_active_hand):
			status_hint = ZenoI18n.pick("No clear spot for the practice board.", "Tidak ada ruang kosong untuk papan tutorial.")
			return
		status_hint = _get_practice_instruction()
	_prev_hit_pos_spec = _hit_pos_spec
	if _pattern == PATTERN_CROSS:
		# Turn the board toward the striking shoulder: deeper crosses get a steeper angle.
		var sh := profile.get_shoulder_local(_active_hand)
		var across_deg := rad_to_deg(atan2(absf(sh.x - _hit_pos_spec.x), maxf(0.10, _hit_pos_spec.z - sh.z)))
		local_rot_deg.y = -side_sign * clampf(across_deg * 0.8, 20.0, BOARD_YAW_MAX_DEG)
	if not practice_mode:
		# Lean (Z) at any angle: the board looks different each time; aim stays the centre ring.
		local_rot_deg.z = _rng.randf_range(-BOARD_LEAN_MAX_DEG, BOARD_LEAN_MAX_DEG)
	local_rot_deg.x = clampf(local_rot_deg.x, 0.0, BOARD_TIP_MAX_DEG)
	local_rot_deg.y = clampf(local_rot_deg.y, -BOARD_YAW_MAX_DEG, BOARD_YAW_MAX_DEG)
	_board_rot_deg = local_rot_deg
	_board_normal_spec = board_normal_spec_for(local_rot_deg)
	_elapsed_s = 0.0
	_nudge_s = 0.0
	_soft_hint_s = 0.0
	_lifetime_s = ZenoScoring.compute_lifetime_seconds(preset.target_lifetime_beats, _tempo().current_bpm) + REACH_TIME_BONUS_S
	# Any hand already sitting where the board appears must pull back before it can score.
	_hand_armed = {ZenoEnums.Hand.LEFT: false, ZenoEnums.Hand.RIGHT: false}

	var col := MINT_LEFT if _active_hand == ZenoEnums.Hand.LEFT else AMBER_RIGHT
	var board := KarateBoardProp.new()
	board.setup_board(col, "none")
	board.attach_center_target(minf(0.105, get_center_zone_radius_m() / (PRACTICE_BOARD_SCALE if practice_mode else 1.0)))
	if arena_root != null:
		arena_root.add_child(board)
	_set_node_world_pos(board, _hit_pos_spec)
	_set_node_world_rot(board, Vector3(
		deg_to_rad(local_rot_deg.x),
		body_frame.get_godot_yaw_rad() + deg_to_rad(local_rot_deg.y),
		deg_to_rad(local_rot_deg.z)
	))
	var final_scale := Vector3.ONE * (PRACTICE_BOARD_SCALE if practice_mode else 1.0)
	board.scale = final_scale
	if board.is_inside_tree():
		board.scale *= 0.45
		var tw := board.create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(board, "scale", final_scale, POP_IN_S)
	_active_board = board

func _roll_spot(side_sign: float, spread: float, depth: Vector2) -> Vector3:
	var z := _rng.randf_range(depth.x, depth.y)
	var x := 0.0
	var y := 0.0
	match _pattern:
		PATTERN_CROSS:
			x = -side_sign * _rng.randf_range(CROSS_X_MIN_M, lerpf(0.20, CROSS_X_MAX_M, spread))
			y = _rng.randf_range(0.0, lerpf(0.10, 0.16, spread))
		PATTERN_REACH:
			x = side_sign * _rng.randf_range(0.08, lerpf(0.18, 0.26, spread))
			y = _rng.randf_range(0.0, lerpf(0.10, 0.14, spread))
		PATTERN_HIGH:
			x = side_sign * _rng.randf_range(SIDE_MIDLINE_GAP_M, lerpf(0.12, 0.20, spread))
			y = _rng.randf_range(STRIKE_Y_HIGH_MIN_M, lerpf(0.19, STRIKE_Y_HIGH_MAX_M, spread))
		PATTERN_HOOK:
			x = side_sign * _rng.randf_range(0.18, lerpf(0.24, SIDE_OUTER_LIMIT_M, spread))
			y = _rng.randf_range(0.0, lerpf(0.08, 0.14, spread))
		PATTERN_UPPERCUT:
			x = side_sign * _rng.randf_range(0.07, lerpf(0.12, 0.20, spread))
			y = _rng.randf_range(0.08, lerpf(0.12, STRIKE_Y_MAX_M, spread))
		_:
			x = side_sign * _rng.randf_range(0.06, lerpf(0.16, 0.26, spread))
			y = _rng.randf_range(lerpf(0.02, STRIKE_Y_MIN_M, spread), lerpf(0.10, 0.16, spread))
	return Vector3(x, y, z)

## Keep a (possibly obstacle-shifted) spot on the pattern's side, in its height band, and with the
## palm (at contact) inside the calibrated arm length from the striking hand's shoulder. Out-of-reach
## boards come in a little; a Cross board also slides back toward the striking side, so it stays
## across the body but never needs more than a full arm.
func _constrain_spot(p: Vector3, side_sign: float) -> Vector3:
	var out := p
	var is_cross := _pattern == PATTERN_CROSS
	if is_cross:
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
	var palm_off := Vector3(0.0, 0.0, get_palm_to_board_m(_pattern))
	for i in range(64):
		if (out - palm_off).distance_to(shoulder) <= limit:
			break
		var can_pull_z := out.z > BOARD_Z_MIN_M + 1e-4
		var prev := out
		if can_pull_z and not (is_cross and i % 2 == 1):
			out.z = maxf(BOARD_Z_MIN_M, out.z - 0.015)
		elif is_cross:
			out.x = -side_sign * maxf(CROSS_X_MIN_M, absf(out.x) - 0.01)
		else:
			out.x = _clamp_to_hand_side(move_toward(out.x, shoulder.x, 0.01), side_sign)
		if out.is_equal_approx(prev):
			if is_cross and can_pull_z:
				out.z = maxf(BOARD_Z_MIN_M, out.z - 0.015)
			else:
				break
	return out

func _get_practice_instruction() -> String:
	return ZenoI18n.pick("Follow the left fist: pull back, then punch.", "Ikuti kepalan kiri: tarik, lalu pukul.") if practice_uses_left_hand() else \
		ZenoI18n.pick("Follow the right fist: pull back, then punch.", "Ikuti kepalan kanan: tarik, lalu pukul.")

func _target_hand_label() -> String:
	return ZenoI18n.pick("left", "kiri") if _active_hand == ZenoEnums.Hand.LEFT else ZenoI18n.pick("right", "kanan")

func _strike_board(hand: int, is_solid: bool) -> void:
	if practice_mode:
		practice_completed = true
		if _practice_guide != null:
			_practice_guide.hide()
		status_hint = ZenoI18n.pick("Movement detected!", "Gerakan terdeteksi!")
		_play_sfx("wood_crack")
	else:
		var res := _record_hit_and_notify(hand, _elapsed_s, _lifetime_s, is_solid)
		_tempo().record_target_outcome(true)
		var break_lbl := ZenoI18n.pick("Solid Break!", "Patahan Kuat!") if is_solid else ZenoI18n.pick("Clean Break!", "Patahan Rapi!")
		status_hint = _format_hit_status(break_lbl, res)
	_play_haptic("play_haptic_solid_strike" if is_solid else "play_haptic_light_strike", hand)
	if _active_board != null:
		_active_board.trigger_break()
		if not _active_board.is_inside_tree():
			_retire_node(_active_board)
		_active_board = null
	if not practice_mode:
		_beat_timer_s = maxf(0.18, _tempo().get_current_interval_seconds() * 0.25)

func simulate_auto_action() -> void:
	if practice_mode:
		return
	if _active_board == null:
		_spawn_board()
	_elapsed_s = 0.35
	_strike_board(_active_hand, true)
