class_name ExercisePracticeGuide
extends Node3D

const PERIOD_S := 3.4
const HAND_SCALE := 0.64

var _hands: Dictionary = {}
var _gaze_marker: MeshInstance3D
var _elapsed_s := 0.0

static func gaze_progress(exercise_id: int, phase: float) -> float:
	if exercise_id == ZenoEnums.ExerciseId.HORIZON_GAZE:
		return smoothstep(0.08, 0.46, phase) * (1.0 - smoothstep(0.84, 1.0, phase))
	return MechanicBase.practice_motion_progress(phase)

func setup(mechanic: MechanicBase) -> void:
	name = "ExercisePracticeGuide"
	for hand in [ZenoEnums.Hand.LEFT, ZenoEnums.Hand.RIGHT]:
		var is_left: bool = hand == ZenoEnums.Hand.LEFT
		if (is_left and mechanic.hand_mode == ZenoEnums.HandMode.RIGHT_ONLY) \
			or (not is_left and mechanic.hand_mode == ZenoEnums.HandMode.LEFT_ONLY) \
			or not mechanic.get_practice_hand_position(hand, 0.0).is_finite():
			continue
		var ghost := ZenoHandVisual.new()
		add_child(ghost)
		ghost.setup_ghost(is_left, PackedFloat32Array(ZenoHandVisual.GRIP_CURLS))
		_hands[hand] = ghost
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
	for hand: int in _hands:
		var ghost: ZenoHandVisual = _hands[hand]
		var position_spec := mechanic.get_practice_hand_position(hand, phase)
		var roll := Basis(Vector3.BACK, deg_to_rad(-mechanic.get_practice_hand_roll(hand, phase)))
		if position_spec.is_finite():
			ghost.place_from_controller(body.to_godot_world(position_spec), yaw * roll)
			ghost.scale = Vector3.ONE * HAND_SCALE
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
