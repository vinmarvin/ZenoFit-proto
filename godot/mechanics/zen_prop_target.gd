class_name ZenPropTarget
extends Node3D

## Japanese-themed end target prop for directional two-set mechanics:
##  - `Furin.glb`  (glass wind chime) — Shoulder Press: press up and "ring" the fūrin.
##  - `Chawan.glb` (matcha tea bowl)  — Bicep Curl: curl the tea bowl up to the shoulder.
## Both are procedurally modelled in Blender (`asset/Objects/zen_props_build.py`). The model's
## origin is the hit centre (bell / bowl centre). Every material named `*_Accent` is duplicated
## per instance and tinted in the hand colour (Mint = LEFT, Amber = RIGHT) so the prop still reads
## as "which hand". Shadows OFF. Falls back to nothing (`model_loaded = false`) if the GLB is missing.

const FURIN_GLB_PATH: String = "res://assets/Furin.glb"
const CHAWAN_GLB_PATH: String = "res://assets/Chawan.glb"
const ACCENT_SUFFIX: String = "_Accent"

var model_loaded: bool = false
var accent_color: Color = Color(0.32, 0.85, 0.72)
var tinted_surfaces: int = 0

func setup(glb_path: String, p_accent_color: Color, scale_factor: float = 1.0) -> bool:
	accent_color = p_accent_color
	name = "ZenPropTarget"
	var scene_root := DojoEnvironmentLoader.load_glb_scene(glb_path) as Node3D
	if scene_root == null:
		model_loaded = false
		return false
	scene_root.scale = Vector3.ONE * scale_factor
	add_child(scene_root)
	_prepare(scene_root)
	model_loaded = true
	return true

func _prepare(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
				if mat == null or not String(mat.resource_name).ends_with(ACCENT_SUFFIX):
					continue
				var tint := mat.duplicate() as BaseMaterial3D
				tint.albedo_color = Color(accent_color.r, accent_color.g, accent_color.b, 1.0)
				tint.emission_enabled = true
				tint.emission = accent_color
				tint.emission_energy_multiplier = 0.35
				mi.set_surface_override_material(i, tint)
				tinted_surfaces += 1
	for child in node.get_children():
		_prepare(child)
