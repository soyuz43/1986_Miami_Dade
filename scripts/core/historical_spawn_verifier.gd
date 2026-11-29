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

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var sequence: CrashSequence = CrashSequence.new()
	sequence.auto_start = false
	sequence.set_process(false)
	get_tree().root.add_child(sequence)
	sequence.setup()

	var occupants: Array[SceneOccupant] = CrashRoster.build_occupants()
	var spawns: Array[HistoricalSpawn] = HistoricalSpawnLayout.build(
		HistoricalSpawnLayout.Phase.GUNFIGHT_OPENING
	)
	_check(spawns.size() == occupants.size(), "spawn count matches roster count")
	_check(spawns.size() == 10, "all ten historical participants have spawns")

	for occupant: SceneOccupant in occupants:
		_check_spawn(occupant, spawns, sequence)

	var result: Dictionary = HistoricalSpawnSystem.spawn_gunfight_actors(
		sequence,
		sequence,
		"michael_platt"
	)
	var actors: Array = result.get("actors", [])
	var selected_actor: Actor = result.get("selected_actor") as Actor
	_check(actors.size() == 10, "spawn system instantiates all ten actors")
	_check(selected_actor != null, "selected participant is returned for possession")
	if selected_actor != null:
		_check(selected_actor.profile != null, "selected participant has a profile")
		_check(selected_actor.current_weapon != null, "selected participant has a starting weapon")

	HistoricalSpawnSystem.clear_actors(sequence)
	_check(_count_actors(sequence) == 0, "spawn system clears actors cleanly")
	get_tree().root.remove_child(sequence)
	sequence.free()

	if _failures.is_empty():
		print("VERIFY: PASS - all ten historical spawns and player handoff are valid.")
		get_tree().quit(0)
		return

	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1)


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
