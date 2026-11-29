extends Node

var selected_role_id: String = ""
var _roles_by_id: Dictionary = {}
var _playable_roles: Array[SceneOccupant] = []


func _ready() -> void:
	var occupants: Array[SceneOccupant] = CrashRoster.build_occupants()
	for occupant: SceneOccupant in occupants:
		if occupant.faction != ActorProfile.Faction.FBI and occupant.faction != ActorProfile.Faction.SUSPECT:
			continue
		_playable_roles.append(occupant)
		_roles_by_id[occupant.occupant_id] = occupant


func get_playable_roles() -> Array[SceneOccupant]:
	var roles: Array[SceneOccupant] = []
	for occupant: SceneOccupant in _playable_roles:
		roles.append(occupant)
	return roles


func get_role(role_id: String) -> SceneOccupant:
	return _roles_by_id.get(role_id)


func select_role(role_id: String) -> bool:
	if not _roles_by_id.has(role_id):
		return false
	selected_role_id = role_id
	return true


func clear_selected_role() -> void:
	selected_role_id = ""


func get_selected_role() -> SceneOccupant:
	return get_role(selected_role_id)
