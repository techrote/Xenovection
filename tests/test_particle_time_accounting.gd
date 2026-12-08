extends SceneTree
## Frozen first-candidate Region is the trajectory oracle. Seconds accounting
## must describe admission and bounded catch-up without changing physical work.
const Region = preload("res://matter/region.gd")
const Reference = preload("reference_matter_region.gd")
const Laboratory = preload("res://matter/laboratory.gd")
const Field = preload("res://matter/field_model.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []
var region
var reference
var parameters: Dictionary = {}
var clocks := {"filament": 0.0, "sky": 0.0, "normal": 0.0, "displacement": 0.0, "palette": 0.0}


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func physical(subject) -> PackedByteArray:
	# Exact real_t position bytes plus binary64 clocks/remainder and counters.
	return var_to_bytes([subject.positions.to_byte_array(), subject.particle_time,
		subject.accumulator, subject.fixed_steps, subject.dropped_steps])


func advance_pair(delta: float, label: String, advancing: bool = true, shown: bool = true) -> void:
	region.update(parameters, clocks, delta, advancing, shown)
	reference.update(parameters, clocks, delta, advancing, shown)
	check(physical(region) == physical(reference), "Frozen reference physical bytes: " + label)


func ledger() -> Dictionary:
	return region.metrics().get("particle_time_accounting", {})


func near(value: Variant, expected: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and absf(float(value) - expected) < 1.0e-9


func account(label: String, requested: float, admitted: float, rejected: float) -> void:
	var state: Dictionary = ledger()
	var simulated: float = float(region.fixed_steps) * Field.FIXED_STEP
	var catchup: float = admitted - simulated - region.accumulator
	check(near(state.get("requested_seconds"), requested), "Requested positive domain time is complete: " + label)
	check(near(state.get("admitted_seconds"), admitted), "Admitted time retains the existing cap: " + label)
	check(near(state.get("admission_rejected_seconds"), rejected), "Rejected admission retains fractional seconds: " + label)
	check(near(state.get("catchup_discarded_seconds"), catchup), "Catch-up ledger measures actual discarded accumulator time: " + label)
	check(near(state.get("discarded_seconds"), rejected + catchup), "Total loss includes admission and catch-up: " + label)
	check(near(state.get("simulated_seconds"), simulated) and near(state.get("pending_seconds"), region.accumulator),
		"Simulated and pending time match physical state: " + label)
	check(not str(state.get("scope", "")).is_empty(), "Ledger declares its domain-time scope: " + label)
	receipts.append({"case": label, "expected_requested_seconds": requested, "physical_steps": region.fixed_steps,
		"legacy_catchup_dropped_steps": region.dropped_steps, "accounting": state})


func reset_pair(seed: int = 73) -> void:
	region.reset_particles(seed)
	reference.reset_particles(seed)
	check(physical(region) == physical(reference), "Reset preserves exact seeded particle state")


func _run() -> void:
	region = Region.new()
	reference = Reference.new()
	root.add_child(region)
	root.add_child(reference)
	for key in Laboratory.SPECS: parameters[key] = Laboratory.SPECS[key][0]
	parameters.visible = 1.0
	parameters.particles = 1.0
	parameters.mode = 0.0
	parameters.count = 24.0
	region.rebuild(parameters)
	reference.rebuild(parameters)
	check(physical(region) == physical(reference), "Initial integrated geometry and particles share exact state")
	for scenario in [
		{"label": "ordinary 60Hz", "delta": 1.0 / 60.0, "frames": 120, "requested": 2.0, "admitted": 2.0, "rejected": 0.0},
		{"label": "8x at 60Hz", "delta": 8.0 / 60.0, "frames": 120, "requested": 16.0, "admitted": 16.0, "rejected": 0.0},
		{"label": "8x at 30Hz", "delta": 8.0 / 30.0, "frames": 120, "requested": 32.0, "admitted": 30.0, "rejected": 2.0},
		{"label": "8x one-second stalled frame", "delta": 8.0, "frames": 1, "requested": 8.0, "admitted": 0.25, "rejected": 7.75},
		{"label": "repeated fractional rejection", "delta": 0.255, "frames": 20, "requested": 5.1, "admitted": 5.0, "rejected": 0.1}
	]:
		reset_pair()
		for frame in range(scenario.frames):
			advance_pair(scenario.delta, "%s/%d" % [scenario.label, frame])
		account(scenario.label, scenario.requested, scenario.admitted, scenario.rejected)
	var before: PackedByteArray = physical(region)
	var before_ledger: Dictionary = ledger()
	for entry in [[0.0, "zero"], [-0.25, "negative"], [NAN, "NaN"], [INF, "infinity"], [-INF, "negative infinity"]]:
		advance_pair(entry[0], entry[1])
		check(physical(region) == before and ledger() == before_ledger, "Ineligible delta adds no simulated or discarded time: " + str(entry[1]))
	advance_pair(8.0, "paused", false)
	advance_pair(8.0, "hidden region", true, false)
	parameters.particles = 0.0
	advance_pair(8.0, "hidden particles")
	parameters.particles = 1.0
	check(physical(region) == before and ledger() == before_ledger, "Paused/hidden paths do not claim requested particle time")
	reset_pair(99)
	account("explicit reset", 0.0, 0.0, 0.0)
	advance_pair(0.255, "post-reset advance")
	region.rebuild(parameters)
	reference.rebuild(parameters)
	check(physical(region) == physical(reference), "Reintegration keeps reference trajectory reset semantics")
	account("reintegrated reset", 0.0, 0.0, 0.0)
	print("PARTICLE_TIME_ACCOUNTING_RESULT ", JSON.stringify({"checks": checks, "failures": failures,
		"reference_commit": "fffcda35b5495cba3eab0f45c1eca065a35fcce9", "receipts": receipts,
		"scope": "Exact CPU particle-state differential and supplied/admitted/discarded domain-seconds accounting; accelerated frame fixtures, no throughput or GPU claim."}))
	region.free()
	reference.free()
	quit(0 if failures.is_empty() else 1)
