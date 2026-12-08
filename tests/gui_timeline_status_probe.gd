extends "gui_timeline_probe.gd"
## Native terminal feedback after a genuine match, deliberate mismatch or cancel.
const Fixtures = preload("timeline_fixture_support.gd")
var observations: Dictionary = {}

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	clipboard_before = DisplayServer.clipboard_get()
	var take: Dictionary = Fixtures.record_reference(root)
	check(take.ok, "Status fixture is a genuine locally recorded numerical take")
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
	check(app.phenomena.import_prepared_timeline(take.data), "The genuine take loads through the strict public boundary")
	app.phenomena_panel.refresh()
	check(await expose(app.phenomena_panel.timeline_replay), "Wheel input exposes the ordinary Replay control")
	await click(app.phenomena_panel.timeline_replay.get_global_rect().get_center())
	await wait_finished()
	check(app.phenomena.timeline_result == "match" and app.phenomena.timeline_digest() == take.data.digest and app.bus.paused,
		"Native Replay completes with matching numerical state held paused")
	check(app.ui.toast_label.text.begins_with("Numerical replay verified")
		and not app.ui.toast_label.text.contains("Reconstructing")
		and app.phenomena_panel.timeline_note.text.begins_with("Verified numerical replay"),
		"Toast and panel immediately agree that reconstruction is verified and complete")
	observations.verified_toast = app.ui.toast_label.text
	await capture(prefix + "-verified.png")
	var before: Array = app.phenomena.timeline_digest()
	await key(KEY_Z, true)
	check(app.phenomena.timeline_digest() == before and app.ui.toast_label.text.contains("No authored stroke available to undo"),
		"Native Undo on a replayed history reports no edit and preserves its verified state")
	var mismatch: Dictionary = take.data.duplicate(true)
	mismatch.digest[1] = "0".repeat(64)
	check(app.phenomena.import_prepared_timeline(mismatch), "The deliberately mismatched expected digest remains a structurally valid tape")
	app.phenomena_panel.refresh()
	await click(app.phenomena_panel.timeline_replay.get_global_rect().get_center())
	await wait_finished()
	check(app.phenomena.timeline_result == "digest mismatch" and app.bus.paused,
		"Native reconstruction identifies the deliberate expected-state mismatch")
	check(app.ui.toast_label.text.begins_with("Replay finished without verification")
		and not app.ui.toast_label.text.contains("Reconstructing")
		and not app.phenomena_panel.timeline_note.text.begins_with("Verified"),
		"The mismatched result is explicitly unverified in both visible status surfaces")
	observations.mismatch_toast = app.ui.toast_label.text
	await capture(prefix + "-unverified.png")
	check(app.phenomena.import_prepared_timeline(take.data), "The genuine take remains available for the cancellation status path")
	app.phenomena_panel.refresh()
	await click(app.phenomena_panel.timeline_replay.get_global_rect().get_center())
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < deadline:
		await frames(1)
	await click(app.phenomena_panel.timeline_cancel.get_global_rect().get_center())
	check(app.phenomena.timeline_result == "cancelled" and app.bus.paused
		and app.ui.toast_label.text.begins_with("Replay cancelled")
		and app.ui.toast_label.text.contains("partial state") and not app.ui.toast_label.text.contains("Reconstructing"),
		"Actual Cancel replaces reconstruction prompts with the retained partial-state outcome")
	observations.cancelled_toast = app.ui.toast_label.text
	await capture(prefix + "-cancelled.png")
	check(app.dataset.manifest.revision == source_revision, "Status and cancellation controls preserve the immutable scientific source")
	await finish(source_revision)

func wait_finished() -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_busy() and Time.get_ticks_msec() < deadline:
		await frames(1)

func finish(source_revision: String) -> void:
	var receipt := {"suite": "graphical-timeline-terminal-status", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"source_revision": source_revision, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "platform": OS.get_name(), "observations": observations,
		"scope": "Native Replay/Cancel/Undo delivery, truthful matched and deliberately unmatched completion feedback, genuine locally recorded take. Software Vulkan; no physical owner acceptance."}
	var output := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(receipt, "\t", true, true))
		output.close()
	DisplayServer.clipboard_set(clipboard_before)
	app.free()
	await frames(2)
	print("TIMELINE_STATUS_GUI_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
