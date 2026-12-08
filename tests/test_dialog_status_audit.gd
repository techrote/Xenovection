extends SceneTree
## Callback-level save/import status review. Native cancellation is a separate
## witness; explicitly injected late signals are observations, not engine races.
const Main = preload("res://main.gd")
const Graph = preload("res://core/synth_graph.gd")
var app
var checks := 0
var failures: Array[String] = []
var observations: Array = []
var prefix := "/tmp/xeno-dialog-status"
var base := "user://dialog-status-audit-%d" % OS.get_process_id()

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-prefix="): prefix = argument.trim_prefix("--output-prefix=")
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message)
	print("PASS " if ok else "FAIL ", message)

func digest(value) -> String:
	return var_to_bytes(value).hex_encode().sha256_text()

func state() -> Dictionary:
	return {"world": app.phenomena.timeline_digest(), "tape": digest(app.phenomena.timeline_data),
		"clocks": digest(app.bus.clocks), "paused": app.bus.paused,
		"source": app.dataset.manifest.revision, "camera": digest(app.camera.get_pose()),
		"graph": digest(app.synth.snapshot(app.bus)), "scene": app.preset_index,
		"authored": digest(app.phenomena.authored_snapshot())}

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	app = Main.new()
	root.add_child(app)
	app.set_process(false)
	app.ecology.set_process(false)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	app.bus.paused = true
	check(app.install_synth_patch(Graph.blank(app.preset_index, app.Catalogue.stable_id(app.presets[app.preset_index]))), "Status fixture installs an actual editable blank patch")
	check(app.phenomena.begin_timeline(), "Status fixture begins a genuine take")
	for tick in range(8): app.phenomena.step(app.bus.evaluate(0.0), app.bus, true)
	check(app.phenomena.stop_timeline(), "Status fixture seals eight recorded ticks")
	var retained := state()
	var panel = app.phenomena_panel
	var tape_path := base + "/take.json"
	panel.timeline_saving = true
	panel._timeline_file_selected(tape_path)
	check(FileAccess.file_exists(tape_path) and app.phenomena.timeline_path == ProjectSettings.globalize_path(tape_path)
		and app.ui.toast_label.text.begins_with("Saved numerical timeline") and app.ui.toast_label.text.contains(tape_path),
		"Successful timeline callback publishes only the path actually written")
	var original_bytes := FileAccess.get_sha256(tape_path)
	var original_path: String = app.phenomena.timeline_path
	panel._timeline_file_selected(base + "/missing-directory/failed.json")
	check(app.ui.toast_label.text.begins_with("Timeline not saved") and not app.phenomena.timeline_error.is_empty()
		and app.phenomena.timeline_path == original_path and FileAccess.get_sha256(tape_path) == original_bytes,
		"Failed timeline save retains the previous file/path and reports failure")
	check(state() == retained, "Timeline save success and failure do not mutate the world or tape")
	observations.append({"case": "timeline-save-failure", "message": app.ui.toast_label.text,
		"previous_path": original_path, "path_after": app.phenomena.timeline_path, "error": app.phenomena.timeline_error})
	var scene_path := base + "/composition.json"
	app._composition_saving = true
	app._composition_dialog.file_selected.emit(scene_path)
	check(FileAccess.file_exists(scene_path) and app.ui.toast_label.text.begins_with("Saved composition"),
		"Composition callback reports success after writing the chosen document")
	var scene_bytes := FileAccess.get_sha256(scene_path)
	app._composition_dialog.file_selected.emit(base + "/missing-directory/composition.json")
	check(app.ui.toast_label.text.begins_with("Could not") and FileAccess.get_sha256(scene_path) == scene_bytes
		and state() == retained, "Failed composition save reports failure and retains previous bytes/world")
	var patch_path := base + "/patch.json"
	app.synth_panel.importing = false
	app.synth_panel.dialog.file_selected.emit(patch_path)
	check(FileAccess.file_exists(patch_path) and app.synth_panel.status.text == "Saved patch.json",
		"Synth callback reports the actual saved basename")
	var patch_bytes := FileAccess.get_sha256(patch_path)
	app.synth_panel.dialog.file_selected.emit(base + "/missing-directory/patch.json")
	check(app.synth_panel.status.text == "Patch save refused." and FileAccess.get_sha256(patch_path) == patch_bytes
		and state() == retained, "Failed patch save reports refusal without changing graph or world")
	app._composition_saving = false
	app._composition_dialog.file_selected.emit(base + "/missing-composition.json")
	check(state() == retained and not app.ui.toast_label.text.begins_with("Saved"),
		"Missing composition callback keeps every current-world signature")
	app.synth_panel.importing = true
	app.synth_panel.dialog.file_selected.emit(base + "/missing-patch.json")
	check(state() == retained and app.synth_panel.status.text.contains("current patch retained"),
		"Missing Synth callback reports retained current patch and preserves all state")
	app._file_dialog.file_selected.emit(base + "/missing-source.json")
	check(state() == retained and app.ui.toast_label.text.begins_with("Source refused"),
		"Missing source callback refuses before changing source/world")
	panel.timeline_saving = false
	panel._timeline_file_selected(base + "/missing-timeline.json")
	var deadline := Time.get_ticks_msec() + 5000
	while app.phenomena.timeline_busy() and Time.get_ticks_msec() < deadline: await process_frame
	check(not app.phenomena.timeline_busy() and state() == retained and app.phenomena.timeline_path == original_path
		and app.ui.toast_label.text.begins_with("Timeline refused"),
		"Missing timeline finishes its managed check with failure and retained world/tape/path")
	# A deliberately injected post-cancel signal demonstrates the boundary's
	# assumptions. Stock native cancellation did not emit such a signal.
	panel.timeline_saving = true
	panel.timeline_dialog.hide()
	panel.timeline_dialog.canceled.emit()
	var late_path := base + "/injected-after-cancel.json"
	panel.timeline_dialog.file_selected.emit(late_path)
	observations.append({"case": "artificial-post-cancel-file-selected", "dialog_visible": panel.timeline_dialog.visible,
		"file_written": FileAccess.file_exists(late_path), "message": app.ui.toast_label.text,
		"scope": "Explicit signal fault injection only; no native FileDialog race is asserted."})
	var changed_index: int = app.Catalogue.index_of(app.presets, "phenomena.vortex_lattice")
	app.apply_preset(changed_index)
	app.bus.paused = true
	var changed := state()
	panel.timeline_saving = true
	panel.timeline_dialog.file_selected.emit(base + "/injected-after-scene-change.json")
	observations.append({"case": "artificial-old-export-after-scene-change", "world_retained": state() == changed,
		"file_written": FileAccess.file_exists(base + "/injected-after-scene-change.json"),
		"message": app.ui.toast_label.text, "error": app.phenomena.timeline_error,
		"scope": "Direct late-callback injection after public apply_preset; modal keyboard did not produce such a scene change."})
	var receipt := {"suite": "dialog-status-callback-audit", "source": "40b646b0b298086b8e6dd568b7c45a669130cb2f",
		"status": "PASS" if failures.is_empty() else "FAIL", "checks": checks, "passed": checks - failures.size(),
		"failures": failures, "observations": observations,
		"scope": "Actual Main/panel save and import callback results with isolated files. Late signals are explicitly artificial observations, not evidence of native callbacks after cancellation."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t", true, true)); file.close()
	print("DIALOG_STATUS_AUDIT_RESULT ", JSON.stringify(receipt))
	app.free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
