class_name ZenoHandVisual
extends Node3D

## Rigged textured hand (res://assets/Hand_textured.glb — "Rigged Low Poly Hand" by Stickman,
## Sketchfab, CC BY 4.0) that replaces the old debug hand spheres.
## The model is a RIGHT hand; the left hand is mirrored on X. The rig is re-framed at runtime
## into the OpenXR palm-joint convention (palm centre at origin, fingers -Z, back of hand +Y,
## right thumb -X) so hand tracking can drive it directly with the palm pose, while controllers
## wrap it around the grip in a thumb-up fist. Finger curl (0 = open, 1 = fist) follows real
## tracked joints (hand tracking) or trigger/grip (controllers).

const HAND_GLB_PATH: String = "res://assets/Hand_textured.glb"
const HAND_LENGTH_M: float = 0.185
const CURL_SMOOTH_RATE: float = 18.0
## Closed punching fist (thumb folded over the fingers), used automatically in Board Smash.
const FIST_CURLS: Array[float] = [0.85, 1.0, 1.0, 1.0, 1.0]
## Soft open cup (palms holding a ball of energy), used while charging the Wide Split chi orb.
const CUP_CURLS: Array[float] = [0.20, 0.32, 0.36, 0.40, 0.44]
## Controller aim pose -> palm centre (local to the aim pose, right hand; X mirrored for left).
const CONTROLLER_PALM_OFFSET := Vector3(0.022, -0.030, 0.075)
## Hand-identity marker on the back of each hand, in the same colours the game uses for that
## hand's targets (Board Smash boards, two-set targets, dials, trails): Mint = LEFT, Amber = RIGHT.
const LEFT_MARKER_COLOR := Color(0.32, 0.85, 0.72)
const RIGHT_MARKER_COLOR := Color(0.95, 0.68, 0.28)
## Palm-frame offset: back of the hand is +Y, fingers -Z (palm centre at origin).
const MARKER_OFFSET := Vector3(0.0, 0.021, 0.012)
const MARKER_RADIUS_M: float = 0.017

# [thumb, index, middle, ring, pinky]: [bone name, max curl deg]
const THUMB_FOLD_PALM_MIX: float = 0.55
const FINGER_CHAINS := [
	[["Bone.002_02", 30.0], ["Bone.003_03", 55.0], ["Bone.004_04", 60.0]],
	[["Bone.006_06", 72.0], ["Bone.007_07", 100.0]],
	[["Bone.009_09", 76.0], ["Bone.010_010", 102.0]],
	[["Bone.012_012", 80.0], ["Bone.013_013", 100.0]],
	[["Bone.015_015", 84.0], ["Bone.016_016", 96.0]]
]

var is_left: bool = false
var model_loaded: bool = false
var _model_root: Node3D = null
var _skeleton: Skeleton3D = null
var _finger_bones: Array = [] # per finger: Array of {idx, rest, axis, max_rad}
var _curls := PackedFloat32Array([0.22, 0.22, 0.22, 0.22, 0.22])
var _target_curls := PackedFloat32Array([0.22, 0.22, 0.22, 0.22, 0.22])
var side_marker: Node3D = null

static func get_hand_color(left_hand: bool) -> Color:
	return LEFT_MARKER_COLOR if left_hand else RIGHT_MARKER_COLOR

func setup(left_hand: bool) -> void:
	is_left = left_hand
	name = "LeftHandModel" if left_hand else "RightHandModel"
	_build_side_marker()
	var scene_root := DojoEnvironmentLoader.load_glb_scene(HAND_GLB_PATH) as Node3D
	if scene_root == null:
		_build_fallback_sphere()
		return
	for junk_name in ["Light", "Camera"]:
		var junk := scene_root.find_child(junk_name, true, false)
		if junk != null:
			junk.get_parent().remove_child(junk)
			junk.free()
	var skels := scene_root.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		scene_root.free()
		_build_fallback_sphere()
		return
	_skeleton = skels[0] as Skeleton3D
	_model_root = scene_root
	add_child(scene_root)
	DojoEnvironmentLoader.optimize_meshes(scene_root, false)
	scene_root.transform = _compute_model_reframe(scene_root)
	_build_finger_bones()
	model_loaded = true
	_apply_curls()

func _bone_pos(bone_name: String) -> Vector3:
	var idx := _skeleton.find_bone(bone_name)
	return _skeleton.get_bone_global_rest(idx).origin if idx >= 0 else Vector3.ZERO

func _compute_model_reframe(scene_root: Node3D) -> Transform3D:
	var skel_in_root := Transform3D.IDENTITY
	var n: Node = _skeleton
	while n != null and n != scene_root:
		if n is Node3D:
			skel_in_root = (n as Node3D).transform * skel_in_root
		n = n.get_parent()

	# Bone_00 is the forearm stub; Bone.001_01 starts at the wrist joint.
	var wrist := _bone_pos("Bone.001_01")
	var k_mid := _bone_pos("Bone.009_09")
	var k_idx := _bone_pos("Bone.006_06")
	var k_pinky := _bone_pos("Bone.015_015")
	var tip_mid := _bone_pos("Bone.010_end_019")
	var fwd := (k_mid - wrist).normalized()
	var thumb_side := k_idx - k_pinky
	thumb_side = (thumb_side - fwd * fwd.dot(thumb_side)).normalized()
	var back := fwd.cross(thumb_side).normalized()
	var src := Basis(-thumb_side, back, -fwd)
	var to_h := src.inverse()
	var s := HAND_LENGTH_M / maxf(0.001, wrist.distance_to(tip_mid))
	var palm_centre := wrist.lerp(k_mid, 0.5)
	var skel_to_h := Transform3D(to_h.scaled(Vector3.ONE * s), Vector3.ZERO)
	skel_to_h.origin = -(skel_to_h.basis * palm_centre)
	var mirror := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3.ZERO) if is_left else Transform3D.IDENTITY
	return mirror * skel_to_h * skel_in_root.affine_inverse()

func _build_finger_bones() -> void:
	_finger_bones.clear()
	var wrist := _bone_pos("Bone.001_01")
	var k_mid := _bone_pos("Bone.009_09")
	var fwd := (k_mid - wrist).normalized()
	var thumb_side := _bone_pos("Bone.006_06") - _bone_pos("Bone.015_015")
	thumb_side = (thumb_side - fwd * fwd.dot(thumb_side)).normalized()
	var palm_dir := -fwd.cross(thumb_side).normalized()
	for f in range(FINGER_CHAINS.size()):
		var bones: Array = []
		var chain: Array = FINGER_CHAINS[f]
		for bi in range(chain.size()):
			var spec: Array = chain[bi]
			# Fingers fold toward the palm. The thumb first swings its metacarpal toward the palm
			# (opposition), then folds its phalanges ACROSS the front of the index/middle fingers.
			var toward := palm_dir
			if f == 0:
				toward = palm_dir if bi == 0 else (palm_dir * THUMB_FOLD_PALM_MIX - thumb_side).normalized()
			var idx := _skeleton.find_bone(String(spec[0]))
			if idx < 0:
				continue
			var g_rest := _skeleton.get_bone_global_rest(idx).basis.orthonormalized()
			var dir := g_rest.y.normalized()
			var axis_skel := dir.cross(toward)
			if axis_skel.length_squared() < 1e-6:
				continue
			var axis_local := (g_rest.inverse() * axis_skel.normalized()).normalized()
			bones.append({
				"idx": idx,
				"rest": _skeleton.get_bone_rest(idx).basis.get_rotation_quaternion(),
				"axis": axis_local,
				"max_rad": deg_to_rad(float(spec[1]))
			})
		_finger_bones.append(bones)

## Small glowing gem + rim on the back of the hand (unshaded so it reads in any light).
func _build_side_marker() -> void:
	if side_marker != null:
		return
	var col := get_hand_color(is_left)
	side_marker = Node3D.new()
	side_marker.name = "HandSideMarker"
	side_marker.position = MARKER_OFFSET
	add_child(side_marker)

	var gem := CylinderMesh.new()
	gem.top_radius = MARKER_RADIUS_M
	gem.bottom_radius = MARKER_RADIUS_M
	gem.height = 0.005
	gem.radial_segments = 16
	gem.rings = 1
	var gem_mat := StandardMaterial3D.new()
	gem_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gem_mat.albedo_color = col
	var gem_mi := MeshInstance3D.new()
	gem_mi.mesh = gem
	gem_mi.material_override = gem_mat
	gem_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	side_marker.add_child(gem_mi)

	var rim := TorusMesh.new()
	rim.inner_radius = MARKER_RADIUS_M + 0.001
	rim.outer_radius = MARKER_RADIUS_M + 0.004
	rim.rings = 20
	rim.ring_segments = 6
	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_mat.albedo_color = Color(0.97, 0.98, 0.95)
	var rim_mi := MeshInstance3D.new()
	rim_mi.mesh = rim
	rim_mi.material_override = rim_mat
	rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	side_marker.add_child(rim_mi)

func _build_fallback_sphere() -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.032
	sm.height = 0.064
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func set_target_curls(curls: PackedFloat32Array) -> void:
	for i in range(mini(5, curls.size())):
		var c := curls[i]
		_target_curls[i] = clampf(c, 0.0, 1.0) if is_finite(c) else _target_curls[i]

func get_curl(finger: int) -> float:
	return _curls[finger] if finger >= 0 and finger < 5 else 0.0

func step_curls(dt: float) -> void:
	var a := clampf(dt * CURL_SMOOTH_RATE, 0.0, 1.0)
	for i in range(5):
		_curls[i] = lerpf(_curls[i], _target_curls[i], a)
	_apply_curls()

func _apply_curls() -> void:
	if _skeleton == null:
		return
	for f in range(_finger_bones.size()):
		for b in _finger_bones[f]:
			var q := (b["rest"] as Quaternion) * Quaternion(b["axis"] as Vector3, float(b["max_rad"]) * _curls[f])
			_skeleton.set_bone_pose_rotation(int(b["idx"]), q)

## Hand tracking: palm joint pose maps 1:1 onto the re-framed model.
func place_from_palm(palm_origin_world: Vector3, palm_basis_world: Basis) -> void:
	global_transform = Transform3D(palm_basis_world.orthonormalized(), palm_origin_world)

## Converts Godot 4.3+ XRHandTracker joint basis (SkeletonProfileHumanoid convention: +Y along
## fingers, -Z out of back of hand, +X right thumb / -X left thumb, produced by Godot's OpenXR
## Quaternion(0, -sqrt(0.5), sqrt(0.5), 0) adjustment) into the OpenXR palm convention expected by
## ZenoHandVisual (-Z along fingers, +Y out of back of hand, -X right thumb / +X left thumb).
static func humanoid_joint_to_palm_basis(ht_basis: Basis) -> Basis:
	var b := ht_basis.orthonormalized()
	return Basis(-b.x, -b.z, -b.y).orthonormalized()

## Builds the right-handed OpenXR palm basis (-Z fingers, +Y back of hand, -X right thumb / +X left
## thumb) directly from 3D wrist + knuckle joint positions, matching _compute_model_reframe() 1:1
## regardless of XR runtime quaternion conventions. Returns Basis.IDENTITY only if inputs collapse;
## check can_build_palm_basis_from_joints() first when joint validity is uncertain.
static func can_build_palm_basis_from_joints(
	wrist: Vector3,
	index_knuckle: Vector3,
	middle_knuckle: Vector3,
	pinky_knuckle: Vector3
) -> bool:
	if not (wrist.is_finite() and index_knuckle.is_finite() and middle_knuckle.is_finite() and pinky_knuckle.is_finite()):
		return false
	var raw_fwd := middle_knuckle - wrist
	var raw_across := pinky_knuckle - index_knuckle
	if raw_fwd.length_squared() < 0.0004 or raw_across.length_squared() < 0.0001:
		return false
	var fwd := raw_fwd.normalized()
	var ortho := raw_across - fwd * fwd.dot(raw_across)
	return ortho.length_squared() >= 1e-5

static func palm_basis_from_joints(
	wrist: Vector3,
	index_knuckle: Vector3,
	middle_knuckle: Vector3,
	pinky_knuckle: Vector3,
	left_hand: bool
) -> Basis:
	var fwd := (middle_knuckle - wrist).normalized()
	var across := (index_knuckle - pinky_knuckle) if left_hand else (pinky_knuckle - index_knuckle)
	var x_axis := (across - fwd * fwd.dot(across)).normalized()
	var y_axis := x_axis.cross(fwd).normalized()
	return Basis(x_axis, y_axis, -fwd).orthonormalized()

## Converts an aim-pose basis (+Y thumb-up, -Z forward) into the OpenXR palm basis for that hand.
static func aim_to_palm_basis(aim_basis: Basis, left_hand: bool) -> Basis:
	var roll := Basis(Vector3.BACK, deg_to_rad(90.0 if left_hand else -90.0))
	return (aim_basis.orthonormalized() * roll).orthonormalized()

## Controllers (aim pose): thumb-up fist wrapped around the grip, palm slightly behind the aim origin.
func place_from_controller(aim_origin_world: Vector3, aim_basis_world: Basis) -> void:
	var roll := Basis(Vector3.BACK, deg_to_rad(90.0 if is_left else -90.0))
	var off := CONTROLLER_PALM_OFFSET * Vector3(-1.0 if is_left else 1.0, 1.0, 1.0)
	var aim := Transform3D(aim_basis_world.orthonormalized(), aim_origin_world)
	global_transform = aim * Transform3D(roll, off)
