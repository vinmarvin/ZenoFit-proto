class_name KarateBoardProp
extends Node3D

## Interactive wooden karate breaking board (res://assets/KarateBoard.glb, 604 tris).
## Tints intact/fractured boards in hand colors (Mint left / Amber right) with 4-edge
## glowing borders and high-contrast directional slash chevron/diamond indicators.

const KARATE_BOARD_GLB_PATH: String = "res://assets/KarateBoard.glb"

var intact_node: Node3D = null
var half_left_node: Node3D = null
var half_right_node: Node3D = null
var splinter_nodes: Array[Node3D] = []
var anim_player: AnimationPlayer = null
var chevron_node: Node3D = null
var board_accent_color: Color = Color(0.32, 0.85, 0.72)
var is_broken: bool = false
var _tinted_materials: Array[Material] = []

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_clear_board_surface_overrides(self)

func _clear_board_surface_overrides(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for surf_idx in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(surf_idx, null)
	for child in node.get_children():
		_clear_board_surface_overrides(child)

static func _load_raw_glb(path: String) -> Node:
	if FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.size() > 0:
			var gltf := GLTFDocument.new()
			var st := GLTFState.new()
			if gltf.append_from_buffer(bytes, "res://assets/", st) == OK:
				return gltf.generate_scene(st)
	return null

## `tinted = false` keeps the natural wood look: no hand-color tint and no glowing rim.
func setup_board(accent_color: Color = Color(0.32, 0.85, 0.72), slash_dir: String = "none", tinted: bool = true) -> void:
	is_broken = false
	board_accent_color = accent_color
	chevron_node = null
	_clear_board_surface_overrides(self)
	_tinted_materials.clear()
	for child in get_children():
		remove_child(child)
		child.free()
	splinter_nodes.clear()

	var scene_root := DojoEnvironmentLoader.load_glb_scene(KARATE_BOARD_GLB_PATH)
	if scene_root == null:
		scene_root = _load_raw_glb(KARATE_BOARD_GLB_PATH)
	if scene_root == null:
		return

	add_child(scene_root)
	DojoEnvironmentLoader.optimize_meshes(scene_root, false)
	var mat_cache: Dictionary = {}
	if tinted:
		_tint_board_meshes(scene_root, accent_color, mat_cache)

	intact_node = scene_root.find_child("Board_Intact", true, false) as Node3D
	half_left_node = scene_root.find_child("Board_Half_Left", true, false) as Node3D
	half_right_node = scene_root.find_child("Board_Half_Right", true, false) as Node3D
	for i in range(1, 7):
		var sp := scene_root.find_child("Splinter_%d" % i, true, false) as Node3D
		if sp != null:
			splinter_nodes.append(sp)
	anim_player = scene_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim_player != null:
		anim_player.stop()

	if tinted:
		_attach_hand_cue_rim(accent_color)
	_attach_slash_indicator(slash_dir)
	set_intact_state()

func _tint_board_meshes(node: Node, accent_color: Color, mat_cache: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			var tinted_albedo := accent_color.lightened(0.22)
			for surf_idx in range(mi.mesh.get_surface_count()):
				var src := mi.get_surface_override_material(surf_idx)
				if src == null:
					src = mi.mesh.surface_get_material(surf_idx)
				if mat_cache.has(src):
					mi.set_surface_override_material(surf_idx, mat_cache[src])
					continue
				var mat: StandardMaterial3D
				if src is BaseMaterial3D:
					var dup := (src as BaseMaterial3D).duplicate()
					mat = dup as StandardMaterial3D if dup is StandardMaterial3D else StandardMaterial3D.new()
				else:
					mat = StandardMaterial3D.new()
				mat.albedo_color = tinted_albedo
				mat.emission_enabled = true
				mat.emission = accent_color
				mat.emission_energy_multiplier = 0.42
				mat.roughness = 0.38
				mat_cache[src] = mat
				_tinted_materials.append(mat)
				mi.set_surface_override_material(surf_idx, mat)
	for child in node.get_children():
		_tint_board_meshes(child, accent_color, mat_cache)

func _attach_hand_cue_rim(accent_color: Color) -> void:
	if intact_node == null:
		return
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = accent_color
	rim_mat.emission_enabled = true
	rim_mat.emission = accent_color
	rim_mat.emission_energy_multiplier = 0.85
	rim_mat.roughness = 0.3

	var horiz_mesh := BoxMesh.new()
	horiz_mesh.size = Vector3(0.286, 0.011, 0.022)
	var vert_mesh := BoxMesh.new()
	vert_mesh.size = Vector3(0.011, 0.254, 0.022)

	var edges := [
		["AccentTop", horiz_mesh, Vector3(0.0, 0.122, 0.0)],
		["AccentBottom", horiz_mesh, Vector3(0.0, -0.122, 0.0)],
		["AccentLeft", vert_mesh, Vector3(-0.138, 0.0, 0.0)],
		["AccentRight", vert_mesh, Vector3(0.138, 0.0, 0.0)]
	]
	for edge in edges:
		var bar := MeshInstance3D.new()
		bar.name = edge[0]
		bar.mesh = edge[1]
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.material_override = rim_mat
		bar.position = edge[2]
		intact_node.add_child(bar)

## Centre target ring on both faces of the intact board: Board Smash only breaks on a centre hit.
## Same emissive StandardMaterial3D features as the accent rim, so no extra shader variant.
func attach_center_target(radius_m: float) -> void:
	if intact_node == null:
		return
	for old_ring in intact_node.find_children("CenterTarget*", "", false, false):
		old_ring.free()
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = board_accent_color
	ring_mat.emission_enabled = true
	ring_mat.emission = board_accent_color
	ring_mat.emission_energy_multiplier = 0.85
	ring_mat.roughness = 0.3
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.02, radius_m - 0.007)
	torus.outer_radius = radius_m + 0.003
	torus.rings = 32
	torus.ring_segments = 6
	for face in [["CenterTargetFront", 0.0105], ["CenterTargetBack", -0.0105]]:
		var ring := MeshInstance3D.new()
		ring.name = face[0]
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.material_override = ring_mat
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0) # torus lies in XZ; turn it onto the board face (XY)
		ring.position = Vector3(0.0, 0.0, float(face[1]))
		ring.scale = Vector3(1.0, 0.35, 1.0) # flatten the tube so it sits on the face
		intact_node.add_child(ring)

func _attach_slash_indicator(slash_dir: String) -> void:
	if intact_node == null or slash_dir.is_empty() or slash_dir == "none":
		chevron_node = null
		return
	var dir_angles := {"down": 0.0, "right": 90.0, "up": 180.0, "left": -90.0}
	if slash_dir != "any" and not dir_angles.has(slash_dir):
		chevron_node = null
		return

	chevron_node = Node3D.new()
	chevron_node.name = "ChevronIndicator"
	intact_node.add_child(chevron_node)

	var ind_mat := StandardMaterial3D.new()
	ind_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ind_mat.albedo_color = Color(0.97, 0.99, 1.0)

	if slash_dir == "any":
		var diamond := MeshInstance3D.new()
		diamond.name = "AnyDiamond"
		var box := BoxMesh.new()
		box.size = Vector3(0.052, 0.052, 0.024)
		diamond.mesh = box
		diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		diamond.material_override = ind_mat
		diamond.rotation_degrees = Vector3(0.0, 0.0, 45.0)
		chevron_node.add_child(diamond)
		return

	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(0.020, 0.086, 0.024)
	for arm_spec in [
		["ChevronArmL", Vector3(-0.024, -0.014, 0.0), 45.0],
		["ChevronArmR", Vector3(0.024, -0.014, 0.0), -45.0]
	]:
		var arm := MeshInstance3D.new()
		arm.name = arm_spec[0]
		arm.mesh = arm_mesh
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm.material_override = ind_mat
		arm.position = arm_spec[1]
		arm.rotation_degrees = Vector3(0.0, 0.0, arm_spec[2])
		chevron_node.add_child(arm)

	chevron_node.rotation_degrees = Vector3(0.0, 0.0, float(dir_angles[slash_dir]))

func set_intact_state() -> void:
	is_broken = false
	if intact_node != null:
		intact_node.visible = true
	if half_left_node != null:
		half_left_node.visible = false
	if half_right_node != null:
		half_right_node.visible = false
	for sp in splinter_nodes:
		sp.visible = false
	if anim_player != null:
		anim_player.stop()

func trigger_break() -> void:
	if is_broken:
		return
	is_broken = true
	if intact_node != null:
		intact_node.visible = false
	if half_left_node != null:
		half_left_node.visible = true
	if half_right_node != null:
		half_right_node.visible = true
	for sp in splinter_nodes:
		sp.visible = true

	if anim_player != null:
		var anim_name := ""
		if anim_player.has_animation("Break"):
			anim_name = "Break"
		else:
			var list := anim_player.get_animation_list()
			if list.size() > 0:
				anim_name = list[0]
		if not anim_name.is_empty():
			var anim := anim_player.get_animation(anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_NONE
			anim_player.play(anim_name)

	if is_inside_tree():
		var tw := create_tween()
		tw.tween_interval(0.65)
		tw.tween_callback(queue_free)
