extends Control

signal restart_requested
signal return_to_menu_requested

const MAX_DIVERGENCES: int = 3
const COLOR_BACKGROUND: Color = Color(0.018, 0.026, 0.032, 0.97)
const COLOR_PANEL: Color = Color(0.055, 0.075, 0.087, 0.98)
const COLOR_PANEL_ALT: Color = Color(0.075, 0.098, 0.108, 0.98)
const COLOR_TEXT: Color = Color(0.93, 0.91, 0.86)
const COLOR_MUTED: Color = Color(0.64, 0.68, 0.68)
const COLOR_ACCENT: Color = Color(0.86, 0.47, 0.25)
const COLOR_WARNING: Color = Color(0.95, 0.70, 0.42)

@onready var actor_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Header/Identity/Actor
@onready var objective_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Header/Identity/Objective
@onready var historical_outcome_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/Columns/HistoryColumn/Content/Outcome
@onready var historical_summary_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/Columns/HistoryColumn/Content/Summary
@onready var player_outcome_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/Columns/RunColumn/Content/Outcome
@onready var player_summary_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/Columns/RunColumn/Content/Summary
@onready var comparison_status_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/ComparisonStatus
@onready var divergence_list: VBoxContainer = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Divergences/Content/DivergenceList
@onready var disclaimer_label: Label = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Disclaimer
@onready var restart_button: Button = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Buttons/RestartButton
@onready var return_button: Button = $ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Buttons/ReturnButton

var _report: Dictionary = {}


func _ready() -> void:
	_apply_styles()
	restart_button.pressed.connect(func() -> void: restart_requested.emit())
	return_button.pressed.connect(func() -> void: return_to_menu_requested.emit())


func present_report(report: Dictionary) -> void:
	_report = report.duplicate(true)
	if not is_node_ready():
		await ready
	_populate_report()


func _populate_report() -> void:
	var actor: Dictionary = _report.get("actor", {}) as Dictionary
	var objective: Dictionary = _report.get("objective", {}) as Dictionary
	var player_outcome: Dictionary = _report.get("player_outcome", {}) as Dictionary
	var historical_baseline: Dictionary = _report.get("historical_baseline", {}) as Dictionary
	var historical_outcome: Dictionary = historical_baseline.get("outcome", {}) as Dictionary
	var comparison: Dictionary = _report.get("comparison", {}) as Dictionary

	actor_label.text = str(actor.get("name", "Unknown actor")).to_upper()
	objective_label.text = "OBJECTIVE: %s  |  %s" % [
		str(objective.get("label", "Unknown objective")).to_upper(),
		str(objective.get("status", "UNKNOWN")).to_upper(),
	]
	historical_outcome_label.text = "Historical Outcome: %s" % _outcome_title(historical_outcome)
	historical_summary_label.text = _historical_summary(historical_outcome, historical_baseline)
	player_outcome_label.text = "Your Outcome: %s" % _outcome_title(player_outcome)
	player_summary_label.text = str(player_outcome.get("summary", "No run summary is available."))
	comparison_status_label.text = "COMPARISON: %s" % str(comparison.get("status", "UNDETERMINED")).to_upper()
	disclaimer_label.text = str(_report.get("framing", "SEPARATE FROM BASELINE: This report describes a separate player-controlled tactical run."))
	_populate_divergences(_report.get("key_divergences", []) as Array)


func _populate_divergences(divergences: Array) -> void:
	for child: Node in divergence_list.get_children():
		child.queue_free()
	var displayed_count: int = mini(divergences.size(), MAX_DIVERGENCES)
	if displayed_count == 0:
		var no_divergences: Label = Label.new()
		no_divergences.name = "NoDivergences"
		no_divergences.text = "No recorded divergence from the historical baseline."
		no_divergences.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		no_divergences.add_theme_color_override("font_color", COLOR_MUTED)
		divergence_list.add_child(no_divergences)
		return
	for index: int in range(displayed_count):
		var divergence: Dictionary = divergences[index] as Dictionary
		var row: PanelContainer = PanelContainer.new()
		row.name = "Divergence%d" % (index + 1)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL_ALT, Color(0.20, 0.24, 0.24)))
		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 14)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_right", 14)
		margin.add_theme_constant_override("margin_bottom", 10)
		row.add_child(margin)
		var content: VBoxContainer = VBoxContainer.new()
		content.add_theme_constant_override("separation", 4)
		margin.add_child(content)
		var heading: Label = Label.new()
		var event_id: String = str(divergence.get("event_id", ""))
		var event_suffix: String = "  |  %s" % event_id if not event_id.is_empty() else ""
		var time_label: String = _format_time(divergence.get("historical_timestamp_seconds", 0.0))
		if bool(divergence.get("interruption", false)):
			var simulation_timestamp: float = float(divergence.get("simulation_timestamp_seconds", 0.0))
			time_label = "%03ds run time" % int(round(simulation_timestamp))
		heading.text = "%d. %s  |  %s%s" % [
			index + 1,
			str(divergence.get("result", "DIVERGED")).to_upper(),
			time_label,
			event_suffix,
		]
		heading.add_theme_color_override("font_color", COLOR_WARNING)
		heading.add_theme_font_size_override("font_size", 15)
		content.add_child(heading)
		var detail: Label = Label.new()
		var description: String = str(divergence.get("event_description", ""))
		var explanation: String = str(divergence.get("detail", "Historical sequence altered."))
		detail.text = explanation if description.is_empty() else "%s\n%s" % [description, explanation]
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_theme_color_override("font_color", COLOR_TEXT)
		detail.add_theme_font_size_override("font_size", 14)
		content.add_child(detail)
		divergence_list.add_child(row)


func _outcome_title(outcome: Dictionary) -> String:
	var status: String = str(outcome.get("status", "UNKNOWN"))
	if outcome.has("result"):
		status = str(outcome.get("result", "UNKNOWN"))
	var actor_fate: String = str(outcome.get("actor_fate", ""))
	if status == "INCAPACITATED" and not actor_fate.is_empty():
		status = actor_fate
	if status == "UNKNOWN":
		return "UNKNOWN"
	return status.replace("_", " ").to_upper()


func _historical_summary(outcome: Dictionary, baseline: Dictionary) -> String:
	var summary: String = str(outcome.get("summary", "Historical outcome unavailable."))
	var timestamp: float = float(outcome.get("timestamp_seconds", -1.0))
	if timestamp >= 0.0:
		var time_label: String = "Approximately at" \
			if str(outcome.get("timestamp_confidence", "")) == "LOW" else "Recorded at"
		summary += "\n%s %s." % [time_label, _format_time(timestamp)]
	var source_account: String = str(outcome.get("source_account", baseline.get("source_account", "")))
	if not source_account.is_empty():
		summary += "\nSource: %s" % source_account
	var source_reference: String = str(outcome.get("source_reference", baseline.get("source_reference", "")))
	if not source_reference.is_empty():
		summary += "\nReference: %s" % source_reference
	return summary


func _format_time(seconds: float) -> String:
	return "%03ds relative" % int(round(seconds))


func _apply_styles() -> void:
	var root_style: StyleBoxFlat = StyleBoxFlat.new()
	root_style.bg_color = COLOR_BACKGROUND
	root_style.set_corner_radius_all(0)
	add_theme_stylebox_override("panel", root_style)
	var panel: PanelContainer = $ScrollContainer/CenterContainer/DebriefPanel
	panel.add_theme_stylebox_override("panel", _panel_style(COLOR_PANEL, Color(0.20, 0.24, 0.24)))
	restart_button.add_theme_color_override("font_color", COLOR_TEXT)
	restart_button.add_theme_color_override("font_hover_color", Color.WHITE)
	restart_button.add_theme_stylebox_override("normal", _button_style(Color(0.10, 0.14, 0.16), COLOR_ACCENT))
	restart_button.add_theme_stylebox_override("hover", _button_style(Color(0.14, 0.19, 0.20), COLOR_ACCENT))
	restart_button.add_theme_stylebox_override("pressed", _button_style(Color(0.08, 0.12, 0.14), COLOR_ACCENT))
	return_button.add_theme_color_override("font_color", COLOR_TEXT)
	return_button.add_theme_color_override("font_hover_color", Color.WHITE)
	return_button.add_theme_stylebox_override("normal", _button_style(Color(0.10, 0.14, 0.16), Color(0.20, 0.24, 0.24)))
	return_button.add_theme_stylebox_override("hover", _button_style(Color(0.14, 0.19, 0.20), COLOR_ACCENT))
	return_button.add_theme_stylebox_override("pressed", _button_style(Color(0.08, 0.12, 0.14), COLOR_ACCENT))


func _panel_style(background_color: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	return style


func _button_style(background_color: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style
