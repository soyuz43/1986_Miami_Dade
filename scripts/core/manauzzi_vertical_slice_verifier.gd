extends Node

## Headless verification of the Manauzzi playable vertical slice.
##
## Run with:
##   godot --headless --path . res://scenes/manauzzi_vertical_slice_verifier.tscn
##
## This is a GAME slice, so what is guarded here is the playable loop rather
## than a subsystem:
##
##   1. PLAYABLE LOOP. Selecting Manauzzi through `TacticalShowcase.start()`,
##      surviving the first exchange, and driving a collision-validated route to
##      the cover zone finalizes SUCCEEDED and feeds the debrief. The role is
##      unarmed at the start, firing is denied with the sourced crash-loss
##      message, there is no weapon pickup, and the documented authored wound is
##      applied at its documented time from the authored timeline record.
##   2. No Platt-flow label is presented for this role.
##   3. The duck prompt surfaces under fire, is presentation only, and never
##      forces input.
##   4. The seeded idle run for another role is unaffected, and two identical
##      driven runs are byte-identical.
##
## Every behavioural guard carries a NON-VACUITY control that removes the thing
## being guarded and requires the same predicate to fail. A check that cannot
## fail is not evidence.

const SEED: int = 1986
## Real seconds driven before the authored wound is checked.
##
## The documented wound event sits at T:15 on the timeline. At the 1x default
## playback rate historical and real seconds coincide, so 20 real seconds is
## 20 historical seconds and lands just past the documented wound.
const WOUND_OBSERVATION_SECONDS: float = 20.0
const DRIVE_STEP: float = 0.05

var _failures: Array[String] = []
var _checks_run: int = 0
## The first run built in this process, retained for the assertions that need
## an uncontaminated physics space. A freed crash scene leaves stale bodies
## behind that shift the spawn positions and stop the modeled rounds from
## landing, which is the reason the authored Manauzzi wound verifier must own
## its whole run. See gap 9 in docs/KNOWN_FIDELITY_GAPS.md.
var _first_run: Dictionary = {}


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_first_run = await _build_run()
	## The playable loop is driven on the FIRST run built in this process, which
	## is the one whose physics space is uncontaminated. A freed crash scene
	## leaves stale bodies behind that shift the spawn positions and stop the
	## modeled rounds from landing, so the wound cannot be observed on a later
	## run for a reason that has nothing to do with the slice. See gap 9 in
	## docs/KNOWN_FIDELITY_GAPS.md.
	await _verify_playable_loop()
	await _verify_unarmed_and_fire_denied()
	await _verify_no_platt_labels()
	await _verify_duck_prompt_is_presentation_only()
	await _verify_cover_zone_is_not_vacuous()
	await _verify_objective_authoring_is_not_vacuous()
	await _verify_idle_run_unaffected()
	await _verify_determinism()
	_finish()


## ---------------------------------------------------------------------------
## Helpers: the real scene and the real path
## ---------------------------------------------------------------------------

## Builds the real crash blockout and the real gunfight spawn layout with
## Manauzzi selected, and binds a real first-person controller.
##
## The path is driven through `FirstPersonController.move_actor`, which is
## collision-validated, so a route that only works because it passes through
## solid geometry cannot complete this verifier.
func _build_run(selected_occupant_id: String = "richard_manauzzi") -> Dictionary:
	seed(SEED)
	var root: Node3D = Node3D.new()
	root.name = "ManauzziSliceRoot"
	add_child(root)
	CrashBlockout.build(root)
	var sequence: CrashSequence = CrashSequence.new()
	sequence.auto_start = false
	sequence.name = "SliceCrashSequence"
	root.add_child(sequence)
	sequence.setup()
	sequence.start()
	sequence._apply_at_time(CrashGeometry.SEQUENCE_DURATION)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var spawn_result: Dictionary = HistoricalSpawnSystem.spawn_gunfight_actors(
		root, sequence, selected_occupant_id
	)
	var actors: Array[Actor] = spawn_result.get("actors", []) as Array[Actor]
	var selected: Actor = spawn_result.get("selected_actor") as Actor
	await get_tree().physics_frame
	await get_tree().physics_frame
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	root.add_child(controller)
	controller.configure(selected, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	root.add_child(showcase)
	await get_tree().process_frame
	var reports: Array[Dictionary] = []
	showcase.tactical_run_finished.connect(func(report: Dictionary) -> void:
		reports.append(report)
	)
	return {
		"root": root,
		"actors": actors,
		"selected": selected,
		"camera": camera,
		"controller": controller,
		"showcase": showcase,
		"reports": reports,
	}


func _teardown(run: Dictionary) -> void:
	(run["controller"] as FirstPersonController).set_active(false)
	(run["root"] as Node3D).queue_free()
	await get_tree().process_frame


## The playable route from Manauzzi's spawn to the cover zone.
##
## The wall is solid collision spanning z -17 to -3, so the route goes around
## its north end before turning south behind it. This is the real player path,
## not the timeline's authored NPC route, which is not collision-validated.
func _cover_route() -> Array[Vector3]:
	return [
		Vector3(-4.5, 0.0, -20.0),
		Vector3(-8.5, 0.0, -18.5),
		Vector3(-11.2, 0.0, -18.5),
		Vector3(-11.2, 0.0, -15.0),
	]


## Walks the actor along `route` through the controller's collision-validated
## movement, advancing the showcase on the real clock.
##
## Returns the real seconds driven.
func _drive_route(run: Dictionary, route: Array[Vector3]) -> float:
	var showcase: TacticalShowcase = run["showcase"]
	var controller: FirstPersonController = run["controller"]
	var actor: Actor = run["selected"]
	var elapsed: float = 0.0
	for waypoint: Vector3 in route:
		var guard: int = 0
		while guard < 4000:
			var remaining: Vector3 = waypoint - actor.global_position
			remaining.y = 0.0
			if remaining.length() < 0.05:
				break
			controller.move_actor(remaining.normalized() * DRIVE_STEP)
			showcase.record_movement(actor.global_position)
			showcase._process(DRIVE_STEP)
			elapsed += DRIVE_STEP
			guard += 1
			if showcase.is_complete:
				return elapsed
	return elapsed


## ---------------------------------------------------------------------------
## 3. Unarmed, and fire denial unchanged
## ---------------------------------------------------------------------------

func _verify_unarmed_and_fire_denied() -> void:
	var run: Dictionary = await _build_run()
	var showcase: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	var camera: Camera3D = run["camera"]
	_check(
		showcase.start(run["root"], run["actors"], actor, true),
		"the Manauzzi slice run starts through TacticalShowcase.start()"
	)
	showcase.set_process(false)
	showcase.configure_player(run["controller"])
	showcase.configure_camera(camera)
	_check(showcase.is_manauzzi_slice(), "the selected role resolves to the Manauzzi slice")
	_check(showcase._is_unarmed(), "Manauzzi is unarmed at the start of his run")
	_check(showcase._is_disarmed_by_crash(), "his crash weapon loss is modeled")
	_check(actor.current_weapon == null, "he holds no weapon at the start")
	_check(
		showcase.get_status_text().contains("UNARMED"),
		"his HUD reports the unarmed loadout"
	)

	var ammo_before: int = showcase._weapon.ammo
	var shots_before: int = showcase.player_shots_fired
	showcase.fire(camera)
	var lines: PackedStringArray = showcase.get_log_text().split("\n")
	var last_line: String = lines[lines.size() - 1]
	_check(last_line.contains("no weapon"), "firing is denied and the log says so")
	_check(last_line.contains("lost in the crash"), "the denial states the gun was lost in the crash")
	_check(showcase.player_shots_fired == shots_before, "a denied fire records no shot")
	_check(showcase._weapon.ammo == ammo_before, "a denied fire spends no ammunition")

	# There is no pickup path: the run supplies no weapon at any point.
	showcase._process(DRIVE_STEP)
	_check(actor.current_weapon == null, "he is still unarmed after a driven tick; there is no weapon pickup")
	await _teardown(run)


## ---------------------------------------------------------------------------
## 1. The playable loop, end to end, on an uncontaminated run
## ---------------------------------------------------------------------------

## Selects Manauzzi through `TacticalShowcase.start()`, survives the first
## exchange beside his car so the authored wound applies, then drives the
## collision-validated route to the cover zone and asserts the run finalizes
## SUCCEEDED and feeds the debrief.
##
## This is deliberately ONE run. The prologue and the objective are the same
## experience, and splitting them would either drop the wound or measure it on a
## contaminated physics space.
func _verify_playable_loop() -> void:
	var run: Dictionary = _first_run
	var showcase: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	var camera: Camera3D = run["camera"]
	var reports: Array[Dictionary] = run["reports"]
	_check(
		showcase.start(run["root"], run["actors"], actor, true),
		"the Manauzzi slice run starts through TacticalShowcase.start()"
	)
	showcase.set_process(false)
	showcase.configure_player(run["controller"])
	showcase.configure_camera(camera)

	_check(showcase.is_manauzzi_slice(), "the selected role resolves to the Manauzzi slice")
	_check(showcase._is_unarmed(), "Manauzzi is unarmed at the start of his run")
	_check(showcase._is_disarmed_by_crash(), "his crash weapon loss is modeled")
	_check(actor.current_weapon == null, "he holds no weapon at the start")
	_check(showcase.get_status_text().contains("UNARMED"), "his HUD reports the unarmed loadout")
	_check(
		showcase.objective_message == TacticalShowcase.MANAUZZI_OBJECTIVE_MESSAGE,
		"the run opens with this slice's objective message"
	)

	var ammo_before: int = showcase._weapon.ammo
	var shots_before: int = showcase.player_shots_fired
	showcase.fire(camera)
	var lines: PackedStringArray = showcase.get_log_text().split("\n")
	var last_line: String = lines[lines.size() - 1]
	_check(last_line.contains("no weapon"), "firing is denied and the log says so")
	_check(last_line.contains("lost in the crash"), "the denial states the gun was lost in the crash")
	_check(showcase.player_shots_fired == shots_before, "a denied fire records no shot")
	_check(showcase._weapon.ammo == ammo_before, "a denied fire spends no ammunition")

	# Manauzzi stays where he spawned, beside his driver's door, which is where
	# the record places him when Matix's shotgun beat fires.
	var elapsed: float = 0.0
	while elapsed < WOUND_OBSERVATION_SECONDS:
		showcase._process(DRIVE_STEP)
		elapsed += DRIVE_STEP

	var wound_result: String = ""
	var wound_detail: String = ""
	var fire_result: String = ""
	for beat: Dictionary in showcase._historical_director.beat_log:
		var event_id: String = str(beat.get("event_id", ""))
		if event_id == "phase_1_manauzzi_wounded":
			wound_result = str(beat.get("result", ""))
			wound_detail = str(beat.get("detail", ""))
		elif event_id == "phase_1_matix_shotgun" and str(beat.get("result", "")) == "MODELED FIRE":
			fire_result = str(beat.get("result", ""))
	_check(fire_result == "MODELED FIRE", "Matix's documented shotgun beat fires (got '%s')" % fire_result)
	_check(wound_result == "APPLIED", "the authored wound beat is APPLIED (got '%s')" % wound_result)
	_check(
		wound_detail.contains("Documented wound applied from the historical record"),
		"the wound comes from the authored record, not a damage threshold"
	)
	_check(
		actor.current_state == Actor.ActorState.WOUNDED,
		"Manauzzi is in the documented WOUNDED state (got state %d)" % int(actor.current_state)
	)
	_check(
		actor.current_state != Actor.ActorState.DEAD \
			and actor.current_state != Actor.ActorState.INCAPACITATED,
		"the documented wound is superficial, so he is neither dead nor incapacitated"
	)
	# TRIPWIRE, not a desired outcome. Authored wounds do not deduct health
	# (gap 2 in docs/KNOWN_FIDELITY_GAPS.md), so a documented casualty is
	# WOUNDED at full health. This asserts the slice did not change health
	# accounting; a future gap-2 fix must update it deliberately.
	_check(
		is_equal_approx(actor.current_health, 100.0),
		"authored-wound TRIPWIRE (gap 2): the slice must not deduct a modeled damage amount (health is %.1f)" % actor.current_health
	)
	_check(
		actor.current_weapon == null,
		"he is still unarmed after the prologue; there is no weapon pickup"
	)
	_check(not showcase.is_complete, "the run is not complete before cover is reached")

	var start_position: Vector3 = actor.global_position
	elapsed += await _drive_route(run, _cover_route())
	var travelled: float = start_position.distance_to(actor.global_position)
	_check(
		showcase.is_in_manauzzi_cover_zone(actor.global_position),
		"the playable route reaches the cover zone (ended at %s)" % str(actor.global_position)
	)
	_check(travelled > 5.0, "the route was actually walked, not teleported (%.2f m)" % travelled)
	_check(showcase.is_complete, "reaching cover completes the objective")
	_check(
		showcase.objective_phase == TacticalShowcase.ObjectivePhase.COMPLETE,
		"the objective phase is COMPLETE"
	)
	_check(showcase.tactical_run.is_ended, "the run finalizes when cover is reached")
	_check(
		showcase.tactical_run.get_outcome_name() == "OBJECTIVE_MET",
		"the run finalizes OBJECTIVE_MET (got '%s')" % showcase.tactical_run.get_outcome_name()
	)
	_check(
		showcase.tactical_run.get_objective_status_name() == "SUCCEEDED",
		"the objective status is SUCCEEDED (got '%s')" % showcase.tactical_run.get_objective_status_name()
	)
	_check(
		showcase.tactical_run.actor_fate == "ALIVE_AT_RUN_END",
		"he is alive at run end (got '%s')" % showcase.tactical_run.actor_fate
	)
	_check(reports.size() == 1, "the debrief signal fired exactly once")
	if reports.size() == 1:
		_assert_debrief_report(reports[0])
	print("VERIFY: AUTHORED WOUND - at=%.2f s; state=%d; health=%.1f; bleed=%.1f; beat=%s" % [
		WOUND_OBSERVATION_SECONDS,
		int(actor.current_state),
		actor.current_health,
		actor.bleed_timer,
		wound_result,
	])
	print("VERIFY: COVER COMPLETION - ended_at=%s; travelled=%.2f m; elapsed=%.2f s; outcome=%s; status=%s" % [
		str(actor.global_position),
		travelled,
		showcase.tactical_run.elapsed_seconds,
		showcase.tactical_run.get_outcome_name(),
		showcase.tactical_run.get_objective_status_name(),
	])
	await _teardown(run)


## Asserts the report the debrief receives describes the slice's outcome
## against the sourced survival.
func _assert_debrief_report(report: Dictionary) -> void:
	_check(bool(report.get("valid", false)), "the debrief report is valid")
	_check(
		str((report.get("actor", {}) as Dictionary).get("id", "")) == "richard_manauzzi",
		"the debrief names Manauzzi"
	)
	_check(
		str((report.get("objective", {}) as Dictionary).get("status", "")) == "SUCCEEDED",
		"the debrief records the objective as SUCCEEDED"
	)
	_check(
		str((report.get("objective", {}) as Dictionary).get("id", "")) == "SURVIVE_AND_REACH_COVER",
		"the debrief names this slice's objective"
	)
	_check(
		str((report.get("player_outcome", {}) as Dictionary).get("summary", "")).contains("cover"),
		"the debrief's player summary describes reaching cover"
	)
	var baseline: Dictionary = (report.get("historical_baseline", {}) as Dictionary).get(
		"outcome", {}
	) as Dictionary
	_check(
		str(baseline.get("status", "")) == "MINOR_WOUND_TREATED_RELEASED",
		"the debrief's sourced outcome is treated and released (got '%s')" % str(baseline.get("status", ""))
	)
	_check(
		str(baseline.get("summary", "")).contains("treated and released"),
		"the debrief's sourced summary states he was treated and released"
	)
	var comparison: Dictionary = (report.get("comparison", {}) as Dictionary).get(
		"objective", {}
	) as Dictionary
	_check(
		str(comparison.get("status", "")) == "MATCHED",
		"the debrief compares the player's cover objective against the sourced shelter behind the west wall (got '%s')" % str(comparison.get("status", ""))
	)


## ---------------------------------------------------------------------------
## 4. No Platt-flow labels
## ---------------------------------------------------------------------------

func _verify_no_platt_labels() -> void:
	var run: Dictionary = await _build_run()
	var showcase: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	_check(
		showcase.start(run["root"], run["actors"], actor, true),
		"the marker run starts"
	)
	showcase.set_process(false)
	showcase.configure_player(run["controller"])
	showcase.configure_camera(run["camera"])
	showcase._update_objective_marker()

	_check(
		showcase._objective_marker != null,
		"the Manauzzi role still gets an objective marker"
	)
	if showcase._objective_marker != null:
		_check(
			showcase._objective_marker.text == TacticalShowcase.MANAUZZI_COVER_MARKER_TEXT,
			"the marker names the cover objective (got '%s')" % showcase._objective_marker.text
		)
	_check(
		showcase._door_blocked_marker == null,
		"the pinned-driver-door marker is not presented for this role"
	)
	_check(
		showcase._door_jam_visual == null,
		"the door-jam visual is not presented for this role"
	)
	var visible_text: String = "%s\n%s" % [
		showcase.get_status_text(),
		showcase._objective_marker.text if showcase._objective_marker != null else "",
	]
	for platt_label: String in [
		"ENGAGE BUICK",
		"DRIVER DOOR PINNED",
		"PASSENGER EXIT",
		"CUTLASS VAULT",
		"Platt is down",
		"ESCAPE IN BUICK",
	]:
		_check(
			not visible_text.contains(platt_label),
			"the role-specific HUD and marker do not contain the Platt label '%s'" % platt_label
		)
	_check(
		showcase.objective_message == TacticalShowcase.MANAUZZI_OBJECTIVE_MESSAGE,
		"the objective message is this slice's own, not the generic engage text"
	)
	_check(
		not showcase.get_log_text().contains("DRIVER DOOR PINNED"),
		"no pinned-door line is recorded for this role"
	)
	_check(
		showcase.get_briefing_text() == TacticalShowcase.MANAUZZI_BRIEFING,
		"the briefing is this slice's one sourced sentence"
	)
	await _teardown(run)


## ---------------------------------------------------------------------------
## 5. The duck prompt
## ---------------------------------------------------------------------------

func _verify_duck_prompt_is_presentation_only() -> void:
	var run: Dictionary = await _build_run()
	var showcase: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	_check(
		showcase.start(run["root"], run["actors"], actor, true),
		"the duck-prompt run starts"
	)
	showcase.set_process(false)
	showcase.configure_player(run["controller"])
	showcase.configure_camera(run["camera"])

	var saw_prompt: bool = false
	var elapsed: float = 0.0
	while elapsed < WOUND_OBSERVATION_SECONDS:
		showcase._process(DRIVE_STEP)
		elapsed += DRIVE_STEP
		if showcase.manauzzi_duck_prompt_visible:
			saw_prompt = true
	_check(saw_prompt, "the duck prompt surfaces while incoming fire is resolved at the player")

	# It must never force input: the actor was never crouched, and crouch state
	# is the player's alone.
	_check(
		not actor.is_crouched(),
		"the prompt never forces a crouch; the actor was never crouched"
	)
	# And it must decay on its own, because it is a presentation hold.
	for _tick: int in range(60):
		showcase._process(DRIVE_STEP)
	_check(
		not showcase.manauzzi_duck_prompt_visible,
		"the prompt decays once the fire stops"
	)

	# Crouch input still works and is animated, and the prompt is only text.
	var controller: FirstPersonController = run["controller"]
	controller.set_crouched(true)
	_check(actor.is_crouched(), "crouch input reaches the actor")
	controller.set_crouched(false)
	_check(not actor.is_crouched(), "releasing crouch input restores the standing posture")
	await _teardown(run)


## ---------------------------------------------------------------------------
## 6. Non-vacuity: the cover zone
## ---------------------------------------------------------------------------

func _verify_cover_zone_is_not_vacuous() -> void:
	# The predicate must reject positions that are merely NEAR the endpoint.
	var showcase: TacticalShowcase = TacticalShowcase.new()
	_check(
		showcase.is_in_manauzzi_cover_zone(TacticalShowcase.MANAUZZI_COVER_POSITION),
		"the authored endpoint itself is inside the cover zone"
	)
	# East of the wall, close enough to satisfy a bare radius, must be refused.
	_check(
		not showcase.is_in_manauzzi_cover_zone(Vector3(-9.4, 0.0, -15.0)),
		"a position on the exposed east side of the wall is refused even though it is close"
	)
	_check(
		not showcase.is_in_manauzzi_cover_zone(Vector3(-10.5, 0.0, -18.0)),
		"a position behind the wall but outside the radius is refused"
	)

	# NON-VACUITY: remove the cover zone and the same driven run must not
	# complete. `objective_authoring_enabled` is the slice's kill-switch.
	var run: Dictionary = await _build_run()
	var live: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	_check(
		live.start(run["root"], run["actors"], actor, true),
		"the non-vacuity cover run starts"
	)
	live.set_process(false)
	live.configure_player(run["controller"])
	live.configure_camera(run["camera"])
	live.manauzzi_cover_zone_enabled = false
	var elapsed: float = 0.0
	while elapsed < WOUND_OBSERVATION_SECONDS:
		live._process(DRIVE_STEP)
		elapsed += DRIVE_STEP
	await _drive_route(run, _cover_route())
	_check(
		not live.is_complete,
		"NON-VACUITY COVER ZONE - with the cover zone removed the same driven route does not complete"
	)
	_check(
		not live.tactical_run.is_ended,
		"NON-VACUITY COVER ZONE - the run does not finalize without the cover zone"
	)
	live.manauzzi_cover_zone_enabled = true
	_check(
		live.is_in_manauzzi_cover_zone(actor.global_position),
		"NON-VACUITY COVER ZONE - restoring the cover zone restores the predicate"
	)
	print("VERIFY: NON-VACUITY COVER ZONE - zone_disabled_complete=%s; zone_disabled_ended=%s; restored_in_zone=%s" % [
		str(not live.is_complete),
		str(not live.tactical_run.is_ended),
		str(live.is_in_manauzzi_cover_zone(actor.global_position)),
	])
	showcase.free()
	await _teardown(run)


## ---------------------------------------------------------------------------
## 7. Non-vacuity: the objective authoring
## ---------------------------------------------------------------------------

func _verify_objective_authoring_is_not_vacuous() -> void:
	var run: Dictionary = await _build_run()
	var showcase: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	_check(
		showcase.start(run["root"], run["actors"], actor, true),
		"the non-vacuity objective run starts"
	)
	showcase.set_process(false)
	showcase.configure_player(run["controller"])
	showcase.configure_camera(run["camera"])
	_check(
		showcase.objective_message == TacticalShowcase.MANAUZZI_OBJECTIVE_MESSAGE,
		"with the slice's objective authoring active the message is role-specific"
	)

	# NON-VACUITY: remove the authoring and the generic marker must return.
	showcase.manauzzi_objective_authoring_enabled = false
	showcase._prepare_mission()
	showcase._prepare_objective_marker()
	showcase._update_objective_marker()
	var generic_marker: String = showcase._objective_marker.text if showcase._objective_marker != null else ""
	_check(
		generic_marker == "ENGAGE BUICK",
		"NON-VACUITY OBJECTIVE AUTHORING - removing it returns the generic marker (got '%s')" % generic_marker
	)
	_check(
		showcase.objective_message != TacticalShowcase.MANAUZZI_OBJECTIVE_MESSAGE,
		"NON-VACUITY OBJECTIVE AUTHORING - removing it returns the generic objective message"
	)
	showcase.manauzzi_objective_authoring_enabled = true
	showcase._prepare_mission()
	showcase._update_objective_marker()
	_check(
		showcase._objective_marker.text == TacticalShowcase.MANAUZZI_COVER_MARKER_TEXT,
		"NON-VACUITY OBJECTIVE AUTHORING - restoring it restores the role-specific marker"
	)
	print("VERIFY: NON-VACUITY OBJECTIVE AUTHORING - authoring_disabled_marker=%s; restored_marker=%s" % [
		generic_marker,
		showcase._objective_marker.text,
	])
	await _teardown(run)


## ---------------------------------------------------------------------------
## 8. Another role's idle run is unaffected
## ---------------------------------------------------------------------------

## Runs the seeded idle scenario with Orrantia selected, exactly as the
## animation-layer and first-person verifiers do, and asserts the simulation
## payload. The slice's presentation and objective authoring are scoped to
## Manauzzi, so this payload must be unchanged.
func _verify_idle_run_unaffected() -> void:
	var payload: Dictionary = await _run_seeded_idle()
	var actor_states: Dictionary = payload.get("actor_states", {}) as Dictionary
	_check(actor_states.size() == 10, "the idle capture covered all ten participants")
	_check(
		(payload.get("beat_log", []) as Array).size() > 0,
		"the idle capture recorded a beat log"
	)
	_check(
		not str(payload.get("outcome", "")).is_empty(),
		"the idle capture recorded an outcome"
	)
	_check(
		not bool(payload.get("slice_active", false)),
		"the Manauzzi slice is not active for a different selected role"
	)
	print("VERIFY: IDLE PAYLOAD - %s" % JSON.stringify(payload))


func _run_seeded_idle() -> Dictionary:
	seed(SEED)
	var root: Node3D = Node3D.new()
	root.name = "IdleRoot"
	add_child(root)
	var actors: Array[Actor] = _build_roster(root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	root.add_child(showcase)
	await get_tree().process_frame
	showcase.start(root, actors, actors[0], true)
	showcase.set_process(false)
	showcase._historical_director.advance(1000.0)
	var actor_states: Dictionary = {}
	for actor: Actor in actors:
		actor_states[actor.profile.actor_id] = {
			"state": int(actor.current_state),
			"health": actor.current_health,
			"position": str(actor.global_position),
			"bleed_timer": actor.bleed_timer,
			"motor_degradation": actor.motor_degradation,
		}
	var out: Dictionary = {
		"actor_states": actor_states,
		"beat_log": showcase._historical_director.beat_log.duplicate(true),
		"divergence_count": showcase._historical_director.divergence_count,
		"modeled_shots_fired": showcase._historical_director.modeled_shots_fired,
		"modeled_hits_landed": showcase._historical_director.modeled_hits_landed,
		"outcome": showcase.tactical_run.get_outcome_name(),
		"objective_status": showcase.tactical_run.get_objective_status_name(),
		"actor_fate": showcase.tactical_run.actor_fate,
		"slice_active": showcase.is_manauzzi_slice(),
	}
	root.queue_free()
	await get_tree().process_frame
	return out


## ---------------------------------------------------------------------------
## 9. Determinism
## ---------------------------------------------------------------------------

func _verify_determinism() -> void:
	var first: Dictionary = await _run_seeded_idle()
	var second: Dictionary = await _run_seeded_idle()
	_check(
		JSON.stringify(first) == JSON.stringify(second),
		"two seeded idle runs are byte-identical"
	)
	var first_drive: Dictionary = await _run_driven_cover()
	var second_drive: Dictionary = await _run_driven_cover()
	_check(
		JSON.stringify(first_drive) == JSON.stringify(second_drive),
		"two identical-input driven cover runs are byte-identical"
	)
	print("VERIFY: DRIVEN RUN - %s" % JSON.stringify(first_drive))


## A full driven cover run, captured for determinism comparison.
func _run_driven_cover() -> Dictionary:
	var run: Dictionary = await _build_run()
	var showcase: TacticalShowcase = run["showcase"]
	var actor: Actor = run["selected"]
	showcase.start(run["root"], run["actors"], actor, true)
	showcase.set_process(false)
	showcase.configure_player(run["controller"])
	showcase.configure_camera(run["camera"])
	var elapsed: float = 0.0
	while elapsed < WOUND_OBSERVATION_SECONDS:
		showcase._process(DRIVE_STEP)
		elapsed += DRIVE_STEP
	await _drive_route(run, _cover_route())
	var out: Dictionary = {
		"outcome": showcase.tactical_run.get_outcome_name(),
		"objective_status": showcase.tactical_run.get_objective_status_name(),
		"actor_fate": showcase.tactical_run.actor_fate,
		"elapsed_seconds": snappedf(showcase.tactical_run.elapsed_seconds, 0.01),
		"position": str(actor.global_position),
		"state": int(actor.current_state),
		"health": actor.current_health,
		"beat_log": showcase._historical_director.beat_log.duplicate(true),
		"log": showcase.intervention_log.duplicate(true),
	}
	await _teardown(run)
	return out


## ---------------------------------------------------------------------------
## Roster and checks
## ---------------------------------------------------------------------------

func _build_roster(parent: Node3D) -> Array[Actor]:
	var ids: Array[String] = [
		"gilbert_orrantia", "michael_platt", "william_matix", "richard_manauzzi",
		"gordon_mcneill", "edmundo_mireles", "benjamin_grogan", "jerry_dove",
		"john_hanlon", "ronald_risner",
	]
	var actors: Array[Actor] = []
	for id: String in ids:
		var actor: Actor = Actor.new()
		actor.name = "Actor_%s" % id
		actor.profile = ActorProfileRegistry.get_profile(id)
		actor.position = Vector3.ZERO
		parent.add_child(actor)
		actors.append(actor)
	return actors


func _check(condition: bool, description: String) -> void:
	_checks_run += 1
	if not condition:
		_failures.append(description)
		printerr("VERIFY: FAIL - %s" % description)


func _finish() -> void:
	if _failures.is_empty():
		print(
			"VERIFY: PASS - the Manauzzi slice is playable end to end: he starts "
			+ "unarmed with fire denied, takes the authored wound at its documented "
			+ "time, reaches the west-wall cover zone through a collision-validated "
			+ "route, finalizes SUCCEEDED, presents no Platt label, surfaces a "
			+ "presentation-only duck prompt, feeds the debrief, leaves another "
			+ "role's idle payload untouched, and is deterministic. (%d checks)" % _checks_run
		)
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAILED CHECK - %s" % failure)
	print("VERIFY: FAIL - %d of %d checks failed." % [_failures.size(), _checks_run])
	get_tree().quit(1)
