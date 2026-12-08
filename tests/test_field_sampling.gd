extends SceneTree
## Differential witness against the exact pre-cache equations at 2797cd50.
## The reference retains arithmetic and Vector precision; no tolerance can hide
## changed transport, pressure, or resulting deposition histories.
const Fields = preload("res://phenomena/field_dynamics.gd")
const Optical = preload("res://phenomena/optical_environment.gd")
var checks := 0
var failures: Array[String] = []

class ReferenceField extends "res://phenomena/field_dynamics.gd":
	func vortex_center(index: int) -> Vector3:
		var angle := float(index) * PI * 0.5 + elapsed * 0.13 + _seed_phase() * 0.12
		var separation := 2.15 + 1.05 * sin(elapsed * 0.19 + _seed_phase())
		return Vector3(cos(angle) * separation, sin(angle) * separation * 0.69,
			0.65 * sin(angle * 2.0 + elapsed * 0.11))

	func sample_field(point: Vector3) -> Vector3:
		if not point.is_finite(): return Vector3.ZERO
		var p := point.clamp(-LIMIT * 2.0, LIMIT * 2.0)
		var result := Vector3.ZERO
		var strength := 0.25 + float(parameters.flow) * 0.95
		var phase := _seed_phase()
		if kind == 0:
			for i in range(4):
				var q := p - vortex_center(i)
				var polarity := 1.0 if i % 2 == 0 else -1.0
				var core := 0.38 + q.length_squared() * 0.24
				result += Vector3(-q.y, q.x, 0.18 * sin(q.z + elapsed * 0.3)) * polarity / core
			result += -p * 0.035
		elif kind == 1:
			var front := 1.1 * sin(p.x * 0.38 - elapsed * 0.23 + phase)
			result = Vector3(1.15 + 0.25 * sin(p.y * 1.4),
				0.42 * cos(p.x * 0.38 - elapsed * 0.23 + phase) - (p.y - front) * 0.19,
				0.32 * cos(p.x * 0.55 + elapsed * 0.15) - p.z * 0.13)
		elif kind == 2:
			var gradient := Vector2(_base_pressure(p + Vector3(0.04,0,0)) - _base_pressure(p - Vector3(0.04,0,0)),
				_base_pressure(p + Vector3(0,0.04,0)) - _base_pressure(p - Vector3(0,0.04,0))) / 0.08
			result = Vector3(-gradient.y, gradient.x, (sample_pressure(p) - p.z) * 0.3)
		else:
			var chaos := float(parameters.chaos)
			var defect := Vector2((1.2+chaos*1.6) * sin(elapsed*(0.1+chaos*0.12)+phase),
				(0.7+chaos*0.8) * cos(elapsed*(0.08+chaos*0.08)))
			var a := Vector2(p.x,p.y) - defect
			var b := Vector2(p.x,p.y) + defect
			var turn := Vector2(-a.y,a.x) / (0.4+a.length_squared()) - Vector2(-b.y,b.x) / (0.4+b.length_squared())
			result = Vector3(turn.x, turn.y, (0.25+chaos*0.4) * sin(p.x*(0.65+chaos*0.8)+p.y*(0.15+chaos*0.35)-elapsed*0.4))
		for impulse in impulses:
			var q: Vector3 = p - Vector3(impulse.position)
			var falloff := exp(-q.length_squared() * 0.18) * float(impulse.amplitude)
			result += Vector3(-q.y, q.x, sin(q.length() * 2.0 - float(impulse.age) * 2.6)) * falloff * 0.35
		result *= strength
		return result.limit_length(4.0)

	func _base_pressure(point: Vector3) -> float:
		var phase := _seed_phase()
		var pressure := 0.0
		for i in range(3):
			var a := float(i) * TAU / 3.0 + elapsed * (0.13 + float(i) * 0.025) + phase
			var center := Vector2(cos(a) * 3.3, sin(a) * 2.1)
			var radius := Vector2(point.x,point.y).distance_to(center)
			pressure += cos(radius * (1.15 + float(parameters.tension) * 1.8) - elapsed * 0.62 + float(i)) * exp(-radius * 0.2) * 0.43
		return pressure * (0.35 + float(parameters.storm) * 1.4)

	func sample_pressure(point: Vector3) -> float:
		if not point.is_finite(): return 0.0
		var p := point.clamp(-LIMIT * 2.0, LIMIT * 2.0)
		var pressure := _base_pressure(p)
		for impulse in impulses:
			var radius := Vector2(p.x,p.y).distance_to(Vector2(impulse.position.x,impulse.position.y))
			var wave_radius := float(impulse.age) * 0.95
			var envelope := exp(-pow((radius - wave_radius) * 0.85, 2.0))
			pressure += float(impulse.amplitude) * envelope * cos(radius * 2.6 - float(impulse.age) * 2.6)
		return clampf(pressure, -3.0, 3.0)

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)

func _run() -> void:
	var candidate := Fields.new()
	var reference := ReferenceField.new()
	root.add_child(candidate)
	root.add_child(reference)
	var random := RandomNumberGenerator.new()
	random.seed = 1729
	var points := PackedVector3Array([Vector3.ZERO, Fields.LIMIT, -Fields.LIMIT,
		Vector3(1.0e12, -1.0e12, 1.0e12), Vector3(NAN, 0.0, 0.0), Vector3(INF, 0.0, 0.0)])
	for i in range(192):
		points.append(Vector3(random.randf_range(-20.0, 20.0), random.randf_range(-14.0, 14.0), random.randf_range(-12.0, 12.0)))
	var compared := 0
	var differences := 0
	for family in range(4):
		for seed_value in [0, 1729, 2147483647]:
			var config := {"kind": family, "seed": seed_value, "tier": 0, "line_count": 32}
			candidate.configure(config)
			reference.configure(config)
			for tick in range(8):
				var parameters := {"flow": float(tick) * 0.28, "storm": float(tick % 3) * 0.5,
					"tension": float(tick % 4) / 3.0, "chaos": float(tick % 2), "decay": 0.35, "memory": 0.8}
				candidate.advance(0.0 if tick % 2 else 0.13, parameters)
				reference.advance(0.0 if tick % 2 else 0.13, parameters)
				var position := Vector3(float(tick) - 3.0, float(tick % 3) - 1.0, 0.25)
				candidate.disturb(position, -1.7 if tick % 2 else 1.2)
				reference.disturb(position, -1.7 if tick % 2 else 1.2)
				for point in points:
					var actual_velocity: Vector3 = candidate.sample_field(point)
					var expected_velocity: Vector3 = reference.sample_field(point)
					var actual_pressure: float = candidate.sample_pressure(point)
					var expected_pressure: float = reference.sample_pressure(point)
					compared += 1
					if actual_velocity != expected_velocity or actual_pressure != expected_pressure:
						differences += 1
				check(candidate.state_digest() == reference.state_digest(), "Field recipe %d seed %d boundary %d retains original numerical state" % [family, seed_value, tick])
	check(differences == 0, "%d pressure/velocity pairs are exactly equal to the original equations" % compared)
	var builds: int = candidate.sample_cache_builds
	for point in points:
		candidate.sample_field(point)
		candidate.sample_pressure(point)
	check(candidate.sample_cache_builds == builds, "Repeated frozen-clock coupling sweeps reuse seven centers")
	candidate.elapsed += 0.125
	reference.elapsed += 0.125
	check(candidate.sample_field(Vector3.ONE) == reference.sample_field(Vector3.ONE) and candidate.sample_cache_builds == builds + 1,
		"Direct restored clock invalidates the cache before sampling")
	candidate.seed_value = 7
	reference.seed_value = 7
	check(candidate.sample_pressure(Vector3.ONE) == reference.sample_pressure(Vector3.ONE) and candidate.sample_cache_builds == builds + 2,
		"Direct restored seed invalidates the cache before sampling")
	candidate.configure({"kind": 2, "seed": 845, "line_count": 32})
	reference.configure({"kind": 2, "seed": 845, "line_count": 32})
	var actual_optical := Optical.new()
	var expected_optical := Optical.new()
	root.add_child(actual_optical)
	root.add_child(expected_optical)
	actual_optical.configure({"seed": 845})
	expected_optical.configure({"seed": 845})
	for tick in range(120):
		if tick % 17 == 0:
			var position := Vector3(float(tick % 7) - 3.0, 1.0, 0.0)
			candidate.disturb(position, 0.8)
			reference.disturb(position, 0.8)
		var parameters := {"flow": 0.4 + float(tick % 8) * 0.1, "coupling": 0.8, "tension": 0.65}
		candidate.advance(1.0 / 30.0, parameters)
		reference.advance(1.0 / 30.0, parameters)
		actual_optical.advance(1.0 / 30.0, parameters, candidate, {"deposition": 0.2})
		expected_optical.advance(1.0 / 30.0, parameters, reference, {"deposition": 0.2})
	check(actual_optical.state_digest() == expected_optical.state_digest(), "Four-second coupled pressure/deposition trajectory remains byte-identical")
	var benchmarks: Array = []
	if OS.get_cmdline_user_args().has("--benchmark"):
		for family in range(4):
			candidate.configure({"kind": family, "seed": 1729, "line_count": 32})
			reference.configure({"kind": family, "seed": 1729, "line_count": 32})
			candidate.advance(0.1)
			reference.advance(0.1)
			var times: Array = [[], []]
			for trial in range(7):
				# Alternate order within the same process to limit warm-cache/order bias.
				for position in range(2):
					var implementation := (trial + position) % 2
					var field = candidate if implementation == 1 else reference
					var start := Time.get_ticks_usec()
					for repeat in range(16):
						for point in points:
							field.sample_field(point)
							field.sample_pressure(point)
					times[implementation].append(Time.get_ticks_usec() - start)
			for values in times: values.sort()
			benchmarks.append({"kind": family, "reference_median_usec": times[0][3], "cached_median_usec": times[1][3],
				"ratio": float(times[0][3]) / maxf(float(times[1][3]), 1.0), "pairs_per_trial": points.size() * 16,
				"reference_trials_usec": times[0], "cached_trials_usec": times[1]})
	actual_optical.free()
	expected_optical.free()
	candidate.free()
	reference.free()
	print("PHENOMENA_FIELD_CACHE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "paired_samples": compared,
		"exact_differences": differences, "reference_commit": "2797cd50aedac390d70367c62e477795d587cc51", "benchmarks": benchmarks}))
	quit(0 if failures.is_empty() else 1)
