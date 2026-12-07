class_name MeditationHoopProp
extends Node3D

## Bent-wood meditation hoop (`MeditationHoop.glb`, procedural Blender model by
## `asset/Objects/hoop_build.py`) framing one Arm Circles ring. The hand traces its small circle
## just inside the hoop; the inner inlay band (`Hoop_Accent`) is tinted with the hand colour
## (Mint = LEFT, Amber = RIGHT) and glows brighter while the hand stays on the ring. Four
## procedural chevrons on the player-facing side show the set's circle direction, and a short
## firefly trail follows the hand while it circles the right way. Shadows OFF.
##
## Node frame: this node sits at the ring centre with local X = ring u axis, local Y = up
## (both in the hoop plane) and local Z = X × Y (along the arm, sign depends on the side).

const GLB_PATH: String = "res://assets/MeditationHoop.glb"
## Ring centre-line radius of the hoop in the GLB (metres).
const MODEL_MAJOR_M: float = 0.17
## Gap from the traced hand path to the hoop centre line (palm clearance + half the frame).
const PATH_TO_FRAME_M: float = 0.051
const CHEVRON_COUNT: int = 4
const TRAIL_COUNT: int = 7
const TRAIL_SPACING_S: float = 0.045
const GLOW_IDLE: float = 0.35
const GLOW_ACTIVE: float = 1.1

var model_loaded: bool = false
var accent_color: Color = Color.WHITE
var tinted_surfaces: int = 0
var path_radius_m: float = 0.12
var hoop_scale: float = 1.0
var glow_energy: float = GLOW_IDLE
var dir_sign: float = -1.0
var face_sign: float = 1.0

var _model: Node3D = null
var _accent_mats: Array[BaseMaterial3D] = []
var _chevrons: Array[MeshInstance3D] = []
var _chevron_mat: StandardMaterial3D = null
var _trail: Array[MeshInstance3D] = []
var _trail_mats: Array[StandardMaterial3D] = []
var _trail_head: int = 0
var _trail_timer_s: float = 0.0

func setup(p_accent: Color) -> bool:
	accent_color = p_accent
	name = "MeditationHoop"
	var scene_root := DojoEnvironmentLoader.load_glb_scene(GLB_PATH) as Node3D
	if scene_root == null:
		model_loaded = false
		return false
	_model = scene_root
	add_child(_model)
	_prepare(_model)
	_build_chevrons()
	_build_trail()
	model_loaded = true
	return true

## `center_world` ring centre; `u_world` in-plane horizontal axis; `arm_dir_world` points from
## the shoulder out along the arm (the hoop normal). The player looks along +arm_dir, so the
## chevrons go on the -arm_dir face.
func place(center_world: Vector3, u_world: Vector3, arm_dir_world: Vector3, p_path_radius_m: float) -> void:
	path_radius_m = p_path_radius_m
	hoop_scale = (path_radius_m + PATH_TO_FRAME_M) / MODEL_MAJOR_M
	var x := u_world.normalized()
	var y := Vector3.UP
	var z := x.cross(y).normalized()
	transform = Transform3D(Basis(x, y, z), center_world)
	face_sign = -1.0 if z.dot(arm_dir_world) > 0.0 else 1.0
	if _model != null:
		# Model hoop normal is its local +Y: turn it onto this node's local Z.
		_model.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * hoop_scale), Vector3.ZERO)
	_layout_chevrons()

## Circle direction in the (u, up) plane: -1 = angle decreasing (Set 1 forward), +1 = increasing.
func set_direction(p_dir_sign: float) -> void:
	dir_sign = -1.0 if p_dir_sign < 0.0 else 1.0
	_layout_chevrons()

func get_frame_radius_m() -> float:
	return MODEL_MAJOR_M * hoop_scale

## Per-frame feedback: inlay glow eases toward bright while `on_ring`, and the firefly trail
## drops a mote at `hand_world` while `flowing` (on the ring and circling the right way).
func update_feedback(dt: float, on_ring: bool, flowing: bool, hand_world: Vector3) -> void:
	var target := GLOW_ACTIVE if on_ring else GLOW_IDLE
	glow_energy = lerpf(glow_energy, target, clampf(dt * 6.0, 0.0, 1.0))
	for m in _accent_mats:
		m.emission_energy_multiplier = glow_energy
	if _chevron_mat != null:
		_chevron_mat.albedo_color.a = 0.45 + 0.4 * (glow_energy - GLOW_IDLE) / (GLOW_ACTIVE - GLOW_IDLE)
	_trail_timer_s += dt
	if flowing and _trail_timer_s >= TRAIL_SPACING_S and not _trail.is_empty():
		_trail_timer_s = 0.0
		var mote := _trail[_trail_head]
		mote.position = to_local(hand_world) if is_inside_tree() else transform.affine_inverse() * hand_world
		mote.visible = true
		_trail_mats[_trail_head].albedo_color.a = 0.85
		mote.scale = Vector3.ONE
		_trail_head = (_trail_head + 1) % _trail.size()
	for i in range(_trail.size()):
		if not _trail[i].visible:
			continue
		var m := _trail_mats[i]
		m.albedo_color.a = maxf(0.0, m.albedo_color.a - dt * 2.4)
		_trail[i].scale = Vector3.ONE * (0.4 + 0.6 * m.albedo_color.a)
		if m.albedo_color.a <= 0.01:
			_trail[i].visible = false

func visible_trail_count() -> int:
	var n := 0
	for t in _trail:
		if t.visible:
			n += 1
	return n

func _prepare(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if mat == null or not String(mat.resource_name).ends_with("_Accent"):
					continue
				var m := mat.duplicate() as BaseMaterial3D
				m.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
				m.emission_enabled = true
				m.emission = accent_color
				m.emission_energy_multiplier = GLOW_IDLE
				mi.set_surface_override_material(s, m)
				_accent_mats.append(m)
				tinted_surfaces += 1
	for c in node.get_children():
		_prepare(c)

func _build_chevrons() -> void:
	_chevron_mat = StandardMaterial3D.new()
	_chevron_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_chevron_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_chevron_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.45)
	_chevron_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := _chevron_mesh()
	for i in range(CHEVRON_COUNT):
		var mi := MeshInstance3D.new()
		mi.name = "HoopChevron_%d" % i
		mi.mesh = mesh
		mi.material_override = _chevron_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_chevrons.append(mi)

## Flat "V" pointing along local +X, lying in the local XY plane (two thin quads).
static func _chevron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 0.0028
	var tip := Vector3(0.009, 0.0, 0.0)
	for s in [1.0, -1.0]:
		var back := Vector3(-0.009, s * 0.017, 0.0)
		var along := (back - tip).normalized()
		var off := Vector3(-along.y, along.x, 0.0) * half_w
		st.add_vertex(tip - off)
		st.add_vertex(tip + off)
		st.add_vertex(back + off)
		st.add_vertex(tip - off)
		st.add_vertex(back + off)
		st.add_vertex(back - off)
	return st.commit()

func _layout_chevrons() -> void:
	var r := path_radius_m + PATH_TO_FRAME_M
	var z := face_sign * 0.019 * hoop_scale * 1.25
	for i in range(_chevrons.size()):
		var ang := PI * 0.25 + float(i) * TAU / float(_chevrons.size())
		var p := Vector3(cos(ang) * r, sin(ang) * r, z)
		var tangent := Vector3(-sin(ang), cos(ang), 0.0) * dir_sign
		var bx := tangent.normalized()
		var bz := Vector3(0.0, 0.0, 1.0)
		var by := bz.cross(bx)
		_chevrons[i].transform = Transform3D(Basis(bx, by, bz), p)

func _build_trail() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.009
	sphere.height = 0.018
	sphere.radial_segments = 8
	sphere.rings = 4
	for i in range(TRAIL_COUNT):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := accent_color.lightened(0.45)
		m.albedo_color = Color(c.r, c.g, c.b, 0.0)
		var mi := MeshInstance3D.new()
		mi.name = "HoopFirefly_%d" % i
		mi.mesh = sphere
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_trail.append(mi)
		_trail_mats.append(m)
