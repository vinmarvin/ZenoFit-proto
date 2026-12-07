class_name CalibrationController
extends RefCounted

## Streamlined 3-step seated comfort calibration (~20 s) plus 1-tap Main Menu recenter.
## Steps: 1. Seat Anchor -> 2. Comfort Reach (Left forward, Right forward, Both arms up)
## -> 3. Desk & Lap (palms on the desk edge, then hands in the lap).
## The forward + overhead captures give the real shoulder height and overhead reach; the desk
## capture gives the desk zone that targets must stay out of (ComfortProfile.clear_desk_zone).

var working_profile: ComfortProfile
var current_body_frame: BodyFrame
var seat_anchor_local_spec: Vector3 = Vector3(0.0, 0.25, -0.08)
var seated_height_m: float = 1.18
var current_step: int = ZenoEnums.CalibrationStep.SEAT_ANCHOR
var _reach_left_captured: bool = false
## Sub-captures: COMFORT_REACH 0 = left forward, 1 = right forward, 2 = both arms overhead;
## LAP_ZONE 0 = desk edge, 1 = lap.
var _reach_sub: int = 0
var _lap_sub: int = 0
var _left_forward_local: Vector3 = Vector3(-0.20, 0.0, 0.60)
var _right_forward_local: Vector3 = Vector3(0.20, 0.0, 0.60)

func _init(p_profile: ComfortProfile = null) -> void:
	working_profile = p_profile if p_profile != null else ComfortProfile.create_default()
	current_body_frame = BodyFrame.new()

func start_calibration() -> void:
	current_step = ZenoEnums.CalibrationStep.SEAT_ANCHOR
	_reach_left_captured = false
	_reach_sub = 0
	_lap_sub = 0

func is_capturing_overhead() -> bool:
	return current_step == ZenoEnums.CalibrationStep.COMFORT_REACH and _reach_sub == 2

func is_capturing_desk() -> bool:
	return current_step == ZenoEnums.CalibrationStep.LAP_ZONE and _lap_sub == 0

func _enter_reach() -> void:
	_reach_left_captured = false
	_reach_sub = 0
	current_step = ZenoEnums.CalibrationStep.COMFORT_REACH

func _enter_lap() -> void:
	_lap_sub = 0
	current_step = ZenoEnums.CalibrationStep.LAP_ZONE

func quick_recenter_seat(head_pos_spec: Vector3, head_fwd_spec: Vector3) -> BodyFrame:
	seated_height_m = clampf(head_pos_spec.y, 0.70, 1.80)
	current_body_frame = BodyFrame.rebuild_from_head_and_offset(
		head_pos_spec,
		head_fwd_spec,
		working_profile.chest_offset_from_head_m
	)
	seat_anchor_local_spec = current_body_frame.to_local_spec(head_pos_spec)
	return current_body_frame

func get_step_index() -> int:
	match current_step:
		ZenoEnums.CalibrationStep.SEAT_ANCHOR: return 1
		ZenoEnums.CalibrationStep.COMFORT_REACH: return 2
		ZenoEnums.CalibrationStep.LAP_ZONE: return 3
		_: return 3

func get_step_title() -> String:
	match current_step:
		ZenoEnums.CalibrationStep.SEAT_ANCHOR:
			return ZenoI18n.pick("Seated Posture", "Postur Duduk")
		ZenoEnums.CalibrationStep.COMFORT_REACH:
			if _reach_sub == 0:
				return ZenoI18n.pick("Comfortable Reach (Left)", "Jangkauan Nyaman (Kiri)")
			if _reach_sub == 1:
				return ZenoI18n.pick("Comfortable Reach (Right)", "Jangkauan Nyaman (Kanan)")
			return ZenoI18n.pick("Overhead Reach", "Jangkauan ke Atas")
		ZenoEnums.CalibrationStep.LAP_ZONE:
			if _lap_sub == 0:
				return ZenoI18n.pick("Desk Edge", "Tepi Meja")
			return ZenoI18n.pick("Rest & Lap Zone", "Posisi Istirahat & Pangkuan")
		_:
			return ZenoI18n.pick("Calibration Ready", "Kalibrasi Siap")

func get_step_instruction() -> String:
	match current_step:
		ZenoEnums.CalibrationStep.SEAT_ANCHOR:
			return ZenoI18n.pick(
				"Sit naturally upright and look straight ahead, then confirm your seated height.",
				"Duduk tegak alami dan lihat lurus ke depan, lalu konfirmasi tinggi dudukmu."
			)
		ZenoEnums.CalibrationStep.COMFORT_REACH:
			if _reach_sub == 0:
				return ZenoI18n.pick(
					"Extend your LEFT arm straight forward at shoulder height, as far as is comfortable, then confirm (or Skip for Right-Only).",
					"Julurkan tangan KIRI lurus ke depan setinggi bahu, sejauh nyaman, lalu konfirmasi (atau Lewati untuk Tangan Kanan saja)."
				)
			if _reach_sub == 1:
				return ZenoI18n.pick(
					"Extend your RIGHT arm straight forward at shoulder height, as far as is comfortable, then confirm (or Skip for Left-Only).",
					"Julurkan tangan KANAN lurus ke depan setinggi bahu, sejauh nyaman, lalu konfirmasi (atau Lewati untuk Tangan Kiri saja)."
				)
			return ZenoI18n.pick(
				"Raise both arms straight up overhead, as high as is comfortable, then confirm.",
				"Angkat kedua tangan lurus ke atas kepala, setinggi yang nyaman, lalu konfirmasi."
			)
		ZenoEnums.CalibrationStep.LAP_ZONE:
			if _lap_sub == 0:
				return ZenoI18n.pick(
					"Rest both palms on the front edge of your desk, then confirm. No desk? Tap Skip.",
					"Letakkan kedua telapak tangan di tepi depan mejamu, lalu konfirmasi. Tidak pakai meja? Tekan Lewati."
				)
			return ZenoI18n.pick(
				"Rest both hands naturally in your lap and confirm. This enables gentle hands-down Auto-Pause.",
				"Istirahatkan kedua tangan di pangkuan lalu konfirmasi untuk mengaktifkan Jeda Otomatis."
			)
		_:
			return ZenoI18n.pick(
				"Your comfort reach envelope is ready.",
				"Batas jangkauan nyamanmu sudah siap."
			)

func confirm_current_step(
	head_pos_spec: Vector3,
	head_fwd_spec: Vector3,
	left_hand_spec: Vector3,
	right_hand_spec: Vector3
) -> bool:
	match current_step:
		ZenoEnums.CalibrationStep.SEAT_ANCHOR:
			quick_recenter_seat(head_pos_spec, head_fwd_spec)
			_enter_reach()
			return false

		ZenoEnums.CalibrationStep.COMFORT_REACH:
			if _reach_sub == 0:
				var local_l := current_body_frame.to_local_spec(left_hand_spec)
				working_profile.left_enabled = true
				working_profile.left_reach_forward_m = clampf(maxf(0.35, local_l.z), 0.30, 0.85)
				var arm_l := local_l.distance_to(working_profile.left_shoulder_local_m)
				working_profile.left_arm_length_m = clampf(maxf(0.45, arm_l), 0.35, 0.85)
				working_profile.left_overhead_reach_m = working_profile.left_arm_length_m
				_left_forward_local = local_l
				_reach_left_captured = true
				_reach_sub = 1
				return false
			elif _reach_sub == 1:
				var local_r := current_body_frame.to_local_spec(right_hand_spec)
				working_profile.right_enabled = true
				working_profile.right_reach_forward_m = clampf(maxf(0.35, local_r.z), 0.30, 0.85)
				var arm_r := local_r.distance_to(working_profile.right_shoulder_local_m)
				working_profile.right_arm_length_m = clampf(maxf(0.45, arm_r), 0.35, 0.85)
				working_profile.right_overhead_reach_m = working_profile.right_arm_length_m
				_right_forward_local = local_r
				_reach_sub = 2
				return false
			else:
				working_profile.apply_reach_captures(
					_left_forward_local, _right_forward_local,
					current_body_frame.to_local_spec(left_hand_spec), current_body_frame.to_local_spec(right_hand_spec),
					working_profile.left_enabled, working_profile.right_enabled
				)
				_enter_lap()
				return false

		ZenoEnums.CalibrationStep.LAP_ZONE:
			if _lap_sub == 0:
				var desk_mid := current_body_frame.to_local_spec((left_hand_spec + right_hand_spec) * 0.5)
				working_profile.apply_desk_capture(desk_mid)
				_lap_sub = 1
				return false
			var mid_world := (left_hand_spec + right_hand_spec) * 0.5
			var lap_local := current_body_frame.to_local_spec(mid_world)
			if lap_local.y > -0.10:
				lap_local = Vector3(0.0, -0.45, 0.20)
			working_profile.lap_point_from_chest_m = lap_local
			current_step = ZenoEnums.CalibrationStep.COMPLETE
			return true

	return true

func skip_current_step() -> bool:
	match current_step:
		ZenoEnums.CalibrationStep.SEAT_ANCHOR:
			_enter_reach()
			return false
		ZenoEnums.CalibrationStep.COMFORT_REACH:
			if _reach_sub == 0:
				working_profile.left_enabled = false
				_reach_left_captured = true
				_reach_sub = 1
				return false
			if _reach_sub == 1:
				if working_profile.left_enabled:
					working_profile.right_enabled = false
				_reach_sub = 2
				return false
			# Overhead skipped: keep the default shoulder model.
			_enter_lap()
			return false
		ZenoEnums.CalibrationStep.LAP_ZONE:
			if _lap_sub == 0:
				working_profile.set_no_desk()
				_lap_sub = 1
				return false
			working_profile.lap_point_from_chest_m = Vector3(0.0, -0.45, 0.20)
			current_step = ZenoEnums.CalibrationStep.COMPLETE
			return true
		_:
			return true

func mark_obstacle_point(hand_world_spec: Vector3) -> void:
	var obs_local := current_body_frame.to_local_spec(hand_world_spec)
	working_profile.obstacles.append(obs_local)
