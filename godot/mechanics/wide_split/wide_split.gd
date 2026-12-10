class_name WideSplitMechanic
extends MechanicBase

## Wide Split (Chest Opener & Upper Back — Twin KarateBoard.glb in scapular plane).
## Cup both hands around the chi orb (orb_of_chi.glb) in front of the chest to gather chi,
## then open both arms wide to shatter the two plain wooden side boards.
## Hand poses: cupped while gathering, clenched fists once the orb is full (release toward the
## boards), back to the player's own hand pose after the boards break.

const CHI_COLOR := Color(0.45, 0.72, 1.0)
const CENTER_PRIME_GAP_M: float = 0.30
const PRIME_HOLD_REQUIRED_S: float = 0.45
const SPLIT_HEIGHT_TOL_M: float = 0.28
const RESPAWN_DELAY_S: float = 0.70
## Chi orb sits where hands naturally meet in front of the chest (closer than the boards).
const ORB_RADIUS_M: float = 0.085
const ORB_Y_M: float = 0.02
const ORB_BASE_Z_M: float = 0.30
const ORB_GATHER_RADIUS_M: float = 0.17
## OrbCharge.ogg swells to its peak ~1.55 s in, then decays. Playback starts part-way in so the
## peak lands exactly when the gather completes (PRIME_HOLD_REQUIRED_S after the hands arrive);
## the decay tail then rings under the "chi full" aura.
const ORB_CHARGE_SFX := "orb_charge"
const ORB_CHARGE_SFX_PEAK_S: float = 1.55
const ORB_CHARGE_SFX_CANCEL_FADE_S: float = 0.18
const ORB_CHARGE_SFX_RELEASE_FADE_S: float = 0.10

var _left_board: KarateBoardProp = null
var _right_board: KarateBoardProp = null
var _chi_orb: ChiOrbProp = null
var _orb_pos_spec: Vector3 = Vector3(0.0, ORB_Y_M, ORB_BASE_Z_M)
var _targets: Dictionary = {}
var _primed: bool = false
var _in_center: bool = false
var _prime_hold_s: float = 0.0
var _respawn_timer_s: float = 0.0
var _cycle_elapsed_s: float = 0.0
var _charge_sfx_active: bool = false

func _recompute_targets() -> void:
	_targets = MechanicsMath.wide_split_compute_targets(
		profile.shoulder_width_m,
		minf(profile.left_arm_length_m, profile.right_arm_length_m),
		preset.reach_factor_k,
		20.0
	)
	var lp: Vector3 = _targets["left_pos"]
	var rp: Vector3 = _targets["right_pos"]
	var z_adj := clampf(lp.z + 0.05 + get_target_distance_offset_m(), 0.30, 0.72)
	_targets["left_pos"] = Vector3(lp.x, lp.y, z_adj)
	_targets["right_pos"] = Vector3(rp.x, rp.y, z_adj)
	_orb_pos_spec = Vector3(0.0, ORB_Y_M, clampf(ORB_BASE_Z_M + get_target_distance_offset_m(), 0.24, 0.50))

func get_orb_position_spec() -> Vector3:
	return _orb_pos_spec

func get_hand_pose_override() -> int:
	if _respawn_timer_s > 0.0:
		return HAND_POSE_NONE
	if _primed:
		return HAND_POSE_FIST
	if _in_center:
		return HAND_POSE_CUP
	return HAND_POSE_NONE

func get_practice_hand_position(hand: int, phase: float) -> Vector3:
	var is_left := hand == ZenoEnums.Hand.LEFT
	var gather := _orb_pos_spec + Vector3(-0.065 if is_left else 0.065, 0.0, 0.0)
	var board: Vector3 = _targets["left_pos" if is_left else "right_pos"]
	return gather.lerp(board, practice_motion_progress(phase))

func _on_start() -> void:
	_primed = false
	_in_center = false
	_prime_hold_s = 0.0
	_respawn_timer_s = 0.0
	_cycle_elapsed_s = 0.0
	_recompute_targets()

	_chi_orb = ChiOrbProp.new()
	if arena_root != null:
		arena_root.add_child(_chi_orb)
	_chi_orb.setup(ORB_RADIUS_M)
	_set_node_world_pos(_chi_orb, _orb_pos_spec)
	_chi_orb.rotation.y = body_frame.get_godot_yaw_rad()

	_spawn_pair()

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_recompute_targets()
	if _chi_orb != null:
		_set_node_world_pos(_chi_orb, _orb_pos_spec)
	if _left_board != null:
		_set_node_world_pos(_left_board, _targets["left_pos"])
	if _right_board != null:
		_set_node_world_pos(_right_board, _targets["right_pos"])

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
	if is_exercise_completed():
		status_hint = ZenoI18n.pick("Chest opened! Let your arms rest", "Dada terbuka! Istirahatkan lengan")
		return
	if _respawn_timer_s > 0.0:
		_respawn_timer_s -= dt
		if _respawn_timer_s <= 0.0:
			_spawn_pair()
		return

	_cycle_elapsed_s += dt
	var target_span := float(_targets.get("target_span", 0.72)) * 0.86
	var lp: Vector3 = _targets["left_pos"]
	var eval := MechanicsMath.wide_split_step_charge(
		curr_left_local_spec, curr_right_local_spec, _prime_hold_s, _primed, dt,
		CENTER_PRIME_GAP_M, PRIME_HOLD_REQUIRED_S, target_span, lp.y, SPLIT_HEIGHT_TOL_M, hand_mode,
		_orb_pos_spec, ORB_GATHER_RADIUS_M
	)
	var was_primed := _primed
	_prime_hold_s = float(eval["hold_s"])
	_primed = bool(eval["primed"])
	_in_center = bool(eval["in_center"])
	var charge_ratio := float(eval["charge_ratio"])
	if _chi_orb != null:
		_chi_orb.set_charge(charge_ratio, _primed)
	_update_charge_sfx(charge_ratio)

	if _primed and not was_primed:
		spawn_prime_vfx(_orb_pos_spec, CHI_COLOR)
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT)
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
		status_hint = ZenoI18n.pick("Chi full! Move out toward the board.", "Chi penuh! Rentangkan lengan ke arah papan.") if practice_mode and hand_mode != ZenoEnums.HandMode.BOTH_HANDS else \
			ZenoI18n.pick("Chi full! Make fists and open both arms wide to break the boards!", "Chi penuh! Kepalkan tangan lalu rentangkan lengan lebar ke papan!")
	elif not _primed:
		if _in_center:
			status_hint = ZenoI18n.pick("Gathering chi... %.0f%%", "Mengumpulkan chi... %.0f%%") % clampf(charge_ratio * 100.0, 0.0, 100.0)
		else:
			status_hint = _get_gather_instruction()

	if bool(eval["split_complete"]):
		_trigger_split_hit()

## Start the charge swell when the hands reach the orb, fade it if they leave before it is full,
## and let it ring out once primed (it is cut short when the boards break).
func _update_charge_sfx(charge_ratio: float) -> void:
	if _primed:
		return
	if _in_center and not _charge_sfx_active:
		_charge_sfx_active = true
		_play_sfx(ORB_CHARGE_SFX, 0, get_charge_sfx_start_s(charge_ratio))
	elif not _in_center and _charge_sfx_active:
		_charge_sfx_active = false
		_stop_sfx(ORB_CHARGE_SFX, ORB_CHARGE_SFX_CANCEL_FADE_S)

## Sample offset for a gather that is already `charge_ratio` complete (resumed gathers start later).
func get_charge_sfx_start_s(charge_ratio: float) -> float:
	var remaining_s := (1.0 - clampf(charge_ratio, 0.0, 1.0)) * PRIME_HOLD_REQUIRED_S
	return maxf(0.0, ORB_CHARGE_SFX_PEAK_S - remaining_s)

func is_charge_sfx_active() -> bool:
	return _charge_sfx_active

func _spawn_pair() -> void:
	_primed = false
	_in_center = false
	_prime_hold_s = 0.0
	_cycle_elapsed_s = 0.0
	if _chi_orb != null:
		_chi_orb.visible = true
		_chi_orb.set_charge(0.0, false)
	var lp: Vector3 = _targets["left_pos"]
	var rp: Vector3 = _targets["right_pos"]

	if hand_mode != ZenoEnums.HandMode.RIGHT_ONLY:
		_left_board = KarateBoardProp.new()
		_left_board.setup_board(Color.WHITE, "none", false)
		if arena_root != null:
			arena_root.add_child(_left_board)
		_set_node_world_pos(_left_board, lp)
		_left_board.rotation.y = body_frame.get_godot_yaw_rad() + deg_to_rad(72.0)

	if hand_mode != ZenoEnums.HandMode.LEFT_ONLY:
		_right_board = KarateBoardProp.new()
		_right_board.setup_board(Color.WHITE, "none", false)
		if arena_root != null:
			arena_root.add_child(_right_board)
		_set_node_world_pos(_right_board, rp)
		_right_board.rotation.y = body_frame.get_godot_yaw_rad() - deg_to_rad(72.0)

	status_hint = _get_gather_instruction()

func _get_gather_instruction() -> String:
	if practice_mode and hand_mode != ZenoEnums.HandMode.BOTH_HANDS:
		return ZenoI18n.pick("Bring your hand to the chi orb.", "Bawa tangan ke orb chi.")
	return ZenoI18n.pick("Bring both hands to the chi orb in front of your chest", "Bawa kedua tangan ke orb chi di depan dada")

func _trigger_split_hit() -> void:
	var res := _record_hit_and_notify(ZenoEnums.Hand.RIGHT, minf(_cycle_elapsed_s, 1.8), 2.5, true)
	_play_haptic("play_haptic_solid_strike", ZenoEnums.Hand.LEFT)
	_play_haptic("play_haptic_solid_strike", ZenoEnums.Hand.RIGHT)
	status_hint = _format_hit_status("Wide Split!", res)
	_count_rep()
	if _left_board != null:
		spawn_hit_vfx(_targets["left_pos"], CHI_COLOR)
		_left_board.trigger_break()
		if not _left_board.is_inside_tree():
			_retire_node(_left_board)
		_left_board = null
	if _right_board != null:
		spawn_hit_vfx(_targets["right_pos"], CHI_COLOR)
		_right_board.trigger_break()
		if not _right_board.is_inside_tree():
			_retire_node(_right_board)
		_right_board = null
	_primed = false
	_in_center = false
	_prime_hold_s = 0.0
	if _charge_sfx_active:
		_charge_sfx_active = false
		_stop_sfx(ORB_CHARGE_SFX, ORB_CHARGE_SFX_RELEASE_FADE_S)
	if _chi_orb != null:
		_chi_orb.set_charge(0.0, false)
	_respawn_timer_s = RESPAWN_DELAY_S

func simulate_auto_action() -> void:
	if _left_board == null and _right_board == null:
		_spawn_pair()
	_trigger_split_hit()

func stop_sustained_audio() -> void:
	if _charge_sfx_active:
		_charge_sfx_active = false
		_stop_sfx(ORB_CHARGE_SFX, ORB_CHARGE_SFX_CANCEL_FADE_S)

func clear_arena() -> void:
	stop_sustained_audio()
	_left_board = null
	_right_board = null
	_chi_orb = null
	super.clear_arena()
