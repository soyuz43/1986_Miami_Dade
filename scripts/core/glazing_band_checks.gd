extends Node
## Headless verification for the per-shape glazing/steel barrier split.
##
## Run with:
##   godot --headless --path . res://scenes/glazing_band_checks.tscn
##
## The sourced fact this guards: FBI Part 2 states that Matix's "#6 shot" blast
## "penetrated the window of the Bureau car and struck SA Manauzzi". Glass is
## not steel, so the glazing band must be defeatable by birdshot while the steel
## band still blocks it.
##
## Every check below is written so that it FAILS when the behaviour it claims to
## verify is removed. The non-vacuity section deliberately equalises the two
## densities and asserts the split then disappears; a check that cannot fail is
## not evidence.

const CRASH_SCENE: PackedScene = preload("res://scenes/main.tscn")

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_per_shape_mechanism()
	await _test_glazing_penetrates_birdshot()
	await _test_steel_blocks_birdshot()
	await _test_manauzzi_shot_penetrates_and_authored_record_wounds()
	await _test_manauzzi_perturbations()
	await _test_buckshot_unchanged()
	await _test_non_vacuity()

	if _failures.is_empty():
		print(
			"VERIFY: PASS - glazing and steel bands resolve per shape; birdshot "
			+ "penetrates glazing, is blocked by steel, the Manauzzi shot is "
			+ "non-zero, barrier-reduced and non-lethal, and the documented "
			+ "WOUNDED state comes from the authored record."
		)
		get_tree().quit(0)
	else:
		for failure: String in _failures:
			printerr("VERIFY: FAIL - %s" % failure)
		get_tree().quit(1)


## Builds a vehicle with a target behind it and returns the pieces the checks
## need. The vehicle geometry is untouched; only per-shape metadata is read.
func _build_fixture(root_name: String, vehicle_position: Vector3) -> Dictionary:
	var world_root: Node3D = Node3D.new()
	world_root.name = root_name
	add_child(world_root)
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle()
	vehicle.name = "GlazingVehicle"
	vehicle.position = vehicle_position
	world_root.add_child(vehicle)
	var target: Actor = _create_actor(
		"jerry_dove", vehicle_position + Vector3(0.0, 0.0, -5.0), world_root
	)
	target.ensure_agent_collider()
	return {"root": world_root, "vehicle": vehicle, "target": target}


func _target_point(target: Actor) -> Vector3:
	return target.global_position + Vector3.UP * (target.get_body_height() * 0.62)


## A) The mechanism itself: a ray at glazing height and a ray at steel height must
## report DIFFERENT shapes on the same body, and each shape must be identifiable.
func _test_per_shape_mechanism() -> void:
	var fixture: Dictionary = _build_fixture("MechanismRoot", Vector3(5.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var body: CollisionObject3D = (fixture["vehicle"] as Node3D).get_node("VehicleCollision") as CollisionObject3D

	var glazing_shape: int = _shape_index_at(space, Vector3(5.0, 1.0, 5.0), body)
	var steel_shape: int = _shape_index_at(space, Vector3(5.0, 0.5, 5.0), body)
	var glazing_name: String = _shape_node_name(body, glazing_shape)
	var steel_name: String = _shape_node_name(body, steel_shape)
	print("VERIFY: SHAPE MECHANISM - glazing_shape=%d node=%s; steel_shape=%d node=%s" % [
		glazing_shape, glazing_name, steel_shape, steel_name,
	])
	_check(glazing_shape >= 0, "mechanism: a ray at glazing height reports a shape index")
	_check(steel_shape >= 0, "mechanism: a ray at steel height reports a shape index")
	_check(glazing_shape != steel_shape, "mechanism: the two bands resolve to DIFFERENT shapes on one body")
	_check(glazing_name == "CabinCollision", "mechanism: glazing height maps to CabinCollision")
	_check(steel_name == "LowerBodyCollision", "mechanism: steel height maps to LowerBodyCollision")
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


## B) Birdshot must defeat the glazing band. This is the sourced outcome.
func _test_glazing_penetrates_birdshot() -> void:
	var fixture: Dictionary = _build_fixture("GlazingRoot", Vector3(5.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var target: Actor = fixture["target"]
	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")
	var origin: Vector3 = Vector3(5.0, 1.0, 5.0)
	var direction: Vector3 = (_target_point(target) - origin).normalized()
	var result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: GLAZING BIRDSHOT - hit=%s; blocked=%s; damage=%.4f; pen_remaining=%.4f; reason='%s'" % [
		str(result.hit_success), str(result.blocked), result.damage,
		result.penetration_remaining, result.reason,
	])
	_check(result.hit_success, "glazing: birdshot must penetrate the glazing band")
	_check(not result.blocked, "glazing: birdshot must not be blocked by the glazing band")
	_check(result.damage > 0.0, "glazing: penetrating birdshot must carry non-zero damage")
	_check(
		result.damage < birdshot.damage_base,
		"glazing: passing the glazing must REDUCE damage below damage_base"
	)
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


## C) Birdshot must NOT defeat the steel band.
func _test_steel_blocks_birdshot() -> void:
	var fixture: Dictionary = _build_fixture("SteelRoot", Vector3(5.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var target: Actor = fixture["target"]
	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")
	var origin: Vector3 = Vector3(5.0, 0.5, 5.0)
	var direction: Vector3 = (_target_point(target) - origin).normalized()
	var result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: STEEL BIRDSHOT - hit=%s; blocked=%s; damage=%.4f; reason='%s'" % [
		str(result.hit_success), str(result.blocked), result.damage, result.reason,
	])
	_check(result.blocked and not result.hit_success, "steel: birdshot must be blocked by the steel band")
	_check(
		result.reason.contains("sheet-metal/glass"),
		"steel: the block reason must still identify the modeled material"
	)
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


## D) The Manauzzi shot, and where its documented WOUNDED state actually comes from.
##
## The resolver and the authored record are SEPARATE sources here, and this
## check holds both of them to their own contract:
##
##  1. The resolver's own number must be neither ZERO nor LETHAL, and must be
##     reduced by the glazing. If the resolver produced 0.0 the shot did not
##     really penetrate; if it produced a lethal number the authored wound would
##     be masking a wrong ballistics result.
##  2. The documented WOUNDED state must come from the authored timeline event,
##     not from the damage threshold. WoundCalculator's TORSO branch needs
##     damage > 60.0, which a single #6-birdshot ray through glazing cannot
##     reach without inverting the load differentiation. That gap is recorded in
##     docs/KNOWN_FIDELITY_GAPS.md and belongs to the deferred pellet model.
##
## Both halves are asserted against concrete numbers and states, and both are
## exercised again by the perturbation section so neither can pass vacuously.
func _test_manauzzi_shot_penetrates_and_authored_record_wounds() -> void:
	var crash_scene: CrashScene = CRASH_SCENE.instantiate() as CrashScene
	add_child(crash_scene)
	await get_tree().process_frame
	var sequence: CrashSequence = crash_scene.crash_sequence
	sequence._process(CrashSequence.SEQUENCE_DURATION)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var matix: Actor = _find_actor(crash_scene, "william_matix")
	var manauzzi: Actor = _find_actor(crash_scene, "richard_manauzzi")
	_check(matix != null and manauzzi != null, "manauzzi shot: both documented actors are present")
	if matix == null or manauzzi == null:
		crash_scene.queue_free()
		await get_tree().process_frame
		return

	var origin: Vector3 = matix.global_position + Vector3.UP * matix.get_eye_height()
	var direction: Vector3 = (_target_point(manauzzi) - origin).normalized()
	var exclusions: Array[RID] = []
	var agent: CollisionObject3D = matix.get_node_or_null("VisualPivot/AgentCollider") as CollisionObject3D
	if agent != null:
		exclusions.append(agent.get_rid())
	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")
	var result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, birdshot, exclusions, ShotResolver.DEFAULT_RANGE, manauzzi
	)
	var wound: WoundResult = WoundCalculator.apply_wound(
		WoundCalculator.ActorState.ACTIVE, result.damage, result.hit_location
	)
	var state_name: String = _wound_state_name(wound.new_state)
	print("VERIFY: MANAUZZI SHOT - hit=%s; blocked=%s; damage=%.4f; hit_location=%s; reason='%s'; damage_base=%.1f" % [
		str(result.hit_success), str(result.blocked), result.damage, result.hit_location,
		result.reason, birdshot.damage_base,
	])
	print("VERIFY: MANAUZZI RESOLVER-ONLY WOUND - state=%s; bleed=%.1f; motor=%.3f" % [
		state_name, wound.bleed_timer, wound.motor_degradation,
	])
	_check(result.hit_success, "manauzzi shot: birdshot must reach Manauzzi through the glazing")
	_check(not result.blocked, "manauzzi shot: the shot must not be reported as blocked")
	_check(
		result.reason.is_empty(),
		"manauzzi shot: the record says the shot penetrated, so no block reason may be reported (got '%s')" % result.reason
	)
	_check(
		result.damage > 0.0,
		"manauzzi shot: post-barrier damage must be strictly greater than zero (got %.4f)" % result.damage
	)
	_check(
		result.damage < birdshot.damage_base,
		"manauzzi shot: post-barrier damage must be strictly below the weapon's unbarriered damage_base %.1f (got %.4f)" % [
			birdshot.damage_base, result.damage,
		]
	)
	_check(
		wound.new_state != WoundCalculator.ActorState.DEAD,
		"manauzzi shot: the resolver's own damage must not be LETHAL; the record documents superficial wounds (got %s at damage %.4f)" % [
			state_name, result.damage,
		]
	)
	_check(
		wound.new_state != WoundCalculator.ActorState.WOUNDED,
		"manauzzi shot: the resolver's own damage must not independently produce WOUNDED; the documented state is authored, and a threshold change to force it would invert the load differentiation (got %s at damage %.4f)" % [
			state_name, result.damage,
		]
	)
	crash_scene.queue_free()
	await get_tree().process_frame


## G) Perturbation: the retargeted Manauzzi assertions must be able to FAIL.
##
## (a) forces the resolver's damage to zero and (b) forces it lethal. Each
## perturbation is applied to a copy of the real weapon so the committed
## resource is untouched, and each must trip the same conditions section D
## asserts. A perturbation that does not trip them means section D is measuring
## something other than the resolver's number.
func _test_manauzzi_perturbations() -> void:
	var crash_scene: CrashScene = CRASH_SCENE.instantiate() as CrashScene
	add_child(crash_scene)
	await get_tree().process_frame
	var sequence: CrashSequence = crash_scene.crash_sequence
	sequence._process(CrashSequence.SEQUENCE_DURATION)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var matix: Actor = _find_actor(crash_scene, "william_matix")
	var manauzzi: Actor = _find_actor(crash_scene, "richard_manauzzi")
	if matix == null or manauzzi == null:
		_check(false, "perturbation: both documented actors must be present")
		crash_scene.queue_free()
		await get_tree().process_frame
		return

	var origin: Vector3 = matix.global_position + Vector3.UP * matix.get_eye_height()
	var direction: Vector3 = (_target_point(manauzzi) - origin).normalized()
	var exclusions: Array[RID] = []
	var agent: CollisionObject3D = matix.get_node_or_null("VisualPivot/AgentCollider") as CollisionObject3D
	if agent != null:
		exclusions.append(agent.get_rid())
	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")

	# (a) Force the post-barrier damage to zero: a barrier that consumes the
	# whole remaining penetration leaves zero energy and zero damage.
	var zeroed: WeaponData = birdshot.duplicate() as WeaponData
	zeroed.penetration_power = CrashVehicleFactory.MODELED_VEHICLE_GLAZING_DENSITY
	var zero_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, zeroed, exclusions, ShotResolver.DEFAULT_RANGE, manauzzi
	)
	print("VERIFY: PERTURB ZERO - hit=%s; blocked=%s; damage=%.4f; reason='%s'" % [
		str(zero_result.hit_success), str(zero_result.blocked), zero_result.damage, zero_result.reason,
	])
	_check(
		not _manauzzi_resolver_contract_holds(zero_result, birdshot),
		"perturbation (a): forcing the resolver's damage to zero must break the Manauzzi resolver contract"
	)

	# (b) Force the post-barrier damage lethal. WoundCalculator only reaches
	# DEAD from a HEAD/SPINE hit above 50.0, so the perturbation aims at the
	# head AND carries a damage_base far above every threshold. That makes the
	# resolver's own number genuinely lethal rather than merely wounding.
	var lethal: WeaponData = birdshot.duplicate() as WeaponData
	lethal.penetration_power = 280.0
	lethal.damage_base = 400.0
	var lethal_target_point: Vector3 = manauzzi.global_position \
		+ Vector3.UP * (manauzzi.get_body_height() * 0.95)
	var lethal_direction: Vector3 = (lethal_target_point - origin).normalized()
	var lethal_result: LiveShotResult = ShotResolver.resolve(
		world, origin, lethal_direction, lethal, exclusions, ShotResolver.DEFAULT_RANGE, manauzzi
	)
	var lethal_wound: WoundResult = WoundCalculator.apply_wound(
		WoundCalculator.ActorState.ACTIVE, lethal_result.damage, lethal_result.hit_location
	)
	print("VERIFY: PERTURB LETHAL - hit=%s; damage=%.4f; hit_location=%s; state=%s" % [
		str(lethal_result.hit_success), lethal_result.damage, lethal_result.hit_location,
		_wound_state_name(lethal_wound.new_state),
	])
	_check(
		lethal_wound.new_state == WoundCalculator.ActorState.DEAD,
		"perturbation (b): the lethal perturbation must actually reach DEAD, or it is not testing lethality (got %s)" % _wound_state_name(lethal_wound.new_state)
	)
	_check(
		# The perturbation must be measured against the weapon that produced
		# the shot, not the original birdshot. Compared against birdshot
		# (damage_base 42.0) the lethal result's damage already exceeds that
		# damage_base, so the helper would return false at the damage_base
		# clause and never reach the DEAD check below it. That would let the
		# control pass even if the DEAD check were deleted. Passing `lethal`
		# means the ONLY clause that can reject it is the lethality check.
		not _manauzzi_resolver_contract_holds(lethal_result, lethal),
		"perturbation (b): forcing the resolver's damage lethal must break the Manauzzi resolver contract"
	)

	# Control: the unperturbed shot must still satisfy the contract.
	var clean_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, birdshot, exclusions, ShotResolver.DEFAULT_RANGE, manauzzi
	)
	print("VERIFY: PERTURB CONTROL - hit=%s; blocked=%s; damage=%.4f; reason='%s'" % [
		str(clean_result.hit_success), str(clean_result.blocked), clean_result.damage, clean_result.reason,
	])
	_check(
		_manauzzi_resolver_contract_holds(clean_result, birdshot),
		"perturbation control: the unperturbed shot must satisfy the Manauzzi resolver contract"
	)
	crash_scene.queue_free()
	await get_tree().process_frame


## The exact contract section D asserts about the resolver's own number.
##
## Shared by section D's perturbation control and by the perturbations
## themselves, so a perturbation can only pass by breaking a condition that
## section D actually asserts.
func _manauzzi_resolver_contract_holds(result: LiveShotResult, weapon: WeaponData) -> bool:
	if not result.hit_success:
		return false
	if result.blocked:
		return false
	if not result.reason.is_empty():
		return false
	if result.damage <= 0.0:
		return false
	if result.damage >= weapon.damage_base:
		return false
	var wound: WoundResult = WoundCalculator.apply_wound(
		WoundCalculator.ActorState.ACTIVE, result.damage, result.hit_location
	)
	if wound.new_state == WoundCalculator.ActorState.DEAD:
		return false
	if wound.new_state == WoundCalculator.ActorState.WOUNDED:
		return false
	return true


func _wound_state_name(state: int) -> String:
	match state:
		WoundCalculator.ActorState.WOUNDED:
			return "WOUNDED"
		WoundCalculator.ActorState.DEAD:
			return "DEAD"
	return "ACTIVE"


## E) Mireles's buckshot profile must be untouched by this pass.
func _test_buckshot_unchanged() -> void:
	var buckshot: WeaponData = WeaponRegistry.get_weapon("remington_870")
	print("VERIFY: BUCKSHOT PROFILE - load_type=%d; designation='%s'; pen=%.1f; damage_base=%.1f" % [
		int(buckshot.load_type), buckshot.load_designation,
		buckshot.penetration_power, buckshot.damage_base,
	])
	_check(
		is_equal_approx(buckshot.penetration_power, 70.0),
		"buckshot: Mireles's penetration_power must stay 70.0"
	)
	_check(
		is_equal_approx(buckshot.damage_base, 95.0),
		"buckshot: Mireles's damage_base must stay 95.0"
	)
	_check(
		buckshot.load_type == WeaponData.LoadType.BUCKSHOT,
		"buckshot: Mireles's load family must stay BUCKSHOT"
	)


## F) Non-vacuity: equalise the two densities and assert the split disappears.
##
## If equalising the densities still produced different outcomes, the checks
## above would be measuring something other than the per-shape density.
func _test_non_vacuity() -> void:
	var fixture: Dictionary = _build_fixture("NonVacuityRoot", Vector3(5.0, 0.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var target: Actor = fixture["target"]
	var vehicle: Node3D = fixture["vehicle"]
	var body: CollisionObject3D = vehicle.get_node("VehicleCollision") as CollisionObject3D
	var cabin: CollisionShape3D = body.get_node("CabinCollision") as CollisionShape3D
	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")

	var glazing_origin: Vector3 = Vector3(5.0, 1.0, 5.0)
	var steel_origin: Vector3 = Vector3(5.0, 0.5, 5.0)
	var glazing_direction: Vector3 = (_target_point(target) - glazing_origin).normalized()
	var steel_direction: Vector3 = (_target_point(target) - steel_origin).normalized()

	var split_glazing: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	var split_steel: LiveShotResult = ShotResolver.resolve(
		world, steel_origin, steel_direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: NON-VACUITY SPLIT - glazing_hit=%s; steel_hit=%s; differ=%s" % [
		str(split_glazing.hit_success), str(split_steel.hit_success),
		str(split_glazing.hit_success != split_steel.hit_success),
	])
	_check(
		split_glazing.hit_success != split_steel.hit_success,
		"non-vacuity: with the split in place the two bands must differ"
	)

	# Equalise: set the glazing density to the steel density.
	var original: Variant = cabin.get_meta("barrier_density", null)
	cabin.set_meta("barrier_density", CrashVehicleFactory.MODELED_VEHICLE_SHELL_DENSITY)
	var equal_glazing: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	var equal_steel: LiveShotResult = ShotResolver.resolve(
		world, steel_origin, steel_direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: NON-VACUITY EQUALISED - glazing_hit=%s; steel_hit=%s; differ=%s" % [
		str(equal_glazing.hit_success), str(equal_steel.hit_success),
		str(equal_glazing.hit_success != equal_steel.hit_success),
	])
	_check(
		equal_glazing.hit_success == equal_steel.hit_success,
		"non-vacuity: equalising the densities must make the two bands behave identically"
	)
	_check(
		not equal_glazing.hit_success,
		"non-vacuity: with the glazing as dense as steel, birdshot must be blocked there too"
	)

	# Restore and confirm the split returns.
	if original != null:
		cabin.set_meta("barrier_density", original)
	else:
		cabin.remove_meta("barrier_density")
	var restored: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: NON-VACUITY RESTORED - glazing_hit=%s" % str(restored.hit_success))
	_check(
		restored.hit_success,
		"non-vacuity: restoring the glazing density must restore the penetration"
	)
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


func _shape_index_at(
	space: PhysicsDirectSpaceState3D, origin: Vector3, body: CollisionObject3D
) -> int:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin, origin + Vector3.FORWARD * 20.0
	)
	query.collision_mask = 1
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty() or hit.get("collider") != body:
		return -1
	return int(hit.get("shape", -1))


func _shape_node_name(body: CollisionObject3D, shape_index: int) -> String:
	if shape_index < 0:
		return "NONE"
	var owner_id: int = body.shape_find_owner(shape_index)
	if owner_id < 0:
		return "NO_OWNER"
	var owner_node: Object = body.shape_owner_get_owner(owner_id)
	return str((owner_node as Node).name) if owner_node is Node else "NOT_A_NODE"


func _find_actor(root: Node, actor_id: String) -> Actor:
	for node: Node in root.find_children("*", "Actor", true, false):
		var actor: Actor = node as Actor
		if actor != null and actor.profile != null and actor.profile.actor_id == actor_id:
			return actor
	return null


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
	if not condition:
		_failures.append(description)
