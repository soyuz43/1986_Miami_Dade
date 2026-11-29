class_name HistoricalSpawn
extends RefCounted

## A character's position when a historical phase begins.
##
## Positions are either tied to a vehicle seat, so they follow the crash
## sequence exactly, or expressed as an estimated world-space cover position.
## The source note and confidence label are part of the data so approximate
## placements cannot silently masquerade as surveyed coordinates.

enum Kind {
	VEHICLE_SEAT,
	ON_FOOT,
}

var occupant_id: String = ""
var kind: Kind = Kind.ON_FOOT
var vehicle_id: String = ""
var seat_id: SeatAnchor.SeatId = SeatAnchor.SeatId.DRIVER
var position: Vector3 = Vector3.ZERO
var yaw_degrees: float = 0.0
var cover_label: String = ""
var source: String = ""
var confidence: String = "approximate"
var note: String = ""


static func vehicle_seat(
		occupant_id_value: String,
		vehicle_id_value: String,
		seat_id_value: SeatAnchor.SeatId,
		cover_label_value: String,
		source_value: String,
		note_value: String = ""
) -> HistoricalSpawn:
	var spawn: HistoricalSpawn = HistoricalSpawn.new()
	spawn.occupant_id = occupant_id_value
	spawn.kind = Kind.VEHICLE_SEAT
	spawn.vehicle_id = vehicle_id_value
	spawn.seat_id = seat_id_value
	spawn.cover_label = cover_label_value
	spawn.source = source_value
	spawn.note = note_value
	return spawn


static func on_foot(
		occupant_id_value: String,
		position_value: Vector3,
		yaw_degrees_value: float,
		cover_label_value: String,
		source_value: String,
		note_value: String = ""
) -> HistoricalSpawn:
	var spawn: HistoricalSpawn = HistoricalSpawn.new()
	spawn.occupant_id = occupant_id_value
	spawn.kind = Kind.ON_FOOT
	spawn.position = position_value
	spawn.yaw_degrees = yaw_degrees_value
	spawn.cover_label = cover_label_value
	spawn.source = source_value
	spawn.note = note_value
	return spawn
