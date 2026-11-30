class_name BicepCurlMechanic
extends DirectionalTwoSetMechanic

## Bicep Curl (Biceps — Two-Set Elbow Flexion/Extension Target Hit + Mechanical Tension).
## Set 1: Elbow Flexion (lowered arm -> shoulder level).
## Set 2: Elbow Extension (shoulder level -> lowered arm).

func _get_set_direction_label(set_num: int) -> String:
	if set_num == 1:
		return ZenoI18n.pick("Elbow Flexion", "Tekuk Siku")
	return ZenoI18n.pick("Elbow Extension", "Luruskan Siku")

func _get_initial_cue() -> String:
	return ZenoI18n.pick(
		"Set 1: Elbows at your sides, arms almost straight down, then curl up to the shoulders",
		"Set 1: Siku di samping badan, lengan hampir lurus ke bawah, lalu tekuk naik ke bahu"
	)

## Curl arc around a fixed elbow beside the ribs: starts with the arm almost straight down
## (hand low and slightly forward — still above a typical desk edge and inside the headset's
## hand-tracking view), finishes with the hand up near the shoulder.
const ELBOW_DROP_BELOW_SHOULDER_M: float = 0.26
const ELBOW_FORWARD_M: float = 0.08
const CURL_START_DEG: float = 55.0
const CURL_END_DEG: float = 150.0

func _build_calibrated_waypoints() -> void:
	_use_box_targets = false
	_left_waypoints = _build_curl_arc(profile.get_shoulder_local(ZenoEnums.Hand.LEFT), profile.get_arm_length_m(ZenoEnums.Hand.LEFT), -1.0)
	_right_waypoints = _build_curl_arc(profile.get_shoulder_local(ZenoEnums.Hand.RIGHT), profile.get_arm_length_m(ZenoEnums.Hand.RIGHT), 1.0)

func _build_curl_arc(shoulder: Vector3, arm_len: float, side_sign: float) -> Array[Vector3]:
	var dist_off := get_target_distance_offset_m()
	var forearm := clampf(arm_len * 0.50, 0.25, 0.34)
	var elbow := Vector3(shoulder.x + side_sign * 0.03, shoulder.y - ELBOW_DROP_BELOW_SHOULDER_M, ELBOW_FORWARD_M + dist_off * 0.5)
	var pts: Array[Vector3] = []
	for i in range(6):
		var t := float(i) / 5.0
		# theta = angle of the forearm from straight down, swinging forward and up.
		var th := deg_to_rad(lerpf(CURL_START_DEG, CURL_END_DEG, t))
		pts.append(elbow + Vector3(0.0, -cos(th) * forearm, sin(th) * forearm))
	return pts

## End target: a matcha chawan (tea bowl) — curl it up to the shoulder as if lifting it to drink.
func _get_target_prop_path() -> String:
	return ZenPropTarget.CHAWAN_GLB_PATH

func _get_target_prop_scale() -> float:
	return 0.9
