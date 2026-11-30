extends Node

## Deterministic verification harness for SimulationManager.
##
## Run with:
##   godot --headless --path . --script res://scripts/core/simulation_clock_verifier.gd

const TEST_TIMELINE_PATH: String = "res://data/timelines/test_timeline.tres"
const HISTORICAL_TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"

var _failures: Array[String] = []


func _ready() -> void:
	var manager: Node = get_node_or_null("/root/SimulationManager")
	_check(manager != null, "SimulationManager autoload is available")
	if manager == null:
		_finish()
		return
	var timeline: TimelineData = load(TEST_TIMELINE_PATH) as TimelineData
	_check(timeline != null, "test timeline loads")
	if timeline == null:
		_finish()
		return

	var actor: Actor = _create_actor("michael_platt", Vector3(0.0, 0.0, 0.0))
	var target: Actor = _create_actor("jerry_dove", Vector3(2.0, 0.0, 0.0))
	_check(actor != null and target != null, "test actors are created")
	if actor == null or target == null:
		_finish()
		return

	_test_timestamp_zero_and_large_step(manager, timeline, actor, target)
	_test_timeline_endpoints(manager)
	_test_skipped_action_results(manager, actor)
	_test_pause_and_speed(manager, timeline, actor, target)
	_test_reset_restores_actor_state(manager, timeline, actor, target)
	_test_equal_timestamp_order(manager, actor)
	_test_exactly_once(manager, timeline)
	_test_speed_independent_log(manager, timeline)
	_test_seek_replays_from_zero(manager, timeline, actor, target)
	_test_repeated_replay_determinism(manager, timeline, actor, target)
	_test_historical_timeline_metadata(manager)
	_finish()


func _test_timestamp_zero_and_large_step(manager: Node, timeline: TimelineData, actor: Actor, _target: Actor) -> void:
	manager.reset(timeline)
	_check(manager.event_log.size() == 1, "timestamp-zero event executes exactly once during reset")
	_check(manager.event_log[0].event_id == "test_state_change", "timestamp-zero event is logged first")
	manager.play()
	manager.advance(10.0)
	_check(manager.current_time == 2.0, "large timestep stops at the final event when duration is unset")
	_check(not manager.is_playing, "playback stops at the timeline endpoint")
	_check(manager.event_log.size() == 3, "large timestep crosses every intervening event")
	_check(manager.event_log[1].event_id == "test_move_to", "movement event is not skipped")
	_check(manager.event_log[2].event_id == "test_fire_weapon", "fire event is not skipped")
	_check(manager.event_log[1].simulation_time == 1.0, "event log preserves the event timestamp")
	_check(manager.event_log[2].simulation_time == 2.0, "event log preserves the later event timestamp")


func _test_timeline_endpoints(manager: Node) -> void:
	var timeline: TimelineData = TimelineData.new()
	timeline.duration_seconds = 3.0
	timeline.events = [_annotation_event("endpoint_event", 1.0, 1)]
	var wounded_actor: Actor = _create_actor("ronald_risner", Vector3(4.0, 0.0, 0.0))
	wounded_actor.current_state = Actor.ActorState.WOUNDED
	wounded_actor.bleed_timer = 2.5

	manager.reset(timeline)
	manager.play()
	while manager.is_playing:
		manager.advance(0.25)
	var small_step_end_time: float = manager.current_time
	var small_step_state: int = wounded_actor.current_state
	var small_step_bleed_timer: float = wounded_actor.bleed_timer
	_check(is_equal_approx(small_step_end_time, timeline.duration_seconds), "small steps advance past the final event to the declared duration")
	_check(small_step_state == Actor.ActorState.INCAPACITATED, "small steps advance the wound timer through the declared duration")

	manager.reset(timeline)
	manager.play()
	manager.advance(10.0)
	_check(is_equal_approx(manager.current_time, small_step_end_time), "large steps stop at the same declared endpoint")
	_check(wounded_actor.current_state == small_step_state, "large steps produce the same wound state as small steps")
	_check(is_equal_approx(wounded_actor.bleed_timer, small_step_bleed_timer), "large steps produce the same wound timer as small steps")

	manager.seek_to(timeline.duration_seconds)
	_check(is_equal_approx(manager.current_time, small_step_end_time), "seeking stops at the same declared endpoint")
	_check(wounded_actor.current_state == small_step_state, "seeking produces the same wound state as playback")
	_check(is_equal_approx(wounded_actor.bleed_timer, small_step_bleed_timer), "seeking produces the same wound timer as playback")

	var durationless_timeline: TimelineData = TimelineData.new()
	durationless_timeline.events = [_annotation_event("durationless_event", 1.0, 1)]
	manager.reset(durationless_timeline)
	manager.play()
	while manager.is_playing:
		manager.advance(0.25)
	var durationless_small_step_end: float = manager.current_time
	_check(is_equal_approx(durationless_small_step_end, 1.0), "small steps stop at the last event when duration is unset")
	manager.reset(durationless_timeline)
	manager.play()
	manager.advance(10.0)
	_check(is_equal_approx(manager.current_time, durationless_small_step_end), "large and small steps agree on durationless timeline endpoints")
	_check(not manager.is_playing, "durationless timeline playback stops consistently at its endpoint")


func _test_skipped_action_results(manager: Node, actor: Actor) -> void:
	var timeline: TimelineData = TimelineData.new()
	var move_event: TimelineEvent = TimelineEvent.new()
	move_event.event_id = "incapacitated_move"
	move_event.timestamp_seconds = 1.0
	move_event.actor_id = actor.profile.actor_id
	move_event.event_type = TimelineEvent.EventType.MOVE_TO
	move_event.parameters["position"] = Vector3(9.0, 0.0, 0.0)
	var reload_event: TimelineEvent = TimelineEvent.new()
	reload_event.event_id = "weaponless_reload"
	reload_event.timestamp_seconds = 2.0
	reload_event.actor_id = actor.profile.actor_id
	reload_event.event_type = TimelineEvent.EventType.RELOAD
	timeline.events = [move_event, reload_event]

	manager.reset(timeline)
	var initial_position: Vector3 = actor.global_position
	actor.current_state = Actor.ActorState.INCAPACITATED
	actor.current_weapon = null
	manager.play()
	manager.advance(2.0)
	_check(manager.event_log.size() == 2, "skipped movement and reload events are logged")
	if manager.event_log.size() == 2:
		_check(manager.event_log[0].result == "MOVE_SKIPPED", "incapacitated movement records a skipped result")
		_check(manager.event_log[1].result == "RELOAD_SKIPPED", "weaponless reload records a skipped result")
	_check(actor.global_position.is_equal_approx(initial_position), "skipped movement leaves the actor in place")


func _test_pause_and_speed(manager: Node, timeline: TimelineData, _actor: Actor, _target: Actor) -> void:
	manager.reset(timeline)
	manager.set_speed(2.0)
	manager.play()
	manager.advance(0.5)
	_check(is_equal_approx(manager.current_time, 1.0), "playback speed scales simulated time")
	manager.pause()
	manager.advance(10.0)
	_check(is_equal_approx(manager.current_time, 1.0), "pause freezes the simulation clock")
	_check(not manager.is_playing, "pause clears the playing flag")
	manager.set_speed(1.0)
	manager.play()
	manager.advance(0.5)
	_check(is_equal_approx(manager.current_time, 1.5), "resume continues from the frozen time")


func _test_reset_restores_actor_state(manager: Node, timeline: TimelineData, actor: Actor, target: Actor) -> void:
	manager.reset(timeline)
	var initial_position: Vector3 = actor.global_position
	var initial_health: float = actor.current_health
	var initial_ammo: int = actor.current_ammo
	manager.play()
	manager.advance(2.5)
	_check(actor.global_position != initial_position, "timeline mutation changes actor position")
	_check(target.current_health < 100.0, "timeline fire mutates target health")
	_check(actor.current_ammo < initial_ammo, "timeline fire mutates ammunition")
	manager.reset(timeline)
	_check(actor.global_position.is_equal_approx(initial_position), "reset restores actor position")
	_check(is_equal_approx(actor.current_health, initial_health), "reset restores actor health")
	_check(actor.current_ammo == initial_ammo, "reset restores actor ammunition")
	_check(target.current_health == 100.0, "reset restores the target health")
	_check(manager.event_log.size() == 1, "reset clears prior event log entries")


func _test_equal_timestamp_order(manager: Node, actor: Actor) -> void:
	var timeline: TimelineData = TimelineData.new()
	var first: TimelineEvent = _annotation_event("equal_first", 1.0, 1)
	var second: TimelineEvent = _annotation_event("equal_second", 1.0, 2)
	timeline.events = [second, first]
	manager.reset(timeline)
	manager.play()
	manager.advance(1.0)
	_check(manager.event_log.size() == 2, "equal-timestamp events both execute")
	_check(manager.event_log[0].event_id == "equal_first", "equal-timestamp events use stable sequence order")
	_check(manager.event_log[1].event_id == "equal_second", "equal-timestamp event order is complete")
	_check(actor.simulation_clock_controlled, "actor clocks are controlled by the simulation manager")


func _test_exactly_once(manager: Node, timeline: TimelineData) -> void:
	manager.reset(timeline)
	manager.play()
	manager.advance(3.0)
	manager.advance(3.0)
	manager.advance(3.0)
	_check(manager.event_log.size() == 3, "events execute exactly once across repeated advances")
	var ids: Array[String] = []
	for entry: TimelineEventLogEntry in manager.event_log:
		ids.append(entry.event_id)
	_check(ids == ["test_state_change", "test_move_to", "test_fire_weapon"], "event log contains no duplicates")


func _test_speed_independent_log(manager: Node, timeline: TimelineData) -> void:
	var normal_log: Array[String] = []
	var fast_log: Array[String] = []
	for speed: float in [1.0, 4.0]:
		manager.reset(timeline)
		manager.set_speed(speed)
		manager.play()
		manager.advance(3.0)
		var run_log: Array[String] = []
		for entry: TimelineEventLogEntry in manager.event_log:
			run_log.append("%s|%.3f|%s" % [entry.event_id, entry.simulation_time, entry.result])
		if speed == 1.0:
			normal_log = run_log
		else:
			fast_log = run_log
	_check(normal_log == fast_log, "normal and fast playback produce the same ordered event log")


func _test_seek_replays_from_zero(manager: Node, timeline: TimelineData, actor: Actor, _target: Actor) -> void:
	manager.reset(timeline)
	var seek_result: bool = manager.seek_to(2.0)
	_check(seek_result, "seek reports successful timeline reconstruction")
	_check(is_equal_approx(manager.current_time, 2.0), "seek reaches the requested time")
	_check(manager.event_log.size() == 3, "seek replays all events through the target time")
	_check(manager.event_log[2].simulation_time == 2.0, "seek preserves replayed event timing")
	_check(not manager.is_playing, "seek leaves playback paused")
	_check(actor.global_position.is_equal_approx(Vector3(1.0, 0.0, 0.0)), "seek reconstructs timeline-driven actor state")


func _test_repeated_replay_determinism(manager: Node, timeline: TimelineData, actor: Actor, target: Actor) -> void:
	var first_log: Array[String] = []
	var first_state: Dictionary = {}
	for run_index: int in range(2):
		manager.reset(timeline)
		manager.play()
		manager.advance(2.0)
		var run_log: Array[String] = []
		for entry: TimelineEventLogEntry in manager.event_log:
			run_log.append("%s|%.3f|%s" % [entry.event_id, entry.simulation_time, entry.result])
		first_log = run_log if run_index == 0 else first_log
		var run_state: Dictionary = {
			"position": actor.global_position,
			"actor_health": actor.current_health,
			"target_health": target.current_health,
			"actor_ammo": actor.current_ammo,
		}
		if run_index == 0:
			first_state = run_state
		else:
			_check(first_log == run_log, "repeated replay produces the same ordered event log")
			_check(first_state["position"] == run_state["position"], "repeated replay produces the same actor position")
			_check(is_equal_approx(float(first_state["actor_health"]), float(run_state["actor_health"])), "repeated replay produces the same actor health")
			_check(is_equal_approx(float(first_state["target_health"]), float(run_state["target_health"])), "repeated replay produces the same target health")
			_check(int(first_state["actor_ammo"]) == int(run_state["actor_ammo"]), "repeated replay produces the same ammunition")


func _test_historical_timeline_metadata(manager: Node) -> void:
	var timeline: TimelineData = load(HISTORICAL_TIMELINE_PATH) as TimelineData
	_check(timeline != null, "historical relative timeline loads")
	if timeline == null:
		return
	_check(not timeline.source_account.is_empty(), "historical timeline names its source account")
	_check(not timeline.source_notes.is_empty(), "historical timeline explains its time basis")
	_check(timeline.duration_seconds >= 300.0, "historical timeline preserves the more-than-five-minute gunfight estimate")
	var has_disputed_event: bool = false
	var has_high_confidence: bool = false
	var has_low_confidence: bool = false
	for event: TimelineEvent in timeline.events:
		has_disputed_event = has_disputed_event or event.disputed
		has_high_confidence = has_high_confidence or event.timestamp_confidence == TimelineEvent.TimestampConfidence.HIGH
		has_low_confidence = has_low_confidence or event.timestamp_confidence == TimelineEvent.TimestampConfidence.LOW
	_check(has_disputed_event, "historical timeline labels disputed events")
	_check(has_high_confidence, "historical timeline marks its relative anchor with high confidence")
	_check(has_low_confidence, "historical timeline marks estimated second-level offsets with low confidence")
	manager.reset(timeline)
	_check(manager.event_log.size() == 1, "historical timeline executes its timestamp-zero anchor during reset")
	_check(manager.event_log[0].event_id == "phase_1_opening_fire", "historical timeline anchor is logged")


func _create_actor(actor_id: String, position: Vector3) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	add_child(actor)
	return actor


func _annotation_event(event_id: String, timestamp: float, event_sequence: int) -> TimelineEvent:
	var event: TimelineEvent = TimelineEvent.new()
	event.event_id = event_id
	event.timestamp_seconds = timestamp
	event.sequence = event_sequence
	event.event_type = TimelineEvent.EventType.ANNOTATION
	event.description = "Clock verifier event."
	return event


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


func _finish() -> void:
	if _failures.is_empty():
		print("VERIFY: PASS - simulation clock is deterministic and replay-safe.")
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)
