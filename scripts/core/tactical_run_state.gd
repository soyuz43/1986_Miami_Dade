class_name TacticalRunState
extends RefCounted

enum RunOutcome {
	NONE,
	OBJECTIVE_MET,
	INCAPACITATED,
	TIMEOUT,
	TIMELINE_ENDED,
	FAILED,
}

enum ObjectiveStatus {
	IN_PROGRESS,
	SUCCEEDED,
	FAILED,
}

const DEFAULT_TIMEOUT_SECONDS: float = 300.0

var actor_id: String = ""
var actor_name: String = ""
var objective: ActorProfile.Objective = ActorProfile.Objective.NEUTRALIZE_AND_SURVIVE
var objective_status: ObjectiveStatus = ObjectiveStatus.IN_PROGRESS
var outcome: RunOutcome = RunOutcome.NONE
var actor_fate: String = "UNKNOWN"
var elapsed_seconds: float = 0.0
var timeout_seconds: float = DEFAULT_TIMEOUT_SECONDS
var is_ended: bool = false
var events: Array[Dictionary] = []


func begin(profile: ActorProfile, timeout: float = DEFAULT_TIMEOUT_SECONDS) -> bool:
	actor_id = ""
	actor_name = ""
	objective = ActorProfile.Objective.NEUTRALIZE_AND_SURVIVE
	objective_status = ObjectiveStatus.IN_PROGRESS
	outcome = RunOutcome.NONE
	actor_fate = "UNKNOWN"
	elapsed_seconds = 0.0
	timeout_seconds = maxf(timeout, 0.01)
	is_ended = false
	events.clear()
	if profile == null or not profile.has_valid_objective():
		return false
	actor_id = profile.actor_id
	actor_name = profile.display_name
	objective = profile.objective
	record_event("RUN_STARTED", "Separate tactical run started.")
	return true


func advance(delta: float) -> bool:
	if is_ended:
		return false
	elapsed_seconds += maxf(delta, 0.0)
	return elapsed_seconds >= timeout_seconds


func record_event(category: String, detail: String) -> void:
	if is_ended:
		return
	events.append({
		"elapsed_seconds": elapsed_seconds,
		"category": category,
		"detail": detail,
	})


func finish(
		final_outcome: RunOutcome,
		final_objective_status: ObjectiveStatus,
		final_actor_fate: String,
		detail: String
) -> bool:
	if is_ended:
		return false
	outcome = final_outcome
	objective_status = final_objective_status
	actor_fate = final_actor_fate
	is_ended = true
	events.append({
		"elapsed_seconds": elapsed_seconds,
		"category": "RUN_ENDED",
		"detail": detail,
	})
	return true


func get_outcome_name() -> String:
	match outcome:
		RunOutcome.OBJECTIVE_MET:
			return "OBJECTIVE_MET"
		RunOutcome.INCAPACITATED:
			return "INCAPACITATED"
		RunOutcome.TIMEOUT:
			return "TIMEOUT"
		RunOutcome.TIMELINE_ENDED:
			return "TIMELINE_ENDED"
		RunOutcome.FAILED:
			return "FAILED"
	return "NONE"


func get_objective_status_name() -> String:
	match objective_status:
		ObjectiveStatus.SUCCEEDED:
			return "SUCCEEDED"
		ObjectiveStatus.FAILED:
			return "FAILED"
	return "IN_PROGRESS"
