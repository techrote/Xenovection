extends RefCounted
## Frozen differential reference from application 2797cd50aedac390d70367c62e477795d587cc51.
## Do not update this fixture when optimizing the production transport.
## Bounded donor/receiver finite-volume proxy for existing analytical winds.
## Each interior face is visited once with a frozen source state. No boundary
## flux, no resampling-created mass, no in-place order-dependent propagation.
## A face can use at most 20% of donor content AND receiver headroom; at most
## four faces touch a cell. Float32 writeback has an explicitly measured error.
static func total(values: PackedFloat32Array) -> float:
	var sum := 0.0
	for value in values:
		sum += float(value)
	return sum


static func transport(resource: PackedFloat32Array, signal_values: PackedFloat32Array,
		deposit: PackedFloat32Array, winds: PackedVector2Array, n: int,
		scale_value: float, habitat_feedback: bool) -> Dictionary:
	var report := {"resource_moved": 0.0, "signal_moved": 0.0,
		"resource_error_abs": 0.0, "signal_error_abs": 0.0}
	if n != 32 or resource.size() != n * n or signal_values.size() != n * n or deposit.size() != n * n or winds.size() != 64 or not is_finite(scale_value) or scale_value <= 0.0:
		return report
	var before_r := total(resource)
	var before_s := total(signal_values)
	var dr := PackedFloat64Array()
	var ds := PackedFloat64Array()
	dr.resize(n * n)
	ds.resize(n * n)
	for y in range(n):
		for x in range(n):
			var i := y * n + x
			var wi: Vector2 = winds[int(y / 4) * 8 + int(x / 4)]
			for axis in range(2):
				var nx := x + (1 if axis == 0 else 0)
				var ny := y + (1 if axis == 1 else 0)
				if nx >= n or ny >= n:
					continue
				var j := ny * n + nx
				var wj: Vector2 = winds[int(ny / 4) * 8 + int(nx / 4)]
				var mean: Vector2 = (wi + wj) * 0.5
				var speed: float = mean.x if axis == 0 else mean.y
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
				report.resource_moved += mr
				report.signal_moved += ms
	for i in range(n * n):
		resource[i] = clampf(float(resource[i]) + dr[i], 0.0, 1.0)
		signal_values[i] = clampf(float(signal_values[i]) + ds[i], 0.0, 1.0)
	report.resource_error_abs = absf(total(resource) - before_r)
	report.signal_error_abs = absf(total(signal_values) - before_s)
	return report
