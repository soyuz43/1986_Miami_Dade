class_name CrashScene
extends Node3D

const DIVERGENCE_HUD_SCRIPT = preload("res://scripts/ui/divergence_hud.gd")
const DEBRIEF_SCREEN_SCENE = preload("res://scenes/debrief_screen.tscn")
const ScreenEffectsScript = preload("res://scripts/effects/screen_effects.gd")
const TITLE_MENU_SCENE_PATH: String = "res://scenes/title_menu.tscn"

enum RunMode {
	CRASH,
	CHOOSING,
	BASELINE,
	TACTICAL,
	HISTORICAL_SCENARIO,
}

## Main controller for the crash opening (Milestone 1).
##
## Runs the selected character's scripted crash opening, then hands the viewer
## an inspectable camera over the settled vehicles. Restart replays the same
## sequence without changing the selected character.

const SOURCE_NOTE: String = "Layout estimated from written sources, not from the official Exhibit A diagram."
const COORDINATE_NOTE: String = "Axes: east +X, north -Z  |  Scale: about 1 unit/m (unverified)"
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

var _run_mode: RunMode = RunMode.CRASH
var _inspect_mode: bool = false
var _player_active: bool = false
var _overview_mode: bool = false
var _selected_actor: Actor = null
var _selected_spawn: HistoricalSpawn = null
var _first_person: FirstPersonController = null
var _tactical_showcase: TacticalShowcase = null
var _screen_effects: ScreenEffectsScript = null
var _camera_base_transform: Transform3D = Transform3D.IDENTITY
var _crash_impact_count: int = 0
var _run_mode_panel: PanelContainer = null
var _tactical_status_label: Label = null
var _tactical_log_label: Label = null
var _crosshair_label: Label = null
var _divergence_hud: CanvasLayer = null
var _debrief_screen: Control = null
var _rendered_log_size: int = -1
var _street_ambience_player: AudioStreamPlayer3D = null
var _engine_audio_player: AudioStreamPlayer3D = null


func _ready() -> void:
	if crash_sequence == null:
		push_error("CrashScene requires a CrashSequence node.")
		return

	CrashBlockout.build(self)
	_first_person = FirstPersonController.new()
	_first_person.name = "FirstPersonController"
	add_child(_first_person)
	_screen_effects = ScreenEffectsScript.new()
	_screen_effects.name = "ScreenEffects"
	add_child(_screen_effects)
	_screen_effects.set_camera(camera)
	_first_person.set_screen_effects(_screen_effects)
	AudioIntensityController.set_listener(camera)
	_first_person.fire_requested.connect(_on_fire_requested)
	_first_person.actor_moved.connect(_on_actor_moved)
	_tactical_showcase = TacticalShowcase.new()
	_tactical_showcase.name = "TacticalShowcase"
	add_child(_tactical_showcase)
	_tactical_showcase.historical_divergence_detected.connect(_on_historical_divergence_detected)
	_tactical_showcase.tactical_run_finished.connect(_on_tactical_run_finished)
	_tactical_showcase.player_wounded.connect(_on_player_wounded)
	_tactical_showcase.configure_screen_effects(_screen_effects)
	SimulationManager.baseline_replay_completed.connect(_on_baseline_replay_completed)
	_build_run_mode_panel()
	_build_tactical_hud()
	_build_divergence_hud()
	_build_debrief_screen()
	_configure_camera()
	_update_labels()

	crash_sequence.phase_changed.connect(_on_phase_changed)
	crash_sequence.vehicle_contact.connect(_on_vehicle_contact)
	crash_sequence.sequence_finished.connect(_on_sequence_finished)
	_start_street_ambience()
	if crash_sequence.is_running():
		_start_engine_audio()


func _process(_delta: float) -> void:
	_render_event_log()
	_render_tactical_hud()
	if _engine_audio_player != null and is_instance_valid(_engine_audio_player) \
			and crash_sequence.subject_vehicle != null \
			and is_instance_valid(crash_sequence.subject_vehicle):
		_engine_audio_player.global_position = crash_sequence.subject_vehicle.global_position
	if _inspect_mode or _player_active:
		return
	_follow_subject_vehicle()


func _exit_tree() -> void:
	SoundEffects.stop_loop(_street_ambience_player)
	SoundEffects.stop_loop(_engine_audio_player)
	_street_ambience_player = null
	_engine_audio_player = null


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	match event.keycode:
		KEY_R:
			match _run_mode:
				RunMode.CRASH, RunMode.CHOOSING:
					_restart()
				RunMode.BASELINE:
					_start_baseline_replay()
				RunMode.TACTICAL, RunMode.HISTORICAL_SCENARIO:
					_tactical_showcase.reload()
		KEY_C:
			_toggle_camera()
		KEY_B:
			if crash_sequence.is_finished():
				_start_baseline_replay()
		KEY_T:
			if crash_sequence.is_finished():
				_start_tactical_run()
		KEY_H:
			if crash_sequence.is_finished():
				_start_historical_scenario()
		KEY_F:
			if (_run_mode == RunMode.TACTICAL or _run_mode == RunMode.HISTORICAL_SCENARIO) \
					and not _overview_mode:
				if not _tactical_showcase.request_window_exit():
					_tactical_showcase.request_vault()
		KEY_ESCAPE:
			_first_person.set_mouse_captured(false)


func _restart() -> void:
	_crash_impact_count = 0
	if _screen_effects != null:
		_screen_effects.reset_effects()
	_tactical_showcase.clear_scene_objects()
	_hide_debrief()
	if _divergence_hud != null:
		_divergence_hud.clear_notifications()
	_set_run_mode(RunMode.CRASH)
	_inspect_mode = false
	_player_active = false
	_overview_mode = false
	_selected_actor = null
	_selected_spawn = null
	_first_person.set_active(false)
	_first_person.set_mouse_captured(false)
	_run_mode_panel.visible = false
	_tactical_status_label.visible = false
	_tactical_log_label.visible = false
	_crosshair_label.visible = false
	HistoricalSpawnSystem.clear_actors(self)
	SimulationManager.active_timeline = null
	SimulationManager.reset()
	_rendered_log_size = -1
	crash_sequence.start()
	_start_engine_audio()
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
	var target: Vector3 = subject.global_position
	var desired_position: Vector3 = target + Vector3(13.0, 9.5, 15.0)
	camera.global_position = _camera_base_transform.origin.lerp(desired_position, 0.08)
	camera.look_at(target + Vector3(0.0, 0.6, 0.0), Vector3.UP)
	_store_camera_base_transform()


## Place the camera in a fixed overview of the final vehicle arrangement.
func _place_inspection_camera() -> void:
	var subject: Node3D = crash_sequence.subject_vehicle
	if subject == null:
		return
	var focus: Vector3 = subject.global_position + Vector3(0.0, 0.6, 0.0)
	camera.global_position = focus + Vector3(13.0, 9.5, 15.0)
	camera.look_at(focus, Vector3.UP)
	_store_camera_base_transform()


func _configure_camera() -> void:
	camera.position = Vector3(21.0, 13.5, -25.0)
	camera.look_at(Vector3(2.0, 0.6, -18.0), Vector3.UP)
	_store_camera_base_transform()


func _store_camera_base_transform() -> void:
	_camera_base_transform = camera.global_transform
	if _screen_effects != null:
		_screen_effects.set_camera_base_transform(_camera_base_transform)


func _on_phase_changed(_phase_name: String, phase_index: int) -> void:
	_update_labels()
	var subject_position: Vector3 = crash_sequence.subject_vehicle.global_position \
		if crash_sequence.subject_vehicle != null else global_position
	match phase_index:
		CrashSequence.PHASE_IMPACT:
			SoundEffects.play_sound("crash_impact", subject_position, 0.0, 0.84)
			if _screen_effects != null:
				_screen_effects.trigger_wobble(0.72, 0.95)


func _on_vehicle_contact(contact_id: String, _sequence_time: float, _world_position: Vector3) -> void:
	_crash_impact_count += 1
	if _screen_effects != null:
		var impact_intensity: float = minf(0.42 + float(_crash_impact_count) * 0.15, 1.1)
		_screen_effects.trigger_shake(impact_intensity, 0.52)
		_screen_effects.trigger_wobble(minf(0.4 + float(_crash_impact_count) * 0.14, 0.95), 0.8)
	match contact_id:
		"subject_hanlon":
			SoundEffects.play_sound(
				"crash_impact", crash_sequence.subject_vehicle.global_position, -2.0
			)
			SoundEffects.play_sound(
				"crash_impact", crash_sequence.hanlon_mireles_car.global_position, -6.0, 0.88
			)
		"subject_manauzzi":
			SoundEffects.play_sound(
				"crash_impact", crash_sequence.subject_vehicle.global_position, -1.0, 0.92
			)
			SoundEffects.play_sound(
				"crash_impact", crash_sequence.manauzzi_car.global_position, -4.0, 1.08
			)


func _on_sequence_finished() -> void:
	SoundEffects.stop_loop(_engine_audio_player)
	_engine_audio_player = null
	_stop_street_ambience()
	_spawn_historical_actors()
	if _selected_actor != null:
		_set_run_mode(RunMode.CHOOSING)
		_inspect_mode = true
		_place_inspection_camera()
		SimulationManager.active_timeline = null
		SimulationManager.reset()
		_run_mode_panel.visible = true
		_rendered_log_size = -1
	_update_labels()


func _start_engine_audio() -> void:
	SoundEffects.stop_loop(_engine_audio_player)
	var engine_position: Vector3 = crash_sequence.subject_vehicle.global_position \
		if crash_sequence.subject_vehicle != null else global_position
	_engine_audio_player = SoundEffects.play_loop("engine_idle", engine_position, -10.0)


func _set_run_mode(mode: RunMode) -> void:
	_run_mode = mode
	if mode == RunMode.CRASH:
		if _street_ambience_player == null or not is_instance_valid(_street_ambience_player):
			_start_street_ambience()
	else:
		_stop_street_ambience()


func _start_street_ambience() -> void:
	SoundEffects.stop_loop(_street_ambience_player)
	_street_ambience_player = SoundEffects.play_loop(
		"street_ambience", Vector3(0.0, 0.0, -18.0), -23.0
	)


func _stop_street_ambience() -> void:
	SoundEffects.stop_loop(_street_ambience_player)
	_street_ambience_player = null


func _start_baseline_replay() -> void:
	if _selected_actor == null:
		return
	_tactical_showcase.clear_scene_objects()
	_hide_debrief()
	if _divergence_hud != null:
		_divergence_hud.clear_notifications()
	_tactical_status_label.visible = false
	_tactical_log_label.visible = false
	_crosshair_label.visible = false
	_run_mode_panel.visible = false
	_first_person.set_active(false)
	_first_person.set_mouse_captured(false)
	_player_active = false
	_overview_mode = false
	_inspect_mode = true
	_set_run_mode(RunMode.BASELINE)
	var timeline: TimelineData = load(HISTORICAL_TIMELINE_PATH) as TimelineData
	if timeline == null:
		push_error("CrashScene could not load the historical timeline at '%s'." % HISTORICAL_TIMELINE_PATH)
		return
	SimulationManager.start_baseline_replay(timeline)
	HistoricalSpawnSystem.add_actor_visual(_selected_actor)
	_place_inspection_camera()
	SimulationManager.play()
	_rendered_log_size = -1
	_update_labels()


func _on_baseline_replay_completed() -> void:
	if _run_mode == RunMode.BASELINE:
		_update_labels()


func _start_tactical_run() -> void:
	if _selected_actor == null:
		return
	_run_mode_panel.visible = false
	_hide_debrief()
	if _divergence_hud != null:
		_divergence_hud.clear_notifications()
	_set_run_mode(RunMode.TACTICAL)
	_inspect_mode = false
	_overview_mode = false
	HistoricalSpawnSystem.remove_actor_visual(_selected_actor)
	SimulationManager.active_timeline = null
	SimulationManager.reset()
	_rendered_log_size = -1
	var actors: Array[Actor] = _get_scene_actors()
	HistoricalSpawnSystem.restore_gunfight_opening_spawns(actors, crash_sequence)
	if not _tactical_showcase.start(self, actors, _selected_actor):
		push_error("Tactical showcase needs a selected actor and an opposing target.")
		SimulationManager.active_timeline = null
		SimulationManager.reset()
		_set_run_mode(RunMode.CHOOSING)
		_inspect_mode = true
		_run_mode_panel.visible = true
		return
	_first_person.configure(_selected_actor, camera, _get_selected_camera_height())
	_tactical_showcase.configure_player(_first_person)
	_tactical_showcase.configure_camera(camera)
	_first_person.set_active(true)
	_first_person.look_at_world_position(_tactical_showcase.target_actor.global_position + Vector3.UP * 0.85)
	_first_person.set_mouse_captured(true)
	_player_active = true
	_screen_effects.trigger_shake(0.76, 0.32)
	_screen_effects.trigger_wobble(0.72, 0.85)
	_tactical_status_label.visible = true
	_tactical_log_label.visible = true
	_crosshair_label.visible = true
	_update_labels()


func _start_historical_scenario() -> void:
	if _selected_actor == null:
		return
	_run_mode_panel.visible = false
	_hide_debrief()
	if _divergence_hud != null:
		_divergence_hud.clear_notifications()
	_set_run_mode(RunMode.HISTORICAL_SCENARIO)
	_inspect_mode = false
	_overview_mode = false
	HistoricalSpawnSystem.remove_actor_visual(_selected_actor)
	SimulationManager.active_timeline = null
	SimulationManager.reset()
	_rendered_log_size = -1
	var actors: Array[Actor] = _get_scene_actors()
	HistoricalSpawnSystem.restore_gunfight_opening_spawns(actors, crash_sequence)
	if not _tactical_showcase.start(self, actors, _selected_actor, true):
		push_error("Historical scenario needs a selected actor and a source timeline.")
		_set_run_mode(RunMode.CHOOSING)
		_inspect_mode = true
		_run_mode_panel.visible = true
		return
	_first_person.configure(_selected_actor, camera, _get_selected_camera_height())
	_tactical_showcase.configure_player(_first_person)
	_tactical_showcase.configure_camera(camera)
	_first_person.set_active(true)
	_first_person.look_at_world_position(_tactical_showcase.target_actor.global_position + Vector3.UP * 0.85)
	_first_person.set_mouse_captured(true)
	_player_active = true
	_screen_effects.trigger_shake(0.76, 0.32)
	_screen_effects.trigger_wobble(0.72, 0.85)
	_tactical_status_label.visible = true
	_tactical_log_label.visible = true
	_crosshair_label.visible = true
	_update_labels()


func _on_fire_requested() -> void:
	if (_run_mode != RunMode.TACTICAL and _run_mode != RunMode.HISTORICAL_SCENARIO) \
			or _overview_mode:
		return
	_tactical_showcase.fire(camera)


func _on_actor_moved(position: Vector3) -> void:
	if _run_mode == RunMode.TACTICAL or _run_mode == RunMode.HISTORICAL_SCENARIO:
		_tactical_showcase.record_movement(position)


func _on_player_wounded(damage: float, _hit_location: String) -> void:
	if _screen_effects != null:
		_screen_effects.trigger_wound(damage)


func _get_scene_actors() -> Array[Actor]:
	var actors: Array[Actor] = []
	for child: Node in get_children():
		if child is Actor:
			actors.append(child as Actor)
	return actors


func _get_selected_camera_height() -> float:
	if _selected_spawn != null and _selected_spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
		return Actor.SEATED_EYE_HEIGHT
	return 1.62


func _build_run_mode_panel() -> void:
	_run_mode_panel = PanelContainer.new()
	_run_mode_panel.name = "RunModePanel"
	_run_mode_panel.set_anchors_preset(Control.PRESET_CENTER)
	_run_mode_panel.offset_left = -370.0
	_run_mode_panel.offset_top = 110.0
	_run_mode_panel.offset_right = 370.0
	_run_mode_panel.offset_bottom = 190.0
	_run_mode_panel.visible = false
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.075, 0.087, 0.94)
	panel_style.border_color = Color(0.35, 0.42, 0.42)
	panel_style.set_border_width_all(1)
	panel_style.set_content_margin_all(10.0)
	_run_mode_panel.add_theme_stylebox_override("panel", panel_style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_run_mode_panel.add_child(row)
	var baseline_button: Button = Button.new()
	baseline_button.text = "Replay Baseline"
	baseline_button.custom_minimum_size = Vector2(210.0, 56.0)
	baseline_button.pressed.connect(_start_baseline_replay)
	row.add_child(baseline_button)
	var tactical_button: Button = Button.new()
	tactical_button.text = "Try Tactical Run"
	tactical_button.custom_minimum_size = Vector2(210.0, 56.0)
	tactical_button.pressed.connect(_start_tactical_run)
	row.add_child(tactical_button)
	var historical_button: Button = Button.new()
	historical_button.text = "Historical Scenario"
	historical_button.custom_minimum_size = Vector2(210.0, 56.0)
	historical_button.pressed.connect(_start_historical_scenario)
	row.add_child(historical_button)
	$CanvasLayer.add_child(_run_mode_panel)


func _build_tactical_hud() -> void:
	_tactical_status_label = Label.new()
	_tactical_status_label.name = "TacticalStatusLabel"
	_tactical_status_label.position = Vector2(24.0, 340.0)
	_tactical_status_label.size = Vector2(900.0, 28.0)
	_tactical_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.50))
	_tactical_status_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 1.0))
	_tactical_status_label.add_theme_constant_override("outline_size", 6)
	_tactical_status_label.add_theme_font_size_override("font_size", 16)
	_tactical_status_label.visible = false
	$CanvasLayer.add_child(_tactical_status_label)

	_tactical_log_label = Label.new()
	_tactical_log_label.name = "TacticalInterventionLog"
	_tactical_log_label.position = Vector2(24.0, 374.0)
	_tactical_log_label.size = Vector2(1100.0, 150.0)
	_tactical_log_label.add_theme_color_override("font_color", Color(0.84, 0.88, 0.86, 1.0))
	_tactical_log_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 1.0))
	_tactical_log_label.add_theme_constant_override("outline_size", 5)
	_tactical_log_label.add_theme_font_size_override("font_size", 12)
	_tactical_log_label.visible = false
	$CanvasLayer.add_child(_tactical_log_label)

	_crosshair_label = Label.new()
	_crosshair_label.name = "TacticalCrosshair"
	_crosshair_label.text = "+"
	_crosshair_label.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_label.offset_left = -8.0
	_crosshair_label.offset_top = -13.0
	_crosshair_label.offset_right = 8.0
	_crosshair_label.offset_bottom = 13.0
	_crosshair_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crosshair_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78, 1.0))
	_crosshair_label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 1.0))
	_crosshair_label.add_theme_constant_override("outline_size", 4)
	_crosshair_label.visible = false
	$CanvasLayer.add_child(_crosshair_label)


func _build_divergence_hud() -> void:
	_divergence_hud = DIVERGENCE_HUD_SCRIPT.new()
	_divergence_hud.name = "DivergenceHUD"
	add_child(_divergence_hud)


func _build_debrief_screen() -> void:
	_debrief_screen = DEBRIEF_SCREEN_SCENE.instantiate() as Control
	_debrief_screen.name = "DebriefScreen"
	_debrief_screen.visible = false
	_debrief_screen.restart_requested.connect(_restart_from_debrief)
	_debrief_screen.return_to_menu_requested.connect(_return_to_main_menu)
	$CanvasLayer.add_child(_debrief_screen)


func _on_historical_divergence_detected(timestamp_seconds: float, title: String, detail: String) -> void:
	if _divergence_hud == null:
		return
	_divergence_hud.show_divergence(timestamp_seconds, title, detail)


func _on_tactical_run_finished(report: Dictionary) -> void:
	if _debrief_screen == null:
		return
	_player_active = false
	_overview_mode = false
	_first_person.set_active(false)
	_first_person.set_mouse_captured(false)
	_tactical_status_label.visible = false
	_tactical_log_label.visible = false
	_crosshair_label.visible = false
	_debrief_screen.present_report(report)
	_debrief_screen.visible = true
	(_debrief_screen.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Buttons/RestartButton") as Button).grab_focus()


func _restart_from_debrief() -> void:
	_hide_debrief()
	match _run_mode:
		RunMode.TACTICAL:
			_start_tactical_run()
		RunMode.HISTORICAL_SCENARIO:
			_start_historical_scenario()
		RunMode.BASELINE:
			_start_baseline_replay()
		_:
			_restart()


func _return_to_main_menu() -> void:
	GameSession.clear_selected_role()
	var change_error: Error = get_tree().change_scene_to_file(TITLE_MENU_SCENE_PATH)
	if change_error != OK:
		push_error("CrashScene could not return to the title menu.")


func _hide_debrief() -> void:
	if _debrief_screen != null:
		_debrief_screen.visible = false


func _render_tactical_hud() -> void:
	if _tactical_status_label == null or _tactical_showcase == null:
		return
	if _run_mode != RunMode.TACTICAL and _run_mode != RunMode.HISTORICAL_SCENARIO:
		return
	var status_text: String = _tactical_showcase.get_status_text()
	if _run_mode == RunMode.HISTORICAL_SCENARIO:
		status_text += "  |  %s" % _tactical_showcase.get_historical_status_text()
	_tactical_status_label.text = status_text
	_tactical_log_label.text = _tactical_showcase.get_log_text()
	_crosshair_label.visible = not _overview_mode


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

	_first_person.configure(_selected_actor, camera, _get_selected_camera_height())
	_first_person.set_active(false)
	_first_person.set_mouse_captured(false)
	_player_active = false
	_overview_mode = false
	_inspect_mode = true


func _update_labels() -> void:
	if crash_sequence == null:
		return

	var selected_role: SceneOccupant = GameSession.get_selected_role()
	if selected_role == null:
		perspective_label.text = "No character selected"
	else:
		perspective_label.text = "Selected character: %s" % selected_role.display_name

	if not crash_sequence.is_finished():
		var beat: CrashChoreography.Beat = crash_sequence.get_current_beat()
		status_label.text = "%s  |  Press R to replay  |  Press C for camera toggle" % crash_sequence.get_phase_name()
		if beat != null and not beat.source.is_empty():
			source_label.text = "%s: %s" % [beat.source, beat.description]
		help_label.text = "Press C to toggle camera  |  Press R to replay  |  %s" % COORDINATE_NOTE
		return

	match _run_mode:
		RunMode.CHOOSING:
			status_label.text = "Crash settled  |  Choose a run mode"
			source_label.text = _selected_spawn_summary()
			help_label.text = "Choose Replay Baseline for the source-labeled timeline, Historical Scenario for evidence-guided play, or Try Tactical Run for free combat. B = baseline  |  H = historical scenario  |  T = tactical  |  R = restart"
		RunMode.BASELINE:
			if SimulationManager.baseline_replay_complete:
				status_label.text = "BASELINE REPLAY COMPLETE  |  SOURCED HISTORICAL OUTCOMES IMPOSED"
				source_label.text = "SOURCED END-STATE IMPOSITION — not simulated fire. Source: %s (%s). %s" % [
					AfterActionReport.HISTORICAL_OUTCOME_SOURCE_ACCOUNT,
					AfterActionReport.HISTORICAL_OUTCOME_SOURCE_REFERENCE,
					SOURCE_NOTE,
				]
				help_label.text = "R replay baseline  |  T try a tactical run  |  C inspect camera  |  %s" % COORDINATE_NOTE
			else:
				status_label.text = "HISTORICAL BASELINE REPLAY  |  T tactical run  |  R replay baseline"
				source_label.text = "Source-labeled relative gunfight timeline. Outcomes and placements retain their documented uncertainty. %s" % SOURCE_NOTE
				help_label.text = "Overview camera  |  T try a tactical run  |  R replay this baseline  |  C inspect camera  |  %s" % COORDINATE_NOTE
		RunMode.TACTICAL:
			status_label.text = "MODELED TACTICAL RUN"
			if _tactical_showcase.is_manauzzi_slice():
				source_label.text = _tactical_showcase.get_briefing_text()
				help_label.text = "WASD move  |  Shift sprint  |  Ctrl crouch/duck  |  Q/E lean  |  Mouse look  |  B baseline  |  T restart  |  C overview  |  Esc release mouse"
			else:
				source_label.text = "MODELED TACTICAL BRANCH — not a historical replay. Matix drives; Platt's passenger-side exit is CORROBORATED, while the Cutlass roof/hood traversal is MODELED."
				help_label.text = "WASD move  |  Shift sprint  |  Ctrl crouch  |  Q/E lean  |  F vault hood  |  Mouse look  |  Left click fire  |  R reload  |  B baseline  |  T restart  |  C overview  |  Esc release mouse"
		RunMode.HISTORICAL_SCENARIO:
			status_label.text = "HISTORICAL SCENARIO — EVIDENCE-GUIDED COUNTERFACTUAL"
			if _tactical_showcase.is_manauzzi_slice():
				source_label.text = _tactical_showcase.get_briefing_text()
				help_label.text = "WASD move  |  Shift sprint  |  Ctrl crouch/duck  |  Q/E lean  |  Mouse look  |  B baseline  |  H restart historical scenario  |  C overview  |  Esc release mouse"
			else:
				source_label.text = "Source-labeled historical beats guide non-player actors. Your actions may diverge; the run records those divergences separately from the factual baseline."
				help_label.text = "WASD move  |  Shift sprint  |  Ctrl crouch  |  Q/E lean  |  Mouse look  |  Left click fire  |  R reload  |  B baseline  |  H restart historical scenario  |  C overview  |  Esc release mouse"
		_:
			status_label.text = "Crash settled  |  Press R to replay  |  Press C for camera toggle"
			source_label.text = "Blockout reconstruction - not a photographic reconstruction. %s" % SOURCE_NOTE
			help_label.text = "Phase timing is relative. The FBI report places the stop near 9:32 a.m.; the April 20 Miami Herald reconstruction places it near 9:19 a.m. An April 12 Herald report places gunfire near 9:35 a.m."


func _selected_spawn_summary() -> String:
	if _selected_spawn == null:
		return "Selected participant spawn unavailable. %s" % SOURCE_NOTE
	var spawn_note: String = _selected_spawn.note
	if spawn_note.is_empty():
		spawn_note = "Placement is approximate."
	return "%s: %s. %s %s" % [
		_selected_spawn.source,
		_selected_spawn.cover_label,
		spawn_note,
		SOURCE_NOTE,
	]
