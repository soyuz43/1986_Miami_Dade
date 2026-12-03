class_name ShotResolver
extends RefCounted

const DEFAULT_RANGE: float = 80.0


static func resolve(
		world: World3D,
		origin: Vector3,
		direction: Vector3,
		weapon: WeaponData,
		excluded_bodies: Array[RID] = [],
		shot_range: float = DEFAULT_RANGE,
		expected_target: Actor = null
	) -> LiveShotResult:
	var result: LiveShotResult = LiveShotResult.new()
	if world == null or weapon == null:
		result.reason = "Invalid shot request."
		return result
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin,
		origin + direction.normalized() * shot_range
	)
	query.collision_mask = 1
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = excluded_bodies
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		result.reason = "No target on ray."
		return result
	result.impact_position = hit.get("position", origin)
	var collider: Object = hit.get("collider") as Object
	var target: Actor = _actor_from_collider(collider)
	if target == null:
		result.blocked = true
		var collider_name: String = str(collider) if not collider is Node else str((collider as Node).name)
		var collider_node: Node = collider as Node
		while collider_node != null:
			if collider_node.name.ends_with("_car") or collider_node.name.ends_with("_vehicle"):
				collider_name = str(collider_node.name)
				break
			collider_node = collider_node.get_parent()
		result.reason = "Blocked by %s." % collider_name
		return result
	if expected_target != null and target != expected_target:
		result.blocked = true
		result.reason = "A non-target participant intercepted the shot."
		return result
	result.hit_success = true
	result.target_actor = target
	result.hit_location = _hit_location(target, hit.get("position", origin))
	result.damage = weapon.damage_base
	return result


static func _actor_from_collider(collider: Object) -> Actor:
	var node: Node = collider as Node
	while node != null:
		if node is Actor:
			return node as Actor
		node = node.get_parent()
	return null


static func _hit_location(target: Actor, world_position: Vector3) -> String:
	if target == null:
		return "TORSO"
	var local_position: Vector3 = target.to_local(world_position)
	if local_position.y >= target.get_body_height() - 0.30:
		return "HEAD"
	if local_position.y <= target.get_body_height() * 0.42:
		return "LIMB"
	return "TORSO"
