class_name WeaponRuntime
extends RefCounted

## Live weapon state for the tactical branch.
## Historical firing continues to use Actor.fire_weapon and BallisticSolver.
##
## The seeded random stream also drives shot dispersion, so a given seed
## always reproduces the same spray pattern.

## Modeled dispersion used when a weapon resource carries no sourced cone
## half-angle. The documented sources do not establish dispersion for these
## weapons, so this is an explicit approximation for the tactical branch and
## is not a validated ballistic figure.
const MODELLED_FALLBACK_SPREAD_DEGREES: float = 6.0

var weapon: WeaponData = null
var ammo: int = 0
var cooldown_remaining: float = 0.0
var reload_remaining: float = 0.0
## Optional per-run cone override in degrees.
##
## This exists for beats that are calibrated to a sourced outcome rather
## than derived from the weapon resource. A value of zero or less leaves the
## weapon resource's own modeled cone in place, so the tactical sandbox and
## every other beat keep their shared dispersion behavior.
var spread_override_degrees: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func configure(
		actor: Actor,
		seed_value: int = 1986,
		reset_magazine: bool = false,
		allow_profile_fallback: bool = true
) -> void:
	if actor == null:
		return
	weapon = actor.current_weapon
	if weapon == null and actor.profile != null and allow_profile_fallback:
		weapon = actor.profile.starting_weapon
	ammo = actor.current_ammo
	if weapon != null and (reset_magazine or ammo <= 0):
		ammo = weapon.magazine_size
	_random.seed = seed_value


func tick(delta: float) -> void:
	cooldown_remaining = maxf(cooldown_remaining - delta, 0.0)
	if reload_remaining <= 0.0:
		return
	reload_remaining = maxf(reload_remaining - delta, 0.0)
	if reload_remaining <= 0.0 and weapon != null:
		ammo = weapon.magazine_size


func can_fire() -> bool:
	return weapon != null and ammo > 0 and cooldown_remaining <= 0.0 and reload_remaining <= 0.0


func try_fire() -> bool:
	if not can_fire():
		return false
	if _random.randf() < clampf(weapon.malfunction_chance, 0.0, 1.0):
		return false
	ammo -= 1
	cooldown_remaining = 60.0 / maxf(weapon.rounds_per_minute, 180.0)
	return true


func start_reload() -> bool:
	if weapon == null or reload_remaining > 0.0:
		return false
	if ammo >= weapon.magazine_size:
		return false
	reload_remaining = maxf(weapon.reload_time_seconds, 1.8)
	return true


## Returns the aim direction dispersed inside the weapon's modeled cone.
##
## The cone half-angle is `spread_degrees`. A weapon without a modeled spread
## uses the modeled fallback cone. `extra_degrees` widens the cone further
## for callers that model an unsupported, rapid-fire stance.
##
## The dispersion draw uses the seeded generator, so a fixed seed always
## produces the same spray pattern.
func apply_spread(direction: Vector3, extra_degrees: float = 0.0) -> Vector3:
	if weapon == null:
		return direction
	var aim: Vector3 = direction.normalized()
	if aim.length_squared() <= 0.0:
		return aim
	var spread_degrees: float = weapon.spread_degrees
	if spread_degrees <= 0.0:
		spread_degrees = MODELLED_FALLBACK_SPREAD_DEGREES
	if spread_override_degrees > 0.0:
		spread_degrees = spread_override_degrees
	spread_degrees += extra_degrees
	if spread_degrees <= 0.0:
		return aim
	var cone_half_angle: float = deg_to_rad(spread_degrees)
	var cone_radius: float = tan(cone_half_angle)
	var radial_distance: float = sqrt(_random.randf()) * cone_radius
	var azimuth: float = _random.randf_range(0.0, TAU)
	var yaw_basis: Vector3 = Vector3.UP.cross(aim)
	if yaw_basis.length_squared() < 0.000001:
		yaw_basis = Vector3.RIGHT
	yaw_basis = yaw_basis.normalized()
	var pitch_basis: Vector3 = aim.cross(yaw_basis).normalized()
	var spread_direction: Vector3 = (
		aim
		+ yaw_basis * (radial_distance * cos(azimuth))
		+ pitch_basis * (radial_distance * sin(azimuth))
	)
	return spread_direction.normalized()


func is_reloading() -> bool:
	return reload_remaining > 0.0


func get_ammo_text() -> String:
	if weapon == null:
		return "No weapon"
	if is_reloading():
		return "Reloading %.1fs" % reload_remaining
	return "%d / %d" % [ammo, weapon.magazine_size]
