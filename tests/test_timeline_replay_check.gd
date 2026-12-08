extends SceneTree
## Retained-tape preparation uses one isolated worker before any live reset.
const Main = preload("res://main.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Bus = preload("res://core/modulation_bus.gd")
const Fixtures = preload("timeline_fixture_support.gd")
var checks := 0
var failures: Array = []
var receipts: Array = []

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

func _run() -> void:
	var local_take: Dictionary = Fixtures.record_reference(root)
	check(local_take.ok, "Replay-check fixture is a real locally recorded take")
	var maximum: Dictionary = Fixtures.maximum(local_take.data)
	var reference := "user://timeline-replay-check-local.json"
	check(Timeline.write(reference, local_take.data).ok, "Cross-operation fixture writes the genuine local take")
	var target = Runtime.new()
	root.add_child(target)
	target.configure(Timeline.recipe_for("estuary_succession"))
	var bus = Bus.new()
	target.register_targets(bus)
	for tick in range(5): target.step({}, bus)
	target.perform("disturb", Vector3(1.0, -0.7, 0), 0.6)
	check(target.import_prepared_timeline(maximum), "Maximum retained tape passes the ordinary strict import boundary")
	var before := state(target)
	var started := Time.get_ticks_usec()
	check(target.begin_timeline_replay_check(), "Maximum retained-tape check starts without resetting the live world")
	var entry_usec := Time.get_ticks_usec() - started
	var copy_usec: int = target.timeline_preparation_copy_usec
	var job = target._timeline_import_job
	check(target.timeline_preparing_replay and target.timeline_busy() and state(target) == before,
		"Preparation owns the busy guard while retaining the current world and tape")
	check(not target.begin_timeline_import(reference) and not target.begin_timeline_replay_check()
		and target._timeline_import_job == job, "Import and Replay cannot start a second validation worker")
	target.step({}, bus, true)
	target.restart()
	check(not target.perform("disturb", Vector3.ZERO) and state(target) == before,
		"Conflicting numerical, restart and intervention calls cannot change a prepared world")
	await process_frame
	check(target.timeline_preparing_replay, "The main loop advances while the retained maximum tape is checked")
	started = Time.get_ticks_usec()
	check(target.cancel_timeline_preparation() and not target.timeline_busy(), "Cancel check releases preparation ownership immediately")
	var cancel_usec := Time.get_ticks_usec() - started
	check(state(target) == before and target._timeline_import_ready.is_empty(), "Cancelling preparation keeps the complete prior world and recorded tape")
	check(await wait_job(target) and target._take_timeline_import_result().is_empty(), "Cancelled replay preparation is joined and cannot publish a stale result")
	check(target.begin_timeline_replay_check(), "The retained tape can be checked again after cancellation")
	# Mutate the caller's retained object after the worker owns its private copy.
	target.timeline_data.events[0].gesture.strength = 1.11
	var changed_by_caller := state(target)
	check(await wait_job(target) and target._timeline_import_ready.get("ok", false),
		"A later retained-object edit cannot corrupt the private validation copy")
	check(target._timeline_import_ready.data.events[0].gesture.strength == 0.7
		and target.timeline_data.events[0].gesture.strength == 1.11,
		"Worker and caller retain distinct nested numerical values")
	check(target.cancel_timeline_preparation() and target._take_timeline_import_result().is_empty()
		and state(target) == changed_by_caller, "Cancellation also discards a completed but unconsumed replay check")
	check(not target.replay_timeline() and state(target) == changed_by_caller,
		"The public synchronous replay API still rejects malformed mutable tape atomically")
	check(target.import_prepared_timeline(maximum) and target.begin_timeline_replay_check(),
		"Scene invalidation fixture starts another real retained-tape check")
	target.configure(Timeline.recipe_for("vortex_lattice"))
	var replacement := state(target)
	check(await wait_job(target) and target._take_timeline_import_result().is_empty() and state(target) == replacement,
		"Reconfiguration invalidates a pending replay check without replacing the new world")
	target.configure(Timeline.recipe_for("estuary_succession"))
	check(target.import_prepared_timeline(local_take.data) and target.begin_timeline_replay_check(),
		"Shutdown owns an actual outstanding retained-tape worker")
	target.free()
	check(not is_instance_valid(target), "Runtime destruction joins the outstanding retained-tape worker")
	receipts.append({"case": "maximum-retained-tape", "events": maximum.events.size(),
		"entry_usec": entry_usec, "copy_usec": copy_usec, "cancel_usec": cancel_usec,
		"scope": "One synchronous bounded private copy, background full validation, immediate cancellation ownership; synthetic maximum trajectory not executed."})
	await panel_case(local_take.data)
	for suffix in ["", ".tmp", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(reference + suffix))
	print("TIMELINE_REPLAY_CHECK_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures, "receipts": receipts,
		"scope": "Actual worker/copy ownership and production Replay/Cancel UI callbacks. Public synchronous validation remains strict; no format or numerical-policy changes."}))
	quit(0 if failures.is_empty() else 1)

func panel_case(tape: Dictionary) -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	app.camera.set_pose({"distance": 18.25, "yaw": 0.62, "pitch": 0.31})
	app.set_parameter("phenomena.flow", 1.37)
	app.set_clock("displacement", {"rate": 0.75})
	check(app.phenomena.import_prepared_timeline(tape), "Panel fixture loads its locally recorded take")
	app.bus.paused = false
	var before := state(app.phenomena)
	var camera: PackedByteArray = var_to_bytes(app.camera.get_pose())
	var graph: PackedByteArray = var_to_bytes(app.synth.snapshot(app.bus))
	var preset: int = app.preset_index
	app.phenomena_panel.timeline_replay.pressed.emit()
	check(app.phenomena.timeline_preparing_replay and not app.bus.paused
		and app.phenomena_panel.timeline_cancel.is_visible_in_tree()
		and app.phenomena_panel.timeline_cancel.text == "Cancel check", "Replay exposes cancellation before changing the running transport or current world")
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(not app.phenomena.timeline_busy() and not app.bus.paused and state(app.phenomena) == before,
		"Actual Cancel check callback retains the world, tape and initially running transport")
	check(await wait_job(app.phenomena), "Panel cancellation reaps its retained-tape worker")
	app.phenomena_panel.refresh()
	app.phenomena_panel.timeline_replay.pressed.emit()
	var deadline := Time.get_ticks_msec() + 30000
	var frames := 0
	while app.phenomena.timeline_busy() and Time.get_ticks_msec() < deadline:
		app._process(0.0)
		await process_frame
		frames += 1
	check(app.phenomena.timeline_result == "match" and app.phenomena.timeline_digest() == tape.digest
		and app.bus.paused, "Successful prepared replay reconstructs the original numerical result and holds it paused")
	check(var_to_bytes(app.camera.get_pose()) == camera and var_to_bytes(app.synth.snapshot(app.bus)) == graph
		and app.bus.get_base("phenomena.flow") == 1.37 and app.preset_index == preset,
		"Retained-tape Replay preserves the current camera, graph, controls and catalogue identity")
	var invalid := tape.duplicate(true)
	invalid.engine = "different-build"
	app.phenomena.timeline_data = invalid
	before = state(app.phenomena)
	app.phenomena_panel.refresh()
	app.phenomena_panel.timeline_replay.pressed.emit()
	deadline = Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(state(app.phenomena) == before and not app.phenomena.timeline_error.is_empty(),
		"Invalid retained input is refused before any live reset or tape replacement")
	receipts.append({"case": "production-replay-panel", "frames": frames, "recorded_ticks": tape.ticks,
		"scope": "Genuine locally recorded take; prepared replay and cancellation preserve camera/graph/transport semantics."})
	app.free()
