class_name CrashPath
extends RefCounted

const SAMPLE_SPACING: float = 0.05

var _slip_offsets: PackedFloat32Array = PackedFloat32Array()
var _slip_distances: PackedFloat32Array = PackedFloat32Array()

var _final_heading_degrees: float = NAN
var _final_heading_offset: float = 0.0
var _final_heading_target: float = 0.0
var _final_heading_from: float = 0.0
var _final_heading_start: float = 0.0
var _final_heading_end: float = 0.0

var _points: PackedVector3Array = PackedVector3Array()
var _distances: PackedFloat32Array = PackedFloat32Array()
var _total_length: float = 0.0

func _init(control_points: Array[Vector3], slip_offsets: Dictionary = {}, final_heading_degrees: float = NAN, final_heading_ramp_from: int = -1) -> void:
	if control_points.size() < 2:
		push_error("CrashPath needs at least two control points.")
		return
	_resample(control_points)
	_build_slip_offsets(control_points, slip_offsets)
	_build_final_heading(control_points, final_heading_degrees, final_heading_ramp_from)

func get_length() -> float: return _total_length
func is_valid() -> bool: return _points.size() >= 2 and _total_length > 0.0

func sample_position(distance: float) -> Vector3:
	if _points.size() < 2: return Vector3.ZERO
	var clamped: float = clampf(distance, 0.0, _total_length)
	var index: int = _find_index(clamped)
	var span: float = _distances[index + 1] - _distances[index]
	if span <= 0.00001: return _points[index]
	var local_t: float = (clamped - _distances[index]) / span
	return _points[index].lerp(_points[index + 1], local_t)

func sample_tangent(distance: float) -> Vector3:
	if _points.size() < 2: return Vector3.FORWARD
	var clamped: float = clampf(distance, 0.0, _total_length)
	var start_distance: float = maxf(0.0, clamped - SAMPLE_SPACING * 3.0)
	var end_distance: float = minf(_total_length, clamped + SAMPLE_SPACING * 3.0)
	var tangent: Vector3 = sample_position(end_distance) - sample_position(start_distance)
	return tangent.normalized() if tangent.length_squared() > 0.000001 else Vector3.FORWARD

func sample_yaw(distance: float) -> float:
	var tangent: Vector3 = sample_tangent(distance)
	var base_yaw: float = atan2(-tangent.x, -tangent.z)
	return base_yaw + deg_to_rad(_sample_slip_offset(distance)) + _sample_final_heading_offset(distance)

func sample_yaw_degrees(distance: float) -> float: return rad_to_deg(wrapf(sample_yaw(distance), -PI, PI))
func sample_slip_degrees(distance: float) -> float: return _sample_slip_offset(distance)

func _sample_slip_offset(distance: float) -> float:
	if _slip_offsets.is_empty(): return 0.0
	if distance <= _slip_distances[0]: return _slip_offsets[0]
	for index: int in range(_slip_distances.size() - 1):
		var start: float = _slip_distances[index]
		var end: float = _slip_distances[index + 1]
		if distance <= end:
			var span: float = end - start
			if span <= 0.00001: return _slip_offsets[index + 1]
			return lerpf(_slip_offsets[index], _slip_offsets[index + 1], (distance - start) / span)
	return _slip_offsets[_slip_distances.size() - 1]

func _resample(control_points: Array[Vector3]) -> void:
	var raw_distances: PackedFloat32Array = PackedFloat32Array()
	var raw_points: PackedVector3Array = PackedVector3Array()
	raw_points.append(control_points[0])
	raw_distances.append(0.0)
	var running: float = 0.0
	for index: int in range(control_points.size() - 1):
		running += (control_points[index + 1] - control_points[index]).length()
		raw_points.append(control_points[index + 1])
		raw_distances.append(running)

	if running <= 0.0: return

	_points.append(raw_points[0])
	_distances.append(0.0)

	var raw_index: int = 0
	var travelled: float = 0.0
	while travelled < running:
		travelled += SAMPLE_SPACING
		if travelled >= running: break
		while raw_index < raw_distances.size() - 2 and raw_distances[raw_index + 1] < travelled:
			raw_index += 1
		var segment_start: float = raw_distances[raw_index]
		var segment_end: float = raw_distances[raw_index + 1]
		var span: float = segment_end - segment_start
		var local_t: float = 0.0
		if span > 0.00001: local_t = (travelled - segment_start) / span

		_points.append(raw_points[raw_index].lerp(raw_points[raw_index + 1], local_t))
		_distances.append(travelled)

	_points.append(raw_points[raw_points.size() - 1])
	_distances.append(running)
	_total_length = running

func _build_slip_offsets(control_points: Array[Vector3], offsets: Dictionary) -> void:
	if offsets.is_empty(): return
	var control_distances: PackedFloat32Array = PackedFloat32Array()
	var running: float = 0.0
	control_distances.append(0.0)
	for index: int in range(control_points.size() - 1):
		running += (control_points[index + 1] - control_points[index]).length()
		control_distances.append(running)

	var sorted_keys: Array = offsets.keys()
	sorted_keys.sort()
	for key: Variant in sorted_keys:
		var control_index: int = int(key)
		if control_index < 0 or control_index >= control_distances.size(): continue
		var distance: float = control_distances[control_index]
		if _slip_distances.size() > 0 and absf(_slip_distances[_slip_distances.size() - 1] - distance) < 0.0001:
			_slip_offsets[_slip_offsets.size() - 1] = float(offsets[key])
			continue
		_slip_distances.append(distance)
		_slip_offsets.append(float(offsets[key]))

func _build_final_heading(control_points: Array[Vector3], final_heading_degrees: float, ramp_from: int) -> void:
	if is_nan(final_heading_degrees): return
	_final_heading_degrees = final_heading_degrees
	var last_moving: int = control_points.size() - 1
	while last_moving > 0 and (control_points[last_moving] - control_points[last_moving - 1]).length() < 0.0001:
		last_moving -= 1
	if last_moving <= 0: return
	var ramp_start_index: int = last_moving - 1
	if ramp_from >= 1 and ramp_from < last_moving: ramp_start_index = ramp_from
	var approach: Vector3 = control_points[last_moving] - control_points[last_moving - 1]
	if approach.length() < 0.0001: return
	approach = approach.normalized()
	var tangent_yaw: float = atan2(-approach.x, -approach.z)
	var bearing_radians: float = deg_to_rad(final_heading_degrees)
	var desired_yaw: float = atan2(-sin(bearing_radians), cos(bearing_radians))
	var offset: float = wrapf(desired_yaw - tangent_yaw, -PI, PI)
	_final_heading_offset = rad_to_deg(offset)
	_final_heading_target = offset
	var running: float = 0.0
	for index: int in range(ramp_start_index): running += (control_points[index + 1] - control_points[index]).length()
	_final_heading_start = running
	_final_heading_from = 0.0
	_final_heading_end = _total_length

func _sample_final_heading_offset(distance: float) -> float:
	if is_nan(_final_heading_degrees) or _total_length <= 0.0: return 0.0
	if distance <= _final_heading_start: return 0.0
	var span: float = _final_heading_end - _final_heading_start
	if span <= 0.00001: return 0.0
	var local_t: float = clampf((distance - _final_heading_start) / span, 0.0, 1.0)
	return lerpf(_final_heading_from, _final_heading_target, local_t)

func _find_index(distance: float) -> int:
	var low: int = 0
	var high: int = _distances.size() - 2
	while low < high:
		var mid: int = (low + high + 1) / 2
		if _distances[mid] <= distance: low = mid
		else: high = mid - 1
	return low
