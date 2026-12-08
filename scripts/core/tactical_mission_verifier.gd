extends Node

const HistoricalScenarioDirectorScript = preload("res://scripts/core/historical_scenario_director.gd")

## Headless verification for the live tactical mission systems.
##
## Run with:
##   godot --headless --path . res://scenes/tactical_mission_verifier.tscn

var _failures: Array[String] = []
var _finished_report: Dictionary = {}
var _reaction_cancel_count: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_audio_cue_loading()
	await _test_audio_playback_lifecycle()
	_test_role_objectives_and_aar()
	_test_weapon_runtime()
	_test_traversal_controller()
	await _test_first_person_crouch()
	await _test_shot_barrier()
	_test_vehicle_collision()
	await _test_mission_flow()
	await _test_tactical_timeout()
	await _test_fbi_neutralize_objective()
	await _test_historical_fbi_neutralize_objective()
	await _test_historical_zero_hit_fire_does_not_complete_objective()
	await _test_resolved_endpoint_still_finalizes()
	await _test_post_record_phase_advances_non_player_actors()
	await _test_selected_actor_incapacitation()
	await _test_companion_platt_traversal()
	await _test_authored_reaction_registration_contract()
	await _test_authored_reaction_supersession()
	await _test_companion_terminal_interruption(Actor.ActorState.DEAD, "death")
	await _test_companion_terminal_interruption(Actor.ActorState.INCAPACITATED, "incapacitation")
	await _test_player_interruption_reaches_report()
	await _test_faction_opponents()
	await _test_ai_respects_cover()
	await _test_ai_sighting_updates_after_cover_transition()
	await _test_suppressive_fire_volume()
	await _test_opening_burst_counters()
	await _test_companion_burst_counters()
	_test_spread_cone_bound()
	await _test_traversal_cancellation_and_failure()
	await _test_reload_during_opening_burst()
	await _test_real_controller_route()
	await _test_historical_scenario_director()
	await _test_historical_event_boundaries_and_authored_states()
	await _test_historical_scenario_integration()
	await _test_historical_scenario_end_to_end()
	await _test_documented_wound_survives_to_final_beat()
	await _test_player_intervention_prevents_documented_wound()
	await _test_player_casualty_requires_actual_hit()
	await _test_matix_authored_recovery_survives_incapacitation()
	await _test_non_authored_incapacitation_still_fails()
	if _failures.is_empty():
		print("VERIFY: PASS - tactical weapons, barriers, traversal, and mission flow are valid.")
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)


func _test_audio_cue_loading() -> void:
	for cue: String in ["engine_idle", "street_ambience"]:
		var stream: AudioStreamWAV = SoundEffects._streams.get(cue) as AudioStreamWAV
		if stream == null:
			continue
		var implied_frames: float = stream.get_length() * stream.mix_rate
		var bytes_per_frame: float = float(stream.data.size()) / implied_frames
		var measurement: String = (
			"MEASURE: cue=%s data_bytes=%d length_seconds=%.6f mix_rate=%d "
			+ "implied_frames=%.3f bytes_per_frame=%.6f"
		) % [
				cue,
				stream.data.size(),
				stream.get_length(),
				stream.mix_rate,
				implied_frames,
				bytes_per_frame,
			]
		print(measurement)
	for cue: String in [
		"rifle", "pistol", "shotgun", "footstep", "footstep_soft",
		"street_ambience", "engine_idle", "crash_impact",
	]:
		_check(SoundEffects.has_cue(cue), "audio cue '%s' loads" % cue)
	_check(SoundEffects.is_looping_cue("street_ambience"), "street ambience loops")
	_check(SoundEffects.is_looping_cue("engine_idle"), "engine idle loops")
	_check(not SoundEffects.is_looping_cue("rifle"), "rifle shot remains one-shot audio")
	for cue: String in ["street_ambience", "engine_idle"]:
		var stream: AudioStreamWAV = SoundEffects._streams.get(cue) as AudioStreamWAV
		if stream == null:
			continue
		_check(
			stream.loop_end == int(stream.get_length() * stream.mix_rate),
			"%s loop end uses duration-derived frame count" % cue
		)
		_check(stream.loop_begin == 0, "%s loop starts at frame zero" % cue)
	var sfx_bus_index: int = AudioServer.get_bus_index(&"SFX")
	var ambience_bus_index: int = AudioServer.get_bus_index(&"Ambience")
	_check(sfx_bus_index >= 0, "SFX bus exists")
	_check(ambience_bus_index >= 0, "Ambience bus exists")
	var mini14: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	var revolver: WeaponData = WeaponRegistry.get_weapon("service_revolver_38")
	_check(
		SoundEffects.gunshot_cue_for_weapon(mini14) == "rifle",
		"Mini-14 selects the unsuppressed rifle cue"
	)
	_check(
		SoundEffects.gunshot_volume_db_for_weapon(mini14) > SoundEffects.gunshot_volume_db_for_weapon(revolver),
		"Mini-14 report volume exceeds revolver volume"
	)


func _test_audio_playback_lifecycle() -> void:
	var failure_count_before_audio: int = _failures.size()
	print("MEASURE: starting headless audio playback lifecycle checks")
	var original_master_volume: float = AudioServer.get_bus_volume_linear(0)
	var original_master_muted: bool = AudioServer.is_bus_mute(0)
	SoundEffects.set_master_volume_linear(0.37)
	_check(
		is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.37),
		"master volume API applies linear volume"
	)
	SoundEffects.set_master_volume_linear(2.0)
	_check(
		is_equal_approx(AudioServer.get_bus_volume_linear(0), 1.0),
		"master volume API clamps to the supported range"
	)
	SoundEffects.set_master_muted(true)
	_check(AudioServer.is_bus_mute(0), "master mute API mutes the master bus")
	SoundEffects.set_master_muted(original_master_muted)
	SoundEffects.set_master_volume_linear(original_master_volume)

	var one_shot: AudioStreamPlayer3D = SoundEffects.play_sound("footstep", Vector3.ZERO)
	_check(one_shot != null, "one-shot playback constructs a player")
	if one_shot != null:
		_check(is_instance_valid(one_shot), "one-shot player is a valid instance")
		_check(one_shot.get_parent() == SoundEffects, "one-shot player is parented to SoundEffects")
		_check(one_shot.bus == &"SFX", "one-shot player routes to SFX")
		var one_shot_duration: float = one_shot.stream.get_length()
		print(
			"MEASURE: one_shot duration=%.6f playing_after_play=%s"
			% [one_shot_duration, str(one_shot.playing)]
		)
		await get_tree().create_timer(one_shot_duration + 1.0).timeout
		var one_shot_still_valid: bool = is_instance_valid(one_shot)
		var one_shot_still_playing: bool = one_shot.playing if one_shot_still_valid else false
		print(
			"MEASURE: one_shot valid_after_wait=%s playing_after_wait=%s"
			% [str(one_shot_still_valid), str(one_shot_still_playing)]
		)
		_check(not is_instance_valid(one_shot), "one-shot player frees after finished")

	var loop_player: AudioStreamPlayer3D = SoundEffects.play_loop("engine_idle", Vector3.ZERO)
	_check(loop_player != null, "loop playback constructs a player")
	if loop_player != null:
		_check(is_instance_valid(loop_player), "loop player is a valid instance")
		_check(loop_player.get_parent() == SoundEffects, "loop player is parented to SoundEffects")
		_check(loop_player.bus == &"Ambience", "loop player routes to Ambience")
		await get_tree().create_timer(loop_player.stream.get_length() + 0.2).timeout
		_check(is_instance_valid(loop_player), "loop player does not self-free at stream end")
		_check(loop_player.playing, "loop player continues playing after stream end")
		var stopped_loop: bool = SoundEffects.stop_loop(loop_player)
		_check(stopped_loop, "stop_loop reports stopping a live loop player")
		await get_tree().process_frame
		_check(not is_instance_valid(loop_player), "stop_loop frees a loop player")
		var stopped_freed_loop: bool = SoundEffects.stop_loop(loop_player)
		var stopped_null: bool = SoundEffects.stop_loop(null)
		_check(
			not stopped_freed_loop and not stopped_null,
			"stop_loop safely ignores already-freed and null players"
		)
	if _failures.size() == failure_count_before_audio:
		print("VERIFY: PASS - audio playback lifecycle and bus controls are exercised.")
	else:
		print("VERIFY: FAIL - audio playback lifecycle or bus controls failed.")


func _test_weapon_runtime() -> void:
	var actor: Actor = _create_actor("michael_platt", Vector3.ZERO)
	var runtime: WeaponRuntime = WeaponRuntime.new()
	runtime.configure(actor, 1986)
	var initial_ammo: int = runtime.ammo
	_check(runtime.try_fire(), "weapon runtime fires on a ready weapon")
	_check(runtime.ammo == initial_ammo - 1, "firing consumes one round")
	_check(not runtime.can_fire(), "automatic cadence blocks an immediate second shot")
	runtime.tick(0.2)
	_check(runtime.can_fire(), "weapon becomes ready after the modeled cooldown")
	while runtime.ammo > 0:
		runtime.try_fire()
		runtime.tick(1.0)
	_check(runtime.ammo == 0, "runtime can exhaust the modeled magazine")
	_check(runtime.start_reload(), "empty weapon accepts a reload")
	runtime.tick(runtime.weapon.reload_time_seconds + 0.01)
	_check(runtime.ammo == runtime.weapon.magazine_size, "reload refills the modeled magazine")

	var first: WeaponRuntime = WeaponRuntime.new()
	var second: WeaponRuntime = WeaponRuntime.new()
	first.configure(actor, 12345)
	second.configure(actor, 12345)
	var first_results: Array[bool] = []
	var second_results: Array[bool] = []
	for _index: int in range(8):
		first_results.append(first.try_fire())
		second_results.append(second.try_fire())
		first.tick(0.2)
		second.tick(0.2)
	_check(first_results == second_results, "identical seeds reproduce malfunction decisions")


func _test_traversal_controller() -> void:
	var traversal: TraversalController = TraversalController.new()
	traversal.start_from(Vector3.ZERO)
	_check(traversal.phase == TraversalController.Phase.EXIT, "traversal starts at the window exit")
	traversal.set_route_position(Vector3.ONE)
	traversal.update(Vector3.ONE)
	_check(traversal.phase == TraversalController.Phase.HOOD, "traversal advances to the hood crossing")
	traversal.set_route_position(Vector3(2.0, 0.0, 0.0))
	traversal.update(Vector3(2.0, 0.0, 0.0))
	_check(traversal.phase == TraversalController.Phase.COVER, "traversal advances to cover")


func _test_first_person_crouch() -> void:
	var actor: Actor = _create_actor("michael_platt", Vector3.ZERO)
	actor.ensure_agent_collider()
	var camera: Camera3D = Camera3D.new()
	add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	add_child(controller)
	controller.configure(actor, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	var standing_height: float = actor.get_body_height()
	var standing_eye_height: float = actor.get_eye_height()
	var crouch_key: InputEventKey = InputEventKey.new()
	crouch_key.keycode = KEY_CTRL
	crouch_key.physical_keycode = KEY_CTRL
	crouch_key.pressed = true
	Input.parse_input_event(crouch_key)
	await get_tree().create_timer(0.2).timeout
	_check(actor.get_body_height() < standing_height, "crouching lowers the actor body height")
	_check(actor.get_eye_height() < standing_eye_height, "crouching lowers the actor eye height")
	var collision: CollisionShape3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider/CollisionShape3D"
	) as CollisionShape3D
	_check(collision != null and collision.shape is CapsuleShape3D, "actor collider exists for crouch verification")
	if collision != null and collision.shape is CapsuleShape3D:
		_check(is_equal_approx((collision.shape as CapsuleShape3D).height, actor.get_body_height()), "crouching updates the actor hit shape")
	_check(controller.camera.global_position.y < actor.global_position.y + standing_eye_height - 0.1, "crouching lowers the first-person camera")
	crouch_key.pressed = false
	Input.parse_input_event(crouch_key)
	controller.queue_free()
	camera.queue_free()
	actor.queue_free()
	await get_tree().process_frame


func _test_shot_barrier() -> void:
	var world_root: Node3D = Node3D.new()
	add_child(world_root)
	var target: Actor = _create_actor("jerry_dove", Vector3(0.0, 0.0, 5.0), world_root)
	target.ensure_agent_collider()
	var wall: StaticBody3D = _create_test_barrier(world_root, "Wall", 2.5)
	await get_tree().physics_frame
	var wall_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		Vector3(0.0, 1.0, 0.0),
		Vector3.BACK,
		WeaponRegistry.get_weapon("sw_model_459"),
		[],
		ShotResolver.DEFAULT_RANGE,
		target
	)
	_check(wall_result.blocked, "wall without barrier metadata remains opaque")
	_check(not wall_result.hit_success, "wall blocks a shot from reaching the actor behind it")
	wall.queue_free()
	await get_tree().physics_frame
	var tree: StaticBody3D = _create_test_barrier(world_root, "Tree", 2.5)
	await get_tree().physics_frame
	var tree_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		Vector3(0.0, 1.0, 0.0),
		Vector3.BACK,
		WeaponRegistry.get_weapon("sw_model_459"),
		[],
		ShotResolver.DEFAULT_RANGE,
		target
	)
	_check(tree_result.blocked, "tree without barrier metadata remains opaque")
	_check(not tree_result.hit_success, "tree blocks a shot from reaching the actor behind it")
	tree.queue_free()
	await get_tree().physics_frame

	var vehicle: Node3D = CrashVehicleFactory.create_vehicle()
	vehicle.name = "TestVehicle"
	vehicle.position = Vector3(5.0, 0.0, 0.0)
	world_root.add_child(vehicle)
	var penetration_target: Actor = _create_actor(
		"jerry_dove", Vector3(5.0, 0.0, -5.0), world_root
	)
	penetration_target.ensure_agent_collider()
	await get_tree().physics_frame
	var shot_origin: Vector3 = Vector3(5.0, 1.0, 5.0)
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")
	var revolver_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		shot_origin,
		Vector3.FORWARD,
		revolver,
		[],
		ShotResolver.DEFAULT_RANGE,
		penetration_target
	)
	var rifle_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		shot_origin,
		Vector3.FORWARD,
		WeaponRegistry.get_weapon("ruger_mini14"),
		[],
		ShotResolver.DEFAULT_RANGE,
		penetration_target
	)
	var weak_weapon: WeaponData = WeaponData.new()
	weak_weapon.penetration_power = 10.0
	weak_weapon.damage_base = 50.0
	var weak_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		shot_origin,
		Vector3.FORWARD,
		weak_weapon,
		[],
		ShotResolver.DEFAULT_RANGE,
		penetration_target
	)
	var damage_reduced: bool = revolver_result.hit_success \
		and revolver_result.damage > 0.0 and revolver_result.damage < revolver.damage_base
	_check(revolver_result.hit_success, ".357 defeats the modeled vehicle-shell barrier")
	_check(rifle_result.hit_success, ".223 defeats the modeled vehicle-shell barrier")
	_check(weak_result.blocked and not weak_result.hit_success, "insufficient penetration remains blocked by a vehicle")
	_check(weak_result.reason.contains("sheet-metal/glass"), "vehicle block reason identifies its modeled material")
	_check(damage_reduced, "vehicle penetration reduces actor damage according to the ballistic solver")

	# Two-band guard. The vehicle body carries TWO collision shapes with
	# DIFFERENT modeled densities, so the reduced damage a round carries must
	# depend on which band the ray struck. A single ray at one height would let
	# a regression in either band pass unnoticed.
	#
	# The expected values below are HARD-CODED, not derived from the resolver's
	# formula. Deriving them from the same ratio the solver uses would make the
	# guard restate the implementation instead of pinning the behaviour.
	#
	# Band geometry (scripts/crash/vehicle_factory.gd):
	#   LowerBodyCollision - steel band,  density 18.0, spans y 0.10 - 0.82
	#   CabinCollision     - glazing band, density 11.0, spans y 0.97 - 1.59
	var steel_origin: Vector3 = Vector3(5.0, 0.5, 5.0)
	var glazing_origin: Vector3 = Vector3(5.0, 1.0, 5.0)
	var steel_band_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		steel_origin,
		Vector3.FORWARD,
		revolver,
		[],
		ShotResolver.DEFAULT_RANGE,
		penetration_target
	)
	var glazing_band_result: LiveShotResult = ShotResolver.resolve(
		get_viewport().world_3d,
		glazing_origin,
		Vector3.FORWARD,
		revolver,
		[],
		ShotResolver.DEFAULT_RANGE,
		penetration_target
	)
	print("VERIFY: TWO-BAND GUARD - steel_y=0.5 hit=%s damage=%.4f; glazing_y=1.0 hit=%s damage=%.4f" % [
		str(steel_band_result.hit_success),
		steel_band_result.damage,
		str(glazing_band_result.hit_success),
		glazing_band_result.damage,
	])
	# Steel band, LowerBodyCollision, modeled density 18.0.
	_check(
		steel_band_result.hit_success and not steel_band_result.blocked,
		"two-band guard: the .357 must defeat the steel band (LowerBodyCollision, density 18.0)"
	)
	# Glazing band, CabinCollision, modeled density 11.0.
	_check(
		glazing_band_result.hit_success and not glazing_band_result.blocked,
		"two-band guard: the .357 must defeat the glazing band (CabinCollision, density 11.0)"
	)

	# INVARIANTS REPLACE THE FORMER ABSOLUTE PINS 47.0909 AND 56.0000.
	#
	# Those two values were derived artifacts of
	#   damage_base * (penetration_power - density) / penetration_power
	# with damage_base 70, penetration_power 55 and the authored densities 18 and
	# 11. No source establishes them: no document states that a .357 through a
	# vehicle door carries 47.0909 damage. They pinned the implementation
	# rather than a fact about 1986, and the projectile system's energy factor
	# multiplies the barrier result, so they can no longer hold by construction.
	#
	# They are deliberately NOT retuned. Choosing physics to reproduce a derived
	# artifact would be backwards. What replaced them is the set of invariants
	# below, which is what the guard was always trying to protect: that the two
	# bands resolve to their intended shapes, that the denser band costs more,
	# and that a barrier really reduces damage. Each still fails on a
	# regression, and the exact-value coverage lives in
	# scripts/core/projectile_ballistics_verifier.gd instead.
	#
	# Band identity is asserted by NAME. If gravity drop ever moved a guard ray
	# across a band boundary, this fails with the shape it actually struck
	# rather than silently reporting the other band's damage.
	_check(
		steel_band_result.barrier_shape_name == "LowerBodyCollision",
		"two-band guard: the steel shot must strike LowerBodyCollision, not '%s' -- a drop-induced band-boundary shift must fail loudly" % steel_band_result.barrier_shape_name
	)
	_check(
		glazing_band_result.barrier_shape_name == "CabinCollision",
		"two-band guard: the glazing shot must strike CabinCollision, not '%s' -- a drop-induced band-boundary shift must fail loudly" % glazing_band_result.barrier_shape_name
	)
	# Ordering: a barrier reduces damage, and the denser band reduces it more.
	_check(
		steel_band_result.damage > 0.0,
		"two-band guard: the .357 through the steel band must carry positive damage (got %.4f)" % steel_band_result.damage
	)
	_check(
		steel_band_result.damage < glazing_band_result.damage,
		"two-band guard: the denser steel band must reduce damage MORE than the glazing band (steel %.4f vs glazing %.4f)" % [
			steel_band_result.damage, glazing_band_result.damage,
		]
	)
	_check(
		glazing_band_result.damage < revolver.damage_base,
		"two-band guard: the glazing band must still reduce damage below damage_base %.1f (got %.4f)" % [
			revolver.damage_base, glazing_band_result.damage,
		]
	)
	# The two bands must actually differ, or the guard is measuring one band twice.
	_check(
		not is_equal_approx(steel_band_result.damage, glazing_band_result.damage),
		"two-band guard: the steel and glazing bands must produce DIFFERENT reduced damage"
	)
	print("VERIFY: PENETRATION GUARDS - wall_blocked=%s; tree_blocked=%s; weak_vehicle_blocked=%s; .357_hit=%s; .223_hit=%s; reduced_damage_357_steel=%.4f/%.3f; reduced_damage_357_glazing=%.4f/%.3f; weak_reason=%s" % [
		str(wall_result.blocked),
		str(tree_result.blocked),
		str(weak_result.blocked),
		str(revolver_result.hit_success),
		str(rifle_result.hit_success),
		steel_band_result.damage,
		revolver.damage_base,
		glazing_band_result.damage,
		revolver.damage_base,
		weak_result.reason,
	])
	world_root.queue_free()
	await get_tree().process_frame


func _create_test_barrier(parent: Node3D, barrier_name: String, position_z: float) -> StaticBody3D:
	var barrier: StaticBody3D = StaticBody3D.new()
	barrier.name = barrier_name
	var collision: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(2.0, 2.0, 0.25)
	collision.shape = shape
	collision.position.z = position_z
	barrier.add_child(collision)
	parent.add_child(barrier)
	return barrier


func _test_vehicle_collision() -> void:
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle()
	add_child(vehicle)
	_check(vehicle.get_node_or_null("VehicleCollision") is StaticBody3D, "vehicle factory creates physical collision")
	var lower_shape: CollisionShape3D = vehicle.get_node_or_null(
		"VehicleCollision/LowerBodyCollision"
	) as CollisionShape3D
	_check(lower_shape != null and lower_shape.shape is BoxShape3D, "vehicle collision has a solid body shape")
	vehicle.queue_free()


func _test_mission_flow() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var subject_vehicle: Node3D = _create_subject_vehicle(mission_root)
	var platt: Actor = _create_actor(
		"michael_platt",
		subject_vehicle.to_global(TacticalShowcase.PASSENGER_SEAT_LOCAL_POSITION),
		mission_root
	)
	var matix: Actor = _create_actor(
		"william_matix",
		subject_vehicle.to_global(TacticalShowcase.DRIVER_SEAT_LOCAL_POSITION),
		mission_root
	)
	platt.set_seated(true, 0.0)
	matix.set_seated(true, 0.0)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	var camera: Camera3D = Camera3D.new()
	mission_root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	mission_root.add_child(controller)
	controller.configure(platt, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	await get_tree().process_frame
	showcase.tactical_run_finished.connect(func(report: Dictionary) -> void:
		_finished_report = report.duplicate(true)
	)
	var actors: Array[Actor] = [platt, matix, grogan, dove]
	_check(showcase.start(mission_root, actors, platt), "Platt mission starts")
	showcase.configure_player(controller)
	showcase.set_process(false)
	_check(platt.global_position.is_equal_approx(subject_vehicle.to_global(TacticalShowcase.PASSENGER_SEAT_LOCAL_POSITION)), "Platt stays in the modeled front passenger seat")
	_check(platt.posture == Actor.Posture.SEATED, "Platt retains his historical seated posture")
	_check(matix.global_position.is_equal_approx(subject_vehicle.to_global(TacticalShowcase.DRIVER_SEAT_LOCAL_POSITION)), "Matix remains in the driver seat")
	_check(matix.posture == Actor.Posture.SEATED, "Matix retains his historical seated posture")
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.EXIT, "mission begins at the passenger-side window exit objective")
	_check(TacticalShowcase.WINDOW_THROUGH_POSITION.is_equal_approx(CrashGeometry.SUBJECT_PASSENGER_WINDOW_POSITION), "tactical exit targets the concrete passenger-side window coordinates")
	_check(TacticalShowcase.WINDOW_THROUGH_POSITION.x > CrashGeometry.SUBJECT_FINAL.x, "tactical exit waypoint is east of the subject vehicle center")
	_check(TacticalShowcase.WINDOW_CLEAR_POSITION.is_equal_approx(CrashGeometry.SUBJECT_CUTLASS_ROOF_ENTRY_POSITION), "tactical exit climbs onto the adjacent Cutlass roof")
	_check(TacticalShowcase.WINDOW_EXIT_POSITION.is_equal_approx(CrashGeometry.SUBJECT_CUTLASS_ROOF_EXIT_POSITION), "tactical exit ends at the concrete Cutlass roof waypoint")
	_check(showcase.request_window_exit(), "corroborated passenger-side window exit is available at mission start")
	_check(controller.movement_locked, "window exit locks player movement")
	await get_tree().create_timer(TacticalShowcase.SUPPRESSION_SEQUENCE_DURATION_SECONDS + 0.1).timeout
	_check(platt.get_climb_progress() > 0.0, "Platt enters an articulated climb pose while leaving the vehicle")
	_check(is_zero_approx(platt.global_rotation.z), "Platt stays upright during the window climb")
	await get_tree().create_timer(TacticalShowcase.WINDOW_EXIT_DURATION_SECONDS + 0.1).timeout
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.HOOD, "window exit advances to hood crossing")
	_check(controller.movement_locked, "player remains locked on the Cutlass roof until the vault starts")
	platt.global_position = TacticalShowcase.VAULT_START_POSITION
	_check(showcase.request_vault(), "hood vault is available at the Cutlass")
	_check(controller.movement_locked, "Cutlass vault keeps player movement locked")
	await get_tree().create_timer(0.9).timeout
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.COVER, "hood crossing advances to cover")
	_check(not controller.movement_locked, "vault completion restores player movement")
	platt.global_position = TacticalShowcase.COVER_POSITION
	showcase.record_movement(platt.global_position)
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.ENGAGE, "cover route advances to combat")
	grogan.set_actor_state(Actor.ActorState.DEAD)
	dove.set_actor_state(Actor.ActorState.DEAD)
	showcase._check_opponents_down()
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.ESCAPE, "defeating both opponents enables escape")
	platt.global_position = TacticalShowcase.ESCAPE_POSITION
	showcase.record_movement(platt.global_position)
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.COMPLETE, "reaching the Buick completes the mission")
	_check(showcase.tactical_run.is_ended, "mission completion finalizes the tactical run")
	_check(showcase.after_action_report.get("valid", false), "mission completion generates a valid AAR")
	_check(_finished_report.get("valid", false), "mission completion emits the AAR for presentation")
	_check(
		showcase.after_action_report.get("objective", {}).get("status", "") == "SUCCEEDED",
		"AAR records the completed suspect escape objective"
	)
	_check(
		showcase.after_action_report.get("comparison", {}).get("objective", {}).get("status", "") == "MATCHED",
		"AAR matches Buick entry against the documented objective milestone"
	)
	print("SAMPLE AAR: %s" % JSON.stringify(showcase.after_action_report))
	mission_root.queue_free()
	await get_tree().process_frame


func _test_role_objectives_and_aar() -> void:
	for actor_id: String in ActorProfileRegistry.RESOURCE_PATHS:
		var profile: ActorProfile = ActorProfileRegistry.get_profile(actor_id)
		_check(profile != null, "%s profile loads for objective validation" % actor_id)
		if profile != null:
			_check(profile.has_valid_objective(), "%s has a faction-appropriate objective" % actor_id)
	var expected_incident_outcomes: Dictionary = {
		"benjamin_grogan": "KILLED",
		"jerry_dove": "KILLED",
		"michael_platt": "KILLED",
		"william_matix": "KILLED",
		"gordon_mcneill": "SERIOUSLY_WOUNDED",
		"edmundo_mireles": "SERIOUSLY_WOUNDED",
		"john_hanlon": "SERIOUSLY_WOUNDED",
		"richard_manauzzi": "MINOR_WOUND_TREATED_RELEASED",
		"gilbert_orrantia": "MINOR_WOUND_TREATED_RELEASED",
		"ronald_risner": "UNHARMED",
	}
	for actor_id: String in expected_incident_outcomes:
		var incident_profile: ActorProfile = ActorProfileRegistry.get_profile(actor_id)
		var incident_run: TacticalRunState = TacticalRunState.new()
		incident_run.begin(incident_profile)
		incident_run.finish(
			TacticalRunState.RunOutcome.TIMELINE_ENDED,
			TacticalRunState.ObjectiveStatus.FAILED,
			"ALIVE_AT_TIMELINE_END",
			"Historical baseline verifier run."
		)
		var incident_report: Dictionary = AfterActionReport.generate(incident_run, incident_profile)
		var recorded_outcome: Dictionary = incident_report.get("historical_baseline", {}).get("outcome", {})
		_check(
			recorded_outcome.get("status", "") == expected_incident_outcomes[actor_id],
			"AAR records %s's sourced 1986 incident outcome" % actor_id
		)
		_check(
			str(recorded_outcome.get("source_reference", "")).contains("June 5, 1986"),
			"AAR cites the 1986 FBI report for %s's incident outcome" % actor_id
		)
		if expected_incident_outcomes[actor_id] != "KILLED":
			var death_run: TacticalRunState = TacticalRunState.new()
			death_run.begin(incident_profile)
			death_run.finish(
				TacticalRunState.RunOutcome.INCAPACITATED,
				TacticalRunState.ObjectiveStatus.FAILED,
				"KILLED",
				"Selected actor killed."
			)
			var death_report: Dictionary = AfterActionReport.generate(death_run, incident_profile)
			_check(
				death_report.get("comparison", {}).get("status", "") == "DIVERGED",
				"AAR identifies %s's death as diverging from the documented survivor outcome" % actor_id
			)

	var platt_profile: ActorProfile = ActorProfileRegistry.get_profile("michael_platt")
	var matched_run: TacticalRunState = TacticalRunState.new()
	_check(matched_run.begin(platt_profile), "AAR test run accepts a valid role objective")
	matched_run.finish(
		TacticalRunState.RunOutcome.INCAPACITATED,
		TacticalRunState.ObjectiveStatus.FAILED,
		"KILLED",
		"Selected actor killed."
	)
	var matched_report: Dictionary = AfterActionReport.generate(matched_run, platt_profile)
	_check(matched_report.get("valid", false), "completed tactical run generates AAR data")
	_check(
		matched_report.get("historical_baseline", {}).get("outcome", {}).get("status", "") == "KILLED",
		"AAR records Platt's sourced historical incident outcome"
	)
	_check(matched_report.get("comparison", {}).get("status", "") == "MATCHED", "AAR identifies a matching historical fate")

	var diverged_run: TacticalRunState = TacticalRunState.new()
	diverged_run.begin(platt_profile)
	diverged_run.finish(
		TacticalRunState.RunOutcome.OBJECTIVE_MET,
		TacticalRunState.ObjectiveStatus.SUCCEEDED,
		"ALIVE_AT_OBJECTIVE",
		"Selected actor reached the Buick marker."
	)
	var divergence_log: Array[Dictionary] = [{
		"event_id": "phase_4_final_rounds",
		"event_description": "Mireles fires six revolver rounds into the Buick.",
		"timestamp": 300.0,
		"result": "SKIPPED",
		"detail": "The historical event could not be applied to the player-controlled actor.",
	}]
	var diverged_report: Dictionary = AfterActionReport.generate(
		diverged_run,
		platt_profile,
		null,
		divergence_log
	)
	_check(diverged_report.get("comparison", {}).get("status", "") == "DIVERGED", "AAR identifies a changed historical fate")
	_check(
		diverged_report.get("comparison", {}).get("objective", {}).get("status", "") == "MATCHED",
		"AAR separates a matched Buick-entry objective from later fate divergence"
	)
	_check(
		diverged_report.get("key_divergences", []).size() == 1,
		"AAR includes recorded historical divergence details"
	)
	_check(
		diverged_report.get("key_divergences", [])[0].get("event_description", "") == "Mireles fires six revolver rounds into the Buick.",
		"AAR carries the historical event description into divergence details"
	)

	var non_divergent_log: Array[Dictionary] = [{
		"event_id": "phase_4_final_rounds",
		"timestamp": 300.0,
		"result": "CONTEXT",
		"detail": "Historical outcome retained as context only.",
	}]
	var hanlon_profile: ActorProfile = ActorProfileRegistry.get_profile("john_hanlon")
	var hanlon_run: TacticalRunState = TacticalRunState.new()
	hanlon_run.begin(hanlon_profile)
	hanlon_run.finish(
		TacticalRunState.RunOutcome.TIMELINE_ENDED,
		TacticalRunState.ObjectiveStatus.FAILED,
		"ALIVE_AT_TIMELINE_END",
		"Historical scenario completed."
	)
	var non_divergent_report: Dictionary = AfterActionReport.generate(
		hanlon_run,
		hanlon_profile,
		null,
		non_divergent_log
	)
	_check(
		non_divergent_report.get("comparison", {}).get("status", "") != "DIVERGED",
		"AAR ignores non-divergence beat log entries"
	)
	_check(
		non_divergent_report.get("historical_baseline", {}).get("outcome", {}).get("status", "") == "SERIOUSLY_WOUNDED",
		"AAR records Hanlon's serious wound without implying his later fate is unknown"
	)

	var dove_profile: ActorProfile = ActorProfileRegistry.get_profile("jerry_dove")
	var dove_run: TacticalRunState = TacticalRunState.new()
	dove_run.begin(dove_profile)
	dove_run.finish(
		TacticalRunState.RunOutcome.INCAPACITATED,
		TacticalRunState.ObjectiveStatus.FAILED,
		"KILLED",
		"Selected actor killed."
	)
	var dove_report: Dictionary = AfterActionReport.generate(dove_run, dove_profile)
	_check(
		dove_report.get("historical_baseline", {}).get("outcome", {}).get("status", "") == "KILLED",
		"AAR matches Dove against the shared Grogan and Dove death annotation"
	)


func _test_tactical_timeout() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_check(showcase.start(mission_root, [platt, grogan, dove], platt), "timeout test tactical mission starts")
	showcase.set_process(false)
	showcase.tactical_run.timeout_seconds = 0.01
	showcase._process(0.02)
	_check(showcase.tactical_run.is_ended, "timeout finalizes the tactical run")
	_check(showcase.after_action_report.get("valid", false), "timeout generates a valid AAR")
	_check(
		showcase.after_action_report.get("player_outcome", {}).get("result", "") == "TIMEOUT",
		"AAR records timeout as the player outcome"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_fbi_neutralize_objective() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [selected, platt, matix]
	_check(showcase.start(mission_root, actors, selected), "FBI neutralize objective mission starts")
	showcase.set_process(false)
	platt.set_actor_state(Actor.ActorState.DEAD)
	showcase._check_objective_progress()
	_check(not showcase.tactical_run.is_ended, "FBI objective does not complete while one subject remains alive")
	matix.set_actor_state(Actor.ActorState.DEAD)
	showcase._check_objective_progress()
	_check(showcase.tactical_run.is_ended, "FBI objective completes when both subjects are neutralized")
	_check(
		showcase.tactical_run.outcome == TacticalRunState.RunOutcome.OBJECTIVE_MET,
		"FBI objective records success without requiring escape movement"
	)
	_check(
		showcase.after_action_report.get("objective", {}).get("status", "") == "SUCCEEDED",
		"FBI objective AAR records success"
	)
	_check(
		showcase._objective_targets.size() == 2 and showcase._ai_controllers.is_empty(),
		"FBI objective tracks neutralization targets without enabling continuous AI"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_historical_fbi_neutralize_objective() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [selected, platt, matix]
	_check(showcase.start(mission_root, actors, selected, true), "historical FBI neutralize mission starts")
	showcase.set_process(false)
	platt.set_actor_state(Actor.ActorState.INCAPACITATED)
	matix.set_actor_state(Actor.ActorState.INCAPACITATED)
	showcase._check_objective_progress()
	_check(showcase.tactical_run.is_ended, "historical FBI scenario finalizes when both subjects are neutralized")
	_check(
		showcase.tactical_run.outcome == TacticalRunState.RunOutcome.OBJECTIVE_MET,
		"historical FBI objective accepts incapacitated subjects as neutralized"
	)
	_check(
		showcase.after_action_report.get("objective", {}).get("status", "") == "SUCCEEDED",
		"historical FBI objective AAR records success"
	)
	_check(
		not showcase._historical_director.is_running,
		"successful historical runs stop the scenario director"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_historical_zero_hit_fire_does_not_complete_objective() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gilbert_orrantia", Vector3(1000.0, 0.0, 50.0), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(1000.0, 0.0, 0.0), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3.ZERO, mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(5.0, 0.0, 0.0), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [selected, mireles, platt, matix]
	_check(showcase.start(mission_root, actors, selected, true), "zero-hit historical neutralize mission starts")
	showcase.set_process(false)
	mireles.current_weapon = mireles.profile.backup_weapon
	mireles.current_ammo = mireles.current_weapon.magazine_size
	var final_round_event: TimelineEvent = null
	for event: TimelineEvent in showcase._historical_director.timeline.events:
		if event.event_id == "phase_4_final_rounds":
			final_round_event = event
			break
	_check(final_round_event != null, "historical final revolver event is available for the zero-hit check")
	if final_round_event != null:
		showcase._historical_director._resolve_fire_beat(final_round_event)
	var final_fire_beat: Dictionary = {}
	for beat: Dictionary in showcase._historical_director.beat_log:
		if beat.get("event_id", "") == "phase_4_final_rounds":
			final_fire_beat = beat
			break
	_check(
		final_fire_beat.get("result", "") == "MODELED FIRE"
			and str(final_fire_beat.get("detail", "")).contains("0 landed"),
		"final modeled fire resolves six rounds with zero hits at out-of-range targets"
	)
	_check(
		not showcase._is_neutralized(platt) and not showcase._is_neutralized(matix),
		"zero-hit fire leaves both historical subjects standing"
	)
	var objective_met_after_zero_hits: bool = showcase._is_selected_objective_met()
	print("VERIFY: ZERO-HIT OBSERVATION - result=%s; detail=%s; PlattDown=%s; MatixDown=%s; ObjectiveMet=%s" % [
		str(final_fire_beat.get("result", "MISSING")),
		str(final_fire_beat.get("detail", "MISSING")),
		str(showcase._is_neutralized(platt)),
		str(showcase._is_neutralized(matix)),
		str(objective_met_after_zero_hits),
	])
	_check(
		not objective_met_after_zero_hits,
		"historical neutralize verdict remains false when zero-hit fire leaves subjects standing"
	)
	showcase._on_historical_scenario_completed()
	## An unresolved encounter no longer finalizes at the record's endpoint.
	##
	## The zero-hit run leaves both subjects standing, so the encounter is
	## still live when the timeline ends. The run continues under
	## counterfactual rules instead of being cut off at the record's clock.
	_check(
		not showcase.tactical_run.is_ended,
		"zero-hit historical endpoint keeps the divergent run alive"
	)
	_check(
		showcase.post_record_phase,
		"zero-hit historical endpoint enters the post-record phase"
	)
	_check(
		showcase.tactical_run.objective_status == TacticalRunState.ObjectiveStatus.IN_PROGRESS,
		"zero-hit historical endpoint leaves the neutralize objective in progress"
	)
	_check(
		showcase.after_action_report.is_empty(),
		"zero-hit historical endpoint does not generate an AAR for an unfinished run"
	)
	_check(
		not showcase._historical_director.is_running,
		"zero-hit post-record phase stops the exhausted scenario director"
	)
	## The run must still be able to reach a terminal result. Neutralizing both
	## subjects after the record's endpoint completes the objective.
	platt.set_actor_state(Actor.ActorState.INCAPACITATED)
	matix.set_actor_state(Actor.ActorState.INCAPACITATED)
	showcase._check_objective_progress()
	_check(
		showcase.tactical_run.is_ended,
		"post-record run finalizes once the encounter resolves"
	)
	_check(
		showcase.tactical_run.outcome == TacticalRunState.RunOutcome.OBJECTIVE_MET,
		"post-record neutralize completion records an objective-met outcome"
	)
	_check(
		showcase.after_action_report.get("objective", {}).get("status", "") == "SUCCEEDED",
		"post-record AAR records the succeeded objective"
	)
	mission_root.queue_free()
	await get_tree().process_frame


## A resolved encounter must still finalize at the record's endpoint.
##
## The post-record gate exists to keep an UNRESOLVED divergent run alive. It
## must not defer a run whose outcome is already decided, or the documented
## endpoint would stop finalizing anything and every idle historical run would
## hang until its timeout.
func _test_resolved_endpoint_still_finalizes() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gilbert_orrantia", Vector3(1000.0, 0.0, 50.0), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3.ZERO, mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(5.0, 0.0, 0.0), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [selected, platt, matix]
	_check(showcase.start(mission_root, actors, selected, true), "resolved-endpoint mission starts")
	showcase.set_process(false)
	platt.set_actor_state(Actor.ActorState.DEAD)
	matix.set_actor_state(Actor.ActorState.DEAD)
	showcase._on_historical_scenario_completed()
	_check(
		showcase.tactical_run.is_ended,
		"resolved historical endpoint still finalizes the run"
	)
	_check(
		not showcase.post_record_phase,
		"resolved historical endpoint does not enter the post-record phase"
	)
	_check(
		showcase.tactical_run.outcome == TacticalRunState.RunOutcome.OBJECTIVE_MET,
		"resolved historical endpoint records the objective-met outcome"
	)
	_check(
		showcase.after_action_report.get("valid", false),
		"resolved historical endpoint generates a valid AAR"
	)
	mission_root.queue_free()
	await get_tree().process_frame


## The post-record phase must keep non-player simulation running.
##
## The director marks every non-player actor `simulation_clock_controlled` and
## advances them from the timeline clock. Once the director is stopped at the
## endpoint, nothing would advance them and the divergent run would freeze its
## cast in place. A bleed timer that runs down is the observable proof that the
## run took over that responsibility.
func _test_post_record_phase_advances_non_player_actors() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gilbert_orrantia", Vector3(1000.0, 0.0, 50.0), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3.ZERO, mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(5.0, 0.0, 0.0), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [selected, platt, matix]
	_check(showcase.start(mission_root, actors, selected, true), "post-record advance mission starts")
	showcase.set_process(false)
	## Both subjects remain standing, so the endpoint leaves the run unresolved.
	showcase._on_historical_scenario_completed()
	_check(showcase.post_record_phase, "post-record advance test enters the post-record phase")
	## A wounded non-player actor with a bleed timer must keep bleeding.
	platt.set_actor_state(Actor.ActorState.WOUNDED)
	platt.bleed_timer = 5.0
	var bleed_before: float = platt.bleed_timer
	showcase._advance_post_record_actors(1.0)
	_check(
		platt.bleed_timer < bleed_before,
		"post-record phase advances a non-player bleed timer"
	)
	_check(
		is_equal_approx(platt.bleed_timer, bleed_before - 1.0),
		"post-record bleed advance uses the real-time delta"
	)
	## The selected actor must not be double-stepped: its own `_process` owns it.
	selected.set_actor_state(Actor.ActorState.WOUNDED)
	selected.bleed_timer = 5.0
	var selected_bleed_before: float = selected.bleed_timer
	showcase._advance_post_record_actors(1.0)
	_check(
		is_equal_approx(selected.bleed_timer, selected_bleed_before),
		"post-record phase does not advance the player-controlled actor"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_selected_actor_incapacitation() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_check(showcase.start(mission_root, [selected, platt, matix], selected), "incapacitation test mission starts")
	selected.set_actor_state(Actor.ActorState.INCAPACITATED)
	showcase._process(0.0)
	_check(showcase.tactical_run.is_ended, "incapacitation ends the tactical run")
	_check(
		showcase.tactical_run.outcome == TacticalRunState.RunOutcome.INCAPACITATED,
		"incapacitation records the terminal tactical outcome"
	)
	_check(
		showcase.tactical_run.actor_fate == "INCAPACITATED",
		"incapacitation is not reported as survival"
	)
	_check(
		showcase.after_action_report.get("objective", {}).get("status", "") == "FAILED",
		"incapacitated actor cannot meet the survive objective"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_companion_platt_traversal() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	_create_subject_vehicle(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove, manauzzi]
	_check(showcase.start(mission_root, actors, grogan), "non-Platt tactical mission starts")
	var subject_vehicle: Node3D = mission_root.find_child(CrashRoster.VEHICLE_SUBJECT, true, false) as Node3D
	_check(matix.global_position.is_equal_approx(subject_vehicle.to_global(TacticalShowcase.DRIVER_SEAT_LOCAL_POSITION)), "Matix starts in the modeled driver seat")
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.ENGAGE, "non-Platt player retains the combat objective")
	_check(showcase.companion_phase == TacticalShowcase.CompanionPhase.SUPPRESSION, "Platt companion begins with the vehicle suppression phase")
	_check(not showcase._opponents.has(matix), "Matix remains a non-combat participant in the driver seat")
	await get_tree().create_timer(TacticalShowcase.COMPANION_TRAVERSAL_DURATION_SECONDS + 0.15).timeout
	_check(showcase.companion_phase == TacticalShowcase.CompanionPhase.COMPLETE, "Platt companion completes the blocked-door escape route autonomously")
	_check(showcase._opponents.has(platt), "Platt becomes the opposing combatant after his companion traversal")
	_check(not showcase._opponents.has(grogan), "selected FBI actor remains excluded from opponents after traversal")
	_check(platt.global_position.distance_to(TacticalShowcase.COVER_POSITION) <= 0.2, "Platt companion reaches the modeled Cutlass fender cover position")
	_check(showcase.get_log_text().contains("DRIVER DOOR PINNED [CORROBORATED]"), "corroborated pinned driver door feedback appears in the tactical log")
	_check(showcase._door_blocked_marker != null and showcase._door_blocked_marker.text.contains("DRIVER DOOR PINNED [CORROBORATED]"), "corroborated pinned driver door marker exists in the scene")
	var suppression_index: int = _find_log_index(showcase.intervention_log, "SUPPRESSION:")
	var blocked_door_index: int = _find_log_index(showcase.intervention_log, "BLOCKED DOOR:")
	var window_exit_index: int = _find_log_index(showcase.intervention_log, "COMPANION WINDOW EXIT:")
	_check(suppression_index >= 0 and blocked_door_index > suppression_index and window_exit_index > blocked_door_index, "Platt suppresses from the vehicle before the blocked door and window exit")

	var first_log: String = showcase.get_log_text(20)
	showcase.start(mission_root, actors, grogan)
	await get_tree().create_timer(TacticalShowcase.COMPANION_TRAVERSAL_DURATION_SECONDS + 0.15).timeout
	var second_log: String = showcase.get_log_text(20)
	_check(first_log == second_log, "deterministic restart reproduces the companion route and log")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_authored_reaction_registration_contract() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	_create_subject_vehicle(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove, manauzzi]
	_check(showcase.start(mission_root, actors, grogan), "authored reaction registration test starts the tactical mission")
	var reaction: Dictionary = showcase._historical_director.get_active_authored_reaction(platt)
	_check(
		showcase._historical_director.has_active_authored_reaction(platt, TacticalShowcase.COMPANION_ROUTE_ID),
		"Platt's authored traversal becomes active only with a registered reaction"
	)
	_check(reaction.get("actor", null) == platt, "authored reaction registration retains its actor")
	var cancel_handle: Callable = reaction.get("cancel_handle", Callable())
	_check(
		cancel_handle.is_valid(),
		"authored reaction registration retains a valid cancel handle"
	)
	var source_metadata: Dictionary = reaction.get("source_metadata", {}) as Dictionary
	_check(
		source_metadata.get("execution_path", "") == "non_historical_tactical",
		"authored reaction registration retains source provenance"
	)
	_check(showcase.companion_phase == TacticalShowcase.CompanionPhase.SUPPRESSION, "companion route starts after registration succeeds")
	showcase._cancel_companion_traversal()
	mission_root.queue_free()
	await get_tree().process_frame


func _test_authored_reaction_supersession() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var actor: Actor = _create_actor("michael_platt", Vector3.ZERO, mission_root)
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	var actors: Array[Actor] = [actor]
	_check(director.start(actors, actor), "reaction supersession test starts its director")
	director.historical_time = 95.0
	_reaction_cancel_count = 0
	var first_started: bool = director.start_authored_reaction(
		"first_route",
		"Initial authored route.",
		actor,
		Callable(self, "_count_reaction_cancel"),
		{"kind": "test"},
		Callable(self, "_start_test_reaction")
	)
	var replacement_started: bool = director.start_authored_reaction(
		"replacement_route",
		"Replacement authored route.",
		actor,
		Callable(self, "_count_reaction_cancel"),
		{"kind": "test"},
		Callable(self, "_start_test_reaction")
	)
	_check(first_started and replacement_started, "replacement route starts after superseding the first")
	_check(_reaction_cancel_count == 1, "superseded route invokes its cancel handle once")
	_check(
		director.has_active_authored_reaction(actor, "replacement_route"),
		"replacement route remains the actor's active reaction"
	)
	_check(director.beat_log.size() == 1, "supersession writes one reaction-log entry")
	if not director.beat_log.is_empty():
		var supersession: Dictionary = director.beat_log[0]
		_check(supersession.get("result", "") == "SUPERSEDED", "supersession has its own result type")
		_check(
			is_equal_approx(float(supersession.get("timestamp", -1.0)), 95.0),
			"supersession records historical timeline time"
		)
		_check(
			supersession.get("superseded_by_event_id", "") == "replacement_route",
			"supersession identifies the replacement event"
		)
	_check(director.divergence_count == 0, "supersession does not increment historical divergences")
	_check(
		AfterActionReport._key_divergences(director.beat_log).is_empty(),
		"AAR excludes superseded reactions from key divergences"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _count_reaction_cancel() -> void:
	_reaction_cancel_count += 1


func _start_test_reaction() -> bool:
	return true


func _test_companion_terminal_interruption(terminal_state: Actor.ActorState, label: String) -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	_create_subject_vehicle(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove, manauzzi]
	_check(showcase.start(mission_root, actors, grogan), "%s interruption test starts the tactical mission" % label)
	var deadline_msec: int = Time.get_ticks_msec() + 9000
	while showcase.companion_phase != TacticalShowcase.CompanionPhase.HOOD_VAULT \
			and showcase.companion_phase != TacticalShowcase.CompanionPhase.COVER \
			and showcase.companion_phase not in [TacticalShowcase.CompanionPhase.COMPLETE, TacticalShowcase.CompanionPhase.INTERRUPTED] \
			and Time.get_ticks_msec() < deadline_msec:
		await get_tree().process_frame
	_check(
		showcase.companion_phase in [TacticalShowcase.CompanionPhase.HOOD_VAULT, TacticalShowcase.CompanionPhase.COVER],
		"Platt reaches the hood vault before %s" % label
	)
	var position_at_interruption: Vector3 = platt.global_position
	platt.set_actor_state(terminal_state)
	_check(showcase.companion_phase == TacticalShowcase.CompanionPhase.INTERRUPTED, "terminal %s marks Platt's companion route interrupted" % label)
	await get_tree().create_timer(1.7).timeout
	_check(platt.global_position.is_equal_approx(position_at_interruption), "terminal %s cancels Platt's active Tween movement" % label)
	_check(not showcase.intervention_log.any(func(entry: String) -> bool: return entry.contains("COMPANION COVER:")), "terminal %s does not log traversal completion" % label)
	_check(not showcase._opponents.has(platt), "terminal %s does not activate Platt as a combatant after the cancelled route" % label)
	showcase._finish_companion_traversal(platt)
	_check(showcase.companion_phase == TacticalShowcase.CompanionPhase.INTERRUPTED, "terminal %s completion callback cannot overwrite the interrupted route" % label)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_player_interruption_reaches_report() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	_create_subject_vehicle(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove, manauzzi]
	var notifications: Array[Dictionary] = []
	showcase.historical_divergence_detected.connect(func(timestamp: float, title: String, detail: String) -> void:
		notifications.append({"timestamp": timestamp, "title": title, "detail": detail})
	)
	_check(showcase.start(mission_root, actors, grogan), "player interruption test starts the tactical mission")
	await get_tree().create_timer(0.15).timeout
	var interruption_timestamp: float = showcase.tactical_run.elapsed_seconds
	var interruption_historical_time: float = showcase._historical_director.historical_time
	showcase._apply_player_damage(platt, 1000.0, "torso")
	_check(platt.current_state == Actor.ActorState.DEAD, "player-caused interruption makes Platt terminal")
	_check(not notifications.is_empty(), "player-caused interruption emits the live divergence notification")
	var interruption_found: bool = false
	for beat: Dictionary in showcase._historical_director.beat_log:
		if str(beat.get("event_id", "")) != TacticalShowcase.COMPANION_ROUTE_ID:
			continue
		interruption_found = str(beat.get("result", "")) == "DIVERGED" \
			and bool(beat.get("interruption", false)) \
			and str(beat.get("actor_id", "")) == "michael_platt" \
			and str(beat.get("cause", "")).contains("player gunfire") \
			and is_equal_approx(float(beat.get("timestamp", -1.0)), interruption_historical_time) \
			and is_equal_approx(float(beat.get("simulation_timestamp_seconds", -1.0)), interruption_timestamp)
		break
	_check(interruption_found, "director log records route, actor, cause, result, and simulation timestamp")
	if not notifications.is_empty():
		_check(notifications[0].get("title", "") == TacticalShowcase.COMPANION_ROUTE_DESCRIPTION, "live divergence notification identifies the interrupted route")
	var later_beat: TimelineEvent = TimelineEvent.new()
	later_beat.event_id = "phase_later_platt_action"
	later_beat.actor_id = "michael_platt"
	later_beat.description = "Platt performs a later authored action."
	showcase._historical_director._emit_beats(later_beat, "SKIPPED", "The later action is blocked by Platt's terminal state.")
	var later_log_entry: Dictionary = showcase._historical_director.beat_log[-1]
	_check(
		str(later_log_entry.get("interrupted_by_event_id", "")) == TacticalShowcase.COMPANION_ROUTE_ID,
		"director links later skipped beats to their originating interruption"
	)
	showcase._finalize_tactical_run(
		TacticalRunState.RunOutcome.TIMEOUT,
		false,
		"Interruption report test completed."
	)
	var key_divergences: Array = showcase.after_action_report.get("key_divergences", []) as Array
	_check(key_divergences.size() == 1, "AAR reports the interruption once instead of double-counting its later skipped beat")
	if not key_divergences.is_empty():
		_check(key_divergences[0].get("event_id", "") == TacticalShowcase.COMPANION_ROUTE_ID, "AAR surfaces the interrupted companion route")
		_check(
			is_equal_approx(float(key_divergences[0].get("historical_timestamp_seconds", -1.0)), interruption_historical_time),
			"AAR preserves the interruption's historical timeline timestamp"
		)
		_check(str(key_divergences[0].get("detail", "")).contains("phase_later_platt_action"), "AAR links the later skipped beat to the interruption")
		_check(
			is_equal_approx(float(key_divergences[0].get("simulation_timestamp_seconds", -1.0)), interruption_timestamp),
			"AAR preserves the interruption simulation timestamp"
		)
	showcase._cancel_companion_traversal()
	mission_root.queue_free()
	await get_tree().process_frame


func _test_faction_opponents() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove, manauzzi]
	_check(showcase.start(mission_root, actors, grogan), "FBI tactical mission starts")
	_check(showcase.target_actor == platt, "FBI tactical mission targets Platt rather than wounded Matix")
	_check(not showcase._opponents.has(grogan), "selected FBI actor is not added as its own opponent")
	_check(not showcase._ai_controllers.any(func(controller: TacticalAIController) -> bool: return controller.actor == grogan), "selected FBI actor does not receive an AI controller")
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.ENGAGE, "FBI tactical mission keeps combat objective")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_ai_respects_cover() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var shooter: Actor = _create_actor("benjamin_grogan", Vector3(0.0, 0.0, -4.0), mission_root)
	var target: Actor = _create_actor("michael_platt", Vector3(0.0, 0.0, -24.0), mission_root)
	shooter.ensure_agent_collider()
	target.ensure_agent_collider()
	target.current_health = 100000.0
	var blocker: StaticBody3D = StaticBody3D.new()
	blocker.name = "CoverTestBarrier"
	blocker.collision_layer = 1
	blocker.collision_mask = 0
	blocker.position = Vector3(0.0, 1.2, -8.0)
	var blocker_shape: CollisionShape3D = CollisionShape3D.new()
	var blocker_box: BoxShape3D = BoxShape3D.new()
	blocker_box.size = Vector3(3.0, 2.4, 0.4)
	blocker_shape.shape = blocker_box
	blocker.add_child(blocker_shape)
	mission_root.add_child(blocker)
	var controller: TacticalAIController = TacticalAIController.new()
	controller.configure(shooter, target, 1986)
	await get_tree().physics_frame
	for _step: int in range(120):
		controller.tick(0.1)
	_check(controller.shots_fired > 0, "AI keeps firing while the target is behind cover")
	_check(controller.hits_landed == 0, "AI does not score hits through a solid barrier")
	_check(controller.rounds_blocked > 0, "AI rounds land on the cover instead of the target")
	blocker.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame
	var shots_before_clear_fire: int = controller.shots_fired
	for _step: int in range(120):
		controller.tick(0.1)
	_check(controller.shots_fired > shots_before_clear_fire, "AI fires once the line of sight is clear")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_ai_sighting_updates_after_cover_transition() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var shooter: Actor = _create_actor("benjamin_grogan", Vector3(0.0, 0.0, -4.0), mission_root)
	var target: Actor = _create_actor("michael_platt", Vector3(0.0, 0.0, -1.0), mission_root)
	shooter.ensure_agent_collider()
	target.ensure_agent_collider()
	var blocker: StaticBody3D = StaticBody3D.new()
	blocker.name = "SightTransitionBarrier"
	blocker.collision_layer = 1
	blocker.collision_mask = 0
	blocker.position = Vector3(0.0, 1.2, -8.0)
	var blocker_shape: CollisionShape3D = CollisionShape3D.new()
	var blocker_box: BoxShape3D = BoxShape3D.new()
	blocker_box.size = Vector3(3.0, 2.4, 0.4)
	blocker_shape.shape = blocker_box
	blocker.add_child(blocker_shape)
	mission_root.add_child(blocker)
	var controller: TacticalAIController = TacticalAIController.new()
	controller.configure(shooter, target, 1986)
	target.current_health = 100000.0
	await get_tree().physics_frame
	controller.tick(0.1)
	_check(controller._has_sighting, "AI acquires a clear target after configuration")
	var clear_position: Vector3 = Vector3(4.0, 0.0, -1.0)
	target.global_position = clear_position
	controller.tick(3.0)
	_check(controller._last_known_target_position.distance_to(controller._target_torso_position()) <= 0.01, "AI updates its aim after the target moves in clear view")
	target.global_position = Vector3(0.0, 0.0, -24.0)
	controller.tick(3.0)
	_check(not controller._has_sighting, "AI loses sighting when the target enters cover")
	target.global_position = clear_position
	controller.tick(3.0)
	_check(controller._has_sighting, "AI reacquires the target when it leaves cover")
	_check(controller._last_known_target_position.distance_to(controller._target_torso_position()) <= 0.01, "AI updates its aim after the target leaves cover")
	mission_root.queue_free()
	await get_tree().process_frame


## Proves the suppressive-fire model: the AI lays down heavy volume while the
## target is behind cover, and its hit rate stays low because the misses are
## geometric spread rather than a per-shot coin flip.
func _test_suppressive_fire_volume() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var shooter: Actor = _create_actor("benjamin_grogan", Vector3(0.0, 0.0, -4.0), mission_root)
	var target: Actor = _create_actor("michael_platt", Vector3(0.0, 0.0, -26.0), mission_root)
	shooter.ensure_agent_collider()
	target.ensure_agent_collider()
	target.current_health = 100000.0
	_equip_spraying_weapon(shooter)
	var blocker: StaticBody3D = StaticBody3D.new()
	blocker.name = "VolumeTestBarrier"
	blocker.collision_layer = 1
	blocker.collision_mask = 0
	blocker.position = Vector3(0.0, 1.2, -14.0)
	var blocker_shape: CollisionShape3D = CollisionShape3D.new()
	var blocker_box: BoxShape3D = BoxShape3D.new()
	blocker_box.size = Vector3(4.0, 2.4, 0.4)
	blocker_shape.shape = blocker_box
	blocker.add_child(blocker_shape)
	mission_root.add_child(blocker)
	await get_tree().physics_frame

	var covered_controller: TacticalAIController = TacticalAIController.new()
	covered_controller.configure(shooter, target, 1986)
	for _step: int in range(300):
		covered_controller.tick(0.1)
	_check(
		covered_controller.shots_fired >= 20,
		"AI fires heavy volume at a target behind cover (%d rounds)" % covered_controller.shots_fired
	)
	_check(
		covered_controller.hits_landed == 0,
		"suppressive rounds at cover do not land on the target"
	)
	_check(
		covered_controller.rounds_blocked >= 10,
		"suppressive rounds strike the cover (%d rounds)" % covered_controller.rounds_blocked
	)

	blocker.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame
	var clear_controller: TacticalAIController = TacticalAIController.new()
	clear_controller.configure(shooter, target, 1986)
	for _step: int in range(300):
		clear_controller.tick(0.1)
	_check(
		clear_controller.shots_fired >= 20,
		"AI fires heavy volume with a clear line of sight (%d rounds)" % clear_controller.shots_fired
	)
	var hit_ratio: float = float(clear_controller.hits_landed) / float(maxi(clear_controller.shots_fired, 1))
	_check(
		hit_ratio <= 0.25,
		"spread keeps the AI hit rate low (%d hits on %d rounds)" % [
			clear_controller.hits_landed, clear_controller.shots_fired
		]
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _test_opening_burst_counters() -> void:
	_check(TacticalShowcase.FIRST_SUPPRESSION_BURST_COUNT == 8, "opening suppression uses an eight-round first burst")
	_check(TacticalShowcase.SECOND_SUPPRESSION_BURST_COUNT == 6, "opening suppression follows with six rounds")
	_check(is_equal_approx(TacticalShowcase.INTER_BURST_PAUSE_SECONDS, 2.5), "opening suppression pauses between bursts")
	_check(is_equal_approx(TacticalShowcase.WINDOW_EXIT_DURATION_SECONDS, 2.8), "Platt's window exit animation lasts 2.8 seconds")
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	showcase.start(mission_root, [platt, matix, grogan, dove], platt)
	_check(showcase.request_window_exit(), "opening burst starts for counter verification")
	await get_tree().create_timer(TacticalShowcase.FIRST_SUPPRESSION_BURST_DURATION_SECONDS + 0.15).timeout
	_check(
		showcase.player_shots_fired == TacticalShowcase.FIRST_SUPPRESSION_BURST_COUNT,
		"player fires the first burst before the pause"
	)
	await get_tree().create_timer(TacticalShowcase.INTER_BURST_PAUSE_SECONDS - 0.5).timeout
	_check(
		showcase.player_shots_fired == TacticalShowcase.FIRST_SUPPRESSION_BURST_COUNT,
		"player holds fire during the modeled inter-burst pause"
	)
	await get_tree().create_timer(1.0).timeout
	_check(showcase.player_shots_fired == TacticalShowcase.SUPPRESSION_ROUND_COUNT, "opening suppression counts player rounds")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_companion_burst_counters() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	showcase.start(mission_root, [platt, matix, grogan, dove], grogan)
	await get_tree().create_timer(TacticalShowcase.FIRST_SUPPRESSION_BURST_DURATION_SECONDS + 0.15).timeout
	_check(
		showcase._opponent_shots_total() == TacticalShowcase.FIRST_SUPPRESSION_BURST_COUNT,
		"companion fires the first burst before the pause"
	)
	await get_tree().create_timer(TacticalShowcase.INTER_BURST_PAUSE_SECONDS - 0.5).timeout
	_check(
		showcase._opponent_shots_total() == TacticalShowcase.FIRST_SUPPRESSION_BURST_COUNT,
		"companion holds fire during the modeled inter-burst pause"
	)
	await get_tree().create_timer(1.0).timeout
	_check(showcase._opponent_shots_total() == TacticalShowcase.SUPPRESSION_ROUND_COUNT, "companion suppression counts opponent rounds")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_spread_cone_bound() -> void:
	var actor: Actor = _create_actor("michael_platt", Vector3.ZERO)
	var weapon: WeaponData = actor.current_weapon.duplicate() as WeaponData
	weapon.spread_degrees = 6.0
	actor.current_weapon = weapon
	var runtime: WeaponRuntime = WeaponRuntime.new()
	runtime.configure(actor, 1986)
	var aim: Vector3 = Vector3.FORWARD
	var maximum_angle: float = 0.0
	for _index: int in range(500):
		var spread: Vector3 = runtime.apply_spread(aim)
		maximum_angle = maxf(maximum_angle, rad_to_deg(acos(clampf(aim.dot(spread), -1.0, 1.0))))
	_check(maximum_angle <= 6.0 + 0.001, "weapon spread stays inside the stated cone (%.3f deg)" % maximum_angle)


## Gives the shooter a high-dispersion weapon so the modeled cone, not the
## aim point, decides whether a round connects.
func _equip_spraying_weapon(actor: Actor) -> void:
	var weapon: WeaponData = actor.current_weapon.duplicate() as WeaponData
	weapon.spread_degrees = 6.0
	weapon.damage_base = 5.0
	weapon.rounds_per_minute = 600.0
	weapon.magazine_size = 15
	weapon.reload_time_seconds = 1.8
	actor.current_weapon = weapon
	actor.current_ammo = weapon.magazine_size


func _test_traversal_cancellation_and_failure() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove]
	var controller: FirstPersonController = FirstPersonController.new()
	mission_root.add_child(controller)
	var camera: Camera3D = Camera3D.new()
	mission_root.add_child(camera)
	controller.configure(platt, camera, Actor.STANDING_EYE_HEIGHT)
	showcase.start(mission_root, actors, platt)
	showcase.configure_player(controller)
	_check(showcase.request_window_exit(), "window exit starts")
	_check(controller.movement_locked, "traversal locks player movement")
	await get_tree().create_timer(TacticalShowcase.SUPPRESSION_SEQUENCE_DURATION_SECONDS + 0.1).timeout
	_check(showcase._weapon.ammo == showcase._weapon.weapon.magazine_size - TacticalShowcase.SUPPRESSION_ROUND_COUNT, "opening suppression shares the player magazine")
	_check(platt.current_ammo == showcase._weapon.ammo, "opening suppression updates the player actor ammo")
	showcase.clear_scene_objects()
	_check(not controller.movement_locked, "cancelling traversal clears player movement lock")
	controller.set_movement_locked(true)
	controller.set_active(true)
	_check(not controller.movement_locked, "reactivating controller clears a stale movement lock")

	showcase.start(mission_root, actors, platt)
	showcase.configure_player(controller)
	showcase.objective_phase = TacticalShowcase.ObjectivePhase.HOOD
	platt.global_position = TacticalShowcase.VAULT_START_POSITION
	_check(showcase.request_vault(), "hood vault starts")
	platt.set_actor_state(Actor.ActorState.DEAD)
	await get_tree().create_timer(0.1).timeout
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.FAILED, "death fails the tactical mission")
	await get_tree().create_timer(0.9).timeout
	_check(showcase.objective_phase == TacticalShowcase.ObjectivePhase.FAILED, "failed vault callback cannot overwrite failure state")
	_check(not controller.movement_locked, "failure clears player movement lock")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_reload_during_opening_burst() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var reload_test_weapon: WeaponData = platt.current_weapon.duplicate() as WeaponData
	reload_test_weapon.reload_time_seconds = 1.8
	platt.current_weapon = reload_test_weapon
	platt.current_ammo = reload_test_weapon.magazine_size
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove]
	showcase.start(mission_root, actors, platt)
	_check(showcase.request_window_exit(), "opening burst starts for reload verification")
	var camera: Camera3D = Camera3D.new()
	mission_root.add_child(camera)
	camera.global_position = platt.global_position + Vector3.UP * Actor.STANDING_EYE_HEIGHT
	showcase.fire(camera)
	_check(showcase._weapon.ammo == showcase._weapon.weapon.magazine_size - 1, "player shot uses the shared opening-burst magazine")
	showcase.reload()
	_check(showcase._weapon.is_reloading(), "player reload uses the shared opening-burst magazine")
	await get_tree().create_timer(1.0).timeout
	_check(showcase._weapon.ammo == showcase._weapon.weapon.magazine_size - 1, "suppression callbacks do not spend rounds during reload")
	await get_tree().create_timer(1.0).timeout
	_check(showcase._weapon.ammo == showcase._weapon.weapon.magazine_size, "reload refills the shared player magazine")
	await get_tree().create_timer(2.1).timeout
	_check(
		showcase._weapon.ammo == showcase._weapon.weapon.magazine_size - TacticalShowcase.SECOND_SUPPRESSION_BURST_COUNT,
		"second suppression burst resumes after reload completes"
	)
	_check(platt.current_ammo == showcase._weapon.ammo, "actor ammo tracks the shared reloaded magazine")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_real_controller_route() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	CrashBlockout.build(mission_root)
	var subject_vehicle: Node3D = _create_subject_vehicle(mission_root)
	subject_vehicle.name = CrashRoster.VEHICLE_SUBJECT
	var cutlass_spec: CrashVehicleSpec = CrashLayout.build_vehicle_specs()[CrashRoster.VEHICLE_PARKED_CUTLASS] as CrashVehicleSpec
	var cutlass: Node3D = CrashVehicleFactory.create_vehicle(
		cutlass_spec.length, cutlass_spec.width, cutlass_spec.body_color, cutlass_spec.roof_color,
		CrashVehicleFactory.DEFAULT_WHEEL_RADIUS, cutlass_spec.seats
	)
	cutlass.name = CrashRoster.VEHICLE_PARKED_CUTLASS
	cutlass.position = CrashGeometry.PARKED_CUTLASS_FINAL
	mission_root.add_child(cutlass)
	_create_vehicle_at(mission_root, CrashRoster.VEHICLE_MANAUZZI, CrashGeometry.MANAUZZI_FINAL)
	_create_vehicle_at(mission_root, CrashRoster.VEHICLE_HANLON_MIRELES, CrashGeometry.HANLON_FINAL)
	_create_vehicle_at(mission_root, CrashRoster.VEHICLE_GROGAN_DOVE, CrashGeometry.GROGAN_FINAL)
	_create_vehicle_at(mission_root, CrashRoster.VEHICLE_MCNEILL, CrashGeometry.MCNEILL_FINAL)
	_create_vehicle_at(mission_root, CrashRoster.VEHICLE_RISNER_ORRANTIA, CrashGeometry.RISNER_FINAL)
	for parked_position: Vector3 in CrashGeometry.PARKED_ROW:
		_create_vehicle_at(mission_root, CrashRoster.VEHICLE_PARKED_TRANSAM, parked_position)
	var platt: Actor = _create_actor("michael_platt", TacticalShowcase.WINDOW_EXIT_POSITION, mission_root)
	platt.ensure_agent_collider()
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var camera: Camera3D = Camera3D.new()
	mission_root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	mission_root.add_child(controller)
	controller.configure(platt, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	showcase.selected_actor = platt
	showcase.objective_phase = TacticalShowcase.ObjectivePhase.HOOD
	showcase.configure_player(controller)
	var manauzzi_east_edge: float = CrashGeometry.MANAUZZI_FINAL.x + CrashGeometry.VEHICLE_WIDTH * 0.5
	var passenger_to_window: float = (CrashGeometry.SUBJECT_PASSENGER_SEAT_POSITION.x - manauzzi_east_edge) \
		/ (CrashGeometry.SUBJECT_PASSENGER_SEAT_POSITION.x - CrashGeometry.SUBJECT_DRIVER_WINDOW_POSITION.x)
	var clearance_at_manauzzi_edge: float = lerpf(
		CrashGeometry.SUBJECT_PASSENGER_SEAT_POSITION.y,
		CrashGeometry.SUBJECT_DRIVER_WINDOW_POSITION.y,
		passenger_to_window
	)
	_check(clearance_at_manauzzi_edge > 1.59, "MODELED driver-side alternative clears Manauzzi's vehicle cabin")
	_check(CrashGeometry.VISUAL_CLEARANCE < 0.10, "blockout keeps the subject-passenger/Cutlass gap at its specified visual clearance")
	_check(is_equal_approx(
		CrashGeometry.PARKED_CUTLASS_FINAL.x - CrashGeometry.VEHICLE_WIDTH * 0.5
			- (CrashGeometry.SUBJECT_FINAL.x + CrashGeometry.VEHICLE_WIDTH * 0.5),
		CrashGeometry.VISUAL_CLEARANCE
	), "passenger-side clearance is the concrete 0.05 m subject/Cutlass gap")
	_check(TacticalShowcase.WINDOW_THROUGH_POSITION.y > CrashGeometry.CUTLASS_ROOF_TOP, "passenger-window route stays above the Cutlass roof while crossing the 0.05 m gap")
	_check(is_equal_approx(TacticalShowcase.WINDOW_CLEAR_POSITION.y, CrashGeometry.CUTLASS_ROOF_TOP), "modeled passenger exit lands at the Cutlass roof height")
	_check(is_equal_approx(TacticalShowcase.WINDOW_EXIT_POSITION.y, CrashGeometry.CUTLASS_ROOF_TOP), "modeled route stays on the Cutlass roof before the hood crossing")
	var start_position: Vector3 = platt.global_position
	var moved: bool = controller.move_actor(Vector3(0.0, 0.0, -0.25))
	_check(moved, "real first-person controller can move the player along the blockout")
	_check(platt.global_position.distance_to(start_position) > 0.0, "real controller movement changes the player position")
	platt.global_position = TacticalShowcase.VAULT_START_POSITION
	_check(showcase.request_vault(), "real route exercises the scripted Cutlass hood vault")
	await get_tree().create_timer(0.20).timeout
	_check(platt.global_position.y >= CrashGeometry.CUTLASS_ROOF_TOP, "tactical vault stays above the Cutlass roof while crossing it")
	await get_tree().create_timer(0.24).timeout
	var cutlass_rear_edge_z: float = CrashGeometry.PARKED_CUTLASS_FINAL.z - CrashGeometry.VEHICLE_LENGTH * 0.5
	_check(platt.global_position.z < cutlass_rear_edge_z, "tactical vault clears the Cutlass rear edge before descending")
	_check(controller.movement_locked, "tactical vault keeps movement locked through its roof crossing")
	await get_tree().create_timer(0.46).timeout
	_check(platt.global_position.distance_to(TacticalShowcase.VAULT_END_POSITION) <= 0.12, "scripted vault reaches the far side of the Cutlass hood")
	_check(not controller.movement_locked, "tactical vault unlocks movement after reaching the ground")
	var route_points: Array[Vector3] = [
		Vector3(19.5, 0.0, -28.4),
		Vector3(19.5, 0.0, -18.0),
		Vector3(2.0, 0.0, -15.8),
		Vector3(2.0, 0.0, -11.2),
		Vector3(-3.45, 0.0, -11.2),
		Vector3(-3.45, 0.0, -14.75),
	]
	var route_position: Vector3 = platt.global_position
	for route_index: int in range(route_points.size()):
		var route_point: Vector3 = route_points[route_index]
		var route_distance: float = route_point.distance_to(route_position)
		var route_direction: Vector3 = (route_point - route_position).normalized()
		var route_attempts: int = 0
		var route_blocked: bool = false
		while platt.global_position.distance_to(route_point) > 0.08 and route_attempts < 500:
			route_attempts += 1
			if not controller.move_actor(route_direction * minf(0.25, route_distance)):
				route_blocked = true
				break
			route_distance = route_point.distance_to(platt.global_position)
		route_position = platt.global_position
		_check(not route_blocked and platt.global_position.distance_to(route_point) <= 0.12, "real controller reaches forward escape stop %d" % (route_index + 1))
	_check(platt.global_position.distance_to(TacticalShowcase.ESCAPE_POSITION) <= 0.12, "real controller can walk the full vehicle escape route")
	controller.set_movement_locked(true)
	var blocked_position: Vector3 = platt.global_position
	_check(not controller.move_actor(Vector3(0.0, 0.0, -0.25)), "locked controller rejects movement")
	_check(platt.global_position.is_equal_approx(blocked_position), "locked controller leaves player position unchanged")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_historical_scenario_director() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var platt_starting_ammo: int = platt.current_ammo
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	## PLAYBACK-RATE CORRECTION, not a behaviour change.
	##
	## The director's default rate is now 1x, so historical seconds and real
	## seconds coincide. This test used to start at an explicit 6.0 and advance
	## fixed REAL deltas, which landed on historical 0.0 / 3.0 / 24.72 / 41.64 /
	## 41.706 / 64.086 -- the 13-round opening cadence's own boundaries from
	## `shot_offsets_seconds`. Starting at the shipped 1x default with those same
	## real deltas would land on historical 0.5 / 4.12 / 6.94 / 6.951 / 10.681
	## and stop long before the cadence finishes, so the HISTORICAL TARGET is
	## preserved instead: each advance below is the difference between the same
	## two historical marks, which at 1x is also the real delta.
	##
	## The expected shot counts are untouched. Only the rate and the deltas that
	## reach the same historical times changed.
	_check(director.start(actors, hanlon, null, 1.0), "historical scenario director starts from the source timeline")
	director.advance(0.0)
	_check(platt_starting_ammo - platt.current_ammo == 1, "opening fire starts with one shot at the relative anchor")
	_check(director.beat_log[0].get("result", "") == "FIRE SCHEDULED", "opening cadence is logged as modeled, not as historical shot timing")
	director.advance(3.0)
	_check(platt_starting_ammo - platt.current_ammo == 2, "opening shots use spaced beats rather than a same-tick burst")
	director.advance(21.72)
	_check(platt_starting_ammo - platt.current_ammo == 7, "first in-car string ends before the pause")
	director.advance(16.92)
	_check(platt_starting_ammo - platt.current_ammo == 7, "modeled pause holds fire between strings")
	director.advance(0.066)
	_check(platt_starting_ammo - platt.current_ammo == 8, "second string starts after a modeled pause")
	director.advance(22.38)
	_check(platt_starting_ammo - platt.current_ammo == 13, "all 13 reconstructed opening rounds resolve on the modeled cadence")
	var opening_fire_beat: Dictionary = {}
	for beat: Dictionary in director.beat_log:
		if beat.get("event_id", "") == "phase_1_opening_fire" and beat.get("result", "") == "MODELED FIRE":
			opening_fire_beat = beat
			break
	_check(not opening_fire_beat.is_empty(), "opening fire completion is labeled as modeled rather than factual")
	_check(
		is_equal_approx(float(opening_fire_beat.get("cadence_duration_seconds", -1.0)), 64.08),
		"opening fire log records the modeled cadence duration"
	)
	_check(
		is_equal_approx(manauzzi.current_health, manauzzi.profile.starting_health),
		"authored historical wound outcome does not apply a stochastic damage roll"
	)
	_check(manauzzi.bleed_timer > 0.0, "sourced historical wound state reaches a non-player actor")
	var wound_beat: Dictionary = {}
	for beat: Dictionary in director.beat_log:
		if beat.get("event_id", "") == "phase_1_manauzzi_wounded":
			wound_beat = beat
			break
	_check(
		wound_beat.get("result", "") in ["APPLIED", "SKIPPED"],
		"sourced wound beat is resolved and logged against the modeled actor state"
	)
	_check(
		not hanlon.simulation_clock_controlled,
		"selected historical actor keeps its live player clock"
	)
	director.advance((75.0 - director.historical_time) / director.timeline_speed)
	_check(matix.current_state == Actor.ActorState.MOVING, "Matix begins his delayed crawl-out after recovering")
	_check(matix.move_footstep_style == "crawl", "historical scenario plays Matix's crawl-out style")
	_check(
		is_equal_approx(
			matix.move_duration,
			matix.move_path_distance / (matix.movement_speed() * 0.55)
		),
		"historical scenario applies Matix's slower modeled crawl pace"
	)
	## PLAYBACK-RATE CORRECTION, not a behaviour change.
	##
	## At the former 6x rate this advanced 40 real seconds = 240 historical
	## seconds, carrying the director from historical 75.0 past the timeline's
	## 300 s endpoint so the completion signal fired. At the 1x default the same
	## real delta would reach only historical 115.0 and leave the director still
	## running, so the HISTORICAL INTERVAL is preserved instead: 240 seconds is
## now the real delta as well.
	director.advance(240.0)
	_check(not director.is_running, "historical scenario reaches the documented timeline endpoint")
	_check(director.modeled_shots_fired >= 13, "modeled fire count remains visible across the encounter")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_historical_event_boundaries_and_authored_states() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var shooter: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var target: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var timeline: TimelineData = TimelineData.new()
	var incapacity: TimelineEvent = TimelineEvent.new()
	incapacity.timestamp_seconds = 10.0
	incapacity.actor_id = "william_matix"
	incapacity.event_type = TimelineEvent.EventType.STATE_CHANGE
	incapacity.event_id = "test_matix_incapacitated"
	incapacity.sequence = 1
	incapacity.description = "Matix is incapacitated by the authored sequence."
	incapacity.parameters = {"state": "INCAPACITATED"}
	var fire: TimelineEvent = TimelineEvent.new()
	fire.timestamp_seconds = 20.0
	fire.actor_id = "gordon_mcneill"
	fire.event_type = TimelineEvent.EventType.ANNOTATION
	fire.event_id = "phase_1_mcneill_hood_fire"
	fire.sequence = 2
	fire.description = "McNeill fires across the subject vehicle after the authored incapacity."
	timeline.events = [incapacity, fire]
	var actors: Array[Actor] = [selected, shooter, target]
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	_check(director.start(actors, selected, timeline, 1.0), "isolated historical director starts")
	director.advance(20.0)
	var mcneill_beat: Dictionary = {}
	for beat: Dictionary in director.beat_log:
		if beat.get("event_id", "") == "phase_1_mcneill_hood_fire":
			mcneill_beat = beat
			break
	_check(
		not mcneill_beat.is_empty() and mcneill_beat.get("result", "") == "APPLIED",
		"authored Matix incapacity does not falsely diverge McNeill's later fire beat"
	)
	_check(
		not selected.simulation_clock_controlled,
		"selected historical actor keeps its live player clock"
	)
	_check(
		shooter.simulation_clock_controlled,
		"non-player historical actor remains on the director clock"
	)
	var split_positions: Dictionary = _advance_historical_positions_in_steps()
	var large_positions: Dictionary = _advance_historical_positions_in_one_step()
	_check(
		(split_positions.get("target", Vector3.ZERO) - large_positions.get("target", Vector3.ZERO)).length() <= 0.01,
		"large historical advances produce the same actor position as event-boundary steps"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _advance_historical_positions_in_steps() -> Dictionary:
	return _advance_historical_positions([2.0, 2.0, 2.0])


func _advance_historical_positions_in_one_step() -> Dictionary:
	return _advance_historical_positions([6.0])


func _advance_historical_positions(steps: Array) -> Dictionary:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gordon_mcneill", Vector3.ZERO, mission_root)
	var mover: Actor = _create_actor("edmundo_mireles", Vector3.ZERO, mission_root)
	var target: Actor = _create_actor("william_matix", Vector3.ZERO, mission_root)
	var timeline: TimelineData = TimelineData.new()
	var movement: TimelineEvent = TimelineEvent.new()
	movement.timestamp_seconds = 1.0
	movement.actor_id = "edmundo_mireles"
	movement.event_type = TimelineEvent.EventType.MOVE_TO
	movement.event_id = "test_movement"
	movement.sequence = 1
	movement.description = "Mireles advances toward the subject vehicle."
	movement.parameters = {"position": Vector3(4.0, 0.0, 0.0)}
	var fire: TimelineEvent = TimelineEvent.new()
	fire.timestamp_seconds = 5.0
	fire.actor_id = "gordon_mcneill"
	fire.event_type = TimelineEvent.EventType.ANNOTATION
	fire.event_id = "phase_1_mcneill_hood_fire"
	fire.sequence = 2
	fire.description = "McNeill fires after the advance."
	timeline.events = [movement, fire]
	var actors: Array[Actor] = [selected, mover, target]
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	director.start(actors, selected, timeline, 1.0)
	for step: float in steps:
		director.advance(step)
	var result: Dictionary = {"target": mover.global_position}
	mission_root.queue_free()
	return result


func _test_historical_scenario_integration() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var actors: Array[Actor] = [platt, matix, grogan, dove]
	_check(showcase.start(mission_root, actors, platt, true), "historical scenario mission starts")
	_check(showcase.historical_scenario_enabled, "historical scenario mode is enabled")
	_check(showcase._historical_director != null, "historical scenario owns a source timeline director")
	_check(showcase._ai_controllers.is_empty(), "historical scenario does not fall back to continuous random AI")
	showcase._historical_director.advance(0.0)
	_check(showcase.intervention_log.any(func(line: String) -> bool: return line.contains("PLAYER-CONTROLLED")), "player-controlled historical beats are logged instead of forced")
	var first_log: String = showcase.get_log_text(40)
	showcase.start(mission_root, actors, platt, true)
	_check(showcase.get_log_text(40) != first_log, "historical scenario restart clears the previous run log")
	_check(showcase._historical_director.beat_log.is_empty(), "historical scenario restart resets beat history")
	mission_root.queue_free()
	await get_tree().process_frame


func _test_historical_scenario_end_to_end() -> void:
	var first_run: Dictionary = await _run_historical_scenario_to_endpoint()
	var second_run: Dictionary = await _run_historical_scenario_to_endpoint()
	var aar_identical: bool = str(first_run.get("aar_json", "")) == str(second_run.get("aar_json", ""))
	var outcomes_identical: bool = str(first_run.get("outcome_json", "")) == str(second_run.get("outcome_json", ""))
	var beat_logs_identical: bool = str(first_run.get("beat_log_json", "")) == str(second_run.get("beat_log_json", ""))
	print("VERIFY: HISTORICAL DETERMINISM - AARByteIdentical=%s; OutcomesAndStatesByteIdentical=%s; BeatLogByteIdentical=%s" % [
		str(aar_identical),
		str(outcomes_identical),
		str(beat_logs_identical),
	])
	_check(
		aar_identical,
		"seeded full historical scenario runs produce byte-identical AAR JSON"
	)
	_check(
		outcomes_identical,
		"seeded full historical scenario runs produce byte-identical outcomes and terminal actor states"
	)
	_check(
		beat_logs_identical,
		"seeded full historical scenario runs produce byte-identical authored beat logs"
	)


func _run_historical_scenario_to_endpoint() -> Dictionary:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_finished_report.clear()
	showcase.tactical_run_finished.connect(func(report: Dictionary) -> void:
		_finished_report = report.duplicate(true)
	)
	var started: bool = showcase.start(mission_root, actors, orrantia, true)
	_check(started, "full historical scenario starts with a selected FBI role")
	if not started:
		mission_root.queue_free()
		await get_tree().process_frame
		return {}
	showcase.set_process(false)
	showcase._historical_director.advance(1000.0)
	var both_subjects_down: bool = showcase._is_neutralized(platt) and showcase._is_neutralized(matix)
	var final_fire_beat: Dictionary = {}
	for beat: Dictionary in showcase._historical_director.beat_log:
		if str(beat.get("event_id", "")) == "phase_4_final_rounds":
			final_fire_beat = beat
	var selected_survived: bool = orrantia.current_state not in [Actor.ActorState.DEAD, Actor.ActorState.INCAPACITATED]
	var expected_objective_status: String = "SUCCEEDED"
	var expected_completion: bool = true
	var actual_completion: bool = showcase.tactical_run.get_objective_status_name() == "SUCCEEDED"
	print("VERIFY: HISTORICAL ENDPOINT - role=%s; PlattDown=%s; MatixDown=%s; roleSurvived=%s; objective=%s; outcome=%s; AARValid=%s; debriefSignal=%s" % [
		orrantia.profile.actor_id,
		str(showcase._is_neutralized(platt)),
		str(showcase._is_neutralized(matix)),
		str(selected_survived),
		showcase.tactical_run.get_objective_status_name(),
		showcase.tactical_run.get_outcome_name(),
		str(showcase.after_action_report.get("valid", false)),
		str(not _finished_report.is_empty()),
	])
	print("VERIFY: FINAL FIRE BEAT - result=%s; detail=%s; MirelesState=%d; MirelesHealth=%.1f" % [
		str(final_fire_beat.get("result", "NOT_RECORDED")),
		str(final_fire_beat.get("detail", "")),
		int(mireles.current_state),
		mireles.current_health,
	])
	_check(not showcase._historical_director.is_running, "full historical scenario director reaches its endpoint")
	_check(showcase.tactical_run.is_ended, "full historical scenario endpoint finalizes the tactical run")
	_check(showcase.after_action_report.get("valid", false), "full historical scenario endpoint generates a valid AAR")
	_check(not _finished_report.is_empty(), "full historical scenario emits the completion signal for debrief presentation")
	_check(
		JSON.stringify(_finished_report) == JSON.stringify(showcase.after_action_report),
		"full historical scenario completion signal carries the generated AAR"
	)
	_check(
		showcase.tactical_run.get_objective_status_name() == expected_objective_status
			and actual_completion == expected_completion,
		"full historical endpoint verdict matches both subject states and selected-role survival"
	)
	_check(
		both_subjects_down
			and selected_survived
			and showcase.tactical_run.get_objective_status_name() == "SUCCEEDED",
		"idle historical endpoint reaches the sourced neutralize outcome"
	)
	var aar_json: String = JSON.stringify(showcase.after_action_report)
	var outcome_json: String = JSON.stringify({
		"outcome": showcase.tactical_run.get_outcome_name(),
		"objective_status": showcase.tactical_run.get_objective_status_name(),
		"actor_fate": showcase.tactical_run.actor_fate,
		"selected_state": int(orrantia.current_state),
		"platt_state": int(platt.current_state),
		"matix_state": int(matix.current_state),
	})
	var beat_log_json: String = JSON.stringify(showcase._historical_director.beat_log)
	mission_root.queue_free()
	await get_tree().process_frame
	return {"aar_json": aar_json, "outcome_json": outcome_json, "beat_log_json": beat_log_json}


## Proves that a documented casualty's wound comes from the authored record
## and does not prevent the documented shooter from firing the final beat.
##
## Mireles is wounded in the left arm during the encounter and still fires
## the six final revolver rounds that kill both subjects. The idle run must
## therefore show Mireles wounded, alive, and firing.
func _test_documented_wound_survives_to_final_beat() -> void:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_check(showcase.start(mission_root, actors, orrantia, true), "documented-wound scenario starts")
	showcase.set_process(false)
	showcase._historical_director.advance(1000.0)

	var mireles_wound_beat: Dictionary = {}
	var final_fire_beat: Dictionary = {}
	for beat: Dictionary in showcase._historical_director.beat_log:
		if str(beat.get("event_id", "")) == "phase_3_mireles_left_arm_wounded":
			mireles_wound_beat = beat
		if str(beat.get("event_id", "")) == "phase_4_final_rounds":
			final_fire_beat = beat
	print("VERIFY: MIRELES WOUND - result=%s; state=%d; health=%.1f; bleed=%.1f" % [
		str(mireles_wound_beat.get("result", "NOT_RECORDED")),
		int(mireles.current_state),
		mireles.current_health,
		mireles.bleed_timer,
	])
	print("VERIFY: MIRELES FINAL BEAT - result=%s; detail=%s" % [
		str(final_fire_beat.get("result", "NOT_RECORDED")),
		str(final_fire_beat.get("detail", "")),
	])
	_check(
		str(mireles_wound_beat.get("result", "")) == "APPLIED",
		"the documented left-arm wound is applied from the historical record"
	)
	_check(
		mireles.current_state == Actor.ActorState.WOUNDED,
		"the documented shooter survives his authored wound in the WOUNDED state"
	)
	_check(
		mireles.current_state != Actor.ActorState.DEAD
			and mireles.current_state != Actor.ActorState.INCAPACITATED,
		"the documented shooter is not incapacitated by his authored wound"
	)
	_check(
		str(final_fire_beat.get("result", "")) == "MODELED FIRE",
		"the documented shooter fires the final beat after his authored wound"
	)
	_check(
		showcase._is_neutralized(platt) and showcase._is_neutralized(matix),
		"the final beat still neutralizes both documented subjects"
	)
	mission_root.queue_free()
	await get_tree().process_frame


## Proves that a player-controlled documented casualty is not killed by a
## recorded fate when the documented attack never reached them.
##
## The documented attack on the Grogan/Dove vehicle is modeled as one round
## addressed at a three-actor target pool, so a round can fire, reach a
## different member of the pool, and never touch the player. The player
## controls Dove and has moved out of the firing line. Advancing past every
## dependent death event must leave Dove alive and record a divergence.
func _test_player_casualty_requires_actual_hit() -> void:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3.ZERO, mission_root)
	# Grogan is the addressed target and stands in the line of fire. Dove is the
	# player-controlled actor and is placed far outside the default shot range,
	# so no round addressed at the pool can reach him.
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(0.0, 0.0, -8.0), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(0.0, 0.0, -500.0), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(0.0, 0.0, -500.0), mission_root)
	platt.ensure_agent_collider()
	grogan.ensure_agent_collider()
	dove.ensure_agent_collider()
	hanlon.ensure_agent_collider()
	await get_tree().physics_frame

	var timeline: TimelineData = TimelineData.new()
	var attack: TimelineEvent = TimelineEvent.new()
	attack.timestamp_seconds = 10.0
	attack.actor_id = "michael_platt"
	attack.event_type = TimelineEvent.EventType.ANNOTATION
	attack.event_id = "phase_3_platt_attacks_grogan_dove_vehicle"
	attack.sequence = 1
	attack.description = "Platt attacks the Grogan/Dove vehicle."
	var grogan_killed: TimelineEvent = TimelineEvent.new()
	grogan_killed.timestamp_seconds = 11.0
	grogan_killed.actor_id = "benjamin_grogan"
	grogan_killed.event_type = TimelineEvent.EventType.STATE_CHANGE
	grogan_killed.event_id = "phase_3_grogan_dove_killed"
	grogan_killed.sequence = 2
	grogan_killed.description = "Grogan is killed by the documented attack."
	grogan_killed.parameters = {
		"state": "DEAD",
		"authored_wound": true,
		"requires_beat": "phase_3_platt_attacks_grogan_dove_vehicle",
	}
	var dove_killed: TimelineEvent = TimelineEvent.new()
	dove_killed.timestamp_seconds = 11.0
	dove_killed.actor_id = "jerry_dove"
	dove_killed.event_type = TimelineEvent.EventType.STATE_CHANGE
	dove_killed.event_id = "phase_3_dove_killed"
	dove_killed.sequence = 3
	dove_killed.description = "Dove is killed by the documented attack."
	dove_killed.parameters = {
		"state": "DEAD",
		"authored_wound": true,
		"requires_beat": "phase_3_platt_attacks_grogan_dove_vehicle",
	}
	var hanlon_wounded: TimelineEvent = TimelineEvent.new()
	hanlon_wounded.timestamp_seconds = 11.0
	hanlon_wounded.actor_id = "john_hanlon"
	hanlon_wounded.event_type = TimelineEvent.EventType.STATE_CHANGE
	hanlon_wounded.event_id = "phase_3_hanlon_wounded_again"
	hanlon_wounded.sequence = 4
	hanlon_wounded.description = "Hanlon is wounded again by the documented attack."
	hanlon_wounded.parameters = {
		"state": "WOUNDED",
		"bleed_timer": 600.0,
		"authored_wound": true,
		"requires_beat": "phase_3_platt_attacks_grogan_dove_vehicle",
	}
	timeline.events = [attack, grogan_killed, dove_killed, hanlon_wounded]
	timeline.duration_seconds = 12.0

	var actors: Array[Actor] = [platt, grogan, dove, hanlon]
	var director: Node = HistoricalScenarioDirectorScript.new()
	mission_root.add_child(director)
	_check(director.start(actors, dove, timeline, 1.0), "player-casualty director starts")
	director.advance(12.0)

	var attack_beat: Dictionary = {}
	var dove_beat: Dictionary = {}
	var grogan_beat: Dictionary = {}
	var hanlon_beat: Dictionary = {}
	for beat: Dictionary in director.beat_log:
		var event_id: String = str(beat.get("event_id", ""))
		if event_id == "phase_3_platt_attacks_grogan_dove_vehicle":
			attack_beat = beat
		elif event_id == "phase_3_dove_killed":
			dove_beat = beat
		elif event_id == "phase_3_grogan_dove_killed":
			grogan_beat = beat
		elif event_id == "phase_3_hanlon_wounded_again":
			hanlon_beat = beat
	print("VERIFY: PLAYER CASUALTY - AttackResult=%s; DoveState=%d; DoveBeat=%s; GroganState=%d; GroganBeat=%s; HanlonState=%d; HanlonBeat=%s; Divergences=%d" % [
		str(attack_beat.get("result", "NOT_RECORDED")),
		int(dove.current_state),
		str(dove_beat.get("result", "NOT_RECORDED")),
		int(grogan.current_state),
		str(grogan_beat.get("result", "NOT_RECORDED")),
		int(hanlon.current_state),
		str(hanlon_beat.get("result", "NOT_RECORDED")),
		director.divergence_count,
	])
	_check(
		str(attack_beat.get("result", "")) == "MODELED FIRE",
		"the documented attack still fires when its addressed target is in range"
	)
	_check(
		dove.current_state != Actor.ActorState.DEAD,
		"a player-controlled casualty is not killed by a recorded fate no round delivered"
	)
	_check(
		str(dove_beat.get("result", "")) == "SKIPPED",
		"the recorded death is skipped for the player-controlled actor no round reached"
	)
	_check(
		director.divergence_count > 0,
		"an unreached player-controlled casualty records a divergence"
	)
	# The dependent events must still resolve. A guard that skipped every
	# dependent event would pass the assertions above vacuously.
	_check(
		not dove_beat.is_empty() and not grogan_beat.is_empty() and not hanlon_beat.is_empty(),
		"every dependent casualty event after the missed fire still resolves"
	)
	_check(
		grogan.current_state == Actor.ActorState.DEAD,
		"a non-player documented casualty still receives the recorded death"
	)
	mission_root.queue_free()
	await get_tree().process_frame


## Proves that a player who prevents a documented wound keeps the actor out
## of the recorded wound state and that the divergence is logged.
##
## When the player downs Platt before the documented attack on the
## Grogan/Dove vehicle, Platt cannot perform that attack, so the authored
## deaths of Grogan and Dove must not be applied.
func _test_player_intervention_prevents_documented_wound() -> void:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var notifications: Array[Dictionary] = []
	showcase.historical_divergence_detected.connect(func(timestamp: float, title: String, detail: String) -> void:
		notifications.append({"timestamp": timestamp, "title": title, "detail": detail})
	)
	_check(showcase.start(mission_root, actors, orrantia, true), "player-intervention scenario starts")
	showcase.set_process(false)

	# Advance to just before Platt's documented later rifle shot, then let the
	# player down him so Mireles's authored wound cannot be applied.
	## PLAYBACK-RATE CORRECTION, not a behaviour change.
	##
	## `95.25 / 6.0` was a 6x-to-historical back-conversion: it advanced 15.875
	## real seconds to reach historical 95.25. At the 1x default the real delta
	## and the historical target are the same number, so the division is gone
	## and the intervention lands at the same historical instant as before.
	showcase._historical_director.advance(95.25)
	showcase._apply_player_damage(platt, 1000.0, "torso")
	_check(platt.current_state == Actor.ActorState.DEAD, "the player downs Platt before the documented wound shot")
	showcase._historical_director.advance(1000.0)

	var mireles_wound_beat: Dictionary = {}
	var mireles_fire_beat: Dictionary = {}
	var grogan_wound_beat: Dictionary = {}
	var dove_wound_beat: Dictionary = {}
	var skipped_beat: Dictionary = {}
	for beat: Dictionary in showcase._historical_director.beat_log:
		var event_id: String = str(beat.get("event_id", ""))
		if event_id == "phase_3_mireles_left_arm_wounded":
			mireles_wound_beat = beat
		elif event_id == "phase_3_platt_wounds_mireles" \
				and str(beat.get("result", "")) == "SKIPPED":
			mireles_fire_beat = beat
		elif event_id == "phase_3_grogan_dove_killed":
			grogan_wound_beat = beat
		elif event_id == "phase_3_dove_killed":
			dove_wound_beat = beat
		elif event_id == "phase_3_platt_attacks_grogan_dove_vehicle" \
				and str(beat.get("result", "")) == "SKIPPED":
			skipped_beat = beat
	print("VERIFY: INTERVENTION - MirelesState=%d; MirelesWound=%s; MirelesFire=%s; GroganState=%d; DoveState=%d; GroganBeat=%s; DoveBeat=%s; SkippedBeat=%s; Notifications=%d" % [
		int(mireles.current_state),
		str(mireles_wound_beat.get("result", "NOT_RECORDED")),
		str(mireles_fire_beat.get("result", "NOT_RECORDED")),
		int(grogan.current_state),
		int(dove.current_state),
		str(grogan_wound_beat.get("result", "NOT_RECORDED")),
		str(dove_wound_beat.get("result", "NOT_RECORDED")),
		str(skipped_beat.get("result", "NOT_RECORDED")),
		notifications.size(),
	])
	var mireles_wound_divergence_logged: bool = notifications.any(
		func(notification: Dictionary) -> bool:
			return str(notification.get("detail", "")).contains("phase_3_platt_wounds_mireles")
	)
	_check(
		mireles.current_state != Actor.ActorState.WOUNDED
			and mireles.current_state != Actor.ActorState.DEAD
			and mireles.current_state != Actor.ActorState.INCAPACITATED,
		"the player prevents Mireles's documented wound by stopping Platt before he fires"
	)
	_check(
		str(mireles_wound_beat.get("result", "")) == "SKIPPED"
			and str(mireles_fire_beat.get("result", "")) == "SKIPPED"
			and mireles_wound_divergence_logged,
		"the prevented authored wound and Platt's fire beat are skipped and the wound divergence is notified"
	)
	_check(
		grogan.current_state != Actor.ActorState.DEAD
			and dove.current_state != Actor.ActorState.DEAD,
		"the authored deaths are not applied when the player prevents the documented attack"
	)
	_check(
		str(grogan_wound_beat.get("result", "")) == "SKIPPED"
			and str(dove_wound_beat.get("result", "")) == "SKIPPED",
		"the authored wound events are skipped and logged when the player prevents their attack"
	)
	_check(
		str(skipped_beat.get("result", "")) == "SKIPPED",
		"the prevented documented attack is recorded as a skipped beat"
	)
	_check(
		showcase._historical_director.divergence_count > 0,
		"the prevented documented wound increments the divergence count"
	)
	_check(
		not notifications.is_empty(),
		"the prevented documented wound emits a live divergence notification"
	)
	mission_root.queue_free()
	await get_tree().process_frame


func _create_actor(actor_id: String, position: Vector3, parent: Node = null) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	if parent == null:
		parent = self
	parent.add_child(actor)
	return actor


func _create_subject_vehicle(parent: Node3D) -> Node3D:
	var spec: CrashVehicleSpec = CrashLayout.build_vehicle_specs()[CrashRoster.VEHICLE_SUBJECT] as CrashVehicleSpec
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle(
		spec.length, spec.width, spec.body_color, spec.roof_color,
		CrashVehicleFactory.DEFAULT_WHEEL_RADIUS, spec.seats
	)
	vehicle.name = CrashRoster.VEHICLE_SUBJECT
	vehicle.position = CrashGeometry.SUBJECT_FINAL
	parent.add_child(vehicle)
	return vehicle


func _create_vehicle_at(parent: Node3D, vehicle_id: String, position: Vector3) -> Node3D:
	var spec: CrashVehicleSpec = CrashLayout.build_vehicle_specs()[vehicle_id] as CrashVehicleSpec
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle(
		spec.length, spec.width, spec.body_color, spec.roof_color,
		CrashVehicleFactory.DEFAULT_WHEEL_RADIUS, spec.seats
	)
	vehicle.name = vehicle_id
	vehicle.position = position
	parent.add_child(vehicle)
	return vehicle


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


## Selects Matix through `TacticalShowcase.start()` with the full roster and
## drives the real `_process`, asserting that his documented temporary
## incapacitation is survivable and that the documented recovery is applied.
##
## The record documents that Matix was knocked unconscious and later regained
## consciousness. A player-controlled run must therefore not finalize at the
## incapacitation, and the recovery beat must be APPLIED rather than
## PLAYER-CONTROLLED.
func _test_matix_authored_recovery_survives_incapacitation() -> void:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	var camera: Camera3D = Camera3D.new()
	mission_root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	mission_root.add_child(controller)
	controller.configure(matix, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	showcase.configure_player(controller)
	showcase.configure_camera(camera)
	_check(
		showcase.start(mission_root, actors, matix, true),
		"Matix-selected historical scenario starts with the full roster"
	)
	_check(showcase.selected_actor == matix, "Matix is the selected actor")
	showcase.set_process(false)

	var incapacitated_tick: int = -1
	var recovered_tick: int = -1
	var not_complete_while_down: bool = false
	var input_locked_while_down: bool = false
	var input_restored_after: bool = false
	var downed_message_shown: bool = false
	var fire_refused_while_down: bool = false
	var tick: int = 0
	while tick < 4000:
		showcase._process(0.1)
		tick += 1
		if incapacitated_tick < 0 and matix.current_state == Actor.ActorState.INCAPACITATED:
			incapacitated_tick = tick
			not_complete_while_down = not showcase.is_complete
			input_locked_while_down = controller.movement_locked
			downed_message_shown = showcase.objective_message == TacticalShowcase.DOWNED_MESSAGE
			var ammo_before: int = showcase._weapon.ammo
			showcase.fire(camera)
			fire_refused_while_down = showcase._weapon.ammo == ammo_before
		if incapacitated_tick > 0 and recovered_tick < 0 \
				and matix.current_state != Actor.ActorState.INCAPACITATED:
			recovered_tick = tick
			input_restored_after = not controller.movement_locked
		if showcase.is_complete:
			break

	_check(incapacitated_tick > 0, "Matix-selected run reaches the authored incapacitation")
	_check(not_complete_while_down, "run is NOT complete at the authored incapacitation")
	_check(input_locked_while_down, "player input is disabled while the actor is down")
	_check(fire_refused_while_down, "fire is refused while the actor is down")
	_check(downed_message_shown, "downed objective message is presented while the actor is down")
	_check(recovered_tick > incapacitated_tick, "Matix leaves INCAPACITATED after the authored recovery")
	_check(input_restored_after, "player input is re-enabled after the documented recovery")

	var recovery_result: String = ""
	var incapacitation_result: String = ""
	for beat: Dictionary in showcase._historical_director.beat_log:
		if str(beat.get("event_id", "")) == "phase_2_matix_regains_consciousness":
			recovery_result = str(beat.get("result", ""))
		if str(beat.get("event_id", "")) == "phase_1_matix_incapacitated":
			incapacitation_result = str(beat.get("result", ""))
	_check(
		recovery_result == "APPLIED",
		"documented recovery beat is APPLIED for the selected actor (got '%s')" % recovery_result
	)
	_check(
		incapacitation_result == "APPLIED",
		"documented incapacitation beat is still APPLIED, not suppressed (got '%s')" % incapacitation_result
	)
	_check(
		showcase.tactical_run.is_ended,
		"Matix-selected run reaches a terminal result after the recovery"
	)
	print("VERIFY: MATIX RECOVERY - incapacitated_tick=%d; recovered_tick=%d; notCompleteWhileDown=%s; inputLockedWhileDown=%s; fireRefused=%s; inputRestored=%s; recoveryBeat=%s; outcome=%s" % [
		incapacitated_tick,
		recovered_tick,
		str(not_complete_while_down),
		str(input_locked_while_down),
		str(fire_refused_while_down),
		str(input_restored_after),
		recovery_result,
		showcase.tactical_run.get_outcome_name(),
	])
	mission_root.queue_free()
	await get_tree().process_frame


## An incapacitation with no documented recovery must still end the run.
##
## The downed window exists only for an incapacitation the record documents as
## temporary. This guards against the exception being widened into a general
## "incapacitation is survivable" rule.
func _test_non_authored_incapacitation_still_fails() -> void:
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var selected: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.62, -22.45), mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	_check(
		showcase.start(mission_root, [selected, platt, matix], selected, true),
		"non-authored incapacitation guard mission starts"
	)
	showcase.set_process(false)
	selected.set_actor_state(Actor.ActorState.INCAPACITATED)
	showcase._process(0.0)
	_check(
		showcase.tactical_run.is_ended,
		"non-authored incapacitation still ends the tactical run"
	)
	_check(
		showcase.tactical_run.outcome == TacticalRunState.RunOutcome.INCAPACITATED,
		"non-authored incapacitation still records the terminal INCAPACITATED outcome"
	)
	_check(not showcase.downed_phase, "no downed phase is entered without a documented recovery")
	mission_root.queue_free()
	await get_tree().process_frame


func _find_log_index(log: Array[String], fragment: String) -> int:
	for index: int in range(log.size()):
		if log[index].contains(fragment):
			return index
	return -1
