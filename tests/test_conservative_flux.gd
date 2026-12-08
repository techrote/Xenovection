extends SceneTree
## Differential witness against the published 2797cd50 transport. The reference
## is deliberately frozen: exact arrays AND ledgers must agree after every step.
const Flux = preload("res://phenomena/conservative_flux.gd")
const Reference = preload("reference_conservative_flux.gd")
var failures: Array[String] = []
var checks := 0


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 432809
	var cached = Flux.new()
	var r := PackedFloat32Array()
	var s := PackedFloat32Array()
	var d := PackedFloat32Array()
	var winds := PackedVector2Array()
	r.resize(1024)
	s.resize(1024)
	d.resize(1024)
	winds.resize(64)
	var max_error := 0.0
	for case_index in range(256):
		for i in range(1024):
			r[i] = rng.randf() if case_index % 4 else float(rng.randi_range(0, 1))
			s[i] = rng.randf() if case_index % 5 else float(rng.randi_range(0, 1))
			d[i] = rng.randf()
		for i in range(64):
			winds[i] = Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0))
		if case_index % 17 == 0: winds.fill(Vector2.ZERO)
		if case_index % 19 == 0: winds[13] = Vector2(NAN, INF)
		var scale_value: float = [0.0, 0.00001, 0.1, 1.0, 20.0][case_index % 5]
		var feedback := case_index % 2 == 0
		var expected_r := r.duplicate()
		var expected_s := s.duplicate()
		var cached_r := r.duplicate()
		var cached_s := s.duplicate()
		for sweep in range(4):
			var expected: Dictionary = Reference.transport(expected_r, expected_s, d, winds, 32, scale_value, feedback)
			var actual: Dictionary = Flux.transport(r, s, d, winds, 32, scale_value, feedback)
			var reused: Dictionary = cached.transport_cached(cached_r, cached_s, d, winds, 32, scale_value, feedback)
			check(r == expected_r and s == expected_s and actual == expected,
				"Stateless exact reference: %d/%d" % [case_index, sweep])
			check(cached_r == expected_r and cached_s == expected_s and reused == expected,
				"Scene-owned scratch exact reference: %d/%d" % [case_index, sweep])
			max_error = maxf(max_error, maxf(float(actual.resource_error_abs), float(actual.signal_error_abs)))
		var valid := true
		for values in [r, s]:
			for v in values:
				valid = valid and is_finite(v) and v >= 0.0 and v <= 1.0
		check(valid, "Frozen-face transfer retains scalar bounds: %d" % case_index)
	# Reusing an owner after an invalid call must neither mutate inputs nor retain
	# deltas from the prior scene. Zero flow and malformed sizes are exact no-ops.
	var before_r := r.duplicate()
	var before_s := s.duplicate()
	for scale_value in [-1.0, NAN, INF, 0.0]:
		var rejected: Dictionary = cached.transport_cached(r, s, d, winds, 32, scale_value, true)
		check(r == before_r and s == before_s and rejected.resource_moved == 0.0, "Invalid/zero scale rejects without mutation")
	cached.transport_cached(r, s, d, winds, 31, 1.0, true)
	check(r == before_r and s == before_s, "Unsupported grid rejects without mutation")
	# Independent flow-direction and closed-boundary check, separate from fixture.
	r.fill(0.0)
	s.fill(0.0)
	d.fill(0.0)
	winds.fill(Vector2(-1.0, 0.0))
	r[16 * 32 + 16] = 1.0
	s[16 * 32 + 16] = 0.5
	cached.transport_cached(r, s, d, winds, 32, 100.0, false)
	check(r[16 * 32 + 15] > 0.0 and r[16 * 32 + 17] == 0.0, "Negative velocity moves both fields left")
	check(absf(Flux.total(r) - 1.0) < 0.000001 and absf(Flux.total(s) - 0.5) < 0.000001, "Interior pulse budget remains closed")
	# Alternating paired samples avoid crediting the optimization for warmed CPU
	# or a different trajectory. Timings are observations, not a portable gate.
	var times := {"reference_usec": [], "cached_usec": []}
	r.fill(0.46)
	s.fill(0.27)
	d.fill(0.25)
	winds.fill(Vector2(0.2, -0.1))
	for trial in range(24):
		for variant in ([0, 1] if trial % 2 == 0 else [1, 0]):
			var tr := r.duplicate()
			var ts := s.duplicate()
			var started := Time.get_ticks_usec()
			for sweep in range(10):
				if variant == 0: Reference.transport(tr, ts, d, winds, 32, 1.3, true)
				else: cached.transport_cached(tr, ts, d, winds, 32, 1.3, true)
			if trial > 1:
				times["reference_usec" if variant == 0 else "cached_usec"].append((Time.get_ticks_usec() - started) / 10.0)
	print("CONSERVATIVE_FLUX_RESULT ", JSON.stringify({"schema": "xenovection.flux.differential.v1",
		"reference_commit": "2797cd50aedac390d70367c62e477795d587cc51", "checks": checks,
		"failures": failures, "max_roundoff": max_error, "paired_sweep_timings": times}))
	quit(0 if failures.is_empty() else 1)
