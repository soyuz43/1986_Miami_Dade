class_name ProjectileTrajectory
extends RefCounted

## Closed-form point-mass exterior ballistics for a single projectile.
##
## This class is PURE MATH. It holds no physics body, no node, and no mutable
## state that advances over time: `get_position_at_time()` is a function of `t`
## alone. That is what makes a shot deterministic and what lets the resolver
## evaluate the trajectory at arbitrary times without stepping from the muzzle.
##
## SCOPED SIMPLIFICATION — read before trusting the numbers:
##
##  * The projectile is a point mass. There is no wind, no ricochet, no
##    angle-dependent deflection and no gyroscopic spin drift.
##  * Drag is modelled as a quadratic retardation of SPEED along the launch
##    direction, and gravity is superposed as an independent vertical offset.
##    A drag force that acted on the true (falling) velocity vector would also
##    retard the fall; that coupling is omitted. The omission is second order
##    in the drop angle, which at this project's engagement distances is
##    ~1e-4 rad, so the error is far below the millimetre scale.
##  * The closed form is therefore:
##
##        s(t)  = ln(1 + k*v0*t) / k        (path length, k = drag_k in 1/m)
##        v(t)  = v0 / (1 + k*v0*t)          (speed along the launch direction)
##        p(t)  = origin + dir*s(t) + 0.5*g*t^2
##
##    with `g` the gravity VECTOR (0, -9.81, 0) by default.
##
## Why this model and not an integrator: an Euler or Runge-Kutta step has to
## be replayed from t = 0 to answer "where is the round at time t", which makes
## the answer depend on the step sequence and costs O(t/dt) per query. The
## closed form answers the same question in O(1) with no accumulated error, so
## the resolver can bound a shot's flight time from the target range directly
## and evaluate both ends of each collision segment exactly.
##
## Quadratic drag (not linear) because the Reynolds number of a bullet at
## 250-1000 m/s is ~1e5-1e6, where drag is dominated by the inertial term and
## scales with v^2, not v.

## Standard gravity. NOT scaled down: the CQB drop figures this project
## asserts are only correct at real g.
const GRAVITY: float = 9.81

## Sea-level air density, kg/m^3. Used only to derive `drag_k` from a
## weapon's dimensionless drag coefficient.
const AIR_DENSITY: float = 1.225

## A weapon with no modelled ballistics must not silently become a
## zero-velocity round, so this is the explicit "not modelled" sentinel.
const UNMODELLED: float = 0.0

var origin: Vector3 = Vector3.ZERO
## Unit launch direction.
var direction: Vector3 = Vector3.FORWARD
## Launch speed, m/s.
var muzzle_velocity: float = UNMODELLED
## Projectile mass, kg. Retained for reporting; `drag_k` already absorbs it.
var projectile_mass: float = 0.0
## Quadratic drag retardation coefficient in 1/m, such that dv/dt = -k*v^2.
var drag_k: float = 0.0
## Gravity vector, m/s^2. Overridable so the verifier can prove the drop check
## is non-vacuous by zeroing it.
var gravity_vector: Vector3 = Vector3(0.0, -GRAVITY, 0.0)


## Builds a trajectory from a weapon's modelled ballistic fields.
##
## Returns null when the weapon carries no modelled ballistics, so the caller
## can fall back to the instant-hit path explicitly rather than by accident.
static func from_weapon(
		launch_origin: Vector3,
		launch_direction: Vector3,
		weapon: WeaponData,
		gravity: Vector3 = Vector3(0.0, -GRAVITY, 0.0)
) -> ProjectileTrajectory:
	if weapon == null:
		return null
	if weapon.muzzle_velocity <= UNMODELLED or weapon.projectile_mass <= UNMODELLED:
		return null
	var trajectory: ProjectileTrajectory = ProjectileTrajectory.new()
	trajectory.origin = launch_origin
	var normalised: Vector3 = launch_direction.normalized()
	trajectory.direction = normalised if normalised.length_squared() > 0.0 else Vector3.FORWARD
	trajectory.muzzle_velocity = weapon.muzzle_velocity
	trajectory.projectile_mass = weapon.projectile_mass
	trajectory.drag_k = drag_k_for(
		weapon.drag_coefficient,
		weapon.projectile_diameter,
		weapon.projectile_mass
	)
	trajectory.gravity_vector = gravity
	return trajectory


## Quadratic drag retardation k = 0.5 * rho * Cd * A / m, in 1/m.
##
## Returns 0.0 for any non-physical input, which the closed form treats as the
## drag-free limit. The verifier relies on that limit to prove the drag check
## can fail.
static func drag_k_for(
		drag_coefficient: float,
		diameter: float,
		mass: float
) -> float:
	if drag_coefficient <= 0.0 or diameter <= 0.0 or mass <= 0.0:
		return 0.0
	var area: float = PI * 0.25 * diameter * diameter
	var k: float = 0.5 * AIR_DENSITY * drag_coefficient * area / mass
	if not is_finite(k) or k < 0.0:
		return 0.0
	return k


## Exact world-space position at time `t` seconds after the muzzle.
##
## Pure function of `t`: calling it twice with the same `t` returns the same
## value, and calling it in any order returns the same value. This is the
## property the determinism assertion rests on.
func get_position_at_time(t: float) -> Vector3:
	if t <= 0.0:
		return origin
	return origin + direction * get_path_length_at_time(t) \
		+ 0.5 * gravity_vector * (t * t)


## Distance travelled along the launch direction at time `t`.
##
## This is the integral of v(t) = v0 / (1 + k*v0*t). It is NOT `v0 * t`: drag
## makes the round cover less ground than its muzzle velocity implies.
func get_path_length_at_time(t: float) -> float:
	if t <= 0.0 or muzzle_velocity <= UNMODELLED:
		return 0.0
	if drag_k <= 0.0:
		return muzzle_velocity * t
	return log(1.0 + drag_k * muzzle_velocity * t) / drag_k


## Time at which the round has covered `path_length` along the launch direction.
##
## The inverse of `get_path_length_at_time()`. Used to bound a shot's flight by
## the requested range without marching.
func get_time_at_path_length(path_length: float) -> float:
	if path_length <= 0.0 or muzzle_velocity <= UNMODELLED:
		return 0.0
	if drag_k <= 0.0:
		return path_length / muzzle_velocity
	var exponent: float = drag_k * path_length
	if exponent > 60.0:
		exponent = 60.0
	return (exp(exponent) - 1.0) / (drag_k * muzzle_velocity)


## Velocity VECTOR at time `t`, including the vertical term from gravity.
func get_velocity_at_time(t: float) -> Vector3:
	if t <= 0.0 or muzzle_velocity <= UNMODELLED:
		return direction * muzzle_velocity
	var speed: float = muzzle_velocity
	if drag_k > 0.0:
		speed = muzzle_velocity / (1.0 + drag_k * muzzle_velocity * t)
	return direction * speed + gravity_vector * t


## Speed magnitude at time `t`. This is what the delivered-energy factor uses.
func get_speed_at_time(t: float) -> float:
	return get_velocity_at_time(t).length()


## Fraction of launch kinetic energy retained at time `t`, clamped to [0, 1].
##
## Drag only ever removes energy, so a modelled round cannot arrive with more
## than it left with. The clamp is a guard that only binds in the degenerate
## drag-free case, where the vertical drop term would otherwise make the ratio
## exceed 1 by a few parts per million. It is not a damage floor: a value of
## 0.0 is a legitimate outcome and is NOT raised.
func get_energy_factor_at_time(t: float) -> float:
	if muzzle_velocity <= UNMODELLED:
		return 1.0
	var ratio: float = get_speed_at_time(t) / muzzle_velocity
	if not is_finite(ratio):
		return 0.0
	return clampf(ratio * ratio, 0.0, 1.0)


## Vertical drop below the launch line at time `t`, in metres.
##
## With the default gravity vector this is positive downward, so a positive
## return means the round has fallen. `gravity_vector` is honoured, so a
## zero-gravity trajectory reports 0.0 rather than a hard-coded value.
func get_drop_at_time(t: float) -> float:
	if t <= 0.0:
		return 0.0
	return -0.5 * gravity_vector.y * t * t
