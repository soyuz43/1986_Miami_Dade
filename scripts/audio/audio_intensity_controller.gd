extends Node

const MASTER_BUS: StringName = &"Master"
const FILTERED_BUSES: Array[StringName] = [&"SFX", &"Ambience"]
const NORMAL_CUTOFF_HZ: float = 18000.0
const INTENSE_CUTOFF_HZ: float = 1450.0
const RECOVERY_RATE: float = 0.48
const TINNITUS_COOLDOWN: float = 4.5

var listener: Camera3D = null
var intensity: float = 0.0

var _target_intensity: float = 0.0
var _intensity_hold: float = 0.0
var _master_bus_index: int = -1
var _base_master_volume_db: float = 0.0
var _last_applied_master_volume_db: float = 0.0
var _filter_bus_indices: Array[int] = []
var _filters: Array[AudioEffectLowPassFilter] = []
var _ring_stream: AudioStreamWAV
var _ring_player: AudioStreamPlayer
var _ring_delay: float = 0.0
var _ring_cooldown: float = 0.0


func _ready() -> void:
	if not SoundEffects.sound_played.is_connected(_on_sound_played):
		SoundEffects.sound_played.connect(_on_sound_played)
	_master_bus_index = AudioServer.get_bus_index(MASTER_BUS)
	if _master_bus_index >= 0:
		_base_master_volume_db = AudioServer.get_bus_volume_db(_master_bus_index)
		_last_applied_master_volume_db = _base_master_volume_db
	else:
		push_warning("AudioIntensityController could not find the Master bus.")
	for bus_name: StringName in FILTERED_BUSES:
		_add_low_pass_filter(bus_name)
	_ring_stream = _build_tinnitus_stream()
	_ring_player = AudioStreamPlayer.new()
	_ring_player.name = "TinnitusRing"
	_ring_player.stream = _ring_stream
	_ring_player.bus = MASTER_BUS
	_ring_player.volume_db = -15.0
	add_child(_ring_player)


func _process(delta: float) -> void:
	_ring_cooldown = maxf(_ring_cooldown - delta, 0.0)
	if _intensity_hold > 0.0:
		_intensity_hold = maxf(_intensity_hold - delta, 0.0)
	else:
		_target_intensity = move_toward(_target_intensity, 0.0, RECOVERY_RATE * delta)
	intensity = move_toward(intensity, _target_intensity, 1.8 * delta)
	var filter_blend: float = pow(clampf(intensity, 0.0, 1.0), 1.25)
	for filter: AudioEffectLowPassFilter in _filters:
		filter.cutoff_hz = lerpf(NORMAL_CUTOFF_HZ, INTENSE_CUTOFF_HZ, filter_blend)
	if _master_bus_index >= 0:
		var current_master_volume_db: float = AudioServer.get_bus_volume_db(_master_bus_index)
		if not is_equal_approx(current_master_volume_db, _last_applied_master_volume_db):
			_base_master_volume_db = current_master_volume_db + intensity * 1.8
		_last_applied_master_volume_db = _base_master_volume_db - intensity * 1.8
		AudioServer.set_bus_volume_db(_master_bus_index, _last_applied_master_volume_db)
	if _ring_delay > 0.0:
		_ring_delay = maxf(_ring_delay - delta, 0.0)
		if is_zero_approx(_ring_delay) and _ring_player != null and not _ring_player.playing:
			_ring_player.play()
			_ring_cooldown = TINNITUS_COOLDOWN


func set_listener(camera: Camera3D) -> void:
	listener = camera


func _on_sound_played(cue: String, world_position: Vector3, volume_db: float) -> void:
	if listener == null or not is_instance_valid(listener):
		return
	var event_weight: float = 0.0
	match cue:
		"crash_impact":
			event_weight = 0.82
		"shotgun":
			event_weight = 0.62
		"rifle":
			event_weight = 0.50
		"pistol":
			event_weight = 0.30
		"cover_impact", "cover_impact_vehicle":
			event_weight = 0.24
		_:
			return
	var distance: float = listener.global_position.distance_to(world_position)
	var proximity: float = clampf(1.0 - distance / 58.0, 0.0, 1.0)
	if proximity <= 0.0:
		return
	var volume_scale: float = clampf(db_to_linear(volume_db), 0.25, 1.5)
	_target_intensity = maxf(_target_intensity, event_weight * proximity * volume_scale)
	_intensity_hold = maxf(_intensity_hold, 0.65)
	var causes_ring: bool = (cue == "crash_impact" and distance <= 34.0) \
		or (cue in ["rifle", "shotgun"] and distance <= 9.0 and volume_db >= 0.0)
	if causes_ring and _ring_cooldown <= 0.0 and _ring_delay <= 0.0:
		_ring_delay = 0.16


func _add_low_pass_filter(bus_name: StringName) -> void:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return
	var low_pass: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
	low_pass.cutoff_hz = NORMAL_CUTOFF_HZ
	AudioServer.add_bus_effect(bus_index, low_pass)
	_filter_bus_indices.append(bus_index)
	_filters.append(low_pass)


func _exit_tree() -> void:
	if SoundEffects.sound_played.is_connected(_on_sound_played):
		SoundEffects.sound_played.disconnect(_on_sound_played)
	for index: int in range(_filter_bus_indices.size() - 1, -1, -1):
		var bus_index: int = _filter_bus_indices[index]
		var filter_index: int = AudioServer.get_bus_effect_count(bus_index) - 1
		if filter_index >= 0:
			AudioServer.remove_bus_effect(bus_index, filter_index)
	if _master_bus_index >= 0:
		AudioServer.set_bus_volume_db(_master_bus_index, _base_master_volume_db)


func _build_tinnitus_stream() -> AudioStreamWAV:
	const SAMPLE_RATE: int = 22050
	const DURATION_SECONDS: float = 1.35
	var sample_count: int = int(SAMPLE_RATE * DURATION_SECONDS)
	var sample_data: PackedByteArray = PackedByteArray()
	sample_data.resize(sample_count * 2)
	for sample_index: int in range(sample_count):
		var time_seconds: float = float(sample_index) / float(SAMPLE_RATE)
		var envelope: float = exp(-time_seconds * 2.2) * 0.22
		var tone: float = sin(TAU * 5350.0 * time_seconds) * 0.7 \
			+ sin(TAU * 5520.0 * time_seconds) * 0.3
		var sample_value: int = int(clampf(tone * envelope, -1.0, 1.0) * 32767.0)
		if sample_value < 0:
			sample_value += 65536
		sample_data[sample_index * 2] = sample_value & 0xFF
		sample_data[sample_index * 2 + 1] = (sample_value >> 8) & 0xFF
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = sample_data
	return stream
