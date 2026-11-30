extends Node

## Headless verification for the converted Miami timeline.
## Run with:
##   & "E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://scenes/historical_timeline_verifier.tscn

const HISTORICAL_TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"
const BAD_RESULTS: Array[String] = [
	"UNKNOWN_ACTOR", "UNKNOWN_TARGET", "INVALID_POSITION", "INVALID_STATE",
	"WEAPON_UNAVAILABLE", "UNSUPPORTED_EVENT", "MOVE_SKIPPED", "RELOAD_SKIPPED",
	"NO_SHOT", "SKIPPED_NULL", "INVALID",
]

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager: Node = get_node_or_null("/root/SimulationManager")
	_check(manager != null, "SimulationManager autoload is available")
	if manager == null:
		_finish()
		return
	var timeline: TimelineData = load(HISTORICAL_TIMELINE_PATH) as TimelineData
	_check(timeline != null, "historical timeline loads")
	if timeline == null:
		_finish()
		return
	_validate_event_data(timeline)
	_simulate_full_timeline(manager, timeline)
	_finish()


func _validate_event_data(timeline: TimelineData) -> void:
	var has_move: bool = false
	var has_state: bool = false
	var has_weapon: bool = false
	var has_fire: bool = false
	for event: TimelineEvent in timeline.events:
		if event.event_id.is_empty():
			_check(false, "every event has an id")
		if ActorProfileRegistry.get_profile(event.actor_id) == null:
			_check(false, "%s references a known actor '%s'" % [event.event_id, event.actor_id])
		if not event.target_actor_id.is_empty():
			if ActorProfileRegistry.get_profile(event.target_actor_id) == null:
				_check(false, "%s references a known target '%s'" % [event.event_id, event.target_actor_id])
		match event.event_type:
			TimelineEvent.EventType.MOVE_TO:
				has_move = true
				if not (event.parameters.get("position") is Vector3):
					_check(false, "%s carries a Vector3 position" % event.event_id)
			TimelineEvent.EventType.STATE_CHANGE:
				has_state = true
				var state_name: String = str(event.parameters.get("state", "")).to_upper()
				if state_name not in ["IDLE", "MOVING", "FIRING", "RELOADING", "WOUNDED", "INCAPACITATED", "DEAD"]:
					_check(false, "%s names a recognized state" % event.event_id)
				if state_name == "WOUNDED":
					var bleed_value: Variant = event.parameters.get("bleed_timer", null)
					if not (bleed_value is float) or not (bleed_value > 0.0):
						_check(false, "%s wounds carry a positive numeric bleed_timer" % event.event_id)
			TimelineEvent.EventType.WEAPON_TRANSITION:
				has_weapon = true
				var weapon_slot: String = str(event.parameters.get("weapon_slot", "")).to_lower()
				if weapon_slot not in ["starting", "primary", "backup", "secondary"]:
					_check(false, "%s names a recognized weapon slot" % event.event_id)
			TimelineEvent.EventType.FIRE_WEAPON:
				has_fire = true
				_check(false, "%s must stay unbuilt until ballistics are source-governed" % event.event_id)
	_check(has_move, "timeline carries at least one MOVE_TO")
	_check(has_state, "timeline carries at least one STATE_CHANGE")
	_check(has_weapon, "timeline carries at least one WEAPON_TRANSITION")
	_check(not has_fire, "timeline carries no simulated fire events")


func _simulate_full_timeline(manager: Node, timeline: TimelineData) -> void:
	var actors_by_id: Dictionary = {}
	for occupant: SceneOccupant in CrashRoster.build_occupants():
		var actor: Actor = Actor.new()
		actor.name = "Actor_%s" % occupant.occupant_id
		actor.profile = ActorProfileRegistry.get_profile(occupant.occupant_id)
		add_child(actor)
		actors_by_id[occupant.occupant_id] = actor
	var move_targets: Dictionary = {}
	for event: TimelineEvent in timeline.events:
		if event.event_type != TimelineEvent.EventType.MOVE_TO:
			continue
		move_targets[event.actor_id] = event.parameters["position"] as Vector3
	_check(move_targets.size() > 0, "timeline carries MOVE_TO events to verify")
	manager.reset(timeline)
	manager.play()
	while manager.is_playing:
		manager.advance(0.5)
	_check(is_equal_approx(manager.current_time, timeline.duration_seconds), "full timeline reaches its declared duration")
	_check(manager.event_log.size() == timeline.events.size(), "every event is logged exactly once")
	var bad_results: Array[String] = []
	for entry: TimelineEventLogEntry in manager.event_log:
		if entry.result in BAD_RESULTS:
			bad_results.append("%s -> %s" % [entry.event_id, entry.result])
	_check(bad_results.is_empty(), "every executable event succeeds: %s" % [", ".join(bad_results)])
	for mover_id in move_targets:
		var mover: Actor = actors_by_id[mover_id]
		var target: Vector3 = move_targets[mover_id]
		var gap: float = mover.global_position.distance_to(target)
		_check(gap <= 0.1, "%s reaches its MOVE_TO target within 0.1 m (gap %.3f m)" % [mover_id, gap])
		_check(mover.current_state != Actor.ActorState.MOVING, "%s is no longer MOVING after the run" % mover_id)


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


func _finish() -> void:
	if _failures.is_empty():
		print("VERIFY: PASS - the Miami timeline data is executable and every event resolves.")
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)
