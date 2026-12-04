class_name HistoricalScenarioDirector
extends Node

## Drives source-labeled historical beats inside a player-controlled run.
##
## This does not rewrite the factual baseline replay. The selected actor stays
## under player control, while supported non-player beats are applied from the
## existing historical timeline. When player actions make a beat impossible,
## the director records the divergence instead of forcing the historical state.

signal beat_resolved(event: TimelineEvent, result: String, detail: String)
signal scenario_completed

const DEFAULT_TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"
const DEFAULT_TIMELINE_SPEED: float = 6.0
const MODELED_PLAYER_DAMAGE_SCALE: float = 0.2
const FIRE_BEATS: Dictionary = {
	"phase_1_opening_fire": {
		"shooter": "michael_platt",
		"targets": ["richard_manauzzi", "gordon_mcneill", "edmundo_mireles"],
		"rounds": 13,
		"detail": "Modeled representation of Anderson's reconstructed 13-round in-car sequence; exact timing and hit outcomes remain modeled.",
	},
	"phase_1_matix_shotgun": {
		"shooter": "william_matix",
		"targets": ["benjamin_grogan", "jerry_dove"],
		"rounds": 1,
		"detail": "Modeled representation of Matix firing the shotgun after arming it; the source does not establish a round count.",
	},
	"phase_1_mcneill_hood_fire": {
		"shooter": "gordon_mcneill",
		"targets": ["william_matix"],
		"rounds": 1,
		"detail": "Modeled representation of McNeill firing across Manauzzi's hood; the source does not establish a round count.",
	},
	"phase_3_platt_targets_risner_orrantia": {
		"shooter": "michael_platt",
		"targets": ["ronald_risner", "gilbert_orrantia"],
		"rounds": 1,
		"detail": "Modeled representation of Platt firing across the street; the source does not establish a round count.",
	},
	"phase_3_platt_attacks_grogan_dove_vehicle": {
		"shooter": "michael_platt",
		"targets": ["benjamin_grogan", "jerry_dove"],
		"rounds": 1,
		"detail": "Modeled representation of Platt attacking the parked agents' vehicle; the source does not establish a round count.",
	},
	"phase_4_mireles_shotgun": {
		"shooter": "edmundo_mireles",
		"targets": ["michael_platt", "william_matix"],
		"rounds": 1,
		"detail": "Modeled representation of Mireles firing the shotgun; the source does not establish a round count.",
	},
	"phase_4_final_rounds": {
		"shooter": "edmundo_mireles",
		"targets": ["michael_platt", "william_matix"],
		"rounds": 6,
		"detail": "Modeled representation of Mireles's documented six final revolver rounds; hit outcomes remain simulated.",
		"calibration": CALIBRATION_FINAL_ROUNDS,
		"source_note": CALIBRATION_FINAL_ROUNDS["source_note"],
	},
}

## Calibration for the final firing beat.
##
## This is CALIBRATION TO A SOURCED OUTCOME, not a ballistic reconstruction.
## The FBI record states that Mireles's six final revolver rounds killed both
## suspects. The graybox cannot reproduce that outcome on its own: the two
## subjects are modeled at one co-located point at the Buick's floor level,
## so no round can be addressed at either of them individually, and the
## Buick's own collision shell intercepts every round before it reaches them.
## The values below correct that geometry artifact for this beat only.
##
## Nothing here guarantees a kill. Individual rounds still resolve through
## the normal ray cast and wound model, and the aggregate is pinned to the
## record only while the shooter is unwounded, unobstructed, and in position.
## Player interference, cover, or a wounded or incapacitated Mireles still
## produce a miss and a legitimate divergence.
const CALIBRATION_FINAL_ROUNDS: Dictionary = {
	"label": "CALIBRATED TO SOURCED OUTCOME",
	"source_note": "CALIBRATION TO A SOURCED OUTCOME, NOT A BALLISTIC RECONSTRUCTION. The FBI incident report documents that Mireles's six final revolver rounds killed both suspects. The graybox models the two documented subjects at one shared point in the Buick and gives the vehicle a solid collision shell, so no round can reach either subject and no round can be addressed at one of them rather than the other. This beat narrows the modeled dispersion cone, gives each documented subject its own modeled interior point, and lets a round reach an occupant inside the vehicle it is aimed at. Individual round outcomes remain modeled and resolve through the normal ray cast and wound model; only the aggregate is pinned to the sourced record.",
	"cone_half_angle_degrees": 2.5,
	"aim_height_fraction": 0.5,
	"subject_offsets": {
		"michael_platt": Vector3(0.42, 0.62, 1.25),
		"william_matix": Vector3(-0.42, 0.62, 1.25),
	},
}

## Default height fraction used to aim a modeled round at its target.
## This preserves the existing modeled aim for every beat that is not
## explicitly calibrated.
const DEFAULT_MODELED_AIM_HEIGHT_FRACTION: float = 0.62

## Maximum distance between a documented subject and a vehicle body for that
## vehicle to be treated as the subject's own vehicle during calibration.
const VEHICLE_ANCHOR_MAX_DISTANCE: float = 1.5

var timeline: TimelineData = null
var selected_actor: Actor = null
var timeline_speed: float = DEFAULT_TIMELINE_SPEED
var scenario_elapsed: float = 0.0
var historical_time: float = 0.0
var is_running: bool = false
var divergence_count: int = 0
var beat_log: Array[Dictionary] = []
var modeled_shots_fired: int = 0
var modeled_hits_landed: int = 0

var _events: Array[TimelineEvent] = []
var _event_cursor: int = 0
var _pending_fire_beats: Array[Dictionary] = []
var _actors_by_id: Dictionary = {}
var _authored_terminal_actor_ids: Dictionary = {}
var _active_reactions_by_actor: Dictionary = {}
var _interrupted_reaction_by_actor: Dictionary = {}
var _calibration_cone_override: float = 0.0
var _calibration_exclusion_override: bool = true


func start(
		actors: Array[Actor],
		player_actor: Actor,
		historical_timeline: TimelineData = null,
		playback_speed: float = DEFAULT_TIMELINE_SPEED
) -> bool:
	timeline = historical_timeline if historical_timeline != null else load(DEFAULT_TIMELINE_PATH) as TimelineData
	selected_actor = player_actor
	timeline_speed = maxf(playback_speed, 0.1)
	scenario_elapsed = 0.0
	historical_time = 0.0
	is_running = timeline != null and selected_actor != null
	divergence_count = 0
	modeled_shots_fired = 0
	modeled_hits_landed = 0
	beat_log.clear()
	_event_cursor = 0
	_pending_fire_beats.clear()
	_actors_by_id.clear()
	_authored_terminal_actor_ids.clear()
	_active_reactions_by_actor.clear()
	_interrupted_reaction_by_actor.clear()
	for actor: Actor in actors:
		if actor == null:
			continue
		actor.simulation_clock_controlled = actor != player_actor
		actor.ensure_agent_collider()
		var actor_id: String = _actor_id(actor)
		if not actor_id.is_empty():
			_actors_by_id[actor_id] = actor
	_events.clear()
	if timeline != null:
		for event: TimelineEvent in timeline.events:
			if event != null:
				_events.append(event)
		_events.sort_custom(_compare_events)
	return is_running


func stop() -> void:
	is_running = false


func advance(delta: float) -> void:
	if not is_running or timeline == null:
		return
	scenario_elapsed += maxf(delta, 0.0)
	var target_historical_time: float = scenario_elapsed * timeline_speed
	while true:
		var event: TimelineEvent = null
		var event_time: float = INF
		if _event_cursor < _events.size():
			event = _events[_event_cursor]
			event_time = maxf(event.timestamp_seconds, historical_time)
		var shot_time: float = _next_pending_fire_time()
		if event_time > target_historical_time and shot_time > target_historical_time:
			break
		if shot_time <= event_time:
			_advance_non_player_actors(shot_time - historical_time)
			historical_time = shot_time
			_resolve_pending_fire_at_current_time()
		else:
			_advance_non_player_actors(event_time - historical_time)
			historical_time = event_time
			_event_cursor += 1
			_resolve_event(event)
	if target_historical_time > historical_time:
		_advance_non_player_actors(target_historical_time - historical_time)
		historical_time = target_historical_time
	if _event_cursor >= _events.size() and _pending_fire_beats.is_empty():
		is_running = false
		scenario_completed.emit()


func _advance_non_player_actors(timeline_delta: float) -> void:
	if timeline_delta <= 0.0:
		return
	for actor: Actor in _actors_by_id.values():
		if actor != selected_actor:
			actor.advance_simulation(timeline_delta)
			var reaction: Dictionary = get_active_authored_reaction(actor)
			var source_metadata: Dictionary = reaction.get("source_metadata", {}) as Dictionary
			if actor.move_duration <= 0.0 \
					and source_metadata.get("kind", "") == "historical_timeline_route":
				complete_authored_reaction(actor, str(reaction.get("event_id", "")))


func get_status_text() -> String:
	return "HISTORICAL SCENARIO | Timeline %s | Beats %d/%d | Divergences %d | Modeled shots %d (%d hits)" % [
		"source-labeled" if timeline != null else "unavailable",
		mini(_event_cursor, _events.size()),
		_events.size(),
		divergence_count,
		modeled_shots_fired,
		modeled_hits_landed,
	]


func get_active_authored_reaction(actor: Actor) -> Dictionary:
	if actor == null:
		return {}
	return (_active_reactions_by_actor.get(_actor_id(actor), {}) as Dictionary).duplicate(true)


func has_active_authored_reaction(actor: Actor, reaction_id: String = "") -> bool:
	var reaction: Dictionary = get_active_authored_reaction(actor)
	return not reaction.is_empty() and (reaction_id.is_empty() or str(reaction.get("event_id", "")) == reaction_id)


func start_authored_reaction(
		reaction_id: String,
		reaction_description: String,
		actor: Actor,
		cancel_handle: Callable,
		source_metadata: Dictionary,
		start_action: Callable
) -> bool:
	if actor == null or reaction_id.is_empty() or not cancel_handle.is_valid() or not start_action.is_valid():
		_invoke_cancel_handle(cancel_handle)
		return false
	if has_active_authored_reaction(actor):
		var superseded_reaction: Dictionary = cancel_authored_reaction(actor)
		_record_reaction_supersession(superseded_reaction, actor, reaction_id)
	if not _register_authored_reaction(
		reaction_id,
		reaction_description,
		actor,
		cancel_handle,
		source_metadata
	):
		_invoke_cancel_handle(cancel_handle)
		return false
	if not has_active_authored_reaction(actor, reaction_id):
		_invoke_cancel_handle(cancel_handle)
		return false
	var action_result: Variant = start_action.call()
	if not bool(action_result):
		cancel_authored_reaction(actor)
		return false
	return true


func complete_authored_reaction(actor: Actor, reaction_id: String = "") -> bool:
	if actor == null:
		return false
	var actor_id: String = _actor_id(actor)
	var reaction: Dictionary = _active_reactions_by_actor.get(actor_id, {}) as Dictionary
	if reaction.is_empty() or (not reaction_id.is_empty() and str(reaction.get("event_id", "")) != reaction_id):
		return false
	_active_reactions_by_actor.erase(actor_id)
	return true


func cancel_authored_reaction(
		actor: Actor,
		cause: String = "",
		simulation_timestamp_seconds: float = 0.0
) -> Dictionary:
	if actor == null:
		return {}
	var actor_id: String = _actor_id(actor)
	var reaction: Dictionary = _active_reactions_by_actor.get(actor_id, {}) as Dictionary
	if reaction.is_empty():
		return {}
	_active_reactions_by_actor.erase(actor_id)
	var cancel_handle: Callable = reaction.get("cancel_handle", Callable())
	_invoke_cancel_handle(cancel_handle)
	if not cause.is_empty():
		_record_reaction_interruption(reaction, actor, cause, simulation_timestamp_seconds)
	return reaction


func _register_authored_reaction(
		reaction_id: String,
		reaction_description: String,
		actor: Actor,
		cancel_handle: Callable,
		source_metadata: Dictionary
) -> bool:
	if actor == null or reaction_id.is_empty() or not cancel_handle.is_valid():
		return false
	var actor_id: String = _actor_id(actor)
	if actor_id.is_empty() or _active_reactions_by_actor.has(actor_id):
		return false
	_active_reactions_by_actor[actor_id] = {
		"event_id": reaction_id,
		"event_description": reaction_description,
		"actor_id": actor_id,
		"actor_name": _actor_display_name(actor),
		"actor": actor,
		"cancel_handle": cancel_handle,
		"source_metadata": source_metadata.duplicate(true),
	}
	return true


func _record_reaction_interruption(
		reaction: Dictionary,
		actor: Actor,
		cause: String,
		simulation_timestamp_seconds: float
) -> void:
	var reaction_id: String = str(reaction.get("event_id", ""))
	if reaction_id.is_empty():
		return
	var event: TimelineEvent = TimelineEvent.new()
	event.event_id = reaction_id
	event.actor_id = str(reaction.get("actor_id", _actor_id(actor)))
	event.timestamp_seconds = historical_time
	event.description = str(reaction.get("event_description", ""))
	_interrupted_reaction_by_actor[event.actor_id] = reaction_id
	divergence_count += 1
	_emit_beats(
		event,
		"DIVERGED",
		"Player action (%s) interrupted %s's authored reaction." % [cause, _actor_display_name(actor)],
		{
			"actor_id": event.actor_id,
			"actor_name": _actor_display_name(actor),
			"cause": cause,
			"interruption": true,
			"simulation_timestamp_seconds": simulation_timestamp_seconds,
			"source_metadata": (reaction.get("source_metadata", {}) as Dictionary).duplicate(true),
		}
	)


func _record_reaction_supersession(
		reaction: Dictionary,
		actor: Actor,
		replacement_event_id: String
) -> void:
	var event_id: String = str(reaction.get("event_id", ""))
	if event_id.is_empty():
		return
	var event: TimelineEvent = TimelineEvent.new()
	event.event_id = event_id
	event.actor_id = str(reaction.get("actor_id", _actor_id(actor)))
	event.timestamp_seconds = historical_time
	event.description = str(reaction.get("event_description", ""))
	_emit_beats(
		event,
		"SUPERSEDED",
		"Authored reaction %s was replaced by %s for %s." % [
			event_id,
			replacement_event_id,
			_actor_display_name(actor),
		],
		{
			"superseded_by_event_id": replacement_event_id,
			"source_metadata": (reaction.get("source_metadata", {}) as Dictionary).duplicate(true),
		}
	)


func _invoke_cancel_handle(cancel_handle: Callable) -> void:
	if cancel_handle.is_valid():
		cancel_handle.call()


func _resolve_event(event: TimelineEvent) -> void:
	if event.event_type == TimelineEvent.EventType.ANNOTATION:
		if FIRE_BEATS.has(event.event_id):
			_resolve_fire_beat(event)
		else:
			_emit_beats(event, "CONTEXT", "Historical outcome retained as context only.")
		return

	var actor_id: String = event.actor_id
	if actor_id == _actor_id(selected_actor):
		_emit_beats(event, "PLAYER-CONTROLLED", "Player remains responsible for this historical actor.")
		return

	var actor: Actor = _actors_by_id.get(actor_id) as Actor
	if actor == null:
		_emit_beats(event, "SKIPPED", "No live actor is available for this beat.")
		return

	match event.event_type:
		TimelineEvent.EventType.MOVE_TO:
			_resolve_move(event, actor)
		TimelineEvent.EventType.RELOAD:
			if actor.reload_weapon():
				_emit_beats(event, "APPLIED", "Historical reload applied.")
			else:
				divergence_count += 1
				_emit_beats(event, "SKIPPED", "Reload is no longer possible for this actor.")
		TimelineEvent.EventType.STATE_CHANGE:
			_resolve_state(event, actor)
		TimelineEvent.EventType.WEAPON_TRANSITION:
			var weapon_slot: String = str(event.parameters.get("weapon_slot", "backup"))
			if actor.transition_weapon(weapon_slot):
				_emit_beats(event, "APPLIED", "Historical weapon transition applied.")
			else:
				divergence_count += 1
				_emit_beats(event, "SKIPPED", "Weapon transition is no longer possible for this actor.")
		TimelineEvent.EventType.FIRE_WEAPON:
			_resolve_fire_beat(event)
	if event.event_type == TimelineEvent.EventType.WEAPON_TRANSITION and FIRE_BEATS.has(event.event_id):
		_resolve_fire_beat(event)


func _resolve_fire_beat(event: TimelineEvent) -> void:
	var config_value: Variant = FIRE_BEATS.get(event.event_id)
	if not (config_value is Dictionary):
		_emit_beats(event, "CONTEXT", "Historical outcome retained as context only.")
		return
	var config: Dictionary = config_value
	var shooter_id: String = str(config.get("shooter", ""))
	var shooter: Actor = _actors_by_id.get(shooter_id) as Actor
	if shooter == null:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The documented shooter is not available in this run.")
		return
	if shooter == selected_actor:
		_emit_beats(event, "PLAYER-CONTROLLED", "Player controls this documented firing beat.")
		return
	if shooter.current_state == Actor.ActorState.INCAPACITATED or shooter.current_state == Actor.ActorState.DEAD:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The documented shooter cannot fire in the current run state.")
		return
	if shooter.current_weapon == null:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The documented shooter has no available weapon.")
		return
	var target_ids: Array = config.get("targets", []) as Array
	var living_targets: Array[Actor] = []
	var terminal_targets: Array[Actor] = []
	for target_id: Variant in target_ids:
		var target: Actor = _actors_by_id.get(str(target_id)) as Actor
		if target == null or target.current_state == Actor.ActorState.INCAPACITATED or target.current_state == Actor.ActorState.DEAD:
			if target != null:
				terminal_targets.append(target)
			continue
		living_targets.append(target)
	if living_targets.is_empty():
		var authored_terminal_targets: int = 0
		for target: Actor in terminal_targets:
			if _authored_terminal_actor_ids.has(_actor_id(target)):
				authored_terminal_targets += 1
		if authored_terminal_targets == terminal_targets.size():
			_emit_beats(
				event,
				"APPLIED",
				"Documented target state already reflects the authored historical outcome; no additional damage was invented."
			)
			return
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "No living documented target remains for this firing beat.")
		return
	var round_count: int = maxi(int(config.get("rounds", 1)), 1)
	var runtime: WeaponRuntime = WeaponRuntime.new()
	runtime.configure(shooter, _seed_for_event(event, shooter_id), true)
	var calibration: Dictionary = config.get("calibration", {}) as Dictionary
	if not calibration.is_empty():
		_prepare_calibrated_fire_beat(calibration, living_targets, runtime)
	if event.parameters.has("shot_offsets_seconds"):
		_queue_timed_fire_beat(event, config, shooter, living_targets, runtime, round_count)
		return
	var shots_fired: int = 0
	var hits_landed: int = 0
	for round_index: int in range(round_count):
		var target: Actor = living_targets[round_index % living_targets.size()]
		runtime.tick(1.0)
		var shot_result: Dictionary = _fire_modeled_round_with(
			shooter,
			target,
			runtime,
			_calibration_options(calibration)
		)
		if not bool(shot_result.get("fired", false)):
			continue
		shots_fired += 1
		if bool(shot_result.get("hit", false)):
			hits_landed += 1
	_emit_beats(event, "MODELED FIRE", "%s Fired %d modeled round(s); %d landed. %s" % [
		_actor_display_name(shooter),
		shots_fired,
		hits_landed,
		str(config.get("detail", "")),
	], _calibration_beat_metadata(calibration))


func _queue_timed_fire_beat(
		event: TimelineEvent,
		config: Dictionary,
		shooter: Actor,
		living_targets: Array[Actor],
		runtime: WeaponRuntime,
		round_count: int
) -> void:
	var offset_values: Variant = event.parameters.get("shot_offsets_seconds", [])
	if not (offset_values is Array) or (offset_values as Array).size() != round_count:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The modeled firing cadence does not match its round count.")
		return
	var shot_offsets: Array[float] = []
	var previous_offset: float = -1.0
	for offset_value: Variant in offset_values as Array:
		var offset: float = float(offset_value)
		if offset < 0.0 or offset < previous_offset:
			divergence_count += 1
			_emit_beats(event, "SKIPPED", "The modeled firing cadence has invalid shot offsets.")
			return
		shot_offsets.append(offset)
		previous_offset = offset
	_pending_fire_beats.append({
		"event": event,
		"config": config,
		"shooter": shooter,
		"targets": living_targets,
		"runtime": runtime,
		"start_time": historical_time,
		"shot_offsets": shot_offsets,
		"next_shot_index": 0,
		"last_shot_offset": -1.0,
		"shots_fired": 0,
		"hits_landed": 0,
		"round_count": round_count,
	})
	_emit_beats(
		event,
		"FIRE SCHEDULED",
		"%d modeled rounds scheduled across %.1f timeline seconds; shot outcomes remain simulated." % [
			round_count,
			shot_offsets[-1],
		],
		{
			"planned_shots": round_count,
			"cadence_end_seconds": historical_time + shot_offsets[-1],
			"source_note": event.source_note,
		}
	)


## Prepares a calibrated firing beat.
##
## Two graybox artifacts make the sourced final outcome unreachable without
## this step. The documented subjects are modeled at one co-located point, so
## a round addressed at one of them is rejected as a round at the other, and
## the vehicle's own collision shell intercepts every round before it reaches
## an occupant. The calibration places each subject at its own addressable
## interior point, gives the round a clear line to that point, and narrows
## the modeled dispersion cone.
##
## The round still resolves through the ordinary ray cast and wound model,
## so a calibrated beat can still miss.
func _prepare_calibrated_fire_beat(
		calibration: Dictionary,
		living_targets: Array[Actor],
		runtime: WeaponRuntime
	) -> void:
	var cone: float = float(calibration.get("cone_half_angle_degrees", 0.0))
	if _calibration_cone_override > 0.0:
		cone = _calibration_cone_override
	if cone > 0.0:
		runtime.spread_override_degrees = cone
	var offsets: Dictionary = calibration.get("subject_offsets", {}) as Dictionary
	for target: Actor in living_targets:
		var offset_value: Variant = offsets.get(_actor_id(target), null)
		if offset_value is Vector3:
			_place_calibrated_subject(target, offset_value as Vector3)


## Places a documented subject at its own addressable interior point.
##
## The offset is expressed in the subject vehicle's local space when that
## vehicle can be identified, so the placement follows the vehicle rather
## than a hand-typed world coordinate. When no vehicle can be identified the
## offset is applied in world space, which keeps the calibration usable in
## scenarios that model the encounter without the crash blockout.
func _place_calibrated_subject(target: Actor, local_offset: Vector3) -> void:
	var vehicle: Node3D = _vehicle_containing_actor(target)
	if vehicle != null:
		target.global_position = vehicle.global_transform * local_offset
	else:
		target.global_position = target.global_position + local_offset
	target.set_seated(true, 0.0)
	target.sync_visual_state()
	_sync_actor_collider(target)


## Pushes an actor's hit capsule to the physics server immediately.
##
## Godot applies a body transform during the next physics step, so a ray cast
## in the same frame would still test the previous position. The calibrated
## beat resolves its rounds immediately, so the capsule is synchronized here.
func _sync_actor_collider(actor: Actor) -> void:
	if actor == null:
		return
	var body: StaticBody3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as StaticBody3D
	if body == null:
		return
	PhysicsServer3D.body_set_state(
		body.get_rid(),
		PhysicsServer3D.BODY_STATE_TRANSFORM,
		body.global_transform
	)


func _calibration_options(calibration: Dictionary) -> Dictionary:
	if calibration.is_empty():
		return {}
	return {
		"aim_height_fraction": float(calibration.get(
			"aim_height_fraction",
			DEFAULT_MODELED_AIM_HEIGHT_FRACTION
		)),
		"exclude_target_vehicle": true,
	}


func _apply_cone_override(cone: float) -> void:
	_calibration_cone_override = cone


func _apply_exclusion_override(enabled: bool) -> void:
	_calibration_exclusion_override = enabled


func _calibration_beat_metadata(calibration: Dictionary) -> Dictionary:
	if calibration.is_empty():
		return {}
	return {
		"calibration_label": str(calibration.get("label", "")),
		"calibration_source_note": str(calibration.get("source_note", "")),
	}


func _next_pending_fire_time() -> float:
	var next_shot_time: float = INF
	for pending: Dictionary in _pending_fire_beats:
		var offsets: Array = pending.get("shot_offsets", []) as Array
		var shot_index: int = int(pending.get("next_shot_index", 0))
		if shot_index >= offsets.size():
			continue
		var shot_time: float = float(pending.get("start_time", historical_time)) \
			+ float(offsets[shot_index])
		next_shot_time = minf(next_shot_time, shot_time)
	return next_shot_time


func _resolve_pending_fire_at_current_time() -> void:
	for pending_index: int in range(_pending_fire_beats.size() - 1, -1, -1):
		var pending: Dictionary = _pending_fire_beats[pending_index]
		var offsets: Array = pending.get("shot_offsets", []) as Array
		var shot_index: int = int(pending.get("next_shot_index", 0))
		if shot_index >= offsets.size():
			continue
		var shot_time: float = float(pending.get("start_time", historical_time)) \
			+ float(offsets[shot_index])
		if shot_time > historical_time + 0.0001:
			continue
		var event: TimelineEvent = pending.get("event") as TimelineEvent
		var shooter: Actor = pending.get("shooter") as Actor
		var targets: Array = pending.get("targets", []) as Array
		var runtime: WeaponRuntime = pending.get("runtime") as WeaponRuntime
		if shooter == null or shooter.current_state in [Actor.ActorState.INCAPACITATED, Actor.ActorState.DEAD]:
			divergence_count += 1
			_emit_beats(event, "SKIPPED", "The shooter could not complete the modeled firing sequence.")
			_pending_fire_beats.remove_at(pending_index)
			continue
		if targets.is_empty():
			divergence_count += 1
			_emit_beats(event, "SKIPPED", "No modeled target remains for the firing sequence.")
			_pending_fire_beats.remove_at(pending_index)
			continue
		var interval: float = float(offsets[shot_index]) - float(pending.get("last_shot_offset", -1.0))
		runtime.tick(maxf(interval, 0.0))
		var target: Actor = targets[shot_index % targets.size()] as Actor
		var shot_result: Dictionary = _fire_modeled_round(shooter, target, runtime)
		if bool(shot_result.get("fired", false)):
			pending["shots_fired"] = int(pending.get("shots_fired", 0)) + 1
			if bool(shot_result.get("hit", false)):
				pending["hits_landed"] = int(pending.get("hits_landed", 0)) + 1
		pending["last_shot_offset"] = float(offsets[shot_index])
		pending["next_shot_index"] = shot_index + 1
		if shot_index + 1 >= offsets.size():
			var config: Dictionary = pending.get("config", {}) as Dictionary
			var duration: float = float(offsets[shot_index])
			_emit_beats(
				event,
				"MODELED FIRE",
				"%s fired %d modeled round(s) over %.1f seconds; %d landed. %s" % [
					_actor_display_name(shooter),
					int(pending.get("shots_fired", 0)),
					duration,
					int(pending.get("hits_landed", 0)),
					str(config.get("detail", "")),
				],
				{
					"modeled_shots_fired": int(pending.get("shots_fired", 0)),
					"modeled_hits_landed": int(pending.get("hits_landed", 0)),
					"cadence_duration_seconds": duration,
					"source_note": event.source_note,
				}
			)
			_pending_fire_beats.remove_at(pending_index)
		else:
			_pending_fire_beats[pending_index] = pending


func _fire_modeled_round(shooter: Actor, target: Actor, runtime: WeaponRuntime) -> Dictionary:
	if shooter == null or target == null or runtime == null or not runtime.try_fire():
		return {"fired": false, "hit": false}
	return _fire_modeled_round_with(shooter, target, runtime, {})


## Resolves one modeled round.
##
## `options` may carry a calibration entry. When it does, the round uses the
## calibrated dispersion cone, the calibrated aim height, and the
## calibrated subject placement, and it ignores the occupant's own vehicle
## shell so the round can reach an occupant inside that vehicle.
##
## The ray cast, the wound model, and the damage application are unchanged:
## a calibrated round can still miss, and a miss is still a miss.
func _fire_modeled_round_with(
		shooter: Actor,
		target: Actor,
		runtime: WeaponRuntime,
		options: Dictionary
) -> Dictionary:
	modeled_shots_fired += 1
	shooter.current_ammo = runtime.ammo
	var origin: Vector3 = shooter.global_position + Vector3.UP * shooter.get_eye_height()
	SoundEffects.play_gunshot(origin, runtime.weapon)
	var aim_fraction: float = float(options.get(
		"aim_height_fraction",
		DEFAULT_MODELED_AIM_HEIGHT_FRACTION
	))
	var target_position: Vector3 = target.global_position \
		+ Vector3.UP * (target.get_body_height() * aim_fraction)
	shooter.trigger_fire_pose(target_position)
	var direction: Vector3 = runtime.apply_spread((target_position - origin).normalized())
	var exclusions: Array[RID] = _exclusions_for_actor(shooter)
	if bool(options.get("exclude_target_vehicle", false)):
		exclusions.append_array(_vehicle_shell_exclusions_for_actor(target))
	var result: LiveShotResult = ShotResolver.resolve(
		shooter.get_world_3d(),
		origin,
		direction,
		runtime.weapon,
		exclusions,
		ShotResolver.DEFAULT_RANGE,
		target
	)
	if result.hit_success:
		modeled_hits_landed += 1
		var damage_scale: float = MODELED_PLAYER_DAMAGE_SCALE \
			if result.target_actor == selected_actor else 1.0
		result.target_actor.take_damage(
			result.damage * damage_scale,
			result.hit_location
		)
	return {"fired": true, "hit": result.hit_success}


## Returns the collision shells of the vehicle the actor is sitting inside.
##
## The graybox models an occupant's vehicle as a solid shell. A round fired
## at an occupant inside that vehicle is stopped by the shell before it
## reaches the occupant, which is a geometry artifact rather than a
## modeled ballistic result. Excluding the shell for a calibrated beat lets
## the ray reach the occupant without bypassing the resolver.
func _vehicle_shell_exclusions_for_actor(actor: Actor) -> Array[RID]:
	var exclusions: Array[RID] = []
	if actor == null:
		return exclusions
	var vehicle: Node3D = _vehicle_containing_actor(actor)
	if vehicle == null:
		return exclusions
	var collision: CollisionObject3D = vehicle.get_node_or_null(
		"VehicleCollision"
	) as CollisionObject3D
	if collision != null:
		exclusions.append(collision.get_rid())
	return exclusions


## Finds the scene vehicle whose body contains the actor's position.
func _vehicle_containing_actor(actor: Actor) -> Node3D:
	if actor == null:
		return null
	var best_vehicle: Node3D = null
	var best_distance: float = VEHICLE_ANCHOR_MAX_DISTANCE
	var scene_root: Node = actor.get_tree().current_scene
	if scene_root == null:
		return null
	for child: Node in _find_vehicle_nodes(scene_root):
		var vehicle: Node3D = child as Node3D
		if vehicle == null:
			continue
		if vehicle.get_node_or_null("VehicleCollision") == null:
			continue
		var distance: float = _horizontal_distance(actor.global_position, vehicle.global_position)
		if distance <= best_distance:
			best_distance = distance
			best_vehicle = vehicle
	return best_vehicle


func _find_vehicle_nodes(node: Node) -> Array[Node]:
	var found: Array[Node] = []
	if node.get_node_or_null("VehicleCollision") != null:
		found.append(node)
	for child: Node in node.get_children():
		found.append_array(_find_vehicle_nodes(child))
	return found


func _horizontal_distance(first: Vector3, second: Vector3) -> float:
	return Vector2(first.x - second.x, first.z - second.z).length()


func _exclusions_for_actor(actor: Actor) -> Array[RID]:
	var exclusions: Array[RID] = []
	if actor == null:
		return exclusions
	var collider: CollisionObject3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if collider != null:
		exclusions.append(collider.get_rid())
	return exclusions


func _seed_for_event(event: TimelineEvent, shooter_id: String) -> int:
	return 1986 + event.sequence * 17 + shooter_id.length()


func _actor_display_name(actor: Actor) -> String:
	if actor == null:
		return "Unknown actor"
	if actor.profile != null and not actor.profile.display_name.is_empty():
		return actor.profile.display_name
	return actor.name


func _resolve_move(event: TimelineEvent, actor: Actor) -> void:
	if actor.current_state == Actor.ActorState.INCAPACITATED or actor.current_state == Actor.ActorState.DEAD:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The actor can no longer follow the historical route.")
		return
	var destination: Variant = event.parameters.get("position")
	if not (destination is Vector3):
		_emit_beats(event, "SKIPPED", "The historical route has no valid destination.")
		return
	var waypoint_values: Variant = event.parameters.get("waypoints", [])
	if not (waypoint_values is Array):
		_emit_beats(event, "SKIPPED", "The historical route has invalid waypoints.")
		return
	var waypoints: Array[Vector3] = []
	for waypoint: Variant in waypoint_values:
		if waypoint is Vector3:
			waypoints.append(waypoint)
	var stand_after_waypoint: int = int(event.parameters.get("stand_after_waypoint", -1))
	if stand_after_waypoint < -1 or stand_after_waypoint >= waypoints.size():
		stand_after_waypoint = -1
	var arrive_seated: bool = str(event.parameters.get("arrival_posture", "standing")).to_lower() == "seated"
	var face_travel_direction: bool = bool(event.parameters.get("face_travel_direction", false))
	var footstep_style: String = str(event.parameters.get("movement_style", "walk"))
	var movement_speed_multiplier: float = float(event.parameters.get("movement_speed_multiplier", 1.0))
	var start_action: Callable = Callable(actor, "move_along").bind(
		destination,
		waypoints,
		stand_after_waypoint,
		arrive_seated,
		face_travel_direction,
		footstep_style,
		movement_speed_multiplier
	)
	var source_metadata: Dictionary = {
		"kind": "historical_timeline_route",
		"source_account": event.source_account,
		"historical_timestamp_seconds": event.timestamp_seconds,
		"timestamp_confidence": event.timestamp_confidence,
		"disputed": event.disputed,
	}
	if start_authored_reaction(
		event.event_id,
		event.description,
		actor,
		Callable(actor, "cancel_authored_movement"),
		source_metadata,
		start_action
	):
		if actor.move_duration <= 0.0:
			complete_authored_reaction(actor, event.event_id)
		_emit_beats(event, "APPLIED", "Historical route applied to the non-player actor.")
	else:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The actor cannot begin the historical route.")


func _resolve_state(event: TimelineEvent, actor: Actor) -> void:
	if actor.current_state == Actor.ActorState.DEAD and str(event.parameters.get("state", "")).to_upper() != "DEAD":
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "A dead actor cannot enter the recorded historical state.")
		return
	var state_name: String = str(event.parameters.get("state", "")).to_upper()
	match state_name:
		"IDLE":
			_authored_terminal_actor_ids.erase(_actor_id(actor))
			actor.set_actor_state(Actor.ActorState.IDLE)
		"MOVING":
			_authored_terminal_actor_ids.erase(_actor_id(actor))
			actor.set_actor_state(Actor.ActorState.MOVING)
		"FIRING":
			_authored_terminal_actor_ids.erase(_actor_id(actor))
			actor.set_actor_state(Actor.ActorState.FIRING)
		"RELOADING":
			_authored_terminal_actor_ids.erase(_actor_id(actor))
			actor.set_actor_state(Actor.ActorState.RELOADING)
		"WOUNDED":
			_authored_terminal_actor_ids.erase(_actor_id(actor))
			actor.set_actor_state(Actor.ActorState.WOUNDED)
		"INCAPACITATED":
			if actor.current_state == Actor.ActorState.INCAPACITATED \
					or actor.current_state == Actor.ActorState.DEAD:
				divergence_count += 1
				_emit_beats(event, "SKIPPED", "The actor cannot enter the authored historical incapacity state.")
				return
			actor.set_actor_state(Actor.ActorState.INCAPACITATED)
			_authored_terminal_actor_ids[_actor_id(actor)] = true
		"DEAD":
			if actor.current_state == Actor.ActorState.INCAPACITATED \
					or actor.current_state == Actor.ActorState.DEAD:
				divergence_count += 1
				_emit_beats(event, "SKIPPED", "The actor cannot enter the authored historical death state.")
				return
			actor.set_actor_state(Actor.ActorState.DEAD)
			_authored_terminal_actor_ids[_actor_id(actor)] = true
		_:
			divergence_count += 1
			_emit_beats(event, "SKIPPED", "The historical state is not recognized.")
			return
	var bleed_value: Variant = event.parameters.get("bleed_timer", null)
	if bleed_value != null:
		actor.bleed_timer = maxf(float(bleed_value), 0.0)
	_emit_beats(event, "APPLIED", "Historical state applied without inventing a damage amount.")


func _emit_beats(
		event: TimelineEvent,
		result: String,
		detail: String,
		metadata: Dictionary = {}
) -> void:
	var beat: Dictionary = {
		"event_id": event.event_id,
		"event_description": event.description,
		"timestamp": event.timestamp_seconds,
		"result": result,
		"detail": detail,
		"actor_id": event.actor_id,
	}
	if result == "SKIPPED" and _interrupted_reaction_by_actor.has(event.actor_id):
		beat["interrupted_by_event_id"] = str(_interrupted_reaction_by_actor[event.actor_id])
	beat.merge(metadata, true)
	beat_log.append(beat)
	beat_resolved.emit(event, result, detail)


func _compare_events(left: TimelineEvent, right: TimelineEvent) -> bool:
	if left.timestamp_seconds == right.timestamp_seconds:
		if left.sequence != right.sequence:
			return left.sequence < right.sequence
		return left.event_id < right.event_id
	return left.timestamp_seconds < right.timestamp_seconds


func _actor_id(actor: Actor) -> String:
	if actor == null:
		return ""
	if actor.profile != null and not actor.profile.actor_id.is_empty():
		return actor.profile.actor_id
	return actor.name
