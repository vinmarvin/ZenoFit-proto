class_name SkyReachMechanic
extends MechanicBase

## Sky Reach (Overhead Lift & Release at 75 deg arm elevation).
## Scoop a glowing lantern low in front (above the desk zone), lift it up to the sky ring high
## above the shoulder (ComfortProfile.OVERHEAD_ELEVATION_DEG, gaze <= MAX_GAZE_ELEVATION_DEG),
## and hold briefly (0.40 s) to release it upward (prevents static overhead hand-park spam).

## Lantern, rings and guide beads always use the active hand's colour (Mint = left, Amber = right),
## like every other exercise. The every-4th bonus lantern keeps that colour, just brighter and bigger.
const BONUS_BRIGHTEN := 0.35
const RELEASE_HOLD_REQUIRED_S: float = 0.40
const RELEASE_RING_SEGMENTS: int = 24
const RESPAWN_DELAY_S: float = 0.35
const PICKUP_DROP_BELOW_SHOULDER_M: float = 0.22
const PICKUP_Z_M: float = 0.40
const RELEASE_REACH_K_BONUS: float = 0.10
const RELEASE_Z_BONUS_M: float = 0.03
## Pickup depth as a fraction of the calibrated forward reach.
const PICKUP_REACH_FRACTION: float = 0.67
## Gaze-elevation cap for the release ring (eye -> ring). Raised from 45 deg so the ring can sit
## at the 75 deg arm elevation; the player tilts the head up a little, never straight up.
const MAX_GAZE_ELEVATION_DEG: float = 72.0

## Carried lantern rests ON TOP of the fist: its centre sits this far above the grip centre (half
## the ~0.18 m lantern incl. caps + clearance over the knuckles/thumb), so it never swallows the hand.
const CARRY_ABOVE_FIST_M: float = 0.15
var _active_lantern: Node3D = null
var _pickup_ring: Node3D = null
var _release_ring: Node3D = null
var _release_progress_mesh: ImmediateMesh = null
var _release_progress_segments: int = 0
var _guide_nodes: Array[Node3D] = []

var _active_hand: int = ZenoEnums.Hand.LEFT
var _pickup_pos_spec: Vector3 = Vector3.ZERO
var _release_pos_spec: Vector3 = Vector3.ZERO
var _lantern_pos_spec: Vector3 = Vector3.ZERO
var _is_golden: bool = false
var _is_carrying: bool = false
var _release_hold_s: float = 0.0
var _return_to_release_ring: bool = false
var _elapsed_s: float = 0.0
var _anim_s: float = 0.0
var _respawn_timer_s: float = 0.0
var _spawn_count: int = 0

func get_practice_hand_position(hand: int, phase: float) -> Vector3:
	if hand != _active_hand:
		return Vector3.INF
	return _pickup_pos_spec.lerp(_release_pos_spec, practice_motion_progress(phase))

func _on_start() -> void:
	_spawn_count = 0
	_respawn_timer_s = 0.0
	_anim_s = 0.0
	_spawn_lantern()
	status_hint = ZenoEnums.get_exercise_cue(exercise_id)

func _compute_pair_positions() -> void:
	var side_sign := -1.0 if _active_hand == ZenoEnums.Hand.LEFT else 1.0
	var arm_len := profile.get_arm_length_m(_active_hand)
	var shoulder := profile.get_shoulder_local(_active_hand)
	var z_off := get_target_distance_offset_m()

	# Pickup sits low (just above the lap / desk edge) so the lift covers a long vertical range.
	_pickup_pos_spec = profile.clear_desk_zone(Vector3(
		shoulder.x + side_sign * 0.02,
		clampf(shoulder.y - PICKUP_DROP_BELOW_SHOULDER_M, -0.22, 0.0),
		clampf(profile.get_reach_forward_m(_active_hand) * PICKUP_REACH_FRACTION + z_off, 0.28, 0.66)
	), false)

	# Release ring sits near full (still comfortable) arm extension, up and forward, so the
	# stretch is felt; gaze elevation stays capped at 45 deg by sky_reach_placement.
	var placement := MechanicsMath.sky_reach_placement(
		maxf(arm_len, profile.get_overhead_reach_m(_active_hand)),
		minf(preset.reach_factor_k + RELEASE_REACH_K_BONUS, ComfortProfile.MAX_REACH_FACTOR_K),
		ComfortProfile.OVERHEAD_ELEVATION_DEG, shoulder, 0.25, MAX_GAZE_ELEVATION_DEG
	)
	var candidate: Vector3 = placement["position"]
	var lateral_offsets := [0.0, 0.09, -0.04, 0.12]
	candidate.x += float(lateral_offsets[_spawn_count % lateral_offsets.size()]) * side_sign
	candidate.z = clampf(candidate.z + RELEASE_Z_BONUS_M + z_off, 0.08, 0.76)
	var resolved := profile.resolve_obstacle_free_position(candidate, preset.target_radius_m)
	_release_pos_spec = resolved["position"]

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	if _active_lantern == null:
		return
	_compute_pair_positions()
	if _pickup_ring != null:
		_set_node_world_pos(_pickup_ring, _pickup_pos_spec)
	if _release_ring != null:
		_set_node_world_pos(_release_ring, _release_pos_spec)
	_layout_guide_beads()
	if not _is_carrying:
		_lantern_pos_spec = _pickup_pos_spec
		_set_node_world_pos(_active_lantern, _lantern_pos_spec)

func update_mechanic(
	dt: float,
	_head_local_spec: Vector3,
	_head_fwd_local_spec: Vector3,
	_head_speed_deg_s: float,
	prev_left_local_spec: Vector3,
	curr_left_local_spec: Vector3,
	_left_speed_mps: float,
	prev_right_local_spec: Vector3,
	curr_right_local_spec: Vector3,
	_right_speed_mps: float,
	_left_roll_deg: float,
	_right_roll_deg: float
) -> void:
	_anim_s += dt
	if is_exercise_completed():
		status_hint = ZenoI18n.pick("All lanterns released! Lovely stretch", "Semua lentera terbang! Peregangan mantap")
		return
	if _active_lantern == null:
		if _respawn_timer_s > 0.0:
			_respawn_timer_s -= dt
			if _respawn_timer_s <= 0.0:
				_spawn_lantern()
		else:
			_spawn_lantern()
		return

	_elapsed_s += dt
	var prev_hand := prev_left_local_spec if _active_hand == ZenoEnums.Hand.LEFT else prev_right_local_spec
	var curr_hand := curr_left_local_spec if _active_hand == ZenoEnums.Hand.LEFT else curr_right_local_spec
	var eval_hand := ZenoGeometry.closest_point_on_segment(_pickup_pos_spec, prev_hand, curr_hand) if not _is_carrying else curr_hand
	var pickup_r := get_effective_hit_radius(preset.target_radius_m + 0.03)
	var release_r := get_effective_hit_radius(preset.target_radius_m + 0.04)

	var eval := MechanicsMath.sky_reach_evaluate_lift_release(
		eval_hand, _pickup_pos_spec, _release_pos_spec, _is_carrying, _release_hold_s, dt,
		pickup_r, release_r, RELEASE_HOLD_REQUIRED_S
	)

	var just_picked := bool(eval["just_picked_up"])
	var in_release_zone := bool(eval["in_release_zone"])
	if in_release_zone:
		_return_to_release_ring = false
	elif _release_hold_s > 0.0:
		_return_to_release_ring = true
	_is_carrying = bool(eval["carrying"])
	_release_hold_s = float(eval["hold_s"])
	var hold_ratio := float(eval["hold_ratio"])

	if just_picked:
		if _pickup_ring != null:
			_pickup_ring.visible = false
		spawn_prime_vfx(_pickup_pos_spec, get_lantern_color())
		_play_haptic("play_haptic_light_touch", _active_hand)

	if _is_carrying:
		var grip = get_hand_grip_world(_active_hand)
		if grip is Transform3D and body_frame != null:
			# Sits on the fist with no lag (a lagging lantern would sink into the hand while lifting).
			var scale_m := _active_lantern.scale.y if _active_lantern != null else 1.0
			_lantern_pos_spec = body_frame.from_godot_world((grip as Transform3D).origin + Vector3.UP * CARRY_ABOVE_FIST_M * scale_m)
		else:
			var target_carry := curr_hand + Vector3(0.0, 0.04, 0.0)
			_lantern_pos_spec = _lantern_pos_spec.lerp(target_carry, clampf(dt * 18.0, 0.0, 1.0))
		_set_node_world_pos(_active_lantern, _lantern_pos_spec)
		_active_lantern.rotate_y(dt * 1.4)
		_update_release_charge_visual(hold_ratio)

		if bool(eval["released"]):
			_release_lantern()
			return
		elif in_release_zone:
			status_hint = ZenoI18n.pick("Hold your %s hand steady until the ring fills.", "Tahan tangan %s sampai cincin terisi.") % _active_hand_label()
		elif _return_to_release_ring:
			status_hint = ZenoI18n.pick("Bring your %s hand back inside the sky ring.", "Bawa tangan %s kembali ke dalam cincin langit.") % _active_hand_label()
		else:
			status_hint = ZenoI18n.pick("Lift your %s hand toward the sky ring.", "Angkat tangan %s ke arah cincin langit.") % _active_hand_label()
	else:
		var bob_y := sin(_anim_s * 3.0) * 0.016
		_set_node_world_pos(_active_lantern, _pickup_pos_spec + Vector3(0.0, bob_y, 0.0))
		_active_lantern.rotate_y(dt * 0.9)
		_update_release_charge_visual(0.0)
		status_hint = _pickup_instruction()

func _active_hand_label() -> String:
	return ZenoI18n.pick("left", "kiri") if _active_hand == ZenoEnums.Hand.LEFT else ZenoI18n.pick("right", "kanan")

func _pickup_instruction() -> String:
	return ZenoI18n.pick("Scoop up the lantern with your %s hand.", "Ambil lentera dengan tangan %s.") % _active_hand_label()

func on_tracking_interrupted() -> void:
	_return_to_release_ring = _return_to_release_ring or _release_hold_s > 0.0
	_release_hold_s = 0.0
	_update_release_charge_visual(0.0)

func _update_release_charge_visual(hold_ratio: float) -> void:
	if _release_progress_mesh == null:
		return
	var filled := ceili(clampf(hold_ratio, 0.0, 1.0) * RELEASE_RING_SEGMENTS)
	if filled == _release_progress_segments:
		return
	_release_progress_segments = filled
	_release_progress_mesh.clear_surfaces()
	if filled == 0:
		return
	_release_progress_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(filled + 1):
		var angle := TAU * float(i) / float(RELEASE_RING_SEGMENTS)
		var radial := Vector3(sin(angle), cos(angle), 0.0)
		_release_progress_mesh.surface_add_vertex(radial * 0.089)
		_release_progress_mesh.surface_add_vertex(radial * 0.107)
	_release_progress_mesh.surface_end()

func _layout_guide_beads() -> void:
	for i in range(_guide_nodes.size()):
		var t := 0.22 + 0.18 * float(i)
		_set_node_world_pos(_guide_nodes[i], _pickup_pos_spec.lerp(_release_pos_spec, t))

func _retire_stage_props() -> void:
	for node in [_pickup_ring, _release_ring]:
		if node != null:
			_retire_node(node)
	_pickup_ring = null
	_release_ring = null
	_release_progress_mesh = null
	_release_progress_segments = 0
	for g in _guide_nodes:
		if g != null:
			_retire_node(g)
	_guide_nodes.clear()

func get_lantern_color() -> Color:
	var col := ZenoHandVisual.get_hand_color(_active_hand == ZenoEnums.Hand.LEFT)
	return col.lerp(Color.WHITE, BONUS_BRIGHTEN) if _is_golden else col

func _spawn_lantern() -> void:
	_retire_stage_props()
	_active_hand = pick_hand_for_spawn(_spawn_count)
	_spawn_count += 1
	_is_golden = (_spawn_count % 4 == 0)
	_is_carrying = false
	_release_hold_s = 0.0
	_return_to_release_ring = false
	_elapsed_s = 0.0

	_compute_pair_positions()
	_lantern_pos_spec = _pickup_pos_spec

	var col := get_lantern_color()
	_pickup_ring = create_glow_ring(0.11, 0.012, ZenoHandVisual.get_hand_color(_active_hand == ZenoEnums.Hand.LEFT), 0.68)
	_set_node_world_pos(_pickup_ring, _pickup_pos_spec)
	_pickup_ring.rotation.y = body_frame.get_godot_yaw_rad()

	_release_ring = create_glow_ring(0.13, 0.014, col, 0.82)
	_set_node_world_pos(_release_ring, _release_pos_spec)
	_release_ring.basis = Basis(Vector3.UP, body_frame.get_godot_yaw_rad()) * Basis(Vector3.RIGHT, deg_to_rad(-22.0))

	_release_progress_mesh = ImmediateMesh.new()
	var progress_mat := StandardMaterial3D.new()
	progress_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	progress_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	progress_mat.albedo_color = col.lerp(Color.WHITE, 0.60)
	var progress_ring := _attach_mesh(_release_progress_mesh, progress_mat, _release_ring)
	progress_ring.name = "LanternHoldProgress"
	progress_ring.position.z = 0.008

	var bead_mesh := SphereMesh.new()
	bead_mesh.radius = 0.011
	bead_mesh.height = 0.022
	bead_mesh.radial_segments = 10
	bead_mesh.rings = 6
	var guide_mat := _make_clean_material(col, 0.45, 0.42)
	for i in range(4):
		var mi := _attach_mesh(bead_mesh, guide_mat, arena_root)
		_guide_nodes.append(mi)
	_layout_guide_beads()

	_active_lantern = create_lantern_prop(col, 1.05 if _is_golden else 0.90)
	_set_node_world_pos(_active_lantern, _lantern_pos_spec)
	status_hint = _pickup_instruction()

func _release_lantern() -> void:
	var bonus := 50 if _is_golden else 0
	var res := _record_hit_and_notify(_active_hand, minf(_elapsed_s, 2.0), 2.2, _is_golden, bonus)
	_play_haptic("play_haptic_golden_lantern_release" if _is_golden else "play_haptic_lantern_release", _active_hand)
	var col := get_lantern_color()
	spawn_hit_vfx(_release_pos_spec, col)
	status_hint = _format_hit_status(ZenoI18n.pick("Sky Lantern Released!", "Lentera Terbang!"), res)
	_count_rep()

	_retire_stage_props()
	if _active_lantern != null:
		var released_node := _active_lantern
		_active_lantern = null
		if arena_root != null and arena_root.is_inside_tree() and released_node.is_inside_tree():
			var end_world := body_frame.to_godot_world(_release_pos_spec + Vector3(0.0, 0.75, 0.12))
			var tw := released_node.create_tween()
			tw.set_parallel(true)
			tw.tween_property(released_node, "global_position", end_world, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(released_node, "scale", Vector3.ONE * 0.12, 0.85)
			tw.chain().tween_callback(released_node.queue_free)
		else:
			_retire_node(released_node)

	_is_carrying = false
	_release_hold_s = 0.0
	_respawn_timer_s = RESPAWN_DELAY_S

func simulate_auto_action() -> void:
	if _active_lantern == null:
		_spawn_lantern()
	_elapsed_s = 0.65
	_release_lantern()

func clear_arena() -> void:
	_retire_stage_props()
	if _active_lantern != null:
		_retire_node(_active_lantern)
		_active_lantern = null
	super.clear_arena()
