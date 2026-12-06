extends Node

signal sound_played(cue: String, world_position: Vector3, volume_db: float)

const CUE_PATHS: Dictionary = {
	"rifle": "res://data/audio/rifle_crack.wav",
	"pistol": "res://data/audio/pistol_crack.wav",
	"shotgun": "res://data/audio/shotgun_boom.wav",
	"footstep": "res://data/audio/footstep.wav",
	"footstep_soft": "res://data/audio/footstep_soft.wav",
	"street_ambience": "res://data/audio/street_ambience.wav",
	"engine_idle": "res://data/audio/engine_idle.wav",
	"crash_impact": "res://data/audio/crash_impact.wav",
}

const LOOPING_CUES: Array[String] = ["street_ambience", "engine_idle"]
const SFX_BUS: StringName = &"SFX"
const AMBIENCE_BUS: StringName = &"Ambience"
const MASTER_BUS: StringName = &"Master"

var _streams: Dictionary = {}
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	# This RNG is presentation-only; simulation code must never read it.
	_random.randomize()
	for cue_value: Variant in CUE_PATHS:
		var cue: String = str(cue_value)
		var stream: AudioStreamWAV = load(str(CUE_PATHS[cue])) as AudioStreamWAV
		if stream == null:
			push_error("SoundEffects could not load cue '%s'." % cue)
			continue
		if cue in LOOPING_CUES:
			# load() returns the shared cached resource. Deliberately override the
			# import's loop_mode=0 in memory for these loop cues. Use duration and
			# sample rate for frame indices because imported WAV data may be compressed.
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = int(stream.get_length() * stream.mix_rate)
		_streams[cue] = stream
	_streams["cover_impact"] = _build_cover_impact_stream(1650.0, 13.0, 0.58, 28.0)
	_streams["cover_impact_vehicle"] = _build_cover_impact_stream(1700.0, 6.0, 0.62, 22.0)


func has_cue(cue: String) -> bool:
	return _streams.has(cue)


func is_looping_cue(cue: String) -> bool:
	var stream: AudioStreamWAV = _streams.get(cue) as AudioStreamWAV
	return stream != null and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD


func set_master_volume_linear(volume: float) -> void:
	var master_bus_index: int = AudioServer.get_bus_index(MASTER_BUS)
	if master_bus_index < 0:
		push_error("SoundEffects could not find the Master audio bus.")
		return
	AudioServer.set_bus_volume_linear(master_bus_index, clampf(volume, 0.0, 1.0))


func set_master_muted(muted: bool) -> void:
	var master_bus_index: int = AudioServer.get_bus_index(MASTER_BUS)
	if master_bus_index < 0:
		push_error("SoundEffects could not find the Master audio bus.")
		return
	AudioServer.set_bus_mute(master_bus_index, muted)


func gunshot_cue_for_weapon(weapon: WeaponData) -> String:
	if weapon == null:
		return ""
	match weapon.weapon_class:
		WeaponData.WeaponClass.SHOTGUN:
			return "shotgun"
		WeaponData.WeaponClass.PISTOL, WeaponData.WeaponClass.REVOLVER:
			return "pistol"
	return "rifle"


func gunshot_volume_db_for_weapon(weapon: WeaponData) -> float:
	if weapon == null:
		return -3.0
	match weapon.weapon_class:
		WeaponData.WeaponClass.RIFLE:
			return 2.5
		WeaponData.WeaponClass.SHOTGUN:
			return -1.0
		WeaponData.WeaponClass.PISTOL, WeaponData.WeaponClass.REVOLVER:
			return -4.0
	return -3.0


func play_gunshot(world_position: Vector3, weapon: WeaponData) -> void:
	if weapon == null:
		return
	var cue: String = gunshot_cue_for_weapon(weapon)
	play_sound(
		cue,
		world_position,
		gunshot_volume_db_for_weapon(weapon),
		_random.randf_range(0.96, 1.04)
	)


## Plays a cover-impact cue chosen by the resolver's barrier material.
##
## The material strings are not invented here. They are read from the barrier
## metadata that ShotResolver reports, and the only material any collider in
## this project declares is the modeled vehicle shell published by
## CrashVehicleFactory. Every other blocked shot carries no barrier metadata
## and falls back to the generic impact cue.
##
## A material with no cue is not silently given an invented one: an unknown
## material plays the generic cue. Presentation only -- never feeds damage,
## hit resolution, actor state, or the simulation RNG.
func play_cover_impact(world_position: Vector3, material: String = "") -> void:
	var cue: String = "cover_impact"
	if material == CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL:
		cue = "cover_impact_vehicle"
	play_sound(cue, world_position, -9.0)


func play_footstep(world_position: Vector3, crawling: bool = false) -> void:
	var cue: String = "footstep_soft" if crawling else "footstep"
	var volume_db: float = -15.0 if crawling else -12.0
	play_sound(cue, world_position, volume_db, _random.randf_range(0.94, 1.06))


func play_sound(
		cue: String,
		world_position: Vector3,
		volume_db: float = 0.0,
		pitch_scale: float = 1.0
) -> AudioStreamPlayer3D:
	var stream: AudioStreamWAV = _streams.get(cue) as AudioStreamWAV
	if stream == null:
		return null
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = AMBIENCE_BUS if cue in LOOPING_CUES else SFX_BUS
	player.volume_db = volume_db
	player.pitch_scale = pitch_scale
	player.max_distance = 90.0
	player.unit_size = 1.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(player)
	player.global_position = world_position
	player.finished.connect(player.queue_free)
	player.play()
	sound_played.emit(cue, world_position, volume_db)
	return player


func play_loop(
		cue: String,
		world_position: Vector3,
		volume_db: float = 0.0
) -> AudioStreamPlayer3D:
	var stream: AudioStreamWAV = _streams.get(cue) as AudioStreamWAV
	if stream == null or not is_looping_cue(cue):
		return null
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = AMBIENCE_BUS
	player.volume_db = volume_db
	player.max_distance = 110.0
	player.unit_size = 1.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(player)
	player.global_position = world_position
	player.play()
	return player


func stop_loop(player: Variant) -> bool:
	if player == null or not is_instance_valid(player) or not (player is AudioStreamPlayer3D):
		return false
	var audio_player: AudioStreamPlayer3D = player as AudioStreamPlayer3D
	audio_player.stop()
	audio_player.queue_free()
	return true


func _build_cover_impact_stream(ring_hz: float, ring_decay: float, noise_gain: float, noise_decay: float) -> AudioStreamWAV:
	const SAMPLE_RATE: int = 22050
	const DURATION_SECONDS: float = 0.20
	var sample_count: int = int(SAMPLE_RATE * DURATION_SECONDS)
	var sample_data: PackedByteArray = PackedByteArray()
	sample_data.resize(sample_count * 2)
	for sample_index: int in range(sample_count):
		var time_seconds: float = float(sample_index) / float(SAMPLE_RATE)
		var noise: float = _random.randf_range(-1.0, 1.0) * exp(-time_seconds * noise_decay) * noise_gain
		var ring: float = sin(TAU * ring_hz * time_seconds) * exp(-time_seconds * ring_decay) * 0.28
		var sample_value: int = int(clampf(noise + ring, -1.0, 1.0) * 32767.0)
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
