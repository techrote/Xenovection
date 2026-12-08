extends "gui_scene_browser_probe.gd"
## Keyboard catalogue traversal and actual popup layout at the minimum window.
var observations: Dictionary = {}

func capture(suffix: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if not observations.has("captured_viewports"):
		observations.captured_viewports = {}
	observations.captured_viewports[suffix] = [image.get_width(), image.get_height()]
	check(not image.is_empty() and image.save_png(prefix + suffix + ".png") == OK, "Rendered capture saved: " + suffix)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	root.gui_embed_subwindows = true
	root.size = Vector2i(1000, 650)
	preferences_path = "user://gui-scene-browser-keyboard-favourites.json"
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.bus.paused = true
	var browser = app.scene_browser
	browser.library.storage_path = preferences_path
	browser.library.favourites.clear()
	await frames(5)
	var original_index: int = app.preset_index
	var original_source: String = app.dataset.manifest.revision
	var original_pose: Dictionary = app.camera.get_pose()
	await key(KEY_B)
	check(root.size == Vector2i(1000, 650) and browser.visible and browser.search.has_focus(),
		"The root window reports its requested 1000×650 extent and B opens keyboard search")
	var surface := Rect2(Vector2.ZERO, Vector2(browser.size))
	var controls: Array = [browser.search, browser.category, browser.favourites_only, browser.results,
		browser.favourite_button, browser.launch_button, browser.count_label, browser.status]
	for control in controls:
		check(surface.encloses(control.get_global_rect()),
			"Catalogue control fits within the minimum-width popup: " + str(control.get_meta("target", control.get_class())))
	await type_text("estuary", browser)
	check(browser.results.item_count == 2, "Keyboard search finds both estuary scenes")
	# Filtering preserves the current scene when it matches. A launcher may
	# start on the second estuary, so normalize through real keyboard input.
	await key(KEY_UP, browser)
	var first: String = browser.selected_entry().id
	await key(KEY_DOWN, browser)
	check(browser.search.has_focus() and browser.selected_entry().id != first,
		"Down browses a different matching result while search retains focus")
	await key(KEY_UP, browser)
	check(browser.selected_entry().id == first, "Up returns to the previous matching result")
	await key(KEY_TAB, browser)
	check(browser.category.has_focus(), "Tab reaches the category selector from search")
	await key(KEY_ENTER, browser)
	var menu: PopupMenu = browser.category.get_popup()
	check(menu.visible, "Enter opens the category menu through keyboard input")
	for step in range(browser.category.item_count + 1):
		if menu.get_focused_item() == browser.category.item_count - 1: break
		await key(KEY_DOWN, menu)
	await key(KEY_ENTER, menu)
	check(browser.category.selected == browser.category.item_count - 1 and browser.results.item_count == 2,
		"Keyboard menu navigation commits the Fields and living-worlds category")
	await key(KEY_TAB, browser)
	check(browser.favourites_only.has_focus(), "Tab reaches the favourites-only checkbox")
	await key(KEY_SPACE, browser)
	check(browser.favourites_only.button_pressed and browser.results.item_count == 0
		and browser.launch_button.disabled, "Space toggles an empty favourites filter into a safe disabled result")
	await key(KEY_SPACE, browser)
	check(not browser.favourites_only.button_pressed and browser.results.item_count == 2,
		"The keyboard can recover from the empty favourites filter")
	await key(KEY_TAB, browser)
	check(browser.results.has_focus(), "Tab reaches the matching result list")
	await key(KEY_DOWN, browser)
	var selected: String = browser.selected_entry().id
	await key(KEY_TAB, browser)
	check(browser.favourite_button.has_focus(), "Tab reaches the selected result's favourite action")
	await key(KEY_SPACE, browser)
	check(browser.library.is_favourite(selected), "Space saves the selected scene as a favourite")
	await key(KEY_TAB, browser)
	check(browser.launch_button.has_focus(), "Tab reaches Open scene")
	check(app.preset_index == original_index and app.dataset.manifest.revision == original_source
		and app.camera.get_pose() == original_pose,
		"Keyboard browsing, filters and favourites do not reset or move the playing scene")
	await capture("-minimum-keyboard")
	await key(KEY_ENTER, browser)
	check(not browser.visible and app.presets[app.preset_index].stable_id == selected,
		"Enter on the keyboard-focused Open action loads the selected stable scene identity")
	app.bus.paused = true
	await key(KEY_B)
	check(browser.search.has_focus(), "Reopening returns keyboard focus to search")
	await type_text("unmatched keyboard query 971", browser)
	await key(KEY_ENTER, browser)
	check(browser.visible and browser.launch_button.disabled and app.presets[app.preset_index].stable_id == selected,
		"Enter cannot launch an empty keyboard query")
	await key(KEY_ESCAPE, browser)
	check(not browser.visible, "Escape returns from the minimum-width catalogue")
	await key(KEY_F1)
	var help = app.instrument_help
	check(help.visible, "F1 reaches the in-app guide at minimum width")
	var scroll: ScrollContainer = help.get_child(0).get_child(0).get_child(1)
	var before_scroll: int = scroll.scroll_vertical
	check(scroll.has_focus(), "Help opens with its reading area focused for keyboard scrolling")
	await key(KEY_PAGEDOWN, help)
	var page_down: int = scroll.scroll_vertical
	check(page_down > before_scroll, "Page Down reveals the offscreen guide content")
	await key(KEY_PAGEUP, help)
	check(scroll.scroll_vertical == 0, "Page Up returns to the guide's beginning")
	await key(KEY_END, help)
	var bottom: int = ceili(scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page)
	check(scroll.scroll_vertical == bottom and bottom > 0, "End reaches the final guide section")
	await key(KEY_HOME, help)
	check(scroll.scroll_vertical == 0, "Home restores the start of the guide")
	await key(KEY_DOWN, help)
	var line_down: int = scroll.scroll_vertical
	await key(KEY_UP, help)
	check(line_down > 0 and scroll.scroll_vertical == 0, "Arrow keys provide reversible small reading steps")
	await key(KEY_TAB, help)
	var close_focused: bool = help.gui_get_focus_owner() is Button
	await key(KEY_TAB, help)
	check(close_focused and scroll.has_focus(), "Tab cycles between the Close action and keyboard reading area")
	await key(KEY_END, help)
	observations.help_keyboard = {"before_scroll": before_scroll, "after_page_down": page_down,
		"end_position": scroll.scroll_vertical,
		"scroll_focus_mode": scroll.focus_mode, "focus_owner": str(help.gui_get_focus_owner()),
		"scrollbar_focus_mode": scroll.get_v_scroll_bar().focus_mode,
		"scroll_max": scroll.get_v_scroll_bar().max_value, "scroll_page": scroll.get_v_scroll_bar().page}
	await capture("-minimum-help")
	await key(KEY_ESCAPE, help)
	check(not help.visible and app.dataset.manifest.revision == original_source,
		"Escape returns from help without changing the immutable scientific source")
	observations.requested_window = [1000, 650]
	observations.actual_window = [root.size.x, root.size.y]
	observations.physical_window = observations.actual_window.duplicate()
	observations.logical_viewport = [root.get_visible_rect().size.x, root.get_visible_rect().size.y]
	observations.popup_size = [browser.size.x, browser.size.y]
	var receipt := {"suite": "graphical-scene-browser-keyboard", "status": "PASS" if failures.is_empty() else "FAIL",
		"checks": checks, "passed": checks - failures.size(), "failures": failures, "input_events": input_events,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"observations": observations, "scope": "Actual keyboard search, category, favourites, result navigation and activation with a requested 1000×650 native window; reported window and captured viewport extents are separate. Includes focused guide Page Up/Down, Home/End, arrows, Tab cycle and Escape."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t", true, true))
	file.close()
	for suffix in ["", ".bak", ".tmp"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(preferences_path + suffix))
	app.free()
	await frames(2)
	print("SCENE_BROWSER_KEYBOARD_GUI_RESULT ", JSON.stringify(receipt))
	quit(0 if failures.is_empty() else 1)
