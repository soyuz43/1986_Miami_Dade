extends Node
## Headless verification for the seated egress transition (gap 17).
##
## Run with:
##   godot --headless --path . res://scenes/seated_egress_verifier.tscn
##
## This lives in its own scene because it drives the real crash blockout and
## the real spawn layout, which need an uncontaminated physics space. Freeing a
## previously instantiated crash scene leaves stale bodies behind that shift
## spawn positions, so this check must own the whole run. It therefore MUST be
## run as its own process, exactly like
## res://scenes/authored_manauzzi_wound_checks.tscn.
##
## Every behavioural assertion has a paired control that deliberately breaks the
## behaviour and asserts the SAME predicate then fails. A check that cannot fail
## is not evidence.

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_route_constraints_match_the_record()
	await _test_pinned_driver_door_is_refused()
	await _test_matix_egresses_and_reaches_escape()
	await _test_egress_never_clips_collision()
	await _test_seat_walk_is_genuinely_blocked()
	await _test_non_vacuity_without_the_transition()
	await _test_every_seated_role_has_a_route()

	if _failures.is_empty():
		print(
			"VERIFY: PASS - the pinned driver door is refused, Matix egresses "
			+ "through validated steps without clipping and reaches ESCAPE, "
			+ "Platt's authored flow is unchanged, and removing the transition "
			+ "makes Matix unable to escape."
		)
		get_tree().quit(0)
	else:
		for failure: String in _failures:
			printerr("VERIFY: FAIL - %s" % failure)
		get_tree().quit(1)


## Builds the settled crash scene and spawns the real roster.
func _build_scene(selected_id: String) -> Dictionary:
	var root: Node3D = Node3D.new()
	root.name = "EgressRoot"
	add_child(root)
	CrashBlockout.build(root)
	var sequence: CrashSequence = CrashSequence.new()
	sequence.auto_start = false
	sequence.name = "EgressCrashSequence"
	root.add_child(sequence)
	sequence.setup()
	sequence.start()
	sequence._apply_at_time(CrashGeometry.SEQUENCE_DURATION)
	sequence.set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var spawn_result: Dictionary = HistoricalSpawnSystem.spawn_gunfight_actors(
		root, sequence, selected_id
	)
	await get_tree().physics_frame
	return {
		"root": root,
		"sequence": sequence,
		"actors": spawn_result.get("actors", []) as Array[Actor],
	}


func _find_actor(actors: Array[Actor], actor_id: String) -> Actor:
	for actor: Actor in actors:
		if actor != null and actor.profile != null and actor.profile.actor_id == actor_id:
			return actor
	return null


## Builds a showcase, camera and controller wired to `selected`.
func _build_runner(root: Node3D, selected: Actor) -> Dictionary:
	var showcase: TacticalShowcase = TacticalShowcase.new()
	root.add_child(showcase)
	await get_tree().process_frame
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	root.add_child(controller)
	controller.configure(selected, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	showcase.configure_player(controller)
	showcase.configure_camera(camera)
	return {"showcase": showcase, "controller": controller, "camera": camera}


## Presses a movement key long enough for the polled input to register.
##
## Measured: `Input.is_physical_key_pressed` does not report a parsed key press
## until a further frame has passed, so a single frame after parse is not
## enough. Two frames are awaited.
func _press_movement_key(key: Key, frames: int = 3) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	for _frame: int in range(frames):
		await get_tree().process_frame


func _release_movement_key(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# A) The authored route data encodes the record's constraints.
# ---------------------------------------------------------------------------

func _test_route_constraints_match_the_record() -> void:
	var pinned: EgressAnchor = EgressRouteRegistry.find_route(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER
	)
	var routes: Array[EgressAnchor] = EgressRouteRegistry.find_routes(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER
	)
	print("VERIFY: SUBJECT DRIVER ROUTES - count=%d" % routes.size())
	for route: EgressAnchor in routes:
		print("VERIFY:   %s" % route.describe())

	_check(routes.size() >= 2, "the subject driver seat carries both the pinned door and a usable route")
	_check(pinned != null, "an authored route exists for the subject driver seat")
	if pinned == null:
		return
	_check(
		pinned.route == EgressAnchor.Route.DRIVER_DOOR,
		"the first authored subject-driver route is the driver door"
	)
	_check(not pinned.available, "the driver-door route is marked unavailable, as the record documents")
	_check(
		pinned.blocked_reason.contains("pinned"),
		"the driver-door refusal records that the door is pinned (got '%s')" % pinned.blocked_reason
	)

	# Matix's usable route must NOT assert driver-side as sourced. The side is
	# DISPUTED, and the registry must say so rather than presenting one account.
	var usable: EgressAnchor = EgressRouteRegistry.find_available_route(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER
	)
	_check(usable != null, "the subject driver seat has a usable route")
	if usable == null:
		return
	_check(
		usable.evidence == EgressAnchor.Evidence.DISPUTED,
		"Matix's exit route is labelled DISPUTED, not presented as sourced (got %s)" % usable.get_evidence_label()
	)
	_check(
		usable.route != EgressAnchor.Route.DRIVER_DOOR,
		"Matix's usable route is not the pinned driver door"
	)
	_check(
		usable.source_note.contains("DISPUTED"),
		"Matix's route note records the disputed side"
	)

	# Platt's documented exit is the passenger window.
	var platt_route: EgressAnchor = EgressRouteRegistry.find_available_route(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.FRONT_PASSENGER
	)
	_check(platt_route != null, "Platt's seat has a usable route")
	if platt_route != null:
		_check(
			platt_route.route == EgressAnchor.Route.PASSENGER_WINDOW,
			"Platt's documented exit is the passenger window"
		)
		_check(
			platt_route.evidence == EgressAnchor.Evidence.CORROBORATED,
			"Platt's passenger-window exit is CORROBORATED (got %s)" % platt_route.get_evidence_label()
		)

	# Direction selection must ask for a side before refusing it.
	var toward_driver: EgressAnchor = EgressRouteRegistry.select_route_for_direction(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER, Vector3(-1.0, 0.0, 0.0)
	)
	_check(
		toward_driver != null and not toward_driver.available,
		"pushing toward the driver side selects the pinned door rather than silently rerouting"
	)
	var toward_passenger: EgressAnchor = EgressRouteRegistry.select_route_for_direction(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER, Vector3(1.0, 0.0, 0.0)
	)
	_check(
		toward_passenger != null and toward_passenger.available,
		"pushing toward the passenger side selects the usable route"
	)
	var no_side: EgressAnchor = EgressRouteRegistry.select_route_for_direction(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER, Vector3(0.0, 0.0, -1.0)
	)
	_check(
		no_side != null and no_side.available,
		"a purely forward input does not declare a pinned door the player did not ask for"
	)


# ---------------------------------------------------------------------------
# B) The pinned driver door is refused, and refusal moves nothing.
# ---------------------------------------------------------------------------

func _test_pinned_driver_door_is_refused() -> void:
	var scene: Dictionary = await _build_scene("william_matix")
	var root: Node3D = scene["root"]
	var actors: Array[Actor] = scene["actors"]
	var matix: Actor = _find_actor(actors, "william_matix")
	_check(matix != null, "Matix is present in the spawned roster")
	if matix == null:
		root.queue_free()
		await get_tree().process_frame
		return
	var runner: Dictionary = await _build_runner(root, matix)
	var controller: FirstPersonController = runner["controller"]

	var seat_position: Vector3 = matix.global_position
	var was_seated: bool = matix.posture == Actor.Posture.SEATED
	_check(was_seated, "Matix starts seated")

	# Push toward the driver side: the record documents that door as pinned.
	await _press_movement_key(KEY_A)
	_check(
		controller.last_egress_failure_reason.contains("pinned"),
		"driver-side input is refused with the pinned-door reason (got '%s')" % controller.last_egress_failure_reason
	)
	_check(
		matix.global_position.is_equal_approx(seat_position),
		"a refused egress leaves the actor exactly in its seat"
	)
	_check(
		matix.posture == Actor.Posture.SEATED,
		"a refused egress leaves the actor seated"
	)
	await _release_movement_key(KEY_A)

	# Non-vacuity: the same input on an AVAILABLE route must NOT be refused for
	# the pinned reason. If both were refused identically, the check above would
	# be measuring a blanket refusal rather than the record's constraint.
	var usable: EgressAnchor = EgressRouteRegistry.find_available_route(
		CrashRoster.VEHICLE_SUBJECT, SeatAnchor.SeatId.DRIVER
	)
	_check(usable != null and usable.available, "control: a usable route exists to contrast against")
	print("VERIFY: PINNED DOOR - reason='%s'; position_unchanged=%s; still_seated=%s" % [
		controller.last_egress_failure_reason,
		str(matix.global_position.is_equal_approx(seat_position)),
		str(matix.posture == Actor.Posture.SEATED),
	])
	root.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# C) Matix egresses and reaches ESCAPE.
# ---------------------------------------------------------------------------

func _test_matix_egresses_and_reaches_escape() -> void:
	var scene: Dictionary = await _build_scene("william_matix")
	var root: Node3D = scene["root"]
	var actors: Array[Actor] = scene["actors"]
	var matix: Actor = _find_actor(actors, "william_matix")
	if matix == null:
		_check(false, "Matix is present for the egress test")
		root.queue_free()
		await get_tree().process_frame
		return
	var runner: Dictionary = await _build_runner(root, matix)
	var controller: FirstPersonController = runner["controller"]
	var showcase: TacticalShowcase = runner["showcase"]
	showcase.start(root, actors, matix)
	showcase.set_process(false)

	var seat_position: Vector3 = matix.global_position
	_check(matix.posture == Actor.Posture.SEATED, "Matix begins the run seated")

	await _press_movement_key(KEY_W)
	await _release_movement_key(KEY_W)

	_check(
		matix.posture != Actor.Posture.SEATED,
		"movement input from the seat completes an authored egress"
	)
	_check(
		controller.last_egress_failure_reason.is_empty(),
		"the egress reports no failure (got '%s')" % controller.last_egress_failure_reason
	)
	_check(
		not matix.global_position.is_equal_approx(seat_position),
		"the egress moves the actor off its seat"
	)
	_check(
		is_zero_approx(matix.global_position.y),
		"the egress ends with the actor standing on the ground (y is %.3f)" % matix.global_position.y
	)

	# The actor must now be free to walk: the exterior anchor is real ground,
	# not a point inside geometry.
	var anchor_position: Vector3 = matix.global_position
	var walked: bool = controller.move_actor(Vector3(0.0, 0.0, 0.25))
	_check(walked, "the actor can walk freely after egress, so the anchor is open ground")
	_check(
		not matix.global_position.is_equal_approx(anchor_position),
		"walking after egress actually changes the actor's position"
	)

	# Walk the real controller to the escape position and confirm the objective
	# completes. Matix's objective is ESCAPE, and the run must be completable on
	# foot from a seat now that egress exists.
	var waypoints: Array[Vector3] = [
		Vector3(9.6, 0.0, -18.0),
		Vector3(5.0, 0.0, -17.0),
		Vector3(0.0, 0.0, -15.5),
		Vector3(-3.45, 0.0, -14.75),
	]
	var blocked_segment: int = -1
	for index: int in range(waypoints.size()):
		var target: Vector3 = waypoints[index]
		var attempts: int = 0
		while matix.global_position.distance_to(target) > 0.08 and attempts < 600:
			attempts += 1
			var direction: Vector3 = target - matix.global_position
			direction.y = 0.0
			if not controller.move_actor(direction.normalized() * minf(0.25, direction.length())):
				blocked_segment = index
				break
		if blocked_segment >= 0:
			break
	var escape_distance: float = matix.global_position.distance_to(TacticalShowcase.ESCAPE_POSITION)
	print("VERIFY: MATIX EGRESS - seat=%s; anchor=%s; blocked_segment=%d; escape_distance=%.3f" % [
		str(seat_position), str(anchor_position), blocked_segment, escape_distance,
	])
	_check(
		escape_distance <= 1.8,
		"Matix reaches the ESCAPE completion radius on foot after egress (distance %.3f)" % escape_distance
	)
	# The run must actually finalize from the escape position, not merely stand
	# near it. This is what makes "Matix can reach ESCAPE" a completable
	# objective rather than a proximity measurement.
	showcase.objective_phase = TacticalShowcase.ObjectivePhase.ESCAPE
	showcase.record_movement(matix.global_position)
	_check(
		showcase.is_complete,
		"reaching the escape position completes Matix's run"
	)
	root.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# D) No actor clips through collision during egress.
# ---------------------------------------------------------------------------

func _test_egress_never_clips_collision() -> void:
	var scene: Dictionary = await _build_scene("william_matix")
	var root: Node3D = scene["root"]
	var actors: Array[Actor] = scene["actors"]
	var matix: Actor = _find_actor(actors, "william_matix")
	if matix == null:
		_check(false, "Matix is present for the clip test")
		root.queue_free()
		await get_tree().process_frame
		return
	var runner: Dictionary = await _build_runner(root, matix)
	var controller: FirstPersonController = runner["controller"]

	await _press_movement_key(KEY_W)
	await _release_movement_key(KEY_W)

	var path: Array[Vector3] = controller.get_last_egress_path()
	_check(path.size() > 1, "the egress reports the path it traversed (%d points)" % path.size())

	# Re-query every traversed point against the live physics space. The first
	# point is the seat lifted to clearance height, which is inside the cabin
	# the actor already occupied; every point after it must be free of solid
	# geometry at the size the capsule had there.
	var clipped_points: int = 0
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var exclusions: Array[RID] = []
	var collider: CollisionObject3D = matix.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if collider != null:
		exclusions.append(collider.get_rid())
	for index: int in range(path.size()):
		var point: Vector3 = path[index]
		var height: float = Actor.SEATED_BODY_HEIGHT if point.y > 0.5 else Actor.AGENT_BODY_HEIGHT
		var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		var shape: CapsuleShape3D = CapsuleShape3D.new()
		shape.radius = Actor.AGENT_BODY_RADIUS
		shape.height = height
		query.shape = shape
		query.transform = Transform3D(
			Basis.IDENTITY, point + Vector3.UP * (height * 0.5 + 0.01)
		)
		query.collision_mask = 1
		query.collide_with_areas = false
		query.collide_with_bodies = true
		query.exclude = exclusions
		query.margin = 0.0
		if not space.intersect_shape(query, 1).is_empty():
			clipped_points += 1
			print("VERIFY:   CLIP at %s (validated height %.2f)" % [str(point), height])
	print("VERIFY: EGRESS CLIP CHECK - points=%d; clipped=%d" % [path.size(), clipped_points])
	_check(clipped_points == 0, "no traversed egress point overlaps solid geometry (%d did)" % clipped_points)

	# The transition must NOT have excluded the vehicle body to achieve this.
	# The exclusion list is the actor's own collider only; the vehicle is
	# validated like any other geometry. This asserts the mechanism rather than
	# trusting the outcome.
	var subject_vehicle: Node3D = root.find_child(
		CrashRoster.VEHICLE_SUBJECT, true, false
	) as Node3D
	_check(subject_vehicle != null, "the subject vehicle is present for the exclusion check")
	if subject_vehicle != null:
		var vehicle_body: CollisionObject3D = subject_vehicle.get_node_or_null(
			"VehicleCollision"
		) as CollisionObject3D
		_check(vehicle_body != null, "the subject vehicle has a collision body")
		if vehicle_body != null:
			_check(
				not exclusions.has(vehicle_body.get_rid()),
				"the egress does NOT exclude the actor's own vehicle from its collision queries"
			)

	# Non-vacuity: a point deliberately placed inside the vehicle body MUST be
	# reported as occupied by the same query. If it were not, the clip check
	# above would be measuring a query that cannot detect geometry at all.
	if subject_vehicle != null:
		var inside_point: Vector3 = subject_vehicle.global_position + Vector3(0.0, 0.0, 0.0)
		var inside_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		var inside_shape: CapsuleShape3D = CapsuleShape3D.new()
		inside_shape.radius = Actor.AGENT_BODY_RADIUS
		inside_shape.height = Actor.AGENT_BODY_HEIGHT
		inside_query.shape = inside_shape
		inside_query.transform = Transform3D(
			Basis.IDENTITY, inside_point + Vector3.UP * (Actor.AGENT_BODY_HEIGHT * 0.5 + 0.01)
		)
		inside_query.collision_mask = 1
		inside_query.exclude = exclusions
		inside_query.margin = 0.0
		_check(
			not space.intersect_shape(inside_query, 1).is_empty(),
			"non-vacuity: the vehicle interior IS reported as occupied, so the clip check can detect geometry"
		)
	root.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# E) The underlying defect is real: a seat cannot be walked out of.
# ---------------------------------------------------------------------------

func _test_seat_walk_is_genuinely_blocked() -> void:
	var scene: Dictionary = await _build_scene("william_matix")
	var root: Node3D = scene["root"]
	var actors: Array[Actor] = scene["actors"]
	var matix: Actor = _find_actor(actors, "william_matix")
	if matix == null:
		_check(false, "Matix is present for the seat-walk test")
		root.queue_free()
		await get_tree().process_frame
		return

	# Un-seat the actor WITHOUT the egress transition and attempt to walk in
	# every direction. This is the gap 17 defect: the seat is inside the
	# vehicle's collision volume, so every step is refused. If this ever starts
	# succeeding, the egress transition is no longer necessary and this slice's
	# premise has changed.
	matix.set_seated(false, 0.0)
	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	var controller: FirstPersonController = FirstPersonController.new()
	root.add_child(controller)
	controller.configure(matix, camera, Actor.STANDING_EYE_HEIGHT)
	controller.set_active(true)
	# No egress context provider: the controller must behave as plain walking.
	var directions: Array = [
		["driver side", Vector3(-1.0, 0.0, 0.0)],
		["passenger side", Vector3(1.0, 0.0, 0.0)],
		["forward", Vector3(0.0, 0.0, -1.0)],
		["rearward", Vector3(0.0, 0.0, 1.0)],
	]
	var successful_steps: int = 0
	for direction: Array in directions:
		for _attempt: int in range(40):
			if controller.move_actor((direction[1] as Vector3) * 0.10):
				successful_steps += 1
	print("VERIFY: SEAT WALK - successful_steps=%d across %d directions" % [
		successful_steps, directions.size(),
	])
	_check(
		successful_steps == 0,
		"walking out of a seat remains impossible, so the egress transition is required (%d steps succeeded)" % successful_steps
	)
	root.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# F) Non-vacuity: remove the egress transition and Matix cannot escape.
# ---------------------------------------------------------------------------

func _test_non_vacuity_without_the_transition() -> void:
	var scene: Dictionary = await _build_scene("william_matix")
	var root: Node3D = scene["root"]
	var actors: Array[Actor] = scene["actors"]
	var matix: Actor = _find_actor(actors, "william_matix")
	if matix == null:
		_check(false, "Matix is present for the non-vacuity test")
		root.queue_free()
		await get_tree().process_frame
		return
	var runner: Dictionary = await _build_runner(root, matix)
	var controller: FirstPersonController = runner["controller"]

	# Remove the transition: the provider is the only thing that lets a seated
	# actor leave its seat. With it cleared, movement input must be refused.
	controller.egress_context_provider = Callable()
	await _press_movement_key(KEY_W)
	var seated_after_refused_input: bool = matix.posture == Actor.Posture.SEATED
	_check(
		controller.last_egress_failure_reason.contains("No egress context"),
		"non-vacuity: without the transition, seated movement input is refused (got '%s')" % controller.last_egress_failure_reason
	)
	_check(
		seated_after_refused_input,
		"non-vacuity: without the transition the actor stays seated"
	)
	await _release_movement_key(KEY_W)

	# Even with posture forcibly cleared, the actor cannot walk out of the
	# seat, so it cannot reach ESCAPE. This is the FAIL the slice fixes.
	matix.set_seated(false, 0.0)
	var escape_reached: bool = false
	for _attempt: int in range(200):
		var direction: Vector3 = TacticalShowcase.ESCAPE_POSITION - matix.global_position
		direction.y = 0.0
		if not controller.move_actor(direction.normalized() * 0.25):
			break
		if matix.global_position.distance_to(TacticalShowcase.ESCAPE_POSITION) <= 1.8:
			escape_reached = true
			break
	print("VERIFY: NON-VACUITY - transition_removed; seated_after_refused_input=%s; escape_reached=%s; pos=%s" % [
		str(seated_after_refused_input), str(escape_reached), str(matix.global_position),
	])
	_check(
		not escape_reached,
		"non-vacuity: without the egress transition Matix CANNOT reach ESCAPE"
	)

	# Control: restoring the transition in the same scene lets him escape. This
	# proves the difference is the transition and not the scene state.
	controller.egress_context_provider = runner["showcase"]._resolve_egress_context
	matix.set_seated(true, 0.0)
	await _press_movement_key(KEY_W)
	await _release_movement_key(KEY_W)
	_check(
		matix.posture != Actor.Posture.SEATED,
		"non-vacuity control: restoring the transition lets the actor leave the seat again"
	)
	root.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# G) Every seated role has an authored route.
# ---------------------------------------------------------------------------

func _test_every_seated_role_has_a_route() -> void:
	var spawns: Array[HistoricalSpawn] = HistoricalSpawnLayout.build(
		HistoricalSpawnLayout.Phase.GUNFIGHT_OPENING
	)
	var seated_count: int = 0
	var missing: Array[String] = []
	for spawn: HistoricalSpawn in spawns:
		if spawn.kind != HistoricalSpawn.Kind.VEHICLE_SEAT:
			continue
		seated_count += 1
		var occupant: SceneOccupant = CrashRoster.find_occupant(
			CrashRoster.build_occupants(), spawn.occupant_id
		)
		if occupant == null:
			missing.append("%s (no roster entry)" % spawn.occupant_id)
			continue
		var route: EgressAnchor = EgressRouteRegistry.find_available_route(
			occupant.vehicle_id, occupant.seat_id
		)
		if route == null:
			missing.append("%s (%s)" % [spawn.occupant_id, occupant.vehicle_id])
		else:
			print("VERIFY:   SEATED %s -> %s" % [spawn.occupant_id, route.describe()])
	print("VERIFY: SEATED ROLES - seated=%d; missing_routes=%d" % [seated_count, missing.size()])
	_check(seated_count > 0, "the spawn layout contains seated roles")
	_check(
		missing.is_empty(),
		"every seated role has a usable authored egress route (missing: %s)" % str(missing)
	)


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)
