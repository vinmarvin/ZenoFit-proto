class_name ZenoPauseGesture
extends RefCounted

## Hand-tracking "time-out" pause gesture (the sports T sign), so players without controllers can
## pause mid-round. The palm-facing-the-eyes + pinch pose is deliberately NOT used: PICO and Quest
## reserve it for their own system menu.
## Detection (SpecSpace, chest-local, +Z forward, +Y up), for either hand as the "stem":
##  - stem fingers point up (finger_dir.y >= STEM_UP_MIN), the other hand lies roughly flat
##    (|finger_dir.y| <= TOP_FLAT_MAX) and the two are near-perpendicular (|dot| <= PERP_MAX);
##  - the stem fingertip (palm + finger_dir * STEM_TIP_REACH_M) touches the top palm
##    (<= TOUCH_RADIUS_M);
##  - both hands are in front of the chest at chest-to-face height (no lap / overhead false hits);
##  - held for HOLD_REQUIRED_S (breaking the pose drains the timer twice as fast).
## After firing, the gesture must be released once before it can fire again (no instant re-pause
## right after resuming while the hands are still in a T).
## Tolerances are deliberately loose (sloppy, quick T's still register): exercise poses are kept
## out by the perpendicular + touch + height checks, not by demanding a perfect T.

const STEM_UP_MIN: float = 0.55
const TOP_FLAT_MAX: float = 0.55
const PERP_MAX: float = 0.55
const STEM_TIP_REACH_M: float = 0.08
const TOUCH_RADIUS_M: float = 0.12
const MIN_HEIGHT_Y_M: float = -0.18
const MAX_HEIGHT_Y_M: float = 0.45
const MIN_FORWARD_Z_M: float = 0.06
const HOLD_REQUIRED_S: float = 0.50

var hold_s: float = 0.0
var _needs_release: bool = false

func reset(require_release: bool = false) -> void:
	hold_s = 0.0
	_needs_release = require_release

func get_progress() -> float:
	return clampf(hold_s / HOLD_REQUIRED_S, 0.0, 1.0)

## Pure pose check (no timing).
static func is_time_out_pose(left_palm: Vector3, left_finger_dir: Vector3, right_palm: Vector3, right_finger_dir: Vector3) -> bool:
	if not (left_palm.is_finite() and right_palm.is_finite() and left_finger_dir.is_finite() and right_finger_dir.is_finite()):
		return false
	if left_finger_dir.length_squared() < 1e-6 or right_finger_dir.length_squared() < 1e-6:
		return false
	for p in [left_palm, right_palm]:
		if p.y < MIN_HEIGHT_Y_M or p.y > MAX_HEIGHT_Y_M or p.z < MIN_FORWARD_Z_M:
			return false
	var lf := left_finger_dir.normalized()
	var rf := right_finger_dir.normalized()
	if absf(lf.dot(rf)) > PERP_MAX:
		return false
	return _stem_touches_top(left_palm, lf, right_palm, rf) or _stem_touches_top(right_palm, rf, left_palm, lf)

static func _stem_touches_top(stem_palm: Vector3, stem_dir: Vector3, top_palm: Vector3, top_dir: Vector3) -> bool:
	if stem_dir.y < STEM_UP_MIN or absf(top_dir.y) > TOP_FLAT_MAX:
		return false
	var tip := stem_palm + stem_dir * STEM_TIP_REACH_M
	return tip.distance_to(top_palm) <= TOUCH_RADIUS_M

## Advance the hold timer. Returns true exactly once when the pause should fire.
func step(dt: float, both_tracked: bool, left_palm: Vector3, left_finger_dir: Vector3, right_palm: Vector3, right_finger_dir: Vector3) -> bool:
	var pose := both_tracked and is_time_out_pose(left_palm, left_finger_dir, right_palm, right_finger_dir)
	if _needs_release:
		if not pose:
			_needs_release = false
		hold_s = 0.0
		return false
	if pose:
		hold_s += maxf(0.0, dt)
	else:
		hold_s = maxf(0.0, hold_s - maxf(0.0, dt) * 2.0)
	if hold_s >= HOLD_REQUIRED_S - 1e-5:
		reset(true)
		return true
	return false
