class_name AfterActionReport
extends RefCounted

const DEFAULT_TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"
const MAX_DIVERGENCES: int = 3
const HISTORICAL_OUTCOME_SOURCE_ACCOUNT: String = "FBI incident report; FBI historical summary"
const HISTORICAL_OUTCOME_SOURCE_REFERENCE: String = "FBI Vault, Shooting Incident, Miami, Florida, April 11, 1986 (June 5, 1986), Part 1, synopsis; FBI, Fatal Firefight in Miami (April 11, 2011)"
const HISTORICAL_INCIDENT_OUTCOMES: Dictionary = {
	"benjamin_grogan": {"status": "KILLED", "detail": "was killed during the gunfight"},
	"jerry_dove": {"status": "KILLED", "detail": "was killed during the gunfight"},
	"michael_platt": {"status": "KILLED", "detail": "was killed during the gunfight"},
	"william_matix": {"status": "KILLED", "detail": "was killed during the gunfight"},
	"gordon_mcneill": {"status": "SERIOUSLY_WOUNDED", "detail": "was seriously wounded and survived"},
	"edmundo_mireles": {"status": "SERIOUSLY_WOUNDED", "detail": "was seriously wounded and survived"},
	"john_hanlon": {"status": "SERIOUSLY_WOUNDED", "detail": "was seriously wounded and survived"},
	"richard_manauzzi": {"status": "MINOR_WOUND_TREATED_RELEASED", "detail": "received minor wounds and was treated and released"},
	"gilbert_orrantia": {"status": "MINOR_WOUND_TREATED_RELEASED", "detail": "received minor wounds and was treated and released"},
	"ronald_risner": {"status": "UNHARMED", "detail": "was not injured"},
}
const HISTORICAL_OUTCOME_ACTOR_STATES: Dictionary = {
	"KILLED": Actor.ActorState.DEAD,
	"SERIOUSLY_WOUNDED": Actor.ActorState.WOUNDED,
	"MINOR_WOUND_TREATED_RELEASED": Actor.ActorState.WOUNDED,
	"UNHARMED": Actor.ActorState.IDLE,
}


## The role whose slice objective is SURVIVE AND REACH COVER.
##
## Scoped by actor id rather than by a new `ActorProfile.Objective` value, for
## the reason documented on `TacticalShowcase.MANAUZZI_ACTOR_ID`: the enum is
## faction-gated through `has_valid_objective`, which required verifiers assert
## for every roster profile.
const MANAUZZI_ACTOR_ID: String = "richard_manauzzi"
const MANAUZZI_OBJECTIVE_ID: String = "SURVIVE_AND_REACH_COVER"
const MANAUZZI_OBJECTIVE_LABEL: String = "Survive and reach cover"


static func has_actor_state_for_historical_outcome(status: String) -> bool:
	return HISTORICAL_OUTCOME_ACTOR_STATES.has(status)


static func actor_state_for_historical_outcome(status: String) -> Actor.ActorState:
	return int(HISTORICAL_OUTCOME_ACTOR_STATES.get(status, Actor.ActorState.IDLE))


static func generate(
		run: TacticalRunState,
		profile: ActorProfile,
		timeline: TimelineData = null,
		divergence_log: Array[Dictionary] = []
) -> Dictionary:
	if timeline == null:
		timeline = load(DEFAULT_TIMELINE_PATH) as TimelineData
	if run == null or profile == null:
		return {"valid": false, "error": "A tactical run and actor profile are required."}
	if not run.is_ended:
		return {"valid": false, "error": "The tactical run has not ended."}

	var historical_outcome: Dictionary = _historical_outcome(profile, timeline)
	var objective_comparison: Dictionary = _objective_comparison(run, profile, timeline)
	var outcome_comparison: Dictionary = _outcome_comparison(run, historical_outcome, divergence_log)
	var overall_status: String = str(outcome_comparison["status"])
	if overall_status == "UNDETERMINED" and _has_divergences(divergence_log):
		overall_status = "DIVERGED"
	var key_divergences: Array[Dictionary] = _key_divergences(divergence_log)

	return {
		"valid": true,
		"framing": "SEPARATE FROM BASELINE: this report describes a player-controlled tactical run and does not alter the deterministic historical replay.",
		"actor": {
			"id": profile.actor_id,
			"name": profile.display_name,
		},
		"objective": {
			"id": _objective_id_for(profile),
			"label": _objective_label_for(profile),
			"status": run.get_objective_status_name(),
		},
		"player_outcome": {
			"result": run.get_outcome_name(),
			"actor_fate": run.actor_fate,
			"elapsed_seconds": snappedf(run.elapsed_seconds, 0.01),
			"summary": _player_outcome_summary(run, profile),
			"events": run.events.duplicate(true),
		},
		"historical_baseline": {
			"timeline": timeline.timeline_name if timeline != null else "Unavailable",
			"source_account": timeline.source_account if timeline != null else "",
			"source_reference": timeline.source_reference if timeline != null else "",
			"outcome": historical_outcome,
			"objective_milestone": objective_comparison,
		},
		"comparison": {
			"status": overall_status,
			"actor_outcome": outcome_comparison,
			"objective": objective_comparison,
		},
		"key_divergences": key_divergences,
	}


static func _historical_outcome(profile: ActorProfile, timeline: TimelineData) -> Dictionary:
	if HISTORICAL_INCIDENT_OUTCOMES.has(profile.actor_id):
		var incident_outcome: Dictionary = HISTORICAL_INCIDENT_OUTCOMES[profile.actor_id]
		return {
			"status": incident_outcome["status"],
			"summary": "%s %s." % [profile.display_name, incident_outcome["detail"]],
			"timestamp_seconds": -1.0,
			"timestamp_confidence": "UNKNOWN",
			"event_id": "fbi_1986_incident_report",
			"source_account": HISTORICAL_OUTCOME_SOURCE_ACCOUNT,
			"source_reference": HISTORICAL_OUTCOME_SOURCE_REFERENCE,
		}
	if timeline == null:
		return _unknown_outcome("Historical timeline is unavailable.")

	var last_name: String = _surname(profile.display_name)
	var wound_event: TimelineEvent = null
	for event: TimelineEvent in timeline.events:
		if event == null:
			continue
		var description: String = event.description.to_lower()
		if profile.faction == ActorProfile.Faction.SUSPECT \
				and description.contains("both suspects are killed"):
			return {
				"status": "KILLED",
				"summary": "%s is included in the timeline's final-round annotation documenting both suspects killed; Buick entry is an earlier event, not a completed escape." % profile.display_name,
				"timestamp_seconds": event.timestamp_seconds,
				"timestamp_confidence": _confidence_name(event.timestamp_confidence),
				"event_id": event.event_id,
				"source_account": event.source_account,
				"source_reference": event.source_reference,
			}
		if not _description_mentions_actor(description, profile, last_name):
			continue
		if _describes_actor_killed(description, last_name):
			return {
				"status": "KILLED",
				"summary": "%s is documented as killed in this timeline annotation." % profile.display_name,
				"timestamp_seconds": event.timestamp_seconds,
				"timestamp_confidence": _confidence_name(event.timestamp_confidence),
				"event_id": event.event_id,
				"source_account": event.source_account,
				"source_reference": event.source_reference,
			}
		if wound_event == null and _describes_actor_wounded(description, last_name):
			wound_event = event
	if wound_event != null:
		return {
			"status": "WOUNDED_FINAL_FATE_UNKNOWN",
			"summary": "%s is documented as wounded; this timeline does not specify a final fate for this actor." % profile.display_name,
			"timestamp_seconds": wound_event.timestamp_seconds,
			"timestamp_confidence": _confidence_name(wound_event.timestamp_confidence),
			"event_id": wound_event.event_id,
			"source_account": wound_event.source_account,
			"source_reference": wound_event.source_reference,
		}
	return _unknown_outcome("The timeline does not specify a terminal outcome for this actor.")


static func _objective_comparison(
		run: TacticalRunState,
		profile: ActorProfile,
		timeline: TimelineData
) -> Dictionary:
	if profile.actor_id == MANAUZZI_ACTOR_ID:
		return _manauzzi_cover_comparison(run, timeline)
	if profile.objective != ActorProfile.Objective.ESCAPE:
		return {
			"status": "UNDETERMINED",
			"summary": "The timeline does not define a comparable individual neutralize-and-survive objective.",
		}
	if timeline == null:
		return {"status": "UNDETERMINED", "summary": "Historical timeline is unavailable."}
	for event: TimelineEvent in timeline.events:
		if event == null or event.actor_id != profile.actor_id:
			continue
		var description: String = event.description.to_lower()
		if description.contains("buick") and description.contains("enter"):
			var status: String = "MATCHED" if run.objective_status == TacticalRunState.ObjectiveStatus.SUCCEEDED else "DIVERGED"
			return {
				"status": status,
				"summary": "The baseline records this actor entering the Buick at %s; the player's objective %s." % [
					_time_label(event),
					"was met" if status == "MATCHED" else "was not met",
				],
				"timestamp_seconds": event.timestamp_seconds,
				"timestamp_confidence": _confidence_name(event.timestamp_confidence),
				"event_id": event.event_id,
				"source_account": event.source_account,
			}
	return {"status": "UNDETERMINED", "summary": "No actor-specific Buick-entry milestone is recorded in the timeline."}


static func _outcome_comparison(
		run: TacticalRunState,
		historical_outcome: Dictionary,
		divergence_log: Array[Dictionary]
) -> Dictionary:
	var baseline_status: String = str(historical_outcome.get("status", "UNKNOWN"))
	if baseline_status == "KILLED":
		if run.actor_fate == "KILLED":
			return {"status": "MATCHED", "summary": "The player-controlled actor and the documented baseline outcome are both killed."}
		if run.actor_fate.begins_with("ALIVE"):
			return {"status": "DIVERGED", "summary": "The player-controlled actor remained alive at run end; the baseline documents this actor as killed."}
	if baseline_status in ["SERIOUSLY_WOUNDED", "MINOR_WOUND_TREATED_RELEASED", "UNHARMED"] \
			and run.actor_fate == "KILLED":
		return {"status": "DIVERGED", "summary": "The player-controlled actor was killed; the documented baseline records this actor as surviving."}
	if _has_divergences(divergence_log):
		return {"status": "DIVERGED", "summary": "The historical scenario director recorded skipped or diverged historical beats."}
	return {"status": "UNDETERMINED", "summary": "The available timeline does not support a final-outcome comparison for this run."}


static func _key_divergences(divergence_log: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var interruption_event_ids: Dictionary = {}
	for beat: Dictionary in divergence_log:
		if bool(beat.get("interruption", false)):
			interruption_event_ids[str(beat.get("event_id", ""))] = true
	for beat: Dictionary in divergence_log:
		var beat_result: String = str(beat.get("result", ""))
		if beat_result == "SUPERSEDED":
			continue
		if beat_result not in ["SKIPPED", "DIVERGED"]:
			continue
		var interrupted_by_event_id: String = str(beat.get("interrupted_by_event_id", ""))
		if not interrupted_by_event_id.is_empty() and interruption_event_ids.has(interrupted_by_event_id):
			continue
		var detail: String = str(beat.get("detail", ""))
		if bool(beat.get("interruption", false)):
			for followup: Dictionary in divergence_log:
				if str(followup.get("interrupted_by_event_id", "")) != str(beat.get("event_id", "")):
					continue
				if str(followup.get("result", "")) != "SKIPPED":
					continue
				detail += " Subsequent beat %s was skipped as a consequence of this interruption." % str(followup.get("event_id", ""))
		var key_divergence: Dictionary = {
			"event_id": str(beat.get("event_id", "")),
			"event_description": str(beat.get("event_description", "")),
			"historical_timestamp_seconds": float(beat.get("timestamp", 0.0)),
			"result": str(beat.get("result", "")),
			"detail": detail,
			"interruption": bool(beat.get("interruption", false)),
		}
		if beat.has("simulation_timestamp_seconds"):
			key_divergence["simulation_timestamp_seconds"] = float(beat["simulation_timestamp_seconds"])
		result.append(key_divergence)
		if result.size() >= MAX_DIVERGENCES:
			break
	return result


## Compares the Manauzzi slice's cover objective against the sourced record.
##
## The FBI report documents that Manauzzi "exited his vehicle and took shelter
## behind a wall on the west side of 82nd Avenue", which is the milestone this
## objective measures. The report supplies no clock time for it, so no
## timestamp is claimed.
static func _manauzzi_cover_comparison(run: TacticalRunState, timeline: TimelineData) -> Dictionary:
	var status: String = "MATCHED" \
		if run.objective_status == TacticalRunState.ObjectiveStatus.SUCCEEDED \
		else "DIVERGED"
	var summary: String = (
		"The FBI report documents Manauzzi taking shelter behind a wall on the "
		+ "west side of 82nd Avenue; the player's objective %s."
	) % ("was met" if status == "MATCHED" else "was not met")
	if status == "DIVERGED":
		summary += " The record supplies no clock time for reaching cover, so no timing comparison is made."
	return {
		"status": status,
		"summary": summary,
		"timestamp_seconds": -1.0,
		"timestamp_confidence": "UNKNOWN",
		"event_id": "fbi_1986_incident_report_manauzzi_cover",
		"source_account": HISTORICAL_OUTCOME_SOURCE_ACCOUNT,
		"source_reference": HISTORICAL_OUTCOME_SOURCE_REFERENCE,
	}


static func _player_outcome_summary(run: TacticalRunState, profile: ActorProfile) -> String:
	match run.outcome:
		TacticalRunState.RunOutcome.OBJECTIVE_MET:
			if profile.actor_id == MANAUZZI_ACTOR_ID:
				return "Reached cover behind the west wall alive at %.2f tactical seconds." % run.elapsed_seconds
			if profile.objective == ActorProfile.Objective.ESCAPE:
				return "Reached the Buick escape marker at %.2f tactical seconds; vehicle departure is not modeled." % run.elapsed_seconds
			return "Neutralized the opposing participants and remained alive at %.2f tactical seconds." % run.elapsed_seconds
		TacticalRunState.RunOutcome.INCAPACITATED:
			if run.actor_fate == "INCAPACITATED":
				return "The selected actor was incapacitated at %.2f tactical seconds." % run.elapsed_seconds
			return "The selected actor was killed at %.2f tactical seconds." % run.elapsed_seconds
		TacticalRunState.RunOutcome.TIMEOUT:
			if profile.actor_id == MANAUZZI_ACTOR_ID:
				return "The run reached its %.2f-second timeout without cover being reached." % run.elapsed_seconds
			return "The tactical run timed out at %.2f seconds." % run.elapsed_seconds
		TacticalRunState.RunOutcome.TIMELINE_ENDED:
			return "The separate tactical scenario reached its timeline endpoint at %.2f seconds." % run.elapsed_seconds
		TacticalRunState.RunOutcome.FAILED:
			return "The tactical run ended without meeting its objective at %.2f seconds." % run.elapsed_seconds
	return "The tactical run has no terminal result."


static func _description_mentions_actor(description: String, profile: ActorProfile, last_name: String) -> bool:
	return description.contains(last_name) or description.contains(profile.actor_id.replace("_", " "))


static func _surname(display_name: String) -> String:
	var name_parts: PackedStringArray = display_name.split(" ", false)
	var suffixes: Array[String] = ["jr.", "jr", "sr.", "sr", "ii", "iii", "iv"]
	var part_index: int = name_parts.size() - 1
	while part_index >= 0 and suffixes.has(name_parts[part_index].to_lower()):
		part_index -= 1
	if part_index < 0:
		return ""
	return name_parts[part_index].to_lower()


static func _describes_actor_killed(description: String, last_name: String) -> bool:
	if description.contains("killing grogan and dove") \
			and last_name in ["grogan", "dove"]:
		return true
	return description.contains("killing " + last_name) \
		or description.contains(last_name + " is killed") \
		or description.contains(last_name + " was killed")


static func _describes_actor_wounded(description: String, last_name: String) -> bool:
	return description.contains("wounding " + last_name) \
		or description.contains("wounded " + last_name) \
		or description.contains(last_name + " is wounded") \
		or description.contains(last_name + " was wounded")


static func _has_divergences(divergence_log: Array[Dictionary]) -> bool:
	for beat: Dictionary in divergence_log:
		if str(beat.get("result", "")) in ["SKIPPED", "DIVERGED"]:
			return true
	return false


static func _unknown_outcome(summary: String) -> Dictionary:
	return {
		"status": "UNKNOWN",
		"summary": summary,
		"timestamp_seconds": -1.0,
		"timestamp_confidence": "UNKNOWN",
		"event_id": "",
		"source_account": "",
		"source_reference": "",
	}


static func _objective_name(objective: ActorProfile.Objective) -> String:
	match objective:
		ActorProfile.Objective.ESCAPE:
			return "ESCAPE"
		ActorProfile.Objective.NEUTRALIZE_AND_SURVIVE:
			return "NEUTRALIZE_AND_SURVIVE"
	return "UNKNOWN"


## The objective id this run is reported under.
##
## The Manauzzi slice authors its own objective for that role, so the report
## names it rather than the roster's generic neutralize-and-survive value,
## which would misdescribe a run whose player never fires.
static func _objective_id_for(profile: ActorProfile) -> String:
	if profile.actor_id == MANAUZZI_ACTOR_ID:
		return MANAUZZI_OBJECTIVE_ID
	return _objective_name(profile.objective)


## The objective label this run is reported under. See `_objective_id_for`.
static func _objective_label_for(profile: ActorProfile) -> String:
	if profile.actor_id == MANAUZZI_ACTOR_ID:
		return MANAUZZI_OBJECTIVE_LABEL
	return profile.get_objective_label()


static func _confidence_name(confidence: TimelineEvent.TimestampConfidence) -> String:
	match confidence:
		TimelineEvent.TimestampConfidence.HIGH:
			return "HIGH"
		TimelineEvent.TimestampConfidence.MEDIUM:
			return "MEDIUM"
	return "LOW"


static func _time_label(event: TimelineEvent) -> String:
	var qualifier: String = "approximately " if event.timestamp_confidence == TimelineEvent.TimestampConfidence.LOW else ""
	return "%s%.0f relative seconds" % [qualifier, event.timestamp_seconds]
