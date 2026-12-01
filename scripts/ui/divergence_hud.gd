extends CanvasLayer

const DISPLAY_DURATION_SECONDS: float = 4.5
const FADE_DURATION_SECONDS: float = 1.25

var _notification_label: Label = null
var _notification_tween: Tween = null


func _ready() -> void:
	layer = 20
	_build_notification_label()


func show_divergence(timestamp_seconds: float, title: String, detail: String) -> void:
	var message: String = _format_message(timestamp_seconds, title, detail)
	_notification_label.text = message
	_notification_label.visible = true
	_notification_label.modulate = Color.WHITE
	if _notification_tween != null and _notification_tween.is_valid():
		_notification_tween.kill()
	_notification_tween = create_tween()
	_notification_tween.tween_interval(DISPLAY_DURATION_SECONDS)
	_notification_tween.tween_property(
		_notification_label,
		"modulate:a",
		0.0,
		FADE_DURATION_SECONDS
	)
	_notification_tween.tween_callback(func() -> void:
		_notification_label.visible = false
	)


func clear_notifications() -> void:
	if _notification_tween != null and _notification_tween.is_valid():
		_notification_tween.kill()
	_notification_label.text = ""
	_notification_label.visible = false


func get_notification_text() -> String:
	return _notification_label.text


func is_notification_visible() -> bool:
	return _notification_label.visible


func _build_notification_label() -> void:
	_notification_label = Label.new()
	_notification_label.name = "DivergenceNotification"
	_notification_label.anchor_left = 0.5
	_notification_label.anchor_right = 0.5
	_notification_label.anchor_top = 0.08
	_notification_label.anchor_bottom = 0.08
	_notification_label.offset_left = -390.0
	_notification_label.offset_right = 390.0
	_notification_label.offset_top = 0.0
	_notification_label.offset_bottom = 96.0
	_notification_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notification_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notification_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notification_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notification_label.add_theme_color_override("font_color", Color(0.93, 0.91, 0.82))
	_notification_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.05, 0.95))
	_notification_label.add_theme_constant_override("outline_size", 7)
	_notification_label.add_theme_font_size_override("font_size", 18)
	_notification_label.visible = false
	add_child(_notification_label)


func _format_message(timestamp_seconds: float, title: String, detail: String) -> String:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Historical sequence altered"
	var clean_detail: String = detail.strip_edges()
	if clean_detail.is_empty():
		return "HISTORY ALTERED: %s" % clean_title
	return "HISTORY ALTERED: %s (%03ds)\n%s" % [clean_title, int(round(timestamp_seconds)), clean_detail]
