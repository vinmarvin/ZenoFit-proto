class_name ZenoGeometry
extends RefCounted

## Anti-tunnelling segment-to-sphere hit detection (02-targets-and-hit-detection.md §6.C, AT-13).

const DEFAULT_HAND_TIP_RADIUS_M: float = 0.04
const DEFAULT_BATON_LENGTH_M: float = 0.36
const DEFAULT_BATON_RADIUS_M: float = 0.055
## Natural bare-hand strike segment (palm centre -> knuckles/hand blade) used by Board Smash.
const HAND_STRIKE_REACH_M: float = 0.10
const HAND_STRIKE_RADIUS_M: float = 0.06

## Gimbal-free forearm roll (swing-twist) in degrees, Godot world space.
## `thumb_axis_local` is the pose-local axis that points along the thumb in a neutral
## handshake grip (controller aim pose: +Y; OpenXR palm joint: -X right hand, +X left hand).
## 0 = thumb up, positive = thumb rolls toward the player's RIGHT (clockwise as seen by the
## player), negative = toward the LEFT. Yaw/pitch of the hand never leak into the value.
## Returns NAN when the hand points almost straight up/down (roll undefined).
static func compute_twist_roll_deg(pose_basis: Basis, thumb_axis_local: Vector3) -> float:
	var b := pose_basis.orthonormalized()
	var fwd := -b.z
	if not fwd.is_finite() or fwd.length_squared() < 0.0001:
		return NAN
	fwd = fwd.normalized()
	var ref_up := Vector3.UP - fwd * fwd.dot(Vector3.UP)
	if ref_up.length_squared() < 0.04:
		return NAN
	ref_up = ref_up.normalized()
	var thumb := b * thumb_axis_local
	thumb = thumb - fwd * fwd.dot(thumb)
	if thumb.length_squared() < 0.0001:
		return NAN
	thumb = thumb.normalized()
	var right_ref := fwd.cross(ref_up).normalized()
	return rad_to_deg(atan2(thumb.dot(right_ref), thumb.dot(ref_up)))

static func closest_point_on_segment(point: Vector3, seg_a: Vector3, seg_b: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(point, seg_a, seg_b)

static func segment_hit(
	p0: Vector3,
	p1: Vector3,
	centre: Vector3,
	target_radius_m: float,
	hand_tip_radius_m: float = DEFAULT_HAND_TIP_RADIUS_M
) -> bool:
	var closest := Geometry3D.get_closest_point_to_segment(centre, p0, p1)
	return closest.distance_to(centre) <= (target_radius_m + hand_tip_radius_m)

static func swept_blade_hit(
	prev_base: Vector3,
	prev_tip: Vector3,
	curr_base: Vector3,
	curr_tip: Vector3,
	centre: Vector3,
	target_radius_m: float,
	blade_radius_m: float = DEFAULT_BATON_RADIUS_M
) -> bool:
	if segment_hit(curr_base, curr_tip, centre, target_radius_m, blade_radius_m):
		return true
	if segment_hit(prev_base, prev_tip, centre, target_radius_m, blade_radius_m):
		return true
	for u in [0.0, 0.25, 0.50, 0.75, 1.0]:
		var seg_a := prev_base.lerp(prev_tip, u)
		var seg_b := curr_base.lerp(curr_tip, u)
		if segment_hit(seg_a, seg_b, centre, target_radius_m, blade_radius_m):
			return true
	return false

static func _is_hand_candidate_eligible(
	candidate_hand: int,
	is_candidate_hand_enabled: bool,
	effective_hand_mode: int,
	required_target_hand: int
) -> bool:
	if not is_candidate_hand_enabled:
		return false
	if effective_hand_mode == ZenoEnums.HandMode.LEFT_ONLY and candidate_hand != ZenoEnums.Hand.LEFT:
		return false
	if effective_hand_mode == ZenoEnums.HandMode.RIGHT_ONLY and candidate_hand != ZenoEnums.Hand.RIGHT:
		return false
	if required_target_hand == ZenoEnums.TargetHand.LEFT and candidate_hand != ZenoEnums.Hand.LEFT:
		return false
	if required_target_hand == ZenoEnums.TargetHand.RIGHT and candidate_hand != ZenoEnums.Hand.RIGHT:
		return false
	return true

static func check_valid_hand_hit(
	candidate_hand: int,
	is_candidate_hand_enabled: bool,
	effective_hand_mode: int,
	required_target_hand: int,
	target_centre: Vector3,
	target_radius_m: float,
	prev_hand_tip_pos: Vector3,
	curr_hand_tip_pos: Vector3,
	hand_tip_radius_m: float = DEFAULT_HAND_TIP_RADIUS_M
) -> bool:
	if not _is_hand_candidate_eligible(candidate_hand, is_candidate_hand_enabled, effective_hand_mode, required_target_hand):
		return false
	return segment_hit(prev_hand_tip_pos, curr_hand_tip_pos, target_centre, target_radius_m, hand_tip_radius_m)

static func check_valid_strike_hit(
	candidate_hand: int,
	is_candidate_hand_enabled: bool,
	effective_hand_mode: int,
	required_target_hand: int,
	target_centre: Vector3,
	target_radius_m: float,
	prev_base: Vector3,
	prev_tip: Vector3,
	curr_base: Vector3,
	curr_tip: Vector3,
	blade_radius_m: float = DEFAULT_BATON_RADIUS_M
) -> bool:
	if not _is_hand_candidate_eligible(candidate_hand, is_candidate_hand_enabled, effective_hand_mode, required_target_hand):
		return false
	return swept_blade_hit(prev_base, prev_tip, curr_base, curr_tip, target_centre, target_radius_m, blade_radius_m)
