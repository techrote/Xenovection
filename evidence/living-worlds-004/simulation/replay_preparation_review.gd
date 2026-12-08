extends SceneTree
## Independent mixed-owner review of retained-tape and file validation.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		print("FAIL ", label)

func retained(target) -> PackedByteArray:
	return var_to_bytes([target.timeline_digest(), target.authored_snapshot(), target.timeline_data,
		target.timeline_path, target.ticks, target.recipe])

func drain(target) -> int:
	var frames := 0
	var deadline := Time.get_ticks_msec() + 30000
	while target._timeline_import_job != null and Time.get_ticks_msec() < deadline:
		target._poll_timeline_import_job()
		if target._timeline_import_job != null:
			await process_frame
			frames += 1
	check(target._timeline_import_job == null, "Bounded worker joins before the review deadline")
	return frames

func _run() -> void:
	var tests := ProjectSettings.globalize_path("res://").path_join("../tests").simplify_path()
	var fixtures = load(tests.path_join("timeline_fixture_support.gd"))
	var recorded: Dictionary = fixtures.record_reference(root)
	check(recorded.ok, "Independent ownership review records a genuine local take")
	var base: Dictionary = recorded.data
	var recipe: Dictionary = Timeline.recipe_for(str(base.initial.recipe_id))
	var validated: Dictionary = Timeline.validate(base, recipe, Runtime.valid_snapshot)
	check(validated.ok, "Locally recorded review take passes the strict public validator")
	var path := "user://independent-mixed-preparation-review.json"
	check(Timeline.write(path, base).ok, "Cross-operation fixture writes its genuine take")
	var target = Runtime.new()
	root.add_child(target)
	target.set_process(false)
	var consumed := 0
	var cancelled := 0
	var reconfigured := 0
	var frames := 0
	for cycle in range(18):
		target.configure(recipe)
		check(target.import_prepared_timeline(base), "Retained take installs at the public boundary %d" % cycle)
		var before := retained(target)
		var operation := "replay" if cycle % 6 < 4 else "import"
		var started: bool = target.begin_timeline_replay_check() if operation == "replay" else target.begin_timeline_import(path)
		check(started and target.timeline_busy() and retained(target) == before,
			"Prepared operation retains current world, tape and recipe %d" % cycle)
		var job_ref: WeakRef = weakref(target._timeline_import_job)
		var thread_ref: WeakRef = weakref(target._timeline_import_job._thread)
		check(not target.begin_timeline_import(path) and not target.begin_timeline_replay_check()
			and job_ref.get_ref() == target._timeline_import_job,
			"Neither operation can create a second live owner %d" % cycle)
		check(Runtime.valid_snapshot(base.initial, str(base.initial.recipe_id)),
			"Main-thread cached schema validation remains valid during private worker validation %d" % cycle)
		match cycle % 6:
			1, 5:
				check(target.cancel_timeline_preparation() and not target.timeline_busy(),
					"Immediate cancellation releases ownership %d" % cycle)
				cancelled += 1
			3:
				var generation: int = target._configuration_generation
				target.configure(Timeline.recipe_for("vortex_lattice"))
				check(target._configuration_generation == generation + 1 and not target.timeline_busy(),
					"Scene replacement invalidates this preparation generation %d" % cycle)
				before = retained(target)
				reconfigured += 1
		frames += await drain(target)
		check(job_ref.get_ref() == null and thread_ref.get_ref() == null,
			"Joined job and Thread ownership release before result consumption %d" % cycle)
		if cycle % 6 in [0, 4]:
			check(target.timeline_busy() and not target._timeline_import_ready.is_empty(),
				"Completed validation remains private until main-thread consumption %d" % cycle)
			var result: Dictionary = target._take_timeline_import_result()
			check(result.ok and result.operation == operation and result.data == validated.data,
				"Exactly validated data and correct operation cross the joined boundary %d" % cycle)
			check(not target.timeline_busy() and target._take_timeline_import_result().is_empty(),
				"Mixed-operation result is consumed exactly once %d" % cycle)
			consumed += 1
		elif cycle % 6 == 2:
			check(target.cancel_timeline_preparation() and target._take_timeline_import_result().is_empty(),
				"Completed but unconsumed replay check is still cancellable %d" % cycle)
			cancelled += 1
		else:
			check(target._take_timeline_import_result().is_empty(), "Cancelled or replaced operation cannot publish a stale result %d" % cycle)
		check(retained(target) == before and not target.timeline_import_cleanup_pending(),
			"No automatic installation or retained cleanup ownership occurs %d" % cycle)
	check(consumed == 6 and cancelled == 9 and reconfigured == 3,
		"All bounded mixed-operation branches were exercised")
	receipts.append({"case": "mixed-owner-cycles", "cycles": 18, "consumed": consumed,
		"cancelled": cancelled, "reconfigured": reconfigured, "observed_frames": frames})
	await maximum_copy(target, fixtures, base, recipe)
	for detached in [false, true]:
		target.configure(recipe)
		check(target.import_prepared_timeline(base), "Destruction fixture installs a genuine take")
		if detached: root.remove_child(target)
		check(target.begin_timeline_replay_check(), "Outstanding replay worker starts before destruction")
		var job_ref: WeakRef = weakref(target._timeline_import_job)
		var thread_ref: WeakRef = weakref(target._timeline_import_job._thread)
		var runtime_ref: WeakRef = weakref(target)
		target.free()
		check(runtime_ref.get_ref() == null and job_ref.get_ref() == null and thread_ref.get_ref() == null,
			"Runtime, job and Thread release on %s destruction" % ("detached" if detached else "tree-owned"))
		if not detached:
			target = Runtime.new()
			root.add_child(target)
			target.set_process(false)
	for suffix in ["", ".tmp", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("REPLAY_PREPARATION_REVIEW_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Independent bounded worker ownership, WeakRef release and nested-copy isolation review. Maximum-shape inputs are synthetic and never executed. Durations are single shared-host headless observations, not latency guarantees or a five-hour soak."}))
	quit(0 if failures.is_empty() else 1)

func maximum_copy(target, fixtures, base: Dictionary, recipe: Dictionary) -> void:
	var maximum: Dictionary = fixtures.maximum(base)
	var bytes := JSON.stringify(maximum).to_utf8_buffer().size()
	target.configure(recipe)
	check(target.import_prepared_timeline(maximum), "Maximum retained tape passes the public boundary before worker entry")
	var before := retained(target)
	var started := Time.get_ticks_usec()
	check(target.begin_timeline_replay_check(), "Maximum retained preparation starts")
	var entry_usec := Time.get_ticks_usec() - started
	var copy_usec: int = target.timeline_preparation_copy_usec
	check(retained(target) == before and target.timeline_preparing_replay, "Maximum entry only takes ownership; no live reset occurs")
	var job_ref: WeakRef = weakref(target._timeline_import_job)
	var thread_ref: WeakRef = weakref(target._timeline_import_job._thread)
	# Mutate distinct nested caller objects after the worker has its copy.
	# The modified caller tape is deliberately invalid: a shared reference
	# would reject the check or corrupt its result instead of returning original.
	target.timeline_data.initial.gestures.append(base.initial.gestures[0].duplicate(true))
	target.timeline_data.events[0].gesture.strength = 1.11
	target.timeline_data.events.back().deltas[0] = -1.0
	target.timeline_data.final.gestures[0].points[0][0] = 1000.0
	target.recipe.seed += 1
	var changed_caller := retained(target)
	var frames: int = await drain(target)
	check(job_ref.get_ref() == null and thread_ref.get_ref() == null, "Maximum worker and Thread release after joining")
	check(target._timeline_import_ready.get("ok", false) and target._timeline_import_ready.data == maximum,
		"Nested initial/event/final arrays and recipe are isolated from caller edits")
	var validation_usec: int = target.timeline_import_validation_usec
	check(retained(target) == changed_caller, "Worker completion does not overwrite subsequently changed caller data")
	started = Time.get_ticks_usec()
	check(target.cancel_timeline_preparation(), "Maximum completed-unconsumed check can be cancelled")
	var cancel_usec := Time.get_ticks_usec() - started
	check(not target.timeline_busy() and target._take_timeline_import_result().is_empty()
		and retained(target) == changed_caller, "Late Cancel discards the isolated result and retains the caller's current world")
	receipts.append({"case": "maximum-private-copy", "events": maximum.events.size(), "json_bytes": bytes,
		"entry_usec": entry_usec, "copy_usec": copy_usec, "worker_validation_usec": validation_usec,
		"late_cancel_usec": cancel_usec, "observed_frames": frames,
		"scope": "One synchronous deep copy remains before the managed worker starts. No maximum trajectory is executed and no native-input or GPU claim is made."})
