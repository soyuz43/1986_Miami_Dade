class_name CrashScene
extends Node3D

## Main controller for the crash opening (Milestone 1).
##
## Runs the selected character's scripted crash opening, then hands the viewer
## an inspectable camera over the settled vehicles. Restart replays the same
## sequence without changing the selected character.

const SOURCE_NOTE: String = "Layout estimated from written sources, not from the official Exhibit A diagram."
const HISTORICAL_TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"
const EVENT_LOG_LINES: int = 6
const EVENT_LOG_DESCRIPTION_LIMIT: int = 58
const EVENT_LOG_SOURCE_LIMIT: int = 32
const EVENT_LOG_ID_LIMIT: int = 36

@onready var camera: Camera3D = $Camera3D
@onready var status_label: Label = $CanvasLayer/StatusLabel
@onready var source_label: Label = $CanvasLayer/SourceLabel
@onready var perspective_label: Label = $CanvasLayer/PerspectiveLabel
@onready var help_label: Label = $CanvasLayer/HelpLabel
@onready var crash_sequence: CrashSequence = $CrashSequence
@onready var event_log_label: Label = _build_event_log_label()

var _inspect_mode: bool = false
var _player_active: bool = false
var _overview_mode: bool = false
var _selected_actor: Actor = null
var _selected_spawn: HistoricalSpawn = null
var _first_person: FirstPersonController = null
var _rendered_log_size: int = -1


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
	_render_event_log()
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
	SimulationManager.reset()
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
	if _selected_actor != null:
		_start_historical_timeline()
	_update_labels()


func _start_historical_timeline() -> void:
	var timeline: TimelineData = load(HISTORICAL_TIMELINE_PATH) as TimelineData
	if timeline == null:
		push_error("CrashScene could not load the historical timeline at '%s'." % HISTORICAL_TIMELINE_PATH)
		return
	SimulationManager.active_timeline = timeline
	SimulationManager.reset()
	SimulationManager.play()


func _build_event_log_label() -> Label:
	var label: Label = Label.new()
	label.name = "EventLogLabel"
	label.size = Vector2(1156.0, 160.0)
	label.position = Vector2(24.0, 158.0)
	label.z_index = 1
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_color_override("font_color", Color(0.80, 0.86, 0.90, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 1.0))
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_font_size_override("font_size", 12)
	$CanvasLayer.add_child(label)
	return label


func _render_event_log() -> void:
	if event_log_label == null:
		return
	var entries: Array[TimelineEventLogEntry] = SimulationManager.event_log
	if entries.size() == _rendered_log_size:
		return
	_rendered_log_size = entries.size()
	var lines: Array[String] = []
	var details: Array[String] = []
	var start: int = maxi(entries.size() - EVENT_LOG_LINES, 0)
	for index: int in range(start, entries.size()):
		var entry: TimelineEventLogEntry = entries[index]
		var markers: Array[String] = []
		if entry.timestamp_confidence == TimelineEvent.TimestampConfidence.LOW:
			markers.append("EST TIME")
		if entry.disputed:
			markers.append("DISPUTED")
		var marker_text: String = " [%s]" % ", ".join(markers) if not markers.is_empty() else ""
		var description: String = _truncate_log_text(entry.description, EVENT_LOG_DESCRIPTION_LIMIT)
		var source: String = _truncate_log_text(entry.source_account, EVENT_LOG_SOURCE_LIMIT)
		if source.is_empty():
			source = "source not recorded"
		lines.append("[%05.1f] %s %s (%s) | %s | %s%s" % [
			entry.simulation_time,
			_format_event_type(entry.event_type),
			_truncate_log_text(entry.event_id, EVENT_LOG_ID_LIMIT),
			entry.result,
			description,
			source,
			marker_text,
		])
		details.append("%s\nDescription: %s\nSource account: %s\nSource reference: %s\nTimestamp confidence: %s%s" % [
			entry.event_id,
			entry.description,
			entry.source_account,
			entry.source_reference,
			_format_timestamp_confidence(entry.timestamp_confidence),
			"\nDisputed: yes" if entry.disputed else "\nDisputed: no",
		])
	event_log_label.text = "\n".join(lines)
	event_log_label.tooltip_text = "\n\n".join(details)


func _truncate_log_text(text: String, limit: int) -> String:
	if text.length() <= limit:
		return text
	return "%s..." % text.substr(0, maxi(limit - 3, 0))


func _format_timestamp_confidence(confidence: int) -> String:
	match confidence:
		TimelineEvent.TimestampConfidence.HIGH:
			return "high"
		TimelineEvent.TimestampConfidence.MEDIUM:
			return "medium"
		TimelineEvent.TimestampConfidence.LOW:
			return "low / estimated"
	return "unknown"


func _format_event_type(event_type: int) -> String:
	match event_type:
		TimelineEvent.EventType.FIRE_WEAPON:
			return "FIRE"
		TimelineEvent.EventType.MOVE_TO:
			return "MOVE"
		TimelineEvent.EventType.RELOAD:
			return "RELOAD"
		TimelineEvent.EventType.STATE_CHANGE:
			return "STATE"
		TimelineEvent.EventType.WEAPON_TRANSITION:
			return "WEAPON"
		TimelineEvent.EventType.ANNOTATION:
			return "NOTE"
	return "?"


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
