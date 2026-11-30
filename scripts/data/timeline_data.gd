class_name TimelineData
extends Resource

@export var timeline_name: String = ""
@export var source_account: String = ""
@export var source_reference: String = ""
@export var source_notes: String = ""
@export var duration_seconds: float = 0.0
@export var events: Array[TimelineEvent] = []
