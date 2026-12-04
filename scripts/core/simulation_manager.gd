extends Node

signal baseline_replay_completed

@export var active_timeline: TimelineData
@export var simulation_seed: int = 1986

var current_time: float = 0.0
var is_playing: bool = false
var playback_speed: float = 1.0
var event_log: Array[TimelineEventLogEntry] = []
var baseline_replay_complete: bool = false

var _event_cursor: int = 0
var _ordered_events: Array[TimelineEvent] = []
var _actor_snapshots: Dictionary = {}
var _last_timeline: TimelineData = null
var _movement_only_replay: bool = false
var _movement_excluded_actor_id: String = ""
var _baseline_replay_enabled: bool = false


func reset(
		timeline: TimelineData = null,
		movement_only: bool = false,
		excluded_actor_id: String = ""
) -> void:
	_reset(timeline, movement_only, excluded_actor_id, false)


func start_baseline_replay(timeline: TimelineData) -> void:
	_reset(timeline, false, "", true)


func _reset(
		timeline: TimelineData,
		movement_only: bool,
		excluded_actor_id: String,
		baseline_replay: bool
) -> void:
	is_playing = false
	current_time = 0.0
	playback_speed = 1.0
	_baseline_replay_enabled = baseline_replay
	baseline_replay_complete = false
	_movement_only_replay = movement_only
	_movement_excluded_actor_id = excluded_actor_id if movement_only else ""
	if timeline != null:
		active_timeline = timeline
	_last_timeline = active_timeline
	event_log.clear()
	_event_cursor = 0
	_refresh_event_order()
	_reset_random_generators()
	_capture_actor_states(false)
	_restore_actor_states()
	_set_actors_clock_controlled(true)
	_execute_ready_events()


func _physics_process(delta: float) -> void:
	if active_timeline != _last_timeline:
		reset(active_timeline)
	if not is_playing or active_timeline == null:
		return
	advance(delta)


func advance(delta: float) -> void:
	if not is_playing or active_timeline == null:
		return
	var simulation_delta: float = maxf(delta, 0.0) * playback_speed
	if simulation_delta <= 0.0:
		return
	_advance_simulation_time(simulation_delta)


func play() -> void:
	if active_timeline == null or current_time >= _get_timeline_end_time():
		is_playing = false
		return
	is_playing = true


func play_from_next_event() -> void:
	if active_timeline == null:
		push_warning("Timeline playback requires an active timeline.")
		return
	if _event_cursor < _ordered_events.size():
		var next_event_time: float = maxf(_ordered_events[_event_cursor].timestamp_seconds, current_time)
		_advance_simulation_time(next_event_time - current_time)
	play()


func pause() -> void:
	is_playing = false


func set_speed(multiplier: float) -> void:
	playback_speed = maxf(multiplier, 0.0)


func seek_to(time: float) -> bool:
	if active_timeline == null:
		push_warning("Timeline seek requires an active timeline.")
		return false
	if time < 0.0:
		push_warning("Timeline seek target cannot be negative.")
		return false
	push_warning("Timeline seek reconstructs timeline state by replaying from zero; frame-level physics and AI are not reconstructed.")
	_reset(active_timeline, false, "", _baseline_replay_enabled)
	_advance_simulation_time(time)
	is_playing = false
	return true


func execute_event(event: TimelineEvent) -> String:
	if event == null:
		return "SKIPPED_NULL"
	if event.event_type == TimelineEvent.EventType.ANNOTATION:
		return "ANNOTATION"

	var actor: Actor = _find_actor_by_id(event.actor_id)
	if actor == null:
		push_warning("Timeline event references unknown actor '%s'." % event.actor_id)
		return "UNKNOWN_ACTOR"

	match event.event_type:
		TimelineEvent.EventType.FIRE_WEAPON:
			var target_actor: Actor = _find_actor_by_id(event.target_actor_id)
			if target_actor == null:
				push_warning("Timeline event references unknown target actor '%s'." % event.target_actor_id)
				return "UNKNOWN_TARGET"
			var ammunition_before: int = actor.current_ammo
			actor.fire_weapon(target_actor)
			return "FIRED" if actor.current_ammo < ammunition_before else "NO_SHOT"
		TimelineEvent.EventType.MOVE_TO:
			var destination: Variant = event.parameters.get("position")
			if destination is Vector3:
				var waypoint_values: Variant = event.parameters.get("waypoints", [])
				if not (waypoint_values is Array):
					push_warning("MOVE_TO event '%s' has invalid 'waypoints'; expected an Array of Vector3 points." % event.event_id)
					return "INVALID_PATH"
				var waypoints: Array[Vector3] = []
				for waypoint: Variant in waypoint_values:
					if not (waypoint is Vector3):
						push_warning("MOVE_TO event '%s' has invalid 'waypoints'; every point must be a Vector3." % event.event_id)
						return "INVALID_PATH"
					waypoints.append(waypoint)
				var stand_after_waypoint: int = int(event.parameters.get("stand_after_waypoint", -1))
				if stand_after_waypoint < -1 or stand_after_waypoint >= waypoints.size():
					push_warning("MOVE_TO event '%s' has an invalid 'stand_after_waypoint'." % event.event_id)
					return "INVALID_PATH"
				var arrive_seated: bool = str(event.parameters.get("arrival_posture", "standing")).to_lower() == "seated"
				var face_travel_direction: bool = true
				if event.parameters.has("face_travel_direction"):
					var facing_value: Variant = event.parameters["face_travel_direction"]
					if not (facing_value is bool):
						push_warning("MOVE_TO event '%s' has an invalid 'face_travel_direction'." % event.event_id)
						return "INVALID_PATH"
					face_travel_direction = facing_value
				var movement_style: String = str(event.parameters.get("movement_style", "walk"))
				var movement_speed_multiplier: float = float(event.parameters.get("movement_speed_multiplier", 1.0))
				if not actor.move_along(
					destination,
					waypoints,
					stand_after_waypoint,
					arrive_seated,
					face_travel_direction,
					movement_style,
					movement_speed_multiplier
				):
					return "MOVE_SKIPPED"
				print("[T:%.2f] %s MOVE_TO -> %s via %d waypoint(s)." % [
					current_time,
					_actor_display_name(actor),
					destination,
					waypoints.size(),
				])
				return "MOVED"
			push_warning("MOVE_TO event requires a Vector3 'position' parameter.")
			return "INVALID_POSITION"
		TimelineEvent.EventType.RELOAD:
			if not actor.reload_weapon():
				return "RELOAD_SKIPPED"
			return "RELOADED"
		TimelineEvent.EventType.STATE_CHANGE:
			var state_value: Variant = event.parameters.get("state", "")
			if not _apply_state_change(actor, state_value):
				return "INVALID_STATE"
			_apply_state_parameters(actor, event.parameters)
			print("[T:%.2f] %s state -> %s." % [current_time, _actor_display_name(actor), str(state_value).to_upper()])
			return "STATE_CHANGED"
		TimelineEvent.EventType.WEAPON_TRANSITION:
			var weapon_slot: String = str(event.parameters.get("weapon_slot", "backup"))
			if actor.transition_weapon(weapon_slot):
				return "WEAPON_EQUIPPED"
			push_warning("WEAPON_TRANSITION could not equip slot '%s'." % weapon_slot)
			return "WEAPON_UNAVAILABLE"
	return "UNSUPPORTED_EVENT"


func _advance_simulation_time(simulation_delta: float) -> void:
	var target_time: float = current_time + simulation_delta
	target_time = minf(target_time, _get_timeline_end_time())
	while _event_cursor < _ordered_events.size():
		var event: TimelineEvent = _ordered_events[_event_cursor]
		var event_time: float = maxf(event.timestamp_seconds, current_time)
		if event_time > target_time:
			break
		if event_time > current_time:
			_advance_actors(event_time - current_time)
			current_time = event_time
		_execute_next_event()
	if target_time > current_time:
		_advance_actors(target_time - current_time)
		current_time = target_time
	if current_time >= _get_timeline_end_time():
		is_playing = false
		if _baseline_replay_enabled:
			_complete_baseline_replay()


func _complete_baseline_replay() -> void:
	if baseline_replay_complete:
		return
	_apply_baseline_historical_end_state()
	baseline_replay_complete = true
	baseline_replay_completed.emit()


func _apply_baseline_historical_end_state() -> void:
	# This is a sourced end-state imposition, not a ballistic simulation.
	var applied_count: int = 0
	for actor_id: String in AfterActionReport.HISTORICAL_INCIDENT_OUTCOMES:
		var outcome_value: Variant = AfterActionReport.HISTORICAL_INCIDENT_OUTCOMES[actor_id]
		if not (outcome_value is Dictionary):
			continue
		var outcome: Dictionary = outcome_value
		var status: String = str(outcome.get("status", ""))
		if not AfterActionReport.has_actor_state_for_historical_outcome(status):
			push_warning("Historical outcome '%s' for '%s' has no actor-state mapping." % [status, actor_id])
			continue
		var actor: Actor = _find_actor_by_id(actor_id)
		if actor == null:
			push_warning("Historical outcome references missing actor '%s'." % actor_id)
			continue
		actor.set_actor_state(AfterActionReport.actor_state_for_historical_outcome(status))
		applied_count += 1
	print("[T:%.2f] SOURCED BASELINE END-STATE IMPOSITION (not simulated fire): applied %d documented incident outcomes. Source: %s." % [
		current_time,
		applied_count,
		AfterActionReport.HISTORICAL_OUTCOME_SOURCE_ACCOUNT,
	])


func _get_timeline_end_time() -> float:
	if active_timeline.duration_seconds > 0.0:
		return active_timeline.duration_seconds
	if _ordered_events.is_empty():
		return 0.0
	return _ordered_events.back().timestamp_seconds


func _execute_ready_events() -> void:
	while _event_cursor < _ordered_events.size():
		var event: TimelineEvent = _ordered_events[_event_cursor]
		if event.timestamp_seconds > 0.0:
			break
		_execute_next_event()


func _execute_next_event() -> void:
	if _event_cursor >= _ordered_events.size():
		return
	var event: TimelineEvent = _ordered_events[_event_cursor]
	_event_cursor += 1
	var result: String = execute_event(event)
	var entry: TimelineEventLogEntry = TimelineEventLogEntry.new()
	entry.sequence_number = event_log.size() + 1
	entry.simulation_time = current_time
	entry.event_id = event.event_id
	entry.actor_id = event.actor_id
	entry.event_type = event.event_type
	entry.target_actor_id = event.target_actor_id
	entry.result = result
	entry.description = event.description
	entry.source_account = event.source_account
	entry.source_reference = event.source_reference
	entry.timestamp_confidence = event.timestamp_confidence
	entry.disputed = event.disputed
	event_log.append(entry)


func _refresh_event_order() -> void:
	_ordered_events.clear()
	if active_timeline == null:
		return
	var sorted_indices: Array[int] = []
	for event_index: int in range(active_timeline.events.size()):
		var event: TimelineEvent = active_timeline.events[event_index]
		if event == null:
			continue
		if _movement_only_replay and (
			event.event_type != TimelineEvent.EventType.MOVE_TO
			or event.actor_id == _movement_excluded_actor_id
		):
			continue
		if event.timestamp_seconds < 0.0:
			push_warning("Timeline event '%s' has a negative timestamp and was excluded." % event.event_id)
			continue
		if active_timeline.duration_seconds > 0.0 and event.timestamp_seconds > active_timeline.duration_seconds:
			push_warning("Timeline event '%s' is beyond the timeline duration and was excluded." % event.event_id)
			continue
		sorted_indices.append(event_index)
	sorted_indices.sort_custom(func(left_index: int, right_index: int) -> bool:
		var left_event: TimelineEvent = active_timeline.events[left_index]
		var right_event: TimelineEvent = active_timeline.events[right_index]
		if left_event.timestamp_seconds == right_event.timestamp_seconds:
			if left_event.sequence != right_event.sequence:
				return left_event.sequence < right_event.sequence
			return left_index < right_index
		return left_event.timestamp_seconds < right_event.timestamp_seconds
	)
	for event_index: int in sorted_indices:
		_ordered_events.append(active_timeline.events[event_index])


func _reset_random_generators() -> void:
	Actor.set_random_seed(simulation_seed)
	BallisticSolver.set_random_seed(simulation_seed)


func _capture_actor_states(overwrite_existing: bool = false) -> void:
	for actor: Actor in _find_all_actors():
		var actor_id: String = _actor_id(actor)
		var existing_value: Variant = _actor_snapshots.get(actor_id, {})
		var existing: Dictionary = existing_value if existing_value is Dictionary else {}
		if not overwrite_existing and not existing.is_empty() and int(existing.get("instance_id", 0)) == actor.get_instance_id():
			continue
		_actor_snapshots[actor_id] = {
			"instance_id": actor.get_instance_id(),
			"state": actor.capture_state_snapshot(),
		}


func _restore_actor_states() -> void:
	for actor: Actor in _find_all_actors():
		var actor_id: String = _actor_id(actor)
		var entry_value: Variant = _actor_snapshots.get(actor_id, {})
		var entry: Dictionary = entry_value if entry_value is Dictionary else {}
		if entry.is_empty() or int(entry.get("instance_id", 0)) != actor.get_instance_id():
			continue
		var state_value: Variant = entry.get("state", {})
		actor.restore_state_snapshot(state_value if state_value is Dictionary else {})


func _set_actors_clock_controlled(controlled: bool) -> void:
	for actor: Actor in _find_all_actors():
		actor.simulation_clock_controlled = controlled


func _advance_actors(delta: float) -> void:
	for actor: Actor in _find_all_actors():
		actor.advance_simulation(delta)


func _find_actor_by_id(actor_id: String) -> Actor:
	if actor_id.is_empty():
		return null
	return _find_actor_recursive(get_tree().root, actor_id)


func _find_all_actors() -> Array[Actor]:
	var actors: Array[Actor] = []
	_collect_actors(get_tree().root, actors)
	return actors


func _collect_actors(node: Node, actors: Array[Actor]) -> void:
	if node is Actor:
		actors.append(node as Actor)
	for child: Node in node.get_children():
		_collect_actors(child, actors)


func _find_actor_recursive(node: Node, actor_id: String) -> Actor:
	if node is Actor:
		var actor: Actor = node as Actor
		if _actor_id(actor) == actor_id:
			return actor
	for child: Node in node.get_children():
		var found_actor: Actor = _find_actor_recursive(child, actor_id)
		if found_actor != null:
			return found_actor
	return null


func _actor_id(actor: Actor) -> String:
	if actor == null:
		return ""
	if actor.profile != null and not actor.profile.actor_id.is_empty():
		return actor.profile.actor_id
	return actor.name


func _apply_state_parameters(actor: Actor, parameters: Dictionary) -> void:
	var bleed_value: Variant = parameters.get("bleed_timer", null)
	if bleed_value == null:
		return
	var bleed_seconds: float = float(bleed_value)
	if bleed_seconds <= 0.0:
		push_warning("STATE_CHANGE '%s' has a non-positive bleed_timer; the wound would bleed out immediately." % actor.name)
		return
	actor.bleed_timer = bleed_seconds


func _apply_state_change(actor: Actor, state_value: Variant) -> bool:
	var state_name: String = str(state_value).to_upper()
	match state_name:
		"0", "IDLE":
			actor.set_actor_state(Actor.ActorState.IDLE)
		"1", "MOVING":
			actor.set_actor_state(Actor.ActorState.MOVING)
		"2", "FIRING":
			actor.set_actor_state(Actor.ActorState.FIRING)
		"3", "RELOADING":
			actor.set_actor_state(Actor.ActorState.RELOADING)
		"4", "WOUNDED":
			actor.set_actor_state(Actor.ActorState.WOUNDED)
		"5", "INCAPACITATED":
			actor.set_actor_state(Actor.ActorState.INCAPACITATED)
		"6", "DEAD":
			actor.set_actor_state(Actor.ActorState.DEAD)
		_:
			push_warning("STATE_CHANGE has an invalid actor state '%s'." % state_name)
			return false
	return true


func _actor_display_name(actor: Actor) -> String:
	if actor.profile != null and not actor.profile.display_name.is_empty():
		return actor.profile.display_name
	return actor.name
