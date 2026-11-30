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
	_verify_move_interpolation_and_seek(manager, timeline, actors_by_id)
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
	_verify_injury_during_movement(actors_by_id["richard_manauzzi"] as Actor)


func _verify_move_interpolation_and_seek(manager: Node, timeline: TimelineData, actors_by_id: Dictionary) -> void:
	var mover_id: String = "richard_manauzzi"
	var move_time: float = -1.0
	for event: TimelineEvent in timeline.events:
		if event.actor_id == mover_id and event.event_type == TimelineEvent.EventType.MOVE_TO:
			move_time = event.timestamp_seconds
			break
	_check(move_time >= 0.0, "wounded mover has a MOVE_TO event to sample")
	if move_time < 0.0:
		return
	manager.reset(timeline)
	manager.play()
	manager.advance(move_time)
	var mover: Actor = actors_by_id[mover_id]
	var duration: float = mover.move_duration
	_check(duration > 0.0, "wounded mover is still travelling after its MOVE_TO event")
	if duration <= 0.0:
		return
	var midpoint_delta: float = duration * 0.5
	manager.advance(midpoint_delta)
	var expected_position: Vector3 = mover.move_start_position.lerp(mover.move_target_position, 0.5)
	_check(mover.global_position.distance_to(expected_position) <= 0.01, "wounded mover reaches the interpolated halfway position")
	_check(mover.global_position.distance_to(mover.move_target_position) > 0.1, "wounded mover has not teleported to its destination at halfway")
	var midpoint_time: float = move_time + midpoint_delta
	manager.seek_to(midpoint_time)
	_check(mover.move_duration > 0.0, "seeking mid-move preserves an active movement")
	_check(mover.global_position.distance_to(expected_position) <= 0.01, "seeking mid-move restores the interpolated position")
	manager.play()
	while manager.current_time < 30.0:
		manager.advance(minf(0.5, 30.0 - manager.current_time))
	var playback_bleed_timer: float = mover.bleed_timer
	manager.seek_to(30.0)
	var seek_bleed_timer: float = mover.bleed_timer
	_check(is_equal_approx(playback_bleed_timer, seek_bleed_timer), "wounded mover bleeding matches between playback and seek at 30 seconds")
	_check(is_equal_approx(seek_bleed_timer, 585.0), "wounded mover bleeds continuously while travelling")


func _verify_injury_during_movement(mover: Actor) -> void:
	if mover == null:
		_check(false, "injury-during-movement actor is available")
		return
	var origin: Vector3 = Vector3.ZERO
	var wounded_target: Vector3 = Vector3(10.0, 0.0, 0.0)
	mover.global_position = origin
	mover.current_health = 100.0
	mover.bleed_timer = 0.0
	mover.set_actor_state(Actor.ActorState.IDLE)
	mover.move_to(wounded_target)
	var wounded_move_duration: float = mover.move_duration
	mover.set_actor_state(Actor.ActorState.WOUNDED)
	mover.bleed_timer = 600.0
	mover.advance_simulation(wounded_move_duration)
	_check(mover.current_state == Actor.ActorState.WOUNDED, "wounded state survives movement arrival")
	_check(mover.global_position.distance_to(wounded_target) <= 0.01, "wounded actor reaches its movement target")
	_check(is_equal_approx(mover.bleed_timer, 600.0 - wounded_move_duration), "bleeding advances during movement")
	mover.global_position = origin
	mover.set_actor_state(Actor.ActorState.IDLE)
	mover.move_to(wounded_target)
	mover.set_actor_state(Actor.ActorState.DEAD)
	var state_death_position: Vector3 = mover.global_position
	mover.advance_simulation(5.0)
	_check(mover.current_state == Actor.ActorState.DEAD, "DEAD state change during movement remains terminal")
	_check(mover.move_duration == 0.0, "DEAD state change cancels movement")
	_check(mover.global_position == state_death_position, "state-changed dead actor remains at the stopped position")
	mover.global_position = origin
	mover.current_health = 100.0
	mover.set_actor_state(Actor.ActorState.IDLE)
	mover.move_to(wounded_target)
	mover.take_damage(1000.0, "torso")
	var death_position: Vector3 = mover.global_position
	mover.advance_simulation(5.0)
	_check(mover.current_state == Actor.ActorState.DEAD, "fatal damage during movement preserves DEAD state")
	_check(mover.move_duration == 0.0, "fatal damage cancels movement")
	_check(mover.global_position == death_position, "dead actor remains at the stopped position")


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
