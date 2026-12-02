class_name TraversalController
extends RefCounted

## Small state machine for the modeled Platt vehicle traversal. It does not
## rewrite historical seat data; it represents the reconstruction route from
## the front passenger seat through a CORROBORATED passenger-side window exit
## and a MODELED climb onto and across the Cutlass roof and hood.

enum Phase {
	EXIT,
	HOOD,
	COVER,
	ENGAGE,
	ESCAPE,
	COMPLETE,
}

var phase: Phase = Phase.EXIT
var route_position: Vector3 = Vector3.ZERO
var message: String = ""


func start_from(position: Vector3) -> void:
	route_position = position
	phase = Phase.EXIT
	message = "Passenger-side window exit [CORROBORATED]; Cutlass roof/hood route [MODELED]."


func update(position: Vector3) -> void:
	match phase:
		Phase.EXIT:
			if position.distance_to(route_position) <= 1.6:
				phase = Phase.HOOD
				message = "Cross the Cutlass hood while exposed."
		Phase.HOOD:
			if position.distance_to(route_position) <= 1.8:
				phase = Phase.COVER
				message = "Reach the parked-car cover line."
		Phase.COVER:
			if position.distance_to(route_position) <= 2.2:
				phase = Phase.ENGAGE
				message = "Engage Grogan and Dove around the Buick."
		Phase.ENGAGE:
			if position.distance_to(route_position) <= 2.2:
				phase = Phase.ESCAPE
				message = "Enter the Buick and attempt escape."
		Phase.ESCAPE:
			if position.distance_to(route_position) <= 2.0:
				phase = Phase.COMPLETE
				message = "Escape attempt complete."


func set_route_position(position: Vector3) -> void:
	route_position = position


func is_complete() -> bool:
	return phase == Phase.COMPLETE
