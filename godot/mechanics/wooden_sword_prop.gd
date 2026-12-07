class_name WoodenSwordProp
extends Node3D

## Short wooden practice sword (`Bokken.glb`, ~0.40 m, procedural Blender model by
## `asset/Objects/bokken_build.py`) held in one hand during Bicep Curl and Lateral Raise.
## The wood is recoloured per exercise (RED_OAK = Bicep Curl, WHITE_OAK = Lateral Raise) and the
## tsuba ring (`Bokken_Accent`) is tinted with the hand colour (Mint = LEFT, Amber = RIGHT).
## `ghost = true` renders a translucent hand-coloured copy used as the end-of-rep pose target.
## Origin = grip centre; the blade points along local +Y, the thickness axis is local X.
## Shadows OFF.

const GLB_PATH: String = "res://assets/Bokken.glb"
const LENGTH_M: float = 0.40
const BLADE_TIP_M: float = 0.345

enum Wood { RED_OAK, WHITE_OAK }

const WOOD_COLORS := {
	Wood.RED_OAK: [Color(0.55, 0.22, 0.13), Color(0.40, 0.15, 0.09)],
	Wood.WHITE_OAK: [Color(0.87, 0.78, 0.60), Color(0.74, 0.63, 0.45)],
}

var model_loaded: bool = false
var wood: int = Wood.RED_OAK
var accent_color: Color = Color.WHITE
var tinted_surfaces: int = 0
var is_ghost: bool = false

func setup(p_wood: int, p_accent: Color, ghost: bool = false) -> bool:
	wood = p_wood
	accent_color = p_accent
	is_ghost = ghost
	name = "WoodenSwordGhost" if ghost else "WoodenSword"
	var scene_root := DojoEnvironmentLoader.load_glb_scene(GLB_PATH) as Node3D
	if scene_root == null:
		model_loaded = false
		return false
	add_child(scene_root)
	_prepare(scene_root)
	model_loaded = true
	return true

## Places the grip at `grip_world` with the blade along `blade_dir_world`; `side_world` is a
## hint for the thickness axis (e.g. the body's right vector).
## `local = true` sets the transform relative to the parent (used for ghost targets whose parent
## root carries the position).
func place(grip_world: Vector3, blade_dir_world: Vector3, side_world: Vector3, local: bool = false) -> void:
	var y := blade_dir_world.normalized() if blade_dir_world.length() > 0.0001 else Vector3.UP
	var x := side_world - y * side_world.dot(y)
	if x.length() < 0.001:
		x = y.cross(Vector3.FORWARD)
	x = x.normalized()
	var z := x.cross(y).normalized()
	var xf := Transform3D(Basis(x, y, z), grip_world)
	if is_inside_tree() and not local:
		global_transform = xf
	else:
		transform = xf

func _prepare(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if mat == null:
					continue
				var mname := String(mat.resource_name)
				if is_ghost:
					mi.set_surface_override_material(s, _ghost_material())
					if mname.ends_with("_Accent"):
						tinted_surfaces += 1
					continue
				var m := mat.duplicate() as BaseMaterial3D
				if mname.ends_with("_Wood"):
					m.albedo_color = WOOD_COLORS[wood][0]
				elif mname.ends_with("_Grip"):
					m.albedo_color = WOOD_COLORS[wood][1]
				elif mname.ends_with("_Accent"):
					m.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
					m.emission_enabled = true
					m.emission = accent_color
					m.emission_energy_multiplier = 0.45
					tinted_surfaces += 1
				mi.set_surface_override_material(s, m)
	for c in node.get_children():
		_prepare(c)

var _ghost_mat: StandardMaterial3D = null

func _ghost_material() -> StandardMaterial3D:
	if _ghost_mat == null:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.32)
		_ghost_mat.cull_mode = BaseMaterial3D.CULL_BACK
	return _ghost_mat
