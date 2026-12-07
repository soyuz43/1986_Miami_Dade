class_name LiveShotResult
extends RefCounted

var hit_success: bool = false
var blocked: bool = false
var target_actor: Actor = null
var hit_location: String = "TORSO"
var damage: float = 0.0
var penetration_remaining: float = 0.0
var reason: String = ""
var impact_position: Vector3 = Vector3.ZERO
var barrier_material: String = ""

## --- Time-of-flight projectile results -------------------------------------
##
## `flight_time` is the projectile's time of flight from the muzzle to the
## point where its trajectory was resolved. It is a PROPERTY OF THE RESULT, not
## a scheduling device: the simulation applies an impact synchronously at fire
## time and the tracer uses `flight_time` to pace the visual. See
## docs/KNOWN_FIDELITY_GAPS.md.
var flight_time: float = 0.0
## Speed at the resolved impact point, m/s. 0.0 when the round expired.
var impact_speed: float = 0.0
## Fraction of launch kinetic energy retained at impact, in [0, 1].
var energy_factor: float = 1.0
## True when the projectile ran out of range or flight time without striking
## anything. This is a MISS and is reported separately from a hit.
var expired: bool = false
## Number of raycasts this resolution consumed. Reported for the measured
## cost per shot; not used by any gameplay path.
var raycast_count: int = 0
## Name of the collision SHAPE the round struck, when one can be identified.
## Lets a guard assert which band it hit instead of inferring it from damage.
var impact_shape_name: String = ""
## Name of the last BARRIER shape the round struck before reaching an actor or
## stopping. Kept separate from `impact_shape_name`, which always describes the
## surface the round finally landed on, so a penetrated barrier's identity is
## not lost when the round continues to an actor.
var barrier_shape_name: String = ""
## Name of the collision body the round struck, when one can be identified.
var impact_collider_name: String = ""
