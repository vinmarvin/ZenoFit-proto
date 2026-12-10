class_name ExercisePracticeGuide
extends Node3D

const PERIOD_S := 3.4
const HAND_SCALE := 0.64
const WRIST_ARC_RADIUS_M := 0.118
const WRIST_ARC_SEGMENTS := 18

var _hands: Dictionary = {}
var _wrist_arcs: Dictionary = {}
var _gaze_marker: MeshInstance3D
var _elapsed_s := 0.0

static func gaze_progress(exercise_id: int, phase: float) -> float:
	if exercise_id == ZenoEnums.ExerciseId.HORIZON_GAZE:
		return smoothstep(0.08, 0.46, phase) * (1.0 - smoothstep(0.84, 1.0, phase))
	return MechanicBase.practice_motion_progress(phase)

func setup(mechanic: MechanicBase) -> void:
	name = "ExercisePracticeGuide"
	var wrist := mechanic as WristTwistMechanic
	for hand in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		var is_left: bool = hand == ZenoEnums.Hand.LEFT
		if (is_left and mechanic.hand_mode == ZenoEnums.HandMode.RIGHT_ONLY) \
			or (not is_left and mechanic.hand_mode == ZenoEnums.HandMode.LEFT_ONLY) \
			or not mechanic.get_practice_hand_position(hand, 0.0).is_finite():
			continue
		var ghost := ZenoHandVisual.new()
		add_child(ghost)
		ghost.setup_ghost(is_left, PackedFloat32Array(ZenoHandVisual.GRIP_CURLS), wrist == null)
		_hands[hand] = ghost
		if wrist != null:
			_wrist_arcs[hand] = _create_wrist_arc(wrist.get_practice_target_roll(hand), is_left)
	if mechanic.get_practice_gaze_target().is_finite():
		_gaze_marker = MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.047
		sphere.height = 0.094
		_gaze_marker.mesh = sphere
		_gaze_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.82, 0.93, 1.0, 0.70)
		_gaze_marker.material_override = material
		add_child(_gaze_marker)
	step(mechanic, 0.0)

func step(mechanic: MechanicBase, dt: float) -> void:
	if mechanic.practice_completed:
		hide()
		return
	_elapsed_s += dt
	var phase := fposmod(_elapsed_s, PERIOD_S) / PERIOD_S
	var body := mechanic.body_frame
	var yaw := Basis(Vector3.UP, body.get_godot_yaw_rad())
	var wrist := mechanic as WristTwistMechanic
	for hand: int in _hands:
		var ghost: ZenoHandVisual = _hands[hand]
		var position_spec := mechanic.get_practice_hand_position(hand, phase)
		ghost.visible = position_spec.is_finite() and (wrist == null or not wrist.is_practice_wrist_locked(hand))
		if wrist != null:
			var arc: MeshInstance3D = _wrist_arcs[hand]
			arc.visible = ghost.visible
			if arc.visible:
				# Slightly player-side of the wrist so the held prop leaves the arrow readable.
				var arc_center := position_spec - Vector3(0.0, 0.0, 0.08)
				var pose := Transform3D(yaw, body.to_godot_world(arc_center))
				if arc.is_inside_tree():
					arc.global_transform = pose
				else:
					arc.transform = pose
		if not ghost.visible:
			continue
		var roll := Basis(Vector3.BACK, deg_to_rad(-mechanic.get_practice_hand_roll(hand, phase)))
		ghost.place_from_controller(body.to_godot_world(position_spec), yaw * roll)
		ghost.scale = Vector3.ONE * HAND_SCALE
		ghost.update_ghost_trail(dt)
	if _gaze_marker != null:
		var target := mechanic.get_practice_gaze_target()
		var progress := gaze_progress(mechanic.exercise_id, phase)
		var radius := Vector2(target.x, target.z).length()
		var angle := atan2(target.x, target.z) * progress
		var marker := Vector3(sin(angle) * radius, target.y + 0.10 * (1.0 - progress), cos(angle) * radius)
		var world_pos := body.to_godot_world(marker)
		if _gaze_marker.is_inside_tree():
			_gaze_marker.global_position = world_pos
		else:
			_gaze_marker.position = world_pos

func _create_wrist_arc(target_roll_deg: float, is_left: bool) -> MeshInstance3D:
	var arc := MeshInstance3D.new()
	arc.name = "WristRotationArrowLeft" if is_left else "WristRotationArrowRight"
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := ImmediateMesh.new()
	var sweep := deg_to_rad(-target_roll_deg)
	var start := PI * 0.5
	var end := start + sweep
	var tint := ZenoHandVisual.get_hand_color(is_left)
	# An ivory arrow with a dark edge stays legible over both the fan and the room.
	for layer in range(2):
		var border := layer == 0
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = Color(0.06, 0.12, 0.13) if border else Color(0.98, 0.98, 0.91).lerp(tint, 0.22)
		var half_width := 0.009 if border else 0.005
		var depth := 0.0 if border else 0.001
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
		for segment in range(WRIST_ARC_SEGMENTS):
			var a := start + sweep * float(segment) / float(WRIST_ARC_SEGMENTS)
			var b := start + sweep * float(segment + 1) / float(WRIST_ARC_SEGMENTS)
			var r1 := Vector3(cos(a), sin(a), 0.0)
			var r2 := Vector3(cos(b), sin(b), 0.0)
			var lift := Vector3(0.0, 0.0, depth)
			var inner_a := r1 * (WRIST_ARC_RADIUS_M - half_width) + lift
			var outer_a := r1 * (WRIST_ARC_RADIUS_M + half_width) + lift
			var inner_b := r2 * (WRIST_ARC_RADIUS_M - half_width) + lift
			var outer_b := r2 * (WRIST_ARC_RADIUS_M + half_width) + lift
			for vertex in [inner_a, outer_a, outer_b, inner_a, outer_b, inner_b]:
				mesh.surface_add_vertex(vertex)
		var radial := Vector3(cos(end), sin(end), 0.0)
		var tangent := Vector3(-sin(end), cos(end), 0.0) * signf(sweep)
		var tip := radial * WRIST_ARC_RADIUS_M + Vector3(0.0, 0.0, depth)
		var wing := 0.025 if border else 0.018
		var tail := tip - tangent * (0.032 if border else 0.025)
		mesh.surface_add_vertex(tip + tangent * (0.024 if border else 0.016))
		mesh.surface_add_vertex(tail + radial * wing)
		mesh.surface_add_vertex(tail - radial * wing)
		mesh.surface_end()
	arc.mesh = mesh
	add_child(arc)
	return arc
