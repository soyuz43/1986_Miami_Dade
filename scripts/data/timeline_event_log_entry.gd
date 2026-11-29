class_name TimelineEventLogEntry
extends Resource

@export var sequence_number: int = 0
@export var simulation_time: float = 0.0
@export var event_id: String = ""
@export var actor_id: String = ""
@export var event_type: int = TimelineEvent.EventType.ANNOTATION
@export var target_actor_id: String = ""
@export var result: String = "EXECUTED"
@export var description: String = ""
@export var source_account: String = ""
@export var source_reference: String = ""
@export var timestamp_confidence: int = TimelineEvent.TimestampConfidence.MEDIUM
@export var disputed: bool = false
