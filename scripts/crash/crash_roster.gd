class_name CrashRoster
extends RefCounted

## The people in the crash scene, their seat assignments, and evidence notes.
##
## Sourcing: docs/RESEARCH_crash.md. Vehicle roles follow the FBI incident
## report (FBI-1) and the FBI case synopsis (FBI-2); the Miami Herald
## reconstruction (MH-1) contributes physical detail such as the Cutlass in
## the driveway and the bottlebrush tree.
##
## The FBI letter designations (Car A through Car E) are deliberately not
## used. FBI-1 shifts them between passages, so this project refers to agents
## by name throughout.
##
## Subject seats are CORROBORATED by external accounts; the source links and
## verbatim excerpts are recorded in docs/RESEARCH_provenance_addendum.md.
## Passenger seats not established by the local primary-source passages remain
## MODELED and are identified in `source_note`.

const VEHICLE_SUBJECT: String = "subject_vehicle"
const VEHICLE_GROGAN_DOVE: String = "grogan_dove_car"
const VEHICLE_HANLON_MIRELES: String = "hanlon_mireles_car"
const VEHICLE_MANAUZZI: String = "manauzzi_car"
const VEHICLE_MCNEILL: String = "mcneill_car"
const VEHICLE_RISNER_ORRANTIA: String = "risner_orrantia_car"

## Vehicle ids as used by CrashBlockout's node names.
const VEHICLE_PARKED_CUTLASS: String = "parked_cutlass"
const VEHICLE_PARKED_TRANSAM: String = "parked_transam"


static func build_occupants() -> Array[SceneOccupant]:
	var occupants: Array[SceneOccupant] = []

	# --- The subjects -------------------------------------------------
	# External accounts corroborate Platt as passenger and Matix as driver.
	occupants.append(_make(
		"michael_platt", "Michael Lee Platt", "Subject - front passenger",
		ActorProfile.Faction.SUSPECT, VEHICLE_SUBJECT, SeatAnchor.SeatId.FRONT_PASSENGER,
		"ruger_mini14", false,
		"CORROBORATED: Platt is the front passenger (LMGFL, Officer.com, " \
		+ "Wideners; docs/RESEARCH_provenance_addendum.md). CORROBORATED: he " \
		+ "fires across Matix through the driver-side window (LMGFL, Wideners). " \
		+ "DISPUTED: FBI ballistics and MH-1 differ on the Mini-14 carrier. " \
		+ "MODELED: tactical route onto the Cutlass roof and across its hood."
	))
	occupants.append(_make(
		"william_matix", "William Russell Matix", "Subject - driver",
		ActorProfile.Faction.SUSPECT, VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER,
		"sw_model_3000", false,
		"SOURCED: Carried and fired the Smith & Wesson Model 3000 12-gauge " \
		+ "shotgun (FBI-1). CORROBORATED: Matix is the driver (LMGFL and " \
		+ "Officer.com; docs/RESEARCH_provenance_addendum.md). DISPUTED: FBI " \
		+ "ballistics and MH-1 differ on the Mini-14 carrier."
	))

	# --- The FBI agents ----------------------------------------------
	# FBI-1: "Manauzzi's revolver, resting beside him on the seat, was knocked
	# to the floor during the crash. He exited unarmed and took cover behind
	# a wall on the west side of 82nd Avenue."
	occupants.append(_make(
		"richard_manauzzi", "Richard A. Manauzzi", "FBI - agent, Car B",
		ActorProfile.Faction.FBI, VEHICLE_MANAUZZI, SeatAnchor.SeatId.DRIVER,
		"service_revolver_38", true,
		"SOURCED: Performed the first and second rams (FBI-2). FBI-1 records that his " \
		+ "revolver was knocked to the floor during the crash and that he exited " \
		+ "unarmed, taking cover behind the wall west of 82nd Avenue."
	))

	# FBI-1: "Hanlon and Mireles exited their vehicle (which had struck the " \
	# "wall) and crossed the street to assist." His revolver also went to the floor.
	occupants.append(_make(
		"john_hanlon", "John F. Hanlon Jr.", "FBI - agent, Car A",
		ActorProfile.Faction.FBI, VEHICLE_HANLON_MIRELES, SeatAnchor.SeatId.DRIVER,
		"sw_model_36_38", true,
		"SOURCED: Swung his unit abreast of the subject vehicle and rammed it to stop it " \
		+ "(FBI-2). FBI-1 records his revolver went to the floor during the " \
		+ "impact; he exited and crossed the street to assist."
	))
	occupants.append(_make(
		"edmundo_mireles", "Edmundo Mireles Jr.", "FBI - agent, Car A",
		ActorProfile.Faction.FBI, VEHICLE_HANLON_MIRELES, SeatAnchor.SeatId.FRONT_PASSENGER,
		"remington_870", false,
		"SOURCED: Occupant of the vehicle that struck the FPL substation wall " \
		+ "and carried the Remington 870 (FBI-1). MODELED: front-passenger seat " \
		+ "anchor; the local primary passage names him as an occupant but does not " \
		+ "specify his seat."
	))

	# Grogan initiated the felony car stop; Dove was his passenger. Both are
	# recorded as drawing weapons during the gunfight.
	occupants.append(_make(
		"benjamin_grogan", "Benjamin Grogan", "FBI - agent, Car C",
		ActorProfile.Faction.FBI, VEHICLE_GROGAN_DOVE, SeatAnchor.SeatId.DRIVER,
		"sw_model_459", false,
		"SOURCED: Initiated the felony car stop (FBI-2). FBI-2 records that his unit made " \
		+ "a U-turn and parked to the rear of the subject's vehicle."
	))
	occupants.append(_make(
		"jerry_dove", "Jerry Dove", "FBI - agent, Car C",
		ActorProfile.Faction.FBI, VEHICLE_GROGAN_DOVE, SeatAnchor.SeatId.FRONT_PASSENGER,
		"sw_model_459", false,
		"SOURCED: Occupant of the unit that initiated the car stop (FBI-1/FBI-2). " \
		+ "MODELED: front-passenger seat anchor; the local primary passages do not " \
		+ "specify his seat."
	))

	# FBI-1/FBI-2: McNeill came into the area after the crash.
	occupants.append(_make(
		"gordon_mcneill", "Gordon McNeill", "FBI - agent, Car D",
		ActorProfile.Faction.FBI, VEHICLE_MCNEILL, SeatAnchor.SeatId.DRIVER,
		"sw_model_19_357", false,
		"SOURCED: FBI-1 records that McNeill came into the area after the crash. He observed the " \
		+ "subjects loading weapons before the stop and transmitted that."
	))

	# FBI-2: Risner/Orrantia's unit arrived after the crash and staged on the
	# west side of 82nd Avenue.
	occupants.append(_make(
		"gilbert_orrantia", "Gilbert Orrantia", "FBI - agent, Car E",
		ActorProfile.Faction.FBI, VEHICLE_RISNER_ORRANTIA, SeatAnchor.SeatId.DRIVER,
		"service_revolver_357", false,
		"SOURCED: FBI-2 records this unit arrived after the crash and staged " \
		+ "west of 82nd Avenue; FBI-1 places Orrantia in its driver's seat."
	))
	occupants.append(_make(
		"ronald_risner", "Ronald Risner", "FBI - agent, Car E",
		ActorProfile.Faction.FBI, VEHICLE_RISNER_ORRANTIA, SeatAnchor.SeatId.FRONT_PASSENGER,
		"sw_model_459", false,
		"SOURCED: Occupant of the unit that staged west of 82nd Avenue after the " \
		+ "crash. MODELED: front-passenger seat anchor; the local primary passages " \
		+ "do not specify Risner's seat."
	))

	return occupants


static func build_seat_assignments(vehicle_id: String) -> Dictionary:
	var occupants_by_seat: Dictionary = {}
	for occupant: SceneOccupant in build_occupants():
		if occupant.vehicle_id != vehicle_id:
			continue
		var occupant_ids: Array = occupants_by_seat.get(occupant.seat_id, [])
		occupant_ids.append(occupant.occupant_id)
		occupants_by_seat[occupant.seat_id] = occupant_ids
	return occupants_by_seat


static func _make(
		occupant_id: String,
		display_name: String,
		role: String,
		faction: int,
		vehicle_id: String,
		seat_id: SeatAnchor.SeatId,
		weapon_id: String,
		disarmed: bool,
		note: String
	) -> SceneOccupant:
	var occupant: SceneOccupant = SceneOccupant.new()
	occupant.occupant_id = occupant_id
	occupant.display_name = display_name
	occupant.role = role
	occupant.faction = faction
	occupant.vehicle_id = vehicle_id
	occupant.seat_id = seat_id
	occupant.starting_weapon_id = weapon_id
	occupant.disarmed_by_crash = disarmed
	occupant.source_note = note
	return occupant


## Look up an occupant by id.
static func find_occupant(occupants: Array[SceneOccupant], occupant_id: String) -> SceneOccupant:
	for occupant: SceneOccupant in occupants:
		if occupant.occupant_id == occupant_id:
			return occupant
	return null
