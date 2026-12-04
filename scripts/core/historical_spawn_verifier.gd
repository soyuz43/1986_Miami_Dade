extends Node

## Headless verification for the historical spawn system.
##
## Run with:
##   godot --headless --path . res://scenes/historical_spawn_verifier.tscn

const EXPECTED_ON_FOOT: Dictionary = {
	"richard_manauzzi": true,
	"john_hanlon": true,
	"edmundo_mireles": true,
	"gordon_mcneill": true,
}
const CRASH_SCENE: PackedScene = preload("res://scenes/main.tscn")

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var occupants: Array[SceneOccupant] = CrashRoster.build_occupants()
	var playable_roles: Array[SceneOccupant] = GameSession.get_playable_roles()
	await _test_character_and_interior_presentation()
	_check(playable_roles.size() == occupants.size(), "all roster participants can be selected")
	var spawns: Array[HistoricalSpawn] = HistoricalSpawnLayout.build(
		HistoricalSpawnLayout.Phase.GUNFIGHT_OPENING
	)
	_check(spawns.size() == occupants.size(), "spawn count matches roster count")
	_check(spawns.size() == 10, "all ten historical participants have spawns")

	for role_index: int in range(occupants.size()):
		var occupant: SceneOccupant = occupants[role_index]
		_check(GameSession.select_role(occupant.occupant_id), "%s can be selected" % occupant.occupant_id)
		var crash_scene: CrashScene = CRASH_SCENE.instantiate() as CrashScene
		_check(crash_scene != null, "%s crash scene instantiates" % occupant.occupant_id)
		if crash_scene == null:
			continue
		add_child(crash_scene)
		await get_tree().process_frame

		var sequence: CrashSequence = crash_scene.crash_sequence
		_check(sequence.is_running(), "%s crash sequence starts" % occupant.occupant_id)
		sequence._process(CrashSequence.SEQUENCE_DURATION)
		_check(sequence.is_finished(), "%s crash sequence reaches the settled handoff" % occupant.occupant_id)
		if role_index == 0:
			for roster_occupant: SceneOccupant in occupants:
				_check_spawn(roster_occupant, spawns, sequence)
		_check_handoff(crash_scene, occupant, "initial handoff")
		if role_index == 0:
			crash_scene._start_baseline_replay()
			_check(crash_scene._run_mode == CrashScene.RunMode.BASELINE, "baseline action enters historical replay mode")
			_check(SimulationManager.active_timeline != null and SimulationManager.is_playing, "baseline replay owns the source timeline clock")
			_check(
				crash_scene.status_label.text.contains("T tactical run")
				and crash_scene.help_label.text.contains("T try a tactical run"),
				"baseline HUD advertises the tactical shortcut"
			)
			crash_scene._start_tactical_run()
			_check_tactical_opening_spawns(crash_scene, spawns, "tactical start")
			await get_tree().physics_frame
			_check(crash_scene._run_mode == CrashScene.RunMode.TACTICAL, "tactical action enters a separate run mode")
			_check(SimulationManager.active_timeline == null and not SimulationManager.is_playing, "tactical run does not consume the historical timeline clock")
			_check(SimulationManager.event_log.is_empty(), "tactical run keeps live actions outside the baseline event log")
			_check(
				crash_scene.get_node_or_null("ModeledTacticalCover") == null,
				"tactical run does not add a synthetic wall to the historical scene"
			)
			_check(
				crash_scene._tactical_showcase.target_actor.get_node_or_null("VisualPivot/AgentCollider") is StaticBody3D,
				"tactical target uses its shared agent collider"
			)
			var first_tactical_log: String = await _exercise_tactical_run(crash_scene)
			crash_scene._start_tactical_run()
			_check_tactical_opening_spawns(crash_scene, spawns, "tactical restart")
			await get_tree().physics_frame
			var second_tactical_log: String = await _exercise_tactical_run(crash_scene)
			_check(first_tactical_log == second_tactical_log, "tactical reset reproduces the same actions and outcomes")
		else:
			var opening_rotation: Vector3 = Vector3.ZERO
			if occupant.occupant_id == "richard_manauzzi":
				opening_rotation = crash_scene._selected_actor.global_rotation
				_check(
					crash_scene._selected_actor.current_weapon == null,
					"Manauzzi begins the historical baseline unarmed"
				)
			crash_scene._start_tactical_run()
			_check_tactical_opening_spawns(crash_scene, spawns, "%s tactical start" % occupant.occupant_id)
			await get_tree().physics_frame
			_check(crash_scene._tactical_showcase.target_actor != null, "%s has an opposing tactical target" % occupant.occupant_id)
			var should_remain_unarmed: bool = occupant.occupant_id == "richard_manauzzi"
			_check(
				(crash_scene._selected_actor.current_weapon == null) == should_remain_unarmed,
				"%s tactical loadout respects its post-crash weapon state" % occupant.occupant_id
			)
			_check(SimulationManager.active_timeline == null, "%s tactical combat does not overwrite the historical timeline" % occupant.occupant_id)
			if occupant.occupant_id == "richard_manauzzi":
				_check(crash_scene._tactical_showcase._weapon.weapon == null, "Manauzzi's tactical fire runtime stays unarmed")
				var manauzzi_weapon_visual: MeshInstance3D = crash_scene._selected_actor.get_node_or_null(
					"VisualPivot/Weapon"
				) as MeshInstance3D
				_check(
					manauzzi_weapon_visual != null and not manauzzi_weapon_visual.visible,
					"Manauzzi's tactical weapon visual stays hidden"
				)
				var aimed_yaw: float = wrapf(opening_rotation.y + PI * 0.5, -PI, PI)
				var aim_direction: Vector3 = Vector3(-sin(aimed_yaw), 0.0, -cos(aimed_yaw))
				crash_scene._first_person.look_at_world_position(
					crash_scene._selected_actor.global_position
					+ aim_direction * 10.0
					+ Vector3.UP * crash_scene._first_person.eye_height
				)
				_check(
					not crash_scene._selected_actor.global_rotation.is_equal_approx(opening_rotation),
					"tactical aiming changes Manauzzi's facing"
				)
				crash_scene._start_baseline_replay()
				_check(crash_scene._run_mode == CrashScene.RunMode.BASELINE, "return from Manauzzi's tactical run enters baseline replay")
				_check(crash_scene._selected_actor.current_weapon == null, "baseline reset restores Manauzzi's unarmed state")
				_check(crash_scene._selected_actor.get_node_or_null("Weapon") == null, "baseline visual matches the restored unarmed state")
				_check(
					crash_scene._selected_actor.global_rotation.is_equal_approx(opening_rotation),
					"baseline reset restores Manauzzi's opening facing"
				)

		crash_scene._restart()
		_check(sequence.is_running(), "%s restart begins the crash sequence" % occupant.occupant_id)
		_check(is_zero_approx(sequence.get_sequence_time()), "%s restart resets crash time" % occupant.occupant_id)
		_check(not crash_scene._player_active and crash_scene._selected_actor == null, "%s restart clears first-person possession" % occupant.occupant_id)
		_check(not crash_scene.help_label.text.contains("WASD"), "%s restart restores cinematic help text" % occupant.occupant_id)
		sequence._process(CrashSequence.SEQUENCE_DURATION)
		_check(sequence.is_finished(), "%s restarted crash reaches the handoff" % occupant.occupant_id)
		_check_handoff(crash_scene, occupant, "restarted handoff")

		crash_scene.queue_free()
		await get_tree().process_frame

	if _failures.is_empty():
		print("VERIFY: PASS - historical spawns, run split, and tactical interactions are valid.")
		get_tree().quit(0)
		return

	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)


func _test_character_and_interior_presentation() -> void:
	var actor: Actor = Actor.new()
	actor.name = "CharacterPresentationTest"
	actor.profile = ActorProfileRegistry.get_profile("michael_platt")
	add_child(actor)
	await get_tree().process_frame
	actor.set_seated(true, 0.0)
	HistoricalSpawnSystem.add_actor_visual(actor)

	var visual_pivot: CharacterVisual = actor.get_node_or_null("VisualPivot") as CharacterVisual
	_check(visual_pivot != null, "visible actors use the shared character presentation")
	if visual_pivot == null:
		actor.queue_free()
		return
	_check(visual_pivot.get_node_or_null("Face/Nose") != null, "character face provides an explicit forward direction")
	_check(visual_pivot.get_node_or_null("LeftArmPivot/LeftUpperArm") != null, "character includes connected arm geometry")
	_check(visual_pivot.get_node_or_null("RightLegPivot/RightKneePivot/RightShin") != null, "character includes connected leg geometry")
	_check(visual_pivot.is_seat_belt_visible(), "seated occupants display an automotive seat belt")

	actor.set_climb_progress(0.75)
	var left_arm: Node3D = visual_pivot.get_node_or_null("LeftArmPivot") as Node3D
	var right_leg: Node3D = visual_pivot.get_node_or_null("RightLegPivot") as Node3D
	_check(actor.get_climb_progress() > 0.5, "climb progress reaches the character presentation")
	_check(left_arm != null and absf(left_arm.rotation.x) > 0.5, "climb pose raises and braces the arms")
	_check(right_leg != null and absf(right_leg.rotation.x) > 0.1, "climb pose bends the legs instead of flattening the character")
	_check(is_zero_approx(visual_pivot.rotation.z), "active climbing keeps the character upright")

	actor.global_rotation.y = 0.0
	actor.face_world_position(Vector3(0.0, 0.0, -10.0))
	_check(is_zero_approx(actor.global_rotation.y), "actor keeps forward facing along negative Z")
	actor.face_world_position(Vector3(10.0, 0.0, 0.0))
	_check(is_equal_approx(actor.global_rotation.y, -PI * 0.5), "actor turns toward a lateral target")
	actor.queue_free()
	await get_tree().process_frame

	var spec: CrashVehicleSpec = CrashLayout.build_vehicle_specs()[CrashRoster.VEHICLE_SUBJECT] as CrashVehicleSpec
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle(
		spec.length,
		spec.width,
		spec.body_color,
		spec.roof_color,
		CrashVehicleFactory.DEFAULT_WHEEL_RADIUS,
		spec.seats
	)
	add_child(vehicle)
	await get_tree().process_frame
	var cabin: Node3D = vehicle.get_node_or_null("Cabin") as Node3D
	_check(cabin != null, "vehicle factory creates a modeled cabin")
	if cabin != null:
		_check(cabin.get_node_or_null("Dashboard/DashboardBody") != null, "cabin includes a dashboard")
		_check(cabin.get_node_or_null("DoorCardLeft") != null and cabin.get_node_or_null("ArmrestLeft") != null, "cabin includes a left door card and armrest")
		_check(cabin.get_node_or_null("DoorCardRight") != null and cabin.get_node_or_null("ArmrestRight") != null, "cabin includes a right door card and armrest")
		_check(cabin.get_node_or_null("Dashboard/CenterConsole") != null, "cabin includes a center console")
		var seat: Node3D = cabin.get_node_or_null("InteriorSeat_%d" % int(SeatAnchor.SeatId.DRIVER)) as Node3D
		_check(seat != null, "vehicle includes an authored driver seat")
		if seat != null:
			for component_name: String in ["SeatBase", "Cushion", "Backrest", "Headrest", "LeftBolster", "RightBolster"]:
				_check(seat.get_node_or_null(component_name) != null, "driver seat includes %s" % component_name)
	vehicle.queue_free()
	await get_tree().process_frame


func _check_handoff(scene: CrashScene, occupant: SceneOccupant, handoff_name: String) -> void:
	var context: String = "%s %s" % [occupant.occupant_id, handoff_name]
	var selected_actor: Actor = scene._selected_actor
	_check(scene._run_mode == CrashScene.RunMode.CHOOSING, "%s offers baseline and tactical choices" % context)
	_check(not scene._player_active, "%s leaves the player unpossessed during mode selection" % context)
	_check(selected_actor != null, "%s creates the selected actor" % context)
	_check(_count_actors(scene) == CrashRoster.build_occupants().size(), "%s creates all historical participants" % context)
	for child: Node in scene.get_children():
		if not child is Actor:
			continue
		var actor: Actor = child as Actor
		var agent_collider: StaticBody3D = actor.get_node_or_null(
			"VisualPivot/AgentCollider"
		) as StaticBody3D
		_check(agent_collider != null, "%s gives %s a modeled collider" % [context, actor.profile.actor_id])
		if agent_collider != null:
			var collision_shape: CollisionShape3D = agent_collider.get_node_or_null(
				"CollisionShape3D"
			) as CollisionShape3D
			_check(
				collision_shape != null and collision_shape.shape is CapsuleShape3D,
				"%s gives %s a capsule-shaped collider" % [context, actor.profile.actor_id]
			)
	if selected_actor == null:
		return
	_check(selected_actor.profile != null, "%s actor has a profile" % context)
	if selected_actor.profile != null:
		_check(selected_actor.profile.actor_id == occupant.occupant_id, "%s actor matches the selected role" % context)
	_check(scene._first_person.actor == selected_actor, "%s controller possesses the selected actor" % context)
	_check(not scene._first_person.active, "%s keeps first-person control inactive until tactical mode" % context)
	_check(scene.camera.current, "%s keeps the player camera current" % context)
	_check(scene._run_mode_panel.visible, "%s presents both run choices" % context)
	if scene._selected_spawn != null:
		var expected_position: Vector3 = scene._selected_spawn.position
		if scene._selected_spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
			expected_position = scene.crash_sequence.get_seat_world_transform(
				occupant.occupant_id,
				HistoricalSpawnLayout.GUNFIGHT_OPENING_TIME
			).origin
		_check(selected_actor.global_position.is_equal_approx(expected_position), "%s spawns from the settled crash layout" % context)
		if not scene._selected_spawn.note.is_empty():
			_check(scene.source_label.text.contains(scene._selected_spawn.note), "%s displays participant-specific spawn notes" % context)
	if occupant.occupant_id == "john_hanlon":
		_check(selected_actor.current_weapon != null and selected_actor.current_weapon.magazine_size == 5, "%s equips Hanlon's five-shot backup revolver" % context)
		_check(selected_actor.current_ammo == 5, "%s starts Hanlon with five backup rounds" % context)


func _check_tactical_opening_spawns(
		scene: CrashScene,
		spawns: Array[HistoricalSpawn],
		context: String
) -> void:
	var actors: Array[Actor] = scene._get_scene_actors()
	for spawn: HistoricalSpawn in spawns:
		var actor: Actor = null
		for candidate: Actor in actors:
			if candidate.profile != null and candidate.profile.actor_id == spawn.occupant_id:
				actor = candidate
				break
		if actor == null:
			_check(false, "%s keeps %s in the scene" % [context, spawn.occupant_id])
			continue
		var expected_position: Vector3 = spawn.position
		if spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
			expected_position = scene.crash_sequence.get_seat_world_transform(
				spawn.occupant_id,
				HistoricalSpawnLayout.GUNFIGHT_OPENING_TIME
			).origin
		_check(
			actor.global_position.is_equal_approx(expected_position),
			"%s preserves %s historical opening position" % [context, spawn.occupant_id]
		)
		_check(
			(actor.posture == Actor.Posture.SEATED) == (spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT),
			"%s preserves %s historical seated state" % [context, spawn.occupant_id]
		)


func _exercise_tactical_run(scene: CrashScene) -> String:
	var selected_actor: Actor = scene._selected_actor
	var tactical: TacticalShowcase = scene._tactical_showcase
	var target: Actor = tactical.target_actor
	if selected_actor == null or target == null:
		return "unavailable"

	var initial_ammo: int = selected_actor.current_ammo
	var is_unarmed: bool = selected_actor.current_weapon == null
	if is_unarmed:
		_check(initial_ammo == 0, "unarmed tactical actor has no ammunition")
	else:
		_check(
			initial_ammo == selected_actor.current_weapon.magazine_size,
			"tactical reset restores a full magazine"
		)
	var target_health: float = target.current_health
	var movement_event_count: int = SimulationManager.event_log.size()
	selected_actor.global_position = Vector3(100.0, 0.0, 0.0)
	target.global_position = Vector3(100.0, 0.0, -10.0)
	scene._first_person.look_at_world_position(target.global_position + Vector3.UP * 0.85)
	await get_tree().physics_frame
	scene._on_fire_requested()
	if is_unarmed:
		_check(selected_actor.current_ammo == initial_ammo, "unarmed tactical actor cannot expend ammunition")
		_check(target.current_health == target_health, "unarmed tactical actor cannot damage the target")
		_check(tactical.intervention_log.back().contains("no weapon"), "unarmed shot attempt is denied in the tactical log")
	else:
		_check(selected_actor.current_ammo == initial_ammo - 1, "clear tactical shot consumes one round")
		_check(target.current_health < target_health, "clear raycast applies modeled damage to the target (%s)" % tactical.intervention_log.back())
	_check(SimulationManager.event_log.size() == movement_event_count, "player shots remain outside the NPC movement log")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(scene.status_label.text == "MODELED TACTICAL RUN", "tactical top HUD remains a fixed mode heading")
	_check(
		scene._tactical_status_label.text == tactical.get_status_text(),
		"tactical HUD readout stays synchronized with ammo and target health"
	)
	target.set_actor_state(Actor.ActorState.DEAD)
	await get_tree().create_timer(Actor.DEATH_FALL_DURATION + 0.08).timeout
	var target_visual_pivot: Node3D = target.get_node_or_null("VisualPivot") as Node3D
	_check(
		target_visual_pivot != null and is_equal_approx(target_visual_pivot.rotation.z, Actor.DEATH_FALL_ANGLE),
		"dead tactical target falls onto its side"
	)
	_check(
		target.get_node_or_null("VisualPivot/Body") is MeshInstance3D,
		"dead actor remains visible after the fall"
	)
	return str(tactical.intervention_log)


func _check_spawn(
		occupant: SceneOccupant,
		spawns: Array[HistoricalSpawn],
		sequence: CrashSequence
) -> void:
	var spawn: HistoricalSpawn = HistoricalSpawnLayout.find_for_occupant(spawns, occupant.occupant_id)
	_check(spawn != null, "%s has a spawn" % occupant.occupant_id)
	if spawn == null:
		return

	var profile: ActorProfile = ActorProfileRegistry.get_profile(occupant.occupant_id)
	_check(profile != null, "%s has an actor profile resource" % occupant.occupant_id)
	if profile != null:
		_check(profile.actor_id == occupant.occupant_id, "%s profile ID matches roster" % occupant.occupant_id)
		_check(profile.display_name == occupant.display_name, "%s profile name matches roster" % occupant.occupant_id)
		_check(profile.starting_weapon != null, "%s profile has a starting weapon" % occupant.occupant_id)
		if occupant.occupant_id == "michael_platt":
			_check(profile.source_note.contains("Front passenger"), "Platt profile note matches the modeled front passenger seat")
		elif occupant.occupant_id == "william_matix":
			_check(profile.source_note.contains("Driver"), "Matix profile note matches the modeled driver seat")

	if not occupant.starting_weapon_id.is_empty():
		_check(
			WeaponRegistry.get_weapon(occupant.starting_weapon_id) != null,
			"%s weapon resource exists" % occupant.occupant_id
		)

	var should_be_on_foot: bool = EXPECTED_ON_FOOT.has(occupant.occupant_id)
	_check(
		(spawn.kind == HistoricalSpawn.Kind.ON_FOOT) == should_be_on_foot,
		"%s uses the historically supported spawn kind" % occupant.occupant_id
	)
	_check(not spawn.source.is_empty(), "%s spawn has a source label" % occupant.occupant_id)
	var scene_parent: Node = sequence.get_parent()
	var spawned_actor: Actor = scene_parent.get_node_or_null("Actor_%s" % occupant.occupant_id) as Actor
	_check(spawned_actor != null, "%s handoff actor exists" % occupant.occupant_id)
	if spawned_actor != null:
		var should_be_seated: bool = spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT
		_check(
			spawned_actor.posture == (Actor.Posture.SEATED if should_be_seated else Actor.Posture.STANDING),
			"%s handoff posture matches its spawn" % occupant.occupant_id
		)
		_check(
			is_equal_approx(
				spawned_actor.get_body_height(),
				Actor.SEATED_BODY_HEIGHT if should_be_seated else Actor.AGENT_BODY_HEIGHT
			),
			"%s handoff capsule height matches its posture" % occupant.occupant_id
		)
		_verify_posture_transition(spawned_actor, occupant.occupant_id)

	if spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
		var expected_transform: Transform3D = sequence.get_seat_world_transform(
			occupant.occupant_id,
			HistoricalSpawnLayout.GUNFIGHT_OPENING_TIME
		)
		_check(
			spawn.vehicle_id == occupant.vehicle_id and spawn.seat_id == occupant.seat_id,
			"%s seat spawn matches roster assignment" % occupant.occupant_id
		)
		_check(
			expected_transform.origin.is_finite(),
			"%s seat transform is finite" % occupant.occupant_id
		)
		var vehicle: Node3D = sequence.get_node_or_null(spawn.vehicle_id) as Node3D
		var cabin: Node3D = vehicle.get_node_or_null("Cabin") as Node3D if vehicle != null else null
		_check(cabin != null, "%s vehicle has a modeled cabin" % occupant.occupant_id)
		if cabin != null:
			_check(
				cabin.get_node_or_null("InteriorSeat_%d" % int(spawn.seat_id)) != null,
				"%s vehicle cabin has its authored seat" % occupant.occupant_id
			)
	else:
		_check(spawn.position.is_finite(), "%s on-foot position is finite" % occupant.occupant_id)
		_check(not spawn.cover_label.is_empty(), "%s on-foot spawn names its cover area" % occupant.occupant_id)


func _verify_posture_transition(actor: Actor, occupant_id: String) -> void:
	var original_snapshot: Dictionary = actor.capture_state_snapshot()
	var was_seated: bool = actor.posture == Actor.Posture.SEATED
	actor.set_seated(not was_seated)
	actor.advance_simulation(Actor.POSTURE_TRANSITION_DURATION * 0.5)
	_check(
		actor.get_body_height() > Actor.SEATED_BODY_HEIGHT
			and actor.get_body_height() < Actor.AGENT_BODY_HEIGHT,
		"%s posture change eases through an intermediate capsule height" % occupant_id
	)
	var collision_shape: CollisionShape3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider/CollisionShape3D"
	) as CollisionShape3D
	if collision_shape != null and collision_shape.shape is CapsuleShape3D:
		_check(
			is_equal_approx((collision_shape.shape as CapsuleShape3D).height, actor.get_body_height()),
			"%s posture transition updates its hit capsule" % occupant_id
		)
	actor.advance_simulation(Actor.POSTURE_TRANSITION_DURATION)
	_check(
		actor.posture == (Actor.Posture.STANDING if was_seated else Actor.Posture.SEATED),
		"%s posture transition reaches its requested state" % occupant_id
	)
	actor.restore_state_snapshot(original_snapshot)


func _count_actors(parent: Node) -> int:
	var count: int = 0
	for child: Node in parent.get_children():
		if child is Actor:
			count += 1
	return count


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
