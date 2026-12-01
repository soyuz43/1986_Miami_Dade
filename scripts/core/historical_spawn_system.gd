class_name HistoricalSpawnSystem
extends RefCounted

## Instantiates the ten historical participants at their opening positions.
## The selected participant receives the first-person camera; the others are
## simple visible stand-ins so the player can understand the scene layout.

static func spawn_gunfight_actors(
		parent: Node3D,
		sequence: CrashSequence,
		selected_occupant_id: String
) -> Dictionary:
	var spawns: Array[HistoricalSpawn] = HistoricalSpawnLayout.build(
		HistoricalSpawnLayout.Phase.GUNFIGHT_OPENING
	)
	var actors: Array[Actor] = []
	var selected_actor: Actor = null
	var selected_spawn: HistoricalSpawn = null

	for spawn: HistoricalSpawn in spawns:
		var actor: Actor = Actor.new()
		actor.name = "Actor_%s" % spawn.occupant_id
		actor.profile = ActorProfileRegistry.get_profile(spawn.occupant_id)
		parent.add_child(actor)
		_apply_spawn_transform(actor, spawn, sequence)
		_apply_weapon_state(actor, spawn.occupant_id)
		actor.ensure_agent_collider()
		if spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
			actor.set_seated(true, 0.0)

		if spawn.occupant_id == selected_occupant_id:
			selected_actor = actor
			selected_spawn = spawn
		_add_actor_visual(actor)
		actors.append(actor)

	return {
		"actors": actors,
		"selected_actor": selected_actor,
		"selected_spawn": selected_spawn,
	}


static func clear_actors(parent: Node3D) -> void:
	for child: Node in parent.get_children():
		if child is Actor:
			parent.remove_child(child)
			child.free()


static func restore_gunfight_opening_spawns(actors: Array[Actor], sequence: CrashSequence) -> void:
	if sequence == null:
		return
	for spawn: HistoricalSpawn in HistoricalSpawnLayout.build(
		HistoricalSpawnLayout.Phase.GUNFIGHT_OPENING
	):
			for actor: Actor in actors:
				if actor.profile == null or actor.profile.actor_id != spawn.occupant_id:
					continue
				_apply_spawn_transform(actor, spawn, sequence)
				actor.reset_runtime_state()
				_apply_weapon_state(actor, spawn.occupant_id)
				actor.set_seated(spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT, 0.0)
				break


static func add_actor_visual(actor: Actor) -> void:
	if actor == null:
		return
	_add_actor_visual(actor)


static func remove_actor_visual(actor: Actor) -> void:
	if actor == null:
		return
	var visual_pivot: Node3D = actor.get_or_create_visual_pivot()
	visual_pivot.visible = false


static func _apply_spawn_transform(
		actor: Actor,
		spawn: HistoricalSpawn,
		sequence: CrashSequence
) -> void:
	if spawn.kind == HistoricalSpawn.Kind.VEHICLE_SEAT:
		actor.global_transform = sequence.get_seat_world_transform(
			spawn.occupant_id,
			HistoricalSpawnLayout.GUNFIGHT_OPENING_TIME
		)
		return
	actor.global_position = spawn.position
	actor.rotation.y = deg_to_rad(spawn.yaw_degrees)


static func _apply_weapon_state(actor: Actor, occupant_id: String) -> void:
	var occupant: SceneOccupant = CrashRoster.find_occupant(
		CrashRoster.build_occupants(),
		occupant_id
	)
	if occupant == null or not occupant.disarmed_by_crash:
		return
	if actor.profile != null and actor.profile.backup_weapon != null:
		actor.current_weapon = actor.profile.backup_weapon
		actor.current_ammo = maxi(actor.profile.backup_weapon.magazine_size, 0)
	else:
		actor.current_weapon = null
		actor.current_ammo = 0


static func _add_actor_visual(actor: Actor) -> void:
	var visual_pivot: Node3D = actor.get_or_create_visual_pivot()
	if visual_pivot is CharacterVisual:
		var visual: CharacterVisual = visual_pivot as CharacterVisual
		visual.visible = true
		visual.ensure_built()
		visual.configure(actor.profile)
		actor.sync_visual_state()
