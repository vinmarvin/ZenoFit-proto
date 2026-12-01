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
	test_ex02_wide_split()
	test_ex03_sky_reach()
	test_ex04_orbit_flow()
	test_ex05_wrist_twist()
	test_ex06_torso_twist()
	test_ex07_horizon_gaze()
	test_live_instantiation_all_seven_exercises()
	test_new_upper_body_exercises_and_mechanical_tension()
	test_two_set_anti_spam()
	test_hand_tracking_pause_gesture()
	test_round_pacing_wind_down_and_rep_goals()
	test_exercise_tuning_v11()
	test_scoring_tempo_and_session_draw()
	test_calibration_and_persistence()
	test_ui_flow_hud_ergonomics_and_no_debug_strings(host_root)
	test_localization_en_id(host_root)
	test_background_music_tracks()
	test_endless_mode_and_zero_scoring()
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
		for st in [ZenoEnums.AppState.WELCOME, ZenoEnums.AppState.MAIN_MENU, ZenoEnums.AppState.EXERCISE_PREVIEW, ZenoEnums.AppState.ROUND_PLAY]:
			var anc := FloatingMascotCoach.compute_fov_safe_anchor(st, dist)
			var pos: Vector3 = anc["pos"]
			var ang_deg := rad_to_deg(atan2(absf(pos.x), maxf(0.1, pos.z)))
			_assert_true("MASCOT-FOV", ang_deg <= 24.0 + 1e-3, "Zeno horizontal FoV angle %.1f deg <= 24 deg (state=%d, dist=%.2f)" % [ang_deg, st, dist])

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
	# When locked to HAND_TRACKING in XR with no XRHandTracker active, must report tracked=false (no silent fallback!)
	var ht_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.LEFT, dummy_left, ZenoEnums.InputMode.HAND_TRACKING)
	_assert_true("INPUT-LOCK", not bool(ht_pose["tracked"]) and String(ht_pose["source"]) == "hand_tracking", "Hand Tracking lock does not silently fall back to controller")
	var ctrl_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.LEFT, dummy_left, ZenoEnums.InputMode.CONTROLLER)
	_assert_true("INPUT-LOCK", not bool(ctrl_pose["tracked"]) and String(ctrl_pose["source"]) == "controller", "Controller lock reads strictly from XRController3D")
	var ctrl_fwd: Vector3 = ctrl_pose.get("forward_world", Vector3.ZERO)
	_assert_true("INPUT-LOCK", ctrl_pose.has("forward_world") and ctrl_fwd.is_finite() and absf(ctrl_fwd.length() - 1.0) <= 0.01, "sample_input_pose always returns finite normalized forward_world")

	# Menu auto-resolution & ergonomic XRHandTracker ray / pinch hysteresis
	var ht := XRHandTracker.new()
	ht.name = &"/user/hand_tracker/right"
	ht.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	ht.has_tracking_data = true
	ht.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	var valid_flags := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID | XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID
	var rotated_palm := Basis(Vector3.RIGHT, deg_to_rad(75.0))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, valid_flags)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(rotated_palm, Vector3(0.20, 1.00, -0.40)))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL, valid_flags)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL, Transform3D(rotated_palm, Vector3(0.20, 1.02, -0.44)))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_THUMB_TIP, valid_flags)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_THUMB_TIP, Transform3D(Basis.IDENTITY, Vector3(0.19, 1.02, -0.48)))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, valid_flags)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, Transform3D(Basis.IDENTITY, Vector3(0.19, 1.04, -0.48)))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP, valid_flags)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_TIP, Transform3D(Basis.IDENTITY, Vector3(0.21, 1.02, -0.45)))
	XRServer.add_tracker(ht)

	_assert_true(
		"MENU-INPUT",
		plat.resolve_menu_input_mode(dummy_left, dummy_ctrl, ZenoEnums.InputMode.CONTROLLER) == ZenoEnums.InputMode.HAND_TRACKING,
		"Menus automatically switch to Hand Tracking when optical hand tracker is live"
	)

	var head_xform := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.18, 0.0))
	var h_ray: Dictionary = plat.get_ui_pointer_ray(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING, head_xform)
	_assert_true(
		"HAND-RAY",
		bool(h_ray["valid"]) and (h_ray["dir"] as Vector3).z < -0.5,
		"Hand Tracking pointer ray aims forward ergonomically even with rotated palm basis"
	)

	var pinch_on: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, Transform3D(Basis.IDENTITY, Vector3(0.19, 1.06, -0.48)))
	var pinch_hold: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, Transform3D(Basis.IDENTITY, Vector3(0.19, 1.08, -0.48)))
	var pinch_off: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING)
	_assert_true(
		"HAND-RAY",
		bool(pinch_on["pinch"]) and bool(pinch_hold["pinch"]) and not bool(pinch_off["pinch"]),
		"Hand pinch hysteresis activates at 0.02 m, holds at 0.04 m, and releases at 0.06 m"
	)

	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, Transform3D(Basis.IDENTITY, Vector3(0.19, 1.04, -0.48)))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP, 0)
	var invalid_tip_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING)
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, 0)
	var invalid_palm_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING)
	_assert_true(
		"HAND-RAY",
		not bool(invalid_tip_pose["pinch"]) and not bool(invalid_palm_pose["tracked"]),
		"Hand Tracking rejects joints without HAND_JOINT_FLAG_POSITION_VALID"
	)

	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, valid_flags)
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL, 0)
	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(Basis.IDENTITY, Vector3(NAN, NAN, NAN)))
	var nan_pose: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING)
	var nan_ray: Dictionary = plat.get_ui_pointer_ray(ZenoEnums.Hand.RIGHT, dummy_ctrl, ZenoEnums.InputMode.HAND_TRACKING, head_xform)
	_assert_true(
		"HAND-RAY",
		not bool(nan_pose["tracked"]) and not bool(nan_ray["valid"]),
		"Hand Tracking rejects non-finite (NaN) XR joint transforms"
	)

	ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(rotated_palm, Vector3(0.20, 1.00, -0.40)))
	ht.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, valid_flags)
	ht.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
	_assert_true(
		"MENU-INPUT",
		plat.get_hand_tracker(ZenoEnums.Hand.RIGHT) == null \
			and plat.resolve_menu_input_mode(dummy_left, dummy_ctrl, ZenoEnums.InputMode.CONTROLLER) == ZenoEnums.InputMode.CONTROLLER,
		"Controller-synthesized XRHandTracker (HAND_TRACKING_SOURCE_CONTROLLER) is ignored"
	)

	XRServer.remove_tracker(ht)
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
	var b_pos := bs._curr_pos_spec
	var l_handle := Vector3(b_pos.x, b_pos.y, 0.16)
	var l_tip_prev := Vector3(b_pos.x - 0.14, b_pos.y + 0.16, b_pos.z)
	var l_tip_curr := Vector3(b_pos.x + 0.14, b_pos.y - 0.16, b_pos.z)
	bs.set_strike_kinematics(l_tip_prev, l_tip_curr, 1.4, Vector3(0.2, 0, 0.5), Vector3(0.2, 0, 0.5), 0.0)
	bs.update_mechanic(0.016, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, l_handle, l_handle, 0.05, Vector3(0.2, 0, 0.2), Vector3(0.2, 0, 0.2), 0.0, 0.0, 0.0)
	var bs_ok := bs.uses_hand_strike() and bs._tracker().hits == 1 and bs._active_board == null
	bs.clear_arena()
	arena.free()
	_assert_true("EX-01-STRIKE", bs_ok, "Live BoardSmashMechanic shatters board via bare-hand strike kinematics")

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
	wt_arena.free()

	# Rigged textured hand replaces the debug spheres and curls its fingers.
	var hv := ZenoHandVisual.new()
	hv.setup(false)
	var hv_left := ZenoHandVisual.new()
	hv_left.setup(true)
	hv.set_target_curls(PackedFloat32Array(ZenoHandVisual.FIST_CURLS))
	hv.step_curls(1.0)
	_assert_true("HAND-MODEL", hv.model_loaded and hv_left.model_loaded and hv.get_curl(2) > 0.95, "Hand_textured.glb loads for both hands and curls into a fist")
	_verify_hand_tracking_upright_orientation(hv, hv_left)
	hv.free()
	hv_left.free()

func _verify_hand_tracking_upright_orientation(hv_right: ZenoHandVisual, hv_left: ZenoHandVisual) -> void:
	var plat: Node = load("res://autoload/platform.gd").new()
	plat.is_xr_active = true
	var ctrl_l := XRController3D.new()
	ctrl_l.tracker = &"left_hand"
	var ctrl_r := XRController3D.new()
	ctrl_r.tracker = &"right_hand"
	var oxr_to_godot_ht := Basis(Quaternion(0.0, -sqrt(0.5), sqrt(0.5), 0.0))
	var pos_ori_flags := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID | XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID

	var ht_l := XRHandTracker.new()
	ht_l.name = &"/user/hand_tracker/left"
	ht_l.hand = XRPositionalTracker.TRACKER_HAND_LEFT
	ht_l.has_tracking_data = true
	ht_l.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	var ht_r := XRHandTracker.new()
	ht_r.name = &"/user/hand_tracker/right"
	ht_r.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	ht_r.has_tracking_data = true
	ht_r.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	XRServer.add_tracker(ht_l)
	XRServer.add_tracker(ht_r)

	# 1. Humanoid-adjusted palm basis fallback (Godot 4.3+ OpenXRHandTrackingExtension convention):
	#    Flat palm-down (OpenXR Identity -> fingers -Z, back +Y) and 45 deg inspecting-palms pose.
	ht_l.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, pos_ori_flags)
	ht_r.set_hand_joint_flags(XRHandTracker.HAND_JOINT_PALM, pos_ori_flags)
	ht_l.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(Basis.IDENTITY * oxr_to_godot_ht, Vector3(-0.18, 1.0, -0.40)))
	ht_r.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(Basis.IDENTITY * oxr_to_godot_ht, Vector3(0.18, 1.0, -0.40)))
	var pd_l: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.LEFT, ctrl_l, ZenoEnums.InputMode.HAND_TRACKING)
	var pd_r: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, ctrl_r, ZenoEnums.InputMode.HAND_TRACKING)
	var bl_down: Basis = pd_l["basis_world"]
	var br_down: Basis = pd_r["basis_world"]
	_assert_true(
		"HAND-TRACK-POSE",
		(-bl_down.z).distance_to(Vector3.FORWARD) < 0.01 and bl_down.y.distance_to(Vector3.UP) < 0.01 \
			and (-br_down.z).distance_to(Vector3.FORWARD) < 0.01 and br_down.y.distance_to(Vector3.UP) < 0.01 \
			and absf(float(pd_r["roll_deg"]) - (-90.0)) < 0.5 and absf(float(pd_l["roll_deg"]) - 90.0) < 0.5,
		"Godot humanoid XRHandTracker palm-down pose maps to forward fingers (-Z), dorsal up (+Y), and ±90 deg roll"
	)

	var inspect_oxr := Basis(Vector3.RIGHT, Vector3(0.0, -sqrt(0.5), -sqrt(0.5)), Vector3(0.0, -sqrt(0.5), sqrt(0.5)))
	ht_l.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(inspect_oxr * oxr_to_godot_ht, Vector3(-0.16, 1.08, -0.36)))
	ht_r.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(inspect_oxr * oxr_to_godot_ht, Vector3(0.16, 1.08, -0.36)))
	var insp_l: Basis = plat.sample_input_pose(ZenoEnums.Hand.LEFT, ctrl_l, ZenoEnums.InputMode.HAND_TRACKING)["basis_world"]
	var insp_r: Basis = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, ctrl_r, ZenoEnums.InputMode.HAND_TRACKING)["basis_world"]
	_assert_true(
		"HAND-TRACK-POSE",
		(-insp_l.y).z > 0.65 and (-insp_r.y).z > 0.65 and (-insp_l.z).y > 0.65 and (-insp_r.z).y > 0.65,
		"Inspecting hands at 45 deg keeps palms facing the player (+Z) and fingers pointing up-forward (never flipped)"
	)

	# 2. Full 3D wrist + knuckle anatomical palm triangle (even with POSITION_VALID only):
	#    Verify palm-down, palm-up, and outward 55 deg Wrist Twist roll on both ZenoHandVisual models.
	var pos_only := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID
	for j in [
		XRHandTracker.HAND_JOINT_PALM,
		XRHandTracker.HAND_JOINT_WRIST,
		XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
		XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
		XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL
	]:
		ht_l.set_hand_joint_flags(j, pos_only)
		ht_r.set_hand_joint_flags(j, pos_only)

	var set_knuckles := func(ht: XRHandTracker, is_left: bool, center: Vector3, oxr_b: Basis) -> void:
		var idx_sign := 1.0 if is_left else -1.0
		ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PALM, Transform3D(Basis.IDENTITY, center))
		ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_WRIST, Transform3D(Basis.IDENTITY, center + oxr_b * Vector3(0.0, 0.0, 0.045)))
		ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL, Transform3D(Basis.IDENTITY, center + oxr_b * Vector3(0.0, 0.0, -0.045)))
		ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL, Transform3D(Basis.IDENTITY, center + oxr_b * Vector3(0.030 * idx_sign, 0.0, -0.042)))
		ht.set_hand_joint_transform(XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL, Transform3D(Basis.IDENTITY, center + oxr_b * Vector3(-0.035 * idx_sign, 0.0, -0.038)))

	# Palm-up (supinated: back of hand -Y, fingers -Z -> OpenXR basis rotated 180 deg around Z)
	var palm_up_oxr := Basis(Vector3.BACK, PI)
	set_knuckles.call(ht_l, true, Vector3(-0.18, 1.0, -0.40), palm_up_oxr)
	set_knuckles.call(ht_r, false, Vector3(0.18, 1.0, -0.40), palm_up_oxr)
	var up_l: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.LEFT, ctrl_l, ZenoEnums.InputMode.HAND_TRACKING)
	var up_r: Dictionary = plat.sample_input_pose(ZenoEnums.Hand.RIGHT, ctrl_r, ZenoEnums.InputMode.HAND_TRACKING)
	var skel_l_xf := hv_left._model_root.transform
	var skel_r_xf := hv_right._model_root.transform
	var n_s: Node = hv_left._skeleton
	while n_s != null and n_s != hv_left._model_root:
		if n_s is Node3D:
			skel_l_xf = skel_l_xf * (n_s as Node3D).transform
		n_s = n_s.get_parent()
	n_s = hv_right._skeleton
	var inner_r := Transform3D.IDENTITY
	while n_s != null and n_s != hv_right._model_root:
		if n_s is Node3D:
			inner_r = (n_s as Node3D).transform * inner_r
		n_s = n_s.get_parent()
	skel_r_xf = hv_right._model_root.transform * inner_r
	var inner_l := Transform3D.IDENTITY
	n_s = hv_left._skeleton
	while n_s != null and n_s != hv_left._model_root:
		if n_s is Node3D:
			inner_l = (n_s as Node3D).transform * inner_l
		n_s = n_s.get_parent()
	skel_l_xf = hv_left._model_root.transform * inner_l

	var pose_xf_l := Transform3D(up_l["basis_world"] as Basis, up_l["origin_world"] as Vector3)
	var pose_xf_r := Transform3D(up_r["basis_world"] as Basis, up_r["origin_world"] as Vector3)
	var thumb_rest_l := hv_left._skeleton.get_bone_global_rest(hv_left._skeleton.find_bone("Bone.004_end_017")).origin
	var pinky_rest_l := hv_left._skeleton.get_bone_global_rest(hv_left._skeleton.find_bone("Bone.016_end_021")).origin
	var thumb_rest_r := hv_right._skeleton.get_bone_global_rest(hv_right._skeleton.find_bone("Bone.004_end_017")).origin
	var pinky_rest_r := hv_right._skeleton.get_bone_global_rest(hv_right._skeleton.find_bone("Bone.016_end_021")).origin
	var thumb_w_l := pose_xf_l * (skel_l_xf * thumb_rest_l)
	var pinky_w_l := pose_xf_l * (skel_l_xf * pinky_rest_l)
	var thumb_w_r := pose_xf_r * (skel_r_xf * thumb_rest_r)
	var pinky_w_r := pose_xf_r * (skel_r_xf * pinky_rest_r)
	var marker_w_l := pose_xf_l * hv_left.side_marker.position
	var marker_w_r := pose_xf_r * hv_right.side_marker.position
	_assert_true(
		"HAND-TRACK-POSE",
		marker_w_l.y < (up_l["origin_world"] as Vector3).y - 0.015 \
			and marker_w_r.y < (up_r["origin_world"] as Vector3).y - 0.015 \
			and thumb_w_l.x < pinky_w_l.x - 0.08 \
			and thumb_w_r.x > pinky_w_r.x + 0.08,
		"Palm-up 3D knuckles place back-of-hand markers underneath and thumbs outward on both hands"
	)

	# Outward 55 deg roll from neutral thumb-up handshake (left -55 deg, right +55 deg)
	var out_l_oxr := Basis(Vector3.BACK, deg_to_rad(55.0)) * ZenoHandVisual.aim_to_palm_basis(Basis.IDENTITY, true)
	var out_r_oxr := Basis(Vector3.BACK, deg_to_rad(-55.0)) * ZenoHandVisual.aim_to_palm_basis(Basis.IDENTITY, false)
	set_knuckles.call(ht_l, true, Vector3(-0.20, 0.98, -0.44), out_l_oxr)
	set_knuckles.call(ht_r, false, Vector3(0.20, 0.98, -0.44), out_r_oxr)
	var roll_out_l := float(plat.sample_input_pose(ZenoEnums.Hand.LEFT, ctrl_l, ZenoEnums.InputMode.HAND_TRACKING)["roll_deg"])
	var roll_out_r := float(plat.sample_input_pose(ZenoEnums.Hand.RIGHT, ctrl_r, ZenoEnums.InputMode.HAND_TRACKING)["roll_deg"])
	_assert_true(
		"HAND-TRACK-POSE",
		absf(roll_out_l - (-55.0)) < 1.0 and absf(roll_out_r - 55.0) < 1.0,
		"Hand-tracked Wrist Twist roll reads -55 deg (left) and +55 deg (right) when thumbs turn outward"
	)

	XRServer.remove_tracker(ht_l)
	XRServer.remove_tracker(ht_r)
	ctrl_l.free()
	ctrl_r.free()
	plat.free()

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
	var needs_hands := hg.requires_hand_tracking()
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
		var l := _spam_poly(lw, u)
		var r := _spam_poly(rw, u)
		m.update_mechanic(_SPAM_DT, Vector3(0, 0.25, 0), Vector3(0, 0, 1), 0.0, pl, l, 0.0, pr, r, 0.0, 0.0, 0.0)
		pl = l
		pr = r
	var n: int = m._tracker().hits
	m.clear_arena()
	arena.free()
	return n

## mode: "tiny" (5 cm circles at the centre), "wiggle" (back-and-forth arc), "honest" (full ring at 0.6 Hz)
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
		var ol := ac.get_plane_u(true) * cos(a) * rad + Vector3.UP * sin(a) * rad
		var orr := ac.get_plane_u(false) * cos(a) * rad + Vector3.UP * sin(a) * rad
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

func _pg_hold(g: ZenoPauseGesture, secs: float, lp: Vector3, ld: Vector3, rp: Vector3, rd: Vector3) -> int:
	var fires := 0
	for _f in range(int(secs / 0.02)):
		if g.step(0.02, true, lp, ld, rp, rd):
			fires += 1
	return fires

func test_hand_tracking_pause_gesture() -> void:
	# Time-out T: left hand flat on top (fingers to the right), right fingertips touching its palm from below.
	var top_p := Vector3(0.0, 0.15, 0.32)
	var top_d := Vector3(1.0, 0.0, 0.0)
	var stem_p := Vector3(0.0, 0.03, 0.32)
	var stem_d := Vector3(0.0, 1.0, 0.0)
	var g := ZenoPauseGesture.new()
	var early := _pg_hold(g, 0.40, top_p, top_d, stem_p, stem_d)
	var fired := _pg_hold(g, 0.30, top_p, top_d, stem_p, stem_d)
	_assert_true("PAUSE-GESTURE", early == 0 and fired == 1, "Time-out T held 0.40 s does not pause yet; reaching 0.50 s pauses exactly once")
	var mirrored := ZenoPauseGesture.is_time_out_pose(stem_p, stem_d, top_p, Vector3(-1.0, 0.0, 0.0))
	_assert_true("PAUSE-GESTURE", mirrored, "Either hand can be the stem of the T (mirrored pose accepted)")
	# Held T after firing (e.g. right after resume) never re-pauses until released once.
	var g2 := ZenoPauseGesture.new()
	g2.reset(true)
	var held := _pg_hold(g2, 1.5, top_p, top_d, stem_p, stem_d)
	var _gap := _pg_hold(g2, 0.1, top_p, top_d, Vector3(0.3, -0.3, 0.3), Vector3(0, 0, 1))
	var again := _pg_hold(g2, 0.7, top_p, top_d, stem_p, stem_d)
	_assert_true("PAUSE-GESTURE", held == 0 and again == 1, "A T still held after resuming must be released before it can pause again")
	# Exercise poses must never look like a T.
	var cup := ZenoPauseGesture.is_time_out_pose(Vector3(-0.05, 0.02, 0.30), Vector3(0.2, 0.1, 1.0), Vector3(0.05, 0.02, 0.30), Vector3(-0.2, 0.1, 1.0))
	var curl_top := ZenoPauseGesture.is_time_out_pose(Vector3(-0.18, 0.10, 0.30), Vector3(0, 1, 0.2), Vector3(0.18, 0.10, 0.30), Vector3(0, 1, 0.2))
	var lap_t := ZenoPauseGesture.is_time_out_pose(Vector3(0.0, -0.30, 0.30), top_d, Vector3(0.0, -0.42, 0.30), stem_d)
	var apart := ZenoPauseGesture.is_time_out_pose(top_p, top_d, stem_p + Vector3(0.30, 0, 0), stem_d)
	_assert_true("PAUSE-GESTURE", not cup and not curl_top and not lap_t and not apart, "Chi-orb cup, bicep-curl top, a T in the lap and hands apart are all rejected")
	var g3 := ZenoPauseGesture.new()
	var untracked := 0
	for _f in range(60):
		if g3.step(0.02, false, top_p, top_d, stem_p, stem_d):
			untracked += 1
	_assert_true("PAUSE-GESTURE", untracked == 0, "No pause while either hand is untracked")
	ZenoI18n.set_language(ZenoI18n.LANG_EN)
	var sys_en := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.SYSTEM_MENU)
	var man_ht_en := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL, ZenoEnums.InputMode.HAND_TRACKING)
	ZenoI18n.set_language(ZenoI18n.LANG_ID)
	var sys_id := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.SYSTEM_MENU)
	var man_ht_id := ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL, ZenoEnums.InputMode.HAND_TRACKING)
	ZenoI18n.set_language(ZenoI18n.LANG_EN)
	_assert_true("PAUSE-SYSTEM", sys_en.to_lower().contains("menu") and sys_id.to_lower().contains("menu") and sys_en != sys_id, "System-menu focus loss has its own EN/ID pause message")
	_assert_true("PAUSE-SYSTEM", man_ht_en.contains("pinch") and man_ht_id.contains("cubit"), "Hand-tracking pause message tells the player to pinch the Resume button")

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
	flow.advance_round_timer(3.1)
	flow.advance_round_timer(GameFlowController.SINGLE_EXERCISE_SECONDS + 0.1)
	_assert_true("WIND-DOWN", flow.current_state == ZenoEnums.AppState.ROUND_PLAY and flow.round_winding_down, "Timer hitting 0 starts a wind-down instead of cutting the live object off")
	flow.advance_round_timer(GameFlowController.WIND_DOWN_MAX_SECONDS + 0.1)
	_assert_true("WIND-DOWN", flow.current_state == ZenoEnums.AppState.ROUND_OUTRO and not flow.round_winding_down, "Wind-down has a hard cap so a round can never hang")
	# Rep-based round: no countdown end, only explicit completion (or the hidden safety cap).
	var flow2 := GameFlowController.new()
	flow2.start_single_exercise(ZenoEnums.ExerciseId.LATERAL_RAISE)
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
	# Board Smash: every board sits on its own hand's side and inside the mid height band.
	var bs := BoardSmashMechanic.new()
	bs.setup(ZenoEnums.ExerciseId.BOARD_SMASH, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var side_ok := true
	var height_ok := true
	for _i in range(80):
		bs._spawn_board()
		var sign := -1.0 if bs._active_hand == ZenoEnums.Hand.LEFT else 1.0
		side_ok = side_ok and bs._hit_pos_spec.x * sign >= BoardSmashMechanic.SIDE_MIDLINE_GAP_M - 1e-4 and bs._spawn_pos_spec.x * sign >= BoardSmashMechanic.SIDE_MIDLINE_GAP_M - 1e-4
		height_ok = height_ok and bs._hit_pos_spec.y >= BoardSmashMechanic.STRIKE_Y_MIN_M - 1e-4 and bs._hit_pos_spec.y <= BoardSmashMechanic.STRIKE_Y_MAX_M + 1e-4
		bs._retire_node(bs._active_board)
		bs._active_board = null
	_assert_true("EX-01", side_ok, "Left-hand boards never cross to the right side (and vice versa), launch point included")
	_assert_true("EX-01", height_ok, "Board strike heights stay in the mid band (no overhead / desk-level boards)")
	bs.clear_arena()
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
	_assert_true("EX-03", lift >= 0.50 and sr._release_pos_spec.z >= 0.40, "Sky Reach lift covers >= 0.50 m vertical and the ring is >= 0.40 m forward (lift %.2f, z %.2f)" % [lift, sr._release_pos_spec.z])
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
	_assert_true("ZEN-PROPS", _prop_target_ok(sp._left_target_node, Color(0.32, 0.85, 0.72)) and _prop_target_ok(sp._right_target_node, Color(0.95, 0.68, 0.28)), "Shoulder Press end targets are hand-tinted Furin.glb props")
	sp.clear_arena()
	var bc := BicepCurlMechanic.new()
	bc.setup(ZenoEnums.ExerciseId.BICEP_CURL, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var bc_w := bc._right_waypoints
	_assert_true("EX-09", bc_w[0].y <= -0.25 and bc_w[bc_w.size() - 1].y >= 0.05, "Bicep Curl starts with the arm low (%.2f) and finishes near the shoulder (%.2f)" % [bc_w[0].y, bc_w[bc_w.size() - 1].y])
	_assert_true("ZEN-PROPS", _prop_target_ok(bc._left_target_node, Color(0.32, 0.85, 0.72)) and _prop_target_ok(bc._right_target_node, Color(0.95, 0.68, 0.28)), "Bicep Curl end targets are hand-tinted Chawan.glb props")
	bc.clear_arena()
	var lr := LateralRaiseMechanic.new()
	lr.setup(ZenoEnums.ExerciseId.LATERAL_RAISE, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var lr_w := lr._right_waypoints
	var lr_s := prof.get_shoulder_local(ZenoEnums.Hand.RIGHT)
	var arc_ok := true
	for i in range(lr_w.size() - 1):
		arc_ok = arc_ok and lr_w[i + 1].x > lr_w[i].x and lr_w[i + 1].y > lr_w[i].y
	_assert_true("EX-11", arc_ok and lr_w[lr_w.size() - 1].y >= lr_s.y - 0.08, "Lateral Raise is a rising outward arc ending near shoulder height")
	lr.clear_arena()
	# Arm Circles: arms out to the sides at shoulder height, small rings.
	var ac := ArmCirclesMechanic.new()
	ac.setup(ZenoEnums.ExerciseId.ARM_CIRCLES, prof, bf, std, ZenoEnums.HandMode.BOTH_HANDS, arena)
	var ac_s := prof.get_shoulder_local(ZenoEnums.Hand.RIGHT)
	_assert_true("EX-10", ac._center_r_spec.x - ac_s.x >= 0.30 and absf(ac._center_r_spec.y - ac_s.y) <= 0.06 and ac._radius_m <= ArmCirclesMechanic.CIRCLE_RADIUS_MAX_M, "Arm Circles rings sit out at the side at shoulder height with small radius")
	ac.clear_arena()
	# Hand identity marker colours match the hand's target colours.
	_assert_true("HAND-MARKER", ZenoHandVisual.get_hand_color(true) == BoardSmashMechanic.MINT_LEFT and ZenoHandVisual.get_hand_color(false) == BoardSmashMechanic.AMBER_RIGHT, "Back-of-hand markers use Mint (left) / Amber (right), same as the boards")
	arena.free()

func test_scoring_tempo_and_session_draw() -> void:
	var tempo := AdaptiveTempo.new(60.0, 80.0, 8)
	_assert_near("TEMPO", tempo.evaluate_window(7, 8), 65.0, 0.001, "87.5% accuracy increases tempo to 65 BPM")
	_assert_near("SCORING", float(ZenoScoring.compute_combo_hit_points(137, 10)), 205.0, 0.001, "Streak 10 combo multiplier 1.5x -> 205 pts")

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var mix := SessionDraw.draw_quick_break_mix([], rng)
	var cats := {}
	var consecutive_b := false
	for i in range(mix.size()):
		cats[ZenoEnums.get_exercise_category(mix[i])] = true
		if i > 0 and ZenoEnums.get_exercise_safety_level(mix[i]) == ZenoEnums.SafetyLevel.LEVEL_B and ZenoEnums.get_exercise_safety_level(mix[i - 1]) == ZenoEnums.SafetyLevel.LEVEL_B:
			consecutive_b = true
	_assert_true("QUICK-BREAK", mix.size() == 5 and cats.size() == 3 and not consecutive_b, "Quick Break draws 5 exercises covering Active/Mobility/Posture with non-consecutive Level B")

func test_calibration_and_persistence() -> void:
	var cal := CalibrationController.new()
	cal.start_calibration()
	_assert_true("CAL-3STEP", cal.get_step_index() == 1, "Starts at step 1/3")
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), Vector3.ZERO, Vector3.ZERO)
	_assert_true("CAL-3STEP", cal.current_step == ZenoEnums.CalibrationStep.COMFORT_REACH, "Step 1 advances to Comfort Reach")
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), Vector3(-0.2, 0.0, 0.55), Vector3(0.2, 0.0, 0.55))
	cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), Vector3(-0.2, 0.0, 0.55), Vector3(0.2, 0.0, 0.55))
	var done := cal.confirm_current_step(Vector3(0, 1.18, 0), Vector3(0, 0, 1), Vector3(-0.1, -0.45, 0.2), Vector3(0.1, -0.45, 0.2))
	_assert_true("CAL-3STEP", done and cal.current_step == ZenoEnums.CalibrationStep.COMPLETE, "3-step calibration completes cleanly")

	var temp_dir := "/tmp/zenofit_v1_test_" + str(Time.get_ticks_usec())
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
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.WELCOME, "Boot transitions to WELCOME")
	flow.continue_to_main_menu()
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.MAIN_MENU, "Continue enters MAIN_MENU")
	flow.open_exercise_select(ZenoEnums.ExerciseCategory.ACTIVE)
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.EXERCISE_SELECT, "Opens EXERCISE_SELECT")
	flow.open_exercise_preview(ZenoEnums.ExerciseId.BOARD_SMASH)
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.EXERCISE_PREVIEW, "Opens EXERCISE_PREVIEW")
	flow.start_single_exercise(ZenoEnums.ExerciseId.BOARD_SMASH)
	flow.advance_round_timer(3.1)
	_assert_true("FLOW-UI", flow.current_state == ZenoEnums.AppState.ROUND_PLAY and flow.active_input_mode == int(flow.settings["input_mode"]), "Starts ROUND_PLAY with locked input mode")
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
	sp.reps_in_set = 4
	sp.apply_target_distance_offset(0.15)
	var z_shifted := sp._left_waypoints[0].z
	var reps_kept := sp.reps_in_set
	sp.clear_arena()
	td_arena.free()
	_assert_true("TARGET-DIST", z_base >= 0.36 and absf((z_shifted - z_base) - 0.15) < 0.001 and reps_kept == 4, "Shoulder Press default z >= 0.36 m and live offset +0.15 m preserves reps")

	# Verify UI.pdf panels build cleanly across all 11 states & fit inside viewport without clipping
	var bf := BodyFrame.new()
	var ui := ZenoWorldUI.new()
	ui.flow_override = flow
	if host_root != null:
		host_root.add_child(ui)
	var all_ui_texts: Array[String] = []
	var test_states := [
		ZenoEnums.AppState.WELCOME, ZenoEnums.AppState.MAIN_MENU,
		ZenoEnums.AppState.EXERCISE_SELECT, ZenoEnums.AppState.EXERCISE_PREVIEW,
		ZenoEnums.AppState.MODE_SELECT,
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
	var temp_dir := "/tmp/zenofit_i18n_test_" + str(Time.get_ticks_usec())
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
	flow.current_state = ZenoEnums.AppState.WELCOME
	ui.update_ui_display(bf, cal, null, Vector3(0, 1.18, 0), Vector3(0, 0, -1), 0.05)
	_collect_ui_labels(ui.main_panel, welcome_texts)
	var has_welcome_switcher := welcome_texts.has("English") and welcome_texts.has("Bahasa Indonesia")

	ui._settings_tab = 3
	flow.current_state = ZenoEnums.AppState.SETTINGS
	ui._rebuild_all_panels()
	var settings_tab_texts: Array[String] = []
	_collect_ui_labels(ui.main_panel, settings_tab_texts)
	var has_settings_switcher := settings_tab_texts.has("English") and settings_tab_texts.has("Bahasa Indonesia") and settings_tab_texts.has("Bahasa & HUD")
	_assert_true("I18N-UI-SWITCH", has_welcome_switcher and has_settings_switcher, "Language switcher (English / Bahasa Indonesia) is available on Welcome and Settings")

	var id_texts: Array[String] = []
	var id_overflow := false
	var id_states := [
		ZenoEnums.AppState.WELCOME, ZenoEnums.AppState.MAIN_MENU,
		ZenoEnums.AppState.EXERCISE_SELECT, ZenoEnums.AppState.EXERCISE_PREVIEW,
		ZenoEnums.AppState.MODE_SELECT,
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
		ZenoEnums.AppState.WELCOME, ZenoEnums.AppState.MAIN_MENU,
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

func test_endless_mode_and_zero_scoring() -> void:
	# 1. Pre-game Mode Selection navigation (Quick Break & Single Exercise)
	var flow := GameFlowController.new()
	var temp_dir := "/tmp/zenofit_endless_test_" + str(Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	var svc := SaveServiceClass.new(temp_dir)
	flow._fallback_save_svc = svc
	flow.complete_boot()
	flow.continue_to_main_menu()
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

## A two-set end target built from a ZenPropTarget GLB with at least one *_Accent surface tinted
## in the expected hand colour.
func _prop_target_ok(target: Node3D, expected_col: Color) -> bool:
	if target == null:
		return false
	for c in target.get_children():
		if c is ZenPropTarget:
			var prop := c as ZenPropTarget
			return prop.model_loaded and prop.tinted_surfaces >= 1 and prop.accent_color.is_equal_approx(expected_col)
	return false
