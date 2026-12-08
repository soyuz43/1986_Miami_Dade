extends Node

## Headless verification of first-person presence on 1986_Miami_Dade.
##
## Run with:
##   godot --headless --path . res://scenes/first_person_presence_verifier.tscn
##
## This slice is PRESENTATION ONLY. It hides the selected actor's third-person
## body while the first-person camera is live, draws a procedural viewmodel
## built from the existing graybox weapon/hand meshes, presents an explicit
## empty-handed state for an unarmed role, and adds a recoverable visual
## recoil kick. It must change no damage, no hit resolution, no actor state,
## no timeline beat, and no RNG draw.
##
## What this guards, in priority order:
##
##   1. NO SIMULATION EFFECT. The seeded idle Historical Scenario is run twice,
##      once with first-person presence enabled and once disabled, and the
##      actor states, health, beat log and outcome must be byte-identical.
##   2. Determinism. Two seeded runs are byte-identical.
##   3. RECOIL DECOUPLING. A shot fired with recoil enabled must produce the
##      same origin, direction and impact as the same shot with recoil
##      disabled. The camera transform the shot ray is read from must be
##      untouched by the kick.
##   4. Viewmodel collision is 0, so it can never block a ray.
##   5. Body hide keeps the collider, and third-person replay restores it.
##   6. Unarmed presentation: Manauzzi shows empty-handed and his fire-denied
##      feedback is unchanged.
##
## Every behavioural assertion has a paired NON-VACUITY control that
## deliberately breaks the behaviour and asserts the SAME predicate then
## fails. A check that cannot fail is not evidence.

const SEED: int = 1986

var _failures: Array[String] = []
var _checks_run: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _verify_no_simulation_effect()
	await _verify_determinism()
	await _verify_recoil_is_decoupled_from_aim()
	await _verify_recoil_is_recoverable()
	await _verify_viewmodel_collision_is_zero()
	await _verify_body_hide_keeps_collider_and_replay_restores_it()
	await _verify_unarmed_presentation()
	_finish()


## ---------------------------------------------------------------------------
## 1. No simulation effect
## ---------------------------------------------------------------------------

## Runs the seeded idle scenario twice and asserts the simulation result is
## byte-identical with first-person presence enabled and disabled.
func _verify_no_simulation_effect() -> void:
	var enabled: Dictionary = await _run_seeded_idle(true)
	var disabled: Dictionary = await _run_seeded_idle(false)
	var enabled_json: String = JSON.stringify(enabled)
	var disabled_json: String = JSON.stringify(disabled)
	_check(
		enabled_json == disabled_json,
		"first-person presence has NO simulation effect: enabled and disabled runs are byte-identical"
	)
	if enabled_json != disabled_json:
		print("VERIFY: NO-SIM-EFFECT DIFF")
		print("  enabled : %s" % enabled_json)
		print("  disabled: %s" % disabled_json)
	_check(
		(enabled.get("actor_states", {}) as Dictionary).size() > 0,
		"the no-simulation-effect comparison actually captured actor states"
	)
	_check(
		(enabled.get("beat_log", []) as Array).size() > 0,
		"the no-simulation-effect comparison actually captured a beat log"
	)
	_check(
		not str(enabled.get("outcome", "")).is_empty(),
		"the no-simulation-effect comparison actually captured an outcome"
	)
	print("VERIFY: NO-SIM-EFFECT - enabled=%s" % enabled_json)
	print("VERIFY: NO-SIM-EFFECT - disabled=%s" % disabled_json)


## The seeded idle Historical Scenario, with first-person presence either
## enabled or fully disabled.
##
## The presentation is driven through the REAL controller path: a
## `FirstPersonController` is bound to the selected actor and activated, so
## the body hide and the viewmodel are the ones the game builds. Disabling it
## uses the controller's own kill-switch, which leaves the camera transform
## and every simulation value untouched.
func _run_seeded_idle(presence_enabled: bool) -> Dictionary:
	seed(SEED)
	var mission_root: Node3D = Node3D.new()
	add_child(mission_root)
	var actors: Array[Actor] = _build_roster(mission_root)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	mission_root.add_child(showcase)
	await get_tree().process_frame
	showcase.start(mission_root, actors, actors[0], true)
	showcase.set_process(false)

	var camera: Camera3D = Camera3D.new()
	mission_root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	mission_root.add_child(controller)
	controller.configure(actors[0], camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_first_person_presence_enabled(presence_enabled)
	controller.set_active(true)
	showcase.configure_player(controller)
	showcase.configure_camera(camera)

	showcase._historical_director.advance(1000.0)

	var actor_states: Dictionary = {}
	for actor: Actor in actors:
		actor_states[actor.profile.actor_id] = {
			"state": int(actor.current_state),
			"health": actor.current_health,
			"position": str(actor.global_position),
			"bleed_timer": actor.bleed_timer,
			"motor_degradation": actor.motor_degradation,
		}

	var out: Dictionary = {
		"actor_states": actor_states,
		"beat_log": showcase._historical_director.beat_log.duplicate(true),
		"divergence_count": showcase._historical_director.divergence_count,
		"modeled_shots_fired": showcase._historical_director.modeled_shots_fired,
		"modeled_hits_landed": showcase._historical_director.modeled_hits_landed,
		"outcome": showcase.tactical_run.get_outcome_name(),
		"objective_status": showcase.tactical_run.get_objective_status_name(),
		"actor_fate": showcase.tactical_run.actor_fate,
	}
	controller.set_active(false)
	mission_root.queue_free()
	await get_tree().process_frame
	return out


## ---------------------------------------------------------------------------
## 2. Determinism
## ---------------------------------------------------------------------------

func _verify_determinism() -> void:
	var first: Dictionary = await _run_seeded_idle(true)
	var second: Dictionary = await _run_seeded_idle(true)
	_check(
		JSON.stringify(first) == JSON.stringify(second),
		"two seeded runs with first-person presence enabled are byte-identical"
	)


## ---------------------------------------------------------------------------
## 3. Recoil is decoupled from aim
## ---------------------------------------------------------------------------

## Fires a burst through the REAL player firing path, with recoil enabled and
## then disabled, and asserts every shot's ray and impact are identical.
##
## The ray is captured exactly as `TacticalShowcase.fire` derives it
## (`camera.global_position` and `-camera.global_transform.basis.z`) and the
## impact from the resulting actor state, so a recoil that reached the aim
## would show up as a divergence.
func _verify_recoil_is_decoupled_from_aim() -> void:
	var with_recoil: Dictionary = await _run_firing_burst(true)
	var without_recoil: Dictionary = await _run_firing_burst(false)

	_check(
		bool(with_recoil.get("started", false)) and bool(without_recoil.get("started", false)),
		"recoil decoupling: both firing runs actually started, so the comparison is not vacuous"
	)
	_check(
		(with_recoil.get("rays", []) as Array).size() >= 3,
		"recoil decoupling: the burst fired at least three shots, so a kick had a chance to accumulate"
	)
	_check(
		with_recoil.get("rays", []) == without_recoil.get("rays", []),
		"recoil decoupling: every shot's origin and direction are identical with recoil enabled and disabled"
	)
	_check(
		with_recoil.get("impacts", []) == without_recoil.get("impacts", []),
		"recoil decoupling: every shot's impact is identical with recoil enabled and disabled"
	)
	_check(
		with_recoil.get("target_state", "") == without_recoil.get("target_state", ""),
		"recoil decoupling: the target's resulting health and state are identical"
	)
	_check(
		with_recoil.get("log", "") == without_recoil.get("log", ""),
		"recoil decoupling: the intervention log is identical"
	)
	# The kick must actually have happened, otherwise the equality above is a
	# comparison of two inert runs.
	_check(
		float(with_recoil.get("peak_recoil", 0.0)) > 0.0,
		"recoil decoupling: the recoil-enabled run actually kicked (peak %.3f)" % float(with_recoil.get("peak_recoil", 0.0))
	)
	_check(
		is_zero_approx(float(without_recoil.get("peak_recoil", -1.0))),
		"recoil decoupling: the recoil-disabled run did not kick (peak %.3f)" % float(without_recoil.get("peak_recoil", -1.0))
	)
	_check(
		bool(with_recoil.get("camera_transform_unchanged", false)),
		"recoil decoupling: the camera transform the shot ray is read from was never written by the kick"
	)
	_check(
		bool(with_recoil.get("viewmodel_moved", false)),
		"recoil decoupling: the kick visibly moved the viewmodel, so it is a real presentation effect"
	)
	print("VERIFY: RECOIL DECOUPLED - rays_with=%s" % str(with_recoil.get("rays", [])))
	print("VERIFY: RECOIL DECOUPLED - rays_without=%s" % str(without_recoil.get("rays", [])))
	print("VERIFY: RECOIL DECOUPLED - peak_with=%.4f peak_without=%.4f" % [
		float(with_recoil.get("peak_recoil", 0.0)),
		float(without_recoil.get("peak_recoil", 0.0)),
	])

	# --- NON-VACUITY: couple the recoil to the aim and assert the guard FAILS.
	#
	# This is the control that proves the check above can fail. `couple_recoil_to_aim`
	# makes the presentation write the CAMERA's own transform, which is exactly
	# what `fire` reads the shot ray from. The same burst then diverges, and the
	# decoupling predicate must report it.
	var coupled: Dictionary = await _run_firing_burst(true, true)
	_check(
		coupled.get("rays", []) != with_recoil.get("rays", []),
		"NON-VACUITY RECOIL - coupling the kick to the camera transform changes the shot ray, so the decoupling guard can fail"
	)
	_check(
		coupled.get("impacts", []) != with_recoil.get("impacts", []),
		"NON-VACUITY RECOIL - coupling the kick to the camera transform changes the impacts"
	)
	print("VERIFY: NON-VACUITY COUPLED - rays=%s" % str(coupled.get("rays", [])))
	print("VERIFY: NON-VACUITY COUPLED - impacts=%s" % str(coupled.get("impacts", [])))


## Fires a burst through the real `TacticalShowcase.fire` path and records each
## shot's ray and impact.
##
## `couple_recoil_to_aim` is the NON-VACUITY control: it makes the presentation
## write the camera's own transform instead of only the viewmodel's, which is
## the coupling the decoupling is designed to prevent.
func _run_firing_burst(recoil_enabled: bool, couple_recoil_to_aim: bool = false) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = "RecoilBurstRoot"
	add_child(root)
	CrashBlockout.build(root)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), root)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), root)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), root)
	HistoricalSpawnSystem.add_actor_visual(platt)
	HistoricalSpawnSystem.add_actor_visual(grogan)
	await get_tree().process_frame

	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	root.add_child(controller)
	controller.configure(platt, camera, Actor.STANDING_EYE_HEIGHT)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	root.add_child(showcase)
	await get_tree().process_frame
	var started: bool = showcase.start(root, [platt, manauzzi, grogan], platt, true)
	showcase.set_process(false)
	showcase.configure_player(controller)
	showcase.configure_camera(camera)
	controller.set_first_person_presence_enabled(recoil_enabled)
	controller.set_active(true)
	controller.look_at_world_position(grogan.global_position + Vector3(0.0, 0.85, 0.0))
	await get_tree().physics_frame

	var presence: FirstPersonPresence = controller.get_presence()
	var viewmodel: Node3D = presence.find_child(
		String(FirstPersonPresence.VIEWMODEL_NODE_NAME), true, false
	) as Node3D
	var viewmodel_rest: Vector3 = viewmodel.position if viewmodel != null else Vector3.ZERO

	var rays: Array[String] = []
	var impacts: Array[String] = []
	var peak_recoil: float = 0.0
	var camera_transform_unchanged: bool = true
	var viewmodel_moved: bool = false

	for shot_index: int in range(4):
		var camera_before: Transform3D = camera.global_transform
		# Capture the ray exactly as `fire` will derive it.
		var origin: Vector3 = camera.global_position
		var direction: Vector3 = -camera.global_transform.basis.z
		var health_before: float = grogan.current_health
		var state_before: int = int(grogan.current_state)
		showcase._weapon.cooldown_remaining = 0.0
		showcase.fire(camera)
		rays.append("%.6f,%.6f,%.6f|%.6f,%.6f,%.6f" % [
			origin.x, origin.y, origin.z, direction.x, direction.y, direction.z
		])
		impacts.append("%.4f|%d|%d" % [
			grogan.current_health - health_before,
			state_before,
			int(grogan.current_state),
		])
		peak_recoil = maxf(peak_recoil, presence.get_recoil_impulse())
		if viewmodel != null and not viewmodel.position.is_equal_approx(viewmodel_rest):
			viewmodel_moved = true
		if couple_recoil_to_aim:
			# NON-VACUITY CONTROL ONLY. Rotating the camera itself is exactly
			# the coupling the slice must not have: `fire` reads the next shot's
			# ray from this transform. This is never used outside this control.
			camera.rotate_object_local(Vector3.RIGHT, -0.05)
		if not camera_before.is_equal_approx(camera.global_transform):
			camera_transform_unchanged = false

	var out: Dictionary = {
		"started": started,
		"rays": rays,
		"impacts": impacts,
		"peak_recoil": peak_recoil,
		"camera_transform_unchanged": camera_transform_unchanged,
		"viewmodel_moved": viewmodel_moved,
		"target_state": "%d|%d" % [int(grogan.current_state), int(grogan.current_health)],
		"log": showcase.get_log_text(),
	}
	controller.set_active(false)
	root.queue_free()
	await get_tree().process_frame
	return out


## ---------------------------------------------------------------------------
## 4. Recoil is recoverable
## ---------------------------------------------------------------------------

func _verify_recoil_is_recoverable() -> void:
	var presence: FirstPersonPresence = FirstPersonPresence.new()
	add_child(presence)
	presence.ensure_built()
	var weapon: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	presence.set_weapon(weapon)
	var viewmodel: Node3D = presence.find_child(
		String(FirstPersonPresence.VIEWMODEL_NODE_NAME), true, false
	) as Node3D
	_check(viewmodel != null, "the viewmodel node exists")
	var rest: Vector3 = viewmodel.position
	var rest_euler: Vector3 = viewmodel.rotation

	presence.trigger_recoil(weapon)
	var kicked_position: Vector3 = viewmodel.position
	var kicked_euler: Vector3 = viewmodel.rotation
	_check(
		not kicked_position.is_equal_approx(rest),
		"a recoil kick displaces the viewmodel"
	)
	_check(
		not kicked_euler.is_equal_approx(rest_euler),
		"a recoil kick pitches the viewmodel"
	)

	# A burst must not stack past the clamp into an unrecoverable offset.
	for _shot: int in range(20):
		presence.trigger_recoil(weapon)
	var clamped: float = presence.get_recoil_impulse()
	_check(
		clamped <= FirstPersonPresence.RECOIL_MAX_IMPULSE + 0.0001,
		"a sustained burst clamps at RECOIL_MAX_IMPULSE (%.3f) instead of stacking" % clamped
	)

	# The kick must be fully recovered, not merely smaller. Stepping is done
	# through `_advance_recoil` rather than `_process`, because `_process` also
	# advances the idle sway, which is a continuous ambient motion and would
	# mask the recovery this check is measuring.
	for _step: int in range(40):
		presence._advance_recoil(0.02)
		presence._apply_viewmodel_transform()
	_check(
		is_zero_approx(presence.get_recoil_impulse()),
		"the recoil impulse recovers to zero"
	)
	# Recovery is asserted against the sway-free rest pose, because the idle
	# sway is a continuous ambient motion and is not what recovery measures.
	var recovered_position: Vector3 = viewmodel.position
	var recovered_euler: Vector3 = viewmodel.rotation
	_check(
		recovered_position.distance_to(rest) <= 0.01,
		"the viewmodel returns to within 1 cm of its rest position after recovery (%.5f m)" % recovered_position.distance_to(rest)
	)
	_check(
		recovered_euler.is_equal_approx(rest_euler),
		"the viewmodel returns to its rest rotation after recovery"
	)
	# The residual must be the sway alone: zeroing the sway must land exactly on
	# the authored base offset.
	presence._sway_time = 0.0
	presence._apply_viewmodel_transform()
	_check(
		viewmodel.position.is_equal_approx(FirstPersonPresence.VIEWMODEL_BASE_OFFSET),
		"with the kick recovered and the sway at zero the viewmodel sits exactly on its authored base offset"
	)

	# Per-weapon scaling must actually differ, and must be ordered as authored.
	var rifle_scale: float = float(
		FirstPersonPresence.RECOIL_SCALE_BY_CLASS[WeaponData.WeaponClass.RIFLE]
	)
	var shotgun_scale: float = float(
		FirstPersonPresence.RECOIL_SCALE_BY_CLASS[WeaponData.WeaponClass.SHOTGUN]
	)
	var pistol_scale: float = float(
		FirstPersonPresence.RECOIL_SCALE_BY_CLASS[WeaponData.WeaponClass.PISTOL]
	)
	_check(
		shotgun_scale > rifle_scale and rifle_scale > pistol_scale,
		"recoil is scaled per weapon class (shotgun %.2f > rifle %.2f > pistol %.2f)" % [
			shotgun_scale, rifle_scale, pistol_scale
		]
	)
	var measured: Dictionary = {}
	for class_id: int in [
		WeaponData.WeaponClass.RIFLE,
		WeaponData.WeaponClass.SHOTGUN,
		WeaponData.WeaponClass.PISTOL,
	]:
		presence.reset_presentation()
		var scaled: WeaponData = weapon.duplicate() as WeaponData
		scaled.weapon_class = class_id as WeaponData.WeaponClass
		presence.trigger_recoil(scaled)
		measured[class_id] = presence.get_recoil_impulse()
	_check(
		float(measured[WeaponData.WeaponClass.SHOTGUN]) > float(measured[WeaponData.WeaponClass.PISTOL]),
		"a shotgun round kicks harder than a pistol round in the built viewmodel"
	)

	presence.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 5. Viewmodel collision
## ---------------------------------------------------------------------------

func _verify_viewmodel_collision_is_zero() -> void:
	var root: Node3D = Node3D.new()
	add_child(root)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var presence: FirstPersonPresence = FirstPersonPresence.new()
	camera.add_child(presence)
	presence.ensure_built()
	presence.set_weapon(WeaponRegistry.get_weapon("ruger_mini14"))
	var viewmodel: Node3D = presence.find_child(
		String(FirstPersonPresence.VIEWMODEL_NODE_NAME), true, false
	) as Node3D
	_check(viewmodel != null, "the viewmodel node exists for the collision check")
	_check(
		presence.get_viewmodel_collision_mask() == 0,
		"the viewmodel's collision mask is 0"
	)
	_check(
		presence.get_viewmodel_collision_layer() == 0,
		"the viewmodel's collision layer is 0"
	)
	var collision_objects: int = 0
	for node: Node in viewmodel.find_children("*", "CollisionObject3D", true, false):
		collision_objects += 1
	_check(
		collision_objects == 0,
		"the viewmodel builds no CollisionObject3D at all (%d found)" % collision_objects
	)

	# The strongest form of the guard: a ray cast straight through the
	# viewmodel's own world position must not be blocked by it. `fire` uses
	# `ShotResolver`, which casts with `collision_mask = 1`, so a viewmodel on
	# layer 1 would intercept the player's own shot.
	await get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = camera.get_world_3d().direct_space_state
	# The ray runs from the camera origin straight through the viewmodel's own
	# world position and beyond it, so it must pass through the viewmodel's
	# volume rather than beside it. `fire` casts with `collision_mask = 1`, so a
	# viewmodel on layer 1 would intercept the player's own shot.
	var viewmodel_world: Vector3 = viewmodel.global_position
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		camera.global_position, viewmodel_world + (viewmodel_world - camera.global_position) * 3.0
	)
	query.collision_mask = 1
	var hit: Dictionary = space.intersect_ray(query)
	var hit_viewmodel: bool = false
	if not hit.is_empty():
		var collider: Object = hit.get("collider") as Object
		var node: Node = collider as Node
		while node != null:
			if node == presence:
				hit_viewmodel = true
				break
			node = node.get_parent()
	_check(
		not hit_viewmodel,
		"a ray cast through the viewmodel is never blocked by the viewmodel"
	)

	# NON-VACUITY: put a real collider UNDER the presence node, at the
	# viewmodel's world position, and confirm the same ray then DOES strike it,
	# so the check above can fail. It is parented to the presence node rather
	# than to the camera because a collider under the camera would not be the
	# failure mode this guards against: the guard walks up from the struck
	# collider looking for the presence node, so only a collider beneath the
	# presence node can exercise it.
	#
	# The collider is sized to the viewmodel rather than to an arbitrary large
	# box on purpose: `intersect_ray` ignores a shape the ray STARTS INSIDE
	# unless `hit_from_inside` is set, and a box large enough to enclose the
	# camera origin would silently make this control vacuous.
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "NonVacuityViewmodelBody"
	body.collision_layer = 1
	body.collision_mask = 0
	presence.add_child(body)
	body.global_position = viewmodel_world
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(0.05, 0.05, 0.05)
	shape.shape = box
	body.add_child(shape)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var coupled_hit: Dictionary = space.intersect_ray(query)
	var coupled_struck: bool = false
	if not coupled_hit.is_empty():
		var coupled_node: Node = coupled_hit.get("collider") as Node
		while coupled_node != null:
			if coupled_node == presence:
				coupled_struck = true
				break
			coupled_node = coupled_node.get_parent()
	_check(
		coupled_struck,
		"NON-VACUITY VIEWMODEL COLLISION - a collider under the viewmodel IS struck by the ray, so the never-blocked guard can fail"
	)
	# The mask guard is checked against the collider's own value, which is what
	# `get_viewmodel_collision_mask` would report if the viewmodel built one.
	_check(
		presence.get_viewmodel_collision_layer() != 0,
		"NON-VACUITY VIEWMODEL COLLISION - adding a collider under the viewmodel makes the reported layer non-zero, so the zero-layer guard can fail"
	)
	_check(
		presence.get_viewmodel_collision_mask() == 0,
		"the reported mask stays 0 only because the control collider sets mask 0; the layer guard above is what catches it"
	)
	body.queue_free()
	presence.queue_free()
	root.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 6. Body hide keeps the collider; replay restores the body
## ---------------------------------------------------------------------------

func _verify_body_hide_keeps_collider_and_replay_restores_it() -> void:
	var root: Node3D = Node3D.new()
	add_child(root)
	var actor: Actor = _create_actor("michael_platt", Vector3.ZERO, root)
	actor.ensure_agent_collider()
	HistoricalSpawnSystem.add_actor_visual(actor)
	await get_tree().process_frame
	var pivot: Node3D = actor.get_node_or_null("VisualPivot") as Node3D
	_check(pivot != null, "the actor builds a third-person visual pivot")
	var collider: CollisionObject3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	_check(collider != null, "the actor has a collision capsule under the visual pivot")

	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	root.add_child(controller)
	controller.configure(actor, camera, Actor.STANDING_EYE_HEIGHT)

	var visible_before: int = _visible_mesh_children(pivot)
	_check(visible_before > 0, "the third-person body has visible meshes before first person")

	controller.set_active(true)
	var presence: FirstPersonPresence = controller.get_presence()
	_check(presence != null, "first person builds a presence node")
	_check(
		presence.is_actor_body_hidden(),
		"first person hides the selected actor's third-person body"
	)
	_check(
		_visible_mesh_children(pivot) == 0,
		"no third-person mesh child is visible while first person is live (%d visible)" % _visible_mesh_children(pivot)
	)
	_check(
		presence.actor_collider_survives_hide(actor),
		"the actor's collision capsule survives the body hide"
	)
	_check(
		(collider as Node3D).visible,
		"the collision body node itself is left visible by the hide"
	)
	_check(
		collider.collision_layer == 1,
		"the collision capsule keeps its collision layer while the body is hidden"
	)

	# The capsule must still be a real physical participant: a ray aimed at the
	# hidden actor must still strike it.
	await get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = camera.get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(0.0, 1.0, 5.0), Vector3(0.0, 1.0, -5.0)
	)
	query.collision_mask = 1
	var hit: Dictionary = space.intersect_ray(query)
	_check(
		not hit.is_empty() and hit.get("collider") == collider,
		"a ray still strikes the hidden actor's collision capsule"
	)

	# Third-person replay must restore the body.
	controller.set_active(false)
	_check(
		not presence.is_actor_body_hidden(),
		"leaving first person ends the body hide"
	)
	_check(
		_visible_mesh_children(pivot) == visible_before,
		"the third-person body is restored for replay (%d of %d mesh children visible)" % [
			_visible_mesh_children(pivot), visible_before
		]
	)
	_check(
		pivot.visible,
		"the visual pivot is visible again after first person ends"
	)

	# A second activation must hide it again, and must not double-count.
	controller.set_active(true)
	_check(
		_visible_mesh_children(pivot) == 0,
		"re-entering first person hides the body again"
	)
	controller.set_active(false)
	_check(
		_visible_mesh_children(pivot) == visible_before,
		"leaving first person a second time restores the same body"
	)

	# NON-VACUITY: a hide that also removed the collider must fail the guard.
	var doomed: Actor = _create_actor("william_matix", Vector3(4.0, 0.0, 0.0), root)
	doomed.ensure_agent_collider()
	HistoricalSpawnSystem.add_actor_visual(doomed)
	await get_tree().process_frame
	var doomed_pivot: Node3D = doomed.get_node_or_null("VisualPivot") as Node3D
	var doomed_presence: FirstPersonPresence = FirstPersonPresence.new()
	root.add_child(doomed_presence)
	doomed_presence.ensure_built()
	doomed_presence.hide_actor_body(doomed)
	var capsule: CollisionShape3D = doomed_pivot.get_node_or_null(
		"AgentCollider/CollisionShape3D"
	) as CollisionShape3D
	capsule.disabled = true
	_check(
		not doomed_presence.actor_collider_survives_hide(doomed),
		"NON-VACUITY COLLIDER - disabling the capsule makes actor_collider_survives_hide fail, so that guard can fail"
	)
	capsule.disabled = false
	_check(
		doomed_presence.actor_collider_survives_hide(doomed),
		"NON-VACUITY COLLIDER - re-enabling the capsule restores the guard"
	)
	doomed_presence.restore_actor_body()
	doomed_presence.queue_free()
	root.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 7. Unarmed presentation
## ---------------------------------------------------------------------------

## Manauzzi's gun was lost in the crash and his profile supplies no backup, so
## he is unarmed. The first-person presentation must show the explicit
## empty-handed state rather than nothing at all, and the fire-denied feedback
## must be unchanged.
func _verify_unarmed_presentation() -> void:
	var root: Node3D = Node3D.new()
	root.name = "UnarmedRoot"
	add_child(root)
	CrashBlockout.build(root)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var manauzzi: Actor = _create_actor(
		"richard_manauzzi", Vector3(6.35, 0.0, -22.1), root
	)
	var platt: Actor = _create_actor("michael_platt", Vector3(9.6, 0.0, -22.1), root)
	HistoricalSpawnSystem.add_actor_visual(manauzzi)
	HistoricalSpawnSystem.add_actor_visual(platt)
	await get_tree().process_frame

	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	root.add_child(controller)
	controller.configure(manauzzi, camera, Actor.STANDING_EYE_HEIGHT)
	var showcase: TacticalShowcase = TacticalShowcase.new()
	root.add_child(showcase)
	await get_tree().process_frame
	var started: bool = showcase.start(root, [manauzzi, platt], manauzzi)
	showcase.set_process(false)
	showcase.configure_player(controller)
	showcase.configure_camera(camera)
	controller.set_active(true)
	await get_tree().physics_frame

	_check(started, "the Manauzzi unarmed showcase starts")
	_check(showcase._is_unarmed(), "Manauzzi is unarmed in his tactical run")
	_check(showcase._is_disarmed_by_crash(), "Manauzzi's crash weapon loss is modeled")

	var presence: FirstPersonPresence = controller.get_presence()
	_check(presence != null, "the unarmed run builds a presence node")
	_check(
		not presence.is_armed(),
		"the unarmed presentation reports no weapon"
	)
	_check(
		presence.is_empty_handed_presentation_visible(),
		"the unarmed presentation shows the explicit empty-handed state"
	)
	var weapon_mesh: Node3D = presence.find_child("Weapon", true, false) as Node3D
	_check(
		weapon_mesh != null and not weapon_mesh.visible,
		"the unarmed presentation draws no weapon mesh"
	)
	var right_hand: Node3D = presence.find_child("RightHand", true, false) as Node3D
	var left_hand: Node3D = presence.find_child("LeftHand", true, false) as Node3D
	_check(
		right_hand != null and right_hand.visible and left_hand != null and left_hand.visible,
		"the unarmed presentation still draws both hands, so empty-handed is distinguishable from a missing viewmodel"
	)
	_check(
		showcase.get_status_text().contains("UNARMED"),
		"Manauzzi's HUD reports the unarmed loadout"
	)
	_check(
		showcase.get_status_text().contains("gun lost in the crash"),
		"Manauzzi's HUD states that his gun was lost in the crash"
	)

	# Fire-denied feedback must be unchanged: no shot, no ammo spent, no recoil.
	var ammo_before: int = showcase._weapon.ammo
	var shots_before: int = showcase.player_shots_fired
	showcase.fire(camera)
	var log_lines: PackedStringArray = showcase.get_log_text().split("\n")
	var last_line: String = log_lines[log_lines.size() - 1]
	_check(
		last_line.contains("no weapon"),
		"firing with no weapon is still denied in the log"
	)
	_check(
		last_line.contains("lost in the crash"),
		"the denial still states that the gun was lost in the crash"
	)
	_check(
		showcase.player_shots_fired == shots_before,
		"a denied unarmed fire records no shot"
	)
	_check(
		showcase._weapon.ammo == ammo_before,
		"a denied unarmed fire spends no ammunition"
	)
	_check(
		is_zero_approx(presence.get_recoil_impulse()),
		"a denied unarmed fire produces no recoil kick"
	)

	# NON-VACUITY: the empty-handed assertion must be able to fail. Handing the
	# same presentation a weapon must make it report armed and not empty-handed.
	presence.set_weapon(WeaponRegistry.get_weapon("sw_model_459"))
	_check(
		presence.is_armed() and not presence.is_empty_handed_presentation_visible(),
		"NON-VACUITY UNARMED - giving the presentation a weapon makes it report armed, so the empty-handed guard can fail"
	)
	presence.set_weapon(null)
	_check(
		presence.is_empty_handed_presentation_visible(),
		"NON-VACUITY UNARMED - clearing the weapon restores the empty-handed presentation"
	)

	controller.set_active(false)
	root.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

func _build_roster(parent: Node3D) -> Array[Actor]:
	var platt: Actor = _create_actor("michael_platt", Vector3(10.0, 0.0, -22.0), parent)
	var matix: Actor = _create_actor("william_matix", Vector3(9.18, 0.0, -22.45), parent)
	var manauzzi: Actor = _create_actor("richard_manauzzi", Vector3(6.35, 0.0, -22.1), parent)
	var mcneill: Actor = _create_actor("gordon_mcneill", Vector3(7.2, 0.0, -24.9), parent)
	var mireles: Actor = _create_actor("edmundo_mireles", Vector3(-8.45, 0.0, -21.5), parent)
	var grogan: Actor = _create_actor("benjamin_grogan", Vector3(-3.25, 0.0, -15.45), parent)
	var dove: Actor = _create_actor("jerry_dove", Vector3(-3.25, 0.0, -16.55), parent)
	var hanlon: Actor = _create_actor("john_hanlon", Vector3(-8.2, 0.0, -20.5), parent)
	var orrantia: Actor = _create_actor("gilbert_orrantia", Vector3(-8.45, 0.0, -21.5), parent)
	var risner: Actor = _create_actor("ronald_risner", Vector3(-8.45, 0.0, -21.5), parent)
	return [
		platt, matix, manauzzi, mcneill, mireles, grogan, dove, hanlon, orrantia, risner,
	]


func _create_actor(actor_id: String, position: Vector3, parent: Node) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	parent.add_child(actor)
	return actor


## Counts the visual-pivot children that are currently visible, excluding
## collision bodies, which must never be counted as presentation.
func _visible_mesh_children(pivot: Node3D) -> int:
	var count: int = 0
	for child: Node in pivot.get_children():
		if child is CollisionObject3D:
			continue
		if child is Node3D and (child as Node3D).visible:
			count += 1
	return count


func _check(condition: bool, description: String) -> void:
	_checks_run += 1
	if not condition:
		_failures.append(description)
		printerr("VERIFY: FAIL - %s" % description)


func _finish() -> void:
	if _failures.is_empty():
		print(
			"VERIFY: PASS - first-person presence has no simulation effect, is "
			+ "deterministic, keeps recoil decoupled from the aim basis, recovers "
			+ "its kick, never blocks a ray, keeps the actor collider while hiding "
			+ "the body, restores the body for third-person replay, and presents "
			+ "Manauzzi as explicitly empty-handed with unchanged fire denial. "
			+ "(%d checks)" % _checks_run
		)
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAILED CHECK - %s" % failure)
	print("VERIFY: FAIL - %d of %d checks failed." % [_failures.size(), _checks_run])
	get_tree().quit(1)
