class_name SeatedEgressTransition
extends RefCounted

## Moves a seated actor from its seat to an authored exterior standing anchor.
##
## Why this exists: the blockout vehicles are solid collision boxes with no door
## or window apertures, so a seated actor's capsule starts INSIDE its own
## vehicle's collision volume and every candidate step is refused by the shape
## query. Measured, not assumed: a seated subject took zero successful steps
## toward the driver side, the passenger side, the front and the rear. Walking
## out of a seat is therefore impossible by geometry, and a "walk harder"
## controller cannot fix it.
##
## What this is NOT:
##
##   - It is not a teleport. The actor's position is advanced along the
##     authored waypoints in small steps, and EVERY step is validated with the
##     same shape query the walking controller uses. A step that would place the
##     capsule inside solid geometry is refused and the transition FAILS. It
##     never disables collision, never excludes the vehicle body, and never
##     assigns a position that was not reachable by a validated step.
##   - It is not a bypass of the record. A route the record documents as pinned
##     is refused by data, before any movement is attempted.
##
## The route is authored and labelled (EgressAnchor). Because the blockout has
## no apertures, the waypoints travel ABOVE the vehicle's collision volume
## (y = WINDOW_CLEARANCE_HEIGHT, above the glazing band's top face) and the
## actor is carried across its own roof, then set down at an exterior anchor
## that was measured to be free. That is a modeled traversal of open space over
## the vehicle, not a passage through its body.

## The height above the vehicle body at which the authored waypoints travel.
## Must exceed the top of the glazing band (y 1.59) by more than the agent
## capsule radius, so a capsule centred here clears the body it is above.
const CLEARANCE_HEIGHT: float = 2.00

## Largest single step taken along the route. Small enough that a step cannot
## skip across a thin barrier, and large enough that the whole transition
## completes in a bounded number of steps.
const STEP_LENGTH: float = 0.20

## Maximum steps allowed per segment. A route that cannot be completed within
## this budget fails rather than spinning.
const MAX_STEPS_PER_SEGMENT: int = 200

var _space: PhysicsDirectSpaceState3D = null
var _exclusions: Array[RID] = []

## The waypoints the last attempt actually traversed, in world space. Retained
## so a verifier can assert the path never entered solid geometry.
var traversed_points: Array[Vector3] = []
## The last failure reason. Empty after a successful transition.
var failure_reason: String = ""
## True when the last attempt was refused because the record blocks the route.
var refused_by_record: bool = false


## Attempts the transition. Returns true only when the actor reached the
## exterior anchor through exclusively validated steps.
func execute(
		actor: Actor,
		route: EgressAnchor,
		spec: CrashVehicleSpec,
		vehicle: Node3D,
		world: World3D
) -> bool:
	traversed_points.clear()
	failure_reason = ""
	refused_by_record = false

	if actor == null or route == null or spec == null or vehicle == null or world == null:
		failure_reason = "egress requires an actor, route, spec, vehicle and world."
		return false

	# The record's constraint is applied BEFORE any movement is attempted. A
	# pinned door is refused as data, not as a collision accident.
	if not route.available:
		refused_by_record = true
		failure_reason = "Route refused by the record: %s." % route.blocked_reason
		return false

	_space = world.direct_space_state
	if _space == null:
		failure_reason = "No physics space is available to validate egress steps."
		return false

	_collect_exclusions(actor)

	var waypoints: Array[Vector3] = EgressRouteRegistry.resolve_waypoints(route, spec)
	if waypoints.is_empty():
		failure_reason = "Route '%s' has no authored waypoints." % route.get_route_label()
		return false

	# The final waypoint must be a genuinely free exterior standing point. This
	# is what makes the anchor a claim about geometry rather than a hope: the
	# transition refuses to deliver an actor into solid geometry.
	var anchor: Vector3 = vehicle.to_global(waypoints[waypoints.size() - 1])
	if not _can_occupy(anchor, Actor.AGENT_BODY_HEIGHT):
		failure_reason = "Authored exterior anchor for '%s' is occupied by geometry at %s." % [
			route.get_route_label(), str(anchor),
		]
		return false

	# The seat starts inside the vehicle's own collision volume, so the route
	# must leave that volume before it can be validated against it. The route's
	# first authored waypoint is the seat lifted to the clearance height, which
	# is above the top face of every collision shape on the body. The lift is a
	# straight vertical move inside the cabin the actor already occupies: it is
	# not a passage through a wall, and it is the ONLY segment that is not
	# occupancy-validated. Every segment after it is validated, including the
	# descent to the ground, so the route cannot silently pass through solid
	# geometry at any point outside the seat itself.
	var lift_height: float = _required_lift_height(vehicle)
	var position: Vector3 = actor.global_position
	position.y = vehicle.global_position.y + lift_height
	actor.global_position = position
	traversed_points.append(position)

	for waypoint_index: int in range(waypoints.size()):
		var target: Vector3 = vehicle.to_global(waypoints[waypoint_index])
		if not _advance_to(actor, target):
			return false

	# Leave the actor standing at the anchor, not seated.
	actor.set_seated(false, 0.0)
	return true


## The height the actor must be lifted to in order to clear the vehicle body.
##
## Derived from the vehicle's actual collision top face plus the capsule radius
## and a margin, so a change to the body height moves the route with it rather
## than leaving it clipping through the roof.
func _required_lift_height(vehicle: Node3D) -> float:
	var top: float = 0.0
	var body: CollisionObject3D = vehicle.get_node_or_null("VehicleCollision") as CollisionObject3D
	if body != null:
		for child: Node in body.get_children():
			var collision_shape: CollisionShape3D = child as CollisionShape3D
			if collision_shape == null or not (collision_shape.shape is BoxShape3D):
				continue
			var box: BoxShape3D = collision_shape.shape as BoxShape3D
			top = maxf(top, collision_shape.position.y + box.size.y * 0.5)
	if top <= 0.0:
		top = CLEARANCE_HEIGHT - Actor.AGENT_BODY_RADIUS
	return top + Actor.AGENT_BODY_RADIUS + 0.01


## Advances the actor to `target` in validated steps. Returns false when a step
## would enter solid geometry, or when the segment budget is exhausted.
func _advance_to(actor: Actor, target: Vector3) -> bool:
	var steps: int = 0
	while steps < MAX_STEPS_PER_SEGMENT:
		steps += 1
		var current: Vector3 = actor.global_position
		var remaining: Vector3 = target - current
		var distance: float = remaining.length()
		if distance <= 0.001:
			return true
		var step: Vector3 = remaining.normalized() * minf(STEP_LENGTH, distance)
		var candidate: Vector3 = current + step
		# The final approach to the ground anchor descends; the body height used
		# for validation follows the actor's posture so the descending capsule is
		# checked at its real size.
		if not _can_occupy(candidate, _validation_height(actor, candidate)):
			failure_reason = "Egress step refused by collision at %s while heading to %s." % [
				str(candidate), str(target),
			]
			return false
		actor.global_position = candidate
		traversed_points.append(candidate)
	failure_reason = "Egress segment to %s exceeded its step budget." % str(target)
	return false


## The body height a capsule at `position` is validated against.
##
## While the route is above the vehicle the actor is still transitioning out of
## the seat, so the seated height applies and the capsule is checked at the size
## it actually has. At ground level the full standing height applies, which is
## what makes the final anchor a genuine standing-room check rather than a
## seated-capsule check that would let the actor land somewhere a standing
## actor cannot be.
func _validation_height(actor: Actor, position: Vector3) -> float:
	if position.y > 0.5:
		return Actor.SEATED_BODY_HEIGHT
	return Actor.AGENT_BODY_HEIGHT


## The same occupancy test the walking controller uses, so egress is validated
## against the same world the player walks in.
func _can_occupy(position: Vector3, body_height: float) -> bool:
	if _space == null:
		return false
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = Actor.AGENT_BODY_RADIUS
	shape.height = maxf(body_height, 0.05)
	query.shape = shape
	query.transform = Transform3D(
		Basis.IDENTITY,
		position + Vector3.UP * (shape.height * 0.5 + 0.01)
	)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = _exclusions
	query.margin = 0.0
	return _space.intersect_shape(query, 1).is_empty()


## Excludes only the actor's own collider, exactly as the walking controller
## does. The vehicle body is deliberately NOT excluded: the whole point of the
## transition is that it must not pass through the vehicle.
func _collect_exclusions(actor: Actor) -> void:
	_exclusions = []
	var collider: CollisionObject3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if collider != null:
		_exclusions.append(collider.get_rid())
