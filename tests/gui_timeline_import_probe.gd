extends "gui_timeline_probe.gd"
## Native file-dialog entry and cancellation while the maximum file validates.
const Runtime = preload("res://phenomena/runtime.gd")
const Timeline = preload("res://phenomena/timeline_store.gd")
const Fixtures = preload("timeline_fixture_support.gd")
var import_frames := 0
var probe_files: Array = []
var observations: Dictionary = {}

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Timeline import graphical qualification requires a real display")
		quit(2)
		return
	clipboard_before = DisplayServer.clipboard_get()
	var reference: String = get_script().resource_path.get_base_dir().path_join("fixtures/living-worlds-004-linux.json")
	var base: Dictionary = Runtime.prepare_timeline_file(reference).data
	saved_path = ProjectSettings.globalize_path(prefix + "-maximum.json")
	probe_files.append(saved_path)
	check(Timeline.write(saved_path, Fixtures.maximum(base)).ok, "Maximum 20,000-event fixture writes an actual bounded JSON file")
	observations.file_bytes = FileAccess.get_file_as_bytes(saved_path).size()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	root.grab_focus()
	await frames(5)
	var source_revision: String = app.dataset.manifest.revision
	observations.initial_composition = app.presets[app.preset_index].stable_id
	observations.initial_phenomena_active = app.phenomena.active
	await key(KEY_F8)
	if not app.bus.paused: await key(KEY_SPACE)
	# Fixture setup establishes an existing tape; this probe's native scope is
	# file import/cancel. Native recording has its own independent GUI suite.
	if app.phenomena.timeline_available():
		app.phenomena.begin_timeline()
		app.phenomena.step({}, app.bus, true)
		app.phenomena.stop_timeline()
	app.phenomena_panel.refresh()
	var original: PackedByteArray = world_state()
	process_frame.connect(func():
		if is_instance_valid(app) and app.phenomena.timeline_importing: import_frames += 1)
	var import_button: Button = app.phenomena_panel.timeline_import
	check(await expose(import_button), "Native wheel input exposes the Import timeline control")
	await click(import_button.get_global_rect().get_center())
	await enter_path(app.phenomena_panel.timeline_dialog, saved_path)
	check(app.phenomena.timeline_importing and app.phenomena_panel.timeline_cancel.text == "Cancel import",
		"Native filename entry returns to a visible cancellable validation state")
	check(world_state() == original, "The visible original world and tape remain intact while validation runs")
	var cancel: Button = app.phenomena_panel.timeline_cancel
	check(cancel.is_visible_in_tree() and not cancel.disabled, "Cancel import is available through its parent controls before the maximum file is validated")
	await click(cancel.get_global_rect().get_center())
	check(not app.phenomena.timeline_busy() and world_state() == original,
		"Actual Cancel import pointer input discards the request without replacing the world")
	check(import_frames > 0, "Native frames are presented while the maximum file is being checked")
	observations.frames_before_cancel = import_frames
	var deadline := Time.get_ticks_msec() + 30000
	while (app.phenomena.timeline_import_cleanup_pending() or import_button.disabled) and Time.get_ticks_msec() < deadline:
		await frames(1)
	check(not app.phenomena.timeline_import_cleanup_pending() and not import_button.disabled,
		"Cancelled validation is reaped and the ordinary import control becomes available again")
	import_frames = 0
	await click(import_button.get_global_rect().get_center())
	await enter_path(app.phenomena_panel.timeline_dialog, saved_path)
	deadline = Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_importing and Time.get_ticks_msec() < deadline:
		await frames(1)
	check(app.phenomena.timeline_replaying and app.phenomena.recipe.id == "estuary_succession"
		and app.phenomena.timeline_data.events.size() == 20000,
		"Completed background validation opens the recorded catalogue composition on the main thread")
	observations.frames_before_commit = import_frames
	observations.validation_usec = app.phenomena.timeline_import_validation_usec
	observations.scene_prepare_usec = app.scene_prepare_usec
	await click(cancel.get_global_rect().get_center())
	check(app.phenomena.timeline_result == "cancelled" and app.bus.paused,
		"The maximum validated tape transitions to the existing cancellable replay path")
	check(not app.phenomena_panel.timeline_note.text.contains("Verified"),
		"A cancelled synthetic maximum envelope makes no numerical verification claim")
	var malformed := base.duplicate(true)
	malformed.engine = "x".repeat(4096)
	var invalid_path := ProjectSettings.globalize_path(prefix + "-long-engine.json")
	probe_files.append(invalid_path)
	check(Timeline.write(invalid_path, malformed).ok, "Long incompatible-engine fixture is bounded and readable")
	var retained := world_state()
	await click(import_button.get_global_rect().get_center())
	await enter_path(app.phenomena_panel.timeline_dialog, invalid_path)
	deadline = Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_importing and Time.get_ticks_msec() < deadline:
		await frames(1)
	await frames(2)
	check(world_state() == retained and not app.phenomena.timeline_error.is_empty(),
		"Native malformed import retains the selected scene, partial world and previous tape")
	check(app.phenomena.timeline_error.length() <= 384 and app.ui.toast_label.text.length() <= 416
		and app.phenomena_panel.timeline_note.size.y < 320,
		"An imported 4096-character identifier cannot expand the visible error beyond the rail")
	observations.error_characters = app.phenomena.timeline_error.length()
	observations.note_height = app.phenomena_panel.timeline_note.size.y
	check(app.dataset.manifest.revision == source_revision, "All file operations preserve the immutable scientific source")
	await capture(prefix + "-retained.png")
	await finish(source_revision)

func world_state() -> PackedByteArray:
	return var_to_bytes([app.preset_index, app.phenomena.timeline_digest(), app.phenomena.authored_snapshot(),
		app.phenomena.timeline_data, app.phenomena.timeline_path, app.bus.paused])

func enter_path(dialog: FileDialog, path: String) -> void:
	check(dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE, "An ordinary open-file dialog receives the import path")
	dialog.get_line_edit().grab_focus()
	await frames(1)
	await key(KEY_A, true)
	DisplayServer.clipboard_set(path)
	await key(KEY_V, true)
	check(dialog.get_line_edit().text == path, "Native keyboard paste reaches the file-name control")
	# Inspect the very next visible frame. Extra post-entry waits would obscure
	# whether cancellation was available while the bounded worker was alive.
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = pressed
		Input.parse_input_event(event)
		input_events += 1
	await frames(1)

func finish(source_revision: String) -> void:
	var receipt := {"suite": "graphical-timeline-import", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"source_revision": source_revision, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "platform": OS.get_name(), "observations": observations,
		"scope": "Native file-dialog keyboard entry and Cancel pointer controls with maximum bounded file. Synthetic maximum digest not executed; software Vulkan, no physical owner acceptance or hard frame-time guarantee."}
	var output := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	if output != null:
		output.store_string(JSON.stringify(receipt, "\t", true, true))
		output.close()
	DisplayServer.clipboard_set(clipboard_before)
	app.free()
	for path in probe_files:
		for suffix in ["", ".tmp", ".bak"]: DirAccess.remove_absolute(path + suffix)
	await frames(2)
	print("TIMELINE_IMPORT_GUI_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
