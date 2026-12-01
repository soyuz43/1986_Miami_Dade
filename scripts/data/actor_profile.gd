class_name ActorProfile
extends Resource

enum Faction {
	FBI,
	SUSPECT,
}

enum Objective {
	ESCAPE,
	NEUTRALIZE_AND_SURVIVE,
}

@export var actor_id: String = ""
@export var display_name: String = ""
@export var faction: Faction = Faction.FBI
@export var objective: Objective = Objective.NEUTRALIZE_AND_SURVIVE
@export var starting_health: float = 100.0
@export var starting_weapon: WeaponData = null
## Locomotion speed in meters per second. Used by Actor.move_to so timeline
## movement spans a duration instead of teleporting. An adult walking pace is
## roughly 1.4 m/s and a hurried advance closer to 2.5 m/s; the sources do not
## measure anyone's pace, so 2.5 is an explicit upper estimate.
@export var movement_speed: float = 2.5
@export var backup_weapon: WeaponData = null
@export var source_note: String = ""


func get_objective_label() -> String:
	match objective:
		Objective.ESCAPE:
			return "Escape"
		Objective.NEUTRALIZE_AND_SURVIVE:
			return "Neutralize and survive"
	return "Unknown objective"


func has_valid_objective() -> bool:
	if faction == Faction.SUSPECT:
		return objective == Objective.ESCAPE
	if faction == Faction.FBI:
		return objective == Objective.NEUTRALIZE_AND_SURVIVE
	return false
