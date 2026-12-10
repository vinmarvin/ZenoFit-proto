class_name SaveServiceClass
extends Node

## Local JSON persistence for comfort calibration profile, session history, personal bests, and settings.
## Uses user:// by default, falling back to /tmp/zenofit_userdata/ in headless sandbox runs.

var base_dir: String = "user://"

func _init(p_base_dir: String = "user://") -> void:
	base_dir = p_base_dir
	if not base_dir.ends_with("/"):
		base_dir += "/"

func _resolve_writable_dir() -> String:
	var probe_path := base_dir + ".write_probe"
	var f := FileAccess.open(probe_path, FileAccess.WRITE)
	if f != null:
		f.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(probe_path))
		return base_dir
	var fallback := "/tmp/zenofit_userdata/"
	DirAccess.make_dir_recursive_absolute(fallback)
	base_dir = fallback
	return base_dir

func get_calibration_path() -> String:
	return _resolve_writable_dir() + "calibration_profile.json"

func get_sessions_path() -> String:
	return _resolve_writable_dir() + "sessions.json"

func get_settings_path() -> String:
	return _resolve_writable_dir() + "settings.json"

func get_personal_best_path() -> String:
	return _resolve_writable_dir() + "personal_best.json"

func save_calibration_profile(profile: ComfortProfile) -> bool:
	var path := get_calibration_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(profile.to_dict(), "\t"))
	f.close()
	return true

func try_load_calibration_profile() -> Dictionary:
	var path := get_calibration_path()
	if not FileAccess.file_exists(path):
		return {"loaded": false, "profile": ComfortProfile.create_default()}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"loaded": false, "profile": ComfortProfile.create_default()}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		return {"loaded": true, "profile": ComfortProfile.from_dict(parsed)}
	return {"loaded": false, "profile": ComfortProfile.create_default()}

func append_session_record(record: Dictionary, max_history: int = 30) -> bool:
	var sessions := load_recent_sessions(max_history * 2)
	sessions.push_front(record)
	while sessions.size() > max_history:
		sessions.pop_back()
	var path := get_sessions_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(sessions, "\t"))
	f.close()
	return true

func load_recent_sessions(limit: int = 20) -> Array:
	var path := get_sessions_path()
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_ARRAY:
		var arr: Array = parsed
		if arr.size() > limit:
			return arr.slice(0, limit)
		return arr
	return []

func get_weekly_stats() -> Dictionary:
	var sessions := load_recent_sessions(30)
	var pb := load_personal_best()
	var total_sec := 0.0
	for s in sessions:
		if typeof(s) == TYPE_DICTIONARY:
			total_sec += float(s.get("durationSeconds", 0.0))
	return {
		"sessions_count": sessions.size(),
		"total_minutes": int(round(total_sec / 60.0)),
		"best_score": int(pb.get("overall_best_score", 0)),
		"best_rank": String(pb.get("overall_best_rank", "C"))
	}

func get_daily_activity_path() -> String:
	return _resolve_writable_dir() + "daily_activity.json"

## Local calendar date (YYYY-MM-DD) used as the key for daily activity.
static func today_key() -> String:
	return Time.get_date_string_from_system(false)

func _load_daily_activity() -> Dictionary:
	var path := get_daily_activity_path()
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

## Adds moving time, estimated kcal and finished sessions to one day (default: today).
## Keeps only the latest `keep_days` days on disk.
func add_daily_activity(active_seconds: float, kcal: float, sessions_finished: int = 0, date_key: String = "", keep_days: int = 30) -> Dictionary:
	var key := date_key if not date_key.is_empty() else today_key()
	var all := _load_daily_activity()
	var day: Dictionary = all.get(key, {}) if all.get(key, {}) is Dictionary else {}
	day["active_seconds"] = snappedf(float(day.get("active_seconds", 0.0)) + maxf(0.0, active_seconds), 0.1)
	day["kcal"] = snappedf(float(day.get("kcal", 0.0)) + maxf(0.0, kcal), 0.01)
	day["sessions"] = int(day.get("sessions", 0)) + maxi(0, sessions_finished)
	all[key] = day
	var keys := all.keys()
	keys.sort()
	while keys.size() > keep_days:
		all.erase(keys.pop_front())
	var f := FileAccess.open(get_daily_activity_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(all, "\t"))
		f.close()
	return day

## {"sessions": int, "minutes": int, "kcal": int} for one day (default: today); zeros if nothing yet.
func get_daily_activity(date_key: String = "") -> Dictionary:
	var key := date_key if not date_key.is_empty() else today_key()
	var day = _load_daily_activity().get(key, {})
	if not day is Dictionary:
		day = {}
	return {
		"sessions": int(day.get("sessions", 0)),
		"minutes": int(floor(float(day.get("active_seconds", 0.0)) / 60.0)),
		"kcal": int(round(float(day.get("kcal", 0.0))))
	}

func save_settings(settings_dict: Dictionary) -> bool:
	var path := get_settings_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(settings_dict, "\t"))
	f.close()
	return true

func load_settings() -> Dictionary:
	var defaults := {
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
	var path := get_settings_path()
	if not FileAccess.file_exists(path):
		return defaults
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return defaults
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		for k in parsed.keys():
			if defaults.has(k):
				defaults[k] = parsed[k]
	defaults["language"] = ZenoI18n.normalize_language(String(defaults.get("language", ZenoI18n.LANG_EN)))
	if not defaults["completed_exercise_practices"] is Dictionary:
		defaults["completed_exercise_practices"] = {}
	defaults["display_refresh_hz"] = 90 if int(defaults.get("display_refresh_hz", 72)) >= 85 else 72
	return defaults

func load_personal_best() -> Dictionary:
	var path := get_personal_best_path()
	if not FileAccess.file_exists(path):
		return {"overall_best_score": 0, "overall_best_rank": "C", "records": {}}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"overall_best_score": 0, "overall_best_rank": "C", "records": {}}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		var out: Dictionary = parsed
		if not out.has("records"):
			out["records"] = {}
		return out
	return {"overall_best_score": 0, "overall_best_rank": "C", "records": {}}

func update_personal_best(
	key_id: String,
	score: int,
	accuracy_percent: float,
	rank: String
) -> Dictionary:
	var pb := load_personal_best()
	var records: Dictionary = pb.get("records", {})
	var prev_entry: Dictionary = records.get(key_id, {})
	var prev_best := int(prev_entry.get("best_score", 0))
	var is_new_best := score > prev_best
	var new_best := maxi(prev_best, score)
	if is_new_best or not records.has(key_id):
		records[key_id] = {
			"best_score": new_best,
			"best_rank": rank if is_new_best else String(prev_entry.get("best_rank", rank)),
			"best_accuracy": maxf(accuracy_percent, float(prev_entry.get("best_accuracy", 0.0)))
		}
	pb["records"] = records
	var overall_prev := int(pb.get("overall_best_score", 0))
	if score > overall_prev:
		pb["overall_best_score"] = score
		pb["overall_best_rank"] = rank
	var path := get_personal_best_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(pb, "\t"))
		f.close()
	return {
		"is_new_best": is_new_best,
		"previous_best": prev_best,
		"new_best": new_best,
		"best_rank": String(records[key_id].get("best_rank", rank))
	}

func delete_all_saved_data() -> void:
	var paths: Array[String] = [get_calibration_path(), get_sessions_path(), get_settings_path(), get_personal_best_path(), get_daily_activity_path()]
	for p: String in paths:
		if FileAccess.file_exists(p):
			var abs_p: String = ProjectSettings.globalize_path(p) if (p.begins_with("user://") or p.begins_with("res://")) else p
			DirAccess.remove_absolute(abs_p)
