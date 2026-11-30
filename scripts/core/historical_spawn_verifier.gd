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
		print("VERIFY: PASS - all ten historical spawns and player handoff are valid.")
		get_tree().quit(0)
		return

	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)


func _check_handoff(scene: CrashScene, occupant: SceneOccupant, handoff_name: String) -> void:
	var context: String = "%s %s" % [occupant.occupant_id, handoff_name]
	var selected_actor: Actor = scene._selected_actor
	_check(scene._player_active, "%s activates first-person possession" % context)
	_check(selected_actor != null, "%s creates the selected actor" % context)
	_check(_count_actors(scene) == CrashRoster.build_occupants().size(), "%s creates all historical participants" % context)
	if selected_actor == null:
		return
	_check(selected_actor.profile != null, "%s actor has a profile" % context)
	if selected_actor.profile != null:
		_check(selected_actor.profile.actor_id == occupant.occupant_id, "%s actor matches the selected role" % context)
	_check(scene._first_person.actor == selected_actor, "%s controller possesses the selected actor" % context)
	_check(scene._first_person.active, "%s enables the first-person controller" % context)
	_check(scene.camera.current, "%s keeps the player camera current" % context)
	var expected_camera_position: Vector3 = selected_actor.global_position + Vector3(0.0, scene._first_person.eye_height, 0.0)
	_check(scene.camera.global_position.is_equal_approx(expected_camera_position), "%s places the camera at the selected actor" % context)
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
