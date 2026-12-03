class_name FirstPersonController
extends Node

const ScreenEffectsScript = preload("res://scripts/effects/screen_effects.gd")

signal fire_requested
signal actor_moved(position: Vector3)

## Minimal first-person possession controller for the selected actor.
## It intentionally uses physical key polling so the prototype does not need
## a larger input-map and UI pass before the spawn system can be exercised.

const WALK_SPEED: float = 3.2
const SPRINT_SPEED: float = 5.2
const CROUCH_SPEED: float = 1.8
const MOUSE_SENSITIVITY: float = 0.0022
const WORLD_BOUNDS: Rect2 = Rect2(-18.0, -62.0, 48.0, 70.0)
const BODY_HEIGHT: float = 1.70
const BODY_RADIUS: float = 0.30
const CROUCH_TRANSITION_DURATION: float = 0.12

var actor: Node3D = null
var camera: Camera3D = null
var active: bool = false
var eye_height: float = 1.62
var movement_locked: bool = false
var _screen_effects: ScreenEffectsScript = null

var _yaw: float = 0.0
var _pitch: float = 0.0
var _lean: float = 0.0
var _crouching: bool = false
var _movement_shape: CapsuleShape3D


func _ready() -> void:
	_movement_shape = CapsuleShape3D.new()
	_movement_shape.radius = BODY_RADIUS
	_movement_shape.height = BODY_HEIGHT


func configure(player_actor: Node3D, player_camera: Camera3D, camera_height: float) -> void:
	actor = player_actor
	camera = player_camera
	eye_height = camera_height
	movement_locked = false
	_crouching = false
	if actor is Actor:
		(actor as Actor).set_crouched(false, 0.0)
	if actor != null:
		_yaw = actor.rotation.y
	_update_camera()


func set_screen_effects(effects: ScreenEffectsScript) -> void:
	_screen_effects = effects
	if camera != null:
		_screen_effects.set_camera(camera)


func set_active(value: bool) -> void:
	active = value
	movement_locked = false
	if active:
		_yaw = actor.rotation.y if actor != null else 0.0
		_pitch = 0.0
		_update_camera()


func set_mouse_captured(captured: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	set_mouse_captured(false)


func _process(delta: float) -> void:
	if not active or actor == null or camera == null:
		return
	if movement_locked:
		_update_camera()
		return

	var position_before: Vector3 = actor.global_position
	var forward_amount: float = _key_axis(KEY_W, KEY_S)
	var strafe_amount: float = _key_axis(KEY_D, KEY_A)
	_crouching = Input.is_physical_key_pressed(KEY_CTRL)
	var sprinting: bool = Input.is_physical_key_pressed(KEY_SHIFT) and not _crouching
	if not is_zero_approx(forward_amount) or not is_zero_approx(strafe_amount):
		if actor is Actor:
			(actor as Actor).set_seated(false, 0.0)
		var forward: Vector3 = Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var right: Vector3 = Vector3(cos(_yaw), 0.0, -sin(_yaw))
		var movement: Vector3 = forward * forward_amount + right * strafe_amount
		var speed: float = WALK_SPEED
		if sprinting:
			speed = SPRINT_SPEED
		elif _crouching:
			speed = CROUCH_SPEED
		var displacement: Vector3 = movement.normalized() * speed * delta
		move_actor(displacement)

	_update_crouch_state()
	actor.rotation.y = _yaw
	if not actor.global_position.is_equal_approx(position_before):
		actor_moved.emit(actor.global_position)
	_update_camera()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and event.pressed:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			set_mouse_captured(true)
			return
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			fire_requested.emit()
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.echo:
			return
		if key_event.keycode == KEY_Q:
			_lean = -1.0 if key_event.pressed else 0.0
		elif key_event.keycode == KEY_E:
			_lean = 1.0 if key_event.pressed else 0.0
		return
	if not (event is InputEventMouseMotion):
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var mouse_motion: InputEventMouseMotion = event as InputEventMouseMotion
	_yaw = wrapf(_yaw - mouse_motion.relative.x * MOUSE_SENSITIVITY, -PI, PI)
	_pitch = clampf(_pitch - mouse_motion.relative.y * MOUSE_SENSITIVITY, -1.35, 1.35)


func _key_axis(positive_key: Key, negative_key: Key) -> float:
	var amount: float = 0.0
	if Input.is_physical_key_pressed(positive_key):
		amount += 1.0
	if Input.is_physical_key_pressed(negative_key):
		amount -= 1.0
	return amount


func look_at_world_position(target_position: Vector3) -> void:
	if actor == null or camera == null:
		return
	_update_camera()
	var direction: Vector3 = target_position - camera.global_position
	var horizontal_distance: float = Vector2(direction.x, direction.z).length()
	_yaw = atan2(-direction.x, -direction.z)
	_pitch = clampf(atan2(direction.y, horizontal_distance), -1.35, 1.35)
	actor.rotation.y = _yaw
	_update_camera()


func set_crouched(value: bool) -> void:
	_crouching = value
	_update_crouch_state()
	_update_camera()


func move_actor(displacement: Vector3) -> bool:
	if not active or actor == null or camera == null or movement_locked:
		return false
	var position_before: Vector3 = actor.global_position
	var candidate: Vector3 = actor.global_position + displacement
	candidate.x = clampf(candidate.x, WORLD_BOUNDS.position.x, WORLD_BOUNDS.end.x)
	candidate.z = clampf(candidate.z, WORLD_BOUNDS.position.y, WORLD_BOUNDS.end.y)
	if _can_occupy(candidate):
		actor.global_position = candidate
	else:
		var x_candidate: Vector3 = actor.global_position
		x_candidate.x = clampf(x_candidate.x + displacement.x, WORLD_BOUNDS.position.x, WORLD_BOUNDS.end.x)
		if _can_occupy(x_candidate):
			actor.global_position.x = x_candidate.x
		var z_candidate: Vector3 = actor.global_position
		z_candidate.z = clampf(z_candidate.z + displacement.z, WORLD_BOUNDS.position.y, WORLD_BOUNDS.end.y)
		if _can_occupy(z_candidate):
			actor.global_position.z = z_candidate.z
	return not actor.global_position.is_equal_approx(position_before)


func _can_occupy(candidate_position: Vector3) -> bool:
	if camera == null or camera.get_world_3d() == null or _movement_shape == null:
		return true
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = _movement_shape
	var body_height: float = BODY_HEIGHT
	if actor is Actor:
		body_height = (actor as Actor).get_body_height()
	query.transform = Transform3D(
		Basis.IDENTITY,
		candidate_position + Vector3.UP * (body_height * 0.5 + 0.01)
	)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var excluded_bodies: Array[RID] = []
	var player_collider: CollisionObject3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if player_collider != null:
		excluded_bodies.append(player_collider.get_rid())
	query.exclude = excluded_bodies
	query.margin = 0.0
	return camera.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _update_camera() -> void:
	if actor == null or camera == null:
		return
	var camera_height: float = eye_height
	if actor is Actor:
		camera_height = (actor as Actor).get_eye_height()
	var right: Vector3 = Vector3(cos(_yaw), 0.0, -sin(_yaw))
	camera.global_position = actor.global_position + Vector3(0.0, camera_height, 0.0) + right * (_lean * 0.38)
	camera.rotation = Vector3(_pitch, _yaw, _lean * -0.10)
	if _screen_effects != null:
		_screen_effects.set_camera_base_transform(camera.global_transform)


func _update_crouch_state() -> void:
	if actor is Actor:
		(actor as Actor).set_crouched(_crouching, CROUCH_TRANSITION_DURATION)
	_movement_shape.height = (actor as Actor).get_body_height() if actor is Actor else BODY_HEIGHT


func set_movement_locked(value: bool) -> void:
	movement_locked = value
	if value:
		_lean = 0.0
