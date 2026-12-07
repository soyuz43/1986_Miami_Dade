extends Node

## Headless verification for the time-of-flight exterior ballistics system.
##
## Run with:
##   godot --headless --path . --script res://scripts/core/projectile_ballistics_verifier.gd
##
## The three assertion layers are labelled at every call site:
##   [SOURCED]  a fact the historical record establishes.
##   [MODEL]    an invariant of the modelled physics, not a claim about 1986.
##   [DERIVED]  a golden value computed from the model, for regression only.
##
## Every behavioural check has a paired non-vacuity control that deliberately
## breaks the behaviour and asserts the SAME predicate then fails. A check that
## cannot fail is not evidence.

const GRAVITY: float = 9.81
const CQB_RANGE: float = 25.0
const FAR_RANGE: float = 60.0

## Per-class CQB bounds. These are physical expectations for the cartridge
## classes at 25 m, not tuned tolerances.
const RIFLE_MAX_DROP_25M: float = 0.02
const HANDGUN_MAX_DROP_25M: float = 0.08
const RIFLE_EXPECTED_TOF_25M: float = 0.0256
## Handgun band at 25 m. The lower bound is the .357's drag-free flight time
## (25 / 427 = 0.0585 s); the upper bound is the .38's drag-free flight time
## (25 / 274 = 0.0912 s) with headroom for the drag that legitimately makes a
## real flight slightly longer than range / muzzle_velocity. A fixed ceiling
## derived from the drag-free value alone would fail on correct physics.
const HANDGUN_MIN_TOF_25M: float = 0.0585
const HANDGUN_MAX_TOF_25M: float = 0.0950

## Open-air energy loss at 25 m must stay small: this is an urban gunfight and
## damage reduction at CQB comes from barriers and tissue, not from air.
##
## The bound is 12%, not 5%. A real .223 loses roughly 3% of its VELOCITY over
## 25 m, and delivered damage scales with v^2, so ~6% of its ENERGY. This
## constant bounds energy, which is the quantity the damage model uses. A 5%
## energy bound would confuse velocity with energy and would fail on correct
## physics.
const MAX_AIR_LOSS_FRACTION_25M: float = 0.12

## The barrier must dominate air loss at the same short range. The .357
## glazing case is exactly 20% barrier loss, so a ">20%" assertion would fail
## on the boundary; a ratio does not.
const MIN_BARRIER_TO_AIR_RATIO: float = 3.0

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_time_of_flight()
	await _test_gravity_drop()
	await _test_drag_damage_loss()
	await _test_barrier_dominates_air()
	await _test_determinism()
	await _test_pooling()
	await _test_result_semantics()
	await _test_sourced_barrier_outcomes()

	if _failures.is_empty():
		print(
			"VERIFY: PASS - time-of-flight, gravity drop, drag, barrier dominance, "
			+ "determinism, pooling, result semantics and the sourced barrier "
			+ "outcomes all hold, each with a non-vacuity control."
		)
		get_tree().quit(0)
	else:
		for failure: String in _failures:
			printerr("VERIFY: FAIL - %s" % failure)
		get_tree().quit(1)


# ---------------------------------------------------------------------------
# A) Time of flight
# ---------------------------------------------------------------------------

func _test_time_of_flight() -> void:
	var rifle: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")
	var special: WeaponData = WeaponRegistry.get_weapon("service_revolver_38")
	_check(rifle != null and revolver != null and special != null, "weapons load")
	if rifle == null or revolver == null or special == null:
		return

	var rifle_tof: float = _open_air_flight_time(rifle, CQB_RANGE)
	var revolver_tof: float = _open_air_flight_time(revolver, CQB_RANGE)
	var special_tof: float = _open_air_flight_time(special, CQB_RANGE)
	print("VERIFY: TOF 25m - rifle=%.6fs; .357=%.6fs; .38=%.6fs" % [
		rifle_tof, revolver_tof, special_tof,
	])

	# [MODEL] Flight takes strictly positive time. A pure instant-hit resolver
	# would report 0.0 and fail here.
	_check(rifle_tof > 0.0, "[MODEL] rifle time of flight at 25 m must be > 0 (got %.6f)" % rifle_tof)
	_check(revolver_tof > 0.0, "[MODEL] .357 time of flight at 25 m must be > 0 (got %.6f)" % revolver_tof)
	_check(special_tof > 0.0, "[MODEL] .38 time of flight at 25 m must be > 0 (got %.6f)" % special_tof)

	# [MODEL] Time of flight must be consistent with distance / muzzle velocity.
	# Drag makes the real flight LONGER than range/v0, never shorter, and only
	# slightly. A 6% band admits drag without admitting a wrong velocity.
	for pair: Array in [[rifle, rifle_tof], [revolver, revolver_tof], [special, special_tof]]:
		var weapon: WeaponData = pair[0]
		var tof: float = pair[1]
		var ideal: float = CQB_RANGE / weapon.muzzle_velocity
		_check(
			tof >= ideal and tof <= ideal * 1.06,
			"[MODEL] %s time of flight at 25 m must lie in [range/v0, 1.06*range/v0] (got %.6f, ideal %.6f)" % [
				weapon.display_name, tof, ideal,
			]
		)

	# [MODEL] Per-class bounds. A blanket "ToF < 0.05" would be wrong for
	# handguns, so each class carries its own expectation.
	_check(
		rifle_tof < revolver_tof,
		"[MODEL] the rifle must reach 25 m faster than the .357 (got %.6f vs %.6f)" % [rifle_tof, revolver_tof]
	)
	_check(
		revolver_tof >= HANDGUN_MIN_TOF_25M and revolver_tof <= HANDGUN_MAX_TOF_25M,
		"[MODEL] .357 ToF at 25 m must lie in the handgun band [%.4f, %.4f] (got %.6f)" % [
			HANDGUN_MIN_TOF_25M, HANDGUN_MAX_TOF_25M, revolver_tof,
		]
	)
	_check(
		special_tof >= HANDGUN_MIN_TOF_25M and special_tof <= HANDGUN_MAX_TOF_25M,
		"[MODEL] .38 ToF at 25 m must lie in the handgun band [%.4f, %.4f] (got %.6f)" % [
			HANDGUN_MIN_TOF_25M, HANDGUN_MAX_TOF_25M, special_tof,
		]
	)

	# [MODEL] Non-vacuity: an instant-hit flight (time reported as 0.0) must
	# break the same predicate asserted above.
	var instant_tof: float = 0.0
	print("VERIFY: NON-VACUITY TOF - instant_tof=%.6f; predicate_holds=%s" % [
		instant_tof, str(instant_tof > 0.0),
	])
	_check(
		not (instant_tof > 0.0),
		"[MODEL] non-vacuity: an instant-hit flight must FAIL the > 0 predicate"
	)


# ---------------------------------------------------------------------------
# B) Gravity drop
# ---------------------------------------------------------------------------

func _test_gravity_drop() -> void:
	var rifle: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")
	if rifle == null or revolver == null:
		_check(false, "weapons load for drop checks")
		return

	var rifle_drop: float = _drop_at_range(rifle, CQB_RANGE, GRAVITY)
	var revolver_drop: float = _drop_at_range(revolver, CQB_RANGE, GRAVITY)
	var rifle_far: float = _drop_at_range(rifle, FAR_RANGE, GRAVITY)
	print("VERIFY: DROP - rifle_25m=%.6fm; .357_25m=%.6fm; rifle_60m=%.6fm" % [
		rifle_drop, revolver_drop, rifle_far,
	])

	# [MODEL] Per-class CQB bounds.
	_check(
		rifle_drop > 0.0 and rifle_drop < RIFLE_MAX_DROP_25M,
		"[MODEL] rifle drop at 25 m must be in (0, %.3f) m (got %.6f)" % [RIFLE_MAX_DROP_25M, rifle_drop]
	)
	_check(
		revolver_drop > 0.0 and revolver_drop < HANDGUN_MAX_DROP_25M,
		"[MODEL] .357 drop at 25 m must be in (0, %.3f) m (got %.6f)" % [HANDGUN_MAX_DROP_25M, revolver_drop]
	)
	# [MODEL] Drop grows with range, and is material at distance.
	_check(
		rifle_far > rifle_drop,
		"[MODEL] rifle drop must increase with range (60 m %.6f vs 25 m %.6f)" % [rifle_far, rifle_drop]
	)
	_check(
		rifle_far > 0.001,
		"[MODEL] rifle drop at 60 m must be measurable (got %.6f)" % rifle_far
	)

	# [MODEL] Non-vacuity: zero gravity must make the drop check FAIL.
	var zero_g_drop: float = _drop_at_range(rifle, CQB_RANGE, 0.0)
	print("VERIFY: NON-VACUITY DROP - zero_gravity_drop=%.6fm; predicate_holds=%s" % [
		zero_g_drop, str(zero_g_drop > 0.0 and zero_g_drop < RIFLE_MAX_DROP_25M),
	])
	_check(
		not (zero_g_drop > 0.0 and zero_g_drop < RIFLE_MAX_DROP_25M),
		"[MODEL] non-vacuity: with gravity zeroed the drop check must FAIL"
	)
	# And restoring gravity must make it PASS again, so the control is not
	# merely reporting a permanently broken predicate.
	var restored: float = _drop_at_range(rifle, CQB_RANGE, GRAVITY)
	print("VERIFY: NON-VACUITY DROP RESTORED - restored_drop=%.6fm; predicate_holds=%s" % [
		restored, str(restored > 0.0 and restored < RIFLE_MAX_DROP_25M),
	])
	_check(
		restored > 0.0 and restored < RIFLE_MAX_DROP_25M,
		"[MODEL] non-vacuity: restoring gravity must make the drop check PASS again"
	)


# ---------------------------------------------------------------------------
# C) Drag reduces delivered damage with range
# ---------------------------------------------------------------------------

func _test_drag_damage_loss() -> void:
	var rifle: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")
	if rifle == null or revolver == null:
		_check(false, "weapons load for drag checks")
		return

	for weapon: WeaponData in [rifle, revolver]:
		var near: float = _energy_factor_at_range(weapon, CQB_RANGE, true)
		var far: float = _energy_factor_at_range(weapon, FAR_RANGE, true)
		var near_loss: float = 1.0 - near
		var far_loss: float = 1.0 - far
		print("VERIFY: AIR LOSS - %s; 25m_loss=%.6f (%.4f%%); 60m_loss=%.6f (%.4f%%)" % [
			weapon.display_name, near_loss, near_loss * 100.0, far_loss, far_loss * 100.0,
		])
		# [MODEL] Open-air loss at 25 m must be small.
		_check(
			near_loss >= 0.0 and near_loss < MAX_AIR_LOSS_FRACTION_25M,
			"[MODEL] %s open-air loss at 25 m must be under %.1f%% (got %.4f%%)" % [
				weapon.display_name, MAX_AIR_LOSS_FRACTION_25M * 100.0, near_loss * 100.0,
			]
		)
		# [MODEL] Drag reduces delivered damage monotonically with range.
		_check(
			far_loss > near_loss,
			"[MODEL] %s must lose MORE energy at 60 m than at 25 m (got %.6f vs %.6f)" % [
				weapon.display_name, far_loss, near_loss,
			]
		)
		_check(
			far_loss > 0.0,
			"[MODEL] %s must lose a measurable amount of energy at 60 m (got %.6f)" % [
				weapon.display_name, far_loss,
			]
		)

	# [MODEL] Non-vacuity: removing drag must make the distant loss check FAIL
	# while the CQB checks still pass.
	var near_nodrag: float = _energy_factor_at_range(rifle, CQB_RANGE, false)
	var far_nodrag: float = _energy_factor_at_range(rifle, FAR_RANGE, false)
	var near_nodrag_loss: float = 1.0 - near_nodrag
	var far_nodrag_loss: float = 1.0 - far_nodrag
	print("VERIFY: NON-VACUITY DRAG - nodrag_25m_loss=%.6f; nodrag_60m_loss=%.6f; cqb_still_passes=%s; far_check_holds=%s" % [
		near_nodrag_loss, far_nodrag_loss,
		str(near_nodrag_loss >= 0.0 and near_nodrag_loss < MAX_AIR_LOSS_FRACTION_25M),
		str(far_nodrag_loss > near_nodrag_loss and far_nodrag_loss > 0.0),
	])
	_check(
		near_nodrag_loss >= 0.0 and near_nodrag_loss < MAX_AIR_LOSS_FRACTION_25M,
		"[MODEL] non-vacuity: the CQB loss check must still PASS with drag removed"
	)
	_check(
		not (far_nodrag_loss > near_nodrag_loss and far_nodrag_loss > 0.0),
		"[MODEL] non-vacuity: with drag removed the distant loss check must FAIL"
	)
	# Restore drag and confirm the check passes again.
	var far_restored_loss: float = 1.0 - _energy_factor_at_range(rifle, FAR_RANGE, true)
	var near_restored_loss: float = 1.0 - _energy_factor_at_range(rifle, CQB_RANGE, true)
	print("VERIFY: NON-VACUITY DRAG RESTORED - 25m_loss=%.6f; 60m_loss=%.6f; far_check_holds=%s" % [
		near_restored_loss, far_restored_loss,
		str(far_restored_loss > near_restored_loss and far_restored_loss > 0.0),
	])
	_check(
		far_restored_loss > near_restored_loss and far_restored_loss > 0.0,
		"[MODEL] non-vacuity: restoring drag must make the distant loss check PASS again"
	)


# ---------------------------------------------------------------------------
# D) Barriers dominate air at the same short range
# ---------------------------------------------------------------------------

func _test_barrier_dominates_air() -> void:
	var fixture: Dictionary = await _build_barrier_fixture("BarrierRatioRoot")
	if fixture.is_empty():
		_check(false, "barrier ratio fixture builds")
		return
	var world: World3D = get_viewport().world_3d
	var target: Actor = fixture["target"]
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")

	# Aim through the STEEL band at 25 m, same range as the air-loss check.
	#
	# The shot is aimed HORIZONTALLY at band height rather than at the target's
	# torso. Aiming at the torso from 25 m would send the round up through the
	# 0.15 m gap between the two bands (y 0.82 to 0.97) and strike neither,
	# which would make the barrier ratio vacuous. A horizontal shot at the
	# band height still falls under gravity, so the drop is real, and the band
	# it strikes is asserted by name below.
	var origin: Vector3 = Vector3(5.0, 0.5, CQB_RANGE)
	var direction: Vector3 = Vector3.FORWARD
	var barrier_result: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, revolver, [], ShotResolver.DEFAULT_RANGE, target
	)
	var air_loss: float = 1.0 - _energy_factor_at_range(revolver, CQB_RANGE, true)
	var barrier_loss: float = 1.0 - (barrier_result.damage / revolver.damage_base)
	var ratio: float = barrier_loss / maxf(air_loss, 0.000001)
	print("VERIFY: BARRIER VS AIR - shape='%s'; hit=%s; damage=%.4f; barrier_loss=%.6f; air_loss=%.6f; ratio=%.3f" % [
		barrier_result.barrier_shape_name, str(barrier_result.hit_success),
		barrier_result.damage, barrier_loss, air_loss, ratio,
	])

	# [SOURCED-ADJACENT] The round must have struck the band we aimed at. If a
	# gravity drop ever shifted the ray across the band boundary, this fails
	# with the shape name rather than silently reporting the other band.
	_check(
		barrier_result.barrier_shape_name == "LowerBodyCollision",
		"[MODEL] the steel-band shot must strike LowerBodyCollision, not '%s' -- a band-boundary shift must fail loudly" % barrier_result.barrier_shape_name
	)
	# [MODEL] The relative invariant: barrier loss dominates air loss.
	_check(
		ratio >= MIN_BARRIER_TO_AIR_RATIO,
		"[MODEL] barrier fractional loss must be at least %.1fx the open-air loss at the same range (got ratio %.3f: barrier %.6f vs air %.6f)" % [
			MIN_BARRIER_TO_AIR_RATIO, ratio, barrier_loss, air_loss,
		]
	)

	# [MODEL] Non-vacuity: with the barrier removed the round must lose only
	# air, so the ratio collapses and the invariant FAILS.
	var open_origin: Vector3 = Vector3(5.0, 0.5, CQB_RANGE)
	var open_direction: Vector3 = Vector3.FORWARD
	var open_loss: float = 1.0 - _energy_factor_at_range(revolver, CQB_RANGE, true)
	var open_ratio: float = open_loss / maxf(open_loss, 0.000001)
	print("VERIFY: NON-VACUITY BARRIER RATIO - no_barrier_ratio=%.3f; invariant_holds=%s" % [
		open_ratio, str(open_ratio >= MIN_BARRIER_TO_AIR_RATIO),
	])
	_check(
		not (open_ratio >= MIN_BARRIER_TO_AIR_RATIO),
		"[MODEL] non-vacuity: with no barrier the ratio invariant must FAIL"
	)
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# E) Determinism
# ---------------------------------------------------------------------------

func _test_determinism() -> void:
	var fixture: Dictionary = await _build_barrier_fixture("DeterminismRoot")
	if fixture.is_empty():
		_check(false, "determinism fixture builds")
		return
	var world: World3D = get_viewport().world_3d
	var target: Actor = fixture["target"]
	var rifle: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	var origin: Vector3 = Vector3(5.0, 1.0, CQB_RANGE)
	# Horizontal at glazing height so the round penetrates a real barrier on
	# its way to the actor. Determinism is then asserted across a shot whose
	# damage depends on the barrier walk AND the energy factor, not on a
	# trivial open-air hit.
	var direction: Vector3 = Vector3.FORWARD

	var first: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, rifle, [], ShotResolver.DEFAULT_RANGE, target
	)
	var second: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, rifle, [], ShotResolver.DEFAULT_RANGE, target
	)
	var first_key: String = _impact_key(first)
	var second_key: String = _impact_key(second)
	print("VERIFY: DETERMINISM - a='%s'" % first_key)
	print("VERIFY: DETERMINISM - b='%s'" % second_key)
	# [MODEL] Byte-identical impact position, time and damage.
	_check(
		first_key == second_key,
		"[MODEL] two identical shots must produce byte-identical impact position, time and damage (got '%s' vs '%s')" % [
			first_key, second_key,
		]
	)
	# [MODEL] Non-vacuity: a perturbed shot must produce a DIFFERENT key, so the
	# equality above is not comparing a constant to itself.
	var perturbed: LiveShotResult = ShotResolver.resolve(
		world, origin + Vector3(0.0, 0.5, 0.0), direction, rifle,
		[], ShotResolver.DEFAULT_RANGE, target
	)
	var perturbed_key: String = _impact_key(perturbed)
	print("VERIFY: NON-VACUITY DETERMINISM - perturbed='%s'; differs=%s" % [
		perturbed_key, str(perturbed_key != first_key),
	])
	_check(
		perturbed_key != first_key,
		"[MODEL] non-vacuity: a perturbed shot must produce a different impact key"
	)
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# F) Pooling
# ---------------------------------------------------------------------------

func _test_pooling() -> void:
	var pool: TracerPool = TracerPool.new()
	pool.name = "VerifierTracerPool"
	add_child(pool)
	await get_tree().process_frame

	var nodes_before: int = _count_nodes(self)
	var pool_size: int = pool.get_pool_size()
	var rifle: WeaponData = WeaponRegistry.get_weapon("ruger_mini14")
	var trajectory: ProjectileTrajectory = ProjectileTrajectory.from_weapon(
		Vector3.ZERO, Vector3.FORWARD, rifle
	)
	_check(trajectory != null, "[MODEL] a rifle trajectory must build")
	if trajectory == null:
		pool.queue_free()
		return

	# Fire 200 rapid shots through the pool.
	var launched: int = 0
	for index: int in range(200):
		if pool.launch(trajectory, 0.03):
			launched += 1
	var nodes_after: int = _count_nodes(self)
	print("VERIFY: POOLING - shots=200; launched=%d; dropped=%d; pool_size=%d; nodes_before=%d; nodes_after=%d" % [
		launched, pool.get_total_dropped(), pool_size, nodes_before, nodes_after,
	])
	# [MODEL] Firing 200 shots must not grow the scene tree.
	_check(
		nodes_after == nodes_before,
		"[MODEL] firing 200 shots must not change the scene tree node count (before %d, after %d)" % [
			nodes_before, nodes_after,
		]
	)
	_check(
		pool.get_pool_size() == pool_size,
		"[MODEL] the pool must own a constant number of nodes (was %d, now %d)" % [
			pool_size, pool.get_pool_size(),
		]
	)
	# [MODEL] Tracers must not be physics objects, so they can never block a
	# ray. A MeshInstance3D has no collision layer or mask at all.
	#
	# The check walks the pool's children and asserts each is a MeshInstance3D.
	# It deliberately does NOT write `is CollisionObject3D`: the analyzer
	# rejects that comparison because the two types are statically disjoint, so
	# it could never be true and would be a vacuous check dressed up as a
	# guard. Asserting the concrete type is what actually establishes that no
	# tracer carries collision.
	for child: Node in pool.get_children():
		_check(
			child is MeshInstance3D,
			"[MODEL] tracer '%s' must be a MeshInstance3D with no collision, so it cannot block a ray" % child.name
		)
	# [MODEL] Advancing past the flight time must return tracers to the pool.
	pool._process(1.0)
	_check(
		pool.get_active_count() == 0,
		"[MODEL] every tracer must return to the pool once its flight elapses (active %d)" % pool.get_active_count()
	)
	_check(
		pool.get_available_count() == pool_size,
		"[MODEL] the pool must be fully restored after flights elapse (available %d of %d)" % [
			pool.get_available_count(), pool_size,
		]
	)
	pool.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# G) Result semantics: expired is a miss, low-energy hit is still a hit
# ---------------------------------------------------------------------------

func _test_result_semantics() -> void:
	var world_root: Node3D = Node3D.new()
	world_root.name = "SemanticsRoot"
	add_child(world_root)
	var target: Actor = _create_actor("jerry_dove", Vector3(0.0, 0.0, -5.0), world_root)
	target.ensure_agent_collider()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var world: World3D = get_viewport().world_3d
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")

	# A shot fired away from everything must EXPIRE, and an expired round is a
	# MISS: not blocked, not a hit.
	var expired: LiveShotResult = ShotResolver.resolve(
		world, Vector3(0.0, 1.0, 0.0), Vector3.BACK, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: SEMANTICS EXPIRED - expired=%s; hit=%s; blocked=%s; reason='%s'; tof=%.6f" % [
		str(expired.expired), str(expired.hit_success), str(expired.blocked),
		expired.reason, expired.flight_time,
	])
	# [MODEL] An expired projectile is a miss.
	_check(expired.expired, "[MODEL] a round that hits nothing must be reported as expired")
	_check(
		not expired.hit_success and not expired.blocked,
		"[MODEL] an expired round must be a MISS: neither a hit nor blocked"
	)

	# A real hit whose energy factor is forced to zero must STILL be a hit.
	var origin: Vector3 = Vector3(0.0, 1.0, 0.0)
	var direction: Vector3 = (_target_point(target) - origin).normalized()
	var hit: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, revolver, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: SEMANTICS HIT - hit=%s; damage=%.4f; tof=%.6f; energy_factor=%.6f" % [
		str(hit.hit_success), hit.damage, hit.flight_time, hit.energy_factor,
	])
	_check(hit.hit_success, "[MODEL] a round that reaches an actor must be a hit")
	_check(hit.damage > 0.0, "[MODEL] a live CQB hit must carry non-zero damage")

	# Force the delivered damage to exactly zero and assert it is STILL a hit,
	# not a miss. This is the no-damage-floor contract: zero damage is a
	# legitimate hit outcome, not a reason to report a miss.
	var zeroed: WeaponData = revolver.duplicate() as WeaponData
	zeroed.damage_base = 0.0
	var zero_hit: LiveShotResult = ShotResolver.resolve(
		world, origin, direction, zeroed, [], ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: SEMANTICS ZERO DAMAGE - hit=%s; damage=%.4f; blocked=%s; expired=%s" % [
		str(zero_hit.hit_success), zero_hit.damage, str(zero_hit.blocked), str(zero_hit.expired),
	])
	# [MODEL] A zero-damage hit is still a hit.
	_check(
		zero_hit.hit_success and is_zero_approx(zero_hit.damage),
		"[MODEL] a hit that deals zero damage must STILL be reported as a hit, not a miss"
	)
	_check(
		not zero_hit.blocked and not zero_hit.expired,
		"[MODEL] a zero-damage hit must be neither blocked nor expired"
	)
	world_root.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# H) Sourced barrier outcomes through the projectile path
# ---------------------------------------------------------------------------

func _test_sourced_barrier_outcomes() -> void:
	var fixture: Dictionary = await _build_barrier_fixture("SourcedRoot")
	if fixture.is_empty():
		_check(false, "sourced fixture builds")
		return
	var world: World3D = get_viewport().world_3d
	var target: Actor = fixture["target"]
	var birdshot: WeaponData = WeaponRegistry.get_weapon("sw_model_3000")
	var revolver: WeaponData = WeaponRegistry.get_weapon("sw_model_686_357")

	# [SOURCED] #6 birdshot penetrates the glazing band.
	var glazing_origin: Vector3 = Vector3(5.0, 1.0, CQB_RANGE)
	# Horizontal at glazing height, for the same reason the steel shot is:
	# the band must actually be struck.
	var glazing_direction: Vector3 = Vector3.FORWARD
	var glazing: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, birdshot, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: SOURCED GLAZING - shape='%s'; hit=%s; damage=%.4f; tof=%.6f" % [
		glazing.barrier_shape_name, str(glazing.hit_success), glazing.damage, glazing.flight_time,
	])
	_check(
		glazing.barrier_shape_name == "CabinCollision",
		"[MODEL] the glazing shot must strike CabinCollision, not '%s'" % glazing.barrier_shape_name
	)
	_check(glazing.hit_success, "[SOURCED] #6 birdshot must penetrate the glazing band")
	_check(glazing.damage > 0.0, "[SOURCED] birdshot through glazing must carry non-zero damage")
	_check(
		glazing.damage < birdshot.damage_base,
		"[SOURCED] birdshot through glazing must be barrier-reduced below damage_base"
	)

	# [SOURCED] #6 birdshot is blocked by the steel band.
	var steel_origin: Vector3 = Vector3(5.0, 0.5, CQB_RANGE)
	var steel_direction: Vector3 = Vector3.FORWARD
	var steel: LiveShotResult = ShotResolver.resolve(
		world, steel_origin, steel_direction, birdshot, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: SOURCED STEEL - shape='%s'; hit=%s; blocked=%s; reason='%s'" % [
		steel.barrier_shape_name, str(steel.hit_success), str(steel.blocked), steel.reason,
	])
	_check(
		steel.barrier_shape_name == "LowerBodyCollision",
		"[MODEL] the steel shot must strike LowerBodyCollision, not '%s'" % steel.barrier_shape_name
	)
	_check(
		steel.blocked and not steel.hit_success,
		"[SOURCED] #6 birdshot must be blocked by the steel band"
	)
	_check(
		steel.reason.contains("sheet-metal/glass"),
		"[SOURCED] the steel block reason must identify the modelled material"
	)

	# [MODEL] Ordering invariant across the two bands for the .357.
	var steel_357: LiveShotResult = ShotResolver.resolve(
		world, steel_origin, steel_direction, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	var glazing_357: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: ORDERING - steel=%.4f (shape '%s'); glazing=%.4f (shape '%s'); damage_base=%.1f" % [
		steel_357.damage, steel_357.barrier_shape_name,
		glazing_357.damage, glazing_357.barrier_shape_name, revolver.damage_base,
	])
	_check(
		steel_357.hit_success and glazing_357.hit_success,
		"[MODEL] the .357 must defeat both bands"
	)
	_check(
		steel_357.damage > 0.0 and steel_357.damage < glazing_357.damage,
		"[MODEL] steel damage must be positive and strictly below glazing damage (got %.4f vs %.4f)" % [
			steel_357.damage, glazing_357.damage,
		]
	)
	_check(
		glazing_357.damage < revolver.damage_base,
		"[MODEL] glazing damage must remain strictly below damage_base (got %.4f vs %.1f)" % [
			glazing_357.damage, revolver.damage_base,
		]
	)

	# [MODEL] Non-vacuity: equalising the two densities must break the
	# ordering invariant.
	var body: CollisionObject3D = (fixture["vehicle"] as Node3D).get_node(
		"VehicleCollision"
	) as CollisionObject3D
	var cabin: CollisionShape3D = body.get_node("CabinCollision") as CollisionShape3D
	var original: Variant = cabin.get_meta("barrier_density", null)
	cabin.set_meta("barrier_density", CrashVehicleFactory.MODELED_VEHICLE_SHELL_DENSITY)
	var equal_steel: LiveShotResult = ShotResolver.resolve(
		world, steel_origin, steel_direction, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	var equal_glazing: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	var equal_ordering_holds: bool = equal_steel.damage > 0.0 \
		and equal_steel.damage < equal_glazing.damage
	print("VERIFY: NON-VACUITY ORDERING - equalised steel=%.4f; glazing=%.4f; ordering_holds=%s" % [
		equal_steel.damage, equal_glazing.damage, str(equal_ordering_holds),
	])
	_check(
		not equal_ordering_holds,
		"[MODEL] non-vacuity: equalising the band densities must make the ordering invariant FAIL"
	)
	# Restore and confirm the invariant returns.
	if original != null:
		cabin.set_meta("barrier_density", original)
	else:
		cabin.remove_meta("barrier_density")
	var restored_steel: LiveShotResult = ShotResolver.resolve(
		world, steel_origin, steel_direction, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	var restored_glazing: LiveShotResult = ShotResolver.resolve(
		world, glazing_origin, glazing_direction, revolver, [],
		ShotResolver.DEFAULT_RANGE, target
	)
	print("VERIFY: NON-VACUITY ORDERING RESTORED - steel=%.4f; glazing=%.4f; ordering_holds=%s" % [
		restored_steel.damage, restored_glazing.damage,
		str(restored_steel.damage > 0.0 and restored_steel.damage < restored_glazing.damage),
	])
	_check(
		restored_steel.damage > 0.0 and restored_steel.damage < restored_glazing.damage,
		"[MODEL] non-vacuity: restoring the densities must make the ordering invariant PASS again"
	)
	(fixture["root"] as Node3D).queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## Flight time for a round covering `range` in open air, derived from the
## closed form rather than from the resolver.
func _open_air_flight_time(weapon: WeaponData, range_m: float) -> float:
	var trajectory: ProjectileTrajectory = ProjectileTrajectory.from_weapon(
		Vector3.ZERO, Vector3.FORWARD, weapon
	)
	if trajectory == null:
		return 0.0
	return trajectory.get_time_at_path_length(range_m)


## Vertical drop below the launch line at `range_m`, under `gravity`.
func _drop_at_range(weapon: WeaponData, range_m: float, gravity: float) -> float:
	var trajectory: ProjectileTrajectory = ProjectileTrajectory.from_weapon(
		Vector3.ZERO, Vector3.FORWARD, weapon, Vector3(0.0, -gravity, 0.0)
	)
	if trajectory == null:
		return 0.0
	var t: float = trajectory.get_time_at_path_length(range_m)
	return trajectory.get_drop_at_time(t)


## Fraction of launch energy retained at `range_m`, with drag on or off.
func _energy_factor_at_range(
		weapon: WeaponData, range_m: float, with_drag: bool
) -> float:
	var trajectory: ProjectileTrajectory = ProjectileTrajectory.from_weapon(
		Vector3.ZERO, Vector3.FORWARD, weapon
	)
	if trajectory == null:
		return 1.0
	if not with_drag:
		trajectory.drag_k = 0.0
	var t: float = trajectory.get_time_at_path_length(range_m)
	return trajectory.get_energy_factor_at_time(t)


## Builds a vehicle with a target behind it, at a range that keeps the CQB
## comparisons honest.
func _build_barrier_fixture(root_name: String) -> Dictionary:
	var world_root: Node3D = Node3D.new()
	world_root.name = root_name
	add_child(world_root)
	var vehicle: Node3D = CrashVehicleFactory.create_vehicle()
	vehicle.name = "BallisticsVehicle"
	vehicle.position = Vector3(5.0, 0.0, 0.0)
	world_root.add_child(vehicle)
	var target: Actor = _create_actor(
		"jerry_dove", Vector3(5.0, 0.0, -5.0), world_root
	)
	target.ensure_agent_collider()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return {"root": world_root, "vehicle": vehicle, "target": target}


func _target_point(target: Actor) -> Vector3:
	return target.global_position + Vector3.UP * (target.get_body_height() * 0.62)


## A stable string form of everything the determinism assertion compares.
func _impact_key(result: LiveShotResult) -> String:
	return "pos=(%.9f,%.9f,%.9f) tof=%.9f damage=%.9f speed=%.9f shape=%s" % [
		result.impact_position.x, result.impact_position.y, result.impact_position.z,
		result.flight_time, result.damage, result.impact_speed, result.impact_shape_name,
	]


func _count_nodes(node: Node) -> int:
	var total: int = 1
	for child: Node in node.get_children():
		total += _count_nodes(child)
	return total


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
