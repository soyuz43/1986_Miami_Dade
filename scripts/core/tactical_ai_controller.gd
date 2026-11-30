class_name TacticalAIController
extends RefCounted

## Minimal live opponent controller for the graybox tactical slice.

var actor: Actor = null
var target: Actor = null
var weapon: WeaponRuntime = null
var fire_cooldown: float = 0.0
var accuracy: float = 0.30
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func configure(actor_node: Actor, target_actor: Actor, seed_value: int = 1986) -> void:
	actor = actor_node
	target = target_actor
	weapon = WeaponRuntime.new()
	weapon.configure(actor, seed_value)
	_random.seed = seed_value


func tick(delta: float) -> bool:
	if weapon == null:
		return false
	weapon.tick(delta)
	fire_cooldown = maxf(fire_cooldown - delta, 0.0)
	if actor == null or target == null or actor.current_state == Actor.ActorState.DEAD:
		return false
	if target.current_state == Actor.ActorState.DEAD:
		return false
	if weapon.ammo <= 0:
		weapon.start_reload()
		return false
	if fire_cooldown > 0.0 or not weapon.can_fire():
		return false
	var origin: Vector3 = actor.global_position + Vector3.UP * actor.get_eye_height()
	var target_position: Vector3 = target.global_position + Vector3.UP * target.get_eye_height()
	var direction: Vector3 = (target_position - origin).normalized()
	if _random.randf() > accuracy:
		direction = direction.rotated(Vector3.UP, _random.randf_range(-0.22, 0.22))
	fire_cooldown = 1.75
	if not weapon.try_fire():
		return false
	actor.current_ammo = weapon.ammo
	var result: LiveShotResult = ShotResolver.resolve(
		actor.get_world_3d(), origin, direction, weapon.weapon, _own_collider_exclusions(),
		ShotResolver.DEFAULT_RANGE, target
	)
	if result.hit_success:
		result.target_actor.take_damage(result.damage, result.hit_location)
	return true


func _own_collider_exclusions() -> Array[RID]:
	var exclusions: Array[RID] = []
	if actor == null:
		return exclusions
	var collider: CollisionObject3D = actor.get_node_or_null(
		"VisualPivot/AgentCollider"
	) as CollisionObject3D
	if collider != null:
		exclusions.append(collider.get_rid())
	return exclusions
