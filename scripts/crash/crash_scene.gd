class_name CrashScene
extends Node3D

## Main controller for the crash opening (Milestone 1).
##
## Runs the selected character's scripted crash opening, then hands the viewer
## an inspectable camera over the settled vehicles. Restart replays the same
## sequence without changing the selected character.

const SOURCE_NOTE: String = "Layout estimated from written sources, not from the official Exhibit A diagram."

@onready var camera: Camera3D = $Camera3D
@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var source_label: Label = $CanvasLayer/SourceLabel
@onready var perspective_label: Label = $CanvasLayer/PerspectiveLabel
@onready var help_label: Label = $CanvasLayer/HelpLabel
@onready var crash_sequence: CrashSequence = $CrashSequence

var _inspect_mode: bool = false
var _player_active: bool = false
var _overview_mode: bool = false
var _selected_actor: Actor = null
var _selected_spawn: HistoricalSpawn = null
var _first_person: FirstPersonController = null


func _ready() -> void:
	if crash_sequence == null:
		push_error("CrashScene requires a CrashSequence node.")
		return

	CrashBlockout.build(self)
	_first_person = FirstPersonController.new()
	_first_person.name = "FirstPersonController"
	add_child(_first_person)
	_configure_camera()
	_update_labels()

	crash_sequence.phase_changed.connect(_on_phase_changed)
	crash_sequence.sequence_finished.connect(_on_sequence_finished)


func _process(_delta: float) -> void:
	if _inspect_mode or _player_active:
		return
	_follow_subject_vehicle()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	match event.keycode:
		KEY_R:
			_restart()
		KEY_C:
			_toggle_camera()
		KEY_ESCAPE:
			_first_person.set_mouse_captured(false)


func _restart() -> void:
	_inspect_mode = false
	_player_active = false
	_overview_mode = false
	_selected_actor = null
	_selected_spawn = null
	_first_person.set_active(false)
	_first_person.set_mouse_captured(false)
	HistoricalSpawnSystem.clear_actors(self)
	crash_sequence.start()
	_configure_camera()
	_update_labels()


func _toggle_camera() -> void:
	if _player_active:
		_overview_mode = not _overview_mode
		if _overview_mode:
			_first_person.set_active(false)
			_first_person.set_mouse_captured(false)
			_place_inspection_camera()
		else:
			_first_person.set_active(true)
			_first_person.set_mouse_captured(true)
		_update_labels()
		return

	_inspect_mode = not _inspect_mode
	if _inspect_mode:
		_place_inspection_camera()
	_update_labels()


## Track the subject vehicle during the sequence so the action stays framed.
func _follow_subject_vehicle() -> void:
	var subject: Node3D = crash_sequence.subject_vehicle
	if subject == null:
		return
	var target: Vector3 = subject.position
	var desired_position: Vector3 = target + Vector3(13.0, 9.5, 15.0)
	camera.position = camera.position.lerp(desired_position, 0.08)
	camera.look_at(target + Vector3(0.0, 0.6, 0.0), Vector3.UP)


## Place the camera in a fixed overview of the final vehicle arrangement.
func _place_inspection_camera() -> void:
	var subject: Node3D = crash_sequence.subject_vehicle
	if subject == null:
		return
	var focus: Vector3 = subject.position + Vector3(0.0, 0.6, 0.0)
	camera.position = focus + Vector3(13.0, 9.5, 15.0)
	camera.look_at(focus, Vector3.UP)


func _configure_camera() -> void:
	camera.position = Vector3(21.0, 13.5, -25.0)
	camera.look_at(Vector3(2.0, 0.6, -18.0), Vector3.UP)


func _on_phase_changed(_phase_name: String, _phase_index: int) -> void:
	_update_labels()


func _on_sequence_finished() -> void:
	_spawn_historical_actors()
	_update_labels()


func _spawn_historical_actors() -> void:
	HistoricalSpawnSystem.clear_actors(self)
	var selected_role: SceneOccupant = GameSession.get_selected_role()
	var selected_id: String = selected_role.occupant_id if selected_role != null else ""
	var result: Dictionary = HistoricalSpawnSystem.spawn_gunfight_actors(
		self,
		crash_sequence,
		selected_id
	)
	_selected_actor = result.get("selected_actor") as Actor
	_selected_spawn = result.get("selected_spawn") as HistoricalSpawn
	if _selected_actor == null or _selected_spawn == null:
		_inspect_mode = true
		_place_inspection_camera()
		return

	var camera_height: float = 1.62
	if _selected_spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
		camera_height = 0.95
	_first_person.configure(_selected_actor, camera, camera_height)
	_first_person.set_active(true)
	_first_person.set_mouse_captured(true)
	_player_active = true
	_overview_mode = false
	_inspect_mode = false


func _update_labels() -> void:
	if crash_sequence == null:
		return

	var selected_role: SceneOccupant = GameSession.get_selected_role()
	if selected_role == null:
		perspective_label.text = "No character selected"
	else:
		perspective_label.text = "Selected character: %s" % selected_role.display_name

	if crash_sequence.is_finished():
		if _player_active and _overview_mode:
			status_label.text = "Historical overview  |  C return to character  |  R replay"
		elif _player_active:
			status_label.text = "First-person: %s  |  WASD move  |  Mouse look  |  C overview  |  R replay" % _selected_actor.profile.display_name
		else:
			status_label.text = "Crash settled  |  Press R to replay  |  Press C for camera toggle"
	else:
		var beat: CrashChoreography.Beat = crash_sequence.get_current_beat()
		status_label.text = "%s  |  Press R to replay  |  Press C for camera toggle" % crash_sequence.get_phase_name()
		if beat != null and not beat.source.is_empty():
			source_label.text = "%s: %s" % [beat.source, beat.description]
		help_label.text = "Press C to toggle camera  |  Press R to replay"
		return

	if _player_active and _selected_spawn != null:
		var spawn_note: String = _selected_spawn.note
		if spawn_note.is_empty():
			spawn_note = "Placement is approximate."
		source_label.text = "%s: %s. %s %s" % [
			_selected_spawn.source,
			_selected_spawn.cover_label,
			spawn_note,
			SOURCE_NOTE,
		]
		help_label.text = "WASD move  |  Mouse look  |  C historical overview  |  R replay  |  Esc release mouse"
		return

	source_label.text = "Blockout reconstruction - not a photographic reconstruction. %s" % SOURCE_NOTE
	help_label.text = "Phase timing is relative. The FBI report places the stop near 9:32 a.m.; the April 20 Miami Herald reconstruction places it near 9:19 a.m. An April 12 Herald report places gunfire near 9:35 a.m."
