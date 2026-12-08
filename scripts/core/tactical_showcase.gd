class_name TacticalShowcase
extends Node

const HistoricalScenarioDirectorScript = preload("res://scripts/core/historical_scenario_director.gd")
const ScreenEffectsScript = preload("res://scripts/effects/screen_effects.gd")

signal historical_divergence_detected(timestamp_seconds: float, title: String, detail: String)
signal tactical_run_finished(report: Dictionary)
signal player_wounded(damage: float, hit_location: String)

## Live tactical branch for the Miami shootout graybox.
##
## This intentionally sits outside SimulationManager. Baseline replay remains
## deterministic; live combat, traversal, and player interventions are a
## separate modeled run with their own log.

enum ObjectivePhase {
	EXIT,
	HOOD,
	COVER,
	ENGAGE,
	ESCAPE,
	COMPLETE,
	FAILED,
}

enum CompanionPhase {
	NONE,
	SUPPRESSION,
	BLOCKED_DOOR,
	WINDOW_EXIT,
	HOOD_VAULT,
	COVER,
	COMPLETE,
	INTERRUPTED,
}

const WINDOW_THROUGH_POSITION: Vector3 = CrashGeometry.SUBJECT_PASSENGER_WINDOW_POSITION
const WINDOW_CLEAR_POSITION: Vector3 = CrashGeometry.SUBJECT_CUTLASS_ROOF_ENTRY_POSITION
const WINDOW_EXIT_POSITION: Vector3 = CrashGeometry.SUBJECT_CUTLASS_ROOF_EXIT_POSITION
const WINDOW_EXIT_SEGMENT_DURATION: float = 0.70
const WINDOW_EXIT_DURATION_SECONDS: float = WINDOW_EXIT_SEGMENT_DURATION * 4.0
const VAULT_START_POSITION: Vector3 = CrashGeometry.SUBJECT_VAULT_START_POSITION
const VAULT_END_POSITION: Vector3 = CrashGeometry.SUBJECT_VAULT_END_POSITION
const COVER_POSITION: Vector3 = Vector3(19.5, 0.0, -18.0)
const ENGAGE_POSITION: Vector3 = Vector3(2.0, 0.0, -15.8)
const ESCAPE_POSITION: Vector3 = Vector3(-3.45, 0.0, -14.75)
const MOVEMENT_LOG_INTERVAL: float = 0.75
const OPPONENT_IDS: Array[String] = ["benjamin_grogan", "jerry_dove"]
const SUBJECT_IDS: Array[String] = ["michael_platt", "william_matix"]
const PLATT_ACTOR_ID: String = "michael_platt"
## The role this slice's objective, marker and HUD are authored for.
##
## Scoped by actor id rather than by a new `ActorProfile.Objective` value. The
## enum is faction-gated through `has_valid_objective`, which two required
## verifiers assert for every roster profile, so widening it would have to move
## those assertions to stay honest. This slice must not re-target an existing
## assertion, so the role keeps its roster objective and the slice's own
## objective is layered on top by id.
const MANAUZZI_ACTOR_ID: String = "richard_manauzzi"
const FIRST_SUPPRESSION_BURST_COUNT: int = 8
const SECOND_SUPPRESSION_BURST_COUNT: int = 6
const SUPPRESSION_ROUND_COUNT: int = FIRST_SUPPRESSION_BURST_COUNT + SECOND_SUPPRESSION_BURST_COUNT
const SUPPRESSION_ROUND_INTERVAL: float = 0.12
const INTER_BURST_PAUSE_SECONDS: float = 2.5
const FIRST_SUPPRESSION_BURST_DURATION_SECONDS: float = \
	(FIRST_SUPPRESSION_BURST_COUNT - 1) * SUPPRESSION_ROUND_INTERVAL
const SECOND_SUPPRESSION_BURST_DURATION_SECONDS: float = \
	(SECOND_SUPPRESSION_BURST_COUNT - 1) * SUPPRESSION_ROUND_INTERVAL
const SUPPRESSION_SEQUENCE_DURATION_SECONDS: float = \
	FIRST_SUPPRESSION_BURST_DURATION_SECONDS \
	+ INTER_BURST_PAUSE_SECONDS \
	+ SECOND_SUPPRESSION_BURST_DURATION_SECONDS
const COMPANION_TRAVERSAL_DURATION_SECONDS: float = \
	SUPPRESSION_SEQUENCE_DURATION_SECONDS \
	+ WINDOW_EXIT_DURATION_SECONDS \
	+ 0.20 + 0.34 + 0.38 + 0.50
const SUPPRESSION_TARGET_IDS: Array[String] = ["richard_manauzzi", "gordon_mcneill"]
const OPPONENT_REPORT_INTERVAL: int = 25
const PLAYER_REPORT_INTERVAL: int = 10
const BLOCKED_DOOR_MESSAGE: String = "DRIVER DOOR PINNED [CORROBORATED]; MANAUZZI ADJACENCY [MODELED]. PASSENGER EXIT [CORROBORATED]; CUTLASS ROOF/HOOD [MODELED]."
const COMPANION_ROUTE_ID: String = "tactical_companion_platt_traversal"
const COMPANION_ROUTE_DESCRIPTION: String = "CORROBORATED passenger-side window exit (Firearms News); MODELED climb onto the Cutlass roof and across its hood."
const DRIVER_SEAT_LOCAL_POSITION: Vector3 = Vector3(-0.42, 0.62, -0.35)
const PASSENGER_SEAT_LOCAL_POSITION: Vector3 = Vector3(0.42, 0.62, -0.35)
## Distance from the player camera beyond which a blocked shot's audible cue
## is suppressed. This governs sound only. The visual cover flash is gated
## separately by ScreenEffects.COVER_FLASH_MAX_DISTANCE, which is wider.
const COVER_IMPACT_AUDIO_RADIUS: float = 18.0
## Objective text shown while the selected actor is in a documented
## temporary incapacitation. The recovery is authored from the record, so the
## message attributes it to the record rather than to player agency.
const DOWNED_MESSAGE: String = "You are unconscious. The record documents that you regain consciousness; this recovery is authored from the record, not a player action."
const RECOVERED_MESSAGE: String = "You regain consciousness, as the record documents. The encounter continues from the simulated state."

## The Manauzzi slice's cover target and completion zone.
##
## The position is the timeline's own authored cover endpoint
## (`phase_1_manauzzi_cover`), so the objective points at the same place the
## historical schedule sends him. Only the completion test is authored here.
const MANAUZZI_COVER_POSITION: Vector3 = Vector3(-10.5, 0.0, -15.0)
## Horizontal distance from the endpoint within which cover counts as reached.
##
## Deliberately smaller than the existing ESCAPE (1.8), COVER (2.0) and ENGAGE
## (2.2) radii, and paired with the west-of-wall condition below. See
## `is_in_manauzzi_cover_zone`.
const MANAUZZI_COVER_RADIUS: float = 1.0
const MANAUZZI_OBJECTIVE_LABEL: String = "SURVIVE AND REACH COVER"
const MANAUZZI_OBJECTIVE_MESSAGE: String = "Survive the first exchange and get behind the west wall."
const MANAUZZI_COVER_MARKER_TEXT: String = "REACH COVER: WEST WALL"
const MANAUZZI_COMPLETE_MESSAGE: String = "You reached cover behind the west wall alive."
## One sourced sentence setting the unarmed, under-fire situation. FBI
## Shooting Incident (June 5, 1986), Part 1 of 4, narrative.
const MANAUZZI_BRIEFING: String = "His revolver was knocked to the floor in the crash; he exited unarmed and was immediately taken under fire."
## Prompt surfaced while incoming fire is being resolved at the player. It is a
## prompt only: it never forces input and never gates a simulation value.
const MANAUZZI_DUCK_PROMPT: String = "CTRL: DUCK"

var selected_actor: Actor = null
## Direction of the player's most recent shot, in WORLD space. Presentation
## only: it selects the direction-aware death fall of whatever it strikes.
var _last_player_shot_direction: Vector3 = Vector3.ZERO
var target_actor: Actor = null
var tactical_run: TacticalRunState = null
var after_action_report: Dictionary = {}
var intervention_log: Array[String] = []
var objective_phase: ObjectivePhase = ObjectivePhase.EXIT
var objective_message: String = ""
var is_complete: bool = false
var companion_phase: CompanionPhase = CompanionPhase.NONE
## Round counters for the tactical branch. The player and the opponents
## both fire suppressive volume, so the HUD reports rounds fired and hits
## landed rather than only magazine state.
var player_shots_fired: int = 0
var player_hits_landed: int = 0
var player_rounds_on_cover: int = 0

var _last_logged_position: Vector3 = Vector3.ZERO
var _weapon: WeaponRuntime = WeaponRuntime.new()
var _ai_controllers: Array[TacticalAIController] = []
var _opponents: Array[Actor] = []
var _objective_targets: Array[Actor] = []
var _objective_subjects: Array[Actor] = []
var _player_controller: FirstPersonController = null
var _screen_effects: ScreenEffectsScript = null
var _camera: Camera3D = null
var _vaulting: bool = false
var _exiting_window: bool = false
var _active_tween: Tween = null
var _objective_marker: Label3D = null
var _door_blocked_marker: Label3D = null
var _door_jam_visual: MeshInstance3D = null
var _companion_platt: Actor = null
var _observed_traversal_actors: Array[Actor] = []
var _pending_player_action_causes: Dictionary = {}
var _companion_suppression_runtime: WeaponRuntime = WeaponRuntime.new()
var _suppression_target: Actor = null
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _opponent_shots_reported: int = 0
var _opponent_hits_reported: int = 0
var _player_shots_reported: int = 0
var _opponent_suppression_shots_fired: int = 0
var _historical_director = null
var historical_scenario_enabled: bool = false
## True once a divergent run has continued past the source-labeled timeline's
## endpoint with the encounter still unresolved.
##
## The director has no authored beats beyond the record, so it is stopped when
## this is set. The run itself keeps simulating under counterfactual rules and
## remains bound by its own timeout.
var post_record_phase: bool = false
## True while the selected actor is in a documented temporary incapacitation
## whose recovery event has not yet resolved.
##
## The record documents actors who were knocked unconscious and later
## regained consciousness. During that window the run is not over: the
## director keeps running toward the documented recovery, player input is
## disabled, and the run stays bound by its own timeout.
var downed_phase: bool = false
## Every actor in the run, retained so the post-record phase can keep
## advancing non-player simulation after the director stops.
##
## The director marks every non-player actor `simulation_clock_controlled` and
## advances them itself from the timeline clock. Once the director is stopped
## at the record's endpoint, nothing else would advance them, so a divergent
## run would freeze every non-player actor in place while the player kept
## moving. This list is what lets the post-record phase take over that
## responsibility.
var _run_actors: Array[Actor] = []
## The selected actor's roster crash-loss flag, resolved once in `start`.
##
## `CrashRoster.build_occupants()` allocates ten `SceneOccupant` resources and
## their source notes on every call, and the HUD redraws every frame, so
## reading this from the roster per redraw was allocating the whole roster just
## to read one flag that cannot change during a run. `start` already performs
## the same lookup for the loadout decision, so the result is kept here and
## reused by the HUD and the firing-denial message.
var _selected_disarmed_by_crash: bool = false
## Presentation kill-switch for the cover-impact slice.
##
## Gameplay still resolves the shot, counts it against cover, and records it in
## the intervention log; only the screen flash and the audible cue are
## suppressed. This exists so the cover-impact verifier can run the SAME
## scenario twice through the real firing path and prove that presentation
## changes no simulation state. It must never gate damage, hit resolution,
## actor state, or the simulation RNG.
var cover_impact_feedback_enabled: bool = true
## NON-VACUITY kill-switch for the Manauzzi slice's objective authoring.
##
## With this false the role falls through to the generic non-Platt objective,
## so the slice verifier can prove its role-specific marker and message guards
## can fail. Never set by production; the slice's default is true.
var manauzzi_objective_authoring_enabled: bool = true
## NON-VACUITY kill-switch for the Manauzzi slice's cover completion test.
##
## With this false the cover zone accepts nothing, so the slice verifier can
## prove the completion guard can fail. Never set by production; the slice's
## default is true.
var manauzzi_cover_zone_enabled: bool = true
## True while the Manauzzi slice's duck prompt should be shown.
##
## Set when a round is resolved at the player and cleared when the fire stops.
## Presentation only: no reader of this flag feeds a simulation value, and it
## is never used to gate, delay, or alter a shot, a beat, or an actor state.
var manauzzi_duck_prompt_visible: bool = false
## How long after the last resolved round the duck prompt stays up, in seconds.
##
## The opening volley is unevenly spaced, so a prompt that vanished the instant a
## gap began would flicker. This is a presentation hold, not a timer that any
## gameplay value reads.
const MANAUZZI_DUCK_PROMPT_HOLD: float = 1.5
var _manauzzi_duck_prompt_remaining: float = 0.0


func start(parent: Node3D, actors: Array[Actor], selected: Actor, historical_scenario: bool = false) -> bool:
	clear_scene_objects()
	intervention_log.clear()
	historical_scenario_enabled = historical_scenario
	player_shots_fired = 0
	player_hits_landed = 0
	player_rounds_on_cover = 0
	_opponent_shots_reported = 0
	_opponent_hits_reported = 0
	_player_shots_reported = 0
	_opponent_suppression_shots_fired = 0
	selected_actor = selected
	if selected_actor == null:
		return false
	_run_actors.clear()
	for actor: Actor in actors:
		if actor != null:
			_run_actors.append(actor)
	if not _run_actors.has(selected_actor):
		_run_actors.append(selected_actor)
	for actor: Actor in actors:
		_observe_actor_terminal_state(actor)
	_observe_actor_terminal_state(selected_actor)
	if selected_actor.profile != null:
		selected_actor.current_health = maxf(selected_actor.profile.starting_health, 1.0)
	if selected_actor.current_state == Actor.ActorState.DEAD:
		selected_actor.set_actor_state(Actor.ActorState.IDLE)
	if selected_actor.profile != null and selected_actor.profile.actor_id in ["michael_platt", "william_matix"]:
		target_actor = _find_actor(actors, "benjamin_grogan")
	elif selected_actor.profile != null and selected_actor.profile.faction == ActorProfile.Faction.FBI:
		target_actor = _find_actor(actors, PLATT_ACTOR_ID)
	if target_actor == null:
		target_actor = _find_nearest_opponent(actors, selected_actor)
	if target_actor == null:
		return false
	tactical_run = TacticalRunState.new()
	## The run timeout is derived from the source timeline's own duration so it
	## can never collide with the record's endpoint. At the 1x default playback
	## rate the historical and real clocks coincide, so a flat timeout equal to
	## `duration_seconds` would cross in the same tick as the endpoint and give
	## a divergent post-record run no room at all. See
	## `TacticalRunState.derive_timeout_seconds`.
	if not tactical_run.begin(
		selected_actor.profile,
		TacticalRunState.derive_timeout_seconds(_load_source_timeline())
	):
		tactical_run = null
		return false
	_last_logged_position = selected_actor.global_position
	_record("START: %s enters a separate live tactical run." % _actor_name(selected_actor))
	var selected_occupant: SceneOccupant = CrashRoster.find_occupant(
		CrashRoster.build_occupants(),
		selected_actor.profile.actor_id if selected_actor.profile != null else ""
	)
	var selected_actor_disarmed_by_crash: bool = selected_occupant != null \
		and selected_occupant.disarmed_by_crash
	_selected_disarmed_by_crash = selected_actor_disarmed_by_crash
	if selected_actor_disarmed_by_crash and selected_actor.profile != null:
		selected_actor.current_weapon = selected_actor.profile.backup_weapon
		selected_actor.current_ammo = selected_actor.current_weapon.magazine_size \
			if selected_actor.current_weapon != null else 0
		selected_actor.sync_visual_state()
		if selected_actor.current_weapon == null:
			_record("HISTORICAL LOADOUT: %s remains unarmed after the crash." % _actor_name(selected_actor))
		else:
			_record("MODELED LOADOUT: assigned %s for tactical play." % _weapon_name())
	elif selected_actor.current_weapon == null and selected_actor.profile != null:
		selected_actor.current_weapon = selected_actor.profile.starting_weapon
		selected_actor.current_ammo = selected_actor.current_weapon.magazine_size if selected_actor.current_weapon != null else 0
		_record("MODELED LOADOUT: assigned %s for tactical play." % _weapon_name())
	_weapon.configure(
		selected_actor,
		1986,
		true,
		not selected_actor_disarmed_by_crash or selected_actor.current_weapon != null
	)
	selected_actor.current_ammo = _weapon.ammo
	_suppression_target = _find_suppression_target(actors)
	_prepare_objective_subjects(actors)
	_prepare_opponents(actors)
	_prepare_mission()
	_prepare_objective_marker()
	_prepare_door_blocked_marker()
	if historical_scenario_enabled:
		_start_historical_scenario(actors)
	else:
		_prepare_companion_platt(actors)
	_record("SCOPE: only opposite-faction combat participants use live line-of-sight combat; Matix does not perform a separate follow movement in tactical runs.")
	if historical_scenario_enabled:
		_record("MODE: evidence-guided historical scenario. Historical beats guide non-player actors; player actions can diverge from the record.")
	return true


## Loads the source-labeled timeline the run is bound by.
##
## Used only to derive the run timeout from the record's real duration. The
## director loads the same resource for its beats, so this reads no new state.
func _load_source_timeline() -> TimelineData:
	return load(HistoricalScenarioDirectorScript.DEFAULT_TIMELINE_PATH) as TimelineData


func configure_player(controller: FirstPersonController) -> void:
	_player_controller = controller
	if _player_controller != null:
		_player_controller.set_movement_locked(false)
		_player_controller.egress_context_provider = _resolve_egress_context


## Resolves the vehicle, seat and authored egress route for an actor.
##
## The controller cannot answer this itself: only the run knows which vehicle
## node the selected actor is sitting in, and the roster is the authority on
## which seat that actor occupies. Returns an empty route when no authored
## route exists or when every authored route is blocked by the record, which
## is what makes a pinned door refuse the player rather than let them walk
## through their own car.
func _resolve_egress_context(actor: Actor, local_direction: Vector3 = Vector3.ZERO) -> Dictionary:
	var context: Dictionary = {"route": null, "spec": null, "vehicle": null, "world": null}
	if actor == null or actor.profile == null:
		return context
	var occupant: SceneOccupant = CrashRoster.find_occupant(
		CrashRoster.build_occupants(), actor.profile.actor_id
	)
	if occupant == null:
		return context
	var route: EgressAnchor = EgressRouteRegistry.select_route_for_direction(
		occupant.vehicle_id, occupant.seat_id, local_direction
	)
	if route == null:
		return context
	var vehicle: Node3D = actor.get_parent().find_child(
		occupant.vehicle_id, true, false
	) as Node3D
	if vehicle == null:
		return context
	var specs: Dictionary = CrashLayout.build_vehicle_specs()
	var spec: CrashVehicleSpec = specs.get(occupant.vehicle_id) as CrashVehicleSpec
	if spec == null:
		return context
	context["route"] = route
	context["spec"] = spec
	context["vehicle"] = vehicle
	context["world"] = actor.get_world_3d()
	return context


func configure_screen_effects(effects: ScreenEffectsScript) -> void:
	_screen_effects = effects


func configure_camera(camera: Camera3D) -> void:
	_camera = camera


func clear_scene_objects() -> void:
	_cancel_player_traversal()
	_cancel_companion_traversal()
	_disconnect_traversal_actor_signals()
	_pending_player_action_causes.clear()
	selected_actor = null
	target_actor = null
	tactical_run = null
	_selected_disarmed_by_crash = false
	after_action_report.clear()
	_opponents.clear()
	_objective_targets.clear()
	_objective_subjects.clear()
	_ai_controllers.clear()
	_weapon = WeaponRuntime.new()
	objective_phase = ObjectivePhase.EXIT
	objective_message = ""
	is_complete = false
	companion_phase = CompanionPhase.NONE
	_vaulting = false
	_exiting_window = false
	_companion_platt = null
	_suppression_target = null
	post_record_phase = false
	downed_phase = false
	manauzzi_duck_prompt_visible = false
	_manauzzi_duck_prompt_remaining = 0.0
	_run_actors.clear()
	player_shots_fired = 0
	player_hits_landed = 0
	player_rounds_on_cover = 0
	_opponent_shots_reported = 0
	_opponent_hits_reported = 0
	_player_shots_reported = 0
	_opponent_suppression_shots_fired = 0
	if _historical_director != null:
		_historical_director.stop()
		_historical_director.queue_free()
		_historical_director = null
	historical_scenario_enabled = false
	if _objective_marker != null:
		_objective_marker.queue_free()
	_objective_marker = null
	if _door_blocked_marker != null:
		_door_blocked_marker.queue_free()
	_door_blocked_marker = null
	if _door_jam_visual != null:
		_door_jam_visual.queue_free()
	_door_jam_visual = null


func _process(delta: float) -> void:
	if selected_actor == null:
		return
	var health_before_process: float = selected_actor.current_health
	_weapon.tick(delta)
	_companion_suppression_runtime.tick(delta)
	if _historical_director != null:
		_historical_director.advance(delta)
	if post_record_phase:
		_advance_post_record_actors(delta)
	selected_actor.current_ammo = _weapon.ammo
	_update_objective_marker()
	if _manauzzi_duck_prompt_remaining > 0.0:
		_manauzzi_duck_prompt_remaining = maxf(
			_manauzzi_duck_prompt_remaining - delta, 0.0
		)
	manauzzi_duck_prompt_visible = _manauzzi_duck_prompt_remaining > 0.0
	if post_record_phase \
			or objective_phase in [ObjectivePhase.HOOD, ObjectivePhase.COVER, ObjectivePhase.ENGAGE]:
		for controller: TacticalAIController in _ai_controllers:
			controller.tick(delta)
	_check_objective_progress()
	_report_opponent_volume()
	_report_player_volume()
	if selected_actor.current_health < health_before_process:
		player_wounded.emit(
			health_before_process - selected_actor.current_health,
			"combat"
		)
	if selected_actor.current_state == Actor.ActorState.INCAPACITATED \
			or selected_actor.current_state == Actor.ActorState.DEAD:
		## Death is always terminal. A documented temporary incapacitation is
		## not: if the record supplies a recovery event that has not yet
		## resolved, the actor is downed rather than finished, and the run
		## continues toward the documented return to consciousness.
		if selected_actor.current_state == Actor.ActorState.DEAD \
				or not _has_pending_authored_recovery():
			_fail(
				"%s was incapacitated and the modeled tactical run ended." % _actor_name(selected_actor),
				TacticalRunState.RunOutcome.INCAPACITATED
			)
			return
		if not downed_phase:
			_enter_downed_phase()
	if tactical_run != null and tactical_run.advance(delta):
		_fail(
			"The tactical run reached its %.0f-second timeout." % tactical_run.timeout_seconds,
			TacticalRunState.RunOutcome.TIMEOUT
		)


func record_movement(position: Vector3) -> void:
	if selected_actor == null:
		return
	if position.distance_to(_last_logged_position) >= MOVEMENT_LOG_INTERVAL:
		_last_logged_position = position
		_record("MOVE: (%.1f, %.1f, %.1f)." % [position.x, position.y, position.z])
	_update_objective(position)


func fire(camera: Camera3D) -> void:
	if selected_actor == null or camera == null or is_complete:
		return
	if downed_phase:
		return
	if _weapon.weapon == null:
		if _is_unarmed() and _is_disarmed_by_crash():
			_record("SHOT DENIED: no weapon equipped. Your gun was lost in the crash (FBI-1); you are unarmed.")
		else:
			_record("SHOT DENIED: no weapon equipped.")
		return
	if _weapon.ammo <= 0:
		_record("SHOT DENIED: empty; press R to reload.")
		return
	if not _weapon.try_fire():
		_record("SHOT DENIED: weapon is reloading, cooling down, or malfunctioned.")
		return
	selected_actor.current_ammo = _weapon.ammo
	## The shot ray is resolved BEFORE any visual recoil is triggered. The ray
	## is derived from `camera.global_position` and
	## `-camera.global_transform.basis.z`, and the recoil writes only the
	## first-person presence node's own local transform (a CHILD of the camera),
	## never the camera transform. Both orderings are therefore equivalent, and
	## this ordering makes the decoupling explicit rather than incidental.
	var origin: Vector3 = camera.global_position
	SoundEffects.play_gunshot(origin, _weapon.weapon)
	var direction: Vector3 = _weapon.apply_spread(-camera.global_transform.basis.z)
	_last_player_shot_direction = direction
	player_shots_fired += 1
	var result: LiveShotResult = ShotResolver.resolve(
		camera.get_world_3d(), origin, direction, _weapon.weapon, _player_exclusions()
	)
	## Every resolved shot kicks the viewmodel, whether it hit, was blocked, or
	## missed. The kick is applied here, AFTER the ray has been read and the
	## shot resolved, so it cannot influence either.
	_trigger_first_person_recoil()
	if result.hit_success:
		player_hits_landed += 1
		_apply_player_damage(result.target_actor, result.damage, result.hit_location)
		_record("SHOT: HIT %s (%s) for %.0f; ammo %d." % [
			_actor_name(result.target_actor), result.hit_location, result.damage, _weapon.ammo
		])
		_check_objective_progress()
		return
	if result.blocked:
		player_rounds_on_cover += 1
		_present_cover_impact(result.impact_position, result.barrier_material)
		_record("SHOT: %s Ammo %d." % [result.reason, _weapon.ammo])
	else:
		_record("SHOT: MISS; ammo %d." % _weapon.ammo)


## Triggers the recoverable visual recoil kick, if a first-person controller is
## bound and its presentation is enabled.
##
## Presentation only, and called only AFTER the shot has been resolved. The
## kick is applied to the first-person presence node, which is a child of the
## camera and writes only its own local transform. The camera's global
## transform -- the sole source of the shot ray -- is never written here, so a
## shot fired with recoil enabled produces the same origin, direction and
## impact as the same shot fired with recoil disabled.
func _trigger_first_person_recoil() -> void:
	if _player_controller == null or not is_instance_valid(_player_controller):
		return
	if not _player_controller.first_person_presence_enabled:
		return
	var presence: FirstPersonPresence = _player_controller.get_presence()
	if presence == null:
		return
	presence.trigger_recoil(_weapon.weapon)


func _apply_player_damage(actor: Actor, damage: float, hit_location: String) -> void:
	if actor == null:
		return
	var actor_instance_id: int = actor.get_instance_id()
	_pending_player_action_causes[actor_instance_id] = "player gunfire to %s" % hit_location
	# The impulse direction is presentation only: it selects the death fall's
	# direction and is never read by any simulation value.
	actor.take_damage(damage, hit_location, {}, _last_player_shot_direction)
	_pending_player_action_causes.erase(actor_instance_id)


func reload() -> void:
	if selected_actor == null or _weapon.weapon == null:
		_record("RELOAD DENIED: no weapon equipped.")
		return
	if downed_phase:
		return
	if _weapon.start_reload():
		_record("RELOAD: %s (%.1fs)." % [_weapon_name(), _weapon.reload_remaining])
	else:
		_record("RELOAD DENIED: magazine is full or reload already in progress.")


func request_vault() -> bool:
	if downed_phase:
		return false
	if _vaulting or selected_actor == null or objective_phase != ObjectivePhase.HOOD:
		return false
	if selected_actor.global_position.distance_to(VAULT_START_POSITION) > 2.6:
		_record("VAULT DENIED: move closer to the Cutlass hood.")
		return false
	_vaulting = true
	if _player_controller != null:
		_player_controller.set_movement_locked(true)
	var tween: Tween = create_tween()
	_active_tween = tween
	tween.tween_callback(Callable(selected_actor, "set_climb_style").bind("hood_vault"))
	tween.tween_property(
		selected_actor,
		"global_position",
		CrashGeometry.SUBJECT_CUTLASS_ROOF_CLEAR_POSITION,
		0.34
	)
	tween.parallel().tween_method(Callable(selected_actor, "set_climb_progress"), 0.0, 1.0, 0.34)
	tween.tween_property(selected_actor, "global_position", VAULT_END_POSITION, 0.38)
	tween.parallel().tween_method(Callable(selected_actor, "set_climb_progress"), 1.0, 0.0, 0.38)
	tween.tween_callback(_finish_vault)
	_record("MODELED VAULT: Platt crosses the Cutlass roof and hood under fire.")
	return true


func request_window_exit() -> bool:
	if _exiting_window or selected_actor == null or objective_phase != ObjectivePhase.EXIT:
		return false
	_exiting_window = true
	if _player_controller != null:
		_player_controller.set_movement_locked(true)
	var start_position: Vector3 = selected_actor.global_position
	var passenger_seat_position: Vector3 = start_position
	var subject_vehicle: Node3D = selected_actor.get_parent().find_child(
		CrashRoster.VEHICLE_SUBJECT, true, false
	) as Node3D
	if subject_vehicle != null:
		passenger_seat_position = subject_vehicle.to_global(PASSENGER_SEAT_LOCAL_POSITION)
	var tween: Tween = create_tween()
	_active_tween = tween
	_record("SUPPRESSION: Platt fires from the stopped Monte Carlo at nearby agents before exiting.")
	_record("SUPPRESSION BURSTS: %d rounds, %.1f-second pause, then %d rounds." % [
		FIRST_SUPPRESSION_BURST_COUNT,
		INTER_BURST_PAUSE_SECONDS,
		SECOND_SUPPRESSION_BURST_COUNT,
	])
	_queue_suppression_bursts(tween, selected_actor, _weapon, true)
	tween.tween_callback(_show_blocked_door_feedback)
	tween.tween_callback(Callable(selected_actor, "set_climb_style").bind("window_exit"))
	tween.tween_property(selected_actor, "global_position", passenger_seat_position, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(selected_actor, "set_climb_progress"), 0.0, 0.35, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_property(selected_actor, "global_position", WINDOW_THROUGH_POSITION, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(selected_actor, "set_climb_progress"), 0.35, 1.0, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_property(selected_actor, "global_position", WINDOW_CLEAR_POSITION, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(selected_actor, "set_climb_progress"), 1.0, 0.25, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_property(selected_actor, "global_position", WINDOW_EXIT_POSITION, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(selected_actor, "set_climb_progress"), 0.25, 0.0, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_callback(_finish_window_exit)
	return true


func get_status_text() -> String:
	if selected_actor == null:
		return "Tactical run unavailable."
	if is_manauzzi_slice():
		return _manauzzi_status_text()
	var living_opponents: int = 0
	for opponent: Actor in _objective_targets:
		if opponent.current_state != Actor.ActorState.DEAD:
			living_opponents += 1
	var mode_label: String = "HISTORICAL SCENARIO" if historical_scenario_enabled else "MODELED TACTICAL RUN"
	var loadout_label: String = _weapon.get_ammo_text() if _weapon != null else "Unarmed"
	if _is_unarmed() and _is_disarmed_by_crash():
		loadout_label = "UNARMED - gun lost in the crash (FBI-1)"
	elif _is_unarmed():
		loadout_label = "UNARMED"
	return "%s  |  %s  |  %s  |  Ammo %s  |  Opponents %d  |  Player %d/%d  |  Opponents %d/%d" % [
		mode_label,
		_objective_phase_name(), objective_message, loadout_label, living_opponents,
		player_shots_fired, player_hits_landed, _opponent_shots_total(), _opponent_hits_total()
	]


## The Manauzzi slice's HUD line.
##
## Role-specific: it names this slice's objective and shows no Platt-flow
## labels, no opponent counts, and no player volume, because Manauzzi never
## fires and has no opposing target to neutralize.
func _manauzzi_status_text() -> String:
	var mode_label: String = "HISTORICAL SCENARIO" if historical_scenario_enabled else "MODELED TACTICAL RUN"
	var loadout_label: String = "UNARMED - gun lost in the crash (FBI-1)" \
		if _is_unarmed() and _is_disarmed_by_crash() else "UNARMED"
	var status: String = "%s  |  %s  |  %s  |  %s" % [
		mode_label,
		MANAUZZI_OBJECTIVE_LABEL,
		objective_message,
		loadout_label,
	]
	if manauzzi_duck_prompt_visible:
		status += "  |  %s" % MANAUZZI_DUCK_PROMPT
	return status


## The slice's one sourced briefing sentence.
func get_briefing_text() -> String:
	return MANAUZZI_BRIEFING if is_manauzzi_slice() else ""


func get_historical_status_text() -> String:
	if _historical_director == null:
		return ""
	return _historical_director.get_status_text()


## Summarizes the opposing volume instead of logging one line per round.
##
## The report is emitted every OPPONENT_REPORT_INTERVAL rounds so the log
## shows how much suppressive fire was directed at the player.
func _report_opponent_volume() -> void:
	var shots: int = _opponent_shots_total()
	if shots - _opponent_shots_reported < OPPONENT_REPORT_INTERVAL:
		return
	_opponent_shots_reported = shots
	_opponent_hits_reported = _opponent_hits_total()
	_record("SUPPRESSIVE FIRE: opponents fired %d rounds at the player; %d landed (%d against cover)." % [
		shots, _opponent_hits_reported, _opponent_cover_total()
	])


## Summarizes the player's own volume so the log shows how many of the
## player's rounds landed, missed, or struck cover without one line per round.
func _report_player_volume() -> void:
	if player_shots_fired - _player_shots_reported < PLAYER_REPORT_INTERVAL:
		return
	_player_shots_reported = player_shots_fired
	_record("PLAYER VOLUME: %d rounds fired; %d hits; %d struck cover." % [
		player_shots_fired, player_hits_landed, player_rounds_on_cover
	])


func _opponent_shots_total() -> int:
	var total: int = _opponent_suppression_shots_fired
	for controller: TacticalAIController in _ai_controllers:
		total += controller.shots_fired
	return total


func _opponent_hits_total() -> int:
	var total: int = 0
	for controller: TacticalAIController in _ai_controllers:
		total += controller.hits_landed
	return total


func _opponent_cover_total() -> int:
	var total: int = 0
	for controller: TacticalAIController in _ai_controllers:
		total += controller.rounds_blocked
	return total


func get_log_text(max_lines: int = 6) -> String:
	var first_line: int = maxi(intervention_log.size() - max_lines, 0)
	return "PLAYER INTERVENTIONS (SEPARATE FROM BASELINE)\n%s" % "\n".join(intervention_log.slice(first_line))


func _prepare_opponents(actors: Array[Actor]) -> void:
	_opponents.clear()
	_ai_controllers.clear()
	if selected_actor.profile == null or selected_actor.profile.faction != ActorProfile.Faction.SUSPECT:
		return
	for opponent_id: String in OPPONENT_IDS:
		var opponent: Actor = _find_actor(actors, opponent_id)
		if opponent == null or opponent == selected_actor:
			continue
		if opponent.current_state == Actor.ActorState.DEAD:
			opponent.set_actor_state(Actor.ActorState.IDLE)
			var visual_pivot: Node3D = opponent.get_node_or_null("VisualPivot") as Node3D
			if visual_pivot != null:
				visual_pivot.rotation.z = 0.0
		opponent.current_health = maxf(opponent.profile.starting_health, 1.0)
		if opponent.current_weapon != null:
			opponent.current_ammo = opponent.current_weapon.magazine_size
		HistoricalSpawnSystem.add_actor_visual(opponent)
		var visual_pivot: Node3D = opponent.get_node_or_null("VisualPivot") as Node3D
		if visual_pivot != null:
			visual_pivot.rotation.z = 0.0
		_opponents.append(opponent)
		if historical_scenario_enabled:
			continue
		var ai: TacticalAIController = TacticalAIController.new()
		ai.configure(opponent, selected_actor, 1986 + _opponents.size())
		ai.cover_impact.connect(func(pos: Vector3, mat: String = ""): _present_cover_impact(pos, mat))
		_ai_controllers.append(ai)


func _prepare_objective_subjects(actors: Array[Actor]) -> void:
	_objective_subjects.clear()
	_objective_targets.clear()
	if selected_actor == null or selected_actor.profile == null:
		return
	if selected_actor.profile.objective != ActorProfile.Objective.NEUTRALIZE_AND_SURVIVE:
		for opponent_id: String in OPPONENT_IDS:
			var opponent: Actor = _find_actor(actors, opponent_id)
			if opponent != null and opponent != selected_actor:
				_objective_targets.append(opponent)
		return
	for subject_id: String in SUBJECT_IDS:
		var subject: Actor = _find_actor(actors, subject_id)
		if subject != null and subject != selected_actor:
			_objective_subjects.append(subject)
			_objective_targets.append(subject)


func _prepare_mission() -> void:
	is_complete = false
	_vaulting = false
	_random.seed = 1986
	if is_manauzzi_slice() and manauzzi_objective_authoring_enabled:
		## The Manauzzi slice's objective is SURVIVE AND REACH COVER. He never
		## fires and has no opposing target to neutralize, so the generic
		## engage objective and its Buick marker are not authored for him. The
		## phase stays ENGAGE only as the pre-cover state carrier; the slice's
		## own text, marker and completion test are what the player sees.
		objective_phase = ObjectivePhase.ENGAGE
		objective_message = MANAUZZI_OBJECTIVE_MESSAGE
		return
	if selected_actor.profile == null or selected_actor.profile.actor_id != PLATT_ACTOR_ID:
		objective_phase = ObjectivePhase.ENGAGE
		if historical_scenario_enabled:
			objective_message = "Follow the source-labeled encounter, protect the agents, and resolve the subject vehicle phase."
		else:
			objective_message = "Engage the opposing participants with live line-of-sight combat."
		return
	objective_phase = ObjectivePhase.EXIT
	objective_message = "Exit via the passenger-side window [CORROBORATED], then climb onto the Cutlass roof and cross its hood [MODELED]."
	_record("MODELED SEAT ASSIGNMENT: Matix drives the Monte Carlo; Platt occupies the front passenger seat.")


## Whether the selected actor currently has no usable weapon.
##
## This is the runtime's view of the loadout, not the roster's. An actor can
## be flagged as crash-disarmed and still be armed, because the spawn system
## hands them a backup weapon when their profile supplies one.
func _is_unarmed() -> bool:
	if _weapon == null or _weapon.weapon == null:
		return true
	return selected_actor != null and selected_actor.current_weapon == null


## Whether the selected actor is unarmed because the crash took their gun.
##
## This reads the roster's crash-loss flag, not the absence of a weapon. The
## distinction matters: a character can be unarmed for a modeled reason
## without the record describing a crash weapon loss, and the player's
## feedback should say which case applies rather than asserting a sourced
## event the data does not represent.
##
## The flag itself is resolved once in `start`, which already reads the roster
## for the loadout decision. This function is called on every HUD redraw and on
## every denied shot, so it must not rebuild the roster to answer.
func _is_disarmed_by_crash() -> bool:
	return _selected_disarmed_by_crash


## Whether the selected role is the one this slice authors an objective for.
func is_manauzzi_slice() -> bool:
	return selected_actor != null \
		and selected_actor.profile != null \
		and selected_actor.profile.actor_id == MANAUZZI_ACTOR_ID


## Whether a position satisfies the Manauzzi cover objective.
##
## Two conditions, both required. The radius alone is not sufficient and the
## side alone is not sufficient: the radius bounds how far from the authored
## endpoint the actor may be, and the side condition requires the actor to
## actually be BEHIND the wall rather than beside it on the exposed side.
##
## The wall's west face is `WALL_POSITION.x - WALL_SIZE.x * 0.5`. The wall is
## solid collision, so an actor standing on the exposed east side cannot bring
## its centre closer than the wall's east face plus the agent body radius,
## which is about 1.3 m from the endpoint. A 1.0 m radius is therefore
## unsatisfiable from the east today, but only marginally so, and any later
## radius increase would silently make the objective completable from the
## exposed side. Stating the side explicitly keeps that from happening.
func is_in_manauzzi_cover_zone(position: Vector3) -> bool:
	if not manauzzi_cover_zone_enabled:
		return false
	var horizontal: Vector2 = Vector2(
		position.x - MANAUZZI_COVER_POSITION.x,
		position.z - MANAUZZI_COVER_POSITION.z
	)
	if horizontal.length() > MANAUZZI_COVER_RADIUS:
		return false
	var wall_west_face_x: float = CrashGeometry.WALL_POSITION.x \
		- CrashGeometry.WALL_SIZE.x * 0.5
	return position.x < wall_west_face_x


func _prepare_companion_platt(actors: Array[Actor]) -> void:
	if selected_actor == null or selected_actor.profile == null:
		return
	if selected_actor.profile.actor_id == PLATT_ACTOR_ID:
		return
	var platt: Actor = _find_actor(actors, PLATT_ACTOR_ID)
	if platt == null:
		return
	_companion_platt = platt
	_ensure_director_logger()
	companion_phase = CompanionPhase.SUPPRESSION
	platt.current_health = maxf(platt.profile.starting_health, 1.0)
	if platt.current_state == Actor.ActorState.DEAD:
		platt.set_actor_state(Actor.ActorState.IDLE)
	if platt.current_weapon == null:
		platt.current_weapon = platt.profile.starting_weapon
	platt.current_ammo = platt.current_weapon.magazine_size if platt.current_weapon != null else 0
	HistoricalSpawnSystem.add_actor_visual(platt)
	_suppression_target = _find_suppression_target(actors)
	_companion_suppression_runtime.configure(platt, 1986, true)
	_record("COMPANION SUPPRESSION: Platt fires from the Monte Carlo before attempting his exit.")
	_record("COMPANION BURSTS: %d rounds, %.1f-second pause, then %d rounds." % [
		FIRST_SUPPRESSION_BURST_COUNT,
		INTER_BURST_PAUSE_SECONDS,
		SECOND_SUPPRESSION_BURST_COUNT,
	])
	_record("COMPANION: Platt automatically suppresses from the Monte Carlo before his escape route begins.")
	_start_companion_traversal(platt)


func _start_historical_scenario(actors: Array[Actor]) -> void:
	_ensure_director_logger()
	if not _historical_director.start(actors, selected_actor):
		push_warning("Historical scenario could not load its source timeline.")


func _ensure_director_logger() -> void:
	if _historical_director != null:
		return
	_historical_director = HistoricalScenarioDirectorScript.new()
	_historical_director.name = "HistoricalScenarioDirector"
	add_child(_historical_director)
	_historical_director.beat_resolved.connect(_on_historical_beat_resolved)
	_historical_director.scenario_completed.connect(_on_historical_scenario_completed)


func _observe_actor_terminal_state(actor: Actor) -> void:
	if actor == null or _observed_traversal_actors.has(actor):
		return
	actor.terminal_state_entered.connect(_on_actor_terminal_state_entered)
	_observed_traversal_actors.append(actor)


func _disconnect_traversal_actor_signals() -> void:
	for actor: Actor in _observed_traversal_actors:
		if is_instance_valid(actor) and actor.terminal_state_entered.is_connected(_on_actor_terminal_state_entered):
			actor.terminal_state_entered.disconnect(_on_actor_terminal_state_entered)
	_observed_traversal_actors.clear()


func _on_actor_terminal_state_entered(actor: Actor, state: Actor.ActorState) -> void:
	var route: Dictionary = _get_active_authored_reaction(actor)
	if route.is_empty() or _historical_director == null:
		return
	var cause: String = str(_pending_player_action_causes.get(actor.get_instance_id(), ""))
	var cancelled_reaction: Dictionary = _historical_director.cancel_authored_reaction(
		actor,
		cause,
		_get_simulation_timestamp()
	)
	if cancelled_reaction.is_empty():
		return
	if str(cancelled_reaction.get("event_id", "")) == COMPANION_ROUTE_ID:
		companion_phase = CompanionPhase.INTERRUPTED
		_record("COMPANION INTERRUPTED: Platt's traversal stopped when he became %s." % Actor.ActorState.keys()[state])


func _get_active_authored_reaction(actor: Actor) -> Dictionary:
	if actor == null or _historical_director == null:
		return {}
	return _historical_director.get_active_authored_reaction(actor)


func _get_simulation_timestamp() -> float:
	return tactical_run.elapsed_seconds if tactical_run != null else 0.0


func _on_historical_beat_resolved(event: TimelineEvent, result: String, detail: String) -> void:
	var confidence_marker: String = " [ESTIMATED TIME]" if event.timestamp_confidence == TimelineEvent.TimestampConfidence.LOW else ""
	var dispute_marker: String = " [DISPUTED]" if event.disputed else ""
	var source_marker: String = event.source_account if not event.source_account.is_empty() else "source not recorded"
	## A documented firing beat that resolved at the player is incoming fire, so
	## the duck prompt surfaces for the Manauzzi slice. This reads the beat
	## result only; it writes no simulation value.
	if result == "MODELED FIRE" and event.actor_id != "" \
			and selected_actor != null and selected_actor.profile != null \
			and _beat_targets_selected(event):
		_raise_manauzzi_duck_prompt()
	## Leave the downed window when the selected actor's documented recovery
	## resolves. An APPLIED recovery restores input; a SKIPPED one means the
	## documented return to consciousness cannot happen, so the run finalizes
	## through the ordinary incapacitation path on the next tick.
	if downed_phase and selected_actor != null \
			and event.actor_id == selected_actor.profile.actor_id \
			and bool(event.parameters.get("authored_recovery", false)):
		_exit_downed_phase(result == "APPLIED")
	if result in ["SKIPPED", "DIVERGED"]:
		historical_divergence_detected.emit(
			event.timestamp_seconds,
			event.description,
			detail
		)
	_record("HISTORICAL BEAT %s: %s - %s (%s)%s%s" % [
		event.event_id,
		result,
		detail,
		source_marker,
		confidence_marker,
		dispute_marker,
	])

## Whether a resolved firing beat's documented target pool includes the
## selected actor.
##
## Read from the director's own beat configuration rather than from any
## simulation value, so this can never influence a shot.
func _beat_targets_selected(event: TimelineEvent) -> bool:
	if selected_actor == null or selected_actor.profile == null:
		return false
	var config_value: Variant = HistoricalScenarioDirectorScript.FIRE_BEATS.get(
		event.event_id
	)
	if not (config_value is Dictionary):
		return false
	var targets: Array = (config_value as Dictionary).get("targets", []) as Array
	return targets.has(selected_actor.profile.actor_id)


## Raises the duck prompt for the Manauzzi slice.
##
## Presentation only. It sets a hold timer and a visibility flag; no reader of
## either feeds a simulation value, and input is never forced.
func _raise_manauzzi_duck_prompt() -> void:
	if not is_manauzzi_slice():
		return
	_manauzzi_duck_prompt_remaining = MANAUZZI_DUCK_PROMPT_HOLD
	manauzzi_duck_prompt_visible = true


func _on_historical_scenario_completed() -> void:
	if is_complete or selected_actor == null:
		return
	## The record's endpoint is not the end of a divergent run.
	##
	## The timeline covers the documented encounter and nothing beyond it. When
	## the endpoint is reached with the encounter still unresolved — a subject
	## still standing, or the selected role not yet at its objective — the run
	## has diverged from the record and there is no authored beat left to
	## apply. Finalizing here would cut the player's counterfactual off at the
	## record's clock, which is exactly the outcome this branch exists to
	## avoid.
	##
	## A resolved encounter still finalizes immediately: the documented
	## outcome has been reached, so there is nothing further to simulate.
	if not _is_encounter_resolved():
		_enter_post_record_phase()
		return
	objective_phase = ObjectivePhase.COMPLETE
	is_complete = true
	objective_message = "The source-labeled encounter reached its documented endpoint. Review the recorded divergences."
	_record("HISTORICAL SCENARIO: reached the timeline endpoint. The factual baseline remains unchanged.")
	var objective_met: bool = _is_selected_objective_met()
	var final_outcome: TacticalRunState.RunOutcome = TacticalRunState.RunOutcome.TIMELINE_ENDED
	if selected_actor.profile.objective == ActorProfile.Objective.NEUTRALIZE_AND_SURVIVE \
			and objective_met:
		final_outcome = TacticalRunState.RunOutcome.OBJECTIVE_MET
	_finalize_tactical_run(
		final_outcome,
		objective_met,
		"The historical scenario timeline reached its endpoint."
	)


## Whether the encounter has reached a terminal result that needs no further
## simulation.
##
## This is deliberately narrower than `_is_selected_objective_met`. An
## objective that has been met is resolved, but so is a run whose outcome is
## already decided against the player: a dead or incapacitated selected actor
## cannot recover, and `_process` finalizes that case on its own. The gate
## exists only to distinguish "the record has ended and the encounter is
## still live" from "the record has ended and there is nothing left to play".
func _is_encounter_resolved() -> bool:
	if selected_actor == null or selected_actor.profile == null:
		return true
	if selected_actor.current_state == Actor.ActorState.DEAD \
			or selected_actor.current_state == Actor.ActorState.INCAPACITATED:
		return true
	if selected_actor.profile.objective == ActorProfile.Objective.ESCAPE:
		## A subject escape is resolved only by reaching the escape position.
		## The Buick marker is the objective's own completion condition, so an
		## unresolved escape at the endpoint means the player has not yet
		## escaped and the run should continue.
		return _is_selected_objective_met()
	if is_manauzzi_slice():
		## The Manauzzi slice's objective is reaching cover, which is the slice's
		## own completion condition rather than a neutralize-and-survive one. An
		## unresolved cover objective at the endpoint means the player has not
		## yet reached cover, so the existing bounded post-record phase applies
		## and the objective stays reachable. The run remains bound by the same
		## derived timeout; this adds no new timeout.
		return is_in_manauzzi_cover_zone(selected_actor.global_position)
	return _is_selected_objective_met()


## Continue the run past the record's endpoint under counterfactual rules.
##
## The director has no authored beats left, so it is stopped rather than
## allowed to re-emit its completion signal every tick. Its beat log is
## retained for the after-action report, which still compares the run against
## the intact record.
##
## The run remains bound by its own timeout, so this cannot produce an
## unbounded session. `_process` continues to advance the weapon, the AI
## controllers, the objective checks, and the selected actor's terminal
## states, so the encounter plays out from the simulated state.
func _enter_post_record_phase() -> void:
	if post_record_phase:
		return
	post_record_phase = true
	if _historical_director != null:
		_historical_director.stop()
	_record(
		"POST-RECORD PHASE: the source-labeled timeline reached its endpoint with the "
		+ "encounter unresolved. The run continues from the simulated state; the "
		+ "historical baseline is unchanged."
	)


## Advance non-player simulation during the post-record phase.
##
## The director owned this while it was running. Past the record's endpoint it
## is stopped, so the run takes over: each non-player actor is advanced on the
## real-time delta, which lets an in-flight authored movement finish, lets
## bleed timers run down, and lets the death fall play out.
##
## The selected actor is excluded. It is not `simulation_clock_controlled`, so
## its own `_process` already advances it; advancing it here as well would
## double-step the player's actor.
##
## Authored-reaction bookkeeping is not touched. The director is stopped, so
## its reactions cannot be completed through the timeline path, and a route
## that is still in flight simply runs to its end through `advance_simulation`.
func _advance_post_record_actors(delta: float) -> void:
	for actor: Actor in _run_actors:
		if actor == null or not is_instance_valid(actor):
			continue
		if actor == selected_actor:
			continue
		actor.advance_simulation(delta)


func _start_companion_traversal(platt: Actor) -> void:
	var start_position: Vector3 = platt.global_position
	var passenger_seat_position: Vector3 = start_position
	var subject_vehicle: Node3D = platt.get_parent().find_child(
		CrashRoster.VEHICLE_SUBJECT, true, false
	) as Node3D
	if subject_vehicle != null:
		passenger_seat_position = subject_vehicle.to_global(PASSENGER_SEAT_LOCAL_POSITION)
	var vault_clear_position: Vector3 = CrashGeometry.SUBJECT_CUTLASS_ROOF_CLEAR_POSITION
	var tween: Tween = create_tween()
	_ensure_director_logger()
	var start_action: Callable = Callable(self, "_queue_companion_traversal").bind(
		tween,
		platt,
		passenger_seat_position,
		vault_clear_position
	)
	var source_metadata: Dictionary = {
		"kind": "tactical_companion_tween",
		"execution_path": "non_historical_tactical",
	}
	if not _historical_director.start_authored_reaction(
		COMPANION_ROUTE_ID,
		COMPANION_ROUTE_DESCRIPTION,
		platt,
		Callable(tween, "kill"),
		source_metadata,
		start_action
	):
		companion_phase = CompanionPhase.INTERRUPTED
		_record("COMPANION ROUTE DENIED: Platt's traversal could not be registered.")


func _queue_companion_traversal(
		tween: Tween,
		platt: Actor,
		passenger_seat_position: Vector3,
		vault_clear_position: Vector3
) -> bool:
	if tween == null or not tween.is_valid() or platt == null:
		return false
	_queue_suppression_bursts(tween, platt, _companion_suppression_runtime, false)
	tween.tween_callback(_show_blocked_door_feedback)
	tween.tween_callback(_start_companion_window_exit.bind(platt))
	tween.tween_callback(Callable(platt, "set_climb_style").bind("window_exit"))
	tween.tween_property(platt, "global_position", passenger_seat_position, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(platt, "set_climb_progress"), 0.0, 0.35, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_property(platt, "global_position", WINDOW_THROUGH_POSITION, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(platt, "set_climb_progress"), 0.35, 1.0, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_property(platt, "global_position", WINDOW_CLEAR_POSITION, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(platt, "set_climb_progress"), 1.0, 0.25, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_property(platt, "global_position", WINDOW_EXIT_POSITION, WINDOW_EXIT_SEGMENT_DURATION)
	tween.parallel().tween_method(Callable(platt, "set_climb_progress"), 0.25, 0.0, WINDOW_EXIT_SEGMENT_DURATION)
	tween.tween_callback(_finish_companion_window_exit.bind(platt))
	tween.tween_property(platt, "global_position", VAULT_START_POSITION, 0.20)
	tween.tween_callback(Callable(platt, "set_climb_style").bind("hood_vault"))
	tween.tween_property(platt, "global_position", vault_clear_position, 0.34)
	tween.parallel().tween_method(Callable(platt, "set_climb_progress"), 0.0, 1.0, 0.34)
	tween.tween_property(platt, "global_position", VAULT_END_POSITION, 0.38)
	tween.parallel().tween_method(Callable(platt, "set_climb_progress"), 1.0, 0.0, 0.38)
	tween.tween_callback(_finish_companion_vault.bind(platt))
	tween.tween_property(platt, "global_position", COVER_POSITION, 0.50)
	tween.tween_callback(_finish_companion_traversal.bind(platt))
	return true


func _queue_suppression_bursts(
		tween: Tween,
		actor: Actor,
		runtime: WeaponRuntime,
		player_side: bool
) -> void:
	_queue_suppression_burst(tween, actor, runtime, player_side, FIRST_SUPPRESSION_BURST_COUNT)
	tween.tween_interval(INTER_BURST_PAUSE_SECONDS)
	_queue_suppression_burst(tween, actor, runtime, player_side, SECOND_SUPPRESSION_BURST_COUNT)


func _queue_suppression_burst(
		tween: Tween,
		actor: Actor,
		runtime: WeaponRuntime,
		player_side: bool,
		round_count: int
) -> void:
	for round_index: int in range(round_count):
		tween.tween_callback(_fire_suppression_round.bind(actor, runtime, player_side))
		if round_index < round_count - 1:
			tween.tween_interval(SUPPRESSION_ROUND_INTERVAL)


func _start_companion_window_exit(platt: Actor) -> void:
	if platt == null:
		return
	companion_phase = CompanionPhase.WINDOW_EXIT
	_record("CORROBORATED COMPANION WINDOW EXIT: Platt exits through the passenger-side window (Firearms News).")


func _finish_companion_window_exit(platt: Actor) -> void:
	if platt == null:
		return
	platt.global_position = WINDOW_EXIT_POSITION
	platt.set_seated(false, 0.0)
	companion_phase = CompanionPhase.HOOD_VAULT
	_record("MODELED COMPANION VAULT: Platt crosses the Cutlass roof and hood.")


func _finish_companion_vault(platt: Actor) -> void:
	if platt == null:
		return
	platt.global_position = VAULT_END_POSITION
	companion_phase = CompanionPhase.COVER


func _finish_companion_traversal(platt: Actor) -> void:
	if platt == null or is_complete:
		return
	if platt.current_state in [Actor.ActorState.INCAPACITATED, Actor.ActorState.DEAD]:
		companion_phase = CompanionPhase.INTERRUPTED
		_cancel_companion_traversal()
		return
	if not _historical_director.has_active_authored_reaction(platt, COMPANION_ROUTE_ID):
		return
	if not _historical_director.complete_authored_reaction(platt, COMPANION_ROUTE_ID):
		return
	platt.global_position = COVER_POSITION
	companion_phase = CompanionPhase.COMPLETE
	_record("COMPANION COVER: Platt reached the Cutlass fender cover position.")
	if selected_actor != null and selected_actor.profile != null \
			and selected_actor.profile.faction == ActorProfile.Faction.FBI:
		if _opponents.has(platt):
			return
		_opponents.append(platt)
		var ai: TacticalAIController = TacticalAIController.new()
		ai.configure(platt, selected_actor, 1986 + _opponents.size())
		ai.cover_impact.connect(func(pos: Vector3, mat: String = ""): _present_cover_impact(pos, mat))
		_ai_controllers.append(ai)
		_check_objective_progress()


func _update_objective(position: Vector3) -> void:
	match objective_phase:
		ObjectivePhase.EXIT:
			if position.distance_to(WINDOW_EXIT_POSITION) <= 1.7:
				objective_phase = ObjectivePhase.HOOD
				objective_message = "Approach the Cutlass and press F to vault its hood."
				_record("OBJECTIVE: reach the Cutlass hood.")
		ObjectivePhase.HOOD:
			if position.distance_to(VAULT_START_POSITION) <= 2.6:
				objective_message = "Press F to vault the Cutlass hood."
		ObjectivePhase.COVER:
			if position.distance_to(COVER_POSITION) <= 2.0:
				objective_phase = ObjectivePhase.ENGAGE
				objective_message = "Advance around the Buick and engage Grogan and Dove."
				_record("OBJECTIVE: engage Grogan and Dove.")
				_check_objective_progress()
		ObjectivePhase.ENGAGE:
			if position.distance_to(ENGAGE_POSITION) <= 2.2:
				objective_message = "Use the parked vehicles as cover and neutralize Grogan and Dove."
		ObjectivePhase.ESCAPE:
			if selected_actor != null and selected_actor.profile != null \
					and selected_actor.profile.objective == ActorProfile.Objective.ESCAPE \
					and position.distance_to(ESCAPE_POSITION) <= 1.8:
				objective_phase = ObjectivePhase.COMPLETE
				is_complete = true
				objective_message = "Escape attempt complete."
				_record("MISSION COMPLETE: Platt reached the Buick escape position.")
				_finalize_tactical_run(
					TacticalRunState.RunOutcome.OBJECTIVE_MET,
					_is_selected_objective_met(),
					"The selected role reached its tactical completion condition."
				)
		_:
			pass


func _prepare_objective_marker() -> void:
	if _objective_marker != null:
		_objective_marker.queue_free()
	_objective_marker = Label3D.new()
	_objective_marker.name = "ObjectiveMarker"
	_objective_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_objective_marker.no_depth_test = true
	_objective_marker.font_size = 32
	_objective_marker.outline_size = 8
	_objective_marker.modulate = Color(1.0, 0.78, 0.28, 1.0)
	add_child(_objective_marker)
	_update_objective_marker()


func _prepare_door_blocked_marker() -> void:
	## The pinned driver door is the SUBJECT's. Its marker and the door-jam
	## visual are Platt-flow labels about Matix's and Platt's exit, so they are
	## not presented for the Manauzzi role, whose own driver side is clear and
	## is not the pinned door. Suppression is scoped to this role only: the
	## tactical mission verifier asserts this marker exists in a Grogan-selected
	## run.
	if is_manauzzi_slice():
		if _door_blocked_marker != null:
			_door_blocked_marker.queue_free()
			_door_blocked_marker = null
		if _door_jam_visual != null:
			_door_jam_visual.queue_free()
			_door_jam_visual = null
		return
	if _door_blocked_marker != null:
		_door_blocked_marker.queue_free()
	_door_blocked_marker = Label3D.new()
	_door_blocked_marker.name = "BlockedDoorMarker"
	_door_blocked_marker.text = "DRIVER DOOR PINNED [CORROBORATED]\nMANAUZZI ADJACENCY [MODELED]\nPASSENGER EXIT [CORROBORATED]"
	_door_blocked_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_door_blocked_marker.no_depth_test = true
	_door_blocked_marker.font_size = 26
	_door_blocked_marker.outline_size = 8
	_door_blocked_marker.modulate = Color(1.0, 0.32, 0.18, 1.0)
	add_child(_door_blocked_marker)
	var subject_vehicle: Node3D = selected_actor.get_parent().find_child(
		CrashRoster.VEHICLE_SUBJECT, true, false
	) as Node3D
	if subject_vehicle != null:
		_door_blocked_marker.global_position = subject_vehicle.to_global(Vector3(-1.05, 1.75, -0.35))
		_add_door_jam_visual(subject_vehicle)
	else:
		_door_blocked_marker.global_position = Vector3(WINDOW_EXIT_POSITION.x, 1.75, WINDOW_EXIT_POSITION.z)


func _add_door_jam_visual(subject_vehicle: Node3D) -> void:
	var door: MeshInstance3D = subject_vehicle.get_node_or_null("DoorPanelLeft") as MeshInstance3D
	if door == null:
		return
	_door_jam_visual = MeshInstance3D.new()
	_door_jam_visual.name = "JammedDriverDoor"
	var door_mesh: BoxMesh = BoxMesh.new()
	door_mesh.size = Vector3(0.14, 0.44, 3.43)
	_door_jam_visual.mesh = door_mesh
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.72, 0.08, 0.05)
	material.emission_enabled = true
	material.emission = Color(0.45, 0.02, 0.01)
	material.emission_energy_multiplier = 0.7
	_door_jam_visual.material_override = material
	subject_vehicle.add_child(_door_jam_visual)
	_door_jam_visual.global_position = door.global_position + Vector3(-0.10, 0.0, 0.0)


func _show_blocked_door_feedback() -> void:
	if _door_blocked_marker != null:
		_door_blocked_marker.visible = true
	if _companion_platt != null:
		companion_phase = CompanionPhase.BLOCKED_DOOR
	if selected_actor != null and selected_actor.profile != null \
			and selected_actor.profile.actor_id == PLATT_ACTOR_ID:
		objective_message = BLOCKED_DOOR_MESSAGE
	_record("BLOCKED DOOR: %s" % BLOCKED_DOOR_MESSAGE)


func _fire_suppression_round(actor: Actor, runtime: WeaponRuntime, player_side: bool) -> void:
	if actor == null or runtime == null or runtime.weapon == null:
		return
	if runtime.ammo <= 0 or runtime.reload_remaining > 0.0:
		return
	runtime.ammo -= 1
	runtime.cooldown_remaining = 60.0 / maxf(runtime.weapon.rounds_per_minute, 180.0)
	actor.current_ammo = runtime.ammo
	SoundEffects.play_gunshot(
		actor.global_position + Vector3.UP * actor.get_eye_height(),
		runtime.weapon
	)
	if player_side:
		player_shots_fired += 1
	else:
		_opponent_suppression_shots_fired += 1
	var suppression_aim: Vector3 = _suppression_target.global_position + Vector3.UP * _suppression_target.get_eye_height() \
		if _suppression_target != null else (actor.global_position + actor.global_transform.basis.z * -8.0)
	actor.trigger_fire_pose(suppression_aim)
	_play_suppression_flash(actor)
	## A suppression round aimed at the player is incoming fire, so the duck
	## prompt surfaces for the Manauzzi slice. Presentation only.
	if not player_side and _suppression_target != null \
			and _suppression_target == selected_actor:
		_raise_manauzzi_duck_prompt()


## Surfaces a blocked shot's impact at its resolver hit position. PRESENTATION
## ONLY: reads the resolver result, never writes damage, actor state, or the
## simulation RNG.
##
## The two channels own separate distance gates. The audible cue uses
## COVER_IMPACT_AUDIO_RADIUS so a distant blocked round cannot spam the
## player's ears. The visual flash is left to ScreenEffects' own
## COVER_FLASH_MAX_DISTANCE gate, which already existed and is wider; the
## visual is the more legible signal when a round lands close enough to read,
## so it must not be suppressed by the narrower audio radius.
func _present_cover_impact(world_position: Vector3, material: String = "") -> void:
	if not cover_impact_feedback_enabled:
		return
	if _screen_effects != null:
		_screen_effects.trigger_cover_impact(world_position)
	if selected_actor == null or _camera == null or not is_instance_valid(_camera):
		return
	if _camera.global_position.distance_to(world_position) > COVER_IMPACT_AUDIO_RADIUS:
		return
	SoundEffects.play_cover_impact(world_position, material)


func _play_suppression_flash(actor: Actor) -> void:
	var origin: Vector3 = actor.global_position + Vector3.UP * actor.get_eye_height()
	var target_position: Vector3 = origin + actor.global_transform.basis.z * -8.0
	if _suppression_target != null:
		target_position = _suppression_target.global_position + Vector3.UP * _suppression_target.get_eye_height()
	var direction: Vector3 = target_position - origin
	if direction.length_squared() < 0.01:
		direction = Vector3.FORWARD
	else:
		direction = direction.normalized()

	var muzzle: MeshInstance3D = MeshInstance3D.new()
	muzzle.name = "SuppressionMuzzleFlash"
	var muzzle_mesh: SphereMesh = SphereMesh.new()
	muzzle_mesh.radius = 0.07
	muzzle_mesh.height = 0.14
	muzzle.mesh = muzzle_mesh
	muzzle.material_override = _make_suppression_material(Color(1.0, 0.72, 0.18))
	add_child(muzzle)
	muzzle.global_position = origin + direction * 0.55
	var muzzle_tween: Tween = create_tween()
	muzzle_tween.tween_interval(0.07)
	muzzle_tween.tween_callback(muzzle.queue_free)

	var tracer: MeshInstance3D = MeshInstance3D.new()
	tracer.name = "SuppressionTracer"
	var tracer_mesh: BoxMesh = BoxMesh.new()
	tracer_mesh.size = Vector3(0.025, 0.025, 4.0)
	tracer.mesh = tracer_mesh
	tracer.material_override = _make_suppression_material(Color(1.0, 0.82, 0.35))
	add_child(tracer)
	tracer.global_position = origin + direction * 2.0
	tracer.look_at(origin + direction * 8.0, Vector3.UP)
	var tracer_tween: Tween = create_tween()
	tracer_tween.tween_interval(0.10)
	tracer_tween.tween_callback(tracer.queue_free)


func _make_suppression_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _update_objective_marker() -> void:
	if _objective_marker == null:
		return
	var target_position: Vector3 = selected_actor.global_position if selected_actor != null else Vector3.ZERO
	var marker_text: String = "OBJECTIVE"
	if is_manauzzi_slice() and manauzzi_objective_authoring_enabled:
		## The slice authors its own marker for this role, so no generic or
		## Platt-specific label is ever presented to Manauzzi.
		if objective_phase == ObjectivePhase.COMPLETE:
			_objective_marker.text = "COVER REACHED"
		elif objective_phase == ObjectivePhase.FAILED:
			_objective_marker.text = "MISSION FAILED"
		else:
			_objective_marker.text = MANAUZZI_COVER_MARKER_TEXT
		_objective_marker.global_position = MANAUZZI_COVER_POSITION + Vector3.UP * 2.6
		return
	match objective_phase:
		ObjectivePhase.EXIT:
			target_position = WINDOW_EXIT_POSITION
			marker_text = "F: PASSENGER EXIT [CORROBORATED]"
		ObjectivePhase.HOOD:
			target_position = VAULT_START_POSITION
			marker_text = "F: CUTLASS VAULT [MODELED]"
		ObjectivePhase.COVER:
			target_position = COVER_POSITION
			marker_text = "REACH COVER"
		ObjectivePhase.ENGAGE:
			target_position = ENGAGE_POSITION
			marker_text = "ENGAGE BUICK"
		ObjectivePhase.ESCAPE:
			target_position = ESCAPE_POSITION
			marker_text = "ESCAPE IN BUICK"
		ObjectivePhase.COMPLETE:
			marker_text = "ESCAPE COMPLETE"
		ObjectivePhase.FAILED:
			marker_text = "MISSION FAILED"
	_objective_marker.text = marker_text
	_objective_marker.global_position = target_position + Vector3.UP * 2.6


func _finish_vault() -> void:
	_active_tween = null
	_vaulting = false
	if _player_controller != null:
		_player_controller.set_movement_locked(false)
	if is_complete:
		return
	if selected_actor == null:
		return
	selected_actor.global_position = VAULT_END_POSITION
	objective_phase = ObjectivePhase.COVER
	objective_message = "Reach cover beside the parked vehicles."
	_record("MODELED OBJECTIVE: Platt crossed the hood; advance to cover.")


func _finish_window_exit() -> void:
	_active_tween = null
	_exiting_window = false
	if is_complete:
		return
	if selected_actor == null:
		return
	selected_actor.global_position = WINDOW_EXIT_POSITION
	selected_actor.set_seated(false, 0.0)
	objective_phase = ObjectivePhase.HOOD
	objective_message = "Press F to cross the Cutlass hood from its roof [MODELED]."
	_record("MODELED OBJECTIVE: reach the Cutlass hood from its roof.")
	_record("CORROBORATED WINDOW EXIT: Platt exits from the front passenger seat through the passenger-side window (Firearms News).")
	_record("MODELED LANDING: Platt climbs directly onto the adjacent Cutlass roof; the 0.05 m gap is not traversable on foot.")


func _check_objective_progress() -> void:
	if is_complete or selected_actor == null or selected_actor.profile == null:
		return
	if is_manauzzi_slice():
		_check_manauzzi_cover_objective()
		return
	if selected_actor.profile.objective == ActorProfile.Objective.NEUTRALIZE_AND_SURVIVE:
		_check_neutralize_and_survive_objective()
		return
	_check_opponents_down()


func _check_neutralize_and_survive_objective() -> void:
	if _objective_subjects.is_empty():
		return
	for subject: Actor in _objective_subjects:
		if not _is_neutralized(subject):
			return
	if selected_actor.current_state == Actor.ActorState.INCAPACITATED \
			or selected_actor.current_state == Actor.ActorState.DEAD:
		return
	objective_phase = ObjectivePhase.COMPLETE
	is_complete = true
	objective_message = "Both opposing subjects were neutralized; the selected role survived."
	_record("OBJECTIVE COMPLETE: Both opposing subjects were neutralized and the selected role survived.")
	_finalize_tactical_run(
		TacticalRunState.RunOutcome.OBJECTIVE_MET,
		true,
		"Both opposing subjects were neutralized and the selected role survived."
	)


## Completes the Manauzzi slice objective when he reaches the cover zone alive.
##
## Called from `_check_objective_progress`, which `_process` runs every frame,
## so this is evaluated on the real clock. Finalizing here is the slice's win
## condition: enter the cover zone alive.
func _check_manauzzi_cover_objective() -> void:
	if selected_actor.current_state == Actor.ActorState.INCAPACITATED \
			or selected_actor.current_state == Actor.ActorState.DEAD:
		return
	if not is_in_manauzzi_cover_zone(selected_actor.global_position):
		return
	objective_phase = ObjectivePhase.COMPLETE
	is_complete = true
	objective_message = MANAUZZI_COMPLETE_MESSAGE
	_record("OBJECTIVE COMPLETE: %s" % MANAUZZI_OBJECTIVE_LABEL)
	_finalize_tactical_run(
		TacticalRunState.RunOutcome.OBJECTIVE_MET,
		true,
		"The selected role reached cover behind the west wall alive."
	)


func _check_opponents_down() -> void:
	## The "Platt is down" line is a Platt-flow label and is not presented for
	## the Manauzzi role. The Manauzzi slice has its own objective and never
	## reaches this branch through `_check_objective_progress`.
	if is_manauzzi_slice():
		return
	if objective_phase != ObjectivePhase.ENGAGE or _objective_targets.is_empty():
		return
	for opponent: Actor in _objective_targets:
		if not _is_neutralized(opponent):
			return
	objective_phase = ObjectivePhase.ESCAPE
	if selected_actor != null and selected_actor.profile != null \
			and selected_actor.profile.faction == ActorProfile.Faction.FBI:
		objective_message = "Platt is down; secure the escape position."
		_record("OBJECTIVE: Platt is down; secure the escape position.")
	else:
		objective_message = "Reach the Grogan/Dove Buick and attempt escape."
		_record("OBJECTIVE: Grogan and Dove are down; reach the Buick escape position.")


func _fail(
	message: String,
	outcome: TacticalRunState.RunOutcome = TacticalRunState.RunOutcome.FAILED
) -> void:
	if is_complete or objective_phase == ObjectivePhase.FAILED:
		return
	if downed_phase:
		_exit_downed_phase(false)
	_cancel_player_traversal()
	_cancel_companion_traversal()
	if _historical_director != null:
		_historical_director.stop()
	objective_phase = ObjectivePhase.FAILED
	is_complete = true
	objective_message = message
	_record("MISSION FAILED: %s" % message)
	_finalize_tactical_run(outcome, false, message)


func _is_selected_objective_met() -> bool:
	if selected_actor == null or selected_actor.profile == null:
		return false
	if selected_actor.current_state == Actor.ActorState.INCAPACITATED \
			or selected_actor.current_state == Actor.ActorState.DEAD:
		return false
	if selected_actor.profile.objective == ActorProfile.Objective.ESCAPE:
		return selected_actor.global_position.distance_to(ESCAPE_POSITION) <= 1.8
	if _objective_subjects.is_empty():
		return false
	for subject: Actor in _objective_subjects:
		if not _is_neutralized(subject):
			return false
	return true


func _is_neutralized(actor: Actor) -> bool:
	return actor != null and (
		actor.current_state == Actor.ActorState.DEAD
		or actor.current_state == Actor.ActorState.INCAPACITATED
	)

func _finalize_tactical_run(
		outcome: TacticalRunState.RunOutcome,
		objective_met: bool,
		detail: String
) -> void:
	if tactical_run == null or tactical_run.is_ended or selected_actor == null or selected_actor.profile == null:
		return
	var objective_status: TacticalRunState.ObjectiveStatus = (
		TacticalRunState.ObjectiveStatus.SUCCEEDED
		if objective_met
		else TacticalRunState.ObjectiveStatus.FAILED
	)
	var actor_fate: String = "ALIVE_AT_RUN_END"
	if selected_actor.current_state == Actor.ActorState.DEAD:
		actor_fate = "KILLED"
	elif selected_actor.current_state == Actor.ActorState.INCAPACITATED:
		actor_fate = "INCAPACITATED"
	elif outcome == TacticalRunState.RunOutcome.TIMEOUT:
		actor_fate = "ALIVE_AT_TIMEOUT"
	elif outcome == TacticalRunState.RunOutcome.TIMELINE_ENDED:
		actor_fate = "ALIVE_AT_TIMELINE_END"
	if not tactical_run.finish(outcome, objective_status, actor_fate, detail):
		return
	if _historical_director != null:
		_historical_director.stop()
	var divergence_log: Array[Dictionary] = []
	if _historical_director != null:
		divergence_log = _historical_director.beat_log.duplicate(true)
	after_action_report = AfterActionReport.generate(
		tactical_run,
		selected_actor.profile,
		null,
		divergence_log
	)
	tactical_run_finished.emit(after_action_report.duplicate(true))


func _cancel_player_traversal() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	_vaulting = false
	_exiting_window = false
	if _player_controller != null:
		_player_controller.set_movement_locked(false)


func _cancel_companion_traversal() -> void:
	if _companion_platt != null and _historical_director != null:
		_historical_director.cancel_authored_reaction(_companion_platt)


func _player_exclusions() -> Array[RID]:
	var exclusions: Array[RID] = []
	if selected_actor == null:
		return exclusions
	var collider: CollisionObject3D = selected_actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if collider != null:
		exclusions.append(collider.get_rid())
	return exclusions


func _objective_phase_name() -> String:
	if is_manauzzi_slice():
		match objective_phase:
			ObjectivePhase.COMPLETE:
				return "COVER REACHED"
			ObjectivePhase.FAILED:
				return "FAILED"
		return "REACH COVER"
	match objective_phase:
		ObjectivePhase.EXIT:
			return "WINDOW EXIT"
		ObjectivePhase.HOOD:
			return "HOOD CROSSING"
		ObjectivePhase.COVER:
			return "COVER ADVANCE"
		ObjectivePhase.ENGAGE:
			return "BUICK ENGAGEMENT"
		ObjectivePhase.ESCAPE:
			return "ESCAPE ATTEMPT"
		ObjectivePhase.COMPLETE:
			return "COMPLETE"
		ObjectivePhase.FAILED:
			return "FAILED"
	return "TACTICAL"


func _find_actor(actors: Array[Actor], actor_id: String) -> Actor:
	for actor: Actor in actors:
		if actor != null and actor.profile != null and actor.profile.actor_id == actor_id:
			return actor
	return null


func _find_nearest_opponent(actors: Array[Actor], selected: Actor) -> Actor:
	if selected == null or selected.profile == null:
		return null
	var nearest: Actor = null
	var nearest_distance: float = INF
	for actor: Actor in actors:
		if actor == selected or actor.profile == null:
			continue
		if actor.profile.faction == selected.profile.faction:
			continue
		var distance: float = selected.global_position.distance_squared_to(actor.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = actor
	return nearest


func _find_suppression_target(actors: Array[Actor]) -> Actor:
	for actor_id: String in SUPPRESSION_TARGET_IDS:
		var actor: Actor = _find_actor(actors, actor_id)
		if actor != null and actor.current_state != Actor.ActorState.DEAD:
			return actor
	return null


func _record(description: String) -> void:
	intervention_log.append("[%02d] %s" % [intervention_log.size() + 1, description])
	if tactical_run != null:
		tactical_run.record_event("INTERVENTION", description)


func _weapon_name() -> String:
	if _weapon.weapon == null:
		return "No weapon"
	return _weapon.weapon.display_name


func _actor_name(actor: Actor) -> String:
	if actor == null:
		return "Unknown actor"
	if actor.profile != null and not actor.profile.display_name.is_empty():
		return actor.profile.display_name
	return actor.name
## Whether the record supplies a recovery for the selected actor's current
## incapacitation.
##
## Only a documented recovery keeps a run alive through an incapacitation.
## An incapacitation with no recovery in the record -- or one whose recovery
## has already been skipped -- remains terminal, exactly as before.
func _has_pending_authored_recovery() -> bool:
	if _historical_director == null or selected_actor == null:
		return false
	return _historical_director.has_pending_authored_recovery(selected_actor)


## Enter the documented-unconsciousness window.
##
## The actor is incapacitated, so player agency is suspended: movement, fire,
## and reload are refused for as long as the actor is down. The outcome is
## authored from the record rather than produced by the player, so the message
## says so.
func _enter_downed_phase() -> void:
	downed_phase = true
	_cancel_player_traversal()
	_set_player_input_enabled(false)
	objective_message = DOWNED_MESSAGE
	_record("DOWNED: %s" % DOWNED_MESSAGE)


## Leave the documented-unconsciousness window.
##
## Called when the documented recovery is applied, or when the actor dies
## while down. Input is restored only for an actor who actually recovered.
func _exit_downed_phase(restored: bool) -> void:
	if not downed_phase:
		return
	downed_phase = false
	_set_player_input_enabled(true)
	if restored:
		objective_message = RECOVERED_MESSAGE
		_record("RECOVERED: %s" % RECOVERED_MESSAGE)


## Enable or disable the player's ability to act.
##
## Measured, not assumed: `FirstPersonController.move_actor`, `fire`, and
## `reload` all ran freely while the selected actor was INCAPACITATED, so the
## downed window has to refuse them explicitly.
func _set_player_input_enabled(enabled: bool) -> void:
	if _player_controller != null:
		_player_controller.set_movement_locked(not enabled)


## Whether player input is currently refused because the actor is down.
func is_player_input_locked() -> bool:
	return downed_phase
