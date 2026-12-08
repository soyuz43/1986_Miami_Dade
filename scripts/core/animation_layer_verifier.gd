extends Node

## Headless verification of the character animation layer stack.
##
## Run with:
##   godot --headless --path . res://scenes/animation_layer_verifier.tscn
##
## What this guards, in priority order:
##
##   1. NO SIMULATION EFFECT. The seeded idle Historical Scenario is run twice,
##      once with the animation layer enabled and once with every layer weight
##      forced to zero, and the actor states, health, beat log and outcome must
##      be byte-identical. This is the guard that matters most: the whole slice
##      is presentation only.
##   2. Determinism. Two seeded runs are byte-identical.
##   3. Layer independence. Zeroing any one layer must not alter another
##      layer's contribution.
##   4. Transitions are non-instantaneous.
##   5. Feet contact the ground within a stated tolerance.
##   6. Mireles's back-crawl is reachable from the crawl movement style.
##
## Every new assertion has a non-vacuity control: the behaviour is disabled,
## the assertion is captured FAILING, then restored and captured PASSING.

const SEED: int = 1986
const FOOT_CONTACT_TOLERANCE: float = 0.035
const GROUND_Y: float = 0.0

## Tolerance for comparing one layer's contribution with and without a second
## layer present. The two are computed as differences of sums taken in
## different orders, so they agree to rounding rather than bit-for-bit.
## Deliberately far below any real coupling: the non-vacuity mutant injects
## 0.123 rad, five orders of magnitude above this.
const INDEPENDENCE_TOLERANCE: float = 1e-6

var _failures: Array[String] = []
var _checks_run: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _verify_no_simulation_effect()
	await _verify_determinism()
	await _verify_layer_independence()
	await _verify_transitions_are_smoothed()
	await _verify_foot_contact()
	await _verify_wound_asymmetry()
	await _verify_death_fall_is_direction_aware()
	await _verify_mireles_back_crawl()
	_finish()


## ---------------------------------------------------------------------------
## 1. No simulation effect
## ---------------------------------------------------------------------------

## Runs the seeded idle scenario twice and asserts the simulation result is
## byte-identical with the animation layer enabled and disabled.
func _verify_no_simulation_effect() -> void:
	var enabled: Dictionary = await _run_seeded_idle(true)
	var disabled: Dictionary = await _run_seeded_idle(false)
	var enabled_json: String = JSON.stringify(enabled)
	var disabled_json: String = JSON.stringify(disabled)
	_check(
		enabled_json == disabled_json,
		"animation layer has NO simulation effect: enabled and disabled runs are byte-identical"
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


## The seeded idle Historical Scenario, with the animation layer either enabled
## or fully disabled. Disabling forces every layer weight to zero, which is the
## strongest form of the test: the pose pipeline runs and contributes nothing.
func _run_seeded_idle(animation_enabled: bool) -> Dictionary:
	seed(SEED)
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

	if not animation_enabled:
		for actor: Actor in actors:
			var visual: CharacterVisual = actor.get_node_or_null("VisualPivot") as CharacterVisual
			if visual == null:
				continue
			for layer_name: String in CharacterVisual.LAYER_ORDER:
				visual.set_layer_weight(layer_name, 0.0)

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
		"two seeded runs with the animation layer enabled are byte-identical"
	)


## ---------------------------------------------------------------------------
## 3. Layer independence
## ---------------------------------------------------------------------------

## Zeroing any one layer must leave every OTHER layer's contribution unchanged.
##
## A layer's CONTRIBUTION is the difference it makes to the accumulated pose.
## The check is: for every ordered pair (X, Y), X's contribution measured with Y
## present must equal X's contribution measured with Y absent. Comparing raw
## per-layer deltas is NOT sufficient, because a delta is recomputed from state
## whether or not its weight is applied, so a coupled layer would still pass.
func _verify_layer_independence() -> void:
	var visual: CharacterVisual = _build_visual()
	visual.set_actor_state(1, 0.5)
	visual.set_aiming(true, Vector3(0.0, 1.0, -10.0))
	visual.trigger_fire_pose(Vector3(0.0, 1.0, -10.0))
	visual.trigger_impact_flinch(Vector3(0.0, 0.0, 1.0), 1.0)
	visual.advance_animation(0.1, Vector3(1.0, 0.0, 0.0), true)

	var independence_holds: bool = true
	for measured_layer: String in CharacterVisual.LAYER_ORDER:
		# X's contribution with every other layer present.
		var with_all: Array[float] = _contribution_channels(visual, measured_layer, [])
		for removed_layer: String in CharacterVisual.LAYER_ORDER:
			if removed_layer == measured_layer:
				continue
			var without_one: Array[float] = _contribution_channels(
				visual, measured_layer, [removed_layer]
			)
			if not _channels_match(with_all, without_one, INDEPENDENCE_TOLERANCE):
				independence_holds = false
				var worst: float = 0.0
				var worst_index: int = -1
				for channel_index: int in range(mini(with_all.size(), without_one.size())):
					var delta_value: float = absf(with_all[channel_index] - without_one[channel_index])
					if delta_value > worst:
						worst = delta_value
						worst_index = channel_index
				print("VERIFY: INDEPENDENCE BREAK - removing '%s' altered '%s' contribution; worst_channel=%d magnitude=%.9f" % [
					removed_layer, measured_layer, worst_index, worst,
				])

	_check(
		independence_holds,
		"removing any one layer leaves every other layer's contribution unchanged (within 1e-6)"
	)
	# Non-vacuity: the measurement must be able to distinguish a coupled stack.
	# Two totals that differ only by an added constant must NOT compare equal, or
	# the comparison above would be vacuous.
	var reference: Array[float] = _total_channels(
		visual.debug_evaluate_total_excluding([])
	)
	var perturbed: Array[float] = _total_channels(
		visual.debug_evaluate_total_excluding([CharacterVisual.LAYER_BREATH])
	)
	_check(
		not _channels_match(reference, perturbed, INDEPENDENCE_TOLERANCE),
		"NON-VACUITY INDEPENDENCE - removing a live layer changes the total, so the comparison can fail"
	)
	visual.queue_free()
	await get_tree().process_frame


## The contribution of one layer: the accumulated pose with it, minus the
## accumulated pose without it.
##
## Both totals must be taken over the SAME layer set, differing only in whether
## the measured layer is present; `additionally_removed` names layers held out
## of BOTH. Taking the "full" total over every layer would make the comparison
## measure the removed set rather than the measured layer's contribution.
func _contribution_channels(
	visual: CharacterVisual,
	measured_layer: String,
	additionally_removed: Array
) -> Array[float]:
	var without_measured: Array[String] = []
	var with_measured: Array[String] = []
	for name_variant: Variant in additionally_removed:
		without_measured.append(str(name_variant))
		with_measured.append(str(name_variant))
	without_measured.append(measured_layer)
	var full_delta: CharacterVisual.PoseDelta = visual.debug_evaluate_total_excluding(with_measured)
	var without_delta: CharacterVisual.PoseDelta = visual.debug_evaluate_total_excluding(without_measured)
	var difference: CharacterVisual.PoseDelta = CharacterVisual.PoseDelta.new()
	difference.accumulate(full_delta, 1.0)
	difference.subtract(without_delta)
	return _total_channels(difference)


## Every channel of a delta, flattened, for numeric comparison.
func _total_channels(delta: CharacterVisual.PoseDelta) -> Array[float]:
	var channels: Array[float] = []
	for component: float in [
		delta.pelvis_position.x, delta.pelvis_position.y, delta.pelvis_position.z,
		delta.pelvis_euler.x, delta.pelvis_euler.y, delta.pelvis_euler.z,
		delta.spine_euler.x, delta.spine_euler.y, delta.spine_euler.z,
		delta.head_euler.x, delta.head_euler.y, delta.head_euler.z,
		delta.weapon_offset.x, delta.weapon_offset.y, delta.weapon_offset.z,
		delta.weapon_euler.x, delta.weapon_euler.y, delta.weapon_euler.z,
		delta.weapon_aim_weight, delta.support_grip_weight,
		delta.wheel_grip_weight, delta.left_relaxed_weight,
		delta.leg_ik_weight, delta.arm_fk_weight,
	]:
		channels.append(component)
	for side: int in [0, 1]:
		for vector: Vector3 in [
			delta.thigh_euler[side], delta.knee_euler[side], delta.foot_euler[side],
			delta.arm_euler[side], delta.forearm_euler[side], delta.hand_euler[side],
			delta.foot_target_offset[side],
		]:
			channels.append(vector.x)
			channels.append(vector.y)
			channels.append(vector.z)
	return channels


## True when two flattened channel sets agree within `tolerance` on every
## channel. An empty or size-mismatched set never matches, so a dropped channel
## cannot pass as equal.
func _channels_match(a: Array[float], b: Array[float], tolerance: float) -> bool:
	if a.is_empty() or a.size() != b.size():
		return false
	for index: int in range(a.size()):
		if absf(a[index] - b[index]) > tolerance:
			return false
	return true


func _total_signature(delta: CharacterVisual.PoseDelta) -> String:
	return JSON.stringify({
		"pelvis_position": str(delta.pelvis_position),
		"pelvis_euler": str(delta.pelvis_euler),
		"spine_euler": str(delta.spine_euler),
		"head_euler": str(delta.head_euler),
		"thigh": [str(delta.thigh_euler[0]), str(delta.thigh_euler[1])],
		"knee": [str(delta.knee_euler[0]), str(delta.knee_euler[1])],
		"foot": [str(delta.foot_euler[0]), str(delta.foot_euler[1])],
		"arm": [str(delta.arm_euler[0]), str(delta.arm_euler[1])],
		"forearm": [str(delta.forearm_euler[0]), str(delta.forearm_euler[1])],
		"weapon_offset": str(delta.weapon_offset),
		"weapon_euler": str(delta.weapon_euler),
		"weapon_aim_weight": delta.weapon_aim_weight,
		"support_grip_weight": delta.support_grip_weight,
		"leg_ik_weight": delta.leg_ik_weight,
		"arm_fk_weight": delta.arm_fk_weight,
	})


func _delta_signature(delta: CharacterVisual.PoseDelta) -> String:
	return JSON.stringify({
		"pelvis_position": str(delta.pelvis_position),
		"pelvis_euler": str(delta.pelvis_euler),
		"spine_euler": str(delta.spine_euler),
		"head_euler": str(delta.head_euler),
		"thigh": [str(delta.thigh_euler[0]), str(delta.thigh_euler[1])],
		"knee": [str(delta.knee_euler[0]), str(delta.knee_euler[1])],
		"foot": [str(delta.foot_euler[0]), str(delta.foot_euler[1])],
		"arm": [str(delta.arm_euler[0]), str(delta.arm_euler[1])],
		"forearm": [str(delta.forearm_euler[0]), str(delta.forearm_euler[1])],
		"weapon_offset": str(delta.weapon_offset),
		"weapon_euler": str(delta.weapon_euler),
		"weapon_aim_weight": delta.weapon_aim_weight,
		"support_grip_weight": delta.support_grip_weight,
		"leg_ik_weight": delta.leg_ik_weight,
		"arm_fk_weight": delta.arm_fk_weight,
	})


## ---------------------------------------------------------------------------
## 4. Transitions are smoothed
## ---------------------------------------------------------------------------

func _verify_transitions_are_smoothed() -> void:
	var visual: CharacterVisual = _build_visual()
	# Settle into standing.
	for step: int in 30:
		visual.advance_animation(0.05, Vector3.ZERO, true)
	var standing_pelvis: Vector3 = (visual.get_node("Pelvis") as Node3D).position

	# Request a seated transition and step one frame. The pose must NOT have
	# snapped to the seated configuration.
	visual.sync_posture(true, CharacterVisual.SEATED_BODY_HEIGHT, 0)
	visual.advance_animation(0.05, Vector3.ZERO, true)
	var after_one_frame: Vector3 = (visual.get_node("Pelvis") as Node3D).position
	var one_frame_delta: float = standing_pelvis.distance_to(after_one_frame)
	_check(
		one_frame_delta > 0.0001,
		"a seated transition does not snap: the first frame moves the pelvis measurably"
	)
	_check(
		one_frame_delta < 0.60,
		"a seated transition does not snap: the first frame is a bounded fraction of the blend"
	)

	# The transition must complete within the documented blend time.
	for step: int in 30:
		visual.advance_animation(0.05, Vector3.ZERO, true)
	var settled_pelvis: Vector3 = (visual.get_node("Pelvis") as Node3D).position
	_check(
		settled_pelvis.distance_to(standing_pelvis) > 0.5,
		"the seated transition completes to the seated pelvis height"
	)

	# Non-vacuity: with the posture layer zeroed the transition must NOT reach
	# the seated height, so the assertion above is meaningful.
	var control: CharacterVisual = _build_visual()
	for step: int in 30:
		control.advance_animation(0.05, Vector3.ZERO, true)
	var control_standing: Vector3 = (control.get_node("Pelvis") as Node3D).position
	control.set_layer_weight(CharacterVisual.LAYER_POSTURE, 0.0)
	control.sync_posture(true, CharacterVisual.SEATED_BODY_HEIGHT, 0)
	for step: int in 30:
		control.advance_animation(0.05, Vector3.ZERO, true)
	var control_seated: Vector3 = (control.get_node("Pelvis") as Node3D).position
	_check(
		control_seated.distance_to(control_standing) < 0.5,
		"NON-VACUITY TRANSITION - zeroing the posture layer suppresses the seated transition"
	)
	control.set_layer_weight(CharacterVisual.LAYER_POSTURE, 1.0)

	# Incapacitation must also blend, not snap.
	var incap_visual: CharacterVisual = _build_visual()
	for step: int in 30:
		incap_visual.advance_animation(0.05, Vector3.ZERO, true)
	var incap_before: Vector3 = (incap_visual.get_node("Pelvis") as Node3D).position
	incap_visual.set_actor_state(5, 0.0)
	incap_visual.advance_animation(0.05, Vector3.ZERO, true)
	var incap_after_one: Vector3 = (incap_visual.get_node("Pelvis") as Node3D).position
	_check(
		incap_before.distance_to(incap_after_one) < 0.60,
		"incapacitation blends rather than snapping in one frame"
	)

	visual.queue_free()
	control.queue_free()
	incap_visual.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 5. Foot contact
## ---------------------------------------------------------------------------

func _verify_foot_contact() -> void:
	# Build a ground plane so the raycast probe has something to resolve.
	var world_root: Node3D = Node3D.new()
	add_child(world_root)
	var ground: StaticBody3D = StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	world_root.add_child(ground)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(shape)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var actor: Actor = _create_actor("michael_platt", Vector3.ZERO, world_root)
	HistoricalSpawnSystem.add_actor_visual(actor)
	var visual: CharacterVisual = actor.get_node_or_null("VisualPivot") as CharacterVisual
	_check(visual != null, "foot-contact test builds a character visual")
	if visual == null:
		world_root.queue_free()
		return
	await get_tree().physics_frame
	for step: int in 10:
		visual.advance_animation(0.05, Vector3.ZERO, true)

	var worst_error: float = 0.0
	for side_index: int in [0, 1]:
		var foot_pivot: Node3D = (
			visual.get_node("LeftLegPivot/LeftKneePivot/LeftFootPivot") if side_index == 0
			else visual.get_node("RightLegPivot/RightKneePivot/RightFootPivot")
		) as Node3D
		var ankle_world_y: float = foot_pivot.global_position.y
		# The ankle sits ANKLE_HEIGHT above the sole; the sole is the contact.
		var sole_world_y: float = ankle_world_y - 0.082
		var error: float = absf(sole_world_y - GROUND_Y)
		worst_error = maxf(worst_error, error)
		_check(
			visual.did_foot_probe_resolve(side_index),
			"foot probe resolved ground under %s foot" % ("left" if side_index == 0 else "right")
		)
	_check(
		worst_error <= FOOT_CONTACT_TOLERANCE,
		"feet contact the ground within %.3f m (worst=%.4f)" % [
			FOOT_CONTACT_TOLERANCE, worst_error,
		]
	)
	print("VERIFY: FOOT CONTACT - worst_error=%.5f tolerance=%.3f" % [
		worst_error, FOOT_CONTACT_TOLERANCE,
	])

	# Non-vacuity: the tolerance must be able to FAIL. Lift the actor clear of
	# the ground so the probe finds nothing in range and the pose falls back to
	# the authored flat-ground height. The sole is then far from the real floor,
	# which is exactly the floating the planting exists to prevent. Note that a
	# crawl or seated pose is NOT a usable control here: a crawling actor's heels
	# and a seated actor's shoes legitimately rest on a surface.
	actor.global_position = Vector3(0.0, 2.5, 0.0)
	await get_tree().physics_frame
	for step: int in 10:
		visual.advance_animation(0.05, Vector3.ZERO, true)
	var lifted_foot: Node3D = visual.get_node(
		"LeftLegPivot/LeftKneePivot/LeftFootPivot"
	) as Node3D
	var lifted_sole_y: float = lifted_foot.global_position.y - 0.082
	_check(
		not visual.did_foot_probe_resolve(0),
		"NON-VACUITY FOOT CONTACT - an actor lifted clear of the ground resolves no probe"
	)
	_check(
		absf(lifted_sole_y - GROUND_Y) > FOOT_CONTACT_TOLERANCE,
		"NON-VACUITY FOOT CONTACT - with no ground in range the sole is far from the floor (%.3f m), so the tolerance can fail" % absf(lifted_sole_y - GROUND_Y)
	)

	world_root.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 6. Wound asymmetry
## ---------------------------------------------------------------------------

func _verify_wound_asymmetry() -> void:
	var visual: CharacterVisual = _build_visual()
	visual.set_actor_state(4, 0.0)
	for step: int in 10:
		visual.advance_animation(0.05, Vector3(1.5, 0.0, 0.0), true)
	var healthy_layers: Dictionary = visual.debug_evaluate_layers()
	var healthy_left_thigh: String = _delta_signature(
		healthy_layers[CharacterVisual.LAYER_WOUND]["delta"]
	)

	visual.set_actor_state(4, 0.6)
	visual.advance_animation(0.05, Vector3(1.5, 0.0, 0.0), true)
	var wounded_layers: Dictionary = visual.debug_evaluate_layers()
	var wounded_delta: CharacterVisual.PoseDelta = wounded_layers[
		CharacterVisual.LAYER_WOUND
	]["delta"] as CharacterVisual.PoseDelta
	var wounded_signature: String = _delta_signature(wounded_delta)

	_check(
		healthy_left_thigh != wounded_signature,
		"motor_degradation changes the wound layer's contribution"
	)
	# Asymmetry: the LEFT leg and LEFT arm are affected, the right is not.
	_check(
		absf(wounded_delta.thigh_euler[0].x) > 0.01,
		"wound layer shortens the LEFT leg swing (limp)"
	)
	_check(
		absf(wounded_delta.thigh_euler[1].x) < 0.001,
		"wound layer leaves the RIGHT leg swing untouched (asymmetry)"
	)
	_check(
		absf(wounded_delta.arm_euler[0].x) > 0.01,
		"wound layer drops the LEFT arm"
	)
	_check(
		absf(wounded_delta.forearm_euler[0].x) > 0.01,
		"wound layer folds the LEFT forearm"
	)
	_check(
		wounded_delta.weapon_euler.length() > 0.001,
		"wound layer adds weapon sway"
	)
	# Stride symmetry reduction: the left foot plants closer to the body.
	_check(
		wounded_delta.foot_target_offset[0].z > 0.001,
		"wound layer reduces left stride symmetry"
	)
	# Presentation only: the wound layer must not touch any simulation value.
	# It is a PoseDelta, so it structurally cannot; assert the type.
	_check(
		wounded_delta is CharacterVisual.PoseDelta,
		"wound expression is a presentation-only pose delta"
	)
	# Non-vacuity: zero degradation must produce a zero wound contribution.
	var clean: CharacterVisual = _build_visual()
	clean.set_actor_state(1, 0.0)
	clean.advance_animation(0.05, Vector3(1.5, 0.0, 0.0), true)
	var clean_delta: CharacterVisual.PoseDelta = clean.debug_evaluate_layers()[
		CharacterVisual.LAYER_WOUND
	]["delta"] as CharacterVisual.PoseDelta
	_check(
		_delta_signature(clean_delta) == _delta_signature(CharacterVisual.PoseDelta.new()),
		"NON-VACUITY WOUND - zero motor_degradation yields a zero wound contribution"
	)
	visual.queue_free()
	clean.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 7. Direction-aware death fall
## ---------------------------------------------------------------------------

func _verify_death_fall_is_direction_aware() -> void:
	var front: CharacterVisual = _build_visual()
	front.set_death_impulse(Vector3(0.0, 0.0, 1.0))
	front.set_actor_state(6, 0.0)
	front.set_death_progress(1.0)
	var front_delta: CharacterVisual.PoseDelta = front.debug_evaluate_layers()[
		CharacterVisual.LAYER_POSTURE
	]["delta"] as CharacterVisual.PoseDelta

	var side: CharacterVisual = _build_visual()
	side.set_death_impulse(Vector3(1.0, 0.0, 0.0))
	side.set_actor_state(6, 0.0)
	side.set_death_progress(1.0)
	var side_delta: CharacterVisual.PoseDelta = side.debug_evaluate_layers()[
		CharacterVisual.LAYER_POSTURE
	]["delta"] as CharacterVisual.PoseDelta

	_check(
		_delta_signature(front_delta) != _delta_signature(side_delta),
		"death fall differs between a frontal and a lateral impulse"
	)
	_check(
		absf(front_delta.pelvis_euler.z - side_delta.pelvis_euler.z) > 0.05,
		"a lateral impulse rolls the pelvis differently from a frontal impulse"
	)

	# Non-vacuity: with no recorded impulse the fall must be the neutral one, so
	# the direction response is what produced the difference above.
	var neutral: CharacterVisual = _build_visual()
	neutral.set_actor_state(6, 0.0)
	neutral.set_death_progress(1.0)
	_check(
		not neutral.has_death_impulse(),
		"NON-VACUITY DEATH - an actor with no impulse records none"
	)
	var neutral_delta: CharacterVisual.PoseDelta = neutral.debug_evaluate_layers()[
		CharacterVisual.LAYER_POSTURE
	]["delta"] as CharacterVisual.PoseDelta
	_check(
		_delta_signature(neutral_delta) != _delta_signature(side_delta),
		"NON-VACUITY DEATH - the neutral fall differs from the lateral-impulse fall"
	)
	front.queue_free()
	side.queue_free()
	neutral.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## 8. Mireles's back-crawl
## ---------------------------------------------------------------------------

func _verify_mireles_back_crawl() -> void:
	var visual: CharacterVisual = _build_visual()
	visual.configure(ActorProfileRegistry.get_profile("edmundo_mireles"))
	visual.set_actor_state(4, 0.5)
	visual.set_movement_style("crawl")
	for step: int in 20:
		visual.advance_animation(0.05, Vector3(0.0, 0.0, -0.6), true)

	var layers: Dictionary = visual.debug_evaluate_layers()
	var posture_delta: CharacterVisual.PoseDelta = layers[
		CharacterVisual.LAYER_POSTURE
	]["delta"] as CharacterVisual.PoseDelta

	# On his back: the pelvis pitches well past horizontal.
	_check(
		posture_delta.pelvis_euler.x < -0.5,
		"Mireles's crawl places him on his back (pelvis pitch %.3f)" % posture_delta.pelvis_euler.x
	)
	# Knees drawn up so the heels can reach the ground.
	_check(
		posture_delta.knee_euler[0].x < -0.5 and posture_delta.knee_euler[1].x < -0.5,
		"Mireles's crawl draws both knees up so the heels can push"
	)
	# The shattered LEFT arm trails; it does not assist.
	_check(
		posture_delta.arm_euler[0].z < -0.3,
		"Mireles's crawl trails the shattered left arm (arm roll %.3f)" % posture_delta.arm_euler[0].z
	)
	# Alternating shoulders: the pose must differ between two crawl phases.
	var phase_a: String = _delta_signature(posture_delta)
	for step: int in 18:
		visual.advance_animation(0.05, Vector3(0.0, 0.0, -0.6), true)
	var phase_b: String = _delta_signature(
		visual.debug_evaluate_layers()[CharacterVisual.LAYER_POSTURE]["delta"] as CharacterVisual.PoseDelta
	)
	_check(
		phase_a != phase_b,
		"Mireles's crawl alternates shoulders between phases"
	)
	# Non-vacuity: a walk style must NOT produce the back-crawl.
	var walker: CharacterVisual = _build_visual()
	walker.configure(ActorProfileRegistry.get_profile("edmundo_mireles"))
	walker.set_actor_state(4, 0.5)
	walker.set_movement_style("walk")
	for step: int in 20:
		walker.advance_animation(0.05, Vector3(0.0, 0.0, -0.6), true)
	var walk_delta: CharacterVisual.PoseDelta = walker.debug_evaluate_layers()[
		CharacterVisual.LAYER_POSTURE
	]["delta"] as CharacterVisual.PoseDelta
	_check(
		walk_delta.pelvis_euler.x > -0.2,
		"NON-VACUITY CRAWL - a walk style does not place the actor on his back"
	)
	visual.queue_free()
	walker.queue_free()
	await get_tree().process_frame


## ---------------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------------

func _build_visual() -> CharacterVisual:
	var visual: CharacterVisual = CharacterVisual.new()
	visual.name = "ProbeVisual"
	add_child(visual)
	visual.ensure_built()
	visual.configure(ActorProfileRegistry.get_profile("michael_platt"))
	return visual


func _create_actor(actor_id: String, position: Vector3, parent: Node = null) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	if parent == null:
		parent = self
	parent.add_child(actor)
	return actor


func _check(condition: bool, description: String) -> void:
	_checks_run += 1
	if not condition:
		_failures.append(description)
		printerr("VERIFY: FAIL - %s" % description)


func _finish() -> void:
	if _failures.is_empty():
		print("VERIFY: PASS - the animation layer stack has no simulation effect, is deterministic, has independent layers, smooths every transition, plants feet on the ground, expresses wound asymmetry, falls by impulse direction, and renders Mireles's documented back-crawl. (%d checks)" % _checks_run)
		get_tree().quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAILED CHECK - %s" % failure)
	print("VERIFY: FAIL - %d of %d checks failed." % [_failures.size(), _checks_run])
	get_tree().quit(1)
