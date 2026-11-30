class_name TacticalShowcase
extends RefCounted

const TARGET_BODY_HEIGHT: float = 1.70
const TARGET_BODY_RADIUS: float = 0.30
const COVER_DISTANCE: float = 1.8
const COVER_WIDTH: float = 2.4
const COVER_HEIGHT: float = 1.9
const COVER_DEPTH: float = 0.36
const SHOT_RANGE: float = 60.0
const MOVEMENT_LOG_INTERVAL: float = 0.75

var selected_actor: Actor = null
var target_actor: Actor = null
var cover_body: StaticBody3D = null
var target_hitbox: Area3D = null
var intervention_log: Array[String] = []
var _last_logged_position: Vector3 = Vector3.ZERO


func start(parent: Node3D, actors: Array[Actor], selected: Actor) -> bool:
	clear_scene_objects()
	intervention_log.clear()
	selected_actor = selected
	target_actor = _find_nearest_opponent(actors, selected)
	if selected_actor == null or target_actor == null:
		return false

	_add_target_hitbox()
	_add_cover(parent)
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
	_record("MODELED SCENARIO: %s is a stationary opposing target; other participants remain static." % _actor_name(target_actor))
	_record("MODELED COVER: temporary collision-backed barrier; its placement is not a historical claim.")
	return true


func record_movement(position: Vector3) -> void:
	if selected_actor == null or position.distance_to(_last_logged_position) < MOVEMENT_LOG_INTERVAL:
		return
	_last_logged_position = position
	_record("MOVE: position (%.1f, %.1f, %.1f)." % [position.x, position.y, position.z])


func clear_scene_objects() -> void:
	if cover_body != null and is_instance_valid(cover_body):
		if cover_body.get_parent() != null:
			cover_body.get_parent().remove_child(cover_body)
		cover_body.free()
	if target_hitbox != null and is_instance_valid(target_hitbox):
		if target_hitbox.get_parent() != null:
			target_hitbox.get_parent().remove_child(target_hitbox)
		target_hitbox.free()
	cover_body = null
	target_hitbox = null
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
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_record("SHOT: MISS; no modeled collider on the ray. Ammo %d." % selected_actor.current_ammo)
		return

	var collider: Object = hit.get("collider") as Object
	if collider == target_hitbox:
		var health_before: float = target_actor.current_health
		target_actor.take_damage(selected_actor.current_weapon.damage_base, "TORSO")
		_record("SHOT: HIT %s for %.1f modeled damage; health %.1f -> %.1f; ammo %d." % [
			_actor_name(target_actor),
			selected_actor.current_weapon.damage_base,
			health_before,
			target_actor.current_health,
			selected_actor.current_ammo,
		])
		return
	if collider == cover_body:
		_record("SHOT: BLOCKED by modeled cover; ammo %d." % selected_actor.current_ammo)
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


func _add_target_hitbox() -> void:
	target_hitbox = Area3D.new()
	target_hitbox.name = "TacticalTargetHitbox"
	target_hitbox.collision_layer = 1
	target_hitbox.collision_mask = 0
	target_hitbox.monitoring = false
	target_actor.add_child(target_hitbox)
	var collision: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = TARGET_BODY_RADIUS
	capsule.height = TARGET_BODY_HEIGHT
	collision.shape = capsule
	collision.position.y = TARGET_BODY_HEIGHT * 0.5
	target_hitbox.add_child(collision)


func _add_cover(parent: Node3D) -> void:
	var line: Vector3 = target_actor.global_position - selected_actor.global_position
	line.y = 0.0
	var distance: float = line.length()
	var direction: Vector3 = line.normalized() if distance > 0.01 else Vector3.FORWARD
	var yaw: float = atan2(-direction.x, -direction.z)
	var cover_offset: float = minf(COVER_DISTANCE, maxf(distance * 0.4, 0.6))
	var center: Vector3 = selected_actor.global_position + direction * cover_offset
	center.y = COVER_HEIGHT * 0.5

	cover_body = StaticBody3D.new()
	cover_body.name = "ModeledTacticalCover"
	cover_body.collision_layer = 1
	cover_body.collision_mask = 1
	cover_body.position = center
	cover_body.rotation.y = yaw
	parent.add_child(cover_body)

	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(COVER_WIDTH, COVER_HEIGHT, COVER_DEPTH)
	mesh_instance.mesh = mesh
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.43, 0.42, 0.38)
	material.roughness = 0.95
	mesh_instance.material_override = material
	cover_body.add_child(mesh_instance)

	var collision: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = mesh.size
	collision.shape = box
	cover_body.add_child(collision)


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
