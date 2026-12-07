class_name ShotResolver
extends RefCounted

const DEFAULT_RANGE: float = 80.0
const MAX_BARRIER_COUNT: int = 3
const BARRIER_DENSITY_META: StringName = &"barrier_density"
const BARRIER_MATERIAL_META: StringName = &"barrier_material"

## Longest chord cast between two successive analytical positions, in metres.
##
## A segmented raycast cannot tunnel through a solid: the chord between two
## points on the trajectory crosses any closed volume the true path crosses,
## except where curvature lets the chord cut a corner. The bound that matters
## is therefore the sagitta of the parabolic path over one chord, which is
## approximately drop * (segment / range)^2. In the worst case this project
## models — a 274 m/s handgun over the full 80 m range, which drops ~0.41 m —
## a 2 m chord deviates ~0.26 mm from the true path. The thinnest barrier in
## the scene is the 0.25 m test slab, three orders of magnitude thicker, so a
## 2 m segment cannot skip a barrier.
##
## The segment is long rather than short on purpose: at CQB the trajectory is
## flat to within millimetres, so finer stepping buys no accuracy and costs
## raycasts linearly. See `resolve_projectile()` for the measured count.
const MAX_SEGMENT_LENGTH: float = 2.0

## Hard ceiling on modelled flight time, seconds. A round that has not struck
## anything by now is reported as expired rather than marched forever.
const MAX_FLIGHT_TIME: float = 3.0


static func resolve(
		world: World3D,
		origin: Vector3,
		direction: Vector3,
		weapon: WeaponData,
		excluded_bodies: Array[RID] = [],
		shot_range: float = DEFAULT_RANGE,
		expected_target: Actor = null
	) -> LiveShotResult:
	## A weapon that carries modelled ballistics resolves through the
	## time-of-flight projectile path. A weapon without them keeps the original
	## instant-hit behaviour, so a synthetic weapon built by a verifier is not
	## silently reinterpreted as a zero-velocity round.
	if world != null and weapon != null:
		var trajectory: ProjectileTrajectory = ProjectileTrajectory.from_weapon(
			origin, direction, weapon
		)
		if trajectory != null:
			return resolve_projectile(
				world, trajectory, weapon, excluded_bodies, shot_range, expected_target
			)
	return _resolve_instant(
		world, origin, direction, weapon, excluded_bodies, shot_range, expected_target
	)


## Resolves a round by walking its analytical trajectory and casting one short
## ray per segment.
##
## IMPACT IS RESOLVED AT FIRE TIME. The whole flight is computed synchronously
## and the resulting hit is applied immediately; `flight_time` is recorded on
## the result so the tracer can pace the visual. This is a deliberate
## simplification: the historical director resolves beats synchronously and
## the beat log's determinism depends on that ordering. At CQB time of flight
## (~0.03 s) the visual/simulation desync is imperceptible.
##
## Worst case raycast count per shot is
## `ceil(range / MAX_SEGMENT_LENGTH) * (MAX_BARRIER_COUNT + 1)`. With the
## default 80 m range that is 40 segments; a segment only pays for extra casts
## when it actually strikes penetrable barriers, and the barrier walk is capped
## at MAX_BARRIER_COUNT, so the real ceiling is 40 casts for a shot that flies
## the full range in open air and 40 * 4 only for a pathological shot that
## strikes three penetrable barriers in every single segment. The measured
## count is reported per shot as `raycast_count`.
static func resolve_projectile(
		world: World3D,
		trajectory: ProjectileTrajectory,
		weapon: WeaponData,
		excluded_bodies: Array[RID] = [],
		shot_range: float = DEFAULT_RANGE,
		expected_target: Actor = null
	) -> LiveShotResult:
	var result: LiveShotResult = LiveShotResult.new()
	if world == null or trajectory == null or weapon == null:
		result.reason = "Invalid shot request."
		return result
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var ray_exclusions: Array[RID] = excluded_bodies.duplicate()
	var penetration_remaining: float = weapon.penetration_power
	var barrier_reduced_damage: float = weapon.damage_base
	var barrier_count: int = 0

	# The trajectory's path length is measured along the launch direction, which
	# is exactly what `shot_range` bounds, so flight time follows directly from
	# the range without marching.
	var max_flight_time: float = minf(
		trajectory.get_time_at_path_length(shot_range), MAX_FLIGHT_TIME
	)
	var time_step: float = MAX_SEGMENT_LENGTH / maxf(trajectory.muzzle_velocity, 1.0)
	var max_steps: int = int(ceil(max_flight_time / maxf(time_step, 0.000001)))
	if max_steps < 1:
		max_steps = 1

	for step_index: int in range(1, max_steps + 1):
		var time_prev: float = float(step_index - 1) * time_step
		var time_curr: float = float(step_index) * time_step
		if time_curr > max_flight_time:
			time_curr = max_flight_time
		var position_prev: Vector3 = trajectory.get_position_at_time(time_prev)
		var position_curr: Vector3 = trajectory.get_position_at_time(time_curr)

		# One segment, walked through up to MAX_BARRIER_COUNT penetrable
		# barriers. A barrier that is penetrated is excluded and the same
		# segment is cast again, so a barrier immediately in front of an actor
		# still resolves within one step.
		var segment_barriers: int = 0
		while true:
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
				position_prev, position_curr
			)
			query.collision_mask = 1
			query.collide_with_areas = true
			query.collide_with_bodies = true
			query.exclude = ray_exclusions
			result.raycast_count += 1
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				break
			var hit_position: Vector3 = hit.get("position", position_curr)
			var impact_time: float = _impact_time(
				trajectory, position_prev, position_curr, time_prev, time_curr, hit_position
			)
			var collider: Object = hit.get("collider") as Object
			result.impact_position = hit_position
			result.impact_shape_name = _shape_node_name(collider, hit)
			result.impact_collider_name = _collider_name(collider)
			result.flight_time = impact_time
			result.impact_speed = trajectory.get_speed_at_time(impact_time)
			result.energy_factor = trajectory.get_energy_factor_at_time(impact_time)
			var target: Actor = _actor_from_collider(collider)
			if target != null:
				if expected_target != null and target != expected_target:
					# The round reached a participant, not a barrier, so no
					# barrier material belongs on this result.
					result.barrier_material = ""
					result.blocked = true
					result.reason = "A non-target participant intercepted the shot."
					return result
				result.hit_success = true
				result.target_actor = target
				result.hit_location = _hit_location(target, hit_position)
				result.damage = barrier_reduced_damage * result.energy_factor
				result.penetration_remaining = penetration_remaining
				return result

			var barrier: Dictionary = _barrier_metadata(collider, hit)
			if barrier.is_empty():
				result.blocked = true
				result.barrier_material = ""
				result.reason = "Blocked by %s." % _collider_name(collider)
				return result
			# Record the barrier's shape before the walk continues, so a
			# penetrated barrier stays identifiable even though the round goes
			# on to strike an actor and overwrite `impact_shape_name`.
			result.barrier_shape_name = result.impact_shape_name
			var material: String = str(barrier["material"])
			if barrier_count >= MAX_BARRIER_COUNT or segment_barriers >= MAX_BARRIER_COUNT:
				result.barrier_material = material
				result.blocked = true
				result.reason = "Blocked by %s: maximum penetrable barrier count reached." % material
				return result
			var barrier_result: ShotResult = BallisticSolver.resolve_barrier(
				weapon,
				float(barrier["density"]),
				penetration_remaining
			)
			if not barrier_result.hit_success:
				result.barrier_material = material
				result.blocked = true
				result.reason = "Blocked by %s (insufficient penetration)." % material
				return result
			penetration_remaining = barrier_result.penetration_remaining
			barrier_reduced_damage = barrier_result.final_damage
			var collision_object: CollisionObject3D = collider as CollisionObject3D
			if collision_object == null:
				result.barrier_material = material
				result.blocked = true
				result.reason = "Blocked by %s (barrier has no collision body)." % material
				return result
			ray_exclusions.append(collision_object.get_rid())
			barrier_count += 1
			segment_barriers += 1

	result.expired = true
	result.blocked = false
	result.hit_success = false
	result.impact_position = trajectory.get_position_at_time(max_flight_time)
	result.flight_time = max_flight_time
	result.impact_speed = trajectory.get_speed_at_time(max_flight_time)
	result.energy_factor = trajectory.get_energy_factor_at_time(max_flight_time)
	result.reason = "No target on trajectory."
	return result


## Time at which the projectile reached `hit_position`, by linear interpolation
## along the chord. The chord is straight and the path is nearly so, so this is
## accurate to the sagitta bound documented on MAX_SEGMENT_LENGTH.
static func _impact_time(
		trajectory: ProjectileTrajectory,
		position_prev: Vector3,
		position_curr: Vector3,
		time_prev: float,
		time_curr: float,
		hit_position: Vector3
) -> float:
	var chord: float = position_prev.distance_to(position_curr)
	if chord <= 0.0:
		return time_curr
	var fraction: float = clampf(
		position_prev.distance_to(hit_position) / chord, 0.0, 1.0
	)
	return lerpf(time_prev, time_curr, fraction)


## Name of the collision shape node the ray struck, or "" when it cannot be
## identified. Guards use this to assert WHICH band they hit, so a drop that
## shifts a ray across a band boundary fails loudly instead of silently
## reporting the other band's damage.
static func _shape_node_name(collider: Object, hit: Dictionary) -> String:
	var body: CollisionObject3D = collider as CollisionObject3D
	if body == null or hit.is_empty() or not hit.has("shape"):
		return ""
	var shape_index: int = int(hit.get("shape", -1))
	if shape_index < 0:
		return ""
	var owner_id: int = body.shape_find_owner(shape_index)
	if owner_id < 0:
		return ""
	var shape_owner: Object = body.shape_owner_get_owner(owner_id)
	if not (shape_owner is Node):
		return ""
	return str((shape_owner as Node).name)


## Original instant-hit resolution, retained for weapons that carry no modelled
## ballistics. Behaviour is unchanged.
static func _resolve_instant(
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
				# The round reached a participant, not a barrier, so no
				# barrier material belongs on this result. `impact_position`
				# is the participant's own surface, and the presentation path
				# would otherwise play the cue of a barrier the ray merely
				# passed through earlier in the walk.
				result.barrier_material = ""
				result.blocked = true
				result.reason = "A non-target participant intercepted the shot."
				return result
			result.hit_success = true
			result.target_actor = target
			result.hit_location = _hit_location(target, hit.get("position", origin))
			result.damage = penetrating_damage
			result.penetration_remaining = penetration_remaining
			return result

		var barrier: Dictionary = _barrier_metadata(collider, hit)
		if barrier.is_empty():
			result.blocked = true
			result.barrier_material = ""
			result.reason = "Blocked by %s." % _collider_name(collider)
			return result
		var material: String = str(barrier["material"])
		if barrier_count >= MAX_BARRIER_COUNT:
			# The barrier that actually stopped the round owns the material.
			result.barrier_material = material
			result.blocked = true
			result.reason = "Blocked by %s: maximum penetrable barrier count reached." % material
			return result
		var barrier_result: ShotResult = BallisticSolver.resolve_barrier(
			weapon,
			float(barrier["density"]),
			penetration_remaining
		)
		if not barrier_result.hit_success:
			# The barrier that actually stopped the round owns the material.
			result.barrier_material = material
			result.blocked = true
			result.reason = "Blocked by %s (insufficient penetration)." % material
			return result
		penetration_remaining = barrier_result.penetration_remaining
		penetrating_damage = barrier_result.final_damage
		var collision_object: CollisionObject3D = collider as CollisionObject3D
		if collision_object == null:
			result.barrier_material = material
			result.blocked = true
			result.reason = "Blocked by %s (barrier has no collision body)." % material
			return result
		ray_exclusions.append(collision_object.get_rid())
		barrier_count += 1
	result.blocked = true
	result.reason = "Blocked after maximum barrier continuation count."
	return result


## Reads a barrier's density and material.
##
## The material is a property of the collision BODY, because the presentation
## path and the cover-impact verifier both key their cue on it and no collider
## may emit a material that has no cue.
##
## The density may be overridden per SHAPE. A single vehicle body carries a
## steel lower body and a glazed greenhouse as two CollisionShape3D children,
## and Godot's `intersect_ray` reports which shape the ray struck. Reading the
## density from that shape lets the glazing be defeatable by birdshot while the
## steel band still blocks it, without adding, removing, or moving any
## collider and without changing any layer or mask.
##
## A shape that declares no density falls back to the body's density, so a
## collider built without per-shape metadata behaves exactly as before.
static func _barrier_metadata(collider: Object, hit: Dictionary = {}) -> Dictionary:
	if collider == null or not collider.has_meta(BARRIER_DENSITY_META) \
		or not collider.has_meta(BARRIER_MATERIAL_META):
		return {}
	var density: Variant = _shape_density_override(collider, hit)
	if density == null:
		density = collider.get_meta(BARRIER_DENSITY_META)
	var material: Variant = collider.get_meta(BARRIER_MATERIAL_META)
	if typeof(density) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(density)) \
		or float(density) < 0.0 or str(material).strip_edges().is_empty():
		return {}
	return {"density": float(density), "material": str(material)}


## Returns the density declared by the specific shape the ray struck, or null
## when that shape declares none or cannot be identified.
static func _shape_density_override(collider: Object, hit: Dictionary) -> Variant:
	var body: CollisionObject3D = collider as CollisionObject3D
	if body == null or hit.is_empty():
		return null
	if not hit.has("shape"):
		return null
	var shape_index: int = int(hit.get("shape", -1))
	if shape_index < 0:
		return null
	var owner_id: int = body.shape_find_owner(shape_index)
	if owner_id < 0:
		return null
	var shape_owner: Object = body.shape_owner_get_owner(owner_id)
	if not (shape_owner is Node):
		return null
	var shape_node: Node = shape_owner as Node
	if not shape_node.has_meta(BARRIER_DENSITY_META):
		return null
	return shape_node.get_meta(BARRIER_DENSITY_META)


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
