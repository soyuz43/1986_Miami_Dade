extends Control

const GAME_SCENE_PATH: String = "res://scenes/main.tscn"

const COLOR_TEXT: Color = Color(0.93, 0.91, 0.86)
const COLOR_MUTED: Color = Color(0.64, 0.68, 0.68)
const COLOR_ACCENT: Color = Color(0.86, 0.47, 0.25)
const COLOR_BUTTON: Color = Color(0.10, 0.14, 0.16)
const COLOR_BUTTON_HOVER: Color = Color(0.14, 0.19, 0.20)
const COLOR_BUTTON_PRESSED: Color = Color(0.08, 0.12, 0.14)

@onready var panel: PanelContainer = $ScrollContainer/CenterContainer/MenuPanel
@onready var agent_role_grid: GridContainer = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/AgentRoleGrid
@onready var suspect_role_grid: GridContainer = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/SuspectRoleGrid
@onready var status_label: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/StatusLabel


func _ready() -> void:
	_apply_styles()
	_build_role_buttons()


func _build_role_buttons() -> void:
	var agent_roles: Array[SceneOccupant] = []
	var suspect_roles: Array[SceneOccupant] = []
	for role: SceneOccupant in GameSession.get_playable_roles():
		if role.faction == ActorProfile.Faction.FBI:
			agent_roles.append(role)
		elif role.faction == ActorProfile.Faction.SUSPECT:
			suspect_roles.append(role)

	_add_role_buttons(agent_roles, agent_role_grid)
	_add_role_buttons(suspect_roles, suspect_role_grid)

	if agent_role_grid.get_child_count() > 0:
		(agent_role_grid.get_child(0) as Button).grab_focus()
	elif suspect_role_grid.get_child_count() > 0:
		(suspect_role_grid.get_child(0) as Button).grab_focus()
	else:
		status_label.text = "No playable roles are available."
		status_label.visible = true


func _add_role_buttons(roles: Array[SceneOccupant], container: GridContainer) -> void:
	for role: SceneOccupant in roles:
		var button: Button = Button.new()
		button.name = "%sButton" % role.occupant_id
		var profile: ActorProfile = ActorProfileRegistry.get_profile(role.occupant_id)
		var objective_label: String = profile.get_objective_label() if profile != null else "Objective unavailable"
		var role_label: String = role.role.to_upper()
		if role.occupant_id in ["michael_platt", "william_matix"]:
			role_label += " [CORROBORATED SEAT]"
		button.text = "%s\n%s\nOBJECTIVE: %s" % [
			role.display_name.to_upper(), role_label, objective_label.to_upper(),
		]
		button.custom_minimum_size = Vector2(0.0, 82.0)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.set_meta("role_id", role.occupant_id)
		_style_role_button(button)
		button.pressed.connect(_start_as.bind(role.occupant_id))
		container.add_child(button)


func _start_as(role_id: String) -> void:
	if not GameSession.select_role(role_id):
		status_label.text = "That role is unavailable. Please choose another."
		status_label.visible = true
		return

	var change_error: Error = get_tree().change_scene_to_file(GAME_SCENE_PATH)
	if change_error != OK:
		GameSession.clear_selected_role()
		status_label.text = "Unable to start the scene. Please try again."
		status_label.visible = true


func _apply_styles() -> void:
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.075, 0.087)
	panel_style.border_color = Color(0.20, 0.24, 0.24)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", panel_style)

	var title: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/Title
	title.add_theme_color_override("font_color", COLOR_TEXT)
	title.add_theme_font_size_override("font_size", 30)

	var kicker: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/Kicker
	kicker.add_theme_color_override("font_color", COLOR_ACCENT)
	kicker.add_theme_font_size_override("font_size", 14)

	var subtitle: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/Subtitle
	subtitle.add_theme_color_override("font_color", COLOR_MUTED)
	subtitle.add_theme_font_size_override("font_size", 16)

	var agents_heading: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/AgentsHeading
	agents_heading.add_theme_color_override("font_color", COLOR_TEXT)
	agents_heading.add_theme_font_size_override("font_size", 14)

	var suspects_heading: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/SuspectsHeading
	suspects_heading.add_theme_color_override("font_color", COLOR_TEXT)
	suspects_heading.add_theme_font_size_override("font_size", 14)

	var historical_note: Label = $ScrollContainer/CenterContainer/MenuPanel/Margins/Content/HistoricalNote
	historical_note.add_theme_color_override("font_color", COLOR_MUTED)
	historical_note.add_theme_font_size_override("font_size", 12)

	status_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.48))
	status_label.add_theme_font_size_override("font_size", 14)


func _style_role_button(button: Button) -> void:
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", COLOR_TEXT)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _button_style(COLOR_BUTTON, Color(0.24, 0.29, 0.29)))
	button.add_theme_stylebox_override("hover", _button_style(COLOR_BUTTON_HOVER, COLOR_ACCENT))
	button.add_theme_stylebox_override("pressed", _button_style(COLOR_BUTTON_PRESSED, COLOR_ACCENT))
	button.add_theme_stylebox_override("focus", _button_style(COLOR_BUTTON, COLOR_ACCENT))


func _button_style(background_color: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style
