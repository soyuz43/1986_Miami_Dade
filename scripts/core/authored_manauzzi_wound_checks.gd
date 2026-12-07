extends Node
## Headless verification that Manauzzi's documented WOUNDED state is supplied by
## the authored historical record, and not by the resolver's damage threshold.
##
## Run with:
##   godot --headless --path . res://scenes/authored_manauzzi_wound_checks.tscn
##
## This lives in its own scene because it drives the real
## HistoricalScenarioDirector over the real spawn layout, which needs an
## uncontaminated physics space. Freeing a previously instantiated crash scene
## leaves stale bodies behind that shift the spawn positions and stop the
## modeled rounds from landing, so this check must own the whole run.
##
## The gap this documents is recorded in docs/KNOWN_FIDELITY_GAPS.md: a
## single-ray shot shell cannot represent multiple superficial pellet wounds
## under a wound threshold calibrated for single projectiles.

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_authored_record_supplies_manauzzi_wound()

	if _failures.is_empty():
		print(
			"VERIFY: PASS - Manauzzi's documented WOUNDED state is supplied by the "
			+ "authored timeline record, with the resolver's own number left "
			+ "non-lethal and non-threshold-derived."
		)
		get_tree().quit(0)
	else:
		for failure: String in _failures:
			printerr("VERIFY: FAIL - %s" % failure)
		get_tree().quit(1)


func _test_authored_record_supplies_manauzzi_wound() -> void:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	mission_root.name = "AuthoredRoot"
	add_child(mission_root)
	CrashBlockout.build(mission_root)
	var sequence: CrashSequence = CrashSequence.new()
	sequence.auto_start = false
	sequence.name = "AuthoredCrashSequence"
	mission_root.add_child(sequence)
	sequence.setup()
	sequence.start()
	sequence._apply_at_time(CrashGeometry.SEQUENCE_DURATION)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var spawn_result: Dictionary = HistoricalSpawnSystem.spawn_gunfight_actors(
		mission_root, sequence, "gilbert_orrantia"
	)
	var actors: Array[Actor] = spawn_result.get("actors", []) as Array[Actor]
	await get_tree().physics_frame
	await get_tree().physics_frame

	var director: HistoricalScenarioDirector = HistoricalScenarioDirector.new()
	director.name = "AuthoredDirector"
	add_child(director)
	var started: bool = director.start(actors, spawn_result.get("selected_actor") as Actor)
	_check(started, "authored wound: the historical scenario director must start")
	director.advance(1000.0)

	var manauzzi: Actor = null
	var matix: Actor = null
	for actor: Actor in actors:
		if actor.profile == null:
			continue
		if actor.profile.actor_id == "richard_manauzzi":
			manauzzi = actor
		elif actor.profile.actor_id == "william_matix":
			matix = actor
	_check(
		manauzzi != null and matix != null,
		"authored wound: both documented actors are present in the spawned roster"
	)
	if not started or manauzzi == null or matix == null:
		mission_root.queue_free()
		await get_tree().process_frame
		return

	var fire_result: String = ""
	var fire_detail: String = ""
	var wound_result: String = ""
	var wound_detail: String = ""
	for beat: Dictionary in director.beat_log:
		var event_id: String = str(beat.get("event_id", ""))
		if event_id == "phase_1_matix_shotgun" and str(beat.get("result", "")) == "MODELED FIRE":
			fire_result = str(beat.get("result", ""))
			fire_detail = str(beat.get("detail", ""))
		elif event_id == "phase_1_manauzzi_wounded":
			wound_result = str(beat.get("result", ""))
			wound_detail = str(beat.get("detail", ""))

	print("VERIFY: AUTHORED FIRE BEAT - result=%s; detail='%s'" % [fire_result, fire_detail])
	print("VERIFY: AUTHORED WOUND BEAT - result=%s; detail='%s'" % [wound_result, wound_detail])
	print("VERIFY: AUTHORED MANAUZZI STATE - state=%d; health=%.1f; bleed=%.1f" % [
		int(manauzzi.current_state), manauzzi.current_health, manauzzi.bleed_timer,
	])
	_check(
		fire_result == "MODELED FIRE",
		"authored wound: Matix's shotgun beat must fire so the documented attack occurred (got '%s')" % fire_result
	)
	_check(
		fire_detail.contains("2 modeled round(s); 2 landed"),
		"authored wound: the beat must record 2 discharges with 2 landing (got '%s')" % fire_detail
	)
	_check(
		wound_result == "APPLIED",
		"authored wound: the documented wound event must be APPLIED by the authored path (got '%s')" % wound_result
	)
	_check(
		wound_detail.contains("Documented wound applied from the historical record"),
		"authored wound: the wound must be applied from the record, not from a damage threshold (got '%s')" % wound_detail
	)
	_check(
		manauzzi.current_state == Actor.ActorState.WOUNDED,
		"authored wound: Manauzzi must end in the documented WOUNDED state (got state %d)" % int(manauzzi.current_state)
	)
	_check(
		manauzzi.current_state != Actor.ActorState.DEAD \
			and manauzzi.current_state != Actor.ActorState.INCAPACITATED,
		"authored wound: the record documents superficial wounds, so Manauzzi must not be DEAD or INCAPACITATED (got state %d)" % int(manauzzi.current_state)
	)
	# TRIPWIRE, NOT A DESIRED OUTCOME.
	#
	# `100.0` is NOT asserted because it is the correct post-wound health. Per
	# gap 2 in docs/KNOWN_FIDELITY_GAPS.md, authored wounds do not decrement
	# health at all, so a documented casualty is WOUNDED at full health. That is
	# itself a known fidelity gap.
	#
	# This assertion exists to prove the WOUNDED state came from the authored
	# record rather than from a threshold applied to a resolver number, and to
	# FAIL LOUDLY the moment the authored path starts deducting health. A future
	# fix for gap 2 must update this assertion deliberately, together with the
	# accounting change. Do not relax the expected value to make a failure go
	# away, and do not delete this check. See gap 10.
	_check(
		is_equal_approx(manauzzi.current_health, 100.0),
		"authored wound TRIPWIRE (gap 2/gap 10): the authored path must not deduct a modeled damage amount; if this fails, a health-accounting fix landed and this assertion must be updated deliberately (health is %.1f)" % manauzzi.current_health
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
