class_name ZenoHandVisual
extends Node3D

## Rigged textured hand (res://assets/Hand_textured.glb — "Rigged Low Poly Hand" by Stickman,
## Sketchfab, CC BY 4.0) that replaces the old debug hand spheres.
## The model is a RIGHT hand; the left hand is mirrored on X. The rig is re-framed at runtime
## into a palm frame (palm centre at origin, fingers -Z, back of hand +Y, right thumb -X) and
## wrapped around the held controller's grip in a thumb-up fist. ZenoFit is controller-only:
## finger curl (0 = open, 1 = fist) follows the controller's trigger/grip.

const HAND_GLB_PATH: String = "res://assets/Hand_textured.glb"
const HAND_LENGTH_M: float = 0.185
const CURL_SMOOTH_RATE: float = 18.0
## Closed punching fist (thumb folded over the fingers), used automatically in Board Smash.
const FIST_CURLS: Array[float] = [0.85, 1.0, 1.0, 1.0, 1.0]
## Soft open cup (palms holding a ball of energy), used while charging the Wide Split chi orb.
const CUP_CURLS: Array[float] = [0.20, 0.32, 0.36, 0.40, 0.44]
## Relaxed "holding a handle" curl: the fingers wrap a ~3 cm grip (swords, fans, rope grips).
const GRIP_CURLS: Array[float] = [0.70, 0.80, 0.80, 0.80, 0.80]
## Centre of the fist cavity at GRIP_CURLS in the palm frame (right hand; X mirrored for the left),
## measured from the rig: under the palm (-Y) and inside the curled fingers (-Z), between the
## index and pinky. A held object's grip goes exactly here so it never cuts through the fingers.
const GRIP_OFFSET := Vector3(0.007, -0.025, -0.029)
## Controller aim pose -> palm centre (local to the aim pose, right hand; X mirrored for left).
const CONTROLLER_PALM_OFFSET := Vector3(0.022, -0.030, 0.075)
## Hand-identity marker on the back of each hand, in the same colours the game uses for that
## hand's targets (Board Smash boards, two-set targets, dials, trails): Mint = LEFT, Amber = RIGHT.
const LEFT_MARKER_COLOR := Color(0.32, 0.85, 0.72)
const RIGHT_MARKER_COLOR := Color(0.95, 0.68, 0.28)
## Palm-frame offset: back of the hand is +Y, fingers -Z (palm centre at origin).
const MARKER_OFFSET := Vector3(0.0, 0.021, 0.012)
const MARKER_RADIUS_M: float = 0.017
const GHOST_TRAIL_DOTS: int = 5
const GHOST_TRAIL_INTERVAL_S: float = 0.052
const GHOST_TRAIL_SPACING_M: float = 0.024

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
var _ghost_trail_dots: Array[MeshInstance3D] = []
var _ghost_trail_positions: Array[Vector3] = []
var _ghost_trail_elapsed_s: float = 0.0

static func get_hand_color(left_hand: bool) -> Color:
	return LEFT_MARKER_COLOR if left_hand else RIGHT_MARKER_COLOR

func setup(left_hand: bool, ghost: bool = false) -> void:
	is_left = left_hand
	name = "LeftHandModel" if left_hand else "RightHandModel"
	if not ghost:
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

func setup_ghost(left_hand: bool, curls: PackedFloat32Array, with_trail: bool = true) -> void:
	setup(left_hand, true)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(get_hand_color(left_hand), 0.52)
	for child in find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_target_curls(curls)
	step_curls(1.0)
	if with_trail:
		_create_ghost_trail()

func _create_ghost_trail() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.010
	sphere.height = 0.020
	sphere.radial_segments = 10
	sphere.rings = 4
	var trail := Node3D.new()
	trail.name = "GhostMotionTrail"
	trail.top_level = true
	add_child(trail)
	for i in range(GHOST_TRAIL_DOTS):
		var fade := float(i) / float(GHOST_TRAIL_DOTS - 1)
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(get_hand_color(is_left), lerpf(0.91, 0.28, fade))
		var dot := MeshInstance3D.new()
		dot.mesh = sphere
		dot.material_override = material
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.scale = Vector3.ONE * lerpf(1.0, 0.48, fade)
		dot.hide()
		trail.add_child(dot)
		_ghost_trail_dots.append(dot)

func update_ghost_trail(dt: float) -> void:
	if _ghost_trail_dots.is_empty():
		return
	var palm := global_position if is_inside_tree() else position
	_ghost_trail_elapsed_s += dt
	# Discard stale samples if the demo jumps after a hitch or a recenter.
	if _ghost_trail_elapsed_s >= GHOST_TRAIL_INTERVAL_S * float(GHOST_TRAIL_DOTS):
		_ghost_trail_positions.clear()
	if _ghost_trail_positions.is_empty() or _ghost_trail_elapsed_s >= GHOST_TRAIL_INTERVAL_S:
		_ghost_trail_positions.push_front(palm)
		if _ghost_trail_positions.size() > GHOST_TRAIL_DOTS:
			_ghost_trail_positions.pop_back()
		_ghost_trail_elapsed_s = 0.0
	var last_visible_pos := palm
	for i in range(_ghost_trail_dots.size()):
		var dot := _ghost_trail_dots[i]
		dot.hide()
		if i < _ghost_trail_positions.size():
			var sample := _ghost_trail_positions[i]
			if sample.distance_to(last_visible_pos) >= GHOST_TRAIL_SPACING_M:
				dot.position = sample
				dot.show()
				last_visible_pos = sample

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

## Current finger joint + tip positions (after curls) in this node's palm frame; works headless
## (skeleton global poses are composed by hand). Used by the grip clearance test.
func get_finger_points_local() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _skeleton == null:
		return out
	var sk_in_hand := Transform3D.IDENTITY
	var n: Node = _skeleton
	while n != null and n != self:
		if n is Node3D:
			sk_in_hand = (n as Node3D).transform * sk_in_hand
		n = n.get_parent()
	for f in range(1, FINGER_CHAINS.size()):
		for spec in FINGER_CHAINS[f]:
			var idx := _skeleton.find_bone(String(spec[0]))
			if idx < 0:
				continue
			for b in [idx] + Array(_skeleton.get_bone_children(idx)):
				var g := _skeleton.get_bone_pose(int(b))
				var par := _skeleton.get_bone_parent(int(b))
				while par >= 0:
					g = _skeleton.get_bone_pose(par) * g
					par = _skeleton.get_bone_parent(par)
				out.append(sk_in_hand * g.origin)
	return out

## World transform of a held object's grip: origin = centre of the closed fist (GRIP_OFFSET);
## +Y = grip axis leaving the fist on the THUMB side (where a sword blade / fan ribs come out);
## +Z = the hand's +Z (back toward the wrist, i.e. toward the player for a thumb-up hold);
## +X = Y x Z (the back-of-hand normal for the right hand). Works in and out of the scene tree.
func get_grip_world() -> Transform3D:
	var xf := global_transform if is_inside_tree() else transform
	var b := xf.basis.orthonormalized()
	var y := b.x * (1.0 if is_left else -1.0)
	var z := b.z
	var x := y.cross(z).normalized()
	var off := GRIP_OFFSET * Vector3(-1.0 if is_left else 1.0, 1.0, 1.0)
	return Transform3D(Basis(x, y, z), xf * off)

## Controllers (aim pose): thumb-up fist wrapped around the grip, palm slightly behind the aim origin.
func place_from_controller(aim_origin_world: Vector3, aim_basis_world: Basis) -> void:
	var roll := Basis(Vector3.BACK, deg_to_rad(90.0 if is_left else -90.0))
	var off := CONTROLLER_PALM_OFFSET * Vector3(-1.0 if is_left else 1.0, 1.0, 1.0)
	var aim := Transform3D(aim_basis_world.orthonormalized(), aim_origin_world)
	global_transform = aim * Transform3D(roll, off)
