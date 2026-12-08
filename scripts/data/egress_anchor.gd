class_name EgressAnchor
extends Resource

## An authored route by which a seated occupant leaves a vehicle.
##
## This is NOT a generic door-walk. The blockout vehicles are solid collision
## boxes with no door or window apertures (see docs/KNOWN_FIDELITY_GAPS.md gap
## 17), so no amount of walking input can carry an actor from a seat to the
## exterior: the seat capsule starts inside its own vehicle's collision volume
## and every candidate step is refused. An egress route is therefore an
## authored, explicitly labelled transition.
##
## Two properties keep it honest:
##
##   - `evidence` records the evidence tier of the route itself. A route the
##     record supports may be CORROBORATED; a route chosen because the blockout
##     needs one is MODELED. Nothing here may claim SOURCED without a locally
##     transcribed passage, and `blocked_reason` records why a route the record
##     documents as unusable is NOT offered.
##   - `available` gates the route per vehicle and seat. A route that the record
##     documents as pinned is authored but unavailable, so the constraint is
##     visible in data rather than silently dropped.
##
## Local coordinates are relative to the vehicle origin, with the vehicle's
## forward axis along -Z, matching SeatAnchor.

enum Evidence {
	## Supported by the record, but not a locally transcribed primary passage.
	CORROBORATED,
	## An implementation choice with no external support for this detail.
	MODELED,
	## Accounts conflict; both are retained and neither is silently selected.
	DISPUTED,
}

## Which side of the vehicle the route leaves by. Used only for reporting and
## for the per-role constraint assertions; the geometry is in the waypoints.
enum Route {
	DRIVER_DOOR,
	PASSENGER_DOOR,
	DRIVER_WINDOW,
	PASSENGER_WINDOW,
}

@export var vehicle_id: String = ""
@export var seat_id: int = SeatAnchor.SeatId.DRIVER
@export var route: Route = Route.PASSENGER_DOOR
@export var evidence: Evidence = Evidence.MODELED

## False when the record documents this route as unusable (a pinned door, for
## example). The anchor is still authored so the constraint is auditable, but
## the egress transition must refuse it.
@export var available: bool = true

## Why the route is unavailable, when it is. Empty for an available route.
@export var blocked_reason: String = ""

## Vehicle-local waypoints, in order, from the seat to the exterior standing
## anchor. The final waypoint is the standing position.
@export var waypoints: Array[Vector3] = []

## Evidence note for this route.
@export var source_note: String = ""


func get_route_label() -> String:
	match route:
		Route.DRIVER_DOOR:
			return "driver door"
		Route.PASSENGER_DOOR:
			return "passenger door"
		Route.DRIVER_WINDOW:
			return "driver window"
		Route.PASSENGER_WINDOW:
			return "passenger window"
	return "unknown route"


func get_evidence_label() -> String:
	match evidence:
		Evidence.CORROBORATED:
			return "CORROBORATED"
		Evidence.MODELED:
			return "MODELED"
		Evidence.DISPUTED:
			return "DISPUTED"
	return "UNLABELLED"


## The exterior standing position, in vehicle-local space.
func get_local_anchor_position() -> Vector3:
	if waypoints.is_empty():
		return Vector3.ZERO
	return waypoints[waypoints.size() - 1]


func describe() -> String:
	var status: String = "available" if available else "BLOCKED (%s)" % blocked_reason
	return "%s / %s via %s [%s], %s" % [
		vehicle_id,
		_seat_label(),
		get_route_label(),
		get_evidence_label(),
		status,
	]


func _seat_label() -> String:
	match seat_id:
		SeatAnchor.SeatId.DRIVER:
			return "Driver"
		SeatAnchor.SeatId.FRONT_PASSENGER:
			return "Front passenger"
		SeatAnchor.SeatId.REAR_LEFT:
			return "Rear left"
		SeatAnchor.SeatId.REAR_RIGHT:
			return "Rear right"
	return "Unknown seat"
