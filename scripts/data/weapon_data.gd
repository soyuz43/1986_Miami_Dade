class_name WeaponData
extends Resource

enum WeaponClass {
	RIFLE,
	PISTOL,
	REVOLVER,
	SHOTGUN,
}

## Shotgun load families, distinguished because the historical record assigns
## different loads to different shooters in the same incident.
##
## The designation is identification only. The penetration and damage values a
## load carries stay on the resource, so a load never silently overrides a
## weapon's modeled ballistics.
enum LoadType {
	NONE,
	BIRDSHOT,
	BUCKSHOT,
}

@export var display_name: String = ""
@export var weapon_class: WeaponClass = WeaponClass.RIFLE
@export var caliber: String = ""
@export var load_type: LoadType = LoadType.NONE
## Source-facing designation, e.g. "#6 shot" or "00 buckshot". Kept separate
## from `load_type` so a designation the sources dispute can be recorded
## verbatim without changing the modeled family.
@export var load_designation: String = ""
@export var magazine_size: int = 0
@export var rounds_per_minute: float = 0.0
@export var reload_time_seconds: float = 0.0
@export var spread_degrees: float = 0.0
@export_range(0.0, 100.0) var penetration_power: float = 0.0
@export var damage_base: float = 0.0
@export var can_fire_one_handed: bool = false
@export_range(0.0, 1.0) var malfunction_chance: float = 0.0
@export var source_note: String = ""
