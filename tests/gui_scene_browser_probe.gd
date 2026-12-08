extends SceneTree
## Real graphical input covers the new modal catalogue and guards against
## shortcuts leaking from its text field into the playing instrument.
var app
var checks := 0
var failures: Array[String] = []
var input_events := 0
var prefix := "user://gui-scene-browser"
var preferences_path := "user://gui-scene-browser-favourites.json"


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-prefix="): prefix = argument.trim_prefix("--output-prefix=")
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
	print("PASS " if condition else "FAIL ", message)


func frames(count: int = 2) -> void:
	for frame in range(count): await process_frame


func key(code: Key, window: Window = root, control: bool = false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.window_id = window.get_window_id()
		event.ctrl_pressed = control
		event.pressed = pressed
		Input.parse_input_event(event)
		input_events += 1
		await frames(1)


func type_text(value: String, window: Window) -> void:
	await key(KEY_A, window, true)
	await key(KEY_BACKSPACE, window)
	for character in value:
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.window_id = window.get_window_id()
			event.pressed = pressed
			event.unicode = character.unicode_at(0)
			event.keycode = character.to_upper().unicode_at(0)
			Input.parse_input_event(event)
			input_events += 1
		await frames(1)
	await frames(2)


func click(control: Control, window: Window) -> void:
	var point := window.get_screen_transform() * control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.window_id = window.get_window_id()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	input_events += 1
	await frames(1)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.window_id = window.get_window_id()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		Input.parse_input_event(event)
		input_events += 1
	await frames(2)


func capture(suffix: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	check(not image.is_empty() and image.save_png(prefix + suffix + ".png") == OK, "Rendered capture saved: " + suffix)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.gui_embed_subwindows = true
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.vortex_lattice"))
	app.bus.paused = true
	var browser = app.scene_browser
	browser.library.storage_path = preferences_path
	browser.library.favourites.clear()
	await frames(5)
	var original_index: int = app.preset_index
	var original_source: String = app.dataset.manifest.revision
	var original_pose: Dictionary = app.camera.get_pose()
	await key(KEY_B)
	check(browser.visible and browser.search.has_focus(), "B opens the searchable scene catalogue and focuses search")
	await type_text("lantern marsh", browser)
	check(browser.results.item_count == 1 and browser.selected_entry().get("id") == "phenomena.lantern_marsh", "Typing selects the intended world without relying on picker order")
	check(app.preset_index == original_index and app.dataset.manifest.revision == original_source and app.camera.get_pose() == original_pose and not app.scientific,
		"Search text cannot leak scene, material, movement or scientific shortcuts")
	await capture("-catalogue")
	print("BROWSER_LAYOUT ", JSON.stringify({"window_size": str(browser.size), "favourite": str(browser.favourite_button.get_global_rect()),
		"search": str(browser.search.get_global_rect()), "transform": str(browser.get_screen_transform()), "window_id": browser.get_window_id()}))
	await click(browser.favourite_button, browser)
	check(browser.library.is_favourite("phenomena.lantern_marsh"), "Actual pointer adds the selected world to favourites")
	var saved = preload("res://convergence/scene_library.gd").new()
	saved.configure(app.presets)
	saved.storage_path = preferences_path
	check(saved.load_preferences() and saved.is_favourite("phenomena.lantern_marsh"), "Pointer favourite survives an independent file read")
	await click(browser.search, browser)
	await key(KEY_ENTER, browser)
	await frames(3)
	check(not browser.visible and app.presets[app.preset_index].stable_id == "phenomena.lantern_marsh", "Enter opens the selected stable scene identity")
	app.bus.paused = true
	var selected_index: int = app.preset_index
	await key(KEY_B)
	await type_text("no such composition 781", browser)
	check(browser.results.item_count == 0 and browser.launch_button.disabled, "Unmatched query displays an empty result with opening disabled")
	await key(KEY_ENTER, browser)
	check(browser.visible and app.preset_index == selected_index, "Enter on an empty result leaves the playing world intact")
	await type_text("", browser)
	print("BROWSER_EMPTY_QUERY ", JSON.stringify({"text": browser.search.text, "focus": browser.search.has_focus(), "rows": browser.results.item_count}))
	check(browser.results.item_count == 45, "Clearing search restores all inherited scenes")
	await click(browser.favourites_only, browser)
	check(browser.results.item_count == 1 and browser.selected_entry().get("id") == "phenomena.lantern_marsh", "Actual favourites filter shows the saved world")
	await click(browser.favourite_button, browser)
	check(browser.results.item_count == 0 and browser.launch_button.disabled, "Removing the last filtered favourite produces a safe empty state")
	await key(KEY_ESCAPE, browser)
	check(not browser.visible and app.preset_index == selected_index, "Escape closes browsing without resetting the current scene")
	await key(KEY_F1)
	check(app.instrument_help.visible, "F1 opens the in-app controls and history guide")
	await capture("-help")
	await key(KEY_ESCAPE, app.instrument_help)
	check(not app.instrument_help.visible, "Escape returns from help to the instrument")
	await key(KEY_H)
	await key(KEY_B)
	check(browser.visible and app.ui.clean_view, "Catalogue remains reachable from clean view")
	await key(KEY_ESCAPE, browser)
	check(app.ui.clean_view and not app.ui.root.visible, "Closing a modal preserves clean-view preference")
	await key(KEY_H)
	root.size = Vector2i(1000, 650)
	await frames(4)
	var header: Control = app.ui.preset_picker.get_parent()
	var viewport_width := root.get_visible_rect().size.x
	for child in header.get_children():
		if child is Control:
			var rectangle: Rect2 = child.get_global_rect()
			check(rectangle.position.x >= 0 and rectangle.end.x <= viewport_width + 1.0,
				"Header control remains reachable at the minimum window width: " + child.get_class())
	await capture("-compact-header")
	app.set_workspace("planar")
	await key(KEY_B)
	check(browser.visible, "Catalogue shortcut remains reachable in the planar ecology workspace")
	await key(KEY_ESCAPE, browser)
	await key(KEY_F1)
	check(app.instrument_help.visible, "Help shortcut remains reachable in the planar ecology workspace")
	await key(KEY_ESCAPE, app.instrument_help)
	app.set_workspace("instrument")
	check(app.dataset.manifest.revision == original_source, "Catalogue, help and favourites preserve immutable historical source")
	var receipt := {"suite": "graphical-scene-browser", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "failures": failures, "input_events": input_events,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"logical_viewport": [root.get_visible_rect().size.x, root.get_visible_rect().size.y], "build": app._build}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t"))
	file.close()
	for suffix in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(preferences_path + suffix))
	app.free()
	await frames(2)
	print("SCENE_BROWSER_GUI ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
