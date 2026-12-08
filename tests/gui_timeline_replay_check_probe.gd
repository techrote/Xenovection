extends "gui_timeline_probe.gd"
## Maximum retained-tape Replay remains visibly cancellable during validation.
const Fixtures = preload("timeline_fixture_support.gd")
var preparing_frames := 0
var observations: Dictionary = {}

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Timeline replay-check graphical qualification requires a real display")
		quit(2)
		return
	clipboard_before = DisplayServer.clipboard_get()
	var local_take: Dictionary = Fixtures.record_reference(root)
	check(local_take.ok, "Functional fixture records a genuine take on this platform")
	var maximum: Dictionary = Fixtures.maximum(local_take.data)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	root.grab_focus()
	await frames(5)
	var source_revision: String = app.dataset.manifest.revision
	await key(KEY_F8)
	if str(app.phenomena.recipe.get("id", "")) != "estuary_succession":
		if not await choose(app.phenomena_panel.gallery, 12):
			await finish(source_revision)
			return
	if not app.bus.paused: await key(KEY_SPACE)
	# Establish a retained envelope through the public strict boundary. Its
	# trajectory is deliberately not executed; native scope begins at Replay.
	check(app.phenomena.import_prepared_timeline(maximum), "Maximum retained envelope passes the strict public boundary")
	app.phenomena_panel.refresh()
	var original := world_state()
	process_frame.connect(func():
		if is_instance_valid(app) and app.phenomena.timeline_preparing_replay: preparing_frames += 1)
	var replay: Button = app.phenomena_panel.timeline_replay
	var cancel: Button = app.phenomena_panel.timeline_cancel
	check(await expose(replay), "Native wheel input exposes the retained-tape Replay control")
	await click_next_frame(replay.get_global_rect().get_center())
	observations.entry_input_usec = last_click_hold_usec
	observations.copy_usec = app.phenomena.timeline_preparation_copy_usec
	check(app.phenomena.timeline_preparing_replay and app.phenomena.timeline_busy()
		and cancel.is_visible_in_tree() and not cancel.disabled and cancel.text == "Cancel check",
		"Actual Replay pointer input presents an available Cancel check before live reset")
	check(world_state() == original, "Maximum validation preserves the displayed world and original tape")
	await click_next_frame(cancel.get_global_rect().get_center())
	check(not app.phenomena.timeline_busy() and world_state() == original,
		"Native Cancel check discards preparation without replacing the current world")
	check(preparing_frames > 0, "Native frames are presented while the maximum retained take is checked")
	observations.frames_before_cancel = preparing_frames
	var deadline := Time.get_ticks_msec() + 30000
	while (app.phenomena.timeline_import_cleanup_pending() or replay.disabled) and Time.get_ticks_msec() < deadline:
		await frames(1)
	check(not app.phenomena.timeline_import_cleanup_pending() and not replay.disabled,
		"Cancelled preparation is reaped before the ordinary Replay control becomes available")
	preparing_frames = 0
	await click_next_frame(replay.get_global_rect().get_center())
	deadline = Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < deadline:
		await frames(1)
	check(app.phenomena.timeline_replaying and app.phenomena.timeline_data.events.size() == 20000
		and cancel.text == "Cancel replay" and app.bus.paused,
		"Completed background check transitions to bounded reconstruction with Cancel replay visible")
	observations.frames_before_commit = preparing_frames
	observations.validation_usec = app.phenomena.timeline_import_validation_usec
	await click_next_frame(cancel.get_global_rect().get_center())
	check(app.phenomena.timeline_result == "cancelled" and not app.phenomena.timeline_busy()
		and not app.phenomena_panel.timeline_note.text.contains("Verified"),
		"Cancelling the maximum synthetic envelope holds a labelled partial state without a verification claim")
	check(app.phenomena.import_prepared_timeline(local_take.data), "A genuine locally recorded take loads for the successful native path")
	app.phenomena_panel.refresh()
	await click_next_frame(replay.get_global_rect().get_center())
	deadline = Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_busy() and Time.get_ticks_msec() < deadline:
		await frames(1)
	check(app.phenomena.timeline_result == "match" and app.phenomena.timeline_digest() == local_take.data.digest
		and app.bus.paused, "Native Replay verifies the actual locally recorded numerical take and holds it paused")
	check(app.phenomena_panel.timeline_note.text.contains("Verified")
		and not app.phenomena_panel.timeline_cancel.visible and not replay.disabled,
		"The completed native replay immediately presents verified status and ordinary controls")
	check(app.dataset.manifest.revision == source_revision, "All checks and replays preserve the immutable scientific source")
	observations.recorded_ticks = app.phenomena.timeline_data.ticks
	await capture(prefix + "-verified.png")
	await finish(source_revision)

func world_state() -> PackedByteArray:
	return var_to_bytes([app.preset_index, app.phenomena.timeline_digest(), app.phenomena.authored_snapshot(),
		app.phenomena.timeline_data, app.phenomena.timeline_path, app.bus.paused])

func click_next_frame(point: Vector2) -> void:
	await motion(point)
	var started := Time.get_ticks_usec()
	mouse_event(point, MOUSE_BUTTON_LEFT, true)
	mouse_event(point, MOUSE_BUTTON_LEFT, false)
	last_click_hold_usec = Time.get_ticks_usec() - started
	await frames(1)

func finish(source_revision: String) -> void:
	var receipt := {"suite": "graphical-timeline-replay-check", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"source_revision": source_revision, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "platform": OS.get_name(), "observations": observations,
		"scope": "Native Replay, Cancel check and Cancel replay pointer input with the maximum retained envelope, then a genuine locally recorded take. Synthetic maximum trajectory not verified; software Vulkan, no physical owner acceptance or hard frame-time guarantee."}
	var output := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(receipt, "\t", true, true))
		output.close()
	DisplayServer.clipboard_set(clipboard_before)
	app.free()
	await frames(2)
	print("TIMELINE_REPLAY_CHECK_GUI_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
