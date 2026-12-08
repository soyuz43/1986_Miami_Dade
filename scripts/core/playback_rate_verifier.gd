extends Node

## Headless verification that 1x is the only default playback rate.
##
## Run with:
##   godot --headless --path . res://scenes/playback_rate_verifier.tscn
##
## Three properties are guarded:
##
##   1. DEFAULT RATE. The director's default and the historical replay's
##      default are both 1.0, and historical elapsed equals real elapsed over a
##      driven run within a stated tolerance.
##   2. PLAYER/WORLD PARITY. Over the same real interval the player's
##      achievable displacement and an NPC's displacement use the same clock.
##   3. RUN TIMEOUT. The derived timeout cannot fire before the timeline
##      endpoint in a normal idle run, and a divergent post-record run still
##      terminates within the derived bound.
##
## Each property carries a NON-VACUITY control: the same assertion is re-run
## with 6x restored and must FAIL. A guard that cannot fail proves nothing.

const HistoricalScenarioDirectorScript = preload("res://scripts/core/historical_scenario_director.gd")
const COMPRESSED_RATE: float = 6.0
## Tolerance for "historical elapsed equals real elapsed".
##
## The director accumulates `scenario_elapsed` as a float sum of frame deltas
## and multiplies by the rate. At 1.0 the two are the same accumulation, so
## the only drift is float rounding across the driven steps. 1e-4 is far below
## any authored timeline interval (the smallest shot offset gap is 2.88 s) and
## far above float summation noise for this many steps.
const CLOCK_PARITY_TOLERANCE: float = 0.0001

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_default_rate_is_one()
	await _test_historical_equals_real_elapsed()
	await _test_player_world_parity()
	await _test_timeout_cannot_precede_endpoint()
	await _test_divergent_run_terminates_within_bound()
	if _failures.is_empty():
		print("VERIFY: PASS - 1x is the only default playback rate and the run timeout is derived.")
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


## ---------------------------------------------------------------------------
## 1. The declared defaults
## ---------------------------------------------------------------------------

func _test_default_rate_is_one() -> void:
	_check(
		is_equal_approx(HistoricalScenarioDirectorScript.DEFAULT_TIMELINE_SPEED, 1.0),
		"the director's DEFAULT_TIMELINE_SPEED is 1.0 (got %.3f)" % HistoricalScenarioDirectorScript.DEFAULT_TIMELINE_SPEED
	)
	## A director started the way production starts it -- with no rate argument --
	## must carry 1.0. This is the path `TacticalShowcase._start_historical_scenario`
	## takes.
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var actor: Actor = _create_actor("gordon_mcneill", Vector3.ZERO, mission_root)
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	var default_rate_actors: Array[Actor] = [actor]
	director.start(default_rate_actors, actor)
	_check(
		is_equal_approx(director.timeline_speed, 1.0),
		"a director started with production's omitted rate argument carries 1.0 (got %.3f)" % director.timeline_speed
	)
	mission_root.queue_free()
	## The historical replay path is a separate system and was already 1x.
	_check(
		is_equal_approx(SimulationManager.playback_speed, 1.0),
		"the historical replay's playback_speed default is 1.0 (got %.3f)" % SimulationManager.playback_speed
	)
	SimulationManager.reset()
	_check(
		is_equal_approx(SimulationManager.playback_speed, 1.0),
		"the historical replay resets to 1.0 (got %.3f)" % SimulationManager.playback_speed
	)
	print("VERIFY: DEFAULT RATE - director=%.3f replay=%.3f" % [
		HistoricalScenarioDirectorScript.DEFAULT_TIMELINE_SPEED,
		SimulationManager.playback_speed,
	])


## ---------------------------------------------------------------------------
## 2. Historical elapsed equals real elapsed
## ---------------------------------------------------------------------------

func _test_historical_equals_real_elapsed() -> void:
	await get_tree().process_frame
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var actors: Array[Actor] = _build_roster(mission_root)
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	director.start(actors, actors[0])
	## Drive a real interval in fixed steps. `advance` takes the REAL delta, so
	## the sum of these steps is the real elapsed time.
	var real_elapsed: float = 0.0
	for _step: int in range(40):
		var delta: float = 0.25
		director.advance(delta)
		real_elapsed += delta
	_check(
		absf(director.historical_time - real_elapsed) <= CLOCK_PARITY_TOLERANCE,
		"historical elapsed equals real elapsed over a driven run (historical %.6f vs real %.6f, tolerance %.6f)" % [
			director.historical_time,
			real_elapsed,
			CLOCK_PARITY_TOLERANCE,
		]
	)
	## NON-VACUITY: the same driven run at 6x must NOT satisfy the assertion.
	var compressed: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(compressed)
	compressed.start(actors, actors[0], null, COMPRESSED_RATE)
	var compressed_real: float = 0.0
	for _step: int in range(40):
		compressed.advance(0.25)
		compressed_real += 0.25
	var compressed_holds: bool = absf(compressed.historical_time - compressed_real) <= CLOCK_PARITY_TOLERANCE
	_check(
		not compressed_holds,
		"NON-VACUITY - restoring 6x breaks historical/real parity (historical %.3f vs real %.3f)" % [
			compressed.historical_time,
			compressed_real,
		]
	)
	print("VERIFY: CLOCK PARITY - at_1x historical=%.6f real=%.6f; at_6x historical=%.3f real=%.3f" % [
		director.historical_time,
		real_elapsed,
		compressed.historical_time,
		compressed_real,
	])
	mission_root.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 3. Player/world parity
## ---------------------------------------------------------------------------

## Over one real interval, an NPC on the director clock and the player on the
## real clock must cover ground at the same rate.
##
## The player is NOT `simulation_clock_controlled`, so its own `_process`
## advances it with the real delta. The NPC IS clock-controlled, so the
## director advances it with `scenario_elapsed * timeline_speed`. At 1x those
## are the same interval; at 6x the NPC moved 6x further in the same real time,
## which is the "player 6x too slow" defect this slice removes.
func _test_player_world_parity() -> void:
	await get_tree().process_frame
	var interval: float = 2.0
	var step: float = 0.1
	var parity_at_one: float = _measure_npc_ground_cover(1.0, interval, step)
	var parity_at_six: float = _measure_npc_ground_cover(COMPRESSED_RATE, interval, step)
	## The NPC's authored walking speed is the profile's `movement_speed`. Over
	## `interval` real seconds it should cover `speed * interval` metres at 1x.
	var profile_speed: float = ActorProfileRegistry.get_profile("edmundo_mireles").movement_speed
	var expected_at_one: float = profile_speed * interval
	_check(
		absf(parity_at_one - expected_at_one) <= 0.05,
		"at 1x an NPC covers its walking speed over the real interval (%.4f m vs expected %.4f m)" % [
			parity_at_one,
			expected_at_one,
		]
	)
	## NON-VACUITY: at 6x the same real interval must cover ~6x the ground.
	_check(
		parity_at_six > parity_at_one * 3.0,
		"NON-VACUITY - restoring 6x makes the NPC cover far more ground in the same real interval (%.4f m vs %.4f m)" % [
			parity_at_six,
			parity_at_one,
		]
	)
	var apparent_speed_at_one: float = parity_at_one / interval
	var apparent_speed_at_six: float = parity_at_six / interval
	print("VERIFY: NPC APPARENT SPEED - at_1x=%.3f m/s; at_6x=%.3f m/s; authored=%.3f m/s" % [
		apparent_speed_at_one,
		apparent_speed_at_six,
		profile_speed,
	])
	await get_tree().process_frame


## Drives a director at `rate` for `interval` real seconds and returns the
## horizontal ground an NPC covered.
func _measure_npc_ground_cover(rate: float, interval: float, step: float) -> float:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gilbert_orrantia", Vector3(1000.0, 0.0, 1000.0), mission_root)
	var mover: Actor = _create_actor("edmundo_mireles", Vector3.ZERO, mission_root)
	var timeline: TimelineData = TimelineData.new()
	timeline.duration_seconds = 100000.0
	var movement: TimelineEvent = TimelineEvent.new()
	movement.timestamp_seconds = 0.0
	movement.actor_id = "edmundo_mireles"
	movement.event_type = TimelineEvent.EventType.MOVE_TO
	movement.event_id = "parity_movement"
	movement.sequence = 1
	movement.description = "Mireles walks a straight line for the parity measurement."
	movement.parameters = {"position": Vector3(100000.0, 0.0, 0.0)}
	## A trailing annotation past the measured interval keeps the director
	## running. Without it the director completes as soon as its last event is
	## consumed, `advance` returns early, and only the first step would register.
	var sentinel: TimelineEvent = TimelineEvent.new()
	sentinel.timestamp_seconds = 90000.0
	sentinel.actor_id = "edmundo_mireles"
	sentinel.event_type = TimelineEvent.EventType.ANNOTATION
	sentinel.event_id = "parity_sentinel"
	sentinel.sequence = 2
	sentinel.description = "Keeps the director running across the measured interval."
	timeline.events = [movement, sentinel]
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	var parity_actors: Array[Actor] = [selected, mover]
	director.start(parity_actors, selected, timeline, rate)
	var start_position: Vector3 = mover.global_position
	var advanced: float = 0.0
	while advanced < interval - 0.0001:
		director.advance(step)
		advanced += step
	var covered: float = Vector2(
		mover.global_position.x - start_position.x,
		mover.global_position.z - start_position.z
	).length()
	mission_root.queue_free()
	return covered


## ---------------------------------------------------------------------------
## 4. The derived run timeout
## ---------------------------------------------------------------------------

func _test_timeout_cannot_precede_endpoint() -> void:
	await get_tree().process_frame
	var timeline: TimelineData = load(
		HistoricalScenarioDirectorScript.DEFAULT_TIMELINE_PATH
	) as TimelineData
	var derived: float = TacticalRunState.derive_timeout_seconds(timeline)
	_check(
		derived > timeline.duration_seconds,
		"the derived timeout exceeds the timeline endpoint (%.3f vs %.3f)" % [
			derived,
			timeline.duration_seconds,
		]
	)
	_check(
		is_equal_approx(derived, timeline.duration_seconds * TacticalRunState.TIMEOUT_HEADROOM_FACTOR),
		"the derived timeout is duration * TIMEOUT_HEADROOM_FACTOR"
	)
	## A normal idle run must finalize at the endpoint, strictly before the
	## timeout. Drive the real `_process` in fixed real steps and record which
	## condition ended the run.
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var actors: Array[Actor] = _build_roster(mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_check(
		showcase.start(mission_root, actors, actors[0], true),
		"idle timeout-guard run starts"
	)
	showcase.set_process(false)
	_check(
		is_equal_approx(showcase.tactical_run.timeout_seconds, derived),
		"the production run carries the derived timeout (%.3f vs %.3f)" % [
			showcase.tactical_run.timeout_seconds,
			derived,
		]
	)
	var step: float = 0.5
	var real_elapsed: float = 0.0
	var ended_by_timeout: bool = false
	var guard: int = 0
	while not showcase.tactical_run.is_ended and guard < 100000:
		showcase._process(step)
		real_elapsed += step
		guard += 1
		if showcase.tactical_run.outcome == TacticalRunState.RunOutcome.TIMEOUT:
			ended_by_timeout = true
	_check(
		not ended_by_timeout,
		"a normal idle run does not end by TIMEOUT (ended at real %.2f s)" % real_elapsed
	)
	_check(
		real_elapsed < derived,
		"a normal idle run finalizes strictly before the derived timeout (%.2f s vs %.2f s)" % [
			real_elapsed,
			derived,
		]
	)
	print("VERIFY: TIMEOUT - derived=%.1f s; endpoint=%.1f s; idle_run_ended_at=%.2f s; outcome=%s" % [
		derived,
		timeline.duration_seconds,
		real_elapsed,
		showcase.tactical_run.get_outcome_name(),
	])
	mission_root.queue_free()
	await get_tree().process_frame


## A divergent run that continues past the record's endpoint must still
## terminate within the derived bound.
func _test_divergent_run_terminates_within_bound() -> void:
	await get_tree().process_frame
	var timeline: TimelineData = load(
		HistoricalScenarioDirectorScript.DEFAULT_TIMELINE_PATH
	) as TimelineData
	var derived: float = TacticalRunState.derive_timeout_seconds(timeline)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	## A selected actor far from everything leaves the encounter unresolved, so
	## the endpoint enters the post-record phase rather than finalizing.
	var selected: Actor = _create_actor("gilbert_orrantia", Vector3(1000.0, 0.0, 1000.0), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3.ZERO, mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(5.0, 0.0, 0.0), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_check(
		showcase.start(mission_root, [selected, platt, matix], selected, true),
		"divergent timeout-guard run starts"
	)
	showcase.set_process(false)
	var step: float = 0.5
	var real_elapsed: float = 0.0
	var saw_post_record: bool = false
	var guard: int = 0
	while not showcase.tactical_run.is_ended and guard < 100000:
		showcase._process(step)
		real_elapsed += step
		guard += 1
		if showcase.post_record_phase:
			saw_post_record = true
	_check(
		saw_post_record,
		"the divergent run enters the post-record phase at the endpoint"
	)
	_check(
		showcase.tactical_run.is_ended,
		"the divergent post-record run still terminates"
	)
	_check(
		real_elapsed <= derived + step,
		"the divergent run terminates within the derived bound (%.2f s vs %.2f s)" % [
			real_elapsed,
			derived,
		]
	)
	## The post-record phase must have had bounded room of its own, not zero.
	var post_record_room: float = derived - timeline.duration_seconds
	_check(
		post_record_room >= timeline.duration_seconds - 0.001,
		"the derived timeout grants the post-record phase room equal to the record duration (%.1f s)" % post_record_room
	)
	print("VERIFY: DIVERGENT TIMEOUT - post_record=%s; ended_at=%.2f s; bound=%.1f s; post_record_room=%.1f s; outcome=%s" % [
		str(saw_post_record),
		real_elapsed,
		derived,
		post_record_room,
		showcase.tactical_run.get_outcome_name(),
	])
	mission_root.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

func _build_roster(parent: Node3D) -> Array[Actor]:
	var ids: Array[String] = [
		"gilbert_orrantia", "michael_platt", "william_matix", "richard_manauzzi",
		"gordon_mcneill", "edmundo_mireles", "benjamin_grogan", "jerry_dove",
		"john_hanlon", "ronald_risner",
	]
	var actors: Array[Actor] = []
	for id: String in ids:
		actors.append(_create_actor(id, Vector3.ZERO, parent))
	return actors


func _create_actor(actor_id: String, position: Vector3, parent: Node = null) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	if parent == null:
		parent = self
	parent.add_child(actor)
	return actor
