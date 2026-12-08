extends SceneTree
## Feedback follows actual edits and names capacity recovery that really works.
const Main = preload("res://main.gd")
const Runtime = preload("res://phenomena/runtime.gd")
const Fixtures = preload("timeline_fixture_support.gd")
var checks := 0
var failures: Array = []

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures.append(label)
	print("PASS " if value else "FAIL ", label)

func state(target) -> PackedByteArray:
	return var_to_bytes([target.authored_snapshot(), target.timeline_digest(), target.history, target.redo_history])

func _run() -> void:
	var app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	app.bus.paused = true
	app.handle_action("phenomena_workspace")
	var source_revision: String = app.dataset.manifest.revision
	var authored: Dictionary = app.phenomena.authored_snapshot()
	authored.tool = "disturb"
	for index in range(Runtime.MAX_GESTURES):
		var point := [float(index % 16) * 0.3 - 2.0, float(index % 7) * 0.25 - 0.8, 0.0]
		authored.gestures.append({"tool": "disturb", "point": point, "points": [point], "strength": 0.7})
	check(Runtime.valid_snapshot(authored, "estuary_succession"), "A full recalled authored history is valid without a serialized undo stack")
	app.phenomena.restore_authored(authored, app.presets[app.preset_index])
	var before := state(app.phenomena)
	for action in ["undo", "redo"]:
		app.handle_action(action)
		check(state(app.phenomena) == before and app.ui.toast_label.text.contains("No authored stroke")
			and app.ui.toast_label.text.contains(action) and not app.ui.toast_label.text.contains("edited"),
			"Main reports a no-op without claiming an authored change: " + action)
	var point: Vector2 = app.camera.unproject_position(Vector3(-0.5, 0.4, 0.0))
	check(not app.ui.owns_point(point) and not app._paint_phenomenon(point, true)
		and state(app.phenomena) == before, "A full recalled history refuses viewport painting without losing any stroke")
	check(app.ui.toast_label.text.contains("Browse [B]") and app.ui.toast_label.text.contains("Restart preserves"),
		"Full recalled-history feedback identifies fresh scene selection and explains that Restart keeps the strokes")
	app.handle_action("phenomena_restart")
	check(app.phenomena.gestures.size() == 64 and app.phenomena.authored_snapshot() == authored,
		"Ordinary Restart actually retains the full authored history")
	# Exercise the suggested production browser action explicitly; no failed
	# paint or no-op Undo silently discards the original authored state.
	app.handle_action("scene_browser")
	check(app.scene_browser.selected_entry().id == app.presets[app.preset_index].stable_id,
		"The scene browser identifies the current catalogue scene for explicit fresh selection")
	app.scene_browser.launch_button.pressed.emit()
	check(app.phenomena.gestures.is_empty() and app.phenomena.history.is_empty(),
		"Explicitly choosing the current catalogue scene starts a fresh authored history")
	app.bus.paused = true
	app.handle_action("phenomena_workspace")
	app.phenomena.tool = "disturb"
	var accepted := 0
	for index in range(Runtime.MAX_GESTURES):
		if app.phenomena.begin_stroke("disturb", Vector3(float(index % 16) * 0.3 - 2.0, float(index % 7) * 0.25 - 0.8, 0.0), 0.7):
			accepted += 1
		app.phenomena.end_stroke()
	check(accepted == 64 and not app.phenomena.history.is_empty(), "A full live history retains its real bounded undo stack")
	check(not app._paint_phenomenon(point, true) and app.ui.toast_label.text.contains("Undo a recent stroke"),
		"Live-capacity feedback recommends an available undo operation")
	app.handle_action("undo")
	check(app.phenomena.gestures.size() == 63 and app.ui.toast_label.text.contains("Authored gesture edited"),
		"A real Main Undo frees a stroke slot and reports the actual change")
	app.handle_action("redo")
	check(app.phenomena.gestures.size() == 64 and app.ui.toast_label.text.contains("Authored gesture edited"),
		"A real Main Redo restores the authored stroke and reports the actual change")
	app.handle_action("undo")
	check(app._paint_phenomenon(point, true) and app.phenomena.gestures.size() == 64,
		"The suggested Undo route makes room for an actual new viewport stroke")
	app.phenomena.end_stroke()
	var local_take: Dictionary = Fixtures.record_reference(root)
	check(local_take.ok and app.phenomena.import_prepared_timeline(local_take.data),
		"Cancellation-feedback fixture installs a genuine locally recorded take")
	before = state(app.phenomena)
	app.phenomena_panel.timeline_replay.pressed.emit()
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(not app.phenomena.timeline_busy() and state(app.phenomena) == before
		and app.ui.toast_label.text.contains("check cancelled") and not app.ui.toast_label.text.contains("Reconstructing"),
		"Cancel check replaces stale progress text and retains the complete current world")
	var deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_import_cleanup_pending() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(app.phenomena.replay_timeline(), "An actual numerical reconstruction starts for cancellation feedback")
	app.ui.show_message("Reconstructing numerical timeline · Cancel replay remains available", 6)
	app.phenomena_panel.timeline_cancel.pressed.emit()
	check(app.phenomena.timeline_result == "cancelled" and app.bus.paused
		and app.ui.toast_label.text.contains("Replay cancelled") and app.ui.toast_label.text.contains("partial state")
		and not app.ui.toast_label.text.contains("Reconstructing"),
		"Cancel replay immediately describes the retained partial state instead of obsolete progress")
	check(app.dataset.manifest.revision == source_revision, "All authoring feedback paths preserve the immutable scientific source")
	app.free()
	print("PHENOMENA_EDIT_FEEDBACK_RESULT ", JSON.stringify({"checks": checks, "passed": checks - failures.size(),
		"failures": failures,
		"scope": "Actual Main undo/redo, viewport authoring, production scene-browser selection and panel cancellation callbacks; preserved recalled history and usable live-history capacity recovery."}))
	quit(0 if failures.is_empty() else 1)
