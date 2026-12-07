class_name ReachDiagnostics
extends RefCounted
## Logcat-only reach diagnostics (`adb logcat -s godot | grep "\[Reach\]"`). Nothing here is shown
## inside VR. It prints the calibrated body numbers, the targets each round places (distance from the
## shoulder as a fraction of arm length, elevation angle, desk-zone hits) and how far the real hands
## travelled, so headset play-tests can be compared against the reach rules in ComfortProfile.

const TAG := "[Reach] "
const SNAPSHOT_INTERVAL_S := 4.0

var _round_name: String = ""
var _snapshot_timer_s: float = 0.0
var _last_snapshot: String = ""
var _hand_max_frac := {0: 0.0, 1: 0.0}
var _hand_max_elev := {0: -90.0, 1: -90.0}
var _hand_min_z := {0: INF, 1: INF}
var _hand_desk_frames := {0: 0, 1: 0}
var _hand_frames := {0: 0, 1: 0}

static func hand_for_point(p: Vector3) -> int:
	return ZenoEnums.Hand.LEFT if p.x < 0.0 else ZenoEnums.Hand.RIGHT

static func hand_label(hand: int) -> String:
	return "L" if hand == ZenoEnums.Hand.LEFT else "R"

## Arm elevation above horizontal, measured from the shoulder (90 = straight up).
static func elevation_deg(profile: ComfortProfile, hand: int, p: Vector3) -> float:
	var v := p - profile.get_shoulder_local(hand)
	if v.length() < 0.001:
		return 0.0
	return rad_to_deg(asin(clampf(v.y / v.length(), -1.0, 1.0)))

## Distance from the shoulder divided by the calibrated arm length (1.0 = fully straight arm).
static func reach_fraction(profile: ComfortProfile, hand: int, p: Vector3) -> float:
	var arm := maxf(0.05, maxf(profile.get_arm_length_m(hand), profile.get_overhead_reach_m(hand)))
	return p.distance_to(profile.get_shoulder_local(hand)) / arm

static func describe_profile(profile: ComfortProfile) -> String:
	if profile == null:
		return TAG + "profile=null"
	var desk := "desk=off"
	if profile.desk_enabled:
		desk = "desk top=%.2f edge=%.2f%s" % [profile.desk_top_y_m, profile.desk_edge_z_m, "" if profile.desk_calibrated else " (default)"]
	return TAG + "profile shoulder y=%.2f z=%.2f%s | arm L=%.2f R=%.2f | overhead L=%.2f R=%.2f | %s" % [
		profile.shoulder_height_m,
		profile.shoulder_forward_m,
		"" if profile.shoulder_calibrated else " (default)",
		profile.get_arm_length_m(ZenoEnums.Hand.LEFT),
		profile.get_arm_length_m(ZenoEnums.Hand.RIGHT),
		profile.get_overhead_reach_m(ZenoEnums.Hand.LEFT),
		profile.get_overhead_reach_m(ZenoEnums.Hand.RIGHT),
		desk
	]

## One-line summary of target points (chest-local SpecSpace): nearest/farthest depth, highest
## elevation, largest reach fraction and how many sit inside the desk zone.
static func describe_targets(profile: ComfortProfile, points: Array[Vector3]) -> String:
	if profile == null or points.is_empty():
		return "targets=0"
	var min_z := INF
	var max_z := -INF
	var max_elev := -90.0
	var max_frac := 0.0
	var desk_hits := 0
	for p in points:
		var hand := hand_for_point(p)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
		max_elev = maxf(max_elev, elevation_deg(profile, hand, p))
		max_frac = maxf(max_frac, reach_fraction(profile, hand, p))
		if profile.is_in_desk_zone(p):
			desk_hits += 1
	return "targets=%d z=%.2f..%.2f maxElev=%.0fdeg maxReach=%.0f%% deskZone=%d" % [
		points.size(), min_z, max_z, max_elev, max_frac * 100.0, desk_hits
	]

func begin_round(exercise_name: String, profile: ComfortProfile) -> void:
	_round_name = exercise_name
	_snapshot_timer_s = 0.6
	_last_snapshot = ""
	for h in [0, 1]:
		_hand_max_frac[h] = 0.0
		_hand_max_elev[h] = -90.0
		_hand_min_z[h] = INF
		_hand_desk_frames[h] = 0
		_hand_frames[h] = 0
	print(TAG + "round start: " + exercise_name)
	print(describe_profile(profile))

func update_round(delta: float, profile: ComfortProfile, mechanic: MechanicBase, left_hand: Vector3, right_hand: Vector3, left_ok: bool, right_ok: bool) -> void:
	if profile == null or mechanic == null:
		return
	if left_ok:
		_track_hand(profile, ZenoEnums.Hand.LEFT, left_hand)
	if right_ok:
		_track_hand(profile, ZenoEnums.Hand.RIGHT, right_hand)
	_snapshot_timer_s -= delta
	if _snapshot_timer_s > 0.0:
		return
	_snapshot_timer_s = SNAPSHOT_INTERVAL_S
	var line := describe_targets(profile, mechanic.get_reach_debug_points())
	if line != _last_snapshot:
		_last_snapshot = line
		print(TAG + _round_name + " " + line)

func end_round(profile: ComfortProfile) -> void:
	if _round_name == "" or profile == null:
		return
	var parts: Array[String] = []
	for h in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		if int(_hand_frames[h]) == 0:
			continue
		parts.append("%s maxReach=%.0f%% maxElev=%.0fdeg minZ=%.2f deskZone=%.0f%%" % [
			hand_label(h),
			float(_hand_max_frac[h]) * 100.0,
			float(_hand_max_elev[h]),
			float(_hand_min_z[h]),
			100.0 * float(_hand_desk_frames[h]) / float(_hand_frames[h])
		])
	print(TAG + _round_name + " hands: " + (" | ".join(parts) if not parts.is_empty() else "no tracking"))
	_round_name = ""

func _track_hand(profile: ComfortProfile, hand: int, p: Vector3) -> void:
	_hand_frames[hand] = int(_hand_frames[hand]) + 1
	_hand_max_frac[hand] = maxf(float(_hand_max_frac[hand]), reach_fraction(profile, hand, p))
	_hand_max_elev[hand] = maxf(float(_hand_max_elev[hand]), elevation_deg(profile, hand, p))
	_hand_min_z[hand] = minf(float(_hand_min_z[hand]), p.z)
	if profile.is_in_desk_zone(p):
		_hand_desk_frames[hand] = int(_hand_desk_frames[hand]) + 1
