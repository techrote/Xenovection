extends RefCounted
## Bounded donor/receiver finite-volume proxy for existing analytical winds.
## Each interior face is visited once with a frozen source state. No boundary
## flux, no resampling-created mass, no in-place order-dependent propagation.
## A face can use at most 20% of donor content AND receiver headroom; at most
## four faces touch a cell. Float32 writeback has an explicitly measured error.
const N := 32
const CELLS := N * N
## Topology is immutable and follows the original row-major, X-before-Y order.
## Reusing it cannot change accumulation order or the rounded wind average.
var _faces: Array[Vector4i] = _make_faces()
var _resource_delta := PackedFloat64Array()
var _signal_delta := PackedFloat64Array()


func _init() -> void:
	_resource_delta.resize(CELLS)
	_signal_delta.resize(CELLS)


static func _make_faces() -> Array[Vector4i]:
	var faces: Array[Vector4i] = []
	for y in range(N):
		for x in range(N):
			var i := y * N + x
			var wi := int(y / 4) * 8 + int(x / 4)
			if x + 1 < N:
				faces.append(Vector4i(i, i + 1, wi, int(y / 4) * 8 + int((x + 1) / 4)))
			if y + 1 < N:
				faces.append(Vector4i(i, i + N, wi, int((y + 1) / 4) * 8 + int(x / 4)))
	return faces


static func total(values: PackedFloat32Array) -> float:
	var sum := 0.0
	for value in values:
		sum += float(value)
	return sum


static func transport(resource: PackedFloat32Array, signal_values: PackedFloat32Array,
		deposit: PackedFloat32Array, winds: PackedVector2Array, n: int,
		scale_value: float, habitat_feedback: bool) -> Dictionary:
	# Stateless entry point for callers without a persistent numerical owner.
	var dr := PackedFloat64Array()
	var ds := PackedFloat64Array()
	dr.resize(CELLS)
	ds.resize(CELLS)
	return _transport(resource, signal_values, deposit, winds, n, scale_value, habitat_feedback, dr, ds, _make_faces())


func transport_cached(resource: PackedFloat32Array, signal_values: PackedFloat32Array,
		deposit: PackedFloat32Array, winds: PackedVector2Array, n: int,
		scale_value: float, habitat_feedback: bool) -> Dictionary:
	# Scratch belongs to this landscape, never to another scene or replay.
	_resource_delta.fill(0.0)
	_signal_delta.fill(0.0)
	return _transport(resource, signal_values, deposit, winds, n, scale_value,
		habitat_feedback, _resource_delta, _signal_delta, _faces)


static func _transport(resource: PackedFloat32Array, signal_values: PackedFloat32Array,
		deposit: PackedFloat32Array, winds: PackedVector2Array, n: int,
		scale_value: float, habitat_feedback: bool,
		dr: PackedFloat64Array, ds: PackedFloat64Array, faces: Array[Vector4i]) -> Dictionary:
	var report := {"resource_moved": 0.0, "signal_moved": 0.0,
		"resource_error_abs": 0.0, "signal_error_abs": 0.0}
	if n != 32 or resource.size() != n * n or signal_values.size() != n * n or deposit.size() != n * n or winds.size() != 64 or not is_finite(scale_value) or scale_value <= 0.0:
		return report
	var before_r := total(resource)
	var before_s := total(signal_values)
	var resource_moved := 0.0
	var signal_moved := 0.0
	for face: Vector4i in faces:
		var i := face.x
		var j := face.y
		var mean: Vector2 = (winds[face.z] + winds[face.w]) * 0.5
		var speed: float = mean.x if j == i + 1 else mean.y
		if not is_finite(speed) or speed == 0.0:
			continue
		var mobility := 1.0
		if habitat_feedback:
			mobility -= 0.75 * clampf((deposit[i] + deposit[j]) * 0.5, 0.0, 1.0)
		var f := clampf(absf(speed) * scale_value * mobility, 0.0, 0.20)
		var donor := i if speed > 0.0 else j
		var receiver := j if speed > 0.0 else i
		var mr := minf(resource[donor], 1.0 - resource[receiver]) * f
		var ms := minf(signal_values[donor], 1.0 - signal_values[receiver]) * f
		dr[donor] -= mr
		dr[receiver] += mr
		ds[donor] -= ms
		ds[receiver] += ms
		resource_moved += mr
		signal_moved += ms
	for i in range(n * n):
		resource[i] = clampf(float(resource[i]) + dr[i], 0.0, 1.0)
		signal_values[i] = clampf(float(signal_values[i]) + ds[i], 0.0, 1.0)
	report.resource_moved = resource_moved
	report.signal_moved = signal_moved
	report.resource_error_abs = absf(total(resource) - before_r)
	report.signal_error_abs = absf(total(signal_values) - before_s)
	return report
