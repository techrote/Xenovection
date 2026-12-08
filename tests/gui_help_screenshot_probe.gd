extends "gui_scene_browser_probe.gd"
## Actual F12 success/failure and context-specific Help, preserving both
## workspace shortcut policies and keyboard reading controls.
var observations: Dictionary = {}

func captures() -> Array:
	var found: Array = []
	for name in DirAccess.get_files_at(OS.get_user_data_dir()):
		if name.begins_with("capture-") and name.ends_with(".png"): found.append(name)
	found.sort()
	return found

func _run() -> void:
	if DisplayServer.get_name() == "headless": quit(2); return
	root.gui_embed_subwindows = true
	root.size = Vector2i(1000, 650)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.bus.paused = true
	app.ecology.paused = true
	await frames(5)
	var before_files := captures()
	# Two fresh key presses before the next draw expose second-resolution
	# filename collisions without relying on an arbitrary wall-clock delay.
	for capture_index in range(2):
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_F12
			event.physical_keycode = KEY_F12
			event.window_id = root.get_window_id()
			event.pressed = pressed
			Input.parse_input_event(event)
			input_events += 1
	await frames(3)
	var after_files := captures()
	var success_message: String = app.ui.toast_label.text
	check(after_files.size() - before_files.size() == 2, "Two immediate F12 requests retain two distinct default screenshot files")
	check(after_files.size() > before_files.size() and success_message.begins_with("Saved screenshot · ")
		and success_message.contains(OS.get_user_data_dir()), "Actual F12 reports the full successfully written screenshot path")
	var success_path: String = OS.get_user_data_dir().path_join(str(after_files.back())) if not after_files.is_empty() else ""
	var original_hash := FileAccess.get_sha256(success_path) if not success_path.is_empty() else ""
	var loaded := Image.load_from_file(success_path) if not success_path.is_empty() else Image.new()
	check(not loaded.is_empty(), "Actual F12 output decodes as a complete native PNG")
	observations.screenshot_success = {"files": after_files, "message": success_message, "directory": OS.get_user_data_dir(),
		"pixels": [loaded.get_width(), loaded.get_height()]}
	# A destination occupied by a directory is a portable final-install fault,
	# unlike moving a live user directory with Windows log files held open.
	var blocked := OS.get_user_data_dir().path_join("screenshot-destination-directory")
	DirAccess.make_dir_recursive_absolute(blocked)
	await app._capture(blocked)
	await frames(2)
	var failed_message: String = app.ui.toast_label.text
	check(failed_message.begins_with("Screenshot not saved · ") and failed_message.contains(blocked)
		and failed_message != success_message, "A refused screenshot visibly replaces the preceding Saved toast")
	check(DirAccess.dir_exists_absolute(blocked) and FileAccess.get_sha256(success_path) == original_hash,
		"A refused screenshot retains the occupied destination and earlier complete PNG")
	observations.screenshot_failure = {"message_before": success_message, "message_after": failed_message,
		"scope": "Actual Main capture to a directory-occupied destination; native F12 itself is exercised above."}
	await capture("-screenshot-feedback")
	app.set_workspace("planar")
	app.ecology.paused = true
	await frames(3)
	await key(KEY_F1)
	var help = app.instrument_help
	check(help.visible and help._heading.text == "PLANAR ECOLOGY", "F1 identifies the planar workspace in its visible guide heading")
	var text: String = help._guide.text
	check(text.contains("ecosystem-configuration.json") and text.contains("restarts the current authored ecology configuration")
		and text.contains("inactive in this planar workspace") and not text.contains("save and recall the authored composition"),
		"Planar Help explains its actual save/reset scope and inactive F8/F12 shortcuts")
	check(help._scroll.has_focus(), "Workspace-specific Help still opens with keyboard reading focus")
	await key(KEY_END, help)
	var bar: VScrollBar = help._scroll.get_v_scroll_bar()
	check(help._scroll.scroll_vertical == maxi(0, ceili(bar.max_value - bar.page)), "End reaches the current guide's last available content")
	await key(KEY_HOME, help)
	check(help._scroll.scroll_vertical == 0, "Home returns the planar guide to its first section")
	check(root.get_visible_rect().encloses(Rect2(Vector2(help.position), Vector2(help.size))),
		"Planar Help remains within its logical viewport")
	await capture("-planar-help")
	await key(KEY_ESCAPE, help)
	await key(KEY_F8)
	check(app.workspace_mode == "planar" and not app.ui.visible, "Planar F8 remains inactive as the guide now states")
	await key(KEY_F5)
	check(FileAccess.file_exists("user://ecosystem-configuration.json"), "Planar F5 still saves its established configuration file")
	observations.planar = {"guide": text, "message": app.ecology.message.text, "configuration_exists": FileAccess.file_exists("user://ecosystem-configuration.json")}
	await key(KEY_ESCAPE)
	await key(KEY_F1)
	check(app.workspace_mode == "instrument" and help.visible and help._heading.text == "PLAY THE INSTRUMENT"
		and help._guide.text == help._instrument_text, "Returning to the instrument restores its original guide and bindings")
	await key(KEY_ESCAPE, help)
	await key(KEY_F8)
	check(app.ui.visible and app.ui.tabs.current_tab == app.ui.tabs.get_node("Phenomena").get_index(),
		"Instrument F8 still opens the ordinary Phenomena rail")
	var receipt := {"suite": "native-help-screenshot", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"observations": observations, "renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"requested_window": [1000, 650], "actual_window": [root.size.x, root.size.y],
		"scope": "Native key dispatch, actual screenshot encoding/write feedback and planar/instrument Help. Portable directory-conflict failure, software-device evidence only."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t", true, true)); file.close()
	print("HELP_SCREENSHOT_GUI_RESULT ", JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)
