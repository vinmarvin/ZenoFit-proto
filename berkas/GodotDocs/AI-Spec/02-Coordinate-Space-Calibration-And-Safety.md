# 02 — Coordinate Space, Calibration, Input Lock & Safety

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
     - OpenXR `pose_recentered` / user `"Recenter"` action (`_recenter_seated_view`).
  2. Never derive `origin_spec.y` from camera look-vector Y or pitch angle, and never re-anchor `BodyFrame` per frame during gameplay or menu browsing. Thus looking up (`+42°`) or down (`-42°`) keeps the room, UI panels, Zeno, and exercise targets 100% stationary (`distance == 0.0 m` verified in `STATIONARY-BODYFRAME` test).
  3. Never translate, rotate, or scale `XROrigin3D` during gameplay.

---

## 3. 3-Step Seated Calibration (`CalibrationController`)

Designed to complete in **<= 15 seconds**, plus 1-tap `quick_recenter_seat()` from `Welcome` or `Settings`:

1. **Step 1 — `SEAT_ANCHOR` (`Seated Posture`):**
   - Captures neutral upright seated head height (`clamped [0.70, 1.80] m`, default `1.18 m`), rebuilds stationary `BodyFrame`, and records `seat_anchor_local_spec`.
2. **Step 2 — `COMFORT_REACH` (`Left` then `Right`):**
   - Samples extended left/right hand local Spec coordinates (`left/right_reach_forward_m = clamp(max(0.35, local.z), 0.30, 0.85)` -> effective `[0.35, 0.85] m`; `left/right_arm_length_m = clamp(max(0.45, arm_len), 0.35, 0.85)` -> effective `[0.45, 0.85] m` from shoulder offset `(±half_w, 0.12, 0.0)`).
   - Pressing `"Skip Step"` on Left disables `left_enabled`; pressing `"Skip Step"` on Right disables `right_enabled` only if `left_enabled` is still `true` (guaranteeing at least one hand remains enabled) and auto-switches `effective_hand_mode`.
3. **Step 3 — `LAP_ZONE` (`Rest & Lap Zone`):**
   - Samples resting lap midpoint between both hands (clamped below chest `y <= -0.10 m`, fallback `(0.0, -0.45, 0.20)`), marks profile complete, and persists via `SaveService`.

### Comfort Reach Cap & Obstacle Exclusion (`ComfortProfile`)
- `MAX_REACH_FACTOR_K = 0.85`: No target ever spawns beyond `85%` of calibrated comfortable forward reach or arm length.
- `is_violating_obstacle_zone()` & `resolve_obstacle_free_position()` prevent targets from spawning within `exclusion_radius (0.12 m) + target_radius` of calibrated desk/armrest obstacles.

---

## 4. Strict Session Input Lock & Menu Raycast Rule

### 4.1 `Platform.sample_input_pose(hand, ctrl, locked_input_mode)` & Menu Auto-Resolution
- **No Silent Mid-Session Switching:** Player selects `Controllers` (`CONTROLLER = 0`) or `Hand Tracking` (`HAND_TRACKING = 1`) in `Settings` or `Welcome` (`GameFlow.set_input_mode()`). Outside active rounds (`ROUND_INTRO / ROUND_PLAY / ROUND_OUTRO`), `Main._get_effective_input_mode()` calls `Platform.resolve_menu_input_mode()` so menus, Calibration, and Pause follow whichever XR hardware is currently live (never deadlocking if the player picks up controllers while `settings["input_mode"]` is `Hand Tracking`, or vice versa). On `SESSION_START`, `Main` syncs `GameFlow.settings["input_mode"]` to the live hardware right before `GameFlow.begin_session()` locks `active_input_mode` for the round.
- **Profile, Frequency, Refresh Rate & Pose Isolation:** `project.godot` keeps `openxr/extensions/hand_tracking=true` while disabling `openxr/extensions/hand_interaction_profile=false` so PICO `APxrRuntime` (`Pico(XRT)`) does not hijack `pico4_controller` bindings with `hand_interaction_ext` or emit non-finite (`NaN`) poses. `export_presets.cfg` enables `meta_xr_features/hand_tracking_frequency=1` (`HIGH` 60 Hz tracking on Quest 2/3) and `meta_xr_features/passthrough=1`. `Platform.set_display_refresh_hz()` requests `72` (default) or `90 Hz` via `OpenXRInterface.set_display_refresh_rate()` (matched against `get_available_display_refresh_rates()`, re-applied automatically on `session_begun`, and confirmed via `refresh_rate_changed`). `Platform.get_hand_tracker()` accepts `XRHandTracker` only when `has_tracking_data` is true and `hand_tracking_source` is neither `HAND_TRACKING_SOURCE_CONTROLLER` nor `HAND_TRACKING_SOURCE_NOT_TRACKED`. `Platform.is_controller_connected()` excludes `hand_interaction` profiles and non-finite (`NaN`) controller transforms via `_is_xform_finite()`.
- **Unified `"forward_world"` Sampling & Brief Dropout Velocity Hold:** Every return path of `Platform.sample_input_pose()` provides a finite normalized `"forward_world"` Godot direction (using `HAND_JOINT_WRIST -> HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL` when valid under `HAND_TRACKING`, or `-xf.basis.z` for controllers/`hand_interaction_ext`). `Main` converts both the palm/handle point and the `0.10 m` hand-strike point (`HAND_STRIKE_REACH_M`) into `SpecSpace` and preserves velocity for up to `TRACKING_VELOCITY_HOLD_S = 0.08 s` across momentary `tracked == false` optical tracking drops so fast bare-hand swings do not zero out mid-stroke.
- When locked to `HAND_TRACKING` in XR: reads ONLY `XRServer.get_tracker("/user/hand_tracker/left|right")` (falling back to `hand_interaction_ext` only when `ht == null` and `is_hand_interaction_active()` holds, converting the aim basis to palm basis via `ZenoHandVisual.aim_to_palm_basis()`). Requires `HAND_JOINT_FLAG_POSITION_VALID` and `_is_xform_finite()` on `PALM`/`WRIST` and finger tips, resolves an upright OpenXR palm basis (`basis_world`, `-Z` fingers, `+Y` back of hand, `-X` right thumb / `+X` left thumb) via `Platform.compute_hand_tracker_palm_basis()` — prioritizing the 3D anatomical wrist+knuckle triangle (`ZenoHandVisual.palm_basis_from_joints`) and converting Godot's `SkeletonProfileHumanoid`-adjusted `XRHandTracker` basis via `ZenoHandVisual.humanoid_joint_to_palm_basis()` when `HAND_JOINT_FLAG_ORIENTATION_VALID` holds — computes forward finger vector (`-basis_world.z`), gimbal-free wrist roll (`ZenoGeometry.compute_twist_roll_deg`, thumb axis palm `-X` right / `+X` left), per-finger `curls` (`compute_hand_tracker_curls`), applies pinch hysteresis (`thumb_tip <-> index_tip <= 0.032 m` on, `>= 0.050 m` off, or `hand_interaction_ext` `trigger >= 0.65` / `<= 0.35`), and checks grasp (`palm <-> middle_tip <= 0.075 m` or `grip >= 0.50`). If hand tracking drops, returns `tracked = false` without falling back to physical `XRController3D`. When `is_xr_active == false` (Desktop Simulator), returns `source = "hand_tracking_sim"` using the virtual controller position.
- When locked to `CONTROLLER` in XR: reads ONLY physical `XRController3D` pose, `"forward_world"` aim direction, `trigger` hysteresis (`>= 0.65` on, `<= 0.35` off), `grasp` (`grip > 0.50 or trigger > 0.60 or not is_xr_active`), `basis_world`, finger `curls` (`compute_controller_curls(trigger, grip)`), and gimbal-free roll (`ZenoGeometry.compute_twist_roll_deg`, aim-pose `+Y` = thumb axis; raw `rotation_degrees.z` is never used).
- During `ROUND_PLAY`, if enabled inputs report `tracked = false` continuously for `>= 2.5 s` (`_input_lost_timer_s` in `main.gd`) on exercises where `active_mechanic.requires_hand_tracking()` is `true`, the session cleanly pauses with `PauseReason.INPUT_LOST` and prompts the player to restore tracking or switch input safely outside active play. Exercises that rely purely on head tracking (`HorizonGazeMechanic`, `requires_hand_tracking() == false`) bypass `AutoPauseMonitor` and `INPUT_LOST` so controllers can rest in lap or remain off.

### 4.2 Menu Laser Beams & Zero Raycasting During Gameplay
- `Main.is_ui_raycast_enabled()` returns `GameFlow.current_state != ZenoEnums.AppState.ROUND_PLAY`.
- Outside `ROUND_PLAY`, `Platform.get_ui_pointer_ray()` builds finite UI pointer rays for **both** `CONTROLLER` (controller aim pose) and `HAND_TRACKING` (prioritizing optical `XRHandTracker` ergonomic shoulder-to-hand vector anchored at `INDEX_FINGER_PHALANX_PROXIMAL` -> `PALM` -> `WRIST` with exponential smoothing in `Main`, falling back to `hand_interaction_ext` only if `ht == null`). Both `LeftMenuRay` and `RightMenuRay` render dynamically sized world-space beams (`ZenoWorldUI.peek_pointer_ray()`), arbitrating `_active_ui_hand` cleanly and debouncing primary clicks (`0.22 s` cooldown via `_handle_ui_primary_action`).
- Menu laser meshes (`left_menu_ray`, `right_menu_ray`) and `ZenoWorldUI._pointer_dot` are strictly hidden throughout `ROUND_PLAY`, enforcing genuine 3D spatial contact.

---

## 5. Safety Monitors (`SafetyMonitors`)

1. **`AutoPauseMonitor` (`lap_distance_threshold_m = 0.15 m`, `hold_duration_seconds = 2.0 s`):**
   - Triggers `PauseReason.AUTO_PAUSE_LAP` (`"Hands rested in lap for 2 seconds. Take a breather!"`) when all enabled hands rest within `0.15 m` of `lap_point_from_chest_m` continuously for `2.0 s`, OR when tracking drops after the hand was last seen in the lower zone (`y <= -0.15 m` below chest — solves Quest/PICO downward FoV tracking loss on knees).
   - `GameFlow.pause_session()` automatically activates real-world Passthrough (`Platform.set_passthrough(true)`) on `AUTO_PAUSE_LAP` when supported by headset blend modes, and turns it back off (`Platform.set_passthrough(false)`) on resume, finish, or return to main menu.
2. **`LeanMonitor` (class defaults `0.22 m` / `0.50 s`; runtime in `Main` `0.28 m` / `0.75 s`):**
   - Whenever `abs(head_local_x - seat_anchor_local_x) > lean_threshold_m` continuously for `hold_seconds` during `ROUND_PLAY`, resets the monitor and pauses the session with `PauseReason.LEAN_WARNING` (`"Please return to a centered, upright seated posture."`). (`EventBus.safety_cue` is used for non-pausing in-round guidance such as `HorizonGazeMechanic`'s `"Turn your head a little slower"`.)
3. **Manual Pause & System Menu (`main.gd` + `ZenoPauseGesture`):**
   - Manual pause: controllers press **any face button `A / B / X / Y`** (or the menu button) during `ROUND_INTRO/PLAY/OUTRO` (`Main._on_xr_button_pressed`); while paused `A/X`, trigger and `B/Y` resume (B/Y never drops a paused workout to the menu). Hand tracking uses a forgiving **time-out "T" gesture** (`ZenoPauseGesture`, `godot/core/pause_gesture.gd`): one hand's fingers point up (`finger_dir.y >= 0.55`) with the fingertip (`palm + 0.08 m`) within `0.12 m` of the other, roughly flat (`|finger_dir.y| <= 0.55`), near-perpendicular (`|dot| <= 0.55`) hand, both palms in front of the chest (`z >= 0.06 m`, `-0.18 <= y <= 0.45 m`), held `0.50 s` (decays `2×` when broken) while both hands are hand-tracked during `ROUND_INTRO/PLAY/OUTRO` -> `PauseReason.MANUAL`. A `"Pausing… N%"` `Label3D` floats above the hands while holding; after firing (and on entering/resuming a round) the T must be released once before it can fire again. Palm-to-face + pinch is avoided because PICO/Quest reserve it for the system menu. `Platform.app_focus_lost` (OpenXR `session_visible` / `session_loss_pending`) and Android `NOTIFICATION_APPLICATION_PAUSED` pause an active round with `PauseReason.SYSTEM_MENU`. While paused in hand tracking, only pinching the `Resume Workout` button resumes (controllers may still trigger anywhere or press menu); the hand-tracking `MANUAL` message says so and the round HUD pause button reads `"Pause: make a T"` / `"Jeda: tangan T"` (controllers: `"Pause: A/B"` / `"Jeda: A/B"`). Resting both hands in the lap for `2 s` (`AutoPauseMonitor`) is the second hands-free pause.
4. **`RestReminderMonitor` (`7.0–10.0 min`, default `8.0 min`):**
   - Triggers a restorative break prompt (`PauseReason.REST_REMINDER`, `"Time for a quick breather — relax your shoulders and neck."`). (Real-world Passthrough toggling in `GameFlow.pause_session()` is currently bound specifically to `AUTO_PAUSE_LAP`.)

---

## 6. Local JSON Persistence (`SaveServiceClass`)

- Stores 4 JSON files under `user://` (with automatic fallback to `/tmp/zenofit_userdata/` in headless/sandbox environments):
  - `calibration_profile.json`
  - `settings.json` (`language` `"en"` / `"id"`, `display_refresh_hz` `72` / `90`, `difficulty`, `hand_mode`, `input_mode`, `haptics_enabled`, `haptic_intensity`, `audio_volume`, `rest_reminder_minutes`, `hud_distance_m`, `hud_scale`, `target_distance_offset_m`)
  - `sessions.json` (rolling up to `30` sessions storing `dateUtc`, `mode`, `inputMode`, `difficulty`, `durationSeconds`, `hits`, `misses`, `accuracyPercent`, `score`, `rank`, `isNewPersonalBest`)
  - `personal_best.json` (`overall_best_score`, `overall_best_rank`, per-mode/exercise `records` keyed by `"quick_break"` or `"ex_<id>"`, plus `get_weekly_stats()`)
- Includes `delete_all_saved_data()` accessible directly from Settings.
