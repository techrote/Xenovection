extends SceneTree
## Worst permitted authored initial history must use the same bounded replay
## scheduler as later events. The fixture's synchronous authored reconstruction
## is an independent oracle; it is not the interactive replay entry point.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
var checks := 0
var failures: Array[String] = []
var receipts: Array = []


func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		print("FAIL ", label)


func make():
	var target = Runtime.new()
	root.add_child(target)
	target.configure(Timeline.recipe_for("estuary_succession"))
	return target


func make_recording(gestures: Array) -> Dictionary:
	var reference = make()
	# This fixture represents an already-authored history. Public record/reset
	# reconstructs it using the ordinary authored semantics before actual ticks.
	reference.gestures = gestures.duplicate(true)
	check(reference.begin_timeline(), "Independent large authored fixture begins recording")
	var controls = Bus.new()
	reference.register_targets(controls)
	reference.step({}, controls)
	controls.set_base("phenomena.flow", 1.2)
	reference.step({}, controls)
	check(reference.stop_timeline(), "Independent fixture records final causal digests")
	var result := {"tape": reference.timeline_data.duplicate(true),
		"authored": reference.authored_snapshot(), "digest": reference.timeline_digest(),
		"component_operations": reference.living.authored_operations.duplicate(true)}
	reference.free()
	return result


func work_count(target) -> int:
	return target.timeline_initial_cursor + target.timeline_cursor


func replay_one(target, timings: Array) -> bool:
	var initial_before: int = target.timeline_initial_cursor
	var event_before: int = target.timeline_cursor
	var before := work_count(target)
	var started := Time.get_ticks_usec()
	var finished: bool = target.present_timeline()
	var elapsed := Time.get_ticks_usec() - started
	var work := work_count(target) - before
	check((work > 0 or finished) and work <= Runtime.TIMELINE_BATCH_MAX, "One replay call applies at most four combined initial samples and events")
	if target.timeline_initial_cursor < target.timeline_initial_total:
		check(target.timeline_cursor == 0 and event_before == 0, "Recorded events cannot overtake unfinished initial samples")
	timings.append({"usec": elapsed, "work": work,
		"initial_samples": target.timeline_initial_cursor - initial_before,
		"recorded_events": target.timeline_cursor - event_before})
	return finished


func _run() -> void:
	var gestures: Array = []
	for stroke in range(64):
		var points: Array = []
		for sample in range(32):
			points.append([float(sample) * 0.2 - 3.0, float(stroke % 16) * 0.3 - 2.3, 0.0])
		gestures.append({"tool": "disturb", "point": points[0], "points": points, "strength": 0.7})
	var fixture := make_recording(gestures)
	var target = make()
	check(target.import_prepared_timeline(fixture.tape), "Full 64-stroke, 2,048-sample initial history validates")
	var started := Time.get_ticks_usec()
	check(target.replay_timeline(), "Worst-case initial history starts replay")
	var setup_usec := Time.get_ticks_usec() - started
	check(target.timeline_replaying and target.timeline_initial_cursor == 0 and target.timeline_initial_total == 2048 and target.timeline_cursor == 0,
		"Replay entry schedules all initial samples and applies none synchronously")
	check(target.living.disturbance_count == 0 and target.field.impulses.is_empty() and target.optics.disturbances.is_empty(),
		"Zero synchronous initial work is confirmed by actual domain histories")
	var partial_timings: Array = []
	for index in range(7): replay_one(target, partial_timings)
	var partial_samples: int = target.timeline_initial_cursor
	var partial_digest: Array = target.timeline_digest()
	check(partial_samples > 0 and partial_samples < 2048 and target.timeline_cursor == 0, "Initial reconstruction is interruptible before recorded events")
	check(target.cancel_timeline() and target.timeline_result == "cancelled", "Cancel works during initial history reconstruction")
	check(target.authored_point_count() == partial_samples and target.timeline_digest() == partial_digest,
		"Cancel retains exactly the accepted authored prefix and corresponding actual state")
	check(target.timeline_data.digest == fixture.tape.digest, "Cancelled setup preserves the complete original take")
	check(target.replay_timeline() and target.timeline_initial_cursor == 0 and target.timeline_cursor == 0,
		"A cancelled initial reconstruction restarts from its recorded beginning")
	var timings: Array = []
	var calls := 0
	while target.timeline_replaying and calls < 2052:
		replay_one(target, timings)
		calls += 1
	check(not target.timeline_replaying and target.timeline_result == "match" and target.timeline_digest() == fixture.digest,
		"Incremental worst-case reconstruction and later events reproduce the independent full state")
	check(target.timeline_initial_cursor == 2048 and target.timeline_cursor == 2 and target.authored_snapshot() == fixture.authored,
		"All initial stroke identities and both later ticks are accounted")
	check(target.living.authored_operations == fixture.component_operations,
		"Stroke reconstruction preserves component history ownership")
	var max_work := 0
	var max_usec := 0
	var sum_work := 0
	for entry in timings:
		max_work = maxi(max_work, int(entry.work))
		max_usec = maxi(max_usec, int(entry.usec))
		sum_work += int(entry.work)
	check(sum_work == 2050 and max_work <= Runtime.TIMELINE_BATCH_MAX, "No skipped, duplicated or oversized replay work units")
	receipts.append({"case": "maximum-initial-history", "initial_samples": 2048, "recorded_events": 2,
		"entry_usec": setup_usec, "replay_calls": calls, "max_work_per_call": max_work,
		"max_call_usec": max_usec, "cancelled_at_initial_sample": partial_samples,
		"scope": "CPU time is observed; one sample is indivisible and a hard wall-time guarantee is not claimed"})
	target.free()
	_mixed_semantics()
	print("PHENOMENA_TIMELINE_SETUP_RESULT ", JSON.stringify({"schema": "xenovection.timeline-setup.v1",
		"checks": checks, "failures": failures, "receipts": receipts}))
	quit(0 if failures.is_empty() else 1)


func _mixed_semantics() -> void:
	var gestures := [
		{"tool": "disturb", "point": [1.0, 0.5, 0.0], "strength": 0.6},
		{"tool": "disturb", "point": [-2.0, 1.0, 0.0], "points": [[-2.0, 1.0, 0.0], [-1.0, 1.0, 0.0]], "strength": 0.7},
		{"tool": "plant", "point": [0.7, -0.8, 0.0], "strength": 0.4},
		{"tool": "carve", "point": [-0.5, -0.5, 0.0], "points": [[-0.5, -0.5, 0.0], [0.0, -0.5, 0.0]], "strength": 0.5}]
	var fixture := make_recording(gestures)
	var target = make()
	check(target.import_prepared_timeline(fixture.tape) and target.replay_timeline(), "Mixed legacy gestures and multi-point initial strokes load")
	var timings: Array = []
	var calls := 0
	while target.timeline_replaying and calls < 16:
		replay_one(target, timings)
		calls += 1
	check(target.timeline_result == "match" and target.timeline_digest() == fixture.digest
		and target.living.authored_operations == fixture.component_operations,
		"Incremental setup preserves distinct legacy and hosted-stroke semantics")
	target.free()
