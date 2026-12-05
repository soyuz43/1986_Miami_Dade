extends Node

## Headless verification for the converted Miami timeline.
## Run with:
##   & "E:\Video_Games\Godot_4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path . res://scenes/historical_timeline_verifier.tscn

const HISTORICAL_TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"
const BAD_RESULTS: Array[String] = [
	"UNKNOWN_ACTOR", "UNKNOWN_TARGET", "INVALID_POSITION", "INVALID_STATE",
	"INVALID_PATH", "WEAPON_UNAVAILABLE", "UNSUPPORTED_EVENT", "MOVE_SKIPPED", "RELOAD_SKIPPED",
	"NO_SHOT", "SKIPPED_NULL", "INVALID",
]
const ARRIVAL_POSTURE_NAMES: Dictionary = {
	TimelineEvent.ArrivalPosture.STANDING: "standing",
	TimelineEvent.ArrivalPosture.SEATED: "seated",
}

var _failures: Array[String] = []
var _baseline_completion_signal_count: int = 0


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
	_validate_mireles_final_advance(timeline)
	_validate_authored_routes(timeline)
	_validate_run_movement_speed()
	_validate_subject_escape_order(timeline)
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
				var destination: Variant = event.parameters.get("position")
				if not (destination is Vector3):
					_check(false, "%s carries a Vector3 position" % event.event_id)
				else:
					_validate_move_route(event, destination as Vector3)
				var arrival_posture: String = str(event.parameters.get("arrival_posture", "standing")).to_lower()
				_check(ARRIVAL_POSTURE_NAMES.values().has(arrival_posture), "%s carries a valid arrival posture" % event.event_id)
				if event.parameters.has("face_travel_direction"):
					_check(event.parameters["face_travel_direction"] is bool, "%s carries a boolean facing parameter" % event.event_id)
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


func _validate_move_route(event: TimelineEvent, destination: Vector3) -> void:
	var waypoint_values: Variant = event.parameters.get("waypoints", [])
	if not (waypoint_values is Array):
		_check(false, "%s carries waypoints as an Array" % event.event_id)
		return
	var route: Array[Vector3] = []
	for waypoint: Variant in waypoint_values:
		if not (waypoint is Vector3):
			_check(false, "%s waypoints are Vector3 values" % event.event_id)
			return
		var point: Vector3 = waypoint as Vector3
		_check(_is_finite_vector(point), "%s waypoints are finite" % event.event_id)
		route.append(point)
	_check(_is_finite_vector(destination), "%s route endpoint is finite" % event.event_id)
	if not route.is_empty() and route.back().is_equal_approx(destination):
		route.pop_back()
	route.append(destination)
	for point_index: int in range(1, route.size()):
		_check(not route[point_index - 1].is_equal_approx(route[point_index]), "%s has no consecutive duplicate waypoints" % event.event_id)
	_check(route[-1].is_equal_approx(destination), "%s route endpoint matches its position" % event.event_id)
	var route_distance: float = 0.0
	for point_index: int in range(1, route.size()):
		route_distance += route[point_index - 1].distance_to(route[point_index])
	if not route.is_empty() and route.size() > 1:
		_check(route_distance > 0.0, "%s waypoint route has positive distance" % event.event_id)


func _is_finite_vector(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


func _validate_mireles_final_advance(timeline: TimelineData) -> void:
	var advance_event: TimelineEvent = null
	for event: TimelineEvent in timeline.events:
		if event.event_id == "phase_4_mireles_final_advance":
			advance_event = event
			break
	_check(advance_event != null, "timeline includes Mireles' final advance")
	if advance_event == null:
		return
	var destination: Variant = advance_event.parameters.get("position")
	_check(destination is Vector3, "Mireles' final advance has a Vector3 endpoint")
	if not (destination is Vector3):
		return
	var prior_endpoint: Vector3 = Vector3(-8.45, 0.0, -21.5)
	var advance_distance: float = prior_endpoint.distance_to(destination as Vector3)
	_check(absf(advance_distance - 4.6) <= 0.1, "Mireles' final advance is approximately 15 feet (%.2f m)" % advance_distance)
	_check(advance_event.source_note.to_lower().contains("estimate"), "Mireles' final advance endpoint is labeled as an estimate")
	_check(advance_event.parameters.get("face_travel_direction", false) == true, "Mireles' final advance enables travel-facing behavior")


func _validate_authored_routes(timeline: TimelineData) -> void:
	var routes_by_id: Dictionary = {}
	var route_count: int = 0
	var waypoint_route_count: int = 0
	for event: TimelineEvent in timeline.events:
		if event.event_type != TimelineEvent.EventType.MOVE_TO:
			continue
		route_count += 1
		routes_by_id[event.event_id] = event
		var facing_value: Variant = event.parameters.get("face_travel_direction", null)
		_check(
			facing_value is bool and bool(facing_value),
			"%s explicitly faces its travel direction" % event.event_id
		)
		if event.parameters.has("waypoints"):
			waypoint_route_count += 1
	_check(route_count > 0, "timeline includes authored movement routes")
	_check(
		waypoint_route_count == route_count,
		"all %d authored routes carry explicit waypoints" % route_count
	)

	var hanlon_crossing: TimelineEvent = routes_by_id.get("phase_3_hanlon_mireles_cross") as TimelineEvent
	var mireles_crossing: TimelineEvent = routes_by_id.get("phase_3_mireles_cross") as TimelineEvent
	_check(hanlon_crossing != null, "timeline includes Hanlon's crossing route")
	_check(mireles_crossing != null, "timeline includes Mireles' crossing route")
	if hanlon_crossing != null and mireles_crossing != null:
		_check(hanlon_crossing.actor_id == "john_hanlon", "crossing route belongs to Hanlon")
		_check(mireles_crossing.actor_id == "edmundo_mireles", "crossing route belongs to Mireles")
		_check(
			is_equal_approx(hanlon_crossing.timestamp_seconds, 95.0)
			and is_equal_approx(mireles_crossing.timestamp_seconds, 95.0),
			"Hanlon and Mireles cross together at T:95"
		)

	var matix_crawl: TimelineEvent = routes_by_id.get("phase_2_matix_crawls_from_vehicle") as TimelineEvent
	_check(matix_crawl != null, "timeline includes Matix's crawl route")
	if matix_crawl != null:
		var crawl_waypoints: Variant = matix_crawl.parameters.get("waypoints", [])
		_check(matix_crawl.actor_id == "william_matix", "crawl route belongs to Matix")
		_check(is_equal_approx(matix_crawl.timestamp_seconds, 75.0), "Matix's crawl starts at T:75")
		_check(crawl_waypoints is Array and (crawl_waypoints as Array).size() == 5, "Matix's crawl retains its five waypoints")
		_check(matix_crawl.parameters.get("movement_style", "") == "crawl", "Matix's route uses crawl footstep audio")
		_check(is_equal_approx(float(matix_crawl.parameters.get("movement_speed_multiplier", 1.0)), 0.55), "Matix's crawl uses the modeled slower pace")

	var manauzzi_cover: TimelineEvent = routes_by_id.get("phase_1_manauzzi_cover") as TimelineEvent
	_check(manauzzi_cover != null, "timeline includes Manauzzi's west-wall cover route")
	if manauzzi_cover != null:
		_check(manauzzi_cover.actor_id == "richard_manauzzi", "west-wall route belongs to Manauzzi")
		_check(is_equal_approx(manauzzi_cover.timestamp_seconds, 15.0), "Manauzzi moves to cover during the opening exchange")
		_check(manauzzi_cover.parameters.get("movement_style", "") == "run", "Manauzzi runs to the wall")
		_check(manauzzi_cover.source_note.contains("unarmed"), "Manauzzi's cover route records his unarmed state")


func _validate_run_movement_speed() -> void:
	var runner: Actor = Actor.new()
	var runner_profile: ActorProfile = ActorProfileRegistry.get_profile("richard_manauzzi").duplicate() as ActorProfile
	runner_profile.actor_id = "verifier_run_speed_probe"
	runner.profile = runner_profile
	add_child(runner)
	var destination: Vector3 = Vector3(4.0, 0.0, 0.0)
	var expected_duration: float = destination.length() / (
		runner.movement_speed() * Actor.RUN_MOVEMENT_SPEED_MULTIPLIER
	)
	_check(
		runner.move_along(destination, [], -1, false, false, "run"),
		"run movement starts through the shared actor movement path"
	)
	_check(
		is_equal_approx(runner.move_duration, expected_duration),
		"run movement uses the faster authored pace"
	)
	runner.free()


func _validate_subject_escape_order(timeline: TimelineData) -> void:
	var events_by_id: Dictionary = {}
	for event: TimelineEvent in timeline.events:
		events_by_id[event.event_id] = event
	var platt_exit: TimelineEvent = events_by_id.get("phase_2_platt_window_hood_cover", null) as TimelineEvent
	var matix_incapacitated: TimelineEvent = events_by_id.get("phase_1_matix_incapacitated", null) as TimelineEvent
	var matix_recovers: TimelineEvent = events_by_id.get("phase_2_matix_regains_consciousness", null) as TimelineEvent
	var matix_exit: TimelineEvent = events_by_id.get("phase_2_matix_crawls_from_vehicle", null) as TimelineEvent
	var matix_enters_buick: TimelineEvent = events_by_id.get("phase_4_suspects_enter_buick", null) as TimelineEvent
	_check(platt_exit != null, "replay includes Platt's explicit window, hood, and cover route")
	_check(matix_incapacitated != null and matix_recovers != null and matix_exit != null, "replay includes Matix's incapacitation, recovery, and crawl-out")
	if platt_exit != null:
		_check(is_equal_approx(platt_exit.timestamp_seconds, 65.0), "Platt's exit route begins at T:65")
		var waypoints: Array = platt_exit.parameters.get("waypoints", [])
		_check(waypoints.size() >= 5 and (waypoints[0] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_PASSENGER_SEAT_POSITION), "Platt's route starts at the passenger-seat position")
		_check(waypoints.size() >= 5 and (waypoints[1] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_PASSENGER_WINDOW_POSITION), "Platt's route reaches the corroborated passenger-side window")
		_check(waypoints.size() >= 5 and (waypoints[1] as Vector3).x > CrashGeometry.SUBJECT_FINAL.x, "Platt's exit waypoint remains on the passenger side")
		_check(waypoints.size() >= 5 and (waypoints[2] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_CUTLASS_ROOF_ENTRY_POSITION), "Platt's modeled route lands on the adjacent Cutlass roof")
		_check(waypoints.size() >= 5 and (waypoints[3] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_CUTLASS_ROOF_EXIT_POSITION), "Platt's modeled route crosses the Cutlass roof")
		_check(waypoints.size() >= 6 and (waypoints[4] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_CUTLASS_ROOF_CLEAR_POSITION), "Platt's modeled route stays above the Cutlass until beyond its rear edge")
		_check(waypoints.size() >= 6 and (waypoints[4] as Vector3).y >= CrashGeometry.CUTLASS_ROOF_TOP and (waypoints[4] as Vector3).z < CrashGeometry.PARKED_CUTLASS_FINAL.z - CrashGeometry.VEHICLE_LENGTH * 0.5, "Platt clears the Cutlass footprint before descending")
		_check(waypoints.size() >= 6 and (waypoints[5] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_VAULT_END_POSITION), "Platt's modeled route descends beyond the Cutlass and reaches its far side")
	if matix_exit != null:
		var matix_waypoints: Array = matix_exit.parameters.get("waypoints", [])
		_check(matix_waypoints.size() >= 4 and (matix_waypoints[1] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_DRIVER_WINDOW_LIFT_POSITION), "Matix rises vertically before crossing into the wedged vehicle's occupied side")
		_check(matix_waypoints.size() >= 5 and (matix_waypoints[2] as Vector3).is_equal_approx(CrashGeometry.SUBJECT_DRIVER_WINDOW_POSITION), "Matix crosses the driver-side window while elevated above the neighboring vehicle")
	if platt_exit != null and matix_incapacitated != null and matix_recovers != null and matix_exit != null and matix_enters_buick != null:
		_check(matix_incapacitated.timestamp_seconds < matix_recovers.timestamp_seconds, "Matix recovers after being incapacitated")
		_check(matix_recovers.timestamp_seconds < matix_exit.timestamp_seconds, "Matix crawls out after regaining consciousness")
		_check(matix_exit.timestamp_seconds > platt_exit.timestamp_seconds and matix_exit.timestamp_seconds - platt_exit.timestamp_seconds <= 15.0, "Matix starts his slower exit within 15 timeline seconds of Platt")
		_check(matix_exit.timestamp_seconds < matix_enters_buick.timestamp_seconds, "Matix reaches the Buick after crawling from the Monte Carlo")


func _simulate_full_timeline(manager: Node, timeline: TimelineData) -> void:
	var actors_by_id: Dictionary = {}
	for occupant: SceneOccupant in CrashRoster.build_occupants():
		var actor: Actor = Actor.new()
		actor.name = "Actor_%s" % occupant.occupant_id
		actor.profile = ActorProfileRegistry.get_profile(occupant.occupant_id)
		add_child(actor)
		actors_by_id[occupant.occupant_id] = actor
	_verify_actor_waypoint_movement(actors_by_id["richard_manauzzi"] as Actor)
	_verify_facing_semantics(actors_by_id["richard_manauzzi"] as Actor)
	_verify_move_event_compatibility(manager, actors_by_id["richard_manauzzi"] as Actor)
	_verify_move_interpolation_and_seek(manager, timeline, actors_by_id)
	_verify_movement_only_playback(manager, timeline, actors_by_id)
	_verify_move_event_durations(manager, timeline, actors_by_id)
	var move_targets: Dictionary = {}
	var waypoint_event_count: int = 0
	var movement_event_count: int = 0
	for event: TimelineEvent in timeline.events:
		if event.event_type != TimelineEvent.EventType.MOVE_TO:
			continue
		movement_event_count += 1
		move_targets[event.actor_id] = event.parameters["position"] as Vector3
		if event.parameters.has("waypoints"):
			waypoint_event_count += 1
	_check(move_targets.size() > 0, "timeline carries MOVE_TO events to verify")
	_check(
		movement_event_count == 8,
		"timeline retains all eight source-labeled movement events"
	)
	_check(
		waypoint_event_count == 8,
		"all eight source-labeled movement events include explicit waypoints"
	)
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
	for actor_id: String in actors_by_id:
		if move_targets.has(actor_id):
			continue
		var stationary_actor: Actor = actors_by_id[actor_id]
		_check(stationary_actor.global_position == Vector3.ZERO, "%s without a movement event remains at its opening position" % actor_id)
	_verify_injury_during_movement(actors_by_id["richard_manauzzi"] as Actor)
	_verify_authored_route_playback(manager, timeline, actors_by_id)
	_verify_baseline_historical_endpoint(manager, timeline, actors_by_id)


func _verify_baseline_historical_endpoint(
		manager: Node,
		timeline: TimelineData,
		actors_by_id: Dictionary
) -> void:
	_baseline_completion_signal_count = 0
	var completion_callback: Callable = Callable(self, "_on_baseline_replay_completed")
	manager.connect("baseline_replay_completed", completion_callback)
	manager.start_baseline_replay(timeline)
	var opening_states: Dictionary = {}
	for actor_id: String in actors_by_id:
		var actor: Actor = actors_by_id[actor_id] as Actor
		opening_states[actor_id] = actor.current_state
	manager.play()
	while manager.is_playing:
		manager.advance(0.5)
	_check(bool(manager.get("baseline_replay_complete")), "baseline endpoint sets an explicit completion state")
	_check(_baseline_completion_signal_count == 1, "baseline endpoint emits one completion signal")
	for actor_id: String in AfterActionReport.HISTORICAL_INCIDENT_OUTCOMES:
		var actor: Actor = actors_by_id.get(actor_id) as Actor
		_check(actor != null, "%s is present for the sourced baseline end state" % actor_id)
		if actor == null:
			continue
		var outcome_value: Variant = AfterActionReport.HISTORICAL_INCIDENT_OUTCOMES[actor_id]
		var outcome: Dictionary = outcome_value if outcome_value is Dictionary else {}
		var status: String = str(outcome.get("status", ""))
		_check(
			AfterActionReport.has_actor_state_for_historical_outcome(status),
			"%s historical outcome has a terminal actor-state mapping" % actor_id
		)
		if not AfterActionReport.has_actor_state_for_historical_outcome(status):
			continue
		var expected_state: Actor.ActorState = AfterActionReport.actor_state_for_historical_outcome(status)
		_check(actor.current_state == expected_state, "%s ends in the sourced %s state" % [actor_id, status])
	manager.advance(1.0)
	_check(_baseline_completion_signal_count == 1, "completed baseline does not emit its completion signal again")
	manager.reset(timeline)
	_check(not bool(manager.get("baseline_replay_complete")), "reset clears baseline completion state")
	for actor_id: String in opening_states:
		var actor: Actor = actors_by_id[actor_id] as Actor
		_check(actor.current_state == opening_states[actor_id], "reset restores %s to its opening actor state" % actor_id)
	manager.start_baseline_replay(timeline)
	_check(manager.seek_to(timeline.duration_seconds), "baseline seek reaches the declared endpoint")
	_check(bool(manager.get("baseline_replay_complete")), "seeking to baseline endpoint reconstructs completion")
	_check(_baseline_completion_signal_count == 2, "endpoint seek emits one completion signal for the new replay")
	_check(manager.seek_to(0.0), "backward baseline seek is accepted")
	_check(not bool(manager.get("baseline_replay_complete")), "backward seek clears baseline completion state")
	for actor_id: String in opening_states:
		var actor: Actor = actors_by_id[actor_id] as Actor
		_check(actor.current_state == opening_states[actor_id], "backward seek restores %s to its opening actor state" % actor_id)
	_check(_baseline_completion_signal_count == 2, "backward seek does not re-emit baseline completion")
	manager.disconnect("baseline_replay_completed", completion_callback)


func _on_baseline_replay_completed() -> void:
	_baseline_completion_signal_count += 1


func _verify_authored_route_playback(
		manager: Node,
		timeline: TimelineData,
		actors_by_id: Dictionary
) -> void:
	var route_ids: Array[String] = [
		"phase_3_hanlon_mireles_cross",
		"phase_3_mireles_cross",
		"phase_2_matix_crawls_from_vehicle",
		"phase_4_mireles_final_advance",
	]
	for route_id: String in route_ids:
		var route: TimelineEvent = null
		for event: TimelineEvent in timeline.events:
			if event.event_id == route_id:
				route = event
				break
		_check(route != null, "%s is available for playback verification" % route_id)
		if route == null:
			continue
		manager.reset(timeline)
		manager.play()
		manager.advance(route.timestamp_seconds)
		var mover: Actor = actors_by_id.get(route.actor_id) as Actor
		_check(mover != null, "%s has a live actor during playback" % route_id)
		if mover == null:
			continue
		_check(mover.move_duration > 0.0, "%s starts movement during timeline playback" % route_id)
		_check(mover.move_face_travel_direction, "%s applies travel-facing at runtime" % route_id)
		if route_id == "phase_2_matix_crawls_from_vehicle":
			_check(mover.move_footstep_style == "crawl", "Matix's live route uses crawl footstep audio")
			var speed_multiplier: float = float(route.parameters.get("movement_speed_multiplier", 1.0))
			var expected_duration: float = mover.move_path_distance / (mover.movement_speed() * speed_multiplier)
			_check(is_equal_approx(mover.move_duration, expected_duration), "Matix's crawl applies its modeled movement-speed multiplier")
		if mover.move_duration <= 0.0:
			continue
		manager.advance(mover.move_duration + 0.05)
		var destination: Vector3 = route.parameters.get("position") as Vector3
		_check(
			mover.global_position.distance_to(destination) <= 0.1,
			"%s reaches its endpoint during playback" % route_id
		)


func _verify_actor_waypoint_movement(mover: Actor) -> void:
	if mover == null:
		_check(false, "waypoint test actor is available")
		return
	var original_snapshot: Dictionary = mover.capture_state_snapshot()
	mover.global_position = Vector3.ZERO
	mover.set_actor_state(Actor.ActorState.IDLE)
	var waypoints: Array[Vector3] = [Vector3(2.0, 0.0, 0.0), Vector3(2.0, 0.0, 3.0)]
	var destination: Vector3 = Vector3(5.0, 0.0, 3.0)
	_check(mover.move_along(destination, waypoints), "actor accepts a valid waypoint route")
	var speed: float = mover.movement_speed()
	var first_segment_duration: float = Vector3.ZERO.distance_to(waypoints[0]) / speed
	var second_segment_duration: float = waypoints[0].distance_to(waypoints[1]) / speed
	var final_segment_duration: float = waypoints[1].distance_to(destination) / speed
	mover.advance_simulation(first_segment_duration)
	_check(mover.global_position.distance_to(waypoints[0]) <= 0.01, "actor reaches the first waypoint at distance-based speed")
	var waypoint_snapshot: Dictionary = mover.capture_state_snapshot()
	mover.advance_simulation(0.25)
	var expected_after_snapshot: Vector3 = mover.global_position
	mover.restore_state_snapshot(waypoint_snapshot)
	_check(mover.global_position.distance_to(waypoints[0]) <= 0.01, "snapshot restores the current waypoint position")
	mover.advance_simulation(0.25)
	_check(mover.global_position.distance_to(expected_after_snapshot) <= 0.01, "snapshot preserves remaining waypoint progress")
	mover.advance_simulation(second_segment_duration - 0.25)
	_check(mover.global_position.distance_to(waypoints[1]) <= 0.01, "actor reaches the second waypoint")
	mover.advance_simulation(final_segment_duration)
	_check(mover.global_position.distance_to(destination) <= 0.01, "actor reaches the route endpoint")
	_check(mover.current_state != Actor.ActorState.MOVING, "actor returns to an idle state after its waypoint route")
	mover.restore_state_snapshot(original_snapshot)


func _verify_facing_semantics(mover: Actor) -> void:
	if mover == null:
		_check(false, "facing test actor is available")
		return
	var original_snapshot: Dictionary = mover.capture_state_snapshot()
	mover.global_position = Vector3.ZERO
	mover.global_rotation.y = 0.0
	mover.set_actor_state(Actor.ActorState.IDLE)
	_check(mover.move_along(Vector3(4.0, 0.0, 0.0), []), "actor accepts movement without facing semantics")
	mover.advance_simulation(1.0)
	_check(is_equal_approx(mover.global_rotation.y, 0.0), "movement preserves facing when facing semantics are disabled")
	mover.global_position = Vector3.ZERO
	mover.global_rotation.y = 0.0
	mover.set_actor_state(Actor.ActorState.IDLE)
	_check(mover.move_along(Vector3(4.0, 0.0, 0.0), [], -1, false, true), "actor accepts movement with facing semantics")
	mover.advance_simulation(0.1)
	_check(absf(mover.global_rotation.y) > 0.05, "enabled facing semantics begin rotating toward travel")
	_check(not is_equal_approx(mover.global_rotation.y, -PI * 0.5), "enabled facing semantics rotate smoothly instead of snapping")
	mover.advance_simulation(1.0)
	_check(is_equal_approx(mover.global_rotation.y, -PI * 0.5), "enabled facing semantics align with the travel direction")
	mover.restore_state_snapshot(original_snapshot)


func _verify_movement_only_playback(manager: Node, timeline: TimelineData, actors_by_id: Dictionary) -> void:
	var excluded_actor_id: String = "richard_manauzzi"
	var expected_first_event: TimelineEvent = null
	var expected_event_count: int = 0
	for event: TimelineEvent in timeline.events:
		if event.event_type != TimelineEvent.EventType.MOVE_TO or event.actor_id == excluded_actor_id:
			continue
		expected_event_count += 1
		if expected_first_event == null or event.timestamp_seconds < expected_first_event.timestamp_seconds:
			expected_first_event = event
	manager.reset(timeline, true, excluded_actor_id)
	var excluded_actor: Actor = actors_by_id[excluded_actor_id]
	var excluded_actor_position: Vector3 = excluded_actor.global_position
	manager.play_from_next_event()
	_check(expected_first_event != null, "movement-only playback has a route for a non-player actor")
	_check(not manager.event_log.is_empty(), "movement-only playback starts at its first route event")
	if expected_first_event != null:
		_check(is_equal_approx(manager.current_time, expected_first_event.timestamp_seconds), "movement-only playback preserves the route's timeline timestamp")
	while manager.is_playing:
		manager.advance(0.5)
	_check(manager.event_log.size() == expected_event_count, "movement-only playback runs every eligible route and no other event")
	for entry: TimelineEventLogEntry in manager.event_log:
		_check(entry.event_type == TimelineEvent.EventType.MOVE_TO, "movement-only playback excludes combat and state events")
		_check(entry.actor_id != excluded_actor_id, "movement-only playback leaves the selected actor under player control")
		_check(entry.result == "MOVED", "movement-only route event executes successfully")
	_check(excluded_actor.global_position == excluded_actor_position, "excluded player actor stays outside autonomous routes")


func _verify_move_event_compatibility(manager: Node, mover: Actor) -> void:
	var original_snapshot: Dictionary = mover.capture_state_snapshot()
	mover.global_position = Vector3.ZERO
	mover.set_actor_state(Actor.ActorState.IDLE)
	var endpoint_event: TimelineEvent = TimelineEvent.new()
	endpoint_event.event_type = TimelineEvent.EventType.MOVE_TO
	endpoint_event.actor_id = mover.profile.actor_id
	endpoint_event.event_id = "verifier_endpoint_only_move"
	endpoint_event.parameters = {"position": Vector3(4.0, 0.0, 0.0)}
	var endpoint_result: String = manager.execute_event(endpoint_event)
	_check(endpoint_result == "MOVED", "endpoint-only MOVE_TO events remain valid")
	_check(mover.move_path.size() == 2, "endpoint-only MOVE_TO uses a straight path")
	_check(mover.move_duration > 0.0, "endpoint-only MOVE_TO has a positive duration")
	mover.restore_state_snapshot(original_snapshot)
	var invalid_event: TimelineEvent = TimelineEvent.new()
	invalid_event.event_type = TimelineEvent.EventType.MOVE_TO
	invalid_event.actor_id = mover.profile.actor_id
	invalid_event.event_id = "verifier_invalid_waypoints"
	invalid_event.parameters = {
		"position": Vector3(4.0, 0.0, 0.0),
		"waypoints": [Vector2.ZERO],
	}
	var position_before_invalid_route: Vector3 = mover.global_position
	var invalid_result: String = manager.execute_event(invalid_event)
	_check(invalid_result == "INVALID_PATH", "MOVE_TO rejects non-Vector3 waypoints")
	_check(mover.global_position == position_before_invalid_route, "invalid route leaves actor position unchanged")
	mover.restore_state_snapshot(original_snapshot)


func _verify_move_event_durations(manager: Node, timeline: TimelineData, actors_by_id: Dictionary) -> void:
	manager.reset(timeline)
	manager.play()
	var move_events: Array[TimelineEvent] = []
	for event: TimelineEvent in timeline.events:
		if event.event_type == TimelineEvent.EventType.MOVE_TO:
			move_events.append(event)
	move_events.sort_custom(func(left: TimelineEvent, right: TimelineEvent) -> bool:
		if left.timestamp_seconds == right.timestamp_seconds:
			return left.sequence < right.sequence
		return left.timestamp_seconds < right.timestamp_seconds
	)
	for event: TimelineEvent in move_events:
		if manager.current_time < event.timestamp_seconds:
			manager.advance(event.timestamp_seconds - manager.current_time)
		var actor: Actor = actors_by_id.get(event.actor_id, null) as Actor
		_check(actor != null, "%s has an actor for duration verification" % event.event_id)
		if actor != null:
			_check(actor.move_duration > 0.0, "%s dispatches a MOVE_TO with positive duration" % event.event_id)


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
	var expected_position: Vector3 = _sample_path(mover.move_path, mover.move_path_distance * 0.5)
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


func _sample_path(path: Array[Vector3], distance: float) -> Vector3:
	var remaining_distance: float = maxf(distance, 0.0)
	for point_index: int in range(1, path.size()):
		var segment_start: Vector3 = path[point_index - 1]
		var segment_end: Vector3 = path[point_index]
		var segment_distance: float = segment_start.distance_to(segment_end)
		if segment_distance <= 0.0:
			continue
		if remaining_distance <= segment_distance:
			return segment_start.lerp(segment_end, remaining_distance / segment_distance)
		remaining_distance -= segment_distance
	return path[path.size() - 1] if not path.is_empty() else Vector3.ZERO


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
