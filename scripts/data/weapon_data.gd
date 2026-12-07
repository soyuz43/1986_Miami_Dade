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

## ---------------------------------------------------------------------------
## Modelled exterior ballistics.
##
## PROVENANCE: these are MODELED typical-load approximations for the cartridge
## class. They are NOT measurements of the incident's specific firearms, and no
## source establishes a muzzle velocity for any weapon in this roster. The
## values exist so the projectile system can model gravity drop and air drag
## at realistic magnitudes; they are labelled the same way `load_type` and
## `load_designation` are, so a modelled figure is never mistaken for a
## sourced one.
##
## They deliberately do not touch `penetration_power` or `damage_base`. Drag
## scales DELIVERED DAMAGE only; penetration stays an effective close-range
## barrier rating. See docs/KNOWN_FIDELITY_GAPS.md.
## ---------------------------------------------------------------------------

## Muzzle velocity in m/s. Resources store metres per second, not feet per
## second, so no unit conversion can be forgotten at a call site.
@export var muzzle_velocity: float = 0.0

## Projectile mass in kg.
@export var projectile_mass: float = 0.0

## Projectile diameter in m. Needed to turn `drag_coefficient` into an area.
@export var projectile_diameter: float = 0.0

## Dimensionless drag coefficient Cd. Used with `projectile_diameter` and
## `projectile_mass` to derive the quadratic retardation k in 1/m.
@export var drag_coefficient: float = 0.0
