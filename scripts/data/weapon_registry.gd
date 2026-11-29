class_name WeaponRegistry
extends RefCounted

## Central lookup for the weapon resources used by the historical roster.
## Existing resources are reused; new records are limited to weapons named
## in the FBI narrative or the documented equipment list.

const RESOURCE_PATHS: Dictionary = {
	"ruger_mini14": "res://data/weapons/ruger_mini14.tres",
	"sw_model_459": "res://data/weapons/sw_model_459.tres",
	"remington_870": "res://data/weapons/remington_870.tres",
	"sw_model_3000": "res://data/weapons/sw_model_3000.tres",
	"sw_model_19_357": "res://data/weapons/sw_model_19_357.tres",
	"sw_model_36_38": "res://data/weapons/sw_model_36_38.tres",
	"sw_model_60_38": "res://data/weapons/sw_model_60_38.tres",
	"sw_model_586_357": "res://data/weapons/sw_model_586_357.tres",
	"sw_model_686_357": "res://data/weapons/sw_model_686_357.tres",
	"service_revolver_357": "res://data/weapons/service_revolver_357.tres",
	"service_revolver_38": "res://data/weapons/service_revolver_38.tres",
}


static func get_weapon(weapon_id: String) -> WeaponData:
	if not RESOURCE_PATHS.has(weapon_id):
		return null
	return load(RESOURCE_PATHS[weapon_id]) as WeaponData
