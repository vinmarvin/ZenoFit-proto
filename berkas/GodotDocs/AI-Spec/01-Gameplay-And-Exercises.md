# 01 — Gameplay Loop, Scoring, Tempo & 11 Curated Exercises

> **Sources of Truth:** `godot/autoload/game_flow.gd`, `godot/core/enums.gd`, `godot/core/session_draw.gd`, `godot/core/difficulty_preset.gd`, `godot/core/scoring.gd`, `godot/core/adaptive_tempo.gd`, `godot/core/mechanics_math.gd`, `godot/main.gd`, and `godot/mechanics/*`.

---

## 1. Core Loop & Session Modes (`Hybrid Rhythm-Flow`)

### 1.1 Round Timing Constants (`GameFlowController`)
- `ROUND_INTRO_SECONDS = 3.0` (`ZenoEnums.AppState.ROUND_INTRO` — previews exercise & demonstrates movement via Zeno)
- `SINGLE_EXERCISE_SECONDS = 45.0` (single timed exercise chosen from `Exercise Library`)
- `QUICK_BREAK_ROUND_SECONDS = 30.0` (per timed round inside a 5-round `Quick Break` mix)
- `ROUND_OUTRO_SECONDS = 2.0`
- `RESUME_COUNTDOWN_SECONDS = 3.0` (graceful resume ramp after pause)
- **Round Pacing — Timed vs. Rep-Based (`ZenoEnums.is_timed_exercise`, `get_rep_goal`, `get_two_set_reps`, `MechanicBase.is_rep_based`):**
  - **Timed** (only `BOARD_SMASH`, `ORBIT_FLOW`): `round_timer_s` counts down `45 s` / `30 s`. At `0` the round enters **wind-down** (`GameFlow.round_winding_down = true`, still `ROUND_PLAY`): `MechanicBase.begin_wind_down()` stops new spawns, the live object resolves normally (Board Smash: last hit or miss, `has_pending_interaction()` = board in flight), then `Main._step_round_end()` waits `ROUND_END_GRACE_S = 0.6 s` (break animation / VFX) and calls `GameFlow.complete_active_round()`. Hard fallback `WIND_DOWN_MAX_SECONDS = 4.5 s`. HUD timer reads `"Last one!"` / `"Terakhir!"` during wind-down.
  - **Rep-based** (no visible timer, HUD shows `done/total` reps and a rep progress bar; Pause shows `REPS DONE`): `require_explicit_round_completion = active_mechanic.is_rep_based()` in `Main._on_round_started()`. Single-set goals (single / Quick Break): `WIDE_SPLIT 12/8`, `SKY_REACH 10/6`, `WRIST_TWIST 12/8`, `TORSO_TWIST 10/6`, `HORIZON_GAZE 10/6` (`MechanicBase._count_rep()` on every success; spawning stops at the goal). Two-set exercises: `2 × 10` single / `2 × 6` Quick Break (`TwoSetTensionMechanic.get_reps_per_set()`). The round ends `0.6 s` after `is_exercise_completed()`; hidden `REP_ROUND_SAFETY_CAP_SECONDS = 180 s` prevents a Quick Break deadlock. Goals are sized to roughly match the old `45 s` / `30 s` rounds.
  - **Clean rest:** `Main._on_flow_state_changed()` calls `active_mechanic.clear_arena()` on `ROUND_PLAY -> ROUND_OUTRO`, so the `2 s` outro (rest) and the next intro show only UI. Desktop `N` / `Next` uses `GameFlow.skip_current_phase()`.

### 1.2 Curated Playlist & Category Filters (`SessionDraw`)
`SessionDraw.get_all_exercises()` registers **11 curated exercises** grouped into 3 body-focus categories (`ZenoEnums.ExerciseCategory`):
- **Active (5):** `BOARD_SMASH` (1), `WIDE_SPLIT` (2), `SHOULDER_PRESS` (8), `BICEP_CURL` (9), `LATERAL_RAISE` (11)
- **Mobility (4):** `SKY_REACH` (3), `ORBIT_FLOW` (4), `WRIST_TWIST` (5), `ARM_CIRCLES` (10)
- **Posture (`Level B` safety, 2):** `TORSO_TWIST` (6), `HORIZON_GAZE` (7)

`SessionDraw.draw_quick_break_mix(previous_lineup, rng)` guarantees:
1. Exactly **5 distinct exercises** with at least 1 exercise from each category (`ACTIVE`, `MOBILITY`, `POSTURE`).
2. Down-weights exercises present in `previous_lineup` (`0.5` vs `1.0`).
3. Caps `Level B` (`TORSO_TWIST`, `HORIZON_GAZE`) at `<= 2` rounds and arranges the sequence via `_arrange_without_consecutive_level_b()` so two `Level B` rounds NEVER appear back-to-back.

---

## 2. Difficulty Presets, Scoring & Adaptive Tempo

### 2.1 Difficulty Tiers (`DifficultyPreset`)
All presets enforce `reach_factor_k <= ComfortProfile.MAX_REACH_FACTOR_K (0.85)`:

| Constant / Tunable | Gentle (`gentle.tres`) | Standard (`standard.tres`) | Active (`active.tres`) |
| :--- | :---: | :---: | :---: |
| `reach_factor_k` | `0.60` | `0.75` | `0.85` |
| `target_radius_m` | `0.12` | `0.10` | `0.085` |
| `start_tempo_bpm` | `50.0` | `60.0` | `70.0` |
| `max_tempo_bpm` | `70.0` | `80.0` | `90.0` |
| `target_lifetime_beats` | `3` | `2` | `2` |
| `reach_elevation_phi_deg` | `35.0` | `45.0` | `52.0` |
| `orbit_radius_m` | `0.14` | `0.18` | `0.22` |
| `orbit_cadence_hz` | `0.55` | `0.75` | `0.90` |
| `wrist_target_deg` | `45.0` | `55.0` | `65.0` |

### 2.2 Scoring & Ranks (`ZenoScoring`)
- `BASE_HIT_POINTS = 100`
- `MAX_TIMELINESS_BONUS = 50`: `timeliness = clampf(1.0 - t_hit_s / lifetime_s, 0.0, 1.0)`, `speed_bonus = floor(50 * timeliness)`
- `SOLID_STRIKE_BONUS = 25` (e.g., solid punch in `Board Smash`, dual split completion, golden lantern catch, high-tension two-set rep)
- `TwoSetTensionMechanic` Bonus: reps achieving tension quality ratio `>= 0.65` earn `is_solid = true` (`+25` solid bonus) plus `extra_bonus = +35` (`lifetime_s = 3.0 s`).
- `OrbitFlowMechanic` Direct Scoring: awards `130` base points when cadence stays within `±30%` runtime band (or `100` otherwise) via `record_direct_points()`.
- **Hand-Tracking Radius Tolerance (`MechanicBase.get_effective_hit_radius`):** Adds `+0.025 m` to `base_radius_m` whenever `active_input_mode == ZenoEnums.InputMode.HAND_TRACKING`.
- `DEFAULT_COMBO_CAP = 20`: multiplier `1.0 + min(streak_before, 20) / 20.0` (`1.0x .. 2.0x`, e.g., streak `10` = `1.5x`). Total points per hit = `floor(base_points * multiplier)`.
- **Accuracy Rank (`ZenoScoring.compute_rank`):**
  - `>= 90.0%` -> **`S+`**
  - `>= 75.0%` -> **`S`**
  - `>= 55.0%` -> **`A`**
  - `>= 35.0%` -> **`B`**
  - `< 35.0%` -> **`C`**

### 2.3 Adaptive Tempo (`AdaptiveTempo`)
- Evaluates rolling window of `DEFAULT_WINDOW_SIZE = 8` target outcomes:
  - Accuracy `>= 0.85` -> `current_bpm = min(max_bpm, current_bpm + 5.0)`
  - Accuracy `< 0.60` -> `current_bpm = max(40.0, current_bpm - 5.0)`
  - Beat interval: `60.0 / current_bpm` s.

---

## 3. Summary of the 11 Curated Exercises (`ZenoEnums`)

| ID | Name | Category | Target Area | Safety | Mode / Sets | Prop / Visual | Primary Kinematics & Anti-Cheat |
| :-: | :--- | :--- | :--- | :---: | :--- | :--- | :--- |
| 1 | **Board Smash** | Active | Arms & Chest | Level A | Timed (`30s` / `45s`) | Plain `KarateBoard.glb` (Mint/Amber tint, no arrows) + bare hands | Swept hand-strike segment (`ZenoGeometry.check_valid_strike_hit`, `HAND_STRIKE_REACH_M = 0.10 m`, `HAND_STRIKE_RADIUS_M = 0.06 m` + board-step compensation), strike speed (`>= 0.18 m/s`, `z >= 0.16 m`), and natural strike-direction alignment |
| 2 | **Wide Split** | Active | Upper Back & Chest | Level A | Reps (`12` / `8`) | Twin plain-wood `KarateBoard.glb` + chi orb (`orb_of_chi.glb`) | `0.45 s` gather at the chi orb (`gap <= 0.30 m`, hand midpoint within `0.17 m` of the orb, height tol `0.28 m`) before opening `20°` scapular plane; hands cup → fist → relaxed |
| 3 | **Sky Reach** | Mobility | Shoulders | Level A | Reps (`10` / `6`) | Low pickup ring, path beads, overhead sky ring + floating lantern | Low scoop (`0.22 m` below shoulder, `z = 0.40 m`) -> long diagonal upward lift to near-full reach (`>= 0.50 m` vertical, `<= 45.0°` gaze) -> `0.40 s` overhead hold release (blocks static hand-park spam) |
| 4 | **Orbit Flow** | Mobility | Shoulders & Mobility | Level A | Timed (`30s` / `45s`) | Dual `25°` tilted Zen rings + on-ring sparks + 12 progress beads | Mirrored outward/inward circles (`12 s` flip), signed angle + `plane_err <= 0.22 m`, `radius >= max(0.10, 0.55 * r)` |
| 5 | **Wrist Twist** | Mobility | Wrists & Forearms | Level A | Reps (`12` / `8`) | Dual glowing dials (`target` + `needle`, marker swells with hold) | Forearm held within `0.22 m` of the per-rep anchor (`z = 0.46 m + offset`) + wrist roll within `20°` of the marker for `0.25 s` |
| 6 | **Torso Twist** | Posture | Core & Spine | **Level B** | Reps (`10` / `6`) | Natural-wood side `KarateBoard.glb` (`42–60°` Standard) + chest guard ring + beam | Hands inside `0.32 m` chest guard AND `|head_yaw - aim_yaw| <= 22.0°` locked for `0.35 s` |
| 7 | **Horizon Gaze** | Posture | Neck | **Level B** | Reps (`10` / `6`) | Horizon lanterns + head-gaze reticle + 12-tick lantern progress ring | Hands-free 6DoF head vector scan (`yaw_tol = 9.5°`, `pitch <= 22°`, smoothed speed `<= 60°/s`, `1.0 s` dwell) |
| 8 | **Shoulder Press** | Active | Shoulders & Triceps | Level A | Two-Set (`2 × 10` / `2 × 6`) | Vertical tension line + `Furin.glb` fūrin end targets (hand-tinted, `0.075 m` halo) | Upward -> Downward along a wide, vertical corridor (hands `0.11 m` outside the shoulders, `z = 0.36–0.46 m + offset`, `tol = 0.12 m`); optional dumbbell note |
| 9 | **Bicep Curl** | Active | Biceps | Level A | Two-Set (`2 × 10` / `2 × 6`) | Curved tension arc + `Chawan.glb` chawan end targets (hand-tinted, `0.9×` scale, `0.075 m` halo) | Elbow Flexion -> Elbow Extension along a 6-point arc around a fixed elbow, from arm almost straight down to the shoulder (`tol = 0.12 m`); optional dumbbell note |
| 10 | **Arm Circles** | Mobility | Shoulders | Level A | Two-Set (`2 × 10` / `2 × 6`) | Small rings (`r = 0.11–0.14 m`) perpendicular to arms held straight out at shoulder height (`30°` forward of sideways) + 4 checkpoint orbs (`r = 0.055 m`) | Forward -> Backward circles with signed-direction check, on-ring checkpoints, `>= 70%` turn sweep and `>= 0.9 s` per circle; optional dumbbell note |
| 11 | **Lateral Raise** | Active | Lateral Deltoid | Level A | Two-Set (`2 × 10` / `2 × 6`) | Lateral arc tension path + `Box` targets (`0.11 m`) | Raising -> Lowering along a straight-arm arc around the shoulder in the `25°` scapular plane (`tol = 0.16 m`); no dumbbell note |

---

## 4. Exact Exercise Formulas & Implementation Specs (`MechanicsMath` & `MechanicalTensionGuide`)

### 4.1 Board Smash (`board_smash/board_smash.gd`)
- **Biomechanics:** Seated karate board breaking with the bare hands (`front` punch/chop, `hook` inward strike on a board angled `26°`, and `uppercut` upward strike on a raised board tilted `18°`; `GENTLE` uses `front` only). No batons and no arrow markers: the board's position/angle tells the player which strike to use (`uses_hand_strike() == true`). While the round is active both `ZenoHandVisual` hands auto-clench into a punching fist (`ZenoHandVisual.FIST_CURLS`) instead of following controller/hand-tracking finger curls. Works pectoral, anterior deltoid, forearms, and triceps safely on a non-swivel chair.
- **Formulas (`MechanicsMath.board_smash_params`):**
  - **Randomised placement (less predictable, makes the player move):** pattern is a weighted random mix (`front` 50% / `hook` 25% / `uppercut` 25%, never 3 of a kind in a row). Strike spot per pattern (`x` sign = assigned hand side, ranges scaled `0.6×` on `GENTLE`): `front` `|x| 0.07–0.26 m`, `y -0.02–0.16 m`; `hook` `|x| 0.16–0.30 m`, `y 0.00–0.14 m`; `uppercut` `|x| 0.07–0.20 m`, `y 0.08–0.18 m`; no cross-body boards. **Side & height limits:** every spot (and the launch point) is clamped to the assigned hand's side, `SIDE_MIDLINE_GAP_M = 0.05 m <= |x| <= SIDE_OUTER_LIMIT_M = 0.32 m`, and to the mid band `STRIKE_Y_MIN_M = -0.02 m .. STRIKE_Y_MAX_M = 0.18 m` (re-applied after obstacle avoidance), so a left-hand board never drifts into the right hand's area and low boards never make the player punch the desk. `z_hit ±0.05 m` jitter; consecutive boards at least `MIN_SPAWN_SEPARATION_M = 0.12 m` apart (up to 6 retries). Boards launch from an offset point (`±0.18 m` x, `-0.08..+0.10 m` y, same side) and glide (ease-out) onto their strike spot. **Wind-down:** after the clock hits 0 no new board spawns; the board in flight still scores or misses.
  - `z_hit = clamp(clamp(k, 0.10, 0.85) * reach_forward_m + target_distance_offset_m, 0.24, 0.72)` (`hook` and `uppercut` scale `z_hit = max(0.26, z_hit * 0.88)`).
  - Approach velocity: `v_a = (z0_m - z_hit) / max(0.05, t_lead_s)` (`z0_m = 1.45 m`, `t_lead_s = 1.0 s`; `HIT_THRESHOLD_Z_MIN = 0.10 m`; `spawn_z = max(z0_m, hit_pos.z + 0.55)`).
- **Swept Hand Strike & Strike Validation (`ZenoGeometry.swept_blade_hit`, `board_smash_is_valid_strike`, `board_smash_slash_alignment_ok`):**
  - Hit radius `get_effective_hit_radius(max(0.16, preset.target_radius_m + 0.06))` tested via `ZenoGeometry.check_valid_strike_hit()` on the palm→knuckle segment (`HAND_STRIKE_REACH_M = 0.10 m` along the hand forward vector, `HAND_STRIKE_RADIUS_M = 0.06 m`), evaluating 5 interpolated swept rays across `[prev_palm..prev_knuckle]` -> `[curr_palm..curr_knuckle]` shifted by `board_step`.
  - Anti-cheat & wrist-swing support: validates `strike_pos` (max of palm and knuckle point `z >= 0.16 m`, `y >= 0.02 m` for `uppercut` or `y_check >= 0.03 m` when `swing_vec.y > 0.01`) and effective speed `max(palm_speed, knuckle_speed) >= 0.18 m/s`.
  - `is_solid` awards `SOLID_STRIKE_BONUS (+25)` and strong haptic pulse when `eff_speed >= 0.45 m/s` (`board_smash_is_solid_hit`) OR `eff_speed >= 0.28 m/s` with aligned slash vector (`board_smash_slash_alignment_ok`).
- **Visual & Fracture Feedback:** Full-color Mint (Left) / Amber (Right) `KarateBoardProp` with 4-edge borders (spawned with `setup_board(color, "none")`, so no chevron/diamond cue); calls `KarateBoardProp.trigger_break()` + spatial `wood_crack` SFX (`Platform.play_sfx("wood_crack", streak)`).

### 4.2 Wide Split (`wide_split/wide_split.gd`)
- **Biomechanics:** Dual-arm horizontal abduction / chest opener (anti-slouching) set in the joint-safe `20°` scapular plane.
- **Target Placement (`MechanicsMath.wide_split_compute_targets`):**
  - `r = clamp(k, 0.10, 0.85) * arm_length_m`
  - `half_w = clamp(shoulder_width_m * 0.5, 0.14, 0.28)`
  - `x_mag = half_w + r * cos(20°) * 0.65`, `z_pos = clamp(max(0.28, r * sin(20°) + 0.20) + 0.05 + target_distance_offset_m, 0.30, 0.72)`
  - Left board `(-x_mag, 0.06, z_pos)` rotated `+72°`; Right board `(+x_mag, 0.06, z_pos)` rotated `-72°`; boards are plain wood (`setup_board(Color.WHITE, "none", false)`: no tint, no rim, no arrows).
  - Chi orb (`ChiOrbProp`, `orb_of_chi.glb`, radius `0.085 m`) at `(0.0, 0.02, clamp(0.30 + target_distance_offset_m, 0.24, 0.50))` — where hands naturally meet in front of the chest, closer than the boards. It swells (`0.62 → 1.0×`), spins and brightens with charge, emits faint sparks while gathering, and bursts into a bright `CPUParticles3D` aura once full (`spawn_prime_vfx` pulse + haptics).
- **Hand Poses (`get_hand_pose_override`):** `HAND_POSE_CUP` (`ZenoHandVisual.CUP_CURLS`) while gathering at the orb, `HAND_POSE_FIST` once the orb is full (release toward the boards), `HAND_POSE_NONE` (player's own curls) after the boards break, until the hands return to the orb.
- **Two-Stage Anti-Spam Charge (`wide_split_step_charge` & `wide_split_evaluate`):**
  - `in_center` requires `span <= 0.30 m`, centered midpoint (`|mid_x| <= 0.22 m`), `z >= 0.15 m`, chest height (`|y - 0.06| <= 0.28 m`), and — via the optional `gather_centre` / `gather_radius_m` parameters — the hand midpoint (or the single active hand) within `ORB_GATHER_RADIUS_M = 0.17 m` of the chi orb.
  - Must hold in center continuously for `PRIME_HOLD_REQUIRED_S = 0.45 s` (decays `2.0x` on early exit) to charge & lock `primed = true` (prevents quick bounce spam).
  - `split_complete` fires only after priming when hands remain at chest height/depth (`|y - 0.06| <= 0.28 m`, `z >= 0.15 m`), reach `span >= target_span * 0.86`, and stay spread across midline (`left.x < -0.18`, `right.x > 0.18`; single-hand modes also supported). Both `KarateBoardProp` shatter simultaneously (`RESPAWN_DELAY_S = 0.70 s`).

### 4.3 Sky Reach (`sky_reach/sky_reach.gd`)
- **Biomechanics:** Lift & Release Sky Lantern — alternating chest-to-overhead diagonal shoulder elevation opening the anterior shoulder capsule without cervical hyperextension, preventing static overhead hand-park spam.
- **Formulas (`MechanicsMath.sky_reach_placement` & `sky_reach_evaluate_lift_release`):**
  - **Chest-Low Scoop Zone (`_pickup_pos_spec`):** `(shoulder.x ± 0.02, clamp(shoulder.y - 0.10, -0.14, 0.08), clamp(0.36 + offset, 0.26, 0.62))` with `pickup_radius = get_effective_hit_radius(target_radius_m + 0.03)`.
  - **Diagonal Sky Ring (`_release_pos_spec`):** Starts from shoulder anchor `(±half_w, 0.12, 0.0)`, `r = k * arm_length_m`, decrements `phi` until `atan2(y - 0.25, max(0.01, z)) <= 45.0°`, cycles lateral spread `[0.0, 0.09, -0.04, 0.12]`, shifts `z = clamp(z + 0.06 + offset, 0.34, 0.68)`, and resolves obstacle avoidance via `ComfortProfile.resolve_obstacle_free_position()`.
  - **Lift & Release Anti-Spam:** Hands parked overhead NEVER pick up or score; player must scoop the lantern at chest level (`closest_point_on_segment` anti-tunnelling), carry it along the 4-bead path guide to the tilted (`-22°`) sky ring (`release_radius = get_effective_hit_radius(target_radius_m + 0.04)`), and hold `RELEASE_HOLD_REQUIRED_S = 0.40 s` to release the lantern upward (`RESPAWN_DELAY_S = 0.35 s`); every 4th lantern is golden (`is_solid = true`, `extra_bonus = +50`).

### 4.4 Orbit Flow (`orbit_flow/orbit_flow.gd`)
- **Biomechanics:** Smooth continuous mirrored shoulder circles along a **25° tilted Zen table plane** (`u = +X`, `v = (0, sin 25°, cos 25°)`, `n = (0, cos 25°, -sin 25°)`), replacing untrackable shrug/roll motion while staying clearly distinct from side-plane `Arm Circles`.
- **Formulas (`MechanicsMath.orbit_flow_evaluate_signed`, `orbit_flow_cadence`, `sample_ring_point_spec`):**
  - Ring centers at `(±center_x, -0.08, clamp(0.46 + offset, 0.34, 0.70))` where `center_x = max(shoulder_width * 0.5 + 0.04, orbit_radius_m + 0.07)` so twin rings never overlap.
  - Visual torus (`radius = orbit_radius_m`), 3-bead guide sparks, and 12 radial 360° progress beads all lie strictly on the tilted SpecSpace plane (`Basis(UP, yaw) * Basis(RIGHT, +25°)`).
  - Mirrored sweep signs flip every `12.0 s` (`Outward`: Left `+1.0`, Right `-1.0`; `Inward`: Left `-1.0`, Right `+1.0`). Rejects out-of-plane drift (`plane_err > 0.22 m`) and small wrist tremor (`radius < max(0.10, 0.55 * orbit_radius_m)`), while back-and-forth oscillation cancels to `0.0`. Completing `TAU` evaluates cadence (`0.30` tolerance), awarding `130` (in-band) or `100` (out-of-band) direct points.

### 4.5 Wrist Twist (`wrist_twist/wrist_twist.gd`)
- **Biomechanics:** Pronation / supination forearm mobility to relieve repetitive desk mouse/keyboard strain (*anti-RSI*).
- **Formulas (`MechanicsMath.wrist_twist_evaluate`):**
  - Dual glowing dial props anchored at `(±0.22, -0.02, clamp(0.46 + offset, 0.34, 0.70))`.
  - Forearm-steady check is **per rep**: at the start of each rep the anchor is re-captured from the current hand position (if within `HOME_ZONE_RADIUS_M = 0.46 m` of the default anchor, else the default), dials glide there (`DIAL_FOLLOW_RATE = 4/s`), the rep anchor follows slow drift at `ANCHOR_DRIFT_RATE_MPS = 0.05 m/s`, and each hand must stay within `REP_ZONE_RADIUS_M = 0.22 m` of its rep anchor (`in_zone`; rolling the wrist moves the tracked palm/controller point a few cm, which must not fail the rep). Slow fatigue drift between reps never blocks a correct rotation; swinging the whole arm during a rep is still rejected.
  - `roll_deg` is the gimbal-free forearm roll (`ZenoGeometry.compute_twist_roll_deg`; `0°` = thumb up, `+` = thumb toward the player's right). Targets are mirrored: "outward" = right `+wrist_target_deg`, left `-wrist_target_deg`; "inward" flips both.
  - Reached when the signed progress `roll_deg * sign(target)` lies in `[|target| - 20°, |target| + 40°]` (`ANGLE_TOL_DEG = 20°`: a needle visually on the marker always counts; slight overshoot counts, wrong direction never does), held for `HOLD_REQUIRED_S = 0.25 s` **per hand** (hold drains at only `0.25×` on a one-frame wobble; the marker swells with that hand's hold) (each hand latches independently and its gold marker turns green; the wrists need not reach it on the same frame); when every active hand has latched, the rep scores and the target flips outward/inward. Dials face the player (`rotation.y = body_frame yaw`).

### 4.6 Torso Twist (`torso_twist/torso_twist.gd`) — Safety Level B
- **Biomechanics:** Gentle seated thoracic spine rotation left/right toward side `KarateBoard.glb` targets, strictly calibrated for non-swivel chairs.
- **Formulas (`MechanicsMath.torso_twist_target` & `torso_twist_evaluate`):**
  - Target yaw (mechanic): `psi = clamp(min(k + TWIST_K_BONUS (0.20), 1.0) * max_side_deg, min_deg, TWIST_MAX_DEG = 60°)` with `min_deg = 32° / 42° / 48°` (Gentle / Standard / Active) at `BOARD_DISTANCE_M = 1.35 m`; board is natural wood (Mint/Amber is reserved for hand cues). `MechanicsMath.torso_twist_target` (`min(k * max_side_deg, 55°)`, `d = 1.25 m`) remains the pure-math reference.
  - **Chest Guard Anti-Cheat:** Both enabled hands must remain within `guard_radius_m = 0.32 m` of chest `(0,0,0)` (visualized by chest guard ring at `(0.0, 0.0, 0.22)` and `1.15 m` aim beam) so player cannot reach sideways with one arm while keeping trunk facing front.
  - **Head-Torso Sync Anti-Cheat:** `abs(head_yaw_deg - aim_yaw_deg) <= 22.0°` and `abs(aim_yaw_deg - target_yaw_deg) <= AIM_TOL_DEG = 10.0°` (`8.0°` math default) held for `0.35 s` shatters the side board (`Level B` never rewards velocity).

### 4.7 Horizon Gaze (`horizon_gaze/horizon_gaze.gd`) — Safety Level B
- **Biomechanics:** Hands-free (`requires_hand_tracking() == false`) controlled horizontal cervical rotation (`pitch <= 22.0°`) tracking warm horizon lanterns at `y = 0.22 m`, `d = 2.2 m` (`min(k + 0.12, 1.0) * neck_deg` clamped `[28.0°, 62.0°]`, a slightly deeper, still gentle stretch), paired with a projected **Head-Gaze Reticle** (with left/right turn cue ticks when `|signed_yaw_err| > 14°`) and a **12-tick 3D On-Lantern Progress Ring**.
- **Formulas (`MechanicsMath.horizon_gaze_target_angles` & `horizon_gaze_step`):**
  - Computes gaze error directly from live 6DoF head position (`to_target = target_pos_spec - head_local_spec`) via `horizon_gaze_target_angles()` so scooting or adjusting chair distance never introduces parallax misses.
  - `Main` smooths head angular speed over a 5-frame rolling window (`wrapf(dyaw)` with first-frame/spike guard). If `head_angular_speed_deg_s > 60.0°/s`: **pauses dwell without resetting**, flashes reticle coral, and shows `"Turn your head a little slower"` (clearing `_smooth_all_the_way` bonus).
  - Aligned within `YAW_TOLERANCE_DEG = 9.5°` (`5.0°` math default) and `pitch <= 22.0°`: fills 12-tick lantern ring over `1.0 s` dwell (`+15` bonus if smooth throughout). During active play, `Main._evaluate_safety_monitors()` skips `AutoPauseMonitor` and `INPUT_LOST` so controllers can remain off or in lap.

### 4.8 Shared Two-Set Mechanical Tension Framework (`MechanicalTensionGuide`, `TwoSetTensionMechanic`, `DirectionalTwoSetMechanic`)
- **Two-Set Progression (`TwoSetTensionMechanic`):**
  - `get_reps_per_set()` = `10` (single exercise) / `6` (Quick Break) per set (`REPS_PER_SET = ZenoEnums.TWO_SET_REPS_SINGLE` kept as the default constant) (`Set 1` -> `SET_TRANSITION_SECONDS = 1.6 s` calm transition -> `Set 2` -> completion).
  - Evaluates per-frame corridor adherence (`TENSION_BASE_TOLERANCE_M = 0.12 m`, expanded `+0.025 m` in Hand Tracking via `get_effective_hit_radius`). Reps with tension quality ratio `>= 0.65` earn `is_solid = true` (`+25` solid bonus) and `extra_bonus = +35` (`lifetime_s = 3.0 s`).
- **Continuous Tension Guide (`MechanicalTensionGuide`):**
  - **Polyline (`setup_polyline`):** Subdivides waypoints into a `24`-step Catmull-Rom curve (`0.0025 m` tube radius, `0.007 m` end caps, `0.011 m` flow bead) and evaluates shortest point-to-segment distance `best_dist <= tolerance_m`.
  - **Circle (`setup_circle`):** Renders a thin torus (`0.003 m` tube radius) on `"xy"` or `"yz"` plane and evaluates `sqrt((radial - r)^2 + plane_err^2) <= tolerance_m`. The `"yz"` family takes an optional in-plane horizontal axis `plane_u_spec` (default `(0,0,1)`), so a ring can stay perpendicular to an arm held out at an angle (Arm Circles); the torus axis is aligned to `u × up`.
  - **Unified Tempo Cycle (`use_tempo_cycle = true`, polyline):** `TEMPO_UP_S = 1.0 s` (`"Lift (1s)"` / `"Angkat (1 dtk)"`) -> `TEMPO_HOLD_S = 0.6 s` (`"Contract!"` / `"Tahan!"`, bead scales `1.28 + 0.12 * sin(10.0 * t)`) -> `TEMPO_DOWN_S = 2.0 s` (`"Lower slowly (2s)"` / `"Turun pelan (2 dtk)"`), `TEMPO_CYCLE_S = 3.6 s`. Visual colors: `COL_GOOD (0.18, 0.84, 1.0)` in-zone, `COL_IDLE (0.28, 0.72, 0.96)` inactive, pulsing `COL_WARN (1.0, 0.36, 0.28)` out-of-zone.
- **Directional Two-Set Flow (`DirectionalTwoSetMechanic`):**
  - Set 1 traverses `waypoints[0] -> waypoints[-1]`; Set 2 reverses `waypoints[-1] -> waypoints[0]`.
  - Start ring (radius `0.085 m`) and end target (`0.11 m` Box or `0.062 m` Orb) are visuals of a per-hand progress state machine using the guide's `progress_t` (directional: Set 2 uses `1 - t`).
  - **Anti-spam rep rules:** a hand ARMS only at the start (`progress <= START_PROGRESS_MAX = 0.15`, inside the corridor, `>= 0.45 s` after the previous rep) and SCORES only at `progress >= END_PROGRESS_MIN = 0.88` within `hit_r + 0.04 m` of the target (`hit_r = get_effective_hit_radius(preset.target_radius_m + 0.025)`). The travel must take `>= MIN_TRAVEL_S = 0.45 s` (time parked at the start does not count) with `>= MIN_ZONE_RATIO = 60%` in-corridor frames; leaving the corridor `> MAX_OFF_PATH_S = 0.35 s` disarms the hand (`"Left the path — return to the start ring"`), too-fast or off-path arrivals are rejected with a `1.6 s` hint (`"Too fast — move slowly and with control"` / `"Follow the glowing path all the way"`). A mid-path `±15%` jiggle at 4 Hz and full-range 3 Hz flailing score `0`; controlled `1.1 s` strokes all count.
- **Optional Dumbbell Guidance (`ZenoEnums.get_exercise_dumbbell_note`):** Shown on `Exercise Preview` (localized in `"en"` and preserving the exact Indonesian guidance copy in `"id"`) strictly for `SHOULDER_PRESS`, `BICEP_CURL`, and `ARM_CIRCLES`; returns `""` for `LATERAL_RAISE` and exercises `1..7`.
- **Shared Gameplay VFX:** `MechanicBase.spawn_hit_vfx()` (shockwave rings + 10 crystal shards), `spawn_prime_vfx()` (lock-on pulse ring), `spawn_celebration_vfx()` (golden/sakura burst on Set 1 / Set 2 completion), paired with `Main` hand/strike-point motion trails (`speed >= 0.35 m/s`, skipped on hands-free `Horizon Gaze`) and floating `Label3D` score popups (originating at the baton tip during `uses_energy_baton()`).

### 4.9 Shoulder Press (`shoulder_press/shoulder_press.gd`)
- **Biomechanics:** Overhead vertical press (`Set 1: Upward Movement`, `Set 2: Downward Movement`) using a glass **fūrin** (`Furin.glb` via `ZenPropTarget`, accent tinted Mint/Amber) as the end target — press up and ring it. Real presses start wide (elbows out), so the hands sit outside the shoulders and the path rises straight up (no sideways slant that reads as a tilted UI).
- **Calibrated Waypoints (3 per arm):** `k = clamp(preset.reach_factor_k, 0.35, 0.85)`, `z = clamp(clamp(reach_forward_m * k * 0.85, 0.36, 0.46) + target_distance_offset_m, 0.26, 0.68)`, `y_low = clamp(shoulder.y, -0.04, 0.16)`, `y_high = clamp(shoulder.y + arm_len * k * 0.66, y_low + 0.22, 0.50)`, `x_low = shoulder.x ± PRESS_WIDTH_OUTSIDE_SHOULDER_M (0.11)`, `x_high = x_low ∓ PRESS_TOP_INWARD_M (0.03)`.

### 4.10 Bicep Curl (`bicep_curl/bicep_curl.gd`)
- **Biomechanics:** Seated elbow curl (`Set 1: Elbow Flexion`, `Set 2: Elbow Extension`) using a matcha **chawan** (`Chawan.glb` via `ZenPropTarget`, `0.9×` scale, accent tinted Mint/Amber) as the end target — lift the tea bowl up to the shoulder. Starts like a real curl, with the arm almost straight down (hand low and slightly forward — above a typical desk edge and inside the headset's hand-tracking view), elbow fixed beside the ribs.
- **Calibrated Waypoints (6 per arm):** elbow `E = (shoulder.x ± 0.03, shoulder.y - ELBOW_DROP_BELOW_SHOULDER_M (0.26), ELBOW_FORWARD_M (0.08) + 0.5 * offset)`, forearm `f = clamp(arm_len * 0.50, 0.25, 0.34)`, `theta = lerp(CURL_START_DEG 55°, CURL_END_DEG 150°, t)` measured from straight down, `p = E + (0, -cos(theta) * f, sin(theta) * f)`.

### 4.11 Arm Circles (`arm_circles/arm_circles.gd`)
- **Biomechanics (proper form):** both arms held straight out at shoulder height, drawing SMALL circles in the plane perpendicular to each arm (`Set 1: Forward` = top → front → bottom → back, `Set 2: Backward`). Arms point `ARM_FORWARD_DEG = 30°` forward of pure sideways so the rings stay in the headset view.
- **Ring & Anti-Cheat Specs:** arm direction `d = (±cos 30°, 0, sin 30°)`, reach `clamp(min_arm_len * 0.82, 0.40, 0.54)`, ring centers `(shoulder.x, clamp(shoulder.y, 0.0, 0.16), shoulder.z) + d * reach + (0, 0, offset)`, in-plane axis `u = (∓sin 30°, 0, cos 30°)` (`get_plane_u()`), `radius = clamp(min_arm_len * k * 0.26, 0.11, 0.14)`. Hand positions are projected to `(rel·u, rel.y)` for the ring, checkpoints and the signed-direction check (`MechanicsMath.orbit_flow_evaluate_signed(..., radius * 0.45)`, wrong direction when `signed_delta_rad < -0.06`). `CHECKPOINTS_PER_CIRCLE = 4` sequential orbs (`r = 0.055 m`), `dir_sign = -1.0` (Set 1) / `+1.0` (Set 2).
  - **Anti-spam:** a checkpoint only counts when the hand is on the ring (`|radius - r| <= RING_RADIUS_TOL_RATIO * r`, `0.45`) and within `hit_r = min(get_effective_hit_radius(target_radius_m + 0.03), get_effective_hit_radius(CHECKPOINT_RADIUS_M = 0.09))` of it. A rep (4th checkpoint) additionally needs per-hand correct-direction on-ring sweep `>= MIN_SWEEP_RATIO = 0.70 × 2π` and `>= MIN_CIRCLE_TIME_S = 0.9 s`; otherwise the last checkpoint stays up with `"Make a full, slow circle along the ring"`. Tiny `5 cm` centre circles and back-and-forth wiggles score `0`.

### 4.12 Lateral Raise (`lateral_raise/lateral_raise.gd`)
- **Biomechanics:** Seated straight-arm lateral deltoid abduction (`Set 1: Raising Movement`, `Set 2: Lowering Movement`) using `Box` targets (`0.11 m`); no dumbbell note. The path is a true arc around the shoulder (the old quarter-sine path at a fixed depth did not match a real raise and caused hit-and-miss reps).
- **Calibrated Waypoints (6 per arm):** reach `r = clamp(arm_len * 0.80, 0.38, 0.54)`, `theta = lerp(RAISE_START_DEG 32°, RAISE_END_DEG 85°, t)` from hanging, scapular plane `SCAPULAR_PLANE_DEG = 25°`: `x = shoulder.x ± sin(theta) * r * cos 25°`, `y = shoulder.y - cos(theta) * r`, `z = clamp(0.06 + offset + sin(theta) * r * sin 25°, 0.04, 0.60)`. Corridor tolerance `+LATERAL_TOLERANCE_BONUS_M = 0.04 m` over the shared `0.12 m` (the hand is far from the body and tracking there is noisier).
