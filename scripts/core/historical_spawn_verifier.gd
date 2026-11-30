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
			await get_tree().physics_frame
			_check(crash_scene._run_mode == CrashScene.RunMode.TACTICAL, "tactical action enters a separate run mode")
			_check(SimulationManager.active_timeline == null and not SimulationManager.is_playing, "tactical run pauses the canonical timeline")
			_check(SimulationManager.event_log.is_empty(), "tactical actions do not enter the baseline event log")
			_check(crash_scene._tactical_showcase.cover_body is StaticBody3D, "tactical run creates collision-backed cover")
			_check(crash_scene._tactical_showcase.target_hitbox is Area3D, "tactical run creates a raycast target")
			var first_tactical_log: String = await _exercise_tactical_run(crash_scene)
			crash_scene._start_tactical_run()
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
			await get_tree().physics_frame
			_check(crash_scene._tactical_showcase.target_actor != null, "%s has an opposing tactical target" % occupant.occupant_id)
			_check(crash_scene._selected_actor.current_weapon != null, "%s has a modeled tactical weapon" % occupant.occupant_id)
			if occupant.occupant_id == "richard_manauzzi":
				_check(crash_scene._selected_actor.current_weapon == crash_scene._selected_actor.profile.starting_weapon, "Manauzzi receives the modeled tactical weapon")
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


func _check_handoff(scene: CrashScene, occupant: SceneOccupant, handoff_name: String) -> void:
	var context: String = "%s %s" % [occupant.occupant_id, handoff_name]
	var selected_actor: Actor = scene._selected_actor
	_check(scene._run_mode == CrashScene.RunMode.CHOOSING, "%s offers baseline and tactical choices" % context)
	_check(not scene._player_active, "%s leaves the player unpossessed during mode selection" % context)
	_check(selected_actor != null, "%s creates the selected actor" % context)
	_check(_count_actors(scene) == CrashRoster.build_occupants().size(), "%s creates all historical participants" % context)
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


func _exercise_tactical_run(scene: CrashScene) -> String:
	var selected_actor: Actor = scene._selected_actor
	var tactical: TacticalShowcase = scene._tactical_showcase
	var target: Actor = tactical.target_actor
	if selected_actor == null or target == null:
		return "unavailable"

	var initial_ammo: int = selected_actor.current_ammo
	var target_health: float = target.current_health
	var blocked_position: Vector3 = tactical.cover_body.global_position
	blocked_position.y = selected_actor.global_position.y
	_check(not scene._first_person._can_occupy(blocked_position), "player capsule cannot move through tactical cover")
	scene._on_fire_requested()
	_check(selected_actor.current_ammo == initial_ammo - 1, "cover-blocked shot consumes one round")
	_check(is_equal_approx(target.current_health, target_health), "cover blocks damage to the target")
	_check(tactical.intervention_log.back().contains("BLOCKED by modeled cover"), "blocked shot appears in the separate intervention log")

	var cover_side: Vector3 = tactical.cover_body.global_transform.basis.x
	selected_actor.global_position += cover_side * 4.0
	scene._first_person.look_at_world_position(target.global_position + Vector3.UP * 0.85)
	await get_tree().physics_frame
	var health_before_hit: float = target.current_health
	scene._on_fire_requested()
	_check(target.current_health < health_before_hit, "clear raycast applies modeled damage to the target (%s)" % tactical.intervention_log.back())
	_check(SimulationManager.event_log.is_empty(), "player shots remain outside the canonical timeline log")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(scene.status_label.text == "MODELED TACTICAL RUN", "tactical top HUD remains a fixed mode heading")
	_check(
		scene._tactical_status_label.text == tactical.get_status_text(),
		"tactical HUD readout stays synchronized with ammo and target health"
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
	else:
		_check(spawn.position.is_finite(), "%s on-foot position is finite" % occupant.occupant_id)
		_check(not spawn.cover_label.is_empty(), "%s on-foot spawn names its cover area" % occupant.occupant_id)


func _count_actors(parent: Node) -> int:
	var count: int = 0
	for child: Node in parent.get_children():
		if child is Actor:
			count += 1
	return count


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
