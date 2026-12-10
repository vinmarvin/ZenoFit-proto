# 02 — Coordinate Space, Calibration, Controller Input & Safety

> **Sources of Truth:** `godot/core/spec_space.gd`, `godot/core/body_frame.gd`, `godot/core/comfort_profile.gd`, `godot/calibration/calibration_controller.gd`, `godot/autoload/platform.gd`, `godot/safety/safety_monitors.gd`, `godot/autoload/save_service.gd`, `godot/main.gd`.

---

## 1. Coordinate Spaces (`SpecSpace` ↔ Godot)

All gameplay math is authored in **left-handed** chest-relative **SpecSpace** (`+X` right, `+Y` up, `+Z` forward; clockwise yaw positive from above), then transformed at the **right-handed** Godot scene boundary (`+X` right, `+Y` up, `-Z` forward; counter-clockwise `rotation.y` positive from above) via `SpecSpace`:

| Axis / Angle | SpecSpace (`BodyFrame` local) | Godot World / Local | Conversion (`SpecSpace`) |
| :--- | :--- | :--- | :--- |
| Lateral Right | `+X` | `+X` | `x_godot = x_spec` |
| Up | `+Y` | `+Y` | `y_godot = y_spec` |
| Forward | **`+Z`** | **`-Z`** | `z_godot = -z_spec` (`to_godot`, `to_spec` self-inverse) |
| Positive Yaw | **Clockwise / Turn RIGHT** | Counter-clockwise / Turn LEFT | `yaw_godot = -yaw_spec` (`yaw_deg_to_godot_deg`) |

---

## 2. Stationary `BodyFrame` & Anti-Wobble Rule

- `BodyFrame` defines chest origin `origin_spec` (`Vector3`, default `Vector3(0.0, 0.95, 0.0)`) and horizontal yaw `yaw_spec_rad` (`float`, default `0.0`).
- `BodyFrame.rebuild_from_head_and_offset(head_pos_spec, head_forward_spec, chest_offset)` projects `head_forward_spec` onto the XZ horizontal plane (`y = 0`), extracts horizontal yaw `atan2(flat_fwd.x, flat_fwd.z)`, and sets:
  `origin_spec = head_pos_spec + rotate_local_to_world_spec(chest_offset_from_head_spec)`
  where default `chest_offset_from_head_m = Vector3(0.0, -0.25, 0.08)` (chest sits `25 cm` below head, `8 cm` back along viewer's forward in SpecSpace).
- **Dojo Floor Anchoring (`Main._sync_dojo_floor_transform`):** Anchors `dojo_env_root` and fallback `floor_platform` cleanly at `BodyFrame` local `(0.0, -0.68, 0.0)`.
- **Camera Anti-Wobble Invariant (`Main._sync_xr_camera_body_frame`, `Main._rebuild_body_frame_from_camera`):**
  1. `BodyFrame` is rebuilt **ONLY** on:
     - Boot / initial valid XR camera pose (`_has_initial_xr_pose` first non-zero frame),
     - Explicit `SEAT_ANCHOR` step during `CALIBRATION`,
     - OpenXR `pose_recentered` / user `"Recenter"` action (`_recenter_seated_view`): the `Recenter` button on `Main Menu` / `Settings`, or a thumbstick click (`primary_click`) on either controller while on `MAIN_MENU` only (ignored in every other state).
  2. Never derive `origin_spec.y` from camera look-vector Y or pitch angle, and never re-anchor `BodyFrame` per frame during gameplay or menu browsing. Thus looking up (`+42°`) or down (`-42°`) keeps the room, UI panels, Zeno, and exercise targets 100% stationary (`distance == 0.0 m` verified in `STATIONARY-BODYFRAME` test).
  3. Never translate, rotate, or scale `XROrigin3D` during gameplay.

---

## 3. 3-Step Seated Calibration (`CalibrationController`)

Designed to complete in **about 20 seconds** (still 3 steps; steps 2 and 3 have sub-captures), plus 1-tap `quick_recenter_seat()` from `Main Menu` or `Settings`:

1. **Step 1 — `SEAT_ANCHOR` (`Seated Posture`):**
   - Captures neutral upright seated head height (`clamped [0.70, 1.80] m`, default `1.18 m`), rebuilds stationary `BodyFrame`, and records `seat_anchor_local_spec`.
2. **Step 2 — `COMFORT_REACH` (`Left` forward, `Right` forward, then `Overhead Reach`):**
   - Forward captures ask for the arm **straight forward at shoulder height** (level arm, so the hand is at shoulder height). Samples extended left/right hand local Spec coordinates (`left/right_reach_forward_m = clamp(max(0.35, local.z), 0.30, 0.85)` -> effective `[0.35, 0.85] m`; `left/right_arm_length_m = clamp(max(0.45, arm_len), 0.35, 0.85)` -> effective `[0.45, 0.85] m` from shoulder offset `(±half_w, 0.12, 0.0)`).
   - **Overhead capture (both arms raised straight up):** `ComfortProfile.apply_reach_captures()` derives `shoulder_forward_m = clamp(up.z, -0.12, 0.12)`, `arm_est = clamp(fwd.z - shoulder_forward_m, 0.35, 0.85)`, `shoulder_height_m = clamp((fwd.y + (up.y - arm_est)) / 2, -0.08, 0.20)` (average of enabled hands; ignored unless the overhead hand is `>= 0.25 m` above the forward hand), rebuilds both shoulder points `(±half_w, shoulder_height_m, shoulder_forward_m)`, then re-measures `arm_length_m = |fwd - shoulder|` (`0.35–0.85`) and `overhead_reach_m = |up - shoulder|` (`0.35–0.90`). Skipping it keeps the default shoulder `(±half_w, 0.12, 0.0)` and `overhead_reach_m = arm_length_m`.
   - Pressing `"Skip Step"` on Left disables `left_enabled`; pressing `"Skip Step"` on Right disables `right_enabled` only if `left_enabled` is still `true` (guaranteeing at least one hand remains enabled) and auto-switches `effective_hand_mode`.
3. **Step 3 — `LAP_ZONE` (`Desk Edge`, then `Rest & Lap Zone`):**
   - **Desk-edge capture (both palms on the desk's front edge):** `ComfortProfile.apply_desk_capture(mid)` sets `desk_top_y_m = mid.y - 0.03` and `desk_edge_z_m = mid.z` (rejected, keeping the current desk, unless `-0.60 <= top <= -0.05` and `0.05 <= z <= 0.75`). `"Skip Step"` here means "no desk" (`desk_enabled = false`). Uncalibrated profiles use a typical desk (`DEFAULT_DESK_TOP_Y_M = -0.22`, `DEFAULT_DESK_EDGE_Z_M = 0.25`).
   - Then samples resting lap midpoint between both hands (clamped below chest `y <= -0.10 m`, fallback `(0.0, -0.45, 0.20)`), marks profile complete, and persists via `SaveService`.

### Comfort Reach Cap & Obstacle Exclusion (`ComfortProfile`)
- `MAX_REACH_FACTOR_K = 0.85`: No target ever spawns beyond `85%` of calibrated comfortable forward reach or arm length.
- **Overhead targets (`get_overhead_point(hand, frac, OVERHEAD_ELEVATION_DEG = 75°)`):** `shoulder + clamp(frac, 0.10, 0.85) × overhead_reach_m × (0, sin 75°, cos 75°)` — high above the shoulder with a near-straight arm, deliberately not straight up (90°). Used by the Shoulder Press top and the Sky Reach ring.
- **Desk zone (`get_min_target_y_at`, `is_in_desk_zone`, `clear_desk_zone`):** while `desk_enabled`, no target or rep-path point may sit below `desk_top_y_m + DESK_CLEARANCE_M (0.10)` at a depth beyond `desk_edge_z_m - DESK_EDGE_MARGIN_M (0.05)`. `clear_desk_zone(p, allow_pull_back)` applies the smaller fix: raise `p.y` to the clearance height, or (if allowed and the result stays `>= DESK_MIN_PULLBACK_Z_M = 0.15 m` deep) pull `p.z` back to the edge line. Applied to every `DirectionalTwoSetMechanic` waypoint (Shoulder Press, Bicep Curl, Lateral Raise), the Orbit Flow plane's lowest point, Arm Circles ring bottoms, Wrist Twist dials and the Sky Reach pickup.
- Shoulder, overhead reach and desk persist in `calibration_profile.json` (`shoulder {heightM, forwardM, calibrated}`, `leftHand/rightHand.overheadReachM`, `desk {enabled, topYM, edgeZM, calibrated}`); older files load with the defaults.
- `is_violating_obstacle_zone()` & `resolve_obstacle_free_position()` prevent targets from spawning within `exclusion_radius (0.12 m) + target_radius` of calibrated desk/armrest obstacles.

---

## 4. Controller-Only Input & Menu Raycast Rule

### 4.1 `Platform.sample_input_pose(hand, ctrl)` — Controllers Only
- **Controllers only, hand tracking removed:** ZenoFit is played with both controllers held in the hands. There is no input-mode setting, no `ZenoEnums.InputMode`, no `GameFlow.active_input_mode` and no hand-tracking code path: `Platform` no longer exposes `get_hand_tracker()`, `resolve_menu_input_mode()`, `compute_hand_tracker_curls()` or `compute_hand_tracker_palm_basis()`, and a live optical `XRHandTracker` is ignored entirely. `Settings -> Input & Haptics` shows a static `INPUT SOURCE: Controllers` tile (`ZenoEnums.get_input_label()`); a legacy `input_mode` key in an old `settings.json` is dropped on load (`SaveService.load_settings()` keeps only known keys).
- **Project, Action Map, Refresh Rate & Pose Isolation:** `project.godot` sets `openxr/extensions/hand_tracking=false` (and leaves `hand_interaction_profile` off); `openxr_action_map.tres` binds only controller profiles (`khr/generic_controller`, `oculus/touch_controller`, `bytedance/pico4_controller`, `bytedance/pico4s_controller` — no `ext/hand_interaction_ext`); `export_presets.cfg` ships `pico_xr_features/hand_tracking=false`, `meta_xr_features/hand_tracking=0` and `meta_xr_features/hand_tracking_frequency=0` (the headset never requests hand-tracking permission), with `meta_xr_features/passthrough=1`. `Platform.set_display_refresh_hz()` requests `72` (default) or `90 Hz` via `OpenXRInterface.set_display_refresh_rate()` (matched against `get_available_display_refresh_rates()`, re-applied automatically on `session_begun`, and confirmed via `refresh_rate_changed`). `Platform.is_controller_connected()` still excludes any `hand_interaction` profile and non-finite (`NaN`) controller transforms via `_is_xform_finite()`.
- **Unified `"forward_world"` Sampling & Brief Dropout Velocity Hold:** Every return path of `Platform.sample_input_pose()` provides a finite normalized `"forward_world"` Godot direction (the controller's `-xf.basis.z`). `Main` converts both the handle point and the `0.10 m` hand-strike point (`HAND_STRIKE_REACH_M`) into `SpecSpace` and preserves velocity for up to `TRACKING_VELOCITY_HOLD_S = 0.08 s` across momentary `tracked == false` drops so fast swings do not zero out mid-stroke.
- In XR, reads ONLY the physical `XRController3D` pose (`source = "controller"`), `"forward_world"` aim direction, `"trigger"` press hysteresis (`>= 0.65` on, `<= 0.35` off; used for UI clicks), `grasp` (`grip > 0.50 or trigger > 0.60 or not is_xr_active`), `basis_world`, finger `curls` (`compute_controller_curls(trigger, grip)`), and gimbal-free roll (`ZenoGeometry.compute_twist_roll_deg`, aim-pose `+Y` = thumb axis; raw `rotation_degrees.z` is never used). A disconnected controller reports `tracked = false`. On the Desktop Simulator (`is_xr_active == false`) the virtual controllers always report tracked.
- During `ROUND_PLAY`, if an enabled controller reports `tracked = false` continuously for `>= 2.5 s` (`_input_lost_timer_s` in `main.gd`) on exercises where `active_mechanic.requires_hands()` is `true`, the session cleanly pauses with `PauseReason.INPUT_LOST` (`"Controller tracking was lost. Wake or reconnect both controllers to continue."`); the Pause screen then offers `Controllers Back — Resume`. Exercises that rely purely on head tracking (`HorizonGazeMechanic`, `requires_hands() == false`) bypass `AutoPauseMonitor` and `INPUT_LOST` so controllers can rest in lap or remain off.

### 4.2 Menu Laser Beams & Zero Raycasting During Gameplay
- `Main.is_ui_raycast_enabled()` returns `GameFlow.current_state != ZenoEnums.AppState.ROUND_PLAY`.
- Outside `ROUND_PLAY`, `Platform.get_ui_pointer_ray(hand, ctrl)` builds a finite UI pointer ray from the connected controller's aim pose (origin + `-Z`). Both `LeftMenuRay` and `RightMenuRay` render dynamically sized world-space beams (`ZenoWorldUI.peek_pointer_ray()`), arbitrating `_active_ui_hand` cleanly and debouncing trigger clicks (`0.22 s` cooldown via `_handle_ui_primary_action`).
- Menu laser meshes (`left_menu_ray`, `right_menu_ray`) and `ZenoWorldUI._pointer_dot` are strictly hidden throughout `ROUND_PLAY`, enforcing genuine 3D spatial contact.

---

## 5. Safety Monitors (`SafetyMonitors`)

1. **`AutoPauseMonitor` (`lap_distance_threshold_m = 0.15 m`, `hold_duration_seconds = 2.0 s`):**
   - Triggers `PauseReason.AUTO_PAUSE_LAP` (`"Hands rested in lap for 2 seconds. Take a breather!"`) when all enabled hands rest within `0.15 m` of `lap_point_from_chest_m` continuously for `2.0 s`, OR when tracking drops after the hand was last seen in the lower zone (`y <= -0.15 m` below chest — solves Quest/PICO downward FoV tracking loss on knees).
   - `GameFlow.pause_session()` automatically activates real-world Passthrough (`Platform.set_passthrough(true)`) on `AUTO_PAUSE_LAP` when supported by headset blend modes, and turns it back off (`Platform.set_passthrough(false)`) on resume, finish, or return to main menu.
2. **`LeanMonitor` (class defaults `0.22 m` / `0.50 s`; runtime in `Main` `0.28 m` / `0.75 s`):**
   - Whenever `abs(head_local_x - seat_anchor_local_x) > lean_threshold_m` continuously for `hold_seconds` during `ROUND_PLAY`, resets the monitor and pauses the session with `PauseReason.LEAN_WARNING` (`"Please return to a centered, upright seated posture."`). (`EventBus.safety_cue` is used for non-pausing in-round guidance such as `HorizonGazeMechanic`'s `"Turn your head a little slower"`.)
3. **Manual Pause & System Menu (`main.gd`):**
   - Manual pause: press **any face button `A / B / X / Y`** (or the menu button) on either controller during `ROUND_INTRO/PLAY/OUTRO` (`Main._on_xr_button_pressed`) -> `PauseReason.MANUAL`; the round HUD pause button reads `"Pause: A/B"` / `"Jeda: A/B"`. While paused, `A/X`, a trigger press anywhere (except on `INPUT_LOST`) and `B/Y` resume after the countdown (B/Y never drops a paused workout to the menu). `Platform.app_focus_lost` (OpenXR `session_visible` / `session_loss_pending`) and Android `NOTIFICATION_APPLICATION_PAUSED` pause an active round with `PauseReason.SYSTEM_MENU`. Resting both hands in the lap for `2 s` (`AutoPauseMonitor`) is the second, hands-free pause. (The former hand-tracking time-out "T" gesture, `ZenoPauseGesture`, was removed together with hand tracking.)
4. **`RestReminderMonitor` (`7.0–10.0 min`, default `8.0 min`):**
   - Triggers a restorative break prompt (`PauseReason.REST_REMINDER`, `"Time for a quick breather — relax your shoulders and neck."`). (Real-world Passthrough toggling in `GameFlow.pause_session()` is currently bound specifically to `AUTO_PAUSE_LAP`.)
5. **Controller Tracking Recovery:**
   - Missing required controller input freezes the workout timer and target interaction immediately. Sustained loss pauses the activity after `2.5 s` and identifies the left controller, right controller, or both.
   - Resume unlocks when the required controllers are tracked. The three-second countdown shows the existing frozen arena and leaves the round's score and time intact. Another loss cancels the countdown. On return, transient motion samples are discarded so reacquisition does not count as a strike.

---

## 6. Local JSON Persistence (`SaveServiceClass`)

- Stores 4 JSON files under `user://` (with automatic fallback to `/tmp/zenofit_userdata/` in headless/sandbox environments):
  - `calibration_profile.json`
  - `settings.json` (`language` `"en"` / `"id"`, `display_refresh_hz` `72` / `90`, `difficulty`, `hand_mode`, `haptics_enabled`, `haptic_intensity`, `audio_volume`, `rest_reminder_minutes`, `hud_distance_m`, `hud_scale`, `target_distance_offset_m`)
  - `sessions.json` (rolling up to `30` sessions storing `dateUtc`, `mode`, `inputMode` (always `"Controllers"`), `difficulty`, `durationSeconds`, `hits`, `misses`, `accuracyPercent`, `score`, `rank`, `isNewPersonalBest`)
  - `personal_best.json` (`overall_best_score`, `overall_best_rank`, per-mode/exercise `records` keyed by `"quick_break"` or `"ex_<id>"`, plus `get_weekly_stats()`)
- Includes `delete_all_saved_data()` accessible directly from Settings.
