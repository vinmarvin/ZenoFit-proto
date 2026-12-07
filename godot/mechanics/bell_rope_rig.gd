class_name BellRopeRig
extends Node3D

## Shoulder Press prop: a bronze bell on a crossbeam with a rope pulley (`BellRig.glb`, modelled
## procedurally in Blender by `asset/Objects/bell_rig_build.py`) plus two smooth procedural ropes.
## Each rope runs from its pulley anchor (`RopeAnchor_L` / `_R`) down to a wooden grip
## (`RopeHandle`, duplicated per hand, `*_Accent` bands tinted Mint = LEFT / Amber = RIGHT).
## The mechanic drives it every frame:
##   - set_handle_target(hand, world_pos, attached): the grip follows the hand while held and
##     glides back to its rest point (the set's start ring) when released.
##   - update_rig(dt, pull): `pull` 0 = ropes up (hands overhead) .. 1 = ropes pulled down (hands at
##     shoulder height). The bell leans (mouth away from the player) with the pull, the pulley turns with the rope travel and a
##     spring keeps both moving smoothly; the clapper lags behind the bell.
##   - ring(strength): a swing impulse when a rep lands (the sound itself is the `bell_ring` SFX).
## Shadows OFF everywhere; ropes are rebuilt each frame as ~170-vertex tubes (cheap).

const GLB_PATH: String = "res://assets/BellRig.glb"
const ACCENT_SUFFIX: String = "_Accent"

const ROPE_RADIUS_M: float = 0.0085
const ROPE_SEGMENTS: int = 18
const ROPE_SIDES: int = 8
## Free-hanging slack: a released rope sags this much at its middle; a held rope is taut.
const ROPE_SLACK_SAG_M: float = 0.035
const ROPE_TAUT_SAG_M: float = 0.006
const ROPE_TWIST_PERIOD_M: float = 0.028
const PULLEY_RADIUS_M: float = 0.050
const HANDLE_TOP_FALLBACK := Vector3(0.0, 0.088, 0.0)

const SWING_PULL_DEG: float = 13.0
const SWING_STIFFNESS: float = 38.0
const SWING_DAMPING: float = 3.2
const RING_IMPULSE_DEG_S: float = 95.0
const CLAPPER_STIFFNESS: float = 22.0
const CLAPPER_DAMPING: float = 2.4
const HANDLE_FOLLOW_RATE: float = 22.0
const HANDLE_RETURN_RATE: float = 6.0

var model_loaded: bool = false
var tinted_surfaces: int = 0
var swing_deg: float = 0.0
var swing_vel_deg_s: float = 0.0
var ring_count: int = 0

var _bell_pivot: Node3D = null
var _clapper_pivot: Node3D = null
var _pulley: Node3D = null
var _anchors: Array[Node3D] = [null, null]
var _handles: Array[Node3D] = [null, null]
var _handle_top_local: Vector3 = HANDLE_TOP_FALLBACK
var _rope_mis: Array[MeshInstance3D] = [null, null]
var _rope_meshes: Array[ArrayMesh] = [null, null]
var _handle_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _handle_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _handle_attached: Array[bool] = [false, false]
var _handle_placed: Array[bool] = [false, false]
var _handle_axis: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _rope_len: Array[float] = [0.0, 0.0]
var _clapper_deg: float = 0.0
var _clapper_vel: float = 0.0
var _pulley_angle: float = 0.0
var _pulley_base: Basis = Basis.IDENTITY
var _pull: float = 0.0

static var _rope_material: StandardMaterial3D = null

## Loads the rig; `use_left` / `use_right` decide which ropes and grips exist.
func setup(left_color: Color, right_color: Color, use_left: bool, use_right: bool) -> bool:
	name = "BellRopeRig"
	var scene_root := DojoEnvironmentLoader.load_glb_scene(GLB_PATH) as Node3D
	if scene_root == null:
		model_loaded = false
		return false
	add_child(scene_root)
	_bell_pivot = scene_root.find_child("BellPivot", true, false) as Node3D
	_clapper_pivot = scene_root.find_child("ClapperPivot", true, false) as Node3D
	_pulley = scene_root.find_child("Pulley", true, false) as Node3D
	if _pulley != null:
		_pulley_base = _pulley.basis
	_anchors[0] = scene_root.find_child("RopeAnchor_L", true, false) as Node3D
	_anchors[1] = scene_root.find_child("RopeAnchor_R", true, false) as Node3D
	var template := scene_root.find_child("RopeHandle", true, false) as Node3D
	_disable_shadows(scene_root)
	if template != null:
		var top := template.find_child("HandleTop", true, false) as Node3D
		if top != null:
			_handle_top_local = top.position
		template.get_parent().remove_child(template)
		var uses := [use_left, use_right]
		var cols := [left_color, right_color]
		for i in range(2):
			if not bool(uses[i]):
				continue
			var h := template.duplicate() as Node3D
			h.name = "RopeHandle_%s" % ("L" if i == 0 else "R")
			h.top_level = true
			add_child(h)
			_tint_accents(h, cols[i])
			_handles[i] = h
			_rope_meshes[i] = ArrayMesh.new()
			var mi := MeshInstance3D.new()
			mi.name = "Rope_%s" % ("L" if i == 0 else "R")
			mi.mesh = _rope_meshes[i]
			mi.material_override = _get_rope_material()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.top_level = true
			add_child(mi)
			_rope_mis[i] = mi
		template.free()
	model_loaded = _bell_pivot != null and _anchors[0] != null and _anchors[1] != null
	return model_loaded

func has_handle(hand: int) -> bool:
	return _handles[_idx(hand)] != null

func get_handle_world(hand: int) -> Vector3:
	return _handle_pos[_idx(hand)]

func is_handle_attached(hand: int) -> bool:
	return _handle_attached[_idx(hand)]

func get_anchor_world(hand: int) -> Vector3:
	var a := _anchors[_idx(hand)]
	if a == null:
		return _world_xf(self).origin
	return _world_xf(a).origin

## Top end (rope side) of the grip in world space.
func get_handle_top_world(hand: int) -> Vector3:
	var h := _handles[_idx(hand)]
	if h == null:
		return _handle_pos[_idx(hand)]
	return _world_xf(h) * _handle_top_local

func get_rope_vertex_count(hand: int) -> int:
	var m := _rope_meshes[_idx(hand)]
	if m == null or m.get_surface_count() == 0:
		return 0
	return m.surface_get_array_len(0)

## Grip axis (rope end direction) while the grip is held in a fist; ZERO = hang along the rope.
func set_handle_axis(hand: int, axis_world: Vector3) -> void:
	_handle_axis[_idx(hand)] = axis_world.normalized() if axis_world.length() > 0.001 else Vector3.ZERO

func set_handle_target(hand: int, world_pos: Vector3, attached: bool) -> void:
	var i := _idx(hand)
	_handle_goal[i] = world_pos
	_handle_attached[i] = attached
	if not _handle_placed[i]:
		_handle_pos[i] = world_pos
		_handle_placed[i] = true

## Swing impulse (0..1+) when a rep lands; the clapper is kicked the other way so it strikes.
func ring(strength: float = 1.0) -> void:
	ring_count += 1
	swing_vel_deg_s += RING_IMPULSE_DEG_S * clampf(strength, 0.0, 1.5)
	_clapper_vel -= RING_IMPULSE_DEG_S * 0.6 * clampf(strength, 0.0, 1.5)

func update_rig(dt: float, pull: float) -> void:
	if not model_loaded:
		return
	dt = clampf(dt, 0.0, 0.05)
	_pull = clampf(pull, 0.0, 1.0)
	# Bell: damped spring toward the lean the ropes ask for (+X tips the mouth toward the player).
	var goal := SWING_PULL_DEG * _pull
	swing_vel_deg_s += ((goal - swing_deg) * SWING_STIFFNESS - swing_vel_deg_s * SWING_DAMPING) * dt
	swing_deg += swing_vel_deg_s * dt
	# Positive X tips the mouth away from the player, so the bronze shell (not the dark inside)
	# faces the player looking up.
	_bell_pivot.rotation_degrees.x = swing_deg
	if _clapper_pivot != null:
		# The clapper hangs from the bell: it lags behind the bell's swing (relative angle).
		_clapper_vel += ((0.0 - (_clapper_deg + swing_deg)) * CLAPPER_STIFFNESS - _clapper_vel * CLAPPER_DAMPING) * dt
		_clapper_deg += _clapper_vel * dt
		_clapper_deg = clampf(_clapper_deg, -24.0, 24.0)
		_clapper_pivot.rotation_degrees.x = _clapper_deg
	# Grips glide toward their goals; ropes follow.
	var travel := 0.0
	for i in range(2):
		var h := _handles[i]
		if h == null:
			continue
		var rate := HANDLE_FOLLOW_RATE if _handle_attached[i] else HANDLE_RETURN_RATE
		if _handle_attached[i] and _handle_axis[i] != Vector3.ZERO:
			_handle_pos[i] = _handle_goal[i] # held in the fist: no lag behind the hand
		else:
			_handle_pos[i] = _handle_pos[i].lerp(_handle_goal[i], clampf(dt * rate, 0.0, 1.0))
		var anchor := get_anchor_world(ZenoEnums.Hand.LEFT if i == 0 else ZenoEnums.Hand.RIGHT)
		var up := (anchor - _handle_pos[i])
		up = up.normalized() if up.length() > 0.01 else Vector3.UP
		if _handle_attached[i] and _handle_axis[i] != Vector3.ZERO:
			up = _handle_axis[i]
		var grip_xf := Transform3D(_basis_with_up(up), _handle_pos[i])
		if h.is_inside_tree():
			h.global_transform = grip_xf
		else:
			h.transform = grip_xf
		var top := grip_xf * _handle_top_local
		var length := anchor.distance_to(top)
		if _rope_len[i] > 0.0:
			travel += length - _rope_len[i]
		_rope_len[i] = length
		var sag := ROPE_TAUT_SAG_M if _handle_attached[i] else ROPE_SLACK_SAG_M
		_build_rope(i, anchor, top, sag)
	if _pulley != null:
		# Rope paying out (hands going down) turns the wheel; both ropes share the groove.
		_pulley_angle += travel / PULLEY_RADIUS_M * 0.5
		# glTF keeps the wheel axis on the Pulley node's local Y (Blender local Z).
		_pulley.basis = _pulley_base * Basis(Vector3.UP, _pulley_angle)

func _build_rope(i: int, a: Vector3, b: Vector3, sag: float) -> void:
	var mesh := _rope_meshes[i]
	if mesh == null:
		return
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var pts: Array[Vector3] = []
	for s in range(ROPE_SEGMENTS + 1):
		var t := float(s) / float(ROPE_SEGMENTS)
		pts.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	var ref := _world_xf(self).basis.x.normalized()
	var dist := 0.0
	for s in range(pts.size()):
		var tangent := (pts[mini(s + 1, pts.size() - 1)] - pts[maxi(s - 1, 0)]).normalized()
		var n := (ref - tangent * ref.dot(tangent))
		n = n.normalized() if n.length() > 0.001 else tangent.cross(Vector3.FORWARD).normalized()
		var bn := tangent.cross(n).normalized()
		if s > 0:
			dist += pts[s].distance_to(pts[s - 1])
		for k in range(ROPE_SIDES + 1):
			var ang := TAU * float(k) / float(ROPE_SIDES)
			var dir := n * cos(ang) + bn * sin(ang)
			verts.append(pts[s] + dir * ROPE_RADIUS_M)
			normals.append(dir)
			uvs.append(Vector2(float(k) / float(ROPE_SIDES), dist / ROPE_TWIST_PERIOD_M))
	var ring_n := ROPE_SIDES + 1
	for s in range(ROPE_SEGMENTS):
		for k in range(ROPE_SIDES):
			var i0 := s * ring_n + k
			var i1 := i0 + ring_n
			indices.append_array(PackedInt32Array([i0, i1, i0 + 1, i0 + 1, i1, i1 + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

## World transform that also works before the rig enters the tree (headless tests): top_level
## nodes use their own transform, others accumulate parents up to the rig's parent.
func _world_xf(n: Node3D) -> Transform3D:
	if n.is_inside_tree():
		return n.global_transform
	if n.top_level:
		return n.transform
	var xf := n.transform
	var p := n.get_parent()
	var stop := get_parent()
	while p != null and p != stop and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

static func _basis_with_up(up: Vector3) -> Basis:
	var fwd := Vector3.FORWARD
	if absf(up.dot(fwd)) > 0.95:
		fwd = Vector3.RIGHT
	var x := up.cross(-fwd).normalized()
	var z := x.cross(up).normalized()
	return Basis(x, up, z)

## Twisted-fibre look: diagonal light/dark bands on a hemp colour (u = around, v = along).
static func _get_rope_material() -> StandardMaterial3D:
	if _rope_material != null:
		return _rope_material
	var w := 16
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var base := Color(0.74, 0.63, 0.45)
	for y in range(h):
		for x in range(w):
			var phase := fposmod(float(x) / float(w) * 3.0 + float(y) / float(h), 1.0)
			var band := 0.5 + 0.5 * cos(phase * TAU)
			img.set_pixel(x, y, base * lerpf(0.70, 1.05, band))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.92
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_rope_material = mat
	return mat

func _tint_accents(node: Node, col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if mat == null or not String(mat.resource_name).ends_with(ACCENT_SUFFIX):
					continue
				var tint := mat.duplicate() as BaseMaterial3D
				tint.albedo_color = Color(col.r, col.g, col.b, 1.0)
				tint.emission_enabled = true
				tint.emission = col
				tint.emission_energy_multiplier = 0.35
				mi.set_surface_override_material(s, tint)
				tinted_surfaces += 1
	for c in node.get_children():
		_tint_accents(c, col)

func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_disable_shadows(c)

static func _idx(hand: int) -> int:
	return 0 if hand == ZenoEnums.Hand.LEFT else 1
