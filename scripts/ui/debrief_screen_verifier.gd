extends Node

const DEBRIEF_SCENE_PATH: String = "res://scenes/debrief_screen.tscn"
const DIVERGENCE_HUD_SCRIPT = preload("res://scripts/ui/divergence_hud.gd")

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var debrief: Control = load(DEBRIEF_SCENE_PATH).instantiate() as Control
	get_tree().root.add_child(debrief)
	await get_tree().process_frame

	var report: Dictionary = _sample_report()
	debrief.present_report(report)
	await get_tree().process_frame

	var history_outcome: Label = debrief.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/Columns/HistoryColumn/Content/Outcome") as Label
	var run_outcome: Label = debrief.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Comparison/Columns/RunColumn/Content/Outcome") as Label
	var divergence_list: VBoxContainer = debrief.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Divergences/Content/DivergenceList") as VBoxContainer
	var disclaimer: Label = debrief.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Disclaimer") as Label
	var restart_button: Button = debrief.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Buttons/RestartButton") as Button
	var return_button: Button = debrief.get_node("ScrollContainer/CenterContainer/DebriefPanel/Margins/Content/Footer/Buttons/ReturnButton") as Button

	_check(history_outcome.text == "Historical Outcome: KILLED", "debrief displays the historical outcome")
	_check(run_outcome.text == "Your Outcome: ESCAPED", "debrief displays the player outcome")
	_check(divergence_list.get_child_count() == 3, "debrief limits key divergences to three")
	_check(disclaimer.text.contains("SEPARATE FROM BASELINE"), "debrief retains the baseline disclaimer")
	_check(restart_button != null and return_button != null, "debrief provides run navigation buttons")

	var hud: CanvasLayer = DIVERGENCE_HUD_SCRIPT.new()
	get_tree().root.add_child(hud)
	await get_tree().process_frame
	hud.show_divergence(42.0, "Manauzzi took cover early", "The historical route was skipped.")
	_check(hud.is_notification_visible(), "divergence HUD displays a notification")
	_check(hud.get_notification_text().contains("HISTORY ALTERED"), "divergence HUD uses the history-altered callout")
	_check(hud.get_notification_text().contains("Manauzzi took cover early"), "divergence HUD includes the divergence description")

	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _sample_report() -> Dictionary:
	return {
		"valid": true,
		"framing": "SEPARATE FROM BASELINE: this report describes a player-controlled tactical run.",
		"actor": {"name": "Michael Lee Platt"},
		"objective": {"label": "Escape", "status": "SUCCEEDED"},
		"player_outcome": {"result": "ESCAPED", "summary": "Reached the Buick escape marker."},
		"historical_baseline": {
			"source_account": "FBI incident report",
			"outcome": {"status": "KILLED", "summary": "Documented as killed.", "timestamp_seconds": 300.0},
		},
		"comparison": {"status": "DIVERGED"},
		"key_divergences": [
			{"result": "SKIPPED", "historical_timestamp_seconds": 30.0, "detail": "First divergence."},
			{"result": "SKIPPED", "historical_timestamp_seconds": 60.0, "detail": "Second divergence."},
			{"result": "SKIPPED", "historical_timestamp_seconds": 90.0, "detail": "Third divergence."},
			{"result": "SKIPPED", "historical_timestamp_seconds": 120.0, "detail": "Fourth divergence."},
		],
	}


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
