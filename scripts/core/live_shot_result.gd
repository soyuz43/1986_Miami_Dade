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
