extends SceneTree
## Actual managed worker, cancellation, ownership, and production panel path.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Main = preload("res://main.gd")
const Bus = preload("res://core/modulation_bus.gd")
const Fixtures = preload("timeline_fixture_support.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []
var paths: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func state(target) -> PackedByteArray:
	return var_to_bytes([target.timeline_digest(), target.authored_snapshot(), target.timeline_data,
		target.timeline_path, target.ticks])

func wait_job(target) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while target._timeline_import_job != null and Time.get_ticks_msec() < deadline:
		await process_frame
	return target._timeline_import_job == null

func wait_panel(application) -> int:
	var deadline := Time.get_ticks_msec() + 30000
	var frames := 0
	while application.phenomena.timeline_busy() and Time.get_ticks_msec() < deadline:
		application._process(0.0)
		await process_frame
		frames += 1
	return frames

func _run() -> void:
	var local_take: Dictionary = Fixtures.record_reference(root)
	var reference := "user://timeline-import-local-reference.json"
	paths.append(reference)
	var base: Dictionary = local_take.data
	check(local_take.ok and Timeline.write(reference, base).ok, "Functional import fixture is a genuine take recorded on this platform")
	var maximum: Dictionary = Fixtures.maximum(base)
	var large_path := "user://timeline-import-maximum.json"
	paths.append(large_path)
	check(Timeline.write(large_path, maximum).ok, "Maximum 20,000-event envelope writes an actual bounded file")
	var target = Runtime.new()
	root.add_child(target)
	target.configure(Timeline.recipe_for("vortex_lattice"))
	var bus = Bus.new()
	target.register_targets(bus)
	target.begin_timeline()
	target.step({}, bus)
	target.stop_timeline()
	var before := state(target)
	var started := Time.get_ticks_usec()
	check(target.begin_timeline_import(large_path), "Maximum-file validation starts in the managed worker")
	var request_usec := Time.get_ticks_usec() - started
	check(target.timeline_busy() and state(target) == before, "Starting validation retains numerical state, authored state and existing tape")
	target.step({}, bus, true)
	target.restart()
	check(not target.begin_timeline() and not target.perform("disturb", Vector3.ZERO)
		and not target.import_prepared_timeline(base) and state(target) == before,
		"Runtime mutation boundaries refuse conflicting edits during validation")
	await process_frame
	check(target.timeline_importing, "The main loop advances while the maximum file is checked")
	started = Time.get_ticks_usec()
	check(target.cancel_timeline_import() and not target.timeline_busy(), "Cancellation immediately releases import ownership")
	var cancel_usec := Time.get_ticks_usec() - started
	check(state(target) == before and target._timeline_import_ready.is_empty(), "Cancellation retains the entire previous world and tape")
	var old_job = target._timeline_import_job
	if old_job != null and not old_job.is_finished():
		check(not target.begin_timeline_import(reference) and target._timeline_import_job == old_job,
			"Repeated import cannot accumulate workers while cancellation is being reaped")
	target.configure(Timeline.recipe_for("atmospheric_river"))
	var replacement := state(target)
	check(await wait_job(target), "Cancelled worker is joined after a scene reconfiguration")
	check(state(target) == replacement and target._take_timeline_import_result().is_empty(),
		"A stale cancelled result cannot overwrite a replacement scene")
	check(target.begin_timeline_import(reference), "Another import starts after worker cleanup")
	check(await wait_job(target) and target.timeline_importing and not target._timeline_import_ready.is_empty(),
		"Completed validation remains private until the main thread consumes it")
	check(target.cancel_timeline_import() and target._take_timeline_import_result().is_empty()
		and state(target) == replacement, "Cancellation also discards a completed but unconsumed result")
	check(target.begin_timeline_import(large_path), "Shutdown fixture starts an actual outstanding worker")
	started = Time.get_ticks_usec()
	target.free()
	var shutdown_usec := Time.get_ticks_usec() - started
	check(not is_instance_valid(target), "Runtime shutdown joins its outstanding worker before destruction")
	var detached = Runtime.new()
	check(detached.begin_timeline_import(reference), "A detached runtime can own a bounded validation task")
	detached.free()
	check(not is_instance_valid(detached), "Predelete cleanup also joins workers for runtimes never added to a tree")
	receipts.append({"case": "managed-maximum-file", "bytes": FileAccess.get_file_as_bytes(large_path).size(),
		"events": maximum.events.size(), "request_usec": request_usec, "cancel_usec": cancel_usec,
		"shutdown_join_usec": shutdown_usec, "scope": "Cancellation is immediate ownership release; shutdown waits for the one bounded worker. No hard real-time claim."})
	await panel_cases(reference, base, large_path)
	for path in paths:
		for suffix in ["", ".tmp", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("TIMELINE_IMPORT_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Actual file/worker/cancellation ownership plus production panel callback. Maximum synthetic envelope is validated but its expected numerical digest is not claimed as executed."}))
	quit(0 if failures.is_empty() else 1)

func panel_cases(reference: String, base: Dictionary, large_path: String) -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.vortex_lattice"))
	app.bus.paused = true
	app.phenomena_panel.timeline_saving = false
	var before := state(app.phenomena)
	var preset: int = app.preset_index
	var started := Time.get_ticks_usec()
	app.phenomena_panel._timeline_file_selected(large_path)
	var callback_usec := Time.get_ticks_usec() - started
	check(app.phenomena.timeline_importing and app.phenomena_panel.timeline_cancel.visible
		and app.phenomena_panel.timeline_cancel.text == "Cancel import", "Production file callback exposes immediate import cancellation")
	check(app.phenomena_panel.gallery.disabled and app.phenomena_panel.timeline_record.disabled,
		"Conflicting panel controls are visibly disabled while checking a file")
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(not app.phenomena.timeline_importing and app.preset_index == preset and state(app.phenomena) == before
		and app.bus.paused, "Panel cancellation preserves current composition and transport")
	check(await wait_job(app.phenomena), "Panel cancellation safely reaps the abandoned worker")
	app.phenomena_panel._timeline_file_selected(reference)
	var frames := await wait_panel(app)
	check(app.phenomena.timeline_result == "match" and app.phenomena.timeline_digest() == base.digest,
		"Private validated transaction imports and reconstructs a genuine take exactly")
	check(app.phenomena.recipe.id == "estuary_succession" and app.bus.paused
		and app.phenomena.authored_snapshot() == base.final, "Successful transaction restores the recorded composition and terminal controls")
	receipts.append({"case": "production-panel", "maximum_request_usec": callback_usec, "reference_frames": frames,
		"worker_validation_usec": app.phenomena.timeline_import_validation_usec, "result": app.phenomena.timeline_result})
	for adverse in ["malformed", "oversized", "long-engine", "contradictory-sidecar"]:
		var path: String = "user://timeline-import-" + adverse + ".json"
		paths.append(path)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if adverse == "malformed": file.store_string("{\"schema\": broken}")
		elif adverse == "oversized":
			file.seek(Timeline.MAX_BYTES)
			file.store_8(32)
		else:
			var invalid := base.duplicate(true)
			if adverse == "long-engine": invalid.engine = "x".repeat(4096)
			else: invalid.f64_le = "0000000000000000" + str(invalid.f64_le).substr(16)
			file.store_string(JSON.stringify(invalid, "", false, true))
		file.close()
		before = state(app.phenomena)
		preset = app.preset_index
		app.phenomena_panel._timeline_file_selected(path)
		await wait_panel(app)
		check(app.preset_index == preset and state(app.phenomena) == before and app.bus.paused,
			"Invalid async import retains the previous world, tape and pause state: " + adverse)
		check(not app.phenomena.timeline_error.is_empty() and app.phenomena.timeline_error.length() <= 384
			and app.ui.toast_label.text.length() <= 416, "Import refusal has bounded visible error text: " + adverse)
	app.apply_preset(app.Catalogue.index_of(app.presets, "source.scientific"))
	app.handle_action("phenomena_workspace")
	app.bus.paused = true
	before = state(app.phenomena)
	preset = app.preset_index
	check(not app.phenomena.active and app.phenomena_panel.timeline_import.is_visible_in_tree(),
		"Original source compositions expose numerical timeline import in F8")
	app.phenomena_panel._timeline_file_selected(large_path)
	await process_frame
	check(app.phenomena.timeline_importing and app.phenomena_panel.timeline_cancel.is_visible_in_tree()
		and app.phenomena_panel.timeline_row.is_visible_in_tree(),
		"Cancel import remains visible through its parent row when Phenomena is inactive")
	check(app.phenomena_panel.timeline_record.disabled and app.phenomena_panel.timeline_replay.disabled
		and app.phenomena_panel.timeline_cancel.tooltip_text.contains("transport state"),
		"Inactive imports expose only the eligible action with accurate cancellation help")
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(app.preset_index == preset and state(app.phenomena) == before and app.bus.paused,
		"Cancelling from an original source composition retains that exact composition")
	check(await wait_job(app.phenomena), "Original-source cancelled import releases its bounded worker")
	app.free()
