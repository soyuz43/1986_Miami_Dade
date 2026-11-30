class_name ActorProfile
extends Resource

enum Faction {
	FBI,
	SUSPECT,
}

@export var actor_id: String = ""
@export var display_name: String = ""
@export var faction: Faction = Faction.FBI
@export var starting_health: float = 100.0
@export var starting_weapon: WeaponData = null
## Locomotion speed in meters per second. Used by Actor.move_to so timeline
## movement spans a duration instead of teleporting. An adult walking pace is
## roughly 1.4 m/s and a hurried advance closer to 2.5 m/s; the sources do not
## measure anyone's pace, so 2.5 is an explicit upper estimate.
@export var movement_speed: float = 2.5
@export var backup_weapon: WeaponData = null
@export var source_note: String = ""
