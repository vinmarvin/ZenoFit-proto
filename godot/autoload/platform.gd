extends Node

## Platform abstraction autoload isolating OpenXR device features, Session Input Lock,
## haptics, passthrough, recenter signaling, gameplay SFX (recorded OGG samples from
## res://assets/audio/sfx/ with procedural fallbacks), and the
## looped background music (Main Menu / Workout Play / Workout Complete, see ZenoMusic).

signal tracking_origin_recentered()
## OpenXR session left the FOCUSED state (system menu / overlay took input focus).
signal app_focus_lost()

## True once the OpenXR session has reached FOCUSED at least once (the XR viewport is actually
## rendering). Before that, frames are not drawn, so nothing (e.g. shader warm-up) can compile.
var xr_session_focused: bool = false

var xr_interface: XRInterface = null
var is_xr_active: bool = false
var passthrough_enabled: bool = false
var haptics_enabled: bool = true
var haptic_intensity: float = 1.0
var requested_refresh_hz: float = 72.0
var applied_refresh_hz: float = 72.0
var audio_volume: float = 0.8:
	set(value):
		audio_volume = clampf(value, 0.0, 1.0)
		_refresh_music_volume()
		_refresh_zeno_voice_volume()
var zeno_voice_enabled: bool = true:
	set(value):
		zeno_voice_enabled = value
		if not value:
			stop_zeno_voice()
var last_haptic_event: Dictionary = {}
var last_audio_event: Dictionary = {}
var last_music_event: Dictionary = {}
var current_music_track: String = ""

## Background music sits under the SFX mix (relative gain applied on top of audio_volume).
const MUSIC_GAIN := 0.55
const MUSIC_FADE_S := 0.8
const MUSIC_SILENT_DB := -80.0
## Fades run between this floor and the target (a linear dB ramp from -80 would sound silent for half the fade).
const MUSIC_FADE_FLOOR_DB := -40.0
const MUSIC_SHUTDOWN_DRAIN_MS := 60

## Recorded SFX samples (originals in asset/Audio/, imported loop=false). Each one replaces the
## procedural sound with the same key; a missing file falls back to the synthesized version.
const SFX_SAMPLE_PATHS := {
	"wood_crack": "res://assets/audio/sfx/WoodHit.ogg",
	"orb_charge": "res://assets/audio/sfx/OrbCharge.ogg",
}
## Combo pitch rise per streak step (procedural tones vs. recorded samples, which sound unnatural pitched far).
const SFX_STREAK_PITCH_STEP := 0.025
const SFX_SAMPLE_STREAK_PITCH_STEP := 0.012
## Small random pitch spread on recorded samples so repeated hits do not sound machine-gunned.
const SFX_SAMPLE_PITCH_JITTER := 0.03
const SFX_STOP_FADE_S := 0.12

var _sfx_players: Dictionary = {}
var _sfx_bank: Dictionary = {}
var _sfx_sample_keys: Dictionary = {}
var _sfx_tweens: Dictionary = {}
var _sfx_rng := RandomNumberGenerator.new()
var _music_players: Dictionary = {}
var _music_tweens: Dictionary = {}
var _zeno_voice_player: AudioStreamPlayer
var _ctrl_trigger_state: Dictionary = {ZenoEnums.Hand.LEFT: false, ZenoEnums.Hand.RIGHT: false}

func _ready() -> void:
	_init_sfx()
	_init_music_players()
	_zeno_voice_player = AudioStreamPlayer.new()
	_zeno_voice_player.name = "ZenoVoice"
	add_child(_zeno_voice_player)

func play_zeno_voice(clip: String) -> bool:
	if not zeno_voice_enabled or audio_volume <= 0.01 or _zeno_voice_player == null or _zeno_voice_player.playing:
		return false
	var path := "res://assets/audio/zeno/%s.ogg" % clip
	if not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		return false
	_zeno_voice_player.stream = stream
	_refresh_zeno_voice_volume()
	_zeno_voice_player.play()
	return true

func stop_zeno_voice() -> void:
	if _zeno_voice_player != null:
		_zeno_voice_player.stop()
		_zeno_voice_player.stream = null

func _refresh_zeno_voice_volume() -> void:
	if _zeno_voice_player == null:
		return
	if audio_volume <= 0.01:
		stop_zeno_voice()
	else:
		_zeno_voice_player.volume_db = linear_to_db(audio_volume)

func initialize_platform() -> bool:
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		is_xr_active = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		if xr_interface.has_signal("pose_recentered") and not xr_interface.is_connected("pose_recentered", _on_openxr_pose_recentered):
			xr_interface.connect("pose_recentered", _on_openxr_pose_recentered)
		if xr_interface.has_signal("session_visible") and not xr_interface.is_connected("session_visible", _on_openxr_focus_lost):
			xr_interface.connect("session_visible", _on_openxr_focus_lost)
		if xr_interface.has_signal("session_loss_pending") and not xr_interface.is_connected("session_loss_pending", _on_openxr_focus_lost):
			xr_interface.connect("session_loss_pending", _on_openxr_focus_lost)
		if xr_interface.has_signal("session_begun") and not xr_interface.is_connected("session_begun", _on_openxr_session_begun):
			xr_interface.connect("session_begun", _on_openxr_session_begun)
		if xr_interface.has_signal("session_focussed") and not xr_interface.is_connected("session_focussed", _on_openxr_session_focused):
			xr_interface.connect("session_focussed", _on_openxr_session_focused)
		if xr_interface.has_signal("refresh_rate_changed") and not xr_interface.is_connected("refresh_rate_changed", _on_openxr_refresh_rate_changed):
			xr_interface.connect("refresh_rate_changed", _on_openxr_refresh_rate_changed)
		_apply_openxr_refresh_rate()
		print("[Platform] OpenXR initialized (Reference Space = Local / Seated).")
	else:
		is_xr_active = false
		print("[Platform] OpenXR headset not detected — running in Desktop Simulator mode.")
	return is_xr_active

func get_device_name() -> String:
	return "Standalone VR (OpenXR)" if is_xr_active else "Desktop Simulator"

func supports_passthrough() -> bool:
	if not is_xr_active or xr_interface == null:
		return false
	var modes := xr_interface.get_supported_environment_blend_modes()
	return modes.has(XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND)

func set_passthrough(enabled: bool) -> void:
	passthrough_enabled = enabled
	if is_xr_active and xr_interface != null and supports_passthrough():
		if enabled:
			get_viewport().transparent_bg = true
			xr_interface.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
		else:
			get_viewport().transparent_bg = false
			xr_interface.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE

func play_haptic(hand: int, amplitude_01: float, duration_s: float) -> void:
	if not haptics_enabled:
		return
	var scaled_amp := clampf(amplitude_01 * haptic_intensity, 0.0, 1.0)
	last_haptic_event = {
		"hand": hand,
		"amplitude": scaled_amp,
		"duration_s": duration_s
	}
	var ctrl_name := "LeftController" if hand == ZenoEnums.Hand.LEFT else "RightController"
	var root := get_tree().root if get_tree() != null else null
	if root != null:
		var ctrl := root.find_child(ctrl_name, true, false) as XRController3D
		if ctrl != null and is_xr_active:
			ctrl.trigger_haptic_pulse("haptic", 0.0, scaled_amp, duration_s, 0.0)

func play_haptic_light_touch(hand: int) -> void:
	play_haptic(hand, 0.25, 0.030)

func play_haptic_solid_strike(hand: int) -> void:
	play_haptic(hand, 0.72, 0.080)

func play_haptic_light_strike(hand: int) -> void:
	play_haptic(hand, 0.28, 0.035)

func play_haptic_lantern_release(hand: int) -> void:
	play_haptic(hand, 0.42, 0.11)

func play_haptic_golden_lantern_release(hand: int) -> void:
	play_haptic(hand, 0.60, 0.11)

func _update_hysteresis(state_map: Dictionary, hand: int, turn_on: bool, turn_off: bool) -> bool:
	var cur := bool(state_map.get(hand, false))
	if cur:
		if turn_off:
			cur = false
	elif turn_on:
		cur = true
	state_map[hand] = cur
	return cur

func _is_xform_finite(xf: Transform3D) -> bool:
	return xf.origin.is_finite() and xf.basis.x.is_finite() and xf.basis.y.is_finite() and xf.basis.z.is_finite()

func _safe_ctrl_forward_world(ctrl: XRController3D) -> Vector3:
	if ctrl == null:
		return Vector3(0.0, 0.0, -1.0)
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	var raw_fwd := -xf.basis.z
	if raw_fwd.is_finite() and raw_fwd.length_squared() > 0.0001:
		return raw_fwd.normalized()
	return Vector3(0.0, 0.0, -1.0)

func _ctrl_basis_world(ctrl: XRController3D) -> Basis:
	if ctrl == null:
		return Basis.IDENTITY
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	if not _is_xform_finite(xf) or absf(xf.basis.determinant()) < 1e-6:
		return Basis.IDENTITY
	return xf.basis.orthonormalized()

## Controller aim pose: +Y is the thumb-up axis when the controller is held neutrally.
func _ctrl_roll_deg(ctrl: XRController3D) -> float:
	if ctrl == null:
		return 0.0
	return ZenoGeometry.compute_twist_roll_deg(_ctrl_basis_world(ctrl), Vector3.UP)

## Finger curl targets [thumb, index, middle, ring, pinky] (0 = open, 1 = fist) for a held controller.
static func compute_controller_curls(trigger: float, grip: float) -> PackedFloat32Array:
	var t := clampf(trigger, 0.0, 1.0)
	var g := clampf(grip, 0.0, 1.0)
	var rest := 0.22
	var wrap := lerpf(rest, 0.92, g)
	return PackedFloat32Array([
		lerpf(0.30, 0.70, maxf(g, t * 0.6)),
		lerpf(rest, 0.82, t),
		wrap,
		wrap,
		wrap
	])

func get_controller_profile(ctrl: XRController3D) -> String:
	if ctrl == null:
		return ""
	var tracker := XRServer.get_tracker(ctrl.tracker)
	if tracker is XRPositionalTracker:
		return String((tracker as XRPositionalTracker).profile)
	return ""

func is_controller_hand_interaction_profile(ctrl: XRController3D) -> bool:
	return get_controller_profile(ctrl).to_lower().contains("hand_interaction")

func is_controller_connected(ctrl: XRController3D = null) -> bool:
	if not is_xr_active:
		return true
	if ctrl == null or not ctrl.get_has_tracking_data() or is_controller_hand_interaction_profile(ctrl):
		return false
	var xf := ctrl.global_transform if ctrl.is_inside_tree() else ctrl.transform
	return _is_xform_finite(xf)

## Controller-only input: reads strictly from the physical XRController3D (hand tracking is not used).
func sample_input_pose(hand: int, ctrl: XRController3D) -> Dictionary:
	if ctrl != null:
		var has_data := is_controller_connected(ctrl)
		var trig := ctrl.get_float("trigger") if (is_xr_active and has_data) else 0.0
		var grip := ctrl.get_float("grip") if (is_xr_active and has_data) else 0.0
		var trig_pressed := _update_hysteresis(_ctrl_trigger_state, hand, trig >= 0.65, trig <= 0.35) if (is_xr_active and has_data) else false
		if not (is_xr_active and has_data):
			_ctrl_trigger_state[hand] = false
		var raw_pos := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
		var world_pos := raw_pos if raw_pos.is_finite() else Vector3.ZERO
		var roll_deg := _ctrl_roll_deg(ctrl)
		return {
			"tracked": has_data,
			"origin_world": world_pos,
			"forward_world": _safe_ctrl_forward_world(ctrl),
			"roll_deg": roll_deg,
			"trigger": trig_pressed,
			"grasp": grip > 0.50 or trig > 0.60 or not is_xr_active,
			"basis_world": _ctrl_basis_world(ctrl),
			"curls": compute_controller_curls(trig, grip),
			"source": "controller"
		}
	_ctrl_trigger_state[hand] = false
	return {"tracked": not is_xr_active, "origin_world": Vector3.ZERO, "forward_world": Vector3(0.0, 0.0, -1.0), "roll_deg": 0.0, "trigger": false, "grasp": false, "source": "controller"}

func get_ui_pointer_ray(_hand: int, ctrl: XRController3D) -> Dictionary:
	if ctrl != null and is_controller_connected(ctrl):
		var c_orig := ctrl.global_position if ctrl.is_inside_tree() else ctrl.position
		var c_fwd := (-ctrl.global_transform.basis.z) if ctrl.is_inside_tree() else (-ctrl.transform.basis.z)
		if c_orig.is_finite() and c_fwd.is_finite() and c_fwd.length_squared() > 0.0001:
			return {
				"valid": true,
				"origin": c_orig,
				"dir": c_fwd.normalized(),
				"source": "controller"
			}
	return {"valid": false, "origin": Vector3.ZERO, "dir": Vector3(0.0, 0.0, -1.0)}

## D Kurd tone fields relative to the synthesized D4: A3 Bb3 C4 D4 E4 F4 G4 A4.
const HANDPAN_NOTE_RATIOS: Array[float] = [0.7492, 0.7937, 0.8909, 1.0, 1.1225, 1.1892, 1.3348, 1.4983]
## Fixed pitch multiplier per SFX key (keys sharing one stream at different notes).
var _sfx_base_pitch: Dictionary = {}

func _init_sfx() -> void:
	_sfx_bank["wood_crack"] = _synth_wood_crack(0.22)
	_sfx_bank["chime"] = _synth_wav(0.32, 523.25, 523.25, 8.0, 0.0, true)
	_sfx_bank["gong"] = _synth_wav(0.45, 130.81, 128.0, 4.5, 0.15, true)
	_sfx_bank["bell_ring"] = _synth_bell(1.9)
	_sfx_bank["fan_snap"] = _synth_fan_snap(0.32)
	# Orbit Flow handpan: one synthesized D4 tone, pitched per tone field (D Kurd scale).
	var pan_tone := _synth_handpan(1.8)
	for i in range(HANDPAN_NOTE_RATIOS.size()):
		_sfx_bank["handpan_%d" % i] = pan_tone
		_sfx_base_pitch["handpan_%d" % i] = HANDPAN_NOTE_RATIOS[i]
	_sfx_bank["menu_click"] = _synth_wav(0.05, 880.0, 620.0, 35.0, 0.0)
	_sfx_bank["miss"] = _synth_wav(0.12, 220.0, 150.0, 18.0, 0.0)
	_load_sfx_samples()

	for sfx_key in _sfx_bank.keys():
		var player := AudioStreamPlayer.new()
		player.name = "Sfx_%s" % sfx_key
		player.stream = _sfx_bank[sfx_key]
		player.max_polyphony = 4
		add_child(player)
		_sfx_players[sfx_key] = player

func _load_sfx_samples() -> void:
	for sfx_key in SFX_SAMPLE_PATHS.keys():
		var path := String(SFX_SAMPLE_PATHS[sfx_key])
		if not ResourceLoader.exists(path):
			push_warning("[Platform] SFX sample missing, using procedural fallback: %s" % path)
			continue
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = false
		_sfx_bank[sfx_key] = stream
		_sfx_sample_keys[sfx_key] = true

func has_sfx(sfx_type: String) -> bool:
	return _sfx_players.has(sfx_type)

## True when `sfx_type` plays a recorded sample from res://assets/audio/sfx/ (not the synth fallback).
func is_sfx_sample(sfx_type: String) -> bool:
	return _sfx_sample_keys.has(sfx_type)

func _synth_wood_crack(duration_s: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase_low := 0.0
	var phase_hi := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var env_snap := exp(-48.0 * t)
		var env_body := exp(-18.0 * t)
		var env_splinter := exp(-24.0 * maxf(0.0, t - 0.045)) if t >= 0.045 else 0.0
		phase_low += TAU * lerpf(240.0, 95.0, clampf(t / 0.12, 0.0, 1.0)) / float(mix_rate)
		phase_hi += TAU * 1180.0 / float(mix_rate)
		var noise := rng.randf_range(-1.0, 1.0)
		var sig := 0.45 * sin(phase_low) * env_body + 0.35 * noise * env_snap + 0.25 * sin(phase_hi) * env_splinter + 0.20 * noise * env_splinter
		var pcm := int(clampf(sig * 0.55, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

## Bronze bell strike: inharmonic bell partials (hum, prime, tierce, quint, nominal...) with
## longer decay on the low partials plus a short metallic strike transient.
func _synth_bell(duration_s: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var base := 392.0
	var ratios := [0.5, 1.0, 1.19, 1.5, 2.0, 2.52, 3.01, 4.07]
	var amps := [0.30, 0.42, 0.26, 0.16, 0.30, 0.12, 0.09, 0.05]
	var decays := [1.4, 2.0, 2.6, 3.2, 3.0, 4.5, 6.0, 8.0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var sig := 0.0
		for k in range(ratios.size()):
			sig += float(amps[k]) * exp(-float(decays[k]) * t) * sin(TAU * base * float(ratios[k]) * t)
		sig += 0.18 * rng.randf_range(-1.0, 1.0) * exp(-60.0 * t)
		var attack := clampf(t / 0.004, 0.0, 1.0)
		var pcm := int(clampf(sig * 0.55 * attack, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

## Folding fan snapping open (Wrist Twist lock): a quick papery rustle of pleats followed by
## the bright click of the iron guard landing.
func _synth_fan_snap(duration_s: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1811
	var hp_prev := 0.0
	var lp := 0.0
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var n := rng.randf_range(-1.0, 1.0)
		var hp := n - hp_prev * 0.6
		hp_prev = n
		# Rustle: 9 pleat ticks over 70 ms, each a tiny filtered-noise burst.
		var rustle := 0.0
		if t < 0.075:
			var ph := fmod(t * 120.0, 1.0)
			rustle = hp * exp(-ph * 9.0) * 0.55
		# Click of the guard at 80 ms: bright tone + noise, fast decay.
		var tc := t - 0.08
		var click := 0.0
		if tc >= 0.0:
			lp = lerpf(lp, n, 0.35)
			click = (0.55 * sin(TAU * 2350.0 * tc) + 0.35 * sin(TAU * 3900.0 * tc)) * exp(-55.0 * tc) + 0.5 * lp * exp(-35.0 * tc)
			click += 0.25 * sin(TAU * 180.0 * tc) * exp(-28.0 * tc)
		var pcm := int(clampf((rustle + click) * 0.55, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

## Handpan tone (D4): fundamental + octave + compound fifth, the handpan's tuned partials,
## with a soft palm-thump attack, a slight detuned shimmer and a long, gentle decay.
func _synth_handpan(duration_s: float) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var f := 293.66
	var rng := RandomNumberGenerator.new()
	rng.seed = 2936
	var thump := 0.0
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var sig := 0.50 * exp(-1.7 * t) * sin(TAU * f * t)
		sig += 0.12 * exp(-1.9 * t) * sin(TAU * f * 1.0035 * t)
		sig += 0.26 * exp(-2.8 * t) * sin(TAU * f * 2.0 * t)
		sig += 0.13 * exp(-4.2 * t) * sin(TAU * f * 3.0 * t)
		thump = lerpf(thump, rng.randf_range(-1.0, 1.0), 0.08)
		sig += 0.35 * thump * exp(-45.0 * t)
		var attack := clampf(t / 0.007, 0.0, 1.0)
		var pcm := int(clampf(sig * 0.6 * attack, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

func _synth_wav(duration_s: float, f_start: float, f_end: float, decay_rate: float, noise_mix: float, harmonic: bool = false) -> AudioStreamWAV:
	var mix_rate := 22050
	var sample_count := int(duration_s * float(mix_rate))
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	var phase := 0.0
	var phase2 := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f_start * 100.0)
	for i in range(sample_count):
		var t := float(i) / float(mix_rate)
		var u := clampf(t / maxf(0.001, duration_s), 0.0, 1.0)
		var freq := lerpf(f_start, f_end, u)
		phase += TAU * freq / float(mix_rate)
		phase2 += TAU * (freq * 1.5) / float(mix_rate)
		var env := exp(-decay_rate * t)
		var sample := sin(phase)
		if harmonic:
			sample = 0.65 * sin(phase) + 0.35 * sin(phase2)
		if noise_mix > 0.0:
			sample = (1.0 - noise_mix) * sample + noise_mix * rng.randf_range(-1.0, 1.0) * exp(-25.0 * t)
		var pcm := int(clampf(sample * env * 0.45, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, pcm)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav

## Plays `sfx_type`; `from_position_s` starts a recorded sample part-way in (e.g. the chi-orb
## charge swell is offset so its peak lands exactly when the orb is full).
func play_sfx(sfx_type: String, streak: int = 0, from_position_s: float = 0.0) -> void:
	last_audio_event = {"type": sfx_type, "streak": streak, "from": from_position_s, "action": "play"}
	if audio_volume <= 0.01:
		return
	if not _sfx_players.has(sfx_type):
		return
	var player := _sfx_players[sfx_type] as AudioStreamPlayer
	if player == null:
		return
	_kill_sfx_tween(sfx_type)
	var capped_streak := mini(maxi(0, streak), 12)
	if is_sfx_sample(sfx_type):
		player.pitch_scale = 1.0 + float(capped_streak) * SFX_SAMPLE_STREAK_PITCH_STEP \
			+ _sfx_rng.randf_range(-SFX_SAMPLE_PITCH_JITTER, SFX_SAMPLE_PITCH_JITTER)
	else:
		player.pitch_scale = (1.0 + float(capped_streak) * SFX_STREAK_PITCH_STEP) * float(_sfx_base_pitch.get(sfx_type, 1.0))
	player.volume_db = linear_to_db(clampf(audio_volume, 0.05, 1.0))
	if is_inside_tree():
		player.play(maxf(0.0, from_position_s))

## Fades out and stops `sfx_type` (used for sustained sounds such as the chi-orb charge).
func stop_sfx(sfx_type: String, fade_s: float = SFX_STOP_FADE_S) -> void:
	if not _sfx_players.has(sfx_type):
		return
	last_audio_event = {"type": sfx_type, "streak": 0, "from": 0.0, "action": "stop"}
	var player := _sfx_players[sfx_type] as AudioStreamPlayer
	_kill_sfx_tween(sfx_type)
	if not player.playing:
		return
	if fade_s <= 0.0 or not is_inside_tree() or not player.is_inside_tree():
		player.stop()
		return
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(player, "volume_db", MUSIC_FADE_FLOOR_DB, fade_s)
	tw.tween_callback(player.stop)
	_sfx_tweens[sfx_type] = tw

func is_sfx_playing(sfx_type: String) -> bool:
	return _sfx_players.has(sfx_type) and (_sfx_players[sfx_type] as AudioStreamPlayer).playing

func _kill_sfx_tween(sfx_type: String) -> void:
	if _sfx_tweens.has(sfx_type):
		var tw := _sfx_tweens[sfx_type] as Tween
		if tw != null and tw.is_valid():
			tw.kill()
		_sfx_tweens.erase(sfx_type)

# ==============================================================================
# Background Music (looped OGG tracks from res://assets/audio/, see ZenoMusic)
# ==============================================================================

func _init_music_players() -> void:
	for track_key in ZenoMusic.TRACK_PATHS.keys():
		var path := String(ZenoMusic.TRACK_PATHS[track_key])
		if not ResourceLoader.exists(path):
			push_warning("[Platform] Music track missing: %s" % path)
			continue
		var stream := load(path) as AudioStream
		if stream == null:
			continue
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		var player := AudioStreamPlayer.new()
		player.name = "Music_%s" % track_key
		player.stream = stream
		player.volume_db = MUSIC_SILENT_DB
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_music_players[track_key] = player

func has_music_track(track: String) -> bool:
	return _music_players.has(track)

func is_music_track_looping(track: String) -> bool:
	if not _music_players.has(track):
		return false
	var stream := (_music_players[track] as AudioStreamPlayer).stream
	return stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop

func _music_target_db() -> float:
	if audio_volume <= 0.01:
		return MUSIC_SILENT_DB
	return linear_to_db(clampf(audio_volume * MUSIC_GAIN, 0.0001, 1.0))

## Cross-fades to `track` ("" = silence). Re-requesting the active track is a no-op,
## so the workout music keeps flowing across rounds, pause, and settings overlays.
func play_music(track: String) -> void:
	if track == current_music_track:
		return
	var prev := current_music_track
	current_music_track = track
	last_music_event = {"track": track, "previous": prev}
	if _music_players.has(prev):
		_fade_music_player(prev, MUSIC_FADE_FLOOR_DB, true)
	if _music_players.has(track):
		var player := _music_players[track] as AudioStreamPlayer
		_kill_music_tween(track)
		player.volume_db = MUSIC_FADE_FLOOR_DB
		if player.is_inside_tree():
			player.play(0.0)
		_fade_music_player(track, _music_target_db(), false)

func stop_music() -> void:
	play_music("")

func _fade_music_player(track: String, target_db: float, stop_after: bool) -> void:
	var player := _music_players[track] as AudioStreamPlayer
	_kill_music_tween(track)
	if not is_inside_tree() or not player.is_inside_tree():
		player.volume_db = target_db
		if stop_after:
			player.stop()
		return
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(player, "volume_db", target_db, MUSIC_FADE_S)
	if stop_after:
		tw.tween_callback(player.stop)
	_music_tweens[track] = tw

func _kill_music_tween(track: String) -> void:
	if _music_tweens.has(track):
		var tw := _music_tweens[track] as Tween
		if tw != null and tw.is_valid():
			tw.kill()
		_music_tweens.erase(track)

func _refresh_music_volume() -> void:
	if not _music_players.has(current_music_track):
		return
	_kill_music_tween(current_music_track)
	(_music_players[current_music_track] as AudioStreamPlayer).volume_db = _music_target_db()

## Release active OGG playbacks before shutdown so AudioServer leaves no leaked streams.
func _exit_tree() -> void:
	var had_music := current_music_track != ""
	var had_voice := _zeno_voice_player != null and _zeno_voice_player.playing
	stop_zeno_voice()
	for track_key in _music_players.keys():
		_kill_music_tween(track_key)
		var player := _music_players[track_key] as AudioStreamPlayer
		player.stop()
		player.stream = null
	current_music_track = ""
	for sfx_key in _sfx_players.keys():
		_kill_sfx_tween(sfx_key)
		var sfx_player := _sfx_players[sfx_key] as AudioStreamPlayer
		sfx_player.stop()
		if is_sfx_sample(sfx_key):
			sfx_player.stream = null
	# AudioServer frees stopped playbacks on its mix thread; give it one mix period
	# before engine shutdown tears the server down, otherwise the OGG playback leaks.
	if had_music or had_voice:
		OS.delay_msec(MUSIC_SHUTDOWN_DRAIN_MS)

func simulate_recenter() -> void:
	_on_openxr_pose_recentered()

func _on_openxr_pose_recentered() -> void:
	tracking_origin_recentered.emit()

func set_display_refresh_hz(hz: float) -> void:
	requested_refresh_hz = 90.0 if hz >= 85.0 else 72.0
	_apply_openxr_refresh_rate()

func _apply_openxr_refresh_rate() -> void:
	if not is_xr_active or xr_interface == null:
		applied_refresh_hz = requested_refresh_hz
		return
	var openxr := xr_interface as OpenXRInterface
	if openxr == null:
		applied_refresh_hz = requested_refresh_hz
		return
	var avail := openxr.get_available_display_refresh_rates()
	var target := requested_refresh_hz
	if not avail.is_empty():
		var best := float(avail[0])
		var best_diff := absf(best - target)
		for rate in avail:
			var r := float(rate)
			var d := absf(r - target)
			if d < best_diff:
				best_diff = d
				best = r
		target = best
	openxr.set_display_refresh_rate(target)
	var current := openxr.get_display_refresh_rate()
	applied_refresh_hz = current if current > 1.0 else target
	print("[Platform] OpenXR refresh rate requested=%.0f Hz applied=%.0f Hz (avail=%s)" % [requested_refresh_hz, applied_refresh_hz, str(avail)])

## "session_visible" fires when the session drops from FOCUSED to VISIBLE (PICO/Quest system menu
## or a system overlay grabbed input). GameFlow ignores it outside an active round.
func _on_openxr_focus_lost() -> void:
	app_focus_lost.emit()

func _on_openxr_session_begun() -> void:
	_apply_openxr_refresh_rate()

func _on_openxr_session_focused() -> void:
	if not xr_session_focused:
		print("[Platform] OpenXR session focused: XR frames are rendering.")
	xr_session_focused = true

## Desktop renders from the first frame; XR only once the session has been focused.
func is_rendering_ready() -> bool:
	return not is_xr_active or xr_session_focused

func _on_openxr_refresh_rate_changed(refresh_rate: float) -> void:
	if refresh_rate > 1.0:
		applied_refresh_hz = refresh_rate
	print("[Platform] OpenXR runtime confirmed refresh rate: %.0f Hz" % refresh_rate)
