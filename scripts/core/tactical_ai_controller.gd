class_name TacticalAIController
extends RefCounted

signal cover_impact(world_position: Vector3, material: String)

## Live opponent controller for the graybox tactical slice.
##
## The controller fires suppressive bursts rather than aimed single shots.
## The round cadence is independent of line of sight: the AI keeps shooting
## at the target's last known position while the target is behind cover, so
## rounds strike the cover, the vehicles, or the ground.
##
## Misses are geometric rather than a per-shot coin flip. Every round is
## dispersed inside the weapon's modeled cone and then resolved by
## ShotResolver, so a round either connects with the target or lands on
## whatever the ray hits first.

const BURST_ROUNDS: int = 4
const BURST_ROUND_INTERVAL: float = 0.30
const BURST_PAUSE: float = 2.40
const DEFAULT_AIM_BIAS: float = 0.30
## Fraction of the target's body height that the AI aims at. The chest is
## used instead of the eye line so the rounds pass through the target's
## cover rather than over it.
const AIM_HEIGHT_RATIO: float = 0.62
## Extra dispersion applied to suppressive bursts. The opponents fire many
## rounds without individually sighting each shot, so their effective cone
## is wider than a single aimed shot. This is a modeled approximation, not a
## sourced figure.
const SUPPRESSIVE_SPREAD_DEGREES: float = 10.0

var actor: Actor = null
var target: Actor = null
var weapon: WeaponRuntime = null
var fire_cooldown: float = 0.0
## Aim bias toward the target's current position while it is visible. Hit
## probability comes from the weapon's dispersion cone, not from this value.
var accuracy: float = DEFAULT_AIM_BIAS
var shots_fired: int = 0
var hits_landed: int = 0
var rounds_blocked: int = 0
var _last_known_target_position: Vector3 = Vector3.ZERO
var _has_sighting: bool = false
var _burst_rounds_left: int = BURST_ROUNDS


func configure(actor_node: Actor, target_actor: Actor, seed_value: int = 1986) -> void:
	actor = actor_node
	target = target_actor
	weapon = WeaponRuntime.new()
	weapon.configure(actor, seed_value)
	_last_known_target_position = _target_torso_position()
	_has_sighting = false
	shots_fired = 0
	hits_landed = 0
	rounds_blocked = 0
	_burst_rounds_left = BURST_ROUNDS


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
		actor.set_reloading(weapon.is_reloading())
		return false
	actor.set_reloading(weapon.is_reloading())
	if fire_cooldown > 0.0 or not weapon.can_fire():
		var passive_target: Vector3 = _target_torso_position()
		actor.face_world_position(passive_target)
		actor.set_aiming(_has_sighting, passive_target)
		return false
	var origin: Vector3 = actor.global_position + Vector3.UP * actor.get_eye_height()
	var target_position: Vector3 = _target_torso_position()
	actor.face_world_position(target_position)
	if _line_of_sight_blocked(origin, target_position):
		_has_sighting = false
	else:
		_has_sighting = true
	var aim_position: Vector3 = _last_known_target_position
	if _has_sighting:
		# The aim bias only carries the shot partway toward a target that has
		# moved since the last round, so a moving target is not tracked
		# perfectly and the rounds lag behind it.
		aim_position = _last_known_target_position.lerp(
			target_position, clampf(accuracy, 0.0, 1.0)
		)
		_last_known_target_position = target_position
	actor.set_aiming(_has_sighting, aim_position)
	if not weapon.try_fire():
		return false
	fire_cooldown = _next_fire_delay()
	actor.current_ammo = weapon.ammo
	actor.trigger_fire_pose(aim_position)
	SoundEffects.play_gunshot(origin, weapon.weapon)
	shots_fired += 1
	var direction: Vector3 = weapon.apply_spread(
		(aim_position - origin).normalized(), SUPPRESSIVE_SPREAD_DEGREES
	)
	var result: LiveShotResult = ShotResolver.resolve(
		actor.get_world_3d(), origin, direction, weapon.weapon, _own_collider_exclusions(),
		ShotResolver.DEFAULT_RANGE, target
	)
	if result.hit_success:
		hits_landed += 1
		result.target_actor.take_damage(result.damage, result.hit_location, {}, direction)
	elif result.blocked:
		rounds_blocked += 1
		cover_impact.emit(result.impact_position, result.barrier_material)
	return true


func _next_fire_delay() -> float:
	_burst_rounds_left -= 1
	if _burst_rounds_left > 0:
		return BURST_ROUND_INTERVAL
	_burst_rounds_left = BURST_ROUNDS
	return BURST_ROUND_INTERVAL + BURST_PAUSE


func _target_torso_position() -> Vector3:
	if target == null:
		return Vector3.ZERO
	return target.global_position + Vector3.UP * (target.get_body_height() * AIM_HEIGHT_RATIO)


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


## Returns true when something other than the target blocks the ray.
##
## This only decides where the AI aims. It never decides whether the AI
## fires: cover is resolved per round by ShotResolver.
func _line_of_sight_blocked(origin: Vector3, target_position: Vector3) -> bool:
	var world: World3D = actor.get_world_3d() if actor != null else null
	if world == null:
		return false
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin, target_position
	)
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = _own_collider_exclusions()
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider") as Object
	return _actor_from_collider(collider) != target


func _actor_from_collider(collider: Object) -> Actor:
	var node: Node = collider as Node
	while node != null:
		if node is Actor:
			return node as Actor
		node = node.get_parent()
	return null
