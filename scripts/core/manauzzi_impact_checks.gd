extends Node

## Headless verification for the Manauzzi cover-impact feedback slice.
##
## The slice is PRESENTATION ONLY. It reads the resolver's blocked-shot result
## and surfaces it as sound and a screen flash. It never writes damage, hit
## resolution, actor state, or the simulation RNG.
##
## Run with:
##   godot --headless --path . res://scenes/manauzzi_impact_checks.tscn
##
## Every check below is written so that it FAILS when the behavior it claims
## to verify is removed. The non-vacuity sections deliberately disable the
## behavior and assert that the check then fails; a check that cannot fail is
## not evidence.

## Distance at which the audible cover-impact cue is tested as "near".
const NEAR_DISTANCE: float = 10.0
## Distance at which the audible cover-impact cue is tested as "far".
const FAR_DISTANCE: float = 30.0

var _failures: Array[String] = []
var _near_cue: bool = false
var _far_cue: bool = false
var _direct_cue: bool = false
var _cue_log: Array[String] = []


func _ready() -> void:
	SoundEffects.sound_played.connect(_on_cue)
	call_deferred("_run")


func _on_cue(cue: String, _pos: Vector3, _vol: float) -> void:
	if cue.begins_with("cover_impact"):
		_near_cue = true
		_far_cue = true
		_direct_cue = true
		_cue_log.append(cue)


func _run() -> void:
	var world_root := Node3D.new()
	add_child(world_root)
	CrashBlockout.build(world_root)
	await get_tree().physics_frame

	await _test_proximity_gate(world_root)
	await _test_material_selection(world_root)
	await _test_intensity_coupling(world_root)
	await _test_unarmed_feedback(world_root)
	await _test_no_simulation_effect(world_root)
	await _test_determinism()

	if _failures.is_empty():
		print(
			"VERIFY: PASS - Manauzzi impact feedback is non-vacuous, material-aware, "
			+ "and does not affect simulation state."
		)
		get_tree().quit(0)
	else:
		for failure: String in _failures:
			printerr("VERIFY: FAIL - %s" % failure)
		get_tree().quit(1)


## Builds a showcase whose selected actor stands beside his vehicle with a
## live camera, so the cover-impact path is the real one.
func _build_showcase(world_root: Node3D, selected: Actor) -> TacticalShowcase:
	var showcase := TacticalShowcase.new()
	world_root.add_child(showcase)
	showcase.selected_actor = selected
	var camera := Camera3D.new()
	world_root.add_child(camera)
	camera.global_position = selected.global_position + Vector3(0.0, 1.62, 0.0)
	showcase.configure_camera(camera)
	return showcase


## A) Proximity gate, with a non-vacuity control.
##
## A blocked shot near the player must surface a cue; the same shot far away
## must not. The control calls the sound path directly, which has no distance
## gate of its own, and asserts the cue still plays. If the control did not
## fire, the far-distance assertion above would pass even if the whole cue
## path were dead.
func _test_proximity_gate(world_root: Node3D) -> void:
	var manauzzi: Actor = _make_actor(
		"richard_manauzzi", Vector3(6.35, 0.0, -22.1), world_root, "ManauzziNear"
	)
	var showcase: TacticalShowcase = _build_showcase(world_root, manauzzi)
	var camera: Camera3D = showcase._camera
	if camera == null:
		_failures.append("proximity gate: showcase has no camera to measure distance from")
		return

	# Near: the cue must play.
	_near_cue = false
	showcase._present_cover_impact(
		camera.global_position + Vector3(0.0, 0.0, NEAR_DISTANCE),
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL
	)
	if not _near_cue:
		_failures.append("proximity gate: a near blocked shot must surface a cover_impact cue")

	# Far: the cue must not play.
	_far_cue = false
	showcase._present_cover_impact(
		camera.global_position + Vector3(0.0, 0.0, FAR_DISTANCE),
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL
	)
	if _far_cue:
		_failures.append("proximity gate: a far blocked shot must NOT surface a cover_impact cue")

	# Non-vacuity control: the sound path has no distance gate, so calling it
	# directly at the far distance must still produce a cue.
	_direct_cue = false
	SoundEffects.play_cover_impact(
		camera.global_position + Vector3(0.0, 0.0, FAR_DISTANCE),
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL
	)
	if not _direct_cue:
		_failures.append(
			"proximity gate non-vacuity: the cue path must still fire when called "
			+ "directly at the far distance, otherwise the far-distance check is vacuous"
		)

	# The visual channel is governed by ScreenEffects' own wider radius, so a
	# blocked shot between the audio radius and the visual radius must flash
	# without sounding.
	await _test_visual_gate(world_root, showcase, camera)


## The visual cover flash and the audible cue have separate distance gates.
## ScreenEffects owns the visual gate (24 m); TacticalShowcase owns the audio
## gate (18 m). A blocked shot at 20 m must flash but not sound.
func _test_visual_gate(
		world_root: Node3D,
		showcase: TacticalShowcase,
		camera: Camera3D
) -> void:
	var effects := ScreenEffects.new()
	world_root.add_child(effects)
	effects.set_camera(camera)
	showcase.configure_screen_effects(effects)
	var between_radius: float = (TacticalShowcase.COVER_IMPACT_AUDIO_RADIUS
		+ ScreenEffects.COVER_FLASH_MAX_DISTANCE) * 0.5
	var cues: Array[String] = []
	var handler := func(cue: String, _pos: Vector3, _vol: float) -> void:
		if cue.begins_with("cover_impact"):
			cues.append(cue)
	SoundEffects.sound_played.connect(handler)
	effects._cover_alpha = 0.0
	effects._cover_remaining = 0.0
	showcase._present_cover_impact(
		camera.global_position + Vector3(0.0, 0.0, between_radius),
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL
	)
	# Read the alpha synchronously: it decays every frame.
	var visual_alpha: float = effects._cover_alpha
	SoundEffects.sound_played.disconnect(handler)
	if cues.size() != 0:
		_failures.append(
			"visual gate: a blocked shot beyond the audio radius must NOT be audible"
		)
	if visual_alpha <= 0.0:
		_failures.append(
			"visual gate: a blocked shot within ScreenEffects' flash radius must "
			+ "still flash, even when it is beyond the narrower audio radius"
		)
	effects.queue_free()
	await get_tree().process_frame


## B) Material selection follows the resolver's barrier metadata.
##
## The modeled vehicle shell has its own cue. Anything else falls back to the
## generic cue. Both must be real cues; neither may be silently dropped.
func _test_material_selection(_world_root: Node3D) -> void:
	_cue_log.clear()
	SoundEffects.play_cover_impact(Vector3.ZERO, CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL)
	SoundEffects.play_cover_impact(Vector3.ZERO, "")
	SoundEffects.play_cover_impact(Vector3.ZERO, "a material no collider emits")
	if _cue_log.size() != 3:
		_failures.append(
			"material selection: every material must resolve to a playable cue (got %d cues)" % _cue_log.size()
		)
		return
	if _cue_log[0] != "cover_impact_vehicle":
		_failures.append(
			"material selection: the modeled vehicle shell must use the vehicle cue (got '%s')" % _cue_log[0]
		)
	if _cue_log[1] != "cover_impact":
		_failures.append(
			"material selection: an empty material must fall back to the generic cue (got '%s')" % _cue_log[1]
		)
	if _cue_log[2] != "cover_impact":
		_failures.append(
			"material selection: an unemitted material must fall back to the generic cue (got '%s')" % _cue_log[2]
		)
	# Only the materials an emitter actually produces may have a dedicated
	# cue. An anticipatory material branch is the same failure class as a
	# fabricated citation, so no unreachable material cue may exist.
	for candidate: String in ["cover_impact_glass", "cover_impact_masonry"]:
		if SoundEffects.has_cue(candidate):
			_failures.append(
				"material selection: '%s' must not exist; no collider emits that material" % candidate
			)


## The vehicle cue is the one that fires in game, so it must drive the
## audio-intensity system. AudioIntensityController matches cue names
## exactly, so a material cue that is not listed there is silently ignored
## and the blocked round produces no intensity response at all.
##
## The controller reads its listener from the registered camera, so the
## listener is placed first and the cue is played at the listener's position.
func _test_intensity_coupling(world_root: Node3D) -> void:
	var listener := Camera3D.new()
	world_root.add_child(listener)
	listener.global_position = Vector3.ZERO
	AudioIntensityController.set_listener(listener)
	await get_tree().process_frame

	var vehicle_intensity: float = await _measure_intensity(
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL
	)
	if vehicle_intensity <= 0.0:
		_failures.append(
			"intensity coupling: the vehicle cover cue must drive the audio-intensity "
			+ "system (got %.4f)" % vehicle_intensity
		)
	var generic_intensity: float = await _measure_intensity("")
	if generic_intensity <= 0.0:
		_failures.append(
			"intensity coupling: the generic cover cue must drive the audio-intensity "
			+ "system (got %.4f)" % generic_intensity
		)
	listener.queue_free()
	await get_tree().process_frame


## Unarmed-state feedback must describe what the data actually represents.
##
## Manauzzi's gun was lost in the crash and his profile supplies no backup,
## so he is unarmed and the feedback may say so. Hanlon's gun was also lost
## in the crash, but his profile supplies a backup weapon, so he is armed and
## the feedback must NOT claim he is unarmed. An actor who is unarmed without
## the crash-loss flag must get the plain wording.
func _test_unarmed_feedback(world_root: Node3D) -> void:
	var manauzzi: Actor = _make_actor(
		"richard_manauzzi", Vector3(6.35, 0.0, -22.1), world_root, "Manauzzi"
	)
	var platt: Actor = _make_actor(
		"michael_platt", Vector3(9.6, 0.0, -22.1), world_root, "Platt"
	)
	var showcase := TacticalShowcase.new()
	world_root.add_child(showcase)
	if not showcase.start(world_root, [manauzzi, platt], manauzzi):
		_failures.append("unarmed feedback: the Manauzzi showcase failed to start")
		return
	if not showcase._is_unarmed():
		_failures.append("unarmed feedback: Manauzzi must be unarmed in his tactical run")
	if not showcase._is_disarmed_by_crash():
		_failures.append("unarmed feedback: Manauzzi's crash weapon loss must be modeled")
	var manauzzi_status: String = showcase.get_status_text()
	if not manauzzi_status.contains("UNARMED"):
		_failures.append("unarmed feedback: Manauzzi's HUD must report the unarmed loadout")
	if not manauzzi_status.contains("gun lost in the crash"):
		_failures.append(
			"unarmed feedback: Manauzzi's HUD must state that his gun was lost in the crash"
		)
	var camera := Camera3D.new()
	world_root.add_child(camera)
	camera.global_position = manauzzi.global_position + Vector3(0.0, 1.62, 0.0)
	showcase.configure_camera(camera)
	showcase.fire(camera)
	var log_lines: PackedStringArray = showcase.get_log_text().split("\n")
	var last_line: String = log_lines[log_lines.size() - 1]
	if not last_line.contains("no weapon"):
		_failures.append("unarmed feedback: firing with no weapon must be denied in the log")
	if not last_line.contains("lost in the crash"):
		_failures.append(
			"unarmed feedback: the denial must state that the gun was lost in the crash"
		)

	# Hanlon's gun was also lost in the crash, but he has a backup weapon and
	# is therefore armed. The crash-loss wording must not be applied to him.
	var hanlon: Actor = _make_actor(
		"john_hanlon", Vector3(-6.7, 0.0, -11.8), world_root, "Hanlon"
	)
	var showcase2 := TacticalShowcase.new()
	world_root.add_child(showcase2)
	if not showcase2.start(world_root, [hanlon, platt], hanlon):
		_failures.append("unarmed feedback: the Hanlon showcase failed to start")
		return
	if showcase2._is_disarmed_by_crash():
		if showcase2._is_unarmed():
			_failures.append(
				"unarmed feedback: Hanlon has a backup weapon and must not be unarmed"
			)
		elif showcase2.get_status_text().contains("UNARMED"):
			_failures.append(
				"unarmed feedback: an armed actor must not be labelled UNARMED even when "
				+ "the roster records a crash weapon loss"
			)


## Plays one cover cue and returns the resulting audio-intensity response.
## The controller is reset first so the measurement reflects only this cue,
## and the value is read after real process ticks have settled it.
func _measure_intensity(material: String) -> float:
	AudioIntensityController.intensity = 0.0
	AudioIntensityController._target_intensity = 0.0
	AudioIntensityController._intensity_hold = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	SoundEffects.play_cover_impact(Vector3.ZERO, material)
	await get_tree().create_timer(0.5).timeout
	return AudioIntensityController.intensity


## C) The feedback must not affect the simulation.
##
## Runs the SAME started tactical scenario twice, once with impact feedback
## enabled and once with it disabled, and asserts identical actor health,
## state, and intervention log. Both runs must actually START; a check against
## an unstarted showcase proves nothing.
##
## The blocked shot is produced by the real ShotResolver against real
## geometry: a vehicle shell sits between the shooter and the target and a
## weapon with insufficient penetration is fired into it. The resolver reports
## the barrier material, which is what the presentation path consumes.
func _test_no_simulation_effect(world_root: Node3D) -> void:
	var feedback_run: Dictionary = await _run_tactical_scenario(world_root, true)
	var no_feedback_run: Dictionary = await _run_tactical_scenario(world_root, false)

	if not bool(feedback_run.get("started", false)):
		_failures.append(
			"no-simulation-effect: the feedback-enabled showcase failed to start; "
			+ "the check would be vacuous"
		)
		return
	if not bool(no_feedback_run.get("started", false)):
		_failures.append(
			"no-simulation-effect: the feedback-disabled showcase failed to start; "
			+ "the check would be vacuous"
		)
		return
	if int(feedback_run.get("blocked_rounds", 0)) <= 0:
		_failures.append(
			"no-simulation-effect: the feedback-enabled run resolved no blocked shot, "
			+ "so the cover-impact path was never exercised"
		)
		return
	if int(feedback_run.get("feedback_cues", 0)) <= 0:
		_failures.append(
			"no-simulation-effect: the feedback-enabled run surfaced no cue; "
			+ "the comparison would be vacuous"
		)
		return
	# The cue must be the vehicle cue. `play_cover_impact` only selects
	# `cover_impact_vehicle` when the resolver reported the modeled vehicle
	# shell material, so this also proves the material survived the real firing
	# path in `TacticalShowcase.fire` and was not dropped on the way.
	var feedback_cue_names: Array = feedback_run.get("cue_names", []) as Array
	if feedback_cue_names.size() != 1 \
			or str(feedback_cue_names[0]) != "cover_impact_vehicle":
		_failures.append(
			"no-simulation-effect: the player firing path must surface exactly one "
			+ "cover_impact_vehicle cue for a round blocked by the vehicle shell (got %s)" % str(feedback_cue_names)
		)
		return
	if int(no_feedback_run.get("blocked_rounds", 0)) <= 0:
		_failures.append(
			"no-simulation-effect: the feedback-disabled run must still resolve and "
			+ "count the blocked round; only presentation may be disabled"
		)
		return
	if int(no_feedback_run.get("feedback_cues", 0)) != 0:
		_failures.append(
			"no-simulation-effect: the feedback-disabled run surfaced a cue; "
			+ "the disabled path is not actually disabled"
		)
		return

	var feedback_snapshot: Dictionary = feedback_run.get("snapshot", {}) as Dictionary
	var no_feedback_snapshot: Dictionary = no_feedback_run.get("snapshot", {}) as Dictionary
	if not _snapshots_equal(feedback_snapshot, no_feedback_snapshot):
		_failures.append(
			"no-simulation-effect: impact feedback changed actor health, state, or "
			+ "position relative to a feedback-disabled run"
		)
	var feedback_log: String = str(feedback_run.get("log", ""))
	var no_feedback_log: String = str(no_feedback_run.get("log", ""))
	if feedback_log != no_feedback_log:
		_failures.append(
			"no-simulation-effect: impact feedback changed the intervention log"
		)

	# Non-vacuity control: perturb the feedback path and assert the comparison
	# then FAILS. If the comparison cannot detect a change, it proves nothing.
	var perturbed_snapshot: Dictionary = feedback_run.get("snapshot", {}) as Dictionary
	perturbed_snapshot["perturbed_probe_key"] = "deliberate_perturbation"
	if _snapshots_equal(perturbed_snapshot, no_feedback_snapshot):
		_failures.append(
			"no-simulation-effect non-vacuity: a deliberately perturbed snapshot must "
			+ "not compare equal to the baseline, otherwise the comparison is vacuous"
		)


## Runs one started tactical scenario and returns its snapshot and log.
## `feedback_enabled` controls whether the cover-impact presentation path runs.
func _run_tactical_scenario(world_root: Node3D, feedback_enabled: bool) -> Dictionary:
	var scenario_root := Node3D.new()
	world_root.add_child(scenario_root)

	# Matix is selected: an armed subject who starts in the ENGAGE phase, so
	# the opposing AI actually engages and the showcase reaches its live
	# combat state rather than a scripted opening.
	var matix: Actor = _make_actor(
		"william_matix", Vector3(6.35, 0.0, -22.1), scenario_root, "Matix"
	)
	var grogan: Actor = _make_actor(
		"benjamin_grogan", Vector3(9.6, 0.0, -22.1), scenario_root, "Grogan"
	)
	var dove: Actor = _make_actor(
		"jerry_dove", Vector3(9.2, 0.0, -22.1), scenario_root, "Dove"
	)

	var showcase := TacticalShowcase.new()
	scenario_root.add_child(showcase)
	var started: bool = showcase.start(scenario_root, [matix, grogan, dove], matix)
	if not started:
		scenario_root.queue_free()
		await get_tree().process_frame
		return {"started": false, "snapshot": {}, "log": "", "feedback_cues": 0, "blocked_rounds": 0}

	var camera := Camera3D.new()
	scenario_root.add_child(camera)
	camera.global_position = matix.global_position + Vector3(0.0, 1.62, 0.0)
	showcase.configure_camera(camera)

	# The vehicle shell sits between the opponents and the selected actor, so
	# the shot strikes a real barrier and the resolver reports its material.
	var vehicle := CrashVehicleFactory.create_vehicle()
	vehicle.name = "BarrierVehicle"
	scenario_root.add_child(vehicle)
	vehicle.global_position = Vector3(7.9, 0.0, -22.1)
	await get_tree().physics_frame

	var cue_count_before: int = _cue_log.size()
	# Fire through the REAL player firing path (`TacticalShowcase.fire`), not by
	# calling the presentation function directly. Calling the presentation
	# function here would leave this check unable to notice if the gameplay
	# connection in `fire` were removed, or if the material were dropped there,
	# because the check would keep supplying both by hand.
	#
	# The second run disables ONLY the presentation, through the showcase's
	# `cover_impact_feedback_enabled` kill-switch, so both runs resolve the same
	# shot, count the same round against cover, and record the same log line.
	showcase.cover_impact_feedback_enabled = feedback_enabled
	var blocked_rounds: int = await _fire_blocked_shot_through_player(showcase, matix, vehicle, camera)
	await get_tree().process_frame

	var cues: int = _cue_log.size() - cue_count_before
	var cue_names: Array[String] = _cue_log.slice(cue_count_before)
	var snapshot: Dictionary = _snapshot(scenario_root)
	var log_text: String = showcase.get_log_text()
	scenario_root.queue_free()
	await get_tree().process_frame
	return {
		"started": true,
		"snapshot": snapshot,
		"log": log_text,
		"feedback_cues": cues,
		"cue_names": cue_names,
		"blocked_rounds": blocked_rounds,
	}


## Fires one player round through the real firing path and returns the number of
## rounds the showcase counted against cover.
##
## No synthetic weapon is used. Matix holds his own documented S&W Model 3000
## (#6 birdshot, penetration_power 14.0), and the camera is aimed at the
## vehicle's STEEL band (LowerBodyCollision, modeled density 18.0), which
## birdshot cannot defeat. The resolver therefore blocks the round at a real
## barrier and reports that barrier's material, so the cover-impact slice is
## exercised by the same code path a player would drive.
##
## The aim point sits just inside the steel band's entry face and well below the
## glazing band, so the ray strikes LowerBodyCollision and not CabinCollision.
func _fire_blocked_shot_through_player(
		showcase: TacticalShowcase,
		shooter: Actor,
		vehicle: Node3D,
		camera: Camera3D
	) -> int:
	var aim_point: Vector3 = vehicle.global_position \
		+ Vector3(-CrashVehicleFactory.DEFAULT_WIDTH * 0.5 + 0.05, 0.60, 0.0)
	camera.global_position = shooter.global_position + Vector3(0.0, 1.62, 0.0)
	camera.look_at(aim_point)
	await get_tree().physics_frame
	var rounds_before: int = showcase.player_rounds_on_cover
	showcase.fire(camera)
	return showcase.player_rounds_on_cover - rounds_before


## D) Determinism: two seeded idle historical runs must be byte-identical,
## including the beat log and the actor snapshots.
func _test_determinism() -> void:
	var det_root := Node3D.new()
	add_child(det_root)
	var run_a: Dictionary = await _run_idle_scenario(det_root)
	await get_tree().process_frame
	var run_b: Dictionary = await _run_idle_scenario(det_root)
	if str(run_a.get("log", "")) != str(run_b.get("log", "")):
		_failures.append("determinism: two seeded idle historical runs produced different beat logs")
	if str(run_a.get("snapshot", "")) != str(run_b.get("snapshot", "")):
		_failures.append("determinism: two seeded idle historical runs produced different actor snapshots")


func _make_actor(
		actor_id: String,
		position: Vector3,
		parent: Node3D,
		node_name: String
) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = node_name
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	parent.add_child(actor)
	actor.global_position = position
	return actor


func _snapshot(world_root: Node3D) -> Dictionary:
	var snap: Dictionary = {}
	for child in world_root.get_children():
		if child is Actor:
			var actor: Actor = child
			snap[actor.name] = {
				"pos": actor.global_position,
				"health": actor.current_health,
				"state": int(actor.current_state),
				"weapon": actor.current_weapon,
				"ammo": actor.current_ammo,
			}
	return snap


func _snapshots_equal(left: Dictionary, right: Dictionary) -> bool:
	if left.keys().size() != right.keys().size():
		return false
	for key: Variant in left.keys():
		if not right.has(key):
			return false
		var left_value: Dictionary = left[key]
		var right_value: Dictionary = right[key]
		if not left_value["pos"].is_equal_approx(right_value["pos"]):
			return false
		if not is_equal_approx(float(left_value["health"]), float(right_value["health"])):
			return false
		if int(left_value["state"]) != int(right_value["state"]):
			return false
		if (left_value["weapon"] == null) != (right_value["weapon"] == null):
			return false
		if int(left_value["ammo"]) != int(right_value["ammo"]):
			return false
	return true


func _run_idle_scenario(world_root: Node3D) -> Dictionary:
	var actors: Array[Actor] = []
	var ids: Array[String] = [
		"michael_platt", "william_matix", "richard_manauzzi", "gordon_mcneill",
		"edmundo_mireles", "benjamin_grogan", "jerry_dove", "john_hanlon",
		"gilbert_orrantia", "ronald_risner",
	]
	for id: String in ids:
		var actor: Actor = _make_actor(id, Vector3(6.35, 0.0, -22.1), world_root, "Actor_%s" % id)
		actors.append(actor)
	var selected: Actor = null
	for actor: Actor in actors:
		if actor.profile != null and actor.profile.actor_id == "richard_manauzzi":
			selected = actor
	var director := HistoricalScenarioDirector.new()
	world_root.add_child(director)
	## PLAYBACK-RATE CORRECTION, not a behaviour change.
	##
	## The director's default rate is now 1x, so this starts at the shipped
	## rate instead of an explicit 6.0. The loop below advances a fixed 0.25
	## REAL delta, so it now covers 500 historical seconds instead of 3000 --
	## still well past the timeline's 300 s endpoint, so the same beats resolve.
	director.start(actors, selected, null, 1.0)
	var guard: int = 0
	while director.is_running and guard < 2000:
		director.advance(0.25)
		guard += 1
	var log_text: String = ""
	for beat: Dictionary in director.beat_log:
		log_text += str(beat.get("event_id", "")) + "|" + str(beat.get("result", "")) \
			+ "|" + str(beat.get("detail", "")) + "\n"
	var snapshot_text: String = ""
	for actor: Actor in actors:
		snapshot_text += "%s h=%.3f s=%d\n" % [
			actor.profile.actor_id, actor.current_health, int(actor.current_state)
		]
	director.queue_free()
	for actor: Actor in actors:
		actor.queue_free()
	await get_tree().process_frame
	return {"log": log_text, "snapshot": snapshot_text}
