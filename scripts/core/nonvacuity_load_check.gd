extends Node
## Scratch non-vacuity check for the load differentiation.
##
## Asserts birdshot and buckshot produce DIFFERENT barrier outcomes against
## the SAME shell at the SAME range, then equalises the two profiles and
## asserts the difference DISAPPEARS. A difference that survives equalisation
## would mean the check is measuring something other than the load.
##
## Run with:
##   godot --headless --path . res://scenes/nonvacuity_load_check.tscn

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var world_root: Node3D = Node3D.new()
	add_child(world_root)
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle()
	vehicle.name = "ShellVehicle"
	vehicle.position = Vector3(5.0, 0.0, 0.0)
	world_root.add_child(vehicle)
	var target: Actor = _create_actor("jerry_dove", Vector3(5.0, 0.0, -5.0), world_root)
	target.ensure_agent_collider()
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Aim through the STEEL band (LowerBodyCollision, y 0.10-0.82, density
	# 18.0), not the glazing band (CabinCollision, density 11.0). Birdshot
	# (pen 14.0) is blocked there while buckshot (pen 70.0) passes, which is the
	# difference this check is about. At glazing height BOTH loads penetrate,
	# so the difference disappears and the check would fail for a reason that
	# has nothing to do with the load profile.
	var origin: Vector3 = Vector3(5.0, 0.5, 5.0)
	var direction: Vector3 = Vector3.FORWARD
	var world: World3D = get_viewport().world_3d

	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")
	var buckshot: WeaponData = WeaponRegistry.get_weapon("remington_870")

	print("NV: birdshot load_type=%d designation='%s' pen=%.1f dmg=%.1f" % [
		int(birdshot.load_type), birdshot.load_designation, birdshot.penetration_power, birdshot.damage_base,
	])
	print("NV: buckshot load_type=%d designation='%s' pen=%.1f dmg=%.1f" % [
		int(buckshot.load_type), buckshot.load_designation, buckshot.penetration_power, buckshot.damage_base,
	])
	print("NV: shell density=%.1f material='%s'" % [
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_DENSITY,
		CrashVehicleFactory.MODELED_VEHICLE_SHELL_MATERIAL,
	])

	var bird_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, birdshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	var buck_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, buckshot, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("NV: BIRDSHOT hit=%s blocked=%s reason='%s' damage=%.4f" % [
		str(bird_result.hit_success), str(bird_result.blocked), bird_result.reason, bird_result.damage,
	])
	print("NV: BUCKSHOT hit=%s blocked=%s reason='%s' damage=%.4f" % [
		str(buck_result.hit_success), str(buck_result.blocked), buck_result.reason, buck_result.damage,
	])

	var differ: bool = bird_result.hit_success != buck_result.hit_success
	print("NV: ASSERT different_barrier_outcomes=%s" % str(differ))
	if not differ:
		printerr("NV: FAIL - birdshot and buckshot did not differ against the same shell at the same range")
		get_tree().quit(1)
		return

	# Non-vacuity: equalise the profiles. The difference must disappear.
	var equalised_bird: WeaponData = birdshot.duplicate() as WeaponData
	equalised_bird.penetration_power = buckshot.penetration_power
	equalised_bird.damage_base = buckshot.damage_base
	var equalised_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, equalised_bird, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("NV: EQUALISED birdshot pen=%.1f dmg=%.1f hit=%s blocked=%s reason='%s'" % [
		equalised_bird.penetration_power, equalised_bird.damage_base,
		str(equalised_result.hit_success), str(equalised_result.blocked), equalised_result.reason,
	])
	var equalised_matches: bool = equalised_result.hit_success == buck_result.hit_success
	print("NV: ASSERT equalised_matches_buckshot=%s" % str(equalised_matches))
	if not equalised_matches:
		printerr("NV: FAIL - equalising the load profiles did not remove the difference; the check is not measuring the load")
		get_tree().quit(1)
		return

	# And the reverse control: equalise buckshot DOWN to birdshot.
	var equalised_buck: WeaponData = buckshot.duplicate() as WeaponData
	equalised_buck.penetration_power = birdshot.penetration_power
	equalised_buck.damage_base = birdshot.damage_base
	var equalised_buck_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, equalised_buck, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("NV: EQUALISED buckshot pen=%.1f dmg=%.1f hit=%s blocked=%s" % [
		equalised_buck.penetration_power, equalised_buck.damage_base,
		str(equalised_buck_result.hit_success), str(equalised_buck_result.blocked),
	])
	var reverse_matches: bool = equalised_buck_result.hit_success == bird_result.hit_success
	print("NV: ASSERT equalised_buckshot_matches_birdshot=%s" % str(reverse_matches))
	if not reverse_matches:
		printerr("NV: FAIL - lowering buckshot to the birdshot profile did not reproduce the birdshot outcome")
		get_tree().quit(1)
		return

	print("NV: PASS - the barrier-outcome difference is caused by the load profile and disappears when the profiles are equalised.")
	get_tree().quit(0)


func _create_actor(actor_id: String, position: Vector3, parent: Node = null) -> Actor:
	var actor: Actor = Actor.new()
	actor.name = "Actor_%s" % actor_id
	actor.profile = ActorProfileRegistry.get_profile(actor_id)
	actor.position = position
	if parent == null:
		parent = self
	parent.add_child(actor)
	return actor
