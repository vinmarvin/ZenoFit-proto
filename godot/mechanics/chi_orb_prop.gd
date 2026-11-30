class_name ChiOrbProp
extends Node3D

## Wide Split chi orb (res://assets/orb_of_chi.glb — "orb of Chi" by themighty808, Sketchfab,
## CC BY 4.0). The player cups both hands around it to gather chi: the orb swells, spins and
## brightens with charge, sparkles while charging, and bursts into a steady particle aura once full.

const ORB_GLB_PATH: String = "res://assets/orb_of_chi.glb"
const CHI_COLOR := Color(0.45, 0.72, 1.0)
const CHI_CORE_COLOR := Color(0.86, 0.95, 1.0)

var radius_m: float = 0.085
var model_loaded: bool = false
var particles: CPUParticles3D = null
var _model_pivot: Node3D = null
var _mats: Array[BaseMaterial3D] = []
var _base_emission: Array[float] = []
var _charge: float = 0.0
var _full: bool = false
var _spin_rad: float = 0.0
var _want_emit: bool = false

func setup(p_radius_m: float = 0.085) -> void:
	radius_m = p_radius_m
	name = "ChiOrb"
	_model_pivot = Node3D.new()
	_model_pivot.name = "OrbModel"
	add_child(_model_pivot)
	var scene_root := DojoEnvironmentLoader.load_glb_scene(ORB_GLB_PATH) as Node3D
	if scene_root != null:
		_model_pivot.add_child(scene_root)
		DojoEnvironmentLoader.optimize_meshes(scene_root, false)
		_normalize_model(scene_root)
		_collect_materials(scene_root)
		model_loaded = true
	else:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = radius_m
		sm.height = radius_m * 2.0
		mi.mesh = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(CHI_COLOR.r, CHI_COLOR.g, CHI_COLOR.b, 0.35)
		m.emission_enabled = true
		m.emission = CHI_COLOR
		mi.material_override = m
		_model_pivot.add_child(mi)
		_mats.append(m)
		_base_emission.append(1.0)
	_build_particles()
	set_charge(0.0, false)

func _normalize_model(scene_root: Node3D) -> void:
	var box := AABB()
	var first := true
	for n in scene_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != null and p != _model_pivot:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b := xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.size.length() < 1e-6:
		return
	var max_extent := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var s := (radius_m * 2.0) / max_extent
	var centre := box.get_center()
	scene_root.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), -centre * s) * scene_root.transform

func _collect_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var src := mi.get_surface_override_material(i)
				if src == null:
					src = mi.mesh.surface_get_material(i)
				if src is BaseMaterial3D:
					var dup := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
					# The source asset uses emissive strength 10 (HDR); keep it calm on gl_compatibility.
					var base_e := clampf(dup.emission_energy_multiplier, 0.0, 10.0) * 0.16
					dup.emission_energy_multiplier = base_e
					dup.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mi.set_surface_override_material(i, dup)
					_mats.append(dup)
					_base_emission.append(maxf(0.25, base_e))
	for c in node.get_children():
		_collect_materials(c)

func _build_particles() -> void:
	particles = CPUParticles3D.new()
	particles.name = "ChiSparks"
	particles.amount = 48
	particles.lifetime = 0.75
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	particles.emission_sphere_radius = radius_m * 0.9
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.gravity = Vector3(0.0, 0.05, 0.0)
	particles.initial_velocity_min = 0.04
	particles.initial_velocity_max = 0.14
	particles.radial_accel_min = 0.05
	particles.radial_accel_max = 0.20
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(CHI_CORE_COLOR.r, CHI_CORE_COLOR.g, CHI_CORE_COLOR.b, 1.0))
	ramp.set_color(1, Color(CHI_COLOR.r, CHI_COLOR.g, CHI_COLOR.b, 0.0))
	particles.color_ramp = ramp
	var spark := SphereMesh.new()
	spark.radius = 0.0055
	spark.height = 0.011
	spark.radial_segments = 6
	spark.rings = 3
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.vertex_color_use_as_albedo = true
	pm.albedo_color = Color.WHITE
	spark.material = pm
	particles.mesh = spark
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	add_child(particles)

func is_full() -> bool:
	return _full

func get_charge() -> float:
	return _charge

## charge 0..1 while gathering; full = primed (steady aura until released).
func set_charge(charge: float, full: bool) -> void:
	_charge = clampf(charge, 0.0, 1.0)
	var became_full := full and not _full
	_full = full
	var s := lerpf(0.62, 1.0, _charge)
	if _full:
		s = 1.08
	if _model_pivot != null:
		_model_pivot.scale = Vector3.ONE * s
	var glow := lerpf(0.55, 1.6, _charge) * (1.35 if _full else 1.0)
	for i in range(_mats.size()):
		_mats[i].emission_energy_multiplier = _base_emission[i] * glow
	if particles != null:
		# Faint, tiny sparks while gathering; a bright, bigger aura once the orb is full.
		# Applied in _process (only runs inside the tree; world-space particles need a transform).
		_want_emit = _charge > 0.15 or _full
		particles.scale_amount_min = 0.9 if _full else lerpf(0.10, 0.30, _charge)
		particles.scale_amount_max = 1.7 if _full else lerpf(0.20, 0.55, _charge)
		particles.initial_velocity_max = 0.22 if _full else 0.10
		if became_full and particles.is_inside_tree():
			particles.restart()

func _process(dt: float) -> void:
	if particles != null and particles.emitting != _want_emit:
		particles.emitting = _want_emit
	if _model_pivot == null:
		return
	_spin_rad += dt * lerpf(0.6, 3.2, _charge) * (1.4 if _full else 1.0)
	_model_pivot.rotation = Vector3(0.0, _spin_rad, 0.0)
