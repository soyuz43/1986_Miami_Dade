class_name WeaponRuntime
extends RefCounted

## Live weapon state for the tactical branch.
## Historical firing continues to use Actor.fire_weapon and BallisticSolver.

var weapon: WeaponData = null
var ammo: int = 0
var cooldown_remaining: float = 0.0
var reload_remaining: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func configure(actor: Actor, seed_value: int = 1986, reset_magazine: bool = false) -> void:
	if actor == null:
		return
	weapon = actor.current_weapon
	if weapon == null and actor.profile != null:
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


func is_reloading() -> bool:
	return reload_remaining > 0.0


func get_ammo_text() -> String:
	if weapon == null:
		return "No weapon"
	if is_reloading():
		return "Reloading %.1fs" % reload_remaining
	return "%d / %d" % [ammo, weapon.magazine_size]
