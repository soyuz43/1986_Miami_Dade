class_name ShotResolver
extends RefCounted

const DEFAULT_RANGE: float = 80.0
const MAX_BARRIER_COUNT: int = 3
const BARRIER_DENSITY_META: StringName = &"barrier_density"
const BARRIER_MATERIAL_META: StringName = &"barrier_material"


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
	var ray_exclusions: Array[RID] = excluded_bodies.duplicate()
	var penetration_remaining: float = weapon.penetration_power
	var penetrating_damage: float = weapon.damage_base
	var barrier_count: int = 0
	for _cast_index: int in range(MAX_BARRIER_COUNT + 1):
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			origin,
			origin + direction.normalized() * shot_range
		)
		query.collision_mask = 1
		query.collide_with_areas = true
		query.collide_with_bodies = true
		query.exclude = ray_exclusions
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		if hit.is_empty():
			result.reason = "No target on ray."
			return result
		result.impact_position = hit.get("position", origin)
		var collider: Object = hit.get("collider") as Object
		var target: Actor = _actor_from_collider(collider)
		if target != null:
			if expected_target != null and target != expected_target:
				result.blocked = true
				result.reason = "A non-target participant intercepted the shot."
				return result
			result.hit_success = true
			result.target_actor = target
			result.hit_location = _hit_location(target, hit.get("position", origin))
			result.damage = penetrating_damage
			result.penetration_remaining = penetration_remaining
			return result

		var barrier: Dictionary = _barrier_metadata(collider)
		if barrier.is_empty():
			result.blocked = true
			result.barrier_material = ""
			result.reason = "Blocked by %s." % _collider_name(collider)
			return result
		var material: String = str(barrier["material"])
		result.barrier_material = material
		if barrier_count >= MAX_BARRIER_COUNT:
			result.blocked = true
			result.reason = "Blocked by %s: maximum penetrable barrier count reached." % material
			return result
		var barrier_result: ShotResult = BallisticSolver.resolve_barrier(
			weapon,
			float(barrier["density"]),
			penetration_remaining
		)
		if not barrier_result.hit_success:
			result.blocked = true
			result.reason = "Blocked by %s (insufficient penetration)." % material
			return result
		penetration_remaining = barrier_result.penetration_remaining
		penetrating_damage = barrier_result.final_damage
		var collision_object: CollisionObject3D = collider as CollisionObject3D
		if collision_object == null:
			result.blocked = true
			result.reason = "Blocked by %s (barrier has no collision body)." % material
			return result
		ray_exclusions.append(collision_object.get_rid())
		barrier_count += 1
	result.blocked = true
	result.reason = "Blocked after maximum barrier continuation count."
	return result


static func _barrier_metadata(collider: Object) -> Dictionary:
	if collider == null or not collider.has_meta(BARRIER_DENSITY_META) \
		or not collider.has_meta(BARRIER_MATERIAL_META):
		return {}
	var density: Variant = collider.get_meta(BARRIER_DENSITY_META)
	var material: Variant = collider.get_meta(BARRIER_MATERIAL_META)
	if typeof(density) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(density)) \
		or float(density) < 0.0 or str(material).strip_edges().is_empty():
		return {}
	return {"density": float(density), "material": str(material)}


static func _collider_name(collider: Object) -> String:
	var collider_name: String = str(collider) if not collider is Node else str((collider as Node).name)
	var collider_node: Node = collider as Node
	while collider_node != null:
		if collider_node.name.ends_with("_car") or collider_node.name.ends_with("_vehicle"):
			collider_name = str(collider_node.name)
			break
		collider_node = collider_node.get_parent()
	return collider_name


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
