class_name ShoulderPressMechanic
extends DirectionalTwoSetMechanic

## Shoulder Press (Shoulders & Triceps — Two-Set Vertical Box Hit + Mechanical Tension).
## Set 1: Upward Movement (shoulder height -> overhead).
## Set 2: Downward Movement (overhead -> shoulder height).

func _get_set_direction_label(set_num: int) -> String:
	if set_num == 1:
		return ZenoI18n.pick("Upward Movement", "Dorong ke Atas")
	return ZenoI18n.pick("Downward Movement", "Turun ke Bawah")

func _get_initial_cue() -> String:
	return ZenoI18n.pick(
		"Set 1: Hold hands at shoulder height, then press upward",
		"Set 1: Posisikan tangan setinggi bahu, lalu dorong ke atas"
	)

## Real presses start wide (elbows out, hands outside the shoulders) and drive straight up.
## The path is vertical (no sideways slant) and a little wider than shoulder width.
const PRESS_WIDTH_OUTSIDE_SHOULDER_M: float = 0.11
const PRESS_TOP_INWARD_M: float = 0.03

func _build_calibrated_waypoints() -> void:
	_use_box_targets = true
	var k := clampf(preset.reach_factor_k, 0.35, ComfortProfile.MAX_REACH_FACTOR_K)
	var dist_off := get_target_distance_offset_m()
	_left_waypoints = _build_press_line(ZenoEnums.Hand.LEFT, -1.0, k, dist_off)
	_right_waypoints = _build_press_line(ZenoEnums.Hand.RIGHT, 1.0, k, dist_off)

func _build_press_line(hand: int, side_sign: float, k: float, dist_off: float) -> Array[Vector3]:
	var sh := profile.get_shoulder_local(hand)
	var arm := profile.get_arm_length_m(hand)
	var z := clampf(clampf(profile.get_reach_forward_m(hand) * k * 0.85, 0.36, 0.46) + dist_off, 0.26, 0.68)
	var y_low := clampf(sh.y + 0.0, -0.04, 0.16)
	var y_high := clampf(sh.y + arm * k * 0.66, y_low + 0.22, 0.50)
	var x_low := sh.x + side_sign * PRESS_WIDTH_OUTSIDE_SHOULDER_M
	var x_high := x_low - side_sign * PRESS_TOP_INWARD_M
	var pts: Array[Vector3] = []
	for i in range(3):
		var t := float(i) / 2.0
		pts.append(Vector3(lerpf(x_low, x_high, t), lerpf(y_low, y_high, t), z))
	return pts

## End target: a glass fūrin (wind chime) — press up and ring it; lowering returns to the start.
func _get_target_prop_path() -> String:
	return ZenPropTarget.FURIN_GLB_PATH

func _get_target_prop_scale() -> float:
	return 1.0
