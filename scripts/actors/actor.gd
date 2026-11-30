class_name Actor
extends Node3D

enum ActorState {
	IDLE,
	MOVING,
	FIRING,
	RELOADING,
	WOUNDED,
	INCAPACITATED,
	DEAD,
}

const DEFAULT_RANDOM_SEED: int = 1
const ZERO_BARRIER_DENSITY: float = 0.0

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
var move_duration: float = 0.0
var move_elapsed: float = 0.0
var move_pending_state: int = ActorState.IDLE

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

func _process(delta: float) -> void:
	if simulation_clock_controlled:
		return
	advance_simulation(delta)

func advance_simulation(delta: float) -> void:
	var elapsed_delta: float = maxf(delta, 0.0)
	if move_duration > 0.0:
		_step_move(elapsed_delta)
	if not _is_bleeding():
		return

	bleed_timer = maxf(bleed_timer - elapsed_delta, 0.0)
	if bleed_timer <= 0.0:
		set_actor_state(ActorState.INCAPACITATED)


func _step_move(delta: float) -> void:
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		_cancel_move()
		return
	move_elapsed = minf(move_elapsed + delta, move_duration)
	var fraction: float = move_elapsed / move_duration
	global_position = move_start_position.lerp(move_target_position, fraction)
	if move_elapsed >= move_duration:
		move_duration = 0.0
		move_elapsed = 0.0
		global_position = move_target_position
		if current_state == ActorState.MOVING:
			current_state = move_pending_state


func _is_bleeding() -> bool:
	return current_state == ActorState.WOUNDED or (
		current_state == ActorState.MOVING and move_pending_state == ActorState.WOUNDED
	)


func _cancel_move() -> void:
	move_duration = 0.0
	move_elapsed = 0.0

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
		"move_duration": move_duration,
		"move_elapsed": move_elapsed,
		"move_pending_state": move_pending_state,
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
	move_duration = float(snapshot.get("move_duration", 0.0))
	move_elapsed = float(snapshot.get("move_elapsed", 0.0))
	move_pending_state = int(snapshot.get("move_pending_state", ActorState.IDLE))

func take_damage(damage: float, hit_location: String) -> void:
	var actor_name: String = _get_display_name()
	var health_before: float = current_health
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
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		return false
	if destination == global_position:
		move_start_position = destination
		move_target_position = destination
		move_duration = 0.0
		move_elapsed = 0.0
		move_pending_state = ActorState.IDLE
		if current_state != ActorState.WOUNDED:
			current_state = ActorState.IDLE
		return true
	var speed: float = movement_speed()
	var distance: float = global_position.distance_to(destination)
	move_start_position = global_position
	move_target_position = destination
	move_duration = distance / speed
	move_elapsed = 0.0
	move_pending_state = ActorState.WOUNDED if current_state == ActorState.WOUNDED else ActorState.IDLE
	current_state = ActorState.MOVING
	print("[T:%.2f] %s moves %.2f m to %s over %.2f s." % [
		_get_simulation_time(),
		_get_display_name(),
		distance,
		destination,
		move_duration,
	])
	return true


func movement_speed() -> float:
	if profile == null:
		return 2.5
	return maxf(profile.movement_speed, 0.1)

func reload_weapon() -> bool:
	if current_weapon == null or current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		return false
	current_ammo = maxi(current_weapon.magazine_size, 0)
	if current_state == ActorState.RELOADING:
		current_state = ActorState.IDLE
	return true

func set_actor_state(new_state: ActorState) -> void:
	current_state = new_state
	if current_state == ActorState.INCAPACITATED or current_state == ActorState.DEAD:
		_cancel_move()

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
