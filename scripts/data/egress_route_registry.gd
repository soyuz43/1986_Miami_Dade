class_name EgressRouteRegistry
extends RefCounted

## Authored egress routes for every seat the crash scene actually occupies.
##
## Sourcing: docs/RESEARCH_crash.md and docs/RESEARCH_provenance_addendum.md.
##
## The subject vehicle is the only vehicle with a record-constrained route:
##
##   - Matix's driver door is documented as PINNED. Mireles (Source A) places
##     the pinned door on the driver's side, and the blockout models that
##     directly: the subject vehicle's driver edge is 8.65 and Manauzzi's east
##     edge is 8.60, a 0.05 m gap against a 0.30 m agent capsule radius, so the
##     driver-side standing point falls inside Manauzzi's footprint. Measured,
##     not assumed: the probe in logs/probe reports that point as occupied.
##     The driver-door route is therefore authored and marked UNAVAILABLE.
##   - Matix's actual exit route is DISPUTED. Source D (Firearms News) says he
##     "bailed out of the Monte Carlo on the passenger side"; the timeline's
##     existing Anderson-based crawl uses the driver-side window. This registry
##     does NOT assert driver-side as sourced. It offers the passenger-side
##     route the record does support and labels the vehicle-side geometry
##     MODELED.
##   - Platt's exit is CORROBORATED as the passenger window (Source D). His
##     authored flow already uses a scripted egress and is unchanged by this
##     slice; the route is registered here so the constraint is uniform.
##
## Every other occupied seat is MODELED: the record names the occupants and
## their vehicles, not the side they exited or the route they took.
##
## All geometry is MODELED. The blockout vehicles are solid collision boxes
## with no door or window apertures, so these waypoints are an authored
## transition, not a walkable opening. See docs/KNOWN_FIDELITY_GAPS.md gap 17.

## Height of the modeled window aperture, in vehicle-local space. Above the
## glazing band's top face, so a waypoint at this height is clear of the
## vehicle's own collision volume.
const WINDOW_CLEARANCE_HEIGHT: float = 2.00

## How far past the vehicle's side the exterior standing anchor sits, beyond
## the agent capsule radius. Measured free in the probe for every vehicle that
## has an open side.
const ANCHOR_SIDE_CLEARANCE: float = 0.35


static func build_routes() -> Array[EgressAnchor]:
	var routes: Array[EgressAnchor] = []

	routes.append(_subject_driver_door_pinned())
	routes.append(_subject_driver_passenger_window())
	routes.append(_subject_passenger_window())

	routes.append(_modeled_door(
		CrashRoster.VEHICLE_GROGAN_DOVE, SeatAnchor.SeatId.DRIVER, EgressAnchor.Route.PASSENGER_DOOR
	))
	routes.append(_modeled_door(
		CrashRoster.VEHICLE_GROGAN_DOVE, SeatAnchor.SeatId.FRONT_PASSENGER, EgressAnchor.Route.PASSENGER_DOOR
	))
	routes.append(_modeled_door(
		CrashRoster.VEHICLE_RISNER_ORRANTIA, SeatAnchor.SeatId.DRIVER, EgressAnchor.Route.PASSENGER_DOOR
	))
	routes.append(_modeled_door(
		CrashRoster.VEHICLE_RISNER_ORRANTIA, SeatAnchor.SeatId.FRONT_PASSENGER, EgressAnchor.Route.PASSENGER_DOOR
	))

	return routes


## Finds the route for a vehicle and seat, or null when none is authored.
static func find_route(vehicle_id: String, seat_id: int) -> EgressAnchor:
	var matches: Array[EgressAnchor] = find_routes(vehicle_id, seat_id)
	if matches.is_empty():
		return null
	return matches[0]


## Every authored route for a vehicle and seat, available or not.
##
## A seat can carry more than one route: the subject driver's seat carries both
## the pinned driver door the record documents as unusable and the
## passenger-side route the record does support. Returning all of them lets the
## caller apply the record's constraint to the route the player actually asked
## for, instead of letting whichever route happens to be listed first decide.
static func find_routes(vehicle_id: String, seat_id: int) -> Array[EgressAnchor]:
	var matches: Array[EgressAnchor] = []
	for route: EgressAnchor in build_routes():
		if route.vehicle_id == vehicle_id and route.seat_id == seat_id:
			matches.append(route)
	return matches


## The single usable route for a vehicle and seat, or null when the seat has no
## authored route or every authored route is blocked by the record.
static func find_available_route(vehicle_id: String, seat_id: int) -> EgressAnchor:
	for route: EgressAnchor in find_routes(vehicle_id, seat_id):
		if route.available:
			return route
	return null


## Selects the route a seated actor's movement input asks for.
##
## `local_direction` is the input direction in VEHICLE-LOCAL space, so the
## choice does not depend on how the vehicle happens to be rotated in the
## world. The route whose outward direction best matches the input is selected.
##
## A blocked route is returned rather than skipped when it is the best match.
## That is deliberate: when the player pushes toward a door the record documents
## as pinned, the answer must be "that door is pinned", not a silent reroute to
## the other side. Silently choosing a different exit would erase the
## constraint the record establishes.
##
## The tie-break is deliberately strict about what counts as "pushing toward" a
## side: the input must actually align with that side's outward direction. A
## purely forward or rearward input has no side, so it selects the usable route
## rather than declaring a pinned door the player did not ask for.
static func select_route_for_direction(
	vehicle_id: String,
	seat_id: int,
	local_direction: Vector3
) -> EgressAnchor:
	var matches: Array[EgressAnchor] = find_routes(vehicle_id, seat_id)
	if matches.is_empty():
		return null
	if local_direction.length_squared() <= 0.0001:
		# No direction to match against: fall back to the usable route, if any.
		return find_available_route(vehicle_id, seat_id)
	var normalized: Vector3 = local_direction.normalized()
	var best: EgressAnchor = null
	var best_alignment: float = -INF
	for route: EgressAnchor in matches:
		var alignment: float = _route_direction(route).dot(normalized)
		if alignment > best_alignment:
			best_alignment = alignment
			best = route
	# An input with no meaningful sideways component is not a request for a
	# particular door. Only an input that actually points at a side selects that
	# side's route, so a blocked door is reported only when it was asked for.
	if best_alignment < 0.5:
		return find_available_route(vehicle_id, seat_id)
	return best


## The outward horizontal direction a route leaves by, in vehicle-local space.
static func _route_direction(route: EgressAnchor) -> Vector3:
	match route.route:
		EgressAnchor.Route.DRIVER_DOOR, EgressAnchor.Route.DRIVER_WINDOW:
			return Vector3(-1.0, 0.0, 0.0)
		EgressAnchor.Route.PASSENGER_DOOR, EgressAnchor.Route.PASSENGER_WINDOW:
			return Vector3(1.0, 0.0, 0.0)
	return Vector3(0.0, 0.0, -1.0)


## The subject vehicle's driver-door route, which the record documents as pinned.
##
## Authored and marked unavailable so the constraint is visible in data. The
## egress transition must refuse it, which is what makes the pinned-door
## constraint enforceable rather than incidental.
static func _subject_driver_door_pinned() -> EgressAnchor:
	var route: EgressAnchor = EgressAnchor.new()
	route.vehicle_id = CrashRoster.VEHICLE_SUBJECT
	route.seat_id = SeatAnchor.SeatId.DRIVER
	route.route = EgressAnchor.Route.DRIVER_DOOR
	route.evidence = EgressAnchor.Evidence.CORROBORATED
	route.available = false
	route.blocked_reason = "driver door pinned by the adjacent vehicle"
	route.waypoints = _window_waypoints(-1.0)
	route.source_note = (
		"CORROBORATED: Mireles describes Platt behind 'the driver's side door, "
		+ "which was pinned in' (Source A). The blockout models the pinning "
		+ "directly: the subject driver edge is 8.65 and Manauzzi's east edge is "
		+ "8.60, a 0.05 m gap against a 0.30 m agent capsule radius, so the "
		+ "driver-side standing point falls inside Manauzzi's footprint. "
		+ "MODELED: the blockout geometry that produces that adjacency."
	)
	return route


## Matix's usable route.
##
## The record supports a passenger-side exit: Source D (Firearms News) says
## Matix "managed to open his door as far as possible and bailed out of the "
## Monte Carlo on the passenger side". The timeline's existing driver-side
## crawl conflicts with that, so the side is DISPUTED and this registry does
## not assert driver-side as sourced.
##
## The route's shape is MODELED. The blockout leaves a 0.05 m gap between the
## subject vehicle and the Cutlass, which cannot physically accommodate a
## person, so the authored route carries the actor over the vehicle's own roof
## to the open ground ahead of the pair rather than through the gap.
static func _subject_driver_passenger_window() -> EgressAnchor:
	var route: EgressAnchor = EgressAnchor.new()
	route.vehicle_id = CrashRoster.VEHICLE_SUBJECT
	route.seat_id = SeatAnchor.SeatId.DRIVER
	route.route = EgressAnchor.Route.PASSENGER_WINDOW
	route.evidence = EgressAnchor.Evidence.DISPUTED
	route.available = true
	route.waypoints = _over_roof_waypoints()
	route.source_note = (
		"DISPUTED side: Source D (Firearms News) says Matix 'bailed out of the "
		+ "Monte Carlo on the passenger side'; the timeline's Anderson-based "
		+ "crawl uses the driver-side window. Neither is silently selected. "
		+ "MODELED: the route shape. The 0.05 m subject/Cutlass gap cannot "
		+ "accommodate a person, so the authored route crosses the vehicle's own "
		+ "roof to open ground rather than passing through that gap."
	)
	return route


## Platt's documented exit.
##
## CORROBORATED as the passenger window by Source D. His authored flow already
## uses a scripted egress and is NOT changed by this slice; this entry exists so
## the constraint data is uniform across seated roles.
static func _subject_passenger_window() -> EgressAnchor:
	var route: EgressAnchor = EgressAnchor.new()
	route.vehicle_id = CrashRoster.VEHICLE_SUBJECT
	route.seat_id = SeatAnchor.SeatId.FRONT_PASSENGER
	route.route = EgressAnchor.Route.PASSENGER_WINDOW
	route.evidence = EgressAnchor.Evidence.CORROBORATED
	route.available = true
	route.waypoints = _window_waypoints(1.0)
	route.source_note = (
		"CORROBORATED: Platt 'had to exit the vehicle through the passenger side "
		+ "window, in the gap between the two vehicles' (Source D). MODELED: the "
		+ "blockout geometry. His existing scripted egress is unchanged by the "
		+ "seated-egress slice."
	)
	return route


## A MODELED side route for a seat the record does not constrain.
##
## The record names these occupants and their vehicles, not the side they left
## by, so the route is an implementation choice and is labelled as one.
static func _modeled_door(
	vehicle_id: String,
	seat_id: SeatAnchor.SeatId,
	route_kind: EgressAnchor.Route
) -> EgressAnchor:
	var route: EgressAnchor = EgressAnchor.new()
	route.vehicle_id = vehicle_id
	route.seat_id = seat_id
	route.route = route_kind
	route.evidence = EgressAnchor.Evidence.MODELED
	route.available = true
	route.waypoints = _window_waypoints(1.0)
	route.source_note = (
		"MODELED: the record names this occupant and vehicle but not the side "
		+ "they exited or the route they took."
	)
	return route


## Waypoints that carry an actor out through a side opening.
##
## `side` is -1 for the driver (left, -X) side and +1 for the passenger side.
## The waypoints are expressed in a normalized frame that `resolve_waypoints`
## scales to the vehicle's actual width and length, so a spec change moves the
## anchor with the geometry instead of leaving it inside a resized body.
static func _window_waypoints(side: float) -> Array[Vector3]:
	return [
		Vector3(side * 0.42, WINDOW_CLEARANCE_HEIGHT, -0.35),
		Vector3(side * 1.30, WINDOW_CLEARANCE_HEIGHT, -0.55),
	]


## Waypoints that carry an actor over the vehicle's own roof to open ground
## ahead of the vehicle.
##
## The subject vehicle's passenger side adjoins the Cutlass with a 0.05 m gap
## that cannot physically accommodate a person, so a passenger-side exit cannot
## land beside the vehicle. The measured free ground BEHIND the vehicle is used
## instead: the bottlebrush tree stands directly ahead of the nose (trunk front
## face at z -24.55, flush with the front bumper), so the forward ground is
## occupied, while local z >= +3.0 behind the vehicle measured free.
##
## The route is MODELED and is labelled DISPUTED at the registry level because
## the record disagrees about Matix's exit side.
static func _over_roof_waypoints() -> Array[Vector3]:
	return [
		Vector3(-0.42, WINDOW_CLEARANCE_HEIGHT, -0.35),
		Vector3(0.0, WINDOW_CLEARANCE_HEIGHT, -0.35),
		Vector3(0.0, WINDOW_CLEARANCE_HEIGHT, 1.30),
		Vector3(0.0, WINDOW_CLEARANCE_HEIGHT, 3.20),
	]


## Resolves an authored route's normalized waypoints against a vehicle's real
## dimensions.
##
## The normalized frame assumes the blockout's 1.90 m width and 4.90 m length.
## Scaling by the actual spec keeps an anchor outside the body if either
## dimension is ever changed, rather than letting a stale literal put the
## standing point inside a resized vehicle.
static func resolve_waypoints(
		route: EgressAnchor,
		spec: CrashVehicleSpec
) -> Array[Vector3]:
	var resolved: Array[Vector3] = []
	if route == null or spec == null:
		return resolved
	var width_scale: float = spec.width / CrashGeometry.VEHICLE_WIDTH
	var length_scale: float = spec.length / CrashGeometry.VEHICLE_LENGTH
	for waypoint: Vector3 in route.waypoints:
		resolved.append(Vector3(
			waypoint.x * width_scale,
			waypoint.y,
			waypoint.z * length_scale
		))
	# The standing anchor is placed outside the body by the measured clearance,
	# using the vehicle's real half-extents rather than the normalized ones.
	if not resolved.is_empty():
		var last: Vector3 = resolved[resolved.size() - 1]
		var outward: Vector3 = _outward_direction(resolved)
		var anchor: Vector3 = last + outward * ANCHOR_SIDE_CLEARANCE
		anchor.y = 0.0
		resolved.append(anchor)
	return resolved


## The horizontal direction the final authored segment travels.
##
## Derived from the authored waypoints rather than from a fixed axis, so a
## route that leaves rearward gets a rearward anchor and a route that leaves
## sideways gets a sideways one. Hardcoding an axis here would put a rearward
## route's anchor back at the vehicle's nose, which for the subject vehicle is
## exactly where the bottlebrush tree stands.
static func _outward_direction(waypoints: Array[Vector3]) -> Vector3:
	if waypoints.size() >= 2:
		var previous: Vector3 = waypoints[waypoints.size() - 2]
		var last: Vector3 = waypoints[waypoints.size() - 1]
		var travel: Vector3 = last - previous
		travel.y = 0.0
		if travel.length_squared() > 0.0001:
			return travel.normalized()
	if not waypoints.is_empty() and absf(waypoints[waypoints.size() - 1].x) > 0.01:
		return Vector3(signf(waypoints[waypoints.size() - 1].x), 0.0, 0.0)
	return Vector3(0.0, 0.0, -1.0)
