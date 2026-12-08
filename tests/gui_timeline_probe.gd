extends SceneTree
## Native pointer recording controls and keyboard file-dialog roundtrip. The
## file edit receives explicit focus; every edit/commit uses input dispatch.
var app
var checks := 0
var failures: Array[String] = []
var prefix := "user://gui-timeline"
var input_events := 0
var last_click_hold_usec := 0
var interaction_trace: Array = []
var clipboard_before := ""
var saved_path := ""

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-prefix="): prefix = argument.trim_prefix("--output-prefix=")
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ", label)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Timeline graphical qualification requires a real display")
		quit(2)
		return
	clipboard_before = DisplayServer.clipboard_get()
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	root.grab_focus()
	await frames(6)
	var source_revision: String = app.dataset.manifest.revision
	await key(KEY_F8)
	check(app.ui.tabs.current_tab == app.ui.tabs.get_node("Phenomena").get_index(), "F8 opens the ordinary Phenomena panel")
	if str(app.phenomena.recipe.get("id", "")) != "estuary_succession":
		if not await choose(app.phenomena_panel.gallery, 12):
			await finish(source_revision)
			return
	if not app.bus.paused: await key(KEY_SPACE)
	check(app.bus.paused, "Shared transport pauses before the authoring take")
	var record: Button = app.phenomena_panel.timeline_record
	check(await expose(record), "Wheel input exposes the timeline controls in the rail")
	await click(record.get_global_rect().get_center())
	check(app.phenomena.timeline_recording and not app.bus.paused, "Record/reset pointer click starts a new numerical take and resumes transport")
	var point: Vector2 = app.camera.unproject_position(Vector3(-0.5, 0.4, 0.0))
	check(not app.ui.owns_point(point), "The recorded intervention point lies outside the panel")
	await click(point)
	await frames(60)
	await click(record.get_global_rect().get_center())
	check(not app.phenomena.timeline_recording and app.phenomena.timeline_data.has("digest"), "Stop recording pointer click captures final digests")
	if not app.bus.paused: await key(KEY_SPACE)
	var expected: Array = app.phenomena.timeline_data.get("digest", []).duplicate()
	check(app.phenomena.timeline_data.get("events", []).size() > 20 and app.phenomena.timeline_data.final.gestures.size() == 1,
		"The native take contains evolving ticks and the actual viewport stroke")
	var export_button: Button = app.phenomena_panel.timeline_export
	check(await expose(export_button), "Wheel input exposes Export timeline")
	await click(export_button.get_global_rect().get_center())
	var dialog: FileDialog = app.phenomena_panel.timeline_dialog
	check(dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE, "Export opens a real save-file dialog")
	saved_path = ProjectSettings.globalize_path(prefix + "-%d-timeline.json" % OS.get_process_id())
	await filename(dialog, saved_path)
	check(not dialog.visible and FileAccess.file_exists(saved_path), "Keyboard filename entry saves the selected timeline path")
	if not FileAccess.file_exists(saved_path):
		await capture(prefix + "-file-failure.png")
		await finish(source_revision)
		return
	check(app.phenomena.timeline_path == saved_path, "The panel reports the saved file location")
	var replay: Button = app.phenomena_panel.timeline_replay
	check(await expose(replay), "Replay action remains accessible after export")
	await click(replay.get_global_rect().get_center())
	var preparation_deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_preparing_replay and Time.get_ticks_msec() < preparation_deadline:
		await frames(1)
	check(app.phenomena.timeline_replaying and app.bus.paused, "Replay pointer click starts bounded reconstruction with transport held")
	check(app.phenomena_panel.gallery.disabled and app.phenomena_panel.tools.disabled,
		"Conflicting scene and authoring controls are visibly disabled during replay")
	var cancel: Button = app.phenomena_panel.timeline_cancel
	check(cancel.visible and not cancel.disabled, "Cancel replay is immediately available")
	await click(cancel.get_global_rect().get_center())
	check(not app.phenomena.timeline_replaying and app.phenomena.timeline_result == "cancelled" and app.bus.paused,
		"Cancel pointer click stops reconstruction and labels its partial state")
	if not await choose(app.phenomena_panel.gallery, 0):
		await finish(source_revision)
		return
	check(app.phenomena.recipe.id == "vortex_lattice", "A different inherited composition opens before import")
	var import_button: Button = app.phenomena_panel.timeline_import
	check(await expose(import_button), "Import timeline remains discoverable in another scene")
	await click(import_button.get_global_rect().get_center())
	check(dialog.visible and dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE, "Import opens a real open-file dialog")
	await filename(dialog, saved_path)
	var import_deadline := Time.get_ticks_msec() + 30000
	while app.phenomena.timeline_importing and Time.get_ticks_msec() < import_deadline:
		await frames(1)
	check(not dialog.visible and app.phenomena.recipe.id == "estuary_succession", "Keyboard file import selects the recorded catalogue composition")
	var max_frames: int = app.phenomena.timeline_data.get("events", []).size() + 8
	for index in range(max_frames):
		if not app.phenomena.timeline_replaying: break
		await frames(1)
	check(app.phenomena.timeline_result == "match" and app.phenomena.timeline_digest() == expected,
		"Imported native take reconstructs matching field, living and optical digests")
	check(app.bus.paused and not app.phenomena_panel.gallery.disabled and app.phenomena_panel.timeline_note.text.contains("Verified"),
		"Completed replay stays paused and re-enables authoring with visible verification")
	check(app.dataset.manifest.revision == source_revision, "Recording, file dialogs and replay preserve the exact scientific source")
	await capture(prefix + "-verified.png")
	await finish(source_revision)

func filename(dialog: FileDialog, value: String) -> void:
	# Explicit focus avoids assumptions about platform-specific native dialog
	# focus order. Text still traverses the production clipboard/key input path.
	dialog.get_line_edit().grab_focus()
	await frames(1)
	await key(KEY_A, true)
	DisplayServer.clipboard_set(value)
	await key(KEY_V, true)
	check(dialog.get_line_edit().text == value, "Native keyboard paste reaches the file-name control")
	await key(KEY_ENTER)
	await frames(2)

func finish(source_revision: String) -> void:
	var receipt := {"suite": "graphical-timeline-authoring", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures,
		"input_events": input_events, "source_revision": source_revision,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"platform": OS.get_name(), "timeline": app.phenomena.metrics().timeline,
		"scope": "Native pointer controls and keyboard file entry with explicit dialog-field focus; software Vulkan, no physical owner acceptance."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(receipt, "\t", true, true))
		file.close()
	DisplayServer.clipboard_set(clipboard_before)
	if not saved_path.is_empty() and FileAccess.file_exists(saved_path): DirAccess.remove_absolute(saved_path)
	print("PHENOMENA_TIMELINE_GUI_RESULT ", JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func expose(control: Control) -> bool:
	var parent: Node = control.get_parent()
	while parent != null and not parent is ScrollContainer: parent = parent.get_parent()
	if not parent is ScrollContainer: return control.is_visible_in_tree()
	var scroll: ScrollContainer = parent
	for attempt in range(80):
		var area := scroll.get_global_rect().grow(-8.0)
		var point := control.get_global_rect().get_center()
		if area.has_point(point): return true
		var position := Vector2(scroll.get_global_rect().end.x-4.0,area.get_center().y)
		var direction := MOUSE_BUTTON_WHEEL_DOWN if point.y>area.end.y else MOUSE_BUTTON_WHEEL_UP
		await motion(position)
		mouse_event(position,direction,true,4.0 if absf(point.y-area.get_center().y)>350 else 1.0)
		mouse_event(position,direction,false)
		await frames(1)
	return false

func choose(control: OptionButton, index: int) -> bool:
	check(index >= 0 and index < control.item_count,"Requested menu option exists")
	if index < 0 or index >= control.item_count: return false
	var visible_control := await expose(control)
	check(visible_control,"Actual wheel input exposes option control")
	if not visible_control: return false
	await click(control.get_global_rect().get_center())
	var popup := control.get_popup()
	check(popup.visible,"Actual pointer opens option popup")
	interaction_trace.append({"target":control.get_meta("target",""),"requested":index,
		"popup_visible":popup.visible,"click_hold_usec":last_click_hold_usec,"rect":str(control.get_global_rect())})
	if not popup.visible:
		await capture(prefix+"-menu-failure.png")
		return false
	for attempt in range(control.item_count+3):
		if popup.get_focused_item() == index: break
		await key(KEY_DOWN if popup.get_focused_item()<index else KEY_UP)
	await key(KEY_ENTER)
	await frames(2)
	check(control.selected == index,"Actual keyboard commits option selection")
	return control.selected == index

func key(code: Key, control: bool = false, shift: bool = false) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = control
		event.shift_pressed = shift
		event.pressed = pressed
		Input.parse_input_event(event)
		input_events += 1
		await frames(1)

func motion(point: Vector2, relative: Vector2 = Vector2.ZERO, buttons: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_screen_transform()*point
	event.global_position = event.position
	event.relative = relative
	event.button_mask = buttons
	Input.parse_input_event(event)
	input_events += 1
	await frames(1)

func mouse_event(point: Vector2, code: MouseButton, pressed: bool, factor: float = 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.get_screen_transform()*point
	event.global_position = event.position
	event.button_index = code
	event.pressed = pressed
	event.factor = factor
	event.button_mask = (MOUSE_BUTTON_MASK_LEFT if code == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_MIDDLE if code == MOUSE_BUTTON_MIDDLE else 0) if pressed else 0
	Input.parse_input_event(event)
	input_events += 1

func click(point: Vector2) -> void:
	await motion(point)
	var start := Time.get_ticks_usec()
	mouse_event(point,MOUSE_BUTTON_LEFT,true)
	mouse_event(point,MOUSE_BUTTON_LEFT,false)
	last_click_hold_usec = Time.get_ticks_usec()-start
	await frames(2)

func frames(count: int) -> void:
	for i in range(count): await process_frame

func capture(path: String) -> Image:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(not image.is_empty() and image.save_png(path) == OK,"Graphical evidence saved: "+path.get_file())
	return image

