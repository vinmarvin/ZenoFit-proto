class_name LateralRaiseMechanic
extends DirectionalTwoSetMechanic

## Lateral Raise (Lateral Deltoid — Two-Set Side Raise/Lower Box Hit + Mechanical Tension).
## Set 1: Raising Movement (beside hips -> shoulder height).
## Set 2: Lowering Movement (shoulder height -> beside hips).

func _get_set_direction_label(set_num: int) -> String:
	if set_num == 1:
		return ZenoI18n.pick("Raising Movement", "Angkat Samping")
	return ZenoI18n.pick("Lowering Movement", "Turunkan Perlahan")

func _get_initial_cue() -> String:
	return ZenoI18n.pick(
		"Set 1: Arms down by your sides, then lift them out in a wide arc to shoulder height",
		"Set 1: Lengan di sisi tubuh, lalu angkat keluar membentuk busur lebar setinggi bahu"
	)

## Real lateral raise: a straight arm swings out and up around the shoulder, in the scapular
## plane (~25 deg forward of pure sideways, so the path stays in view), from beside the hip to
## shoulder height. The corridor is a bit wider than the presses because the hand sits far
## from the body and tracking there is noisier.
const SCAPULAR_PLANE_DEG: float = 25.0
const RAISE_START_DEG: float = 32.0
const RAISE_END_DEG: float = 85.0
const HAND_FORWARD_BIAS_M: float = 0.06
const LATERAL_TOLERANCE_BONUS_M: float = 0.04

func _get_tension_tolerance_m() -> float:
	return super._get_tension_tolerance_m() + LATERAL_TOLERANCE_BONUS_M

func _build_calibrated_waypoints() -> void:
	_use_box_targets = true
	_left_waypoints = _build_lateral_arc(profile.get_shoulder_local(ZenoEnums.Hand.LEFT), profile.get_arm_length_m(ZenoEnums.Hand.LEFT), -1.0)
	_right_waypoints = _build_lateral_arc(profile.get_shoulder_local(ZenoEnums.Hand.RIGHT), profile.get_arm_length_m(ZenoEnums.Hand.RIGHT), 1.0)

func _build_lateral_arc(shoulder: Vector3, arm_len: float, side_sign: float) -> Array[Vector3]:
	var reach := clampf(arm_len * 0.80, 0.38, 0.68)
	var plane := deg_to_rad(SCAPULAR_PLANE_DEG)
	var z_base := HAND_FORWARD_BIAS_M + get_target_distance_offset_m()
	var pts: Array[Vector3] = []
	for i in range(6):
		var t := float(i) / 5.0
		var th := deg_to_rad(lerpf(RAISE_START_DEG, RAISE_END_DEG, t))
		var out := sin(th) * reach
		pts.append(Vector3(
			shoulder.x + side_sign * out * cos(plane),
			shoulder.y - cos(th) * reach,
			clampf(z_base + out * sin(plane), 0.04, 0.60)
		))
	return pts

## Held prop: a short white-oak wooden sword in each hand, blade pointing forward (slightly up)
## the whole way, so both blades rise level with the shoulders at the top of the raise.
const SWORD_PITCH_DEG: float = 10.0

func _get_held_sword_wood() -> int:
	return WoodenSwordProp.Wood.WHITE_OAK

func _sword_blade_dir_spec(_hand: int, _hand_spec: Vector3) -> Vector3:
	var p := deg_to_rad(SWORD_PITCH_DEG)
	return Vector3(0.0, sin(p), cos(p))
