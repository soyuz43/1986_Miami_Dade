class_name HistoricalSpawnSystem
extends RefCounted

## Instantiates the ten historical participants at their opening positions.
## The selected participant receives the first-person camera; the others are
## simple visible stand-ins so the player can understand the scene layout.

const BODY_HEIGHT: float = 1.70
const BODY_RADIUS: float = 0.30
const HEAD_HEIGHT: float = 1.62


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
		else:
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
	for child: Node in visual_pivot.get_children():
		if child.name in ["Body", "Head", "Name", "Weapon"]:
			visual_pivot.remove_child(child)
			child.free()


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
	var existing_body: MeshInstance3D = visual_pivot.get_node_or_null("Body") as MeshInstance3D
	if existing_body != null and not existing_body.has_meta("temporary_death_standin"):
		return
	if existing_body != null:
		visual_pivot.remove_child(existing_body)
		existing_body.free()

	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	var body_mesh: CapsuleMesh = CapsuleMesh.new()
	body_mesh.radius = BODY_RADIUS
	body_mesh.height = actor.get_body_height()
	body.mesh = body_mesh
	body.position.y = actor.get_body_height() * 0.5 - Actor.VISUAL_PIVOT_HEIGHT
	body.material_override = _make_material(_faction_color(actor.profile))
	visual_pivot.add_child(body)

	var head: MeshInstance3D = MeshInstance3D.new()
	head.name = "Head"
	var head_mesh: SphereMesh = SphereMesh.new()
	head_mesh.radius = 0.18
	head_mesh.height = 0.36
	head.mesh = head_mesh
	head.position.y = minf(HEAD_HEIGHT, actor.get_body_height() - 0.10) - Actor.VISUAL_PIVOT_HEIGHT
	head.material_override = _make_material(Color(0.64, 0.46, 0.34))
	visual_pivot.add_child(head)

	var label: Label3D = Label3D.new()
	label.name = "Name"
	label.text = actor.profile.display_name
	label.font_size = 24
	label.outline_size = 6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = actor.get_body_height() + 0.35 - Actor.VISUAL_PIVOT_HEIGHT
	visual_pivot.add_child(label)

	if actor.current_weapon != null:
		var weapon: MeshInstance3D = MeshInstance3D.new()
		weapon.name = "Weapon"
		var weapon_mesh: BoxMesh = BoxMesh.new()
		weapon_mesh.size = Vector3(0.12, 0.12, 0.62)
		weapon.mesh = weapon_mesh
		weapon.position = Vector3(0.34, actor.get_body_height() * 0.66 - Actor.VISUAL_PIVOT_HEIGHT, -0.32)
		weapon.material_override = _make_material(Color(0.08, 0.08, 0.08))
		visual_pivot.add_child(weapon)


static func _faction_color(profile: ActorProfile) -> Color:
	if profile == null:
		return Color(0.35, 0.35, 0.35)
	if profile.faction == ActorProfile.Faction.FBI:
		return Color(0.08, 0.16, 0.30)
	return Color(0.38, 0.31, 0.18)


static func _make_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
