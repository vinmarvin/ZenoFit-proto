# 01 — Architecture & How ZenoFit v1.0 Works

> **Entry Scene:** [`godot/main.tscn`](../../../godot/main.tscn) (`Main` extending `XROrigin3D`, attached script [`godot/main.gd`](../../../godot/main.gd)).
> **Detailed Specs:** [`berkas/GodotDocs/AI-Spec/00-README.md`](../AI-Spec/00-README.md) (1:1 Code ↔ Spec Traceability Matrix).

---

## 1. High-Level System Architecture & Scene Tree

```mermaid
flowchart TD
    Main["Main (XROrigin3D - godot/main.gd)"] --> Autoloads["Autoloads: EventBus, Platform, SaveService, GameFlow"]
    Main --> Env["DojoEnvironmentLoader (Environment.glb)"]
    Main --> Mascot["FloatingMascotCoach (Zeno_WithTexture.glb)"]
    Main --> UI["ZenoWorldUI + DojoPanel3D (UI.pdf Dark-Sage Glass)"]
    Main --> Cal["CalibrationController (3-Step Seated Envelope)"]
    Main --> Safety["SafetyMonitors (AutoPause, Lean, RestReminder)"]
    Main --> Arena["SessionArena -> Active MechanicBase"]
    Arena --> Timed["7 Timed Mechanics (BoardSmash..HorizonGaze)"]
    Arena --> TwoSet["TwoSetTensionMechanic (4 Two-Set Exercises)"]
    Timed --> BoardProp["KarateBoardProp (KarateBoard.glb)"]
    TwoSet --> DirTwoSet["DirectionalTwoSetMechanic (Press, Curl, LateralRaise)"]
    TwoSet --> ArmCircles["ArmCirclesMechanic (Side Y-Z Plane)"]
    DirTwoSet --> TensionGuide["MechanicalTensionGuide (Catmull-Rom / Torus)"]
    ArmCircles --> TensionGuide
    Autoloads --> Core["Core: ZenoI18n, ZenoEnums, SpecSpace, BodyFrame, ComfortProfile, DifficultyPreset, ZenoGeometry, MechanicsMath, SessionDraw, ZenoScoring, AdaptiveTempo"]
```

### Scene Tree Composition (`godot/main.tscn` + Runtime Nodes)
- **Static scene nodes (`main.tscn`, visible in the editor Scene dock, bound via `@onready` in `main.gd`):** `XRCamera3D`, `LeftController` (`tracker = &"left_hand"`), `RightController` (`tracker = &"right_hand"`), `WorldEnvironment`, `DirectionalLight3D` (`shadow_enabled = false`), `StaticSeatedReferencePlatform` (`floor_platform`, hidden automatically once `Environment.glb` loads), `SessionArena` (`arena_root`), `FloatingMascotCoach` (`mascot_coach`), `WorldUI` (`world_ui`), `LeftHandModel` / `RightHandModel` (`left_tip_visual` / `right_tip_visual`, `ZenoHandVisual`), `LeftMenuRay`, and `RightMenuRay` (hidden by default, per-ray unshaded alpha materials).
- **Runtime-only content:** `ZenDojoEnvironment` (`dojo_env_root`, loaded by `DojoEnvironmentLoader` in `Main._ready()` and inserted right after `StaticSeatedReferencePlatform`), the hand GLB rigs (`ZenoHandVisual.setup()`), Zeno's mascot hierarchy (`FloatingMascotCoach._build_mascot_hierarchy()`), all `WorldUI` panels (rebuilt per `AppState`), and every mechanic target/VFX under `SessionArena`. Inspect these while the game runs via the editor's **Scene → Remote** tab.
- **Init order:** `Main._enter_tree()` runs `Platform.initialize_platform()` and applies audio/haptics/refresh settings *before* any child `_ready()`, because `WorldUI._ready()` reads `Platform.is_xr_active`. `Main._ready()` then loads the dojo, sets up hands/rays, connects signals, and calls `GameFlow.complete_boot()`.

### Key Autoloads (`godot/project.godot`)
- `EventBus` (`autoload/event_bus.gd`): Decoupled signal bus exposing 11 signals (`state_changed`, `round_started`, `round_ended`, `target_hit`, `target_missed`, `session_paused`, `resume_countdown_tick`, `safety_cue`, `mascot_poked`, `mascot_demo_requested`, `language_changed`).
- `Platform` (`autoload/platform.gd`): Isolates OpenXR initialization (`Reference Space = Local / Seated`), controller-only pose sampling (`sample_input_pose(hand, ctrl)`; hand tracking is not supported), controller UI pointer ray construction (`get_ui_pointer_ray(hand, ctrl)`), controller haptics (`play_haptic_light_touch`, `play_haptic_light_strike`, `play_haptic_solid_strike`), Passthrough blend mode (`set_passthrough`), recenter signaling (`tracking_origin_recentered`), gameplay SFX via `play_sfx(key, streak, from_position_s)` / `stop_sfx(key, fade_s)` — recorded OGG samples from `godot/assets/audio/sfx/` listed in `SFX_SAMPLE_PATHS` (`wood_crack` = `WoodHit.ogg`, `orb_charge` = `OrbCharge.ogg`) with procedural WAV fallbacks, plus procedural `bell_ring`, `chime`, `gong`, `menu_click`, `miss; mechanics call them through `MechanicBase._play_sfx()` / `_stop_sfx()`, and `Main` calls `MechanicBase.stop_sustained_audio()` whenever `ROUND_PLAY` is left, and looped OGG background music (`play_music(track)` / `stop_music()`, `0.8 s` cross-fade, volume = `audio_volume` x `MUSIC_GAIN 0.55`). `Main._on_flow_state_changed()` picks the track via `ZenoMusic.track_for_state()` ([`godot/core/music_director.gd`](../../../godot/core/music_director.gd)): `MainMenu_BGM` on menu screens, `Workout_Play` for the whole session (rounds + pause), `Workout_Complete` looping on Results.
- `SaveService` (`autoload/save_service.gd`, `SaveServiceClass`): Local JSON read/write (`calibration_profile.json`, `settings.json`, `sessions.json`, `personal_best.json`) under `user://` with automatic `/tmp/zenofit_userdata/` fallback in sandboxed/headless runs.
- `GameFlow` (`autoload/game_flow.gd`, `GameFlowController`): State machine across 16 `ZenoEnums.AppState` values driving the 11-screen flow (boot goes straight to `MAIN_MENU`) (including pre-game `MODE_SELECT` for `WorkoutMode.STANDARD` vs `WorkoutMode.ENDLESS`), `hud_distance_m` (`1.30–2.20 m`), `hud_scale` (`0.85–1.20x`), & `target_distance_offset_m` (`-0.10 .. +0.25 m`) persistence, `Quick Break` playlist across **11 curated exercises** (5-round Standard or continuous Endless batches via `SessionDraw.draw_endless_quick_break_batch`), explicit rep/two-set round completion (`require_explicit_round_completion` / `complete_active_round()`), and score/rank/personal-best aggregation (strictly skipped in `ENDLESS` mode).

---

## 2. Per-Frame Execution Pipeline (`Main._process`)

1. **Desktop Simulator Input (`_handle_desktop_simulator_input`, Non-XR only):** Updates virtual head pose (`xr_camera`), virtual left/right hand positions (`Q` / `E` + mouse + wheel depth; rendered as `ZenoHandVisual` hands facing the camera yaw), and simulated wrist roll (`[` / `]`) when `Platform.is_xr_active == false`.
2. **Stationary `BodyFrame` Guard (`_sync_xr_camera_body_frame`):** Rebuilds `GameFlow.body_frame` strictly once on initial valid XR camera pose (`_has_initial_xr_pose`), during Calibration Step 1 (`SEAT_ANCHOR`), or on explicit View Recenter (`_recenter_seated_view`: `Recenter` button, or a thumbstick click `primary_click` handled in `_on_xr_button_pressed` while on `MAIN_MENU` only) — NEVER per frame during gameplay or menu browsing. `_sync_dojo_floor_transform()` keeps `dojo_env_root` and `floor_platform` anchored at `BodyFrame` local `(0.0, -0.68, 0.0)`.
3. **Controller Pose Sampling (`_update_tracked_poses`):** Calls `Platform.sample_input_pose(hand, ctrl)` for both held controllers (finite `"forward_world"` orientation and `"trigger"` press hysteresis), debouncing UI primary actions (`0.22 s` cooldown via `_handle_ui_primary_action`), transforms both palm/handle and `0.10 m` hand-strike positions (`ZenoGeometry.HAND_STRIKE_REACH_M`) into chest-relative `SpecSpace`, places the `ZenoHandVisual` hands (`place_from_controller()` thumb-up fist around the grip) and smooths their finger `curls` from the pose sample, and computes smoothed velocities with `0.08 s` dropout hold (`TRACKING_VELOCITY_HOLD_S`).
4. **Menu Laser vs. Gameplay Anti-Cheat:** Checks `is_ui_raycast_enabled()` (`GameFlow.current_state != ZenoEnums.AppState.ROUND_PLAY`). Outside `ROUND_PLAY`, renders dynamically aligned `LeftMenuRay` and `RightMenuRay` controller beams using `Platform.get_ui_pointer_ray()` (controller aim pose) and `ZenoWorldUI.peek_pointer_ray()`. Hides both rays and `ZenoWorldUI._pointer_dot` throughout `ROUND_PLAY`, and keeps `arena_root` hidden outside `ROUND_INTRO / ROUND_PLAY / ROUND_OUTRO` (including while `PAUSED`).
5. **Round Logic, Safety & VFX (`ROUND_PLAY`):**
   - Advances `GameFlow.advance_round_timer(delta)`.
   - Ends rounds via `_step_round_end()`: rep-based mechanics (`is_rep_based()`) end `ROUND_END_GRACE_S = 0.6 s` after `is_exercise_completed()`; timed ones (Board Smash, Orbit Flow) end only after `GameFlow.round_winding_down` (clock at `0`) AND `has_pending_interaction() == false` (last object hit or missed), with `GameFlow.WIND_DOWN_MAX_SECONDS = 4.5 s` as fallback. `ROUND_PLAY -> ROUND_OUTRO` clears the arena so the rest is UI-only.
   - Evaluates `SafetyMonitors` in order:
     - `AutoPauseMonitor`: `2.0 s` hands-in-lap (`<= 0.15 m`) or lower-zone (`y <= -0.15 m`) tracking drop -> `PauseReason.AUTO_PAUSE_LAP` (auto-enables Passthrough if supported).
     - `INPUT_LOST`: in XR, if any enabled hand reports `tracked == false` continuously for `>= 2.5 s` (`_input_lost_timer_s >= 2.5`) -> `PauseReason.INPUT_LOST`.
     - `LeanMonitor` (`0.28 m` / `0.75 s` in `Main`): `|head_local_x - seat_anchor_local_x| > 0.28 m` for `0.75 s` -> pauses with `PauseReason.LEAN_WARNING`.
     - `RestReminderMonitor`: `7.0–10.0 min` (default `8.0 min`) -> `PauseReason.REST_REMINDER`.
     - Manual pause: controller face buttons `A / B / X / Y` or the menu button -> `PauseReason.MANUAL`; OpenXR focus loss (`Platform.app_focus_lost`) or Android app pause -> `PauseReason.SYSTEM_MENU`.
   - Feeds `active_mechanic.set_strike_kinematics(...)` (palm→knuckle `0.10 m` strike points), sets `active_mechanic.hand_grip_world = [left/right ZenoHandVisual.get_grip_world() or null]` (fist cavity for held props; `HAND_POSE_GRIP` → `GRIP_CURLS`), ticks `active_mechanic.update_mechanic(...)`, checks `active_mechanic.has_two_set_completion() and active_mechanic.is_exercise_completed()` to finish the round via `GameFlow.complete_active_round()`, and spawns hand/strike-point motion trails (`speed >= 0.35 m/s`) plus floating `Label3D` score popups (`_spawn_hit_burst_vfx`).
6. **Mascot, Spatial UI & Ray Routing:** Updates `FloatingMascotCoach` (FoV-safe anchor `<= 23°` + live procedural demos for all 11 exercises), updates `ZenoWorldUI` (world-locked inside `BodyFrame` at `hud_distance_m` and `hud_scale`), and routes UI pointer rays only when `is_ui_raycast_enabled()` is `true`.

---

## 3. `MechanicBase` & 11-Exercise Class Architecture

### Autoload-Safe Pattern & Shared Helpers (`godot/mechanics/mechanic_base.gd`)
When headless acceptance tests run with `godot -s res://tests/run_acceptance_tests.gd`, Godot does not mount project autoloads as global compile-time identifiers. `MechanicBase` resolves `GameFlow`, `Platform`, and `EventBus` dynamically from `arena_root.get_tree().root` (`_gf()`, `_plat()`, `_eb()`) with local `RoundScoreTracker` / `AdaptiveTempo` fallbacks when detached from a scene tree.

Every exercise subclass inherits `MechanicBase` and reuses:
- **Scoring & feedback:** `_record_hit_and_notify()`, `_record_direct_hit_and_notify()`, `_record_miss_and_notify()`, `_play_haptic()`, `_emit_safety_cue()`.
- **Ergonomic & lifecycle helpers:** `get_effective_hit_radius()` (controller-only: returns the authored radius), `get_target_distance_offset_m()` / `apply_target_distance_offset()` (rebuilds/repositions targets live when resuming from Pause -> Settings), `requires_hands()` (`false` for `HorizonGazeMechanic`), `uses_hand_strike()` (`true` for `BoardSmashMechanic`), `get_hand_pose_override()` (`HAND_POSE_NONE/FIST/CUP`; Board Smash = fist, Wide Split = cup/fist), `set_strike_kinematics()`, `pick_hand_for_spawn()`, `_set_node_world_pos()`, `_set_node_world_rot()`, `_retire_node()`.
- **Shared procedural visuals & VFX (`SHADOW_CASTING_SETTING_OFF`):** `create_glow_orb()`, `create_target_box()`, `create_glow_ring()`, `create_lantern_prop()`, `create_dial_prop()`, `create_aim_beam()`, `spawn_hit_vfx()`, `spawn_prime_vfx()`, and `spawn_celebration_vfx()`.

### 11-Exercise Inheritance Hierarchy
- **Timed Rhythm-Flow Exercises (`7` direct `MechanicBase` subclasses, `30.0 s` / `45.0 s`):**
  - `BoardSmashMechanic` (`board_smash/board_smash.gd`) — Seated bare-hand karate board breaking (`front`, `reach`, `cross`, `high`, `hook`, `uppercut`) with a swept `0.10 m` palm→knuckle strike segment that must reach the board plane shattering plain `KarateBoardProp` boards (no batons, no arrows).
  - `WideSplitMechanic` (`wide_split/wide_split.gd`) — `0.45 s` chi gather at `ChiOrbProp` (`mechanics/chi_orb_prop.gd`, `orb_of_chi.glb`, particles when full) + `20°` scapular split shattering twin plain-wood `KarateBoardProp`; drives cup/fist hand poses via `get_hand_pose_override()`.
  - `SkyReachMechanic` (`sky_reach/sky_reach.gd`) — Lift & Release Sky Lantern (low scoop above the desk zone -> lift to an overhead sky ring at `75°` arm elevation, gaze `<= 72°` -> `0.40 s` hold).
  - `OrbitFlowMechanic` (`orbit_flow/orbit_flow.gd`) — Tilted `25°` Zen table plane mirrored shoulder circles with on-ring sparks, a nitrided-steel `Handpan.glb` under each ring (`HandpanProp`: 8 tone fields at their measured angles glow through a soft emission mask and play `handpan_0..7` when stroked, light up with progress; right pan a geometric mirror; rings spaced so the pans never touch; 12-bead progress ring only as fallback), signed-angle anti-cheat & cadence band.
  - `WristTwistMechanic` (`wrist_twist/wrist_twist.gd`) — Steady forearm + wrist roll turning a painted `ChineseFan.glb` folding fan per hand (`TessenProp`: 11 wedges folded about the pivot, held in the fist via `place_in_grip()`, ghost fan at the target, per-hand lock with `fan_snap`; dials only as fallback) (`±target_deg`).
  - `TorsoTwistMechanic` (`torso_twist/torso_twist.gd`, **Level B**) — Chest guard + head-torso yaw sync toward side `KarateBoardProp`.
  - `HorizonGazeMechanic` (`horizon_gaze/horizon_gaze.gd`, **Level B**) — Hands-free 6DoF head-gaze scan (`<= 60°/s` smoothed, `9.5°` tol, `1.0 s` dwell) with reticle + 12-tick lantern progress ring.
- **Two-Set Mechanical Tension Exercises (`4` subclasses extending `TwoSetTensionMechanic` (`2 × 10` single / `2 × 6` Quick Break reps via `get_reps_per_set()`, `1.6 s` transition, `0.12 m` base tolerance, `>= 0.65` quality bonus)):**
  - `DirectionalTwoSetMechanic` (polyline Catmull-Rom `MechanicalTensionGuide` with `1.0 s / 0.6 s / 2.0 s` tempo bead + anti-spam full-range rep state machine: arm at `progress <= 0.15`, score at `>= 0.88` after `>= 0.35 s` in-corridor travel; each hand independent, hand-named rejects, "bring the other hand up" waiting hint, `[Rep]` device log via `_rep_log`; held swords on `get_hand_grip_world()` with `HAND_POSE_GRIP`):
    - `ShoulderPressMechanic` (`shoulder_press/shoulder_press.gd`) — Vertical overhead press holding the rope grips of a bell-rope rig (`BellRopeRig`, `mechanics/bell_rope_rig.gd`, model `BellRig.glb`; grips tinted Mint/Amber, snapped to the fist with `set_handle_axis(hand, grip.basis.y)`) (`Set 1: Upward` press, `Set 2: Downward` pull rings the bell).
    - `BicepCurlMechanic` (`bicep_curl/bicep_curl.gd`) — Curved curl arc holding red-oak `Bokken.glb` swords (`WoodenSwordProp`, ghost-sword end target) (`Set 1: Flexion`, `Set 2: Extension`).
    - `LateralRaiseMechanic` (`lateral_raise/lateral_raise.gd`) — Straight-arm lateral raise arc holding white-oak `Bokken.glb` swords (`WoodenSwordProp`) (`Set 1: Raising`, `Set 2: Lowering`).
  - `ArmCirclesMechanic` (`arm_circles/arm_circles.gd`) — Side-plane (`"yz"`) circular `MechanicalTensionGuide` + wooden `MeditationHoop.glb` hoop framing each ring (`MeditationHoopProp`) + 4 on-ring checkpoint orbs per arm + signed-direction validation + `>= 70%` sweep / `>= 0.9 s` per circle anti-spam; each arm progresses and banks its own circle, so both arms circle together without lock-step (`Set 1: Forward`, `Set 2: Backward`).

---

## 4. `KarateBoardProp` Fracture Pipeline (`godot/mechanics/karate_board_prop.gd`)

1. `setup_board(accent_color, slash_dir)`: Instantiates `res://assets/KarateBoard.glb` (with `GLTFDocument` buffer fallback via `_load_raw_glb`), disables shadow casting, tints board/fracture surfaces full-color (`Mint` left / `Amber` right, deduplicated per board and cleared in `NOTIFICATION_PREDELETE`), locates `Board_Intact`, `Board_Half_Left`, `Board_Half_Right`, `Splinter_1..6`, and `AnimationPlayer`, and attaches 4-edge glowing rim strips; an unshaded ivory `ChevronIndicator` is only built when `slash_dir != "none"` (Board Smash always passes `"none"`).
2. `set_intact_state()`: Displays `Board_Intact` and hides fracture halves and splinters.
3. `trigger_break()`: Hides `Board_Intact`, reveals halves & splinters, plays the non-looping `Break` animation (`0.60 s`), and frees the node cleanly after `0.65 s` via `SceneTreeTween`. Used by `BoardSmashMechanic`, `WideSplitMechanic`, and `TorsoTwistMechanic`.

---

## 5. `DojoPanel3D` & `ZenoWorldUI` Spatial UI Pipeline (`godot/ui/`)

- **`DojoPanel3D` (`dojo_panel_3d.gd`):** Binds a transparent `SubViewport` onto an unshaded `QuadMesh` (`cull_mode = CULL_DISABLED`, shadow casting OFF). `intersect_ray(origin, dir)` transforms the ray into panel local space (`global_transform.affine_inverse()`, valid hit distance `0.05 < t <= 6.0 m`), maps `[-w/2, +w/2] × [-h/2, +h/2]` onto `viewport_px`, and pushes synthetic `InputEventMouseMotion` / `InputEventMouseButton` events directly into `SubViewport.push_input()`.
- **`ZenoWorldUI` (`world_ui.gd` + `core/i18n.gd`):** Builds the 11-screen *Dark-Sage Glassmorphism* flow (`UI.pdf`) inside `BodyFrame` at `hud_distance_m` and `hud_scale`, localized in English (`"en"`) and Bahasa Indonesia (`"id"`) via `ZenoI18n` with live rebuild on language switch (`Main Menu` and `Settings -> Language & HUD`). Automatically switches `Exercise Library` to a compact 4-column grid when displaying `> 8` items (fitting all 11 cards cleanly), renders the optional dumbbell guidance card on `Exercise Preview` (`Shoulder Press`, `Bicep Curl`, `Arm Circles`), displays live `Set X / 2` rep text in the compact round HUD, and offers `Controllers Back — Resume` when paused due to `INPUT_LOST`.

---

## 6. Adding a New Curated Exercise Cleanly

1. Add the enum ID and localized EN/ID user-facing strings via `ZenoI18n.pick(...)` (`title`, `tagline`, `area`, `cue`, `preview_steps`, `category`, `safety_level`, plus `get_exercise_dumbbell_note()` if applicable) in [`godot/core/enums.gd`](../../../godot/core/enums.gd). Keep Indonesian strings concise so cards never overflow `DojoPanel3D` (`I18N-ID-RESIZE`), and do NOT expose internal debug IDs like `M01..M10` in UI strings.
2. Place pure math + anti-cheat helpers in [`godot/core/mechanics_math.gd`](../../../godot/core/mechanics_math.gd) (or extend `TwoSetTensionMechanic` / `DirectionalTwoSetMechanic` + `MechanicalTensionGuide` for two-set exercises).
3. Register the ID in `SessionDraw.get_all_exercises()` ([`godot/core/session_draw.gd`](../../../godot/core/session_draw.gd)) and map it in `Main._instantiate_exercise()` ([`godot/main.gd`](../../../godot/main.gd)).
4. Implement the `MechanicBase` subclass under `godot/mechanics/<name>/` and add a matching procedural demo pose branch in `FloatingMascotCoach._animate_joints()` ([`godot/mascot/floating_mascot_coach.gd`](../../../godot/mascot/floating_mascot_coach.gd)).
5. Add pure-math and live-instantiation assertions in [`godot/tests/test_acceptance_suite.gd`](../../../godot/tests/test_acceptance_suite.gd).
6. Refresh the Godot class cache (`godot --headless --xr-mode off --path godot --import`), run `run_acceptance_tests.gd`, and update [`AI-Spec/`](../AI-Spec/00-README.md) 1:1.
