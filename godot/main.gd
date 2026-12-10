extends XROrigin3D

## Main XR & Desktop Simulator Coordinator for ZenoFit v1.0.
## Guarantees:
## - Rock-solid stationary BodyFrame (never shifts vertically/laterally on head pitch or yaw)
## - Controller-only input (hand tracking is disabled in project.godot and the export presets)
## - Zero UI raycast during ROUND_PLAY
## - Integrated Japanese Minimalist Room + KarateBoard.glb + Zeno_WithTexture.glb

## Static scene nodes authored in main.tscn (visible in the editor Scene dock).
## Only content that depends on calibration, state, or the active round is built at runtime.
@onready var xr_camera: XRCamera3D = $XRCamera3D
@onready var left_controller: XRController3D = $LeftController
@onready var right_controller: XRController3D = $RightController
@onready var floor_platform: MeshInstance3D = $StaticSeatedReferencePlatform
@onready var arena_root: Node3D = $SessionArena
@onready var mascot_coach: FloatingMascotCoach = $FloatingMascotCoach
@onready var world_ui: ZenoWorldUI = $WorldUI
@onready var left_tip_visual: ZenoHandVisual = $LeftHandModel
@onready var right_tip_visual: ZenoHandVisual = $RightHandModel
@onready var left_menu_ray: MeshInstance3D = $LeftMenuRay
@onready var right_menu_ray: MeshInstance3D = $RightMenuRay

var dojo_env_root: Node3D
var _platform_initialized: bool = false
var _left_pose_basis: Basis = Basis.IDENTITY
var _right_pose_basis: Basis = Basis.IDENTITY

var calibration_ctrl: CalibrationController
var auto_pause_monitor: SafetyMonitors.AutoPauseMonitor
var lean_monitor: SafetyMonitors.LeanMonitor
var rest_monitor: SafetyMonitors.RestReminderMonitor
var active_mechanic: MechanicBase = null
var _practice_has_previous_pose: bool = false
var _exercise_practice_guide: ExercisePracticeGuide

const COL_LEFT_RAY := Color(0.45, 0.92, 0.80)
const COL_RIGHT_RAY := Color(0.98, 0.80, 0.42)
const UI_CLICK_COOLDOWN_S := 0.22
## Frames slower than this are logged as "[Hitch]" (logcat only): ~3 frames at 72 Hz.
const HITCH_LOG_MS := 40.0
## Credits screen: thumbstick push past this dead zone scrolls the list, up to this speed.
const CREDITS_STICK_DEADZONE := 0.25
const CREDITS_STICK_SPEED_PX_S := 900.0
const TRACKING_VELOCITY_HOLD_S: float = 0.08
## Once a round is ready to end (rep goal met, or the timed clock hit 0 and the last object
## resolved) wait this long so the final break/VFX plays, then clear the arena for the rest.
const ROUND_END_GRACE_S: float = 0.6

var _prev_left_local_spec: Vector3 = Vector3(-0.20, -0.10, 0.35)
var _curr_left_local_spec: Vector3 = Vector3(-0.20, -0.10, 0.35)
var _prev_right_local_spec: Vector3 = Vector3(0.20, -0.10, 0.35)
var _curr_right_local_spec: Vector3 = Vector3(0.20, -0.10, 0.35)
var _left_world_pos: Vector3 = Vector3(-0.22, 0.95, -0.38)
var _right_world_pos: Vector3 = Vector3(0.22, 0.95, -0.38)
var _left_fwd_world: Vector3 = Vector3(0.0, 0.0, -1.0)
var _right_fwd_world: Vector3 = Vector3(0.0, 0.0, -1.0)
var _prev_left_tip_spec: Vector3 = Vector3(-0.20, -0.10, 0.35 + ZenoGeometry.HAND_STRIKE_REACH_M)
var _curr_left_tip_spec: Vector3 = Vector3(-0.20, -0.10, 0.35 + ZenoGeometry.HAND_STRIKE_REACH_M)
var _prev_right_tip_spec: Vector3 = Vector3(0.20, -0.10, 0.35 + ZenoGeometry.HAND_STRIKE_REACH_M)
var _curr_right_tip_spec: Vector3 = Vector3(0.20, -0.10, 0.35 + ZenoGeometry.HAND_STRIKE_REACH_M)
var _left_tracked: bool = true
var reach_diag := ReachDiagnostics.new()
var _right_tracked: bool = true
var _left_roll_deg: float = 0.0
var _right_roll_deg: float = 0.0
var _left_grasping: bool = false
var _right_grasping: bool = false
var _prev_left_trigger: bool = false
var _prev_right_trigger: bool = false
var _left_speeds: Array[float] = [0.0, 0.0, 0.0]
var _right_speeds: Array[float] = [0.0, 0.0, 0.0]
var _left_tip_speeds: Array[float] = [0.0, 0.0]
var _right_tip_speeds: Array[float] = [0.0, 0.0]
var _left_drop_hold_s: float = 0.0
var _right_drop_hold_s: float = 0.0
var _prev_head_yaw_deg: float = 0.0
var _has_prev_head_yaw: bool = false
var _head_yaw_speeds: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _active_mech_dist_offset_m: float = 0.0
var _input_lost_timer_s: float = 0.0
const INPUT_LOST_PAUSE_S: float = 2.5
var _round_end_ready_s: float = 0.0
var _hand_trail_timer_s: float = 0.0
var _active_ui_hand: int = ZenoEnums.Hand.RIGHT
var _ui_click_cooldown_s: Dictionary = {ZenoEnums.Hand.LEFT: 0.0, ZenoEnums.Hand.RIGHT: 0.0}
var _left_ray_mat: StandardMaterial3D = null
var _right_ray_mat: StandardMaterial3D = null
var _last_xr_diag: String = ""

# Desktop simulator state
var _sim_left_depth_m: float = 0.45
var _sim_right_depth_m: float = 0.45
var _sim_wrist_roll_deg: float = 0.0
var _sim_cam_yaw_deg: float = 0.0
var _sim_cam_pitch_deg: float = 0.0
var _sim_cam_offset_local: Vector3 = Vector3.ZERO
var _has_initial_xr_pose: bool = false

## Runs before any child's _ready(): scene children such as WorldUI read
## Platform.is_xr_active in their own _ready(), so OpenXR must be initialized first.
func _enter_tree() -> void:
	if _platform_initialized:
		return
	_platform_initialized = true
	Platform.initialize_platform()
	Platform.tracking_origin_recentered.connect(_on_tracking_origin_recentered)
	Platform.app_focus_lost.connect(_on_app_focus_lost)
	Platform.audio_volume = float(GameFlow.settings.get("audio_volume", 0.8))
	Platform.zeno_voice_enabled = bool(GameFlow.settings.get("zeno_voice_enabled", true))
	Platform.haptics_enabled = bool(GameFlow.settings.get("haptics_enabled", true))
	Platform.set_display_refresh_hz(float(GameFlow.get_display_refresh_hz()))

func _ready() -> void:
	_setup_environment_and_nodes()
	_setup_controllers_and_tips()

	calibration_ctrl = CalibrationController.new(GameFlow.profile)
	auto_pause_monitor = SafetyMonitors.AutoPauseMonitor.new(0.15, 2.0)
	lean_monitor = SafetyMonitors.LeanMonitor.new(0.28, 0.75)
	rest_monitor = SafetyMonitors.RestReminderMonitor.new(float(GameFlow.settings.get("rest_reminder_minutes", 8.0)))

	EventBus.state_changed.connect(_on_flow_state_changed)
	EventBus.round_started.connect(_on_round_started)
	EventBus.target_hit.connect(_on_target_hit_feedback)
	EventBus.target_missed.connect(_on_target_missed_feedback)

	_rebuild_body_frame_from_camera()
	GameFlow.complete_boot()
	_start_shader_warmup()

## Play-test diagnostic (never shown in VR): `adb logcat -s godot | grep Hitch`.
func _log_hitch(delta: float) -> void:
	var ms := delta * 1000.0
	if ms >= HITCH_LOG_MS:
		var st := GameFlow.current_state
		var label: String = ZenoEnums.AppState.keys()[st]
		if st == ZenoEnums.AppState.EXERCISE_PRACTICE or st == ZenoEnums.AppState.ROUND_PLAY:
			var ex := GameFlow.practice_exercise_id if st == ZenoEnums.AppState.EXERCISE_PRACTICE else GameFlow.get_current_exercise_id()
			label += " " + str(ZenoEnums.ExerciseId.keys()[ZenoEnums.ExerciseId.values().find(ex)])
		print("[Hitch] %.0f ms frame (%s)" % [ms, label])

## Builds every exercise's demo + round props once, off-screen in the XR view, and keeps their
## materials for the session so practice demos no longer recompile shaders on their first frame.
func _start_shader_warmup() -> void:
	var warmup := ZenoShaderWarmup.new()
	xr_camera.add_child(warmup)
	warmup.start(_instantiate_exercise, SessionDraw.get_all_exercises(), GameFlow.profile, GameFlow.body_frame, GameFlow.get_current_preset(), Platform.is_rendering_ready)

## WorldEnvironment, DirectionalLight3D, StaticSeatedReferencePlatform, SessionArena,
## FloatingMascotCoach, WorldUI, hand models and menu rays live in main.tscn.
## Environment.glb stays runtime-loaded because DojoEnvironmentLoader strips stray kitbash meshes.
func _setup_environment_and_nodes() -> void:
	dojo_env_root = DojoEnvironmentLoader.load_and_clean_dojo_environment()
	if dojo_env_root != null:
		add_child(dojo_env_root)
		move_child(dojo_env_root, floor_platform.get_index() + 1)
		floor_platform.visible = false

	if not Platform.is_xr_active:
		xr_camera.fov = 50.0
		xr_camera.position = Vector3(0.0, 1.18, 0.0)
		left_controller.position = Vector3(-0.25, 0.88, -0.48)
		right_controller.position = Vector3(0.25, 0.88, -0.48)

	world_ui.request_confirm_calibration_step.connect(_confirm_calibration_step)
	world_ui.request_skip_calibration_step.connect(_skip_calibration_step)
	world_ui.request_recenter_view.connect(_recenter_seated_view)
	world_ui.request_auto_action.connect(_trigger_auto_action)

func _setup_controllers_and_tips() -> void:
	left_tip_visual.setup(true)
	right_tip_visual.setup(false)

	_left_ray_mat = left_menu_ray.material_override as StandardMaterial3D
	_right_ray_mat = right_menu_ray.material_override as StandardMaterial3D

	left_controller.button_pressed.connect(_on_xr_button_pressed.bind(ZenoEnums.Hand.LEFT))
	right_controller.button_pressed.connect(_on_xr_button_pressed.bind(ZenoEnums.Hand.RIGHT))

func _orient_hand_visual(vis: ZenoHandVisual, world_pos: Vector3, pose_basis: Basis, dt: float) -> void:
	if vis == null:
		return
	vis.place_from_controller(world_pos, pose_basis)
	vis.step_curls(dt)

func _update_menu_ray_visual(
	ray_mesh: MeshInstance3D,
	ray_mat: StandardMaterial3D,
	base_col: Color,
	ray_data: Dictionary,
	hit_res: Dictionary,
	is_trigger_held: bool
) -> void:
	if ray_mesh == null or not bool(ray_data.get("valid", false)):
		if ray_mesh != null:
			ray_mesh.visible = false
		return
	var origin: Vector3 = ray_data["origin"]
	var raw_dir: Vector3 = ray_data["dir"]
	if not origin.is_finite() or not raw_dir.is_finite() or raw_dir.length_squared() < 0.0001:
		ray_mesh.visible = false
		return
	var dir := raw_dir.normalized()
	var is_hit := bool(hit_res.get("hit", false))
	var beam_len := clampf(float(hit_res.get("distance", 1.8)), 0.06, 3.0) if is_hit else 1.8
	var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x_axis := up_ref.cross(dir).normalized()
	var z_axis := x_axis.cross(dir).normalized()
	var rot_basis := Basis(x_axis, dir, z_axis).orthonormalized()
	var scaled_basis := Basis(rot_basis.x, rot_basis.y * beam_len, rot_basis.z)
	ray_mesh.global_transform = Transform3D(scaled_basis, origin + dir * (beam_len * 0.5))
	ray_mesh.visible = true
	if ray_mat != null:
		var alpha := 0.92 if is_trigger_held else (0.78 if is_hit else 0.42)
		ray_mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, alpha)

## Raycast pointers are strictly OFF during ROUND_PLAY.
func is_ui_raycast_enabled() -> bool:
	return GameFlow.current_state != ZenoEnums.AppState.ROUND_PLAY and not GameFlow.is_tracking_recovery_preview()

func _rebuild_body_frame_from_camera() -> void:
	var head_spec := SpecSpace.to_spec(xr_camera.global_position)
	GameFlow.seated_height_m = clampf(head_spec.y, 0.70, 1.80) if head_spec.y > 0.2 else 1.18
	GameFlow.body_frame = BodyFrame.rebuild_from_godot_head(
		xr_camera.global_position,
		xr_camera.global_transform.basis,
		GameFlow.profile.chest_offset_from_head_m
	)
	GameFlow.seat_anchor_local_spec = GameFlow.body_frame.from_godot_world(xr_camera.global_position)
	calibration_ctrl.current_body_frame = GameFlow.body_frame
	calibration_ctrl.seat_anchor_local_spec = GameFlow.seat_anchor_local_spec
	calibration_ctrl.seated_height_m = GameFlow.seated_height_m
	_sync_dojo_floor_transform()

func _recenter_seated_view() -> void:
	_rebuild_body_frame_from_camera()
	Platform.play_sfx("menu_click", 0)

func _sync_dojo_floor_transform() -> void:
	var floor_world := GameFlow.body_frame.to_godot_world(Vector3(0.0, -0.68, 0.0))
	if dojo_env_root != null:
		dojo_env_root.global_position = floor_world
	if floor_platform != null:
		floor_platform.global_position = floor_world

func _is_in_active_round() -> bool:
	return (
		GameFlow.current_state == ZenoEnums.AppState.ROUND_INTRO
		or GameFlow.current_state == ZenoEnums.AppState.ROUND_PLAY
		or GameFlow.current_state == ZenoEnums.AppState.ROUND_OUTRO
		or GameFlow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE
	)

func _process(delta: float) -> void:
	_log_hitch(delta)
	for h in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		var cd := float(_ui_click_cooldown_s.get(h, 0.0))
		if cd > 0.0:
			_ui_click_cooldown_s[h] = maxf(0.0, cd - delta)

	_handle_desktop_simulator_input(delta)
	_sync_xr_camera_body_frame()
	_update_tracked_poses(delta)
	var tracking_ready := _update_controller_recovery(delta)

	var active_hand_view := (
		GameFlow.current_state == ZenoEnums.AppState.CALIBRATION
		or _is_in_active_round()
	)
	var uses_hands_now := (GameFlow.current_state != ZenoEnums.AppState.ROUND_PLAY) or (active_mechanic == null) or active_mechanic.requires_hands()
	if left_tip_visual != null:
		left_tip_visual.visible = uses_hands_now and ((_left_tracked and Platform.is_xr_active) or (not Platform.is_xr_active and (active_hand_view or Input.is_key_pressed(KEY_Q))))
		_orient_hand_visual(left_tip_visual, _left_world_pos, _left_pose_basis, delta)
	if right_tip_visual != null:
		right_tip_visual.visible = uses_hands_now and ((_right_tracked and Platform.is_xr_active) or (not Platform.is_xr_active and (active_hand_view or Input.is_key_pressed(KEY_E))))
		_orient_hand_visual(right_tip_visual, _right_world_pos, _right_pose_basis, delta)

	_sync_dojo_floor_transform()
	if tracking_ready:
		GameFlow.advance_round_timer(delta)

	_sync_arena_for_recovery(tracking_ready)

	if tracking_ready and GameFlow.current_state == ZenoEnums.AppState.ROUND_PLAY:
		_evaluate_safety_monitors(delta)
		if active_mechanic != null and GameFlow.current_state == ZenoEnums.AppState.ROUND_PLAY and _missing_required_controller_mask() == 0:
			_update_active_mechanic(delta, false)
			reach_diag.update_round(delta, GameFlow.profile, active_mechanic, _curr_left_local_spec, _curr_right_local_spec, _left_tracked, _right_tracked)
			_step_round_end(delta)
			_update_hand_motion_trails(delta)
	elif tracking_ready and GameFlow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE:
		_step_exercise_practice(delta)

	mascot_coach.update_coach(
		delta,
		GameFlow.body_frame,
		_left_world_pos,
		_right_world_pos
	)
	world_ui.update_ui_display(
		GameFlow.body_frame,
		calibration_ctrl,
		active_mechanic,
		xr_camera.global_position,
		-xr_camera.global_transform.basis.z,
		delta
	)

	if is_ui_raycast_enabled():
		if Platform.is_xr_active:
			var ray_l := Platform.get_ui_pointer_ray(ZenoEnums.Hand.LEFT, left_controller)
			var ray_r := Platform.get_ui_pointer_ray(ZenoEnums.Hand.RIGHT, right_controller)
			var hit_l: Dictionary = world_ui.peek_pointer_ray(ray_l["origin"], ray_l["dir"]) if bool(ray_l.get("valid", false)) else {"hit": false}
			var hit_r: Dictionary = world_ui.peek_pointer_ray(ray_r["origin"], ray_r["dir"]) if bool(ray_r.get("valid", false)) else {"hit": false}
			_update_menu_ray_visual(left_menu_ray, _left_ray_mat, COL_LEFT_RAY, ray_l, hit_l, _prev_left_trigger)
			_update_menu_ray_visual(right_menu_ray, _right_ray_mat, COL_RIGHT_RAY, ray_r, hit_r, _prev_right_trigger)

			var l_hit := bool(hit_l.get("hit", false))
			var r_hit := bool(hit_r.get("hit", false))
			if l_hit and not r_hit:
				_active_ui_hand = ZenoEnums.Hand.LEFT
			elif r_hit and not l_hit:
				_active_ui_hand = ZenoEnums.Hand.RIGHT

			var chosen_ray := ray_l if _active_ui_hand == ZenoEnums.Hand.LEFT else ray_r
			var chosen_hit := l_hit if _active_ui_hand == ZenoEnums.Hand.LEFT else r_hit
			if chosen_hit and bool(chosen_ray.get("valid", false)):
				world_ui.process_pointer_ray(chosen_ray["origin"], chosen_ray["dir"], false, false, false)
			else:
				world_ui.hide_pointer_dot()
		else:
			if left_menu_ray != null:
				left_menu_ray.visible = false
			if right_menu_ray != null:
				right_menu_ray.visible = false
			if not Input.is_key_pressed(KEY_Q) and not Input.is_key_pressed(KEY_E):
				var mp := get_viewport().get_mouse_position()
				var r_orig := xr_camera.project_ray_origin(mp)
				var r_dir := xr_camera.project_ray_normal(mp)
				world_ui.process_pointer_ray(r_orig, r_dir, Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), false, false)
	else:
		if left_menu_ray != null:
			left_menu_ray.visible = false
		if right_menu_ray != null:
			right_menu_ray.visible = false
		world_ui.hide_pointer_dot()

## Anchors BodyFrame ONLY once on initial valid XR pose or during Calibration Step 1 (SEAT_ANCHOR).
## Zero per-frame chest/floor shifting when head pitches or turns!
func _sync_xr_camera_body_frame() -> void:
	if not Platform.is_xr_active:
		return
	if not _has_initial_xr_pose and xr_camera.global_position.length_squared() > 0.0001:
		_has_initial_xr_pose = true
		_rebuild_body_frame_from_camera()
		return
	if GameFlow.current_state == ZenoEnums.AppState.CALIBRATION and calibration_ctrl.current_step == ZenoEnums.CalibrationStep.SEAT_ANCHOR:
		_rebuild_body_frame_from_camera()

func _update_tracked_poses(dt: float) -> void:
	var pose_l := Platform.sample_input_pose(ZenoEnums.Hand.LEFT, left_controller)
	var pose_r := Platform.sample_input_pose(ZenoEnums.Hand.RIGHT, right_controller)

	_left_tracked = bool(pose_l.get("tracked", true))
	_right_tracked = bool(pose_r.get("tracked", true))
	var raw_left_pos: Vector3 = pose_l.get("origin_world", _left_world_pos)
	var raw_right_pos: Vector3 = pose_r.get("origin_world", _right_world_pos)
	if raw_left_pos.is_finite():
		_left_world_pos = raw_left_pos
	if raw_right_pos.is_finite():
		_right_world_pos = raw_right_pos
	var raw_fwd_l: Vector3 = pose_l.get("forward_world", _left_fwd_world)
	var raw_fwd_r: Vector3 = pose_r.get("forward_world", _right_fwd_world)
	if raw_fwd_l.is_finite() and raw_fwd_l.length_squared() > 0.0001:
		_left_fwd_world = raw_fwd_l.normalized()
	if raw_fwd_r.is_finite() and raw_fwd_r.length_squared() > 0.0001:
		_right_fwd_world = raw_fwd_r.normalized()
	var raw_roll_l := float(pose_l.get("roll_deg", 0.0)) if Platform.is_xr_active else _sim_wrist_roll_deg
	var raw_roll_r := float(pose_r.get("roll_deg", 0.0)) if Platform.is_xr_active else _sim_wrist_roll_deg
	# Roll is undefined (NAN) while the hand points straight up/down: hold the last value.
	if is_finite(raw_roll_l):
		_left_roll_deg = raw_roll_l
	if is_finite(raw_roll_r):
		_right_roll_deg = raw_roll_r
	var basis_l: Basis = pose_l.get("basis_world", _left_pose_basis)
	var basis_r: Basis = pose_r.get("basis_world", _right_pose_basis)
	if basis_l.x.is_finite() and basis_l.y.is_finite() and basis_l.z.is_finite():
		_left_pose_basis = basis_l
	if basis_r.x.is_finite() and basis_r.y.is_finite() and basis_r.z.is_finite():
		_right_pose_basis = basis_r
	if not Platform.is_xr_active:
		# Desktop simulator: hands face where the camera looks, roll follows [ / ].
		var sim_b := Basis(Vector3.UP, deg_to_rad(_sim_cam_yaw_deg)) * Basis(Vector3.BACK, deg_to_rad(-_sim_wrist_roll_deg))
		_left_pose_basis = sim_b
		_right_pose_basis = sim_b
	# Mechanic-driven hand poses: Board Smash = fist; Wide Split = cup the chi orb, fist once charged.
	var pose_override := MechanicBase.HAND_POSE_NONE
	if _is_in_active_round() and active_mechanic != null:
		pose_override = active_mechanic.get_hand_pose_override()
	var override_curls := PackedFloat32Array()
	if pose_override == MechanicBase.HAND_POSE_FIST:
		override_curls = PackedFloat32Array(ZenoHandVisual.FIST_CURLS)
	elif pose_override == MechanicBase.HAND_POSE_CUP:
		override_curls = PackedFloat32Array(ZenoHandVisual.CUP_CURLS)
	elif pose_override == MechanicBase.HAND_POSE_GRIP:
		override_curls = PackedFloat32Array(ZenoHandVisual.GRIP_CURLS)
	if left_tip_visual != null:
		if not override_curls.is_empty():
			left_tip_visual.set_target_curls(override_curls)
		elif pose_l.has("curls"):
			left_tip_visual.set_target_curls(pose_l["curls"])
	if right_tip_visual != null:
		if not override_curls.is_empty():
			right_tip_visual.set_target_curls(override_curls)
		elif pose_r.has("curls"):
			right_tip_visual.set_target_curls(pose_r["curls"])
	_left_grasping = bool(pose_l.get("grasp", false)) or not Platform.is_xr_active
	_right_grasping = bool(pose_r.get("grasp", false)) or not Platform.is_xr_active

	if Platform.is_xr_active:
		var diag := "st=%d L(trk=%s prof=%s) R(trk=%s prof=%s)" % [
			GameFlow.current_state,
			str(_left_tracked),
			Platform.get_controller_profile(left_controller),
			str(_right_tracked),
			Platform.get_controller_profile(right_controller)
		]
		if diag != _last_xr_diag:
			_last_xr_diag = diag
			print("[XRInput] " + diag)

	var trig_l := bool(pose_l.get("trigger", false))
	var trig_r := bool(pose_r.get("trigger", false))
	var just_trig_l := trig_l and not _prev_left_trigger
	var just_trig_r := trig_r and not _prev_right_trigger
	_prev_left_trigger = trig_l
	_prev_right_trigger = trig_r
	if Platform.is_xr_active and is_ui_raycast_enabled():
		if just_trig_l:
			_handle_ui_primary_action(ZenoEnums.Hand.LEFT)
		if just_trig_r:
			_handle_ui_primary_action(ZenoEnums.Hand.RIGHT)
	if Platform.is_xr_active and GameFlow.current_state == ZenoEnums.AppState.CREDITS:
		_scroll_credits_with_thumbsticks(dt)

	_prev_left_local_spec = _curr_left_local_spec
	_prev_right_local_spec = _curr_right_local_spec
	_curr_left_local_spec = GameFlow.body_frame.from_godot_world(_left_world_pos)
	_curr_right_local_spec = GameFlow.body_frame.from_godot_world(_right_world_pos)

	var left_tip_world := _left_world_pos + _left_fwd_world * ZenoGeometry.HAND_STRIKE_REACH_M
	var right_tip_world := _right_world_pos + _right_fwd_world * ZenoGeometry.HAND_STRIKE_REACH_M
	_prev_left_tip_spec = _curr_left_tip_spec
	_prev_right_tip_spec = _curr_right_tip_spec
	_curr_left_tip_spec = GameFlow.body_frame.from_godot_world(left_tip_world)
	_curr_right_tip_spec = GameFlow.body_frame.from_godot_world(right_tip_world)

	_left_drop_hold_s = _push_hand_velocity(
		_left_tracked, dt, _left_drop_hold_s,
		_curr_left_local_spec.distance_to(_prev_left_local_spec),
		_curr_left_tip_spec.distance_to(_prev_left_tip_spec),
		_left_speeds, _left_tip_speeds
	)
	_right_drop_hold_s = _push_hand_velocity(
		_right_tracked, dt, _right_drop_hold_s,
		_curr_right_local_spec.distance_to(_prev_right_local_spec),
		_curr_right_tip_spec.distance_to(_prev_right_tip_spec),
		_right_speeds, _right_tip_speeds
	)

## Rep-based rounds end when the goal is met; timed rounds end only after the clock hit 0 AND
## the last live object resolved (hit or miss), so the rest starts on an empty screen.
func _step_round_end(dt: float) -> void:
	if active_mechanic == null or GameFlow.current_state != ZenoEnums.AppState.ROUND_PLAY:
		return
	if GameFlow.is_endless_mode() and not GameFlow.is_quick_break_mode:
		_round_end_ready_s = 0.0
		return
	var ready := false
	if active_mechanic.is_rep_based():
		ready = active_mechanic.is_exercise_completed()
	elif GameFlow.round_winding_down:
		active_mechanic.begin_wind_down()
		ready = not active_mechanic.has_pending_interaction()
	if not ready:
		_round_end_ready_s = 0.0
		return
	_round_end_ready_s += dt
	if _round_end_ready_s >= ROUND_END_GRACE_S:
		_round_end_ready_s = 0.0
		GameFlow.complete_active_round()

func _push_hand_velocity(
	tracked: bool,
	dt: float,
	drop_hold_s: float,
	dist_base: float,
	dist_tip: float,
	base_speeds: Array[float],
	tip_speeds: Array[float]
) -> float:
	if tracked or not Platform.is_xr_active:
		var inv_dt := 1.0 / maxf(0.001, dt)
		base_speeds.pop_front()
		base_speeds.append(dist_base * inv_dt)
		tip_speeds.pop_front()
		tip_speeds.append(dist_tip * inv_dt)
		return 0.0
	var next_hold := drop_hold_s + maxf(0.0, dt)
	if next_hold > TRACKING_VELOCITY_HOLD_S:
		base_speeds.pop_front()
		base_speeds.append(0.0)
		tip_speeds.pop_front()
		tip_speeds.append(0.0)
	return next_hold

func _get_smoothed_speed(arr: Array[float]) -> float:
	var sum := 0.0
	for v in arr:
		sum += v
	return sum / float(maxi(1, arr.size()))

func _reset_head_yaw_speeds() -> void:
	_has_prev_head_yaw = false
	for i in range(_head_yaw_speeds.size()):
		_head_yaw_speeds[i] = 0.0

func _update_active_mechanic(delta: float, in_practice: bool) -> void:
	active_mechanic.left_grasping = _left_grasping
	active_mechanic.right_grasping = _right_grasping
	# Held props (swords, fans, rope grips) snap into each fist's grip.
	active_mechanic.hand_grip_world = [
		left_tip_visual.get_grip_world() if (left_tip_visual != null and (_left_tracked or not Platform.is_xr_active)) else null,
		right_tip_visual.get_grip_world() if (right_tip_visual != null and (_right_tracked or not Platform.is_xr_active)) else null
	]

	var head_local := GameFlow.body_frame.from_godot_world(xr_camera.global_position)
	var head_fwd_spec := GameFlow.body_frame.rotate_world_to_local_spec(
		SpecSpace.to_spec(-xr_camera.global_transform.basis.z)
	)
	var head_yaw_deg := rad_to_deg(atan2(head_fwd_spec.x, head_fwd_spec.z))
	var inst_head_speed_deg_s := 0.0
	if _has_prev_head_yaw and delta > 0.0 and delta <= 0.25:
		var dyaw := absf(wrapf(head_yaw_deg - _prev_head_yaw_deg, -180.0, 180.0))
		inst_head_speed_deg_s = dyaw / maxf(0.001, delta)
		_head_yaw_speeds.pop_front()
		_head_yaw_speeds.append(inst_head_speed_deg_s)
	_prev_head_yaw_deg = head_yaw_deg
	_has_prev_head_yaw = true
	var head_speed_deg_s := _get_smoothed_speed(_head_yaw_speeds)

	var inv_dt := 1.0 / maxf(0.001, delta)
	var inst_tip_l := _curr_left_tip_spec.distance_to(_prev_left_tip_spec) * inv_dt
	var inst_tip_r := _curr_right_tip_spec.distance_to(_prev_right_tip_spec) * inv_dt
	active_mechanic.set_strike_kinematics(
		_prev_left_tip_spec,
		_curr_left_tip_spec,
		inst_tip_l if in_practice else maxf(inst_tip_l, _get_smoothed_speed(_left_tip_speeds)),
		_prev_right_tip_spec,
		_curr_right_tip_spec,
		inst_tip_r if in_practice else maxf(inst_tip_r, _get_smoothed_speed(_right_tip_speeds))
	)

	active_mechanic.update_mechanic(
		delta,
		head_local,
		head_fwd_spec,
		head_speed_deg_s,
		_prev_left_local_spec,
		_curr_left_local_spec,
		_prev_left_local_spec.distance_to(_curr_left_local_spec) * inv_dt if in_practice else _get_smoothed_speed(_left_speeds),
		_prev_right_local_spec,
		_curr_right_local_spec,
		_prev_right_local_spec.distance_to(_curr_right_local_spec) * inv_dt if in_practice else _get_smoothed_speed(_right_speeds),
		_left_roll_deg,
		_right_roll_deg
	)

func _step_exercise_practice(dt: float) -> void:
	var practice := active_mechanic
	if practice == null or practice.practice_completed:
		return
	_evaluate_safety_monitors(dt)
	if GameFlow.current_state != ZenoEnums.AppState.EXERCISE_PRACTICE:
		return
	var board := practice as BoardSmashMechanic
	if board != null:
		board.update_practice_guide(dt)
	if _practice_has_previous_pose and dt > 0.0 and dt <= 0.25:
		_update_active_mechanic(dt, true)
		if practice.practice_completed:
			GameFlow.complete_exercise_practice()
	if _exercise_practice_guide != null:
		_exercise_practice_guide.step(practice, dt)
	_practice_has_previous_pose = true

func _missing_required_controller_mask() -> int:
	if not Platform.is_xr_active or active_mechanic == null or not active_mechanic.requires_hands():
		return ZenoEnums.MissingControllers.NONE
	var hand_mode := active_mechanic.hand_mode
	var need_left := hand_mode != ZenoEnums.HandMode.RIGHT_ONLY and GameFlow.profile.left_enabled
	var need_right := hand_mode != ZenoEnums.HandMode.LEFT_ONLY and GameFlow.profile.right_enabled
	if active_mechanic.practice_mode:
		var board := active_mechanic as BoardSmashMechanic
		if board != null:
			need_left = board.practice_uses_left_hand()
			need_right = not need_left
		else:
			need_left = need_left and active_mechanic.get_practice_hand_position(ZenoEnums.Hand.LEFT, 0.0).is_finite()
			need_right = need_right and active_mechanic.get_practice_hand_position(ZenoEnums.Hand.RIGHT, 0.0).is_finite()
	var left_mask := ZenoEnums.MissingControllers.LEFT if need_left and not _left_tracked else 0
	var right_mask := ZenoEnums.MissingControllers.RIGHT if need_right and not _right_tracked else 0
	return left_mask | right_mask

func _update_controller_recovery(dt: float) -> bool:
	var state := GameFlow.current_state
	if state == ZenoEnums.AppState.PAUSED:
		var paused_mask := _missing_required_controller_mask()
		if paused_mask != ZenoEnums.MissingControllers.NONE and GameFlow.missing_controllers == ZenoEnums.MissingControllers.NONE:
			active_mechanic.on_tracking_interrupted()
		GameFlow.update_missing_controllers(paused_mask)
		_input_lost_timer_s = 0.0
		return true
	if state != ZenoEnums.AppState.ROUND_PLAY and state != ZenoEnums.AppState.EXERCISE_PRACTICE:
		GameFlow.update_missing_controllers(ZenoEnums.MissingControllers.NONE)
		_input_lost_timer_s = 0.0
		return true

	var mask := _missing_required_controller_mask()
	var had_loss := GameFlow.missing_controllers != ZenoEnums.MissingControllers.NONE
	GameFlow.update_missing_controllers(mask)
	if mask == ZenoEnums.MissingControllers.NONE:
		_input_lost_timer_s = 0.0
		if had_loss:
			_reset_motion_after_interruption()
		return not had_loss

	if not had_loss:
		active_mechanic.on_tracking_interrupted()
		active_mechanic.stop_sustained_audio()
		_reset_motion_after_interruption()
	if state == ZenoEnums.AppState.ROUND_PLAY and _pause_if_hands_in_lap(dt):
		return false
	_input_lost_timer_s += dt
	if _input_lost_timer_s >= INPUT_LOST_PAUSE_S:
		GameFlow.pause_session(ZenoEnums.PauseReason.INPUT_LOST, ZenoI18n.get_tracking_recovery_message(mask))
	return false

func _sync_arena_for_recovery(tracking_ready: bool) -> void:
	if arena_root == null:
		return
	var active := _is_in_active_round()
	var tracking_pause := GameFlow.current_pause_reason == ZenoEnums.PauseReason.INPUT_LOST and not active
	arena_root.visible = active or GameFlow.is_tracking_recovery_preview()
	arena_root.process_mode = Node.PROCESS_MODE_DISABLED if not tracking_ready or tracking_pause else Node.PROCESS_MODE_INHERIT

func _reset_motion_after_interruption() -> void:
	_practice_has_previous_pose = false
	_prev_left_local_spec = _curr_left_local_spec
	_prev_right_local_spec = _curr_right_local_spec
	_prev_left_tip_spec = _curr_left_tip_spec
	_prev_right_tip_spec = _curr_right_tip_spec
	_left_speeds.fill(0.0)
	_right_speeds.fill(0.0)
	_left_tip_speeds.fill(0.0)
	_right_tip_speeds.fill(0.0)
	_reset_head_yaw_speeds()

func _evaluate_safety_monitors(dt: float) -> void:
	var in_practice := GameFlow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE
	var uses_hands := (active_mechanic == null) or active_mechanic.requires_hands()
	if uses_hands:
		if not in_practice and _pause_if_hands_in_lap(dt):
			return

	else:
		auto_pause_monitor.reset()

	var head_local := GameFlow.body_frame.from_godot_world(xr_camera.global_position)
	if lean_monitor.evaluate(head_local.x, GameFlow.seat_anchor_local_spec.x, dt):
		lean_monitor.reset()
		GameFlow.pause_session(
			ZenoEnums.PauseReason.LEAN_WARNING,
			ZenoI18n.get_pause_message(ZenoEnums.PauseReason.LEAN_WARNING)
		)
		return

	if not in_practice and not GameFlow.is_endless_mode() and rest_monitor.evaluate(dt):
		GameFlow.pause_session(
			ZenoEnums.PauseReason.REST_REMINDER,
			ZenoI18n.get_pause_message(ZenoEnums.PauseReason.REST_REMINDER)
		)

func _pause_if_hands_in_lap(dt: float) -> bool:
	if not auto_pause_monitor.evaluate(
		_curr_left_local_spec, _curr_right_local_spec, GameFlow.profile.lap_point_from_chest_m,
		dt, _left_tracked, _right_tracked, -0.15
	):
		return false
	auto_pause_monitor.reset()
	return GameFlow.pause_session(ZenoEnums.PauseReason.AUTO_PAUSE_LAP)

func _on_target_hit_feedback(_hand: int, _points: int, streak: int, _is_solid: bool) -> void:
	var ex := GameFlow.practice_exercise_id if GameFlow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE else GameFlow.get_current_exercise_id()
	var sfx := "wood_crack" if (
		ex == ZenoEnums.ExerciseId.BOARD_SMASH
		or ex == ZenoEnums.ExerciseId.WIDE_SPLIT
		or ex == ZenoEnums.ExerciseId.TORSO_TWIST
	) else ("bell_ring" if ex == ZenoEnums.ExerciseId.SHOULDER_PRESS else "chime")
	Platform.play_sfx(sfx, streak)
	if GameFlow.is_endless_mode() or _points <= 0:
		return
	var use_strike := active_mechanic != null and active_mechanic.uses_hand_strike()
	var base_pos := _left_world_pos if _hand == ZenoEnums.Hand.LEFT else _right_world_pos
	var fwd_dir := _left_fwd_world if _hand == ZenoEnums.Hand.LEFT else _right_fwd_world
	var burst_pos := (base_pos + fwd_dir * ZenoGeometry.HAND_STRIKE_REACH_M) if use_strike else base_pos
	_spawn_hit_burst_vfx(burst_pos, _points, streak, _is_solid)

func _on_target_missed_feedback() -> void:
	Platform.play_sfx("miss", 0)

func _update_hand_motion_trails(dt: float) -> void:
	if arena_root == null or not is_inside_tree():
		return
	if active_mechanic != null and not active_mechanic.requires_hands():
		return
	_hand_trail_timer_s += dt
	if _hand_trail_timer_s < 0.045:
		return
	_hand_trail_timer_s = 0.0
	var use_strike := active_mechanic != null and active_mechanic.uses_hand_strike()
	var l_pos := (_left_world_pos + _left_fwd_world * ZenoGeometry.HAND_STRIKE_REACH_M) if use_strike else _left_world_pos
	var r_pos := (_right_world_pos + _right_fwd_world * ZenoGeometry.HAND_STRIKE_REACH_M) if use_strike else _right_world_pos
	var l_spd := maxf(_get_smoothed_speed(_left_speeds), _get_smoothed_speed(_left_tip_speeds) if use_strike else 0.0)
	var r_spd := maxf(_get_smoothed_speed(_right_speeds), _get_smoothed_speed(_right_tip_speeds) if use_strike else 0.0)
	if _left_tracked and l_spd >= 0.35:
		_spawn_hand_trail_dot(l_pos, Color(0.32, 0.88, 0.78))
	if _right_tracked and r_spd >= 0.35:
		_spawn_hand_trail_dot(r_pos, Color(0.96, 0.72, 0.32))

func _spawn_hand_trail_dot(world_pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 0.012
	sphere.height = 0.024
	sphere.radial_segments = 8
	sphere.rings = 6
	mi.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.48)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.45
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	arena_root.add_child(mi)
	mi.global_position = world_pos

	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.12, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tw.chain().tween_callback(mi.queue_free)

func _spawn_hit_burst_vfx(world_pos: Vector3, points: int, streak: int, is_solid: bool) -> void:
	if arena_root == null or not is_inside_tree():
		return
	var local_spec := GameFlow.body_frame.from_godot_world(world_pos)
	var safe_spec := Vector3(
		clampf(local_spec.x, -0.38, 0.38),
		clampf(local_spec.y + 0.08, -0.02, 0.24),
		clampf(local_spec.z, 1.05, 1.45)
	)
	var spawn_world := GameFlow.body_frame.to_godot_world(safe_spec)

	var popup := Label3D.new()
	popup.text = "+%d%s" % [points, " x%d" % streak if streak >= 2 else ""]
	popup.font_size = 24 if is_solid else 20
	popup.outline_size = 5
	popup.pixel_size = 0.0010
	popup.modulate = Color(0.95, 0.86, 0.42) if is_solid else Color(0.76, 0.94, 0.80)
	popup.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	arena_root.add_child(popup)
	popup.global_position = spawn_world

	var tw := popup.create_tween()
	tw.set_parallel(true)
	tw.tween_property(popup, "global_position:y", spawn_world.y + 0.16, 0.42)
	tw.tween_property(popup, "modulate:a", 0.0, 0.42)
	tw.chain().tween_callback(popup.queue_free)

func _on_flow_state_changed(prev: int, next_state: int) -> void:
	var practice_state := ZenoEnums.AppState.EXERCISE_PRACTICE
	var was_in_practice := prev == practice_state or (prev == ZenoEnums.AppState.PAUSED and GameFlow.state_before_pause == practice_state)
	if next_state == practice_state:
		_practice_has_previous_pose = false
		_reset_head_yaw_speeds()
		lean_monitor.reset()
		_input_lost_timer_s = 0.0
		if prev != ZenoEnums.AppState.PAUSED or active_mechanic == null \
			or (GameFlow.practice_feedback_remaining_s == 0.0 and active_mechanic.body_frame != GameFlow.body_frame):
			var exercise_id := GameFlow.practice_exercise_id
			active_mechanic = _instantiate_exercise(exercise_id)
			active_mechanic.setup(
				exercise_id, GameFlow.profile, GameFlow.body_frame,
				GameFlow.get_current_preset(), int(GameFlow.settings.get("hand_mode", ZenoEnums.HandMode.BOTH_HANDS)), arena_root, true
			)
			_exercise_practice_guide = null
			if active_mechanic is BoardSmashMechanic:
				(active_mechanic as BoardSmashMechanic).start_practice()
			else:
				_exercise_practice_guide = ExercisePracticeGuide.new()
				arena_root.add_child(_exercise_practice_guide)
				_exercise_practice_guide.setup(active_mechanic)
		elif active_mechanic is BoardSmashMechanic:
			active_mechanic.on_tracking_interrupted()
	elif was_in_practice and active_mechanic != null:
		active_mechanic.stop_sustained_audio()
		if next_state != ZenoEnums.AppState.PAUSED:
			active_mechanic.clear_arena()
			active_mechanic = null
			_exercise_practice_guide = null
	if next_state == ZenoEnums.AppState.ROUND_PLAY:
		_reset_head_yaw_speeds()
	if prev == ZenoEnums.AppState.ROUND_PLAY and next_state != ZenoEnums.AppState.ROUND_PLAY and active_mechanic != null:
		# Pause / outro / exit: cut sustained SFX (chi-orb charge); it restarts if the gather resumes.
		active_mechanic.stop_sustained_audio()
		reach_diag.end_round(GameFlow.profile)
	if (prev == ZenoEnums.AppState.PAUSED) and (next_state == ZenoEnums.AppState.ROUND_PLAY or next_state == ZenoEnums.AppState.ROUND_INTRO):
		_reset_motion_after_interruption()
		if active_mechanic != null:
			var latest_off := GameFlow.get_target_distance_offset_m()
			if absf(latest_off - _active_mech_dist_offset_m) > 0.001:
				_active_mech_dist_offset_m = latest_off
				active_mechanic.apply_target_distance_offset(_active_mech_dist_offset_m)
	if arena_root != null:
		arena_root.visible = _is_in_active_round()
	if next_state == ZenoEnums.AppState.ROUND_OUTRO and prev == ZenoEnums.AppState.ROUND_PLAY and active_mechanic != null:
		# Rest starts on a clean screen: only the UI stays up between rounds.
		active_mechanic.clear_arena()
	if next_state == ZenoEnums.AppState.CALIBRATION:
		calibration_ctrl.working_profile = GameFlow.profile
		calibration_ctrl.start_calibration()
	elif next_state == ZenoEnums.AppState.MAIN_MENU \
		or next_state == ZenoEnums.AppState.RESULTS \
		or next_state == ZenoEnums.AppState.EXERCISE_SELECT \
		or next_state == ZenoEnums.AppState.EXERCISE_PREVIEW \
		or next_state == ZenoEnums.AppState.MODE_SELECT \
		or next_state == ZenoEnums.AppState.WEIGHT_INPUT:
		if active_mechanic != null:
			active_mechanic.clear_arena()
			active_mechanic = null
	if next_state == ZenoEnums.AppState.RESULTS or next_state == ZenoEnums.AppState.SESSION_START:
		Platform.play_sfx("gong", 0)
	var standalone_practice := GameFlow.practice_from_preview and (next_state == practice_state or next_state == ZenoEnums.AppState.PAUSED)
	Platform.play_music(ZenoMusic.TRACK_MENU if standalone_practice else ZenoMusic.track_for_state(next_state, Platform.current_music_track))

func _on_round_started(_round_idx: int, exercise_id: int) -> void:
	auto_pause_monitor.reset()
	lean_monitor.reset()
	_reset_head_yaw_speeds()
	_input_lost_timer_s = 0.0
	_round_end_ready_s = 0.0
	_active_mech_dist_offset_m = GameFlow.get_target_distance_offset_m()
	active_mechanic = _instantiate_exercise(exercise_id)
	active_mechanic.endless_mode = GameFlow.is_endless_mode()
	active_mechanic.setup(
		exercise_id,
		GameFlow.profile,
		GameFlow.body_frame,
		GameFlow.get_current_preset(),
		int(GameFlow.settings.get("hand_mode", ZenoEnums.HandMode.BOTH_HANDS)),
		arena_root
	)
	GameFlow.require_explicit_round_completion = false if (GameFlow.is_endless_mode() and not GameFlow.is_quick_break_mode) else active_mechanic.is_rep_based()
	reach_diag.begin_round(str(ZenoEnums.ExerciseId.keys()[ZenoEnums.ExerciseId.values().find(exercise_id)]), GameFlow.profile)
	Platform.play_sfx("chime", 0)

func _instantiate_exercise(exercise_id: int) -> MechanicBase:
	match exercise_id:
		ZenoEnums.ExerciseId.BOARD_SMASH: return BoardSmashMechanic.new()
		ZenoEnums.ExerciseId.WIDE_SPLIT: return WideSplitMechanic.new()
		ZenoEnums.ExerciseId.SKY_REACH: return SkyReachMechanic.new()
		ZenoEnums.ExerciseId.ORBIT_FLOW: return OrbitFlowMechanic.new()
		ZenoEnums.ExerciseId.WRIST_TWIST: return WristTwistMechanic.new()
		ZenoEnums.ExerciseId.TORSO_TWIST: return TorsoTwistMechanic.new()
		ZenoEnums.ExerciseId.HORIZON_GAZE: return HorizonGazeMechanic.new()
		ZenoEnums.ExerciseId.SHOULDER_PRESS: return ShoulderPressMechanic.new()
		ZenoEnums.ExerciseId.BICEP_CURL: return BicepCurlMechanic.new()
		ZenoEnums.ExerciseId.ARM_CIRCLES: return ArmCirclesMechanic.new()
		ZenoEnums.ExerciseId.LATERAL_RAISE: return LateralRaiseMechanic.new()
		_: return BoardSmashMechanic.new()

## Either thumbstick scrolls the Credits list (push up = scroll up), on PICO and Quest alike.
func _scroll_credits_with_thumbsticks(dt: float) -> void:
	var y := 0.0
	for ctrl: XRController3D in [left_controller, right_controller]:
		if ctrl != null and Platform.is_controller_connected(ctrl):
			var v := ctrl.get_vector2("primary").y
			if absf(v) > absf(y):
				y = v
	if absf(y) < CREDITS_STICK_DEADZONE:
		return
	var strength := (absf(y) - CREDITS_STICK_DEADZONE) / (1.0 - CREDITS_STICK_DEADZONE)
	world_ui.scroll_credits(-signf(y) * strength * CREDITS_STICK_SPEED_PX_S * dt)

func _handle_ui_primary_action(hand: int) -> void:
	if not Platform.is_xr_active:
		return
	if float(_ui_click_cooldown_s.get(hand, 0.0)) > 0.0:
		return
	_ui_click_cooldown_s[hand] = UI_CLICK_COOLDOWN_S
	_active_ui_hand = hand

	var ctrl := left_controller if hand == ZenoEnums.Hand.LEFT else right_controller
	if is_ui_raycast_enabled():
		var ray := Platform.get_ui_pointer_ray(hand, ctrl)
		if bool(ray.get("valid", false)) and world_ui.process_pointer_ray(ray["origin"], ray["dir"], true, true, false):
			world_ui.process_pointer_ray(ray["origin"], ray["dir"], false, false, true)
			return
	if GameFlow.current_state == ZenoEnums.AppState.CALIBRATION:
		_confirm_calibration_step()
	elif GameFlow.current_state == ZenoEnums.AppState.PAUSED \
		and GameFlow.current_pause_reason != ZenoEnums.PauseReason.INPUT_LOST:
		# Controllers: trigger anywhere resumes (after the countdown).
		GameFlow.request_resume_with_countdown()

func _on_app_focus_lost() -> void:
	Platform.stop_zeno_voice()
	if _is_in_active_round():
		GameFlow.pause_session(
			ZenoEnums.PauseReason.SYSTEM_MENU,
			ZenoI18n.get_pause_message(ZenoEnums.PauseReason.SYSTEM_MENU)
		)

func _notification(what: int) -> void:
	# Android: the app is backgrounded (home button, system menu) -> pause the round.
	if what == NOTIFICATION_APPLICATION_PAUSED and Platform.is_xr_active:
		_on_app_focus_lost()

func _on_xr_button_pressed(action_name: String, hand: int) -> void:
	if action_name == "menu_button":
		if GameFlow.current_state == ZenoEnums.AppState.PAUSED:
			GameFlow.request_resume_with_countdown()
		elif _is_in_active_round():
			GameFlow.pause_session(ZenoEnums.PauseReason.MANUAL)
		elif GameFlow.current_state == ZenoEnums.AppState.MODE_SELECT:
			GameFlow.close_mode_select()
		elif GameFlow.current_state == ZenoEnums.AppState.WEIGHT_INPUT:
			GameFlow.cancel_weight_input()
		elif GameFlow.current_state != ZenoEnums.AppState.MAIN_MENU:
			GameFlow.return_to_main_menu()
	elif (action_name == "ax_button" or action_name == "by_button") and _is_in_active_round():
		# Mid-round the face buttons have no other job: any of A / B / X / Y pauses instantly
		# (the menu button is awkward to reach, and on PICO it is often the system button).
		Platform.play_sfx("menu_click", 0)
		GameFlow.pause_session(ZenoEnums.PauseReason.MANUAL)
	elif action_name == "trigger_click" or action_name == "ax_button":
		_handle_ui_primary_action(hand)
	elif action_name == "by_button":
		if GameFlow.current_state == ZenoEnums.AppState.CALIBRATION:
			_skip_calibration_step()
		elif GameFlow.current_state == ZenoEnums.AppState.PAUSED:
			# Never throw a paused workout away on a stray B/Y: it resumes, like A/X / trigger.
			if GameFlow.current_pause_reason != ZenoEnums.PauseReason.INPUT_LOST:
				GameFlow.request_resume_with_countdown()
		elif GameFlow.current_state == ZenoEnums.AppState.MODE_SELECT:
			GameFlow.close_mode_select()
		elif GameFlow.current_state == ZenoEnums.AppState.WEIGHT_INPUT:
			GameFlow.cancel_weight_input()
		elif GameFlow.current_state != ZenoEnums.AppState.MAIN_MENU:
			GameFlow.return_to_main_menu()
	elif action_name == "primary_click":
		# Thumbstick click = View Recenter shortcut, ONLY on the Main Menu (before a workout starts).
		# Every other state ignores it, so a stray stick press never re-anchors BodyFrame mid-session.
		if GameFlow.current_state == ZenoEnums.AppState.MAIN_MENU:
			_recenter_seated_view()

func _on_tracking_origin_recentered() -> void:
	_rebuild_body_frame_from_camera()
	if _is_in_active_round():
		GameFlow.pause_session(
			ZenoEnums.PauseReason.RECENTER_REQUIRED,
			ZenoI18n.get_pause_message(ZenoEnums.PauseReason.RECENTER_REQUIRED)
		)

func _confirm_calibration_step() -> void:
	var head_spec := SpecSpace.to_spec(xr_camera.global_position)
	var head_fwd_spec := SpecSpace.to_spec(-xr_camera.global_transform.basis.z)
	var left_spec := SpecSpace.to_spec(_left_world_pos)
	var right_spec := SpecSpace.to_spec(_right_world_pos)

	if not Platform.is_xr_active and calibration_ctrl.is_capturing_overhead():
		left_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(-0.20, 0.72, 0.02))
		right_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(0.20, 0.72, 0.02))
	elif not Platform.is_xr_active and calibration_ctrl.current_step == ZenoEnums.CalibrationStep.COMFORT_REACH:
		left_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(-0.20, 0.12, 0.60))
		right_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(0.20, 0.12, 0.60))
	elif not Platform.is_xr_active and calibration_ctrl.is_capturing_desk():
		left_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(-0.15, -0.19, 0.25))
		right_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(0.15, -0.19, 0.25))
	elif not Platform.is_xr_active and calibration_ctrl.current_step == ZenoEnums.CalibrationStep.LAP_ZONE:
		left_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(-0.10, -0.45, 0.20))
		right_spec = calibration_ctrl.current_body_frame.to_world_spec(Vector3(0.10, -0.45, 0.20))

	var done := calibration_ctrl.confirm_current_step(head_spec, head_fwd_spec, left_spec, right_spec)
	if done:
		GameFlow.on_calibration_finished(
			calibration_ctrl.working_profile,
			calibration_ctrl.current_body_frame,
			calibration_ctrl.seat_anchor_local_spec,
			calibration_ctrl.seated_height_m
		)
		print(ReachDiagnostics.describe_profile(GameFlow.profile).replace("[Reach] profile", "[Reach] calibrated"))

func _skip_calibration_step() -> void:
	var done := calibration_ctrl.skip_current_step()
	if done:
		GameFlow.on_calibration_finished(
			calibration_ctrl.working_profile,
			calibration_ctrl.current_body_frame,
			calibration_ctrl.seat_anchor_local_spec,
			calibration_ctrl.seated_height_m
		)
		print(ReachDiagnostics.describe_profile(GameFlow.profile).replace("[Reach] profile", "[Reach] calibrated"))

func _trigger_auto_action() -> void:
	if active_mechanic != null and GameFlow.current_state == ZenoEnums.AppState.ROUND_PLAY:
		active_mechanic.simulate_auto_action()

func _handle_desktop_simulator_input(dt: float) -> void:
	if Platform.is_xr_active:
		return

	if Input.is_key_pressed(KEY_LEFT):
		_sim_cam_yaw_deg = clampf(_sim_cam_yaw_deg + 85.0 * dt, -85.0, 85.0)
	if Input.is_key_pressed(KEY_RIGHT):
		_sim_cam_yaw_deg = clampf(_sim_cam_yaw_deg - 85.0 * dt, -85.0, 85.0)
	if Input.is_key_pressed(KEY_UP):
		_sim_cam_pitch_deg = clampf(_sim_cam_pitch_deg + 70.0 * dt, -50.0, 50.0)
	if Input.is_key_pressed(KEY_DOWN):
		_sim_cam_pitch_deg = clampf(_sim_cam_pitch_deg - 70.0 * dt, -50.0, 50.0)

	if Input.is_key_pressed(KEY_W):
		_sim_cam_offset_local.z = clampf(_sim_cam_offset_local.z - 0.65 * dt, -0.55, 0.45)
	if Input.is_key_pressed(KEY_S):
		_sim_cam_offset_local.z = clampf(_sim_cam_offset_local.z + 0.65 * dt, -0.55, 0.45)
	if Input.is_key_pressed(KEY_Z):
		_sim_cam_offset_local.x = clampf(_sim_cam_offset_local.x - 0.45 * dt, -0.32, 0.32)
	if Input.is_key_pressed(KEY_X):
		_sim_cam_offset_local.x = clampf(_sim_cam_offset_local.x + 0.45 * dt, -0.32, 0.32)

	if Input.is_key_pressed(KEY_BRACKETLEFT):
		_sim_wrist_roll_deg = clampf(_sim_wrist_roll_deg - 95.0 * dt, -95.0, 95.0)
	if Input.is_key_pressed(KEY_BRACKETRIGHT):
		_sim_wrist_roll_deg = clampf(_sim_wrist_roll_deg + 95.0 * dt, -95.0, 95.0)

	xr_camera.position = Vector3(_sim_cam_offset_local.x, 1.18, _sim_cam_offset_local.z)
	xr_camera.rotation_degrees = Vector3(_sim_cam_pitch_deg, _sim_cam_yaw_deg, 0.0)

	var mouse_pos := get_viewport().get_mouse_position()
	if Input.is_key_pressed(KEY_Q):
		left_controller.global_position = xr_camera.project_position(mouse_pos, _sim_left_depth_m)
	if Input.is_key_pressed(KEY_E):
		right_controller.global_position = xr_camera.project_position(mouse_pos, _sim_right_depth_m)

func _unhandled_input(event: InputEvent) -> void:
	if not Platform.is_xr_active and event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var motion := event as InputEventMouseMotion
		_sim_cam_yaw_deg = clampf(_sim_cam_yaw_deg - motion.relative.x * 0.25, -85.0, 85.0)
		_sim_cam_pitch_deg = clampf(_sim_cam_pitch_deg - motion.relative.y * 0.25, -50.0, 50.0)

	if not Platform.is_xr_active and is_ui_raycast_enabled() and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not Input.is_key_pressed(KEY_Q) and not Input.is_key_pressed(KEY_E):
			var mb := event as InputEventMouseButton
			var r_orig := xr_camera.project_ray_origin(mb.position)
			var r_dir := xr_camera.project_ray_normal(mb.position)
			world_ui.process_pointer_ray(r_orig, r_dir, mb.pressed, mb.pressed, not mb.pressed)

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_sim_left_depth_m = clampf(_sim_left_depth_m + 0.04, 0.15, 0.85)
			_sim_right_depth_m = clampf(_sim_right_depth_m + 0.04, 0.15, 0.85)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_sim_left_depth_m = clampf(_sim_left_depth_m - 0.04, 0.15, 0.85)
			_sim_right_depth_m = clampf(_sim_right_depth_m - 0.04, 0.15, 0.85)

	if event is InputEventKey and event.pressed and not event.echo \
		and GameFlow.current_state == ZenoEnums.AppState.WEIGHT_INPUT and world_ui.handle_weight_key(event.keycode):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_H:
				_sim_cam_yaw_deg = 0.0
				_sim_cam_pitch_deg = 0.0
				_sim_cam_offset_local = Vector3.ZERO
				_sim_wrist_roll_deg = 0.0
				xr_camera.position = Vector3(0.0, 1.18, 0.0)
				xr_camera.rotation_degrees = Vector3.ZERO
			KEY_TAB:
				_trigger_auto_action()
			KEY_N:
				GameFlow.skip_current_phase()
			KEY_R:
				Platform.simulate_recenter()
			KEY_ESCAPE:
				if _is_in_active_round():
					GameFlow.pause_session(ZenoEnums.PauseReason.MANUAL)
				elif GameFlow.current_state == ZenoEnums.AppState.MODE_SELECT:
					GameFlow.close_mode_select()
				elif GameFlow.current_state == ZenoEnums.AppState.WEIGHT_INPUT:
					GameFlow.cancel_weight_input()
				elif GameFlow.current_state != ZenoEnums.AppState.MAIN_MENU:
					GameFlow.return_to_main_menu()
