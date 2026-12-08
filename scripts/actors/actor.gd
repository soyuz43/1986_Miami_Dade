class_name Actor
extends Node3D

signal terminal_state_entered(actor: Actor, state: ActorState)

enum ActorState {
	IDLE,
	MOVING,
	FIRING,
	RELOADING,
	WOUNDED,
	INCAPACITATED,
	DEAD,
}

enum Posture {
	SEATED,
	STANDING,
	CROUCHED,
}

const DEFAULT_RANDOM_SEED: int = 1
const ZERO_BARRIER_DENSITY: float = 0.0
const AGENT_BODY_HEIGHT: float = 1.70
const AGENT_BODY_RADIUS: float = 0.30
const SEATED_BODY_HEIGHT: float = 0.86
const CROUCHED_BODY_HEIGHT: float = 1.18
const POSTURE_TRANSITION_DURATION: float = 0.55
const VISUAL_PIVOT_HEIGHT: float = 0.30
const SEATED_EYE_HEIGHT: float = 0.72
const STANDING_EYE_HEIGHT: float = 1.62
const CROUCHED_EYE_HEIGHT: float = 0.94
const HEAD_BODY_TOP: float = 1.62
const DEATH_FALL_DURATION: float = 0.28
const DEATH_FALL_ANGLE: float = PI * 0.5
const FACE_TRAVEL_ALIGNMENT_DISTANCE: float = 0.75
const RUN_MOVEMENT_SPEED_MULTIPLIER: float = 1.6

static var _random_generator: RandomNumberGenerator = null

@export var profile: ActorProfile

var current_state: ActorState = ActorState.IDLE
var current_health: float = 0.0
var current_weapon: WeaponData = null
var current_ammo: int = 0
var bleed_timer: float = 0.0
var motor_degradation: float = 0.0
var simulation_clock_controlled: bool = false

var move_start_position: Vector3 = Vector3.ZERO
var move_target_position: Vector3 = Vector3.ZERO
var move_path: Array[Vector3] = []
var move_path_distance: float = 0.0
var move_duration: float = 0.0
var move_elapsed: float = 0.0
var move_pending_state: int = ActorState.IDLE
var move_stand_distance: float = -1.0
var move_arrival_seated: bool = false
var move_face_travel_direction: bool = false
var move_start_rotation_y: float = 0.0
var move_footstep_style: String = "walk"
var _next_footstep_distance: float = 0.0
var posture: Posture = Posture.STANDING
var body_height: float = AGENT_BODY_HEIGHT
var _posture_start_height: float = AGENT_BODY_HEIGHT
var _posture_target_height: float = AGENT_BODY_HEIGHT
var _posture_transition_duration: float = 0.0
var _posture_transition_elapsed: float = 0.0
var _death_fall_progress: float = 0.0
var _climb_progress: float = 0.0
var _climb_style: String = "climb"
var _last_visual_position: Vector3 = Vector3.ZERO
var _visual_position_ready: bool = false
var _sim_velocity: Vector3 = Vector3.ZERO
var _visual_stepped_in_sim: bool = false
var _reloading_visual: bool = false

## Direction of the most recent damaging hit, in WORLD space. Presentation
## only: it selects the direction-aware death fall and is never read back by
## any simulation value.
var _last_hit_direction: Vector3 = Vector3.ZERO

func _ready() -> void:
	if profile == null:
		push_error("Actor requires an ActorProfile resource.")
		current_state = ActorState.DEAD
		return

	current_health = maxf(profile.starting_health, 0.0)
	if profile.starting_weapon != null:
		current_weapon = profile.starting_weapon
		current_ammo = maxi(profile.starting_weapon.magazine_size, 0)

	if current_health <= 0.0:
		current_state = ActorState.DEAD
	_last_visual_position = global_position
	_visual_position_ready = true

func _process(delta: float) -> void:
	if current_state == ActorState.DEAD:
		_advance_death_fall(delta)
	if not simulation_clock_controlled:
		advance_simulation(delta)
	_advance_visual_presentation(delta)


func set_seated(value: bool, transition_duration: float = POSTURE_TRANSITION_DURATION) -> void:
	if current_state == ActorState.DEAD:
		return
	if value:
		posture = Posture.SEATED
	else:
		posture = Posture.CROUCHED if posture == Posture.CROUCHED else Posture.STANDING
	_posture_start_height = body_height
	_posture_target_height = _target_height_for_posture()
	_posture_transition_duration = maxf(transition_duration, 0.0)
	_posture_transition_elapsed = 0.0
	if _posture_transition_duration <= 0.0:
		body_height = _posture_target_height
		_sync_body_height()


func set_crouched(value: bool, transition_duration: float = POSTURE_TRANSITION_DURATION) -> void:
	if current_state == ActorState.DEAD or current_state == ActorState.INCAPACITATED:
		return
	if posture == Posture.SEATED:
		return
	var target_posture: Posture = Posture.CROUCHED if value else Posture.STANDING
	if posture == target_posture:
		return
	posture = target_posture
	_posture_start_height = body_height
	_posture_target_height = _target_height_for_posture()
	_posture_transition_duration = maxf(transition_duration, 0.0)
	_posture_transition_elapsed = 0.0
	if _posture_transition_duration <= 0.0:
		body_height = _posture_target_height
		_sync_body_height()


func is_crouched() -> bool:
	return posture == Posture.CROUCHED


func get_body_height() -> float:
	return body_height


func get_eye_height() -> float:
	if posture == Posture.CROUCHED:
		var crouch_fraction: float = inverse_lerp(
			CROUCHED_BODY_HEIGHT,
			AGENT_BODY_HEIGHT,
			body_height
		)
		return lerpf(
			CROUCHED_EYE_HEIGHT,
			STANDING_EYE_HEIGHT,
			clampf(crouch_fraction, 0.0, 1.0)
		)
	var posture_fraction: float = inverse_lerp(SEATED_BODY_HEIGHT, AGENT_BODY_HEIGHT, body_height)
	return lerpf(SEATED_EYE_HEIGHT, STANDING_EYE_HEIGHT, clampf(posture_fraction, 0.0, 1.0))


func _target_height_for_posture() -> float:
	match posture:
		Posture.SEATED:
			return SEATED_BODY_HEIGHT
		Posture.CROUCHED:
			return CROUCHED_BODY_HEIGHT
		_:
			return AGENT_BODY_HEIGHT


func get_or_create_visual_pivot() -> Node3D:
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot != null:
		return visual_pivot
	visual_pivot = CharacterVisual.new()
	visual_pivot.name = "VisualPivot"
	visual_pivot.position.y = VISUAL_PIVOT_HEIGHT
	add_child(visual_pivot)
	return visual_pivot


func face_world_position(target_position: Vector3) -> void:
	var direction: Vector3 = target_position - global_position
	direction.y = 0.0
	if direction.length_squared() <= 0.0001:
		return
	global_rotation.y = atan2(-direction.x, -direction.z)


func ensure_agent_collider() -> void:
	var visual_pivot: Node3D = get_or_create_visual_pivot()
	if visual_pivot.get_node_or_null("AgentCollider") != null:
		return
	var agent_body: StaticBody3D = StaticBody3D.new()
	agent_body.name = "AgentCollider"
	agent_body.collision_layer = 1
	agent_body.collision_mask = 0
	visual_pivot.add_child(agent_body)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.height = body_height
	capsule.radius = AGENT_BODY_RADIUS
	collision.shape = capsule
	collision.position.y = body_height * 0.5 - VISUAL_PIVOT_HEIGHT
	agent_body.add_child(collision)

func advance_simulation(delta: float) -> void:
	var elapsed_delta: float = maxf(delta, 0.0)
	var pos_before: Vector3 = global_position
	_advance_posture(elapsed_delta)
	if move_duration > 0.0:
		_step_move(elapsed_delta)
	if simulation_clock_controlled and elapsed_delta > 0.0:
		_sim_velocity = (global_position - pos_before) / elapsed_delta
		var visual: CharacterVisual = get_node_or_null("VisualPivot") as CharacterVisual
		if visual != null:
			visual.advance_animation(elapsed_delta, _sim_velocity, true)
			_visual_stepped_in_sim = true
	if not _is_bleeding():
		return

	bleed_timer = maxf(bleed_timer - elapsed_delta, 0.0)
	if bleed_timer <= 0.0:
		set_actor_state(ActorState.INCAPACITATED)


func _step_move(delta: float) -> void:
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		_cancel_move()
		return
	var previous_distance: float = move_path_distance * move_elapsed / move_duration
	move_elapsed = minf(move_elapsed + delta, move_duration)
	var fraction: float = move_elapsed / move_duration
	var current_distance: float = move_path_distance * fraction
	while _next_footstep_distance > 0.0 and current_distance >= _next_footstep_distance:
		SoundEffects.play_footstep(
			_position_along_move_path(_next_footstep_distance),
			move_footstep_style == "crawl"
		)
		_next_footstep_distance += 0.85
	if move_stand_distance >= 0.0 and previous_distance < move_stand_distance \
		and current_distance >= move_stand_distance:
		set_seated(false)
		move_stand_distance = -1.0
	global_position = _position_along_move_path(move_path_distance * fraction)
	if move_face_travel_direction:
		global_rotation.y = _facing_yaw_at_distance(move_path_distance * fraction)
	if move_elapsed >= move_duration:
		global_position = move_target_position
		var arrive_seated: bool = move_arrival_seated
		_cancel_move()
		if current_state == ActorState.MOVING:
			current_state = move_pending_state
		if arrive_seated:
			set_seated(true)


func _position_along_move_path(distance: float) -> Vector3:
	if move_path.size() < 2 or move_path_distance <= 0.0:
		return move_start_position.lerp(move_target_position, clampf(distance / maxf(move_path_distance, 0.001), 0.0, 1.0))
	var remaining_distance: float = maxf(distance, 0.0)
	for point_index: int in range(1, move_path.size()):
		var segment_start: Vector3 = move_path[point_index - 1]
		var segment_end: Vector3 = move_path[point_index]
		var segment_distance: float = segment_start.distance_to(segment_end)
		if segment_distance <= 0.0:
			continue
		if remaining_distance <= segment_distance:
			return segment_start.lerp(segment_end, remaining_distance / segment_distance)
		remaining_distance -= segment_distance
	return move_target_position


func _facing_yaw_at_distance(distance: float) -> float:
	if move_path.size() < 2:
		return move_start_rotation_y
	var remaining_distance: float = clampf(distance, 0.0, move_path_distance)
	var segment_entry_yaw: float = move_start_rotation_y
	for point_index: int in range(1, move_path.size()):
		var segment_start: Vector3 = move_path[point_index - 1]
		var segment_end: Vector3 = move_path[point_index]
		var segment_length: float = segment_start.distance_to(segment_end)
		if segment_length <= 0.0:
			continue
		var horizontal_length: float = Vector2(
			segment_end.x - segment_start.x,
			segment_end.z - segment_start.z
		).length()
		var segment_target_yaw: float = segment_entry_yaw
		if horizontal_length > 0.0001:
			var tangent: Vector3 = segment_end - segment_start
			segment_target_yaw = atan2(-tangent.x, -tangent.z)
		if remaining_distance >= segment_length:
			var alignment_fraction: float = minf(
				1.0,
				segment_length / FACE_TRAVEL_ALIGNMENT_DISTANCE
			)
			segment_entry_yaw = lerp_angle(
				segment_entry_yaw,
				segment_target_yaw,
				smoothstep(0.0, 1.0, alignment_fraction)
			)
			remaining_distance -= segment_length
			continue
		var distance_into_segment: float = maxf(remaining_distance, 0.0)
		var rotation_fraction: float = clampf(
			distance_into_segment / FACE_TRAVEL_ALIGNMENT_DISTANCE,
			0.0,
			1.0
		)
		return lerp_angle(
			segment_entry_yaw,
			segment_target_yaw,
			smoothstep(0.0, 1.0, rotation_fraction)
		)
	return segment_entry_yaw


func _is_bleeding() -> bool:
	return current_state == ActorState.WOUNDED or (
		current_state == ActorState.MOVING and move_pending_state == ActorState.WOUNDED
	)


func _cancel_move() -> void:
	move_duration = 0.0
	move_elapsed = 0.0
	move_path.clear()
	move_path_distance = 0.0
	move_stand_distance = -1.0
	move_arrival_seated = false
	move_face_travel_direction = false
	move_footstep_style = "walk"
	_next_footstep_distance = 0.0


func cancel_authored_movement() -> void:
	_cancel_move()

func capture_state_snapshot() -> Dictionary:
	return {
		"global_position": global_position,
		"global_rotation": global_rotation,
		"current_state": current_state,
		"current_health": current_health,
		"current_weapon": current_weapon,
		"current_ammo": current_ammo,
		"bleed_timer": bleed_timer,
		"motor_degradation": motor_degradation,
		"move_start_position": move_start_position,
		"move_target_position": move_target_position,
		"move_path": move_path.duplicate(),
		"move_path_distance": move_path_distance,
		"move_duration": move_duration,
		"move_elapsed": move_elapsed,
		"move_pending_state": move_pending_state,
		"move_stand_distance": move_stand_distance,
		"move_arrival_seated": move_arrival_seated,
		"move_face_travel_direction": move_face_travel_direction,
		"move_start_rotation_y": move_start_rotation_y,
		"move_footstep_style": move_footstep_style,
		"next_footstep_distance": _next_footstep_distance,
		"posture": posture,
		"body_height": body_height,
		"posture_start_height": _posture_start_height,
		"posture_target_height": _posture_target_height,
		"posture_transition_duration": _posture_transition_duration,
		"posture_transition_elapsed": _posture_transition_elapsed,
	}

func restore_state_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	var position_value: Variant = snapshot.get("global_position", global_position)
	if position_value is Vector3:
		global_position = position_value
	var rotation_value: Variant = snapshot.get("global_rotation", global_rotation)
	if rotation_value is Vector3:
		global_rotation = rotation_value
	current_state = int(snapshot.get("current_state", current_state))
	current_health = float(snapshot.get("current_health", current_health))
	var weapon_value: Variant = snapshot.get("current_weapon", current_weapon)
	current_weapon = weapon_value as WeaponData
	current_ammo = int(snapshot.get("current_ammo", current_ammo))
	bleed_timer = float(snapshot.get("bleed_timer", bleed_timer))
	motor_degradation = float(snapshot.get("motor_degradation", motor_degradation))
	move_start_position = snapshot.get("move_start_position", Vector3.ZERO)
	move_target_position = snapshot.get("move_target_position", Vector3.ZERO)
	move_path.clear()
	var saved_move_path: Variant = snapshot.get("move_path", [])
	if saved_move_path is Array:
		for path_point: Variant in saved_move_path:
			if path_point is Vector3:
				move_path.append(path_point)
	move_path_distance = float(snapshot.get("move_path_distance", 0.0))
	move_duration = float(snapshot.get("move_duration", 0.0))
	move_elapsed = float(snapshot.get("move_elapsed", 0.0))
	move_pending_state = int(snapshot.get("move_pending_state", ActorState.IDLE))
	move_stand_distance = float(snapshot.get("move_stand_distance", -1.0))
	move_arrival_seated = bool(snapshot.get("move_arrival_seated", false))
	move_face_travel_direction = bool(snapshot.get("move_face_travel_direction", false))
	move_start_rotation_y = float(snapshot.get("move_start_rotation_y", global_rotation.y))
	move_footstep_style = str(snapshot.get("move_footstep_style", "walk"))
	_next_footstep_distance = float(snapshot.get("next_footstep_distance", 0.0))
	posture = int(snapshot.get("posture", posture))
	body_height = float(snapshot.get("body_height", body_height))
	_posture_start_height = float(snapshot.get("posture_start_height", body_height))
	_posture_target_height = float(snapshot.get("posture_target_height", body_height))
	_posture_transition_duration = float(snapshot.get("posture_transition_duration", 0.0))
	_posture_transition_elapsed = float(snapshot.get("posture_transition_elapsed", 0.0))
	if move_duration > 0.0 and move_path.is_empty():
		move_path = [move_start_position, move_target_position]
		move_path_distance = move_start_position.distance_to(move_target_position)
	_death_fall_progress = 1.0 if current_state == ActorState.DEAD else 0.0
	_reloading_visual = current_state == ActorState.RELOADING
	_sync_body_height()
	_sync_death_pose()
	sync_visual_state()

func reset_runtime_state() -> void:
	_cancel_move()
	current_state = ActorState.IDLE
	current_health = maxf(profile.starting_health, 0.0) if profile != null else 0.0
	current_weapon = profile.starting_weapon if profile != null else null
	current_ammo = maxi(current_weapon.magazine_size, 0) if current_weapon != null else 0
	bleed_timer = 0.0
	motor_degradation = 0.0
	simulation_clock_controlled = false
	posture = Posture.STANDING
	body_height = AGENT_BODY_HEIGHT
	_posture_start_height = body_height
	_posture_target_height = body_height
	_posture_transition_duration = 0.0
	_posture_transition_elapsed = 0.0
	_death_fall_progress = 0.0
	_climb_progress = 0.0
	_climb_style = "climb"
	_reloading_visual = false
	_last_visual_position = global_position
	_visual_position_ready = true
	_sim_velocity = Vector3.ZERO
	_visual_stepped_in_sim = false
	_sync_body_height()
	_sync_death_pose()
	sync_visual_state()

## Applies damage to this actor.
##
## `authored_wound` carries the wound outcome that a historical record
## specifies, when one applies:
##
## - empty: the outcome is stochastic. The damage threshold in
##   `WoundCalculator` decides the state.
## - `"UNCHANGED"`: the record documents no injury from this source, so no
##   damage and no state change are applied.
## - `"RECORDED"`: the record documents an injury, whose state and bleed
##   duration are applied by its timeline event rather than a damage roll.
##
## `impulse_direction` is the WORLD-space direction the round was travelling.
## It is PRESENTATION ONLY: it selects the direction-aware death fall and is
## never read by any simulation value. Omitting it leaves the fall neutral, so
## every existing call site is unaffected.
func take_damage(
	damage: float,
	hit_location: String,
	authored_wound: Dictionary = {},
	impulse_direction: Vector3 = Vector3.ZERO
) -> void:
	var actor_name: String = _get_display_name()
	var health_before: float = current_health
	if impulse_direction != Vector3.ZERO:
		_last_hit_direction = impulse_direction
	var wound_state: int = WoundCalculator.ActorState.ACTIVE
	match current_state:
		ActorState.WOUNDED, ActorState.INCAPACITATED:
			wound_state = WoundCalculator.ActorState.WOUNDED
		ActorState.DEAD:
			wound_state = WoundCalculator.ActorState.DEAD

	var applied_damage: float = maxf(damage, 0.0)
	if current_state == ActorState.DEAD:
		print("[T:%.2f] %s takes no damage; already dead. Health remains %.1f." % [_get_simulation_time(), actor_name, current_health])
		return

	var authored_state: String = str(authored_wound.get("state", "")).to_upper()
	if authored_state == "UNCHANGED":
		# The historical record documents no injury from this shot, so the
		# resolved damage is not applied to the actor.
		print("[T:%.2f] %s takes a %s hit with no recorded injury (authored)." % [
			_get_simulation_time(),
			actor_name,
			hit_location.strip_edges().to_upper(),
		])
		return
	if authored_state == "RECORDED":
		print("[T:%.2f] %s has a recorded hit to %s; the authored timeline supplies its wound effect." % [
			_get_simulation_time(),
			actor_name,
			hit_location,
		])
		return

	var wound_result: WoundResult = WoundCalculator.apply_wound(
		wound_state,
		applied_damage,
		hit_location
	)
	current_health = maxf(current_health - applied_damage, 0.0)
	if wound_result.new_state == WoundCalculator.ActorState.DEAD or current_health <= 0.0:
		set_actor_state(ActorState.DEAD)
	elif wound_result.new_state == WoundCalculator.ActorState.WOUNDED and current_state != ActorState.INCAPACITATED:
		current_state = ActorState.WOUNDED
		bleed_timer = maxf(wound_result.bleed_timer, 0.0)
		motor_degradation = clampf(wound_result.motor_degradation, 0.0, 1.0)
	sync_visual_state()

	if current_state == ActorState.DEAD:
		print("[T:%.2f] %s takes %s hit (lethal, severity %.1f) - residual health %.1f." % [
			_get_simulation_time(),
			actor_name,
			hit_location.strip_edges().to_upper(),
			applied_damage,
			current_health,
		])
	else:
		print("[T:%.2f] %s takes %.1f damage to %s. Health: %.1f -> %.1f (%s)." % [
			_get_simulation_time(),
			actor_name,
			applied_damage,
			hit_location,
			health_before,
			current_health,
			_get_state_name(current_state),
		])
	if wound_result.new_state == WoundCalculator.ActorState.WOUNDED and current_state == ActorState.WOUNDED:
		print("  -> WOUNDED. Bleed timer: %.1fs, motor degradation: %.2f." % [bleed_timer, motor_degradation])


func move_to(destination: Vector3) -> bool:
	return move_along(destination, [])


func move_along(
		destination: Vector3,
		intermediate_points: Array[Vector3],
		stand_after_waypoint_index: int = -1,
		arrive_seated: bool = false,
		face_travel_direction: bool = false,
		footstep_style: String = "walk",
		movement_speed_multiplier: float = 1.0
) -> bool:
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		return false
	var route: Array[Vector3] = [global_position]
	route.append_array(intermediate_points)
	route.append(destination)
	var route_distance: float = 0.0
	for point_index: int in range(1, route.size()):
		route_distance += route[point_index - 1].distance_to(route[point_index])
	if route_distance <= 0.0:
		move_start_position = destination
		move_target_position = destination
		move_pending_state = ActorState.IDLE
		_cancel_move()
		set_seated(arrive_seated)
		if current_state != ActorState.WOUNDED:
			current_state = ActorState.IDLE
		return true
	var speed: float = movement_speed() * clampf(movement_speed_multiplier, 0.1, 2.0)
	if footstep_style == "run":
		speed *= RUN_MOVEMENT_SPEED_MULTIPLIER
	move_start_position = global_position
	move_target_position = destination
	move_path = route
	move_path_distance = route_distance
	move_duration = route_distance / speed
	move_elapsed = 0.0
	move_pending_state = ActorState.WOUNDED if current_state == ActorState.WOUNDED else ActorState.IDLE
	move_arrival_seated = arrive_seated
	move_face_travel_direction = face_travel_direction
	move_footstep_style = footstep_style
	_next_footstep_distance = 0.85
	move_start_rotation_y = global_rotation.y
	move_stand_distance = _distance_to_waypoint(stand_after_waypoint_index) \
		if stand_after_waypoint_index >= 0 and stand_after_waypoint_index < intermediate_points.size() else -1.0
	if move_stand_distance < 0.0 or is_zero_approx(move_stand_distance):
		set_seated(false)
	# Push the style to the presentation layer without touching speed or timing.
	var style_visual: CharacterVisual = get_node_or_null("VisualPivot") as CharacterVisual
	if style_visual != null:
		style_visual.set_movement_style(move_footstep_style)
	current_state = ActorState.MOVING
	print("[T:%.2f] %s follows a %.2f m route to %s over %.2f s." % [
		_get_simulation_time(),
		_get_display_name(),
		route_distance,
		destination,
		move_duration,
	])
	return true


func _distance_to_waypoint(waypoint_index: int) -> float:
	var path_index: int = waypoint_index + 1
	var distance: float = 0.0
	for point_index: int in range(1, path_index + 1):
		distance += move_path[point_index - 1].distance_to(move_path[point_index])
	return distance


func _advance_posture(delta: float) -> void:
	if _posture_transition_duration <= 0.0:
		return
	_posture_transition_elapsed = minf(
		_posture_transition_elapsed + delta,
		_posture_transition_duration
	)
	var fraction: float = _posture_transition_elapsed / _posture_transition_duration
	var eased_fraction: float = fraction * fraction * (3.0 - 2.0 * fraction)
	body_height = lerpf(_posture_start_height, _posture_target_height, eased_fraction)
	_sync_body_height()
	if _posture_transition_elapsed >= _posture_transition_duration:
		body_height = _posture_target_height
		_posture_transition_duration = 0.0
		_posture_transition_elapsed = 0.0
		_sync_body_height()


func _sync_body_height() -> void:
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot == null:
		return
	if visual_pivot.has_method("sync_posture"):
		visual_pivot.call("sync_posture", posture == Posture.SEATED, body_height, posture)
	if not (visual_pivot is CharacterVisual):
		var body: MeshInstance3D = visual_pivot.get_node_or_null("Body") as MeshInstance3D
		if body != null and body.mesh is CapsuleMesh:
			var body_mesh: CapsuleMesh = body.mesh as CapsuleMesh
			body_mesh.height = body_height
			body.position.y = body_height * 0.5 - VISUAL_PIVOT_HEIGHT
		var head: Node3D = visual_pivot.get_node_or_null("Head") as Node3D
		if head != null:
			head.position.y = minf(HEAD_BODY_TOP, body_height - 0.10) - VISUAL_PIVOT_HEIGHT
		var label: Node3D = visual_pivot.get_node_or_null("Name") as Node3D
		if label != null:
			label.position.y = body_height + 0.35 - VISUAL_PIVOT_HEIGHT
		var weapon: Node3D = visual_pivot.get_node_or_null("Weapon") as Node3D
		if weapon != null:
			weapon.position.y = body_height * 0.66 - VISUAL_PIVOT_HEIGHT
	var collision: CollisionShape3D = visual_pivot.get_node_or_null("AgentCollider/CollisionShape3D") as CollisionShape3D
	if collision != null and collision.shape is CapsuleShape3D:
		var capsule: CapsuleShape3D = collision.shape as CapsuleShape3D
		capsule.height = body_height
		collision.position.y = body_height * 0.5 - VISUAL_PIVOT_HEIGHT


func set_climb_progress(value: float) -> void:
	_climb_progress = clampf(value, 0.0, 1.0)
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot != null and visual_pivot.has_method("set_climb_progress"):
		visual_pivot.call("set_climb_progress", _climb_progress)


func get_climb_progress() -> float:
	return _climb_progress


func set_climb_style(style: String) -> void:
	_climb_style = style if not style.is_empty() else "climb"
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot != null and visual_pivot.has_method("set_climb_style"):
		visual_pivot.call("set_climb_style", _climb_style)


func set_reloading(active: bool) -> void:
	_reloading_visual = active
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot != null and visual_pivot.has_method("set_reloading"):
		visual_pivot.call("set_reloading", active)


func set_aiming(active: bool, target_world_position: Vector3 = Vector3.ZERO) -> void:
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot != null and visual_pivot.has_method("set_aiming"):
		visual_pivot.call("set_aiming", active, target_world_position)


func trigger_fire_pose(target_world_position: Vector3 = Vector3.ZERO) -> void:
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot != null and visual_pivot.has_method("trigger_fire_pose"):
		visual_pivot.call("trigger_fire_pose", target_world_position)


func sync_visual_state() -> void:
	var visual: CharacterVisual = get_node_or_null("VisualPivot") as CharacterVisual
	if visual == null:
		return
	visual.set_weapon_data(current_weapon)
	visual.set_actor_state(current_state, motor_degradation)
	visual.sync_posture(posture == Posture.SEATED, body_height, posture)
	visual.set_climb_style(_climb_style)
	visual.set_climb_progress(_climb_progress)
	visual.set_reloading(_reloading_visual)
	# Presentation only: the movement style selects the back-crawl layer and
	# never touches speed, duration, or any simulation value.
	visual.set_movement_style(move_footstep_style)
	visual.set_death_impulse(_last_hit_direction)


func _advance_visual_presentation(delta: float) -> void:
	var visual: CharacterVisual = get_node_or_null("VisualPivot") as CharacterVisual
	if visual == null:
		_last_visual_position = global_position
		_visual_position_ready = true
		_visual_stepped_in_sim = false
		return
	var velocity: Vector3 = Vector3.ZERO
	if _visual_position_ready and delta > 0.0:
		velocity = (global_position - _last_visual_position) / delta
	_last_visual_position = global_position
	_visual_position_ready = true
	if velocity.length_squared() < 0.0001 and _visual_stepped_in_sim:
		velocity = _sim_velocity
	var advance_phase: bool = not _visual_stepped_in_sim
	_visual_stepped_in_sim = false
	visual.advance_animation(delta, velocity, advance_phase)


func movement_speed() -> float:
	if profile == null:
		return 2.5
	return maxf(profile.movement_speed, 0.1)

func reload_weapon() -> bool:
	if current_weapon == null or current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		return false
	current_ammo = maxi(current_weapon.magazine_size, 0)
	_reloading_visual = false
	if current_state == ActorState.RELOADING:
		current_state = ActorState.IDLE
	sync_visual_state()
	return true

func set_actor_state(new_state: ActorState) -> void:
	var previous_state: ActorState = current_state
	current_state = new_state
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		_cancel_move()
		_reloading_visual = false
		if previous_state != current_state:
			terminal_state_entered.emit(self, current_state)
	if current_state == ActorState.DEAD:
		_death_fall_progress = 0.0
		_ensure_dead_standin()
	else:
		_death_fall_progress = 0.0
	_sync_death_pose()
	sync_visual_state()


func _advance_death_fall(delta: float) -> void:
	_ensure_dead_standin()
	_death_fall_progress = minf(
		_death_fall_progress + maxf(delta, 0.0) / DEATH_FALL_DURATION,
		1.0
	)
	_sync_death_pose()


func _sync_death_pose() -> void:
	var visual_pivot: Node3D = get_node_or_null("VisualPivot") as Node3D
	if visual_pivot == null:
		return
	var fall_amount: float = _death_fall_progress
	if current_state != ActorState.DEAD:
		fall_amount = 0.0
	var eased_fall: float = fall_amount * fall_amount * (3.0 - 2.0 * fall_amount)
	visual_pivot.rotation.z = DEATH_FALL_ANGLE * eased_fall
	if visual_pivot.has_method("set_death_progress"):
		visual_pivot.call("set_death_progress", eased_fall)


func _ensure_dead_standin() -> void:
	var visual_pivot: Node3D = get_or_create_visual_pivot()
	if visual_pivot.get_node_or_null("Body") != null:
		return
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	var body_mesh: CapsuleMesh = CapsuleMesh.new()
	body_mesh.height = AGENT_BODY_HEIGHT
	body_mesh.radius = AGENT_BODY_RADIUS
	body.mesh = body_mesh
	body.position.y = AGENT_BODY_HEIGHT * 0.5 - VISUAL_PIVOT_HEIGHT
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.92, 0.035, 0.025)
	material.roughness = 0.9
	body.material_override = material
	body.set_meta("temporary_death_standin", true)
	visual_pivot.add_child(body)

func transition_weapon(weapon_slot: String) -> bool:
	if profile == null or current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		return false

	var selected_weapon: WeaponData = null
	match weapon_slot.to_lower():
		"starting", "primary":
			selected_weapon = profile.starting_weapon
		"backup", "secondary":
			selected_weapon = profile.backup_weapon
		_:
			return false

	if selected_weapon == null:
		return false
	current_weapon = selected_weapon
	current_ammo = maxi(current_weapon.magazine_size, 0)
	sync_visual_state()
	return true

func fire_weapon(target: Node3D) -> bool:
	var actor_name: String = _get_display_name()
	if target == null:
		print("[T:%.2f] %s cannot fire: no target was provided." % [_get_simulation_time(), actor_name])
		return false
	if profile == null:
		print("[T:%.2f] %s cannot fire: no actor profile is assigned." % [_get_simulation_time(), actor_name])
		return false
	if current_ammo <= 0:
		print("[T:%.2f] %s cannot fire: no ammunition remains." % [_get_simulation_time(), actor_name])
		return false
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD or current_state == ActorState.RELOADING:
		print("[T:%.2f] %s cannot fire while %s." % [_get_simulation_time(), actor_name, _get_state_name(current_state)])
		return false

	var weapon: WeaponData = current_weapon
	if weapon == null:
		print("[T:%.2f] %s cannot fire: no weapon is equipped." % [_get_simulation_time(), actor_name])
		return false
	var target_name: String = target.name
	if target is Actor:
		target_name = (target as Actor)._get_display_name()
	print("[T:%.2f] %s attempts to fire %s at %s." % [
		_get_simulation_time(),
		actor_name,
		weapon.display_name,
		target_name,
	])

	if _get_random_generator().randf() < clampf(weapon.malfunction_chance, 0.0, 1.0):
		print("  -> MALFUNCTION. No shot fired; ammunition remains %d." % current_ammo)
		return false

	var shot_result: ShotResult = BallisticSolver.resolve_shot(
		global_position,
		target.global_position,
		weapon,
		ZERO_BARRIER_DENSITY
	)
	current_ammo -= 1
	SoundEffects.play_gunshot(global_position + Vector3.UP * get_eye_height(), weapon)
	trigger_fire_pose(target.global_position + Vector3.UP * 1.0)

	if shot_result.hit_success:
		print("  -> SHOT FIRED. HIT! Location: %s, Damage: %.1f. Ammunition remaining: %d." % [
			shot_result.hit_location,
			shot_result.final_damage,
			current_ammo,
		])
		if target.has_method("take_damage"):
			target.call("take_damage", shot_result.final_damage, shot_result.hit_location)
		else:
			print("  -> Target has no damage handler; damage was not applied.")
	else:
		var miss_reason: String = shot_result.reason if not shot_result.reason.is_empty() else "No hit was registered."
		var shot_outcome: String = "BLOCKED" if miss_reason.to_upper() == "BLOCKED" else "MISS"
		print("  -> SHOT %s: %s. Ammunition remaining: %d." % [shot_outcome, miss_reason, current_ammo])

	return shot_result.hit_success

static func set_random_seed(seed_value: int) -> void:
	_get_random_generator().seed = seed_value

static func _get_random_generator() -> RandomNumberGenerator:
	if _random_generator == null:
		_random_generator = RandomNumberGenerator.new()
		_random_generator.seed = DEFAULT_RANDOM_SEED
	return _random_generator

func _get_display_name() -> String:
	if profile != null and not profile.display_name.is_empty():
		return profile.display_name
	return name

func _get_simulation_time() -> float:
	var manager: Node = get_tree().root.get_node_or_null("SimulationManager")
	if manager == null:
		return 0.0
	return float(manager.get("current_time"))

func _get_state_name(state: ActorState) -> String:
	match state:
		ActorState.IDLE:
			return "IDLE"
		ActorState.MOVING:
			return "MOVING"
		ActorState.FIRING:
			return "FIRING"
		ActorState.RELOADING:
			return "RELOADING"
		ActorState.WOUNDED:
			return "WOUNDED"
		ActorState.INCAPACITATED:
			return "INCAPACITATED"
		ActorState.DEAD:
			return "DEAD"
	return "UNKNOWN"
