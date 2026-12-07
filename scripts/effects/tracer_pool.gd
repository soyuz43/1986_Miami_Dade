class_name TracerPool
extends Node3D

## Fixed-capacity pool of tracer visuals for time-of-flight projectiles.
##
## A tracer is a PRESENTATION-ONLY object. It carries no collider at all, so it
## can never block a raycast, and it holds no simulation state. Every node the
## pool will ever own is created in `_ready()`; nothing is instantiated or
## freed while shots are fired, so firing N shots cannot grow the scene tree.
##
## A tracer's visual position is driven by the shot's own analytical
## trajectory, so the visual follows the same curve the resolver used to find
## the impact. When the flight time elapses the tracer is returned to the pool.
##
## When the pool is exhausted the shot simply does not get a tracer. Dropping
## a visual is always preferable to allocating one, because the visual has no
## effect on the simulation and allocation is what this class exists to avoid.

## Tracers created up front. Sized to cover a burst of simultaneous rounds; the
## incident's fire is sequential, so 32 is generous.
const POOL_CAPACITY: int = 32

## Visible length of a tracer streak, metres.
const TRACER_LENGTH: float = 0.9

var _available: Array[MeshInstance3D] = []
var _active: Array[Dictionary] = []
var _total_acquired: int = 0
var _total_dropped: int = 0


func _ready() -> void:
	for index: int in range(POOL_CAPACITY):
		var tracer: MeshInstance3D = _build_tracer(index)
		add_child(tracer)
		_available.append(tracer)


func _build_tracer(index: int) -> MeshInstance3D:
	var tracer: MeshInstance3D = MeshInstance3D.new()
	tracer.name = "Tracer%02d" % index
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.025, 0.025, TRACER_LENGTH)
	tracer.mesh = box
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.82, 0.45)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.74, 0.30)
	material.emission_energy_multiplier = 2.4
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer.material_override = material
	tracer.visible = false
	return tracer


## Starts a tracer for `trajectory`, flying until `flight_time` elapses.
##
## Returns true when a tracer was allocated, false when the pool was exhausted
## and the visual was dropped.
func launch(trajectory: ProjectileTrajectory, flight_time: float) -> bool:
	if trajectory == null or _available.is_empty():
		_total_dropped += 1
		return false
	var tracer: MeshInstance3D = _available.pop_back()
	_total_acquired += 1
	tracer.visible = true
	tracer.global_position = trajectory.get_position_at_time(0.0)
	_active.append({
		"node": tracer,
		"trajectory": trajectory,
		"elapsed": 0.0,
		"flight_time": maxf(flight_time, 0.0),
	})
	return true


## Advances every active tracer and returns the ones whose flight completed.
func _process(delta: float) -> void:
	var index: int = _active.size() - 1
	while index >= 0:
		var entry: Dictionary = _active[index]
		var elapsed: float = float(entry["elapsed"]) + delta
		var flight_time: float = float(entry["flight_time"])
		if elapsed >= flight_time:
			_release(entry)
			_active.remove_at(index)
		else:
			entry["elapsed"] = elapsed
			var trajectory: ProjectileTrajectory = entry["trajectory"]
			var node: MeshInstance3D = entry["node"]
			node.global_position = trajectory.get_position_at_time(elapsed)
			_orient(node, trajectory, elapsed)
			_active[index] = entry
		index -= 1


func _orient(node: MeshInstance3D, trajectory: ProjectileTrajectory, t: float) -> void:
	var velocity: Vector3 = trajectory.get_velocity_at_time(t)
	if velocity.length_squared() <= 0.000001:
		return
	var forward: Vector3 = velocity.normalized()
	var up: Vector3 = Vector3.UP
	if absf(forward.dot(up)) > 0.999:
		up = Vector3.RIGHT
	node.look_at(node.global_position + forward, up)


func _release(entry: Dictionary) -> void:
	var node: MeshInstance3D = entry["node"]
	node.visible = false
	_available.append(node)


## Immediately returns every active tracer to the pool.
func release_all() -> void:
	for entry: Dictionary in _active:
		_release(entry)
	_active.clear()


func get_active_count() -> int:
	return _active.size()


func get_available_count() -> int:
	return _available.size()


func get_total_acquired() -> int:
	return _total_acquired


func get_total_dropped() -> int:
	return _total_dropped


## Total tracer nodes this pool owns. Constant for the pool's lifetime; the
## pooling assertion compares this against the scene tree node count.
func get_pool_size() -> int:
	return _available.size() + _active.size()
