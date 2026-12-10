class_name GameFlowController
extends Node

## Central state machine matching the ZenoFit v1.0 UI.pdf 11-screen flow:
## BOOT -> MAIN_MENU -> (EXERCISE_SELECT -> EXERCISE_PREVIEW | Quick Break)
##   -> ROUND_INTRO (3s) -> ROUND_PLAY (45s single / 30s x 5 Quick Break) -> ROUND_OUTRO (2s) -> RESULTS.

const ROUND_INTRO_SECONDS: float = 3.0
const SINGLE_EXERCISE_SECONDS: float = 45.0
const QUICK_BREAK_ROUND_SECONDS: float = 30.0
const ROUND_OUTRO_SECONDS: float = 2.0
## Timed rounds: when the clock hits 0 no new objects spawn and the live one (e.g. the last Board
## Smash board) is allowed to resolve (hit or miss). Main ends the round once the arena is idle;
## this cap is the hard fallback so a round can never hang.
const WIND_DOWN_MAX_SECONDS: float = 4.5
## Rep-based rounds (no visible timer) still end after this hidden cap so Quick Break never deadlocks.
const REP_ROUND_SAFETY_CAP_SECONDS: float = 180.0
const RESUME_COUNTDOWN_SECONDS: float = 3.0
const EXERCISE_PRACTICE_SUCCESS_SECONDS: float = 1.1
const TARGET_DISTANCE_OFFSET_MIN_M: float = -0.10
const TARGET_DISTANCE_OFFSET_MAX_M: float = 0.25

var current_state: int = ZenoEnums.AppState.BOOT
var state_before_pause: int = ZenoEnums.AppState.ROUND_PLAY
var return_state_from_settings: int = ZenoEnums.AppState.MAIN_MENU
var current_pause_reason: int = ZenoEnums.PauseReason.NONE
var pause_message: String = ""
var missing_controllers: int = ZenoEnums.MissingControllers.NONE

var has_valid_calibration: bool = false
var profile: ComfortProfile = ComfortProfile.create_default()
var body_frame: BodyFrame = BodyFrame.new()
var seat_anchor_local_spec: Vector3 = Vector3(0.0, 0.25, -0.08)
var seated_height_m: float = 1.18
var settings: Dictionary = {
	"language": ZenoI18n.LANG_EN,
	"difficulty": ZenoEnums.DifficultyTier.STANDARD,
	"hand_mode": ZenoEnums.HandMode.BOTH_HANDS,
	"haptics_enabled": true,
	"haptic_intensity": 1.0,
	"audio_volume": 0.8,
	"zeno_voice_enabled": true,
	"rest_reminder_minutes": 8.0,
	"hud_distance_m": 1.65,
	"hud_scale": 1.0,
	"target_distance_offset_m": 0.0,
	"board_smash_practice_completed": false,
	"completed_exercise_practices": {},
	"display_refresh_hz": 72,
	"body_weight_kg": 0
}

# Body weight (kg) for the calorie estimate. 0 in settings = not entered yet.
const BODY_WEIGHT_MIN_KG: int = 30
const BODY_WEIGHT_MAX_KG: int = 200
const BODY_WEIGHT_FALLBACK_KG: float = 65.0
const WEIGHT_INPUT_MAX_DIGITS: int = 3
var weight_input_buffer: String = ""
var weight_input_error: bool = false
var weight_input_destination: int = ZenoEnums.AppState.MAIN_MENU
var weight_input_return_state: int = ZenoEnums.AppState.MAIN_MENU

# Today's activity not yet written to disk (flushed when a round / practice ends).
var _pending_active_s: float = 0.0
var _pending_kcal: float = 0.0

# Active session & UI flow state
var selected_exercise_id: int = ZenoEnums.ExerciseId.BOARD_SMASH
var is_quick_break_mode: bool = false
var workout_mode: int = ZenoEnums.WorkoutMode.STANDARD
var mode_select_return_state: int = ZenoEnums.AppState.MAIN_MENU
var filter_category: int = ZenoEnums.ExerciseCategory.ALL
var tutorial_step: int = 0
var practice_from_preview: bool = false
var practice_feedback_remaining_s: float = 0.0
var practice_exercise_id: int = ZenoEnums.ExerciseId.BOARD_SMASH
var _practice_offered: Dictionary = {}
var session_lineup: Array[int] = []
var previous_session_lineup: Array[int] = []
var current_round_index: int = 0
var round_timer_s: float = 0.0
var session_elapsed_s: float = 0.0
var calibration_return_state: int = ZenoEnums.AppState.MAIN_MENU
var require_explicit_round_completion: bool = false
var round_winding_down: bool = false
var wind_down_elapsed_s: float = 0.0
var rep_round_elapsed_s: float = 0.0

# Resume countdown
var is_resume_counting_down: bool = false
var resume_countdown_remaining_s: float = 0.0

# Scoring & Personal Best
var session_score: int = 0
var last_session_rank: String = "C"
var is_new_personal_best: bool = false
var personal_best_score: int = 0
var round_scores: Array[int] = []
var covered_areas: Array[String] = []
var round_tracker: ZenoScoring.RoundScoreTracker = ZenoScoring.RoundScoreTracker.new()
var adaptive_tempo: AdaptiveTempo = AdaptiveTempo.new(60.0, 80.0)

var _fallback_save_svc: SaveServiceClass = null

func _get_save_service() -> SaveServiceClass:
	if is_inside_tree() and get_tree().root.has_node("SaveService"):
		return get_tree().root.get_node("SaveService") as SaveServiceClass
	if _fallback_save_svc == null:
		_fallback_save_svc = SaveServiceClass.new()
	return _fallback_save_svc

func _get_event_bus() -> Node:
	if is_inside_tree() and get_tree().root.has_node("EventBus"):
		return get_tree().root.get_node("EventBus")
	return null

func _get_platform() -> Node:
	if is_inside_tree() and get_tree().root.has_node("Platform"):
		return get_tree().root.get_node("Platform")
	return null

func _ready() -> void:
	var svc := _get_save_service()
	settings = svc.load_settings()
	ZenoI18n.set_language(String(settings.get("language", ZenoI18n.LANG_EN)))
	var plat_init := _get_platform()
	if plat_init != null and plat_init.has_method("set_display_refresh_hz"):
		plat_init.set_display_refresh_hz(float(settings.get("display_refresh_hz", 72)))
	var loaded_data := svc.try_load_calibration_profile()
	has_valid_calibration = bool(loaded_data.get("loaded", false))
	profile = loaded_data.get("profile", ComfortProfile.create_default())

func _exit_tree() -> void:
	if _fallback_save_svc != null:
		_fallback_save_svc.free()
		_fallback_save_svc = null

func complete_boot() -> void:
	_transition_to(ZenoEnums.AppState.MAIN_MENU)

func get_current_preset() -> DifficultyPreset:
	var tier := int(settings.get("difficulty", ZenoEnums.DifficultyTier.STANDARD))
	return DifficultyPreset.create_for_tier(tier)

func get_current_exercise_id() -> int:
	if current_round_index >= 0 and current_round_index < session_lineup.size():
		return session_lineup[current_round_index]
	return selected_exercise_id

func is_endless_mode() -> bool:
	return workout_mode == ZenoEnums.WorkoutMode.ENDLESS

func adjust_hud_distance(delta_m: float) -> float:
	var curr := float(settings.get("hud_distance_m", 1.65))
	var updated := clampf(curr + delta_m, 1.30, 2.20)
	settings["hud_distance_m"] = updated
	_get_save_service().save_settings(settings)
	return updated

func adjust_hud_scale(delta_scale: float) -> float:
	var curr := float(settings.get("hud_scale", 1.0))
	var updated := clampf(curr + delta_scale, 0.85, 1.20)
	settings["hud_scale"] = updated
	_get_save_service().save_settings(settings)
	return updated

func get_target_distance_offset_m() -> float:
	return clampf(float(settings.get("target_distance_offset_m", 0.0)), TARGET_DISTANCE_OFFSET_MIN_M, TARGET_DISTANCE_OFFSET_MAX_M)

func adjust_target_distance_offset(delta_m: float) -> float:
	var curr := get_target_distance_offset_m()
	var updated := snappedf(clampf(curr + delta_m, TARGET_DISTANCE_OFFSET_MIN_M, TARGET_DISTANCE_OFFSET_MAX_M), 0.01)
	settings["target_distance_offset_m"] = updated
	_get_save_service().save_settings(settings)
	return updated

func get_language() -> String:
	return ZenoI18n.normalize_language(String(settings.get("language", ZenoI18n.get_language())))

func set_language(lang: String) -> String:
	var normalized := ZenoI18n.set_language(lang)
	settings["language"] = normalized
	_get_save_service().save_settings(settings)
	var eb := _get_event_bus()
	if eb != null:
		eb.language_changed.emit(normalized)
	return normalized

func get_display_refresh_hz() -> int:
	return 90 if int(settings.get("display_refresh_hz", 72)) >= 85 else 72

func set_display_refresh_hz(hz: int) -> int:
	var normalized := 90 if hz >= 85 else 72
	settings["display_refresh_hz"] = normalized
	_get_save_service().save_settings(settings)
	var plat := _get_platform()
	if plat != null and plat.has_method("set_display_refresh_hz"):
		plat.set_display_refresh_hz(float(normalized))
	return normalized

func get_localized_covered_areas() -> Array[String]:
	var areas: Array[String] = []
	if not session_lineup.is_empty():
		var count := mini(session_lineup.size(), current_round_index + 1)
		for i in range(count):
			var area := ZenoEnums.get_exercise_area(session_lineup[i])
			if not areas.has(area):
				areas.append(area)
	if areas.is_empty() and not covered_areas.is_empty():
		return covered_areas
	if areas.is_empty():
		areas.append(ZenoI18n.pick("Upper Body", "Tubuh Bagian Atas"))
	return areas

# ==============================================================================
# UI Navigation Actions
# ==============================================================================

func open_exercise_select(category: int = ZenoEnums.ExerciseCategory.ALL) -> void:
	filter_category = category
	_transition_to(ZenoEnums.AppState.EXERCISE_SELECT)

func open_exercise_preview(exercise_id: int) -> void:
	selected_exercise_id = exercise_id
	is_quick_break_mode = false
	var eb := _get_event_bus()
	if eb != null:
		eb.mascot_demo_requested.emit(exercise_id)
	_transition_to(ZenoEnums.AppState.EXERCISE_PREVIEW)

func open_settings(from_state: int = -1) -> void:
	return_state_from_settings = from_state if from_state >= 0 else current_state
	_transition_to(ZenoEnums.AppState.SETTINGS)

func close_settings() -> void:
	if return_state_from_settings == ZenoEnums.AppState.PAUSED:
		_transition_to(ZenoEnums.AppState.PAUSED)
	else:
		_transition_to(ZenoEnums.AppState.MAIN_MENU)

func open_tutorial() -> void:
	tutorial_step = 0
	_transition_to(ZenoEnums.AppState.TUTORIAL)

func open_credits() -> void:
	_transition_to(ZenoEnums.AppState.CREDITS)

func request_exit_confirm() -> void:
	_transition_to(ZenoEnums.AppState.EXIT_CONFIRM)

func confirm_quit_application() -> void:
	if is_inside_tree():
		get_tree().quit()

func open_calibration(from_state: int = -1) -> void:
	calibration_return_state = from_state if from_state >= 0 else current_state
	_transition_to(ZenoEnums.AppState.CALIBRATION)

func on_calibration_finished(
	new_profile: ComfortProfile,
	new_body_frame: BodyFrame,
	new_seat_anchor: Vector3,
	new_seated_height_m: float = 1.18
) -> void:
	profile = new_profile
	body_frame = new_body_frame
	seat_anchor_local_spec = new_seat_anchor
	seated_height_m = new_seated_height_m
	has_valid_calibration = true
	settings["hand_mode"] = profile.get_effective_hand_mode(int(settings.get("hand_mode", ZenoEnums.HandMode.BOTH_HANDS)))
	var svc := _get_save_service()
	svc.save_calibration_profile(profile)
	svc.save_settings(settings)
	if calibration_return_state == ZenoEnums.AppState.SETTINGS:
		_transition_to(ZenoEnums.AppState.SETTINGS)
	else:
		_transition_to(ZenoEnums.AppState.MAIN_MENU)

# ==============================================================================
# Session & Round Lifecycle
# ==============================================================================

# ==============================================================================
# Body weight & daily activity (calorie estimate)
# ==============================================================================
func has_body_weight() -> bool:
	return int(settings.get("body_weight_kg", 0)) >= BODY_WEIGHT_MIN_KG

func get_body_weight_kg() -> float:
	return float(settings.get("body_weight_kg", 0)) if has_body_weight() else BODY_WEIGHT_FALLBACK_KG

func set_body_weight_kg(kg: int) -> bool:
	if kg < BODY_WEIGHT_MIN_KG or kg > BODY_WEIGHT_MAX_KG:
		return false
	settings["body_weight_kg"] = kg
	_get_save_service().save_settings(settings)
	return true

## Main Menu buttons: ask for body weight once before the first Quick Break / Library visit.
func request_quick_break_from_menu() -> void:
	if not has_body_weight():
		open_weight_input(ZenoEnums.AppState.MODE_SELECT, ZenoEnums.AppState.MAIN_MENU)
		return
	open_mode_select_for_quick_break()

func request_exercise_library_from_menu() -> void:
	if not has_body_weight():
		open_weight_input(ZenoEnums.AppState.EXERCISE_SELECT, ZenoEnums.AppState.MAIN_MENU)
		return
	open_exercise_select(ZenoEnums.ExerciseCategory.ALL)

func open_weight_input(destination: int, return_state: int) -> void:
	weight_input_destination = destination
	weight_input_return_state = return_state
	weight_input_buffer = str(int(settings.get("body_weight_kg", 0))) if has_body_weight() else ""
	weight_input_error = false
	_transition_to(ZenoEnums.AppState.WEIGHT_INPUT)

func weight_input_press_digit(digit: int) -> void:
	if digit < 0 or digit > 9 or weight_input_buffer.length() >= WEIGHT_INPUT_MAX_DIGITS:
		return
	if weight_input_buffer.is_empty() and digit == 0:
		return
	weight_input_buffer += str(digit)
	weight_input_error = false

func weight_input_backspace() -> void:
	if not weight_input_buffer.is_empty():
		weight_input_buffer = weight_input_buffer.substr(0, weight_input_buffer.length() - 1)
	weight_input_error = false

## Saves the typed weight and continues to the screen the player was heading to.
func confirm_weight_input() -> bool:
	if weight_input_buffer.is_empty() or not set_body_weight_kg(int(weight_input_buffer)):
		weight_input_error = true
		return false
	weight_input_error = false
	match weight_input_destination:
		ZenoEnums.AppState.MODE_SELECT:
			open_mode_select_for_quick_break()
		ZenoEnums.AppState.EXERCISE_SELECT:
			open_exercise_select(ZenoEnums.ExerciseCategory.ALL)
		ZenoEnums.AppState.SETTINGS:
			_transition_to(ZenoEnums.AppState.SETTINGS)
		_:
			_transition_to(ZenoEnums.AppState.MAIN_MENU)
	return true

func cancel_weight_input() -> void:
	weight_input_error = false
	if weight_input_return_state == ZenoEnums.AppState.SETTINGS:
		_transition_to(ZenoEnums.AppState.SETTINGS)
	else:
		_transition_to(ZenoEnums.AppState.MAIN_MENU)

## kcal = MET x 3.5 x weight(kg) / 200 per minute (ACSM equation).
static func estimate_kcal(met: float, weight_kg: float, seconds: float) -> float:
	return met * 3.5 * weight_kg / 200.0 * (seconds / 60.0)

func _accumulate_activity(dt: float, exercise_id: int) -> void:
	_pending_active_s += dt
	_pending_kcal += estimate_kcal(ZenoEnums.get_exercise_met(exercise_id), get_body_weight_kg(), dt)

func _flush_daily_activity(sessions_finished: int = 0) -> void:
	if _pending_active_s <= 0.0 and sessions_finished <= 0:
		return
	_get_save_service().add_daily_activity(_pending_active_s, _pending_kcal, sessions_finished)
	_pending_active_s = 0.0
	_pending_kcal = 0.0

## Today's sessions / minutes / kcal, including time not yet flushed to disk.
func get_today_activity() -> Dictionary:
	var day := _get_save_service().get_daily_activity()
	if _pending_active_s > 0.0:
		var saved_s := float(day["minutes"]) * 60.0
		day["minutes"] = int(floor((saved_s + _pending_active_s) / 60.0))
		day["kcal"] = int(round(float(day["kcal"]) + _pending_kcal))
	return day

func open_mode_select_for_quick_break() -> void:
	is_quick_break_mode = true
	mode_select_return_state = ZenoEnums.AppState.MAIN_MENU
	_transition_to(ZenoEnums.AppState.MODE_SELECT)

func open_mode_select_for_exercise(exercise_id: int) -> void:
	selected_exercise_id = exercise_id
	is_quick_break_mode = false
	mode_select_return_state = ZenoEnums.AppState.EXERCISE_PREVIEW
	var eb := _get_event_bus()
	if eb != null:
		eb.mascot_demo_requested.emit(exercise_id)
	_transition_to(ZenoEnums.AppState.MODE_SELECT)

func close_mode_select() -> void:
	if mode_select_return_state == ZenoEnums.AppState.EXERCISE_PREVIEW:
		open_exercise_preview(selected_exercise_id)
	else:
		_transition_to(ZenoEnums.AppState.MAIN_MENU)

func start_selected_workout(mode: int) -> void:
	workout_mode = ZenoEnums.WorkoutMode.ENDLESS if mode == ZenoEnums.WorkoutMode.ENDLESS else ZenoEnums.WorkoutMode.STANDARD
	begin_session()

func start_single_exercise(exercise_id: int, mode: int = ZenoEnums.WorkoutMode.STANDARD) -> void:
	selected_exercise_id = exercise_id
	is_quick_break_mode = false
	workout_mode = ZenoEnums.WorkoutMode.ENDLESS if mode == ZenoEnums.WorkoutMode.ENDLESS else ZenoEnums.WorkoutMode.STANDARD
	begin_session()

func start_quick_break(mode: int = ZenoEnums.WorkoutMode.STANDARD) -> void:
	is_quick_break_mode = true
	workout_mode = ZenoEnums.WorkoutMode.ENDLESS if mode == ZenoEnums.WorkoutMode.ENDLESS else ZenoEnums.WorkoutMode.STANDARD
	begin_session()

func begin_session() -> void:
	missing_controllers = ZenoEnums.MissingControllers.NONE
	current_pause_reason = ZenoEnums.PauseReason.NONE
	_transition_to(ZenoEnums.AppState.SESSION_START)
	var preset := get_current_preset()
	adaptive_tempo = AdaptiveTempo.new(preset.start_tempo_bpm, preset.max_tempo_bpm)
	round_tracker.reset()
	session_score = 0
	last_session_rank = "C"
	is_new_personal_best = false
	round_scores.clear()
	covered_areas.clear()
	session_elapsed_s = 0.0
	current_round_index = 0
	_practice_offered.clear()

	if is_quick_break_mode:
		session_lineup = SessionDraw.draw_quick_break_mix(previous_session_lineup)
		previous_session_lineup = session_lineup.duplicate()
	else:
		session_lineup = [selected_exercise_id]

	_enter_round_intro(0)

func _reset_round_end_state() -> void:
	require_explicit_round_completion = false
	round_winding_down = false
	wind_down_elapsed_s = 0.0
	rep_round_elapsed_s = 0.0

func _enter_round_intro(round_idx: int) -> void:
	_reset_round_end_state()
	current_round_index = round_idx
	var ex := get_current_exercise_id()
	var area := ZenoEnums.get_exercise_area(ex)
	if not covered_areas.has(area):
		covered_areas.append(area)
	if not _practice_offered.has(ex) and not is_exercise_practice_completed(ex):
		_practice_offered[ex] = true
		_open_exercise_practice(ex, false)
		return
	_start_round_countdown()

func _start_round_countdown() -> void:
	round_timer_s = ROUND_INTRO_SECONDS
	_transition_to(ZenoEnums.AppState.ROUND_INTRO)
	var eb := _get_event_bus()
	if eb != null:
		eb.mascot_demo_requested.emit(get_current_exercise_id())

func replay_exercise_practice() -> void:
	if current_state == ZenoEnums.AppState.EXERCISE_PREVIEW:
		_open_exercise_practice(selected_exercise_id, true)

func _open_exercise_practice(exercise_id: int, from_preview: bool) -> void:
	practice_exercise_id = exercise_id
	practice_from_preview = from_preview
	practice_feedback_remaining_s = 0.0
	_transition_to(ZenoEnums.AppState.EXERCISE_PRACTICE)
	var eb := _get_event_bus()
	if eb != null:
		eb.mascot_demo_requested.emit(exercise_id)

func is_exercise_practice_completed(exercise_id: int) -> bool:
	if exercise_id == ZenoEnums.ExerciseId.BOARD_SMASH and bool(settings.get("board_smash_practice_completed", false)):
		return true
	var completed: Dictionary = settings.get("completed_exercise_practices", {})
	return bool(completed.get(str(exercise_id), false))

func complete_exercise_practice() -> void:
	if current_state != ZenoEnums.AppState.EXERCISE_PRACTICE or practice_feedback_remaining_s > 0.0:
		return
	if not is_exercise_practice_completed(practice_exercise_id):
		var completed: Dictionary = settings.get("completed_exercise_practices", {})
		completed[str(practice_exercise_id)] = true
		settings["completed_exercise_practices"] = completed
		_get_save_service().save_settings(settings)
	practice_feedback_remaining_s = EXERCISE_PRACTICE_SUCCESS_SECONDS

func leave_exercise_practice() -> void:
	if current_state != ZenoEnums.AppState.EXERCISE_PRACTICE:
		return
	var return_to_preview := practice_from_preview
	practice_from_preview = false
	practice_feedback_remaining_s = 0.0
	if return_to_preview:
		open_exercise_preview(practice_exercise_id)
	else:
		_start_round_countdown()

func cancel_paused_exercise_practice() -> void:
	if current_state != ZenoEnums.AppState.PAUSED or state_before_pause != ZenoEnums.AppState.EXERCISE_PRACTICE:
		return
	if practice_from_preview:
		is_resume_counting_down = false
		current_pause_reason = ZenoEnums.PauseReason.NONE
		practice_from_preview = false
		practice_feedback_remaining_s = 0.0
		open_exercise_preview(practice_exercise_id)
	else:
		return_to_main_menu()

func get_active_round_play_seconds() -> float:
	return QUICK_BREAK_ROUND_SECONDS if is_quick_break_mode else SINGLE_EXERCISE_SECONDS

func advance_round_timer(dt: float) -> void:
	var eb := _get_event_bus()
	var plat := _get_platform()
	if current_state == ZenoEnums.AppState.PAUSED:
		if is_resume_counting_down:
			resume_countdown_remaining_s -= dt
			if eb != null:
				eb.resume_countdown_tick.emit(maxf(0.0, resume_countdown_remaining_s))
			if resume_countdown_remaining_s <= 0.0:
				is_resume_counting_down = false
				current_pause_reason = ZenoEnums.PauseReason.NONE
				if plat != null:
					plat.set_passthrough(false)
				_transition_to(state_before_pause)
		return

	if current_state == ZenoEnums.AppState.EXERCISE_PRACTICE:
		_accumulate_activity(dt, practice_exercise_id)
		if practice_feedback_remaining_s > 0.0:
			practice_feedback_remaining_s = maxf(0.0, practice_feedback_remaining_s - dt)
			if practice_feedback_remaining_s == 0.0:
				leave_exercise_practice()
	elif current_state == ZenoEnums.AppState.ROUND_INTRO:
		round_timer_s -= dt
		if round_timer_s <= 0.0:
			round_timer_s = 0.0 if (is_endless_mode() and not is_quick_break_mode) else get_active_round_play_seconds()
			_transition_to(ZenoEnums.AppState.ROUND_PLAY)
			if eb != null:
				eb.round_started.emit(current_round_index, get_current_exercise_id())

	elif current_state == ZenoEnums.AppState.ROUND_PLAY:
		session_elapsed_s += dt
		_accumulate_activity(dt, get_current_exercise_id())
		if is_endless_mode() and not is_quick_break_mode:
			# Single-exercise Endless: no countdown or cap; workout runs continuously until paused.
			round_timer_s = session_elapsed_s
		elif require_explicit_round_completion:
			# Rep/set-based round: no countdown, it ends when the mechanic reports completion.
			rep_round_elapsed_s += dt
			if rep_round_elapsed_s >= REP_ROUND_SAFETY_CAP_SECONDS:
				_finish_current_round()
		elif round_winding_down:
			wind_down_elapsed_s += dt
			if wind_down_elapsed_s >= WIND_DOWN_MAX_SECONDS:
				_finish_current_round()
		else:
			round_timer_s -= dt
			if round_timer_s <= 0.0:
				round_timer_s = 0.0
				round_winding_down = true
				wind_down_elapsed_s = 0.0

	elif current_state == ZenoEnums.AppState.ROUND_OUTRO:
		round_timer_s -= dt
		if round_timer_s <= 0.0:
			if is_endless_mode() and is_quick_break_mode and current_round_index + 1 >= session_lineup.size():
				var last_ex := session_lineup[session_lineup.size() - 1] if not session_lineup.is_empty() else -1
				var next_batch := SessionDraw.draw_endless_quick_break_batch(last_ex, previous_session_lineup)
				previous_session_lineup = next_batch.duplicate()
				session_lineup.append_array(next_batch)
			if current_round_index + 1 < session_lineup.size():
				_enter_round_intro(current_round_index + 1)
			elif is_endless_mode():
				_enter_round_intro(current_round_index)
			else:
				finish_session_to_results()

## Desktop "Next" / KEY_N: skip the intro countdown or end the current round right away.
func skip_current_phase() -> void:
	if current_state == ZenoEnums.AppState.EXERCISE_PRACTICE:
		leave_exercise_practice()
	elif current_state == ZenoEnums.AppState.ROUND_INTRO:
		round_timer_s = 0.01
	elif current_state == ZenoEnums.AppState.ROUND_PLAY:
		_finish_current_round()

func complete_active_round() -> void:
	if current_state == ZenoEnums.AppState.ROUND_PLAY:
		_finish_current_round()

func _finish_current_round() -> void:
	_reset_round_end_state()
	if is_endless_mode():
		session_score = 0
		var eb_endless := _get_event_bus()
		if eb_endless != null:
			eb_endless.round_ended.emit(current_round_index, get_current_exercise_id(), 0)
		round_timer_s = ROUND_OUTRO_SECONDS
		_transition_to(ZenoEnums.AppState.ROUND_OUTRO)
		return
	var prev_sum := 0
	for s in round_scores:
		prev_sum += s
	var this_round_pts := maxi(0, round_tracker.combo_total_score - prev_sum)
	round_scores.append(this_round_pts)
	session_score = round_tracker.combo_total_score
	var eb := _get_event_bus()
	if eb != null:
		eb.round_ended.emit(current_round_index, get_current_exercise_id(), this_round_pts)
	round_timer_s = ROUND_OUTRO_SECONDS
	_transition_to(ZenoEnums.AppState.ROUND_OUTRO)

func pause_session(reason: int, message: String = "") -> bool:
	if current_state != ZenoEnums.AppState.ROUND_INTRO \
		and current_state != ZenoEnums.AppState.ROUND_PLAY \
		and current_state != ZenoEnums.AppState.ROUND_OUTRO \
		and current_state != ZenoEnums.AppState.EXERCISE_PRACTICE:
		return false
	state_before_pause = current_state
	current_pause_reason = reason
	pause_message = ZenoI18n.get_pause_message(reason) if message.is_empty() else message
	is_resume_counting_down = false
	var plat := _get_platform()
	if reason == ZenoEnums.PauseReason.AUTO_PAUSE_LAP and plat != null:
		plat.set_passthrough(true)
	_transition_to(ZenoEnums.AppState.PAUSED)
	var eb := _get_event_bus()
	if eb != null:
		eb.session_paused.emit(reason, pause_message)
	return true

func request_resume_with_countdown() -> void:
	if current_state != ZenoEnums.AppState.PAUSED or is_resume_counting_down \
		or missing_controllers != ZenoEnums.MissingControllers.NONE:
		return
	is_resume_counting_down = true
	resume_countdown_remaining_s = RESUME_COUNTDOWN_SECONDS

func update_missing_controllers(mask: int) -> void:
	missing_controllers = mask
	if mask != ZenoEnums.MissingControllers.NONE and is_resume_counting_down:
		is_resume_counting_down = false
		resume_countdown_remaining_s = 0.0

func is_tracking_recovery_preview() -> bool:
	return current_state == ZenoEnums.AppState.PAUSED and current_pause_reason == ZenoEnums.PauseReason.INPUT_LOST \
		and is_resume_counting_down and missing_controllers == ZenoEnums.MissingControllers.NONE

func finish_session_to_results() -> void:
	_flush_daily_activity(1)
	is_resume_counting_down = false
	current_pause_reason = ZenoEnums.PauseReason.NONE
	var plat := _get_platform()
	if plat != null:
		plat.set_passthrough(false)
	if is_endless_mode():
		round_tracker.reset()
		session_score = 0
		last_session_rank = "-"
		is_new_personal_best = false
		personal_best_score = 0
		_transition_to(ZenoEnums.AppState.RESULTS)
		return
	session_score = round_tracker.combo_total_score
	var acc := round_tracker.get_accuracy_percent()
	last_session_rank = ZenoScoring.compute_rank(acc)
	var svc := _get_save_service()
	var key := "quick_break" if is_quick_break_mode else ("ex_%d" % selected_exercise_id)
	var pb_res := svc.update_personal_best(key, session_score, acc, last_session_rank)
	is_new_personal_best = bool(pb_res.get("is_new_best", false))
	personal_best_score = int(pb_res.get("new_best", session_score))
	var record := {
		"dateUtc": Time.get_datetime_string_from_system(true) + "Z",
		"mode": "Quick Break" if is_quick_break_mode else ZenoEnums.get_exercise_title(selected_exercise_id),
		"inputMode": ZenoEnums.get_input_label(),
		"difficulty": get_current_preset().preset_name,
		"durationSeconds": snappedf(session_elapsed_s, 0.1),
		"hits": round_tracker.hits,
		"misses": round_tracker.misses,
		"accuracyPercent": snappedf(acc, 0.1),
		"score": session_score,
		"rank": last_session_rank,
		"isNewPersonalBest": is_new_personal_best
	}
	svc.append_session_record(record, 30)
	_transition_to(ZenoEnums.AppState.RESULTS)

func return_to_main_menu() -> void:
	_reset_round_end_state()
	is_resume_counting_down = false
	current_pause_reason = ZenoEnums.PauseReason.NONE
	practice_from_preview = false
	practice_feedback_remaining_s = 0.0
	var plat := _get_platform()
	if plat != null:
		plat.set_passthrough(false)
	_transition_to(ZenoEnums.AppState.MAIN_MENU)

func _transition_to(next_state: int) -> void:
	var prev := current_state
	current_state = next_state
	if prev == ZenoEnums.AppState.ROUND_PLAY or prev == ZenoEnums.AppState.EXERCISE_PRACTICE:
		_flush_daily_activity()
	var eb := _get_event_bus()
	if eb != null:
		eb.state_changed.emit(prev, next_state)
