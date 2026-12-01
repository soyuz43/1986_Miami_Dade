class_name HistoricalSpawnLayout
extends RefCounted

## Historical opening positions for the ten people in the April 11, 1986
## FBI Miami shootout.
##
## PURSUIT_START uses the vehicle and seat assignments already supported by
## CrashLayout. GUNFIGHT_OPENING uses the settled crash arrangement because
## the documented first exchange of fire happened as the vehicles stopped.
## Subject seats are a modeled reconstruction: Matix drives and Platt is the
## front passenger.
##
## World-space coordinates for people on foot are grayout estimates derived
## from the FBI narrative. They are not transcribed from Exhibit A and must
## not be presented as exact historical coordinates.

enum Phase {
	PURSUIT_START,
	GUNFIGHT_OPENING,
}

const GUNFIGHT_OPENING_TIME: float = CrashSequence.SEQUENCE_DURATION

## Manauzzi was struck while exiting his vehicle and then crossed toward the
## west-side wall. His spawn is immediately west of the driver's door.
const MANAUZZI_EXIT_POSITION: Vector3 = Vector3(6.35, 0.0, -22.1)
const MANAUZZI_EXIT_YAW: float = 90.0

## Hanlon and Mireles had exited the vehicle that struck the west-side wall
## and crossed the avenue toward the subject vehicle when the gunfight began.
const HANLON_CROSSING_POSITION: Vector3 = Vector3(-6.70, 0.0, -11.8)
const HANLON_CROSSING_YAW: float = -90.0
const MIRELES_CROSSING_POSITION: Vector3 = Vector3(-7.35, 0.0, -13.0)
const MIRELES_CROSSING_YAW: float = -90.0

## McNeill exited after placing his vehicle against Manauzzi's and fired
## across Manauzzi's hood at the subject vehicle.
const MCNEILL_HOOD_POSITION: Vector3 = Vector3(7.20, 0.0, -24.90)
const MCNEILL_HOOD_YAW: float = -90.0


static func build(phase: Phase) -> Array[HistoricalSpawn]:
	var occupants: Array[SceneOccupant] = CrashRoster.build_occupants()
	var spawns: Array[HistoricalSpawn] = []
	for occupant: SceneOccupant in occupants:
		if phase == Phase.PURSUIT_START:
			spawns.append(_build_pursuit_spawn(occupant))
		else:
			spawns.append(_build_gunfight_spawn(occupant))
	return spawns


static func find_for_occupant(spawns: Array[HistoricalSpawn], occupant_id: String) -> HistoricalSpawn:
	for spawn: HistoricalSpawn in spawns:
		if spawn.occupant_id == occupant_id:
			return spawn
	return null


static func _build_pursuit_spawn(occupant: SceneOccupant) -> HistoricalSpawn:
	return HistoricalSpawn.vehicle_seat(
		occupant.occupant_id,
		occupant.vehicle_id,
		occupant.seat_id,
		"%s vehicle" % occupant.vehicle_id,
		"FBI-1/FBI-2; seat assignments documented in CrashRoster",
		occupant.source_note
	)


static func _build_gunfight_spawn(occupant: SceneOccupant) -> HistoricalSpawn:
	match occupant.occupant_id:
		"michael_platt":
			return _seat_spawn(occupant, "Front passenger, subject vehicle", "Modeled reconstruction; FBI-1/FBI-2 ballistics")
		"william_matix":
			return _seat_spawn(occupant, "Driver, subject vehicle", "Modeled reconstruction; FBI-1/FBI-2 ballistics")
		"benjamin_grogan":
			return _seat_spawn(occupant, "Driver's side, Grogan/Dove vehicle", "FBI-1/FBI-2")
		"jerry_dove":
			return _seat_spawn(occupant, "Passenger side, Grogan/Dove vehicle", "FBI-1/FBI-2")
		"gordon_mcneill":
			return HistoricalSpawn.on_foot(
				occupant.occupant_id,
				MCNEILL_HOOD_POSITION,
				MCNEILL_HOOD_YAW,
				"Firing across the hood of Manauzzi's vehicle",
				"FBI-1/FBI-2; world coordinate estimated",
				"McNeill arrived after the crash, exited his vehicle, and fired across Manauzzi's hood."
			)
		"gilbert_orrantia":
			return _seat_spawn(occupant, "Driver, Risner/Orrantia vehicle", "FBI-1/FBI-2")
		"ronald_risner":
			return _seat_spawn(occupant, "Risner/Orrantia vehicle", "FBI-1/FBI-2")
		"richard_manauzzi":
			return HistoricalSpawn.on_foot(
				occupant.occupant_id,
				MANAUZZI_EXIT_POSITION,
				MANAUZZI_EXIT_YAW,
				"Exiting beside vehicle, moving toward west-side wall",
				"FBI-1/FBI-2; world coordinate estimated",
				"Struck by shotgun pellets while exiting, then crossed the avenue and took cover behind the wall."
			)
		"john_hanlon":
			return HistoricalSpawn.on_foot(
				occupant.occupant_id,
				HANLON_CROSSING_POSITION,
				HANLON_CROSSING_YAW,
				"Crossing from the west-side wall toward the scene",
				"FBI-1/FBI-2; world coordinate estimated",
				"Used a backup five-shot revolver after his service revolver was lost in the collision."
			)
		"edmundo_mireles":
			return HistoricalSpawn.on_foot(
				occupant.occupant_id,
				MIRELES_CROSSING_POSITION,
				MIRELES_CROSSING_YAW,
				"Crossing from the west-side wall toward the scene",
				"FBI-1/FBI-2; world coordinate estimated",
				"Was carrying the Remington 870 shotgun used during the gunfight."
			)
	return _seat_spawn(occupant, occupant.role, "FBI-1/FBI-2")


static func _seat_spawn(occupant: SceneOccupant, cover_label: String, source: String) -> HistoricalSpawn:
	return HistoricalSpawn.vehicle_seat(
		occupant.occupant_id,
		occupant.vehicle_id,
		occupant.seat_id,
		cover_label,
		source,
		occupant.source_note
	)
