class_name TwoSetTensionMechanic
extends MechanicBase

## Shared base for two-set upper-body exercises with Mechanical Tension Line/Zone.
## Handles Set 1 -> calm transition -> Set 2 -> completion, plus hand-mode filtering
## and tension quality scoring so no two-set logic is duplicated across exercises.

## Reps per set for a single-exercise round (~45-60 s); Quick Break uses
## ZenoEnums.TWO_SET_REPS_QUICK_BREAK (~30 s). Read it via get_reps_per_set().
const REPS_PER_SET: int = ZenoEnums.TWO_SET_REPS_SINGLE
const SET_TRANSITION_SECONDS: float = 1.6
const TENSION_BASE_TOLERANCE_M: float = 0.12

var current_set: int = 1
var reps_in_set: int = 0
var _in_set_transition: bool = false
var _next_set: int = 2
var _transition_timer_s: float = 0.0
var _completed: bool = false

var _left_tension_guide: MechanicalTensionGuide = null
var _right_tension_guide: MechanicalTensionGuide = null

var _tension_frames_total: int = 0
var _tension_frames_in_zone: int = 0
var _last_left_in_zone: bool = true
var _last_right_in_zone: bool = true

func has_two_set_completion() -> bool:
	return true

func is_exercise_completed() -> bool:
	if is_unbounded_endless():
		return false
	return _completed

func get_reps_per_set() -> int:
	return ZenoEnums.get_two_set_reps(_is_quick_break())

func get_rep_progress() -> Vector2i:
	var per := get_reps_per_set()
	if is_unbounded_endless():
		return Vector2i(per if _in_set_transition else reps_in_set, per)
	if _completed:
		return Vector2i(per * 2, per * 2)
	var done := reps_in_set if current_set == 1 else per + reps_in_set
	if _in_set_transition:
		done = per
	return Vector2i(done, per * 2)

func get_set_display_text() -> String:
	if not is_unbounded_endless() and _completed:
		return ZenoI18n.pick("Set 2 / 2  •  Complete!", "Set 2 / 2  •  Selesai!")
	if _in_set_transition:
		var done_set := 2 if _next_set == 1 else 1
		return ZenoI18n.pick(
			"Set %d Complete  •  Next: Set %d (%s)",
			"Set %d Selesai  •  Lanjut: Set %d (%s)"
		) % [done_set, _next_set, _get_set_direction_label(_next_set)]
	if is_unbounded_endless():
		return "Endless  •  Set %d: %s (%d/%d)" % [current_set, _get_set_direction_label(current_set), reps_in_set, get_reps_per_set()]
	return "Set %d / 2  •  %s (%d/%d)" % [current_set, _get_set_direction_label(current_set), reps_in_set, get_reps_per_set()]

func _get_set_direction_label(_set_num: int) -> String:
	return ZenoI18n.pick("Active Movement", "Gerakan Aktif")

func _on_set_changed(_new_set: int) -> void:
	pass

func _reset_two_set_state() -> void:
	current_set = 1
	reps_in_set = 0
	_in_set_transition = false
	_next_set = 2
	_transition_timer_s = 0.0
	_completed = false
	_tension_frames_total = 0
	_tension_frames_in_zone = 0
	_last_left_in_zone = true
	_last_right_in_zone = true

func _get_tension_tolerance_m() -> float:
	return get_effective_hit_radius(TENSION_BASE_TOLERANCE_M)

func _uses_left_hand() -> bool:
	return hand_mode != ZenoEnums.HandMode.RIGHT_ONLY and profile.left_enabled

func _uses_right_hand() -> bool:
	return hand_mode != ZenoEnums.HandMode.LEFT_ONLY and profile.right_enabled

func _step_transition(dt: float) -> bool:
	if not _in_set_transition:
		return false
	_transition_timer_s -= dt
	if _transition_timer_s <= 0.0:
		_in_set_transition = false
		current_set = _next_set
		reps_in_set = 0
		_reset_tension_accumulator()
		_on_set_changed(current_set)
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.LEFT)
		_play_haptic("play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
	return true

func _reset_tension_accumulator() -> void:
	_tension_frames_total = 0
	_tension_frames_in_zone = 0

func _record_tension_sample(in_zone: bool) -> void:
	_tension_frames_total += 1
	if in_zone:
		_tension_frames_in_zone += 1

func _get_tension_quality_ratio() -> float:
	if _tension_frames_total <= 0:
		return 1.0
	return float(_tension_frames_in_zone) / float(_tension_frames_total)

func _complete_rep(hand: int, elapsed_s: float, rep_label: String) -> void:
	var quality := _get_tension_quality_ratio()
	var high_tension := quality >= 0.65
	var bonus := 35 if high_tension else 0
	var res := _record_hit_and_notify(hand, elapsed_s, 3.0, high_tension, bonus)
	_play_haptic("play_haptic_solid_strike" if high_tension else "play_haptic_light_touch", ZenoEnums.Hand.LEFT)
	_play_haptic("play_haptic_solid_strike" if high_tension else "play_haptic_light_touch", ZenoEnums.Hand.RIGHT)
	_reset_tension_accumulator()

	reps_done += 1
	reps_in_set += 1
	if reps_in_set >= get_reps_per_set():
		if current_set == 1:
			_in_set_transition = true
			_next_set = 2
			_transition_timer_s = SET_TRANSITION_SECONDS
			spawn_celebration_vfx(false)
			status_hint = ZenoI18n.pick(
				"Set 1 Complete! Get ready for Set 2: %s",
				"Set 1 Selesai! Bersiap untuk Set 2: %s"
			) % _get_set_direction_label(2)
		elif is_unbounded_endless():
			_in_set_transition = true
			_next_set = 1
			_transition_timer_s = SET_TRANSITION_SECONDS
			spawn_celebration_vfx(false)
			status_hint = ZenoI18n.pick(
				"Set 2 Complete! Cycling back to Set 1: %s",
				"Set 2 Selesai! Kembali ke Set 1: %s"
			) % _get_set_direction_label(1)
		else:
			_completed = true
			spawn_celebration_vfx(true)
			status_hint = _format_hit_status(
				ZenoI18n.pick("Both sets complete! Great form!", "Kedua set selesai! Gerakan bagus!"),
				res
			)
	else:
		var form_tag := ZenoI18n.pick("Great Tension!", "Ritme Mantap!") if high_tension else ZenoI18n.pick("Stay on the tension line", "Tetap ikuti garis cahaya")
		status_hint = _format_hit_status("%s (%d/%d) • %s" % [rep_label, reps_in_set, get_reps_per_set(), form_tag], res)

func clear_arena() -> void:
	if _left_tension_guide != null:
		_left_tension_guide.retire()
		_left_tension_guide = null
	if _right_tension_guide != null:
		_right_tension_guide.retire()
		_right_tension_guide = null
	super.clear_arena()

