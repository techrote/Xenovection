extends "gui_scene_browser_probe.gd"
## Frozen-source exploratory native modal isolation witness. No product edits.
var cases: Array = []
var saved_scene_path := "user://scene.json"
var selected_callbacks: Array = []
var cancelled_callbacks: Array = []

func _digest(value) -> String:
	return var_to_bytes(value).hex_encode().sha256_text()

func _state() -> Dictionary:
	return {"paused": app.bus.paused, "clocks": _digest(app.bus.clocks),
		"clock_values": app.bus.clocks.duplicate(true), "world_ticks": app.phenomena.ticks,
		"world": app.phenomena.timeline_digest(), "authored": _digest(app.phenomena.authored_snapshot()),
		"scene": app.preset_index, "source": app.dataset.manifest.revision,
		"camera": _digest(app.camera.get_pose()), "pose": str(app.camera.get_pose()),
		"scientific": app.scientific, "workspace": app.workspace_mode,
		"synth": _digest(app.synth.snapshot(app.bus)), "selection": _digest(app.selection.get_visual_state()),
		"saved_scene": FileAccess.get_sha256(saved_scene_path) if FileAccess.file_exists(saved_scene_path) else "",
		"tab": app.ui.tabs.current_tab, "clean_view": app.ui.clean_view}

func _different(a: Dictionary, b: Dictionary) -> Array:
	var changed: Array = []
	for field in a:
		if a[field] != b[field]: changed.append(field)
	return changed

func _prepare() -> void:
	for popup in [app.scene_browser, app.instrument_help, app._file_dialog,
		app._composition_dialog, app.phenomena_panel.timeline_dialog, app.synth_panel.dialog]:
		popup.hide()
	app.apply_preset(app.Catalogue.index_of(app.presets, "phenomena.estuary_succession"))
	app.bus.paused = true
	app.set_parameter("phenomena.flow", 1.123)
	app.phenomena.begin_stroke("carve", Vector3(0.3, -0.4, 0.0), 0.63)
	app.phenomena.end_stroke()
	for step in range(8): app.phenomena.step(app.bus.evaluate(0.0), app.bus, true)
	app.camera.set_pose({"distance": 16.1, "yaw": 0.37, "pitch": 0.13})
	await frames(3)

func _dispatch(code: Key, window: Window, control: bool = false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = code if not control and int(code) >= 32 and int(code) < 127 else 0
		event.window_id = window.get_window_id()
		event.ctrl_pressed = control
		event.pressed = pressed
		Input.parse_input_event(event)
		input_events += 1
		await frames(2 if pressed else 1)

func _observe_keys(label: String, window: Window, keys: Array) -> void:
	var before := _state()
	var selected_before := selected_callbacks.size()
	var cancelled_before := cancelled_callbacks.size()
	var changes: Array = []
	var attempted := 0
	for code in keys:
		attempted += 1
		await _dispatch(code, window, code == KEY_Z)
		var after := _state()
		var changed := _different(before, after)
		if not changed.is_empty():
			changes.append({"key": OS.get_keycode_string(code), "changed": changed, "before": before, "after": after})
			break
	var observation := {"case": label, "keys_attempted": attempted,
		"before": before, "after": _state(), "changes": changes, "window_visible": window.visible,
		"window_id": window.get_window_id(), "focus_owner": str(window.gui_get_focus_owner()),
		"scheduled_ticks": app.instrument_clock.ticks}
	cases.append(observation)
	check(changes.is_empty(), "Modal input preserves exact world, clocks, camera, source and save state: " + label)
	await _dispatch(KEY_ESCAPE, window)
	await frames(8)
	observation.after_cancel = _state()
	observation.cancel_changes = _different(before, observation.after_cancel)
	observation.visible_after_cancel = window.visible
	observation.file_selected_callbacks = selected_callbacks.size() - selected_before
	observation.cancelled_callbacks = cancelled_callbacks.size() - cancelled_before
	check(not window.visible and observation.cancel_changes.is_empty() and selected_callbacks.size() == selected_before,
		"Escape closes the modal without deferred file selection or world changes: " + label)
	print("MODAL_CASE ", JSON.stringify(observation))

func _run() -> void:
	if DisplayServer.get_name() == "headless": quit(2); return
	root.gui_embed_subwindows = true
	root.size = Vector2i(1000, 650)
	app = load("res://main.tscn").instantiate()
	root.add_child(app)
	app.bus.paused = true
	await frames(5)
	for dialog in [app._file_dialog, app._composition_dialog, app.phenomena_panel.timeline_dialog, app.synth_panel.dialog]:
		dialog.file_selected.connect(func(path: String): selected_callbacks.append(path))
		dialog.canceled.connect(func(): cancelled_callbacks.append(str(dialog.name)))
	app.save_scene(saved_scene_path)
	var common: Array = [KEY_SPACE, KEY_SPACE, KEY_V, KEY_V, KEY_R, KEY_G, KEY_F, KEY_I,
		KEY_1, KEY_BRACKETRIGHT, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_Z]
	await _prepare()
	app.handle_action("scene_browser")
	await frames(2)
	await _observe_keys("catalogue search", app.scene_browser, common)
	await _prepare()
	app.handle_action("scene_browser")
	app.scene_browser.results.grab_focus()
	await frames(2)
	await _observe_keys("catalogue result list", app.scene_browser, common)
	await _prepare()
	app.handle_action("help")
	await frames(2)
	await _observe_keys("Help reading area", app.instrument_help, common)
	await _prepare()
	app.phenomena_panel._open_timeline_dialog(false)
	app.phenomena_panel.timeline_dialog.get_line_edit().grab_focus()
	await frames(2)
	await _observe_keys("timeline import filename", app.phenomena_panel.timeline_dialog, common)
	await _prepare()
	app._open_composition_dialog(true)
	app._composition_dialog.get_line_edit().grab_focus()
	await frames(2)
	await _observe_keys("composition save filename", app._composition_dialog, common)
	await _prepare()
	app.handle_action("import")
	app._file_dialog.get_line_edit().grab_focus()
	await frames(2)
	await _observe_keys("source import filename", app._file_dialog, common)
	await _prepare()
	app.synth_panel._file(true)
	app.synth_panel.dialog.get_line_edit().grab_focus()
	await frames(2)
	await _observe_keys("synth import filename", app.synth_panel.dialog, common)
	await _prepare()
	var owner := root.gui_get_focus_owner()
	if is_instance_valid(owner): owner.release_focus()
	var control_before := _state()
	await _dispatch(KEY_SPACE, root)
	var control_running := _state()
	await _dispatch(KEY_SPACE, root)
	var control_after := _state()
	check(not control_running.paused and control_running.world_ticks > control_before.world_ticks
		and control_running.clocks != control_before.clocks and control_after.paused
		and control_after.world != control_before.world,
		"Positive control: two unmodal Space keys restore the pause flag but retain actual elapsed evolution")
	cases.append({"case": "unmodal transport positive control", "before": control_before,
		"running": control_running, "after": control_after})
	var receipt := {"suite": "native-modal-keyboard-isolation-audit", "source": "40b646b0b298086b8e6dd568b7c45a669130cb2f",
		"status": "PASS" if failures.is_empty() else "FAIL", "checks": checks, "failures": failures,
		"input_events": input_events, "cases": cases, "renderer": RenderingServer.get_current_rendering_method(),
		"device": RenderingServer.get_video_adapter_name(), "requested_window": [1000, 650],
		"actual_window": [root.size.x, root.size.y],
		"scope": "Actual native key dispatch; each key is checked against pre-input exact world signatures, full clock values, camera, source and isolated save bytes. Instrument scheduler ticks naturally advance while the paused world remains held."}
	var file := FileAccess.open(prefix + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(receipt, "\t", true, true)); file.close()
	print("MODAL_ISOLATION_RESULT ", JSON.stringify(receipt))
	app.free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)
