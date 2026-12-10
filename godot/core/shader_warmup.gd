class_name ZenoShaderWarmup
extends Node3D

## Boot-time shader warm-up for the GL Compatibility renderer (PICO / Quest).
##
## Why: `StandardMaterial3D` shares one compiled shader per feature combination, but frees it as
## soon as no material with that combination exists. Every practice demo / round `clear_arena()`
## frees its props, so without this the next demo recompiled the same shaders on its first frame
## (measured 150-670 ms hitches per demo on the GLES3 renderer).
##
## How: right after boot, each exercise is built once (practice demo incl. ghost-hand guide, then
## the round setup) under this node, which sits as a sub-pixel speck ~3 m in front of the XR
## camera (behind the menu panel), so the *XR* viewport draws it with the same multiview shader
## variants the headset uses. After two drawn frames its materials are kept in `_kept_materials`
## for the whole session (keeping their shaders alive) and the nodes are freed. One build per
## step spreads the first-time compiles over the first second on the Main Menu.

signal finished

const WARM_DISTANCE_M := 3.0
const WARM_SCALE := 0.001
const FRAMES_PER_STEP := 2
## After rendering is confirmed, let the first XR frames settle before warming.
const START_DELAY_FRAMES := 20

## Session-lifetime references: holding a material keeps its shader-map entry (and compiled shader).
static var _kept_materials: Dictionary = {}

var _factory: Callable
var _profile: ComfortProfile
var _body_frame: BodyFrame
var _preset: DifficultyPreset
var _queue: Array = [] # Array of [exercise_id: int, practice: bool]
var _step_root: Node3D = null
var _frames_left: int = 0
var _start_usec: int = 0
var _steps_done: int = 0
var _render_ready: Callable = func() -> bool: return true
var _waiting: bool = true
var _delay_frames: int = START_DELAY_FRAMES
var _wait_start_usec: int = 0
var _step_start_usec: int = 0
var _slowest_ms: float = 0.0
var _slowest_label: String = ""
var _step_label: String = ""

static func kept_material_count() -> int:
	return _kept_materials.size()

## Tests only: drop the session cache so the suite exits without held resources.
static func release_kept_materials() -> void:
	_kept_materials.clear()

## `factory`: exercise_id -> MechanicBase (main.gd `_instantiate_exercise`).
## `render_ready`: returns true once frames are really drawn (XR: OpenXR session focused); the
## warm-up waits for it, because a build that is never drawn compiles nothing.
func start(factory: Callable, exercise_ids: Array, profile: ComfortProfile, body_frame: BodyFrame, preset: DifficultyPreset, render_ready: Callable = Callable()) -> void:
	_factory = factory
	if render_ready.is_valid():
		_render_ready = render_ready
	_profile = profile
	_body_frame = body_frame
	_preset = preset
	_queue.clear()
	for practice in [true, false]:
		for id in exercise_ids:
			_queue.append([int(id), practice])
	name = "ShaderWarmup"
	position = Vector3(0.0, 0.0, -WARM_DISTANCE_M)
	scale = Vector3.ONE * WARM_SCALE
	_wait_start_usec = Time.get_ticks_usec()
	_start_usec = _wait_start_usec
	_waiting = true
	_delay_frames = START_DELAY_FRAMES
	set_process(true)

func _process(_dt: float) -> void:
	if _waiting:
		# No timeout on purpose: a headset lying on the desk can stay unfocused for minutes, and
		# warming then would draw nothing (that was the original first-demo stutter on PICO).
		if not bool(_render_ready.call()):
			return
		_delay_frames -= 1
		if _delay_frames > 0:
			return
		_waiting = false
		_start_usec = Time.get_ticks_usec()
		print("[Warmup] rendering ready after %.0f ms, warming %d exercise setups" % [
			(_start_usec - _wait_start_usec) / 1000.0, _queue.size()])
	if _step_root != null:
		_frames_left -= 1
		if _frames_left > 0:
			return
		var step_ms := (Time.get_ticks_usec() - _step_start_usec) / 1000.0
		if step_ms > _slowest_ms:
			_slowest_ms = step_ms
			_slowest_label = _step_label
		_collect_materials(_step_root)
		_step_root.queue_free()
		_step_root = null
		_steps_done += 1
	if _queue.is_empty():
		print("[Warmup] %d exercise setups warmed in %.0f ms, %d materials kept (slowest step %.0f ms: %s)" % [
			_steps_done, (Time.get_ticks_usec() - _start_usec) / 1000.0, _kept_materials.size(), _slowest_ms, _slowest_label])
		set_process(false)
		finished.emit()
		queue_free()
		return
	var step: Array = _queue.pop_front()
	_step_label = "%s %s" % [ZenoEnums.ExerciseId.keys()[ZenoEnums.ExerciseId.values().find(int(step[0]))], "demo" if bool(step[1]) else "round"]
	_step_start_usec = Time.get_ticks_usec()
	_build_step(int(step[0]), bool(step[1]))

func _build_step(exercise_id: int, practice: bool) -> void:
	_step_root = Node3D.new()
	# Warm props must not animate, play audio or chase the player.
	_step_root.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_step_root)
	var mech: MechanicBase = _factory.call(exercise_id)
	mech.setup(
		exercise_id, _profile, _body_frame, _preset,
		ZenoEnums.HandMode.BOTH_HANDS, _step_root, practice
	)
	if practice:
		if mech is BoardSmashMechanic:
			(mech as BoardSmashMechanic).start_practice()
		else:
			var guide := ExercisePracticeGuide.new()
			_step_root.add_child(guide)
			guide.setup(mech)
	_pin_geometry_to_speck(_step_root)
	_frames_left = FRAMES_PER_STEP

## Shows every mesh (hidden trail dots, done-state props, ...) and moves it onto the speck, so it
## is inside the camera frustum and actually drawn (shaders compile on first draw in GLES3).
func _pin_geometry_to_speck(root: Node) -> void:
	# A GLB may carry its own Light / Camera: never let a warm build light the room or steal the view.
	for type in ["Light3D", "Camera3D", "AudioStreamPlayer3D"]:
		for n in root.find_children("*", type, true, false):
			n.get_parent().remove_child(n)
			n.free()
	for n in root.find_children("*", "Node3D", true, false):
		(n as Node3D).visible = true
	var speck := global_transform
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		g.top_level = true
		g.global_transform = speck

func _collect_materials(root: Node) -> void:
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		_keep(g.material_override)
		_keep(g.material_overlay)
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for i in range(mesh.get_surface_count() if mesh != null else 0):
				_keep((g as MeshInstance3D).get_surface_override_material(i))
		elif g is CPUParticles3D:
			mesh = (g as CPUParticles3D).mesh
		if mesh != null:
			for i in range(mesh.get_surface_count()):
				_keep(mesh.surface_get_material(i))

static func _keep(m: Material) -> void:
	if m != null and not _kept_materials.has(m):
		_kept_materials[m] = true
