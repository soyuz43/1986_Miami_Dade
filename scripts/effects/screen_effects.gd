class_name ScreenEffects
extends Node

const SHAKE_DISTANCE: float = 0.055
const SOUND_SHAKE_MAX_DISTANCE: float = 28.0
const COVER_FLASH_MAX_DISTANCE: float = 24.0

var camera: Camera3D = null

var _canvas_layer: CanvasLayer
var _blood_overlay: ColorRect
var _cover_overlay: ColorRect
var _base_camera_transform: Transform3D = Transform3D.IDENTITY
var _has_camera_base: bool = false
var _clock: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_remaining: float = 0.0
var _wobble_intensity: float = 0.0
var _wobble_duration: float = 0.0
var _wobble_remaining: float = 0.0
var _hit_tilt: float = 0.0
var _hit_tilt_duration: float = 0.0
var _hit_tilt_remaining: float = 0.0
var _blood_alpha: float = 0.0
var _blood_remaining: float = 0.0
var _cover_alpha: float = 0.0
var _cover_remaining: float = 0.0


func _ready() -> void:
	_random.randomize()
	process_priority = 100
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.name = "CombatScreenOverlays"
	_canvas_layer.layer = 24
	add_child(_canvas_layer)
	_blood_overlay = _create_overlay(Color(0.38, 0.015, 0.025, 0.0))
	_cover_overlay = _create_overlay(Color(1.0, 0.48, 0.12, 0.0))
	if not SoundEffects.sound_played.is_connected(_on_sound_played):
		SoundEffects.sound_played.connect(_on_sound_played)


func _process(delta: float) -> void:
	_clock += delta
	_shake_remaining = maxf(_shake_remaining - delta, 0.0)
	_wobble_remaining = maxf(_wobble_remaining - delta, 0.0)
	_hit_tilt_remaining = maxf(_hit_tilt_remaining - delta, 0.0)
	if is_zero_approx(_shake_remaining):
		_shake_intensity = 0.0
		_shake_duration = 0.0
	if is_zero_approx(_wobble_remaining):
		_wobble_intensity = 0.0
		_wobble_duration = 0.0
	if is_zero_approx(_hit_tilt_remaining):
		_hit_tilt = 0.0
		_hit_tilt_duration = 0.0
	_blood_remaining = maxf(_blood_remaining - delta, 0.0)
	_cover_remaining = maxf(_cover_remaining - delta, 0.0)
	_blood_alpha = move_toward(_blood_alpha, 0.0, delta * 0.34)
	_cover_alpha = move_toward(_cover_alpha, 0.0, delta * 1.8)
	_blood_overlay.color.a = _blood_alpha
	_cover_overlay.color.a = _cover_alpha
	if camera != null and is_instance_valid(camera) and _has_camera_base:
		_apply_camera_effects()


func set_camera(camera_node: Camera3D) -> void:
	camera = camera_node
	if camera != null:
		set_camera_base_transform(camera.global_transform)


func set_camera_base_transform(base_transform: Transform3D) -> void:
	_base_camera_transform = base_transform
	_has_camera_base = true


func trigger_shake(intensity: float, duration: float) -> void:
	_shake_intensity = maxf(_shake_intensity, clampf(intensity, 0.0, 1.4))
	_shake_duration = maxf(_shake_duration, maxf(duration, 0.0))
	_shake_remaining = maxf(_shake_remaining, maxf(duration, 0.0))


func trigger_wobble(intensity: float, duration: float) -> void:
	_wobble_intensity = maxf(_wobble_intensity, clampf(intensity, 0.0, 1.0))
	_wobble_duration = maxf(_wobble_duration, maxf(duration, 0.0))
	_wobble_remaining = maxf(_wobble_remaining, maxf(duration, 0.0))


func trigger_wound(damage: float = 0.0) -> void:
	var severity: float = clampf(damage / 45.0, 0.0, 1.0)
	_blood_alpha = maxf(_blood_alpha, 0.28 + severity * 0.25)
	_blood_remaining = maxf(_blood_remaining, 1.6 + severity * 0.7)
	_hit_tilt = 0.045 + severity * 0.055
	_hit_tilt_duration = 0.65
	_hit_tilt_remaining = _hit_tilt_duration
	trigger_shake(0.58 + severity * 0.38, 0.34)
	trigger_wobble(0.62, 0.75)


func trigger_cover_impact(world_position: Vector3) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	if camera.global_position.distance_to(world_position) > COVER_FLASH_MAX_DISTANCE:
		return
	_cover_alpha = maxf(_cover_alpha, 0.16)
	_cover_remaining = maxf(_cover_remaining, 0.12)
	trigger_shake(0.16, 0.14)


func reset_effects() -> void:
	_shake_intensity = 0.0
	_shake_duration = 0.0
	_shake_remaining = 0.0
	_wobble_intensity = 0.0
	_wobble_duration = 0.0
	_wobble_remaining = 0.0
	_hit_tilt = 0.0
	_hit_tilt_duration = 0.0
	_hit_tilt_remaining = 0.0
	_blood_alpha = 0.0
	_blood_remaining = 0.0
	_cover_alpha = 0.0
	_cover_remaining = 0.0
	if _blood_overlay != null:
		_blood_overlay.color.a = 0.0
	if _cover_overlay != null:
		_cover_overlay.color.a = 0.0
	if camera != null and is_instance_valid(camera) and _has_camera_base:
		camera.global_transform = _base_camera_transform


func _on_sound_played(cue: String, world_position: Vector3, _volume_db: float) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var distance: float = camera.global_position.distance_to(world_position)
	if cue == "crash_impact" and distance <= 52.0:
		var proximity: float = 1.0 - distance / 60.0
		trigger_shake(0.35 + proximity * 0.45, 0.46)
		trigger_wobble(0.38 + proximity * 0.42, 0.8)
	elif cue in ["rifle", "pistol", "shotgun"] and distance <= SOUND_SHAKE_MAX_DISTANCE:
		var proximity: float = 1.0 - distance / SOUND_SHAKE_MAX_DISTANCE
		var recoil_scale: float = 0.3 if distance <= 1.8 else 1.0
		var weapon_scale: float = 1.0 if cue == "rifle" else 0.72
		trigger_shake((0.12 + proximity * 0.24) * recoil_scale * weapon_scale, 0.18)


func _apply_camera_effects() -> void:
	var shake_weight: float = 0.0
	if _shake_duration > 0.0 and _shake_remaining > 0.0:
		shake_weight = _shake_intensity * _shake_remaining / _shake_duration
	var wobble_weight: float = 0.0
	if _wobble_duration > 0.0 and _wobble_remaining > 0.0:
		wobble_weight = _wobble_intensity * _wobble_remaining / _wobble_duration
	var hit_tilt_weight: float = 0.0
	if _hit_tilt_duration > 0.0 and _hit_tilt_remaining > 0.0:
		hit_tilt_weight = _hit_tilt_remaining / _hit_tilt_duration
	var local_jitter: Vector3 = Vector3(
		_random.randf_range(-1.0, 1.0),
		_random.randf_range(-1.0, 1.0),
		0.0
	) * SHAKE_DISTANCE * shake_weight
	var pitch: float = sin(_clock * 19.0) * 0.012 * wobble_weight
	var yaw: float = cos(_clock * 15.0) * 0.014 * wobble_weight
	var roll: float = sin(_clock * 12.0) * 0.02 * wobble_weight + _hit_tilt * hit_tilt_weight
	var effect_basis: Basis = _base_camera_transform.basis * Basis.from_euler(
		Vector3(pitch, yaw, roll)
	)
	var effect_origin: Vector3 = _base_camera_transform.origin \
		+ _base_camera_transform.basis * local_jitter
	camera.global_transform = Transform3D(effect_basis, effect_origin)


func _create_overlay(color: Color) -> ColorRect:
	var overlay: ColorRect = ColorRect.new()
	overlay.color = color
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas_layer.add_child(overlay)
	return overlay


func _exit_tree() -> void:
	if SoundEffects.sound_played.is_connected(_on_sound_played):
		SoundEffects.sound_played.disconnect(_on_sound_played)
