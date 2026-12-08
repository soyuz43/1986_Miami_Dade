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
## The default playback rate, in historical seconds per real second.
##
## 1x is the only default. Historical seconds and real seconds coincide, so
## the player (moved by `FirstPersonController._process` on the real delta)
## and the director (which advances the world in historical time) share one
## clock. At the former 6x default the player was 6x too slow relative to the
## world and NPCs appeared to cross ground at roughly 14 m/s; at 1x NPCs move
## at their actual walking pace and the ~300 s run matches the Miami Herald's
## account of a gunfight lasting more than five minutes.
##
## This is a playback-rate correction only. The historical schedule -- event
## timestamps, shot offsets, route waypoints, bleed timers and ballistics -- is
## unchanged; only the wall-clock duration of a run changes.
const DEFAULT_TIMELINE_SPEED: float = 1.0
const MODELED_PLAYER_DAMAGE_SCALE: float = 0.2
const FIRE_BEATS: Dictionary = {
	"phase_1_opening_fire": {
		"shooter": "michael_platt",
		"targets": ["richard_manauzzi", "gordon_mcneill", "edmundo_mireles"],
		"rounds": 13,
		"detail": "Modeled representation of Anderson's reconstructed 13-round in-car sequence. Authored outcomes leave Manauzzi and Mireles unwounded in this phase; Manauzzi's shotgun wound is assigned to Matix, and Mireles's documented wound is assigned to the later Phase III beat.",
		"authored_wounds": {
			"richard_manauzzi": {"state": "UNCHANGED"},
			"gordon_mcneill": {"state": "RECORDED"},
			"edmundo_mireles": {"state": "UNCHANGED"},
		},
	},
	"phase_1_matix_shotgun": {
		"shooter": "william_matix",
		"targets": ["richard_manauzzi"],
		"rounds": 2,
		"detail": "Two modeled shotgun discharges at Manauzzi, the lower bound of the FBI ballistics section's \"Two and possibly three rounds of 12-gauge #6 shot were discharged by Matix\". COUNT CONFLICT: the FBI Part 1 summary says \"one and possibly two loads of #6 shot\", Anderson's weapons table says \"(1 round #6 shot fired)\", and LMGFL says \"once and possibly twice\". Officer.com says Matix struck Manauzzi \"twice\" and FBI Part 3a says Manauzzi \"was hit by two separate shotgun blasts as he exited\". POSSIBLE RECONCILIATION: the Law Dogs excerpt's single shot \"hitting Grogan's car\" and the Manauzzi pellet wounds are SEPARATE discharges, not contradictory accounts of one shot; the FBI independently documents a #6 shot pattern \"on the driver's side of Grogan's vehicle\". No source supplies individual shot times, so both rounds are modeled within this beat.",
		"authored_wounds": {
			"richard_manauzzi": {"state": "RECORDED"},
		},
	},
	"phase_1_mcneill_hood_fire": {
		"shooter": "gordon_mcneill",
		"targets": ["william_matix"],
		"rounds": 1,
		"detail": "One modeled representation of McNeill's return fire across Manauzzi's hood; the record attributes Matix's head-and-neck wounds to this fire.",
		"authored_wounds": {
			"william_matix": {"state": "RECORDED"},
		},
	},
	"phase_3_platt_targets_risner_orrantia": {
		"shooter": "michael_platt",
		"targets": ["gilbert_orrantia", "ronald_risner"],
		"rounds": 1,
		"detail": "Modeled representation of Platt firing across the street; the source does not establish a round count.",
		"authored_wounds": {
			"gilbert_orrantia": {"state": "RECORDED"},
			"ronald_risner": {"state": "UNCHANGED"},
		},
	},
	"phase_3_platt_wounds_mireles": {
		"shooter": "michael_platt",
		"targets": ["edmundo_mireles"],
		"rounds": 1,
		"detail": "One modeled Platt rifle shot at Mireles, placed after Platt's exit and Hanlon's approach per LMGFL's narrative order. The timing of Mireles's wound is disputed across three positions (FBI summary, FBI narrative, Anderson Phase I); this beat's placement is an explicit reconstruction choice, not a sourced chronology.",
		"authored_wounds": {
			"edmundo_mireles": {"state": "RECORDED"},
		},
	},
	"phase_3_platt_attacks_grogan_dove_vehicle": {
		"shooter": "michael_platt",
		"targets": ["benjamin_grogan", "jerry_dove", "john_hanlon"],
		"rounds": 1,
		"detail": "One modeled representation of Platt's close-range attack; the FBI report documents Hanlon wounded again and Grogan and Dove killed in this attack.",
		"authored_wounds": {
			"benjamin_grogan": {"state": "RECORDED"},
			"jerry_dove": {"state": "RECORDED"},
			"john_hanlon": {"state": "RECORDED"},
		},
	},
	"phase_4_mireles_shotgun": {
		"shooter": "edmundo_mireles",
		"targets": ["michael_platt", "william_matix"],
		"rounds": 1,
		"detail": "Modeled representation of Mireles firing the shotgun; the source does not establish a round count.",
		"authored_wounds": {
			"michael_platt": {"state": "RECORDED"},
			"william_matix": {"state": "UNCHANGED"},
		},
	},
	"phase_4_final_rounds": {
		"shooter": "edmundo_mireles",
		"targets": ["michael_platt", "william_matix"],
		"rounds": 6,
		"authored_seat_anchors": true,
		"detail": "Modeled representation of Mireles's documented six final revolver rounds; hit outcomes remain simulated.",
		"authored_wounds": {
			"michael_platt": {"state": "RECORDED"},
			"william_matix": {"state": "RECORDED"},
		},
	},
}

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
var _fired_beat_ids: Dictionary = {}

## Per-beat record of which documented targets a modeled round actually
## reached, and which it did not.
##
## A documented attacker who fires is not the same as a documented attacker
## who hits. The authored casualty events depend on the latter, so the
## director records both facts per beat rather than only that the beat fired.
var _beat_reached_actor_ids: Dictionary = {}
var _beat_missed_actor_ids: Dictionary = {}


## Participants whose wounds the historical record documents.
##
## A round that reaches one of these actors still resolves through the
## resolver, but the resulting wound state comes from the authored record
## rather than from a damage threshold.
const DOCUMENTED_PARTICIPANT_IDS: Array[String] = [
	"richard_manauzzi",
	"gordon_mcneill",
	"edmundo_mireles",
	"john_hanlon",
	"gilbert_orrantia",
	"ronald_risner",
	"benjamin_grogan",
	"jerry_dove",
	"michael_platt",
	"william_matix",
]

## Seat anchors for the documented occupants of the Grogan/Dove Buick.
##
## The timeline's entry routes place both subjects at the Buick's vehicle
## origin, so a round addressed at one of them is rejected as a round at the
## other. The sources place Platt in the driver's seat and Matix in the
## passenger seat of that car, so the final beat addresses each subject at
## its own documented seat.
const FINAL_BEAT_SEAT_ANCHORS: Dictionary = {
	"michael_platt": Vector3(-4.38, 0.62, -14.65),
	"william_matix": Vector3(-5.22, 0.62, -14.65),
}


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
	_fired_beat_ids.clear()
	_beat_reached_actor_ids.clear()
	_beat_missed_actor_ids.clear()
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
	var target_historical_time: float = minf(
		scenario_elapsed * timeline_speed,
		_timeline_end_time()
	)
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


## The last historical second the timeline covers.
##
## The director must not carry actors past the end of the recorded
## encounter. Advancing beyond it would run the wound bleed timers down
## past the documented endpoint, which would invent an incapacitation the
## record does not describe.
func _timeline_end_time() -> float:
	if timeline != null and timeline.duration_seconds > 0.0:
		return timeline.duration_seconds
	if _events.is_empty():
		return 0.0
	return _events.back().timestamp_seconds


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
	var actor: Actor = _actors_by_id.get(actor_id) as Actor
	if actor == null:
		_emit_beats(event, "SKIPPED", "No live actor is available for this beat.")
		return
	if actor_id == _actor_id(selected_actor) and _is_authored_wound_event(event):
		_resolve_authored_wound(event, actor)
		return
	if actor_id == _actor_id(selected_actor) and _is_authored_recovery_event(event):
		_resolve_authored_recovery(event, actor)
		return
	if actor_id == _actor_id(selected_actor):
		_emit_beats(event, "PLAYER-CONTROLLED", "Player remains responsible for this historical actor.")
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
	var authored_wounds: Dictionary = _authored_wounds_for_config(config)
	if bool(config.get("authored_seat_anchors", false)):
		_place_targets_at_authored_seats(living_targets)
	if event.parameters.has("shot_offsets_seconds"):
		_queue_timed_fire_beat(event, config, shooter, living_targets, runtime, round_count, authored_wounds)
		return
	var shots_fired: int = 0
	var hits_landed: int = 0
	for round_index: int in range(round_count):
		var target: Actor = living_targets[round_index % living_targets.size()]
		if target.current_state == Actor.ActorState.INCAPACITATED \
				or target.current_state == Actor.ActorState.DEAD:
			# The documented target has already reached the recorded outcome,
			# so no further round is fired at them.
			continue
		runtime.tick(1.0)
		var shot_result: Dictionary = _fire_modeled_round(shooter, target, runtime, authored_wounds)
		if not bool(shot_result.get("fired", false)):
			continue
		shots_fired += 1
		var landed: bool = bool(shot_result.get("hit", false))
		_record_round_outcome(event.event_id, target, landed)
		if landed:
			hits_landed += 1
	if shots_fired > 0:
		_fired_beat_ids[event.event_id] = true
	_emit_beats(event, "MODELED FIRE", "%s Fired %d modeled round(s); %d landed. %s" % [
		_actor_display_name(shooter),
		shots_fired,
		hits_landed,
		str(config.get("detail", "")),
	])


## Records whether a modeled round addressed at `target` actually reached it.
##
## The record is per beat and per actor, because a beat that fires one round
## at a pool of targets reaches at most one of them. A later authored casualty
## event consults this so a documented death cannot be applied to an actor no
## round reached.
func _record_round_outcome(beat_id: String, target: Actor, landed: bool) -> void:
	if beat_id.is_empty() or target == null:
		return
	var target_id: String = _actor_id(target)
	if target_id.is_empty():
		return
	var reached: Dictionary = {}
	if _beat_reached_actor_ids.has(beat_id):
		reached = _beat_reached_actor_ids[beat_id] as Dictionary
	var missed: Dictionary = {}
	if _beat_missed_actor_ids.has(beat_id):
		missed = _beat_missed_actor_ids[beat_id] as Dictionary
	if landed:
		reached[target_id] = true
		missed.erase(target_id)
		_beat_reached_actor_ids[beat_id] = reached
		_beat_missed_actor_ids[beat_id] = missed
		return
	# A later round in the same beat may still reach this actor, so a miss is
	# only recorded when no round of the beat has reached them yet.
	if not reached.has(target_id):
		missed[target_id] = true
		_beat_missed_actor_ids[beat_id] = missed


## Reports whether a firing beat's modeled rounds actually reached an actor.
##
## Returns true when the beat did not fire at all, so the caller can separate
## "the documented attack never happened" from "the documented attack missed".
func _beat_reached_actor(beat_id: String, actor_id: String) -> bool:
	if beat_id.is_empty() or actor_id.is_empty():
		return false
	if not _beat_reached_actor_ids.has(beat_id):
		return false
	return (_beat_reached_actor_ids[beat_id] as Dictionary).has(actor_id)


## Reports whether a firing beat fired but no round reached an actor.
func _beat_missed_actor(beat_id: String, actor_id: String) -> bool:
	if beat_id.is_empty() or actor_id.is_empty():
		return false
	if not _beat_missed_actor_ids.has(beat_id):
		return false
	return (_beat_missed_actor_ids[beat_id] as Dictionary).has(actor_id)


## Reads the authored wound outcomes a firing beat specifies.
##
## The outcomes are scoped to the beat so a later beat can carry a different
## recorded outcome for the same actor.
func _authored_wounds_for_config(config: Dictionary) -> Dictionary:
	var wounds: Dictionary = {}
	var configured: Variant = config.get("authored_wounds", {})
	if not (configured is Dictionary):
		return wounds
	for target_id: Variant in (configured as Dictionary).keys():
		var wound_value: Variant = (configured as Dictionary)[target_id]
		if wound_value is Dictionary:
			wounds[str(target_id)] = (wound_value as Dictionary).duplicate(true)
	return wounds


## Places the documented occupants of the subject vehicle at their own seats.
##
## The timeline's entry routes model both subjects at the Buick's vehicle
## origin. A round addressed at one of them then reaches the other first,
## which the resolver rejects as a non-target interception. The sources place
## Platt in the driver's seat and Matix in the passenger seat, so the final
## beat addresses each subject where the record places him.
func _place_targets_at_authored_seats(targets: Array[Actor]) -> void:
	for target: Actor in targets:
		var anchor_value: Variant = FINAL_BEAT_SEAT_ANCHORS.get(_actor_id(target))
		if not (anchor_value is Vector3):
			continue
		target.global_position = anchor_value as Vector3
		target.set_seated(true, 0.0)
		target.sync_visual_state()
		_sync_actor_collider(target)


## Pushes an actor's hit capsule to the physics server immediately.
##
## Godot applies a body transform during the next physics step, so a ray cast
## in the same frame would still test the previous position.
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


func _queue_timed_fire_beat(
		event: TimelineEvent,
		config: Dictionary,
		shooter: Actor,
		living_targets: Array[Actor],
		runtime: WeaponRuntime,
		round_count: int,
		authored_wounds: Dictionary = {}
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
		"authored_wounds": authored_wounds,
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
		var shot_result: Dictionary = _fire_modeled_round(
			shooter,
			target,
			runtime,
			pending.get("authored_wounds", {}) as Dictionary
		)
		if bool(shot_result.get("fired", false)):
			_fired_beat_ids[event.event_id] = true
			pending["shots_fired"] = int(pending.get("shots_fired", 0)) + 1
			var landed: bool = bool(shot_result.get("hit", false))
			_record_round_outcome(event.event_id, target, landed)
			if landed:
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


func _fire_modeled_round(
		shooter: Actor,
		target: Actor,
		runtime: WeaponRuntime,
		authored_wounds: Dictionary = {}
) -> Dictionary:
	if shooter == null or target == null or runtime == null or not runtime.try_fire():
		return {"fired": false, "hit": false}
	modeled_shots_fired += 1
	shooter.current_ammo = runtime.ammo
	var origin: Vector3 = shooter.global_position + Vector3.UP * shooter.get_eye_height()
	SoundEffects.play_gunshot(origin, runtime.weapon)
	var target_position: Vector3 = target.global_position \
		+ Vector3.UP * (target.get_body_height() * 0.62)
	shooter.trigger_fire_pose(target_position)
	var direction: Vector3 = runtime.apply_spread((target_position - origin).normalized())
	var result: LiveShotResult = ShotResolver.resolve(
		shooter.get_world_3d(),
		origin,
		direction,
		runtime.weapon,
		_exclusions_for_actor(shooter),
		ShotResolver.DEFAULT_RANGE,
		target
	)
	if result.hit_success:
		modeled_hits_landed += 1
		var damage_scale: float = MODELED_PLAYER_DAMAGE_SCALE \
			if result.target_actor == selected_actor else 1.0
		result.target_actor.take_damage(
			result.damage * damage_scale,
			result.hit_location,
			_authored_wound_for(result.target_actor, authored_wounds),
			direction
		)
	return {"fired": true, "hit": result.hit_success}


## Returns the wound outcome that the historical record specifies for a
## documented participant, or an empty dictionary when the record leaves the
## outcome open.
##
## The resolver still decides whether a round reached the actor and how much
## damage it carried; only the resulting state comes from the record. That
## keeps a documented casualty's outcome authored rather than derived from a
## threshold, while a round the record does not mention keeps its stochastic
## outcome.
func _authored_wound_for(target: Actor, authored_wounds: Dictionary) -> Dictionary:
	if target == null:
		return {}
	var target_id: String = _actor_id(target)
	if not DOCUMENTED_PARTICIPANT_IDS.has(target_id):
		return {}
	return authored_wounds.get(target_id, {}) as Dictionary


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
	if _is_authored_wound_event(event):
		_resolve_authored_wound(event, actor)
		return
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


## Reports whether an event carries a wound the record documents.
##
## These events are the authored source of the outcome for a documented
## casualty, so the director resolves them through the authored path rather
## than the generic state path.
func _is_authored_wound_event(event: TimelineEvent) -> bool:
	return bool(event.parameters.get("authored_wound", false))


## Reports whether an event carries a recovery the record documents.
##
## A recovery is not a wound. It is kept on its own flag rather than reusing
## `authored_wound` so that the authored-wound path, which only ever moves an
## actor into an injured or terminal state, cannot be reached by an event
## whose purpose is to restore the actor to a non-injured state.
func _is_authored_recovery_event(event: TimelineEvent) -> bool:
	return bool(event.parameters.get("authored_recovery", false))


## Applies a documented recovery to the selected actor.
##
## The record documents that this actor was incapacitated and later regained
## consciousness. That outcome is authored from the record, not produced by
## player agency, so it is applied to a selected actor rather than reported as
## PLAYER-CONTROLLED.
##
## The recovery is applied only from the documented incapacitated state. An
## actor who was never incapacitated -- because the player prevented the
## documented attack -- has nothing to recover from, so the event is reported
## as a divergence rather than forcing the actor into IDLE. A dead actor
## cannot recover at all.
func _resolve_authored_recovery(event: TimelineEvent, actor: Actor) -> void:
	if actor.current_state == Actor.ActorState.DEAD:
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "A dead actor cannot recover from the documented incapacitation.")
		return
	if actor.current_state != Actor.ActorState.INCAPACITATED:
		divergence_count += 1
		_emit_beats(
			event,
			"SKIPPED",
			"The actor was never incapacitated, so the documented recovery does not apply."
		)
		return
	var state_name: String = str(event.parameters.get("state", "IDLE")).to_upper()
	if state_name != "IDLE":
		divergence_count += 1
		_emit_beats(event, "SKIPPED", "The documented recovery state is not recognized.")
		return
	_authored_terminal_actor_ids.erase(_actor_id(actor))
	actor.set_actor_state(Actor.ActorState.IDLE)
	_emit_beats(event, "APPLIED", "Documented recovery applied from the historical record.")


## Reports whether the selected actor has a documented recovery still to come.
##
## The incapacitation event names its own recovery event, so a run can ask
## whether the actor is waiting on a documented return to consciousness
## without scanning the timeline for it.
func has_pending_authored_recovery(actor: Actor) -> bool:
	if actor == null or actor != selected_actor:
		return false
	if actor.current_state != Actor.ActorState.INCAPACITATED:
		return false
	for event: TimelineEvent in _events:
		if event == null or event.actor_id != _actor_id(actor):
			continue
		if not _is_authored_recovery_event(event):
			continue
		if event.timestamp_seconds > historical_time:
			return true
	return false


## Applies a wound that the historical record documents.
##
## The record states the outcome and the bleed duration. Neither is derived
## from a damage threshold, so the state is applied from the record directly.
## When the actor is already in the recorded state, the event is reported as
## applied rather than inventing a second injury.
func _resolve_authored_wound(event: TimelineEvent, actor: Actor) -> void:
	var state_name: String = str(event.parameters.get("state", "")).to_upper()
	var bleed_value: Variant = event.parameters.get("bleed_timer", null)
	var required_beat: String = str(event.parameters.get("requires_beat", ""))
	if not required_beat.is_empty() and not _fired_beat_ids.has(required_beat):
		# The documented attacker could not perform the attack, so the
		# documented wound is not applied. The encounter diverges from the
		# record because the player changed it.
		divergence_count += 1
		_emit_beats(
			event,
			"SKIPPED",
			"The documented attacker did not perform %s, so the recorded wound was not applied." % required_beat
		)
		return
	if actor == selected_actor \
			and not required_beat.is_empty() \
			and actor.current_state != Actor.ActorState.DEAD \
			and actor.current_state != Actor.ActorState.INCAPACITATED \
			and not _beat_reached_actor(required_beat, _actor_id(actor)):
		# The player is responsible for this actor's outcome, so the recorded
		# fate is only applied when the documented attack actually reached
		# them. A beat that fired at a different member of its target pool, or
		# that missed, leaves the player-controlled actor alive.
		#
		# Non-player documented casualties keep the record-driven behaviour:
		# their authored outcomes state the casualty, and a single modeled
		# round cannot reach every member of a beat's target pool.
		divergence_count += 1
		var actor_id_for_detail: String = _actor_id(actor)
		var miss_detail: String = (
			"%s fired, but no modeled round reached %s, so the recorded outcome was not applied."
			% [required_beat, actor_id_for_detail]
			if _beat_missed_actor(required_beat, actor_id_for_detail)
			else "%s did not address %s, so the recorded outcome was not applied."
			% [required_beat, actor_id_for_detail]
		)
		_emit_beats(event, "SKIPPED", miss_detail)
		return
	if state_name == "DEAD":
		if actor.current_state == Actor.ActorState.DEAD \
				or actor.current_state == Actor.ActorState.INCAPACITATED:
			# The actor cannot reach the recorded outcome from here, which
			# means the player's intervention changed the encounter.
			divergence_count += 1
			_emit_beats(
				event,
				"SKIPPED",
				"The player changed this actor's outcome before the recorded death could be applied."
			)
			return
		actor.set_actor_state(Actor.ActorState.DEAD)
		_authored_terminal_actor_ids[_actor_id(actor)] = true
		_emit_beats(
			event,
			"APPLIED",
			"Documented death applied from the historical record without inventing a damage amount."
		)
		return
	if state_name == "INCAPACITATED":
		if actor.current_state == Actor.ActorState.INCAPACITATED \
				or actor.current_state == Actor.ActorState.DEAD:
			divergence_count += 1
			_emit_beats(event, "SKIPPED", "The actor cannot enter the recorded incapacity state from the current state.")
			return
		actor.set_actor_state(Actor.ActorState.INCAPACITATED)
		_authored_terminal_actor_ids[_actor_id(actor)] = true
		_emit_beats(event, "APPLIED", "Documented incapacity applied from the historical record.")
		return
	if state_name == "WOUNDED":
		if actor.current_state == Actor.ActorState.INCAPACITATED \
				or actor.current_state == Actor.ActorState.DEAD:
			divergence_count += 1
			_emit_beats(event, "SKIPPED", "The actor cannot enter the recorded wound state from the current state.")
			return
		actor.set_actor_state(Actor.ActorState.WOUNDED)
		if bleed_value != null:
			actor.bleed_timer = maxf(float(bleed_value), 0.0)
		_emit_beats(
			event,
			"APPLIED",
			"Documented wound applied from the historical record without inventing a damage amount."
		)
		return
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
