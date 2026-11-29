extends Node

const MENU_SCENE_PATH: String = "res://scenes/title_menu.tscn"
const GAME_SCENE_PATH: String = "res://scenes/main.tscn"
const AGENT_GRID_PATH: String = "CenterContainer/MenuPanel/Margins/Content/AgentRoleGrid"
const SUSPECT_GRID_PATH: String = "CenterContainer/MenuPanel/Margins/Content/SuspectRoleGrid"
const ROLE_LABEL_PATH: String = "CanvasLayer/PerspectiveLabel"

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene_tree: SceneTree = get_tree()
	var expected_roles: Array[SceneOccupant] = []
	var expected_agent_count: int = 0
	var expected_suspect_count: int = 0
	for occupant: SceneOccupant in CrashRoster.build_occupants():
		if occupant.faction == ActorProfile.Faction.FBI:
			expected_agent_count += 1
			expected_roles.append(occupant)
		elif occupant.faction == ActorProfile.Faction.SUSPECT:
			expected_suspect_count += 1
			expected_roles.append(occupant)

	var playable_roles: Array[SceneOccupant] = GameSession.get_playable_roles()
	_check(expected_agent_count == 8, "crash roster includes eight FBI agents")
	_check(expected_suspect_count == 2, "crash roster includes two suspects")
	_check(playable_roles.size() == expected_roles.size(), "all FBI agents and suspects are playable")
	for role_index: int in range(mini(playable_roles.size(), expected_roles.size())):
		_check(
			playable_roles[role_index].occupant_id == expected_roles[role_index].occupant_id,
			"playable roster includes %s in roster order" % expected_roles[role_index].occupant_id
		)

	GameSession.clear_selected_role()
	_check(not GameSession.select_role("unknown_role"), "unknown role is rejected")
	_check(GameSession.selected_role_id.is_empty(), "rejected role does not change selection")

	var menu: Control = load(MENU_SCENE_PATH).instantiate()
	scene_tree.root.add_child(menu)
	scene_tree.current_scene = menu
	await scene_tree.process_frame
	_check(
		(menu.get_node(AGENT_GRID_PATH) as GridContainer).get_child_count() == expected_agent_count,
		"menu groups all agents in the FBI section"
	)
	_check(
		(menu.get_node(SUSPECT_GRID_PATH) as GridContainer).get_child_count() == expected_suspect_count,
		"menu groups both suspects in the subjects section"
	)

	for role_index: int in range(expected_roles.size()):
		var expected_role: SceneOccupant = expected_roles[role_index]
		var role_id: String = expected_role.occupant_id
		var role: SceneOccupant = GameSession.get_role(role_id)
		var button: Button = _find_role_button(menu, expected_role)
		_check(button != null, "%s has a menu button" % role_id)
		_check(role != null, "%s resolves from the session roster" % role_id)
		if button == null or role == null:
			continue

		_check(button.get_meta("role_id", "") == role_id, "%s button maps to its roster ID" % role_id)
		_check(
			button.text.to_lower().contains(role.display_name.to_lower()),
			"%s button uses the roster display name" % role_id
		)

		button.pressed.emit()
		await scene_tree.scene_changed

		var active_scene: Node = scene_tree.current_scene
		_check(
			active_scene != null and active_scene.scene_file_path == GAME_SCENE_PATH,
			"%s launches the crash scene" % role_id
		)
		_check(GameSession.selected_role_id == role_id, "%s selection is retained" % role_id)
		if active_scene != null:
			var perspective_label: Label = active_scene.get_node_or_null(ROLE_LABEL_PATH) as Label
			_check(perspective_label != null, "%s appears in the crash HUD" % role_id)
			if perspective_label != null:
				_check(
					perspective_label.text == "Selected character: %s" % role.display_name,
					"crash HUD confirms %s" % role_id
				)

		if role_index < expected_roles.size() - 1:
			var change_error: Error = scene_tree.change_scene_to_file(MENU_SCENE_PATH)
			_check(change_error == OK, "menu can be reopened after selecting %s" % role_id)
			await scene_tree.scene_changed
			menu = scene_tree.current_scene as Control

	if _failures.is_empty():
		print("VERIFY: PASS - all ten role choices launch with the selected perspective.")
		scene_tree.quit(0)
		return

	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	scene_tree.quit(1)


func _find_role_button(menu: Control, role: SceneOccupant) -> Button:
	var grid_path: String = AGENT_GRID_PATH
	if role.faction == ActorProfile.Faction.SUSPECT:
		grid_path = SUSPECT_GRID_PATH
	var grid: GridContainer = menu.get_node(grid_path) as GridContainer
	for child: Node in grid.get_children():
		var button: Button = child as Button
		if button != null and button.get_meta("role_id", "") == role.occupant_id:
			return button
	return null


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
