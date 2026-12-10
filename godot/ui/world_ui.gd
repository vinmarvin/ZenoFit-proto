class_name ZenoWorldUI
extends Node3D

## Spatial 3D Glass UI synchronized with UI.pdf (11 screens) in ZenoFit v1.0.
## Strictly stationary inside BodyFrame (never follows camera head pitch/yaw) with user-configurable
## HUD distance (1.30–2.20 m, default 1.65 m) and HUD scale (0.85–1.20x, default 1.0x).
## Zero debug exercise codes (M01..M10) or keyboard shortcuts shown inside VR panels.

signal request_confirm_calibration_step()
signal request_skip_calibration_step()
signal request_recenter_view()
signal request_auto_action()

var flow_override: GameFlowController = null

var main_panel: DojoPanel3D
var bottom_cue_panel: DojoPanel3D
var _pointer_dot: MeshInstance3D

# Live in-place labels for dynamic states
var _live_title_lbl: Label = null
var _live_sub_lbl: Label = null
var _live_score_lbl: Label = null
var _live_timer_lbl: Label = null
var _live_progress: ProgressBar = null
var _live_bottom_cue_lbl: Label = null
var _resume_btn: Button = null
var _last_built_state: int = -1
var _last_built_cal_step: int = -1
var _last_built_pause_reason: int = -1
var _last_built_workout_mode: int = -1
var _last_built_recovery_preview: bool = false

# Desktop-only helper bar (strictly hidden in VR)
var _canvas_layer: CanvasLayer
var _round_quick_bar: HBoxContainer
var _desktop_hint_lbl: Label = null
var _desktop_auto_btn: Button = null
var _desktop_next_btn: Button = null
var _desktop_pause_btn: Button = null

var _hud_initialized: bool = false
var _smoothed_pos: Vector3 = Vector3(0.0, 0.20, -1.65)
var _smoothed_yaw_rad: float = 0.0
var _hovered_panel: DojoPanel3D = null
var _settings_tab: int = 0 # 0=Comfort, 1=Input, 2=Audio, 3=Display
var _fallback_flow: GameFlowController = null
## Mechanic of the running round (kept so the Pause panel can show rep progress, not a clock).
var _round_mechanic: MechanicBase = null
var _credits_scroll: ScrollContainer = null
var _credits_up_btn: Button = null
var _credits_down_btn: Button = null

## One Credits arrow-button press scrolls this share of the visible height (keeps a line of overlap).
const CREDITS_PAGE_STEP := 0.75

func _gf() -> GameFlowController:
	if flow_override != null:
		return flow_override
	if is_inside_tree() and get_tree().root.has_node("GameFlow"):
		return get_tree().root.get_node("GameFlow") as GameFlowController
	if _fallback_flow == null:
		_fallback_flow = GameFlowController.new()
	return _fallback_flow

func _plat() -> Node:
	if is_inside_tree() and get_tree().root.has_node("Platform"):
		return get_tree().root.get_node("Platform")
	return null

func _save() -> SaveServiceClass:
	if is_inside_tree() and get_tree().root.has_node("SaveService"):
		return get_tree().root.get_node("SaveService") as SaveServiceClass
	return _gf()._get_save_service()

func _eb() -> Node:
	if is_inside_tree() and get_tree().root.has_node("EventBus"):
		return get_tree().root.get_node("EventBus")
	return null

func _ready() -> void:
	_ensure_3d_panels()
	_build_desktop_only_strip()
	var eb := _eb()
	if eb != null:
		eb.state_changed.connect(_on_state_changed)
		if eb.has_signal("language_changed"):
			eb.language_changed.connect(_on_language_changed)
	_rebuild_all_panels()

func _exit_tree() -> void:
	if _fallback_flow != null:
		_fallback_flow._exit_tree()
		_fallback_flow.free()
		_fallback_flow = null

func _ensure_3d_panels() -> void:
	if main_panel != null:
		return

	main_panel = DojoPanel3D.new()
	main_panel.name = "MainPanel"
	main_panel.setup_panel(1.38, 0.80, Vector2i(1180, 684))
	add_child(main_panel)

	bottom_cue_panel = DojoPanel3D.new()
	bottom_cue_panel.name = "BottomCuePanel"
	bottom_cue_panel.setup_panel(0.90, 0.095, Vector2i(820, 86))
	bottom_cue_panel.position = Vector3(0.0, -0.45, 0.0)
	bottom_cue_panel.visible = false
	add_child(bottom_cue_panel)

	_pointer_dot = MeshInstance3D.new()
	_pointer_dot.name = "UIPointerDot"
	_pointer_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.012
	dot_mesh.height = 0.024
	dot_mesh.radial_segments = 12
	dot_mesh.rings = 8
	_pointer_dot.mesh = dot_mesh
	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(0.84, 0.98, 0.88)
	_pointer_dot.material_override = dot_mat
	_pointer_dot.visible = false
	add_child(_pointer_dot)

func _build_desktop_only_strip() -> void:
	var plat := _plat()
	var is_xr := bool(plat.get("is_xr_active")) if plat != null else false
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.visible = not is_xr
	add_child(_canvas_layer)

	var bottom_panel := PanelContainer.new()
	bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_panel.offset_top = -32.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.06, 0.70)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	bottom_panel.add_theme_stylebox_override("panel", sb)
	_canvas_layer.add_child(bottom_panel)

	_desktop_hint_lbl = DojoPanel3D.make_label(
		"",
		12, DojoPanel3D.COL_TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER
	)
	bottom_panel.add_child(_desktop_hint_lbl)

	_round_quick_bar = HBoxContainer.new()
	_round_quick_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_round_quick_bar.offset_left = -330.0
	_round_quick_bar.offset_right = -12.0
	_round_quick_bar.offset_top = 10.0
	_round_quick_bar.offset_bottom = 44.0
	_round_quick_bar.add_theme_constant_override("separation", 8)
	_round_quick_bar.visible = false
	_canvas_layer.add_child(_round_quick_bar)

	_desktop_auto_btn = DojoPanel3D.make_primary_button("Auto-Hit", func(): request_auto_action.emit(), 13, 32.0)
	_desktop_next_btn = DojoPanel3D.make_secondary_button("Next", func(): _gf().skip_current_phase(), false, 13, 32.0)
	_desktop_pause_btn = DojoPanel3D.make_secondary_button("Pause", func(): _gf().pause_session(ZenoEnums.PauseReason.MANUAL), false, 13, 32.0)
	_round_quick_bar.add_child(_desktop_auto_btn)
	_round_quick_bar.add_child(_desktop_next_btn)
	_round_quick_bar.add_child(_desktop_pause_btn)
	_refresh_desktop_strip_texts()

func _refresh_desktop_strip_texts() -> void:
	if _desktop_hint_lbl != null:
		_desktop_hint_lbl.text = ZenoI18n.pick(
			"Desktop Simulator  |  Click Panels Directly  |  RMB+Drag / Arrows: Look  |  Q/E+Mouse: Hands  |  Scroll: Depth  |  [/]: Wrist Roll  |  Tab: Auto-Hit  |  Esc: Pause",
			"Simulator Desktop  |  Klik Panel Langsung  |  Klik Kanan+Geser / Panah: Lihat  |  Q/E+Mouse: Tangan  |  Scroll: Jarak  |  [/]: Putar Pergelangan  |  Tab: Auto-Hit  |  Esc: Jeda"
		)
	if _desktop_auto_btn != null:
		_desktop_auto_btn.text = "Auto-Hit"
	if _desktop_next_btn != null:
		_desktop_next_btn.text = ZenoI18n.pick("Next", "Lanjut")
	if _desktop_pause_btn != null:
		_desktop_pause_btn.text = ZenoI18n.pick("Pause", "Jeda")

func _on_state_changed(_prev: int, _next_state: int) -> void:
	_rebuild_all_panels()

func _on_language_changed(_lang: String) -> void:
	_rebuild_all_panels()

func _play_click_sfx() -> void:
	var plat := _plat()
	if plat != null:
		plat.play_sfx("menu_click", 0)

func _btn_primary(text: String, cb: Callable, font_size: int = 19, min_h: float = 50.0) -> Button:
	return DojoPanel3D.make_primary_button(text, func():
		_play_click_sfx()
		cb.call()
	, font_size, min_h)

func _btn_secondary(text: String, cb: Callable, selected: bool = false, font_size: int = 17, min_h: float = 44.0) -> Button:
	return DojoPanel3D.make_secondary_button(text, func():
		_play_click_sfx()
		cb.call()
	, selected, font_size, min_h)

func _btn_destructive(text: String, cb: Callable, font_size: int = 17, min_h: float = 44.0) -> Button:
	return DojoPanel3D.make_destructive_button(text, func():
		_play_click_sfx()
		cb.call()
	, font_size, min_h)

func _rebuild_all_panels(cal_ctrl: CalibrationController = null) -> void:
	_ensure_3d_panels()
	_refresh_desktop_strip_texts()
	var gf := _gf()
	var state := gf.current_state
	_last_built_state = state
	_last_built_pause_reason = gf.current_pause_reason
	_last_built_workout_mode = gf.workout_mode
	_last_built_recovery_preview = gf.is_tracking_recovery_preview()
	if cal_ctrl != null:
		_last_built_cal_step = cal_ctrl.current_step

	var in_round := (
		state == ZenoEnums.AppState.ROUND_INTRO
		or state == ZenoEnums.AppState.ROUND_PLAY
		or state == ZenoEnums.AppState.ROUND_OUTRO
	)
	var compact_hud := in_round or state == ZenoEnums.AppState.EXERCISE_PRACTICE or _last_built_recovery_preview
	var wrist_practice := state == ZenoEnums.AppState.EXERCISE_PRACTICE and gf.practice_exercise_id == ZenoEnums.ExerciseId.WRIST_TWIST
	if _round_quick_bar != null:
		_round_quick_bar.visible = in_round

	main_panel.visible = true
	bottom_cue_panel.visible = in_round or wrist_practice

	if compact_hud:
		main_panel.set_panel_dimensions(1.14, 0.16, Vector2i(1020, 144))
		main_panel.position = Vector3(0.0, 0.45, 0.0)
		bottom_cue_panel.position = Vector3(0.0, -0.45, 0.0)
		if bottom_cue_panel.visible:
			_build_bottom_cue_bar(26 if wrist_practice else 18)
	elif state == ZenoEnums.AppState.PAUSED:
		main_panel.set_panel_dimensions(0.96, 0.72, Vector2i(920, 690))
		main_panel.position = Vector3(-0.08, 0.0, 0.0)
	elif state == ZenoEnums.AppState.EXIT_CONFIRM:
		main_panel.set_panel_dimensions(0.84, 0.56, Vector2i(760, 506))
		main_panel.position = Vector3(-0.06, 0.0, 0.0)
	elif state == ZenoEnums.AppState.EXERCISE_PREVIEW:
		main_panel.set_panel_dimensions(1.38, 0.80, Vector2i(1180, 684))
		main_panel.position = Vector3.ZERO
	else:
		main_panel.set_panel_dimensions(1.38, 0.80, Vector2i(1180, 684))
		main_panel.position = Vector3(-0.20, 0.0, 0.0)

	_build_main_panel(state, cal_ctrl)

func _build_bottom_cue_bar(font_size: int) -> void:
	bottom_cue_panel.clear_content()
	var box := bottom_cue_panel.get_content_box()
	_live_bottom_cue_lbl = DojoPanel3D.make_label(
		ZenoI18n.pick("Stay within your comfortable seated range", "Tetap dalam jangkauan duduk yang nyaman"),
		font_size, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER
	)
	_live_bottom_cue_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_live_bottom_cue_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_live_bottom_cue_lbl)

func _build_header_bar(eyebrow: String, title: String, subtitle: String, show_back: bool, back_cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	if show_back:
		var back_btn := _btn_secondary(ZenoI18n.pick("<  Back", "<  Kembali"), back_cb, false, 17, 44.0)
		back_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		back_btn.custom_minimum_size = Vector2(132.0, 44.0)
		row.add_child(back_btn)
	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	title_col.add_child(DojoPanel3D.make_section_eyebrow(eyebrow))
	title_col.add_child(DojoPanel3D.make_label(title, 30, DojoPanel3D.COL_TEXT_MAIN))
	if not subtitle.is_empty():
		title_col.add_child(DojoPanel3D.make_label(subtitle, 16, DojoPanel3D.COL_TEXT_MUTED))
	row.add_child(title_col)
	return row

func _build_language_switcher_row(gf: GameFlowController) -> HBoxContainer:
	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 10)
	lang_row.add_child(_btn_secondary("English", func():
		gf.set_language(ZenoI18n.LANG_EN)
		_rebuild_all_panels()
	, not ZenoI18n.is_indonesian(), 16, 44.0))
	lang_row.add_child(_btn_secondary("Bahasa Indonesia", func():
		gf.set_language(ZenoI18n.LANG_ID)
		_rebuild_all_panels()
	, ZenoI18n.is_indonesian(), 16, 44.0))
	return lang_row

func _build_main_panel(state: int, cal_ctrl: CalibrationController) -> void:
	main_panel.clear_content()
	_live_title_lbl = null
	_live_sub_lbl = null
	_live_score_lbl = null
	_live_timer_lbl = null
	_live_progress = null
	_resume_btn = null
	var box := main_panel.get_content_box()
	var gf := _gf()

	match state:
		ZenoEnums.AppState.MAIN_MENU:
			# Single start screen: no separate welcome page. Setup (calibrate, recenter, language) lives here.
			var cols := HBoxContainer.new()
			cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cols.add_theme_constant_override("separation", 24)
			box.add_child(cols)

			var left_col := VBoxContainer.new()
			left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			left_col.add_theme_constant_override("separation", 12)
			left_col.add_child(DojoPanel3D.make_label("ZenoFit", 20, DojoPanel3D.COL_ACCENT_TEAL))
			left_col.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Time to move a little.", "Saatnya gerak sebentar."), 38, DojoPanel3D.COL_TEXT_MAIN))
			left_col.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Stay seated. Upper body only. A few minutes is enough.",
				"Tetap duduk. Cukup tubuh bagian atas. Beberapa menit saja."
			), 18, DojoPanel3D.COL_TEXT_MUTED))

			left_col.add_child(_build_today_stats(gf))

			var sp_l := Control.new()
			sp_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
			left_col.add_child(sp_l)

			if not gf.has_valid_calibration:
				left_col.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
					"First time? Calibrate so targets fit your arms and desk.",
					"Pertama kali? Kalibrasi dulu supaya target pas dengan lengan dan mejamu."
				), 15, DojoPanel3D.COL_ACCENT_TEAL))
			var setup_row := HBoxContainer.new()
			setup_row.add_theme_constant_override("separation", 10)
			setup_row.add_child(_btn_secondary(ZenoI18n.pick("Calibrate Reach", "Kalibrasi Jangkauan"), func(): gf.open_calibration(ZenoEnums.AppState.MAIN_MENU), not gf.has_valid_calibration, 16, 44.0))
			setup_row.add_child(_btn_secondary(ZenoI18n.pick("Recenter", "Pusatkan"), func(): request_recenter_view.emit(), false, 16, 44.0))
			for b in setup_row.get_children():
				(b as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			left_col.add_child(setup_row)
			var util_row := _build_language_switcher_row(gf)
			util_row.add_child(_btn_secondary(ZenoI18n.pick("Credits", "Kredit"), func(): gf.open_credits(), false, 16, 44.0))
			left_col.add_child(util_row)
			cols.add_child(left_col)

			var right_col := VBoxContainer.new()
			right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			right_col.add_theme_constant_override("separation", 12)
			right_col.add_child(_btn_primary(ZenoI18n.pick(
				"Quick Break\nA few easy moves",
				"Quick Break\nBeberapa gerakan ringan"
			), func(): gf.request_quick_break_from_menu(), 22, 96.0))

			var grid := GridContainer.new()
			grid.columns = 2
			grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
			grid.add_theme_constant_override("h_separation", 12)
			grid.add_theme_constant_override("v_separation", 12)
			var lib_btn := _btn_secondary(ZenoI18n.pick(
				"Exercise Library\nPick one move",
				"Daftar Latihan\nPilih satu gerakan"
			), func(): gf.request_exercise_library_from_menu(), false, 18, 92.0)
			var tut_btn := _btn_secondary(ZenoI18n.pick("Tutorial", "Panduan"), func(): gf.open_tutorial(), false, 18, 92.0)
			var set_btn := _btn_secondary(ZenoI18n.pick("Settings", "Pengaturan"), func(): gf.open_settings(ZenoEnums.AppState.MAIN_MENU), false, 18, 92.0)
			var ext_btn := _btn_destructive(ZenoI18n.pick("Exit", "Keluar"), func(): gf.request_exit_confirm(), 18, 92.0)
			for b in [lib_btn, tut_btn, set_btn, ext_btn]:
				b.size_flags_vertical = Control.SIZE_EXPAND_FILL
				grid.add_child(b)
			right_col.add_child(grid)
			cols.add_child(right_col)

		ZenoEnums.AppState.EXERCISE_SELECT:
			box.add_child(_build_header_bar(
				ZenoI18n.pick("EXERCISE LIBRARY", "DAFTAR LATIHAN"),
				ZenoI18n.pick("Choose your movement", "Pilih gerakanmu"),
				ZenoI18n.pick("All exercises are designed for comfortable seated motion.", "Semua latihan dirancang nyaman dilakukan sambil duduk."),
				true, func(): gf.return_to_main_menu()
			))

			var tabs := HBoxContainer.new()
			tabs.add_theme_constant_override("separation", 10)
			for cat in [ZenoEnums.ExerciseCategory.ALL, ZenoEnums.ExerciseCategory.ACTIVE, ZenoEnums.ExerciseCategory.MOBILITY, ZenoEnums.ExerciseCategory.POSTURE]:
				var is_sel: bool = (gf.filter_category == cat)
				tabs.add_child(_btn_secondary(ZenoEnums.get_category_name(cat), func():
					gf.filter_category = cat
					_rebuild_all_panels()
				, is_sel, 16, 40.0))
			box.add_child(tabs)

			var list := SessionDraw.sort_by_difficulty(SessionDraw.get_exercises_by_category(gf.filter_category))
			var is_compact := list.size() > 8
			var grid := GridContainer.new()
			grid.columns = 4 if list.size() >= 4 else maxi(1, list.size())
			grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
			grid.add_theme_constant_override("h_separation", 10 if is_compact else 12)
			grid.add_theme_constant_override("v_separation", 8 if is_compact else 12)
			for ex_id in list:
				var card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 12 if is_compact else 14, 8 if is_compact else 12)
				card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card.size_flags_vertical = Control.SIZE_EXPAND_FILL
				var cvb := VBoxContainer.new()
				cvb.add_theme_constant_override("separation", 3 if is_compact else 6)
				card.add_child(cvb)
				cvb.add_child(DojoPanel3D.make_pill_badge(ZenoEnums.get_exercise_area(ex_id)))
				var title_row := HBoxContainer.new()
				title_row.add_theme_constant_override("separation", 8)
				var title_lbl := DojoPanel3D.make_label(ZenoEnums.get_exercise_title(ex_id), 18 if is_compact else 21, DojoPanel3D.COL_TEXT_MAIN)
				title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				title_row.add_child(title_lbl)
				var diff_badge := DojoPanel3D.make_difficulty_badge(ZenoEnums.get_exercise_difficulty(ex_id), 12 if is_compact else 13)
				diff_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				title_row.add_child(diff_badge)
				cvb.add_child(title_row)
				var tag_lbl := DojoPanel3D.make_label(ZenoEnums.get_exercise_tagline(ex_id), 12 if is_compact else 14, DojoPanel3D.COL_TEXT_MUTED)
				tag_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
				cvb.add_child(tag_lbl)
				cvb.add_child(_btn_primary(ZenoI18n.pick("Preview", "Pratinjau"), func(): gf.open_exercise_preview(ex_id), 14 if is_compact else 16, 32.0 if is_compact else 40.0))
				grid.add_child(card)
			box.add_child(grid)

		ZenoEnums.AppState.EXERCISE_PREVIEW:
			var ex := gf.selected_exercise_id
			var diff_label := ZenoI18n.get_difficulty_name(gf.get_current_preset().tier)
			box.add_child(_build_header_bar(
				ZenoI18n.pick("EXERCISE PREVIEW", "PRATINJAU LATIHAN"),
				ZenoEnums.get_exercise_title(ex),
				"%s  •  %s" % [ZenoEnums.get_exercise_area(ex), diff_label],
				true, func(): gf.open_exercise_select(gf.filter_category)
			))

			var cols := HBoxContainer.new()
			cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cols.add_theme_constant_override("separation", 24)
			box.add_child(cols)

			# Left space intentionally frames the live 3D Zeno mascot demonstration
			var zeno_frame := DojoPanel3D.make_card_panel(Color(0.08, 0.12, 0.10, 0.42), DojoPanel3D.COL_CARD_BORDER, 16, 16)
			zeno_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var zvb := VBoxContainer.new()
			zeno_frame.add_child(zvb)
			zvb.add_child(DojoPanel3D.make_section_eyebrow(ZenoI18n.pick("MOVEMENT PREVIEW  •  LIVE COACH", "PRATINJAU GERAKAN  •  PELATIH")))
			var zsp := Control.new()
			zsp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			zvb.add_child(zsp)
			zvb.add_child(DojoPanel3D.make_pill_badge(ZenoI18n.pick("Move only within your comfortable range", "Bergeraklah dalam jangkauan nyamanmu")))
			cols.add_child(zeno_frame)

			# Right instructions & start controls
			var right_col := VBoxContainer.new()
			right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			right_col.add_theme_constant_override("separation", 10)
			right_col.add_child(DojoPanel3D.make_section_eyebrow(ZenoI18n.pick("HOW TO MOVE", "CARA BERGERAK")))
			var steps := ZenoEnums.get_exercise_preview_steps(ex)
			for i in range(steps.size()):
				var step_card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 14, 10)
				step_card.add_child(DojoPanel3D.make_label("0%d   %s" % [i + 1, steps[i]], 16, DojoPanel3D.COL_TEXT_MAIN))
				right_col.add_child(step_card)

			var meta_row := HBoxContainer.new()
			meta_row.add_theme_constant_override("separation", 10)
			meta_row.add_child(DojoPanel3D.make_metric_tile(
				ZenoI18n.pick("GOAL", "TARGET"),
				ZenoEnums.get_round_goal_label(ex, false),
				ZenoI18n.pick("%s  •  Standard / Endless", "%s  •  Standar / Endless") % ZenoEnums.get_input_label()
			))
			meta_row.add_child(DojoPanel3D.make_metric_tile(
				ZenoI18n.pick("COMFORT", "KENYAMANAN"),
				diff_label,
				ZenoI18n.pick("Reach %.0f%%", "Jangkauan %.0f%%") % (gf.get_current_preset().reach_factor_k * 100.0)
			))
			right_col.add_child(meta_row)

			var dumbbell_note := ZenoEnums.get_exercise_dumbbell_note(ex)
			if not dumbbell_note.is_empty():
				var note_card := DojoPanel3D.make_card_panel(Color(0.14, 0.22, 0.18, 0.85), DojoPanel3D.COL_ACCENT_TEAL, 12, 10)
				note_card.add_child(DojoPanel3D.make_label(dumbbell_note, 13, DojoPanel3D.COL_TEXT_MAIN))
				right_col.add_child(note_card)

			var sp_r := Control.new()
			sp_r.size_flags_vertical = Control.SIZE_EXPAND_FILL
			right_col.add_child(sp_r)
			var actions := HBoxContainer.new()
			actions.add_theme_constant_override("separation", 8)
			actions.add_child(_btn_secondary(ZenoI18n.pick("Practice", "Tutorial"), gf.replay_exercise_practice, false, 18, 56.0))
			var start_btn := _btn_primary(ZenoI18n.pick("Start Exercise  >", "Mulai Latihan  >"), func(): gf.open_mode_select_for_exercise(ex), 21, 56.0)
			start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(start_btn)
			right_col.add_child(actions)
			cols.add_child(right_col)

		ZenoEnums.AppState.MODE_SELECT:
			var mode_sub := ZenoI18n.pick(
				"Quick Break Mix  •  Balanced upper-body flow",
				"Campuran Quick Break  •  Gerakan tubuh atas seimbang"
			) if gf.is_quick_break_mode else (
				"%s  •  %s" % [ZenoEnums.get_exercise_title(gf.selected_exercise_id), ZenoEnums.get_exercise_area(gf.selected_exercise_id)]
			)
			box.add_child(_build_header_bar(
				ZenoI18n.pick("BEFORE YOU START", "SEBELUM MULAI"),
				ZenoI18n.pick("Choose Workout Mode", "Pilih Mode Latihan"),
				mode_sub,
				true, func(): gf.close_mode_select()
			))

			var mode_cols := HBoxContainer.new()
			mode_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
			mode_cols.add_theme_constant_override("separation", 20)
			box.add_child(mode_cols)

			# Left Card: Standard Workout (Scored & Goal-based)
			var std_card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 22, 20)
			std_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			std_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var svb := VBoxContainer.new()
			svb.add_theme_constant_override("separation", 12)
			std_card.add_child(svb)
			var std_badge := DojoPanel3D.make_pill_badge(ZenoI18n.pick("STANDARD  •  SCORED", "STANDAR  •  DENGAN SKOR"))
			std_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			svb.add_child(std_badge)
			svb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Standard Workout", "Latihan Standar"), 28, DojoPanel3D.COL_TEXT_MAIN))
			var std_goal := ZenoI18n.pick("5 Rounds", "5 Ronde") if gf.is_quick_break_mode else ZenoEnums.get_round_goal_label(gf.selected_exercise_id, false)
			var std_desc := ZenoI18n.pick(
				"Structured 5-round active break. Score, combo streak, accuracy rank, and Personal Best are recorded.",
				"Sesi terstruktur 5 ronde seimbang. Skor, kombo, peringkat akurasi, dan Rekor Terbaik dihitung penuh."
			) if gf.is_quick_break_mode else (
				ZenoI18n.pick(
					"Complete the target goal (%s). Score, combo streak, accuracy rank, and Personal Best are recorded.",
					"Selesaikan target latihan (%s). Skor, kombo, peringkat akurasi, dan Rekor Terbaik dihitung penuh."
				) % std_goal
			)
			svb.add_child(DojoPanel3D.make_label(std_desc, 17, DojoPanel3D.COL_TEXT_MUTED))
			svb.add_child(DojoPanel3D.make_metric_tile(
				ZenoI18n.pick("SESSION TARGET", "TARGET SESI"),
				std_goal,
				ZenoI18n.pick("Score & Personal Best ON", "Skor & Rekor Terbaik AKTIF")
			))
			var sp_std := Control.new()
			sp_std.size_flags_vertical = Control.SIZE_EXPAND_FILL
			svb.add_child(sp_std)
			svb.add_child(_btn_primary(
				ZenoI18n.pick("Start Standard  >", "Mulai Latihan Standar  >"),
				func(): gf.start_selected_workout(ZenoEnums.WorkoutMode.STANDARD),
				20, 56.0
			))
			mode_cols.add_child(std_card)

			# Right Card: Endless Workout (Runs until paused, zero score counted)
			var end_card := DojoPanel3D.make_card_panel(Color(0.10, 0.17, 0.15, 0.88), DojoPanel3D.COL_ACCENT_TEAL, 22, 20)
			end_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			end_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var evb := VBoxContainer.new()
			evb.add_theme_constant_override("separation", 12)
			end_card.add_child(evb)
			var end_badge := DojoPanel3D.make_pill_badge(ZenoI18n.pick("ENDLESS  •  NO SCORE", "ENDLESS  •  TANPA SKOR"))
			end_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			evb.add_child(end_badge)
			evb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Endless Workout", "Latihan Endless"), 28, DojoPanel3D.COL_TEXT_MAIN))
			evb.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Workout keeps running continuously until you pause. Zero score, rank, or Personal Best will be counted.",
				"Latihan tetap berjalan terus sampai kamu jeda (pause). Tidak akan terhitung skor atau peringkat apa pun."
			), 17, DojoPanel3D.COL_TEXT_MUTED))
			evb.add_child(DojoPanel3D.make_metric_tile(
				ZenoI18n.pick("DURATION & SCORING", "DURASI & SKOR"),
				ZenoI18n.pick("Until Paused", "Sampai Dijeda"),
				ZenoI18n.pick("No score counted", "Tanpa perhitungan skor")
			))
			var sp_end := Control.new()
			sp_end.size_flags_vertical = Control.SIZE_EXPAND_FILL
			evb.add_child(sp_end)
			evb.add_child(_btn_secondary(
				ZenoI18n.pick("Start Endless  >", "Mulai Latihan Endless  >"),
				func(): gf.start_selected_workout(ZenoEnums.WorkoutMode.ENDLESS),
				true, 20, 56.0
			))
			mode_cols.add_child(end_card)

		ZenoEnums.AppState.CALIBRATION:
			var step_idx := cal_ctrl.get_step_index() if cal_ctrl != null else 1
			var step_title := cal_ctrl.get_step_title() if cal_ctrl != null else ZenoI18n.pick("Seated Posture", "Postur Duduk")
			var step_inst := cal_ctrl.get_step_instruction() if cal_ctrl != null else ZenoI18n.pick("Sit comfortably upright.", "Duduk tegak dengan nyaman.")
			box.add_child(_build_header_bar(
				ZenoI18n.pick("COMFORT CALIBRATION  •  STEP %d OF 3", "KALIBRASI NYAMAN  •  LANGKAH %d DARI 3") % step_idx,
				step_title,
				ZenoI18n.pick(
					"Reach only where comfortable. Stop anytime if anything feels strained.",
					"Jangkau sebatas nyamanmu. Berhenti kapan saja jika terasa tegang."
				),
				true, func(): gf.return_to_main_menu()
			))
			box.add_child(DojoPanel3D.make_progress_bar(float(step_idx) / 3.0))

			var card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 24, 24)
			card.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_live_title_lbl = DojoPanel3D.make_label(step_inst, 24, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
			_live_title_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_live_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			card.add_child(_live_title_lbl)
			box.add_child(card)

			var act_row := HBoxContainer.new()
			act_row.add_theme_constant_override("separation", 12)
			act_row.add_child(_btn_secondary(ZenoI18n.pick("Skip Step", "Lewati"), func(): request_skip_calibration_step.emit(), false, 18, 54.0))
			act_row.add_child(_btn_primary(ZenoI18n.pick("Confirm Step", "Konfirmasi"), func(): request_confirm_calibration_step.emit(), 20, 54.0))
			box.add_child(act_row)

		ZenoEnums.AppState.EXERCISE_PRACTICE:
			var practice_row := HBoxContainer.new()
			practice_row.add_theme_constant_override("separation", 12)
			box.add_child(practice_row)
			var practice_title := DojoPanel3D.make_label(
				ZenoI18n.pick("%s Practice", "Tutorial %s") % ZenoEnums.get_exercise_title(gf.practice_exercise_id), 26, DojoPanel3D.COL_TEXT_MAIN
			)
			practice_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			practice_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			practice_row.add_child(practice_title)
			var practice_pause := _btn_secondary(ZenoI18n.pick("Pause", "Jeda"), func(): gf.pause_session(ZenoEnums.PauseReason.MANUAL))
			practice_pause.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			practice_row.add_child(practice_pause)
			var leave_label := ZenoI18n.pick("Back", "Kembali") if gf.practice_from_preview else ZenoI18n.pick("Skip", "Lewati")
			var practice_leave := _btn_secondary(leave_label, gf.leave_exercise_practice)
			practice_leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			practice_row.add_child(practice_leave)
			if gf.practice_exercise_id == ZenoEnums.ExerciseId.WRIST_TWIST:
				practice_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
			else:
				_live_sub_lbl = DojoPanel3D.make_label("", 23, DojoPanel3D.COL_ACCENT_TEAL)
				_live_sub_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
				_live_sub_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				box.add_child(_live_sub_lbl)

		ZenoEnums.AppState.ROUND_INTRO, ZenoEnums.AppState.ROUND_PLAY, ZenoEnums.AppState.ROUND_OUTRO:
			var ex := gf.get_current_exercise_id()
			var top_row := HBoxContainer.new()
			top_row.add_theme_constant_override("separation", 16)
			box.add_child(top_row)

			var info_col := VBoxContainer.new()
			info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_col.add_theme_constant_override("separation", 2)
			_live_title_lbl = DojoPanel3D.make_label(ZenoEnums.get_exercise_title(ex), 26, DojoPanel3D.COL_TEXT_MAIN)
			_live_title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			_live_sub_lbl = DojoPanel3D.make_label(ZenoEnums.get_exercise_area(ex), 15, DojoPanel3D.COL_ACCENT_TEAL)
			_live_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			info_col.add_child(_live_title_lbl)
			info_col.add_child(_live_sub_lbl)
			top_row.add_child(info_col)

			var init_score_txt := ZenoI18n.pick("ENDLESS  •  NO SCORE", "ENDLESS  •  TANPA SKOR") if gf.is_endless_mode() else ZenoI18n.pick("SCORE  0", "SKOR  0")
			var init_score_col := DojoPanel3D.COL_ACCENT_TEAL if gf.is_endless_mode() else DojoPanel3D.COL_TEXT_MAIN
			_live_score_lbl = DojoPanel3D.make_label(init_score_txt, 20 if gf.is_endless_mode() else 24, init_score_col, HORIZONTAL_ALIGNMENT_CENTER)
			_live_score_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			_live_score_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_live_score_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_live_score_lbl.custom_minimum_size = Vector2(240.0, 0.0)
			top_row.add_child(_live_score_lbl)

			_live_timer_lbl = DojoPanel3D.make_label("00:30", 28, DojoPanel3D.COL_PRIMARY, HORIZONTAL_ALIGNMENT_RIGHT)
			_live_timer_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			_live_timer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_live_timer_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
			_live_timer_lbl.custom_minimum_size = Vector2(115.0, 0.0)
			top_row.add_child(_live_timer_lbl)

			var pause_txt := ZenoI18n.pick("Pause: A/B", "Jeda: A/B")
			var pause_btn := _btn_secondary(pause_txt, func(): gf.pause_session(ZenoEnums.PauseReason.MANUAL), false, 16, 44.0)
			pause_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
			pause_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pause_btn.custom_minimum_size = Vector2(110.0, 44.0)
			top_row.add_child(pause_btn)

			_live_progress = DojoPanel3D.make_progress_bar(0.0, DojoPanel3D.COL_PRIMARY, 10.0)
			box.add_child(_live_progress)

		ZenoEnums.AppState.PAUSED:
			if gf.is_tracking_recovery_preview():
				_live_title_lbl = DojoPanel3D.make_label("", 27, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
				box.add_child(_live_title_lbl)
				box.add_child(DojoPanel3D.make_label(
					ZenoI18n.pick("Find your target before moving.", "Lihat target sebelum bergerak."),
					21, DojoPanel3D.COL_ACCENT_TEAL, HORIZONTAL_ALIGNMENT_CENTER
				))
				return
			if gf.state_before_pause == ZenoEnums.AppState.EXERCISE_PRACTICE:
				box.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Practice paused", "Tutorial dijeda"), 25, DojoPanel3D.COL_ACCENT_TEAL, HORIZONTAL_ALIGNMENT_CENTER))
				_live_title_lbl = DojoPanel3D.make_label("", 36, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
				box.add_child(_live_title_lbl)
				_live_sub_lbl = DojoPanel3D.make_label(
					ZenoI18n.get_pause_message(gf.current_pause_reason), 18, DojoPanel3D.COL_TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER
				)
				box.add_child(_live_sub_lbl)
				_resume_btn = _btn_primary(ZenoI18n.pick("Resume Practice", "Lanjutkan Tutorial"), gf.request_resume_with_countdown, 21, 60.0)
				_resume_btn.disabled = gf.missing_controllers != ZenoEnums.MissingControllers.NONE
				box.add_child(_resume_btn)
				var cancel_label := ZenoI18n.pick("Back to Preview", "Kembali ke Pratinjau") if gf.practice_from_preview else ZenoI18n.pick("Main Menu", "Menu Utama")
				box.add_child(_btn_secondary(cancel_label, gf.cancel_paused_exercise_practice))
				return
			var endless_paused := gf.is_endless_mode()
			var badge_center := CenterContainer.new()
			badge_center.add_child(DojoPanel3D.make_pill_badge(
				ZenoI18n.pick("ENDLESS PAUSED", "ENDLESS DIJEDA") if endless_paused else ZenoI18n.pick("SESSION PAUSED", "SESI DIJEDA")
			))
			box.add_child(badge_center)

			_live_title_lbl = DojoPanel3D.make_label(ZenoI18n.pick("Take your time.", "Santai saja."), 36, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER)
			box.add_child(_live_title_lbl)

			var sub_msg := ZenoI18n.get_pause_message(gf.current_pause_reason) if gf.current_pause_reason != ZenoEnums.PauseReason.NONE else gf.pause_message
			if sub_msg.is_empty():
				sub_msg = ZenoI18n.get_pause_message(ZenoEnums.PauseReason.MANUAL)
			_live_sub_lbl = DojoPanel3D.make_label(sub_msg, 17, DojoPanel3D.COL_TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
			box.add_child(_live_sub_lbl)

			var ex := gf.get_current_exercise_id()
			var round_sub := ""
			if gf.is_quick_break_mode:
				round_sub = (
					ZenoI18n.pick("Endless Mix  •  Round %d", "Campuran Endless  •  Ronde %d") % (gf.current_round_index + 1)
				) if endless_paused else (
					ZenoI18n.pick("Round %d of %d", "Ronde %d dari %d") % [gf.current_round_index + 1, maxi(1, gf.session_lineup.size())]
				)
			else:
				round_sub = ZenoEnums.get_exercise_area(ex)
			var metrics := HBoxContainer.new()
			metrics.add_theme_constant_override("separation", 12)
			metrics.add_child(DojoPanel3D.make_metric_tile(ZenoI18n.pick("EXERCISE", "LATIHAN"), ZenoEnums.get_exercise_title(ex), round_sub))
			if endless_paused:
				var rep_sub := (
					ZenoI18n.pick("%d reps  •  %s", "%d rep  •  %s") % [_round_mechanic.reps_done, ZenoEnums.get_input_label()]
				) if (_round_mechanic != null and _round_mechanic.reps_done > 0) else ZenoEnums.get_input_label()
				metrics.add_child(DojoPanel3D.make_metric_tile(ZenoI18n.pick("TIME ACTIVE", "DURASI AKTIF"), _format_mm_ss(gf.session_elapsed_s), rep_sub))
				metrics.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("SCORE", "SKOR"),
					ZenoI18n.pick("No Score", "Tanpa Skor"),
					ZenoI18n.pick("Endless mode", "Mode Endless")
				))
			else:
				if _round_mechanic != null and _round_mechanic.is_rep_based():
					var rp := _round_mechanic.get_rep_progress()
					metrics.add_child(DojoPanel3D.make_metric_tile(ZenoI18n.pick("REPS DONE", "REPETISI"), "%d / %d" % [rp.x, rp.y], ZenoEnums.get_input_label()))
				else:
					metrics.add_child(DojoPanel3D.make_metric_tile(ZenoI18n.pick("TIME LEFT", "SISA WAKTU"), _format_mm_ss(gf.round_timer_s), ZenoEnums.get_input_label()))
				metrics.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("CURRENT SCORE", "SKOR SAAT INI"),
					"%d" % gf.round_tracker.combo_total_score,
					ZenoI18n.pick("%d hits  •  %dx streak", "%d hit  •  %dx kombo") % [gf.round_tracker.hits, gf.round_tracker.streak]
				))
			box.add_child(metrics)

			var resume_h := 52.0 if endless_paused else 60.0
			var grid_h := 46.0 if endless_paused else 50.0
			_resume_btn = _btn_primary(ZenoI18n.pick("Resume Workout", "Lanjutkan Latihan"), gf.request_resume_with_countdown, 20 if endless_paused else 21, resume_h)
			_resume_btn.disabled = gf.missing_controllers != ZenoEnums.MissingControllers.NONE
			box.add_child(_resume_btn)

			if endless_paused:
				box.add_child(_btn_secondary(
					ZenoI18n.pick("Finish Endless Workout", "Akhiri Latihan Endless"),
					func(): gf.finish_session_to_results(),
					true, 18, 46.0
				))

			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 12)
			grid.add_theme_constant_override("v_separation", 10 if endless_paused else 12)
			grid.add_child(_btn_secondary(ZenoI18n.pick("Restart Exercise", "Ulangi Latihan"), func(): gf.begin_session(), false, 18, grid_h))
			grid.add_child(_btn_secondary(ZenoI18n.pick("Settings", "Pengaturan"), func(): gf.open_settings(ZenoEnums.AppState.PAUSED), false, 18, grid_h))
			grid.add_child(_btn_secondary(ZenoI18n.pick("Recenter View", "Pusatkan Ulang"), func(): request_recenter_view.emit(), false, 18, grid_h))
			grid.add_child(_btn_secondary(ZenoI18n.pick("Main Menu", "Menu Utama"), func(): gf.return_to_main_menu(), false, 18, grid_h))
			box.add_child(grid)

			var psp := Control.new()
			psp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			box.add_child(psp)
			box.add_child(_btn_destructive(ZenoI18n.pick("Exit Experience", "Keluar"), func(): gf.request_exit_confirm(), 18, 44.0 if endless_paused else 48.0))

		ZenoEnums.AppState.RESULTS:
			var done_target := ZenoI18n.pick("your Quick Break mix", "sesi Quick Break") if gf.is_quick_break_mode else ZenoEnums.get_exercise_title(gf.selected_exercise_id)
			if gf.is_endless_mode():
				box.add_child(DojoPanel3D.make_section_eyebrow(ZenoI18n.pick("ENDLESS SESSION ENDED", "LATIHAN ENDLESS SELESAI")))
				box.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Nice breather.", "Latihan selesai."), 38, DojoPanel3D.COL_TEXT_MAIN))
				box.add_child(DojoPanel3D.make_label(
					ZenoI18n.pick("You finished Endless %s.", "Kamu mengakhiri sesi Endless %s.") % done_target,
					18, DojoPanel3D.COL_TEXT_MUTED
				))
				var metrics_endless := HBoxContainer.new()
				metrics_endless.add_theme_constant_override("separation", 14)
				metrics_endless.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("SCORE", "SKOR"),
					ZenoI18n.pick("No Score", "Tanpa Skor"),
					ZenoI18n.pick("Not counted in Endless", "Tidak dihitung di Endless")
				))
				metrics_endless.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("SESSION TIME", "DURASI SESI"),
					_format_mm_ss(gf.session_elapsed_s),
					ZenoI18n.pick("%s Mode", "Mode %s") % ZenoEnums.get_input_label()
				))
				metrics_endless.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("WORKOUT MODE", "MODE LATIHAN"),
					"Endless",
					ZenoI18n.pick("Unranked free flow", "Latihan bebas tanpa peringkat")
				))
				box.add_child(metrics_endless)
			else:
				box.add_child(DojoPanel3D.make_section_eyebrow(ZenoI18n.pick("SESSION COMPLETE", "SESI SELESAI")))
				var pb_tag := ZenoI18n.pick("  •  New Personal Best!", "  •  Rekor Baru!") if gf.is_new_personal_best else ""
				box.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Nice work.%s", "Kerja bagus.%s") % pb_tag, 38, DojoPanel3D.COL_TEXT_MAIN))
				box.add_child(DojoPanel3D.make_label(
					ZenoI18n.pick("You completed %s.", "Kamu menyelesaikan %s.") % done_target,
					18, DojoPanel3D.COL_TEXT_MUTED
				))

				var metrics := HBoxContainer.new()
				metrics.add_theme_constant_override("separation", 14)
				metrics.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("SCORE", "SKOR"),
					"%d" % gf.session_score,
					ZenoI18n.pick("Best: %d", "Terbaik: %d") % gf.personal_best_score
				))
				metrics.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("SESSION TIME", "DURASI SESI"),
					_format_mm_ss(gf.session_elapsed_s),
					ZenoI18n.pick("%s Mode", "Mode %s") % ZenoEnums.get_input_label()
				))
				metrics.add_child(DojoPanel3D.make_metric_tile(
					ZenoI18n.pick("ACCURACY & RANK", "AKURASI & PERINGKAT"),
					"%.0f%%  (%s)" % [gf.round_tracker.get_accuracy_percent(), gf.last_session_rank],
					ZenoI18n.pick("%d hits  •  %d max streak", "%d hit  •  kombo maks %d") % [gf.round_tracker.hits, gf.round_tracker.max_streak]
				))
				box.add_child(metrics)

			var loc_areas := gf.get_localized_covered_areas()
			var areas_str := ", ".join(loc_areas) if not loc_areas.is_empty() else ZenoI18n.pick("Upper Body", "Tubuh Bagian Atas")
			box.add_child(DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 16, 12))
			box.get_child(box.get_child_count() - 1).add_child(DojoPanel3D.make_label(
				ZenoI18n.pick("Areas moved: %s", "Area terlatih: %s") % areas_str,
				17, DojoPanel3D.COL_ACCENT_TEAL
			))

			var sp := Control.new()
			sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			box.add_child(sp)

			var btn_row := HBoxContainer.new()
			btn_row.add_theme_constant_override("separation", 12)
			btn_row.add_child(_btn_secondary(ZenoI18n.pick("Repeat", "Ulangi"), func(): gf.begin_session(), false, 18, 52.0))
			btn_row.add_child(_btn_secondary(ZenoI18n.pick("Choose Another", "Pilih Lainnya"), func(): gf.open_exercise_select(gf.filter_category), false, 18, 52.0))
			btn_row.add_child(_btn_primary(ZenoI18n.pick("Main Menu", "Menu Utama"), func(): gf.return_to_main_menu(), 18, 52.0))
			box.add_child(btn_row)

		ZenoEnums.AppState.SETTINGS:
			box.add_child(_build_header_bar(
				ZenoI18n.pick("CUSTOMIZE", "SESUAIKAN"),
				ZenoI18n.pick("Settings & Comfort", "Pengaturan & Kenyamanan"),
				ZenoI18n.pick(
					"Tune ZenoFit to your chair, language, input preference, and display.",
					"Atur ZenoFit sesuai kursi, bahasa, mode input, dan tampilan."
				),
				true, func(): gf.close_settings()
			))
			var cols := HBoxContainer.new()
			cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cols.add_theme_constant_override("separation", 18)
			box.add_child(cols)

			# Left sidebar tabs (Page 08)
			var sidebar := VBoxContainer.new()
			sidebar.custom_minimum_size = Vector2(230.0, 0.0)
			sidebar.add_theme_constant_override("separation", 10)
			var tab_names := [
				ZenoI18n.pick("Comfort", "Kenyamanan"),
				ZenoI18n.pick("Input & Haptics", "Input & Getar"),
				ZenoI18n.pick("Audio", "Audio"),
				ZenoI18n.pick("Language & HUD", "Bahasa & HUD")
			]
			for i in range(tab_names.size()):
				sidebar.add_child(_btn_secondary(tab_names[i], func():
					_settings_tab = i
					_rebuild_all_panels()
				, _settings_tab == i, 17, 48.0))
			cols.add_child(sidebar)

			# Right category detail card
			var detail := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 22, 18)
			detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var dvb := VBoxContainer.new()
			dvb.add_theme_constant_override("separation", 10)
			detail.add_child(dvb)
			_populate_settings_tab(dvb)
			cols.add_child(detail)

		ZenoEnums.AppState.TUTORIAL:
			box.add_child(_build_header_bar(
				ZenoI18n.pick("LEARN", "PANDUAN"),
				ZenoI18n.pick("Learn the Controls", "Pelajari Kontrol"),
				ZenoI18n.pick("Step %d of 3", "Langkah %d dari 3") % (gf.tutorial_step + 1),
				true, func(): gf.return_to_main_menu()
			))
			var tut_titles := [
				ZenoI18n.pick("Point & Select", "Arahkan & Pilih"),
				ZenoI18n.pick("Move Within Comfort", "Bergerak Sesuai Nyamanmu"),
				ZenoI18n.pick("Pause Anytime", "Jeda Kapan Saja")
			]
			var tut_bodies := [
				ZenoI18n.pick(
					"Aim your controller ray at any panel button and press trigger to confirm. During active workouts, rays turn off automatically so every hit requires real movement.",
					"Arahkan sinar kontroler ke tombol panel lalu tekan pelatuk untuk memilih. Saat latihan berjalan, sinar otomatis padam agar gerak tetap aktif."
				),
				ZenoI18n.pick(
					"Targets always stay inside your calibrated reach envelope (<= 85%). Keep your shoulders relaxed and break boards or trace rings smoothly at your own pace.",
					"Target selalu berada di dalam batas jangkauan kalibrasimu (<= 85%). Rilekskan bahu dan ikuti target dengan ritme nyamanmu."
				),
				ZenoI18n.pick(
					"Press A, B, X or Y (or the menu button) on either controller anytime. Resting both hands in your lap for 2 seconds also pauses.",
					"Tekan A, B, X, atau Y (atau tombol menu) di kontroler mana saja kapan saja. Menaruh kedua tangan di pangkuan 2 detik juga menjeda."
				)
			]
			var card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 26, 24)
			card.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var cvb := VBoxContainer.new()
			cvb.add_theme_constant_override("separation", 12)
			card.add_child(cvb)
			cvb.add_child(DojoPanel3D.make_pill_badge(ZenoI18n.pick("0%d  •  GUIDE", "0%d  •  PANDUAN") % (gf.tutorial_step + 1)))
			cvb.add_child(DojoPanel3D.make_label(tut_titles[gf.tutorial_step], 30, DojoPanel3D.COL_TEXT_MAIN))
			cvb.add_child(DojoPanel3D.make_label(tut_bodies[gf.tutorial_step], 19, DojoPanel3D.COL_TEXT_MUTED))
			box.add_child(card)

			var nav_row := HBoxContainer.new()
			nav_row.add_theme_constant_override("separation", 12)
			nav_row.add_child(_btn_secondary(ZenoI18n.pick("Previous", "Sebelumnya"), func():
				gf.tutorial_step = maxi(0, gf.tutorial_step - 1)
				_rebuild_all_panels()
			, false, 18, 50.0))
			if gf.tutorial_step < 2:
				nav_row.add_child(_btn_primary(ZenoI18n.pick("Next  >", "Lanjut  >"), func():
					gf.tutorial_step = mini(2, gf.tutorial_step + 1)
					_rebuild_all_panels()
				, 18, 50.0))
			else:
				nav_row.add_child(_btn_primary(ZenoI18n.pick("Done", "Selesai"), func(): gf.return_to_main_menu(), 18, 50.0))
			box.add_child(nav_row)

		ZenoEnums.AppState.CREDITS:
			box.add_child(_build_header_bar(
				ZenoI18n.pick("ATTRIBUTION", "ATRIBUSI"),
				ZenoI18n.pick("Credits & Safety", "Kredit & Keamanan"),
				ZenoI18n.pick("ZenoFit Seated Active-Break XR Application", "Aplikasi XR Istirahat Aktif Duduk ZenoFit"),
				true, func(): gf.return_to_main_menu()
			))
			box.add_child(_build_credits_body())

		ZenoEnums.AppState.WEIGHT_INPUT:
			_build_weight_input(box, gf)

		ZenoEnums.AppState.EXIT_CONFIRM:
			var exit_badge := CenterContainer.new()
			exit_badge.add_child(DojoPanel3D.make_pill_badge(ZenoI18n.pick("EXIT ZENOFIT", "KELUAR ZENOFIT")))
			box.add_child(exit_badge)
			box.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Leave your current session?", "Keluar dari sesi saat ini?"), 34, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER))
			box.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Your saved comfort settings and completed session records remain safe.",
				"Pengaturan kenyamanan dan riwayat latihanmu tetap tersimpan aman."
			), 17, DojoPanel3D.COL_TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
			var sp := Control.new()
			sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			box.add_child(sp)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 14)
			row.add_child(_btn_secondary(ZenoI18n.pick("Stay in Dojo", "Tetap di Dojo"), func(): gf.return_to_main_menu(), false, 19, 54.0))
			row.add_child(_btn_destructive(ZenoI18n.pick("Exit Experience", "Keluar"), func(): gf.confirm_quit_application(), 19, 54.0))
			box.add_child(row)

## Main Menu "Today" block: finished sessions, minutes moved, estimated kcal (stacked vertically).
func _build_today_stats(gf: GameFlowController) -> PanelContainer:
	var today := gf.get_today_activity()
	var card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 14, 8)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)
	vb.add_child(DojoPanel3D.make_section_eyebrow(ZenoI18n.pick("TODAY", "HARI INI")))
	var rows := [
		[ZenoI18n.pick("Sessions finished", "Sesi selesai"), "%d" % int(today["sessions"])],
		[ZenoI18n.pick("Minutes moved", "Menit bergerak"), "%d min" % int(today["minutes"])],
		[ZenoI18n.pick("Est. calories burned", "Perkiraan kalori terbakar"), "≈ %d kcal" % int(today["kcal"])],
	]
	for r in rows:
		var hb := HBoxContainer.new()
		var name_lbl := DojoPanel3D.make_label(String(r[0]), 16, DojoPanel3D.COL_TEXT_MUTED)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(name_lbl)
		var val_lbl := DojoPanel3D.make_label(String(r[1]), 18, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_RIGHT)
		val_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		hb.add_child(val_lbl)
		vb.add_child(hb)
	return card

## Number-only body weight keypad (shown once before the first Quick Break / Library visit,
## and from Settings -> Comfort). VR pointer is click-only, so every key is a big button.
func _build_weight_input(box: VBoxContainer, gf: GameFlowController) -> void:
	box.add_child(_build_header_bar(
		ZenoI18n.pick("BEFORE YOU START", "SEBELUM MULAI"),
		ZenoI18n.pick("What's your body weight?", "Berapa berat badanmu?"),
		ZenoI18n.pick("Used only to estimate calories burned. Stays on this headset.", "Hanya untuk memperkirakan kalori terbakar. Tersimpan di headset ini saja."),
		true, func(): gf.cancel_weight_input()
	))
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	cols.add_child(left)
	var display := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_ACCENT_TEAL if not gf.weight_input_error else Color(0.95, 0.52, 0.42), 20, 18)
	var shown := gf.weight_input_buffer if not gf.weight_input_buffer.is_empty() else "--"
	display.add_child(DojoPanel3D.make_label("%s kg" % shown, 64, DojoPanel3D.COL_TEXT_MAIN, HORIZONTAL_ALIGNMENT_CENTER))
	left.add_child(display)
	if gf.weight_input_error:
		left.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
			"Enter a weight from %d to %d kg." % [GameFlowController.BODY_WEIGHT_MIN_KG, GameFlowController.BODY_WEIGHT_MAX_KG],
			"Masukkan berat %d sampai %d kg." % [GameFlowController.BODY_WEIGHT_MIN_KG, GameFlowController.BODY_WEIGHT_MAX_KG]
		), 17, Color(0.95, 0.52, 0.42), HORIZONTAL_ALIGNMENT_CENTER))
	else:
		left.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
			"Numbers only, %d-%d kg. You can change it later in Settings." % [GameFlowController.BODY_WEIGHT_MIN_KG, GameFlowController.BODY_WEIGHT_MAX_KG],
			"Angka saja, %d-%d kg. Bisa diubah nanti di Pengaturan." % [GameFlowController.BODY_WEIGHT_MIN_KG, GameFlowController.BODY_WEIGHT_MAX_KG]
		), 16, DojoPanel3D.COL_TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var lsp := Control.new()
	lsp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(lsp)
	left.add_child(_btn_primary(ZenoI18n.pick("Save and continue", "Simpan dan lanjut"), func():
		if not gf.confirm_weight_input():
			_rebuild_all_panels() # stay here and show the range hint
	, 20, 60.0))

	var pad := GridContainer.new()
	pad.columns = 3
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("h_separation", 10)
	pad.add_theme_constant_override("v_separation", 10)
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "DEL", "0", "CLR"]:
		var k: String = key
		var label := k
		if k == "DEL":
			label = ZenoI18n.pick("Delete", "Hapus")
		elif k == "CLR":
			label = ZenoI18n.pick("Clear", "Kosongkan")
		var b := _btn_secondary(label, func():
			if k == "DEL":
				gf.weight_input_backspace()
			elif k == "CLR":
				gf.weight_input_buffer = ""
				gf.weight_input_error = false
			else:
				gf.weight_input_press_digit(int(k))
			_rebuild_all_panels()
		, false, 30 if k.is_valid_int() else 20, 70.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pad.add_child(b)
	cols.add_child(pad)

## Desktop keyboard on the weight keypad: 0-9, Backspace, Enter. Returns true when handled.
func handle_weight_key(keycode: int) -> bool:
	var gf := _gf()
	if keycode >= KEY_0 and keycode <= KEY_9:
		gf.weight_input_press_digit(keycode - KEY_0)
	elif keycode >= KEY_KP_0 and keycode <= KEY_KP_9:
		gf.weight_input_press_digit(keycode - KEY_KP_0)
	elif keycode == KEY_BACKSPACE:
		gf.weight_input_backspace()
	elif keycode == KEY_ENTER or keycode == KEY_KP_ENTER:
		if gf.confirm_weight_input():
			return true # the state change already rebuilt the panels
	else:
		return false
	_rebuild_all_panels()
	return true

func _populate_settings_tab(dvb: VBoxContainer) -> void:
	var gf := _gf()
	match _settings_tab:
		0: # Comfort
			var preset := gf.get_current_preset()
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Comfort & Reach", "Kenyamanan & Jangkauan"), 24, DojoPanel3D.COL_TEXT_MAIN))
			dvb.add_child(_btn_secondary(ZenoI18n.pick(
				"Difficulty: %s (%.0f%% reach)",
				"Tingkat Kesulitan: %s (jangkauan %.0f%%)"
			) % [ZenoI18n.get_difficulty_name(preset.tier), preset.reach_factor_k * 100.0], func():
				var curr := int(gf.settings.get("difficulty", ZenoEnums.DifficultyTier.STANDARD))
				gf.settings["difficulty"] = (curr + 1) % 3
				_save().save_settings(gf.settings)
				_rebuild_all_panels()
			, false, 17, 44.0))
			var h_idx := gf.profile.get_effective_hand_mode(int(gf.settings.get("hand_mode", 0)))
			var h_names := [
				ZenoI18n.get_hand_mode_name(ZenoEnums.HandMode.BOTH_HANDS),
				ZenoI18n.get_hand_mode_name(ZenoEnums.HandMode.LEFT_ONLY),
				ZenoI18n.get_hand_mode_name(ZenoEnums.HandMode.RIGHT_ONLY)
			]
			dvb.add_child(_btn_secondary(ZenoI18n.pick("Active Hands: %s", "Tangan Aktif: %s") % h_names[clampi(h_idx, 0, 2)], func():
				var curr := int(gf.settings.get("hand_mode", ZenoEnums.HandMode.BOTH_HANDS))
				gf.settings["hand_mode"] = (curr + 1) % 3
				_save().save_settings(gf.settings)
				_rebuild_all_panels()
			, false, 17, 44.0))

			var t_off := gf.get_target_distance_offset_m()
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Target Distance Offset: %+.2f m  (-0.10 to +0.25 m)",
				"Jarak Target: %+.2f m  (-0.10 s/d +0.25 m)"
			) % t_off, 16, DojoPanel3D.COL_TEXT_MAIN))
			var td_row := HBoxContainer.new()
			td_row.add_theme_constant_override("separation", 10)
			td_row.add_child(_btn_secondary(ZenoI18n.pick("Closer  -", "Lebih Dekat  -"), func():
				gf.adjust_target_distance_offset(-0.05)
				_rebuild_all_panels()
			, false, 16, 42.0))
			# Reset is a plain action: greyed out (not highlighted) when already at the default 0.00 m.
			var td_reset := _btn_secondary("Reset", func():
				gf.adjust_target_distance_offset(-gf.get_target_distance_offset_m())
				_rebuild_all_panels()
			, false, 16, 42.0)
			if absf(t_off) < 0.005:
				td_reset.disabled = true
				td_reset.modulate.a = 0.45
			td_row.add_child(td_reset)
			td_row.add_child(_btn_secondary(ZenoI18n.pick("Farther  +", "Lebih Jauh  +"), func():
				gf.adjust_target_distance_offset(0.05)
				_rebuild_all_panels()
			, false, 16, 42.0))
			dvb.add_child(td_row)

			var w_row := HBoxContainer.new()
			w_row.add_theme_constant_override("separation", 10)
			var w_txt := ("%d kg" % int(gf.get_body_weight_kg())) if gf.has_body_weight() else ZenoI18n.pick("not set", "belum diisi")
			var w_lbl := DojoPanel3D.make_label(ZenoI18n.pick("Body Weight (for calories): %s", "Berat Badan (untuk kalori): %s") % w_txt, 16, DojoPanel3D.COL_TEXT_MAIN)
			w_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			w_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			w_row.add_child(w_lbl)
			var w_btn := _btn_secondary(ZenoI18n.pick("Change", "Ubah"), func(): gf.open_weight_input(ZenoEnums.AppState.SETTINGS, ZenoEnums.AppState.SETTINGS), false, 16, 42.0)
			w_btn.custom_minimum_size = Vector2(140.0, 42.0)
			w_row.add_child(w_btn)
			dvb.add_child(w_row)

			dvb.add_child(_btn_secondary(ZenoI18n.pick("Recalibrate Seated Comfort", "Kalibrasi Ulang Posisi"), func(): gf.open_calibration(ZenoEnums.AppState.SETTINGS), false, 17, 44.0))
			var sp := Control.new()
			sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			dvb.add_child(sp)
			dvb.add_child(_btn_destructive(ZenoI18n.pick("Reset Saved Data", "Hapus Data Tersimpan"), func():
				_save().delete_all_saved_data()
				gf.settings["body_weight_kg"] = 0
				gf.has_valid_calibration = false
				gf.profile = ComfortProfile.create_default()
				_rebuild_all_panels()
			, 16, 42.0))

		1: # Input & Haptics
			var hap_on := bool(gf.settings.get("haptics_enabled", true))
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Input & Haptics", "Input & Getar"), 24, DojoPanel3D.COL_TEXT_MAIN))
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"ZenoFit is played with both controllers held in your hands. Hand tracking is not used.",
				"ZenoFit dimainkan dengan kedua kontroler digenggam. Pelacakan tangan tidak dipakai."
			), 15, DojoPanel3D.COL_TEXT_MUTED))
			dvb.add_child(DojoPanel3D.make_metric_tile(
				ZenoI18n.pick("INPUT SOURCE", "SUMBER INPUT"),
				ZenoEnums.get_input_label(),
				ZenoI18n.pick("Trigger = select  •  A/B = pause", "Trigger = pilih  •  A/B = jeda")
			))
			var hap_state := ZenoI18n.pick("ON", "AKTIF") if hap_on else ZenoI18n.pick("OFF", "NONAKTIF")
			dvb.add_child(_btn_secondary(ZenoI18n.pick("Controller Haptics: %s", "Getaran Kontroler: %s") % hap_state, func():
				gf.settings["haptics_enabled"] = not hap_on
				if _plat() != null:
					_plat().haptics_enabled = not hap_on
				_save().save_settings(gf.settings)
				_rebuild_all_panels()
			, hap_on, 17, 48.0))

		2: # Audio
			var vol := clampf(float(gf.settings.get("audio_volume", 0.8)), 0.0, 1.0)
			var voice_enabled := bool(gf.settings.get("zeno_voice_enabled", true))
			dvb.add_child(DojoPanel3D.make_label("Audio", 24, DojoPanel3D.COL_TEXT_MAIN))
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Master Sound Volume: %.0f%%", "Volume Utama: %.0f%%") % (vol * 100.0), 19, DojoPanel3D.COL_TEXT_MAIN))
			dvb.add_child(DojoPanel3D.make_progress_bar(vol))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			row.add_child(_btn_secondary(ZenoI18n.pick("Volume -", "Kecilkan -"), func():
				gf.settings["audio_volume"] = clampf(vol - 0.15, 0.0, 1.0)
				if _plat() != null:
					_plat().audio_volume = float(gf.settings["audio_volume"])
				_save().save_settings(gf.settings)
				_rebuild_all_panels()
			, false, 17, 48.0))
			row.add_child(_btn_secondary(ZenoI18n.pick("Volume +", "Besarkan +"), func():
				gf.settings["audio_volume"] = clampf(vol + 0.15, 0.0, 1.0)
				if _plat() != null:
					_plat().audio_volume = float(gf.settings["audio_volume"])
				_save().save_settings(gf.settings)
				_rebuild_all_panels()
			, false, 17, 48.0))
			dvb.add_child(row)
			var voice_state := ZenoI18n.pick("On", "Aktif") if voice_enabled else ZenoI18n.pick("Off", "Nonaktif")
			dvb.add_child(_btn_secondary(ZenoI18n.pick("Zeno's Voice: %s", "Suara Zeno (Inggris): %s") % voice_state, func():
				gf.settings["zeno_voice_enabled"] = not voice_enabled
				if _plat() != null:
					_plat().zeno_voice_enabled = not voice_enabled
				_save().save_settings(gf.settings)
				_rebuild_all_panels()
			, voice_enabled, 17, 48.0))

		3: # Language & HUD
			var dist := clampf(float(gf.settings.get("hud_distance_m", 1.65)), 1.30, 2.20)
			var scl := clampf(float(gf.settings.get("hud_scale", 1.0)), 0.85, 1.20)
			var curr_hz := gf.get_display_refresh_hz()
			dvb.add_theme_constant_override("separation", 6)
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Language & HUD", "Bahasa & HUD"), 22, DojoPanel3D.COL_TEXT_MAIN))
			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick("Language / Bahasa", "Bahasa / Language"), 16, DojoPanel3D.COL_TEXT_MAIN))
			dvb.add_child(_build_language_switcher_row(gf))

			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Display Refresh Rate: %d Hz  (XR Runtime)",
				"Refresh Rate Layar: %d Hz  (Runtime XR)"
			) % curr_hz, 16, DojoPanel3D.COL_TEXT_MAIN))
			var hz_row := HBoxContainer.new()
			hz_row.add_theme_constant_override("separation", 10)
			hz_row.add_child(_btn_secondary(ZenoI18n.pick("72 Hz  •  Standard", "72 Hz  •  Standar"), func():
				gf.set_display_refresh_hz(72)
				_rebuild_all_panels()
			, curr_hz == 72, 16, 40.0))
			hz_row.add_child(_btn_secondary(ZenoI18n.pick("90 Hz  •  Smooth", "90 Hz  •  Mulus"), func():
				gf.set_display_refresh_hz(90)
				_rebuild_all_panels()
			, curr_hz == 90, 16, 40.0))
			dvb.add_child(hz_row)

			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Panel Distance: %.2f m  (Range 1.30–2.20 m)",
				"Jarak Panel: %.2f m  (Rentang 1.30–2.20 m)"
			) % dist, 16, DojoPanel3D.COL_TEXT_MAIN))
			var d_row := HBoxContainer.new()
			d_row.add_theme_constant_override("separation", 10)
			d_row.add_child(_btn_secondary(ZenoI18n.pick("Closer  -", "Lebih Dekat  -"), func():
				gf.adjust_hud_distance(-0.15)
				_rebuild_all_panels()
			, false, 16, 40.0))
			d_row.add_child(_btn_secondary(ZenoI18n.pick("Farther  +", "Lebih Jauh  +"), func():
				gf.adjust_hud_distance(0.15)
				_rebuild_all_panels()
			, false, 16, 40.0))
			dvb.add_child(d_row)

			dvb.add_child(DojoPanel3D.make_label(ZenoI18n.pick(
				"Panel Scale: %.2fx  (Range 0.85–1.20x)",
				"Skala Panel: %.2fx  (Rentang 0.85–1.20x)"
			) % scl, 16, DojoPanel3D.COL_TEXT_MAIN))
			var s_row := HBoxContainer.new()
			s_row.add_theme_constant_override("separation", 10)
			s_row.add_child(_btn_secondary(ZenoI18n.pick("Smaller  -", "Lebih Kecil  -"), func():
				gf.adjust_hud_scale(-0.05)
				_rebuild_all_panels()
			, false, 16, 40.0))
			s_row.add_child(_btn_secondary(ZenoI18n.pick("Larger  +", "Lebih Besar  +"), func():
				gf.adjust_hud_scale(0.05)
				_rebuild_all_panels()
			, false, 16, 40.0))
			dvb.add_child(s_row)

func peek_pointer_ray(ray_origin: Vector3, ray_dir: Vector3) -> Dictionary:
	_ensure_3d_panels()
	if main_panel == null or not main_panel.visible:
		return {"hit": false}
	return main_panel.intersect_ray(ray_origin, ray_dir)

func process_pointer_ray(
	ray_origin: Vector3,
	ray_dir: Vector3,
	_button_pressed: bool,
	just_pressed: bool,
	just_released: bool
) -> bool:
	_ensure_3d_panels()
	var best_panel: DojoPanel3D = null
	var best_hit: Dictionary = {}
	var best_dist := 999.0

	for p: DojoPanel3D in [main_panel]:
		if p == null or not p.visible:
			continue
		var res: Dictionary = p.intersect_ray(ray_origin, ray_dir)
		if bool(res.get("hit", false)):
			var d := float(res.get("distance", 999.0))
			if d < best_dist:
				best_dist = d
				best_panel = p
				best_hit = res

	if _hovered_panel != null and _hovered_panel != best_panel:
		_hovered_panel.push_pointer_exit()
	_hovered_panel = best_panel

	if best_panel == null:
		if _pointer_dot != null:
			_pointer_dot.visible = false
		return false

	var vp_pos: Vector2 = best_hit["viewport_pos"]
	var world_pos: Vector3 = best_hit["world_pos"]
	if _pointer_dot != null:
		_pointer_dot.visible = true
		if _pointer_dot.is_inside_tree():
			_pointer_dot.global_position = world_pos - ray_dir.normalized() * 0.008
		else:
			_pointer_dot.position = world_pos

	if just_pressed:
		best_panel.push_pointer_button(vp_pos, true)
	elif just_released:
		best_panel.push_pointer_button(vp_pos, false)
	else:
		best_panel.push_pointer_motion(vp_pos)
	return true

func hide_pointer_dot() -> void:
	if _pointer_dot != null:
		_pointer_dot.visible = false
	if _hovered_panel != null:
		_hovered_panel.push_pointer_exit()
		_hovered_panel = null

func update_ui_display(
	body_frame: BodyFrame,
	calibration_ctrl: CalibrationController,
	active_mechanic: MechanicBase,
	_camera_world_pos: Vector3 = Vector3.ZERO,
	_camera_fwd_world: Vector3 = Vector3(0.0, 0.0, -1.0),
	dt: float = 0.016
) -> void:
	_ensure_3d_panels()
	_round_mechanic = active_mechanic
	var gf := _gf()
	var plat := _plat()
	var is_xr := bool(plat.get("is_xr_active")) if plat != null else false
	if _canvas_layer != null:
		_canvas_layer.visible = not is_xr

	var cal_step := calibration_ctrl.current_step if calibration_ctrl != null else -1
	if _last_built_state != gf.current_state \
		or _last_built_workout_mode != gf.workout_mode \
		or _last_built_recovery_preview != gf.is_tracking_recovery_preview() \
		or (gf.current_state == ZenoEnums.AppState.CALIBRATION and _last_built_cal_step != cal_step) \
		or (gf.current_state == ZenoEnums.AppState.PAUSED and _last_built_pause_reason != gf.current_pause_reason):
		_rebuild_all_panels(calibration_ctrl)

	var hud_dist := clampf(float(gf.settings.get("hud_distance_m", 1.65)), 1.30, 2.20)
	var hud_scl := clampf(float(gf.settings.get("hud_scale", 1.0)), 0.85, 1.20)
	var in_round := (
		gf.current_state == ZenoEnums.AppState.ROUND_INTRO
		or gf.current_state == ZenoEnums.AppState.ROUND_PLAY
		or gf.current_state == ZenoEnums.AppState.ROUND_OUTRO
		or gf.current_state == ZenoEnums.AppState.EXERCISE_PRACTICE
		or gf.is_tracking_recovery_preview()
	)

	# Anchored strictly in stationary BodyFrame (completely immune to camera head turns)
	var board_y_spec := 0.22 if not in_round else 0.16
	var board_z_spec := hud_dist + (0.14 if in_round else 0.0)
	var target_pos := body_frame.to_godot_world(Vector3(0.0, board_y_spec, board_z_spec))
	var target_yaw_rad := body_frame.get_godot_yaw_rad()

	if not _hud_initialized:
		_smoothed_pos = target_pos
		_smoothed_yaw_rad = target_yaw_rad
		_hud_initialized = true
	else:
		var follow_speed := 10.0
		_smoothed_pos = _smoothed_pos.lerp(target_pos, clampf(dt * follow_speed, 0.0, 1.0))
		_smoothed_yaw_rad = lerp_angle(_smoothed_yaw_rad, target_yaw_rad, clampf(dt * follow_speed, 0.0, 1.0))

	if is_inside_tree():
		global_position = _smoothed_pos
	else:
		position = _smoothed_pos
	rotation = Vector3(0.0, _smoothed_yaw_rad, 0.0)
	scale = Vector3.ONE * hud_scl

	match gf.current_state:
		ZenoEnums.AppState.CALIBRATION:
			if _live_title_lbl != null and calibration_ctrl != null:
				_live_title_lbl.text = calibration_ctrl.get_step_instruction()

		ZenoEnums.AppState.EXERCISE_PRACTICE:
			var cue := _live_bottom_cue_lbl if gf.practice_exercise_id == ZenoEnums.ExerciseId.WRIST_TWIST else _live_sub_lbl
			if cue != null and active_mechanic != null:
				if gf.missing_controllers != ZenoEnums.MissingControllers.NONE:
					cue.text = ZenoI18n.get_tracking_recovery_message(gf.missing_controllers)
				else:
					cue.text = ZenoI18n.pick("Movement detected!", "Gerakan terdeteksi!") if active_mechanic.practice_completed else active_mechanic.status_hint

		ZenoEnums.AppState.ROUND_INTRO:
			var ex := gf.get_current_exercise_id()
			if _live_title_lbl != null:
				_live_title_lbl.text = ZenoI18n.pick("%s  •  Get Ready", "%s  •  Bersiap") % ZenoEnums.get_exercise_title(ex)
			if _live_sub_lbl != null:
				if gf.is_quick_break_mode:
					_live_sub_lbl.text = (
						ZenoI18n.pick("Endless Mix  •  Round %d", "Campuran Endless  •  Ronde %d") % (gf.current_round_index + 1)
					) if gf.is_endless_mode() else (
						ZenoI18n.pick("Round %d of %d", "Ronde %d dari %d") % [gf.current_round_index + 1, gf.session_lineup.size()]
					)
				else:
					_live_sub_lbl.text = (
						ZenoI18n.pick("Endless  •  %s", "Endless  •  %s") % ZenoEnums.get_exercise_area(ex)
					) if gf.is_endless_mode() else ZenoEnums.get_exercise_area(ex)
			if _live_score_lbl != null:
				_live_score_lbl.text = ZenoI18n.pick("ENDLESS  •  NO SCORE", "ENDLESS  •  TANPA SKOR") if gf.is_endless_mode() else (ZenoI18n.pick("SCORE  %d", "SKOR  %d") % gf.round_tracker.combo_total_score)
			if _live_timer_lbl != null:
				_live_timer_lbl.text = ZenoI18n.pick("%.0f s", "%.0f dtk") % ceilf(maxf(0.0, gf.round_timer_s))
			if _live_progress != null:
				_live_progress.value = clampf((1.0 - gf.round_timer_s / GameFlowController.ROUND_INTRO_SECONDS) * 100.0, 0.0, 100.0)
			if _live_bottom_cue_lbl != null:
				_live_bottom_cue_lbl.text = ZenoEnums.get_exercise_cue(ex)

		ZenoEnums.AppState.ROUND_PLAY:
			var ex := gf.get_current_exercise_id()
			var total_play := gf.get_active_round_play_seconds()
			var single_endless := gf.is_endless_mode() and not gf.is_quick_break_mode
			if _live_title_lbl != null:
				_live_title_lbl.text = ZenoEnums.get_exercise_title(ex)
			if _live_sub_lbl != null:
				var set_txt := ""
				if active_mechanic != null and active_mechanic.is_rep_based():
					set_txt = active_mechanic.get_set_display_text()
				var round_prefix := (
					ZenoI18n.pick("Endless R%d", "Endless R%d") % (gf.current_round_index + 1)
				) if gf.is_endless_mode() else (
					ZenoI18n.pick("Round %d of %d", "Ronde %d dari %d") % [gf.current_round_index + 1, gf.session_lineup.size()]
				)
				if not set_txt.is_empty():
					_live_sub_lbl.text = ("%s  •  %s" % [round_prefix, set_txt]) if gf.is_quick_break_mode else set_txt
				elif gf.is_quick_break_mode:
					_live_sub_lbl.text = "%s  •  %s" % [round_prefix, ZenoEnums.get_exercise_area(ex)]
				else:
					_live_sub_lbl.text = (ZenoI18n.pick("Endless  •  %s", "Endless  •  %s") % ZenoEnums.get_exercise_area(ex)) if gf.is_endless_mode() else ZenoEnums.get_exercise_area(ex)
			if _live_score_lbl != null:
				if gf.is_endless_mode():
					_live_score_lbl.text = ZenoI18n.pick("ENDLESS  •  NO SCORE", "ENDLESS  •  TANPA SKOR")
				else:
					var streak_str := "  (x%d)" % gf.round_tracker.streak if gf.round_tracker.streak >= 2 else ""
					_live_score_lbl.text = ZenoI18n.pick("SCORE  %d%s", "SKOR  %d%s") % [gf.round_tracker.combo_total_score, streak_str]
			var rep_based := active_mechanic != null and active_mechanic.is_rep_based()
			if single_endless:
				if _live_timer_lbl != null:
					_live_timer_lbl.text = _format_mm_ss(gf.session_elapsed_s)
				if _live_progress != null:
					if active_mechanic != null and active_mechanic.has_two_set_completion():
						var rp_end := active_mechanic.get_rep_progress()
						_live_progress.value = clampf(float(rp_end.x) / maxf(1.0, float(rp_end.y)) * 100.0, 0.0, 100.0)
					else:
						_live_progress.value = 100.0
			elif rep_based:
				# Set/rep rounds have no clock: show reps done instead of a countdown.
				var rp := active_mechanic.get_rep_progress()
				if _live_timer_lbl != null:
					_live_timer_lbl.text = "%d/%d" % [rp.x, rp.y]
				if _live_progress != null:
					_live_progress.value = clampf(float(rp.x) / maxf(1.0, float(rp.y)) * 100.0, 0.0, 100.0)
			else:
				if _live_timer_lbl != null:
					_live_timer_lbl.text = _format_mm_ss(gf.round_timer_s) if not gf.round_winding_down else ZenoI18n.pick("Last one!", "Terakhir!")
				if _live_progress != null:
					_live_progress.value = clampf((1.0 - gf.round_timer_s / maxf(1.0, total_play)) * 100.0, 0.0, 100.0)
			if _live_bottom_cue_lbl != null:
				if gf.missing_controllers != ZenoEnums.MissingControllers.NONE:
					_live_bottom_cue_lbl.text = ZenoI18n.get_tracking_recovery_message(gf.missing_controllers)
				else:
					_live_bottom_cue_lbl.text = active_mechanic.status_hint if (active_mechanic != null and not active_mechanic.status_hint.is_empty()) else ZenoEnums.get_exercise_cue(ex)

		ZenoEnums.AppState.ROUND_OUTRO:
			if _live_title_lbl != null:
				_live_title_lbl.text = ZenoI18n.pick("Round Complete", "Ronde Selesai")
			if _live_score_lbl != null:
				_live_score_lbl.text = ZenoI18n.pick("ENDLESS  •  NO SCORE", "ENDLESS  •  TANPA SKOR") if gf.is_endless_mode() else (ZenoI18n.pick("SCORE  %d", "SKOR  %d") % gf.round_tracker.combo_total_score)
			if _live_timer_lbl != null:
				_live_timer_lbl.text = ZenoI18n.pick("Done", "Selesai")
			if _live_progress != null:
				_live_progress.value = 100.0
			if _live_bottom_cue_lbl != null:
				_live_bottom_cue_lbl.text = ZenoI18n.pick("Take a calm breath", "Tarik napas perlahan")

		ZenoEnums.AppState.PAUSED:
			var input_missing := gf.missing_controllers != ZenoEnums.MissingControllers.NONE
			if _resume_btn != null:
				_resume_btn.disabled = input_missing
			if _live_sub_lbl != null:
				_live_sub_lbl.text = ZenoI18n.get_tracking_recovery_message(gf.missing_controllers) \
					if input_missing or gf.current_pause_reason == ZenoEnums.PauseReason.INPUT_LOST else ZenoI18n.get_pause_message(gf.current_pause_reason)
			if _live_title_lbl != null:
				if gf.is_resume_counting_down:
					_live_title_lbl.text = ZenoI18n.pick("Resuming in %.0f...", "Lanjut dalam %.0f...") % ceilf(maxf(0.1, gf.resume_countdown_remaining_s))
				else:
					_live_title_lbl.text = ZenoI18n.pick("Take your time.", "Santai saja.")

static func _format_mm_ss(seconds_val: float) -> String:
	var s := maxi(0, int(ceil(seconds_val)))
	return "%02d:%02d" % [int(s / 60), s % 60]

## Credits screen body: two cards built from ZenoCredits (left: team + 3D models, right: audio,
## engine/tools and the disclaimer) inside a vertical ScrollContainer, with large Up / Down
## buttons beside it. VR pointer input is click-only (no drag), so scrolling is done with those
## buttons, the scrollbar, or either thumbstick (`scroll_credits`, driven from main.gd).
func _build_credits_body() -> Control:
	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.follow_focus = false
	_style_credits_scrollbar(scroll.get_v_scroll_bar())
	outer.add_child(scroll)
	_credits_scroll = scroll

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(row)
	var left := _credits_card(row)
	var right := _credits_card(row)

	left.add_child(DojoPanel3D.make_label(ZenoI18n.pick(ZenoCredits.TEAM_NAME[0], ZenoCredits.TEAM_NAME[1]) + "\n" + ZenoCredits.INSTITUTION, 19, DojoPanel3D.COL_TEXT_MAIN))
	left.add_child(DojoPanel3D.make_label(ZenoI18n.pick(ZenoCredits.COURSE[0], ZenoCredits.COURSE[1]), 14, DojoPanel3D.COL_TEXT_MUTED))
	var members := PackedStringArray()
	for m in ZenoCredits.TEAM_MEMBERS:
		members.append("%s — %s" % [m[0], ZenoI18n.pick(m[1][0], m[1][1])])
	left.add_child(DojoPanel3D.make_label("\n".join(members), 15, DojoPanel3D.COL_TEXT_MAIN))
	_credits_section(left, ZenoI18n.pick("3D MODELS", "MODEL 3D"), ZenoCredits.MODELS)

	_credits_section(right, ZenoI18n.pick("AUDIO", "AUDIO"), ZenoCredits.AUDIO)
	right.add_child(DojoPanel3D.make_label(ZenoI18n.pick("ENGINE & TOOLS", "ENGINE & ALAT"), 15, DojoPanel3D.COL_ACCENT_TEAL))
	var tools := PackedStringArray()
	for t in ZenoCredits.TOOLS:
		tools.append(ZenoI18n.pick(t[0], t[1]))
	right.add_child(DojoPanel3D.make_label("\n".join(tools), 14, DojoPanel3D.COL_TEXT_MUTED))
	right.add_child(DojoPanel3D.make_label(ZenoI18n.pick(ZenoCredits.CONTACT[0], ZenoCredits.CONTACT[1]), 14, DojoPanel3D.COL_TEXT_MAIN))
	right.add_child(DojoPanel3D.make_label(ZenoI18n.pick(ZenoCredits.DISCLAIMER[0], ZenoCredits.DISCLAIMER[1]), 15, DojoPanel3D.COL_ACCENT_TEAL))

	# Big, easy-to-hit arrow buttons for the laser pointer (each fills half the column height).
	var arrows := VBoxContainer.new()
	arrows.custom_minimum_size = Vector2(84.0, 0.0)
	arrows.add_theme_constant_override("separation", 10)
	_credits_up_btn = _btn_secondary("▲", func(): _scroll_credits_page(-1), false, 24, 0.0)
	_credits_down_btn = _btn_secondary("▼", func(): _scroll_credits_page(1), false, 24, 0.0)
	for b: Button in [_credits_up_btn, _credits_down_btn]:
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		arrows.add_child(b)
	outer.add_child(arrows)

	var bar := scroll.get_v_scroll_bar()
	bar.value_changed.connect(func(_v: float): _refresh_credits_arrows())
	bar.changed.connect(_refresh_credits_arrows)
	_refresh_credits_arrows()
	return outer

func _style_credits_scrollbar(bar: VScrollBar) -> void:
	bar.custom_minimum_size = Vector2(14.0, 0.0)
	var track := StyleBoxFlat.new()
	track.bg_color = DojoPanel3D.COL_CARD_BG
	track.set_corner_radius_all(7)
	var grab := StyleBoxFlat.new()
	grab.bg_color = DojoPanel3D.COL_ACCENT_TEAL.darkened(0.25)
	grab.set_corner_radius_all(7)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = DojoPanel3D.COL_ACCENT_TEAL
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", grab_hi)
	bar.add_theme_stylebox_override("grabber_pressed", grab_hi)

func _credits_scroll_ready() -> bool:
	return _credits_scroll != null and is_instance_valid(_credits_scroll) and _credits_scroll.is_inside_tree()

## Scrolls the Credits list by `delta_px` (positive = down). No-op outside the Credits screen.
func scroll_credits(delta_px: float) -> void:
	if not _credits_scroll_ready() or _gf().current_state != ZenoEnums.AppState.CREDITS:
		return
	var bar := _credits_scroll.get_v_scroll_bar()
	bar.value = clampf(bar.value + delta_px, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))

func _scroll_credits_page(direction: int) -> void:
	if not _credits_scroll_ready():
		return
	scroll_credits(float(direction) * maxf(60.0, _credits_scroll.size.y * CREDITS_PAGE_STEP))

func _refresh_credits_arrows() -> void:
	if not _credits_scroll_ready() or _credits_up_btn == null or _credits_down_btn == null:
		return
	var bar := _credits_scroll.get_v_scroll_bar()
	var max_v := bar.max_value - bar.page
	_credits_up_btn.disabled = bar.value <= bar.min_value + 0.5
	_credits_down_btn.disabled = bar.value >= max_v - 0.5
	for b: Button in [_credits_up_btn, _credits_down_btn]:
		b.modulate.a = 0.35 if b.disabled else 1.0

func _credits_card(parent: Control) -> VBoxContainer:
	var card := DojoPanel3D.make_card_panel(DojoPanel3D.COL_CARD_BG, DojoPanel3D.COL_CARD_BORDER, 16, 12)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.0
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	parent.add_child(card)
	return vb

func _credits_section(vb: VBoxContainer, heading: String, entries: Array) -> void:
	vb.add_child(DojoPanel3D.make_label(heading, 15, DojoPanel3D.COL_ACCENT_TEAL))
	for e in entries:
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 0)
		entry.add_child(DojoPanel3D.make_label(ZenoCredits.entry_title(e), 14, DojoPanel3D.COL_TEXT_MUTED))
		var detail := ZenoCredits.entry_detail(e)
		if detail != "":
			# Hanging indent: wrapped author / licence lines stay aligned under the first one.
			var indent := MarginContainer.new()
			indent.add_theme_constant_override("margin_left", 12)
			indent.add_child(DojoPanel3D.make_label(detail, 14, DojoPanel3D.COL_TEXT_MUTED))
			entry.add_child(indent)
		vb.add_child(entry)
