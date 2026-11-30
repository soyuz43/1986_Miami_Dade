class_name ActorProfileRegistry
extends RefCounted

## Resource lookup for every playable person in the crash and gunfight.

const RESOURCE_PATHS: Dictionary = {
	"michael_platt": "res://data/actors/michael_platt.tres",
	"william_matix": "res://data/actors/william_matix.tres",
	"richard_manauzzi": "res://data/actors/richard_manauzzi.tres",
	"john_hanlon": "res://data/actors/john_hanlon.tres",
	"edmundo_mireles": "res://data/actors/edmundo_mireles.tres",
	"benjamin_grogan": "res://data/actors/benjamin_grogan.tres",
	"jerry_dove": "res://data/actors/jerry_dove.tres",
	"gordon_mcneill": "res://data/actors/gordon_mcneill.tres",
	"gilbert_orrantia": "res://data/actors/gilbert_orrantia.tres",
	"ronald_risner": "res://data/actors/ronald_risner.tres",
}


static func get_profile(actor_id: String) -> ActorProfile:
	if not RESOURCE_PATHS.has(actor_id):
		return null
	return load(RESOURCE_PATHS[actor_id]) as ActorProfile
