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

## Headroom multiple applied to the source timeline's own duration.
##
## The run timeout is DERIVED from the record it plays, not hardcoded. The
## previous constant was a flat 300.0 s, which was exactly equal to the
## timeline's `duration_seconds`. At the former 6x playback rate that was
## harmless, because the director reached the endpoint after 50 real seconds
## and left 250 s of slack. At the 1x default the two clocks coincide, so the
## endpoint and the timeout are crossed in the SAME `_process` call: the
## director advances first (`TacticalShowcase._process`), and a divergent run
## that enters the post-record phase at the endpoint would be finalized as
## `TIMEOUT` on the very next tick with zero post-record room.
##
## A run that has not resolved by the record's endpoint continues past it
## under counterfactual rules (`TacticalShowcase._enter_post_record_phase`).
## That phase needs bounded room of its own, and the natural scale for "as
## long as the record itself" is the record's duration. The timeout is
## therefore `duration * TIMEOUT_HEADROOM_FACTOR`: the record's own length,
## plus an equal stretch of post-record play.
const TIMEOUT_HEADROOM_FACTOR: float = 2.0

## Fallback used only when no timeline is available to derive from.
##
## A run with no source timeline has no record to scale against, so the factor
## is applied to a nominal one-minute record. Production always supplies the
## real timeline duration; see `TacticalShowcase.start`.
const NOMINAL_TIMELINE_SECONDS: float = 60.0

## Legacy flat default, retained for callers that pass no timeout and have no
## timeline to derive one from.
const DEFAULT_TIMEOUT_SECONDS: float = NOMINAL_TIMELINE_SECONDS * TIMEOUT_HEADROOM_FACTOR


## The run timeout derived from a source timeline's duration.
##
## Returns `duration_seconds * TIMEOUT_HEADROOM_FACTOR` when a timeline with a
## positive duration is supplied, and `DEFAULT_TIMEOUT_SECONDS` otherwise.
static func derive_timeout_seconds(timeline: TimelineData) -> float:
	if timeline != null and timeline.duration_seconds > 0.0:
		return timeline.duration_seconds * TIMEOUT_HEADROOM_FACTOR
	return DEFAULT_TIMEOUT_SECONDS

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
