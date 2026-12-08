extends SceneTree
## Independent bounded ownership review; deliberately does not install a tape.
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
		target.timeline_path, target.ticks])

func drain(target, snapshot: Dictionary) -> int:
	var frames := 0
	var deadline := Time.get_ticks_msec() + 30000
	while target._timeline_import_job != null and Time.get_ticks_msec() < deadline:
		# Exercise the main-thread lazy mode cache while the worker validates
		# using its independent catalogue/mode copies.
		check(Runtime.valid_snapshot(snapshot, str(snapshot.recipe_id)), "Main-thread snapshot validation remains stable during worker activity")
		target._poll_timeline_import_job()
		if target._timeline_import_job != null:
			await process_frame
			frames += 1
	check(target._timeline_import_job == null, "Bounded worker drains before deadline")
	return frames

func _run() -> void:
	var reference := ProjectSettings.globalize_path("res://").path_join("../tests/fixtures/living-worlds-004-linux.json").simplify_path()
	var base: Dictionary = Runtime.prepare_timeline_file(reference).data
	var target = Runtime.new()
	root.add_child(target)
	target.set_process(false)
	target.configure(Timeline.recipe_for("vortex_lattice"))
	var maximum_owned_jobs := 0
	var consumed := 0
	var cancelled := 0
	var reconfigured := 0
	var total_frames := 0
	for cycle in range(48):
		var before := retained(target)
		check(target.begin_timeline_import(reference), "Sequential import starts %d" % cycle)
		var job_ref: WeakRef = weakref(target._timeline_import_job)
		var thread_ref: WeakRef = weakref(target._timeline_import_job._thread)
		maximum_owned_jobs = maxi(maximum_owned_jobs, int(job_ref.get_ref() != null))
		check(target.timeline_busy() and retained(target) == before, "Worker entry retains world and tape %d" % cycle)
		match cycle % 4:
			0:
				check(target.cancel_timeline_import(), "Immediate cancellation releases import ownership %d" % cycle)
				cancelled += 1
			1:
				pass
			2:
				pass
			3:
				var generation: int = target._configuration_generation
				target.configure(Timeline.recipe_for("vortex_lattice"))
				check(target._configuration_generation == generation + 1 and not target.timeline_importing,
					"Reconfiguration invalidates exactly one import generation %d" % cycle)
				before = retained(target)
				reconfigured += 1
		total_frames += await drain(target, base.initial)
		check(job_ref.get_ref() == null and thread_ref.get_ref() == null,
			"Joined job and Thread references release before any result is consumed %d" % cycle)
		if cycle % 4 == 1:
			check(target.timeline_importing and not target._timeline_import_ready.is_empty(), "Completed result stays privately owned %d" % cycle)
			var result: Dictionary = target._take_timeline_import_result()
			check(result.ok and result.data == base and result.path == reference,
				"Exactly validated data crosses the joined worker boundary %d" % cycle)
			check(target._take_timeline_import_result().is_empty() and not target.timeline_busy(), "Result is consumed only once %d" % cycle)
			consumed += 1
		elif cycle % 4 == 2:
			check(target.cancel_timeline_import() and target._take_timeline_import_result().is_empty(), "Completed-unconsumed cancellation discards the private result %d" % cycle)
			cancelled += 1
		else:
			check(target._take_timeline_import_result().is_empty(), "Abandoned worker cannot publish a stale result %d" % cycle)
		check(retained(target) == before and not target.timeline_import_cleanup_pending(), "No unsolicited world/tape mutation or retained cleanup ownership %d" % cycle)
	check(consumed == 12 and cancelled == 24 and reconfigured == 12 and maximum_owned_jobs == 1,
		"All repeated ownership branches were exercised")
	check(target.begin_timeline_import(reference), "Tree-owned destruction case starts")
	var job_ref: WeakRef = weakref(target._timeline_import_job)
	var thread_ref: WeakRef = weakref(target._timeline_import_job._thread)
	var runtime_ref: WeakRef = weakref(target)
	target.free()
	check(runtime_ref.get_ref() == null and job_ref.get_ref() == null and thread_ref.get_ref() == null,
		"Tree exit and predelete jointly release an outstanding worker without retention")
	var detached = Runtime.new()
	check(detached.begin_timeline_import(reference), "Detached destruction case starts")
	job_ref = weakref(detached._timeline_import_job)
	thread_ref = weakref(detached._timeline_import_job._thread)
	runtime_ref = weakref(detached)
	detached.free()
	check(runtime_ref.get_ref() == null and job_ref.get_ref() == null and thread_ref.get_ref() == null,
		"Predelete releases a worker whose runtime never entered a tree")
	receipts.append({"cycles": 48, "consumed": consumed, "cancelled": cancelled, "reconfigured": reconfigured,
		"observed_frames": total_frames, "maximum_owned_jobs": maximum_owned_jobs})
	print("IMPORT_LIFETIME_REVIEW_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Repeated actual file validation and explicit WeakRef release checks on job, Thread and runtime. Bounded lifecycle evidence, not a five-hour soak or a responsiveness/performance claim."}))
	quit(0 if failures.is_empty() else 1)
