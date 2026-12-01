class_name TimelineEvent
extends Resource

enum EventType {
	FIRE_WEAPON,
	MOVE_TO,
	RELOAD,
	STATE_CHANGE,
	WEAPON_TRANSITION,
	ANNOTATION,
}

enum TimestampConfidence {
	HIGH,
	MEDIUM,
	LOW,
}

enum ArrivalPosture {
	STANDING,
	SEATED,
}

@export var timestamp_seconds: float = 0.0
@export var actor_id: String = ""
@export var event_type: EventType = EventType.FIRE_WEAPON
@export var target_actor_id: String = ""
@export var parameters: Dictionary = {}
@export var event_id: String = ""
@export var sequence: int = 0
@export var description: String = ""
@export var source_account: String = ""
@export var source_reference: String = ""
@export var source_note: String = ""
@export var timestamp_confidence: TimestampConfidence = TimestampConfidence.MEDIUM
@export var disputed: bool = false
