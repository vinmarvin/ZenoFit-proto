extends Node

## Platform abstraction autoload isolating OpenXR device features, Session Input Lock,
## haptics, passthrough, recenter signaling, procedural spatial audio SFX, and the
## looped background music (Main Menu / Workout Play / Workout Complete, see ZenoMusic).

signal tracking_origin_recentered()
## OpenXR session left the FOCUSED state (system menu / overlay took input focus).
signal app_focus_lost()

var xr_interface: XRInterface = null
var is_xr_active: bool = false
var passthrough_enabled: bool = false
var haptics_enabled: bool = true
var haptic_intensity: float = 1.0
var requested_refresh_hz: float = 72.0
var applied_refresh_hz: float = 72.0
var audio_volume: float = 0.8:
	set(value):
		audio_volume = clampf(value, 0.0, 1.0)
		_refresh_music_volume()
var last_haptic_event: Dictionary = {}
var last_audio_event: Dictionary = {}
var last_music_event: Dictionary = {}
var current_music_track: String = ""

## Background music sits under the SFX mix (relative gain applied on top of audio_volume).
const MUSIC_GAIN := 0.55
const MUSIC_FADE_S := 0.8
const MUSIC_SILENT_DB := -80.0
## Fades run between this floor and the target (a linear dB ramp from -80 would sound silent for half the fade).
const MUSIC_FADE_FLOOR_DB := -40.0
const MUSIC_SHUTDOWN_DRAIN_MS := 60

var _sfx_players: Dictionary = {}
var _sfx_bank: Dictionary = {}
var _music_players: Dictionary = {}
var _music_tweens: Dictionary = {}
var _hand_pinch_state: Dictionary = {ZenoEnums.Hand.LEFT: false, ZenoEnums.Hand.RIGHT: false}
var _ctrl_trigger_state: Dictionary = {ZenoEnums.Hand.LEFT: false, ZenoEnums.Hand.RIGHT: false}

func _ready() -> void:
	_init_procedural_audio()
	_init_music_players()

func initialize_platform() -> bool:
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		is_xr_active = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		if xr_interface.has_signal("pose_recentered") and not xr_interface.is_connected("pose_recentered", _on_openxr_pose_recentered):
			xr_interface.connect("pose_recentered", _on_openxr_pose_recentered)
		if xr_interface.has_signal("session_visible") and not xr_interface.is_connected("session_visible", _on_openxr_focus_lost):
			xr_interface.connect("session_visible", _on_openxr_focus_lost)
		if xr_interface.has_signal("session_loss_pending") and not xr_interface.is_connected("session_loss_pending", _on_openxr_focus_lost):
			xr_interface.connect("session_loss_pending", _on_openxr_focus_lost)
		if xr_interface.has_signal("session_begun") and not xr_interface.is_connected("session_begun", _on_openxr_session_begun):
			xr_interface.connect("session_begun", _on_openxr_session_begun)
		if xr_interface.has_signal("refresh_rate_changed") and not xr_interface.is_connected("refresh_rate_changed", _on_openxr_refresh_rate_changed):
			xr_interface.connect("refresh_rate_changed", _on_openxr_refresh_rate_changed)
		_apply_openxr_refresh_rate()
		print("[Platform] OpenXR initialized (Reference Space = Local / Seated).")
	else:
		is_xr_active = false
		print("[Platform] OpenXR headset not detected — running in Desktop Simulator mode.")
	return is_xr_active

func get_device_name() -> String:
	return "Standalone VR (OpenXR)" if is_xr_active else "Desktop Simulator"

func supports_passthrough() -> bool:
	if not is_xr_active or xr_interface == null:
		return false
	var modes := xr_interface.get_supported_environment_blend_modes()
	return modes.has(XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND)

func set_passthrough(enabled: bool) -> void:
	passthrough_enabled = enabled
	if is_xr_active and xr_interface != null and supports_passthrough():
		if enabled:
			get_viewport().transparent_bg = true
			xr_interface.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
		else:
			get_viewport().transparent_bg = false
			xr_interface.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE

func play_haptic(hand: int, amplitude_01: float, duration_s: float) -> void:
	if not haptics_enabled:
		return
	var scaled_amp := clampf(amplitude_01 * haptic_intensity, 0.0, 1.0)
	last_haptic_event = {
		"hand": hand,
		"amplitude": scaled_amp,
		"duration_s": duration_s
	}
	var ctrl_name := "LeftController" if hand == ZenoEnums.Hand.LEFT else "RightController"
	var root := get_tree().root if get_tree() != null else null
	if root != null:
		var ctrl := root.find_child(ctrl_name, true, false) as XRController3D
		if ctrl != null and is_xr_active:
			ctrl.trigger_haptic_pulse("haptic", 0.0, scaled_amp, duration_s, 0.0)

func play_haptic_light_touch(hand: int) -> void:
	play_haptic(hand, 0.25, 0.030)

func play_haptic_solid_strike(hand: int) -> void:
	play_haptic(hand, 0.72, 0.080)

func play_haptic_light_strike(hand: int) -> void:
	play_haptic(hand, 0.28, 0.035)

func _update_hysteresis(state_map: Dictionary, hand: int, turn_on: bool, turn_off: bool) -> bool:
	var cur := bool(state_map.get(hand, false))
	if cur:
		if turn_off:
			cur = false
	elif turn_on:
		cur = true
	state_map[hand] = cur
	return cur

func _is_xform_finite(xf: Transform3D) -> bool:
	return xf.origin.is_finite() and xf.basis.x.is_finite() and xf.basis.y.is_finite() and xf.basis.z.is_finite()

func _safe_ctrl_forward_world(ctrl: XRController3D) -> Vector3:
	if ctrl == null:
		return Vector3(0.0, 0.0, -1.0)
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	var raw_fwd := -xf.basis.z
	if raw_fwd.is_finite() and raw_fwd.length_squared() > 0.0001:
		return raw_fwd.normalized()
	return Vector3(0.0, 0.0, -1.0)

func _ctrl_basis_world(ctrl: XRController3D) -> Basis:
	if ctrl == null:
		return Basis.IDENTITY
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	if not _is_xform_finite(xf) or absf(xf.basis.determinant()) < 1e-6:
		return Basis.IDENTITY
	return xf.basis.orthonormalized()

## Controller aim pose: +Y is the thumb-up axis when the controller is held neutrally.
func _ctrl_roll_deg(ctrl: XRController3D) -> float:
	if ctrl == null:
		return 0.0
	return ZenoGeometry.compute_twist_roll_deg(_ctrl_basis_world(ctrl), Vector3.UP)

## Finger curl targets [thumb, index, middle, ring, pinky] (0 = open, 1 = fist) for a held controller.
static func compute_controller_curls(trigger: float, grip: float) -> PackedFloat32Array:
	var t := clampf(trigger, 0.0, 1.0)
	var g := clampf(grip, 0.0, 1.0)
	var rest := 0.22
	var wrap := lerpf(rest, 0.92, g)
	return PackedFloat32Array([
		lerpf(0.30, 0.70, maxf(g, t * 0.6)),
		lerpf(rest, 0.82, t),
		wrap,
		wrap,
		wrap
	])

const _FINGER_JOINTS := [
	[XRHandTracker.HAND_JOINT_THUMB_METACARPAL, XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_THUMB_PHALANX_DISTAL, XRHandTracker.HAND_JOINT_THUMB_TIP],
	[XRHandTracker.HAND_JOINT_INDEX_FINGER_METACARPAL, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_DISTAL, XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP],
	[XRHandTracker.HAND_JOINT_MIDDLE_FINGER_METACARPAL, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_DISTAL, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP],
	[XRHandTracker.HAND_JOINT_RING_FINGER_METACARPAL, XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_RING_FINGER_PHALANX_DISTAL, XRHandTracker.HAND_JOINT_RING_FINGER_TIP],
	[XRHandTracker.HAND_JOINT_PINKY_FINGER_METACARPAL, XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL, XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_DISTAL, XRHandTracker.HAND_JOINT_PINKY_FINGER_TIP]
]

## Real finger curls from OpenXR hand joints: bend between metacarpal and fingertip segment.
func compute_hand_tracker_curls(ht: XRHandTracker) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.2, 0.2, 0.2, 0.2, 0.2])
	if ht == null:
		return out
	for f in range(5):
		var j: Array = _FINGER_JOINTS[f]
		var ok := true
		for jid in j:
			if not _is_hand_joint_pos_valid(ht, int(jid)):
				ok = false
				break
		if not ok:
			continue
		var p0 := ht.get_hand_joint_transform(int(j[0])).origin
		var p1 := ht.get_hand_joint_transform(int(j[1])).origin
		var p2 := ht.get_hand_joint_transform(int(j[2])).origin
		var p3 := ht.get_hand_joint_transform(int(j[3])).origin
		var base_dir := p1 - p0
		var tip_dir := p3 - p2
		if base_dir.length_squared() < 1e-6 or tip_dir.length_squared() < 1e-6:
			continue
		var bend := base_dir.angle_to(tip_dir)
		var max_bend := PI * 0.55 if f == 0 else PI * 0.95
		out[f] = clampf(bend / max_bend, 0.0, 1.0)
	return out

func get_controller_profile(ctrl: XRController3D) -> String:
	if ctrl == null:
		return ""
	var tracker := XRServer.get_tracker(ctrl.tracker)
	if tracker is XRPositionalTracker:
		return String((tracker as XRPositionalTracker).profile)
	return ""

func is_controller_hand_interaction_profile(ctrl: XRController3D) -> bool:
	return get_controller_profile(ctrl).to_lower().contains("hand_interaction")

func _is_hand_joint_pos_valid(ht: XRHandTracker, joint: int) -> bool:
	return (ht.get_hand_joint_flags(joint) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID) != 0

func _is_hand_joint_ori_valid(ht: XRHandTracker, joint: int) -> bool:
	return (ht.get_hand_joint_flags(joint) & XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID) != 0

## Resolves an upright OpenXR palm basis (-Z fingers, +Y back of hand, -X right thumb / +X left thumb)
## in tracker-local space. Prefers the 3D wrist+knuckle anatomical triangle (immune to XR runtime
## quaternion conventions), then converts Godot's XRHandTracker humanoid bone basis (+Y fingers,
## -Z back of hand) via ZenoHandVisual.humanoid_joint_to_palm_basis().
func compute_hand_tracker_palm_basis(
	ht: XRHandTracker,
	hand: int,
	fallback_joint_xf: Transform3D = Transform3D.IDENTITY,
	has_joint_ori: bool = false
) -> Basis:
	var is_left := hand == ZenoEnums.Hand.LEFT
	if ht != null:
		var w_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_WRIST)
		var i_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL)
		var p_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL)
		if w_ok and i_ok and p_ok:
			var w_xf := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_WRIST)
			var i_xf := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL)
			var p_xf := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL)
			var m_pos := (i_xf.origin + p_xf.origin) * 0.5
			if _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL):
				var m_xf := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL)
				if m_xf.origin.is_finite():
					m_pos = m_xf.origin
			if ZenoHandVisual.can_build_palm_basis_from_joints(w_xf.origin, i_xf.origin, m_pos, p_xf.origin):
				return ZenoHandVisual.palm_basis_from_joints(w_xf.origin, i_xf.origin, m_pos, p_xf.origin, is_left)
	if has_joint_ori and _is_xform_finite(fallback_joint_xf) and absf(fallback_joint_xf.basis.determinant()) > 1e-6:
		return ZenoHandVisual.humanoid_joint_to_palm_basis(fallback_joint_xf.basis)
	if ht != null and _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_WRIST) and _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL):
		var w_only := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_WRIST).origin
		var i_only := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL).origin
		var dir := i_only - w_only
		if dir.is_finite() and dir.length() > 0.02:
			var f := dir.normalized()
			var up_ref := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
			var aim_x := f.cross(up_ref).normalized()
			var aim_y := aim_x.cross(f).normalized()
			return ZenoHandVisual.aim_to_palm_basis(Basis(aim_x, aim_y, -f), is_left)
	return ZenoHandVisual.aim_to_palm_basis(Basis.IDENTITY, is_left)

func get_hand_tracker(hand: int) -> XRHandTracker:
	var tracker_name := &"/user/hand_tracker/left" if hand == ZenoEnums.Hand.LEFT else &"/user/hand_tracker/right"
	var tracker := XRServer.get_tracker(tracker_name)
	if tracker is XRHandTracker:
		var ht := tracker as XRHandTracker
		if ht.has_tracking_data \
			and ht.hand_tracking_source != XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER \
			and ht.hand_tracking_source != XRHandTracker.HAND_TRACKING_SOURCE_NOT_TRACKED:
			return ht
	return null

func is_controller_connected(ctrl: XRController3D = null) -> bool:
	if not is_xr_active:
		return true
	if ctrl == null or not ctrl.get_has_tracking_data() or is_controller_hand_interaction_profile(ctrl):
		return false
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	return _is_xform_finite(xf)

func is_hand_interaction_active(ctrl: XRController3D = null) -> bool:
	if not is_xr_active or ctrl == null or not ctrl.get_has_tracking_data() or not is_controller_hand_interaction_profile(ctrl):
		return false
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	return _is_xform_finite(xf)

func is_hand_tracking_available(hand: int, ctrl: XRController3D = null) -> bool:
	return get_hand_tracker(hand) != null or is_hand_interaction_active(ctrl)

## Outside active rounds, follow whichever XR input hardware is currently live so menus never deadlock.
func resolve_menu_input_mode(left_ctrl: XRController3D, right_ctrl: XRController3D, preferred_mode: int) -> int:
	if not is_xr_active:
		return preferred_mode
	var ctrl_live := is_controller_connected(left_ctrl) or is_controller_connected(right_ctrl)
	var hand_live := is_hand_tracking_available(ZenoEnums.Hand.LEFT, left_ctrl) or is_hand_tracking_available(ZenoEnums.Hand.RIGHT, right_ctrl)
	if preferred_mode == ZenoEnums.InputMode.HAND_TRACKING:
		if hand_live:
			return ZenoEnums.InputMode.HAND_TRACKING
		if ctrl_live:
			return ZenoEnums.InputMode.CONTROLLER
		return ZenoEnums.InputMode.HAND_TRACKING
	if ctrl_live:
		return ZenoEnums.InputMode.CONTROLLER
	if hand_live:
		return ZenoEnums.InputMode.HAND_TRACKING
	return ZenoEnums.InputMode.CONTROLLER

## Session Input Lock: strictly reads ONLY the chosen input source (never switches mid-session).
func sample_input_pose(
	hand: int,
	ctrl: XRController3D,
	locked_input_mode: int = ZenoEnums.InputMode.CONTROLLER
) -> Dictionary:
	if locked_input_mode == ZenoEnums.InputMode.HAND_TRACKING:
		var ht := get_hand_tracker(hand)
		if ht != null:
			var palm_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_PALM)
			var wrist_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_WRIST)
			if palm_ok or wrist_ok:
				var anchor_joint := XRHandTracker.HAND_JOINT_PALM if palm_ok else XRHandTracker.HAND_JOINT_WRIST
				var palm := ht.get_hand_joint_transform(anchor_joint)
				if _is_xform_finite(palm):
					var local_origin := palm.origin
					if not palm_ok and wrist_ok and _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL):
						var mid_knuck := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL)
						if _is_xform_finite(mid_knuck):
							local_origin = palm.origin.lerp(mid_knuck.origin, 0.5)
					var thumb_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_THUMB_TIP)
					var idx_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP)
					var mid_ok := _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP)
					var thumb := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_THUMB_TIP) if thumb_ok else Transform3D.IDENTITY
					var idx := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP) if idx_ok else Transform3D.IDENTITY
					var mid := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP) if mid_ok else Transform3D.IDENTITY
					thumb_ok = thumb_ok and _is_xform_finite(thumb)
					idx_ok = idx_ok and _is_xform_finite(idx)
					mid_ok = mid_ok and _is_xform_finite(mid)
					var pinch_dist := thumb.origin.distance_to(idx.origin) if (thumb_ok and idx_ok) else 999.0
					var grasp_dist := local_origin.distance_to(mid.origin) if mid_ok else 999.0
					var ext_active := is_hand_interaction_active(ctrl)
					var ext_pinch := ctrl.get_float("trigger") if ext_active else 0.0
					var ext_grasp := ctrl.get_float("grip") if ext_active else 0.0
					var turn_on := (thumb_ok and idx_ok and pinch_dist <= 0.032) or ext_pinch >= 0.65
					var turn_off := ((not (thumb_ok and idx_ok)) or pinch_dist >= 0.050) and ext_pinch <= 0.35
					var pinching := _update_hysteresis(_hand_pinch_state, hand, turn_on, turn_off)
					var grasping := (mid_ok and grasp_dist <= 0.075) or ext_grasp >= 0.50
					var parent_3d := ctrl.get_parent() as Node3D if ctrl != null else null
					var has_parent := parent_3d != null and parent_3d.is_inside_tree() and _is_xform_finite(parent_3d.global_transform)
					var local_palm_basis := compute_hand_tracker_palm_basis(ht, hand, palm, _is_hand_joint_ori_valid(ht, anchor_joint))
					var world_origin: Vector3 = (parent_3d.global_transform * local_origin) if has_parent else local_origin
					var world_palm_basis: Basis = (parent_3d.global_transform.basis.orthonormalized() * local_palm_basis).orthonormalized() if has_parent else local_palm_basis
					if world_origin.is_finite() and world_palm_basis.x.is_finite() and world_palm_basis.y.is_finite() and world_palm_basis.z.is_finite():
						var thumb_axis := Vector3(-1.0, 0.0, 0.0) if hand == ZenoEnums.Hand.RIGHT else Vector3(1.0, 0.0, 0.0)
						var roll_deg := ZenoGeometry.compute_twist_roll_deg(world_palm_basis, thumb_axis)
						var fwd_world := (-world_palm_basis.z).normalized() if world_palm_basis.z.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
						return {
							"tracked": true,
							"origin_world": world_origin,
							"forward_world": fwd_world,
							"roll_deg": roll_deg,
							"pinch": pinching,
							"grasp": grasping,
							"basis_world": world_palm_basis,
							"curls": compute_hand_tracker_curls(ht),
							"source": "hand_tracking"
						}
			_hand_pinch_state[hand] = false
		elif is_hand_interaction_active(ctrl):
			var trig_h := ctrl.get_float("trigger")
			var grip_h := ctrl.get_float("grip")
			var pinching_h := _update_hysteresis(_hand_pinch_state, hand, trig_h >= 0.65, trig_h <= 0.35)
			var world_pos_h := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
			return {
				"tracked": true,
				"origin_world": world_pos_h,
				"forward_world": _safe_ctrl_forward_world(ctrl),
				"roll_deg": _ctrl_roll_deg(ctrl),
				"pinch": pinching_h,
				"grasp": grip_h >= 0.50 or trig_h >= 0.65,
				"basis_world": ZenoHandVisual.aim_to_palm_basis(_ctrl_basis_world(ctrl), hand == ZenoEnums.Hand.LEFT),
				"curls": compute_controller_curls(trig_h, grip_h),
				"source": "hand_tracking"
			}
		if not is_xr_active and ctrl != null:
			_hand_pinch_state[hand] = false
			return {
				"tracked": true,
				"origin_world": ctrl.global_position if ctrl.is_inside_tree() else ctrl.position,
				"forward_world": _safe_ctrl_forward_world(ctrl),
				"roll_deg": _ctrl_roll_deg(ctrl),
				"pinch": false,
				"grasp": true,
				"basis_world": _ctrl_basis_world(ctrl),
				"curls": compute_controller_curls(0.0, 0.0),
				"source": "hand_tracking_sim"
			}
		_hand_pinch_state[hand] = false
		var raw_world_pos := ctrl.global_position if (ctrl != null and ctrl.is_inside_tree()) else (ctrl.position if ctrl != null else Vector3.ZERO)
		var world_pos := raw_world_pos if raw_world_pos.is_finite() else Vector3.ZERO
		return {
			"tracked": false,
			"origin_world": world_pos,
			"forward_world": _safe_ctrl_forward_world(ctrl),
			"roll_deg": 0.0,
			"pinch": false,
			"grasp": false,
			"source": "hand_tracking"
		}

	# Controller Mode (default): read strictly from physical XRController3D
	if ctrl != null:
		var has_data := is_controller_connected(ctrl)
		var trig := ctrl.get_float("trigger") if (is_xr_active and has_data) else 0.0
		var grip := ctrl.get_float("grip") if (is_xr_active and has_data) else 0.0
		var trig_pinch := _update_hysteresis(_ctrl_trigger_state, hand, trig >= 0.65, trig <= 0.35) if (is_xr_active and has_data) else false
		if not (is_xr_active and has_data):
			_ctrl_trigger_state[hand] = false
		var raw_pos := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
		var world_pos := raw_pos if raw_pos.is_finite() else Vector3.ZERO
		var roll_deg := _ctrl_roll_deg(ctrl)
		return {
			"tracked": has_data,
			"origin_world": world_pos,
			"forward_world": _safe_ctrl_forward_world(ctrl),
			"roll_deg": roll_deg,
			"pinch": trig_pinch,
			"grasp": grip > 0.50 or trig > 0.60 or not is_xr_active,
			"basis_world": _ctrl_basis_world(ctrl),
			"curls": compute_controller_curls(trig, grip),
			"source": "controller"
		}
	_ctrl_trigger_state[hand] = false
	return {"tracked": not is_xr_active, "origin_world": Vector3.ZERO, "forward_world": Vector3(0.0, 0.0, -1.0), "roll_deg": 0.0, "pinch": false, "grasp": false, "source": "controller"}

func get_ui_pointer_ray(
	hand: int,
	ctrl: XRController3D,
	input_mode: int,
	head_world_xform: Transform3D = Transform3D.IDENTITY
) -> Dictionary:
	if input_mode == ZenoEnums.InputMode.HAND_TRACKING:
		var ht := get_hand_tracker(hand)
		var parent_3d := ctrl.get_parent() as Node3D if ctrl != null else null
		var has_parent := parent_3d != null and parent_3d.is_inside_tree() and _is_xform_finite(parent_3d.global_transform)
		if ht != null:
			var aim_joint := -1
			var aim_local := Transform3D.IDENTITY
			for candidate in [
				XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
				XRHandTracker.HAND_JOINT_PALM,
				XRHandTracker.HAND_JOINT_WRIST
			]:
				if _is_hand_joint_pos_valid(ht, candidate):
					var xf := ht.get_hand_joint_transform(candidate)
					if _is_xform_finite(xf):
						aim_joint = candidate
						aim_local = xf
						break
			if aim_joint != -1:
				var aim_world: Transform3D = (parent_3d.global_transform * aim_local) if has_parent else aim_local
				var ray_origin := aim_world.origin
				var local_aim_basis := compute_hand_tracker_palm_basis(ht, hand, aim_local, _is_hand_joint_ori_valid(ht, aim_joint))
				var world_aim_basis: Basis = (parent_3d.global_transform.basis.orthonormalized() * local_aim_basis).orthonormalized() if has_parent else local_aim_basis
				var ray_dir := (-world_aim_basis.z).normalized() if world_aim_basis.z.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
				if head_world_xform.origin.is_finite() and head_world_xform.origin.length_squared() > 0.0001:
					var head_right := Vector3(head_world_xform.basis.x.x, 0.0, head_world_xform.basis.x.z)
					head_right = head_right.normalized() if (head_right.is_finite() and head_right.length_squared() > 0.0001) else Vector3.RIGHT
					var side := -1.0 if hand == ZenoEnums.Hand.LEFT else 1.0
					var shoulder := head_world_xform.origin + head_right * (0.16 * side) + Vector3(0.0, -0.18, 0.0)
					var aim_vec := ray_origin - shoulder
					if aim_vec.is_finite() and aim_vec.length_squared() > 0.01:
						ray_dir = aim_vec.normalized()
				elif _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL) and _is_hand_joint_pos_valid(ht, XRHandTracker.HAND_JOINT_WRIST):
					var idx_local := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL)
					var wrist_local := ht.get_hand_joint_transform(XRHandTracker.HAND_JOINT_WRIST)
					if _is_xform_finite(idx_local) and _is_xform_finite(wrist_local):
						var idx_world: Vector3 = (parent_3d.global_transform * idx_local).origin if has_parent else idx_local.origin
						var wrist_world: Vector3 = (parent_3d.global_transform * wrist_local).origin if has_parent else wrist_local.origin
						var hand_vec := idx_world - wrist_world
						if hand_vec.is_finite() and hand_vec.length() > 0.02:
							ray_dir = hand_vec.normalized()
				if ray_origin.is_finite() and ray_dir.is_finite() and ray_dir.length_squared() > 0.0001:
					return {
						"valid": true,
						"origin": ray_origin,
						"dir": ray_dir,
						"source": "hand_tracking"
					}
		if ht == null and is_hand_interaction_active(ctrl):
			var c_orig := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
			var c_fwd := (-ctrl.global_transform.basis.z) if ctrl.is_inside_tree() else (-ctrl.transform.basis.z)
			if c_orig.is_finite() and c_fwd.is_finite() and c_orig.length_squared() > 0.0001 and c_fwd.length_squared() > 0.0001:
				return {
					"valid": true,
					"origin": c_orig,
					"dir": c_fwd.normalized(),
					"source": "hand_interaction"
				}
		if not is_xr_active and ctrl != null:
			var sim_orig := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
			var sim_fwd := (-ctrl.global_transform.basis.z) if ctrl.is_inside_tree() else (-ctrl.transform.basis.z)
			if sim_orig.is_finite() and sim_fwd.is_finite() and sim_fwd.length_squared() > 0.0001:
				return {
					"valid": true,
					"origin": sim_orig,
					"dir": sim_fwd.normalized(),
					"source": "hand_tracking_sim"
				}
		return {"valid": false, "origin": Vector3.ZERO, "dir": Vector3(0.0, 0.0, -1.0)}

	if ctrl != null and is_controller_connected(ctrl):
		var c_orig := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
		var c_fwd := (-ctrl.global_transform.basis.z) if ctrl.is_inside_tree() else (-ctrl.transform.basis.z)
		if c_orig.is_finite() and c_fwd.is_finite() and c_fwd.length_squared() > 0.0001:
			return {
				"valid": true,
				"origin": c_orig,
				"dir": c_fwd.normalized(),
				"source": "controller"
			}
	return {"valid": false, "origin": Vector3.ZERO, "dir": Vector3(0.0, 0.0, -1.0)}

func _init_procedural_audio() -> void:
	_sfx_bank["wood_crack"] = _synth_wood_crack(0.22)
	_sfx_bank["chime"] = _synth_wav(0.32, 523.25, 523.25, 8.0, 0.0, true)
	_sfx_bank["gong"] = _synth_wav(0.45, 130.81, 128.0, 4.5, 0.15, true)
	_sfx_bank["menu_click"] = _synth_wav(0.05, 880.0, 620.0, 35.0, 0.0)
	_sfx_bank["miss"] = _synth_wav(0.12, 220.0, 150.0, 18.0, 0.0)

	for sfx_key in _sfx_bank.keys():
		var player := AudioStreamPlayer.new()
		player.stream = _sfx_bank[sfx_key]
		player.max_polyphony = 4
		add_child(player)
		_sfx_players[sfx_key] = player

func _synth_wood_crack(duration_s: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase_low := 0.0
	var phase_hi := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var env_snap := exp(-48.0 * t)
		var env_body := exp(-18.0 * t)
		var env_splinter := exp(-24.0 * maxf(0.0, t - 0.045)) if t >= 0.045 else 0.0
		phase_low += TAU * lerpf(240.0, 95.0, clampf(t / 0.12, 0.0, 1.0)) / float(mix_rate)
		phase_hi += TAU * 1180.0 / float(mix_rate)
		var noise := rng.randf_range(-1.0, 1.0)
		var sig := 0.45 * sin(phase_low) * env_body + 0.35 * noise * env_snap + 0.25 * sin(phase_hi) * env_splinter + 0.20 * noise * env_splinter
		var pcm := int(clampf(sig * 0.55, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

func _synth_wav(duration_s: float, f_start: float, f_end: float, decay_rate: float, noise_mix: float, harmonic: bool = false) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase := 0.0
	var phase2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f_start * 100.0)
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var u := clampf(t / maxf(0.001, duration_s), 0.0, 1.0)
		var freq := lerpf(f_start, f_end, u)
		phase += TAU * freq / float(mix_rate)
		phase2 += TAU * (freq * 1.5) / float(mix_rate)
		var env := exp(-decay_rate * t)
		var sample := sin(phase)
		if harmonic:
			sample = 0.65 * sin(phase) + 0.35 * sin(phase2)
		if noise_mix > 0.0:
			sample = (1.0 - noise_mix) * sample + noise_mix * rng.randf_range(-1.0, 1.0) * exp(-25.0 * t)
		var pcm := int(clampf(sample * env * 0.45, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

func play_sfx(sfx_type: String, streak: int = 0) -> void:
	last_audio_event = {"type": sfx_type, "streak": streak}
	if audio_volume <= 0.01:
		return
	if not _sfx_players.has(sfx_type):
		return
	var player := _sfx_players[sfx_type] as AudioStreamPlayer
	if player == null:
		return
	var capped_streak := mini(maxi(0, streak), 12)
	player.pitch_scale = 1.0 + float(capped_streak) * 0.025
	player.volume_db = linear_to_db(clampf(audio_volume, 0.05, 1.0))
	if is_inside_tree():
		player.play()

# ==============================================================================
# Background Music (looped OGG tracks from res://assets/audio/, see ZenoMusic)
# ==============================================================================

func _init_music_players() -> void:
	for track_key in ZenoMusic.TRACK_PATHS.keys():
		var path := String(ZenoMusic.TRACK_PATHS[track_key])
		if not ResourceLoader.exists(path):
			push_warning("[Platform] Music track missing: %s" % path)
			continue
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		var player := AudioStreamPlayer.new()
		player.name = "Music_%s" % track_key
		player.stream = stream
		player.volume_db = MUSIC_SILENT_DB
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_music_players[track_key] = player

func has_music_track(track: String) -> bool:
	return _music_players.has(track)

func is_music_track_looping(track: String) -> bool:
	if not _music_players.has(track):
		return false
	var stream := (_music_players[track] as AudioStreamPlayer).stream
	return stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop

func _music_target_db() -> float:
	if audio_volume <= 0.01:
		return MUSIC_SILENT_DB
	return linear_to_db(clampf(audio_volume * MUSIC_GAIN, 0.0001, 1.0))

## Cross-fades to `track` ("" = silence). Re-requesting the active track is a no-op,
## so the workout music keeps flowing across rounds, pause, and settings overlays.
func play_music(track: String) -> void:
	if track == current_music_track:
		return
	var prev := current_music_track
	current_music_track = track
	last_music_event = {"track": track, "previous": prev}
	if _music_players.has(prev):
		_fade_music_player(prev, MUSIC_FADE_FLOOR_DB, true)
	if _music_players.has(track):
		var player := _music_players[track] as AudioStreamPlayer
		_kill_music_tween(track)
		player.volume_db = MUSIC_FADE_FLOOR_DB
		if player.is_inside_tree():
			player.play(0.0)
		_fade_music_player(track, _music_target_db(), false)

func stop_music() -> void:
	play_music("")

func _fade_music_player(track: String, target_db: float, stop_after: bool) -> void:
	var player := _music_players[track] as AudioStreamPlayer
	_kill_music_tween(track)
	if not is_inside_tree() or not player.is_inside_tree():
		player.volume_db = target_db
		if stop_after:
			player.stop()
		return
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(player, "volume_db", target_db, MUSIC_FADE_S)
	if stop_after:
		tw.tween_callback(player.stop)
	_music_tweens[track] = tw

func _kill_music_tween(track: String) -> void:
	if _music_tweens.has(track):
		var tw := _music_tweens[track] as Tween
		if tw != null and tw.is_valid():
			tw.kill()
		_music_tweens.erase(track)

func _refresh_music_volume() -> void:
	if not _music_players.has(current_music_track):
		return
	_kill_music_tween(current_music_track)
	(_music_players[current_music_track] as AudioStreamPlayer).volume_db = _music_target_db()

## Release active OGG playbacks before shutdown so AudioServer leaves no leaked streams.
func _exit_tree() -> void:
	var had_music := current_music_track != ""
	for track_key in _music_players.keys():
		_kill_music_tween(track_key)
		var player := _music_players[track_key] as AudioStreamPlayer
		player.stop()
		player.stream = null
	current_music_track = ""
	# AudioServer frees stopped playbacks on its mix thread; give it one mix period
	# before engine shutdown tears the server down, otherwise the OGG playback leaks.
	if had_music:
		OS.delay_msec(MUSIC_SHUTDOWN_DRAIN_MS)

func simulate_recenter() -> void:
	_on_openxr_pose_recentered()

func _on_openxr_pose_recentered() -> void:
	tracking_origin_recentered.emit()

func set_display_refresh_hz(hz: float) -> void:
	requested_refresh_hz = 90.0 if hz >= 85.0 else 72.0
	_apply_openxr_refresh_rate()

func _apply_openxr_refresh_rate() -> void:
	if not is_xr_active or xr_interface == null:
		applied_refresh_hz = requested_refresh_hz
		return
	var openxr := xr_interface as OpenXRInterface
	if openxr == null:
		applied_refresh_hz = requested_refresh_hz
		return
	var avail := openxr.get_available_display_refresh_rates()
	var target := requested_refresh_hz
	if not avail.is_empty():
		var best := float(avail[0])
		var best_diff := absf(best - target)
		for rate in avail:
			var r := float(rate)
			var d := absf(r - target)
			if d < best_diff:
				best_diff = d
				best = r
		target = best
	openxr.set_display_refresh_rate(target)
	var current := openxr.get_display_refresh_rate()
	applied_refresh_hz = current if current > 1.0 else target
	print("[Platform] OpenXR refresh rate requested=%.0f Hz applied=%.0f Hz (avail=%s)" % [requested_refresh_hz, applied_refresh_hz, str(avail)])

## "session_visible" fires when the session drops from FOCUSED to VISIBLE (PICO/Quest system menu
## or a system overlay grabbed input). GameFlow ignores it outside an active round.
func _on_openxr_focus_lost() -> void:
	app_focus_lost.emit()

func _on_openxr_session_begun() -> void:
	_apply_openxr_refresh_rate()

func _on_openxr_refresh_rate_changed(refresh_rate: float) -> void:
	if refresh_rate > 1.0:
		applied_refresh_hz = refresh_rate
	print("[Platform] OpenXR runtime confirmed refresh rate: %.0f Hz" % refresh_rate)
