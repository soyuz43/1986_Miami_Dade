extends Node
## Scratch capture: dumps the idle Historical Scenario run and the intervention
## run as JSON for pre/post byte comparison. Uses only APIs present both before
## and after the glazing pass.
##
## Run with:
##   godot --headless --path . res://scenes/capture_idle_intervention.tscn

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var idle: Dictionary = await _run_idle()
	var intervention: Dictionary = await _run_intervention()
	print("CAPTURE_JSON_BEGIN")
	print(JSON.stringify({"idle": idle, "intervention": intervention}, "  "))
	print("CAPTURE_JSON_END")
	get_tree().quit(0)


func _run_idle() -> Dictionary:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	showcase.start(mission_root, actors, orrantia, true)
	showcase.set_process(false)
	showcase._historical_director.advance(1000.0)
	var out: Dictionary = {
		"aar": showcase.after_action_report,
		"outcome": {
			"outcome": showcase.tactical_run.get_outcome_name(),
			"objective_status": showcase.tactical_run.get_objective_status_name(),
			"actor_fate": showcase.tactical_run.actor_fate,
			"selected_state": int(orrantia.current_state),
			"platt_state": int(platt.current_state),
			"matix_state": int(matix.current_state),
			"manauzzi_state": int(manauzzi.current_state),
			"mireles_state": int(mireles.current_state),
			"manauzzi_health": manauzzi.current_health,
		},
		"beat_log": showcase._historical_director.beat_log,
		"divergence_count": showcase._historical_director.divergence_count,
		"modeled_shots_fired": showcase._historical_director.modeled_shots_fired,
		"modeled_hits_landed": showcase._historical_director.modeled_hits_landed,
	}
	mission_root.queue_free()
	await get_tree().process_frame
	return out


func _run_intervention() -> Dictionary:
	seed(1986)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -21.5), mission_root)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), mission_root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), mission_root)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), mission_root)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), mission_root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), mission_root)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), mission_root)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), mission_root)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), mission_root)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), mission_root)
	var actors: Array[Actor] = [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	showcase.start(mission_root, actors, orrantia, true)
	showcase.set_process(false)
	## PLAYBACK-RATE CORRECTION, not a behaviour change.
	##
	## `95.25 / 6.0` was a 6x-to-historical back-conversion: it advanced 15.875
	## real seconds to reach historical 95.25. At the 1x default the real delta
	## and the historical target are the same number, so the division is gone
	## and the intervention lands at the same historical instant as before.
	showcase._historical_director.advance(95.25)
	showcase._apply_player_damage(platt, 1000.0, "torso")
	showcase._historical_director.advance(1000.0)
	var out: Dictionary = {
		"aar": showcase.after_action_report,
		"outcome": {
			"outcome": showcase.tactical_run.get_outcome_name(),
			"objective_status": showcase.tactical_run.get_objective_status_name(),
			"actor_fate": showcase.tactical_run.actor_fate,
			"mireles_state": int(mireles.current_state),
			"grogan_state": int(grogan.current_state),
			"dove_state": int(dove.current_state),
			"platt_state": int(platt.current_state),
			"manauzzi_state": int(manauzzi.current_state),
		},
		"beat_log": showcase._historical_director.beat_log,
		"divergence_count": showcase._historical_director.divergence_count,
		"modeled_shots_fired": showcase._historical_director.modeled_shots_fired,
		"modeled_hits_landed": showcase._historical_director.modeled_hits_landed,
	}
	mission_root.queue_free()
	await get_tree().process_frame
	return out


func _create_actor(actor_id: String, position: Vector3, parent: Node = null) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	if parent == null:
		parent = self
	parent.add_child(actor)
	return actor
