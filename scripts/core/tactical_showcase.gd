class_name TacticalShowcase
extends RefCounted

const SHOT_RANGE: float = 60.0
const MOVEMENT_LOG_INTERVAL: float = 0.75

var selected_actor: Actor = null
var target_actor: Actor = null
var intervention_log: Array[String] = []
var _last_logged_position: Vector3 = Vector3.ZERO


func start(parent: Node3D, actors: Array[Actor], selected: Actor) -> bool:
	clear_scene_objects()
	intervention_log.clear()
	selected_actor = selected
	target_actor = _find_nearest_opponent(actors, selected)
	if selected_actor == null or target_actor == null:
		return false

	_last_logged_position = selected_actor.global_position
	_record("START POSITION: (%.1f, %.1f, %.1f)." % [
		_last_logged_position.x,
		_last_logged_position.y,
		_last_logged_position.z,
	])
	if selected_actor.current_weapon == null and selected_actor.profile != null:
		selected_actor.current_weapon = selected_actor.profile.starting_weapon
		selected_actor.current_ammo = selected_actor.current_weapon.magazine_size if selected_actor.current_weapon != null else 0
		_record("MODELED LOADOUT: assigned %s; this differs from the post-crash historical equipment state." % _weapon_name())
	else:
		_record("LOADOUT: %s, %d rounds." % [_weapon_name(), selected_actor.current_ammo])
	_record("MODELED SCENARIO: %s is the opposing target; other participants with authored routes follow the source-labeled movement timeline. NPC combat is disabled." % _actor_name(target_actor))
	_record("NO SYNTHETIC COVER: scene geometry remains unobstructed by tactical-only barriers.")
	return true


func record_movement(position: Vector3) -> void:
	if selected_actor == null or position.distance_to(_last_logged_position) < MOVEMENT_LOG_INTERVAL:
		return
	_last_logged_position = position
	_record("MOVE: position (%.1f, %.1f, %.1f)." % [position.x, position.y, position.z])


func clear_scene_objects() -> void:
	selected_actor = null
	target_actor = null


func fire(camera: Camera3D) -> void:
	if selected_actor == null or camera == null:
		return
	if selected_actor.current_weapon == null:
		_record("SHOT DENIED: no weapon equipped.")
		return
	if selected_actor.current_ammo <= 0:
		_record("SHOT DENIED: empty; press R to reload.")
		return

	selected_actor.current_ammo -= 1
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_transform.basis.z
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin,
		origin + direction * SHOT_RANGE
	)
	query.collision_mask = 1
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var excluded_bodies: Array[RID] = []
	var player_collider: CollisionObject3D = selected_actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if player_collider != null:
		excluded_bodies.append(player_collider.get_rid())
	query.exclude = excluded_bodies
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_record("SHOT: MISS; no modeled collider on the ray. Ammo %d." % selected_actor.current_ammo)
		return

	var collider: Object = hit.get("collider") as Object
	var hit_actor: Actor = _actor_from_collider(collider)
	if hit_actor != null:
		var health_before: float = hit_actor.current_health
		hit_actor.take_damage(selected_actor.current_weapon.damage_base, "TORSO")
		_record("SHOT: HIT %s for %.1f modeled damage; health %.1f -> %.1f; ammo %d." % [
			_actor_name(hit_actor),
			selected_actor.current_weapon.damage_base,
			health_before,
			hit_actor.current_health,
			selected_actor.current_ammo,
		])
		return
	_record("SHOT: BLOCKED by %s; ammo %d." % [str(collider), selected_actor.current_ammo])


func reload() -> void:
	if selected_actor == null or selected_actor.current_weapon == null:
		_record("RELOAD DENIED: no weapon equipped.")
		return
	if selected_actor.reload_weapon():
		_record("RELOAD: %s; %d rounds." % [_weapon_name(), selected_actor.current_ammo])
	else:
		_record("RELOAD DENIED: actor cannot reload in the current state.")


func get_status_text() -> String:
	if selected_actor == null or target_actor == null:
		return "Tactical run unavailable."
	return "MODELED TACTICAL RUN  |  %s: %d rounds  |  Target %s: %.0f health" % [
		_weapon_name(),
		selected_actor.current_ammo,
		_actor_name(target_actor),
		target_actor.current_health,
	]


func get_log_text(max_lines: int = 6) -> String:
	var first_line: int = maxi(intervention_log.size() - max_lines, 0)
	return "PLAYER INTERVENTIONS (SEPARATE FROM BASELINE)\n%s" % "\n".join(intervention_log.slice(first_line))


func _find_nearest_opponent(actors: Array[Actor], selected: Actor) -> Actor:
	if selected == null or selected.profile == null:
		return null
	var nearest: Actor = null
	var nearest_distance: float = INF
	for actor: Actor in actors:
		if actor == selected or actor.profile == null:
			continue
		if actor.profile.faction == selected.profile.faction:
			continue
		var distance: float = selected.global_position.distance_squared_to(actor.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = actor
	return nearest


func _actor_from_collider(collider: Object) -> Actor:
	var node: Node = collider as Node
	while node != null:
		if node is Actor:
			return node as Actor
		node = node.get_parent()
	return null


func _record(description: String) -> void:
	intervention_log.append("[%02d] %s" % [intervention_log.size() + 1, description])


func _weapon_name() -> String:
	if selected_actor == null or selected_actor.current_weapon == null:
		return "No weapon"
	return selected_actor.current_weapon.display_name


func _actor_name(actor: Actor) -> String:
	if actor == null:
		return "Unknown actor"
	if actor.profile != null and not actor.profile.display_name.is_empty():
		return actor.profile.display_name
	return actor.name
