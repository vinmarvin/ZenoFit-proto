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
## Outward tilt of the held blade (fraction of unit length) so it never crosses the face.
const SWORD_SPLAY: float = 0.35
## The curl-end ghost sits beside the head: draw it smaller so it reads as a hint, not a wall.
const SWORD_GHOST_SCALE: float = 0.7

func _build_calibrated_waypoints() -> void:
	_use_box_targets = false
	_left_waypoints = _build_curl_arc(profile.get_shoulder_local(ZenoEnums.Hand.LEFT), profile.get_arm_length_m(ZenoEnums.Hand.LEFT), -1.0)
	_right_waypoints = _build_curl_arc(profile.get_shoulder_local(ZenoEnums.Hand.RIGHT), profile.get_arm_length_m(ZenoEnums.Hand.RIGHT), 1.0)

func _build_curl_arc(shoulder: Vector3, arm_len: float, side_sign: float) -> Array[Vector3]:
	var dist_off := get_target_distance_offset_m()
	var forearm := clampf(arm_len * 0.50, 0.25, 0.34)
	var elbow := Vector3(shoulder.x + side_sign * 0.03, shoulder.y - ELBOW_DROP_BELOW_SHOULDER_M, ELBOW_FORWARD_M + dist_off * 0.5)
	_elbow_spec[0 if side_sign < 0.0 else 1] = elbow
	# Low points that would reach over the desk are pulled back in front of the desk edge by
	# DirectionalTwoSetMechanic._apply_desk_clearance(), so the curl keeps its full range.
	var start_deg := CURL_START_DEG
	var pts: Array[Vector3] = []
	for i in range(6):
		var t := float(i) / 5.0
		# theta = angle of the forearm from straight down, swinging forward and up.
		var th := deg_to_rad(lerpf(start_deg, CURL_END_DEG, t))
		pts.append(elbow + Vector3(0.0, -cos(th) * forearm, sin(th) * forearm))
	return pts

## Held prop: a short red-oak wooden sword in each hand. Gripped the usual way, the blade stands
## at right angles to the forearm in the arm's swing plane: forward with the arm low, upright at a
## 90 deg elbow, resting back over the shoulder at the full curl. The forearm is measured from the
## same fixed elbow the curl arc uses, so the blade follows the real hand.
var _elbow_spec := {0: Vector3.ZERO, 1: Vector3.ZERO}

func _sword_ghost_scale() -> float:
	return SWORD_GHOST_SCALE

func _get_held_sword_wood() -> int:
	return WoodenSwordProp.Wood.RED_OAK

func _sword_blade_dir_spec(hand: int, hand_spec: Vector3) -> Vector3:
	var elbow: Vector3 = _elbow_spec[0 if hand == ZenoEnums.Hand.LEFT else 1]
	var f := hand_spec - elbow
	f.x = 0.0
	if f.length() < 0.02:
		return Vector3(0.0, 0.0, 1.0)
	var blade := f.normalized().cross(Vector3.RIGHT).normalized()
	# Splay the blade a little away from the head so the curl-top pose clears the face.
	var outward := -1.0 if hand == ZenoEnums.Hand.LEFT else 1.0
	return (blade + Vector3(outward * SWORD_SPLAY, 0.0, 0.0)).normalized()
