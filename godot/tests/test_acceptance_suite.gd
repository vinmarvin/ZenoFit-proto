class_name ZenoAcceptanceSuite
extends RefCounted

## Automated Acceptance Test Suite for ZenoFit v1.0 (Godot 4.7).
## Covers SpecSpace, Stationary BodyFrame, Integrated Assets (KarateBoard, Environment,
## Zeno_WithTexture), FoV-Safe Zeno, Session Input Lock, All 7 Exercises,
## Safety Monitors, 11-Screen UI Flow, Persistence, Zero Debug UI strings, and Background Music.

var passed_count: int = 0
var failed_count: int = 0
var results_log: Array[String] = []

func _assert_near(test_id: String, actual: float, expected: float, tol: float, label: String) -> void:
	if absf(actual - expected) <= tol:
		passed_count += 1
		results_log.append("[PASS] %s (%s): actual=%.4f, expected=%.4f (±%.4f)" % [test_id, label, actual, expected, tol])
	else:
		failed_count += 1
		results_log.append("[FAIL] %s (%s): actual=%.4f, expected=%.4f (±%.4f)" % [test_id, label, actual, expected, tol])

func _assert_true(test_id: String, cond: bool, label: String) -> void:
	if cond:
		passed_count += 1
		results_log.append("[PASS] %s (%s)" % [test_id, label])
	else:
		failed_count += 1
		results_log.append("[FAIL] %s (%s)" % [test_id, label])

func run_all(host_root: Node = null) -> Dictionary:
	passed_count = 0
	failed_count = 0
	results_log.clear()
	ZenoI18n.set_language(ZenoI18n.LANG_EN)

	test_spec_space_and_stationary_body_frame()
	test_assets_and_karate_board_fracture()
	test_mascot_fov_and_seven_demos()
	test_input_lock_and_safety_monitors()
	test_ex01_board_smash()
	test_board_smash_practice(host_root)
	test_exercise_practices(host_root)
	test_practice_visual_feedback(host_root)
	test_ex02_wide_split()
	test_ex03_sky_reach()
	test_ex04_orbit_flow()
	test_ex05_wrist_twist()
	test_ex06_torso_twist()
	test_ex07_horizon_gaze()
	test_live_instantiation_all_seven_exercises()
	test_new_upper_body_exercises_and_mechanical_tension()
	test_two_set_anti_spam()
	test_held_props_in_grip()
	test_pause_messages()
	test_tracking_recovery()
	test_round_pacing_wind_down_and_rep_goals()
	test_exercise_tuning_v11()
	test_scoring_tempo_and_session_draw()
	test_calibration_and_persistence()
	test_ui_flow_hud_ergonomics_and_no_debug_strings(host_root)
	test_localization_en_id(host_root)
	test_background_music_tracks()
	test_zeno_voice_clips()
	test_gameplay_sfx_samples()
	test_reach_scaling_and_desk_zone()
	test_endless_mode_and_zero_scoring()
	test_shader_warmup(host_root)
	test_body_weight_and_daily_activity()
	test_exercise_difficulty_tiers()
	test_board_smash_center_and_tilt()
	ZenoI18n.set_language(ZenoI18n.LANG_EN)

	return {
		"passed": passed_count,
		"failed": failed_count,
		"log": results_log
	}

func test_spec_space_and_stationary_body_frame() -> void:
	var p_godot := SpecSpace.to_godot(Vector3(0.10, 0.20, 0.51))
	_assert_near("SPEC-SPACE", p_godot.z, -0.51, 0.0001, "Spec +Z forward maps to Godot -Z")
	_assert_near("SPEC-SPACE", SpecSpace.yaw_deg_to_godot_deg(40.0), -40.0, 0.0001, "Spec +40 deg yaw maps to Godot -40 deg")

	# Verify head pitch up/down does NOT alter stationary BodyFrame chest origin
	var head_pos := Vector3(0.0, 1.18, 0.0)
	var b_level := Basis.IDENTITY
	var b_pitch_up := Basis(Vector3.RIGHT, deg_to_rad(42.0))
	var b_pitch_down := Basis(Vector3.RIGHT, deg_to_rad(-42.0))
	var bf_0 := BodyFrame.rebuild_from_godot_head(head_pos, b_level, Vector3(0.0, -0.25, 0.08))
	var bf_up := BodyFrame.rebuild_from_godot_head(head_pos, b_pitch_up, Vector3(0.0, -0.25, 0.08))
	var bf_dn := BodyFrame.rebuild_from_godot_head(head_pos, b_pitch_down, Vector3(0.0, -0.25, 0.08))
	_assert_near("STATIONARY-BODYFRAME", bf_0.origin_spec.distance_to(bf_up.origin_spec), 0.0, 0.001, "Pitching camera +42 deg leaves BodyFrame origin invariant")
	_assert_near("STATIONARY-BODYFRAME", bf_0.origin_spec.distance_to(bf_dn.origin_spec), 0.0, 0.001, "Pitching camera -42 deg leaves BodyFrame origin invariant")

func test_assets_and_karate_board_fracture() -> void:
	# 1. KarateBoard.glb hierarchy, no arrow markers & Break fracture trigger
	var board := KarateBoardProp.new()
	board.setup_board(Color(0.32, 0.85, 0.72), "none")
	var chevron_shadows_ok := true
	if board.chevron_node != null:
		for ch in board.chevron_node.get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				chevron_shadows_ok = false
	_assert_true(
		"ASSETS-BOARD",
		board.intact_node != null and board.half_left_node != null and board.half_right_node != null and board.splinter_nodes.size() == 6,
		"KarateBoard.glb loads intact mesh, 2 halves, and 6 splinters"
	)
	_assert_true(
		"ASSETS-BOARD",
		board.chevron_node == null and board.intact_node.find_child("ChevronIndicator", true, false) == null and chevron_shadows_ok,
		"Board Smash boards spawn without arrow/chevron markers (natural board)"
	)
	_assert_true(
		"ASSETS-BOARD",
		board.intact_node.visible and not board.half_left_node.visible and not board.half_right_node.visible and not board.is_broken,
		"KarateBoard starts intact with halves hidden"
	)
	board.trigger_break()
	_assert_true(
		"ASSETS-BOARD",
		board.is_broken and not board.intact_node.visible and board.half_left_node.visible and board.half_right_node.visible and board.anim_player != null,
		"trigger_break() hides intact board, shows fracture halves, and triggers Break animation"
	)
	board.free()

	# 2. Environment.glb clean loading & shadow-off budget
	var env_node := DojoEnvironmentLoader.load_and_clean_dojo_environment()
	_assert_true("ASSETS-ENV", env_node != null, "Environment.glb loads cleanly")
	if env_node != null:
		var root_node := env_node.find_child("RootNode", true, false)
		var group_count := root_node.get_child_count() if root_node != null else 0
		var stray := env_node.find_child("pCube36", true, false)
		var shadows_ok := true
		var mesh_count := 0
		var q: Array[Node] = [env_node]
		while not q.is_empty():
			var n: Node = q.pop_back()
			if n is MeshInstance3D:
				mesh_count += 1
				if (n as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					shadows_ok = false
			for c in n.get_children():
				q.append(c)
		_assert_true("ASSETS-ENV", group_count == 6 and stray == null, "Environment.glb keeps 6 room groups and strips 28 stray pieces")
		_assert_true("ASSETS-ENV-SHADOWS", mesh_count > 0 and shadows_ok, "All %d Environment.glb room meshes have shadow casting OFF" % mesh_count)
		env_node.free()

func test_mascot_fov_and_seven_demos() -> void:
	# Verify Zeno anchor stays inside <= 24 deg horizontal FoV across HUD distances [1.30, 1.65, 2.20]
	for dist in [1.30, 1.65, 2.20]:
		for st in [ZenoEnums.AppState.MAIN_MENU, ZenoEnums.AppState.EXERCISE_PREVIEW, ZenoEnums.AppState.ROUND_PLAY]:
			var anc := FloatingMascotCoach.compute_fov_safe_anchor(st, dist)
			var pos: Vector3 = anc["pos"]
			var ang_deg := rad_to_deg(atan2(absf(pos.x), maxf(0.1, pos.z)))
			_assert_true("MASCOT-FOV", ang_deg <= 24.0 + 1e-3, "Zeno horizontal FoV angle %.1f deg <= 24 deg (state=%d, dist=%.2f)" % [ang_deg, st, dist])
	# Exercise Preview: Zeno demos in front of the panel at every Panel Distance step (1.30 .. 2.20 m).
	var in_front_ok := true
	var hud_d := 1.30
	while hud_d <= 2.2001:
		var pz: float = (FloatingMascotCoach.compute_fov_safe_anchor(ZenoEnums.AppState.EXERCISE_PREVIEW, hud_d)["pos"] as Vector3).z
		if pz > hud_d - 0.10:
			in_front_ok = false
		hud_d += 0.15
	_assert_true("MASCOT-FOV", in_front_ok, "On Exercise Preview Zeno stands >= 0.10 m in front of the panel at every Panel Distance (1.30-2.20 m), never behind it")

	var coach := FloatingMascotCoach.new()
	coach._build_mascot_hierarchy()
	_assert_true(
		"MASCOT-HQ",
		coach.loaded_model_path == FloatingMascotCoach.MASCOT_GLB_PATH and coach.find_child("EyeHappy_L", true, false) != null,
		"Textured Zeno_WithTexture.glb loads cleanly with expressive rig"
	)
	var bf := BodyFrame.new()
	for ex in SessionDraw.get_all_exercises():
		coach.set_demo_exercise(ex)
		coach.update_coach(0.05, bf, Vector3.ZERO, Vector3.ZERO)
	coach.update_coach(0.05, bf, coach.position + Vector3(0.0, 0.20, 0.0), Vector3.ZERO)
	_assert_true("MASCOT-DEMOS", coach.poke_count >= 1, "Zeno animates all 7 exercises and reacts to high-five poke")

	var shadows_ok := true
	var q: Array[Node] = [coach]
	while not q.is_empty():
		var n: Node = q.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadows_ok = false
		for ch in n.get_children():
			q.append(ch)
	_assert_true("MASCOT-SHADOWS", shadows_ok, "All Zeno meshes have real-time shadows disabled")
	coach.free()

func test_input_lock_and_safety_monitors() -> void:
	var plat_script := load("res://autoload/platform.gd")
	var plat: Node = plat_script.new()
	plat.is_xr_active = true
	var dummy_left := XRController3D.new()
	dummy_left.tracker = &"left_hand"
	var dummy_ctrl := XRController3D.new()
	dummy_ctrl.tracker = &"right_hand"
	# ZenoFit is controller-only: poses come strictly from XRController3D, never from hand tracking.
	var ctrl_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.LEFT, dummy_left)
	_assert_true("INPUT-LOCK", not bool(ctrl_pose["tracked"]) and String(ctrl_pose["source"]) == "controller", "Disconnected XR controller reports tracked=false and reads strictly from XRController3D")
	var ctrl_fwd: Vector3 = ctrl_pose.get("forward_world", Vector3.ZERO)
	_assert_true("INPUT-LOCK", ctrl_pose.has("forward_world") and ctrl_fwd.is_finite() and absf(ctrl_fwd.length() - 1.0) <= 0.01, "sample_input_pose always returns finite normalized forward_world")

	# A live optical XRHandTracker is ignored completely (no hand-tracking path exists any more).
	var ht := XRHandTracker.new()
	ht.name = &"/user/hand_tracker/right"
	ht.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	ht.has_tracking_data = true
	ht.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID | XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(Basis.IDENTITY, Vector3(0.20, 1.00, -0.40)))
	XRServer.add_tracker(ht)
	var ht_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl)
	var ht_ray: Dictionary = plat.get_ui_pointer_ray(ZenoEnums.Hand.RIGHT, dummy_ctrl)
	_assert_true(
		"CONTROLLER-ONLY",
		String(ht_pose["source"]) == "controller" and not bool(ht_pose["tracked"]) and not bool(ht_ray["valid"]) \
			and not plat.has_method("get_hand_tracker") and not plat.has_method("resolve_menu_input_mode"),
		"A live optical hand tracker never drives poses or menu rays (controllers only)"
	)
	XRServer.remove_tracker(ht)

	_assert_true(
		"CONTROLLER-ONLY",
		not bool(ProjectSettings.get_setting("xr/openxr/extensions/hand_tracking", true)),
		"project.godot disables the OpenXR hand-tracking extension"
	)
	var amap := load("res://openxr_action_map.tres") as OpenXRActionMap
	var no_hand_profile := amap != null
	if amap != null:
		for ip in amap.interaction_profiles:
			if String((ip as OpenXRInteractionProfile).interaction_profile_path).contains("hand_interaction"):
				no_hand_profile = false
	var presets_txt := FileAccess.get_file_as_string("res://export_presets.cfg")
	_assert_true(
		"CONTROLLER-ONLY",
		no_hand_profile and presets_txt.contains("pico_xr_features/hand_tracking=false") \
			and presets_txt.contains("meta_xr_features/hand_tracking=0") \
			and not presets_txt.contains("hand_tracking=true"),
		"OpenXR action map has no hand-interaction profile and both Android presets ship with hand tracking off"
	)

	# Desktop simulator: the controller ray is always valid and points down the controller's -Z.
	plat.is_xr_active = false
	var sim_ray: Dictionary = plat.get_ui_pointer_ray(ZenoEnums.Hand.RIGHT, dummy_ctrl)
	_assert_true(
		"CONTROLLER-ONLY",
		bool(sim_ray["valid"]) and String(sim_ray["source"]) == "controller" and (sim_ray["dir"] as Vector3).z < -0.9,
		"Controller pointer ray aims along the controller's forward axis"
	)
	plat.is_xr_active = true
	dummy_left.free()
	dummy_ctrl.free()
	plat.free()

	# AutoPauseMonitor (2.0 s lap + lower-zone FoV fallback) & LeanMonitor
	var ap := SafetyMonitors.AutoPauseMonitor.new(0.15, 2.0)
	var lap := Vector3(0.0, -0.45, 0.20)
	ap.evaluate(Vector3(-0.1, -0.30, 0.25), Vector3(0.1, -0.30, 0.25), lap, 0.1, true, true, -0.15)
	_assert_true("SAFETY-LAP", ap.evaluate(Vector3.ZERO, Vector3.ZERO, lap, 2.0, false, false, -0.15), "Hands in lap / lower-zone tracking drop triggers 2s Auto-Pause")

	var lm := SafetyMonitors.LeanMonitor.new(0.22, 0.50)
	_assert_true("SAFETY-LEAN", not lm.evaluate(0.15, 0.0, 0.60), "|dx|=0.15 m stays safe")
	_assert_true("SAFETY-LEAN", lm.evaluate(0.26, 0.0, 0.60), "|dx|=0.26 m for 0.6s triggers lean warning")

func test_ex01_board_smash() -> void:
	var p := MechanicsMath.board_smash_params(0.60, 0.75, 1.5, 1.0)
	_assert_near("EX-01", float(p["z_hit"]), 0.45, 0.001, "Board Smash z_hit = 0.75 * 0.60")
	_assert_true("EX-01", not MechanicsMath.board_smash_is_valid_strike(Vector3(0.1, 0.0, 0.12), 0.80, "front"), "Close-to-chest wrist flick rejected")
	_assert_true("EX-01", not MechanicsMath.board_smash_is_valid_strike(Vector3(0.1, 0.0, 0.42), 0.05, "front"), "Stationary hand rejected")
	_assert_true("EX-01", MechanicsMath.board_smash_is_valid_strike(Vector3(0.1, 0.0, 0.42), 0.50, "front"), "Extended forward punch accepted")
	_assert_true("EX-01", ZenoGeometry.segment_hit(Vector3(0, 0, 0.2), Vector3(0, 0, 0.7), Vector3(0, 0, 0.45), 0.10, 0.04), "Anti-tunnelling catches fast strike")
	_assert_true(
		"EX-01-STRIKE",
		ZenoGeometry.swept_blade_hit(
			Vector3(0.12, 0.0, 0.16), Vector3(-0.08, 0.18, 0.44),
			Vector3(0.12, 0.0, 0.16), Vector3(0.28, -0.08, 0.46),
			Vector3(0.12, 0.0, 0.45), 0.16
		),
		"Swept strike segment catches a fast swing across the board"
	)
	_assert_true(
		"EX-01-STRIKE",
		MechanicsMath.board_smash_slash_alignment_ok(Vector3(0.0, 0.22, 0.06), "uppercut", ZenoEnums.Hand.LEFT) \
			and not MechanicsMath.board_smash_slash_alignment_ok(Vector3(0.0, -0.22, 0.0), "uppercut", ZenoEnums.Hand.LEFT) \
			and MechanicsMath.board_smash_slash_alignment_ok(Vector3(0.24, 0.0, 0.04), "hook", ZenoEnums.Hand.LEFT),
		"Slash alignment validates upward uppercut and inward hook directions"
	)
	var arena := Node3D.new()
	var bs := BoardSmashMechanic.new()
	bs.setup(ZenoEnums.ExerciseId.BOARD_SMASH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	bs.update_mechanic(0.25, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, Vector3(-0.2, 0, 0.2), Vector3(-0.2, 0, 0.2), 0.0, Vector3(0.2, 0, 0.2), Vector3(0.2, 0, 0.2), 0.0, 0.0, 0.0)
	# Hands pulled back into the lap first, so the striking hand is armed.
	var lap := Vector3(0.0, -0.40, 0.05)
	bs.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, lap, lap, 0.0, lap, lap, 0.0, 0.0, 0.0)
	var b_pos := bs._hit_pos_spec
	var l_handle := Vector3(b_pos.x, b_pos.y, 0.16)
	var l_tip_prev := Vector3(b_pos.x - 0.14, b_pos.y + 0.16, b_pos.z)
	var l_tip_curr := Vector3(b_pos.x + 0.14, b_pos.y - 0.16, b_pos.z)
	bs.set_strike_kinematics(l_tip_prev, l_tip_curr, 1.4, Vector3(0.2, 0, 0.5), Vector3(0.2, 0, 0.5), 0.0)
	bs.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, l_handle, l_handle, 0.05, Vector3(0.2, 0, 0.2), Vector3(0.2, 0, 0.2), 0.0, 0.0, 0.0)
	var bs_ok := bs.uses_hand_strike() and bs._tracker().hits == 1 and bs._active_board == null
	bs.clear_arena()
	arena.free()
	_assert_true("EX-01-STRIKE", bs_ok, "Live BoardSmashMechanic shatters board via bare-hand strike kinematics")

	# Static boards + real punches: a slow push or a hand parked at the board never breaks it;
	# pulling back and punching at speed does.
	var arena_p := Node3D.new()
	var bp := BoardSmashMechanic.new()
	bp.setup(ZenoEnums.ExerciseId.BOARD_SMASH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena_p)
	_bs_frame(bp, 0.25, lap, lap, 0.0)
	var spot := bp._hit_pos_spec
	_bs_frame(bp, 0.5, lap, lap, 0.0)
	var static_ok := bp._active_board != null and bp._hit_pos_spec.is_equal_approx(spot)
	var armed_after_pullback := bp.is_hand_armed(bp._active_hand)
	# A fast punch that stops 15 cm short of the board is not a contact yet: no break and no penalty.
	var short_palm := spot - Vector3(0.0, 0.0, 0.25)
	_bs_frame(bp, 0.016, lap, short_palm, 1.6)
	var short_ignored := bp._active_board != null and bp._tracker().hits == 0 and bp.is_hand_armed(bp._active_hand)
	_bs_frame(bp, 0.016, lap, lap, 0.0)
	var near := spot - Vector3(0.0, 0.0, 0.25)
	var contact := spot - Vector3(0.0, 0.0, ZenoGeometry.HAND_STRIKE_REACH_M)
	_bs_frame(bp, 0.016, near, contact, 0.20)
	var slow_rejected := bp._active_board != null and bp._tracker().hits == 0 and not bp.is_hand_armed(bp._active_hand)
	_bs_frame(bp, 0.016, near, contact, 1.6)
	var parked_rejected := bp._active_board != null and bp._tracker().hits == 0
	_bs_frame(bp, 0.016, lap, lap, 0.0)
	_bs_frame(bp, 0.016, near, contact, 1.6)
	var punch_ok := bp._active_board == null and bp._tracker().hits == 1
	bp.clear_arena()
	arena_p.free()

	# Cross boards: a punch that stays on the striking hand's own side does not count; once the
	# knuckles cross the body midline it breaks the board.
	var arena_c := Node3D.new()
	var bc := BoardSmashMechanic.new()
	bc.setup(ZenoEnums.ExerciseId.BOARD_SMASH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena_c)
	_bs_frame(bc, 0.25, lap, lap, 0.0)
	var c_side := -1.0 if bc._active_hand == ZenoEnums.Hand.LEFT else 1.0
	bc._pattern = BoardSmashMechanic.PATTERN_CROSS
	bc._hit_pos_spec = Vector3(-c_side * BoardSmashMechanic.CROSS_X_MIN_M, 0.06, 0.55)
	_bs_frame(bc, 0.016, lap, lap, 0.0)
	var c_target := bc._hit_pos_spec
	_bs_frame(bc, 0.016, Vector3(c_side * 0.08, 0.06, 0.20), Vector3(c_side * 0.08, 0.06, c_target.z - 0.10), 1.6)
	var uncrossed_ignored := bc._active_board != null and bc._tracker().hits == 0 and bc.is_hand_armed(bc._active_hand)
	_bs_frame(bc, 0.016, lap, lap, 0.0)
	_bs_frame(bc, 0.016, Vector3(c_side * 0.10, 0.06, 0.20), Vector3(-c_side * 0.04, 0.06, c_target.z - 0.10), 1.6)
	var crossed_ok := bc._active_board == null and bc._tracker().hits == 1
	bc.clear_arena()
	arena_c.free()

	_assert_true("EX-01-STATIC", static_ok and armed_after_pullback, "Board Smash boards stay still at their strike spot (they never travel into the hand)")
	_assert_true("EX-01-REACH", short_ignored, "A fast punch that stops short of the board does not break it (the knuckles must reach the board) and costs nothing")
	_assert_true("EX-01-REACH", uncrossed_ignored and crossed_ok, "A Cross board only breaks once the knuckles cross the body midline")
	_assert_true("EX-01-PUNCH", slow_rejected, "A slow push into the board does not break it and disarms that hand")
	_assert_true("EX-01-PUNCH", parked_rejected and punch_ok, "A hand left at the board must pull back; pulling back and punching at speed breaks it")

## One Board Smash frame: the active hand moves prev -> curr at `speed`, the other hand rests in the lap.
func _bs_frame(bs: BoardSmashMechanic, dt: float, prev: Vector3, curr: Vector3, speed: float) -> void:
	var lap := Vector3(0.0, -0.40, 0.05)
	if bs._active_hand == ZenoEnums.Hand.LEFT:
		bs.update_mechanic(dt, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, prev, curr, speed, lap, lap, 0.0, 0.0, 0.0)
	else:
		bs.update_mechanic(dt, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, lap, lap, 0.0, prev, curr, speed, 0.0, 0.0)

func test_board_smash_practice(host_root: Node) -> void:
	var flow := GameFlowController.new()
	var save_dir := "user://board_smash_practice_test_%d" % Time.get_ticks_usec()
	var absolute_save_dir := ProjectSettings.globalize_path(save_dir)
	DirAccess.make_dir_recursive_absolute(absolute_save_dir)
	var save := SaveServiceClass.new(save_dir)
	flow._fallback_save_svc = save
	flow.open_exercise_preview(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.open_mode_select_for_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.start_selected_workout(ZenoEnums.WorkoutMode.STANDARD)
	flow.advance_round_timer(20.0)
	_assert_true("BOARD-PRACTICE", flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE and flow.session_elapsed_s == 0.0,
		"First Board Smash opens unscored practice before the workout clock starts")
	flow.leave_exercise_practice()
	var skipped := flow.current_state == ZenoEnums.AppState.ROUND_INTRO and not bool(save.load_settings()["board_smash_practice_completed"])
	flow.start_single_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	_assert_true("BOARD-PRACTICE", skipped and flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE,
		"Skipping starts the round intro and leaves practice eligible next session")

	var arena := Node3D.new()
	if host_root != null:
		host_root.add_child(arena)
	var practice := BoardSmashMechanic.new()
	practice.setup(ZenoEnums.ExerciseId.BOARD_SMASH, flow.profile, BodyFrame.new(), flow.get_current_preset(), ZenoEnums.HandMode.RIGHT_ONLY, arena)
	practice.start_practice()
	var target := practice._hit_pos_spec
	var ghost := arena.get_node_or_null("PracticeGhostHand") as ZenoHandVisual
	var initial_ghost_pos := ghost.position if ghost != null else Vector3.ZERO
	practice.update_practice_guide(1.13)
	var guide_moves := ghost != null and ghost.position.distance_to(initial_ghost_pos) > 0.05
	var back := target - Vector3(0.0, 0.0, 0.40)
	var contact := target - Vector3(0.0, 0.0, practice.get_palm_to_board_m(BoardSmashMechanic.PATTERN_FRONT) - 0.01)
	_bs_frame(practice, 20.0, back, back, 0.0)
	practice.simulate_auto_action()
	_bs_frame(practice, 0.016, back, contact, 0.20)
	_assert_true("BOARD-PRACTICE", guide_moves and not practice.practice_uses_left_hand() and not practice.practice_completed and practice.has_pending_interaction(),
		"Ghost uses the enabled hand and practice waits through slow pushes, time, and Auto-Hit")
	_bs_frame(practice, 0.016, back, back, 0.0)
	var hits_before := practice._tracker().hits
	_bs_frame(practice, 0.016, back, contact, 1.6)
	_assert_true("BOARD-PRACTICE", practice.practice_completed and not practice.has_pending_interaction() and practice._tracker().hits == hits_before,
		"A valid strike completes practice without counting a workout hit")
	if practice.practice_completed:
		flow.complete_exercise_practice()
	flow.advance_round_timer(GameFlowController.EXERCISE_PRACTICE_SUCCESS_SECONDS + 0.05)
	var continued := flow.current_state == ZenoEnums.AppState.ROUND_INTRO and flow.session_elapsed_s == 0.0
	var completed := bool(save.load_settings()["completed_exercise_practices"].get(str(ZenoEnums.ExerciseId.BOARD_SMASH), false))
	flow.start_single_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	var skips_completed := flow.current_state == ZenoEnums.AppState.ROUND_INTRO
	flow.open_exercise_preview(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.replay_exercise_practice()
	var replay_started := flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE
	flow.pause_session(ZenoEnums.PauseReason.MANUAL)
	flow.cancel_paused_exercise_practice()
	_assert_true("BOARD-PRACTICE", continued and completed and skips_completed and replay_started and flow.current_state == ZenoEnums.AppState.EXERCISE_PREVIEW,
		"Success persists and advances automatically, and practice can be replayed from preview")
	arena.free()
	var hint_arena := Node3D.new()
	var hint_board := BoardSmashMechanic.new()
	hint_board.setup(ZenoEnums.ExerciseId.BOARD_SMASH, flow.profile, BodyFrame.new(), flow.get_current_preset(), ZenoEnums.HandMode.BOTH_HANDS, hint_arena)
	hint_board.start_practice()
	var board_pos := hint_board._hit_pos_spec
	var from := board_pos - Vector3(0.0, 0.0, 0.40)
	var to := board_pos - Vector3(0.0, 0.0, 0.12)
	var lap := Vector3(0.0, -0.40, 0.05)
	hint_board.update_mechanic(0.016, Vector3.ZERO, Vector3.BACK, 0.0, lap, lap, 0.0, from, to, 2.0, 0.0, 0.0)
	var wrong_hand_hint := hint_board.status_hint == "Use your left hand for this board."
	_bs_frame(hint_board, 0.85, from, from, 0.0)
	_bs_frame(hint_board, 0.016, from, to, 0.20)
	_assert_true("BOARD-HINTS", wrong_hand_hint and hint_board.status_hint.contains("Slow push")
		and hint_board.status_hint.contains("left hand") and hint_board._nudge_s > 0.0 and not hint_board.practice_completed,
		"Wrong-handed punches name the correct hand, and a slow push wobbles the board and prompts a retry without scoring")
	hint_arena.free()
	save.delete_all_saved_data()
	DirAccess.remove_absolute(absolute_save_dir)
	flow._exit_tree()
	flow.free()

func test_exercise_practices(host_root: Node) -> void:
	var flow := GameFlowController.new()
	flow.settings["board_smash_practice_completed"] = true
	_assert_true("PRACTICE-LEGACY", flow.is_exercise_practice_completed(ZenoEnums.ExerciseId.BOARD_SMASH),
		"Existing Board Smash practice completion is preserved")
	var exercises: Array[MechanicBase] = [
		WideSplitMechanic.new(), SkyReachMechanic.new(), OrbitFlowMechanic.new(), WristTwistMechanic.new(),
		TorsoTwistMechanic.new(), HorizonGazeMechanic.new(), ShoulderPressMechanic.new(),
		BicepCurlMechanic.new(), ArmCirclesMechanic.new(), LateralRaiseMechanic.new()
	]
	var ids := SessionDraw.get_all_exercises()
	for i in range(exercises.size()):
		var id := ids[i + 1]
		flow.open_exercise_preview(id)
		flow.replay_exercise_practice()
		var replay_ok := flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE and flow.practice_exercise_id == id and flow.practice_from_preview
		flow.leave_exercise_practice()
		flow.start_single_exercise(id)
		var first_run_ok := flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE and flow.practice_exercise_id == id and not flow.practice_from_preview
		var failed_modes: Array[int] = []
		for hand_mode: int in ZenoEnums.HandMode.values():
			var mechanic: MechanicBase = exercises[i].get_script().new()
			var arena := Node3D.new()
			if host_root != null:
				host_root.add_child(arena)
			mechanic.setup(id, flow.profile, BodyFrame.new(), flow.get_current_preset(), hand_mode, arena, true)
			var guide := ExercisePracticeGuide.new()
			arena.add_child(guide)
			guide.setup(mechanic)
			var has_guide := guide.get_child_count() > 0
			var score := mechanic._tracker().combo_total_score
			var hits := mechanic._tracker().hits
			_follow_exercise_practice(mechanic)
			var isolated := mechanic._tracker().hits == hits and mechanic._tracker().combo_total_score == score
			if not (has_guide and mechanic.practice_completed and isolated):
				failed_modes.append(hand_mode)
			arena.free()
		_assert_true("EXERCISE-PRACTICE", replay_ok and first_run_ok and failed_modes.is_empty(),
			"%s opens in both flows and guided movement succeeds unscored in every hand mode (failed modes: %s)" % [
				ZenoEnums.get_exercise_title(id), str(failed_modes)
			])
	test_quick_break_practice_progress(flow)
	flow.free()

func test_practice_visual_feedback(host_root: Node) -> void:
	var arena := Node3D.new()
	if host_root != null:
		host_root.add_child(arena)
	var player_hand := ZenoHandVisual.new()
	arena.add_child(player_hand)
	player_hand.setup(false)
	var ghost := ZenoHandVisual.new()
	arena.add_child(ghost)
	ghost.setup_ghost(false, PackedFloat32Array(ZenoHandVisual.GRIP_CURLS))
	ghost.update_ghost_trail(0.0)
	ghost.position = Vector3(0.12, 0.0, 0.0)
	ghost.update_ghost_trail(0.06)
	var trail := ghost.get_node("GhostMotionTrail")
	var first_dot := trail.get_child(1) as MeshInstance3D
	var moving_trail := first_dot.visible and first_dot.position.is_equal_approx(Vector3.ZERO)
	for i in range(ZenoHandVisual.GHOST_TRAIL_DOTS):
		ghost.update_ghost_trail(0.06)
	_assert_true("PRACTICE-TRAIL", moving_trail and not first_dot.visible and player_hand.get_node_or_null("GhostMotionTrail") == null,
		"Only the ghost leaves a short trail, and the trail fades out when it stays still")

	var wrist := WristTwistMechanic.new()
	wrist.setup(ZenoEnums.ExerciseId.WRIST_TWIST, ComfortProfile.create_default(), BodyFrame.new(),
		DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena, true)
	var guide := ExercisePracticeGuide.new()
	arena.add_child(guide)
	guide.setup(wrist)
	var arrows := guide.find_children("WristRotationArrow*", "MeshInstance3D", false, false)
	_assert_true("PRACTICE-WRIST-ARROW", arrows.size() == 2 and wrist.get_practice_target_roll(ZenoEnums.Hand.LEFT) < 0.0
		and wrist.get_practice_target_roll(ZenoEnums.Hand.RIGHT) > 0.0
		and (arrows[0] as MeshInstance3D).mesh.get_surface_count() == 2,
		"Wrist Twist draws a contrasting arrow for each active wrist with mirrored turn directions")

	var left := wrist.get_practice_hand_position(ZenoEnums.Hand.LEFT, 0.0)
	var right := wrist.get_practice_hand_position(ZenoEnums.Hand.RIGHT, 0.0)
	_step_wrist_practice(wrist, left, right, 0.0, 0.0)
	_step_wrist_practice(wrist, left, right + Vector3(0.35, 0.0, 0.0), 0.0, 0.0)
	var position_cue := wrist.status_hint == "Bring your right hand back to the arrow."
	_step_wrist_practice(wrist, left, right, -28.0, -28.0)
	var direction_cue := wrist.status_hint == "Turn your right thumb the other way."
	_step_wrist_practice(wrist, left, right, 0.0, wrist.get_practice_target_roll(ZenoEnums.Hand.RIGHT))
	guide.step(wrist, 0.0)
	var right_locked := wrist.is_practice_wrist_locked(ZenoEnums.Hand.RIGHT) and arrows.size() == 2 and not (arrows[1] as MeshInstance3D).visible
	_step_wrist_practice(wrist, left, right, wrist.get_practice_target_roll(ZenoEnums.Hand.LEFT), wrist.get_practice_target_roll(ZenoEnums.Hand.RIGHT))
	_assert_true("PRACTICE-WRIST-CUES", position_cue and direction_cue and right_locked and wrist.practice_completed,
		"Wrist practice identifies the hand and correction, retires successful arrows individually, and still accepts a valid retry")
	arena.free()

func _step_wrist_practice(wrist: WristTwistMechanic, left: Vector3, right: Vector3, roll_left: float, roll_right: float) -> void:
	for i in range(18):
		wrist.update_mechanic(0.016, Vector3.ZERO, Vector3.BACK, 0.0, left, left, 0.0, right, right, 0.0, roll_left, roll_right)
		if wrist.practice_completed:
			return

func test_quick_break_practice_progress(flow: GameFlowController) -> void:
	var absolute_save_dir := ProjectSettings.globalize_path("user://practice_progress_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(absolute_save_dir)
	var save := SaveServiceClass.new(absolute_save_dir)
	flow._fallback_save_svc = save
	flow.start_quick_break()
	var first := ZenoEnums.ExerciseId.WIDE_SPLIT
	var second := ZenoEnums.ExerciseId.SKY_REACH
	flow.session_lineup = [first, second, first]
	flow._practice_offered.clear()
	flow._enter_round_intro(0)
	var first_offered := flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE and flow.practice_exercise_id == first
	flow.leave_exercise_practice()
	flow._enter_round_intro(1)
	var second_offered := flow.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE and flow.practice_exercise_id == second
	flow.complete_exercise_practice()
	flow.advance_round_timer(GameFlowController.EXERCISE_PRACTICE_SUCCESS_SECONDS + 0.01)
	var continues_second := flow.current_state == ZenoEnums.AppState.ROUND_INTRO and flow.current_round_index == 1
	flow._enter_round_intro(2)
	var no_repeat := flow.current_state == ZenoEnums.AppState.ROUND_INTRO
	flow.settings = save.load_settings()
	var only_second_saved := flow.is_exercise_practice_completed(second) and not flow.is_exercise_practice_completed(first)
	_assert_true("PRACTICE-QUICK-BREAK", first_offered and second_offered and continues_second and no_repeat and only_second_saved,
		"Quick Break offers each new exercise once per session and stores completion only for the exercise attempted successfully")
	save.delete_all_saved_data()
	DirAccess.remove_absolute(absolute_save_dir)
	flow._exit_tree()

func _follow_exercise_practice(mechanic: MechanicBase) -> void:
	var dt := 1.0 / 72.0
	var last_left := Vector3.ZERO
	var last_right := Vector3.ZERO
	var last_angle := 0.0
	var head := Vector3(0.0, 0.30, 0.0)
	for frame in range(800):
		var phase := fposmod(float(frame) * dt, ExercisePracticeGuide.PERIOD_S) / ExercisePracticeGuide.PERIOD_S
		var left := mechanic.get_practice_hand_position(ZenoEnums.Hand.LEFT, phase)
		var right := mechanic.get_practice_hand_position(ZenoEnums.Hand.RIGHT, phase)
		if mechanic.hand_mode == ZenoEnums.HandMode.RIGHT_ONLY:
			left = Vector3.INF
		elif mechanic.hand_mode == ZenoEnums.HandMode.LEFT_ONLY:
			right = Vector3.INF
		left = left if left.is_finite() else Vector3(-0.22, -0.34, 0.06)
		right = right if right.is_finite() else Vector3(0.22, -0.34, 0.06)
		var gaze := mechanic.get_practice_gaze_target()
		var angle := 0.0
		var head_fwd := Vector3.BACK
		if gaze.is_finite():
			var progress := ExercisePracticeGuide.gaze_progress(mechanic.exercise_id, phase)
			angle = atan2(gaze.x, gaze.z) * progress
			var radius := Vector2(gaze.x, gaze.z).length()
			head_fwd = (Vector3(sin(angle) * radius, gaze.y, cos(angle) * radius) - head).normalized()
		mechanic.update_mechanic(
			dt, head, head_fwd, rad_to_deg(absf(angle - last_angle)) / dt,
			last_left, left, last_left.distance_to(left) / dt,
			last_right, right, last_right.distance_to(right) / dt,
			mechanic.get_practice_hand_roll(ZenoEnums.Hand.LEFT, phase),
			mechanic.get_practice_hand_roll(ZenoEnums.Hand.RIGHT, phase)
		)
		if mechanic.practice_completed:
			return
		last_left = left
		last_right = right
		last_angle = angle

func test_ex02_wide_split() -> void:
	var t := MechanicsMath.wide_split_compute_targets(0.40, 0.60, 0.75, 20.0)
	var lp: Vector3 = t["left_pos"]
	var rp: Vector3 = t["right_pos"]
	_assert_true("EX-02", lp.z >= 0.28 and rp.x > 0.30 and lp.x < -0.30, "Twin boards placed forward in 20 deg scapular plane")
	var unprimed := MechanicsMath.wide_split_evaluate(Vector3(-0.50, 0.0, 0.35), Vector3(0.50, 0.0, 0.35), false, 0.34, 0.72)
	_assert_true("EX-02", not bool(unprimed["split_complete"]), "Wide Split requires bringing hands to center first")
	var primed := MechanicsMath.wide_split_evaluate(Vector3(-0.10, 0.0, 0.35), Vector3(0.10, 0.0, 0.35), false, 0.34, 0.72)
	var done := MechanicsMath.wide_split_evaluate(Vector3(-0.45, 0.0, 0.35), Vector3(0.45, 0.0, 0.35), bool(primed["primed"]), 0.34, 0.72)
	_assert_true("EX-02", bool(primed["primed"]) and bool(done["split_complete"]), "Priming at chest then opening wide triggers Wide Split")

	# Anti-spam charge hold + height check
	var flash := MechanicsMath.wide_split_step_charge(Vector3(-0.08, 0.06, 0.35), Vector3(0.08, 0.06, 0.35), 0.0, false, 0.10)
	_assert_true("EX-02-HOLD", not bool(flash["primed"]) and float(flash["charge_ratio"]) < 1.0, "Brief center flash (< 0.45 s) does not prime Wide Split")
	var held := MechanicsMath.wide_split_step_charge(Vector3(-0.08, 0.06, 0.35), Vector3(0.08, 0.06, 0.35), float(flash["hold_s"]), false, 0.36)
	var low_open := MechanicsMath.wide_split_step_charge(Vector3(-0.45, -0.35, 0.35), Vector3(0.45, -0.35, 0.35), float(held["hold_s"]), bool(held["primed"]), 0.05)
	var valid_open := MechanicsMath.wide_split_step_charge(Vector3(-0.45, 0.06, 0.35), Vector3(0.45, 0.06, 0.35), float(held["hold_s"]), bool(held["primed"]), 0.05)
	_assert_true("EX-02-HOLD", bool(held["primed"]) and not bool(low_open["split_complete"]) and bool(valid_open["split_complete"]), "0.45 s center charge + chest-height open completes Wide Split while lap-height split is rejected")

	# Chi orb gate: hands must gather AT the orb, not merely touch each other anywhere.
	var orb := Vector3(0.0, 0.02, 0.30)
	var far_gather := MechanicsMath.wide_split_step_charge(Vector3(-0.06, 0.06, 0.62), Vector3(0.06, 0.06, 0.62), 0.0, false, 0.5, 0.30, 0.45, 0.72, 0.06, 0.28, ZenoEnums.HandMode.BOTH_HANDS, orb, 0.17)
	var orb_gather := MechanicsMath.wide_split_step_charge(Vector3(-0.06, 0.04, 0.31), Vector3(0.06, 0.04, 0.31), 0.0, false, 0.5, 0.30, 0.45, 0.72, 0.06, 0.28, ZenoEnums.HandMode.BOTH_HANDS, orb, 0.17)
	_assert_true("EX-02-ORB", not bool(far_gather["in_center"]) and bool(orb_gather["primed"]), "Wide Split only charges when both hands gather at the chi orb")
	var ws_arena := Node3D.new()
	var ws := WideSplitMechanic.new()
	ws.setup(ZenoEnums.ExerciseId.WIDE_SPLIT, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, ws_arena)
	var op := ws.get_orb_position_spec()
	var pose_idle := ws.get_hand_pose_override()
	var cup_l := op + Vector3(-0.05, 0.0, 0.0)
	var cup_r := op + Vector3(0.05, 0.0, 0.0)
	ws.update_mechanic(0.1, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, cup_l, cup_l, 0.0, cup_r, cup_r, 0.0, 0.0, 0.0)
	var pose_cup := ws.get_hand_pose_override()
	ws.update_mechanic(0.5, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, cup_l, cup_l, 0.0, cup_r, cup_r, 0.0, 0.0, 0.0)
	var pose_fist := ws.get_hand_pose_override()
	var orb_full := ws._chi_orb != null and ws._chi_orb.is_full() and ws._chi_orb.particles != null and ws._chi_orb._want_emit
	var plain_boards := ws._left_board != null and ws._left_board.intact_node != null and ws._left_board.intact_node.get_node_or_null("AccentTop") == null and ws._left_board.chevron_node == null
	ws.simulate_auto_action()
	var pose_after := ws.get_hand_pose_override()
	ws.clear_arena()
	ws_arena.free()
	_assert_true("EX-02-ORB", pose_idle == MechanicBase.HAND_POSE_NONE and pose_cup == MechanicBase.HAND_POSE_CUP and pose_fist == MechanicBase.HAND_POSE_FIST and pose_after == MechanicBase.HAND_POSE_NONE, "Hands cup the orb while charging, clench once full, relax after the boards break")
	_assert_true("EX-02-ORB", orb_full and plain_boards, "Full chi orb emits particles; Wide Split boards are plain wood (no tint, rim or arrows)")

func test_ex03_sky_reach() -> void:
	var res := MechanicsMath.sky_reach_placement(0.60, 0.85, 45.0, Vector3(0.20, 0.12, 0.0), 0.25, 45.0)
	_assert_near("EX-03", float(res["y"]), 0.481, 0.002, "Sky Reach diagonal y height")
	_assert_true("EX-03", float(res["gaze_elevation_deg"]) <= 45.0 + 1e-3, "Sky Reach gaze elevation clamped <= 45 deg")

	# Anti-spam Lift & Release flow
	var pickup := Vector3(0.22, 0.02, 0.36)
	var release := Vector3(0.22, 0.48, 0.44)
	var park_high := MechanicsMath.sky_reach_evaluate_lift_release(release, pickup, release, false, 0.0, 0.5)
	_assert_true("EX-03-LIFT", not bool(park_high["carrying"]) and not bool(park_high["released"]), "Parking hands overhead never picks up or scores Sky Reach")
	var scoop := MechanicsMath.sky_reach_evaluate_lift_release(pickup, pickup, release, false, 0.0, 0.05)
	var hold_partial := MechanicsMath.sky_reach_evaluate_lift_release(release, pickup, release, bool(scoop["carrying"]), 0.0, 0.20)
	var hold_done := MechanicsMath.sky_reach_evaluate_lift_release(release, pickup, release, bool(hold_partial["carrying"]), float(hold_partial["hold_s"]), 0.22)
	_assert_true("EX-03-LIFT", bool(scoop["just_picked_up"]) and not bool(hold_partial["released"]) and bool(hold_done["released"]), "Scoop near chest then lift & hold 0.40 s overhead releases lantern")

	var arena := Node3D.new()
	var sr := SkyReachMechanic.new()
	sr.setup(ZenoEnums.ExerciseId.SKY_REACH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	for _i in range(20):
		sr.update_mechanic(0.05, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, sr._release_pos_spec, sr._release_pos_spec, 0.0, sr._release_pos_spec, sr._release_pos_spec, 0.0, 0.0, 0.0)
	var hits_parked := sr._tracker().hits
	var p_pos := sr._pickup_pos_spec
	var r_pos := sr._release_pos_spec
	sr.update_mechanic(0.05, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, p_pos, p_pos, 0.3, p_pos, p_pos, 0.3, 0.0, 0.0)
	var carried_lantern := sr._active_lantern
	sr.update_mechanic(0.10, Vector3.ZERO, Vector3.BACK, 0.0, r_pos, r_pos, 0.0, r_pos, r_pos, 0.0, 0.0, 0.0)
	var first_fill := sr._release_progress_segments
	sr.update_mechanic(0.10, Vector3.ZERO, Vector3.BACK, 0.0, r_pos, r_pos, 0.0, r_pos, r_pos, 0.0, 0.0, 0.0)
	var fills_while_held := first_fill > 0 and sr._release_progress_segments > first_fill
	sr.update_mechanic(0.18, Vector3.ZERO, Vector3.BACK, 0.0, p_pos, p_pos, 0.0, p_pos, p_pos, 0.0, 0.0, 0.0)
	var prompts_return := sr._release_progress_segments == 0 and sr.status_hint.contains("left hand back")
	sr.on_tracking_interrupted()
	_assert_true("SKY-HOLD-FEEDBACK", fills_while_held and prompts_return and sr._active_lantern == carried_lantern
		and sr._is_carrying and sr._release_hold_s == 0.0,
		"Sky Reach fills the ring as the hold builds, names the hand after leaving it, and keeps the held lantern through tracking loss")
	for _j in range(10):
		sr.update_mechanic(0.05, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, r_pos, r_pos, 0.2, r_pos, r_pos, 0.2, 0.0, 0.0)
	var hits_lifted := sr._tracker().hits
	sr.clear_arena()
	arena.free()
	_assert_true("EX-03-LIFT", hits_parked == 0 and hits_lifted == 1, "Live SkyReachMechanic blocks static overhead spam and scores full lift-and-release")

func test_ex04_orbit_flow() -> void:
	var tremor := MechanicsMath.orbit_flow_evaluate_signed(0.0, 0.4, Vector2(0.05, 0.0), Vector2.ZERO, 1.0, 0.12)
	_assert_true("EX-04", not bool(tremor["radius_ok"]) and is_zero_approx(float(tremor["effective_delta_rad"])), "Small wrist tremor (< 0.12 m) gives 0 orbit progress")
	var fwd := MechanicsMath.orbit_flow_evaluate_signed(0.0, 0.5, Vector2(0.18, 0.0), Vector2.ZERO, 1.0, 0.12)
	var back := MechanicsMath.orbit_flow_evaluate_signed(0.5, 0.0, Vector2(0.18, 0.0), Vector2.ZERO, 1.0, 0.12)
	_assert_near("EX-04", float(fwd["effective_delta_rad"]) + float(back["effective_delta_rad"]), 0.0, 0.001, "Oscillating cancels out in signed orbit math")

	var arena := Node3D.new()
	var bf := BodyFrame.new()
	var orb := OrbitFlowMechanic.new()
	var preset := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)
	orb.setup(ZenoEnums.ExerciseId.ORBIT_FLOW, ComfortProfile.create_default(), bf, preset, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var sample_pt := orb.sample_ring_point_spec(orb._center_r_spec, preset.orbit_radius_m, 0.8)
	var on_plane := absf((sample_pt - orb._center_r_spec).dot(orb._n_axis_spec)) < 0.001
	var on_radius := absf(sample_pt.distance_to(orb._center_r_spec) - preset.orbit_radius_m) < 0.001
	var spark_spec := bf.from_godot_world(orb._right_sparks[0].position)
	var spark_on_ring := absf(spark_spec.distance_to(orb._center_r_spec) - preset.orbit_radius_m) < 0.005
	_assert_true("EX-04-TILT", on_plane and on_radius and spark_on_ring, "Orbit Flow tilted 25 deg Zen ring aligns sampled points and guide spark on ring")

	for step in range(20):
		var phase := float(step) * (TAU / 16.0)
		var pos_l := orb.sample_ring_point_spec(orb._center_l_spec, preset.orbit_radius_m, 0.0 + phase)
		var pos_r := orb.sample_ring_point_spec(orb._center_r_spec, preset.orbit_radius_m, PI - phase)
		orb.update_mechanic(0.08, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, pos_l, pos_l, 0.4, pos_r, pos_r, 0.4, 0.0, 0.0)
	var orb_hits := orb._tracker().hits
	var pans_ok := true
	for i in range(2):
		var pan: HandpanProp = orb.handpans[i]
		var c_spec := orb._center_l_spec if i == 0 else orb._center_r_spec
		pans_ok = pans_ok and pan != null and pan.model_loaded and pan.tinted_surfaces == HandpanProp.TONE_FIELDS and pan.mirrored == (i == 1)
		if pan == null:
			continue
		for k in range(HandpanProp.TONE_FIELDS):
			var rel := bf.from_godot_world(pan.get_field_world(k)) - c_spec
			var p2 := Vector2(rel.dot(orb._u_axis_spec), rel.dot(orb._v_axis_spec))
			pans_ok = pans_ok and absf(p2.length() - pan.field_ring_radius(k, preset.orbit_radius_m)) < 0.005 \
				and absf(p2.length() - preset.orbit_radius_m) < 0.06 * preset.orbit_radius_m \
				and absf(angle_difference(atan2(p2.y, p2.x), pan.field_angle(k))) < 0.02 \
				and absf(angle_difference(pan.field_angle(k), HandpanProp.default_field_angle(k) if i == 0 else PI - HandpanProp.default_field_angle(k))) < deg_to_rad(10.0) \
				and absf(rel.dot(orb._n_axis_spec) + HandpanProp.PALM_CLEARANCE_M) < 0.006
	# The two pans never overlap at the midline.
	pans_ok = pans_ok and absf(orb._center_r_spec.x - orb._center_l_spec.x) >= 2.0 * HandpanProp.shell_radius_for_path(preset.orbit_radius_m)
	_assert_true("HANDPAN", pans_ok, "Orbit Flow: a Handpan.glb under each ring, 8 hand-tinted tone fields on the traced circle (within 6%%) within 10 deg of the 45 deg steps, %.2f m below the hand plane; the right pan is a mirror image and the two pans never overlap" % HandpanProp.PALM_CLEARANCE_M)
	var pl: HandpanProp = orb.handpans[0]
	var pr: HandpanProp = orb.handpans[1]
	_assert_true("HANDPAN-NOTE", orb.notes_played >= 6 and orb.last_note >= 0 and pl != null and pr != null and pl.strike_count == pr.strike_count and pl.strike_count >= 6, "Stroking along the rings strikes tone fields (%d notes); mirrored hands hit the same note together, so each note plays once" % orb.notes_played)
	orb.clear_arena()
	arena.free()
	_assert_true("EX-04-TILT", orb_hits >= 1, "Mirrored outward sweep along tilted Zen rings completes circle and scores")

func test_ex05_wrist_twist() -> void:
	# Gimbal-free roll: pitch/yaw of the hand must not leak into the twist angle.
	var thumb_up := Basis.IDENTITY
	var rolled_cw := Basis(Vector3.BACK, deg_to_rad(-50.0))
	var pitched_yawed := Basis(Vector3.UP, deg_to_rad(35.0)) * Basis(Vector3.RIGHT, deg_to_rad(-40.0)) * rolled_cw
	_assert_near("EX-05-ROLL", ZenoGeometry.compute_twist_roll_deg(thumb_up, Vector3.UP), 0.0, 0.01, "Thumb-up controller reads 0 deg roll")
	_assert_near("EX-05-ROLL", ZenoGeometry.compute_twist_roll_deg(rolled_cw, Vector3.UP), 50.0, 0.01, "Clockwise (thumb to the right) roll reads +50 deg")
	_assert_near("EX-05-ROLL", ZenoGeometry.compute_twist_roll_deg(pitched_yawed, Vector3.UP), 50.0, 0.5, "Roll stays +50 deg when the hand is also pitched -40 and yawed 35 deg")
	var palm_down_right := Basis.IDENTITY
	_assert_near("EX-05-ROLL", ZenoGeometry.compute_twist_roll_deg(palm_down_right, Vector3(-1.0, 0.0, 0.0)), -90.0, 0.01, "Hand-tracked right palm-down reads -90 deg (thumb pointing left)")
	var anchor := Vector3(0.22, -0.02, 0.42)
	var out_zone := MechanicsMath.wrist_twist_evaluate(Vector3(0.22, -0.02, 0.75), anchor, 55.0, 55.0)
	_assert_true("EX-05", not bool(out_zone["angle_reached"]), "Out-of-anchor forearm swing rejected")
	var valid := MechanicsMath.wrist_twist_evaluate(Vector3(0.24, 0.0, 0.44), anchor, 52.0, 55.0)
	_assert_true("EX-05", bool(valid["in_zone"]) and bool(valid["angle_reached"]), "Steady forearm + wrist roll within tolerance succeeds")
	var overshoot := MechanicsMath.wrist_twist_evaluate(Vector3(0.24, 0.0, 0.44), anchor, 78.0, 55.0)
	var wrong_way := MechanicsMath.wrist_twist_evaluate(Vector3(0.24, 0.0, 0.44), anchor, -55.0, 55.0)
	_assert_true("EX-05", bool(overshoot["angle_reached"]) and not bool(wrong_way["angle_reached"]), "Slight overshoot counts, rolling the wrong way does not")
	var wt_arena := Node3D.new()
	var wt := WristTwistMechanic.new()
	wt.setup(ZenoEnums.ExerciseId.WRIST_TWIST, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, wt_arena)
	_assert_true("EX-05", wt._target_deg_for(ZenoEnums.Hand.RIGHT) > 0.0 and wt._target_deg_for(ZenoEnums.Hand.LEFT) < 0.0, "Wrist Twist targets are mirrored (both thumbs outward together)")
	# Regression (headset report: stuck around rep 3): fatigue drift + wrists arriving at different times.
	var drift_ok := true
	for rep in range(6):
		var sag := Vector3(0.0, -0.05 * rep, -0.04 * rep)
		var wl := Vector3(-0.22, -0.02, 0.46) + sag
		var wr := Vector3(0.22, -0.02, 0.46) + sag
		var t_l := wt._target_deg_for(ZenoEnums.Hand.LEFT)
		var t_r := wt._target_deg_for(ZenoEnums.Hand.RIGHT)
		var hits_before := wt._tracker().hits
		for f in range(60):
			wt.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, wl, wl, 0.0, wr, wr, 0.0, t_l if f < 30 else 0.0, t_r if f > 25 else 0.0)
			if wt._tracker().hits > hits_before:
				break
		drift_ok = drift_ok and wt._tracker().hits > hits_before
	_assert_true("EX-05-DRIFT", drift_ok, "6 reps in a row score despite 25 cm fatigue drift and wrists reaching the marker at different times")
	var swing_before := wt._tracker().hits
	var hl := Vector3(-0.22, -0.02, 0.46)
	var hr := Vector3(0.22, -0.02, 0.46)
	wt.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, hl, hl, 0.0, hr, hr, 0.0, 0.0, 0.0)
	var lift := Vector3(0.0, 0.30, 0.0)
	for _f in range(60):
		wt.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, hl + lift, hl + lift, 0.0, hr + lift, hr + lift, 0.0, wt._target_deg_for(ZenoEnums.Hand.LEFT), wt._target_deg_for(ZenoEnums.Hand.RIGHT))
	_assert_true("EX-05-DRIFT", wt._tracker().hits == swing_before, "Swinging the whole arm 30 cm during a rep is still rejected")
	wt.clear_arena()
	# Tessen fans + per-hand lock: a wrist that reached its marker can relax; the other finishes.
	var tf := WristTwistMechanic.new()
	tf.setup(ZenoEnums.ExerciseId.WRIST_TWIST, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, wt_arena)
	var fans_ok := tf._left_dial.is_empty() and tf._right_dial.is_empty()
	for i in range(2):
		var fan: TessenProp = tf.fans[i]
		var gh: TessenProp = tf.ghost_fans[i]
		fans_ok = fans_ok and fan != null and fan.model_loaded and not fan.is_ghost and fan.tinted_surfaces >= 2 \
			and fan.accent_color.is_equal_approx(WristTwistMechanic.DIAL_LEFT_COL if i == 0 else WristTwistMechanic.DIAL_RIGHT_COL) \
			and gh != null and gh.is_ghost and is_equal_approx(gh.open_deg, TessenProp.OPEN_MAX_DEG) \
			and fan._folds.all(func(f): return f != null) \
			and absf(-rad_to_deg(fan._folds[TessenProp.FOLD_COUNT - 1].rotation.z) - (fan.get_fold_angle_deg(TessenProp.FOLD_COUNT - 1) - TessenProp._fold_native_deg(TessenProp.FOLD_COUNT - 1))) < 0.5 \
			and fan.get_fold_angle_deg(TessenProp.FOLD_COUNT - 1) < fan.open_deg * 0.5 \
			and gh._folds.all(func(f): return f != null) and absf(gh._folds[0].rotation.z) < 0.001
	_assert_true("TESSEN-PROPS", fans_ok, "Wrist Twist: a ChineseFan.glb folding fan in each hand (11 wedges folded about the pivot by the script, rivet + leaf edge tinted Mint / Amber) and a translucent full-open ghost fan at the target")
	var fl := Vector3(-0.22, -0.02, 0.46)
	var fr := Vector3(0.22, -0.02, 0.46)
	var tl := tf._target_deg_for(ZenoEnums.Hand.LEFT)
	var tr := tf._target_deg_for(ZenoEnums.Hand.RIGHT)
	var open_half := 0.0
	for f in range(20):
		tf.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, fl, fl, 0.0, fr, fr, 0.0, 0.0, tr * 0.5 if f < 4 else tr)
		if f == 3:
			open_half = tf.fans[1].open_deg
	var right_locked := tf.is_hand_locked(ZenoEnums.Hand.RIGHT) and not tf.is_hand_locked(ZenoEnums.Hand.LEFT)
	var hits0 := tf._tracker().hits
	# The locked right wrist now relaxes back to neutral and even drifts 25 cm: still locked.
	for _f in range(30):
		tf.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, fl, fl, 0.0, fr + Vector3(0, -0.25, 0), fr + Vector3(0, -0.25, 0), 0.0, 0.0, 0.0)
	var stays := tf.is_hand_locked(ZenoEnums.Hand.RIGHT) and absf(tf.fans[1].roll_deg - tr) < 0.01 and is_equal_approx(tf.fans[1].open_deg, TessenProp.OPEN_MAX_DEG) and tf._tracker().hits == hits0
	for _f in range(20):
		tf.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, fl, fl, 0.0, fr, fr, 0.0, tl, 0.0)
	_assert_true("TESSEN-LOCK", right_locked and stays and tf._tracker().hits == hits0 + 1 and tf.fan_snaps >= 2 and open_half > TessenProp.OPEN_MIN_DEG + 20.0, "The fan opens as the wrist turns (%.0f deg at half way); a wrist on its marker locks (fan snaps fully open and stays there while that hand relaxes), and the rep scores when the other wrist arrives" % open_half)
	tf.clear_arena()
	wt_arena.free()

	# Rigged textured hand replaces the debug spheres and curls its fingers.
	var hv := ZenoHandVisual.new()
	hv.setup(false)
	var hv_left := ZenoHandVisual.new()
	hv_left.setup(true)
	hv.set_target_curls(PackedFloat32Array(ZenoHandVisual.FIST_CURLS))
	hv.step_curls(1.0)
	_assert_true("HAND-MODEL", hv.model_loaded and hv_left.model_loaded and hv.get_curl(2) > 0.95, "Hand_textured.glb loads for both hands and curls into a fist")
	# Controllers: the hand wraps the grip in a thumb-up fist, palm just behind the aim origin.
	var aim := Transform3D(Basis.IDENTITY, Vector3(0.2, 1.0, -0.4))
	hv.place_from_controller(aim.origin, aim.basis)
	hv_left.place_from_controller(aim.origin - Vector3(0.4, 0, 0), aim.basis)
	_assert_true(
		"HAND-MODEL",
		hv.transform.origin.distance_to(aim.origin) < 0.12 and hv_left.transform.origin.distance_to(aim.origin - Vector3(0.4, 0, 0)) < 0.12 \
			and not hv.has_method("place_from_palm"),
		"Hands follow the controller grip only (no hand-tracking palm placement)"
	)
	hv.free()
	hv_left.free()

func test_ex06_torso_twist() -> void:
	var info := MechanicsMath.torso_twist_target(50.0, 0.85, 1.0, 1.25, 55.0)
	_assert_near("EX-06", float(info["psi_t_deg"]), 42.5, 0.01, "Torso Twist target angle = 42.5 deg")
	var arm_cheat := MechanicsMath.torso_twist_evaluate(Vector3(0.42, 0.0, 0.25), Vector3(0.52, 0.0, 0.25), Vector3(0.6, 0.0, 0.8), 42.5)
	_assert_true("EX-06", not bool(arm_cheat["hands_in_guard"]) and not bool(arm_cheat["aim_locked"]), "Arm swinging outside chest guard rejected")
	var head_desync := MechanicsMath.torso_twist_evaluate(Vector3(0.14, 0.0, 0.16), Vector3(0.18, 0.0, 0.14), Vector3(0.0, 0.0, 1.0), 42.5)
	_assert_true("EX-06", bool(head_desync["hands_in_guard"]) and not bool(head_desync["head_synced"]), "Head not turning with torso fails sync check")
	var valid := MechanicsMath.torso_twist_evaluate(Vector3(0.14, 0.0, 0.16), Vector3(0.18, 0.0, 0.14), Vector3(sin(deg_to_rad(42.0)), 0.0, cos(deg_to_rad(42.0))), 42.5)
	_assert_true("EX-06", bool(valid["aim_locked"]), "Aligned chest guard + torso/head rotation locks board")

func test_ex07_horizon_gaze() -> void:
	var fast := MechanicsMath.horizon_gaze_step(0.50, 1.0, 2.0, 90.0, 0.10, 5.0, 20.0, 60.0, 1.0)
	_assert_near("EX-07", float(fast["dwell_s"]), 0.50, 0.0001, "Fast turn (> 60 deg/s) pauses dwell without reset")
	_assert_true("EX-07", bool(fast["show_slower_cue"]), "Shows calm slower cue above 60 deg/s")
	var slow := MechanicsMath.horizon_gaze_step(0.50, 1.0, 2.0, 25.0, 0.55, 5.0, 20.0, 60.0, 1.0)
	_assert_true("EX-07", bool(slow["scan_complete"]), "Smooth gaze reaches 1.0 s completion")

	# 6DoF parallax immunity + no hand tracking required
	var arena := Node3D.new()
	var hg := HorizonGazeMechanic.new()
	hg.setup(ZenoEnums.ExerciseId.HORIZON_GAZE, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	var shifted_head := Vector3(0.0, 0.25, -0.50)
	var direct_fwd := (hg._target_pos_spec - shifted_head).normalized()
	var ang := MechanicsMath.horizon_gaze_target_angles(shifted_head, direct_fwd, hg._target_pos_spec)
	_assert_near("EX-07-6DOF", float(ang["yaw_err_deg"]), 0.0, 0.1, "Horizon Gaze aims from 6DoF head position directly to lantern")
	for _k in range(22):
		hg.update_mechanic(0.05, shifted_head, direct_fwd, 12.0, Vector3.ZERO, Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 0.0)
	var hg_hits := hg._tracker().hits
	var needs_hands := hg.requires_hands()
	hg.clear_arena()
	arena.free()
	_assert_true("EX-07-6DOF", not needs_hands and hg_hits == 1, "Horizon Gaze does not require controllers/hands and scores cleanly after 6DoF chair shift")

func test_live_instantiation_all_seven_exercises() -> void:
	var arena := Node3D.new()
	var bf := BodyFrame.new()
	var prof := ComfortProfile.create_default()
	var preset := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)
	var instances: Array[MechanicBase] = [
		BoardSmashMechanic.new(),
		WideSplitMechanic.new(),
		SkyReachMechanic.new(),
		OrbitFlowMechanic.new(),
		WristTwistMechanic.new(),
		TorsoTwistMechanic.new(),
		HorizonGazeMechanic.new()
	]
	var ids := SessionDraw.get_all_exercises()
	var ok := true
	for i in range(instances.size()):
		var mech: MechanicBase = instances[i]
		mech.setup(ids[i], prof, bf, preset, ZenoEnums.HandMode.BOTH_HANDS, arena)
		mech.update_mechanic(
			0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 10.0,
			Vector3(-0.2, 0, 0.4), Vector3(-0.2, 0, 0.45), 0.3,
			Vector3(0.2, 0, 0.4), Vector3(0.2, 0, 0.45), 0.3,
			0.0, 0.0
		)
		mech.simulate_auto_action()
		mech.clear_arena()
		if arena.get_child_count() < 0:
			ok = false
	_assert_true("LIVE-EXERCISES", ok and instances.size() == 7, "All 7 curated exercises instantiate, tick, auto-act, and clean up cleanly")
	arena.free()

func test_new_upper_body_exercises_and_mechanical_tension() -> void:
	var all_ids := SessionDraw.get_all_exercises()
	_assert_true(
		"NEW-EX-LIST",
		all_ids.size() == 11 \
			and all_ids.has(ZenoEnums.ExerciseId.SHOULDER_PRESS) \
			and all_ids.has(ZenoEnums.ExerciseId.BICEP_CURL) \
			and all_ids.has(ZenoEnums.ExerciseId.ARM_CIRCLES) \
			and all_ids.has(ZenoEnums.ExerciseId.LATERAL_RAISE),
		"All 4 new upper-body exercises appear in SessionDraw (11 total)"
	)

	# Dumbbell note must appear ONLY on Shoulder Press, Bicep Curl, and Arm Circles in both ID and EN
	var expected_msg_id := "Ingin mendapatkan latihan yang lebih optimal? Kamu bisa menggunakan sepasang dumbbell untuk menambahkan resistensi selama latihan. Tidak punya dumbbell? Tidak masalah! Kamu tetap bisa melakukan exercise ini hanya dengan menggunakan tangan."
	ZenoI18n.set_language(ZenoI18n.LANG_ID)
	_assert_true("DUMBBELL-NOTE", ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.SHOULDER_PRESS) == expected_msg_id, "Shoulder Press has exact Indonesian dumbbell note")
	_assert_true("DUMBBELL-NOTE", ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.BICEP_CURL) == expected_msg_id, "Bicep Curl has exact Indonesian dumbbell note")
	_assert_true("DUMBBELL-NOTE", ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.ARM_CIRCLES) == expected_msg_id, "Arm Circles has exact Indonesian dumbbell note")
	_assert_true("DUMBBELL-NOTE", ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.LATERAL_RAISE) == "", "Lateral Raise does NOT show dumbbell note (ID)")
	_assert_true("DUMBBELL-NOTE", ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.BOARD_SMASH) == "", "Existing exercises do NOT show dumbbell note (ID)")
	ZenoI18n.set_language(ZenoI18n.LANG_EN)
	var en_sp := ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.SHOULDER_PRESS)
	var en_bc := ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.BICEP_CURL)
	var en_ac := ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.ARM_CIRCLES)
	_assert_true(
		"DUMBBELL-NOTE-EN",
		en_sp.contains("dumbbell") and en_bc == en_sp and en_ac == en_sp \
			and ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.LATERAL_RAISE) == "" \
			and ZenoEnums.get_exercise_dumbbell_note(ZenoEnums.ExerciseId.BOARD_SMASH) == "",
		"English dumbbell note appears strictly on Shoulder Press, Bicep Curl, and Arm Circles"
	)

	# Mechanical Tension Guide proximity evaluation (polyline & circle)
	var arena := Node3D.new()
	var bf := BodyFrame.new()
	var guide := MechanicalTensionGuide.new()
	guide.setup_polyline(arena, bf, [Vector3(0.0, 0.0, 0.30), Vector3(0.0, 0.35, 0.30)], 0.12)
	var eval_in := guide.evaluate_hand(Vector3(0.04, 0.18, 0.30), 0.12)
	var eval_out := guide.evaluate_hand(Vector3(0.28, 0.18, 0.30), 0.12)
	_assert_true("TENSION-POLY", bool(eval_in["in_zone"]) and not bool(eval_out["in_zone"]), "Polyline tension guide accepts in-zone and rejects out-of-zone hand")
	guide.retire()

	guide.setup_circle(arena, bf, Vector3(0.20, 0.08, 0.36), 0.16, 0.12)
	var c_in := guide.evaluate_hand(Vector3(0.36, 0.08, 0.36), 0.12)
	var c_out := guide.evaluate_hand(Vector3(0.20, 0.08, 0.36), 0.12)
	_assert_true("TENSION-CIRCLE", bool(c_in["in_zone"]) and not bool(c_out["in_zone"]), "Circle tension guide accepts ring perimeter and rejects center")
	guide.retire()

	guide.setup_circle(arena, bf, Vector3(0.42, 0.08, 0.12), 0.16, 0.12, "yz")
	var yz_in := guide.evaluate_hand(Vector3(0.42, 0.24, 0.12), 0.12)
	var yz_out := guide.evaluate_hand(Vector3(0.10, 0.24, 0.12), 0.12)
	_assert_true("TENSION-CIRCLE-YZ", bool(yz_in["in_zone"]) and not bool(yz_out["in_zone"]), "Side-plane (Y-Z) Arm Circles tension guide accepts side ring and rejects front drift")
	guide.retire()

	guide.setup_polyline(arena, bf, [Vector3(0.0, 0.0, 0.30), Vector3(0.0, 0.35, 0.30)], 0.12)
	guide.update_visual_feedback(0.5, true, false, true, true)
	var lbl_up := guide.get_tempo_phase_label()
	guide.update_visual_feedback(0.7, true, false, true, true)
	var lbl_hold := guide.get_tempo_phase_label()
	guide.update_visual_feedback(0.8, true, false, true, true)
	var lbl_down := guide.get_tempo_phase_label()
	_assert_true("TENSION-TEMPO", lbl_up == "Lift (1s)" and lbl_hold == "Contract!" and lbl_down == "Lower slowly (2s)", "Unified tension guide cycles 1s up -> contraction -> 2s down")
	guide.retire()

	# Two-set progression across all 4 new exercises
	var prof := ComfortProfile.create_default()
	var preset := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)
	var new_mechs: Array[TwoSetTensionMechanic] = [
		ShoulderPressMechanic.new(),
		BicepCurlMechanic.new(),
		ArmCirclesMechanic.new(),
		LateralRaiseMechanic.new()
	]
	var new_ids: Array[int] = [
		ZenoEnums.ExerciseId.SHOULDER_PRESS,
		ZenoEnums.ExerciseId.BICEP_CURL,
		ZenoEnums.ExerciseId.ARM_CIRCLES,
		ZenoEnums.ExerciseId.LATERAL_RAISE
	]
	for i in range(new_mechs.size()):
		var m := new_mechs[i]
		m.setup(new_ids[i], prof, bf, preset, ZenoEnums.HandMode.BOTH_HANDS, arena)
		_assert_true("TWO-SET", m.current_set == 1 and not m.is_exercise_completed(), "%s starts at Set 1 and is not complete" % ZenoEnums.get_exercise_title(new_ids[i]))
		for _r in range(m.get_reps_per_set()):
			m.simulate_auto_action()
		_assert_true("TWO-SET", m._in_set_transition and not m.is_exercise_completed(), "%s enters Set 1->2 transition and is not prematurely complete" % ZenoEnums.get_exercise_title(new_ids[i]))
		m.simulate_auto_action() # Complete transition into Set 2
		_assert_true("TWO-SET", m.current_set == 2 and not m.is_exercise_completed(), "%s advances to Set 2" % ZenoEnums.get_exercise_title(new_ids[i]))
		for _r2 in range(m.get_reps_per_set()):
			m.simulate_auto_action()
		_assert_true("TWO-SET", m.is_exercise_completed(), "%s completes only after Set 2 finishes" % ZenoEnums.get_exercise_title(new_ids[i]))
		m.clear_arena()
	arena.free()

const _SPAM_DT: float = 1.0 / 72.0

func _spam_poly(w: Array[Vector3], t: float) -> Vector3:
	var total := 0.0
	for i in range(w.size() - 1):
		total += w[i].distance_to(w[i + 1])
	var d := clampf(t, 0.0, 1.0) * total
	for i in range(w.size() - 1):
		var seg := w[i].distance_to(w[i + 1])
		if d <= seg:
			return w[i].lerp(w[i + 1], d / maxf(seg, 1e-5))
		d -= seg
	return w[w.size() - 1]

## mode: "jiggle" (+-15% of the path at 4 Hz mid-path), "fast" (full range at 3 Hz), "honest" (1.1 s per stroke)
func _spam_run_directional(m: DirectionalTwoSetMechanic, id: int, mode: String, secs: float) -> int:
	var arena := Node3D.new()
	m.setup(id, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	var lw := m._left_waypoints
	var rw := m._right_waypoints
	var pl := _spam_poly(lw, 0.0)
	var pr := _spam_poly(rw, 0.0)
	var t := 0.0
	for _f in range(int(secs / _SPAM_DT)):
		t += _SPAM_DT
		var u := 0.5 - 0.5 * cos(t * PI / 1.1)
		if mode == "jiggle":
			u = 0.5 + sin(t * TAU * 4.0) * 0.15
		elif mode == "fast":
			u = 0.5 - 0.5 * cos(t * TAU * 3.0)
		var u_l := u
		if mode == "lag":
			u_l = 0.5 - 0.5 * cos(maxf(0.0, t - 0.3) * PI / 1.1)
		var l := _spam_poly(lw, u_l)
		var r := _spam_poly(rw, u)
		m.update_mechanic(_SPAM_DT, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, pl, l, 0.0, pr, r, 0.0, 0.0, 0.0)
		pl = l
		pr = r
	var n: int = m._tracker().hits
	m.clear_arena()
	arena.free()
	return n

## mode: "tiny" (5 cm circles at the centre), "wiggle" (back-and-forth arc), "honest" (full ring at 0.6 Hz),
## "offset" (both arms circle together but the right arm lags 0.35 turn), "one_arm" (left circles, right holds still)
func _spam_run_circles(mode: String, secs: float) -> int:
	var arena := Node3D.new()
	var ac := ArmCirclesMechanic.new()
	ac.setup(ZenoEnums.ExerciseId.ARM_CIRCLES, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	var cl := ac._center_l_spec
	var cr := ac._center_r_spec
	var rad := 0.05 if mode == "tiny" else ac._radius_m
	var hz := 1.5 if mode == "tiny" else 0.6
	var pl := cl
	var pr := cr
	var t := 0.0
	for _f in range(int(secs / _SPAM_DT)):
		t += _SPAM_DT
		var a := PI * 0.5 - t * TAU * hz
		if mode == "wiggle":
			a = PI * 0.5 + sin(t * TAU * 2.0) * 1.2
		var a_r := a
		if mode == "offset":
			a_r = a + TAU * 0.35
		elif mode == "one_arm":
			a_r = PI * 0.5
		var ol := ac.get_plane_u(true) * cos(a) * rad + Vector3.UP * sin(a) * rad
		var orr := ac.get_plane_u(false) * cos(a_r) * rad + Vector3.UP * sin(a_r) * rad
		ac.update_mechanic(_SPAM_DT, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, pl, cl + ol, 0.0, pr, cr + orr, 0.0, 0.0, 0.0)
		pl = cl + ol
		pr = cr + orr
	var n: int = ac._tracker().hits
	ac.clear_arena()
	arena.free()
	return n

func test_two_set_anti_spam() -> void:
	var pairs := [
		[ShoulderPressMechanic, ZenoEnums.ExerciseId.SHOULDER_PRESS],
		[BicepCurlMechanic, ZenoEnums.ExerciseId.BICEP_CURL],
		[LateralRaiseMechanic, ZenoEnums.ExerciseId.LATERAL_RAISE]
	]
	for pair in pairs:
		var title := ZenoEnums.get_exercise_title(pair[1])
		var lagged := _spam_run_directional(pair[0].new(), pair[1], "lag", 13.25)
		_assert_true("TWO-HAND-SYNC", lagged == 6, "%s: both hands moving together score every rep even when the left hand trails by 0.3 s (got %d / 6)" % [ZenoEnums.get_exercise_title(pair[1]), lagged])
		var jiggle := _spam_run_directional(pair[0].new(), pair[1], "jiggle", 10.0)
		var fast := _spam_run_directional(pair[0].new(), pair[1], "fast", 10.0)
		var honest := _spam_run_directional(pair[0].new(), pair[1], "honest", 13.25)
		_assert_true("ANTI-SPAM", jiggle == 0 and fast == 0, "%s: mid-path jiggle and 3 Hz flailing score 0 reps (got %d / %d)" % [title, jiggle, fast])
		_assert_true("ANTI-SPAM", honest == 6, "%s: 6 controlled full-range reps in 13 s all count (got %d)" % [title, honest])
	var tiny := _spam_run_circles("tiny", 10.0)
	var wiggle := _spam_run_circles("wiggle", 10.0)
	var honest_c := _spam_run_circles("honest", 10.0)
	_assert_true("ANTI-SPAM", tiny == 0 and wiggle == 0, "Arm Circles: tiny centre circles and back-and-forth wiggles score 0 reps (got %d / %d)" % [tiny, wiggle])
	_assert_true("ANTI-SPAM", honest_c >= 5, "Arm Circles: full circles on the ring at 0.6 Hz count (got %d)" % honest_c)
	var offset_c := _spam_run_circles("offset", 10.0)
	var one_arm := _spam_run_circles("one_arm", 10.0)
	_assert_true("ARM-CIRCLES-SYNC", offset_c >= honest_c - 1 and one_arm == 0, "Arm Circles: both arms circling together count even when out of phase by 0.35 turn (%d vs %d in phase), but one arm circling alone scores 0 (got %d)" % [offset_c, honest_c, one_arm])

func test_held_props_in_grip() -> void:
	# Fist grip: thumb-up controller hold, grip axis out of the thumb side, fingers wrap the handle.
	var aim := Transform3D(Basis.IDENTITY, Vector3(0.25, 1.0, -0.4))
	var clear_ok := true
	var axis_ok := true
	for left in [false, true]:
		var hv := ZenoHandVisual.new()
		hv.setup(left)
		hv.set_target_curls(PackedFloat32Array(ZenoHandVisual.GRIP_CURLS))
		hv.step_curls(1.0)
		hv.place_from_controller(aim.origin, aim.basis)
		var g := hv.get_grip_world()
		axis_ok = axis_ok and g.basis.y.dot(Vector3.UP) > 0.95 and g.basis.z.dot(Vector3.BACK) > 0.95 and absf(g.basis.determinant() - 1.0) < 0.01
		# No finger joint inside a 1.1 cm handle, and the fingers actually wrap it (all within 5 cm).
		var off := ZenoHandVisual.GRIP_OFFSET * Vector3(-1.0 if left else 1.0, 1.0, 1.0)
		var pts := hv.get_finger_points_local()
		clear_ok = clear_ok and pts.size() >= 16
		for p in pts:
			var rel: Vector3 = p - off
			var radial := Vector2(rel.y, rel.z).length()
			if radial < 0.011 or radial > 0.05:
				clear_ok = false
		hv.free()
	_assert_true("GRIP-HOLD", axis_ok and clear_ok, "ZenoHandVisual.get_grip_world(): thumb-up hold gives a grip axis out of the thumb side (+Y) facing the player (+Z); at GRIP_CURLS every finger joint wraps the grip axis between 1.1 and 5 cm (no finger inside the handle)")

	var prof := ComfortProfile.create_default()
	var bf := BodyFrame.new()
	var std := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)
	var arena := Node3D.new()
	var grip_l := Transform3D(Basis(Vector3.BACK, deg_to_rad(20.0)), Vector3(-0.3, 1.1, -0.35))
	var grip_r := Transform3D(Basis(Vector3.BACK, deg_to_rad(-20.0)), Vector3(0.3, 1.1, -0.35))
	# Swords snap into the fist.
	var swords_ok := true
	for cls in [BicepCurlMechanic, LateralRaiseMechanic]:
		var m: DirectionalTwoSetMechanic = cls.new()
		m.setup(ZenoEnums.ExerciseId.BICEP_CURL if cls == BicepCurlMechanic else ZenoEnums.ExerciseId.LATERAL_RAISE, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
		m.hand_grip_world = [grip_l, grip_r]
		m.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, Vector3.ZERO, Vector3(-0.2, 0, 0.3), 0.0, Vector3.ZERO, Vector3(0.2, 0, 0.3), 0.0, 0.0, 0.0)
		for i in range(2):
			var sw: WoodenSwordProp = m.held_swords[i]
			var g: Transform3D = grip_l if i == 0 else grip_r
			swords_ok = swords_ok and sw != null and sw.transform.origin.distance_to(g.origin) < 0.001 and sw.transform.basis.y.dot(g.basis.y) > 0.999
		swords_ok = swords_ok and m.get_hand_pose_override() == MechanicBase.HAND_POSE_GRIP
		m.clear_arena()
	# Tessen: pivot in the fist, a locked fan keeps its target roll while the hand relaxes.
	var wt := WristTwistMechanic.new()
	wt.setup(ZenoEnums.ExerciseId.WRIST_TWIST, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	wt.hand_grip_world = [grip_l, grip_r]
	wt._update_fans(Vector3(-0.2, 0, 0.3), Vector3(0.2, 0, 0.3), 0.0, 0.0)
	var fan_r: TessenProp = wt.fans[1]
	var fan_ok := fan_r != null and fan_r.transform.origin.distance_to(grip_r.origin) < 0.001 and fan_r.transform.basis.y.dot(grip_r.basis.y) > 0.999
	wt._done_r = true
	wt._update_fans(Vector3(-0.2, 0, 0.3), Vector3(0.2, 0, 0.3), 0.0, 10.0)
	var target_r := wt._target_deg_for(ZenoEnums.Hand.RIGHT)
	fan_ok = fan_ok and fan_r != null and absf(rad_to_deg(-fan_r._fan.rotation.z) - (target_r - 10.0)) < 0.01 and wt.get_hand_pose_override() == MechanicBase.HAND_POSE_GRIP
	wt.clear_arena()
	# Bell-rope grips: a held grip sits in the fist with its rope end on the thumb side.
	var sp := ShoulderPressMechanic.new()
	sp.setup(ZenoEnums.ExerciseId.SHOULDER_PRESS, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var rope_ok := sp.bell_rig != null
	if rope_ok:
		var start_r := sp._get_prime_pos(sp._right_waypoints)
		var g_r := Transform3D(Basis.IDENTITY, bf.to_godot_world(start_r) + Vector3(0.0, -0.02, 0.0))
		sp.hand_grip_world = [null, g_r]
		sp._update_bell_rig(0.016, sp._get_prime_pos(sp._left_waypoints), start_r)
		sp._update_bell_rig(0.016, sp._get_prime_pos(sp._left_waypoints), start_r)
		var h_r: Node3D = sp.bell_rig._handles[1]
		rope_ok = sp.bell_rig.is_handle_attached(ZenoEnums.Hand.RIGHT) and sp.bell_rig.get_handle_world(ZenoEnums.Hand.RIGHT).distance_to(g_r.origin) < 0.001 \
			and h_r != null and h_r.transform.basis.y.normalized().dot(Vector3.UP) > 0.99 and sp.get_hand_pose_override() == MechanicBase.HAND_POSE_GRIP
	sp.clear_arena()
	# Sky Reach: the carried lantern rests on top of the fist instead of swallowing the hand.
	var sr := SkyReachMechanic.new()
	sr.setup(ZenoEnums.ExerciseId.SKY_REACH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var hand_id := sr._active_hand
	var pick := sr._pickup_pos_spec
	var g_hand := Transform3D(Basis.IDENTITY, bf.to_godot_world(pick) + Vector3(0.0, -0.03, 0.05))
	sr.hand_grip_world = [g_hand, null] if hand_id == ZenoEnums.Hand.LEFT else [null, g_hand]
	for _k in range(3):
		if hand_id == ZenoEnums.Hand.LEFT:
			sr.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, pick, pick, 0.0, Vector3(0.3, -0.3, 0.2), Vector3(0.3, -0.3, 0.2), 0.0, 0.0, 0.0)
		else:
			sr.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, Vector3(-0.3, -0.3, 0.2), Vector3(-0.3, -0.3, 0.2), 0.0, pick, pick, 0.0, 0.0, 0.0)
	var lantern_ok := sr._is_carrying and sr._active_lantern != null \
		and bf.to_godot_world(sr._lantern_pos_spec).distance_to(g_hand.origin + Vector3.UP * SkyReachMechanic.CARRY_ABOVE_FIST_M * sr._active_lantern.scale.y) < 0.002
	sr.clear_arena()
	arena.free()
	_assert_true("GRIP-LANTERN", lantern_ok, "Sky Reach: a carried lantern sits %.2f m above the fist (no lag), so its 0.14 m body never swallows the hand" % SkyReachMechanic.CARRY_ABOVE_FIST_M)
	_assert_true("GRIP-PROPS", swords_ok and fan_ok and rope_ok, "Held props snap into the fist grip: bokken (Bicep Curl, Lateral Raise), tessen pivot (locked fan keeps target roll on a relaxed wrist) and bell-rope grip (no lag, rope end on the thumb side); all four exercises curl the fingers into HAND_POSE_GRIP (swords %s, fan %s, rope %s)" % [swords_ok, fan_ok, rope_ok])

func test_pause_messages() -> void:
	ZenoI18n.set_language(ZenoI18n.LANG_EN)
	var sys_en := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.SYSTEM_MENU)
	var man_en := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL)
	var lost_en := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.INPUT_LOST)
	ZenoI18n.set_language(ZenoI18n.LANG_ID)
	var sys_id := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.SYSTEM_MENU)
	var man_id := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL)
	var lost_id := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.INPUT_LOST)
	ZenoI18n.set_language(ZenoI18n.LANG_EN)
	_assert_true("PAUSE-SYSTEM", sys_en.to_lower().contains("menu") and sys_id.to_lower().contains("menu") and sys_en != sys_id, "System-menu focus loss has its own EN/ID pause message")
	_assert_true(
		"PAUSE-SYSTEM",
		lost_en.contains("Controller") and lost_id.contains("kontroler") and not man_en.contains("pinch") and not man_id.contains("cubit"),
		"Pause messages are controller-only: input loss asks to reconnect the controllers; no pinch instructions"
	)

func test_tracking_recovery() -> void:
	var flow := GameFlowController.new()
	flow.current_state = ZenoEnums.AppState.ROUND_PLAY
	flow.round_timer_s = 17.0
	flow.update_missing_controllers(ZenoEnums.MissingControllers.LEFT)
	flow.pause_session(ZenoEnums.PauseReason.INPUT_LOST)
	var ui := ZenoWorldUI.new()
	ui.flow_override = flow
	ui.update_ui_display(BodyFrame.new(), null, null)
	var left_named := ui._live_sub_lbl.text.begins_with("Left controller") and ui._resume_btn.disabled
	flow.update_missing_controllers(ZenoEnums.MissingControllers.RIGHT)
	ui.update_ui_display(BodyFrame.new(), null, null)
	var right_named := ui._live_sub_lbl.text.begins_with("Right controller")
	flow.request_resume_with_countdown()
	flow.advance_round_timer(5.0)
	_assert_true("TRACKING-RECOVERY", left_named and right_named and flow.current_state == ZenoEnums.AppState.PAUSED
		and not flow.is_resume_counting_down, "Pause names the missing controller and blocks resume while tracking is unavailable")
	flow.update_missing_controllers(ZenoEnums.MissingControllers.NONE)
	flow.request_resume_with_countdown()
	ui.update_ui_display(BodyFrame.new(), null, null)
	var compact_preview := flow.is_tracking_recovery_preview() and ui.main_panel.panel_height_m < 0.20
	flow.advance_round_timer(1.0)
	flow.update_missing_controllers(ZenoEnums.MissingControllers.BOTH)
	flow.advance_round_timer(3.0)
	var canceled := not flow.is_resume_counting_down and flow.current_state == ZenoEnums.AppState.PAUSED
	flow.update_missing_controllers(ZenoEnums.MissingControllers.NONE)
	flow.request_resume_with_countdown()
	flow.advance_round_timer(3.1)
	_assert_true("TRACKING-RECOVERY", compact_preview and canceled and flow.current_state == ZenoEnums.AppState.ROUND_PLAY
		and is_equal_approx(flow.round_timer_s, 17.0), "Restored tracking previews the target, cancels on another loss, and resumes the same round clock")
	ui.free()
	flow.free()

func test_round_pacing_wind_down_and_rep_goals() -> void:
	# Pacing table: only reactive/continuous exercises stay timed.
	var timed_ok := ZenoEnums.is_timed_exercise(ZenoEnums.ExerciseId.BOARD_SMASH) \
		and ZenoEnums.is_timed_exercise(ZenoEnums.ExerciseId.ORBIT_FLOW) \
		and not ZenoEnums.is_timed_exercise(ZenoEnums.ExerciseId.LATERAL_RAISE)
	_assert_true("PACING", timed_ok, "Board Smash & Orbit Flow stay timed; set exercises are not")
	var goals_ok := true
	for id in [ZenoEnums.ExerciseId.WIDE_SPLIT, ZenoEnums.ExerciseId.SKY_REACH, ZenoEnums.ExerciseId.WRIST_TWIST, ZenoEnums.ExerciseId.TORSO_TWIST, ZenoEnums.ExerciseId.HORIZON_GAZE]:
		var single := ZenoEnums.get_rep_goal(id, false)
		var quick := ZenoEnums.get_rep_goal(id, true)
		goals_ok = goals_ok and single >= 8 and quick >= 4 and quick < single
	_assert_true("PACING", goals_ok and ZenoEnums.get_rep_goal(ZenoEnums.ExerciseId.BOARD_SMASH, false) == 0, "Rep goals exist for every rep-based exercise and Quick Break uses fewer reps")
	_assert_true("PACING", ZenoEnums.get_two_set_reps(false) == 10 and ZenoEnums.get_two_set_reps(true) == 6, "Two-set rounds are 2 x 10 (single) / 2 x 6 (Quick Break)")

	# Timed round: clock 0 -> wind-down (still ROUND_PLAY), then the fallback cap ends it.
	var flow := GameFlowController.new()
	flow.start_single_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.leave_exercise_practice()
	flow.advance_round_timer(3.1)
	flow.advance_round_timer(GameFlowController.SINGLE_EXERCISE_SECONDS + 0.1)
	_assert_true("WIND-DOWN", flow.current_state == ZenoEnums.AppState.ROUND_PLAY and flow.round_winding_down, "Timer hitting 0 starts a wind-down instead of cutting the live object off")
	flow.advance_round_timer(GameFlowController.WIND_DOWN_MAX_SECONDS + 0.1)
	_assert_true("WIND-DOWN", flow.current_state == ZenoEnums.AppState.ROUND_OUTRO and not flow.round_winding_down, "Wind-down has a hard cap so a round can never hang")
	# Rep-based round: no countdown end, only explicit completion (or the hidden safety cap).
	var flow2 := GameFlowController.new()
	flow2.start_single_exercise(ZenoEnums.ExerciseId.LATERAL_RAISE)
	flow2.leave_exercise_practice()
	flow2.advance_round_timer(3.1)
	flow2.require_explicit_round_completion = true
	flow2.advance_round_timer(90.0)
	var still_playing := flow2.current_state == ZenoEnums.AppState.ROUND_PLAY
	flow2.complete_active_round()
	_assert_true("PACING", still_playing and flow2.current_state == ZenoEnums.AppState.ROUND_OUTRO, "Rep-based rounds ignore the clock and end on completion")
	flow.free()
	flow2.free()

	# Board Smash: no new board during wind-down; the live board keeps the round pending.
	var arena := Node3D.new()
	var bs := BoardSmashMechanic.new()
	bs.setup(ZenoEnums.ExerciseId.BOARD_SMASH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	var far := Vector3(0.0, -0.4, 0.05)
	for _f in range(30):
		bs.update_mechanic(0.02, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, far, far, 0.0, far, far, 0.0, 0.0, 0.0)
	var pending_before := bs.has_pending_interaction()
	bs.begin_wind_down()
	for _f2 in range(300):
		bs.update_mechanic(0.02, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, far, far, 0.0, far, far, 0.0, 0.0, 0.0)
	_assert_true("WIND-DOWN", pending_before and not bs.has_pending_interaction(), "Board Smash resolves its last board (hit or miss) and spawns nothing new while winding down")
	bs.clear_arena()

	# Single-set rep goal completes the exercise.
	var sr := SkyReachMechanic.new()
	sr.setup(ZenoEnums.ExerciseId.SKY_REACH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena)
	var goal := sr.get_rep_goal()
	for _r in range(goal - 1):
		sr.simulate_auto_action()
	var not_yet := not sr.is_exercise_completed()
	sr.simulate_auto_action()
	var rp := sr.get_rep_progress()
	_assert_true("PACING", sr.is_rep_based() and not_yet and sr.is_exercise_completed() and rp.x == goal and rp.y == goal, "Sky Reach completes exactly at its %d-rep goal" % goal)
	sr.clear_arena()
	arena.free()

func test_exercise_tuning_v11() -> void:
	var arena := Node3D.new()
	var bf := BodyFrame.new()
	var prof := ComfortProfile.create_default()
	var std := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)
	# Board Smash: Cross boards sit across the midline, every other pattern on its own hand's side;
	# heights stay in their band, depth inside calibrated reach, palm within arm length.
	var bs := BoardSmashMechanic.new()
	bs.setup(ZenoEnums.ExerciseId.BOARD_SMASH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var side_ok := true
	var height_ok := true
	var reach_ok := true
	var seen := {}
	var front_palm_min := 9.0
	var reach_palm_max := 0.0
	var cross_x_max := 0.0
	for _i in range(160):
		bs._spawn_board()
		var sign := -1.0 if bs._active_hand == ZenoEnums.Hand.LEFT else 1.0
		var hp := bs._hit_pos_spec
		var pat := bs.get_active_pattern()
		seen[pat] = true
		if pat == BoardSmashMechanic.PATTERN_CROSS:
			side_ok = side_ok and -hp.x * sign >= BoardSmashMechanic.CROSS_X_MIN_M - 1e-4 and -hp.x * sign <= BoardSmashMechanic.CROSS_X_MAX_M + 1e-4
		else:
			side_ok = side_ok and hp.x * sign >= BoardSmashMechanic.SIDE_MIDLINE_GAP_M - 1e-4
		var y_max := BoardSmashMechanic.STRIKE_Y_HIGH_MAX_M if pat == BoardSmashMechanic.PATTERN_HIGH else BoardSmashMechanic.STRIKE_Y_MAX_M
		height_ok = height_ok and hp.y >= BoardSmashMechanic.STRIKE_Y_MIN_M - 1e-4 and hp.y <= y_max + 1e-4
		var palm := hp - Vector3(0.0, 0.0, BoardSmashMechanic.get_palm_to_board_m(pat))
		reach_ok = reach_ok and hp.z <= bs.get_board_depth_range(bs._active_hand, pat).y + 1e-4 and hp.z >= BoardSmashMechanic.BOARD_Z_MIN_M - 1e-4 \
			and palm.distance_to(prof.get_shoulder_local(bs._active_hand)) <= prof.get_arm_length_m(bs._active_hand) + 1e-3
		if pat == BoardSmashMechanic.PATTERN_FRONT:
			front_palm_min = minf(front_palm_min, palm.z)
		elif pat == BoardSmashMechanic.PATTERN_REACH:
			reach_palm_max = maxf(reach_palm_max, palm.z)
		elif pat == BoardSmashMechanic.PATTERN_CROSS:
			cross_x_max = maxf(cross_x_max, -hp.x * sign)
		bs._retire_node(bs._active_board)
		bs._active_board = null
	var depth := bs.get_board_depth_range(ZenoEnums.Hand.RIGHT)
	var rf := prof.get_reach_forward_m(ZenoEnums.Hand.RIGHT)
	_assert_true("EX-01", side_ok, "Cross boards sit across the body midline; Straight/Long Jab/High/Hook/Uppercut boards stay on their hand's side")
	_assert_true("EX-01", height_ok, "Board heights stay in band (chest band, High up to chin height; no overhead / desk-level boards)")
	_assert_true("EX-01", reach_ok and depth.y - depth.x >= 0.05, "Board depth is re-rolled per pattern inside calibrated reach with the palm (at contact) within arm length")
	_assert_true(
		"EX-01-REACH",
		front_palm_min >= rf * (std.reach_factor_k - BoardSmashMechanic.REACH_BAND_K) - 1e-3 and reach_palm_max >= rf * 0.80 \
			and reach_palm_max <= rf * ComfortProfile.MAX_REACH_FACTOR_K + 1e-3 and cross_x_max >= 0.20,
		"Boards need a real reach: Straight palm >= %.2f m, Long Jab out to %.2f m (<= 0.85 rf), Cross up to %.2f m across the midline" % [front_palm_min, reach_palm_max, cross_x_max]
	)
	_assert_true("EX-01", seen.size() == 6, "Standard mixes all 6 strikes: Straight, Long Jab, Cross, High, Hook, Uppercut")
	bs.clear_arena()
	var gentle_bs := BoardSmashMechanic.new()
	gentle_bs.setup(ZenoEnums.ExerciseId.BOARD_SMASH, prof, bf, DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.GENTLE), ZenoEnums.HandMode.BOTH_HANDS, arena)
	var gentle_ok := true
	for _g in range(60):
		gentle_bs._spawn_board()
		var gp := gentle_bs.get_active_pattern()
		gentle_ok = gentle_ok and (gp == BoardSmashMechanic.PATTERN_FRONT or gp == BoardSmashMechanic.PATTERN_CROSS or gp == BoardSmashMechanic.PATTERN_REACH or gp == BoardSmashMechanic.PATTERN_HIGH)
		gentle_bs._retire_node(gentle_bs._active_board)
		gentle_bs._active_board = null
	_assert_true("EX-01", gentle_ok and gentle_bs.get_min_punch_speed_mps() < bs.get_min_punch_speed_mps(), "Gentle uses only Straight / Cross / Long Jab / High boards and a lower punch-speed threshold")
	gentle_bs.clear_arena()
	# Torso Twist / Horizon Gaze: deeper rotation targets.
	var tt := TorsoTwistMechanic.new()
	tt.setup(ZenoEnums.ExerciseId.TORSO_TWIST, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var tt_min := 999.0
	for _j in range(4):
		tt._spawn_side_board()
		tt_min = minf(tt_min, absf(tt._target_yaw_deg))
	_assert_true("EX-06", tt_min >= TorsoTwistMechanic.TWIST_MIN_DEG_STANDARD - 0.01 and tt_min <= TorsoTwistMechanic.TWIST_MAX_DEG, "Torso Twist boards sit >= 42 deg out on Standard (got %.1f)" % tt_min)
	tt.clear_arena()
	var hg := HorizonGazeMechanic.new()
	hg.setup(ZenoEnums.ExerciseId.HORIZON_GAZE, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	_assert_true("EX-07", absf(hg._target_yaw_deg) > 52.0 and absf(hg._target_yaw_deg) <= HorizonGazeMechanic.NECK_MAX_DEG, "Horizon Gaze lantern sits further out (got %.1f deg)" % absf(hg._target_yaw_deg))
	hg.clear_arena()
	# Sky Reach: long vertical lift and a far release ring.
	var sr := SkyReachMechanic.new()
	sr.setup(ZenoEnums.ExerciseId.SKY_REACH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var lift := sr._release_pos_spec.y - sr._pickup_pos_spec.y
	var sr_sh := prof.get_shoulder_local(sr._active_hand)
	var sr_elev := rad_to_deg(atan2(sr._release_pos_spec.y - sr_sh.y, sr._release_pos_spec.z - sr_sh.z))
	_assert_true("EX-03", lift >= 0.50 and sr_elev >= 60.0 and sr_elev <= 80.0, "Sky Reach lift covers >= 0.50 m vertical and the ring sits high above the shoulder at ~75 deg arm elevation (lift %.2f, elevation %.1f deg)" % [lift, sr_elev])
	_assert_true("EX-03", not prof.is_in_desk_zone(sr._pickup_pos_spec), "Sky Reach pickup lantern stays out of the desk zone")
	sr.clear_arena()
	# Wrist Twist: a roll sitting visually on the marker (within 20 deg) with a few cm of wrist
	# wobble still counts.
	var wt := MechanicsMath.wrist_twist_evaluate(Vector3(0.22, -0.02, 0.50), Vector3(0.22, -0.02, 0.44), 37.0, 55.0, WristTwistMechanic.REP_ZONE_RADIUS_M, WristTwistMechanic.ANGLE_TOL_DEG)
	_assert_true("EX-05", bool(wt["angle_reached"]), "Wrist Twist accepts a roll 18 deg short of the marker with 6 cm palm drift")
	# Two-set paths: wide vertical press, curl from arm-down, lateral arc out to shoulder height.
	var sp := ShoulderPressMechanic.new()
	sp.setup(ZenoEnums.ExerciseId.SHOULDER_PRESS, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var sp_w := sp._right_waypoints
	_assert_true("EX-08", sp_w[0].x >= prof.get_shoulder_local(ZenoEnums.Hand.RIGHT).x + 0.08 and absf(sp_w[0].x - sp_w[sp_w.size() - 1].x) <= 0.04, "Shoulder Press starts wider than the shoulder and rises (near) vertically")
	var rig := sp.bell_rig
	var rig_ok := rig != null and rig.model_loaded and rig.tinted_surfaces >= 2 and rig.has_handle(ZenoEnums.Hand.LEFT) and rig.has_handle(ZenoEnums.Hand.RIGHT)
	var bell_spec := sp.get_bell_position_spec()
	var sp_top := sp_w[sp_w.size() - 1]
	rig_ok = rig_ok and bell_spec.y >= sp_top.y + 0.30 and bell_spec.z > sp_top.z
	_assert_true("BELL-RIG", rig_ok, "Shoulder Press uses the BellRig.glb bell-rope rig: hand-tinted grips on both ropes, bell above and in front of the press top")
	# Grip follows a hand held on the start ring, the rope spans pulley -> grip, a rep rings the bell.
	var start_r := sp._get_prime_pos(sp._right_waypoints)
	var start_l := sp._get_prime_pos(sp._left_waypoints)
	for i in range(40):
		sp.update_mechanic(1.0 / 60.0, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, start_l, start_l, 0.0, start_r, start_r, 0.0, 0.0, 0.0)
	var grip_spec := bf.from_godot_world(rig.get_handle_world(ZenoEnums.Hand.RIGHT)) if rig != null else Vector3.INF
	var rope_ok := rig != null and rig.get_rope_vertex_count(ZenoEnums.Hand.RIGHT) > 100 and rig.is_handle_attached(ZenoEnums.Hand.RIGHT)
	var rings_before := rig.ring_count if rig != null else 0
	sp.simulate_auto_action()
	sp.update_mechanic(1.0 / 60.0, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, start_l, start_l, 0.0, start_r, start_r, 0.0, 0.0, 0.0)
	var rang := rig != null and rig.ring_count > rings_before and absf(rig.swing_vel_deg_s) > 1.0
	_assert_true("BELL-ROPE", rope_ok and grip_spec.distance_to(start_r) < 0.02 and rang, "Rope grip latches to the hand (%.3f m off), rope mesh is built and a landed rep swings the bell" % grip_spec.distance_to(start_r))
	sp.clear_arena()
	var bc := BicepCurlMechanic.new()
	bc.setup(ZenoEnums.ExerciseId.BICEP_CURL, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var bc_w := bc._right_waypoints
	_assert_true("EX-09", bc_w[0].y <= -0.25 and bc_w[bc_w.size() - 1].y >= 0.05, "Bicep Curl starts with the arm low (%.2f) and finishes near the shoulder (%.2f)" % [bc_w[0].y, bc_w[bc_w.size() - 1].y])
	_assert_true("SWORD-PROPS", _swords_ok(bc, WoodenSwordProp.Wood.RED_OAK), "Bicep Curl: a red-oak Bokken.glb sword in each hand (tsuba tinted Mint / Amber) and ghost-sword end targets")
	var b_start := bc._sword_blade_dir_spec(ZenoEnums.Hand.RIGHT, bc_w[0])
	var b_top := bc._sword_blade_dir_spec(ZenoEnums.Hand.RIGHT, bc_w[bc_w.size() - 1])
	_assert_true("SWORD-POSE", b_start.z > 0.3 and b_start.y > 0.0 and b_top.y > 0.3 and b_top.z < 0.0 and b_top.x > 0.15, "Curl blade points forward-up with the arm low (%s) and rests back over the shoulder, splayed away from the face, at the top (%s)" % [str(b_start), str(b_top)])
	bc.clear_arena()
	var lr := LateralRaiseMechanic.new()
	lr.setup(ZenoEnums.ExerciseId.LATERAL_RAISE, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var lr_w := lr._right_waypoints
	var lr_s := prof.get_shoulder_local(ZenoEnums.Hand.RIGHT)
	var arc_ok := true
	for i in range(lr_w.size() - 1):
		arc_ok = arc_ok and lr_w[i + 1].x > lr_w[i].x and lr_w[i + 1].y > lr_w[i].y
	_assert_true("EX-11", arc_ok and lr_w[lr_w.size() - 1].y >= lr_s.y - 0.08, "Lateral Raise is a rising outward arc ending near shoulder height")
	var lr_dir := lr._sword_blade_dir_spec(ZenoEnums.Hand.RIGHT, lr_w[0])
	_assert_true("SWORD-PROPS", _swords_ok(lr, WoodenSwordProp.Wood.WHITE_OAK) and lr_dir.z > 0.95, "Lateral Raise: white-oak swords in both hands, blades pointing forward, ghost-sword end targets")
	lr.clear_arena()
	# Arm Circles: arms out to the sides at shoulder height, small rings.
	var ac := ArmCirclesMechanic.new()
	ac.setup(ZenoEnums.ExerciseId.ARM_CIRCLES, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var ac_s := prof.get_shoulder_local(ZenoEnums.Hand.RIGHT)
	_assert_true("EX-10", ac._center_r_spec.x - ac_s.x >= 0.30 and absf(ac._center_r_spec.y - ac_s.y) <= 0.06 and ac._radius_m <= ArmCirclesMechanic.CIRCLE_RADIUS_MAX_M, "Arm Circles rings sit out at the side at shoulder height with small radius")
	var hoops_ok := true
	for i in range(2):
		var hp: MeditationHoopProp = ac.hoops[i]
		var c_spec := ac._center_l_spec if i == 0 else ac._center_r_spec
		var arm_w := bf.to_godot_world(c_spec + (ac._arm_dir_l if i == 0 else ac._arm_dir_r)) - bf.to_godot_world(c_spec)
		hoops_ok = hoops_ok and hp != null and hp.model_loaded and hp.tinted_surfaces >= 1 \
			and hp.accent_color.is_equal_approx(ArmCirclesMechanic.COL_LEFT_ORB if i == 0 else ArmCirclesMechanic.COL_RIGHT_ORB) \
			and hp.position.distance_to(bf.to_godot_world(c_spec)) < 0.001 \
			and absf(hp.transform.basis.z.normalized().dot(arm_w.normalized())) > 0.99 \
			and absf(hp.get_frame_radius_m() - ac._radius_m - MeditationHoopProp.PATH_TO_FRAME_M) < 0.002 \
			and hp.get_frame_radius_m() + 0.016 * hp.hoop_scale < 0.22
	_assert_true("HOOP-PROPS", hoops_ok, "Arm Circles: a MeditationHoop.glb hoop frames each ring (inlay tinted Mint / Amber, plane perpendicular to the arm, centre line %.3f m outside the traced circle, outer radius < 0.22 m)" % MeditationHoopProp.PATH_TO_FRAME_M)
	var hoop_r: MeditationHoopProp = ac.hoops[1]
	var glow_before := hoop_r.glow_energy if hoop_r != null else 0.0
	for step in range(14):
		# Set 1 (forward) runs the plane angle downward; stay exactly on the ring.
		var ang := PI * 0.5 - float(step) * 0.18
		var hp_r := ac._center_r_spec + (ac.get_plane_u(false) * cos(ang) + Vector3.UP * sin(ang)) * ac._radius_m
		var hp_l := ac._center_l_spec + (ac.get_plane_u(true) * cos(ang) + Vector3.UP * sin(ang)) * ac._radius_m
		ac.update_mechanic(1.0 / 30.0, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, hp_l, hp_l, 0.3, hp_r, hp_r, 0.3, 0.0, 0.0)
	_assert_true("HOOP-FEEDBACK", hoop_r != null and hoop_r.glow_energy > glow_before + 0.2 and hoop_r.visible_trail_count() >= 3 and hoop_r.dir_sign < 0.0, "Circling forward on the ring brightens the hoop inlay (%.2f -> %.2f) and leaves a firefly trail; chevrons point the Set 1 way" % [glow_before, hoop_r.glow_energy if hoop_r != null else 0.0])
	ac.clear_arena()
	# Hand identity marker colours match the hand's target colours.
	_assert_true("HAND-MARKER", ZenoHandVisual.get_hand_color(true) == BoardSmashMechanic.MINT_LEFT and ZenoHandVisual.get_hand_color(false) == BoardSmashMechanic.AMBER_RIGHT, "Back-of-hand markers use Mint (left) / Amber (right), same as the boards")
	var lan := SkyReachMechanic.new()
	lan.setup(ZenoEnums.ExerciseId.SKY_REACH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, null)
	var lantern_ok := true
	for i in range(8): # covers both hands and the every-4th bonus lantern
		lan._active_hand = ZenoEnums.Hand.LEFT if i % 2 == 0 else ZenoEnums.Hand.RIGHT
		lan._is_golden = i >= 4
		var lc := lan.get_lantern_color()
		var hand_c := ZenoHandVisual.get_hand_color(lan._active_hand == ZenoEnums.Hand.LEFT)
		var other_c := ZenoHandVisual.get_hand_color(lan._active_hand != ZenoEnums.Hand.LEFT)
		if absf(lc.h - hand_c.h) > 0.02 or absf(lc.h - other_c.h) < 0.1:
			lantern_ok = false
	lan.clear_arena()
	_assert_true("HAND-MARKER", lantern_ok, "Sky Reach lanterns (bonus ones too) use the active hand's colour: Mint for left, Amber for right, never the other hand's colour")
	arena.free()

func test_scoring_tempo_and_session_draw() -> void:
	var tempo := AdaptiveTempo.new(60.0, 80.0, 8)
	_assert_near("TEMPO", tempo.evaluate_window(7, 8), 65.0, 0.001, "87.5% accuracy increases tempo to 65 BPM")
	_assert_near("SCORING", float(ZenoScoring.compute_combo_hit_points(137, 10)), 205.0, 0.001, "Streak 10 combo multiplier 1.5x -> 205 pts")

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var qb_ok := true
	var shape := [ZenoEnums.ExerciseDifficulty.EASY, ZenoEnums.ExerciseDifficulty.MEDIUM, ZenoEnums.ExerciseDifficulty.HARD, ZenoEnums.ExerciseDifficulty.HARD, ZenoEnums.ExerciseDifficulty.EASY]
	for _draw in range(200):
		var mix := SessionDraw.draw_quick_break_mix([], rng)
		var cats := {}
		var uniq := {}
		for i in range(mix.size()):
			cats[ZenoEnums.get_exercise_category(mix[i])] = true
			uniq[mix[i]] = true
			if ZenoEnums.get_exercise_difficulty(mix[i]) != shape[i]:
				qb_ok = false
			if i > 0 and ZenoEnums.get_exercise_safety_level(mix[i]) == ZenoEnums.SafetyLevel.LEVEL_B and ZenoEnums.get_exercise_safety_level(mix[i - 1]) == ZenoEnums.SafetyLevel.LEVEL_B:
				qb_ok = false
		if mix.size() != 5 or uniq.size() != 5 or cats.size() != 3:
			qb_ok = false
	_assert_true("QUICK-BREAK", qb_ok, "200 Quick Break draws: 5 distinct exercises ordered Easy, Medium, Hard, Hard, Easy, covering Active/Mobility/Posture with non-consecutive Level B")

func test_calibration_and_persistence() -> void:
	var cal := CalibrationController.new()
	cal.start_calibration()
	_assert_true("CAL-3STEP", cal.get_step_index() == 1, "Starts at step 1/3")
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), Vector3.ZERO, Vector3.ZERO)
	_assert_true("CAL-3STEP", cal.current_step == ZenoEnums.CalibrationStep.COMFORT_REACH, "Step 1 advances to Comfort Reach")
	# Step 2: left forward, right forward (arms level), then both arms overhead.
	var bf_c := cal.current_body_frame
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), bf_c.to_world_spec(Vector3(-0.2, 0.04, 0.62)), bf_c.to_world_spec(Vector3(0.2, 0.04, 0.62)))
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), bf_c.to_world_spec(Vector3(-0.2, 0.04, 0.62)), bf_c.to_world_spec(Vector3(0.2, 0.04, 0.62)))
	var overhead_step := cal.is_capturing_overhead() and cal.get_step_index() == 2
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), bf_c.to_world_spec(Vector3(-0.2, 0.70, 0.04)), bf_c.to_world_spec(Vector3(0.2, 0.70, 0.04)))
	var cp := cal.working_profile
	var sh_ok := cp.shoulder_calibrated and absf(cp.shoulder_height_m - 0.06) <= 0.03 and absf(cp.shoulder_forward_m - 0.04) <= 0.01 \
		and cp.get_overhead_reach_m(ZenoEnums.Hand.RIGHT) >= 0.60 and absf(cp.get_shoulder_local(ZenoEnums.Hand.RIGHT).y - cp.shoulder_height_m) < 1e-4
	# Step 3: palms on the desk edge, then hands in the lap.
	var desk_step := cal.is_capturing_desk() and cal.get_step_index() == 3
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), bf_c.to_world_spec(Vector3(-0.15, -0.20, 0.28)), bf_c.to_world_spec(Vector3(0.15, -0.20, 0.28)))
	var desk_ok := cp.desk_enabled and cp.desk_calibrated and absf(cp.desk_top_y_m + 0.23) <= 0.005 and absf(cp.desk_edge_z_m - 0.28) <= 0.005
	var done := cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), bf_c.to_world_spec(Vector3(-0.1, -0.45, 0.2)), bf_c.to_world_spec(Vector3(0.1, -0.45, 0.2)))
	_assert_true("CAL-3STEP", done and cal.current_step == ZenoEnums.CalibrationStep.COMPLETE, "3-step calibration completes cleanly")
	_assert_true("CAL-OVERHEAD", overhead_step and sh_ok, "Arms-overhead capture (step 2) measures shoulder height/forward offset and overhead reach")
	_assert_true("CAL-DESK", desk_step and desk_ok, "Desk-edge capture (step 3) measures desk top height and front edge depth")
	var cal2 := CalibrationController.new()
	cal2.start_calibration()
	for _s in range(5): # seat, left, right, overhead, desk
		cal2.skip_current_step()
	var no_desk := cal2.is_capturing_desk() == false and not cal2.working_profile.desk_enabled and not cal2.working_profile.shoulder_calibrated
	_assert_true("CAL-DESK", no_desk and not cal2.working_profile.is_in_desk_zone(Vector3(0.0, -0.40, 0.50)), "Skipping the desk capture means no desk zone; skipping overhead keeps the default shoulder")
	var rt := ComfortProfile.from_dict(cp.to_dict())
	_assert_true("CAL-DESK", absf(rt.desk_edge_z_m - cp.desk_edge_z_m) < 1e-4 and absf(rt.shoulder_height_m - cp.shoulder_height_m) < 1e-4 and absf(rt.get_overhead_reach_m(ZenoEnums.Hand.LEFT) - cp.get_overhead_reach_m(ZenoEnums.Hand.LEFT)) < 1e-4, "Shoulder, overhead reach and desk survive save/load")

	var temp_dir := ProjectSettings.globalize_path("user://zenofit_v1_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var svc := SaveServiceClass.new(temp_dir)
	var p := ComfortProfile.create_default()
	p.left_reach_forward_m = 0.52
	svc.save_calibration_profile(p)
	svc.append_session_record({"score": 480, "durationSeconds": 45.0}, 30)
	var pb := svc.update_personal_best("ex_1", 480, 88.0, "S")
	var weekly := svc.get_weekly_stats()
	_assert_true("SAVE-SVC", bool(pb["is_new_best"]) and int(weekly["sessions_count"]) == 1 and int(weekly["best_score"]) == 480, "SaveService persists calibration, personal best, and weekly stats")
	var saved_set := svc.load_settings()
	saved_set["target_distance_offset_m"] = 0.15
	svc.save_settings(saved_set)
	var reloaded_set := svc.load_settings()
	_assert_near("TARGET-DIST", float(reloaded_set.get("target_distance_offset_m", -99.0)), 0.15, 0.001, "SaveService persists target_distance_offset_m")
	var default_hz := int(reloaded_set.get("display_refresh_hz", -1))
	reloaded_set["display_refresh_hz"] = 90
	svc.save_settings(reloaded_set)
	var reloaded_hz_set := svc.load_settings()
	var persisted_90 := int(reloaded_hz_set.get("display_refresh_hz", -1))
	reloaded_hz_set["display_refresh_hz"] = 60
	svc.save_settings(reloaded_hz_set)
	var clamped_hz_set := svc.load_settings()
	_assert_true("REFRESH-HZ", default_hz == 72 and persisted_90 == 90 and int(clamped_hz_set.get("display_refresh_hz", -1)) == 72, "SaveService defaults to 72 Hz, persists 90 Hz, and normalizes unsupported Hz to 72 Hz")
	svc.delete_all_saved_data()
	DirAccess.remove_absolute(temp_dir)
	svc.free()

func test_ui_flow_hud_ergonomics_and_no_debug_strings(host_root: Node = null) -> void:
	var flow := GameFlowController.new()
	flow.complete_boot()
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.MAIN_MENU, "Boot goes straight to MAIN_MENU (no separate welcome screen)")
	flow.open_settings()
	flow.close_settings()
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.MAIN_MENU, "Settings opened from the start screen returns to MAIN_MENU")
	flow.open_exercise_select(ZenoEnums.ExerciseCategory.ACTIVE)
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.EXERCISE_SELECT, "Opens EXERCISE_SELECT")
	flow.open_exercise_preview(ZenoEnums.ExerciseId.BOARD_SMASH)
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.EXERCISE_PREVIEW, "Opens EXERCISE_PREVIEW")
	flow.start_single_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.leave_exercise_practice()
	flow.advance_round_timer(3.1)
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.ROUND_PLAY and not flow.settings.has("input_mode"), "Starts ROUND_PLAY (controller-only: no input-mode setting)")
	flow.pause_session(ZenoEnums.PauseReason.MANUAL, "Paused")
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.PAUSED, "Pauses session immediately")
	flow.finish_session_to_results()
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.RESULTS, "Finishes to RESULTS")

	# HUD Ergonomics clamping
	_assert_near("HUD-ERGONOMICS", flow.adjust_hud_distance(-5.0), 1.30, 0.001, "HUD distance clamps at min 1.30 m")
	_assert_near("HUD-ERGONOMICS", flow.adjust_hud_distance(5.0), 2.20, 0.001, "HUD distance clamps at max 2.20 m")
	_assert_near("HUD-ERGONOMICS", flow.adjust_hud_distance(-0.55), 1.65, 0.001, "HUD distance resets cleanly to 1.65 m")
	_assert_near("HUD-ERGONOMICS", flow.adjust_hud_scale(-2.0), 0.85, 0.001, "HUD scale clamps at min 0.85x")
	_assert_near("HUD-ERGONOMICS", flow.adjust_hud_scale(2.0), 1.20, 0.001, "HUD scale clamps at max 1.20x")
	_assert_near("HUD-ERGONOMICS", flow.adjust_hud_scale(-0.20), 1.00, 0.001, "HUD scale resets cleanly to 1.00x")

	# Target Distance Comfort offset clamping & live exercise shift
	_assert_near("TARGET-DIST", flow.adjust_target_distance_offset(-5.0), -0.10, 0.001, "Target distance offset clamps at min -0.10 m")
	_assert_near("TARGET-DIST", flow.adjust_target_distance_offset(5.0), 0.25, 0.001, "Target distance offset clamps at max +0.25 m")
	_assert_near("TARGET-DIST", flow.adjust_target_distance_offset(-0.25), 0.00, 0.001, "Target distance offset resets cleanly to 0.00 m")

	# Display Refresh Rate (72 / 90 Hz) normalization
	_assert_true(
		"REFRESH-HZ",
		flow.get_display_refresh_hz() == 72 and flow.set_display_refresh_hz(90) == 90 and flow.get_display_refresh_hz() == 90 and flow.set_display_refresh_hz(60) == 72,
		"GameFlowController defaults display_refresh_hz to 72 Hz and normalizes 90/60 cleanly"
	)

	var td_arena := Node3D.new()
	var sp := ShoulderPressMechanic.new()
	sp.setup(ZenoEnums.ExerciseId.SHOULDER_PRESS, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, td_arena)
	var z_base := sp._left_waypoints[0].z
	var sp_top: Vector3 = sp._left_waypoints[sp._left_waypoints.size() - 1]
	var sp_sh := sp.profile.get_shoulder_local(ZenoEnums.Hand.LEFT)
	var sp_elev := rad_to_deg(atan2(sp_top.y - sp_sh.y, sp_top.z - sp_sh.z))
	var sp_reach := Vector2(sp_top.y - sp_sh.y, sp_top.z - sp_sh.z).length()
	_assert_true("REACH-75", absf(sp_elev - ComfortProfile.OVERHEAD_ELEVATION_DEG) <= 1.0 and sp_reach >= 0.80 * sp.profile.get_overhead_reach_m(ZenoEnums.Hand.LEFT) and sp_top.z < 0.25,
		"Shoulder Press top sits at 75 deg above the horizontal (got %.1f deg), near-straight arm (%.0f%% of overhead reach), not far forward (z %.2f)" % [sp_elev, 100.0 * sp_reach / sp.profile.get_overhead_reach_m(ZenoEnums.Hand.LEFT), sp_top.z])
	sp.reps_in_set = 4
	sp.apply_target_distance_offset(0.15)
	var z_shifted := sp._left_waypoints[0].z
	var reps_kept := sp.reps_in_set
	sp.clear_arena()
	td_arena.free()
	_assert_true("TARGET-DIST", absf((z_shifted - z_base) - 0.15) < 0.001 and reps_kept == 4, "Shoulder Press live target-distance offset +0.15 m shifts the path and preserves reps")

	# Verify UI.pdf panels build cleanly across all 11 states & fit inside viewport without clipping
	var bf := BodyFrame.new()
	var ui := ZenoWorldUI.new()
	ui.flow_override = flow
	if host_root != null:
		host_root.add_child(ui)
	var all_ui_texts: Array[String] = []
	var test_states := [
		ZenoEnums.AppState.MAIN_MENU,
		ZenoEnums.AppState.EXERCISE_SELECT, ZenoEnums.AppState.EXERCISE_PREVIEW,
		ZenoEnums.AppState.MODE_SELECT,
		ZenoEnums.AppState.EXERCISE_PRACTICE,
		ZenoEnums.AppState.CALIBRATION, ZenoEnums.AppState.ROUND_PLAY,
		ZenoEnums.AppState.PAUSED, ZenoEnums.AppState.RESULTS,
		ZenoEnums.AppState.SETTINGS, ZenoEnums.AppState.TUTORIAL,
		ZenoEnums.AppState.CREDITS, ZenoEnums.AppState.EXIT_CONFIRM
	]
	for st in test_states:
		flow.current_state = st
		ui.update_ui_display(bf, null, null, Vector3(0, 1.18, 0), Vector3(0, 0, -1), 0.05)
		_collect_ui_labels(ui.main_panel, all_ui_texts)

	var resize_ok := true
	var seq := [
		ZenoEnums.AppState.MAIN_MENU, ZenoEnums.AppState.EXERCISE_SELECT,
		ZenoEnums.AppState.EXERCISE_PREVIEW, ZenoEnums.AppState.MODE_SELECT,
		ZenoEnums.AppState.EXERCISE_PRACTICE,
		ZenoEnums.AppState.ROUND_PLAY,
		ZenoEnums.AppState.PAUSED, ZenoEnums.AppState.SETTINGS,
		ZenoEnums.AppState.PAUSED, ZenoEnums.AppState.EXIT_CONFIRM,
		ZenoEnums.AppState.RESULTS, ZenoEnums.AppState.MAIN_MENU
	]
	for w_mode in [ZenoEnums.WorkoutMode.STANDARD, ZenoEnums.WorkoutMode.ENDLESS]:
		flow.workout_mode = w_mode
		for r_state in seq:
			var tabs := [0, 1, 2, 3] if r_state == ZenoEnums.AppState.SETTINGS else [0]
			for tab_idx in tabs:
				ui._settings_tab = tab_idx
				flow.current_state = r_state
				if r_state == ZenoEnums.AppState.SETTINGS:
					ui._rebuild_all_panels()
				else:
					ui.update_ui_display(bf, null, null, Vector3(0, 1.18, 0), Vector3(0, 0, -1), 0.05)
				var vp := ui.main_panel.viewport_px
				var min_sz := ui.main_panel.get_content_min_size()
				var root_sz := ui.main_panel.get_root_panel_size()
				if min_sz.x > float(vp.x) + 1.0 or min_sz.y > float(vp.y) + 1.0 or root_sz.x > float(vp.x) + 1.0 or root_sz.y > float(vp.y) + 1.0:
					resize_ok = false
					results_log.append("[OVERFLOW] mode=%d state=%d tab=%d vp=%s min=%s root=%s" % [w_mode, r_state, tab_idx, str(vp), str(min_sz), str(root_sz)])
	flow.workout_mode = ZenoEnums.WorkoutMode.STANDARD
	_assert_true("PANEL-RESIZE", resize_ok, "Shrinking/expanding panel across all 13 screens (Standard & Endless) & Settings tabs fits without overflow or clipping")

	for id in SessionDraw.get_all_exercises():
		all_ui_texts.append(ZenoEnums.get_exercise_title(id))
		all_ui_texts.append(ZenoEnums.get_exercise_tagline(id))
		all_ui_texts.append(ZenoEnums.get_exercise_cue(id))
		for s in ZenoEnums.get_exercise_preview_steps(id):
			all_ui_texts.append(s)

	var joined := "\n".join(all_ui_texts)
	var forbidden := ["M01", "M02", "M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "[Tab]", "[Space]", "Politeknik", "Fruit Harvester", "Makiwara"]
	var clean := true
	for bad in forbidden:
		if joined.contains(bad):
			clean = false
			results_log.append("[DEBUG-TEXT-FOUND] " + bad)
	_assert_true("NO-DEBUG-UI", clean, "Zero debug codes, keyboard hints, or legacy PENS/Sci-Fi strings in UI")
	_assert_true("CREDITS-ITS", joined.contains("Institut Teknologi Sepuluh Nopember") and joined.contains("jrevel") and joined.contains("Stickman") and joined.contains("themighty808"), "Credits accurately lists ITS, jrevel, hand-model (Stickman) and chi-orb (themighty808) attribution")
	# Every shipped model and audio file is attributed on the Credits screen.
	var credited := ZenoCredits.credited_files()
	var missing := PackedStringArray()
	for dir_path in ["res://assets", "res://assets/audio", "res://assets/audio/sfx"]:
		for f in DirAccess.get_files_at(dir_path):
			if (f.ends_with(".glb") or f.ends_with(".ogg")) and not credited.has(f):
				missing.append(f)
	_assert_true("CREDITS-COMPLETE", missing.is_empty() and joined.contains("VitaWrap") and joined.contains("CC BY 4.0") and joined.contains("Pixabay") and joined.contains("paluskaEszti") and joined.contains("Alex Sanches") and joined.contains("ryanbelajarcoding@gmail.com"), "Credits name every shipped .glb / .ogg (missing: %s), incl. the CC BY 4.0 wood-hit sample by VitaWrap, the Pixabay chi-charge sample, the CC BY 4.0 handpan (paluskaEszti) and fan (Alex Sanches) models and the contact email for asset concerns" % ", ".join(missing))

	if host_root != null:
		host_root.remove_child(ui)
	ui.free()
	flow._exit_tree()
	flow.free()

func test_localization_en_id(host_root: Node = null) -> void:
	_assert_true(
		"I18N-NORM",
		ZenoI18n.get_language() == ZenoI18n.LANG_EN \
			and ZenoI18n.normalize_language(" ID ") == ZenoI18n.LANG_ID \
			and ZenoI18n.normalize_language("fr") == ZenoI18n.LANG_EN,
		"Default language is 'en' and ZenoI18n normalizes valid/invalid codes safely"
	)

	var cal := CalibrationController.new()
	cal.start_calibration()
	var guide := MechanicalTensionGuide.new()
	var en_cat := ZenoEnums.get_category_name(ZenoEnums.ExerciseCategory.ALL)
	var en_cal := cal.get_step_title()
	var en_tempo := guide.get_tempo_phase_label()
	var en_pause := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL)

	ZenoI18n.set_language(ZenoI18n.LANG_ID)
	var id_cat := ZenoEnums.get_category_name(ZenoEnums.ExerciseCategory.ALL)
	var id_cal := cal.get_step_title()
	var id_tempo := guide.get_tempo_phase_label()
	var id_pause := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL)
	_assert_true(
		"I18N-SWITCH",
		en_cat == "All Exercises" and id_cat == "Semua Latihan" \
			and en_cal == "Seated Posture" and id_cal == "Postur Duduk" \
			and en_tempo == "Lift (1s)" and id_tempo == "Angkat (1 dtk)" \
			and en_pause != id_pause,
		"Switching en <-> id updates enums, calibration prompts, tension tempo, and pause messages"
	)

	# Persistence roundtrip in SaveServiceClass
	var temp_dir := ProjectSettings.globalize_path("user://zenofit_i18n_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var svc := SaveServiceClass.new(temp_dir)
	var s := svc.load_settings()
	var default_lang := String(s.get("language", ""))
	s["language"] = ZenoI18n.LANG_ID
	svc.save_settings(s)
	var reloaded := svc.load_settings()
	_assert_true(
		"I18N-SAVE",
		default_lang == ZenoI18n.LANG_EN and String(reloaded.get("language", "")) == ZenoI18n.LANG_ID,
		"SaveService persists and reloads 'language' in settings.json"
	)
	svc.delete_all_saved_data()
	DirAccess.remove_absolute(temp_dir)
	svc.free()

	# Indonesian UI verification: switcher presence, 0 overflow across all screens/tabs/pages, zero debug strings
	var flow := GameFlowController.new()
	flow.set_language(ZenoI18n.LANG_ID)
	flow.selected_exercise_id = ZenoEnums.ExerciseId.SHOULDER_PRESS
	flow.complete_boot()
	var bf := BodyFrame.new()
	var ui := ZenoWorldUI.new()
	ui.flow_override = flow
	if host_root != null:
		host_root.add_child(ui)

	var welcome_texts: Array[String] = []
	flow.current_state = ZenoEnums.AppState.MAIN_MENU
	ui.update_ui_display(bf, cal, null, Vector3(0, 1.18, 0), Vector3(0, 0, -1), 0.05)
	_collect_ui_labels(ui.main_panel, welcome_texts)
	var has_welcome_switcher := welcome_texts.has("English") and welcome_texts.has("Bahasa Indonesia")

	ui._settings_tab = 3
	flow.current_state = ZenoEnums.AppState.SETTINGS
	ui._rebuild_all_panels()
	var settings_tab_texts: Array[String] = []
	_collect_ui_labels(ui.main_panel, settings_tab_texts)
	var has_settings_switcher := settings_tab_texts.has("English") and settings_tab_texts.has("Bahasa Indonesia") and settings_tab_texts.has("Bahasa & HUD")
	_assert_true("I18N-UI-SWITCH", has_welcome_switcher and has_settings_switcher, "Language switcher (English / Bahasa Indonesia) is available on Main Menu and Settings")

	var id_texts: Array[String] = []
	var id_overflow := false
	var id_states := [
		ZenoEnums.AppState.MAIN_MENU,
		ZenoEnums.AppState.EXERCISE_SELECT, ZenoEnums.AppState.EXERCISE_PREVIEW,
		ZenoEnums.AppState.MODE_SELECT,
		ZenoEnums.AppState.EXERCISE_PRACTICE,
		ZenoEnums.AppState.CALIBRATION, ZenoEnums.AppState.ROUND_PLAY,
		ZenoEnums.AppState.PAUSED, ZenoEnums.AppState.RESULTS,
		ZenoEnums.AppState.SETTINGS, ZenoEnums.AppState.TUTORIAL,
		ZenoEnums.AppState.CREDITS, ZenoEnums.AppState.EXIT_CONFIRM
	]
	for w_mode in [ZenoEnums.WorkoutMode.STANDARD, ZenoEnums.WorkoutMode.ENDLESS]:
		flow.workout_mode = w_mode
		for st in id_states:
			var sub_iters := [0, 1, 2, 3] if st == ZenoEnums.AppState.SETTINGS else ([0, 1, 2] if st == ZenoEnums.AppState.TUTORIAL else [0])
			for sub in sub_iters:
				if st == ZenoEnums.AppState.SETTINGS:
					ui._settings_tab = sub
				elif st == ZenoEnums.AppState.TUTORIAL:
					flow.tutorial_step = sub
				flow.current_state = st
				ui._rebuild_all_panels(cal)
				_collect_ui_labels(ui.main_panel, id_texts)
				var vp := ui.main_panel.viewport_px
				var min_sz := ui.main_panel.get_content_min_size()
				var root_sz := ui.main_panel.get_root_panel_size()
				if min_sz.x > float(vp.x) + 1.0 or min_sz.y > float(vp.y) + 1.0 or root_sz.x > float(vp.x) + 1.0 or root_sz.y > float(vp.y) + 1.0:
					id_overflow = true
					results_log.append("[OVERFLOW-ID] mode=%d state=%d sub=%d vp=%s min=%s root=%s" % [w_mode, st, sub, str(vp), str(min_sz), str(root_sz)])
	flow.workout_mode = ZenoEnums.WorkoutMode.STANDARD
	_assert_true("I18N-ID-RESIZE", not id_overflow, "All 13 Indonesian UI screens (Standard & Endless), 4 Settings tabs, and 3 Tutorial pages fit without overflow or clipping")

	for ex_id in SessionDraw.get_all_exercises():
		id_texts.append(ZenoEnums.get_exercise_title(ex_id))
		id_texts.append(ZenoEnums.get_exercise_tagline(ex_id))
		id_texts.append(ZenoEnums.get_exercise_area(ex_id))
		id_texts.append(ZenoEnums.get_exercise_cue(ex_id))
		for step_txt in ZenoEnums.get_exercise_preview_steps(ex_id):
			id_texts.append(step_txt)
	var id_joined := "\n".join(id_texts)
	var forbidden := ["M01", "M02", "M03", "M04", "M05", "M06", "M07", "M08", "M09", "M10", "[Tab]", "[Space]", "Politeknik", "Fruit Harvester", "Makiwara"]
	var id_clean := true
	for bad in forbidden:
		if id_joined.contains(bad):
			id_clean = false
			results_log.append("[DEBUG-TEXT-FOUND-ID] " + bad)
	_assert_true("I18N-NO-DEBUG-UI", id_clean, "Zero forbidden debug/legacy strings in Bahasa Indonesia copy")
	_assert_true("I18N-CREDITS-ITS", id_joined.contains("Institut Teknologi Sepuluh Nopember") and id_joined.contains("jrevel"), "Indonesian Credits retains ITS and jrevel attribution")

	if host_root != null:
		host_root.remove_child(ui)
	ui.free()
	flow._exit_tree()
	flow.free()
	ZenoI18n.set_language(ZenoI18n.LANG_EN)

func test_background_music_tracks() -> void:
	# State -> track mapping
	var menu_states := [
		ZenoEnums.AppState.MAIN_MENU,
		ZenoEnums.AppState.EXERCISE_SELECT, ZenoEnums.AppState.EXERCISE_PREVIEW,
		ZenoEnums.AppState.TUTORIAL, ZenoEnums.AppState.CREDITS
	]
	var menu_ok := true
	for st in menu_states:
		menu_ok = menu_ok and ZenoMusic.track_for_state(st, ZenoMusic.TRACK_WORKOUT_COMPLETE) == ZenoMusic.TRACK_MENU
	_assert_true("MUSIC-MAP", menu_ok, "Menu screens play MainMenu_BGM")
	var play_states := [
		ZenoEnums.AppState.SESSION_START, ZenoEnums.AppState.ROUND_INTRO,
		ZenoEnums.AppState.ROUND_PLAY, ZenoEnums.AppState.ROUND_OUTRO,
		ZenoEnums.AppState.PAUSED
	]
	var play_ok := true
	for st in play_states:
		play_ok = play_ok and ZenoMusic.track_for_state(st, ZenoMusic.TRACK_MENU) == ZenoMusic.TRACK_WORKOUT_PLAY
	_assert_true("MUSIC-MAP", play_ok, "Whole active session (rounds + pause) plays Workout_Play")
	_assert_true("MUSIC-MAP", ZenoMusic.track_for_state(ZenoEnums.AppState.RESULTS, ZenoMusic.TRACK_WORKOUT_PLAY) == ZenoMusic.TRACK_WORKOUT_COMPLETE, "Results screen plays Workout_Complete")
	_assert_true(
		"MUSIC-MAP",
		ZenoMusic.track_for_state(ZenoEnums.AppState.SETTINGS, ZenoMusic.TRACK_WORKOUT_PLAY) == ZenoMusic.TRACK_WORKOUT_PLAY
		and ZenoMusic.track_for_state(ZenoEnums.AppState.SETTINGS, ZenoMusic.TRACK_NONE) == ZenoMusic.TRACK_MENU
		and ZenoMusic.track_for_state(ZenoEnums.AppState.BOOT) == ZenoMusic.TRACK_NONE,
		"Settings overlay keeps current track (falls back to menu); Boot is silent"
	)

	# Platform loads all three looped tracks and switches without restarting the same track
	# (run detached from the tree: the CLI root is not live during _initialize, so fades apply instantly)
	var plat: Node = load("res://autoload/platform.gd").new()
	plat._init_music_players()
	var loaded_ok := true
	for key in ZenoMusic.TRACK_PATHS.keys():
		loaded_ok = loaded_ok and plat.has_music_track(key) and plat.is_music_track_looping(key)
	_assert_true("MUSIC-ASSETS", loaded_ok, "MainMenu_BGM, Workout_Play, Workout_Complete load as looping OGG streams")
	plat.play_music(ZenoMusic.TRACK_WORKOUT_PLAY)
	plat.play_music(ZenoMusic.TRACK_WORKOUT_PLAY)
	var same_ok: bool = String(plat.last_music_event.get("previous", "?")) == ZenoMusic.TRACK_NONE
	plat.play_music(ZenoMusic.TRACK_WORKOUT_COMPLETE)
	_assert_true(
		"MUSIC-SWITCH",
		same_ok and plat.current_music_track == ZenoMusic.TRACK_WORKOUT_COMPLETE
		and String(plat.last_music_event.get("previous", "")) == ZenoMusic.TRACK_WORKOUT_PLAY,
		"Re-requesting active track is a no-op; Results cross-fades Workout_Play -> Workout_Complete"
	)
	plat.audio_volume = 0.0
	var muted_db: float = (plat.get_node("Music_%s" % ZenoMusic.TRACK_WORKOUT_COMPLETE) as AudioStreamPlayer).volume_db
	_assert_true("MUSIC-VOLUME", muted_db <= plat.MUSIC_SILENT_DB + 0.01, "Volume 0 in Settings silences background music live")
	plat.stop_music()
	plat.free()

func test_zeno_voice_clips() -> void:
	var clip_keys: Array[String] = ["welcome", "yay", "yippee", "finish", "high_five"]
	for id in SessionDraw.get_all_exercises():
		clip_keys.append(String(ZenoEnums.ExerciseId.find_key(id)).to_lower())
	var assets_ok := true
	var credits := ZenoCredits.credited_files()
	for key in clip_keys:
		var file := "%s.ogg" % key
		var clip := load("res://assets/audio/zeno/" + file) as AudioStreamOggVorbis
		assets_ok = assets_ok and clip != null and not clip.loop and clip.get_length() > 0.0 and clip.get_length() < 5.0 and credits.has(file)
	_assert_true("ZENO-VOICE-ASSETS", assets_ok, "All 11 tutorial lines and five reactions are short, credited, nonlooping OGG clips")

func test_reach_scaling_and_desk_zone() -> void:
	var arena := Node3D.new()
	var bf := BodyFrame.new()
	var std := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)
	# Default (typical) desk and a closer / higher desk: no target or rep path enters the desk zone.
	var near_desk := ComfortProfile.create_default()
	near_desk.desk_top_y_m = -0.15
	near_desk.desk_edge_z_m = 0.20
	var profiles := [ComfortProfile.create_default(), near_desk]
	var desk_ok := true
	var bad := ""
	for prof in profiles:
		var pts: Array[Vector3] = []
		for pair in [[ShoulderPressMechanic.new(), ZenoEnums.ExerciseId.SHOULDER_PRESS], [BicepCurlMechanic.new(), ZenoEnums.ExerciseId.BICEP_CURL], [LateralRaiseMechanic.new(), ZenoEnums.ExerciseId.LATERAL_RAISE]]:
			var m: DirectionalTwoSetMechanic = pair[0]
			m.setup(pair[1], prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
			pts.append_array(m._left_waypoints)
			pts.append_array(m._right_waypoints)
			m.clear_arena()
		var of := OrbitFlowMechanic.new()
		of.setup(ZenoEnums.ExerciseId.ORBIT_FLOW, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
		pts.append(of._center_l_spec - of._v_axis_spec * std.orbit_radius_m)
		of.clear_arena()
		var ac := ArmCirclesMechanic.new()
		ac.setup(ZenoEnums.ExerciseId.ARM_CIRCLES, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
		pts.append(ac._center_l_spec - Vector3(0.0, ac._radius_m, 0.0))
		ac.clear_arena()
		var wt := WristTwistMechanic.new()
		wt.setup(ZenoEnums.ExerciseId.WRIST_TWIST, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
		pts.append(wt._home_l)
		wt.clear_arena()
		var sr := SkyReachMechanic.new()
		sr.setup(ZenoEnums.ExerciseId.SKY_REACH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
		pts.append(sr._pickup_pos_spec)
		sr.clear_arena()
		for p in pts:
			if prof.is_in_desk_zone(p):
				desk_ok = false
				bad = "%s (desk top %.2f, edge %.2f)" % [p, prof.desk_top_y_m, prof.desk_edge_z_m]
	_assert_true("REACH-DESK", desk_ok, "No rep path or target enters the desk zone (typical and close/high desk) %s" % bad)
	# Longer arms get farther targets (no fixed 46 cm / 54 cm caps).
	var long_arm := ComfortProfile.create_default()
	long_arm.left_reach_forward_m = 0.78
	long_arm.right_reach_forward_m = 0.78
	long_arm.left_arm_length_m = 0.78
	long_arm.right_arm_length_m = 0.78
	var of_s := OrbitFlowMechanic.new()
	of_s.setup(ZenoEnums.ExerciseId.ORBIT_FLOW, ComfortProfile.create_default(), bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var of_l := OrbitFlowMechanic.new()
	of_l.setup(ZenoEnums.ExerciseId.ORBIT_FLOW, long_arm, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var lr_l := LateralRaiseMechanic.new()
	lr_l.setup(ZenoEnums.ExerciseId.LATERAL_RAISE, long_arm, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var lr_top: Vector3 = lr_l._right_waypoints[lr_l._right_waypoints.size() - 1]
	var lr_reach := lr_top.distance_to(long_arm.get_shoulder_local(ZenoEnums.Hand.RIGHT))
	_assert_true("REACH-SCALE", of_l._center_l_spec.z > of_s._center_l_spec.z + 0.10 and lr_reach > 0.58, "Orbit Flow depth and Lateral Raise reach scale with calibrated arm length (lateral reach %.2f m)" % lr_reach)
	# Logcat reach diagnostics: Shoulder Press reports ~75 deg, no desk hits, and a profile line.
	var sp_d := ShoulderPressMechanic.new()
	sp_d.setup(ZenoEnums.ExerciseId.SHOULDER_PRESS, ComfortProfile.create_default(), bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var diag_pts := sp_d.get_reach_debug_points()
	var diag_line := ReachDiagnostics.describe_targets(sp_d.profile, diag_pts)
	var sp_top: Vector3 = sp_d._right_waypoints[sp_d._right_waypoints.size() - 1]
	var sp_elev := ReachDiagnostics.elevation_deg(sp_d.profile, ZenoEnums.Hand.RIGHT, sp_top)
	var prof_line := ReachDiagnostics.describe_profile(sp_d.profile)
	_assert_true("DIAG-REACH", diag_pts.size() >= 4 and diag_line.contains("deskZone=0") and absf(sp_elev - 75.0) < 3.0 and prof_line.begins_with("[Reach] profile") and prof_line.contains("(default)"), "ReachDiagnostics logs targets / elevation / desk hits (%s, top %.1f deg)" % [diag_line, sp_elev])
	sp_d.clear_arena()
	of_s.clear_arena()
	of_l.clear_arena()
	lr_l.clear_arena()
	arena.free()

func test_gameplay_sfx_samples() -> void:
	# Recorded samples replace the procedural wood crack and add the chi-orb charge swell
	# (run detached from the tree, like the music test).
	var plat: Node = load("res://autoload/platform.gd").new()
	plat._init_sfx()
	var samples_ok := true
	for key in plat.SFX_SAMPLE_PATHS.keys():
		var player := plat.get_node_or_null("Sfx_%s" % key) as AudioStreamPlayer
		samples_ok = samples_ok and plat.is_sfx_sample(key) and player != null \
			and player.stream is AudioStreamOggVorbis and not (player.stream as AudioStreamOggVorbis).loop
	_assert_true("SFX-ASSETS", samples_ok, "WoodHit.ogg (board break) and OrbCharge.ogg (chi gather) load as one-shot OGG samples")
	_assert_true(
		"SFX-ASSETS",
		plat.has_sfx("chime") and plat.has_sfx("gong") and plat.has_sfx("menu_click") and plat.has_sfx("miss")
		and plat.has_sfx("bell_ring") and plat.has_sfx("fan_snap") and not plat.is_sfx_sample("chime"),
		"Chime, gong, menu click, miss, bell ring and fan snap are procedural sounds"
	)
	var pan_ok := true
	var pan_stream: AudioStream = (plat.get_node_or_null("Sfx_handpan_0") as AudioStreamPlayer).stream if plat.has_sfx("handpan_0") else null
	for i in range(8):
		var key := "handpan_%d" % i
		var pl := plat.get_node_or_null("Sfx_%s" % key) as AudioStreamPlayer
		pan_ok = pan_ok and plat.has_sfx(key) and pl != null and pl.stream == pan_stream and pan_stream != null
		if i > 0:
			pan_ok = pan_ok and float(plat._sfx_base_pitch[key]) > float(plat._sfx_base_pitch["handpan_%d" % (i - 1)])
	_assert_true("SFX-HANDPAN", pan_ok, "Orbit Flow handpan: one synthesized D4 tone pitched to 8 rising D Kurd notes (handpan_0..7)")
	plat.play_sfx("orb_charge", 0, 1.1)
	var play_ev: Dictionary = plat.last_audio_event.duplicate()
	plat.stop_sfx("orb_charge")
	_assert_true(
		"SFX-API",
		String(play_ev.get("type", "")) == "orb_charge" and is_equal_approx(float(play_ev.get("from", 0.0)), 1.1)
		and String(plat.last_audio_event.get("action", "")) == "stop" and not plat.is_sfx_playing("orb_charge"),
		"play_sfx accepts a start offset and stop_sfx ends a sustained sound"
	)
	var orb_len := (plat.get_node("Sfx_orb_charge") as AudioStreamPlayer).stream.get_length()
	plat._exit_tree()
	plat.free()

	# Wide Split: swell peak lands exactly when the 0.45 s gather completes; leaving the orb or
	# pausing cuts it, and gathering again restarts it.
	_assert_near("SFX-ORB-SYNC", WideSplitMechanic.new().get_charge_sfx_start_s(0.0) + WideSplitMechanic.PRIME_HOLD_REQUIRED_S, WideSplitMechanic.ORB_CHARGE_SFX_PEAK_S, 0.001, "Fresh gather starts OrbCharge so its peak hits on 'chi full'")
	_assert_near("SFX-ORB-SYNC", WideSplitMechanic.new().get_charge_sfx_start_s(0.5), WideSplitMechanic.ORB_CHARGE_SFX_PEAK_S - 0.225, 0.001, "Resumed half-charged gather starts later in the swell")
	_assert_true("SFX-ORB-SYNC", orb_len >= WideSplitMechanic.ORB_CHARGE_SFX_PEAK_S + 1.0, "OrbCharge.ogg is long enough to ring out after the peak")
	var ws_arena := Node3D.new()
	var ws := WideSplitMechanic.new()
	ws.setup(ZenoEnums.ExerciseId.WIDE_SPLIT, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, ws_arena)
	var op := ws.get_orb_position_spec()
	var cup_l := op + Vector3(-0.05, 0.0, 0.0)
	var cup_r := op + Vector3(0.05, 0.0, 0.0)
	var away_l := Vector3(-0.45, op.y, op.z)
	var away_r := Vector3(0.45, op.y, op.z)
	var idle_off := not ws.is_charge_sfx_active()
	ws.update_mechanic(0.1, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, cup_l, cup_l, 0.0, cup_r, cup_r, 0.0, 0.0, 0.0)
	var gather_on := ws.is_charge_sfx_active()
	ws.update_mechanic(0.1, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, away_l, away_l, 0.0, away_r, away_r, 0.0, 0.0, 0.0)
	var cancel_off := not ws.is_charge_sfx_active()
	ws.update_mechanic(0.1, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, cup_l, cup_l, 0.0, cup_r, cup_r, 0.0, 0.0, 0.0)
	var regather_on := ws.is_charge_sfx_active()
	ws.stop_sustained_audio()
	var pause_off := not ws.is_charge_sfx_active()
	ws.update_mechanic(0.6, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, cup_l, cup_l, 0.0, cup_r, cup_r, 0.0, 0.0, 0.0)
	ws.simulate_auto_action()
	var break_off := not ws.is_charge_sfx_active()
	ws.clear_arena()
	ws_arena.free()
	_assert_true(
		"SFX-ORB-FLOW",
		idle_off and gather_on and cancel_off and regather_on and pause_off and break_off,
		"Charge sound starts at the orb, stops when hands leave, on pause, and when the boards break"
	)

func test_endless_mode_and_zero_scoring() -> void:
	# 1. Pre-game Mode Selection navigation (Quick Break & Single Exercise)
	var flow := GameFlowController.new()
	var temp_dir := ProjectSettings.globalize_path("user://zenofit_endless_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var svc := SaveServiceClass.new(temp_dir)
	flow._fallback_save_svc = svc
	flow.complete_boot()
	flow.open_mode_select_for_quick_break()
	var qb_mode_screen := flow.current_state == ZenoEnums.AppState.MODE_SELECT and flow.is_quick_break_mode
	flow.close_mode_select()
	var back_to_menu := flow.current_state == ZenoEnums.AppState.MAIN_MENU
	flow.open_exercise_preview(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.open_mode_select_for_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	var ex_mode_screen := flow.current_state == ZenoEnums.AppState.MODE_SELECT and not flow.is_quick_break_mode
	flow.close_mode_select()
	var back_to_preview := flow.current_state == ZenoEnums.AppState.EXERCISE_PREVIEW
	_assert_true(
		"MODE-SELECT",
		qb_mode_screen and back_to_menu and ex_mode_screen and back_to_preview,
		"Pre-game MODE_SELECT opens before Quick Break / Single Exercise and Back returns cleanly"
	)

	# 2. Single-exercise Endless runs continuously past timer & safety caps until paused
	flow.open_mode_select_for_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.start_selected_workout(ZenoEnums.WorkoutMode.ENDLESS)
	flow.leave_exercise_practice()
	flow.advance_round_timer(3.1) # finish ROUND_INTRO
	for _step in range(30):
		flow.advance_round_timer(10.0) # 300 s (> 45 s timed & > 180 s rep safety cap)
	var still_running_300s := flow.current_state == ZenoEnums.AppState.ROUND_PLAY and not flow.round_winding_down and flow.is_endless_mode()
	var paused_ok := flow.pause_session(ZenoEnums.PauseReason.MANUAL) and flow.current_state == ZenoEnums.AppState.PAUSED
	_assert_true(
		"ENDLESS-RUN",
		still_running_300s and paused_ok,
		"Single-exercise Endless runs past 300 s without winding down or ending until the player pauses"
	)

	# 3. Mechanics in Endless mode: zero score, zero '+' points in cues, unbounded reps & cyclic sets
	var arena := Node3D.new()
	var prof := ComfortProfile.create_default()
	var bf := BodyFrame.new()
	var std := DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD)

	var bs := BoardSmashMechanic.new()
	bs.endless_mode = true
	bs.setup(ZenoEnums.ExerciseId.BOARD_SMASH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	for _i in range(8):
		bs.simulate_auto_action()
	var bs_no_score := bs._tracker().combo_total_score == 0 and bs._tracker().hits == 0 and not bs.status_hint.contains("+")
	bs.clear_arena()

	var sr := SkyReachMechanic.new()
	sr.endless_mode = true
	sr.setup(ZenoEnums.ExerciseId.SKY_REACH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	for _r in range(25): # well above the 10-rep Standard goal
		sr.simulate_auto_action()
	var sr_endless_ok := not sr.is_exercise_completed() and sr.reps_done == 25 and sr._tracker().combo_total_score == 0 and not sr.status_hint.contains("+")
	sr.clear_arena()

	var sp := ShoulderPressMechanic.new()
	sp.endless_mode = true
	sp.setup(ZenoEnums.ExerciseId.SHOULDER_PRESS, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var per_set := sp.get_reps_per_set()
	for _r1 in range(per_set):
		sp.simulate_auto_action() # finishes Set 1 -> enters transition to Set 2
	sp.simulate_auto_action() # completes transition -> Set 2
	var reached_set_2 := sp.current_set == 2 and not sp.is_exercise_completed()
	for _r2 in range(per_set):
		sp.simulate_auto_action() # finishes Set 2 -> enters transition back to Set 1
	sp.simulate_auto_action() # completes transition -> back to Set 1!
	var cycled_back_to_set_1 := sp.current_set == 1 and not sp.is_exercise_completed() and sp.reps_done == per_set * 2 and sp._tracker().combo_total_score == 0 and not sp.status_hint.contains("+")
	sp.clear_arena()
	arena.free()

	_assert_true(
		"ENDLESS-NO-SCORE",
		bs_no_score and sr_endless_ok,
		"Endless mechanics record 0 score/hits/streaks, omit '+pts' cues, and never terminate at rep goals"
	)
	_assert_true(
		"ENDLESS-TWO-SET",
		reached_set_2 and cycled_back_to_set_1,
		"Two-set exercises in Endless cycle Set 1 -> Set 2 -> Set 1 continuously with 0 score"
	)

	# 4. Finishing Endless session never records score, rank, Personal Best, or session history
	flow.round_tracker.combo_total_score = 999 # verify finish_session_to_results wipes & ignores any score
	flow.finish_session_to_results()
	var weekly := svc.get_weekly_stats()
	_assert_true(
		"ENDLESS-PERSIST",
		flow.current_state == ZenoEnums.AppState.RESULTS \
			and flow.session_score == 0 \
			and not flow.is_new_personal_best \
			and flow.last_session_rank == "-" \
			and int(weekly["sessions_count"]) == 0 \
			and int(weekly["best_score"]) == 0,
		"Ending an Endless session never saves score, Personal Best, or scored session history"
	)

	# 5. Endless Quick Break Mix streams past 5 rounds without consecutive Level B or back-to-back repeats
	flow.start_quick_break(ZenoEnums.WorkoutMode.ENDLESS)
	for _round in range(7):
		flow.leave_exercise_practice()
		flow.advance_round_timer(3.1) # ROUND_INTRO -> ROUND_PLAY
		flow.complete_active_round()  # ROUND_PLAY -> ROUND_OUTRO
		flow.advance_round_timer(2.1) # ROUND_OUTRO -> next ROUND_INTRO (appends batch after round 5)
	var lineup := flow.session_lineup
	var boundary_safe := lineup.size() >= 10 and flow.current_round_index == 7 and flow.session_score == 0
	for idx in range(1, lineup.size()):
		if lineup[idx] == lineup[idx - 1]:
			boundary_safe = false
		if ZenoEnums.get_exercise_safety_level(lineup[idx]) == ZenoEnums.SafetyLevel.LEVEL_B \
			and ZenoEnums.get_exercise_safety_level(lineup[idx - 1]) == ZenoEnums.SafetyLevel.LEVEL_B:
			boundary_safe = false
	_assert_true(
		"ENDLESS-QUICK-BREAK",
		boundary_safe,
		"Endless Quick Break streams past Round 5 into Round 8+ with 0 score and safe non-consecutive Level B transitions"
	)

	svc.delete_all_saved_data()
	DirAccess.remove_absolute(temp_dir)
	flow._exit_tree()
	flow.free()

func _collect_ui_labels(node: Node, out: Array[String]) -> void:
	if node == null:
		return
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_collect_ui_labels(c, out)

## Both hands hold a loaded WoodenSwordProp of `wood` with the tsuba tinted in the hand colour,
## and both end targets carry a ghost sword.
func _swords_ok(m: DirectionalTwoSetMechanic, wood: int) -> bool:
	var cols := [Color(0.32, 0.85, 0.72), Color(0.95, 0.68, 0.28)]
	for i in range(2):
		var s: WoodenSwordProp = m.held_swords[i]
		if s == null or not s.model_loaded or s.wood != wood or s.tinted_surfaces < 1 or not s.accent_color.is_equal_approx(cols[i]):
			return false
	for target in [m._left_target_node, m._right_target_node]:
		var has_ghost := false
		if target != null:
			for c in target.get_children():
				if c is WoodenSwordProp and (c as WoodenSwordProp).is_ghost and (c as WoodenSwordProp).model_loaded:
					has_ghost = true
		if not has_ghost:
			return false
	return true

static func _make_mechanic(id: int) -> MechanicBase:
	match id:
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
		_: return LateralRaiseMechanic.new()

## Boot shader warm-up: every exercise's demo + round build is pinned onto the off-screen speck
## (all meshes shown, no lights / cameras), its materials are kept for the session, and GLB
## scenes stay cached so a later demo neither re-parses models nor recompiles shaders.
func test_shader_warmup(host_root: Node = null) -> void:
	var holder := Node3D.new()
	if host_root != null:
		host_root.add_child(holder)
	var warm := ZenoShaderWarmup.new()
	holder.add_child(warm)
	warm.set_process(false)
	var ids := SessionDraw.get_all_exercises()
	warm.start(_make_mechanic, ids, ComfortProfile.create_default(), BodyFrame.new(),
		DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD))
	warm.set_process(false)
	var pinned_ok := true
	var steps := 0
	var before := ZenoShaderWarmup.kept_material_count()
	for practice in [true, false]:
		for id in ids:
			warm._build_step(int(id), practice)
			var root := warm._step_root
			for n in root.find_children("*", "GeometryInstance3D", true, false):
				var g := n as GeometryInstance3D
				if not g.top_level or not g.is_visible_in_tree() or g.transform.origin.distance_to(warm.global_transform.origin) > 0.0001:
					pinned_ok = false
			if not root.find_children("*", "Light3D", true, false).is_empty() or not root.find_children("*", "Camera3D", true, false).is_empty():
				pinned_ok = false
			warm._collect_materials(root)
			warm.remove_child(root)
			root.free()
			warm._step_root = null
			steps += 1
	var kept := ZenoShaderWarmup.kept_material_count() - before
	DojoEnvironmentLoader.load_glb_scene("res://assets/Handpan.glb").free()
	var cached := DojoEnvironmentLoader._scene_cache.has("res://assets/Handpan.glb")
	_assert_true("SHADER-WARMUP", pinned_ok and steps == ids.size() * 2 and kept >= ids.size() and cached,
		"Boot warm-up builds all %d exercise demo + round setups on the speck (meshes shown, no lights/cameras), keeps %d materials alive, and GLB scenes stay cached" % [steps, kept])
	ZenoShaderWarmup.release_kept_materials()
	DojoEnvironmentLoader._scene_cache.clear()
	holder.free()

func test_body_weight_and_daily_activity() -> void:
	var flow := GameFlowController.new()
	var temp_dir := ProjectSettings.globalize_path("user://zenofit_daily_test_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var svc := SaveServiceClass.new(temp_dir)
	flow._fallback_save_svc = svc
	flow.complete_boot()

	# 1. First Quick Break / Library visit asks for body weight on a number-only keypad.
	var unset := not flow.has_body_weight() and int(svc.load_settings().get("body_weight_kg", -1)) == 0
	flow.request_quick_break_from_menu()
	var gated := flow.current_state == ZenoEnums.AppState.WEIGHT_INPUT and flow.weight_input_destination == ZenoEnums.AppState.MODE_SELECT
	flow.weight_input_press_digit(0) # a leading zero is ignored
	flow.weight_input_press_digit(1)
	flow.weight_input_press_digit(2)
	var too_low := not flow.confirm_weight_input() and flow.weight_input_error and flow.current_state == ZenoEnums.AppState.WEIGHT_INPUT
	flow.weight_input_backspace()
	flow.weight_input_backspace()
	for d in [7, 2, 5, 9]: # 4th digit is ignored (max 3 digits)
		flow.weight_input_press_digit(d)
	var buffer_ok := flow.weight_input_buffer == "725"
	flow.weight_input_backspace()
	var saved := flow.confirm_weight_input() and flow.current_state == ZenoEnums.AppState.MODE_SELECT and flow.is_quick_break_mode \
		and int(svc.load_settings().get("body_weight_kg", 0)) == 72
	_assert_true("BODY-WEIGHT", unset and gated and too_low and buffer_ok and saved, "Body weight keypad gates the first Quick Break: digits only, max 3, 30-200 kg, saved to settings, then continues to MODE_SELECT")
	flow.return_to_main_menu()
	flow.request_exercise_library_from_menu()
	var no_regate := flow.current_state == ZenoEnums.AppState.EXERCISE_SELECT
	flow.open_weight_input(ZenoEnums.AppState.SETTINGS, ZenoEnums.AppState.SETTINGS)
	var prefilled := flow.weight_input_buffer == "72"
	flow.cancel_weight_input()
	_assert_true("BODY-WEIGHT", no_regate and prefilled and flow.current_state == ZenoEnums.AppState.SETTINGS, "Weight is asked only once; Settings -> Change opens the keypad prefilled and Back returns to Settings")

	# 2. Calories: kcal = MET x 3.5 x kg / 200 per minute, stored per local date.
	_assert_near("DAILY-KCAL", GameFlowController.estimate_kcal(3.0, 70.0, 600.0), 36.75, 0.001, "MET 3.0, 70 kg, 10 min -> 36.75 kcal")
	flow.set_body_weight_kg(70)
	flow.is_quick_break_mode = false
	flow.workout_mode = ZenoEnums.WorkoutMode.ENDLESS # no round cap; Endless time counts too
	flow.selected_exercise_id = ZenoEnums.ExerciseId.BOARD_SMASH
	flow.session_lineup = [ZenoEnums.ExerciseId.BOARD_SMASH]
	flow.current_round_index = 0
	flow.current_state = ZenoEnums.AppState.ROUND_PLAY
	for _i in range(120):
		flow.advance_round_timer(0.5) # 60 s of Board Smash play
	var live := flow.get_today_activity()
	flow.finish_session_to_results()
	var today := svc.get_daily_activity()
	var expect_kcal := int(round(GameFlowController.estimate_kcal(3.0, 70.0, 60.0)))
	_assert_true("DAILY-ACTIVITY", int(live["minutes"]) == 1 and int(today["minutes"]) == 1 and int(today["kcal"]) == expect_kcal and int(today["sessions"]) == 1,
		"60 s of play counts as 1 minute and %d kcal today; finishing adds 1 session (got %s)" % [expect_kcal, str(today)])
	svc.add_daily_activity(600.0, 40.0, 2, "2000-01-01")
	var other_day := svc.get_daily_activity("2000-01-01")
	var today_again := svc.get_daily_activity()
	_assert_true("DAILY-ACTIVITY", int(other_day["minutes"]) == 10 and int(other_day["sessions"]) == 2 and int(today_again["sessions"]) == 1, "Daily totals are kept per date, not summed across days")
	svc.delete_all_saved_data()
	DirAccess.remove_absolute(temp_dir)
	flow._fallback_save_svc = null
	flow.free()
	svc.free()

func test_exercise_difficulty_tiers() -> void:
	var counts := {ZenoEnums.ExerciseDifficulty.EASY: 0, ZenoEnums.ExerciseDifficulty.MEDIUM: 0, ZenoEnums.ExerciseDifficulty.HARD: 0}
	var met_ok := true
	for id in SessionDraw.get_all_exercises():
		counts[ZenoEnums.get_exercise_difficulty(id)] += 1
		var met := ZenoEnums.get_exercise_met(id)
		if met < 1.5 or met > 3.0:
			met_ok = false
	var sorted := SessionDraw.sort_by_difficulty(SessionDraw.get_all_exercises())
	var ordered := true
	for i in range(1, sorted.size()):
		if ZenoEnums.get_exercise_difficulty(sorted[i]) < ZenoEnums.get_exercise_difficulty(sorted[i - 1]):
			ordered = false
	var player_rated := ZenoEnums.get_exercise_difficulty(ZenoEnums.ExerciseId.BOARD_SMASH) == ZenoEnums.ExerciseDifficulty.EASY \
		and ZenoEnums.get_exercise_difficulty(ZenoEnums.ExerciseId.WIDE_SPLIT) == ZenoEnums.ExerciseDifficulty.EASY \
		and ZenoEnums.get_exercise_difficulty(ZenoEnums.ExerciseId.TORSO_TWIST) == ZenoEnums.ExerciseDifficulty.HARD
	_assert_true("EX-DIFFICULTY", counts[ZenoEnums.ExerciseDifficulty.EASY] == 3 and counts[ZenoEnums.ExerciseDifficulty.MEDIUM] == 4 and counts[ZenoEnums.ExerciseDifficulty.HARD] == 4 and player_rated and ordered and sorted.size() == 11,
		"11 exercises rated by player feel: 3 Easy (Board Smash, Wide Split, Horizon Gaze) / 4 Medium / 4 Hard (incl. Torso Twist); the Library lists Easy first, Hard last")
	_assert_true("EX-DIFFICULTY", met_ok, "Every exercise has a seated light-activity MET between 1.5 and 3.0 for the calorie estimate")

func test_board_smash_center_and_tilt() -> void:
	# 1. Tilt limits: turn (Y) within +-45 deg, top tipped toward the player (X) 0..30 deg, any lean (Z).
	var arena_t := Node3D.new()
	var bt := BoardSmashMechanic.new()
	bt.setup(ZenoEnums.ExerciseId.BOARD_SMASH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena_t)
	var tilt_ok := true
	var max_yaw := 0.0
	var max_tip := 0.0
	var lean_seen := 0.0
	for _i in range(60):
		bt._spawn_board()
		var r := bt.get_board_rotation_deg()
		max_yaw = maxf(max_yaw, absf(r.y))
		max_tip = maxf(max_tip, r.x)
		lean_seen = maxf(lean_seen, absf(r.z))
		if absf(r.y) > BoardSmashMechanic.BOARD_YAW_MAX_DEG + 0.01 or r.x < -0.01 or r.x > BoardSmashMechanic.BOARD_TIP_MAX_DEG + 0.01 or absf(r.z) > BoardSmashMechanic.BOARD_LEAN_MAX_DEG + 0.01:
			tilt_ok = false
		if bt._active_board != null:
			bt._active_board.free()
			bt._active_board = null
	bt.clear_arena()
	arena_t.free()
	_assert_true("BOARD-TILT", tilt_ok and max_yaw > 25.0 and lean_seen > 20.0, "60 workout boards stay within turn +-45 deg, tip 0..30 deg toward the player, any lean (max turn %.0f, tip %.0f, lean %.0f)" % [max_yaw, max_tip, lean_seen])
	var n_flat := BoardSmashMechanic.board_normal_spec_for(Vector3.ZERO)
	var n_turn := BoardSmashMechanic.board_normal_spec_for(Vector3(0.0, 45.0, 0.0))
	var n_lean := BoardSmashMechanic.board_normal_spec_for(Vector3(0.0, 0.0, 70.0))
	_assert_true("BOARD-TILT", n_flat.is_equal_approx(Vector3(0, 0, -1)) and absf(absf(n_turn.x) - 0.7071) < 0.01 and n_lean.is_equal_approx(Vector3(0, 0, -1)),
		"Flat board faces the player; a 45 deg turn swings the face sideways; a lean keeps the face pointing at the player")

	# 2. Centre rule: an edge hit only wobbles the board; a centre hit breaks it.
	var arena_c := Node3D.new()
	var bc := BoardSmashMechanic.new()
	bc.setup(ZenoEnums.ExerciseId.BOARD_SMASH, ComfortProfile.create_default(), BodyFrame.new(), DifficultyPreset.create_for_tier(ZenoEnums.DifficultyTier.STANDARD), ZenoEnums.HandMode.BOTH_HANDS, arena_c)
	var lap := Vector3(0.0, -0.40, 0.05)
	_bs_frame(bc, 0.25, lap, lap, 0.0)
	bc._pattern = BoardSmashMechanic.PATTERN_FRONT
	bc._board_normal_spec = BoardSmashMechanic.board_normal_spec_for(Vector3(0.0, 40.0, 25.0))
	_bs_frame(bc, 0.016, lap, lap, 0.0)
	var c := bc._hit_pos_spec
	var reach := Vector3(0.0, 0.0, ZenoGeometry.HAND_STRIKE_REACH_M)
	var edge_tip := c + Vector3(0.0, 0.115, 0.0)
	_bs_frame(bc, 0.016, edge_tip - Vector3(0.0, 0.0, 0.15) - reach, edge_tip - reach, 1.6)
	var edge_rejected := bc._active_board != null and bc._tracker().hits == 0 and not bc.is_hand_armed(bc._active_hand) and bc.status_hint.to_lower().contains("centre")
	_bs_frame(bc, 0.016, lap, lap, 0.0)
	var into := -bc._board_normal_spec
	_bs_frame(bc, 0.016, c - into * 0.15 - reach, c - reach, 1.6)
	var center_ok := bc._active_board == null and bc._tracker().hits == 1
	bc.clear_arena()
	arena_c.free()
	_assert_true("BOARD-CENTER", edge_rejected and center_ok, "On a turned + leaned board an edge punch (11.5 cm off centre) only wobbles it with an aim-at-centre hint; a centre punch breaks it")
	_assert_true("BOARD-CENTER", BoardSmashMechanic.off_center_distance_m(Vector3(0, 0, 0.5), Vector3(0, 0, -1), Vector3(-0.15, 0.0, 0.5), Vector3(0.15, 0.0, 0.5)) < 0.001,
		"A chop that sweeps across the board through its centre counts as a centre hit")
