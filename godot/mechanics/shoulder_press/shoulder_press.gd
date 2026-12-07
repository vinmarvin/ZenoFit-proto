class_name ShoulderPressMechanic
extends DirectionalTwoSetMechanic

## Shoulder Press (Shoulders & Triceps — Two-Set Vertical Rope Press + Mechanical Tension, bell-rope rig).
## Set 1: Upward Movement (shoulder height -> overhead).
## Set 2: Downward Movement (overhead -> shoulder height).

func _get_set_direction_label(set_num: int) -> String:
	if set_num == 1:
		return ZenoI18n.pick("Upward Movement", "Dorong ke Atas")
	return ZenoI18n.pick("Downward Movement", "Turun ke Bawah")

func _get_initial_cue() -> String:
	return ZenoI18n.pick(
		"Set 1: Hold hands at shoulder height, then press upward",
		"Set 1: Posisikan tangan setinggi bahu, lalu dorong ke atas"
	)

## Real presses start wide (elbows out, hands outside the shoulders) at shoulder height, a
## little in front of the shoulder, and drive up until the arm is nearly straight. The top sits
## at ComfortProfile.OVERHEAD_ELEVATION_DEG (75 deg) above the horizontal at the capped reach
## factor of the calibrated overhead reach, i.e. high above the shoulder rather than far forward.
const PRESS_WIDTH_OUTSIDE_SHOULDER_M: float = 0.11
const PRESS_TOP_INWARD_M: float = 0.03
## Start depth in front of the shoulder: the path leans back only slightly toward the top.
const PRESS_START_EXTRA_Z_M: float = 0.05

func _build_calibrated_waypoints() -> void:
	_use_box_targets = true
	var k := clampf(preset.reach_factor_k, 0.35, ComfortProfile.MAX_REACH_FACTOR_K)
	var dist_off := get_target_distance_offset_m()
	_left_waypoints = _build_press_line(ZenoEnums.Hand.LEFT, -1.0, k, dist_off)
	_right_waypoints = _build_press_line(ZenoEnums.Hand.RIGHT, 1.0, k, dist_off)

func _build_press_line(hand: int, side_sign: float, _k: float, dist_off: float) -> Array[Vector3]:
	var sh := profile.get_shoulder_local(hand)
	var top := profile.get_overhead_point(hand, ComfortProfile.MAX_REACH_FACTOR_K)
	var z_high := clampf(top.z + dist_off, sh.z + 0.06, 0.60)
	var z_low := z_high + PRESS_START_EXTRA_Z_M
	var y_low := sh.y
	var y_high := maxf(top.y, y_low + 0.22)
	var x_low := sh.x + side_sign * PRESS_WIDTH_OUTSIDE_SHOULDER_M
	var x_high := x_low - side_sign * PRESS_TOP_INWARD_M
	var pts: Array[Vector3] = []
	for i in range(3):
		var t := float(i) / 2.0
		pts.append(Vector3(lerpf(x_low, x_high, t), lerpf(y_low, y_high, t), lerpf(z_low, z_high, t)))
	return pts

## Bell-rope rig: both hands hold rope grips hanging from a pulley in front of a bronze bell.
## Set 1 presses the grips up (the bell settles back), Set 2 pulls them down (the bell leans in);
## every landed rep swings and rings the bell. The rig sits above and in front of the press top so
## the ropes run up and slightly forward from the hands, never through the player's head.
const BELL_ABOVE_TOP_M: float = 0.40
const BELL_FORWARD_OF_TOP_M: float = 0.55
## A grip latches to the hand inside this radius (or whenever the hand is armed on the path) and
## lets go past RELEASE; released grips glide back to the current set's start ring.
const GRIP_ATTACH_RADIUS_M: float = 0.15
const GRIP_RELEASE_RADIUS_M: float = 0.24

var bell_rig: BellRopeRig = null
var _bell_pos_spec: Vector3 = Vector3.ZERO
var _last_reps_seen: int = 0
var _hit_seen := {0: false, 1: false}

func _on_start() -> void:
	super._on_start()
	_last_reps_seen = reps_done
	_spawn_bell_rig()

func get_bell_position_spec() -> Vector3:
	return _bell_pos_spec

func _compute_bell_position_spec() -> Vector3:
	var top_y := -INF
	var top_z := -INF
	for wps in [_left_waypoints, _right_waypoints]:
		if wps.size() >= 2:
			var top: Vector3 = wps[wps.size() - 1]
			top_y = maxf(top_y, top.y)
			top_z = maxf(top_z, top.z)
	if top_y == -INF:
		top_y = profile.shoulder_height_m + 0.45
		top_z = 0.15
	return Vector3(0.0, top_y + BELL_ABOVE_TOP_M, top_z + BELL_FORWARD_OF_TOP_M)

func _spawn_bell_rig() -> void:
	_retire_bell_rig()
	if arena_root == null or body_frame == null:
		return
	var rig := BellRopeRig.new()
	if not rig.setup(COL_LEFT_TARGET, COL_RIGHT_TARGET, _uses_left_hand(), _uses_right_hand()):
		rig.free()
		return
	arena_root.add_child(rig)
	bell_rig = rig
	_place_bell_rig()
	for hand in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		var wps := _left_waypoints if hand == ZenoEnums.Hand.LEFT else _right_waypoints
		if bell_rig.has_handle(hand) and wps.size() >= 2:
			bell_rig.set_handle_target(hand, body_frame.to_godot_world(_get_prime_pos(wps)), false)
	bell_rig.update_rig(0.016, _rest_pull())

func _place_bell_rig() -> void:
	if bell_rig == null:
		return
	_bell_pos_spec = _compute_bell_position_spec()
	_set_node_world_pos(bell_rig, _bell_pos_spec)
	bell_rig.rotation = Vector3(0.0, body_frame.get_godot_yaw_rad(), 0.0)

func _retire_bell_rig() -> void:
	if bell_rig != null:
		_retire_node(bell_rig)
	bell_rig = null

## Pull amount implied by a grip height: 0 at the press top (ropes up) .. 1 at shoulder height.
func _pull_for_height(hand: int, y: float) -> float:
	var wps := _left_waypoints if hand == ZenoEnums.Hand.LEFT else _right_waypoints
	if wps.size() < 2:
		return 0.0
	var y_low: float = wps[0].y
	var y_high: float = wps[wps.size() - 1].y
	return clampf((y_high - y) / maxf(0.05, y_high - y_low), 0.0, 1.0)

## Fingers wrap the rope grips for the whole round.
func get_hand_pose_override() -> int:
	return HAND_POSE_GRIP

func _rest_pull() -> float:
	return 1.0 if current_set == 1 else 0.0

func update_mechanic(
	dt: float,
	head_local_spec: Vector3,
	head_fwd_local_spec: Vector3,
	head_speed_deg_s: float,
	prev_left_local_spec: Vector3,
	curr_left_local_spec: Vector3,
	left_speed_mps: float,
	prev_right_local_spec: Vector3,
	curr_right_local_spec: Vector3,
	right_speed_mps: float,
	left_roll_deg: float,
	right_roll_deg: float
) -> void:
	super.update_mechanic(dt, head_local_spec, head_fwd_local_spec, head_speed_deg_s,
		prev_left_local_spec, curr_left_local_spec, left_speed_mps,
		prev_right_local_spec, curr_right_local_spec, right_speed_mps,
		left_roll_deg, right_roll_deg)
	_update_bell_rig(dt, curr_left_local_spec, curr_right_local_spec)

func _update_bell_rig(dt: float, left_spec: Vector3, right_spec: Vector3) -> void:
	if bell_rig == null or body_frame == null:
		return
	var pull_sum := 0.0
	var pull_n := 0
	for hand in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		if not bell_rig.has_handle(hand):
			continue
		var wps := _left_waypoints if hand == ZenoEnums.Hand.LEFT else _right_waypoints
		if wps.size() < 2:
			continue
		var hand_spec := left_spec if hand == ZenoEnums.Hand.LEFT else right_spec
		var grip_spec := body_frame.from_godot_world(bell_rig.get_handle_world(hand))
		var d := hand_spec.distance_to(grip_spec)
		var attached := bell_rig.is_handle_attached(hand)
		attached = _is_primed(hand) or d <= GRIP_ATTACH_RADIUS_M or (attached and d <= GRIP_RELEASE_RADIUS_M)
		var goal_world := body_frame.to_godot_world(hand_spec if attached else _get_prime_pos(wps))
		var grip = get_hand_grip_world(hand)
		if attached and grip is Transform3D:
			# Held grip sits inside the fist, its rope end on the thumb side.
			goal_world = (grip as Transform3D).origin
			bell_rig.set_handle_axis(hand, (grip as Transform3D).basis.y)
		else:
			bell_rig.set_handle_axis(hand, Vector3.ZERO)
		bell_rig.set_handle_target(hand, goal_world, attached)
		pull_sum += _pull_for_height(hand, grip_spec.y)
		pull_n += 1
		var h := 0 if hand == ZenoEnums.Hand.LEFT else 1
		var hit_now := _left_hit if hand == ZenoEnums.Hand.LEFT else _right_hit
		if hit_now and not bool(_hit_seen[h]):
			bell_rig.ring(0.35)
		_hit_seen[h] = hit_now
	if reps_done > _last_reps_seen:
		bell_rig.ring(1.0)
		_last_reps_seen = reps_done
	bell_rig.update_rig(dt, pull_sum / float(pull_n) if pull_n > 0 else _rest_pull())

func simulate_auto_action() -> void:
	super.simulate_auto_action()
	if bell_rig != null and reps_done > _last_reps_seen:
		bell_rig.ring(1.0)
		_last_reps_seen = reps_done

## Targets are flat glowing rings around the ropes (start ring + hand-coloured end ring), so the
## path reads as "slide the grip along the rope" rather than "touch a floating object".
func _create_target_visual(col: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "RopeTargetRing"
	var ring := make_thin_torus(0.072, 0.0045, 32, 8)
	_attach_mesh(ring, _make_clean_material(col.lightened(0.15), 0.70, 0.85), root)
	var halo := SphereMesh.new()
	halo.radius = 0.06
	halo.height = 0.12
	halo.radial_segments = 18
	halo.rings = 10
	_attach_mesh(halo, create_soft_fade_material(col.lightened(0.20), 0.16, 2.4), root)
	if arena_root != null:
		arena_root.add_child(root)
	return root

func _spawn_set_targets() -> void:
	super._spawn_set_targets()
	for n in [_left_prime_node, _right_prime_node]:
		if n != null:
			for c in n.get_children():
				(c as Node3D).rotation_degrees = Vector3.ZERO

func apply_target_distance_offset(new_offset_m: float) -> void:
	super.apply_target_distance_offset(new_offset_m)
	_place_bell_rig()

func clear_arena() -> void:
	_retire_bell_rig()
	super.clear_arena()
