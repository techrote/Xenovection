extends "gui_timeline_probe.gd"
## Maximum initial history through native Record/reset, Stop and replay cancel.
const Runtime = preload("res://phenomena/runtime.gd")
var observations: Dictionary = {}
var action_started := 0
var action_usec := 0

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Record/reset graphical qualification requires a real display")
		quit(2)
		return
	clipboard_before = DisplayServer.clipboard_get()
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
	var authored: Dictionary = app.phenomena.authored_snapshot()
	for stroke in range(Runtime.MAX_GESTURES):
		var points: Array = []
		for sample in range(Runtime.MAX_STROKE_POINTS):
			points.append([float(sample) * 0.2 - 3.0, float(stroke % 16) * 0.3 - 2.3, 0.0])
		authored.gestures.append({"tool": "disturb", "point": points[0], "points": points, "strength": 0.7})
	check(Runtime.valid_snapshot(authored, "estuary_succession"), "The native fixture supplies a valid maximum authored initial history")
	# Fixture setup uses the same public authored restore as composition recall.
	app.phenomena.restore_authored(authored, app.presets[app.preset_index])
	app.phenomena_panel.refresh()
	var original: Array = app.phenomena.timeline_digest()
	await key(KEY_Z, true)
	observations.empty_undo = {"history_entries": app.phenomena.history.size(),
		"world_changed": app.phenomena.timeline_digest() != original, "toast": app.ui.toast_label.text}
	var record: Button = app.phenomena_panel.timeline_record
	check(await expose(record), "Wheel input exposes Record/reset for the maximum restored history")
	# button_down precedes production pressed handling; this later pressed
	# callback observes its actual synchronous work, without timing rendering.
	record.button_down.connect(func(): action_started = Time.get_ticks_usec())
	record.pressed.connect(func(): action_usec = Time.get_ticks_usec() - action_started)
	await click(record.get_global_rect().get_center())
	observations.record_reset_callback_usec = action_usec
	check(app.phenomena.timeline_recording and not app.bus.paused and record.text == "Stop recording",
		"Actual Record/reset returns to a visibly recording, running instrument")
	check(app.phenomena.authored_point_count() == 2048 and app.phenomena.timeline_data.initial.gestures == authored.gestures,
		"All 2048 initial samples remain in the real numerical recording")
	check(app.phenomena.living.presentation_enabled and app.phenomena.living.disturbance_count >= 2048,
		"The restored maximum living state is published before ordinary evolution continues")
	await frames(4)
	await click(record.get_global_rect().get_center())
	observations.stop_callback_usec = action_usec
	check(not app.phenomena.timeline_recording and app.phenomena.timeline_data.has("digest")
		and app.phenomena.timeline_data.ticks > 0 and not app.phenomena.timeline_data.truncated,
		"Actual Stop records a complete take after the maximum authored reset")
	if not app.bus.paused: await key(KEY_SPACE)
	var retained: PackedByteArray = var_to_bytes(app.phenomena.timeline_data)
	await click(app.phenomena_panel.timeline_replay.get_global_rect().get_center())
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < deadline:
		await frames(1)
	check(app.phenomena.timeline_replaying and app.phenomena.timeline_initial_total == 2048
		and app.phenomena.timeline_initial_cursor < 2048,
		"The genuine maximum-initial take enters bounded initial-sample reconstruction")
	check(app.phenomena_panel.timeline_note.text.contains("Reconstructing initial strokes")
		and app.phenomena_panel.timeline_cancel.is_visible_in_tree(),
		"Initial-sample progress and Cancel replay remain visible")
	await click(app.phenomena_panel.timeline_cancel.get_global_rect().get_center())
	check(app.phenomena.timeline_result == "cancelled" and app.bus.paused
		and var_to_bytes(app.phenomena.timeline_data) == retained,
		"Native Cancel holds the partial initial state and retains the complete recorded take")
	check(app.dataset.manifest.revision == source_revision, "The maximum authoring workflow preserves the immutable scientific source")
	observations.samples = app.phenomena.timeline_initial_total
	observations.partial_samples = app.phenomena.timeline_initial_cursor
	observations.recorded_ticks = app.phenomena.timeline_data.ticks
	await capture(prefix + "-cancelled.png")
	await finish(source_revision)

func finish(source_revision: String) -> void:
	var receipt := {"suite": "graphical-maximum-record-reset", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"source_revision": source_revision, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "platform": OS.get_name(), "observations": observations,
		"scope": "Native Record/reset, Stop, Replay and Cancel controls for a genuine maximum initial history. Replay deliberately cancelled without a verification claim; callback timings are descriptive, no GPU or hard-latency guarantee. Empty-undo toast is an independent usability observation."}
	var output := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(receipt, "\t", true, true))
		output.close()
	DisplayServer.clipboard_set(clipboard_before)
	app.free()
	await frames(2)
	print("MAXIMUM_RECORD_RESET_GUI_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
